// Node checks for the browser preview logic (web/config.js + web/core.js).
const assert = require("assert");
const Config = require("../web/config.js");
const Core = require("../web/core.js");
global.window = { DeepMineConfig: Config, DeepMineCore: Core };
const Ui = require("../web/ui.js");

let passed = 0;
function check(cond, label) {
  assert.ok(cond, label);
  passed += 1;
}
function eq(actual, expected, label) {
  assert.strictEqual(actual, expected, label + " (expected " + expected + ", got " + actual + ")");
  passed += 1;
}

// --- config parity ---------------------------------------------------
eq(Config.ORES.length, 12, "12 ores");
eq(Config.ACHIEVEMENTS.length, 11, "11 achievements");
eq(Config.REBIRTH_SHOP.length, 9, "9 shop items");
eq(Config.MINE_GOAL_AREAS.length, 3, "3 mine goal areas");
eq(Config.DAILY_GOALS.length, 4, "4 daily goals");
eq(Config.defaultData().BagCapacity, 30, "default bag capacity");
eq(Config.defaultData().PickaxePower, 1, "default power");
eq(Config.stackValue(Config.oreById("Gold"), 2, 1), 110, "gold stack value");
eq(Config.maxPickaxePower(), 23, "max pickaxe power");
eq(Config.rebirthStartingPower(0), 1, "new player starting power");
eq(Config.rebirthStartingPower(1), 2, "first rebirth starting power");
eq(Config.rebirthStartingPower(3), 3, "third rebirth starting power");
eq(Config.rebirthStartingPower(5), 5, "fifth rebirth starting power");
eq(Config.rebirthCost(0), 22500, "rebirth cost 0");
eq(Config.rebirthCost(2), 67500, "rebirth cost 2");
eq(Config.mineCooldown(0), 0.3, "cooldown level 0");
eq(Config.mineCooldown(5), 0.15, "cooldown min");
eq(Config.autoMineInterval(1), 3, "auto mine interval 1");
eq(Config.autoMineInterval(2), 2, "auto mine interval 2");
eq(Config.autoMineInterval(3), 1, "auto mine interval 3");
eq(Config.shopEffectText("AutoMine", 1), "3초마다 주변 광물을 자동으로 캡니다", "auto mine effect text");
eq(Config.shopEffectText("MiningSpeed", 1), "채굴 간격 0.27초", "mining speed effect text");
eq(Config.shopEffectText("OfflineGain", 1), "오프라인 보상 +20%", "offline effect text");
  eq(Config.dailyReward(1, 0), 100, "daily reward day 1");
  eq(Config.dailyReward(7, 2), 600, "daily reward cap + rebirth bonus");
  eq(Config.DAILY_WEEK_BONUS, 500, "daily week bonus constant");
  eq(Config.dailyWeekBonus(6), 0, "no week bonus on day 6");
  eq(Config.dailyWeekBonus(7), 500, "week bonus on day 7");
  eq(Config.dailyWeekBonus(14), 500, "week bonus on day 14");
  eq(Config.dailyWeekBonus(8), 0, "no week bonus on day 8");
const off = Config.offlineReward(600, 0, 0);
eq(off.coins, 20, "offline 10 min coins");
eq(Config.offlineReward(100, 0, 0).coins, 0, "offline below 5 min gives nothing");
eq(Config.PICKAXE_UPGRADES[0].Cost, 450, "web first pickaxe cost");
eq(Config.PICKAXE_UPGRADES[1].Cost, 1350, "web second pickaxe cost");
eq(Config.BAG_UPGRADES[0].Cost, 80, "web first bag cost");
eq(Config.BAG_UPGRADES[1].Cost, 240, "web second bag cost");
eq(Config.QUESTS.map((q) => q.Reward).join(","), "100,150,300,450,2500", "web guide quest rewards");
eq(Config.oreTrait(Config.oreById("Stone")), "Plain", "web plain ore trait");
eq(Config.oreTrait(Config.oreById("Crystal")), "Gem", "web gem ore trait");
eq(Config.oreTrait(Config.oreById("Magma")), "Volatile", "web volatile ore trait");
eq(Config.oreTrait(null), "Plain", "web missing ore defaults to plain");
eq(Config.GEM_WEAK_POINT_RATIO, 0.5, "web gem weak point ratio");
eq(Config.GEM_WEAK_POINT_DURATION, 6, "web gem weak point duration");
eq(Config.GEM_WEAK_POINT_MULTIPLIER, 2, "web gem weak point multiplier");
eq(Config.explorationPuzzle("Deep").Type, "Sequence", "web deep puzzle type");
eq(Config.explorationPuzzle("Lava").Type, "Valves", "web lava puzzle type");
eq(Config.explorationPuzzle("Lava").Window, 8, "web lava puzzle window");
eq(Config.explorationPuzzle("Frost").Type, "Simultaneous", "web frost puzzle type");
eq(Config.explorationPuzzle("Frost").Window, 15, "web frost puzzle window");
eq(Config.explorationPuzzle("Main"), null, "web main has no exploration puzzle");
eq(Config.explorationFirstFind("Deep"), 600, "web deep first find reward");
eq(Config.explorationFirstFind("Lava"), 2500, "web lava first find reward");
eq(Config.explorationFirstFind("Frost"), 10000, "web frost first find reward");
eq(Config.explorationFirstFind("Main"), 0, "web main has no first find reward");
eq(Config.offlineReward(3600, 1, 0).coins, 375, "web offline 1 hour scales with rebirth value");
eq(Config.offlineReward(10 * 3600, 2, 0).coins, 2880, "web offline cap scales with rebirth value");
const allPetSet = {};
for (const pet of Config.PETS) allPetSet[pet.Id] = 1;
eq(Config.petSetComplete(allPetSet), true, "web complete pet set");
eq(Config.petSetComplete({}), false, "web empty pet set");
allPetSet.Mole = 0;
eq(Config.petSetComplete(allPetSet), false, "web zero-level pet breaks pet set");
eq(Object.keys(Config.defaultData().ExplorationFinds).length, 0, "web default exploration finds empty");
eq(Config.dayNumber(1800000000), Math.floor((1800000000 + 9 * 3600) / 86400), "day number offset");

