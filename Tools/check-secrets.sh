#!/bin/zsh
# Vérifie qu'aucun secret ni chemin personnel ne traîne dans les fichiers versionnés.
set -euo pipefail
cd "$(dirname "$0")/.."

PATTERNS=(
    'sk-or-v1-[A-Za-z0-9_-]{32,}'
    'tm_vk_[A-Za-z0-9_-]{24,}'
    'tm_mk_[A-Za-z0-9_-]{24,}'
    'sk-[A-Za-z0-9_-]{32,}'
    'ghp_[A-Za-z0-9]{36}'
    'github_pat_[A-Za-z0-9_]{40,}'
    'AKIA[0-9A-Z]{16}'
    '-----BEGIN [A-Z ]*PRIVATE KEY-----'
    '/Users/igg'
    'guezito'
    'Hermes'
    'tailscale'
)

INCLUDES=(
    --include='*.swift' --include='*.md' --include='*.sh' --include='*.yml'
    --include='*.yaml' --include='*.json' --include='*.plist' --include='*.txt'
)

TMPFILE="$(mktemp)"
trap 'rm -f "$TMPFILE"' EXIT
failed=0
for pattern in "${PATTERNS[@]}"; do
    if grep -RInE "${INCLUDES[@]}" --exclude-dir=.git --exclude-dir=dist --exclude-dir=dist-lab --exclude-dir=build --exclude='check-secrets.sh' -- "$pattern" . >"$TMPFILE" 2>/dev/null; then
        echo "Motif suspect trouvé : $pattern"
        cat "$TMPFILE"
        failed=1
    fi
done

if [[ $failed -ne 0 ]]; then
    echo "ÉCHEC : secrets ou chemins personnels détectés."
    exit 1
fi
echo "Scan secrets OK"
