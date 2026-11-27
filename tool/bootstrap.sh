#!/usr/bin/env bash
# Erzeugt die Plattformordner (android/, ios/) und prüft das Projekt.
# `flutter create` lässt vorhandene Dateien wie pubspec.yaml und lib/ stehen.
set -euo pipefail
cd "$(dirname "$0")/.."

if ! command -v flutter >/dev/null; then
  echo "Flutter nicht gefunden. Benötigt wird mindestens 3.47, getestet werden sollte 3.50.1." >&2
  exit 1
fi

# Reverse-Domain für Application-ID und Bundle-ID, vor Veröffentlichung setzen.
ORG="${ORG:-com.example}"

flutter --version
flutter create --platforms=android,ios --org "$ORG" --project-name ingress_cell_score .
flutter pub get
flutter analyze
flutter test
