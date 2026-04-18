#!/usr/bin/env bash
set -euo pipefail

# md-to-podcast: 複数 Markdown を 2 人対話のポッドキャスト mp3 に変換する
# バックエンド: Podcastfy (https://github.com/souzatharsis/podcastfy)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DEFAULT="${SCRIPT_DIR}/conversation_config.yaml"

usage() {
  cat <<'USAGE'
Usage: generate.sh --input <dir|file> [--input <path> ...] [options]

Options:
  --input PATH         入力 md のディレクトリまたはファイル (複数指定可, 必須)
  --output PATH        出力 mp3 パス (default: ./out/<入力名>_<timestamp>.mp3)
  --llm NAME           gemini | claude | openai | ollama (default: gemini)
  --model NAME         モデル名を明示指定 (default: LLM に応じて自動)
  --tts NAME           edge | openai | elevenlabs | gemini (default: edge)
  --lang CODE          出力言語 (default: ja)
  --config PATH        conversation_config.yaml パス (default: 同梱)
  --python PATH        Python 実行ファイル (default: $PYTHON_BIN または python3)
  --longform           長尺モード (30 分以上)
  --transcript-only    台本のみ生成し TTS をスキップ
  -h, --help           このヘルプを表示

環境変数:
  PYTHON_BIN           使用する Python 実行ファイル (例: .venv/bin/python)
                       --python フラグで上書き可能

uv でのセットアップ例:
  uv venv .venv --python 3.11
  source .venv/bin/activate
  uv pip install podcastfy playwright pyyaml
  ./scripts/generate.sh --input ./docs

または activate せずに:
  uv venv .venv --python 3.11
  uv pip install --python .venv/bin/python podcastfy playwright pyyaml
  PYTHON_BIN=.venv/bin/python ./scripts/generate.sh --input ./docs
USAGE
}

INPUTS=()
OUTPUT=""  # 空なら入力名+タイムスタンプで自動生成
LLM="gemini"
MODEL=""
TTS="edge"
LANG_CODE="ja"
CONFIG="${CONFIG_DEFAULT}"
PYTHON="${PYTHON_BIN:-python3}"
LONGFORM=0
TRANSCRIPT_ONLY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --input) INPUTS+=("$2"); shift 2 ;;
    --output) OUTPUT="$2"; shift 2 ;;
    --llm) LLM="$2"; shift 2 ;;
    --model) MODEL="$2"; shift 2 ;;
    --tts) TTS="$2"; shift 2 ;;
    --lang) LANG_CODE="$2"; shift 2 ;;
    --config) CONFIG="$2"; shift 2 ;;
    --python) PYTHON="$2"; shift 2 ;;
    --longform) LONGFORM=1; shift ;;
    --transcript-only) TRANSCRIPT_ONLY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

if [[ ${#INPUTS[@]} -eq 0 ]]; then
  echo "error: --input is required" >&2
  usage
  exit 1
fi

# --- 依存チェック ---
if ! command -v "${PYTHON}" >/dev/null 2>&1 && [[ ! -x "${PYTHON}" ]]; then
  echo "error: python not found at '${PYTHON}'" >&2
  echo "  --python <path> または PYTHON_BIN 環境変数で指定してください" >&2
  exit 1
fi

if ! "${PYTHON}" -c "import podcastfy" >/dev/null 2>&1; then
  echo "error: podcastfy が '${PYTHON}' に見つかりません。以下のいずれかでインストールしてください:" >&2
  echo "  pip install podcastfy playwright pyyaml" >&2
  echo "  uv pip install --python ${PYTHON} podcastfy playwright pyyaml" >&2
  exit 1
fi

# --- モデル自動選択 ---
if [[ -z "${MODEL}" ]]; then
  case "${LLM}" in
    gemini) MODEL="gemini-2.5-flash" ;;
    claude) MODEL="claude-sonnet-4-6" ;;
    openai) MODEL="gpt-5-mini" ;;
    ollama) MODEL="qwen2.5:14b" ;;
    *) echo "error: unknown --llm ${LLM}" >&2; exit 1 ;;
  esac
fi

# --- API キー確認 ---
case "${LLM}" in
  gemini)  : "${GEMINI_API_KEY:?GEMINI_API_KEY が未設定です}" ;;
  claude)  : "${ANTHROPIC_API_KEY:?ANTHROPIC_API_KEY が未設定です}" ;;
  openai)  : "${OPENAI_API_KEY:?OPENAI_API_KEY が未設定です}" ;;
  ollama)  : ;;  # OLLAMA_HOST はデフォルトで localhost:11434 を使う
esac

case "${TTS}" in
  edge)        ;;
  openai)      : "${OPENAI_API_KEY:?OPENAI_API_KEY が未設定です (TTS=openai)}" ;;
  elevenlabs)  : "${ELEVENLABS_API_KEY:?ELEVENLABS_API_KEY が未設定です}" ;;
  gemini)      : "${GEMINI_API_KEY:?GEMINI_API_KEY が未設定です (TTS=gemini)}" ;;
  *) echo "error: unknown --tts ${TTS}" >&2; exit 1 ;;
esac

# --- 入力 md を結合 ---
WORKDIR="$(mktemp -d)"
trap 'rm -rf "${WORKDIR}"' EXIT

COMBINED="${WORKDIR}/combined.md"
: > "${COMBINED}"