// --- seeded rng ------------------------------------------------------
function seeded(seed) {
  let s = seed >>> 0;
  return function () {
    s = (s + 0x6d2b79f5) >>> 0;
    let t = s;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function newGame(extra) {
  const clock = { t: 1800000000 };
  const messages = [];
  const schedule = [];
  const game = Core.createGame(Object.assign({
    now: () => clock.t,
    rng: seeded(7),
    schedule: (fn) => { schedule.push(fn); },
    skipOffline: true,
    hooks: { onNotify: (msg) => messages.push(msg) },
  }, extra || {}));
  return { game, clock, messages, schedule, data: game.getData() };
}

// --- world generation ------------------------------------------------
{
  const { game } = newGame();
  eq(game.getMineBlocks("Mine").length, 56, "normal mine 8x7 blocks");
  eq(game.getMineBlocks("Deep").length, 30, "deep mine 6x5 blocks");
  eq(game.getMineBlocks("Lava").length, 20, "lava mine 4x5 blocks");
  eq(game.getMineBlocks("Frost").length, 20, "frost mine 4x5 blocks");
  for (const b of game.getMineBlocks("Mine")) {
    const ore = Config.oreById(b.oreId);
    check(ore && ore.Depth <= 3, "normal mine ore depth");
  }
  for (const b of game.getMineBlocks("Deep")) {
    const ore = Config.oreById(b.oreId);
    check(["Obsidian", "Ruby", "Diamond"].includes(b.oreId), "deep mine ore pool: " + b.oreId);
  }
  for (const b of game.getMineBlocks("Lava")) {
    check(["Magma", "Prism"].includes(b.oreId), "lava mine ore pool: " + b.oreId);
  }
  for (const b of game.getMineBlocks("Frost")) {
    check(["Sapphire", "StarStone"].includes(b.oreId), "frost mine ore pool: " + b.oreId);
  }
  check(ore0(game) === true, "ore lookup");
}
function ore0(game) {
  return Config.oreById(game.getMineBlocks("Mine")[0].oreId) != null;
}

// --- in-mine quick actions --------------------------------------------
{
  const { game, data } = newGame();
  check(game.enterMine("Mine"), "enter mine for quick actions");
  data.Ores = { Stone: 3 };
  const beforeSell = data.Coins;
  eq(game.goToStation("Sell"), null, "mine sell does not request a lobby pad");
  eq(data.Ores.Stone, undefined, "mine sell empties the bag");
  check(data.Coins > beforeSell, "mine sell adds coins");
  eq(game.getInMine(), "Mine", "selling keeps the player in the mine");
  data.Coins = Config.PICKAXE_UPGRADES[0].Cost;
  eq(game.goToStation("Pickaxe"), null, "mine pickaxe action runs in place");
  eq(data.PickaxePower, 2, "mine quick action upgrades pickaxe");
  data.Coins = Config.BAG_UPGRADES[0].Cost;
  eq(game.goToStation("Bag"), null, "mine bag action runs in place");
  eq(data.BagCapacity, 50, "mine quick action upgrades bag");
  game.exitMine();
  eq(game.goToStation("Sell"), "sell", "lobby sell still travels to its pad");
  eq(game.getInMine(), null, "lobby action stays outside the mine");
  eq(game.goToStation("Pickaxe"), "pickaxe", "lobby pickaxe still travels");
  eq(game.goToStation("Bag"), "bag", "lobby bag still travels");
}

// --- mining, cooldown, respawn, quest, goals -------------------------
{
  const { game, clock, messages, data } = newGame();
  check(game.markStation("Sell"), "pad marks station used");
  check(!game.markStation("Sell"), "station flag stays used");
  eq(game.goToStation("Sell"), "sell", "lobby sell returns pad key");
  eq(game.getInMine(), null, "lobby action remains outside the mine");
  eq(game.goToStation("Pickaxe"), "pickaxe", "lobby pickaxe returns pad key");
  eq(game.goToStation("Bag"), "bag", "lobby bag returns pad key");
  eq(game.goToStation("Admin"), null, "unknown travel target is rejected");

  // locked deep mine before rebirth
  check(!game.enterMine("Deep"), "deep mine locked at 0 rebirths");
  eq(messages[messages.length - 1], "심층 광산은 환생 1회 후에 열립니다.", "locked mine message");

  check(game.enterMine("Mine"), "enter normal mine");
  eq(messages[messages.length - 1], "일반 광산에 들어왔습니다.", "entered normal mine");

  const blocks = game.getMineBlocks("Mine");
  const first = blocks[0];
  first.oreId = "Stone";
  first.health = 3;
  first.maxHealth = 3;

  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "first hit");
  eq(first.health, 2, "stone health after one hit");
  check(!game.mineBlockAt("Mine", 0), "cooldown blocks instant second hit");
  clock.t += 0.31;
  check(game.mineBlockAt("Mine", 0), "second hit after cooldown");
  clock.t += 0.31;
  const coinsBefore = data.Coins;
  check(game.mineBlockAt("Mine", 0), "third hit breaks stone");
  check(!first.alive, "broken block is gone");
  eq(data.Ores.Stone, 1, "stone goes into bag");
  eq(data.Stats.Mined, 1, "mined stat");
  check(data.Discoveries.Stone === true, "stone discovery recorded");
  eq(data.Coins, coinsBefore + 10 + 20, "discovery reward + first mine achievement");
  eq(data.QuestProgress, 1, "quest mine progress");
  eq(data.DailyGoals.DailyMine, 1, "daily mine goal progress");
  check(messages.some((m) => m.includes("도감 등록! 돌 (+10 코인)")), "discovery message");
  check(messages.some((m) => m.includes("업적 달성! 첫 채굴 (+20 코인)")), "first mine achievement message");

  // respawn after 8 seconds
  clock.t += 8.1;
  check(game.tick(0.01), "tick respawns the block");
  check(first.alive, "block respawns alive");
  eq(first.health, Config.oreById(first.oreId).Health, "respawned block has its new ore type's full health");

  // two more stones finish the mining quest and sync the tutorial
  for (let i = 0; i < 2; i++) {
    const b = blocks[1 + i];
    b.oreId = "Stone";
    b.health = 1;
    clock.t += 0.31;
    check(game.mineBlockAt("Mine", 1 + i), "break extra stone");
  }
  eq(data.QuestStep, 2, "quest step advances");
  eq(data.TutorialStep, 1, "tutorial follows quest step");
  check(messages.some((m) => m.includes("목표 완료! 광물 3개 캐기 (+100 코인)")), "quest complete message");

  // sell from quick button (station already marked used)
  clock.t += 0.31;
  check(game.sell(false), "sell bag");
  eq(data.Ores.Stone, undefined, "bag cleared after sell");
  eq(data.Stats.Sold, 3, "sold stat");
  eq(data.QuestStep, 3, "sell quest complete");
  eq(data.TutorialStep, 2, "tutorial step after sell quest");
  eq(data.DailyGoals.DailySell, 3, "daily sell progress");

  // upgrade pickaxe and bag
  data.Coins = 450;
  check(game.upgradePickaxe(), "buy pickaxe upgrade");
  eq(data.PickaxePower, 2, "pickaxe power 2");
  eq(data.Coins, 450 - 450 + 100 + 300, "pickaxe cost, daily upgrade reward, quest reward");
  eq(data.QuestStep, 4, "pickaxe quest complete");
  check(game.upgradeBag(), "buy bag upgrade");
  eq(data.BagCapacity, 50, "bag capacity 50");
  eq(data.QuestStep, 5, "bag quest complete");
  eq(data.TutorialStep, 4, "tutorial step rebirth");

  // shop item and achievement Shop1
  data.RebirthCoins = 20;
  const coinsBeforeShop = data.Coins;
  check(game.buyShop("Speed"), "buy speed level 1");
  eq(data.RebirthShop.Speed, 1, "speed level 1");
  eq(data.RebirthCoins, 19, "shop cost 1");
  eq(data.Coins, coinsBeforeShop + 100, "shop achievement reward");
  check(messages.some((m) => m.includes("환생 상점 강화 완료! 걷는 속도 +2")), "shop message");
  check(messages.some((m) => m.includes("업적 달성! 상점 단골 (+100 코인)")), "shop achievement message");

  // rebirth: requires max pickaxe
  data.PickaxePower = 7;
  data.Coins = 99999;
  check(!game.rebirth(), "rebirth blocked below required pickaxe tier");
  check(messages[messages.length - 1].includes("곡괭이 5단계(공격력 8)"), "rebirth blocked message");

  data.PickaxePower = 8;
  data.Coins = Config.rebirthCost(0);
  data.Ores = { Stone: 2 };
  const rebCoinsBefore = data.RebirthCoins;
  check(game.rebirth(), "rebirth succeeds");
  eq(data.Rebirths, 1, "rebirth count 1");
  eq(data.RebirthCoins, rebCoinsBefore + 1, "rebirth coin reward");
  eq(data.PickaxePower, 2, "first rebirth starts at pickaxe power 2");
  eq(data.BagCapacity, 30, "bag reset");
  eq(Object.keys(data.Ores).length, 0, "bag cleared on rebirth");
  eq(data.QuestStep, 6, "all guide quests done");
  eq(data.TutorialStep, -1, "tutorial ends after guide quests");
  check(data.Coins >= 2500, "rebirth quest reward added");
  check(messages.some((m) => m.includes("환생 완료! 1회차 · 광물 가치 +25% · 환생 코인 +1")), "rebirth message");
  check(messages.some((m) => m.includes("새 광산 열림: 심층 광산! 로비의 입장 발판에서 들어가 보세요.")), "first rebirth unlock message");
  check(messages.some((m) => m.includes("모든 목표 완료!")), "all quests done message");
  const qi = game.questInfo();
  eq(qi.Label, "반복 목표 1 / 6", "repeat quest label");
  eq(qi.Text, "광물 10개 캐기", "repeat quest text");
  eq(game.valueMultiplier(), 1.25, "rebirth value multiplier");

  // deep mine, first visit, treasure, mine goal
  check(game.enterMine("Deep"), "enter deep mine after rebirth");
  check(messages[messages.length - 1].includes("첫 방문 보상! +500 코인"), "deep first visit reward");
  const deepCoins = data.Coins;
  check(game.openTreasure("Deep"), "open deep treasure");
  eq(data.Coins, deepCoins + 800, "treasure reward");
  check(!game.openTreasure("Deep"), "treasure opens once");
  eq(messages[messages.length - 1], "이미 열어 본 보물상자입니다.", "treasure already open message");

  const deepBlocks = game.getMineBlocks("Deep");
  for (let i = 0; i < 5; i++) {
    const b = deepBlocks[i];
    b.oreId = "Ruby";
    b.health = 1;
    b.alive = true;
    clock.t += 0.31;
    check(game.mineBlockAt("Deep", i), "mine deep ruby " + i);
  }
  eq(data.MineGoals.DeepRuby, 5, "deep mine goal complete");
  check(messages.some((m) => m.includes("광산 목표 완료! 심층 광산: 루비 5개 캐기 (+3000 코인)")), "mine goal message");

  // daily reward and streak
  data.LastDaily = 0;
  data.DayStreak = 0;
  eq(game.getState().DailyAvailable, true, "daily reward is available before claiming");
  const coinsDaily = data.Coins;
  check(game.claimDaily(), "claim daily reward");
  eq(game.getState().DailyAvailable, false, "daily reward is unavailable after claiming");
  eq(data.DailyStreak, 1, "daily streak 1");
  eq(data.Coins, coinsDaily + 200, "daily reward coins day 1 with 1 rebirth (100 + 100 rebirth bonus)");
  check(!game.claimDaily(), "daily reward once per day");
  eq(messages[messages.length - 1], "오늘의 일일 보상은 이미 받았습니다. 내일 다시 받아 주세요.", "daily already claimed message");

  // daily streak preview, week bonus and join reminder
  {
    const todayNow = Config.dayNumber(Math.floor(clock.t));
    data.LastDaily = todayNow - 1;
    data.DailyStreak = 1;
    data.Rebirths = 0;
    const coinsBefore = data.Coins;
    check(game.claimDaily(), "claim day 2 daily reward");
    eq(data.DailyStreak, 2, "day 2 streak");
    eq(data.Coins, coinsBefore + 150, "day 2 reward coins");
    eq(messages[messages.length - 1], "일일 보상! 2일 연속 +150 코인\n내일 다시 오면 3일 연속 +200 코인", "day 2 claim toast includes tomorrow preview");
  }
  {
    const todayNow = Config.dayNumber(Math.floor(clock.t));
    data.LastDaily = todayNow - 1;
    data.DailyStreak = 6;
    data.Rebirths = 0;
    const coinsBefore = data.Coins;
    check(game.claimDaily(), "claim day 7 daily reward");
    eq(data.DailyStreak, 7, "week streak reaches day 7");
    eq(data.Coins, coinsBefore + 400 + 500, "day 7 reward coins include week bonus");
    eq(messages[messages.length - 1], "일일 보상! 7일 연속 +400 코인\n7일 연속 달성 보너스 +500 코인\n내일 다시 오면 8일 연속 +400 코인", "day 7 claim toast includes week bonus and tomorrow preview");
  }
  {
    const todayNow = Config.dayNumber(Math.floor(clock.t));
    const clock2 = { t: clock.t };
    const scheduled2 = [];
    const messages2 = [];
    Core.createGame({
      now: () => clock2.t,
      rng: seeded(9),
      schedule: (fn, ms) => scheduled2.push({ fn, ms }),
      data: { LastSeen: clock2.t - 60, LastDaily: todayNow - 1, DailyStreak: 2 },
      hooks: { onNotify: (m) => messages2.push(m) },
    });
    eq(scheduled2.length, 1, "streak reminder scheduled on join");
    eq(scheduled2[0].ms, 6200, "streak reminder delay");
    scheduled2[0].fn();
    eq(messages2[0], "3일 연속 출석 중! 오늘 일일 보상 +200 코인", "Korean streak reminder text");
  }
  {
    const todayNow = Config.dayNumber(Math.floor(clock.t));
    const clock2 = { t: clock.t };
    const scheduled2 = [];
    const messages2 = [];
    Core.createGame({
      now: () => clock2.t,
      rng: seeded(11),
      schedule: (fn, ms) => scheduled2.push({ fn, ms }),
      data: { Language: "en", LastSeen: clock2.t - 60, LastDaily: todayNow - 1, DailyStreak: 6 },
      hooks: { onNotify: (m) => messages2.push(m) },
    });
    eq(scheduled2.length, 1, "English streak reminder scheduled on join");
    scheduled2[0].fn();
    eq(messages2[0], "7-day streak! Claim today's daily reward: +400 coins\n7-day streak bonus +500 coins", "English streak reminder includes week bonus");
  }

  // daily goal resets on a new day
  data.DailyGoalDay = Config.dayNumber(Math.floor(clock.t)) - 1;
  data.DailyGoals = { DailyMine: 10 };
  game.getState();
  eq(data.DailyGoalDay, Config.dayNumber(Math.floor(clock.t)), "daily goal day updated");
  eq(Object.keys(data.DailyGoals).length, 0, "daily goals reset on new day");
}

// --- auto mine and auto sell ----------------------------------------
{
  const { game, clock, data, messages } = newGame();
  game.enterMine("Mine");
  const block = game.getMineBlocks("Mine")[0];
  block.oreId = "Stone";
  block.health = 1;
  data.RebirthShop.AutoMine = 1;
  clock.t += 3.05;
  check(game.tick(3.0), "auto mine tick acts");
  check(!block.alive, "auto mine breaks nearest ore");
  eq(data.Ores.Stone, 1, "auto mine adds ore to bag");

  // auto sell when bag is full
  data.BagCapacity = 10;
  data.RebirthShop.AutoSell = 1;
  data.Ores = { Stone: 10 };
  const soldBefore = data.Stats.Sold;
  clock.t += 0.5;
  check(game.sell(true), "auto sell sells full bag");
  eq(data.Stats.Sold, soldBefore + 10, "auto sell counts sold ores");
  check(messages.some((m) => m.includes("가방이 가득 차서 자동 판매!") || m.includes("판매 완료!")), "sell message");
}

// --- bag full blocks mining without auto sell ------------------------
{
  const { game, clock, data, messages } = newGame();
  game.enterMine("Mine");
  data.BagCapacity = 30;
  data.Ores = { Stone: 30 };
  const b = game.getMineBlocks("Mine")[0];
  b.oreId = "Stone";
  b.health = 3;
  clock.t += 1;
  check(!game.mineBlockAt("Mine", 0), "full bag blocks mining");
  eq(messages[messages.length - 1], "가방이 가득 찼습니다. 판매소에서 광물을 판매해 주세요.", "full bag message");
}

// --- daily goal upgrade and collection -------------------------------
{
  const { game, clock, data, messages } = newGame();
  game.enterMine("Mine");
  data.Coins = 1000;
  game.upgradePickaxe();
  eq(data.DailyGoals.DailyUpgrade, 1, "daily upgrade goal from pickaxe");
  check(messages.some((m) => m.includes("일일 목표 완료! 곡괭이 또는 가방 1회 강화 (+100 코인)")), "daily goal message");

  // collection progress counts discoveries
  const blocks = game.getMineBlocks("Mine");
  blocks.forEach((b, i) => {
    b.oreId = "Stone";
    b.health = 1;
    if (i < 12) {
      clock.t += 0.31;
      game.mineBlockAt("Mine", i);
    }
  });
  const ach = Config.ACHIEVEMENTS.find((a) => a.Id === "AllOres");
  eq(Config.achievementProgress(data, ach), 1, "collection counts discovered ores");
}

// --- offline reward and save sanitize --------------------------------
{
  const clock = { t: 1800000000 };
  const scheduled = [];
  const messages = [];
  const game = Core.createGame({
    now: () => clock.t,
    rng: seeded(3),
    schedule: (fn, ms) => scheduled.push({ fn, ms }),
    data: { LastSeen: clock.t - 600, RebirthShop: { OfflineGain: 1 } },
    hooks: { onNotify: (m) => messages.push(m) },
  });
  eq(game.getData().Coins, 24, "offline 10 min with offline gain 1 (+20%)");
  eq(scheduled.length, 1, "offline toast scheduled");
  eq(scheduled[0].ms, 3400, "offline toast delay");
  scheduled[0].fn();
  eq(messages[0], "오프라인 보상! 10분 동안 +24 코인", "offline toast text");
}

{
  const { data, game } = newGame({ data: { Coins: "bad", BagCapacity: 9999999, Ores: { Stone: 2, Fake: 5 }, QuestStep: 99, TutorialStep: 1 } });
  eq(data.Coins, 0, "bad coins replaced");
  eq(data.BagCapacity, 100000, "bag capacity clamped");
  eq(data.Ores.Stone, 2, "valid ore kept");
  eq(data.Ores.Fake, undefined, "unknown ore removed");
  eq(data.QuestStep, 6, "quest step clamped");
  eq(data.TutorialStep, -1, "tutorial synced after guide quests");
  const saved = game.exportSave();
  eq(saved.LastSeen, 1800000000, "save updates LastSeen");
  check(saved !== data, "save returns a snapshot");
}

// --- language support (Korean default, English option) --------------
{
  eq(Config.normalizeLanguage("en"), "en", "normalizeLanguage en");
  eq(Config.normalizeLanguage("ko"), "ko", "normalizeLanguage ko");
  eq(Config.normalizeLanguage("fr"), "ko", "normalizeLanguage unknown falls back to ko");
  eq(Config.normalizeLanguage(undefined), "ko", "normalizeLanguage missing falls back to ko");
  eq(Config.defaultData().Language, "ko", "default language ko");
  eq(Core.sanitize({ Language: "en" }, Config).Language, "en", "sanitize keeps en");
  eq(Core.sanitize({ Language: "xx" }, Config).Language, "ko", "sanitize replaces unknown language");
  eq(Core.sanitize({ Language: 123 }, Config).Language, "ko", "sanitize replaces non-string language");
  eq(Config.textFor(Config.oreById("Stone"), "Name", "en"), "Stone", "ore name en");
  eq(Config.textFor(Config.oreById("Stone"), "Name", "ko"), "돌", "ore name ko");
  eq(Config.textFor(Config.QUESTS.find((q) => q.Id === "Mine"), "Text", "en"), "Mine 3 ores", "quest text en");
  eq(Config.textFor(Config.MINES.Deep, "Title", "en"), "Deep Mine", "mine title en");
  eq(Config.shopEffectText("AutoMine", 1, "en"), "Auto-mines nearby ores every 3s", "auto mine effect en");
  eq(Config.shopEffectText("MiningSpeed", 1, "en"), "Mining interval 0.27s", "mining speed effect en");
  eq(Config.shopEffectText("OfflineGain", 1, "en"), "Offline reward +20%", "offline effect en");
  eq(Config.shopEffectText("Speed", 1, "en"), "Walk speed +2", "speed effect en");
  eq(Config.shopEffectText("AutoMine", 1), "3초마다 주변 광물을 자동으로 캡니다", "auto mine effect default ko");
  eq(Core.formatDuration(600, "en"), "10m", "formatDuration en minutes");
  eq(Core.formatDuration(600), "10분", "formatDuration ko minutes");
  eq(Core.formatDuration(5400, "en"), "1h 30m", "formatDuration en hours and minutes");
  eq(Core.formatDuration(5400), "1시간 30분", "formatDuration ko hours and minutes");
  eq(Core.formatDuration(7200, "en"), "2h", "formatDuration en whole hours");
}
{
  const { game, data, messages, clock } = newGame({ data: { Language: "en" } });
  eq(data.Language, "en", "saved language en loaded");
  eq(game.getState().Settings.Language, "en", "state exposes language en");
  const qi = game.questInfo();
  eq(qi.Label, "Quest 1 / 5", "English quest label");
  eq(qi.Text, "Mine 3 ores", "English quest text");
  eq(qi.Hint, "Follow the light beam and mine ores", "English quest hint");
  check(!game.enterMine("Deep"), "deep mine locked in English");
  eq(messages[messages.length - 1], "Deep Mine unlocks after 1 rebirth.", "English locked mine message");
  check(!game.enterMine("Lava"), "lava mine locked in English");
  eq(messages[messages.length - 1], "Lava Mine unlocks after 3 rebirths.", "English locked lava mine message");
  check(game.enterMine("Mine"), "enter normal mine in English");
  eq(messages[messages.length - 1], "Entered the Main Mine.", "English enter mine message");
  const blocks = game.getMineBlocks("Mine");
  for (let i = 0; i < 3; i++) {
    const b = blocks[i];
    b.oreId = "Stone";
    b.health = 1;
    clock.t += 0.31;
    check(game.mineBlockAt("Mine", i), "mine stone in English run " + i);
  }
  check(messages.some((m) => m.includes("Collection entry! Stone (+10 coins)")), "English collection message");
  check(messages.some((m) => m.includes("Achievement unlocked! First Mine (+20 coins)")), "English achievement message");
  check(messages.some((m) => m.includes("Quest complete! Mine 3 ores (+100 coins)")), "English quest complete message");
  eq(data.QuestStep, 2, "English run quest step advances");
  check(game.sell(false), "sell bag in English");
  check(messages[messages.length - 1].includes("Sold! Stone 3 → 6 coins"), "English sell message");
  check(!game.sell(false), "empty bag sell fails in English");
  eq(messages[messages.length - 1], "No ores to sell.", "English empty bag message");
  data.Coins = 0;
  check(!game.upgradePickaxe(), "upgrade blocked without coins in English");
  eq(messages[messages.length - 1], "Not enough coins. Need 450 / have 0", "English insufficient coins message");
  data.RebirthCoins = 0;
  check(!game.buyShop("AutoMine"), "shop blocked without rebirth coins in English");
  eq(messages[messages.length - 1], "Not enough rebirth coins. Need 8 / have 0", "English insufficient rebirth coins message");
  data.LastDaily = 0;
  data.DayStreak = 0;
  check(game.claimDaily(), "claim daily in English");
  check(messages[messages.length - 1].includes("Daily reward! 1-day streak +"), "English daily reward message");
  check(!game.claimDaily(), "second daily claim fails in English");
  eq(messages[messages.length - 1], "You already claimed today's daily reward. Come back tomorrow.", "English daily already claimed message");
  data.PickaxePower = 1;
  data.Coins = 0;
  check(!game.rebirth(), "rebirth blocked in English");
  check(messages[messages.length - 1].includes("To rebirth, upgrade your pickaxe to tier 5 (power 8)."), "English rebirth blocked message");
  eq(game.setLanguage("ko"), "ko", "setLanguage switches to ko");
  eq(data.Language, "ko", "setLanguage updates save data");
  eq(game.questInfo().Label, "목표 3 / 5", "quest label switches to Korean");
  eq(game.setLanguage("en"), "en", "setLanguage switches back to en");
  eq(game.questInfo().Label, "Quest 3 / 5", "quest label switches back to English");
  eq(game.setLanguage("fr"), "ko", "setLanguage rejects unknown language");
  eq(data.Language, "ko", "unknown setLanguage falls back ko");
}
{
  const clock = { t: 1800000000 };
  const scheduled = [];
  const messages = [];
  const game = Core.createGame({
    now: () => clock.t,
    rng: seeded(5),
    schedule: (fn, ms) => scheduled.push({ fn, ms }),
    data: { Language: "en", LastSeen: clock.t - 600, RebirthShop: { OfflineGain: 1 } },
    hooks: { onNotify: (m) => messages.push(m) },
  });
  eq(game.getData().Coins, 24, "English offline 10 min coins");
  eq(scheduled.length, 1, "English offline toast scheduled");
  eq(scheduled[0].ms, 3400, "English offline toast delay");
  scheduled[0].fn();
  eq(messages[0], "Offline reward! +24 coins while away for 10m", "English offline toast text");
  eq(game.exportSave().Language, "en", "exportSave keeps language en");
}
{
  const { game, messages } = newGame();
  game.setLanguage("en");
  game.setLanguage("ko");
  game.setLanguage("en");
  eq(messages.length, 0, "setLanguage itself shows no toast");
}

// --- HUD area state ------------------------------------------------
{
  const { game, data } = newGame();
  eq(game.getState().Area, "Lobby", "state area is lobby before entering a mine");
  check(game.enterMine("Mine"), "enter main mine for area state");
  eq(game.getState().Area, "Mine", "state area is main mine");
  game.exitMine();
  eq(game.getState().Area, "Lobby", "state area returns to lobby after exit");
  data.Rebirths = 3;
  check(game.enterMine("Lava"), "enter lava mine for area state");
  eq(game.getState().Area, "Lava", "state area is lava mine");
}

// --- new feature helpers ---------------------------------------------
function isolateWebGame(game, data, clock, keepDaily) {
  data.TutorialStep = -1;
  data.QuestStep = Config.QUESTS.length + 1;
  data.RepeatStep = 2;
  data.RepeatProgress = 0;
  for (const a of Config.ACHIEVEMENTS) data.Achievements[a.Id] = true;
  for (const o of Config.ORES) data.Discoveries[o.Id] = true;
  if (!keepDaily) {
    data.DailyGoalDay = Config.dayNumber(clock.t);
    data.DailyGoals = {};
    for (const g of Config.DAILY_GOALS) data.DailyGoals[g.Id] = g.Count;
  }
  data.Coins = 0;
  data.Ores = {};
  // 콤보 보너스 코인이 다른 보상 검사에 섞이지 않게 기본으로 끈다. (콤보 테스트만 다시 켠다)
  Config.MINING_COMBO.AreaRewards = { Mine: 0, Deep: 0, Lava: 0, Frost: 0 };
}
const COMBO_REWARDS = { Mine: 10, Deep: 300, Lava: 1200, Frost: 5000 };
function prepWebBlocks(blocks, indices, oreId) {
  for (const i of indices) {
    blocks[i].oreId = oreId || "Stone";
    blocks[i].health = 1;
    blocks[i].maxHealth = 1;
  }
}

// --- new config behavior ---------------------------------------------
{
  eq(Config.RARE_DISCOVER_REWARD, 600, "rare discovery reward constant");
  eq(Config.MULTI_BREAK_RADIUS, 8, "multi break radius constant");
  eq(Config.MINE_GOALS.Deep.length, 2, "deep mine has two goal stages");
  eq(Config.MINE_GOALS.Lava.length, 2, "lava mine has two goal stages");
  eq(Config.MINE_GOALS.Frost.length, 2, "frost mine has two goal stages");
  eq(Config.dailyMineAreaId(1), "Mine", "web rotation day 1");
  eq(Config.dailyMineAreaId(2), "Deep", "web rotation day 2");
  eq(Config.dailyMineAreaId(3), "Lava", "web rotation day 3");
  eq(Config.dailyMineAreaId(4), "Frost", "web rotation day 4");
  eq(Config.dailyMineAreaId(5), "Mine", "web rotation repeats");
  eq(Config.dailyMineAreaId(-7), Config.dailyMineAreaId(-3), "web rotation repeats for negative days");
  eq(Config.mineAreaById("Deep").Title, "심층 광산", "web mineAreaById finds the deep mine");
  eq(Config.mineAreaById("Nope"), null, "web mineAreaById rejects unknown ids");
  const dailyArea = Config.DAILY_GOALS[3];
  eq(Config.dailyGoalText(dailyArea, 1, "ko"), "오늘의 목표 광산: 일반 광산에서 광물 8개 캐기", "web daily area Korean text");
  eq(Config.dailyGoalText(dailyArea, 2, "ko"), "오늘의 목표 광산: 심층 광산에서 광물 8개 캐기", "web daily area Korean text follows the day");
  eq(Config.dailyGoalText(dailyArea, 3, "en"), "Today's goal: Mine 8 ores in Lava Mine", "web daily area English text follows the day");
  eq(Config.dailyGoalText(Config.DAILY_GOALS[0], 2, "ko"), Config.DAILY_GOALS[0].Text, "web normal daily goal keeps fixed text");
  eq(Config.isRareOre(Config.oreById("Diamond")), true, "web diamond is rare");
  eq(Config.isRareOre(Config.oreById("Stone")), false, "web stone is not rare");
  eq(Config.multiBreakExtra(1), 0, "web wooden pickaxe extra break");
  eq(Config.multiBreakExtra(3), 0, "web iron pickaxe extra break");
  eq(Config.multiBreakExtra(5), 1, "web golden pickaxe extra break");
  eq(Config.multiBreakExtra(8), 2, "web diamond pickaxe extra break");
  eq(Config.oreById("BossCore"), Config.BOSS_ORE, "web oreById finds the boss ore");
  eq(Config.BOSS_ORE.Reward, 5000, "web boss reward");
  eq(Config.BOSS_ORE.HealthBase, 120, "web boss base health");
  eq(Config.BOSS_ORE.SpawnEvery, 20, "web boss spawn interval");
  eq(Config.BOSS_ORE.Duration, 60, "web boss time limit");
  eq(Config.nextBossRemaining(0), 20, "web next boss remaining at zero");
  eq(Config.nextBossRemaining(7), 13, "web next boss remaining after seven ores");
  eq(Config.nextBossRemaining(20), 0, "web next boss remaining at full charge");
  eq(Config.nextBossRemaining(26), 0, "web next boss remaining never goes negative");
  eq(Config.nextBossRemaining(-3), 20, "web next boss remaining ignores negative charge");
  eq(Config.nextBossRemaining(null), 20, "web next boss remaining handles missing charge");
  eq(Config.mineUnlockedAtRebirth(0), null, "web no mine unlocks at rebirth zero");
  eq(Config.mineUnlockedAtRebirth(-1), null, "web no mine unlocks at negative rebirths");
  eq(Config.mineUnlockedAtRebirth(1).Id, "Deep", "web deep mine unlocks at rebirth one");
  eq(Config.mineUnlockedAtRebirth(2), null, "web no mine unlocks at rebirth two");
  eq(Config.mineUnlockedAtRebirth(3).Id, "Lava", "web lava mine unlocks at rebirth three");
  eq(Config.mineUnlockedAtRebirth(4), null, "web no mine unlocks at rebirth four");
  eq(Config.mineUnlockedAtRebirth(5).Id, "Frost", "web frost mine unlocks at rebirth five");
  eq(Config.mineUnlockedAtRebirth(6), null, "web no mine unlocks after rebirth five");
  for (const id of ["Stone", "Copper", "Iron", "Gold", "Crystal"]) eq(Config.oreMineArea(id).Id, "Mine", "web " + id + " comes from the main mine");
  for (const id of ["Obsidian", "Ruby", "Diamond"]) eq(Config.oreMineArea(id).Id, "Deep", "web " + id + " comes from the deep mine");
  for (const id of ["Magma", "Prism"]) eq(Config.oreMineArea(id).Id, "Lava", "web " + id + " comes from the lava mine");
  for (const id of ["Sapphire", "StarStone"]) eq(Config.oreMineArea(id).Id, "Frost", "web " + id + " comes from the frost mine");
  eq(Config.oreMineArea("BossCore"), null, "web boss core has no collection source mine");
  eq(Config.oreMineArea("Nope"), null, "web unknown ore has no source mine");
  eq(Config.nextLockedMine(0).Id, "Deep", "web next locked mine at rebirth zero");
  eq(Config.nextLockedMine(1).Id, "Lava", "web next locked mine at rebirth one");
  eq(Config.nextLockedMine(2).Id, "Lava", "web next locked mine at rebirth two");
  eq(Config.nextLockedMine(3).Id, "Frost", "web next locked mine at rebirth three");
  eq(Config.nextLockedMine(4).Id, "Frost", "web next locked mine at rebirth four");
  eq(Config.nextLockedMine(5), null, "web all mines open at rebirth five");
  eq(Config.nextLockedMine(6), null, "web all mines open after rebirth five");
  eq(Config.nextLockedMine(-1).Id, "Deep", "web negative rebirths still need the deep mine");
  eq(Config.nextRebirthReward(0, 0), 1, "web next rebirth reward starts at one coin");
  eq(Config.nextRebirthReward(1, 0), 2, "web next rebirth reward follows the rebirth count");
  eq(Config.nextRebirthReward(2, 2), 5, "web next rebirth reward adds the rebirth gain bonus");
  eq(Config.nextRebirthReward(-3, -1), 1, "web next rebirth reward ignores negative values");
  eq(Config.nextRebirthReward(null, null), 1, "web next rebirth reward handles missing values");
}

// --- web sanitize for records and stage locks -------------------------
{
  const clean = Core.sanitize({
    Discoveries: { Stone: true, Diamond: true },
    DiscoveryRecords: {
      Stone: { Area: "Deep", At: 123 },
      Diamond: { Area: "Fake", At: 5 },
      Copper: { Area: "Lava", At: 9 },
    },
    MineGoals: { DeepRuby: 3, DeepDiamond: 1, LavaPrism: 3, LavaMagma: 4, FrostStar: 0, FrostSapphire: 2 },
    DailyGoalDay: -7,
    DailyGoals: { DailyArea: 20, DailyMine: 3 },
    WeeklyGoalWeek: -3,
    WeeklyBonusWeek: -2,
    WeeklyGoals: { WeeklyMine: 999, WeeklyBoss: "bad", WeeklyRebirth: 1, Fake: 5 },
    CollectionRewards: { Mine: true, Deep: false, Fake: true },
  });
  eq(clean.DiscoveryRecords.Stone.Area, "Deep", "web sanitize keeps a valid discovery record");
  eq(clean.DiscoveryRecords.Stone.At, 123, "web sanitize keeps the discovery time");
  eq(clean.DiscoveryRecords.Diamond, undefined, "web sanitize drops a record with an unknown mine");
  eq(clean.DiscoveryRecords.Copper, undefined, "web sanitize drops a record without a discovery");
  eq(clean.MineGoals.DeepRuby, 3, "web sanitize keeps stage 1 progress");
  eq(clean.MineGoals.DeepDiamond, undefined, "web sanitize drops stage 2 behind an incomplete stage 1");
  eq(clean.MineGoals.LavaPrism, 3, "web sanitize clamps stage 1 progress");
  eq(clean.MineGoals.LavaMagma, 4, "web sanitize keeps stage 2 after a complete stage 1");
  eq(clean.MineGoals.FrostSapphire, undefined, "web sanitize drops stage 2 without stage 1");
  eq(clean.DailyGoals.DailyArea, 8, "web sanitize clamps the daily area goal");
  eq(clean.DailyGoals.DailyMine, 3, "web sanitize keeps daily mine progress");
  eq(clean.DailyGoalDay, 0, "web sanitize clamps the daily goal day");
  eq(clean.WeeklyGoalWeek, 0, "web sanitize clamps the weekly goal week");
  eq(clean.WeeklyBonusWeek, 0, "web sanitize clamps the weekly bonus week");
  eq(clean.WeeklyGoals.WeeklyMine, 250, "web sanitize clamps weekly goal progress");
  eq(clean.WeeklyGoals.WeeklyBoss, undefined, "web sanitize drops bad weekly goal progress");
  eq(clean.WeeklyGoals.WeeklyRebirth, 1, "web sanitize keeps weekly goal progress");
  eq(clean.WeeklyGoals.Fake, undefined, "web sanitize drops unknown weekly goals");
  eq(clean.CollectionRewards.Mine, true, "web sanitize keeps a claimed collection reward");
  eq(clean.CollectionRewards.Deep, undefined, "web sanitize drops a false collection reward");
  eq(clean.CollectionRewards.Fake, undefined, "web sanitize drops an unknown collection reward");
}

// --- web discovery records and rare toast -----------------------------
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  data.Discoveries = {};
  data.CollectionRewards = { Mine: true };
  for (const ore of Config.ORES) {
    if (ore.Id !== "Ruby" && ore.Id !== "Copper") data.Discoveries[ore.Id] = true;
  }
  check(game.enterMine("Mine"), "web enter main mine for discovery test");
  const blocks = game.getMineBlocks("Mine");
  prepWebBlocks(blocks, [0], "Ruby");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "web mine first ruby");
  eq(data.Ores.Ruby, 1, "web ruby added");
  eq(data.Discoveries.Ruby, true, "web ruby discovered");
  check(!!data.DiscoveryRecords.Ruby, "web rare discovery record created");
  eq(data.DiscoveryRecords.Ruby.Area, "Mine", "web rare discovery records the mine");
  const firstAt = data.DiscoveryRecords.Ruby.At;
  check(typeof firstAt === "number" && firstAt > 0, "web rare discovery records the time");
  eq(data.Coins, 600, "web rare first discovery pays only the collection reward");
  eq(messages[messages.length - 1], "도감 등록! 루비 (+600 코인)\n희귀 광물 첫 발견! 루비 — 일반 광산 도감에 기록", "web rare discovery toast adds the first discovery line");
  const notesBefore = messages.length;
  prepWebBlocks(blocks, [1], "Ruby");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 1), "web mine second ruby");
  eq(data.Coins, 600, "web second ruby pays no discovery reward");
  eq(data.DiscoveryRecords.Ruby.At, firstAt, "web second ruby keeps the first discovery record");
  eq(messages.length, notesBefore, "web second ruby sends no discovery toast");
  prepWebBlocks(blocks, [2], "Copper");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 2), "web mine first copper");
  eq(data.Coins, 625, "web copper pays the collection reward once");
  eq(data.DiscoveryRecords.Copper.Area, "Mine", "web common discovery records the mine");
  eq(messages[messages.length - 1], "도감 등록! 구리 (+25 코인)", "web common discovery keeps the normal toast");
}
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  game.setLanguage("en");
  data.Discoveries = {};
  data.CollectionRewards = { Mine: true };
  for (const ore of Config.ORES) {
    if (ore.Id !== "Diamond") data.Discoveries[ore.Id] = true;
  }
  check(game.enterMine("Mine"), "web enter main mine for English rare test");
  const blocks = game.getMineBlocks("Mine");
  prepWebBlocks(blocks, [0], "Diamond");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "web mine first diamond in English");
  eq(data.DiscoveryRecords.Diamond.Area, "Mine", "web English discovery records the mine");
  eq(messages[messages.length - 1], "Collection entry! Diamond (+1500 coins)\nRare first discovery! Diamond - recorded in the Main Mine collection", "web English rare discovery toast");
}

