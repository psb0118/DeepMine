#!/usr/bin/env node
// Temporary tuning experiment: scale pickaxe and rebirth prices while keeping
// all rewards, ore values, bag prices, and gameplay rules unchanged.
const Config = require("../web/config.js");
const { simulateRun, summarize } = require("./playtest_sim.js");

const basePickaxe = Config.PICKAXE_UPGRADES.map((item) => ({ ...item }));
const baseRebirthBase = Config.REBIRTH_BASE_COST;
const baseRebirthStep = Config.REBIRTH_COST_STEP;
const FACTORS = [2, 3, 4, 5, 6, 8, 10, 12];

function format(summary) {
  return "avg " + summary.avgSeconds + "s, median " + summary.medianSeconds +
    "s, p10/p90 " + summary.p10Seconds + "/" + summary.p90Seconds +
    "s, success " + summary.successes + "/" + summary.runs;
}

for (const factor of FACTORS) {
  Config.PICKAXE_UPGRADES = basePickaxe.map((item) => ({
    ...item,
    Cost: Math.round(item.Cost * factor),
  }));
  Config.REBIRTH_BASE_COST = baseRebirthBase * factor;
  Config.REBIRTH_COST_STEP = baseRebirthStep * factor;

  for (const policy of ["eager", "saver"]) {
    const runs = [];
    for (let seed = 1; seed <= 50; seed++) {
      runs.push(simulateRun(seed, { bagPolicy: policy }));
    }
    console.log(
      "Cost factor " + factor + " / " + policy + ": " + format(summarize(runs))
    );
  }
}

Config.PICKAXE_UPGRADES = basePickaxe;
Config.REBIRTH_BASE_COST = baseRebirthBase;
Config.REBIRTH_COST_STEP = baseRebirthStep;
