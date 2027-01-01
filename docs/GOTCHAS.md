# Gotchas: a desktop widget under KDE Plasma 6 / KWin Wayland

English · [Русский](GOTCHAS.ru.md)

Collected while setting the widget up on s1dPC on 2026-09-20. Everything is confirmed by
running it on a live system — nothing here comes "from the docs" or "from memory".

Two parts: conky first (the initial implementation), then the plasmoid (the target one).

## Start here: fifteen rules

The ones a session trips over first; each links to its section with the evidence.

1. QML in plasmashell cannot read files or fetch file://: data comes through the executable engine or an imported .js. → [Reading files from QML inside plasmashell is forbidden](#reading-files-from-qml-inside-plasmashell-is-forbidden)
2. The applet's size is Layout.* on the root and must be a constant, or the widget jumps to the corner. → [The applet size is set by Layout.* on the root — and only as a constant](#the-applet-size-is-set-by-layout-on-the-root--and-only-as-a-constant)
3. The shell's wrapper keeps the left button; disable it or mask it — the widget cannot let clicks through from inside. → [The applet's wrapper takes the left button — and can be told to let go](#the-applets-wrapper-takes-the-left-button--and-can-be-told-to-let-go)
4. containmentMask on a PlasmoidItem goes through a Binding by name; written declaratively it does not compile. → ["PlasmoidItem.containmentMask" is not available in org.kde.plasma.plasmoid 255.255](#plasmoiditemcontainmentmask-is-not-available-in-orgkdeplasmaplasmoid-255255)
5. Under a partial mask every Text is PlainText: the default textFormat accepts the left button and arms edit mode. → [A Text with the default textFormat accepts the left button](#a-text-with-the-default-textformat-accepts-the-left-button)
6. SensorDataModel drops ids it cannot resolve; read columns by their id, never by position. → [SensorDataModel silently drops ids it cannot resolve](#sensordatamodel-silently-drops-ids-it-cannot-resolve)
7. Qt logs go to journald when stderr is not a terminal: QT_FORCE_STDERR_LOGGING=1 for any probe. → [Qt logs go to journald, not to stderr](#qt-logs-go-to-journald-not-to-stderr)
8. /usr/bin/qml, qmllint and qmltestrunner are Qt 5; the Qt 6 ones live in /usr/lib/qt6/bin/. → [/usr/bin/qmllint is the Qt 5 one too — as are qml and qmltestrunner](#usrbinqmllint-is-the-qt-5-one-too--as-are-qml-and-qmltestrunner)
9. qmllint's exit code 0 proves nothing: load every file with Qt.createComponent() and read its status. → [Two properties of one name fail the component — qmllint only warns](#two-properties-of-one-name-fail-the-component--qmllint-only-warns)
10. A PlasmaCore.Dialog's default property is mainItem: a Timer or TextMetrics at its root fails the component. → [A PlasmaCore.Dialog takes what sits at its root as mainItem](#a-plasmacoredialog-takes-what-sits-at-its-root-as-mainitem)
11. Qt 6.11's engine has no trimEnd, replaceAll, at, flat, fromEntries — a regular expression instead. → [Qt 6.11's QML engine lacks the newer string and array methods](#qt-611s-qml-engine-lacks-the-newer-string-and-array-methods)
12. Whatever the executable engine runs is on a command line, readable by every user: secrets go through QtCore.Settings. → [Whatever goes through the executable engine is on a command line](#whatever-goes-through-the-executable-engine-is-on-a-command-line)
13. setsid does not leave the shell's cgroup; a program that must outlive a restart goes through systemd-run --user --scope. → [setsid does not take a process out of the shell's cgroup — a restart kills it](#setsid-does-not-take-a-process-out-of-the-shells-cgroup--a-restart-kills-it)
14. Reassigning a var map rebuilds everything that reads it: mutate in place, rebuild on one tick. → [Reassigning a var map from many handlers rebuilds everything that reads it](#reassigning-a-var-map-from-many-handlers-rebuilds-everything-that-reads-it)
15. A string literal broken across source lines reaches the catalog cut in half: one line with \n. → [A string literal broken across source lines reaches the catalog cut in half](#a-string-literal-broken-across-source-lines-reaches-the-catalog-cut-in-half)

## Contents by topic

**The mouse and click-through**

- [The applet's wrapper takes the left button — and can be told to let go](#the-applets-wrapper-takes-the-left-button--and-can-be-told-to-let-go)
- ["PlasmoidItem.containmentMask" is not available in org.kde.plasma.plasmoid 255.255](#plasmoiditemcontainmentmask-is-not-available-in-orgkdeplasmaplasmoid-255255)
- [A partial containmentMask on the wrapper: the buttons take the mouse, the rest lets it through](#a-partial-containmentmask-on-the-wrapper-the-buttons-take-the-mouse-the-rest-lets-it-through)
- [A Text with the default textFormat accepts the left button](#a-text-with-the-default-textformat-accepts-the-left-button)
- [containmentMask coordinates: only the mask's x/y count](#containmentmask-coordinates-only-the-masks-xy-count)
- [On the stand, edit mode reorders the containers](#on-the-stand-edit-mode-reorders-the-containers)
- [A plain window can: Qt.WindowTransparentForInput works under KWin Wayland](#a-plain-window-can-qtwindowtransparentforinput-works-under-kwin-wayland)

**Size, placement, text rendering, dialogs**

- [The applet size is set by Layout.* on the root — and only as a constant](#the-applet-size-is-set-by-layout-on-the-root--and-only-as-a-constant)
- [The applet position cannot be pinned programmatically](#the-applet-position-cannot-be-pinned-programmatically)
- [An animated transform costs more than the data it animates](#an-animated-transform-costs-more-than-the-data-it-animates)
- [FontMetrics.height is not the height of a NativeRendering line](#fontmetricsheight-is-not-the-height-of-a-nativerendering-line)
- [At 3 px, Text.QtRendering blurs the dots — and the software backend hides the difference](#at-3-px-textqtrendering-blurs-the-dots--and-the-software-backend-hides-the-difference)
- [lineHeightMode: FixedHeight below the natural line: implicitHeight is one line too tall](#lineheightmode-fixedheight-below-the-natural-line-implicitheight-is-one-line-too-tall)
- [The natural line of a 3 px NativeRendering Text is 4 px](#the-natural-line-of-a-3-px-nativerendering-text-is-4-px)
- [A framed line drawn as one Text paints its sides in the line's colour](#a-framed-line-drawn-as-one-text-paints-its-sides-in-the-lines-colour)
- [A PlasmaCore.Dialog can keep its sheet's first size](#a-plasmacoredialog-can-keep-its-sheets-first-size)
- [A PlasmaCore.Dialog takes what sits at its root as mainItem](#a-plasmacoredialog-takes-what-sits-at-its-root-as-mainitem)
- [A ListView in a Kirigami.FormLayout comes out zero pixels high](#a-listview-in-a-kirigamiformlayout-comes-out-zero-pixels-high)

**The QML engine and its traps**

- [Reading files from QML inside plasmashell is forbidden](#reading-files-from-qml-inside-plasmashell-is-forbidden)
- [plasmashell keeps the package's QML in a cache](#plasmashell-keeps-the-packages-qml-in-a-cache)
- [Scripting plasmashell is not full QML](#scripting-plasmashell-is-not-full-qml)
- [http://127.0.0.1 is allowed, file:// is not](#http127001-is-allowed-file-is-not)
- [left and right are FINAL on every Item](#left-and-right-are-final-on-every-item)
- [A list reaches a Repeater delegate as a variant list, not a JS array](#a-list-reaches-a-repeater-delegate-as-a-variant-list-not-a-js-array)
- [Reassigning a var map from many handlers rebuilds everything that reads it](#reassigning-a-var-map-from-many-handlers-rebuilds-everything-that-reads-it)
- [A Repeater fed a JS array recreates every delegate when the array changes](#a-repeater-fed-a-js-array-recreates-every-delegate-when-the-array-changes)
- [The QML font has no families in Qt 6.11](#the-qml-font-has-no-families-in-qt-611)
- [Qt's XMLHttpRequest has no timeout](#qts-xmlhttprequest-has-no-timeout)
- [new Date("YYYY-MM-DD") is UTC midnight](#new-dateyyyy-mm-dd-is-utc-midnight)
- [QML's JavaScript has no time zones: toLocaleString ignores timeZone](#qmls-javascript-has-no-time-zones-tolocalestring-ignores-timezone)
- [A change handler sees derived bindings before they update](#a-change-handler-sees-derived-bindings-before-they-update)
- [QML's Locale counts months from 0 and Sunday as 0](#qmls-locale-counts-months-from-0-and-sunday-as-0)
- [Two properties of one name fail the component — qmllint only warns](#two-properties-of-one-name-fail-the-component--qmllint-only-warns)
- [Qt 6.11's QML engine lacks the newer string and array methods](#qt-611s-qml-engine-lacks-the-newer-string-and-array-methods)
- [An id inside a Repeater delegate is out of reach — and the delegate may be rebuilt](#an-id-inside-a-repeater-delegate-is-out-of-reach--and-the-delegate-may-be-rebuilt)
- [Qt.btoa encodes its string as UTF-8 itself — the browser idiom encodes it twice](#qtbtoa-encodes-its-string-as-utf-8-itself--the-browser-idiom-encodes-it-twice)
- [A C++ model's rows from QML: neither roleNames() nor roleForName() is callable](#a-c-models-rows-from-qml-neither-rolenames-nor-roleforname-is-callable)
- [Kirigami's FormLayout complains when a Repeater rebuilds its children](#kirigamis-formlayout-complains-when-a-repeater-rebuilds-its-children)
- [A string literal broken across source lines reaches the catalog cut in half](#a-string-literal-broken-across-source-lines-reaches-the-catalog-cut-in-half)
- [A bare qml host has no i18nc](#a-bare-qml-host-has-no-i18nc)

**Sensors and the data side**

- [There is no systemmonitor engine in Plasma 6](#there-is-no-systemmonitor-engine-in-plasma-6)
- [Sensors do not answer instantly](#sensors-do-not-answer-instantly)
- [Ready-made formatting breaks monospace columns](#ready-made-formatting-breaks-monospace-columns)
- [ksysguard model roles are addressed by name](#ksysguard-model-roles-are-addressed-by-name)
- [SensorDataModel silently drops ids it cannot resolve](#sensordatamodel-silently-drops-ids-it-cannot-resolve)
- [cpu/all/coreCount is not cpu/all/cpuCount](#cpuallcorecount-is-not-cpuallcpucount)
- [Chip names rot exactly like hwmon indexes](#chip-names-rot-exactly-like-hwmon-indexes)
- [The sensor tree also contains regex templates](#the-sensor-tree-also-contains-regex-templates)
- [Network interfaces come out of the tree in hash order](#network-interfaces-come-out-of-the-tree-in-hash-order)
- [Inside a Sensors.Sensor, a bare name is the sensor's own property](#inside-a-sensorssensor-a-bare-name-is-the-sensors-own-property)
- [A child's CPU time is not in the parent's own](#a-childs-cpu-time-is-not-in-the-parents-own)
- [ProcessDataModel reads all of /proc every 2 s, whatever else is set](#processdatamodel-reads-all-of-proc-every-2-s-whatever-else-is-set)
- [The ksystemstats power plugin lists every Solid::Battery — mice and headsets included](#the-ksystemstats-power-plugin-lists-every-solidbattery--mice-and-headsets-included)
- [The sensor tree lists a childless power group, and does not list pressure](#the-sensor-tree-lists-a-childless-power-group-and-does-not-list-pressure)
- [The services source runs whether its block is shown or not — the new sources are gated](#the-services-source-runs-whether-its-block-is-shown-or-not--the-new-sources-are-gated)
- [barRow labels are three characters](#barrow-labels-are-three-characters)

**Processes, systemd, the tools**

- [systemd silences plasmashell after frequent restarts](#systemd-silences-plasmashell-after-frequent-restarts)
- [Qt logs go to journald, not to stderr](#qt-logs-go-to-journald-not-to-stderr)
- [setsid does not take a process out of the shell's cgroup — a restart kills it](#setsid-does-not-take-a-process-out-of-the-shells-cgroup--a-restart-kills-it)
- [Whatever goes through the executable engine is on a command line](#whatever-goes-through-the-executable-engine-is-on-a-command-line)
- [Importing a package's Python script writes __pycache__ into the package](#importing-a-packages-python-script-writes-__pycache__-into-the-package)
- [A status check that compares with the install-time copy passes after every edit](#a-status-check-that-compares-with-the-install-time-copy-passes-after-every-edit)
- [plasmawindowed runs one instance: a second launch exits 0 and says nothing](#plasmawindowed-runs-one-instance-a-second-launch-exits-0-and-says-nothing)
- [/usr/bin/qmltestrunner is the Qt 5 one](#usrbinqmltestrunner-is-the-qt-5-one)
- [/usr/bin/qmllint is the Qt 5 one too — as are qml and qmltestrunner](#usrbinqmllint-is-the-qt-5-one-too--as-are-qml-and-qmltestrunner)

**Translations**

- [xgettext marks ki18n placeholders as JavaScript format](#xgettext-marks-ki18n-placeholders-as-javascript-format)
- [KDE's Formats win over LANG and LC_ALL](#kdes-formats-win-over-lang-and-lc_all)
- [A locale that is not generated silently turns every translation off](#a-locale-that-is-not-generated-silently-turns-every-translation-off)
- [msginit for zh_CN leaves Plural-Forms: nplurals=INTEGER](#msginit-for-zh_cn-leaves-plural-forms-npluralsinteger)
- [A bare i18n() in a shared file follows the host's domain](#a-bare-i18n-in-a-shared-file-follows-the-hosts-domain)
- [po/extract.py reads only files git knows](#poextractpy-reads-only-files-git-knows)
- [Country names in the interface's language: org.kde.i18n.localeData, with two traps](#country-names-in-the-interfaces-language-orgkdei18nlocaledata-with-two-traps)

**The weather sources**

- [MET Norway answers 403 to the default User-Agent](#met-norway-answers-403-to-the-default-user-agent)
- [A 304 has no body — never JSON.parse it](#a-304-has-no-body--never-jsonparse-it)
- [Visual Crossing answers fifteen days when no dates are named — and bills them](#visual-crossing-answers-fifteen-days-when-no-dates-are-named--and-bills-them)
- ["offline" in the weather header may be the network, not the widget — and the source is a setting](#offline-in-the-weather-header-may-be-the-network-not-the-widget--and-the-source-is-a-setting)
- [A 304 is not "nothing changed" for a forecast cut at the request hour](#a-304-is-not-nothing-changed-for-a-forecast-cut-at-the-request-hour)

**cava and the relay**

- [cava computes through silence unless sleep_timer is set](#cava-computes-through-silence-unless-sleep_timer-is-set)
- [cava's stereo frame is a mirror: the left channel backwards, then the right](#cavas-stereo-frame-is-a-mirror-the-left-channel-backwards-then-the-right)
- [cava reads noise_reduction from [smoothing] only](#cava-reads-noise_reduction-from-smoothing-only)
- [At boot the relay can start before PipeWire — and one bad line used to kill it](#at-boot-the-relay-can-start-before-pipewire--and-one-bad-line-used-to-kill-it)
- [A pid file does not know about the autostart](#a-pid-file-does-not-know-about-the-autostart)

**The calendar and KHolidays**

- [KHolidays' QML module lists the regions and gives no holidays; the calendar plugin does](#kholidays-qml-module-lists-the-regions-and-gives-no-holidays-the-calendar-plugin-does)
- [The holiday regions are one file for the whole shell](#the-holiday-regions-are-one-file-for-the-whole-shell)
- [KHolidays' plans are Qt resources, readable only where file reads are allowed](#kholidays-plans-are-qt-resources-readable-only-where-file-reads-are-allowed)

**The Windows port**

- [QML refuses a method or a property named with a capital letter — Object.prototype resolves it on a QObject wrapper](#qml-refuses-a-method-or-a-property-named-with-a-capital-letter--objectprototype-resolves-it-on-a-qobject-wrapper)
- [A QObject wrapper's extra JavaScript properties: refused on QML-made objects, lost from a ListModel's rows at the next collection](#a-qobject-wrappers-extra-javascript-properties-refused-on-qml-made-objects-lost-from-a-listmodels-rows-at-the-next-collection)
- [A ListModel takes no child objects](#a-listmodel-takes-no-child-objects)
- [lconvert puts msgctxt into Qt's disambiguation, and drops the plural forms unless told the language](#lconvert-puts-msgctxt-into-qts-disambiguation-and-drops-the-plural-forms-unless-told-the-language)
- [Qt 6.10's QML parser refuses a reserved word after a dot; 6.11 takes it](#qt-610s-qml-parser-refuses-a-reserved-word-after-a-dot-611-takes-it)
- [qmltestrunner passes no arguments to the QML it runs](#qmltestrunner-passes-no-arguments-to-the-qml-it-runs)
- [The qml tool needs --transparent for a transparent window and -a widget for a tray icon](#the-qml-tool-needs---transparent-for-a-transparent-window-and--a-widget-for-a-tray-icon)
- [A QML-declared enum reads unscoped, like a C++ Q_ENUM](#a-qml-declared-enum-reads-unscoped-like-a-c-q_enum)
- [pkill by pattern kills the shell that typed it](#pkill-by-pattern-kills-the-shell-that-typed-it)
- [A frozen module's __file__ is not where it was in the tree: the first zip looked for C:\spectrum\relay.py](#a-frozen-modules-__file__-is-not-where-it-was-in-the-tree-the-first-zip-looked-for-cspectrumrelaypy)
- [On Windows "monospace" is no font family: Qt draws Segoe UI, and the columns wander](#on-windows-monospace-is-no-font-family-qt-draws-segoe-ui-and-the-columns-wander)
- [lscpu's threads per core is wrong for a hybrid CPU: CPU(s) is the count](#lscpus-threads-per-core-is-wrong-for-a-hybrid-cpu-cpus-is-the-count)
- [A DragHandler in an item above a MouseArea swallows the press; on the ancestor it lets the click through and takes the drag](#a-draghandler-in-an-item-above-a-mousearea-swallows-the-press-on-the-ancestor-it-lets-the-click-through-and-takes-the-drag)
- [The loopback of the default output hears silence while the music plays elsewhere](#the-loopback-of-the-default-output-hears-silence-while-the-music-plays-elsewhere)
- [The GPU counters list the software adapter too, and three sources have three orders: the LUID is the key](#the-gpu-counters-list-the-software-adapter-too-and-three-sources-have-three-orders-the-luid-is-the-key)
- [A bare qml window's requests stayed offline on a corporate network; the service fetches for it](#a-bare-qml-windows-requests-stayed-offline-on-a-corporate-network-the-service-fetches-for-it)
- [psutil's process walk opens every process: 1.5 s for 370 of them behind a security agent](#psutils-process-walk-opens-every-process-15-s-for-370-of-them-behind-a-security-agent)
- [NtQuerySystemInformation's `ImageName.Buffer` points into the buffer you passed](#ntquerysysteminformations-imagenamebuffer-points-into-the-buffer-you-passed)
- [psutil's network calls are the priciest thing left in a second](#psutils-network-calls-are-the-priciest-thing-left-in-a-second)
- [A QML property bound in a component cannot be set from outside; the one-process shell destroys instead](#a-qml-property-bound-in-a-component-cannot-be-set-from-outside-the-one-process-shell-destroys-instead)
- [The `qml` tool loads one translation file, so one engine needs one catalog](#the-qml-tool-loads-one-translation-file-so-one-engine-needs-one-catalog)
- [The monitor's seconds come out of step because the lines are rebuilt on a timer, not on the second](#the-monitors-seconds-come-out-of-step-because-the-lines-are-rebuilt-on-a-timer-not-on-the-second)
- [A rate read once at startup makes its own setting a lie](#a-rate-read-once-at-startup-makes-its-own-setting-a-lie)
- [The visualizer's smoothing animation is the whole cost of the ring](#the-visualizers-smoothing-animation-is-the-whole-cost-of-the-ring)
- [A missing loopback library is what a silent spectrum is](#a-missing-loopback-library-is-what-a-silent-spectrum-is)
- [On a managed network a proxy may answer 503 to 127.0.0.1 — for Python and curl, not for Qt](#on-a-managed-network-a-proxy-may-answer-503-to-127001--for-python-and-curl-not-for-qt)
- [polib rewrites a whole catalog, and re-encodes what was in it](#polib-rewrites-a-whole-catalog-and-re-encodes-what-was-in-it)

**conky (archive)**

- [Conky works under Wayland](#conky-works-under-wayland)
- [Window type: normal only](#window-type-normal-only)
- [Click-through: conky has NO setting of its own](#click-through-conky-has-no-setting-of-its-own)
- [Who starts conky — many paths, and you cannot block them all](#who-starts-conky--many-paths-and-you-cannot-block-them-all)
- [Small things that cost time](#small-things-that-cost-time)
- [Traps in the scripts themselves](#traps-in-the-scripts-themselves)

# Part I. conky (archive)

The conky implementation left the tree on 2026-10-05 (decision 9 executed; the branch
`archive/2026-10-05-conky-window-hosts` keeps it). Its lessons stay.

## Conky works under Wayland

The common claim "Conky does not work under Wayland" is wrong for KDE. It runs through
XWayland (`Xwayland :0 -rootless`, which KWin starts automatically) and behaves normally.

⚠️ The real limits are not where people usually look for them — see below.

## Window type: `normal` only

| Type | Window is created | Transparency |
|---|---|---|
| `normal` | yes | **yes** |
| `desktop` | yes, the property is set correctly | **no — a black rectangle** |
| `override` | yes | no (the man page says so: "semi-transparent backgrounds do not work") |

With `desktop`, KWin stops compositing the window. Verified: an opaque black backing
appears around the text.

The combination that works:
```lua
own_window_type = 'normal',
own_window_hints = 'undecorated,below,sticky,skip_taskbar,skip_pager',
own_window_colour = '#00000000',
```

⚠️ `own_window_transparent` and `own_window_argb_value` are deprecated in conky 1.24,
`own_window_argb_visual` is removed. Transparency comes only from `own_window_colour`.
Almost every older guide on the web is written against the removed keys.

## Click-through: conky has NO setting of its own

The config has six `own_window_*` keys in total, and none of them makes the window
transparent to the mouse. Xshape is compiled into the build ("Xshape extension (click
through)" in `conky --version`), but it is not exposed.

The fix is to give the window an **empty input region** from the outside, through the
X Shape extension (`conky/clickthrough.py`, needs `python-xlib`).

Check the result by reading it back, not by eye:
```
Bounding (what gets drawn): 440x748
Input    (what catches the mouse): 0 rectangles   ← clicks pass through
```

⚠️ **Checking with `xdotool mousemove` is pointless.** Wayland blocks synthetic mouse
motion: the cursor does not move, `getmouselocation` returns the window under its real
position, and the test silently reports the wrong thing. A false "it works" is easy here.

## Who starts conky — many paths, and you cannot block them all

Symptom: after a reboot the screen shows a foreign conky, or ours but catching clicks.

The sources found, all real:
1. **`ksmserver`** — the KDE session manager saves conky (it registers over XSMP) and
   starts it at login. Fixed by `excludeApps` in `ksmserverrc`.
2. **KWin plus the packaged desktop file** — KWin keeps its OWN session
   (`~/.config/session/kwin_saved at previous logout_`), matches `resourceClass=Conky`
   against the packaged `/usr/share/applications/conky.desktop`, and starts **that one**
   (`Exec=conky --daemonize --pause=1`) with the default config.
3. **KWin from the saved command** — starts our command directly, bypassing the launch script.

**The point this section exists for: do not enumerate the launchers.** There are more of
them than it seems, and each one surfaces only after another reboot. Instead, make the
operation idempotent: start conditionally, apply the wanted state **always**.

What covers it (the layers are independent on purpose):
- `own_window_class = 'conky-plainext'` — breaks the match against the packaged desktop file;
- `~/.local/share/applications/conky.desktop` with `Hidden=true` — shadows the system file,
  since the user directory comes first in `XDG_DATA_DIRS`;
- `start.sh` kills foreign instances and applies click-through no matter who started conky.

⚠️ Keep `excludeApps` in step with `own_window_class`: after the class changes, the old
value stops matching and the exclusion silently turns off.

## Small things that cost time

- **`pkill -f 'conky -c'` kills your own shell** — the pattern matches the shell's own
  command line. Use `pkill -x conky` only.
- **`bat cache --build` does not pick up the theme on the first run** — a second run is
  needed. Check with `bat --list-themes | grep tokyo`.
- **Address sensors by chip NAME** (`coretemp-isa-0000`, `nct6779-isa-0a20`), not by
  `hwmon` index — the indexes drift between reboots.
- **`${if_mounted}` does not save you from the `statfs` error**: conky registers file
  objects before it evaluates the condition, so an unmounted path logs the error once.
  Harmless.
- **Lua 5.4 forbids assigning to a loop variable** — `for v in ... do v = tonumber(v)`
  fails with `attempt to assign to const variable`.
- **Cleaning configs with a keyword filter is dangerous.** Deleting every line containing
  `conky` from `ksmserverrc` also removed `excludeApps=conky` — that is, it disabled the
  protection added one line earlier. Order: clean first, write after.

## Traps in the scripts themselves

- **`set -o pipefail` and `grep -q` lie together.** `fc-list | grep -q 'font'` returns an
  error even when the font is there: `grep -q` exits on the first match, `fc-list` catches
  `SIGPIPE`, and with `pipefail` the whole pipeline counts as failed. The check silently
  reports "not found". Fixed by dropping the pipeline — here via `fc-match -f '%{family}'`.

# Part II. the plasmoid

## Reading files from QML inside plasmashell is forbidden

`XMLHttpRequest` to `file:///proc/stat` does not work: Qt answers "Using GET on a local
file is disabled by default. Set `QML_XHR_ALLOW_FILE_READ` to 1". The variable is set on
the process of **the whole shell**, so it loosens file access for any QML inside it, and it
requires a re-login. Verified: the plasmashell journal gets a warning on every tick, and
the data is zero.

⚠️ Hence decision 2 in `DECISIONS.md`: data comes from ksystemstats by subscription instead
of being read out of `/proc` by hand.

## plasmashell keeps the package's QML in a cache

Reinstalling the package is not enough. Recreating the applet on the desktop is not enough
either. Verified with markers in `Component.onCompleted`: the new code did not run after
`kpackagetool6 --upgrade`, nor after `remove()` + `addWidget()`; the marker appeared only
after `systemctl --user restart plasma-plasmashell.service`.

That is why `./install.sh --plasmoid` restarts the shell itself — otherwise an edit
silently never arrives, and the time goes into hunting a QML bug that does not exist.

📝 Place markers for such checks with `console.warn`: it definitely shows up in the journal.

## Scripting plasmashell is not full QML

`org.kde.PlasmaShell.evaluateScript` has **no `Qt` object**: `Qt.rect(...)` fails with
`ReferenceError: Qt is not defined`. Assigning a plain JS object `{x, y, width, height}`
to `widget.geometry` passes silently and **changes nothing**.

Position and size are set only through the creation arguments:

```js
desktops()[0].addWidget("org.s1dd1.plaintop", 48, 44, 440, 815)
```

The size is snapped to the grid in the process: 440x815 becomes 448x816.

## There is no `systemmonitor` engine in Plasma 6

The data engine directory is `/usr/lib/qt6/plugins/plasma5support/dataengine/`, and
`systemmonitor` is missing from it: there are `executable`, `time`, `powermanagement`,
`soliddevice` and the weather ones. All monitoring moved to ksystemstats
(`org.kde.ksysguard.sensors`).

## Sensors do not answer instantly

The `ksystemstats` daemon starts on the first subscription, and for 1–1.5 s the sensor
stays in the "loading" state (`status: 1`). At startup, draw a dash: a zero at that moment
is a falsehood, not a value.

📝 Measured in a separate QML engine of the same Qt version, not inside the shell.

## Ready-made formatting breaks monospace columns

`formattedValue` and `Formatter` insert an invisible U+200B before "%", U+2009 before "°C",
and U+00A0 in the thousands separator. In text whose columns rely on an equal character
width, it shows immediately. Take the raw `value` and format it yourself.

📝 Verified in the same place — the separate engine; the format was not re-checked inside
the shell, because the ready-made formatting is not used at all.

## The applet size is set by `Layout.*` on the root — and only as a constant

The containment does not ask for `implicitWidth/Height` inside `fullRepresentation`: it takes
the size from `Layout.minimum*`/`Layout.preferred*` **on the root `PlasmoidItem`**.

⚠️ And the hint must be constant. While it was computed from the text height, the containment
rebuilt the layout on every change in the number of lines — and lines arrive as the data
comes in (disks after 10 s, services after 15 s). Every rebuild reset the widget into the
0,0 corner. Verified many times over.

## The applet position cannot be pinned programmatically

Tried, all confirmed by running it:

| Attempt | Result |
|---|---|
| `addWidget(type, x, y, w, h)` | coordinates ignored |
| `widget.geometry = {x, y, …}` in scripting | passes silently, changes nothing |
| `Qt.rect(...)` in the same place | `ReferenceError: Qt is not defined` |
| Writing `ItemGeometries` into the config while the shell is running | overwritten by the shell itself |
| The same with the shell stopped | **plasmashell still puts the applet at 0,0** |

That is why the gap from the edge is drawn **inside** the widget (the *Left padding* /
*Top padding* settings), not by the applet's coordinates: this way it
holds no matter where the containment put the applet, and it survives a shell restart.

## systemd silences plasmashell after frequent restarts

While debugging QML the shell restarts on every edit, and after a few in a row systemd
answers "start request repeated too quickly" — the desktop is left without a panel. Fixed
by `systemctl --user reset-failed plasma-plasmashell.service` and another `start`. A pause
between restarts is needed; `install.sh --plasmoid` does one.

## Qt logs go to journald, not to stderr

`console.warn` from QML is not visible in the terminal — the message goes to the journal.
That is not a plasmashell trait: on this Arch-based system any Qt program logs to journald
as soon as stderr is not a terminal, so a pipe or a redirect into a file gets nothing at
all, while `journalctl --user` has the messages. `QT_FORCE_STDERR_LOGGING=1` brings them
back — for `qml6`, and for `qmltestrunner` in a script; without it the code looks like it
never runs at all.

## ksysguard model roles are addressed by name

Role numbers differ between models: `Value` is 265 in `SensorDataModel` and 256 in
`ProcessDataModel`. Hardcoding the numbers is not an option, and guessing is not needed
either: the enum is available in QML as `Sensors.SensorDataModel.Value` and
`Proc.ProcessDataModel.Value`.

⚠️ For `KSortFilterProxyModel`, sorting is set with `sortRoleName: "Value"`;
with `sortRole` the component does not build at all.

## `http://127.0.0.1` is allowed, `file://` is not

The XHR ban applies to local files only. A request to a local HTTP server from inside
`plasmashell` works: verified with a probe in the installed widget, which logged
`status=200` and a full response body. So a block that needs data no sensor provides can
get it from a small local service instead of a compiled plugin.

⚠️ The price is in the polling, not the drawing. Measured on s1dPC: a 120-tick ring drawn
from scene items costs 3.9% of one core at 30 updates/s, while polling the same data over
HTTP at 45/s and parsing the JSON costs 6.3% on its own. Rate and payload size matter more
than the shape.

## An animated transform costs more than the data it animates

The same ring, same data: 3.9% of one core standing still at 30 fps, 12.3% spinning at
60 fps, 26.4% when drawn on a `Canvas` instead of scene items. If motion is not in the
data, it is not worth its price.

## The applet's wrapper takes the left button — and can be told to let go

`enabled: false` on the full representation hands over the **right** button only: the
desktop's context menu (and an icon's menu) opens through the widget, a left click never
reaches the desktop. It is not the applet that keeps it. plasmashell wraps every desktop
applet in an `AppletContainer` — the QML `BasicAppletContainer` over the C++
`ItemContainer` (`plasma-workspace/components/containmentlayoutmanager/itemcontainer.cpp`);
the applet is that container's `contentItem` and its direct child. Three calls in the
constructor decide everything:

```cpp
setFiltersChildMouseEvents(true);         // sees a press before the applet does
setAcceptedMouseButtons(Qt::LeftButton);  // wants the left button only — that is why the right one passes
setKeepMouseGrab(true);                   // and does not let it be taken away
```

`ItemContainer::mousePressEvent` ends in `event->accept()` for every `editModeCondition`
except `Manual`, which returns early — and even that keeps the press, because Qt accepts a
mouse event *before* delivering it (`qquickdeliveryagent.cpp`,
`deliverMatchingPointsToItem`: `pointerEvent->accept();` right before
`QCoreApplication::sendEvent`). One level down, `AppletsLayout::mousePressEvent` does
`event->setAccepted(false)` unless some container is in edit mode, so a press the container
does not take goes on to the folder view and the containment. The wrapper is the whole
problem.

Four attempts, all executed, all failed on the left button — with the line that beat each:

| Attempt | Outcome | The line |
|---|---|---|
| `enabled: false` on the full representation | right button passes through, left does not | `setAcceptedMouseButtons(Qt::LeftButton)`: the container never wanted the right one, and it filters the left one before the child sees it |
| `locked = true` through plasmashell scripting | the property is read-only in Plasma 6; it stays `false` | nothing reached the container at all |
| `immutability=2` on the containment | applied and survived a restart, left button still caught | the desktop containment sets `editModeCondition: Plasmoid.immutable ? Locked : AfterPressAndHold`, and `Locked` still runs down to `event->accept()` |
| `immutability=2` on the containment **and** every applet | the condition should become `Manual`, and the left button is still caught | `ItemContainer::editModeCondition()` answers `Locked` whenever the layout is locked; and `Manual` would be pre-accepted by Qt anyway |

The way out is in Qt's target list, not in Plasma's flags. `eventTargets` skips a child
that is `!isVisible() || !isEnabled() || culled` — a disabled item and its whole subtree
are never mouse targets, for either button. From the applet's QML the container is
`root.parent`, and `enabled` is a public, writable property of every `QQuickItem`:

```qml
readonly property bool shellEditMode: (Plasmoid.containment && Plasmoid.containment.corona)
    ? Plasmoid.containment.corona.editMode : false

Binding {
    target: root.parent
    property: "enabled"
    value: !root.cfg.clickThrough || root.shellEditMode
    when: root.parent !== null && ("editModeCondition" in root.parent)
}
```

`Plasmoid.containment → .corona → .editMode` are public `Q_PROPERTY`s of libplasma
(`applet.h`, `containment.h`, `corona.h`), so the widget sees the shell's edit mode and
gives the wrapper back for exactly that time — in edit mode the wrapper is enabled again
(verified over DBus), so the shell's own move, resize and configure handles apply.
The `when` guard binds only when the parent has an `editModeCondition`, that is an
`ItemContainer`, and so stays out of `plasmawindowed` and the previews. The representation
keeps its own `enabled: !root.cfg.clickThrough`, so that in edit mode the wrapper, not the
widget, takes the mouse.

⚠️ While clicks go through, the widget cannot be right-clicked either. Its settings are
reached through the desktop's edit mode, or with `./install.sh --clicks-off`.

⚠️ Disabling the wrapper is the way only for a widget with nothing to click — the monitor
and the weather. Where buttons must keep working — the player, and the visualizer with the
player in its ring — the wrapper stays enabled and gets a `containmentMask` over the
buttons instead: *A partial `containmentMask` on the wrapper* below (decision 11).

Verified in two steps:

- **A stand**, `tests/passthrough.qml`: a QtTest file importing the installed
  `org.kde.plasma.private.containmentlayoutmanager` — the same compiled classes plasmashell
  uses — with an `AppletsLayout`, two `ItemContainer`s over counting `MouseArea`s and one
  more `MouseArea` beneath for the desktop. `./install.sh --check-passthrough` runs it
  offscreen (`QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen
  /usr/lib/qt6/bin/qmltestrunner -input tests/passthrough.qml`): 10 of 10 passed in about
  a second — 11 of 11 since `test_09` for the right button, below, and 17 tests since the
  partial mask of decision 11 (`test_10`–`test_17`; 19 of 19 with init and cleanup,
  2026-09-23). It reproduces the old
  behaviour (left swallowed, right passes), shows that `Locked` and `Manual` still swallow, that `enabled = false` on the
  container passes both buttons on to the desktop and to an applet beneath, that
  re-enabling restores the capture, and that no press-and-hold edit mode starts while
  disabled.
- **The real desktop** (Plasma 6.7.5, Qt 6.11.2): a throwaway counting applet, two
  instances side by side, one plain and one with the binding — the parent printed as
  `BasicAppletContainer_QMLTYPE_85_QML_105`. Real mouse clicks: the plain one counted 30
  presses, the pass-through one 0, and the clicks landed on the desktop. Toggling
  `editMode` of `org.kde.PlasmaShell` over DBus re-enabled the wrapper; leaving edit mode
  disabled it again.

### The right button needs one thing more: the desktop finds the applet by geometry

With only the wrapper disabled, a right-click over the widget still opened the **widget's**
menu. The desktop does not deliver that press to the applet, it looks the applet up:
`ContainmentItem::mousePressEvent` (libplasma,
`src/plasmaquick/plasmoid/containmentitem.cpp`, under the comment "FIXME: very inefficient
appletAt() implementation") loops over every `PlasmoidItem` and takes the first with

```cpp
ai->isVisible() && ai->contains(ai->mapFromItem(this, event->position()))
```

— `enabled` is never looked at, so a disabled applet is still "there" for the context
menu. What `QQuickItem::contains()` does look at is the item's `containmentMask`
(qtdeclarative, `qquickitem.cpp`: with a `QQuickItem` as the mask,
`return quickMask->contains(point - quickMask->position())`). An empty 0×0 `Item` as the
mask makes `contains()` answer "no", and the desktop shows its own menu, as if the widget
were not there. The monitor's and the weather's `main.qml`:

```qml
Binding {
    target: root
    property: "containmentMask"
    value: (root.cfg.clickThrough && !root.shellEditMode) ? noHitMask : null
}
Item { id: noHitMask; width: 0; height: 0; visible: false }
```

In edit mode the mask comes off as the wrapper comes back, so the shell's own handles and
menu work as usual. The player and the visualizer put the controls row's rectangle there
instead of an empty item, so their own menu opens over the buttons only — the partial
mask, below. ⚠️ Why a `Binding` and not `containmentMask: …` — the next gotcha.
Verified: the stand's `test_09` sets the mask by name on an `ItemContainer` and
`contains(Qt.point(50, 50))` flips true → false → true (11 of 11 pass); on the real desktop
both widgets pass the right button as well as the left, with music playing, and the
visualizer loaded without QML warnings.

## "PlasmoidItem.containmentMask" is not available in org.kde.plasma.plasmoid 255.255

Writing the mask declaratively on the applet's root — `containmentMask: noHitMask` inside
`PlasmoidItem { … }` — fails at load, and both applets showed it on the desktop. The
journal says (shortened):

```
error when loading applet "org.s1dd1.plaintop" … main.qml:78:5:
"PlasmoidItem.containmentMask" is not available in org.kde.plasma.plasmoid 255.255
```

The property exists — it is `QQuickItem::containmentMask` — but it carries QtQuick
revision 2.11, and the `org.kde.plasma.plasmoid` module does not import that revision for
its types, so on a `PlasmoidItem` the QML compiler refuses it.

What works is setting it by name:

```qml
Binding { target: root; property: "containmentMask"; value: … }
```

A `Binding` by name goes through `QQmlProperty`, which looks the property up at run time
and does not check revisions. All four `main.qml` files do exactly that, and the stand's
`test_09` does the same against an `ItemContainer`. ⚠️ It is the `PlasmoidItem` that
refuses, not the property: on an `ItemContainer` — the wrapper — `containmentMask: …`
written declaratively loads and works (`test_17`, 2026-09-23). The widgets reach the
wrapper only as `root.parent`, so there it is a `Binding` by name in any case.

## `/usr/bin/qmltestrunner` is the Qt 5 one

On this Arch-based system `/usr/bin/qmltestrunner` belongs to `qt5-declarative` and
answers "Library import requires a version" to a Qt 6 file — it cannot read a Qt 6
`qmldir`. The Qt 6 runner is `/usr/lib/qt6/bin/qmltestrunner` (`qt6-declarative`).

## `left` and `right` are FINAL on every `Item`

They are the anchor lines. A counter named `property int left` in a `MouseArea` does not
compile: "Cannot override FINAL property". Counters are `nLeft` / `nRight`.

## A plain window can: `Qt.WindowTransparentForInput` works under KWin Wayland

Verified with a counter on screen: a `Window` with
`flags: Qt.FramelessWindowHint | Qt.WindowTransparentForInput` caught **zero** clicks
while being clicked repeatedly. Wayland gets an empty input region for it — the native
equivalent of the X Shape trick conky needed.

⚠️ The price is placement: under Wayland a window cannot position itself. `x` and `y` are
ignored and KWin places the window where it likes, so a widget-like window needs a KWin
rule to force position, size, keep-below and skip-taskbar.

The window hosts that were built on this are retired (decision 9) — the plasmoid lets both
buttons through by itself; the fact stands.

## `SensorDataModel` silently drops ids it cannot resolve

Ask it for 165 sensors and it may give back 162 columns: the ids it cannot resolve are not
reported, they simply are not there, and **every later column shifts**. Code that reads
column *n* then gets a neighbour's value — on s1dPC the "NVMe temperature" read a fan.
Re-subscribing does not help, and there is no cap on the count (200 core ids resolve fine).

What works: address columns by their `SensorId` role instead of by position, and take
everything that is not a uniform array through individual `Sensors.Sensor` objects. Those
resolve the very same ids reliably and expose `status` — 2 means Ready, so a missing
reading can be told apart from a zero one.

## `cpu/all/coreCount` is not `cpu/all/cpuCount`

`cpuCount` is the number of physical packages — 2 on this machine. `coreCount` is 72.
Latching the length of the per-core arrays from `cpuCount` left the widget reading two
temperatures out of 72 and looked exactly like "the core temperatures disappeared".

## Chip names rot exactly like hwmon indexes

The project already bans taking sensors by `hwmon` index. The chip name is no safer:
after a reboot `lmsensors/nvme-pci-0500/temp1` became `nvme-pci-0600`, and the network
interface went from `enp4s0` to `enp5s0`. A widget that carries such an id in its config
goes quiet, without an error, on the machine it was written for — never mind another one.

So ids are discovered: `SensorTreeModel` is enumerated once (675 entries here), a stored
id is kept only as a **preference**, and when the machine no longer has it a pattern finds
the replacement — `^lmsensors/nvme-[^/]+/temp\d+$` finds the drive whatever the bus
renumbering did.

## The sensor tree also contains regex templates

Among the entries are `cpu/cpu\d+/temperature`, `gpu/gpu\d+/usage` and
`network/(?!all).*/download` — 11 of 675 on s1dPC. They are patterns for whole groups, not
sensors, and subscribing to one returns nothing. Filter them out by regex metacharacters
(`( * \ ? [ ] | +`): a real id never contains any of them.

## Network interfaces come out of the tree in hash order

"The first interface in the tree" is not a choice but a coin toss. ksystemstats keeps
devices in a `QHash` (`SensorContainer` in libksysguard), so with two connected devices —
Wi-Fi plus a dock, two ports — the order changes from one daemon start to the next. The
tree is clean, though: the NetworkManager backend publishes only Ethernet, Wi-Fi,
Bluetooth, modem and ADSL devices with an active connection, and the rtnetlink backend
only `ARPHRD_ETHER` links with no link type that are UP. `docker0`, tun (sing-box,
WireGuard), veth and `lo` appear in neither: on s1dPC `nmcli` reports four connected
devices and the tree holds one. Read in the ksystemstats 6.7.5 source.

So the candidates are sorted and ranked: a default gateway first (a non-empty
`ipv4gateway` or `ipv6gateway` — only the NetworkManager backend fills them, the
rtnetlink one never does), then the traffic carried (`totalDownload`), then the name.
They are ranked once per set of interfaces so the pick does not flicker, the probes
unsubscribe as soon as the pick is made, and with a single interface they are never
created at all.

## Inside a `Sensors.Sensor`, a bare `name` is the sensor's own property

`Sensor` has its own `name`, `shortName`, `value`, `unit`, `status` and `enabled`, and an
unqualified identifier in a binding inside it is looked up there first. In a delegate
with a `name` property, `sensorId: "network/" + name + "/download"` came out as
`network//download` — the sensor's display name, empty until metadata arrives — and the
sensor stayed in Loading; `probe.name` gave `network/enp5s0/download`. Verified on s1dPC
2026-09-22. Refer to the delegate by its `id`.

## Kirigami's `FormLayout` complains when a `Repeater` rebuilds its children

`TypeError: Cannot read property 'isSection' of null`, `Cannot read property 'Accessible'
of null`, `Unable to assign [undefined] to int` — three lines per rebuild, every time the
model of a `Repeater` inside a `FormLayout` changes. Reproduced with a 25-line file
containing nothing but a `FormLayout`, a `Repeater` and one model swap: it is Kirigami's
own noise, not a bug in the delegate. Worth knowing before spending an hour in your own
code, as happened here.

## A list reaches a `Repeater` delegate as a variant list, not a JS array

`modelData.value` holding a list of strings: `Array.isArray()` returns **false**. A guard
written as `Array.isArray(v) ? v : []` renders an empty list while the config holds two
entries — and nothing warns, because both branches are valid. Copy it by `length` instead
and the same code works for a JS array and for a variant list alike.

## At boot the relay can start before PipeWire — and one bad line used to kill it

The unit is ordered after `pipewire.service`, yet at boot cava still found no stream,
exited, and wrote a terminal-title escape (`\x1b]0;cava…`) to stdout on the way out. The
relay fed that line to `int()`, the reading thread died with a `ValueError`, and the relay
went on answering HTTP with no cava and no restarts — `/state` read `frames: 0,
restarts: 0` until the next reboot. The ring simply looked silent.

Now a line that is not a frame is skipped, any error inside the loop ends in a restart
rather than in a dead thread, and restarts back off to 10 s while cava cannot start at
all. The unit also waits for `wireplumber` and `pipewire-pulse` — that narrows the race,
but only the retry closes it. Reproduced with a fake `cava` that prints the same escape
and exits: three restarts at 2, 4 and 8 s, no traceback.

## A pid file does not know about the autostart

The window hosts recorded their pid when started from `setup.py`, but the autostart entry
launches `qml6` directly and writes nothing. After a reboot the file was stale: `--status`
reported "not running" about a live window, and a restart left the old one alone and put a
second copy on the desktop. The running windows are now found in the process table — the
exact executable (`comm` is `qml6`) and the exact `window.qml` path among its arguments —
which also keeps well clear of `pkill -f`.

## Reassigning a `var` map from many handlers rebuilds everything that reads it

Each of ~25 individual `Sensors.Sensor` objects published its value by copying a map and
assigning the copy. Every line of the monitor reads that map, so every line was rebuilt
once per sensor per second — the window cost 18% of a core for text that changes once a
second. Mutating the map in place and rebuilding on one shared tick brought it to 9%
(4.6% collecting, the rest drawing). The same rule for the sensor registry: its 10-second
poll now assigns the id list only when it actually changed, instead of recreating every
sensor object each time.

## A `Repeater` fed a JS array recreates every delegate when the array changes

The monitor builds its lines as a new array on every tick, and the `Repeater` took that
array as its model — so every tick destroyed all 41 line items and built them again,
`Text` layout included. Counted with a `Component.onCompleted` counter: ~57 delegates a
second at a 700 ms interval. Giving the `Repeater` the count (`lines.length`) and letting
each delegate read `lines[index]` keeps the items; a `Text` whose string did not change
does nothing. The window went from 8.0% of a core to 4.5%, the same picture on screenshots.

## A child's CPU time is not in the parent's own

`utime + stime` of the monitor window left out everything its `executable` data sources
ran — those go to `cutime + cstime` once reaped. The services script was 615 ms of CPU
per run, every 15 s: 4.3% of a core around the clock, measured over 15 hours, and missing
from every earlier figure. `pacman -Qu` alone was 362 ms; it now runs only when the
pacman database changes. Measure children too, or a shell-out hides in plain sight.

## `ProcessDataModel` reads all of /proc every 2 s, whatever else is set

The period is fixed inside libksysguard (2000 ms) and does not follow the widget's
interval. `enabled` starts and stops that timer; enabling does not read at once, the first
read lands 2 s later. Switching it on for one read per period works: CPU usage is computed
from the real elapsed time — a process spinning one core read 99–100% both at 2 s and at
one read per 10 s. Cost with ~900 processes: 3.2% of a core at 2 s, 1.3% at 10 s.

## cava computes through silence unless `sleep_timer` is set

Silence is all-zero samples, and cava keeps running its FFT and writing frames through it:
3.9% of a core. `sleep_timer=N` makes it stop after N seconds of silence and look at the
input once a second — 0.35%. The relay had a comment saying cava falls asleep, but the
setting itself was never passed, so it never did. The price is waking up: the first frame
comes 0.04–1 s after the sound returns, measured by feeding cava a FIFO.

## A status check that compares with the install-time copy passes after every edit

The shared QML is copied into the plasmoid package at install time, and `--status`
compared the installed package with that copy — after an edit in `shared/` both were old
and the check said "match". The window hosts were checked only for existence: the monitor
window ran a `SensorRegistry.qml` one fix behind the repository for a day. `--status` now
compares with the sources, including the relay, and says when a window was started before
its files were deployed (`ctime` of the files, since `copy2` carries the source `mtime`
over; process start through `/proc/uptime`, since `btime` is a whole second and flagged a
window started 0.05 s after its deploy).

## xgettext marks ki18n placeholders as JavaScript format

Run over QML with `-L JavaScript`, xgettext flags a string like `"%1d"` as
`javascript-format`. That is the wrong format: ki18n's placeholders are `%1`…`%99`, and the
Russian `"%1д"` then comes out of `msgmerge` fuzzy — ignored at run time. `po/extract.py`
drops the JavaScript flag and marks every string with `%1`… as `kde-format`, which
`msgfmt --check` really does check: a translation that loses `%2` fails the build.
Verified on s1dPC 2026-09-22.

## KDE's Formats win over `LANG` and `LC_ALL`

To look at the widget as an English user would, `LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
LANGUAGE=en` is not enough under Plasma: the words switch, but the date stays
"Вторник, сентября 22" and the decimal separator a comma. The KDE integration that
Kirigami loads applies `~/.config/plasma-localerc` (System Settings → Formats) over the
environment. With an empty `XDG_CONFIG_HOME` the same run gives "Tuesday, September 22"
and "9.2 GiB". This is right for users — Formats are theirs to choose apart from the
language — and only matters for tests.

## A locale that is not generated silently turns every translation off

`locale -a` on s1dPC lists only C, en_US and ru_RU. Run the widget with
`LC_ALL=de_DE.UTF-8 LANGUAGE=de` and glibc, not finding the locale, falls back to C — and
in the C locale gettext ignores `LANGUAGE`. Every string stays English, while the date is
German, because Qt names weekdays and months from its own data. All four translation runs
hit this independently. Without root, build the locale into a scratch directory and point
glibc at it: `localedef -i de_DE -f UTF-8 $DIR/de_DE.UTF-8`, then add `LOCPATH=$DIR`.
Leaving `LC_ALL` alone also works — `LANGUAGE` is honoured under any generated locale —
but then the date stays in yours.

## `/usr/bin/qmllint` is the Qt 5 one too — as are `qml` and `qmltestrunner`

The same trap as the runner above, one tool over: `/usr/bin/qmllint` belongs to
`qt5-declarative`. Given a Qt 6 file it prints nothing and exits 255 — no unknown import,
no line number — so a check that reads the output and not the exit code passes as "nothing
to report". The Qt 6 linter is `/usr/lib/qt6/bin/qmllint` (`qt6-declarative`), with
`-I /usr/lib/qt6/qml` for the Plasma imports; `CONTRIBUTING.md` spells it out in full. Rule
for this system: for a Qt 6 tool look in `/usr/lib/qt6/bin/` first.

## `plasmawindowed` runs one instance: a second launch exits 0 and says nothing

With one `plasmawindowed` already open, `plasmawindowed org.s1dd1.plainweather` returned at
once with exit code 0, printed nothing, and the log it was pointed at stayed empty — no
window, no error. It looked like the applet had failed to load without a trace. The running
instance is what matters: end it (or check `pgrep -x plasmawindowed`) before launching the
next applet — one at a time.

## The ksystemstats power plugin lists every `Solid::Battery` — mice and headsets included

A desktop with no battery still gets entries under `power/` in the sensor tree as soon as a
wireless mouse, a keyboard or a headset is connected: the plugin registers every
`Solid::Battery` it finds, under the device's serial rather than a name, and each has a real
`chargePercentage`. What tells a battery from a peripheral is `capacity` in Wh: 0 for the
peripherals. So the battery block subscribes to every entry — the capacity is readable only
once subscribed — and shows the ones with `capacity` > 0; on this desktop that is none, and
the block hides. ⚠️ A real battery has not been under it yet: verified are the hide path
and a stub with made-up values.

## The sensor tree lists a childless `power` group, and does not list `pressure`

`registry.has("power")` is true on s1dPC — the group is in the tree with nothing under it —
and `registry.has("pressure")` is false while `pressure/cpu/some10Sec` is there and
answers. Whether a group node appears is up to the plugin, so a group is not evidence of
anything either way. Test a leaf pattern instead: `^pressure/cpu/some10Sec$` for the
pressure block, `^power/[^/]+/chargePercentage$` for the batteries.

## The QML `font` has no `families` in Qt 6.11

A fallback list — the configured family first, `monospace` after it — cannot be written on
a QML `font`: the value type has no `families` property in Qt 6.11, and the assignment
fails. With just `font.family` a family that is not installed goes to fontconfig's
substitution, which need not pick a monospace face, and the columns fall apart. The player
asks `Qt.fontFamilies()` whether the configured family exists and uses `"monospace"` when
it does not.

## Qt's `XMLHttpRequest` has no timeout

`req.timeout` is ignored and `ontimeout` never fires: a request to a host that does not
answer sits open. The weather widget keeps a `Timer` of 10 s next to the request and calls
`abort()` from it; an aborted request comes to `readyState` DONE with `status` 0, the same
as any failed one, so one handler serves both. ⚠️ Reading `status` before DONE throws
"Invalid state" — check `readyState` first, then look at the status. The search on the
location page does the same.

## `new Date("YYYY-MM-DD")` is UTC midnight

An ISO date with no time is parsed as UTC: `new Date("2026-09-24")` is 2026-09-24T00:00Z.
West of Greenwich that instant is still the 23rd in local time, and the weekday taken from
it is yesterday's — the forecast rows would be off by a day for half the world. Build the
date from its parts, `new Date(y, m - 1, d)`: that is local midnight, and the weekday is
right everywhere.

## `msginit` for zh_CN leaves `Plural-Forms: nplurals=INTEGER`

`msginit -l zh_CN` writes the header placeholder `Plural-Forms: nplurals=INTEGER;
plural=EXPRESSION;` instead of a rule, and `msgfmt --check` — the install's gate — refuses
the catalog until it is fixed by hand: `Plural-Forms: nplurals=1; plural=0;` for Chinese and
Japanese. It matters now that `po/extract.py` starts a missing catalog through msginit
itself: look at the header of a fresh catalog before the first install.

## The `services` source runs whether its block is shown or not — the new sources are gated

`services.sh` has run every 15 s since the block was written, block enabled or not: its
`DataSource` has a constant `connectedSources`. The `health` source is gated — with no
enabled `health` block `connectedSources` is empty, and the number of error lines is the
script's argument, so it never reads more than is shown. ⚠️ One property, not two: with
"enabled" and "lines" read as separate properties, the command was rebuilt twice per change
of `blocks`, and the first script was killed while still running — reproduced in the
standalone harness. Gate every new source the same way; the old one stays as it is until
somebody touches it.

## `FontMetrics.height` is not the height of a `NativeRendering` line

At 10 pt JetBrains Mono `FontMetrics.height` says 17.14 px, and a `Text` with
`renderType: Text.NativeRendering` comes out 18 px tall — hinting rounds the line to whole
pixels. An applet sized to five lines from the metric is four pixels short, and the last
line is clipped. Measure a hidden `Text` in the same font and take its `implicitHeight`;
both new widgets size their board that way. Measured in the offscreen host, 2026-09-23.

## A partial `containmentMask` on the wrapper: the buttons take the mouse, the rest lets it through

Decision 8 disables the wrapper, and with it every `MouseArea` inside — a click-through
player had no buttons (decision 11). The way round is Qt's own target search:
`QQuickDeliveryAgentPrivate::eventTargets` skips an item whose `contains()` says no but
still walks into its children. So the wrapper stays enabled and gets a `containmentMask`
that is only the controls row's rectangle, in the wrapper's coordinates: inside it the
wrapper is a target as for any applet — a click reaches the glyph's `MouseArea`,
press-and-hold enters edit mode — and outside it the wrapper is skipped, the press lands
on the desktop or the applet beneath, and so does the hover. The same rectangle goes on
the `PlasmoidItem` for the right button (the desktop's geometric lookup, above), both
through a `Binding` by name, both `null` in edit mode. While the row is hidden — no
player on the bus, or the controls switched off — the rectangle is 0×0 and everything
passes. `player/package/contents/ui/main.qml` and `spectrum/package/contents/ui/main.qml`
do it; the rectangle comes from `PlayerView.controlsRect`, mapped through `mapToItem()`.

Verified on the stand, `tests/passthrough.qml`, tests 11–15: a masked container with a
text and a 120×24 row of buttons over another applet — inside the rectangle the buttons
count the click, outside it the desktop or the applet beneath does; the right button
reaches the desktop either side; hover follows the same line (`test_13`: hover delivery
walks into every visible child whatever the parent says, so a `hoverEnabled` area over the
whole applet would take hover everywhere — the buttons' area takes it only over itself);
press-and-hold inside enters edit mode, outside does not; the mask back to `null` restores
full capture. A second, throwaway stand put the real `PlayerView.qml` inside the compiled
`ItemContainer`: 11 of 11. ⚠️ The stand is offscreen; real clicks on the live desktop are
still the user's check. Verified 2026-09-23, plasma-workspace 6.7.5, Qt 6.11.2.

### A mask need not be an Item: any QObject with `contains(QPointF)` — the monitor's active lines

The monitor's active lines (decision 14) are scattered down the column with passive lines
between them, and a mask is one object, so no rectangle fits. `QQuickItem::setContainmentMask`
(qtdeclarative, `qquickitem.cpp`) takes any `QObject`: it looks up
`indexOfMethod("contains(QPointF)")` on the object's meta-object and, on a hit test, invokes
that method with the point in the masked item's coordinates (no position is subtracted, as
it is for an Item mask); an object without such a method is refused with the warning
"Object set as mask does not have an invokable contains method, ignoring it", and the
property stays `null`. A QML `QtObject` with a **typed** function publishes the method:

```qml
QtObject {
    function contains(p: point): bool { return view.activeAt(…) }
}
```

— the annotations matter: an untyped `function contains(p)` is `contains(QVariant)` in the
meta-object and is refused. `monitor/package/contents/ui/main.qml` sets two such objects
(the wrapper's and the PlasmoidItem's), reads the wrapper's `containmentMask` back 400 ms
later and falls back to an Item over the active lines' bounding rectangle when it reads
`null`. Verified 2026-10-04, Qt 6.11.2: in a bare `qml` host the typed object is taken
(`contains()` answers through it) and the untyped one refused with that warning, the
property left `null`; `tests/passthrough.qml` test 18 shows the typed mask gating the
compiled `ItemContainer` like the rectangle — clicks and hover inside to the row, outside
to the applet beneath or the desktop; and on the desktop, click-through on, the journal had
no refusal and clicks between the monitor's lines reached the wallpaper.

## A `Text` with the default `textFormat` accepts the left button

Under a partial mask this is the trap. A `Text` built with the default `textFormat`
(`AutoText`) keeps the constructor's `acceptedMouseButtons = LeftButton`
(`qquicktext.cpp`: `init()`; only `setTextFormat()` lowers it to `NoButton`), so it is a
pointer target, and the wrapper's `childMouseEventFilter` runs for it without asking
`contains()`: the press-and-hold timer starts. The press itself goes on to the desktop,
and so does the release — to the desktop's grabber, never through the filter — so nothing
stops the timer, and a plain click on the text puts the wrapper into edit mode 800 ms
later. Without a mask the wrapper is a target too, takes the grab and stops the timer in
its own `mouseReleaseEvent`; outside the mask it is not. `test_10` shows both halves:
edit mode after 1.2 s with the default text, none with `Text.PlainText`.

So under a partial mask nothing but the buttons may accept the mouse: `textFormat:
Text.PlainText` on every `Text` (`PlayerView.qml`'s `Line` component, the visualizer's
relay notice), or `enabled: false` on a subtree that has nothing to click. The ring's
bars are `Rectangle`s and take no input.

## `containmentMask` coordinates: only the mask's x/y count

`QQuickItem::contains()` does `quickMask->contains(point - quickMask->position())`: the
point is in the masked item's coordinates, only the mask's `x`/`y` are subtracted, and the
mask's parent — or its visibility — is never consulted (`qquickitem.cpp`, Qt 6.11.2). So
the mask `Item` may live anywhere in the tree, invisible, as long as its `x`/`y`/size are
the rectangle in the wrapper's coordinates; and the mask gates the wrapper only, not its
subtree — a `MouseArea` is hit by its own geometry. `test_16` shows both with a padding of
20 on the container: the content and the buttons move to 60..180, both masks stay at
40..160, a click at 50 is taken by the wrapper and one at 170 by the buttons. Hence
`maskRect()` in the two hosts: the row's rectangle mapped into `root.parent` for the
wrapper and into `root` for the `PlasmoidItem`, the positions along the chain read first
so the binding follows a move. Declaratively, `containmentMask: …` loads on an
`ItemContainer` (`test_17`) — it is the `PlasmoidItem` that refuses it, the gotcha above.

## On the stand, edit mode reorders the containers

A release in edit mode changes the stacking: `ItemContainer::mouseReleaseEvent` calls
`AppletsLayout::positionItem`, and the grid manager then stacks the container before a
sibling to its right or below (`GridLayoutManager::assignSpaceImpl`, "Reorder items tab
order") — on the stand the masked "row" ended up under the "beneath" applet, whose
`MouseArea` then took everything, and later clicks went there for a reason that had
nothing to do with the mask. `resetRow()` re-parents the container (`parent = null`, then
back to the layout), which appends it last, on top again, and restores its geometry.
Worth knowing for any test that lets an `ItemContainer` enter edit mode.

## A bare `i18n()` in a shared file follows the host's domain

`player/shared/PlayerView.qml` is copied into two packages, and its strings go through a
bare `i18n()`. That call resolves through the translation domain of the plasmoid that
loaded the copy: the same file shows the player's catalog inside plainplayer and the
visualizer's inside plainspectrum. Verified 2026-09-23. So `po/extract.py` lists
`player/shared` under both domains, and a string added there lands in two catalogs —
forget one and the visualizer shows English where the player is translated. This is the
opposite of `monitor/shared/`, whose `KI18nContext` carries a hard-wired domain: the
pattern for a file with two hosts is the bare call.

## `barRow` labels are three characters

`barRow(label, value)` pads and cuts the label to three characters so the percentage column
stays put — the disks block asked for `root` and got `roo`. The row now takes an optional
label width: the disks pass four, and the bar gives up one character (`bar(value, width)`)
so the column does not move. Four fits `root`, `home`, `data`, `boot`; a longer last path
element is cut. The root mount is `root` rather than `/` on purpose: the bar beside it is
made of slashes too, and `/   //` read as one thing.

## QML's JavaScript has no time zones: `toLocaleString` ignores `timeZone`

Qt's JS engine has no `Intl` — `typeof Intl` is `undefined` — and the `timeZone` option
is silently dropped: `d.toLocaleString("en-US", { timeZone: "Asia/Tokyo" })` prints the
machine's own 17:00 for an instant that is 21:00 in Tokyo, no error. Verified 2026-09-23
with `/usr/lib/qt6/bin/qml`, Qt 6.11. MET Norway's series is in UTC, and cutting it into
the place's days needs the place's offset — the machine may sit in another zone. What
has it is Plasma's `time` engine (`org.kde.plasma.plasma5support`): any IANA name is a
source there, and its `Offset` is that zone's current offset from UTC in seconds, daylight
time included; a name it does not know gets the machine's offset (verified the same day).
The weather widget connects a second `DataSource` to the `timezone` the geocoder stored
and shifts the UTC instants by that offset before taking the date (`localDate` in
`Sources.js`). A typed or guessed place has no zone, and the machine's is used.

## MET Norway answers 403 to the default `User-Agent`

Qt's `XMLHttpRequest` sends `Mozilla/5.0` unless told otherwise, and `api.met.no` answers
403 to that: their terms require a User-Agent that names the application. Qt lets
`setRequestHeader("User-Agent", …)` set it, so the source sends
`plainweather/0.1 github.com/highscrren-dotcom/plaintop` and gets 200 — verified
2026-09-23 in the widget for Berlin and Yekaterinburg, and again with `curl -A`: 403 with
`Mozilla/5.0`, 200 with the widget's string. Their terms also cap the coordinates at four
decimals; `build()` rounds.

## A 304 has no body — never `JSON.parse` it

With `If-Modified-Since` set to the last `Last-Modified`, `api.met.no` answers 304 when
nothing changed: `status` 304, `responseText` empty (`body=0` with curl). `JSON.parse("")`
throws, so a handler that parses first and looks at the status after counts "nothing new"
as a failure and starts backing off. The widget parses on 200 only; on 304 it keeps what is
shown, takes the new `Expires` and reports the answer as fresh. `Expires` is read against
the server's own `Date` header, not the machine's clock, and the next request waits for it
— plus 5 s, and at most an hour whatever the header says. Verified 2026-09-23: the second
request for the same place answered 304, and the server's `Expires` was about 30 minutes
out.

## Visual Crossing answers fifteen days when no dates are named — and bills them

The Timeline API without a date range in the path returns fifteen forecast days, and the
free plan counts every day in an answer as a record, of a thousand a day: three rows
shown, fifteen billed, per request. So `build()` names its dates — today to today plus
`days − 1`, in the place's local date — and the source refreshes every 30 minutes instead
of 15. ⚠️ This one is from Visual Crossing's documentation, not from a run: no real key
was available, and what was verified is a bogus key (401 → `· bad key`) and the parser on
a sample response. Recorded because it changes the request's shape.

## "offline" in the weather header may be the network, not the widget — and the source is a setting

On the author's machine the header showed `· offline` for a while although the search on
the *Location* page still worked: the tunnel's exit was in Russia, and from there TCP to
`api.open-meteo.com` did not connect at all, while `geocoding-api.open-meteo.com` — a
different host, at a different hosting company — and `api.met.no` answered (measured
2026-09-23, and again while writing this: a connection timeout on the one, 200 on the
others). The widget kept the cached forecast and went on retrying on its backoff, as
decision 10 says it should. A network fact, not a widget one; recorded so the next "the
weather is broken" starts with the network — and it is why the widget has four sources
(decision 13): when the one in use is cut, *Source* on the *Location* page switches to
another, MET Norway without a key.

## A change handler sees derived bindings before they update

`onDaysChanged` compared the derived `dayCount` (a binding on `days`) with the rows it
had — and always saw the old value: a handler connected before a binding runs before that
binding re-evaluates. Raising the day count never refetched. Compare the source value the
handler is about, or defer with `Qt.callLater`.

## A 304 is not "nothing changed" for a forecast cut at the request hour

met.no answers 304 to `If-Modified-Since` for as long as its model did not run (35 min
to an hour and a half), but every 200 body starts at the hour of the request. Keeping the
last parse on a 304 froze "now" and the day rows at the hour of the last 200, and bumping
the age hid it. The widget keeps the raw body of the last 200, re-parses it on a 304 from
the entry covering the current hour, and sends `If-Modified-Since` only while that body is
in memory.

## At 3 px, `Text.QtRendering` blurs the dots — and the software backend hides the difference

The weather icon is 24 rows of characters at 3 px, each character one dot of the picture.
With `renderType: Text.NativeRendering` that is what comes out: glyphs hinted to the pixel
grid, even grey dots. With the default `Text.QtRendering` — a distance field scaled down
to 3 px — every character smears into its neighbours with coloured fringes, and the
picture is a blur. ⚠️ Only a real GPU scene graph shows this: `plasmawindowed` on the
offscreen platform runs Qt Quick's software backend, where both render types go through
the same raster path and the two pictures are identical — a comparison there says "no
difference" and is wrong for the desktop. Compare under the RHI, `QSG_RHI_BACKEND=opengl
QT_QUICK_BACKEND=rhi`, or on the live desktop. The icon's `Text` is `NativeRendering`,
like every line of the widgets. Verified 2026-09-24.

## `lineHeightMode: FixedHeight` below the natural line: `implicitHeight` is one line too tall

A `Text` of n lines with `lineHeightMode: Text.FixedHeight` and a `lineHeight` smaller
than the font's own line does not measure n × fixed. Its `implicitHeight` is
(n − 1) × fixed + natural: the rows are packed, but the last one is counted at the natural
height. The icon at 3 px measures 73 px, not 72 (23 × 3 + 4); at 4 px 98, at 5 px 122. A
box sized from `implicitHeight` is a line taller than the picture. Size the box yourself —
rows × fixed — as `iconHeight` does in `WeatherView.qml` and `main.qml`; the glyphs of the
last row hang one pixel below it, into the next line's empty top. Measured with
`/usr/lib/qt6/bin/qml` on the offscreen platform, Qt 6.11, 2026-09-24.

## The natural line of a 3 px `NativeRendering` `Text` is 4 px

`font.pixelSize: 3` with `renderType: Text.NativeRendering` gives a line 4 px tall —
hinting rounds the line, as it rounds 10 pt to 18 px (above); 4 px gives 6, 5 px gives 7.
A picture stacked at the font's own line height is a third taller at 3 px than its
characters say, half again at 4, and the cell the generator draws for (0.6 wide for 1
tall: 1.8 × 3 px) no longer holds — discs come out tall. So the icon packs its rows at
exactly `iconSize` — `lineHeightMode: Text.FixedHeight` with `lineHeight` equal to the
pixel size — and is 24 × `iconSize` pixels tall: 72 at the default, four lines at 10 pt.
Measured the same way, 2026-09-24.

## cava's stereo frame is a mirror: the left channel backwards, then the right

With `channels` left at its default, stereo, a frame of N bars is the left channel from
the highest band down to the lowest, then the right channel from the lowest up. Drawn
around a ring, that is one spectrum folded about the middle: both ends are the treble,
the bass meets at the centre. Measured with a null sink and raw ASCII output, 16 bars: a
120 Hz tone in the left channel only lights bar 6, the same tone in the right only bar 9
(15 − 6). The relay therefore folds the frame into one spectrum when the widget asks for
`?mono=1` (the "Channels" switch) and leaves cava in stereo. cava 1.0.0, 2026-10-04.

## cava reads `noise_reduction` from `[smoothing]` only

The binary knows the key as `smoothing:noise_reduction` and nowhere else (`strings
/usr/bin/cava`, cava 1.0.0); its embedded example config lists it under `[smoothing]`
with a default of 77. The relay used to write it under `[general]`, so
`PLAINSPECTRUM_NOISE` changed nothing and cava smoothed at 77 whatever it said.
2026-10-04.

## QML's `Locale` counts months from 0 and Sunday as 0

`Qt.locale().standaloneMonthName(9)` is October, as `Date.getMonth()` would have it — not
September, as Qt's C++ `QLocale` (1–12) would. `firstDayOfWeek` is 0 for Sunday (en_US) and
1 for Monday (ru_RU), and `weekDays` lists the working days the same way: he_IL and ar_SA
give `[1,2,3,4,0]`. `dayName()` takes both 0 and 7 for Sunday, which hides the difference
until something compares day numbers. The calendar passed `month + 1` and titled every
month with the next one's name, and looked for Sunday as 7 among the working days.
`/usr/lib/qt6/bin/qml`, Qt 6.11, 2026-10-04.

## A string literal broken across source lines reaches the catalog cut in half

QML accepts a `"…"` literal with a raw line break in it, so the page runs and shows the
text. `xgettext -L JavaScript` keeps only the first line as the msgid, so the template has
half a sentence, no catalog can translate the string `i18n()` asks for, and the hint stays
English in every language. Write one-line literals with `\n` instead, as the rest of the
project does. Found by `po/extract.py` on two hints of the monitor's General page,
2026-10-04.

## A `PlasmaCore.Dialog` takes what sits at its root as `mainItem`

The dialog's default property is `mainItem`, a single `Item`. A `Timer` or a `TextMetrics`
declared at the dialog's root beside `mainItem: Item { … }` is assigned to it too, and the
component does not load: "Cannot assign object of type Timer to property of type
QQuickItem*". The calendar's sticker did that, so no sticker could open; the objects live
inside the sheet now (their ids still reach the whole file). qmllint says only "duplicate
binding on mainItem". `Qt.createComponent()` on the file in a bare `qml` host gives the real
error. 2026-10-04.

## Two properties of one name fail the component — qmllint only warns

`property int cellWidth` and `readonly property real cellWidth` in one object is a compile
error ("Duplicate property name"); the calendar's view did not load at all and the widget
would have drawn nothing. qmllint reports it as a warning with exit code 0, so a clean exit
proves nothing: load every file with `Qt.createComponent()` and read `status`. 2026-10-04.

## Qt 6.11's QML engine lacks the newer string and array methods

`String.prototype.trimEnd`, `trimStart`, `replaceAll`, `matchAll`, `at`, `Array.prototype.flat`,
`flatMap`, `at`, `findLast` and `Object.fromEntries` are `undefined` (probed in
`/usr/lib/qt6/bin/qml`, Qt 6.11.2); `padStart`, `includes`, `Object.entries` and `?.` work.
A call throws "TypeError: Property 'trimEnd' of object … is not a function" at run time —
on the desktop the sticker's side borders came out empty. Use a regular expression:
`.replace(/\s+$/, "")`. 2026-10-04.

## An id inside a `Repeater` delegate is out of reach — and the delegate may be rebuilt

The sticker's `TextEdit` sat in a row delegate and the dialog called `editor.text`: every
click on a day threw "ReferenceError: editor is not defined". A delegate's ids belong to the
delegate. With a count as the model, a change of the count rebuilds every delegate, so even
a stored reference would point at a new, empty editor. Keep the state on the outer object
(`noteText`) and let the delegate that plays the part register itself (`editorItem`) and
take the state when it does. 2026-10-04.

## `setsid` does not take a process out of the shell's cgroup — a restart kills it

A program started from the executable engine lives in `plasma-plasmashell.service`'s
cgroup, and the unit has `KillMode=control-group`: `systemctl --user restart
plasma-plasmashell` kills everything in it. `setsid -f` makes a new session and changes
nothing there. Shown on s1dPC: a `setsid -f sleep` started inside the unit's cgroup was gone
after the restart; `setsid -f systemd-run --user --scope --quiet --collect -- sleep` moved to
`app.slice/run-….scope` and lived. The monitor's actions use the second form where
`systemd-run` exists. 2026-10-04.

## Whatever goes through the executable engine is on a command line

The engine starts its source string as a shell command, so its arguments — and those of the
programs it starts — are in `/proc/*/cmdline`, readable by every user of the machine.
The calendar's Accounts page passed a whole account, password included, as base64 to
`notes.py account-save`. QML in plasmashell has one way to write a file: `QtCore.Settings`
with a `location` (a QSettings INI, mode 644 — put it in a folder kept at 700). The page
now writes the secrets there, hex-encoded so the INI quoting cannot touch them, and
`account-save` takes them and deletes the file. 2026-10-04.

## Importing a package's Python script writes `__pycache__` into the package

`tests/notes.py` imports `calendar/package/contents/code/notes.py`, and Python wrote
`__pycache__/notes.cpython-314.pyc` beside it — in the directory `--pack` zips and
kpackagetool6 installs, and `--status` flagged it as a file that differs from the repo. The
stand sets `sys.dont_write_bytecode`, and `calendar_prepare` removes the directory before
an install or a pack. 2026-10-04.

## A `PlasmaCore.Dialog` can keep its sheet's first size

The dialog sizes its window from `mainItem`'s `width` and `height` and sets them back on its
own resize. The monitor's menu sheet declared only `implicitWidth`/`implicitHeight` (from
its column), and offscreen (Qt 6.11.2, libplasma 6.7) a one-item menu opened at 155×36 —
two rows, the bottom border cut — against the 155×54 the sheet wanted; a five-item menu
opened next stayed 155×36 against 126. Re-applying the implicit size on every change fixes
it: `onImplicitWidthChanged: width = implicitWidth`, the same for the height — 155×54,
then 155×126. The calendar's sticker, built the same way, followed its content in the same
test (126, then 216); what makes the difference was not pinned down, so it is left as it
is. 2026-10-04.

## A framed line drawn as one `Text` paints its sides in the line's colour

`"│ " + text + " │"` in one `Text` with the row's role puts the frame's sides in that role
too — red beside a title, bright beside an entry — and the frame looks broken where the
rows change colour. Draw the sides as their own pieces in the frame's colour; the sticker
and the menu recognise such a row by its first and last character. 2026-10-04.

## `Qt.btoa` encodes its string as UTF-8 itself — the browser idiom encodes it twice

In a browser `btoa` takes bytes, so non-ASCII text goes through
`btoa(unescape(encodeURIComponent(text)))`. Qt 6's `Qt.btoa` takes a string and encodes it
as UTF-8 before the base64: `Qt.btoa("тест")` is `0YLQtdGB0YI=`, the same as `printf тест |
base64`, while the wrapped form gives `w5HCgsOQwrXDkcKBw5HCgg==` — every byte encoded again.
The calendar saved a note typed in Russian as "ÑÐµÑÑ" until the wrapper went; the
Accounts page would have done the same to an account named "Яндекс". Use `Qt.btoa(text)`
alone (and `Qt.atob` gives the string back). `/usr/lib/qt6/bin/qml`, Qt 6.11.2, 2026-10-04.

## KHolidays' QML module lists the regions and gives no holidays; the calendar plugin does

`org.kde.kholidays` exposes `HolidayRegionsModel` (170 rows: `region`, `name`,
`description`), `Lunar` and `SunRiseSet` — nothing that returns a date's holidays. The way is
Plasma's calendar plugin: `PlasmaCalendar.EventPluginsManager { enabledPlugins:
["holidaysevents"] }`, a `PlasmaCalendar.Calendar` whose `daysModel.setPluginsManager()` gets
it, `goToYearAndMonth()`, then `daysModel.eventsForDate(new Date(y, m - 1, d))` after
`agendaUpdated`. A `Calendar` holds only the month it shows, so one per month; the
`dataReady` argument arrives in JS as an empty object; dates must be built and printed in
local time (`toISOString()` shifts a day). The events carry `title` and nothing that tells a
day off from a professional day — `isMinor` is false for all. Works in a bare `qml` host.
2026-10-04, KF 6.30.

## The holiday regions are one file for the whole shell

The plugin reads `~/.config/plasma_calendar_holiday_regions` (`[General] selectedRegions=`),
hard-coded; none chosen, it takes the locale's region. The digital clock's calendar and every
widget in plasmashell share it — a per-widget choice is not possible in-process. Plasma's
helper `org.kde.plasma.private.holidayevents.HolidayRegionsConfig` (`selectedRegions`,
`addRegion`, `removeRegion`, `saveConfig`) edits it. The plugin reloads on KConfig's change
notice, not on the file: `saveConfig()` sends one and every open grid gets `agendaUpdated`
with the new regions; a plain write of the file (an editor, `kwriteconfig6` without
`--notify`) goes unseen until the shell restarts. Tried in a bare host. 2026-10-04.

## KHolidays' plans are Qt resources, readable only where file reads are allowed

The plan files are `qrc:/org.kde.kholidays/plan2/holiday_<code>` inside libKF6Holidays, not
files under /usr/share. A QML `XMLHttpRequest` reads them only with
`QML_XHR_ALLOW_FILE_READ=1`, which plasmashell does not set — so `calendar/holidays.py`
reads them at build time in a throwaway `/usr/lib/qt6/bin/qml` host and commits what it
needs. A line is `"Name" public religious on …`; `public` marks a day off. 2026-10-04.

## A bare `qml` host has no `i18nc`

KDE's `i18nc()` comes from the context plasmashell sets up. In `/usr/lib/qt6/bin/qml` it is
undefined: a binding that calls it throws "ReferenceError: i18nc is not defined", leaves the
property undefined, and whatever iterates it then throws a TypeError. Test hosts must not
count on such bindings — the world days list was checked on the desktop. 2026-10-04.

## `po/extract.py` reads only files git knows

It takes the sources from `git ls-files`, so the strings of a new QML file reach the
template only after `git add`. A new page translated before that comes out with a single new
string — its title from config.qml — and nothing else. 2026-10-04.

## A ListView in a Kirigami.FormLayout comes out zero pixels high

The form gives an item its implicit height and does not ask `Layout.preferredHeight`; a
`ListView` has no implicit height of its own. The calendar's region list was there — 170
rows, the right width — and 0 pixels high: the page showed a search field over nothing.
Give the list a parent with an `implicitHeight` (a `Frame`), or set it on the list.
Seen in an offscreen render of the page; Plasma's own holidays page avoids it by being a
`ScrollViewKCM` with the list as its `view`. 2026-10-04, KF 6.30.

## Country names in the interface's language: `org.kde.i18n.localeData`, with two traps

`LocaleData.Country.fromAlpha2("DE").name` gives "Германия" in a Russian session and
`CountrySubdivision.fromCode("DE-BY").name` "Бавария" — ISO 3166 names, so "Российская
Федерация", not "Россия". For a code it does not know it returns `undefined`, not an invalid
object: `.name` on it throws. `Qt.locale("ru_UZ")`, a locale Qt lacks, silently answers
`ru_RU` — its `nativeTerritoryName` is then "Россия" for Uzbekistan; check that `name` ends
with the territory asked for. Third trap (issue #10): on Debian 13 (Plasma 6.3.6) and other
distros that split KF6 QML packages, `qml6-module-org-kde-i18n-localedata` is **not** pulled
in by `plasma-workspace` or `plasma-desktop`; a top-level `import org.kde.i18n.localeData`
silently prevents the Holidays config tab from opening at all. Probe it lazily via
`Qt.createQmlObject` inside `try/catch` and fall back to KHolidays' own names. 2026-10-04 /
2027-01-01.

## A C++ model's rows from QML: neither `roleNames()` nor `roleForName()` is callable

On `HolidayRegionsModel` (a `QAbstractListModel`) `roleNames()` is "not a function", and so
is `roleForName()` on a `KSortFilterProxyModel` over it, KF 6.30. `data(index, 257)` works,
but the number is the model's private business. An `Instantiator` over the model with a
`QtObject` delegate of `required property` roles reads every row by name; collect after
`objectAdded` (with `Qt.callLater`, once). 2026-10-04.

# Part III. the Windows port

The same shared QML on a bare Qt 6 under Windows 11, behind QML-only shims and one local
service (decision 17, `win/PROTOCOL.md`). Written in a Linux container with Qt 6.10 and 6.11
offscreen; what each entry says was run there.

## QML refuses a method or a property named with a capital letter — Object.prototype resolves it on a QObject wrapper

`player/shared/PlayerView.qml` calls the D-Bus-named methods of kmpris's player container —
`player.Previous()`, `PlayPause()`, `Next()` — and a QML-only stand-in cannot declare them:
"Method names cannot begin with an upper case letter", and the same for properties and
signals. What does work: a QObject wrapper looks an unknown name up along the JavaScript
prototype chain, so `Object.defineProperty(Object.prototype, "PlayPause", { value: function()
{ return this.playPause() } })` makes `qtobject.PlayPause()` call the lowercase method of the
object it was called on, and it survives `gc()`. The mpris shim installs the three names
once (`win/host/imports/org/kde/plasma/private/mpris/Mpris2Model.qml`). Qt 6.10 and 6.11,
2026-10-05.

## A QObject wrapper's extra JavaScript properties: refused on QML-made objects, lost from a ListModel's rows at the next collection

Two ways around the capital-letter rule that fail. `c.PlayPause = fn` on an object created
by QML throws "Cannot assign to non-existent property": the engine makes those wrappers
non-extensible. On an object the engine did not create — a `ListModel` row from `get(i)` —
the assignment is taken, the property reads back, and after `gc()` it is `undefined`: the
wrapper is weak, the row object outlives it, and the next wrapper is a fresh one. Verified
with `typeof` before and after three `gc()` calls, Qt 6.10, 2026-10-05.

## A ListModel takes no child objects

A `Timer` or a `QtObject` declared inside a `ListModel` fails the component: "ListElement:
cannot contain nested elements" — the default property is the list of elements. Declare them
as properties (`property Timer t: Timer { … }`); an inline `component` and a `Component`
property are fine. The `Mpris2Model` shim is a `ListModel` with everything else hung off
properties. Qt 6.10, 2026-10-05.

## lconvert puts msgctxt into Qt's disambiguation, and drops the plural forms unless told the language

`lconvert -i x.po -o x.qm` turns a gettext catalog into Qt's: the `msgctxt` lands in the
message's *comment* (the disambiguation), and the Qt context is empty. So a string with a
ki18n context is found by `qsTranslate("", text, context)`, never by `qsTranslate(context,
text)`; a bare `i18n()` string by `qsTranslate("", text)`. And without `-target-language ru`
lconvert prints "Removed plural forms as the target language has less forms" and every
plural reads as the singular — the PO header's `Language: ru` is not enough. With it,
`qsTranslate("", "%1 update", "pacman: pending updates", n)` gives «обновление,
обновления, обновлений» for 1, 2, 5 and «aktualizacja, aktualizacje, aktualizacji» for
Polish. `%1` is not substituted by Qt; `win/host/imports/plaintop/I18n.js` does it. Qt 6.10,
2026-10-05.

## Qt 6.10's QML parser refuses a reserved word after a dot; 6.11 takes it

`hol.some(h => h.public)` in `CalendarView.qml` and `h.public ? …` in `Sticker.qml` fail to
load on Qt 6.10.1 with "Expected token `identifier'" at that line, and load on 6.11.3 (and on
the desktop's 6.11.2, where they were written). JavaScript allows a reserved word as a
property name after a dot; Qt's parser only learned it in 6.11. The two reads became
`h["public"]`, and an object literal's key `public:` is quoted the same way in the Windows
host's `Holidays.qml`. The plasmoid's `calendar/package/contents/ui/Holidays.qml` kept
`public: pub` (and `public: false`), which failed on Debian 13 / Plasma 6.3.6 (Qt 6.8) with
`Expected token '}'` (issue #9), so those keys were quoted too, along with `["default"]`
in `configBlocks.qml` / `MonitorBlocks.qml` and `"interface"` in `tests/monitor.qml`.
`tests/qml_compat.py` now guards all Qt QML files against unquoted JS reserved words and
Plasma 6.3-incompatible imports. With that the hosts' stand passes on 6.8.3, 6.10.1 and 6.11.3.
And aqtinstall 3.3 (what `jurplel/install-qt-action` runs) finds no Windows archives for
6.11 at all — "Failed to locate XML data for Qt version '6.11.3'" — while Linux 6.11.3
installs; the CI job takes `6.10.*`. 2026-10-05.

## qmltestrunner passes no arguments to the QML it runs

`qmltestrunner -input stand.qml -- --port 1234` stops with "Unknown option: '--'", and a bare
positional argument is taken for another input file; `Qt.application.arguments` in the stand
holds only what the runner itself was given. A stand that needs a port and a token gets them
through a generated module instead: `tests/win_hosts.py` writes `standargs/qmldir` and a
`StandArgs` singleton into a temporary directory and adds it with `-import`. The `qml` tool
does pass everything after `--`. Qt 6.11, 2026-10-05.

## The qml tool needs --transparent for a transparent window and -a widget for a tray icon

`Window { color: "transparent" }` gets an alpha channel only when the tool was started with
`--transparent` (it sets `QQuickWindow::setDefaultAlphaBuffer`); without it the window is
opaque where the platform needs the format up front. And `Qt.labs.platform`'s
`SystemTrayIcon` and `Menu` print "No native SystemTrayIcon implementation available. Qt
Labs Platform requires Qt Widgets" under the default `QGuiApplication`: `qml -a widget` runs
a `QApplication` and the native tray appears. `win/service/ui.py` builds both command lines.
Offscreen on Linux the error is what was seen; the tray itself is the desktop's check.
Qt 6.11, 2026-10-05.

## A QML-declared enum reads unscoped, like a C++ Q_ENUM

`enum Roles { SensorId = 256, Value }` in `SensorDataModel.qml` is readable as
`Sensors.SensorDataModel.SensorId` — without the enum's name — exactly as the C++ model's
`Q_ENUM` is read in `MonitorData.qml`, and as `Sensors.SensorDataModel.Roles.SensorId` too.
That is what lets a QML-only module stand in for `org.kde.ksysguard.sensors` and
`org.kde.plasma.core` (`PlasmaCore.Dialog.PopupMenu`, `PlasmaCore.Types.TopEdge`) without
touching the shared files. Qt 6.10 and 6.11, 2026-10-05.

## pkill by pattern kills the shell that typed it

`pkill -f "fake_service.py 18788"` matched the command line of the shell running the
`pkill` itself and killed it (exit 144), the fake service with it. The project's rule
"never pkill by pattern" stands for one more reason; a process started for a check is stopped
by the pid written down when it was started. 2026-10-05.

## A frozen module's __file__ is not where it was in the tree: the first zip looked for C:\spectrum\relay.py

The service's modules found the repository from themselves: `Path(__file__).parents[2]`
in `win/service/server.py` is the tree's root, and `spectrum/relay.py` and the rest were
relative to it. Frozen by PyInstaller the same modules sit in `_internal/` beside
`plaintop.exe`, one level up and one level over from where they were, and the first run of
the zip on the user's desk died in a message box: `FileNotFoundError:
…\plaintop-win\spectrum\relay.py`, then `C:\spectrum\relay.py` after the folder was moved
(the path climbed past the root). A `--noconsole` exe has no stderr, so the traceback is
that box and nothing else. Every path now goes through `win/service/paths.py`: the root is
`PLAINTOP_ROOT` when set, the exe's own folder when `sys.frozen`, the tree otherwise, and
each file has its two layouts listed (`calendar/package/contents/code/notes.py` or
`calendar/notes.py`). A stand runs the service against a folder laid out like the zip with
`PLAINTOP_ROOT`, and the CI job unzips what it built and runs `plaintop.exe` itself
(`PLAINTOP_NO_HOSTS=1`) before the artifact is kept. That step's first run found the next
one: `/holidays` answered `FileNotFoundError: No translation file found for domain` — the
`holidays` package names its days through gettext catalogs under `holidays/locale/`, data
that `--collect-submodules` does not pack; `--collect-data holidays` (and `tzdata`) does,
and `holidays_win.py` falls back to the country's own names when a catalog is missing.
2026-10-05.

## On Windows "monospace" is no font family: Qt draws Segoe UI, and the columns wander

The hosts fell back to `font.family: "monospace"` when the setting's family was not
installed — a fontconfig alias that every Linux resolves to a fixed-pitch face. Windows
has no such alias: Qt finds no family of that name and substitutes the default UI font,
Segoe UI. The views lay their columns out in characters (a name padded to N, a bar of M
cells, a week of 3-character days), so on the first desk, without the Nerd font, the
monitor's percentages wandered line by line and the calendar's row with the bracketed
day shifted. `WidgetWindow.fixedFace(key)` now takes the setting's family when it is
installed and else the first installed of a list (JetBrainsMono Nerd Font Mono, Cascadia
Mono, Consolas, Lucida Console, Courier New, the Linux faces, "monospace" last);
`Qt.fontFamilies()` is the test. The Nerd font still has to be installed for the icons.
2026-10-05.

## lscpu's threads per core is wrong for a hybrid CPU: CPU(s) is the count

`parseLscpu` multiplied *Socket(s) × Core(s) per socket × Thread(s) per core* for the
thread count. A hybrid Intel CPU has no whole number of threads per core: an i7-14700
has 8 P-cores with two threads and 12 E-cores with one — 20 cores, 28 threads — and
Linux `lscpu` prints *Thread(s) per core: 2* for it, so the Plasma widget would have
said 20c/40t; the Windows emulation divided the other way (28 // 20 = 1) and the desk
read 20c/20t. `lscpu` also prints *CPU(s): 28*, the count itself: the parser takes that
line when it is there and the product only without it, and `exec_win.lscpu` prints it.
2026-10-05.

## A DragHandler in an item above a MouseArea swallows the press; on the ancestor it lets the click through and takes the drag

The window's drag was a MouseArea under the view, so only the bare pixels dragged and a
calendar or a monitor full of mouse areas "barely moved". The right tool is a
`DragHandler` with `target: null` and `onActiveChanged: if (active) startSystemMove()` —
a handler takes the press passively, lets a click reach the view's own areas, and takes
the grab over from them once the drag threshold is crossed (its default
`grabPermissions` allow that). But it has to belong to an *ancestor* of those areas: put
in a sibling item above the view, it swallows the press and nothing below gets it
(probed on Qt 6.8 and 6.10 with qmltestrunner: presses 0 vs 1). Declared directly in a
`Window`, a handler is parented to the content item, the ancestor of everything — that
is where `WidgetWindow` keeps it. 2026-10-05.

## The loopback of the default output hears silence while the music plays elsewhere

The capture opened the WASAPI loopback of `default_speaker()` and, on the desk, `/state`
said `source: Headset Earphone (Jabra EVOLVE 20 MS)`, 196 frames, then nothing for six
minutes while the music played: Windows renders a program's sound where the program, or
the per-app output in the sound settings, sends it, and a USB headset was the default.
The loopback of a silent output is a stream of zeros — exactly what a silent desk gives,
so nothing looked wrong from inside. `SoundcardBackend` now takes the outputs in turn,
the default first; `Capture._doze`, which reopens the stream once a second while it is
silent, asks for the next output each time, so the spectrum follows the sound within a
few seconds and `source` names the output it found. `PLAINTOP_CAPTURE` pins it. 2026-10-05.

## The GPU counters list the software adapter too, and three sources have three orders: the LUID is the key

The first GPU block on the desk showed three cards for two: `GP0` with nvidia-smi's
temperature and memory, `GP1` named "NVIDIA T600" with 4.0/4.0 GB, `GP2` nameless with
3.2/15.8 GB — the T600's real figures (3.0 dedicated + 0.2 shared), computed as an
integrated GPU because the third index had no registry entry. `GPU Adapter Memory` has an
instance for the Microsoft Basic Render Driver as well, so the counters' LUIDs numbered
three; the registry's display class and nvidia-smi number their own way, and matching by
index joined the wrong figures. DXGI is the join: `IDXGIFactory1::EnumAdapters1` gives
each adapter's LUID — the same one the counters spell as `luid_0x<high>_0x<low>` — with
its name, dedicated memory, shared limit and a flag for the software adapter; three
vtable calls through ctypes (`CreateDXGIFactory1`, slot 12, slot 10). nvidia-smi's row is
matched by the card's name. 2026-10-05.

## A bare qml window's requests stayed offline on a corporate network; the service fetches for it

The weather stayed "offline · no data yet" on the desk, a corporate machine, through two
runs. The view asks its sources with `XMLHttpRequest` straight from the window, which on
Plasma is the point (decision 10): a plain `qml.exe` window takes neither the proxy from
the system's settings nor the corporate root certificate from the system's store, as far
as the desk showed — the exact cause was not pinned down, and does not need to be: the
service's Python reads the registry proxy and loads the Windows certificate store, so
`/fetch` relays the request as it came, headers and status included, and the shared view
got one property, `requestPrefix`, empty on Plasma, that the Windows host points at it.
Verified in CI: the frozen exe fetched an Open-Meteo forecast through `/fetch`. Not
covered: a proxy named only by a PAC script (`HTTPS_PROXY` then). 2026-10-05.

## psutil's process walk opens every process: 1.5 s for 370 of them behind a security agent

The monitor's process list, `psutil.process_iter([..., "memory_info"])`, costs far more
than its size suggests. Measured on a corporate Windows 11 machine: **1.5–2.0 s** for 370
processes, every time, at one call a second — a third of a core before anything is drawn,
and the single largest cost in the whole service. psutil reads each process with
`OpenProcess`/`GetProcessTimes`/`GetProcessMemoryInfo`, and a security agent in the path
turns each of those into real work; the same call takes ~50 ms on an idle runner. The
replacement is `NtQuerySystemInformation(SystemProcessInformation)`: one call, no handle
opened, the whole machine's list — **10 ms** for the same 370. The lesson is not "native is
faster" but "an API whose cost is per-object is poison in a one-second loop on a managed
machine"; measure it, do not trust its reputation as cheap. 2026-10-21.

## NtQuerySystemInformation's `ImageName.Buffer` points into the buffer you passed

The `SYSTEM_PROCESS_INFORMATION` entries are walked by `NextEntryOffset`, and the usual
`ctypes.Structure.from_buffer(buf, offset)` works — but `ImageName` is a `UNICODE_STRING`
whose `Buffer` is an absolute pointer *into the same buffer*, so `ctypes.wstring_at` only
works because the buffer lives in this process and is writable. Keep the buffer alive for
the whole walk (`from_buffer` does not own it), give it a `length // 2` character count
(the `Length` is bytes), and grow it on `STATUS_INFO_LENGTH_MISMATCH` (0xC0000004) rather
than guessing a size. The struct's x64 offsets are asserted by `tests/win_service.py`
(`UniqueProcessId` at 80, `WorkingSetSize` at 144, …): a missing field in the middle shifts
everything after it and would silently publish another process's memory. 2026-10-21.

## psutil's network calls are the priciest thing left in a second

After the process walk was moved off, the tick's cost is dominated by
`net_io_counters(pernic=True)` (~9 ms), `net_if_stats()` (~13 ms) and `net_if_addrs()`
(~11 ms) — again per-adapter work behind the same agent, ~30 ms together on a machine with
six adapters. So the network lines are read every five seconds and the adapter facts (names,
addresses, up/down) every minute, the lines republished unchanged between reads: the rates
stay honest because the delta is taken over the real gap, not over one second. The rest of
the tick (cpu, memory, disk, battery) is ~1 ms and stays at one second. 2026-10-21.

## A QML property bound in a component cannot be set from outside; the one-process shell destroys instead

`WidgetWindow` binds `visible: ready` (settings arrived). A shell that wants to hide a
widget window cannot `obj.visible = false` and later expect the binding back — the first
assignment breaks the binding for good, and the window never shows itself again. So
`win/host/shell.qml` creates a window when `GET /ui` says the widget is shown and
`destroy()`s it when it is not; there is no hidden state to get out of sync. (The same trap
sits under any `onXChanged` handler that writes the property it watches.) 2026-10-21.

## The `qml` tool loads one translation file, so one engine needs one catalog

`qml.exe -translation <file>` installs a single translator, and each widget's strings come
from its own catalog (`plaintop`, `plainspectrum`, … — the `plasma_applet_*.po` domains).
With every widget in one engine the shell would speak only one domain's language (or none)
— so `win/build.py` also builds `plaintop-all_<lang>.qm` by handing `lconvert` all five
`.po` files at once. It is advisory: a language that will not merge leaves the one-process
shell in English while the per-widget path keeps its own catalog. 2026-10-21.

## The monitor's seconds come out of step because the lines are rebuilt on a timer, not on the second

The clock is `new Date()` at the moment `MonitorData` rebuilds its lines, and that moment is
the monitor's own *Interval* setting (`monitor.rate`): a 1000 ms timer fires every second but
at whatever phase it was started, so the second shown can lag by almost a whole one and
occasionally skip one — "the seconds don't land", as the desk put it. The cure is the knob
the page already has: 500 ms or less puts the seconds on the second, and the 200 ms floor is
visibly exact. Measured on the desk's machine, 2026-10-22.

## A rate read once at startup makes its own setting a lie

`processInterval` and the capture's frames a second were read once, when the service was
built (`server.main`), while the settings page offered both — so turning the top-process
list down to a second, or the spectrum down to six frames, changed nothing until the service
was restarted: measured, 1 s in the settings still gave two walks in ten ticks. What the port
does now is `settings_store.LiveSettings`: a reader asks the store at most once a second (the
store re-reads the ini only when its modification time moved), and the sampler, the capture,
the GPU reader and the LHM reader take their numbers from it. Verified after the change:
`processInterval` 1 → ten walks in ten ticks; `dataRate` 6 → `/state`'s `fps` 20.0 → 6.0,
with nothing restarted. A knob the user can turn has to be a knob the running code reads.
2026-10-22.

## The visualizer's smoothing animation is the whole cost of the ring

With `smoothMs` 70 and twenty data frames a second, every one of the 160 bars restarts a
70 ms height animation twenty times a second, so the scene is repainted at the display's
rate instead of the data's — and the ring alone, in its own process with the music playing,
measured **26% of one core**. `smoothMs` 40 / 30 / 15 / 0 gave 20.7 / 23.0 / 12.5 / 13.7%
(the middle numbers are noisy; the cliff is at zero). The data rate is *not* the cost: the
monitor's `Interval` 1000 → 5000 ms moved its CPU by nothing at all (3.99 → 3.67%). Hence the
spectrum page's *Performance* preset — frames a second, bars, smoothing and the idle rate
written at once — and the Windows default `smoothMs: 0`. The service's own capture is the
other half: 20 frames a second inside it measured ~7% of a core, which is why the preset is
what it follows. 2026-10-22.

## A missing loopback library is what a silent spectrum is

With neither `soundcard` nor `pyaudiowpatch` installed, the service has no capture at all:
`/state` says `backend: "none"`, `source: "(no capture)"`, the frames are zeros, and the ring
shows its own notice about it. One `pip install soundcard` later the same machine gave
`backend: "soundcard"`, the default output as its source, the auto-gain climbing to +45 dB
and `/bands` twenty times a second with real values (the widget polls it that often, so the
ring is alive). A CI-built zip already carries the library, because `check.yml` installs it
before `win/package.py` looks at what is installed. If the music plays on another output, the
service finds it by itself — `GET /devices` lists every output's peak, and
`PLAINTOP_CAPTURE=<part of a name>` pins one. 2026-10-22.

## On a managed network a proxy may answer 503 to 127.0.0.1 — for Python and curl, not for Qt

On the desk's machine `HTTP_PROXY`/`HTTPS_PROXY` point at `http://192.168.5.100:10808`, and
`urllib.request.proxy_bypass('127.0.0.1')` answers **False** there: every `urllib` and
`curl.exe` request to the local service came back *503 with an empty body*, which reads
exactly like a broken service. `Invoke-WebRequest` (WinHTTP) answered 200 on the same URL,
and the QML hosts — which ask through Qt's own stack — were never affected: one session's
`/settings/<widget>` count was 906 and `/bands` 1669. So when a client says 503 and
Task Manager says the service is alive, look at the proxy before the code: use a client that
bypasses it, or `http.client.HTTPConnection` on the socket, which consults no environment at
all. 2026-10-22.

## polib rewrites a whole catalog, and re-encodes what was in it

The machine had no gettext, so adding nine window strings to `po/*.po` looked like a job for
`pip install polib` and `POFile.save()`. It writes valid syntax — and it also **re-encoded
the file's existing non-ASCII**: the catalogs are UTF-8 with CRLF, polib read them with the
locale's encoding, and every «…», «—» and «“”» came back double-encoded
(`E2 80 A6` → `C3 A2 E2 82 AC C2 A6`), so no such entry matched its source string any more.
Four catalogs, ~90 lines, reverted with `git checkout`. What is safe without xgettext:
**append** the entries as bytes with the file's own endings and encoding
(`io.open(path, "ab")`), and check them by reading the file back with
`polib.pofile(path, encoding="utf-8")` and compiling it in memory (`to_binary()` — what
`msgfmt` does), then run `po/extract.py` where gettext exists so the file comes back
canonical. The same mistake is one keystroke away with anything that rewrites a file whose
encoding it does not know: PowerShell's `Get-Content -Raw | Set-Content -Encoding UTF8` did
it to a test file the same day (every `✓` became `âœ“`, a 21-line change became 104), so check
for mojibake after any such edit and prefer a tool that appends or writes UTF-8 explicitly.
2026-10-22.
