package inventoryView;

use "rune:ui";

public int visibleRows() {
    return 5;
}

public ui.Node row(string name, string detail, string status) {
    return rowWithAction(name, detail, status, ui.box(ui.options(ui.fixed(0), ui.fixed(0))));
}

public ui.Node rowWithAction(string name, string detail, string status, ui.Node action) {
    template {
        <Row css="
            Row { width: 100%; height: 44px; padding: 5px; gap: 12px; align-items: center;
                  background: #f8fcffbf; border-radius: 7px; overflow: hidden; }
            .identity { flex-grow: 1; height: 34px; gap: 2px; overflow: hidden; }
            .name { width: 100%; height: 16px; color: #14294a; font-size: 13px; }
            .detail { width: 100%; height: 14px; color: #334f77; font-family: monospace; font-size: 10px; }
            .status { width: 300px; height: 16px; color: #294566; font-family: monospace; font-size: 12px; }
        ">
            <Column class="identity">
                <Text class="name">{{ name }}</Text>
                <Text class="detail">{{ detail }}</Text>
            </Column>
            <Text class="status">{{ status }}</Text>
            {{ action }}
        </Row>
    }
}

public ui.Node list(string title, string detail, int count, int first, ui.Node(int) renderRow) {
    template {
        <Column css="
            Column { width: 100%; height: 100%; gap: 6px; overflow: hidden; font-family: sans-serif; }
            .title { width: 100%; height: 27px; color: #14294a; font-size: 21px; }
            .detail { width: 100%; height: 22px; color: #294566; font-size: 13px; }
            .rows { width: 100%; height: 240px; gap: 5px; }
        ">
            <Text class="title">{{ title }}</Text>
            <Text class="detail">{{ detail }}</Text>
            <LazyColumn class="rows" count={{ count }} first={{ first }}
                visible={{ visibleRows() }} item={{ renderRow }} />
        </Column>
    }
}
