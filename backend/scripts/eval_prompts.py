#!/usr/bin/env python3
"""
Evaluate Bangla health-assistant prompts from scripts/bangla_prompts.txt
through the configured real LLMProvider and write results to scripts/eval_output.md.

This script never reads real user data or Firestore documents.
"""

import asyncio
from pathlib import Path
import sys

from dotenv import load_dotenv

BACKEND_DIR = Path(__file__).resolve().parent.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.agents.llm.factory import get_llm_provider  # noqa: E402
from app.agents.prompts.orchestrator_prompt import (  # noqa: E402
    delimit_user_message,
    get_system_prompt,
)
from app.core.config import get_settings  # noqa: E402
from app.core.datetime_utils import now_dhaka, to_iso_dhaka  # noqa: E402
from app.core.errors import LLMError, LLMNotConfiguredError  # noqa: E402

PROMPTS_FILE = Path(__file__).resolve().parent / "bangla_prompts.txt"
OUTPUT_FILE = Path(__file__).resolve().parent / "eval_output.md"


async def run_evaluation() -> int:
    env_path = BACKEND_DIR / ".env"
    if env_path.is_file():
        load_dotenv(dotenv_path=env_path)
    else:
        load_dotenv()
    get_settings.cache_clear()

    if not PROMPTS_FILE.is_file():
        print(f"Prompts file not found: {PROMPTS_FILE}", file=sys.stderr)
        return 1

    prompts = [
        line.strip()
        for line in PROMPTS_FILE.read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]
    if not prompts:
        print(f"No prompts found in {PROMPTS_FILE}", file=sys.stderr)
        return 1

    settings = get_settings()
    try:
        provider = get_llm_provider()
    except LLMNotConfiguredError:
        print(
            "LLM is not configured. Ensure LLM_PROVIDER, LLM_API_KEY, and LLM_MODEL "
            "are set in backend/.env.",
            file=sys.stderr,
        )
        return 1

    system_prompt = get_system_prompt("bn")
    sections: list[str] = [
        "# ShebaBondhu Bangla Prompt Evaluation",
        "",
        f"- **Provider:** `{settings.LLM_PROVIDER}`",
        f"- **Model:** `{settings.LLM_MODEL}`",
        f"- **Generated at:** `{to_iso_dhaka(now_dhaka())}`",
        f"- **Prompt count:** {len(prompts)}",
        "",
    ]

    for idx, prompt in enumerate(prompts, start=1):
        print(f"[{idx}/{len(prompts)}] Running prompt...", flush=True)
        try:
            res = await provider.generate(
                system_prompt=system_prompt,
                messages=[{"role": "user", "content": delimit_user_message(prompt)}],
                max_output_tokens=settings.LLM_MAX_TOKENS_PER_REQUEST,
            )
            answer_text = res.text
        except LLMError as exc:
            answer_text = f"[ERROR: {exc.error_code}] {exc.message}"

        sections.extend(
            [
                f"## Prompt {idx}",
                "",
                f"**Prompt:** {prompt}",
                "",
                "**Answer:**",
                "",
                answer_text,
                "",
            ]
        )

    OUTPUT_FILE.write_text("\n".join(sections), encoding="utf-8")
    print(f"Wrote {len(prompts)} prompt/answer pairs to {OUTPUT_FILE}")
    return 0


def main() -> None:
    raise SystemExit(asyncio.run(run_evaluation()))


if __name__ == "__main__":
    main()
