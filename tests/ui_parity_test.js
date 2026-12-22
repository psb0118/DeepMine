// Node checks that HUD texts and displayed values in web/ui.js match src/Client.lua.
const assert = require("assert");
const fs = require("fs");
const path = require("path");
const Config = require("../web/config.js");
const Core = require("../web/core.js");
global.window = { DeepMineConfig: Config, DeepMineCore: Core };
const Ui = require("../web/ui.js");

const ROOT = path.join(__dirname, "..");
const clientLua = fs.readFileSync(path.join(ROOT, "src/Client.lua"), "utf8");
const uiSource = fs.readFileSync(path.join(ROOT, "web/ui.js"), "utf8");
const DEFAULTS = Config.defaultData();
const clientLiterals = luaLiterals(clientLua);

let passed = 0;
function check(cond, label) {
  assert.ok(cond, label);
  passed += 1;
}
function eq(actual, expected, label) {
  assert.deepStrictEqual(actual, expected, label + " (expected " + JSON.stringify(expected) + ", got " + JSON.stringify(actual) + ")");
  passed += 1;
}
function luaOr(value, fallback) { return value == null || value === false ? fallback : value; }

function luaLiterals(src) {
  const out = [];
  const re = /"((?:[^"\\\n]|\\.)*)"/g;
  let m;
  while ((m = re.exec(src))) {
    out.push(m[1].replace(/\\(.)/g, (_, c) => (c === "n" ? "\n" : c === "t" ? "\t" : c)));
  }
  return out;
}
function lit(exact) {
  check(clientLiterals.includes(exact), "Client.lua literal exists: " + exact.replace(/\n/g, "\\n"));
  return exact;
}
function luaRule(re, label) {
  const m = clientLua.match(re);
  if (!m) throw new Error("Client.lua rule not found: " + label);
  passed += 1;
  return m;
}
function fmt(template, args) {
  let i = 0;
  return template.replace(/%%|%\.(\d+)f|%[sdif]/g, (spec, digits) => {
    if (spec === "%%") return "%";
    const value = args[i++];
    if (spec === "%d") return String(Math.floor(value));
    if (spec === "%s") return String(value);
    if (spec === "%f") return String(value);
    return Number(value).toFixed(Number(digits));
  });
}
// Mirrors Client.lua formatNumber: math.floor then insert commas 3 digits at a time.
function luaFormatNumber(value) {
  let text = String(Math.floor(Number(value) || 0));
  while (true) {
    const next = text.replace(/^(-?\d+)(\d\d\d)/, "$1,$2");
    if (next === text) break;
    text = next;
  }
  return text;
}

const baseDefs = {
  Sell: Object.assign({}, Ui.quickTexts.Sell),
  Pickaxe: Object.assign({ Upgrades: Config.PICKAXE_UPGRADES, Stat: "Power", Default: DEFAULTS.PickaxePower }, Ui.quickTexts.Pickaxe),
  Bag: Object.assign({ Upgrades: Config.BAG_UPGRADES, Stat: "Capacity", Default: DEFAULTS.BagCapacity }, Ui.quickTexts.Bag),
};

// --- number format ------------------------------------------------
check(clientLua.includes('text:gsub("^(-?%d+)(%d%d%d)", "%1,%2")'), "Client.lua formatNumber gsub pattern");
check(clientLua.includes('text = tostring(math.floor(tonumber(value) or 0))'), "Client.lua formatNumber floors values");
for (const value of [0, 1, 999, 1000, 1234, 999999, 1000000, 1234567, 999999999, 123456789012, -1, -1234, -1234567, 12.9, "1234", "bad", null, undefined]) {
  eq(Ui.formatNumber(value), luaFormatNumber(value), "formatNumber(" + String(value) + ") matches Client.lua");
}

// --- static labels ------------------------------------------------
const L = Ui.labels;
eq(L.title, lit("DEEP MINE"), "status title matches Client.lua");
eq(L.bag, lit("가방"), "bag title matches Client.lua");
eq(L.close, lit("닫기"), "close button label matches Client.lua");
eq(L.skip, lit("건너뛰기"), "tutorial skip label matches Client.lua");
eq(L.shop, lit("환생 상점"), "shop title matches Client.lua");
eq(L.achievements, lit("업적"), "achievements title matches Client.lua");
eq(L.mineGoals, lit("광산 목표"), "mine goals title matches Client.lua");
eq(L.dailyGoals, lit("일일 목표"), "daily goals title matches Client.lua");
eq(L.collection, lit("광물 도감"), "collection title matches Client.lua");
eq(L.settings, lit("설정"), "settings title matches Client.lua");
eq(L.emptyBag, lit("비어 있음"), "empty bag label matches Client.lua");
eq(L.totalLabel, lit("판매 합계"), "bag total label matches Client.lua");
eq(L.collapse, lit("접기"), "bag collapse label matches Client.lua");
eq(L.expand, lit("펼치기"), "bag expand label matches Client.lua");
eq(L.collectionButton, lit("도감"), "collection button label matches Client.lua");
eq(L.settingsButton, lit("설정"), "settings button label matches Client.lua");
eq(L.shopHint, lit("환생 시 획득"), "shop hint matches Client.lua");
eq(L.menu.sell, lit("판매"), "sell button label matches Client.lua");
eq(L.menu.pickaxe, lit("곡괭이"), "pickaxe button label matches Client.lua");
eq(L.menu.bag, lit("가방"), "bag button label matches Client.lua");
eq(L.menu.daily, lit("일일 보상"), "daily button label matches Client.lua");
eq(L.menu.shop, lit("상점"), "shop button label matches Client.lua");
eq(L.menu.achievements, lit("업적"), "achievements button label matches Client.lua");
eq(L.menu.mineGoals, lit("광산 목표"), "mine goals button label matches Client.lua");
eq(L.menu.dailyGoals, lit("일일 목표"), "daily goals button label matches Client.lua");
eq(L.noneQuest.step, lit("안내 목표"), "no-quest step label matches Client.lua");
eq(L.noneQuest.text, lit("모든 목표 완료!"), "no-quest text matches Client.lua");
eq(L.noneQuest.hint, lit("이제 자유롭게 플레이하세요."), "no-quest hint matches Client.lua");

