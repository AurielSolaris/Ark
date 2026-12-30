# Ark desktop dashboard

The dashboard runs on the Linux RuneScript VM with `rune:ui` and its OpenGL presenter. It needs a C toolchain, X11 and OpenGL development headers for the build, and an X11 or XWayland session with GLX at runtime.

From the RuneScript checkout, build the desktop-enabled VM.

```sh
runescript_bin=$(mktemp -d)
CGO_ENABLED=1 go build -tags runescript_ui_gl -o "$runescript_bin/runescript" ./cmd/runescript
export PATH="$runescript_bin:$PATH"
```

From the Ark checkout, build the native launcher, then start the [supervisor](local-control.md).

```sh
runescript build --target native --arch x86-64 --externlibc=gnu -o ark cli/launcher.rsc
./ark supervisor start
```

Open the dashboard in another terminal with the desktop VM on its `PATH`.

```sh
./ark ui
```

The **Containers** view shows managed workloads from the supervisor and foreground runs from the current runtime session. Rows show the name, ID, image and status. For managed workloads, the overview also shows uptime and the available CPU, memory and process metrics. Open **Images** for the local image inventory.

Click **Inspect** on a managed workload to see the image digest, OCI state, exit status, memory limit, block I/O and recent CPU samples. The detail view offers **Start** and **Remove** for created or stopped workloads, and **Stop** and **Restart** while they are running. The actions use the same supervisor API as the CLI. Resource details explain when [cgroup metrics](../architecture/container-metrics.md) are unavailable.

Use **Refresh** or Enter to update the current view. Scroll over the list to see more rows. Foreground runs leave the list when they finish. Close the window with Escape or the window manager. Running workloads continue after the window closes.

Both commands use `$XDG_RUNTIME_DIR/ark.sock` by default. To select another endpoint, set `ARK_SOCKET` in both environments or pass the same `--socket /absolute/path/ark.sock` to both.

## Inspect a Compose file

After [building the Compose helper](compose.md), open the one-service Alpine Node.js fixture in the inspector.

```sh
./ark ui --compose tests/fixtures/node-toolchain/compose.yaml
```

The inspector reads the YAML and displays its services and image references. Click **Reload** or press Enter after editing the file.

## Module boundaries

The container and image views live in `ui/container_inventory.rsc` and `ui/image_inventory.rsc`, with shared rows in `ui/inventory_view.rsc`. The dashboard layout lives in `ui/dashboard.rsc`, and `ui/glass.rsc` renders the azure backdrop and refractive Refresh button. The managed detail panel lives in `ui/container_details.rsc`. The desktop entry point handles window events and uses the lifecycle and telemetry client shared with the CLI.


For an opt-in X11 integration test with the OpenGL VM and OCI helper built, run:

```sh
ARK_TEST_OCI=1 ARK_TEST_DESKTOP=1 python3 -B -m unittest discover -s tests/integration -p test_supervisor.py -k desktop
```
