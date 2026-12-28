package main;

use "./cli/control_options.rsc";
use "./ipc/client.rsc";
use "./ui/dashboard.rsc";
use "rune:ui";
use "rune:ui/desktop";
use "std:io";
use "std:process";

private class ControlStatus {
    private string endpoint;
    private uint32 uid;
    private string status;
    private string detail;
    private ui.Color accent;

    public ControlStatus(string endpoint, uint32 uid) {
        this.endpoint = endpoint;
        this.uid = uid;
        this.refresh();
    }

    public void refresh() {
        try {
            client.ping(this.endpoint, this.uid);
            this.status = "Online";
            this.detail = "The control server is responding.";
            this.accent = ui.rgba(88, 225, 179, 255);
        } catch (Error error) {
            this.status = "Unavailable";
            this.detail = error.message;
            this.accent = ui.rgba(255, 180, 110, 255);
        }
    }

    public ui.Node view() {
        return dashboard.view(this.endpoint, this.status, this.detail, this.accent, this.refresh);
    }
}

private ui.PixelFrame render(ui.Node root, int width, int height) {
    ui.PixelFrame frame = ui.renderRGBA(root, width, height, ui.rgba(13, 19, 25, 255));
    if (frame.error != "") {
        throw new Error(frame.error);
    }
    return frame;
}

private void openDashboard(string endpoint, uint32 uid) {
    int width = 820;
    int height = 312;
    ControlStatus status = new ControlStatus(endpoint, uid);
    ui.Node root = status.view();
    ui.PixelFrame frame = render(root, width, height);
    try {
        while (true) {
            ui.InputEvent event = ui.inputEvent(desktop.frame("Ark", width, height, frame.rgba));
            if (event.kind == "close") {
                break;
            }
            if (event.kind == "click") {
                if (!ui.activate(ui.controlAt(root, width, height, event.x, event.y))) {
                    continue;
                }
            } else if (event.kind == "enter") {
                status.refresh();
            } else {
                continue;
            }
            root = status.view();
            frame = render(root, width, height);
        }
    } finally {
        desktop.close();
    }
}

protected int main() {
    Array<string> args = process.args();
    string usage = "Usage: ark ui [--socket PATH]";
    if (args.length == 2 && (args[1] == "--help" || args[1] == "-h")) {
        trace(usage);
        return 0;
    }

    string endpoint = "";
    try {
        endpoint = controlOptions.socketPath(args);
    } catch (ArgumentError error) {
        io.error("ark ui: " + error.message);
        io.error(usage);
        return 2;
    }

    try {
        openDashboard(endpoint, controlOptions.peerUid());
        return 0;
    } catch (Error error) {
        io.error("ark ui: " + error.message);
        return 1;
    }
}
