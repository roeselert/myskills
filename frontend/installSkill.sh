#!/usr/bin/env bash
set -euo pipefail

# Installs real marketplace skills into .opencode/skills/
npx skills@latest add anthropics/skills --skill frontend-design -a opencode -y
npx skills@latest add currents-dev/playwright-best-practices-skill -a opencode -y
npx skills@latest add trailofbits/skills --skill static-analysis -a opencode -y
npx skills@latest add addyosmani/agent-skills --skill code-review-and-quality -a opencode -y

# Prevent OpenCode from running unnecessary `bun install` if skills CLI creates a stub package.json
rm -f .opencode/package.json

npx skills list
