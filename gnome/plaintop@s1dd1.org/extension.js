// Unified GNOME Shell extension orchestrator hosting Plaintop widgets.
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

import {ThemeService} from './core/wallpaper.js';
import {CalendarWidget} from './widgets/calendar.js';
import {MonitorWidget} from './widgets/monitor.js';
import {PlayerWidget} from './widgets/player.js';
import {SpectrumWidget} from './widgets/spectrum.js';
import {WeatherWidget} from './widgets/weather.js';

export default class PlaintopExtension extends Extension {
    enable() {
        this._settings = this.getSettings();
        const _ = s => this.gettext(s);
        this._themeService = new ThemeService(this._settings);
        this._themeService.enable();

        this._widgets = {
            monitor: {
                key: 'enable-monitor',
                instance: null,
                create: () => new MonitorWidget(this._settings, _, this._themeService),
            },
            spectrum: {
                key: 'enable-spectrum',
                instance: null,
                create: () => new SpectrumWidget(this._settings, this._themeService),
            },
            player: {
                key: 'enable-player',
                instance: null,
                create: () => new PlayerWidget(this._settings, _, this._themeService),
            },
            weather: {
                key: 'enable-weather',
                instance: null,
                create: () => new WeatherWidget(this._settings, _, this._themeService),
            },
            calendar: {
                key: 'enable-calendar',
                instance: null,
                create: () => new CalendarWidget(this._settings, _, this.path, this._themeService),
            },
        };

        this._toggleId = this._settings.connect('changed', (_s, key) => {
            for (const w of Object.values(this._widgets)) {
                if (w.key === key) {
                    this._syncWidget(w);
                }
            }
        });

        for (const w of Object.values(this._widgets)) {
            this._syncWidget(w);
        }
    }

    _syncWidget(entry) {
        const want = this._settings.get_boolean(entry.key);
        if (want && !entry.instance) {
            entry.instance = entry.create();
            entry.instance.enable();
        } else if (!want && entry.instance) {
            entry.instance.disable();
            entry.instance = null;
        }
    }

    disable() {
        if (this._toggleId && this._settings) {
            this._settings.disconnect(this._toggleId);
            this._toggleId = 0;
        }
        for (const w of Object.values(this._widgets || {})) {
            if (w.instance) {
                w.instance.disable();
                w.instance = null;
            }
        }
        this._widgets = null;
        if (this._themeService) {
            this._themeService.disable();
            this._themeService = null;
        }
        this._settings = null;
    }
}
