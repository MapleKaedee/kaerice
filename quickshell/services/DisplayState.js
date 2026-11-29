.pragma library

// Settings > Display: monitors as `wlr-randr --json` reports them, their layout, and the saved entries.

const scales = [1, 1.25, 1.5, 2, 2.5, 3];

// The enabled monitors, top-left first: index 0 is the anchor the others are placed against.
function parse(text) {
    let outputs;
    try { outputs = JSON.parse(text); } catch (e) { return []; }
    if (!Array.isArray(outputs)) return [];
    const out = [];
    for (const o of outputs) {
        const mode = o.enabled ? (o.modes || []).find(m => m.current) : null;
        if (!mode || !o.position) continue;
        out.push({
            name: o.name, make: o.make || "", model: o.model || "", serial: o.serial || "",
            modes: o.modes.map(m => ({ width: m.width, height: m.height, refresh: m.refresh, preferred: m.preferred })),
            width: mode.width, height: mode.height, refresh: mode.refresh,
            x: o.position.x, y: o.position.y, scale: o.scale, vrr: o.adaptive_sync === true
        });
    }
    return out.sort((a, b) => a.x - b.x || a.y - b.y);
}

function resolutions(modes) {
    const out = [];
    for (const m of modes)
        if (!out.some(r => r.width === m.width && r.height === m.height)) out.push({ width: m.width, height: m.height });
    return out.sort((a, b) => a.width * a.height - b.width * b.height);
}

function refreshes(modes, width, height) {
    const out = [];
    for (const m of modes)
        if (m.width === width && m.height === height && !out.includes(m.refresh)) out.push(m.refresh);
    return out.sort((a, b) => b - a);
}

function refreshLabel(r, list) {
    const whole = Math.round(r);
    return list.some(o => o !== r && Math.round(o) === whole) ? r.toFixed(2) + " Hz" : whole + " Hz";
}

function size(m) { return { w: Math.round(m.width / m.scale), h: Math.round(m.height / m.scale) }; }

function relationOf(monitors, name) {
    const m = monitors.find(x => x.name === name), s = size(m);
    for (const r of monitors) {
        if (r === m) continue;
        const rs = size(r);
        if (m.x === r.x + rs.w) return { side: "right", ref: r.name };
        if (m.x + s.w === r.x) return { side: "left", ref: r.name };
        if (m.y === r.y + rs.h) return { side: "below", ref: r.name };
        if (m.y + s.h === r.y) return { side: "above", ref: r.name };
    }
    return { side: "right", ref: monitors[0].name };
}

// Each monitor after the anchor goes against its ref (the anchor if the ref is not placed yet), top or left
// edges aligned; then all shift so the smallest x and y are 0: XWayland misplaces clicks on negative coordinates.
function layout(monitors, relations) {
    const out = monitors.map(m => Object.assign({}, m));
    if (!out.length) return out;
    const placed = { [out[0].name]: out[0] };
    for (const m of out.slice(1)) {
        const rel = relations[m.name] || relationOf(monitors, m.name);
        const r = placed[rel.ref] || out[0];
        const s = size(m), rs = size(r);
        m.x = rel.side === "right" ? r.x + rs.w : rel.side === "left" ? r.x - s.w : r.x;
        m.y = rel.side === "below" ? r.y + rs.h : rel.side === "above" ? r.y - s.h : r.y;
        placed[m.name] = m;
    }
    const minX = Math.min(...out.map(m => m.x)), minY = Math.min(...out.map(m => m.y));
    for (const m of out) { m.x -= minX; m.y -= minY; }
    return out;
}

// wlr-randr fails the whole call on an output that is gone, so only connected ones; it knows a mode by its
// refresh in mHz, written with 3 decimals ("@144Hz" is an unknown mode). A virtual output's mode has refresh 0.
function applyArgs(monitors, vrrCapable, connected) {
    const args = ["wlr-randr"];
    for (const m of monitors) {
        if (!connected.includes(m.name)) continue;
        args.push("--output", m.name, "--mode", `${m.width}x${m.height}` + (m.refresh ? `@${m.refresh.toFixed(3)}Hz` : ""),
            "--pos", `${m.x},${m.y}`, "--scale", String(m.scale));
        if (vrrCapable[m.name]) args.push("--adaptive-sync", m.vrr ? "enabled" : "disabled");
    }
    return args;
}

function entry(m) {
    return { name: m.name, make: m.make, model: m.model, serial: m.serial, width: m.width, height: m.height,
             refresh: m.refresh, x: m.x, y: m.y, scale: m.scale, vrr: m.vrr };
}

// The saved entry of a monitor follows it to another port: the panel is eDP-1 in hybrid GPU mode, eDP-2 on the dGPU.
function merge(saved, current) {
    const id = e => [e.make, e.model, e.serial].join("\n");
    const ids = current.map(id);
    return saved.filter(e => !ids.includes(id(e))).concat(current);
}

// make/model/serial come from the EDID and become config lines: no control characters
function text(s) { return typeof s === "string" && s.length <= 64 && !/[\x00-\x1f\x7f]/.test(s); }
function int(n, min, max) { return Number.isInteger(n) && n >= min && n <= max; }
function valid(v) {
    return Array.isArray(v) && v.length <= 16 && v.every(e => e !== null && typeof e === "object"
        && typeof e.name === "string" && /^[\w.-]{1,32}$/.test(e.name) && text(e.make) && text(e.model) && text(e.serial)
        && int(e.width, 1, 16384) && int(e.height, 1, 16384)
        && typeof e.refresh === "number" && e.refresh >= 0 && e.refresh <= 1000
        && int(e.x, 0, 99999) && int(e.y, 0, 99999)
        && typeof e.scale === "number" && e.scale >= 0.25 && e.scale <= 4 && typeof e.vrr === "boolean");
}
