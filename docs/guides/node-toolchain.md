# Alpine Node.js toolchain fixture

With `crun` and the [Ark launcher and Compose helper](compose.md) available, run the [one-service Compose fixture](../../tests/fixtures/node-toolchain/compose.yaml) from the Ark checkout.

```sh
./ark compose run tests/fixtures/node-toolchain/compose.yaml
```

The verified output is `v24.24.0`. The fixture pins the Linux x86-64 Alpine 3.25.1 image by digest. Node and its musl libraries come from the image. Ark stores the OCI blobs in the [per-user image store](images.md) and extracts a temporary root filesystem for each run. Then `crun` runs Node with an isolated user namespace. The host needs to permit unprivileged user namespaces. [Official Node.js images](https://hub.docker.com/_/node)

For file inspection, run `./ark compose inspect tests/fixtures/node-toolchain/compose.yaml` or open it with `./ark ui --compose tests/fixtures/node-toolchain/compose.yaml`.

Once cached, this digest-pinned workload can run without contacting Docker Hub. Use `./ark image ls` to see the cached reference and its resolved manifest digest.
