package help;

public void printHelp() {
    trace("Usage: ark [--help | --version | COMMAND]");
    trace("");
    trace("  config check FILE  Validate a JSON configuration and print effective settings.");
    trace("  serve [--socket PATH]  Run the supervisor in the foreground.");
    trace("  ping  [--socket PATH]  Check that the supervisor is responding.");
    trace("  supervisor start [--socket PATH]  Start the supervisor in the background.");
    trace("  supervisor shutdown [--socket PATH]  Stop serving while workloads keep running.");
    trace("  ui    [--socket PATH]  Open the Ark desktop dashboard.");
    trace("  ui    --compose FILE  Open the Compose project inspector.");
    trace("  compose inspect FILE  Validate and summarize a Compose project.");
    trace("  compose run [-d] [FILE [SERVICE]]  Run one Compose service.");
    trace("  compose (ps | start | stop) [FILE [SERVICE]]  Manage a Compose project's containers.");
    trace("  image ls  List locally cached images.");
    trace("  image inspect REFERENCE  Show locally stored image metadata.");
    trace("  image rm REFERENCE  Remove a local image reference.");
    trace("  image prune  Reclaim unreferenced image blobs.");
    trace("  run [-d] [--name NAME] IMAGE [COMMAND...]  Run an OCI image.");
    trace("  create [--name NAME] IMAGE [COMMAND...]  Prepare a managed container without starting.");
    trace("  ps [--managed | --project NAME]  List containers as JSON.");
    trace("  inspect ID_OR_NAME  Show metadata, runtime state, and resources.");
    trace("  start | stop | restart | kill | rm ID_OR_NAME  Manage a container.");
    trace("  runtime smoke [--config FILE] ROOTFS COMMAND [ARG...]  Run a local OCI fixture.");
}

public void printVersion() {
    trace("ark 0.1.0-dev");
}
