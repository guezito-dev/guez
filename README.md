# guez

**Your AI plans, at a glance.**

guez is a small macOS menu bar app that shows how much of your AI plans and API budgets is left. It supports RouterPlus Pass, OpenCode Go, OpenRouter and Grok Ultra, with a compact menu bar readout, a hover panel and a detailed popover.

![guez](docs/screenshots/hero.png)

## Highlights

- Menu bar at a glance: remaining or used percentages, color thresholds, compact mode on narrow screens.
- Hover panel with every provider, reset time and remaining budget.
- Popover with meters, reset times, errors and credit balance.
- Four providers: RouterPlus Pass, OpenCode Go, OpenRouter and Grok Ultra.
- Keys in the macOS Keychain by default. No plaintext credentials file.
- Bring your own secret manager: environment variables or any command that prints a key to standard output (1Password, Bitwarden, pass, macOS Keychain CLI, and others).
- Make it yours: provider order, badges, thresholds, colors, refresh interval, language (English or French) and CLI paths.
- No telemetry, no analytics, no account. Network requests go only to the provider APIs and local CLIs you configure.

## Screenshots

| Popover | Hover panel |
| --- | --- |
| ![Popover](docs/screenshots/popover.png) | ![Hover panel](docs/screenshots/hover.png) |

| Accounts and key storage | Plans and badges |
| --- | --- |
| ![Accounts](docs/screenshots/settings-accounts.png) | ![Plans](docs/screenshots/settings-plans.png) |

More screenshots are in [docs/screenshots](docs/screenshots): onboarding, colors, general settings, environment variables mode and external command mode.

## Video

[Watch the 24 second demo](docs/media/guez-demo.mp4) (silent, 1920x1080, 60 fps, H.264).

[![guez demo](docs/media/guez-demo-poster.png)](docs/media/guez-demo.mp4)

## Install

### Build from source

Requirements: macOS 14 or later and the Xcode Command Line Tools (`xcode-select --install`). There are no third-party dependencies.

```sh
git clone <repository-url> guez
cd guez
./build.sh
open dist/guez.app
```

`./build.sh --install` copies the app to `~/Applications/guez.app`.

The build is ad hoc signed and not notarized. macOS may ask for confirmation the first time you open it. For distribution, sign with a Developer ID certificate and notarize the app.

## Quick start

1. Launch guez. On first launch, Settings opens on the Accounts tab.
2. Choose how keys are stored:
   - **macOS Keychain** (recommended): enter keys in Settings > Accounts. They are stored as generic passwords in your login Keychain, non-synchronizable, and only guez is trusted by default.
   - **Environment variables**: set variable names in Settings > Accounts and export them before launching guez.
   - **External command**: configure a command per key. guez runs it with `/bin/sh -c` and reads the first non-empty line of standard output. The key is kept in memory only.
3. OpenCode Go and Grok Ultra use local CLIs, not API keys. guez auto-detects `opencode-cli` and `grok`; choose a path in Settings > Accounts if needed.
4. Click **Test connection** for each provider.
5. Click the menu bar item for the popover. Hover it for the compact panel.

If no key and no CLI is found on first launch, the popover shows a short setup guide.

## Providers

| Provider | Data source | Credentials |
| --- | --- | --- |
| RouterPlus Pass | `GET https://api.routerplus.com/v1/activity` and `GET https://api.routerplus.com/v1/usage` | Management read key (`tm_mk_...`) for activity, optional inference key (`tm_vk_...`) for credit balance. Plan and cycle anchor day are configurable. |
| OpenCode Go | Local `opencode-cli api --standalone GET /api/experimental/usage/limits` | CLI login. guez does not store an OpenCode key. |
| OpenRouter | `GET https://openrouter.ai/api/v1/key` | API key (`sk-or-v1-...`). |
| Grok Ultra | Local `grok usage --json` | CLI login (`grok login`). guez does not store a Grok key. |

CLI paths can be set in Settings > Accounts or with the `GUEZ_OPENCODE_CLI` and `GUEZ_GROK_CLI` environment variables. See [docs/providers.md](docs/providers.md) for details and troubleshooting.

## Key storage and security

guez never writes API keys to `config.json` or to the readings cache.

