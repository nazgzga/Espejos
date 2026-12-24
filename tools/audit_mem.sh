#!/usr/bin/env bash
# ==============================================================================
# GAZA Laboratorios — Open Kernel Memory Telemetry Auditor (tools/audit_mem.sh)
# License: MIT License (applies strictly to this /tools utility)
#
# Read-only Linux / Android (Termux, non-root) process telemetry sampler.
# Reads directly from:
#   - /proc/<pid>/smaps_rollup (Pss, Rss, SwapPss)
#   - /proc/<pid>/status       (VmHWM, VmRSS, VmSwap)
#   - /proc/<pid>/stat         (minflt, majflt)
#   - /proc/meminfo            (MemTotal, MemAvailable)
#
# Usage:
#   ./tools/audit_mem.sh --pid <PID> [--interval 1] [--out trace.json]
#   ./tools/audit_mem.sh [--interval 1] [--out trace.json] -- <cmd> [args...]
# ==============================================================================
set -euo pipefail

INTERVAL="1"
TARGET_PID=""
OUT_JSON=""
WRAP_MODE=0
CMD=()

usage() {
  cat << 'EOF'
Usage:
  audit_mem.sh --pid <PID> [--interval <sec>] [--out <file.json>]
  audit_mem.sh [--interval <sec>] [--out <file.json>] -- <command> [args...]

Options:
  --pid <PID>        Attach to an existing running process ID
  --interval <sec>   Sampling interval in seconds (default: 1)
  --out <file.json>  Write verified JSON summary (+ .sha256 if sha256sum exists)
  -h, --help         Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --pid)
      [[ $# -ge 2 ]] || { echo "[ERROR] --pid requires a value" >&2; exit 2; }
      TARGET_PID="$2"
      shift 2
      ;;
    --interval)
      [[ $# -ge 2 ]] || { echo "[ERROR] --interval requires a value" >&2; exit 2; }
      INTERVAL="$2"
      shift 2
      ;;
    --out)
      [[ $# -ge 2 ]] || { echo "[ERROR] --out requires a value" >&2; exit 2; }
      OUT_JSON="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      WRAP_MODE=1
      CMD=("$@")
      break
      ;;
    *)
      echo "[ERROR] Unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if ! command -v awk >/dev/null 2>&1; then
  echo "[ERROR] Required dependency not found: awk" >&2
  exit 1
fi

if ! awk -v v="$INTERVAL" 'BEGIN { exit !(v + 0 > 0) }'; then
  echo "[ERROR] --interval must be a positive number: $INTERVAL" >&2
  exit 2
fi

if [[ "$WRAP_MODE" -eq 1 && -n "$TARGET_PID" ]]; then
  echo "[ERROR] Use either --pid OR -- <command>, not both." >&2
  exit 2
fi

if [[ "$WRAP_MODE" -eq 0 && -z "$TARGET_PID" ]]; then
  usage >&2
  exit 2
fi

if [[ "$WRAP_MODE" -eq 1 && "${#CMD[@]}" -eq 0 ]]; then
  echo "[ERROR] Missing command after --" >&2
  exit 2
fi

if [[ "$WRAP_MODE" -eq 0 ]]; then
  if [[ ! "$TARGET_PID" =~ ^[0-9]+$ ]] || [[ ! -d "/proc/$TARGET_PID" ]]; then
    echo "[ERROR] Invalid or non-existent PID: $TARGET_PID" >&2
    exit 1
  fi
fi

SAMPLES=0
PEAK_PSS_KB=-1
PEAK_RSS_KB=-1
PEAK_VMHWM_KB=-1
PEAK_VMRSS_KB=-1
PEAK_VMSWAP_KB=-1
PEAK_SWAPPSS_KB=-1
MIN_MEM_AVAIL_KB=-1
MEM_TOTAL_KB=-1
START_MINFLT=-1
END_MINFLT=-1
START_MAJFLT=-1
END_MAJFLT=-1
STOP_REQUESTED=0

read_meminfo_kb() {
  if [[ ! -r /proc/meminfo ]]; then
    echo "-1 -1"
    return
  fi
  awk '
    BEGIN { total=-1; avail=-1; free=-1; buf=-1; cached=-1 }
    /^MemTotal:/     { total = $2 + 0 }
    /^MemAvailable:/ { avail = $2 + 0 }
    /^MemFree:/      { free = $2 + 0 }
    /^Buffers:/      { buf = $2 + 0 }
    /^Cached:/       { cached = $2 + 0 }
    END {
      if (avail < 0 && free >= 0 && buf >= 0 && cached >= 0) {
        avail = free + buf + cached
      }
      printf "%d %d\n", total, avail
    }
  ' /proc/meminfo 2>/dev/null || echo "-1 -1"
}

read_smaps_rollup_kb() {
  local pid="$1"
  local f="/proc/$pid/smaps_rollup"
  if [[ ! -r "$f" ]]; then
    echo "-1 -1 -1"
    return
  fi
  awk '
    BEGIN { pss=-1; rss=-1; swappss=-1 }
    /^Pss:/     { pss = $2 + 0 }
    /^Rss:/     { rss = $2 + 0 }
    /^SwapPss:/ { swappss = $2 + 0 }
    END { printf "%d %d %d\n", pss, rss, swappss }
  ' "$f" 2>/dev/null || echo "-1 -1 -1"
}

read_status_kb() {
  local pid="$1"
  local f="/proc/$pid/status"
  if [[ ! -r "$f" ]]; then
    echo "-1 -1 -1"
    return
  fi
  awk '
    BEGIN { hwm=-1; rss=-1; swap=-1 }
    /^VmHWM:/  { hwm = $2 + 0 }
    /^VmRSS:/  { rss = $2 + 0 }
    /^VmSwap:/ { swap = $2 + 0 }
    END { printf "%d %d %d\n", hwm, rss, swap }
  ' "$f" 2>/dev/null || echo "-1 -1 -1"
}

read_stat_faults() {
  local pid="$1"
  local f="/proc/$pid/stat"
  if [[ ! -r "$f" ]]; then
    echo "-1 -1"
    return
  fi
  awk '
    {
      if (sub(/^.*\) /, "")) {
        printf "%d %d\n", $8 + 0, $10 + 0
      } else {
        print "-1 -1"
      }
    }
  ' "$f" 2>/dev/null || echo "-1 -1"
}

update_max() {
  local cur="$1"
  local val="$2"
  if (( val >= 0 )) && (( cur < 0 || val > cur )); then
    echo "$val"
  else
    echo "$cur"
  fi
}

update_min() {
  local cur="$1"
  local val="$2"
  if (( val >= 0 )) && (( cur < 0 || val < cur )); then
    echo "$val"
  else
    echo "$cur"
  fi
}

kb_to_mb_str() {
  local kb="$1"
  if (( kb < 0 )); then
    echo "null"
  else
    awk -v k="$kb" 'BEGIN { printf "%.2f", k / 1024.0 }'
  fi
}

sample_once() {
  local pid="$1"
  [[ -d "/proc/$pid" ]] || return 1

  local pss rss swappss hwm srss swap minf majf mtotal mavail
  read -r pss rss swappss <<< "$(read_smaps_rollup_kb "$pid")"
  read -r hwm srss swap <<< "$(read_status_kb "$pid")"
  read -r minf majf <<< "$(read_stat_faults "$pid")"
  read -r mtotal mavail <<< "$(read_meminfo_kb)"

  PEAK_PSS_KB="$(update_max "$PEAK_PSS_KB" "$pss")"
  PEAK_RSS_KB="$(update_max "$PEAK_RSS_KB" "$rss")"
  PEAK_SWAPPSS_KB="$(update_max "$PEAK_SWAPPSS_KB" "$swappss")"
  PEAK_VMHWM_KB="$(update_max "$PEAK_VMHWM_KB" "$hwm")"
  PEAK_VMRSS_KB="$(update_max "$PEAK_VMRSS_KB" "$srss")"
  PEAK_VMSWAP_KB="$(update_max "$PEAK_VMSWAP_KB" "$swap")"
  MEM_TOTAL_KB="$(update_max "$MEM_TOTAL_KB" "$mtotal")"
  MIN_MEM_AVAIL_KB="$(update_min "$MIN_MEM_AVAIL_KB" "$mavail")"

  if (( minf >= 0 )); then
    if (( START_MINFLT < 0 )); then START_MINFLT="$minf"; fi
    END_MINFLT="$minf"
  fi
  if (( majf >= 0 )); then
    if (( START_MAJFLT < 0 )); then START_MAJFLT="$majf"; fi
    END_MAJFLT="$majf"
  fi

  SAMPLES=$((SAMPLES + 1))
  return 0
}

on_signal() {
  STOP_REQUESTED=1
  if [[ "$WRAP_MODE" -eq 1 && -n "$TARGET_PID" ]] && kill -0 "$TARGET_PID" 2>/dev/null; then
    kill -TERM "$TARGET_PID" 2>/dev/null || true
  fi
}
trap on_signal INT TERM

START_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
START_EPOCH="$(date +%s)"

if [[ "$WRAP_MODE" -eq 1 ]]; then
  "${CMD[@]}" &
  TARGET_PID=$!
fi

while [[ "$STOP_REQUESTED" -eq 0 ]] && kill -0 "$TARGET_PID" 2>/dev/null; do
  sample_once "$TARGET_PID" || break
  sleep "$INTERVAL" || true
done

EXIT_CODE=-1
RUN_STATUS="ATTACHED_COMPLETED"
if [[ "$WRAP_MODE" -eq 1 ]]; then
  set +e
  wait "$TARGET_PID"
  EXIT_CODE=$?
  set -e
  if [[ "$EXIT_CODE" -eq 0 ]]; then
    RUN_STATUS="OK"
  elif [[ "$EXIT_CODE" -eq 137 ]]; then
    RUN_STATUS="KILLED_SIGKILL_OR_OOM_LMKD"
  else
    RUN_STATUS="NON_ZERO_EXIT"
  fi
fi

END_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
END_EPOCH="$(date +%s)"
ELAPSED_SEC=$((END_EPOCH - START_EPOCH))

DELTA_MINFLT=-1
if (( START_MINFLT >= 0 && END_MINFLT >= START_MINFLT )); then
  DELTA_MINFLT=$((END_MINFLT - START_MINFLT))
fi

DELTA_MAJFLT=-1
if (( START_MAJFLT >= 0 && END_MAJFLT >= START_MAJFLT )); then
  DELTA_MAJFLT=$((END_MAJFLT - START_MAJFLT))
fi

ARCH="$(uname -m 2>/dev/null || echo unknown)"
KERNEL="$(uname -r 2>/dev/null || echo unknown)"

PSS_MB="$(kb_to_mb_str "$PEAK_PSS_KB")"
VMHWM_MB="$(kb_to_mb_str "$PEAK_VMHWM_KB")"
VMRSS_MB="$(kb_to_mb_str "$PEAK_VMRSS_KB")"
VMSWAP_MB="$(kb_to_mb_str "$PEAK_VMSWAP_KB")"
SWAPPSS_MB="$(kb_to_mb_str "$PEAK_SWAPPSS_KB")"
MEM_TOTAL_MB="$(kb_to_mb_str "$MEM_TOTAL_KB")"
MIN_AVAIL_MB="$(kb_to_mb_str "$MIN_MEM_AVAIL_KB")"

echo "================================================================"
echo " GAZA Laboratorios — Open Kernel Telemetry Audit Summary"
echo "================================================================"
echo " Arch / Kernel     : ${ARCH} / ${KERNEL}"
echo " PID / Mode        : ${TARGET_PID} ($( [[ "$WRAP_MODE" -eq 1 ]] && echo "wrap" || echo "attach" ))"
echo " Status / ExitCode : ${RUN_STATUS} (${EXIT_CODE})"
echo " Samples / Elapsed : ${SAMPLES} samples (${ELAPSED_SEC}s @ ${INTERVAL}s)"
echo " Peak PSS (MB)     : ${PSS_MB}"
echo " Peak VmHWM (MB)   : ${VMHWM_MB}"
echo " Peak VmRSS (MB)   : ${VMRSS_MB}"
echo " Peak VmSwap (MB)  : ${VMSWAP_MB}"
echo " Peak SwapPss (MB) : ${SWAPPSS_MB}"
echo " MajFlt (end/delta): ${END_MAJFLT} / ${DELTA_MAJFLT}"
echo " MinFlt (end/delta): ${END_MINFLT} / ${DELTA_MINFLT}"
echo " System RAM (MB)   : ${MEM_TOTAL_MB} total | ${MIN_AVAIL_MB} min available"
echo "================================================================"

if [[ -n "$OUT_JSON" ]]; then
  TMP_JSON="${OUT_JSON}.tmp.$$"
  cat << EOF > "$TMP_JSON"
{
  "tool": "gaza-open-audit-mem",
  "version": "1.0.0",
  "started_utc": "${START_UTC}",
  "ended_utc": "${END_UTC}",
  "elapsed_sec": ${ELAPSED_SEC},
  "interval_sec": ${INTERVAL},
  "arch": "${ARCH}",
  "kernel": "${KERNEL}",
  "mode": "$( [[ "$WRAP_MODE" -eq 1 ]] && echo "wrap" || echo "attach" )",
  "pid": ${TARGET_PID},
  "status": "${RUN_STATUS}",
  "exit_code": ${EXIT_CODE},
  "samples": ${SAMPLES},
  "memory_mb": {
    "peak_pss_mb": ${PSS_MB},
    "peak_vmhwm_mb": ${VMHWM_MB},
    "peak_vmrss_mb": ${VMRSS_MB},
    "peak_vmswap_mb": ${VMSWAP_MB},
    "peak_swappss_mb": ${SWAPPSS_MB},
    "system_mem_total_mb": ${MEM_TOTAL_MB},
    "system_mem_available_min_mb": ${MIN_AVAIL_MB}
  },
  "page_faults": {
    "majflt_start": ${START_MAJFLT},
    "majflt_end": ${END_MAJFLT},
    "majflt_delta": ${DELTA_MAJFLT},
    "minflt_start": ${START_MINFLT},
    "minflt_end": ${END_MINFLT},
    "minflt_delta": ${DELTA_MINFLT}
  }
}
EOF
  mv "$TMP_JSON" "$OUT_JSON"
  echo "[OK] Telemetry JSON saved: $OUT_JSON"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$OUT_JSON" > "${OUT_JSON}.sha256"
    echo "[OK] SHA-256 seal saved : ${OUT_JSON}.sha256"
  fi
fi
