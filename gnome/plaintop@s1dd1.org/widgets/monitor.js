// Monitor widget controller mounted on Main.layoutManager._backgroundGroup.
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import St from 'gi://St';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

import {formatMonitor} from '../core/format.js';
import {
    collectBatteries,
    collectDisks,
    collectProcesses,
    collectTemperatures,
    readText,
} from '../core/probes.js';
import {
    cpuCounters,
    cpuPercent,
    formatClock,
    memory,
    networkCounters,
    networkRates,
    parseDiskMounts,
    rate,
    topProcesses,
} from '../core/readings.js';
import {resolveTheme} from '../core/theme.js';

function localText(path) {
    try {
        const [, bytes] = GLib.file_get_contents(path);
        return new TextDecoder().decode(bytes).trim();
    } catch (_) {
        return '';
    }
}

export class MonitorWidget {
    constructor(settings, gettextFn) {
        this._settings = settings;
        this._ = gettextFn || (s => s);
        this._cancel = null;
        this._box = null;
        this._label = null;
        this._fastTimer = 0;
        this._procTimer = 0;
        this._settingsId = 0;
        this._monitorsId = 0;
        this._ifaceSettings = null;
        this._ifaceId = 0;

        this._system = null;
        this._cpu = null;
        this._network = null;
        this._networkTick = 0;
        this._processes = null;
        this._procTick = 0;
        this._top = {cpu: [], ram: [], write: []};
        this._cpuHistory = [];
        this._netHistory = [];
        this._fastBusy = false;
        this._procBusy = false;
        this._theme = null;
    }

    enable() {
        this._cancel = new Gio.Cancellable();
        this._box = new St.BoxLayout({
            style_class: 'plaintop-box',
            vertical: true,
            reactive: false,
            can_focus: false,
        });
        this._label = new St.Label({
            style_class: 'plaintop-monitor',
            reactive: false,
            can_focus: false,
        });
        this._box.add_child(this._label);
        Main.layoutManager._backgroundGroup.add_child(this._box);

        this._system = {
            hostname: GLib.get_host_name(),
            os: GLib.get_os_info('PRETTY_NAME') || 'Linux',
            kernel: localText('/proc/sys/kernel/osrelease'),
        };

        this._monitorsId = Main.layoutManager.connect('monitors-changed', () => this.reposition());

        try {
            this._ifaceSettings = new Gio.Settings({schema_id: 'org.gnome.desktop.interface'});
            this._ifaceId = this._ifaceSettings.connect('changed', (_s, key) => {
                if (key === 'color-scheme' || key === 'accent-color') {
                    this.applyStyle();
                    this._updateFast();
                }
            });
        } catch (_) {
            this._ifaceSettings = null;
        }

        this._settingsId = this._settings.connect('changed', (_s, key) => {
            if (key === 'refresh-seconds') {
                this._startFastTimer();
            } else if (key === 'process-interval') {
                this._startProcTimer();
            }
            this.applyStyle();
            this._updateFast();
        });

        this.applyStyle();
        this._startFastTimer();
        this._startProcTimer();
        this._updateProcesses();
        this._updateFast();
    }

    _readDesktopThemeHints() {
        let preferDark = true;
        let gnomeAccent = 'blue';
        if (!this._ifaceSettings) return {preferDark, gnomeAccent};
        const schema = this._ifaceSettings.settings_schema;
        if (schema?.has_key('color-scheme')) {
            const scheme = this._ifaceSettings.get_string('color-scheme');
            if (scheme === 'prefer-light' || scheme === 'default') {
                preferDark = scheme !== 'prefer-light';
            }
        }
        if (schema?.has_key('accent-color')) {
            gnomeAccent = this._ifaceSettings.get_string('accent-color') || 'blue';
        }
        return {preferDark, gnomeAccent};
    }

