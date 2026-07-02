# claude-code-statusline

Claude Code のステータスラインに **コンテキスト使用率・コスト（円）・クォータ消費率・リセットまでの時間** をリアルタイム表示するスクリプトです。

![statusline demo](https://placehold.co/800x60/1a1b26/a9b1d6?text=%E2%96%88%E2%96%88%E2%96%88%E2%96%88%E2%96%88%E2%96%91%E2%96%91%E2%96%91%E2%96%91%E2%96%91+59%25+%7C+%C2%A518+%7C+%E2%8F%B1%EF%B8%8F+2m30s+%7C+%E2%96%88%E2%96%88%E2%96%88%E2%96%88%E2%96%88%E2%96%91%E2%96%91%E2%96%91%E2%96%91%E2%96%91+55%25+%7C+%E2%99%BB%EF%B8%8F+1h48m)

## 表示内容

```
[claude-sonnet-4-6] effort:medium think:off 🌿 main ~3
█████░░░░░ 59% | ¥18 | ⏱️ 2m30s | █████░░░░░ 55% | ♻️ 1h48m
```

| 項目 | 説明 |
|------|------|
| `[モデル名]` | 使用中のモデル |
| `effort:XX` / `think:on` | 推論設定 |
| `🌿 ブランチ ~3` | git ブランチ名・変更ファイル数 |
| `█████░░░░░ 59%` | **コンテキストウィンドウ使用率**（70%→黄、90%→赤） |
| `¥18` | このセッションのAPI換算コスト（円） |
| `⏱️ 2m30s` | セッション経過時間 |
| `█████░░░░░ 55%` | **プランのクォータ消費率**（5時間ウィンドウ、自動取得） |
| `♻️ 1h48m` | **リセットまでの時間**（Claude APIから自動取得） |

## 必要環境

- macOS（keychainからOAuthトークンを取得するため）
- Claude Code 2.x（claude.ai サブスクリプション認証）
- `jq`, `python3`, `curl` がインストール済み

## インストール

```bash
git clone https://github.com/nifoche/claude-code-statusline
cd claude-code-statusline
./install.sh
```

次回 `claude` を起動すると自動で表示されます。

## カスタマイズ

### 為替レートの変更

デフォルトは `1 USD = 150 JPY`。`~/.zshrc` に追加：

```bash
export USD_JPY_RATE=155
```

### クォータ取得の更新間隔

デフォルトは 5 分ごとに自動更新。キャッシュは `~/.claude/state/rate-limit-info.json` に保存。

### 手動でリセット時刻を設定（オフライン時など）

デスクトップアプリや claude.ai で確認した残り時間を入力：

```bash
~/.claude/scripts/set-reset.sh 2h5m   # 2時間5分後
~/.claude/scripts/set-reset.sh 30m    # 30分後
```

## 仕組み

### クォータ・リセット時刻の自動取得

Claude Code の keychain に保存されている OAuth トークンを使い、Anthropic API に最小リクエスト（Haiku、1トークン）を送信してレスポンスヘッダーを読み取ります。

```
anthropic-ratelimit-unified-5h-reset:        1782964200   ← リセット時刻（Unix秒）
anthropic-ratelimit-unified-5h-utilization:  0.55         ← クォータ消費率（55%）
```

結果は `~/.claude/state/rate-limit-info.json` に5分間キャッシュされます。statusline からの呼び出しはキャッシュを読むだけなのでブロックしません。

### ファイル構成

```
~/.claude/scripts/
├── statusline.sh        # メイン表示スクリプト（settings.json から呼ばれる）
├── fetch-rate-limit.sh  # Anthropic API からレート制限情報を取得
└── set-reset.sh         # 手動リセット時刻設定（fallback）
```

### settings.json への追加内容

```json
{
  "statusLine": {
    "type": "command",
    "command": "/Users/yourname/.claude/scripts/statusline.sh"
  }
}
```

## ライセンス

MIT
