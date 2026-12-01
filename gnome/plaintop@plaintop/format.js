import {rate} from './readings.js';
import GLib from 'gi://GLib';

const escape = text => GLib.markup_escape_text(String(text), -1);
const span = (text, color, extra = '') => `<span foreground="${color}"${extra}>${escape(text)}</span>`;
const red = text => span(text, '#e05263');
const blue = text => span(text, '#83afd2');
const dim = text => span(text, '#7b8594');
const pale = text => span(text, '#c7ccd4');
const bar = percent => '/'.repeat(Math.round(Math.max(0, Math.min(100, percent || 0)) / 5));
const percent = value => value == null ? '—' : `${Math.round(value)}%`;
const gib = kib => (kib / 1048576).toFixed(1);

export function formatMonitor(data, visible, fontSize) {
    const lines = [];
    const processes = (key, format) => {
        for (const process of data.top?.[key] || [])
            lines.push(dim(`  ${process.name.slice(0, 24)} [${process.pid}]  ${format(process[key])}`));
    };
    const separator = () => { if (lines.length && lines.at(-1) !== null) lines.push(null); };
    if (visible('system')) lines.push(red(data.hostname));
    if (visible('date')) {
        lines.push(span(data.clock, '#e05263', ` size="${Math.round(fontSize * 2.8 * 1024)}" weight="bold"`) + blue(data.clockSeconds));
        lines.push(blue(data.date));
    }
    if (visible('system')) lines.push(dim(`${data.os}  ${data.kernel}`));
    if (visible('cpu') || visible('load')) {
        separator();
        if (visible('cpu')) lines.push(pale('CPU   ') + blue(percent(data.cpu)));
        if (visible('cpu')) processes('cpu', value => `${value.toFixed(1)}%`);
        if (visible('load')) lines.push(dim(`load ${data.load}`));
    }
    if (visible('ram') || visible('swap')) {
        separator();
        if (visible('ram')) {
            const usage = data.mem.total ? 100 * data.mem.used / data.mem.total : 0;
            lines.push(pale(`RAM ${bar(usage)}  `) + blue(percent(usage)));
            lines.push(dim(`${gib(data.mem.used)} GiB / ${gib(data.mem.total)} GiB`));
        }
        if (visible('ram')) processes('ram', value => `${(value / 1024).toFixed(1)} MiB`);
        if (visible('swap')) {
            const usage = data.mem.swapTotal ? 100 * data.mem.swapUsed / data.mem.swapTotal : 0;
            lines.push(pale(`SWP ${bar(usage)}  `) + blue(percent(usage)));
            lines.push(dim(`${gib(data.mem.swapUsed)} GiB / ${gib(data.mem.swapTotal)} GiB`));
        }
    }
    if (visible('disk') && data.size) {
        separator();
        const usage = 100 * (data.size - data.free) / data.size;
        lines.push((usage >= 90 ? red : pale)(`root ${bar(usage)}  `) + (usage >= 90 ? red : blue)(percent(usage)));
        lines.push(dim(`F: ${gib(data.free / 1024)} GiB  T: ${gib(data.size / 1024)} GiB`));
        lines.push(dim('Escritura por proceso · todos los discos'));
        processes('write', rate);
        if (!data.top?.write.length) lines.push(dim('  Sin actividad o datos accesibles'));
    }
    if (visible('up') || (visible('net') && data.network) || (visible('bat') && data.batteries.length)) {
        separator();
        if (visible('up')) lines.push(pale(`uptime ${data.uptime}`));
        if (visible('net') && data.network) lines.push(dim(`${data.network.name}  DL ${data.rx}  UL ${data.tx}`));
        if (visible('bat')) for (const battery of data.batteries) lines.push(pale(`BAT ${battery}`));
    }
    return lines.map(line => line === null ? dim('--------------------------------') : line).join('\n');
}
