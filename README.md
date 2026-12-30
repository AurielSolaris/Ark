# ARK

<p align="center">
  <img src="logo/ark-256.png" alt="Ark logo" width="160">
</p>

ARK is a Linux container engine in development. It supervises detached rootless OCI containers, runs image-based Compose services, caches verified image layers per user, and exposes lifecycle controls and cgroup v2 metrics in a native RuneScript dashboard.

[Documentation](docs/README.md) · [Build the website](site/README.md)

## Build and run

Build the Linux x86-64 launcher from the repository root with RuneScript, NASM, and a C toolchain.

```sh
runescript build --target native --arch x86-64 --externlibc=gnu -o ark cli/launcher.rsc
./ark --help
./ark --version
./ark config check config/example.json
```

`ark` is a native executable. Help and version run directly. The other commands load their RuneScript modules through the VM on your `PATH`. Keep the launcher at the repository root so it can locate those modules.

`config check` reads the supplied JSON file and prints the effective settings. A minimal file contains `{}`. The current settings are:

| Setting | Default | Accepted value |
| --- | --- | --- |
| `dataRoot` | `/var/lib/ark` | Absolute Linux path |
| `runtimeExecutable` | `crun` | Command name or absolute executable path |

The check validates the file's structure and values without creating a data directory or probing the runtime. It returns status 1 for a file or validation error and status 2 for invalid CLI usage.

## Manage containers

Build the image/Compose helper with Go 1.26.11 or newer and install `crun`. The supervisor needs the Linux RuneScript VM with `std:socket` and `rune:unix`, and a private `XDG_RUNTIME_DIR`.

```sh
go -C modules/compose build -o ../../ark-compose .
./ark supervisor start
./ark ping
./ark run -d --name node-worker node:24.24.0-alpine node -e 'setInterval(() => {}, 1000)'
./ark ps
./ark inspect node-worker
./ark kill node-worker
./ark rm node-worker
./ark supervisor shutdown
```

Use `create` followed by `start` if the workload should wait before executing. Use `stop` for SIGTERM, `kill` for SIGKILL, and `restart` for a graceful stop followed by a fresh OCI execution. The supervisor can be shut down and restarted while containers keep running. It reconciles OCI state on startup and retains exit codes when the per-container monitor can record them.

See the [managed container guide](docs/guides/containers.md) for lifecycle behavior, [local control](docs/guides/local-control.md) for socket configuration, and [resource monitoring](docs/architecture/container-metrics.md) for rootless cgroup setup.

## Local OCI smoke test

Use `ark runtime smoke [--config FILE] ROOTFS COMMAND [ARG...]` to run a foreground fixture with `crun`. Ark generates a temporary OCI bundle with a user namespace and cleans it up after the runtime exits. The [runtime guide](docs/guides/runtime-smoke.md) includes a complete example.

## Desktop dashboard

Run `./ark ui` from an X11 or XWayland session with an OpenGL-enabled RuneScript build on your `PATH`. The Containers view shows managed and foreground containers. Inspect a managed row for lifecycle controls, exit status and resource samples when the host delegates cgroups. Switch to **Images** to see locally cached image references. Click **Refresh** or press Enter to update the current view.

The dashboard uses the same socket as `ark ping`. You can also launch it with `./ark ui --socket /absolute/path/ark.sock`. See the [desktop guide](docs/guides/desktop.md) for the RuneScript build command and a two-terminal example.

## Docker Compose

`ark compose inspect FILE` validates a Compose YAML file and summarizes its services. `ark ui --compose FILE` opens the same project in a desktop inspector. The [Compose guide](docs/guides/compose.md) covers the helper build and a one-service Node.js toolchain sample from Docker.

Run the pinned Alpine Node.js fixture in a terminal, or add `-d` to retain its container and exit status in the supervisor inventory.

```sh
./ark compose run tests/fixtures/node-toolchain/compose.yaml
./ark supervisor start
./ark compose run -d tests/fixtures/node-toolchain/compose.yaml
./ark compose ps tests/fixtures/node-toolchain/compose.yaml
```

Ark selects the only service automatically. Digest-pinned images can run offline once cached. Compose services can set `environment` and `pull_policy`. The [Node.js guide](docs/guides/node-toolchain.md) explains the fixture and its expected output. The [image store guide](docs/guides/images.md) covers persistence, inspection and reclaiming space.

```sh
./ark image ls
./ark ps
```

`ark ps` also shows foreground OCI runs in the current runtime session. Managed containers stay in the inventory after exit until explicitly removed.

The development launcher is built for x86-64 glibc. ARK's full host libc qualification is pending.

ARK is licensed under the [Apache License, Version 2.0](LICENSE). See the [dependency and licensing inventory](docs/architecture/dependency-licenses.md) for third-party components and redistribution obligations.
