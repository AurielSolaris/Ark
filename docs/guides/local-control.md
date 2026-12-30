# Local supervisor control

Ark uses the Linux RuneScript VM with `std:socket` and `rune:unix`. See [getting started](getting-started.md) for the native launcher and helper builds.

```sh
./ark supervisor start
./ark ping
./ark supervisor shutdown
```

Use `./ark serve` to run the same supervisor in the foreground and see its diagnostics. A successful ping prints `pong`. Shutdown closes the listener and releases the supervisor's locks. Running workloads and their exit monitors keep going.

## Socket selection

The default socket is `$XDG_RUNTIME_DIR/ark.sock`. Its parent must be a private directory owned by the caller. You can override the path with `ARK_SOCKET` for all clients, or `--socket /absolute/path/ark.sock` on `serve`, `ping`, `supervisor start`, `supervisor shutdown`, and `ui`. A supervisor and its clients also need the same data home when using image or Compose preparation.

```sh
ark_runtime=$(mktemp -d)
export XDG_RUNTIME_DIR="$ark_runtime"
./ark serve
```

The socket is accessible only to its owner, and both ends verify the peer's effective UID through Linux Unix socket credentials. Two exclusive leases protect the endpoint and persistent store through exclusive file locks. If a crash leaves a socket behind, the next supervisor under the same UID can reclaim it after verifying that no listener responds. Busy endpoints and unrelated files are preserved.

The protocol supports one bounded request and response per connection. It retains the original `ARK/1 PING` exchange and adds JSON lifecycle messages. Managed actions and sampling share one serialized RuneScript supervisor. See the [supervisor architecture](../architecture/supervisor.md) for recovery and storage details.

## Verify the control path

```sh
runescript check -Werror --module-dir . cli/control.rsc
ARK_TEST_IPC=1 python3 -B -m unittest discover -s tests/integration -p test_supervisor.py
```
