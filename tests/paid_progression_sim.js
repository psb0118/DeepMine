#!/usr/bin/env node
// Compare the current free economy with the exact configured paid benefits.
// This is a balance experiment only; it does not alter live game rules.
const { simulate, summarize } = require("./progression_curve_sim.js");

const RUNS = 200;
const TARGET = 10;
const scenarios = [
  { id: "free", label: "Free", options: {} },
  { id: "double", label: "2x Coins", options: { coinMultiplier: 2 } },
  { id: "starter", label: "Starter Pack", options: { starterPack: true } },
  { id: "both", label: "Both", options: { coinMultiplier: 2, starterPack: true } },
  { id: "free-value", label: "Free + Value Shop", options: { shopPolicy: "value" } },
  { id: "double-value", label: "2x + Value Shop", options: { coinMultiplier: 2, shopPolicy: "value" } },
  { id: "starter-value", label: "Starter + Value Shop", options: { starterPack: true, shopPolicy: "value" } },
  { id: "both-value", label: "Both + Value Shop", options: { coinMultiplier: 2, starterPack: true, shopPolicy: "value" } },
  { id: "free-rich", label: "Free + Best Value Mining", options: { miningPolicy: "bestValue" } },
  { id: "double-rich", label: "2x + Best Value Mining", options: { coinMultiplier: 2, miningPolicy: "bestValue" } },
  { id: "starter-rich", label: "Starter + Best Value Mining", options: { starterPack: true, miningPolicy: "bestValue" } },
  { id: "both-rich", label: "Both + Best Value Mining", options: { coinMultiplier: 2, starterPack: true, miningPolicy: "bestValue" } },
];

function percentile(values, p) {
  const sorted = values.slice().sort((a, b) => a - b);
  return sorted[Math.min(sorted.length - 1, Math.max(0, Math.ceil(p * sorted.length) - 1))] || 0;
}

for (const scenario of scenarios) {
  const runs = [];
  for (let seed = 1; seed <= RUNS; seed++) {
    runs.push(simulate(seed, TARGET, scenario.options));
  }
  const completed = runs.filter((run) => run.ok).length;
  console.log("\\n" + scenario.label + ": " + completed + "/" + RUNS + " reached rebirth " + TARGET);
  console.log("Rebirth | Avg sec | Median | P10-P90");
  for (let rebirth = 1; rebirth <= TARGET; rebirth++) {
    const values = runs
      .map((run) => run.rebirths.find((entry) => entry.rebirth === rebirth))
      .filter(Boolean)
      .map((entry) => entry.intervalSeconds);
    const summary = summarize(values);
    console.log(
      rebirth + " | " + summary.average + " | " + summary.median +
      " | " + summary.p10 + "-" + summary.p90
    );
  }
  const totals = runs.map((run) => run.seconds);
  const total = summarize(totals);
  const avgSalesRevenue = Math.round(runs.reduce((sum, run) => sum + run.salesRevenue, 0) / RUNS);
  console.log("Total to R" + TARGET + " avg/median/p90: " +
    total.average + "/" + total.median + "/" + total.p90 + " sec");
  console.log("Average total ore-sale revenue: " + avgSalesRevenue);
  console.log("Seed 1 intervals (sec/mined/sold): " + runs[0].rebirths.map((entry) =>
    entry.intervalSeconds + "/" + entry.intervalMined + "/" + entry.intervalSold
  ).join(","));
  const averageMined = Math.round(runs.reduce((sum, run) => sum +
    run.rebirths.reduce((n, entry) => n + entry.intervalMined, 0), 0) / RUNS);
  const averageSold = Math.round(runs.reduce((sum, run) => sum +
    run.rebirths.reduce((n, entry) => n + entry.intervalSold, 0), 0) / RUNS);
  console.log("Average ores mined/sold to R" + TARGET + ": " + averageMined + "/" + averageSold);
}