// --- initial HUD values -------------------------------------------
{
  const init = Ui.initialHud();
  eq(init.questStep, fmt(lit("목표 1 / %d"), [Config.QUESTS.length]), "initial quest step matches Client.lua");
  eq(init.coins, lit("코인 ") + luaFormatNumber(DEFAULTS.Coins), "initial coins label matches Client.lua");
  eq(init.bag, fmt(lit("가방 0 / %d"), [DEFAULTS.BagCapacity]), "initial bag label matches Client.lua");
  eq(init.power, fmt(lit("곡괭이 공격력 %d"), [DEFAULTS.PickaxePower]), "initial power label matches Client.lua");
  eq(init.rebirth, lit("환생 0회 · 광물 가치 +0%"), "initial rebirth label matches Client.lua");
  eq(init.questText, Config.QUESTS[0].Text, "initial quest text comes from first quest");
  eq(init.questReward, fmt(lit("보상 %d 코인"), [Config.QUESTS[0].Reward]), "initial quest reward matches Client.lua");
  eq(init.questHint, Config.QUESTS[0].Hint, "initial quest hint comes from first quest");
  eq(init.shopCoins, lit("환생 코인 ") + luaFormatNumber(DEFAULTS.RebirthCoins), "initial shop coins label matches Client.lua");
  eq(init.sound, lit("소리: 켜짐"), "initial sound toggle matches Client.lua");
  eq(init.effects, lit("효과: 보통"), "initial effects toggle matches Client.lua");
  eq(init.bagTotal, lit("0 코인"), "initial bag total matches Client.lua");
  eq(init.counts.achievements, fmt(lit("%d / %d"), [0, Config.ACHIEVEMENTS.length]), "initial achievements count matches Client.lua");
  eq(init.counts.mineGoals, fmt(lit("%d / %d"), [0, Config.MINE_GOAL_AREAS.length]), "initial mine goals count matches Client.lua");
  eq(init.counts.dailyGoals, fmt(lit("%d / %d"), [0, Config.DAILY_GOALS.length]), "initial daily goals count matches Client.lua");
  eq(init.counts.collection, fmt(lit("%d / %d"), [0, Config.ORES.length]), "initial collection count matches Client.lua");
  eq(Ui.count(3, 11), fmt(lit("%d / %d"), [3, 11]), "panel count format matches Client.lua");
}

// --- status panel values -----------------------------------------
luaRule(/setShownText\(coinsLabel, "코인 " \.\. formatNumber\(state\.Coins or 0\)\)/, "status coins line");
luaRule(/setShownText\(bagLabel, \("가방 %d \/ %d"\):format\(math\.floor\(state\.Used or 0\), math\.floor\(state\.Capacity or 0\)\)\)/, "status bag line");
luaRule(/setShownText\(powerLabel, \("곡괭이 공격력 %d"\):format\(math\.floor\(state\.Power or 1\)\)\)/, "status power line");
luaRule(/local mult = state\.Multiplier or \(1 \+ \(state\.Rebirths or 0\) \* Config\.REBIRTH_VALUE_BONUS\)/, "status multiplier fallback");
luaRule(/local bonus = math\.floor\(\(mult - 1\) \* 100 \+ 0\.5\)/, "status value bonus rounding");
luaRule(/setShownText\(rebirthLabel, \("환생 %d회 · 광물 가치 \+%d%%"\):format\(math\.floor\(state\.Rebirths or 0\), bonus\)\)/, "status rebirth line");
{
  const states = [
    { Coins: 0, Used: 0, Capacity: 30, Power: 1, Rebirths: 0, Multiplier: 1 },
    { Coins: 1234567, Used: 12, Capacity: 50, Power: 2, Rebirths: 1, Multiplier: 1.25 },
    { Coins: 999, Used: 199, Capacity: 200, Power: 8, Rebirths: 3, Multiplier: 1 + 3 * Config.REBIRTH_VALUE_BONUS + 4 * Config.SHOP_VALUE_PER_LEVEL },
    { Coins: 500, Used: 3.9, Capacity: 30.9, Power: 2.9, Rebirths: 1 },
  ];
  for (const s of states) {
    const mult = luaOr(s.Multiplier, 1 + luaOr(s.Rebirths, 0) * Config.REBIRTH_VALUE_BONUS);
    const bonus = Math.floor((mult - 1) * 100 + 0.5);
    const expected = {
      coins: lit("코인 ") + luaFormatNumber(luaOr(s.Coins, 0)),
      bag: fmt(lit("가방 %d / %d"), [Math.floor(luaOr(s.Used, 0)), Math.floor(luaOr(s.Capacity, 0))]),
      power: fmt(lit("곡괭이 공격력 %d"), [Math.floor(luaOr(s.Power, 1))]),
      rebirth: fmt(lit("환생 %d회 · 광물 가치 +%d%%"), [Math.floor(luaOr(s.Rebirths, 0)), bonus]),
    };
    eq(Ui.status(s), expected, "status values match Client.lua for " + JSON.stringify(s));
  }
}

