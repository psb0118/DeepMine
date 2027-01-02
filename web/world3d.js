/* Deep Mine web preview 3D world.
 * A small Canvas 2D 3D renderer with a blocky miner avatar. It supports a
 * third-person follow camera (default) and a first-person camera. It reads the
 * same Config rules and Core world blocks as the 2D HUD, so mining, pads,
 * chest rewards and respawns still run through web/core.js unchanged.
 */
(function (root) {
  "use strict";

  const NEAR = 0.12;
  const ORE_HALF = 0.85;
  const ORE_HEIGHT = 1.7;
  const PLAYER_RADIUS = 0.42;
  const PAD_HALF = 1.25;
  const PAD_REACH = 2.15;
  const CHEST_HALF = 0.65;
  const CHEST_REACH = 2.1;
  const BASE_ORE_REACH = 2.35;
  const REACH_PER_LEVEL = 0.35;
  const THIRD_DIST = 5.4;
  const THIRD_TARGET_Y = 1.48;
  const EYE_HEIGHT = 1.7;
  const ORE_STEP_X = 2.2;
  const ORE_STEP_Z = 4.0;
  const ROOM_HEIGHT = 7;
  const ROOM_MAX_Z = 4;
  const FIRST_ORE_BACK = 11;
  const ROOM_BACK_MARGIN = 8;
  const VIEW_KEY = "DeepMine_WebViewMode_V1";
  const JUMP_SPEED = 8.4;
  const GRAVITY = -26;
  const SWING_MS = 240; // 0단계(채굴 간격 0.30초) 휘두름 길이(ms)
  const SWING_BASE_COOLDOWN = 0.30; // Roblox PickaxeClient와 같은 기준 채굴 간격(초)
  const AVATAR_FADE_START = 1.5;
  const AVATAR_FADE_END = 2.9;
  const MAX_RENDER_PIXELS = 2400000;
  const MIN_RENDER_SCALE = 0.6;
  const FONT = '"Source Sans 3", "Noto Sans KR", "Malgun Gothic", "Apple SD Gothic Neo", system-ui, sans-serif';
  const GUIDE_COLOR = "#78deff";
  const WALK_Y = 0;

  const LOBBY_BACKGROUND = "radial-gradient(circle at 50% 0%, #1d3440 0%, #141a22 45%, #0f1319 100%)";
  const LOBBY_PADS = [
    { key: "mine", mineId: "Mine", label: "일반 광산", labelEn: "Main Mine", action: "들어가기", actionEn: "Enter", color: "#50c8f0", x: 0, z: -9 },
    { key: "sell", label: "판매소", labelEn: "Sales Pad", action: "판매", actionEn: "Sell", color: "#2f9d73", x: -8.2, z: 4 },
    { key: "pickaxe", label: "곡괭이 강화", labelEn: "Pickaxe Upgrade", action: "강화", actionEn: "Upgrade", color: "#cc973a", x: 8.2, z: 4 },
    { key: "bag", label: "가방 강화", labelEn: "Bag Upgrade", action: "강화", actionEn: "Upgrade", color: "#3a84cc", x: 8.2, z: -4 },
    { key: "rebirth", label: "환생", labelEn: "Rebirth", action: "환생", actionEn: "Rebirth", color: "#9c54cc", x: -8.2, z: -4, holdMs: 1200 },
    { key: "pet", label: "펫 상점", labelEn: "Pet Shop", action: "펫 보기", actionEn: "View pets", color: "#c4805a", x: 0, z: -4 },
    { key: "deep", mineId: "Deep", label: "심층 광산", labelEn: "Deep Mine", action: "들어가기", actionEn: "Enter", color: "#466ebe", x: -8.6, z: 17, required: 1 },
    { key: "lava", mineId: "Lava", label: "용암 광산", labelEn: "Lava Mine", action: "들어가기", actionEn: "Enter", color: "#c45634", x: 0, z: 19.2, required: 3 },
    { key: "frost", mineId: "Frost", label: "빙하 광산", labelEn: "Frost Mine", action: "들어가기", actionEn: "Enter", color: "#4896c8", x: 8.6, z: 17, required: 5 },
  ];
  const VENDOR_STALL_KEYS = { sell: true, pickaxe: true, bag: true, rebirth: true, pet: true };
  const GATE_ARCH_KEYS = { mine: true, deep: true, lava: true, frost: true };
  const STALL_STYLE = {
    sell: { wood: "#6b513e", top: "#a17b55" },
    pickaxe: { wood: "#6b513e", top: "#a17b55" },
    bag: { wood: "#5b4938", top: "#8d7254" },
    rebirth: { wood: "#4f4660", top: "#7d70a0" },
    pet: { wood: "#6b4c3c", top: "#a97a5c" },
  };

  function resolveLang(lang) {
    return lang === "en" ? "en" : "ko";
  }

  function clamp(v, lo, hi) { return Math.min(hi, Math.max(lo, v)); }
  function lerp(a, b, t) { return a + (b - a) * t; }
  function lerpAngle(a, b, t) {
    let d = (b - a) % (Math.PI * 2);
    if (d > Math.PI) d -= Math.PI * 2;
    if (d < -Math.PI) d += Math.PI * 2;
    return a + d * t;
  }

  // ------------------------------------------------------------------
  // Camera and projection math (pure, used by tests)
  // ------------------------------------------------------------------
  function isPortraitViewport(w, h) {
    return h > w * 1.15;
  }

  function focalFor(w, h) {
    const base = Math.max(120, Math.min(h * 0.82, w * 1.0));
    // Portrait phones need a wider view so both shop rows fit on screen.
    if (isPortraitViewport(w, h)) return Math.max(120, Math.min(base, w * 0.625));
    return base;
  }

  // Fit a pill label inside a portrait screen and stack it below earlier labels.
  function fitPortraitLabel(px, py, boxW, boxH, screenW, safeTop, rects) {
    const edge = 8;
    let x = px;
    if (boxW <= screenW - edge * 2) x = clamp(x, edge + boxW / 2, screenW - edge - boxW / 2);
    else x = screenW / 2;
    let y = py;
    if (safeTop > 0) y = Math.max(y, safeTop + 8 + boxH / 2);
    const list = rects || [];
    for (let guard = 0; guard <= list.length + 2; guard++) {
      let moved = false;
      for (const rect of list) {
        const overlapsX = x - boxW / 2 < rect.x2 + 4 && x + boxW / 2 > rect.x1 - 4;
        const overlapsY = y - boxH / 2 < rect.y2 + 4 && y + boxH / 2 > rect.y1 - 4;
        if (overlapsX && overlapsY) {
          y = rect.y2 + 4 + boxH / 2;
          moved = true;
        }
      }
      if (!moved) break;
    }
    return { x: x, y: y, rect: { x1: x - boxW / 2, y1: y - boxH / 2, x2: x + boxW / 2, y2: y + boxH / 2 } };
  }

  function forward(yaw, pitch) {
    const cp = Math.cos(pitch);
    return { x: Math.sin(yaw) * cp, y: Math.sin(pitch), z: -Math.cos(yaw) * cp };
  }

  function right(yaw) {
    return { x: Math.cos(yaw), y: 0, z: Math.sin(yaw) };
  }

  function up(yaw, pitch) {
    const sp = Math.sin(pitch);
    return { x: -Math.sin(yaw) * sp, y: Math.cos(pitch), z: Math.cos(yaw) * sp };
  }

  function toView(basis, p) {
    const dx = p.x - basis.x;
    const dy = p.y - basis.y;
    const dz = p.z - basis.z;
    return {
      x: dx * basis.r.x + dy * basis.r.y + dz * basis.r.z,
      y: dx * basis.u.x + dy * basis.u.y + dz * basis.u.z,
      z: dx * basis.f.x + dy * basis.f.y + dz * basis.f.z,
    };
  }

  function makeBasis(cam) {
    return {
      x: cam.x, y: cam.y, z: cam.z,
      yaw: cam.yaw, pitch: cam.pitch,
      r: right(cam.yaw),
      u: up(cam.yaw, cam.pitch),
      f: forward(cam.yaw, cam.pitch),
    };
  }

  function clipNear(points) {
    const out = [];
    const n = points.length;
    if (n === 0) return out;
    for (let i = 0; i < n; i++) {
      const a = points[i];
      const b = points[(i + 1) % n];
      const ain = a.z >= NEAR;
      const bin = b.z >= NEAR;
      if (ain) out.push(a);
      if (ain !== bin) {
        const t = (NEAR - a.z) / (b.z - a.z);
        out.push({ x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t, z: NEAR });
      }
    }
    return out;
  }

  function projectView(v, w, h, focal) {
    return { x: w / 2 + (v.x / v.z) * focal, y: h / 2 - (v.y / v.z) * focal, z: v.z };
  }

  function projectPoint(basis, p, w, h, focal) {
    const v = toView(basis, p);
    if (v.z <= NEAR) return null;
    return projectView(v, w, h, focal);
  }

  // ------------------------------------------------------------------
  // Layout (pure): lobby and mine room geometry
  // ------------------------------------------------------------------
  function buildLayout(config, key, lang) {
    const code = resolveLang(lang);
    const en = code === "en";
    if (key === "Lobby" || !config.MINES[key]) {
      const lamps = [];
      for (const z of [-7, 1, 9, 17]) {
        lamps.push({ x: -13.55, y: 6.4, z: z }, { x: 13.55, y: 6.4, z: z });
      }
      const stalls = [];
      const gates = [];
      const pads = LOBBY_PADS.map(function (p) {
        const copy = Object.assign({}, p);
        if (en) {
          copy.label = p.labelEn || p.label;
          copy.action = p.actionEn || p.action;
        }
        if (VENDOR_STALL_KEYS[p.key]) {
          copy.labelY = 4.75;
          stalls.push({ key: copy.key, x: copy.x, z: copy.z, color: copy.color, label: copy.label });
          lamps.push({ x: copy.x + 1.55, y: 3.42, z: copy.z + 1.04, color: copy.color, radius: 2.0 });
        } else if (GATE_ARCH_KEYS[p.key]) {
          const span = p.key === "mine" ? 2.25 : 1.7;
          const height = p.key === "mine" ? 4.4 : 3.6;
          copy.labelY = height + 0.7;
          gates.push({ key: copy.key, x: copy.x, z: copy.z, color: copy.color, label: copy.label, span: span, height: height });
          lamps.push({ x: copy.x - span, y: height + 0.45, z: copy.z, color: copy.color, radius: 1.8 });
        }
        return copy;
      });
      // Floor paths: spawn -> central aisle -> shop branches -> gates -> mine.
      const paths = [
        { x: 0, z: 0.6, sx: 1.35, sz: 16.8, color: "#223644" },
        { x: -0.85, z: 0.6, sx: 0.12, sz: 16.8, color: "#4cc6ea" },
        { x: 0.85, z: 0.6, sx: 0.12, sz: 16.8, color: "#4cc6ea" },
        { x: 0, z: 11.5, sx: 1.35, sz: 5.0, color: "#223644" },
        { x: -4.1, z: 4, sx: 5.4, sz: 0.62, color: "#2f9d73" },
        { x: 4.1, z: 4, sx: 5.4, sz: 0.62, color: "#cc973a" },
        { x: -4.1, z: -4, sx: 5.4, sz: 0.62, color: "#9c54cc" },
        { x: 4.1, z: -4, sx: 5.4, sz: 0.62, color: "#3a84cc" },
        { x: -4.5, z: 15.4, sx: 6.0, sz: 0.55, color: "#466ebe" },
        { x: 0, z: 17.0, sx: 0.55, sz: 4.0, color: "#c45634" },
        { x: 4.5, z: 15.4, sx: 6.0, sz: 0.55, color: "#4896c8" },
      ];
      return {
        key: "Lobby",
        lang: code,
        isMine: false,
        title: en ? "Lobby" : "로비",
        subtitle: en ? "Step on a pad to sell, upgrade, rebirth, or enter a mine" : "발판을 눌러 판매·강화·환생·광산 이동을 하세요",
        background: LOBBY_BACKGROUND,
        wall: "#2d3646",
        accent: "#ffd28a",
        lamp: "#ffe2aa",
        bounds: { minX: -14, maxX: 14, minZ: -12, maxZ: 22, height: 8 },
        spawn: { x: 0, z: 14, yaw: 0 },
        pads: pads,
        stalls: stalls,
        gates: gates,
        paths: paths,
        signs: [{ x: 0, y: 7.05, z: -11.72, text: "DEEP MINE", color: "#78deff", size: 16 }],
        rows: 0, cols: 0,
        col0X: 0, row0Z: 0,
        chest: null,
        lamps: lamps,
        exitSpawn: { x: 0, z: -6.4, yaw: Math.PI },
      };
    }
    const def = config.MINES[key];
    const rows = def.Rows;
    const cols = def.Cols;
    const width = Math.max(18, cols * ORE_STEP_X + 6);
    const maxZ = ROOM_MAX_Z;
    const row0Z = maxZ - FIRST_ORE_BACK;
    const lastRowZ = row0Z - (rows - 1) * ORE_STEP_Z;
    const minZ = lastRowZ - ROOM_BACK_MARGIN;
    const halfW = width / 2;
    const bounds = { minX: -halfW, maxX: halfW, minZ: minZ, maxZ: maxZ, height: ROOM_HEIGHT };
    const pads = [{
      key: "exit", label: en ? "To Lobby" : "로비로", action: en ? "Exit" : "나가기", color: "#8a94a6",
      x: 0, z: maxZ - 2.2, holdMs: 0, exit: true,
    }];
    const treasure = config.MINE_TREASURES && config.MINE_TREASURES[key];
    const chest = def.HasTreasure ? {
      x: halfW - 2.8,
      z: minZ + 4.2,
      label: treasure ? (en ? (treasure.NameEn || treasure.Name) : treasure.Name) : (en ? "Hidden Treasure" : "숨은 보물상자"),
    } : null;
    const lamps = [];
    const lampZ = [maxZ - 4, (maxZ + minZ) / 2, minZ + 4];
    for (const z of lampZ) {
      lamps.push({ x: -halfW + 0.35, y: ROOM_HEIGHT - 1.05, z: z }, { x: halfW - 0.35, y: ROOM_HEIGHT - 1.05, z: z });
    }
    const ribs = [];
    for (const side of [-1, 1]) {
      for (const z of [maxZ - 1.6, (maxZ + minZ) / 2, minZ + 2.0]) {
        ribs.push({ x: side * (halfW - 0.28), z: z });
      }
    }
    const wallGuideX = halfW - 0.82;
    const pathEdges = [
      { x: -wallGuideX, z0: maxZ - 1.6, z1: minZ + 1.6 },
      { x: wallGuideX, z0: maxZ - 1.6, z1: minZ + 1.6 },
    ];
    const entryPath = { x: 0, z0: maxZ - 1.2, z1: row0Z + 1.5 };
    const chestPath = chest ? { x0: 0, x1: chest.x, z: chest.z } : null;
    return {
      key: key,
      lang: code,
      isMine: true,
      title: en ? (def.TitleEn || def.Title) : def.Title,
      subtitle: en ? (def.SubtitleEn || def.Subtitle) : def.Subtitle,
      background: def.Background,
      wall: def.Wall,
      accent: def.Accent,
      lamp: def.Lamp,
      bounds: bounds,
      spawn: { x: 0, z: maxZ - 5.8, yaw: 0 },
      pads: pads,
      rows: rows,
      cols: cols,
      col0X: (cols - 1) / 2,
      row0Z: row0Z,
      chest: chest,
      lamps: lamps,
      ribs: ribs,
      pathEdges: pathEdges,
      entryPath: entryPath,
      chestPath: chestPath,
    };
  }

  function orePos(layout, row, col) {
    return {
      x: (col - layout.col0X) * ORE_STEP_X,
      y: 0.95,
      z: layout.row0Z - row * ORE_STEP_Z,
    };
  }

  // ------------------------------------------------------------------
  // Player movement and targeting (pure)
  // ------------------------------------------------------------------
  function stepPlayer(player, input, camYaw, dt, speed, bounds) {
    let ix = Number(input && input.x) || 0;
    let iy = Number(input && input.y) || 0;
    const len = Math.hypot(ix, iy);
    if (len > 1) { ix /= len; iy /= len; }
    const moving = len > 0.01;
    const f = forward(camYaw, 0);
    const r = right(camYaw);
    const mx = f.x * iy + r.x * ix;
    const mz = f.z * iy + r.z * ix;
    const next = {
      x: player.x + mx * speed * dt,
      z: player.z + mz * speed * dt,
      yaw: player.yaw || 0,
      walkPhase: player.walkPhase || 0,
      moving: moving,
    };
    if (moving) {
      const desired = Math.atan2(mx, -mz);
      next.yaw = lerpAngle(player.yaw || 0, desired, 1 - Math.exp(-14 * dt));
      next.walkPhase = (player.walkPhase || 0) + dt * speed * 0.9;
    }
    const b = bounds;
    next.x = clamp(next.x, b.minX + PLAYER_RADIUS, b.maxX - PLAYER_RADIUS);
    next.z = clamp(next.z, b.minZ + PLAYER_RADIUS, b.maxZ - PLAYER_RADIUS);
    return next;
  }

  function resolveObstacles(player, obstacles, bounds) {
    const r = PLAYER_RADIUS;
    let x = player.x;
    let z = player.z;
    for (const obs of obstacles) {
      const dx = x - obs.x;
      const dz = z - obs.z;
      const cx = clamp(dx, -obs.hx, obs.hx);
      const cz = clamp(dz, -obs.hz, obs.hz);
      const ox = dx - cx;
      const oz = dz - cz;
      const d2 = ox * ox + oz * oz;
      if (d2 < r * r) {
        if (d2 > 1e-8) {
          const d = Math.sqrt(d2);
          const push = r - d;
          x += (ox / d) * push;
          z += (oz / d) * push;
        } else {
          const px = obs.hx + r - Math.abs(dx);
          const pz = obs.hz + r - Math.abs(dz);
          if (px <= pz) x += (dx >= 0 ? 1 : -1) * px;
          else z += (dz >= 0 ? 1 : -1) * pz;
        }
      }
    }
    if (bounds) {
      x = clamp(x, bounds.minX + r, bounds.maxX - r);
      z = clamp(z, bounds.minZ + r, bounds.maxZ - r);
    }
    return { x: x, z: z };
  }

  function cameraFor(mode, player, yaw, pitch, bounds) {
    if (mode === "first") {
      return { x: player.x, y: (player.y || 0) + EYE_HEIGHT, z: player.z, yaw: yaw, pitch: pitch, mode: "first" };
    }
    const f = forward(yaw, pitch);
    const tx = player.x;
    const ty = (player.y || 0) + THIRD_TARGET_Y;
    const tz = player.z;
    let cx = tx - f.x * THIRD_DIST;
    let cy = ty - f.y * THIRD_DIST;
    let cz = tz - f.z * THIRD_DIST;
    if (bounds) {
      cx = clamp(cx, bounds.minX + 0.55, bounds.maxX - 0.55);
      cz = clamp(cz, bounds.minZ + 0.55, bounds.maxZ - 0.55);
      cy = clamp(cy, 0.9, bounds.height - 0.5);
    }
    return { x: cx, y: cy, z: cz, yaw: yaw, pitch: pitch, mode: "third" };
  }

  // Jump physics (pure): returns the next height and vertical speed.
  function stepJump(y, vy, dt) {
    const t = Math.max(0, Math.min(0.1, Number(dt) || 0));
    let ny = (Number(y) || 0) + (Number(vy) || 0) * t;
    let nvy = (Number(vy) || 0) + GRAVITY * t;
    if (ny <= 0) { ny = 0; nvy = 0; }
    return { y: ny, vy: nvy };
  }
  function startJump(y, vy) {
    return (Number(y) || 0) <= 0.001 ? JUMP_SPEED : (Number(vy) || 0);
  }

  // Avatar fade when the third-person camera is pushed close by a wall.
  function avatarAlphaFor(mode, cam, player) {
    if (mode !== "third" || !cam || !player) return 0;
    const d = Math.hypot(cam.x - player.x, cam.z - player.z);
    if (d <= AVATAR_FADE_START) return 0;
    if (d >= AVATAR_FADE_END) return 1;
    return Math.round(((d - AVATAR_FADE_START) / (AVATAR_FADE_END - AVATAR_FADE_START)) * 100) / 100;
  }

  // Roblox PickaxeClient와 같게, 현재 채굴 간격에 비례해 휘두름 길이를 줄인다.
  // 0단계 0.30초 → 240ms, 4단계 0.18초 → 144ms, 5단계 0.15초 → 120ms.
  function swingMsFor(cooldownSec) {
    const cd = Number(cooldownSec);
    const safe = Number.isFinite(cd) && cd > 0 ? cd : SWING_BASE_COOLDOWN;
    const scale = clamp(safe / SWING_BASE_COOLDOWN, 0.4, 1);
    return Math.round(SWING_MS * scale);
  }

  // 0 before/after a swing, 0..1 while the swing plays.
  function swingProgress(now, swingUntil, duration) {
    const d = Math.max(1, Number(duration) || SWING_MS);
    if (!(swingUntil > now)) return 0;
    const elapsed = d - (swingUntil - now);
    return clamp(elapsed / d, 0, 1);
  }

  // Backing-store DPR with a pixel budget and an adaptive quality scale.
  function renderDprFor(w, h, deviceDpr, scale) {
    const base = clamp(Number(deviceDpr) || 1, 0.5, 2);
    const s = clamp(Number(scale) || 1, MIN_RENDER_SCALE, 1);
    const cap = Math.sqrt(MAX_RENDER_PIXELS / Math.max(1, w * h));
    return Math.max(0.5, Math.min(base * s, cap));
  }

  // Low-memory or low-core devices start at a lower render scale so the first
  // seconds stay smooth; the adaptive loop can raise it again later.
  function initialRenderScale(opts) {
    const o = opts || {};
    const memory = Number(o.deviceMemory);
    const cores = Number(o.hardwareConcurrency);
    if ((memory > 0 && memory <= 2) || (cores > 0 && cores <= 2)) return 0.8;
    return 1;
  }

  function oreReachFor(shopReachLevel) {
    const level = Math.max(0, Math.floor(Number(shopReachLevel) || 0));
    return Math.min(8, BASE_ORE_REACH + REACH_PER_LEVEL * level);
  }

  // Alive ore closest to a point; used by the guide beam and ore highlight.
  function nearestAliveOreIndex(layout, blocks, x, z) {
    if (!layout || !blocks) return -1;
    let best = -1;
    let bestD = Infinity;
    const px = Number(x) || 0;
    const pz = Number(z) || 0;
    for (const b of blocks) {
      if (!b.alive) continue;
      const pos = orePos(layout, b.row, b.col);
      const d = Math.hypot(px - pos.x, pz - pos.z);
      if (d < bestD) { bestD = d; best = b.index; }
    }
    return best;
  }

  function findNearestTarget(layout, player, blocks, config, opts) {
    opts = opts || {};
    const en = resolveLang(opts.lang) === "en";
    let best = null;
    let bestD = Infinity;
    const px = player.x;
    const pz = player.z;
    if (layout.isMine && blocks) {
      const reach = opts.oreReach != null ? opts.oreReach : oreReachFor(0);
      for (const b of blocks) {
        if (!b.alive) continue;
        const pos = orePos(layout, b.row, b.col);
        const d = Math.hypot(px - pos.x, pz - pos.z);
        if (d <= reach && d < bestD) {
          const ore = config.oreById(b.oreId);
          bestD = d;
          best = {
            kind: "ore", key: "ore", index: b.index, oreId: b.oreId,
            name: ore ? (en ? (ore.NameEn || ore.Name) : ore.Name) : "", action: en ? "Swing" : "휘두르기", holdMs: 0,
            color: ore ? ore.Color : "#ffffff",
            x: pos.x, y: 1.05, z: pos.z,
          };
        }
      }
    }
    if (layout.chest) {
      const d = Math.hypot(px - layout.chest.x, pz - layout.chest.z);
      if (d <= CHEST_REACH && d < bestD) {
        const found = !!(opts.foundTreasures && opts.foundTreasures[layout.key]);
        bestD = d;
        best = {
          kind: "chest", key: "chest", label: layout.chest.label,
          action: en ? (found ? "Opened" : "Open") : (found ? "열림" : "열기"), holdMs: found ? 0 : 800, found: found,
          x: layout.chest.x, y: 1.1, z: layout.chest.z,
        };
      }
    }
    const rebirths = Math.max(0, Math.floor(Number(opts.rebirths) || 0));
    for (const pad of layout.pads) {
      const d = Math.hypot(px - pad.x, pz - pad.z);
      if (d <= PAD_REACH && d < bestD) {
        const locked = !!(pad.required && rebirths < pad.required);
        bestD = d;
        best = {
          kind: "pad", key: pad.key, mineId: pad.mineId, label: pad.label,
          action: pad.action, color: pad.color, required: pad.required || 0,
          locked: locked, holdMs: locked ? 0 : (pad.holdMs || 0),
          exit: pad.exit === true,
          x: pad.x, y: 0.2, z: pad.z,
        };
      }
    }
    return best;
  }

  function promptFor(target, coarse, lang) {
    if (!target) return "";
    const en = resolveLang(lang) === "en";
    const prefix = coarse ? "" : "E · ";
    if (target.kind === "ore") return en ? "Swing pickaxe · " + target.name : target.name + " · 곡괭이 휘두르기";
    if (target.kind === "chest") {
      if (en) return prefix + target.label + (target.found ? " (opened)" : (target.holdMs > 0 ? " · Hold" : ""));
      return prefix + target.label + (target.found ? " (열림)" : (target.holdMs > 0 ? " · 길게 누르기" : ""));
    }
    if (target.kind === "pad") {
      let s = prefix + target.label;
      if (target.locked) s += en ? " · Needs " + target.required + " rebirths" : " · 환생 " + target.required + "회 필요";
      else if (target.holdMs > 0) s += en ? " · Hold" : " · 길게 누르기";
      return s;
    }
    return "";
  }

  function guidePadKey(target) {
    switch (target) {
      case "MineBeacon": return "mine";
      case "SellPad": return "sell";
      case "PickaxePad": return "pickaxe";
      case "BagPad": return "bag";
      case "RebirthPad": return "rebirth";
      default: return null;
    }
  }

  function viewButtonLabel(mode, lang) {
    if (resolveLang(lang) === "en") return mode === "first" ? "View: First person" : "View: Third person";
    return mode === "first" ? "시점: 1인칭" : "시점: 3인칭";
  }

  function viewButtonAriaLabel(mode, lang) {
    if (resolveLang(lang) === "en") return mode === "first" ? "Switch to third-person view" : "Switch to first-person view";
    return mode === "first" ? "3인칭 시점으로 전환" : "1인칭 시점으로 전환";
  }

  // respawnAt uses Unix seconds (core.js nowSec), not animation milliseconds.
  function respawnSeconds(respawnAt, nowSec) {
    return Math.max(0, Math.ceil((respawnAt || 0) - nowSec));
  }

  // ------------------------------------------------------------------
  // Colors
  // ------------------------------------------------------------------
  const rgbCache = new Map();
  function parseColor(color) {
    if (rgbCache.has(color)) return rgbCache.get(color);
    let out = [200, 200, 200];
    if (typeof color === "string") {
      let hex = color.trim();
      if (/^rgba?\(/i.test(hex)) {
        const m = hex.match(/-?\d+(\.\d+)?/g);
        if (m && m.length >= 3) out = [Number(m[0]), Number(m[1]), Number(m[2])];
      } else {
        if (hex[0] === "#") hex = hex.slice(1);
        if (hex.length === 3) hex = hex[0] + hex[0] + hex[1] + hex[1] + hex[2] + hex[2];
        if (hex.length >= 6) {
          const n = parseInt(hex.slice(0, 6), 16);
          if (!isNaN(n)) out = [(n >> 16) & 255, (n >> 8) & 255, n & 255];
        }
      }
    }
    rgbCache.set(color, out);
    return out;
  }
  function shade(color, factor, alpha) {
    const rgb = Array.isArray(color) ? color : parseColor(color);
    const r = clamp(Math.round(rgb[0] * factor), 0, 255);
    const g = clamp(Math.round(rgb[1] * factor), 0, 255);
    const b = clamp(Math.round(rgb[2] * factor), 0, 255);
    return alpha == null ? "rgb(" + r + "," + g + "," + b + ")" : "rgba(" + r + "," + g + "," + b + "," + alpha + ")";
  }
  function hexWithAlpha(color, alpha) {
    const rgb = parseColor(color);
    return "rgba(" + rgb[0] + "," + rgb[1] + "," + rgb[2] + "," + alpha + ")";
  }

  // ------------------------------------------------------------------
  // Runtime world view
  // ------------------------------------------------------------------
  function create(opts) {
    opts = opts || {};
    const canvas = opts.canvas;
    const config = opts.config;
    const elements = opts.elements || {};
    if (!canvas || !config) return null;
    const ctx = canvas.getContext ? canvas.getContext("2d") : null;
    if (!ctx) return null;

    let layout = null;
    let stateCache = null;
    let nearest = null;
    let mode = "third";
    let camYaw = 0;
    let camPitch = -0.17;
    let lastSize = { w: 1, h: 1, dpr: 1 };
    let lastFocal = 1;
    let lastPortrait = false;
    let labelSafeTop = 0;
    let labelSafeKey = "";
    let labelSafeAt = 0;
    let portraitLabelRects = [];
    let lastBasis = null;
    let lastBlocks = [];
    let rafId = null;
    let lastT = 0;
    let running = true;
    let renderScale = initialRenderScale({
      deviceMemory: root.navigator && root.navigator.deviceMemory,
      hardwareConcurrency: root.navigator && root.navigator.hardwareConcurrency,
    });
    let fpsFrames = 0;
    let fpsElapsed = 0;

    const player = { x: 0, z: 0, y: 0, vy: 0, yaw: 0, walkPhase: 0, moving: false, swingUntil: 0, swingMs: SWING_MS };

    const keys = new Set();
    const joy = { x: 0, y: 0, pointerId: null };
    let look = null;
    const press = { sources: {}, active: false, startAt: 0, holdMs: 0, holdFired: false, kind: null, repeatAt: 0 };
    const coarse = !!(root.matchMedia && root.matchMedia("(pointer: coarse)").matches);

    // View mode ------------------------------------------------
    function loadSavedMode() {
      try {
        const saved = root.localStorage && root.localStorage.getItem(VIEW_KEY);
        return saved === "first" ? "first" : "third";
      } catch (e) { return "third"; }
    }
    function setViewMode(next, persist) {
      mode = next === "first" ? "first" : "third";
      if (document.body) {
        document.body.classList.toggle("view-first", mode === "first");
        document.body.classList.toggle("view-third", mode === "third");
      }
      if (elements.viewBtn) {
        elements.viewBtn.textContent = viewButtonLabel(mode, language());
        elements.viewBtn.setAttribute("aria-label", viewButtonAriaLabel(mode, language()));
      }
      camPitch = clamp(camPitch, -1.0, 0.9);
      if (persist) {
        try { if (root.localStorage) root.localStorage.setItem(VIEW_KEY, mode); } catch (e) { /* private mode */ }
      }
      if (opts.onViewChange) opts.onViewChange(mode);
    }
    function toggleView() {
      setViewMode(mode === "first" ? "third" : "first", true);
    }

    // Resize ---------------------------------------------------
    function resize() {
      const w = Math.max(1, root.innerWidth || 1);
      const h = Math.max(1, root.innerHeight || 1);
      const dpr = renderDprFor(w, h, root.devicePixelRatio || 1, renderScale);
      lastSize = { w: w, h: h, dpr: dpr };
      lastFocal = focalFor(w, h);
      lastPortrait = isPortraitViewport(w, h);
      labelSafeKey = "";
      canvas.width = Math.round(w * dpr);
      canvas.height = Math.round(h * dpr);
    }

    // Scene enter / sync --------------------------------------
    function language() {
      return resolveLang(opts.getLanguage ? opts.getLanguage() : "ko");
    }

    // HUD 이동 버튼이 부르는 곳: 로비 발판 바로 앞으로 이동시킨다.
    function teleportToPad(padKey) {
      if (!layout || !padKey) return false;
      const pad = (layout.pads || []).find(function (p) { return p.key === padKey; });
      if (!pad) return false;
      player.x = pad.x;
      player.z = pad.z + 1.7;
      player.y = 0;
      player.vy = 0;
      player.yaw = 0;
      player.walkPhase = 0;
      player.moving = false;
      camYaw = 0;
      nearest = null;
      pressEnd();
      return true;
    }

    function enter(key, info) {
      const prevKey = layout ? layout.key : null;
      layout = buildLayout(config, key, language());
      const fromMine = !!(info && info.fromMine === true) || (prevKey && prevKey !== "Lobby" && layout.key === "Lobby");
      let spawn = layout.spawn;
      if (layout.key === "Lobby" && fromMine && layout.exitSpawn) spawn = layout.exitSpawn;
      player.x = spawn.x;
      player.z = spawn.z;
      player.y = 0;
      player.vy = 0;
      player.yaw = spawn.yaw || 0;
      player.walkPhase = 0;
      player.moving = false;
      player.swingUntil = 0;
      player.swingMs = SWING_MS;
      camYaw = spawn.yaw || 0;
      camPitch = mode === "first" ? -0.04 : -0.17;
      nearest = null;
      pressEnd();
      canvas.style.background = layout.background;
      return layout;
    }

    function sync(state) {
      stateCache = state || null;
    }

    // DOM prompt / action button -------------------------------
    let lastPrompt = null;
    let lastAction = null;
    let lastIdle = null;
    function setPrompt(text) {
      if (text === lastPrompt) return;
      lastPrompt = text;
      if (!elements.prompt) return;
      elements.prompt.textContent = text;
      elements.prompt.hidden = !text;
    }
    function setAction(text, idle) {
      if (text !== lastAction) {
        lastAction = text;
        if (elements.actionLabel) elements.actionLabel.textContent = text;
      }
      if (idle !== lastIdle) {
        lastIdle = idle;
        if (elements.action) elements.action.classList.toggle("is-idle", !!idle);
      }
    }
    function setHoldBar(progress) {
      if (elements.actionHold) elements.actionHold.style.height = Math.round(clamp(progress, 0, 1) * 100) + "%";
    }
    function currentNearest() {
      if (!layout) return null;
      const state = stateCache || {};
      return findNearestTarget(layout, player, lastBlocks, config, {
        oreReach: oreReachFor(state.Shop ? state.Shop.Reach : 0),
        rebirths: state.Rebirths || 0,
        foundTreasures: state.FoundTreasures || {},
        lang: language(),
      });
    }

    // Interaction press / hold --------------------------------
    // 현재 곡괭이 속도 강화 단계(채굴 간격)에 맞춘 휘두름 길이(ms).
    function currentSwingMs() {
      const state = stateCache || {};
      const level = state.RebirthShop ? state.RebirthShop.MiningSpeed : 0;
      let cooldown = config && typeof config.mineCooldown === "function" ? config.mineCooldown(level || 0) : SWING_BASE_COOLDOWN;
      const ability = config && config.abilityFor ? config.abilityFor(state) : null;
      if (ability && ability.CooldownMultiplier) cooldown *= ability.CooldownMultiplier;
      return swingMsFor(cooldown);
    }
    function startSwing(now) {
      player.swingMs = currentSwingMs();
      player.swingUntil = now + player.swingMs;
      return player.swingMs;
    }
    function fireInteract(target) {
      if (!target) return;
      if (target.kind === "ore") startSwing(performance.now());
      if (opts.onInteract) opts.onInteract(target);
    }
    function startPress(source) {
      if (!layout) return;
      press.sources[source] = true;
      if (press.active) return;
      const t = currentNearest();
      // E 키로는 광물을 캐지 않는다. 광물은 곡괭이 휘두름(화면 탭·동작 버튼)으로만 캔다.
      if (!t || (source === "key" && t.kind === "ore")) return;
      press.active = true;
      press.startAt = performance.now();
      press.holdFired = false;
      press.kind = t ? t.kind : null;
      press.holdMs = t && t.holdMs > 0 ? t.holdMs : 0;
      press.repeatAt = 0;
      if (press.holdMs > 0) return;
      fireInteract(t);
      if (t.kind === "ore") {
        const delay = opts.getMineDelayMs ? opts.getMineDelayMs() : 300;
        press.repeatAt = performance.now() + Math.max(60, delay);
      }
    }
    function endPress(source) {
      if (source && press.sources[source]) delete press.sources[source];
      else if (!source) press.sources = {};
      if (Object.keys(press.sources).length > 0) return;
      press.active = false;
      press.holdMs = 0;
      press.holdFired = false;
      press.kind = null;
      press.repeatAt = 0;
      setHoldBar(0);
    }
    function pressEnd() { endPress(null); }
    function updatePress(now) {
      if (!press.active) { setHoldBar(0); return; }
      if (press.holdMs > 0 && !press.holdFired) {
        const p = clamp((now - press.startAt) / press.holdMs, 0, 1);
        setHoldBar(p);
        if (p >= 1) {
          press.holdFired = true;
          const t = currentNearest();
          setHoldBar(0);
          if (t && (t.kind === "ore" || t.holdMs > 0)) fireInteract(t);
        }
        return;
      }
      if (press.kind === "ore" && press.repeatAt > 0 && now >= press.repeatAt) {
        const t = currentNearest();
        if (t && t.kind === "ore") {
          fireInteract(t);
          const delay = opts.getMineDelayMs ? opts.getMineDelayMs() : 300;
          press.repeatAt = now + Math.max(60, delay);
        } else {
          press.repeatAt = 0;
        }
      }
    }
    function tapInteract() {
      const t = currentNearest();
      if (!t) return;
      if (t.holdMs > 0) return;
      fireInteract(t);
    }

    function jump() {
      player.vy = startJump(player.y, player.vy);
    }

    // Input events --------------------------------------------
    function isTypingTarget(target) {
      if (!target) return false;
      const tag = target.tagName;
      return tag === "INPUT" || tag === "TEXTAREA" || target.isContentEditable === true;
    }
    function onKeyDown(e) {
      if (e.ctrlKey || e.metaKey || e.altKey) return;
      if (isTypingTarget(e.target)) return;
      const code = e.code;
      if (code === "KeyV") {
        if (!e.repeat) toggleView();
        return;
      }
      if (code === "KeyE") {
        if (!e.repeat) startPress("key");
        e.preventDefault();
        return;
      }
      if (code === "Space") {
        if (!e.repeat) jump();
        e.preventDefault();
        return;
      }
      if (code === "KeyW" || code === "KeyA" || code === "KeyS" || code === "KeyD" ||
          code === "ArrowUp" || code === "ArrowDown" || code === "ArrowLeft" || code === "ArrowRight") {
        keys.add(code);
        e.preventDefault();
      }
    }
    function onKeyUp(e) {
      if (e.code === "KeyE") { endPress("key"); return; }
      keys.delete(e.code);
    }
    function onBlur() {
      keys.clear();
      resetJoy();
      look = null;
      endPress(null);
    }

    // Joystick ------------------------------------------------
    function resetJoy() {
      joy.x = 0; joy.y = 0; joy.pointerId = null;
      if (elements.joyKnob) elements.joyKnob.style.transform = "translate(0px, 0px)";
    }
    function updateJoy(e) {
      if (!elements.joy) return;
      const rect = elements.joy.getBoundingClientRect();
      const cx = rect.left + rect.width / 2;
      const cy = rect.top + rect.height / 2;
      const radius = Math.max(20, rect.width / 2 - 12);
      let dx = (e.clientX - cx) / radius;
      let dy = (e.clientY - cy) / radius;
      const len = Math.hypot(dx, dy);
      if (len > 1) { dx /= len; dy /= len; }
      joy.x = dx;
      joy.y = dy;
      if (elements.joyKnob) {
        elements.joyKnob.style.transform = "translate(" + (dx * radius * 0.72).toFixed(1) + "px, " + (dy * radius * 0.72).toFixed(1) + "px)";
      }
    }
    function bindJoy() {
      const el = elements.joy;
      if (!el) return;
      el.addEventListener("pointerdown", function (e) {
        if (e.button !== undefined && e.button !== 0) return;
        e.preventDefault();
        joy.pointerId = e.pointerId;
        if (el.setPointerCapture) { try { el.setPointerCapture(e.pointerId); } catch (err) { /* ignore */ } }
        updateJoy(e);
      });
      el.addEventListener("pointermove", function (e) {
        if (joy.pointerId !== e.pointerId) return;
        e.preventDefault();
        updateJoy(e);
      });
      ["pointerup", "pointercancel", "lostpointercapture"].forEach(function (ev) {
        el.addEventListener(ev, function (e) {
          if (joy.pointerId !== e.pointerId) return;
          resetJoy();
        });
      });
    }

    // Canvas look drag and tap --------------------------------
    function bindCanvas() {
      canvas.addEventListener("pointerdown", function (e) {
        if (e.pointerType === "mouse" && e.button !== 0) return;
        e.preventDefault();
        if (canvas.setPointerCapture) { try { canvas.setPointerCapture(e.pointerId); } catch (err) { /* ignore */ } }
        look = {
          id: e.pointerId, lastX: e.clientX, lastY: e.clientY,
          startX: e.clientX, startY: e.clientY, moved: false, t0: performance.now(),
        };
      });
      canvas.addEventListener("pointermove", function (e) {
        if (!look || look.id !== e.pointerId) return;
        const dx = e.clientX - look.lastX;
        const dy = e.clientY - look.lastY;
        look.lastX = e.clientX;
        look.lastY = e.clientY;
        if (!look.moved && Math.hypot(e.clientX - look.startX, e.clientY - look.startY) > 5) look.moved = true;
        if (look.moved) {
          camYaw += dx * 0.0044;
          camPitch = clamp(camPitch - dy * 0.0044, -1.0, 0.9);
        }
      });
      function finish(e) {
        if (!look || look.id !== e.pointerId) return;
        const wasTap = !look.moved && performance.now() - look.t0 < 420;
        look = null;
        if (wasTap && e.type === "pointerup") tapInteract();
      }
      canvas.addEventListener("pointerup", finish);
      canvas.addEventListener("pointercancel", finish);
      canvas.addEventListener("contextmenu", function (e) { e.preventDefault(); });
    }

    function bindAction() {
      const btn = elements.action;
      if (btn) {
        btn.addEventListener("pointerdown", function (e) {
          if (e.button !== undefined && e.button !== 0) return;
          e.preventDefault();
          if (btn.setPointerCapture) { try { btn.setPointerCapture(e.pointerId); } catch (err) { /* ignore */ } }
          startPress("button");
        });
        ["pointerup", "pointercancel", "lostpointercapture"].forEach(function (ev) {
          btn.addEventListener(ev, function () { endPress("button"); });
        });
        btn.addEventListener("contextmenu", function (e) { e.preventDefault(); });
      }
      if (elements.viewBtn) {
        elements.viewBtn.addEventListener("click", function () {
          toggleView();
          if (elements.viewBtn.blur) elements.viewBtn.blur();
        });
      }
      if (elements.jumpBtn) {
        elements.jumpBtn.addEventListener("pointerdown", function (e) {
          if (e.button !== undefined && e.button !== 0) return;
          e.preventDefault();
          jump();
        });
        elements.jumpBtn.addEventListener("click", function () {
          jump();
          if (elements.jumpBtn.blur) elements.jumpBtn.blur();
        });
        elements.jumpBtn.addEventListener("contextmenu", function (e) { e.preventDefault(); });
      }
    }

    // ------------------------------------------------------------------
    // Rendering
    // ------------------------------------------------------------------
    function toCanvasPoint(basis, p, w, h, focal) {
      const v = toView(basis, p);
      if (v.z <= NEAR) return null;
      return projectView(v, w, h, focal);
    }

    function fillWorldPoly(basis, points, fill, stroke, lineWidth) {
      const w = lastSize.w;
      const h = lastSize.h;
      const focal = lastFocal;
      const viewPts = points.map(function (p) { return toView(basis, p); });
      const clipped = clipNear(viewPts);
      if (clipped.length < 3) return;
      ctx.beginPath();
      for (let i = 0; i < clipped.length; i++) {
        const pp = projectView(clipped[i], w, h, focal);
        if (i === 0) ctx.moveTo(pp.x, pp.y);
        else ctx.lineTo(pp.x, pp.y);
      }
      ctx.closePath();
      ctx.fillStyle = fill;
      ctx.fill();
      if (stroke) {
        ctx.strokeStyle = stroke;
        ctx.lineWidth = lineWidth || 1;
        ctx.stroke();
      }
    }

    function drawLine3D(basis, a, b, color, width) {
      const w = lastSize.w;
      const h = lastSize.h;
      const focal = lastFocal;
      let va = toView(basis, a);
      let vb = toView(basis, b);
      if (va.z < NEAR && vb.z < NEAR) return;
      if (va.z < NEAR) {
        const t = (NEAR - va.z) / (vb.z - va.z);
        va = { x: va.x + (vb.x - va.x) * t, y: va.y + (vb.y - va.y) * t, z: NEAR };
      }
      if (vb.z < NEAR) {
        const t = (NEAR - vb.z) / (va.z - vb.z);
        vb = { x: vb.x + (va.x - vb.x) * t, y: vb.y + (va.y - vb.y) * t, z: NEAR };
      }
      const pa = projectView(va, w, h, focal);
      const pb = projectView(vb, w, h, focal);
      ctx.strokeStyle = color;
      ctx.lineWidth = width;
      ctx.beginPath();
      ctx.moveTo(pa.x, pa.y);
      ctx.lineTo(pb.x, pb.y);
      ctx.stroke();
    }

    function roundRectPath(x, y, w, h, r) {
      const rr = Math.min(r, w / 2, h / 2);
      ctx.beginPath();
      ctx.moveTo(x + rr, y);
      ctx.lineTo(x + w - rr, y);
      ctx.quadraticCurveTo(x + w, y, x + w, y + rr);
      ctx.lineTo(x + w, y + h - rr);
      ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h);
      ctx.lineTo(x + rr, y + h);
      ctx.quadraticCurveTo(x, y + h, x, y + h - rr);
      ctx.lineTo(x, y + rr);
      ctx.quadraticCurveTo(x, y, x + rr, y);
      ctx.closePath();
    }

    function measureLabelSafeTop() {
      if (!lastPortrait) return 0;
      const doc = root.document;
      if (!doc || !doc.querySelectorAll) return 0;
      const key = lastSize.w + "x" + lastSize.h + ":" + (doc.body ? doc.body.className : "");
      const now = root.performance && root.performance.now ? root.performance.now() : Date.now();
      if (key === labelSafeKey && now - labelSafeAt < 300) return labelSafeTop;
      labelSafeKey = key;
      labelSafeAt = now;
      let top = 0;
      const nodes = doc.querySelectorAll(".status-panel, .objective-panel, .bag-panel");
      for (let i = 0; i < nodes.length; i++) {
        const node = nodes[i];
        const rect = node && node.getBoundingClientRect ? node.getBoundingClientRect() : null;
        if (rect && rect.width > 0 && rect.height > 0 && rect.top < lastSize.h * 0.45) {
          top = Math.max(top, rect.bottom);
        }
      }
      labelSafeTop = top;
      return top;
    }

    function drawPillLabel(basis, pos, text, color, opts) {
      opts = opts || {};
      const pp = toCanvasPoint(basis, pos, lastSize.w, lastSize.h, lastFocal);
      if (!pp) return;
      if (lastPortrait) {
        if (pp.x < 0 || pp.x > lastSize.w) return;
      } else if (pp.x < -140 || pp.x > lastSize.w + 140 || pp.y < -60 || pp.y > lastSize.h + 60) {
        return;
      }
      const fontSize = opts.size || 13;
      ctx.font = "700 " + fontSize + "px " + FONT;
      const textW = ctx.measureText(text).width;
      const padX = 9;
      const dot = opts.dot === false ? 0 : 14;
      const boxW = textW + padX * 2 + dot;
      const boxH = fontSize + 10;
      let px = pp.x;
      let py = pp.y;
      if (lastPortrait) {
        // Keep portrait labels inside the screen and below the top HUD cards.
        const placed = fitPortraitLabel(px, py, boxW, boxH, lastSize.w, measureLabelSafeTop(), portraitLabelRects);
        px = placed.x;
        py = placed.y;
        portraitLabelRects.push(placed.rect);
      }
      const x = px - boxW / 2;
      const y = py - boxH / 2;
      const border = opts.border || hexWithAlpha(color, opts.dim ? 0.4 : 0.8);
      ctx.save();
      if (opts.glow) {
        ctx.shadowColor = border;
        ctx.shadowBlur = 14;
      }
      roundRectPath(x, y, boxW, boxH, 8);
      ctx.fillStyle = opts.bg || "rgba(12,18,26,0.82)";
      ctx.fill();
      ctx.shadowBlur = 0;
      ctx.strokeStyle = border;
      ctx.lineWidth = opts.guide ? 2 : 1;
      ctx.stroke();
      ctx.restore();
      if (dot) {
        ctx.beginPath();
        ctx.arc(x + padX + 1, py, 4, 0, Math.PI * 2);
        ctx.fillStyle = opts.dim ? hexWithAlpha(color, 0.45) : color;
        ctx.fill();
      }
      ctx.font = "700 " + fontSize + "px " + FONT;
      ctx.textBaseline = "middle";
      ctx.textAlign = "left";
      ctx.fillStyle = opts.textColor || (opts.dim ? "#b2a89a" : "#f4eee4");
      ctx.fillText(text, x + padX + dot, py + 0.5);
    }

    function drawGlow(basis, worldPos, color, radiusWorld, alpha) {
      const pp = toCanvasPoint(basis, worldPos, lastSize.w, lastSize.h, lastFocal);
      if (!pp) return;
      if (pp.x < -120 || pp.x > lastSize.w + 120 || pp.y < -120 || pp.y > lastSize.h + 120) return;
      const v = toView(basis, worldPos);
      const radius = clamp((radiusWorld / v.z) * lastFocal, 8, 160);
      const g = ctx.createRadialGradient(pp.x, pp.y, 0, pp.x, pp.y, radius);
      g.addColorStop(0, hexWithAlpha(color, alpha));
      g.addColorStop(1, hexWithAlpha(color, 0));
      ctx.fillStyle = g;
      ctx.fillRect(pp.x - radius, pp.y - radius, radius * 2, radius * 2);
    }

    function drawGroundRing(basis, cx, cz, radius, color, alpha, reduced) {
      ctx.save();
      ctx.strokeStyle = hexWithAlpha(color, clamp(alpha, 0, 1));
      ctx.lineWidth = 3;
      if (!reduced) {
        ctx.shadowColor = color;
        ctx.shadowBlur = 12;
      }
      ctx.beginPath();
      let started = false;
      for (let i = 0; i <= 28; i++) {
        const a = (i / 28) * Math.PI * 2;
        const p = toCanvasPoint(basis, { x: cx + Math.cos(a) * radius, y: 0.12, z: cz + Math.sin(a) * radius }, lastSize.w, lastSize.h, lastFocal);
        if (!p) { started = false; continue; }
        if (started) ctx.lineTo(p.x, p.y);
        else { ctx.moveTo(p.x, p.y); started = true; }
      }
      ctx.stroke();
      ctx.restore();
    }

    function drawWorldBase(basis, state) {
      const b = layout.bounds;
      const wallRgb = parseColor(layout.wall);
      const accent = layout.accent;
      // Ceiling
      fillWorldPoly(basis, [
        { x: b.minX, y: b.height, z: b.minZ }, { x: b.maxX, y: b.height, z: b.minZ },
        { x: b.maxX, y: b.height, z: b.maxZ }, { x: b.minX, y: b.height, z: b.maxZ },
      ], shade(wallRgb, 0.42));
      // Walls
      const back = shade(wallRgb, 0.86);
      const side = shade(wallRgb, 0.7);
      const front = shade(wallRgb, 0.6);
      fillWorldPoly(basis, [
        { x: b.minX, y: 0, z: b.minZ }, { x: b.maxX, y: 0, z: b.minZ },
        { x: b.maxX, y: b.height, z: b.minZ }, { x: b.minX, y: b.height, z: b.minZ },
      ], back);
      fillWorldPoly(basis, [
        { x: b.minX, y: 0, z: b.minZ }, { x: b.minX, y: 0, z: b.maxZ },
        { x: b.minX, y: b.height, z: b.maxZ }, { x: b.minX, y: b.height, z: b.minZ },
      ], side);
      fillWorldPoly(basis, [
        { x: b.maxX, y: 0, z: b.maxZ }, { x: b.maxX, y: 0, z: b.minZ },
        { x: b.maxX, y: b.height, z: b.minZ }, { x: b.maxX, y: b.height, z: b.maxZ },
      ], side);
      fillWorldPoly(basis, [
        { x: b.maxX, y: 0, z: b.maxZ }, { x: b.minX, y: 0, z: b.maxZ },
        { x: b.minX, y: b.height, z: b.maxZ }, { x: b.maxX, y: b.height, z: b.maxZ },
      ], front);
      // Accent trim along the wall top
      const trim = hexWithAlpha(accent, 0.32);
      const ty = b.height - 0.35;
      drawLine3D(basis, { x: b.minX, y: ty, z: b.minZ }, { x: b.maxX, y: ty, z: b.minZ }, trim, 2);
      drawLine3D(basis, { x: b.minX, y: ty, z: b.minZ }, { x: b.minX, y: ty, z: b.maxZ }, trim, 2);
      drawLine3D(basis, { x: b.maxX, y: ty, z: b.minZ }, { x: b.maxX, y: ty, z: b.maxZ }, trim, 2);
      drawLine3D(basis, { x: b.minX, y: ty, z: b.maxZ }, { x: b.maxX, y: ty, z: b.maxZ }, trim, 2);
      // Floor
      const floorRgb = layout.isMine ? shade(wallRgb, 1.32) : [58, 68, 82];
      fillWorldPoly(basis, [
        { x: b.minX, y: 0, z: b.minZ }, { x: b.maxX, y: 0, z: b.minZ },
        { x: b.maxX, y: 0, z: b.maxZ }, { x: b.minX, y: 0, z: b.maxZ },
      ], shade(floorRgb, 1));
      // Floor grid for speed and depth cues
      const gridColor = "rgba(255,255,255,0.055)";
      const step = 2.8;
      for (let x = Math.ceil(b.minX / step) * step; x <= b.maxX; x += step) {
        drawLine3D(basis, { x: x, y: 0.01, z: b.minZ }, { x: x, y: 0.01, z: b.maxZ }, gridColor, 1);
      }
      for (let z = Math.ceil(b.minZ / step) * step; z <= b.maxZ; z += step) {
        drawLine3D(basis, { x: b.minX, y: 0.01, z: z }, { x: b.maxX, y: 0.01, z: z }, gridColor, 1);
      }
      if (layout.isMine) {
        if (layout.entryPath) {
          drawLine3D(basis, { x: layout.entryPath.x, y: 0.03, z: layout.entryPath.z0 }, { x: layout.entryPath.x, y: 0.03, z: layout.entryPath.z1 }, hexWithAlpha(accent, 0.5), 2);
        }
        for (const edge of layout.pathEdges || []) {
          drawLine3D(basis, { x: edge.x, y: 0.03, z: edge.z0 }, { x: edge.x, y: 0.03, z: edge.z1 }, hexWithAlpha(accent, 0.32), 2);
        }
        if (layout.chestPath) {
          drawLine3D(basis, { x: layout.chestPath.x0, y: 0.035, z: layout.chestPath.z }, { x: layout.chestPath.x1, y: 0.035, z: layout.chestPath.z }, hexWithAlpha(accent, 0.62), 3);
        }
      }
      // Floor light pool around player
      if (state && !(state.Settings && state.Settings.EffectsReduced)) {
        const pp = toCanvasPoint(basis, { x: player.x, y: 0.02, z: player.z }, lastSize.w, lastSize.h, lastFocal);
        if (pp) {
          const v = toView(basis, { x: player.x, y: 0, z: player.z });
          const r = clamp((3.4 / Math.max(0.6, v.z)) * lastFocal, 40, 260);
          const g = ctx.createRadialGradient(pp.x, pp.y, 0, pp.x, pp.y, r);
          g.addColorStop(0, hexWithAlpha(layout.lamp, 0.16));
          g.addColorStop(1, hexWithAlpha(layout.lamp, 0));
          ctx.save();
          ctx.globalCompositeOperation = "lighter";
          ctx.fillStyle = g;
          ctx.fillRect(pp.x - r, pp.y - r * 0.6, r * 2, r * 1.2);
          ctx.restore();
        }
      }
    }

    // Add an oriented box. yaw rotates local +x=right(yaw), +z=forward(yaw).
    function addBox(faces, box, color, boxOpts) {
      boxOpts = boxOpts || {};
      const yaw = box.yaw || 0;
      const rv = right(yaw);
      const fv = forward(yaw, 0);
      const hx = box.sx / 2;
      const hy = box.sy / 2;
      const hz = box.sz / 2;
      const cx = box.x;
      const cy = box.y;
      const cz = box.z;
      const basis = lastBasis;
      const camPos = { x: basis.x, y: basis.y, z: basis.z };
      function corner(sx, sy, sz) {
        return {
          x: cx + rv.x * (sx * hx) + fv.x * (sz * hz),
          y: cy + sy * hy,
          z: cz + rv.z * (sx * hx) + fv.z * (sz * hz),
        };
      }
      const defs = [
        { n: { x: 0, y: 1, z: 0 }, pts: [corner(-1, 1, -1), corner(1, 1, -1), corner(1, 1, 1), corner(-1, 1, 1)], f: 1.14 },
        { n: { x: 0, y: -1, z: 0 }, pts: [corner(-1, -1, 1), corner(1, -1, 1), corner(1, -1, -1), corner(-1, -1, -1)], f: 0.42 },
        { n: { x: rv.x, y: 0, z: rv.z }, pts: [corner(1, -1, -1), corner(1, 1, -1), corner(1, 1, 1), corner(1, -1, 1)], f: 0.82 },
        { n: { x: -rv.x, y: 0, z: -rv.z }, pts: [corner(-1, -1, 1), corner(-1, 1, 1), corner(-1, 1, -1), corner(-1, -1, -1)], f: 0.64 },
        { n: { x: fv.x, y: 0, z: fv.z }, pts: [corner(-1, -1, 1), corner(-1, 1, 1), corner(1, 1, 1), corner(1, -1, 1)], f: 0.92 },
        { n: { x: -fv.x, y: 0, z: -fv.z }, pts: [corner(1, -1, -1), corner(1, 1, -1), corner(-1, 1, -1), corner(-1, -1, -1)], f: 0.72 },
      ];
      const boost = boxOpts.boost || 1;
      for (const def of defs) {
        const p0 = def.pts[0];
        const fx = (def.pts[0].x + def.pts[1].x + def.pts[2].x + def.pts[3].x) / 4;
        const fy = (def.pts[0].y + def.pts[1].y + def.pts[2].y + def.pts[3].y) / 4;
        const fz = (def.pts[0].z + def.pts[1].z + def.pts[2].z + def.pts[3].z) / 4;
        const towardCam = (camPos.x - fx) * def.n.x + (camPos.y - fy) * def.n.y + (camPos.z - fz) * def.n.z;
        if (towardCam <= 0) continue;
        const viewPts = def.pts.map(function (p) { return toView(basis, p); });
        if (viewPts[0].z < NEAR && viewPts[1].z < NEAR && viewPts[2].z < NEAR && viewPts[3].z < NEAR) continue;
        const clipped = clipNear(viewPts);
        if (clipped.length < 3) continue;
        let avgZ = 0;
        for (const v of viewPts) avgZ += v.z;
        avgZ /= 4;
        const pts = clipped.map(function (v) { return projectView(v, lastSize.w, lastSize.h, lastFocal); });
        faces.push({
          z: avgZ,
          pts: pts,
          fill: shade(color, def.f * boost),
          stroke: boxOpts.stroke || "rgba(8,10,14,0.32)",
          opaque: boxOpts.opaque !== false,
          alpha: boxOpts.alpha != null ? boxOpts.alpha : 1,
        });
      }
    }

    function addPathBoxes(faces) {
      if (!layout.paths) return;
      for (const path of layout.paths) {
        addBox(faces, { x: path.x, y: 0.036, z: path.z, sx: path.sx, sy: 0.045, sz: path.sz }, path.color, {
          boost: 1.0,
          stroke: "rgba(8,10,14,0.18)",
        });
      }
    }

    function addVendorStall(faces, pad) {
      const style = STALL_STYLE[pad.key] || STALL_STYLE.sell;
      const bx = pad.x;
      const bz = pad.z;
      function b(dx, dy, dz, sx, sy, sz, color, extra) {
        addBox(faces, { x: bx + dx, y: dy, z: bz + dz, sx: sx, sy: sy, sz: sz }, color, extra);
      }
      // Counter, back panel, posts and colored awning.
      b(0, 0.75, 0.85, 3.6, 1.2, 0.9, style.wood);
      b(0, 1.42, 0.85, 3.9, 0.22, 1.15, style.top);
      b(0, 0.95, 1.31, 2.6, 0.14, 0.06, pad.color, { boost: 1.25 });
      b(0, 2.3, -1.45, 3.4, 3.4, 0.18, style.wood, { boost: 0.8 });
      b(-1.75, 2.7, -0.85, 0.22, 3.5, 0.22, style.wood, { boost: 0.85 });
      b(1.75, 2.7, -0.85, 0.22, 3.5, 0.22, style.wood, { boost: 0.85 });
      b(0, 4.08, -0.25, 4.1, 0.25, 2.5, pad.color, { boost: 1.05 });
      b(0, 3.9, 0.98, 4.1, 0.28, 0.14, pad.color, { boost: 0.82 });
      // Vendor silhouette behind the counter.
      b(0, 1.82, -0.85, 0.86, 1.18, 0.56, "#35414d");
      b(0, 2.78, -0.85, 0.68, 0.68, 0.62, "#e1b891");
      b(0, 1.84, -0.55, 0.58, 0.78, 0.08, pad.color, { boost: 1.1 });
      b(-0.56, 1.85, -0.8, 0.24, 0.95, 0.3, "#e1b891");
      b(0.56, 1.85, -0.8, 0.24, 0.95, 0.3, "#e1b891");
      b(0, 3.26, -0.85, 0.82, 0.18, 0.74, pad.color);
      // Hanging lantern under the awning.
      b(1.55, 3.42, 1.04, 0.22, 0.38, 0.22, pad.color, { boost: 1.5, stroke: "rgba(255,255,255,0.4)" });
      // Station-specific display props on the counter.
      if (pad.key === "sell") {
        b(-0.85, 1.74, 0.85, 0.62, 0.42, 0.46, "#424a56", { boost: 1.05 });
        b(0.45, 1.68, 0.82, 0.22, 0.28, 0.22, "#ffcd64");
        b(0.76, 1.68, 0.86, 0.22, 0.28, 0.22, "#ffcd64");
        b(1.05, 1.68, 0.78, 0.22, 0.28, 0.22, "#ffe699");
        b(2.05, 0.62, 1.25, 0.8, 0.9, 0.8, "#6e5036", { boost: 0.9 });
      } else if (pad.key === "pickaxe") {
        b(-0.8, 1.92, 0.82, 0.12, 0.8, 0.12, "#7a522f");
        b(-0.8, 2.3, 0.82, 0.72, 0.16, 0.2, "#c3cedb", { boost: 1.15 });
        b(0.7, 1.84, 0.84, 0.1, 0.64, 0.1, "#7a522f");
        b(0.7, 2.14, 0.84, 0.55, 0.14, 0.18, "#ffcd64", { boost: 1.2 });
      } else if (pad.key === "bag") {
        b(-0.8, 1.82, 0.85, 0.56, 0.62, 0.46, "#345684");
        b(-0.8, 2.04, 0.6, 0.52, 0.22, 0.08, "#527cb4");
        b(-0.8, 1.95, 0.55, 0.14, 0.14, 0.06, "#9cd2ff", { boost: 1.35 });
        b(0.7, 1.74, 0.88, 0.42, 0.46, 0.4, "#5c4834");
        b(0.7, 1.9, 0.66, 0.12, 0.12, 0.06, "#9cd2ff", { boost: 1.35 });
      } else if (pad.key === "rebirth") {
        b(0, 1.64, 0.85, 0.72, 0.24, 0.58, "#382c4c");
        b(0, 2.02, 0.85, 0.5, 0.5, 0.5, pad.color, { boost: 1.4, stroke: "rgba(255,255,255,0.4)" });
        b(0, 2.52, 0.85, 0.24, 0.24, 0.24, "#f0d4ff", { boost: 1.35 });
      }
    }

    function addGateArch(faces, gate) {
      const pillarColor = "#3b4758";
      for (const sx of [-1, 1]) {
        addBox(faces, { x: gate.x + sx * gate.span, y: gate.height / 2, z: gate.z, sx: 0.28, sy: gate.height, sz: 0.32 }, pillarColor, { boost: 1.18 });
        addBox(faces, { x: gate.x + sx * gate.span, y: gate.height / 2 + 0.1, z: gate.z + 0.16, sx: 0.08, sy: gate.height - 0.5, sz: 0.06 }, gate.color, { boost: 1.35 });
      }
      addBox(faces, { x: gate.x, y: gate.height + 0.12, z: gate.z, sx: gate.span * 2 + 0.56, sy: 0.24, sz: 0.4 }, pillarColor, { boost: 1.1 });
      addBox(faces, { x: gate.x, y: gate.height + 0.28, z: gate.z, sx: gate.span * 1.9, sy: 0.08, sz: 0.46 }, gate.color, { boost: 1.35 });
      addBox(faces, { x: gate.x, y: gate.height + 0.52, z: gate.z, sx: 0.42, sy: 0.3, sz: 0.42 }, gate.color, { boost: 1.55, stroke: "rgba(255,255,255,0.4)" });
    }

    function addLobbyStructures(faces) {
      if (layout.isMine) return;
      for (const gate of layout.gates || []) addGateArch(faces, gate);
      for (const stall of layout.stalls || []) addVendorStall(faces, stall);
    }

    function addArchitectureBoxes(faces) {
      if (!layout.isMine) return;
      for (const rib of layout.ribs || []) {
        addBox(faces, { x: rib.x, y: layout.bounds.height / 2 - 0.1, z: rib.z, sx: 0.32, sy: layout.bounds.height - 0.2, sz: 0.55 }, layout.wall, { boost: 1.2 });
      }
      for (const lamp of layout.lamps || []) {
        addBox(faces, { x: lamp.x + (lamp.x < 0 ? 0.12 : -0.12), y: lamp.y, z: lamp.z, sx: 0.24, sy: 0.14, sz: 1.15 }, layout.lamp, { boost: 1.35, stroke: "rgba(255,255,255,0.2)" });
      }
    }

    function addPadBoxes(faces, state) {
      for (const pad of layout.pads) {
        addBox(faces, { x: pad.x, y: 0.07, z: pad.z, sx: PAD_HALF * 2, sy: 0.14, sz: PAD_HALF * 2 }, pad.color);
        addBox(faces, { x: pad.x, y: 0.17, z: pad.z, sx: PAD_HALF * 1.35, sy: 0.06, sz: PAD_HALF * 1.35 }, pad.color, { boost: 1.28 });
        // Corner posts make pads readable from a distance.
        const c = PAD_HALF - 0.2;
        for (const sx of [-1, 1]) {
          for (const sz of [-1, 1]) {
            addBox(faces, { x: pad.x + sx * c, y: 0.36, z: pad.z + sz * c, sx: 0.16, sy: 0.5, sz: 0.16 }, pad.color, { boost: 0.9 });
          }
        }
      }
    }

    function addOreAndChestBoxes(faces, blocks, state, now) {
      if (!layout.isMine) return;
      const pulse = 0.5 + 0.5 * Math.sin(now / 180);
      for (const b of blocks) {
        const pos = orePos(layout, b.row, b.col);
        const ore = config.oreById(b.oreId);
        const color = ore ? ore.Color : "#69707a";
        // Pedestal
        addBox(faces, { x: pos.x, y: 0.05, z: pos.z, sx: 1.75, sy: 0.1, sz: 1.75 }, color, { boost: 0.55 });
        if (!b.alive) continue;
        const isNear = nearest && nearest.kind === "ore" && nearest.index === b.index;
        addBox(faces, { x: pos.x, y: pos.y, z: pos.z, sx: ORE_HEIGHT, sy: ORE_HEIGHT, sz: ORE_HEIGHT }, color, {
          boost: isNear ? 1.12 + pulse * 0.16 : 1,
          stroke: ore && ore.Material === "Neon" ? "rgba(255,255,255,0.35)" : "rgba(8,10,14,0.35)",
        });
      }
      if (layout.chest) {
        const found = !!(state && state.FoundTreasures && state.FoundTreasures[layout.key]);
        const ch = layout.chest;
        const baseColor = found ? "#5c564e" : "#8a5a2b";
        const trimColor = found ? "#8e8678" : "#e0b24a";
        addBox(faces, { x: ch.x, y: 0.45, z: ch.z, sx: 1.2, sy: 0.8, sz: 0.86 }, baseColor);
        addBox(faces, { x: ch.x, y: 0.9 + (found ? 0.08 : 0), z: ch.z, sx: 1.26, sy: 0.24, sz: 0.92 }, trimColor, { yaw: found ? 0.0 : 0 });
        addBox(faces, { x: ch.x, y: 0.5, z: ch.z, sx: 1.24, sy: 0.14, sz: 0.9 }, trimColor, { boost: 0.92 });
      }
    }

    function addPlayerBoxes(faces, now) {
      if (mode !== "third" || !layout) return;
      const cam = cameraFor(mode, player, camYaw, camPitch, layout.bounds);
      const alpha = avatarAlphaFor(mode, cam, player);
      if (alpha <= 0.01) return;
      const yaw = player.yaw;
      const rv = right(yaw);
      const fv = forward(yaw, 0);
      function local(lx, ly, lz) {
        return {
          x: player.x + rv.x * lx + fv.x * lz,
          y: (player.y || 0) + ly,
          z: player.z + rv.z * lx + fv.z * lz,
        };
      }
      function part(lx, ly, lz, sx, sy, sz, color, extra) {
        const w = local(lx, ly, lz);
        const boxOpts = Object.assign({}, extra || {}, { alpha: alpha });
        addBox(faces, { x: w.x, y: w.y, z: w.z, sx: sx, sy: sy, sz: sz, yaw: yaw }, color, boxOpts);
      }
      const move = player.moving ? 1 : 0;
      const phase = player.walkPhase || 0;
      const stride = Math.sin(phase) * 0.3 * move;
      const bob = move ? Math.abs(Math.sin(phase)) * 0.05 : Math.sin(now / 700) * 0.014;
      const attack = now < player.swingUntil ? clamp((player.swingUntil - now) / (player.swingMs || SWING_MS), 0, 1) : 0;
      const swingLift = Math.sin(attack * Math.PI) * 0.22;
      const skin = "#f2c14e";
      const shirt = "#3b6fc7";
      const pants = "#2c3442";
      const helmet = "#ffb52e";
      // Legs stay on the floor; arms and torso bob slightly.
      part(-0.2, 0.38, stride * 0.34, 0.34, 0.76, 0.36, pants);
      part(0.2, 0.38, -stride * 0.34, 0.34, 0.76, 0.36, pants);
      part(0, 1.12 + bob, 0, 0.72, 0.72, 0.44, shirt);
      part(0, 0.86 + bob, 0, 0.75, 0.13, 0.47, "#202733");
      const rightArmZ = attack * 0.3 + stride * 0.28;
      const rightArmY = 1.14 + bob + swingLift;
      part(-0.5, 1.14 + bob, -stride * 0.28, 0.26, 0.72, 0.3, skin);
      part(0.5, rightArmY, rightArmZ, 0.26, 0.72, 0.3, skin);
      part(0, 1.72 + bob, 0, 0.46, 0.46, 0.46, skin);
      part(0, 1.99 + bob, 0, 0.54, 0.16, 0.54, helmet);
      part(0, 1.99 + bob, 0.29, 0.16, 0.11, 0.06, "#fff2b0");
      // Pickaxe in the right hand.
      const pickZ = 0.24 + attack * 0.28;
      part(0.8, 1.16 + bob + swingLift, pickZ, 0.09, 0.96, 0.09, "#8a5a2b");
      part(0.8, 1.6 + bob + swingLift, pickZ, 0.7, 0.16, 0.14, "#9fd8ff");
    }

    function renderFaces(faces) {
      faces.sort(function (a, b) { return b.z - a.z; });
      for (const face of faces) {
        ctx.globalAlpha = face.alpha != null ? face.alpha : 1;
        ctx.beginPath();
        const pts = face.pts;
        ctx.moveTo(pts[0].x, pts[0].y);
        for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i].x, pts[i].y);
        ctx.closePath();
        ctx.fillStyle = face.fill;
        ctx.fill();
        ctx.strokeStyle = face.stroke;
        ctx.lineWidth = 1;
        ctx.stroke();
      }
      ctx.globalAlpha = 1;
    }

    function beamAnchor(state, blocks) {
      const target = state && state.Quest ? state.Quest.Target : null;
      if (!target) return null;
      if (!layout.isMine) {
        const padKey = guidePadKey(target);
        if (!padKey) return null;
        const pad = layout.pads.find(function (p) { return p.key === padKey; });
        return pad ? { x: pad.x, z: pad.z, guideKey: padKey } : null;
      }
      if (target === "MineBeacon") {
        const idx = nearestAliveOreIndex(layout, blocks, player.x, player.z);
        if (idx < 0) return null;
        const pick = blocks.find(function (b) { return b.index === idx; });
        if (!pick) return null;
        const pos = orePos(layout, pick.row, pick.col);
        return { x: pos.x, z: pos.z, guideKey: null, oreIndex: idx };
      }
      const exit = layout.pads.find(function (p) { return p.key === "exit"; });
      return exit ? { x: exit.x, z: exit.z, guideKey: null, exit: true } : null;
    }

    function drawBeam(basis, anchor, now, reduced) {
      if (!anchor) return;
      const w = lastSize.w;
      const h = lastSize.h;
      const focal = lastFocal;
      const r = basis.r;
      const half = 0.5;
      const topY = layout.bounds.height + 0.4;
      const cornersW = [
        { x: anchor.x - r.x * half, y: 0.08, z: anchor.z - r.z * half },
        { x: anchor.x + r.x * half, y: 0.08, z: anchor.z + r.z * half },
        { x: anchor.x + r.x * half, y: topY, z: anchor.z + r.z * half },
        { x: anchor.x - r.x * half, y: topY, z: anchor.z - r.z * half },
      ];
      const viewPts = cornersW.map(function (p) { return toView(basis, p); });
      const clipped = clipNear(viewPts);
      if (clipped.length < 3) return;
      const pts = clipped.map(function (v) { return projectView(v, w, h, focal); });
      let minY = Infinity;
      let maxY = -Infinity;
      for (const p of pts) { minY = Math.min(minY, p.y); maxY = Math.max(maxY, p.y); }
      const base = toCanvasPoint(basis, { x: anchor.x, y: 0.08, z: anchor.z }, w, h, focal);
      if (!base) return;
      const pulse = reduced ? 0 : Math.sin(now / 280) * 0.06;
      const alpha = (reduced ? 0.18 : 0.34) + pulse;
      const g = ctx.createLinearGradient(0, maxY, 0, minY);
      g.addColorStop(0, hexWithAlpha(GUIDE_COLOR, Math.max(0.05, alpha)));
      g.addColorStop(0.65, hexWithAlpha(GUIDE_COLOR, Math.max(0.03, alpha * 0.5)));
      g.addColorStop(1, hexWithAlpha(GUIDE_COLOR, 0.01));
      ctx.save();
      ctx.fillStyle = g;
      ctx.beginPath();
      ctx.moveTo(pts[0].x, pts[0].y);
      for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i].x, pts[i].y);
      ctx.closePath();
      ctx.fill();
      ctx.restore();
      // Ground glow at the beam base.
      addScreenGlow(base.x, base.y, clamp((1.5 / Math.max(0.5, toView(basis, { x: anchor.x, y: 0.08, z: anchor.z }).z)) * focal, 16, 150), GUIDE_COLOR, reduced ? 0.16 : 0.32);
    }

    function addScreenGlow(x, y, radius, color, alpha) {
      const g = ctx.createRadialGradient(x, y, 0, x, y, radius);
      g.addColorStop(0, hexWithAlpha(color, alpha));
      g.addColorStop(1, hexWithAlpha(color, 0));
      ctx.save();
      ctx.globalCompositeOperation = "lighter";
      ctx.fillStyle = g;
      ctx.fillRect(x - radius, y - radius, radius * 2, radius * 2);
      ctx.restore();
    }

    function drawOverlay(basis, state, blocks, now, anchor) {
      const w = lastSize.w;
      const h = lastSize.h;
      const focal = lastFocal;
      portraitLabelRects = [];
      const reduced = !!(state && state.Settings && state.Settings.EffectsReduced);
      const nowSec = Date.now() / 1000;
      const guideOreIdx = layout.isMine && anchor && anchor.oreIndex != null ? anchor.oreIndex : -1;
      let guideOre = null;
      if (guideOreIdx >= 0 && blocks) {
        guideOre = blocks.find(function (b) { return b.index === guideOreIdx; }) || null;
        if (guideOre && !guideOre.alive) guideOre = null;
      }
      const guideOrePos = guideOre ? orePos(layout, guideOre.row, guideOre.col) : null;

      // Wall lamp and neon ore glows.
      ctx.save();
      ctx.globalCompositeOperation = "lighter";
      for (const lamp of layout.lamps) {
        drawGlow(basis, lamp, lamp.color || layout.lamp, lamp.radius || 2.6, reduced ? 0.22 : 0.42);
      }
      if (layout.isMine && blocks && !reduced) {
        for (const b of blocks) {
          if (!b.alive) continue;
          const ore = config.oreById(b.oreId);
          if (!ore || ore.Material !== "Neon") continue;
          const pos = orePos(layout, b.row, b.col);
          drawGlow(basis, { x: pos.x, y: pos.y, z: pos.z }, ore.Color, 1.9, 0.26);
        }
      }
      if (guideOrePos && !reduced) {
        const gp = 0.5 + 0.5 * Math.sin(now / 200);
        drawGlow(basis, { x: guideOrePos.x, y: guideOrePos.y, z: guideOrePos.z }, GUIDE_COLOR, 2.6, 0.28 + gp * 0.14);
      }
      ctx.restore();

      // Lobby signs, then raised pad labels above stall roofs and gate arches.
      for (const sign of layout.signs || []) {
        drawPillLabel(basis, { x: sign.x, y: sign.y, z: sign.z }, sign.text, sign.color, {
          size: sign.size || 15, dot: false, glow: !reduced, bg: "rgba(10,17,25,0.9)",
        });
      }
      const rebirths = Math.max(0, Math.floor(Number(state && state.Rebirths) || 0));
      for (const pad of layout.pads) {
        const labelY = pad.labelY || 1.7;
        if (pad.key === "exit" && layout.isMine) {
          drawPillLabel(basis, { x: pad.x, y: labelY, z: pad.z }, pad.label, pad.color, { dot: true });
          continue;
        }
        const locked = !!(pad.required && rebirths < pad.required);
        const padLang = layout.lang === "en" ? "en" : "ko";
        const text = locked ? pad.label + (padLang === "en" ? " · Rebirth " + pad.required + "+" : " · 환생 " + pad.required + "회") : pad.label;
        const guide = anchor && anchor.guideKey === pad.key;
        drawPillLabel(basis, { x: pad.x, y: labelY, z: pad.z }, text, pad.color, {
          dim: locked, guide: guide, glow: guide,
          border: guide ? GUIDE_COLOR : undefined,
        });
      }

      // Guide target ore: pulsing ground ring and a short label.
      if (guideOrePos) {
        const pulse = reduced ? 0.7 : 0.82 + 0.18 * Math.sin(now / 220);
        drawGroundRing(basis, guideOrePos.x, guideOrePos.z, 1.15, GUIDE_COLOR, pulse, reduced);
        drawPillLabel(basis, { x: guideOrePos.x, y: 3.2, z: guideOrePos.z },
          layout.lang === "en" ? "Mine this" : "지금 캘 광물", GUIDE_COLOR,
          { guide: true, glow: !reduced, border: GUIDE_COLOR });
      }

      // Chest label.
      if (layout.chest) {
        const found = !!(state && state.FoundTreasures && state.FoundTreasures[layout.key]);
        drawPillLabel(basis, { x: layout.chest.x, y: 1.75, z: layout.chest.z },
          layout.chest.label + (found ? (layout.lang === "en" ? " · Opened" : " · 열림") : ""), found ? "#8e8678" : "#e0b24a",
          { dim: found, glow: !found && !reduced });
      }

      // Ore labels, HP bars and respawn countdowns.
      if (layout.isMine && blocks) {
        const nearestIndex = nearest && nearest.kind === "ore" ? nearest.index : -1;
        for (const b of blocks) {
          const pos = orePos(layout, b.row, b.col);
          const ore = config.oreById(b.oreId);
          const dist = Math.hypot(player.x - pos.x, player.z - pos.z);
          if (!b.alive) {
            const remain = respawnSeconds(b.respawnAt, nowSec);
            const pp = toCanvasPoint(basis, { x: pos.x, y: 0.65, z: pos.z }, w, h, focal);
            if (pp && (dist < 24 || nearestIndex === b.index)) {
              ctx.font = "700 12px " + FONT;
              ctx.textAlign = "center";
              ctx.textBaseline = "middle";
              const label = layout.lang === "en" ? remain + "s" : remain + "초";
              const tw = ctx.measureText(label).width;
              roundRectPath(pp.x - tw / 2 - 6, pp.y - 10, tw + 12, 20, 6);
              ctx.fillStyle = "rgba(10,14,20,0.72)";
              ctx.fill();
              ctx.fillStyle = "#b2a89a";
              ctx.fillText(label, pp.x, pp.y + 1);
            }
            continue;
          }
          const isNear = b.index === nearestIndex;
          if (!isNear && !b.damaged) continue;
          const anchorY = 2.3;
          const pp = toCanvasPoint(basis, { x: pos.x, y: anchorY, z: pos.z }, w, h, focal);
          if (!pp) continue;
          const v = toView(basis, { x: pos.x, y: anchorY, z: pos.z });
          const barW = clamp((1.55 / Math.max(0.8, v.z)) * focal, 34, 96);
          const barH = 7;
          const x0 = pp.x - barW / 2;
          const y0 = pp.y;
          roundRectPath(x0 - 2, y0 - 2, barW + 4, barH + 4, 4);
          ctx.fillStyle = "rgba(10,14,20,0.82)";
          ctx.fill();
          const ratio = clamp(b.health / b.maxHealth, 0, 1);
          ctx.strokeStyle = "rgba(255,255,255,0.28)";
          ctx.lineWidth = 1;
          roundRectPath(x0 - 2, y0 - 2, barW + 4, barH + 4, 4);
          ctx.stroke();
          if (ratio > 0) {
            roundRectPath(x0, y0, Math.max(2, barW * ratio), barH, 3);
            ctx.fillStyle = ratio > 0.6 ? "#5ce0a2" : (ratio > 0.3 ? "#ffc656" : "#ff6060");
            ctx.fill();
          }
          if (isNear) {
            const name = ore ? (language() === "en" ? (ore.NameEn || ore.Name) : ore.Name) : "";
            const textY = pp.y - 14;
            ctx.font = "700 13px " + FONT;
            const tw = ctx.measureText(name).width;
            roundRectPath(pp.x - tw / 2 - 8, textY - 11, tw + 16, 22, 7);
            ctx.fillStyle = "rgba(12,18,26,0.86)";
            ctx.fill();
            ctx.strokeStyle = hexWithAlpha(ore ? ore.Color : "#ffffff", 0.85);
            ctx.lineWidth = 1.5;
            ctx.stroke();
            ctx.fillStyle = "#f4eee4";
            ctx.textAlign = "center";
            ctx.textBaseline = "middle";
            ctx.fillText(name, pp.x, textY + 1);
            ctx.font = "700 11px " + FONT;
            ctx.fillStyle = "#ffe082";
            ctx.fillText(Math.max(0, b.health) + " / " + b.maxHealth, pp.x, y0 + barH + 12);
          }
        }
      }
    }

    function drawFirstPersonPickaxe(now) {
      if (mode !== "first" || !layout || !layout.isMine) return;
      const state = stateCache || {};
      const reduced = !!(state.Settings && state.Settings.EffectsReduced);
      const w = lastSize.w;
      const h = lastSize.h;
      const p = swingProgress(now, player.swingUntil, player.swingMs);
      const swing = p > 0 ? Math.sin(p * Math.PI) : 0;
      const scale = clamp(h / 760, 0.72, 1.45);
      const bob = player.moving ? Math.sin(now / 110) * 3 : Math.sin(now / 700) * 1.5;
      ctx.save();
      ctx.translate(w - 78 * scale - swing * 32 * scale, h + bob - 10 - swing * 46 * scale);
      ctx.rotate(-0.32 - swing * 0.55);
      ctx.scale(scale, scale);
      // Wooden handle
      ctx.fillStyle = "#7a4a24";
      roundRectPath(-9, -158, 18, 158, 7);
      ctx.fill();
      ctx.fillStyle = "#a86c39";
      roundRectPath(-5, -154, 6, 146, 3);
      ctx.fill();
      // Grip wraps
      ctx.fillStyle = "#3c2a1a";
      ctx.fillRect(-9, -34, 18, 10);
      ctx.fillRect(-9, -58, 18, 6);
      // Blocky steel head
      ctx.fillStyle = "#8f9aa8";
      roundRectPath(-64, -182, 128, 28, 10);
      ctx.fill();
      ctx.fillStyle = "#d4dde8";
      roundRectPath(-56, -178, 112, 11, 5);
      ctx.fill();
      ctx.fillStyle = "#5d6673";
      roundRectPath(-16, -186, 32, 38, 8);
      ctx.fill();
      // Pointed tips
      ctx.fillStyle = "#b8c4d2";
      ctx.beginPath();
      ctx.moveTo(-64, -182);
      ctx.lineTo(-84, -170);
      ctx.lineTo(-64, -154);
      ctx.closePath();
      ctx.fill();
      ctx.beginPath();
      ctx.moveTo(64, -182);
      ctx.lineTo(84, -170);
      ctx.lineTo(64, -154);
      ctx.closePath();
      ctx.fill();
      if (swing > 0.15 && !reduced) {
        ctx.strokeStyle = "rgba(255,255,255," + (0.5 * swing).toFixed(2) + ")";
        ctx.lineWidth = 3;
        ctx.beginPath();
        ctx.moveTo(40, -190);
        ctx.lineTo(72, -198);
        ctx.stroke();
      }
      ctx.restore();
    }

    function draw(now) {
      if (!layout) return;
      const w = lastSize.w;
      const h = lastSize.h;
      const dpr = lastSize.dpr;
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, w, h);
      const cam = cameraFor(mode, player, camYaw, camPitch, layout.bounds);
      const basis = makeBasis(cam);
      lastBasis = basis;
      lastFocal = focalFor(w, h);
      const state = stateCache || {};
      const blocks = layout.isMine && opts.getBlocks ? (opts.getBlocks(layout.key) || []) : [];
      lastBlocks = blocks;

      drawWorldBase(basis, state);
      const reduced = !!(state.Settings && state.Settings.EffectsReduced);
      const anchor = beamAnchor(state, blocks);
      drawBeam(basis, anchor, now, reduced);

      const faces = [];
      if (layout.isMine) {
        addArchitectureBoxes(faces);
      } else {
        addPathBoxes(faces);
        addLobbyStructures(faces);
      }
      addPadBoxes(faces, state);
      addOreAndChestBoxes(faces, blocks, state, now);
      addPlayerBoxes(faces, now);
      renderFaces(faces);

      drawOverlay(basis, state, blocks, now, anchor);

      // First-person mining target hint at the crosshair (subtle ring on nearest ore).
      if (mode === "first" && nearest && nearest.kind === "ore") {
        const pp = toCanvasPoint(basis, { x: nearest.x, y: nearest.y + 0.25, z: nearest.z }, w, h, lastFocal);
        if (pp) {
          ctx.strokeStyle = hexWithAlpha(nearest.color || "#ffffff", 0.8);
          ctx.lineWidth = 2;
          ctx.beginPath();
          ctx.arc(pp.x, pp.y, 15, 0, Math.PI * 2);
          ctx.stroke();
        }
      }
      drawFirstPersonPickaxe(now);
    }

    function tickFrame(now) {
      if (!running) return;
      rafId = root.requestAnimationFrame(tickFrame);
      if (!layout) return;
      const rawDt = lastT ? Math.max(0, (now - lastT) / 1000) : 0;
      const dt = Math.min(0.05, rawDt);
      lastT = now;
      // Adaptive render resolution: lower the backing DPR when frames run slow.
      if (rawDt > 0 && rawDt < 0.5) {
        fpsFrames += 1;
        fpsElapsed += rawDt;
        if (fpsElapsed >= 1.5) {
          const avg = fpsElapsed / fpsFrames;
          const prev = renderScale;
          if (avg > 0.022) renderScale = Math.max(MIN_RENDER_SCALE, renderScale - 0.12);
          else if (avg < 0.015) renderScale = Math.min(1, renderScale + 0.06);
          if (Math.abs(renderScale - prev) > 0.001) resize();
          fpsFrames = 0;
          fpsElapsed = 0;
        }
      }
      if (player.y > 0 || player.vy !== 0) {
        const j = stepJump(player.y, player.vy, dt);
        player.y = j.y;
        player.vy = j.vy;
      }
      const state = stateCache || {};
      const shop = state.Shop || {};
      const ability = config.abilityFor ? config.abilityFor(state) : null;
      const speed = (config.BASE_WALK_SPEED || 16) +
        (config.SHOP_SPEED_PER_LEVEL || 0) * Math.max(0, Math.floor(Number(shop.Speed) || 0)) +
        ((ability && Number(ability.SpeedBonus)) || 0);

      let ix = 0;
      let iy = 0;
      if (keys.has("KeyD") || keys.has("ArrowRight")) ix += 1;
      if (keys.has("KeyA") || keys.has("ArrowLeft")) ix -= 1;
      if (keys.has("KeyW") || keys.has("ArrowUp")) iy += 1;
      if (keys.has("KeyS") || keys.has("ArrowDown")) iy -= 1;
      ix += joy.x;
      iy -= joy.y;
      const len = Math.hypot(ix, iy);
      if (len > 1) { ix /= len; iy /= len; }

      const oldX = player.x;
      const oldZ = player.z;
      const stepped = stepPlayer(player, { x: ix, y: iy }, camYaw, dt, speed, layout.bounds);
      const blocks = layout.isMine && opts.getBlocks ? (opts.getBlocks(layout.key) || []) : [];
      const obstacles = [];
      if (layout.isMine) {
        for (const b of blocks) {
          if (!b.alive) continue;
          const pos = orePos(layout, b.row, b.col);
          obstacles.push({ x: pos.x, z: pos.z, hx: ORE_HALF + 0.03, hz: ORE_HALF + 0.03 });
        }
      }
      if (layout.chest) obstacles.push({ x: layout.chest.x, z: layout.chest.z, hx: CHEST_HALF, hz: CHEST_HALF });
      const resolved = resolveObstacles(stepped, obstacles, layout.bounds);
      player.x = resolved.x;
      player.z = resolved.z;
      player.yaw = stepped.yaw;
      const moved = Math.hypot(player.x - oldX, player.z - oldZ);
      player.moving = moved > 0.0004;
      if (player.moving) player.walkPhase = stepped.walkPhase;
      lastBlocks = blocks;

      nearest = currentNearest();
      const prompt = promptFor(nearest, coarse, language());
      setPrompt(prompt);
      const interactLabel = language() === "en" ? "Interact" : "상호작용";
      if (nearest) setAction(nearest.action, false);
      else setAction(interactLabel, true);
      if (elements.action) elements.action.setAttribute("aria-label", prompt || interactLabel);

      updatePress(now);
      draw(now);
    }

    function start() {
      resize();
      bindCanvas();
      bindJoy();
      bindAction();
      root.addEventListener("keydown", onKeyDown);
      root.addEventListener("keyup", onKeyUp);
      root.addEventListener("blur", onBlur);
      root.addEventListener("resize", resize);
      setViewMode(loadSavedMode(), false);
      if (!rafId) rafId = root.requestAnimationFrame(tickFrame);
    }

    start();

    return {
      enter: enter,
      sync: sync,
      teleportToPad: teleportToPad,
      setViewMode: setViewMode,
      toggleView: toggleView,
      getViewMode: function () { return mode; },
      getLayout: function () { return layout; },
      getPlayer: function () { return { x: player.x, y: player.y, z: player.z, vy: player.vy, yaw: player.yaw, moving: player.moving }; },
      jump: jump,
      getRenderInfo: function () { return { scale: renderScale, dpr: lastSize.dpr, width: canvas.width, height: canvas.height }; },
      getCamera: function () { return lastBasis ? { x: lastBasis.x, y: lastBasis.y, z: lastBasis.z, yaw: lastBasis.yaw, pitch: lastBasis.pitch } : null; },
      getNearest: function () { return nearest; },
      relocalize: function () {
        const prevKey = layout ? layout.key : null;
        if (!prevKey) return;
        layout = buildLayout(config, prevKey, language());
        nearest = null;
        if (elements.viewBtn) {
        elements.viewBtn.textContent = viewButtonLabel(mode, language());
        elements.viewBtn.setAttribute("aria-label", viewButtonAriaLabel(mode, language()));
      }
        lastPrompt = null;
        lastAction = null;
        lastIdle = null;
      },
      oreScreenPoint: function (index) {
        if (!layout || !layout.isMine || !lastBasis) return null;
        const cols = Math.max(1, layout.cols);
        const row = Math.floor(index / cols);
        const col = index % cols;
        if (row < 0 || row >= layout.rows) return null;
        const pos = orePos(layout, row, col);
        const pp = projectPoint(lastBasis, { x: pos.x, y: 1.05, z: pos.z }, lastSize.w, lastSize.h, lastFocal);
        return pp ? { x: pp.x, y: pp.y } : null;
      },
      swing: function () { return startSwing(performance.now()); },
      stop: function () { running = false; if (rafId) root.cancelAnimationFrame(rafId); rafId = null; },
    };
  }

  const api = {
    create: create,
    pure: {
      NEAR: NEAR, ORE_HALF: ORE_HALF, ORE_HEIGHT: ORE_HEIGHT, PLAYER_RADIUS: PLAYER_RADIUS,
      PAD_HALF: PAD_HALF, PAD_REACH: PAD_REACH, CHEST_REACH: CHEST_REACH,
      BASE_ORE_REACH: BASE_ORE_REACH, THIRD_DIST: THIRD_DIST, THIRD_TARGET_Y: THIRD_TARGET_Y, EYE_HEIGHT: EYE_HEIGHT,
      ORE_STEP_X: ORE_STEP_X, ORE_STEP_Z: ORE_STEP_Z,
      focalFor: focalFor, isPortraitViewport: isPortraitViewport, fitPortraitLabel: fitPortraitLabel, forward: forward, right: right, up: up,
      toView: toView, makeBasis: makeBasis, clipNear: clipNear, projectView: projectView,
      projectPoint: projectPoint, buildLayout: buildLayout, orePos: orePos,
      stepPlayer: stepPlayer, resolveObstacles: resolveObstacles, cameraFor: cameraFor,
      oreReachFor: oreReachFor, findNearestTarget: findNearestTarget, promptFor: promptFor,
      guidePadKey: guidePadKey, nearestAliveOreIndex: nearestAliveOreIndex,
      viewButtonLabel: viewButtonLabel, respawnSeconds: respawnSeconds, lerpAngle: lerpAngle,
      JUMP_SPEED: JUMP_SPEED, GRAVITY: GRAVITY, SWING_MS: SWING_MS, SWING_BASE_COOLDOWN: SWING_BASE_COOLDOWN, swingMsFor: swingMsFor,
      AVATAR_FADE_START: AVATAR_FADE_START, AVATAR_FADE_END: AVATAR_FADE_END,
      MAX_RENDER_PIXELS: MAX_RENDER_PIXELS, MIN_RENDER_SCALE: MIN_RENDER_SCALE,
      stepJump: stepJump, startJump: startJump, avatarAlphaFor: avatarAlphaFor,
      swingProgress: swingProgress, renderDprFor: renderDprFor, initialRenderScale: initialRenderScale,
    },
  };

  root.DeepMineWorld = api;
  if (typeof module !== "undefined" && module.exports) module.exports = api;
})(typeof globalThis !== "undefined" ? globalThis : this);
