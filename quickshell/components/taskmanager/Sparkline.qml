import QtQuick
import qs.config

// History as a line with a filled area, newest on the right. values: numbers; max: top of the scale, 0 = the largest value.
Canvas {
    id: root
    property var values: []
    property real max: 1
    property int slots: 60 // TaskManagerState HISTORY
    property color color: Theme.accent
    readonly property bool dark: Theme.dark

    onValuesChanged: requestPaint()
    onColorChanged: requestPaint()
    onDarkChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const n = values.length;
        if (n < 2) return;
        const top = max > 0 ? max : Math.max(1, ...values);
        const step = width / (slots - 1);
        const x = i => width - (n - 1 - i) * step;
        const y = v => height - 1 - Math.min(1, Math.max(0, v / top)) * (height - 2);
        ctx.beginPath();
        ctx.moveTo(x(0), y(values[0]));
        for (let i = 1; i < n; i++)
            ctx.lineTo(x(i), y(values[i]));
        // light: an ink line over a solid pastel area (a pastel line is too faint there); dark: a pastel line over a faint area
        ctx.strokeStyle = Theme.chipText(root.color);
        ctx.lineWidth = 2;
        ctx.stroke();
        ctx.lineTo(x(n - 1), height);
        ctx.lineTo(x(0), height);
        ctx.closePath();
        ctx.globalAlpha = root.dark ? 0.25 : 1;
        ctx.fillStyle = root.color;
        ctx.fill();
    }
}
