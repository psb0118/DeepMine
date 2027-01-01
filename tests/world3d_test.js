// Node checks for web/world3d.js (3D layout, camera modes, movement, targets).
const fs = require("fs");
const path = require("path");
const ROOT = path.join(__dirname, "..");
const Config = require(path.join(ROOT, "web/config.js"));
const World = require(path.join(ROOT, "web/world3d.js"));
const P = World.pure;

let passed = 0;
function check(cond, msg) {
  if (!cond) { console.error("FAIL: " + msg); process.exit(1); }
  passed++;
}
function eq(actual, expected, msg) {
  if (actual !== expected) {
    console.error("FAIL: " + msg + " (expected " + JSON.stringify(expected) + ", got " + JSON.stringify(actual) + ")");
    process.exit(1);
  }
  passed++;
}
function approx(actual, expected, msg, eps) {
  const tol = eps == null ? 1e-6 : eps;
  if (!(Math.abs(actual - expected) <= tol)) {
    console.error("FAIL: " + msg + " (expected " + expected + ", got " + actual + ")");
    process.exit(1);
  }
  passed++;
}

// --- camera math ----------------------------------------------------
check(P.focalFor(1280, 720) > 0, "focal is positive on desktop");
approx(P.focalFor(1280, 720), 720 * 0.82, "focal uses height on wide screens");
approx(P.focalFor(390, 844), 390 * 0.625, "portrait focal widens the view to fit the shop rows");
check(P.focalFor(320, 480) >= 120, "focal has a minimum");
eq(P.isPortraitViewport(432, 659), true, "432x659 is a portrait viewport");
eq(P.isPortraitViewport(390, 844), true, "390x844 is a portrait viewport");
eq(P.isPortraitViewport(939, 659), false, "939x659 is not portrait");
eq(P.isPortraitViewport(1280, 720), false, "1280x720 is not portrait");
approx(P.focalFor(432, 659), 270, "432x659 uses the wider portrait focal");
approx(P.focalFor(1280, 720), 720 * 0.82, "desktop focal is unchanged");
const leftLabel = P.fitPortraitLabel(4, 180, 80, 24, 432, 230, []);
check(leftLabel.rect.x1 >= 7.999, "portrait label stays inside the left edge");
check(leftLabel.rect.y1 >= 237.999, "portrait label stays below the top HUD");
const rightLabel = P.fitPortraitLabel(430, 180, 80, 24, 432, 230, []);
check(rightLabel.rect.x2 <= 432 - 7.999, "portrait label stays inside the right edge");
const stackedLabel = P.fitPortraitLabel(216, 180, 80, 24, 432, 230, [leftLabel.rect]);
check(stackedLabel.rect.y1 >= leftLabel.rect.y1, "portrait labels share the HUD safe top");
const sameSpot1 = P.fitPortraitLabel(216, 260, 80, 24, 432, 230, []);
const sameSpot2 = P.fitPortraitLabel(216, 260, 80, 24, 432, 230, [sameSpot1.rect]);
check(sameSpot2.rect.y1 >= sameSpot1.rect.y2 + 3.999, "overlapping portrait labels stack downward");
approx(P.focalFor(100, 50), 120, "focal minimum on tiny screen");

for (const yaw of [0, 0.7, -1.3, Math.PI]) {
  for (const pitch of [-0.6, 0, 0.5]) {
    const f = P.forward(yaw, pitch);
    const r = P.right(yaw);
    const u = P.up(yaw, pitch);
    approx(f.x * f.x + f.y * f.y + f.z * f.z, 1, "forward is unit length");
    approx(r.x * r.x + r.y * r.y + r.z * r.z, 1, "right is unit length");
    approx(u.x * u.x + u.y * u.y + u.z * u.z, 1, "up is unit length");
    approx(f.x * r.x + f.y * r.y + f.z * r.z, 0, "forward is perpendicular to right");
    approx(f.x * u.x + f.y * u.y + f.z * u.z, 0, "forward is perpendicular to up");
    approx(r.x * u.x + r.y * u.y + r.z * u.z, 0, "right is perpendicular to up");
  }
}
const f0 = P.forward(0, 0);
approx(f0.x, 0, "yaw 0 looks along -z (x)");
approx(f0.y, 0, "yaw 0 looks along -z (y)");
approx(f0.z, -1, "yaw 0 looks along -z (z)");
const r0 = P.right(0);
approx(r0.x, 1, "yaw 0 right is +x");
approx(r0.z, 0, "yaw 0 right has no z");
const f90 = P.forward(Math.PI / 2, 0);
approx(f90.x, 1, "yaw 90 degrees looks along +x");
approx(f90.z, 0, "yaw 90 degrees has no z component");

const basis0 = P.makeBasis({ x: 0, y: 0, z: 0, yaw: 0, pitch: 0 });
const vFront = P.toView(basis0, { x: 0, y: 0, z: -5 });
approx(vFront.x, 0, "front point has no view x");
approx(vFront.y, 0, "front point has no view y");
approx(vFront.z, 5, "front point has positive view z");
const vRight = P.toView(basis0, { x: 2, y: 0, z: -5 });
approx(vRight.x, 2, "right point has positive view x");
approx(vRight.z, 5, "right point keeps depth");
const vUp = P.toView(basis0, { x: 0, y: 3, z: -5 });
approx(vUp.y, 3, "up point has positive view y");

const W = 800;
const H = 600;
const F = P.focalFor(W, H);
const pCenter = P.projectPoint(basis0, { x: 0, y: 0, z: -5 }, W, H, F);
approx(pCenter.x, W / 2, "center projects to screen center x");
approx(pCenter.y, H / 2, "center projects to screen center y");
const pRight = P.projectPoint(basis0, { x: 2, y: 0, z: -5 }, W, H, F);
check(pRight.x > pCenter.x, "right point projects to the right");
const pUp = P.projectPoint(basis0, { x: 0, y: 2, z: -5 }, W, H, F);
check(pUp.y < pCenter.y, "up point projects above center");
eq(P.projectPoint(basis0, { x: 0, y: 0, z: 5 }, W, H, F), null, "point behind camera is not projected");

