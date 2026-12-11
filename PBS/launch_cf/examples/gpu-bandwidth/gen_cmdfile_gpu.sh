#!/bin/bash
#
# Write a command file of run_step.sh steps.
#
#   ./gen_cmdfile_gpu.sh <nsteps> [free|membind] [file]
#
#   nsteps   steps in all; launch_cf --ngpus N runs them N to a node, one
#            per GPU
#   mode     free (default) or membind, see run_step.sh
#   file     default cmdfile.<nsteps>.<mode>
#
# Every line is the same: launch_cf gives each step its own GPU, so the
# steps need not say which one to use.

set -u
[ $# -ge 1 ] || { sed -n '3,13p' "$0"; exit 1; }
nsteps="$1"
mode="${2:-free}"
file="${3:-cmdfile.${nsteps}.${mode}}"

{
    echo "# $nsteps steps, mode $mode -- written by $(basename "$0")"
    for ((s = 0; s < nsteps; s++)); do
        echo "./run_step.sh $mode"
    done
} >"$file"
echo "$file"
