# Ark desktop workspace

Ark uses the Linux RuneScript VM with `rune:ui` and its OpenGL presenter. Building the presenter requires a C toolchain and X11 and OpenGL development headers. Run it in an X11 or XWayland session with GLX.

From the RuneScript checkout, build the desktop-enabled VM.

```sh
runescript_bin=$(mktemp -d)
CGO_ENABLED=1 go build -tags runescript_ui_gl -o "$runescript_bin/runescript" ./cmd/runescript
export PATH="$runescript_bin:$PATH"
```

From the Ark checkout, [build the launcher and image helper](getting-started.md), then open the workspace.

```sh
./ark supervisor start
./ark ui
```

The workspace uses `$XDG_RUNTIME_DIR/ark.sock` by default. Set `ARK_SOCKET`, or pass `--socket /absolute/path/ark.sock`, to select another [control endpoint](local-control.md).

## Pages

| Page | What you can do |
| --- | --- |
| Overview | See the supervisor connection, container counts, recently created managed containers, and CPU and memory totals for reporting workloads. |
| Containers | Search by container name, ID, image, or Compose project. Filter by state, inspect managed containers, and request a stop for a visible foreground container. |
| Container details | Inspect the image digest, runtime ID, resource samples, and exit information. Start, stop, restart, or remove a managed container when its state permits. Removal asks for confirmation. |
| Images | Browse cached references, inspect compressed layer sizes and digests, and confirm reference removal or pruning. Layers can be shared across references. |
| Compose | Browse projects represented in the current container inventory, inspect their services and statuses, and start or stop eligible managed workloads. Enter a YAML path to inspect its declared services. |
| Monitoring | Read per-container CPU, memory, block I/O, and process counts. The CPU chart displays available samples for the current container generation with a scale in percent of one CPU core. |
| Settings | Switch between light and dark themes and inspect the local storage paths, supervisor socket, default OCI runtime, and cgroup availability. |

Open a Compose file directly with:

```sh
./ark ui --compose tests/fixtures/node-toolchain/compose.yaml
```

## Interaction

Use **Refresh** to reread the supervisor and update the current page. Tab cycles through visible controls, Enter activates the focused control, and the wheel or paging buttons move through lists. Press Enter in the Compose path field to inspect the file. Escape or the window manager closes Ark without stopping any containers.

Use **Settings** to change appearance for the current session. Set `ARK_UI_THEME=dark` before launching Ark to start in dark mode. The native presenter scales the logical workspace when resized. At smaller window sizes, text and controls scale with it. The current RuneScript presenter exposes keyboard and pointer input and does not provide a system accessibility tree or layout-size events to the application.

Image browsing and YAML inspection are available while the supervisor is offline. Managed actions require the supervisor. Monitoring reports unavailable counters explicitly. It shows a refresh-based snapshot and the CPU history provided by the supervisor. Memory, I/O, and process counts are current samples. See [resource monitoring](../architecture/container-metrics.md) for delegation and sampling details.

## Module boundaries

- `cli/ui.rsc` handles launcher arguments and `ui/desktop_app.rsc` owns the application shell, navigation, keyboard loop, and connection state.
- `ui/theme.rsc`, `ui/components.rsc`, and `ui/table.rsc` own palettes, layout and typography, buttons and focus, and paginated inventory rows.
- `ui/pages/` contains independent page modules. `ui/telemetry.rsc` renders the same real resource snapshot and CPU chart for details and monitoring.
- Managed workloads use the existing client in `ipc/workloads.rsc`. Images and Compose YAML use the helper methods in `modules/compose/client.rsc`.

UI/UX Pro Max guided the Overview, Containers, Images, and Monitoring pages, including the filters and chart annotations. Apple Design guided container details, Compose, Settings, the persistent sidebar, and destructive confirmations. Both tracks use the same layout, typography, controls, focus, and palette modules. The app uses a neutral Linux workspace with a blue selection accent, opaque content, and no decorative motion. [Apple HIG on layout](https://developer.apple.com/design/human-interface-guidelines/layout) · [Apple HIG on focus and selection](https://developer.apple.com/design/human-interface-guidelines/focus-and-selection)

## Verify on X11

```sh
ARK_TEST_OCI=1 ARK_TEST_DESKTOP=1 python3 -B -m unittest discover -s tests/integration -p test_supervisor.py -k desktop
```
