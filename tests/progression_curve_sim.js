#!/usr/bin/env node
// Approximate free-player progression through the first ten rebirths.
// This is a deterministic economy simulation, not a substitute for Roblox Studio playtests.
// It includes mine entry/exit, pickaxe and bag purchases, selling, mining cooldowns,
// ore respawns, first-visit rewards, and the actual mine unlock requirements.
// It deliberately does not assume optional treasure chests or paid perks.

const Config = require("../web/config.js");
const Core = require("../web/core.js");

const RUNS = 50;
const LIMIT_SECONDS = 6 * 60 * 60;
const WALK = {
  mainEntry: 2.0,
  deepEntry: 1.2,
  betweenOres: 0.55,
  mainExit: 10.0,
  otherMineExit: 5.7,
  rebirthPad: 2.8,
  rebirthHold: 1.2,
  mineGate: 4.4,
  treasureTrip: 5.0,
};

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
  return Object.keys(ores || {}).reduce((sum, id) => sum + Math.max(0, Math.floor(Number(ores[id]) || 0)), 0);
}

function nextPickaxe(data) {
  return Config.PICKAXE_UPGRADES.find((u) => u.Power > data.PickaxePower) || null;
}

function nextBag(data) {
  return Config.BAG_UPGRADES.find((u) => u.Capacity > data.BagCapacity) || null;
}

function mineForRebirth(rebirths) {
  if (rebirths >= 5) return "Frost";
  if (rebirths >= 3) return "Lava";
  if (rebirths >= 1) return "Deep";
  return "Mine";
}

