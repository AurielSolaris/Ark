package metrics;

use "rune:unix";
use "std:fs";
use "std:json";
use "std:path";
use "std:process";
use "std:string";
use "std:time";

public struct Sample {
    json.Value data;
    int64 cpu;
    int64 at;
    json.Value io;
}

public string cgroupParent() {
    string parent = process.env("ARK_CGROUP_PARENT");
    if (parent == "") {
        return "";
    }
    if (!string.hasPrefix(parent, "/") || parent == "/" ||
        !fs.isFile("/sys/fs/cgroup/cgroup.controllers")) {
        throw new ArgumentError("ARK_CGROUP_PARENT must be a non-root cgroup v2 path relative to /sys/fs/cgroup, starting with /");
    }
    string directory = "/sys/fs/cgroup" + parent;
    if (unix.realPath(directory) != directory || !fs.isFile(path.join(directory, "cgroup.controllers"))) {
        throw new Error("ARK_CGROUP_PARENT does not name an existing cgroup v2 directory");
    }
    return parent;
}

private string read(unix.Root directory, string filename) {
    try {
        unix.File file = unix.openFile(directory, filename, false);
        try {
            // Most controller files fit in one page. Allow larger process
            // and device lists without allocating 64 KiB for every counter.
            Array<uint8> bytes = unix.readAt(file, 0, 4096);
            if (bytes.length == 4096) {
                bytes = unix.readAt(file, 0, 65536);
                if (bytes.length == 65536 && unix.readAt(file, 65536, 1).length > 0) {
                    // Omit oversized files instead of publishing partial totals.
                    return "";
                }
            }
            return string.trimSpace(string.fromBytes(bytes));
        } finally {
            unix.close(file);
        }
    } catch (Error error) {
        return "";
    }
}

private json.Value counter(string input) {
    if (input == "") {
        return json.nullValue();
    }
    return json.fromInt64((int64)input);
}

private json.Value keyValues(string data) {
    Array<string> keys = [];
    Array<json.Value> values = [];
    for each (string line in string.split(data, "\n")) {
        Array<string> pair = string.splitN(line, " ", 2);
        if (pair.length == 2) {
            keys.push(pair[0]);
            values.push(counter(pair[1]));
        }
    }
    if (keys.length == 0) {
        return json.nullValue();
    }
    return json.fromObject(keys, values);
}

private json.Value ioTotals(string data) {
    Array<string> keys = ["rbytes", "wbytes", "rios", "wios", "dbytes", "dios"];
    Array<int64> totals = [0, 0, 0, 0, 0, 0];
    Array<bool> present = [false, false, false, false, false, false];
    for each (string line in string.split(data, "\n")) {
        for each (string field in string.fields(line)) {
            Array<string> pair = string.splitN(field, "=", 2);
            if (pair.length != 2) {
                continue;
            }
            for (int i = 0; i < keys.length; i++) {
                if (keys[i] == pair[0]) {
                    totals[i] += (int64)pair[1];
                    present[i] = true;
                }
            }
        }
    }
    Array<json.Value> values = [];
    for (int i = 0; i < keys.length; i++) {
        if (present[i]) {
            values.push(json.fromInt64(totals[i]));
        } else {
            values.push(json.nullValue());
        }
    }
    return json.fromObject(keys, values);
}

public Sample unavailable(string reason) {
    return Sample{data: json.fromObject(["available", "reason"], [json.fromBool(false), json.fromString(reason)]),
        cpu: -1, at: 0, io: json.nullValue()};
}

private json.Value rates(json.Value current, Sample previous, int64 at) {
    if (json.kind(current) != "object" || json.kind(previous.io) != "object" || at <= previous.at) {
        return json.nullValue();
    }
    Array<string> names = json.keys(current);
    Array<json.Value> values = [];
    for each (string name in names) {
        json.Value after = json.get(current, name);
        json.Value before = json.get(previous.io, name);
        if (json.isNull(after) || json.isNull(before) || json.asInt64(after) < json.asInt64(before)) {
            values.push(json.nullValue());
        } else {
            values.push(json.fromFloat((float64)(json.asInt64(after) - json.asInt64(before)) *
                1000000000.0 / (float64)(at - previous.at)));
        }
    }
    return json.fromObject(names, values);
}

private json.Value processCount(string pids) {
    if (pids == "") {
        return json.nullValue();
    }
    return json.fromInt(string.fields(pids).length);
}

// Require init to belong to this exact generation's cgroup before and
// after the read. Missing controllers produce null fields.
public Sample sample(string group, int pid, Sample previous) {
    if (group == "") {
        return unavailable("No delegated cgroup configured for this container.");
    }
    try {
        string proc = "/proc/" + (string)pid + "/cgroup";
        string expected = "\n0::" + group + "\n";
        if (pid < 1 || !string.contains("\n" + fs.readFile(proc) + "\n", expected)) {
            return unavailable("Container init is not in the expected cgroup.");
        }
        Sample result = collect("/sys/fs/cgroup" + group, previous);
        if (!string.contains("\n" + fs.readFile(proc) + "\n", expected)) {
            return unavailable("Container init moved or exited during collection.");
        }
        return result;
    } catch (Error error) {
        return unavailable("The container cgroup could not be read.");
    }
}

public Sample collect(string directory, Sample previous) {
    unix.Root root = unix.openRoot(directory);
    try {
        int64 at = time.nowNanoSec();
        json.Value cpu = keyValues(read(root, "cpu.stat"));
        int64 usage = -1;
        json.Value percent = json.nullValue();
        if (json.kind(cpu) == "object" && json.has(cpu, "usage_usec")) {
            usage = json.asInt64(json.get(cpu, "usage_usec"));
            if (previous.cpu >= 0 && usage >= previous.cpu && at > previous.at) {
                percent = json.fromFloat((float64)(usage - previous.cpu) * 100000.0 / (float64)(at - previous.at));
            }
        }
        string maximum = read(root, "memory.max");
        json.Value limit = json.nullValue();
        if (maximum == "max") {
            limit = json.fromString("max");
        } else {
            limit = counter(maximum);
        }
        string io = read(root, "io.stat");
        json.Value ioData = json.nullValue();
        if (io != "") {
            ioData = ioTotals(io);
        }
        json.Value data = json.fromObject(["available", "sampledAtMs", "cpu", "cpuPercent", "memoryBytes",
            "memoryLimitBytes", "memoryEvents", "io", "ioPerSecond", "processes", "tasks"],
            [json.fromBool(true), json.fromInt64(at / 1000000), cpu, percent,
             counter(read(root, "memory.current")), limit, keyValues(read(root, "memory.events")), ioData,
             rates(ioData, previous, at), processCount(read(root, "cgroup.procs")), counter(read(root, "pids.current"))]);
        return Sample{data: data, cpu: usage, at: at, io: ioData};
    } finally {
        unix.close(root);
    }
}
