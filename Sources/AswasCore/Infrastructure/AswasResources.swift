import Foundation

enum AswasResources {
    static var bundle: Bundle {
        // SwiftPM's generated Bundle.module accessor can embed an absolute
        // build path. Keep it out of packaged apps, which ship all resources
        // directly in Contents/Resources.
        #if ASWAS_APP_BUNDLE
        .main
        #else
        Bundle.main.bundleURL.pathExtension == "app" ? .main : .module
        #endif
    }
}
