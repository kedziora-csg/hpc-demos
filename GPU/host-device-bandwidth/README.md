# Host–GPU copy bandwidth on a Derecho GPU node

How fast data moves between host memory and the four A100 GPUs of one
Derecho GPU node, and how much it depends on which NUMA domain the host
memory is in. Measured on deg0018 on 9 October 2026 (job 7773161) with CUDA's
`bandwidthTest` and NVIDIA's [nvbandwidth](https://github.com/NVIDIA/nvbandwidth)
v0.10.

The script that ran the tests is not in this directory; only its output is.

## Files

| file | contents |
| ---- | -------- |
| `bandwidth_test.o7773161` | the summary tables below |
| `bandwidth_test.deg0018.20261009-092908.log` | the full output of every test |

## Building nvbandwidth

The clone, the build and the program are left out of git (`.gitignore`):

```bash
git clone https://github.com/NVIDIA/nvbandwidth.git nvbandwidth-src
cmake -S nvbandwidth-src -B nvbandwidth-build
cmake --build nvbandwidth-build -j 8
cp nvbandwidth-build/nvbandwidth .
```

Load a CUDA module first. Build and run on a GPU node.

## Results

* **Topology.** Each GPU is attached by PCIe gen 4 x16 to one NUMA domain:
  GPU 0 to domain 3, GPU 1 to 2, GPU 2 to 1, GPU 3 to 0.
* **One GPU at a time** copies at 26.8 GB/s to the GPU and 26.1 GB/s back
  from pinned memory, whichever domain the memory is in. Pageable memory
  reaches only 15–16 GB/s to the GPU and 9–11 GB/s back.
* **Four GPUs at once** reach 107 GB/s to the GPUs when each GPU's buffer is
  in its own domain (or interleaved across domains). With every buffer in one
  domain they reach only 48 GB/s, 12 GB/s per GPU, and 14 GB/s when copying
  both ways at once.
* **Transfer size.** Copies need about 4 MB to get within 5% of the peak.
