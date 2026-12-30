package containerDetails;

use "rune:ui";
use "std:json";

private string text(json.Value row, string key) {
    return json.asString(json.get(row, key));
}

private string amount(json.Value value, int64 divisor, string units) {
    if (json.isNull(value)) {
        return "—";
    }
    if (json.kind(value) == "string") {
        return "unlimited";
    }
    return (string)(json.asInt64(value) / divisor) + units;
}

private string percent(json.Value value) {
    if (json.isNull(value)) {
        return "—";
    }
    int tenths = (int)(json.asFloat(value) * 10.0 + 0.5);
    return (string)(tenths / 10) + "." + (string)(tenths % 10) + "%";
}

public string overview(json.Value row) {
    string status = text(row, "status");
    if (!json.has(row, "metrics") || status != "running") {
        return status;
    }
    json.Value metrics = json.get(row, "metrics");
    string uptime = amount(json.get(row, "uptimeMs"), 1000, "s");
    if (!json.asBool(json.get(metrics, "available"))) {
        return status + " · " + uptime + " · Metrics unavailable";
    }
    return status + " · " + uptime + " · CPU " + percent(json.get(metrics, "cpuPercent")) +
        " · " + amount(json.get(metrics, "memoryBytes"), 1048576, " MiB") +
        " · " + amount(json.get(metrics, "processes"), 1, " proc");
}

private string ioSummary(json.Value metrics) {
    json.Value io = json.get(metrics, "io");
    if (json.isNull(io)) {
        return "Block I/O unavailable";
    }
    return "Block I/O  Read " + amount(json.get(io, "rbytes"), 1, " B") +
        " / " + amount(json.get(io, "rios"), 1, " ops") +
        "  ·  Written " + amount(json.get(io, "wbytes"), 1, " B") +
        " / " + amount(json.get(io, "wios"), 1, " ops");
}

private string history(json.Value row) {
    Array<json.Value> points = json.items(json.get(row, "cpuHistory"));
    if (points.length == 0) {
        return "CPU history unavailable";
    }
    string line = "Recent CPU  ";
    int first = 0;
    if (points.length > 12) {
        first = points.length - 12;
    }
    for (int index = first; index < points.length; index++) {
        if (index > first) {
            line += "  ";
        }
        line += percent(json.get(points[index], "percent"));
    }
    return line;
}

public ui.Node view(json.Value row, string feedback, ui.Node actions) {
    string name = text(row, "name");
    string id = text(row, "id");
    string digest = text(row, "digest");
    string image = text(row, "image");
    string project = text(row, "project");
    if (project != "") {
        project = " · " + project + "/" + text(row, "service");
    }
    string state = "State  " + text(row, "status") + "  ·  Uptime  " + amount(json.get(row, "uptimeMs"), 1000, "s");
    if (text(row, "status") == "stopped") {
        state = "State  stopped  ·  Exit " + amount(json.get(row, "exitCode"), 1, "") +
            "  ·  Signal " + amount(json.get(row, "exitSignal"), 1, "");
    }
    json.Value runtime = json.get(row, "runtime");
    if (!json.isNull(runtime)) {
        state += "  ·  Init PID " + (string)json.asInt(json.get(runtime, "pid"));
    }
    json.Value metrics = json.get(row, "metrics");
    string usage = "";
    string block = "";
    if (json.asBool(json.get(metrics, "available"))) {
        usage = "CPU " + percent(json.get(metrics, "cpuPercent")) + " · Memory " +
            amount(json.get(metrics, "memoryBytes"), 1048576, " MiB") + " / " +
            amount(json.get(metrics, "memoryLimitBytes"), 1048576, " MiB") +
            " · Processes " + amount(json.get(metrics, "processes"), 1, "");
        block = ioSummary(metrics);
    } else {
        usage = text(metrics, "reason");
    }
    string cpu = history(row);
    string error = text(row, "error");
    string note = feedback;
    if (note == "" && error != "") {
        note = error;
    }
    template {
        <Column css="
            Column { width: 100%; height: 100%; gap: 5px; overflow: hidden; font-family: sans-serif; }
            .title { width: 100%; height: 28px; color: #14294a; font-size: 21px; }
            .identity { width: 100%; height: 18px; color: #334f77; font-family: monospace; font-size: 12px; }
            .line { width: 100%; height: 19px; color: #294566; font-size: 13px; }
            .feedback { width: 100%; height: 20px; color: #294566; font-size: 13px; }
        ">
            <Text class="title">{{ name }}</Text>
            <Text class="identity">{{ id + project }}</Text>
            <Text class="identity">{{ image }}</Text>
            <Text class="identity">{{ digest }}</Text>
            <Text class="line">{{ state }}</Text>
            <Text class="line">{{ usage }}</Text>
            <Text class="line">{{ block }}</Text>
            <Text class="line">{{ cpu }}</Text>
            {{ actions }}
            <Text class="feedback">{{ note }}</Text>
        </Column>
    }
}
