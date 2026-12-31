package imagePage;

use "./modules/compose/client.rsc";
use "./ui/components.rsc";
use "./ui/table.rsc";
use "./ui/theme.rsc";
use "rune:ui";
use "std:json";

public class Page {
    public table.Pager pager = new table.Pager();
    private Array<compose.ImageEntry> entries = [];
    private string reference = "";
    private json.Value image = json.nullValue();
    private string errorMessage = "";
    private string message = "";
    private string confirmation = "";
    private theme.Palette colors;
    private components.Controls controls;

    public void refresh() {
        this.errorMessage = "";
        try {
            this.entries = compose.images();
            if (this.reference != "") {
                this.image = json.parse(compose.imageInspectJSON(this.reference));
            }
        } catch (Error error) {
            this.errorMessage = error.message;
            this.image = json.nullValue();
        }
    }

    public void back() {
        this.reference = "";
        this.confirmation = "";
        this.refresh();
    }

    private void inspect(string target) {
        this.reference = target;
        this.message = "";
        this.refresh();
    }

    public void askRemove() { this.confirmation = "remove"; }
    public void askPrune() { this.confirmation = "prune"; }
    public void cancel() { this.confirmation = ""; }

    public void apply() {
        string operation = this.confirmation;
        this.confirmation = "";
        try {
            if (operation == "remove") {
                json.Value removed = json.parse(compose.imageRemoveJSON(this.reference));
                this.message = "Removed " + components.field(removed, "reference") + ".";
                this.reference = "";
            } else if (operation == "prune") {
                json.Value result = json.parse(compose.imagePruneJSON());
                this.message = components.bytes(components.number(result, "bytes")) + " reclaimed from " +
                    (string)components.number(result, "blobs") + " blobs.";
            }
            this.refresh();
        } catch (Error error) {
            this.errorMessage = error.message;
        }
    }

    public ui.Node entryRow(int index) {
        compose.ImageEntry entry = this.entries[index];
        string target = entry.reference;
        ui.Node action = this.controls.button(this.colors, "image:" + target, "Inspect", 88, "",
            components.bind(target, this.inspect));
        return table.record(this.colors, target, entry.digest, entry.platform, this.colors.muted, action);
    }

    private ui.Node confirm() {
        string caption = "Remove reference";
        string copy = "Remove this cached reference? Other references may still share its layers.";
        if (this.confirmation == "prune") {
            caption = "Prune cache";
            copy = "Delete unreferenced blobs from the local image store?";
        }
        return components.panel(this.colors, [components.section(this.colors, caption),
            components.detail(this.colors, copy),
            components.row([this.controls.button(this.colors, "image-cancel", "Cancel", 96, "", this.cancel),
                this.controls.button(this.colors, "image-confirm", caption, 150, "danger", this.apply)], 42, 8)]);
    }

    public ui.Node view(theme.Palette colors, components.Controls controls) {
        this.colors = colors;
        this.controls = controls;
        if (this.confirmation != "") {
            return components.column([components.title(colors, "Images"), this.confirm()], 10);
        }
        Array<ui.Node> parts = [components.title(colors, "Images")];
        if (this.errorMessage != "") {
            parts.push(components.notice(colors, this.errorMessage, true));
        }
        if (this.reference != "") {
            Array<ui.Node> buttons = [controls.button(colors, "image-back", "Back to images", 126, "", this.back)];
            if (!json.isNull(this.image)) {
                buttons.push(controls.button(colors, "image-remove", "Remove reference", 146, "danger", this.askRemove));
            }
            parts.push(components.row(buttons, 42, 8));
            if (!json.isNull(this.image)) {
                int64 size = 0;
                Array<json.Value> layers = json.items(json.get(this.image, "layers"));
                for each (json.Value layer in layers) {
                    size += components.number(layer, "compressedBytes");
                }
                parts.push(components.panel(colors, [components.section(colors, this.reference),
                    components.detail(colors, components.field(this.image, "platform")),
                    components.text(components.field(this.image, "digest"), 23, 13, colors.ink),
                    components.detail(colors, "Config " + components.field(this.image, "configDigest")),
                    components.detail(colors, (string)layers.length + " layers | " + components.bytes(size) +
                        " compressed (layers may be shared)")]));
            }
            return components.column(parts, 8);
        }
        parts.push(components.row([components.label((string)this.entries.length + " cached references",
            components.fill(), 24, 14, colors.muted, false),
            controls.button(colors, "image-prune", "Prune cache", 110, "", this.askPrune)], 42, 8));
        parts.push(components.rule(colors));
        if (this.entries.length == 0 && this.errorMessage == "") {
            parts.push(components.notice(colors, "Run an image or Compose service to populate the cache.", false));
        } else if (this.entries.length > 0) {
            this.pager.configure(this.entries.length, 7);
            parts.push(this.pager.body(this.entryRow));
            parts.push(this.pager.footer(colors, controls));
        }
        if (this.message != "") {
            parts.push(components.notice(colors, this.message, false));
        }
        return components.column(parts, 8);
    }
}
