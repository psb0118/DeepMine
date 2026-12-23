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
    panelBg: "#22201e",
    panelRow: "rgba(50,45,40,0.65)",
    accent: "#ffc860",
    text: "#f4eee4",
    muted: "#b2a89a",
    gold: "#ffe082",
    violet: "#d6a0ff",
    green: "#6ee6a0",
  };

  const SHOP_PANEL_HEIGHT = 52 + Config.REBIRTH_SHOP.length * 46 + 10;
  const ACHIEVEMENTS_PANEL_HEIGHT = 40 + Config.ACHIEVEMENTS.length * 46 + 6;
  const COLLECTION_PANEL_WIDTH = 420;
  const COLLECTION_PANEL_HEIGHT = 52 + Math.ceil(Config.ORES.length / 2) * 44 + 10;
  const MINE_GOALS_PANEL_HEIGHT = 40 + Config.MINE_GOAL_AREAS.length * 70 + 10;
  const DAILY_GOALS_PANEL_HEIGHT = 40 + Config.DAILY_GOALS.length * 58 + 10;
  const HUD_REQUIRED_WIDTH = 524;
  const HUD_REQUIRED_HEIGHT = 16 + Math.max(SHOP_PANEL_HEIGHT, ACHIEVEMENTS_PANEL_HEIGHT, COLLECTION_PANEL_HEIGHT, MINE_GOALS_PANEL_HEIGHT, DAILY_GOALS_PANEL_HEIGHT);

  function $(sel, parent) { return (parent || document).querySelector(sel); }
  function $all(sel, parent) { return Array.prototype.slice.call((parent || document).querySelectorAll(sel)); }

  function formatNumber(value) {
    const n = Math.floor(Number(value) || 0);
    return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ",");
  }

  function clamp(v, lo, hi) { return Math.min(hi, Math.max(lo, v)); }
  function luaOr(value, fallback) { return value == null || value === false ? fallback : value; }

  // Pure HUD text helpers. They mirror src/Client.lua so tests can compare
  // every label and displayed value without a browser DOM.
  const HudText = {
    formatNumber: formatNumber,
    colors: COLORS,
    welcome: "DEEP MINE에 오신 것을 환영합니다! 빛 기둥을 따라가 광물을 채굴해 보세요.",
    toastTimes: { fadeMs: 2700, hideMs: 3150 },
    labels: {
      title: "DEEP MINE",
      bag: "가방",
      close: "닫기",
      skip: "건너뛰기",
      shop: "환생 상점",
      achievements: "업적",
      mineGoals: "광산 목표",
      dailyGoals: "일일 목표",
      collection: "광물 도감",
      settings: "설정",
      emptyBag: "비어 있음",
      totalLabel: "판매 합계",
      collapse: "접기",
      expand: "펼치기",
      collectionButton: "도감",
      settingsButton: "설정",
      shopHint: "환생 시 획득",
      menu: {
        sell: "판매", pickaxe: "곡괭이", bag: "가방", daily: "일일 보상",
        shop: "상점", achievements: "업적", mineGoals: "광산 목표", dailyGoals: "일일 목표",
      },
      noneQuest: { step: "안내 목표", text: "모든 목표 완료!", hint: "이제 자유롭게 플레이하세요." },
    },
    count: function (done, total) { return done + " / " + total; },
    initialHud: function () {
      const firstQuest = Config.QUESTS[0];
      const status = HudText.status({});
      return {
        questStep: "목표 1 / " + Config.QUESTS.length,
        coins: status.coins,
        bag: "가방 0 / " + DEFAULTS.BagCapacity,
        power: status.power,
        rebirth: status.rebirth,
        questText: firstQuest.Text,
        questReward: "보상 " + firstQuest.Reward + " 코인",
        questHint: firstQuest.Hint,
        shopCoins: HudText.shop.coins(DEFAULTS.RebirthCoins),
        sound: HudText.settings.sound(DEFAULTS.SoundMuted),
        effects: HudText.settings.effects(DEFAULTS.EffectsReduced),
        bagTotal: HudText.bag.total(0),
        counts: {
          achievements: HudText.count(0, Config.ACHIEVEMENTS.length),
          mineGoals: HudText.count(0, Config.MINE_GOAL_AREAS.length),
          dailyGoals: HudText.count(0, Config.DAILY_GOALS.length),
          collection: HudText.count(0, Config.ORES.length),
        },
      };
    },
    status: function (state) {
      state = state || {};
      const mult = luaOr(state.Multiplier, 1 + luaOr(state.Rebirths, 0) * Config.REBIRTH_VALUE_BONUS);
      const bonus = Math.floor((mult - 1) * 100 + 0.5);
      return {
        coins: "코인 " + formatNumber(luaOr(state.Coins, 0)),
        bag: "가방 " + Math.floor(luaOr(state.Used, 0)) + " / " + Math.floor(luaOr(state.Capacity, 0)),
        power: "곡괭이 공격력 " + Math.floor(luaOr(state.Power, 1)),
        rebirth: "환생 " + Math.floor(luaOr(state.Rebirths, 0)) + "회 · 광물 가치 +" + bonus + "%",
      };
    },
    quest: function (quest) {
      if (!quest) {
        return {
          step: HudText.labels.noneQuest.step, text: HudText.labels.noneQuest.text, reward: "",
          hint: HudText.labels.noneQuest.hint, fill: 1, done: true,
        };
      }
      return {
        step: quest.Label || ("목표 " + quest.Step + " / " + quest.Total),
        text: quest.Text,
        reward: "보상 " + quest.Reward + " 코인",
        hint: quest.Hint,
        fill: clamp(quest.Progress / quest.Count, 0, 1),
        done: false,
      };
    },
    quickTexts: {
      Sell: { LockedText: "판매\n발판 이용", Guide: "로비의 초록색 판매소 발판을 먼저 이용해 주세요." },
      Pickaxe: {
        Name: "곡괭이", LockedText: "곡괭이\n발판 이용",
        Guide: "로비의 노란색 곡괭이 강화 발판을 먼저 이용해 주세요.",
        MaxText: "곡괭이 MAX", MaxToast: "곡괭이가 이미 최고 단계입니다.",
      },
      Bag: {
        Name: "가방", LockedText: "가방\n발판 이용",
        Guide: "로비의 파란색 가방 강화 발판을 먼저 이용해 주세요.",
        MaxText: "가방 MAX", MaxToast: "가방이 이미 최고 단계입니다.",
      },
    },
    nextUpgrade: function (def, state) {
      const current = Math.floor(luaOr(state && state[def.Stat], def.Default));
      for (const upgrade of def.Upgrades) {
        if (upgrade[def.Stat] > current) return upgrade;
      }
      return null;
    },
    quickButton: function (station, def, state, unlocked) {
      if (station === "Sell") {
        return unlocked ? { text: "판매", size: 14, disabled: false } : { text: def.LockedText, size: 12, disabled: true };
      }
      if (!unlocked) return { text: def.LockedText, size: 12, disabled: true };
      const nextUpgrade = HudText.nextUpgrade(def, state);
      if (!nextUpgrade) return { text: def.MaxText, size: 13, disabled: true };
      const coins = Math.floor(luaOr(state && state.Coins, 0));
      return {
        text: def.Name + " 강화\n" + formatNumber(nextUpgrade.Cost) + " 코인",
        size: 12,
        disabled: coins < nextUpgrade.Cost,
      };
    },
    poorCoins: function (cost, coins) {
      return "코인이 부족합니다. 필요 " + formatNumber(cost) + " / 보유 " + formatNumber(coins);
    },
    quickToast: function (station, def, state, unlocked) {
      if (!unlocked) return def.Guide;
      if (station === "Sell") return null;
      const nextUpgrade = HudText.nextUpgrade(def, state);
      if (!nextUpgrade) return def.MaxToast;
      const coins = Math.floor(luaOr(state && state.Coins, 0));
      if (coins < nextUpgrade.Cost) return HudText.poorCoins(nextUpgrade.Cost, coins);
      return null;
    },
    bag: {
      count: function (n) { return "×" + n; },
      value: function (value) { return formatNumber(value) + " 코인"; },
      total: function (total) { return formatNumber(luaOr(total, 0)) + " 코인"; },
      toggle: function (collapsed) { return collapsed ? HudText.labels.expand : HudText.labels.collapse; },
      layout: function (shown, collapsed) {
        const rowsHeight = Math.max(shown, 1) * 20;
        const totalY = 28 + rowsHeight + 2;
        const expandedHeight = totalY + 28;
        return {
          rowsHeight: rowsHeight,
          totalY: totalY,
          expandedHeight: expandedHeight,
          height: collapsed ? 34 : expandedHeight,
        };
      },
    },
    shop: {
      coins: function (coins) { return "환생 코인 " + formatNumber(luaOr(coins, 0)); },
      row: function (item, state) {
        const coins = Math.floor(luaOr(state && state.RebirthCoins, 0));
        const rawLevel = luaOr(state && state.Shop && state.Shop[item.Id], 0);
        const level = clamp(Math.floor(Number(rawLevel) || 0), 0, item.MaxLevel);
        const row = {
          level: HudText.count(level, item.MaxLevel),
          effect: Config.shopEffectText(item.Id, Math.max(level, 1)),
          buy: "",
          disabled: false,
        };
        if (level >= item.MaxLevel) {
          row.buy = "최고 단계";
          row.disabled = true;
        } else {
          const cost = Config.shopCost(item, level);
          row.buy = formatNumber(cost) + " 환생 코인";
          row.disabled = coins < cost;
        }
        return row;
      },
    },
    achievement: {
      reward: function (reward) { return "+" + reward + " 코인"; },
      progress: function (achievement, unlocked, data) {
        if (unlocked) return { text: "완료", done: true };
        const progress = clamp(Math.floor(Config.achievementProgress(data, achievement)), 0, achievement.Goal);
        return { text: progress + " / " + achievement.Goal, done: false };
      },
    },
    mineGoal: {
      row: function (info, goal, saved, rebirths) {
        const progress = clamp(Math.floor(Number(luaOr(saved, 0)) || 0), 0, goal.Count);
        const result = { done: progress >= goal.Count, fill: 0, text: "", state: "progress" };
        if (rebirths < info.Required) {
          result.text = "환생 " + info.Required + "회 후";
          result.state = "locked";
        } else if (result.done) {
          result.text = "완료";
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
      row: function (goal, saved) {
        const progress = clamp(Math.floor(Number(luaOr(saved, 0)) || 0), 0, goal.Count);
        if (progress >= goal.Count) return { text: "완료", fill: 1, done: true };
        return { text: "진행 " + progress + " / " + goal.Count, fill: clamp(progress / goal.Count, 0, 1), done: false };
      },
    },
    collection: {
      reward: function (reward) { return "첫 발견 +" + luaOr(reward, 0) + " 코인"; },
      status: function (found) { return found ? "발견" : "미발견"; },
    },
    settings: {
      sound: function (muted) { return muted ? "소리: 꺼짐" : "소리: 켜짐"; },
      effects: function (reduced) { return reduced ? "효과: 줄이기" : "효과: 보통"; },
      soundToast: function (muted) { return muted ? "소리를 껐습니다." : "소리를 켰습니다."; },
      effectsToast: function (reduced) { return reduced ? "화면 효과를 줄였습니다." : "화면 효과를 보통으로 되돌렸습니다."; },
    },
    tutorial: function (state) {
      state = state || {};
      const step = state.TutorialStep;
      if (typeof step !== "number" || step < 0) return null;
      const tutorialStep = Config.TUTORIAL_STEPS[step];
      if (tutorialStep) return "튜토리얼: " + tutorialStep.Text;
      if (state.Quest) return "튜토리얼: " + state.Quest.Text;
      return "튜토리얼: 자유롭게 플레이하세요";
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

  function hudButton(name, text, x, y, top, bottom) {
    return `<button class="hud-btn" id="${name}" style="left:${x}px;top:${y}px;--top:${top};--bottom:${bottom}">${text}</button>`;
  }

  function buildHud() {
    const hud = $("#hud");
    const init = HudText.initialHud();
    const shopRowsHtml = Config.REBIRTH_SHOP.map(function (item, i) {
      return `<div class="shop-row popup-row" data-shop="${item.Id}" style="top:${52 + i * 46}px">
        <span class="r-name">${item.Name}</span>
        <span class="r-level" data-field="level"></span>
        <span class="r-effect" data-field="effect"></span>
        <button class="buy-btn" data-buy="${item.Id}"></button>
      </div>`;
    }).join("");

    const achRowsHtml = Config.ACHIEVEMENTS.map(function (a, i) {
      return `<div class="ach-row popup-row" data-ach="${a.Id}" style="top:${40 + i * 46}px">
        <span class="r-name">${a.Name}</span>
        <span class="r-reward">${HudText.achievement.reward(a.Reward)}</span>
        <span class="r-text">${a.Text}</span>
        <span class="r-progress" data-field="progress"></span>
      </div>`;
    }).join("");

    const mineGoalRowsHtml = Config.MINE_GOAL_AREAS.map(function (info, i) {
      const goal = Config.MINE_GOALS[info.Id] && Config.MINE_GOALS[info.Id][0];
      return `<div class="mg-row popup-row" data-area="${info.Id}" style="top:${40 + i * 70}px">
        <span class="r-name">${info.Title}</span>
        <span class="r-reward">${goal ? HudText.achievement.reward(goal.Reward) : ""}</span>
        <span class="r-text">${goal ? goal.Text : ""}</span>
        <span class="r-progress" data-field="progress"></span>
        <div class="bar-bg"><div class="bar-fill" data-field="fill"></div></div>
      </div>`;
    }).join("");

    const dailyGoalRowsHtml = Config.DAILY_GOALS.map(function (goal, i) {
      return `<div class="dg-row popup-row" data-goal="${goal.Id}" style="top:${40 + i * 58}px">
        <span class="r-name">${goal.Text}</span>
        <span class="r-reward">${HudText.achievement.reward(goal.Reward)}</span>
        <span class="r-progress" data-field="progress"></span>
        <div class="bar-bg"><div class="bar-fill" data-field="fill"></div></div>
      </div>`;
    }).join("");

    const collectionRowsHtml = Config.ORES.map(function (ore, i) {
      const column = i % 2;
      const rowIndex = Math.floor(i / 2);
      return `<div class="col-row popup-row" data-ore="${ore.Id}" style="left:${14 + column * 198}px;top:${52 + rowIndex * 44}px">
        <span class="dot" style="background:${ore.Color}"></span>
        <span class="r-name">${ore.Name}</span>
        <span class="r-reward">${HudText.collection.reward(ore.DiscoverReward)}</span>
        <span class="r-status" data-field="status"></span>
      </div>`;
    }).join("");

    hud.innerHTML = `
      <div class="panel status-panel">
        <div class="status-top">
          <span class="logo">${HudText.labels.title}</span>
          <span id="quest-step" class="quest-step">${init.questStep}</span>
        </div>
        <div id="coins-label" class="coins-label">${init.coins}</div>
        <div id="bag-label" class="stat-line">${init.bag}</div>
        <div id="power-label" class="stat-line">${init.power}</div>
        <div id="rebirth-label" class="rebirth-line">${init.rebirth}</div>
        <div class="divider"></div>
        <div class="quest-row">
          <span id="quest-text" class="quest-text">${init.questText}</span>
          <span id="quest-reward" class="quest-reward">${init.questReward}</span>
        </div>
        <div id="quest-hint" class="quest-hint">${init.questHint}</div>
        <div class="bar-bg quest-bar"><div id="quest-bar" class="bar-fill"></div></div>
      </div>

      <div class="buttons">
        ${hudButton("btn-sell", HudText.labels.menu.sell, 0, 0, "#40ba8a", "#1c7652")}
        ${hudButton("btn-pickaxe", HudText.labels.menu.pickaxe, 93, 0, "#e6aa42", "#98621c")}
        ${hudButton("btn-bag", HudText.labels.menu.bag, 186, 0, "#4490dc", "#22589a")}
        ${hudButton("btn-daily", HudText.labels.menu.daily, 186, 48, "#dc9434", "#945c1c")}
        ${hudButton("btn-shop", HudText.labels.menu.shop, 0, 48, "#9862d0", "#5c3692")}
        ${hudButton("btn-achievements", HudText.labels.menu.achievements, 93, 48, "#449ab0", "#266478")}
        ${hudButton("btn-mine-goals", HudText.labels.menu.mineGoals, 186, 96, "#e27a50", "#96482c")}
        ${hudButton("btn-daily-goals", HudText.labels.menu.dailyGoals, 0, 96, "#46a898", "#22685e")}
      </div>

      <div class="panel bag-panel" id="bag-panel">
        <div class="bag-head">
          <span class="bag-title">${HudText.labels.bag}</span>
          <button class="mini-btn" id="btn-collection" style="left:46px;width:48px">${HudText.labels.collectionButton}</button>
          <button class="mini-btn" id="btn-settings" style="left:98px;width:48px">${HudText.labels.settingsButton}</button>
          <button class="mini-btn" id="btn-bag-toggle" style="left:150px;width:62px">${HudText.labels.collapse}</button>
        </div>
        <div id="bag-empty" class="bag-empty">${HudText.labels.emptyBag}</div>
        <div id="bag-rows"></div>
        <div id="bag-total-label" class="bag-total-label">${HudText.labels.totalLabel}</div>
        <div id="bag-total-value" class="bag-total-value">${init.bagTotal}</div>
      </div>

      <div id="tutorial" class="tutorial" hidden>
        <span id="tutorial-text"></span>
        <button id="tutorial-skip" class="mini-btn">${HudText.labels.skip}</button>
      </div>

      <div id="toast" class="toast" role="status" aria-live="polite" aria-atomic="true" hidden></div>

      <div class="popup panel" id="shop-panel" style="width:320px;height:${SHOP_PANEL_HEIGHT}px">
        <div class="popup-title" style="color:${COLORS.violet}">${HudText.labels.shop}</div>
        <button class="mini-btn popup-close" data-close="shop-panel" style="left:262px">${HudText.labels.close}</button>
        <div class="shop-coins" id="shop-coins">${init.shopCoins}</div>
        <div class="shop-hint">${HudText.labels.shopHint}</div>
        ${shopRowsHtml}
      </div>

      <div class="popup panel" id="achievements-panel" style="width:320px;height:${ACHIEVEMENTS_PANEL_HEIGHT}px">
        <div class="popup-title">${HudText.labels.achievements}</div>
        <div class="popup-count" id="achievements-count">${init.counts.achievements}</div>
        <button class="mini-btn popup-close" data-close="achievements-panel" style="left:262px">${HudText.labels.close}</button>
        ${achRowsHtml}
      </div>

      <div class="popup panel" id="mine-goals-panel" style="width:320px;height:${MINE_GOALS_PANEL_HEIGHT}px">
        <div class="popup-title">${HudText.labels.mineGoals}</div>
        <div class="popup-count" id="mine-goals-count">${init.counts.mineGoals}</div>
        <button class="mini-btn popup-close" data-close="mine-goals-panel" style="left:262px">${HudText.labels.close}</button>
        ${mineGoalRowsHtml}
      </div>

      <div class="popup panel" id="daily-goals-panel" style="width:320px;height:${DAILY_GOALS_PANEL_HEIGHT}px">
        <div class="popup-title">${HudText.labels.dailyGoals}</div>
        <div class="popup-count" id="daily-goals-count">${init.counts.dailyGoals}</div>
        <button class="mini-btn popup-close" data-close="daily-goals-panel" style="left:262px">${HudText.labels.close}</button>
        ${dailyGoalRowsHtml}
      </div>

      <div class="popup panel" id="collection-panel" style="width:${COLLECTION_PANEL_WIDTH}px;height:${COLLECTION_PANEL_HEIGHT}px">
        <div class="popup-title">${HudText.labels.collection}</div>
        <div class="popup-count" id="collection-count" style="left:250px;width:100px">${init.counts.collection}</div>
        <button class="mini-btn popup-close" data-close="collection-panel" style="left:${COLLECTION_PANEL_WIDTH - 60}px">${HudText.labels.close}</button>
        ${collectionRowsHtml}
      </div>

      <div class="popup panel" id="settings-panel" style="width:320px;height:${52 + 5 * 46 + 10}px">
        <div class="popup-title">${HudText.labels.settings}</div>
        <button class="mini-btn popup-close" data-close="settings-panel" style="left:262px">${HudText.labels.close}</button>
        <button class="mini-btn toggle-btn" id="sound-toggle">${init.sound}</button>
        <button class="mini-btn toggle-btn" id="effects-toggle">${init.effects}</button>
        <button class="mini-btn web-tool-btn" id="save-export" style="top:144px">저장 코드 내보내기</button>
        <button class="mini-btn web-tool-btn" id="save-import" style="top:190px">저장 코드 불러오기</button>
        <button class="mini-btn web-tool-btn danger" id="save-reset" style="top:236px">진행 초기화</button>
      </div>

      <div class="popup panel" id="save-dialog" style="width:440px;height:250px;z-index:40">
        <div class="popup-title" id="save-dialog-title">저장 코드</div>
        <button class="mini-btn" id="save-dialog-close">${HudText.labels.close}</button>
        <div id="save-dialog-note"></div>
        <textarea id="save-dialog-text" spellcheck="false" autocomplete="off"></textarea>
        <div id="save-dialog-error"></div>
        <div id="save-dialog-actions">
          <button class="mini-btn" id="save-dialog-copy">복사</button>
          <button class="mini-btn" id="save-dialog-apply">적용</button>
        </div>
      </div>
    `;

    el.hud = hud;
    el.status = $(".status-panel", hud);
    el.questStep = $("#quest-step", hud);
    el.coinsLabel = $("#coins-label", hud);
    el.bagLabel = $("#bag-label", hud);
    el.powerLabel = $("#power-label", hud);
    el.rebirthLabel = $("#rebirth-label", hud);
    el.questText = $("#quest-text", hud);
    el.questReward = $("#quest-reward", hud);
    el.questHint = $("#quest-hint", hud);
    el.questBar = $("#quest-bar", hud);
    el.btnSell = $("#btn-sell", hud);
    el.btnPickaxe = $("#btn-pickaxe", hud);
    el.btnBag = $("#btn-bag", hud);
    el.btnDaily = $("#btn-daily", hud);
    el.btnShop = $("#btn-shop", hud);
    el.btnAchievements = $("#btn-achievements", hud);
    el.btnMineGoals = $("#btn-mine-goals", hud);
    el.btnDailyGoals = $("#btn-daily-goals", hud);
    el.bagPanel = $("#bag-panel", hud);
    el.bagRows = $("#bag-rows", hud);
    el.bagEmpty = $("#bag-empty", hud);
    el.bagTotalLabel = $("#bag-total-label", hud);
    el.bagTotalValue = $("#bag-total-value", hud);
    el.bagToggle = $("#btn-bag-toggle", hud);
    el.tutorial = $("#tutorial", hud);
    el.tutorialText = $("#tutorial-text", hud);
    el.tutorialSkip = $("#tutorial-skip", hud);
    el.toast = $("#toast", hud);
    el.shopCoins = $("#shop-coins", hud);
    el.achievementsCount = $("#achievements-count", hud);
    el.mineGoalsCount = $("#mine-goals-count", hud);
    el.dailyGoalsCount = $("#daily-goals-count", hud);
    el.collectionCount = $("#collection-count", hud);
    el.soundToggle = $("#sound-toggle", hud);
    el.effectsToggle = $("#effects-toggle", hud);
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
    };
    el.shopRows = {};
    $all("[data-shop]", hud).forEach(function (row) { el.shopRows[row.dataset.shop] = row; });
    el.achRows = {};
    $all("[data-ach]", hud).forEach(function (row) { el.achRows[row.dataset.ach] = row; });
    el.mineGoalRows = {};
    $all("[data-area]", hud).forEach(function (row) { el.mineGoalRows[row.dataset.area] = row; });
    el.dailyGoalRows = {};
    $all("[data-goal]", hud).forEach(function (row) { el.dailyGoalRows[row.dataset.goal] = row; });
    el.collectionRows = {};
    $all("[data-ore]", hud).forEach(function (row) { el.collectionRows[row.dataset.ore] = row; });
  }

  // ------------------------------------------------------------------
  // Toast
  // ------------------------------------------------------------------
  let toastFadeTimer = null;
  let toastHideTimer = null;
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

  function swingPickaxe() {
    const p = $("#pickaxe");
    if (!p) return;
    p.classList.remove("swing");
    void p.offsetWidth;
    p.classList.add("swing");
  }

  function handleHit(info) {
    let x = window.innerWidth / 2;
    let y = window.innerHeight / 2;
    if (world) {
      const pt = world.oreScreenPoint(info.index);
      if (pt) { x = pt.x; y = pt.y; }
      world.swing();
    }
    swingPickaxe();
    if (info.broke) {
      playBreak();
      spawnBurst(x, y, info.ore.Color, 22, true);
      spawnFlash(x, y, info.ore.Color);
      spawnFloatText(x, y - 8, "+" + info.gained + " " + info.ore.Name, info.ore.Color);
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
  let bagCollapsed = false;
  let bagShownCount = 0;
  let bagExpandedHeight = 78;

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
    if (openPanel === name) openPanel = null;
    el.panels[name].classList.remove("open");
  }

  function applyBagLayout() {
    el.bagRows.style.display = bagCollapsed ? "none" : "block";
    el.bagTotalLabel.style.display = bagCollapsed ? "none" : "block";
    el.bagTotalValue.style.display = bagCollapsed ? "none" : "block";
    el.bagEmpty.style.display = (!bagCollapsed && bagShownCount === 0) ? "block" : "none";
    el.bagToggle.textContent = HudText.bag.toggle(bagCollapsed);
    el.bagPanel.style.height = (bagCollapsed ? 34 : bagExpandedHeight) + "px";
  }

  // ------------------------------------------------------------------
  // Render: status, quick buttons, bag, popups, tutorial
  // ------------------------------------------------------------------
  function nextUpgradeFor(def, state) {
    return HudText.nextUpgrade(def, state);
  }

  const quickDefs = {
    Sell: Object.assign({}, HudText.quickTexts.Sell),
    Pickaxe: Object.assign({ Upgrades: Config.PICKAXE_UPGRADES, Stat: "Power", Default: DEFAULTS.PickaxePower }, HudText.quickTexts.Pickaxe),
    Bag: Object.assign({ Upgrades: Config.BAG_UPGRADES, Stat: "Capacity", Default: DEFAULTS.BagCapacity }, HudText.quickTexts.Bag),
  };

  function quickUnlocked(station, state) {
    const quest = state.Quest;
    const firstDone = quest == null || quest.Repeat === true || (quest.Step || 1) > 1;
    return firstDone || (state.Stations && state.Stations[station] === true);
  }

  function setHudButton(button, text, size, disabledLook) {
    button.textContent = text;
    button.style.fontSize = size + "px";
    button.classList.toggle("is-disabled", !!disabledLook);
  }

  function renderStatus(state) {
    const st = HudText.status(state);
    el.coinsLabel.textContent = st.coins;
    el.bagLabel.textContent = st.bag;
    el.powerLabel.textContent = st.power;
    el.rebirthLabel.textContent = st.rebirth;
    const q = HudText.quest(state.Quest);
    el.questStep.textContent = q.step;
    el.questText.textContent = q.text;
    el.questReward.textContent = q.reward;
    el.questHint.textContent = q.hint;
    el.questBar.style.width = (q.fill * 100) + "%";
    el.questBar.style.background = q.done ? COLORS.green : COLORS.accent;
  }

  function renderButtons(state) {
    const sell = HudText.quickButton("Sell", quickDefs.Sell, state, quickUnlocked("Sell", state));
    setHudButton(el.btnSell, sell.text, sell.size, sell.disabled);
    const pick = HudText.quickButton("Pickaxe", quickDefs.Pickaxe, state, quickUnlocked("Pickaxe", state));
    setHudButton(el.btnPickaxe, pick.text, pick.size, pick.disabled);
    const bag = HudText.quickButton("Bag", quickDefs.Bag, state, quickUnlocked("Bag", state));
    setHudButton(el.btnBag, bag.text, bag.size, bag.disabled);
  }

  function renderBag(state) {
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
          <span class="b-name">${ore.Name}</span>
          <span class="b-count">${HudText.bag.count(n)}</span>
          <span class="b-value">${HudText.bag.value(value)}</span>
        </div>`);
        y += 20;
        shown += 1;
      }
    }
    el.bagRows.innerHTML = rowsHtml.join("");
    const layout = HudText.bag.layout(shown, bagCollapsed);
    bagShownCount = shown;
    el.bagRows.style.top = "28px";
    el.bagRows.style.height = layout.rowsHeight + "px";
    el.bagTotalLabel.style.top = layout.totalY + "px";
    el.bagTotalValue.style.top = layout.totalY + "px";
    el.bagTotalValue.textContent = HudText.bag.total(state.SellTotal);
    bagExpandedHeight = layout.expandedHeight;
    applyBagLayout();
  }

  function renderPanels(state) {
    // shop
    el.shopCoins.textContent = HudText.shop.coins(state.RebirthCoins);
    for (const item of Config.REBIRTH_SHOP) {
      const row = el.shopRows[item.Id];
      const info = HudText.shop.row(item, state);
      $('[data-field="level"]', row).textContent = info.level;
      $('[data-field="effect"]', row).textContent = info.effect;
      const buy = $(".buy-btn", row);
      buy.textContent = info.buy;
      buy.classList.toggle("is-disabled", info.disabled);
    }

    // achievements
    const unlocked = state.Achievements || {};
    const dataLike = {
      Stats: state.Stats || {}, PickaxePower: luaOr(state.Power, 1), BagCapacity: luaOr(state.Capacity, 0),
      Rebirths: luaOr(state.Rebirths, 0), RebirthShop: state.Shop || {}, Discoveries: state.Discoveries || {},
      FoundTreasures: state.FoundTreasures || {},
    };
    let achDone = 0;
    for (const achievement of Config.ACHIEVEMENTS) {
      const row = el.achRows[achievement.Id];
      const nameEl = $(".r-name", row);
      const progressEl = $('[data-field="progress"]', row);
      const info = HudText.achievement.progress(achievement, unlocked[achievement.Id], dataLike);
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
    for (const info of Config.MINE_GOAL_AREAS) {
      const row = el.mineGoalRows[info.Id];
      const goal = Config.MINE_GOALS[info.Id] && Config.MINE_GOALS[info.Id][0];
      if (!goal) continue;
      const progressEl = $('[data-field="progress"]', row);
      const fillEl = $('[data-field="fill"]', row);
      const res = HudText.mineGoal.row(info, goal, savedGoals[goal.Id], rebirths);
      if (res.done) goalDone += 1;
      progressEl.textContent = res.text;
      const color = res.state === "locked" ? COLORS.muted : (res.state === "done" ? COLORS.green : COLORS.accent);
      progressEl.style.color = color;
      fillEl.style.width = (res.fill * 100) + "%";
      fillEl.style.background = color;
    }
    el.mineGoalsCount.textContent = HudText.count(goalDone, Config.MINE_GOAL_AREAS.length);

    // daily goals
    const savedDaily = state.DailyGoals || {};
    let dailyDone = 0;
    for (const goal of Config.DAILY_GOALS) {
      const row = el.dailyGoalRows[goal.Id];
      const progressEl = $('[data-field="progress"]', row);
      const fillEl = $('[data-field="fill"]', row);
      const res = HudText.dailyGoal.row(goal, savedDaily[goal.Id]);
      if (res.done) dailyDone += 1;
      progressEl.textContent = res.text;
      const color = res.done ? COLORS.green : COLORS.accent;
      progressEl.style.color = color;
      fillEl.style.width = (res.fill * 100) + "%";
      fillEl.style.background = color;
    }
    el.dailyGoalsCount.textContent = HudText.count(dailyDone, Config.DAILY_GOALS.length);

    // collection
    const discovered = state.Discoveries || {};
    let colCount = 0;
    for (const ore of Config.ORES) {
      const statusEl = $('[data-field="status"]', el.collectionRows[ore.Id]);
      const found = !!discovered[ore.Id];
      if (found) colCount += 1;
      statusEl.textContent = HudText.collection.status(found);
      statusEl.style.color = found ? COLORS.green : COLORS.muted;
    }
    el.collectionCount.textContent = HudText.count(colCount, Config.ORES.length);

    // settings
    const settings = state.Settings || {};
    el.soundToggle.textContent = HudText.settings.sound(settings.SoundMuted === true);
    el.effectsToggle.textContent = HudText.settings.effects(settings.EffectsReduced === true);
  }

  function renderTutorial(state) {
    const text = HudText.tutorial(state);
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
      el.sceneTitle.textContent = layout.isMine ? layout.title : "로비";
      el.sceneSubtitle.textContent = layout.isMine ? layout.subtitle : "발판으로 이동해 판매·강화·환생·광산에 들어가세요";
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
        core.rebirth();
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
  function handleQuickAction(station) {
    playClick();
    const state = core.getState();
    const unlocked = quickUnlocked(station, state);
    const def = quickDefs[station];
    const toast = HudText.quickToast(station, def, state, unlocked);
    if (toast) {
      showToast(toast);
      return;
    }
    if (station === "Sell") core.sell(false);
    else if (station === "Pickaxe") core.upgradePickaxe();
    else core.upgradeBag();
    renderAll();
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
    renderTutorial(state);
    renderScene(state);
    document.body.classList.toggle("effects-reduced", state.Settings.EffectsReduced === true);
  }

  function updateHudScale() {
    const w = window.innerWidth;
    const h = window.innerHeight;
    let scale = Math.min((w - 8) / HUD_REQUIRED_WIDTH, (h - 8) / HUD_REQUIRED_HEIGHT);
    scale = clamp(scale, 0.58, 1);
    const root = $("#hud-root");
    root.style.width = (w / scale) + "px";
    root.style.height = (h / scale) + "px";
    root.style.transform = "scale(" + scale + ")";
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
    if (mode === "export") {
      el.saveDialogTitle.textContent = "저장 코드 내보내기";
      el.saveDialogNote.textContent = "아래 코드를 복사해 보관하세요. 같은 코드를 불러오면 지금 진행이 복구됩니다.";
      let code = "";
      try { code = SaveCode ? SaveCode.encode(core.exportSave()) : ""; } catch (e) { code = ""; }
      el.saveDialogText.readOnly = true;
      el.saveDialogText.value = code;
      el.saveDialogCopy.hidden = false;
      el.saveDialogApply.hidden = true;
      if (!code) setSaveDialogMessage("저장 코드를 만들 수 없습니다.", false);
      el.saveDialogText.focus();
      el.saveDialogText.select();
    } else if (mode === "import") {
      el.saveDialogTitle.textContent = "저장 코드 불러오기";
      el.saveDialogNote.textContent = "저장 코드를 붙여넣고 적용을 누르면 그 진행으로 바뀝니다. 지금 진행은 덮어써집니다.";
      el.saveDialogText.readOnly = false;
      el.saveDialogText.value = "";
      el.saveDialogCopy.hidden = true;
      el.saveDialogApply.hidden = false;
      el.saveDialogApply.textContent = "적용";
      el.saveDialogText.focus();
    } else {
      el.saveDialogTitle.textContent = "진행 초기화";
      el.saveDialogNote.textContent = "모든 진행과 저장을 지우고 처음부터 시작합니다. 되돌릴 수 없습니다.";
      el.saveDialogText.hidden = true;
      el.saveDialogText.readOnly = true;
      el.saveDialogText.value = "";
      el.saveDialogCopy.hidden = true;
      el.saveDialogApply.hidden = false;
      el.saveDialogApply.textContent = "초기화";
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
      setSaveDialogMessage(ok ? "복사했습니다." : "복사할 수 없으면 코드를 직접 선택해 복사하세요.", ok);
    }
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(function () {
        setSaveDialogMessage("복사했습니다.", true);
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
    const res = SaveCode ? SaveCode.decode(el.saveDialogText.value) : { ok: false, error: "저장 코드 도구를 불러오지 못했습니다." };
    if (!res.ok) {
      setSaveDialogMessage(res.error, false);
      return;
    }
    let clean = null;
    try { clean = Core.sanitize(res.save, Config); } catch (e) { clean = null; }
    if (!clean || typeof clean !== "object") {
      setSaveDialogMessage("저장 데이터를 확인할 수 없습니다.", false);
      return;
    }
    try {
      saveDisabled = true;
      localStorage.setItem(SAVE_KEY, JSON.stringify(clean));
      window.location.reload();
    } catch (e) {
      saveDisabled = false;
      setSaveDialogMessage("저장을 쓸 수 없습니다. 브라우저 저장 공간을 확인해 주세요.", false);
    }
  }

  // ------------------------------------------------------------------
  // Init
  // ------------------------------------------------------------------
  function init() {
    el.sceneTitle = $("#scene-title");
    el.sceneSubtitle = $("#scene-subtitle");
    buildHud();

    core = Core.createGame({
      data: loadSave(),
      hooks: {
        onNotify: showToast,
        onHit: handleHit,
        onChange: function () { renderAll(); },
      },
      schedule: function (fn, ms) { return setTimeout(fn, ms); },
    });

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
          return Math.round((Config.mineCooldown(data.RebirthShop.MiningSpeed || 0) + 0.01) * 1000);
        },
        onInteract: onWorldInteract,
      });
    }

    // HUD buttons
    el.btnSell.addEventListener("click", function () { handleQuickAction("Sell"); });
    el.btnPickaxe.addEventListener("click", function () { handleQuickAction("Pickaxe"); });
    el.btnBag.addEventListener("click", function () { handleQuickAction("Bag"); });
    el.btnDaily.addEventListener("click", function () { playClick(); core.claimDaily(); renderAll(); });
    el.btnShop.addEventListener("click", function () { playClick(); togglePanel("shop-panel"); });
    el.btnAchievements.addEventListener("click", function () { playClick(); togglePanel("achievements-panel"); });
    el.btnMineGoals.addEventListener("click", function () { playClick(); togglePanel("mine-goals-panel"); });
    el.btnDailyGoals.addEventListener("click", function () { playClick(); togglePanel("daily-goals-panel"); });
    $("#btn-collection").addEventListener("click", function () { playClick(); togglePanel("collection-panel"); });
    $("#btn-settings").addEventListener("click", function () { playClick(); togglePanel("settings-panel"); });
    el.bagToggle.addEventListener("click", function () {
      playClick();
      bagCollapsed = !bagCollapsed;
      applyBagLayout();
    });

    el.tutorialSkip.addEventListener("click", function () {
      playClick();
      core.skipTutorial();
      renderAll();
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
      }
    });

    el.soundToggle.addEventListener("click", function () {
      const data = core.getData();
      data.SoundMuted = !data.SoundMuted;
      if (!data.SoundMuted) playClick();
      renderAll();
      saveNow();
      showToast(HudText.settings.soundToast(data.SoundMuted));
    });
    el.effectsToggle.addEventListener("click", function () {
      const data = core.getData();
      data.EffectsReduced = !data.EffectsReduced;
      playClick();
      renderAll();
      saveNow();
      showToast(HudText.settings.effectsToast(data.EffectsReduced));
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
    showToast(HudText.welcome);

    let lastTick = performance.now();
    setInterval(function () {
      const now = performance.now();
      const dt = Math.min(1, (now - lastTick) / 1000);
      lastTick = now;
      const changed = core.tick(dt);
      if (changed) renderAll();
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