// Near plane clipping
const clipped = P.clipNear([
  { x: -1, y: 0, z: -1 }, { x: 1, y: 0, z: -1 },
  { x: 1, y: 1, z: 2 }, { x: -1, y: 1, z: 2 },
]);
check(clipped.length >= 3, "crossing polygon keeps a clipped polygon");
check(clipped.every(function (v) { return v.z >= P.NEAR - 1e-9; }), "clipped polygon stays in front of near plane");
check(clipped.some(function (v) { return Math.abs(v.z - P.NEAR) < 1e-9; }), "clipped polygon has vertices on near plane");
eq(P.clipNear([{ x: 0, y: 0, z: -1 }, { x: 1, y: 0, z: -2 }, { x: 0, y: 1, z: -3 }]).length, 0, "polygon fully behind camera is removed");
const frontSquare = [{ x: -1, y: 0, z: 1 }, { x: 1, y: 0, z: 1 }, { x: 1, y: 1, z: 1 }, { x: -1, y: 1, z: 1 }];
eq(P.clipNear(frontSquare).length, 4, "polygon fully in front is unchanged");

// --- layout ---------------------------------------------------------
const lobby = P.buildLayout(Config, "Lobby");
eq(lobby.key, "Lobby", "lobby layout key");
eq(lobby.isMine, false, "lobby is not a mine");
check(lobby.pads.length === 9, "lobby has 9 pads");
eq(lobby.pads.map(function (p) { return p.key; }).join(","), "mine,sell,pickaxe,bag,rebirth,pet,deep,lava,frost", "lobby pad keys");
const padByKey = {};
for (const p of lobby.pads) padByKey[p.key] = p;
eq(padByKey.mine.mineId, "Mine", "mine pad enters Mine");
eq(padByKey.mine.label, "일반 광산", "mine pad label");
eq(padByKey.sell.color, "#2f9d73", "sell pad color matches Roblox green");
eq(padByKey.pickaxe.color, "#cc973a", "pickaxe pad color matches Roblox yellow");
eq(padByKey.bag.color, "#3a84cc", "bag pad color matches Roblox blue");
eq(padByKey.rebirth.color, "#9c54cc", "rebirth pad color matches Roblox violet");
eq(padByKey.rebirth.holdMs, 1200, "rebirth pad needs a 1.2 second hold");
eq(padByKey.deep.required, 1, "deep gate requires 1 rebirth");
eq(padByKey.lava.required, 3, "lava gate requires 3 rebirths");
eq(padByKey.frost.required, 5, "frost gate requires 5 rebirths");
for (const p of lobby.pads) {
  check(p.x >= lobby.bounds.minX + P.PAD_HALF && p.x <= lobby.bounds.maxX - P.PAD_HALF, "lobby pad " + p.key + " fits in room x");
  check(p.z >= lobby.bounds.minZ + P.PAD_HALF && p.z <= lobby.bounds.maxZ - P.PAD_HALF, "lobby pad " + p.key + " fits in room z");
}
eq(lobby.spawn.x, 0, "lobby spawn x");
eq(lobby.spawn.yaw, 0, "lobby spawn faces into the room");
check(lobby.exitSpawn && lobby.exitSpawn.z > padByKey.mine.z, "lobby exit spawn is in front of the mine pad");
eq(lobby.chest, null, "lobby has no chest");
eq(P.buildLayout(Config, "Unknown").key, "Lobby", "unknown scene falls back to lobby");
eq(P.buildLayout(Config, "Mine").isMine, true, "Mine layout is a mine");

const expectedRooms = {
  Mine: { rows: 8, cols: 7, chest: false },
  Deep: { rows: 6, cols: 5, chest: true },
  Lava: { rows: 4, cols: 5, chest: true },
  Frost: { rows: 4, cols: 5, chest: true },
};
for (const id of Object.keys(expectedRooms)) {
  const def = Config.MINES[id];
  const room = P.buildLayout(Config, id);
  const exp = expectedRooms[id];
  eq(room.key, id, id + " room key");
  eq(room.title, def.Title, id + " title comes from config");
  eq(room.subtitle, def.Subtitle, id + " subtitle comes from config");
  eq(room.background, def.Background, id + " background comes from config");
  eq(room.wall, def.Wall, id + " wall color comes from config");
  eq(room.lamp, def.Lamp, id + " lamp color comes from config");
  eq(room.accent, def.Accent, id + " accent color comes from config");
  eq(room.rows, exp.rows, id + " rows match config");
  eq(room.cols, exp.cols, id + " cols match config");
  eq(room.rows, def.Rows, id + " rows equal Config.MINES.Rows");
  eq(room.cols, def.Cols, id + " cols equal Config.MINES.Cols");
  eq(!!room.chest, exp.chest, id + " chest presence matches HasTreasure");
  eq(room.pads.length, 1, id + " has one exit pad");
  eq(room.pads[0].key, "exit", id + " exit pad key");
  eq(room.pads[0].action, "나가기", id + " exit pad action");
  check(room.bounds.maxZ === 4, id + " room entrance at z=4");
  check(room.spawn.z > room.row0Z, id + " spawn is in front of ore rows");
  for (let row = 0; row < room.rows; row++) {
    for (let col = 0; col < room.cols; col++) {
      const pos = P.orePos(room, row, col);
      check(pos.x - P.ORE_HALF > room.bounds.minX + 0.8, id + " ore fits left wall row " + row + " col " + col);
      check(pos.x + P.ORE_HALF < room.bounds.maxX - 0.8, id + " ore fits right wall row " + row + " col " + col);
      check(pos.z - P.ORE_HALF > room.bounds.minZ + 1 && pos.z + P.ORE_HALF < room.bounds.maxZ - 2, id + " ore fits room z row " + row + " col " + col);
    }
  }
  check(room.lamps.length >= 4, id + " has wall lamps");
  if (room.chest) {
    check(room.chest.x > room.bounds.minX && room.chest.x < room.bounds.maxX, id + " chest fits room x");
    check(room.chest.z > room.bounds.minZ && room.chest.z < room.bounds.maxZ, id + " chest fits room z");
    eq(room.chest.label, Config.MINE_TREASURES[id].Name, id + " chest label matches config");
  }
}
const mineRoom = P.buildLayout(Config, "Mine");
const firstOre = P.orePos(mineRoom, 0, 0);
const lastOre = P.orePos(mineRoom, 7, 6);
approx(firstOre.y, 0.95, "ore sits above its pedestal");
check(firstOre.x < 0 && lastOre.x > 0, "ore columns center on x=0");
check(firstOre.z > lastOre.z, "row 0 is closest to the entrance");
eq(mineRoom.exitSpawn, undefined, "mine rooms do not use the lobby exit spawn");

