// Node checks that Roblox Lua settings/rules and the web preview stay in sync.
// Reads src/GameConfig.lua, src/Main.lua, src/DataService.lua and compares them
// with web/config.js and web/core.js.
const assert = require("assert");
const fs = require("fs");
const path = require("path");
const Config = require("../web/config.js");
const Core = require("../web/core.js");

const ROOT = path.join(__dirname, "..");
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), "utf8");
const gameConfigLua = read("src/GameConfig.lua");
const mainLua = read("src/Main.lua");
const dataServiceLua = read("src/DataService.lua");
const clientLua = read("src/Client.lua");
const pickaxeLua = read("src/PickaxeClient.lua");
const webUi = read("web/ui.js");
const webCore = read("web/core.js");
const world3d = read("web/world3d.js");
const indexHtml = read("index.html");

let passed = 0;
function check(cond, label) {
  assert.ok(cond, label);
  passed += 1;
}
function eq(actual, expected, label) {
  assert.deepStrictEqual(actual, expected, label + " (expected " + JSON.stringify(expected) + ", got " + JSON.stringify(actual) + ")");
  passed += 1;
}
function norm(value) { return JSON.parse(JSON.stringify(value)); }

check(indexHtml.includes('id="world-view-btn"') && indexHtml.includes('aria-label="3인칭 시점으로 전환"'), "view button has a meaningful fallback aria label");
check(webUi.includes('setMeta(\'meta[name="description"]\', description)') && webUi.includes('setMeta(\'meta[property="og:title"]\', pageTitle)') && webUi.includes('setMeta(\'meta[name="twitter:description"]\', shareDescription)'), "web page metadata follows the selected language");
check(webUi.includes('el.viewBtn.setAttribute("aria-label"') && world3d.includes("viewButtonAriaLabel(mode, language())"), "view button aria label follows language and camera mode");
check(clientLua.includes('player.LocaleId') && clientLua.includes('GetAttributeChangedSignal("Language")'), "Roblox client uses device locale before first state and listens for saved language");
check(mainLua.includes('player:SetAttribute("Language", Config.normalizeLanguage(d.Language))'), "server publishes saved language before first state update");

// --- small Lua literal parser ---------------------------------------
function tokenize(src) {
  const tokens = [];
  let i = 0;
  while (i < src.length) {
    const c = src[i];
    if (c === "-" && src[i + 1] === "-") {
      const long = src.slice(i).match(/^--\[(=*)\[/);
      if (long) {
        const close = "]" + long[1] + "]";
        const end = src.indexOf(close, i + long[0].length);
        i = end < 0 ? src.length : end + close.length;
      } else {
        const nl = src.indexOf("\n", i);
        i = nl < 0 ? src.length : nl + 1;
      }
      continue;
    }
    if (/\s/.test(c)) { i += 1; continue; }
    if (c === '"' || c === "'") {
      let j = i + 1;
      let out = "";
      while (j < src.length && src[j] !== c) {
        if (src[j] === "\\") {
          const e = src[j + 1];
          out += e === "n" ? "\n" : e === "t" ? "\t" : e;
          j += 2;
        } else { out += src[j]; j += 1; }
      }
      tokens.push({ k: "str", v: out });
      i = j + 1;
      continue;
    }
    if (/[0-9]/.test(c) || (c === "." && /[0-9]/.test(src[i + 1] || ""))) {
      const m = src.slice(i).match(/^[0-9]+(?:\.[0-9]+)?/);
      tokens.push({ k: "num", v: Number(m[0]) });
      i += m[0].length;
      continue;
    }
    const m = src.slice(i).match(/^[A-Za-z_][A-Za-z0-9_]*/);
    if (m) { tokens.push({ k: "id", v: m[0] }); i += m[0].length; continue; }
    tokens.push({ k: "sym", v: c });
    i += 1;
  }
  return tokens;
}

function makeParser(tokens, env) {
  let pos = 0;
  const peek = (o) => tokens[pos + (o || 0)];
  const isSym = (v, o) => { const t = peek(o); return !!t && t.k === "sym" && t.v === v; };
  const isId = (v, o) => { const t = peek(o); return !!t && t.k === "id" && t.v === v; };
  function expectSym(v) {
    if (!isSym(v)) throw new Error("expected " + v + " at token " + pos + " got " + JSON.stringify(peek()));
    pos += 1;
  }
  function parseArgs() {
    expectSym("(");
    const args = [];
    if (!isSym(")")) {
      args.push(parseExpr());
      while (isSym(",")) { pos += 1; args.push(parseExpr()); }
    }
    expectSym(")");
    return args;
  }
  function parseTable() {
    expectSym("{");
    const arr = [];
    const obj = {};
    let hasKey = false;
    while (!isSym("}")) {
      if (isSym("[")) {
        pos += 1;
        const key = parseExpr();
        expectSym("]"); expectSym("=");
        obj[String(key)] = parseExpr();
        hasKey = true;
      } else if (peek() && peek().k === "id" && isSym("=", 1)) {
        const key = peek().v;
        pos += 2;
        obj[key] = parseExpr();
        hasKey = true;
      } else {
        arr.push(parseExpr());
      }
      if (isSym(",") || isSym(";")) pos += 1;
      else break;
    }
    expectSym("}");
    if (hasKey) {
      for (let i = 0; i < arr.length; i++) obj[String(i + 1)] = arr[i];
      return obj;
    }
    return arr;
  }
  function parsePrimary() {
    const t = peek();
    if (!t) throw new Error("unexpected end of tokens");
    if (t.k === "num" || t.k === "str") { pos += 1; return t.v; }
    if (isSym("{")) return parseTable();
    if (isSym("(")) { pos += 1; const v = parseExpr(); expectSym(")"); return v; }
    if (t.k === "id") {
      if (t.v === "true") { pos += 1; return true; }
      if (t.v === "false") { pos += 1; return false; }
      if (t.v === "nil") { pos += 1; return null; }
      pos += 1;
      if (t.v === "Color3" && isSym(".") && isId("fromRGB", 1)) {
        pos += 2;
        const args = parseArgs();
        return { __rgb: args };
      }
      if ((t.v === "Vector3" || t.v === "CFrame" || t.v === "UDim2" || t.v === "UDim") && isSym(".") && peek(1) && peek(1).k === "id") {
        pos += 2;
        if (isSym("(")) parseArgs();
        return { __builtin: t.v };
      }
      if (t.v === "Enum") {
        if (isSym(".") && peek(1) && peek(1).k === "id") pos += 2;
        if (isSym(".") && peek(1) && peek(1).k === "id") {
          const name = peek(1).v;
          pos += 2;
          return { __enum: name };
        }
        return { __enum: "" };
      }
      if (Object.prototype.hasOwnProperty.call(env, t.v)) return env[t.v];
      return { __ref: t.v };
    }
    throw new Error("unexpected token " + JSON.stringify(t) + " at " + pos);
  }
  function parsePostfix() {
    let v = parsePrimary();
    while (true) {
      if (isSym(".") && peek(1) && peek(1).k === "id") {
        const name = peek(1).v;
        pos += 2;
        if (v && v.__enum !== undefined) { v = { __enum: name }; continue; }
        v = v == null ? undefined : v[name];
        continue;
      }
      if (isSym("(")) {
        const args = parseArgs();
        if (typeof v !== "function") throw new Error("call on non-function at token " + pos);
        v = v.apply(null, args);
        continue;
      }
      break;
    }
    return v;
  }
  function parseUnary() {
    if (isSym("-")) { pos += 1; return -parseUnary(); }
    if (isSym("#")) {
      pos += 1;
      const v = parseUnary();
      return v && typeof v === "object" ? Object.keys(v).length : (v ? v.length : 0);
    }
    return parsePostfix();
  }
  function parseMul() {
    let v = parseUnary();
    while (isSym("*") || isSym("/")) {
      const op = peek().v;
      pos += 1;
      const r = parseUnary();
      v = op === "*" ? v * r : v / r;
    }
    return v;
  }
  function parseExpr() {
    let v = parseMul();
    while (isSym("+") || isSym("-")) {
      const op = peek().v;
      pos += 1;
      const r = parseMul();
      v = op === "+" ? v + r : v - r;
    }
    return v;
  }
  return {
    parseExpr, isSym, isId, get pos() { return pos; }, set pos(p) { pos = p; },
  };
}

// Parse every top-level `Config.NAME = <literal>` in GameConfig.lua.
function parseGameConfig(src) {
  const tokens = tokenize(src);
  const env = {};
  env.Config = env;
  env.defaultRebirthShop = function () {
    const levels = {};
    for (const item of env.REBIRTH_SHOP) levels[item.Id] = 0;
    return levels;
  };
  env.defaultStats = function () { return { Mined: 0, Sold: 0 }; };
  const p = makeParser(tokens, env);
  while (p.pos < tokens.length) {
    const t2 = tokens[p.pos + 2];
    if (p.isId("Config") && p.isSym(".", 1) && t2 && t2.k === "id" && p.isSym("=", 3)) {
      const name = t2.v;
      p.pos += 4;
      env[name] = p.parseExpr();
    } else {
      p.pos += 1;
    }
  }
  return env;
}

function parseAreaDefs(src) {
  const tokens = tokenize(src);
  let start = -1;
  for (let i = 0; i < tokens.length - 1; i++) {
    if (tokens[i].k === "id" && tokens[i].v === "AREA_DEFS" && tokens[i + 1].k === "sym" && tokens[i + 1].v === "=") {
      start = i + 2;
      break;
    }
  }
  if (start < 0) throw new Error("AREA_DEFS not found in Main.lua");
  const p = makeParser(tokens.slice(start), {});
  return p.parseExpr();
}

function rgbHex(value) {
  if (!value || !value.__rgb) return null;
  return "#" + value.__rgb.map((n) => Math.round(n).toString(16).padStart(2, "0")).join("");
}
function luaEnum(value) {
  return value && typeof value === "object" && value.__enum !== undefined ? value.__enum : value;
}
function normalizeLuaValue(v) {
  if (Array.isArray(v)) return v.length === 0 ? {} : v.map(normalizeLuaValue);
  if (v && typeof v === "object") {
    if (v.__rgb) return rgbHex(v);
    if (v.__enum !== undefined) return v.__enum;
    if (v.__builtin !== undefined) return v.__builtin;
    const out = {};
    for (const k of Object.keys(v)) out[k] = normalizeLuaValue(v[k]);
    return out;
  }
  return v;
}

// --- Lua text helpers ------------------------------------------------
function luaLiterals(src) {
  const out = [];
  const re = /"((?:[^"\\\n]|\\.)*)"/g;
  let m;
  while ((m = re.exec(src))) {
    out.push(m[1].replace(/\\(.)/g, (_, c) => (c === "n" ? "\n" : c === "t" ? "\t" : c)));
  }
  return out;
}
function luaLiteral(src, needle) {
  const hits = luaLiterals(src).filter((s) => s.includes(needle));
  if (hits.length === 0) throw new Error("Lua string literal not found: " + needle);
  return hits[0];
}
function luaExactLiteral(src, exact) {
  check(luaLiterals(src).includes(exact), "Lua string literal exists: " + exact);
  return exact;
}
// Format a Lua string.format template (%s, %d, %% and %.Nf) with JS values.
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
function luaRule(src, re, label) {
  const m = src.match(re);
  if (!m) throw new Error("Lua rule not found: " + label);
  passed += 1;
  return m;
}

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
function lastMsg(messages) {
  if (!messages.length) throw new Error("expected at least one message");
  return messages[messages.length - 1];
}

const luaConfig = parseGameConfig(gameConfigLua);

