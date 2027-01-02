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
const mainLua = fs.readFileSync(path.join(ROOT, "src/Main.lua"), "utf8");
const dataLua = fs.readFileSync(path.join(ROOT, "src/DataService.lua"), "utf8");
const uiSource = fs.readFileSync(path.join(ROOT, "web/ui.js"), "utf8");
const cssSource = fs.readFileSync(path.join(ROOT, "web/style.css"), "utf8");
const DEFAULTS = Config.defaultData();
const MINE_GOAL_TOTAL = Config.MINE_GOAL_AREAS.reduce((n, info) => n + (Config.MINE_GOALS[info.Id] || []).length, 0);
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

// --- custom item hotbar and overflow inventory -----------------------
{
  check(clientLua.includes('hotbarFrame.Name = "Hotbar"'), "custom five-slot hotbar exists");
  check(clientLua.includes("local HOTBAR_SLOT_COUNT = 5"), "hotbar has five slots");
  check(clientLua.includes('inventoryPanel.Name = "ItemInventoryPanel"'), "overflow item inventory panel exists");
  check(clientLua.includes("StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)"), "default Roblox backpack UI is disabled");
  check(clientLua.includes("humanoid:EquipTool(tool)"), "hotbar equips existing Roblox tools");
  check(clientLua.includes('UserInputService.InputBegan:Connect'), "numeric keyboard hotbar input is connected");
  check(clientLua.includes("local firstIndex = 1 + (inventoryPage - 1) * inventoryPageSize"), "items beyond five slots appear in paginated inventory");
  check(clientLua.includes('inventoryPageSize = 4'), "overflow inventory is paginated");
  check(clientLua.includes('inventoryNext.Activated:Connect'), "inventory next-page control is connected");
}

