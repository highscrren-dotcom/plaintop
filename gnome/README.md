# GNOME Shell prototype

This is an experimental native GNOME Shell 51 extension, not a complete port of
plaintop. It displays the date, hostname, distribution, kernel, CPU usage, memory, swap,
load averages, root filesystem usage, network throughput, battery charge when available,
and uptime on the primary monitor. Network selection prefers the default IPv4 route,
then the interface with the most traffic; rates appear after the first sample. It is non-interactive and sits in the background layer. The five Plasma
widgets, sensor blocks, actions and translations have not yet been ported.
The native preferences panel supports text size, opacity, position on the primary
monitor, refresh interval, individual data visibility and restoring defaults. Desktop icon extensions may cover the text.

Install for the current user:

```sh
mkdir -p ~/.local/share/gnome-shell/extensions/plaintop@plaintop
cp -r gnome/plaintop@plaintop/. ~/.local/share/gnome-shell/extensions/plaintop@plaintop/
glib-compile-schemas --strict ~/.local/share/gnome-shell/extensions/plaintop@plaintop/schemas
gnome-extensions enable plaintop@plaintop
```

Log out and back in after installing or updating: GNOME Shell can cache extension
JavaScript even after disabling and enabling it. Disable with
`gnome-extensions disable plaintop@plaintop`. This prototype has not been tested
in a live GNOME session; compatibility with other Shell versions is not claimed.

Open preferences after installing and restarting the session:

```sh
gnome-extensions prefs plaintop@plaintop
```

Changes persist through GSettings and apply automatically without reinstalling.
Offsets are measured from the top-left of the primary monitor. Battery and network
rows appear only when their data is available. Disabling all rows hides the text;
preferences remain accessible using the command above.

Development checks:

```sh
glib-compile-schemas --strict gnome/plaintop@plaintop/schemas
gjs -m tests/gnome_readings.js
GSETTINGS_BACKEND=memory gjs -m tests/gnome_settings.js
```

Live verification still required: open preferences in GNOME Shell 51, change each
control, check persistence after logout, restore defaults, and disable/re-enable
the extension. The preferences follow the [GNOME preferences API](https://gjs.guide/extensions/development/preferences.html).
