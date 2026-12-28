# Architecture

guez is a single-process macOS menu bar app written in Swift with AppKit, SwiftUI, Combine, Security, ServiceManagement and CoreText. There are no third-party dependencies and no Xcode project: `build.sh` compiles `Sources/*.swift` with `swiftc` and assembles the `.app` bundle.

## Source map

| File | Role |
| --- | --- |
| `Sources/main.swift` | Entry point, command line modes, core dump and umask hardening, font registration. |
| `Sources/Identity.swift` | App name, bundle id, support directory, Keychain service and status item autosave name. The `GUEZ_LAB` flag switches to the lab identity. |
| `Sources/App.swift` | `AppDelegate`, status bar controller, hover panel, popover panel, settings window, snapshot rendering, diagnostic report. |
| `Sources/UsageStore.swift` | Observable state: config, readings, refresh timer, wake refresh, provider tests, menu bar snapshot. |
| `Sources/Providers.swift` | HTTP client and the original four provider fetchers and parsers. |
| `Sources/ProviderCatalog.swift` | Provider categories, key requirements, key field specs and fallback symbols. |
| `Sources/ExtraProviders.swift` | Fetchers and parsers for the 15 key-based additional providers. |
| `Sources/CLIProviders.swift` | Fetchers and parsers for the second wave: Claude Code, Codex, Gemini, Antigravity, Copilot CLI, Cursor CLI, Amp and Kiro, plus the Claude Code statusline bridge. |
| `Sources/Models.swift` | Provider ids, readings, meters, health levels, bar builder, tooltip and accessibility labels. |
| `Sources/Config.swift` | `AppConfig`, normalization, defaults, file paths, private file writes, secure removal. |
| `Sources/SecretStore.swift` | Secret model, storage modes, Keychain store, in-memory store, external command runner, error redaction. |
| `Sources/Credentials.swift` | `CredentialsStore`: Keychain, environment and command resolution, migration, cache, change notifications. |
| `Sources/ProcessRunner.swift` | Child process runner with timeout, minimal environment, CLI locator. |
| `Sources/PopoverView.swift` | Popover UI: header, provider blocks, onboarding, action bar. |
| `Sources/SettingsView.swift` | Settings window: Providers, Colors, Accounts, General. |
| `Sources/Theme.swift` | Palette, fonts, shared SwiftUI components. |
| `Sources/Formatting.swift` | Percent, currency, token, date and cycle formatting. |
| `Sources/Localization.swift` | French and English strings, system language resolution. |
| `Sources/DemoData.swift` | Deterministic demo readings and config for snapshots and media. |
| `Sources/SelfTest.swift` | Built-in test suite (505 checks). |

## Data flow

1. `UsageStore.start()` schedules a timer (default every 5 minutes), observes wake notifications and triggers a first refresh.
2. `performRefresh()` resolves credentials through `CredentialsStore.resolve()`:
   - Keychain mode returns the in-memory keys loaded from the Keychain.
   - Environment mode reads the configured variable names from the process environment.
   - Command mode runs the configured commands in a detached task and caches successful results in memory for 5 minutes.
3. `ProviderFetcher.fetch` runs the enabled providers in parallel. OpenCode Go, Grok Ultra, Antigravity, Codex, Copilot CLI, Cursor CLI, Amp and Kiro run local CLIs; Claude Code reads its statusline JSON or OAuth token; Gemini reads its OAuth file; the other providers call their HTTP endpoints with the key resolved for that provider.
4. Readings are stored in `UsageStore.readings`, cached to `snapshot.json` (no secrets) and converted to a `MenuBarSnapshot` by `BarBuilder`.
5. `StatusBarController` renders the snapshot as an attributed title. `PopoverView` and `SettingsView` observe the same store.

## Key storage

`CredentialsStore` owns a `SecretStore` implementation. Production uses `KeychainSecretStore`; tests use `InMemorySecretStore`. The storage mode is persisted in `secret-settings.json` together with command strings and environment variable names.

- Switching away from Keychain deletes all Keychain items for the app.
- Switching to Keychain reloads items from the Keychain.
- A legacy `credentials.json` forces Keychain mode, is migrated, overwritten and removed.
- `changeToken` increments only on user actions, so internal resolution does not trigger refresh loops.

## UI panels

- The popover is a borderless `NSPanel` (`PopoverPanel`) that can become key, does not use `.transient`, and closes on Escape or when it loses key status outside the status item anchor. It installs only a local key monitor, so no global input monitoring permission is requested.
- The hover panel is a non-activating borderless panel with `ignoresMouseEvents = true` and `hidesOnDeactivate = false`, so it stays visible when the app is inactive.
- The settings window is a regular titled window centered on the screen that contains the status item.

## Snapshots and demo mode

`--snapshot <dir> --target <bar|compact|hover|popover|settings> --demo` builds a `UsageStore` with `DemoData` and renders SwiftUI views into a 3x bitmap offscreen. Demo mode never reads real keys, never writes user files and never makes network requests. `--empty` renders the onboarding state. `--secret-mode keychain|environment|command` selects the Accounts storage mode for screenshots.

## Testing

`--self-test` runs `SelfTest.run()` without starting the app run loop. It covers config normalization, provider parsing for all 27 providers, the Claude Code statusline bridge install and uninstall in a temporary home, bar building, formatting, localization, window placement, environment isolation, secret redaction, storage modes, migration and secure removal. The real Keychain test is opt-in with `GUEZ_TEST_KEYCHAIN=1` and uses a temporary service.
