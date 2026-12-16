#!/usr/bin/env bash
set -euo pipefail

echo "==> 1. Installing OpenCode CLI..."
if ! command -v opencode >/dev/null 2>&1; then
  curl -fsSL https://opencode.ai/v2/install | bash
else
  echo "OpenCode already installed ($(opencode --version))"
fi

echo "==> 2. Installing uv (required for Spec-Kit)..."
if ! command -v uv >/dev/null 2>&1; then
  curl -LsSf https://astral.sh/uv/install.sh | sh
  export PATH="$HOME/.local/bin:$PATH"
else
  echo "uv already installed ($(uv --version))"
fi

echo "==> 3. Installing GitHub Spec-Kit (specify-cli)..."
uv tool install --upgrade specify-cli --from git+https://github.com/github/spec-kit.git

echo "==> 4. Verifying installations..."
export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$PATH"
opencode --version
specify version

echo ""
echo "✅ Done! Restart your shell (or update PATH), then run inside each project:"
echo "   specify init . --integration opencode"
echo "   opencode"
