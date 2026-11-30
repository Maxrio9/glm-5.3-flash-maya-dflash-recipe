# Benchmark Receipts & Hill-Climb Ledger

All measurements in this repository come from **one specific Linux workstation** running [`Maxrio9/project-maya` at tag `glm53-dflash-opt-v1`](https://github.com/Maxrio9/project-maya/tree/glm53-dflash-opt-v1) (`96d04e27381fb1c8c2f7e3b24c01a0a4f9b9ea96`) on top of upstream [`mw00/project-maya` `v1.1.86`](https://github.com/mw00/project-maya/commit/38f1b77f).

> **Portability notice:** Results on different GPUs, PCIe topologies, system RAM sizes/speeds, CPU ISAs, Windows, or ROCm will differ and have not been measured here.

---

## Test Rig & Pinned Artifacts

- **GPU:** NVIDIA RTX PRO 6000 Blackwell Workstation Edition (96 GB GDDR7, `sm_120`, 600 W power limit, NVIDIA driver `580.178.04`, CUDA `13.1.115`)
- **CPU:** Intel Xeon w7-3465X (1 socket, 28 cores / 56 threads, AVX-512F/BW/VL/VBMI/VBMI2/VNNI, 128 GB 8-channel DDR5-4800)
- **OS:** Linux (`x86_64`)
- **Target weights:** `turboderp/GLM-5.3-Flash-exl3` (`4.05bpw`, revision `2a30229e67012798ba9f0cd832bb78abf4c363d5`, 12,096 experts / 152.6 GB total)
- **Speculative drafter:** `Anbeeld/GLM-5.3-Flash-DFlash2-GGUF` / `GLM-5.3-Flash-DFlash2-Q4_K_M.gguf` (revision `f3569acb7f9cee95e66d24442d75536eb00ab842`, 697 MB)
- **Harness (`speed_probe.py`):** single-user greedy (`temperature=0`), thinking off, `--max-tokens 512`, `--repeats 2`, `--concurrency 1`

---

## Clean Release 256K Verification (`glm53-dflash-opt-v1`)

Built cleanly from GitHub at commit `96d04e27` into `/data/engines/maya-release-v1` with `-DMAYA_ENABLE_CUDA=ON -DCMAKE_CUDA_ARCHITECTURES=120 -DMAYA_BUILD_TESTS=OFF`, configured with `--max-context 262144 --kv-streaming on --parallel 1`:

- **Memory placement (`H23_rel_256k`):**
  - Dense weights in VRAM: `6.22 GB`
  - `state/KV (262144 ctx)`: `0.76 GB` VRAM (only `+0.31 GB` vs `0.45 GB` at 32K)
  - VRAM resident expert pool: `85.00 GB` (`7,232` slots across layers `0..44`)
  - Pinned host RAM tier: `75.13 GB` (`6,392` slots — `RAM-resident verified: all 12096 experts are in VRAM or pinned RAM`)
  - DFlash2 drafter on GPU: `717 MB` (`block=8`, context ring `window=2048`)
- **KV-streaming needle check beyond the 32,768-token VRAM ring ([`runs/H23_rel_256k_needle45k.json`](runs/H23_rel_256k_needle45k.json)):**
  - Prompt length: `73,844` tokens (read in `24.3 s`, `~3,039 tok/s` average; `3,119–3,201 tok/s` per 16K prefill chunk)
  - Needle planted at line `420 / 2,800` (~15% depth, ~62.8K tokens before the question — evicted from the 32,768-token VRAM KV window into streamed RAM KV)
  - Engine telemetry: `glm kv: KV streaming: 78.09% of 73326 block reads hit VRAM, 33.3 MiB read from RAM`
  - Result: exact recall (`"COBALT-FERN-8492"`) in `24.6 s` total end-to-end (`exact_match: true`, `7 of 9 drafts accepted`)

---

## Progression Summary (`speed_probe.py`, `tok/s`)

Raw receipt files for key checkpoints live in [`runs/`](runs/). Note that `edit` probe decode includes ~1.7 s of 1,141-token prompt prefill because Maya streams an initial role chunk at `t=0`; pure engine decode rates logged by Maya after prefill are called out separately below.

| Checkpoint | Notes | Context | Code | Prose | Structured | Edit | Agg / Stream (c=1) |
|---|---|---:|---:|---:|---:|---:|---|
| `S0_plain_7280` | Plain decode (no DFlash2 drafter) | 32K | 54.42 | 59.68 | 30.18 | 53.21 | 52.24 / 46.71 |
| `B0_v1186_default` ([log](runs/B0_v1186_default.txt)) | Stock Maya `v1.1.86` + DFlash2 (`38f1b77f`) | 32K | 50.91 | 59.00 | 21.94 | 56.19 | 46.70 / 41.29 |
| `PR1_v1186_scratch16` | Expand verify scratch pool 8 → 16 slots | 32K | 68.16 | 58.28 | 29.71 | 68.30 | 57.33 / 50.00 |
| `H2c_maxt8` | Adaptive verify-window CPU split (`T<=8`) | 32K | 79.71 | 70.26 | 32.44 | 59.19 | 62.44 / 56.45 |
| `H4b_skipwf_gpustage` | GPU-local DFlash2 staging + skip empty wait/fetch | 32K | 80.05 | 70.40 | 33.15 | 59.43 | 62.78 / 57.21 |
| `H6a_wintok1` | CUDA EXL3 `win_tok` specialization (`K2=8`) | 32K | 81.57 | 69.47 | 32.90 | 60.62 | 62.43 / 56.96 |
| `H9b_nostag_defplan` | Single-pass verify windows (`WIN_STAGGER=0`) + KDA fused | 32K | 83.04 | 76.99 | 32.67 | 80.86 | 71.00 / 62.09 |
| `H12b1_overlap24_def` | Batched route-first + async PCIe/EXL3 overlap | 32K | 94.15 | 79.33 | 35.65 | 92.10 | 79.30 / 69.15 |
| `H13a_k8vbmi2_retime` | Bit-exact AVX-512 VBMI2 4-group EXL3 CPU `vnni_k8` | 32K | 96.89 | 80.39 | 36.19 | 93.80 | 80.47 / 70.02 |
| `H15a_routefused_prom2` | Fused multi-token `moe_route_win` GPU kernel | 32K | 97.75 | 80.84 | 35.17 | 95.98 | 82.82 / 72.17 |
| `H18a_cpumerge` ([log](runs/H18a_cpumerge.txt)) | 1-socket `win_cpu_merged` window CPU dedup | 32K | 108.35 | 83.98 | 36.13 | 101.01 | 85.75 / 74.43 |
| `H20a_global_cap2_promonly` ([log](runs/H20a_global_cap2_promonly.txt)) | Zero-spill `vnni_k8` + 2-pass global router (`PROMO_ONLY=1`) | 32K | 113.49 | 82.47 | 38.73 | 103.18 | 89.47 / 77.84 |
| `H22a_smt52` ([log](runs/H22a_smt52.txt)) | Champion pre-H23: `MAYA_GLM_CPU_LANE=52` (SMT2) | 32K | **113.95** | **84.13** | 44.57 | **103.16** | **92.71 / 82.11** |
| `H23a_sm120_6blk_4k` ([log](runs/H23a_sm120_6blk_4k.txt)) | **Pinned HEAD (`96d04e27`)** w/ `sm_120` 6-blk EXL3 | 32K | 113.40 | 82.15 | **46.09** | 103.10 | 88.59 / 78.26 |
| `H23_rel_256k` ([log](runs/H23_rel_256k.txt)) | **Pinned HEAD (`96d04e27`) clean build @ 256K** | **256K** | **111.64** | **82.80** | **45.47** | **100.62** | **88.71 / 78.58** |

### Pure Engine Decode (Excluding HTTP / Prefill)
Logged directly by the Maya engine (`glm stat: decode ... | [maya] done: ...`) across the 512-token and multi-hundred-token `speed_probe.py` completions:
- **`H20a` (32K):** `code` rep1 `126.0 tok/s`, warm `edit` rep2 `185.8 tok/s`, `prose` rep2 `96.8 tok/s`
- **`H22a` (32K):** `code` rep1 `123.6 tok/s` (`117.3` rep2), warm `edit` rep2 `180.8 tok/s` (`138.4` rep1)
- **`H23a` (32K):** `code` rep1 `124.6 tok/s` (`116.6` rep2), warm `edit` rep2 `181.5 tok/s` (`137.7` rep1)
- **`H23_rel_256k` (256K):** `code` rep1 `120.0 tok/s` (`115.9` rep2), warm `edit` rep2 `171.6 tok/s` (`136.5` rep1)

---

## Greedy Output Parity (`receipts/check_parity.py`)

Checked byte-for-byte text equality across the 8 `single`-phase requests in `speed_probe.py` (2 repeats × 4 workloads):

- **`H23a` (32K) vs `H22a` (32K):** **8 / 8 exact bit-identical**
- **`H23_rel_256k` (256K) vs `H23a` (32K):** **4 / 8 exact bit-identical** (`structured` 2/2 and `edit` 2/2 exact; `code` and `prose` diverged slightly because 256K KV allocation shifted VRAM expert cache slots from `7,258` to `7,232`, altering floating-point GPU-vs-CPU expert reduction order)
- **`H23_rel_256k` (256K) and `H23a` (32K) vs `B0_v1186_default` (stock `v1.1.86`):** **4 / 8 exact bit-identical** (`structured` 2/2 and `edit` 2/2 exact; `code` and `prose` diverged in FP accumulation order across GPU/CPU kernels, while remaining non-degenerative and well-formed across 512 tokens)

No quality shortcuts (no KV truncation, no lowered expert quantization, no relaxed draft pruning) were added.

---

## What Was Not Tested

- **Concurrency `--parallel > 1`:** Maya automatically disables DFlash2 above `--parallel 1`, switches to MTP, and disables KV streaming; our 12 commits were tuned only for `--parallel 1` + DFlash2.
- **Full 256K context saturation (`>74K`–`256K` prompts or multi-turn 256K soaks):** Tested up to `73,844` tokens via streamed RAM KV.
- **Other hardware / backends:** Non-Blackwell NVIDIA cards (`sm_80`/`sm_89`/`sm_90`), multi-GPU splits, <128 GB host RAM (`MAYA_GLM_RAM_RESIDENT=0`), CPUs without AVX-512 VBMI2, AMD HIP/ROCm, and Windows builds were not benchmarked (`python3 tools/check_hip_compat.py` passed statically on `96d04e27`).