// --- web multi-break combos -------------------------------------------
for (const scenario of [
  { power: 3, removed: 1, gained: 1, bag: 30 },
  { power: 5, removed: 2, gained: 2, bag: 30 },
  { power: 8, removed: 3, gained: 3, bag: 30 },
  { power: 8, removed: 2, gained: 2, bag: 2 },
]) {
  const { game, clock, data } = newGame();
  isolateWebGame(game, data, clock, false);
  check(game.enterMine("Mine"), "web enter main mine for multi break power " + scenario.power);
  const blocks = game.getMineBlocks("Mine");
  const primary = blocks[9];
  prepWebBlocks(blocks, blocks.map((_, i) => i), "Stone");
  const aliveBefore = blocks.filter((b) => b.alive).length;
  data.PickaxePower = scenario.power;
  data.BagCapacity = scenario.bag;
  clock.t += 1;
  check(game.mineBlockAt("Mine", 9), "web multi break mines the primary ore at power " + scenario.power);
  eq(primary.alive, false, "web primary ore broken at power " + scenario.power);
  eq(aliveBefore - blocks.filter((b) => b.alive).length, scenario.removed, "web power " + scenario.power + " removes " + scenario.removed + " blocks with bag " + scenario.bag);
  eq(data.Ores.Stone, scenario.gained, "web power " + scenario.power + " gives " + scenario.gained + " ores with bag " + scenario.bag);
}

