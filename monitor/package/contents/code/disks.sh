#!/usr/bin/env bash
# Disk discovery and space usage for the monitor widget.
#
#   disks.sh --list                  Mounted real filesystems (for the settings picker),
#                                    one path per line, "/" first if present.
#   disks.sh [--auto] [MOUNT...]     Measure usage via df -B1 (supports spaces in paths),
#                                    one line per entry: "kind|size|used|pct|target",
#                                    where kind is "auto" (discovered) or "disk" (explicit).
#
# In --auto mode, boot/recovery mounts are skipped and mounts sharing the same backing
# device (e.g. Btrfs subvolumes) are collapsed to "/" (or the shortest path).

set -o pipefail

list_mode=0
auto_mode=0
explicit=()

for arg in "$@"; do
    case "$arg" in
        --list) list_mode=1 ;;
        --auto) auto_mode=1 ;;
        --) ;;
        "") ;;
        *) explicit+=("$arg") ;;
    esac
done

norm_path() {
    local p=$1
    p=${p#"${p%%[![:space:]]*}"}
    p=${p%"${p##*[![:space:]]}"}
    while [ "${#p}" -gt 1 ] && [[ "$p" == */ ]]; do
        p=${p%/}
    done
    printf '%s' "$p"
}

discover_mounts() {
    local mode=$1 # "list" or "auto"
    awk -v mode="$mode" '
    function unescape(s) {
        gsub(/\\040/, " ", s)
        gsub(/\\011/, "\t", s)
        gsub(/\\012/, "\n", s)
        gsub(/\\134/, "\\", s)
        return s
    }
    function norm(p) {
        sub(/^[[:space:]]+/, "", p)
        sub(/[[:space:]]+$/, "", p)
        while (length(p) > 1 && substr(p, length(p), 1) == "/")
            p = substr(p, 1, length(p) - 1)
        return p
    }
    function skip_fs(fs) {
        if (fs ~ /^(tmpfs|devtmpfs|proc|sysfs|cgroup|cgroup2|devpts|efivarfs|squashfs|overlay|autofs|mqueue|hugetlbfs|debugfs|tracefs|securityfs|pstore|configfs|fusectl|binfmt_misc|nsfs|ramfs|rpc_pipefs|nfsd|bpf|portal|fuse\.portal|fuse\.gvfsd-fuse|fuse\.doc|fuse\.xdg-document-portal|fuse\.kio-fuse|fuse\.revokefs)$/)
            return 1
        if (fs ~ /^fuse\..*AppImage/i)
            return 1
        return 0
    }
    function skip_target(t) {
        if (t ~ /^(\/tmp\/\.mount_|\/snap\/|\/var\/snap\/|\/run\/credentials\/|\/run\/docker\/|\/var\/lib\/docker\/|\/var\/lib\/containers\/)/)
            return 1
        if (t ~ /\/docker\/rootfs\//)
            return 1
        if (mode == "auto" && t ~ /^(\/boot|\/boot\/efi|\/efi|\/recovery)$/)
            return 1
        return 0
    }
    NF >= 3 {
        src = unescape($1)
        tgt = norm(unescape($2))
        fs = $3
        if (tgt == "" || skip_fs(fs) || skip_target(tgt))
            next
        if (src == "none" || src ~ /^\/dev\/(loop|ram|zram)/)
            next
        if (mode == "list") {
            if (!(tgt in seen_tgt)) {
                seen_tgt[tgt] = 1
                order[++n] = tgt
            }
            next
        }
        # Deduplicate by backing device source (Btrfs subvolumes share the same device).
        if (!(src in best_tgt)) {
            src_order[++ns] = src
            best_tgt[src] = tgt
        } else {
            cur = best_tgt[src]
            if (tgt == "/" || (cur != "/" && length(tgt) < length(cur)))
                best_tgt[src] = tgt
        }
    }
    END {
        if (mode == "list") {
            if ("/" in seen_tgt) print "/"
            for (i = 1; i <= n; i++)
                if (order[i] != "/") print order[i]
            exit
        }
        for (i = 1; i <= ns; i++) {
            t = best_tgt[src_order[i]]
            if (!(t in emitted)) {
                emitted[t] = 1
                res[++nr] = t
            }
        }
        if ("/" in emitted) print "/"
        for (i = 1; i <= nr; i++)
            if (res[i] != "/") print res[i]
    }
    ' /proc/self/mounts 2>/dev/null
}

if [ "$list_mode" -eq 1 ]; then
    discover_mounts list
    exit 0
fi

declare -A is_auto=()
declare -A seen_target=()
targets=()

if [ "$auto_mode" -eq 1 ]; then
    while IFS= read -r m; do
        [ -n "$m" ] || continue
        is_auto["$m"]=1
        if [ -z "${seen_target[$m]+x}" ]; then
            seen_target["$m"]=1
            targets+=("$m")
        fi
    done < <(discover_mounts auto)
    if [ "${#targets[@]}" -eq 0 ]; then
        is_auto["/"]=1
        seen_target["/"]=1
        targets+=("/")
    fi
fi

for raw in "${explicit[@]}"; do
    m=$(norm_path "$raw")
    [ -n "$m" ] || continue
    if [ -z "${seen_target[$m]+x}" ]; then
        seen_target["$m"]=1
        targets+=("$m")
    fi
done

[ "${#targets[@]}" -gt 0 ] || exit 0

declare -A emitted_row=()
while IFS='|' read -r size used pct target; do
    [ -n "$target" ] || continue
    target=$(norm_path "$target")
    [ -n "$target" ] || continue
    if [ -n "${emitted_row[$target]+x}" ]; then
        continue
    fi
    emitted_row["$target"]=1
    if [ -n "${is_auto[$target]+x}" ]; then
        kind="auto"
    else
        kind="disk"
    fi
    printf '%s|%s|%s|%s|%s\n' "$kind" "$size" "$used" "$pct" "$target"
done < <(
    timeout 5 df -B1 --output=size,used,pcent,target -- "${targets[@]}" 2>/dev/null \
    | LC_ALL=C awk '
        NR == 1 { next }
        {
            line = $0
            sub(/^[[:space:]]+/, "", line)
            if (match(line, /^[0-9]+[[:space:]]+[0-9]+[[:space:]]+[0-9]+%[[:space:]]+/)) {
                head = substr(line, 1, RLENGTH)
                tgt = substr(line, RLENGTH + 1)
                sub(/[[:space:]]+$/, "", tgt)
                split(head, f, /[[:space:]]+/)
                pct = f[3]
                sub(/%$/, "", pct)
                if (tgt != "")
                    printf "%s|%s|%s|%s\n", f[1], f[2], pct, tgt
            }
        }
    '
)
