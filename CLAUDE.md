# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

VapeAssistant is a native iOS SwiftUI application for tracking vaping/nicotine consumption, managing supplies inventory, setting goals, and gamification. It targets iOS 17.0+ with zero external dependencies.

- **Bundle ID:** `com.vapeassistant.app`
- **App Group:** `group.com.vapeassistant.app`
- **Deep link scheme:** `vapeassistant://`

## Build & Run Commands

```bash
# Build (Debug)
xcodebuild -scheme "Vape Assistant" -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 15'

# Build (Release / Archive)
xcodebuild -scheme "Vape Assistant" -configuration Release

# Run tests (no test targets currently configured)
xcodebuild test -scheme "Vape Assistant" -destination 'platform=iOS Simulator,name=iPhone 15'

# Analyze (static analysis)
xcodebuild analyze -scheme "Vape Assistant"
```

No package manager (no CocoaPods, SPM, Carthage). Open `VapeAssistant.xcodeproj` directly in Xcode.

## Architecture

### State Management

`DataManager` (`DataManager.swift`) is a singleton `ObservableObject` injected via `.environmentObject()` from `VapeAssistantApp.swift`. It is the single source of truth for all app state. All views read from and write to it exclusively.

Key `@Published` properties: `liquids`, `resistances`, `cottons`, `liquidConsumptions`, `resistanceChanges`, `tankState`, `badges`, `challenges`, `settings`.

### Data Persistence

All data is serialized as JSON and written to `Documents/VapeAssistantData.json`. Saves are debounced (10s) after mutations, with an additional timer-based auto-save every 5 minutes. Timestamped backups go to `Documents/Backups/`. `UserDefaults` is used only for lightweight settings and backup dates.

`DataManagerExtensions.swift` adds predictions, goals, and export logic to `DataManager` via extension rather than inflating the main file.

### Navigation Structure

`ContentView.swift` hosts a `TabView` with five tabs: Dashboard, Consumption, Stock, Challenges (toggleable via settings), and a "More" menu. Detail/modal views are pushed via `NavigationStack` within each tab.

| View | Responsibility |
|---|---|
| `DashboardView` | Tank level visualization (animated wave), quick stats, resistance countdown |
| `ConsumptionView` | Log tank fills/empties, consumption history |
| `StockView` | CRUD for liquids (brand, nicotine, flavor), resistances, cottons |
| `ChallengesView` | Gamification — challenges and badge progression |
| `GoalsView` / `GoalHistoryView` | Daily/weekly consumption targets and history |
| `PredictionsView` | Supply run-out estimates based on consumption rates |
| `HistoryView` | Filterable full consumption log |
| `ExportImportView` | JSON (full backup) and CSV (analysis) export/import |
| `LowStockView` | Stock alert thresholds |
| `SettingsView` | App-level preferences |

### UI Conventions

- `ColorExtensions.swift` defines all custom colors and dark mode adaptations — use those rather than hardcoded values.
- `StepperTextField` (defined in `StockView.swift`) is a reusable custom input with +/− stepper buttons; reuse it for numeric inputs.
- Locale is French (`fr_FR`) for date formatters — maintain consistency.
- iOS home screen quick actions are registered in `VapeAssistantApp.swift`.
