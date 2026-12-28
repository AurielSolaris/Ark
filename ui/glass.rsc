package glass;

use "rune:ui";
use "std:math";

private float64 clamp(float64 value, float64 low, float64 high) {
    return math.min(high, math.max(low, value));
}

private float64 bandCenter(float64 x) {
    return 0.95 - 0.81 * x + 0.15 * math.sin(5.4 * x);
}

private float64 bandGlow(float64 x) {
    float64 offset = x - 0.87;
    return math.exp(-4.8 * offset * offset);
}

private ui.Color backdrop(float64 distance, float64 glow) {
    float64 blue = math.exp(-18.0 * distance * distance) * glow;
    float64 ridge = distance + 0.08;
    float64 cyan = math.exp(-260.0 * ridge * ridge) * glow;
    float64 tail = distance - 0.20;
    float64 halo = math.exp(-32.0 * tail * tail) * glow;
    return ui.rgba((uint8)(16.0 + 12.0 * blue + 25.0 * cyan + 12.0 * halo),
        (uint8)(81.0 + 31.0 * blue + 33.0 * cyan + 17.0 * halo),
        (uint8)(206.0 + 20.0 * blue + 15.0 * cyan + 13.0 * halo), 255);
}

private ui.Color lensColor(float64 x, float64 y, ui.Bounds bounds, float64 scaleX, float64 scaleY) {
    float64 radius = (float64)bounds.height / 2.0;
    float64 centerY = (float64)bounds.y + radius;
    float64 capX = clamp(x, (float64)bounds.x + radius,
        (float64)(bounds.x + bounds.width) - radius);
    float64 dx = x - capX;
    float64 dy = y - centerY;
    float64 depth = radius - math.sqrt(dx * dx + dy * dy);
    float64 coverage = clamp(depth + 1.0, 0.0, 1.0);
    float64 edge = clamp(1.0 - depth / 10.0, 0.0, 1.0);
    float64 bend = (0.14 + edge * 0.62) * coverage;
    float64 sampleX = (x - dx * bend) * scaleX;
    float64 sampleY = (y - dy * bend) * scaleY;
    ui.Color source = backdrop(sampleY - bandCenter(sampleX), bandGlow(sampleX));
    float64 reflection = (1.0 - dy / radius) * 0.5;
    float64 light = clamp(coverage * (0.68 + 0.11 * reflection + edge * edge * 0.21), 0.0, 1.0);
    return ui.rgba((uint8)((float64)source.r * (1.0 - light) + 239.0 * light),
        (uint8)((float64)source.g * (1.0 - light) + 249.0 * light),
        (uint8)((float64)source.b * (1.0 - light) + 255.0 * light), 255);
}

private ui.Color frost(ui.Color color, float64 x, float64 y, ui.Bounds bounds) {
    float64 radius = 23.0;
    float64 left = (float64)bounds.x + radius;
    float64 right = (float64)(bounds.x + bounds.width) - radius;
    float64 top = (float64)bounds.y + radius;
    float64 bottom = (float64)(bounds.y + bounds.height) - radius;
    float64 light = 0.86;
    if (x < left || x > right || y < top || y > bottom) {
        float64 dx = x - clamp(x, left, right);
        float64 dy = y - clamp(y, top, bottom);
        float64 depth = radius - math.sqrt(dx * dx + dy * dy);
        light = 0.86 * clamp(depth + 0.5, 0.0, 1.0);
        light += 0.12 * clamp(depth + 0.5, 0.0, 1.0) * clamp(1.5 - depth, 0.0, 1.0);
    }
    return ui.rgba((uint8)((float64)color.r * (1.0 - light) + 244.0 * light),
        (uint8)((float64)color.g * (1.0 - light) + 249.0 * light),
        (uint8)((float64)color.b * (1.0 - light) + 255.0 * light), 255);
}

public Array<uint8> surface(int width, int height, ui.Bounds lens, ui.Bounds panel) {
    float64 scaleX = 1.0 / (float64)width;
    float64 scaleY = 1.0 / (float64)height;
    Array<float64> center = [];
    Array<float64> glow = [];
    for (int x = 0; x < width; x++) {
        float64 column = ((float64)x + 0.5) * scaleX;
        center.push(bandCenter(column));
        glow.push(bandGlow(column));
    }
    Array<uint8> pixels = [];
    for (int y = 0; y < height; y++) {
        float64 py = (float64)y + 0.5;
        bool panelRow = y >= panel.y && y < panel.y + panel.height;
        for (int x = 0; x < width; x++) {
            ui.Color color;
            if (x >= lens.x - 1 && x <= lens.x + lens.width &&
                y >= lens.y - 1 && y <= lens.y + lens.height) {
                color = lensColor((float64)x + 0.5, py, lens, scaleX, scaleY);
            } else {
                color = backdrop(py * scaleY - center[x], glow[x]);
                if (panelRow && x >= panel.x && x < panel.x + panel.width) {
                    color = frost(color, (float64)x + 0.5, py, panel);
                }
            }
            pixels.push(color.r);
            pixels.push(color.g);
            pixels.push(color.b);
            pixels.push(255);
        }
    }
    return pixels;
}

public void paint(ui.Node root, ui.Bounds area, int stride, Array<uint8> backing) {
    int width = area.width;
    int height = area.height;
    ui.PixelFrame dark = ui.renderRGBA(root, width, height, ui.rgba(0, 0, 0, 255));
    if (dark.error != "") {
        throw new Error(dark.error);
    }
    ui.PixelFrame light = ui.renderRGBA(root, width, height, ui.rgba(255, 255, 255, 255));
    if (light.error != "") {
        throw new Error(light.error);
    }

    // The native UI renderer requires an opaque clear color. Two mattes give
    // the surviving fraction of the background, including antialiased edges.
    for (int y = 0; y < height; y++) {
        int from = y * width * 4;
        int to = ((area.y + y) * stride + area.x) * 4;
        for (int x = 0; x < width; x++) {
            int pixel = from + x * 4;
            int target = to + x * 4;
            int clear = (int)light.rgba[pixel] - (int)dark.rgba[pixel];
            if (clear == 255) {
                continue;
            }
            for (int channel = 0; channel < 3; channel++) {
                int value = (int)dark.rgba[pixel + channel] +
                    ((int)backing[target + channel] * clear + 127) / 255;
                backing[target + channel] = (uint8)math.min(value, 255);
            }
        }
    }
}
