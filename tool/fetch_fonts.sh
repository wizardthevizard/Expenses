#!/usr/bin/env bash
# Downloads the Barlow font (SIL OFL) from the google/fonts repository.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p assets/fonts
base="https://raw.githubusercontent.com/google/fonts/main/ofl/barlow"
for w in Regular Medium SemiBold; do
  f="assets/fonts/Barlow-$w.ttf"
  [ -s "$f" ] || curl -fsSL "$base/Barlow-$w.ttf" -o "$f"
done
ls -la assets/fonts
