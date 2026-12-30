package main;

use "./core/workspace.rsc";
use "./ipc/workloads.rsc";
use "./core/workload.rsc";
use "./modules/compose/client.rsc";
use "./modules/runtime/foreground.rsc";
use "std:io";
use "std:json";
use "std:process";
use "std:string";

private void help() {
    trace("Usage: ark create [--name NAME] IMAGE [COMMAND...]");
    trace("       ark run [-d|--detach] [--name NAME] IMAGE [COMMAND...]");
    trace("       ark ps [--managed | --project NAME]");
    trace("       ark (inspect | start | stop | restart | kill | rm) ID_OR_NAME");
}

private int create(Array<string> args) {
    bool detached = args[0] == "create";
    string name = "";
    int first = 1;
    while (first < args.length && string.hasPrefix(args[first], "-")) {
        if (args[first] == "-d" || args[first] == "--detach") {
            detached = true;
        } else if (args[first] == "--name" && first + 1 < args.length) {
            first++;
            name = args[first];
        } else if (args[first] == "--") {
            first++;
            break;
        } else {
            throw new ArgumentError("unsupported run option " + args[first]);
        }
        first++;
    }
    if (first >= args.length) {
        throw new ArgumentError("an OCI image reference is required");
    }
    string image = args[first];
    Array<string> command = args.slice(first + 1, args.length);
    if (detached) {
        workloads.Session session = workloads.local(true);
        trace(session.image(image, command, name, args[0] == "run"));
        return 0;
    }
    if (name != "") {
        throw new ArgumentError("use --detach with --name to create a persistent container");
    }
    string directory = workspace.create();
    try {
        return foreground.run(directory, workload.decode(json.parse(compose.prepareImageJSON(image, directory, command))));
    } finally {
        workspace.remove(directory);
    }
}

protected int main() {
    Array<string> original = process.args();
    Array<string> args = original;
    if (args.length > 0 && args[0] == "container") {
        args = original.slice(1, original.length);
    }
    if ((args.length == 1 && (args[0] == "--help" || args[0] == "-h")) ||
        (args.length == 2 && (args[1] == "--help" || args[1] == "-h"))) {
        help();
        return 0;
    }
    try {
        if (args.length > 0) {
            string action = args[0];
            if (action == "create" || action == "run") {
                return create(args);
            }
            workloads.Session session = workloads.local(false);
            if (action == "ps" || action == "ls" || action == "list") {
                if (args.length == 1) {
                    trace(json.stringify(json.fromArray(session.all())));
                    return 0;
                }
                if (args.length == 2 && args[1] == "--managed") {
                    trace(json.stringify(json.fromArray(session.list(""))));
                    return 0;
                }
                if (args.length == 3 && args[1] == "--project" && args[2] != "") {
                    trace(json.stringify(json.fromArray(session.list(args[2]))));
                    return 0;
                }
            }
            if (args.length == 2 && action == "inspect") {
                trace(json.stringify(session.inspect(args[1], true)));
                return 0;
            }
            if (args.length == 2 && (action == "start" || action == "stop" || action == "restart" ||
                action == "kill" || action == "rm")) {
                trace(session.action(action, args[1], true, true));
                return 0;
            }
        }
    } catch (ArgumentError error) {
        io.error("ark: " + error.message);
        return 2;
    } catch (Error error) {
        io.error("ark: " + error.message);
        return 1;
    }
    help();
    return 2;
}
