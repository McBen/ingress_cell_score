# Contributing to Ingress Cell Score

First of all, thanks for your interest in contributing to Ingress Cell Score!

Whether you want to fix a bug, improve an existing feature, suggest an idea or contribute code, all help is welcome.

This document explains how to set up the development environment and work on the project.

## Getting started

### Prerequisites

You'll need the following tools:

- **Flutter SDK:** 3.47.0 or newer (3.50.1 is the tested version).
- **Dart SDK:** Included with Flutter.
- **Android development:** Android SDK and JDK 17 or newer.
- **iOS development:** macOS with Xcode. (just panned)

### 1. Get the source code

Clone the repository:

```bash
git clone https://github.com/McBen/ingress_cell_score.git
cd ingress_cell_score
```

### 2. Prepare the project

Run the bootstrap script:

```bash
./tool/bootstrap.sh
```

This script prepares the Android and iOS platform folders, downloads dependencies and runs the initial code checks and tests.

If the script isn't executable, you can fix that with:

```bash
chmod +x tool/bootstrap.sh
```

### 3. Run the application

Connect a device or start an emulator, then run:

```bash
flutter run
```

## Project structure

The source code is organized by feature and responsibility.

```text
lib/
├── app/
│   └── App configuration, themes and navigation
├── core/
│   └── database/
│       └── Database setup and migrations
└── features/
    ├── cells/
    │   └── Cell data and region logic
    ├── score/
    │   └── Scoring data, business logic and charts
    ├── auth/
    │   └── Intel session handling
    └── widget_sync/
        └── Home screen widget synchronization

test/
└── Unit, database and widget tests
```

## Technology

The project uses the following technologies:

- **Flutter & Dart:** Cross-platform application development.
- **Material UI:** Application interface and theming.
- **Riverpod:** State management.
- **SQLite (sqflite):** Local database storage.
- **fl_chart:** Charts and score visualizations.
- **Home Widget:** Communication with Android and iOS home screen widgets.
- **Flutter Secure Storage:** Secure storage of sensitive information.

## Testing and code quality

Before submitting changes, run the following checks:

### Static analysis

```bash
flutter analyze
```

### Automated tests

```bash
flutter test
```

Please make sure both complete successfully before submitting a pull request.

**Linux note:** If SQLite-related tests fail because `libsqlite3.so` is missing, install the `libsqlite3-dev` package.

## Continuous integration

The repository includes GitHub Actions automation.

The CI workflow runs project bootstrapping, static analysis, automated tests and a debug APK build when changes are pushed or pull requests are opened.

## Platform-specific notes

### Android

Android development requires the Android SDK and JDK 17 or newer.

### iOS

...is still not included. it's just prepared...
Building, signing and testing iOS applications requires macOS and Xcode.

### Home screen widgets

Widget integrations use platform-specific configurations.

App Groups and widget extension settings must match the configured application or bundle identifier.

## Submitting changes

When contributing, please:

1. Keep changes focused on a specific improvement or bug fix.
2. Follow the existing project structure and coding conventions.
3. Add or update tests where appropriate.
4. Run `flutter analyze` and `flutter test`.
5. Describe your changes clearly when opening a pull request.

For larger changes, opening an issue first is a good way to discuss the proposed approach.

## Thank you!

Every contribution helps make Ingress Cell Score better for the community.

Happy hacking, and good luck out there, Agent!

---

* Cell Score is an independent, unofficial community project and is not affiliated with Niantic or Niantic Spatial.*