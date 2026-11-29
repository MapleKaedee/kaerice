.pragma library

const HISTORY = 60; // 2 minutes of 2 s samples

// filter: "all", "user" (own) or "system" (everyone else); query: part of the name or command, any case
function visible(procs, filter, query) {
    const q = query.toLowerCase();
    return procs.filter(p => (filter === "all" || p.own === (filter === "user"))
        && (!q || p.name.toLowerCase().includes(q) || p.cmd.toLowerCase().includes(q)));
}

function value(p, key) {
    if (key === "disk")
        return p.read == null && p.write == null ? null : (p.read ?? 0) + (p.write ?? 0);
    const v = p[key];
    return typeof v === "string" ? v.toLowerCase() : v;
}

// a new array; unknown values (null) last either way, ties by pid so rows do not swap at every refresh
function sorted(procs, key, desc) {
    return procs.slice().sort((a, b) => {
        const x = value(a, key), y = value(b, key);
        if (x == null || y == null)
            return (x == null) - (y == null) || a.pid - b.pid;
        const order = x < y ? -1 : x > y ? 1 : 0;
        return (desc ? -order : order) || a.pid - b.pid;
    });
}

// a new array of at most HISTORY values; null (no sample yet) adds nothing
function push(list, v) {
    if (v == null)
        return list;
    const next = list.concat([v]);
    return next.length > HISTORY ? next.slice(next.length - HISTORY) : next;
}

function emptyHistory() {
    return { cpu: [], cores: [], mem: [], disks: {}, nets: {}, gpus: {} };
}

// a new history with one "perf.read" answer added: usage 0..1, disks and links in bytes/s (both ways summed)
function record(h, perf) {
    const sum = (a, b) => a == null ? null : a + b;
    const next = {
        cpu: push(h.cpu, perf.cpu.usage),
        cores: perf.cpu.cores.map((v, i) => push(h.cores[i] ?? [], v)),
        mem: push(h.mem, perf.mem.total ? 1 - perf.mem.available / perf.mem.total : null),
        disks: {}, nets: {}, gpus: {}
    };
    for (const d of perf.disks)
        next.disks[d.name] = push(h.disks[d.name] ?? [], sum(d.read, d.write));
    for (const n of perf.nets)
        next.nets[n.name] = push(h.nets[n.name] ?? [], sum(n.rx, n.tx));
    for (const g of perf.gpus)
        next.gpus[g.key] = push(h.gpus[g.key] ?? [], g.usage);
    return next;
}

function bytes(n) {
    const units = ["B", "KB", "MB", "GB", "TB"];
    let i = 0;
    while (n >= 1024 && i < units.length - 1) {
        n /= 1024;
        i++;
    }
    return (i === 0 || n >= 10 ? Math.round(n) : n.toFixed(1)) + " " + units[i];
}

function rate(n) {
    return n == null ? "—" : bytes(n) + "/s";
}

function percent(v) {
    return v == null ? "—" : (v * 100).toFixed(1) + "%";
}