// --- quest panel --------------------------------------------------
luaRule(/setShownText\(questStepLabel, quest\.Label or \("목표 %d \/ %d"\):format\(quest\.Step, quest\.Total\)\)/, "quest step line");
luaRule(/setShownText\(questRewardLabel, \("보상 %d 코인"\):format\(quest\.Reward\)\)/, "quest reward line");
luaRule(/setShownBar\(barFill, math\.clamp\(quest\.Progress \/ quest\.Count, 0, 1\)\)/, "quest bar clamp");
{
  const quest = { Step: 2, Total: Config.QUESTS.length, Text: "테스트 목표", Hint: "테스트 힌트", Progress: 2, Count: 4, Reward: 1234 };
  const expected = {
    step: fmt(lit("목표 %d / %d"), [quest.Step, quest.Total]),
    text: quest.Text,
    reward: fmt(lit("보상 %d 코인"), [quest.Reward]),
    hint: quest.Hint,
    fill: 0.5,
    done: false,
  };
  eq(Ui.quest(quest), expected, "quest panel without Label matches Client.lua");
  eq(Ui.quest(Object.assign({}, quest, { Label: "반복 목표 1 / 6" })).step, "반복 목표 1 / 6", "quest panel uses Label when present");
  eq(Ui.quest(Object.assign({}, quest, { Progress: 99 })).fill, 1, "quest bar caps at 100%");
  eq(Ui.quest(Object.assign({}, quest, { Progress: -5 })).fill, 0, "quest bar floors at 0%");
  eq(Ui.quest(null), {
    step: lit("안내 목표"), text: lit("모든 목표 완료!"), reward: "",
    hint: lit("이제 자유롭게 플레이하세요."), fill: 1, done: true,
  }, "no-quest panel values match Client.lua");
}

