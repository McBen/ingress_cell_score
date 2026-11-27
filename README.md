# Ingress Cell Score

Local-First-App (Flutter), die den Score einer Ingress-Scoring-Cell verfolgen
soll. Inoffiziell, nicht mit Niantic Spatial verbunden.

**Stand: Meilenstein 1, Code geschrieben, noch nie kompiliert.** In der
Entwicklungsumgebung gab es weder Flutter noch Dart oder Android-SDK. Alle
angezeigten Werte sind synthetische Demo-Daten.

## Starten

Voraussetzungen: Flutter 3.50.1 (mindestens 3.47), Android-SDK, JDK 17+.

```sh
./tool/bootstrap.sh          # erzeugt android/ und ios/, pub get, analyze, test
flutter run                  # auf Gerät oder Emulator
```

Die Application-ID vorher festlegen, z. B. `ORG=de.deinname ./tool/bootstrap.sh`.

Ohne lokales Flutter: Projekt in ein GitHub-Repository pushen. Der Workflow
`.github/workflows/ci.yml` führt dieselben Schritte aus, baut ein Debug-APK und
stellt es als Artefakt bereit. Dateirechte beachten
(`git update-index --chmod=+x tool/bootstrap.sh`, falls nötig).

Schlagen die Datenbanktests unter Linux mit fehlender `libsqlite3.so` fehl,
das Paket `libsqlite3-dev` installieren.

## Struktur

```
lib/app/                    App und Theme
lib/core/database/          Schema und Öffnen der SQLite-Datenbank
lib/features/cells/         Cell-Modell
lib/features/score/         domain / data / presentation
lib/features/auth/          IntelSession (nur Modell)
lib/features/widget_sync/   versionierter Widget-Snapshot (nur Modell)
test/                       Unit-, Datenbank- und Widget-Tests
```

## Entscheidungen

- **sqflite** statt Drift: keine Code-Generierung.
- **material_ui** statt `flutter/material.dart`, das seit Flutter 3.50 als
  veraltet gilt.
- Kein `ON CONFLICT DO UPDATE`: ältere Android-SQLite-Versionen kennen es nicht.
- Zusätzliche Tabelle `cell_cycle_scores` für den gemeldeten Gesamtstand
  (`gameScore`). Er wird bei echten Daten nicht selbst berechnet.
- Speichern führt zusammen: Fehlende Checkpoints löschen nichts, ältere Daten
  überschreiben keine neueren.
- Cycle-ID = ganze Anzahl 175-h-Blöcke seit der Unix-Epoche (aus IITC-CE).
  Hängt von einer richtig gehenden Geräteuhr ab.
- Das Dashboard zeigt zwei **abgeschlossene** Demo-Cycles (35 Checkpoints;
  davor einer mit Lücken). Ein laufender Cycle kann noch keine 35 haben.

## Prüfstand

| Prüfung | Ergebnis |
|---|---|
| SQL aus `schema.dart` gegen SQLite 3.53.1 (Python-Skript, 18 Fälle) | bestanden |
| YAML, lokale Importpfade, Klammerpaare, `bash -n` | bestanden |
| fl_chart-, sqflite-, Riverpod-, material_ui-APIs stichprobenartig am Quellcode gelesen | keine Abweichung gefunden |
| `flutter pub get`, `flutter analyze`, `flutter test` | **nicht ausgeführt** |
| Start auf Android-Gerät/Emulator, Diagramm auf dem Bildschirm | **nicht ausgeführt** |
| SQLite auf Android/iOS | **nicht ausgeführt** |
| CI-Workflow | **nicht ausgeführt** |

Die Paket-Quellen wurden vom jeweiligen Hauptzweig gelesen; er kann neuer sein
als die veröffentlichte Version.

## Noch nicht vorhanden

Intel-Login und -Abruf (siehe [docs/INTEL_AUTH.md](docs/INTEL_AUTH.md)),
Cell-Auswahl mit S2-Karte, Android- und iOS-Widget, Hintergrundaktualisierung.
"Neu laden" liest nur die lokale Datenbank.

## Plattformhinweise

- iOS-Build, Signierung und Test brauchen macOS mit Xcode.
- App Group und Widget-Extension (M7) hängen an der Bundle-ID; diese vorher
  festlegen.