// --- player movement ------------------------------------------------
const b = lobby.bounds;
const p0 = { x: 0, z: 10, yaw: 0, walkPhase: 0, moving: false };
const wMove = P.stepPlayer(p0, { x: 0, y: 1 }, 0, 0.5, 16, b);
approx(wMove.x, 0, "W at yaw 0 keeps x");
approx(wMove.z, 2, "W at yaw 0 moves along -z by speed*dt");
eq(wMove.moving, true, "W sets moving");
check(wMove.walkPhase > 0, "walking advances walkPhase");
approx(wMove.yaw, 0, "facing stays forward when moving forward");
const sMove = P.stepPlayer(p0, { x: 0, y: -1 }, 0, 0.5, 16, b);
approx(sMove.z, 18, "S at yaw 0 moves along +z");
const dMove = P.stepPlayer(p0, { x: 1, y: 0 }, 0, 0.5, 16, b);
approx(dMove.x, 8, "D at yaw 0 strafes along +x");
approx(dMove.z, 10, "D at yaw 0 keeps z");
approx(dMove.yaw, Math.PI / 2, "D turns character toward +x", 0.01);
const aMove = P.stepPlayer(p0, { x: -1, y: 0 }, 0, 0.5, 16, b);
approx(aMove.x, -8, "A at yaw 0 strafes along -x");
approx(aMove.yaw, -Math.PI / 2, "A turns character toward -x", 0.01);
const backYaw = P.stepPlayer(p0, { x: 0, y: -1 }, 0, 0.5, 16, b);
approx(Math.abs(backYaw.yaw), Math.PI, "S turns character around", 0.01);
const cam90 = P.stepPlayer(p0, { x: 0, y: 1 }, Math.PI / 2, 0.5, 16, b);
approx(cam90.x, 8, "W follows camera yaw 90 toward +x");
approx(cam90.z, 10, "W follows camera yaw 90 with no z", 1e-9);
const diag = P.stepPlayer(p0, { x: 1, y: 1 }, 0, 0.5, 16, b);
approx(Math.hypot(diag.x - p0.x, diag.z - p0.z), 8, "diagonal input is normalized to one speed", 1e-6);
const idle = P.stepPlayer(p0, { x: 0, y: 0 }, 0, 0.5, 16, b);
eq(idle.x, 0, "idle keeps x");
eq(idle.z, 10, "idle keeps z");
eq(idle.moving, false, "idle clears moving");
eq(idle.walkPhase, 0, "idle keeps walkPhase");
const fast = P.stepPlayer(p0, { x: 0, y: 1 }, 0, 0.5, 18, b);
approx(fast.z, 1, "walk speed uses upgraded speed value");
const edge = P.stepPlayer({ x: 0, z: 21.7, yaw: 0, walkPhase: 0 }, { x: 0, y: -1 }, 0, 1, 16, b);
approx(edge.z, b.maxZ - P.PLAYER_RADIUS, "movement clamps at the back wall");
const edgeX = P.stepPlayer({ x: -13.9, z: 10, yaw: 0, walkPhase: 0 }, { x: -1, y: 0 }, 0, 1, 16, b);
approx(edgeX.x, b.minX + P.PLAYER_RADIUS, "movement clamps at the left wall");

// --- collisions -----------------------------------------------------
const obs = [{ x: 0, z: 0, hx: 1, hz: 1 }];
const pushed = P.resolveObstacles({ x: 1.2, z: 0 }, obs, null);
approx(pushed.x, 1 + P.PLAYER_RADIUS, "player is pushed out of an ore block");
approx(pushed.z, 0, "push out keeps the other axis");
const inside = P.resolveObstacles({ x: 0.2, z: 0.1 }, obs, null);
approx(inside.x, 1 + P.PLAYER_RADIUS, "player inside a block is pushed to the nearest edge");
approx(inside.z, 0.1, "inside push keeps the shorter axis");
const insideZ = P.resolveObstacles({ x: 0.1, z: 0.9 }, obs, null);
approx(insideZ.z, 1 + P.PLAYER_RADIUS, "inside push picks the z edge when closer");
approx(insideZ.x, 0.1, "inside push on z keeps x");
const clear = P.resolveObstacles({ x: 2, z: 2 }, obs, null);
eq(clear.x, 2, "player clear of obstacles keeps x");
eq(clear.z, 2, "player clear of obstacles keeps z");
const corner = P.resolveObstacles({ x: 1.1, z: 1.1 }, obs, null);
approx(Math.hypot(corner.x - 1, corner.z - 1), P.PLAYER_RADIUS, "corner collision keeps player radius", 1e-6);
const bounded = P.resolveObstacles({ x: 99, z: -99 }, [], b);
eq(bounded.x, b.maxX - P.PLAYER_RADIUS, "obstacle solver clamps room x");
eq(bounded.z, b.minZ + P.PLAYER_RADIUS, "obstacle solver clamps room z");