// --- mobile HUD layout: tutorial avoids the button rows -------------
{
  const baseTutorial = Number((cssSource.match(/\.tutorial \{\n  position: absolute;\n  left: 50%;\n  top: (\d+)px;/) || [])[1]);
  const baseFeedback = Number((cssSource.match(/\.feedback \{\n  position: absolute;\n  left: 50%;\n  top: (\d+)px;/) || [])[1]);
  const compactTutorial = Number((cssSource.match(/body\.hud-compact \.tutorial \{ top: (\d+)px; \}/) || [])[1]);
  const compactFeedback = Number((cssSource.match(/body\.hud-compact \.feedback \{ top: (\d+)px; \}/) || [])[1]);
  const compactObjectiveTop = Number((cssSource.match(/body\.hud-compact \.objective-panel \{\n  top: (\d+)px;/) || [])[1]);
  const compactToggleTop = Number((cssSource.match(/\.mobile-menu-toggle \{[\s\S]*?\n  top: (\d+)px;/) || [])[1]);
  const compactMenuTop = Number((cssSource.match(/body\.hud-compact \.buttons \{\n  display: none;\n  left: 12px;\n  top: (\d+)px;/) || [])[1]);
  const compactToastBottom = Number((cssSource.match(/body\.hud-compact \.toast \{ bottom: (\d+)px; \}/) || [])[1]);
  const liftedToastBottom = Number((cssSource.match(/body\.hud-lifted \.toast \{ bottom: (\d+)px; \}/) || [])[1]);
  const liftedClearRule = cssSource.match(/body\.hud-lifted #world-prompt,\nbody\.hud-lifted #world-touch-hint \{\n  bottom: calc\(var\(--hotbar-bottom, (\d+)px\) \+ (\d+)px \+ env\(safe-area-inset-bottom, 0px\)\);\n\}/);
  const mobileHintBottom = Number((cssSource.match(/@media \(max-width: 939px\) \{[\s\S]*?#world-touch-hint \{ bottom: calc\((\d+)px \+ env\(safe-area-inset-bottom, 0px\)\); \}/) || [])[1]);
  const mobilePromptBottom = Number((cssSource.match(/@media \(max-width: 939px\) \{[\s\S]*?#world-prompt \{ bottom: (\d+)px; \}/) || [])[1]);
  const basePromptBottom = Number((cssSource.match(/\n#world-prompt \{\n  position: absolute;\n  left: 50%;\n  bottom: (\d+)px;/) || [])[1]);
  const landscapePromptBottom = Number((cssSource.match(/@media \(max-height: 460px\) and \(orientation: landscape\) \{[\s\S]*?#world-prompt \{ bottom: calc\((\d+)px \+ env\(safe-area-inset-bottom, 0px\)\); \}/) || [])[1]);
  eq(baseTutorial, 96, "desktop tutorial sits below the top-center objective");
  eq(baseFeedback, 148, "desktop feedback sits below the tutorial");
  eq(compactTutorial, 295, "compact tutorial moves below the objective and top panels");
  eq(compactFeedback, 352, "compact feedback stays below the tutorial");
  eq(compactObjectiveTop, 206, "compact objective drops below the status and bag panels");
  eq(compactToggleTop, 206, "compact mobile menu toggle uses the objective row");
  eq(compactMenuTop, 254, "compact menu opens below the toggle");
  eq(compactToastBottom, 197, "compact toast fits between the feedback banner and world prompt");
  eq(liftedToastBottom, 350, "lifted toast sits above the prompt and lifted hotbar");
  check(liftedClearRule && Number(liftedClearRule[1]) === 196 && Number(liftedClearRule[2]) === 80, "lifted prompt and touch hint sit one fixed gap above the hotbar");
  eq(mobileHintBottom, 153, "mobile touch hint keeps its fallback position");
  eq(mobilePromptBottom, 160, "mobile world prompt moves above the touch controls");
  eq(basePromptBottom, 150, "desktop world prompt keeps its base position");
  eq(landscapePromptBottom, 100, "short landscape prompt clears the compact touch controls");
  check(compactTutorial >= compactObjectiveTop + 78, "compact tutorial starts below the objective card");
  check(compactFeedback >= compactTutorial + 46, "compact feedback starts below the tutorial card");
  check(cssSource.includes("#world-prompt:not([hidden]) ~ #world-touch-hint { display: none !important; }"), "world prompt hides the first-touch hint while visible");
  check(cssSource.includes("#world-touch-hint {\n  display: none;") && cssSource.includes("width: max-content;\n  max-width: min(86vw, 360px);"), "first-touch hint sizes to its text instead of half the screen");
  check(cssSource.includes("body.hud-compact .mobile-menu-toggle { display: block; }") && cssSource.includes("body.hud-compact .buttons.open { display: block; }"), "compact HUD hides the menu grid behind the toggle");
  check(cssSource.includes("body.hud-lifted .hotbar { bottom: var(--hotbar-bottom, 196px); }"), "lifted hotbar follows the physical clearance variable");
  check(cssSource.includes("#scene-header { display: none !important; }"), "web scene header no longer covers the objective card");
  check(uiSource.includes('class="panel objective-panel" id="objective-panel"') && uiSource.includes('class="hotbar" id="hotbar"') && uiSource.includes('id="inventory-panel"') && uiSource.includes('id="btn-inventory"'), "web HUD renders the objective, five-slot hotbar, and unified inventory popup");
  check(uiSource.includes('document.body.classList.toggle("hud-compact", compact)') && uiSource.includes('document.body.classList.toggle("hud-lifted", lifted)') && uiSource.includes('root.style.setProperty("--hotbar-bottom"'), "web HUD mirrors compact and lifted layout classes");
  check(clientLua.includes("uiLayout.ToastBottom = liftHotbar and 350 or (compact and 197 or 96)"), "Client toast offsets mirror the web compact and lifted layouts");
  eq(Ui.hudScaleFor(432, 659), (432 - 8) / 524, "432x659 HUD scale uses width");
  eq(Ui.hudScaleFor(1280, 720), 1, "desktop HUD scale is 1");
  eq(Ui.hudScaleFor(200, 640), 0.58, "small HUD scale floors at 0.58");
  const BUTTON_X = 12;
  const BUTTON_W = 80;
  const BUTTON_H = 36;
  const GRID_W = 166;
  const GRID_H = 120;
  const TOGGLE = { left: 12, top: 206, width: 72, height: 34 };
  const TUTORIAL_H = 46;
  const FEEDBACK_W = 120;
  const FEEDBACK_H = 36;
  const TOAST_H = 70;
  const HINT_H = 44.4;
  const PROMPT_H = 33;
  const HOTBAR_W = 398;
  const HOTBAR_H = 72;
  const OBJECTIVE_H = 78;
  function overlaps(a, b) {
    return a.left < b.right && a.right > b.left && a.top < b.bottom && a.bottom > b.top;
  }
  for (const [w, h] of [[432, 659], [360, 640], [939, 659], [390, 844], [700, 1000], [844, 390], [1280, 720]]) {
    const scale = Ui.hudScaleFor(w, h);
    const virtualWidth = w / scale;
    const virtualHeight = h / scale;
    const compact = virtualWidth < 980;
    const lifted = compact && virtualHeight >= 760;
    const tutorialTop = compact ? compactTutorial : baseTutorial;
    const feedbackTop = compact ? compactFeedback : baseFeedback;
    const objectiveTop = compact ? compactObjectiveTop : 8;
    const objectiveWidth = Math.min(compact ? 360 : 420, Math.max(240, virtualWidth - 24));
    const tutorialWidth = Math.min(420, Math.max(240, virtualWidth - 16));
    const hotbarBottom = lifted ? Math.ceil(152 / scale) : 12;
    const toastBottom = lifted ? liftedToastBottom : (compact ? compactToastBottom : 96);
    const promptBottom = lifted ? hotbarBottom + 80 : ((w <= 939) ? (h <= 460 ? landscapePromptBottom : mobilePromptBottom) : (h <= 460 ? landscapePromptBottom : basePromptBottom));
    const rects = {
      objective: { left: (virtualWidth - objectiveWidth) / 2, right: (virtualWidth + objectiveWidth) / 2, top: objectiveTop, bottom: objectiveTop + OBJECTIVE_H },
      tutorial: { left: (virtualWidth - tutorialWidth) / 2, right: (virtualWidth + tutorialWidth) / 2, top: tutorialTop, bottom: tutorialTop + TUTORIAL_H },
      feedback: { left: (virtualWidth - FEEDBACK_W) / 2, right: (virtualWidth + FEEDBACK_W) / 2, top: feedbackTop, bottom: feedbackTop + FEEDBACK_H },
      toast: { left: 0, right: virtualWidth, top: virtualHeight - toastBottom - TOAST_H, bottom: virtualHeight - toastBottom },
      hotbar: { left: (virtualWidth - HOTBAR_W) / 2, right: (virtualWidth + HOTBAR_W) / 2, top: virtualHeight - hotbarBottom - HOTBAR_H, bottom: virtualHeight - hotbarBottom },
      prompt: { left: (virtualWidth - 100) / 2, right: (virtualWidth + 100) / 2, top: virtualHeight - promptBottom - PROMPT_H, bottom: virtualHeight - promptBottom },
      hint: { left: (virtualWidth - 160) / 2, right: (virtualWidth + 160) / 2, top: virtualHeight - promptBottom - HINT_H, bottom: virtualHeight - promptBottom },
      toggle: { left: TOGGLE.left, right: TOGGLE.left + TOGGLE.width, top: TOGGLE.top, bottom: TOGGLE.top + TOGGLE.height },
      menu: { left: BUTTON_X, right: BUTTON_X + GRID_W, top: compactMenuTop, bottom: compactMenuTop + GRID_H },
      skip: { left: (virtualWidth - tutorialWidth) / 2 + tutorialWidth - 78, right: (virtualWidth - tutorialWidth) / 2 + tutorialWidth - 10, top: tutorialTop + 11, bottom: tutorialTop + 35 },
    };
    check(rects.objective.bottom <= rects.tutorial.top, "objective stays above tutorial at " + w + "x" + h);
    check(rects.tutorial.bottom <= rects.feedback.top, "tutorial stays above feedback at " + w + "x" + h);
    check(rects.feedback.bottom <= rects.toast.top + 1e-6, "feedback sits above the toast at " + w + "x" + h + (compact ? " compact" : " desktop"));
    if (compact) check(!overlaps(rects.toast, rects.prompt), "compact toast clears the world prompt at " + w + "x" + h);
    check(rects.toast.bottom <= rects.hotbar.top + 1e-6, "toast stays above the hotbar at " + w + "x" + h + (lifted ? " lifted" : ""));
    check(rects.prompt.bottom <= rects.hotbar.top + 1e-6, "world prompt stays above the hotbar at " + w + "x" + h + (lifted ? " lifted" : ""));
    if (lifted) {
      check(rects.hint.bottom <= rects.hotbar.top + 1e-6, "first-touch hint stays above the lifted hotbar at " + w + "x" + h);
      check(rects.hotbar.bottom * scale <= h - 140, "lifted hotbar keeps touch controls clear at " + w + "x" + h);
    }
    check(!overlaps(rects.tutorial, rects.hotbar), "tutorial does not cover the hotbar at " + w + "x" + h);
    check(!overlaps(rects.feedback, rects.hotbar), "feedback does not cover the hotbar at " + w + "x" + h);
    check(!overlaps(rects.objective, rects.hotbar), "objective does not cover the hotbar at " + w + "x" + h);
    check(!overlaps(rects.tutorial, rects.prompt), "tutorial does not cover the world prompt at " + w + "x" + h);
    check(!overlaps(rects.feedback, rects.prompt), "feedback does not cover the world prompt at " + w + "x" + h);
    if (compact) {
      check(!overlaps(rects.objective, rects.toggle), "objective does not cover the mobile menu toggle at " + w + "x" + h);
      check(!overlaps(rects.tutorial, rects.toggle), "tutorial does not cover the mobile menu toggle at " + w + "x" + h);
      check(!overlaps(rects.skip, rects.menu), "open compact menu leaves the tutorial skip button reachable at " + w + "x" + h);
      check(rects.hotbar.left >= 0 && rects.hotbar.right <= virtualWidth, "hotbar stays inside the viewport at " + w + "x" + h);
    } else {
      const desktopButtons = { left: BUTTON_X, right: BUTTON_X + GRID_W, top: virtualHeight - 12 - GRID_H, bottom: virtualHeight - 12 };
      check(!overlaps(desktopButtons, rects.hotbar), "desktop menu grid clears the centered hotbar at " + w + "x" + h);
      check(!overlaps(desktopButtons, rects.tutorial), "desktop menu grid clears the tutorial at " + w + "x" + h);
      check(desktopButtons.top >= OBJECTIVE_H + 8, "desktop menu grid stays below the objective row at " + w + "x" + h);
    }
  }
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
eq(L.bag, lit("광물 가방"), "bag title matches Client.lua");
eq(L.close, lit("닫기"), "close button label matches Client.lua");
eq(L.skip, lit("건너뛰기"), "tutorial skip label matches Client.lua");
eq(L.hideGuide, lit("숨기기"), "local guide hide label matches Client.lua");
eq(L.shop, lit("환생 상점"), "shop title matches Client.lua");
eq(L.achievements, lit("업적"), "achievements title matches Client.lua");
eq(L.mineGoals, lit("광산 목표"), "mine goals title matches Client.lua");
eq(L.dailyGoals, lit("일일 · 주간 목표"), "daily goals title matches Client.lua");
eq(L.collection, lit("광물 도감"), "collection title matches Client.lua");
eq(L.settings, lit("설정"), "settings title matches Client.lua");
eq(L.emptyBag, lit("비어 있음"), "empty bag label matches Client.lua");
eq(L.totalLabel, lit("판매 합계"), "bag total label matches Client.lua");
eq(L.collapse, lit("접기"), "bag collapse label matches Client.lua");
eq(L.expand, lit("펼치기"), "bag expand label matches Client.lua");
eq(L.collectionButton, lit("도감"), "collection button label matches Client.lua");
eq(L.settingsButton, lit("설정"), "settings button label matches Client.lua");
eq(L.menu.daily, lit("일일 보상"), "daily button label matches Client.lua");
eq(L.menu.shop, lit("환생 상점"), "shop button label matches Client.lua");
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
  eq(init.bagNext, fmt(lit("다음 %d칸 · %s 코인"), [50, "80"]), "initial bag next upgrade matches Client.lua");
  eq(init.power, fmt(lit("곡괭이 공격력 %d"), [DEFAULTS.PickaxePower]), "initial power label matches Client.lua");
  eq(init.rebirth, lit("환생 0회 · 광물 가치 +0%"), "initial rebirth label matches Client.lua");
  eq(init.pickaxe, "나무 곡괭이 · 1/20단계", "initial pickaxe info matches Client.lua");
  eq(init.area, "위치: 로비", "initial area label matches Client.lua");
  eq(init.areaOres, "광산 입장 발판으로 이동하세요", "initial area ores hint matches Client.lua");
  eq(init.nextArea, "다음: 심층 광산 (환생 1회 필요)", "initial next mine hint in lobby");
  eq(init.questText, Config.QUESTS[0].Text, "initial quest text comes from first quest");
  eq(init.questReward, fmt(lit("보상 %d 코인"), [Config.QUESTS[0].Reward]), "initial quest reward matches Client.lua");
  eq(init.questHint, Config.QUESTS[0].Hint, "initial quest hint comes from first quest");
  eq(init.shopCoins, lit("환생 코인 ") + luaFormatNumber(DEFAULTS.RebirthCoins), "initial shop coins label matches Client.lua");
  eq(init.shopHint, "다음 환생: 환생 코인 +1개", "initial shop next rebirth hint matches Client.lua");
  eq(init.sound, lit("소리: 켜짐"), "initial sound toggle matches Client.lua");
  eq(init.effects, lit("효과: 보통"), "initial effects toggle matches Client.lua");
  eq(init.bagTotal, lit("0 코인"), "initial bag total matches Client.lua");
  eq(init.counts.achievements, fmt(lit("%d / %d"), [0, Config.ACHIEVEMENTS.length]), "initial achievements count matches Client.lua");
  eq(init.counts.mineGoals, fmt(lit("%d / %d"), [0, MINE_GOAL_TOTAL]), "initial mine goals count matches Client.lua");
  eq(init.counts.dailyGoals, fmt(lit("%d / %d"), [0, Config.DAILY_GOALS.length]), "initial daily goals count matches Client.lua");
  eq(init.counts.collection, fmt(lit("%d / %d"), [0, Config.ORES.length]), "initial collection count matches Client.lua");
  eq(Ui.count(3, 11), fmt(lit("%d / %d"), [3, 11]), "panel count format matches Client.lua");
}

// --- status panel values -----------------------------------------
luaRule(/setShownText\(coinsLabel, "코인 " \.\. formatNumber\(state\.Coins or 0\)\)/, "status coins line");
luaRule(/setShownText\(bagLabel, \("가방 %d \/ %d"\):format\(used, capacity\)\)/, "status bag line");
luaRule(/local used = math\.max\(0, math\.floor\(tonumber\(state\.Used\) or 0\)\)/, "status used count");
luaRule(/local bagFull = used >= capacity/, "status bag full detection");
luaRule(/bagNextText = pick\("가득 참! 판매소로", "Full! Sell at pad"\)/, "status full bag warning text");
luaRule(/bagNextText = pick\(\s*\n\s*\("다음 %d칸 · %s 코인"\):format\(nextBagUpgrade\.Capacity, formatNumber\(nextBagUpgrade\.Cost\)\),/, "status next bag capacity and price");
luaRule(/setShownText\(uiLayout\.BagNextLabel, bagNextText\)/, "status next bag line");
luaRule(/setShownBar\(uiLayout\.BagCapFill, math\.clamp\(used \/ capacity, 0, 1\)\)/, "status bag progress fill");
check(clientLua.includes('Name = "BagCapBg"') && clientLua.includes('Name = "BagCapFill"'), "status panel has bag capacity progress widgets");
check(clientLua.includes('uiLayout.BagNextLabel = label(bagPanel, "BagNext"') && clientLua.includes('setShown(bagLabel, "TextColor3", bagFull and Color3.fromRGB(255, 116, 104) or TEXT_COLOR)') && clientLua.includes('bagNextColor = Color3.fromRGB(255, 116, 104)'), "bag panel marks a full bag in red");
luaRule(/setShownText\(powerLabel, \("곡괭이 공격력 %d"\):format\(math\.floor\(state\.Power or 1\)\)\)/, "status power line");
luaRule(/local mult = state\.Multiplier or \(1 \+ \(state\.Rebirths or 0\) \* Config\.REBIRTH_VALUE_BONUS\)/, "status multiplier fallback");
luaRule(/local bonus = math\.floor\(\(mult - 1\) \* 100 \+ 0\.5\)/, "status value bonus rounding");
luaRule(/setShownText\(rebirthLabel, \("환생 %d회 · 광물 가치 \+%d%%"\):format\(math\.floor\(state\.Rebirths or 0\), bonus\)\)/, "status rebirth line");
luaRule(/setShownText\(pickaxeLabel, pickaxeInfoText\(state\.Power or 1\)\)/, "status pickaxe info line");
luaRule(/local areaTexts = areaInfoTexts\(state\.Area or "Lobby", state\.Rebirths or 0\)/, "status area lookup");
luaRule(/setShownText\(areaLabel, areaTexts\.area\)/, "status area line");
luaRule(/setShownText\(areaOresLabel, areaTexts\.ores\)/, "status area ores line");
luaRule(/setShownText\(nextAreaLabel, areaTexts\.nextArea\)/, "status next area line");
for (const text of [" · Lv ", "단계", "위치: 로비", "Location: Lobby", "광산 입장 발판으로 이동하세요", "Use a mine gate pad to enter", "위치: ", "Location: ", "광물: ", "Ores: ", "최종 구역입니다", "Final area", "다음: %s (입장 가능)", "Next: %s (open)", "다음: %s (환생 %d회 필요)", "Next: %s (Rebirth %d required)", "모든 광산 입장 가능", "All mines open"]) {
  lit(text);
}
// 곡괭이 단계는 공격력 경계값마다 이름과 단계 표시를 직접 확인한다.
for (const [power, ko, en] of [
  [1, "나무 곡괭이 · 1/20단계", "Wooden Pickaxe · Lv 1/20"],
  [2, "돌 곡괭이 · 2/20단계", "Stone Pickaxe · Lv 2/20"],
  [3, "철 곡괭이 · 3/20단계", "Iron Pickaxe · Lv 3/20"],
  [5, "금 곡괭이 · 4/20단계", "Golden Pickaxe · Lv 4/20"],
  [8, "다이아 곡괭이 · 5/20단계", "Diamond Pickaxe · Lv 5/20"],
  [2.9, "돌 곡괭이 · 2/20단계", "Stone Pickaxe · Lv 2/20"],
  [0, "나무 곡괭이 · 1/20단계", "Wooden Pickaxe · Lv 1/20"],
  [99, "전설 곡괭이 · 20/20단계", "Legendary Pickaxe · Lv 20/20"],
]) {
  eq(Ui.pickaxeInfo({ Power: power }, "ko"), ko, "pickaxe info ko for power " + power);
  eq(Ui.pickaxeInfo({ Power: power }, "en"), en, "pickaxe info en for power " + power);
}
// 광산별 위치·광물·다음 구역 문구를 직접 확인한다.
for (const [state, lang, expected] of [
  [{ Area: "Mine", Rebirths: 0 }, "ko", { pickaxe: "나무 곡괭이 · 1/20단계", area: "위치: 일반 광산", areaOres: "광물: 돌, 구리, 철, 금, 수정", nextArea: "다음: 심층 광산 (환생 1회 필요)" }],
  [{ Area: "Deep", Rebirths: 1 }, "en", { pickaxe: "Wooden Pickaxe · Lv 1/20", area: "Location: Deep Mine", areaOres: "Ores: Obsidian, Ruby, Diamond", nextArea: "Next: Lava Mine (Rebirth 3 required)" }],
  [{ Area: "Deep", Rebirths: 3 }, "ko", { pickaxe: "나무 곡괭이 · 1/20단계", area: "위치: 심층 광산", areaOres: "광물: 흑요석, 루비, 다이아", nextArea: "다음: 용암 광산 (입장 가능)" }],
  [{ Area: "Lava", Rebirths: 3 }, "en", { pickaxe: "Wooden Pickaxe · Lv 1/20", area: "Location: Lava Mine", areaOres: "Ores: Magma, Prism", nextArea: "Next: Frost Mine (Rebirth 5 required)" }],
  [{ Area: "Frost", Rebirths: 5 }, "ko", { pickaxe: "나무 곡괭이 · 1/20단계", area: "위치: 빙하 광산", areaOres: "광물: 사파이어, 별빛석", nextArea: "최종 구역입니다" }],
  [{ Area: "Lobby", Rebirths: 0 }, "ko", { pickaxe: "나무 곡괭이 · 1/20단계", area: "위치: 로비", areaOres: "광산 입장 발판으로 이동하세요", nextArea: "다음: 심층 광산 (환생 1회 필요)" }],
  [{ Area: "Lobby", Rebirths: 1 }, "en", { pickaxe: "Wooden Pickaxe · Lv 1/20", area: "Location: Lobby", areaOres: "Use a mine gate pad to enter", nextArea: "Next: Lava Mine (Rebirth 3 required)" }],
  [{ Area: "Lobby", Rebirths: 5 }, "ko", { pickaxe: "나무 곡괭이 · 1/20단계", area: "위치: 로비", areaOres: "광산 입장 발판으로 이동하세요", nextArea: "모든 광산 입장 가능" }],
  [{ Area: "Lobby", Rebirths: 5 }, "en", { pickaxe: "Wooden Pickaxe · Lv 1/20", area: "Location: Lobby", areaOres: "Use a mine gate pad to enter", nextArea: "All mines open" }],
]) {
  const st = Ui.status(state, lang);
  eq({ pickaxe: st.pickaxe, area: st.area, areaOres: st.areaOres, nextArea: st.nextArea }, expected, "area info " + state.Area + " " + lang);
}
{
  const states = [
    { Coins: 0, Used: 0, Capacity: 30, Power: 1, Rebirths: 0, Multiplier: 1, pickaxe: "나무 곡괭이 · 1/20단계" },
    { Coins: 1234567, Used: 12, Capacity: 50, Power: 2, Rebirths: 1, Multiplier: 1.25, pickaxe: "돌 곡괭이 · 2/20단계" },
    { Coins: 999, Used: 199, Capacity: 200, Power: 8, Rebirths: 3, Multiplier: 1 + 3 * Config.REBIRTH_VALUE_BONUS + 4 * Config.SHOP_VALUE_PER_LEVEL, pickaxe: "다이아 곡괭이 · 5/20단계" },
    { Coins: 500, Used: 3.9, Capacity: 30.9, Power: 2.9, Rebirths: 1, pickaxe: "돌 곡괭이 · 2/20단계" },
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
      area: "위치: 로비", areaOres: "광산 입장 발판으로 이동하세요",
      nextArea: luaOr(s.Rebirths, 0) >= 5 ? "모든 광산 입장 가능" : (luaOr(s.Rebirths, 0) >= 3 ? "다음: 빙하 광산 (환생 5회 필요)" : (luaOr(s.Rebirths, 0) >= 1 ? "다음: 용암 광산 (환생 3회 필요)" : "다음: 심층 광산 (환생 1회 필요)")),
      boss: "",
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
  luaRule(/return pick\(\(\"곡괭이를 %d단계까지 강화하세요\"\):format\(minTier\), \(\"Upgrade your pickaxe to tier %d\"\):format\(minTier\)\)/, "rebirth required pickaxe hint line");
  const rebirthQuest = { Id: "Rebirth", Step: 5, Total: Config.QUESTS.length, Text: "환생하기", Hint: "보라색 환생 발판에서 길게 누르세요", Progress: 0, Count: 1, Reward: 2500 };
  eq(Ui.quest(rebirthQuest, { Coins: 0, Power: 1, Rebirths: 0 }).hint, fmt(lit("환생까지 %s 코인 남음"), [luaFormatNumber(Config.rebirthCost(0))]), "rebirth hint shows remaining coins");
  eq(Ui.quest(rebirthQuest, { Coins: Config.rebirthCost(0) - 250, Power: 1, Rebirths: 0 }).hint, fmt(lit("환생까지 %s 코인 남음"), [luaFormatNumber(250)]), "rebirth hint updates remaining coins");
  eq(Ui.quest(rebirthQuest, { Coins: Config.rebirthCost(0), Power: 1, Rebirths: 0 }).hint, fmt(lit("곡괭이를 %d단계까지 강화하세요"), [5]), "rebirth hint asks for required pickaxe tier");
  eq(Ui.quest(rebirthQuest, { Coins: Config.rebirthCost(0), Power: Config.rebirthMinPower(0), Rebirths: 0 }).hint, rebirthQuest.Hint, "rebirth hint returns to the pad hint when ready");
  eq(Ui.quest(rebirthQuest, { Coins: 0, Power: 1, Rebirths: 1 }).hint, fmt(lit("환생까지 %s 코인 남음"), [luaFormatNumber(Config.rebirthCost(1))]), "rebirth hint uses the current rebirth cost");
  eq(Ui.quest(rebirthQuest, { Coins: 0, Power: 1, Rebirths: 0 }, "en").hint, fmt(lit("%s coins to rebirth"), ["22,500"]), "English rebirth hint shows remaining coins");
  eq(Ui.quest(rebirthQuest, { Coins: Config.rebirthCost(0), Power: 1, Rebirths: 0 }, "en").hint, fmt(lit("Upgrade your pickaxe to tier %d"), [5]), "English rebirth hint asks for required pickaxe tier");
  eq(Ui.quest(rebirthQuest, { Coins: Config.rebirthCost(0), Power: Config.rebirthMinPower(0), Rebirths: 0 }, "en").hint, rebirthQuest.Hint, "English rebirth hint returns to the pad hint when ready");
}

// --- compact HUD menu ---------------------------------------------
check(!clientLua.includes('makeButton("Sell"') && !clientLua.includes('makeButton("Upgrade"') && !clientLua.includes('makeButton("Bag"'), "Client HUD removes the redundant quick action buttons");
check(!clientLua.includes("local quickButtons = {") && !clientLua.includes("handleQuickAction"), "Client HUD removes quick action handlers");
check(!clientLua.includes("MoreBtn") && !clientLua.includes("SecondaryMenuExpanded"), "Client HUD removes the secondary menu toggle");
luaRule(/buttons\.Size = UDim2\.fromOffset\(uiLayout\.ButtonGridWidth, uiLayout\.ButtonGridHeight\)/, "Client menu frame fits the two-column button grid");
luaRule(/local dailyBtn = makeButton\("Daily", "일일 보상", uiLayout\.ButtonX1, 0,/, "daily button starts the first row");
luaRule(/local shopBtn = makeButton\("ShopBtn", "환생 상점", uiLayout\.ButtonX2, 0,/, "shop button sits in the first row");
luaRule(/local achievementsBtn = makeButton\("AchievementsBtn", "업적", uiLayout\.ButtonX1, uiLayout\.ButtonY2,/, "achievements button starts the second row");
luaRule(/local mineGoalsBtn = makeButton\("MineGoalsBtn", "광산 목표", uiLayout\.ButtonX2, uiLayout\.ButtonY2,/, "mine goals button sits in the second row");
luaRule(/local dailyGoalsBtn = makeButton\("DailyGoalsBtn", "일일 목표", uiLayout\.ButtonX1, uiLayout\.ButtonY3,/, "daily goals button starts the third row");
check(clientLua.includes('Color3.fromRGB(58, 76, 100), Color3.fromRGB(30, 42, 60)'), "Client menu buttons share one neutral slate style");
check(!uiSource.includes('hudButton("btn-sell"') && !uiSource.includes('hudButton("btn-pickaxe"') && !uiSource.includes('hudButton("btn-bag"'), "web HUD removes the quick action buttons");
check(uiSource.includes('hudButton("btn-daily", L.menu.daily, 0, 0') && uiSource.includes('hudButton("btn-shop", L.menu.shop, 86, 0') && uiSource.includes('hudButton("btn-achievements", L.menu.achievements, 0, 42') && uiSource.includes('hudButton("btn-mine-goals", L.menu.mineGoals, 86, 42') && uiSource.includes('hudButton("btn-daily-goals", L.menu.dailyGoals, 0, 84') && uiSource.includes('<button class="hud-btn guide-btn" id="btn-guide">'), "web menu uses the neutral two-column grid and a separate guide button");
check(uiSource.includes('const MENU_TOP = "#3a4c64"') && uiSource.includes('const MENU_BOTTOM = "#1e2a3c"'), "web menu buttons share one neutral slate style");
check(cssSource.includes(".buttons {\n  position: absolute;\n  left: 12px;\n  bottom: 12px;\n  width: 166px;\n  height: 120px;"), "web menu frame fits the three-row grid at bottom left");
check(cssSource.includes(".hud-btn {\n  position: absolute;\n  width: 80px;\n  height: 36px;"), "web menu buttons use the compact 80x36 size");

// --- bag panel ----------------------------------------------------
const bagStep = Number(luaRule(/local rowsHeight = math\.max\(shown, 1\) \* (\d+)/, "bag row height")[1]);
const bagRowsTop = Number(luaRule(/uiLayout\.BagRowsTop = (\d+)/, "bag rows top")[1]);
const bagBaseRule = luaRule(/local totalY = uiLayout\.BagRowsTop \+ rowsHeight \+ (\d+)/, "bag total row position");
luaRule(/bagTotalValue\.Position = UDim2\.fromOffset\(touchLayout and 82 or 112, totalY\)/, "mobile bag total stays inside compact inventory panel");
const bagBottomPad = Number(luaRule(/bagExpandedHeight = totalY \+ (\d+)/, "bag expanded height")[1]);
const bagInitialHeight = Number(luaRule(/local bagExpandedHeight = (\d+)/, "initial bag height")[1]);
const bagCollapsedHeight = Number(luaRule(/uiLayout\.BagCollapsedHeight = (\d+)/, "collapsed bag height")[1]);
luaRule(/bagPanel\.Size = UDim2\.fromOffset\(uiLayout\.BagWidth, bagCollapsed and uiLayout\.BagCollapsedHeight or bagExpandedHeight\)/, "bag panel height follows the collapse state");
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
{
  const fresh = Ui.bag.progress({ Used: 0, Capacity: 30 }, "ko");
  eq(fresh.text, "가방 0 / 30", "bag progress text");
  eq(fresh.nextText, "다음 50칸 · 80 코인", "bag progress next upgrade");
  eq(fresh.fill, 0, "empty bag progress fill");
  eq(fresh.full, false, "empty bag is not full");
  eq(fresh.maxed, false, "fresh bag is not maxed");
  eq(fresh.nextCapacity, 50, "bag progress next capacity value");
  eq(fresh.nextCost, 80, "bag progress next price value");
  const partial = Ui.bag.progress({ Used: 15, Capacity: 50 }, "ko");
  eq(partial.nextText, "다음 80칸 · 240 코인", "mid bag progress next upgrade");
  eq(partial.fill, 0.3, "mid bag progress fill");
  eq(Ui.bag.progress({ Used: 10, Capacity: 120 }, "ko").nextText, "다음 200칸 · 2,000 코인", "bag progress formats price with comma");
  eq(Ui.bag.progress({ Used: 10, Capacity: 120 }, "en").nextText, "Next 200 · 2,000 coins", "English bag progress next upgrade");
  const maxBag = Ui.bag.progress({ Used: 10, Capacity: 200 }, "ko");
  eq(maxBag.nextText, lit("최대 용량"), "max bag progress label");
  eq(maxBag.maxed, true, "max bag progress flag");
  eq(Ui.bag.progress({ Used: 10, Capacity: 200 }, "en").nextText, "Max capacity", "English max bag progress label");
  const fullBag = Ui.bag.progress({ Used: 30, Capacity: 30 }, "ko");
  eq(fullBag.text, "가방 30 / 30", "full bag progress text");
  eq(fullBag.nextText, lit("가득 참! 판매소로"), "full bag warning text");
  eq(fullBag.fill, 1, "full bag progress fill");
  eq(fullBag.full, true, "full bag progress flag");
  eq(Ui.bag.progress({ Used: 30, Capacity: 30 }, "en").nextText, "Full! Sell at pad", "English full bag warning");
  eq(Ui.bag.progress({ Used: 200, Capacity: 200 }, "ko").nextText, lit("가득 참! 판매소로"), "full warning wins over max capacity");
}
check(uiSource.includes('id="bag-label"') && uiSource.includes('id="bag-next-label"') && uiSource.includes('id="bag-cap-fill"'), "web bag panel has capacity text, upgrade text, and progress widgets");
check(cssSource.includes(".bag-panel {\n  position: absolute;\n  right: 12px;\n  top: 8px;\n  width: 228px;\n  height: 112px;"), "web bag panel uses the compact header-first layout");
check(cssSource.includes(".bag-count-line {\n  position: absolute;\n  left: 14px;\n  top: 29px;") && cssSource.includes(".bag-next-line {\n  position: absolute;\n  left: 116px;\n  top: 29px;\n  width: 98px;") && cssSource.includes(".bag-cap-bar {\n  position: absolute;\n  left: 14px;\n  top: 50px;\n  width: 200px;\n  height: 5px;"), "web bag capacity widgets match Client.lua layout");
check(cssSource.includes("#bag-rows {\n  position: absolute;\n  left: 14px;\n  top: 62px;\n  width: 200px;") && cssSource.includes("#power-label { top: 150px; }") && cssSource.includes(".quest-bar {\n  position: absolute;\n  left: 14px;\n  top: 68px;"), "web bag rows and status rows match the redesign spacing");
check(cssSource.includes(".status-panel {\n  position: absolute;\n  left: 12px;\n  top: 8px;\n  width: 272px;\n  height: 190px;") && cssSource.includes(".objective-panel {\n  position: absolute;\n  left: 50%;\n  top: 8px;\n  transform: translateX(-50%);"), "web status and objective panels match the redesigned HUD bounds");
for (const shown of [0, 1, 3, 12]) {
  const rowsHeight = Math.max(shown, 1) * bagStep;
  const totalY = bagRowsTop + rowsHeight + Number(bagBaseRule[1]);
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
luaRule(/local nextReward = Config\.nextRebirthReward\(rebirths, gainLevel\)/, "shop next rebirth reward calculation");
luaRule(/setShownText\(shopHintLabel, pick\(\("다음 환생: 환생 코인 \+%d개"\):format\(nextReward\), \("Next: \+%d Rebirth coins"\):format\(nextReward\)\)\)/, "shop hint shows the next rebirth reward");
luaRule(/local level = math\.clamp\(math\.floor\(tonumber\(levels\[item\.Id\]\) or 0\), 0, item\.MaxLevel\)/, "shop level clamp");
luaRule(/setShownText\(row\.Level, \("%d \/ %d"\):format\(level, item\.MaxLevel\)\)/, "shop level line");
luaRule(/setShownText\(row\.Effect, Config\.shopEffectText\(item\.Id, math\.max\(level, 1\), language\)\)/, "shop effect line");
luaRule(/setShownText\(row\.Button, pick\("최고 단계", "MAX"\)\)/, "shop max button line");
luaRule(/setShownText\(row\.Button, pick\(formatNumber\(cost\) \.\. " 환생 코인", formatNumber\(cost\) \.\. " Rebirth coins"\)\)/, "shop cost button line");
for (const coins of [0, 12, 1234, 1234567]) {
  eq(Ui.shop.coins(coins), lit("환생 코인 ") + luaFormatNumber(coins), "shop coins " + coins + " matches Client.lua");
}
eq(Ui.shop.hint({}), "다음 환생: 환생 코인 +1개", "shop hint shows the next rebirth reward");
eq(Ui.shop.hint({ Rebirths: 1, Shop: { RebirthGain: 0 } }), "다음 환생: 환생 코인 +2개", "shop hint follows the rebirth count");
eq(Ui.shop.hint({ Rebirths: 2, Shop: { RebirthGain: 2 } }), "다음 환생: 환생 코인 +5개", "shop hint adds the rebirth gain bonus");
eq(Ui.shop.hint({ Rebirths: -3, Shop: { RebirthGain: -2 } }), "다음 환생: 환생 코인 +1개", "shop hint ignores negative values");
eq(Ui.shop.hint({}, "en"), "Next: +1 Rebirth coins", "English shop hint shows the next rebirth reward");
eq(Ui.shop.hint({ Rebirths: 4, Shop: { RebirthGain: 5 } }, "en"), "Next: +10 Rebirth coins", "English shop hint follows count and bonus");
check(uiSource.includes("HudText.shop.hint(state, lang)"), "web UI updates the shop hint from state");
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
luaRule(/setShownText\(row\.Progress, pick\("1단계 완료 후", "After stage 1"\)\)/, "mine goal stage 2 locked line");
luaRule(/setShownText\(row\.Progress, \("%d \/ %d"\):format\(progress, goal\.Count\)\)/, "mine goal progress line");
luaRule(/setShownText\(mineGoalsCountLabel, \("%d \/ %d"\):format\(doneCount, totalCount\)\)/, "mine goals count line");
for (const info of Config.MINE_GOAL_AREAS) {
  const goals = Config.MINE_GOALS[info.Id];
  for (let i = 0; i < goals.length; i++) {
    const goal = goals[i];
    const label = info.Id + " stage " + (i + 1);
    eq(Ui.mineGoal.row(info, goal, 0, 0, "ko", true), {
      done: false, fill: 0, text: fmt(lit("환생 %d회 후"), [info.Required]), state: "locked",
    }, label + " locked row matches Client.lua");
    eq(Ui.mineGoal.row(info, goal, goal.Count, 0, "ko", true), {
      done: true, fill: 0, text: fmt(lit("환생 %d회 후"), [info.Required]), state: "locked",
    }, label + " completed but locked row still counts done, like Client.lua");
    if (i > 0) {
      eq(Ui.mineGoal.row(info, goal, 0, info.Required, "ko", false), {
        done: false, fill: 0, text: lit("1단계 완료 후"), state: "locked",
      }, label + " waits for stage 1 like Client.lua");
      eq(Ui.mineGoal.row(info, goal, 0, info.Required, "en", false), {
        done: false, fill: 0, text: fmt("After stage 1"), state: "locked",
      }, label + " stage 2 lock in English");
    }
    eq(Ui.mineGoal.row(info, goal, 1, info.Required, "ko", true), {
      done: false, fill: 1 / goal.Count, text: fmt(lit("%d / %d"), [1, goal.Count]), state: "progress",
    }, label + " partial row matches Client.lua");
    const doneRow = { done: true, fill: 1, text: lit("완료"), state: "done" };
    eq(Ui.mineGoal.row(info, goal, goal.Count, info.Required, "ko", true), doneRow, label + " complete row matches Client.lua");
    eq(Ui.mineGoal.row(info, goal, goal.Count + 10, info.Required, "ko", true), doneRow, label + " progress above Count counts as complete");
    eq(Ui.mineGoal.row(info, goal, -5, info.Required, "ko", true).text, fmt(lit("%d / %d"), [0, goal.Count]), label + " negative progress clamps at 0");
    eq(Ui.mineGoal.name(info, i + 1, "ko"), info.Title + " · " + (i + 1) + "단계", label + " row name matches Client.lua");
    eq(Ui.mineGoal.name(info, i + 1, "en"), info.TitleEn + " · Stage " + (i + 1), label + " English row name matches Client.lua");
  }
}
{
  const saved = {};
  for (const info of Config.MINE_GOAL_AREAS) {
    for (const goal of Config.MINE_GOALS[info.Id]) saved[goal.Id] = goal.Count;
  }
  saved[Config.MINE_GOALS[Config.MINE_GOAL_AREAS[0].Id][0].Id] = 0;
  let doneCount = 0;
  for (const info of Config.MINE_GOAL_AREAS) {
    for (const goal of Config.MINE_GOALS[info.Id]) {
      if (Ui.mineGoal.row(info, goal, saved[goal.Id], 0, "ko", true).done) doneCount += 1;
    }
  }
  eq(doneCount, MINE_GOAL_TOTAL - 1, "mine goal count includes completed stages even when locked");
  eq(Ui.count(doneCount, MINE_GOAL_TOTAL), fmt(lit("%d / %d"), [doneCount, MINE_GOAL_TOTAL]), "mine goals count label matches Client.lua");
}

// --- daily goals panel --------------------------------------------
luaRule(/setShownText\(row\.Text, Config\.dailyGoalText\(goal, day, language\)\)/, "daily goal dynamic text line");
luaRule(/setShownText\(row\.Progress, \("진행 %d \/ %d"\):format\(progress, goal\.Count\)\)/, "daily goal progress line");
luaRule(/setShownText\(row\.Progress, pick\(\("환생 %d회 후"\):format\(dailyArea\.Required\), \("Rebirth %d\+"\):format\(dailyArea\.Required\)\)\)/, "daily area goal lock line");
luaRule(/setShownText\(row\.Progress, pick\("환생 후 강화 가능", "Rebirth to upgrade"\)\)/, "daily upgrade goal max gear line");
luaRule(/setShownText\(row\.Progress, pick\("완료", "Done"\)\)/, "daily goal complete line");
luaRule(/setShownText\(dailyGoalRows\.Count, \("%d \/ %d"\):format\(doneCount, #Config\.DAILY_GOALS\)\)/, "daily goals count line");
luaRule(/local weeklyUI = \(function\(\)/, "weekly goals panel builder");
luaRule(/setShownText\(ui\.Count, \("%d \/ %d"\):format\(doneCount, #Config\.WEEKLY_GOALS\)\)/, "weekly goals count line");
luaRule(/ui\.Header = label\(dailyGoalsPanel, "WeeklyHeader", "주간 목표 · 월요일 초기화"/, "weekly goals header label");
luaRule(/row\.Position = UDim2\.fromOffset\(14, baseY \+ 24 \+ \(i - 1\) \* 58\)/, "weekly goal row position");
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
  eq(Ui.dailyGoal.row(goal, 0, "ko", 3), goal.AreaGoal ? { text: "환생 3회 후", fill: 0, done: false } : { text: fmt(lit("진행 %d / %d"), [0, goal.Count]), fill: 0, done: false }, goal.Id + " row ignores locks unless it is the area goal");
  eq(Ui.dailyGoal.row(goal, -2), {
    text: fmt(lit("진행 %d / %d"), [0, goal.Count]), fill: 0, done: false,
  }, goal.Id + " negative progress clamps at 0");
}

// --- collection panel ---------------------------------------------
luaRule(/local rewardLabel = label\(row, "Reward", \("첫 발견 \+%d 코인"\):format\(ore\.DiscoverReward or 0\)/, "collection reward label");
luaRule(/local recordLabel = label\(row, "Record", ""/, "collection record label");
luaRule(/setShownText\(row\.Status, pick\("발견", "Found"\)\)/, "collection found line");
luaRule(/setShownText\(row\.Status, pick\("미발견", "Not found"\)\)/, "collection not found line");
luaRule(/setShownText\(row\.Record, area and Config\.textFor\(area, "Title", language\) or ""\)/, "collection record area line");
luaRule(/local sourceArea = Config\.oreMineArea\(ore\.Id\)/, "collection finds the source mine for an unfound ore");
luaRule(/setShownText\(row\.Record, sourceArea and Config\.textFor\(sourceArea, "Title", language\) or ""\)/, "collection record hints the source mine for an unfound ore");
luaRule(/setShown\(row\.Record, "TextColor3", MUTED\)/, "collection unfound source hint is muted");
luaRule(/setShown\(row\.Record, "TextColor3", ACCENT\)/, "collection found record is highlighted");
luaRule(/setShownText\(collectionCountLabel, \("%d \/ %d"\):format\(count, #Config\.ORES\)\)/, "collection count line");
for (const ore of Config.ORES) {
  eq(Ui.collection.reward(ore.DiscoverReward), fmt(lit("첫 발견 +%d 코인"), [luaOr(ore.DiscoverReward, 0)]), ore.Id + " collection reward matches Client.lua");
}
eq(Ui.collection.reward(undefined), fmt(lit("첫 발견 +%d 코인"), [0]), "collection reward defaults to 0 like Client.lua");
eq(Ui.collection.status(true), lit("발견"), "collection found status matches Client.lua");
eq(Ui.collection.status(false), lit("미발견"), "collection not found status matches Client.lua");
for (const info of Config.MINE_AREAS) {
  eq(Ui.collection.record(info, "ko"), info.Title, info.Id + " discovery record shows the area title in Korean");
  eq(Ui.collection.record(info, "en"), info.TitleEn, info.Id + " discovery record shows the area title in English");
}
eq(Ui.collection.record(null, "ko"), "", "missing discovery record shows empty text");
eq(Ui.collection.record(Config.oreMineArea("Obsidian"), "ko"), "심층 광산", "unfound deep ore hints the deep mine");
eq(Ui.collection.record(Config.oreMineArea("Sapphire"), "en"), "Frost Mine", "unfound frost ore hints the frost mine in English");
luaRule(/collectionRows\.Bonus = label\(collectionPanel, "Bonus"/, "collection bonus label");
luaRule(/collectionRows\.Bonus = label\(collectionPanel, "Bonus", "", UDim2\.fromOffset\(14, 52 \+ math\.ceil\(#Config\.ORES \/ uiLayout.CollectionColumns\) \* 44 \+ 2\)/, "collection bonus label sits under the rows");
luaRule(/setShownText\(collectionRows\.Bonus, pick\("광산 도감 완성 보상: ", "Collection bonus: "\) \.\. table\.concat\(bonusParts, " · "\)\)/, "collection bonus text joins the mine parts");
lit("광산 도감 완성 보상: ");
lit("Collection bonus: ");
lit(" ✓");
lit("%s %d");
lit(" · ");
eq(Ui.collection.bonus({}), "광산 도감 완성 보상: 일반 200 · 심층 4000 · 용암 8000 · 빙하 16000", "collection bonus Korean matches Client.lua");
eq(Ui.collection.bonus({ Mine: true }), "광산 도감 완성 보상: 일반 ✓ · 심층 4000 · 용암 8000 · 빙하 16000", "collection bonus marks a claimed mine");
eq(Ui.collection.bonus({}, "en"), "Collection bonus: Main 200 · Deep 4000 · Lava 8000 · Frost 16000", "collection bonus English matches Client.lua");
eq(Ui.collection.bonus({ Mine: true, Frost: true }, "en"), "Collection bonus: Main ✓ · Deep 4000 · Lava 8000 · Frost ✓", "collection bonus English claimed mines");
check(uiSource.includes("collection-bonus") && cssSource.includes(".col-bonus"), "web collection panel has the bonus line");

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
luaRule(/guideBtn\.Parent = hudRoot/, "guide button sits outside the secondary menu");
luaRule(/guideBtn\.Position = UDim2\.new\(0\.5, math\.floor\(objectiveWidth \/ 2\) - 10, 0, objectiveY \+ 5\)/, "guide button sits in the objective header's upper-right corner");
luaRule(/tutorialFrame\.Position = UDim2\.new\(0\.5, 0, 0, tutorialTop\)/, "tutorial card sits below the objective on both layouts");
luaRule(/setShownText\(guideBtn, pick\("현재 목표", "Current Goal"\)\)/, "guide button label follows the language");
luaRule(/if DeepMineGuideOpen and type\(step\) == "number" and step < 0 then/, "local guide hide skips the server request");
luaRule(/setShownText\(tutorialSkip, localGuide and pick\("숨기기", "Hide"\) or pick\("건너뛰기", "Skip"\)\)/, "local guide uses the hide label");
for (const s of [{ TutorialStep: 0, Quest: { Text: "광물 3개 캐기" } }, { TutorialStep: -1 }, null, {}]) {
  eq(Ui.guideAvailable(s), false, "guide button hidden without a skipped quest: " + JSON.stringify(s));
}
eq(Ui.guideAvailable({ TutorialStep: -1, Quest: { Text: "광물 10개 캐기" } }), true, "guide button available after skipping with a quest");
const localQuest = { Text: "광물 10개 캐기", Count: 10, Progress: 2, Repeat: true };
eq(Ui.tutorial({ TutorialStep: -1, Quest: localQuest }, "ko", false), null, "skipped tutorial stays hidden while guide is closed");
eq(Ui.tutorial({ TutorialStep: -1, Quest: localQuest }, "ko", true), "지금 할 일: 광물 10개 캐기 (2/10)", "local guide shows the current repeat quest and progress");
eq(Ui.tutorial({ TutorialStep: -1, Quest: { Text: "Mine 10 ores", Count: 10, Progress: 3, Repeat: true } }, "en", true), "To do: Mine 10 ores (3/10)", "English local guide shows the current quest and progress");
{
  const upgradeRepeat = { Id: "Pickaxe", Repeat: true, Text: "곡괭이 또는 가방 강화하기", Hint: "노란색 곡괭이 강화 발판을 이용하세요", Progress: 0, Count: 1, Reward: 450, Label: "반복 목표 5 / 6" };
  const maxState = { Power: Config.maxPickaxePower(), Capacity: Config.maxBagCapacity() };
  const maxKo = Ui.quest(upgradeRepeat, maxState, "ko");
  eq(maxKo.hint, lit("둘 다 최고 단계 · 환생 후 다시 강화"), "max gear repeat upgrade hint matches Client.lua");
  eq(Ui.quest(upgradeRepeat, maxState, "en").hint, "Both maxed · Rebirth to upgrade", "English max gear repeat upgrade hint");
  eq(Ui.quest(upgradeRepeat, { Power: Config.maxPickaxePower(), Capacity: 50 }, "ko").hint, upgradeRepeat.Hint, "repeat upgrade hint keeps the pad hint when an upgrade remains");
  eq(Ui.quest({ Id: "Pickaxe", Text: "곡괭이 강화하기", Hint: "노란색 곡괭이 강화 발판을 이용하세요", Progress: 0, Count: 1, Reward: 200 }, maxState, "ko").hint, "노란색 곡괭이 강화 발판을 이용하세요", "tutorial pickaxe quest keeps its hint at max gear");
}
eq(Ui.tutorial({ TutorialStep: -1, Quest: { Text: "환생하기", Count: 1 } }, "ko", true), "지금 할 일: 환생하기", "local guide hides single-count progress");
eq(Ui.tutorial({ TutorialStep: -1 }, "ko", true), null, "local guide hides without a quest");
check(/TextWrapped = false/.test(clientLua), "Client.lua keeps the task banner on one line");
check(/TextTruncate = Enum\.TextTruncate\.AtEnd/.test(clientLua), "Client.lua truncates a long task line");
check(uiSource.includes('<button class="hud-btn guide-btn" id="btn-guide">') && cssSource.includes(".guide-btn {\n  left: calc(50% + min(210px, 50% - 12px) - 98px);\n  top: 13px;"), "web HUD has a guide button anchored inside the objective header");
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
for (const call of ["HudText.initialHud(", "HudText.status(", "HudText.quest(", "HudText.bag.", "HudText.shop.", "HudText.achievement.", "HudText.mineGoal.", "HudText.dailyGoal.", "HudText.collection.", "HudText.settings.", "HudText.tutorial(", "HudText.feedback(", "HudText.feedbackSnapshot("]) {
  check(uiSource.includes(call), "web/ui.js uses " + call);
}


// --- English language parity --------------------------------------
{
  const LEN = Ui.labelsFor("en");
  eq(Ui.labelsFor("ko"), Ui.labels, "labelsFor ko returns the Korean labels");
  for (const key of ["bag", "close", "skip", "shop", "achievements", "mineGoals", "dailyGoals", "collection", "settings", "emptyBag", "totalLabel", "collapse", "expand", "collectionButton", "settingsButton"]) {
    lit(LEN[key]);
  }
  eq(LEN.bag, "Ore Bag", "English bag label");
  eq(LEN.close, "Close", "English close label");
  eq(LEN.skip, "Skip", "English skip label");
  eq(LEN.shop, "Rebirth Shop", "English shop title");
  eq(LEN.achievements, "Achievements", "English achievements title");
  eq(LEN.mineGoals, "Mine Goals", "English mine goals title");
  eq(LEN.dailyGoals, "Daily & Weekly Goals", "English daily goals title");
  eq(LEN.collection, "Ore Collection", "English collection title");
  eq(LEN.settings, "Settings", "English settings title");
  eq(LEN.emptyBag, "Empty", "English empty bag label");
  eq(LEN.totalLabel, "Total value", "English bag total label");
  eq(LEN.collapse, "Hide", "English collapse label");
  eq(LEN.expand, "Show", "English expand label");
  eq(LEN.collectionButton, "Ore Book", "English collection button");
  eq(LEN.settingsButton, "Settings", "English settings button");
  eq(LEN.menu.daily, "Daily Reward", "English daily button");
  eq(LEN.menu.shop, "Rebirth Shop", "English shop button");
  eq(LEN.menu.achievements, "Achievements", "English achievements button");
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
  eq(init.bagNext, "Next 50 · 80 coins", "English initial next bag upgrade");
  eq(init.power, "Pickaxe power 1", "English initial power");
  eq(init.rebirth, "Rebirth 0 · Ore value +0%", "English initial rebirth");
  eq(init.pickaxe, "Wooden Pickaxe · Lv 1/20", "English initial pickaxe info");
  eq(init.area, "Location: Lobby", "English initial area label");
  eq(init.areaOres, "Use a mine gate pad to enter", "English initial area ores hint");
  eq(init.nextArea, "Next: Deep Mine (Rebirth 1 required)", "English initial next mine hint in lobby");
  eq(init.questText, Config.QUESTS[0].TextEn, "English initial quest text");
  eq(init.questReward, "+" + Config.QUESTS[0].Reward + " coins", "English initial quest reward");
  eq(init.questHint, Config.QUESTS[0].HintEn, "English initial quest hint");
  eq(init.shopCoins, "Rebirth coins 0", "English initial shop coins");
  eq(init.shopHint, "Next: +1 Rebirth coins", "English initial shop next rebirth hint");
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
    pickaxe: "Iron Pickaxe · Lv 3/20",
    area: "Location: Lobby", areaOres: "Use a mine gate pad to enter", nextArea: "Next: Lava Mine (Rebirth 3 required)", boss: "",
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
  const dailyAreaGoal = Config.DAILY_GOALS.find((g) => g.AreaGoal);
  eq(Ui.dailyGoal.row(dailyAreaGoal, 0, "en", 5), { text: "Rebirth 5+", fill: 0, done: false }, "English daily area goal lock matches Client.lua");
  eq(Ui.dailyGoal.row(dailyAreaGoal, 0, "ko", 5), { text: "환생 5회 후", fill: 0, done: false }, "Korean daily area goal lock matches Client.lua");
  lit("Rebirth %d+");
  const dailyUpgradeGoal = Config.DAILY_GOALS.find((g) => g.Id === "DailyUpgrade");
  eq(Ui.dailyGoal.row(dailyUpgradeGoal, 0, "en", 0, true), { text: "Rebirth to upgrade", fill: 0, done: false }, "English daily upgrade max gear hint matches Client.lua");
  eq(Ui.dailyGoal.row(dailyUpgradeGoal, 0, "ko", 0, true), { text: lit("환생 후 강화 가능"), fill: 0, done: false }, "Korean daily upgrade max gear hint matches Client.lua");
  eq(Ui.dailyGoal.row(dailyUpgradeGoal, 1, "ko", 0, true), { text: lit("완료"), fill: 1, done: true }, "completed daily upgrade stays done at max gear");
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

// --- miner rank row (Client.lua vs web/ui.js) ---
{
  luaRule(/Caption = label\(achievementsPanel, "RankCaption", "광부 등급"/, "miner rank caption label");
  luaRule(/Name = label\(achievementsPanel, "RankName", "광부 지망생"/, "miner rank name label");
  luaRule(/setShownText\(minerRankUI\.Reward, pick\("다음 \+%d 코인", "Next \+%d coins"\):format\(nextRank\.Reward\)\)/, "miner rank next reward text");
  luaRule(/setShownText\(minerRankUI\.Progress, \("%d \/ %d"\):format\(math\.clamp\(mined, 0, nextRank\.Mined\), nextRank\.Mined\)\)/, "miner rank progress text");
  luaRule(/setShownText\(minerRankUI\.Progress, pick\("최고 등급", "Max rank"\)\)/, "miner rank max text");
  lit("광부 등급");
  lit("최고 등급");
  eq(Ui.minerRank.caption("ko"), lit("광부 등급"), "miner rank caption matches Client.lua");
  eq(Ui.minerRank.caption("en"), "Miner Rank", "English miner rank caption");
  const nextRank = Config.MINER_RANKS[1];
  eq(Ui.minerRank.row(1, 14, "ko"), {
    name: fmt(lit("광부 지망생"), []),
    reward: fmt(lit("다음 +%d 코인"), [nextRank.Reward]),
    progress: fmt(lit("%d / %d"), [14, nextRank.Mined]),
    maxed: false,
  }, "miner rank row matches Client.lua");
  eq(Ui.minerRank.row(1, 99, "ko").progress, fmt(lit("%d / %d"), [nextRank.Mined, nextRank.Mined]), "miner rank progress caps at the next threshold");
  const lastIndex = Config.MINER_RANKS.length;
  eq(Ui.minerRank.row(lastIndex, 99999, "ko"), {
    name: Config.MINER_RANKS[lastIndex - 1].Name, reward: "", progress: lit("최고 등급"), maxed: true,
  }, "max miner rank row matches Client.lua");
  eq(Ui.minerRank.row(1, 14, "en"), {
    name: Config.MINER_RANKS[0].NameEn,
    reward: "Next +" + nextRank.Reward + " coins",
    progress: "14 / " + nextRank.Mined,
    maxed: false,
  }, "English miner rank row");
  eq(Ui.minerRank.row(lastIndex, 99999, "en").progress, "Max rank", "English max miner rank text");
  check(uiSource.includes("id=\"miner-rank-row\"") && uiSource.includes("const ACHIEVEMENTS_RANK_ROW_HEIGHT = 46;"), "web achievements panel reserves the miner rank row");
}

// --- boss milestone row (Client.lua vs web/ui.js) ---
{
  luaRule(/minerRankUI\.BossCaption = label\(achievementsPanel, "BossCaption", "보스 누적 보상"/, "boss milestone caption label");
  luaRule(/setShownText\(minerRankUI\.BossReward, pick\("다음 \+%d 코인", "Next \+%d coins"\):format\(nextBoss\.Reward\)\)/, "boss milestone next reward text");
  luaRule(/setShownText\(minerRankUI\.BossProgress, \("%d \/ %d"\):format\(math\.clamp\(kills, 0, nextBoss\.Kills\), nextBoss\.Kills\)\)/, "boss milestone progress text");
  luaRule(/setShownText\(minerRankUI\.BossProgress, pick\("모두 달성", "All done"\)\)/, "boss milestone max text");
  luaRule(/setShownText\(minerRankUI\.BossCaption, pick\("보스 누적 보상", "Boss Milestones"\)\)/, "boss milestone caption follows the language");
  lit("보스 누적 보상");
  lit("누적 %d번 격파");
  lit("모두 달성");
  eq(Ui.bossMilestone.caption("ko"), lit("보스 누적 보상"), "boss milestone caption matches Client.lua");
  eq(Ui.bossMilestone.caption("en"), "Boss Milestones", "English boss milestone caption");
  eq(Ui.bossMilestone.row(0, "ko"), {
    count: fmt(lit("누적 %d번 격파"), [0]),
    reward: fmt(lit("다음 +%d 코인"), [Config.BOSS_KILL_MILESTONES[0].Reward]),
    progress: fmt("%d / %d", [0, Config.BOSS_KILL_MILESTONES[0].Kills]),
    maxed: false,
  }, "boss milestone row at zero kills matches Client.lua");
  eq(Ui.bossMilestone.row(4, "ko"), {
    count: "누적 4번 격파", reward: "다음 +10000 코인", progress: "4 / 5", maxed: false,
  }, "boss milestone row before the first reward matches Client.lua");
  eq(Ui.bossMilestone.row(5, "ko"), {
    count: "누적 5번 격파", reward: "다음 +30000 코인", progress: "5 / 15", maxed: false,
  }, "boss milestone row moves to the second reward");
  eq(Ui.bossMilestone.row(39, "ko").progress, "39 / 40", "boss milestone progress toward the last reward");
  eq(Ui.bossMilestone.row(40, "ko"), {
    count: "누적 40번 격파", reward: "", progress: lit("모두 달성"), maxed: true,
  }, "max boss milestone row matches Client.lua");
  eq(Ui.bossMilestone.row(0, "en"), {
    count: "0 defeats", reward: "Next +10000 coins", progress: "0 / 5", maxed: false,
  }, "English boss milestone row");
  eq(Ui.bossMilestone.row(1, "en").count, "1 defeat", "English boss milestone singular");
  eq(Ui.bossMilestone.row(40, "en"), {
    count: "40 defeats", reward: "", progress: "All done", maxed: true,
  }, "English max boss milestone row");
  check(uiSource.includes("id=\"boss-milestone-row\"") && uiSource.includes("const ACHIEVEMENTS_BOSS_ROW_HEIGHT = 46;")
    && uiSource.includes("const ACHIEVEMENTS_PANEL_HEIGHT = 40 + ACHIEVEMENTS_RANK_ROW_HEIGHT + ACHIEVEMENTS_BOSS_ROW_HEIGHT + Config.ACHIEVEMENTS.length * 46 + 6;"),
    "web achievements panel reserves the boss milestone row");
}

// --- weekly goals in the daily goals panel (Client.lua vs web/ui.js) ---
{
  luaRule(/ui\.Header = label\(dailyGoalsPanel, "WeeklyHeader", "주간 목표 · 월요일 초기화"/, "weekly goals header label");
  luaRule(/pick\("%d개 완료 보너스: 환생 코인 \+%d개", "All %d done: \+%d Rebirth %s"\):format\(#Config\.WEEKLY_GOALS, bonusCoins, bonusCoins == 1 and "coin" or "coins"\)/, "weekly bonus preview format");
  luaRule(/setShownText\(ui\.Bonus, pick\("이번 주 완주 보너스 받음", "Weekly bonus claimed this week"\)\)/, "weekly bonus claimed text");
  lit("주간 목표 · 월요일 초기화");
  lit("%d개 완료 보너스: 환생 코인 +%d개");
  lit("이번 주 완주 보너스 받음");
  eq(Ui.weeklyGoal.header("ko"), lit("주간 목표 · 월요일 초기화"), "weekly header matches Client.lua");
  eq(Ui.weeklyGoal.header("en"), "Weekly Goals · Resets Monday", "English weekly header");
  eq(Ui.weeklyGoal.bonus(3, 1, "ko"), fmt(lit("%d개 완료 보너스: 환생 코인 +%d개"), [3, 1]), "weekly bonus preview matches Client.lua");
  eq(Ui.weeklyGoal.bonus(3, 1, "en"), "All 3 done: +1 Rebirth coin", "English weekly bonus preview");
  eq(Ui.weeklyGoal.bonus(3, 2, "en"), "All 3 done: +2 Rebirth coins", "English weekly bonus plural");
  eq(Ui.weeklyGoal.claimed("ko"), lit("이번 주 완주 보너스 받음"), "weekly bonus claimed matches Client.lua");
  eq(Ui.weeklyGoal.claimed("en"), "Weekly bonus claimed this week", "English weekly bonus claimed");
  const wg = Config.WEEKLY_GOALS[0];
  eq(Ui.weeklyGoal.row(wg, 40, "ko"), { text: fmt(lit("진행 %d / %d"), [40, wg.Count]), fill: 40 / wg.Count, done: false }, "weekly goal progress row matches Client.lua");
  eq(Ui.weeklyGoal.row(wg, wg.Count, "ko"), { text: lit("완료"), fill: 1, done: true }, "weekly goal done row matches Client.lua");
  eq(Ui.weeklyGoal.row(wg, 40, "en").text, "Progress 40 / " + wg.Count, "English weekly goal progress");
  eq(Ui.weeklyGoal.row(wg, wg.Count, "en").text, "Done", "English weekly goal done");
  check(uiSource.includes("id=\"weekly-header\"") && uiSource.includes("data-weekly-goal=\"${goal.Id}\"") && uiSource.includes("id=\"weekly-bonus\""), "web weekly goal elements exist");
  check(uiSource.includes("40 + Config.DAILY_GOALS.length * 58 + 24 + Config.WEEKLY_GOALS.length * 58 + 26"), "web daily goals panel height includes the weekly section");
}

// --- coop HUD badge (Client.lua vs web/ui.js) ---
{
  lit("함께 채굴 %d명 · 속도 +%d%%");
  lit("함께 채굴 %d명 · 속도 +%d%% · 행운 +%d%%");
  luaRule(/setShownText\(bossLabel, pick\(\("함께 채굴 %d명 · 속도 \+%d%%"\):format\(others \+ 1, speedPct\), \("Mining together x%d · speed \+%d%%"\):format\(others \+ 1, speedPct\)\)\)/, "coop HUD badge text");
  luaRule(/setShownText\(bossLabel, pick\(\("함께 채굴 %d명 · 속도 \+%d%% · 행운 \+%d%%"\):format\(others \+ 1, speedPct, luckPct\), \("Mining together x%d · speed \+%d%% · luck \+%d%%"\):format\(others \+ 1, speedPct, luckPct\)\)\)/, "coop HUD luck badge text");
  luaRule(/local ability = Config\.abilityFor\(\{Rebirths = state\.Rebirths or 0, SpecialAbility = state\.SpecialAbility or "", RebirthShop = shop\}\)\s*\n\s*local cooldownMult = ability and \(tonumber\(ability\.CooldownMultiplier\) or 1\) or 1\s*\n\s*setPlayerAttributeIfChanged\("MiningCooldown", Config\.coopMineCooldown\(speedLevel, coopOthers\) \* cooldownMult\)/, "client mining cooldown includes coop bonus and special ability");
  luaRule(/local coop = type\(state\) == "table" and state\.Coop or nil\s*\n\s*local others = type\(coop\) == "table"/, "client reads the coop bonus from state");
}

// --- pickaxe skin pass shop row (Client.lua) ---
{
  lit("곡괭이 외형 패스");
  lit("곡괭이 외형 3종 · 영구");
  lit("외형 바꾸기");
  lit("현재 외형: %s · 누르면 다음 외형");
  luaRule(/addSpecialShopOffer\("PickaxeSkin", "SkinPass", skinOffer\.PassId, "곡괭이 외형 패스", "Pickaxe Skin Pass",\s*\n\s*"곡괭이 외형 3종 · 영구", "3 pickaxe skins · permanent"\)/, "skin pass shop row uses the configured pass ID");
  luaRule(/if offerDef\.Kind == "SkinPass" and type\(currentState\) == "table" and currentState\.SkinPassOwned == true then\s*\n\s*remotes:WaitForChild\("StateRequest"\):FireServer\("Skin", Config\.nextPickaxeSkin\(currentState\.PickaxeSkin\)\)/, "owned skin button cycles through StateRequest");
  luaRule(/setShownText\(row\.Desc, pick\("현재 외형: %s · 누르면 다음 외형", "Current skin: %s · tap for next"\):format\(pick\(currentSkin\.Name, currentSkin\.NameEn\)\)\)/, "owned skin row shows the current skin");
  luaRule(/elseif offer\.Key == "PickaxeSkin" and skinOwned then\s*\n\s*lockedText = pick\("외형 바꾸기", "Change Skin"\)/, "owned skin button text");
  luaRule(/if offer\.Key == "PickaxeSkin" and skinOwned then enabled = true end/, "owned skin button stays enabled");
  luaRule(/if \(tonumber\(offer\.Id\) or 0\) > 0 then\s*\n\s*local info = specialOfferInfo\[offer\.Key\]/, "special shop skips price lookups for offers without an ID");
}

// --- lucky vein HUD banner (Client.lua) ---
{
  lit("행운 광맥 · 남은 %d초");
  lit("%s 행운 광맥 · 남은 %d초");
  luaRule(/local lucky = type\(state\) == "table" and state\.LuckyVein or nil\s*\n\s*local luckyActive = type\(lucky\) == "table" and lucky\.Active == true/, "client reads the lucky vein banner state");
  luaRule(/if luckyActive then\s*\n\s*local remaining = math\.max\(0, math\.floor\(\(tonumber\(lucky\.EndsAt\) or 0\) - os\.time\(\)\)\)/, "lucky vein banner counts down from the end time");
  luaRule(/setShownText\(bossLabel, \("행운 광맥 · 남은 %d초"\):format\(remaining\)\)/, "lucky vein banner in its mine");
  luaRule(/setShownText\(bossLabel, \("%s 행운 광맥 · 남은 %d초"\):format\(title, remaining\)\)/, "lucky vein banner names another mine");
  luaRule(/or \(type\(currentState\.LuckyVein\) == "table" and currentState\.LuckyVein\.Active == true\)\s*\n\s*or comboShown\) then\s*\n\s*refreshBossLabel\(\)/, "lucky vein countdown refreshes every second");
}

// --- mining combo HUD (Client.lua vs web/ui.js) ---
{
  lit("연속 채굴 %d콤보");
  luaRule(/local combo = type\(state\) == "table" and state\.Combo or nil\s*\n\s*local comboCount = type\(combo\) == "table" and math\.max\(0, math\.floor\(tonumber\(combo\.Count\) or 0\)\) or 0\s*\n\s*local comboActive = comboCount > 0 and os\.time\(\) < \(tonumber\(combo\.EndsAt\) or 0\)/, "client reads the combo state");
  luaRule(/elseif comboActive then\s*\n\s*bossLabel\.TextSize = 12\s*\n\s*setShown\(bossLabel, "TextColor3", GOLD\)/, "combo HUD uses the smaller gold text");
  luaRule(/setShownText\(bossLabel, pick\(\("연속 채굴 %d콤보"\):format\(comboCount\), \("Mining combo x%d"\):format\(comboCount\)\)\)/, "combo HUD text matches Client.lua");
  luaRule(/if comboShown and os\.time\(\) >= \(tonumber\(combo\.EndsAt\) or 0\) then\s*\n\s*combo\.Count = 0/, "client clears an expired combo");
  eq(Ui.boss({ Combo: { Count: 7, EndsAt: 100 } }, "ko", 90), fmt(lit("연속 채굴 %d콤보"), [7]), "web combo HUD Korean text");
  eq(Ui.boss({ Combo: { Count: 7, EndsAt: 100 } }, "en", 90), "Mining combo x7", "web combo HUD English text");
  eq(Ui.boss({ Combo: { Count: 7, EndsAt: 100 } }, "ko", 100), "", "web combo HUD hides after the end time");
  check(Ui.boss({ Boss: { EndsAt: 200, Health: 90, MaxHealth: 120 }, Combo: { Count: 7, EndsAt: 300 } }, "ko", 100).indexOf("보스") === 0, "web boss HUD keeps priority over the combo");
  check(uiSource.includes("const state = core.getState();\n      if (changed) renderAll();\n      else if (state.Boss || (state.Combo && state.Combo.Count > 0)) renderStatus(state);"), "web HUD re-renders while a combo is active");
}

// --- next boss ore HUD (Client.lua vs web/ui.js) ---
{
  lit("다음 보스 광물까지 %d개");
  lit("다음 광물: 보스 출현");
  luaRule(/elseif type\(state\) == "table" and type\(state\.Area\) == "string" and state\.Area ~= "Lobby" and type\(state\.NextBoss\) == "number" then/, "client shows next boss text only in a mine");
  luaRule(/bossLabel\.TextSize = 11\s*\n\s*setShown\(bossLabel, "TextColor3", MUTED\)/, "next boss HUD uses the small muted text");
  luaRule(/setShownText\(bossLabel, pick\(\("다음 보스 광물까지 %d개"\):format\(remaining\), \("Next boss ore in %d ores"\):format\(remaining\)\)\)/, "next boss HUD text matches Client.lua");
  luaRule(/setShownText\(bossLabel, pick\("다음 광물: 보스 출현", "Next ore: boss appears"\)\)/, "next boss HUD next-ore text matches Client.lua");
  eq(Ui.boss({ Area: "Mine", NextBoss: 20 }, "ko", 90), fmt(lit("다음 보스 광물까지 %d개"), [20]), "web next boss HUD Korean text");
  eq(Ui.boss({ Area: "Deep", NextBoss: 7 }, "en", 90), "Next boss ore in 7 ores", "web next boss HUD English text");
  eq(Ui.boss({ Area: "Mine", NextBoss: 0 }, "ko", 90), lit("다음 광물: 보스 출현"), "web next boss HUD next-ore Korean text");
  eq(Ui.boss({ Area: "Mine", NextBoss: 0 }, "en", 90), "Next ore: boss appears", "web next boss HUD next-ore English text");
  eq(Ui.boss({ Area: "Lobby", NextBoss: 20 }, "ko", 90), "", "web next boss HUD hides in the lobby");
  eq(Ui.boss({ Area: "Mine", NextBoss: 3, Combo: { Count: 2, EndsAt: 100 } }, "ko", 90), fmt(lit("연속 채굴 %d콤보"), [2]), "web combo keeps priority over the next boss HUD");
  check(Ui.boss({ Area: "Mine", NextBoss: 3, Boss: { EndsAt: 200, Health: 90, MaxHealth: 120 } }, "ko", 90).indexOf("보스") === 0, "web boss keeps priority over the next boss HUD");
}

// --- shared HUD panel surface ------------------------------------
check(clientLua.includes("bagPanel.BackgroundColor3 = Color3.new(1, 1, 1)")
  && clientLua.includes("bagPanel.BackgroundTransparency = 0.06")
  && clientLua.includes("corner(bagPanel, 16)")
  && clientLua.includes("panelShade.Parent = bagPanel")
  && clientLua.includes("Color3.fromRGB(44, 58, 80)")
  && clientLua.includes("Color3.fromRGB(16, 21, 32)"),
  "bag panel shares the dark gradient surface and rounded corners");
check(clientLua.includes("local function makePopupPanel") && clientLua.includes("Color3.fromRGB(46, 60, 82)")
  && clientLua.includes("Color3.fromRGB(16, 21, 32)"),
  "popup panel keeps its dark gradient surface");

// --- progress track palette --------------------------------------
check((clientLua.match(/BackgroundColor3 = Color3\.fromRGB\(27, 35, 49\)/g) || []).length >= 4,
  "all quest and status progress tracks use the unified cool dark surface");
check(!clientLua.includes("BackgroundColor3 = Color3.fromRGB(54, 48, 42)"),
  "legacy warm-brown progress tracks are removed");




// --- unified button interaction and shape -------------------------
check(clientLua.includes("button.Active = enabled") && clientLua.includes("button.AutoButtonColor = enabled"),
  "disabled buttons reject input and disable hover/press tint");
check(clientLua.includes("outline.Thickness = 1.5") && clientLua.includes("buttonCorner.CornerRadius = UDim.new(0, 8)"),
  "buttons share a consistent thin outline and corner radius");
check(clientLua.includes("button.TextTruncate = Enum.TextTruncate.AtEnd"),
  "long button labels truncate instead of spilling outside narrow buttons");
check(clientLua.includes("setButtonEnabled(confirm, enabled)") && clientLua.includes("setButtonEnabled(stationPanel.Confirm, enabled)"),
  "station confirmation buttons use the same enabled/disabled visual and input state");
check(!clientLua.includes("confirm.BackgroundTransparency = enabled and 0 or 0.45"),
  "station confirmation buttons no longer use a separate disabled appearance");



// --- responsive HUD bounds and button row -------------------------
check(clientLua.includes("uiLayout.ButtonRowWidth = uiLayout.ButtonX3 + uiLayout.ButtonWidth")
  && clientLua.includes("uiLayout.ButtonRowFits = uiLayout.ButtonRowWidth <= uiLayout.StatusWidth"),
  "three-button rows are measured against the status panel width on touch and desktop layouts");
check(clientLua.includes("local availableWidth = math.max(1, width - 24)")
  && clientLua.includes("local availableHeight = math.max(1, height - 24)")
  && clientLua.includes("math.clamp(scale, 0.48, 1)"),
  "HUD scaling keeps a viewport margin and handles compact window sizes safely");

// --- growth restructure UI parity -----------------------------------
{
  lit("특수 능력");
  lit("첫 환생 후 선택");
  lit("환생 미리보기");
  lit("환생하기");
  lit("선택됨");
  lit("선택");
  lit("잠금");
  lit("환생 %d회차 → %d회차");
  lit("광물 가치 +%d%% → +%d%%");
  lit("환생 코인 +%d");
  lit("초기화");
  lit("유지");
  lit("· 환생 상점 · 특수 능력 · 도감 · 업적");
  lit("준비 완료 · %s 기준 곡괭이 %d단계");
  lit("곡괭이 %d단계 필요 (현재 %d단계)");
  lit("코인 %s 부족");
  eq(Ui.ability.title("ko"), lit("특수 능력"), "ability section title matches Client.lua");
  eq(Ui.ability.hint("en"), lit("Choose after first rebirth"), "ability section hint matches Client.lua");
  eq(Ui.ability.row(Config.ABILITIES[0], { Rebirths: 0 }, "ko").button, lit("잠금"), "locked ability button matches Client.lua");
  eq(Ui.ability.row(Config.ABILITIES[0], { Rebirths: 1, SpecialAbility: "Prospector" }, "ko").button, lit("선택됨"), "selected ability button matches Client.lua");
  eq(Ui.ability.row(Config.ABILITIES[1], { Rebirths: 1, SpecialAbility: "Prospector" }, "ko").button, lit("선택"), "unselected ability button matches Client.lua");
  const pv = Config.rebirthPreview({ Rebirths: 0, PickaxePower: 8, Coins: Config.rebirthCost(0), Ores: { Stone: 1 }, RebirthShop: {} });
  const view = Ui.rebirth.preview(pv, { Capacity: 50 }, "ko");
  eq(view.title, lit("환생 미리보기"), "preview title matches Client.lua");
  eq(view.confirm, lit("환생하기"), "preview confirm label matches Client.lua");
  eq(view.requirement, fmt(lit("준비 완료 · %s 기준 곡괭이 %d단계"), ["일반 광산", 5]), "preview ready requirement matches Client.lua");
  check(view.text.includes(fmt(lit("환생 %d회차 → %d회차"), [0, 1])), "preview text uses Client.lua rebirth line");
  check(view.text.includes(fmt(lit("광물 가치 +%d%% → +%d%%"), [0, 25])), "preview text uses Client.lua value line");
  check(view.text.includes(fmt(lit("환생 코인 +%d"), [1])), "preview text uses Client.lua coin line");
  check(view.text.includes(lit("· 환생 상점 · 특수 능력 · 도감 · 업적")), "preview text uses Client.lua kept line");
  check(view.text.includes(lit("유지")), "preview text uses Client.lua kept header");
  check(view.text.includes(lit("초기화")), "preview text uses Client.lua reset header");
  const blocked = Config.rebirthPreview({ Rebirths: 1, PickaxePower: 8, Coins: 0, RebirthShop: {} });
  const blockedView = Ui.rebirth.preview(blocked, { Capacity: 30 }, "ko");
  eq(blockedView.requirement, fmt(lit("곡괭이 %d단계 필요 (현재 %d단계)"), [10, 5]) + " · " + fmt(lit("코인 %s 부족"), ["45,000"]), "blocked preview requirement matches Client.lua");
  check(clientLua.includes('makePopupPanel("RebirthPreviewPanel"'), "Client has rebirth preview panel");
  check(clientLua.includes('FireServer("RebirthConfirm")') && clientLua.includes('FireServer("RebirthCancel")'), "Client sends preview confirm and cancel");
  check(clientLua.includes('FireServer("Ability", ability.Id)'), "Client sends ability choice through StateRequest");
  check(clientLua.includes('uiLayout.ShopPanelHeight = 52 + #Config.REBIRTH_SHOP * 46 + 22 + #Config.ABILITIES * 38 + 6'), "Client shop panel height includes ability rows");
  check(uiSource.includes('id="rebirth-preview-panel"') && uiSource.includes('data-ability="${ability.Id}"'), "web HUD has ability rows and rebirth preview panel");
  check(uiSource.includes('core.chooseAbility(abilityBtn.dataset.ability)') && uiSource.includes('core.getRebirthPreview()'), "web HUD wires ability choices and preview");
  check(uiSource.includes('Config.ABILITIES.length * 38 + 6'), "web shop panel height includes ability rows");
  check(cssSource.includes(".ability-row") && cssSource.includes("#rebirth-preview-text") && cssSource.includes("#rebirth-preview-requirement"), "web CSS styles abilities and rebirth preview");
}

console.log("UI PARITY TESTS PASSED: " + passed);


// --- responsive graphics device cap --------------------------------
check(clientLua.includes("local function refreshGraphicsDeviceCap()")
  && clientLua.includes("local nextCap = touchLayout and (width < 700 and 1 or 2) or 3"),
  "graphics device cap is recalculated from the current viewport width");
check(clientLua.includes('camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshGraphicsDeviceCap)')
  && clientLua.includes('workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()'),
  "graphics device cap follows viewport resizing and camera replacement");
check(clientLua.includes("if graphicsProfileIndex > graphicsDeviceCap then")
  && clientLua.includes("publishGraphicsProfile(graphicsDeviceCap)"),
  "graphics profile is immediately clamped when the viewport becomes more constrained");
check(clientLua.includes("graphicsGoodWindows = 0")
  && clientLua.includes("if averageFps >= 58 then"),
  "graphics profile recovery waits for stable FPS windows after a viewport expansion");

// --- persistent, user-assignable hotbar ---------------------------
check(clientLua.includes('local savedSlotNames = {"StarterPickaxe", "", "", "", ""}') &&
  clientLua.includes("Selected slot: %d") && clientLua.includes('FireServer("HotbarSlots", payload)'),
  "hotbar exposes saved slot assignment state");
check(clientLua.includes("savedSlotNames[selectedSlotIndex] = item.Name") &&
  clientLua.includes("savedSlotNames[fromIndex], savedSlotNames[index]") &&
  clientLua.includes('savedSlotNames[index] = ""'),
  "hotbar supports assignment, swapping, and clearing");
check(mainLua.includes("HotbarSlots = d.HotbarSlots") &&
  mainLua.includes('action == "HotbarSlots"') &&
  mainLua.includes("available[name]") && mainLua.includes("seen[name]") &&
  mainLua.includes("scanToolContainer(backpack)") && mainLua.includes("scanToolContainer(character)"),
  "server validates hotbar tools and replicates saved slots");
check(dataLua.includes('HotbarSlots = {"StarterPickaxe", "", "", "", ""}') &&
  dataLua.includes("raw.HotbarSlots[index]"),
  "DataService defaults and sanitizes saved hotbar slots");

// --- web mirror panel parity -------------------------------------
for (const panelId of ["pet-panel", "inventory-panel", "shop-panel", "achievements-panel", "mine-goals-panel", "daily-goals-panel", "collection-panel", "rebirth-preview-panel", "settings-panel"]) {
  check(uiSource.includes('id="' + panelId + '"'), "web mirror has " + panelId);
}

for (const panelId of ["pet-panel", "inventory-panel", "shop-panel", "achievements-panel", "mine-goals-panel", "daily-goals-panel", "collection-panel", "rebirth-preview-panel", "settings-panel"]) {
  check(uiSource.includes('data-close="' + panelId + '"'), "web mirror " + panelId + " has a close button");
}
