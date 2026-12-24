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
const cssSource = fs.readFileSync(path.join(ROOT, "web/style.css"), "utf8");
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

// --- mobile HUD layout: tutorial avoids the button rows -------------
{
  const mobileTutorial = Number((cssSource.match(/@media \(max-width: 939px\) \{[\s\S]*?\.tutorial \{ top: (\d+)px; \}/) || [])[1]);
  const mobileFeedback = Number((cssSource.match(/@media \(max-width: 939px\) \{[\s\S]*?\.feedback \{ top: (\d+)px; \}/) || [])[1]);
  const narrowFeedback = Number((cssSource.match(/@media \(max-width: 380px\) and \(min-height: 461px\) \{[\s\S]*?\.feedback \{ top: calc\((\d+)px \+ env\(safe-area-inset-top, 0px\)\); \}/) || [])[1]);
  const mobileToastBottom = Number((cssSource.match(/@media \(max-width: 939px\) \{[\s\S]*?\.toast \{ bottom: (\d+)px; \}/) || [])[1]);
  const mobileHintBottom = Number((cssSource.match(/@media \(max-width: 939px\) \{[\s\S]*?#world-touch-hint \{ bottom: calc\((\d+)px \+ env\(safe-area-inset-bottom, 0px\)\); \}/) || [])[1]);
  const mobilePromptBottom = Number((cssSource.match(/@media \(max-width: 939px\) \{[\s\S]*?#world-prompt \{ bottom: (\d+)px; \}/) || [])[1]);
  const safeTutorial = Number((cssSource.match(/\.tutorial \{ top: calc\((\d+)px \+ env\(safe-area-inset-top, 0px\)\); \}/) || [])[1]);
  const safeFeedback = Number((cssSource.match(/\.feedback \{ top: calc\((\d+)px \+ env\(safe-area-inset-top, 0px\)\); \}/) || [])[1]);
  const landscapeTutorial = Number((cssSource.match(/@media \(max-height: 460px\) and \(orientation: landscape\) \{[\s\S]*?\.tutorial \{ top: (\d+)px; \}/) || [])[1]);
  const landscapeFeedback = Number((cssSource.match(/@media \(max-height: 460px\) and \(orientation: landscape\) \{[\s\S]*?\.feedback \{ top: (\d+)px; \}/) || [])[1]);
  eq(mobileTutorial, 394, "mobile tutorial top moves below the button rows");
  eq(mobileToastBottom, 300, "mobile toast bottom keeps its position");
  eq(mobileHintBottom, 153, "mobile touch hint moves down to leave room for feedback");
  eq(mobilePromptBottom, 160, "mobile world prompt moves above the touch controls");
  const promptCalcs = Array.from(cssSource.matchAll(/#world-prompt \{ bottom: calc\((\d+)px \+ env\(safe-area-inset-bottom, 0px\)\); \}/g)).map(function (m) { return Number(m[1]); });
  check(promptCalcs.indexOf(160) !== -1, "safe-area world prompt bottom matches the mobile prompt bottom");
  check(cssSource.includes("#world-prompt:not([hidden]) ~ #world-touch-hint { display: none !important; }"), "world prompt hides the first-touch hint while visible");
  check(cssSource.includes("#world-touch-hint {\n  display: none;") && cssSource.includes("width: max-content;\n  max-width: min(86vw, 360px);"), "first-touch hint sizes to its text instead of half the screen");
  eq(mobileFeedback, 528, "mobile feedback top stays below the toast and prompt");
  eq(narrowFeedback, 460, "narrow portrait feedback sits between the tutorial and the toast");
  eq(safeTutorial, mobileTutorial, "safe-area tutorial top matches the mobile tutorial top");
  eq(safeFeedback, mobileFeedback, "safe-area feedback top matches the mobile feedback top");
  check(cssSource.includes("@media (max-width: 939px) and (min-height: 461px)"), "safe-area mobile rules do not override the short landscape layout");
  eq(landscapeTutorial, 74, "short landscape keeps its tutorial top");
  eq(landscapeFeedback, 126, "short landscape keeps its feedback top");
  eq(Ui.hudScaleFor(432, 659), (432 - 8) / 524, "432x659 HUD scale uses width");
  eq(Ui.hudScaleFor(1280, 720), 1, "desktop HUD scale is 1");
  eq(Ui.hudScaleFor(200, 640), 0.58, "small HUD scale floors at 0.58");
  const BUTTON_X = 12;
  const BUTTON_Y = 250;
  const BUTTON_W = 86;
  const BUTTON_H = 40;
  const TUTORIAL_W = 420;
  const TUTORIAL_H = 46;
  const FEEDBACK_W = 120;
  const FEEDBACK_H = 36;
  const TOAST_H = 70;
  const HINT_H = 44.4;
  const PROMPT_H = 33;
  const buttonSlots = [
    { id: "Sell", x: 0, y: 0 }, { id: "Upgrade", x: 93, y: 0 }, { id: "Bag", x: 186, y: 0 },
    { id: "ShopBtn", x: 0, y: 48 }, { id: "AchievementsBtn", x: 93, y: 48 }, { id: "Daily", x: 186, y: 48 },
    { id: "DailyGoalsBtn", x: 0, y: 96 }, { id: "GuideBtn", x: 93, y: 96 }, { id: "MineGoalsBtn", x: 186, y: 96 },
  ];
  function overlaps(a, b) {
    return a.left < b.right && a.right > b.left && a.top < b.bottom && a.bottom > b.top;
  }
  for (const [w, h] of [[432, 659], [360, 640], [939, 659], [390, 844]]) {
    const scale = Ui.hudScaleFor(w, h);
    const feedbackTop = (w <= 380 && h >= 461) ? narrowFeedback : mobileFeedback;
    const virtualWidth = w / scale;
    const tutorialWidth = Math.min(TUTORIAL_W, virtualWidth - 16);
    const tutorial = {
      left: (w - tutorialWidth * scale) / 2, right: (w + tutorialWidth * scale) / 2,
      top: mobileTutorial * scale, bottom: (mobileTutorial + TUTORIAL_H) * scale,
    };
    const feedback = {
      left: (w - FEEDBACK_W * scale) / 2, right: (w + FEEDBACK_W * scale) / 2,
      top: feedbackTop * scale, bottom: (feedbackTop + FEEDBACK_H) * scale,
    };
    const toast = {
      left: 0, right: w,
      top: (h / scale - mobileToastBottom - TOAST_H) * scale,
      bottom: (h / scale - mobileToastBottom) * scale,
    };
    const hint = {
      left: 0, right: w,
      top: h - mobileHintBottom - HINT_H, bottom: h - mobileHintBottom,
    };
    const prompt = {
      left: (w - 100 * scale) / 2, right: (w + 100 * scale) / 2,
      top: h - mobilePromptBottom - PROMPT_H, bottom: h - mobilePromptBottom,
    };
    const joy = { left: 18, right: 146, top: h - 150, bottom: h - 22 };
    check(tutorial.bottom <= feedback.top + 1e-6, "tutorial stays above feedback at " + w + "x" + h);
    check(!overlaps(tutorial, toast), "tutorial does not cover the toast at " + w + "x" + h);
    check(!overlaps(toast, hint), "toast does not cover the first-touch hint at " + w + "x" + h);
    check(!overlaps(hint, joy), "first-touch hint stays above the joystick at " + w + "x" + h);
    check(!overlaps(feedback, toast), "feedback does not cover the toast at " + w + "x" + h);
    check(!overlaps(feedback, hint), "feedback does not cover the touch hint at " + w + "x" + h);
    check(!overlaps(feedback, prompt), "feedback does not cover the world prompt at " + w + "x" + h);
    check(!overlaps(toast, prompt), "toast does not cover the world prompt at " + w + "x" + h);
    check(!overlaps(tutorial, prompt), "tutorial does not cover the world prompt at " + w + "x" + h);
    for (const slot of buttonSlots) {
      const button = {
        left: (BUTTON_X + slot.x) * scale, right: (BUTTON_X + slot.x + BUTTON_W) * scale,
        top: (BUTTON_Y + slot.y) * scale, bottom: (BUTTON_Y + slot.y + BUTTON_H) * scale,
      };
      check(!overlaps(tutorial, button), "tutorial does not cover " + slot.id + " at " + w + "x" + h);
    }
  }
  const scale432 = Ui.hudScaleFor(432, 659);
  const menuBottom = (BUTTON_Y + 96 + BUTTON_H) * scale432;
  check(mobileTutorial * scale432 >= menuBottom, "432x659 tutorial starts below the menu button row");
  check(mobileTutorial >= BUTTON_Y + 96 + BUTTON_H, "tutorial top keeps a vertical gap below the button grid");
  const landscapeScale = Ui.hudScaleFor(844, 390);
  check((landscapeTutorial + TUTORIAL_H) * landscapeScale <= BUTTON_Y * landscapeScale, "short landscape tutorial stays above the button grid");
  check(landscapeFeedback >= landscapeTutorial + TUTORIAL_H, "short landscape feedback stays below the tutorial");
}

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
eq(L.hideGuide, lit("숨기기"), "local guide hide label matches Client.lua");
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
eq(L.menu.guide, lit("길잡이"), "guide button label matches Client.lua");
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
  eq(init.pickaxe, "나무 곡괭이 · 1/5단계", "initial pickaxe info matches Client.lua");
  eq(init.area, "위치: 로비", "initial area label matches Client.lua");
  eq(init.areaOres, "광산 입장 발판으로 이동하세요", "initial area ores hint matches Client.lua");
  eq(init.nextArea, "", "initial next area is empty in lobby");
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
luaRule(/setShownText\(pickaxeLabel, pickaxeInfoText\(state\.Power or 1\)\)/, "status pickaxe info line");
luaRule(/local areaTexts = areaInfoTexts\(state\.Area or "Lobby", state\.Rebirths or 0\)/, "status area lookup");
luaRule(/setShownText\(areaLabel, areaTexts\.area\)/, "status area line");
luaRule(/setShownText\(areaOresLabel, areaTexts\.ores\)/, "status area ores line");
luaRule(/setShownText\(nextAreaLabel, areaTexts\.nextArea\)/, "status next area line");
for (const text of [" · Lv ", "단계", "위치: 로비", "Location: Lobby", "광산 입장 발판으로 이동하세요", "Use a mine gate pad to enter", "위치: ", "Location: ", "광물: ", "Ores: ", "최종 구역입니다", "Final area", "다음: %s (입장 가능)", "Next: %s (open)", "다음: %s (환생 %d회 필요)", "Next: %s (Rebirth %d required)"]) {
  lit(text);
}
// 곡괭이 단계는 공격력 경계값마다 이름과 단계 표시를 직접 확인한다.
for (const [power, ko, en] of [
  [1, "나무 곡괭이 · 1/5단계", "Wooden Pickaxe · Lv 1/5"],
  [2, "돌 곡괭이 · 2/5단계", "Stone Pickaxe · Lv 2/5"],
  [3, "철 곡괭이 · 3/5단계", "Iron Pickaxe · Lv 3/5"],
  [5, "금 곡괭이 · 4/5단계", "Golden Pickaxe · Lv 4/5"],
  [8, "다이아 곡괭이 · 5/5단계", "Diamond Pickaxe · Lv 5/5"],
  [2.9, "돌 곡괭이 · 2/5단계", "Stone Pickaxe · Lv 2/5"],
  [0, "나무 곡괭이 · 1/5단계", "Wooden Pickaxe · Lv 1/5"],
  [99, "다이아 곡괭이 · 5/5단계", "Diamond Pickaxe · Lv 5/5"],
]) {
  eq(Ui.pickaxeInfo({ Power: power }, "ko"), ko, "pickaxe info ko for power " + power);
  eq(Ui.pickaxeInfo({ Power: power }, "en"), en, "pickaxe info en for power " + power);
}
// 광산별 위치·광물·다음 구역 문구를 직접 확인한다.
for (const [state, lang, expected] of [
  [{ Area: "Mine", Rebirths: 0 }, "ko", { pickaxe: "나무 곡괭이 · 1/5단계", area: "위치: 일반 광산", areaOres: "광물: 돌, 구리, 철, 금, 수정", nextArea: "다음: 심층 광산 (환생 1회 필요)" }],
  [{ Area: "Deep", Rebirths: 1 }, "en", { pickaxe: "Wooden Pickaxe · Lv 1/5", area: "Location: Deep Mine", areaOres: "Ores: Obsidian, Ruby, Diamond", nextArea: "Next: Lava Mine (Rebirth 3 required)" }],
  [{ Area: "Deep", Rebirths: 3 }, "ko", { pickaxe: "나무 곡괭이 · 1/5단계", area: "위치: 심층 광산", areaOres: "광물: 흑요석, 루비, 다이아", nextArea: "다음: 용암 광산 (입장 가능)" }],
  [{ Area: "Lava", Rebirths: 3 }, "en", { pickaxe: "Wooden Pickaxe · Lv 1/5", area: "Location: Lava Mine", areaOres: "Ores: Magma, Prism", nextArea: "Next: Frost Mine (Rebirth 5 required)" }],
  [{ Area: "Frost", Rebirths: 5 }, "ko", { pickaxe: "나무 곡괭이 · 1/5단계", area: "위치: 빙하 광산", areaOres: "광물: 사파이어, 별빛석", nextArea: "최종 구역입니다" }],
]) {
  const st = Ui.status(state, lang);
  eq({ pickaxe: st.pickaxe, area: st.area, areaOres: st.areaOres, nextArea: st.nextArea }, expected, "area info " + state.Area + " " + lang);
}
{
  const states = [
    { Coins: 0, Used: 0, Capacity: 30, Power: 1, Rebirths: 0, Multiplier: 1, pickaxe: "나무 곡괭이 · 1/5단계" },
    { Coins: 1234567, Used: 12, Capacity: 50, Power: 2, Rebirths: 1, Multiplier: 1.25, pickaxe: "돌 곡괭이 · 2/5단계" },
    { Coins: 999, Used: 199, Capacity: 200, Power: 8, Rebirths: 3, Multiplier: 1 + 3 * Config.REBIRTH_VALUE_BONUS + 4 * Config.SHOP_VALUE_PER_LEVEL, pickaxe: "다이아 곡괭이 · 5/5단계" },
    { Coins: 500, Used: 3.9, Capacity: 30.9, Power: 2.9, Rebirths: 1, pickaxe: "돌 곡괭이 · 2/5단계" },
  ];
  for (const s of states) {
    const mult = luaOr(s.Multiplier, 1 + luaOr(s.Rebirths, 0) * Config.REBIRTH_VALUE_BONUS);
    const bonus = Math.floor((mult - 1) * 100 + 0.5);
    const expected = {
      coins: lit("코인 ") + luaFormatNumber(luaOr(s.Coins, 0)),
      bag: fmt(lit("가방 %d / %d"), [Math.floor(luaOr(s.Used, 0)), Math.floor(luaOr(s.Capacity, 0))]),
      power: fmt(lit("곡괭이 공격력 %d"), [Math.floor(luaOr(s.Power, 1))]),
      rebirth: fmt(lit("환생 %d회 · 광물 가치 +%d%%"), [Math.floor(luaOr(s.Rebirths, 0)), bonus]),
      pickaxe: s.pickaxe,
      area: "위치: 로비", areaOres: "광산 입장 발판으로 이동하세요", nextArea: "",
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
{
  luaRule(/if quest\.Id ~= "Rebirth" then return quest\.Hint or "" end/, "rebirth hint keeps other quest hints");
  luaRule(/return pick\(\("환생까지 %s 코인 남음"\):format\(formatNumber\(remaining\)\), \("%s coins to rebirth"\):format\(formatNumber\(remaining\)\)\)/, "rebirth remaining coin hint line");
  luaRule(/return pick\("곡괭이를 최고 단계까지 강화하세요", "Upgrade your pickaxe to max"\)/, "rebirth max pickaxe hint line");
  const rebirthQuest = { Id: "Rebirth", Step: 5, Total: Config.QUESTS.length, Text: "환생하기", Hint: "보라색 환생 발판에서 길게 누르세요", Progress: 0, Count: 1, Reward: 2000 };
  eq(Ui.quest(rebirthQuest, { Coins: 0, Power: 1, Rebirths: 0 }).hint, fmt(lit("환생까지 %s 코인 남음"), [luaFormatNumber(Config.rebirthCost(0))]), "rebirth hint shows remaining coins");
  eq(Ui.quest(rebirthQuest, { Coins: Config.rebirthCost(0) - 250, Power: 1, Rebirths: 0 }).hint, fmt(lit("환생까지 %s 코인 남음"), [luaFormatNumber(250)]), "rebirth hint updates remaining coins");
  eq(Ui.quest(rebirthQuest, { Coins: Config.rebirthCost(0), Power: 1, Rebirths: 0 }).hint, lit("곡괭이를 최고 단계까지 강화하세요"), "rebirth hint asks for max pickaxe");
  eq(Ui.quest(rebirthQuest, { Coins: Config.rebirthCost(0), Power: Config.maxPickaxePower(), Rebirths: 0 }).hint, rebirthQuest.Hint, "rebirth hint returns to the pad hint when ready");
  eq(Ui.quest(rebirthQuest, { Coins: 0, Power: 1, Rebirths: 1 }).hint, fmt(lit("환생까지 %s 코인 남음"), [luaFormatNumber(Config.rebirthCost(1))]), "rebirth hint uses the current rebirth cost");
  eq(Ui.quest(rebirthQuest, { Coins: 0, Power: 1, Rebirths: 0 }, "en").hint, fmt(lit("%s coins to rebirth"), ["1,500"]), "English rebirth hint shows remaining coins");
  eq(Ui.quest(rebirthQuest, { Coins: Config.rebirthCost(0), Power: 1, Rebirths: 0 }, "en").hint, lit("Upgrade your pickaxe to max"), "English rebirth hint asks for max pickaxe");
  eq(Ui.quest(rebirthQuest, { Coins: Config.rebirthCost(0), Power: Config.maxPickaxePower(), Rebirths: 0 }, "en").hint, rebirthQuest.Hint, "English rebirth hint returns to the pad hint when ready");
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
luaRule(/setShownText\(row\.Effect, Config\.shopEffectText\(item\.Id, math\.max\(level, 1\), language\)\)/, "shop effect line");
luaRule(/setShownText\(row\.Button, pick\("최고 단계", "MAX"\)\)/, "shop max button line");
luaRule(/setShownText\(row\.Button, pick\(formatNumber\(cost\) \.\. " 환생 코인", formatNumber\(cost\) \.\. " Rebirth coins"\)\)/, "shop cost button line");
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
luaRule(/setShownText\(row\.Progress, pick\("완료", "Done"\)\)/, "daily goal complete line");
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
luaRule(/local rewardLabel = label\(row, "Reward", \("첫 발견 \+%d 코인"\):format\(ore\.DiscoverReward or 0\)/, "collection reward label");
luaRule(/setShownText\(statusLabel, pick\("발견", "Found"\)\)/, "collection found line");
luaRule(/setShownText\(statusLabel, pick\("미발견", "Not found"\)\)/, "collection not found line");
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

// --- pinned one-line task banner ----------------------------------
luaRule(/taskText = pick\("자유롭게 플레이하세요", "Play freely"\)/, "tutorial free play line");
luaRule(/text = \("지금 할 일: %s"\):format\(taskText\)/, "tutorial Korean one-line prefix");
luaRule(/text = \("To do: %s"\):format\(taskText\)/, "tutorial English one-line prefix");
luaRule(/text \.\.= \(" \(%d\/%d\)"\):format\(progress, count\)/, "tutorial progress suffix line");
for (let i = 0; i < Config.QUESTS.length; i++) {
  eq(Ui.tutorial({ TutorialStep: i, Quest: { Text: "무시" } }), "지금 할 일: " + Config.QUESTS[i].Text, "tutorial step " + i + " uses the quest text");
  eq(Ui.tutorial({ TutorialStep: i, Quest: { Text: "ignored" } }, "en"), "To do: " + Config.QUESTS[i].TextEn, "English tutorial step " + i + " uses the quest text");
}
const taskPrefix = lit("지금 할 일: %s");
const progressSuffix = lit(" (%d/%d)");
eq(Ui.tutorial({ TutorialStep: 0, Quest: { Text: "광물 3개 캐기", Progress: 1, Count: 3 } }), fmt(taskPrefix, ["광물 3개 캐기"]) + fmt(progressSuffix, [1, 3]), "tutorial shows quest progress");
eq(Ui.tutorial({ TutorialStep: 0, Quest: { Progress: 99, Count: 3 } }), fmt(taskPrefix, [Config.QUESTS[0].Text]) + fmt(progressSuffix, [3, 3]), "tutorial progress clamps high");
eq(Ui.tutorial({ TutorialStep: 0, Quest: { Progress: -1, Count: 3 } }), fmt(taskPrefix, [Config.QUESTS[0].Text]) + fmt(progressSuffix, [0, 3]), "tutorial progress clamps low");
eq(Ui.tutorial({ TutorialStep: 1, Quest: { Progress: 0, Count: 1 } }), fmt(taskPrefix, [Config.QUESTS[1].Text]), "single-count quest has no progress suffix");
eq(Ui.tutorial({ TutorialStep: Config.QUESTS.length, Quest: { Text: "반복 목표", Progress: 2, Count: 10 } }), fmt(taskPrefix, ["반복 목표"]) + fmt(progressSuffix, [2, 10]), "tutorial falls back to quest text with progress");
eq(Ui.tutorial({ TutorialStep: Config.QUESTS.length, Quest: { Text: "반복 목표", Count: 1 } }), fmt(taskPrefix, ["반복 목표"]), "tutorial fallback drops single-count suffix");
eq(Ui.tutorial({ TutorialStep: 0, Quest: { Repeat: true, Progress: 0, Count: 10 } }), fmt(taskPrefix, [Config.QUESTS[0].Text]), "repeat quest progress is ignored while a guide task is pinned");
luaRule(/type\(quest\) == "table" and quest\.Repeat ~= true and tonumber\(quest\.Count\)/, "tutorial ignores repeat quest progress");
eq(Ui.tutorial({ TutorialStep: Config.QUESTS.length }), fmt(taskPrefix, [lit("자유롭게 플레이하세요")]), "tutorial free play text matches Client.lua");
eq(Ui.tutorial({ TutorialStep: -1, Quest: { Text: "반복 목표" } }), null, "negative tutorial step hides banner");
eq(Ui.tutorial({}), null, "missing tutorial step hides banner");
eq(Ui.tutorial(null), null, "null state hides banner");
// --- skipped-tutorial guide button -------------------------------
luaRule(/local guideBtn = makeButton\("GuideBtn", "길잡이", 93, 96/, "guide button sits in the empty button slot");
luaRule(/setShownText\(guideBtn, pick\("길잡이", "Guide"\)\)/, "guide button label follows the language");
luaRule(/if guideOpen and type\(step\) == "number" and step < 0 then/, "local guide hide skips the server request");
luaRule(/setShownText\(tutorialSkip, localGuide and pick\("숨기기", "Hide"\) or pick\("건너뛰기", "Skip"\)\)/, "local guide uses the hide label");
for (const s of [{ TutorialStep: 0, Quest: { Text: "광물 3개 캐기" } }, { TutorialStep: -1 }, null, {}]) {
  eq(Ui.guideAvailable(s), false, "guide button hidden without a skipped quest: " + JSON.stringify(s));
}
eq(Ui.guideAvailable({ TutorialStep: -1, Quest: { Text: "광물 10개 캐기" } }), true, "guide button available after skipping with a quest");
const localQuest = { Text: "광물 10개 캐기", Count: 10, Progress: 2, Repeat: true };
eq(Ui.tutorial({ TutorialStep: -1, Quest: localQuest }, "ko", false), null, "skipped tutorial stays hidden while guide is closed");
eq(Ui.tutorial({ TutorialStep: -1, Quest: localQuest }, "ko", true), "지금 할 일: 광물 10개 캐기 (2/10)", "local guide shows the current repeat quest and progress");
eq(Ui.tutorial({ TutorialStep: -1, Quest: { Text: "Mine 10 ores", Count: 10, Progress: 3, Repeat: true } }, "en", true), "To do: Mine 10 ores (3/10)", "English local guide shows the current quest and progress");
eq(Ui.tutorial({ TutorialStep: -1, Quest: { Text: "환생하기", Count: 1 } }, "ko", true), "지금 할 일: 환생하기", "local guide hides single-count progress");
eq(Ui.tutorial({ TutorialStep: -1 }, "ko", true), null, "local guide hides without a quest");
check(/TextWrapped = false/.test(clientLua), "Client.lua keeps the task banner on one line");
check(/TextTruncate = Enum\.TextTruncate\.AtEnd/.test(clientLua), "Client.lua truncates a long task line");
check(uiSource.includes('hudButton("btn-guide"'), "web HUD has a guide button");
check(uiSource.includes('classList.toggle("has-badge"'), "web daily button uses the availability badge");
luaRule(/dailyBadge\.Visible = state\.DailyAvailable == true/, "daily badge follows the available state");

// --- first-action feedback ----------------------------------------
luaRule(/return pick\("첫 환생 성공!", "First rebirth!"\)/, "first rebirth feedback line");
luaRule(/return pick\("첫 판매 성공!", "First sale!"\)/, "first sale feedback line");
luaRule(/return pick\(\("곡괭이 강화 성공! 공격력 %d"\):format\(power\), \("Pickaxe upgraded! Power %d"\):format\(power\)\)/, "first pickaxe feedback line");
luaRule(/return pick\(\("가방 강화 성공! %d칸"\):format\(capacity\), \("Bag upgraded! %d slots"\):format\(capacity\)\)/, "first bag feedback line");
const feedbackHideSec = Number(luaRule(/task\.delay\(([\d.]+), function\(\)\s*\n\s*if feedbackVersion == version then/, "feedback hide delay")[1]);
eq(Ui.feedbackTimes.hideMs, feedbackHideSec * 1000, "feedback hide delay matches Client.lua");
const fbBase = { Sold: 0, Power: 1, Capacity: 30, Rebirths: 0 };
function fbState(extra) {
  return Object.assign({ Stats: { Sold: 0 }, Power: 1, Capacity: 30, Rebirths: 0 }, extra || {});
}
eq(Ui.feedback(null, fbState(), "ko"), null, "no feedback without previous state");
eq(Ui.feedback(fbBase, null, "ko"), null, "no feedback without next state");
eq(Ui.feedback(fbBase, fbState(), "ko"), null, "no feedback when nothing changed");
eq(Ui.feedback(fbBase, fbState({ Stats: { Sold: 8 } }), "ko"), lit("첫 판매 성공!"), "first sale feedback ko matches Client.lua");
eq(Ui.feedback(fbBase, fbState({ Stats: { Sold: 8 } }), "en"), lit("First sale!"), "first sale feedback en matches Client.lua");
eq(Ui.feedback({ Sold: 8, Power: 1, Capacity: 30, Rebirths: 0 }, fbState({ Stats: { Sold: 9 } }), "ko"), null, "later sale has no first feedback");
eq(Ui.feedback(fbBase, fbState({ Power: 2 }), "ko"), fmt(lit("곡괭이 강화 성공! 공격력 %d"), [2]), "first pickaxe feedback ko matches Client.lua");
eq(Ui.feedback(fbBase, fbState({ Power: 2 }), "en"), fmt(lit("Pickaxe upgraded! Power %d"), [2]), "first pickaxe feedback en matches Client.lua");
eq(Ui.feedback({ Sold: 0, Power: 2, Capacity: 30, Rebirths: 0 }, fbState({ Power: 3 }), "ko"), null, "later pickaxe upgrade has no first feedback");
eq(Ui.feedback(fbBase, fbState({ Capacity: 50 }), "ko"), fmt(lit("가방 강화 성공! %d칸"), [50]), "first bag feedback ko matches Client.lua");
eq(Ui.feedback(fbBase, fbState({ Capacity: 50 }), "en"), fmt(lit("Bag upgraded! %d slots"), [50]), "first bag feedback en matches Client.lua");
eq(Ui.feedback({ Sold: 0, Power: 1, Capacity: 50, Rebirths: 0 }, fbState({ Capacity: 70 }), "ko"), null, "later bag upgrade has no first feedback");
eq(Ui.feedback(fbBase, fbState({ Rebirths: 1 }), "ko"), lit("첫 환생 성공!"), "first rebirth feedback ko matches Client.lua");
eq(Ui.feedback(fbBase, fbState({ Rebirths: 1 }), "en"), lit("First rebirth!"), "first rebirth feedback en matches Client.lua");
eq(Ui.feedback(fbBase, fbState({ Stats: { Sold: 1 }, Rebirths: 1 }), "ko"), lit("첫 환생 성공!"), "rebirth feedback takes priority in one update");
eq(Ui.feedback({ Sold: 3, Power: 1, Capacity: 30, Rebirths: 1 }, fbState({ Stats: { Sold: 3 }, Rebirths: 2 }), "ko"), null, "later rebirth has no first feedback");
eq(Ui.feedback({ Sold: 3, Power: 1, Capacity: 30, Rebirths: 1 }, fbState({ Stats: { Sold: 3 }, Power: 2 }), "ko"), null, "pickaxe upgrade after rebirth has no first feedback");
eq(Ui.feedback({ Sold: 3, Power: 1, Capacity: 30, Rebirths: 1 }, fbState({ Stats: { Sold: 3 }, Capacity: 50 }), "ko"), null, "bag upgrade after rebirth has no first feedback");
eq(Ui.feedbackSnapshot({ Stats: { Sold: 4 }, Power: 3, Capacity: 70, Rebirths: 2 }), { Sold: 4, Power: 3, Capacity: 70, Rebirths: 2 }, "feedback snapshot keeps compared fields");
eq(Ui.feedbackSnapshot({}), { Sold: 0, Power: 1, Capacity: 0, Rebirths: 0 }, "feedback snapshot defaults");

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
for (const call of ["HudText.initialHud(", "HudText.status(", "HudText.quest(", "HudText.quickButton(", "HudText.quickToast(", "HudText.bag.", "HudText.shop.", "HudText.achievement.", "HudText.mineGoal.", "HudText.dailyGoal.", "HudText.collection.", "HudText.settings.", "HudText.tutorial(", "HudText.feedback(", "HudText.feedbackSnapshot("]) {
  check(uiSource.includes(call), "web/ui.js uses " + call);
}


// --- English language parity --------------------------------------
{
  const LEN = Ui.labelsFor("en");
  eq(Ui.labelsFor("ko"), Ui.labels, "labelsFor ko returns the Korean labels");
  eq(Ui.quickTextsFor("ko"), Ui.quickTexts, "quickTextsFor ko returns the Korean quick texts");
  for (const key of ["bag", "close", "skip", "shop", "achievements", "mineGoals", "dailyGoals", "collection", "settings", "emptyBag", "totalLabel", "collapse", "expand", "collectionButton", "settingsButton", "shopHint"]) {
    lit(LEN[key]);
  }
  eq(LEN.bag, "Bag", "English bag label");
  eq(LEN.close, "Close", "English close label");
  eq(LEN.skip, "Skip", "English skip label");
  eq(LEN.shop, "Rebirth Shop", "English shop title");
  eq(LEN.achievements, "Achievements", "English achievements title");
  eq(LEN.mineGoals, "Mine Goals", "English mine goals title");
  eq(LEN.dailyGoals, "Daily Goals", "English daily goals title");
  eq(LEN.collection, "Ore Collection", "English collection title");
  eq(LEN.settings, "Settings", "English settings title");
  eq(LEN.emptyBag, "Empty", "English empty bag label");
  eq(LEN.totalLabel, "Total value", "English bag total label");
  eq(LEN.collapse, "Hide", "English collapse label");
  eq(LEN.expand, "Show", "English expand label");
  eq(LEN.collectionButton, "Book", "English collection button");
  eq(LEN.settingsButton, "Setup", "English settings button");
  eq(LEN.shopHint, "Earned by rebirthing", "English shop hint");
  eq(LEN.menu.sell, "Sell", "English sell button");
  eq(LEN.menu.pickaxe, "Pickaxe", "English pickaxe button");
  eq(LEN.menu.bag, "Bag", "English bag button");
  eq(LEN.menu.daily, "Daily", "English daily button");
  eq(LEN.menu.shop, "Shop", "English shop button");
  eq(LEN.menu.achievements, "Awards", "English achievements button");
  eq(LEN.menu.mineGoals, "Mine Goals", "English mine goals button");
  eq(LEN.menu.dailyGoals, "Daily Goals", "English daily goals button");
  eq(LEN.menu.guide, "Guide", "English guide button");
  eq(LEN.hideGuide, "Hide", "English local guide hide label");
  eq(LEN.noneQuest.step, "Guide", "English no-quest step");
  eq(LEN.noneQuest.text, "All goals complete!", "English no-quest text");
  eq(LEN.noneQuest.hint, "Play freely now.", "English no-quest hint");
}
{
  const init = Ui.initialHud("en");
  eq(init.questStep, "Quest 1 / " + Config.QUESTS.length, "English initial quest step");
  eq(init.coins, "Coins 0", "English initial coins");
  eq(init.bag, "Bag 0 / " + DEFAULTS.BagCapacity, "English initial bag");
  eq(init.power, "Pickaxe power 1", "English initial power");
  eq(init.rebirth, "Rebirth 0 · Ore value +0%", "English initial rebirth");
  eq(init.pickaxe, "Wooden Pickaxe · Lv 1/5", "English initial pickaxe info");
  eq(init.area, "Location: Lobby", "English initial area label");
  eq(init.areaOres, "Use a mine gate pad to enter", "English initial area ores hint");
  eq(init.nextArea, "", "English initial next area is empty in lobby");
  eq(init.questText, Config.QUESTS[0].TextEn, "English initial quest text");
  eq(init.questReward, "+" + Config.QUESTS[0].Reward + " coins", "English initial quest reward");
  eq(init.questHint, Config.QUESTS[0].HintEn, "English initial quest hint");
  eq(init.shopCoins, "Rebirth coins 0", "English initial shop coins");
  eq(init.sound, "Sound: On", "English initial sound toggle");
  eq(init.effects, "Effects: Normal", "English initial effects toggle");
  eq(init.language, "Language: English → 한국어", "English language toggle label");
  eq(init.bagTotal, "0 coins", "English initial bag total");
  for (const text of ["Quest %d / %d", "Coins ", "Bag %d / %d", "Pickaxe power %d", "Rebirth %d · Ore value +%d%%", "+%d coins", "Rebirth coins ", "Sound: On", "Effects: Normal", "Language: English → 한국어"].slice(0, 9)) {
    lit(text);
  }
  check(clientLiterals.includes(" coins"), "Client.lua has English bag value suffix");
}
{
  const s = { Coins: 1234, Used: 2, Capacity: 30, Power: 3, Rebirths: 1, Multiplier: 1.25 };
  eq(Ui.status(s, "en"), {
    coins: "Coins 1,234", bag: "Bag 2 / 30", power: "Pickaxe power 3", rebirth: "Rebirth 1 · Ore value +25%",
    pickaxe: "Iron Pickaxe · Lv 3/5",
    area: "Location: Lobby", areaOres: "Use a mine gate pad to enter", nextArea: "",
  }, "English status values match Client.lua");
  const q = { Step: 2, Total: Config.QUESTS.length, Text: "Mine 3 ores", Hint: "Hint", Progress: 2, Count: 4, Reward: 1234 };
  eq(Ui.quest(q, "en"), {
    step: "Quest 2 / " + Config.QUESTS.length, text: "Mine 3 ores", reward: "+1234 coins",
    hint: "Hint", fill: 0.5, done: false,
  }, "English quest panel values match Client.lua");
  eq(Ui.quest(null, "en"), {
    step: "Guide", text: "All goals complete!", reward: "", hint: "Play freely now.", fill: 1, done: true,
  }, "English no-quest panel values match Client.lua");
}
{
  const QTEN = Ui.quickTextsFor("en");
  const enDefs = {
    Sell: Object.assign({}, QTEN.Sell),
    Pickaxe: Object.assign({ Upgrades: Config.PICKAXE_UPGRADES, Stat: "Power", Default: DEFAULTS.PickaxePower }, QTEN.Pickaxe),
    Bag: Object.assign({ Upgrades: Config.BAG_UPGRADES, Stat: "Capacity", Default: DEFAULTS.BagCapacity }, QTEN.Bag),
  };
  eq(QTEN.Sell.LockedText, lit("Sell\nUse pad"), "English sell locked label matches Client.lua");
  eq(QTEN.Sell.Guide, lit("Use the green sales pad in the lobby first."), "English sell guide matches Client.lua");
  eq(QTEN.Pickaxe.Name, "Pickaxe", "English pickaxe quick name");
  eq(QTEN.Pickaxe.LockedText, lit("Pickaxe\nUse pad"), "English pickaxe locked label matches Client.lua");
  eq(QTEN.Pickaxe.Guide, lit("Use the yellow pickaxe upgrade pad in the lobby first."), "English pickaxe guide matches Client.lua");
  eq(QTEN.Pickaxe.MaxText, lit("Pickaxe MAX"), "English pickaxe max label matches Client.lua");
  eq(QTEN.Pickaxe.MaxToast, lit("Your pickaxe is already at max level."), "English pickaxe max toast matches Client.lua");
  eq(QTEN.Bag.LockedText, lit("Bag\nUse pad"), "English bag locked label matches Client.lua");
  eq(QTEN.Bag.Guide, lit("Use the blue bag upgrade pad in the lobby first."), "English bag guide matches Client.lua");
  eq(QTEN.Bag.MaxText, lit("Bag MAX"), "English bag max label matches Client.lua");
  eq(QTEN.Bag.MaxToast, lit("Your bag is already at max level."), "English bag max toast matches Client.lua");
  lit("Upgrade\n%s coins");
  lit("Not enough coins. Need %s / have %s");
  eq(Ui.quickButton("Sell", enDefs.Sell, {}, true, "en"), { text: "Sell", size: 14, disabled: false }, "English sell button matches Client.lua");
  eq(Ui.quickButton("Sell", enDefs.Sell, {}, false, "en"), { text: "Sell\nUse pad", size: 12, disabled: true }, "English locked sell button matches Client.lua");
  const firstUp = Config.PICKAXE_UPGRADES[0];
  eq(Ui.quickButton("Pickaxe", enDefs.Pickaxe, { Power: 1, Coins: 0 }, true, "en"), { text: "Upgrade\n" + firstUp.Cost + " coins", size: 12, disabled: true }, "English pickaxe button matches Client.lua");
  eq(Ui.quickButton("Pickaxe", enDefs.Pickaxe, { Power: 1, Coins: firstUp.Cost }, true, "en"), { text: "Upgrade\n" + firstUp.Cost + " coins", size: 12, disabled: false }, "English affordable pickaxe button matches Client.lua");
  eq(Ui.quickButton("Pickaxe", enDefs.Pickaxe, { Power: Config.maxPickaxePower(), Coins: 999999 }, true, "en"), { text: "Pickaxe MAX", size: 13, disabled: true }, "English pickaxe max button matches Client.lua");
  eq(Ui.quickButton("Bag", enDefs.Bag, { Capacity: 30, Coins: 999999 }, false, "en"), { text: "Bag\nUse pad", size: 12, disabled: true }, "English locked bag button matches Client.lua");
  eq(Ui.quickToast("Sell", enDefs.Sell, { Coins: 0 }, false, "en"), "Use the green sales pad in the lobby first.", "English sell locked toast matches Client.lua");
  eq(Ui.quickToast("Pickaxe", enDefs.Pickaxe, { Power: 1, Coins: 0 }, true, "en"), "Not enough coins. Need " + firstUp.Cost + " / have 0", "English poor toast matches Client.lua");
  eq(Ui.quickToast("Pickaxe", enDefs.Pickaxe, { Power: Config.maxPickaxePower(), Coins: 0 }, true, "en"), "Your pickaxe is already at max level.", "English pickaxe max toast");
  eq(Ui.quickToast("Bag", enDefs.Bag, { Capacity: 30, Coins: 0 }, true, "en").startsWith("Not enough coins. Need "), true, "English bag poor toast");
}
{
  eq(Ui.bag.value(1234, "en"), "1,234 coins", "English bag value matches Client.lua");
  eq(Ui.bag.total(59, "en"), "59 coins", "English bag total matches Client.lua");
  eq(Ui.bag.toggle(false, "en"), "Hide", "English expanded bag toggle");
  eq(Ui.bag.toggle(true, "en"), "Show", "English collapsed bag toggle");
  eq(Ui.shop.coins(30, "en"), "Rebirth coins 30", "English shop coins matches Client.lua");
  const item = Config.REBIRTH_SHOP[0];
  eq(Ui.shop.row(item, { RebirthCoins: 0, Shop: {} }, "en"), {
    level: "0 / " + item.MaxLevel, effect: Config.shopEffectText(item.Id, 1, "en"),
    buy: Config.shopCost(item, 0) + " Rebirth coins", disabled: true,
  }, "English shop row matches Client.lua");
  const maxState = { RebirthCoins: 999, Shop: {} };
  maxState.Shop[item.Id] = item.MaxLevel;
  eq(Ui.shop.row(item, maxState, "en").buy, lit("MAX"), "English shop MAX label matches Client.lua");
  lit("Rebirth coins ");
  eq(Ui.achievement.reward(20, "en"), "+20 coins", "English achievement reward matches Client.lua");
  eq(Ui.achievement.progress(Config.ACHIEVEMENTS[0], true, {}, "en"), { text: "Done", done: true }, "English achievement done matches Client.lua");
  lit("Done");
  const goalArea = Config.MINE_GOAL_AREAS[0];
  const goal = Config.MINE_GOALS[goalArea.Id][0];
  eq(Ui.mineGoal.row(goalArea, goal, 0, 0, "en").text, "Rebirth " + goalArea.Required + "+", "English locked mine goal matches Client.lua");
  lit("Rebirth %d+");
  eq(Ui.mineGoal.row(goalArea, goal, goal.Count, goalArea.Required, "en"), { done: true, fill: 1, text: "Done", state: "done" }, "English done mine goal matches Client.lua");
  eq(Ui.dailyGoal.row(Config.DAILY_GOALS[0], 4, "en").text, "Progress 4 / " + Config.DAILY_GOALS[0].Count, "English daily goal progress matches Client.lua");
  lit("Progress %d / %d");
  eq(Ui.dailyGoal.row(Config.DAILY_GOALS[0], Config.DAILY_GOALS[0].Count, "en"), { text: "Done", fill: 1, done: true }, "English daily goal done matches Client.lua");
  eq(Ui.collection.reward(10, "en"), "First find +10 coins", "English collection reward matches Client.lua");
  eq(Ui.collection.status(true, "en"), lit("Found"), "English collection found matches Client.lua");
  eq(Ui.collection.status(false, "en"), lit("Not found"), "English collection not found matches Client.lua");
  lit("First find +%d coins");
}
{
  eq(Ui.settings.sound(false, "en"), lit("Sound: On"), "English sound on matches Client.lua");
  eq(Ui.settings.sound(true, "en"), lit("Sound: Off"), "English sound off matches Client.lua");
  eq(Ui.settings.effects(false, "en"), lit("Effects: Normal"), "English effects normal matches Client.lua");
  eq(Ui.settings.effects(true, "en"), lit("Effects: Reduced"), "English effects reduced matches Client.lua");
  eq(Ui.settings.language("ko"), lit("언어: 한국어 → English"), "Korean language toggle matches Client.lua");
  eq(Ui.settings.language("en"), "Language: English → 한국어", "English language toggle");
  eq(Ui.settings.soundToast(true, "en"), lit("Sound off."), "English sound off toast matches Client.lua");
  eq(Ui.settings.soundToast(false, "en"), lit("Sound on."), "English sound on toast matches Client.lua");
  eq(Ui.settings.effectsToast(true, "en"), lit("Effects reduced."), "English effects reduced toast matches Client.lua");
  eq(Ui.settings.effectsToast(false, "en"), lit("Effects set to normal."), "English effects normal toast matches Client.lua");
  eq(Ui.settings.languageToast("en"), lit("Language set to English."), "English language toast matches Client.lua");
  eq(Ui.settings.languageToast("ko"), lit("언어를 한국어로 바꿨습니다."), "Korean language toast matches Client.lua");
}
{
  lit("To do: %s");
  lit("Play freely");
  eq(Ui.tutorial({ TutorialStep: 0, Quest: { Progress: 0, Count: 3 } }, "en"), "To do: " + Config.QUESTS[0].TextEn + " (0/3)", "English tutorial step matches Client.lua");
  eq(Ui.tutorial({ TutorialStep: Config.QUESTS.length, Quest: { Text: "Mine 10 ores" } }, "en"), "To do: Mine 10 ores", "English tutorial quest fallback matches Client.lua");
  eq(Ui.tutorial({ TutorialStep: Config.QUESTS.length }, "en"), "To do: Play freely", "English tutorial free play matches Client.lua");
  eq(Ui.feedback({ Sold: 0, Power: 1, Capacity: 30, Rebirths: 0 }, { Stats: { Sold: 2 }, Power: 1, Capacity: 30, Rebirths: 0 }, "en"), "First sale!", "English first sale feedback matches Client.lua");
  eq(Ui.feedback({ Sold: 0, Power: 1, Capacity: 30, Rebirths: 0 }, { Stats: { Sold: 0 }, Power: 2, Capacity: 30, Rebirths: 0 }, "en"), "Pickaxe upgraded! Power 2", "English first pickaxe feedback matches Client.lua");
  eq(Ui.feedback({ Sold: 0, Power: 1, Capacity: 30, Rebirths: 0 }, { Stats: { Sold: 0 }, Power: 1, Capacity: 50, Rebirths: 0 }, "en"), "Bag upgraded! 50 slots", "English first bag feedback matches Client.lua");
  eq(Ui.feedback({ Sold: 0, Power: 1, Capacity: 30, Rebirths: 0 }, { Stats: { Sold: 0 }, Power: 1, Capacity: 30, Rebirths: 1 }, "en"), "First rebirth!", "English first rebirth feedback matches Client.lua");
  eq(Ui.welcomeFor("en"), lit("Welcome to DEEP MINE! Follow the light beam and mine some ores."), "English welcome toast matches Client.lua");
  eq(Ui.welcomeFor("ko"), Ui.welcome, "Korean welcome toast unchanged");
}
{
  eq(Config.textFor(Config.QUESTS[0], "Text", "en"), "Mine 3 ores", "English quest Text");
  eq(Config.textFor(Config.ACHIEVEMENTS[0], "Name", "en"), "First Mine", "English achievement Name");
  eq(Config.textFor(Config.DAILY_GOALS[0], "Text", "en"), "Mine 15 ores", "English daily goal Text");
  eq(Config.textFor(Config.MINE_TREASURES.Deep, "Name", "en"), "Deep Treasure Chest", "English treasure Name");
  eq(Config.textFor(Config.TUTORIAL_STEPS[0], "Text", "en"), "Follow the light beam and mine 3 ores", "English tutorial Text");
  check(Config.textFor(Config.QUESTS[0], "Text", "fr") === Config.QUESTS[0].Text, "unknown language falls back to Korean");
}

console.log("UI PARITY TESTS PASSED: " + passed);
