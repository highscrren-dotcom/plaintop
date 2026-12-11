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
import {
    applyBoxAndLabelTheme,
    connectThemeSource,
    positionBox,
    resolveWidgetTheme,
} from '../core/ui_helpers.js';

export class MonitorWidget {
    constructor(settings, gettextFn, themeService = null) {
        this._settings = settings;
        this._ = gettextFn || (s => s);
        this._themeService = themeService;
        this._cancel = null;
        this._box = null;
        this._label = null;
        this._fastTimer = 0;
        this._procTimer = 0;
        this._settingsId = 0;
        this._monitorsId = 0;
        this._themeWatcher = null;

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
            kernel: '',
        };
        const cancel = this._cancel;
        readText('/proc/sys/kernel/osrelease', cancel).then(k => {
            if (!cancel || cancel !== this._cancel || cancel.is_cancelled() || !this._system) return;
            this._system.kernel = k.trim();
        }).catch(() => {});

        this._monitorsId = Main.layoutManager.connect('monitors-changed', () => this.reposition());
        this._themeWatcher = connectThemeSource(this._themeService, () => {
            this.applyStyle();
            this._updateFast();
        });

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

    applyStyle() {
        if (!this._box || !this._label) return;
        this.reposition();
        this._theme = resolveWidgetTheme(
            this._settings,
            this._themeService || this._themeWatcher,
            'org.s1dd1.plaintop',
            this._box,
            this._settings.get_int('monitor-index')
        );
        applyBoxAndLabelTheme(this._box, this._label, this._settings, this._theme);
    }

    reposition() {
        positionBox(
            this._box,
            this._settings.get_int('monitor-index'),
            this._settings.get_int('offset-x'),
            this._settings.get_int('offset-y')
        );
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

            const theme = this._theme || resolveWidgetTheme(
                this._settings,
                this._themeService || this._themeWatcher,
                'org.s1dd1.plaintop',
                this._box,
                this._settings.get_int('monitor-index')
            );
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
        if (this._themeWatcher) {
            this._themeWatcher.destroy();
            this._themeWatcher = null;
        }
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