// --- web mine goal stages ---------------------------------------------
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  data.Rebirths = 1;
  data.VisitedMines.Deep = true;
  check(game.enterMine("Deep"), "web enter deep mine for goal stages");
  const blocks = game.getMineBlocks("Deep");
  prepWebBlocks(blocks, [0, 1, 2, 3, 4, 5], "Ruby");
  prepWebBlocks(blocks, [6, 7, 8], "Diamond");
  eq(data.Coins, 0, "web deep entry gives no coins when visited");
  for (let i = 0; i < 5; i++) { clock.t += 1; check(game.mineBlockAt("Deep", i), "web deep ruby " + i); }
  eq(data.MineGoals.DeepRuby, 5, "web deep stage 1 complete");
  eq(data.MineGoals.DeepDiamond, undefined, "web deep stage 2 has no progress yet");
  eq(data.Coins, 3000, "web deep stage 1 pays 3000 coins");
  const openMsg = messages[messages.length - 1];
  check(openMsg.includes("광산 목표 완료! 심층 광산: 루비 5개 캐기 (+3000 코인)"), "web deep stage 1 toast");
  check(openMsg.includes("광산 목표 2단계 열림: 다이아 2개 캐기"), "web deep stage 2 open toast");
  let notes = messages.length;
  clock.t += 1;
  check(game.mineBlockAt("Deep", 5), "web extra ruby after stage 1");
  eq(data.MineGoals.DeepDiamond, undefined, "web rubies do not advance the diamond stage");
  eq(messages.length, notes, "web extra ruby sends no toast");
  eq(data.Coins, 3000, "web extra ruby pays no goal reward");
  clock.t += 1;
  check(game.mineBlockAt("Deep", 6), "web first stage 2 diamond");
  eq(data.MineGoals.DeepDiamond, 1, "web diamond advances deep stage 2");
  eq(data.Coins, 3000, "web stage 2 pays only at its count");
  clock.t += 1;
  check(game.mineBlockAt("Deep", 7), "web second stage 2 diamond");
  eq(data.MineGoals.DeepDiamond, 2, "web deep stage 2 complete");
  eq(data.Coins, 10000, "web deep stage 2 pays 7000 coins");
  const doneMsg = messages[messages.length - 1];
  check(doneMsg.includes("광산 목표 완료! 심층 광산: 다이아 2개 캐기 (+7000 코인)"), "web deep stage 2 toast");
  check(!doneMsg.includes("열림"), "web last stage has no next stage toast");
  notes = messages.length;
  clock.t += 1;
  check(game.mineBlockAt("Deep", 8), "web extra diamond after stage 2");
  eq(data.Coins, 10000, "web completed deep goals pay only once");
  eq(messages.length, notes, "web completed deep goals send no more toasts");
  eq(game.getState().MineGoals.DeepDiamond, 2, "web state includes stage 2 progress");
}

// --- web daily goal mine rotation -------------------------------------
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, true);
  const today = Config.dayNumber(clock.t);
  data.DailyGoalDay = today;
  data.DailyGoals = {};
  data.Coins = 0;
  data.Ores = {};
  data.Rebirths = 1;
  data.VisitedMines.Deep = true;
  check(game.enterMine("Mine"), "web enter main mine for daily area rotation");
  eq(game.getState().DailyMineArea, "Mine", "web state shows today's goal mine");
  const mineBlocks = game.getMineBlocks("Mine");
  prepWebBlocks(mineBlocks, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9], "Stone");
  for (let i = 0; i < 7; i++) { clock.t += 1; check(game.mineBlockAt("Mine", i), "web main mine stone " + i); }
  eq(data.DailyGoals.DailyArea, 7, "web goal mine progress counts in the main mine");
  eq(data.DailyGoals.DailyMine, 7, "web daily mine goal counts together");
  eq(data.Coins, 0, "web no area reward before eight");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 7), "web eighth main mine stone");
  eq(data.DailyGoals.DailyArea, 8, "web today's goal mine completes at eight");
  eq(data.DailyGoals.DailyMine, 8, "web daily mine goal progress eight");
  eq(data.Coins, 300, "web today's goal mine pays 300 coins");
  eq(messages[messages.length - 1], "일일 목표 완료! 오늘의 목표 광산: 일반 광산에서 광물 8개 캐기 (+300 코인)", "web today's goal mine toast");
  const notesBefore = messages.length;
  clock.t += 1;
  check(game.mineBlockAt("Mine", 8), "web ninth main mine stone");
  eq(data.DailyGoals.DailyArea, 8, "web goal mine progress stays at count");
  eq(data.Coins, 300, "web no extra area reward after completion");
  eq(messages.length, notesBefore, "web no extra area toast after completion");

  clock.t += 86400;
  const tomorrow = Config.dayNumber(clock.t);
  eq(Config.dailyMineAreaId(tomorrow), "Deep", "web next day's goal mine is the deep mine");
  let state = game.getState();
  eq(state.DailyGoalDay, tomorrow, "web state moves to the next day");
  eq(state.DailyMineArea, "Deep", "web state shows the rotated goal mine");
  eq(Object.keys(state.DailyGoals).length, 0, "web state clears yesterday's daily goals");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 9), "web main mine stone on the next day");
  eq(data.DailyGoals.DailyArea, undefined, "web main mine does not count when the deep mine is the goal");
  eq(data.DailyGoals.DailyMine, 1, "web daily mine goal counts on the new day");
  eq(data.Coins, 300, "web no area reward outside the goal mine");
  check(game.enterMine("Deep"), "web enter deep mine on the next day");
  const deepBlocks = game.getMineBlocks("Deep");
  prepWebBlocks(deepBlocks, [0, 1, 2, 3, 4, 5, 6, 7], "Stone");
  for (let i = 0; i < 7; i++) { clock.t += 1; check(game.mineBlockAt("Deep", i), "web deep mine stone " + i); }
  eq(data.DailyGoals.DailyArea, 7, "web deep mine counts for the new goal");
  eq(data.Coins, 300, "web no deep area reward before eight");
  clock.t += 1;
  check(game.mineBlockAt("Deep", 7), "web eighth deep mine stone");
  eq(data.DailyGoals.DailyArea, 8, "web deep goal mine completes at eight");
  eq(data.Coins, 600, "web deep goal mine pays 300 coins");
  check(messages[messages.length - 1].includes("오늘의 목표 광산: 심층 광산에서 광물 8개 캐기 (+300 코인)"), "web rotated goal mine toast");
  state = game.getState();
  eq(state.DailyMineArea, "Deep", "web state keeps the rotated goal mine");
  eq(state.DailyGoalDay, tomorrow, "web daily goal day advanced");
}
{
  const { game, clock, data } = newGame();
  isolateWebGame(game, data, clock, true);
  const today = Config.dayNumber(clock.t);
  data.DailyGoalDay = today;
  data.DailyGoals = {};
  data.Coins = 0;
  data.Ores = {};
  data.Rebirths = 1;
  data.VisitedMines.Deep = true;
  check(game.enterMine("Deep"), "web enter deep mine for other-mine test");
  const deepBlocks = game.getMineBlocks("Deep");
  prepWebBlocks(deepBlocks, [0], "Stone");
  clock.t += 1;
  check(game.mineBlockAt("Deep", 0), "web deep stone while main mine is the goal");
  eq(data.DailyGoals.DailyArea, undefined, "web mining in another mine does not count");
  eq(data.DailyGoals.DailyMine, 1, "web daily mine goal counts in another mine");
  eq(data.Coins, 0, "web other mine gives no area reward");
  check(game.enterMine("Mine"), "web enter main mine after the deep mine");
  const mineBlocks = game.getMineBlocks("Mine");
  prepWebBlocks(mineBlocks, [0], "Stone");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "web main mine stone for the goal");
  eq(data.DailyGoals.DailyArea, 1, "web main mine counts for today's main mine goal");
}

