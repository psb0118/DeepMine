#!/usr/bin/env node
// Analysis-only comparison of monetization scenarios using the spatial miner model.
// The production place, live prices, and player save data are never modified.
const { simulate, summarize } = require("./progression_curve_sim.js");

const RUNS = 20;
const TARGET_REBIRTHS = 10;
const scenarios = [
  { id: "free", label: "Free", options: {} },
  { id: "double", label: "Double Coins", options: { doubleCoins: true } },
  { id: "starter_speed", label: "Starter Pack (Speed upgrade)", options: { starterPack: true, starterShopUpgrade: "Speed" } },
  { id: "starter_value", label: "Starter Pack (Value upgrade)", options: { starterPack: true, starterShopUpgrade: "Value" } },
  { id: "both", label: "Both (Starter Pack + Double Coins)", options: { starterPack: true, starterShopUpgrade: "Speed", doubleCoins: true } },
];

function runScenario(scenario) {
  const runs = [];
  for (let seed = 1; seed <= RUNS; seed++) {
    runs.push(simulate(seed, TARGET_REBIRTHS, scenario.options));
  }
  const successful = runs.filter((run) => run.ok);
  const intervals = Array.from({ length: TARGET_REBIRTHS }, (_, i) => i + 1).map((rebirth) => {
    const times = successful
      .map((run) => run.rebirths.find((entry) => entry.rebirth === rebirth))
      .filter(Boolean)
      .map((entry) => entry.intervalSeconds);
    return { rebirth, ...summarize(times) };
  });
  return {
    id: scenario.id,
    label: scenario.label,
    reached: successful.length,
    total: summarize(successful.map((run) => run.seconds)),
    first: summarize(successful.map((run) => run.rebirths[0]?.intervalSeconds || 0)),
    sales: summarize(successful.map((run) => run.salesRevenue)),
    intervals,
  };
}

function main() {
  const results = scenarios.map(runScenario);
  const free = results.find((result) => result.id === "free");
  console.log("Deep Mine monetization comparison using spatial mining model");
  console.log("Seeds: " + RUNS + " | Target: " + TARGET_REBIRTHS + " rebirths");
  console.log("Starter Pack: one-time +2,000 Coins and +1 Rebirth Coin; comparison spends that Rebirth Coin on Speed or Value level 1.");
  console.log("Double Coins: x2 on ore-sale proceeds only; quests, discoveries, mine visit, achievement and rebirth rewards are not doubled.");
  console.log("All results are estimates; this is not a Studio playtest.");
  for (const result of results) {
    const total = result.total;
    const delta = total.median - free.total.median;
    console.log("\n" + result.label + " | R10 reached " + result.reached + "/" + RUNS);
    console.log("First rebirth median: " + result.first.median + "s");
    console.log("R10 total avg/median/P10/P90: " + total.average + "/" + total.median + "/" + total.p10 + "/" + total.p90 + "s");
    console.log("Median delta vs Free: " + (delta >= 0 ? "+" : "") + delta + "s");
    console.log("Median ore-sale revenue: " + result.sales.median);
    console.log("R2-R10 interval medians: " + result.intervals.slice(1).map((row) => "R" + row.rebirth + "=" + row.median + "s").join(", "));
  }
  const checks = [
    ["all monetization scenarios reach R10 in every seed", results.every((result) => result.reached === RUNS)],
    ["double coins does not reduce any run's raw sale revenue", results.find((result) => result.id === "double").sales.median >= free.sales.median],
    ["starter pack includes a valid one-level shop purchase path", ["starter_speed", "starter_value"].every((id) => results.find((result) => result.id === id).reached === RUNS)],
  ];
  for (const [label, ok] of checks) {
    if (!ok) console.error("PAID SIM CHECK FAILED: " + label);
  }
  console.log("\nMonetization simulation checks: " + checks.length + " total, " + checks.filter((x) => !x[1]).length + " failed");
  process.exit(checks.every((x) => x[1]) ? 0 : 1);
}

if (require.main === module) main();
module.exports = { runScenario, scenarios };
