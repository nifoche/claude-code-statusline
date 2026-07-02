#!/bin/bash
# Claude Code リセット時刻を手動設定するスクリプト
# 使い方:
#   ~/.claude/scripts/set-reset.sh 2h5m   # 2時間5分後にリセット
#   ~/.claude/scripts/set-reset.sh 30m    # 30分後
#   ~/.claude/scripts/set-reset.sh 1h     # 1時間後

RESET_FILE="${HOME}/.claude/state/rate-limit-reset.txt"
mkdir -p "$(dirname "$RESET_FILE")"

INPUT="${1:-}"
if [ -z "$INPUT" ]; then
    echo "使い方: $(basename "$0") <時間>  例: 2h5m / 1h / 30m"
    if [ -f "$RESET_FILE" ]; then
        EPOCH=$(cat "$RESET_FILE")
        NOW=$(date +%s)
        DIFF=$(( EPOCH - NOW ))
        if [ "$DIFF" -gt 0 ]; then
            H=$(( DIFF / 3600 ))
            M=$(( (DIFF % 3600) / 60 ))
            echo "現在の設定: あと ${H}h${M}m"
        else
            echo "現在の設定: リセット済み"
        fi
    fi
    exit 0
fi

# パース: 2h5m / 2h / 5m 形式
TOTAL_SECS=0
if echo "$INPUT" | grep -qE '^[0-9]+h[0-9]+m$'; then
    H=$(echo "$INPUT" | grep -oE '^[0-9]+')
    M=$(echo "$INPUT" | grep -oE '[0-9]+m$' | tr -d 'm')
    TOTAL_SECS=$(( H * 3600 + M * 60 ))
elif echo "$INPUT" | grep -qE '^[0-9]+h$'; then
    H=$(echo "$INPUT" | tr -d 'h')
    TOTAL_SECS=$(( H * 3600 ))
elif echo "$INPUT" | grep -qE '^[0-9]+m$'; then
    M=$(echo "$INPUT" | tr -d 'm')
    TOTAL_SECS=$(( M * 60 ))
else
    echo "エラー: 形式が不正です。例: 2h5m / 1h / 30m"
    exit 1
fi

RESET_EPOCH=$(( $(date +%s) + TOTAL_SECS ))
echo "$RESET_EPOCH" > "$RESET_FILE"

H=$(( TOTAL_SECS / 3600 ))
M=$(( (TOTAL_SECS % 3600) / 60 ))
echo "リセット時刻を設定しました: あと ${H}h${M}m ($(date -r "$RESET_EPOCH" '+%H:%M'))"
