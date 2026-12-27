#!/usr/bin/env bash
# Runs every zero-dependency Node test for the Deep Mine web preview.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== python3 tests/mock_api_test.py"
python3 tests/mock_api_test.py

for t in world3d_test.js web_test.js parity_test.js ui_parity_test.js savecode_test.js release_test.js playtest_sim.js progression_curve_sim.js rebirth_balance_scenarios.js paid_spatial_progression_sim.js; do
  echo "== node tests/$t"
  node "tests/$t"
done
