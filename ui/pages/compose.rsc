package composePage;

use "./ipc/workloads.rsc";
use "./modules/compose/client.rsc";
use "./ui/components.rsc";
use "./ui/table.rsc";
use "./ui/theme.rsc";
use "rune:ui";
use "std:json";
use "std:string";

public class Page {
    public ui.TextState filename = new ui.TextState("");
    public table.Pager pager = new table.Pager();
    private workloads.Session session;
    private Array<json.Value> active = [];
    private Array<string> projects = [];
    private Array<json.Value> matching = [];
    private compose.Project loaded;
    private string selected = "";
    private string openedFile = "";
    private string mode = "";
    private string note = "";
    private bool pendingRefresh = false;
    private string problem = "";
    private theme.Palette colors;
    private components.Controls controls;

    public Page(workloads.Session session) {
        this.session = session;
    }

    public void back() {
        this.mode = "";
        this.note = "";
        this.problem = "";
        this.pager.reset();
    }

    public void openFile(string filename) {
        this.filename.value = filename;
        this.inspectFile();
    }

    public void inspectFile() {
        this.problem = "";
        this.note = "";
        this.openedFile = string.trimSpace(this.filename.value);
        if (this.openedFile == "") {
            this.problem = "Enter the path to a Compose YAML file.";
            return;
        }
        this.mode = "yaml";
        this.pager.reset();
        this.refresh();
    }

    public void refresh() {
        if (this.mode != "yaml") { return; }
        try {
            this.loaded = compose.load(this.openedFile);
            this.problem = "";
        } catch (Error error) {
            this.loaded = compose.Project{name: "", services: []};
            this.problem = error.message;
        }
    }

    private void project(string name) {
        this.mode = "project";
        this.selected = name;
        this.note = "";
        this.problem = "";
        this.pager.reset();
    }

    private void act(string operation) {
        int accepted = 0;
        Array<string> failures = [];
        for each (json.Value record in this.matching) {
            if (!json.has(record, "name")) { continue; }
            string state = components.field(record, "status");
            bool eligible = state == "running" || state == "paused";
            if (operation == "start") {
                eligible = state == "created" || state == "failed" || state == "stopped";
            }
            if (eligible) {
                string id = components.field(record, "id");
                try {
                    string changed = this.session.action(operation, id, false, false);
                    if (changed != "") { accepted++; }
                } catch (Error error) {
                    failures.push(error.message);
                }
            }
        }
        this.pendingRefresh = true;
        this.note = (string)accepted + " requests accepted.";
        this.problem = "";
        if (failures.length > 0) {
            this.problem = (string)failures.length + " failed. " + failures[0];
        }
    }

    public void start() { this.act("start"); }
    public void stop() { this.act("stop"); }

    public ui.Node projectRow(int index) {
        string name = this.projects[index];
        int count = 0;
        int running = 0;
        for each (json.Value record in this.active) {
            if (components.field(record, "project") == name) {
                count++;
                if (components.field(record, "status") == "running") { running++; }
            }
        }
        ui.Node action = this.controls.button(this.colors, "project:" + name, "View", 88, "",
            components.bind(name, this.project));
        return table.record(this.colors, name, (string)count + " containers", (string)running + " running",
            this.colors.muted, action);
    }

    public ui.Node workloadRow(int index) {
        json.Value record = this.matching[index];
        string service = components.field(record, "service");
        string status = components.field(record, "status");
        string name = components.field(record, "name");
        if (name == "") { name = "Foreground"; }
        return table.record(this.colors, service + "   " + name, components.field(record, "image"),
            components.status(status), components.statusColor(this.colors, status), table.emptyAction());
    }

    public ui.Node serviceRow(int index) {
        compose.Service service = this.loaded.services[index];
        string source = service.image;
        if (source == "") { source = "No image specified"; }
        string tag = "Image";
        if (service.build) { tag = "Build"; }
        return table.record(this.colors, service.name, source, tag, this.colors.muted, table.emptyAction());
    }

    private void projectsView(Array<ui.Node> parts) {
        parts.push(components.row([components.label("YAML file", ui.fixed(76), 23, 14, this.colors.muted, false),
            this.controls.field(this.colors, "compose-file", this.filename, components.fill()),
            this.controls.button(this.colors, "compose-load", "Inspect YAML", 124, "", this.inspectFile)], 42, 8));
        parts.push(components.rule(this.colors));
        this.projects = [];
        for each (json.Value record in this.active) {
            string name = components.field(record, "project");
            if (name != "" && !this.projects.contains(name)) { this.projects.push(name); }
        }
        if (this.projects.length == 0) {
            parts.push(components.notice(this.colors, "No Compose workloads are listed. Enter a YAML path to inspect a project.", false));
            return;
        }
        this.pager.configure(this.projects.length, 7);
        parts.push(this.pager.body(this.projectRow));
        parts.push(this.pager.footer(this.colors, this.controls));
    }

    private void projectView(Array<ui.Node> parts) {
        this.matching = [];
        bool canStart = false;
        bool canStop = false;
        for each (json.Value record in this.active) {
            if (components.field(record, "project") != this.selected) { continue; }
            this.matching.push(record);
            if (json.has(record, "name")) {
                string state = components.field(record, "status");
                if (state == "running" || state == "paused") { canStop = true; }
                if (state == "created" || state == "failed" || state == "stopped") { canStart = true; }
            }
        }
        Array<ui.Node> actions = [this.controls.button(this.colors, "compose-back", "Back to projects", 144, "", this.back)];
        if (canStart) { actions.push(this.controls.button(this.colors, "project-start", "Start managed", 144, "", this.start)); }
        if (canStop) { actions.push(this.controls.button(this.colors, "project-stop", "Stop managed", 144, "", this.stop)); }
        parts.push(components.section(this.colors, this.selected));
        parts.push(components.row(actions, 42, 8));
        if (this.matching.length == 0) {
            parts.push(components.notice(this.colors, "No workloads remain for this project.", false));
        } else {
            this.pager.configure(this.matching.length, 6);
            parts.push(this.pager.body(this.workloadRow));
            parts.push(this.pager.footer(this.colors, this.controls));
        }
    }

    public ui.Node view(theme.Palette colors, components.Controls controls, Array<json.Value> records) {
        this.colors = colors;
        this.controls = controls;
        this.active = records;
        Array<ui.Node> parts = [components.title(colors, "Compose")];
        if (this.mode == "yaml") {
            parts.push(components.row([controls.button(colors, "yaml-back", "Back to projects", 144, "", this.back),
                controls.button(colors, "yaml-reload", "Reload YAML", 120, "", this.refresh)], 42, 8));
            parts.push(components.detail(colors, this.openedFile));
            if (this.problem == "") {
                parts.push(components.section(colors, this.loaded.name));
                this.pager.configure(this.loaded.services.length, 7);
                parts.push(this.pager.body(this.serviceRow));
                parts.push(this.pager.footer(colors, controls));
            }
        } else if (this.mode == "project") {
            this.projectView(parts);
        } else {
            this.projectsView(parts);
        }
        if (this.problem != "") { parts.push(components.notice(colors, this.problem, true)); }
        if (this.note != "") { parts.push(components.notice(colors, this.note, false)); }
        return components.column(parts, 8);
    }

    public bool submittedField() {
        if (this.mode == "" && this.filename.focused) {
            this.inspectFile();
            return true;
        }
        return false;
    }

    public bool takeChanges() {
        bool pending = this.pendingRefresh;
        this.pendingRefresh = false;
        return pending;
    }
}
