![GLM-5.3-Flash + DFlash2 Project Maya Optimization Preview](assets/preview-banner.png)

# GLM-5.3-Flash + DFlash2 on Project Maya — Lossless Speedup Recipe & Receipts

Run **GLM-5.3-Flash** (`turboderp/GLM-5.3-Flash-exl3` @ `4.05bpw`, ~152.6 GB experts) with **Anbeeld DFlash2 Q4_K_M** speculative decoding up to **2.24× faster on code (`50.91 → 113.95 tok/s`)**, **`100.6–103.2 tok/s` on edits (`171.6–185.8 tok/s` pure decode)**, and **`256K` context enabled**, using our public fork of [Project Maya](https://github.com/Maxrio9/project-maya/tree/glm53-dflash-opt-v1) (`v1.1.86` + 12 lossless commits at tag [`glm53-dflash-opt-v1`](https://github.com/Maxrio9/project-maya/releases/tag/glm53-dflash-opt-v1)).

> [!WARNING]
> **Single-System Hardware & Portability Disclaimer**
>
> All benchmarks, environment defaults, and receipts in this repository were developed and measured on **one specific workstation**:
> - **GPU:** NVIDIA RTX PRO 6000 Blackwell Workstation Edition (`96 GB` GDDR7, `sm_120`, `600 W`)
> - **CPU / RAM:** Intel Xeon w7-3465X (`1` socket, `28 cores / 56 threads`, **AVX-512 VBMI2**), `128 GB` 8-channel DDR5-4800
> - **OS / Stack:** Linux `x86_64`, NVIDIA driver `580.178.04`, CUDA `13.1.115`, single-user (`--parallel 1`)
>
> **If you run this on different hardware, we do not know whether it will build cleanly, fit in RAM, or deliver the same (or any) speedup.** Several tuning knobs in [`configs/recipe.env`](configs/recipe.env) assume this machine's topology — notably `sm_120` shared-memory sizing, AVX-512 VBMI2 CPU kernels, 1-socket `MAYA_GLM_WIN_CPU_MERGE=1`, ~75 GB of spare system RAM for `MAYA_GLM_RAM_RESIDENT=1`, and single-socket DDR5-vs-PCIe tradeoffs. Always verify on your own system and adjust the flags noted in [Tuning & Hardware Adjustments](#tuning--hardware-adjustments).

---

## Measured Results (Single-User Greedy, `speed_probe.py`)

Measured with `thinking off`, `--max-tokens 512`, `--repeats 2`, `--concurrency 1`, identical `4.05 bpw` EXL3 weights and `Q4_K_M` DFlash2 drafter (`B0` stock baseline at `32K` vs optimized fork at `32K` and clean release rebuild at **`256K`**):

| Workload | Plain decode (`S0`, no drafter, 32K) | Stock Maya `v1.1.86` + DFlash2 (`B0`, 32K) | Optimized 32K (`H22a` / `H23a`) | **Clean Release Build @ 256K (`H23_rel_256k`)** | Pure Engine Decode (Peak) | Speedup vs Stock `v1.1.86` |
|---|---:|---:|---:|---:|---:|---:|
| **Code** | 54.42 | 50.91 | **113.95** / 113.40 | **111.64 tok/s** | **126.0 tok/s** | **2.24×** (32K) / **2.19×** (256K) |
| **Edit*** | 53.21 | 56.19 | **103.16** / 103.10 | **100.62 tok/s** | **185.8 tok/s** (`171.6` @ 256K) | **1.84×** (32K) / **1.79×** (256K) |
| **Prose** | 59.68 | 59.00 | **84.13** / 82.15 | **82.80 tok/s** | **96.8 tok/s** | **1.43×** (32K) / **1.40×** (256K) |
| **Structured** | 30.18 | 21.94 | 44.57 / **46.09** | **45.47 tok/s** | — | **2.10×** (32K) / **2.07×** (256K) |
| **Aggregate / Stream (`c=1`)** | 52.24 / 46.71 | 46.70 / 41.29 | **92.71** / **82.11** | **88.71 / 78.58** | — | **1.99× agg** |

*\*`speed_probe.py`'s `edit` decode number includes ~1.7 s of 1,141-token prompt prefill because Maya emits an empty SSE role chunk at `t=0`. The engine's internal `glm stat` timer measures warm rep2 `edit` generation at `180.8–185.8 tok/s` (32K) and `171.6 tok/s` (256K).*

### Why Stock Maya + DFlash2 Ran Backwards — And How It Flipped

<p align="center">
  <img src="assets/hero-overtake.png" alt="GLM-5.3-Flash Stock vs Optimized Leaderboard Flip" width="760">
</p>

On stock Maya `v1.1.86` with DFlash2, **Prose (`59.0 tok/s`) beat Code (`50.9 tok/s`)** — and DFlash2 actually *trailed* plain non-speculative decode (`54.4 tok/s`) on 3 of 4 workloads due to:
1. An **8-slot GPU scratch pool** overflowing and throwing away drafted batches on 38% of windows (`#1402` → **16 slots, 0% rollbacks**).
2. **Double-reading dense weights & KDA overhead** across staggered 2-pass windows, plus missing CUDA graphs and host-RAM DFlash2 staging round-trips (`H3`, `H4`, `H6`, `H7`, `WIN_STAGGER=0`).
3. **PCIe / DDR5 memory contention:** Cold RAM-tier expert misses fetched over Gen5 PCIe stole shared host memory controller bandwidth from CPU threads (`PROMO_ONLY=1` + `WIN_ROUTE_GLOBAL=1` + `WIN_FETCH_OVERLAP=1` cut `moe_fetch_wait` ~4× while *raising* VRAM hit rate to `86–94%`).
4. **Per-token CPU expert re-reads:** Enabling 1-socket `win_cpu_merged` (`H18`) + bit-exact AVX-512 VBMI2 zero-spill `vnni_k8` kernels (`H13`, `H19`) cut CPU barrier wait **3.2×** (`9.1 → 2.8 ms/window`) and nearly doubled effective DDR5 throughput (`70 → 136 GB/s`).

<details>
<summary>Deep Technical Architecture Diagram & Commit Breakdown (12 commits on <code>v1.1.86</code>)</summary>

<p align="center">
  <img src="assets/architecture-blueprint.png" alt="Technical Architecture Blueprint of the 7+ Engine Upgrades" width="760">
</p>

All 12 commits sit cleanly atop [`mw00/project-maya` `v1.1.86` (`38f1b77f`)](https://github.com/mw00/project-maya/commit/38f1b77f) in [`Maxrio9/project-maya` (`glm53-dflash-opt-v1`)](https://github.com/Maxrio9/project-maya/tree/glm53-dflash-opt-v1), and are also archived as `git format-patch` files in [`patches/maya-v1.1.86/`](patches/maya-v1.1.86):

| # | Commit | Summary | Patch File |
|---:|---|---|---|
| 1 | [`a18bdfb3`](https://github.com/Maxrio9/project-maya/commit/a18bdfb3) | Base `v1.1.86` + 16 verify scratch slots + 40 KDA CUDA graphs active with DFlash2 | [`0001-...patch`](patches/maya-v1.1.86/0001-hc-base-v1.1.86-PR-1402-16-scratch-PR-1403-40-KDA-gr.patch) |
| 2 | [`1348afac`](https://github.com/Maxrio9/project-maya/commit/1348afac) | H2: Adaptive verify-window CPU/PCIe split (`MAYA_GLM_WIN_ALLCPU_MAX_T`) | [`0002-...patch`](patches/maya-v1.1.86/0002-hc-H2-adaptive-window-all-CPU-split-MAYA_GLM_WIN_ALL.patch) |
| 3 | [`5a753978`](https://github.com/Maxrio9/project-maya/commit/5a753978) | H3 + H4: GPU-local DFlash2 staging ring + skip empty `moe_wait`/`moe_fetch` launches | [`0003-...patch`](patches/maya-v1.1.86/0003-hc-H3-GPU-local-dflash-stage-H4-skip-empty-moe_wait-.patch) |
| 4 | [`efb604d2`](https://github.com/Maxrio9/project-maya/commit/efb604d2) | H6: CUDA EXL3 `win_tok` 2/4 specialization + configurable `WIN_STAGGER_MIN_T` | [`0004-...patch`](patches/maya-v1.1.86/0004-hc-H6-EXL3-win_tok-2-4-on-CUDA-MAYA_GLM_WIN_STAGGER_.patch) |
| 5 | [`32b0347b`](https://github.com/Maxrio9/project-maya/commit/32b0347b) | H7: Fused multi-token KDA prep + register-resident recurrence (`MAYA_GLM_WIN_KDA_FUSED`) | [`0005-...patch`](patches/maya-v1.1.86/0005-hc-H7-fused-multi-token-KDA-prep-register-resident-r.patch) |
| 6 | [`097e93ba`](https://github.com/Maxrio9/project-maya/commit/097e93ba) | H12a: Batched route-first + scratch expert dedup + async `moe_fetch_win` | [`0006-...patch`](patches/maya-v1.1.86/0006-hc-H12a-batched-route-first-scratch-expert-dedup-moe.patch) |
| 7 | [`c731dce9`](https://github.com/Maxrio9/project-maya/commit/c731dce9) | H12b: Overlap async `moe_fetch_win` with resident `exl3::win_experts` | [`0007-...patch`](patches/maya-v1.1.86/0007-hc-H12b-overlap-async-moe_fetch_win-with-resident-ex.patch) |
| 8 | [`9921fc05`](https://github.com/Maxrio9/project-maya/commit/9921fc05) | H13: Bit-exact AVX-512 VBMI2 4-group transpose + 2-tile unpack for EXL3 `K2=8` | [`0008-...patch`](patches/maya-v1.1.86/0008-hc-H13-bit-exact-AVX-512-VBMI2-4-group-transpose-2-t.patch) |
| 9 | [`c9acf438`](https://github.com/Maxrio9/project-maya/commit/c9acf438) | H15: Fused multi-token `moe_route_win` kernel | [`0009-...patch`](patches/maya-v1.1.86/0009-hc-H15-fused-multi-token-moe_route_win-kernel-MAYA_G.patch) |
| 10 | [`17300eb4`](https://github.com/Maxrio9/project-maya/commit/17300eb4) | H18: Enable `win_cpu_merged` verify-window deduplication on 1-socket hosts | [`0010-...patch`](patches/maya-v1.1.86/0010-hc-H18-enable-win_cpu_merged-verify-window-deduplica.patch) |
| 11 | [`2734ef78`](https://github.com/Maxrio9/project-maya/commit/2734ef78) | H19 + H20: Zero-spill `vnni_k8` (`N=2..8`) + 2-pass window-global router (`PROMO_ONLY`) | [`0011-...patch`](patches/maya-v1.1.86/0011-hc-H19-zero-spill-vnni_k8-N-2.8-H20-2-pass-window-gl.patch) |
| 12 | [`96d04e27`](https://github.com/Maxrio9/project-maya/commit/96d04e27) | H23: `sm_120` 4 KB `BlockSmem` union + 40-reg 6-block occupancy for EXL3 `K2=8` | [`0012-...patch`](patches/maya-v1.1.86/0012-hc-H23-sm_120-4KB-BlockSmem-union-40-reg-6-block-occ.patch) |

</details>

---

## Pinned Artifacts

| Component | Source | Pinned Revision / Commit |
|---|---|---|
| **Engine fork** | [`Maxrio9/project-maya`](https://github.com/Maxrio9/project-maya/tree/glm53-dflash-opt-v1) | Tag `glm53-dflash-opt-v1` / [`96d04e27`](https://github.com/Maxrio9/project-maya/commit/96d04e27381fb1c8c2f7e3b24c01a0a4f9b9ea96) (based on `mw00/project-maya` `v1.1.86` `38f1b77f`) |
| **Target model** | [`turboderp/GLM-5.3-Flash-exl3`](https://huggingface.co/turboderp/GLM-5.3-Flash-exl3/tree/4.05bpw) | Branch `4.05bpw` / `2a30229e67012798ba9f0cd832bb78abf4c363d5` |
| **Speculative drafter** | [`Anbeeld/GLM-5.3-Flash-DFlash2-GGUF`](https://huggingface.co/Anbeeld/GLM-5.3-Flash-DFlash2-GGUF) | `GLM-5.3-Flash-DFlash2-Q4_K_M.gguf` / `f3569acb7f9cee95e66d24442d75536eb00ab842` |

---

## Context Length, KV Cache & Concurrency

Why `256K` (`--max-context 262144`) runs at practically the same speed as `32K` on GLM-5.3-Flash:

- **Hybrid architecture = tiny KV footprint:** GLM-5.3-Flash uses `34` KDA linear-attention layers (fixed-size recurrent state) and only `11` DSA sparse-attention layers (`INT8` MLA latent cache). On our clean 256K build, raising context **8× (`32K → 256K`)** only increased `state/KV` VRAM from `0.45 GB` → `0.76 GB`, leaving `85.00 GB` (`7,232` resident expert slots) in VRAM.
- **KV streaming beyond 32K works (`--kv-streaming on`):** Maya keeps a `32,768`-token window in VRAM (`--kv-resident`) and streams older latent blocks in system RAM (`~12 KB/token`, ~3.2 GB RAM at 256K). Verified with a **`73,844`-token needle-in-a-haystack test** (`line 420 / 2,800`, well outside the 32K VRAM ring): prefill ran at `~3,039 tok/s` end-to-end (`24.3 s`), Maya actively read `33.3 MiB` of streamed KV from RAM, and recalled `"COBALT-FERN-8492"` verbatim ([receipt](receipts/runs/H23_rel_256k_needle45k.json)).
- **Output tokens:** The `512`-token cap in our benchmarks comes only from `speed_probe.py --max-tokens 512`; the server itself allows generation up to your configured `--max-context`.
- **Automatic prefix / conversation caching:** Maya snapshots and restores conversation KDA + KV state across turns by default (e.g. `851/852` cached tokens on repeated prefixes).
- **Concurrency (`--parallel 1` vs `2..8`):** Maya supports `--parallel 1..8`, **but automatically disables DFlash2 above `--parallel 1`**, falling back to built-in MTP and disabling KV streaming so concurrent contexts reside in VRAM. Everything benchmarked here targets **`--parallel 1` + DFlash2**.

---

## Quick Start

> Requirements on Linux: NVIDIA GPU (Ampere `sm_80` or newer; tuned/verified on Blackwell `sm_120`), CUDA toolkit, CMake `3.24+`, Ninja (recommended), C++20 compiler, Python `3.10+`, and sufficient GPU VRAM + system RAM to hold the ~152.6 GB EXL3 expert pool + ~3.2 GB RAM KV (at `256K`).

### 1. Clone and build the pinned Maya fork

```bash
git clone https://github.com/Maxrio9/glm-5.3-flash-maya-dflash-recipe.git
cd glm-5.3-flash-maya-dflash-recipe

# Preview build commands first:
./scripts/build-engine.sh --dry-run

# Clone Maxrio9/project-maya @ glm53-dflash-opt-v1 (96d04e27) and build ./project-maya/build/maya:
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
| `MAYA_GLM_WIN_FETCH_OVERLAP` / `SMS` | `1` / `32` | Overlap async PCIe expert fetch with resident GPU MoE compute | Lower `SMS` or set `0` if SM count is small |
| `MAYA_GLM_WIN_PCIE_PROMO_ONLY` / `CAP` | `1` / `2` | Keep cold non-promoting misses off PCIe to protect host DDR5 BW | Critical on 1-socket Xeon + PCIe Gen5 sharing DDR5; may behave differently on dual-socket or PCIe Gen4 |
| `MAYA_GLM_WIN_CPU_MERGE` | `1` | Deduplicate CPU-tier experts across verify windows on 1-socket hosts | Set `0` if cross-socket NUMA traffic regresses latency |
| `MAYA_GLM_RAM_RESIDENT` | `1` | Require all non-VRAM experts to fit in pinned RAM (0 disk waits) | **Set `0`** if your host RAM cannot pin every non-VRAM expert |
| `MAYA_GLM_CPU_LANE` | *(unset; `52` tested)* | Override CPU worker thread count for EXL3 CPU lane | Auto-detected when unset; tune to your core/SMT topology |

---

## Honest Quality, Parity & Limitations

- **Greedy parity (`receipts/check_parity.py`):**
  - `H23a` (HEAD `96d04e27`, 32K) vs `H22a` (32K): **8 / 8 exact bit-identical**.
  - `H23_rel_256k` (256K clean release) vs `H23a` (32K) and `B0` (stock `v1.1.86`): **4 / 8 exact bit-identical** (`structured` 2/2 and `edit` 2/2 exact; `code` and `prose` diverged only in floating-point accumulation order across GPU/CPU expert placement — `7,232` vs `7,258` vs `7,280` VRAM slots).
- **What was NOT verified yet:**
  - Concurrent multi-user load (`--parallel > 1`, where Maya switches from DFlash2 to MTP).
  - Full `256K` prompt fill beyond `73,844` tokens or extended multi-turn `256K` stability soaks.
  - Non-Blackwell GPUs, multi-GPU splits, <128 GB RAM systems (`MAYA_GLM_RAM_RESIDENT=0`), non-VBMI2 CPUs, AMD ROCm/HIP runtime (static [`tools/check_hip_compat.py`](https://github.com/Maxrio9/project-maya/blob/glm53-dflash-opt-v1/tools/check_hip_compat.py) passed on `96d04e27`), or Windows builds.

See [`receipts/BENCHMARKS.md`](receipts/BENCHMARKS.md), [`receipts/THEORY.md`](receipts/THEORY.md), and raw run logs in [`receipts/runs/`](receipts/runs) for full milestone numbers.

---

## Credits & License

- **Upstream Engine:** [`mw00/project-maya`](https://github.com/mw00/project-maya) (Peasant Smith & contributors, Niko1221 / Strata)
- **Model & Quants:** Z.ai ([`GLM-5.3-Flash`](https://huggingface.co/zai-org/GLM-5.3-Flash)), turboderp ([`GLM-5.3-Flash-exl3` `4.05bpw`](https://huggingface.co/turboderp/GLM-5.3-Flash-exl3)), Anbeeld ([`GLM-5.3-Flash-DFlash2-GGUF`](https://huggingface.co/Anbeeld/GLM-5.3-Flash-DFlash2-GGUF))
- **License:** MIT — see [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE).
