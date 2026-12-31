package containerPage;

use "./ui/components.rsc";
use "./ui/table.rsc";
use "./ui/theme.rsc";
use "rune:ui";
use "std:json";
use "std:string";

public class Page {
    public ui.TextState query = new ui.TextState("");
    public table.Pager pager = new table.Pager();
    private string filter = "all";
    private string previousQuery = "";
    private Array<json.Value> matches = [];
    private theme.Palette colors;
    private components.Controls controls;
    private void(string) inspect;
    private void(string) stop;

    public Page(void(string) inspect, void(string) stop) {
        this.inspect = inspect;
        this.stop = stop;
    }

    public void all() { this.filter = "all"; this.pager.reset(); }
    public void running() { this.filter = "running"; this.pager.reset(); }
    public void stopped() { this.filter = "stopped"; this.pager.reset(); }

    private string role(string value) {
        if (this.filter == value) { return "active"; }
        return "";
    }

    public ui.Node item(int index) {
        json.Value entry = this.matches[index];
        string name = components.field(entry, "name");
        string id = components.field(entry, "id");
        string state = components.field(entry, "status");
        string project = components.field(entry, "project");
        string subtitle = components.field(entry, "image") + "   " + id;
        ui.Node action = table.emptyAction();
        if (name != "") {
            action = this.controls.button(this.colors, "inspect:" + id, "Inspect", 88, "",
                components.bind(id, this.inspect));
        } else {
            name = id;
            if (project != "") {
                name = project + "/" + components.field(entry, "service");
            }
            subtitle = "Foreground   " + subtitle;
            if (state == "running") {
                action = this.controls.button(this.colors, "stop:" + id, "Stop", 88, "",
                    components.bind(id, this.stop));
            }
        }
        return table.record(this.colors, name, subtitle, components.status(state),
            components.statusColor(this.colors, state), action);
    }

    public ui.Node view(theme.Palette colors, components.Controls controls, Array<json.Value> entries) {
        this.colors = colors;
        this.controls = controls;
        this.matches = [];
        if (this.previousQuery != this.query.value) {
            this.previousQuery = this.query.value;
            this.pager.reset();
        }
        string term = string.toLower(string.trimSpace(this.query.value));
        for each (json.Value entry in entries) {
            if (this.filter != "all" && this.filter != components.field(entry, "status")) {
                continue;
            }
            string searchable = components.field(entry, "name") + " " + components.field(entry, "id") + " " +
                components.field(entry, "image") + " " + components.field(entry, "project") + "/" +
                components.field(entry, "service");
            if (term == "" || string.contains(string.toLower(searchable), term)) {
                this.matches.push(entry);
            }
        }
        this.pager.configure(this.matches.length, 8);
        ui.Node filters = components.row([components.label("Search", ui.fixed(59), 24, 14, colors.muted, false),
            controls.field(colors, "container-search", this.query, components.fill()),
            controls.button(colors, "all", "All", 60, this.role("all"), this.all),
            controls.button(colors, "running", "Running", 88, this.role("running"), this.running),
            controls.button(colors, "stopped", "Stopped", 88, this.role("stopped"), this.stopped)], 42, 8);
        Array<ui.Node> parts = [components.title(colors, "Containers"), filters, components.rule(colors)];
        if (this.matches.length == 0) {
            string message = "No containers match the search and state filter.";
            if (entries.length == 0) {
                message = "No containers to display. Run an image or a Compose service to get started.";
            }
            parts.push(components.notice(colors, message, false));
        } else {
            parts.push(this.pager.body(this.item));
            parts.push(this.pager.footer(colors, controls));
        }
        return components.column(parts, 8);
    }
}
