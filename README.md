![GLM-5.3-Flash + DFlash2 Project Maya Optimization Preview](assets/preview-banner.png)

# GLM-5.3-Flash + DFlash2 on Project Maya — Lossless Speedup Recipe & Receipts (`v2`)

Run **GLM-5.3-Flash** (`turboderp/GLM-5.3-Flash-exl3` @ `4.05bpw`, ~152.6 GB experts) with **Anbeeld DFlash2 Q4_K_M** speculative decoding up to **2.56× faster on code (`50.91 → 113.95 [v1] → 130.51 tok/s [v2]`)**, **`112.71 tok/s` on edits (`204.4 tok/s` warm pure decode)**, and **`256K` context verified**, using our public fork of [Project Maya](https://github.com/Maxrio9/project-maya/tree/glm53-dflash-opt-v2) (`v1.1.86` + 39 commits at release [`glm53-dflash-opt-v2`](https://github.com/Maxrio9/project-maya/releases/tag/glm53-dflash-opt-v2)).

> [!WARNING]
> **Single-System Hardware & Portability Disclaimer**
>
> All benchmarks, environment defaults, and receipts in this repository were developed and measured on **one specific workstation**:
> - **GPU:** NVIDIA RTX PRO 6000 Blackwell Workstation Edition (`96 GB` GDDR7, `sm_120`, `600 W`)
> - **CPU / RAM:** Intel Xeon w7-3465X (`1` socket, `28 cores / 56 threads`, **AVX-512 VBMI2**), `128 GB` 8-channel DDR5-4800
> - **OS / Stack:** Linux `x86_64`, NVIDIA driver `580.178.04`, CUDA `13.1.115`, single-user (`--parallel 1`)
>
> **If you run this on different hardware, we do not know whether it will build cleanly, fit in RAM, or deliver the same (or any) speedup.** Several tuning knobs in [`configs/recipe.env`](configs/recipe.env) assume this machine's topology — notably `sm_120` shared-memory & L1 prefetch tuning, AVX-512 VBMI2 CPU kernels, 1-socket `MAYA_GLM_WIN_CPU_MERGE=1` + `MAYA_GLM_CPU_PIN_1S=1`, ~75 GB of spare system RAM for `MAYA_GLM_RAM_RESIDENT=1`, and single-socket DDR5-vs-PCIe tradeoffs. Always verify on your own system and adjust the flags noted in [Tuning & Hardware Adjustments](#tuning--hardware-adjustments).

---

## Measured Results (Single-User Greedy, `speed_probe.py`)

Measured with `thinking off`, `--max-tokens 512`, `--repeats 2`, `--concurrency 1`, identical `4.05 bpw` EXL3 weights and `Q4_K_M` DFlash2 drafter across three milestones: **Stock Maya `v1.1.86` (`B0`)**, **Recipe `v1` (`96d04e27` / `H22a`)**, and **Recipe `v2` (`c3cd5983`, `32K` + clean release `256K`)**:

| Workload | Plain decode (`S0`, no drafter, 32K) | Stock Maya `v1.1.86` + DFlash2 (`B0`, 32K) | Recipe `v1` (`H22a` / `H23a`, 32K) | **Recipe `v2` 32K (`H59b_x3gpu`)** | **Clean Release `v2` @ 256K (`H59_rel_256k`)** | Pure Engine Decode (`v2` 32K / 256K) | Speedup vs Stock `v1.1.86` |
|---|---:|---:|---:|---:|---:|---:|---:|
| **Code** | 54.42 | 50.91 | 113.95 / 113.40 | **130.51 tok/s** | **126.74 tok/s** | **145.4 / 139.4 tok/s** | **2.56×** (32K) / **2.49×** (256K) |
| **Edit*** | 53.21 | 56.19 | 103.16 / 103.10 | **112.71 tok/s** *(113.50 `H59a`)* | **110.00 tok/s** | **204.4 / 196.3 tok/s** | **2.01×** (32K) / **1.96×** (256K) |
| **Prose** | 59.68 | 59.00 | 84.13 / 82.15 | **92.59 tok/s** *(93.03 `H57b`)* | **91.91 tok/s** | **103.8 / 101.6 tok/s** | **1.57×** (32K) / **1.56×** (256K) |
| **Structured** | 30.18 | 21.94 | 44.57 / 46.09 | **48.63 tok/s** *(49.38 `H55b`)* | **49.05 tok/s** | **108.3 / 118.3 tok/s** | **2.22×** (32K) / **2.24×** (256K) |
| **Aggregate / Stream (`c=1`)** | 52.24 / 46.71 | 46.70 / 41.29 | 92.71 / 82.11 | **101.52 / 89.72** | **98.38 / 86.81** | — | **2.17× agg** (32K) |

*\*`speed_probe.py`'s `edit` decode number includes ~1.71 s of prompt prefill because Maya emits an empty SSE role chunk at `t=0`. Maya's internal `glm stat` timer measures warm rep2 `edit` generation at `204.41 tok/s` (32K `H59b_x3gpu`) and `196.26 tok/s` (256K `H59_rel_256k`).*

---

### Full Progression Infographic & Technical Architecture (`v1` → `v2`)

<p align="center">
  <img src="assets/v2-progression-infographic.png" alt="3-Stage GLM-5.3-Flash + DFlash2 Speedup Progression (50.9 -> 114.0 -> 130.5 tok/s)" width="820">
</p>

**Why Stock Maya + DFlash2 ran backwards (`v0` → `v1`, +63.1 tok/s on Code):**
1. **8-slot GPU scratch pool overflowed (`#1402` → 16 slots, 0% rollbacks):** Expanded the verify-window scratch pool from 8 to 16 slots.
2. **Eliminated staggered 2× dense weight reads (`STAGGER=0`), missing KDA CUDA graphs (`#1403`), & PCIe DFlash staging (`#1424`):** Single-pass windows + GPU-local DFlash2 staging + fused KDA recurrence.
3. **Avoided PCIe / DDR5 contention (`PROMO_ONLY=1`, `WIN_ROUTE_GLOBAL=1`, `WIN_FETCH_OVERLAP=1`):** Kept non-promoting cold misses on CPU and overlapped async expert fetches with resident GPU EXL3 compute.
4. **Window-merged CPU lane (`#1426`) + zero-spill AVX-512 VBMI2 `vnni_k8` (`#1422`):** Deduplicated CPU experts across draft tokens.

**What `v2` added atop `v1` (+16.5 tok/s more on Code across 27 bit-exact commits `H27`–`H59b`):**
1. **CPU EXL3 `vnni_k8` rewrite & wait-free `Workers` ring (`H29`, `H36`, `H41b`, `H42`, `H48b`, `H55b`, `H57b`, `H59a`):** Replaced permutation-heavy unpack with immediate `vpshrdd` + `vpshufb` (`zmm_spills=0`), added `X3Rows` stride padding (`FF+16`/`E+16`) to stop L1d set aliasing, fused per-token `combine_weighted`, and replaced worker locks with a wait-free `fetch_add` `BatchSlot` ring.
2. **CUDA-graphed & fused DFlash2 drafter (`H53a`, `H55a`, `H56b`):** Fused draft kernels, vectorized `attn_split` loads, and added a 3-part CUDA graph capture for `draft_start` (`~1.38–1.69 ms/draft`).
3. **GPU EXL3, KDA, Sinkhorn, DSA & BF16 kernel speedups (`H28`, `H33b`, `H43`, `H44b`, `H45`, `H48a`, `H50a`, `H56a`, `H57a`, `H59b`):** Added `sm_100+` L1 prefetch in `block_gemv`, `__funnelshift_r` + `__ldcs`, register-only `K=6` shuffle decode, `win_gu_kernel` grid reorder, single CUDA `__threadfence()` in `pair_last`, guarded `float4`/`uint2` IO, 4-way split `kda_rec_win`, overlapped `hc3` Sinkhorn, batched `dsa_prep_win`/`dsa_select_all`, and 2-cols/warp BF16 GEMVs.
4. **Verify routing & fetch scheduling (`H27`, `H28`, `H31`, `H37`, `H39`, `H41a`):** Added opt-in `WIN_EARLY_ROUTE=1` (hides shared-expert compute behind Pass-1 fetch wait), `WIN_FETCH_SMS=16` L2-bypass `stream_copy_uint4`, `WIN_ROUTE_PARX=1`/`PARW=1`, `CPU_PIN_1S=1`, and `X3_OVERSUB=2`.

> **Upstream PR Status (`mw00/project-maya`):** **5 of our initial 8 PRs** (`#1403`, `#1422`, `#1423`, `#1424`, `#1426`) have already been **merged into upstream Maya [`v1.1.88`](https://github.com/mw00/project-maya/releases/tag/v1.1.88)** (credited `@Maxrio9`), with updates to `#1402`, `#1425`, `#1427` and lossless PRs from wave `v2` following upstream guidelines.

<details>
<summary>Complete 39-Commit Patch Breakdown (12 from <code>v1</code> + 27 from <code>v2</code> on <code>v1.1.86</code>)</summary>

All 39 commits sit cleanly atop [`mw00/project-maya` `v1.1.86` (`38f1b77f`)](https://github.com/mw00/project-maya/commit/38f1b77f) in [`Maxrio9/project-maya` (`glm53-dflash-opt-v2`)](https://github.com/Maxrio9/project-maya/tree/glm53-dflash-opt-v2), and are archived as `git format-patch` files in [`patches/maya-v1.1.86/`](patches/maya-v1.1.86):

| # | Release | Commit | Summary | Patch File |
|---:|---|---|---|---|
| 1 | `v1` | [`a18bdfb3`](https://github.com/Maxrio9/project-maya/commit/a18bdfb3) | Base `v1.1.86` + 16 verify scratch slots + 40 KDA CUDA graphs active with DFlash2 | [`0001-...patch`](patches/maya-v1.1.86/0001-hc-base-v1.1.86-PR-1402-16-scratch-PR-1403-40-KDA-gr.patch) |
| 2 | `v1` | [`1348afac`](https://github.com/Maxrio9/project-maya/commit/1348afac) | H2: Adaptive verify-window CPU/PCIe split (`MAYA_GLM_WIN_ALLCPU_MAX_T`) | [`0002-...patch`](patches/maya-v1.1.86/0002-hc-H2-adaptive-window-all-CPU-split-MAYA_GLM_WIN_ALL.patch) |
| 3 | `v1` | [`5a753978`](https://github.com/Maxrio9/project-maya/commit/5a753978) | H3 + H4: GPU-local DFlash2 staging ring + skip empty `moe_wait`/`moe_fetch` launches | [`0003-...patch`](patches/maya-v1.1.86/0003-hc-H3-GPU-local-dflash-stage-H4-skip-empty-moe_wait-.patch) |
| 4 | `v1` | [`efb604d2`](https://github.com/Maxrio9/project-maya/commit/efb604d2) | H6: CUDA EXL3 `win_tok` 2/4 specialization + configurable `WIN_STAGGER_MIN_T` | [`0004-...patch`](patches/maya-v1.1.86/0004-hc-H6-EXL3-win_tok-2-4-on-CUDA-MAYA_GLM_WIN_STAGGER_.patch) |
| 5 | `v1` | [`32b0347b`](https://github.com/Maxrio9/project-maya/commit/32b0347b) | H7: Fused multi-token KDA prep + register-resident recurrence (`MAYA_GLM_WIN_KDA_FUSED`) | [`0005-...patch`](patches/maya-v1.1.86/0005-hc-H7-fused-multi-token-KDA-prep-register-resident-r.patch) |
| 6 | `v1` | [`097e93ba`](https://github.com/Maxrio9/project-maya/commit/097e93ba) | H12a: Batched route-first + scratch expert dedup + async `moe_fetch_win` | [`0006-...patch`](patches/maya-v1.1.86/0006-hc-H12a-batched-route-first-scratch-expert-dedup-moe.patch) |
| 7 | `v1` | [`c731dce9`](https://github.com/Maxrio9/project-maya/commit/c731dce9) | H12b: Overlap async `moe_fetch_win` with resident `exl3::win_experts` | [`0007-...patch`](patches/maya-v1.1.86/0007-hc-H12b-overlap-async-moe_fetch_win-with-resident-ex.patch) |
| 8 | `v1` | [`9921fc05`](https://github.com/Maxrio9/project-maya/commit/9921fc05) | H13: Bit-exact AVX-512 VBMI2 4-group transpose + 2-tile unpack for EXL3 `K2=8` | [`0008-...patch`](patches/maya-v1.1.86/0008-hc-H13-bit-exact-AVX-512-VBMI2-4-group-transpose-2-t.patch) |
| 9 | `v1` | [`c9acf438`](https://github.com/Maxrio9/project-maya/commit/c9acf438) | H15: Fused multi-token `moe_route_win` kernel | [`0009-...patch`](patches/maya-v1.1.86/0009-hc-H15-fused-multi-token-moe_route_win-kernel-MAYA_G.patch) |
| 10 | `v1` | [`17300eb4`](https://github.com/Maxrio9/project-maya/commit/17300eb4) | H18: Enable `win_cpu_merged` verify-window deduplication on 1-socket hosts | [`0010-...patch`](patches/maya-v1.1.86/0010-hc-H18-enable-win_cpu_merged-verify-window-deduplica.patch) |
| 11 | `v1` | [`2734ef78`](https://github.com/Maxrio9/project-maya/commit/2734ef78) | H19 + H20: Zero-spill `vnni_k8` (`N=2..8`) + 2-pass window-global router (`PROMO_ONLY`) | [`0011-...patch`](patches/maya-v1.1.86/0011-hc-H19-zero-spill-vnni_k8-N-2.8-H20-2-pass-window-gl.patch) |
| 12 | `v1` | [`96d04e27`](https://github.com/Maxrio9/project-maya/commit/96d04e27) | H23: `sm_120` 4 KB `BlockSmem` union + 40-reg 6-block occupancy for EXL3 `K2=8` | [`0012-...patch`](patches/maya-v1.1.86/0012-hc-H23-sm_120-4KB-BlockSmem-union-40-reg-6-block-occ.patch) |
| 13 | `v2` | [`4e4aa84f`](https://github.com/Maxrio9/project-maya/commit/4e4aa84f) | H27: Opt-in `MAYA_GLM_WIN_EARLY_ROUTE` hides shared expert behind Pass-1 fetch wait | [`0013-...patch`](patches/maya-v1.1.86/0013-hc-H27-opt-in-MAYA_GLM_WIN_EARLY_ROUTE-hides-shared-.patch) |
| 14 | `v2` | [`6552cad6`](https://github.com/Maxrio9/project-maya/commit/6552cad6) | H28: L2-bypass `moe_fetch_win` + Pass-2 `max_groups` + `win_tok` fix + EXL3 `__funnelshift_r`/`__ldcs` | [`0014-...patch`](patches/maya-v1.1.86/0014-hc-H28-L2-bypass-moe_fetch_win-Pass-2-max_groups-EXL.patch) |
| 15 | `v2` | [`d4d244b9`](https://github.com/Maxrio9/project-maya/commit/d4d244b9) | H29: AVX-512 `combine_weighted` + opt-in `MAYA_GLM_CPU_PIN_1S` | [`0015-...patch`](patches/maya-v1.1.86/0015-hc-H29-AVX-512-win_cpu_merged-combine-vmulps-vaddps-.patch) |
| 16 | `v2` | [`8c953dd1`](https://github.com/Maxrio9/project-maya/commit/8c953dd1) | H31: Opt-in `MAYA_GLM_X3_OVERSUB` ceiling cut & `c`-outer pre-prep order in `x3_jobs` | [`0016-...patch`](patches/maya-v1.1.86/0016-hc-H31-opt-in-MAYA_GLM_X3_OVERSUB-ceiling-cut-pre-pr.patch) |
| 17 | `v2` | [`b01f59d2`](https://github.com/Maxrio9/project-maya/commit/b01f59d2) | H33b: `sm_100+` `block_gemv` `kDeferX` L1 prefetch (`chunk_prefetch`) | [`0017-...patch`](patches/maya-v1.1.86/0017-hc-H33b-sm_120-block_gemv-kDeferX-L1-prefetch-for-x-.patch) |
| 18 | `v2` | [`cb6cb900`](https://github.com/Maxrio9/project-maya/commit/cb6cb900) | H34b: `window()` setup cleanup & `kda_bak_cur_` backup reuse | [`0018-...patch`](patches/maya-v1.1.86/0018-hc-H34b-window-setup-cleanup-kda_bak_cur_-backup-reu.patch) |
| 19 | `v2` | [`8bddb96c`](https://github.com/Maxrio9/project-maya/commit/8bddb96c) | H36: `Workers` cache-line isolation, batched `done_`, and `x3_jobs` inline out | [`0019-...patch`](patches/maya-v1.1.86/0019-hc-H36-Workers-cache-line-separation-batched-done-an.patch) |
| 20 | `v2` | [`32bee799`](https://github.com/Maxrio9/project-maya/commit/32bee799) | H37: `moe_route_win` O(1) dedup & opt-in `MAYA_GLM_WIN_ROUTE_PARX` overlapped `rq->x` copy | [`0020-...patch`](patches/maya-v1.1.86/0020-hc-H37-moe_route_win-O-1-dedup-opt-in-MAYA_GLM_WIN_R.patch) |
| 21 | `v2` | [`b7238f79`](https://github.com/Maxrio9/project-maya/commit/b7238f79) | H39: Opt-in `MAYA_GLM_WIN_ROUTE_PARW` warp-parallel route Pass 1 & 2 + cached `dev_sms` | [`0021-...patch`](patches/maya-v1.1.86/0021-hc-H39-opt-in-MAYA_GLM_WIN_ROUTE_PARW-warp-parallel-.patch) |
| 22 | `v2` | [`8b62736c`](https://github.com/Maxrio9/project-maya/commit/8b62736c) | H41a: Gate `PARW` Pass 1 to `T >= 6` while keeping batched Pass 2 for all `T` | [`0022-...patch`](patches/maya-v1.1.86/0022-hc-H41a-gate-PARW-Pass-1-to-T-6-while-keeping-batche.patch) |
| 23 | `v2` | [`efcf0ff1`](https://github.com/Maxrio9/project-maya/commit/efcf0ff1) | H41b: AVX-512 `x3_sum_pieces_128` and parallel `win_cpu_merged` combine | [`0023-...patch`](patches/maya-v1.1.86/0023-hc-H41b-AVX-512-x3_sum_pieces_128-and-parallel-win_c.patch) |
| 24 | `v2` | [`24ba802b`](https://github.com/Maxrio9/project-maya/commit/24ba802b) | H42: Peeled `N=1` fast path in `vnni_k8` `rows_avx512_k8` | [`0024-...patch`](patches/maya-v1.1.86/0024-hc-H42-peeled-N-1-fast-path-in-vnni_k8-rows_avx512_k.patch) |
| 25 | `v2` | [`58c27cb8`](https://github.com/Maxrio9/project-maya/commit/58c27cb8) | H43: Zero-spill `kda_prep_win` & `win_combine` and cut `kda_rec_win` barriers | [`0025-...patch`](patches/maya-v1.1.86/0025-hc-H43-zero-spill-kda_prep_win-win_combine-and-cut-k.patch) |
| 26 | `v2` | [`09517536`](https://github.com/Maxrio9/project-maya/commit/09517536) | H44b: Multi-warp 2-cols/warp BF16 GEMV for small-row projections | [`0026-...patch`](patches/maya-v1.1.86/0026-hc-H44b-multi-warp-2-cols-warp-BF16-GEMV-for-small-r.patch) |
| 27 | `v2` | [`0ffe0cbc`](https://github.com/Maxrio9/project-maya/commit/0ffe0cbc) | H45: Register-only `K=6` EXL3 shuffle decode and 256-thread Split-K/SwiGLU | [`0027-...patch`](patches/maya-v1.1.86/0027-hc-H45-register-only-K-6-EXL3-shuffle-decode-and-256.patch) |
| 28 | `v2` | [`ad2898bf`](https://github.com/Maxrio9/project-maya/commit/ad2898bf) | H48a: 1-warp/row BF16 GEMV for single-column small-row projections | [`0028-...patch`](patches/maya-v1.1.86/0028-hc-H48a-1-warp-row-BF16-GEMV-for-single-column-small.patch) |
| 29 | `v2` | [`9269add4`](https://github.com/Maxrio9/project-maya/commit/9269add4) | H48b: Peeled `FirstKs` fast path for `N=2..8` in `vnni_k8` | [`0029-...patch`](patches/maya-v1.1.86/0029-hc-H48b-peeled-FirstKs-fast-path-for-N-2.8-in-vnni_k.patch) |
| 30 | `v2` | [`60096282`](https://github.com/Maxrio9/project-maya/commit/60096282) | H50a: Streaming `T=1` `moe_fetch`, `ram_resident` `moe_wait` skip, zero-spill `moe_down`, `kda_rec` barrier cut | [`0030-...patch`](patches/maya-v1.1.86/0030-hc-H50a-streaming-T-1-moe_fetch-ram_resident-moe_wai.patch) |
| 31 | `v2` | [`87b878a6`](https://github.com/Maxrio9/project-maya/commit/87b878a6) | H53a: Fuse DFlash2 draft kernels & specialize `NT=1` `mvc_mma_q4_K` (`MAYA_GLM_DFLASH_FUSED=1`) | [`0031-...patch`](patches/maya-v1.1.86/0031-hc-H53a-fuse-DFlash2-draft-kernels-and-specialize-NT.patch) |
| 32 | `v2` | [`b623c463`](https://github.com/Maxrio9/project-maya/commit/b623c463) | H55a: 3-part CUDA graph capture for DFlash2 `draft_start` (`MAYA_GLM_DFLASH_GRAPH=1` on CUDA) | [`0032-...patch`](patches/maya-v1.1.86/0032-hc-H55a-3-part-CUDA-graph-capture-for-DFlash2-draft_.patch) |
| 33 | `v2` | [`fa3614fc`](https://github.com/Maxrio9/project-maya/commit/fa3614fc) | H55b: Fuse per-token `combine_weighted` and publish into `x3_jobs` (`MAYA_GLM_WIN_FUSE_COMBINE=1`) | [`0033-...patch`](patches/maya-v1.1.86/0033-hc-H55b-fuse-per-token-combine_weighted-and-publish-.patch) |
| 34 | `v2` | [`a8918263`](https://github.com/Maxrio9/project-maya/commit/a8918263) | H56a: 4-way split `kda_rec_win` (`MAYA_GLM_KDA_WIN_SPLIT=1`) and batched `dsa_prep_win` | [`0034-...patch`](patches/maya-v1.1.86/0034-hc-H56a-4-way-split-kda_rec_win-and-batched-dsa_prep.patch) |
| 35 | `v2` | [`145b1f2e`](https://github.com/Maxrio9/project-maya/commit/145b1f2e) | H56b: Vectorize DFlash2 `attn_split` loads and `__ldcs` `mvc_mma_q4_K` | [`0035-...patch`](patches/maya-v1.1.86/0035-hc-H56b-vectorize-DFlash2-attn_split-loads-and-__ldc.patch) |
| 36 | `v2` | [`52249696`](https://github.com/Maxrio9/project-maya/commit/52249696) | H57a: Overlap `hc3` Sinkhorn, specialize `headwise_gemv_cols`, batch `dsa_select_all` | [`0036-...patch`](patches/maya-v1.1.86/0036-hc-H57a-overlap-hc3-Sinkhorn-specialize-headwise_gem.patch) |
| 37 | `v2` | [`be707fe5`](https://github.com/Maxrio9/project-maya/commit/be707fe5) | H57b: Wait-free `fetch_add` `BatchSlot` ring and templated `Workers::run` | [`0037-...patch`](patches/maya-v1.1.86/0037-hc-H57b-wait-free-fetch_add-BatchSlot-ring-and-templ.patch) |
| 38 | `v2` | [`6ef44dfd`](https://github.com/Maxrio9/project-maya/commit/6ef44dfd) | H59a: `vpshrdd+vpshufb` zero-spill `vnni_k8` and `X3Rows` stride padding (`FF+16`/`E+16`) | [`0038-...patch`](patches/maya-v1.1.86/0038-hc-H59a-vpshrdd-vpshufb-zero-spill-vnni_k8-and-X3Row.patch) |
| 39 | `v2` | [`c3cd5983`](https://github.com/Maxrio9/project-maya/commit/c3cd5983) | H59b: `win_gu` grid reorder, guarded `float4`/`uint2` IO, and single CUDA `pair_last` fence | [`0039-...patch`](patches/maya-v1.1.86/0039-hc-H59b-win_gu-grid-reorder-guarded-float4-uint2-IO-.patch) |

</details>

---

## Pinned Artifacts

| Component | Source | Pinned Revision / Commit |
|---|---|---|
| **Engine fork** | [`Maxrio9/project-maya`](https://github.com/Maxrio9/project-maya/tree/glm53-dflash-opt-v2) | Release [`glm53-dflash-opt-v2`](https://github.com/Maxrio9/project-maya/releases/tag/glm53-dflash-opt-v2) / [`c3cd5983`](https://github.com/Maxrio9/project-maya/commit/c3cd598384ed9f8056a6bcbf6f47e8b10f909128) (descendant of `v1` `96d04e27` on `mw00/project-maya` `v1.1.86` `38f1b77f`) |
| **Target model** | [`turboderp/GLM-5.3-Flash-exl3`](https://huggingface.co/turboderp/GLM-5.3-Flash-exl3/tree/4.05bpw) | Branch `4.05bpw` / `2a30229e67012798ba9f0cd832bb78abf4c363d5` |
| **Speculative drafter** | [`Anbeeld/GLM-5.3-Flash-DFlash2-GGUF`](https://huggingface.co/Anbeeld/GLM-5.3-Flash-DFlash2-GGUF) | `GLM-5.3-Flash-DFlash2-Q4_K_M.gguf` / `f3569acb7f9cee95e66d24442d75536eb00ab842` |

---

## Context Length, KV Cache & Concurrency

Why `256K` (`--max-context 262144`) runs at practically the same speed as `32K` on GLM-5.3-Flash:

- **Hybrid architecture = tiny KV footprint:** GLM-5.3-Flash uses `34` KDA linear-attention layers (fixed-size recurrent state) and only `11` DSA sparse-attention layers (`INT8` MLA latent cache). On our clean `v2` 256K build (`H59_rel_256k`), raising context **8× (`32K → 256K`)** only increased `state/KV` VRAM from `0.45 GB` → `0.76 GB`, leaving `85.00 GB` (`7,232` resident expert slots) in VRAM.
- **KV streaming beyond 32K works (`--kv-streaming on`):** Maya keeps a `32,768`-token window in VRAM (`--kv-resident`) and streams older latent blocks in system RAM (`~12 KB/token`, ~3.2 GB RAM at 256K). Verified again on **`v2` (`H59_rel_256k`)** with a **`73,844`-token needle-in-a-haystack test** (`line 420 / 2,800`, well outside the 32K VRAM ring): Maya served the `73,844`-token request in `24.54 s` end-to-end (`78.16%` of `73,326` block reads hit VRAM, `33.2 MiB` read from RAM), and recalled `"COBALT-FERN-8492"` verbatim ([receipt](receipts/runs/H59_rel_256k_needle45k.json)).
- **Output tokens:** The `512`-token cap in our benchmarks comes only from `speed_probe.py --max-tokens 512`; the server itself allows generation up to your configured `--max-context`.
- **Automatic prefix / conversation caching:** Maya snapshots and restores conversation KDA + KV state across turns by default (e.g. `849/850` cached tokens on repeated prefixes).
- **Concurrency (`--parallel 1` vs `2..8`):** Maya supports `--parallel 1..8`, **but automatically disables DFlash2 above `--parallel 1`**, falling back to built-in MTP and disabling KV streaming so concurrent contexts reside in VRAM. Everything benchmarked here targets **`--parallel 1` + DFlash2**.

---

## Quick Start

> Requirements on Linux: NVIDIA GPU (Ampere `sm_80` or newer; tuned/verified on Blackwell `sm_120`), CUDA toolkit, CMake `3.24+`, Ninja (recommended), C++20 compiler, Python `3.10+`, and sufficient GPU VRAM + system RAM to hold the ~152.6 GB EXL3 expert pool + ~3.2 GB RAM KV (at `256K`).

### 1. Clone and build the pinned Maya fork (`v2`)

```bash
git clone https://github.com/Maxrio9/glm-5.3-flash-maya-dflash-recipe.git
cd glm-5.3-flash-maya-dflash-recipe

# Preview build commands first:
./scripts/build-engine.sh --dry-run

# Clone Maxrio9/project-maya @ glm53-dflash-opt-v2 (c3cd5983) and build ./project-maya/build/maya:
./scripts/build-engine.sh --dir ./project-maya
```

*(Pass `--cuda-arch 120` for RTX PRO 6000 / RTX 50-series, or leave default `native` for your local GPU.)*

### 2. Set up Python environment & download/pack the model

Inside your `./project-maya` checkout, install Maya's Python environment and download + EXL3-pack GLM-5.3-Flash `4.05bpw` plus the DFlash2 drafter using Maya's built-in installer:

```bash
cd ./project-maya
./maya.sh --setup --model glm-exl3-4.05bpw --draft dflash2 --context 262144 --download-model --yes --no-start
```

This creates `.venv`, downloads pinned `turboderp/GLM-5.3-Flash-exl3` (`4.05bpw`) and `Anbeeld/GLM-5.3-Flash-DFlash2-GGUF`, SHA-256 checks the files, builds the `pack/` metadata, and generates your base config JSON. You can also adapt [`configs/maya-config.example.json`](configs/maya-config.example.json) directly by replacing the `<...>` placeholders (and pass `--force-fit` to `--setup` if Maya warns that your card is tight on VRAM for the requested context).

### 3. Launch with the optimized environment recipe

Back in `glm-5.3-flash-maya-dflash-recipe`:

```bash
# Inspect effective environment variables and launch command:
./scripts/start.sh --config /path/to/your-maya-config.json --dry-run

# Launch OpenAI/Anthropic-compatible API server on http://127.0.0.1:8080/v1:
./scripts/start.sh --config /path/to/your-maya-config.json
```

Optional overrides for your hardware:
- `--cpu-lane 52` — set `MAYA_GLM_CPU_LANE` explicitly (we tested `52` on a 28c/56t Xeon; leave unset to let Maya auto-detect/calibrate).
- `--no-ram-resident` — sets `MAYA_GLM_RAM_RESIDENT=0` if your system does not have enough free RAM to pin every non-VRAM expert (~75 GB RAM needed on a 96 GB GPU for `4.05bpw`).

---

## Tuning & Hardware Adjustments

All flags in [`configs/recipe.env`](configs/recipe.env) can be overridden per machine:

| Variable | Value here | Purpose | When to change on other machines |
|---|---:|---|---|
| `MAYA_GLM_DFLASH_GPU_STAGE` | `1` | Keep DFlash2 staging buffer in GPU VRAM instead of host pinned RAM | Usually helpful if ~170 MB VRAM is free |
| `MAYA_GLM_WIN_STAGGER` | `0` | Single-pass verify windows instead of 2-pass staggered dense weight reads | Keep `0` when CPU/GPU are balanced |
| `MAYA_EXL3_WIN_TOK` | `1` | CUDA EXL3 `K2=8` multi-token `win_tok=2/4` specialization | Safe lossless toggle; benchmark `0` vs `1` on older GPUs |
| `MAYA_GLM_WIN_KDA_FUSED` | `1` | Fused multi-token KDA prep + register-resident recurrence | Test `0` if debugging KDA issues on another arch |
| `MAYA_GLM_WIN_ROUTE_FUSED` / `GLOBAL` | `1` / `1` | Fused GPU router + 2-pass window-global dedup across draft tokens | Core speedup for DFlash2 windows |
| `MAYA_GLM_WIN_EARLY_ROUTE` | `1` | Hide shared-expert dense GEMV behind Pass-1 PCIe fetch wait (`v2`) | Test `0` if your PCIe fetch wait is near zero |
| `MAYA_GLM_WIN_ROUTE_PARX` / `PARW` | `1` / `1` | Overlapped parallel `rq->x` copy & warp-parallel route passes (`v2`) | Safe opt-in alongside `WIN_ROUTE_GLOBAL=1` |
| `MAYA_GLM_WIN_FETCH_OVERLAP` / `SMS` | `1` / `16` | Overlap async PCIe `moe_fetch_win` with resident GPU MoE using `16` SMs (`32 → 16` in `v2`) | Tune `SMS` for smaller GPUs or set `0` |
| `MAYA_GLM_WIN_PCIE_PROMO_ONLY` / `CAP` | `1` / `2` | Keep cold non-promoting misses off PCIe to protect host DDR5 BW | Critical on 1-socket Xeon + PCIe Gen5 sharing DDR5; may differ on dual-socket or PCIe Gen4 |
| `MAYA_GLM_WIN_CPU_MERGE` / `PIN_1S` | `1` / `1` | Deduplicate CPU experts per window + 1-socket 1-to-1 physical+SMT thread pinning (`v2`) | Set `0` on multi-socket NUMA systems if cross-socket stalls occur |
| `MAYA_GLM_X3_OVERSUB` | `2` | Oversubscribe CPU `x3_jobs` across slices (`0..4`, `2` best at `T=52`, `v2`) | Set `0` if using fewer threads or different CPU lane |
| `MAYA_GLM_RAM_RESIDENT` | `1` | Require all non-VRAM experts to fit in pinned RAM (0 disk waits) | **Set `0`** if your host RAM cannot pin every non-VRAM expert |
| `MAYA_GLM_CPU_LANE` | *(unset; `52` tested)* | Override CPU worker thread count for EXL3 CPU lane | Auto-detected when unset; tune to your core/SMT topology |

*(`v2` bit-exact default-on paths `MAYA_GLM_DFLASH_FUSED`, `MAYA_GLM_DFLASH_GRAPH`, `MAYA_GLM_WIN_FUSE_COMBINE`, `MAYA_GLM_KDA_WIN_SPLIT`, `MAYA_GLM_MV_BF16_W1`, and `MAYA_GLM_WIN_DSA_PREP_BATCH` are active automatically and can be disabled individually with `=0`.)*

---

## Honest Quality, Parity & Limitations

- **Greedy parity (`receipts/check_parity.py`):**
  - **`H59b_x3gpu` (`v2`, 32K) vs `H26_ctrl` (`v1` PR cutoff, 32K):** **8 / 8 exact bit-identical**.
  - **`H59_rel_256k` (`v2`, 256K clean release) vs `H23_rel_256k` (`v1`, 256K clean release):** **8 / 8 exact bit-identical**.
  - **`H59_rel_256k` (256K) vs `H59b_x3gpu` (32K) and `B0` (stock `v1.1.86`):** **4 / 8 exact bit-identical** (`structured` 2/2 and `edit` 2/2 exact; `code` and `prose` diverged only in floating-point accumulation order across GPU/CPU expert placement — `7,232` vs `7,258` vs `7,280` VRAM slots).
- **What was NOT verified yet:**
  - Concurrent multi-user load (`--parallel > 1`, where Maya switches from DFlash2 to MTP).
  - Full `256K` prompt fill beyond `73,844` tokens or extended multi-turn `256K` soaks.
  - Non-Blackwell GPUs, multi-GPU splits, <128 GB host RAM (`MAYA_GLM_RAM_RESIDENT=0`), non-VBMI2 CPUs, AMD HIP/ROCm (static [`tools/check_hip_compat.py`](https://github.com/Maxrio9/project-maya/blob/glm53-dflash-opt-v2/tools/check_hip_compat.py) passed on `c3cd5983`), or Windows builds.

See [`receipts/BENCHMARKS.md`](receipts/BENCHMARKS.md), [`receipts/THEORY.md`](receipts/THEORY.md), and raw run logs in [`receipts/runs/`](receipts/runs) for full milestone numbers.

---

## Credits & License

- **Upstream Engine:** [`mw00/project-maya`](https://github.com/mw00/project-maya) (Peasant Smith & contributors, Niko1221 / Strata)
- **Model & Quants:** Z.ai ([`GLM-5.3-Flash`](https://huggingface.co/zai-org/GLM-5.3-Flash)), turboderp ([`GLM-5.3-Flash-exl3` `4.05bpw`](https://huggingface.co/turboderp/GLM-5.3-Flash-exl3)), Anbeeld ([`GLM-5.3-Flash-DFlash2-GGUF`](https://huggingface.co/Anbeeld/GLM-5.3-Flash-DFlash2-GGUF))
- **License:** MIT — see [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE).
