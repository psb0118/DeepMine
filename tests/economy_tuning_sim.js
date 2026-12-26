#!/usr/bin/env node
// Temporary tuning experiment: scale pickaxe and rebirth prices while keeping
// all rewards, ore values, bag prices, and gameplay rules unchanged.
const Config = require("../web/config.js");
const { simulateRun, summarize: summarizeFirst } = require("./playtest_sim.js");
const { simulate: simulateProgression, summarize: summarizeProgression } = require("./progression_curve_sim.js");

const basePickaxe = Config.PICKAXE_UPGRADES.map((item) => ({ ...item }));
const baseRebirthBase = Config.REBIRTH_BASE_COST;
const baseRebirthStep = Config.REBIRTH_COST_STEP;
const FACTORS = [10, 12, 15, 18, 20];

function applyFactor(factor) {
  Config.PICKAXE_UPGRADES = basePickaxe.map((item) => ({
    ...item,
    Cost: Math.round(item.Cost * factor),
  }));
  Config.REBIRTH_BASE_COST = baseRebirthBase * factor;
  Config.REBIRTH_COST_STEP = baseRebirthStep * factor;
}

function firstFormat(summary) {
  return "avg " + summary.avgSeconds + "s, median " + summary.medianSeconds +
    "s, p10/p90 " + summary.p10Seconds + "/" + summary.p90Seconds +
    "s, success " + summary.successes + "/" + summary.runs;
}

for (const factor of FACTORS) {
  applyFactor(factor);

  for (const policy of ["eager", "saver"]) {
    const runs = [];
    for (let seed = 1; seed <= 50; seed++) {
      runs.push(simulateRun(seed, { bagPolicy: policy }));
    }
    console.log(
      "Cost factor " + factor + " / first rebirth / " + policy + ": " +
      firstFormat(summarizeFirst(runs))
    );
  }

  const progressionRuns = [];
  const treasureRuns = [];
  for (let seed = 1; seed <= 50; seed++) {
    progressionRuns.push(simulateProgression(seed, 10));
    treasureRuns.push(simulateProgression(seed, 10, { openTreasures: true }));
  }
  const success = progressionRuns.filter((run) => run.ok).length;
  const treasureSuccess = treasureRuns.filter((run) => run.ok).length;
  const duration = summarizeProgression(progressionRuns.map((run) => run.seconds));
  console.log(
    "Cost factor " + factor + " / 10 rebirths: success " + success + "/50, " +
    "treasure success " + treasureSuccess + "/50, total avg " + duration.average +
    "s, median " + duration.median + "s, p90 " + duration.p90 + "s"
  );
}

Config.PICKAXE_UPGRADES = basePickaxe;
Config.REBIRTH_BASE_COST = baseRebirthBase;
Config.REBIRTH_COST_STEP = baseRebirthStep;
