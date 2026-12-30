package main;

use "./supervisor/metrics.rsc";
use "std:fs";
use "std:json";
use "std:path";
use "std:process";
use "std:time";

protected int main() {
    string directory = process.args()[0];
    fs.writeFile(path.join(directory, "cpu.stat"), "usage_usec 2000\nuser_usec 1000\n");
    fs.writeFile(path.join(directory, "memory.current"), "33554432\n");
    fs.writeFile(path.join(directory, "memory.max"), "max\n");
    fs.writeFile(path.join(directory, "memory.events"), "oom 4\noom_kill 2\n");
    fs.writeFile(path.join(directory, "io.stat"), "8:0 rbytes=10 wbytes=20 rios=1 wios=2\n8:1 rbytes=15 wbytes=5 rios=2 wios=1\n");
    fs.writeFile(path.join(directory, "pids.current"), "3\n");
    fs.writeFile(path.join(directory, "cgroup.procs"), "500\n501\n");
    metrics.Sample first = metrics.collect(directory, metrics.unavailable(""));
    time.sleep(50);
    fs.writeFile(path.join(directory, "cpu.stat"), "usage_usec 14000\n");
    fs.writeFile(path.join(directory, "io.stat"), "8:0 rbytes=100 wbytes=200 rios=3 wios=4\n");
    metrics.Sample second = metrics.collect(directory, first);
    fs.remove(path.join(directory, "memory.current"));
    fs.remove(path.join(directory, "io.stat"));
    fs.remove(path.join(directory, "pids.current"));
    fs.writeFile(path.join(directory, "cpu.stat"), "usage_usec 500\n");
    metrics.Sample missing = metrics.collect(directory, second);
    fs.writeFile(path.join(directory, "memory.max"), "67108864\n");
    metrics.Sample bounded = metrics.collect(directory, missing);
    trace(json.stringify(json.fromArray([first.data, second.data, missing.data, bounded.data])));
    return 0;
}
