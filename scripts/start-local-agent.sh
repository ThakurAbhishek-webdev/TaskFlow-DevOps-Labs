#!/usr/bin/env bash
# Launch a LOCAL Codex coding agent against the complete TaskFlow package.
set -euo pipefail
cd "$(dirname "$0")/.."
source /etc/os-release
if [[ "${ID:-}" != ubuntu ]]; then
  printf '%s\n' "This launcher expects Ubuntu. Open your Ubuntu WSL distribution and run bash scripts/start-local-agent.sh from the extracted folder."
  exit 2
fi
# Windows extraction often strips executable bits and Linux file permissions;
# work in the distro's Linux filesystem rather than /mnt/c.
if [[ "$PWD" == /mnt/* ]]; then
  destination="$HOME/taskflow-devops-local"
  if [[ -d "$destination" && ! -f "$destination/.taskflow-local-launcher" ]]; then
    echo "Existing folder $destination is not a launcher workspace. Not overwriting it."
    exit 2
  elif [[ ! -d "$destination" ]]; then
    mkdir -m 700 "$destination"
    cp -a "$PWD/." "$destination/"
    chmod 700 "$destination"
    touch "$destination/.taskflow-local-launcher"
  fi
  cd "$destination"
  # Windows extraction may mark every file executable; ignore spurious mode differences.
  if command -v git >/dev/null && [[ -d .git ]]; then git config --local core.filemode false; fi
fi
chmod +x verify.sh scripts/*.sh
export PATH="$HOME/.local/bin:$HOME/.codex/bin:$PATH"
if ! command -v codex >/dev/null 2>&1; then
  if ! command -v curl >/dev/null 2>&1; then
    if [[ $(id -u) == 0 ]]; then
      apt-get update && apt-get install -y curl ca-certificates
    else
      sudo apt-get update && sudo apt-get install -y curl ca-certificates
    fi
  fi
  echo "Installing official OpenAI Codex CLI into this Ubuntu environment..."
  installer="$(mktemp)"
  trap 'rm -f "$installer"' EXIT
  curl --fail --show-error --silent --location --proto '=https' https://chatgpt.com/codex/install.sh -o "$installer"
  sh "$installer"
  rm -f "$installer"
  trap - EXIT
  export PATH="$HOME/.local/bin:$HOME/.codex/bin:$PATH"
  hash -r
fi
if ! command -v codex >/dev/null 2>&1; then
  echo 'Codex not found on PATH after installation. Follow the installer output, then run this launcher again.'
  exit 1
fi
echo "Local project: $PWD"
echo "Sign in using your ChatGPT account when prompted. Approve the local setup actions you authorize."
echo "The local agent will inspect Docker Desktop/WSL and run the lab workflow on this PC."
exec codex "$(cat LOCAL_EXECUTION_PROMPT.md)"
