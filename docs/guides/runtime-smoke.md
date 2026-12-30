# Run a local OCI fixture with crun

`ark runtime smoke` generates an OCI 1.1 configuration from a local root filesystem and invokes `crun` in the foreground. It passes through the runtime's stdout, stderr, and exit status and removes the temporary bundle when the runtime exits. The command uses a read-only root filesystem, a private `/dev` tmpfs, and separate Linux mount, PID, network, IPC, and UTS namespaces. The smoke profile uses an isolated runtime state directory with cgroup management disabled. [OCI Runtime Specification 1.1](https://github.com/opencontainers/runtime-spec/tree/v1.1.0)

Use a trusted fixture directory with a `dev/` subdirectory and an executable inside the root. Pass the command as an absolute path within that root. The host needs `crun`, a Linux RuneScript VM with `rune:unix` on your `PATH`, and a [built Ark launcher](getting-started.md). From the Ark checkout, create a static fixture with your C toolchain.

```sh
fixture=$(mktemp -d)
mkdir -p "$fixture/rootfs/dev"
cc -static -x c -o "$fixture/rootfs/hello" - <<'EOF'
#include <stdio.h>
int main(void) {
    puts("hello from Ark");
    return 0;
}
EOF

./ark runtime smoke "$fixture/rootfs" /hello
```

Expected output is `hello from Ark`. Ark sets the caller's UID and GID mappings in the bundle, and `crun` creates the user namespace. The host needs to permit unprivileged user namespaces. To select another `crun` executable, pass `--config FILE` before the root filesystem argument and set `runtimeExecutable` in that file.

Ark returns status 2 for incorrect command usage and 125 if it cannot prepare the bundle or launch the runtime. Once started, `crun` supplies the exit status. The fixture keeps its local root filesystem after the run.

The CLI lives in `cli/runtime.rsc`. Bundle generation and cleanup live in `core/oci_bundle.rsc`, while the runtime arguments and child-process handling live in `modules/runtime/crun/adapter.rsc`.

The [Alpine Node.js fixture](node-toolchain.md) runs a real toolchain from a pinned OCI image.
