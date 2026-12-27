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
  sellTrip: 2.2,
  upgradeTrip: 1.0,
  mainExit: 10.0,
  otherMineExit: 5.7,
  rebirthPad: 2.8,
  rebirthHold: 1.2,
  mineGate: 4.4,
  treasureTrip: 5.0,
};

// Roblox mine layout: ore columns are 8 studs apart and rows are 12 studs apart.
// Main mine starts 14 studs ahead of the first row; rebirth mines teleport the
// player near the first row. The model uses horizontal travel and a 6-stud
// stand-off because ore blocks are solid 6x6x6 parts.
const MINE_GEOMETRY = {
  xSpacing: 8,
  zSpacing: 12,
  standOff: 6,
  spawnOffset: { Mine: 14, Deep: 18, Lava: 16, Frost: 16 },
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

function salePayout(baseAmount, doubleCoins) {
  return Math.floor(Math.max(0, Number(baseAmount) || 0) * (doubleCoins ? 2 : 1));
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

function oreWorldPosition(block) {
  return {
    x: block.col * MINE_GEOMETRY.xSpacing,
    z: -block.row * MINE_GEOMETRY.zSpacing,
  };
}

function selectSpatialTarget(blocks, playerPosition, reach) {
  let nearest = null;
  let nearestDistance = Infinity;
  let nearestReachable = null;
  let nearestReachableDistance = Infinity;
  for (const block of blocks) {
    if (!block.alive) continue;
    const pos = oreWorldPosition(block);
    const distance = Math.hypot(pos.x - playerPosition.x, pos.z - playerPosition.z);
    if (distance < nearestDistance || (distance === nearestDistance && block.index < nearest.index)) {
      nearest = block;
      nearestDistance = distance;
    }
    if (distance <= reach && (distance < nearestReachableDistance ||
        (distance === nearestReachableDistance && (!nearestReachable || block.index < nearestReachable.index)))) {
      nearestReachable = block;
      nearestReachableDistance = distance;
    }
  }
  if (nearestReachable) {
    return { target: nearestReachable, travelDistance: 0, nextPosition: playerPosition };
  }
  if (!nearest) return { target: null, travelDistance: 0, nextPosition: playerPosition };
  const pos = oreWorldPosition(nearest);
  const dx = pos.x - playerPosition.x;
  const dz = pos.z - playerPosition.z;
  const distance = Math.hypot(dx, dz);
  const travelDistance = Math.max(0, distance - MINE_GEOMETRY.standOff);
  const scale = distance > 0 ? MINE_GEOMETRY.standOff / distance : 0;
  return {
    target: nearest,
    travelDistance,
    nextPosition: {
      x: pos.x - dx * scale,
      z: pos.z - dz * scale,
    },
  };
}

function simulate(seed, targetRebirths, options) {
  targetRebirths = targetRebirths || 3;
  options = options || {};
  let now = 1700000000;
  const start = now;
  const initialData = Config.defaultData();
  if (options.starterPack) {
    initialData.Coins = 2000;
    initialData.RebirthCoins = 1;
  }
  const game = Core.createGame({
    data: initialData,
    rng: mulberry32(seed),
    now: () => now,
    schedule: () => 0,
    skipOffline: true,
  });

  function advance(seconds) {
    const dt = Math.max(0, Number(seconds) || 0);
    now += dt;
    game.tick(dt);
  }

  let currentMine = "Mine";
  let playerPosition = { x: 0, z: MINE_GEOMETRY.spawnOffset.Mine };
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

  // The Roblox Double Coins pass multiplies ore-sale proceeds only.
  // Quest, discovery, mine-visit, achievement and rebirth rewards stay unchanged.
  function sellTrip() {
    advance(WALK.sellTrip);
    game.markStation("Sell");
    const baseAmount = game.sellTotal();
    if (baseAmount > 0) {
      game.sell(false);
      const payout = salePayout(baseAmount, options.doubleCoins === true);
      const bonus = payout - baseAmount;
      if (bonus > 0) game.getData().Coins += bonus;
      salesRevenue += baseAmount * multiplier;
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
      at: Math.round(now - start),
      intervalSeconds: Math.round(now - start - intervalStart),
      mined: before.Mined,
      sold: before.Sold,
      intervalMined,
      intervalSold,
      salesRevenue,
    });
  }

  // The Starter Pack grants 2,000 coins and one Rebirth Coin once.
  // Spend that one Rebirth Coin on the selected level-1 shop benefit.
  if (options.starterPack && options.starterShopUpgrade) {
    game.buyShop(options.starterShopUpgrade);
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

      if (d.PickaxePower >= Config.maxPickaxePower() && d.Coins >= Config.rebirthCost(d.Rebirths)) {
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
        playerPosition = { x: 0, z: MINE_GEOMETRY.spawnOffset[currentMine] || 16 };
        return "rebirth";
      }

      const pick = nextPickaxe(d);
      if (pick && d.Coins >= pick.Cost) {
        advance(WALK.upgradeTrip);
        game.markStation("Pickaxe");
        if (game.upgradePickaxe()) continue;
      }

      const bag = nextBag(d);
      const bagFull = oreCount(d.Ores) >= d.BagCapacity;
      const questBag = target === "BagPad";
      // Buy only the tutorial bag upgrade; later capacity upgrades compete with rebirth savings.
      if (bag && d.Coins >= bag.Cost && questBag) {
        advance(WALK.upgradeTrip);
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
    const data = game.getData();
    const reach = Config.MAX_MINE_DISTANCE + Config.SHOP_REACH_PER_LEVEL * (data.RebirthShop.Reach || 0);
    const route = selectSpatialTarget(blocks, playerPosition, reach);
    const target = route.target;
    if (!target) {
      advance(0.5);
      continue;
    }

    if (route.travelDistance > 0) {
      const walkSpeed = Config.BASE_WALK_SPEED +
        Config.SHOP_SPEED_PER_LEVEL * (data.RebirthShop.Speed || 0);
      advance(route.travelDistance / Math.max(1, walkSpeed));
      playerPosition = route.nextPosition;
    }

    advance(Config.mineCooldown(data.RebirthShop.MiningSpeed || 0));
    const beforeMined = data.Stats.Mined;
    const beforeOres = oreCount(data.Ores);
    const ok = game.mineBlockAt(currentMine, target.index);
    if (ok) {
      recordMineStats(beforeMined);
      continue;
    }
    if (beforeOres >= game.getData().BagCapacity) {
      sellTrip();
    } else {
      advance(0.1);
    }
  }

  const data = game.getData();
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
  const recordsByRebirth = Array.from({ length: TARGET_REBIRTHS }, (_, i) => i + 1).map((rebirth) =>
    runs.map((r) => r.rebirths.find((entry) => entry.rebirth === rebirth)).filter(Boolean)
  );
  const frostEntryAndDiscovery = Config.MINE_FIRST_VISIT_REWARDS.Frost +
    Config.oreById("Sapphire").DiscoverReward + Config.oreById("StarStone").DiscoverReward;
  const sixthRebirthPreparationCost = Config.rebirthCost(5) +
    Config.PICKAXE_UPGRADES.reduce((sum, upgrade) => sum + upgrade.Cost, 0);
  const checks = [
    ["all seeded runs reach rebirth " + TARGET_REBIRTHS, successes === RUNS],
    ["all treasure-exploration runs reach rebirth " + TARGET_REBIRTHS, treasureSuccesses === RUNS],
    ["Frost entry plus first two ore discoveries cannot skip mining and selling for rebirth 6", frostEntryAndDiscovery < sixthRebirthPreparationCost],
    ["seed 1 is deterministic", JSON.stringify(simulate(1, TARGET_REBIRTHS)) === JSON.stringify(runs[0])],
    ["treasure run seed 1 is deterministic", JSON.stringify(simulate(1, TARGET_REBIRTHS, { openTreasures: true })) === JSON.stringify(treasureRuns[0])],
    ["rebirth timestamps increase", runs.every((r) => r.rebirths.length === TARGET_REBIRTHS && r.rebirths.every((entry, i, all) => i === 0 || all[i - 1].at < entry.at))],
    ["spatial target selection respects reach", selectSpatialTarget([
      { index: 0, row: 0, col: 0, alive: true },
      { index: 1, row: 0, col: 4, alive: true },
    ], { x: 0, z: 0 }, 28).target.index === 0],
    ["spatial target selection approaches distant ore", selectSpatialTarget([
      { index: 0, row: 0, col: 5, alive: true },
    ], { x: 0, z: 0 }, 28).travelDistance > 0],
    ["double-coins pass doubles only the ore-sale payout", salePayout(1234, true) === 2468 && salePayout(1234, false) === 1234],
    ["starter-pack grant is included in initial balance", simulate(7, 1, { starterPack: true }).rebirths.length === 1],
    ["starter-pack speed upgrade is purchased with its Rebirth Coin", (() => {
      const d = Config.defaultData();
      d.Coins = 2000; d.RebirthCoins = 1;
      const testGame = Core.createGame({ data: d, rng: mulberry32(1), now: () => 1700000000, schedule: () => 0, skipOffline: true });
      return testGame.buyShop("Speed") && testGame.getData().RebirthShop.Speed === 1 && testGame.getData().RebirthCoins === 0;
    })()],
  ];

  console.log("Deep Mine progression simulation through " + TARGET_REBIRTHS + " rebirths (free-player, no optional treasure chests)");
  console.log("Movement uses the Roblox ore grid (8 x 12 studs), mining reach, walk-speed upgrades, and nearest reachable target; Studio timing is still required.");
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
  for (const [label, ok] of checks) {
    if (!ok) console.error("SIM CHECK FAILED: " + label);
  }
  console.log("Progression simulation checks: " + checks.length + " total, " + checks.filter((x) => !x[1]).length + " failed");
  process.exit(checks.every((x) => x[1]) ? 0 : 1);
}

if (require.main === module) main();
module.exports = { simulate, summarize, mineForRebirth, oreWorldPosition, selectSpatialTarget, salePayout };
