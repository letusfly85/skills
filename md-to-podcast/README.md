# md-to-podcast

複数の Markdown ファイルを、2 人ホスト対話形式のポッドキャスト mp3 に変換する [Claude Code / gh skill](https://agentskills.io/specification) 形式のスキル。

バックエンドは [Podcastfy](https://github.com/souzatharsis/podcastfy) を利用し、LLM は **Gemini / Claude / OpenAI / Ollama**、TTS は **Edge-TTS / OpenAI / ElevenLabs / Gemini** から選択できる。NotebookLM の Audio Overview 的なものを、CLI で・自前の API キーで・用途に応じて守秘義務にも配慮して回せる構成を目指す。

## インストール

```bash
# gh CLI (v2.90.0+) 経由
gh skill install letusfly85/skills md-to-podcast --agent claude-code

# または手動で配置
cp -r md-to-podcast ~/.claude/skills/
```

依存 (uv を推奨):

```bash
uv venv .venv --python 3.11
source .venv/bin/activate
uv pip install podcastfy playwright pyyaml
```

activate せずに使う場合は `PYTHON_BIN` を指定:

```bash
PYTHON_BIN=.venv/bin/python ./scripts/generate.sh --input ./docs
```

使う LLM / TTS に応じて以下のいずれかを設定:

- `GEMINI_API_KEY` (推奨: Flash は激安・2M context)
- `ANTHROPIC_API_KEY`
- `OPENAI_API_KEY`
- `ELEVENLABS_API_KEY` (TTS 用)
- Ollama (ローカル) の場合は不要

## 使い方

Claude Code / Codex / Gemini CLI 上で:

> `./docs` 配下の md を podcast にして

と発話するとスキルが起動する。または直接スクリプトを叩くこともできる:

```bash
./scripts/generate.sh --input ./docs --llm gemini --model gemini-2.5-flash
```

詳細は [SKILL.md](./SKILL.md) を参照。

## 守秘義務について

完全オフラインで回したい場合は `--llm ollama` + ローカル TTS を検討すること。Edge-TTS は Microsoft サーバを経由する点に注意。詳細は SKILL.md の「注意」節参照。

## ライセンス

MIT
