# Managed containers

Build Ark and the image helper and install `crun`. Start the per-user supervisor before creating detached containers. The image helper stores and verifies image blobs as described in [local images](images.md).

```sh
./ark supervisor start
./ark create --name worker node:24.24.0-alpine node -e 'setInterval(() => {}, 1000)'
./ark start worker
./ark ps
./ark inspect worker
./ark stop worker
./ark rm worker
```

Commands accept the exact name or full Ark container ID. Names are unique within the supervisor store. `ark run -d` combines create and start. `ark run IMAGE [COMMAND...]` runs in the foreground and returns the container process's exit code. An image command override keeps the image entrypoint, following the Docker convention.

| Command | Behavior |
| --- | --- |
| `create` | Prepares a private bundle and creates OCI init without starting the application. |
| `start` | Starts a created container. For a stopped or failed container, creates a fresh runtime generation from its retained root filesystem. |
| `stop` | Sends SIGTERM and lets the CLI wait up to 10 seconds. |
| `kill` | Sends SIGKILL to init and waits for the stopped state. |
| `restart` | Gracefully stops a running container, then starts a fresh OCI generation. A workload that ignores SIGTERM remains running. |
| `rm` | Removes a created, stopped, or failed container after runtime cleanup. |
| `ps [--managed \| --project NAME]` | Lists containers as JSON. The default combines available managed and foreground entries. Use `--managed` or `--project NAME` to require a reachable supervisor. |
| `inspect` | Shows metadata, the current OCI state, exit status, and the most recent resource sample when available. |

`ark container ls`, `ark container inspect`, and `ark container stop` remain available. The old foreground stop operation still accepts the full OCI ID from `ark ps`.

Managed workloads keep running when the CLI returns, the dashboard closes, or the supervisor stops. Restart the supervisor with `ark supervisor start` to resume management. Ark reconciles persisted records against the OCI runtime. If a workload exits during an outage, its independent monitor can still record the exit code and terminating signal. An unknown exit status is shown as JSON `null`.

Containers run with the [read-only rootless profile](runtime-smoke.md), and each container retains its unpacked root filesystem until removal. Detached workload output and terminal attachment are currently unavailable. A host reboot stops running workloads. Ark retains container records and supports an explicit start after reboot.