function simulate(seed, targetRebirths, options) {
  targetRebirths = targetRebirths || 3;
  options = options || {};
  const coopOthers = Math.max(0, Math.floor(Number(options.coopOthers) || 0));
  const bossKillsByMine = { Mine: 0, Deep: 0, Lava: 0, Frost: 0 };
  let now = 1700000000;
  const start = now;
  const game = Core.createGame({
    data: null,
    rng: mulberry32(seed),
    now: () => now,
    schedule: () => 0,
    skipOffline: true,
    coopOthers: coopOthers,
    hooks: {
      onHit: function (event) {
        if (event && event.boss && event.broke) {
          const id = event.mineId === "Main" ? "Mine" : event.mineId;
          if (bossKillsByMine[id] !== undefined) bossKillsByMine[id] += 1;
        }
      },
    },
  });

  function advance(seconds) {
    const dt = Math.max(0, Number(seconds) || 0);
    now += dt;
    game.tick(dt);
  }

  let currentMine = "Mine";
  let lastIndex = -1;
  let nextOreIndex = 0;
  let guard = 0;
  let totalSellTrips = 0;
  let totalBagUpgrades = 0;
  let totalMinedByMine = { Mine: 0, Deep: 0, Lava: 0, Frost: 0 };
  let salesRevenue = 0;
  const rebirthRecords = [];

  function recordMineStats(before) {
    const gained = Math.max(0, game.getData().Stats.Mined - before);
    totalMinedByMine[currentMine] += gained;
  }

  function sellTrip() {
    game.markStation("Sell");
    const amount = game.sellTotal();
    if (amount > 0) {
      game.sell(false);
      salesRevenue += amount;
      totalSellTrips += 1;
    }
  }

  function recordRebirth() {
    const before = game.getData().Stats;
    const intervalStart = rebirthRecords.length ? rebirthRecords[rebirthRecords.length - 1].at : 0;
    const intervalMined = before.Mined - (rebirthRecords.length ? rebirthRecords[rebirthRecords.length - 1].mined : 0);
    const intervalSold = before.Sold - (rebirthRecords.length ? rebirthRecords[rebirthRecords.length - 1].sold : 0);
    rebirthRecords.push({
      rebirth: game.getData().Rebirths,
      pickaxePowerAfter: game.getData().PickaxePower,
      at: Math.round(now - start),
      intervalSeconds: Math.round(now - start - intervalStart),
      mined: before.Mined,
      sold: before.Sold,
      intervalMined,
      intervalSold,
      salesRevenue,
    });
  }

  game.enterMine("Mine");
  advance(WALK.mainEntry);

  function doLifecycle() {
    for (let i = 0; i < 40; i++) {
      const d = game.getData();
      const state = game.getState();
      const quest = state.Quest;
      const target = quest ? quest.Target : null;

      if (target === "SellPad" && oreCount(d.Ores) > 0) {
        sellTrip();
        continue;
      }

      if (d.PickaxePower >= Config.rebirthMinPower(d.Rebirths) && d.Coins >= Config.rebirthCost(d.Rebirths)) {
        const oldMine = currentMine;
        advance(oldMine === "Mine" ? WALK.mainExit : WALK.otherMineExit);
        game.exitMine();
        advance(WALK.rebirthPad + WALK.rebirthHold);
        game.markStation("Rebirth");
        if (!game.rebirth()) return null;
        recordRebirth();
        if (d.Rebirths >= targetRebirths) return "done";

        currentMine = mineForRebirth(d.Rebirths);
        advance(WALK.mineGate);
        if (!game.enterMine(currentMine)) return null;
        advance(currentMine === "Mine" ? WALK.mainEntry : WALK.deepEntry);
        if (options.openTreasures && currentMine !== "Mine") {
          advance(WALK.treasureTrip);
          game.openTreasure(currentMine);
        }
        lastIndex = -1;
        nextOreIndex = 0;
        return "rebirth";
      }

      const pick = nextPickaxe(d);
      if (pick && d.Coins >= pick.Cost) {
        game.markStation("Pickaxe");
        if (game.upgradePickaxe()) continue;
      }

      const bag = nextBag(d);
      const bagFull = oreCount(d.Ores) >= d.BagCapacity;
      const questBag = target === "BagPad";
      // Buy only the tutorial bag upgrade; later capacity upgrades compete with rebirth savings.
      if (bag && d.Coins >= bag.Cost && questBag) {
        game.markStation("Bag");
        if (game.upgradeBag()) {
          totalBagUpgrades += 1;
          continue;
        }
      }

      if (bagFull) {
        sellTrip();
        continue;
      }
      return null;
    }
    return null;
  }

  while (now - start < LIMIT_SECONDS && guard < 600000) {
    guard += 1;
    const action = doLifecycle();
    if (action === "done") break;
    if (action === "rebirth") continue;

    const blocks = game.getMineBlocks(currentMine);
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
      lastIndex = target.index;
    }

    advance(Config.coopMineCooldown(game.getData().RebirthShop.MiningSpeed || 0, coopOthers));
    const beforeMined = game.getData().Stats.Mined;
    const beforeOres = oreCount(game.getData().Ores);
    const ok = game.mineBlockAt(currentMine, target.index);
    if (ok) {
      recordMineStats(beforeMined);
      if (!target.alive) {
        nextOreIndex = (target.index + 1) % blocks.length;
        lastIndex = -1;
      }
      continue;
    }
    if (beforeOres >= game.getData().BagCapacity) {
      sellTrip();
    } else {
      advance(0.1);
    }
  }

  const data = game.getData();
  const weeklyGoals = data.WeeklyGoals || {};
  let weeklyCompleted = 0;
  let weeklyGoalCoins = 0;
  for (const goal of Config.WEEKLY_GOALS) {
    if (Math.floor(Number(weeklyGoals[goal.Id]) || 0) >= goal.Count) {
      weeklyCompleted += 1;
      weeklyGoalCoins += goal.Reward;
    }
  }
  const weeklyBonusClaimed = data.WeeklyGoalWeek > 0 && data.WeeklyBonusWeek === data.WeeklyGoalWeek;
  const rankIndex = Math.max(1, Math.min(Config.MINER_RANKS.length, Math.floor(Number(data.MinerRank) || 1)));
  let minerRankCoins = 0;
  for (let i = 1; i < rankIndex; i++) minerRankCoins += Config.MINER_RANKS[i].Reward || 0;
  let bossBaseCoins = 0;
  let bossOldBaseCoins = 0;
  for (const id of Object.keys(bossKillsByMine)) {
    bossBaseCoins += bossKillsByMine[id] * Config.bossReward(id);
    bossOldBaseCoins += bossKillsByMine[id] * Config.BOSS_ORE.Reward;
  }
  let bossMilestoneCoins = 0;
  for (const milestone of Config.BOSS_KILL_MILESTONES) {
    if ((data.BossKills || 0) >= milestone.Kills) bossMilestoneCoins += milestone.Reward;
  }
  return {
    seed,
    ok: data.Rebirths >= targetRebirths,
    seconds: Math.round(now - start),
    rebirths: rebirthRecords,
    minedByMine: totalMinedByMine,
    salesRevenue,
    sellTrips: totalSellTrips,
    bagUpgrades: totalBagUpgrades,
    finalRebirths: data.Rebirths,
    finalCoins: data.Coins,
    finalMined: data.Stats.Mined,
    coopOthers: coopOthers,
    finalBossKills: data.BossKills || 0,
    bossKillsByMine: bossKillsByMine,
    bossBaseCoins: bossBaseCoins,
    bossOldBaseCoins: bossOldBaseCoins,
    bossMilestoneCoins: bossMilestoneCoins,
    finalMinerRank: rankIndex,
    minerRankCoins: minerRankCoins,
    weeklyCompleted: weeklyCompleted,
    weeklyGoalCoins: weeklyGoalCoins,
    weeklyBonusClaimed: weeklyBonusClaimed,
  };
}

