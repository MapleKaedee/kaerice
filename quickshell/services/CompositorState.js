.pragma library

// env: { desktop: XDG_CURRENT_DESKTOP, mango: MANGO_INSTANCE_SIGNATURE }.
// The desktop name comes first: the systemd environment keeps the signature of a session that already ended.
function detect(env) {
    if (env.desktop) return env.desktop.toLowerCase().split(":").includes("mango") ? "mango" : "";
    return env.mango ? "mango" : "";
}

// Settings > Display: a saved monitor is matched by make/model/serial (null = by port instead): when another one has
// the same (one rule would stack both), a value has a comma (Mango's separator), or there is nothing to match.
function monitorMatch(e, entries) {
    const id = x => [x.make, x.model, x.serial].join("\n");
    const parts = [["make", e.make], ["model", e.model], ["serial", e.serial]].filter(p => p[1] !== "");
    const byPort = !parts.length || parts.some(p => p[1].includes(",")) || entries.some(o => o !== e && id(o) === id(e));
    return byPort ? null : parts;
}

function mangoMonitorRules(entries) {
    const lines = ["# Written by kaerice Settings > Display; edits are overwritten."];
    for (const e of entries) {
        const parts = monitorMatch(e, entries);
        const match = parts ? parts.map(p => p[0] + ":" + p[1]).join(",") : `name:^${e.name}$`;
        // Mango wants width, height and refresh together; a virtual output's refresh is 0: leave its mode alone
        const mode = e.refresh ? `width:${e.width},height:${e.height},refresh:${e.refresh.toFixed(3)},` : "";
        lines.push(`monitor_rule=${match},${mode}x:${e.x},y:${e.y},scale:${e.scale},vrr:${e.vrr ? 1 : 0}`);
    }
    return lines.join("\n") + "\n";
}