// --- camera modes ---------------------------------------------------
const pl = { x: 0, z: 14, y: 0 };
const third = P.cameraFor("third", pl, 0, -0.17, b);
eq(third.mode, "third", "third-person camera mode");
approx(third.x, 0, "third-person camera is centered behind player");
check(third.z > pl.z + 4, "third-person camera sits behind player");
check(third.y > P.THIRD_TARGET_Y + 0.5, "third-person camera sits above player");
approx(Math.hypot(third.x - pl.x, third.y - P.THIRD_TARGET_Y, third.z - pl.z), P.THIRD_DIST, "third-person camera keeps follow distance", 1e-6);
const thirdRight = P.cameraFor("third", pl, Math.PI / 2, -0.17, b);
check(thirdRight.x < pl.x - 4, "turning right orbits camera to the left of player");
const nearWall = P.cameraFor("third", { x: 13.8, z: 21.5, y: 0 }, 0, -0.17, b);
check(nearWall.z <= b.maxZ - 0.55 + 1e-9, "third-person camera stays inside the back wall");
check(nearWall.x <= b.maxX - 0.55 + 1e-9, "third-person camera stays inside the side wall");
const first = P.cameraFor("first", pl, 0.4, -0.1, b);
eq(first.mode, "first", "first-person camera mode");
approx(first.x, pl.x, "first-person camera at player x");
approx(first.z, pl.z, "first-person camera at player z");
approx(first.y, P.EYE_HEIGHT, "first-person camera at eye height");
approx(first.yaw, 0.4, "first-person camera uses look yaw");
approx(first.pitch, -0.1, "first-person camera uses look pitch");
check(P.EYE_HEIGHT > P.THIRD_TARGET_Y, "eye height is above the third-person look target");

// --- reach and nearest targets --------------------------------------
approx(P.oreReachFor(0), P.BASE_ORE_REACH, "base mining reach");
approx(P.oreReachFor(2), P.BASE_ORE_REACH + 2 * 0.35, "Reach shop level extends mining reach");
approx(P.oreReachFor(-3), P.BASE_ORE_REACH, "negative Reach level falls back to base reach");
approx(P.oreReachFor(99), 8, "mining reach is capped");

const emptyLobby = P.findNearestTarget(lobby, { x: 0, z: 14 }, [], Config, {});
eq(emptyLobby, null, "no target at lobby spawn");
const atMinePad = P.findNearestTarget(lobby, { x: padByKey.mine.x, z: padByKey.mine.z }, [], Config, {});
eq(atMinePad.kind, "pad", "mine pad target kind");
eq(atMinePad.key, "mine", "mine pad target key");
eq(atMinePad.mineId, "Mine", "mine pad target carries Mine id");
eq(atMinePad.label, padByKey.mine.label, "mine pad target label");
eq(atMinePad.action, "들어가기", "mine pad action");
eq(atMinePad.holdMs, 0, "mine pad needs no hold");
const atSell = P.findNearestTarget(lobby, { x: padByKey.sell.x, z: padByKey.sell.z }, [], Config, {});
eq(atSell.key, "sell", "sell pad target");
eq(atSell.action, "판매", "sell pad action");
eq(atSell.color, "#2f9d73", "sell pad target keeps pad color");
const atRebirth = P.findNearestTarget(lobby, { x: padByKey.rebirth.x, z: padByKey.rebirth.z }, [], Config, {});
eq(atRebirth.key, "rebirth", "rebirth pad target");
eq(atRebirth.holdMs, 1200, "rebirth pad target holds for 1.2 seconds");
eq(atRebirth.locked, false, "rebirth pad is never locked");
const deepLocked = P.findNearestTarget(lobby, { x: padByKey.deep.x, z: padByKey.deep.z }, [], Config, { rebirths: 0 });
eq(deepLocked.key, "deep", "deep gate target");
eq(deepLocked.locked, true, "deep gate is locked at 0 rebirths");
eq(deepLocked.required, 1, "deep gate shows required rebirths");
eq(deepLocked.holdMs, 0, "locked gate needs no hold");
const deepOpen = P.findNearestTarget(lobby, { x: padByKey.deep.x, z: padByKey.deep.z }, [], Config, { rebirths: 1 });
eq(deepOpen.locked, false, "deep gate unlocks at 1 rebirth");
const lavaOpen = P.findNearestTarget(lobby, { x: padByKey.lava.x, z: padByKey.lava.z }, [], Config, { rebirths: 2 });
eq(lavaOpen.locked, true, "lava gate stays locked at 2 rebirths");
const frostOpen = P.findNearestTarget(lobby, { x: padByKey.frost.x, z: padByKey.frost.z }, [], Config, { rebirths: 5 });
eq(frostOpen.locked, false, "frost gate unlocks at 5 rebirths");

const mineBlocks = [
  { index: 0, row: 0, col: 0, oreId: "Stone", alive: true, health: 3, maxHealth: 3, damaged: false, respawnAt: 0 },
  { index: 1, row: 0, col: 1, oreId: "Copper", alive: true, health: 5, maxHealth: 5, damaged: false, respawnAt: 0 },
  { index: 2, row: 0, col: 2, oreId: "Stone", alive: false, health: 0, maxHealth: 3, damaged: false, respawnAt: 100 },
];
const ore0 = P.orePos(mineRoom, 0, 0);
const ore1 = P.orePos(mineRoom, 0, 1);
const ore2 = P.orePos(mineRoom, 0, 2);
const near0 = P.findNearestTarget(mineRoom, { x: ore0.x + 1.0, z: ore0.z }, mineBlocks, Config, { oreReach: P.oreReachFor(0) });
eq(near0.kind, "ore", "near ore target kind");
eq(near0.index, 0, "nearest ore is the closest block");
eq(near0.name, Config.oreById("Stone").Name, "ore target name uses config");
eq(near0.action, "휘두르기", "ore action label");
eq(near0.holdMs, 0, "ore hold repeats without a hold timer");
approx(near0.x, ore0.x, "ore target x");
approx(near0.z, ore0.z, "ore target z");
const nearBoth = P.findNearestTarget(mineRoom, { x: (ore0.x + ore1.x) / 2, z: ore0.z }, mineBlocks, Config, { oreReach: 4 });
eq(nearBoth.kind, "ore", "two nearby ores still give an ore target");
check(nearBoth.index === 0 || nearBoth.index === 1, "closest of two ores is chosen");

