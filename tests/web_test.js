// Node checks for the browser preview logic (web/config.js + web/core.js).
const assert = require("assert");
const Config = require("../web/config.js");
const Core = require("../web/core.js");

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
eq(Config.DAILY_GOALS.length, 3, "3 daily goals");
eq(Config.defaultData().BagCapacity, 30, "default bag capacity");
eq(Config.defaultData().PickaxePower, 1, "default power");
eq(Config.stackValue(Config.oreById("Gold"), 2, 1), 110, "gold stack value");
eq(Config.maxPickaxePower(), 8, "max pickaxe power");
eq(Config.rebirthCost(0), 1500, "rebirth cost 0");
eq(Config.rebirthCost(2), 4500, "rebirth cost 2");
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

// --- mining, cooldown, respawn, quest, goals -------------------------
{
  const { game, clock, messages, data } = newGame();
  check(game.markStation("Sell"), "pad marks station used");
  check(!game.markStation("Sell"), "station flag stays used");
  check(game.enterMine("Mine"), "enter mine before travel test");
  eq(game.goToStation("Sell"), "sell", "travel returns sell pad key");
  eq(game.getInMine(), null, "travel leaves the mine");
  eq(game.goToStation("Pickaxe"), "pickaxe", "travel returns pickaxe pad key");
  eq(game.goToStation("Bag"), "bag", "travel returns bag pad key");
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
  eq(first.health, 3, "respawned block has full health");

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
  check(messages.some((m) => m.includes("목표 완료! 광물 3개 캐기 (+60 코인)")), "quest complete message");

  // sell from quick button (station already marked used)
  clock.t += 0.31;
  check(game.sell(false), "sell bag");
  eq(data.Ores.Stone, undefined, "bag cleared after sell");
  eq(data.Stats.Sold, 3, "sold stat");
  eq(data.QuestStep, 3, "sell quest complete");
  eq(data.TutorialStep, 2, "tutorial step after sell quest");
  eq(data.DailyGoals.DailySell, 3, "daily sell progress");

  // upgrade pickaxe and bag
  data.Coins = 500;
  check(game.upgradePickaxe(), "buy pickaxe upgrade");
  eq(data.PickaxePower, 2, "pickaxe power 2");
  eq(data.Coins, 500 - 50 + 100 + 200, "pickaxe cost, daily upgrade reward, quest reward");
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
  check(!game.rebirth(), "rebirth blocked below max pickaxe");
  check(messages[messages.length - 1].includes("곡괭이를 최고 단계(공격력 8)"), "rebirth blocked message");

  data.PickaxePower = 8;
  data.Coins = 1500;
  data.Ores = { Stone: 2 };
  const rebCoinsBefore = data.RebirthCoins;
  check(game.rebirth(), "rebirth succeeds");
  eq(data.Rebirths, 1, "rebirth count 1");
  eq(data.RebirthCoins, rebCoinsBefore + 1, "rebirth coin reward");
  eq(data.PickaxePower, 1, "power reset");
  eq(data.BagCapacity, 30, "bag reset");
  eq(Object.keys(data.Ores).length, 0, "bag cleared on rebirth");
  eq(data.QuestStep, 6, "all guide quests done");
  eq(data.TutorialStep, -1, "tutorial ends after guide quests");
  check(data.Coins >= 2000, "rebirth quest reward added");
  check(messages.some((m) => m.includes("환생 완료! 1회차 · 광물 가치 +25% · 환생 코인 +1")), "rebirth message");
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
  eq(messages[messages.length - 1], "Deep Mine unlocks after 1 rebirths.", "English locked mine message");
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
  check(messages.some((m) => m.includes("Quest complete! Mine 3 ores (+60 coins)")), "English quest complete message");
  eq(data.QuestStep, 2, "English run quest step advances");
  check(game.sell(false), "sell bag in English");
  check(messages[messages.length - 1].includes("Sold! Stone 3 → 6 coins"), "English sell message");
  check(!game.sell(false), "empty bag sell fails in English");
  eq(messages[messages.length - 1], "No ores to sell.", "English empty bag message");
  data.Coins = 0;
  check(!game.upgradePickaxe(), "upgrade blocked without coins in English");
  eq(messages[messages.length - 1], "Not enough coins. Need 50 / have 0", "English insufficient coins message");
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
  check(messages[messages.length - 1].includes("To rebirth, upgrade your pickaxe to max (power 8)."), "English rebirth blocked message");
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

console.log("WEB TESTS PASSED: " + passed);
