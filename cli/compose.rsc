package main;

use "./modules/compose/client.rsc";
use "./core/workspace.rsc";
use "./ipc/workloads.rsc";
use "./modules/runtime/foreground.rsc";
use "std:io";
use "std:json";
use "std:process";

private int runService(string filename, string service) {
    string directory = workspace.create();
    try {
        return foreground.run(directory, compose.prepare(filename, service, directory));
    } finally {
        workspace.remove(directory);
    }
}

private void projectAction(string operation, string filename, string service) {
    compose.Project project = compose.load(filename);
    workloads.Session session = workloads.local(true);
    Array<json.Value> rows = [];
    for each (json.Value row in session.list(project.name)) {
        if (service == "" || json.asString(json.get(row, "service")) == service) {
            rows.push(row);
        }
    }
    if (operation == "ps") {
        trace(json.stringify(json.fromArray(rows)));
        return;
    }
    if (rows.length == 0) {
        throw new Error("no managed containers match this Compose project and service");
    }
    for each (json.Value row in rows) {
        string status = json.asString(json.get(row, "status"));
        string id = json.asString(json.get(row, "id"));
        if (operation == "start" && status != "running" || operation == "stop" && status == "running") {
            trace(session.action(operation, id, false, true));
        } else {
            trace(id);
        }
    }
}

protected int main() {
    Array<string> args = process.args();
    string usage = "Usage: ark compose inspect FILE | run [-d|--detach] [FILE [SERVICE]] | (ps | start | stop) [FILE [SERVICE]]";
    if (args.length == 2 && (args[1] == "--help" || args[1] == "-h") ||
        args.length == 3 && args[2] == "--help") {
        trace(usage);
        return 0;
    }
    if (args.length >= 2 && (args[1] == "run" || args[1] == "ps" || args[1] == "start" || args[1] == "stop")) {
        int first = 2;
        bool detach = false;
        if (args[1] == "run" && args.length > 2 && (args[2] == "-d" || args[2] == "--detach")) {
            first++;
            detach = true;
        }
        if (args.length > first + 2) {
            io.error(usage);
            return 2;
        }
        string filename = "compose.yaml";
        string service = "";
        if (args.length > first) {
            filename = args[first];
        }
        if (args.length > first + 1) {
            service = args[first + 1];
        }
        if (filename == "" || (args.length > first + 1 && service == "")) {
            io.error(usage);
            return 2;
        }
        try {
            if (args[1] != "run") {
                projectAction(args[1], filename, service);
                return 0;
            }
            if (detach) {
                workloads.Session session = workloads.local(true);
                trace(session.composeRun(filename, service));
                return 0;
            }
            return runService(filename, service);
        } catch (Error error) {
            io.error("ark compose " + args[1] + ": " + error.message);
            return 125;
        }
    }
    if (args.length != 3 || args[1] != "inspect" || args[2] == "") {
        io.error(usage);
        return 2;
    }
    try {
        io.print(compose.inspectJSON(args[2]));
        return 0;
    } catch (Error error) {
        io.error("ark compose inspect: " + error.message);
        return 1;
    }
}
