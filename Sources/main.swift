import AppKit

@MainActor
private func runMain() {
    let arguments = CommandLine.arguments

    // Sécurité : aucun core dump (des clés peuvent transiter en mémoire), fichiers créés en 600.
    var coreLimit = rlimit(rlim_cur: 0, rlim_max: 0)
    setrlimit(RLIMIT_CORE, &coreLimit)
    umask(0o077)

    FontRegistrar.registerBundledFonts()

    func argumentValue(after flag: String) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        let value = arguments[index + 1]
        return value.hasPrefix("--") ? nil : value
    }

    if arguments.contains("--self-test") {
        let result = SelfTest.run()
        print("SELF-TEST \(result.ok ? "OK" : "ÉCHEC") \(result.passed)/\(result.total)")
        exit(result.ok ? 0 : 1)
    }

    let application = NSApplication.shared
    var mode: RunMode = .normal

    if arguments.contains("--diagnose") {
        mode = .diagnose
    } else if let directory = argumentValue(after: "--snapshot") {
        let target = argumentValue(after: "--target") ?? "bar"
        let tab = Int(argumentValue(after: "--tab") ?? "0") ?? 0
        let demo = arguments.contains("--demo")
        let empty = arguments.contains("--empty")
        let secretMode = argumentValue(after: "--secret-mode").flatMap { SecretStorageMode(rawValue: $0) }
        mode = .snapshot(directory: URL(fileURLWithPath: directory), target: target, tab: tab, demo: demo, secretMode: secretMode, empty: empty)
    } else if arguments.contains("--login-item") {
        mode = .loginItem(command: argumentValue(after: "--login-item") ?? "status")
    }

    let appDelegate = AppDelegate(mode: mode)
    application.delegate = appDelegate

    switch mode {
    case .diagnose:
        Task { @MainActor in
            await appDelegate.runDiagnose()
            exit(0)
        }
    case .snapshot(let directory, let target, let tab, _, _, _):
        Task { @MainActor in
            let code = await appDelegate.runSnapshot(directory: directory, target: target, tab: tab)
            exit(code)
        }
    case .normal, .loginItem:
        break
    }

    application.run()
}

MainActor.assumeIsolated {
    runMain()
}
