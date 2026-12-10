# Data cache benchmarks

Each cell gives total cycles including flush, speedup versus uncached, CPI before flush, and total cache hit rate. L1/L2/L3 hold 4/16/64 KiB with 16-byte lines. Lookups take 4/12/36 cycles, inter-cache transfers take one cycle, and RAM takes 200 cycles per word. Each cache scans one slot per cycle during the final flush.

Hit rate counts CPU load and store line requests served by any cache level. An access across two lines counts twice.

| Program | Uncached | L1 | L1 + L2 | L1 + L2 + L3 |
|---|---:|---:|---:|---:|
| Bubble sort | 7071811 (1.00×, CPI 112.29, N/A) | 234104 (30.21×, CPI 3.45, 99.9% hit) | 235675 (30.01×, CPI 3.45, 99.9% hit) | 241326 (29.30×, CPI 3.46, 99.9% hit) |
| Image statistics 8 KiB | 5087443 (1.00×, CPI 47.76, N/A) | 1500208 (3.39×, CPI 14.08, 93.7% hit) | 702014 (7.25×, CPI 6.58, 97.9% hit) | 725092 (7.02×, CPI 6.76, 97.9% hit) |
| Image statistics 32 KiB | 20349139 (1.00×, CPI 47.77, N/A) | 5997616 (3.39×, CPI 14.08, 93.7% hit) | 6078526 (3.35×, CPI 14.27, 93.7% hit) | 3033188 (6.71×, CPI 7.11, 97.9% hit) |
| Pixel histogram | 2498568 (1.00×, CPI 67.77, N/A) | 397577 (6.28×, CPI 9.39, 97.4% hit) | 403594 (6.19×, CPI 9.50, 97.4% hit) | 421899 (5.92×, CPI 9.82, 97.4% hit) |
| Reference PDF Gaussian | 9460340 (1.00×, CPI 76.02, N/A) | 1129397 (8.38×, CPI 9.00, 97.9% hit) | 1135461 (8.33×, CPI 9.01, 97.9% hit) | 1176299 (8.04×, CPI 9.30, 97.9% hit) |

## What each program shows

- **Bubble sort** repeatedly compares and swaps neighbours in an array of 64 integers. The array fits in L1, so the CPU can reuse the same cache lines for reads and swaps.
- **Image statistics, 8 KiB** reads the same image in several passes. L2 can keep the image between passes, and adding L3 saves no further RAM reads.
- **Image statistics, 32 KiB** repeats those passes on a larger image. The image exceeds L2, and adding L3 cuts RAM reads by about two thirds.
- **Pixel histogram** updates the same counters repeatedly. Keeping the counters in L1 cuts RAM writes across repeated updates, including the final flush.
- **Reference PDF Gaussian** shows how the caches handle the reference program. L1 already cuts most of the RAM traffic, and the larger caches save little more.
