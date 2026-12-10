// Pango markup formatter for the GNOME Shell Monitor widget (GJS and Node safe).
import {formatBytes, rate, sparkline} from './readings.js';

export function escapeMarkup(text) {
    return String(text ?? '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;')
        .replace(/'/g, '&apos;');
}

export function span(text, color, extra = '') {
    return `<span foreground="${color}"${extra}>${escapeMarkup(text)}</span>`;
}

export function progressBar(percent, fillChar, emptyChar, width = 18) {
    const fc = Array.from(String(fillChar || '/'))[0] || '/';
    const ec = Array.from(String(emptyChar || ' '))[0] || ' ';
    const clamped = Math.max(0, Math.min(100, Number(percent) || 0));
    const filled = Math.round(clamped * width / 100);
    return fc.repeat(filled) + ec.repeat(width - filled);
}

export function fitParts(parts, columns = 44) {
    let left = Math.max(1, Number(columns) || 44);
    const out = [];
    for (let i = 0; i < parts.length; ++i) {
        const chars = Array.from(String(parts[i].text ?? ''));
        if (chars.length > left) {
            out.push({
                text: chars.slice(0, Math.max(0, left - 1)).join('') + '…',
                role: parts[i].role,
            });
            break;
        }
        out.push({text: chars.join(''), role: parts[i].role});
        left -= chars.length;
        if (left === 0 && parts.slice(i + 1).some(p => String(p.text ?? '').length > 0)) {
            out[i] = {text: chars.slice(0, -1).join('') + '…', role: parts[i].role};
            break;
        }
    }
    return out;
}

export function formatMonitor(data, options = {}) {
    const _ = options.gettext || (s => s);
    const visible = options.visible || (() => true);
    const fontSize = Number(options.fontSize) || 13;
    const styleSpec = options.styleSpec || {};
    const c = options.colors || {
        fg: '#C8CCD4',
        accent: '#E05561',
        dim: '#6B7280',
        value: '#8FB6E0',
    };

    const fg = t => span(t, c.fg);
    const accent = t => span(t, c.accent);
    const dim = t => span(t, c.dim);
    const val = t => span(t, c.value);

    const ruleChar = Array.from(String(styleSpec.ruleChar || '-'))[0] || '-';
    const rule = ruleChar.repeat(32);
    const fillCh = styleSpec.barFillChar || '/';
    const emptyCh = styleSpec.barEmptyChar || ' ';

    const lines = [];
    const sep = () => {
        if (lines.length && lines[lines.length - 1] !== null) lines.push(null);
    };
    const pushProcs = (key, fmt) => {
        if (!visible('processes')) return;
        for (const p of data.top?.[key] || []) {
            lines.push(dim(`  ${p.name.slice(0, 22)} [${p.pid}]  ${fmt(p[key])}`));
        }
    };

    if (visible('system')) {
        lines.push(accent(data.hostname || 'localhost'));
    }

    if (visible('date')) {
        const ptSize = Math.round(fontSize * 2.8 * 1024);
        lines.push(
            span(data.clock || '00:00', c.accent, ` size="${ptSize}" weight="bold"`) +
            val(data.clockSeconds || ':00')
        );
        lines.push(val(data.date || ''));
    }

    if (visible('system')) {
        const sysLine = [data.os, data.kernel].filter(Boolean).join('  ');
        if (sysLine) lines.push(dim(sysLine));
    }

    if (visible('cpu') || visible('load')) {
        sep();
        if (visible('cpu')) {
            const pct = data.cpu == null ? '—' : `${Math.round(data.cpu)}%`;
            const warn = data.cpu !== null && data.cpu >= 85;
            const spark = visible('sparklines') && data.cpuHistory?.length > 1
                ? ' ' + sparkline(data.cpuHistory, undefined, 100)
                : '';
            const temp = visible('temps') && data.temps?.cpu != null
                ? `  ${data.temps.cpu}°C`
                : '';
            lines.push(
                (warn ? accent : fg)('CPU   ') +
                (warn ? accent : val)(pct + temp) +
                (spark ? val(spark) : '')
            );
            pushProcs('cpu', v => `${v.toFixed(1)}%`);
        }
        if (visible('load') && data.load) {
            lines.push(dim(`${_('load')} ${data.load}`));
        }
    }

    if (visible('ram') || visible('swap')) {
        sep();
        if (visible('ram') && data.mem?.total > 0) {
            const usage = 100 * data.mem.used / data.mem.total;
            const warn = usage >= 90;
            lines.push(
                (warn ? accent : fg)(`RAM ${progressBar(usage, fillCh, emptyCh)} `) +
                (warn ? accent : val)(`${Math.round(usage)}%`)
            );
            lines.push(dim(`${formatBytes(data.mem.used * 1024)} / ${formatBytes(data.mem.total * 1024)}`));
            pushProcs('ram', v => `${(v / 1024).toFixed(1)} MiB`);
        }
        if (visible('swap') && data.mem?.swapTotal > 0) {
            const usage = 100 * data.mem.swapUsed / data.mem.swapTotal;
            lines.push(
                fg(`SWP ${progressBar(usage, fillCh, emptyCh)} `) +
                val(`${Math.round(usage)}%`)
            );
            lines.push(dim(`${formatBytes(data.mem.swapUsed * 1024)} / ${formatBytes(data.mem.swapTotal * 1024)}`));
        }
    }

    if (visible('disk') && Array.isArray(data.disks) && data.disks.length > 0) {
        sep();
        const nvmeList = visible('temps') ? (data.temps?.nvme || []) : [];
        data.disks.forEach((d, idx) => {
            if (!(d.size > 0)) return;
            const usage = 100 * (d.size - d.free) / d.size;
            const warn = usage >= 90;
            const temp = nvmeList[idx] != null ? `  ${nvmeList[idx]}°C` : '';
            const label = d.mount === '/' ? 'root' : d.mount;
            lines.push(
                (warn ? accent : fg)(`${label} ${progressBar(usage, fillCh, emptyCh, 14)} `) +
                (warn ? accent : val)(`${Math.round(usage)}%${temp}`)
            );
            lines.push(dim(`F: ${formatBytes(d.free)}  T: ${formatBytes(d.size)}`));
        });
        if (visible('disk-io')) {
            lines.push(dim(_('Disk write by process')));
            pushProcs('write', rate);
            if (!(data.top?.write?.length)) {
                lines.push(dim(`  ${_('No active writes')}`));
            }
        }
    }

    const showBat = visible('bat') && Array.isArray(data.batteries) && data.batteries.length > 0;
    if (visible('up') || (visible('net') && data.network) || showBat) {
        sep();
        if (visible('up') && data.uptime) {
            lines.push(fg(`${_('uptime')} `) + val(data.uptime));
        }
        if (visible('net') && data.network) {
            const spark = visible('sparklines') && data.netHistory?.length > 1
                ? '  ' + sparkline(data.netHistory)
                : '';
            lines.push(
                dim(`${data.network.name}  DL `) + val(data.rx || '—') +
                dim('  UL ') + val(data.tx || '—') +
                (spark ? val(spark) : '')
            );
        }
        if (showBat) {
            for (const b of data.batteries) {
                const warn = b.percent <= 15 && String(b.status).toLowerCase() === 'discharging';
                const tag = b.status ? ` ${b.status}` : '';
                lines.push(
                    (warn ? accent : fg)(`BAT ${b.name} `) +
                    (warn ? accent : val)(`${b.percent}%`) +
                    (tag ? dim(tag) : '')
                );
            }
        }
    }

    while (lines.length && lines[lines.length - 1] === null) lines.pop();
    if (!lines.length) return '';
    return lines.map(line => line === null ? dim(rule) : line).join('\n');
}
