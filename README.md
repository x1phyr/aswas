<div align="center">
  <img src="Assets/Brand/app-icon-1024.png" width="132" alt="aswas app icon">
  <h1>aswas</h1>
  <p><strong>Put your Finder workspace back exactly where you left it.</strong></p>
  <p>A native macOS menu bar companion for saving, closing, switching, and restoring groups of Finder windows.</p>

  <p>
    <a href="README.md">English</a> ·
    <a href="README.zh-CN.md">简体中文</a>
  </p>

  <p>
    <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-111827?logo=apple&logoColor=white">
    <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white">
    <a href="LICENSE"><img alt="MIT" src="https://img.shields.io/badge/license-MIT-238636"></a>
    <a href="https://github.com/x1phyr/aswas/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/x1phyr/aswas/actions/workflows/ci.yml/badge.svg"></a>
  </p>
</div>

Finder windows are part of your working memory: the project folder, references, exports, and the places you need next. **aswas turns that arrangement into a named workspace**. Save it before changing context, close it without losing the setup, and restore it later from the menu bar.

![aswas workspace library showing sanitized demo workspaces and Finder tab groups](Assets/Brand/app-screenshot-en.png)

> Real native macOS interface shown with sanitized demo workspace names and paths.

## Why aswas

<table>
  <tr>
    <td width="33%" valign="top"><strong>🧠 Preserve context</strong><br><br>Save readable Finder windows, folder locations, window bounds, view modes, and display placement as one workspace.</td>
    <td width="33%" valign="top"><strong>⚡ Switch cleanly</strong><br><br><em>Save &amp; Close</em> persists first and only then closes the exact windows that were captured—never every Finder window.</td>
    <td width="33%" valign="top"><strong>↩️ Restore safely</strong><br><br>Open alongside existing windows, or preview and confirm a Replace restore. Missing folders do not block the rest.</td>
  </tr>
</table>

## Highlights

- Native Swift 6 and SwiftUI menu bar app for macOS 14+
- Named workspace library with rename, update, restore, replace, and delete
- One-click **Restore Last Workspace** for rapid context switching
- Display-aware window placement with off-screen recovery
- Permission-gated Finder tab capture, ordering, selection, and restore
- Finder list, icon, column, and gallery view restoration where supported
- English, Simplified Chinese, and **Follow System** language modes
- Finder Automation permission guidance built into Settings
- Optional Launch at Login through Apple's `SMAppService`
- Atomic local JSON storage with backups and damaged-file isolation
- Privacy-aware logging with paths private in release builds

## Quick start

### Download for Apple silicon

