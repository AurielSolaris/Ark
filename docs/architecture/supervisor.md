# Persistent supervisor

The RuneScript supervisor owns managed lifecycle decisions. The CLI and desktop send requests through the same authenticated Unix socket. Foreground commands retain their separate terminal-attached execution path.

| Component | Responsibility |
| --- | --- |
| `supervisor/control.rsc`, `ipc/unix_transport.rsc` | Per-store and per-endpoint leases, local peer authentication, request framing and dispatch. |
| `ipc/workloads.rsc` | Shared CLI and desktop client. Stages an image or a resolved Compose service before asking the supervisor to take ownership. |
| `supervisor/lifecycle.rsc` | Serializes lifecycle operations, reconciles metadata, cleans stopped runtime generations, and publishes sampled state. |
| `supervisor/store.rsc` | Owns the versioned durable records and private store layout. |
| `modules/runtime/crun/adapter.rsc` | Converts lifecycle requests to `crun create`, `start`, `list`, `kill`, and `delete` calls. |
| `host/exit_monitor.rsc` | Native Linux subreaper inside the launcher. Records init's exit status and holds the generation lease around OCI operations. |
| `supervisor/metrics.rsc` | Collects cgroup v2 metrics for a verified generation. |

## Persistence and recovery

The store is `$XDG_DATA_HOME/ark/supervisor-v1` or `$HOME/.local/share/ark/supervisor-v1`. It contains one private JSON record per container, an unpacked bundle, and boot-scoped OCI runtime state. Fields include a stable Ark ID, name, project and service, image reference and digest, bundle path, current runtime generation, cgroup path, timestamps, status and exit information. Ark writes metadata through a new file, syncs it, renames it atomically, and syncs the parent directory. The supervisor discards abandoned metadata temporary files on startup.

Image or Compose preparation runs from the client so registry latency and decompression stay outside the serialized supervisor. The client submits a staging token. The supervisor records the intent, adopts the staged directory with a same-filesystem rename, and creates a generation with its own OCI ID. Each generation runs under a lock that the native worker retains across supervisor failures. An interrupted create is reconciled against the runtime, and a pending worker that never acquired its lock can be canceled before retry.

The VM can wait on commands it spawned, while the OCI runtime's create command exits before init. The native monitor uses Linux's subreaper facility so it can independently wait for init, including after the supervisor is killed. It atomically publishes an exit receipt in the generation directory. Ark reads the kernel wait status and preserves exit codes and terminating signals separately. If neither the monitor nor the runtime can establish a result, the status remains unknown. [Linux subreaper behavior](https://man7.org/linux/man-pages/man2/pr_set_child_subreaper.2const.html)

On startup and while workloads are active, Ark checks actual OCI state against the current boot, unique generation ID and registered bundle. It never signals a PID read solely from metadata. Stopped runtime state is cleaned separately from persistent records. Removal writes a durable intent and erases metadata after runtime and bundle cleanup. Shutdown through the control socket releases service state while workloads continue. [crun lifecycle commands](https://github.com/containers/crun/blob/main/crun.1.md)

## Scope

One user supervisor serializes runtime transitions. Container commands use a read-only root filesystem and single-ID user mapping. Registry work runs outside the supervisor, while a slow OCI lifecycle operation can delay other clients. A restart interrupted between stop and start may leave a stopped container that can be started explicitly. An interrupted client image preparation can leave an unadopted staging directory. Terminal attachment, detached logs, restart policies and automatic startup at login or reboot remain outside this implementation.
