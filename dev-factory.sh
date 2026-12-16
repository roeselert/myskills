#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Dev Factory: Stateful, Restartable Spec-Kit + OpenCode Orchestrator
# Runs inside tmux. Enforces feature-branch workflow and human review gates.
# ==============================================================================

INTENT_FILE="intent.md"
TECH_FILE="tech.md"
MODEL=""
MAX_ROUNDS=10
RESET_MODE="none" # none | next | full
ORIG_ARGS=("$@")

usage() {
  cat <<USAGE_EOF
Usage: $0 [options]
  --intent <path>   Path to intent markdown file (default: intent.md)
  --tech <path>     Path to tech stack markdown file (default: tech.md)
  --model <id>      OpenCode model override (e.g., deepseek/deepseek-chat)
  --next            Start a new feature cycle (keeps constitution.md)
  --reset           Reset all factory state from scratch
  -h, --help        Show this help message
USAGE_EOF
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --intent) INTENT_FILE="$2"; shift 2 ;;
    --tech)   TECH_FILE="$2"; shift 2 ;;
    --model)  MODEL="$2"; shift 2 ;;
    --next)   RESET_MODE="next"; shift ;;
    --reset)  RESET_MODE="full"; shift ;;
    -h|--help) usage ;;
    *) echo "Unknown argument: $1"; usage ;;
  esac
done

# --- Ensure execution inside tmux ---
if [[ -z "${TMUX:-}" ]]; then
  echo "⚠️  Not inside tmux. Launching tmux session 'dev-factory'..."
  exec tmux new-session -s "dev-factory" "$0" "${ORIG_ARGS[@]}"
fi

# --- State & Logging Setup ---
FACTORY_DIR=".factory"
STATE_FILE="$FACTORY_DIR/state"
LOG_DIR="$FACTORY_DIR/logs"
mkdir -p "$LOG_DIR"

# Keep .factory/ out of git commits
if [[ -f ".gitignore" ]]; then
  grep -qxF ".factory/" .gitignore || echo ".factory/" >> .gitignore
else
  echo ".factory/" > .gitignore
fi

if [[ "$RESET_MODE" == "full" ]]; then
  rm -f "$STATE_FILE"
elif [[ "$RESET_MODE" == "next" ]]; then
  echo "CONSTITUTION_DONE" > "$STATE_FILE"
fi

get_state() {
  if [[ -f "$STATE_FILE" ]]; then
    cat "$STATE_FILE"
  else
    echo "INIT"
  fi
}

set_state() {
  echo "$1" > "$STATE_FILE"
  echo ""
  echo "=================================================================="
  echo "📍 [STATE -> $1] $(date '+%Y-%m-%d %H:%M:%S')"
  echo "=================================================================="
}

# --- Git Branch Protection Guard (Never commit to main) ---
ensure_feature_branch() {
  local current_branch
  current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")
  if [[ -z "$current_branch" ]]; then
    git init -b main
    current_branch="main"
  fi
  if [[ "$current_branch" == "main" || "$current_branch" == "master" ]]; then
    local branch_name="feat/factory-$(date +%Y%m%d-%H%M%S)"
    echo "🌿 On '$current_branch'. Creating feature branch '$branch_name'..."
    git checkout -b "$branch_name"
  fi
}

commit_push_and_wait() {
  local message="$1"
  local next_state="$2"
  ensure_feature_branch

  git add -A
  if ! git diff --cached --quiet; then
    git commit -m "$message"
    local branch
    branch=$(git rev-parse --abbrev-ref HEAD)
    echo "🚀 Pushing branch '$branch' to origin..."
    git push -u origin "$branch" || echo "⚠️  Git push failed (check remote), continuing locally."
  else
    echo "ℹ️  No new changes to commit."
  fi

  set_state "$next_state"
  echo ""
  echo "🛑 HUMAN GATE ($next_state)"
  echo "   Inspect diff / PR on branch '$(git rev-parse --abbrev-ref HEAD)'."
  read -r -p "   Press [ENTER] to continue (or Ctrl+C to pause and resume later)... "
}

# --- OpenCode Execution Helpers ---
MODEL_FLAG=()
if [[ -n "$MODEL" ]]; then
  MODEL_FLAG=(--model "$MODEL")
fi

