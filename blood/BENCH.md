# Benchmark — Blood `snapgrid` vs Node `snap` (2026-12-31)

Real catalog `~/.config/SnapGrid/storage` (3838 metadata items), read-only, 3 runs per command
(median). Blood 0.0.28, Node 26.14.0. Reproduce: `scripts/build.sh && scripts/bench.sh`.

| metric | Blood `snapgrid` | Node `snap` |
|---|---:|---:|
| `stats --json` (median ms) | 44 | 126 |
| `search "dark pricing" --json` (median ms) | 33 | 117 |
| `search "dark pricing" --limit 3` (interactive check) | 30 | 225 |
| `--version` startup (median ms) | 1 | - |
| `scan --json` (3838 items, real catalog) | 153 | - |
| `dupes --json` (BLAKE3 over 3838 images) | 2012 | - |
| binary size | 1,833,432 B (1.75 MB) | - |

Raw runs (bench.sh): new stats 28/44/44 ms, new search 32/33/34 ms, new startup 1/1/1 ms,
node stats 120/126/130 ms, node search 115/117/124 ms.

Search quality: integration parity on the real catalog returns the same 17 hit ids in the same
order as node `snap search "dark pricing" --json` (first 10 compared; 15/15 checks pass).

Not measured: native GUI (`target/snapgrid-gui`) — `blood check` passes, but the GPU link needs
wgpu-native headers inside the cached `ui` package sandbox (see README Limitations).
