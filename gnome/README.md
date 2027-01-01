# Plaintop for GNOME Shell (`plaintop@s1dd1.org`)

Unified native GNOME Shell extension bringing Plaintop desktop widgets to GNOME 46 & 48 (verified live on Ubuntu 24.04 LTS and Debian 13; reports for 47/49/50 welcome in #8) alongside the KDE Plasma 6 plasmoids and Windows 11 desktop hosts.

Based on the experimental GNOME Shell prototype started by [`chrl-hunter`](https://github.com/chrl-hunter/plaintop-gnome) under GPL-2.0, refactored into a single unified extension sharing Plaintop's palettes, visual style definitions, adaptive contrast engine, and schema blocks.

## Status (Phase 4 — Complete Feature Parity)
- **Monitor widget (`Main.layoutManager._backgroundGroup`, `reactive: false`):** click-through desktop rendering for hostname, OS/kernel, 12h/24h clock, date, CPU + sparkline, hwmon CPU/NVMe temperatures, load averages, RAM/Swap, multi-mount disks (with `GiB`/`TiB` scaling), optional per-process write I/O, network throughput + sparkline, battery, and uptime.
- **WorkArea-safe corner anchors & z-order retention (`core/layout_math.js`, `core/ui_helpers.js`):** every widget anchors inside `getWorkAreaForMonitor()` (`top-left`, `top-right`, `bottom-left`, `bottom-right`, `center`), automatically clearing the top bar and Ubuntu Dock, and stays raised above newly recreated wallpaper actors in `_backgroundGroup`.
- **Adaptive-by-default contrast (`color-mode: 'adaptive'`):** follows GNOME `color-scheme` (`default`/`prefer-light` = light, `prefer-dark` = dark), `accent-color`, and local wallpaper luminance out of the box, with luminance-aware text shadow for borderless styles.
- **Spectrum widget (`St.DrawingArea` + Cairo):** ring/arc and horizontal line layouts, solid bars or segmented block ladders, outward/inward/both-ways growth, gradient frequency tinting, style guide rings/halo, EMA smoothing, and silent auto-hide; polls the optional user-run [spectrum/relay.py](../spectrum/relay.py) (`127.0.0.1:8788`).
- **Player widget (`org.mpris.MediaPlayer2.*` via `Gio.DBus`):** tracks active MPRIS players with `NameOwnerChanged` / `PropertiesChanged` / `Seeked`, supports player filtering, `playerNameMode` (0–3), progress bar, and optional clickable `⏮ ⏯ ⏭` controls (`player-click-through` toggle).
- **Weather widget (`Soup 3` + shared sources & icons):** reuses [Sources.js](../weather/package/contents/ui/Sources.js) (Open-Meteo, MET Norway with `If-Modified-Since`/304, WeatherAPI.com, Visual Crossing) and ASCII icons from [Icons.js](../weather/package/contents/ui/Icons.js), with automatic timezone geocoding fallback when coordinates are omitted.
- **Calendar widget (pure async GJS local `.ics` notes):** 1- or 3-month grid with ISO week numbers, locale first day of week, styled today badges (`brackets`, `invert`, `underline`, etc.), upcoming events/todos list, and an optional quick-note bar reading/writing RFC 5545 `.ics` files in `~/.local/share/plaincalendar/notes/` (compatible with KDE `plaincalendar`, zero Python or subprocesses).
- **Wallpaper pixel sampling & adaptive contrast (`core/wallpaper.js`):** shared `ThemeService` asynchronously loads `org.gnome.desktop.background` (`picture-uri`, `picture-uri-dark`, XML slideshows, or synthetic gradients when `picture-options=none`) via `GdkPixbuf` at `96×54`, analyzes either per-widget regions (`adaptive-local`) or the full screen, and feeds `shared/AdaptiveColors.js` with `org.gnome.desktop.interface` hints (`color-scheme`, `accent-color`).
- **Compositor-friendly async I/O (`core/probes.js`, `core/wallpaper.js`, `core/local_notes.js`):** 100% pure async GJS with zero bundled Python/helper scripts, zero subprocesses, and zero synchronous file reads; `/proc`/`/sys`, `.ics` notes, HTTP, and wallpaper decoding run asynchronously, and the `/proc/<pid>` walk runs on its own slower `process-interval` timer (default 8 s).
- **Full `gettext` i18n (`plaintop-gnome`) & EGO checks:** compiled `.mo` catalogs for all 9 repo languages (`de`, `es`, `fr`, `ja`, `pl`, `pt_BR`, `ru`, `uk`, `zh_CN`) and strict `extensions.gnome.org` static/bundle verification (`gnome/build.py --pack --check`, including ES import reachability and no pre-compiled `gschemas.compiled` in the zip).

## Screenshots

![Dark mode — Glass style, Nord palette, Adaptive Contrast](../docs/gnome-dark-glass.png)

![Light mode — PlainExt borderless with automatic dark ink](../docs/gnome-light-adaptive.png)

![Native libadwaita preferences](../docs/gnome-prefs.png)

## Build, Install, and Package

Requires `python3`, `glib-compile-schemas` (`libglib2.0-bin` / `glib2`), and `msgfmt` (`gettext`).

```sh
python3 gnome/build.py --check    # build shared/, locale/, schemas and run EGO checks
python3 gnome/build.py --install  # build and install to ~/.local/share/gnome-shell/extensions/plaintop@s1dd1.org
python3 gnome/build.py --pack     # build, run EGO checks, and create dist/plaintop-gnome.zip (source schema XML only)
```

Enable and open preferences in a live GNOME Shell session (restart session / log out and back in after first install on Wayland):

```sh
gnome-extensions enable plaintop@s1dd1.org
gnome-extensions prefs plaintop@s1dd1.org
```

If you enable the **Spectrum** widget without the Plasma plasmoid installed, start [spectrum/relay.py](../spectrum/relay.py) (or `spectrum/plainspectrum-relay.service` with `cava` installed) from this repository so `http://127.0.0.1:8788/bands` is live.

## Development Checks

```sh
python3 gnome/build.py --pack --check
glib-compile-schemas --strict gnome/plaintop@s1dd1.org/schemas
gjs -m tests/gnome_readings.js
gjs -m tests/gnome_format.js
gjs -m tests/gnome_player_weather.js
gjs -m tests/gnome_spectrum_calendar.js
gjs -m tests/gnome_wallpaper.js
GSETTINGS_BACKEND=memory gjs -m tests/gnome_settings.js
```

## Live GNOME Verification & EGO Pre-Submission Checklist
Since the maintainers primarily run KDE Plasma 6 and Windows, live testing on GNOME Shell (Wayland & X11) should verify:
1. Extension loads cleanly with zero errors in `journalctl -f /usr/bin/gnome-shell` (including without `cava` installed).
2. First-run placement clears the top bar and Ubuntu Dock; switching corner anchors (`top-left` / `top-right` / `bottom-left` / `bottom-right` / `center`) and margins updates immediately.
3. Light/Dark mode (`color-scheme: default` / `prefer-light` / `prefer-dark`) and wallpaper changes trigger readable contrast and keep widgets raised above `_backgroundGroup`.
4. Opening preferences (`gnome-extensions prefs plaintop@s1dd1.org`), changing styles/palettes/anchors/intervals, and restoring defaults.
5. Screen lock/unlock cycle (`enable()` / `disable()`), multi-monitor hotplug (`monitors-changed`), and fractional scaling.
6. `metadata.json` is scoped to live-verified `shell-version` (`["46", "48"]`); add 47/49/50 as they are verified live.
