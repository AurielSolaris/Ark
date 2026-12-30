# Local images

`ark compose run` prepares images in a per-user OCI image layout. The store defaults to `$XDG_DATA_HOME/ark/images/v1/linux-<architecture>`, with `$HOME/.local/share` as the base when `XDG_DATA_HOME` is unset or relative. A Compose build with `ark-compose` is required. The `dataRoot` in Ark's configuration check is independent of this per-user store.

```sh
./ark image ls
./ark image inspect REFERENCE
./ark image rm REFERENCE
./ark image prune
```

Copy a reference from `image ls` to inspect its manifest digest, config digest, media type and layer sizes. The listing shows the canonical reference and resolved native-platform manifest digest. `image rm` removes the specified reference from the index. `image prune` then deletes unreferenced blobs, preserving blobs used by any remaining image. Both commands report their work as JSON. Running containers use their own extracted root filesystems.

## Resolution and storage

- `pull_policy: missing` is the default and uses a complete local image when present. A `latest` tag still resolves against its registry. `pull_policy: always` resolves upstream each time and reuses matching blobs. `pull_policy: never` uses only verified local content. A digest-pinned image can run offline after its first pull. Multi-platform references resolve to the host's Linux architecture. [Compose pull policy reference](https://docs.docker.com/reference/compose-file/container-spec/#pull_policy)
- The helper verifies the size and SHA-256 digest of manifests, configs and compressed layers. Unusable cached blobs are fetched again when the registry is reachable.
- The private OCI layout stores one copy of each distinct compressed blob. Updates publish an atomic index after the required blobs are present. A writer lock serializes index updates. A read lease prevents prune from removing blobs while a run is extracting them.
- Each run gets a fresh root filesystem and bundle. The cache retains the image layers after those temporary files are removed. The target runtime runs the extracted filesystem read-only.

The image store lives in `modules/compose/imagestore`. The Compose helper uses go-containerregistry to resolve registry references and umoci to unpack rootless filesystems. RuneScript builds the OCI bundle and drives `crun`. The image commands call the same helper as Compose and the dashboard. Authentication, cache size limits, image import/export, and persistent writable snapshots are outside the current store.
