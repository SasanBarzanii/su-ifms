#!/usr/bin/env bash
set -euo pipefail
if [[ "${CODESPACES:-}" != true ]]; then
  echo "This launcher is intended for a separate private GitHub Codespace."
  exit 0
fi
cd "$(dirname "${BASH_SOURCE[0]}")/.."
export NEXT_PUBLIC_SUPABASE_URL="https://qnlikwjxhwedebyjvncl.supabase.co"
key="${SU_IFMS_UAT_PUBLISHABLE_KEY:-}"
if [[ ! "$key" =~ ^sb_publishable_[A-Za-z0-9_-]+$ ]]; then
  echo "Set the development publishable key in the SU_IFMS_UAT_PUBLISHABLE_KEY Codespaces secret, then restart this Codespace. Do not use a privileged key."
  exit 0
fi
export NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY="$key"
unset key SU_IFMS_UAT_PUBLISHABLE_KEY
if curl --max-time 2 -fsS http://127.0.0.1:3000/login >/dev/null 2>&1; then
  echo "A server is already on port 3000; no replacement made."
  exit 0
fi
log_dir="${HOME}/.local/state/su-ifms-acceptance"
mkdir -p "$log_dir"
nohup ./node_modules/.bin/next dev --hostname 0.0.0.0 --port 3000 > "$log_dir/app.log" 2>&1 < /dev/null &
echo "Starting the acceptance build on the private forwarded port 3000."
