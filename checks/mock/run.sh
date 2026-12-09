#!/bin/sh
# checks/mock/run.sh [STRIPE_MOCK]: run mock_check against stripe-mock
# (github.com/stripe/stripe-mock), started on a free port and stopped
# after. STRIPE_MOCK is its executable, by default stripe-mock in PATH.
set -eu
cd "$(dirname "$0")/../.."
MOCK=${1:-stripe-mock}
dune build ./checks/mock/mock_check.exe
PORT=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
"$MOCK" -http-port "$PORT" -https-port 0 > /dev/null 2>&1 &
PID=$!
trap 'kill $PID 2>/dev/null || true' EXIT INT TERM
for _ in $(seq 50); do
  curl -s -o /dev/null "http://127.0.0.1:$PORT/" && break
  sleep 0.2
done
STRIPE_BASE_URL="http://127.0.0.1:$PORT" STRIPE_API_KEY=sk_test_123 ./_build/default/checks/mock/mock_check.exe
