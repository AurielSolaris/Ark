package overviewPage;

use "./ui/components.rsc";
use "./ui/telemetry.rsc";
use "./ui/theme.rsc";
use "rune:ui";
use "std:json";

private ui.Node count(theme.Palette colors, string name, int value) {
    return ui.background(ui.column(components.spacing(components.fill(), ui.fixed(85), 14, 4),
        [components.text((string)value, 32, 27, colors.ink), components.detail(colors, name)]), colors.surface);
}

public ui.Node view(theme.Palette colors, Array<json.Value> records, bool online, string connection) {
    int running = 0;
    int stopped = 0;
    int cpuCount = 0;
    int memCount = 0;
    int64 memory = 0;
    float64 cpuTotal = 0.0;
    Array<json.Value> recent = [];
    for each (json.Value record in records) {
        string state = components.field(record, "status");
        if (state == "running") { running++; }
        if (state == "stopped") { stopped++; }
        if (json.has(record, "metrics") && telemetry.available(json.get(record, "metrics"))) {
            json.Value sample = json.get(record, "metrics");
            float64 sampleCPU = telemetry.cpu(sample, "cpuPercent");
            int64 sampleMemory = components.number(sample, "memoryBytes");
            if (sampleCPU >= 0.0) { cpuTotal += sampleCPU; cpuCount++; }
            if (sampleMemory >= 0) { memory += sampleMemory; memCount++; }
        }
        int64 time = components.number(record, "createdAtMs");
        if (time > 0) {
            int index = recent.length;
            while (index > 0 && time > components.number(recent[index - 1], "createdAtMs")) {
                index--;
            }
            if (index < 5) {
                recent.insert(index, record);
                if (recent.length > 5) { recent = recent.slice(0, 5); }
            }
        }
    }
    string cpuSummary = "CPU unavailable";
    string memorySummary = "Memory unavailable";
    if (cpuCount > 0) {
        cpuSummary = "CPU " + telemetry.percent(cpuTotal) + " across " + (string)cpuCount + " reporting";
    }
    if (memCount > 0) {
        memorySummary = components.bytes(memory) + " memory across " + (string)memCount + " reporting";
    }
    string signal = "Supervisor offline";
    ui.Color ink = colors.danger;
    if (online) { signal = "Supervisor connected"; ink = colors.positive; }
    Array<ui.Node> activity = [components.section(colors, "Recently created")];
    if (recent.length == 0) {
        activity.push(components.detail(colors, "Managed workloads will appear here after creation."));
    }
    for each (json.Value record in recent) {
        string name = components.field(record, "name");
        string state = components.field(record, "status");
        activity.push(components.row([components.label(name, components.fill(), 23, 14, colors.ink, false),
            components.label(components.status(state), ui.fixed(100), 23, 13,
            components.statusColor(colors, state), false)], 29, 10));
    }
    return components.column([components.title(colors, "Overview"),
        components.row([count(colors, "Containers", records.length), count(colors, "Running", running),
            count(colors, "Stopped", stopped)], 88, 10),
        components.panel(colors, [components.section(colors, "Resource snapshot"),
            components.text(cpuSummary, 23, 15, colors.ink), components.detail(colors, memorySummary)]),
        components.panel(colors, [components.text(signal, 24, 16, ink), components.detail(colors, connection)]),
        components.panel(colors, activity)], 10);
}