    applyStyle() {
        if (!this._box || !this._label) return;
        const {preferDark, gnomeAccent} = this._readDesktopThemeHints();
        this._theme = resolveTheme({
            paletteId: this._settings.get_string('palette'),
            designStyle: this._settings.get_string('design-style'),
            colorMode: this._settings.get_string('color-mode'),
            paperOpacity: this._settings.get_int('paper-opacity'),
            gnomeAccent,
            preferDark,
        });

        this._box.set_style(this._theme.boxCss);
        this._box.opacity = Math.round(this._settings.get_int('opacity') * 255 / 100);

        const fontFamily = this._settings.get_string('font-family') || 'monospace';
        const safeFamily = fontFamily.replace(/["\\;]/g, '');
        const fontSize = this._settings.get_int('font-size');
        const textShadow = this._theme.styleSpec?.surface
            ? 'none'
            : '0 1px 2px rgba(0, 0, 0, 0.55)';
        this._label.set_style(
            `font-family: "${safeFamily}", monospace; font-size: ${fontSize}px; ` +
            `color: ${this._theme.colors.fg}; text-shadow: ${textShadow};`
        );
        this.reposition();
    }

    reposition() {
        if (!this._box) return;
        const monitors = Main.layoutManager.monitors || [];
        const idx = this._settings.get_int('monitor-index');
        const monitor = (idx >= 0 && idx < monitors.length)
            ? monitors[idx]
            : Main.layoutManager.primaryMonitor;
        if (!monitor) return;
        const ox = Math.min(this._settings.get_int('offset-x'), Math.max(0, monitor.width - 32));
        const oy = Math.min(this._settings.get_int('offset-y'), Math.max(0, monitor.height - 32));
        this._box.set_position(monitor.x + ox, monitor.y + oy);
    }

    _startFastTimer() {
        if (this._fastTimer) {
            GLib.source_remove(this._fastTimer);
            this._fastTimer = 0;
        }
        const secs = Math.max(1, this._settings.get_int('refresh-seconds'));
        this._fastTimer = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, secs, () => {
            this._updateFast();
            return GLib.SOURCE_CONTINUE;
        });
    }

    _startProcTimer() {
        if (this._procTimer) {
            GLib.source_remove(this._procTimer);
            this._procTimer = 0;
        }
        const secs = Math.max(2, this._settings.get_int('process-interval'));
        this._procTimer = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, secs, () => {
            this._updateProcesses();
            return GLib.SOURCE_CONTINUE;
        });
    }

    async _updateProcesses() {
        const wantProcs = this._settings.get_boolean('show-processes') &&
            (this._settings.get_boolean('show-cpu') ||
             this._settings.get_boolean('show-ram') ||
             this._settings.get_boolean('show-disk-io'));
        if (!wantProcs || this._procBusy) return;
        this._procBusy = true;
        const cancel = this._cancel;
        try {
            const wantIo = this._settings.get_boolean('show-disk') && this._settings.get_boolean('show-disk-io');
            const [stat, processes] = await Promise.all([
                readText('/proc/stat', cancel),
                collectProcesses(cancel, wantIo),
            ]);
            if (!cancel || cancel !== this._cancel || cancel.is_cancelled()) return;
            const currentCpu = cpuCounters(stat);
            const nowSec = GLib.get_monotonic_time() / 1000000;
            const totalDelta = this._procCpu ? (currentCpu.total - this._procCpu.total) : 0;
            this._top = topProcesses(
                this._processes,
                processes,
                totalDelta,
                nowSec - (this._procTick || nowSec)
            );
            this._processes = processes;
            this._procCpu = currentCpu;
            this._procTick = nowSec;
        } catch (error) {
            if (cancel && !cancel.is_cancelled()) {
                console.error(`plaintop processes: ${error.message}`);
            }
        } finally {
            if (cancel === this._cancel) this._procBusy = false;
        }
    }

