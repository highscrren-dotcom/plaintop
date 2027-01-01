#!/usr/bin/env bash
# Install the five widgets, check them, pack them, release them.
#
# Source of truth: shared/, palettes/, schema/, and monitor/, spectrum/, player/, weather/,
# calendar/. Copies flow into */package/contents/ui/ at prepare/pack time, never back.
set -uo pipefail
cd "$(dirname "$0")"
REPO=$PWD
PLASMOID_ID="org.s1dd1.plaintop"
PLASMOID_SRC="$REPO/monitor/package"
PLASMOID_DEST="$HOME/.local/share/plasma/plasmoids/$PLASMOID_ID"
SPECTRUM_ID="org.s1dd1.plainspectrum"
SPECTRUM_SRC="$REPO/spectrum"
SPECTRUM_DEST="$HOME/.local/share/plasma/plasmoids/$SPECTRUM_ID"
PLAYER_ID="org.s1dd1.plainplayer"
PLAYER_SRC="$REPO/player/package"
PLAYER_DEST="$HOME/.local/share/plasma/plasmoids/$PLAYER_ID"
WEATHER_ID="org.s1dd1.plainweather"
WEATHER_SRC="$REPO/weather/package"
WEATHER_DEST="$HOME/.local/share/plasma/plasmoids/$WEATHER_ID"
CALENDAR_ID="org.s1dd1.plaincalendar"
CALENDAR_SRC="$REPO/calendar/package"
CALENDAR_DEST="$HOME/.local/share/plasma/plasmoids/$CALENDAR_ID"
PRINTER_ID="org.s1dd1.plainprinter"
PRINTER_SRC="$REPO/printer"
PRINTER_DEST="$HOME/.local/share/plasma/plasmoids/$PRINTER_ID"
RELAY_DEST="$HOME/.local/share/plainspectrum"
PRINTER_RELAY_DEST="$HOME/.local/share/plainprinter"
UNIT_DEST="$HOME/.config/systemd/user"

red()  { printf '\033[31m%s\033[0m\n' "$*"; }
grn()  { printf '\033[32m%s\033[0m\n' "$*"; }
dim()  { printf '\033[2m%s\033[0m\n' "$*"; }

# Copy unified shared/ components and settings UI into a widget package's ui/ tree.
prepare_shared() {
    local dest=$1
    mkdir -p "$dest/config"
    cp "$REPO/shared/"*.js "$REPO/shared/"*.qml "$dest/" \
        || { red "  ✗ shared UI files were not copied to $dest"; return 1; }
    cp "$REPO/shared/config/"*.qml "$dest/config/" \
        || { red "  ✗ shared config files were not copied to $dest/config"; return 1; }
}

monitor_prepare() {
    prepare_shared "$PLASMOID_SRC/contents/ui" || return 1
    cp "$REPO/monitor/shared/"*.qml "$PLASMOID_SRC/contents/ui/" \
        || { red "  ✗ monitor shared files were not copied"; return 1; }
    if ! python3 "$REPO/monitor/generate.py"; then
        red "  ✗ the description in schema/ failed validation — package not updated"; return 1
    fi
    python3 "$REPO/po/build.py" plasma_applet_org.s1dd1.plaintop "$PLASMOID_SRC/contents/locale" || return 1
}

spectrum_prepare() {
    prepare_shared "$SPECTRUM_SRC/package/contents/ui" || return 1
    cp "$SPECTRUM_SRC/shared/Ring.qml" "$SPECTRUM_SRC/shared/Spectrum.qml" \
        "$SPECTRUM_SRC/package/contents/ui/" || { red "  ✗ spectrum shared files were not copied"; return 1; }
    cp "$REPO/player/shared/PlayerView.qml" "$SPECTRUM_SRC/package/contents/ui/" \
        || { red "  ✗ player/shared/PlayerView.qml was not copied"; return 1; }
    mkdir -p "$SPECTRUM_SRC/package/contents/code"
    cp "$SPECTRUM_SRC/relay.py" "$SPECTRUM_SRC/plainspectrum-relay.service" \
        "$SPECTRUM_SRC/package/contents/code/" || { red "  ✗ relay files were not bundled"; return 1; }
    python3 "$REPO/po/build.py" plasma_applet_org.s1dd1.plainspectrum "$SPECTRUM_SRC/package/contents/locale" || return 1
}

