# Design QA

## macOS 27 workspace library

The [light](Assets/Brand/app-screenshot-zh-CN.png) and [dark](Assets/Brand/app-screenshot-en.png) screenshots show the native SwiftUI views at 1120 × 720 points on macOS 27.3.1. The preview used sample folders and simulated permission states. It did not load the user's library or operate on Finder windows.

- Use the system split view, sidebar labels and toolbar so the window follows the user's appearance settings. Keep glass on navigation and actions. Use standard groups for saved folders.
- The title identifies the selection. The window scene identifier controls Dock visibility even when the title changes.
- At 860 points wide, long paths truncate in the middle. The bottom scroll edge separates the restore buttons from folder controls. An unavailable folder has a warning symbol and a disabled open button.
- Checked sidebar selection and hiding, path search, no results, clearing search, the Command-S prompt, opening the Permissions tab, and closing and reopening the main window. Real Finder mutations and older OS versions still need the [manual checks](Docs/MVPManualTestPlan.md).

### Linked SDK

Check the binary from `./Scripts/build-app.sh` with `xcrun vtool -show-build build/Release/aswas.app/Contents/MacOS/aswas`. The minimum version should remain 14.0. The SDK should match the active macOS SDK. [Swift driver issue 2240](https://github.com/swiftlang/swift-driver/issues/2240) can cause both fields to read 14.0, which affects the appearance of system controls.

The Swift 6.4 manifest forwards the SDK path when SwiftPM supplies it. For a direct Xcode build that omits this environment value, use the following command to pass the active SDK to the linker.

```sh
xcodebuild -scheme aswas -destination 'platform=macOS' \
  'OTHER_LDFLAGS=$(inherited) -Xclang-linker -isysroot -Xclang-linker $(SDKROOT)' build
```

<details>
<summary>Previous workspace design review</summary>

## Evidence

- The design review used a local reference image.
- Implementation screenshot: `aswas-ui-redesign-final-zh.png`
- Viewport: 1120 × 720 points, macOS dark appearance
- State: a saved workspace is selected; its Finder windows and ordered tabs are visible; the unsigned QA build shows the permission-attention state
- Full-view comparison evidence: `aswas-ui-redesign-final-comparison-zh.png`
- Focused comparison: not needed. At the native 2240 × 1440 capture resolution, the sidebar rows, header hierarchy, window/tab rows, permission footer, and persistent restore controls are all clearly readable in the full-view evidence.

## Findings

No actionable P0, P1, or P2 findings remain.

- Typography: the implementation uses the native macOS system type hierarchy and preserves the reference's strong title, secondary metadata, compact list text, and readable button labels. Chinese and English localization both fit without clipping.
- Spacing and layout: the native `NavigationSplitView` maintains the reference's library/preview hierarchy, compact sidebar density, grouped window sections, and persistent bottom action area. The minimum 860 × 560 layout and the 1120 × 720 default layout keep actions visible.
- Colors and tokens: native materials, selection tint, secondary labels, blue safe-action emphasis, and orange permission attention are semantically consistent. The orange state in the QA capture is expected because the unsigned debug executable is not the authorized production bundle.
- Image quality and assets: the screen contains no raster product imagery. All visible icons use native SF Symbols with consistent weight and alignment; no placeholder or handcrafted substitute assets are present.
- Copy and content: window counts and tab counts are distinguished explicitly, saved time is labeled clearly, tab order is explained, and the two restore modes describe whether current Finder windows are kept or closed.
- Accessibility and interaction: controls are native buttons, menus, list selections, and disclosure groups with keyboard/focus semantics. Destructive replacement remains secondary and confirmation-gated.

The development-only title `aswas UI Preview` in the evidence came from the isolated QA window used to avoid touching existing Finder windows. That QA scene was removed after capture; the production window title remains `aswas`.

## Comparison History

### Iteration 1

- Evidence: `aswas-ui-redesign-main.png`
- [P2] The save command was represented by an ambiguous icon-only toolbar control.
- [P2] The preview showed a green restore-ready state while permissions still required attention.
- [P2] Workspace summaries used folder wording, obscuring the product's core tab-restoration model.
- [P2] The permission footer description was too verbose and truncated.

Fixes made:

- Replaced the icon-only save control with the explicit `保存当前工作区` menu label.
- Made restore readiness permission-aware and exposed an orange attention state.
- Changed summary and detail copy from folders to tabs.
- Shortened the permission explanation and allowed it to wrap to two lines.

### Iteration 2

- Post-fix implementation evidence: `aswas-ui-redesign-final-zh.png`
- Post-fix comparison evidence: `aswas-ui-redesign-final-comparison-zh.png`
- The earlier P2 issues are visibly resolved. No new P0/P1/P2 issue was found across typography, spacing, color, icons, copy, state clarity, or persistent actions.

## Follow-up Polish

- [P3] A future release can add a user-selectable sidebar sort mode matching the mock's recent-first control. This is not needed for the core save/preview/restore flow.

## Final Result

final result: passed

</details>
