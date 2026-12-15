# Changelog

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
