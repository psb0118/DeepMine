/* Checks for release/game-page assets and web preview page accessibility/meta. */
const fs = require("fs");
const path = require("path");
const ROOT = path.join(__dirname, "..");

let passed = 0;
function eq(actual, expected, msg) {
  passed++;
  if (actual !== expected) {
    throw new Error("FAIL: " + msg + " (expected " + JSON.stringify(expected) + ", got " + JSON.stringify(actual) + ")");
  }
}
function check(cond, msg) {
  passed++;
  if (!cond) throw new Error("FAIL: " + msg);
}
function read(rel) { return fs.readFileSync(path.join(ROOT, rel), "utf8"); }

function pngSize(buf) {
  check(buf.slice(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])), "icon is a PNG");
  return { width: buf.readUInt32BE(16), height: buf.readUInt32BE(20) };
}

function jpegSize(buf) {
  check(buf[0] === 0xFF && buf[1] === 0xD8, "thumbnail is a JPEG");
  let i = 2;
  while (i + 8 < buf.length) {
    if (buf[i] !== 0xFF) { i++; continue; }
    while (i < buf.length && buf[i] === 0xFF) i++;
    const marker = buf[i++];
    if (marker === 0xD8 || marker === 0xD9 || marker === 0x01 || (marker >= 0xD0 && marker <= 0xD7)) continue;
    const len = buf.readUInt16BE(i);
    if ((marker >= 0xC0 && marker <= 0xC3) || (marker >= 0xC5 && marker <= 0xC7) || (marker >= 0xC9 && marker <= 0xCB) || (marker >= 0xCD && marker <= 0xCF)) {
      return { height: buf.readUInt16BE(i + 3), width: buf.readUInt16BE(i + 5) };
    }
    i += len;
  }
  return null;
}

// --- web preview page meta and accessibility ------------------------
const html = read("index.html");
check(html.includes('<meta name="theme-color" content="#0b1220">'), "index.html has theme-color");
check(html.includes('<meta property="og:title" content="Deep Mine — 웹 미리보기">'), "index.html has og:title");
check(html.includes('property="og:description"'), "index.html has og:description");
check(html.includes('property="og:image" content="https://psb0118.github.io/DeepMine/release/thumbnail.jpg"'), "index.html shares the release thumbnail");
check(html.includes('property="og:image:width" content="1920"') && html.includes('property="og:image:height" content="1080"'), "og:image declares thumbnail size");
check(html.includes('<meta name="twitter:card" content="summary_large_image">'), "index.html has twitter card");
check(html.includes('<meta name="twitter:image" content="https://psb0118.github.io/DeepMine/release/thumbnail.jpg"'), "twitter card uses release thumbnail");
check(html.includes('id="world-canvas" aria-label="3D 게임 화면" aria-describedby="world-hint"'), "canvas points to the control hint");
check(html.includes('id="world-view-btn" type="button" aria-label="3인칭 시점으로 전환" aria-keyshortcuts="V"'), "view button declares V shortcut with a meaningful fallback label");
check(html.includes('id="world-jump-btn" type="button" aria-label="점프" aria-keyshortcuts="Space"'), "jump button declares Space shortcut");
check(html.includes('id="world-action" type="button" aria-label="상호작용" aria-keyshortcuts="E"'), "action button declares E shortcut");

const ui = read("web/ui.js");
check(ui.includes('<div id="toast" class="toast" role="status" aria-live="polite" aria-atomic="true" hidden></div>'), "toast is a polite live region");
const css = read("web/style.css");
check(css.includes("button:focus-visible") && css.includes("outline: 3px solid #ffc860;"), "buttons show a visible keyboard focus outline");
check(css.includes("@media (prefers-reduced-motion: reduce)"), "reduced motion media query is kept");

// --- release assets --------------------------------------------------
const icon = fs.readFileSync(path.join(ROOT, "release/icon.png"));
const iconSize = pngSize(icon);
eq(iconSize.width, 512, "icon width is 512");
eq(iconSize.height, 512, "icon height is 512");
check(icon.length <= 3 * 1024 * 1024, "icon is under 3 MB");

const thumb = fs.readFileSync(path.join(ROOT, "release/thumbnail.jpg"));
const thumbSize = jpegSize(thumb);
check(thumbSize !== null, "thumbnail size can be read");
eq(thumbSize.width, 1920, "thumbnail width is 1920");
eq(thumbSize.height, 1080, "thumbnail height is 1080");
check(thumb.length <= 3 * 1024 * 1024, "thumbnail is under 3 MB");

const ko = read("release/game_description_ko.txt").trim();
const en = read("release/game_description_en.txt").trim();
check(ko.length >= 100 && ko.length <= 1000, "Korean description fits the 1000 character limit");
check(en.length >= 100 && en.length <= 1000, "English description fits the 1000 character limit");
check(ko.includes("Deep Mine") && ko.includes("환생"), "Korean description names the game and rebirth");
check(en.includes("Deep Mine") && en.includes("Korean and English"), "English description names the game and notes Korean and English support");
check(ko.includes("English"), "Korean description notes English support");

const page = read("release/GAME_PAGE.md");
for (const name of ["icon.png", "thumbnail.jpg", "game_description_ko.txt", "game_description_en.txt", "PRIVATE_TEST.md"]) {
  check(page.includes(name), "GAME_PAGE.md references " + name);
}
check(page.includes("1,000자"), "GAME_PAGE.md explains the description limit");
check(page.includes("영어 지원 결정") && page.includes("Language") && page.includes("T10"), "GAME_PAGE.md records the English support decision and test");

const privateTest = read("release/PRIVATE_TEST.md");
for (const part of ["계정 A", "계정 B", "early testers", "Playtest", "D8", "P1", "T10", "English"]) {
  check(privateTest.includes(part), "PRIVATE_TEST.md covers " + part);
}

console.log("RELEASE TESTS PASSED: " + passed);
