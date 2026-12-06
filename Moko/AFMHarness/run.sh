#!/bin/zsh
# Runs the app's real AFM code against the on-device model on this Mac (macOS 27+ with Apple Intelligence).
#   ./run.sh                 every debrief scenario
#   ./run.sh weak strong     only the named scenarios (see Scenarios.swift)
#   ./run.sh cards custom    custom quest cards   (also: cards invent, cards insights)
set -e
H=${0:a:h}
A=$H/../Moko/Features/AFM
SRC=($A/MokoAFM.swift $A/MokoMissionBank.swift $A/DebriefModels.swift $A/DebriefPrompts.swift
     $A/DebriefBrain.swift $A/DebriefBrain+Text.swift $A/DebriefReactions.swift $A/MokoServices.swift $A/MokoMissionInvention.swift $H/Stubs.swift)
OUT=${TMPDIR:-/tmp}/moko-afm-harness
mkdir -p $OUT
if [[ "$1" == "cards" ]]; then
  swiftc -swift-version 5 -O -target arm64-apple-macos27.0 -parse-as-library -module-name Harness \
    $SRC $H/CardsCheck.swift -o $OUT/cards 2>&1 | grep -E " error" -A3 || true
  $OUT/cards "${@:2}"
else
  swiftc -swift-version 5 -O -target arm64-apple-macos27.0 -parse-as-library -module-name Harness \
    $SRC $H/Session.swift $H/Scenarios.swift -o $OUT/debrief 2>&1 | grep -E " error" -A3 || true
  $OUT/debrief "$@"
fi
