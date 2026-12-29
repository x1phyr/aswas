@preconcurrency import ApplicationServices
import Foundation

enum FinderAccessibility {
    static let bundleIdentifier = "com.apple.finder"

    static func trustOptions(prompt: Bool, flow: FinderAccessFlow = .current) -> [String: Any] {
        var options: [String: Any] = [
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt
        ]
        // On 27.3, an untargeted check can succeed for access to an unrelated app.
        if flow == .finderControl {
            options[targetKey] = bundleIdentifier
        }
        return options
    }

    private static var targetKey: String {
        #if compiler(>=6.4.4)
        if #available(macOS 27.3, *) {
            return kAXTrustedCheckOptionTargetBundleIdentifier as String
        }
        #endif
        // Builds made with an older SDK can still run on macOS 27.3.
        return "AXTrustedCheckOptionTargetBundleIdentifier"
    }

    static func isTrusted(prompt: Bool = false) -> Bool {
        AXIsProcessTrustedWithOptions(trustOptions(prompt: prompt) as CFDictionary)
    }
}

public struct FinderCapabilityDetector: Sendable {
    public init() {}

    public func check(askUserIfNeeded: Bool) -> FinderCapabilities {
        let permission = automationPermission(askUserIfNeeded: askUserIfNeeded)
        let automationGranted = permission == .granted
        let accessibilityGranted = FinderAccessibility.isTrusted()

        return FinderCapabilities(
            automationPermission: permission,
            accessibilityPermission: accessibilityGranted ? .granted : .required,
            canCaptureWindows: automationGranted,
            canRestoreWindows: automationGranted,
            canCaptureTabs: automationGranted && accessibilityGranted,
            canRestoreTabs: automationGranted && accessibilityGranted
        )
    }

    public func requestAccessibilityPermission() -> AccessibilityPermissionStatus {
        FinderAccessibility.isTrusted(prompt: true) ? .granted : .required
    }

    public func automationPermission(askUserIfNeeded: Bool) -> AutomationPermissionStatus {
        let target = NSAppleEventDescriptor(bundleIdentifier: FinderAccessibility.bundleIdentifier)
        guard let descriptor = target.aeDesc else {
            return .finderUnavailable
        }

        let status = AEDeterminePermissionToAutomateTarget(
            descriptor,
            typeWildCard,
            typeWildCard,
            askUserIfNeeded
        )

        switch status {
        case noErr:
            return .granted
        case OSStatus(errAEEventWouldRequireUserConsent):
            return .notDetermined
        case OSStatus(errAEEventNotPermitted):
            return .denied
        case OSStatus(procNotFound):
            return .finderUnavailable
        default:
            return .unknown(status)
        }
    }
}
