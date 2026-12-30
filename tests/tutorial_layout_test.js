const fs = require("fs");
const assert = require("assert");
const source = fs.readFileSync("src/Client.lua", "utf8");

assert(source.includes("local function updateTutorialLayout()"), "responsive tutorial layout helper exists");
assert(source.includes("guideBtn.Parent = hudRoot"), "guide button is outside the expandable menu");
assert(source.includes("guideBtn.AnchorPoint = Vector2.new(1, 0)"), "guide button anchors to the upper-right corner");
assert(source.includes("guideBtn.Position = UDim2.new(1, -12, 0, 94)"), "guide button sits below the right-side bag panel");
assert(source.includes("tutorialFrame.AnchorPoint = Vector2.new(1, 0)"), "tutorial card anchors to the upper-right corner");
assert(source.includes("tutorialFrame.Position = UDim2.new(1, -12, 0, 132)"), "tutorial card sits below the guide button");
assert(source.includes("math.max(uiLayout.BagWidth, math.min(360, width - uiLayout.StatusWidth - 48))"), "guide card width adapts to screen and status panel width");
assert(source.includes("UDim2.fromOffset(12, 320)"), "mobile menu keeps its existing vertical position");
assert(source.includes("UDim2.fromOffset(12, 364)"), "mobile action buttons keep their existing vertical position");
assert(source.includes("StatusWidth = touchLayout and 240 or 272"), "mobile status panel uses a compact width");
assert(source.includes("BagWidth = touchLayout and 200 or 228"), "mobile inventory panel uses a compact width");
assert(source.includes("tutorialText.TextWrapped = false"), "tutorial task remains a single line to preserve existing HUD behavior");
assert(source.includes("tutorialSkip.Position = UDim2.fromOffset(frameWidth - 78, 11)"), "skip button follows responsive frame width");

console.log("tutorial layout source checks passed");
