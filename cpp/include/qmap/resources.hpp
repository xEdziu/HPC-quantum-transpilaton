#pragma once
// Process resource usage for the run summary.
#include <cstdint>

namespace qmap {

// Peak resident set size (Windows: peak working set) of this process in bytes; 0 if unavailable.
uint64_t peak_rss_bytes();

}  // namespace qmap