// --- web boss ore ------------------------------------------------------
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  check(game.enterMine("Mine"), "web enter main mine for boss test");
  const blocks = game.getMineBlocks("Mine");
  prepWebBlocks(blocks, Array.from({ length: 20 }, (_, i) => i), "Stone");
  for (let i = 0; i < 19; i++) { clock.t += 1; check(game.mineBlockAt("Mine", i), "web boss charge stone " + i); }
  eq(game.getState().Boss, null, "web state has no boss before twenty mined ores");
  check(!messages.some((m) => m.includes("보스 광물 출현")), "web no boss toast before twenty mined ores");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 19), "web twentieth stone spawns the boss");
  const boss = blocks[19];
  eq(boss.alive, true, "web boss block is alive");
  eq(boss.oreId, "BossCore", "web boss ore id");
  eq(boss.boss, true, "web boss flag set");
  eq(boss.health, 120, "web boss base health");
  eq(boss.maxHealth, 120, "web boss max health");
  let state = game.getState();
  check(!!state.Boss, "web state includes the boss");
  eq(state.Boss.Active, true, "web state boss active");
  eq(state.Boss.Area, "Mine", "web state boss area");
  eq(state.Boss.Health, 120, "web state boss health");
  eq(state.Boss.MaxHealth, 120, "web state boss max health");
  eq(messages[messages.length - 1], "보스 광물 출현! 일반 광산에 고대 핵이(가) 나타났습니다. 제한 시간 60초", "web boss spawn toast");
  eq(data.Ores.Stone, 20, "web twenty stones stored");
  eq(data.Coins, 0, "web no coins before boss defeat");
  prepWebBlocks(blocks, [25, 26, 27, 33], "Stone");
  data.PickaxePower = 8;
  clock.t += 1;
  check(game.mineBlockAt("Mine", 26), "web normal ore beside the boss breaks");
  eq(boss.alive, true, "web boss survives a normal multi-break");
  eq(boss.health, 120, "web boss health unchanged by multi-break");
  eq(data.Ores.Stone, 23, "web multi-break gives normal ores and skips the boss");
  data.PickaxePower = 50;
  clock.t += 1;
  check(game.mineBlockAt("Mine", 19), "web first boss hit");
  eq(boss.health, 70, "web boss loses health per hit");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 19), "web second boss hit");
  eq(boss.health, 20, "web boss loses health on the second hit");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 19), "web final boss hit");
  eq(boss.alive, false, "web boss is destroyed by the last hit");
  eq(boss.boss, false, "web boss flag cleared after defeat");
  eq(boss.oreId, "Stone", "web boss block restores the original ore");
  eq(data.Coins, 5000, "web defeating the boss pays 5000 coins");
  eq(data.Ores.Stone, 23, "web defeating the boss adds no normal ore");
  eq(game.getState().Boss, null, "web state clears the boss after defeat");
  eq(messages[messages.length - 1], "보스 광물 격파! 고대 핵 (+5000 코인) · 누적 1번", "web boss defeat toast");
  eq(data.BossKills, 1, "web boss kills counted");
  eq(game.getState().BossKills, 1, "web state exposes boss kills");
}
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  data.Rebirths = 1;
  data.BossKills = 4;
  data.VisitedMines = { Deep: true };
  check(game.enterMine("Deep"), "web enter deep mine for boss reward test");
  const blocks = game.getMineBlocks("Deep");
  prepWebBlocks(blocks, Array.from({ length: 20 }, (_, i) => i), "Stone");
  for (let i = 0; i < 20; i++) { clock.t += 1; check(game.mineBlockAt("Deep", i), "web deep boss charge stone " + i); }
  const boss = blocks[19];
  eq(boss.oreId, "BossCore", "web deep mine spawns the boss");
  eq(boss.maxHealth, 160, "web deep boss health scales with rebirths");
  data.PickaxePower = 200;
  clock.t += 1;
  check(game.mineBlockAt("Deep", 19), "web deep boss defeated in one hit");
  eq(data.Coins, 25000, "web deep boss reward plus fifth-kill milestone");
  eq(data.BossKills, 5, "web boss kill count increases");
  eq(game.getState().BossKills, 5, "web state reports the new boss kill count");
  eq(messages[messages.length - 1], "보스 광물 격파! 고대 핵 (+15000 코인) · 누적 5번\n보스 누적 보상! 5번 격파 (+10000 코인)", "web deep boss reward and milestone toast");
  eq(Config.bossReward("Mine"), 5000, "web config main boss reward");
  eq(Config.bossReward("Main"), 5000, "web config Main alias boss reward");
  eq(Config.bossReward("Lava"), 40000, "web config lava boss reward");
  eq(Config.bossReward("Frost"), 100000, "web config frost boss reward");
  eq(Config.bossReward("Unknown"), Config.BOSS_ORE.Reward, "web config unknown mine uses default boss reward");
  eq(Config.nextBossMilestone(0).Kills, 5, "web config first boss milestone");
  eq(Config.nextBossMilestone(5).Kills, 15, "web config next boss milestone");
  eq(Config.nextBossMilestone(40), null, "web config has no milestone after the last one");
  eq(Core.sanitize({ BossKills: -3 }).BossKills, 0, "web sanitize clamps negative boss kills");
  eq(Core.sanitize({ BossKills: 99999999999 }).BossKills, 1000000000, "web sanitize clamps huge boss kills");
  eq(Core.sanitize({}).BossKills, 0, "web sanitize defaults boss kills");
}
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  game.setLanguage("en");
  data.Rebirths = 3;
  data.BossKills = 14;
  data.VisitedMines = { Deep: true, Lava: true };
  check(game.enterMine("Lava"), "web enter lava mine for English boss reward test");
  const blocks = game.getMineBlocks("Lava");
  prepWebBlocks(blocks, Array.from({ length: 20 }, (_, i) => i), "Stone");
  for (let i = 0; i < 20; i++) { clock.t += 1; check(game.mineBlockAt("Lava", i), "web lava boss charge stone " + i); }
  data.PickaxePower = 300;
  clock.t += 1;
  check(game.mineBlockAt("Lava", 19), "web lava boss defeated in one hit");
  eq(data.Coins, 70000, "web lava boss reward plus fifteenth-kill milestone");
  eq(messages[messages.length - 1], "Boss ore defeated! Ancient Core (+40000 coins) · 15 total\nBoss milestone! 15 defeats (+30000 coins)", "web English boss reward and milestone toast");
}
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  game.setLanguage("en");
  data.Rebirths = 2;
  check(game.enterMine("Mine"), "web enter main mine for boss timer test");
  eq(game.getState().NextBoss, 20, "web state starts with a full next boss count in the mine");
  const blocks = game.getMineBlocks("Mine");
  prepWebBlocks(blocks, Array.from({ length: 20 }, (_, i) => i), "Stone");
  for (let i = 0; i < 20; i++) {
    clock.t += 1;
    check(game.mineBlockAt("Mine", i), "web timer stone " + i);
    if (i === 0) eq(game.getState().NextBoss, 19, "web next boss count follows the first mined ore");
    if (i === 18) eq(game.getState().NextBoss, 1, "web next boss count shows one ore left");
  }
  const boss = blocks[19];
  eq(game.getState().NextBoss, 20, "web next boss count restarts when the boss spawns");
  eq(boss.maxHealth, 200, "web boss health scales with rebirths");
  eq(boss.health, 200, "web boss starts at scaled health");
  let state = game.getState();
  check(!!state.Boss && state.Boss.MaxHealth === 200, "web state boss max health scales with rebirths");
  eq(messages[messages.length - 1], "Boss ore appeared! Main Mine: Ancient Core. Time limit: 60 seconds", "web English boss spawn toast");
  clock.t += 59;
  game.tick(0);
  check(!!game.getState().Boss, "web boss stays until the time limit");
  clock.t += 2;
  eq(game.tick(0), true, "web tick ends the expired boss");
  eq(game.getState().Boss, null, "web state clears the expired boss");
  eq(game.getState().NextBoss, 20, "web next boss count restarts after the boss expires");
  eq(boss.alive, false, "web expired boss block is removed");
  eq(boss.boss, false, "web expired boss flag cleared");
  eq(boss.oreId, "Stone", "web expired boss restores the original ore");
  eq(messages[messages.length - 1], "The boss ore in Main Mine disappeared.", "web English boss expiry toast");
}

// --- web boss HUD ------------------------------------------------------
{
  const state = { Boss: { Active: true, Area: "Mine", EndsAt: 100, Health: 120, MaxHealth: 120 } };
  eq(Ui.boss(state, "ko", 40), "보스: 고대 핵 60초 120/120", "web boss HUD uses the game clock in Korean");
  eq(Ui.boss(state, "en", 40), "Boss: Ancient Core 60s 120/120", "web boss HUD uses the game clock in English");
  eq(Ui.boss({ Boss: { Active: true, Area: "Mine", EndsAt: 100, Health: 90, MaxHealth: 120 } }, "ko", 90),
    "보스: 고대 핵 10초 90/120", "web boss HUD health and countdown update with the game clock");
  eq(Ui.boss({ Boss: null }, "ko", 40), "", "web boss HUD is empty without a boss");
  eq(Ui.boss({ Area: "Mine", NextBoss: 20 }, "ko", 40), "다음 보스 광물까지 20개", "web next boss HUD Korean text");
  eq(Ui.boss({ Area: "Deep", NextBoss: 7 }, "en", 40), "Next boss ore in 7 ores", "web next boss HUD English text");
  eq(Ui.boss({ Area: "Mine", NextBoss: 0 }, "ko", 40), "다음 광물: 보스 출현", "web next boss HUD next-ore Korean text");
  eq(Ui.boss({ Area: "Mine", NextBoss: 0 }, "en", 40), "Next ore: boss appears", "web next boss HUD next-ore English text");
  eq(Ui.boss({ Area: "Lobby", NextBoss: 20 }, "ko", 40), "", "web next boss HUD hides in the lobby");
  eq(Ui.boss({ Area: "Mine", NextBoss: 3, Combo: { Count: 2, EndsAt: 100 } }, "ko", 90), "연속 채굴 2콤보", "web combo keeps priority over the next boss HUD");
  eq(Ui.boss({ Area: "Mine", NextBoss: 3, Boss: { Active: true, Area: "Mine", EndsAt: 100, Health: 90, MaxHealth: 120 } }, "ko", 90), "보스: 고대 핵 10초 90/120", "web boss keeps priority over the next boss HUD");
  eq(newGame().game.getState().Area, "Lobby", "web new game starts in the lobby");
  eq(newGame().game.getState().NextBoss, 20, "web state starts with a full next boss count");
}

// --- web weekly goals --------------------------------------------------
{
  eq(Config.WEEKLY_GOALS.length, 3, "web has three weekly goals");
  eq(Config.WEEKLY_GOALS[0].Id, "WeeklyMine", "web weekly mine goal id");
  eq(Config.WEEKLY_GOALS[0].Action, "Mine", "web weekly mine action");
  eq(Config.WEEKLY_GOALS[0].Count, 250, "web weekly mine count");
  eq(Config.WEEKLY_GOALS[0].Reward, 2500, "web weekly mine reward");
  eq(Config.WEEKLY_GOALS[1].Id, "WeeklyBoss", "web weekly boss goal id");
  eq(Config.WEEKLY_GOALS[1].Action, "Boss", "web weekly boss action");
  eq(Config.WEEKLY_GOALS[1].Count, 3, "web weekly boss count");
  eq(Config.WEEKLY_GOALS[1].Reward, 3000, "web weekly boss reward");
  eq(Config.WEEKLY_GOALS[2].Id, "WeeklyRebirth", "web weekly rebirth goal id");
  eq(Config.WEEKLY_GOALS[2].Action, "Rebirth", "web weekly rebirth action");
  eq(Config.WEEKLY_GOALS[2].Count, 1, "web weekly rebirth count");
  eq(Config.WEEKLY_GOALS[2].Reward, 1500, "web weekly rebirth reward");
  eq(Config.WEEKLY_BONUS_REBIRTH_COINS, 1, "web weekly bonus rebirth coin");
  const wDef = Config.defaultData();
  eq(wDef.WeeklyGoalWeek, 0, "web default weekly goal week");
  eq(wDef.WeeklyBonusWeek, 0, "web default weekly bonus week");
  eq(Object.keys(wDef.WeeklyGoals).length, 0, "web default weekly goals empty");
  const wNow = 1800000000;
  const wWeek = Config.weekNumber(wNow);
  eq(Config.weekNumber(wNow + 3600), wWeek, "web same week keeps the week number");
  const wDay = Config.dayNumber(wNow);
  let wToMonday = (7 - ((wDay - 4) % 7)) % 7;
  if (wToMonday === 0) wToMonday = 7;
  const wMonday = (wDay + wToMonday) * 86400 - Config.DAILY_DAY_OFFSET;
  eq(Config.weekNumber(wMonday - 1), wWeek, "web one second before Monday is still this week");
  eq(Config.weekNumber(wMonday), wWeek + 1, "web Monday midnight KST starts a new week");
  eq(Config.weekNumber(wMonday + 6 * 86400 + 86399), wWeek + 1, "web Sunday 23:59:59 KST stays in the new week");
  eq(Config.weekNumber(wMonday + 7 * 86400), wWeek + 2, "web next Monday starts another week");
}
{
  const wk = Config.weekNumber(1800000000);
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  check(game.enterMine("Mine"), "web enter mine for the weekly mining goal");
  const blocks = game.getMineBlocks("Mine");
  prepWebBlocks(blocks, [0, 1], "Stone");
  data.WeeklyGoalWeek = wk;
  data.WeeklyGoals = { WeeklyMine: 249 };
  data.Coins = 0;
  data.RebirthCoins = 0;
  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "web 250th ore mined");
  eq(data.WeeklyGoals.WeeklyMine, 250, "web weekly mining goal reaches its count");
  eq(data.Coins, 2500, "web weekly mining goal pays 2500 coins");
  eq(data.RebirthCoins, 0, "web no weekly bonus coin before every goal is done");
  const weeklyMsg = messages[messages.length - 1];
  check(weeklyMsg.includes("주간 목표 완료! 광물 250개 캐기 (+2500 코인)"), "web weekly mining toast");
  check(!weeklyMsg.includes("주간 목표 완주 보너스"), "web no weekly bonus toast before every goal is done");
  const weeklyState = game.getState();
  eq(weeklyState.WeeklyGoalWeek, wk, "web state reports the weekly goal week");
  eq(weeklyState.WeeklyGoals.WeeklyMine, 250, "web state reports weekly goal progress");
  eq(weeklyState.WeeklyBonusWeek, 0, "web state reports no weekly bonus yet");
  const weeklyNotes = messages.length;
  clock.t += 1;
  check(game.mineBlockAt("Mine", 1), "web next ore mined after the weekly goal");
  eq(data.WeeklyGoals.WeeklyMine, 250, "web weekly mining progress caps at count");
  eq(data.Coins, 2500, "web weekly mining reward is paid once");
  eq(messages.length, weeklyNotes, "web no extra weekly toast after completion");
}
{
  const wk = Config.weekNumber(1800000000);
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  check(game.enterMine("Mine"), "web enter mine for the weekly boss goal");
  const blocks = game.getMineBlocks("Mine");
  prepWebBlocks(blocks, Array.from({ length: 20 }, (_, i) => i), "Stone");
  for (let i = 0; i < 19; i++) { clock.t += 1; check(game.mineBlockAt("Mine", i), "web weekly boss charge stone " + i); }
  data.WeeklyGoalWeek = wk;
  data.WeeklyGoals = { WeeklyMine: 250, WeeklyBoss: 2, WeeklyRebirth: 1 };
  data.Coins = 0;
  data.RebirthCoins = 0;
  clock.t += 1;
  check(game.mineBlockAt("Mine", 19), "web weekly boss spawns on the twentieth ore");
  eq(blocks[19].oreId, "BossCore", "web weekly boss ore spawned");
  eq(data.WeeklyGoals.WeeklyBoss, 2, "web weekly boss goal does not advance on spawn");
  data.PickaxePower = 200;
  clock.t += 1;
  check(game.mineBlockAt("Mine", 19), "web weekly boss defeated");
  eq(data.BossKills, 1, "web weekly boss kill counted");
  eq(data.WeeklyGoals.WeeklyBoss, 3, "web weekly boss goal completes");
  eq(data.Coins, 8000, "web weekly boss goal pays 3000 coins on top of the boss reward");
  eq(data.RebirthCoins, 1, "web weekly completion bonus pays one rebirth coin");
  eq(data.WeeklyBonusWeek, wk, "web weekly bonus week recorded");
  const bossMsg = messages[messages.length - 1];
  check(bossMsg.includes("보스 광물 격파! 고대 핵 (+5000 코인) · 누적 1번"), "web weekly boss defeat toast");
  check(bossMsg.includes("주간 목표 완료! 보스 광물 3번 격파 (+3000 코인)"), "web weekly boss goal toast");
  check(bossMsg.includes("주간 목표 완주 보너스! 환생 코인 +1개"), "web weekly completion bonus toast");
  eq(game.getState().WeeklyBonusWeek, wk, "web state reports the weekly bonus week");
}
{
  const wk = Config.weekNumber(1800000000);
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  data.WeeklyGoalWeek = wk;
  data.WeeklyGoals = { WeeklyMine: 250, WeeklyBoss: 3 };
  data.PickaxePower = Config.maxPickaxePower();
  data.Coins = Config.rebirthCost(0);
  data.RebirthCoins = 0;
  check(game.rebirth(), "web weekly rebirth goal rebirth");
  eq(data.Rebirths, 1, "web weekly rebirth goal player rebirthed");
  eq(data.WeeklyGoals.WeeklyRebirth, 1, "web weekly rebirth goal completes");
  eq(data.Coins, 1500, "web weekly rebirth goal pays 1500 coins after the rebirth coin reset");
  eq(data.RebirthCoins, 2, "web base rebirth coin plus the weekly completion bonus");
  const rebirthMsg = messages[messages.length - 1];
  check(rebirthMsg.includes("주간 목표 완료! 환생 1회 하기 (+1500 코인)"), "web weekly rebirth toast");
  check(rebirthMsg.includes("주간 목표 완주 보너스! 환생 코인 +1개"), "web weekly rebirth completion bonus toast");
  data.PickaxePower = Config.maxPickaxePower();
  data.Coins = Config.rebirthCost(1);
  check(game.rebirth(), "web second rebirth in the same week");
  eq(data.WeeklyGoals.WeeklyRebirth, 1, "web completed weekly rebirth goal stays complete");
  eq(data.Coins, 0, "web no weekly reward for the second rebirth");
  eq(data.RebirthCoins, 4, "web weekly completion bonus is not paid twice in the same week");

  // Monday rollover: progress clears and the bonus can be earned again.
  const wDay = Config.dayNumber(1800000000);
  let wToMonday = (7 - ((wDay - 4) % 7)) % 7;
  if (wToMonday === 0) wToMonday = 7;
  const mondayStart = (wDay + wToMonday) * 86400 - Config.DAILY_DAY_OFFSET;
  clock.t = mondayStart;
  game.enterMine("Mine");
  prepWebBlocks(game.getMineBlocks("Mine"), [0], "Stone");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "web first ore of the new week");
  eq(data.WeeklyGoalWeek, wk + 1, "web weekly goal week rolls over on Monday");
  eq(data.WeeklyGoals.WeeklyMine, 1, "web weekly progress resets to the new week");
  eq(data.WeeklyGoals.WeeklyRebirth, undefined, "web new week clears the completed rebirth goal");
  eq(data.WeeklyBonusWeek, wk, "web new week keeps the old bonus week until it is earned");
  data.WeeklyGoals = { WeeklyMine: 250, WeeklyBoss: 3 };
  data.PickaxePower = Config.maxPickaxePower();
  data.Coins = Config.rebirthCost(data.Rebirths);
  data.RebirthCoins = 0;
  check(game.rebirth(), "web weekly rebirth goal rebirth next week");
  eq(data.WeeklyBonusWeek, wk + 1, "web weekly bonus week moves to the new week");
  eq(data.Coins, 1500, "web next week's rebirth goal pays its 1500 coins");
  eq(data.Rebirths, 3, "web third rebirth happens in the new week");
  eq(data.RebirthCoins, 4, "web third rebirth gives 3 coins plus the weekly completion bonus again");
}
{
  const wk = Config.weekNumber(1800000000);
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  game.setLanguage("en");
  check(game.enterMine("Mine"), "web enter mine for the English weekly goal");
  prepWebBlocks(game.getMineBlocks("Mine"), [0], "Stone");
  data.WeeklyGoalWeek = wk;
  data.WeeklyGoals = { WeeklyMine: 249, WeeklyBoss: 3, WeeklyRebirth: 1 };
  data.Coins = 0;
  data.RebirthCoins = 0;
  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "web English weekly goal ore mined");
  const enMsg = messages[messages.length - 1];
  check(enMsg.includes("Weekly goal complete! Mine 250 ores (+2500 coins)"), "web English weekly goal toast");
  check(enMsg.includes("Weekly goal bonus! +1 Rebirth coin"), "web English weekly bonus toast");
  eq(data.Coins, 2500, "web English weekly goal reward");
  eq(data.RebirthCoins, 1, "web English player gets the weekly bonus coin");
}

