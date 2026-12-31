# Ark documentation

Ark is a Linux container engine with a native RuneScript launcher. The guides cover building Ark, supervising detached rootless workloads, running Compose services, managing cached images, and controlling containers from the CLI and desktop.

## Start here

- [Build Ark and run a container](guides/getting-started.md) from the repository checkout.
- [Docker Compose](guides/compose.md) explains YAML inspection, image-based services, and the supported fields.
- [Alpine Node.js fixture](guides/node-toolchain.md) runs a pinned toolchain image with one command.

## Work with Ark

- [Managed containers](guides/containers.md) covers detached execution, lifecycle commands, and recovery.
- [Local control](guides/local-control.md) covers the supervisor and authenticated Unix socket.
- [Desktop workspace](guides/desktop.md) covers container search and controls, image management, Compose inspection, monitoring, and appearance settings.
- [Local images](guides/images.md) explains the OCI cache and image commands.
- [Local OCI runtime](guides/runtime-smoke.md) runs a program from an existing root filesystem.
- [Supervisor architecture](architecture/supervisor.md) explains storage, lifecycle, and crash recovery.
- [Resource monitoring](architecture/container-metrics.md) explains cgroup delegation, sampling, and unavailable values.
- [Dependency and licensing inventory](architecture/dependency-licenses.md) records the audited build and runtime inputs.