// --- quick buttons and quick toasts -------------------------------
const QT = Ui.quickTexts;
eq(QT.Sell.LockedText, lit("판매\n발판 이용"), "sell locked label matches Client.lua");
eq(QT.Sell.Guide, lit("로비의 초록색 판매소 발판을 먼저 이용해 주세요."), "sell guide toast matches Client.lua");
eq(QT.Pickaxe.Name, lit("곡괭이"), "pickaxe quick name matches Client.lua");
eq(QT.Pickaxe.LockedText, lit("곡괭이\n발판 이용"), "pickaxe locked label matches Client.lua");
eq(QT.Pickaxe.Guide, lit("로비의 노란색 곡괭이 강화 발판을 먼저 이용해 주세요."), "pickaxe guide toast matches Client.lua");
eq(QT.Pickaxe.MaxText, lit("곡괭이 MAX"), "pickaxe max label matches Client.lua");
eq(QT.Pickaxe.MaxToast, lit("곡괭이가 이미 최고 단계입니다."), "pickaxe max toast matches Client.lua");
eq(QT.Bag.Name, lit("가방"), "bag quick name matches Client.lua");
eq(QT.Bag.LockedText, lit("가방\n발판 이용"), "bag locked label matches Client.lua");
eq(QT.Bag.Guide, lit("로비의 파란색 가방 강화 발판을 먼저 이용해 주세요."), "bag guide toast matches Client.lua");
eq(QT.Bag.MaxText, lit("가방 MAX"), "bag max label matches Client.lua");
eq(QT.Bag.MaxToast, lit("가방이 이미 최고 단계입니다."), "bag max toast matches Client.lua");
luaRule(/setShownText\(def\.Button, \("%s 강화\\n%s 코인"\):format\(def\.Name, formatNumber\(nextUpgrade\.Cost\)\)\)/, "upgrade button text line");
luaRule(/setShownText\(sell\.Button, quickUnlocked\.Sell and "판매" or sell\.LockedText\)/, "sell button text line");
luaRule(/showToast\(\("코인이 부족합니다\. 필요 %s \/ 보유 %s"\):format\(formatNumber\(nextUpgrade\.Cost\), formatNumber\(coins\)\)\)/, "quick insufficient coins toast line");
{
  eq(Ui.quickButton("Sell", baseDefs.Sell, {}, true), { text: lit("판매"), size: 14, disabled: false }, "sell unlocked button matches Client.lua");
  eq(Ui.quickButton("Sell", baseDefs.Sell, {}, false), { text: lit("판매\n발판 이용"), size: 12, disabled: true }, "sell locked button matches Client.lua");
  eq(Ui.quickButton("Pickaxe", baseDefs.Pickaxe, { Power: 1, Coins: 0 }, false), { text: lit("곡괭이\n발판 이용"), size: 12, disabled: true }, "pickaxe locked button matches Client.lua");
  eq(Ui.quickButton("Bag", baseDefs.Bag, { Capacity: DEFAULTS.BagCapacity, Coins: 0 }, false), { text: lit("가방\n발판 이용"), size: 12, disabled: true }, "bag locked button matches Client.lua");

  const firstUp = Config.PICKAXE_UPGRADES[0];
  const pickText = fmt(lit("%s 강화\n%s 코인"), [lit("곡괭이"), luaFormatNumber(firstUp.Cost)]);
  eq(Ui.quickButton("Pickaxe", baseDefs.Pickaxe, { Power: 1, Coins: firstUp.Cost - 1 }, true), { text: pickText, size: 12, disabled: true }, "pickaxe button without enough coins matches Client.lua");
  eq(Ui.quickButton("Pickaxe", baseDefs.Pickaxe, { Power: 1, Coins: firstUp.Cost }, true), { text: pickText, size: 12, disabled: false }, "pickaxe button with enough coins matches Client.lua");
  const nextPick = Config.PICKAXE_UPGRADES[1];
  eq(Ui.quickButton("Pickaxe", baseDefs.Pickaxe, { Power: Config.PICKAXE_UPGRADES[0].Power, Coins: 1234567 }, true), {
    text: fmt(lit("%s 강화\n%s 코인"), [lit("곡괭이"), luaFormatNumber(nextPick.Cost)]), size: 12, disabled: false,
  }, "pickaxe next upgrade cost uses formatted number");
  eq(Ui.quickButton("Pickaxe", baseDefs.Pickaxe, { Power: Config.maxPickaxePower(), Coins: 999999 }, true), { text: lit("곡괭이 MAX"), size: 13, disabled: true }, "pickaxe max button matches Client.lua");

  const firstBag = Config.BAG_UPGRADES[0];
  const bagText = fmt(lit("%s 강화\n%s 코인"), [lit("가방"), luaFormatNumber(firstBag.Cost)]);
  eq(Ui.quickButton("Bag", baseDefs.Bag, { Capacity: DEFAULTS.BagCapacity, Coins: firstBag.Cost - 1 }, true), { text: bagText, size: 12, disabled: true }, "bag button without enough coins matches Client.lua");
  eq(Ui.quickButton("Bag", baseDefs.Bag, { Capacity: DEFAULTS.BagCapacity, Coins: firstBag.Cost }, true), { text: bagText, size: 12, disabled: false }, "bag button with enough coins matches Client.lua");
  const thirdBag = Config.BAG_UPGRADES[2];
  eq(Ui.quickButton("Bag", baseDefs.Bag, { Capacity: Config.BAG_UPGRADES[1].Capacity, Coins: 1234567 }, true), {
    text: fmt(lit("%s 강화\n%s 코인"), [lit("가방"), luaFormatNumber(thirdBag.Cost)]), size: 12, disabled: false,
  }, "bag next upgrade cost uses formatted number");
  eq(Ui.quickButton("Bag", baseDefs.Bag, { Capacity: Config.BAG_UPGRADES[Config.BAG_UPGRADES.length - 1].Capacity, Coins: 999999 }, true), { text: lit("가방 MAX"), size: 13, disabled: true }, "bag max button matches Client.lua");
}
{
  const poor = function (cost, coins) {
    return fmt(lit("코인이 부족합니다. 필요 %s / 보유 %s"), [luaFormatNumber(cost), luaFormatNumber(coins)]);
  };
  eq(Ui.quickToast("Sell", baseDefs.Sell, { Coins: 0 }, false), lit("로비의 초록색 판매소 발판을 먼저 이용해 주세요."), "sell locked toast matches Client.lua");
  eq(Ui.quickToast("Sell", baseDefs.Sell, { Coins: 0 }, true), null, "unlocked sell has no guide toast");
  const firstPick = Config.PICKAXE_UPGRADES[0];
  eq(Ui.quickToast("Pickaxe", baseDefs.Pickaxe, { Power: 1, Coins: 999999 }, false), lit("로비의 노란색 곡괭이 강화 발판을 먼저 이용해 주세요."), "pickaxe locked toast matches Client.lua");
  eq(Ui.quickToast("Pickaxe", baseDefs.Pickaxe, { Power: 1, Coins: firstPick.Cost - 1 }, true), poor(firstPick.Cost, firstPick.Cost - 1), "pickaxe poor toast matches Client.lua");
  eq(Ui.quickToast("Pickaxe", baseDefs.Pickaxe, { Power: 1, Coins: 1234567 }, true), null, "pickaxe affordable upgrade has no toast");
  eq(Ui.quickToast("Pickaxe", baseDefs.Pickaxe, { Power: Config.maxPickaxePower(), Coins: 0 }, true), lit("곡괭이가 이미 최고 단계입니다."), "pickaxe max toast matches Client.lua");
  const firstBag = Config.BAG_UPGRADES[0];
  eq(Ui.quickToast("Bag", baseDefs.Bag, { Capacity: 30, Coins: 999999 }, false), lit("로비의 파란색 가방 강화 발판을 먼저 이용해 주세요."), "bag locked toast matches Client.lua");
  eq(Ui.quickToast("Bag", baseDefs.Bag, { Capacity: 30, Coins: firstBag.Cost - 1 }, true), poor(firstBag.Cost, firstBag.Cost - 1), "bag poor toast matches Client.lua");
  eq(Ui.quickToast("Bag", baseDefs.Bag, { Capacity: 30, Coins: firstBag.Cost }, true), null, "bag affordable upgrade has no toast");
  eq(Ui.quickToast("Bag", baseDefs.Bag, { Capacity: 200, Coins: 0 }, true), lit("가방이 이미 최고 단계입니다."), "bag max toast matches Client.lua");
}

