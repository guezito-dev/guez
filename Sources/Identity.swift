import Foundation

/// App identity. The lab build (`-D GUEZ_LAB`) uses a different
/// bundle ID, support folder and Keychain service to coexist
/// with a stable install without touching its data.
enum AppIdentity {
#if GUEZ_LAB
    static let appName = "guez-lab"
    static let bundleIdentifier = "dev.guez.guez-lab"
    static let supportDirectoryName = "guez-lab"
    static let keychainService = "dev.guez.guez-lab"
    static let statusItemAutosaveName = "dev.guez.guez-lab.statusitem"
    static let isLab = true
#else
    static let appName = "guez"
    static let bundleIdentifier = "dev.guez.guez"
    static let supportDirectoryName = "guez"
    static let keychainService = "dev.guez.guez"
    static let statusItemAutosaveName = "dev.guez.guez.statusitem"
    static let isLab = false
#endif

    static let version = "1.3.0"
}