player_prepare() {
    prepare_shared "$PLAYER_SRC/contents/ui" || return 1
    cp "$REPO/player/shared/"*.qml "$PLAYER_SRC/contents/ui/" \
        || { red "  ✗ player shared files were not copied"; return 1; }
    python3 "$REPO/po/build.py" plasma_applet_org.s1dd1.plainplayer "$PLAYER_SRC/contents/locale" || return 1
}

weather_prepare() {
    prepare_shared "$WEATHER_SRC/contents/ui" || return 1
    python3 "$REPO/po/build.py" plasma_applet_org.s1dd1.plainweather "$WEATHER_SRC/contents/locale" || return 1
}

calendar_prepare() {
    prepare_shared "$CALENDAR_SRC/contents/ui" || return 1
    python3 "$REPO/po/build.py" plasma_applet_org.s1dd1.plaincalendar "$CALENDAR_SRC/contents/locale" || return 1
    rm -rf "$CALENDAR_SRC/contents/code/__pycache__"
}

printer_prepare() {
    prepare_shared "$PRINTER_SRC/package/contents/ui" || return 1
    cp "$PRINTER_SRC/shared/PrinterView.qml" "$PRINTER_SRC/package/contents/ui/" \
        || { red "  ✗ printer shared files were not copied"; return 1; }
    mkdir -p "$PRINTER_SRC/package/contents/code"
    cp "$PRINTER_SRC/relay.py" "$PRINTER_SRC/setup.py" "$PRINTER_SRC/plainprinter-relay.service" \
        "$PRINTER_SRC/package/contents/code/" || { red "  ✗ printer relay files were not bundled"; return 1; }
    python3 "$REPO/po/build.py" plasma_applet_org.s1dd1.plainprinter "$PRINTER_SRC/package/contents/locale" || return 1
}

plasmashell_ready() {
    local i cmd
    cmd=$(command -v qdbus6 || command -v qdbus || true)
    [ -n "$cmd" ] || return 1
    for i in $(seq 1 30); do
        "$cmd" org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript 'print(1)' \
            >/dev/null 2>&1 && return 0
        sleep 1
    done
    return 1
}

spectrum_relay_deploy() {
    mkdir -p "$RELAY_DEST" "$UNIT_DEST"
    install -m 755 "$SPECTRUM_SRC/relay.py" "$RELAY_DEST/relay.py" && echo "  → $RELAY_DEST/relay.py"
    install -m 644 "$SPECTRUM_SRC/plainspectrum-relay.service" "$UNIT_DEST/" \
        && echo "  → $UNIT_DEST/plainspectrum-relay.service"
    systemctl --user daemon-reload
    systemctl --user enable --now plainspectrum-relay.service >/dev/null 2>&1
    systemctl --user restart plainspectrum-relay.service
    sleep 2
    if systemctl --user --quiet is-active plainspectrum-relay.service; then
        grn "  ✓ relay service is running"
    else
        red "  ✗ relay service did not come up — journalctl --user -u plainspectrum-relay"; return 1
    fi
}

printer_relay_deploy() {
    mkdir -p "$PRINTER_RELAY_DEST" "$UNIT_DEST"
    install -m 755 "$PRINTER_SRC/relay.py" "$PRINTER_RELAY_DEST/relay.py" && echo "  → $PRINTER_RELAY_DEST/relay.py"
    install -m 644 "$PRINTER_SRC/plainprinter-relay.service" "$UNIT_DEST/" \
        && echo "  → $UNIT_DEST/plainprinter-relay.service"
    systemctl --user daemon-reload
    systemctl --user enable --now plainprinter-relay.service >/dev/null 2>&1
    systemctl --user restart plainprinter-relay.service
    sleep 2
    if systemctl --user --quiet is-active plainprinter-relay.service; then
        grn "  ✓ printer relay service is running"
    else
        red "  ✗ printer relay service did not come up — journalctl --user -u plainprinter-relay"; return 1
    fi
}

