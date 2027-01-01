# Providers

guez reads usage from 27 providers, grouped in Settings > Accounts as plans and quotas, balances and API spend. Each provider can be enabled, disabled, reordered and given a short badge in Settings > Providers.

The four original plans (RouterPlus Pass, OpenCode Go, OpenRouter, Grok Ultra) are enabled by default. The 23 additional providers are disabled until you save a key for them or enable them in Settings > Accounts. Detected CLIs and local sources show as ready, and the Search button enables detected CLIs. Saving a key never sends it anywhere except the matching provider API.

The second wave (Claude Code, Codex, Gemini, Antigravity, Copilot CLI, Cursor CLI, Amp, Kiro) reads local CLIs or local OAuth files. Cursor CLI output (`Plan`, `Weekly limit`, `Next reset`) was verified locally against `cursor-agent usage`; the other sources are covered by fixtures in `--self-test` and are not verified in production on a signed-in account. Errors are shown in plain language. guez never refreshes, writes or stores OAuth tokens.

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

- **Endpoints**: `GET https://openrouter.ai/api/v1/credits` for the remaining account credit (`total_credits - total_usage`), and `GET https://openrouter.ai/api/v1/key` for daily, weekly and monthly spend. Both use `Authorization: Bearer <key>`.
- **Credentials**: API key (`sk-or-v1-...`).
- **Display**: usage percentage of the account credit (`total_usage / total_credits`), with the remaining and used amounts in the subtitle, like RouterPlus Pass. If the credits endpoint is unavailable, guez falls back to the key limit and workspace budgets (day, week, month) when present.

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

### Claude Code

- **Statusline bridge (default)**: Settings > Accounts installs a small script in the guez support directory and points `~/.claude/settings.json` `statusLine` to it. The original `settings.json` is backed up as `settings.json.guez-backup` and any previous statusline command is preserved and still runs. The script captures the JSON Claude Code sends on stdin (`rate_limits.five_hour` and `rate_limits.seven_day`) into `claude-statusline.json`.
- **OAuth (optional)**: read-only access to the `Claude Code-credentials` Keychain item or `~/.claude/.credentials.json`, then `GET https://api.anthropic.com/api/oauth/usage` with `anthropic-beta: oauth-2025-04-20`. The token is never refreshed or stored by guez.
- **Windows**: 5 hour and weekly. The statusline fields are only present on Pro, Max and Ultra plans and after the first API response. `refreshInterval` requires Claude Code 2.1.97 or later.
- **Errors**: missing statusline file, expired token or denied Keychain access produce a clear message asking to run Claude Code again.

### Codex

- **Primary**: `codex app-server` with newline-delimited JSON-RPC (`initialize`, `initialized`, `account/rateLimits/read`). Reads `rateLimits.primary` and `secondary` (`usedPercent`, `windowDurationMins`, `resetsAt`).
- **Fallback (non-official)**: `~/.codex/auth.json` (`tokens.access_token`, `tokens.account_id`) then `GET https://chatgpt.com/backend-api/wham/usage` with `Authorization: Bearer` and `ChatGPT-Account-Id`. Reads `rate_limit.primary_window` and `secondary_window`.
- **Windows**: 5 hour (300 minutes) and week (10,080 minutes). Reset credits are shown as a note when present.
- **Errors**: expired session asks to run `codex` again; guez never refreshes the token.

### Gemini

- **Source**: `~/.gemini/oauth_creds.json` (`access_token`, `expiry_date`), read-only. No refresh.
- **Endpoints**: `POST https://cloudcode-pa.googleapis.com/v1internal:loadCodeAssist` then `POST https://cloudcode-pa.googleapis.com/v1internal:retrieveUserQuota` with the project id.
- **Meters**: one meter per model, keeping the most constrained bucket (`remainingFraction`, `resetTime`).
- **Eligibility**: Gemini CLI OAuth quotas are limited to Workspace and Enterprise accounts; personal OAuth was discontinued on 18 June 2026. A 401 or 403 shows a clear eligibility message.

### Antigravity

- **Command**: `agy usage --json` (Antigravity CLI 1.5.22 or later).
- **Reading**: groups and buckets (`remaining_fraction`, `window`, `reset_time`). A reset time at the Unix epoch means no reset. Buckets without `remaining_fraction` are skipped.
- **CLI detection**: `GUEZ_ANTIGRAVITY_CLI`, then `~/.local/bin/agy`, `~/.antigravity/bin/agy`, `/opt/homebrew/bin/agy`, `/usr/local/bin/agy` and the usual `PATH` directories.

### Copilot CLI

- **Command**: `copilot --headless --no-auto-update --stdio` with `Content-Length` framed JSON-RPC (`connect`, then `account.getQuota`).
- **Reading**: `quotaSnapshots` (`premium_interactions`, `chat`, `completions`). Unlimited entitlements and zero-entitlement snapshots are skipped. The newer `meters[]` shape is also tolerated.
- **Note**: guez never runs `copilot -p /usage`, which would consume premium requests.

### Cursor CLI

- **Command**: `cursor-agent usage`.
- **Reading**: `Plan:`, `Monthly limit: N%` or `Weekly limit: N%` (used percentage) and `Next reset: Month D, HH:MM` resolved to the next UTC occurrence.
- **Note**: some Cursor CLI versions do not expose a reliable `usage` subcommand. In that case guez shows a clear message instead of inventing a value.

### Amp

- **Command**: `amp usage`.
- **Reading**: `Amp Free` daily percentage or dollar allowance, `Amp <plan> Tier` agent usage, `Amp <plan> Subscription` other and orb usage, individual credits and workspace balances. ANSI escapes and `**` markers are stripped.
- **Fallback**: when only individual credits are present, the reading is shown as a balance.

### Kiro

- **Command**: `kiro-cli chat --no-interactive "/usage"`.
- **Reading**: monthly plan credits (`X%` used and `(X of Y covered in plan)`, reset date `MM/DD`) and bonus credits (`X/Y credits used, expires in N days`).
- **Note**: `/usage` starts a chat session and the CLI may create empty session files. guez never deletes them. Organization-managed accounts without metrics show a clear message.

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
- **Claude Code statusline empty**: install the statusline bridge in Settings > Accounts, run Claude Code 2.1 or later and wait for the first API response. The statusline only reports limits on Pro, Max and Ultra plans.
- **Claude Code OAuth denied**: approve guez in the macOS Keychain prompt, or run Claude Code again to refresh its session. guez never refreshes the token itself.
- **Codex session expired**: run `codex` in Terminal to sign in again.
- **Gemini not eligible**: Gemini CLI OAuth quotas are limited to Workspace and Enterprise accounts; personal accounts receive a 401 or 403.
- **Cursor CLI has no quota**: some versions do not expose `cursor-agent usage`; update the CLI or use the Cursor API spend provider instead.
- **Kiro managed by organization**: the CLI does not expose monthly credits for organization-managed accounts.
- **Amp not signed in**: run `amp` in Terminal to sign in, then test again.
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
