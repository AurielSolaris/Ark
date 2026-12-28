package main;

use "./config/settings.rsc";
use "std:io";
use "std:json";
use "std:process";

private void printHelp() {
    trace("Usage: ark [--help | --version | COMMAND]");
    trace("");
    trace("  config check FILE  Validate a JSON configuration and print effective settings.");
    trace("  serve [--socket PATH]  Run the foreground control server.");
    trace("  ping  [--socket PATH]  Check that the control server is responding.");
    trace("  ui    [--socket PATH]  Open the Ark desktop dashboard.");
}

protected int main() {
    Array<string> args = process.args();
    if (args.length == 0 || (args.length == 1 && (args[0] == "--help" || args[0] == "-h"))) {
        printHelp();
        return 0;
    }
    if (args.length == 1 && args[0] == "--version") {
        trace("ark 0.1.0-dev");
        return 0;
    }
    if (args[0] == "config") {
        if (args.length != 3 || args[1] != "check") {
            io.error("Usage: ark config check FILE");
            return 2;
        }
        try {
            config.Settings settings = config.loadSettings(args[2]);
            trace(json.stringifyIndent(config.settingsJSON(settings), "  "));
            return 0;
        } catch (Error error) {
            io.error("ark config check: " + error.message);
            return 1;
        }
    }
    if (args[0] == "--help" || args[0] == "-h" || args[0] == "--version") {
        io.error("ark: this option takes no arguments");
    } else {
        io.error("ark: unknown command or option " + json.stringify(json.fromString(args[0])));
    }
    io.error("See 'ark --help' for usage.");
    return 2;
}