run_headless_cmd() {
  local cmd_name="$1"
  local msg="${2:-}"
  local log_file="$LOG_DIR/${cmd_name//./_}_$(date +%s).log"

  echo "🤖 Running headless: /$cmd_name" >&2
  opencode run --auto --standalone "${MODEL_FLAG[@]}" --command "$cmd_name" "$msg" | tee "$log_file"
}

run_headless_prompt() {
  local prompt="$1"
  local tag="$2"
  local log_file="$LOG_DIR/${tag}_$(date +%s).log"

  echo "🤖 Running headless prompt [$tag]..." >&2
  opencode run --auto --standalone "${MODEL_FLAG[@]}" "$prompt" | tee "$log_file"
}

# --- Pre-flight Checks ---
[[ -f "$INTENT_FILE" ]] || { echo "❌ Missing intent file: $INTENT_FILE"; exit 1; }
[[ -f "$TECH_FILE" ]]   || { echo "❌ Missing tech file: $TECH_FILE"; exit 1; }

if [[ ! -d ".specify" ]]; then
  echo "📦 Initializing Spec-Kit for OpenCode..."
  specify init . --integration opencode --non-interactive
fi

# Ensure /speckit.converge exists as an OpenCode slash command
mkdir -p ".opencode/commands"
if [[ ! -f ".opencode/commands/speckit.converge.md" ]]; then
  cat << 'CONVERGE_EOF' > ".opencode/commands/speckit.converge.md"
---
description: Verify implementation completeness against spec, plan, tasks, and AGENT.md quality sensors.
---
Audit the current codebase against `.specify/` artifacts (`spec.md`, `plan.md`, `tasks.md`) and all quality sensors defined in `AGENT.md`.
1. Run all linters, type checks, security scanners, and test suites defined in `AGENT.md`.
2. Check if any task in `tasks.md` is incomplete or failing.
3. If any gap or failing check exists, append clear remediation tasks to `tasks.md` and end your response with `CONVERGED: NO`.
4. If all tasks are complete and every quality sensor passes with zero errors, end your response with `CONVERGED: YES`.
CONVERGE_EOF
fi

ensure_feature_branch
CURRENT_STATE=$(get_state)
echo "🔄 Starting Dev Factory from state: $CURRENT_STATE"

# ==============================================================================
# STAGE 1: CONSTITUTION (Once per project)
# ==============================================================================
if [[ "$CURRENT_STATE" == "INIT" ]]; then
  if [[ ! -f ".specify/memory/constitution.md" ]]; then
    run_headless_cmd "speckit.constitution" "Establish project principles, strict quality gates, and governance rules from AGENT.md."
  else
    echo "✅ constitution.md already exists — skipping."
  fi
  set_state "CONSTITUTION_DONE"
  CURRENT_STATE="CONSTITUTION_DONE"
fi

# ==============================================================================
# STAGE 2: SPECIFY (Based on intent.md parameter)
# ==============================================================================
if [[ "$CURRENT_STATE" == "CONSTITUTION_DONE" ]]; then
  INTENT_CONTENT=$(cat "$INTENT_FILE")
  run_headless_cmd "speckit.specify" "$INTENT_CONTENT"
  set_state "SPECIFY_DONE"
  CURRENT_STATE="SPECIFY_DONE"
fi

# ==============================================================================
# STAGE 3: CLARIFY (Interactive TUI — NOT headless)
# ==============================================================================
if [[ "$CURRENT_STATE" == "SPECIFY_DONE" ]]; then
  echo ""
  echo "💬 Launching interactive OpenCode TUI for /speckit.clarify..."
  echo "   Answer the clarifying questions, then type /exit to return to the factory."
  sleep 2
  opencode "${MODEL_FLAG[@]}" --prompt "/speckit.clarify"
  set_state "CLARIFY_DONE"
  CURRENT_STATE="CLARIFY_DONE"
fi

# ==============================================================================
# GATE 1: Commit + Push + Wait
# ==============================================================================
if [[ "$CURRENT_STATE" == "CLARIFY_DONE" ]]; then
  commit_push_and_wait "chore(spec): finalize specification and clarifications" "GATE_1_PASSED"
  CURRENT_STATE="GATE_1_PASSED"
fi

# ==============================================================================
# STAGE 4: PLAN (Based on tech.md parameter)
# ==============================================================================
if [[ "$CURRENT_STATE" == "GATE_1_PASSED" ]]; then
  TECH_CONTENT=$(cat "$TECH_FILE")
  run_headless_cmd "speckit.plan" "$TECH_CONTENT"
  set_state "PLAN_DONE"
  CURRENT_STATE="PLAN_DONE"
