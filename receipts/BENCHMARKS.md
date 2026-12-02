# Benchmark Receipts & Hill-Climb Ledger (`v1`, `v2` & `v3`)

All measurements in this repository come from **one specific Linux workstation** running [`Maxrio9/project-maya` up to release `glm53-dflash-opt-v3`](https://github.com/Maxrio9/project-maya/releases/tag/glm53-dflash-opt-v3) (`2cae96bdbfb03e633f37cf4c412eec371433387c`), building atop [`glm53-dflash-opt-v2`](https://github.com/Maxrio9/project-maya/releases/tag/glm53-dflash-opt-v2) (`c3cd5983`), [`glm53-dflash-opt-v1`](https://github.com/Maxrio9/project-maya/tree/glm53-dflash-opt-v1) (`96d04e27`), and upstream [`mw00/project-maya` `v1.1.86`](https://github.com/mw00/project-maya/commit/38f1b77f).

> **Portability notice:** Results on different GPUs, PCIe topologies, system RAM sizes/speeds, CPU ISAs (AVX-512 VBMI2 / Intel AMX-BF16), Windows, or ROCm will differ and have not been measured here.

---

<a id="v3-concurrency-prefill--single-parity-pc_probepy"></a>

## `v3` Concurrency, Prefill & Single Parity (`pc_probe.py`)

Measured with `pc_probe.py` (`greedy`, `thinking off`, `4.05bpw` + `DFlash2 Q4_K_M`, `2cae96bd` / `63495723` / `09439eb7` vs `BS*` Stock `v1.1.86` and `BV*` `v2` `c3cd5983`):

### Multi-User Concurrency (`--parallel 8` + DFlash2, `32K` ctx)

| Run / Receipt | Engine Commit & Profile | `c=1` agg / stream | `c=2` agg | `c=4` agg | `c=8` agg | `c=8` stream | `c=8` p95 TTFT | Spec Acc / Errs |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| `BS2_concur_dflash` ([log](runs/BS2_concur_dflash.txt)) | Stock `v1.1.86` (`38f1b77f`, DFlash disabled >1) | 42.81 / 39.66 | 55.16 | 55.28 | 59.97 | 8.23 | *(empty chunk)* | 0 errs |
| `BV2_concur_dflash` ([log](runs/BV2_concur_dflash.txt)) | `v2` (`c3cd5983`) | 45.95 / 53.02 | 59.92 | 60.72 | 66.93 | 10.01 | 4.24 s | 0 errs |
| `C12v3_concur_def` ([log](runs/C12v3_concur_def.txt)) | `v3` (`a6d2a67f`, `LANE=52`, `AMX=0`) | 86.35 / 101.39 | 141.18 | 146.30 | **164.73** | **30.05** | **1.00 s** | 96.8% / 0 errs |
| `C13v2_concur_def` ([log](runs/C13v2_concur_def.txt)) | `v3` (`63495723`, `LANE=52`, `AMX=0`) | 84.46 / 99.57 | 141.07 | 144.82 | 158.08 | 27.89 | 1.09 s | 97.3% / 0 errs |
| **`C13v2_concur_amx`** ([log](runs/C13v2_concur_amx.txt)) | **`v3` (`63495723`, `LANE=28`, `AMX=1`)** | 84.68 / 99.82 | **141.26** | **147.12** | **166.57** | 28.78 | 1.14 s | 97.2% / 0 errs |
| `C16_concur` ([log](runs/C16_concur.txt)) | `v3` `2cae96bd` + `cols64` (`LANE=28`, `AMX=1`) | **88.09 / 103.97** | 139.16 | 146.79 | 164.00 | 28.45 | 1.17 s | 97.3% / 0 errs |

### Long-Prompt Concurrency (~`1.5K`-word cold prompts, `128` out, `--parallel 8`)

| Run / Receipt | Engine Commit & Profile | `c=1` agg / stream | `c=2` agg | `c=4` agg | `c=8` agg | `c=8` stream | `c=8` p95 TTFT | Spec Acc / Errs |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| `BS4_concur_long` ([log](runs/BS4_concur_long.txt)) | Stock `v1.1.86` (`38f1b77f`) | 30.88 / 54.04 | 35.52 | 38.35 | 40.41 | 7.98 | 14.77 s | 0 errs |
| `BV4_concur_long` ([log](runs/BV4_concur_long.txt)) | `v2` (`c3cd5983`) | 32.93 / 61.00 | 38.03 | 39.35 | 42.04 | 8.58 | 14.78 s | 0 errs |
| **`C13v2_long_amx`** ([log](runs/C13v2_long_amx.txt)) | **`v3` (`63495723`, `LANE=28`, `AMX=1`)** | 58.23 / 97.12 | **84.01** | **91.09** | **98.59** | 19.36 | **6.05 s** | 96.6% / 0 errs |
| `C16_concur_long` ([log](runs/C16_concur_long.txt)) | `v3` `2cae96bd` + `cols64` (`LANE=28`, `AMX=1`) | **58.39** / 95.68 | 79.62 | 88.11 | 97.44 | **19.48** | 6.07 s | 96.0% / 0 errs |

### Long-Context Prefill (`2K → 64K`, `128K` ctx) & Needle Recall

| Run / Receipt | Engine & Precision Mode | `2K` (`tok/s`) | `8K` (`tok/s`) | `16K` (`tok/s`) | `32K` (`tok/s`) | `64K` (`tok/s`) | `64K` TTFT | Stream ms |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| `BS1_prefill` *(via `ttfc_s`)* | Stock `v1.1.86` FP32 | 910.1 | 2,399.8 | 3,046.7 | 3,210.1 | 3,226.9 | 16.01 s | — |
| `BV1_prefill` ([log](runs/BV1_prefill.txt)) | `v2` (`c3cd5983`) FP32 | 910.1 | 2,397.9 | 3,066.4 | 3,218.2 | 3,233.3 | 15.98 s | 67,261 |
| `C6b_pf_bal_prefill` ([log](runs/C6b_pf_bal_prefill.txt)) | `v3` (`15a80cd9`) Lossless FP32 | **1,857.46** | **3,603.62** | **3,936.03** | 4,127.15 | 4,198.61 | 12.30 s | — |
| **`P5a_lossless`** ([log](runs/P5a_lossless.txt)) | **`v3` (`09439eb7`) Lossless FP32** | 1,825.26 | 3,563.14 | 3,826.41 | **4,179.61** | **4,223.64** | **12.23 s** | **49,117** |
| **`P5a_optin`** ([log](runs/P5a_optin.txt)) | **`v3` (`09439eb7`) Opt-In TF32 / BF16-TC** | **1,888.93** | **3,647.30** | **4,248.24** | **4,630.99** | **4,719.93** | **10.94 s** | **44,377** |

- **32K & 64K Needle Recall ([`runs/Q5_needle_32k_64k.txt`](runs/Q5_needle_32k_64k.txt)):** Passed both `34,898`-token (`9.70 s`, `3,598.6 tok/s`, `"COBALT-FALCON-9471"`) and `69,714`-token (`18.71 s`, `3,726.7 tok/s`, `"AMBER-GLACIER-6823"`) exact recall on the lossless prefill config.
- **Single-User Final Build Parity ([`runs/C16_single_parity.txt`](runs/C16_single_parity.txt)):** `2cae96bd` (`C16a`) measured `code 139.93`, `prose 99.39`, `structured 106.19`, `edit 188.76 tok/s` (`TTFC 0.32 / 0.32 / 0.39 / 1.70 s`, `7,258` resident VRAM slots, `23` lent experts, **`9/9` exact `text_sha256` greedy parity** vs `BV0_single` `c3cd5983`, `0` errors).
- **Empty-chunk note on `BS2_concur_dflash.txt` / `BS1_prefill`:** Stock `v1.1.86` emitted an empty SSE chunk at `t=0` before prefill finished; `BS1_prefill` prefill speeds above use first *content* token (`ttfc_s`), matching `BV1_prefill`, whereas `BS2_concur_dflash` `agg_tok/s` measures full request completion wall time accurately despite `ttft_p50=0.00` in its raw text output.

---

## Test Rig & Pinned Artifacts

- **GPU:** NVIDIA RTX PRO 6000 Blackwell Workstation Edition (96 GB GDDR7, `sm_120`, 600 W power limit, NVIDIA driver `580.178.04`, CUDA `13.1.115`)
- **CPU:** Intel Xeon w7-3465X (1 socket, 28 cores / 56 threads, AVX-512F/BW/VL/VBMI/VBMI2/VNNI, 128 GB 8-channel DDR5-4800)
- **OS:** Linux (`x86_64`)
- **Target weights:** `turboderp/GLM-5.3-Flash-exl3` (`4.05bpw`, revision `2a30229e67012798ba9f0cd832bb78abf4c363d5`, 12,096 experts / 152.6 GB total)
- **Speculative drafter:** `Anbeeld/GLM-5.3-Flash-DFlash2-GGUF` / `GLM-5.3-Flash-DFlash2-Q4_K_M.gguf` (revision `f3569acb7f9cee95e66d24442d75536eb00ab842`, 697 MB)
- **Harness (`speed_probe.py`):** single-user greedy (`temperature=0`), thinking off, `--max-tokens 512`, `--repeats 2`, `--concurrency 1`

---

## Clean Release 256K Verification (`v2` — `H59_rel_256k`)

Built cleanly from GitHub (`glm53-dflash-opt-v2`, commit `c3cd5983`) into `/data/engines/maya-release-v2` with `-DMAYA_ENABLE_CUDA=ON -DCMAKE_CUDA_ARCHITECTURES=120 -DMAYA_BUILD_TESTS=OFF`, configured with `--max-context 262144 --kv-streaming on --parallel 1`:

- **Memory placement (`H59_rel_256k`):**
  - Dense weights in VRAM: `6.22 GB`
  - `state/KV (262144 ctx)`: `0.76 GB` VRAM (`+0.31 GB` vs `0.45 GB` at 32K)
  - VRAM resident expert pool: `85.00 GB` (`7,232` slots across layers `0..44`)
  - Pinned host RAM tier: `75.13 GB` (`6,392` slots — `RAM-resident verified: all 12096 experts are in VRAM or pinned RAM`)
  - Free VRAM headroom with DFlash2 loaded: `548 MiB` (`700 MiB` reserve target)
- **KV-streaming needle check beyond the 32,768-token VRAM ring ([`runs/H59_rel_256k_needle45k.json`](runs/H59_rel_256k_needle45k.json)):**
  - Prompt length: `73,844` tokens (`10` completion tokens in `24.54 s` total end-to-end)
  - Needle planted at line `420 / 2,800` (~15% depth — evicted from the 32,768-token VRAM KV window into streamed RAM KV)
  - Engine telemetry: `glm kv: KV streaming: 78.16% of 73326 block reads hit VRAM, 33.2 MiB read from RAM`
  - Result: exact recall (`"COBALT-FERN-8492"`, `exact_match: true`, `7 of 9 drafts accepted`)

---

## Progression Summary (`speed_probe.py`, `tok/s`)

Raw receipt files for key checkpoints live in [`runs/`](runs/). Note that `edit` probe decode includes ~1.71 s of prompt prefill because Maya streams an initial role chunk at `t=0`; pure engine decode rates logged by Maya after prefill are listed separately below.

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
| `H22a_smt52` ([log](runs/H22a_smt52.txt)) | `v1` peak 32K: `MAYA_GLM_CPU_LANE=52` (SMT2) | 32K | 113.95 | 84.13 | 44.57 | 103.16 | 92.71 / 82.11 |
| `H23a_sm120_6blk_4k` ([log](runs/H23a_sm120_6blk_4k.txt)) | Pinned `v1` (`96d04e27`) w/ `sm_120` 6-blk EXL3 | 32K | 113.40 | 82.15 | 46.09 | 103.10 | 88.59 / 78.26 |
| `H23_rel_256k` ([log](runs/H23_rel_256k.txt)) | Pinned `v1` (`96d04e27`) clean build @ 256K | 256K | 111.64 | 82.80 | 45.47 | 100.62 | 88.71 / 78.58 |
| `H26_ctrl` ([log](runs/H26_ctrl.txt)) | PR batch `#1422`–`#1427` cutoff & `8/8` parity ref | 32K | 113.92 | 83.49 | 45.26 | 103.49 | 89.49 / 78.84 |
| `H59a_vnnik8` ([log](runs/H59a_vnnik8.txt)) | `vpshrdd+vpshufb` `vnni_k8` + `X3Rows` stride pad (`6ef44dfd`) | 32K | 129.29 | 92.89 | 48.18 | **113.50** | 100.14 / 87.85 |
| **`H59b_x3gpu`** ([log](runs/H59b_x3gpu.txt)) | **Pinned `v2` (`c3cd5983`) — `win_gu` grid & vector IO** | **32K** | **130.51** | **92.59** | **48.63** | **112.71** | **101.52 / 89.72** |
| **`H59_rel_256k`** ([log](runs/H59_rel_256k.txt)) | **Pinned `v2` (`c3cd5983`) clean build @ 256K** | **256K** | **126.74** | **91.91** | **49.05** | **110.00** | **98.38 / 86.81** |

*(Peak single-workload qualified `v2` checkpoints also include `prose 93.03` on `H57b_wring`, `structured 49.38` on `H55b_fusecomb`, and `sweep 101.77 / 89.96` on `H56b_dflash_prof` — all `8/8` bit-identical vs `H26_ctrl`.)*

### Pure Engine Decode (Excluding HTTP / Prefill)
Logged directly by the Maya engine (`glm stat: decode ... | glm spec: ...`):
- **`H22a` (`v1`, 32K):** `code` rep1 `123.6` (`117.3` rep2), warm `edit` rep2 `180.8 tok/s` (`138.4` rep1)
- **`H23_rel_256k` (`v1`, 256K):** `code` rep1 `120.0` (`115.9` rep2), warm `edit` rep2 `171.6 tok/s` (`136.5` rep1)
- **`H59b_x3gpu` (`v2`, 32K):** `code` rep1 **`145.38`** (`132.82` rep2), `prose` rep1 `93.71` (`103.78` rep2), `structured` `94.49` / `108.31`, warm `edit` rep1 `161.23` / rep2 **`204.41 tok/s`**
- **`H59_rel_256k` (`v2`, 256K):** `code` rep1 **`139.40`** (`130.54` rep2), `prose` rep1 `92.45` (`101.55` rep2), `structured` `91.69` / `118.26`, warm `edit` rep1 `155.67` / rep2 **`196.26 tok/s`**

---

## Greedy Output Parity (`receipts/check_parity.py`)

Checked byte-for-byte text equality across the 8 `single`-phase requests in `speed_probe.py` (2 repeats × 4 workloads):

- **`H59b_x3gpu` (`v2`, 32K) vs `H26_ctrl` (`v1` PR cutoff, 32K):** **8 / 8 exact bit-identical**.
- **`H59_rel_256k` (`v2`, 256K) vs `H23_rel_256k` (`v1`, 256K):** **8 / 8 exact bit-identical**.
- **`H59_rel_256k` (256K) vs `H59b_x3gpu` (32K) and `B0_v1186_default` (stock `v1.1.86`):** **4 / 8 exact bit-identical** (`structured` 2/2 and `edit` 2/2 exact; `code` and `prose` diverged only because `256K` KV allocation shifted VRAM expert cache slots from `7,258` to `7,232`, altering floating-point reduction order between GPU and CPU lanes).

---

## What Was Not Tested

- **Concurrency `--parallel > 1`:** Maya automatically disables DFlash2 above `--parallel 1`, switches to MTP, and disables KV streaming; our 39 commits were tuned only for `--parallel 1` + DFlash2.
- **Full 256K context saturation (`>74K`–`256K` prompts or multi-turn 256K soaks):** Tested up to `73,844` tokens via streamed RAM KV.
- **Other hardware / backends:** Non-Blackwell NVIDIA cards (`sm_80`/`sm_89`/`sm_90`), multi-GPU splits, <128 GB host RAM (`MAYA_GLM_RAM_RESIDENT=0`), CPUs without AVX-512 VBMI2, AMD HIP/ROCm, and Windows builds were not benchmarked (`python3 tools/check_hip_compat.py` passed statically on `c3cd5983`).
