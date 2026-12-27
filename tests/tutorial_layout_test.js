const fs = require("fs");
const assert = require("assert");
const source = fs.readFileSync("src/Client.lua", "utf8");

assert(source.includes("local function updateTutorialLayout()"), "responsive tutorial layout helper exists");
assert(source.includes("if width >= 988 then"), "wide screens keep the centered tutorial");
assert(source.includes("UDim2.fromOffset(296, 96)"), "medium screens move tutorial to the right of the status panel");
assert(source.includes("touchLayout and 270 or 450"), "narrow screens place tutorial below the status/buttons");
assert(source.includes("tutorialText.TextWrapped = false"), "tutorial task remains a single line to preserve existing HUD behavior");
assert(source.includes("tutorialSkip.Position = UDim2.fromOffset(frameWidth - 102, 11)"), "skip button follows responsive frame width");

console.log("tutorial layout source checks passed");
