package desktopApp;

use "./ipc/client.rsc";
use "./ipc/workloads.rsc";
use "./ui/components.rsc";
use "./ui/pages/compose.rsc";
use "./ui/pages/containers.rsc";
use "./ui/pages/details.rsc";
use "./ui/pages/images.rsc";
use "./ui/pages/monitoring.rsc";
use "./ui/pages/overview.rsc";
use "./ui/pages/settings.rsc";
use "./ui/theme.rsc";
use "rune:ui";
use "rune:ui/desktop";
use "std:json";
use "std:process";
use "std:string";

private class Workspace {
    public components.Controls controls = new components.Controls();
    private string endpoint;
    private uint32 uid;
    private bool connected = false;
    private string connection = "";
    private string route = "Overview";
    private bool dark;
    private string selectedID = "";
    private json.Value selected = json.nullValue();
    private string feedback = "";
    private bool failed = false;
    private string listingError = "";
    private bool confirmRemove = false;
    private Array<json.Value> records = [];
    private workloads.Session session;
    private containerPage.Page inventory;
    private imagePage.Page images = new imagePage.Page();
    private monitoringPage.Page monitoring;
    private composePage.Page projects;

    public Workspace(string endpoint, uint32 uid) {
        this.endpoint = endpoint;
        this.uid = uid;
        this.dark = process.env("ARK_UI_THEME") == "dark";
        this.session = new workloads.Session(endpoint, uid);
        this.inventory = new containerPage.Page(this.openContainer, this.stopForeground);
        this.monitoring = new monitoringPage.Page(this.session);
        this.projects = new composePage.Page(this.session);
    }

    public void openFile(string filename) {
        this.route = "Compose";
        this.projects.openFile(filename);
    }

    private void loadRecords() {
        this.listingError = "";
        this.connected = false;
        if (this.endpoint == "") {
            this.connection = "Set XDG_RUNTIME_DIR or ARK_SOCKET to connect to Ark.";
        } else {
            try {
                client.ping(this.endpoint, this.uid);
                this.connection = this.endpoint;
                this.connected = true;
            } catch (Error error) {
                this.connection = error.message;
                if (client.offline(error)) {
                    this.connection = "Run ark supervisor start, then refresh.";
                }
            }
        }
        try {
            workloads.Session source = this.session;
            if (!this.connected) { source = new workloads.Session("", this.uid); }
            this.records = source.all();
        } catch (Error error) {
            this.listingError = error.message;
            this.records = [];
        }
    }

    private void loadSelected() {
        try {
            this.selected = this.session.inspect(this.selectedID, false);
        } catch (Error error) {
            this.selected = json.nullValue();
            this.feedback = error.message;
            this.failed = true;
        }
    }

    public void refresh() {
        this.feedback = "";
        this.failed = false;
        this.loadRecords();
        if (this.route == "Images") { this.images.refresh(); }
        if (this.route == "Monitoring") { this.monitoring.refresh(); }
        if (this.route == "Compose") { this.projects.refresh(); }
        if (this.route == "Details") { this.loadSelected(); }
    }

    private void navigate(string page) {
        this.route = page;
        this.confirmRemove = false;
        this.controls.reset();
        this.feedback = "";
        this.failed = false;
        if (page == "Images") { this.images.refresh(); }
        if (page == "Monitoring") { this.monitoring.refresh(); }
        if (page == "Details") { this.loadSelected(); }
    }

    private void openContainer(string id) {
        this.selectedID = id;
        this.navigate("Details");
    }

    public void back() { this.navigate("Containers"); }
    public void light() { this.dark = false; }
    public void darkMode() { this.dark = true; }
    public void askRemove() { this.confirmRemove = true; this.controls.reset(); }
    public void cancelRemove() { this.confirmRemove = false; this.controls.reset(); }

    private void runContainerAction(string operation, string id, bool foreground, string success) {
        this.failed = false;
        try {
            string result = this.session.action(operation, id, foreground, false);
            if (operation == "rm") {
                this.back();
            } else if (this.route == "Details") {
                this.loadSelected();
            } else {
                this.loadRecords();
            }
            if (!this.failed && result != "") { this.feedback = success; }
        } catch (Error error) {
            this.failed = true;
            this.feedback = error.message;
        }
    }

    public void start() { this.runContainerAction("start", this.selectedID, false, "Container started."); }
    public void stop() { this.runContainerAction("stop", this.selectedID, false, "Stop requested. Refresh to check its state."); }
    public void restart() { this.runContainerAction("restart", this.selectedID, false, "Container restarted."); }
    public void remove() {
        this.cancelRemove();
        this.runContainerAction("rm", this.selectedID, false, "Container removed.");
    }

    private void stopForeground(string id) {
        this.runContainerAction("stop", id, true, "Stop requested. Refresh to check its state.");
    }

    public void afterInput() {
        if (this.projects.takeChanges()) { this.loadRecords(); }
    }

    public void enter() {
        if (this.controls.enter()) { return; }
        if (this.route == "Compose" && this.projects.submittedField()) { return; }
        this.refresh();
    }

    public bool scroll(int step) {
        if (this.route == "Containers") { return this.inventory.pager.scroll(step); }
        if (this.route == "Images") { return this.images.pager.scroll(step); }
        if (this.route == "Compose") { return this.projects.pager.scroll(step); }
        if (this.route == "Monitoring") { return this.monitoring.pager.scroll(step); }
        return false;
    }

