#!/usr/bin/env bash
# Restart the ollama container when it has lost access to its GPUs.
#
# A container started with a GPU reservation can lose the GPUs while running:
# the NVIDIA runtime grants the device access behind runc's back, and with
# Docker's systemd cgroup driver a "systemctl daemon-reload" rewrites the
# container's device rules without it. Ollama does not notice: every model it
# loads from then on runs on the CPU, about 8x slower, with no error a user
# would see. compose-gpu.yml lists the device nodes to prevent this; the
# sentinel catches whatever slips through. A restart re-runs the NVIDIA hook,
# which grants the access again.
#
# The check opens every NVIDIA device node inside the container: a node the
# device rules no longer allow fails with "Operation not permitted".
#
# Usage: ollama-gpu-sentinel.sh [--check] [container]
#   --check   report only, never restart (exit 1 when access is lost)
# Without --check it prints nothing while access is fine, so that cron can
# append its output to a log that only ever holds the incidents:
#   */5 * * * * <checkout>/scripts/ollama-gpu-sentinel.sh >> ~/ollama-gpu-sentinel.log 2>&1
set -euo pipefail

CHECK_ONLY=false
if [[ "${1:-}" == "--check" ]]; then
    CHECK_ONLY=true
    shift
fi
readonly CHECK_ONLY
readonly CONTAINER="${1:-ollama}"

# A stopped container is someone's decision, not a fault to repair.
if [[ "$(docker inspect -f '{{.State.Running}}' "${CONTAINER}" 2>/dev/null)" != "true" ]]; then
    [[ "${CHECK_ONLY}" == true ]] && echo "${CONTAINER}: not running, nothing to check"
    exit 0
fi

PROBE='for D in /dev/nvidiactl /dev/nvidia-uvm /dev/nvidia[0-9]*; do
    [ -e "$D" ] || continue
    : < "$D" || { echo "$D"; exit 1; }
done'
if FAILED="$(docker exec "${CONTAINER}" sh -c "${PROBE}" 2>&1)"; then
    [[ "${CHECK_ONLY}" == true ]] && echo "${CONTAINER}: GPU device access ok"
    exit 0
fi

MESSAGE="$(date '+%F %T') ${CONTAINER}: GPU device access lost (${FAILED//$'\n'/ })"
echo "${MESSAGE}"
if [[ "${CHECK_ONLY}" == true ]]; then
    exit 1
fi
logger -t ollama-gpu-sentinel "${MESSAGE}, restarting the container"
docker restart "${CONTAINER}" > /dev/null
echo "$(date '+%F %T') ${CONTAINER}: restarted"
logger -t ollama-gpu-sentinel "${CONTAINER} restarted"
