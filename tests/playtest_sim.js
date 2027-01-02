#!/usr/bin/env node
// Deep Mine: simulated first-rebirth playtest using web/core.js rules.
// Zero dependencies. Models a guided new player who follows the tutorial
// quests, mines ore blocks, sells when the bag fills or a quest asks,
// upgrades pickaxe/bag, and rebirths as soon as the rules allow.
//
// Movement costs are estimates for the Roblox lobby/mine layout (studs / 16).
// They are constants below so the numbers stay easy to adjust and compare.

const path = require("path");
const Config = require("../web/config.js");
const Core = require("../web/core.js");

const WALK = {
  enterMine: 2.0,      // lobby spawn -> first ore row
  betweenOres: 0.55,   // average walk between ore blocks
  sellTrip: 2.2,       // ore row -> green sell pad -> back to ore
  upgradeTrip: 1.0,    // ore row -> pickaxe/bag pad -> back
  rebirthHold: 1.2,    // hold the violet rebirth pad
};

const LIMIT_SECONDS = 6 * 60 * 60;

function mulberry32(seed) {
  let a = seed >>> 0;
  return function () {
    a = (a + 0x6D2B79F5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function oreCount(ores) {
  let total = 0;
  for (const id of Object.keys(ores || {})) total += Math.max(0, Math.floor(Number(ores[id]) || 0));
  return total;
}

function nextPickaxe(data) {
  for (const u of Config.PICKAXE_UPGRADES) {
    if (u.Power > data.PickaxePower) return u;
  }
  return null;
}

function nextBag(data) {
  for (const u of Config.BAG_UPGRADES) {
    if (u.Capacity > data.BagCapacity) return u;
  }
  return null;
}

function simulateRun(seed, options) {
  options = options || {};
  const bagPolicy = options.bagPolicy === "saver" ? "saver" : "eager";
  const rng = mulberry32(seed);
  let t = options.startTime || 1700000000;
  const game = Core.createGame({
    data: null,
    rng: rng,
    now: function () { return t; },
    schedule: function () { return 0; },
    skipOffline: true,
  });
  const startTime = t;

  function advance(seconds) {
    const dt = Math.max(0, Number(seconds) || 0);
    t += dt;
    game.tick(dt);
  }

  const milestones = {
    questSteps: [],
    maxPickaxeAt: null,
    rebirthAt: null,
    sellTrips: 0,
    upgrades: 0,
    bagUpgrades: 0,
    oreSwitches: 0,
    lastBagFullAt: null,
  };
  let lastQuestStep = 0;
  const bagFullMinuteMarks = [];

  function recordQuest() {
    const d = game.getData();
    if (d.QuestStep !== lastQuestStep) {
      lastQuestStep = d.QuestStep;
      milestones.questSteps.push({ step: d.QuestStep, at: t - startTime });
    }
  }

  game.enterMine("Mine");
  advance(WALK.enterMine);
  recordQuest();

  function sellTrip() {
    advance(WALK.sellTrip);
    game.markStation("Sell");
    game.sell(false);
    milestones.sellTrips += 1;
  }

  // Do the next guided action that is possible right now.
  // Returns "rebirth" when the run is finished, "acted" when time passed,
  // or null when the player should keep mining.
  function doLifecycle() {
    for (let guard = 0; guard < 40; guard++) {
      const d = game.getData();
      const state = game.getState();
      const quest = state.Quest;
      const target = quest ? quest.Target : null;

      // Tutorial step 2: go sell as soon as the first mining quest finishes.
      if (target === "SellPad" && oreCount(d.Ores) > 0) {
        sellTrip();
        recordQuest();
        continue;
      }

      // Rebirth is the goal once the pickaxe is maxed and the cost is ready.
      if (d.PickaxePower >= Config.rebirthMinPower(d.Rebirths) && d.Coins >= Config.rebirthCost(d.Rebirths)) {
        if (milestones.maxPickaxeAt == null) milestones.maxPickaxeAt = t - startTime;
        advance(WALK.rebirthHold);
        const ok = game.rebirth();
        if (!ok) return null;
        milestones.rebirthAt = t - startTime;
        recordQuest();
        return "rebirth";
      }

      const pick = nextPickaxe(d);
      if (pick && d.Coins >= pick.Cost) {
        advance(WALK.upgradeTrip);
        game.markStation("Pickaxe");
        const ok = game.upgradePickaxe();
        if (ok) {
          milestones.upgrades += 1;
          if (game.getData().PickaxePower >= Config.maxPickaxePower() && milestones.maxPickaxeAt == null) {
            milestones.maxPickaxeAt = t - startTime;
          }
        }
        recordQuest();
        if (ok) continue;
      }

      const bag = nextBag(d);
      const used = oreCount(d.Ores);
      const bagFull = used >= d.BagCapacity;
      const questBag = target === "BagPad";
      // eager: buy the next bag upgrade whenever the bag is full.
      // saver: only buy the tutorial bag upgrade, then keep coins for rebirth.
      if (bag && d.Coins >= bag.Cost && (questBag || (bagPolicy === "eager" && bagFull))) {
        advance(WALK.upgradeTrip);
        game.markStation("Bag");
        const ok = game.upgradeBag();
        if (ok) {
          milestones.upgrades += 1;
          milestones.bagUpgrades += 1;
        }
        recordQuest();
        if (ok) continue;
      }

      if (bagFull) {
        if (milestones.lastBagFullAt == null) milestones.lastBagFullAt = t - startTime;
        const minute = Math.floor((t - startTime) / 60);
        if (bagFullMinuteMarks.indexOf(minute) === -1) bagFullMinuteMarks.push(minute);
        sellTrip();
        recordQuest();
        continue;
      }

      return null;
    }
    return null;
  }

  let guard = 0;
  let lastIndex = -1;
  let nextOreIndex = 0;
  while (t - startTime < LIMIT_SECONDS && guard < 300000) {
    guard++;
    if (doLifecycle() === "rebirth") break;

    const d = game.getData();
    const blocks = game.getMineBlocks("Mine");
    let target = null;
    for (let offset = 0; offset < blocks.length; offset++) {
      const index = (nextOreIndex + offset) % blocks.length;
      if (blocks[index].alive) { target = blocks[index]; break; }
    }
    if (!target) {
      advance(0.5);
      continue;
    }
    if (target.index !== lastIndex) {
      advance(WALK.betweenOres);
      milestones.oreSwitches += 1;
      lastIndex = target.index;
    }

    // Traveling/upgrading may have changed the state; pay the cooldown and hit.
    const cooldown = Config.mineCooldown(game.getData().RebirthShop.MiningSpeed || 0);
    advance(cooldown);
    const before = game.getData();
    const beforeMined = game.getState().Stats.Mined;
    const ok = game.mineBlockAt("Mine", target.index);
    if (ok) {
      const after = game.getData();
      if (!target.alive) {
        nextOreIndex = (target.index + 1) % blocks.length;
        lastIndex = -1;
      }
      recordQuest();
      // After breaking, check whether the bag is full or a purchase is ready.
      if (oreCount(after.Ores) >= after.BagCapacity) {
        if (milestones.lastBagFullAt == null) milestones.lastBagFullAt = t - startTime;
      }
      continue;
    }
    // Hit rejected. Most likely bag filled by auto-sell rules or another state change.
    const state = game.getState();
    if (oreCount(before.Ores) >= before.BagCapacity) {
      sellTrip();
      recordQuest();
    } else if (state.Stats.Mined === beforeMined) {
      // Dead block or cooldown edge: small step so respawns/cooldowns can pass.
      advance(0.1);
    }
  }

  // Scratch bag-mining detail: ore blocks broken count comes from Stats.Mined.
  const finalState = game.getState();
  let combatBreakHits = 0;
  if (milestones.rebirthAt != null) {
    // Count first-visit/log only; nothing needed here.
  }
  void combatBreakHits;

  const data = game.getData();
  return {
    seed: seed,
    bagPolicy: bagPolicy,
    ok: milestones.rebirthAt != null,
    seconds: milestones.rebirthAt != null ? milestones.rebirthAt : t - startTime,
    mined: finalState.Stats.Mined,
    sold: finalState.Stats.Sold,
    questSteps: milestones.questSteps.map(function (q) { return { step: q.step, seconds: Math.round(q.at) }; }),
    maxPickaxeSeconds: milestones.maxPickaxeAt != null ? Math.round(milestones.maxPickaxeAt) : null,
    sellTrips: milestones.sellTrips,
    upgrades: milestones.upgrades,
    bagUpgrades: milestones.bagUpgrades,
    oreSwitches: milestones.oreSwitches,
    firstBagFullSeconds: milestones.lastBagFullAt != null ? Math.round(milestones.lastBagFullAt) : null,
    rebirths: data.Rebirths,
    finalCoins: data.Coins,
    finalCapacity: data.BagCapacity,
    bagFullMinutes: bagFullMinuteMarks.slice(0, 8),
  };
}

function percentile(sorted, p) {
  if (sorted.length === 0) return 0;
  const idx = Math.min(sorted.length - 1, Math.max(0, Math.ceil((p / 100) * sorted.length) - 1));
  return sorted[idx];
}

function summarize(runs) {
  const times = runs.map(function (r) { return Math.round(r.seconds); }).sort(function (a, b) { return a - b; });
  const sum = function (arr, key) { return arr.reduce(function (acc, r) { return acc + (Number(r[key]) || 0); }, 0); };
  const count = Math.max(1, runs.length);
  return {
    runs: runs.length,
    successes: runs.filter(function (r) { return r.ok; }).length,
    avgSeconds: Math.round(times.reduce(function (acc, n) { return acc + n; }, 0) / count),
    medianSeconds: percentile(times, 50),
    p10Seconds: percentile(times, 10),
    p90Seconds: percentile(times, 90),
    minSeconds: times.length ? times[0] : 0,
    maxSeconds: times.length ? times[times.length - 1] : 0,
    avgMined: Math.round(sum(runs, "mined") / count),
    avgSold: Math.round(sum(runs, "sold") / count),
    avgSellTrips: Math.round((sum(runs, "sellTrips") / count) * 10) / 10,
    avgUpgrades: Math.round((sum(runs, "upgrades") / count) * 10) / 10,
    avgMaxPickaxeSeconds: Math.round(sum(runs, "maxPickaxeSeconds") / count),
    avgFirstBagFullSeconds: Math.round(sum(runs, "firstBagFullSeconds") / count),
  };
}

function formatMinutes(seconds) {
  const m = Math.floor(seconds / 60);
  const s = Math.round(seconds % 60);
  return m + "분 " + (s < 10 ? "0" : "") + s + "초";
}

function printSummary(label, runs) {
  const summary = summarize(runs);
  console.log(label + " (" + summary.runs + " seeded runs)");
  console.log("  success        : " + summary.successes + " / " + summary.runs);
  console.log("  average        : " + formatMinutes(summary.avgSeconds) + " (" + summary.avgSeconds + "s)");
  console.log("  median         : " + formatMinutes(summary.medianSeconds));
  console.log("  p10 / p90      : " + formatMinutes(summary.p10Seconds) + " / " + formatMinutes(summary.p90Seconds));
  console.log("  min / max      : " + formatMinutes(summary.minSeconds) + " / " + formatMinutes(summary.maxSeconds));
  console.log("  avg mined/sold : " + summary.avgMined + " / " + summary.avgSold);
  console.log("  avg sell trips : " + summary.avgSellTrips + ", upgrades " + summary.avgUpgrades);
  console.log("  max pickaxe at : " + formatMinutes(summary.avgMaxPickaxeSeconds) + " (average)");
  console.log("  first bag full : " + formatMinutes(summary.avgFirstBagFullSeconds) + " (average)");
  return summary;
}

function main() {
  const args = process.argv.slice(2);
  let count = 100;
  let json = false;
  let policyArg = "both";
  for (const arg of args) {
    if (arg.indexOf("--runs=") === 0) count = Math.max(1, Math.min(1000, parseInt(arg.slice(7), 10) || 100));
    else if (arg.indexOf("--policy=") === 0) policyArg = arg.slice(9);
    else if (arg === "--json") json = true;
  }
  const policies = policyArg === "eager" || policyArg === "saver" ? [policyArg] : ["eager", "saver"];
  const byPolicy = {};
  for (const policy of policies) {
    const runs = [];
    for (let seed = 1; seed <= count; seed++) runs.push(simulateRun(seed, { bagPolicy: policy }));
    byPolicy[policy] = runs;
  }

  // Basic sanity: every run must finish, results are deterministic, and the
  // paced simulation must take at least the time of its fixed travel costs.
  const repeat = simulateRun(1, { bagPolicy: "eager" });
  const eagerRuns = byPolicy.eager || [];
  const checks = [];
  for (const policy of policies) {
    const summary = summarize(byPolicy[policy]);
    checks.push([policy + ": all runs reach first rebirth", summary.successes === summary.runs]);
    checks.push([policy + ": rebirth takes longer than holds and travel costs", summary.minSeconds > 30]);
    checks.push([policy + ": p90 is not wildly above the median", summary.p90Seconds <= Math.max(summary.medianSeconds * 5, 600)]);
  }
  if (eagerRuns.length) {
    const eagerSummary = summarize(eagerRuns);
    checks.push(["seed 1 eager run is deterministic", JSON.stringify(repeat) === JSON.stringify(eagerRuns[0])]);
    // 초반 성장 밸런스(2단계) 이후 기준: 첫 환생은 3~6분, p10/p90은 2.5~7분 안에 끝난다.
    checks.push(["eager first-rebirth median is within 3-6 minutes",
      eagerSummary.medianSeconds >= 3 * 60 && eagerSummary.medianSeconds <= 6 * 60]);
    checks.push(["eager first-rebirth p10/p90 stay within 2.5-7 minutes",
      eagerSummary.p10Seconds >= 2.5 * 60 && eagerSummary.p90Seconds <= 7 * 60]);
  }
  let failed = 0;
  for (const [name, ok] of checks) {
    if (!ok) { failed++; console.error("SIM CHECK FAILED: " + name); }
  }

  if (json) {
    const out = { policies: {}, checks: { total: checks.length, failed: failed } };
    for (const policy of policies) {
      out.policies[policy] = { summary: summarize(byPolicy[policy]), sample: byPolicy[policy].slice(0, 3) };
    }
    console.log(JSON.stringify(out, null, 2));
  } else {
    console.log("Deep Mine first-rebirth simulation");
    console.log("Walk model: enter " + WALK.enterMine + "s, between ores " + WALK.betweenOres + "s, sell trip " +
      WALK.sellTrip + "s, upgrade trip " + WALK.upgradeTrip + "s, rebirth hold " + WALK.rebirthHold + "s");
    console.log("eager = buys bag upgrades when full; saver = only buys the tutorial bag upgrade");
    console.log("");
    for (const policy of policies) {
      printSummary("Policy " + policy, byPolicy[policy]);
      console.log("");
    }
    const sample = byPolicy[policies[0]][0];
    console.log("Sample run (seed 1, " + policies[0] + "):");
    console.log("  " + formatMinutes(sample.seconds) + ", mined " + sample.mined + ", sold " + sample.sold +
      ", sell trips " + sample.sellTrips + ", upgrades " + sample.upgrades + " (bag " + sample.bagUpgrades + ")");
    console.log("  quest steps: " + sample.questSteps.map(function (q) { return q.step + "@" + q.seconds + "s"; }).join(", "));
    console.log("");
    console.log("Playtest simulation checks: " + checks.length + " total, " + failed + " failed");
  }
  process.exit(failed ? 1 : 0);
}

if (require.main === module) main();

module.exports = { simulateRun: simulateRun, summarize: summarize, WALK: WALK, mulberry32: mulberry32 };
