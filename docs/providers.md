# Providers

guez reads usage from 19 providers, grouped in Settings > Accounts as plans and quotas, balances and API spend. Each provider can be enabled, disabled, reordered and given a short badge in Settings > Providers.

The four original plans (RouterPlus Pass, OpenCode Go, OpenRouter, Grok Ultra) are enabled by default. The 15 additional providers are disabled until you save a key for them, then enabled automatically. Saving a key never sends it anywhere except the matching provider API.

## Plans and quotas

### RouterPlus Pass

- **Endpoint**: `GET https://api.routerplus.com/v1/activity` with `group_by=day`, the model id and the current cycle range.
- **Credentials**: management read key (`tm_mk_...`) for activity. The inference key (`tm_vk_...`) is optional and used only to fetch the credit balance from `GET https://api.routerplus.com/v1/usage`.
- **Settings**: plan (Pass, Pass Plus, Pass Max) and cycle anchor day (1 to 28). The cycle starts on the anchor day of the previous or current month.
- **Estimate**: cycle tokens are converted with the Pass rate. The reading is an estimate, not an invoice.

### OpenCode Go

- **Command**: `opencode-cli api --standalone GET /api/experimental/usage/limits`.
- **Credentials**: the CLI login. guez does not store an OpenCode key.
- **Windows**: 5 hour rolling window, week and month. The bar can show the most constrained window or a specific one (Settings > Providers).
- **CLI detection**: `GUEZ_OPENCODE_CLI`, then `~/Library/Application Support/*opencode*/cli/*/opencode-cli` (newest), then `~/.opencode/bin/opencode-cli`, `/Applications/OpenCode.app/Contents/Resources/opencode-cli`, and the usual `PATH` directories. You can also pick the binary in Settings > Accounts.

### OpenRouter

- **Endpoint**: `GET https://openrouter.ai/api/v1/key` with `Authorization: Bearer <key>`.
- **Credentials**: API key (`sk-or-v1-...`).
- **Meters**: key limit and workspace budgets (day, week, month) when present. The popover shows the remaining amount and reset date.

### Grok Ultra

- **Command**: `grok usage --json`.
- **Credentials**: the CLI login (`grok login`). guez does not store a Grok key.
- **CLI detection**: `GUEZ_GROK_CLI`, then `~/.local/bin/grok`, `~/.grok/bin/grok`, `/opt/homebrew/bin/grok`, `/usr/local/bin/grok` and the usual `PATH` directories. You can also pick the binary in Settings > Accounts.

### Z.ai GLM

- **Endpoint**: `GET https://api.z.ai/api/monitor/usage/quota/limit` with the raw API key in `Authorization` (no `Bearer` prefix).
- **Credentials**: GLM Coding Plan API key.
- **Windows**: `TOKENS_LIMIT` and `CREDIT_LIMIT` entries with unit 3 (5 hour window) and unit 6 (week). `percentage` is the used share from 0 to 100. The plan level is shown when present.

### MiniMax

- **Endpoint**: `GET https://api.minimax.io/backend/account/token_plan/remains_percent` with `Authorization: Bearer <key>`. Falls back to `api.minimaxi.com` when the international endpoint fails.
- **Credentials**: M Plan or Token Plan API key.
- **Windows**: 5 hour and weekly windows from `model_remains[]`, preferring the `general` row. Status 3 (no limit) is skipped, status 2 marks the window as exhausted.
- **Errors**: the endpoint can return HTTP 200 with an error in `base_resp.status_code`; guez checks that code.

### Synthetic

- **Endpoint**: `GET https://api.synthetic.new/v2/quotas` with `Authorization: Bearer <key>`.
- **Credentials**: Synthetic API key.
- **Windows**: weekly plan limit (`planWeeklyLimit.percentRemaining` or `weeklyTokenLimit`) and rolling 5 hour limit (`rollingFiveHourLimit.remaining` / `max`). Older `subscription` responses are also read. Hourly search usage is shown as a note.

### ElevenLabs

- **Endpoint**: `GET https://api.elevenlabs.io/v1/user/subscription` with `xi-api-key: <key>`.
- **Credentials**: ElevenLabs API key.
- **Meter**: character credits (`character_count` / `character_limit`), reset date and overage amount when present.

## Balances

### DeepSeek

- **Endpoint**: `GET https://api.deepseek.com/user/balance` with `Authorization: Bearer <key>`.
- **Credentials**: DeepSeek API key.
- **Reading**: total balance from `balance_infos[]`, preferring USD when both USD and CNY are returned. Granted and topped up amounts are shown as notes.

### Moonshot Kimi