fi

# ==============================================================================
# STAGE 5: TASKS
# ==============================================================================
if [[ "$CURRENT_STATE" == "PLAN_DONE" ]]; then
  run_headless_cmd "speckit.tasks" "Generate dependency-ordered tasks including automated tests and CI/CD checks from AGENT.md."
  set_state "TASKS_DONE"
  CURRENT_STATE="TASKS_DONE"
fi

# ==============================================================================
# STAGE 6: ANALYZE + AUTO-CORRECT LOOP (Max 10 Rounds)
# ==============================================================================
if [[ "$CURRENT_STATE" == "TASKS_DONE" ]]; then
  for ((round=1; round<=MAX_ROUNDS; round++)); do
    echo ""
    echo "🔍 [Analyze & Auto-Correct] Round $round / $MAX_ROUNDS"
    ANALYZE_OUT=$(run_headless_cmd "speckit.analyze" "Check cross-artifact consistency across constitution, spec, plan, and tasks. End your response with exact token: STATUS: CLEAN if zero discrepancies exist, otherwise STATUS: ISSUES_FOUND.")

    if grep -q "STATUS: CLEAN" <<< "$ANALYZE_OUT"; then
      echo "✅ Spec artifacts converged cleanly on round $round!"
      break
    fi

    if [[ $round -eq $MAX_ROUNDS ]]; then
      echo "⚠️  Reached max $MAX_ROUNDS rounds on analyze loop. Proceeding to human gate."
      break
    fi

    echo "🛠️  Auto-correcting findings from round $round..."
    run_headless_prompt \
      "Read the latest /speckit.analyze findings and update spec.md, plan.md, or tasks.md to resolve every discrepancy and ambiguity. Do not write application code yet." \
      "analyze_fix_r${round}"
  done

  set_state "ANALYZE_DONE"
  CURRENT_STATE="ANALYZE_DONE"
fi

# ==============================================================================
# GATE 2: Commit + Push + Wait
# ==============================================================================
if [[ "$CURRENT_STATE" == "ANALYZE_DONE" ]]; then
  commit_push_and_wait "chore(plan): add technical plan, tasks, and verified spec analysis" "GATE_2_PASSED"
  CURRENT_STATE="GATE_2_PASSED"
fi

# ==============================================================================

# ==============================================================================
# STAGE 7: IMPLEMENT & CONVERGE LOOP (Max 10 Rounds)
# ==============================================================================
if [[ "$CURRENT_STATE" == "GATE_2_PASSED" ]]; then
  for ((round=1; round<=MAX_ROUNDS; round++)); do
    echo ""
    echo "⚙️  [Implement & Converge] Round $round / $MAX_ROUNDS"

    run_headless_cmd "speckit.implement" "Execute remaining unchecked tasks in tasks.md. Run all quality sensors from AGENT.md (linters, type checks, security scans, tests) and fix any failures."

    CONVERGE_OUT=$(run_headless_cmd "speckit.converge" "Verify implementation against spec.md, plan.md, tasks.md, and all AGENT.md quality sensors. End with CONVERGED: YES or CONVERGED: NO.")

    if grep -q "CONVERGED: YES" <<< "$CONVERGE_OUT"; then
      echo "🎉 Implementation converged on round $round!"
      break
    fi

    if [[ $round -eq $MAX_ROUNDS ]]; then
      echo "⚠️  Reached max $MAX_ROUNDS rounds on implement/converge loop."
      break
    fi
  done

  set_state "IMPLEMENT_DONE"
  CURRENT_STATE="IMPLEMENT_DONE"
fi

# ==============================================================================
# STAGE 8: FINAL COMMIT + PUSH
# ==============================================================================
if [[ "$CURRENT_STATE" == "IMPLEMENT_DONE" ]]; then
  ensure_feature_branch
  git add -A
  if ! git diff --cached --quiet; then
    git commit -m "feat: complete spec-driven implementation and pass quality sensors"
    BRANCH=$(git rev-parse --abbrev-ref HEAD)
    git push -u origin "$BRANCH" || echo "⚠️  Git push failed (check remote)."
  fi
  set_state "DONE"
  echo ""
  echo "✅ Dev Factory complete! Open a PR from '$(git rev-parse --abbrev-ref HEAD)' -> 'main'."
fi
