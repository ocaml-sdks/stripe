#!/bin/sh
# Regenerate api/ (Stripe's API, library stripe_api) and the modules Event
# and Thin_event of webhooks/ from gen/spec/stripe.json, then format them.
# The output is committed, so that building the packages needs neither
# the specification nor the generator. gen/update-spec.sh fetches a new
# specification.
set -eu
cd "$(dirname "$0")/.."
dune build ./gen/src/stripe_gen.exe
rm -rf _api.new _webhooks.new
trap 'rm -rf _api.new _webhooks.new' EXIT INT TERM
./_build/default/gen/src/stripe_gen.exe gen/spec/stripe.json _api.new _webhooks.new
JOBS=$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)
find _api.new _webhooks.new \( -name '*.ml' -o -name '*.mli' \) -print0 | xargs -0 -P "$JOBS" -n 20 ocamlformat --enable-outside-detected-project -i
rm -rf api
mv _api.new api
mv _webhooks.new/* webhooks/