[Download aswas.zip](https://github.com/x1phyr/aswas/releases/latest/download/aswas.zip) · [Release notes and checksums](https://github.com/x1phyr/aswas/releases/latest)

Requires macOS 14 or later on an Apple silicon Mac. The app is signed with Developer ID and notarized by Apple. Unzip the download, move `aswas.app` to **Applications**, and open it.

### Build from source

Use macOS 14 or later, Xcode 16 or later, and Python 3.

```sh
git clone https://github.com/x1phyr/aswas.git
cd aswas
swift test
./Scripts/build-app.sh
open build/Release/aswas.app
```

The default build is ad hoc signed for local testing. It checks for embedded build paths and enables Hardened Runtime. For direct distribution with Developer ID and Apple notarization, see the [release guide](Docs/Release.md).

### First run

1. Open the app and find the aswas icon in the menu bar.
2. Choose **Save Current Workspace** while the Finder windows you want are open.
3. Approve Finder Automation when macOS asks.
4. To preserve tabs, open **Settings → Permissions**. On macOS 27.3 or later, follow **Finder Tab Control** to allow aswas to control Finder only. On earlier versions, choose **Request Accessibility**. Without access, you can still save single-tab windows.
5. Restore the workspace in **Open** mode, or use **Replace…** to preview and confirm which existing windows will close.

For **Replace…**, use the main window. If you close it, a restore started from the menu bar may hide the confirmation or result. Reopen **aswas** from the menu bar to review it.

## How it protects your work

Saving and restoring Finder state touches real windows, so the destructive boundary is deliberately narrow:

- **Save & Close is save-first.** Capture, validation, and persistence must all succeed before any Finder window closes.
- **Only captured window IDs close.** aswas never sends a blanket `close every window` command.
- **Replace is explicit.** It previews readable windows and always requires confirmation.
- **Restore is resilient.** Missing or unreachable folders are skipped while valid folders continue.
- **Operations are serialized.** Repeated restore clicks cannot start competing restore jobs.
- **Your data stays local.** aswas has no account, analytics, sync service, or network requirement.

## Language and appearance

Open **Settings → General → Language** and choose:

- Follow System
- English
- 简体中文

The app updates immediately and follows your Mac's light or dark appearance. On macOS 27, the sidebar extends to the window edges and the toolbar shows the selected workspace with its window and tab counts. Builds made with Xcode 26 or later use Liquid Glass restore buttons on macOS 26 and later. Earlier systems use standard buttons.

Drag the divider to resize the sidebar. Search for a workspace, folder, or path to narrow the preview. Press **⌘S** to save the current Finder windows as a new workspace, or choose **Save & Close** from the arrow next to the Save button.

## Finder capability note

Finder lists each tab as a separate scripting entry without identifying its window. aswas reads window groups and tab order through Accessibility, matches the selected tab in each window first, then matches the other tabs. Opening the same folder more than once preserves each copy.

If aswas cannot distinguish tabs with the same title, the alert names the conflicting title. Move one of those tabs to a separate window and try again. If tab order or selection cannot be confirmed, the save or update stops. Your existing workspace and open Finder windows stay unchanged.

This reconstruction is still best effort. Separate windows can share identical bounds, different folders can have the same Finder title, and tab restoration relies on Finder UI automation. Treat those cases as release-test boundaries rather than guaranteed behavior.

The verified baseline and the remaining edge cases are tracked in the [Finder capability matrix](Docs/FinderCapabilityMatrix.md) and [manual test plan](Docs/MVPManualTestPlan.md).

## Local data

Workspace data is stored as versioned JSON under:

```text
~/Library/Application Support/aswas/
├── workspaces/
├── backups/
└── corrupt/
```

Filenames use stable UUIDs rather than workspace names. Existing records are backed up before overwrite or delete, and a damaged record is isolated without preventing healthy workspaces from loading.

## Architecture

```text
SwiftUI menu bar app
        │
        ├── Application services ── capture / save / restore / close
        │
        ├── Domain model ─────────── versioned workspace snapshots
        │
        └── Infrastructure ───────── Finder AppleScript + atomic JSON repository
```

`AswasCore` keeps Finder integration, persistence, validation, migration, and restore policy independent from the UI. An isolated Finder capability PoC remains available for regression work:

```sh
swift run AswasFinderPoC dictionary
swift run AswasFinderPoC capture-native
swift run AswasFinderPoC capabilities-native
swift run AswasFinderPoC restore-native "$PWD" --allow-window-mutation
```

The mutation command creates and closes only its own test window.

## Development

```sh
swift build
swift test
swift run aswas
```

The test suite covers domain validation, migrations, capture mapping, safe close ordering, repository concurrency and recovery, display placement, restore serialization, and localization.

## Documentation

- [Complete Chinese user guide](Docs/UserGuide.zh-CN.md)
- [Architecture](Docs/Architecture.md)
- [Finder capability matrix](Docs/FinderCapabilityMatrix.md)
- [MVP manual test plan](Docs/MVPManualTestPlan.md)
- [Phase 1 capability PoC test plan](Docs/Phase1ManualTestPlan.md)
- [Release and notarization](Docs/Release.md)
- [Contributing](CONTRIBUTING.md)
- [Security policy](SECURITY.md)

## Roadmap

- Keyboard shortcuts and faster workspace switching
- Optional workspace export and import
- Broader cross-version validation for Finder's Accessibility tab structure

## License

aswas is open source under the [MIT License](LICENSE).
