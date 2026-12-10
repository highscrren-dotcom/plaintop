// Pure JS system reading parsers and formatters for GNOME Shell (GJS and Node safe).

const SPARK_GLYPHS = '▁▂▃▄▅▆▇█';

export function cpuCounters(text) {
    const line = String(text || '').split('\n')[0].trim().split(/\s+/);
    if (line[0] !== 'cpu' || line.length < 5) {
        throw new Error('Invalid /proc/stat');
    }
    const values = line.slice(1).map(Number);
    if (values.some(n => !Number.isFinite(n))) {
        throw new Error('Invalid CPU counters');
    }
    // guest and guest_nice are already included in user and nice.
    return {
        total: values.slice(0, 8).reduce((a, b) => a + b, 0),
        idle: values[3] + (values[4] || 0),
    };
}

export function cpuPercent(previous, current) {
    if (!previous || !current || current.total <= previous.total || current.idle < previous.idle) {
        return null;
    }
    return Math.max(0, Math.min(100, 100 * (1 -
        (current.idle - previous.idle) / (current.total - previous.total))));
}

export function memory(text) {
    const fields = {};
    for (const line of String(text || '').split('\n')) {
        const match = /^(MemTotal|MemAvailable|SwapTotal|SwapFree):\s+(\d+)\s+kB/.exec(line);
        if (match) fields[match[1]] = Number(match[2]);
    }
    if (!(fields.MemTotal > 0) || fields.MemAvailable === undefined) {
        throw new Error('Invalid /proc/meminfo');
    }
    return {
        used: Math.max(0, fields.MemTotal - fields.MemAvailable),
        total: fields.MemTotal,
        swapUsed: Math.max(0, (fields.SwapTotal || 0) - (fields.SwapFree || 0)),
        swapTotal: fields.SwapTotal || 0,
    };
}

export function networkCounters(devText, routeText) {
    const interfaces = [];
    for (const line of String(devText || '').split('\n')) {
        const match = /^\s*([^:]+):\s*(.*)$/.exec(line);
        if (!match || match[1].trim() === 'lo') continue;
        const fields = match[2].trim().split(/\s+/).map(Number);
        if (fields.length < 16 || fields.some(n => !Number.isFinite(n))) continue;
        interfaces.push({name: match[1].trim(), rx: fields[0], tx: fields[8]});
    }
    const defaults = String(routeText || '')
        .split('\n')
        .slice(1)
        .map(line => line.trim().split(/\s+/))
        .filter(row => row.length >= 7 && row[1] === '00000000' && (parseInt(row[3], 16) & 1))
        .sort((a, b) => Number(a[6]) - Number(b[6]));
    return defaults.map(row => interfaces.find(item => item.name === row[0])).find(Boolean) ||
        interfaces.sort((a, b) => (b.rx + b.tx) - (a.rx + a.tx))[0] || null;
}

export function networkRates(previous, current, seconds) {
    if (!previous || !current || previous.name !== current.name || seconds <= 0 ||
        current.rx < previous.rx || current.tx < previous.tx) {
        return null;
    }
    return {
        rx: (current.rx - previous.rx) / seconds,
        tx: (current.tx - previous.tx) / seconds,
    };
}

export function rate(bytes) {
    const units = ['B/s', 'KiB/s', 'MiB/s', 'GiB/s'];
    let val = Math.max(0, Number(bytes) || 0);
    let i = 0;
    while (val >= 1024 && i < units.length - 1) {
        val /= 1024;
        i++;
    }
    return `${val.toFixed(i ? 1 : 0)} ${units[i]}`;
}

export function formatBytes(bytes) {
    const b = Math.max(0, Number(bytes) || 0);
    const gib = b / 1073741824;
    if (gib >= 1024) {
        return `${(gib / 1024).toFixed(2)} TiB`;
    }
    return `${gib.toFixed(1)} GiB`;
}

export function parseDiskMounts(raw) {
    const out = [];
    const seen = new Set();
    for (const part of String(raw || '').split(/[\s,;]+/)) {
        const clean = part.trim();
        if (!clean || !clean.startsWith('/')) continue;
        const normalized = clean.length > 1 ? clean.replace(/\/+$/, '') : clean;
        if (!seen.has(normalized)) {
            seen.add(normalized);
            out.push(normalized);
        }
    }
    return out.length > 0 ? out : ['/'];
}