    private ui.Node detail(theme.Palette colors) {
        if (this.confirmRemove) {
            return components.column([components.title(colors, "Remove container"),
                components.panel(colors, [components.section(colors, components.field(this.selected, "name")),
                    components.detail(colors, "Remove the container record and its retained root filesystem?"),
                    components.row([this.controls.button(colors, "cancel", "Cancel", 108, "", this.cancelRemove),
                        this.controls.button(colors, "confirm", "Remove container", 154, "danger", this.remove)], 42, 8)])], 10);
        }
        Array<ui.Node> actions = [this.controls.button(colors, "back", "Back to containers", 155, "", this.back)];
        string status = components.field(this.selected, "status");
        if (status == "running" || status == "paused") {
            actions.push(this.controls.button(colors, "stop", "Stop", 90, "", this.stop));
            actions.push(this.controls.button(colors, "restart", "Restart", 98, "", this.restart));
        } else if (status == "created" || status == "failed" || status == "stopped") {
            actions.push(this.controls.button(colors, "start", "Start", 90, "", this.start));
            actions.push(this.controls.button(colors, "remove", "Remove", 100, "danger", this.askRemove));
        }
        return detailsPage.view(colors, this.selected, components.row(actions, 42, 8));
    }

    private ui.Node page(theme.Palette colors) {
        if (this.route == "Containers") { return this.inventory.view(colors, this.controls, this.records); }
        if (this.route == "Details") { return this.detail(colors); }
        if (this.route == "Images") { return this.images.view(colors, this.controls); }
        if (this.route == "Compose") { return this.projects.view(colors, this.controls, this.records); }
        if (this.route == "Monitoring") { return this.monitoring.view(colors, this.controls, this.records); }
        if (this.route == "Settings") {
            return settingsPage.view(colors, this.controls, this.endpoint, this.connected,
                this.dark, this.records, this.light, this.darkMode);
        }
        return overviewPage.view(colors, this.records, this.connected, this.connection);
    }

    private ui.Node navigation(theme.Palette colors) {
        Array<ui.Node> items = [
            components.label("ARK", ui.fixed(152), 39, 25, colors.ink, true),
            components.label("Container workspace", ui.fixed(152), 22, 13, colors.muted, false),
            components.box(ui.fixed(152), 1, colors.line)
        ];
        for each (string name in ["Overview", "Containers", "Images", "Compose", "Monitoring", "Settings"]) {
            string jump = name;
            string role = "navigation";
            if (this.route == jump || this.route == "Details" && jump == "Containers") { role = "active"; }
            items.push(this.controls.button(colors, "nav:" + jump, jump, 150, role, components.bind(jump, this.navigate)));
        }
        return ui.background(ui.column(components.spacing(ui.fixed(190), components.full(), 17, 7), items), colors.rail);
    }

    public ui.Color background() {
        return theme.palette(this.dark).canvas;
    }

    public ui.Node view() {
        this.controls.begin();
        theme.Palette colors = theme.palette(this.dark);
        ui.Node navigationNode = this.navigation(colors);
        string status = "Supervisor offline";
        ui.Color ink = colors.danger;
        if (this.connected) { status = "Supervisor connected"; ink = colors.positive; }
        ui.LayoutOptions header = components.spacing(components.full(), ui.fixed(49), 0, 10);
        header.crossAlign = ui.center();
        string message = this.feedback;
        bool warning = this.failed;
        if (message == "" && this.listingError != "" && this.route != "Images" && this.route != "Settings") {
            message = this.listingError;
            warning = true;
        }
        ui.Color messageInk = colors.muted;
        if (warning) { messageInk = colors.danger; }
        Array<ui.Node> content = [ui.row(header, [
            components.label(status, ui.fixed(174), 24, 14, ink, false),
            components.label(string.replaceAll(message, "\n", " "), components.fill(), 24, 14, messageInk, false),
            this.controls.button(colors, "refresh", "Refresh", 106, "", this.refresh)]),
            components.rule(colors)];
        content.push(this.page(colors));
        ui.Node main = ui.clip(ui.column(components.spacing(components.fill(), components.full(), 20, 8), content), true);
        ui.Node divider = ui.background(ui.box(ui.options(ui.fixed(1), components.full())), colors.line);
        return ui.row(ui.options(components.full(), components.full()), [navigationNode, divider, main]);
    }
}

public void open(string endpoint, uint32 uid, string filename) {
    Workspace app = new Workspace(endpoint, uid);
    string title = "Ark";
    app.refresh();
    if (filename != "") {
        app.openFile(filename);
        title = "Ark Compose";
    }
    int width = 1120;
    int height = 744;
    try {
        while (true) {
            ui.Node root = app.view();
            ui.PixelFrame frame = ui.renderRGBA(root, width, height, app.background());
            if (frame.error != "") { throw new Error(frame.error); }
            ui.InputEvent event = ui.inputEvent(desktop.frame(title, width, height, frame.rgba));
            if (event.kind == "close") { break; }
            if (event.kind == "click") {
                bool handled = app.controls.pointer(ui.controlAt(root, width, height, event.x, event.y));
                if (!handled) { continue; }
            } else if (event.kind == "tab") {
                app.controls.tab();
            } else if (event.kind == "enter") {
                app.enter();
            } else if (event.kind == "text") {
                app.controls.typeText(event.value);
            } else if (event.kind == "backspace") {
                app.controls.backspace();
            } else if (event.kind == "scroll") {
                if (ui.scrollAxisAt(root, width, height, event.x, event.y) != "column" ||
                    !app.scroll(event.step)) { continue; }
            } else {
                continue;
            }
            app.afterInput();
        }
    } finally {
        desktop.close();
    }
}