    async _updateFast() {
        if (this._fastBusy || !this._label) return;
        this._fastBusy = true;
        const cancel = this._cancel;
        try {
            const mounts = parseDiskMounts(this._settings.get_string('disk-mounts'));
            const needTemps = this._settings.get_boolean('show-temps');
            const needBat = this._settings.get_boolean('show-bat');

            const [stat, meminfo, uptime, loadavg, netdev, route, disks, batteries, temps] = await Promise.all([
                readText('/proc/stat', cancel),
                readText('/proc/meminfo', cancel),
                readText('/proc/uptime', cancel),
                readText('/proc/loadavg', cancel),
                readText('/proc/net/dev', cancel),
                readText('/proc/net/route', cancel).catch(() => ''),
                this._settings.get_boolean('show-disk') ? collectDisks(mounts, cancel) : Promise.resolve([]),
                needBat ? collectBatteries(cancel) : Promise.resolve([]),
                needTemps ? collectTemperatures(cancel) : Promise.resolve({cpu: null, gpu: null, nvme: []}),
            ]);
            if (!cancel || cancel !== this._cancel || cancel.is_cancelled()) return;

            const currentCpu = cpuCounters(stat);
            const cpu = cpuPercent(this._cpu, currentCpu);
            this._cpu = currentCpu;
            if (cpu !== null) {
                this._cpuHistory.push(cpu);
                if (this._cpuHistory.length > 16) this._cpuHistory.shift();
            }

            const mem = memory(meminfo);
            const seconds = Number(uptime.split(/\s+/)[0]) || 0;
            const days = Math.floor(seconds / 86400);
            const hours = Math.floor((seconds % 86400) / 3600);
            const minutes = Math.floor((seconds % 3600) / 60);

            const net = networkCounters(netdev, route);
            const nowSec = GLib.get_monotonic_time() / 1000000;
            const speeds = networkRates(this._network, net, nowSec - (this._networkTick || nowSec));
            this._network = net;
            this._networkTick = nowSec;
            if (speeds) {
                this._netHistory.push(speeds.rx + speeds.tx);
                if (this._netHistory.length > 16) this._netHistory.shift();
            }

            const now = GLib.DateTime.new_now_local();
            const clk = formatClock(
                new Date(now.get_year(), now.get_month() - 1, now.get_day_of_month(),
                         now.get_hour(), now.get_minute(), now.get_second()),
                this._settings.get_boolean('clock-12h')
            );

            const theme = this._theme || resolveTheme();
            const markup = formatMonitor(
                {
                    ...this._system,
                    clock: clk.main,
                    clockSeconds: clk.tail,
                    date: now.format('%A, %d %B'),
                    cpu,
                    cpuHistory: this._cpuHistory,
                    temps,
                    mem,
                    load: loadavg.trim().split(/\s+/).slice(0, 3).join('  '),
                    disks,
                    network: net,
                    netHistory: this._netHistory,
                    rx: speeds ? rate(speeds.rx) : '—',
                    tx: speeds ? rate(speeds.tx) : '—',
                    batteries,
                    top: this._top,
                    uptime: `${days}d ${hours}h ${minutes}m`,
                },
                {
                    colors: theme.colors,
                    styleSpec: theme.styleSpec,
                    fontSize: this._settings.get_int('font-size'),
                    visible: key => this._settings.get_boolean(`show-${key}`),
                    gettext: this._,
                }
            );

            this._box.visible = markup.length > 0;
            if (markup.length > 0) {
                this._label.clutter_text.set_markup(markup);
            }
        } catch (error) {
            if (cancel && !cancel.is_cancelled()) {
                console.error(`plaintop: ${error.message}`);
            }
        } finally {
            if (cancel === this._cancel) this._fastBusy = false;
        }
    }

    disable() {
        if (this._settingsId && this._settings) {
            this._settings.disconnect(this._settingsId);
            this._settingsId = 0;
        }
        if (this._ifaceId && this._ifaceSettings) {
            this._ifaceSettings.disconnect(this._ifaceId);
            this._ifaceId = 0;
        }
        this._ifaceSettings = null;
        if (this._monitorsId) {
            Main.layoutManager.disconnect(this._monitorsId);
            this._monitorsId = 0;
        }
        if (this._fastTimer) {
            GLib.source_remove(this._fastTimer);
            this._fastTimer = 0;
        }
        if (this._procTimer) {
            GLib.source_remove(this._procTimer);
            this._procTimer = 0;
        }
        if (this._cancel) {
            this._cancel.cancel();
            this._cancel = null;
        }
        if (this._box) {
            this._box.destroy();
            this._box = null;
        }
        this._label = null;
        this._system = null;
        this._cpu = null;
        this._procCpu = null;
        this._network = null;
        this._networkTick = 0;
        this._processes = null;
        this._procTick = 0;
        this._top = {cpu: [], ram: [], write: []};
        this._cpuHistory = [];
        this._netHistory = [];
        this._fastBusy = false;
        this._procBusy = false;
        this._theme = null;
    }
}
