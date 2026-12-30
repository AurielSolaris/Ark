# Ark documentation

Ark is a Linux container engine with a native RuneScript launcher. The guides cover building Ark, running a foreground Compose service, managing cached OCI images, and inspecting or stopping containers from the CLI and desktop.

## Start here

- [Build Ark and run a container](guides/getting-started.md) from the repository checkout.
- [Docker Compose](guides/compose.md) explains YAML inspection, image-based services, and the supported fields.
- [Alpine Node.js fixture](guides/node-toolchain.md) runs a pinned toolchain image with one command.

## Work with Ark

- [Local control](guides/local-control.md) covers the foreground server, Unix socket, and ping command.
- [Desktop dashboard](guides/desktop.md) covers the OpenGL window, container snapshots, cached images, and Compose inspector.
- [Local images](guides/images.md) explains the OCI cache and image commands.
- [Local OCI runtime](guides/runtime-smoke.md) runs a program from an existing root filesystem.
- [Container task manager](architecture/container-metrics.md) describes the planned live resource view.
- [Dependency and licensing inventory](architecture/dependency-licenses.md) records the audited build and runtime inputs.
