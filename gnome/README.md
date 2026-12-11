# Plaintop for GNOME Shell (`plaintop@s1dd1.org`)

Unified native GNOME Shell extension bringing Plaintop desktop widgets to GNOME 46–51 alongside the KDE Plasma 6 plasmoids and Windows 11 desktop hosts.

Based on the experimental GNOME Shell prototype started by [`chrl-hunter`](https://github.com/chrl-hunter/plaintop-gnome) under GPL-2.0, refactored into a single unified extension sharing Plaintop's palettes, visual style definitions, adaptive contrast engine, and schema blocks.

## Status (Phase 3 — All 5 Desktop Widgets)
- **Monitor widget (`Main.layoutManager._backgroundGroup`, `reactive: false`):** click-through desktop rendering for hostname, OS/kernel, 12h/24h clock, date, CPU + sparkline, hwmon CPU/NVMe temperatures, load averages, RAM/Swap, multi-mount disks (with `GiB`/`TiB` scaling), optional per-process write I/O, network throughput + sparkline, battery, and uptime.
- **Spectrum widget (`St.DrawingArea` + Cairo):** ring/arc and horizontal line layouts, solid bars or segmented block ladders, outward/inward/both-ways growth, gradient frequency tinting, style guide rings/halo, EMA smoothing, and silent auto-hide; polls the repo's `spectrum/relay.py` (`127.0.0.1:8788`, also bundled into `tools/relay.py` + `tools/plainspectrum-relay.service`).
- **Player widget (`org.mpris.MediaPlayer2.*` via `Gio.DBus`):** tracks active MPRIS players with `NameOwnerChanged` / `PropertiesChanged` / `Seeked`, supports player filtering, `playerNameMode` (0–3), progress bar, and optional clickable `⏮ ⏯ ⏭` controls (`player-click-through` toggle).
- **Weather widget (`Soup 3` + shared sources & icons):** reuses [Sources.js](../weather/package/contents/ui/Sources.js) (Open-Meteo, MET Norway with `If-Modified-Since`/304, WeatherAPI.com, Visual Crossing) and ASCII icons from [Icons.js](../weather/package/contents/ui/Icons.js), with automatic timezone geocoding fallback when coordinates are omitted.
- **Calendar widget (`tools/notes.py` via `Gio.Subprocess`):** 1- or 3-month grid with ISO week numbers, locale first day of week, styled today badges (`brackets`, `invert`, `underline`, etc.), upcoming events/todos list, and an optional quick-note bar writing via the bundled [notes.py](../calendar/package/contents/code/notes.py).
- **Compositor-friendly async probes (`core/probes.js`):** all `/proc` and `/sys` reads are asynchronous (`Gio.File`), and the heavy `/proc/<pid>` walk runs on a separate slower `process-interval` timer (default 8 s) rather than blocking every fast 1–2 s tick.
- **Shared styling & palettes:** uses generated ES modules in `shared/` and bundled tools in `tools/` built from [../shared/](../shared/), [../weather/package/contents/ui/](../weather/package/contents/ui/), [../schema/](../schema/), [../spectrum/relay.py](../spectrum/relay.py), and [../calendar/package/contents/code/notes.py](../calendar/package/contents/code/notes.py).
- **Planned next phase ([#8](https://github.com/highscrren-dotcom/plaintop/issues/8)):** Phase 4 — desktop wallpaper pixel sampling (`org.gnome.desktop.background`), gettext catalogs, and EGO submission polish.

## Build, Install, and Package

Requires `python3` and `glib-compile-schemas` (`libglib2.0-bin` / `glib2`).

```sh
python3 gnome/build.py            # generate shared ESM wrappers, tools/, & strict GSettings schema
python3 gnome/build.py --install  # build and install to ~/.local/share/gnome-shell/extensions/plaintop@s1dd1.org
python3 gnome/build.py --pack     # build and create dist/plaintop-gnome.zip
```

Enable and open preferences in a live GNOME Shell session (restart session / log out and back in after first install on Wayland):

```sh
gnome-extensions enable plaintop@s1dd1.org
gnome-extensions prefs plaintop@s1dd1.org
```

If you enable the **Spectrum** widget without the Plasma plasmoid installed, start the bundled relay (`tools/relay.py` or `tools/plainspectrum-relay.service` with `cava` installed) so `http://127.0.0.1:8788/bands` is live.

## Development Checks

```sh
python3 gnome/build.py
glib-compile-schemas --strict gnome/plaintop@s1dd1.org/schemas
gjs -m tests/gnome_readings.js
gjs -m tests/gnome_format.js
gjs -m tests/gnome_player_weather.js
gjs -m tests/gnome_spectrum_calendar.js
GSETTINGS_BACKEND=memory gjs -m tests/gnome_settings.js
```

## Live GNOME Verification Checklist
Since the maintainers primarily run KDE Plasma 6 and Windows, live testing on GNOME Shell (46–51, Wayland & X11) should verify:
1. Extension loads cleanly with zero errors in `journalctl -f /usr/bin/gnome-shell`.
2. Opening preferences (`gnome-extensions prefs plaintop@s1dd1.org`), changing styles/palettes/offsets/intervals, and restoring defaults.
3. Screen lock/unlock cycle (`enable()` / `disable()`), multi-monitor hotplug (`monitors-changed`), and fractional scaling.
