import Foundation

enum ProviderCategory: String, CaseIterable {
    case quota
    case balance
    case spend

    var title: String {
        switch self {
        case .quota: return T("Forfaits et quotas", "Plans and quotas")
        case .balance: return T("Soldes", "Balances")
        case .spend: return T("Dépenses API", "API spend")
        }
    }
}

struct ProviderKeySpec {
    let key: SecretKey
    let label: String
    let placeholder: String
    let hint: String
    let linkTitle: String?
    let linkURL: URL?
    let commandPlaceholder: String
}

extension ProviderID {
    /// The four providers shipped in guez 1.3. They stay enabled by default.
    var isOriginal: Bool {
        switch self {
        case .openCodeGo, .routerPlus, .openRouter, .grokUltra: return true
        default: return false
        }
    }

    var isEnabledByDefault: Bool { isOriginal }

    var isCLIProvider: Bool {
        switch self {
        case .openCodeGo, .grokUltra, .antigravity, .codex, .copilotCLI, .cursorCLI, .amp, .kiro:
            return true
        default:
            return false
        }
    }

    /// Providers read from a local source (statusline file or OAuth file) without a CLI path or API key field.
    var isLocalSourceProvider: Bool {
        switch self {
        case .claudeCode, .gemini: return true
        default: return false
        }
    }

    /// Short status shown in Accounts and onboarding.
    func statusText(ready: Bool) -> String {
        if isCLIProvider {
            return ready ? T("Prêt", "Ready") : T("Non installé", "Not installed")
        }
        if isLocalSourceProvider {
            return ready ? T("Source détectée", "Source detected") : T("Source à configurer", "Source needed")
        }
        return ready ? T("Clé enregistrée", "Key saved") : T("Clé à ajouter", "Key needed")
    }

    var category: ProviderCategory {
        switch self {
        case .openCodeGo, .routerPlus, .openRouter, .grokUltra,
             .zai, .minimax, .synthetic, .elevenLabs,
             .claudeCode, .codex, .gemini, .antigravity, .copilotCLI, .cursorCLI, .amp, .kiro:
            return .quota
        case .deepSeek, .moonshot, .stability, .deepgram:
            return .balance
        case .anthropic, .openAI, .cursor, .githubCopilot, .together, .fireworks, .vercel:
            return .spend
        }
    }

    /// SF Symbol used when no bundled PNG icon exists.
    var symbolName: String {
        switch self {
        case .openCodeGo: return "chevron.left.forwardslash.chevron.right"
        case .routerPlus: return "arrow.triangle.branch"
        case .openRouter: return "arrow.triangle.merge"
        case .grokUltra: return "bolt.fill"
        case .zai: return "square.stack.3d.up.fill"
        case .minimax: return "chart.bar.fill"
        case .synthetic: return "atom"
        case .elevenLabs: return "waveform"
        case .deepSeek: return "waveform.path.ecg"
        case .moonshot: return "moon.stars.fill"
        case .stability: return "photo.fill"
        case .deepgram: return "waveform.badge.mic"
        case .anthropic: return "sparkles"
        case .openAI: return "circle.hexagongrid.fill"
        case .cursor: return "cursorarrow.rays"
        case .githubCopilot: return "chevron.left.forwardslash.chevron.right"
        case .together: return "person.2.fill"
        case .fireworks: return "sparkle"
        case .vercel: return "triangle.fill"
        case .claudeCode: return "terminal.fill"
        case .codex: return "terminal.fill"
        case .gemini: return "sparkles"
        case .antigravity: return "atom"
        case .copilotCLI: return "chevron.left.forwardslash.chevron.right"
        case .cursorCLI: return "cursorarrow.rays"
        case .amp: return "bolt.fill"
        case .kiro: return "moon.stars.fill"
        }
    }

    /// Keys that make the provider ready. RouterPlus only needs its management key.
    var requiredKeys: [SecretKey] {
        switch self {
        case .openCodeGo, .grokUltra: return []
        case .routerPlus: return [.routerPlusManagement]
        case .openRouter: return [.openRouter]
        case .zai: return [.zai]
        case .minimax: return [.minimax]
        case .synthetic: return [.synthetic]
        case .elevenLabs: return [.elevenLabs]
        case .deepSeek: return [.deepSeek]
        case .moonshot: return [.moonshot]
        case .stability: return [.stability]
        case .deepgram: return [.deepgram]
        case .anthropic: return [.anthropicAdmin]
        case .openAI: return [.openAIAdmin]
        case .cursor: return [.cursor]
        case .githubCopilot: return [.githubToken]
        case .together: return [.together]
        case .fireworks: return [.fireworks]
        case .vercel: return [.vercel]
        case .claudeCode, .codex, .gemini, .antigravity, .copilotCLI, .cursorCLI, .amp, .kiro:
            return []
        }
    }