const deadNear = P.findNearestTarget(mineRoom, { x: ore2.x, z: ore2.z }, mineBlocks, Config, { oreReach: 2.0 });
eq(deadNear, null, "dead ore is skipped and no other ore is in reach");
const reachUp = P.findNearestTarget(mineRoom, { x: ore2.x, z: ore2.z }, mineBlocks, Config, { oreReach: P.oreReachFor(2) });
eq(reachUp && reachUp.kind, "ore", "Reach upgrade finds an ore from farther away");
eq(reachUp.index, 1, "Reach upgrade picks the nearest alive ore");

const mineSpawn = P.findNearestTarget(mineRoom, mineRoom.spawn, mineBlocks, Config, {});
eq(mineSpawn, null, "no target at mine spawn");
const exitPad = P.findNearestTarget(mineRoom, { x: 0, z: mineRoom.pads[0].z }, mineBlocks, Config, {});
eq(exitPad && exitPad.key, "exit", "exit pad target");
eq(exitPad.action, "나가기", "exit pad action");
eq(exitPad.label, "로비로", "exit pad label");

const deepRoom = P.buildLayout(Config, "Deep");
const deepChest = deepRoom.chest;
const chestPos = { x: deepChest.x - 1.0, z: deepChest.z };
const chestTarget = P.findNearestTarget(deepRoom, chestPos, [], Config, {});
eq(chestTarget && chestTarget.kind, "chest", "chest target kind");
eq(chestTarget.label, Config.MINE_TREASURES.Deep.Name, "chest label uses config treasure name");
eq(chestTarget.holdMs, 800, "chest opens after a 0.8 second hold");
eq(chestTarget.found, false, "new chest is not found");
eq(chestTarget.action, "열기", "new chest action");
const chestFound = P.findNearestTarget(deepRoom, chestPos, [], Config, { foundTreasures: { Deep: true } });
eq(chestFound.found, true, "found treasure is marked");
eq(chestFound.holdMs, 0, "found treasure needs no hold");
eq(chestFound.action, "열림", "found treasure action");

// --- prompts and labels ---------------------------------------------
eq(P.promptFor(null, false), "", "no target hides the prompt");
eq(P.promptFor(near0, false), "돌 · 곡괭이 휘두르기", "ore prompt on desktop");
eq(P.promptFor(near0, true), "돌 · 곡괭이 휘두르기", "ore prompt on touch");
eq(P.promptFor(atRebirth, false), "E · 환생 · 길게 누르기", "rebirth prompt mentions hold");
eq(P.promptFor(deepLocked, false), "E · 심층 광산 · 환생 1회 필요", "locked gate prompt shows requirement");
eq(P.promptFor(exitPad, false), "E · 로비로", "exit prompt");
eq(P.promptFor(chestTarget, false), "E · 심층 보물상자 · 길게 누르기", "chest prompt mentions hold");
eq(P.promptFor(chestFound, false), "E · 심층 보물상자 (열림)", "found chest prompt");
const nearEn = P.findNearestTarget(mineRoom, { x: ore0.x + 1.0, z: ore0.z }, mineBlocks, Config, { oreReach: P.oreReachFor(0), lang: "en" });
eq(nearEn.kind, "ore", "English ore target kind");
eq(nearEn.name, Config.oreById("Stone").NameEn, "English ore target name");
eq(nearEn.action, "Swing", "English ore action label");
eq(P.promptFor(nearEn, false, "en"), "Swing pickaxe · " + Config.oreById("Stone").NameEn, "English ore prompt on desktop");
eq(P.promptFor(nearEn, true, "en"), "Swing pickaxe · " + Config.oreById("Stone").NameEn, "English ore prompt on touch");

eq(P.guidePadKey("MineBeacon"), "mine", "quest MineBeacon guides to mine pad");
eq(P.guidePadKey("SellPad"), "sell", "quest SellPad guides to sell pad");
eq(P.guidePadKey("PickaxePad"), "pickaxe", "quest PickaxePad guides to pickaxe pad");
eq(P.guidePadKey("BagPad"), "bag", "quest BagPad guides to bag pad");
eq(P.guidePadKey("RebirthPad"), "rebirth", "quest RebirthPad guides to rebirth pad");
eq(P.guidePadKey("Other"), null, "unknown guide target has no pad");
eq(P.guidePadKey(null), null, "missing guide target has no pad");

// --- guide ore highlight target -------------------------------------
eq(P.nearestAliveOreIndex(mineRoom, mineBlocks, ore0.x + 0.1, ore0.z), 0, "guide ore picks the nearest alive ore");
eq(P.nearestAliveOreIndex(mineRoom, mineBlocks, ore1.x - 0.1, ore1.z), 1, "guide ore follows the player position");
eq(P.nearestAliveOreIndex(mineRoom, mineBlocks, ore2.x, ore2.z), 1, "guide ore skips dead ores");
eq(P.nearestAliveOreIndex(mineRoom, mineBlocks, ore0.x - 100, ore0.z - 100), 0, "guide ore picks the closest alive ore from afar");
eq(P.nearestAliveOreIndex(mineRoom, mineBlocks.map(function (b) { return Object.assign({}, b, { alive: false }); }), ore0.x, ore0.z), -1, "guide ore is empty when every ore is dead");
eq(P.nearestAliveOreIndex(mineRoom, [], ore0.x, ore0.z), -1, "guide ore is empty without blocks");
eq(P.nearestAliveOreIndex(mineRoom, null, ore0.x, ore0.z), -1, "guide ore is empty for null blocks");

