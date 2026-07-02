#!/bin/bash
# claude-code-statusline — Claude Code /statusline スクリプト
# https://github.com/nifoche/claude-code-statusline
#
# 表示内容:
#   Line 1: モデル名 / effort / thinking / git ブランチ / エージェント
#   Line 2: コンテキストバー % | コスト(円) | 経過時間 | クォータバー % | リセットまで
#
# インストール: ./install.sh
# 設定方法 (手動):
#   ~/.claude/settings.json に追加:
#   { "statusLine": { "type": "command", "command": "$HOME/.claude/scripts/statusline.sh" } }

set -euo pipefail

input=$(cat)

# Extract fields with jq (// 0 for null safety)
MODEL=$(echo "$input" | jq -r '.model.display_name // "?"')
PCT=$(echo "$input" | jq -r '.context_window.used_percentage // 0' | cut -d. -f1)
COST=$(echo "$input" | jq -r '.cost.total_cost_usd // 0')
DURATION_MS=$(echo "$input" | jq -r '.cost.total_duration_ms // 0')
STYLE=$(echo "$input" | jq -r '.output_style.name // ""')
AGENT_NAME=$(echo "$input" | jq -r '.agent.name // ""')
WT_NAME=$(echo "$input" | jq -r '.worktree.name // ""')
EFFORT_LEVEL=$(echo "$input" | jq -r '.effort.level // ""')
THINKING_ENABLED_JSON=$(echo "$input" | jq -c '.thinking.enabled // null')
THINKING_ENABLED_LABEL=$(echo "$input" | jq -r 'if .thinking.enabled == true then "on" elif .thinking.enabled == false then "off" else "" end')
REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
STATE_DIR="${REPO_ROOT}/.claude/state"

mkdir -p "$STATE_DIR" 2>/dev/null || true

if command -v jq >/dev/null 2>&1; then
    STATUS_TS=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    STATUSLINE_TELEMETRY="$(jq -nc \
      --arg ts "$STATUS_TS" \
      --arg model "$MODEL" \
      --arg agent_name "$AGENT_NAME" \
      --arg worktree "$WT_NAME" \
      --arg style "$STYLE" \
      --arg cost "$COST" \
      --arg duration "$DURATION_MS" \
      --arg pct "$PCT" \
      --arg effort_level "$EFFORT_LEVEL" \
      --argjson thinking_enabled "$THINKING_ENABLED_JSON" \
      '{
        version: 1,
        timestamp: $ts,
        model: $model,
        agent_name: $agent_name,
        worktree: $worktree,
        output_style: $style,
        context_used_percentage: ($pct | tonumber),
        cost_usd: ($cost | tonumber),
        duration_ms: ($duration | tonumber),
        effort_level: $effort_level,
        thinking_enabled: $thinking_enabled
      }')"
    printf '%s\n' "$STATUSLINE_TELEMETRY" >> "${STATE_DIR}/statusline-telemetry.jsonl"
fi

# Colors
CYAN='\033[36m'
GREEN='\033[32m'
YELLOW='\033[33m'
RED='\033[31m'
DIM='\033[2m'
RESET='\033[0m'

# Context bar with threshold colors
if [ "$PCT" -ge 90 ]; then BAR_COLOR="$RED"
elif [ "$PCT" -ge 70 ]; then BAR_COLOR="$YELLOW"
else BAR_COLOR="$GREEN"; fi

BAR_WIDTH=10
FILLED=$((PCT * BAR_WIDTH / 100))
EMPTY=$((BAR_WIDTH - FILLED))
BAR=""
[ "$FILLED" -gt 0 ] && BAR=$(printf "%${FILLED}s" | tr ' ' '█')
[ "$EMPTY" -gt 0 ] && BAR="${BAR}$(printf "%${EMPTY}s" | tr ' ' '░')"

# Duration formatting
MINS=$((DURATION_MS / 60000))
SECS=$(((DURATION_MS % 60000) / 1000))

# Git info (cached for 5 seconds)
CACHE_FILE="${HARNESS_STATUSLINE_GIT_CACHE:-/tmp/harness-statusline-git-cache}"
CACHE_MAX_AGE=5
cache_mtime() {
    local ts=""
    ts="$(stat -c %Y "$CACHE_FILE" 2>/dev/null || true)"
    if [ -n "$ts" ] && printf '%s' "$ts" | grep -Eq '^[0-9]+$'; then
        printf '%s\n' "$ts"
        return 0
    fi

    ts="$(stat -f %m "$CACHE_FILE" 2>/dev/null || true)"
    if [ -n "$ts" ] && printf '%s' "$ts" | grep -Eq '^[0-9]+$'; then
        printf '%s\n' "$ts"
        return 0
    fi

    printf '0\n'
}

cache_is_stale() {
    [ ! -f "$CACHE_FILE" ] || \
    [ $(( $(date +%s) - $(cache_mtime) )) -gt $CACHE_MAX_AGE ]
}
if cache_is_stale; then
    if git rev-parse --git-dir > /dev/null 2>&1; then
        BRANCH=$(git branch --show-current 2>/dev/null || echo "")
        STAGED=$(git diff --cached --numstat 2>/dev/null | wc -l | tr -d ' ')
        MODIFIED=$(git diff --numstat 2>/dev/null | wc -l | tr -d ' ')
        echo "$BRANCH|$STAGED|$MODIFIED" > "$CACHE_FILE"
    else
        echo "||" > "$CACHE_FILE"
    fi