export function parseHwmonTemp(driverName, label, rawMillideg) {
    const raw = Number(String(rawMillideg || '').trim());
    if (!Number.isFinite(raw)) return null;
    const celsius = raw / 1000;
    if (celsius <= -50 || celsius >= 150) return null;

    const drv = String(driverName || '').trim().toLowerCase();
    const lbl = String(label || '').trim();
    const lowLbl = lbl.toLowerCase();

    if (drv === 'nvme') {
        return {kind: 'nvme', label: lbl || 'NVMe', celsius: Math.round(celsius)};
    }
    if (drv === 'coretemp' || drv === 'k10temp' || drv === 'zenpower') {
        const isPrimary = !lowLbl || lowLbl.includes('package') || lowLbl.includes('tctl') || lowLbl.includes('tdie');
        return {
            kind: 'cpu',
            primary: isPrimary,
            label: lbl || drv,
            celsius: Math.round(celsius),
        };
    }
    if (drv === 'amdgpu' || drv === 'nouveau' || drv === 'radeon') {
        const isPrimary = !lowLbl || lowLbl === 'edge' || lowLbl === 'junction';
        return {
            kind: 'gpu',
            primary: isPrimary,
            label: lbl || drv,
            celsius: Math.round(celsius),
        };
    }
    return null;
}

export function sparkline(values, glyphs = SPARK_GLYPHS, fixedMax = 0) {
    if (!Array.isArray(values) || values.length === 0) return '';
    const g = String(glyphs || SPARK_GLYPHS);
    const levels = g.length;
    if (levels === 0) return '';
    let maxVal = Number(fixedMax) || 0;
    if (maxVal <= 0) {
        for (const v of values) {
            const n = Number(v);
            if (Number.isFinite(n) && n > maxVal) maxVal = n;
        }
    }
    if (maxVal <= 0) return g[0].repeat(values.length);
    return values.map(v => {
        const frac = Math.max(0, Math.min(1, (Number(v) || 0) / maxVal));
        const idx = Math.min(levels - 1, Math.round(frac * (levels - 1)));
        return g[idx];
    }).join('');
}

export function formatClock(dateObj, use12h = false) {
    const d = dateObj instanceof Date ? dateObj : new Date();
    const h24 = d.getHours();
    const mins = String(d.getMinutes()).padStart(2, '0');
    const secs = String(d.getSeconds()).padStart(2, '0');
    if (!use12h) {
        return {
            main: `${String(h24).padStart(2, '0')}:${mins}`,
            tail: `:${secs}`,
        };
    }
    const h12 = (h24 % 12) || 12;
    const ampm = h24 >= 12 ? 'PM' : 'AM';
    return {
        main: `${h12}:${mins}`,
        tail: `:${secs} ${ampm}`,
    };
}

export function processSample(pid, stat, status, io) {
    const end = stat.lastIndexOf(')');
    const fields = stat.slice(end + 2).trim().split(/\s+/);
    if (end < 0 || fields.length < 20) throw new Error('Invalid process stat');
    const written = io ? /^write_bytes:\s+(\d+)/m.exec(io) : null;
    return {
        pid,
        name: stat.slice(stat.indexOf('(') + 1, end).replace(/[\r\n\t]/g, ' '),
        start: fields[19],
        ticks: Number(fields[11]) + Number(fields[12]),
        ram: Number(/^VmRSS:\s+(\d+)/m.exec(status)?.[1] || 0),
        written: written ? Number(written[1]) : null,
    };
}

export function topProcesses(previous, current, totalDelta, seconds, limit = 5) {
    const old = new Map((previous || []).map(p => [p.pid, p]));
    const rows = (current || []).map(p => {
        const before = old.get(p.pid);
        const valid = before && before.start === p.start;
        return {
            ...p,
            cpu: valid && totalDelta > 0 && p.ticks >= before.ticks
                ? 100 * (p.ticks - before.ticks) / totalDelta : null,
            write: valid && seconds > 0 && p.written !== null && before.written !== null &&
                p.written >= before.written ? (p.written - before.written) / seconds : null,
        };
    });
    const pick = key => rows.filter(p => p[key] !== null && p[key] > 0)
        .sort((a, b) => b[key] - a[key] || Number(a.pid) - Number(b.pid))
        .slice(0, limit);
    return {cpu: pick('cpu'), ram: pick('ram'), write: pick('write')};
}
