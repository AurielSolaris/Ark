# Container resource monitoring

The RuneScript supervisor samples running managed containers about once per second when they have a dedicated cgroup v2 directory. CLI inspection and desktop refresh read the same samples from the local control protocol. The desktop shows the latest sample and up to 30 recent CPU percentages. The history is held in memory by the supervisor.

| Metric | Source and interpretation |
| --- | --- |
| CPU | `cpu.stat` cumulative microseconds and a percentage calculated over successive monotonic samples. One fully utilized core is 100%. |
| Memory | `memory.current`, leaf `memory.max`, and counters in `memory.events`. The string `max` means the leaf has no explicit cap. Ancestor cgroups may still impose limits. |
| Block I/O | `io.stat` totals summed across devices. The `ioPerSecond` fields use counter deltas over the sample interval. |
| Process and task counts | `cgroup.procs` gives processes in the workload group. `pids.current` includes threads. |
| Uptime | Elapsed time from OCI start, based on the host's boot-relative clock. |

The initial sample and samples following counter resets omit rates until a valid delta exists. Missing controller files produce JSON `null`. Ark verifies that the live OCI init process belongs to the exact generation's cgroup before and after reading counters. It never uses host-wide counters as a substitute.

## Rootless delegation

By default Ark runs with cgroup management disabled. A supervisor can use cgroup v2 through `crun`'s cgroupfs adapter when an administrator or a systemd user scope delegates a writable subtree to the user. Start the supervisor with `ARK_CGROUP_PARENT` set to that existing cgroup path relative to `/sys/fs/cgroup`, beginning with `/`. For example, if the delegated directory is `/sys/fs/cgroup/user.slice/.../ark-workloads`, set the variable to `/user.slice/.../ark-workloads`.

The parent must permit creation and process migration into child groups. Enable the desired controllers in the delegated subtree according to the host's hierarchy rules. Ark assigns a separate child path to each OCI generation and leaves controller configuration to the delegator. An explicitly configured but unusable delegation can cause OCI creation to fail. Restart the supervisor without the variable to use the default cgroup-disabled profile. Existing generations retain their configured runtime mode. [Linux cgroup v2 documentation](https://docs.kernel.org/admin-guide/cgroup-v2.html)

When delegation is absent or the workload is stopped, inspect and the desktop report why resource metrics are unavailable. Foreground containers use the cgroup-disabled profile.

Run the optional delegated integration test with a disposable writable subtree and a built launcher.

```sh
ARK_TEST_OCI=1 ARK_TEST_CGROUP_PARENT=/path/within/the/delegated/hierarchy \
  python3 -B -m unittest discover -s tests/integration -p test_supervisor.py -k delegated
```
