#pragma once
// The single routing algorithm, shared by the host (emission, tests) and the CUDA fitness kernel.
// No std containers, exceptions or heap allocation in here.
#include <cstdint>

#if defined(__CUDACC__)
#define QMAP_HD __host__ __device__
#else
#define QMAP_HD
#endif

namespace qmap {

constexpr uint8_t kEmpty = 0xFF;  // p2l entry of a physical qubit holding no logical qubit

// Swaps the contents of physical qubits p and w in both tables (either may hold no logical qubit).
template <class Map>
QMAP_HD void swap_physical(Map l2p, Map p2l, int p, int w) {
    const uint8_t at_p = p2l[p];
    const uint8_t at_w = p2l[w];
    p2l[p] = at_w;
    p2l[w] = at_p;
    if (at_p != kEmpty) l2p[at_p] = static_cast<uint8_t>(w);
    if (at_w != kEmpty) l2p[at_w] = static_cast<uint8_t>(p);
}

// Greedy shortest-path router (v1, deliberately naive: no lookahead, no dedup of repeated
// pairs, no tie-breaking beyond the lowest-index next hop stored in `next_hop`).
//
//   pairs     n_pairs logical pairs (a, b), flat: pairs[2*i], pairs[2*i+1]
//   l2p       logical -> physical, in: initial layout, out: final layout
//   p2l       physical -> logical (kEmpty if unoccupied), kept consistent with l2p
//   dist      n_phys*n_phys hop distances; next_hop n_phys*n_phys first step on a shortest path
//   on_swap   called as on_swap(gate_index, p_from, p_to) for each inserted SWAP
//
// Map is anything indexable as map[i] -> uint8_t&: a plain uint8_t* on the host, a strided view
// into shared memory in the CUDA kernel (V2). Returns the number of inserted SWAPs.
template <class Map, class OnSwap>
QMAP_HD int route(const uint8_t* pairs, int n_pairs, Map l2p, Map p2l, const uint8_t* dist,
                  const uint8_t* next_hop, int n_phys, OnSwap on_swap) {
    int count = 0;
    for (int g = 0; g < n_pairs; ++g) {
        const int a = pairs[2 * g];
        const int b = pairs[2 * g + 1];
        while (dist[l2p[a] * n_phys + l2p[b]] > 1) {
            const int pa = l2p[a];
            const int w = next_hop[pa * n_phys + l2p[b]];
            swap_physical(l2p, p2l, pa, w);
            on_swap(g, pa, w);
            ++count;
        }
    }
    return count;
}

// Physical position of a qubit sitting at x after the hypothetical SWAP of physical qubits p and w.
QMAP_HD inline int position_after_swap(int x, int p, int w) { return x == p ? w : (x == w ? p : x); }

// Lookahead score of the SWAP (p, w) while routing gate g: sum over the next k gates h = g+j
// (j = 1..k, while h < n_pairs) of (k-j+1) * distance of the pair after the SWAP. Integers only.
template <class Map>
QMAP_HD int lookahead_score(const uint8_t* pairs, int n_pairs, int g, int k, Map l2p, const uint8_t* dist,
                            int n_phys, int p, int w) {
    int score = 0;
    for (int j = 1; j <= k && g + j < n_pairs; ++j) {
        const int x = position_after_swap(l2p[pairs[2 * (g + j)]], p, w);
        const int y = position_after_swap(l2p[pairs[2 * (g + j) + 1]], p, w);
        score += (k - j + 1) * dist[x * n_phys + y];
    }
    return score;
}

// Lookahead router (V3). Same contract as route() and the same shortest-path walk, but the SWAP
// that brings gate g = (a, b) one step closer is chosen by looking at the next k gates:
//   candidates, fixed order: (A) moves of a: every neighbour w of pa, ascending, with
//   dist[w][pb] == d-1; then (B) the same for moves of b. A candidate is the SWAP of physical
//   qubits (p, w) with p = pa (A) or p = pb (B).
//   nbr is the per-qubit neighbour table of Device (row p: max_deg neighbours of p ascending,
//   padded with kEmpty), so candidates are enumerated in the same order as a scan of w = 0..n_phys-1.
//   score = lookahead_score(); the candidate with the strictly smallest score wins, the first on ties.
// Every SWAP reduces dist(a, b) by exactly 1, so each gate takes dist-1 SWAPs, as in route().
// With k = 0 all scores are 0 and the first candidate is the lowest-index next hop: the result is
// identical to route(). In-order execution only (no front layer), integer arithmetic only, so host
// and device agree bit for bit.
//
// Complexity: per gate at most D-1 SWAPs (D = graph diameter, 12 for Falcon27); each SWAP visits
// the at most 2*Delta neighbours (Delta = max degree) and scores each over k gates, i.e.
// O(Delta * (1 + k)) per SWAP, hence O(G * D * Delta * (1 + k)) time and O(1) extra memory per individual.
template <class Map, class OnSwap>
QMAP_HD int route_lookahead(const uint8_t* pairs, int n_pairs, Map l2p, Map p2l, const uint8_t* dist,
                            const uint8_t* nbr, int max_deg, int n_phys, int k, OnSwap on_swap) {
    int count = 0;
    for (int g = 0; g < n_pairs; ++g) {
        const int a = pairs[2 * g];
        const int b = pairs[2 * g + 1];
        for (;;) {
            const int pa = l2p[a];
            const int pb = l2p[b];
            const int d = dist[pa * n_phys + pb];
            if (d <= 1) break;
            int best_score = -1, best_p = 0, best_w = 0;
            for (int side = 0; side < 2; ++side) {
                const int p = side == 0 ? pa : pb;  // physical qubit that moves
                const int q = side == 0 ? pb : pa;  // the other endpoint
                for (int i = 0; i < max_deg; ++i) {
                    const int w = nbr[p * max_deg + i];
                    if (w == kEmpty) break;
                    if (dist[w * n_phys + q] != d - 1) continue;
                    const int s = lookahead_score(pairs, n_pairs, g, k, l2p, dist, n_phys, p, w);
                    if (best_score < 0 || s < best_score) {
                        best_score = s;
                        best_p = p;
                        best_w = w;
                    }
                }
            }
            if (best_score < 0) break;  // disconnected graph: no progress possible, avoid looping forever
            swap_physical(l2p, p2l, best_p, best_w);
            on_swap(g, best_p, best_w);
            ++count;
        }
    }
    return count;
}

// k == 0: greedy route() (V1/V2 behaviour); k > 0: route_lookahead() with depth k.
template <class Map, class OnSwap>
QMAP_HD int route_k(const uint8_t* pairs, int n_pairs, Map l2p, Map p2l, const uint8_t* dist,
                    const uint8_t* next_hop, const uint8_t* nbr, int max_deg, int n_phys, int k, OnSwap on_swap) {
    if (k <= 0) return route(pairs, n_pairs, l2p, p2l, dist, next_hop, n_phys, on_swap);
    return route_lookahead(pairs, n_pairs, l2p, p2l, dist, nbr, max_deg, n_phys, k, on_swap);
}

struct NoSwapCallback {
    QMAP_HD void operator()(int, int, int) const {}
};

template <class Map>
QMAP_HD int count_swaps(const uint8_t* pairs, int n_pairs, Map l2p, Map p2l, const uint8_t* dist,
                        const uint8_t* next_hop, int n_phys) {
    return route(pairs, n_pairs, l2p, p2l, dist, next_hop, n_phys, NoSwapCallback{});
}

// Same with lookahead depth k (0 = greedy).
template <class Map>
QMAP_HD int count_swaps(const uint8_t* pairs, int n_pairs, Map l2p, Map p2l, const uint8_t* dist,
                        const uint8_t* next_hop, const uint8_t* nbr, int max_deg, int n_phys, int k) {
    return route_k(pairs, n_pairs, l2p, p2l, dist, next_hop, nbr, max_deg, n_phys, k, NoSwapCallback{});
}

}  // namespace qmap
