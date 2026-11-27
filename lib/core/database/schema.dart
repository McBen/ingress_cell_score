/// Alle SQL-Anweisungen an einer Stelle.
///
/// Bewusst ohne `ON CONFLICT ... DO UPDATE`: Das braucht SQLite 3.24, ältere
/// Android-Versionen bringen eine ältere SQLite mit. Ebenso ohne
/// `INSERT OR IGNORE`, weil das auch CHECK-Verletzungen verschlucken würde.
library;

const schemaVersion = 1;

const createCells = '''
CREATE TABLE cells (
  cell_id   TEXT    NOT NULL PRIMARY KEY,
  cell_name TEXT    NOT NULL,
  latitude  REAL    NOT NULL CHECK (latitude BETWEEN -90 AND 90),
  longitude REAL    NOT NULL CHECK (longitude BETWEEN -180 AND 180),
  selected  INTEGER NOT NULL DEFAULT 0 CHECK (selected IN (0, 1)),
  is_demo   INTEGER NOT NULL DEFAULT 0 CHECK (is_demo IN (0, 1))
)''';

const createSingleSelectionIndex = '''
CREATE UNIQUE INDEX cells_single_selection ON cells (selected)
WHERE selected = 1''';

const createCycles = '''
CREATE TABLE cycles (
  cycle_id  INTEGER NOT NULL PRIMARY KEY,
  starts_at INTEGER NOT NULL,
  ends_at   INTEGER NOT NULL CHECK (ends_at > starts_at)
)''';

const createCheckpoints = '''
CREATE TABLE checkpoints (
  cell_id     TEXT    NOT NULL REFERENCES cells (cell_id) ON DELETE CASCADE,
  cycle_id    INTEGER NOT NULL REFERENCES cycles (cycle_id),
  checkpoint  INTEGER NOT NULL CHECK (checkpoint BETWEEN 1 AND 35),
  enlightened INTEGER NOT NULL CHECK (enlightened >= 0),
  resistance  INTEGER NOT NULL CHECK (resistance >= 0),
  recorded_at INTEGER NOT NULL,
  PRIMARY KEY (cell_id, cycle_id, checkpoint)
)''';

/// Der gemeldete Gesamtstand je Cell und Cycle.
const createCellCycleScores = '''
CREATE TABLE cell_cycle_scores (
  cell_id     TEXT    NOT NULL REFERENCES cells (cell_id) ON DELETE CASCADE,
  cycle_id    INTEGER NOT NULL REFERENCES cycles (cycle_id),
  enlightened INTEGER CHECK (enlightened >= 0),
  resistance  INTEGER CHECK (resistance >= 0),
  updated_at  INTEGER NOT NULL,
  PRIMARY KEY (cell_id, cycle_id)
)''';

const createSettings = '''
CREATE TABLE settings (
  id               INTEGER NOT NULL PRIMARY KEY CHECK (id = 1),
  selected_cell_id TEXT    REFERENCES cells (cell_id) ON DELETE SET NULL,
  last_update      INTEGER,
  refresh_settings TEXT
)''';

const insertSettingsRow = '''
INSERT INTO settings (id) VALUES (1)''';

const createStatements = [
  createCells,
  createSingleSelectionIndex,
  createCycles,
  createCheckpoints,
  createCellCycleScores,
  createSettings,
  insertSettingsRow,
];

const updateCell = '''
UPDATE cells SET cell_name = ?, latitude = ?, longitude = ?
WHERE cell_id = ?''';

const insertCell = '''
INSERT INTO cells (cell_id, cell_name, latitude, longitude, is_demo)
VALUES (?, ?, ?, ?, ?)''';

const clearSelection = '''
UPDATE cells SET selected = 0 WHERE selected = 1''';

const markSelected = '''
UPDATE cells SET selected = 1 WHERE cell_id = ?''';

const saveSelectedCellSetting = '''
UPDATE settings SET selected_cell_id = ? WHERE id = 1''';

const insertCycleIfMissing = '''
INSERT INTO cycles (cycle_id, starts_at, ends_at)
SELECT ?1, ?2, ?3
WHERE NOT EXISTS (SELECT 1 FROM cycles WHERE cycle_id = ?1)''';

/// Aktualisiert nur bei geänderten Werten und nie mit älteren Daten.
const updateCheckpoint = '''
UPDATE checkpoints SET enlightened = ?4, resistance = ?5, recorded_at = ?6
WHERE cell_id = ?1 AND cycle_id = ?2 AND checkpoint = ?3
  AND recorded_at <= ?6
  AND (enlightened <> ?4 OR resistance <> ?5)''';

const insertCheckpointIfMissing = '''
INSERT INTO checkpoints
  (cell_id, cycle_id, checkpoint, enlightened, resistance, recorded_at)
SELECT ?1, ?2, ?3, ?4, ?5, ?6
WHERE NOT EXISTS (
  SELECT 1 FROM checkpoints
  WHERE cell_id = ?1 AND cycle_id = ?2 AND checkpoint = ?3
)''';

/// Ein fehlender Gesamtstand löscht keinen vorhandenen.
const updateCycleScore = '''
UPDATE cell_cycle_scores SET
  enlightened = COALESCE(?3, enlightened),
  resistance = COALESCE(?4, resistance),
  updated_at = ?5
WHERE cell_id = ?1 AND cycle_id = ?2 AND updated_at <= ?5''';

const insertCycleScoreIfMissing = '''
INSERT INTO cell_cycle_scores
  (cell_id, cycle_id, enlightened, resistance, updated_at)
SELECT ?1, ?2, ?3, ?4, ?5
WHERE NOT EXISTS (
  SELECT 1 FROM cell_cycle_scores WHERE cell_id = ?1 AND cycle_id = ?2
)''';

const saveLastUpdate = '''
UPDATE settings SET last_update = MAX(COALESCE(last_update, 0), ?1)
WHERE id = 1''';