// --- web coop bonus ----------------------------------------------------
{
  eq(Config.COOP_SPEED_BONUS, 0.1, "web coop speed bonus constant");
  eq(Config.COOP_LUCK_BONUS, 0.1, "web coop luck bonus constant");
  eq(Config.COOP_SPEED_MIN_OTHERS, 1, "web coop speed bonus starts with one partner");
  eq(Config.COOP_LUCK_MIN_OTHERS, 2, "web coop luck bonus starts with two partners");
  eq(JSON.stringify(Config.coopBonus(0)), JSON.stringify({ Others: 0, SpeedBonus: 0, LuckBonus: 0 }), "web coop zero bonus");
  eq(JSON.stringify(Config.coopBonus(1)), JSON.stringify({ Others: 1, SpeedBonus: 0.1, LuckBonus: 0 }), "web coop one partner bonus");
  eq(JSON.stringify(Config.coopBonus(2)), JSON.stringify({ Others: 2, SpeedBonus: 0.1, LuckBonus: 0.1 }), "web coop two partner bonus");
  eq(Config.coopBonus(-3).Others, 0, "web coop negative others");
  eq(Config.coopBonus(2.9).Others, 2, "web coop others floor");
  check(Math.abs(Config.coopMineCooldown(0, 0) - 0.30) < 1e-9, "web solo cooldown unchanged");
  check(Math.abs(Config.coopMineCooldown(0, 1) - 0.27) < 1e-9, "web coop cooldown is ten percent shorter");
  check(Math.abs(Config.coopMineCooldown(0, 2) - 0.27) < 1e-9, "web coop cooldown caps at one step");
  check(Math.abs(Config.coopLuckChance(0, 0)) < 1e-9, "web solo luck stays zero");
  check(Math.abs(Config.coopLuckChance(0, 1)) < 1e-9, "web one partner gives no luck");
  check(Math.abs(Config.coopLuckChance(0, 2) - 0.10) < 1e-9, "web two partners add ten percent luck");
  check(Math.abs(Config.coopLuckChance(1, 2) - Math.min(1, Config.luckChance(1) + 0.10)) < 1e-9, "web coop luck stacks with shop luck");
  const { game } = newGame();
  eq(JSON.stringify(game.getState().Coop), JSON.stringify({ Others: 0, SpeedBonus: 0, LuckBonus: 0 }), "web single player state reports no coop bonus");
  const { game: coopGame } = newGame({ coopOthers: 2 });
  eq(JSON.stringify(coopGame.getState().Coop), JSON.stringify(Config.coopBonus(2)), "web simulation coop option reports two partners");
  eq(JSON.stringify(newGame({ coopOthers: -4 }).game.getState().Coop), JSON.stringify(Config.coopBonus(0)), "web simulation coop option ignores negative partners");
}

// --- web lucky vein ----------------------------------------------------
{
  eq(Config.LUCKY_VEIN.Id, "LuckyVein", "web lucky vein id");
  eq(Config.LUCKY_VEIN.Duration, 40, "web lucky vein duration");
  eq(Config.LUCKY_VEIN.IntervalMin, 180, "web lucky vein minimum interval");
  eq(Config.LUCKY_VEIN.IntervalMax, 300, "web lucky vein maximum interval");
  eq(Config.LUCKY_VEIN.HealthBase, 30, "web lucky vein base health");
  eq(Config.LUCKY_VEIN.HealthPerRebirth, 10, "web lucky vein health per rebirth");
  eq(Config.LUCKY_VEIN.Color, "#ffd640", "web lucky vein color");
  eq(Config.LUCKY_VEIN.Material, "Neon", "web lucky vein material");
  eq(Config.luckyVeinReward("Mine"), 600, "web main mine lucky vein reward");
  eq(Config.luckyVeinReward("Main"), 600, "web Main alias lucky vein reward");
  eq(Config.luckyVeinReward("Deep"), 2000, "web deep lucky vein reward");
  eq(Config.luckyVeinReward("Lava"), 5000, "web lava lucky vein reward");
  eq(Config.luckyVeinReward("Frost"), 12000, "web frost lucky vein reward");
  eq(Config.luckyVeinReward("Unknown"), Config.LUCKY_VEIN.Reward, "web unknown mine lucky vein reward");
  const { game } = newGame();
  eq(JSON.stringify(game.getState().LuckyVein), JSON.stringify({ Active: false, Area: null, EndsAt: 0 }), "web single player state reports no lucky vein");
}

// --- web mine collection completion rewards ---------------------------
{
  eq(Config.COLLECTION_REWARDS.Mine, 200, "web main mine collection reward");
  eq(Config.COLLECTION_REWARDS.Deep, 4000, "web deep collection reward");
  eq(Config.COLLECTION_REWARDS.Lava, 8000, "web lava collection reward");
  eq(Config.COLLECTION_REWARDS.Frost, 16000, "web frost collection reward");
  eq(Config.collectionReward("Mine"), 200, "web collectionReward main mine");
  eq(Config.collectionReward("Main"), 200, "web collectionReward Main alias");
  eq(Config.collectionReward("Deep"), 4000, "web collectionReward deep");
  eq(Config.collectionReward("Lava"), 8000, "web collectionReward lava");
  eq(Config.collectionReward("Frost"), 16000, "web collectionReward frost");
  eq(Config.collectionReward("Unknown"), 0, "web collectionReward unknown mine");
  eq(Config.mineOres("Mine").length, 5, "web main mine collection ores");
  eq(Config.mineOres("Main").length, 5, "web Main alias collection ores");
  eq(Config.mineOres("Deep").length, 3, "web deep mine collection ores");
  eq(Config.mineOres("Lava").length, 2, "web lava mine collection ores");
  eq(Config.mineOres("Frost").length, 2, "web frost mine collection ores");
  eq(Config.mineOres("Unknown").length, 0, "web unknown mine collection ores");
  eq(Config.mineCollectionDone({ Stone: true, Copper: true, Iron: true, Gold: true, Crystal: true }, "Mine"), true, "web complete main collection");
  eq(Config.mineCollectionDone({ Stone: true, Copper: true, Iron: true, Gold: true }, "Mine"), false, "web incomplete main collection");
  eq(Config.mineCollectionDone(null, "Mine"), false, "web missing discoveries complete nothing");

  const oldSave = Core.sanitize({ Coins: 5, Discoveries: { Obsidian: true, Ruby: true, Diamond: true } });
  eq(oldSave.Coins, 5, "web old save full collection pays no retroactive coins");
  eq(oldSave.CollectionRewards.Deep, true, "web old save full collection is marked as rewarded");
  eq(oldSave.CollectionRewards.Mine, undefined, "web old save incomplete collection stays open");

  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  data.Discoveries = { Stone: true, Copper: true, Iron: true, Gold: true };
  data.CollectionRewards = {};
  data.Coins = 0;
  check(game.enterMine("Mine"), "web enter main mine for collection bonus");
  const blocks = game.getMineBlocks("Mine");
  prepWebBlocks(blocks, [0], "Crystal");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "web mine last main ore");
  eq(data.Coins, 600, "web main collection completion pays discovery reward and bonus once");
  eq(messages[messages.length - 1], "도감 등록! 수정 (+400 코인)\n일반 광산 도감 완성! +200 코인", "web main collection completion toast");
  eq(data.CollectionRewards.Mine, true, "web records the main collection reward");
  eq(JSON.stringify(game.getState().CollectionRewards), JSON.stringify({ Mine: true }), "web state includes claimed collection rewards");
  const notesBefore = messages.length;
  prepWebBlocks(blocks, [1], "Crystal");
  clock.t += 1;
  data.Coins = 0;
  check(game.mineBlockAt("Mine", 1), "web mine another main ore");
  eq(data.Coins, 0, "web main collection bonus pays only once");
  eq(messages.length, notesBefore, "web second main ore sends no collection bonus toast");
}
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  game.setLanguage("en");
  data.Discoveries = { Copper: true, Iron: true, Gold: true, Crystal: true };
  data.CollectionRewards = {};
  data.Coins = 0;
  check(game.enterMine("Mine"), "web enter main mine for English collection bonus");
  const blocks = game.getMineBlocks("Mine");
  prepWebBlocks(blocks, [0], "Stone");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "web mine last main ore in English");
  eq(data.Coins, 210, "web English collection completion pays stone reward and bonus");
  eq(messages[messages.length - 1], "Collection entry! Stone (+10 coins)\nMain Mine collection complete! +200 coins", "web English collection completion toast");
}

// --- web mining combo --------------------------------------------------
{
  Config.MINING_COMBO.AreaRewards = Object.assign({}, COMBO_REWARDS);
  eq(Config.MINING_COMBO.MinRebirths, 1, "web combo unlocks after the first rebirth");
  eq(Config.MINING_COMBO.Window, 4, "web combo window");
  eq(Config.MINING_COMBO.Step, 10, "web combo step");
  eq(Config.miningComboReward("Mine"), 10, "web combo main mine reward");
  eq(Config.miningComboReward("Main"), 10, "web combo Main alias reward");
  eq(Config.miningComboReward("Deep"), 300, "web combo deep reward");
  eq(Config.miningComboReward("Lava"), 1200, "web combo lava reward");
  eq(Config.miningComboReward("Frost"), 5000, "web combo frost reward");
  eq(Config.miningComboReward("Unknown"), 0, "web combo unknown reward");

  const fresh = newGame();
  isolateWebGame(fresh.game, fresh.data, fresh.clock, false);
  Config.MINING_COMBO.AreaRewards = Object.assign({}, COMBO_REWARDS);
  fresh.data.MinerRank = Config.MINER_RANKS.length;
  check(fresh.game.enterMine("Mine"), "web enter mine for combo before rebirth");
  const freshBlocks = fresh.game.getMineBlocks("Mine");
  prepWebBlocks(freshBlocks, Array.from({ length: 10 }, (_, i) => i), "Stone");
  for (let i = 0; i < 10; i++) {
    fresh.clock.t += 0.31;
    check(fresh.game.mineBlockAt("Mine", i), "web pre-rebirth combo ore " + i);
  }
  eq(fresh.data.Coins, 0, "web no combo bonus before the first rebirth");
  eq(fresh.game.getState().Combo.Count, 0, "web state has no combo before the first rebirth");
  check(!fresh.messages.some((m) => m.includes("연속 채굴")), "web no combo toast before the first rebirth");
}
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  Config.MINING_COMBO.AreaRewards = Object.assign({}, COMBO_REWARDS);
  data.MinerRank = Config.MINER_RANKS.length;
  data.Rebirths = 1;
  check(game.enterMine("Mine"), "web enter mine for combo rewards");
  const blocks = game.getMineBlocks("Mine");
  prepWebBlocks(blocks, Array.from({ length: 22 }, (_, i) => i), "Stone");
  for (let i = 0; i < 5; i++) {
    clock.t += 0.31;
    check(game.mineBlockAt("Mine", i), "web combo ore " + i);
  }
  eq(data.Coins, 0, "web five combo gives no bonus yet");
  eq(game.getState().Combo.Count, 5, "web state reports the combo count");
  eq(game.getState().Combo.EndsAt, Math.floor(clock.t) + Config.MINING_COMBO.Window, "web state reports the combo end time");
  check(!messages.some((m) => m.includes("연속 채굴")), "web no combo toast before the step");
  for (let i = 5; i < 10; i++) {
    clock.t += 0.31;
    check(game.mineBlockAt("Mine", i), "web combo ore " + i);
  }
  eq(data.Coins, 10, "web ten combo pays the main mine bonus");
  eq(messages[messages.length - 1], "연속 채굴 10콤보! +10 코인", "web combo toast shows the count and bonus");
  eq(game.getState().Combo.Count, 10, "web state reports the ten combo count");
  clock.t += Config.MINING_COMBO.Window + 0.1;
  check(game.mineBlockAt("Mine", 10), "web combo ore after the window");
  eq(game.getState().Combo.Count, 1, "web combo restarts after the window");
  eq(data.Coins, 10, "web restarted combo pays no bonus");
  clock.t += Config.MINING_COMBO.Window + 0.1;
  eq(game.getState().Combo.Count, 0, "web expired combo clears from state");
  eq(game.getState().Combo.EndsAt, 0, "web expired combo clears the end time");
}
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  Config.MINING_COMBO.AreaRewards = Object.assign({}, COMBO_REWARDS);
  data.MinerRank = Config.MINER_RANKS.length;
  data.Rebirths = 1;
  check(game.enterMine("Mine"), "web enter mine for twenty combo");
  const blocks = game.getMineBlocks("Mine");
  prepWebBlocks(blocks, Array.from({ length: 20 }, (_, i) => i), "Stone");
  for (let i = 0; i < 20; i++) {
    clock.t += 0.31;
    check(game.mineBlockAt("Mine", i), "web twenty combo ore " + i);
  }
  eq(data.Coins, 20, "web twenty combo pays the bonus twice");
  eq(game.getState().Combo.Count, 20, "web state reports the twenty combo count");
  eq(messages[messages.length - 1], "연속 채굴 20콤보! +10 코인", "web second combo milestone toast");
}
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  Config.MINING_COMBO.AreaRewards = Object.assign({}, COMBO_REWARDS);
  game.setLanguage("en");
  data.MinerRank = Config.MINER_RANKS.length;
  data.Rebirths = 1;
  data.VisitedMines = { Deep: true };
  check(game.enterMine("Deep"), "web enter deep mine for English combo");
  const blocks = game.getMineBlocks("Deep");
  prepWebBlocks(blocks, Array.from({ length: 10 }, (_, i) => i), "Obsidian");
  for (let i = 0; i < 10; i++) {
    clock.t += 0.31;
    check(game.mineBlockAt("Deep", i), "web deep combo ore " + i);
  }
  eq(data.Coins, 300, "web deep mine combo pays the deep bonus");
  eq(messages[messages.length - 1], "Mining combo 10! +300 coins", "web English deep combo toast");
  eq(game.getState().Combo.Count, 10, "web English state reports the combo count");
}