// --- progression analytics invariants --------------------------------
check(dataServiceLua.includes("Progression = {"), "legacy-compatible progression defaults exist");
check(dataServiceLua.includes("CurrentRebirthSeconds = safeCounter"), "current rebirth time is sanitized");
check(dataServiceLua.includes("TimeByMine = {Main = 0, Deep = 0, Lava = 0, Frost = 0}"), "per-mine time defaults exist");
check(dataServiceLua.includes("rawProgression.CurrentRebirthTimeByMine"), "per-rebirth mine time is sanitized");
check(dataServiceLua.includes("TimeByMine = {"), "rebirth history sanitizes per-mine time");
check(dataServiceLua.includes("progression.RebirthHistory[#progression.RebirthHistory + 1]"), "rebirth history is rebuilt from sanitized entries");
check(mainLua.includes("local function checkpointProgress(player)"), "server checkpoints progression time");
check(mainLua.includes("task.wait(10)"), "progression time is checkpointed periodically");
check(mainLua.includes("d.Progression.MinedByMine[mineId]"), "mined ore counts are grouped by mine");
check(mainLua.includes("mineIdAtPosition = function(position)"), "mine time uses actual generated mine boundaries");
check(mainLua.includes("position.Z >= -202 and position.Z <= -22"), "main mine timing uses its generated floor depth");
check(mainLua.includes("local half = area.FloorLength / 2"), "rebirth mine timing derives depth from floor size");
check(mainLua.includes("position.Z <= area.FloorZ + half") && mainLua.includes("position.Z >= area.FloorZ - half"), "rebirth mine timing respects both floor edges");
check(mainLua.includes("math.abs(position.X) <= 56"), "mine timing includes treasure room width");
check(mainLua.includes("position.Y < -10 or position.Y > 40"), "mine timing excludes players far above or below the floor");
check(mainLua.includes("progression.CurrentRebirthTimeByMine[mineId]"), "per-rebirth mine time is tracked");
check(mainLua.includes("TimeByMine = progression.CurrentRebirthTimeByMine or {}"), "per-mine time is attached to each rebirth record");
check(mainLua.includes("progression.CurrentRebirthTimeByMine = {Main = 0, Deep = 0, Lava = 0, Frost = 0}"), "per-rebirth mine time resets after rebirth");
check(mainLua.includes("task.wait(1)"), "mine presence is sampled every second");
check(mainLua.includes("math.clamp(now - previous, 0, 2)"), "long server stalls cannot inflate mine time");
check(mainLua.includes("Players.PlayerRemoving:Connect(function(player)\n    checkpointMineTime(player)"), "mine time is checkpointed when a player leaves");
check(mainLua.includes("game:BindToClose(function()") && mainLua.includes("checkpointMineTime(p)"), "mine time is checkpointed during shutdown");
check(mainLua.includes("mine_seconds=Main:%d,Deep:%d,Lava:%d,Frost:%d"), "mine time is included in analytics logs");
check(mainLua.includes("d.Progression.CoinsFromSales"), "sales revenue is tracked separately");
check(mainLua.includes("table.remove(progression.RebirthHistory, 1)"), "rebirth history is bounded to recent entries");
check(/Players\.PlayerRemoving:Connect\(function\(player\)\s*checkpointMineTime\(player\)\s*checkpointProgress\(player\)[\s\S]*?DataService\.Release\(player\)/.test(mainLua), "player leave checkpoints mine and progression time before save");
check(mainLua.includes("[DeepMine][Progression] %s | rebirth="), "rebirth analytics are written to server logs");
check(mainLua.includes("[DeepMine][Progression] %s | leave |"), "session summary is written to server logs");


// --- server-side data safety invariants -----------------------------
check(dataServiceLua.includes("local function acquireLock(player)"), "DataService acquires per-player session locks");
check(dataServiceLua.includes("LOCK_RENEW_SECONDS = 45"), "session lock has a renewal interval");
check(dataServiceLua.includes("function DataService.ApplyReceipt(player, purchaseId, grant)"), "receipt processing is implemented in DataService");
check(dataServiceLua.includes("ProcessedReceipts[purchaseId]"), "processed receipt IDs are persisted");
check(mainLua.includes("MarketplaceService.ProcessReceipt = function(receiptInfo)"), "Main owns the developer product receipt callback");
check(mainLua.includes("local saved, alreadyProcessed = DataService.ApplyReceipt(player, purchaseId, function(data)"), "receipt callback uses atomic DataService grant");
check(mainLua.includes("DeepMinePassCheck") && mainLua.includes("DeepMineReceipt") && mainLua.includes("DeepMineGrant"), "monetization logs and analytics events are present");
check(mainLua.includes("\"이미 다른 서버에서 이 계정으로 플레이 중입니다. 잠시 후 다시 접속해 주세요.\"") && mainLua.includes("\"This account is already playing on another server. Please rejoin in a moment.\""), "duplicate session is rejected with Korean and English messages");
check(dataServiceLua.includes("KICK_SESSION_EN = \"Your session expired. You were disconnected to protect your data. Please rejoin.\"") && dataServiceLua.includes("player:Kick(kickText(player, KICK_SESSION_KO, KICK_SESSION_EN))"), "session expiry kick uses the player's language");
check(dataServiceLua.includes('return false, "LOCK_UNAVAILABLE"'), "lock service outage is distinguished from duplicate sessions");
check(mainLua.includes("DataService.Release(p)"), "graceful shutdown saves and releases session locks");
check(dataServiceLua.includes("ExpiresAt = 0"), "graceful lock release expires only the current owner's lock");


// --- GameConfig.lua scalars and tables vs web/config.js -------------
const NON_WEB_CONFIG = new Set(["DATASTORE_NAME", "AUTOSAVE_SECONDS", "MONETIZATION"]);
const TABLE_KEYS = [
  "ORES", "TUTORIAL_STEPS", "QUESTS", "REPEAT_QUESTS", "REBIRTH_SHOP", "ACHIEVEMENTS",
  "DAILY_GOALS", "PICKAXE_UPGRADES", "PICKAXE_TIERS", "BAG_UPGRADES", "MINE_FIRST_VISIT_REWARDS",
  "MINE_TREASURES", "MINE_GOAL_AREAS", "MINE_GOALS", "MINE_AREAS", "DAILY_MINE_ROTATION", "BOSS_ORE", "BOSS_KILL_MILESTONES",
  "MINER_RANKS", "WEEKLY_GOALS", "PICKAXE_SKINS", "PETS", "PET_EGGS", "LUCKY_VEIN", "COLLECTION_REWARDS", "MINING_COMBO",
  "EXPLORATION_PUZZLES", "EXPLORATION_FIRST_FINDS", "ABILITIES",
];
const CONFIG_FUNCTIONS = [
  "defaultRebirthShop", "defaultStats", "oreById", "stackValue", "maxPickaxePower",
  "rebirthCost", "rebirthStartingPower", "shopItemById", "shopCost", "nextRebirthReward", "shopEffectText", "mineCooldown",
  "luckChance", "autoMineInterval", "offlineReward", "dailyReward", "dailyWeekBonus", "achievementProgress", "dayNumber",
  "normalizeLanguage", "textFor", "isRareOre", "multiBreakExtra", "dailyMineAreaId", "mineAreaById", "dailyGoalText",
  "bossReward", "nextBossMilestone", "minerRankIndex", "weekNumber",
  "coopBonus", "coopMineCooldown", "coopLuckChance",
  "pickaxeSkinById", "normalizePickaxeSkin", "nextPickaxeSkin",
  "petById", "petEggById", "petEffectText", "petSetComplete",
  "luckyVeinReward", "collectionReward", "mineOres", "mineCollectionDone", "miningComboReward", "nextBossRemaining",
  "oreTrait", "explorationPuzzle", "explorationFirstFind",
  "mineUnlockedAtRebirth", "oreMineArea", "nextLockedMine",
  "pickaxeTierForPower", "pickaxeTierPower", "abilityById", "abilityUnlocked", "abilityFor",
  "valueMultiplier", "rebirthRequirementMine", "rebirthMinTier", "rebirthMinPower", "rebirthPreview",
];

let scalarCount = 0;
for (const key of Object.keys(luaConfig)) {
  const v = luaConfig[key];
  if (NON_WEB_CONFIG.has(key) || key === "Config" || key === "DEFAULT_DATA" || TABLE_KEYS.includes(key)) continue;
  if (typeof v === "number" || typeof v === "string" || typeof v === "boolean") {
    eq(Config[key], v, key + " matches GameConfig.lua");
    scalarCount += 1;
  } else if (typeof v !== "function") {
    check(false, "unmapped GameConfig.lua entry: " + key);
  }
}
check(scalarCount >= 25, "checked all scalar GameConfig constants (" + scalarCount + ")");
for (const key of Object.keys(Config)) {
  if (typeof Config[key] === "function" || key === "MINES") continue;
  check(Object.prototype.hasOwnProperty.call(luaConfig, key), "web config key " + key + " exists in GameConfig.lua");
}
for (const fn of CONFIG_FUNCTIONS) {
  check(gameConfigLua.includes("function Config." + fn + "("), "GameConfig.lua defines " + fn);
  eq(typeof Config[fn], "function", "web config exposes " + fn);
}

eq(norm(Config.ORES), luaConfig.ORES.map((o) => ({
  Id: o.Id, Name: o.Name, NameEn: o.NameEn, Value: o.Value, Health: o.Health, Chance: o.Chance, Depth: o.Depth,
  DiscoverReward: o.DiscoverReward, Trait: o.Trait, Color: rgbHex(o.Color), Material: luaEnum(o.Material),
})), "ORES match GameConfig.lua");
for (const key of TABLE_KEYS) {
  if (key === "ORES") continue;
  eq(norm(Config[key]), normalizeLuaValue(luaConfig[key]), key + " matches GameConfig.lua");
}
const luaDefaultData = normalizeLuaValue(luaConfig.DEFAULT_DATA);
delete luaDefaultData.ProcessedReceipts; // server-only receipt ledger is not part of the web preview save model
delete luaDefaultData.StarterPackGranted; // server-only one-time purchase flag is not part of the web preview save model
eq(norm(Config.defaultData()), luaDefaultData, "web defaultData matches client-visible GameConfig.DEFAULT_DATA fields");

// shopEffectText: Lua format strings + effect values from GameConfig constants.
const shopText = {
  Speed: luaLiteral(gameConfigLua, "걷는 속도 +%d"),
  Value: luaLiteral(gameConfigLua, "광물 가치 +%d%%"),
  Luck: luaLiteral(gameConfigLua, "추가 광물 확률 %d%%"),
  AutoSell: luaLiteral(gameConfigLua, "가방이 가득 차면 자동 판매"),
  AutoMine: luaLiteral(gameConfigLua, "초마다 주변 광물을 자동으로 캡니다"),
  Reach: luaLiteral(gameConfigLua, "채굴 거리 +"),
  RebirthGain: luaLiteral(gameConfigLua, "환생 코인 +"),
  MiningSpeed: luaLiteral(gameConfigLua, "채굴 간격 %.2f초"),
  OfflineGain: luaLiteral(gameConfigLua, "오프라인 보상 +"),
};
for (const item of Config.REBIRTH_SHOP) {
  for (let level = 0; level <= item.MaxLevel; level++) {
    let expected;
    if (item.Id === "Speed") expected = fmt(shopText.Speed, [Config.SHOP_SPEED_PER_LEVEL * level]);
    else if (item.Id === "Value") expected = fmt(shopText.Value, [Math.floor(Config.SHOP_VALUE_PER_LEVEL * 100 * level + 0.5)]);
    else if (item.Id === "Luck") expected = fmt(shopText.Luck, [Math.floor(Config.SHOP_LUCK_PER_LEVEL * 100 * level + 0.5)]);
    else if (item.Id === "AutoSell") expected = shopText.AutoSell;
    else if (item.Id === "AutoMine") expected = fmt(shopText.AutoMine, [Config.autoMineInterval(level)]);
    else if (item.Id === "Reach") expected = fmt(shopText.Reach, [Config.SHOP_REACH_PER_LEVEL * level]);
    else if (item.Id === "RebirthGain") expected = fmt(shopText.RebirthGain, [Config.SHOP_REBIRTH_BONUS_PER_LEVEL * level]);
    else if (item.Id === "MiningSpeed") expected = fmt(shopText.MiningSpeed, [Config.mineCooldown(level)]);
    else if (item.Id === "OfflineGain") expected = fmt(shopText.OfflineGain, [Math.floor(Config.SHOP_OFFLINE_PER_LEVEL * 100 * level + 0.5)]);
    else check(false, "unhandled shop item " + item.Id);
    eq(Config.shopEffectText(item.Id, level), expected, "shopEffectText " + item.Id + " level " + level + " matches GameConfig.lua");
  }
}
// English shop effects: English format strings from GameConfig.lua.
const shopTextEn = {
  Speed: luaLiteral(gameConfigLua, "Walk speed +%d"),
  Value: luaLiteral(gameConfigLua, "Ore value +%d%%"),
  Luck: luaLiteral(gameConfigLua, "Extra ore chance %d%%"),
  AutoSell: luaLiteral(gameConfigLua, "Auto sells when the bag is full"),
  AutoMine: luaLiteral(gameConfigLua, "Auto-mines nearby ores every "),
  Reach: luaLiteral(gameConfigLua, "Mining reach +"),
  RebirthGain: luaLiteral(gameConfigLua, "Rebirth coins +"),
  MiningSpeed: luaLiteral(gameConfigLua, "Mining interval %.2fs"),
  OfflineGain: luaLiteral(gameConfigLua, "Offline reward +"),
};
for (const item of Config.REBIRTH_SHOP) {
  for (let level = 0; level <= item.MaxLevel; level++) {
    let expected;
    if (item.Id === "Speed") expected = fmt(shopTextEn.Speed, [Config.SHOP_SPEED_PER_LEVEL * level]);
    else if (item.Id === "Value") expected = fmt(shopTextEn.Value, [Math.floor(Config.SHOP_VALUE_PER_LEVEL * 100 * level + 0.5)]);
    else if (item.Id === "Luck") expected = fmt(shopTextEn.Luck, [Math.floor(Config.SHOP_LUCK_PER_LEVEL * 100 * level + 0.5)]);
    else if (item.Id === "AutoSell") expected = shopTextEn.AutoSell;
    else if (item.Id === "AutoMine") expected = fmt(shopTextEn.AutoMine, [Config.autoMineInterval(level)]);
    else if (item.Id === "Reach") expected = fmt(shopTextEn.Reach, [Config.SHOP_REACH_PER_LEVEL * level]);
    else if (item.Id === "RebirthGain") expected = fmt(shopTextEn.RebirthGain, [Config.SHOP_REBIRTH_BONUS_PER_LEVEL * level]);
    else if (item.Id === "MiningSpeed") expected = fmt(shopTextEn.MiningSpeed, [Config.mineCooldown(level)]);
    else if (item.Id === "OfflineGain") expected = fmt(shopTextEn.OfflineGain, [Math.floor(Config.SHOP_OFFLINE_PER_LEVEL * 100 * level + 0.5)]);
    else check(false, "unhandled shop item " + item.Id);
    eq(Config.shopEffectText(item.Id, level, "en"), expected, "shopEffectText en " + item.Id + " level " + level + " matches GameConfig.lua");
  }
}
eq(Config.normalizeLanguage("en"), "en", "normalizeLanguage accepts en");
eq(Config.normalizeLanguage("ko"), "ko", "normalizeLanguage accepts ko");
eq(Config.normalizeLanguage("fr"), Config.DEFAULT_LANGUAGE, "normalizeLanguage falls back to default");
eq(Config.normalizeLanguage(undefined), "ko", "normalizeLanguage defaults to ko");
eq(Config.textFor(Config.ORES[0], "Name", "en"), luaConfig.ORES[0].NameEn, "textFor reads NameEn");
eq(Config.textFor(Config.ORES[0], "Name", "ko"), luaConfig.ORES[0].Name, "textFor reads Name");
eq(Config.textFor(Config.QUESTS[0], "Text", "en"), luaConfig.QUESTS[0].TextEn, "textFor reads TextEn from GameConfig");
eq(Config.textFor(Config.QUESTS[0], "Hint", "en"), luaConfig.QUESTS[0].HintEn, "textFor reads HintEn from GameConfig");

// --- DataService.lua sanitize clamps vs web/core.js sanitize ----------
const powerBounds = luaRule(dataServiceLua, /d\.PickaxePower = math\.clamp\(math\.floor\(tonumber\(raw\.PickaxePower\) or 1\), (-?\d+), (-?\d+)\)/, "PickaxePower clamp").slice(1);
const bagBounds = luaRule(dataServiceLua, /d\.BagCapacity = math\.clamp\(math\.floor\(tonumber\(raw\.BagCapacity\) or d\.BagCapacity\), (-?\d+), (-?\d+)\)/, "BagCapacity clamp").slice(1);
const minedBounds = luaRule(dataServiceLua, /d\.Stats\.Mined = math\.clamp\([^\n]*, (-?\d+), (-?\d+)\)/, "Stats.Mined clamp").slice(1);
const soldBounds = luaRule(dataServiceLua, /d\.Stats\.Sold = math\.clamp\([^\n]*, (-?\d+), (-?\d+)\)/, "Stats.Sold clamp").slice(1);
const streakBounds = luaRule(dataServiceLua, /d\.DailyStreak = math\.clamp\(math\.floor\(tonumber\(raw\.DailyStreak\) or 0\), (-?\d+), (-?\d+)\)/, "DailyStreak clamp").slice(1);
const oreBounds = luaRule(dataServiceLua, /local n = math\.clamp\(math\.floor\(amount\), (-?\d+), (-?\d+)\)/, "Ores count clamp").slice(1);
luaRule(dataServiceLua, /d\.TutorialStep = math\.clamp\(math\.floor\(tonumber\(raw\.TutorialStep\) or 0\), (-?\d+), #Config\.TUTORIAL_STEPS\)/, "TutorialStep clamp");
luaRule(dataServiceLua, /d\.Version = Config\.DATA_VERSION/, "Version reset");
luaRule(dataServiceLua, /d\.Coins = math\.max\(0, math\.floor\(tonumber\(raw\.Coins\) or 0\)\)/, "Coins clamp");
luaRule(dataServiceLua, /d\.Rebirths = math\.max\(0, math\.floor\(tonumber\(raw\.Rebirths\) or 0\)\)/, "Rebirths clamp");
luaRule(dataServiceLua, /d\.BossKills = math\.clamp\(math\.floor\(tonumber\(raw\.BossKills\) or 0\), 0, 1000000000\)/, "BossKills clamp");
luaRule(dataServiceLua, /d\.MinerRank = math\.clamp\(math\.floor\(tonumber\(raw\.MinerRank\) or 1\), 1, #Config\.MINER_RANKS\)/, "MinerRank clamp");
luaRule(dataServiceLua, /d\.SoundMuted = raw\.SoundMuted == true/, "SoundMuted boolean rule");
luaRule(dataServiceLua, /d\.EffectsReduced = raw\.EffectsReduced == true/, "EffectsReduced boolean rule");
luaRule(dataServiceLua, /d\.Language = Config\.normalizeLanguage\(raw\.Language\)/, "Language normalize rule");
check(dataServiceLua.includes("Language = Config.normalizeLanguage(d.Language)"), "defaults include normalized Language");
luaRule(dataServiceLua, /local maxStep = #Config\.QUESTS \+ 1/, "QuestStep max");
luaRule(dataServiceLua, /d\.QuestStep = math\.clamp\([^\n]*, 1, maxStep\)/, "QuestStep clamp");
luaRule(dataServiceLua, /d\.QuestProgress = math\.clamp\(math\.floor\(tonumber\(raw\.QuestProgress\) or 0\), 0, quest\.Count - 1\)/, "QuestProgress clamp");
luaRule(dataServiceLua, /local maxRepeat = math\.max\(#Config\.REPEAT_QUESTS, 1\)/, "RepeatStep max");
luaRule(dataServiceLua, /d\.RepeatStep = math\.clamp\([^\n]*, 1, maxRepeat\)/, "RepeatStep clamp");
luaRule(dataServiceLua, /d\.RepeatProgress = math\.clamp\(math\.floor\(tonumber\(raw\.RepeatProgress\) or 0\), 0, repeatQuest\.Count - 1\)/, "RepeatProgress clamp");
check((dataServiceLua.match(/n = math\.clamp\(n, 0, goal\.Count\)/g) || []).length === 3, "mine, daily and weekly goals clamp to goal.Count");
luaRule(dataServiceLua, /and Config\.oreById\(id\) then/, "unknown ores filtered");

{
  const low = Core.sanitize({
    Version: 1, Coins: -50, PickaxePower: -999, BagCapacity: -999, Rebirths: -1, RebirthCoins: -1,
    DailyStreak: -999, TutorialStep: -999, LastDaily: -1, LastSeen: -1, DailyGoalDay: -5,
    Stats: { Mined: -5, Sold: -5 }, Ores: { Stone: -5 }, QuestStep: -5, RepeatStep: -5,
    MineGoals: { DeepRuby: -2 }, DailyGoals: { DailyMine: -2 },
  });
  eq(low.Version, Config.DATA_VERSION, "sanitize sets current data version");
  eq(low.Coins, 0, "negative coins become 0");
  eq(low.PickaxePower, Number(powerBounds[0]), "PickaxePower lower clamp from DataService.lua");
  eq(low.BagCapacity, Number(bagBounds[0]), "BagCapacity lower clamp from DataService.lua");
  eq(low.Rebirths, 0, "negative rebirths become 0");
  eq(low.RebirthCoins, 0, "negative rebirth coins become 0");
  eq(low.DailyStreak, Number(streakBounds[0]), "DailyStreak lower clamp from DataService.lua");
  eq(low.TutorialStep, -1, "TutorialStep lower clamp from DataService.lua");
  eq(low.LastDaily, 0, "negative LastDaily becomes 0");
  eq(low.LastSeen, 0, "negative LastSeen becomes 0");
  eq(low.DailyGoalDay, 0, "negative DailyGoalDay becomes 0");
  eq(low.Stats.Mined, Number(minedBounds[0]), "Stats.Mined lower clamp from DataService.lua");
  eq(low.Stats.Sold, Number(soldBounds[0]), "Stats.Sold lower clamp from DataService.lua");
  eq(low.Ores.Stone, undefined, "negative ore count dropped");
  eq(Object.keys(low.MineGoals).length, 0, "negative mine goal dropped");
  eq(Object.keys(low.DailyGoals).length, 0, "negative daily goal dropped");
  eq(low.QuestStep, 1, "QuestStep lower clamp");
  eq(low.RepeatStep, 1, "RepeatStep lower clamp");
}
{
  const high = Core.sanitize({
    PickaxePower: 999999, BagCapacity: 99999999, DailyStreak: 99999999, TutorialStep: 999999,
    Stats: { Mined: 99999999999, Sold: 99999999999 }, Ores: { Stone: 999999999999 },
    QuestStep: 999, RepeatStep: 999, MineGoals: { DeepRuby: 999 },
    DailyGoals: { DailyMine: 999 },
  });
  eq(high.PickaxePower, Number(powerBounds[1]), "PickaxePower upper clamp from DataService.lua");
  eq(high.BagCapacity, Number(bagBounds[1]), "BagCapacity upper clamp from DataService.lua");
  eq(high.DailyStreak, Number(streakBounds[1]), "DailyStreak upper clamp from DataService.lua");
  eq(high.TutorialStep, Config.TUTORIAL_STEPS.length, "TutorialStep upper clamp = TUTORIAL_STEPS length");
  eq(high.Stats.Mined, Number(minedBounds[1]), "Stats.Mined upper clamp from DataService.lua");
  eq(high.Stats.Sold, Number(soldBounds[1]), "Stats.Sold upper clamp from DataService.lua");
  eq(high.Ores.Stone, Number(oreBounds[1]), "Ores count upper clamp from DataService.lua");
  eq(high.QuestStep, Config.QUESTS.length + 1, "QuestStep upper clamp = QUESTS length + 1");
  eq(high.QuestProgress, 0, "QuestProgress is 0 after guide quests");
  eq(high.RepeatStep, Config.REPEAT_QUESTS.length, "RepeatStep upper clamp");
  eq(high.RepeatProgress, Config.REPEAT_QUESTS[Config.REPEAT_QUESTS.length - 1].Count - 1, "RepeatProgress clamp = RepeatStep Count - 1");
  eq(high.MineGoals.DeepRuby, Config.MINE_GOALS.Deep[0].Count, "MineGoal clamps to goal.Count");
  eq(high.DailyGoals.DailyMine, Config.DAILY_GOALS[0].Count, "DailyGoal clamps to goal.Count");
}
{
  const progress = Core.sanitize({ QuestStep: 1, QuestProgress: 999, RepeatStep: 1, RepeatProgress: 999 });
  eq(progress.QuestProgress, Config.QUESTS[0].Count - 1, "QuestProgress clamp = QuestStep Count - 1");
  eq(progress.RepeatProgress, Config.REPEAT_QUESTS[0].Count - 1, "RepeatProgress clamp = RepeatStep Count - 1");
  const bools = Core.sanitize({ SoundMuted: "yes", EffectsReduced: 1 });
  eq(bools.SoundMuted, false, "non-boolean SoundMuted becomes false");
  eq(bools.EffectsReduced, false, "non-boolean EffectsReduced becomes false");
  const boolsOn = Core.sanitize({ SoundMuted: true, EffectsReduced: true });
  eq(boolsOn.SoundMuted, true, "boolean SoundMuted kept");
  eq(boolsOn.EffectsReduced, true, "boolean EffectsReduced kept");
  const filtered = Core.sanitize({
    Achievements: { FirstMine: true, Fake: true }, Discoveries: { Stone: true, Fake: true },
    VisitedMines: { Deep: true, Fake: true }, FoundTreasures: { Deep: true, Fake: true },
    MineGoals: { DeepRuby: 2, Fake: 5 }, DailyGoals: { DailyMine: 2, Fake: 5 },
  });
  eq(Object.keys(filtered.Achievements), ["FirstMine"], "unknown achievements removed");
  eq(Object.keys(filtered.Discoveries), ["Stone"], "unknown discoveries removed");
  eq(Object.keys(filtered.VisitedMines), ["Deep"], "unknown visited mines removed");
  eq(Object.keys(filtered.FoundTreasures), ["Deep"], "unknown treasures removed");
  eq(Object.keys(filtered.MineGoals), ["DeepRuby"], "unknown mine goals removed");
  eq(Object.keys(filtered.DailyGoals), ["DailyMine"], "unknown daily goals removed");
}

// --- Main.lua AREA_DEFS and mine grids vs web/config.js MINES ------
const areaDefs = parseAreaDefs(mainLua);
check(Array.isArray(areaDefs) && areaDefs.length === 3, "Main.lua AREA_DEFS has 3 areas");
eq(Object.keys(Config.MINES).sort(), ["Deep", "Frost", "Lava", "Mine"], "web mines list matches Main.lua");
luaRule(mainLua, /local columns = \(row % 2 == 0\)\s*and \{-24, -16, -8, 8, 16\}\s*or \{-16, -8, 8, 16, 24\}\s*for _, x in ipairs\(columns\) do\s*createOre\(chooseOre\(area\.MinDepth, tier, area\.BiasOres\), Vector3\.new\(x, 3, z\), folder, tier\)/, "area ore columns preserve a center lane");
const areaCols = 5;
for (const area of areaDefs) {
  const mine = Config.MINES[area.Id];
  check(!!mine, "web has mine " + area.Id);
  eq(mine.Title, area.Title, area.Id + " title matches Main.lua");
  eq(mine.TitleEn, area.TitleEn, area.Id + " English title matches Main.lua");
  eq(mine.Required, area.Required, area.Id + " required rebirths match Main.lua");
  eq(mine.EnterMessage, area.EnterMessage, area.Id + " enter message matches Main.lua");
  eq(mine.EnterMessageEn, area.EnterMessageEn, area.Id + " English enter message matches Main.lua");
  eq(mine.Rows, area.OreRows, area.Id + " rows match Main.lua");
  eq(mine.Cols, areaCols, area.Id + " columns match Main.lua");
  eq(mine.MinDepth, area.MinDepth, area.Id + " min depth matches Main.lua");
  eq(norm(mine.BiasOres), normalizeLuaValue(area.BiasOres), area.Id + " bias ores match Main.lua");
  eq(mine.HasTreasure, area.Treasure != null, area.Id + " treasure flag matches Main.lua");
  for (let row = 0; row < mine.Rows; row++) {
    eq(mine.TierForRow(row), area.TierBase + Math.floor(row / area.TierRowDiv), area.Id + " tier for row " + row + " matches Main.lua");
  }
  const goalArea = Config.MINE_GOAL_AREAS.find((g) => g.Id === area.Id);
  check(!!goalArea, "mine goal area " + area.Id);
  eq(goalArea.Title, area.Title, area.Id + " goal area title matches AREA_DEFS");
  eq(goalArea.TitleEn, area.TitleEn, area.Id + " goal area English title matches AREA_DEFS");
  eq(goalArea.Required, area.Required, area.Id + " goal area required matches AREA_DEFS");
  const hudArea = Config.MINE_AREAS.find((a) => a.Id === area.Id);
  check(!!hudArea, "HUD mine area " + area.Id);
  eq(hudArea.Title, area.Title, area.Id + " HUD title matches AREA_DEFS");
  eq(hudArea.TitleEn, area.TitleEn, area.Id + " HUD English title matches AREA_DEFS");
  eq(hudArea.Required, area.Required, area.Id + " HUD required matches AREA_DEFS");
  eq(hudArea.MinDepth, area.MinDepth, area.Id + " HUD min depth matches AREA_DEFS");
  let hudMaxDepth = 0;
  for (let row = 0; row < mine.Rows; row++) hudMaxDepth = Math.max(hudMaxDepth, mine.TierForRow(row));
  eq(hudArea.MaxDepth, hudMaxDepth, area.Id + " HUD max depth matches ore tiers");
}
eq(Config.MINE_AREAS.length, 4, "HUD mine areas cover the four mines");
eq(Config.PICKAXE_TIERS.map((t) => t.Power), [Config.defaultData().PickaxePower].concat(Config.PICKAXE_UPGRADES.map((u) => u.Power)), "HUD pickaxe tier powers follow upgrades");
check(Config.PICKAXE_TIERS.every((t) => t.Name && t.NameEn), "HUD pickaxe tiers have Korean and English names");
const normalMineRule = luaRule(mainLua, /for row = 0, (\d+) do\s*\n\s*local tier = math\.floor\(row \/ (\d+)\)/, "normal mine row loop");
luaRule(mainLua, /local columns = \(row % 2 == 0\)\s*and \{-32, -24, -16, -8, 8, 16, 24\}\s*or \{-24, -16, -8, 8, 16, 24, 32\}\s*for _, x in ipairs\(columns\) do\s*local ore = chooseOre\(0, tier\)/, "normal mine columns preserve a center lane");
const normalCols = 7;
luaRule(mainLua, /local ore = chooseOre\(0, tier\)/, "normal mine chooseOre(0, tier)");
{
  const mine = Config.MINES.Mine;
  eq(mine.Rows, Number(normalMineRule[1]) + 1, "Mine rows match Main.lua");
  eq(mine.Cols, normalCols, "Mine columns match Main.lua");
  eq(mine.MinDepth, 0, "Mine min depth matches Main.lua");
  eq(mine.Required, 0, "Mine has no rebirth requirement");
  eq(mine.BiasOres, null, "Mine has no bias ores");
  eq(mine.HasTreasure, false, "Mine has no treasure");
  for (let row = 0; row < mine.Rows; row++) {
    eq(mine.TierForRow(row), Math.floor(row / Number(normalMineRule[2])), "Mine tier for row " + row + " matches Main.lua");
  }
  const mainArea = Config.MINE_AREAS[0];
  eq(mainArea.Id, "Mine", "HUD first area is main mine");
  eq(mainArea.Title, mine.Title, "HUD main mine title matches MINES");
  eq(mainArea.TitleEn, mine.TitleEn, "HUD main mine English title matches MINES");
  eq(mainArea.Required, mine.Required, "HUD main mine required matches MINES");
  eq(mainArea.MinDepth, mine.MinDepth, "HUD main mine min depth matches MINES");
  let mainMaxDepth = 0;
  for (let row = 0; row < mine.Rows; row++) mainMaxDepth = Math.max(mainMaxDepth, mine.TierForRow(row));
  eq(mainArea.MaxDepth, mainMaxDepth, "HUD main mine max depth matches ore tiers");
}
luaRule(mainLua, /task\.wait\(Config\.ORE_RESPAWN_SECONDS\)/, "ore respawn uses Config.ORE_RESPAWN_SECONDS");

// --- Main.lua rule formulas vs web/core.js ---------------------------
const vmFormula = luaRule(mainLua, /local function valueMultiplier\(d\)\s*\n\s*return ([^\n]+)/, "valueMultiplier formula")[1].trim();
eq(vmFormula, "Config.valueMultiplier(d)", "Main.lua valueMultiplier delegates to GameConfig");
{
  const { game, data } = newGame({ data: { Rebirths: 2, RebirthShop: { Value: 3 } } });
  eq(game.valueMultiplier(), Config.valueMultiplier(data), "core valueMultiplier follows GameConfig valueMultiplier");
}
const reachFormula = luaRule(mainLua, /local function miningReach\(d\)\s*\n\s*return ([^\n]+)/, "miningReach formula")[1].trim();
eq(reachFormula, "Config.MAX_MINE_DISTANCE + Config.SHOP_REACH_PER_LEVEL * d.RebirthShop.Reach", "Main.lua miningReach formula text");
{
  const { game, data } = newGame({ data: { RebirthShop: { Reach: 2 } } });
  eq(game.miningReach(), Config.MAX_MINE_DISTANCE + Config.SHOP_REACH_PER_LEVEL * data.RebirthShop.Reach, "core miningReach follows Main.lua formula");
}
luaRule(mainLua, /local value = Config\.stackValue\(ore, n, mult\) \* coinMult/, "sellTotal uses Config.stackValue");
luaRule(mainLua, /if petSell > 0 then value = math\.floor\(value \* \(1 \+ petSell\)\) end/, "sellTotal applies the equipped pet bonus");
luaRule(mainLua, /local _, petLuck = petBonuses\(d\)/, "mining luck reads the equipped pet bonus");
luaRule(dataServiceLua, /d\.Pets\[id\] = math\.clamp\(n, 1, Config\.PET_MAX_LEVEL\)/, "sanitize clamps saved pet levels");
luaRule(dataServiceLua, /if type\(raw\.EquippedPet\) == "string" and d\.Pets\[raw\.EquippedPet\] then/, "sanitize keeps only owned equipped pets");
const oreSummaryFmt = luaLiteral(mainLua, "%s %d");
const oreSep = luaLiteral(mainLua, " · ");
{
  const { game, data } = newGame({ data: { Ores: { Stone: 2, Gold: 1 } } });
  const stone = Config.oreById("Stone");
  const gold = Config.oreById("Gold");
  const total = Config.stackValue(stone, 2, game.valueMultiplier()) + Config.stackValue(gold, 1, game.valueMultiplier());
  eq(game.sellTotal(), total, "core sellTotal follows stackValue");
  eq(game.oreSummary(), fmt(oreSummaryFmt, [stone.Name, 2]) + oreSep + fmt(oreSummaryFmt, [gold.Name, 1]), "core oreSummary format matches Main.lua");
}

// --- Main.lua tutorial sync, respawn, luck, auto sell, auto mine ---
luaRule(mainLua, /if d\.TutorialStep ~= -1 then\s*\n\s*if d\.QuestStep > #Config\.QUESTS then\s*\n\s*d\.TutorialStep = -1\s*\n\s*else\s*\n\s*d\.TutorialStep = math\.clamp\(d\.QuestStep - 1, 0, #Config\.TUTORIAL_STEPS\)/, "tutorial follows quest step");
{
  eq(newGame({ data: { QuestStep: 3, TutorialStep: 0 } }).data.TutorialStep, 2, "tutorial follows quest step");
  eq(newGame({ data: { QuestStep: Config.QUESTS.length + 1, TutorialStep: 0 } }).data.TutorialStep, -1, "tutorial ends after guide quests");
  eq(newGame({ data: { QuestStep: 1, TutorialStep: -1 } }).data.TutorialStep, -1, "skipped tutorial stays off");
}
{
  const { game, clock } = newGame({ data: { Achievements: { FirstMine: true }, Discoveries: { Stone: true }, TutorialStep: -1 } });
  game.enterMine("Mine");
  const b = game.getMineBlocks("Mine")[0];
  b.oreId = "Stone"; b.health = 1;
  game.mineBlockAt("Mine", 0);
  clock.t += Config.ORE_RESPAWN_SECONDS - 0.01;
  game.tick(0.01);
  check(!b.alive, "ore stays broken before Config.ORE_RESPAWN_SECONDS");
  clock.t += 0.02;
  game.tick(0.01);
  check(b.alive, "ore respawns at Config.ORE_RESPAWN_SECONDS");
  eq(b.health, b.maxHealth, "respawned ore has full health");
}
luaRule(mainLua, /if biasOres and biasOres\[ore\.Id\] then\s*\n\s*chance = chance \* 2/, "chooseOre bias doubles chance");
{
  const pools = [
    { min: 0, max: 3, bias: null },
    { min: 4, max: 6, bias: { Obsidian: true, Ruby: true } },
    { min: 7, max: 8, bias: { Magma: true, Prism: true } },
    { min: 9, max: 9, bias: { Sapphire: true, StarStone: true } },
  ];
  for (const pool of pools) {
    const eligible = Config.ORES.filter((o) => o.Depth >= pool.min && o.Depth <= pool.max);
    const weights = eligible.map((o) => o.Chance * (pool.bias && pool.bias[o.Id] ? 2 : 1));
    const total = weights.reduce((a, b) => a + b, 0);
    for (const roll of [0, 0.01, 0.2, 0.5, 0.8, 0.99]) {
      let expected = eligible[0].Id;
      let sum = 0;
      for (let i = 0; i < eligible.length; i++) {
        sum += weights[i];
        if (roll * total <= sum) { expected = eligible[i].Id; break; }
      }
      eq(Core.chooseOre(Config, () => roll, pool.min, pool.max, pool.bias).Id, expected, "chooseOre bias rule roll " + roll + " pool " + pool.min + "-" + pool.max);
    }
  }
}
luaRule(mainLua, /local _, petLuck = petBonuses\(d\)\s*\n\s*local ability = Config\.abilityFor\(d\)\s*\n\s*local luckChance = math\.min\(1, Config\.coopLuckChance\(d\.RebirthShop\.Luck or 0, coopOthers\(player\)\) \+ petLuck\s*\n\s*\+ \(ability and \(tonumber\(ability\.LuckBonus\) or 0\) or 0\)\)\s*\n\s*if luckChance > 0 and rng:NextNumber\(0, 1\) < luckChance then\s*\n\s*gained = 2/, "luck extra ore rule");
{
  function luckRun(ores, rngValue, luck) {
    const shop = { Luck: luck };
    if (luck === 0) shop.Luck = 0;
    const { game, data } = newGame({
      rng: () => rngValue,
      data: { Achievements: { FirstMine: true }, Discoveries: { Stone: true }, TutorialStep: -1, Ores: ores || {}, RebirthShop: shop },
    });
    game.enterMine("Mine");
    const b = game.getMineBlocks("Mine")[0];
    b.oreId = "Stone"; b.health = 1;
    check(game.mineBlockAt("Mine", 0), "luck test hit");
    return data;
  }
  const empty = luckRun({}, 0.05, 1);
  eq(empty.Ores.Stone, 2, "luck gives one extra ore when roll < luckChance");
  eq(empty.Stats.Mined, 2, "luck extra ore counts in Mined");
  eq(luckRun({ Stone: 28 }, 0.05, 1).Ores.Stone, 30, "luck gives extra ore when countOres + 1 < BagCapacity");
  eq(luckRun({ Stone: 29 }, 0.05, 1).Ores.Stone, 30, "luck skips extra ore when countOres + 1 = BagCapacity");
  eq(luckRun({}, 0.0, 0).Ores.Stone, 1, "no luck bonus at Luck 0");
  eq(luckRun({}, 0.2, 1).Ores.Stone, 1, "no luck bonus when roll >= luckChance");
}
luaRule(mainLua, /if d\.RebirthShop\.AutoSell < 1 or countOres\(d\) < d\.BagCapacity then return false end/, "auto sell only when bag full and AutoSell bought");
{
  const { game, data, messages } = newGame({
    data: { BagCapacity: Config.BAG_UPGRADES[0].Capacity, Ores: { Stone: Config.BAG_UPGRADES[0].Capacity }, RebirthShop: { AutoSell: 1 }, Achievements: { FirstMine: true, Sell10: true, Sell100: true }, Discoveries: { Stone: true }, TutorialStep: -1 },
  });
  game.enterMine("Mine");
  const stone = Config.oreById("Stone");
  const total = Config.stackValue(stone, Config.BAG_UPGRADES[0].Capacity, game.valueMultiplier());
  const b = game.getMineBlocks("Mine")[0];
  b.oreId = "Stone"; b.health = 1;
  check(game.mineBlockAt("Mine", 0), "mining succeeds after AutoSell clears the full bag");
  eq(data.Stats.Sold, Config.BAG_UPGRADES[0].Capacity, "AutoSell sold the full bag");
  eq(data.Ores.Stone, 1, "mined ore stays in the bag after AutoSell");
  const prefixRule = luaRule(mainLua, /local prefix = auto and tr\(d, "([^"]+)", "[^"]+"\)\s*\n\s*or tr\(d, "([^"]+)", "[^"]+"\)/, "sell prefix rule");
  const sellFmt = luaExactLiteral(mainLua, "%s%s → %d 코인");
  const firstLine = lastMsg(messages).split("\n")[0];
  eq(firstLine, fmt(sellFmt, [prefixRule[1], fmt(oreSummaryFmt, [stone.Name, Config.BAG_UPGRADES[0].Capacity]), total]), "auto sell message matches Main.lua");
}
{
  const { game, messages } = newGame({
    data: { BagCapacity: Config.BAG_UPGRADES[0].Capacity, Ores: { Stone: Config.BAG_UPGRADES[0].Capacity }, Achievements: { FirstMine: true }, Discoveries: { Stone: true } },
  });
  game.enterMine("Mine");
  const b = game.getMineBlocks("Mine")[0];
  b.oreId = "Stone"; b.health = 1;
  check(!game.mineBlockAt("Mine", 0), "full bag without AutoSell blocks mining");
  eq(lastMsg(messages), luaLiteral(mainLua, "가방이 가득 찼습니다. 판매소에서 광물을 판매해 주세요."), "full bag message matches Main.lua");
}
luaRule(mainLua, /local interval = level > 0 and Config\.autoMineInterval\(level\) or Config\.AUTO_MINE_BASE_INTERVAL/, "auto mine interval rule");
luaRule(mainLua, /local level = d\.RebirthShop\.AutoMine or 0\s*\n\s*if level < 1 then return end/, "auto mine needs level 1");
{
  const { game, clock } = newGame({ data: { RebirthShop: { AutoMine: 2 }, Achievements: { FirstMine: true }, Discoveries: { Stone: true }, TutorialStep: -1 } });
  game.enterMine("Mine");
  const blocks = game.getMineBlocks("Mine");
  for (const b of blocks) { b.oreId = "Stone"; b.health = 1; b.alive = true; }
  clock.t += 3.05;
  check(game.tick(3.0), "auto mine tick acts");
  check(!blocks[0].alive, "auto mine breaks the first alive ore");
  const interval = Config.autoMineInterval(2);
  clock.t += interval - 0.1;
  game.tick(interval - 0.1);
  check(blocks[1].alive, "auto mine waits autoMineInterval before the next hit");
  clock.t += 0.2;
  game.tick(0.2);
  check(!blocks[1].alive, "auto mine acts again at autoMineInterval");
}

// --- Upgrades, rebirth, shop, daily reward messages and rules --------
const pickMaxMsg = luaLiteral(mainLua, "곡괭이가 이미 최고 단계입니다.");
const bagMaxMsg = luaLiteral(mainLua, "가방이 이미 최고 단계입니다.");
const pickDoneFmt = luaLiteral(mainLua, "곡괭이 강화 완료! 공격력 ");
const bagDoneFmt = luaLiteral(mainLua, "가방 강화 완료! 최대 ");
const poorFmt = luaLiteral(mainLua, "코인이 부족합니다. 필요 ");
luaRule(mainLua, /for _, u in ipairs\(Config\.PICKAXE_UPGRADES\) do\s*\n\s*if u\.Power > d\.PickaxePower then/, "pickaxe upgrade loop");
luaRule(mainLua, /for _, u in ipairs\(Config\.BAG_UPGRADES\) do\s*\n\s*if u\.Capacity > d\.BagCapacity then/, "bag upgrade loop");
luaRule(mainLua, /if d\.Coins < nextUpgrade\.Cost then\s*\n\s*notify\(player, tr\(d, "코인이 부족합니다\. 필요 %d \/ 보유 %d", "Not enough coins\. Need %d \/ have %d", nextUpgrade\.Cost, d\.Coins\)\)/, "upgrade cost guard");
{
  const { game, data, messages } = newGame();
  const firstUp = Config.PICKAXE_UPGRADES[0];
  const firstBag = Config.BAG_UPGRADES[0];
  game.upgradePickaxe();
  eq(lastMsg(messages), fmt(poorFmt, [firstUp.Cost, 0]), "pickaxe poor message matches Main.lua");
  data.Coins = firstUp.Cost;
  game.upgradePickaxe();
  eq(lastMsg(messages).split("\n")[0], fmt(pickDoneFmt, [firstUp.Power]), "pickaxe upgrade message matches Main.lua");
  eq(data.PickaxePower, firstUp.Power, "pickaxe power from PICKAXE_UPGRADES");
  data.Coins = 0;
  game.upgradeBag();
  eq(lastMsg(messages), fmt(poorFmt, [firstBag.Cost, 0]), "bag poor message matches Main.lua");
  data.Coins = firstBag.Cost;
  game.upgradeBag();
  eq(lastMsg(messages).split("\n")[0], fmt(bagDoneFmt, [firstBag.Capacity]), "bag upgrade message matches Main.lua");
  eq(data.BagCapacity, firstBag.Capacity, "bag capacity from BAG_UPGRADES");
  data.PickaxePower = Config.maxPickaxePower();
  game.upgradePickaxe();
  eq(lastMsg(messages), pickMaxMsg, "pickaxe max message matches Main.lua");
  data.BagCapacity = Config.BAG_UPGRADES[Config.BAG_UPGRADES.length - 1].Capacity;
  game.upgradeBag();
  eq(lastMsg(messages), bagMaxMsg, "bag max message matches Main.lua");
}

luaRule(mainLua, /local minTier = Config\.rebirthMinTier\(d\.Rebirths\)\s*\n\s*local minPower = Config\.rebirthMinPower\(d\.Rebirths\)\s*\n\s*if d\.PickaxePower < minPower then\s*\n\s*notify\(player, tr\(d, "환생하려면 곡괭이 %d단계\(공격력 %d\)까지 강화해야 합니다\.", "To rebirth, upgrade your pickaxe to tier %d \(power %d\)\.", minTier, minPower\)\)/, "rebirth required pickaxe guard");
luaRule(mainLua, /local cost = Config\.rebirthCost\(d\.Rebirths\)\s*\n\s*if d\.Coins < cost then\s*\n\s*notify\(player, tr\(d, "코인이 부족합니다\. 필요 %d \/ 보유 %d", "Not enough coins\. Need %d \/ have %d", cost, d\.Coins\)\)/, "rebirth cost guard");
const rebirthRewardLine = luaRule(mainLua, /local coinReward = ([^\n]+)/, "rebirth coin reward formula")[1].trim();
eq(rebirthRewardLine, "Config.nextRebirthReward(d.Rebirths - 1, d.RebirthShop.RebirthGain)", "Main.lua rebirth reward formula text");
luaRule(gameConfigLua, /function Config\.nextRebirthReward\(rebirths, gainLevel\)/, "GameConfig.lua defines nextRebirthReward");
luaRule(clientLua, /local nextReward = Config\.nextRebirthReward\(rebirths, gainLevel\)/, "Client shows the next rebirth reward");
check(webCore.includes("config.nextRebirthReward(data.Rebirths - 1, data.RebirthShop.RebirthGain)"), "web core rebirth reward uses nextRebirthReward");
check(webUi.includes("Config.nextRebirthReward(state && state.Rebirths, shop.RebirthGain)"), "web shop hint uses nextRebirthReward");
eq(Config.nextRebirthReward(0, 0), 1, "web next rebirth reward starts at one coin");
eq(Config.nextRebirthReward(1, 0), 2, "web next rebirth reward follows the rebirth count");
eq(Config.nextRebirthReward(2, 2), 5, "web next rebirth reward adds the shop gain bonus");
eq(Config.nextRebirthReward(-3, -1), 1, "web next rebirth reward ignores negative values");
eq(Config.nextRebirthReward(null, null), 1, "web next rebirth reward handles missing values");
const rebirthFmt = luaLiteral(mainLua, "환생 완료!");
const maxPickFmt = luaLiteral(mainLua, "환생하려면 곡괭이 %d단계");
{
  const minTier = Config.rebirthMinTier(0);
  const minPower = Config.rebirthMinPower(0);
  const { game, data, messages } = newGame({ data: { PickaxePower: minPower - 1, Coins: 999999 } });
  check(!game.rebirth(), "rebirth blocked below required pickaxe tier");
  eq(lastMsg(messages), fmt(maxPickFmt, [minTier, minPower]), "rebirth required pickaxe message matches Main.lua");
  data.PickaxePower = minPower;
  data.Coins = Config.rebirthCost(0) - 1;
  check(!game.rebirth(), "rebirth blocked without enough coins");
  eq(lastMsg(messages), fmt(poorFmt, [Config.rebirthCost(0), data.Coins]), "rebirth poor message matches Main.lua");
}
{
  const cost = Config.rebirthCost(0);
  const { game, data, messages } = newGame({
    data: { PickaxePower: Config.maxPickaxePower(), Coins: cost, Ores: { Stone: 3 }, RebirthShop: { RebirthGain: 2 }, Achievements: { PickaxeMax: true, Rebirth1: true, Shop1: true }, TutorialStep: -1,
      WeeklyGoalWeek: Config.weekNumber(1800000000), WeeklyGoals: { WeeklyMine: 150, WeeklyBoss: 3, WeeklyRebirth: 1 }, WeeklyBonusWeek: Config.weekNumber(1800000000) },
  });
  check(game.rebirth(), "rebirth succeeds with max pickaxe and cost");
  const reward = data.Rebirths + Config.SHOP_REBIRTH_BONUS_PER_LEVEL * data.RebirthShop.RebirthGain;
  eq(reward, 1 + Config.SHOP_REBIRTH_BONUS_PER_LEVEL * 2, "rebirth coin reward follows Main.lua formula");
  eq(Config.nextRebirthReward(0, 2), reward, "nextRebirthReward matches the rebirth coin reward");
  eq(data.RebirthCoins, reward, "rebirth coins added");
  eq(data.Rebirths, 1, "rebirth count 1");
  eq(data.Coins, 0, "coins reset on rebirth");
  eq(data.PickaxePower, 2, "first rebirth starts with pickaxe power 2");
  eq(data.BagCapacity, Config.defaultData().BagCapacity, "bag reset to default");
  eq(Object.keys(data.Ores).length, 0, "bag cleared on rebirth");
  const bonus = Math.floor((game.valueMultiplier() - 1) * 100 + 0.5);
  eq(lastMsg(messages).split("\n")[0], fmt(rebirthFmt, [data.Rebirths, bonus, reward]), "rebirth message matches Main.lua");
}

luaRule(mainLua, /if level >= item\.MaxLevel then\s*\n\s*notify\(player, tr\(d, "%s 강화가 이미 최고 단계입니다\.", "%s is already at max level\.", textOf\(item, "Name", d\)\)\)/, "shop max level guard");
luaRule(mainLua, /if d\.RebirthCoins < cost then\s*\n\s*notify\(player, tr\(d, "환생 코인이 부족합니다\. 필요 %d \/ 보유 %d", "Not enough rebirth coins\. Need %d \/ have %d", cost, d\.RebirthCoins\)\)/, "shop cost guard");
luaRule(mainLua, /notifyAction\(player, tr\(d, "환생 상점 강화 완료! %s", "Rebirth shop upgrade! %s", Config\.shopEffectText\(item\.Id, level \+ 1, playerLanguage\(d\)\)\)\)/, "shop effect message");
const shopPoorFmt = luaLiteral(mainLua, "환생 코인이 부족합니다.");
const shopMaxFmt = luaLiteral(mainLua, "강화가 이미 최고 단계입니다.");
const shopDoneFmt = luaLiteral(mainLua, "환생 상점 강화 완료!");
{
  const { game, data, messages } = newGame({ data: { RebirthCoins: 0, Achievements: { Shop1: true } } });
  const item = Config.REBIRTH_SHOP[0];
  game.buyShop(item.Id);
  eq(lastMsg(messages), fmt(shopPoorFmt, [Config.shopCost(item, 0), 0]), "shop poor message matches Main.lua");
  data.RebirthCoins = Config.shopCost(item, 0);
  game.buyShop(item.Id);
  eq(lastMsg(messages).split("\n")[0], fmt(shopDoneFmt, [Config.shopEffectText(item.Id, 1)]), "shop buy message matches Main.lua");
  eq(data.RebirthShop[item.Id], 1, "shop level rises from 0 to 1");
  data.RebirthShop[item.Id] = item.MaxLevel;
  game.buyShop(item.Id);
  eq(lastMsg(messages), fmt(shopMaxFmt, [item.Name]), "shop max message matches Main.lua");
}

luaRule(mainLua, /if d\.LastDaily >= today then\s*\n\s*notify\(player, tr\(d, "오늘의 일일 보상은 이미 받았습니다\. 내일 다시 받아 주세요\.", "You already claimed today's daily reward\. Come back tomorrow\."\)\)/, "daily once per day guard");
luaRule(mainLua, /if d\.LastDaily == today - 1 then\s*\n\s*d\.DailyStreak = \(d\.DailyStreak or 0\) \+ 1/, "daily streak continues");
const dailyFmt = luaLiteral(mainLua, "일일 보상!");
const dailyAlready = luaLiteral(mainLua, "오늘의 일일 보상은 이미 받았습니다.");
const dailyWeekFmt = luaLiteral(mainLua, "일 연속 달성 보너스");
const dailyTomorrowFmt = luaLiteral(mainLua, "내일 다시 오면");
luaRule(mainLua, /local weekBonus = Config\.dailyWeekBonus\(d\.DailyStreak\)/, "daily claim reads week bonus from config");
luaRule(mainLua, /if weekBonus > 0 then\s*\n\s*lines\[#lines \+ 1\] = tr\(d, "%d일 연속 달성 보너스/, "daily claim adds week bonus line");
{
  const today = Config.dayNumber(1800000000);
  const { game, data, messages } = newGame({ data: { LastDaily: today - 1, DailyStreak: 2, Rebirths: 1 } });
  check(game.claimDaily(), "daily reward claimed");
  eq(data.DailyStreak, 3, "daily streak continues");
  const lines = lastMsg(messages).split("\n");
  eq(lines[0], fmt(dailyFmt, [3, Config.dailyReward(3, 1)]), "daily reward message matches Main.lua");
  eq(lines[1], fmt(dailyTomorrowFmt, [4, Config.dailyReward(4, 1)]), "daily tomorrow preview matches Main.lua");
  eq(data.LastDaily, today, "LastDaily set to today");
  check(!game.claimDaily(), "daily reward blocked on the same day");
  eq(lastMsg(messages), dailyAlready, "daily already message matches Main.lua");
}
{
  const today = Config.dayNumber(1800000000);
  const { game, data, messages } = newGame({ data: { LastDaily: today - 1, DailyStreak: 6 } });
  check(game.claimDaily(), "day 7 daily reward claimed");
  eq(data.DailyStreak, 7, "week streak reaches day 7");
  eq(data.Coins, Config.dailyReward(7, 0) + Config.DAILY_WEEK_BONUS, "day 7 week bonus added");
  const weekLines = lastMsg(messages).split("\n");
  eq(weekLines[1], fmt(dailyWeekFmt, [7, Config.DAILY_WEEK_BONUS]), "week bonus line matches Main.lua");
  eq(weekLines[2], fmt(dailyTomorrowFmt, [8, Config.dailyReward(8, 0)]), "day 7 tomorrow preview matches Main.lua");
}

// --- Offline reward, mine gates, first visit, treasure ---------------
const hourMinFmt = luaExactLiteral(mainLua, "%d시간 %d분");
const hourFmt = luaExactLiteral(mainLua, "%d시간");
const minFmt = luaExactLiteral(mainLua, "%d분");
eq(Core.formatDuration(0), fmt(minFmt, [1]), "formatDuration 0s matches Main.lua");
eq(Core.formatDuration(600), fmt(minFmt, [10]), "formatDuration 10m matches Main.lua");
eq(Core.formatDuration(3600), fmt(hourFmt, [1]), "formatDuration 1h matches Main.lua");
eq(Core.formatDuration(3900), fmt(hourMinFmt, [1, 5]), "formatDuration 1h 5m matches Main.lua");
const offlineFmt = luaLiteral(mainLua, "오프라인 보상!");
const offlineDelay = Number(luaRule(mainLua, /task\.delay\(([\d.]+), function\(\)\s*\n\s*if player\.Parent then\s*\n\s*notify\(player, offlineMsg\)/, "offline toast delay")[1]);
luaRule(mainLua, /if lastSeen <= 0 then return nil end/, "offline reward skipped on first join");
{
  const scheduled = [];
  const first = Core.createGame({ now: () => 1800000000, rng: seeded(1), schedule: (fn, ms) => scheduled.push({ fn, ms }), data: {}, hooks: {} });
  eq(scheduled.length, 0, "no offline toast on first join");
  eq(first.getData().Coins, 0, "no offline coins on first join");
}
{
  const clock = { t: 1800000000 };
  const scheduled = [];
  const messages = [];
  const game = Core.createGame({
    now: () => clock.t, rng: seeded(5),
    schedule: (fn, ms) => scheduled.push({ fn, ms }),
    data: { LastSeen: clock.t - 600, RebirthShop: { OfflineGain: 1 } },
    hooks: { onNotify: (m) => messages.push(m) },
  });
  const expected = Config.offlineReward(600, 0, 1);
  eq(game.getData().Coins, expected.coins, "offline coins follow Config.offlineReward");
  eq(scheduled.length, 1, "offline toast scheduled once");
  eq(scheduled[0].ms, offlineDelay * 1000, "offline toast delay matches Main.lua task.delay");
  scheduled[0].fn();
  eq(messages[0], fmt(offlineFmt, [Core.formatDuration(600), expected.coins]), "offline message matches Main.lua");
}

luaRule(mainLua, /local lockedEn = area\.Required == 1 and "%s unlocks after %d rebirth\." or "%s unlocks after %d rebirths\."\s*notify\(player, tr\(d, "%s은 환생 %d회 후에 열립니다\.", lockedEn, textOf\(area, "Title", d\), area\.Required\)\)/, "locked mine message");
luaRule(mainLua, /if reward and not d\.VisitedMines\[area\.Id\] then\s*\n\s*d\.VisitedMines\[area\.Id\] = true\s*\n\s*d\.Coins \+= reward\s*\n\s*message = message \.\. tr\(d, "\\n첫 방문 보상! \+%d 코인", "\\nFirst visit reward! \+%d coins", reward\)/, "first visit reward rule");
const lockedFmt = luaLiteral(mainLua, "은 환생 %d회 후에 열립니다.");
const firstVisitFmt = luaLiteral(mainLua, "첫 방문 보상!");
{
  const { game, data, messages } = newGame();
  check(!game.enterMine("Deep"), "locked mine blocks entry");
  eq(lastMsg(messages), fmt(lockedFmt, [Config.MINES.Deep.Title, Config.MINES.Deep.Required]), "locked mine message matches Main.lua");
  data.Rebirths = 1;
  const reward = Config.MINE_FIRST_VISIT_REWARDS.Deep;
  const coinsBefore = data.Coins;
  check(game.enterMine("Deep"), "unlocked mine entry");
  eq(lastMsg(messages), Config.MINES.Deep.EnterMessage + fmt(firstVisitFmt, [reward]), "first visit message matches Main.lua");
  eq(data.Coins, coinsBefore + reward, "first visit reward added");
  eq(data.VisitedMines.Deep, true, "visited mine recorded");
  game.exitMine();
  eq(lastMsg(messages), luaLiteral(mainLua, "로비로 돌아왔습니다."), "exit mine message matches Main.lua");
}

luaRule(mainLua, /if not d or d\.Rebirths < area\.Required then return end\s*\n\s*if type\(d\.FoundTreasures\) ~= "table" then d\.FoundTreasures = \{\} end\s*\n\s*if d\.FoundTreasures\[treasure\.Id\] then\s*\n\s*notify\(player, tr\(d, "이미 열어 본 보물상자입니다\.", "You already opened this treasure chest\."\)\)/, "treasure rebirth and once guard");
const treasureFmt = luaLiteral(mainLua, "숨은 보물상자 발견!");
const treasureAlready = luaLiteral(mainLua, "이미 열어 본 보물상자입니다.");
{
  const locked = newGame();
  check(!locked.game.openTreasure("Deep"), "treasure blocked before rebirth requirement");
  eq(locked.messages.length, 0, "blocked treasure gives no message");
  const { game, data, messages } = newGame({ data: { Rebirths: 1, Achievements: { Rebirth1: true } } });
  const treasure = Config.MINE_TREASURES.Deep;
  const coinsBefore = data.Coins;
  check(game.openTreasure("Deep"), "treasure opens after rebirth requirement");
  eq(lastMsg(messages), fmt(treasureFmt, [treasure.Name, treasure.Reward]), "treasure message matches Main.lua");
  eq(data.Coins, coinsBefore + treasure.Reward, "treasure reward added");
  eq(data.FoundTreasures[treasure.Id], true, "treasure recorded");
  check(!game.openTreasure("Deep"), "treasure opens only once");
  eq(lastMsg(messages), treasureAlready, "treasure already message matches Main.lua");
}

// --- Quest, daily goal, mine goal, achievement, discovery messages ---
const questFmt = luaLiteral(mainLua, "목표 완료!");
const allDone = luaLiteral(mainLua, "모든 목표 완료!");
const repeatFmt = luaLiteral(mainLua, "반복 목표 완료!");
const dailyGoalFmt = luaLiteral(mainLua, "일일 목표 완료!");
const mineGoalFmt = luaLiteral(mainLua, "광산 목표 완료!");
const achievementFmt = luaLiteral(mainLua, "업적 달성!");
const discoveryFmt = luaLiteral(mainLua, "도감 등록!");
const questLabelFmt = luaLiteral(mainLua, "목표 %d / %d");
const repeatLabelFmt = luaLiteral(mainLua, "반복 목표 %d / %d");
luaRule(mainLua, /doneMsg = doneMsg \.\. tr\(d, " 모든 목표 완료!", " All quests complete!"\)/, "all quests done suffix");
luaRule(mainLua, /for _, msg in ipairs\(checkAchievements\(d\)\) do\s*\n\s*lines\[#lines \+ 1\] = msg/, "achievement checks run after actions");
{
  const { game, data, messages } = newGame();
  eq(game.questInfo().Label, fmt(questLabelFmt, [1, Config.QUESTS.length]), "guide quest label matches Main.lua");
  game.enterMine("Mine");
  const b = game.getMineBlocks("Mine")[0];
  b.oreId = "Stone"; b.health = 1;
  game.mineBlockAt("Mine", 0);
  const stone = Config.oreById("Stone");
  const ach = Config.ACHIEVEMENTS.find((a) => a.Id === "FirstMine");
  eq(lastMsg(messages), fmt(discoveryFmt, [stone.Name, stone.DiscoverReward]) + "\n" + fmt(achievementFmt, [ach.Name, ach.Reward]), "discovery and achievement messages match Main.lua");
  eq(data.Coins, stone.DiscoverReward + ach.Reward, "discovery and achievement rewards added");
}
{
  const { game, data, messages } = newGame({ data: { QuestProgress: 2, Achievements: { FirstMine: true }, Discoveries: { Stone: true } } });
  game.enterMine("Mine");
  const b = game.getMineBlocks("Mine")[0];
  b.oreId = "Stone"; b.health = 1;
  game.mineBlockAt("Mine", 0);
  const q = Config.QUESTS[0];
  check(lastMsg(messages).split("\n").includes(fmt(questFmt, [q.Text, q.Reward])), "quest complete message matches Main.lua");
  eq(data.QuestStep, 2, "quest step advances after completion");
}
{
  const lastQuest = Config.QUESTS[Config.QUESTS.length - 1];
  const cost = Config.rebirthCost(0);
  const { game, data, messages } = newGame({
    data: { QuestStep: Config.QUESTS.length, PickaxePower: Config.maxPickaxePower(), Coins: cost, Achievements: { FirstMine: true, PickaxeMax: true, Rebirth1: true }, TutorialStep: 0 },
  });
  check(game.rebirth(), "final guide quest rebirth succeeds");
  check(lastMsg(messages).split("\n").includes(fmt(questFmt, [lastQuest.Text, lastQuest.Reward]) + allDone), "all quests done message matches Main.lua");
  eq(data.TutorialStep, -1, "tutorial ends after all guide quests");
}
{
  const rq = Config.REPEAT_QUESTS[0];
  const { game, data, messages } = newGame({
    data: { QuestStep: Config.QUESTS.length + 1, RepeatStep: 1, RepeatProgress: rq.Count - 1, Achievements: { FirstMine: true }, Discoveries: { Stone: true } },
  });
  eq(game.questInfo().Label, fmt(repeatLabelFmt, [1, Config.REPEAT_QUESTS.length]), "repeat quest label matches Main.lua");
  game.enterMine("Mine");
  const b = game.getMineBlocks("Mine")[0];
  b.oreId = "Stone"; b.health = 1;
  game.mineBlockAt("Mine", 0);
  check(lastMsg(messages).split("\n").includes(fmt(repeatFmt, [rq.Text, rq.Reward])), "repeat quest message matches Main.lua");
  eq(data.RepeatStep, 2, "repeat quest step advances");
}
{
  const today = Config.dayNumber(1800000000);
  const goal = Config.DAILY_GOALS[0];
  const { game, messages } = newGame({
    data: { DailyGoalDay: today, DailyGoals: { DailyMine: goal.Count - 1 }, Achievements: { FirstMine: true }, Discoveries: { Stone: true } },
  });
  game.enterMine("Mine");
  const b = game.getMineBlocks("Mine")[0];
  b.oreId = "Stone"; b.health = 1;
  game.mineBlockAt("Mine", 0);
  check(lastMsg(messages).split("\n").includes(fmt(dailyGoalFmt, [goal.Text, goal.Reward])), "daily goal message matches Main.lua");
}
{
  const goal = Config.MINE_GOALS.Deep[0];
  const areaInfo = Config.MINE_GOAL_AREAS.find((a) => a.Id === "Deep");
  const { game, data, messages } = newGame({
    data: { Rebirths: 1, TutorialStep: -1, Achievements: { FirstMine: true }, Discoveries: { Ruby: true }, MineGoals: { DeepRuby: goal.Count - 1 } },
  });
  game.enterMine("Deep");
  const b = game.getMineBlocks("Deep")[0];
  b.oreId = "Ruby"; b.health = 1;
  game.mineBlockAt("Deep", 0);
  check(lastMsg(messages).split("\n").includes(fmt(mineGoalFmt, [areaInfo.Title, goal.Text, goal.Reward])), "mine goal message matches Main.lua");
  eq(data.MineGoals.DeepRuby, goal.Count, "mine goal progress reaches its count");
}
{
  const empty = newGame();
  empty.game.sell(false);
  eq(lastMsg(empty.messages), luaLiteral(mainLua, "판매할 광물이 없습니다."), "empty sell message matches Main.lua");
}
{
  const { game, data, messages } = newGame({ data: { Ores: { Stone: 2 }, Achievements: { FirstMine: true }, Discoveries: { Stone: true } } });
  const prefixRule = luaRule(mainLua, /local prefix = auto and tr\(d, "([^"]+)", "[^"]+"\)\s*\n\s*or tr\(d, "([^"]+)", "[^"]+"\)/, "sell prefix rule");
  const sellFmt = luaExactLiteral(mainLua, "%s%s → %d 코인");
  const total = game.sellTotal();
  game.sell(false);
  eq(lastMsg(messages).split("\n")[0], fmt(sellFmt, [prefixRule[2], fmt(oreSummaryFmt, [Config.oreById("Stone").Name, 2]), total]), "sell message matches Main.lua");
  eq(data.Stats.Sold, 2, "sell counts all sold ores");
  eq(data.Ores.Stone, undefined, "bag is empty after sell");
}

// --- English language parity (Main.lua / GameConfig.lua / DataService.lua) ---
{
  const hourMinFmtEn = luaExactLiteral(mainLua, "%dh %dm");
  const hourFmtEn = luaExactLiteral(mainLua, "%dh");
  const minFmtEn = luaExactLiteral(mainLua, "%dm");
  eq(Core.formatDuration(0, "en"), fmt(minFmtEn, [1]), "formatDuration en 0s matches Main.lua");
  eq(Core.formatDuration(600, "en"), fmt(minFmtEn, [10]), "formatDuration en 10m matches Main.lua");
  eq(Core.formatDuration(3600, "en"), fmt(hourFmtEn, [1]), "formatDuration en 1h matches Main.lua");
  eq(Core.formatDuration(3900, "en"), fmt(hourMinFmtEn, [1, 5]), "formatDuration en 1h 5m matches Main.lua");
}
{
  const enData = { Language: "en" };
  const { game, data, messages } = newGame({ data: enData });
  eq(game.questInfo().Label, fmt(luaLiteral(mainLua, "Quest %d / %d"), [1, Config.QUESTS.length]), "English quest label matches Main.lua");
  eq(game.questInfo().Text, Config.QUESTS[0].TextEn, "English quest text uses TextEn");
  eq(game.questInfo().Hint, Config.QUESTS[0].HintEn, "English quest hint uses HintEn");
  eq(game.getState().Settings.Language, "en", "state Settings exposes Language");
  game.sell(false);
  eq(lastMsg(messages), luaLiteral(mainLua, "No ores to sell."), "English empty sell message matches Main.lua");
  data.Coins = 0;
  game.upgradePickaxe();
  eq(lastMsg(messages), fmt(luaLiteral(mainLua, "Not enough coins. Need %d / have %d"), [Config.PICKAXE_UPGRADES[0].Cost, 0]), "English poor message matches Main.lua");
  data.Coins = Config.PICKAXE_UPGRADES[0].Cost;
  game.upgradePickaxe();
  eq(lastMsg(messages).split("\n")[0], fmt(luaLiteral(mainLua, "Pickaxe upgraded! Power %d"), [Config.PICKAXE_UPGRADES[0].Power]), "English pickaxe upgrade message matches Main.lua");
  data.PickaxePower = Config.maxPickaxePower();
  game.upgradePickaxe();
  eq(lastMsg(messages), luaLiteral(mainLua, "Your pickaxe is already at max level."), "English pickaxe max message matches Main.lua");
  data.BagCapacity = Config.BAG_UPGRADES[Config.BAG_UPGRADES.length - 1].Capacity;
  game.upgradeBag();
  eq(lastMsg(messages), luaLiteral(mainLua, "Your bag is already at max level."), "English bag max message matches Main.lua");
}
{
  const today = Config.dayNumber(1800000000);
  const { game, messages } = newGame({ data: { Language: "en", LastDaily: today } });
  check(!game.claimDaily(), "English daily already blocked");
  eq(lastMsg(messages), luaLiteral(mainLua, "You already claimed today's daily reward. Come back tomorrow."), "English daily already message matches Main.lua");
}
{
  const { game, messages } = newGame({ data: { Language: "en" } });
  check(!game.enterMine("Deep"), "English locked mine blocked");
  eq(lastMsg(messages), fmt(luaLiteral(mainLua, "%s unlocks after %d rebirth."), [Config.MINES.Deep.TitleEn, Config.MINES.Deep.Required]), "English locked mine message matches Main.lua");
  const deep = newGame({ data: { Language: "en", Rebirths: 1 } });
  check(deep.game.enterMine("Deep"), "English unlocked mine enters");
  const firstVisitEn = luaLiteral(mainLua, "First visit reward! +%d coins");
  eq(lastMsg(deep.messages), Config.MINES.Deep.EnterMessageEn + fmt(firstVisitEn, [Config.MINE_FIRST_VISIT_REWARDS.Deep]), "English first visit message matches Main.lua");
  deep.game.exitMine();
  eq(lastMsg(deep.messages), luaLiteral(mainLua, "Back in the lobby."), "English exit message matches Main.lua");
}
{
  const treasure = Config.MINE_TREASURES.Deep;
  const { game, messages } = newGame({ data: { Language: "en", Rebirths: 1, Achievements: { Rebirth1: true } } });
  check(game.openTreasure("Deep"), "English treasure opens");
  eq(lastMsg(messages), fmt(luaLiteral(mainLua, "Hidden treasure found! %s (+%d coins)"), [treasure.NameEn, treasure.Reward]), "English treasure message matches Main.lua");
  check(!game.openTreasure("Deep"), "English treasure once");
  eq(lastMsg(messages), luaLiteral(mainLua, "You already opened this treasure chest."), "English treasure already message matches Main.lua");
}
{
  const { game, data, messages } = newGame({ data: { Language: "en", QuestProgress: 2, Achievements: { FirstMine: true }, Discoveries: { Stone: true } } });
  game.enterMine("Mine");
  const b = game.getMineBlocks("Mine")[0];
  b.oreId = "Stone"; b.health = 1;
  game.mineBlockAt("Mine", 0);
  const q = Config.QUESTS[0];
  check(lastMsg(messages).split("\n").includes(fmt(luaLiteral(mainLua, "Quest complete! %s (+%d coins)"), [q.TextEn, q.Reward])), "English quest complete message matches Main.lua");
  eq(data.QuestStep, 2, "English quest advances");
}
{
  const lastQuest = Config.QUESTS[Config.QUESTS.length - 1];
  const cost = Config.rebirthCost(0);
  const { game, data, messages } = newGame({
    data: { Language: "en", QuestStep: Config.QUESTS.length, PickaxePower: Config.maxPickaxePower(), Coins: cost, Achievements: { FirstMine: true, PickaxeMax: true, Rebirth1: true }, TutorialStep: 0 },
  });
  check(game.rebirth(), "English final guide quest rebirth succeeds");
  const expected = fmt(luaLiteral(mainLua, "Quest complete! %s (+%d coins)"), [lastQuest.TextEn, lastQuest.Reward]) + luaLiteral(mainLua, "All quests complete!");
  check(lastMsg(messages).split("\n").includes(expected), "English all quests complete message matches Main.lua");
  eq(data.TutorialStep, -1, "English tutorial ends after all guide quests");
}
{
  const { game, messages } = newGame({ data: { Language: "en", Ores: { Stone: 2 }, BagCapacity: Config.BAG_UPGRADES[0].Capacity, Achievements: { FirstMine: true }, Discoveries: { Stone: true } } });
  game.sell(false);
  const firstLine = lastMsg(messages).split("\n")[0];
  check(firstLine.startsWith(luaLiteral(mainLua, "Sold! ")), "English sell prefix matches Main.lua");
  check(firstLine.includes(Config.ORE_BY_ID ? "" : "Stone") && firstLine.endsWith(" coins"), "English sell message uses English ore names and coins");
}
{
  const { game, data, messages } = newGame({ data: { Language: "en", RebirthCoins: 0, Achievements: { Shop1: true } } });
  const item = Config.REBIRTH_SHOP[0];
  game.buyShop(item.Id);
  eq(lastMsg(messages), fmt(luaLiteral(mainLua, "Not enough rebirth coins. Need %d / have %d"), [Config.shopCost(item, 0), 0]), "English shop poor message matches Main.lua");
  data.RebirthCoins = Config.shopCost(item, 0);
  game.buyShop(item.Id);
  eq(lastMsg(messages).split("\n")[0], fmt(luaLiteral(mainLua, "Rebirth shop upgrade! %s"), [Config.shopEffectText(item.Id, 1, "en")]), "English shop buy message matches Main.lua");
}
{
  const low = Core.sanitize({ Language: "fr" });
  eq(low.Language, "ko", "sanitize normalizes unknown language to ko");
  eq(Core.sanitize({ Language: "en" }).Language, "en", "sanitize keeps en");
  eq(Config.defaultData().Language, "ko", "default data language is ko");
}

// --- boss area rewards and cumulative milestones (Main.lua vs web/core.js) ---
{
  eq(Config.bossReward("Mine"), 5000, "bossReward main mine");
  eq(Config.bossReward("Main"), 5000, "bossReward Main alias");
  eq(Config.bossReward("Deep"), 15000, "bossReward deep mine");
  eq(Config.bossReward("Lava"), 40000, "bossReward lava mine");
  eq(Config.bossReward("Frost"), 100000, "bossReward frost mine");
  eq(Config.bossReward("Unknown"), Config.BOSS_ORE.Reward, "bossReward fallback");
  const areaRewards = norm(Config.BOSS_ORE.AreaRewards);
  eq(normalizeLuaValue(luaConfig.BOSS_ORE.AreaRewards), areaRewards, "boss area rewards match GameConfig.lua");
  luaRule(mainLua, /local reward = Config\.bossReward\(bossAreaId\)/, "Main.lua pays the boss reward for the boss mine");
  const defeatFmt = luaLiteral(mainLua, "보스 광물 격파! %s (+%d 코인) · 누적 %d번");
  const milestoneFmt = luaLiteral(mainLua, "보스 누적 보상! %d번 격파 (+%d 코인)");
  const defeatFmtEn = luaLiteral(mainLua, "Boss ore defeated! %s (+%d coins) · %d total");
  const milestoneFmtEn = luaLiteral(mainLua, "Boss milestone! %d defeats (+%d coins)");
  const { game, clock, data, messages } = newGame({ data: { BossKills: 4, Rebirths: 1, VisitedMines: { Deep: true }, TutorialStep: -1, Achievements: { FirstMine: true }, Discoveries: { Stone: true } } });
  game.enterMine("Deep");
  const blocks = game.getMineBlocks("Deep");
  for (let i = 0; i < 20; i++) {
    blocks[i].oreId = "Stone"; blocks[i].health = 1; blocks[i].maxHealth = 1;
  }
  for (let i = 0; i < 20; i++) { clock.t += 1; data.Coins = 0; check(game.mineBlockAt("Deep", i), "parity deep boss charge " + i); }
  data.PickaxePower = 200;
  clock.t += 1;
  check(game.mineBlockAt("Deep", 19), "parity deep boss final hit");
  eq(data.BossKills, 5, "web boss kill count matches the milestone target");
  const bossLine = fmt(defeatFmt, [Config.BOSS_ORE.Name, Config.bossReward("Deep"), 5]);
  check(lastMsg(messages).split("\n").includes(bossLine), "web boss defeat line matches Main.lua");
  check(lastMsg(messages).split("\n").includes(fmt(milestoneFmt, [5, Config.BOSS_KILL_MILESTONES[0].Reward])), "web boss milestone line matches Main.lua");
  const enRun = newGame({ data: { Language: "en", BossKills: 0, TutorialStep: -1, Achievements: { FirstMine: true }, Discoveries: { Stone: true } } });
  enRun.game.enterMine("Mine");
  const mainBlocks = enRun.game.getMineBlocks("Mine");
  for (let i = 0; i < 20; i++) { mainBlocks[i].oreId = "Stone"; mainBlocks[i].health = 1; mainBlocks[i].maxHealth = 1; }
  for (let i = 0; i < 20; i++) { enRun.clock.t += 1; enRun.data.Coins = 0; check(enRun.game.mineBlockAt("Mine", i), "parity English boss charge " + i); }
  enRun.data.PickaxePower = 200;
  enRun.clock.t += 1;
  check(enRun.game.mineBlockAt("Mine", 19), "parity English boss final hit");
  eq(lastMsg(enRun.messages), fmt(defeatFmtEn, [Config.BOSS_ORE.NameEn, 5000, 1]), "web English boss defeat line matches Main.lua");
  check(Config.nextBossMilestone(15).Kills === 40, "nextBossMilestone points at the third target");
  const m2 = luaLiteral(mainLua, "Boss milestone! %d defeats (+%d coins)");
  eq(m2, milestoneFmtEn, "boss milestone English template matches Main.lua");
}

// --- miner rank track (GameConfig.lua/Main.lua vs web/config.js/core.js) ---
{
  luaRule(gameConfigLua, /if count < milestone\.Kills then return index, milestone end/, "GameConfig lists boss milestones in order");
  luaRule(mainLua, /local function checkMinerRank\(d\)/, "Main.lua checks the miner rank after actions");
  luaRule(mainLua, /for _, msg in ipairs\(checkMinerRank\(d\)\) do\s*\n\s*lines\[#lines \+ 1\] = msg/, "miner rank checks run after achievements");
  const rankFmt = luaLiteral(mainLua, "광부 등급 승급! %s (+%d 코인)");
  const rankFmtEn = luaLiteral(mainLua, "Miner rank up! %s (+%d coins)");
  const ko = newGame({ data: { MinerRank: 1, Stats: { Mined: 24, Sold: 0 }, Coins: 0, TutorialStep: -1, Achievements: { FirstMine: true }, Discoveries: { Stone: true } } });
  ko.game.enterMine("Mine");
  const koBlocks = ko.game.getMineBlocks("Mine");
  koBlocks[0].oreId = "Stone"; koBlocks[0].health = 1; koBlocks[0].maxHealth = 1;
  ko.clock.t += 1;
  check(ko.game.mineBlockAt("Mine", 0), "parity miner rank mined ore");
  const rank = Config.MINER_RANKS[1];
  eq(ko.data.MinerRank, 2, "web miner rank promotes like Main.lua");
  check(lastMsg(ko.messages).split("\n").includes(fmt(rankFmt, [rank.Name, rank.Reward])), "web miner rank toast matches Main.lua");
  eq(ko.data.Coins, rank.Reward, "web miner rank reward matches Main.lua");
  const en = newGame({ data: { Language: "en", MinerRank: 1, Stats: { Mined: 24, Sold: 0 }, Coins: 0, TutorialStep: -1, Achievements: { FirstMine: true }, Discoveries: { Stone: true } } });
  en.game.enterMine("Mine");
  const enBlocks = en.game.getMineBlocks("Mine");
  enBlocks[0].oreId = "Stone"; enBlocks[0].health = 1; enBlocks[0].maxHealth = 1;
  en.clock.t += 1;
  check(en.game.mineBlockAt("Mine", 0), "parity English miner rank mined ore");
  check(lastMsg(en.messages).split("\n").includes(fmt(rankFmtEn, [rank.NameEn, rank.Reward])), "web English miner rank toast matches Main.lua");
  eq(Config.minerRankIndex(0), 1, "web minerRankIndex first rank");
  eq(Config.minerRankIndex(25), 2, "web minerRankIndex second rank");
  eq(Config.minerRankIndex(12000), Config.MINER_RANKS.length, "web minerRankIndex last rank");
}

// --- weekly goals (GameConfig.lua/Main.lua vs web/config.js/core.js) ---
{
  luaRule(dataServiceLua, /d\.WeeklyGoalWeek = math\.max\(0, math\.floor\(tonumber\(raw\.WeeklyGoalWeek\) or 0\)\)/, "WeeklyGoalWeek clamp");
  luaRule(dataServiceLua, /d\.WeeklyBonusWeek = math\.max\(0, math\.floor\(tonumber\(raw\.WeeklyBonusWeek\) or 0\)\)/, "WeeklyBonusWeek clamp");
  luaRule(mainLua, /local function refreshWeeklyGoals\(d\)/, "Main.lua refreshes weekly goals");
  luaRule(mainLua, /local function advanceWeeklyGoals\(player, actionId, amount\)/, "Main.lua advances weekly goals");
  luaRule(mainLua, /local weeklyBossMsgs = advanceWeeklyGoals\(player, "Boss", 1\)/, "boss defeat advances the weekly boss goal");
  luaRule(mainLua, /d\.WeeklyGoals\[goal\.Id\] = progress/, "weekly goal progress stored");
  luaRule(mainLua, /d\.RebirthCoins \+= Config\.WEEKLY_BONUS_REBIRTH_COINS/, "weekly completion bonus adds rebirth coins");
  luaRule(mainLua, /local weeklyMsgs = advanceWeeklyGoals\(player, questId, amount\)/, "actions advance weekly goals");
  const goalFmt = luaLiteral(mainLua, "주간 목표 완료! %s (+%d 코인)");
  const goalFmtEn = luaLiteral(mainLua, "Weekly goal complete! %s (+%d coins)");
  const bonusFmt = luaLiteral(mainLua, "주간 목표 완주 보너스! 환생 코인 +%d개");
  const bonusFmtEn = luaLiteral(mainLua, "Weekly goal bonus! +%d Rebirth coin");
  const wNow = 1800000000;
  const wWeek = Config.weekNumber(wNow);
  const weeklyData = function (lang) {
    return { Language: lang, WeeklyGoalWeek: wWeek, WeeklyGoals: { WeeklyMine: 249, WeeklyBoss: 3, WeeklyRebirth: 1 }, Coins: 0, RebirthCoins: 0, TutorialStep: -1,
      Achievements: { FirstMine: true }, Discoveries: { Stone: true }, DailyGoalDay: Config.dayNumber(wNow),
      DailyGoals: { DailyMine: 15, DailySell: 10, DailyUpgrade: 1, DailyArea: 8 } };
  };
  const wGoal = Config.WEEKLY_GOALS[0];
  const ko = newGame({ data: weeklyData("ko") });
  ko.game.enterMine("Mine");
  const koBlocks = ko.game.getMineBlocks("Mine");
  koBlocks[0].oreId = "Stone"; koBlocks[0].health = 1; koBlocks[0].maxHealth = 1;
  ko.clock.t += 1;
  check(ko.game.mineBlockAt("Mine", 0), "parity weekly goal mined ore");
  eq(ko.data.WeeklyGoals.WeeklyMine, 250, "web weekly goal completes like Main.lua");
  eq(ko.data.Coins, 2500, "web weekly goal reward matches Main.lua");
  eq(ko.data.RebirthCoins, 1, "web weekly bonus coin matches Main.lua");
  const koLines = lastMsg(ko.messages).split("\n");
  check(koLines.includes(fmt(goalFmt, [wGoal.Text, wGoal.Reward])), "web weekly goal toast matches Main.lua");
  check(koLines.includes(fmt(bonusFmt, [Config.WEEKLY_BONUS_REBIRTH_COINS])), "web weekly bonus toast matches Main.lua");
  const en = newGame({ data: weeklyData("en") });
  en.game.enterMine("Mine");
  const enBlocks = en.game.getMineBlocks("Mine");
  enBlocks[0].oreId = "Stone"; enBlocks[0].health = 1; enBlocks[0].maxHealth = 1;
  en.clock.t += 1;
  check(en.game.mineBlockAt("Mine", 0), "parity English weekly goal mined ore");
  const enLines = lastMsg(en.messages).split("\n");
  check(enLines.includes(fmt(goalFmtEn, [wGoal.TextEn, wGoal.Reward])), "web English weekly goal toast matches Main.lua");
  check(enLines.includes(fmt(bonusFmtEn, [Config.WEEKLY_BONUS_REBIRTH_COINS])), "web English weekly bonus toast matches Main.lua");
}

// --- coop bonus (GameConfig.lua/Main.lua vs web/config.js/core.js) ---
{
  luaRule(mainLua, /local function coopOthers\(player\)/, "Main.lua counts coop partners in the same mine");
  luaRule(mainLua, /if other ~= player and shownArea\[other\] == area then count \+= 1 end/, "coop partners are counted in the same mine");
  luaRule(mainLua, /local coop = Config\.coopBonus\(coopOthers\(player\)\)/, "sendState builds the coop bonus");
  luaRule(mainLua, /Coop = coop,/, "state includes the coop bonus");
  luaRule(mainLua, /local function miningCooldownFor\(d, others\)/, "mine cooldown helper exists");
  luaRule(mainLua, /return Config\.coopMineCooldown\(d\.RebirthShop and d\.RebirthShop\.MiningSpeed or 0, others\) \* mult/, "mine cooldown uses the coop bonus and special ability");
  luaRule(mainLua, /Pets = d\.Pets or \{\},/, "state includes owned pets");
  luaRule(mainLua, /PetSellBonus = petBonuses\(d\),/, "state includes the pet sell bonus");
  luaRule(mainLua, /local _, petLuck = petBonuses\(d\)\s*\n\s*local ability = Config\.abilityFor\(d\)\s*\n\s*local luckChance = math\.min\(1, Config\.coopLuckChance\(d\.RebirthShop\.Luck or 0, coopOthers\(player\)\) \+ petLuck\s*\n\s*\+ \(ability and \(tonumber\(ability\.LuckBonus\) or 0\) or 0\)\)/, "luck chance uses the coop bonus, pet bonus and special ability");
  luaRule(mainLua, /local function refreshShownArea\(player\)/, "Main.lua refreshes the shown area");
  luaRule(mainLua, /shownCoop\[player\] or 0\) ~= coopOthers\(player\)/, "Main.lua resends state when coop partners change");
  luaRule(gameConfigLua, /return Config\.mineCooldown\(level\) \* \(1 - bonus\.SpeedBonus\)/, "coop cooldown formula");
  luaRule(gameConfigLua, /return math\.min\(1, Config\.luckChance\(level\) \+ bonus\.LuckBonus\)/, "coop luck formula");
  eq(Config.coopBonus(0), { Others: 0, SpeedBonus: 0, LuckBonus: 0 }, "web coop bonus at zero partners");
  eq(Config.coopBonus(1), { Others: 1, SpeedBonus: 0.1, LuckBonus: 0 }, "web coop bonus at one partner");
  eq(Config.coopBonus(2), { Others: 2, SpeedBonus: 0.1, LuckBonus: 0.1 }, "web coop bonus at two partners");
  eq(Config.coopMineCooldown(0, 1), Config.mineCooldown(0) * (1 - Config.COOP_SPEED_BONUS), "web coop cooldown matches the GameConfig formula");
  eq(Config.coopLuckChance(1, 2), Math.min(1, Config.luckChance(1) + Config.COOP_LUCK_BONUS), "web coop luck matches the GameConfig formula");
  const solo = newGame();
  eq(solo.game.getState().Coop, Config.coopBonus(0), "web state reports the solo coop bonus");
  solo.game.enterMine("Mine");
  const soloBlocks = solo.game.getMineBlocks("Mine");
  soloBlocks[0].oreId = "Stone"; soloBlocks[0].health = 5; soloBlocks[0].maxHealth = 5;
  solo.clock.t += 1;
  check(solo.game.mineBlockAt("Mine", 0), "parity solo coop hit lands");
  solo.clock.t += 0.26;
  check(!solo.game.mineBlockAt("Mine", 0), "web solo cooldown still blocks at 0.26s");
  solo.clock.t += 0.05;
  check(solo.game.mineBlockAt("Mine", 0), "web solo cooldown allows a hit after 0.30s");
}

// --- pickaxe skin pass (GameConfig.lua/DataService.lua/Main.lua/Client.lua/PickaxeClient.lua vs web) ---
{
  luaRule(gameConfigLua, /PICKAXE_SKIN = \{PassId = 0\}/, "pickaxe skin pass ID is left at 0 until the pass exists");
  luaRule(gameConfigLua, /local pickaxeSkin = monetization\.PICKAXE_SKIN\s*\n\s*if pickaxeSkin and \(tonumber\(pickaxeSkin\.PassId\) or 0\) > 0 then return true end/, "skin pass ID counts as monetization");
  luaRule(gameConfigLua, /return Config\.PICKAXE_SKINS\[1\]/, "unknown skin lookup falls back to the default skin");
  luaRule(dataServiceLua, /d\.PickaxeSkin = Config\.normalizePickaxeSkin\(raw\.PickaxeSkin\)/, "DataService sanitizes the pickaxe skin");
  luaRule(mainLua, /local function effectivePickaxeSkin\(player, d\)/, "Main.lua guards saved skins by pass ownership");
  luaRule(mainLua, /if skinId ~= Config\.DEFAULT_PICKAXE_SKIN and pickaxeSkinPassOwned\[player\] ~= true then/, "saved skin needs the skin pass");
  luaRule(mainLua, /t:SetAttribute\("Skin", effectivePickaxeSkin\(player, d\)\)/, "Main.lua sets the tool skin attribute");
  luaRule(mainLua, /local isSkinChange = action == "Skin" and type\(payload\) == "string"/, "StateRequest accepts skin changes");
  luaRule(mainLua, /if pickaxeSkinPassOwned\[player\] == true and Config\.normalizePickaxeSkin\(payload\) == payload/, "skin changes need ownership and a known id");
  luaRule(mainLua, /local skinId = tonumber\(monetization\.PICKAXE_SKIN and monetization\.PICKAXE_SKIN\.PassId\) or 0/, "purchase handler reads the skin pass id");
  luaRule(mainLua, /elseif id == skinId and skinId > 0 then/, "purchase handler handles the skin pass");
  luaRule(mainLua, /refreshSkinPass = function\(player, context, attempt\)/, "Main.lua refreshes the skin pass ownership");
  luaRule(mainLua, /logGrantResult\(player, "PickaxeSkin", context, "activated", 1,/, "skin pass activation is logged");
  luaRule(mainLua, /elseif kind == "SkinPass" then/, "pass retry handles the skin pass");
  luaRule(pickaxeLua, /local skin = Config\.pickaxeSkinById\(skinId\)/, "PickaxeClient reads the skin");
  luaRule(pickaxeLua, /if skin and skin\.Id ~= Config\.DEFAULT_PICKAXE_SKIN then\s*\n\s*headColor = skin\.Color/, "PickaxeClient colors the head with the skin");
  luaRule(pickaxeLua, /tool:GetAttributeChangedSignal\("Skin"\):Connect\(function\(\)/, "PickaxeClient listens for skin changes");
  luaRule(clientLua, /remotes:WaitForChild\("StateRequest"\):FireServer\("Skin", Config\.nextPickaxeSkin\(currentState\.PickaxeSkin\)\)/, "Client cycles the skin through StateRequest");
  luaRule(clientLua, /addSpecialShopOffer\("PickaxeSkin", "SkinPass", skinOffer\.PassId,/, "Client adds the skin pass offer");
  eq(Config.DEFAULT_PICKAXE_SKIN, "Default", "web default pickaxe skin matches");
  eq(Config.PICKAXE_SKINS.map((s) => s.Id), ["Default", "Gold", "Crystal", "Star"], "web pickaxe skin ids");
  eq(Config.PICKAXE_SKINS.map((s) => s.Color), ["#a7b8c7", "#ffcd50", "#6ee6ff", "#c4a0ff"], "web pickaxe skin colors");
  eq(Config.pickaxeSkinById("Star").NameEn, "Starlight Pickaxe", "web starlight skin name");
  eq(Config.pickaxeSkinById("Rainbow").Id, "Default", "web unknown skin falls back to default");
  eq(Config.normalizePickaxeSkin("Crystal"), "Crystal", "web known skin is kept");
  eq(Config.normalizePickaxeSkin("Rainbow"), "Default", "web unknown skin normalizes to default");
  eq(["Default", "Gold", "Crystal", "Star"].map((id) => Config.nextPickaxeSkin(id)), ["Gold", "Crystal", "Star", "Default"], "web skins cycle through every skin");
  eq(Core.sanitize({ PickaxeSkin: "Gold" }).PickaxeSkin, "Gold", "web sanitize keeps a valid skin");
  eq(Core.sanitize({ PickaxeSkin: "Rainbow" }).PickaxeSkin, "Default", "web sanitize replaces an unknown skin");
  eq(Core.sanitize({}).PickaxeSkin, "Default", "web sanitize defaults the skin");
}

// --- lucky vein event (GameConfig.lua/Main.lua/Client.lua vs web) ---
{
  luaRule(gameConfigLua, /function Config\.luckyVeinReward\(areaId\)/, "GameConfig.lua defines luckyVeinReward");
  luaRule(gameConfigLua, /AreaRewards = \{Mine = 600, Deep = 2000, Lava = 5000, Frost = 12000\}/, "lucky vein rewards scale by mine");
  luaRule(mainLua, /local function beginLuckyVein\(d, areaId, folder\)/, "Main.lua starts a lucky vein event");
  luaRule(mainLua, /local function startLuckyVein\(\)/, "Main.lua picks a lucky vein mine from players in mines");
  luaRule(mainLua, /if block\.Parent == folder and block:GetAttribute\("Boss"\) ~= true and block:GetAttribute\("LuckyVein"\) ~= true then/, "lucky vein picks a normal ore block");
  luaRule(mainLua, /block:SetAttribute\("LuckyVein", true\)/, "lucky vein marks the chosen block");
  luaRule(mainLua, /local function defeatLuckyVein\(player, d, block, ore, area\)/, "Main.lua pays the lucky vein bonus");
  luaRule(mainLua, /local isLuckyVein = block:GetAttribute\("LuckyVein"\) == true/, "Main.lua detects lucky vein blocks in mining");
  luaRule(mainLua, /if isLuckyVein then\s*\n\s*defeatLuckyVein\(player, d, block, ore, area\)/, "lucky vein breaks pay the bonus instead of bag ore");
  luaRule(mainLua, /and other:GetAttribute\("LuckyVein"\) ~= true/, "multi-break never destroys a lucky vein block");
  luaRule(mainLua, /block2:SetAttribute\("LuckyVein", nil\)/, "expired lucky vein block is restored");
  luaRule(mainLua, /local wait = rng:NextNumber\(Config\.LUCKY_VEIN\.IntervalMin, Config\.LUCKY_VEIN\.IntervalMax\)/, "lucky vein timer waits a random interval");
  luaRule(mainLua, /LuckyVein = \(luckyState and luckyState\.Block and luckyState\.Block\.Parent\) and \{/, "state includes the lucky vein event");
  luaRule(clientLua, /local luckyActive = type\(lucky\) == "table" and lucky\.Active == true/, "Client reads the lucky vein state");
  luaRule(clientLua, /setShown\(bossLabel, "TextColor3", Color3\.fromRGB\(255, 214, 64\)\)/, "lucky vein HUD uses the gold color");
  eq(Config.luckyVeinReward("Mine"), 600, "web main mine lucky vein reward matches");
  eq(Config.luckyVeinReward("Main"), 600, "web Main alias lucky vein reward matches");
  eq(Config.luckyVeinReward("Deep"), 2000, "web deep lucky vein reward matches");
  eq(Config.luckyVeinReward("Lava"), 5000, "web lava lucky vein reward matches");
  eq(Config.luckyVeinReward("Frost"), 12000, "web frost lucky vein reward matches");
  eq(Config.luckyVeinReward("Unknown"), Config.LUCKY_VEIN.Reward, "web unknown mine lucky vein reward matches");
  eq(Config.LUCKY_VEIN.Color, "#ffd640", "web lucky vein color matches");
  eq(JSON.stringify(newGame().game.getState().LuckyVein), JSON.stringify({ Active: false, Area: null, EndsAt: 0 }), "web state reports no lucky vein in single player");
}

// --- mine collection completion rewards (GameConfig/DataService/Main/Client vs web) ---
{
  luaRule(mainLua, /local function claimCollectionReward\(d, areaId\)/, "Main.lua claims a mine collection reward");
  luaRule(mainLua, /if not Config\.mineCollectionDone\(d\.Discoveries, id\) then return nil end/, "collection reward needs every ore of the mine");
  luaRule(mainLua, /if d\.CollectionRewards\[id\] then return nil end/, "collection reward pays only once");
  luaRule(mainLua, /return tr\(d, "%s 도감 완성! \+%d 코인", "%s collection complete! \+%d coins", mineAreaTitle\(d, id\), reward\)/, "collection completion toast is localized");
  luaRule(mainLua, /local setMsg = claimCollectionReward\(d, areaId\)/, "discovering the last ore claims the collection reward");
  luaRule(mainLua, /CollectionRewards = d\.CollectionRewards or \{\},/, "state includes collection rewards");
  luaRule(dataServiceLua, /if Config\.mineCollectionDone\(d\.Discoveries, area\.Id\) then d\.CollectionRewards\[area\.Id\] = true end/, "DataService marks existing full collections as rewarded");
  luaRule(clientLua, /collectionRows\.Bonus = label\(collectionPanel, "Bonus"/, "Client adds the collection bonus line");
  luaRule(clientLua, /setShownText\(collectionRows\.Bonus, pick\("광산 도감 완성 보상: ", "Collection bonus: "\) \.\. table\.concat\(bonusParts, " · "\)\)/, "Client shows collection completion rewards");
  eq(Config.COLLECTION_REWARDS.Mine, 200, "web main mine collection reward matches");
  eq(Config.COLLECTION_REWARDS.Deep, 4000, "web deep collection reward matches");
  eq(Config.COLLECTION_REWARDS.Lava, 8000, "web lava collection reward matches");
  eq(Config.COLLECTION_REWARDS.Frost, 16000, "web frost collection reward matches");
  eq(Config.collectionReward("Main"), 200, "web Main alias collection reward matches");
  eq(Config.collectionReward("Unknown"), 0, "web unknown mine collection reward matches");
  eq(Config.mineOres("Mine").map((ore) => ore.Id), ["Stone", "Copper", "Iron", "Gold", "Crystal"], "web main mine collection ores match");
  eq(Config.mineOres("Deep").map((ore) => ore.Id), ["Obsidian", "Ruby", "Diamond"], "web deep mine collection ores match");
  eq(Config.mineOres("Lava").map((ore) => ore.Id), ["Magma", "Prism"], "web lava mine collection ores match");
  eq(Config.mineOres("Frost").map((ore) => ore.Id), ["Sapphire", "StarStone"], "web frost mine collection ores match");
  eq(Config.mineCollectionDone({ Stone: true, Copper: true, Iron: true, Gold: true, Crystal: true }, "Mine"), true, "web full main collection counts as done");
  eq(Config.mineCollectionDone({ Stone: true, Copper: true, Iron: true, Gold: true }, "Mine"), false, "web partial main collection is not done");
  const clean = Core.sanitize({ Coins: 5, Discoveries: { Obsidian: true, Ruby: true, Diamond: true } });
  eq(clean.Coins, 5, "web sanitize pays no retroactive collection coins");
  eq(clean.CollectionRewards.Deep, true, "web sanitize marks full collections as rewarded");
  eq(clean.CollectionRewards.Mine, undefined, "web sanitize leaves incomplete collections open");
}

// --- mining combo (GameConfig/Main/Client vs web) ---
{
  luaRule(gameConfigLua, /function Config\.miningComboReward\(areaId\)/, "GameConfig.lua defines miningComboReward");
  luaRule(gameConfigLua, /AreaRewards = \{Mine = 10, Deep = 300, Lava = 1200, Frost = 5000\}/, "mining combo rewards scale by mine");
  luaRule(mainLua, /local function registerMiningCombo\(player, d, areaId, broken\)/, "Main.lua registers mining combo breaks");
  luaRule(mainLua, /if \(d\.Rebirths or 0\) < def\.MinRebirths then return nil end/, "mining combo unlocks after the first rebirth");
  luaRule(mainLua, /local hits = math\.floor\(count \/ def\.Step\) - math\.floor\(previous \/ def\.Step\)/, "mining combo pays only new milestones");
  luaRule(mainLua, /return tr\(d, "연속 채굴 %d콤보! \+%d 코인", "Mining combo %d! \+%d coins", count, reward\)/, "mining combo toast is localized");
  luaRule(mainLua, /local comboMsg = registerMiningCombo\(player, d, areaId, brokenBlocks\)/, "Main.lua registers combos after normal ore breaks");
  luaRule(mainLua, /Combo = \{\s*\n\s*Count = comboActive and \(combo\.Count or 0\) or 0,/, "state includes the mining combo");
  luaRule(clientLua, /local comboCount = type\(combo\) == "table" and math\.max\(0, math\.floor\(tonumber\(combo\.Count\) or 0\)\) or 0/, "Client reads the combo count from state");
  luaRule(clientLua, /local comboActive = comboCount > 0 and os\.time\(\) < \(tonumber\(combo\.EndsAt\) or 0\)/, "Client checks the combo end time");
  luaRule(clientLua, /setShownText\(bossLabel, pick\(\("연속 채굴 %d콤보"\):format\(comboCount\), \("Mining combo x%d"\):format\(comboCount\)\)\)/, "Client shows the mining combo");
  eq(Config.miningComboReward("Mine"), 10, "web main mine combo reward matches");
  eq(Config.miningComboReward("Main"), 10, "web Main alias combo reward matches");
  eq(Config.miningComboReward("Deep"), 300, "web deep combo reward matches");
  eq(Config.miningComboReward("Lava"), 1200, "web lava combo reward matches");
  eq(Config.miningComboReward("Frost"), 5000, "web frost combo reward matches");
  eq(Config.miningComboReward("Unknown"), 0, "web unknown mine combo reward matches");
  eq(JSON.stringify(newGame().game.getState().Combo), JSON.stringify({ Count: 0, EndsAt: 0 }), "web state starts without a combo");
}

// --- next boss ore HUD (GameConfig/Main/Client vs web) ---
{
  luaRule(gameConfigLua, /function Config\.nextBossRemaining\(charge\)/, "GameConfig.lua defines nextBossRemaining");
  luaRule(mainLua, /NextBoss = Config\.nextBossRemaining\(bossCharge\[player\]\)/, "state includes the next boss ore count");
  luaRule(clientLua, /setShownText\(bossLabel, pick\(\("다음 보스 광물까지 %d개"\):format\(remaining\), \("Next boss ore in %d ores"\):format\(remaining\)\)\)/, "Client shows the next boss ore count");
  luaRule(clientLua, /setShownText\(bossLabel, pick\("다음 광물: 보스 출현", "Next ore: boss appears"\)\)/, "Client shows the next ore boss text");
  eq(Config.nextBossRemaining(0), 20, "web next boss remaining at zero");
  eq(Config.nextBossRemaining(7), 13, "web next boss remaining after seven ores");
  eq(Config.nextBossRemaining(20), 0, "web next boss remaining at full charge");
  eq(Config.nextBossRemaining(26), 0, "web next boss remaining never goes negative");
  eq(Config.nextBossRemaining(-3), 20, "web next boss remaining ignores negative charge");
  eq(Config.nextBossRemaining(null), 20, "web next boss remaining handles missing charge");
  eq(newGame().game.getState().NextBoss, 20, "web state starts with a full next boss count");
}

// --- new mine unlock notice (GameConfig/Main vs web) ---
{
  luaRule(gameConfigLua, /function Config\.mineUnlockedAtRebirth\(rebirths\)/, "GameConfig.lua defines mineUnlockedAtRebirth");
  luaRule(mainLua, /local unlockedMine = Config\.mineUnlockedAtRebirth\(d\.Rebirths\)/, "Main.lua checks for a newly unlocked mine on rebirth");
  luaRule(mainLua, /새 광산 열림: %s! 로비의 입장 발판에서 들어가 보세요\./, "rebirth toast announces a new mine in Korean");
  luaRule(mainLua, /New mine open: %s! Enter it from the lobby gate pad\./, "rebirth toast announces a new mine in English");
  eq(Config.mineUnlockedAtRebirth(0), null, "web no mine unlocks at rebirth zero");
  eq(Config.mineUnlockedAtRebirth(-1), null, "web no mine unlocks at negative rebirths");
  eq(Config.mineUnlockedAtRebirth(1).Id, "Deep", "web deep mine unlocks at rebirth one");
  eq(Config.mineUnlockedAtRebirth(2), null, "web no mine unlocks at rebirth two");
  eq(Config.mineUnlockedAtRebirth(3).Id, "Lava", "web lava mine unlocks at rebirth three");
  eq(Config.mineUnlockedAtRebirth(4), null, "web no mine unlocks at rebirth four");
  eq(Config.mineUnlockedAtRebirth(5).Id, "Frost", "web frost mine unlocks at rebirth five");
  eq(Config.mineUnlockedAtRebirth(6), null, "web no mine unlocks after rebirth five");
  const unlockGame = newGame();
  unlockGame.data.PickaxePower = 8;
  unlockGame.data.Coins = Config.rebirthCost(0);
  check(unlockGame.game.rebirth(), "web first rebirth succeeds for the unlock notice");
  check(lastMsg(unlockGame.messages).split("\n").includes("새 광산 열림: 심층 광산! 로비의 입장 발판에서 들어가 보세요."), "web first rebirth announces the deep mine");
}

// --- collection source mine hints (GameConfig/Client vs web) ---
{
  luaRule(gameConfigLua, /function Config\.oreMineArea\(oreId\)/, "GameConfig.lua defines oreMineArea");
  luaRule(clientLua, /local sourceArea = Config\.oreMineArea\(ore\.Id\)/, "Client looks up the source mine for an unfound ore");
  luaRule(clientLua, /setShownText\(row\.Record, sourceArea and Config\.textFor\(sourceArea, "Title", language\) or ""\)/, "Client shows the source mine for an unfound ore");
  luaRule(clientLua, /setShown\(row\.Record, "TextColor3", MUTED\)/, "unfound collection source hint is muted");
  check(webUi.includes("Config.oreMineArea(ore.Id)"), "web UI looks up the source mine for an unfound ore");
  check(webUi.includes("recordEl.style.color = found ? COLORS.accent : COLORS.muted;"), "web collection source hint is muted and found records are highlighted");
  for (const id of ["Stone", "Copper", "Iron", "Gold", "Crystal"]) eq(Config.oreMineArea(id).Id, "Mine", "web " + id + " comes from the main mine");
  for (const id of ["Obsidian", "Ruby", "Diamond"]) eq(Config.oreMineArea(id).Id, "Deep", "web " + id + " comes from the deep mine");
  for (const id of ["Magma", "Prism"]) eq(Config.oreMineArea(id).Id, "Lava", "web " + id + " comes from the lava mine");
  for (const id of ["Sapphire", "StarStone"]) eq(Config.oreMineArea(id).Id, "Frost", "web " + id + " comes from the frost mine");
  eq(Config.oreMineArea("BossCore"), null, "web boss core has no collection source mine");
  eq(Config.oreMineArea("Nope"), null, "web unknown ore has no source mine");
}

// --- lobby next mine hint (GameConfig/Client vs web) ---
{
  luaRule(gameConfigLua, /function Config\.nextLockedMine\(rebirths\)/, "GameConfig.lua defines nextLockedMine");
  luaRule(clientLua, /local nextMine = Config\.nextLockedMine\(rebirths\)/, "Client looks up the next locked mine in the lobby");
  luaRule(clientLua, /nextText = pick\("모든 광산 입장 가능", "All mines open"\)/, "Client lobby hint covers every mine being open");
  check(webUi.includes("Config.nextLockedMine(luaOr(state.Rebirths, 0))"), "web UI looks up the next locked mine in the lobby");
  check(webUi.includes('pickLang(lang, "모든 광산 입장 가능", "All mines open")'), "web lobby hint covers every mine being open");
  eq(Config.nextLockedMine(0).Id, "Deep", "web next locked mine at rebirth zero");
  eq(Config.nextLockedMine(1).Id, "Lava", "web next locked mine at rebirth one");
  eq(Config.nextLockedMine(2).Id, "Lava", "web next locked mine at rebirth two");
  eq(Config.nextLockedMine(3).Id, "Frost", "web next locked mine at rebirth three");
  eq(Config.nextLockedMine(4).Id, "Frost", "web next locked mine at rebirth four");
  eq(Config.nextLockedMine(5), null, "web all mines open at rebirth five");
  eq(Config.nextLockedMine(6), null, "web all mines open after rebirth five");
  eq(Config.nextLockedMine(-1).Id, "Deep", "web negative rebirths still need the deep mine");
}

console.log("PARITY TESTS PASSED: " + passed);
