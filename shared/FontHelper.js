.pragma library

var MONO_PATTERN = /(mono|console|consolas|courier|hack|fira ?code|jetbrains|iosevka|cascadia|source ?code|terminus|inconsolata|victor|meslo|fantasque|hermit|monoid|mononoki|profont|agave|sarasa|nfm|nerd font mono|fixed)/i;

function resolveFace(family) {
    var name = String(family || "").trim();
    if (name.length > 0 && Qt.fontFamilies().includes(name))
        return name;
    return "monospace";
}

function monospaceFamilies(current, includeAll) {
    var all = Qt.fontFamilies();
    var cur = String(current || "").trim();
    var out = ["monospace"];
    var seen = ({ "monospace": true });
    if (cur.length > 0 && !seen[cur]) {
        out.push(cur);
        seen[cur] = true;
    }
    var rest = [];
    for (var i = 0; i < all.length; i++) {
        var f = String(all[i]);
        if (seen[f]) continue;
        if (includeAll === true || MONO_PATTERN.test(f)) {
            rest.push(f);
            seen[f] = true;
        }
    }
    rest.sort(function(a, b) { return a.toLowerCase().localeCompare(b.toLowerCase()) });
    return out.concat(rest);
}
