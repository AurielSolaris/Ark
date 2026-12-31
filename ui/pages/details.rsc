package detailsPage;

use "./ui/components.rsc";
use "./ui/telemetry.rsc";
use "./ui/theme.rsc";
use "rune:ui";
use "std:json";

public ui.Node view(theme.Palette colors, json.Value record, ui.Node actions) {
    if (json.isNull(record)) {
        return components.column([components.title(colors, "Container details"), actions,
            components.detail(colors, "Refresh to retry the container inspection.")], 10);
    }
    string name = components.field(record, "name");
    string state = components.field(record, "status");
    string project = components.field(record, "project");
    string status = components.status(state);
    if (state == "stopped") {
        status += "   Exit " + components.amount(components.number(record, "exitCode"), 1, "") +
            "   Signal " + components.amount(components.number(record, "exitSignal"), 1, "");
    } else {
        int64 pid = components.number(record, "pid");
        if (pid > 0) {
            status += "   PID " + (string)pid;
        }
        int64 uptime = components.number(record, "uptimeMs");
        if (uptime >= 0) {
            status += "   Uptime " + components.amount(uptime, 1000, " s");
        }
    }
    Array<ui.Node> metadata = [components.text(status, 24, 16, components.statusColor(colors, state)),
        components.detail(colors, "ID  " + components.field(record, "id") +
            "   Runtime ID  " + components.field(record, "runtimeId")),
        components.detail(colors, "Image  " + components.field(record, "image")),
        components.detail(colors, "Digest  " + components.field(record, "digest"))];
    if (project != "") {
        metadata.push(components.detail(colors, "Compose  " + project + "/" + components.field(record, "service")));
    }
    Array<ui.Node> parts = [components.title(colors, name), actions, components.panel(colors, metadata),
        telemetry.current(colors, record), telemetry.history(colors, record)];
    string failed = components.field(record, "error");
    if (failed != "") {
        parts.push(components.notice(colors, failed, true));
    }
    return components.column(parts, 8);
}
