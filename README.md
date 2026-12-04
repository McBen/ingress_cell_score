# Ingress Cell Score

A local-first Flutter application designed to track and visualize Ingress scoring cell performance over cycles.

> **Disclaimer:** This is an unofficial, community-made app and is not affiliated with, endorsed by, or connected to Niantic, Inc. or Niantic Spatial.

---

## 📋 Table of Contents
1. [Overview](#-overview)
2. [For Regular Users](#-for-regular-users)
   - [What is it?](#what-is-it)
   - [Requirements](#requirements)
   - [How to Use](#how-to-use)
3. [For Developers](#-for-developers)
   - [Project Structure](#project-structure)
   - [Getting Started & Build Instructions](#getting-started--build-instructions)
   - [Architectural Decisions & Tech Stack](#architectural-decisions--tech-stack)
   - [Testing & Quality Assurance](#testing--quality-assurance)
   - [CI/CD & Automation](#cicd--automation)
4. [Platform Notes](#-platform-notes)

---

## 🌟 Overview
Ingress Cell Score helps Ingress agents monitor and analyze checkpoint scores, faction scores (Enlightened vs. Resistance), and cycle progress for specific S2 Level 6 scoring cells. Built with privacy and offline support in mind, it operates locally using a robust SQLite database.

---

## 👤 For Regular Users

### What is it?
Ingress Cell Score is your personal dashboard for tracking regional Ingress cell scores across checkpoints and cycles (175-hour scoring periods). Whether you want to review historical performance, visualize score trends, or keep track of local faction competition, this app provides a clean, responsive local-first interface.

### Requirements
- **Supported Platforms:** Android (8.0+) or iOS (12+).
- **System Clock:** A correctly synchronized device clock is required (scoring cycles depend on UTC-aligned 175-hour intervals).

### How to Use
1. **Launch the App:** Open Ingress Cell Score on your mobile device or emulator.
2. **Dashboard Overview:** View current and past cycle performance, total faction scores (`gameScore`), and checkpoint progression in interactive charts.
3. **Local-First Data:** All tracked data is stored securely and locally on your device.

---

## 💻 For Developers

### Project Structure
```text
lib/
├── app/                    # App theme, routing, and root configuration
├── core/
│   └── database/           # SQLite database schema, migrations, and initialization
└── features/
    ├── cells/              # Cell data models and region logic
    ├── score/              # Domain, data, and presentation layers for scores & charts
    ├── auth/               # Intel session modeling
    └── widget_sync/        # Versioned widget snapshots
test/                       # Unit, database, and widget tests
```

### Getting Started & Build Instructions

#### Prerequisites
- **Flutter SDK:** Version 3.50.1 (or at least 3.47)
- **Dart SDK:** Version matching Flutter 3.50.1+
- **Android SDK / JDK 17+** (for Android builds)
- **Xcode** (required for iOS builds & macOS development)

#### Setup & Run
1. Bootstrap the project environment (generates platform directories like `android/` and `ios/`, runs dependency resolution and code analysis):
   ```sh
   ./tool/bootstrap.sh
   ```
   *(If needed, ensure executable permissions with: `git update-index --chmod=+x tool/bootstrap.sh`)*

2. Run the application on a connected device or emulator:
   ```sh
   flutter run
   ```

3. To customize the Android Application ID during bootstrap:
   ```sh
   ORG=com.yourname ./tool/bootstrap.sh
   ```

### Architectural Decisions & Tech Stack
- **State Management & UI:** Flutter with [Riverpod](https://pub.dev/packages/flutter_riverpod) and modern Material UI components.
- **Database:** `sqflite` (direct SQL without code generators). Avoids `ON CONFLICT DO UPDATE` for maximum compatibility with older Android SQLite runtime versions.
- **Sync & Storage Semantics:** Uses an auxiliary `cell_cycle_scores` table for reported aggregate scores (`gameScore`). Saving data merges idempotently: missing checkpoints do not delete existing entries, and older data never overwrites newer data.
- **Cycle ID Calculation:** Calculated as the number of 175-hour blocks since the Unix epoch (aligned with IITC-CE standards).

### Testing & Quality Assurance
Run unit, database, and widget tests along with static analysis:
```sh
flutter analyze
flutter test
```
*Linux Note:* If SQLite tests fail due to a missing `libsqlite3.so`, install the `libsqlite3-dev` package.

### CI/CD & Automation
The repository includes a GitHub Actions workflow (`.github/workflows/ci.yml`) that executes bootstrapping, analysis, testing, and debug APK building automatically on push/PR.

---

## 📱 Platform Notes
- **iOS Development:** Building, signing, and testing iOS app bundles require macOS with Xcode.
- **App Groups & Widgets:** App Group and widget extension configurations depend on the configured bundle/application ID.