for path in "${INPUTS[@]}"; do
  if [[ -d "${path}" ]]; then
    # BSD/GNU 両対応のため、null 区切り (sort -z) を避けて LC_ALL=C sort で並べる。
    # md ファイル名に改行が含まれるケースは想定しない。
    while IFS= read -r f; do
      [[ -z "${f}" ]] && continue
      {
        printf '\n\n# --- source: %s ---\n\n' "${f}"
        cat "${f}"
      } >> "${COMBINED}"
    done < <(find "${path}" -type f -name '*.md' | LC_ALL=C sort)
  elif [[ -f "${path}" ]]; then
    {
      printf '\n\n# --- source: %s ---\n\n' "${path}"
      cat "${path}"
    } >> "${COMBINED}"
  else
    echo "warn: not found: ${path}" >&2
  fi
done

if [[ ! -s "${COMBINED}" ]]; then
  echo "error: no markdown content found in --input" >&2
  exit 1
fi

BYTES=$(wc -c < "${COMBINED}" | tr -d ' ')
echo "[md-to-podcast] combined input: ${BYTES} bytes, LLM=${LLM}/${MODEL}, TTS=${TTS}, lang=${LANG_CODE}, python=${PYTHON}"

# --- 出力ファイル名の自動生成 ---
# --output 未指定なら、最初の入力ベース名 (英数字と _ のみに sanitize) + タイムスタンプ
if [[ -z "${OUTPUT}" ]]; then
  FIRST="${INPUTS[0]}"
  # 末尾 / を除去してベース名を取得
  RAW_BASE="$(basename "${FIRST%/}")"
  # 拡張子 .md を落とす (ファイル直接指定時用)
  RAW_BASE="${RAW_BASE%.md}"
  # 英数字と _ 以外を _ に置換し、連続 _ を 1 つに、先頭/末尾の _ を除去
  SLUG="$(printf '%s' "${RAW_BASE}" | LC_ALL=C sed 's/[^A-Za-z0-9_]/_/g' | sed -E 's/_+/_/g; s/^_//; s/_$//')"
  [[ -z "${SLUG}" ]] && SLUG="podcast"
  TS="$(date +%Y%m%d_%H%M%S)"
  OUTPUT="./out/${SLUG}_${TS}.mp3"
  echo "[md-to-podcast] auto-named output: ${OUTPUT}"
fi

# --- 出力先準備 ---
OUT_DIR="$(dirname "${OUTPUT}")"
mkdir -p "${OUT_DIR}"
# mp3 ファイル名のステム (拡張子なし) を transcript に流用
OUT_STEM="$(basename "${OUTPUT}" .mp3)"

# --- 言語オーバライドのマージ設定を生成 ---
case "${LANG_CODE}" in
  ja) LANG_NAME="Japanese" ;;
  en) LANG_NAME="English" ;;
  zh) LANG_NAME="Chinese" ;;
  ko) LANG_NAME="Korean" ;;
  fr) LANG_NAME="French" ;;
  de) LANG_NAME="German" ;;
  es) LANG_NAME="Spanish" ;;
  *)  LANG_NAME="${LANG_CODE}" ;;  # 未知のコードはそのまま渡す
esac

MERGED_CONFIG="${WORKDIR}/conversation_config.yaml"
if grep -qE '^output_language:' "${CONFIG}"; then
  sed -E "s|^output_language:.*|output_language: \"${LANG_NAME}\"|" "${CONFIG}" > "${MERGED_CONFIG}"
else
  {
    cat "${CONFIG}"
    printf '\noutput_language: "%s"\n' "${LANG_NAME}"
  } > "${MERGED_CONFIG}"
fi

# --- Podcastfy 呼び出し (argv 制限回避のため Python API 直接) ---
RUNNER="${SCRIPT_DIR}/_podcastfy_runner.py"

PY_ARGS=(
  "--text-file" "${COMBINED}"
  "--llm-model-name" "${MODEL}"
  "--conversation-config" "${MERGED_CONFIG}"
)

if [[ "${LLM}" == "ollama" ]]; then
  PY_ARGS+=("--local")
fi

if [[ "${TRANSCRIPT_ONLY}" -eq 1 ]]; then
  PY_ARGS+=("--transcript-only")
else
  PY_ARGS+=("--tts-model" "${TTS}")
fi

if [[ "${LONGFORM}" -eq 1 ]]; then
  PY_ARGS+=("--longform")
fi

echo "[md-to-podcast] running podcastfy..."
"${PYTHON}" "${RUNNER}" "${PY_ARGS[@]}" | tee "${OUT_DIR}/${OUT_STEM}.log"

# --- 生成物の回収 ---
LATEST_MP3=$(ls -t ./data/audio/*.mp3 2>/dev/null | head -n 1 || true)
LATEST_TXT=$(ls -t ./data/transcripts/*.txt 2>/dev/null | head -n 1 || true)

if [[ -n "${LATEST_MP3}" && "${TRANSCRIPT_ONLY}" -eq 0 ]]; then
  mv "${LATEST_MP3}" "${OUTPUT}"
  echo "[md-to-podcast] audio: ${OUTPUT}"
fi

if [[ -n "${LATEST_TXT}" ]]; then
  TRANSCRIPT_OUT="${OUT_DIR}/${OUT_STEM}.transcript.txt"
  cp "${LATEST_TXT}" "${TRANSCRIPT_OUT}"
  echo "[md-to-podcast] transcript: ${TRANSCRIPT_OUT}"
fi

echo "[md-to-podcast] done."
