# Providers

guez reads usage from four providers. Each provider can be enabled, disabled, reordered and given a short badge in Settings > Plans.

## RouterPlus Pass

- **Endpoint**: `GET https://api.routerplus.com/v1/activity` with `group_by=day`, the model id and the current cycle range.
- **Credentials**: management read key (`tm_mk_...`) for activity. The inference key (`tm_vk_...`) is optional and used only to fetch the credit balance from `GET https://api.routerplus.com/v1/usage`.
- **Settings**: plan (Pass, Pass Plus, Pass Max) and cycle anchor day (1 to 28). The cycle starts on the anchor day of the previous or current month.
- **Estimate**: cycle tokens are converted with the Pass rate. The reading is an estimate, not an invoice.

## OpenCode Go

- **Command**: `opencode-cli api --standalone GET /api/experimental/usage/limits`.
- **Credentials**: the CLI login. guez does not store an OpenCode key.
- **Windows**: 5 hour rolling window, week and month. The bar can show the most constrained window or a specific one (Settings > Plans).
- **CLI detection**: `GUEZ_OPENCODE_CLI`, then `~/Library/Application Support/*opencode*/cli/*/opencode-cli` (newest), then `~/.opencode/bin/opencode-cli`, `/Applications/OpenCode.app/Contents/Resources/opencode-cli`, and the usual `PATH` directories. You can also pick the binary in Settings > Accounts.

## OpenRouter

- **Endpoint**: `GET https://openrouter.ai/api/v1/key` with `Authorization: Bearer <key>`.
- **Credentials**: API key (`sk-or-v1-...`).
- **Meters**: key limit and workspace budgets (day, week, month) when present. The popover shows the remaining amount and reset date.

## Grok Ultra

- **Command**: `grok usage --json`.
- **Credentials**: the CLI login (`grok login`). guez does not store a Grok key.
- **CLI detection**: `GUEZ_GROK_CLI`, then `~/.local/bin/grok`, `~/.grok/bin/grok`, `/opt/homebrew/bin/grok`, `/usr/local/bin/grok` and the usual `PATH` directories. You can also pick the binary in Settings > Accounts.

## Testing a provider

Settings > Accounts has a **Test connection** button for each provider. It resolves the current credentials and performs one fetch. The result is shown next to the button. Errors are redacted before display.

## Troubleshooting

- **OpenCode CLI not found**: install the OpenCode CLI or choose its path in Settings > Accounts. The app runs CLIs from the support directory with a minimal environment; `OPENCODE_*` variables from the parent process are intentionally not passed.
- **Grok CLI not signed in**: run `grok login` in Terminal, then test again.
- **RouterPlus 401**: check that the management key is a read key (`tm_mk_...`) and not an inference key.
- **OpenRouter 401**: check that the key is active and not restricted to a different workspace.
- **Keychain prompt after rebuild**: ad hoc signatures change on every build. Approve once or sign the app with a stable Developer ID certificate.
- **Environment variables not found**: an app launched from Finder does not inherit shell exports. Use `launchctl setenv NAME value` and relaunch, or launch the app from a terminal.

## Secret manager examples

Use Settings > Accounts > Storage mode > External command and enter one command per key. The command must print the key on standard output.

| Manager | Example command |
| --- | --- |
| 1Password CLI | `op read "op://Private/OpenRouter/credential"` |
| Bitwarden CLI | `bw get password "OpenRouter"` |
| pass | `pass show openrouter/api-key` |
| macOS Keychain | `security find-generic-password -s openrouter -w` |
| Environment variable | `printenv OPENROUTER_API_KEY` |

The same pattern works for any CLI that prints a secret to standard output. Do not embed secrets directly in the command string.
