#!/bin/bash
# claude-code-statusline インストーラー
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST_DIR="${HOME}/.claude/scripts"
SETTINGS="${HOME}/.claude/settings.json"

echo "=== claude-code-statusline インストール ==="
echo ""

# 依存チェック
for cmd in jq python3 curl security; do
    if ! command -v "$cmd" > /dev/null 2>&1; then
        echo "エラー: $cmd が必要です"
        exit 1
    fi
done

# スクリプトをコピー
mkdir -p "$DEST_DIR"
cp "${REPO_DIR}/scripts/statusline.sh"       "${DEST_DIR}/statusline.sh"
cp "${REPO_DIR}/scripts/fetch-rate-limit.sh" "${DEST_DIR}/fetch-rate-limit.sh"
cp "${REPO_DIR}/scripts/set-reset.sh"        "${DEST_DIR}/set-reset.sh"
chmod +x "${DEST_DIR}/statusline.sh" \
         "${DEST_DIR}/fetch-rate-limit.sh" \
         "${DEST_DIR}/set-reset.sh"
echo "✓ スクリプトを ${DEST_DIR} にインストールしました"

# settings.json に statusLine を追加
if [ ! -f "$SETTINGS" ]; then
    echo "{}" > "$SETTINGS"
fi

python3 - <<PYEOF
import json, sys

path = "${SETTINGS}"
with open(path) as f:
    settings = json.load(f)

entry = {
    "type": "command",
    "command": "${DEST_DIR}/statusline.sh"
}

if settings.get("statusLine") == entry:
    print("✓ statusLine は設定済みです（変更なし）")
    sys.exit(0)

settings["statusLine"] = entry

with open(path, "w") as f:
    json.dump(settings, f, indent=2, ensure_ascii=False)
    f.write("\n")

print("✓ statusLine を settings.json に追加しました")
PYEOF

echo ""
echo "=== インストール完了 ==="
echo ""
echo "次回 claude を起動すると statusline が表示されます。"
echo ""
echo "表示内容:"
echo "  Line 1: [モデル名] effort:XX think:on/off 🌿 ブランチ名"
echo "  Line 2: ████░░░░ XX% | ¥コスト | ⏱Xm Ys | ████░░░░ XX% | ♻️ Xh Ym"
echo "           コンテキスト             クォータ消費率    リセットまで"
echo ""
echo "カスタマイズ:"
echo "  為替レート変更: USD_JPY_RATE=155 を ~/.zshrc に追加"
