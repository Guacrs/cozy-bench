#!/usr/bin/env bash
# Stamps every export preset with a version code that rises on each CI run.
# Android refuses to install an APK over a newer version code, so a fixed
# code of 1 forces an uninstall between builds.
set -euo pipefail

CODE="${1:-${GITHUB_RUN_NUMBER:-1}}"
if ! [[ "$CODE" =~ ^[0-9]+$ ]] || (( CODE < 1 )); then
  echo "Version code must be a positive integer, got: $CODE"
  exit 1
fi

sed -i "s/^version\/code=.*/version\/code=${CODE}/" export_presets.cfg
grep -n "^version/code=" export_presets.cfg
echo "version/code=${CODE}"
