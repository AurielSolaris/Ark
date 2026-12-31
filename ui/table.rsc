package table;

use "./ui/components.rsc";
use "./ui/theme.rsc";
use "rune:ui";

public class Pager {
    private int first = 0;
    private int count = 0;
    private int size = 8;

    public void reset() {
        this.first = 0;
    }

    public void configure(int count, int size) {
        this.count = count;
        this.size = size;
        this.first = ui.scrollIndex(this.first, 0, this.count, this.size);
    }

    public void previous() {
        this.first = ui.scrollIndex(this.first, -this.size, this.count, this.size);
    }

    public void next() {
        this.first = ui.scrollIndex(this.first, this.size, this.count, this.size);
    }

    public bool scroll(int amount) {
        int next = ui.scrollIndex(this.first, amount, this.count, this.size);
        bool moved = next != this.first;
        this.first = next;
        return moved;
    }

    public ui.Node body(ui.Node(int) item) {
        return ui.lazyColumn(components.spacing(components.full(), ui.fit(0, 4096), 0, 2),
            this.count, this.first, this.size, item);
    }

    public ui.Node footer(theme.Palette colors, components.Controls controls) {
        if (this.count == 0) {
            return components.detail(colors, "0 results");
        }
        int last = this.first + this.size;
        if (last > this.count) { last = this.count; }
        string range = (string)(this.first + 1) + "-" + (string)last + " of " + (string)this.count;
        Array<ui.Node> parts = [components.label(range, components.fill(), 24, 13, colors.muted, true)];
        if (this.first > 0) {
            parts.push(controls.button(colors, "previous", "Previous", 100, "", this.previous));
        }
        if (last < this.count) {
            parts.push(controls.button(colors, "next", "Next", 78, "", this.next));
        }
        return components.row(parts, 42, 8);
    }
}

public ui.Node record(theme.Palette colors, string name, string description, string state, ui.Color ink, ui.Node action) {
    ui.Node primary = components.label(name, components.full(), 21, 15, colors.ink, false);
    ui.Node secondary = components.label(description, components.full(), 17, 12, colors.muted, true);
    ui.Node identity = ui.clip(ui.column(components.spacing(components.fill(), ui.fixed(39), 0, 1),
        [primary, secondary]), true);
    ui.Node badge = components.label(state, ui.fixed(110), 22, 13, ink, false);
    ui.LayoutOptions options = components.spacing(components.full(), ui.fixed(50), 5, 14);
    options.crossAlign = ui.center();
    return ui.background(ui.row(options, [identity, badge, action]), colors.surface);
}

public ui.Node emptyAction() {
    return ui.box(ui.options(ui.fixed(92), ui.fixed(38)));
}