eq(P.viewButtonLabel("third"), "시점: 3인칭", "third-person button label");
eq(P.viewButtonLabel("first"), "시점: 1인칭", "first-person button label");
eq(P.viewButtonLabel("other"), "시점: 3인칭", "unknown mode label falls back to third-person");

eq(P.respawnSeconds(1008, 1000.5), 8, "ore respawn countdown uses Unix seconds and rounds up");
eq(P.respawnSeconds(1008, 1008), 0, "ore respawn countdown ends at zero");
eq(P.respawnSeconds(1008, 1100), 0, "ore respawn countdown never goes negative");
eq(P.respawnSeconds(0, 1700000000), 0, "alive ore has no countdown");

approx(P.lerpAngle(3.0, -3.0, 0.5), Math.PI, "turn interpolation takes the short way around", 0.01);
approx(P.lerpAngle(0, Math.PI / 2, 1), Math.PI / 2, "turn interpolation reaches the target", 1e-9);

// --- jump, avatar fade, swing and adaptive resolution (pure) --------
P.stepJump(0, P.JUMP_SPEED, 0.05);
const jumpRise = P.stepJump(0, P.JUMP_SPEED, 0.1);
check(jumpRise.y > 0, "jump rises from the ground");
check(jumpRise.vy < P.JUMP_SPEED, "gravity slows the rise");
const jumpTop = (function () {
  let y = 0, vy = P.JUMP_SPEED, peak = 0, steps = 0;
  while (steps < 200) {
    const s = P.stepJump(y, vy, 0.016);
    y = s.y; vy = s.vy; steps++;
    peak = Math.max(peak, y);
    if (y === 0 && vy === 0) break;
  }
  return { peak: peak, landed: y === 0 && vy === 0, steps: steps };
})();
check(jumpTop.peak > 1 && jumpTop.peak < 2, "jump peak is about one block high");
check(jumpTop.landed && jumpTop.steps < 80, "jump returns to the floor");
eq(P.startJump(0, 0), P.JUMP_SPEED, "startJump launches from the ground");
eq(P.startJump(0.8, -2), -2, "startJump does not double jump in the air");
eq(P.stepJump(0, 0, 0.05).y, 0, "grounded player stays on the floor");
eq(P.avatarAlphaFor("first", { x: 0, z: 0 }, { x: 0, z: 0 }), 0, "avatar is hidden in first person");
eq(P.avatarAlphaFor("third", { x: 0, z: 0.5 }, { x: 0, z: 0 }), 0, "avatar hides when the camera is pushed close");
eq(P.avatarAlphaFor("third", { x: 0, z: 5.4 }, { x: 0, z: 0 }), 1, "avatar is fully visible at normal third-person distance");
const halfAlpha = P.avatarAlphaFor("third", { x: 0, z: (P.AVATAR_FADE_START + P.AVATAR_FADE_END) / 2 }, { x: 0, z: 0 });
check(halfAlpha > 0 && halfAlpha < 1, "avatar fades in between the close and full thresholds");
eq(P.swingProgress(1000, 1000, 240), 0, "swing progress is zero when the swing ends");
eq(P.swingProgress(1100, 1000, 240), 0, "swing progress is zero for a finished swing");
approx(P.swingProgress(1120, 1240, 240), 0.5, "swing progress runs from start to end", 1e-9);
approx(P.swingProgress(1060, 1120, 120), 0.5, "level 5 swing progress runs over 120ms", 1e-9);
// 휘두름 길이는 Roblox PickaxeClient와 같이 현재 채굴 간격에 비례한다.
eq(P.swingMsFor(Config.mineCooldown(0)), 240, "swing at level 0 lasts 240ms");
eq(P.swingMsFor(Config.mineCooldown(1)), 216, "swing at level 1 lasts 216ms");
eq(P.swingMsFor(Config.mineCooldown(2)), 192, "swing at level 2 lasts 192ms");
eq(P.swingMsFor(Config.mineCooldown(3)), 168, "swing at level 3 lasts 168ms");
eq(P.swingMsFor(Config.mineCooldown(4)), 144, "swing at level 4 lasts 144ms");
eq(P.swingMsFor(Config.mineCooldown(5)), 120, "swing at level 5 lasts 120ms");
check(P.swingMsFor(Config.mineCooldown(4)) < P.swingMsFor(Config.mineCooldown(3)) && P.swingMsFor(Config.mineCooldown(5)) < P.swingMsFor(Config.mineCooldown(4)), "higher mining speed levels swing faster");
eq(P.swingMsFor(0.6), 240, "swing length is capped at the base 240ms");
eq(P.swingMsFor(0.09), 96, "swing length never drops below 40% of the base");
eq(P.swingMsFor(0), 240, "missing cooldown falls back to the base swing");
eq(P.swingMsFor("bad"), 240, "invalid cooldown falls back to the base swing");
eq(Config.mineCooldown(0), P.SWING_BASE_COOLDOWN, "swing base cooldown matches level 0 mining cooldown");
eq(P.renderDprFor(390, 844, 3, 1), 2, "mobile DPR is capped at 2");
check(P.renderDprFor(3840, 2160, 1, 1) * 3840 * P.renderDprFor(3840, 2160, 1, 1) * 2160 <= P.MAX_RENDER_PIXELS + 1, "4K backing store is capped by the pixel budget");
const scaledDpr = P.renderDprFor(1280, 720, 2, 0.6);
check(scaledDpr < P.renderDprFor(1280, 720, 2, 1), "lower render scale reduces the backing DPR");
check(P.renderDprFor(1280, 720, 2, 0.1) >= 0.5, "render DPR never drops below the floor");
eq(P.initialRenderScale({ deviceMemory: 2, hardwareConcurrency: 8 }), 0.8, "low-memory devices start at a lower render scale");
eq(P.initialRenderScale({ deviceMemory: 8, hardwareConcurrency: 2 }), 0.8, "low-core devices start at a lower render scale");
eq(P.initialRenderScale({ deviceMemory: 4, hardwareConcurrency: 4 }), 1, "normal devices start at full render scale");
eq(P.initialRenderScale({}), 1, "missing hardware info starts at full render scale");
eq(P.initialRenderScale(null), 1, "null hardware info starts at full render scale");

