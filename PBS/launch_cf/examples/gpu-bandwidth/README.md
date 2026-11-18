# GPU copy bandwidth under launch_cf: free against membind

Each `launch_cf` step runs `nvbandwidth` on one GPU of a Derecho GPU node and
measures host-to-GPU and GPU-to-host copy bandwidth. The steps either leave
host memory where Linux puts it (`free`) or bind it with `numactl --membind`
to the NUMA domain of the step's GPU (`membind`). The jobs ran on 9 October
2026 in `main` (`gpu` queue) and `develop` (`gpudev`), with 1, 2 and 4 GPUs
per node (jobs 7774085–7774120; see `submitted.log`). The node-level
measurements are in [`GPU/host-device-bandwidth`](../../../../GPU/host-device-bandwidth).

The scripts that made the command files and ran each step
(`gen_cmdfile_gpu.sh`, `run_step.sh`) and the submit script are not in this
directory; only the command files and the results are.

## Files

| file | contents |
| ---- | -------- |
| `cmdfile.<n>gpu.<steps>.<mode>` | command files: `./run_step.sh <GPU slot> <free\|membind>` per step |
| `submitted.log` | each job's name, queue, GPUs per node, steps, mode and job ID |
| `results.txt` | the `RESULT` line of all 60 steps: queue, GPUs, GPU's domain, cores and their domains, memory placement (domain:MiB), bandwidth in GB/s |

The per-step output (`stdout-*/`) and PBS job output (`gpubw_*.o*`) are left
out of git; `results.txt` holds what they measured.

## Results

* PBS gives a job's cores from NUMA domain 0, whichever GPUs it gets, so with
  `free` every step's host memory lands in domain 0 (first touch).
* **membind** puts each step's memory in its GPU's domain: 26.8 GB/s to the
  GPU and 26.2 GB/s back, for 1, 2 or 4 GPUs per node, in both queues.
* **free** gives the same with 1 GPU per node. With 4 GPUs per node all four
  steps copy through domain 0 at once and each gets 12 GB/s to the GPU and
  10.4–11.4 GB/s back, less than half. With 2 GPUs per node it falls between:
  24–25 GB/s to the GPU and 22–24 back in `main`, 14–24 to the GPU and 10–11
  back in `develop`.
* `qsub` refused a 5-step array in `develop` ("Array job exceeds server or
  queue size limit").
