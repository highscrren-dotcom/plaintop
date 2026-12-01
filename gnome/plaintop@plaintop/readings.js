// Parsing is kept separate from Shell so it can be checked with GJS.
export function cpuCounters(text) {
    const line = text.split('\n')[0].trim().split(/\s+/);
    if (line[0] !== 'cpu' || line.length < 5)
        throw new Error('Invalid /proc/stat');
    const values = line.slice(1).map(Number);
    if (values.some(n => !Number.isFinite(n)))
        throw new Error('Invalid CPU counters');
    // guest and guest_nice are already included in user and nice.
    return {total: values.slice(0, 8).reduce((a, b) => a + b, 0),
        idle: values[3] + (values[4] || 0)};
}

export function cpuPercent(previous, current) {
    if (!previous || current.total <= previous.total || current.idle < previous.idle)
        return null;
    return Math.max(0, Math.min(100, 100 * (1 -
        (current.idle - previous.idle) / (current.total - previous.total))));
}

export function memory(text) {
    const fields = {};
    for (const line of text.split('\n')) {
        const match = /^(MemTotal|MemAvailable|SwapTotal|SwapFree):\s+(\d+)\s+kB/.exec(line);
        if (match) fields[match[1]] = Number(match[2]);
    }
    if (!(fields.MemTotal > 0) || fields.MemAvailable === undefined)
        throw new Error('Invalid /proc/meminfo');
    return {used: Math.max(0, fields.MemTotal - fields.MemAvailable), total: fields.MemTotal,
        swapUsed: Math.max(0, (fields.SwapTotal || 0) - (fields.SwapFree || 0)),
        swapTotal: fields.SwapTotal || 0};
}

export function networkCounters(text, route) {
    const interfaces = [];
    for (const line of text.split('\n')) {
        const match = /^\s*([^:]+):\s*(.*)$/.exec(line);
        if (!match || match[1] === 'lo') continue;
        const fields = match[2].trim().split(/\s+/).map(Number);
        if (fields.length < 16 || fields.some(n => !Number.isFinite(n))) continue;
        interfaces.push({name: match[1].trim(), rx: fields[0], tx: fields[8]});
    }
    const defaults = route.split('\n').slice(1).map(line => line.trim().split(/\s+/))
        .filter(row => row[1] === '00000000' && (parseInt(row[3], 16) & 1))
        .sort((a, b) => Number(a[6]) - Number(b[6]));
    return defaults.map(row => interfaces.find(item => item.name === row[0])).find(Boolean) ||
        interfaces.sort((a, b) => b.rx + b.tx - a.rx - a.tx)[0] || null;
}

export function networkRates(previous, current, seconds) {
    if (!previous || !current || previous.name !== current.name || seconds <= 0 ||
        current.rx < previous.rx || current.tx < previous.tx) return null;
    return {rx: (current.rx - previous.rx) / seconds, tx: (current.tx - previous.tx) / seconds};
}

export function rate(bytes) {
    const units = ['B/s', 'KiB/s', 'MiB/s', 'GiB/s'];
    let i = 0;
    while (bytes >= 1024 && i < units.length - 1) { bytes /= 1024; i++; }
    return `${bytes.toFixed(i ? 1 : 0)} ${units[i]}`;
}

export function processSample(pid, stat, status, io) {
    const end = stat.lastIndexOf(')');
    const fields = stat.slice(end + 2).trim().split(/\s+/);
    if (end < 0 || fields.length < 20) throw new Error('Invalid process stat');
    const written = /^write_bytes:\s+(\d+)/m.exec(io);
    return {pid, name: stat.slice(stat.indexOf('(') + 1, end).replace(/[\r\n\t]/g, ' '),
        start: fields[19], ticks: Number(fields[11]) + Number(fields[12]),
        ram: Number(/^VmRSS:\s+(\d+)/m.exec(status)?.[1] || 0),
        written: written ? Number(written[1]) : null};
}

export function topProcesses(previous, current, totalDelta, seconds) {
    const old = new Map((previous || []).map(p => [p.pid, p]));
    const rows = current.map(p => {
        const before = old.get(p.pid);
        const valid = before && before.start === p.start;
        return {...p,
            cpu: valid && totalDelta > 0 && p.ticks >= before.ticks ?
                100 * (p.ticks - before.ticks) / totalDelta : null,
            write: valid && seconds > 0 && p.written !== null && before.written !== null &&
                p.written >= before.written ? (p.written - before.written) / seconds : null};
    });
    const top = key => rows.filter(p => p[key] !== null && p[key] > 0)
        .sort((a, b) => b[key] - a[key] || Number(a.pid) - Number(b.pid)).slice(0, 5);
    return {cpu: top('cpu'), ram: top('ram'), write: top('write')};
}
