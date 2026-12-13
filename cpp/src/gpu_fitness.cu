#include <nvtx3/nvToolsExt.h>

#include <cuda_runtime.h>

#include <stdexcept>
#include <string>

#include "qmap/gpu_fitness.hpp"
#include "qmap/router.hpp"

#define QMAP_CUDA_CHECK(call)                                                                   \
    do {                                                                                        \
        const cudaError_t err_ = (call);                                                        \
        if (err_ != cudaSuccess)                                                                \
            throw std::runtime_error(std::string(cudaGetErrorString(err_)) + " at " + __FILE__ + \
                                     ":" + std::to_string(__LINE__));                           \
    } while (0)

namespace qmap {

namespace {

constexpr int kMaxPhys = 32;
constexpr int kBlock = 256;
// Row pitch of the per-thread mapping tables in shared memory. Entry i of thread t lives at
// row i, column t, so a warp touching one entry hits consecutive bytes. The +4 shifts every row by
// one bank, so threads of a warp reading different entries rarely land in the same bank.
constexpr int kRow = kBlock + 4;
constexpr size_t kMaxShared = 48 * 1024;  // default dynamic shared memory limit, no opt-in needed

// Shared memory layout: dist | next_hop | neighbors | pairs | (pad to 4) | l2p rows | p2l rows.
__host__ __device__ inline int state_offset(int n_phys, int max_degree, int n_pairs) {
    return (2 * n_phys * n_phys + n_phys * max_degree + 2 * n_pairs + 3) & ~3;
}

__host__ __device__ inline size_t shared_bytes(int n_phys, int max_degree, int n_pairs) {
    return static_cast<size_t>(state_offset(n_phys, max_degree, n_pairs)) + static_cast<size_t>(2 * n_phys) * kRow;
}

// One column of the shared mapping tables: entry i of this thread.
struct StridedMap {
    uint8_t* col;
    __device__ uint8_t& operator[](int i) const { return col[i * kRow]; }
};

// One thread = one individual (V2). The block first copies dist, next_hop, the neighbour table and the pair list into
// shared memory; each thread keeps its l2p/p2l mapping in shared memory instead of local memory
// (V1: local arrays, whose writes made up most of the L2 traffic in the ncu profile).
__global__ void fitness_kernel(const uint8_t* pop, int pop_size, const uint8_t* pairs, int n_pairs,
                               const uint8_t* dist, const uint8_t* next_hop, const uint8_t* neighbors, int max_degree,
                               int n_phys, int n_logical, int lookahead, int* out) {
    extern __shared__ uint8_t smem[];
    const int tbl = n_phys * n_phys;
    uint8_t* s_dist = smem;
    uint8_t* s_next = smem + tbl;
    uint8_t* s_nbr = smem + 2 * tbl;
    const int nbr_len = n_phys * max_degree;
    uint8_t* s_pairs = s_nbr + nbr_len;
    uint8_t* s_state = smem + state_offset(n_phys, max_degree, n_pairs);
    for (int i = threadIdx.x; i < tbl; i += blockDim.x) {
        s_dist[i] = dist[i];
        s_next[i] = next_hop[i];
    }
    for (int i = threadIdx.x; i < nbr_len; i += blockDim.x) s_nbr[i] = neighbors[i];
    for (int i = threadIdx.x; i < 2 * n_pairs; i += blockDim.x) s_pairs[i] = pairs[i];
    __syncthreads();

    const int idx = blockIdx.x * blockDim.x + threadIdx.x;
    if (idx >= pop_size) return;

    const StridedMap l2p{s_state + threadIdx.x};
    const StridedMap p2l{s_state + n_phys * kRow + threadIdx.x};
    for (int p = 0; p < n_phys; ++p) p2l[p] = kEmpty;
    for (int i = 0; i < n_logical; ++i) {
        const uint8_t g = pop[idx * n_phys + i];
        l2p[i] = g;
        p2l[g] = static_cast<uint8_t>(i);
    }
    out[idx] = count_swaps(s_pairs, n_pairs, l2p, p2l, s_dist, s_next, s_nbr, max_degree, n_phys, lookahead);
}

}  // namespace

GpuFitness::GpuFitness(const Device& dev, const std::vector<uint8_t>& pairs, int n_logical, int max_pop,
                       int lookahead)
    : n_phys_(dev.n_phys),
      n_logical_(n_logical),
      max_degree_(dev.max_degree),
      n_pairs_(static_cast<int>(pairs.size() / 2)),
      max_pop_(max_pop),
      lookahead_(lookahead) {
    if (lookahead_ < 0) throw std::runtime_error("GpuFitness: lookahead must be >= 0");
    if (n_phys_ > kMaxPhys) throw std::runtime_error("GpuFitness: n_phys exceeds 32");
    if (n_logical_ > n_phys_) throw std::runtime_error("GpuFitness: n_logical exceeds n_phys");
    smem_bytes_ = shared_bytes(n_phys_, max_degree_, n_pairs_);
    if (smem_bytes_ > kMaxShared)
        throw std::runtime_error("GpuFitness: circuit too long for shared memory (" + std::to_string(smem_bytes_) +
                                 " B > 48 KiB)");
    try {
        const size_t tbl = static_cast<size_t>(n_phys_) * n_phys_;
        const auto alloc = [this](auto*& ptr, size_t bytes) {
            QMAP_CUDA_CHECK(cudaMalloc(&ptr, bytes));
            alloc_bytes_ += bytes;
        };
        alloc(d_pop_, static_cast<size_t>(max_pop_) * n_phys_);
        alloc(d_pairs_, pairs.size() ? pairs.size() : 1);
        alloc(d_dist_, tbl);
        alloc(d_next_hop_, tbl);
        alloc(d_neighbors_, dev.neighbors.size() ? dev.neighbors.size() : 1);
        alloc(d_out_, static_cast<size_t>(max_pop_) * sizeof(int));
        size_t free_b = 0;
        QMAP_CUDA_CHECK(cudaMemGetInfo(&free_b, &mem_total_bytes_));
        mem_used_bytes_ = mem_total_bytes_ - free_b;
        QMAP_CUDA_CHECK(cudaMemcpy(d_pairs_, pairs.data(), pairs.size(), cudaMemcpyHostToDevice));
        QMAP_CUDA_CHECK(cudaMemcpy(d_dist_, dev.dist.data(), tbl, cudaMemcpyHostToDevice));
        QMAP_CUDA_CHECK(cudaMemcpy(d_next_hop_, dev.next_hop.data(), tbl, cudaMemcpyHostToDevice));
        QMAP_CUDA_CHECK(cudaMemcpy(d_neighbors_, dev.neighbors.data(), dev.neighbors.size(), cudaMemcpyHostToDevice));
    } catch (...) {
        cudaFree(d_pop_);
        cudaFree(d_pairs_);
        cudaFree(d_dist_);
        cudaFree(d_next_hop_);
        cudaFree(d_neighbors_);
        cudaFree(d_out_);
        throw;
    }
}

GpuFitness::~GpuFitness() {
    cudaFree(d_pop_);
    cudaFree(d_pairs_);
    cudaFree(d_dist_);
    cudaFree(d_next_hop_);
    cudaFree(d_neighbors_);
    cudaFree(d_out_);
}

void GpuFitness::evaluate(const uint8_t* pop, int pop_size, int* out) {
    if (pop_size < 0 || pop_size > max_pop_) throw std::runtime_error("GpuFitness: pop_size exceeds max_pop");
    if (pop_size == 0) return;

    nvtxRangePushA("fitness_h2d");
    cudaError_t err = cudaMemcpy(d_pop_, pop, static_cast<size_t>(pop_size) * n_phys_, cudaMemcpyHostToDevice);
    nvtxRangePop();
    QMAP_CUDA_CHECK(err);

    nvtxRangePushA("fitness_kernel");
    const int grid = (pop_size + kBlock - 1) / kBlock;
    fitness_kernel<<<grid, kBlock, smem_bytes_>>>(d_pop_, pop_size, d_pairs_, n_pairs_, d_dist_, d_next_hop_, d_neighbors_,
                                     max_degree_, n_phys_, n_logical_, lookahead_, d_out_);
    err = cudaGetLastError();
    if (err == cudaSuccess) err = cudaDeviceSynchronize();
    nvtxRangePop();
    QMAP_CUDA_CHECK(err);

    nvtxRangePushA("fitness_d2h");
    err = cudaMemcpy(out, d_out_, static_cast<size_t>(pop_size) * sizeof(int), cudaMemcpyDeviceToHost);
    nvtxRangePop();
    QMAP_CUDA_CHECK(err);
}

}  // namespace qmap
