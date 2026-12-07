#!/bin/bash
set -euo pipefail

export ROBIN_TOR_LOG="${ROBIN_TOR_LOG:-$HOME/tor-notices.log}"

if [ -n "${TOR_HOST:-}" ]; then
  TOR_PORT="${TOR_PORT:-9050}"
  echo "Waiting for Tor sidecar at ${TOR_HOST}:${TOR_PORT}..." >&2
  timeout 60 bash -c "until python3 -c 'import socket; s=socket.socket(); s.settimeout(2); s.connect((\"${TOR_HOST}\", ${TOR_PORT})); s.close()' 2>/dev/null; do sleep 2; done"
  socat "TCP-LISTEN:9050,bind=127.0.0.1,fork,reuseaddr" "TCP:${TOR_HOST}:${TOR_PORT}" &
  export ROBIN_TOR_LOG=""
else
  : > "$ROBIN_TOR_LOG" 2>/dev/null || export ROBIN_TOR_LOG=""
  if [ -n "$ROBIN_TOR_LOG" ]; then
    tor --Log "notice file $ROBIN_TOR_LOG" &
  else
    tor &
  fi
  timeout 60 bash -c 'until python3 -c "import socket; s=socket.socket(); s.settimeout(2); s.connect((\"127.0.0.1\", 9050)); s.close()" 2>/dev/null; do sleep 2; done'
fi

(
  cd "${ROBIN_PATH:-/opt/robin}"
  python3 -c "import model_registry; model_registry.refresh(verbose=False)" || true
) &

exec uvicorn app:app --host 0.0.0.0 --port 8000 --no-access-log --log-level warning