- **macOS Keychain (default)**: generic passwords under service `dev.guez.guez`, accounts `routerPlusInference`, `routerPlusManagement` and `openRouter`. Items are not synchronizable with iCloud. The app that creates an item is trusted automatically; other apps need your approval to read it.
- **Environment variables**: guez reads the variable names you configure. Defaults are `ROUTERPLUS_INFERENCE_KEY`, `ROUTERPLUS_MANAGEMENT_KEY` and `OPENROUTER_API_KEY`. For an app launched from Finder, set them with `launchctl setenv NAME value` and relaunch guez, or launch guez from a terminal. Environment variables are visible to processes running as the same user, so this mode is less isolated than the Keychain.
- **External command**: any command that prints a key to standard output. Examples:
  - 1Password: `op read "op://Private/OpenRouter/credential"`
  - Bitwarden: `bw get password "OpenRouter"`
  - pass: `pass show openrouter/api-key`
  - macOS Keychain: `security find-generic-password -s openrouter -w`
  - Environment variable: `printenv OPENROUTER_API_KEY`

  Commands run with a 15 second timeout. Results are cached in memory for 5 minutes. Do not put secrets directly in the command string: use the password manager CLI authentication or environment variables. Password manager environment variables (`OP_*`, `BW_*`, `PASSWORD_STORE_*`, `KEEPASSXC_*`, `RBW_*`, `GOPASS_*`, `PROTON_PASS_*`, `PASS_*`, `VAULT_*`, `GNUPGHOME`, `GPG_TTY`) are passed only to these user commands, never to provider CLIs.

- **Legacy migration**: if a plaintext `credentials.json` is present in the support directory, guez moves its keys to the Keychain, overwrites the file and removes it. If migration fails, the file is left untouched and a warning is shown.
- **Process hygiene**: child processes receive a minimal environment without `OPENCODE_*` variables and run from the support directory. Core dumps are disabled and new files are created with mode 600.
- **Error redaction**: known key patterns and bearer tokens are redacted from error messages before they are displayed or stored.

Ad hoc builds have a changing code identity: after rebuilding the app, macOS may ask once for permission to read existing Keychain items. A stable Developer ID signature avoids this. See [SECURITY.md](SECURITY.md) for the threat model and how to report a vulnerability.

## Configuration

Files live in `~/Library/Application Support/guez` (directory mode 700, files mode 600, excluded from Time Machine):

- `config.json`: display, providers, thresholds, colors, refresh interval, language and CLI paths. No secrets.
- `secret-settings.json`: key storage mode, environment variable names and external command strings. No keys unless you embed one in a command string.
- `snapshot.json`: last readings cache. No secrets.

Settings are also editable from the app. The default palette is "Néon rétro": turquoise `#00E5C3`, yellow `#FFD60A`, magenta `#FF2E88` and gray `#8E8E88`.

## Command line

```sh
# Run the built-in test suite (332 checks)
./dist/guez.app/Contents/MacOS/guez --self-test

# Also exercise the real macOS Keychain with a temporary service
GUEZ_TEST_KEYCHAIN=1 ./dist/guez.app/Contents/MacOS/guez --self-test

# Print a diagnostic report for the current configuration
./dist/guez.app/Contents/MacOS/guez --diagnose

# Render UI snapshots from deterministic demo data
./dist/guez.app/Contents/MacOS/guez --snapshot /tmp/guez-shots --target popover --demo
./dist/guez.app/Contents/MacOS/guez --snapshot /tmp/guez-shots --target settings --tab 2 --demo
./dist/guez.app/Contents/MacOS/guez --snapshot /tmp/guez-shots --target settings --tab 2 --demo --secret-mode command
./dist/guez.app/Contents/MacOS/guez --snapshot /tmp/guez-shots --target popover --demo --empty

# Manage the login item
./dist/guez.app/Contents/MacOS/guez --login-item status
```

Snapshot targets: `bar`, `compact`, `hover`, `popover`, `settings` (tabs: 0 Plans, 1 Colors, 2 Accounts, 3 General). Demo mode never reads real keys, never writes user files and never makes network requests.

## Development

```sh
# Build the regular app in dist/
./build.sh

# Build a side-by-side lab app in dist-lab/ with its own bundle id,
# support directory and Keychain service
./build-lab.sh

# Run the test suite
./dist/guez.app/Contents/MacOS/guez --self-test

# Scan the repository for secrets and personal paths
./Tools/check-secrets.sh

# Regenerate the hero image, poster and demo video from rendered screenshots
swiftc -O -swift-version 5 Tools/make-media.swift \
  -framework AVFoundation -framework CoreMedia -framework CoreVideo \
  -framework ImageIO -framework UniformTypeIdentifiers \
  -framework CoreText -framework CoreGraphics -framework AppKit \
  -o /tmp/make-media
/tmp/make-media docs/screenshots docs/media
```

The lab build (`./build-lab.sh`) uses bundle id `dev.guez.guez-lab`, support directory `guez-lab` and Keychain service `dev.guez.guez-lab`, so it can run next to a stable installation without touching its data.

See [CONTRIBUTING.md](CONTRIBUTING.md) and [docs/architecture.md](docs/architecture.md).

## License

MIT. See [LICENSE](LICENSE).

Bundled fonts (Rubik and Unbounded) are licensed under the SIL Open Font License 1.1; license files are in `Resources/Fonts`. Provider names and logos are trademarks of their respective owners and are used only to identify the services; see [NOTICE](NOTICE).
