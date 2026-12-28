# Security policy

## Supported versions

Security fixes are provided for the latest release (currently 1.3.x).

## Reporting a vulnerability

Please use GitHub private vulnerability reporting on this repository. Do not open a public issue with a proof of concept that contains real keys, tokens or personal data.

Include the affected version, macOS version, steps to reproduce and the impact. Redact secrets from logs and screenshots.

## Design

guez is a local menu bar app. It has no server, no account and no telemetry.

### Key storage

- **Default: macOS Keychain.** Keys are stored as generic passwords under service `dev.guez.guez`, one item per key, with `kSecAttrSynchronizable` set to false. The app that creates an item is trusted by the Keychain; other apps need user approval to read it. No plaintext key file is created.
- **Environment variables (optional).** guez reads the variable names configured by the user. This mode is less isolated because environment variables can be read by processes running as the same user.
- **External command (optional).** guez runs the command configured by the user with `/bin/sh -c`, a 15 second timeout, no standard input and a minimal environment. The first non-empty line of standard output is used as the key and kept in memory only. Results are cached in memory for 5 minutes. Error output is redacted before display.
- **Legacy migration.** A plaintext `credentials.json` from older builds is migrated to the Keychain, overwritten with zeros, synchronized and removed. If migration fails, the file is kept and a warning is shown.

### Files

- Support directory: `~/Library/Application Support/guez`, mode 700, excluded from Time Machine.
- `config.json`, `secret-settings.json`, `snapshot.json`: mode 600. They never contain API keys. `secret-settings.json` can contain user command strings; do not embed secrets in them.
- New files are created with `umask 077`. Core dumps are disabled with `setrlimit(RLIMIT_CORE, 0)`.

### Child processes

- Provider CLIs receive a minimal environment: `HOME`, `USER`, `LOGNAME`, `TMPDIR`, `SHELL`, locale variables, `TERM`, XDG directories, `SSH_AUTH_SOCK`, a controlled `PATH`, and provider authentication variables (`GROK_*`, `XAI_*`, `OPENROUTER_*`, `ROUTERPLUS_*`).
- `OPENCODE_*`, `PWD` and `OLDPWD` from the parent process are not passed. The working directory is the support directory.
- Password manager variables (`OP_*`, `BW_*`, `PASSWORD_STORE_*`, `KEEPASSXC_*`, `RBW_*`, `GOPASS_*`, `PROTON_PASS_*`, `PASS_*`, `VAULT_*`, `GNUPGHOME`, `GPG_TTY`) are passed only to user-configured external commands, never to provider CLIs.

### Network

- Requests go only to the provider endpoints listed in the README and to local CLIs.
- `URLSession` uses an ephemeral configuration with no shared cookie or credential storage.
- No analytics, crash reporting or update check is performed.

### Error handling

- Known key formats (`sk-or-v1-...`, `tm_vk_...`, `tm_mk_...`, `sk-...`) and `Bearer` tokens are redacted from error messages before display or caching.

## Threat model

guez protects API keys against other apps and processes running as the same user that try to read them from disk without consent. With the default Keychain mode, another app cannot read a key silently; macOS requires user approval.

guez does not protect against:

- Malware running as the same user with the ability to control the UI, approve Keychain prompts or inject code into guez.
- A compromised provider CLI, password manager CLI or provider API.
- Environment variables being read by other processes of the same user in environment mode.
- Secrets embedded by the user in an external command string stored in `secret-settings.json`.

## Signing

Local builds are ad hoc signed and not notarized. Ad hoc signatures change on every rebuild, so macOS may ask once for Keychain access after a rebuild. Release builds should be signed with a Developer ID certificate and notarized.

## Secrets in the repository

The repository must never contain real keys, tokens or personal paths. Run `./Tools/check-secrets.sh` before committing. CI runs the same scan.
