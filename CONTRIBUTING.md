# Contributing

Thanks for helping improve guez.

## Build and test

Requirements: macOS 14 or later and the Xcode Command Line Tools.

```sh
./build.sh
./dist/guez.app/Contents/MacOS/guez --self-test
GUEZ_TEST_KEYCHAIN=1 ./dist/guez.app/Contents/MacOS/guez --self-test
./Tools/check-secrets.sh
```

`GUEZ_TEST_KEYCHAIN=1` exercises the real macOS Keychain with a temporary service and deletes its test item. It is off by default so tests never trigger a Keychain prompt unexpectedly.

For UI work, build the lab app and render snapshots:

```sh
./build-lab.sh
./dist-lab/guez-lab.app/Contents/MacOS/guez-lab --snapshot /tmp/guez-shots --target popover --demo
./dist-lab/guez-lab.app/Contents/MacOS/guez-lab --snapshot /tmp/guez-shots --target settings --tab 2 --demo --secret-mode command
```

The lab app uses a separate bundle id, support directory and Keychain service. It never touches a stable installation.

## Guidelines

- Keep the app dependency-free: AppKit, SwiftUI, Combine, Security, ServiceManagement and CoreText only.
- Keep user-facing strings bilingual (French and English) through `T("français", "English")`.
- Add or update checks in `Sources/SelfTest.swift` for behavior changes.
- Never commit real keys, tokens, personal paths or screenshots containing real account data. Use `--demo` snapshots.
- Do not log secrets. Redact error output with `SecretRedactor`.
- Keep files in the support directory at mode 600 and the directory at mode 700.
- Avoid em dashes in user-facing text. Use colons, commas or parentheses.
- Keep the visual language consistent with the "Néon rétro" palette and the rectangular panel style.

## Pull requests

- Describe what changed and how it was verified (commands, test counts, screenshots at 390 px and 1440 px when relevant).
- Run the self-test and the secret scan before opening a pull request.
- Keep changes focused. One topic per pull request.

## License

By contributing, you agree that your contributions are licensed under the MIT License.