// --- web pickaxe skins ------------------------------------------------
{
  eq(Config.DEFAULT_PICKAXE_SKIN, "Default", "web default pickaxe skin id");
  eq(Config.PICKAXE_SKINS.length, 4, "web has four pickaxe skins");
  eq(Config.PICKAXE_SKINS[0].Id, "Default", "web first pickaxe skin is default");
  eq(Config.PICKAXE_SKINS[1].Id, "Gold", "web second pickaxe skin is gold");
  eq(Config.PICKAXE_SKINS[1].Name, "황금 곡괭이", "web gold skin Korean name");
  eq(Config.PICKAXE_SKINS[1].NameEn, "Golden Pickaxe", "web gold skin English name");
  eq(Config.PICKAXE_SKINS[1].Color, "#ffcd50", "web gold skin color");
  eq(Config.PICKAXE_SKINS[2].Id, "Crystal", "web third pickaxe skin is crystal");
  eq(Config.PICKAXE_SKINS[2].Color, "#6ee6ff", "web crystal skin color");
  eq(Config.PICKAXE_SKINS[3].Id, "Star", "web fourth pickaxe skin is starlight");
  eq(Config.PICKAXE_SKINS[3].NameEn, "Starlight Pickaxe", "web starlight skin English name");
  eq(Config.PICKAXE_SKINS[3].Color, "#c4a0ff", "web starlight skin color");
  eq(Config.pickaxeSkinById("Star").Id, "Star", "web skin lookup by id");
  eq(Config.pickaxeSkinById("Rainbow").Id, "Default", "web unknown skin falls back to default");
  eq(Config.pickaxeSkinById().Id, "Default", "web missing skin falls back to default");
  eq(Config.normalizePickaxeSkin("Crystal"), "Crystal", "web skin normalize keeps known id");
  eq(Config.normalizePickaxeSkin("Rainbow"), "Default", "web skin normalize replaces unknown id");
  eq(Config.normalizePickaxeSkin(7), "Default", "web skin normalize replaces non-string id");
  eq(Config.nextPickaxeSkin("Default"), "Gold", "web skin cycle default to gold");
  eq(Config.nextPickaxeSkin("Gold"), "Crystal", "web skin cycle gold to crystal");
  eq(Config.nextPickaxeSkin("Crystal"), "Star", "web skin cycle crystal to star");
  eq(Config.nextPickaxeSkin("Star"), "Default", "web skin cycle star to default");
  eq(Config.nextPickaxeSkin("Rainbow"), "Gold", "web skin cycle unknown starts from default");
  eq(Config.defaultData().PickaxeSkin, "Default", "web default saved pickaxe skin");
  eq(Core.sanitize({ PickaxeSkin: "Gold" }).PickaxeSkin, "Gold", "web sanitize keeps a valid skin");
  eq(Core.sanitize({ PickaxeSkin: "Rainbow" }).PickaxeSkin, "Default", "web sanitize replaces an unknown skin");
  eq(Core.sanitize({ PickaxeSkin: 7 }).PickaxeSkin, "Default", "web sanitize replaces a non-string skin");
  eq(Core.sanitize({}).PickaxeSkin, "Default", "web sanitize defaults the pickaxe skin");
  const { game, data } = newGame();
  eq(game.getState().PickaxeSkin, "Default", "web state starts with the default skin");
  data.PickaxeSkin = "Crystal";
  eq(game.getState().PickaxeSkin, "Crystal", "web state reports the saved skin");
}

// --- web miner rank ----------------------------------------------------
{
  eq(Config.MINER_RANKS.length, 9, "web has nine miner ranks");
  eq(Config.MINER_RANKS[0].Mined, 0, "web first miner rank needs no mining");
  eq(Config.MINER_RANKS[0].Reward, 0, "web first miner rank gives no reward");
  eq(Config.MINER_RANKS[Config.MINER_RANKS.length - 1].NameEn, "Legendary Miner", "web last miner rank");
  eq(Config.minerRankIndex(0), 1, "web rank index 0");
  eq(Config.minerRankIndex(24), 1, "web rank index 24");
  eq(Config.minerRankIndex(25), 2, "web rank index 25");
  eq(Config.minerRankIndex(99), 2, "web rank index 99");
  eq(Config.minerRankIndex(100), 3, "web rank index 100");
  eq(Config.minerRankIndex(700), 5, "web rank index 700");
  eq(Config.minerRankIndex(12000), 9, "web rank index 12000");
  eq(Config.minerRankIndex(999999), 9, "web rank index caps");
  eq(Config.defaultData().MinerRank, 1, "web default miner rank");
  eq(Core.sanitize({ MinerRank: 0 }).MinerRank, 1, "web sanitize raises low miner rank");
  eq(Core.sanitize({ MinerRank: -4 }).MinerRank, 1, "web sanitize raises negative miner rank");
  eq(Core.sanitize({ MinerRank: 999 }).MinerRank, 9, "web sanitize caps high miner rank");
  eq(Core.sanitize({}).MinerRank, 1, "web sanitize defaults miner rank");
}
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  data.MinerRank = 1;
  data.Stats.Mined = 24;
  data.Coins = 0;
  check(game.enterMine("Mine"), "web enter mine for miner rank test");
  const blocks = game.getMineBlocks("Mine");
  prepWebBlocks(blocks, [0, 1], "Stone");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "web 25th ore mined");
  eq(data.Stats.Mined, 25, "web mined count reaches the rank threshold");
  eq(data.MinerRank, 2, "web rank promotes at 25 mined");
  eq(data.Coins, 100, "web rank reward paid");
  eq(game.getState().MinerRank, 2, "web state reports the miner rank");
  check(messages[messages.length - 1].split("\n").includes("광부 등급 승급! 견습 광부 (+100 코인)"), "web rank up toast");
  const notesBefore = messages.length;
  clock.t += 1;
  check(game.mineBlockAt("Mine", 1), "web next ore mined after promotion");
  eq(data.MinerRank, 2, "web rank stays after more mining");
  eq(data.Coins, 100, "web rank reward is not paid again");
  eq(messages.length, notesBefore, "web no extra rank toast after the promotion");
}
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  game.setLanguage("en");
  data.MinerRank = 1;
  data.Stats.Mined = 24;
  data.Coins = 0;
  check(game.enterMine("Mine"), "web enter mine for English miner rank test");
  prepWebBlocks(game.getMineBlocks("Mine"), [0], "Stone");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "web English rank mined ore");
  check(messages[messages.length - 1].split("\n").includes("Miner rank up! Apprentice Miner (+100 coins)"), "web English rank up toast");
}
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  data.MinerRank = 1;
  data.Stats.Mined = 350;
  data.Coins = 0;
  check(game.enterMine("Mine"), "web enter mine for miner rank catch-up test");
  prepWebBlocks(game.getMineBlocks("Mine"), [0], "Stone");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "web catch-up mined ore");
  eq(data.MinerRank, 4, "web old save catches up to its mined rank");
  eq(data.Coins, 1200, "web skipped rank rewards are paid");
  const lines = messages[messages.length - 1].split("\n");
  check(lines.includes("광부 등급 승급! 견습 광부 (+100 코인)"), "web catch-up apprentice toast");
  check(lines.includes("광부 등급 승급! 돌깨기 (+300 코인)"), "web catch-up rock breaker toast");
  check(lines.includes("광부 등급 승급! 동굴 탐험가 (+800 코인)"), "web catch-up cave explorer toast");
}

// --- web boss milestone row ------------------------------------------
{
  eq(Ui.bossMilestone.caption("ko"), "보스 누적 보상", "web boss milestone caption");
  eq(Ui.bossMilestone.caption("en"), "Boss Milestones", "web English boss milestone caption");
  eq(JSON.stringify(Ui.bossMilestone.row(0, "ko")), JSON.stringify({
    count: "누적 0번 격파", reward: "다음 +10000 코인", progress: "0 / 5", maxed: false,
  }), "web boss milestone row at zero kills");
  eq(JSON.stringify(Ui.bossMilestone.row(4, "ko")), JSON.stringify({
    count: "누적 4번 격파", reward: "다음 +10000 코인", progress: "4 / 5", maxed: false,
  }), "web boss milestone row before the first reward");
  eq(JSON.stringify(Ui.bossMilestone.row(5, "ko")), JSON.stringify({
    count: "누적 5번 격파", reward: "다음 +30000 코인", progress: "5 / 15", maxed: false,
  }), "web boss milestone row moves to the second reward");
  eq(Ui.bossMilestone.row(15, "ko").reward, "다음 +100000 코인", "web boss milestone third reward preview");
  eq(Ui.bossMilestone.row(15, "ko").progress, "15 / 40", "web boss milestone progress toward the last reward");
  eq(JSON.stringify(Ui.bossMilestone.row(40, "ko")), JSON.stringify({
    count: "누적 40번 격파", reward: "", progress: "모두 달성", maxed: true,
  }), "web max boss milestone row");
  eq(Ui.bossMilestone.row(99, "ko").progress, "모두 달성", "web boss milestone stays maxed after forty kills");
  eq(JSON.stringify(Ui.bossMilestone.row(0, "en")), JSON.stringify({
    count: "0 defeats", reward: "Next +10000 coins", progress: "0 / 5", maxed: false,
  }), "web English boss milestone row");
  eq(Ui.bossMilestone.row(1, "en").count, "1 defeat", "web English boss milestone singular");
  eq(JSON.stringify(Ui.bossMilestone.row(40, "en")), JSON.stringify({
    count: "40 defeats", reward: "", progress: "All done", maxed: true,
  }), "web English max boss milestone row");
  eq(Ui.bossMilestone.row(-3, "ko").count, "누적 0번 격파", "web boss milestone ignores negative kills");
  eq(Ui.bossMilestone.row(null, "ko").count, "누적 0번 격파", "web boss milestone handles missing kills");
}

// --- web new mine unlock notice --------------------------------------
{
  const { game, clock, messages, data } = newGame();
  isolateWebGame(game, data, clock, false);
  function rebirthForUnlock(expected, label) {
    data.PickaxePower = Config.rebirthMinPower(data.Rebirths);
    data.Coins = Config.rebirthCost(data.Rebirths);
    check(game.rebirth(), label + " rebirth succeeds");
    eq(data.Rebirths, expected, label + " rebirth count");
    return messages[messages.length - 1];
  }
  let msg = rebirthForUnlock(1, "unlock first");
  check(msg.split("\n").includes("새 광산 열림: 심층 광산! 로비의 입장 발판에서 들어가 보세요."), "web first rebirth announces the deep mine");
  msg = rebirthForUnlock(2, "unlock second");
  check(!msg.includes("새 광산 열림"), "web second rebirth announces no new mine");
  msg = rebirthForUnlock(3, "unlock third");
  check(msg.split("\n").includes("새 광산 열림: 용암 광산! 로비의 입장 발판에서 들어가 보세요."), "web third rebirth announces the lava mine");
  msg = rebirthForUnlock(4, "unlock fourth");
  check(!msg.includes("새 광산 열림"), "web fourth rebirth announces no new mine");
  msg = rebirthForUnlock(5, "unlock fifth");
  check(msg.split("\n").includes("새 광산 열림: 빙하 광산! 로비의 입장 발판에서 들어가 보세요."), "web fifth rebirth announces the frost mine");
  msg = rebirthForUnlock(6, "unlock sixth");
  check(!msg.includes("새 광산 열림"), "web sixth rebirth announces no new mine");
  data.Language = "en";
  data.Rebirths = 0;
  msg = rebirthForUnlock(1, "English unlock");
  check(msg.split("\n").includes("New mine open: Deep Mine! Enter it from the lobby gate pad."), "web English first rebirth announces the deep mine");
}

