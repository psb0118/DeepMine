#!/usr/bin/env node
// Temporary tuning experiment: independently scale pickaxe and rebirth prices.
const Config = require("../web/config.js");
const { simulateRun, summarize: summarizeFirst } = require("./playtest_sim.js");
const { simulate: simulateProgression, summarize: summarizeProgression } = require("./progression_curve_sim.js");

const basePickaxe = Config.PICKAXE_UPGRADES.map((item) => ({ ...item }));
const baseRebirthBase = Config.REBIRTH_BASE_COST;
const baseRebirthStep = Config.REBIRTH_COST_STEP;
const PICKAXE_FACTOR = 12;
const REBIRTH_FACTORS = [15, 18, 21, 24, 27];

function applyFactors(rebirthFactor) {
  Config.PICKAXE_UPGRADES = basePickaxe.map((item) => ({
    ...item,
    Cost: Math.round(item.Cost * PICKAXE_FACTOR),
  }));
  Config.REBIRTH_BASE_COST = baseRebirthBase * rebirthFactor;
  Config.REBIRTH_COST_STEP = baseRebirthStep * rebirthFactor;
}

function format(summary) {
  return "avg " + summary.avgSeconds + "s, median " + summary.medianSeconds +
    "s, p10/p90 " + summary.p10Seconds + "/" + summary.p90Seconds +
    "s, success " + summary.successes + "/" + summary.runs;
}

for (const rebirthFactor of REBIRTH_FACTORS) {
  applyFactors(rebirthFactor);
  for (const policy of ["eager", "saver"]) {
    const runs = [];
    for (let seed = 1; seed <= 100; seed++) {
      runs.push(simulateRun(seed, { bagPolicy: policy }));
    }
    console.log(
      "Pickaxe factor " + PICKAXE_FACTOR + " / rebirth factor " + rebirthFactor +
      " / " + policy + ": " + format(summarizeFirst(runs))
    );
  }

  const progressionRuns = [];
  for (let seed = 1; seed <= 50; seed++) {
    progressionRuns.push(simulateProgression(seed, 10));
  }
  const success = progressionRuns.filter((run) => run.ok).length;
  const duration = summarizeProgression(progressionRuns.map((run) => run.seconds));
  console.log(
    "Pickaxe factor " + PICKAXE_FACTOR + " / rebirth factor " + rebirthFactor +
    " / 10 rebirths: success " + success + "/50, avg " + duration.average +
    "s, median " + duration.median + "s, p90 " + duration.p90 + "s"
  );
}

Config.PICKAXE_UPGRADES = basePickaxe;
Config.REBIRTH_BASE_COST = baseRebirthBase;
Config.REBIRTH_COST_STEP = baseRebirthStep;
