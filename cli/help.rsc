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
    trace("  image ls  List locally cached images.");
    trace("  image inspect REFERENCE  Show locally stored image metadata.");
    trace("  image rm REFERENCE  Remove a local image reference.");
    trace("  image prune  Reclaim unreferenced image blobs.");
    trace("  ps  List containers known to the current runtime session.");
    trace("  container inspect ID  Show OCI runtime state for a container.");
    trace("  container stop ID  Request a graceful stop and wait for exit.");
    trace("  runtime smoke [--config FILE] ROOTFS COMMAND [ARG...]  Run a local OCI fixture.");
}

public void printVersion() {
    trace("ark 0.1.0-dev");
}
