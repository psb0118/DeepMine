/* Deep Mine web preview save-code tests (zero dependency Node).
 * Run: node tests/savecode_test.js
 */
"use strict";

const fs = require("fs");
const path = require("path");
const ROOT = path.join(__dirname, "..");

const Config = require(path.join(ROOT, "web/config.js"));
const Core = require(path.join(ROOT, "web/core.js"));
const SaveCode = require(path.join(ROOT, "web/savecode.js"));

let passed = 0;
let failed = 0;
function check(ok, name) {
  if (ok) passed++;
  else { failed++; console.error("FAIL: " + name); }
}
function eq(actual, expected, name) {
  check(JSON.stringify(actual) === JSON.stringify(expected), name + " (got " + JSON.stringify(actual) + ", expected " + JSON.stringify(expected) + ")");
}

// --- encode/decode basics -------------------------------------------
check(SaveCode.PREFIX === "DEEPMINE1:", "save code prefix is versioned");
check(SaveCode.encode({ Coins: 12 }) === SaveCode.PREFIX + Buffer.from(encodeURIComponent(JSON.stringify({ Coins: 12 })), "binary").toString("base64"), "encode format is prefix + base64 of encoded JSON");

const sample = { Coins: 1234, BagCapacity: 80, Rebirths: 2, Ores: { Stone: 3, Gold: 1 }, Achievements: { FirstMine: true } };
const code = SaveCode.encode(sample);
check(code.indexOf(SaveCode.PREFIX) === 0, "encoded code starts with the prefix");
const decoded = SaveCode.decode(code);
check(decoded.ok === true, "encoded code decodes");
eq(decoded.save, sample, "decoded save matches the input");

const unicode = { Name: "광부 ⛏", Note: "한글 저장" };
eq(SaveCode.decode(SaveCode.encode(unicode)).save, unicode, "unicode values round-trip");
const whitespace = "  \n" + code.slice(0, 20) + "\n" + code.slice(20) + "  ";
eq(SaveCode.decode(whitespace).save, sample, "surrounding and wrapped whitespace is ignored");

// --- real game export/import ---------------------------------------
const game = Core.createGame({ data: null, rng: function () { return 0.1; }, now: function () { return 1000; }, schedule: function () { return 0; }, skipOffline: true });
const data = game.getData();
data.Coins = 777;
data.Rebirths = 1;
data.BagCapacity = 80;
data.Ores.Stone = 4;
const exported = game.exportSave();
const roundTrip = SaveCode.decode(SaveCode.encode(exported));
check(roundTrip.ok, "actual game save encodes and decodes");
const clean = Core.sanitize(roundTrip.save, Config);
eq(clean.Coins, 777, "sanitized import keeps coins");
eq(clean.Rebirths, 1, "sanitized import keeps rebirths");
eq(clean.BagCapacity, 80, "sanitized import keeps bag capacity");
eq(clean.Ores, { Stone: 4 }, "sanitized import keeps ores");

const hostile = Core.sanitize({ Coins: -999, BagCapacity: 999999, Rebirths: "x", Ores: { Stone: -5, Fake: 10 }, UnknownField: "x" }, Config);
check(hostile.Coins >= 0, "sanitize clamps negative coins");
check(hostile.BagCapacity <= 100000, "sanitize clamps bag capacity");
eq(hostile.Rebirths, 0, "sanitize resets a non-number rebirth count");
check(!("UnknownField" in hostile), "sanitize drops unknown fields");
check(hostile.Ores.Fake === undefined, "sanitize drops unknown ore ids");

