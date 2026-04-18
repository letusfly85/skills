---
name: md-to-podcast
description: 複数のmarkdownファイルを2人ホスト対話形式のポッドキャスト音声(mp3)に変換する。Podcastfy をバックエンドに利用し、LLM は Gemini / Claude / OpenAI / Ollama から選択可能。「mdをポッドキャスト化」「音声化」「podcast 生成」「AudioOverview 的な」等のトリガで発動。
license: MIT
---

# md-to-podcast

複数の Markdown ファイルから、2人ホスト (聞き手 A / 解説役 B) の対話形式ポッドキャスト mp3 を生成する。

バックエンドは [Podcastfy](https://github.com/souzatharsis/podcastfy) を使用する。LLM は Gemini / Claude / OpenAI / Ollama、TTS は Edge-TTS (無料) / OpenAI / ElevenLabs / Gemini から選択できる。

## 前提

- Python 3.10+
- Podcastfy とその未宣言依存 (playwright, pyyaml)
- いずれかの LLM API キー (環境変数)
  - `GEMINI_API_KEY` — Gemini (推奨: 2M context, Flash は激安)
  - `ANTHROPIC_API_KEY` — Claude (日本語対話の自然さ)
  - `OPENAI_API_KEY` — OpenAI
  - `OLLAMA_HOST` + ローカル Ollama — 完全オフライン用途
- TTS は既定で `edgetts` (無料/鍵不要) を使う。品質を上げたい場合は `OPENAI_API_KEY` か `ELEVENLABS_API_KEY`

### セットアップ (uv 推奨)

```bash
# プロジェクト直下に venv 作成
uv venv .venv-podcast --python 3.11
source .venv-podcast/bin/activate
uv pip install podcastfy playwright pyyaml

# 以降 activate したシェルでそのまま動く
./scripts/generate.sh --input ./docs
```

activate したくない場合は `PYTHON_BIN` 環境変数か `--python` フラグで venv の python を明示:

```bash
uv pip install --python .venv-podcast/bin/python podcastfy playwright pyyaml
PYTHON_BIN=.venv-podcast/bin/python ./scripts/generate.sh --input ./docs
```

なお素の `pip install podcastfy playwright pyyaml` でも動くが、uv の方が解決/インストールが速い。

> **守秘義務が厳しい場合**: `--llm ollama --tts edge` を指定する。ただし edge-tts は Microsoft のサーバを経由するため、厳密な「社外送信ゼロ」にしたい場合は別途ローカル TTS (Kokoro / Piper 等) に差し替える。

## 使い方

### 入力

- ディレクトリ (例: `./isms/`) を渡すと配下の `*.md` を再帰的に結合
- ファイルを直接複数渡すことも可能
- URL 入力は Podcastfy 側で対応しているが、本スキルは md 専用

### 実行

```bash
./scripts/generate.sh --input <dir_or_files...> [options]
```

主要オプション:

| オプション | 既定 | 説明 |
|---|---|---|
| `--input` | 必須 | 対象 md ディレクトリまたはファイル群 |
| `--output` | `./out/<slug>_<timestamp>.mp3` | 出力 mp3 パス (未指定なら入力名+日時で自動命名) |
| `--llm` | `gemini` | `gemini` / `claude` / `openai` / `ollama` |
| `--model` | モデル自動選択 | 明示指定 (例: `gemini-2.5-flash`, `claude-sonnet-4-6`) |
| `--tts` | `edge` | `edge` / `openai` / `elevenlabs` / `gemini` |
| `--lang` | `ja` | 出力言語 (ja/en/zh/ko/fr/de/es) |
| `--python` | `$PYTHON_BIN` または `python3` | 使用する Python 実行ファイル |
| `--longform` | オフ | 長尺 (30分+) モード |
| `--transcript-only` | オフ | 台本のみ生成 (mp3 なし) |

### 例

```bash
# 社内文書を Gemini Flash で手軽に
./scripts/generate.sh --input ./docs --llm gemini --model gemini-2.5-flash

# 品質重視: Claude Sonnet で台本 → ElevenLabs で音声
./scripts/generate.sh --input ./docs --llm claude --tts elevenlabs

# 完全ローカル (Ollama + edge-tts は外部 TTS なので厳密には半オフライン)
./scripts/generate.sh --input ./docs --llm ollama --model qwen2.5:32b
```

## 手順 (エージェント向け)

1. **入力の確認**
   - ユーザーの発話から対象ディレクトリ/ファイルを特定する
   - 出力先、言語、LLM の希望を尋ねる。既定は `日本語 / Gemini Flash / edge-tts`
2. **環境チェック**
   - `"${PYTHON_BIN:-python3}" -c "import podcastfy"` で未導入なら `uv pip install podcastfy playwright pyyaml` (または `pip install ...`) をユーザーに促す
   - 選択された LLM に応じた環境変数が設定されているか確認
   - venv 運用なら `PYTHON_BIN` を明示するよう促す
3. **実行**
   - `scripts/generate.sh` を上記オプションで呼び出す
   - 実行中は Podcastfy のログを転送し、進捗をユーザーに見せる
4. **結果の報告**
   - 出力 mp3 のパスを提示
   - 同時に生成される `out/transcript.txt` の冒頭 20 行程度を貼って品質確認を促す
   - 気に入らない場合のパラメータ調整提案 (モデル差し替え / ペルソナ変更 / longform 切替)

## 出力ファイル名

既定では **入力パスのベース名 (英数字と `_` のみに sanitize) + タイムスタンプ** で自動命名される。毎回ユニークになるので上書きを気にせず走らせられる。

例:
```
./scripts/generate.sh --input ./x
# → ./out/x_20260418_162822.mp3
# → ./out/x_20260418_162822.transcript.txt
# → ./out/x_20260418_162822.log
```

明示指定したい場合は `--output ./path/to/name.mp3`。そのときは transcript/log も同じステム (拡張子前の部分) で出力される。

非 ASCII 文字 (日本語フォルダ名など) は `_` に潰され、結果が空なら `podcast` にフォールバック。

## カスタマイズ

`scripts/conversation_config.yaml` を編集して、ホスト2人のペルソナ・話題展開・文体を調整できる。日本語向けのデフォルトを同梱済み。

## 注意

- `--transcript-only` でまず台本を確認し、気に入ったら TTS に回すとコスト効率が良い
- 長大な md 群を一発で投げるとトークン上限に当たる可能性がある。Gemini (2M) なら概ね問題ないが、Claude (200K) や OpenAI (400K) の場合は事前に要約ステップを挟むか分割を検討する
- Edge-TTS は Microsoft サーバ経由の無料 TTS。商用利用規約・プライバシーは各自で確認すること
