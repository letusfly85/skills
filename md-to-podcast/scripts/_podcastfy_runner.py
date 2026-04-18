#!/usr/bin/env python3
"""Podcastfy 呼び出しヘルパ。

`python -m podcastfy.client --text "$(cat big.md)"` 相当を argv に依存せず
行うためのラッパ。大量の markdown を結合したテキストをファイル経由で
受け取り、Podcastfy の Python API を直接叩く。
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--text-file", required=True, help="結合済み md のパス")
    parser.add_argument("--llm-model-name")
    parser.add_argument("--tts-model")
    parser.add_argument("--conversation-config")
    parser.add_argument("--transcript-only", action="store_true")
    parser.add_argument("--longform", action="store_true")
    parser.add_argument("--local", action="store_true", help="Ollama 等のローカル LLM を使う")
    args = parser.parse_args()

    try:
        from podcastfy.client import generate_podcast
    except ImportError as exc:
        print(f"error: podcastfy のインポートに失敗しました: {exc}", file=sys.stderr)
        print("  pip install podcastfy を実行してください", file=sys.stderr)
        return 2

    text = Path(args.text_file).read_text(encoding="utf-8")

    kwargs: dict = {"text": text}
    if args.llm_model_name:
        kwargs["llm_model_name"] = args.llm_model_name
    if args.tts_model:
        kwargs["tts_model"] = args.tts_model
    if args.conversation_config:
        # Python API は dict を期待する (CLI モジュールがパス→dict 変換を担っている)
        try:
            import yaml  # type: ignore
        except ImportError:
            print("error: PyYAML が必要です: pip install pyyaml", file=sys.stderr)
            return 2
        with open(args.conversation_config, "r", encoding="utf-8") as fh:
            kwargs["conversation_config"] = yaml.safe_load(fh) or {}
    if args.transcript_only:
        kwargs["transcript_only"] = True
    if args.longform:
        kwargs["longform"] = True
    if args.local:
        kwargs["is_local"] = True

    result = generate_podcast(**kwargs)
    if result:
        print(result)
    return 0


if __name__ == "__main__":
    sys.exit(main())
