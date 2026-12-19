#!/usr/bin/env bash
# Runs the HabitKit tests (Swift Testing). Works with full Xcode, and also with only the
# Command Line Tools, which need the Testing framework paths passed explicitly.
set -euo pipefail

cd "$(dirname "$0")/../HabitKit"

FLAGS=()
if xcode-select -p | grep -q CommandLineTools; then
  F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
  L=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
  FLAGS=(-Xswiftc "-F$F" -Xlinker "-F$F" -Xlinker -rpath -Xlinker "$F" -Xlinker -rpath -Xlinker "$L")
fi

exec swift test ${FLAGS[@]+"${FLAGS[@]}"} "$@"
