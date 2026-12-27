const fs = require("fs");
const assert = require("assert");
const source = fs.readFileSync("src/Client.lua", "utf8");

assert(source.includes("local function updateTutorialLayout()"), "responsive tutorial layout helper exists");
assert(source.includes("if touchLayout then"), "touch devices use the dedicated mobile tutorial layout");
assert(source.includes("elseif width >= 988 then"), "wide desktop screens keep the centered tutorial");
assert(source.includes("UDim2.new(0.5, 0, 1, -64)"), "medium screens move tutorial below the top HUD panels");
assert(source.includes("UDim2.fromOffset(12, 266)"), "mobile tutorial sits below the status panel");
assert(source.includes("UDim2.fromOffset(12, 320)"), "mobile menu sits below the tutorial");
assert(source.includes("UDim2.fromOffset(12, 364)"), "mobile action buttons sit below the menu");
assert(source.includes("local STATUS_PANEL_WIDTH = touchLayout and 240 or 272"), "mobile status panel uses a compact width");
assert(source.includes("local BAG_PANEL_WIDTH = touchLayout and 200 or 228"), "mobile inventory panel uses a compact width");
assert(source.includes("tutorialText.TextWrapped = false"), "tutorial task remains a single line to preserve existing HUD behavior");
assert(source.includes("tutorialSkip.Position = UDim2.fromOffset(frameWidth - 102, 11)"), "skip button follows responsive frame width");

console.log("tutorial layout source checks passed");
