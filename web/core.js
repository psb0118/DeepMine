/* Deep Mine web preview game logic.
 * This mirrors the server rules in src/Main.lua and src/DataService.lua so
 * the browser preview behaves like the Roblox game (same prices, rewards,
 * quests, goals, shop effects and save fields).
 */
(function (root) {
  "use strict";

  const Config = root.DeepMineConfig || (typeof require !== "undefined" ? require("./config.js") : null);

  function clamp(value, lo, hi) {
    return Math.min(hi, Math.max(lo, value));
  }

  function num(value, fallback) {
    const n = Number(value);
    return Number.isFinite(n) ? n : fallback;
  }

  // DataService.lua sanitize: fill missing fields with defaults and clamp bad values.
  function sanitize(raw, config) {
    config = config || Config;
    const d = config.defaultData();
    if (!raw || typeof raw !== "object") return d;
    d.Version = config.DATA_VERSION;
    d.Coins = Math.max(0, Math.floor(num(raw.Coins, 0)));
    d.PickaxePower = clamp(Math.floor(num(raw.PickaxePower, 1)), 1, 100);
    d.BagCapacity = clamp(Math.floor(num(raw.BagCapacity, d.BagCapacity)), 10, 100000);
    d.Rebirths = Math.max(0, Math.floor(num(raw.Rebirths, 0)));
    d.RebirthCoins = Math.max(0, Math.floor(num(raw.RebirthCoins, 0)));
    d.BossKills = clamp(Math.floor(num(raw.BossKills, 0)), 0, 1000000000);
    if (raw.RebirthShop && typeof raw.RebirthShop === "object") {
      for (const item of config.REBIRTH_SHOP) {
        const level = Math.floor(num(raw.RebirthShop[item.Id], 0));
        d.RebirthShop[item.Id] = clamp(level, 0, item.MaxLevel);
      }
    }
    const rawStats = raw.Stats && typeof raw.Stats === "object" ? raw.Stats : {};
    d.Stats.Mined = clamp(Math.floor(num(rawStats.Mined, 0)), 0, 1000000000);
    d.Stats.Sold = clamp(Math.floor(num(rawStats.Sold, 0)), 0, 1000000000);
    if (raw.Achievements && typeof raw.Achievements === "object") {
      for (const achievement of config.ACHIEVEMENTS) {
        if (raw.Achievements[achievement.Id]) d.Achievements[achievement.Id] = true;
      }
    }
    if (raw.Discoveries && typeof raw.Discoveries === "object") {
      for (const ore of config.ORES) {
        if (raw.Discoveries[ore.Id]) d.Discoveries[ore.Id] = true;
      }
    }
    if (raw.DiscoveryRecords && typeof raw.DiscoveryRecords === "object") {
      for (const ore of config.ORES) {
        const rec = raw.DiscoveryRecords[ore.Id];
        if (d.Discoveries[ore.Id] && rec && typeof rec === "object") {
          const area = typeof rec.Area === "string" && config.mineAreaById(rec.Area) ? rec.Area : null;
          let at = Math.floor(num(rec.At, 0));
          if (at < 0) at = 0;
          if (area) d.DiscoveryRecords[ore.Id] = { Area: area, At: at };
        }
      }
    }
    // 광산별 도감 완성 보상: 보상을 받은 광산만 남기고, 이미 도감을 다 채운 저장은 받은 것으로 표시한다.
    d.CollectionRewards = {};
    if (raw.CollectionRewards && typeof raw.CollectionRewards === "object") {
      for (const area of config.MINE_AREAS) {
        if (raw.CollectionRewards[area.Id]) d.CollectionRewards[area.Id] = true;
      }
    }
    for (const area of config.MINE_AREAS) {
      if (config.mineCollectionDone(d.Discoveries, area.Id)) d.CollectionRewards[area.Id] = true;
    }
    d.LastDaily = Math.max(0, Math.floor(num(raw.LastDaily, 0)));
    d.DailyStreak = clamp(Math.floor(num(raw.DailyStreak, 0)), 0, 1000000);
    d.MinerRank = clamp(Math.floor(num(raw.MinerRank, 1)), 1, config.MINER_RANKS.length);
    d.LastSeen = Math.max(0, Math.floor(num(raw.LastSeen, 0)));
    d.TutorialStep = clamp(Math.floor(num(raw.TutorialStep, 0)), -1, config.TUTORIAL_STEPS.length);
    d.SoundMuted = raw.SoundMuted === true;
    d.EffectsReduced = raw.EffectsReduced === true;
    d.Language = raw.Language === "en" ? "en" : config.DEFAULT_LANGUAGE;
    d.PickaxeSkin = config.normalizePickaxeSkin(raw.PickaxeSkin);
    // 펫: 보유한 펫과 레벨만 남기고, 장착 펫은 실제로 보유한 펫일 때만 유지한다.
    if (raw.Pets && typeof raw.Pets === "object") {
      for (const id of Object.keys(raw.Pets)) {
        if (!config.petById(id) || typeof raw.Pets[id] !== "number") continue;
        const n = Math.floor(raw.Pets[id]);
        if (Number.isFinite(n) && n >= 1) d.Pets[id] = clamp(n, 1, config.PET_MAX_LEVEL);
      }
    }
    if (typeof raw.EquippedPet === "string" && d.Pets[raw.EquippedPet]) d.EquippedPet = raw.EquippedPet;
    d.SpecialAbility = config.abilityUnlocked(d.Rebirths, raw.SpecialAbility) ? raw.SpecialAbility : "";
    if (raw.VisitedMines && typeof raw.VisitedMines === "object") {
      for (const areaId of Object.keys(config.MINE_FIRST_VISIT_REWARDS)) {
        if (raw.VisitedMines[areaId]) d.VisitedMines[areaId] = true;
      }
    }
    if (raw.FoundTreasures && typeof raw.FoundTreasures === "object") {
      for (const areaId of Object.keys(config.MINE_TREASURES)) {
        if (raw.FoundTreasures[areaId]) d.FoundTreasures[areaId] = true;
      }
    }
    if (raw.ExplorationFinds && typeof raw.ExplorationFinds === "object") {
      for (const areaId of Object.keys(config.EXPLORATION_FIRST_FINDS)) {
        if (raw.ExplorationFinds[areaId] === true) d.ExplorationFinds[areaId] = true;
      }
    }
    if (raw.MineGoals && typeof raw.MineGoals === "object") {
      for (const areaId of Object.keys(config.MINE_GOALS)) {
        let previousDone = true;
        for (const goal of config.MINE_GOALS[areaId]) {
          let n = 0;
          if (previousDone) {
            n = Math.floor(num(raw.MineGoals[goal.Id], 0));
            n = clamp(n, 0, goal.Count);
            if (n > 0) d.MineGoals[goal.Id] = n;
          }
          previousDone = previousDone && n >= goal.Count;
        }
      }
    }
    d.DailyGoalDay = Math.max(0, Math.floor(num(raw.DailyGoalDay, 0)));
    if (raw.DailyGoals && typeof raw.DailyGoals === "object") {
      for (const goal of config.DAILY_GOALS) {
        let n = Math.floor(num(raw.DailyGoals[goal.Id], 0));
        n = clamp(n, 0, goal.Count);
        if (n > 0) d.DailyGoals[goal.Id] = n;
      }
    }
    d.WeeklyGoalWeek = Math.max(0, Math.floor(num(raw.WeeklyGoalWeek, 0)));
    d.WeeklyBonusWeek = Math.max(0, Math.floor(num(raw.WeeklyBonusWeek, 0)));
    if (raw.WeeklyGoals && typeof raw.WeeklyGoals === "object") {
      for (const goal of config.WEEKLY_GOALS) {
        let n = Math.floor(num(raw.WeeklyGoals[goal.Id], 0));
        n = clamp(n, 0, goal.Count);
        if (n > 0) d.WeeklyGoals[goal.Id] = n;
      }
    }
    const maxStep = config.QUESTS.length + 1;
    d.QuestStep = clamp(Math.floor(num(raw.QuestStep, 1)), 1, maxStep);
    const quest = config.QUESTS[d.QuestStep - 1];
    if (quest) d.QuestProgress = clamp(Math.floor(num(raw.QuestProgress, 0)), 0, quest.Count - 1);
    else d.QuestProgress = 0;
    const maxRepeat = Math.max(config.REPEAT_QUESTS.length, 1);
    d.RepeatStep = clamp(Math.floor(num(raw.RepeatStep, 1)), 1, maxRepeat);
    const repeatQuest = config.REPEAT_QUESTS[d.RepeatStep - 1];
    if (repeatQuest) d.RepeatProgress = clamp(Math.floor(num(raw.RepeatProgress, 0)), 0, repeatQuest.Count - 1);
    else d.RepeatProgress = 0;
    if (raw.Ores && typeof raw.Ores === "object") {
      for (const id of Object.keys(raw.Ores)) {
        const amount = raw.Ores[id];
        if (typeof amount === "number" && config.oreById(id)) {
          const n = clamp(Math.floor(amount), 0, 100000000);
          if (n > 0) d.Ores[id] = n;
        }
      }
    }
    return d;
  }

  function chooseOre(config, rng, minDepth, maxDepth, biasOres, excludeOreId) {
    const pool = [];
    const chances = [];
    let total = 0;
    for (const ore of config.ORES) {
      if (ore.Depth >= minDepth && ore.Depth <= maxDepth && ore.Id !== excludeOreId) {
        pool.push(ore);
        let chance = ore.Chance;
        if (biasOres && biasOres[ore.Id]) chance = chance * 2;
        chances.push(chance);
        total += chance;
      }
    }
    if (total <= 0) {
      if (excludeOreId) return chooseOre(config, rng, minDepth, maxDepth, biasOres, null);
      return config.ORES[0];
    }
    const roll = rng() * total;
    let sum = 0;
    for (let i = 0; i < pool.length; i++) {
      sum += chances[i];
      if (roll <= sum) return pool[i];
    }
    return pool[0];
  }

  function createWorld(config, rng) {
    const world = {};
    for (const mineId of Object.keys(config.MINES)) {
      const def = config.MINES[mineId];
      const blocks = [];
      for (let row = 0; row < def.Rows; row++) {
        const tier = def.TierForRow(row);
        for (let col = 0; col < def.Cols; col++) {
          const ore = chooseOre(config, rng, def.MinDepth, tier, def.BiasOres);
          blocks.push({
            index: blocks.length,
            mineId,
            row,
            col,
            respawnMaxDepth: tier,
            oreId: ore.Id,
            health: ore.Health,
            maxHealth: ore.Health,
            alive: true,
            damaged: false,
            respawnAt: 0,
          });
        }
      }
      world[mineId] = blocks;
    }
    return world;
  }

  function formatDuration(seconds, lang) {
    const english = lang === "en";
    const minutes = Math.max(1, Math.floor(seconds / 60));
    if (minutes >= 60) {
      const hours = Math.floor(minutes / 60);
      const rest = minutes % 60;
      if (rest > 0) return english ? hours + "h " + rest + "m" : hours + "시간 " + rest + "분";
      return english ? hours + "h" : hours + "시간";
    }
    return english ? minutes + "m" : minutes + "분";
  }

  function createGame(options) {
    options = options || {};
    const config = options.config || Config;
    const hooks = options.hooks || {};
    const nowSec = options.now || function () { return Date.now() / 1000; };
    const rng = options.rng || Math.random;
    const schedule = options.schedule || function (fn, ms) { return setTimeout(fn, ms); };

    const data = sanitize(options.data, config);
    // Main.lua onPlayer: keep tutorial text in step with quest progress.
    if (data.TutorialStep !== -1) {
      if (data.QuestStep > config.QUESTS.length) data.TutorialStep = -1;
      else data.TutorialStep = clamp(data.QuestStep - 1, 0, config.TUTORIAL_STEPS.length);
    }

    const world = options.world || createWorld(config, rng);
    const runtime = {
      inMine: null,
      lastMine: -Infinity,
      stationUsed: { Sell: false, Pickaxe: false, Bag: false },
      autoTimer: 3,
      bossCharge: 0,
      boss: null,
      comboCount: 0,
      comboLast: -Infinity,
      coopOthers: clamp(Math.floor(num(options.coopOthers, 0)), 0, 1000000000),
    };

    function notify(msg) {
      if (msg && hooks.onNotify) hooks.onNotify(msg);
    }

    // Main.lua playerLanguage: saved language setting ("ko" or "en").
    function language() {
      return config.normalizeLanguage(data.Language);
    }

    function isEnglish() {
      return language() === "en";
    }

    function pick(ko, en) {
      return isEnglish() ? en : ko;
    }

    function textOf(entry, field) {
      return config.textFor(entry, field, language());
    }

    function countOres() {
      let n = 0;
      for (const id of Object.keys(data.Ores)) n += data.Ores[id];
      return n;
    }

    function valueMultiplier() {
      return config.valueMultiplier(data);
    }

    function petBonuses(source) {
      const d = source && typeof source === "object" ? source : data;
      let sell = 0, luck = 0;
      const pet = config.petById(d.EquippedPet);
      const owned = pet && d.Pets && typeof d.Pets === "object" ? d.Pets[pet.Id] : null;
      const level = clamp(Math.floor(num(owned, 0)), 0, config.PET_MAX_LEVEL);
      if (pet && level > 0) {
        if (pet.Effect === "Sell") sell = pet.Bonus * level;
        else if (pet.Effect === "Luck") luck = pet.Bonus * level;
      }
      if (config.petSetComplete(d.Pets)) {
        sell += config.PET_SET_SELL_BONUS;
        luck += config.PET_SET_LUCK_BONUS;
      }
      return { sell: sell, luck: luck };
    }

    function sellTotal() {
      const mult = valueMultiplier();
      const petSell = petBonuses().sell;
      let total = 0;
      for (const ore of config.ORES) {
        const n = data.Ores[ore.Id];
        if (n && n > 0) {
          let value = config.stackValue(ore, n, mult);
          if (petSell > 0) value = Math.floor(value * (1 + petSell));
          total += value;
        }
      }
      return total;
    }

    function oreSummary() {
      const parts = [];
      for (const ore of config.ORES) {
        const n = data.Ores[ore.Id];
        if (n && n > 0) parts.push(textOf(ore, "Name") + " " + n);
      }
      return parts.join(" · ");
    }

    function miningReach() {
      return config.MAX_MINE_DISTANCE + config.SHOP_REACH_PER_LEVEL * data.RebirthShop.Reach;
    }

    function normalizeAreaId(areaId) {
      return areaId == null || areaId === "Main" ? "Mine" : areaId;
    }

    function areaTitle(areaId) {
      const info = config.mineAreaById(normalizeAreaId(areaId));
      return info ? textOf(info, "Title") : normalizeAreaId(areaId);
    }

    function refreshDailyGoals() {
      const today = config.dayNumber(Math.floor(nowSec()));
      if (!data.DailyGoals || typeof data.DailyGoals !== "object") data.DailyGoals = {};
      if (data.DailyGoalDay !== today) {
        data.DailyGoalDay = today;
        data.DailyGoals = {};
        return true;
      }
      return false;
    }

    function refreshWeeklyGoals() {
      const week = config.weekNumber(Math.floor(nowSec()));
      if (!data.WeeklyGoals || typeof data.WeeklyGoals !== "object") data.WeeklyGoals = {};
      if (data.WeeklyGoalWeek !== week) {
        data.WeeklyGoalWeek = week;
        data.WeeklyGoals = {};
        return true;
      }
      return false;
    }

    function questInfo() {
      const quest = config.QUESTS[data.QuestStep - 1];
      if (quest) {
        return {
          Id: quest.Id,
          Target: quest.Target,
          Step: data.QuestStep,
          Total: config.QUESTS.length,
          Label: pick("목표 ", "Quest ") + data.QuestStep + " / " + config.QUESTS.length,
          Text: textOf(quest, "Text"),
          Hint: textOf(quest, "Hint"),
          Progress: data.QuestProgress,
          Count: quest.Count,
          Reward: quest.Reward,
        };
      }
      const repeatQuest = config.REPEAT_QUESTS[data.RepeatStep - 1];
      if (!repeatQuest) return null;
      return {
        Id: repeatQuest.Id,
        Target: repeatQuest.Target,
        Step: data.RepeatStep,
        Total: config.REPEAT_QUESTS.length,
        Repeat: true,
        Label: pick("반복 목표 ", "Repeat ") + data.RepeatStep + " / " + config.REPEAT_QUESTS.length,
        Text: textOf(repeatQuest, "Text"),
        Hint: textOf(repeatQuest, "Hint"),
        Progress: data.RepeatProgress,
        Count: repeatQuest.Count,
        Reward: repeatQuest.Reward,
      };
    }

    function getState() {
      refreshDailyGoals();
      return {
        Area: runtime.inMine || "Lobby",
        Coins: data.Coins,
        Power: data.PickaxePower,
        Capacity: data.BagCapacity,
        Used: countOres(),
        Ores: data.Ores,
        Rebirths: data.Rebirths,
        RebirthCoins: data.RebirthCoins,
        BossKills: data.BossKills || 0,
        MinerRank: data.MinerRank || 1,
        Shop: data.RebirthShop,
        Stats: data.Stats,
        Achievements: data.Achievements,
        Discoveries: data.Discoveries,
        DiscoveryRecords: data.DiscoveryRecords || {},
        CollectionRewards: data.CollectionRewards || {},
        Stations: {
          Sell: runtime.stationUsed.Sell === true,
          Pickaxe: runtime.stationUsed.Pickaxe === true,
          Bag: runtime.stationUsed.Bag === true,
        },
        Multiplier: valueMultiplier(),
        SellTotal: sellTotal(),
        Quest: questInfo(),
        Settings: {
          SoundMuted: data.SoundMuted === true,
          EffectsReduced: data.EffectsReduced === true,
          Language: language(),
        },
        TutorialStep: data.TutorialStep || 0,
        FoundTreasures: data.FoundTreasures || {},
        MineGoals: data.MineGoals || {},
        DailyGoalDay: data.DailyGoalDay || 0,
        DailyGoals: data.DailyGoals || {},
        DailyMineArea: config.dailyMineAreaId(data.DailyGoalDay || config.dayNumber(Math.floor(nowSec()))),
        WeeklyGoalWeek: data.WeeklyGoalWeek || 0,
        WeeklyGoals: data.WeeklyGoals || {},
        WeeklyBonusWeek: data.WeeklyBonusWeek || 0,
        Coop: config.coopBonus(runtime.coopOthers),
        NextBoss: config.nextBossRemaining(runtime.bossCharge),
        Combo: (function () {
          const comboNow = nowSec();
          const active = (data.Rebirths || 0) >= config.MINING_COMBO.MinRebirths && runtime.comboCount > 0
            && (comboNow - runtime.comboLast) <= config.MINING_COMBO.Window;
          return {
            Count: active ? runtime.comboCount : 0,
            EndsAt: active ? Math.floor(comboNow) + config.MINING_COMBO.Window : 0,
          };
        })(),
        PickaxeSkin: data.PickaxeSkin || config.DEFAULT_PICKAXE_SKIN,
        Pets: data.Pets || {},
        EquippedPet: data.EquippedPet || "",
        PetSellBonus: petBonuses().sell,
        PetLuckBonus: petBonuses().luck,
        PetSetComplete: config.petSetComplete(data.Pets),
        ExplorationFinds: data.ExplorationFinds || {},
        SpecialAbility: data.SpecialAbility || "",
        Boss: runtime.boss ? {
          Active: true,
          Area: runtime.boss.mineId,
          EndsAt: runtime.boss.expiresAt,
          Health: runtime.boss.block.health,
          MaxHealth: runtime.boss.maxHealth,
        } : null,
        LuckyVein: { Active: false, Area: null, EndsAt: 0 },
        DailyAvailable: data.LastDaily < config.dayNumber(Math.floor(nowSec())),
      };
    }

    function questMatches(quest, questId) {
      if (quest.Id === questId) return true;
      return quest.AlsoIds != null && quest.AlsoIds[questId] === true;
    }

    function advanceQuest(questId, amount) {
      if (!questId) return null;
      const step = Math.max(1, Math.floor(amount || 1));
      const quest = config.QUESTS[data.QuestStep - 1];
      if (quest) {
        if (!questMatches(quest, questId)) return null;
        data.QuestProgress += step;
        if (data.QuestProgress < quest.Count) return null;
        data.QuestProgress = 0;
        data.QuestStep += 1;
        data.Coins += quest.Reward;
        if (data.TutorialStep !== -1) {
          if (data.QuestStep > config.QUESTS.length) data.TutorialStep = -1;
          else data.TutorialStep = clamp(data.QuestStep - 1, 0, config.TUTORIAL_STEPS.length);
        }
        let msg = pick("목표 완료! ", "Quest complete! ") + textOf(quest, "Text") + " (+" + quest.Reward + pick(" 코인)", " coins)");
        if (!config.QUESTS[data.QuestStep - 1]) {
          msg += pick(" 모든 목표 완료!", " All quests complete!");
          if (data.TutorialStep !== -1) data.TutorialStep = -1;
        }
        return msg;
      }
      const repeatQuest = config.REPEAT_QUESTS[data.RepeatStep - 1];
      if (!repeatQuest || !questMatches(repeatQuest, questId)) return null;
      data.RepeatProgress += step;
      if (data.RepeatProgress < repeatQuest.Count) return null;
      data.RepeatProgress = 0;
      data.RepeatStep = (data.RepeatStep % config.REPEAT_QUESTS.length) + 1;
      data.Coins += repeatQuest.Reward;
      return pick("반복 목표 완료! ", "Repeat quest complete! ") + textOf(repeatQuest, "Text") + " (+" + repeatQuest.Reward + pick(" 코인)", " coins)");
    }

    function advanceDailyGoals(actionId, amount, areaId) {
      if (!actionId) return null;
      refreshDailyGoals();
      const step = Math.max(1, Math.floor(amount || 1));
      let messages = null;
      const minedArea = normalizeAreaId(areaId);
      for (const goal of config.DAILY_GOALS) {
        let matches;
        if (goal.AreaGoal) {
          matches = actionId === "Mine" && minedArea === config.dailyMineAreaId(data.DailyGoalDay);
        } else {
          matches = goal.Action === actionId || (goal.AlsoIds != null && goal.AlsoIds[actionId] === true);
        }
        if (matches) {
          let progress = clamp(Math.floor(num(data.DailyGoals[goal.Id], 0)), 0, goal.Count);
          if (progress < goal.Count) {
            progress = Math.min(goal.Count, progress + step);
            data.DailyGoals[goal.Id] = progress;
            if (progress >= goal.Count) {
              data.Coins += goal.Reward;
              if (!messages) messages = [];
              messages.push(pick("일일 목표 완료! ", "Daily goal complete! ") + config.dailyGoalText(goal, data.DailyGoalDay, language()) + " (+" + goal.Reward + pick(" 코인)", " coins)"));
            }
          }
        }
      }
      return messages;
    }

    function advanceWeeklyGoals(actionId, amount) {
      if (!actionId) return null;
      refreshWeeklyGoals();
      const step = Math.max(1, Math.floor(amount || 1));
      let messages = null;
      let allDone = true;
      for (const goal of config.WEEKLY_GOALS) {
        let progress = clamp(Math.floor(num(data.WeeklyGoals[goal.Id], 0)), 0, goal.Count);
        if (progress < goal.Count && goal.Action === actionId) {
          progress = Math.min(goal.Count, progress + step);
          data.WeeklyGoals[goal.Id] = progress;
          if (progress >= goal.Count) {
            data.Coins += goal.Reward;
            if (!messages) messages = [];
            messages.push(pick("주간 목표 완료! ", "Weekly goal complete! ") + textOf(goal, "Text") + " (+" + goal.Reward + pick(" 코인)", " coins)"));
          }
        }
        if (progress < goal.Count) allDone = false;
      }
      const bonus = config.WEEKLY_BONUS_REBIRTH_COINS;
      if (allDone && data.WeeklyBonusWeek !== data.WeeklyGoalWeek && bonus > 0) {
        data.WeeklyBonusWeek = data.WeeklyGoalWeek;
        data.RebirthCoins += bonus;
        if (!messages) messages = [];
        messages.push(pick("주간 목표 완주 보너스! 환생 코인 +" + bonus + "개", "Weekly goal bonus! +" + bonus + " Rebirth " + (bonus === 1 ? "coin" : "coins")));
      }
      return messages;
    }

    function advanceMineGoal(areaId, oreId, amount) {
      const goals = config.MINE_GOALS[areaId];
      if (!goals) return null;
      const step = Math.max(1, Math.floor(amount || 1));
      let activeIndex = -1;
      for (let i = 0; i < goals.length; i++) {
        const p = clamp(Math.floor(num(data.MineGoals[goals[i].Id], 0)), 0, goals[i].Count);
        if (p < goals[i].Count) { activeIndex = i; break; }
      }
      if (activeIndex < 0) return null;
      const goal = goals[activeIndex];
      if (goal.OreId !== oreId) return null;
      let progress = clamp(Math.floor(num(data.MineGoals[goal.Id], 0)), 0, goal.Count);
      progress = Math.min(goal.Count, progress + step);
      data.MineGoals[goal.Id] = progress;
      if (progress < goal.Count) return null;
      data.Coins += goal.Reward;
      const info = config.MINE_GOAL_AREAS.find(function (a) { return a.Id === areaId; });
      const title = info ? textOf(info, "Title") : areaId;
      let msg = pick("광산 목표 완료! ", "Mine goal complete! ") + title + ": " + textOf(goal, "Text") + " (+" + goal.Reward + pick(" 코인)", " coins)");
      const nextGoal = goals[activeIndex + 1];
      if (nextGoal) {
        msg += "\n" + pick("광산 목표 " + (activeIndex + 2) + "단계 열림: ", "Mine goal stage " + (activeIndex + 2) + " open: ") + textOf(nextGoal, "Text");
      }
      return msg;
    }

    function checkAchievements() {
      const messages = [];
      for (const achievement of config.ACHIEVEMENTS) {
        if (!data.Achievements[achievement.Id] && config.achievementProgress(data, achievement) >= achievement.Goal) {
          data.Achievements[achievement.Id] = true;
          data.Coins += achievement.Reward;
          messages.push(pick("업적 달성! ", "Achievement unlocked! ") + textOf(achievement, "Name") + " (+" + achievement.Reward + pick(" 코인)", " coins)"));
        }
      }
      return messages;
    }

    function checkMinerRank() {
      const messages = [];
      const ranks = config.MINER_RANKS;
      let current = clamp(Math.floor(num(data.MinerRank, 1)), 1, ranks.length);
      const earned = config.minerRankIndex(data.Stats.Mined || 0);
      while (current < earned) {
        current += 1;
        const rank = ranks[current - 1];
        if (!rank) break;
        const reward = rank.Reward || 0;
        data.Coins += reward;
        messages.push(pick("광부 등급 승급! ", "Miner rank up! ") + textOf(rank, "Name") + " (+" + reward + pick(" 코인)", " coins)"));
      }
      data.MinerRank = current;
      return messages;
    }

    function notifyAction(actionMsg, questId, amount, areaId) {
      const lines = [];
      if (actionMsg) lines.push(actionMsg);
      const doneMsg = advanceQuest(questId, amount);
      if (doneMsg) lines.push(doneMsg);
      const dailyMsgs = advanceDailyGoals(questId, amount, areaId);
      if (dailyMsgs) for (const msg of dailyMsgs) lines.push(msg);
      const weeklyMsgs = advanceWeeklyGoals(questId, amount);
      if (weeklyMsgs) for (const msg of weeklyMsgs) lines.push(msg);
      for (const msg of checkAchievements()) lines.push(msg);
      for (const msg of checkMinerRank()) lines.push(msg);
      if (lines.length > 0) notify(lines.join("\n"));
    }

    function sendState() {
      // The browser UI reads getState() when it renders. This call keeps the
      // daily goal reset timing the same as the Roblox server sendState().
      refreshDailyGoals();
      refreshWeeklyGoals();
      if (hooks.onChange) hooks.onChange();
    }

    function autoSellIfFull() {
      if ((data.RebirthShop.AutoSell || 0) < 1 || countOres() < data.BagCapacity) return false;
      sellInternal(true);
      return true;
    }

    function sellInternal(auto) {
      const total = sellTotal();
      if (total <= 0) {
        if (!auto) notify(pick("판매할 광물이 없습니다.", "No ores to sell."));
        return false;
      }
      const summary = oreSummary();
      const soldCount = countOres();
      data.Coins += total;
      data.Stats.Sold += soldCount;
      data.Ores = {};
      const prefix = auto ? pick("가방이 가득 차서 자동 판매! ", "Bag full - auto sold! ") : pick("판매 완료! ", "Sold! ");
      notifyAction(prefix + summary + " → " + total + pick(" 코인", " coins"), "Sell", soldCount);
      sendState();
      return true;
    }

    function sell(auto) {
      return sellInternal(auto === true);
    }

    // 펫 알 부화: 코인과 환생 횟수를 확인하고, 새 펫은 1레벨, 중복은 합성, 최고 레벨이면 대신 코인을 준다.
    function hatchPet(eggId) {
      const egg = config.petEggById(eggId);
      if (!egg) return false;
      const eggName = textOf(egg, "Name");
      if ((data.Rebirths || 0) < (egg.Rebirth || 0)) {
        notify(pick(eggName + "은(는) 환생 " + egg.Rebirth + "회 후에 부화할 수 있습니다.", eggName + " unlocks after Rebirth " + egg.Rebirth + "."));
        return false;
      }
      if ((data.Coins || 0) < egg.Cost) {
        notify(pick("코인이 부족합니다. " + eggName + " 부화에 " + egg.Cost + " 코인이 필요합니다.", "Not enough coins. " + eggName + " costs " + egg.Cost + " coins."));
        return false;
      }
      let totalWeight = 0;
      for (const entry of egg.Pets) totalWeight += entry.Weight;
      let roll = rng() * totalWeight;
      let chosen = egg.Pets[egg.Pets.length - 1];
      for (const entry of egg.Pets) {
        if (roll < entry.Weight) { chosen = entry; break; }
        roll -= entry.Weight;
      }
      const pet = config.petById(chosen.Id);
      if (!pet) return false;
      data.Coins -= egg.Cost;
      if (!data.Pets || typeof data.Pets !== "object") data.Pets = {};
      const level = clamp(Math.floor(num(data.Pets[pet.Id], 0)), 0, config.PET_MAX_LEVEL);
      const petName = textOf(pet, "Name");
      if (level <= 0) {
        data.Pets[pet.Id] = 1;
        notify(pick("새 펫 획득! " + petName + " (Lv.1) · " + config.petEffectText(pet, 1, language()),
          "New pet! " + petName + " (Lv.1) · " + config.petEffectText(pet, 1, language())));
      } else if (level < config.PET_MAX_LEVEL) {
        data.Pets[pet.Id] = level + 1;
        notify(pick("중복 펫 합성! " + petName + " Lv." + (level + 1) + " · " + config.petEffectText(pet, level + 1, language()),
          "Duplicate pet upgraded! " + petName + " Lv." + (level + 1) + " · " + config.petEffectText(pet, level + 1, language())));
      } else {
        data.Coins += egg.DuplicateCoins;
        notify(pick(petName + "은(는) 최대 레벨입니다. 대신 " + egg.DuplicateCoins + " 코인을 받았습니다.",
          petName + " is already max level. You received " + egg.DuplicateCoins + " coins instead."));
      }
      sendState();
      return true;
    }

    // 펫 장착·해제: 보유한 펫만 장착할 수 있고, 빈 문자열이면 해제한다.
    function equipPet(petId) {
      if (petId === "") {
        if (!data.EquippedPet) return false;
        data.EquippedPet = "";
        notify(pick("펫 장착을 해제했습니다.", "Pet unequipped."));
        sendState();
        return true;
      }
      const pet = config.petById(petId);
      if (!pet) return false;
      const level = data.Pets ? clamp(Math.floor(num(data.Pets[pet.Id], 0)), 0, config.PET_MAX_LEVEL) : 0;
      if (level <= 0 || data.EquippedPet === petId) return false;
      data.EquippedPet = petId;
      notify(pick("펫 장착: " + textOf(pet, "Name") + " Lv." + level + " · " + config.petEffectText(pet, level, language()),
        "Pet equipped: " + textOf(pet, "Name") + " Lv." + level + " · " + config.petEffectText(pet, level, language())));
      sendState();
      return true;
    }

    function upgradePickaxe() {
      let nextUpgrade = null;
      for (const u of config.PICKAXE_UPGRADES) {
        if (u.Power > data.PickaxePower) { nextUpgrade = u; break; }
      }
      if (!nextUpgrade) {
        notify(pick("곡괭이가 이미 최고 단계입니다.", "Your pickaxe is already at max level."));
        return false;
      }
      if (data.Coins < nextUpgrade.Cost) {
        notify(pick("코인이 부족합니다. 필요 ", "Not enough coins. Need ") + nextUpgrade.Cost + pick(" / 보유 ", " / have ") + data.Coins);
        return false;
      }
      data.Coins -= nextUpgrade.Cost;
      data.PickaxePower = nextUpgrade.Power;
      notifyAction(pick("곡괭이 강화 완료! 공격력 ", "Pickaxe upgraded! Power ") + data.PickaxePower, "Pickaxe");
      sendState();
      return true;
    }

    function upgradeBag() {
      let nextUpgrade = null;
      for (const u of config.BAG_UPGRADES) {
        if (u.Capacity > data.BagCapacity) { nextUpgrade = u; break; }
      }
      if (!nextUpgrade) {
        notify(pick("가방이 이미 최고 단계입니다.", "Your bag is already at max level."));
        return false;
      }
      if (data.Coins < nextUpgrade.Cost) {
        notify(pick("코인이 부족합니다. 필요 ", "Not enough coins. Need ") + nextUpgrade.Cost + pick(" / 보유 ", " / have ") + data.Coins);
        return false;
      }
      data.Coins -= nextUpgrade.Cost;
      data.BagCapacity = nextUpgrade.Capacity;
      notifyAction(pick("가방 강화 완료! 최대 ", "Bag upgraded! Capacity ") + data.BagCapacity + pick("개", ""), "Bag");
      sendState();
      return true;
    }

    function getRebirthPreview() {
      return config.rebirthPreview(data);
    }

    function chooseAbility(abilityId) {
      const ability = config.abilityById(abilityId);
      if (!ability) return false;
      if (!config.abilityUnlocked(data.Rebirths, ability.Id)) {
        notify(pick("첫 환생 후 특수 능력을 고를 수 있습니다.", "Choose a special ability after your first rebirth."));
        return false;
      }
      if (data.SpecialAbility === ability.Id) return true;
      data.SpecialAbility = ability.Id;
      notifyAction(pick("특수 능력 선택: ", "Special ability selected: ") + textOf(ability, "Name"), "Ability");
      sendState();
      return true;
    }

    function rebirth() {
      const minTier = config.rebirthMinTier(data.Rebirths);
      const minPower = config.rebirthMinPower(data.Rebirths);
      if (data.PickaxePower < minPower) {
        notify(pick("환생하려면 곡괭이 " + minTier + "단계(공격력 " + minPower + ")까지 강화해야 합니다.", "To rebirth, upgrade your pickaxe to tier " + minTier + " (power " + minPower + ")."));
        return false;
      }
      const cost = config.rebirthCost(data.Rebirths);
      if (data.Coins < cost) {
        notify(pick("코인이 부족합니다. 필요 ", "Not enough coins. Need ") + cost + pick(" / 보유 ", " / have ") + data.Coins);
        return false;
      }
      data.Rebirths += 1;
      const coinReward = config.nextRebirthReward(data.Rebirths - 1, data.RebirthShop.RebirthGain);
      data.RebirthCoins += coinReward;
      data.Coins = 0;
      data.PickaxePower = config.rebirthStartingPower(data.Rebirths);
      data.BagCapacity = config.defaultData().BagCapacity;
      data.Ores = {};
      runtime.comboCount = 0;
      runtime.comboLast = -Infinity;
      const bonus = Math.floor((valueMultiplier() - 1) * 100 + 0.5);
      let rebirthMsg = pick("환생 완료! " + data.Rebirths + "회차 · 광물 가치 +" + bonus + "% · 환생 코인 +" + coinReward,
        "Rebirth complete! Rebirth " + data.Rebirths + " · Ore value +" + bonus + "% · Rebirth coins +" + coinReward);
      // 이번 환생으로 새 광산이 열렸으면 어디로 가야 하는지 함께 알려 준다.
      const unlockedMine = config.mineUnlockedAtRebirth(data.Rebirths);
      if (unlockedMine) {
        const title = textOf(unlockedMine, "Title");
        rebirthMsg += "\n" + pick("새 광산 열림: " + title + "! 로비의 입장 발판에서 들어가 보세요.", "New mine open: " + title + "! Enter it from the lobby gate pad.");
      }
      notifyAction(rebirthMsg, "Rebirth");
      sendState();
      return true;
    }

    function buyShop(itemId) {
      if (typeof itemId !== "string") return false;
      const item = config.shopItemById(itemId);
      if (!item) return false;
      if (!data.RebirthShop) data.RebirthShop = config.defaultRebirthShop();
      let level = Math.max(0, Math.floor(num(data.RebirthShop[item.Id], 0)));
      if (level >= item.MaxLevel) {
        notify(pick(item.Name + " 강화가 이미 최고 단계입니다.", textOf(item, "Name") + " is already at max level."));
        return false;
      }
      const cost = config.shopCost(item, level);
      if (data.RebirthCoins < cost) {
        notify(pick("환생 코인이 부족합니다. 필요 ", "Not enough rebirth coins. Need ") + cost + pick(" / 보유 ", " / have ") + data.RebirthCoins);
        return false;
      }
      data.RebirthCoins -= cost;
      data.RebirthShop[item.Id] = level + 1;
      notifyAction(pick("환생 상점 강화 완료! ", "Rebirth shop upgrade! ") + config.shopEffectText(item.Id, level + 1, language()));
      sendState();
      return true;
    }

    function claimDaily() {
      const today = config.dayNumber(Math.floor(nowSec()));
      if (data.LastDaily >= today) {
        notify(pick("오늘의 일일 보상은 이미 받았습니다. 내일 다시 받아 주세요.", "You already claimed today's daily reward. Come back tomorrow."));
        return false;
      }
      if (data.LastDaily === today - 1) data.DailyStreak = (data.DailyStreak || 0) + 1;
      else data.DailyStreak = 1;
      const reward = config.dailyReward(data.DailyStreak, data.Rebirths);
      const weekBonus = config.dailyWeekBonus(data.DailyStreak);
      data.LastDaily = today;
      data.Coins += reward + weekBonus;
      const lines = [pick("일일 보상! " + data.DailyStreak + "일 연속 +" + reward + " 코인", "Daily reward! " + data.DailyStreak + "-day streak +" + reward + " coins")];
      if (weekBonus > 0) lines.push(pick(data.DailyStreak + "일 연속 달성 보너스 +" + weekBonus + " 코인", data.DailyStreak + "-day streak bonus +" + weekBonus + " coins"));
      lines.push(pick("내일 다시 오면 " + (data.DailyStreak + 1) + "일 연속 +" + config.dailyReward(data.DailyStreak + 1, data.Rebirths) + " 코인", "Come back tomorrow: " + (data.DailyStreak + 1) + "-day streak +" + config.dailyReward(data.DailyStreak + 1, data.Rebirths) + " coins"));
      notifyAction(lines.join("\n"));
      sendState();
      return true;
    }

    function markStation(stationId) {
      if (runtime.stationUsed[stationId]) return false;
      runtime.stationUsed[stationId] = true;
      sendState();
      return true;
    }

    // 광산 안에서는 판매·강화를 바로 실행하고, 로비에서는 기존 발판 이동을 유지한다.
    function goToStation(stationId) {
      const actions = { Sell: () => sell(false), Pickaxe: upgradePickaxe, Bag: upgradeBag };
      const pads = { Sell: "sell", Pickaxe: "pickaxe", Bag: "bag" };
      if (runtime.inMine) {
        const action = actions[stationId];
        if (!action) return null;
        markStation(stationId);
        action();
        return null;
      }
      const padKey = pads[stationId];
      if (!padKey) return null;
      runtime.inMine = null;
      notify(pick("이동했습니다.", "Moved."));
      sendState();
      return padKey;
    }

    function enterMine(mineId) {
      const def = config.MINES[mineId];
      if (!def) return false;
      if (data.Rebirths < def.Required) {
        notify(pick(def.Title + "은 환생 " + def.Required + "회 후에 열립니다.", textOf(def, "Title") + " unlocks after " + def.Required + (def.Required === 1 ? " rebirth." : " rebirths.")));
        return false;
      }
      runtime.inMine = mineId;
      let message = textOf(def, "EnterMessage");
      const reward = config.MINE_FIRST_VISIT_REWARDS[mineId];
      if (reward && !data.VisitedMines[mineId]) {
        data.VisitedMines[mineId] = true;
        data.Coins += reward;
        message += pick("\n첫 방문 보상! +" + reward + " 코인", "\nFirst visit reward! +" + reward + " coins");
        sendState();
      }
      notify(message);
      return true;
    }

    function exitMine() {
      runtime.inMine = null;
      notify(pick("로비로 돌아왔습니다.", "Back in the lobby."));
      sendState();
    }

    function openTreasure(areaId) {
      const treasure = config.MINE_TREASURES[areaId];
      const def = config.MINES[areaId];
      if (!treasure || !def) return false;
      if (data.Rebirths < def.Required) return false;
      if (data.FoundTreasures[treasure.Id]) {
        notify(pick("이미 열어 본 보물상자입니다.", "You already opened this treasure chest."));
        return false;
      }
      data.FoundTreasures[treasure.Id] = true;
      data.Coins += treasure.Reward;
      notifyAction(pick("숨은 보물상자 발견! ", "Hidden treasure found! ") + textOf(treasure, "Name") + " (+" + treasure.Reward + pick(" 코인)", " coins)"));
      sendState();
      return true;
    }

    function skipTutorial() {
      data.TutorialStep = -1;
      sendState();
    }

    // 일반 광물을 부순 만큼 연속 채굴 콤보를 올린다. Window초 안에 이어서 부수면 콤보가 쌓이고
    // Step콤보를 넘을 때마다 광산별 보너스 코인을 준다. 새로 받은 보너스 메시지를 돌려준다.
    function registerMiningCombo(mineId, broken) {
      const def = config.MINING_COMBO;
      if ((data.Rebirths || 0) < def.MinRebirths) return null;
      const now = nowSec();
      let previous = 0;
      if (now - runtime.comboLast <= def.Window) previous = runtime.comboCount;
      const count = previous + broken;
      runtime.comboCount = count;
      runtime.comboLast = now;
      const hits = Math.floor(count / def.Step) - Math.floor(previous / def.Step);
      if (hits <= 0) return null;
      const reward = config.miningComboReward(mineId) * hits;
      if (reward <= 0) return null;
      data.Coins += reward;
      return pick("연속 채굴 " + count + "콤보! +" + reward + " 코인", "Mining combo " + count + "! +" + reward + " coins");
    }

    function breakNormalBlock(block, mineId, combo) {
      const ore = config.oreById(block.oreId);
      const now = nowSec();
      block.health = 0;
      block.alive = false;
      block.damaged = false;
      block.respawnAt = now + config.ORE_RESPAWN_SECONDS;
      let gained = 1;
      const ability = config.abilityFor(data);
      const luckChance = Math.min(1, config.coopLuckChance(data.RebirthShop.Luck || 0, runtime.coopOthers) + petBonuses().luck + ((ability && ability.LuckBonus) || 0));
      if (luckChance > 0 &&
          countOres() + 1 < data.BagCapacity &&
          rng() < luckChance) {
        gained = 2;
      }
      // 용암석(Volatile)은 부술 때 가방에 자리가 있으면 한 개를 더 준다.
      let volatileMsg = null;
      if (config.oreTrait(ore) === "Volatile" && countOres() + gained < data.BagCapacity) {
        gained += 1;
        volatileMsg = pick("용암석이 터져 2개를 얻었습니다!", "Magma burst! You got 2.");
      }
      data.Ores[ore.Id] = (data.Ores[ore.Id] || 0) + gained;
      data.Stats.Mined += gained;
      let discoveryMsg = null;
      if (!data.Discoveries[ore.Id]) {
        data.Discoveries[ore.Id] = true;
        if (!data.DiscoveryRecords || typeof data.DiscoveryRecords !== "object") data.DiscoveryRecords = {};
        data.DiscoveryRecords[ore.Id] = { Area: normalizeAreaId(mineId), At: Math.floor(now) };
        const reward = ore.DiscoverReward || 0;
        data.Coins += reward;
        discoveryMsg = pick("도감 등록! ", "Collection entry! ") + textOf(ore, "Name") + " (+" + reward + pick(" 코인)", " coins)");
        if (config.isRareOre(ore)) {
          const rareLine = isEnglish()
            ? "Rare first discovery! " + textOf(ore, "Name") + " - recorded in the " + areaTitle(mineId) + " collection"
            : "희귀 광물 첫 발견! " + textOf(ore, "Name") + " — " + areaTitle(mineId) + " 도감에 기록";
          discoveryMsg += "\n" + rareLine;
        }
        const collectionArea = normalizeAreaId(mineId);
        const setReward = config.collectionReward(collectionArea);
        if (!data.CollectionRewards || typeof data.CollectionRewards !== "object") data.CollectionRewards = {};
        if (setReward > 0 && !data.CollectionRewards[collectionArea] && config.mineCollectionDone(data.Discoveries, collectionArea)) {
          data.CollectionRewards[collectionArea] = true;
          data.Coins += setReward;
          const bonusLine = pick(areaTitle(collectionArea) + " 도감 완성! +" + setReward + " 코인", areaTitle(collectionArea) + " collection complete! +" + setReward + " coins");
          discoveryMsg += "\n" + bonusLine;
        }
      }
      const goalMsg = advanceMineGoal(normalizeAreaId(mineId), ore.Id, gained);
      let actionMsg = volatileMsg;
      if (discoveryMsg) actionMsg = actionMsg ? actionMsg + "\n" + discoveryMsg : discoveryMsg;
      if (goalMsg) actionMsg = actionMsg ? actionMsg + "\n" + goalMsg : goalMsg;
      if (hooks.onHit) hooks.onHit({ mineId, index: block.index, block, ore, broke: true, gained, combo: combo || 1 });
      return { gained, actionMsg };
    }

    function spawnBoss(block, mineId) {
      if (runtime.boss) return null;
      const def = config.BOSS_ORE;
      const maxHp = def.HealthBase + def.HealthPerRebirth * Math.max(0, Math.floor(data.Rebirths || 0));
      const now = nowSec();
      block.originalOreId = block.oreId;
      block.oreId = def.Id;
      block.alive = true;
      block.health = maxHp;
      block.maxHealth = maxHp;
      block.damaged = false;
      block.boss = true;
      block.respawnAt = 0;
      runtime.boss = { block, mineId, expiresAt: now + def.Duration, maxHealth: maxHp };
      const title = areaTitle(mineId);
      const name = textOf(def, "Name");
      if (isEnglish()) notify("Boss ore appeared! " + title + ": " + name + ". Time limit: " + def.Duration + " seconds");
      else notify("보스 광물 출현! " + title + "에 " + name + "이(가) 나타났습니다. 제한 시간 " + def.Duration + "초");
      sendState();
      return block;
    }

    function endBoss(expired) {
      if (!runtime.boss) return false;
      const boss = runtime.boss;
      runtime.boss = null;
      const block = boss.block;
      const original = block.originalOreId || "Stone";
      const originalOre = config.oreById(original);
      block.boss = false;
      block.alive = false;
      block.oreId = original;
      block.health = 0;
      block.maxHealth = originalOre ? originalOre.Health : 3;
      block.damaged = false;
      block.respawnAt = nowSec() + config.ORE_RESPAWN_SECONDS;
      if (expired) {
        const title = areaTitle(boss.mineId);
        if (isEnglish()) notify("The boss ore in " + title + " disappeared.");
        else notify(title + "의 보스 광물이 사라졌습니다.");
        sendState();
      }
      return true;
    }

    function defeatBoss(block, mineId) {
      const def = config.BOSS_ORE;
      const reward = config.bossReward(normalizeAreaId(mineId));
      data.Coins += reward;
      data.BossKills = Math.max(0, Math.floor(num(data.BossKills, 0))) + 1;
      const kills = data.BossKills;
      const lines = [pick(
        "보스 광물 격파! " + textOf(def, "Name") + " (+" + reward + " 코인) · 누적 " + kills + "번",
        "Boss ore defeated! " + textOf(def, "Name") + " (+" + reward + " coins) · " + kills + " total"
      )];
      for (const milestone of config.BOSS_KILL_MILESTONES) {
        if (kills === milestone.Kills) {
          data.Coins += milestone.Reward;
          lines.push(pick("보스 누적 보상! " + milestone.Kills + "번 격파 (+" + milestone.Reward + " 코인)",
            "Boss milestone! " + milestone.Kills + " defeats (+" + milestone.Reward + " coins)"));
        }
      }
      const weeklyBossMsgs = advanceWeeklyGoals("Boss", 1);
      if (weeklyBossMsgs) for (const msg of weeklyBossMsgs) lines.push(msg);
      if (hooks.onHit) hooks.onHit({ mineId, index: block.index, block, ore: def, broke: true, gained: 1, combo: 1, boss: true });
      endBoss(false);
      notify(lines.join("\n"));
      sendState();
    }

    function mineBlockInternal(block, mineId) {
      const def = config.MINES[mineId];
      if (!block || !block.alive || !def) return false;
      if (def.Id !== "Mine" && data.Rebirths < def.Required) return false;
      const now = nowSec();
      const ability = config.abilityFor(data);
      const cooldownMult = (ability && ability.CooldownMultiplier) || 1;
      const cooldown = config.coopMineCooldown(data.RebirthShop.MiningSpeed || 0, runtime.coopOthers) * cooldownMult;
      if (now - runtime.lastMine < cooldown) return false;
      if (!autoSellIfFull() && countOres() >= data.BagCapacity) {
        notify(pick("가방이 가득 찼습니다. 판매소에서 광물을 판매해 주세요.", "Your bag is full. Sell ores at the sales pad."));
        return false;
      }
      const ore = config.oreById(block.oreId);
      if (!ore) return false;
      runtime.lastMine = now;
      let damage = data.PickaxePower;
      if (config.oreTrait(ore) === "Gem" && block.weakUntil && now < block.weakUntil) {
        damage *= config.GEM_WEAK_POINT_MULTIPLIER;
      }
      const hp = block.health - damage;
      if (hp > 0) {
        block.health = hp;
        block.damaged = true;
        if (config.oreTrait(ore) === "Gem" && !block.weakPointUsed && hp <= block.maxHealth * config.GEM_WEAK_POINT_RATIO) {
          block.weakPointUsed = true;
          block.weakUntil = now + config.GEM_WEAK_POINT_DURATION;
          notify(pick("약점 노출! " + textOf(ore, "Name") + "을(를) 지금 캐세요.", "Weak point exposed! Mine " + textOf(ore, "Name") + " now."));
        }
        if (hooks.onHit) hooks.onHit({ mineId, index: block.index, block, ore, broke: false, gained: 0 });
        return true;
      }
      if (ore.Id === config.BOSS_ORE.Id) {
        defeatBoss(block, mineId);
        return true;
      }
      let extrasLimit = config.multiBreakExtra(data.PickaxePower);
      if (extrasLimit > 0) {
        extrasLimit = Math.min(extrasLimit, Math.max(0, data.BagCapacity - countOres() - 1));
      }
      const extras = [];
      if (extrasLimit > 0) {
        const blocks = world[mineId] || [];
        const candidates = [];
        for (const b of blocks) {
          if (b === block || !b.alive || b.boss) continue;
          const dr = b.row - block.row, dc = b.col - block.col;
          if (Math.abs(dr) + Math.abs(dc) === 1) {
            candidates.push({ block: b, dist: Math.hypot(dr, dc) });
          }
        }
        candidates.sort(function (a, b) { return a.dist - b.dist || a.block.index - b.block.index; });
        for (const c of candidates) {
          if (extras.length >= extrasLimit) break;
          extras.push(c.block);
        }
      }
      const combo = 1 + extras.length;
      let brokenBlocks = 1;
      let totalGained = 0;
      const messages = [];
      const primary = breakNormalBlock(block, mineId, combo);
      totalGained += primary.gained;
      if (primary.actionMsg) messages.push(primary.actionMsg);
      for (const extra of extras) {
        if (autoSellIfFull()) break;
        if (countOres() >= data.BagCapacity) break;
        const res = breakNormalBlock(extra, mineId, combo);
        totalGained += res.gained;
        if (res.actionMsg) messages.push(res.actionMsg);
        brokenBlocks += 1;
      }
      const areaId = normalizeAreaId(mineId);
      const comboMsg = registerMiningCombo(areaId, brokenBlocks);
      if (comboMsg) messages.push(comboMsg);
      runtime.bossCharge = (runtime.bossCharge || 0) + totalGained;
      if (runtime.bossCharge >= config.BOSS_ORE.SpawnEvery && !runtime.boss) {
        runtime.bossCharge -= config.BOSS_ORE.SpawnEvery;
        spawnBoss(block, mineId);
      }
      notifyAction(messages.length ? messages.join("\n") : null, "Mine", totalGained, areaId);
      autoSellIfFull();
      sendState();
      return true;
    }

    function mineBlockAt(mineId, index) {
      if (runtime.inMine !== mineId) return false;
      const blocks = world[mineId];
      if (!blocks) return false;
      return mineBlockInternal(blocks[index], mineId);
    }

    function tryAutoMine() {
      const level = data.RebirthShop.AutoMine || 0;
      if (level < 1) return false;
      if (!runtime.inMine) return false;
      if (!autoSellIfFull() && countOres() >= data.BagCapacity) return false;
      const blocks = world[runtime.inMine];
      if (!blocks) return false;
      let best = null;
      for (const block of blocks) {
        if (block.alive) { best = block; break; }
      }
      if (!best) return false;
      return mineBlockInternal(best, runtime.inMine);
    }

    function tick(dtSeconds) {
      const dt = Math.max(0, Number(dtSeconds) || 0);
      let changed = false;
      const now = nowSec();
      if (runtime.boss && now >= runtime.boss.expiresAt) {
        if (endBoss(true)) changed = true;
      }
      for (const mineId of Object.keys(world)) {
        const mineDef = config.MINES[mineId];
        for (const block of world[mineId]) {
          if (!block.alive && block.respawnAt > 0 && now >= block.respawnAt) {
            const replacement = chooseOre(config, rng, mineDef.MinDepth, block.respawnMaxDepth, mineDef.BiasOres, block.oreId);
            block.oreId = replacement.Id;
            block.health = replacement.Health;
            block.maxHealth = replacement.Health;
            block.alive = true;
            block.damaged = false;
            block.weakPointUsed = false;
            block.weakUntil = 0;
            block.respawnAt = 0;
            changed = true;
          }
        }
      }
      runtime.autoTimer -= dt;
      let guard = 0;
      while (runtime.autoTimer <= 0 && guard < 20) {
        guard++;
        if (tryAutoMine()) changed = true;
        const level = data.RebirthShop.AutoMine || 0;
        runtime.autoTimer += level > 0 ? config.autoMineInterval(level) : config.AUTO_MINE_BASE_INTERVAL;
      }
      if (changed) sendState();
      return changed;
    }

    function exportSave() {
      const snapshot = sanitize(data, config);
      snapshot.LastSeen = Math.floor(nowSec());
      return snapshot;
    }

    // Main.lua onPlayer: grant offline reward for time away.
    if (!options.skipOffline) {
      const lastSeen = data.LastSeen || 0;
      data.LastSeen = nowSec();
      if (lastSeen > 0) {
        const result = config.offlineReward(nowSec() - lastSeen, data.Rebirths, data.RebirthShop.OfflineGain || 0);
        if (result.coins > 0) {
          data.Coins += result.coins;
          const msg = pick("오프라인 보상! " + formatDuration(result.seconds) + " 동안 +" + result.coins + " 코인",
            "Offline reward! +" + result.coins + " coins while away for " + formatDuration(result.seconds, "en"));
          schedule(function () { notify(msg); }, 3400);
        }
      }
      // Main.lua onPlayer: remind a player whose daily streak continues today.
      if ((data.DailyStreak || 0) >= 1 && data.LastDaily === config.dayNumber(Math.floor(nowSec())) - 1) {
        const streak = data.DailyStreak + 1;
        const reward = config.dailyReward(streak, data.Rebirths);
        const weekBonus = config.dailyWeekBonus(streak);
        const lines = [pick(streak + "일 연속 출석 중! 오늘 일일 보상 +" + reward + " 코인", streak + "-day streak! Claim today's daily reward: +" + reward + " coins")];
        if (weekBonus > 0) lines.push(pick(streak + "일 연속 달성 보너스 +" + weekBonus + " 코인", streak + "-day streak bonus +" + weekBonus + " coins"));
        const msg = lines.join("\n");
        schedule(function () { notify(msg); }, 6200);
      }
    }

    refreshDailyGoals();

    return {
      config,
      getData: function () { return data; },
      getMineBlocks: function (mineId) { return world[mineId] || []; },
      getInMine: function () { return runtime.inMine; },
      now: function () { return nowSec(); },
      getState,
      countOres,
      valueMultiplier,
      sellTotal,
      oreSummary,
      miningReach,
      questInfo,
      refreshDailyGoals,
      setLanguage: function (value) {
        data.Language = config.normalizeLanguage(value);
        sendState();
        return data.Language;
      },
      sell,
      hatchPet,
      equipPet,
      upgradePickaxe,
      upgradeBag,
      getRebirthPreview,
      chooseAbility,
      rebirth,
      buyShop,
      claimDaily,
      markStation,
      goToStation,
      enterMine,
      exitMine,
      openTreasure,
      skipTutorial,
      mineBlockAt,
      tryAutoMine,
      tick,
      exportSave,
    };
  }

  const api = { createGame, sanitize, chooseOre, createWorld, formatDuration };
  root.DeepMineCore = api;
  if (typeof module !== "undefined" && module.exports) module.exports = api;
})(typeof globalThis !== "undefined" ? globalThis : this);
