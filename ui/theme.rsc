package theme;

use "rune:ui";

public struct Palette {
    ui.Color canvas;
    ui.Color surface;
    ui.Color rail;
    ui.Color line;
    ui.Color ink;
    ui.Color muted;
    ui.Color accent;
    ui.Color selected;
    ui.Color positive;
    ui.Color danger;
}

public Palette palette(bool dark) {
    if (dark) {
        return Palette{canvas: ui.rgba(18, 23, 31, 255), surface: ui.rgba(26, 33, 43, 255),
            rail: ui.rgba(21, 27, 36, 255), line: ui.rgba(53, 64, 80, 255),
            ink: ui.rgba(236, 241, 248, 255), muted: ui.rgba(167, 181, 201, 255),
            accent: ui.rgba(130, 175, 255, 255), selected: ui.rgba(39, 57, 83, 255),
            positive: ui.rgba(114, 211, 168, 255), danger: ui.rgba(255, 147, 157, 255)};
    }
    return Palette{canvas: ui.rgba(246, 248, 251, 255), surface: ui.rgba(255, 255, 255, 255),
        rail: ui.rgba(236, 240, 246, 255), line: ui.rgba(213, 221, 232, 255),
        ink: ui.rgba(23, 34, 53, 255), muted: ui.rgba(74, 90, 111, 255),
        accent: ui.rgba(25, 74, 158, 255), selected: ui.rgba(222, 233, 250, 255),
        positive: ui.rgba(22, 105, 75, 255), danger: ui.rgba(156, 42, 58, 255)};
}
