#!/usr/bin/env bash
set -euo pipefail

npx skills@latest add motherduckdb/agent-skills --skill '*' -a opencode -y
npx skills@latest add dbt-labs/dbt-agent-skills --skill using-dbt-for-analytics-engineering -a opencode -y
npx skills@latest add dbt-labs/dbt-agent-skills --skill adding-dbt-unit-test -a opencode -y
npx skills@latest add trailofbits/skills --skill static-analysis -a opencode -y

rm -f .opencode/package.json

npx skills list
