#!/bin/bash
# Claude APIのレート制限情報を取得してキャッシュする
# statusline-harness.sh から呼ばれる（5分キャッシュ）

CACHE_FILE="${HOME}/.claude/state/rate-limit-info.json"
CACHE_TTL=300  # 5分
mkdir -p "$(dirname "$CACHE_FILE")"

# キャッシュが有効か確認
if [ -f "$CACHE_FILE" ]; then
    CACHE_AGE=$(( $(date +%s) - $(stat -f %m "$CACHE_FILE" 2>/dev/null || stat -c %Y "$CACHE_FILE" 2>/dev/null || echo 0) ))
    if [ "$CACHE_AGE" -lt "$CACHE_TTL" ]; then
        cat "$CACHE_FILE"
        exit 0
    fi
fi

# keychainからOAuthトークンを取得
TOKEN=$(security find-generic-password -a "$USER" -w -s "Claude Code-credentials" 2>/dev/null | \
    python3 -c "import sys,json; d=json.load(sys.stdin); print(d['claudeAiOauth']['accessToken'])" 2>/dev/null)

if [ -z "$TOKEN" ]; then
    echo "{}" > "$CACHE_FILE"
    echo "{}"
    exit 0
fi

# 最小APIコール（1トークン）でヘッダー取得
RESPONSE=$(curl -si "https://api.anthropic.com/v1/messages" \
    -H "Authorization: Bearer $TOKEN" \
    -H "anthropic-version: 2023-06-01" \
    -H "Content-Type: application/json" \
    -d '{"model":"claude-haiku-4-5-20251001","max_tokens":1,"messages":[{"role":"user","content":"hi"}]}' \
    --max-time 10 2>/dev/null)

RESET=$(echo "$RESPONSE" | grep -i "^anthropic-ratelimit-unified-5h-reset:" | awk '{print $2}' | tr -d '[:space:]')
UTIL=$(echo "$RESPONSE" | grep -i "^anthropic-ratelimit-unified-5h-utilization:" | awk '{print $2}' | tr -d '[:space:]')
RESET_7D=$(echo "$RESPONSE" | grep -i "^anthropic-ratelimit-unified-7d-reset:" | awk '{print $2}' | tr -d '[:space:]')
UTIL_7D=$(echo "$RESPONSE" | grep -i "^anthropic-ratelimit-unified-7d-utilization:" | awk '{print $2}' | tr -d '[:space:]')

if [ -n "$RESET" ]; then
    python3 -c "
import json
data = {
    'reset_5h': int('$RESET') if '$RESET' else 0,
    'utilization_5h': float('$UTIL') if '$UTIL' else 0,
    'reset_7d': int('$RESET_7D') if '$RESET_7D' else 0,
    'utilization_7d': float('$UTIL_7D') if '$UTIL_7D' else 0,
    'fetched_at': __import__('time').time()
}
print(json.dumps(data))
" | tee "$CACHE_FILE"
else
    # APIエラー時は古いキャッシュを維持
    [ -f "$CACHE_FILE" ] && cat "$CACHE_FILE" || echo "{}"
fi