// --- bag panel ----------------------------------------------------
const bagStep = Number(luaRule(/local rowsHeight = math\.max\(shown, 1\) \* (\d+)/, "bag row height")[1]);
const bagBaseRule = luaRule(/local totalY = (\d+) \+ rowsHeight \+ (\d+)/, "bag total row position");
const bagBottomPad = Number(luaRule(/bagExpandedHeight = totalY \+ (\d+)/, "bag expanded height")[1]);
const bagInitialHeight = Number(luaRule(/local bagExpandedHeight = (\d+)/, "initial bag height")[1]);
const bagCollapsedHeight = Number(luaRule(/bagCollapsed and (\d+) or bagExpandedHeight/, "collapsed bag height")[1]);
eq(Ui.bag.count(1), lit("×") + 1, "bag row count matches Client.lua");
eq(Ui.bag.count(42), lit("×") + 42, "bag row count 42 matches Client.lua");
eq(Ui.bag.count(1234), lit("×") + 1234, "bag row count has no commas, like Client.lua");
for (const value of [0, 2, 110, 12345, 1234567]) {
  eq(Ui.bag.value(value), luaFormatNumber(value) + lit(" 코인"), "bag row value " + value + " matches Client.lua");
  eq(Ui.bag.total(value), luaFormatNumber(value) + lit(" 코인"), "bag total " + value + " matches Client.lua");
}
eq(Ui.bag.total(0), lit("0 코인"), "empty bag total matches Client.lua");
eq(Ui.bag.toggle(false), lit("접기"), "expanded bag toggle label matches Client.lua");
eq(Ui.bag.toggle(true), lit("펼치기"), "collapsed bag toggle label matches Client.lua");
for (const shown of [0, 1, 3, 12]) {
  const rowsHeight = Math.max(shown, 1) * bagStep;
  const totalY = Number(bagBaseRule[1]) + rowsHeight + Number(bagBaseRule[2]);
  const expandedHeight = totalY + bagBottomPad;
  eq(Ui.bag.layout(shown, false), {
    rowsHeight: rowsHeight, totalY: totalY, expandedHeight: expandedHeight, height: expandedHeight,
  }, "bag layout for " + shown + " rows matches Client.lua");
  eq(Ui.bag.layout(shown, true).height, bagCollapsedHeight, "collapsed bag height matches Client.lua");
}
eq(Ui.bag.layout(0, false).expandedHeight, bagInitialHeight, "initial bag height matches Client.lua");
{
  const stone = Config.oreById("Stone");
  const value = Config.stackValue(stone, 2, 1.25);
  eq(Ui.bag.value(value), luaFormatNumber(value) + lit(" 코인"), "stone stack value display matches Client.lua");
}

// --- shop panel ---------------------------------------------------
luaRule(/setShownText\(shopCoinLabel, "환생 코인 " \.\. formatNumber\(coins\)\)/, "shop coins line");
luaRule(/local level = math\.clamp\(math\.floor\(tonumber\(levels\[item\.Id\]\) or 0\), 0, item\.MaxLevel\)/, "shop level clamp");
luaRule(/setShownText\(row\.Level, \("%d \/ %d"\):format\(level, item\.MaxLevel\)\)/, "shop level line");
luaRule(/setShownText\(row\.Effect, Config\.shopEffectText\(item\.Id, math\.max\(level, 1\)\)\)/, "shop effect line");
luaRule(/setShownText\(row\.Button, "최고 단계"\)/, "shop max button line");
luaRule(/setShownText\(row\.Button, formatNumber\(cost\) \.\. " 환생 코인"\)/, "shop cost button line");
for (const coins of [0, 12, 1234, 1234567]) {
  eq(Ui.shop.coins(coins), lit("환생 코인 ") + luaFormatNumber(coins), "shop coins " + coins + " matches Client.lua");
}
for (const item of Config.REBIRTH_SHOP) {
  const base = { RebirthCoins: 0, Shop: {} };
  eq(Ui.shop.row(item, base), {
    level: fmt(lit("%d / %d"), [0, item.MaxLevel]),
    effect: Config.shopEffectText(item.Id, 1),
    buy: luaFormatNumber(Config.shopCost(item, 0)) + lit(" 환생 코인"),
    disabled: true,
  }, item.Id + " level 0 row matches Client.lua");
  const level = item.MaxLevel > 1 ? 1 : 0;
  const cost = Config.shopCost(item, level);
  const richState = { RebirthCoins: cost, Shop: {} };
  richState.Shop[item.Id] = level;
  eq(Ui.shop.row(item, richState), {
    level: fmt(lit("%d / %d"), [level, item.MaxLevel]),
    effect: Config.shopEffectText(item.Id, Math.max(level, 1)),
    buy: luaFormatNumber(cost) + lit(" 환생 코인"),
    disabled: false,
  }, item.Id + " affordable row matches Client.lua");
  const poorState = { RebirthCoins: cost - 1, Shop: {} };
  poorState.Shop[item.Id] = level;
  eq(Ui.shop.row(item, poorState).disabled, true, item.Id + " row disabled without enough rebirth coins");
  const maxState = { RebirthCoins: 999999, Shop: {} };
  maxState.Shop[item.Id] = item.MaxLevel;
  eq(Ui.shop.row(item, maxState), {
    level: fmt(lit("%d / %d"), [item.MaxLevel, item.MaxLevel]),
    effect: Config.shopEffectText(item.Id, Math.max(item.MaxLevel, 1)),
    buy: lit("최고 단계"),
    disabled: true,
  }, item.Id + " max row matches Client.lua");
  const overState = { RebirthCoins: 0, Shop: {} };
  overState.Shop[item.Id] = item.MaxLevel + 5;
  eq(Ui.shop.row(item, overState).level, fmt(lit("%d / %d"), [item.MaxLevel, item.MaxLevel]), item.Id + " level clamps at MaxLevel");
  const underState = { RebirthCoins: 0, Shop: {} };
  underState.Shop[item.Id] = -3;
  eq(Ui.shop.row(item, underState).level, fmt(lit("%d / %d"), [0, item.MaxLevel]), item.Id + " level clamps at 0");
}

