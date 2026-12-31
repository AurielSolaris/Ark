package telemetry;

use "./ui/components.rsc";
use "./ui/theme.rsc";
use "rune:ui";
use "std:json";

public bool available(json.Value sample) {
    return json.kind(sample) == "object" && json.has(sample, "available") &&
        json.asBool(json.get(sample, "available"));
}

public float64 cpu(json.Value sample, string key) {
    if (json.kind(sample) != "object" || !json.has(sample, key) ||
        json.kind(json.get(sample, key)) != "number") {
        return -1.0;
    }
    return json.asFloat(json.get(sample, key));
}

public string percent(float64 value) {
    if (value < 0.0) { return "Unavailable"; }
    int tenths = (int)(value * 10.0 + 0.5);
    return (string)(tenths / 10) + "." + (string)(tenths % 10) + "%";
}

public ui.Node history(theme.Palette colors, json.Value record) {
    Array<json.Value> samples = [];
    if (json.has(record, "cpuHistory")) {
        samples = json.items(json.get(record, "cpuHistory"));
    }
    if (samples.length == 0) {
        return components.panel(colors, [components.section(colors, "CPU history"),
            components.detail(colors, "No history is available for this container generation.")]);
    }
    float64 peak = 100.0;
    float64 high = 0.0;
    float64 low = cpu(samples[0], "percent");
    for each (json.Value sample in samples) {
        float64 usage = cpu(sample, "percent");
        if (usage > high) { high = usage; }
        if (usage < low) { low = usage; }
    }
    if (high > peak) { peak = (float64)(((int)high / 100 + 1) * 100); }
    Array<ui.Node> marks = [];
    for each (json.Value sample in samples) {
        int height = (int)(cpu(sample, "percent") / peak * 74.0);
        if (height < 1) { height = 1; }
        marks.push(components.box(components.fill(), height, colors.accent));
    }
    ui.LayoutOptions chart = components.spacing(components.full(), ui.fixed(78), 0, 3);
    chart.crossAlign = ui.end();
    float64 latest = cpu(samples[samples.length - 1], "percent");
    string summary = (string)samples.length + " samples | Latest " + percent(latest) +
        " | Low " + percent(low) + " | High " + percent(high);
    return components.panel(colors, [components.section(colors, "CPU history"),
        components.detail(colors, "Scale 0-" + (string)(int)peak + "% of one CPU core"),
        ui.row(chart, marks), components.rule(colors), components.detail(colors, summary)]);
}

private string ioValue(json.Value sample, string byteKey, string operationKey) {
    if (!json.has(sample, "io")) { return "Unavailable"; }
    json.Value totals = json.get(sample, "io");
    string size = components.bytes(components.number(totals, byteKey));
    int64 operations = components.number(totals, operationKey);
    if (operations >= 0) { size += " / " + (string)operations + " ops"; }
    return size;
}

public ui.Node current(theme.Palette colors, json.Value record) {
    if (!json.has(record, "metrics")) {
        return components.notice(colors, "Resource telemetry is unavailable for foreground containers.", false);
    }
    json.Value sample = json.get(record, "metrics");
    if (!available(sample)) {
        return components.notice(colors, components.field(sample, "reason"), false);
    }
    string memory = components.bytes(components.number(sample, "memoryBytes"));
    string limit = components.bytes(components.number(sample, "memoryLimitBytes"));
    if (components.field(sample, "memoryLimitBytes") == "max") { limit = "Unlimited"; }
    string processes = components.amount(components.number(sample, "processes"), 1, "");
    return components.panel(colors, [components.section(colors, "Resource snapshot"),
        components.text("CPU " + percent(cpu(sample, "cpuPercent")) + "   Memory " + memory +
            " / " + limit + "   Processes " + processes, 24, 15, colors.ink),
        components.detail(colors, "Block I/O totals   Read " + ioValue(sample, "rbytes", "rios") +
            "   Written " + ioValue(sample, "wbytes", "wios"))]);
}