    var keySpecs: [ProviderKeySpec] {
        switch self {
        case .openCodeGo, .grokUltra, .claudeCode, .codex, .gemini, .antigravity, .copilotCLI, .cursorCLI, .amp, .kiro:
            return []
        case .routerPlus:
            return [
                ProviderKeySpec(
                    key: .routerPlusManagement,
                    label: T("Clé de gestion", "Management key"),
                    placeholder: T("Collez votre clé", "Paste your key"),
                    hint: T("Nécessaire pour lire l'usage du forfait.", "Required to read plan usage."),
                    linkTitle: nil,
                    linkURL: nil,
                    commandPlaceholder: "op read \"op://Private/RouterPlus/management\""
                ),
                ProviderKeySpec(
                    key: .routerPlusInference,
                    label: T("Clé d'inférence", "Inference key"),
                    placeholder: T("Collez votre clé", "Paste your key"),
                    hint: T("Optionnelle : affiche le solde de crédit.", "Optional: shows your credit balance."),
                    linkTitle: nil,
                    linkURL: nil,
                    commandPlaceholder: "op read \"op://Private/RouterPlus/inference\""
                )
            ]
        case .openRouter:
            return [
                ProviderKeySpec(
                    key: .openRouter,
                    label: T("Clé API", "API key"),
                    placeholder: T("Collez votre clé", "Paste your key"),
                    hint: T("Gratuite sur openrouter.ai/keys", "Free at openrouter.ai/keys"),
                    linkTitle: T("Ouvrir openrouter.ai/keys", "Open openrouter.ai/keys"),
                    linkURL: URL(string: "https://openrouter.ai/keys"),
                    commandPlaceholder: "op read \"op://Private/OpenRouter/credential\""
                )
            ]
        case .zai:
            return [spec(.zai, "Clé API", "API key", "Collez votre clé", "Paste your key",
                         "Clé du forfait GLM Coding Plan.", "GLM Coding Plan key.",
                         "Ouvrir z.ai", "Open z.ai", "https://z.ai/manage-apikey/apikey-list",
                         "op read \"op://Private/Zai/credential\"")]
        case .minimax:
            return [spec(.minimax, "Clé API", "API key", "Collez votre clé", "Paste your key",
                         "Clé du forfait M Plan ou Token Plan.", "M Plan or Token Plan key.",
                         "Ouvrir platform.minimax.io", "Open platform.minimax.io",
                         "https://platform.minimax.io/user-center/basic-information/interface-key",
                         "op read \"op://Private/MiniMax/credential\"")]
        case .synthetic:
            return [spec(.synthetic, "Clé API", "API key", "Collez votre clé", "Paste your key",
                         "Clé API Synthetic.", "Synthetic API key.",
                         "Ouvrir synthetic.new", "Open synthetic.new", "https://synthetic.new",
                         "op read \"op://Private/Synthetic/credential\"")]
        case .elevenLabs:
            return [spec(.elevenLabs, "Clé API", "API key", "Collez votre clé", "Paste your key",
                         "Clé API ElevenLabs.", "ElevenLabs API key.",
                         "Ouvrir elevenlabs.io", "Open elevenlabs.io",
                         "https://elevenlabs.io/app/settings/api-keys",
                         "op read \"op://Private/ElevenLabs/credential\"")]
        case .deepSeek:
            return [spec(.deepSeek, "Clé API", "API key", "sk-…", "sk-…",
                         "Clé API DeepSeek.", "DeepSeek API key.",
                         "Ouvrir platform.deepseek.com", "Open platform.deepseek.com",
                         "https://platform.deepseek.com/api_keys",
                         "op read \"op://Private/DeepSeek/credential\"")]
        case .moonshot:
            return [spec(.moonshot, "Clé API", "API key", "sk-…", "sk-…",
                         "Clé API Moonshot / Kimi.", "Moonshot / Kimi API key.",
                         "Ouvrir platform.kimi.ai", "Open platform.kimi.ai",
                         "https://platform.kimi.ai/console/api-keys",
                         "op read \"op://Private/Moonshot/credential\"")]
        case .stability:
            return [spec(.stability, "Clé API", "API key", "sk-…", "sk-…",
                         "Clé API Stability AI.", "Stability AI API key.",
                         "Ouvrir platform.stability.ai", "Open platform.stability.ai",
                         "https://platform.stability.ai/account/keys",
                         "op read \"op://Private/Stability/credential\"")]
        case .deepgram:
            return [spec(.deepgram, "Clé API", "API key", "Collez votre clé", "Paste your key",
                         "Clé API du projet Deepgram.", "Deepgram project API key.",
                         "Ouvrir console.deepgram.com", "Open console.deepgram.com",
                         "https://console.deepgram.com/",
                         "op read \"op://Private/Deepgram/credential\"")]
        case .anthropic:
            return [spec(.anthropicAdmin, "Clé admin", "Admin key", "sk-ant-admin01-…", "sk-ant-admin01-…",
                         "Clé d'administration de l'organisation, pas une clé API standard.",
                         "Organization admin key, not a standard API key.",
                         "Ouvrir console.anthropic.com", "Open console.anthropic.com",
                         "https://console.anthropic.com/settings/keys",
                         "op read \"op://Private/Anthropic/admin-key\"")]
        case .openAI:
            return [spec(.openAIAdmin, "Clé admin", "Admin key", "sk-admin-…", "sk-admin-…",
                         "Clé d'administration de l'organisation, pas une clé API standard.",
                         "Organization admin key, not a standard API key.",
                         "Ouvrir platform.openai.com", "Open platform.openai.com",
                         "https://platform.openai.com/settings/organization/admin-keys",
                         "op read \"op://Private/OpenAI/admin-key\"")]
        case .cursor:
            return [spec(.cursor, "Clé admin équipe", "Team admin key", "Collez votre clé", "Paste your key",
                         "Clé d'administration d'équipe Cursor.", "Cursor team admin key.",
                         "Ouvrir cursor.com", "Open cursor.com",
                         "https://cursor.com/dashboard?tab=integrations",
                         "op read \"op://Private/Cursor/admin-key\"")]
        case .githubCopilot:
            return [spec(.githubToken, "Jeton GitHub", "GitHub token", "ghp_… ou github_pat_…", "ghp_… or github_pat_…",
                         "Jeton avec accès lecture à la facturation (plan).",
                         "Token with read access to billing (plan).",
                         "Ouvrir github.com/settings/tokens", "Open github.com/settings/tokens",
                         "https://github.com/settings/tokens",
                         "op read \"op://Private/GitHub/billing-token\"")]
        case .together:
            return [spec(.together, "Clé organisation", "Organization key", "Collez votre clé", "Paste your key",
                         "Clé API de portée organisation, pas projet.",
                         "Organization-scoped API key, not project.",
                         "Ouvrir api.together.ai", "Open api.together.ai",
                         "https://api.together.ai/settings/api-keys",
                         "op read \"op://Private/Together/org-key\"")]
        case .fireworks:
            return [spec(.fireworks, "Clé API", "API key", "Collez votre clé", "Paste your key",
                         "Clé API du compte Fireworks.", "Fireworks account API key.",
                         "Ouvrir app.fireworks.ai", "Open app.fireworks.ai",
                         "https://app.fireworks.ai/settings/users/api-keys",
                         "op read \"op://Private/Fireworks/credential\"")]
        case .vercel:
            return [spec(.vercel, "Jeton Vercel", "Vercel token", "Collez votre jeton", "Paste your token",
                         "Jeton avec accès facturation de l'équipe.",
                         "Token with billing access for the team.",
                         "Ouvrir vercel.com/account/tokens", "Open vercel.com/account/tokens",
                         "https://vercel.com/account/tokens",
                         "op read \"op://Private/Vercel/token\"")]
        }
    }

    private func spec(_ key: SecretKey,
                      _ frLabel: String, _ enLabel: String,
                      _ frPlaceholder: String, _ enPlaceholder: String,
                      _ frHint: String, _ enHint: String,
                      _ frLink: String, _ enLink: String,
                      _ url: String,
                      _ command: String) -> ProviderKeySpec {
        ProviderKeySpec(
            key: key,
            label: T(frLabel, enLabel),
            placeholder: T(frPlaceholder, enPlaceholder),
            hint: T(frHint, enHint),
            linkTitle: T(frLink, enLink),
            linkURL: URL(string: url),
            commandPlaceholder: command
        )
    }
}