function percentile(values, p) {
  const sorted = values.slice().sort((a, b) => a - b);
  if (!sorted.length) return 0;
  return sorted[Math.min(sorted.length - 1, Math.max(0, Math.ceil(p * sorted.length) - 1))];
}

function summarize(values) {
  const sorted = values.slice().sort((a, b) => a - b);
  const avg = Math.round(sorted.reduce((sum, n) => sum + n, 0) / Math.max(1, sorted.length));
  return {
    average: avg,
    median: percentile(sorted, 0.5),
    p10: percentile(sorted, 0.1),
    p90: percentile(sorted, 0.9),
    min: sorted[0] || 0,
    max: sorted[sorted.length - 1] || 0,
  };
}

function main() {
  const TARGET_REBIRTHS = 10;
  const runs = [];
  for (let seed = 1; seed <= RUNS; seed++) runs.push(simulate(seed, TARGET_REBIRTHS));
  const successes = runs.filter((r) => r.ok).length;
  const treasureRuns = [];
  for (let seed = 1; seed <= RUNS; seed++) treasureRuns.push(simulate(seed, TARGET_REBIRTHS, { openTreasures: true }));
  const treasureSuccesses = treasureRuns.filter((r) => r.ok).length;
  const coopOneRuns = [];
  const coopTwoRuns = [];
  for (let seed = 1; seed <= RUNS; seed++) {
    coopOneRuns.push(simulate(seed, TARGET_REBIRTHS, { coopOthers: 1 }));
    coopTwoRuns.push(simulate(seed, TARGET_REBIRTHS, { coopOthers: 2 }));
  }
  function avg(list, pickFn) {
    return list.reduce((sum, item) => sum + pickFn(item), 0) / Math.max(1, list.length);
  }
  const soloAvgSeconds = avg(runs, (r) => r.seconds);
  const oneAvgSeconds = avg(coopOneRuns, (r) => r.seconds);
  const twoAvgSeconds = avg(coopTwoRuns, (r) => r.seconds);
  const soloAvgRevenue = avg(runs, (r) => r.salesRevenue);
  const twoAvgRevenue = avg(coopTwoRuns, (r) => r.salesRevenue);
  const coopRevenueGain = twoAvgRevenue / Math.max(1, soloAvgRevenue) - 1;
  const avgBossKills = avg(runs, (r) => r.finalBossKills);
  const avgBossBase = avg(runs, (r) => r.bossBaseCoins);
  const avgBossOldBase = avg(runs, (r) => r.bossOldBaseCoins);
  const avgBossMilestone = avg(runs, (r) => r.bossMilestoneCoins);
  const avgBossCoins = avgBossBase + avgBossMilestone;
  const bossIncomeShare = avgBossCoins / Math.max(1, soloAvgRevenue);
  const avgRank = avg(runs, (r) => r.finalMinerRank);
  const avgRankCoins = avg(runs, (r) => r.minerRankCoins);
  const avgWeeklyCompleted = avg(runs, (r) => r.weeklyCompleted);
  const avgWeeklyCoins = avg(runs, (r) => r.weeklyGoalCoins);
  const weeklyBonusRuns = runs.filter((r) => r.weeklyBonusClaimed).length;
  const recordsByRebirth = Array.from({ length: TARGET_REBIRTHS }, (_, i) => i + 1).map((rebirth) =>
    runs.map((r) => r.rebirths.find((entry) => entry.rebirth === rebirth)).filter(Boolean)
  );
  const frostEntryAndDiscovery = Config.MINE_FIRST_VISIT_REWARDS.Frost +
    Config.oreById("Sapphire").DiscoverReward + Config.oreById("StarStone").DiscoverReward;
  const sixthRebirthPreparationCost = Config.rebirthCost(5) +
    Config.PICKAXE_UPGRADES.filter((upgrade) => upgrade.Power > Config.rebirthMinPower(5))
      .reduce((sum, upgrade) => sum + upgrade.Cost, 0);
  const checks = [
    ["all seeded runs reach rebirth " + TARGET_REBIRTHS, successes === RUNS],
    ["all treasure-exploration runs reach rebirth " + TARGET_REBIRTHS, treasureSuccesses === RUNS],
    ["Frost entry plus first two ore discoveries cannot skip mining and selling for rebirth 6", frostEntryAndDiscovery < sixthRebirthPreparationCost],
    ["seed 1 is deterministic", JSON.stringify(simulate(1, TARGET_REBIRTHS)) === JSON.stringify(runs[0])],
    ["treasure run seed 1 is deterministic", JSON.stringify(simulate(1, TARGET_REBIRTHS, { openTreasures: true })) === JSON.stringify(treasureRuns[0])],
    ["rebirth timestamps increase", runs.every((r) => r.rebirths.length === TARGET_REBIRTHS && r.rebirths.every((entry, i, all) => i === 0 || all[i - 1].at < entry.at))],
    ["rebirth start power follows the configured curve", runs.every((r) => r.rebirths.every((entry) => entry.pickaxePowerAfter === Config.rebirthStartingPower(entry.rebirth)))],
    ["solo runs keep the coop bonus at zero", runs.every((r) => r.coopOthers === 0 && r.finalBossKills >= 0)],
    ["one-partner coop runs reach rebirth " + TARGET_REBIRTHS, coopOneRuns.every((r) => r.ok)],
    ["two-partner coop runs reach rebirth " + TARGET_REBIRTHS, coopTwoRuns.every((r) => r.ok)],
    ["one partner shortens the simulated run", oneAvgSeconds < soloAvgSeconds],
    ["two partners shorten the simulated run", twoAvgSeconds < soloAvgSeconds],
    ["coop caps keep the simulated revenue gain small", Math.abs(coopRevenueGain) < 0.40],
    ["coop luck cap holds for three or more partners", Config.coopBonus(2).LuckBonus === Config.COOP_LUCK_BONUS && Config.coopBonus(99).LuckBonus === Config.COOP_LUCK_BONUS && Config.coopMineCooldown(0, 2) === Config.coopMineCooldown(0, 99)],
    ["simulated boss kills exercise the scaled boss rewards", avgBossKills > 0 && avgBossBase > avgBossOldBase],
    ["boss rewards and milestones stay a small part of sale income", bossIncomeShare > 0 && bossIncomeShare < 0.25],
    ["miner rank rewards stay a small part of sale income", avgRankCoins > 0 && avgRankCoins / Math.max(1, soloAvgRevenue) < 0.05],
    ["weekly goal rewards stay a small part of sale income", avgWeeklyCoins > 0 && avgWeeklyCompleted >= 1 && avgWeeklyCoins / Math.max(1, soloAvgRevenue) < 0.05],
    ["weekly completion bonus is paid only after all weekly goals", runs.every((r) => r.weeklyBonusClaimed === (r.weeklyCompleted === Config.WEEKLY_GOALS.length))],
  ];

  console.log("Deep Mine progression simulation through " + TARGET_REBIRTHS + " rebirths (free-player, no optional treasure chests)");
  console.log("Movement values are rough estimates; actual Roblox Studio timing is still required.");
  console.log("Successful runs without optional treasures: " + successes + " / " + RUNS);
  console.log("Successful runs with all available optional treasures: " + treasureSuccesses + " / " + RUNS);
  console.log("Frost entry + first discoveries: " + frostEntryAndDiscovery + " / rebirth 6 preparation cost: " + sixthRebirthPreparationCost);
  for (let i = 0; i < recordsByRebirth.length; i++) {
    const records = recordsByRebirth[i];
    const times = records.map((entry) => entry.intervalSeconds);
    const summary = summarize(times);
    console.log("Rebirth " + (i + 1) + " interval: avg " + summary.average + "s, median " + summary.median +
      "s, p10/p90 " + summary.p10 + "/" + summary.p90 + "s");
  }
  const averageMine = {};
  for (const id of ["Mine", "Deep", "Lava", "Frost"]) {
    averageMine[id] = Math.round(runs.reduce((sum, r) => sum + r.minedByMine[id], 0) / RUNS);
  }
  console.log("Average mined by mine: " + JSON.stringify(averageMine));
  console.log("Average sale revenue: " + Math.round(runs.reduce((sum, r) => sum + r.salesRevenue, 0) / RUNS));
  console.log("Average sell trips: " + (runs.reduce((sum, r) => sum + r.sellTrips, 0) / RUNS).toFixed(1));
  const treasureIntervals = Array.from({ length: TARGET_REBIRTHS }, (_, i) => i + 1).map((rebirth) =>
    treasureRuns.map((r) => r.rebirths.find((entry) => entry.rebirth === rebirth)).filter(Boolean).map((entry) => entry.intervalSeconds)
  );
  console.log("Optional treasure strategy intervals (average / median): " + treasureIntervals.map((values, i) => {
    const summary = summarize(values);
    return "R" + (i + 1) + " " + summary.average + "/" + summary.median + "s";
  }).join(", "));
  const sample = runs[0];
  console.log("Seed 1 rebirth intervals: " + sample.rebirths.map((r) =>
    "R" + r.rebirth + " " + r.intervalSeconds + "s (" + r.intervalMined + " mined / " + r.intervalSold + " sold)"
  ).join(", "));
  console.log("Seed 1 mine totals: " + JSON.stringify(sample.minedByMine));
  console.log("Retention economy (" + RUNS + " runs): boss kills avg " + avgBossKills.toFixed(1) +
    ", boss base avg " + Math.round(avgBossBase) + " vs old fixed " + Math.round(avgBossOldBase) +
    ", milestones avg " + Math.round(avgBossMilestone) +
    ", boss share of sale revenue " + (bossIncomeShare * 100).toFixed(1) + "%");
  console.log("Miner rank avg " + avgRank.toFixed(1) + ", one-time rank coins avg " + Math.round(avgRankCoins) +
    " (" + ((avgRankCoins / Math.max(1, soloAvgRevenue)) * 100).toFixed(2) + "% of sale revenue)");
  console.log("Weekly goals completed avg " + avgWeeklyCompleted.toFixed(2) + "/" + Config.WEEKLY_GOALS.length +
    ", weekly coins avg " + Math.round(avgWeeklyCoins) + ", completion bonus claimed " + weeklyBonusRuns + "/" + RUNS);
  console.log("Coop simulation (" + RUNS + " runs each): solo avg " + Math.round(soloAvgSeconds) + "s, 1 partner avg " +
    Math.round(oneAvgSeconds) + "s, 2 partners avg " + Math.round(twoAvgSeconds) + "s, sale revenue " +
    (coopRevenueGain >= 0 ? "+" : "") + (coopRevenueGain * 100).toFixed(1) + "% with 2 partners");
  for (const [label, ok] of checks) {
    if (!ok) console.error("SIM CHECK FAILED: " + label);
  }
  console.log("Progression simulation checks: " + checks.length + " total, " + checks.filter((x) => !x[1]).length + " failed");
  process.exit(checks.every((x) => x[1]) ? 0 : 1);
}

if (require.main === module) main();
module.exports = { simulate, summarize, mineForRebirth };
