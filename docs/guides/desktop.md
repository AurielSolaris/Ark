# Ark desktop dashboard

The dashboard runs on the Linux RuneScript VM with `rune:ui` and its OpenGL presenter. It needs a C toolchain, X11 and OpenGL development headers for the build, and an X11 or XWayland session with GLX at runtime.

From the RuneScript checkout, build the desktop-enabled VM.

```sh
runescript_bin=$(mktemp -d)
CGO_ENABLED=1 go build -tags runescript_ui_gl -o "$runescript_bin/runescript" ./cmd/runescript
export PATH="$runescript_bin:$PATH"
```

From the Ark checkout, start a [control server](local-control.md) in one terminal and open the dashboard in another terminal that has the desktop VM on its `PATH`.

```sh
./ark serve
```

```sh
./ark ui
```

The dashboard displays the socket location and whether it received a valid reply. It shows the error when the server is unavailable. Click **Refresh** or press Enter to check again. Close the window with Escape or the window manager.

Both commands use `$XDG_RUNTIME_DIR/ark.sock` by default. To choose another socket, pass the same `--socket /absolute/path/ark.sock` to both.

The dashboard layout lives in `ui/dashboard.rsc`. The desktop entry point handles window events and uses the same control client as `ark ping`.
