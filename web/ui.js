/* Deep Mine web preview UI.
 * Draws the same HUD panels, popups, toasts and tutorial as src/Client.lua and
 * connects them to web/core.js.
 */
(function () {
  "use strict";

  const Config = window.DeepMineConfig;
  const Core = window.DeepMineCore;
  const World3D = window.DeepMineWorld;
  const SaveCode = window.DeepMineSaveCode;
  const SAVE_KEY = "DeepMine_WebPreview_V1";
  const DEFAULTS = Config.defaultData();

  const COLORS = {
    panelBg: "#141a26",
    panelRow: "rgba(36,45,61,0.65)",
    accent: "#ffc656",
    text: "#eef3fa",
    muted: "#98a6bc",
    gold: "#ffd666",
    violet: "#bc92ff",
    green: "#5ce0a2",
  };
  const MENU_TOP = "#3a4c64";
  const MENU_BOTTOM = "#1e2a3c";
  const COMPACT_THRESHOLD = 980;

  const SHOP_ABILITY_START_Y = 52 + Config.REBIRTH_SHOP.length * 46 + 22;
  const SHOP_PANEL_HEIGHT = SHOP_ABILITY_START_Y + Config.ABILITIES.length * 38 + 6;
  const ACHIEVEMENTS_RANK_ROW_HEIGHT = 46;
  const ACHIEVEMENTS_BOSS_ROW_HEIGHT = 46;
  const ACHIEVEMENTS_PANEL_HEIGHT = 40 + ACHIEVEMENTS_RANK_ROW_HEIGHT + ACHIEVEMENTS_BOSS_ROW_HEIGHT + Config.ACHIEVEMENTS.length * 46 + 6;
  const COLLECTION_PANEL_WIDTH = 420;
  const COLLECTION_PANEL_HEIGHT = 52 + Math.ceil(Config.ORES.length / 2) * 44 + 24;
  let MINE_GOAL_TOTAL = 0;
  for (const info of Config.MINE_GOAL_AREAS) MINE_GOAL_TOTAL += (Config.MINE_GOALS[info.Id] || []).length;
  const MINE_GOAL_ROW_HEIGHT = 60;
  const MINE_GOALS_PANEL_HEIGHT = 40 + MINE_GOAL_TOTAL * MINE_GOAL_ROW_HEIGHT + 10;
  const DAILY_GOALS_PANEL_HEIGHT = 40 + Config.DAILY_GOALS.length * 58 + 24 + Config.WEEKLY_GOALS.length * 58 + 26;
  const HUD_REQUIRED_WIDTH = 524;
  const HUD_REQUIRED_HEIGHT = 16 + Math.max(SHOP_PANEL_HEIGHT, ACHIEVEMENTS_PANEL_HEIGHT, COLLECTION_PANEL_HEIGHT, MINE_GOALS_PANEL_HEIGHT, DAILY_GOALS_PANEL_HEIGHT);

  function $(sel, parent) { return (parent || document).querySelector(sel); }
  function $all(sel, parent) { return Array.prototype.slice.call((parent || document).querySelectorAll(sel)); }

  function formatNumber(value) {
    const n = Math.floor(Number(value) || 0);
    return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ",");
  }

  function clamp(v, lo, hi) { return Math.min(hi, Math.max(lo, v)); }
  function hudScaleFor(w, h) {
    return clamp(Math.min((w - 8) / HUD_REQUIRED_WIDTH, (h - 8) / HUD_REQUIRED_HEIGHT), 0.58, 1);
  }
  function luaOr(value, fallback) { return value == null || value === false ? fallback : value; }

  function langCode(lang) { return lang === "en" ? "en" : "ko"; }
  function pickLang(lang, ko, en) { return langCode(lang) === "en" ? en : ko; }
  function entryText(entry, field, lang) {
    const code = langCode(lang);
    if (Config.textFor) return Config.textFor(entry, field, code);
    return code === "en" && entry[field + "En"] != null ? entry[field + "En"] : entry[field];
  }

  const LABELS = {
    title: "DEEP MINE",
    bag: "광물 가방",
    close: "닫기",
    skip: "건너뛰기",
    hideGuide: "숨기기",
    shop: "환생 상점",
    achievements: "업적",
    mineGoals: "광산 목표",
    dailyGoals: "일일 · 주간 목표",
    collection: "광물 도감",
    settings: "설정",
    emptyBag: "비어 있음",
    totalLabel: "판매 합계",
    collapse: "접기",
    expand: "펼치기",
    collectionButton: "도감",
    settingsButton: "설정",
    inventoryButton: "인벤토리",
    inventory: "아이템 인벤토리",
    inventoryHint: "슬롯을 먼저 선택한 뒤 도구를 누르세요",
    inventoryEmpty: "추가 아이템이 없습니다",
    menuOpen: "메뉴 열기",
    menuClose: "메뉴 닫기",
    menu: {
      daily: "일일 보상", shop: "환생 상점", achievements: "업적",
      mineGoals: "광산 목표", dailyGoals: "일일 목표", guide: "길잡이",
    },
    noneQuest: { step: "안내 목표", text: "모든 목표 완료!", hint: "이제 자유롭게 플레이하세요." },
  };
  const LABELS_EN = {
    title: "DEEP MINE",
    bag: "Ore Bag",
    close: "Close",
    skip: "Skip",
    hideGuide: "Hide",
    shop: "Rebirth Shop",
    achievements: "Achievements",
    mineGoals: "Mine Goals",
    dailyGoals: "Daily & Weekly Goals",
    collection: "Ore Collection",
    settings: "Settings",
    emptyBag: "Empty",
    totalLabel: "Total value",
    collapse: "Hide",
    expand: "Show",
    collectionButton: "Ore Book",
    settingsButton: "Settings",
    inventoryButton: "Inventory",
    inventory: "Item Inventory",
    inventoryHint: "Select a slot, then choose a tool",
    inventoryEmpty: "No extra items",
    menuOpen: "Open Menu",
    menuClose: "Close Menu",
    menu: {
      daily: "Daily Reward", shop: "Rebirth Shop", achievements: "Achievements",
      mineGoals: "Mine Goals", dailyGoals: "Daily Goals", guide: "Guide",
    },
    noneQuest: { step: "Guide", text: "All goals complete!", hint: "Play freely now." },
  };
  // Pure HUD text helpers. They mirror src/Client.lua so tests can compare
  // every label and displayed value without a browser DOM.
  // Every helper takes an optional language ("ko" default, or "en").
  const HudText = {
    formatNumber: formatNumber,
    hudScaleFor: hudScaleFor,
    colors: COLORS,
    welcome: "DEEP MINE에 오신 것을 환영합니다! 빛 기둥을 따라가 광물을 채굴해 보세요.",
    welcomeFor: function (lang) {
      return pickLang(lang, HudText.welcome, "Welcome to DEEP MINE! Follow the light beam and mine some ores.");
    },
    toastTimes: { fadeMs: 2700, hideMs: 3150 },
    feedbackTimes: { hideMs: 1800 },
    labels: LABELS,
    labelsFor: function (lang) { return langCode(lang) === "en" ? LABELS_EN : LABELS; },
    count: function (done, total) { return done + " / " + total; },
    initialHud: function (lang) {
      const firstQuest = Config.QUESTS[0];
      const status = HudText.status({}, lang);
      return {
        questStep: pickLang(lang, "목표 1 / ", "Quest 1 / ") + Config.QUESTS.length,
        coins: status.coins,
        bag: pickLang(lang, "가방 0 / ", "Bag 0 / ") + DEFAULTS.BagCapacity,
        bagNext: HudText.bag.progress({}, lang).nextText,
        power: status.power,
        rebirth: status.rebirth,
        pickaxe: status.pickaxe,
        area: status.area,
        areaOres: status.areaOres,
        nextArea: status.nextArea,
        boss: status.boss,
        questText: entryText(firstQuest, "Text", lang),
        questReward: pickLang(lang, "보상 ", "+") + firstQuest.Reward + pickLang(lang, " 코인", " coins"),
        questHint: entryText(firstQuest, "Hint", lang),
        shopCoins: HudText.shop.coins(DEFAULTS.RebirthCoins, lang),
        shopHint: HudText.shop.hint({}, lang),
        sound: HudText.settings.sound(DEFAULTS.SoundMuted, lang),
        effects: HudText.settings.effects(DEFAULTS.EffectsReduced, lang),
        language: HudText.settings.language(lang),
        bagTotal: HudText.bag.total(0, lang),
        counts: {
          achievements: HudText.count(0, Config.ACHIEVEMENTS.length),
          mineGoals: HudText.count(0, MINE_GOAL_TOTAL),
          dailyGoals: HudText.count(0, Config.DAILY_GOALS.length),
          collection: HudText.count(0, Config.ORES.length),
        },
      };
    },
    pickaxeInfo: function (state, lang) {
      state = state || {};
      const tiers = Config.PICKAXE_TIERS;
      const power = luaOr(state.Power, DEFAULTS.PickaxePower);
      let index = 0;
      for (let i = 0; i < tiers.length; i++) if (power >= tiers[i].Power) index = i;
      const name = entryText(tiers[index], "Name", lang);
      if (langCode(lang) === "en") return name + " · Lv " + (index + 1) + "/" + tiers.length;
      return name + " · " + (index + 1) + "/" + tiers.length + "단계";
    },
    areaInfo: function (state, lang) {
      state = state || {};
      const areaId = state.Area || "Lobby";
      let area = null;
      let areaIndex = -1;
      for (let i = 0; i < Config.MINE_AREAS.length; i++) {
        if (Config.MINE_AREAS[i].Id === areaId) { area = Config.MINE_AREAS[i]; areaIndex = i; break; }
      }
      if (!area) {
        // 로비에서는 광물 대신 입장 안내와 아직 안 열린 다음 광산 조건을 보여 준다.
        const nextMine = Config.nextLockedMine(luaOr(state.Rebirths, 0));
        let nextText;
        if (nextMine) {
          const nextName = entryText(nextMine, "Title", lang);
          nextText = langCode(lang) === "en"
            ? "Next: " + nextName + " (Rebirth " + nextMine.Required + " required)"
            : "다음: " + nextName + " (환생 " + nextMine.Required + "회 필요)";
        } else {
          nextText = pickLang(lang, "모든 광산 입장 가능", "All mines open");
        }
        return {
          area: pickLang(lang, "위치: 로비", "Location: Lobby"),
          ores: pickLang(lang, "광산 입장 발판으로 이동하세요", "Use a mine gate pad to enter"),
          nextArea: nextText,
        };
      }
      const names = [];
      for (const ore of Config.ORES) {
        if (ore.Depth >= area.MinDepth && ore.Depth <= area.MaxDepth) names.push(entryText(ore, "Name", lang));
      }
      const title = entryText(area, "Title", lang);
      const nextArea = Config.MINE_AREAS[areaIndex + 1];
      let nextText;
      if (!nextArea) {
        nextText = pickLang(lang, "최종 구역입니다", "Final area");
      } else {
        const nextName = entryText(nextArea, "Title", lang);
        const rebirths = luaOr(state.Rebirths, 0);
        if (rebirths >= nextArea.Required) {
          nextText = langCode(lang) === "en" ? "Next: " + nextName + " (open)" : "다음: " + nextName + " (입장 가능)";
        } else {
          nextText = langCode(lang) === "en" ? "Next: " + nextName + " (Rebirth " + nextArea.Required + " required)" : "다음: " + nextName + " (환생 " + nextArea.Required + "회 필요)";
        }
      }
      return {
        area: pickLang(lang, "위치: ", "Location: ") + title,
        ores: pickLang(lang, "광물: ", "Ores: ") + names.join(", "),
        nextArea: nextText,
      };
    },
    boss: function (state, lang, now) {
      state = state || {};
      const clock = Number.isFinite(Number(now)) ? Number(now) : Date.now() / 1000;
      const boss = state.Boss;
      if (!boss) {
        const combo = state.Combo;
        const count = combo ? Math.max(0, Math.floor(Number(combo.Count) || 0)) : 0;
        if (count > 0 && clock < Number(combo.EndsAt || 0)) {
          return pickLang(lang, "연속 채굴 " + count + "콤보", "Mining combo x" + count);
        }
        // 다음 보스 광물까지 남은 광물 수를 보여 준다.
        if (typeof state.Area === "string" && state.Area !== "Lobby" && typeof state.NextBoss === "number") {
          const remaining = Math.max(0, Math.floor(state.NextBoss));
          if (remaining > 0) {
            return pickLang(lang, "다음 보스 광물까지 " + remaining + "개", "Next boss ore in " + remaining + " ores");
          }
          return pickLang(lang, "다음 광물: 보스 출현", "Next ore: boss appears");
        }
        return "";
      }
      const remaining = Math.max(0, Math.floor((Number(boss.EndsAt) || 0) - clock));
      const name = entryText(Config.BOSS_ORE, "Name", lang);
      const health = Math.floor(Number(boss.Health) || 0);
      const maxHealth = Math.floor(Number(boss.MaxHealth) || 0);
      if (langCode(lang) === "en") return "Boss: " + name + " " + remaining + "s " + health + "/" + maxHealth;
      return "보스: " + name + " " + remaining + "초 " + health + "/" + maxHealth;
    },
    status: function (state, lang) {
      state = state || {};
      const mult = luaOr(state.Multiplier, 1 + luaOr(state.Rebirths, 0) * Config.REBIRTH_VALUE_BONUS);
      const bonus = Math.floor((mult - 1) * 100 + 0.5);
      const area = HudText.areaInfo(state, lang);
      return {
        coins: pickLang(lang, "코인 ", "Coins ") + formatNumber(luaOr(state.Coins, 0)),
        bag: pickLang(lang, "가방 ", "Bag ") + Math.floor(luaOr(state.Used, 0)) + " / " + Math.floor(luaOr(state.Capacity, 0)),
        power: pickLang(lang, "곡괭이 공격력 ", "Pickaxe power ") + Math.floor(luaOr(state.Power, 1)),
        rebirth: pickLang(lang, "환생 ", "Rebirth ") + Math.floor(luaOr(state.Rebirths, 0)) + pickLang(lang, "회 · 광물 가치 +", " · Ore value +") + bonus + "%",
        pickaxe: HudText.pickaxeInfo(state, lang),
        area: area.area,
        areaOres: area.ores,
        nextArea: area.nextArea,
        boss: HudText.boss(state, lang),
      };
    },
    quest: function (quest, state, lang) {
      if (typeof state === "string") { lang = state; state = null; }
      const L = HudText.labelsFor(lang);
      if (!quest) {
        return {
          step: L.noneQuest.step, text: L.noneQuest.text, reward: "",
          hint: L.noneQuest.hint, fill: 1, done: true,
        };
      }
      let hint = quest.Hint;
      if (quest.Id === "Pickaxe" && quest.Repeat === true && state) {
        const power = Math.floor(Number(luaOr(state.Power, 0)) || 0);
        const capacity = Math.floor(Number(luaOr(state.Capacity, 0)) || 0);
        if (power >= Config.maxPickaxePower() && capacity >= Config.maxBagCapacity()) {
          hint = pickLang(lang, "둘 다 최고 단계 · 환생 후 다시 강화", "Both maxed · Rebirth to upgrade");
        }
      } else if (quest.Id === "Rebirth") {
        const rebirths = Math.max(0, Math.floor(Number(luaOr(state && state.Rebirths, 0)) || 0));
        const coins = Math.max(0, Math.floor(Number(luaOr(state && state.Coins, 0)) || 0));
        const power = Math.floor(Number(luaOr(state && state.Power, DEFAULTS.PickaxePower)) || DEFAULTS.PickaxePower);
        const cost = Config.rebirthCost(rebirths);
        if (coins < cost) {
          const remaining = formatNumber(cost - coins);
          hint = pickLang(lang, "환생까지 " + remaining + " 코인 남음", remaining + " coins to rebirth");
        } else {
          const minTier = Config.rebirthMinTier(rebirths);
          if (power < Config.pickaxeTierPower(minTier)) {
            hint = pickLang(lang, "곡괭이를 " + minTier + "단계까지 강화하세요", "Upgrade your pickaxe to tier " + minTier);
          }
        }
      }
      return {
        step: quest.Label || pickLang(lang, "목표 ", "Quest ") + quest.Step + " / " + quest.Total,
        text: quest.Text,
        reward: pickLang(lang, "보상 ", "+") + quest.Reward + pickLang(lang, " 코인", " coins"),
        hint: hint,
        fill: clamp(quest.Progress / quest.Count, 0, 1),
        done: false,
      };
    },
    poorCoins: function (cost, coins, lang) {
      if (langCode(lang) === "en") return "Not enough coins. Need " + formatNumber(cost) + " / have " + formatNumber(coins);
      return "코인이 부족합니다. 필요 " + formatNumber(cost) + " / 보유 " + formatNumber(coins);
    },
    bag: {
      count: function (n) { return "×" + n; },
      value: function (value, lang) { return formatNumber(value) + pickLang(lang, " 코인", " coins"); },
      total: function (total, lang) { return formatNumber(luaOr(total, 0)) + pickLang(lang, " 코인", " coins"); },
      toggle: function (collapsed, lang) {
        const L = HudText.labelsFor(lang);
        return collapsed ? L.expand : L.collapse;
      },
      layout: function (shown, collapsed) {
        const rowsHeight = Math.max(shown, 1) * 20;
        const totalY = 62 + rowsHeight + 2;
        const expandedHeight = totalY + 28;
        return {
          rowsHeight: rowsHeight,
          totalY: totalY,
          expandedHeight: expandedHeight,
          height: collapsed ? 86 : expandedHeight,
        };
      },
      progress: function (state, lang) {
        const used = Math.max(0, Math.floor(Number(luaOr(state && state.Used, 0)) || 0));
        const capacity = Math.max(1, Math.floor(Number(luaOr(state && state.Capacity, DEFAULTS.BagCapacity)) || DEFAULTS.BagCapacity));
        const full = used >= capacity;
        let next = null;
        for (const upgrade of Config.BAG_UPGRADES) {
          if (upgrade.Capacity > capacity) { next = upgrade; break; }
        }
        let nextText;
        if (full) nextText = pickLang(lang, "가득 참! 판매소로", "Full! Sell at pad");
        else if (next) nextText = pickLang(lang, "다음 " + next.Capacity + "칸 · " + formatNumber(next.Cost) + " 코인", "Next " + next.Capacity + " · " + formatNumber(next.Cost) + " coins");
        else nextText = pickLang(lang, "최대 용량", "Max capacity");
        return {
          text: pickLang(lang, "가방 ", "Bag ") + used + " / " + capacity,
          nextText: nextText,
          fill: clamp(used / capacity, 0, 1),
          full: full,
          maxed: next === null,
          nextCapacity: next ? next.Capacity : 0,
          nextCost: next ? next.Cost : 0,
        };
      },
    },
    shop: {
      hint: function (state, lang) {
        const shop = state && state.Shop ? state.Shop : {};
        const reward = Config.nextRebirthReward(state && state.Rebirths, shop.RebirthGain);
        return pickLang(lang, "다음 환생: 환생 코인 +" + reward + "개", "Next: +" + reward + " Rebirth coins");
      },
      coins: function (coins, lang) {
        return pickLang(lang, "환생 코인 ", "Rebirth coins ") + formatNumber(luaOr(coins, 0));
      },
      row: function (item, state, lang) {
        const en = langCode(lang) === "en";
        const coins = Math.floor(luaOr(state && state.RebirthCoins, 0));
        const rawLevel = luaOr(state && state.Shop && state.Shop[item.Id], 0);
        const level = clamp(Math.floor(Number(rawLevel) || 0), 0, item.MaxLevel);
        const row = {
          level: HudText.count(level, item.MaxLevel),
          effect: Config.shopEffectText(item.Id, Math.max(level, 1), lang),
          buy: "",
          disabled: false,
        };
        if (level >= item.MaxLevel) {
          row.buy = en ? "MAX" : "최고 단계";
          row.disabled = true;
        } else {
          const cost = Config.shopCost(item, level);
          row.buy = formatNumber(cost) + pickLang(lang, " 환생 코인", " Rebirth coins");
          row.disabled = coins < cost;
        }
        return row;
      },
    },
    minerRank: {
      caption: function (lang) {
        return pickLang(lang, "광부 등급", "Miner Rank");
      },
      row: function (rankIndex, mined, lang) {
        const ranks = Config.MINER_RANKS;
        const index = clamp(Math.floor(Number(luaOr(rankIndex, 1)) || 1), 1, ranks.length);
        const rank = ranks[index - 1] || ranks[0];
        const nextRank = ranks[index];
        const name = entryText(rank, "Name", lang);
        if (!nextRank) {
          return { name: name, reward: "", progress: pickLang(lang, "최고 등급", "Max rank"), maxed: true };
        }
        const progress = clamp(Math.floor(Number(luaOr(mined, 0)) || 0), 0, nextRank.Mined);
        return {
          name: name,
          reward: pickLang(lang, "다음 +" + nextRank.Reward + " 코인", "Next +" + nextRank.Reward + " coins"),
          progress: progress + " / " + nextRank.Mined,
          maxed: false,
        };
      },
    },
    bossMilestone: {
      caption: function (lang) {
        return pickLang(lang, "보스 누적 보상", "Boss Milestones");
      },
      row: function (kills, lang) {
        const count = Math.max(0, Math.floor(Number(luaOr(kills, 0)) || 0));
        const next = Config.nextBossMilestone(count);
        const countText = pickLang(lang, "누적 " + count + "번 격파", count === 1 ? "1 defeat" : count + " defeats");
        if (!next) {
          return { count: countText, reward: "", progress: pickLang(lang, "모두 달성", "All done"), maxed: true };
        }
        return {
          count: countText,
          reward: pickLang(lang, "다음 +" + next.Reward + " 코인", "Next +" + next.Reward + " coins"),
          progress: Math.min(count, next.Kills) + " / " + next.Kills,
          maxed: false,
        };
      },
    },
    achievement: {
      reward: function (reward, lang) {
        return pickLang(lang, "+" + reward + " 코인", "+" + reward + " coins");
      },
      progress: function (achievement, unlocked, data, lang) {
        if (unlocked) return { text: pickLang(lang, "완료", "Done"), done: true };
        const progress = clamp(Math.floor(Config.achievementProgress(data, achievement)), 0, achievement.Goal);
        return { text: progress + " / " + achievement.Goal, done: false };
      },
    },
    mineGoal: {
      name: function (info, stage, lang) {
        const title = entryText(info, "Title", lang);
        return langCode(lang) === "en" ? title + " · Stage " + stage : title + " · " + stage + "단계";
      },
      row: function (info, goal, saved, rebirths, lang, previousDone) {
        const en = langCode(lang) === "en";
        const progress = clamp(Math.floor(Number(luaOr(saved, 0)) || 0), 0, goal.Count);
        const result = { done: progress >= goal.Count, fill: 0, text: "", state: "progress" };
        if (rebirths < info.Required) {
          result.text = en ? "Rebirth " + info.Required + "+" : "환생 " + info.Required + "회 후";
          result.state = "locked";
        } else if (previousDone === false) {
          result.text = en ? "After stage 1" : "1단계 완료 후";
          result.state = "locked";
        } else if (result.done) {
          result.text = en ? "Done" : "완료";
          result.fill = 1;
          result.state = "done";
        } else {
          result.text = progress + " / " + goal.Count;
          result.fill = clamp(progress / goal.Count, 0, 1);
        }
        return result;
      },
    },
    dailyGoal: {
      row: function (goal, saved, lang, lockedRequired, upgradeMaxed) {
        const progress = clamp(Math.floor(Number(luaOr(saved, 0)) || 0), 0, goal.Count);
        if (progress >= goal.Count) return { text: pickLang(lang, "완료", "Done"), fill: 1, done: true };
        if (lockedRequired != null && goal.AreaGoal && lockedRequired > 0) {
          return {
            text: pickLang(lang, "환생 " + lockedRequired + "회 후", "Rebirth " + lockedRequired + "+"),
            fill: 0, done: false,
          };
        }
        if (upgradeMaxed === true && goal.Id === "DailyUpgrade") {
          return { text: pickLang(lang, "환생 후 강화 가능", "Rebirth to upgrade"), fill: 0, done: false };
        }
        return {
          text: pickLang(lang, "진행 ", "Progress ") + progress + " / " + goal.Count,
          fill: clamp(progress / goal.Count, 0, 1), done: false,
        };
      },
    },
    weeklyGoal: {
      header: function (lang) { return pickLang(lang, "주간 목표 · 월요일 초기화", "Weekly Goals · Resets Monday"); },
      bonus: function (goalCount, coins, lang) {
        return pickLang(lang, goalCount + "개 완료 보너스: 환생 코인 +" + coins + "개", "All " + goalCount + " done: +" + coins + " Rebirth " + (coins === 1 ? "coin" : "coins"));
      },
      claimed: function (lang) { return pickLang(lang, "이번 주 완주 보너스 받음", "Weekly bonus claimed this week"); },
      row: function (goal, saved, lang) {
        const progress = clamp(Math.floor(Number(luaOr(saved, 0)) || 0), 0, goal.Count);
        if (progress >= goal.Count) return { text: pickLang(lang, "완료", "Done"), fill: 1, done: true };
        return {
          text: pickLang(lang, "진행 ", "Progress ") + progress + " / " + goal.Count,
          fill: clamp(progress / goal.Count, 0, 1), done: false,
        };
      },
    },
    collection: {
      reward: function (reward, lang) {
        return pickLang(lang, "첫 발견 +", "First find +") + luaOr(reward, 0) + pickLang(lang, " 코인", " coins");
      },
      status: function (found, lang) {
        return langCode(lang) === "en" ? (found ? "Found" : "Not found") : (found ? "발견" : "미발견");
      },
      record: function (area, lang) {
        return area ? entryText(area, "Title", lang) : "";
      },
      bonus: function (rewards, lang) {
        const parts = Config.MINE_AREAS.map(function (area) {
          const title = entryText(area, "Short", lang);
          if (rewards && rewards[area.Id]) return title + " ✓";
          return title + " " + (Config.COLLECTION_REWARDS[area.Id] || 0);
        });
        return pickLang(lang, "광산 도감 완성 보상: ", "Collection bonus: ") + parts.join(" · ");
      },
    },
    settings: {
      sound: function (muted, lang) {
        return pickLang(lang, muted ? "소리: 꺼짐" : "소리: 켜짐", muted ? "Sound: Off" : "Sound: On");
      },
      effects: function (reduced, lang) {
        return pickLang(lang, reduced ? "효과: 줄이기" : "효과: 보통", reduced ? "Effects: Reduced" : "Effects: Normal");
      },
      language: function (lang) {
        return pickLang(lang, "언어: 한국어 → English", "Language: English → 한국어");
      },
      soundToast: function (muted, lang) {
        return pickLang(lang, muted ? "소리를 껐습니다." : "소리를 켰습니다.", muted ? "Sound off." : "Sound on.");
      },
      effectsToast: function (reduced, lang) {
        return pickLang(lang, reduced ? "화면 효과를 줄였습니다." : "화면 효과를 보통으로 되돌렸습니다.", reduced ? "Effects reduced." : "Effects set to normal.");
      },
      languageToast: function (lang) {
        return pickLang(lang, "언어를 한국어로 바꿨습니다.", "Language set to English.");
      },
    },
    guideAvailable: function (state) {
      return !!(state && typeof state.TutorialStep === "number" && state.TutorialStep < 0
        && state.Quest && typeof state.Quest.Text === "string");
    },
    tutorial: function (state, lang, guideOpen) {
      state = state || {};
      const step = state.TutorialStep;
      const activeTutorial = typeof step === "number" && step >= 0;
      const quest = state.Quest;
      const hasQuest = !!quest && typeof quest.Text === "string";
      if (!activeTutorial && (!guideOpen || !hasQuest)) return null;
      const en = langCode(lang) === "en";
      const guideQuest = activeTutorial ? Config.QUESTS[step] : null;
      let taskText;
      if (guideQuest) taskText = entryText(guideQuest, "Text", lang);
      else if (hasQuest) taskText = quest.Text;
      else taskText = en ? "Play freely" : "자유롭게 플레이하세요";
      let text = (en ? "To do: " : "지금 할 일: ") + taskText;
      const allowProgress = activeTutorial ? !!(quest && quest.Repeat !== true) : true;
      const count = quest && allowProgress ? Number(quest.Count) : NaN;
      if (count > 1) {
        const total = Math.floor(count);
        const progress = clamp(Math.floor(Number(quest.Progress) || 0), 0, total);
        text += " (" + progress + "/" + total + ")";
      }
      return text;
    },
    feedbackSnapshot: function (state) {
      state = state || {};
      const stats = state.Stats || {};
      return {
        Sold: Math.max(0, Math.floor(Number(luaOr(stats.Sold, 0)) || 0)),
        Power: Math.floor(Number(luaOr(state.Power, 1)) || 0),
        Capacity: Math.floor(Number(luaOr(state.Capacity, 0)) || 0),
        Rebirths: Math.floor(Number(luaOr(state.Rebirths, 0)) || 0),
      };
    },
    ability: {
      title: function (lang) { return pickLang(lang, "특수 능력", "Special Ability"); },
      hint: function (lang) { return pickLang(lang, "첫 환생 후 선택", "Choose after first rebirth"); },
      row: function (ability, state, lang) {
        const rebirths = Math.floor(Number(luaOr(state && state.Rebirths, 0)) || 0);
        const unlocked = Config.abilityUnlocked(rebirths, ability.Id);
        const selected = unlocked && luaOr(state && state.SpecialAbility, "") === ability.Id;
        let button;
        if (!unlocked) button = pickLang(lang, "잠금", "Locked");
        else if (selected) button = pickLang(lang, "선택됨", "Selected");
        else button = pickLang(lang, "선택", "Choose");
        return {
          name: entryText(ability, "Name", lang),
          desc: entryText(ability, "Desc", lang),
          button: button, unlocked: unlocked, selected: selected, disabled: !unlocked || selected,
        };
      },
    },
    rebirth: {
      preview: function (preview, state, lang) {
        preview = preview || {};
        const mine = Config.mineAreaById(preview.RequiredMine);
        const mineTitle = mine ? entryText(mine, "Title", lang) : String(luaOr(preview.RequiredMine, ""));
        const prevRebirths = Math.max(0, Math.floor(Number(luaOr(preview.NextRebirths, 1)) || 1) - 1);
        const capacity = Math.max(1, Math.floor(Number(luaOr(state && state.Capacity, DEFAULTS.BagCapacity)) || DEFAULTS.BagCapacity));
        const lines = [
          pickLang(lang, "환생 " + prevRebirths + "회차 → " + preview.NextRebirths + "회차", "Rebirth " + prevRebirths + " → " + preview.NextRebirths),
          pickLang(lang, "광물 가치 +" + preview.ValueBonusBefore + "% → +" + preview.ValueBonusAfter + "%", "Ore value +" + preview.ValueBonusBefore + "% → +" + preview.ValueBonusAfter + "%"),
          pickLang(lang, "환생 코인 +" + preview.CoinReward, "Rebirth coins +" + preview.CoinReward),
          "",
          pickLang(lang, "초기화", "Reset"),
          pickLang(lang, "· 코인 " + formatNumber(preview.Coins) + " → 0", "· Coins " + formatNumber(preview.Coins) + " → 0"),
          pickLang(lang, "· 가방 " + capacity + "칸 → " + preview.ResetBagCapacity + "칸 · 광물 " + preview.OresCleared + "개 제거", "· Bag " + capacity + " → " + preview.ResetBagCapacity + " · " + preview.OresCleared + " ores removed"),
          pickLang(lang, "· 곡괭이 " + preview.CurrentTier + "단계 → " + preview.NextStartingTier + "단계", "· Pickaxe tier " + preview.CurrentTier + " → " + preview.NextStartingTier),
          "",
          pickLang(lang, "유지", "Kept"),
          pickLang(lang, "· 환생 상점 · 특수 능력 · 도감 · 업적", "· Shop · Special ability · Collection · Achievements"),
        ];
        let requirement;
        if (preview.Ready) {
          requirement = pickLang(lang, "준비 완료 · " + mineTitle + " 기준 곡괭이 " + preview.RequiredTier + "단계", "Ready · Tier " + preview.RequiredTier + " for " + mineTitle);
        } else {
          const missing = [];
          if (!preview.TierMet) {
            missing.push(pickLang(lang, "곡괭이 " + preview.RequiredTier + "단계 필요 (현재 " + preview.CurrentTier + "단계)", "Pickaxe tier " + preview.RequiredTier + " required (current tier " + preview.CurrentTier + ")"));
          }
          if (!preview.CostMet) {
            missing.push(pickLang(lang, "코인 " + formatNumber(Math.max(0, preview.Cost - preview.Coins)) + " 부족", "Need " + formatNumber(Math.max(0, preview.Cost - preview.Coins)) + " more coins"));
          }
          requirement = missing.join(" · ");
        }
        return {
          title: pickLang(lang, "환생 미리보기", "Rebirth Preview"),
          text: lines.join("\n"),
          requirement: requirement,
          ready: preview.Ready === true,
          confirm: pickLang(lang, "환생하기", "Rebirth"),
        };
      },
    },
    feedback: function (prev, state, lang) {
      if (!prev || !state) return null;
      const stats = state.Stats || {};
      const sold = Math.floor(Number(luaOr(stats.Sold, 0)) || 0);
      const power = Math.floor(Number(luaOr(state.Power, 1)) || 0);
      const capacity = Math.floor(Number(luaOr(state.Capacity, 0)) || 0);
      const rebirths = Math.floor(Number(luaOr(state.Rebirths, 0)) || 0);
      const prevRebirths = Math.floor(Number(luaOr(prev.Rebirths, 0)) || 0);
      const prevSold = Math.floor(Number(luaOr(prev.Sold, 0)) || 0);
      const prevPower = Math.floor(Number(luaOr(prev.Power, 1)) || 0);
      const prevCapacity = Math.floor(Number(luaOr(prev.Capacity, 0)) || 0);
      if (prevRebirths === 0 && rebirths > 0) return pickLang(lang, "첫 환생 성공!", "First rebirth!");
      if (prevSold === 0 && sold > 0) return pickLang(lang, "첫 판매 성공!", "First sale!");
      if (prevRebirths === 0 && prevPower === 1 && power > 1) {
        return pickLang(lang, "곡괭이 강화 성공! 공격력 " + power, "Pickaxe upgraded! Power " + power);
      }
      if (prevRebirths === 0 && prevCapacity === 30 && capacity > 30) {
        return pickLang(lang, "가방 강화 성공! " + capacity + "칸", "Bag upgraded! " + capacity + " slots");
      }
      return null;
    },
  };

  // ------------------------------------------------------------------
  // Audio (small generated sounds, no external files)
  // ------------------------------------------------------------------
  let audioCtx = null;
  function isSoundMuted() {
    return core.getData().SoundMuted === true;
  }
  function audio() {
    if (isSoundMuted()) return null;
    try {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (!AC) return null;
      if (!audioCtx) audioCtx = new AC();
      if (audioCtx.state === "suspended") audioCtx.resume().catch(function () {});
      return audioCtx;
    } catch (e) {
      return null;
    }
  }
  function beep(freq1, freq2, dur, type, vol, delay) {
    const ctx = audio();
    if (!ctx) return;
    try {
      const t0 = ctx.currentTime + (delay || 0);
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = type || "sine";
      osc.frequency.setValueAtTime(freq1, t0);
      if (freq2) osc.frequency.exponentialRampToValueAtTime(freq2, t0 + dur);
      gain.gain.setValueAtTime(0.0001, t0);
      gain.gain.exponentialRampToValueAtTime(vol || 0.08, t0 + 0.012);
      gain.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(t0);
      osc.stop(t0 + dur + 0.04);
    } catch (e) { /* audio is optional */ }
  }
  function playClick() { beep(1050, 920, 0.08, "triangle", 0.1, 0); }
  function playHit() { beep(230, 130, 0.07, "square", 0.055, 0); }
  function playBreak() {
    beep(540, 900, 0.14, "triangle", 0.08, 0);
    beep(800, 1250, 0.18, "sine", 0.06, 0.04);
  }

  // ------------------------------------------------------------------
  // HUD markup
  // ------------------------------------------------------------------
  const el = {};
  let core = null;
  let world = null;
  let guideOpen = false;
  let mobileMenuOpen = false;

  function uiLang() {
    return core && core.getData().Language === "en" ? "en" : "ko";
  }

  function hudButton(name, text, x, y, top, bottom) {
    return `<button class="hud-btn" id="${name}" style="left:${x}px;top:${y}px;--top:${top};--bottom:${bottom}">${text}</button>`;
  }

  function buildHud() {
    const hud = $("#hud");
    const lang = uiLang();
    const L = HudText.labelsFor(lang);
    const init = HudText.initialHud(lang);
    const shopRowsHtml = Config.REBIRTH_SHOP.map(function (item, i) {
      return `<div class="shop-row popup-row" data-shop="${item.Id}" style="top:${52 + i * 46}px">
        <span class="r-name">${entryText(item, "Name", lang)}</span>
        <span class="r-level" data-field="level"></span>
        <span class="r-effect" data-field="effect"></span>
        <button class="buy-btn" data-buy="${item.Id}"></button>
      </div>`;
    }).join("");
    const abilityRowsHtml = `<div class="ability-head" style="top:${SHOP_ABILITY_START_Y - 20}px">${HudText.ability.title(lang)}</div>
      <div class="ability-hint" style="top:${SHOP_ABILITY_START_Y - 20}px">${HudText.ability.hint(lang)}</div>` +
      Config.ABILITIES.map(function (ability, i) {
        return `<div class="ability-row popup-row" data-ability-row="${ability.Id}" style="top:${SHOP_ABILITY_START_Y + i * 38}px">
          <span class="a-name">${entryText(ability, "Name", lang)}</span>
          <span class="a-desc">${entryText(ability, "Desc", lang)}</span>
          <button class="ability-btn" data-ability="${ability.Id}"></button>
        </div>`;
      }).join("");

    const rankRowHtml = `<div class="ach-row popup-row" id="miner-rank-row" style="top:40px">
        <span class="r-name" data-field="rank-caption">${HudText.minerRank.caption(lang)}</span>
        <span class="r-reward" data-field="rank-reward"></span>
        <span class="r-text" data-field="rank-name"></span>
        <span class="r-progress" data-field="rank-progress"></span>
      </div>`;
    const bossRowHtml = `<div class="ach-row popup-row" id="boss-milestone-row" style="top:${40 + ACHIEVEMENTS_RANK_ROW_HEIGHT}px">
        <span class="r-name" data-field="boss-caption">${HudText.bossMilestone.caption(lang)}</span>
        <span class="r-reward" data-field="boss-reward"></span>
        <span class="r-text" data-field="boss-count"></span>
        <span class="r-progress" data-field="boss-progress"></span>
      </div>`;
    const achRowsHtml = Config.ACHIEVEMENTS.map(function (a, i) {
      return `<div class="ach-row popup-row" data-ach="${a.Id}" style="top:${40 + ACHIEVEMENTS_RANK_ROW_HEIGHT + ACHIEVEMENTS_BOSS_ROW_HEIGHT + i * 46}px">
        <span class="r-name">${entryText(a, "Name", lang)}</span>
        <span class="r-reward">${HudText.achievement.reward(a.Reward, lang)}</span>
        <span class="r-text">${entryText(a, "Text", lang)}</span>
        <span class="r-progress" data-field="progress"></span>
      </div>`;
    }).join("");

    let mineGoalIndex = 0;
    const mineGoalRowsHtml = Config.MINE_GOAL_AREAS.map(function (info) {
      return (Config.MINE_GOALS[info.Id] || []).map(function (goal, stageIndex) {
        const top = 40 + mineGoalIndex * 60;
        mineGoalIndex += 1;
        return `<div class="mg-row popup-row" data-mine-goal="${goal.Id}" style="top:${top}px">
          <span class="r-name">${HudText.mineGoal.name(info, stageIndex + 1, lang)}</span>
          <span class="r-reward">${HudText.achievement.reward(goal.Reward, lang)}</span>
          <span class="r-text">${entryText(goal, "Text", lang)}</span>
          <span class="r-progress" data-field="progress"></span>
          <div class="bar-bg"><div class="bar-fill" data-field="fill"></div></div>
        </div>`;
      }).join("");
    }).join("");

    const dailyGoalRowsHtml = Config.DAILY_GOALS.map(function (goal, i) {
      return `<div class="dg-row popup-row" data-goal="${goal.Id}" style="top:${40 + i * 58}px">
        <span class="r-name">${entryText(goal, "Text", lang)}</span>
        <span class="r-reward">${HudText.achievement.reward(goal.Reward, lang)}</span>
        <span class="r-progress" data-field="progress"></span>
        <div class="bar-bg"><div class="bar-fill" data-field="fill"></div></div>
      </div>`;
    }).join("");

    const weeklyGoalBaseY = 40 + Config.DAILY_GOALS.length * 58 + 24;
    const weeklyGoalRowsHtml = Config.WEEKLY_GOALS.map(function (goal, i) {
      return `<div class="dg-row popup-row" data-weekly-goal="${goal.Id}" style="top:${weeklyGoalBaseY + i * 58}px">
        <span class="r-name">${entryText(goal, "Text", lang)}</span>
        <span class="r-reward">${HudText.achievement.reward(goal.Reward, lang)}</span>
        <span class="r-progress" data-field="progress"></span>
        <div class="bar-bg"><div class="bar-fill" data-field="fill"></div></div>
      </div>`;
    }).join("");

    const collectionRowsHtml = Config.ORES.map(function (ore, i) {
      const column = i % 2;
      const rowIndex = Math.floor(i / 2);
      return `<div class="col-row popup-row" data-ore="${ore.Id}" style="left:${14 + column * 198}px;top:${52 + rowIndex * 44}px">
        <span class="dot" style="background:${ore.Color}"></span>
        <span class="r-name">${entryText(ore, "Name", lang)}</span>
        <span class="r-reward">${HudText.collection.reward(ore.DiscoverReward, lang)}</span>
        <span class="r-record" data-field="record"></span>
        <span class="r-status" data-field="status"></span>
      </div>`;
    }).join("");

    hud.innerHTML = `
      <div class="panel status-panel">
        <div class="status-top">
          <span class="logo">${L.title}</span>
        </div>
        <div id="coins-label" class="coins-label">${init.coins}</div>
        <div id="area-label" class="area-line">${init.area}</div>
        <div id="area-ores-label" class="small-info-line">${init.areaOres}</div>
        <div id="next-area-label" class="small-info-line">${init.nextArea}</div>
        <div class="divider"></div>
        <div id="rebirth-label" class="rebirth-line">${init.rebirth}</div>
        <div id="pickaxe-label" class="info-line">${init.pickaxe}</div>
        <div id="power-label" class="stat-line">${init.power}</div>
        <div id="boss-label" class="boss-line" hidden></div>
      </div>

      <div class="panel objective-panel" id="objective-panel">
        <span id="quest-step" class="quest-step">${init.questStep}</span>
        <span id="quest-text" class="quest-text">${init.questText}</span>
        <span id="quest-reward" class="quest-reward">${init.questReward}</span>
        <span id="quest-hint" class="quest-hint">${init.questHint}</span>
        <div class="bar-bg quest-bar"><div id="quest-bar" class="bar-fill"></div></div>
      </div>
      <button class="hud-btn guide-btn" id="btn-guide">${L.menu.guide}</button>

      <div class="buttons">
        ${hudButton("btn-daily", L.menu.daily, 0, 0, MENU_TOP, MENU_BOTTOM)}
        ${hudButton("btn-shop", L.menu.shop, 86, 0, MENU_TOP, MENU_BOTTOM)}
        ${hudButton("btn-achievements", L.menu.achievements, 0, 42, MENU_TOP, MENU_BOTTOM)}
        ${hudButton("btn-mine-goals", L.menu.mineGoals, 86, 42, MENU_TOP, MENU_BOTTOM)}
        ${hudButton("btn-daily-goals", L.menu.dailyGoals, 0, 84, MENU_TOP, MENU_BOTTOM)}
      </div>
      <button class="mini-btn mobile-menu-toggle" id="btn-mobile-menu">${L.menuOpen}</button>

      <div class="panel bag-panel" id="bag-panel">
        <div class="bag-head">
          <span class="bag-title">${L.bag}</span>
          <button class="mini-btn" id="btn-collection" style="left:68px;width:48px">${L.collectionButton}</button>
          <button class="mini-btn" id="btn-settings" style="left:116px;width:48px">${L.settingsButton}</button>
          <button class="mini-btn" id="btn-bag-toggle" style="left:164px;width:62px">${L.collapse}</button>
        </div>
        <div id="bag-label" class="bag-count-line">${init.bag}</div>
        <div id="bag-next-label" class="bag-next-line">${init.bagNext}</div>
        <div class="bar-bg bag-cap-bar"><div id="bag-cap-fill" class="bar-fill"></div></div>
        <div id="bag-empty" class="bag-empty">${L.emptyBag}</div>
        <div id="bag-rows"></div>
        <div id="bag-total-label" class="bag-total-label">${L.totalLabel}</div>
        <div id="bag-total-value" class="bag-total-value">${init.bagTotal}</div>
      </div>

      <div class="hotbar" id="hotbar">
        ${[1, 2, 3, 4, 5].map(function (index) {
          const first = index === 1;
          return `<div class="hotbar-slot${first ? " is-equipped" : ""}" data-hotbar-slot="${index}">
            <span class="hotbar-key">${index}</span>
            <span class="hotbar-icon">${first ? "⛏" : ""}</span>
            <span class="hotbar-name">${first ? pickLang(lang, "곡괭이", "Pickaxe") : ""}</span>
          </div>`;
        }).join("")}
        <button class="hotbar-inventory" id="btn-inventory">${L.inventoryButton}</button>
      </div>

      <div class="popup panel" id="pet-panel" style="width:360px;height:452px">
        <div class="popup-title">${pickLang(lang, "펫 상점", "Pet Shop")}</div>
        <button class="mini-btn popup-close" data-close="pet-panel" style="left:302px">${L.close}</button>
        <div class="pet-summary" id="pet-summary"></div>
        <div id="pet-body"></div>
      </div>

      <div class="popup panel" id="inventory-panel" style="width:340px;height:270px">
        <div class="popup-title">${L.inventory}</div>
        <button class="mini-btn popup-close" data-close="inventory-panel" style="left:276px">${L.close}</button>
        <div class="inventory-hint" id="inventory-hint">${L.inventoryHint}</div>
        <div class="inventory-empty" id="inventory-empty">${L.inventoryEmpty}</div>
        <div class="inventory-pager">1 / 1</div>
      </div>

      <div id="tutorial" class="tutorial" hidden>
        <span id="tutorial-text"></span>
        <button id="tutorial-skip" class="mini-btn">${L.skip}</button>
      </div>

      <div id="feedback" class="feedback" role="status" aria-live="polite" hidden></div>

      <div id="toast" class="toast" role="status" aria-live="polite" aria-atomic="true" hidden></div>

      <div class="popup panel" id="shop-panel" style="width:320px;height:${SHOP_PANEL_HEIGHT}px">
        <div class="popup-title" style="color:${COLORS.violet}">${L.shop}</div>
        <button class="mini-btn popup-close" data-close="shop-panel" style="left:262px">${L.close}</button>
        <div class="shop-coins" id="shop-coins">${init.shopCoins}</div>
        <div class="shop-hint">${init.shopHint}</div>
        ${abilityRowsHtml}
        ${shopRowsHtml}
      </div>

      <div class="popup panel" id="achievements-panel" style="width:320px;height:${ACHIEVEMENTS_PANEL_HEIGHT}px">
        <div class="popup-title">${L.achievements}</div>
        <div class="popup-count" id="achievements-count">${init.counts.achievements}</div>
        <button class="mini-btn popup-close" data-close="achievements-panel" style="left:262px">${L.close}</button>
        ${rankRowHtml}
        ${bossRowHtml}
        ${achRowsHtml}
      </div>

      <div class="popup panel" id="mine-goals-panel" style="width:320px;height:${MINE_GOALS_PANEL_HEIGHT}px">
        <div class="popup-title">${L.mineGoals}</div>
        <div class="popup-count" id="mine-goals-count">${init.counts.mineGoals}</div>
        <button class="mini-btn popup-close" data-close="mine-goals-panel" style="left:262px">${L.close}</button>
        ${mineGoalRowsHtml}
      </div>

      <div class="popup panel" id="daily-goals-panel" style="width:320px;height:${DAILY_GOALS_PANEL_HEIGHT}px">
        <div class="popup-title">${L.dailyGoals}</div>
        <div class="popup-count" id="daily-goals-count">${init.counts.dailyGoals}</div>
        <button class="mini-btn popup-close" data-close="daily-goals-panel" style="left:262px">${L.close}</button>
        ${dailyGoalRowsHtml}
        <div class="dg-head" id="weekly-header" style="top:${40 + Config.DAILY_GOALS.length * 58 + 2}px">${HudText.weeklyGoal.header(lang)}</div>
        <div class="popup-count" id="weekly-count" style="top:${40 + Config.DAILY_GOALS.length * 58 + 4}px">${HudText.count(0, Config.WEEKLY_GOALS.length)}</div>
        ${weeklyGoalRowsHtml}
        <div class="dg-bonus" id="weekly-bonus" style="top:${weeklyGoalBaseY + Config.WEEKLY_GOALS.length * 58 + 4}px"></div>
      </div>

      <div class="popup panel" id="collection-panel" style="width:${COLLECTION_PANEL_WIDTH}px;height:${COLLECTION_PANEL_HEIGHT}px">
        <div class="popup-title">${L.collection}</div>
        <div class="popup-count" id="collection-count" style="left:250px;width:100px">${init.counts.collection}</div>
        <button class="mini-btn popup-close" data-close="collection-panel" style="left:${COLLECTION_PANEL_WIDTH - 60}px">${L.close}</button>
        ${collectionRowsHtml}
        <div class="col-bonus" id="collection-bonus" style="top:${52 + Math.ceil(Config.ORES.length / 2) * 44 + 2}px">${HudText.collection.bonus({}, lang)}</div>
      </div>

      <div class="popup panel" id="rebirth-preview-panel" style="width:320px;height:300px">
        <div class="popup-title" id="rebirth-preview-title" style="color:${COLORS.violet}">${HudText.rebirth.preview({ RequiredMine: Config.MINE_AREAS[0].Id, NextRebirths: 1, ValueBonusBefore: 0, ValueBonusAfter: 0, CoinReward: 0, Coins: 0, ResetBagCapacity: DEFAULTS.BagCapacity, OresCleared: 0, CurrentTier: 1, NextStartingTier: 1, RequiredTier: 1, Ready: false, TierMet: false, CostMet: false, Cost: 0 }, {}, lang).title}</div>
        <button class="mini-btn popup-close" data-close="rebirth-preview-panel" style="left:262px">${L.close}</button>
        <div id="rebirth-preview-text"></div>
        <div id="rebirth-preview-requirement"></div>
        <button class="mini-btn" id="rebirth-preview-confirm"></button>
      </div>

      <div class="popup panel" id="settings-panel" style="width:320px;height:${52 + 6 * 46 + 10}px">
        <div class="popup-title">${L.settings}</div>
        <button class="mini-btn popup-close" data-close="settings-panel" style="left:262px">${L.close}</button>
        <button class="mini-btn toggle-btn" id="sound-toggle">${init.sound}</button>
        <button class="mini-btn toggle-btn" id="effects-toggle">${init.effects}</button>
        <button class="mini-btn toggle-btn" id="language-toggle">${init.language}</button>
        <button class="mini-btn web-tool-btn" id="save-export" style="top:190px">${pickLang(lang, "저장 코드 내보내기", "Export save code")}</button>
        <button class="mini-btn web-tool-btn" id="save-import" style="top:236px">${pickLang(lang, "저장 코드 불러오기", "Import save code")}</button>
        <button class="mini-btn web-tool-btn danger" id="save-reset" style="top:282px">${pickLang(lang, "진행 초기화", "Reset progress")}</button>
      </div>

      <div class="popup panel" id="save-dialog" style="width:440px;height:250px;z-index:40">
        <div class="popup-title" id="save-dialog-title">${pickLang(lang, "저장 코드", "Save code")}</div>
        <button class="mini-btn" id="save-dialog-close">${L.close}</button>
        <div id="save-dialog-note"></div>
        <textarea id="save-dialog-text" spellcheck="false" autocomplete="off"></textarea>
        <div id="save-dialog-error"></div>
        <div id="save-dialog-actions">
          <button class="mini-btn" id="save-dialog-copy">${pickLang(lang, "복사", "Copy")}</button>
          <button class="mini-btn" id="save-dialog-apply">${pickLang(lang, "적용", "Apply")}</button>
        </div>
      </div>
    `;

    el.hud = hud;
    el.status = $(".status-panel", hud);
    el.objectivePanel = $("#objective-panel", hud);
    el.questStep = $("#quest-step", hud);
    el.coinsLabel = $("#coins-label", hud);
    el.bagLabel = $("#bag-label", hud);
    el.bagNextLabel = $("#bag-next-label", hud);
    el.bagCapFill = $("#bag-cap-fill", hud);
    el.powerLabel = $("#power-label", hud);
    el.rebirthLabel = $("#rebirth-label", hud);
    el.pickaxeLabel = $("#pickaxe-label", hud);
    el.areaLabel = $("#area-label", hud);
    el.areaOresLabel = $("#area-ores-label", hud);
    el.nextAreaLabel = $("#next-area-label", hud);
    el.bossLabel = $("#boss-label", hud);
    el.questText = $("#quest-text", hud);
    el.questReward = $("#quest-reward", hud);
    el.questHint = $("#quest-hint", hud);
    el.questBar = $("#quest-bar", hud);
    el.btnDaily = $("#btn-daily", hud);
    el.btnShop = $("#btn-shop", hud);
    el.btnAchievements = $("#btn-achievements", hud);
    el.btnMineGoals = $("#btn-mine-goals", hud);
    el.btnDailyGoals = $("#btn-daily-goals", hud);
    el.btnGuide = $("#btn-guide", hud);
    el.buttons = $(".buttons", hud);
    el.btnMobileMenu = $("#btn-mobile-menu", hud);
    el.btnInventory = $("#btn-inventory", hud);
    el.petSummary = $("#pet-summary", hud);
    el.petBody = $("#pet-body", hud);
    el.inventoryPanel = $("#inventory-panel", hud);
    el.inventoryHint = $("#inventory-hint", hud);
    el.inventoryEmpty = $("#inventory-empty", hud);
    el.hotbarNames = $all(".hotbar-name", hud);
    el.bagPanel = $("#bag-panel", hud);
    el.bagRows = $("#bag-rows", hud);
    el.bagEmpty = $("#bag-empty", hud);
    el.bagTotalLabel = $("#bag-total-label", hud);
    el.bagTotalValue = $("#bag-total-value", hud);
    el.bagToggle = $("#btn-bag-toggle", hud);
    el.tutorial = $("#tutorial", hud);
    el.tutorialText = $("#tutorial-text", hud);
    el.tutorialSkip = $("#tutorial-skip", hud);
    el.feedback = $("#feedback", hud);
    el.toast = $("#toast", hud);
    el.shopCoins = $("#shop-coins", hud);
    el.achievementsCount = $("#achievements-count", hud);
    el.mineGoalsCount = $("#mine-goals-count", hud);
    el.dailyGoalsCount = $("#daily-goals-count", hud);
    el.collectionCount = $("#collection-count", hud);
    el.collectionBonus = $("#collection-bonus", hud);
    el.soundToggle = $("#sound-toggle", hud);
    el.effectsToggle = $("#effects-toggle", hud);
    el.languageToggle = $("#language-toggle", hud);
    el.collectionBtn = $("#btn-collection", hud);
    el.settingsBtn = $("#btn-settings", hud);
    el.bagTitle = $(".bag-title", hud);
    el.shopHint = $(".shop-hint", hud);
    el.saveExport = $("#save-export", hud);
    el.saveImport = $("#save-import", hud);
    el.saveReset = $("#save-reset", hud);
    el.saveDialog = $("#save-dialog", hud);
    el.saveDialogTitle = $("#save-dialog-title", hud);
    el.saveDialogNote = $("#save-dialog-note", hud);
    el.saveDialogText = $("#save-dialog-text", hud);
    el.saveDialogError = $("#save-dialog-error", hud);
    el.saveDialogCopy = $("#save-dialog-copy", hud);
    el.saveDialogApply = $("#save-dialog-apply", hud);
    el.saveDialogClose = $("#save-dialog-close", hud);
    el.panels = {
      "shop-panel": $("#shop-panel", hud),
      "achievements-panel": $("#achievements-panel", hud),
      "collection-panel": $("#collection-panel", hud),
      "settings-panel": $("#settings-panel", hud),
      "mine-goals-panel": $("#mine-goals-panel", hud),
      "daily-goals-panel": $("#daily-goals-panel", hud),
      "inventory-panel": $("#inventory-panel", hud),
      "pet-panel": $("#pet-panel", hud),
    };
    el.shopRows = {};
    $all("[data-shop]", hud).forEach(function (row) { el.shopRows[row.dataset.shop] = row; });
    el.abilityTitle = $(".ability-head", hud);
    el.abilityHint = $(".ability-hint", hud);
    el.abilityRows = {};
    $all("[data-ability-row]", hud).forEach(function (row) { el.abilityRows[row.dataset.abilityRow] = row; });
    el.rebirthPreviewPanel = $("#rebirth-preview-panel", hud);
    el.rebirthPreviewTitle = $("#rebirth-preview-title", hud);
    el.rebirthPreviewText = $("#rebirth-preview-text", hud);
    el.rebirthPreviewRequirement = $("#rebirth-preview-requirement", hud);
    el.rebirthPreviewConfirm = $("#rebirth-preview-confirm", hud);
    el.achRows = {};
    $all("[data-ach]", hud).forEach(function (row) { el.achRows[row.dataset.ach] = row; });
    el.minerRankCaption = $("#miner-rank-row [data-field=\"rank-caption\"]", hud);
    el.minerRankName = $("#miner-rank-row [data-field=\"rank-name\"]", hud);
    el.minerRankReward = $("#miner-rank-row [data-field=\"rank-reward\"]", hud);
    el.minerRankProgress = $("#miner-rank-row [data-field=\"rank-progress\"]", hud);
    el.bossMilestoneCaption = $("#boss-milestone-row [data-field=\"boss-caption\"]", hud);
    el.bossMilestoneReward = $("#boss-milestone-row [data-field=\"boss-reward\"]", hud);
    el.bossMilestoneCount = $("#boss-milestone-row [data-field=\"boss-count\"]", hud);
    el.bossMilestoneProgress = $("#boss-milestone-row [data-field=\"boss-progress\"]", hud);
    el.mineGoalRows = {};
    $all("[data-mine-goal]", hud).forEach(function (row) { el.mineGoalRows[row.dataset.mineGoal] = row; });
    el.dailyGoalRows = {};
    $all("[data-goal]", hud).forEach(function (row) { el.dailyGoalRows[row.dataset.goal] = row; });
    el.weeklyGoalRows = {};
    $all("[data-weekly-goal]", hud).forEach(function (row) { el.weeklyGoalRows[row.dataset.weeklyGoal] = row; });
    el.weeklyHeader = $("#weekly-header", hud);
    el.weeklyCount = $("#weekly-count", hud);
    el.weeklyBonus = $("#weekly-bonus", hud);
    el.collectionRows = {};
    $all("[data-ore]", hud).forEach(function (row) { el.collectionRows[row.dataset.ore] = row; });
  }

  // ------------------------------------------------------------------
  // Toast
  // ------------------------------------------------------------------
  let toastFadeTimer = null;
  let toastHideTimer = null;
  let feedbackPrev = null;
  let feedbackHideTimer = null;
  function showFeedback(msg) {
    const f = el.feedback;
    if (!f || !msg) return;
    clearTimeout(feedbackHideTimer);
    f.textContent = msg;
    f.hidden = false;
    f.classList.remove("pop");
    // restart the pop animation
    void f.offsetWidth;
    f.classList.add("pop");
    feedbackHideTimer = setTimeout(function () {
      f.hidden = true;
      f.classList.remove("pop");
    }, HudText.feedbackTimes.hideMs);
  }
  function renderFeedback(state) {
    const snapshot = HudText.feedbackSnapshot(state);
    const msg = HudText.feedback(feedbackPrev, state, uiLang());
    feedbackPrev = snapshot;
    if (msg) showFeedback(msg);
  }
  function showToast(msg) {
    const t = el.toast;
    clearTimeout(toastFadeTimer);
    clearTimeout(toastHideTimer);
    t.textContent = msg;
    t.hidden = false;
    t.classList.remove("fade");
    // restart the fade transition
    void t.offsetWidth;
    toastFadeTimer = setTimeout(function () { t.classList.add("fade"); }, HudText.toastTimes.fadeMs);
    toastHideTimer = setTimeout(function () {
      t.hidden = true;
      t.classList.remove("fade");
    }, HudText.toastTimes.hideMs);
  }

  // ------------------------------------------------------------------
  // Effects (particles, float text, pickaxe swing)
  // ------------------------------------------------------------------
  function effectsReduced() {
    return core.getData().EffectsReduced === true;
  }

  function spawnBurst(x, y, color, count, big) {
    if (effectsReduced()) return;
    const layer = $("#fx-layer");
    for (let i = 0; i < count; i++) {
      const p = document.createElement("i");
      p.className = "fx-particle";
      const ang = Math.random() * Math.PI * 2;
      const dist = (big ? 70 : 36) * (0.45 + Math.random() * 0.85);
      const dx = Math.cos(ang) * dist;
      const dy = Math.sin(ang) * dist;
      const size = (big ? 5 : 3) + Math.random() * (big ? 5 : 3);
      p.style.left = x + "px";
      p.style.top = y + "px";
      p.style.width = size + "px";
      p.style.height = size + "px";
      p.style.background = color;
      layer.appendChild(p);
      if (p.animate) {
        p.animate([
          { transform: "translate(-50%, -50%) scale(1)", opacity: 1 },
          { transform: "translate(calc(-50% + " + dx + "px), calc(-50% + " + dy + "px)) scale(0.2)", opacity: 0 },
        ], { duration: big ? 650 : 380, easing: "cubic-bezier(.2,.7,.3,1)" });
      }
      setTimeout(function () { p.remove(); }, big ? 700 : 430);
    }
  }

  function spawnFlash(x, y, color) {
    if (effectsReduced()) return;
    const layer = $("#fx-layer");
    const d = document.createElement("div");
    d.className = "fx-flash";
    d.style.left = x + "px";
    d.style.top = y + "px";
    d.style.background = "radial-gradient(circle, " + color + " 0%, transparent 70%)";
    layer.appendChild(d);
    if (d.animate) {
      d.animate([
        { opacity: 0.75, transform: "translate(-50%, -50%) scale(0.6)" },
        { opacity: 0, transform: "translate(-50%, -50%) scale(1.6)" },
      ], { duration: 280, easing: "ease-out" });
    }
    setTimeout(function () { d.remove(); }, 330);
  }

  function spawnFloatText(x, y, text, color) {
    const layer = $("#fx-layer");
    const d = document.createElement("div");
    d.className = "fx-float";
    d.textContent = text;
    d.style.left = x + "px";
    d.style.top = y + "px";
    d.style.color = color;
    layer.appendChild(d);
    if (d.animate) {
      d.animate([
        { transform: "translate(-50%, -50%)", opacity: 1 },
        { transform: "translate(-50%, -90px)", opacity: 0 },
      ], { duration: 900, easing: "cubic-bezier(.2,.6,.3,1)" });
    }
    setTimeout(function () { d.remove(); }, 950);
  }

  function swingPickaxe(ms) {
    const p = $("#pickaxe");
    if (!p) return;
    // 휘두름 길이는 3D 월드와 같은 값(강화 단계에 비례)을 쓴다.
    if (ms > 0) p.style.animationDuration = Math.round(ms) + "ms";
    p.classList.remove("swing");
    void p.offsetWidth;
    p.classList.add("swing");
  }

  function handleHit(info) {
    let x = window.innerWidth / 2;
    let y = window.innerHeight / 2;
    let swingMs = 0;
    if (world) {
      const pt = world.oreScreenPoint(info.index);
      if (pt) { x = pt.x; y = pt.y; }
      swingMs = world.swing();
    }
    swingPickaxe(swingMs);
    if (info.broke) {
      playBreak();
      const comboBonus = Math.max(0, Math.floor(Number(info.combo) || 1) - 1);
      spawnBurst(x, y, info.ore.Color, 22 + comboBonus * 8, true);
      spawnFlash(x, y, info.ore.Color);
      spawnFloatText(x, y - 8, "+" + info.gained + " " + entryText(info.ore, "Name", uiLang()), info.ore.Color);
    } else {
      playHit();
      spawnBurst(x, y, info.ore.Color, 9, false);
      spawnFlash(x, y, info.ore.Color);
    }
  }

  // ------------------------------------------------------------------
  // Popups and bag collapse
  // ------------------------------------------------------------------
  let openPanel = null;
  let rebirthPreview = null;
  let bagCollapsed = false;
  let bagShownCount = 0;
  let bagExpandedHeight = 112;
  let bagTotalY = 84;

  function togglePanel(name) {
    if (openPanel === name) {
      el.panels[name].classList.remove("open");
      openPanel = null;
      return;
    }
    if (openPanel) el.panels[openPanel].classList.remove("open");
    openPanel = name;
    el.panels[name].classList.add("open");
  }

  function closePanel(name) {
    if (name === "rebirth-preview-panel") {
      rebirthPreview = null;
      el.rebirthPreviewPanel.classList.remove("open");
      return;
    }
    if (openPanel === name) openPanel = null;
    el.panels[name].classList.remove("open");
  }

  function syncMobileMenu() {
    if (!el.btnMobileMenu) return;
    const L = HudText.labelsFor(uiLang());
    el.btnMobileMenu.textContent = mobileMenuOpen ? L.menuClose : L.menuOpen;
    if (el.buttons) el.buttons.classList.toggle("open", mobileMenuOpen);
  }
  function closeMobileMenu() {
    if (!mobileMenuOpen) return;
    mobileMenuOpen = false;
    syncMobileMenu();
  }
  function openRebirthPreview() {
    if (!core) return;
    if (openPanel) { el.panels[openPanel].classList.remove("open"); openPanel = null; }
    rebirthPreview = core.getRebirthPreview();
    renderRebirthPreview();
    el.rebirthPreviewPanel.classList.add("open");
  }

  function renderRebirthPreview() {
    if (!rebirthPreview) return;
    const lang = uiLang();
    const info = HudText.rebirth.preview(rebirthPreview, core ? core.getState() : {}, lang);
    el.rebirthPreviewTitle.textContent = info.title;
    el.rebirthPreviewText.textContent = info.text;
    el.rebirthPreviewRequirement.textContent = info.requirement;
    el.rebirthPreviewRequirement.style.color = info.ready ? COLORS.green : "#ff7468";
    el.rebirthPreviewConfirm.textContent = info.confirm;
    el.rebirthPreviewConfirm.classList.toggle("is-disabled", !info.ready);
    $(".popup-close", el.rebirthPreviewPanel).textContent = HudText.labelsFor(lang).close;
  }

  function applyBagLayout() {
    el.bagRows.style.display = bagCollapsed ? "none" : "block";
    el.bagTotalLabel.style.display = "block";
    el.bagTotalValue.style.display = "block";
    el.bagEmpty.style.display = (!bagCollapsed && bagShownCount === 0) ? "block" : "none";
    const totalY = bagCollapsed ? 60 : bagTotalY;
    el.bagTotalLabel.style.top = totalY + "px";
    el.bagTotalValue.style.top = totalY + "px";
    el.bagToggle.textContent = HudText.bag.toggle(bagCollapsed, uiLang());
    el.bagPanel.style.height = (bagCollapsed ? 86 : bagExpandedHeight) + "px";
  }

  // ------------------------------------------------------------------
  // Render: status, menu, bag, popups, tutorial
  // ------------------------------------------------------------------

  function renderStatus(state) {
    const lang = uiLang();
    const st = HudText.status(state, lang);
    const bag = HudText.bag.progress(state, lang);
    el.coinsLabel.textContent = st.coins;
    el.bagLabel.textContent = st.bag;
    el.bagNextLabel.textContent = bag.nextText;
    el.bagLabel.classList.toggle("is-full", bag.full);
    el.bagNextLabel.classList.toggle("is-full", bag.full);
    el.bagCapFill.style.width = (bag.fill * 100) + "%";
    el.bagCapFill.style.background = bag.full ? "#ff7468" : COLORS.accent;
    el.powerLabel.textContent = st.power;
    el.rebirthLabel.textContent = st.rebirth;
    el.pickaxeLabel.textContent = st.pickaxe;
    el.areaLabel.textContent = st.area;
    el.areaOresLabel.textContent = st.areaOres;
    el.nextAreaLabel.textContent = st.nextArea;
    if (el.bossLabel) {
      const bossText = HudText.boss(state, uiLang(), core && typeof core.now === "function" ? core.now() : undefined);
      el.bossLabel.textContent = bossText;
      el.bossLabel.hidden = bossText === "";
    }
    const q = HudText.quest(state.Quest, state, lang);
    el.questStep.textContent = q.step;
    el.questText.textContent = q.text;
    el.questReward.textContent = q.reward;
    el.questHint.textContent = q.hint;
    el.questBar.style.width = (q.fill * 100) + "%";
    el.questBar.style.background = q.done ? COLORS.green : COLORS.accent;
  }

  function renderButtons(state) {
    el.btnDaily.classList.toggle("has-badge", state.DailyAvailable === true);
  }

  function renderBag(state) {
    const lang = uiLang();
    const ores = state.Ores || {};
    const mult = luaOr(state.Multiplier, 1);
    let y = 0;
    let shown = 0;
    const rowsHtml = [];
    for (const ore of Config.ORES) {
      const n = Math.floor(luaOr(ores[ore.Id], 0));
      if (n > 0) {
        const value = Config.stackValue(ore, n, mult);
        rowsHtml.push(`<div class="bag-row" data-bag-ore="${ore.Id}" style="top:${y}px">
          <span class="dot" style="background:${ore.Color}"></span>
          <span class="b-name">${entryText(ore, "Name", lang)}</span>
          <span class="b-count">${HudText.bag.count(n)}</span>
          <span class="b-value">${HudText.bag.value(value, lang)}</span>
        </div>`);
        y += 20;
        shown += 1;
      }
    }
    el.bagRows.innerHTML = rowsHtml.join("");
    const layout = HudText.bag.layout(shown, bagCollapsed);
    bagShownCount = shown;
    el.bagRows.style.top = "62px";
    el.bagRows.style.height = layout.rowsHeight + "px";
    bagTotalY = layout.totalY;
    el.bagTotalValue.textContent = HudText.bag.total(state.SellTotal, lang);
    bagExpandedHeight = layout.expandedHeight;
    applyBagLayout();
  }

  // Pet shop popup: egg hatching and equip/unequip follow the same rules as web/core.js.
  function renderPetPanel(state) {
    if (!el.petBody) return;
    const lang = uiLang();
    const coins = Math.max(0, Math.floor(Number(state.Coins) || 0));
    const rebirths = Math.max(0, Math.floor(Number(state.Rebirths) || 0));
    const pets = state.Pets && typeof state.Pets === "object" ? state.Pets : {};
    const equippedId = state.EquippedPet || "";
    const equippedPet = Config.petById(equippedId);
    const equippedLevel = equippedPet ? Math.min(Config.PET_MAX_LEVEL, Math.max(0, Math.floor(Number(pets[equippedPet.Id]) || 0))) : 0;
    if (equippedPet && equippedLevel > 0) {
      const petName = entryText(equippedPet, "Name", lang);
      el.petSummary.textContent = pickLang(lang,
        "장착: " + petName + " Lv." + equippedLevel + " · " + Config.petEffectText(equippedPet, equippedLevel, lang),
        "Equipped: " + petName + " Lv." + equippedLevel + " · " + Config.petEffectText(equippedPet, equippedLevel, lang));
    } else {
      el.petSummary.textContent = pickLang(lang, "장착한 펫 없음", "No pet equipped");
    }
    let html = '<div class="pet-head">' + pickLang(lang, "펫 알", "Pet Eggs") + '</div>';
    for (const egg of Config.PET_EGGS) {
      const enabled = rebirths >= (egg.Rebirth || 0) && coins >= egg.Cost;
      let label = entryText(egg, "Name", lang) + " · " + egg.Cost + pickLang(lang, " 코인", " coins");
      if ((egg.Rebirth || 0) > 0) {
        label += pickLang(lang, " · 환생 " + egg.Rebirth + "회", " · Rebirth " + egg.Rebirth);
      }
      html += '<div class="pet-row"><span class="pet-name">' + label + '</span>'
        + '<button class="pet-btn' + (enabled ? "" : " is-disabled") + '" data-pet-egg="' + egg.Id + '"'
        + (enabled ? "" : " disabled") + '>' + pickLang(lang, "부화", "Hatch") + '</button></div>';
    }
    html += '<div class="pet-head">' + (state.PetSetComplete ? pickLang(lang, "보유 펫 · 도감 완성 보너스", "Your Pets · collection bonus") : pickLang(lang, "보유 펫", "Your Pets")) + '</div>';
    for (const pet of Config.PETS) {
      const level = Math.min(Config.PET_MAX_LEVEL, Math.max(0, Math.floor(Number(pets[pet.Id]) || 0)));
      const owned = level > 0;
      const petName = entryText(pet, "Name", lang);
      const label = owned ? petName + " Lv." + level + " · " + Config.petEffectText(pet, level, lang) : petName;
      const buttonText = owned ? (equippedId === pet.Id ? pickLang(lang, "해제", "Unequip") : pickLang(lang, "장착", "Equip"))
        : pickLang(lang, "미보유", "Locked");
      html += '<div class="pet-row"><span class="pet-name">' + label + '</span>'
        + '<button class="pet-btn' + (owned ? "" : " is-disabled") + '" data-pet-equip="' + pet.Id + '"'
        + (owned ? "" : " disabled") + '>' + buttonText + '</button></div>';
    }
    el.petBody.innerHTML = html;
  }

  function renderPanels(state) {
    const lang = uiLang();
    renderPetPanel(state);
    // shop
    el.shopCoins.textContent = HudText.shop.coins(state.RebirthCoins, lang);
    el.shopHint.textContent = HudText.shop.hint(state, lang);
    for (const item of Config.REBIRTH_SHOP) {
      const row = el.shopRows[item.Id];
      const info = HudText.shop.row(item, state, lang);
      $(".r-name", row).textContent = entryText(item, "Name", lang);
      $('[data-field="level"]', row).textContent = info.level;
      $('[data-field="effect"]', row).textContent = info.effect;
      const buy = $(".buy-btn", row);
      buy.textContent = info.buy;
      buy.classList.toggle("is-disabled", info.disabled);
    }
    el.abilityTitle.textContent = HudText.ability.title(lang);
    el.abilityHint.textContent = HudText.ability.hint(lang);
    for (const ability of Config.ABILITIES) {
      const row = el.abilityRows[ability.Id];
      const info = HudText.ability.row(ability, state, lang);
      $(".a-name", row).textContent = info.name;
      $(".a-desc", row).textContent = info.desc;
      $(".ability-btn", row).textContent = info.button;
      $(".ability-btn", row).classList.toggle("is-disabled", info.disabled);
      row.classList.toggle("is-selected", info.selected);
    }

    // achievements
    const unlocked = state.Achievements || {};
    const dataLike = {
      Stats: state.Stats || {}, PickaxePower: luaOr(state.Power, 1), BagCapacity: luaOr(state.Capacity, 0),
      Rebirths: luaOr(state.Rebirths, 0), RebirthShop: state.Shop || {}, Discoveries: state.Discoveries || {},
      FoundTreasures: state.FoundTreasures || {},
    };
    el.minerRankCaption.textContent = HudText.minerRank.caption(lang);
    const rankInfo = HudText.minerRank.row(state.MinerRank, luaOr(state.Stats && state.Stats.Mined, 0), lang);
    el.minerRankName.textContent = rankInfo.name;
    el.minerRankReward.textContent = rankInfo.reward;
    el.minerRankProgress.textContent = rankInfo.progress;
    el.minerRankProgress.style.color = rankInfo.maxed ? COLORS.green : COLORS.accent;
    el.bossMilestoneCaption.textContent = HudText.bossMilestone.caption(lang);
    const bossInfo = HudText.bossMilestone.row(state.BossKills, lang);
    el.bossMilestoneCount.textContent = bossInfo.count;
    el.bossMilestoneReward.textContent = bossInfo.reward;
    el.bossMilestoneProgress.textContent = bossInfo.progress;
    el.bossMilestoneProgress.style.color = bossInfo.maxed ? COLORS.green : COLORS.accent;
    let achDone = 0;
    for (const achievement of Config.ACHIEVEMENTS) {
      const row = el.achRows[achievement.Id];
      const nameEl = $(".r-name", row);
      const progressEl = $('[data-field="progress"]', row);
      nameEl.textContent = entryText(achievement, "Name", lang);
      $(".r-text", row).textContent = entryText(achievement, "Text", lang);
      $(".r-reward", row).textContent = HudText.achievement.reward(achievement.Reward, lang);
      const info = HudText.achievement.progress(achievement, unlocked[achievement.Id], dataLike, lang);
      if (info.done) achDone += 1;
      nameEl.style.color = info.done ? COLORS.green : COLORS.text;
      progressEl.textContent = info.text;
      progressEl.style.color = info.done ? COLORS.green : COLORS.accent;
    }
    el.achievementsCount.textContent = HudText.count(achDone, Config.ACHIEVEMENTS.length);

    // mine goals
    const savedGoals = state.MineGoals || {};
    const rebirths = Math.floor(luaOr(state.Rebirths, 0));
    let goalDone = 0;
    let goalTotal = 0;
    for (const info of Config.MINE_GOAL_AREAS) {
      let previousDone = true;
      const goals = Config.MINE_GOALS[info.Id] || [];
      for (let stageIndex = 0; stageIndex < goals.length; stageIndex++) {
        const goal = goals[stageIndex];
        const row = el.mineGoalRows[goal.Id];
        if (!row) continue;
        goalTotal += 1;
        const progressEl = $('[data-field="progress"]', row);
        const fillEl = $('[data-field="fill"]', row);
        $(".r-name", row).textContent = HudText.mineGoal.name(info, stageIndex + 1, lang);
        $(".r-text", row).textContent = entryText(goal, "Text", lang);
        $(".r-reward", row).textContent = HudText.achievement.reward(goal.Reward, lang);
        const res = HudText.mineGoal.row(info, goal, savedGoals[goal.Id], rebirths, lang, previousDone);
        if (res.done) goalDone += 1;
        progressEl.textContent = res.text;
        const color = res.state === "locked" ? COLORS.muted : (res.state === "done" ? COLORS.green : COLORS.accent);
        progressEl.style.color = color;
        fillEl.style.width = (res.fill * 100) + "%";
        fillEl.style.background = color;
        const progress = clamp(Math.floor(Number(luaOr(savedGoals[goal.Id], 0)) || 0), 0, goal.Count);
        previousDone = previousDone && progress >= goal.Count;
      }
    }
    el.mineGoalsCount.textContent = HudText.count(goalDone, goalTotal);

    // daily goals
    const savedDaily = state.DailyGoals || {};
    const dailyDay = Math.floor(Number(state.DailyGoalDay) || 0) || Config.dayNumber(Math.floor(Date.now() / 1000));
    const dailyArea = Config.mineAreaById(Config.dailyMineAreaId(dailyDay));
    const dailyRebirths = Math.max(0, Math.floor(Number(state.Rebirths) || 0));
    const dailyPower = Math.max(0, Math.floor(Number(state.Power) || 0));
    const dailyCapacity = Math.max(0, Math.floor(Number(state.Capacity) || 0));
    const upgradeMaxed = dailyPower >= Config.maxPickaxePower() && dailyCapacity >= Config.maxBagCapacity();
    let dailyDone = 0;
    for (const goal of Config.DAILY_GOALS) {
      const row = el.dailyGoalRows[goal.Id];
      const progressEl = $('[data-field="progress"]', row);
      const fillEl = $('[data-field="fill"]', row);
      $(".r-name", row).textContent = Config.dailyGoalText(goal, dailyDay, lang);
      $(".r-reward", row).textContent = HudText.achievement.reward(goal.Reward, lang);
      const lockedRequired = dailyArea && dailyRebirths < dailyArea.Required ? dailyArea.Required : 0;
      const res = HudText.dailyGoal.row(goal, savedDaily[goal.Id], lang, lockedRequired, upgradeMaxed);
      if (res.done) dailyDone += 1;
      progressEl.textContent = res.text;
      const mutedHint = (goal.AreaGoal && lockedRequired > 0) || (goal.Id === "DailyUpgrade" && upgradeMaxed);
      const color = res.done ? COLORS.green : (mutedHint ? COLORS.muted : COLORS.accent);
      progressEl.style.color = color;
      fillEl.style.width = (res.fill * 100) + "%";
      fillEl.style.background = color;
    }
    el.dailyGoalsCount.textContent = HudText.count(dailyDone, Config.DAILY_GOALS.length);

    // weekly goals
    const savedWeekly = state.WeeklyGoals || {};
    const weeklyWeek = Math.floor(Number(state.WeeklyGoalWeek) || 0);
    const weeklyClaimed = weeklyWeek > 0 && Math.floor(Number(state.WeeklyBonusWeek) || 0) === weeklyWeek;
    let weeklyDone = 0;
    el.weeklyHeader.textContent = HudText.weeklyGoal.header(lang);
    for (const goal of Config.WEEKLY_GOALS) {
      const row = el.weeklyGoalRows[goal.Id];
      const progressEl = $('[data-field="progress"]', row);
      const fillEl = $('[data-field="fill"]', row);
      $(".r-name", row).textContent = entryText(goal, "Text", lang);
      $(".r-reward", row).textContent = HudText.achievement.reward(goal.Reward, lang);
      const res = HudText.weeklyGoal.row(goal, savedWeekly[goal.Id], lang);
      if (res.done) weeklyDone += 1;
      progressEl.textContent = res.text;
      const color = res.done ? COLORS.green : COLORS.accent;
      progressEl.style.color = color;
      fillEl.style.width = (res.fill * 100) + "%";
      fillEl.style.background = color;
    }
    el.weeklyCount.textContent = HudText.count(weeklyDone, Config.WEEKLY_GOALS.length);
    el.weeklyBonus.textContent = weeklyClaimed
      ? HudText.weeklyGoal.claimed(lang)
      : HudText.weeklyGoal.bonus(Config.WEEKLY_GOALS.length, Config.WEEKLY_BONUS_REBIRTH_COINS, lang);
    el.weeklyBonus.style.color = weeklyClaimed ? COLORS.green : COLORS.gold;

    // collection
    const discovered = state.Discoveries || {};
    const records = state.DiscoveryRecords || {};
    let colCount = 0;
    for (const ore of Config.ORES) {
      const colRow = el.collectionRows[ore.Id];
      const statusEl = $('[data-field="status"]', colRow);
      const recordEl = $('[data-field="record"]', colRow);
      $(".r-name", colRow).textContent = entryText(ore, "Name", lang);
      $(".r-reward", colRow).textContent = HudText.collection.reward(ore.DiscoverReward, lang);
      const found = !!discovered[ore.Id];
      if (found) colCount += 1;
      statusEl.textContent = HudText.collection.status(found, lang);
      statusEl.style.color = found ? COLORS.green : COLORS.muted;
      const rec = found ? records[ore.Id] : null;
      // 아직 못 찾은 광물은 어느 광산에서 나오는지 흐리게 알려 준다.
      const area = found ? (rec && rec.Area ? Config.mineAreaById(rec.Area) : null) : Config.oreMineArea(ore.Id);
      if (recordEl) {
        recordEl.textContent = HudText.collection.record(area, lang);
        recordEl.style.color = found ? COLORS.accent : COLORS.muted;
      }
    }
    el.collectionCount.textContent = HudText.count(colCount, Config.ORES.length);
    el.collectionBonus.textContent = HudText.collection.bonus(state.CollectionRewards || {}, lang);

    // settings
    const settings = state.Settings || {};
    el.soundToggle.textContent = HudText.settings.sound(settings.SoundMuted === true, lang);
    el.effectsToggle.textContent = HudText.settings.effects(settings.EffectsReduced === true, lang);
    el.languageToggle.textContent = HudText.settings.language(lang);
  }

  function renderTutorial(state) {
    const lang = uiLang();
    const L = HudText.labelsFor(lang);
    const activeTutorial = !!(state && typeof state.TutorialStep === "number" && state.TutorialStep >= 0);
    if (activeTutorial) guideOpen = false;
    const available = HudText.guideAvailable(state);
    if (!available) guideOpen = false;
    if (el.btnGuide) {
      el.btnGuide.hidden = !available;
      el.btnGuide.textContent = L.menu.guide;
    }
    const text = HudText.tutorial(state, lang, guideOpen);
    const localGuide = text != null && !activeTutorial;
    el.tutorialSkip.textContent = localGuide ? L.hideGuide : L.skip;
    if (text == null) {
      el.tutorial.hidden = true;
      document.body.classList.remove("tutorial-on");
      return;
    }
    el.tutorialText.textContent = text;
    el.tutorial.hidden = false;
    document.body.classList.add("tutorial-on");
  }

  // ------------------------------------------------------------------
  // Scene: lobby and mine views
  // ------------------------------------------------------------------
  let currentSceneKey = null;


  function renderScene(state) {
    const inMine = core.getInMine();
    const key = inMine || "Lobby";
    document.body.classList.toggle("in-mine", !!inMine);
    if (!world) return;
    if (key !== currentSceneKey) {
      currentSceneKey = key;
      const layout = world.enter(key);
      el.sceneTitle.textContent = layout.title;
      el.sceneSubtitle.textContent = layout.subtitle;
      $("#cds-bg").style.background = layout.background;
    }
    world.sync(state);
  }

  // World 3D pad, ore and chest interactions still go through core rules.
  function onWorldInteract(target) {
    if (!target) return;
    if (target.kind === "ore") {
      const mineId = core.getInMine();
      if (!mineId) return;
      core.mineBlockAt(mineId, target.index);
      renderAll();
      return;
    }
    if (target.kind === "chest") {
      const mineId = core.getInMine();
      if (!mineId) return;
      playClick();
      core.openTreasure(mineId);
      renderAll();
      return;
    }
    if (target.kind === "pad") {
      playClick();
      if (target.key === "sell") {
        core.markStation("Sell");
        core.sell(false);
      } else if (target.key === "pickaxe") {
        core.markStation("Pickaxe");
        core.upgradePickaxe();
      } else if (target.key === "bag") {
        core.markStation("Bag");
        core.upgradeBag();
      } else if (target.key === "rebirth") {
        openRebirthPreview();
      } else if (target.key === "pet") {
        togglePanel("pet-panel");
      } else if (target.key === "exit") {
        core.exitMine();
      } else if (target.mineId) {
        core.enterMine(target.mineId);
      }
      renderAll();
    }
  }

  // ------------------------------------------------------------------
  // Actions
  // ------------------------------------------------------------------
  const PANEL_TITLE_KEYS = {
    "shop-panel": "shop",
    "achievements-panel": "achievements",
    "mine-goals-panel": "mineGoals",
    "daily-goals-panel": "dailyGoals",
    "collection-panel": "collection",
    "settings-panel": "settings",
    "inventory-panel": "inventory",
  };

  // Update static labels, panel titles, buttons and world control hints.
  function applyStaticLanguage() {
    const lang = uiLang();
    const L = HudText.labelsFor(lang);
    el.bagTitle.textContent = L.bag;
    el.collectionBtn.textContent = L.collectionButton;
    el.settingsBtn.textContent = L.settingsButton;
    el.bagEmpty.textContent = L.emptyBag;
    el.bagTotalLabel.textContent = L.totalLabel;
    if (el.btnInventory) el.btnInventory.textContent = L.inventoryButton;
    if (el.inventoryHint) el.inventoryHint.textContent = L.inventoryHint;
    if (el.inventoryEmpty) el.inventoryEmpty.textContent = L.inventoryEmpty;
    if (el.hotbarNames && el.hotbarNames[0]) el.hotbarNames[0].textContent = pickLang(lang, "곡괭이", "Pickaxe");
    el.tutorialSkip.textContent = L.skip;
    if (el.btnGuide) el.btnGuide.textContent = L.menu.guide;
    el.btnDaily.textContent = L.menu.daily;
    el.btnShop.textContent = L.menu.shop;
    el.btnAchievements.textContent = L.menu.achievements;
    el.btnMineGoals.textContent = L.menu.mineGoals;
    el.btnDailyGoals.textContent = L.menu.dailyGoals;
    syncMobileMenu();
    for (const name of Object.keys(el.panels)) {
      const panel = el.panels[name];
      const title = $(".popup-title", panel);
      if (title && PANEL_TITLE_KEYS[name]) title.textContent = L[PANEL_TITLE_KEYS[name]];
      if (title && name === "pet-panel") title.textContent = pickLang(lang, "펫 상점", "Pet Shop");
      const close = $(".popup-close", panel);
      if (close) close.textContent = L.close;
    }
    el.shopHint.textContent = HudText.shop.hint(core ? core.getState() : {}, lang);
    el.saveExport.textContent = pickLang(lang, "저장 코드 내보내기", "Export save code");
    el.saveImport.textContent = pickLang(lang, "저장 코드 불러오기", "Import save code");
    el.saveReset.textContent = pickLang(lang, "진행 초기화", "Reset progress");
    el.saveDialogClose.textContent = L.close;
    el.saveDialogCopy.textContent = pickLang(lang, "복사", "Copy");
    if (el.worldHint) el.worldHint.textContent = pickLang(lang, "WASD/방향키 이동 · Space 점프 · 드래그 시점 · E 상호작용 · V 시점 전환", "WASD/Arrows move · Space jump · Drag to look · E interact · V view");
    if (el.touchHint) el.touchHint.textContent = pickLang(lang, "조이스틱으로 이동 · 화면을 드래그해 시점 · 노란 버튼으로 캐기", "Joystick moves · Drag to look · Yellow button mines");
    if (el.sceneSubtitle) el.sceneSubtitle.textContent = pickLang(lang, "광물을 캐고, 팔고, 환생하세요!", "Mine ores, sell them, upgrade, and rebirth!");
    const pageTitle = pickLang(lang, "Deep Mine — 웹 미리보기", "Deep Mine — Web Preview");
    document.title = pageTitle;
    const setMeta = function (selector, content) {
      const node = $(selector);
      if (node) node.setAttribute("content", content);
    };
    const description = pickLang(lang,
      "Roblox Deep Mine 게임을 브라우저에서 3인칭·1인칭 3D로 미리 보는 페이지입니다. 같은 규칙과 HUD로 채굴·판매·강화·환생을 해 볼 수 있습니다.",
      "Preview Roblox Deep Mine in a 3D browser experience. Mine ores, sell them, upgrade your gear, and rebirth with the same game rules and HUD.");
    const shareDescription = pickLang(lang,
      "광물을 캐고, 팔고, 환생하는 3D 채굴 게임을 브라우저에서 바로 해 보세요.",
      "Mine ores, sell them, upgrade your gear, and rebirth in this 3D mining game.");
    setMeta('meta[name="description"]', description);
    setMeta('meta[property="og:title"]', pageTitle);
    setMeta('meta[property="og:description"]', shareDescription);
    setMeta('meta[name="twitter:title"]', pageTitle);
    setMeta('meta[name="twitter:description"]', shareDescription);
    if (el.viewBtn) {
      const mode = world && world.getViewMode ? world.getViewMode() : "third";
      el.viewBtn.setAttribute("aria-label", mode === "first"
        ? pickLang(lang, "3인칭 시점으로 전환", "Switch to third-person view")
        : pickLang(lang, "1인칭 시점으로 전환", "Switch to first-person view"));
    }
    if (el.jumpBtn) { el.jumpBtn.textContent = pickLang(lang, "점프", "Jump"); el.jumpBtn.setAttribute("aria-label", pickLang(lang, "점프", "Jump")); }
    if (el.actionBtn) el.actionBtn.setAttribute("aria-label", pickLang(lang, "상호작용", "Interact"));
    if (el["joy"]) el["joy"].setAttribute("aria-label", pickLang(lang, "이동 조이스틱", "Move joystick"));
    if (el["canvas"]) el["canvas"].setAttribute("aria-label", pickLang(lang, "3D 게임 화면", "3D game view"));
    document.documentElement.lang = lang === "en" ? "en" : "ko";
    applyBagLayout();
  }

  // ------------------------------------------------------------------
  // Render all
  // ------------------------------------------------------------------
  function renderAll() {
    if (!core) return;
    const state = core.getState();
    renderStatus(state);
    renderButtons(state);
    renderBag(state);
    renderPanels(state);
    renderRebirthPreview();
    renderTutorial(state);
    renderFeedback(state);
    renderScene(state);
    document.body.classList.toggle("effects-reduced", state.Settings.EffectsReduced === true);
  }

  function updateHudScale() {
    const w = window.innerWidth;
    const h = window.innerHeight;
    const scale = hudScaleFor(w, h);
    const virtualWidth = w / scale;
    const virtualHeight = h / scale;
    const compact = virtualWidth < COMPACT_THRESHOLD;
    const lifted = compact && virtualHeight >= 760;
    const root = $("#hud-root");
    root.style.width = virtualWidth + "px";
    root.style.height = virtualHeight + "px";
    root.style.transform = "scale(" + scale + ")";
    root.style.setProperty("--hotbar-bottom", Math.ceil(lifted ? 152 / scale : 12) + "px");
    document.body.classList.toggle("hud-compact", compact);
    document.body.classList.toggle("hud-lifted", lifted);
    if (!compact) closeMobileMenu();
  }

  // ------------------------------------------------------------------
  // Save and save-code tools
  // ------------------------------------------------------------------
  let saveDisabled = false;
  let saveDialogMode = null;

  function loadSave() {
    try {
      const raw = localStorage.getItem(SAVE_KEY);
      if (!raw) return null;
      return JSON.parse(raw);
    } catch (e) {
      return null;
    }
  }
  function saveNow() {
    if (!core || saveDisabled) return;
    try {
      localStorage.setItem(SAVE_KEY, JSON.stringify(core.exportSave()));
    } catch (e) { /* private mode or quota: preview still runs */ }
  }

  function setSaveDialogMessage(text, ok) {
    el.saveDialogError.textContent = text || "";
    el.saveDialogError.style.color = ok ? COLORS.green : "#ff9a9a";
  }

  function openSaveDialog(mode) {
    if (!el.saveDialog) return;
    saveDialogMode = mode;
    setSaveDialogMessage("", false);
    el.saveDialogText.hidden = false;
    el.saveDialogCopy.hidden = false;
    el.saveDialogApply.hidden = false;
    const lang = uiLang();
    if (mode === "export") {
      el.saveDialogTitle.textContent = pickLang(lang, "저장 코드 내보내기", "Export save code");
      el.saveDialogNote.textContent = pickLang(lang, "아래 코드를 복사해 보관하세요. 같은 코드를 불러오면 지금 진행이 복구됩니다.", "Copy the code below and keep it safe. Load the same code to restore this progress.");
      let code = "";
      try { code = SaveCode ? SaveCode.encode(core.exportSave(), lang) : ""; } catch (e) { code = ""; }
      el.saveDialogText.readOnly = true;
      el.saveDialogText.value = code;
      el.saveDialogCopy.hidden = false;
      el.saveDialogApply.hidden = true;
      if (!code) setSaveDialogMessage(pickLang(lang, "저장 코드를 만들 수 없습니다.", "Could not create a save code."), false);
      el.saveDialogText.focus();
      el.saveDialogText.select();
    } else if (mode === "import") {
      el.saveDialogTitle.textContent = pickLang(lang, "저장 코드 불러오기", "Import save code");
      el.saveDialogNote.textContent = pickLang(lang, "저장 코드를 붙여넣고 적용을 누르면 그 진행으로 바뀝니다. 지금 진행은 덮어써집니다.", "Paste a save code and press Apply to switch to that progress. Your current progress will be overwritten.");
      el.saveDialogText.readOnly = false;
      el.saveDialogText.value = "";
      el.saveDialogCopy.hidden = true;
      el.saveDialogApply.hidden = false;
      el.saveDialogApply.textContent = pickLang(lang, "적용", "Apply");
      el.saveDialogText.focus();
    } else {
      el.saveDialogTitle.textContent = pickLang(lang, "진행 초기화", "Reset progress");
      el.saveDialogNote.textContent = pickLang(lang, "모든 진행과 저장을 지우고 처음부터 시작합니다. 되돌릴 수 없습니다.", "Erase all progress and saves and start over. This cannot be undone.");
      el.saveDialogText.hidden = true;
      el.saveDialogText.readOnly = true;
      el.saveDialogText.value = "";
      el.saveDialogCopy.hidden = true;
      el.saveDialogApply.hidden = false;
      el.saveDialogApply.textContent = pickLang(lang, "초기화", "Reset");
    }
    el.saveDialog.classList.add("open");
  }

  function closeSaveDialog() {
    if (!el.saveDialog) return;
    el.saveDialog.classList.remove("open");
    saveDialogMode = null;
    setSaveDialogMessage("", false);
  }

  function copySaveCode() {
    const text = el.saveDialogText.value || "";
    if (!text) return;
    function fallback() {
      el.saveDialogText.focus();
      el.saveDialogText.select();
      let ok = false;
      try { ok = document.execCommand("copy"); } catch (e) { ok = false; }
      const lang = uiLang();
      setSaveDialogMessage(ok ? pickLang(lang, "복사했습니다.", "Copied.") : pickLang(lang, "복사할 수 없으면 코드를 직접 선택해 복사하세요.", "If copying fails, select the code and copy it manually."), ok);
    }
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(function () {
        setSaveDialogMessage(pickLang(uiLang(), "복사했습니다.", "Copied."), true);
      }, fallback);
    } else {
      fallback();
    }
  }

  function applySaveDialog() {
    if (saveDialogMode === "reset") {
      saveDisabled = true;
      try { localStorage.removeItem(SAVE_KEY); } catch (e) { /* ignore */ }
      window.location.reload();
      return;
    }
    if (saveDialogMode !== "import") return;
    const lang = uiLang();
    const res = SaveCode ? SaveCode.decode(el.saveDialogText.value, lang) : { ok: false, error: pickLang(lang, "저장 코드 도구를 불러오지 못했습니다.", "Could not load the save code tool.") };
    if (!res.ok) {
      setSaveDialogMessage(res.error, false);
      return;
    }
    let clean = null;
    try { clean = Core.sanitize(res.save, Config); } catch (e) { clean = null; }
    if (!clean || typeof clean !== "object") {
      setSaveDialogMessage(pickLang(lang, "저장 데이터를 확인할 수 없습니다.", "Could not read the save data."), false);
      return;
    }
    try {
      saveDisabled = true;
      localStorage.setItem(SAVE_KEY, JSON.stringify(clean));
      window.location.reload();
    } catch (e) {
      saveDisabled = false;
      setSaveDialogMessage(pickLang(lang, "저장을 쓸 수 없습니다. 브라우저 저장 공간을 확인해 주세요.", "Could not write the save. Check your browser storage space."), false);
    }
  }

  // ------------------------------------------------------------------
  // Init
  // ------------------------------------------------------------------
  function init() {
    el.sceneTitle = $("#scene-title");
    el.sceneSubtitle = $("#scene-subtitle");
    el.worldHint = $("#world-hint");
    el.touchHint = $("#world-touch-hint");
    el.jumpBtn = $("#world-jump-btn");
    el.viewBtn = $("#world-view-btn");
    el.actionBtn = $("#world-action");
    el["joy"] = $("#world-joy");
    el["canvas"] = $("#world-canvas");

    core = Core.createGame({
      data: loadSave(),
      hooks: {
        onNotify: showToast,
        onHit: handleHit,
        onChange: function () { renderAll(); },
      },
      schedule: function (fn, ms) { return setTimeout(fn, ms); },
    });
    buildHud();
    applyStaticLanguage();

    if (World3D) {
      world = World3D.create({
        canvas: $("#world-canvas"),
        config: Config,
        elements: {
          joy: $("#world-joy"),
          joyKnob: $("#world-joy-knob"),
          prompt: $("#world-prompt"),
          action: $("#world-action"),
          actionLabel: $("#world-action-label"),
          actionHold: $("#world-action-hold"),
          viewBtn: $("#world-view-btn"),
          jumpBtn: $("#world-jump-btn"),
        },
        getBlocks: function (mineId) { return core.getMineBlocks(mineId); },
        getMineDelayMs: function () {
          const data = core.getData();
          const ability = Config.abilityFor(data);
          const mult = (ability && ability.CooldownMultiplier) || 1;
          return Math.round((Config.mineCooldown(data.RebirthShop.MiningSpeed || 0) * mult + 0.01) * 1000);
        },
        getLanguage: function () { return uiLang(); },
        onInteract: onWorldInteract,
      });
    }

    // HUD buttons
    el.btnMobileMenu.addEventListener("click", function () {
      playClick();
      mobileMenuOpen = !mobileMenuOpen;
      syncMobileMenu();
    });
    el.btnDaily.addEventListener("click", function () { playClick(); closeMobileMenu(); core.claimDaily(); renderAll(); });
    el.btnShop.addEventListener("click", function () { playClick(); closeMobileMenu(); togglePanel("shop-panel"); });
    el.btnAchievements.addEventListener("click", function () { playClick(); closeMobileMenu(); togglePanel("achievements-panel"); });
    el.btnMineGoals.addEventListener("click", function () { playClick(); closeMobileMenu(); togglePanel("mine-goals-panel"); });
    el.btnDailyGoals.addEventListener("click", function () { playClick(); closeMobileMenu(); togglePanel("daily-goals-panel"); });
    el.btnGuide.addEventListener("click", function () {
      playClick();
      if (!HudText.guideAvailable(core.getState())) return;
      guideOpen = !guideOpen;
      renderAll();
    });
    $("#btn-collection").addEventListener("click", function () { playClick(); togglePanel("collection-panel"); });
    $("#btn-settings").addEventListener("click", function () { playClick(); togglePanel("settings-panel"); });
    el.btnInventory.addEventListener("click", function () { playClick(); togglePanel("inventory-panel"); });
    el.bagToggle.addEventListener("click", function () {
      playClick();
      bagCollapsed = !bagCollapsed;
      applyBagLayout();
    });

    el.tutorialSkip.addEventListener("click", function () {
      playClick();
      const state = core.getState();
      if (state && typeof state.TutorialStep === "number" && state.TutorialStep < 0) {
        guideOpen = false;
        renderAll();
        return;
      }
      guideOpen = false;
      core.skipTutorial();
      renderAll();
    });

    // 모바일 첫 조작 안내는 화면을 처음 만지면 사라진다.
    const dismissTouchHint = function () {
      if (el.touchHint) el.touchHint.classList.add("dismissed");
    };
    [el["joy"], el.actionBtn, el["canvas"]].forEach(function (target) {
      if (!target) return;
      target.addEventListener("pointerdown", dismissTouchHint, { passive: true });
      target.addEventListener("touchstart", dismissTouchHint, { passive: true });
    });

    // popup delegation: close buttons, buy buttons
    el.hud.addEventListener("click", function (e) {
      const closeBtn = e.target.closest("[data-close]");
      if (closeBtn) {
        playClick();
        closePanel(closeBtn.dataset.close);
        return;
      }
      const buyBtn = e.target.closest("[data-buy]");
      if (buyBtn) {
        playClick();
        core.buyShop(buyBtn.dataset.buy);
        renderAll();
        return;
      }
      const petEggBtn = e.target.closest("[data-pet-egg]");
      if (petEggBtn) {
        playClick();
        core.hatchPet(petEggBtn.dataset.petEgg);
        renderAll();
        saveNow();
        return;
      }
      const petEquipBtn = e.target.closest("[data-pet-equip]");
      if (petEquipBtn) {
        playClick();
        core.equipPet(petEquipBtn.dataset.petEquip);
        renderAll();
        saveNow();
        return;
      }
      const abilityBtn = e.target.closest("[data-ability]");
      if (abilityBtn) {
        playClick();
        core.chooseAbility(abilityBtn.dataset.ability);
        renderAll();
      }
    });

    el.rebirthPreviewConfirm.addEventListener("click", function () {
      if (!rebirthPreview || rebirthPreview.Ready !== true) return;
      playClick();
      const done = core.rebirth();
      if (done) {
        rebirthPreview = null;
        el.rebirthPreviewPanel.classList.remove("open");
      }
      renderAll();
      saveNow();
    });
    el.soundToggle.addEventListener("click", function () {
      const data = core.getData();
      data.SoundMuted = !data.SoundMuted;
      if (!data.SoundMuted) playClick();
      renderAll();
      saveNow();
      showToast(HudText.settings.soundToast(data.SoundMuted, uiLang()));
    });
    el.effectsToggle.addEventListener("click", function () {
      const data = core.getData();
      data.EffectsReduced = !data.EffectsReduced;
      playClick();
      renderAll();
      saveNow();
      showToast(HudText.settings.effectsToast(data.EffectsReduced, uiLang()));
    });
    el.languageToggle.addEventListener("click", function () {
      playClick();
      const next = uiLang() === "en" ? "ko" : "en";
      core.setLanguage(next);
      applyStaticLanguage();
      if (world) world.relocalize();
      currentSceneKey = null;
      renderAll();
      saveNow();
      showToast(HudText.settings.languageToast(next));
    });
    el.saveExport.addEventListener("click", function () { playClick(); openSaveDialog("export"); });
    el.saveImport.addEventListener("click", function () { playClick(); openSaveDialog("import"); });
    el.saveReset.addEventListener("click", function () { playClick(); openSaveDialog("reset"); });
    el.saveDialogClose.addEventListener("click", function () { playClick(); closeSaveDialog(); });
    el.saveDialogCopy.addEventListener("click", function () { playClick(); copySaveCode(); });
    el.saveDialogApply.addEventListener("click", function () { playClick(); applySaveDialog(); });
    document.addEventListener("keydown", function (e) {
      if (e.key === "Escape" && el.saveDialog && el.saveDialog.classList.contains("open")) closeSaveDialog();
    });

    window.addEventListener("resize", updateHudScale);
    window.addEventListener("pagehide", saveNow);
    window.addEventListener("beforeunload", saveNow);
    document.addEventListener("visibilitychange", function () {
      if (document.visibilityState === "hidden") saveNow();
    });

    updateHudScale();
    renderAll();
    showToast(HudText.welcomeFor(uiLang()));

    let lastTick = performance.now();
    setInterval(function () {
      const now = performance.now();
      const dt = Math.min(1, (now - lastTick) / 1000);
      lastTick = now;
      const changed = core.tick(dt);
      const state = core.getState();
      if (changed) renderAll();
      else if (state.Boss || (state.Combo && state.Combo.Count > 0)) renderStatus(state);
    }, 100);
    setInterval(saveNow, 5000);

    // expose a small hook for debugging from the browser console
    window.__deepMine = { core, renderAll, showToast, world: world };
  }

  if (typeof module !== "undefined" && module.exports) {
    module.exports = HudText;
  } else if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
})();
