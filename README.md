# ARK

<p align="center">
  <img src="logo/ark-256.png" alt="Ark logo" width="160">
</p>

ARK is a Linux container engine in development. It runs image-based Compose services with rootless `crun`, caches OCI layers per user, and shows foreground containers in a native desktop dashboard.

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

## Local control

`serve` and `ping` require a Linux RuneScript VM with `std:socket`. Put that build of `runescript` on your `PATH`. With `XDG_RUNTIME_DIR` set, both commands use `$XDG_RUNTIME_DIR/ark.sock`.

```sh
# Terminal 1
./ark serve

# Terminal 2
./ark ping
```

A successful ping prints `pong`. Use `--socket /absolute/path/ark.sock` on both commands to select another socket in a directory you control. Ark restricts access to the socket to its owner and checks the peer's effective user ID on both ends.

Stop the foreground server with Ctrl+C. RuneScript closes the listener when the process exits. The socket pathname can remain on disk. Once the server has stopped, remove its socket file before starting another server at the same path.

See the [local control guide](docs/guides/local-control.md) for VM build instructions, verification commands, and the module boundaries.

## Local OCI smoke test

Use `ark runtime smoke [--config FILE] ROOTFS COMMAND [ARG...]` to run a foreground fixture with `crun`. Ark generates a temporary OCI bundle with a user namespace and cleans it up after the runtime exits. The [runtime guide](docs/guides/runtime-smoke.md) includes a complete example.

## Desktop dashboard

Run `./ark ui` from an X11 or XWayland session with an OpenGL-enabled RuneScript build on your `PATH`. The dashboard shows local control status and a snapshot of foreground Compose containers. Switch to **Images** to see locally cached image references. Click **Refresh** or press Enter to update the current view.

The dashboard uses the same socket as `ark ping`. You can also launch it with `./ark ui --socket /absolute/path/ark.sock`. See the [desktop guide](docs/guides/desktop.md) for the RuneScript build command and a two-terminal example.

## Docker Compose

`ark compose inspect FILE` validates a Compose YAML file and summarizes its services. `ark ui --compose FILE` opens the same project in a desktop inspector. The [Compose guide](docs/guides/compose.md) covers the helper build and a one-service Node.js toolchain sample from Docker.

With `crun` installed and Go 1.26.11 or later, build the Compose helper and run the pinned Alpine Node.js fixture.

```sh
go -C modules/compose build -o ../../ark-compose .
./ark compose run tests/fixtures/node-toolchain/compose.yaml
```

Ark selects the only service automatically. Digest-pinned images can run offline once cached. Compose services can set `environment` and `pull_policy`. The [Node.js guide](docs/guides/node-toolchain.md) explains the fixture and its expected output. The [image store guide](docs/guides/images.md) covers persistence, inspection and reclaiming space.

```sh
./ark image ls
./ark ps
```

`ark ps` shows the state of foreground Compose containers in the current `XDG_RUNTIME_DIR`. For a specific container, use `ark container inspect ID` or `ark container stop ID` with the full ID from that listing.

Ark's planned [container task manager](docs/architecture/container-metrics.md) will show per-container CPU, memory, I/O, and process use in the desktop window.

The development launcher is built for x86-64 glibc. ARK's full host libc qualification is pending.

ARK is licensed under the [Apache License, Version 2.0](LICENSE). See the [dependency and licensing inventory](docs/architecture/dependency-licenses.md) for third-party components and redistribution obligations.