- **Endpoint**: `GET https://api.moonshot.ai/v1/users/me/balance` with `Authorization: Bearer <key>`.
- **Credentials**: Moonshot / Kimi API key.
- **Reading**: available balance in USD, with voucher and cash amounts as notes.

### Stability AI

- **Endpoint**: `GET https://api.stability.ai/v1/user/balance` with `Authorization: Bearer <key>`.
- **Credentials**: Stability AI API key.
- **Reading**: account credits. The popover shows credits and the approximate dollar value (1 credit = $0.01).

### Deepgram

- **Endpoint**: `GET https://api.deepgram.com/v1/projects` then `GET https://api.deepgram.com/v1/projects/{project_id}/balances` with `Authorization: Token <key>`.
- **Credentials**: Deepgram API key with access to the project.
- **Reading**: sum of project balances in USD. The first project is used when the key can see several.

## API spend

These providers expose monthly spend in USD, not a remaining quota. The bar shows the amount, the popover shows the month total, and no percentage is invented.

### Anthropic Claude

- **Endpoint**: `GET https://api.anthropic.com/v1/organizations/cost_report` with `x-api-key` (or Bearer) and `anthropic-version: 2023-06-01`.
- **Credentials**: organization admin key (`sk-ant-admin01-...`), not a standard API key.
- **Reading**: sum of daily cost buckets since the first day of the month in UTC. Amounts are in cents and converted to dollars.

### OpenAI

- **Endpoint**: `GET https://api.openai.com/v1/organization/costs` with `Authorization: Bearer <key>`.
- **Credentials**: organization admin key (`sk-admin-...`), not a standard API key.
- **Reading**: sum of daily cost buckets since the first day of the month in UTC.

### Cursor

- **Endpoint**: `POST https://api.cursor.com/teams/filtered-usage-events` with Basic auth using the admin key as username.
- **Credentials**: Cursor team admin key.
- **Reading**: sum of `chargedCents` (or token usage cost) for the current month, up to 10 pages of 1,000 events.

### GitHub Copilot

- **Endpoint**: `GET https://api.github.com/user`, then `GET https://api.github.com/users/{login}/settings/billing/ai_credit/usage?year=&month=`.
- **Credentials**: GitHub token with billing read permission (`ghp_...` or fine-grained `github_pat_...`).
- **Reading**: net amount in USD and AI credits for the current month.

### Together AI

- **Endpoint**: `GET https://api.together.ai/v1/org/billing/usage?month=YYYY-MM` with `Authorization: Bearer <key>`.
- **Credentials**: organization-scoped API key. Project keys return 403.
- **Reading**: sum of line item costs for the current month, following `next_cursor` up to 10 pages.

### Fireworks AI

- **Endpoint**: `GET https://api.fireworks.ai/v1/accounts` then `GET https://api.fireworks.ai/v1/accounts/{account_id}/billing/summary` with `Authorization: Bearer <key>`.
- **Credentials**: Fireworks account API key.
- **Reading**: sum of line item costs for the current month (`units` + `nanos`).

### Vercel

- **Endpoint**: `GET https://api.vercel.com/v2/teams` then `GET https://api.vercel.com/v1/billing/charges` with `Authorization: Bearer <token>`.
- **Credentials**: Vercel token with billing access for the team.
- **Reading**: sum of `BilledCost` from the FOCUS JSONL response for the current month. The first team is used when the token can see several.

## Testing a provider

Settings > Accounts has a **Test connection** button for each provider. It resolves the current credentials and performs one fetch. The result is shown next to the button. Errors are redacted before display. **Test all** only tests providers that are ready.

## Troubleshooting

- **OpenCode CLI not found**: install the OpenCode CLI or choose its path in Settings > Accounts. The app runs CLIs from the support directory with a minimal environment; `OPENCODE_*` variables from the parent process are intentionally not passed.
- **Grok CLI not signed in**: run `grok login` in Terminal, then test again.
- **RouterPlus 401**: check that the management key is a read key (`tm_mk_...`) and not an inference key.
- **OpenRouter 401**: check that the key is active and not restricted to a different workspace.
- **Anthropic or OpenAI 401 / 403**: use an organization admin key, not a standard inference key.
- **Together AI 403**: use an organization-scoped key, not a project key.
- **GitHub 403 / 404**: the token needs billing read permission and the account must have Copilot AI credit usage.
- **Vercel empty or 403**: the token needs billing access for the team; Pro or Enterprise plans expose billing charges.
- **Cursor 401 / 403**: use a team admin key, not a personal API key.
- **MiniMax invalid key**: the API can return HTTP 200 with `base_resp.status_code` set; guez reports the business error.
- **Z.ai 401**: paste the raw key without the `Bearer` prefix; guez adds the expected header itself.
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
