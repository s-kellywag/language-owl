#!/bin/bash
# Shoots docs/screenshots/ from the sample courses on a booted simulator (headless: no Simulator window needed).
#   xcrun simctl boot "<device>"; build and install the app; then: bash tools/screenshots.sh "<device>"
set -euo pipefail
DEV="${1:-booted}"
OUT="$(cd "$(dirname "$0")/.." && pwd)/docs/screenshots"
APP=com.example.languageowl
mkdir -p "$OUT"
shot() {
  local name="$1"; shift
  xcrun simctl terminate "$DEV" "$APP" >/dev/null 2>&1 || true
  xcrun simctl launch "$DEV" "$APP" "$@" >/dev/null
  sleep 4
  xcrun simctl io "$DEV" screenshot --type=png "$OUT/$name.png" >/dev/null
  echo "shot $name"
}
ES=(-sampleCourse spanish-a2)
shot 01-today          "${ES[@]}" -sampleDay 5 -startTab today
shot 02-flashcard      "${ES[@]}" -sampleDay 5 -startTab flashcards -demoStudy -demoHints 1
shot 03-flashcard-back "${ES[@]}" -sampleDay 5 -startTab flashcards -demoStudy -demoFlip
shot 04-activity       "${ES[@]}" -sampleDay 5 -startTab activities -demoAnswer wrong -demoActivity choose
shot 05-journal-corrections "${ES[@]}" -sampleDay 5 -startTab journal -scrollTo past
shot 06-progress       "${ES[@]}" -sampleDay 5 -startTab progress
shot 07-french-today   -sampleCourse french-a1 -startTab today
shot 08-french-flashcard -sampleCourse french-a1 -startTab flashcards -demoStudy -demoFlip
shot 09-note-images    "${ES[@]}" -sampleDay 6 -startTab today -demoNoteImages
shot 10-note-reply     "${ES[@]}" -sampleDay 6 -startTab progress -scrollTo notes
