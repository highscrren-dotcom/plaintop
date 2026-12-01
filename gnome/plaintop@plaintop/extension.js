import {collectProcesses, topProcesses} from './processes.js';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import St from 'gi://St';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import {formatMonitor} from './format.js';
import {cpuCounters, cpuPercent, memory, networkCounters, networkRates, rate} from './readings.js';

function read(path, cancellable) {
    return new Promise((resolve, reject) => {
        Gio.File.new_for_path(path).load_contents_async(cancellable, (file, result) => {
            try {
                const [, bytes] = file.load_contents_finish(result);
                resolve(new TextDecoder().decode(bytes));
            } catch (error) { reject(error); }
        });
    });
}

function filesystem(cancellable) {
    return new Promise((resolve, reject) => {
        const file = Gio.File.new_for_path('/');
        file.query_filesystem_info_async('filesystem::size,filesystem::free',
            GLib.PRIORITY_DEFAULT, cancellable, (source, result) => {
                try { resolve(source.query_filesystem_info_finish(result)); }
                catch (error) { reject(error); }
            });
    });
}

function localText(path) {
    try { return new TextDecoder().decode(GLib.file_get_contents(path)[1]).trim(); }
    catch (_) { return null; }
}

function battery() {
    try {
        const dir = Gio.File.new_for_path('/sys/class/power_supply');
        const entries = dir.enumerate_children('standard::name', Gio.FileQueryInfoFlags.NONE, null);
        const result = [];
        let entry;
        while ((entry = entries.next_file(null))) {
            const base = `/sys/class/power_supply/${entry.get_name()}`;
            if (localText(`${base}/type`) !== 'Battery') continue;
            const capacity = localText(`${base}/capacity`);
            if (capacity !== null && /^\d+$/.test(capacity))
                result.push(`${entry.get_name()} ${capacity}% ${localText(`${base}/status`) || ''}`.trim());
        }
        entries.close(null);
        return result;
    } catch (_) { return []; }
}

export default class Plaintop extends Extension {
    enable() {
        this._settings = this.getSettings();
        this._cancel = new Gio.Cancellable();
        this._label = new St.Label({style_class: 'plaintop-monitor', reactive: false});
        Main.layoutManager._backgroundGroup.add_child(this._label);
        this._monitorsChanged = Main.layoutManager.connect('monitors-changed', () => this._position());
        this._position();
        this._system = {hostname: GLib.get_host_name(), os: GLib.get_os_info('PRETTY_NAME') || 'Linux', kernel: localText('/proc/sys/kernel/osrelease') || ''};
        this._settingsChanged = this._settings.connect('changed', (_settings, key) => {
            this._applySettings();
            if (key === 'refresh-seconds') this._startTimer();
            this._update();
        });
        this._applySettings();
        this._update();
        this._startTimer();
    }

    _applySettings() {
        this._label.set_style(`font-size: ${this._settings.get_int('font-size')}px;`);
        this._label.opacity = Math.round(this._settings.get_int('opacity') * 255 / 100);
        this._position();
    }

    _startTimer() {
        if (this._timer) GLib.source_remove(this._timer);
        this._timer = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT,
            this._settings.get_int('refresh-seconds'), () => {
                this._update();
                return GLib.SOURCE_CONTINUE;
            });
    }

    _position() {
        const monitor = Main.layoutManager.primaryMonitor;
        if (monitor && this._label)
            this._label.set_position(monitor.x + Math.min(this._settings.get_int('offset-x'), monitor.width - 32),
                monitor.y + Math.min(this._settings.get_int('offset-y'), monitor.height - 32));
    }

    async _update() {
        if (this._busy) return;
        this._busy = true;
        const cancel = this._cancel;
        try {
            const [stat, meminfo, uptime, loadavg, netdev, route, disk, processes] = await Promise.all([
                read('/proc/stat', cancel), read('/proc/meminfo', cancel),
                read('/proc/uptime', cancel), read('/proc/loadavg', cancel),
                read('/proc/net/dev', cancel), read('/proc/net/route', cancel).catch(() => ''),
                filesystem(cancel).catch(() => null),
                collectProcesses(read, cancel).catch(() => []),
            ]);
            if (cancel !== this._cancel || cancel.is_cancelled()) return;
            const current = cpuCounters(stat);
            const cpu = cpuPercent(this._cpu, current);
            const processTick = GLib.get_monotonic_time() / 1000000;
            const top = topProcesses(this._processes, processes,
                this._cpu ? current.total - this._cpu.total : 0,
                processTick - (this._processTick || processTick));
            this._processes = processes;
            this._processTick = processTick;
            this._cpu = current;
            const mem = memory(meminfo);
            const seconds = Number(uptime.split(/\s+/)[0]);
            const days = Math.floor(seconds / 86400);
            const hours = Math.floor(seconds % 86400 / 3600);
            const minutes = Math.floor(seconds % 3600 / 60);
            const now = GLib.DateTime.new_now_local();
            const net = networkCounters(netdev, route);
            const tick = GLib.get_monotonic_time() / 1000000;
            const speeds = networkRates(this._network, net, tick - (this._networkTick || tick));
            this._network = net;
            this._networkTick = tick;
            const size = disk?.get_attribute_uint64('filesystem::size') || 0;
            const free = disk?.get_attribute_uint64('filesystem::free') || 0;
            const batteries = battery();
            const markup = formatMonitor({
                ...this._system, clock: now.format('%H:%M'), clockSeconds: now.format(':%S'),
                top, date: now.format('%A, %d %B'), cpu, mem,
                load: loadavg.trim().split(/\s+/).slice(0, 3).join('  '),
                size, free, network: net, batteries,
                rx: speeds ? rate(speeds.rx) : '—', tx: speeds ? rate(speeds.tx) : '—',
                uptime: `${days}d ${hours}h ${minutes}m`,
            }, key => this._settings.get_boolean(`show-${key}`), this._settings.get_int('font-size'));
            this._label.clutter_text.set_markup(markup);
        } catch (error) {
            if (!cancel.is_cancelled()) console.error(`plaintop: ${error.message}`);
        } finally {
            if (cancel === this._cancel) this._busy = false;
        }
    }

    disable() {
        this._settings.disconnect(this._settingsChanged);
        this._settings = null;
        this._cancel.cancel();
        this._cancel = null;
        GLib.source_remove(this._timer);
        this._timer = null;
        Main.layoutManager.disconnect(this._monitorsChanged);
        this._label.destroy();
        this._label = null;
        this._cpu = null;
        this._processes = null;
        this._processTick = null;
        this._network = null;
        this._networkTick = null;
        this._busy = false;
    }
}
