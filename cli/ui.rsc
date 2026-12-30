package main;

use "./cli/control_options.rsc";
use "./ipc/client.rsc";
use "./ui/dashboard.rsc";
use "./ui/glass.rsc";
use "./ui/image_inventory.rsc";
use "./ui/container_inventory.rsc";
use "./ui/compose_window.rsc";
use "rune:ui";
use "rune:ui/desktop";
use "std:io";
use "std:process";
use "std:string";

private class ControlStatus {
    private string endpoint;
    private uint32 uid;
    private string status;
    private string detail;
    private ui.Color accent;

    public ControlStatus(string endpoint, uint32 uid) {
        this.endpoint = endpoint;
        this.uid = uid;
    }

    public void refresh() {
        try {
            client.ping(this.endpoint, this.uid);
            this.status = "Online";
            this.detail = "The supervisor is responding.";
            this.accent = ui.rgba(0, 126, 95, 255);
        } catch (Error error) {
            this.status = "Unavailable";
            this.detail = error.message;
            if (string.hasSuffix(error.message, "connect: no such file or directory") ||
                string.hasSuffix(error.message, "connect: connection refused")) {
                this.detail = "Start the supervisor with this socket, then refresh.";
            }
            this.accent = ui.rgba(173, 85, 17, 255);
        }
    }

    public ui.Node view() {
        return dashboard.statusView(this.status, this.detail, this.accent);
    }
}

private class Dashboard {
    private ControlStatus status;
    private inventory.Images images;
    private containerInventory.Overview containers;
    private bool showImages = false;

    public Dashboard(string endpoint, uint32 uid) {
        this.status = new ControlStatus(endpoint, uid);
        this.images = new inventory.Images();
        this.containers = new containerInventory.Overview(endpoint, uid);
        this.refresh();
    }

    public void refresh() {
        this.status.refresh();
        if (this.showImages) {
            this.images.reload();
        } else {
            this.containers.reload();
        }
    }

    public void openImages() {
        this.showImages = true;
        this.images.reload();
    }

    public void openContainers() {
        this.showImages = false;
        this.containers.openList();
    }

    public bool scroll(int step) {
        if (this.showImages) {
            return this.images.scroll(step);
        }
        return this.containers.scroll(step);
    }

    private ui.Node inventoryNode() {
        if (this.showImages) {
            return this.images.view();
        }
        return this.containers.view();
    }

    public bool activate(ui.Bounds area, int x, int y) {
        if (this.showImages || x < area.x || x >= area.x + area.width ||
            y < area.y || y >= area.y + area.height) {
            return false;
        }
        return ui.activate(ui.controlAt(this.inventoryNode(), area.width, area.height, x - area.x, y - area.y));
    }

    public Array<uint8> render(dashboard.Regions regions, int width, Array<uint8> backing) {
        Array<uint8> frame = backing.slice(0, backing.length);
        glass.paint(this.status.view(), regions.status, width, frame);
        glass.paint(this.inventoryNode(), regions.inventory, width, frame);
        return frame;
    }
}

private void openDashboard(string endpoint, uint32 uid) {
    int width = 960;
    int height = 640;
    Dashboard content = new Dashboard(endpoint, uid);
    ui.Node root = dashboard.view(endpoint, content.refresh, content.openContainers, content.openImages);
    dashboard.Regions regions = dashboard.regions(root, width, height);
    Array<uint8> backing = glass.surface(width, height, regions.refresh, regions.panel);
    ui.Bounds viewport = ui.Bounds{x: 0, y: 0, width: width, height: height, parent: -1};
    glass.paint(root, viewport, width, backing);
    Array<uint8> frame = content.render(regions, width, backing);
    try {
        while (true) {
            ui.InputEvent event = ui.inputEvent(desktop.frame("Ark", width, height, frame));
            if (event.kind == "close") {
                break;
            }
            if (event.kind == "click") {
                if (!ui.activate(ui.controlAt(root, width, height, event.x, event.y)) &&
                    !content.activate(regions.inventory, event.x, event.y)) {
                    continue;
                }
            } else if (event.kind == "enter") {
                content.refresh();
            } else if (event.kind == "scroll") {
                ui.Bounds area = regions.inventory;
                if (event.x < area.x || event.x >= area.x + area.width ||
                    event.y < area.y || event.y >= area.y + area.height || !content.scroll(event.step)) {
                    continue;
                }
            } else {
                continue;
            }
            frame = content.render(regions, width, backing);
        }
    } finally {
        desktop.close();
    }
}

protected int main() {
    Array<string> args = process.args();
    string usage = "Usage: ark ui [--socket PATH | --compose FILE]";
    if (args.length == 2 && (args[1] == "--help" || args[1] == "-h")) {
        trace(usage);
        return 0;
    }
    if (args.length == 3 && args[1] == "--compose" && args[2] != "") {
        try {
            composeWindow.open(args[2]);
            return 0;
        } catch (Error error) {
            io.error("ark ui: " + error.message);
            return 1;
        }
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
