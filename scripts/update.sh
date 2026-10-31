#!/usr/bin/env bash
# Bump a -bin PKGBUILD to the latest GitHub release of its upstream.
# Generic: reads `url=` and `source_<arch>=` lines from the PKGBUILD itself, so it
# works for any package whose sources are "$url/releases/download/v$pkgver/<asset>".
#
# Usage: aur-bin-update.sh [-f PKGBUILD] [vX.Y.Z]
#   defaults: ./PKGBUILD, latest non-prerelease
# Env:   GITHUB_TOKEN (optional, raises API rate limit)
#        CHECKSUMS_FILE (default checksums.txt; set to "" to always download+hash)
# Exit:  0 = updated, 2 = already current, 1 = error
set -euo pipefail

PKGBUILD=./PKGBUILD
[[ "${1:-}" == "-f" ]] && {
    PKGBUILD="$2"
    shift 2
}
CHECKSUMS_FILE="${CHECKSUMS_FILE-checksums.txt}"

url=$(sed -n 's/^url=["'"'"']\?\([^"'"'"']*\).*/\1/p' "$PKGBUILD")
[[ "$url" == https://github.com/*/* ]] || {
    echo "error: url= in $PKGBUILD is not a GitHub repo" >&2
    exit 1
}
repo=${url#https://github.com/}
repo=${repo%.git}
repo=${repo%/}
api="https://api.github.com/repos/$repo/releases"
auth=()
[[ -n "${GITHUB_TOKEN:-}" ]] && auth=(-H "Authorization: Bearer $GITHUB_TOKEN")

if [[ $# -ge 1 ]]; then tag="$1"; else tag=$(curl -fsSL "${auth[@]}" "$api/latest" | jq -r .tag_name); fi
[[ "$tag" =~ ^v?[0-9]+(\.[0-9]+)*$ ]] || {
    echo "error: unexpected tag '$tag'" >&2
    exit 1
}
new_ver="${tag#v}"
cur_ver=$(sed -n 's/^pkgver=//p' "$PKGBUILD")
if [[ "$cur_ver" == "$new_ver" ]]; then
    echo "already current: $cur_ver"
    exit 2
fi
echo "update: $cur_ver -> $new_ver"

sums=""
if [[ -n "$CHECKSUMS_FILE" ]]; then
    sums=$(curl -fsSL "$url/releases/download/$tag/$CHECKSUMS_FILE" 2>/dev/null || true)
fi

# For each source_<arch> line, resolve the asset name with the NEW version and get its sha256
declare -A sha
_pkgname=$(sed -n 's/^_pkgname=//p' "$PKGBUILD")
for arch in x86_64 aarch64 armv7h i686; do
    line=$(sed -n "s/^source_${arch}=(//p" "$PKGBUILD" | sed 's/)[[:space:]]*$//')
    [[ -n "$line" ]] || continue
    # expand the entry with the NEW pkgver, using bash itself (handles $pkgver, ${_pkgname}, etc.)
    entry=$(pkgver="$new_ver" _pkgname="$_pkgname" url="$url" bash -c "printf '%s' $line")
    asset=${entry##*/} # strip URL path
    h=""
    [[ -n "$sums" ]] && h=$(awk -v a="$asset" '$2==a || $2=="*"a {print $1}' <<<"$sums")
    if [[ ${#h} -ne 64 ]]; then
        echo "hashing $asset (not in checksums)" >&2
        h=$(curl -fsSL "$entry" | sha256sum | cut -d' ' -f1)
    fi
    [[ ${#h} -eq 64 ]] || {
        echo "error: no sha256 for $asset" >&2
        exit 1
    }
    sha[$arch]=$h
done
((${#sha[@]})) || {
    echo "error: no source_<arch> lines found" >&2
    exit 1
}

sed -i -e "s/^pkgver=.*/pkgver=$new_ver/" -e "s/^pkgrel=.*/pkgrel=1/" "$PKGBUILD"
for arch in "${!sha[@]}"; do
    sed -i "s/^sha256sums_${arch}=.*/sha256sums_${arch}=('${sha[$arch]}')/" "$PKGBUILD"
done

# Arch-independent sources (say a LICENSE fetched from the tag, because the release
# ships a bare binary) can carry pinned sums too. We source the bumped PKGBUILD to
# expand source=() with the new pkgver, rehash every entry, and keep SKIP as SKIP.
# shellcheck disable=SC2016  # $1, $2 and the array expand inside the child bash
pkgbuild_array() { bash -c 'source "$1"; declare -n a="$2"; for x in "${a[@]}"; do echo "$x"; done' _ "$PKGBUILD" "$1"; }
mapfile -t common_src < <(pkgbuild_array source)
mapfile -t common_old < <(pkgbuild_array sha256sums)
if ((${#common_src[@]})); then
    ((${#common_src[@]} == ${#common_old[@]})) ||
        {
            echo "error: source=() and sha256sums=() differ in length" >&2
            exit 1
        }
    common_new=()
    for i in "${!common_src[@]}"; do
        if [[ "${common_old[$i]}" == SKIP ]]; then
            common_new+=(SKIP)
            continue
        fi
        src_url=${common_src[$i]#*::}
        echo "hashing ${src_url##*/}" >&2
        h=$(curl -fsSL "$src_url" | sha256sum | cut -d' ' -f1)
        [[ ${#h} -eq 64 ]] || {
            echo "error: no sha256 for $src_url" >&2
            exit 1
        }
        common_new+=("$h")
    done
    # Rewrite the (possibly multi-line) sha256sums=( ... ) block, one sum per line.
    block=$(printf "'%s'\n" "${common_new[@]}" |
        sed '1s/^/sha256sums=(/; 2,$s/^/            /; $s/$/)/')
    awk -v block="$block" '
        /^sha256sums=\(/ { skipping = 1; print block }
        skipping { if (/\)[[:space:]]*$/) skipping = 0; next }
        { print }
    ' "$PKGBUILD" >"$PKGBUILD.tmp" && mv "$PKGBUILD.tmp" "$PKGBUILD"
fi
[[ -n "${GITHUB_OUTPUT:-}" ]] && echo "new_version=$new_ver" >>"$GITHUB_OUTPUT"
echo "PKGBUILD updated to $new_ver"
