# My Expense Book

Offline-first personal and business finance tracker for iOS and Android built with Flutter and Dart.

## Temporary Application Identifiers

- **Android:** `com.myexpensebook.app.my_expense_book`
- **iOS:** `com.myexpensebook.app.myExpenseBook`

## Prerequisites

- Flutter SDK `3.41.6` (stable) / Dart `3.11.4`
- Xcode (for iOS Simulator / device builds)
- Android SDK / Android Studio (for Android builds & emulators)

## Setup & Run Commands

```bash
# Install dependencies (or add --offline if working offline)
flutter pub get

# Format check
dart format --output=none --set-exit-if-changed .

# Static analysis
flutter analyze

# Run unit & widget tests
flutter test

# Run on a connected iOS Simulator or Android Emulator
flutter run
```

## Documentation

- [Product Specification](docs/PRODUCT_SPEC.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Data Schema](docs/DATA_SCHEMA.md)
- [Design System](docs/DESIGN_SYSTEM.md)
- [Development Progress](docs/DEVELOPMENT_PROGRESS.md)
- [Test Plan](docs/TEST_PLAN.md)
- [Known Issues](docs/KNOWN_ISSUES.md)
