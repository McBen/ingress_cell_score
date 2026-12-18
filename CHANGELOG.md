# Changelog

## [v1.0-alpha4] - 2026-12-18

### New Features & Enhancements
- **Theme & Appearance**:
  - Added automatic Light and Dark theme support following phone system settings (`ThemeMode.system`).
  - Migrated UI components and color palettes to dynamic Material 3 color schemes.
- **Widgets & Restyling**:
  - Added full Light and Dark theme adaptation for home screen widgets and sparkline charts.
  - Widget layout restyling and sizing improvements.
- **Intel Integration & Auto-Recovery**:
  - Implemented automatic handling of outdated Intel client versions (`{"error": "out of date"`}) by fetching the new version hash from `intel.ingress.com` and retrying requests transparently.
  - Added enhanced request logging and version refresh diagnostics.
- **Dashboard & Sync Improvements**:
  - Added a quick-switch button in the cycle header to jump back to the current cycle.
  - Delegated dashboard sync to scheduler callbacks and added foreground app heartbeat detection to prevent duplicate fetches.

### Bug Fixes & Improvements
- Updated project dependencies.
- Fixed widget layout tests and spacing constraints.

## [v1.0-alpha3] - 2026-12-15

### New Features & Enhancements
- **Widgets & Background Refresh**:
  - Added background widget refresh and scheduling support.
  - Consolidated widget providers into a single `CellScoreWidgetProvider` and removed obsolete configuration activity.
  - Ensured widget synchronization with local data on initial app start.
  - Added transparent border styling to home screen widgets.
- **Data Management**:
  - Added cell history export and import support for backing up and restoring data.
- **UI & Navigation**:
  - Added dashboard menu for Intel login and about page access.
  - Centered buttons on the Intel login page.
  - Updated application launcher icons to adaptive icons with proper scaling.
- **Logging & Monitoring**:
  - Added application logging for improved diagnostics and troubleshooting.
- **Rebranding**:
  - Rebranded application and package namespace to CellScore.

### Bug Fixes & Improvements
- Updated project dependencies.
- Cleaned up unused imports in widget tests.
