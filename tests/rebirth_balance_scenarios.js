#!/usr/bin/env node
// Compare temporary rebirth-cost curves against the same deterministic player seeds.
// This is an analysis-only scenario runner; it never edits production configuration.
const Config = require("../web/config.js");
const { simulate, summarize } = require("./progression_curve_sim.js");

const RUNS = 20;
const TARGET_REBIRTHS = 10;
const original = {
  base: Config.REBIRTH_BASE_COST,
  step: Config.REBIRTH_COST_STEP,
};

const scenarios = [
  { id: "current", label: "Current costs", base: original.base, step: original.step },
  { id: "uniform_plus_10", label: "Uniform +10%", base: Math.round(original.base * 1.1), step: Math.round(original.step * 1.1) },
  { id: "uniform_plus_20", label: "Uniform +20%", base: Math.round(original.base * 1.2), step: Math.round(original.step * 1.2) },
  { id: "later_growth_plus_20", label: "Base unchanged, later steps +20%", base: original.base, step: Math.round(original.step * 1.2) },
];

function runScenario(scenario) {
  Config.REBIRTH_BASE_COST = scenario.base;
  Config.REBIRTH_COST_STEP = scenario.step;
  const runs = [];
  for (let seed = 1; seed <= RUNS; seed++) {
    runs.push(simulate(seed, TARGET_REBIRTHS));
  }
  const successful = runs.filter((run) => run.ok);
  const totals = successful.map((run) => run.seconds);
  const intervalRows = Array.from({ length: TARGET_REBIRTHS }, (_, i) => i + 1).map((rebirth) => {
    const times = successful
      .map((run) => run.rebirths.find((entry) => entry.rebirth === rebirth))
      .filter(Boolean)
      .map((entry) => entry.intervalSeconds);
    return { rebirth, ...summarize(times) };
  });
  return {
    id: scenario.id,
    label: scenario.label,
    base: scenario.base,
    step: scenario.step,
    success: successful.length,
    total: summarize(totals),
    intervals: intervalRows,
  };
}

try {
  console.log("Spatially-aware rebirth cost scenarios (analysis only)");
  console.log("Seeds: " + RUNS + " | Target: " + TARGET_REBIRTHS + " rebirths");
  console.log("Movement uses the Roblox ore grid (8 x 12 studs), mining reach, walk-speed upgrades, and nearest reachable target.");
  console.log("No production files or live economy values are changed.");
  for (const scenario of scenarios) {
    const result = runScenario(scenario);
    console.log("\n" + result.label + " | base=" + result.base + " | step=" + result.step +
      " | reached R10=" + result.success + "/" + RUNS);
    console.log("Total time avg/median/P10/P90: " + result.total.average + "/" +
      result.total.median + "/" + result.total.p10 + "/" + result.total.p90 + "s");
    console.log("Intervals median: " + result.intervals.map((row) => "R" + row.rebirth + "=" + row.median + "s").join(", "));
  }
} finally {
  Config.REBIRTH_BASE_COST = original.base;
  Config.REBIRTH_COST_STEP = original.step;
}
