#!/usr/bin/env node
// Compare the current free economy with the exact configured paid benefits.
// This is a balance experiment only; it does not alter live game rules.
const { simulate, summarize } = require("./progression_curve_sim.js");

const RUNS = 500;
const TARGET = 10;
const scenarios = [
  { id: "free", label: "Free", options: {} },
  { id: "double", label: "2x Coins", options: { coinMultiplier: 2 } },
  { id: "starter", label: "Starter Pack", options: { starterPack: true } },
  { id: "both", label: "Both", options: { coinMultiplier: 2, starterPack: true } },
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
  console.log("Seed 1 intervals: " + runs[0].rebirths.map((entry) => entry.intervalSeconds).join(","));
}
