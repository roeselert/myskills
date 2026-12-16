#!/usr/bin/env bash
set -euo pipefail

npx skills@latest add Mindrally/skills --skill fastapi-python -a opencode -y
npx skills@latest add microsoft/postgres-skills --skill postgresql-best-practices --full-depth -a opencode -y
npx skills@latest add trailofbits/skills --skill static-analysis -a opencode -y
npx skills@latest add mamamou/ai-coding-skills --skill code-reviewer -a opencode -y

rm -f .opencode/package.json

npx skills list
