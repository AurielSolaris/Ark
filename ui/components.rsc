package components;

use "./ui/theme.rsc";
use "rune:ui";
use "std:json";
use "std:string";

public ui.Dimension fill() {
    return ui.grow(0, 4096);
}

public ui.Dimension full() {
    return ui.percent(10000, 0, 4096);
}

public ui.LayoutOptions spacing(ui.Dimension width, ui.Dimension height, int padding, int gap) {
    ui.LayoutOptions options = ui.options(width, height);
    options.padding = padding;
    options.gap = gap;
    return options;
}

public ui.Node column(Array<ui.Node> children, int gap) {
    return ui.column(spacing(full(), ui.fit(0, 4096), 0, gap), children);
}

public ui.Node row(Array<ui.Node> children, int height, int gap) {
    ui.LayoutOptions options = spacing(full(), ui.fixed(height), 0, gap);
    options.crossAlign = ui.center();
    return ui.row(options, children);
}

public ui.Node box(ui.Dimension width, int height, ui.Color color) {
    return ui.background(ui.box(ui.options(width, ui.fixed(height))), color);
}

public ui.Node label(string value, ui.Dimension width, int height, int size, ui.Color color, bool mono) {
    ui.Node node = ui.text(ui.options(width, ui.fixed(height)), value);
    return ui.clip(ui.fontFamily(ui.fontSize(ui.foreground(node, color), size), mono), true);
}

public ui.Node text(string value, int height, int size, ui.Color color) {
    return label(value, full(), height, size, color, false);
}

public ui.Node title(theme.Palette colors, string value) {
    return text(value, 37, 29, colors.ink);
}

public ui.Node section(theme.Palette colors, string value) {
    return text(value, 25, 17, colors.ink);
}

public ui.Node detail(theme.Palette colors, string value) {
    return text(value, 21, 14, colors.muted);
}

public ui.Node rule(theme.Palette colors) {
    return box(full(), 1, colors.line);
}

public ui.Node notice(theme.Palette colors, string value, bool failure) {
    ui.Color color = colors.muted;
    if (failure) {
        color = colors.danger;
    }
    string message = string.replaceAll(value, "\n", " ");
    return ui.background(ui.column(spacing(full(), ui.fixed(43), 10, 0),
        [text(message, 22, 14, color)]), colors.surface);
}

public ui.Node panel(theme.Palette colors, Array<ui.Node> content) {
    return ui.background(ui.column(spacing(full(), ui.fit(0, 4096), 16, 7), content), colors.surface);
}

public string field(json.Value object, string key) {
    if (json.kind(object) != "object" || !json.has(object, key)) {
        return "";
    }
    json.Value item = json.get(object, key);
    if (json.kind(item) == "string") {
        return json.asString(item);
    }
    return "";
}

public int64 number(json.Value object, string key) {
    if (json.kind(object) == "object" && json.has(object, key)) {
        json.Value item = json.get(object, key);
        if (json.kind(item) == "number") {
            return json.asInt64(item);
        }
    }
    return -1;
}

public string amount(int64 value, int64 divisor, string units) {
    if (value < 0) {
        return "Unavailable";
    }
    if (divisor > 1 && value > 0 && value < divisor) {
        return "<1" + units;
    }
    return (string)(value / divisor) + units;
}

public string bytes(int64 value) {
    if (value >= 1048576) {
        return amount(value, 1048576, " MiB");
    }
    if (value >= 1024) {
        return amount(value, 1024, " KiB");
    }
    return amount(value, 1, " B");
}

public string status(string value) {
    if (value == "running") { return "Running"; }
    if (value == "stopped") { return "Stopped"; }
    if (value == "created") { return "Created"; }
    if (value == "paused") { return "Paused"; }
    if (value == "failed") { return "Failed"; }
    return value;
}

public ui.Color statusColor(theme.Palette colors, string value) {
    if (value == "running") { return colors.positive; }
    if (value == "failed") { return colors.danger; }
    return colors.muted;
}

public class Controls {
    private Array<string> keys = [];
    private Array<void()> actions = [];
    private Array<ui.TextState> fields = [];
    private string focused = "";
    private ui.TextState input = ui.TextState.null;

    public void begin() {
        this.keys = [];
        this.actions = [];
        this.fields = [];
    }

    public void reset() {
        this.focused = "";
        this.input = ui.focusText(this.input, ui.TextState.null);
    }

    public ui.Node button(theme.Palette colors, string key, string caption, int width, string role, void() action) {
        this.keys.push(key);
        this.actions.push(action);
        this.fields.push(ui.TextState.null);
        ui.Color fillColor = colors.surface;
        ui.Color ink = colors.ink;
        if (role == "navigation") { fillColor = colors.rail; }
        if (role == "active" || this.focused == key) {
            fillColor = colors.selected;
            ink = colors.accent;
        }
        if (role == "danger") {
            ink = colors.danger;
        }
        ui.LayoutOptions options = spacing(ui.fixed(width), ui.fixed(36), 8, 0);
        ui.Node button = ui.button(options, caption, action);
        button = ui.rounded(ui.background(ui.foreground(ui.fontSize(button, 14), ink), fillColor), 5);
        if (this.focused == key) {
            return ui.rounded(ui.background(ui.overlay(spacing(ui.fixed(width + 4), ui.fixed(40), 2, 0),
                [button]), colors.accent), 7);
        }
        return ui.overlay(spacing(ui.fixed(width + 4), ui.fixed(40), 2, 0), [button]);
    }

    public ui.Node field(theme.Palette colors, string key, ui.TextState state, ui.Dimension width) {
        this.keys.push(key);
        this.actions.push(() => {});
        this.fields.push(state);
        ui.Color fillColor = colors.surface;
        if (this.focused == key || state.focused) {
            fillColor = colors.selected;
        }
        ui.Node inputNode = ui.textField(spacing(width, ui.fixed(38), 9, 0), state);
        return ui.fontSize(ui.foreground(ui.background(inputNode, fillColor), colors.ink), 14);
    }

    public bool pointer(ui.Node target) {
        bool hadFocus = this.focused != "";
        this.reset();
        this.input = ui.focusText(this.input, ui.textState(target));
        if (!this.input.isNull) {
            int index = this.fields.indexOf(this.input);
            if (index >= 0) {
                this.focused = this.keys[index];
            }
        } else {
            return ui.activate(target) || hadFocus;
        }
        return true;
    }

    public void tab() {
        if (this.keys.length > 0) {
            int next = (this.keys.indexOf(this.focused) + 1) % this.keys.length;
            this.focused = this.keys[next];
            this.input = ui.focusText(this.input, this.fields[next]);
        }
    }

    public bool enter() {
        int index = this.keys.indexOf(this.focused);
        if (index >= 0 && this.fields[index].isNull) {
            void() action = this.actions[index];
            action();
            return true;
        }
        return false;
    }

    public void typeText(string value) {
        ui.insertText(this.input, value);
    }

    public void backspace() {
        ui.deleteText(this.input);
    }
}

private class BoundAction {
    private string value;
    private void(string) handler;

    public BoundAction(string value, void(string) handler) {
        this.value = value;
        this.handler = handler;
    }

    public void invoke() { this.handler(this.value); }
}

public void() bind(string value, void(string) handler) {
    BoundAction action = new BoundAction(value, handler);
    return action.invoke;
}
