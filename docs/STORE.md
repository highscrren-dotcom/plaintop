# KDE Store listings

The text for the widget pages on [store.kde.org](https://store.kde.org), kept here so
the pages can be updated along with the code. A store page has one description field,
so each description carries both languages — English first, Russian below — and this file
is not split into an `.ru.md` pair.

The files to upload are built by:

```bash
./install.sh --pack     # → dist/{plaintop,plainspectrum,plainplayer,plainweather,plaincalendar,plainprinter}-<version>.plasmoid
```

`--pack` installs each archive into a throwaway package root before reporting success,
so what it builds is known to install. The version in the file name comes from each
widget's `metadata.json`; bump it there before building a new upload.

⚠️ Updated to 0.2 on 2026-09-22 (13:54 and 13:55 UTC in the store's API): the pages carry the
text below, `plaintop-0.2.plasmoid` and `plainspectrum-0.2.plasmoid` (MD5 equal to the
built files); the 0.1 files are still listed beside them.

⚠️ Uploaded 2026-09-24 (06:09–06:17 UTC by the store's `changed` fields), verified over the
store's API at 07:09 UTC: plaintop 0.3 and plainspectrum 0.3 updated, plainplayer 0.1
(https://store.kde.org/p/2373633/, Plasma 6 Multimedia) and plainweather 0.1
(https://store.kde.org/p/2373634/, Plasma 6 Weather) created; every listed file's MD5 equals
the file in the Desktop kit, whose unpacked content equals the current build. ⚠️ The API lagged
the site by about an hour this time (at 06:48 UTC it still showed the old versions) — Plasma's
*Download New Widgets* reads the API, so an update shows up there with that delay. The CDN
answered 429 to downloads through the tunnel, so the check went by MD5 fields, not downloads.
GitHub release v0.3 carries all four packages, verified by download (sha256).

✅ Uploaded & verified 2026-12-18 (sync with GitHub release `v0.7`, byte-identical MD5 verified
in Pling uploader and public Files tabs): `plaintop` `0.7` (`e7c1c3b62394b5b43ae3f0a4e69340bd`),
`plainspectrum` `0.6` (`aee6fb8f1f464ef59b997e0f53256565`), `plainplayer` `0.3`
(`e611e47d9615016e220bb2118315db1a`), `plainweather` `0.3` (`8e3fc025e8e03baf7c5dac752df2c8be`),
`plaincalendar` `0.5` (`03daccd8f5f273e12ed4a2933c06b0f8`), and new `plainprinter` `0.1`
(`cef3f3ea7fa8209f46e857942bb6dd77`, https://store.kde.org/p/2384684/). Each product has 1
active file with dotted version string, refreshed EN + RU descriptions, and a new changelog
entry; previous active versions were archived (download counts kept). Note: Pling does not offer
permanent deletion of already-archived files, so two earlier 0-download archived rows on
`plaintop` remain in its archive table.

✅ Uploaded & verified 2026-12-18 (sync with GitHub release `v0.9`, Plaintop Suite discovery
funnel, byte-identical MD5s with `dist/*` / GitHub Release `v0.9`): `plaintop` `0.9`
(`5a845e41e10d6bcce66cc6964da2159b`), `plainspectrum` `0.7` (`25d6610291de747369c32bd089b856f7`),
`plainplayer` `0.4` (`cd31c4e411565619deff29be7cb48840`), `plainweather` `0.4`
(`c87534fdae64428acbbc29fe0714dfa2`), `plaincalendar` `0.6` (`5b91626fb666fc2f85b309e45632f4be`),
and `plainprinter` `0.2` (`55fbdfeaa7da7daf2010b93e789540d3`). Every product has 1 active file,
`Plaintop Suite:` at the start of Description (for OS *Get New Widgets* tiles), EN + RU
cross-links with bare `https://store.kde.org/p/...` URLs, `plaintop-suite.png` (`docs/suite.png`,
1540×1080 Nord/Glass) appended to the gallery keeping existing logos/slides, and `plaintop`
inside Pling's hard 5-user-tag cap (system tags such as `plasma`, `kde`, `widget`, `extension`
are auto-assigned by Pling). Live OCS API already confirmed 4/6 flushed (`plaintop`,
`plainspectrum`, `plainplayer`, `plainweather` — `md5_ok=True`, `Plaintop Suite:` summary,
`plaintop` tag, `plaintop-suite.png`); `plaincalendar` `0.6` and `plainprinter` `0.2` were
verified directly on `store.kde.org` and in Pling's uploader (API cache lag in progress).
`https://store.kde.org/find?search=plaintop&f=tags` and OCS `categories=705&search=plaintop`
both return all 6 widgets.

✅ Uploaded & verified 2026-12-30 (sync with GitHub release `v0.10`, `plainprinter` `0.3`
from commit `99a96e3` / `2d8905b`; MD5 `77b99e562af563d003ee6b2bf2dbc6cd`, SHA256
`f140f02a3c6e3fac6dc2f9189ca148d2fbde222c6bdf17d4f7e662c5221474a6`):
`https://store.kde.org/p/2384684/` now serves `plainprinter-0.3.plasmoid` as the single active
file (`plainprinter-0.2.plasmoid` archived keeping 39 downloads), updated EN + RU Description
and Changelog `0.3` (`Changelogs (3)`), refreshed primary gallery slide
(`plainprinter-gallery1.png` first, `plaintop-suite1.png` second, square logo intact), and
all 5 user tags (`3d-printer`, `ams`, `bambu-lab`, `mqtt`, `plaintop`) preserved. Live OCS API
already serves `plainprinter-0.3.plasmoid` with matching MD5 `77b99e562af563d003ee6b2bf2dbc6cd`
and `plaintop` + Pling system tags (API metadata fields `ver`/`summary`/`previews` lag behind
the live page cache briefly).

✅ Uploaded & verified 2027-01-01 (sync with GitHub release `v0.11`, commits `362b63f` /
`72eb08a`):
- `plaincalendar` `0.7` (`https://store.kde.org/p/2377077/`, MD5
  `3f8aa5b9a1899e8508ba40974b54faed`, SHA256
  `6faea5958d677cc17dbd1ae9b70371936744cfcf63cdf545a13408776a25958e`): serves
  `plaincalendar-0.7.plasmoid` as the single active file (`plaincalendar-0.6.plasmoid` archived
  keeping 210 downloads; `1 files ( 4 archived )`), Changelog `0.7` (`Changelogs (3)`,
  `update_id` `125230`), category (`Plasma 6 Calendars`), EN + RU Description, logo, 2 gallery
  slides (`plaincalendar-gallery1.png`, `plaintop-suite.png`), and all 5 user tags (`calendar`,
  `month`, `plaintop`, `text`, `week`) preserved. Live OCS API already flushed to `ver: 0.7`,
  `file: plaincalendar-0.7.plasmoid`, `file_ver: 0.7`, matching MD5
  `3f8aa5b9a1899e8508ba40974b54faed`, and `plaintop` + all 5 user/system tags.
- `plaintop` `0.10` (`https://store.kde.org/p/2372814/`, MD5
  `98dc94ef6d7b8695d0c85b474b8a7e22`, SHA256
  `f8197abb9eed2e38c51d9e9eeeae87c31f84891c7f8d9accd59a36c2516e4ac7`): serves
  `plaintop-0.10.plasmoid` as the single active file (`plaintop-0.9.plasmoid` archived keeping
  308 downloads; `1 files ( 10 archived )`), Changelog `0.10` (`Changelogs (6)`, `update_id`
  `125231`), category (`Plasma 6 Extensions` → `Plasma 6 Monitoring`), EN + RU Description, logo,
  3 gallery slides (`plaintop-gallery1.png`, `plaintop-gallery-styles.png`, `plaintop-suite.png`),
  and all 5 user tags (`cpu`, `gpu`, `plaintop`, `sensors`, `system-monitor`) preserved. Live OCS
  API was still serving cached `ver: 0.9`, `file: plaintop-0.9.plasmoid`, `file_ver: 0.9`, MD5
  `5a845e41e10d6bcce66cc6964da2159b` ~1 minute after the update (typical Pling OCS API cache
  lag; tags already include `plaintop` + all 5 user/system tags).

✅ Uploaded & verified 2027-01-02 (sync with GitHub release `v0.13`, commit `5d2ed69`):
- `plaincalendar` `0.8` (`https://store.kde.org/p/2377077/`, MD5
  `0d6b1dfbe6c179dc3118c6956519c42b`, SHA256
  `4d5e90c1f82f1bb1d2b6028f59abf5679d4f7bb0e1e7af498c95ba631465bd3d`): serves
  `plaincalendar-0.8.plasmoid` (`0.29 MB`, file ID `1798876532`, displayed MD5 `0d6b...9c42`) as
  the single active file (`plaincalendar-0.7.plasmoid` archived keeping 34 downloads; `1 files ( 5
  archived ) 1.38 MB`), Details `version: 0.8`, Changelog `0.8` (`Changelogs (4)`, `update_id`
  `125266`), category (`Plasma 6 Calendars`), EN + RU Description, logo, 2 gallery slides
  (`plaincalendar-gallery1.png`, `plaintop-suite.png`), and all 5 user tags (`calendar`, `month`,
  `plaintop`, `text`, `week`) + 8 system tags preserved. Live OCS API was still serving cached
  `version: 0.7`, `downloadname1: plaincalendar-0.7.plasmoid`, `downloadmd5sum1:
  3f8aa5b9a1899e8508ba40974b54faed`, `changed: 2027-01-01T15:52:30+00:00` ~1 minute after upload
  (typical Pling OCS API cache lag).

## Uploading

The store is run by Pling, not by KDE; there is no review before a product goes live.

- **Account:** an opendesktop.org (Pling) account; KDE Identity is not used.
- **Add Product:** https://store.kde.org/product/add.
- **Category matters:** Plasma 6's *Get New Widgets…* reads *Plasma 6 Extensions*
  (`Categories=Plasma 6 Extensions` in `/usr/share/knsrcfiles/plasmoids.knsrc`) — a Plasma 5
  category or *System Monitor 6 Applets* never shows up there.
- **Title:** letters, digits and a few signs only — `plaintop`, `plainspectrum`.
- **Description:** plain text works; BBCode (`[b]`, `[url]`, `[list]`…) is supported.
- **Images:** a logo and gallery pictures; the gallery is shown at 770×540, so a landscape
  picture fits better than the tall widget.
- **An update:** bump `Version` in `metadata.json`, run `--pack`, upload the new file and
  bump the product's version. Plasma offers the update when the store version changes,
  and kpackage refuses to install a `Version` that is not newer.

## plaintop — text system monitor

Published 2026-09-22: https://store.kde.org/p/2372814/

**0.3 — uploaded 2026-09-24.** What's new: three block types — pressure stall information
(PSI) for CPU, memory and I/O; the battery, shown only where one exists; system health —
failed systemd units, errors since boot and the last error lines of the journal. Separators
collapse where a block hides, so no double rules. The description below already says so.
And a small one: in the disks block the root mount is labelled `root` instead of `/` —
beside a bar made of slashes, `/` read as part of the bar.

**0.4 — uploaded 2026-10-04** (06:38 UTC by the store's `changed` field; the listed file's
MD5 equals the Desktop kit's). What's new: thresholds — a bar past its "alert from" turns red,
the model line too by temperature; sparklines after the bars (the "history" parameter);
new blocks — swap, load average, disk I/O, temperatures of any sensors, systemd units,
peripheral batteries (upower), sound (wpctl), git repositories, text and blank lines; the
network block's address, totals and Wi-Fi signal; the CPU's average frequency; podman,
libvirt and the apt, dnf, zypper and flatpak update counts beside pacman; a pending reboot
in system health; every GPU, and none on a machine without one; the clock in 12 or 24 hours;
the bars' width and characters and the separator as settings; a second column; on the
Blocks page the machine's own sensors, interfaces and mount points to pick from, a
duplicate button, a name per block, and the layout as JSON to edit or paste. Fixed: the
model line's "62/0°C" on a one-node machine and the redundant node line there; the GPU's
power on AMD cards, which read "pwr 0W"; sparkline glyphs half a step too high.

**0.5 — uploaded 2026-10-04.** What's new: active lines — a left click runs what a line is
about (a bar opens System Monitor, a disk its folder, a systemd unit its status, a process
asks before it is terminated, the sound line toggles mute, the uptime line locks, logs out,
reboots or powers off after a question, the header opens the settings), a right click lists
every action in a menu framed with characters in the widget's own font; the line under the
pointer gets a frame; a block's lines can be switched off or given a command of your own
with the row's values filled in; while clicks pass through, only the active lines take the
mouse. Settings for the terminal and the editor the actions use, the menu's frame and paper.
Checked on the desktop 2026-10-04; the gallery picture shows the menu.

**0.7 — uploaded 2026-12-18 (sync with GitHub release `v0.7`; `v0.6` was GitHub-only).** What's new:
11 unified visual styles (`plainext`, `glass`, `terminal`, `cyberhud`, `card`, `paper`,
`pill`, `neon`, `minimal`, `retro`, `sidebar`); 25 built-in palettes with one-click
desktop-wide apply across all Plain widgets (with automatic widget reload); 4 Color Modes
(*Manual Palette*, *Adaptive Contrast*, *Wallpaper Palette*, *System Accent*) with per-widget
local wallpaper sampling; redesigned settings pages; auto-growing monitor frame (#2); per-mount
NVMe temperatures, TiB sizes, and active drives in the hardware passport; 12-hour clock 1–12
range fix (#4); command timeouts in `services.sh` and `health.sh`.

**0.8 — uploaded & verified 2026-12-18 (sync with GitHub release `v0.8`, MD5
`c41f88c23c4588e1580638890bbb10f0`, `plaintop-0.7.plasmoid` archived with 17 downloads).** What's new: the Disks block now
automatically discovers all real mounted partitions when *Mount points* is empty (now the
default, deduplicating Btrfs subvolumes by backing device and skipping virtual/boot mounts);
new `disks.sh` wrapper with safe quoting and `size|used|pct|target` parsing so paths with
spaces work cleanly; per-block filtering for multiple/duplicated Disks blocks; trailing-slash
normalization and deduplication (no false *not mounted* or duplicate `root`); per-mount NVMe
temperatures resolved for discovered partitions; live `TextField` saving in *Blocks* settings
so edits are not dropped when clicking Apply/OK without pressing Enter.

**0.9 — 2026-12-18 (sync with GitHub release `v0.9`).** What's new: Plaintop Suite tab in settings with local install detection and Get New Widgets deeplinks (kns://); unified Plaintop Suite metadata for 6/6 local Add Widgets search; sparkline warmup alignment and brighter accent separator rule.

**0.10 — 2027-01-01 (sync with GitHub release `v0.11`).** What's new: Qt 6.8 / Plasma 6.3 QML parser compatibility fix in *Blocks* settings (`["default"]` bracket access instead of `.default`).

- **File:** `dist/plaintop-<version>.plasmoid`
- **Category:** Plasma 6 Extensions → Monitoring
- **License:** GPL-2.0-or-later
- **Source / homepage:** https://github.com/highscrren-dotcom/plaintop
- **Tags:** cpu, gpu, plaintop, sensors, system-monitor (Pling 5-user-tag limit; `monitor` swapped for `plaintop`; system tags auto-assigned)
- **Images:** a square logo of the clock and refreshed 2026-12-18 `plaintop 0.8` gallery
  pictures rendered offscreen from live telemetry in an English session: two-column default
  layout with auto-discovered disks and per-mount NVMe temps (`plaintop-gallery.png`), plus
  a 3-style showcase (`glass · nord`, `terminal · matrix`, `cyberhud · cyberpunk` in
  `plaintop-gallery-styles.png`), plus the unified suite showcase `plaintop-suite.png` (`docs/suite.png`, 1540×1080) appended 2026-12-18. Portrait `docs/screenshot.png` updated for READMEs.

**Summary:** Plaintop Suite: monospace system monitor for Plasma 6, in the spirit of the PlainExt skin for Rainmeter.

**Description:**

```
Plaintop Suite: monospace system monitor for Plasma 6, in the spirit of the PlainExt skin for Rainmeter.

Plaintop Suite — 6 matching Plasma 6 widgets (11 styles, 25 palettes, one-click sync):
• plaintop — system monitor: https://store.kde.org/p/2372814/ (this widget)
• plainspectrum — audio visualizer (needs relay): https://store.kde.org/p/2372815/
• plainplayer — now playing (MPRIS): https://store.kde.org/p/2373633/
• plainweather — weather & forecast: https://store.kde.org/p/2373634/
• plaincalendar — calendar, notes & CalDAV: https://store.kde.org/p/2377077/
• plainprinter — Bambu Lab 3D printer (needs relay): https://store.kde.org/p/2384684/
Tip for Plasma: search "plaintop" in Get New Widgets to see all 6 together, or open the Plaintop Suite tab in widget settings.
Install via repo (./install.sh --all for 5 desktop widgets, --printer for Bambu Lab): https://github.com/highscrren-dotcom/plaintop

A monospace, text-only system monitor for the Plasma 6 desktop, in the spirit of the
PlainExt skin for Rainmeter: clock and date, system, CPU load overall and per NUMA node,
the processor with temperatures and fan speeds, pressure stall information (PSI), top
processes by CPU and by memory, RAM, GPU with VRAM, disks with per-mount NVMe temperature
and TiB sizes, uptime, network, the battery where there is one, docker/podman/libvirt/ollama/
updates, system health — failed systemd units, errors since boot, a pending reboot, the last
journal errors — and a hardware spec sheet showing active drives.

Also on offer: swap, load average, disk I/O, temperatures of any sensors, systemd units,
batteries of wireless devices (upower), the sound device's volume, git repositories, plain text
and blank lines. A bar can turn red past a threshold and draw a sparkline of its recent
values after it, and blocks can go into a second column. The monitor frame grows automatically
to fit enabled blocks.

Part of the plaintop suite: 11 unified visual styles (plainext, glass, terminal, cyberhud,
card, paper, pill, neon, minimal, retro, sidebar), 25 built-in palettes with one-click
desktop-wide apply, and 4 color modes (Manual Palette, Adaptive Contrast, Wallpaper Palette,
System Accent) with per-widget local wallpaper sampling so widgets over bright and dark
regions of the wallpaper stay legible independently.

The blocks, their order and their parameters are set on the Blocks page of the
settings, where the machine's own sensors, interfaces and mount points are offered in
lists, a block can be duplicated and named, and the whole layout can be edited or pasted
as JSON; a block can also be any ksystemstats sensor or any command. Sensors specific to
a machine — fans, NVMe, mounted partitions, the network interface — are found on the machine
itself (or picked in *Blocks → Disks*). Data comes from ksystemstats, the same service as
Plasma's System Monitor.

The interface follows Plasma's language: English, Russian, Ukrainian, German, French,
Spanish, Brazilian Portuguese, Polish, Simplified Chinese, Japanese — all but English and
Russian machine-translated, corrections welcome. The updates line reads pacman and
flatpak; apt, dnf and zypper are read too but not yet tried on those systems.

The lines are active: a left click runs what a line is about — a bar opens System
Monitor, a disk its folder, a process asks before it is terminated, the sound line toggles
mute, the header opens the settings — and a right click lists every action of the line in
a menu framed with characters, in the widget's own font. A block's lines can be switched
off or given a command of your own. Out of the box the widget takes clicks like any other;
General → Mouse lets both buttons through to the desktop everywhere but on the active
lines, and the widget moves and resizes in the desktop's edit mode. Source and details:
https://github.com/highscrren-dotcom/plaintop, devlog: https://t.me/s1dd1_logs

———

Текстовый монитор системы для рабочего стола Plasma 6 в духе скина PlainExt для
Rainmeter: часы и дата, система, загрузка CPU общая и по узлам NUMA, процессор с
температурами и оборотами, данные о простоях (PSI), топ процессов по CPU и памяти, ОЗУ,
GPU с VRAM, диски с температурой NVMe на точку монтирования и размерами в TiB, аптайм,
сеть, батарея, если она есть, docker/podman/libvirt/ollama/обновления, здоровье системы —
упавшие юниты systemd, ошибки с загрузки, ожидающаяся перезагрузка, последние ошибки журнала —
и паспорт железа с активными накопителями.

Семейство Plaintop — 6 единых виджетов Plasma 6 (11 стилей, 25 палитр, синхронизация в один клик):
• plaintop — монитор системы: https://store.kde.org/p/2372814/ (этот виджет)
• plainspectrum — визуализатор звука (нужен релей): https://store.kde.org/p/2372815/
• plainplayer — сейчас играет (MPRIS): https://store.kde.org/p/2373633/
• plainweather — погода и прогноз: https://store.kde.org/p/2373634/
• plaincalendar — календарь, заметки и CalDAV: https://store.kde.org/p/2377077/
• plainprinter — 3D-принтер Bambu Lab (нужен релей): https://store.kde.org/p/2384684/
В окне «Загрузить новые виджеты» в Plasma введите «plaintop», чтобы увидеть все 6 виджетов сразу, либо откройте вкладку «Семейство Plaintop» в настройках виджета.
Установка из репозитория (./install.sh --all для 5 основных виджетов, --printer для Bambu Lab): https://github.com/highscrren-dotcom/plaintop

Ещё есть своп, средняя нагрузка, ввод-вывод дисков, температуры любых датчиков, юниты
systemd, батареи беспроводных устройств (upower), громкость звукового устройства, репозитории git, просто
текст и пустые строки. Полоска может краснеть за порогом и рисовать после себя спарклайн
недавних значений, а блоки — уходить во вторую колонку. Рамка монитора автоматически
подстраивается по высоте под включённые блоки.

Часть семейства plaintop: 11 единых стилей оформления (plainext, glass, terminal, cyberhud,
card, paper, pill, neon, minimal, retro, sidebar), 25 встроенных палитр с применением на весь
стол в один клик и 4 режима цвета (Ручная палитра, Адаптивный контраст, Палитра из обоев,
Системный акцент) с локальной выборкой участка обоев под виджетом, чтобы виджеты на светлой
и тёмной половинах обоев оставались читаемыми независимо.

Набор блоков, порядок и параметры — на странице «Блоки» в настройках: там датчики,
интерфейсы и точки монтирования этой машины предлагаются списками, блок можно
продублировать и назвать, а всю раскладку — править или вставить как JSON; блоком может быть
любой датчик ksystemstats или любая команда. Привязанные к машине датчики — вентиляторы,
NVMe, смонтированные разделы, сетевой интерфейс — находятся на самой машине (или
выбираются вручную в «Блоки → Диски»). Данные берутся у ksystemstats — той
же службы, что у «Системного монитора» Plasma. Интерфейс говорит на языке Plasma: английский,
русский, украинский, немецкий, французский, испанский, португальский (Бразилия), польский,
китайский и японский — всё, кроме английского и русского, переведено машинно, исправления
приветствуются. Строка обновлений читает pacman и flatpak; apt, dnf и zypper тоже
читаются, но на этих системах ещё не опробованы.

Строки активны: левый клик делает то, о чём строка, — полоска открывает «Системный
монитор», диск — свою папку, процесс спрашивает, прежде чем его завершить, строка звука
переключает тишину, заголовок открывает настройки, — а правый клик показывает все действия
строки в меню в рамке из символов, шрифтом виджета. Строки блока можно выключить или дать им
свою команду. Сразу после установки виджет ловит клики, как любой другой; «Общее → Мышь»
пропускает на рабочий стол обе кнопки везде, кроме активных строк, а двигается и меняет
размер виджет в режиме правки рабочего стола. Исходники и подробности:
https://github.com/highscrren-dotcom/plaintop, дневник разработки: https://t.me/s1dd1_logs
```

## plainspectrum — audio visualizer

Published 2026-09-22: https://store.kde.org/p/2372815/

**0.3 — uploaded 2026-09-24.** What's new: the player in the centre of the ring — the
plainplayer view on a new *Player* page, off by default, with the player's own font, width
and colours; on a line it goes along the edge the bars reach last. With *Mouse* on, only
the player's controls row takes clicks, the rest of the widget lets them through. The
description below already says so.

**0.4 — uploaded 2026-10-04** (06:40 UTC; MD5 equal to the Desktop kit's). What's new: a
*Channels* switch on the *Ring* page, on by
default — one spectrum around the whole ring, both channels averaged by the relay; off
keeps cava's stereo frame, which is mirrored about its middle. Needs the relay from this
version (`./install.sh --spectrum`): an older relay ignores the request and serves the
mirrored frame.

**0.6 — 2026-12-18 (sync with GitHub release `v0.7`).** What's new: 11 unified visual styles
(`plainext`, `glass`, `terminal`, `cyberhud`, `card`, `paper`, `pill`, `neon`, `minimal`,
`retro`, `sidebar`), 25 built-in palettes with one-click desktop-wide apply, 4 Color Modes
(*Manual Palette*, *Adaptive Contrast*, *Wallpaper Palette*, *System Accent*) with per-widget
local wallpaper sampling, redesigned settings pages, and fixed up/down/both-ways growth for
segmented blocks and line layout (#6).

**0.7 — 2026-12-18 (sync with GitHub release `v0.9`).** What's new: Plaintop Suite tab in settings with local install detection and Get New Widgets deeplinks (kns://); unified Plaintop Suite metadata so searching plaintop finds all 6 widgets.

- **File:** `dist/plainspectrum-<version>.plasmoid`
- **Category:** Plasma 6 Extensions → Multimedia
- **License:** GPL-2.0-or-later
- **Source / homepage:** https://github.com/highscrren-dotcom/plaintop
- **Tags:** audio, cava, plaintop, spectrum, visualizer (Pling 5-user-tag limit; `-music` swapped for `plaintop`)
- **Images:** the ring while music plays — it dissolves in silence, so a picture needs sound; plus appended `plaintop-suite.png` (`docs/suite.png`, 1540×1080)

**Summary:** Plaintop Suite: audio visualizer for Plasma 6 (ring, arc or line). Needs its local cava relay.

**Description:**

```
Plaintop Suite: audio visualizer for Plasma 6 (ring, arc or line). Needs its local cava relay.

Plaintop Suite — 6 matching Plasma 6 widgets (11 styles, 25 palettes, one-click sync):
• plaintop — system monitor: https://store.kde.org/p/2372814/
• plainspectrum — audio visualizer (needs relay): https://store.kde.org/p/2372815/ (this widget)
• plainplayer — now playing (MPRIS): https://store.kde.org/p/2373633/
• plainweather — weather & forecast: https://store.kde.org/p/2373634/
• plaincalendar — calendar, notes & CalDAV: https://store.kde.org/p/2377077/
• plainprinter — Bambu Lab 3D printer (needs relay): https://store.kde.org/p/2384684/
Tip for Plasma: search "plaintop" in Get New Widgets to see all 6 together, or open the Plaintop Suite tab in widget settings.
Install via repo (./install.sh --all for 5 desktop widgets, --printer for Bambu Lab): https://github.com/highscrren-dotcom/plaintop

plainspectrum — an audio visualizer for the Plasma 6 desktop, in the plain style of the
PlainExt Rainmeter skin: one colour, square ends, no gradients, no glow. It draws the
spectrum of whatever is playing as bars around a ring, along an arc or on a line, right
on the wallpaper.

What you can set (right-click → Configure):
• Shape — ring or line (a ring with a span under 360° is an arc), number of bars, radius,
  span and start angle, bar thickness and gaps, length at silence and at maximum, growth
  outward / inward / both ways (up / down / both ways on a line), mirrored or reversed band
  order, and Channels — one spectrum around the whole ring, or cava's stereo frame, mirrored
  about its middle.
• Appearance — solid bars or a ladder of blocks, rounded ends, colour, a second colour
  for the high frequencies, opacity, a thin guide circle.
• Behaviour — data frames per second and smoothing. In silence the ring dissolves and
  grows back out of itself when the sound returns; while hidden it polls four times a
  second instead of thirty.
• Player — the "now playing" lines of plainplayer in the centre of the ring (along the
  edge on a line): player, artist — title, album, a slash bar with the position, and the
  <<  >  >> controls, in their own font and colours. Off by default; the ring keeps its
  size, and with no player on the bus the centre stays empty.

Part of the plaintop suite: 11 unified visual styles (plainext, glass, terminal, cyberhud,
card, paper, pill, neon, minimal, retro, sidebar), 25 built-in palettes with one-click
desktop-wide apply, and 4 color modes (Manual Palette, Adaptive Contrast, Wallpaper Palette,
System Accent) with per-widget local wallpaper sampling.

Light by design: the bars are ready-made rectangles moved by the scene graph and nothing
is rasterized per frame, so the graphics card stays almost idle. Out of the box the
widget takes clicks like any other; Behaviour → Mouse lets both buttons through to the
desktop — except on the player's controls, when the player is shown: those stay
clickable — and the widget takes the mouse only in the desktop's edit mode — where its
settings are.

⚠️ The widget alone draws nothing. The spectrum is computed by cava in a small relay
service (Python, a systemd user unit) that a widget cannot install by itself:

  git clone https://github.com/highscrren-dotcom/plaintop
  cd plaintop
  ./install.sh --spectrum      (install cava first)

Without the relay the widget says so instead of staying blank. The audio device and the
frequency range are set in ~/.config/plainspectrum/relay.env.

The interface follows Plasma's language — ten languages, all but English and Russian
machine-translated, corrections welcome.

Source, issues, details: https://github.com/highscrren-dotcom/plaintop,
devlog: https://t.me/s1dd1_logs

———

plainspectrum — визуализатор звука для рабочего стола Plasma 6 в простом стиле скина
PlainExt для Rainmeter: один цвет, прямые концы, без градиентов и свечения. Рисует спектр
того, что играет, штрихами по кольцу, по дуге или по линии — прямо на обоях.

Семейство Plaintop — 6 единых виджетов Plasma 6 (11 стилей, 25 палитр, синхронизация в один клик):
• plaintop — монитор системы: https://store.kde.org/p/2372814/
• plainspectrum — визуализатор звука (нужен релей): https://store.kde.org/p/2372815/ (этот виджет)
• plainplayer — сейчас играет (MPRIS): https://store.kde.org/p/2373633/
• plainweather — погода и прогноз: https://store.kde.org/p/2373634/
• plaincalendar — календарь, заметки и CalDAV: https://store.kde.org/p/2377077/
• plainprinter — 3D-принтер Bambu Lab (нужен релей): https://store.kde.org/p/2384684/
В окне «Загрузить новые виджеты» в Plasma введите «plaintop», чтобы увидеть все 6 виджетов сразу, либо откройте вкладку «Семейство Plaintop» в настройках виджета.
Установка из репозитория (./install.sh --all для 5 основных виджетов, --printer для Bambu Lab): https://github.com/highscrren-dotcom/plaintop

Что настраивается (правый клик → Настроить):
• Форма — кольцо или линия (кольцо с охватом меньше 360° — дуга), число штрихов, радиус,
  охват и начальный угол, толщина штрихов и зазоры, длина в тишине и на максимуме, рост
  наружу / внутрь / в обе стороны (у линии — вверх / вниз / в обе стороны), зеркальный или
  обратный порядок полос и «Каналы» — один спектр по всему кольцу или стереокадр cava,
  зеркальный относительно середины.
• Вид — сплошные штрихи или лесенка из блоков, скруглённые концы, цвет, второй цвет для
  высоких частот, непрозрачность, тонкая направляющая окружность.
• Поведение — кадров данных в секунду и сглаживание. В тишине кольцо растворяется и
  вырастает из самого себя, когда звук возвращается; пока оно скрыто, опрос идёт четыре
  раза в секунду вместо тридцати.
• Плеер — строки «сейчас играет» из plainplayer в центре кольца (у линии — вдоль края):
  плеер, исполнитель — название, альбом, полоса из косых с позицией и кнопки <<  >  >>,
  своим шрифтом и цветами. По умолчанию выключен; кольцо размера не меняет, а без плеера
  на шине центр остаётся пустым.

Часть семейства plaintop: 11 единых стилей оформления (plainext, glass, terminal, cyberhud,
card, paper, pill, neon, minimal, retro, sidebar), 25 встроенных палитр с применением на весь
стол в один клик и 4 режима цвета (Ручная палитра, Адаптивный контраст, Палитра из обоев,
Системный акцент) с локальной выборкой участка обоев под виджетом.

Лёгкий по устройству: штрихи — готовые прямоугольники, их двигает граф сцены, покадровой
растеризации нет, и видеокарта почти не нагружается. Сразу после установки виджет ловит
клики, как любой другой; «Поведение → Мышь» пропускает на рабочий стол обе кнопки — кроме
кнопок плеера, когда он показан: они остаются нажимаемыми, — а мышь виджет берёт только в
режиме правки рабочего стола — там же и его настройки.

⚠️ Сам по себе виджет ничего не рисует. Спектр считает cava в маленькой службе-реле
(Python, пользовательский юнит systemd), которую виджет поставить не может:

  git clone https://github.com/highscrren-dotcom/plaintop
  cd plaintop
  ./install.sh --spectrum      (сначала поставьте cava)

Без реле виджет прямо об этом пишет, а не остаётся пустым. Звуковое устройство и диапазон
частот задаются в ~/.config/plainspectrum/relay.env.

Интерфейс говорит на языке Plasma — десять языков, всё, кроме английского и русского,
переведено машинно, исправления приветствуются.

Исходники, вопросы, подробности: https://github.com/highscrren-dotcom/plaintop,
дневник разработки: https://t.me/s1dd1_logs
```

## plainplayer — now playing

Published 2026-09-24: https://store.kde.org/p/2373633/ (category Plasma 6 Multimedia)

**0.3 — 2026-12-18 (sync with GitHub release `v0.7`).** What's new: 11 unified visual styles,
25 built-in palettes with one-click desktop-wide apply, 4 Color Modes (*Manual Palette*,
*Adaptive Contrast*, *Wallpaper Palette*, *System Accent*) with per-widget local wallpaper
sampling, redesigned settings pages, and a live "playing"/"paused" status indicator beside
the controls.

**0.4 — 2026-12-18 (sync with GitHub release `v0.9`).** What's new: Plaintop Suite tab in settings with local install detection and Get New Widgets deeplinks (kns://); unified Plaintop Suite metadata so searching plaintop finds all 6 widgets.

- **File:** `dist/plainplayer-<version>.plasmoid`
- **Category:** Plasma 6 Extensions → Multimedia
- **License:** GPL-2.0-or-later
- **Source / homepage:** https://github.com/highscrren-dotcom/plaintop
- **Tags:** media, mpris, now-playing, plaintop, player (Pling 5-user-tag limit; `-music` swapped for `plaintop`)
- **Images:** the five lines while a track plays — without a player it says "no player",
  so a picture needs music; plus appended `plaintop-suite.png` (`docs/suite.png`, 1540×1080)

**Summary:** Plaintop Suite: now playing widget for Plasma 6 as plain monospace text — track, progress bar and MPRIS controls.

**Description:**

```
Plaintop Suite: now playing widget for Plasma 6 as plain monospace text — track, progress bar and MPRIS controls.

Plaintop Suite — 6 matching Plasma 6 widgets (11 styles, 25 palettes, one-click sync):
• plaintop — system monitor: https://store.kde.org/p/2372814/
• plainspectrum — audio visualizer (needs relay): https://store.kde.org/p/2372815/
• plainplayer — now playing (MPRIS): https://store.kde.org/p/2373633/ (this widget)
• plainweather — weather & forecast: https://store.kde.org/p/2373634/
• plaincalendar — calendar, notes & CalDAV: https://store.kde.org/p/2377077/
• plainprinter — Bambu Lab 3D printer (needs relay): https://store.kde.org/p/2384684/
Tip for Plasma: search "plaintop" in Get New Widgets to see all 6 together, or open the Plaintop Suite tab in widget settings.
Install via repo (./install.sh --all for 5 desktop widgets, --printer for Bambu Lab): https://github.com/highscrren-dotcom/plaintop

plainplayer — "now playing" for the Plasma 6 desktop as plain monospace text, in the
style of the plaintop monitor: no frames, no cover art. Five lines: a header with the
player's name, artist — title, the album, a slash bar with the position and the time,
and the controls <<  >  >> with a live "playing" / "paused" status — text with a mouse area
under each glyph. Previous, play/pause and next work with a click; a control the player
cannot do is dimmed.

It reads MPRIS through the module behind Plasma's own media controller, so whatever
Plasma's controller sees, it sees: VLC, Spotify, a browser. Nothing to install beyond
the widget. The Player setting pins it to one player by name (vlc, spotify,
strawberry); empty means whoever is playing.

Part of the plaintop suite: 11 unified visual styles (plainext, glass, terminal, cyberhud,
card, paper, pill, neon, minimal, retro, sidebar), 25 built-in palettes with one-click
desktop-wide apply, and 4 color modes (Manual Palette, Adaptive Contrast, Wallpaper Palette,
System Accent) with per-widget local wallpaper sampling.

Settings (right-click → Configure): style, palette, color mode, font, size, width in
characters, colours, the album line and the controls row on or off, the player filter. The
Mouse page lets both buttons through to the desktop like the other plaintop widgets — except
on the controls row: <<  >  >> stay clickable, and a click anywhere else on the widget lands
on the desktop. The same lines can be shown in the centre of the plainspectrum ring,
as an option there.

The interface follows Plasma's language — ten languages, all but English and Russian
machine-translated, corrections welcome.

Source, issues, details: https://github.com/highscrren-dotcom/plaintop,
devlog: https://t.me/s1dd1_logs

———

plainplayer — «сейчас играет» для рабочего стола Plasma 6 простым моноширинным текстом,
в стиле монитора plaintop: без рамок и обложек. Пять строк: заголовок с именем плеера,
исполнитель — название, альбом, полоса из косых с позицией и временем и кнопки
<<  >  >> со статусом «играет» / «пауза» — текст с областью мыши под каждым знаком. Назад,
пуск/пауза и вперёд работают по клику; то, чего плеер не умеет, показано приглушённо.

Семейство Plaintop — 6 единых виджетов Plasma 6 (11 стилей, 25 палитр, синхронизация в один клик):
• plaintop — монитор системы: https://store.kde.org/p/2372814/
• plainspectrum — визуализатор звука (нужен релей): https://store.kde.org/p/2372815/
• plainplayer — сейчас играет (MPRIS): https://store.kde.org/p/2373633/ (этот виджет)
• plainweather — погода и прогноз: https://store.kde.org/p/2373634/
• plaincalendar — календарь, заметки и CalDAV: https://store.kde.org/p/2377077/
• plainprinter — 3D-принтер Bambu Lab (нужен релей): https://store.kde.org/p/2384684/
В окне «Загрузить новые виджеты» в Plasma введите «plaintop», чтобы увидеть все 6 виджетов сразу, либо откройте вкладку «Семейство Plaintop» в настройках виджета.
Установка из репозитория (./install.sh --all для 5 основных виджетов, --printer для Bambu Lab): https://github.com/highscrren-dotcom/plaintop

MPRIS он читает через модуль штатного медиаконтроллера Plasma, так что видит всё, что
видит контроллер Plasma: VLC, Spotify, браузер. Ставить сверх виджета ничего не нужно.
Настройка «Плеер» привязывает его к одному плееру по имени (vlc, spotify, strawberry);
пустая — показан тот, кто играет.

Часть семейства plaintop: 11 единых стилей оформления (plainext, glass, terminal, cyberhud,
card, paper, pill, neon, minimal, retro, sidebar), 25 встроенных палитр с применением на весь
стол в один клик и 4 режима цвета (Ручная палитра, Адаптивный контраст, Палитра из обоев,
Системный акцент) с локальной выборкой участка обоев под виджетом.

Настройки (правый клик → Настроить): стиль, палитра, режим цвета, шрифт, кегль, ширина в
знаках, цвета, строка альбома и строка кнопок вкл/выкл, фильтр плеера. Страница «Мышь»
пропускает на стол обе кнопки, как у других виджетов plaintop, — кроме строки кнопок:
<<  >  >> остаются нажимаемыми, а клик в любом другом месте виджета попадает на стол. Те же
строки можно показать в центре кольца plainspectrum — там это настройка.

Интерфейс говорит на языке Plasma — десять языков, всё, кроме английского и русского,
переведено машинно, исправления приветствуются.

Исходники, вопросы, подробности: https://github.com/highscrren-dotcom/plaintop,
дневник разработки: https://t.me/s1dd1_logs
```

## plainweather — weather

Published 2026-09-24: https://store.kde.org/p/2373634/ (category Plasma 6 Weather)

**0.3 — 2026-12-18 (sync with GitHub release `v0.7`).** What's new: 11 unified visual styles,
25 built-in palettes with one-click desktop-wide apply, 4 Color Modes (*Manual Palette*,
*Adaptive Contrast*, *Wallpaper Palette*, *System Accent*) with per-widget local wallpaper
sampling, and redesigned settings pages.

**0.4 — 2026-12-18 (sync with GitHub release `v0.9`).** What's new: Plaintop Suite tab in settings with local install detection and Get New Widgets deeplinks (kns://); unified Plaintop Suite metadata so searching plaintop finds all 6 widgets.

- **File:** `dist/plainweather-<version>.plasmoid`
- **Category:** Plasma 6 Weather (as set on the store page)
- **License:** GPL-2.0-or-later
- **Source / homepage:** https://github.com/highscrren-dotcom/plaintop
- **Tags:** forecast, plaintop, text, weather, weatherapi (Pling 5-user-tag limit; `plaintop` added alongside the 4 existing tags)
- **Images:** the header, the current line and three forecast rows — needs a location set
  or guessed, and a network; plus appended `plaintop-suite.png` (`docs/suite.png`, 1540×1080)

**Summary:** Plaintop Suite: weather widget for Plasma 6 as plain monospace text — current conditions, ASCII sky icon and forecast.

**Description:**

```
Plaintop Suite: weather widget for Plasma 6 as plain monospace text — current conditions, ASCII sky icon and forecast.

Plaintop Suite — 6 matching Plasma 6 widgets (11 styles, 25 palettes, one-click sync):
• plaintop — system monitor: https://store.kde.org/p/2372814/
• plainspectrum — audio visualizer (needs relay): https://store.kde.org/p/2372815/
• plainplayer — now playing (MPRIS): https://store.kde.org/p/2373633/
• plainweather — weather & forecast: https://store.kde.org/p/2373634/ (this widget)
• plaincalendar — calendar, notes & CalDAV: https://store.kde.org/p/2377077/
• plainprinter — Bambu Lab 3D printer (needs relay): https://store.kde.org/p/2384684/
Tip for Plasma: search "plaintop" in Get New Widgets to see all 6 together, or open the Plaintop Suite tab in widget settings.
Install via repo (./install.sh --all for 5 desktop widgets, --printer for Bambu Lab): https://github.com/highscrren-dotcom/plaintop

plainweather — the weather for the Plasma 6 desktop as plain monospace text, in the
style of the plaintop monitor: no frames, no graphics. A header with the place, the
current conditions — temperature, a word for the sky, what it feels like, wind and
humidity — and one row per forecast day, 0 to 7, with the low, the high, the sky and
the chance of rain. Left of those, the current sky as a picture made of characters in
the widget's own font — sun, cloud, rain, snow, fog, lightning; it can be turned off.

The data comes from one of four sources, chosen in the settings: Open-Meteo (the
default) and MET Norway need no key; WeatherAPI.com and Visual Crossing take a free key
from your own account, pasted into the widget. The widget asks the source itself over
https, every 15 minutes (30 for Visual Crossing), one request — no service of its own,
nothing to install beyond the widget, and it needs network access to that source's host;
if one host is unreachable from your network, switch the source. The last answer is kept,
so the widget draws at once after a shell restart and stays through an outage, marked
"offline"; a key the source refuses is marked "bad key". The place: search a city on the
Location page (a click stores it) or type "latitude, longitude"; until one is set, the
widget guesses the city from the time zone and says so in the header. It never asks a
geolocation service where you are. Units follow the locale (°F and mph in the US) or are
chosen by hand.

Part of the plaintop suite: 11 unified visual styles (plainext, glass, terminal, cyberhud,
card, paper, pill, neon, minimal, retro, sidebar), 25 built-in palettes with one-click
desktop-wide apply, and 4 color modes (Manual Palette, Adaptive Contrast, Wallpaper Palette,
System Accent) with per-widget local wallpaper sampling.

Every source's terms ask for attribution — the last line of the widget names the source
in use, on by default: Weather data by Open-Meteo.com (free for non-commercial use, CC BY
4.0); Weather data from MET Norway (CC BY 4.0); Powered by WeatherAPI.com; Weather data
provided by Visual Crossing.

Right-click → Configure: style, palette, color mode, font, size, width, colours; source
and key, location, units, days, the attribution line; the Mouse page lets both buttons
through to the desktop like the other plaintop widgets. The interface follows Plasma's
language — ten languages, all but English and Russian machine-translated, corrections
welcome.

Source, issues, details: https://github.com/highscrren-dotcom/plaintop,
devlog: https://t.me/s1dd1_logs

———

plainweather — погода для рабочего стола Plasma 6 простым моноширинным текстом, в стиле
монитора plaintop: без рамок и графики. Заголовок с местом, текущие условия —
температура, слово про небо, «ощущается», ветер и влажность — и по строке на день
прогноза, от 0 до 7: минимум, максимум, небо и вероятность осадков. Слева от строк —
текущее небо картинкой из символов шрифта самого виджета: солнце, облако, дождь, снег,
туман, молния; её можно выключить.

Семейство Plaintop — 6 единых виджетов Plasma 6 (11 стилей, 25 палитр, синхронизация в один клик):
• plaintop — монитор системы: https://store.kde.org/p/2372814/
• plainspectrum — визуализатор звука (нужен релей): https://store.kde.org/p/2372815/
• plainplayer — сейчас играет (MPRIS): https://store.kde.org/p/2373633/
• plainweather — погода и прогноз: https://store.kde.org/p/2373634/ (этот виджет)
• plaincalendar — календарь, заметки и CalDAV: https://store.kde.org/p/2377077/
• plainprinter — 3D-принтер Bambu Lab (нужен релей): https://store.kde.org/p/2384684/
В окне «Загрузить новые виджеты» в Plasma введите «plaintop», чтобы увидеть все 6 виджетов сразу, либо откройте вкладку «Семейство Plaintop» в настройках виджета.
Установка из репозитория (./install.sh --all для 5 основных виджетов, --printer для Bambu Lab): https://github.com/highscrren-dotcom/plaintop

Данные — из одного из четырёх источников, выбранного в настройках: Open-Meteo (по
умолчанию) и MET Norway без ключа; WeatherAPI.com и Visual Crossing — с бесплатным ключом
из вашей учётной записи, вписанным в виджет. Виджет сам запрашивает источник по https раз
в 15 минут (у Visual Crossing — раз в 30), одним запросом — своей службы нет, ставить
сверх виджета ничего не нужно, нужен лишь доступ по сети к хосту этого источника; если
один хост из вашей сети недостижим, переключите источник. Последний ответ хранится, так
что после перезапуска оболочки виджет рисуется сразу и переживает обрыв сети с пометкой
«офлайн»; ключ, который источник отверг, помечается «неверный ключ». Место: поиск города
на странице «Место» (клик сохраняет) или введённые «широта, долгота»; пока оно не задано,
виджет угадывает город по часовому поясу и говорит об этом в заголовке. Где вы
находитесь, у служб геолокации он не спрашивает. Единицы — по локали (в США °F и mph)
или вручную.

Часть семейства plaintop: 11 единых стилей оформления (plainext, glass, terminal, cyberhud,
card, paper, pill, neon, minimal, retro, sidebar), 25 встроенных палитр с применением на весь
стол в один клик и 4 режима цвета (Ручная палитра, Адаптивный контраст, Палитра из обоев,
Системный акцент) с локальной выборкой участка обоев под виджетом.

Условия каждого источника просят указывать его — последняя строка виджета называет тот,
что используется, включена по умолчанию: «Данные о погоде: Open-Meteo.com» (бесплатно
для некоммерческого использования, CC BY 4.0); «Данные о погоде: MET Norway» (CC BY 4.0);
«При поддержке WeatherAPI.com»; «Данные о погоде: Visual Crossing».

Правый клик → Настроить: стиль, палитра, режим цвета, шрифт, кегль, ширина, цвета; источник
и ключ, место, единицы, дни, строка источника; страница «Мышь» пропускает на стол обе
кнопки, как у других виджетов plaintop. Интерфейс говорит на языке Plasma — десять языков,
всё, кроме английского и русского, переведено машинно, исправления приветствуются.

Исходники, вопросы, подробности: https://github.com/highscrren-dotcom/plaintop,
дневник разработки: https://t.me/s1dd1_logs
```

## plaincalendar — calendar

Published 2026-10-04: https://store.kde.org/p/2377077/ (category Plasma 6 Extensions → Date and Time);
0.1 listed at 06:43 UTC, MD5 equal to the Desktop kit's.

**0.2 — not uploaded yet.** What's new: notes by day and calendars. A day with an entry
takes its own colour; a click on it (the cell is framed under the pointer) opens a sticker
framed with characters, with the day's events and tasks from the accounts and a note of
yours; the next entries are printed under the months. Notes are iCalendar files, or go to
an account's calendar. Accounts on a new page, any number: Yandex and iCloud (CalDAV, app
password), Google (CalDAV, OAuth login once), any CalDAV server, read-only ICS links. The
description below says so; Yandex was tried end to end, the others not yet.

**0.3 — uploaded 2026-10-04.** What's new: reminders. Under the note the sticker has a time
field and a "remind" row — none, minutes or an hour before a timed note, or at a set hour
of an all-day one; typing "14:30 Dentist" or "!Buy milk" into the note does the same; both are VALARMs, so the account's phone rings too. The accounts'
events ring by their own alarms. A due alarm opens a sheet by the day's cell with snooze,
an hour, tomorrow, done, and "task done" for tasks; missed ones come one by one. Optional
system notification and a sound — five plain tones of its own or a file of yours. As many notes a day as you like, each with its own reminder.
A missed reminder stays at the top of the upcoming lines in red until you answer it; a click
opens it again; an event leaves those lines once it is over.
Holidays: Plasma's own 170 regions (the choice shared with the clock's calendar), days off in
the weekends' colour, other holidays and optional world days in a colour of their own, named
in the sticker.
Checked on the desktop 2026-10-04, Yandex included.

**0.5 — 2026-12-18 (sync with GitHub release `v0.7`).** What's new: 11 unified visual styles,
25 built-in palettes with one-click desktop-wide apply, 4 Color Modes (*Manual Palette*,
*Adaptive Contrast*, *Wallpaper Palette*, *System Accent*) with per-widget local wallpaper
sampling, and redesigned settings pages.

**0.6 — 2026-12-18 (sync with GitHub release `v0.9`).** What's new: Plaintop Suite tab in settings with local install detection and Get New Widgets deeplinks (kns://); unified Plaintop Suite metadata so searching plaintop finds all 6 widgets.

**0.7 — 2027-01-01 (sync with GitHub release `v0.11`).** What's new: Qt 6.8 / Plasma 6.3 QML parser compatibility fix in `Holidays.qml` (quoted `"public"` object keys, fixes Debian 13 / Plasma 6.3.6 load error #9).

**0.8 — 2027-01-01 (sync with GitHub release `v0.13`).** What's new: made `org.kde.i18n.localeData` an optional lazy `Qt.createQmlObject` probe in `configHolidays.qml` (falls back to KHolidays' built-in region names when `qml6-module-org-kde-i18n-localedata` is not installed, fixing the Holidays settings tab on Debian 13 / Plasma 6.3.6, #10).

- **File:** `dist/plaincalendar-<version>.plasmoid`
- **Category:** Plasma 6 Calendars (as set on the store page)
- **License:** GPL-2.0-or-later
- **Source / homepage:** https://github.com/highscrren-dotcom/plaintop
- **Tags:** calendar, month, plaintop, text, week (Pling 5-user-tag limit; `numbers` swapped for `plaintop`)
- **Images:** three months one under another, the week numbers, a weekend in red, today
  in brackets — needs no data, any machine renders it. Rendered 2026-10-04: a logo (the
  October block) and a gallery picture (three months), English locale, stock colours; plus appended `plaintop-suite.png` (`docs/suite.png`, 1540×1080)

**Summary:** Plaintop Suite: wall calendar for Plasma 6 as plain monospace text — 1 or 3 months, notes, reminders, CalDAV and holidays.

**Description:**

```
Plaintop Suite: wall calendar for Plasma 6 as plain monospace text — 1 or 3 months, notes, reminders, CalDAV and holidays.

Plaintop Suite — 6 matching Plasma 6 widgets (11 styles, 25 palettes, one-click sync):
• plaintop — system monitor: https://store.kde.org/p/2372814/
• plainspectrum — audio visualizer (needs relay): https://store.kde.org/p/2372815/
• plainplayer — now playing (MPRIS): https://store.kde.org/p/2373633/
• plainweather — weather & forecast: https://store.kde.org/p/2373634/
• plaincalendar — calendar, notes & CalDAV: https://store.kde.org/p/2377077/ (this widget)
• plainprinter — Bambu Lab 3D printer (needs relay): https://store.kde.org/p/2384684/
Tip for Plasma: search "plaintop" in Get New Widgets to see all 6 together, or open the Plaintop Suite tab in widget settings.
Install via repo (./install.sh --all for 5 desktop widgets, --printer for Bambu Lab): https://github.com/highscrren-dotcom/plaintop

plaincalendar — a wall calendar for the Plasma 6 desktop as plain monospace text, in the
style of the plaintop monitor: no frames, no graphics. The month's name and year, a row
of weekday names, the days in seven columns with the ISO week number in front of every
row — one month, or three one under another, the previous, the current and the next, as
a quarterly calendar on an office wall. Weekends in their own colour, today in brackets
in another. The names, the first day of the week and the weekend come from your locale;
the first day can be forced to Monday or Sunday, and the empty cells can show the
neighbouring months' days.

Notes and calendars: a click on a day opens a sticker by the cell — a sheet framed with
characters with the day's events and tasks and your notes, as many as you like; a day with an entry takes
its own colour, and the next entries are listed under the months. Notes are iCalendar
files on your disk, or go to an account's calendar. Accounts, any number: Yandex and iCloud
over CalDAV with an app password, Google over CalDAV with a one-time OAuth login, any CalDAV
server, read-only ICS links; passwords stay in a file only you can read. Yandex has been
tried end to end, the others not yet — reports welcome. The notes run a small helper in
Python 3 (the standard library only) from the widget's package; without notes the calendar
fetches nothing.

Reminders: under a note the sticker has a time field and a "remind" row — none, ten
minutes or an hour before a timed note, or at 09:00 for an all-day one. When one is due a
small sheet in the same frame opens by the day: in 10 minutes, in an hour, tomorrow at
09:00, done. A reminder you miss stays at the top of the list under the months, in red,
until you answer it. A reminder is a VALARM in the note, so the account's calendar keeps it
and a phone synced to it can ring too. Optionally a system notification and a sound — five
plain tones of the widget's own, or a file of yours.

Holidays: Plasma's own list of 170 countries and regions, named in your language — tick as
many as you like, with a search; the chosen ones are listed above (the choice is shared with
the calendar of Plasma's clock). A day off takes the weekends' colour;
with "every holiday" the other days of the plans take a colour of their own, and so can the
best known world days of the UN and UNESCO. The sticker names them.

Part of the plaintop suite: 11 unified visual styles (plainext, glass, terminal, cyberhud,
card, paper, pill, neon, minimal, retro, sidebar), 25 built-in palettes with one-click
desktop-wide apply, and 4 color modes (Manual Palette, Adaptive Contrast, Wallpaper Palette,
System Accent) with per-widget local wallpaper sampling.

Right-click → Configure: style, palette, color mode, months (one or three), week numbers,
the first day of the week, the weekends' colour, the neighbouring months; font, size, cell
width, the colours; the Notes page — on or off, where a note goes, how often accounts are
read, the sticker's frame and paper; the Holidays page; the Accounts page; the Mouse page
lets clicks through to the desktop everywhere but on the days, like the other plaintop
widgets. The default font is JetBrainsMono Nerd Font Mono; any monospace font works. The
interface follows Plasma's language — ten languages, all but English and Russian
machine-translated, corrections welcome.

Source, issues, details: https://github.com/highscrren-dotcom/plaintop,
devlog: https://t.me/s1dd1_logs

———

plaincalendar — настенный календарь для рабочего стола Plasma 6 простым моноширинным
текстом, в стиле монитора plaintop: без рамок и графики. Название месяца и год, строка
дней недели, дни в семь столбцов с номером недели по ISO перед каждой строкой — один
месяц либо три столбиком, прошлый, текущий и следующий, как квартальный календарь на
стене кабинета. Выходные своим цветом, сегодняшний день в скобках другим. Названия,
первый день недели и выходные берутся из вашей локали; первый день можно принудительно
сделать понедельником или воскресеньем, а в пустых ячейках показать дни соседних
месяцев.

Семейство Plaintop — 6 единых виджетов Plasma 6 (11 стилей, 25 палитр, синхронизация в один клик):
• plaintop — монитор системы: https://store.kde.org/p/2372814/
• plainspectrum — визуализатор звука (нужен релей): https://store.kde.org/p/2372815/
• plainplayer — сейчас играет (MPRIS): https://store.kde.org/p/2373633/
• plainweather — погода и прогноз: https://store.kde.org/p/2373634/
• plaincalendar — календарь, заметки и CalDAV: https://store.kde.org/p/2377077/ (этот виджет)
• plainprinter — 3D-принтер Bambu Lab (нужен релей): https://store.kde.org/p/2384684/
В окне «Загрузить новые виджеты» в Plasma введите «plaintop», чтобы увидеть все 6 виджетов сразу, либо откройте вкладку «Семейство Plaintop» в настройках виджета.
Установка из репозитория (./install.sh --all для 5 основных виджетов, --printer для Bambu Lab): https://github.com/highscrren-dotcom/plaintop

Заметки и календари: клик по дню открывает стикер у ячейки — лист в рамке из символов с
событиями и задачами дня и вашими заметками, сколько угодно; день с записью красится своим цветом, а
ближайшие записи перечислены под месяцами. Заметки — файлы iCalendar на вашем диске или
записи в календаре аккаунта. Аккаунтов сколько угодно: Яндекс и iCloud по CalDAV с паролем
приложения, Google по CalDAV с однократным входом OAuth, любой сервер CalDAV, ссылки ICS на
чтение; пароли лежат в файле, который читаете только вы. Яндекс проверен полностью,
остальные пока нет — сообщения приветствуются. Заметки запускают небольшой помощник на
Python 3 (только стандартная библиотека) из пакета виджета; без заметок календарь ничего не
запрашивает.

Напоминания: под заметкой в стикере поле времени и строка «напомнить» — нет, за десять
минут или за час до заметки со временем, или в 09:00 для заметки на весь день. Когда
подходит время, у дня открывается маленький лист в той же рамке: через 10 минут, через час,
завтра в 09:00, готово. Пропущенное остаётся красным наверху списка под месяцами, пока на
него не ответить. Напоминание — это VALARM в заметке, так что календарь аккаунта его
хранит, и синхронизированный с ним телефон тоже может позвонить. По желанию — системное
уведомление и звук: пять простых сигналов самого виджета или свой файл.

Праздники: собственный список Plasma из 170 стран и регионов, названия на вашем языке —
отметьте сколько угодно, есть поиск; выбранные перечислены сверху (выбор общий с календарём
часов Plasma). Выходной красится цветом выходных; с «всеми праздниками»
остальные дни из планов получают свой цвет, как и самые известные мировые дни ООН и ЮНЕСКО.
Стикер их называет.

Часть семейства plaintop: 11 единых стилей оформления (plainext, glass, terminal, cyberhud,
card, paper, pill, neon, minimal, retro, sidebar), 25 встроенных палитр с применением на весь
стол в один клик и 4 режима цвета (Ручная палитра, Адаптивный контраст, Палитра из обоев,
Системный акцент) с локальной выборкой участка обоев под виджетом.

Правый клик → Настроить: стиль, палитра, режим цвета, месяцы (один или три), номера недель,
первый день недели, цвет выходных, соседние месяцы; шрифт, кегль, ширина ячейки, цвета;
страница «Заметки» — включить или выключить, куда писать заметку, как часто читать аккаунты,
рамка и бумага стикера; страница «Праздники»; страница «Аккаунты»; страница «Мышь» пропускает
клики на стол везде, кроме дней, как у других виджетов plaintop. Шрифт по умолчанию —
JetBrainsMono Nerd Font Mono; подойдёт любой моноширинный. Интерфейс говорит на языке
Plasma — десять языков, всё, кроме английского и русского, переведено машинно,
исправления приветствуются.

Исходники, вопросы, подробности: https://github.com/highscrren-dotcom/plaintop,
дневник разработки: https://t.me/s1dd1_logs
```

## plainprinter — Bambu Lab 3D printer monitor

Created 2026-12-18: https://store.kde.org/p/2384684/ (category Plasma 6 Extensions → Monitoring)

**0.2 — 2026-12-18 (sync with GitHub release `v0.9`).** What's new: Plaintop Suite tab in settings with local install detection and Get New Widgets deeplinks (kns://); unified Plaintop Suite metadata so searching plaintop finds all 6 widgets.

**0.3 — 2026-12-30 (sync with GitHub release `v0.10`).** What's new: Validated opt-in LAN + Developer Mode printer controls (read-only by default, zero raw G-code): pause/resume/stop, chamber light, print speed, nozzle/bed temperatures within per-model hardware limits, cooling/aux/chamber fans, and AMS 2 Pro drying start/stop; new `ControlSheet.qml` with 2-step confirmation for stop, heating, and drying; relay WAN bind guard, report-based confirmation, double-click cooldown dedup (409), and `--test-write-light` diagnostic smoke test.

- **File:** `dist/plainprinter-<version>.plasmoid`
- **Category:** Plasma 6 Extensions → Monitoring
- **License:** GPL-2.0-or-later
- **Source / homepage:** https://github.com/highscrren-dotcom/plaintop
- **Tags:** 3d-printer, ams, bambu-lab, mqtt, plaintop (Pling 5-user-tag limit; `monitor` swapped for `plaintop`; system tags are managed by Pling)
- **Images:** rendered offscreen 2026-12-18 from `PrinterView.qml` with synthetic P1S + AMS 2 Pro telemetry: `dist/store/plainprinter-logo.png` (512×512), refreshed 2026-12-30 `dist/store/plainprinter-gallery.png` (1540×1080, interactive LAN + Dev Mode controls shown), and `dist/store/plaintop-suite.png` (`docs/suite.png`, 1540×1080)

**Summary:** Plaintop Suite: Bambu Lab 3D printer monitor for Plasma 6 (read-only by default, optional validated LAN + Dev Mode controls). Needs its local relay.

**Description:**

```
Plaintop Suite: Bambu Lab 3D printer monitor for Plasma 6 (read-only by default, optional validated LAN + Dev Mode controls). Needs its local relay.

Plaintop Suite — 6 matching Plasma 6 widgets (11 styles, 25 palettes, one-click sync):
• plaintop — system monitor: https://store.kde.org/p/2372814/
• plainspectrum — audio visualizer (needs relay): https://store.kde.org/p/2372815/
• plainplayer — now playing (MPRIS): https://store.kde.org/p/2373633/
• plainweather — weather & forecast: https://store.kde.org/p/2373634/
• plaincalendar — calendar, notes & CalDAV: https://store.kde.org/p/2377077/
• plainprinter — Bambu Lab 3D printer (needs relay): https://store.kde.org/p/2384684/ (this widget)
Tip for Plasma: search "plaintop" in Get New Widgets to see all 6 together, or open the Plaintop Suite tab in widget settings.
Install via repo (./install.sh --all for 5 desktop widgets, --printer for Bambu Lab): https://github.com/highscrren-dotcom/plaintop

plainprinter — a Bambu Lab 3D printer monitor for the Plasma 6 desktop as plain monospace text, in the spirit of plaintop. Read-only by default; works with Bambu Lab model profiles (X1/X1C/X1E/P1P/P1S/A1/A1 mini/H2D) over your local network: job state and progress bar, layer count, ETA, active stage, nozzle / bed / chamber (where supported) temperatures, scaled cooling / aux / chamber fans, Wi-Fi signal, and clickable HMS and print error links opening the official Bambu Lab error wiki (e.bambulab.com). Tested on P1S (01.11.00.00, Cloud Mode).

When an AMS or AMS 2 Pro is reported, an AMS section appears automatically with slot colors, filament types, remaining percentages, humidity, chamber temperature, and drying timer. Collapsible on-demand [cam] live snapshot (port 6000 / RTSPS, idle shutdown) and [mod] plate_1.png model preview (implicit FTPS port 990 with bounded disk cache) keep idle usage minimal.

Optional validated controls (LAN Only + Developer Mode only; strictly read-only until enabled): pause/resume/stop, chamber light toggle, print speed (Silent / Standard / Sport / Ludicrous), nozzle and bed temperatures within per-model hardware limits, cooling/aux/chamber fan speeds, and AMS 2 Pro drying start/stop. There is zero raw G-code input. Stop, nozzle/bed heating, and AMS drying require 2-step confirmation in ControlSheet.qml; the relay enforces a WAN bind guard, report-based confirmation, and double-click cooldown deduplication (HTTP 409).

Part of the plaintop suite: 11 unified visual styles (plainext, glass, terminal, cyberhud, card, paper, pill, neon, minimal, retro, sidebar), 25 built-in palettes with one-click desktop-wide apply, and 4 color modes (Manual Palette, Adaptive Contrast, Wallpaper Palette, System Accent) with per-widget local wallpaper sampling. Out of the box the widget takes clicks normally; the Mouse setting lets clicks pass through to the desktop everywhere except interactive controls ([cam], [mod], speed/light/job/temp/fan/AMS drying controls, HMS/error links, and [Configure]).

The interface follows Plasma's language: English, Russian, Ukrainian, German, French, Spanish, Brazilian Portuguese, Polish, Simplified Chinese, Japanese — all but English and Russian machine-translated, corrections welcome.

⚠️ The widget alone cannot talk to the printer over MQTTS/FTPS. It reads a small pure-stdlib local HTTP relay (127.0.0.1:8789, Python 3, systemd user unit) that a widget cannot install by itself:

  git clone https://github.com/highscrren-dotcom/plaintop
  cd plaintop
  ./install.sh --printer

Connection setup (optional SSDP discovery, IP, serial, access code) is available right in the widget's settings GUI — credentials stay in ~/.config/plainprinter/relay.env with mode 0600 and are never exposed in logs or HTTP responses.

Source, issues, details: https://github.com/highscrren-dotcom/plaintop,
devlog: https://t.me/s1dd1_logs

———

plainprinter — монитор 3D-принтера Bambu Lab (только чтение по умолчанию) для рабочего стола Plasma 6 простым моноширинным текстом в стиле plaintop. Поддерживает профили моделей Bambu Lab (X1/X1C/X1E/P1P/P1S/A1/A1 mini/H2D) в локальной сети: статус и полоса прогресса печати, слои, ETA, текущая стадия, температуры сопла / стола / камеры (если есть у модели), скорости вентиляторов (cooling / aux / chamber), сигнал Wi-Fi и кликабельные ссылки HMS и ошибок печати на официальную вики Bambu Lab (e.bambulab.com). Проверено на P1S (01.11.00.00, Cloud Mode).

Семейство Plaintop — 6 единых виджетов Plasma 6 (11 стилей, 25 палитр, синхронизация в один клик):
• plaintop — монитор системы: https://store.kde.org/p/2372814/
• plainspectrum — визуализатор звука (нужен релей): https://store.kde.org/p/2372815/
• plainplayer — сейчас играет (MPRIS): https://store.kde.org/p/2373633/
• plainweather — погода и прогноз: https://store.kde.org/p/2373634/
• plaincalendar — календарь, заметки и CalDAV: https://store.kde.org/p/2377077/
• plainprinter — 3D-принтер Bambu Lab (нужен релей): https://store.kde.org/p/2384684/ (этот виджет)
В окне «Загрузить новые виджеты» в Plasma введите «plaintop», чтобы увидеть все 6 виджетов сразу, либо откройте вкладку «Семейство Plaintop» в настройках виджета.
Установка из репозитория (./install.sh --all для 5 основных виджетов, --printer для Bambu Lab): https://github.com/highscrren-dotcom/plaintop

При наличии AMS или AMS 2 Pro автоматически появляется секция AMS с цветами катушек, типом и остатком пластика, влажностью, температурой и таймером сушки. Сворачиваемые по запросу превью [cam] (камера на порту 6000 / RTSPS с автоотключением в простое) и [mod] (модель plate_1.png по FTPS 990 с ограниченным дисковым кэшем) не тратят ресурсы в фоне.

Опциональное управление с валидацией (только LAN Only + Developer Mode; по умолчанию виджет строго в режиме только чтения): пауза/возобновление/стоп печати, свет камеры, скорость (Silent / Standard / Sport / Ludicrous), температуры сопла и стола в аппаратных пределах модели, вентиляторы (cooling / aux / chamber) и запуск/остановка сушки AMS 2 Pro. Произвольного ввода G-code нет. Стоп, нагрев сопла/стола и сушка AMS требуют двухшагового подтверждения в ControlSheet.qml; релей блокирует не-LAN привязку (WAN bind guard), подтверждает команды по телеметрии и защищает от двойного клика (HTTP 409).

Часть семейства plaintop: 11 единых стилей оформления (plainext, glass, terminal, cyberhud, card, paper, pill, neon, minimal, retro, sidebar), 25 встроенных палитр с применением на весь стол в один клик и 4 режима цвета (Ручная палитра, Адаптивный контраст, Палитра из обоев, Системный акцент) с локальной выборкой участка обоев под виджетом. Сразу после установки виджет принимает клики как обычно; настройка «Мышь» пропускает клики на рабочий стол везде, кроме интерактивных элементов ([cam], [mod], управление скоростью/светом/задачей/температурой/вентиляторами/сушкой AMS, ссылки HMS/ошибок и [Configure]).

Интерфейс говорит на языке Plasma: английский, русский, украинский, немецкий, французский, испанский, португальский (Бразилия), польский, китайский и японский — всё, кроме английского и русского, переведено машинно, исправления приветствуются.

⚠️ Сам по себе виджет не подключается к принтеру по MQTTS/FTPS. Данные отдаёт небольшая локальная служба-реле (127.0.0.1:8789, Python 3 без сторонних библиотек, пользовательский юнит systemd), которую виджет не может установить сам:

  git clone https://github.com/highscrren-dotcom/plaintop
  cd plaintop
  ./install.sh --printer

Настроить подключение (IP, серийный номер, код доступа, опциональный поиск по SSDP) можно прямо из настроек виджета — секреты хранятся в ~/.config/plainprinter/relay.env с правами 0600 и никогда не попадают в логи или HTTP-ответы.

Исходники, вопросы, подробности: https://github.com/highscrren-dotcom/plaintop,
дневник разработки: https://t.me/s1dd1_logs
```
