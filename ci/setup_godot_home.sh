#!/usr/bin/env bash
# Points the job user at the Godot templates and Android SDK settings baked into barichello/godot-ci.
set -euo pipefail

mkdir -p "${HOME}/.local/share/godot/export_templates" "${HOME}/.config"

copy_tree() {
  local src="$1"
  local dst="$2"
  if [[ "$src" == "$dst" ]]; then
    return 0
  fi
  if [[ -d "$src" && ! -d "$dst" ]]; then
    cp -a "$src" "$dst"
  fi
}

copy_tree /root/.local/share/godot/export_templates/4.7.2.stable \
  "${HOME}/.local/share/godot/export_templates/4.7.2.stable"
copy_tree /root/.config/godot "${HOME}/.config/godot"

godot --version
