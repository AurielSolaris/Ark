package help;

public void printHelp() {
    trace("Usage: ark [--help | --version | COMMAND]");
    trace("");
    trace("  config check FILE  Validate a JSON configuration and print effective settings.");
    trace("  serve [--socket PATH]  Run the foreground control server.");
    trace("  ping  [--socket PATH]  Check that the control server is responding.");
    trace("  ui    [--socket PATH]  Open the Ark desktop dashboard.");
    trace("  ui    --compose FILE  Open the Compose project inspector.");
    trace("  compose inspect FILE  Validate and summarize a Compose project.");
    trace("  compose run [FILE [SERVICE]]  Run one Compose service in the foreground.");
    trace("  runtime smoke [--config FILE] ROOTFS COMMAND [ARG...]  Run a local OCI fixture.");
}

public void printVersion() {
    trace("ark 0.1.0-dev");
}
