import Foundation

/// Identité de l'application. Le build de laboratoire (`-D GUEZ_LAB`) utilise un autre
/// identifiant, un autre dossier de support et un autre service Trousseau pour cohabiter
/// avec une installation stable sans jamais toucher à ses données.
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
