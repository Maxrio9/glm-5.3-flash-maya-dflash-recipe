# Theoretical Ceilings — GLM-5.3-Flash EXL3 4.05 bpw + DFlash2 (Reference Workstation)

> **Historical note:** Computed at baseline (`R2_allcpu_pin1`, `v1.1.81`) *before* the `H2..H59b` hill-climb. Removing 2-pass staggered windows (`MAYA_GLM_WIN_STAGGER=0`), unlocking single-socket CPU window merging, adding the 2-pass global router, rewriting `vnni_k8` + lockless `Workers` ring, and capturing DFlash2 in 3 CUDA graph segments surpassed both the staggered `90–100 tok/s` estimate (`v1`: `113.4–114.0 tok/s`) and pushed `v2` (`c3cd5983`) to `130.51 tok/s` on `code` (`145.4` pure decode, `204.4` warm `edit`).

## Hardware (Measured on Reference Machine)
- **GPU:** NVIDIA RTX PRO 6000 Blackwell Workstation Edition (96 GB GDDR7, `sm_120`, 600 W)
  - Measured VRAM copy bandwidth: **1,470 GB/s** (82% of 1,792 GB/s spec)
- **CPU:** Intel Xeon w7-3465X (28 physical cores / 56 threads, 1 NUMA node, AVX-512 + AMX)
  - Measured DDR5-4800 (8-ch) read bandwidth: **226 GB/s** (74% of 307 GB/s spec)
- **PCIe:** Gen5 x16 — measured **57 GB/s** unidirectional (90% of 63 GB/s spec)

## Model Geometry (GLM-5.3-Flash EXL3 4.05 bpw)
- 45 layers (43 MoE layers, top-8 experts/token; 33 KDA recurrent + 12 DSA attention)
- Dense weights in VRAM: **6.22 GB**
- Expert pool: **12,096 experts = 152.6 GB** → **12.6 MB per expert**
  - VRAM resident: **7,280 slots** (85.56 GB, ~87–89% hit rate)
  - Pinned RAM tier: **5,672 slots** (66.66 GB, ~11–13% miss rate)
- DFlash2 drafter (Q4_K_M): **717 MB** on CUDA0, ~1.75 ms/round

## Bandwidth Floor per Verify Window (T tokens, ~4.1 emitted/round, ~88% VRAM hit)
For an average 4-token verify window (~3.6 emitted tokens):
1. **Dense weights (read once for all T):** `6.22 GB / 1,470 GB/s` = **4.2 ms**
2. **GPU resident MoE experts (~22 distinct resident experts/layer × 43 layers × 12.6 MB = ~11.9 GB):** `11.9 GB / 1,470 GB/s` = **8.1 ms** (observed `moe_experts`: `12.95 ms` → **~63% of peak copy BW**, ~4.8 ms kernel headroom!)
3. **RAM-tier MoE misses on CPU (~3.0 distinct misses/layer × 43 layers × 12.6 MB = ~1.63 GB):** `1.63 GB / 226 GB/s` = **7.2 ms** (overlapped with GPU via staggered groups; observed `moe_cpu_wait`: `8.85 ms`)
4. **DFlash2 draft + commit:** `1.85 ms`

**Practical ceiling for 4-token window:** ~`25–30 ms` GPU + overlapped CPU → **~110–130 tok/s** theoretical, **~90–100 tok/s** practical!
**Current best (`R2_allcpu_pin1` on stock v1.1.81):** `47.11 ms` GPU window, **75.18 tok/s** code (~75–80% of practical ceiling).

## Ranked Optimization Targets
1. **Adaptive CPU/PCIe window split + 16 scratch slots:** Combine `allcpu` on `T <= 6` with hybrid CPU+PCIe on `T = 7..8` (targeting `code 76+` AND `edit 68+`).
2. **CPU lane tuning (`MAYA_GLM_CPU_LANE`, `MAYA_GLM_CPU_SPLIT`, `MAYA_GLM_WIN_CPU`, `exl3_cpu.cpp`):** Attack `moe_cpu_wait` (`8.85 ms`).
3. **GPU-local `dflash_capture` (eliminate 5× D2H/H2D round-trips) + 45/45 KDA CUDA graphs:** Attack the remaining ~2.0 ms/tok penalty on no-draft rounds and `spec=1`.
4. **EXL3 batched window kernel (`exl3::win_experts` in `exl3.cu`):** Attack `moe_experts` (`12.95 ms`, #1 GPU kernel).
5. **Batched `kda_tokens` & `hc` kernels (`2.44 + 4.46 = 6.90 ms`):** Reduce launch overhead in verify windows.
- **Hardware scope:** Measured on NVIDIA RTX PRO 6000 Blackwell Workstation Edition (96 GB GDDR7, `sm_120`, 600 W), Intel Xeon w7-3465X (28c/56t, AVX-512), 128 GB DDR5-4800, PCIe Gen5 x16. Other machines will have different bandwidth ceilings.

---

## `v3` Addendum (Prefill & Multi-User Concurrency)

In `v3` (`glm53-dflash-opt-v3`, `2cae96bd`), three architectural bottlenecks beyond the `c=1` single-stream model were removed:

1. **Multi-slot concurrency (`--parallel 8` + DFlash2):** Weight-reading an `~12.6 MB` active/resident expert set once across up to `8` concurrent conversations amortizes VRAM & DDR5 expert bandwidth across up to `48` tokens/step (water-fill DFlash2). Moving sequence state snapshots to pinned host RAM (`+1.14 GB` VRAM) + promo-first `25% / cap 8` PCIe/CPU routing + batched/CUDA-graphed `draft_batch` + optional Intel AMX-BF16 CPU EXL3 pushed `c=8` throughput from `66.9 → 166.6 tok/s` (`2.49×`) and `1.5K`-prompt `c=8` from `42.0 → 98.6 tok/s` (`2.35×`).
2. **`--parallel 1` vs `--parallel 8` VRAM headroom (`c=1` tradeoff):** Reserving 8 KV caches, 8 DFlash2 KV rings, batch scratch, and multi-DFlash backup buffers reduces resident VRAM experts from `7,258` (`85.30 GB`) to `6,843` (`80.43 GB`, `-415` slots), which raises PCIe/CPU miss rate for a lone request (`c=1`) while multiplying multi-request (`c=2..8`) throughput.
3. **Long-context prefill (`2K → 64K`):** Balancing CPU/PCIe offload on `2K–8K` chunks (`910 → 1,857–1,889 tok/s` at `2K`), expanding the `w16` dequant cache to `256 MB`, upgrading EXL3 TC kernels to `BM=64`, adding chunkwise WY KDA (`kda_conv_v4`), and providing opt-in TF32/BF16 Tensor Core MLA/gate paths raised `64K` prefill from `3,233 → 4,224 tok/s` (lossless FP32, `12.23 s`) and `4,720 tok/s` (TF32/BF16-TC opt-in, `10.94 s`).