fi
IFS='|' read -r BRANCH STAGED MODIFIED < "$CACHE_FILE"

# Line 1: Model + Git + Agent/Worktree context
LINE1="${CYAN}[$MODEL]${RESET}"
MODE_FLAGS=""
[ -n "$EFFORT_LEVEL" ] && MODE_FLAGS="${MODE_FLAGS} effort:${EFFORT_LEVEL}"
[ -n "$THINKING_ENABLED_LABEL" ] && MODE_FLAGS="${MODE_FLAGS} think:${THINKING_ENABLED_LABEL}"
if [ -n "$MODE_FLAGS" ]; then
    LINE1="${LINE1} ${DIM}${MODE_FLAGS# }${RESET}"
fi
if [ -n "$BRANCH" ]; then
    GIT_STATUS=""
    [ "$STAGED" -gt 0 ] && GIT_STATUS="${GREEN}+${STAGED}${RESET}"
    [ "$MODIFIED" -gt 0 ] && GIT_STATUS="${GIT_STATUS}${YELLOW}~${MODIFIED}${RESET}"
    LINE1="${LINE1} 🌿 ${BRANCH} ${GIT_STATUS}"
fi
if [ -n "$AGENT_NAME" ]; then
    LINE1="${LINE1} ${DIM}agent:${AGENT_NAME}${RESET}"
fi
if [ -n "$WT_NAME" ]; then
    LINE1="${LINE1} ${DIM}wt:${WT_NAME}${RESET}"
fi

# Line 2: Context bar + Cost + Duration + Style
# USD → JPY 換算（環境変数 USD_JPY_RATE で上書き可能、デフォルト 150）
_RATE="${USD_JPY_RATE:-150}"
_COST_JPY=$(echo "$COST $_RATE" | awk '{printf "%d", $1 * $2}')
COST_FMT="¥${_COST_JPY}"

# レート制限情報（APIから自動取得・5分キャッシュ）
_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_RL_CACHE="${HOME}/.claude/state/rate-limit-info.json"
_RESET_FMT=""
_QUOTA_FMT=""
_NOW=$(date +%s)

# キャッシュが5分以上古ければバックグラウンドで更新
if [ -f "$_RL_CACHE" ]; then
    _CACHE_AGE=$(( _NOW - $(stat -f %m "$_RL_CACHE" 2>/dev/null || stat -c %Y "$_RL_CACHE" 2>/dev/null || echo 0) ))
    [ "$_CACHE_AGE" -gt 300 ] && bash "${_SCRIPT_DIR}/fetch-rate-limit.sh" > /dev/null 2>&1 &
else
    bash "${_SCRIPT_DIR}/fetch-rate-limit.sh" > /dev/null 2>&1 &
fi

# キャッシュから読む
if [ -f "$_RL_CACHE" ]; then
    _RL_DATA=$(cat "$_RL_CACHE" 2>/dev/null)
    _RESET_EPOCH=$(echo "$_RL_DATA" | python3 -c "import sys,json; d=json.load(sys.stdin); print(int(d.get('reset_5h',0)))" 2>/dev/null)
    _UTIL=$(echo "$_RL_DATA" | python3 -c "import sys,json; d=json.load(sys.stdin); print(int(d.get('utilization_5h',0)*100))" 2>/dev/null)

    if [ -n "$_RESET_EPOCH" ] && [ "$_RESET_EPOCH" -gt 0 ]; then
        _DIFF=$(( _RESET_EPOCH - _NOW ))
        if [ "$_DIFF" -le 0 ]; then
            _RESET_FMT="♻️ now"
        else
            _RH=$(( _DIFF / 3600 ))
            _RM=$(( (_DIFF % 3600) / 60 ))
            _RESET_FMT=$(printf "♻️ %dh%02dm" "$_RH" "$_RM")
        fi
    fi

    if [ -n "$_UTIL" ] && [ "$_UTIL" -ge 0 ]; then
        if [ "$_UTIL" -ge 90 ]; then _UTIL_COLOR="$RED"
        elif [ "$_UTIL" -ge 70 ]; then _UTIL_COLOR="$YELLOW"
        else _UTIL_COLOR="$GREEN"; fi
        _QB_FILLED=$(( _UTIL * 10 / 100 ))
        _QB_EMPTY=$(( 10 - _QB_FILLED ))
        _QBAR=""
        [ "$_QB_FILLED" -gt 0 ] && _QBAR=$(printf "%${_QB_FILLED}s" | tr ' ' '█')
        [ "$_QB_EMPTY"  -gt 0 ] && _QBAR="${_QBAR}$(printf "%${_QB_EMPTY}s" | tr ' ' '░')"
        _QUOTA_FMT="${_UTIL_COLOR}${_QBAR}${RESET} ${_UTIL}%"
    fi
fi

LINE2="${BAR_COLOR}${BAR}${RESET} ${PCT}%"
LINE2="${LINE2} | ${YELLOW}${COST_FMT}${RESET}"
LINE2="${LINE2} | ⏱️ ${MINS}m${SECS}s"
[ -n "$_QUOTA_FMT" ] && LINE2="${LINE2} | ${_QUOTA_FMT}"
[ -n "$_RESET_FMT" ] && LINE2="${LINE2} | ${DIM}${_RESET_FMT}${RESET}"
if [ -n "$STYLE" ] && [ "$STYLE" != "default" ]; then
    LINE2="${LINE2} ${DIM}[${STYLE}]${RESET}"
fi

echo -e "$LINE1"
echo -e "$LINE2"
