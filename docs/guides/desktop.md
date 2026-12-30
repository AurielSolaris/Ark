# Ark desktop dashboard

The dashboard runs on the Linux RuneScript VM with `rune:ui` and its OpenGL presenter. It needs a C toolchain, X11 and OpenGL development headers for the build, and an X11 or XWayland session with GLX at runtime.

From the RuneScript checkout, build the desktop-enabled VM.

```sh
runescript_bin=$(mktemp -d)
CGO_ENABLED=1 go build -tags runescript_ui_gl -o "$runescript_bin/runescript" ./cmd/runescript
export PATH="$runescript_bin:$PATH"
```

From the Ark checkout, build the native launcher, then start a [control server](local-control.md).

```sh
runescript build --target native --arch x86-64 --externlibc=gnu -o ark cli/launcher.rsc
./ark serve
```

Open the dashboard in another terminal with the desktop VM on its `PATH`.

```sh
./ark ui
```

The dashboard shows the socket and control server status. The **Containers** view shows foreground Compose workloads in the current `XDG_RUNTIME_DIR`, with the service, image, state and PID reported by the runtime. Open **Images** for the local inventory after building the Compose helper. These views can load while the control server is offline.

Use **Refresh** or Enter to update the current view. Scroll over the list to see more entries. Foreground runs leave the list when they finish. They use disabled cgroup management, so the dashboard displays that resource metrics are unavailable. Close the window with Escape or the window manager. Click **Stop** on a running container to request SIGTERM and use **Refresh** to confirm its state. Closing the window leaves running workloads alone.

Both commands use `$XDG_RUNTIME_DIR/ark.sock` by default. To choose another socket, pass the same `--socket /absolute/path/ark.sock` to both.

## Inspect a Compose file

After [building the Compose helper](compose.md), open the one-service Alpine Node.js fixture in the inspector.

```sh
./ark ui --compose tests/fixtures/node-toolchain/compose.yaml
```

The inspector reads the YAML and displays its services and image references. Click **Reload** or press Enter after editing the file.

## Module boundaries

The container and image views live in `ui/container_inventory.rsc` and `ui/image_inventory.rsc`, with shared rows in `ui/inventory_view.rsc`. The dashboard layout lives in `ui/dashboard.rsc`, and `ui/glass.rsc` renders the azure backdrop and refractive Refresh button. The desktop entry point handles window events and uses the same control client as `ark ping`.
