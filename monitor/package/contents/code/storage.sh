#!/usr/bin/env bash
# Storage topology for the monitor widget, one line per entry: "key|field|…".
# Called once on block load:
#
#   mount|<target>|<pci_addr>   NVMe PCI address (e.g. 0000:01:00.0) for the mount's
#                               backing block device, or empty for non-NVMe volumes.
#   dsk|<label>                 Active physical drive summary (grouped "Nx Model"),
#                               NVMe first, excluding unmounted/removable/virtual disks.

set -o pipefail

# Part A: Mount -> NVMe PCI address
for m in "$@"; do
    src=$(timeout 3 df --output=source "$m" 2>/dev/null | tail -n 1)
    src=${src#"${src%%[![:space:]]*}"}
    src=${src%"${src##*[![:space:]]}"}
    if [ -z "$src" ] || [[ "$src" != /* ]] || [ ! -e "$src" ]; then
        continue
    fi
    dev=$(readlink -f "$src")
    base=$(basename "$dev")
    sys="/sys/class/block/$base"
    for _ in 1 2 3 4; do
        if [ -e "$sys/partition" ]; then
            sys=$(readlink -f "$sys/..")
        else
            slave=""
            for s in "$sys"/slaves/*; do
                if [ -e "$s" ]; then
                    slave=$(basename "$s")
                    break
                fi
            done
            if [ -n "$slave" ]; then
                sys="/sys/class/block/$slave"
            else
                break
            fi
        fi
    done
    addr=""
    if [[ "$(basename "$sys")" == nvme* ]] && [ -r "$sys/device/address" ]; then
        addr=$(cat "$sys/device/address" 2>/dev/null)
    fi
    printf 'mount|%s|%s\n' "$m" "$addr"
done

# Part B: Active physical disks for passport
lsblk -P -b -o NAME,PKNAME,TYPE,SIZE,TRAN,RM,UUID,MOUNTPOINT,MODEL 2>/dev/null | LC_ALL=C awk '
function getval(line, key,    re, s, p) {
    re = "(^|[[:space:]])" key "=\"[^\"]*\""
    if (match(line, re)) {
        s = substr(line, RSTART, RLENGTH)
        p = index(s, "=\"")
        return substr(s, p + 2, length(s) - p - 2)
    }
    return ""
}
function trim(s) {
    gsub(/^[[:space:]]+|[[:space:]]+$/, "", s)
    gsub(/[[:space:]]+/, " ", s)
    return s
}
function rootdisk(n,    c, h) {
    c = n
    h = 0
    while (pk[c] != "" && h++ < 8)
        c = pk[c]
    return c
}
function human_dec(b) {
    if (b >= 1e12) return sprintf("%.1f TB", b / 1e12)
    if (b >= 1e9)  return sprintf("%.0f GB", b / 1e9)
    return sprintf("%.0f MB", b / 1e6)
}
{
    n = getval($0, "NAME")
    if (n == "") next
    order[++tot] = n
    pk[n] = getval($0, "PKNAME")
    tp[n] = getval($0, "TYPE")
    sz[n] = getval($0, "SIZE") + 0
    tr[n] = getval($0, "TRAN")
    rm[n] = getval($0, "RM")
    uu[n] = getval($0, "UUID")
    mp[n] = getval($0, "MOUNTPOINT")
    md[n] = trim(getval($0, "MODEL"))
}
END {
    for (i = 1; i <= tot; i++) {
        n = order[i]
        if (mp[n] != "") {
            active[rootdisk(n)] = 1
            if (uu[n] != "")
                muuid[uu[n]] = 1
        }
    }
    for (i = 1; i <= tot; i++) {
        n = order[i]
        if (uu[n] != "" && (uu[n] in muuid))
            active[rootdisk(n)] = 1
    }
    for (pass = 1; pass <= 2; pass++) {
        for (i = 1; i <= tot; i++) {
            n = order[i]
            if (tp[n] != "disk" || !(n in active) || md[n] == "" || rm[n] == "1")
                continue
            if (n ~ /^(zram|loop|ram|sr|fd)/)
                continue
            is_nvme = (tr[n] == "nvme" || n ~ /^nvme/)
            if ((pass == 1 && !is_nvme) || (pass == 2 && is_nvme))
                continue
            k = md[n] "\034" sz[n]
            if (!(k in cnt)) {
                gorder[++ng] = k
                gmodel[k] = md[n]
                gsize[k] = sz[n]
            }
            cnt[k]++
        }
    }
    for (i = 1; i <= ng; i++) {
        k = gorder[i]
        label = gmodel[k]
        if (tolower(label) !~ /([0-9]+[[:space:]]*[kmgt]i?b|[0-9]{2,}g([^a-z0-9]|$))/ && gsize[k] > 0)
            label = label "  " human_dec(gsize[k])
        if (cnt[k] > 1)
            label = cnt[k] "x " label
        printf "dsk|%s\n", label
    }
}
'