widget_deploy() {
    local title=$1 id=$2 src=$3 dest=$4 prepare_fn=$5 extra_fn=${6:-}
    echo "== $title"
    if ! command -v kpackagetool6 >/dev/null; then
        red "  ✗ kpackagetool6 not found — cannot install the widget"; return 1
    fi
    "$prepare_fn" || return 1
    local mode=--install err
    [ -d "$dest" ] && mode=--upgrade
    if err=$(kpackagetool6 --type Plasma/Applet "$mode" "$src" 2>&1); then
        grn "  ✓ $id ($mode)"
    else
        red "  ✗ $id — $mode failed: $err"; return 1
    fi
    if [ -n "$extra_fn" ]; then
        "$extra_fn" || return 1
    fi
    [ -f "$HOME/.config/autostart/plaintop-window.desktop" ] && [ "$id" = "$PLASMOID_ID" ] \
        && red "  ⚠ ~/.config/autostart/plaintop-window.desktop remains from the retired window host — delete it"
    [ -f "$HOME/.config/autostart/plainspectrum-window.desktop" ] && [ "$id" = "$SPECTRUM_ID" ] \
        && red "  ⚠ ~/.config/autostart/plainspectrum-window.desktop remains from the retired window host — delete it"
    return 0
}

shell_restart() {
    # plasmashell caches package QML until restarted.
    if systemctl --user --quiet is-active plasma-plasmashell.service; then
        systemctl --user restart plasma-plasmashell.service && grn "  ✓ plasmashell restarted"
    else
        dim "  plasmashell is not under systemd — restart the shell yourself"
    fi
}

widget_place() {
    local id=$1 n cmd wid
    n=$(grep -c "^plugin=$id$" "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc" 2>/dev/null || true)
    if [ "${n:-0}" -gt 0 ]; then
        dim "  $id: already on the desktop — leaving its place alone"
        return 0
    fi
    plasmashell_ready || { red "  ✗ plasmashell does not respond — add $id by hand"; return 1; }
    cmd=$(command -v qdbus6 || command -v qdbus)
    wid=$("$cmd" org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \
        "print(desktops()[0].addWidget(\"$id\").id)" 2>/dev/null | tr -dc '0-9')
    [ -n "$wid" ] && grn "  ✓ added $id to the desktop (id=$wid)" || red "  ✗ could not add $id to the desktop"
}

widget_install() {
    local id=$2
    widget_deploy "$@" || return 1
    shell_restart || return 1
    widget_place "$id"
}

install_all() {
    command -v cava >/dev/null || { echo "== Spectrum"; red "  ✗ cava is missing — install it first"; return 1; }
    widget_deploy "Plasmoid" "$PLASMOID_ID" "$PLASMOID_SRC" "$PLASMOID_DEST" monitor_prepare || return 1
    widget_deploy "Spectrum" "$SPECTRUM_ID" "$SPECTRUM_SRC/package" "$SPECTRUM_DEST" spectrum_prepare spectrum_relay_deploy || return 1
    widget_deploy "Player"   "$PLAYER_ID"   "$PLAYER_SRC"           "$PLAYER_DEST"   player_prepare || return 1
    widget_deploy "Weather"  "$WEATHER_ID"  "$WEATHER_SRC"          "$WEATHER_DEST"  weather_prepare || return 1
    widget_deploy "Calendar" "$CALENDAR_ID" "$CALENDAR_SRC"         "$CALENDAR_DEST" calendar_prepare || return 1
    echo "== Plasma Shell"
    shell_restart || return 1
    local id
    for id in "$PLASMOID_ID" "$SPECTRUM_ID" "$PLAYER_ID" "$WEATHER_ID" "$CALENDAR_ID"; do
        widget_place "$id"
    done
}