// --- achievements panel -------------------------------------------
luaRule(/local progress = math\.clamp\(math\.floor\(Config\.achievementProgress\(data, achievement\)\), 0, achievement\.Goal\)/, "achievement progress clamp");
luaRule(/setShownText\(row\.Progress, \("%d \/ %d"\):format\(progress, achievement\.Goal\)\)/, "achievement progress line");
luaRule(/setShownText\(achievementCountLabel, \("%d \/ %d"\):format\(doneCount, #Config\.ACHIEVEMENTS\)\)/, "achievement count line");
{
  const dataLike = {
    Stats: { Mined: 150, Sold: 12 }, PickaxePower: 3, BagCapacity: 80, Rebirths: 1,
    RebirthShop: { Speed: 1, Value: 2 }, Discoveries: { Stone: true, Copper: true }, FoundTreasures: { Deep: true },
  };
  const dataHigh = { Stats: { Mined: 999999, Sold: 999999 }, PickaxePower: 150, BagCapacity: 200, Rebirths: 9, RebirthShop: { Speed: 5, Value: 5, Luck: 5, AutoSell: 1, AutoMine: 3, Reach: 5, RebirthGain: 5, MiningSpeed: 5, OfflineGain: 5 }, Discoveries: {}, FoundTreasures: {} };
  for (const achievement of Config.ACHIEVEMENTS) {
    eq(Ui.achievement.reward(achievement.Reward), fmt(lit("+%d 코인"), [achievement.Reward]), achievement.Id + " reward label matches Client.lua");
    eq(Ui.achievement.progress(achievement, true, dataLike), { text: lit("완료"), done: true }, achievement.Id + " completed text matches Client.lua");
    const progress = Math.min(achievement.Goal, Math.max(0, Math.floor(Config.achievementProgress(dataLike, achievement))));
    eq(Ui.achievement.progress(achievement, false, dataLike), { text: fmt(lit("%d / %d"), [progress, achievement.Goal]), done: false }, achievement.Id + " progress text matches Client.lua");
    const high = Math.min(achievement.Goal, Math.max(0, Math.floor(Config.achievementProgress(dataHigh, achievement))));
    eq(Ui.achievement.progress(achievement, false, dataHigh).text, fmt(lit("%d / %d"), [high, achievement.Goal]), achievement.Id + " progress caps at Goal");
  }
}

// --- mine goals panel ---------------------------------------------
luaRule(/if progress >= goal\.Count then doneCount \+= 1 end/, "mine goal done count before lock check");
luaRule(/setShownText\(row\.Progress, \("환생 %d회 후"\):format\(info\.Required\)\)/, "mine goal locked line");
luaRule(/setShownText\(row\.Progress, \("%d \/ %d"\):format\(progress, goal\.Count\)\)/, "mine goal progress line");
luaRule(/setShownText\(mineGoalsCountLabel, \("%d \/ %d"\):format\(doneCount, #Config\.MINE_GOAL_AREAS\)\)/, "mine goals count line");
for (const info of Config.MINE_GOAL_AREAS) {
  const goal = Config.MINE_GOALS[info.Id][0];
  eq(Ui.mineGoal.row(info, goal, 0, 0), {
    done: false, fill: 0, text: fmt(lit("환생 %d회 후"), [info.Required]), state: "locked",
  }, info.Id + " locked row matches Client.lua");
  eq(Ui.mineGoal.row(info, goal, goal.Count, 0), {
    done: true, fill: 0, text: fmt(lit("환생 %d회 후"), [info.Required]), state: "locked",
  }, info.Id + " completed but locked row still counts done, like Client.lua");
  eq(Ui.mineGoal.row(info, goal, 1, info.Required), {
    done: false, fill: 1 / goal.Count, text: fmt(lit("%d / %d"), [1, goal.Count]), state: "progress",
  }, info.Id + " partial row matches Client.lua");
  const doneRow = { done: true, fill: 1, text: lit("완료"), state: "done" };
  eq(Ui.mineGoal.row(info, goal, goal.Count, info.Required), doneRow, info.Id + " complete row matches Client.lua");
  eq(Ui.mineGoal.row(info, goal, goal.Count + 10, info.Required), doneRow, info.Id + " progress above Count counts as complete");
  eq(Ui.mineGoal.row(info, goal, -5, info.Required).text, fmt(lit("%d / %d"), [0, goal.Count]), info.Id + " negative progress clamps at 0");
}
{
  const saved = {};
  for (const info of Config.MINE_GOAL_AREAS) {
    const goal = Config.MINE_GOALS[info.Id][0];
    saved[goal.Id] = goal.Count;
  }
  saved[Config.MINE_GOALS[Config.MINE_GOAL_AREAS[0].Id][0].Id] = 0;
  let doneCount = 0;
  for (const info of Config.MINE_GOAL_AREAS) {
    const goal = Config.MINE_GOALS[info.Id][0];
    if (Ui.mineGoal.row(info, goal, saved[goal.Id], 0).done) doneCount += 1;
  }
  eq(doneCount, Config.MINE_GOAL_AREAS.length - 1, "mine goal count includes completed goals even when locked");
  eq(Ui.count(doneCount, Config.MINE_GOAL_AREAS.length), fmt(lit("%d / %d"), [doneCount, Config.MINE_GOAL_AREAS.length]), "mine goals count label matches Client.lua");
}

// --- daily goals panel --------------------------------------------
luaRule(/setShownText\(row\.Progress, \("진행 %d \/ %d"\):format\(progress, goal\.Count\)\)/, "daily goal progress line");
luaRule(/setShownText\(row\.Progress, "완료"\)/, "daily goal complete line");
luaRule(/setShownText\(dailyGoalsCountLabel, \("%d \/ %d"\):format\(doneCount, #Config\.DAILY_GOALS\)\)/, "daily goals count line");
for (const goal of Config.DAILY_GOALS) {
  eq(Ui.dailyGoal.row(goal, 0), {
    text: fmt(lit("진행 %d / %d"), [0, goal.Count]), fill: 0, done: false,
  }, goal.Id + " zero progress row matches Client.lua");
  const partial = goal.Count > 1 ? goal.Count - 1 : 0;
  eq(Ui.dailyGoal.row(goal, partial), {
    text: fmt(lit("진행 %d / %d"), [partial, goal.Count]), fill: partial / goal.Count, done: false,
  }, goal.Id + " partial row matches Client.lua");
  const doneRow = { text: lit("완료"), fill: 1, done: true };
  eq(Ui.dailyGoal.row(goal, goal.Count), doneRow, goal.Id + " complete row matches Client.lua");
  eq(Ui.dailyGoal.row(goal, goal.Count + 5), doneRow, goal.Id + " progress above Count counts as complete");
  eq(Ui.dailyGoal.row(goal, -2), {
    text: fmt(lit("진행 %d / %d"), [0, goal.Count]), fill: 0, done: false,
  }, goal.Id + " negative progress clamps at 0");
}

// --- collection panel ---------------------------------------------
luaRule(/label\(row, "Reward", \("첫 발견 \+%d 코인"\):format\(ore\.DiscoverReward or 0\)/, "collection reward label");
luaRule(/setShownText\(statusLabel, "발견"\)/, "collection found line");
luaRule(/setShownText\(statusLabel, "미발견"\)/, "collection not found line");
luaRule(/setShownText\(collectionCountLabel, \("%d \/ %d"\):format\(count, #Config\.ORES\)\)/, "collection count line");
for (const ore of Config.ORES) {
  eq(Ui.collection.reward(ore.DiscoverReward), fmt(lit("첫 발견 +%d 코인"), [luaOr(ore.DiscoverReward, 0)]), ore.Id + " collection reward matches Client.lua");
}
eq(Ui.collection.reward(undefined), fmt(lit("첫 발견 +%d 코인"), [0]), "collection reward defaults to 0 like Client.lua");
eq(Ui.collection.status(true), lit("발견"), "collection found status matches Client.lua");
eq(Ui.collection.status(false), lit("미발견"), "collection not found status matches Client.lua");

// --- settings panel -----------------------------------------------
luaRule(/setShownText\(soundToggle, soundMuted and "소리: 꺼짐" or "소리: 켜짐"\)/, "sound toggle label line");
luaRule(/setShownText\(effectsToggle, effectsReduced and "효과: 줄이기" or "효과: 보통"\)/, "effects toggle label line");
luaRule(/showToast\(soundMuted and "소리를 껐습니다\." or "소리를 켰습니다\."\)/, "sound toggle toast line");
luaRule(/showToast\(effectsReduced and "화면 효과를 줄였습니다\." or "화면 효과를 보통으로 되돌렸습니다\."\)/, "effects toggle toast line");
eq(Ui.settings.sound(false), lit("소리: 켜짐"), "sound on label matches Client.lua");
eq(Ui.settings.sound(true), lit("소리: 꺼짐"), "sound off label matches Client.lua");
eq(Ui.settings.effects(false), lit("효과: 보통"), "effects normal label matches Client.lua");
eq(Ui.settings.effects(true), lit("효과: 줄이기"), "effects reduced label matches Client.lua");
eq(Ui.settings.soundToast(true), lit("소리를 껐습니다."), "sound off toast matches Client.lua");
eq(Ui.settings.soundToast(false), lit("소리를 켰습니다."), "sound on toast matches Client.lua");
eq(Ui.settings.effectsToast(true), lit("화면 효과를 줄였습니다."), "effects reduced toast matches Client.lua");
eq(Ui.settings.effectsToast(false), lit("화면 효과를 보통으로 되돌렸습니다."), "effects normal toast matches Client.lua");

// --- tutorial text ------------------------------------------------
luaRule(/text = \("튜토리얼: %s"\):format\(tutorialStep\.Text\)/, "tutorial step text line");
luaRule(/text = \("튜토리얼: %s"\):format\(quest\.Text\)/, "tutorial quest fallback line");
luaRule(/text = "튜토리얼: 자유롭게 플레이하세요"/, "tutorial free play line");
for (let i = 0; i < Config.TUTORIAL_STEPS.length; i++) {
  eq(Ui.tutorial({ TutorialStep: i, Quest: { Text: "무시" } }), fmt(lit("튜토리얼: %s"), [Config.TUTORIAL_STEPS[i].Text]), "tutorial step " + i + " matches Client.lua");
}
eq(Ui.tutorial({ TutorialStep: Config.TUTORIAL_STEPS.length, Quest: { Text: "반복 목표" } }), fmt(lit("튜토리얼: %s"), ["반복 목표"]), "tutorial falls back to quest text like Client.lua");
eq(Ui.tutorial({ TutorialStep: Config.TUTORIAL_STEPS.length }), lit("튜토리얼: 자유롭게 플레이하세요"), "tutorial free play text matches Client.lua");
eq(Ui.tutorial({ TutorialStep: -1, Quest: { Text: "반복 목표" } }), null, "negative tutorial step hides tutorial");
eq(Ui.tutorial({}), null, "missing tutorial step hides tutorial");
eq(Ui.tutorial(null), null, "null state hides tutorial");

// --- welcome toast, timings, colors -------------------------------
eq(Ui.welcome, lit("DEEP MINE에 오신 것을 환영합니다! 빛 기둥을 따라가 광물을 채굴해 보세요."), "welcome toast matches Client.lua");
const fadeSec = Number(luaRule(/task\.delay\(([\d.]+), function\(\)\s*\n\s*if toast == t and toastVersion == version and t\.Parent then/, "toast fade delay")[1]);
const hideSec = Number(luaRule(/task\.delay\(([\d.]+), function\(\)\s*\n\s*if toast == t and toastVersion == version then/, "toast hide delay")[1]);
eq(Ui.toastTimes.fadeMs, fadeSec * 1000, "toast fade delay matches Client.lua");
eq(Ui.toastTimes.hideMs, hideSec * 1000, "toast hide delay matches Client.lua");

const colorNames = { panelBg: "PANEL_BG", accent: "ACCENT", text: "TEXT_COLOR", muted: "MUTED", gold: "GOLD", violet: "VIOLET", green: "GREEN" };
for (const key of Object.keys(colorNames)) {
  const rgb = luaRule(new RegExp("local " + colorNames[key] + " = Color3\\.fromRGB\\((\\d+), (\\d+), (\\d+)\\)"), "Client.lua color " + colorNames[key]);
  const hex = "#" + [rgb[1], rgb[2], rgb[3]].map((n) => Number(n).toString(16).padStart(2, "0")).join("");
  eq(Ui.colors[key], hex, "HUD color " + key + " matches Client.lua " + colorNames[key]);
}
{
  const rowRgb = luaRule(/local PANEL_ROW = Color3\.fromRGB\((\d+), (\d+), (\d+)\)/, "Client.lua PANEL_ROW color");
  const m = Ui.colors.panelRow.match(/^rgba\((\d+),(\d+),(\d+),([\d.]+)\)$/);
  check(!!m, "panelRow color is rgba");
  eq([m[1], m[2], m[3]], [rowRgb[1], rowRgb[2], rowRgb[3]], "panelRow RGB matches Client.lua PANEL_ROW");
  luaRule(/row\.BackgroundTransparency = 0\.35/, "panel row transparency");
  eq(Number(m[4]), 1 - 0.35, "panelRow alpha matches Client.lua transparency");
}

// --- HUD rendering uses the shared text helpers -------------------
for (const call of ["HudText.initialHud(", "HudText.status(", "HudText.quest(", "HudText.quickButton(", "HudText.quickToast(", "HudText.bag.", "HudText.shop.", "HudText.achievement.", "HudText.mineGoal.", "HudText.dailyGoal.", "HudText.collection.", "HudText.settings.", "HudText.tutorial("]) {
  check(uiSource.includes(call), "web/ui.js uses " + call);
}

console.log("UI PARITY TESTS PASSED: " + passed);