// --- page wiring (no external libraries, 3D scene hooks) ------------
const html = fs.readFileSync(path.join(ROOT, "index.html"), "utf8");
const uiSource = fs.readFileSync(path.join(ROOT, "web/ui.js"), "utf8");
const worldSource = fs.readFileSync(path.join(ROOT, "web/world3d.js"), "utf8");
const css = fs.readFileSync(path.join(ROOT, "web/style.css"), "utf8");
for (const id of ["world-canvas", "world-vignette", "world-crosshair", "world-joy", "world-joy-knob", "world-prompt", "world-hint", "world-touch-hint", "world-view-btn", "world-jump-btn", "world-action", "world-action-label", "world-action-hold"]) {
  check(html.includes('id="' + id + '"'), "index.html has #" + id);
}
check(html.includes('<script src="web/world3d.js"></script>'), "index.html loads web/world3d.js");
check(html.indexOf("web/world3d.js") < html.indexOf("web/ui.js"), "world3d.js loads before ui.js");
const scriptSrcs = html.match(/<script[^>]+src="([^"]+)"/g) || [];
check(scriptSrcs.length === 5, "index.html loads config, core, world3d, savecode and ui scripts");
check(html.indexOf("web/savecode.js") < html.indexOf("web/ui.js"), "savecode.js loads before ui.js");
check(scriptSrcs.every(function (tag) { return !/https?:\/\//.test(tag); }), "web preview scripts are all local (no CDN)");
for (const call of ["World3D.create(", "world.enter(", "world.sync(", "world.oreScreenPoint(", "world.swing(", "jumpBtn:"]) {
  check(uiSource.includes(call), "web/ui.js uses " + call);
}
check(!uiSource.includes("mine-grid"), "old 2D ore grid is gone from ui.js");
check(!uiSource.includes("lobby-card"), "old 2D lobby cards are gone from ui.js");
check(!html.includes("lobby-view"), "old lobby view is gone from index.html");
check(!html.includes("mine-view"), "old mine view is gone from index.html");
check(worldSource.includes('document.body.classList.toggle("view-first"'), "world toggles first-person body class");
check(worldSource.includes('document.body.classList.toggle("view-third"'), "world toggles third-person body class");
check(worldSource.includes('return saved === "first" ? "first" : "third"'), "saved view mode defaults to third-person");
check(worldSource.includes("swingMsFor"), "world3d derives the swing length from the mining cooldown");
check(worldSource.includes("player.swingMs"), "world3d keeps the swing length for drawing the avatar and pickaxe");
check(!worldSource.includes("performance.now() + 240"), "world3d no longer uses a fixed 240ms swing");
check(uiSource.includes("animationDuration"), "ui.js sets the DOM pickaxe swing animation length");
check(uiSource.includes("swingMs = world.swing()"), "ui.js reuses the 3D swing length for the DOM pickaxe");
check(worldSource.includes("Date.now() / 1000"), "respawn countdown reads Unix seconds from the clock");
check(worldSource.includes("respawnSeconds(b.respawnAt, nowSec)"), "countdown uses the seconds helper, not animation time");
check(css.includes("#world-canvas"), "style.css styles the 3D canvas");
check(css.includes("body.view-first #world-crosshair"), "first-person crosshair rule exists");
check(css.includes("body.view-third #pickaxe"), "third-person hides the first-person pickaxe overlay");
check(css.includes("#world-action-hold"), "hold progress style exists");
check(worldSource.includes("function drawFirstPersonPickaxe") && worldSource.includes("drawFirstPersonPickaxe(now)"), "first-person pickaxe is drawn on the canvas");
check(css.includes("body.view-first #pickaxe"), "first-person hides the DOM pickaxe emoji");
check(worldSource.includes("code === \"Space\"") && worldSource.includes("function jump()"), "Space and jump button trigger the jump");
check(worldSource.includes("avatarAlphaFor(mode, cam, player)"), "third-person avatar uses the camera-close fade");
check(worldSource.includes("renderDprFor(w, h, root.devicePixelRatio") && worldSource.includes("avg > 0.022"), "render resolution adapts to frame time and pixel budget");
check(worldSource.includes("isTypingTarget(e.target)"), "typing in the save dialog does not move the player");
check(worldSource.includes('const name = ore ? (language() === "en" ? (ore.NameEn || ore.Name) : ore.Name) : "";'), "near-ore name label follows the selected language");
check(css.includes("env(safe-area-inset-bottom") && css.includes("overscroll-behavior: none"), "mobile safe-area and overscroll styles exist");
check(html.includes("viewport-fit=cover"), "viewport meta enables notch safe-area insets");
check(css.includes("max-height: 460px") && css.includes("orientation: landscape"), "short landscape layout exists");
check(css.includes("#world-jump-btn"), "jump button style exists");
check(css.includes("#world-touch-hint:not(.dismissed)"), "touch hint shows only before first touch");
check(css.includes("#world-joy { width: 128px; height: 128px; }") && css.includes("#world-action { width: 94px; height: 94px;"), "coarse pointers get larger touch targets");
check(worldSource.includes("initialRenderScale({") && worldSource.includes("navigator.deviceMemory"), "low-end devices start with a lower render scale");
check(uiSource.includes("dismissTouchHint") && uiSource.includes('classList.add("dismissed")'), "first touch dismisses the mobile hint");

// --- stage 7 world polish -------------------------------------------
eq(lobby.stalls.map(function (s) { return s.key; }).join(","), "sell,pickaxe,bag,rebirth,pet", "lobby has five vendor stalls");
for (const stall of lobby.stalls) {
  const pad = padByKey[stall.key];
  check(pad != null, stall.key + " stall pad exists");
  if (!pad) continue;
  eq(stall.x, pad.x, stall.key + " stall sits on pad x");
  eq(stall.z, pad.z, stall.key + " stall sits on pad z");
  eq(stall.color, pad.color, stall.key + " stall uses pad color");
  eq(pad.labelY, 4.75, stall.key + " label is raised above the stall roof");
  check(lobby.lamps.some(function (l) { return l.color === pad.color && l.radius > 0; }), stall.key + " stall lantern adds a colored lamp");
}
eq(lobby.gates.map(function (g) { return g.key; }).join(","), "mine,deep,lava,frost", "lobby has four gate arches");
for (const gate of lobby.gates) {
  const pad = padByKey[gate.key];
  check(pad != null, gate.key + " gate pad exists");
  if (!pad) continue;
  eq(gate.x, pad.x, gate.key + " gate arch sits on pad x");
  eq(gate.z, pad.z, gate.key + " gate arch sits on pad z");
  check(gate.span > 1 && gate.height > 2, gate.key + " gate arch has a usable size");
  check(pad.labelY > gate.height, gate.key + " label sits above the gate arch");
}
eq(lobby.paths.length, 11, "lobby has walkway and shop branch paths");
for (const path of lobby.paths) {
  check(path.x - path.sx / 2 >= lobby.bounds.minX && path.x + path.sx / 2 <= lobby.bounds.maxX, "lobby path fits x bounds");
  check(path.z - path.sz / 2 >= lobby.bounds.minZ && path.z + path.sz / 2 <= lobby.bounds.maxZ, "lobby path fits z bounds");
}
eq(lobby.signs.length, 1, "lobby has one mine sign");
if (lobby.signs[0]) {
  eq(lobby.signs[0].text, "DEEP MINE", "lobby sign names the mine");
  check(lobby.signs[0].y > 6, "lobby sign hangs high on the back wall");
}
check(lobby.lamps.length > 8, "lobby lanterns add lamps beyond the wall lights");
eq(P.buildLayout(Config, "Lobby", "en").stalls.length, 5, "English lobby still builds stalls");
for (const id of Object.keys(expectedRooms)) {
  const room = P.buildLayout(Config, id);
  eq(room.ribs.length, 6, id + " room has three wall ribs per side");
  eq(room.pathEdges.length, 2, id + " room has two wall path edges");
  check(room.entryPath && room.entryPath.z0 > room.entryPath.z1, id + " room entry path runs from entrance to ore rows");
  for (const rib of room.ribs) {
    check(Math.abs(rib.x) < room.bounds.maxX, id + " wall rib fits x bounds");
    check(rib.z > room.bounds.minZ && rib.z < room.bounds.maxZ, id + " wall rib fits z bounds");
  }
  for (const edge of room.pathEdges) {
    check(Math.abs(edge.x) < room.bounds.maxX, id + " path edge fits x bounds");
    check(edge.z0 > edge.z1, id + " path edge runs forward");
  }
  if (expectedRooms[id].chest) {
    check(room.chestPath != null, id + " chest path exists when chest exists");
    if (room.chestPath) {
      eq(room.chestPath.x1, room.chest.x, id + " chest path ends at chest x");
      eq(room.chestPath.z, room.chest.z, id + " chest path runs at chest z");
    }
  } else {
    eq(room.chestPath, null, "Main Mine has no chest path");
  }
}
check(worldSource.includes("function addVendorStall") && worldSource.includes("addLobbyStructures(faces)"), "world3d renders lobby stalls");
check(worldSource.includes("function addGateArch") && worldSource.includes("function addPathBoxes"), "world3d renders gate arches and paths");
check(worldSource.includes("function addArchitectureBoxes") && worldSource.includes("addArchitectureBoxes(faces)"), "world3d renders mine architecture");
check(worldSource.includes("lamp.color || layout.lamp") && worldSource.includes("lamp.radius || 2.6"), "overlay glows use colored lantern lamps");
check(worldSource.includes("pad.labelY || 1.7"), "pad labels use raised labelY");
check(worldSource.includes("for (const sign of layout.signs || [])"), "lobby signs are drawn as pills");
check(worldSource.includes("function isPortraitViewport") && worldSource.includes("w * 0.625"), "portrait viewport widens the camera lens");
check(worldSource.includes("function fitPortraitLabel") && worldSource.includes("portraitLabelRects"), "portrait labels fit inside the screen and stack below the HUD");
check(worldSource.includes("function measureLabelSafeTop") && worldSource.includes(".status-panel, .objective-panel, .bag-panel"), "portrait labels measure the top HUD cards");
check(worldSource.includes("pp.x < 0 || pp.x > lastSize.w"), "portrait mode drops labels for off-screen targets");

console.log("WORLD 3D TESTS PASSED: " + passed);

// --- lobby vendor station visual contract ---------------------------
const serverMainSource = fs.readFileSync(path.join(ROOT, "src", "Main.lua"), "utf8");
check(serverMainSource.includes('stall.Name = cfg.name .. "Vendor"'), "service stations create named vendor stalls");
check(serverMainSource.includes('cfg.vendor and Enum.Material.Slate or Enum.Material.Neon'), "vendor floors use subdued slate instead of neon");
check(serverMainSource.includes('promptAnchor = Instance.new("Attachment")'), "vendor interaction prompt uses an attachment anchor");
check(serverMainSource.includes('promptAnchor.Parent = pad') && serverMainSource.includes('prompt.Parent = promptAnchor'), "station prompt is attached to the elevated pad anchor");
check(serverMainSource.includes('(hrp.Position - cfg.pos).Magnitude > STATION_MAX_DISTANCE'), "vendor prompt keeps server-side distance validation");
for (const stationName of ["Sell", "Pickaxe", "Bag", "Rebirth"]) {
  check(serverMainSource.includes('name = "' + stationName + '", vendor = true'), stationName + " station enables vendor visuals");
}


