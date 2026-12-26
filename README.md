# Espejos — Black-Box Telemetry & Verified Offline 30.5B MoE Inference on Non-Root Android

[🇲🇽 Leer en Español](README.es.md)

**Espejos** (GAZA Laboratorios) is a software-only memory architecture designed to run large local language models on constrained **ARM64 (AArch64)** and POSIX/Linux hardware without cloud offload, without process swap (`VmSwap = 0.0 MB`), and without root privileges.

> **Intellectual Property & Black-Box Notice:** This repository serves exclusively as a **Layer A (Black-Box Evidence)** showcase containing cryptographically sealed kernel telemetry, integrity-verifiable logs and an open read-only verification script (`/tools`). The underlying C/C++ orchestration engine and adaptive memory policies (**Layer B**) are not published here and are strictly protected as a **Trade Secret** (All Rights Reserved).

<!--
VIDEO / VISUAL PROOF SLOT (Uncomment and drop your short MP4/GIF clip directly in GitHub's editor once recorded):
### Live Airplane-Mode Demo (vivo Y53s — 30.5B MoE Offline)
[Insert MP4/GIF here]
-->

---

## Key Verified Results (vivo Y53s — Android 13, Non-Root, Offline)

| Metric | Verified Result | Context |
|---|---|---|
| **Model Executed** | **30.5B MoE** (`12.05 GB` on UFS 2.1 flash) | 100% local, offline, no cloud offload |
| **Prefill Time (TTFT)** | `36.32 – 66.25 s` | Live sessions (cold Turn #1 to warm Turn #3; 3T avg: 46.39 s) |
| **Calibrated Peak (Warm)** | **`1.032 tok/s`** (`2.16×` warm-to-warm vs. Phase 2 `0.477 tok/s`; `3.74×` vs. cold baseline `0.276 tok/s`, includes warm-cache effect) | Single controlled run (`31 → 12 tok`, `p50: 954 ms`, `p95: 1202 ms`, 8 consecutive steps > `1.0 tok/s`) |
| **Calibrated Cold Benchmark** | **`0.803 tok/s`** (`2.91×` cold-to-cold vs. `0.276 tok/s` baseline) | Single controlled run (`31 → 12 tok`), native ARM64 compute path (`prefill: 22.48 s` / `1.38 tok/s`, `TTFT: 24.69 s`, `-23.6%` compute time vs. prior stage) |
| **Live Sustained Chat (Airplane Mode)** | `~0.56 tok/s` weighted avg (3 turns, 165 tok / ~296 s) | Peak warm short turn: 0.634 tok/s (Turn #2, 34 tok) |
| **Real RAM Footprint (`PSS`)** | `2.76 - 2.82 GB` (configured ceiling: `3,200 MB`) | No LMKD termination; `>1.65 GB` free for Android |
| **Process Swap / `MajFlt`** | `0.0 MB` / `0` | Controlled user-space reads zero process swap (`VmSwap` / `SwapPss` = `0.0 MB`) |

> **Methodology & Baseline Clarifications (v0.3.1):**
> - **Apples-to-apples speedups:** Cold-to-cold decode gain is **2.91×** (`0.276 → 0.803 tok/s`); warm-to-warm decode gain is **2.16×** (`0.477` Phase 2 → `1.032 tok/s`); the **3.74×** figure (`1.032` vs. `0.276 tok/s`) compares the warm peak against the unoptimized initial cold baseline.
> - **Prefill prompt length (`tokens` & `tok/s`):** Live session prefill (`66.25 s` Turn #1) uses a **90-token** prompt, whereas the controlled cold benchmark uses a **31-token** prompt (`79.8 s / 0.39 tok/s` → `22.48 s / 1.38 tok/s`, **3.55×** faster cold-to-cold).
> - **3-turn live cache hit rate (`HIT%`):** `69.6%` (Turn #1) → `74.2%` (Turn #2) → `62.1%` (Turn #3, topic shift).
> - **Process swap & single-run disclosure:** Zero-swap figures refer strictly to **process swap** (`VmSwap: 0.0 MB`, `SwapPss: 0.0 MB` from `/proc/<pid>/status` & `smaps_rollup`), independent of system zRAM/extended RAM. Each table row reflects a single sealed individual run.


---

## 1. Audited Performance Progression (Controlled Benchmark)

Each row corresponds to a single controlled run (`31` prompt tokens → `12` decode tokens) sampled directly from Linux kernel counters (`/proc/self/smaps_rollup`, `/proc/self/status`, `/proc/self/stat`, and `/proc/meminfo`):

| Milestone | Mode | Decode Speed | Evidence |
| :--- | :---: | :--- | :--- |
| `01 - Initial baseline (no optimizations)` | `COLD` | `0.276 tok/s` (`1.00×`) | [`01_baseline_cold.json`](evidence/01_baseline_cold.json) |
| `02 - Phase 1: Prefill optimization` | `COLD` | `0.383 tok/s` (`1.39×`) | [`02_stage1_prefill.json`](evidence/02_stage1_prefill.json) |
| `03 - Phase 2: Multi-turn calibration` | `WARM` | `0.477 tok/s` (`1.73×`) | [`03_stage2_multiturn.json`](evidence/03_stage2_multiturn.json) |
| `04 - Phase 3: Compute scheduling` | `WARM` | `0.740 tok/s` (`2.68×`) | [`04_stage3_compute.json`](evidence/04_stage3_compute.json) |
| `05 - Phase 4: Verification pipeline` | `WARM` | `0.840 tok/s` (`3.04×`) | [`05_stage4_pipeline.json`](evidence/05_stage4_pipeline.json) |
| `06 - Phase 5: Optimized memory path` | `WARM` | `0.873 tok/s` (`3.16×`) | [`06_stage5_mempath.json`](evidence/06_stage5_mempath.json) |
| `07 - Phase 6: Calibrated peak (warm)` | `WARM` | `0.902 tok/s` (`3.27×`) | [`07_stage6_peak_warm.json`](evidence/07_stage6_peak_warm.json) |
| `08 - Phase 7: Parallel flash I/O (warm peak)` | `WARM` | `1.032 tok/s` (`2.16×` warm / `3.74×` vs. cold) | [`10_stage7_parallel_io_peak_warm.json`](evidence/10_stage7_parallel_io_peak_warm.json) |
| `09 - Phase 8: Native ARM64 compute path` | `COLD` | `0.803 tok/s` (`2.91×` cold; prefill `22.48 s` / `1.38 tok/s`) | [`11_stage8_arm64_compute_cold.json`](evidence/11_stage8_arm64_compute_cold.json) |

*Note: The baseline run `01 - Initial baseline (0.276 tok/s)` reflects the unoptimized initial cold run of our engine on this device. A direct comparison against a tuned standard `llama.cpp` baseline on the same vivo Y53s hardware is planned for the next evaluation phase.*

---

## 2. Live Proof of Concept — Offline Multi-Turn Conversation

Recorded end-to-end in verified **Airplane Mode** on a persistent process (without restarting the engine between turns), demonstrating conversational state retention, warm-cache acceleration, and kernel memory stability:

| Turn | Input → Output | Prefill | Speed | Cache Hit |
| :--- | :---- | :--- | :--- | :--- |
| **Turn #1 (`COLD`)** | `90 → 9 tok` | `66.25 s` | `0.469 tok/s` | `33.1%` |
| **Turn #2 (`WARM`)** | `37 → 34 tok` | `38.20 s` | `0.634 tok/s` | `71.3%` |

### Verified Session Transcript ([`evidence/08_live_demo_offline_2turn.json`](evidence/08_live_demo_offline_2turn.json))

- **Turn #1 — User (Original Spanish):** *"Un granjero tiene 17 ovejas y mueren todas menos 9. ¿Cuántas le quedan? Explícalo en una frase"*  
  *(English translation: "A farmer has 17 sheep and all but 9 die. How many are left? Explain in one sentence.")*
- **30.5B Model:** *"Le quedan 9 ovejas."*  
  *(English translation: "He has 9 sheep left.")*
- **Turn #2 — User (Original Spanish):** *"Si después compra 5 más y regala la mitad del total, ¿con cuántas se queda?"*  
  *(English translation: "If he then buys 5 more and gives away half the total, how many does he keep?")*
- **30.5B Model:** *"Después de comprar 5 ovejas, tiene 14 en total, y al regalar la mitad, se queda con 7 ovejas."*  
  *(English translation: "After buying 5 sheep, he has 14 in total, and after giving away half, he is left with 7 sheep.")*

---

## 3. Sustained Endurance Test (3 Open Turns — 165+ Output Tokens)

Continuous session with topic switching across turns to evaluate memory stability across a 3-turn session with topic switching (extended leak testing requires longer multi-turn runs) ([`evidence/09_live_endurance_3turn.json`](evidence/09_live_endurance_3turn.json)):

| Turn | Input → Output | Prefill | Speed | Cache Hit |
| :--- | :---- | :--- | :--- | :--- |
| **Turn #1 (`COLD`)** | `75 → 64 tok` | `56.39 s` | `0.607 tok/s` | `69.6%` |
| **Turn #2 (`WARM`)** | `38 → 43 tok` | `46.45 s` | `0.629 tok/s` | `74.2%` |
| **Turn #3 (`WARM`)** | `29 → 58 tok` | `36.32 s` | `0.473 tok/s` | `62.1%` |

Weighted decode throughput: `165 tokens / ~296.42 s ≈ 0.557 tok/s (~0.56 tok/s)`. Note: Turn #3 dropped 24.8% vs. Turn #2 (`0.629 -> 0.473 tok/s`); root cause (thermal throttling vs. routing/cache shift) is pending thermal and frequency profiling in the next test cycle.

---

## 4. Hardware Environment & Cryptographic Verification

- **Device:** vivo Y53s (`V2058`, 2021) — Octa-core ARM64 (`aarch64`), UFS 2.1 storage, stock Android 13 without root (standard application `uid`).
- **Honest Metric Separation:** `1.032 tok/s` calibrated warm benchmark peak, `0.803 tok/s` calibrated cold benchmark (`22.48 s` prefill), `0.634 tok/s` warm short-turn demo peak (34 output tokens), and `~0.56 tok/s` weighted sustained decode across the 3-turn session (165 output tokens).
- **Integrity Verification:** All evidence artifacts and documentation in this repository are cryptographically sealed in `SHA256SUMS.txt`. `SHA256SUMS.txt` proves post-publication file integrity (not runtime execution provenance); to establish external timestamping, the release notes pin the SHA-256 hash of `SHA256SUMS.txt` itself. To verify that no data has been altered:

```bash
sha256sum -c SHA256SUMS.txt
```

---

## 5. Open Telemetry Verification Tool (`/tools`)

To let anyone audit local LLM memory footprints using the exact same Linux/Android kernel counters (`PSS`, `VmHWM`, `VmRSS`, `VmSwap`, `SwapPss`, `MajFlt`, `MemAvailable`, and OOM/LMKD exit detection), this repository includes a zero-dependency, read-only open-source audit script:

- [`tools/audit_mem.sh`](tools/audit_mem.sh) *(MIT License — applies strictly to `/tools`)*

Quick usage on Linux or Android (Termux):

```bash
chmod +x tools/audit_mem.sh

# Wrap any local inference command and seal the JSON telemetry output
./tools/audit_mem.sh --interval 1 --out run_telemetry.json -- ./your-llm-binary [args...]

# Or attach to an already running process PID
./tools/audit_mem.sh --pid 12345 --interval 1 --out attached_telemetry.json
```

---

## 6. Next Phase — Migration to `x86_64`

The same C/C++ orchestration engine is under preparation for validation on **`x86_64` (Linux + PCIe NVMe SSD)**, bringing the constrained-memory architecture from mobile flash proof-of-concept to desktop hardware and edge servers.

---

## Support Independent Research

This work is conducted independently on consumer hardware. If this memory architecture research or the open `/tools` telemetry script is useful to you, you can support upcoming `x86_64` / NVMe validation hardware via GitHub Sponsors once enabled.

---

## Contact & Collaboration

**Néstor Zapata** — GAZA Laboratorios (Durango, Mexico)
- Email: `Nazgzga@gmail.com`
- GitHub: [@nazgzga](https://github.com/nazgzga)

---

*License Scope: Files under `/tools` are licensed under the MIT License. All benchmark telemetry and documentation are published for public verification. The underlying Espejos orchestration engine (Layer B) is proprietary Trade Secret software — All Rights Reserved.*