// --- web pet system -------------------------------------------------
{
  eq(Config.PET_MAX_LEVEL, 5, "web pet max level");
  eq(Config.PETS.length, 6, "web has six pets");
  eq(Config.PET_EGGS.length, 4, "web has four pet eggs");
  eq(Config.petById("Pebble").Id, "Pebble", "web pet lookup");
  eq(Config.petById("Fake"), null, "web unknown pet lookup");
  eq(Config.petEffectText(Config.petById("Pebble"), 1, "ko"), "광물 판매 코인 +2%", "web Korean sell pet text");
  eq(Config.petEffectText(Config.petById("Mole"), 5, "en"), "Luck +5%p (extra ore)", "web English luck pet text");
  eq(Config.petEffectText(Config.petById("Pebble"), 0, "ko"), "", "web level 0 pet text is blank");

  const clean = Core.sanitize({
    Version: 4, Pets: { Pebble: 9, Mole: 0, Fake: 3, GlowBat: "x" }, EquippedPet: "Pebble",
  }, Config);
  eq(clean.Pets.Pebble, 5, "web sanitize clamps pet level to max");
  eq(clean.Pets.Mole, undefined, "web sanitize drops zero-level pets");
  eq(clean.Pets.Fake, undefined, "web sanitize drops unknown pets");
  eq(clean.Pets.GlowBat, undefined, "web sanitize drops non-number pet levels");
  eq(clean.EquippedPet, "Pebble", "web sanitize keeps an owned equipped pet");
  const cleanUnsynced = Core.sanitize({ Version: 4, Pets: { Mole: 2 }, EquippedPet: "Pebble" }, Config);
  eq(cleanUnsynced.EquippedPet, "", "web sanitize clears an unowned equipped pet");
  const cleanOld = Core.sanitize({ Version: 3 }, Config);
  eq(Object.keys(cleanOld.Pets).length, 0, "web old saves start with no pets");
  eq(cleanOld.EquippedPet, "", "web old saves start with no equipped pet");

  let roll = 0.1;
  const { game, data, messages, clock } = newGame({ rng: () => roll, skipOffline: true });
  isolateWebGame(game, data, clock, false);
  data.Coins = 1000;
  roll = 0.1;
  check(game.hatchPet("StoneEgg"), "web stone egg hatches");
  eq(data.Coins, 850, "web stone egg costs 150 coins");
  eq(data.Pets.Pebble, 1, "web new pet is stored at level 1");
  eq(game.getState().EquippedPet, "", "web new pet is not auto-equipped");
  eq(game.getState().PetSellBonus, 0, "web no pet bonus before equipping");
  eq(game.equipPet("Pebble"), true, "web owned pet equips");
  eq(game.getState().PetSellBonus, 0.02, "web equipped pet adds sell bonus");

  data.Ores = { Gold: 10 };
  const base = Config.stackValue(Config.oreById("Gold"), 10, 1);
  eq(game.sellTotal(), Math.floor(base * 1.02), "web sell total includes pet bonus");

  roll = 0.8;
  data.Coins = 1000;
  game.hatchPet("StoneEgg");
  eq(data.Pets.Mole, 1, "web second egg grants another pet");
  game.hatchPet("StoneEgg");
  eq(data.Pets.Mole, 2, "web duplicate pet raises its level");
  check(messages[messages.length - 1].includes("중복 펫 합성!"), "web duplicate pet notification");
  eq(game.equipPet("Mole"), true, "web luck pet equips");
  eq(game.getState().PetLuckBonus, 0.02, "web level 2 luck pet adds its bonus");
  eq(game.equipPet(""), true, "web pet unequips");
  eq(game.getState().PetSellBonus, 0, "web unequipped pet removes the bonus");
  eq(game.equipPet("FrostOwl"), false, "web cannot equip an unowned pet");

  data.Pets.Pebble = 5;
  data.Coins = 1000;
  roll = 0.1;
  check(game.hatchPet("StoneEgg"), "web max-level hatch still consumes an egg");
  eq(data.Pets.Pebble, 5, "web max-level pet stays at max level");
  eq(data.Coins, 890, "web max-level duplicate refunds 40 coins");
  check(messages[messages.length - 1].includes("최대 레벨입니다"), "web max-level duplicate notification");

  data.Coins = 100000;
  eq(game.hatchPet("DeepEgg"), false, "web rebirth-locked egg is rejected");
  eq(data.Coins, 100000, "web locked egg spends no coins");
  data.Rebirths = 1;
  roll = 0.5;
  check(game.hatchPet("DeepEgg"), "web deep egg hatches after rebirth");
  eq(data.Coins, 98800, "web deep egg costs 1200 coins");
  eq(data.Pets.GlowBat, 1, "web weighted roll grants the expected pet");
  roll = 0.1;

  // 펫 6종 도감 완성 보너스
  data.Pets = {};
  for (const pet of Config.PETS) data.Pets[pet.Id] = 1;
  data.EquippedPet = "Pebble";
  let setState = game.getState();
  eq(setState.PetSetComplete, true, "web state reports complete pet set");
  check(Math.abs(setState.PetSellBonus - 0.07) < 0.0001, "web complete pet set adds sell bonus");
  check(Math.abs(setState.PetLuckBonus - 0.05) < 0.0001, "web complete pet set adds luck bonus");
  delete data.Pets.Mole;
  setState = game.getState();
  eq(setState.PetSetComplete, false, "web missing pet breaks pet set bonuse");
  check(Math.abs(setState.PetSellBonus - 0.02) < 0.0001, "web incomplete pet set removes sell bonus");
  check(Math.abs(setState.PetLuckBonus) < 0.0001, "web incomplete pet set removes luck bonus");
  const findClean = Core.sanitize({ Version: 4, ExplorationFinds: { Deep: true, Lava: false, Frost: "x", Fake: true } }, Config);
  eq(JSON.stringify(findClean.ExplorationFinds), JSON.stringify({ Deep: true }), "web sanitize keeps only true known exploration finds");
}

// --- web mining traits (Gem weak point, Volatile extra ore) ---------
{
  const { game, data, clock, messages } = newGame({ rng: () => 0.99, skipOffline: true });
  isolateWebGame(game, data, clock, true);
  data.PickaxePower = 2;
  data.BagCapacity = 30;
  data.Coins = 0;
  check(game.enterMine("Mine"), "web enter mine for traits");
  const blocks = game.getMineBlocks("Mine");
  const gem = blocks[0];
  gem.oreId = "Crystal";
  gem.health = 10;
  gem.maxHealth = 10;
  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "web gem hit 1");
  eq(gem.health, 8, "web gem normal damage above half");
  check(!gem.weakPointUsed, "web gem weak point unused above half");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "web gem hit 2");
  eq(gem.health, 6, "web gem normal damage at 60 percent");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "web gem hit 3");
  eq(gem.health, 4, "web gem crosses half health");
  eq(gem.weakPointUsed, true, "web gem weak point opens");
  check(gem.weakUntil > clock.t, "web gem weak point stores expiry");
  check(messages[messages.length - 1].includes("약점 노출!"), "web gem weak point toast");
  clock.t = gem.weakUntil + 0.1;
  check(game.mineBlockAt("Mine", 0), "web gem hit 4 after expiry");
  eq(gem.health, 2, "web expired gem weak point deals normal damage");
  clock.t += 1;
  check(game.mineBlockAt("Mine", 0), "web gem final hit");
  eq(data.Ores.Crystal, 1, "web gem ore enters bag");

  data.Ores = {};
  const magma = blocks[1];
  magma.alive = true;
  magma.oreId = "Magma";
  magma.health = 1;
  magma.maxHealth = 1;
  clock.t += 1;
  check(game.mineBlockAt("Mine", 1), "web magma break with space");
  eq(data.Ores.Magma, 2, "web volatile magma grants an extra ore");
  check(messages[messages.length - 1].includes("용암석이 터져 2개를 얻었습니다!"), "web volatile magma toast");

  data.Ores = { Stone: 29 };
  const magmaFull = blocks[2];
  magmaFull.alive = true;
  magmaFull.oreId = "Magma";
  magmaFull.health = 1;
  magmaFull.maxHealth = 1;
  clock.t += 1;
  const beforeFull = messages.length;
  check(game.mineBlockAt("Mine", 2), "web magma break with one slot");
  eq(data.Ores.Magma, 1, "web volatile magma gives no extra ore without space");
  eq(messages.length, beforeFull, "web no volatile toast without space");
}

// --- growth restructure: 20 tiers, abilities, rebirth preview --------
{
  eq(Config.PICKAXE_TIERS.length, 20, "20 pickaxe tiers");
  eq(Config.PICKAXE_UPGRADES.length, 19, "19 pickaxe upgrades");
  eq(Config.pickaxeTierForPower(8), 5, "tier 5 at power 8");
  eq(Config.pickaxeTierForPower(9), 6, "tier 6 at power 9");
  eq(Config.pickaxeTierForPower(23), 20, "tier 20 at power 23");
  eq(Config.pickaxeTierPower(10), 13, "tier 10 power");
  eq(Config.pickaxeTierPower(20), 23, "tier 20 power");
  eq(Config.rebirthMinTier(0), 5, "first rebirth min tier");
  eq(Config.rebirthMinTier(1), 10, "second rebirth min tier");
  eq(Config.rebirthMinTier(3), 15, "fourth rebirth min tier");
  eq(Config.rebirthMinTier(5), 20, "sixth rebirth min tier");
  eq(Config.rebirthMinPower(0), 8, "first rebirth min power");
  eq(Config.rebirthMinPower(1), 13, "second rebirth min power");
  eq(Config.rebirthMinPower(5), 23, "sixth rebirth min power");
  eq(Config.ABILITIES.length, 3, "three abilities");
  eq(Config.abilityById("Prospector").Name, "광부의 눈", "prospector name");
  eq(Config.abilityUnlocked(0, "Prospector"), false, "ability locked before first rebirth");
  eq(Config.abilityUnlocked(1, "Prospector"), true, "ability unlocked after first rebirth");
  const { game, messages, data } = newGame({
    data: {
      Rebirths: 0, PickaxePower: 8, Coins: Config.rebirthCost(0), BagCapacity: 50, Ores: { Stone: 2 },
      TutorialStep: -1, QuestStep: Config.QUESTS.length + 1,
      Achievements: { FirstMine: true, Sell10: true, Sell100: true, Rebirth1: true, Rebirth3: true, Shop1: true, PickaxeMax: true },
    },
  });
  const preview = game.getRebirthPreview();
  eq(preview.Ready, true, "preview ready");
  eq(preview.RequiredTier, 5, "preview required tier 5");
  eq(preview.OresCleared, 2, "preview counts ores");
  eq(preview.ResetBagCapacity, 30, "preview reset bag capacity");
  eq(preview.NextRebirths, 1, "preview next rebirth count");
  eq(preview.ValueBonusAfter, 25, "preview value bonus after");
  check(!game.chooseAbility("Prospector"), "ability blocked before first rebirth");
  check(messages[messages.length - 1].includes("첫 환생 후 특수 능력을 고를 수 있습니다"), "locked ability message");
  check(game.rebirth(), "rebirth succeeds after preview");
  eq(data.SpecialAbility, "", "special ability empty after rebirth");
  check(game.chooseAbility("Prospector"), "choose prospector");
  eq(data.SpecialAbility, "Prospector", "prospector saved");
  check(messages[messages.length - 1].includes("특수 능력 선택: 광부의 눈"), "ability chosen message");
  eq(game.valueMultiplier(), 1 + Config.REBIRTH_VALUE_BONUS + 0.10, "prospector adds value multiplier");
  check(game.chooseAbility("Swift"), "change to swift");
  eq(data.SpecialAbility, "Swift", "swift saved");
  check(game.chooseAbility("Lucky"), "change to lucky");
  eq(data.SpecialAbility, "Lucky", "lucky saved");
  check(!game.chooseAbility("Nope"), "unknown ability rejected");
  data.PickaxePower = 12;
  data.Coins = Config.rebirthCost(1);
  check(!game.rebirth(), "second rebirth blocked below tier 10");
  check(messages[messages.length - 1].includes("곡괭이 10단계(공격력 13)"), "second rebirth requirement message");
  data.PickaxePower = 13;
  check(game.rebirth(), "second rebirth succeeds at tier 10");
  eq(data.Rebirths, 2, "second rebirth count");
  eq(data.SpecialAbility, "Lucky", "special ability kept after second rebirth");
}
// Lucky ability adds luck chance in core mining.
{
  const { game, data } = newGame({
    rng: () => 0.05,
    data: { Rebirths: 1, SpecialAbility: "Lucky", Achievements: { FirstMine: true }, Discoveries: { Stone: true }, TutorialStep: -1, Ores: {} },
  });
  game.enterMine("Mine");
  const b = game.getMineBlocks("Mine")[0];
  b.oreId = "Stone"; b.health = 1;
  check(game.mineBlockAt("Mine", 0), "lucky ability hit lands");
  eq(data.Ores.Stone, 2, "lucky ability adds extra ore chance");
  const locked = newGame({ rng: () => 0.05, data: { Rebirths: 0, SpecialAbility: "Lucky", Achievements: { FirstMine: true }, Discoveries: { Stone: true }, TutorialStep: -1, Ores: {} } });
  locked.game.enterMine("Mine");
  const lb = locked.game.getMineBlocks("Mine")[0];
  lb.oreId = "Stone"; lb.health = 1;
  locked.game.mineBlockAt("Mine", 0);
  eq(locked.data.Ores.Stone, 1, "locked lucky ability gives no extra ore");
}
// UI helpers for abilities and preview text.
{
  const ko = Ui.ability.row(Config.ABILITIES[0], { Rebirths: 0, SpecialAbility: "" }, "ko");
  eq(ko.name, "광부의 눈", "ability row Korean name");
  eq(ko.button, "잠금", "ability locked button");
  eq(ko.unlocked, false, "ability row locked flag");
  const en = Ui.ability.row(Config.ABILITIES[0], { Rebirths: 1, SpecialAbility: "Prospector" }, "en");
  eq(en.name, "Prospector's Eye", "ability row English name");
  eq(en.button, "Selected", "ability selected button");
  eq(en.selected, true, "ability selected flag");
  const pick = Ui.ability.row(Config.ABILITIES[1], { Rebirths: 1, SpecialAbility: "" }, "ko");
  eq(pick.button, "선택", "ability choose button");
  eq(Ui.ability.title("ko"), "특수 능력", "ability section title");
  eq(Ui.ability.hint("en"), "Choose after first rebirth", "ability section hint");
  const pv = Config.rebirthPreview({ Rebirths: 0, PickaxePower: 8, Coins: Config.rebirthCost(0), Ores: { Stone: 2 }, BagCapacity: 50 });
  const view = Ui.rebirth.preview(pv, { Capacity: 50 }, "ko");
  eq(view.title, "환생 미리보기", "preview title");
  eq(view.ready, true, "preview UI ready flag");
  eq(view.confirm, "환생하기", "preview confirm label");
  eq(view.requirement, "준비 완료 · 일반 광산 기준 곡괭이 5단계", "preview ready requirement");
  check(view.text.includes("환생 0회차 → 1회차"), "preview text rebirth count");
  check(view.text.includes("· 가방 50칸 → 30칸 · 광물 2개 제거"), "preview text bag reset");
  check(view.text.includes("· 환생 상점 · 특수 능력 · 도감 · 업적"), "preview text kept items");
  const blocked = Config.rebirthPreview({ Rebirths: 1, PickaxePower: 8, Coins: 0, RebirthShop: {} });
  const blockedView = Ui.rebirth.preview(blocked, { Capacity: 30 }, "en");
  eq(blockedView.ready, false, "blocked preview not ready");
  eq(blockedView.requirement, "Pickaxe tier 10 required (current tier 5) · Need 45,000 more coins", "blocked preview requirement");
  eq(blockedView.text.includes("Rebirth 1 → 2"), true, "English preview text");
}

console.log("WEB TESTS PASSED: " + passed);