// --- invalid input ---------------------------------------------------
const bad = [
  [undefined, "missing"],
  ["", "empty"],
  ["   ", "blank"],
  [123, "number"],
  ["HELLO", "wrong prefix"],
  ["DEEPMINE2:" + code.slice(10), "wrong version prefix"],
  [SaveCode.PREFIX, "empty body"],
  [SaveCode.PREFIX + "!!!notbase64!!!", "bad base64"],
  [SaveCode.PREFIX + Buffer.from("not json", "binary").toString("base64"), "bad json"],
  [SaveCode.PREFIX + Buffer.from(encodeURIComponent("[1,2,3]"), "binary").toString("base64"), "array json"],
  [SaveCode.PREFIX + Buffer.from(encodeURIComponent("null"), "binary").toString("base64"), "null json"],
  [SaveCode.PREFIX + Buffer.from(encodeURIComponent("\"text\""), "binary").toString("base64"), "string json"],
  [SaveCode.PREFIX + "A".repeat(SaveCode.MAX_CODE_LENGTH), "too long"],
];
for (const [input, label] of bad) {
  const res = SaveCode.decode(input);
  check(res.ok === false && typeof res.error === "string" && res.error.length > 0, "invalid code rejected: " + label);
}
let threw = false;
try { SaveCode.encode(null); } catch (e) { threw = true; }
check(threw, "encode throws when there is no save");
threw = false;
try { SaveCode.encode([1, 2]); } catch (e) { threw = true; }
check(threw, "encode rejects arrays");
threw = false;
try { SaveCode.encode("text"); } catch (e) { threw = true; }
check(threw, "encode rejects strings");

// --- page wiring and UI flow ----------------------------------------
const html = fs.readFileSync(path.join(ROOT, "index.html"), "utf8");
const ui = fs.readFileSync(path.join(ROOT, "web/ui.js"), "utf8");
const css = fs.readFileSync(path.join(ROOT, "web/style.css"), "utf8");
check(html.includes('<script src="web/savecode.js"></script>'), "index.html loads savecode.js");
check(html.indexOf("web/savecode.js") < html.indexOf("web/ui.js"), "savecode.js loads before ui.js");
check(!/<script[^>]+src="https?:\/\//.test(html), "web preview stays CDN-free");
for (const id of ["save-export", "save-import", "save-reset", "save-dialog", "save-dialog-title", "save-dialog-note", "save-dialog-text", "save-dialog-error", "save-dialog-copy", "save-dialog-apply", "save-dialog-close"]) {
  check(ui.includes('id="' + id + '"') || ui.includes('#' + '"' + id + '"'), "ui.js creates #" + id);
}
for (const text of ["저장 코드 내보내기", "저장 코드 불러오기", "진행 초기화", "Deep Mine 저장 코드가 아닙니다."]) {
  check(ui.includes(text) || fs.readFileSync(path.join(ROOT, "web/savecode.js"), "utf8").includes(text), "save tool text exists: " + text);
}
for (const call of ["SaveCode.encode(core.exportSave(), lang)", "SaveCode.decode(el.saveDialogText.value, lang)", "saveDisabled = true", "localStorage.removeItem(SAVE_KEY)", "location.reload()", "navigator.clipboard.writeText(text)"]) {
  check(ui.includes(call), "web/ui.js uses " + call);
}
check(ui.includes("if (!core || saveDisabled) return;"), "autosave stops after reset or import starts");
check(css.includes("#save-dialog-actions") && css.includes("user-select: text"), "save dialog styles exist");
check(css.includes(".web-tool-btn"), "settings save buttons are styled");

// --- English save codes ---------------------------------------------
check(SaveCode.decode("HELLO", "en").error === "Not a Deep Mine save code.", "English wrong-prefix error");
check(SaveCode.decode("", "en").error === "Enter a save code.", "English empty-code error");
check(SaveCode.decode(code, "en").ok === true, "English decode still accepts a valid code");
let enEncodeError = "";
try { SaveCode.encode(null, "en"); } catch (e) { enEncodeError = e.message; }
check(enEncodeError === "No save data.", "English encode error message");
check(ui.includes("saveDialog.title") || ui.includes("SaveDialog"), "save dialog localizes through ui language helpers");

console.log("SAVE CODE TESTS " + (failed === 0 ? "PASSED" : "FAILED") + ": " + passed + " passed, " + failed + " failed");
process.exit(failed === 0 ? 0 : 1);
