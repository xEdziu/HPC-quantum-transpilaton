#pragma once
// Batched GPU fitness: one thread per individual. V2: the device tables (incl. the neighbour table), the pair list and each
// thread's mapping live in shared memory (V0/V1: global and local memory). Copies are still
// synchronous and pageable on every evaluate(). Plain C++ header: no CUDA includes.
#include <cstdint>
#include <vector>

#include "qmap/device.hpp"

namespace qmap {

class GpuFitness {
public:
    // pairs: flat (a, b) logical pairs as returned by two_qubit_pairs(). Uploads pairs, dist,
    // next_hop and the neighbour table once; allocates device buffers for up to max_pop individuals.
    // lookahead: router depth k (0 = greedy route(), k > 0 = route_lookahead(), see router.hpp).
    // Throws std::runtime_error on CUDA errors, n_phys > 32 or a pair list too long for shared memory.
    GpuFitness(const Device& dev, const std::vector<uint8_t>& pairs, int n_logical, int max_pop, int lookahead = 0);
    ~GpuFitness();
    GpuFitness(const GpuFitness&) = delete;
    GpuFitness& operator=(const GpuFitness&) = delete;

    // pop: pop_size * n_phys genes (each row a permutation of the physical qubits).
    // out: pop_size SWAP counts. Throws if pop_size > max_pop.
    void evaluate(const uint8_t* pop, int pop_size, int* out);

    // Bytes this object allocated with cudaMalloc.
    size_t alloc_bytes() const { return alloc_bytes_; }
    // Device-wide memory (all processes) sampled right after the allocations; 0 if unavailable.
    size_t device_mem_used_bytes() const { return mem_used_bytes_; }
    size_t device_mem_total_bytes() const { return mem_total_bytes_; }

private:
    int n_phys_, n_logical_, max_degree_, n_pairs_, max_pop_, lookahead_;
    size_t smem_bytes_ = 0;
    size_t alloc_bytes_ = 0, mem_used_bytes_ = 0, mem_total_bytes_ = 0;
    uint8_t* d_pop_ = nullptr;
    uint8_t* d_pairs_ = nullptr;
    uint8_t* d_dist_ = nullptr;
    uint8_t* d_next_hop_ = nullptr;
    uint8_t* d_neighbors_ = nullptr;
    int* d_out_ = nullptr;
};

}  // namespace qmap