widget_status() {
    local title=$1 id=$2 src=$3 dest=$4
    shift 4
    echo "== $title"
    if [ ! -d "$dest" ]; then dim "  widget not installed"; return 0; fi
    local diff=0 f rel extra
    while IFS= read -r f; do
        rel=${f#"$src"/}
        cmp -s "$f" "$dest/$rel" || { red "  ≠ $rel — DIFFERS from the repo"; diff=1; }
    done < <(find "$src" -type f)
    for f in "$REPO/shared/"*.js "$REPO/shared/"*.qml; do
        cmp -s "$f" "$dest/contents/ui/$(basename "$f")" \
            || { red "  ≠ shared/$(basename "$f") — DIFFERS from the repo"; diff=1; }
    done
    for f in "$REPO/shared/config/"*.qml; do
        cmp -s "$f" "$dest/contents/ui/config/$(basename "$f")" \
            || { red "  ≠ shared/config/$(basename "$f") — DIFFERS from the repo"; diff=1; }
    done
    for extra in "$@"; do
        for f in "$extra/"*.qml; do
            [ -f "$f" ] || continue
            cmp -s "$f" "$dest/contents/ui/$(basename "$f")" \
                || { red "  ≠ ${extra#"$REPO"/}/$(basename "$f") — DIFFERS from the repo"; diff=1; }
        done
    done
    [ $diff -eq 0 ] && grn "  ✓ widget installed, files match the repo"

    if [ "$id" = "$SPECTRUM_ID" ]; then
        local relay_diff=0 pair
        for pair in "$SPECTRUM_SRC/relay.py:$RELAY_DEST/relay.py" \
                    "$SPECTRUM_SRC/plainspectrum-relay.service:$UNIT_DEST/plainspectrum-relay.service"; do
            cmp -s "${pair%%:*}" "${pair#*:}" \
                || { red "  ≠ $(basename "${pair#*:}") — relay differs from the repo: ./install.sh --spectrum"; relay_diff=1; }
        done
        [ $relay_diff -eq 0 ] && grn "  ✓ relay deployed, files match the repo"
        if systemctl --user --quiet is-active plainspectrum-relay.service; then
            local port
            port=$(grep -oE "PLAINSPECTRUM_PORT=[0-9]+" "$UNIT_DEST/plainspectrum-relay.service" 2>/dev/null | tail -1 | cut -d= -f2)
            port=${port:-8788}
            if curl -s --max-time 2 "http://127.0.0.1:$port/bands?bars=8" | grep -qE "^[0-9]+(,[0-9]+)*$"; then
                grn "  ✓ relay answers on port $port"
            else
                red "  ≠ service is running, but port $port returns no data"
            fi
        else
            dim "  relay service is not running"
        fi
    fi

    if [ "$id" = "$PRINTER_ID" ]; then
        local prel_diff=0 pair
        for pair in "$PRINTER_SRC/relay.py:$PRINTER_RELAY_DEST/relay.py" \
                    "$PRINTER_SRC/plainprinter-relay.service:$UNIT_DEST/plainprinter-relay.service"; do
            cmp -s "${pair%%:*}" "${pair#*:}" \
                || { red "  ≠ $(basename "${pair#*:}") — relay differs from the repo: ./install.sh --printer"; prel_diff=1; }
        done
        [ $prel_diff -eq 0 ] && grn "  ✓ relay deployed, files match the repo"
        if systemctl --user --quiet is-active plainprinter-relay.service; then
            local pport
            pport=$(grep -oE "PRINTER_RELAY_PORT=[0-9]+" "$HOME/.config/plainprinter/relay.env" "$UNIT_DEST/plainprinter-relay.service" 2>/dev/null | head -1 | cut -d= -f2)
            pport=${pport:-8789}
            if curl -s --max-time 2 "http://127.0.0.1:$pport/health" | grep -q '"ok": true'; then
                grn "  ✓ printer relay answers on port $pport"
            else
                red "  ≠ service is running, but port $pport returns no health data"
            fi
        else
            dim "  printer relay service is not running"
        fi
    fi

    local n
    n=$(grep -c "^plugin=$id$" "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc" 2>/dev/null || true)
    if [ "${n:-0}" -gt 0 ]; then grn "  ✓ added to the desktop (instances: $n)"
    else dim "  not added to the desktop"; fi
}

plasmoid_install() { widget_install "Plasmoid" "$PLASMOID_ID" "$PLASMOID_SRC" "$PLASMOID_DEST" monitor_prepare; }
spectrum_install() {
    command -v cava >/dev/null || { echo "== Spectrum"; red "  ✗ cava is missing — install it first"; return 1; }
    widget_install "Spectrum" "$SPECTRUM_ID" "$SPECTRUM_SRC/package" "$SPECTRUM_DEST" spectrum_prepare spectrum_relay_deploy
}
player_install()   { widget_install "Player" "$PLAYER_ID" "$PLAYER_SRC" "$PLAYER_DEST" player_prepare; }
weather_install()  { widget_install "Weather" "$WEATHER_ID" "$WEATHER_SRC" "$WEATHER_DEST" weather_prepare; }
calendar_install() { widget_install "Calendar" "$CALENDAR_ID" "$CALENDAR_SRC" "$CALENDAR_DEST" calendar_prepare; }
printer_install()  { widget_install "Printer" "$PRINTER_ID" "$PRINTER_SRC/package" "$PRINTER_DEST" printer_prepare printer_relay_deploy; }

pack() {
    echo "== Building .plasmoid → dist/"
    command -v kpackagetool6 >/dev/null || { red "  ✗ kpackagetool6 not found — cannot check the archives"; return 1; }
    monitor_prepare || return 1
    spectrum_prepare || return 1
    player_prepare || return 1
    weather_prepare || return 1
    calendar_prepare || return 1
    printer_prepare || return 1
    mkdir -p "$REPO/dist"
    PACKED=()
    local src name out root
    for src in "$PLASMOID_SRC" "$SPECTRUM_SRC/package" "$PLAYER_SRC" "$WEATHER_SRC" "$CALENDAR_SRC" "$PRINTER_SRC/package"; do
        name=$(python3 -c 'import json, sys
k = json.load(open(sys.argv[1]))["KPlugin"]
print(k["Name"] + "-" + k["Version"])' "$src/metadata.json") \
            || { red "  ✗ $src/metadata.json cannot be read"; return 1; }
        out="$REPO/dist/$name.plasmoid"
        rm -f "$out"
        (cd "$src" && python3 -m zipfile -c "$out" metadata.json contents) \
            || { red "  ✗ $out failed to build"; return 1; }
        root=$(mktemp -d)
        if kpackagetool6 --type Plasma/Applet --install "$out" --packageroot "$root" >/dev/null 2>&1; then
            grn "  ✓ dist/$name.plasmoid — installs"
            PACKED+=("$out")
        else
            red "  ✗ dist/$name.plasmoid built, but kpackagetool6 does not install it"; rm -rf "$root"; return 1
        fi
        rm -rf "$root"
    done
    pack_gnome || return 1
}

pack_gnome() {
    echo "== Building GNOME extension → dist/"
    command -v glib-compile-schemas >/dev/null || { red "  ✗ glib-compile-schemas not found — install glib2"; return 1; }
    command -v msgfmt >/dev/null || { red "  ✗ msgfmt not found — install gettext"; return 1; }
    python3 "$REPO/gnome/build.py" --pack --check || { red "  ✗ dist/plaintop-gnome.zip failed to build"; return 1; }
    [ -f "$REPO/dist/plaintop-gnome.zip" ] || { red "  ✗ dist/plaintop-gnome.zip missing"; return 1; }
    PACKED+=("$REPO/dist/plaintop-gnome.zip")
}

clicks_set() {
    local value=$1 human=$2
    echo "== Clicks"
    plasmashell_ready || { red "  ✗ plasmashell does not respond"; return 1; }
    local out cmd
    cmd=$(command -v qdbus6 || command -v qdbus)
    out=$("$cmd" org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "
var n = 0;
function applyList(widgets) {
  for (var i = 0; i < widgets.length; i++) {
    var w = widgets[i];
    if (w.type.indexOf(\"org.s1dd1.plain\") === 0) {
      w.currentConfigGroup = [\"General\"];
      w.writeConfig(\"clickThrough\", $value);
      w.reloadConfig();
      n++;
    }
  }
}
var ds = desktops(); for (var i = 0; i < ds.length; i++) applyList(ds[i].widgets());
var ps = panels(); for (var j = 0; j < ps.length; j++) applyList(ps[j].widgets());
print(n);" 2>/dev/null | tr -dc '0-9')
    if [ -n "$out" ] && [ "$out" -gt 0 ]; then
        grn "  ✓ $human — widgets affected: $out"
    else
        red "  ✗ no widgets found on the desktop"; return 1
    fi
}

palette() {
    local command=$1 name=${2:-}
    echo "== Palette"
    [ -n "$name" ] || { python3 "$REPO/palettes/palette.py" list; return 1; }
    plasmashell_ready || { red "  ✗ plasmashell does not respond"; return 1; }
    python3 "$REPO/palettes/palette.py" "$command" "$name"
}

style_apply() {
    local name=${1:-}
    echo "== Style"
    [ -n "$name" ] || { python3 "$REPO/palettes/palette.py" styles; return 1; }
    plasmashell_ready || { red "  ✗ plasmashell does not respond"; return 1; }
    python3 "$REPO/palettes/palette.py" apply-style "$name"
}

styles_list() {
    echo "== Styles"
    python3 "$REPO/palettes/palette.py" styles
}

run_qml_stand() {
    local title=$1 qml=$2 ok_msg=$3
    echo "== $title"
    local runner=/usr/lib/qt6/bin/qmltestrunner
    if [ ! -x "$runner" ]; then
        red "  ✗ $runner is missing (package qt6-declarative)"; return 1
    fi
    local out rc
    out=$(QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen "$runner" -input "$REPO/$qml" 2>&1); rc=$?
    printf '%s\n' "$out" | grep -vE 'detached root|GC memory statistics|unloaded library|propertyCache' | sed 's/^/  /'
    if [ $rc -eq 0 ]; then
        grn "  ✓ $ok_msg"
    else
        red "  ✗ the stand failed (exit $rc)"
    fi
    return $rc
}

check_passthrough() { run_qml_stand "Click-through stand" "tests/passthrough.qml" "disabled, the container hands both buttons over — the widgets' assumption holds"; }
check_monitor()     { run_qml_stand "Monitor line stand" "tests/monitor.qml" "the lines come out as the blocks say"; }
check_weather()     { run_qml_stand "Weather sources stand" "tests/weather.qml" "every source parses and builds as the stand says"; }
check_styles() {
    monitor_prepare || return 1
    spectrum_prepare || return 1
    player_prepare || return 1
    weather_prepare || return 1
    calendar_prepare || return 1
    printer_prepare || return 1
    echo "== Qt 6.8 / Plasma 6.3 QML compatibility"
    python3 "$REPO/tests/qml_compat.py" || { red "  ✗ Qt 6.8 / Plasma 6.3 QML compatibility check failed"; return 1; }
    run_qml_stand "Styles & QML stand" "tests/styles.qml" "all 11 styles, 25 palettes and prepared QML components passed"
}

check_printer() {
    printer_prepare || return 1
    echo "== Printer Python stands"
    python3 -m unittest discover -s "$REPO/tests" -p 'test_printer_*.py' -v \
        && grn "  ✓ printer smoke & relay tests passed" \
        || { red "  ✗ printer Python tests failed"; return 1; }
    run_qml_stand "Printer view stand" "tests/printer.qml" "printer view formats, toggles previews, shows AMS, and renders all styles"
}

check_notes() {
    echo "== Calendar notes stand"
    python3 "$REPO/tests/notes.py" && grn "  ✓ notes.py does what the stand says" || { red "  ✗ the stand failed"; return 1; }
}

check_relay() {
    echo "== Relay stand"
    python3 "$REPO/tests/relay.py" && grn "  ✓ relay.py folds, resamples and configures as the stand says" || { red "  ✗ the stand failed"; return 1; }
}

release() {
    local version=${1:-}
    [ -n "$version" ] || { red "  ✗ usage: $0 --release VERSION   (e.g. 0.5 → tag v0.5)"; return 1; }
    echo "== Release v$version"
    command -v gh >/dev/null || { red "  ✗ gh (the GitHub CLI) is missing"; return 1; }
    gh auth status >/dev/null 2>&1 || { red "  ✗ gh is not signed in — run: gh auth login"; return 1; }
    [ -z "$(git status --porcelain)" ] || { red "  ✗ the working tree is not clean — commit first"; return 1; }
    [ "$(git rev-parse --abbrev-ref HEAD)" = "main" ] || { red "  ✗ not on main"; return 1; }
    git rev-parse -q --verify "refs/tags/v$version" >/dev/null && { red "  ✗ the tag v$version exists"; return 1; }
    git fetch -q origin main || { red "  ✗ cannot reach origin"; return 1; }
    [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || { red "  ✗ main is not pushed, or behind origin — push first"; return 1; }
    pack || return 1
    (cd "$REPO/dist" && sha256sum "${PACKED[@]##*/}" > SHA256SUMS) || { red "  ✗ no checksums"; return 1; }
    local notes="$REPO/dist/RELEASE-v$version.md" f
    {
        echo "plaintop v$version — the six KDE Plasma 6 widgets (.plasmoid, also on the KDE Store) and the unified GNOME Shell extension (plaintop-gnome.zip)."
        echo
        echo "| Package | sha256 |"
        echo "|---|---|"
        for f in "${PACKED[@]}"; do
            printf '| %s | `%s` |\n' "$(basename "$f")" "$(sha256sum "$f" | cut -c1-64)"
        done
        echo
        echo 'KDE Plasma 6: install one with `kpackagetool6 --type Plasma/Applet --install NAME.plasmoid`, or through *Get New Widgets*.'
        echo 'GNOME Shell: install with `gnome-extensions install --force plaintop-gnome.zip` (log out and back in on Wayland, then run `gnome-extensions enable plaintop@s1dd1.org`).'
        echo 'When upgrading an existing Plasma widget, restart Plasma (`systemctl --user restart plasma-plasmashell.service` or log out and back in) so `plasmashell` drops the cached QML from the previous version.'
        echo 'What changed — docs/STORE.md (per widget) and docs/JOURNAL.md.'
    } > "$notes"
    git tag -a "v$version" -m "plaintop v$version" || return 1
    git push -q origin "v$version" || { red "  ✗ the tag did not push"; return 1; }
    gh release create "v$version" "${PACKED[@]}" "$REPO/dist/SHA256SUMS" \
        --title "plaintop v$version" --notes-file "$notes" || { red "  ✗ gh release create failed — the tag is pushed, create the release by hand"; return 1; }
    grn "  ✓ released v$version: $(gh release view "v$version" --json url -q .url 2>/dev/null)"
}

status() {
    widget_status "Plasmoid" "$PLASMOID_ID" "$PLASMOID_SRC" "$PLASMOID_DEST" "$REPO/monitor/shared"
    echo; widget_status "Spectrum" "$SPECTRUM_ID" "$SPECTRUM_SRC/package" "$SPECTRUM_DEST" "$SPECTRUM_SRC/shared" "$REPO/player/shared"
    echo; widget_status "Player" "$PLAYER_ID" "$PLAYER_SRC" "$PLAYER_DEST" "$REPO/player/shared"
    echo; widget_status "Weather" "$WEATHER_ID" "$WEATHER_SRC" "$WEATHER_DEST"
    echo; widget_status "Calendar" "$CALENDAR_ID" "$CALENDAR_SRC" "$CALENDAR_DEST"
    echo; widget_status "Printer" "$PRINTER_ID" "$PRINTER_SRC/package" "$PRINTER_DEST" "$PRINTER_SRC/shared"
}

deps() {
    local miss=0
    echo "== Dependencies"
    command -v kpackagetool6 >/dev/null && grn "  ✓ kpackagetool6" || { red "  ✗ kpackagetool6 (plasma-workspace)"; miss=1; }
    command -v msgfmt >/dev/null && grn "  ✓ msgfmt" || { red "  ✗ msgfmt (gettext, for the translations)"; miss=1; }
    command -v sensors >/dev/null && grn "  ✓ lm_sensors" || { red "  ✗ lm_sensors (temperatures and fan speeds)"; miss=1; }
    local fam; fam=$(fc-match -f '%{family}' 'JetBrainsMono Nerd Font Mono' 2>/dev/null)
    case "$fam" in
        *"JetBrainsMono Nerd Font Mono"*) grn "  ✓ font JetBrainsMono Nerd Font Mono" ;;
        *) red "  ✗ font JetBrainsMono Nerd Font Mono (ttf-jetbrains-mono-nerd)"; miss=1 ;;
    esac
    return $miss
}

usage() {
    cat <<EOF
Usage: $0 SWITCH

  --plasmoid | --spectrum | --player | --weather | --calendar | --printer   install one widget (and restart the shell)
  --all                          install/upgrade all five universal widgets and the spectrum relay (single shell restart)
  --status                       what is installed, what runs, what differs from the repo
  --deps                         the tools the widgets need
  --pack                         .plasmoid files into dist/, each test-installed
  --release VERSION              tag vVERSION, push it, GitHub release with the packages and checksums
  --clicks-on | --clicks-off     clicks through to the desktop, or the widgets take them
  --palette NAME | --palette-save NAME   colours of the widgets at once (palettes/)
  --styles | --style NAME        list or apply one of the 11 unified visual styles on desktop
  --check-passthrough | --check-monitor | --check-notes | --check-relay | --check-weather | --check-printer | --check-styles

One switch per call; installing several widgets means several calls — each restarts
plasmashell, and systemd rate-limits restarts (docs/GOTCHAS.md).
EOF
}

case "${1:-}" in
  --status)      status; exit 0 ;;
  --check-passthrough) check_passthrough; exit $? ;;
  --check-monitor) check_monitor; exit $? ;;
  --check-notes) check_notes; exit $? ;;
  --check-relay) check_relay; exit $? ;;
  --check-weather) check_weather; exit $? ;;
  --check-printer) check_printer; exit $? ;;
  --check-styles) check_styles; exit $? ;;
  --deps)        deps; exit $? ;;
  --plasmoid)    plasmoid_install; exit $? ;;
  --pack)        pack; exit $? ;;
  --release)     release "${2:-}"; exit $? ;;
  --spectrum)    spectrum_install; exit $? ;;
  --player)      player_install; exit $? ;;
  --weather)     weather_install; exit $? ;;
  --calendar)    calendar_install; exit $? ;;
  --printer)     printer_install; exit $? ;;
  --all)         install_all; exit $? ;;
  --clicks-off)  clicks_set false "widgets catch clicks (can be configured with the mouse)"; exit $? ;;
  --clicks-on)   clicks_set true "clicks pass through to the desktop"; exit $? ;;
  --palette)     palette apply "${2:-}"; exit $? ;;
  --palette-save) palette save "${2:-}"; exit $? ;;
  --styles)      styles_list; exit $? ;;
  --style)       style_apply "${2:-}"; exit $? ;;
  -h|--help|"")  usage; exit 0 ;;
  *)             red "unknown switch: $1"; usage; exit 1 ;;
esac
