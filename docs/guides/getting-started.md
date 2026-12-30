# Build Ark and run a container

From the Ark checkout on Linux x86-64, build the launcher with RuneScript, NASM, and a glibc C toolchain. Put a Linux RuneScript VM with `rune:unix` and `std:socket` on your `PATH` for the runtime and local control commands.

```sh
runescript build --target native --arch x86-64 --externlibc=gnu -o ark cli/launcher.rsc
./ark --version
./ark config check config/example.json
```

## Run the Node.js fixture

Install `crun` and use Go 1.26.11 or later to build Ark's Compose helper. Keep the two executables next to each other at the repository root.

```sh
go -C modules/compose build -o ../../ark-compose .
./ark compose run tests/fixtures/node-toolchain/compose.yaml
```

The fixture prints `v24.24.0`. Ark reads the YAML, pulls or reuses the pinned Alpine image, and runs Node in a user namespace. Your host must permit unprivileged user namespaces.

## Run the fixture under the supervisor

```sh
./ark supervisor start
container_id=$(./ark compose run -d tests/fixtures/node-toolchain/compose.yaml)
./ark compose ps tests/fixtures/node-toolchain/compose.yaml
./ark inspect "$container_id"
```

The Node.js process prints its version and exits quickly. The managed container remains visible after exit. Once inspection reports `stopped`, expect `exitCode: 0` and remove the retained container with `./ark rm "$container_id"`.

## Next steps

- [Inspect or run your own Compose file](compose.md).
- [Inspect locally cached images](images.md).
- [Start the supervisor](local-control.md) and [manage a detached container](containers.md).
- [Open the desktop dashboard](desktop.md).
