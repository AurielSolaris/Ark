package monitoringPage;

use "./ipc/workloads.rsc";
use "./ui/components.rsc";
use "./ui/table.rsc";
use "./ui/telemetry.rsc";
use "./ui/theme.rsc";
use "rune:ui";
use "std:json";

public class Page {
    private workloads.Session session;
    public table.Pager pager = new table.Pager();
    private string id = "";
    private json.Value selected = json.nullValue();
    private string problem = "";
    private Array<json.Value> rows = [];
    private theme.Palette colors;
    private components.Controls controls;

    public Page(workloads.Session session) {
        this.session = session;
    }

    public void refresh() {
        this.problem = "";
        if (this.id == "") { return; }
        try {
            this.selected = this.session.inspect(this.id, false);
        } catch (Error error) {
            this.selected = json.nullValue();
            this.problem = error.message;
        }
    }

    public void back() {
        this.id = "";
        this.problem = "";
        this.selected = json.nullValue();
    }

    private void open(string target) {
        this.id = target;
        this.refresh();
    }

    public ui.Node item(int index) {
        json.Value record = this.rows[index];
        string target = components.field(record, "id");
        json.Value sample = json.get(record, "metrics");
        string status = "Unavailable";
        if (telemetry.available(sample)) { status = telemetry.percent(telemetry.cpu(sample, "cpuPercent")); }
        return table.record(this.colors, components.field(record, "name"),
            components.status(components.field(record, "status")) + "   " + components.field(record, "image"),
            status, this.colors.muted, this.controls.button(this.colors, "sample:" + target, "View", 88, "",
            components.bind(target, this.open)));
    }

    public ui.Node view(theme.Palette colors, components.Controls controls, Array<json.Value> records) {
        this.colors = colors;
        this.controls = controls;
        Array<ui.Node> parts = [components.title(colors, "Monitoring")];
        if (this.id != "") {
            parts.push(components.row([controls.button(colors, "metrics-back", "Back to monitoring", 156, "", this.back)], 42, 0));
            if (this.problem != "") {
                parts.push(components.notice(colors, this.problem, true));
            } else if (!json.isNull(this.selected)) {
                parts.push(components.section(colors, components.field(this.selected, "name")));
                parts.push(telemetry.current(colors, this.selected));
                parts.push(telemetry.history(colors, this.selected));
            }
        } else {
            this.rows = [];
            for each (json.Value record in records) {
                if (json.has(record, "metrics")) { this.rows.push(record); }
            }
            parts.push(components.detail(colors, "CPU snapshots for managed containers. Use Refresh for the latest sample."));
            this.pager.configure(this.rows.length, 8);
            if (this.rows.length == 0) {
                parts.push(components.notice(colors, "Start a managed container to inspect resource usage.", false));
            } else {
                parts.push(this.pager.body(this.item));
                parts.push(this.pager.footer(colors, controls));
            }
        }
        return components.column(parts, 8);
    }
}
