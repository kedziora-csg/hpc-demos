#!/bin/bash
#
# One launch_cf step: measure host <-> GPU copy bandwidth on the step's GPU
# with nvbandwidth, and record where the step ran.
#
#   run_step.sh [free|membind]
#
#   free     (default) no placement: the host buffers land in the NUMA domain
#            of whichever core the step runs on, like most programs' memory
#   membind  numactl --membind=<d>: the host buffers go in the GPU's own
#            domain d, whichever cores the job was given
#
# launch_cf --ngpus gives each step a GPU of its own: it sets
# CUDA_VISIBLE_DEVICES to that one GPU.  PBS limits the job to the GPUs and
# cores it asked for, so nvidia-smi lists only the job's GPUs.  nvbandwidth
# runs with -d, so it does not move itself to the GPU's cores; where its
# memory goes is up to "mode".
#
# The last line of the output is a RESULT line for ./summarize.sh.
#
# Environment:
#   NVBANDWIDTH=<path>  the nvbandwidth binary (default: the one built by
#                       GPU/host-device-bandwidth/build_nvbandwidth.sh)
#   NVB_SAMPLES=10      samples per test, each 16 copies of 1 GiB: about 6 s
#                       per direction at full speed, so steps started
#                       together are copying at the same time

set -u
mode="${1:-free}"
here=$(cd "$(dirname "$0")" && pwd)
nvb="${NVBANDWIDTH:-$here/../../../../GPU/host-device-bandwidth/nvbandwidth}"
samples="${NVB_SAMPLES:-10}"

[ -x "$nvb" ] || { echo "ERROR: no $nvb -- run GPU/host-device-bandwidth/build_nvbandwidth.sh"; exit 1; }
case "${CUDA_VISIBLE_DEVICES:-}" in
    ""|*,*) echo "ERROR: CUDA_VISIBLE_DEVICES=${CUDA_VISIBLE_DEVICES:-} is not one GPU -- run the steps with launch_cf --ngpus"; exit 1 ;;
esac

# the step's GPU, and which of the job's GPUs it is (slot, in nvidia-smi's
# order, which need not be the order of CUDA_VISIBLE_DEVICES in the job)
IFS=', ' read -r uuid bus < <(nvidia-smi -i "$CUDA_VISIBLE_DEVICES" --query-gpu=uuid,pci.bus_id --format=csv,noheader)
bus="${bus,,}"
mapfile -t gpus < <(nvidia-smi --query-gpu=uuid --format=csv,noheader)
slot=-1
for i in "${!gpus[@]}"; do [ "${gpus[$i]}" = "$uuid" ] && slot=$i; done

# the NUMA domain of the GPU's PCIe link
gpu_dom=$(cat "/sys/bus/pci/devices/${bus#0000}/numa_node")

# the cores this job may use, and their domains
cpus=$(awk '/^Cpus_allowed_list/ {print $2}' /proc/self/status)
cpu_doms=$(numactl --show | awk '/^nodebind:/ { for (i = 2; i <= NF; i++) printf "%s%s", (i > 2 ? "," : ""), $i }')

case "$mode" in
    free)    pre=() ;;
    membind) pre=(numactl --membind="$gpu_dom") ;;
    *)       echo "ERROR: mode $mode is not free or membind"; exit 1 ;;
esac

echo "host $(hostname -s)  job ${PBS_JOBID:-none}  queue ${PBS_QUEUE:-none}"
echo "job GPUs ${#gpus[@]}: ${gpus[*]}"
echo "slot $slot: $uuid  bus $bus  NUMA domain $gpu_dom"
echo "job cores $cpus  (domains $cpu_doms)  mode $mode"

out=$(mktemp)
trap 'rm -f "$out"' EXIT
t0=$(date +%s.%N)
"${pre[@]}" "$nvb" -d -b 1024 -i "$samples" \
    -t host_to_device_memcpy_ce device_to_host_memcpy_ce >"$out" 2>&1 &
pid=$!

# 3 s in, the first test is copying from its 1 GiB pinned host buffer: see
# which domains the process's memory is in (MiB per domain, from numa_maps)
sleep 3
mem=$(awk '{ ps = 4; for (i = 2; i <= NF; i++) if ($i ~ /^kernelpagesize_kB=/) { split($i, a, "="); ps = a[2] }
             for (i = 2; i <= NF; i++) if ($i ~ /^N[0-9]+=/) { split(substr($i, 2), a, "="); kb[a[1]] += a[2] * ps } }
           END { for (n in kb) if (kb[n] >= 64 * 1024) printf "%s%s:%d", (s++ ? "," : ""), n, kb[n] / 1024 }' \
          "/proc/$pid/numa_maps" 2>/dev/null)
wait "$pid"
status=$?
t1=$(date +%s.%N)
cat "$out"

# the one row of each test's matrix: " 0     26.78"
read -r h2d d2h < <(awk '/^Running / { t = $2 } /^ 0 / { v[t] = $2 }
    END { print v["host_to_device_memcpy_ce."], v["device_to_host_memcpy_ce."] }' "$out")
echo "memory in domain:MiB  ${mem:-unknown}"
printf "RESULT queue=%s job=%s host=%s ngpus=%d slot=%d gpu_dom=%s cpus=%s cpu_doms=%s mode=%s mem=%s h2d=%s d2h=%s t0=%.1f t1=%.1f status=%d\n" \
    "${PBS_QUEUE:-none}" "${PBS_JOBID:-none}" "$(hostname -s)" "${#gpus[@]}" "$slot" "$gpu_dom" \
    "$cpus" "$cpu_doms" "$mode" "${mem:-unknown}" "${h2d:-NA}" "${d2h:-NA}" "$t0" "$t1" "$status"
exit "$status"
