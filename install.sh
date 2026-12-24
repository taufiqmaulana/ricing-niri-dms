#!/usr/bin/env bash
# Install these configs into ~/.config. Files that differ are backed up first.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
target="$HOME/.config"
stamp="$(date +%Y%m%d%H%M%S)"

for cmd in git python3; do
    command -v "$cmd" >/dev/null || { echo "missing dependency: $cmd" >&2; exit 1; }
done

# Newer DMS releases use ~/.config/dms with DankMaterialShell as a symlink to it.
# Writing through the DankMaterialShell path works for both layouts.
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

while IFS= read -r -d '' src; do
    dest="$target/${src#"$repo/config/"}"
    mkdir -p "$(dirname "$dest")"
    if [[ $src == */DankMaterialShell/settings.json ]]; then
        python3 -c 'import sys; sys.stdout.write(open(sys.argv[1]).read().replace("@HOME@", sys.argv[2]))' "$src" "$HOME" >"$tmp"
    else
        cat "$src" >"$tmp"
    fi
    if [[ -e $dest ]]; then
        cmp -s "$tmp" "$dest" && continue
        cp -p "$dest" "$dest.bak.$stamp"
    fi
    cat "$tmp" >"$dest"
    echo "installed $dest"
done < <(find "$repo/config" -type f -print0)

# Third-party plugins, at the commits pinned in plugins.lock.json.
plugins="$target/DankMaterialShell/plugins"
while IFS=$'\t' read -r name url commit; do
    if [[ -e $plugins/$name ]]; then
        echo "plugin $name already present, skipped"
        continue
    fi
    git clone --quiet "$url" "$plugins/$name"
    git -C "$plugins/$name" checkout --quiet "$commit"
    if [[ -f $repo/patches/$name.patch ]]; then
        git -C "$plugins/$name" apply "$repo/patches/$name.patch"
    fi
    echo "plugin $name installed"
done < <(python3 -c '
import json, sys
for name, p in json.load(open(sys.argv[1]))["plugins"].items():
    print(name, p["repo"], p["commit"], sep="\t")
' "$repo/config/DankMaterialShell/plugins.lock.json")

echo "Done. Review ~/.config/niri/dms/outputs.kdl for your monitors, then log in to niri again."
