# Local control with `ark serve` and `ark ping`

The control commands use the Linux RuneScript Go VM and require `std:socket`. If your installed VM predates Unix stream socket support, build RuneScript from a checkout that includes it. Run these commands from that checkout.

```sh
runescript_bin=$(mktemp -d)
go build -o "$runescript_bin/runescript" ./cmd/runescript
export PATH="$runescript_bin:$PATH"
```

From the ARK checkout, check the entry points and build the Linux x86-64 launcher.

```sh
runescript check -Werror --module-dir . cli/launcher.rsc
runescript check -Werror --module-dir . cli/main.rsc
runescript check -Werror --module-dir . cli/control.rsc
runescript build --target native --arch x86-64 --externlibc=gnu -o ark cli/launcher.rsc
python3 -B -m unittest discover -s tests/integration
```

## Run a smoke test

Create a private runtime directory and start the foreground server.

```sh
ark_runtime=$(mktemp -d)
./ark serve --socket "$ark_runtime/ark.sock"
```

From another terminal, substitute the same absolute directory.

```sh
./ark ping --socket /path/to/runtime/ark.sock
```

A successful check prints `pong` and exits with status 0. Command usage errors exit with status 2. Connection and protocol errors exit with status 1. With no `--socket` argument, both commands use `$XDG_RUNTIME_DIR/ark.sock`.

Stop the foreground server with Ctrl+C. Once it has exited, remove its socket file before reusing the endpoint. A second server refuses to bind over any existing path.

## Module boundaries

- `cli/launcher.rsc` provides native help, version, and command routing. The launcher selects `cli/control.rsc` for `serve` and `ping` and hands the original arguments to the VM. The control entry point parses arguments and connects the supervisor to the Unix socket adapter.
- `ipc/unix_transport.rsc` owns connections, checks the effective user ID of both peers, and exchanges one frame in each direction. Each frame is capped at 128 bytes and ends when its sender shuts down the write side. Each exchange has a two-second timeout. The server handles one connection at a time.
- `ipc/protocol.rsc` defines the versioned wire messages. `supervisor/control.rsc` handles the request through a `string(string)` callback. It replies to `ARK/1 PING` with `ARK/1 PONG`. The CLI connects another transport by supplying the same handler.
