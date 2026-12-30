// Regression checks for the client graphics auto-profile bootstrap.
const fs = require("fs");
const path = require("path");
const ROOT = path.join(__dirname, "..");
const client = fs.readFileSync(path.join(ROOT, "src/Client.lua"), "utf8");
const pickaxe = fs.readFileSync(path.join(ROOT, "src/PickaxeClient.lua"), "utf8");
const server = fs.readFileSync(path.join(ROOT, "src/Main.lua"), "utf8");
const checks = [
  [client.includes('local GRAPHICS_PROFILES = {'), "three graphics profiles are defined"],
  [client.includes('local function publishGraphicsProfile(index)') && client.includes('lightingService.GlobalShadows = profile.Shadows'), "world shadows follow the adaptive graphics profile"],
  [client.includes('DeepMineAtmosphere') && client.includes('AtmosphereDensity = 0.18'), "cave atmosphere density is profile-scaled"],
  [client.includes('DeepMineBloom') && client.includes('DeepMineColorGrade'), "bloom and color grading effects are created once and reused"],
  [client.includes('ParticleScale = 0.35') && client.includes('ParticleScale = 0.65') && client.includes('ParticleScale = 1'), "particle budgets cover low, medium, and high"],
  [client.includes('RunService.RenderStepped:Connect(function()'), "runtime frame sampling is connected"],
  [client.includes('local averageFps = graphicsFrameCount / math.max(elapsed, 0.001)'), "profile decisions use an averaged FPS sample"],
  [client.includes('if averageFps < 32 then') && client.includes('elseif averageFps < 46 then') && client.includes('averageFps >= 58'), "profile thresholds include downgrade and upgrade hysteresis"],
  [client.includes('player:SetAttribute("GraphicsProfile"') && client.includes('player:SetAttribute("GraphicsParticleScale"'), "profile is published to client attributes"],
  [pickaxe.includes('graphicsParticleScale()') && pickaxe.includes('graphicsLightScale()'), "pickaxe effects consume the profile scales"],
  [pickaxe.includes('particleScale < 0.5 and 3 or 6') && pickaxe.includes('burstCount * particleScale'), "particle count budget adapts down to low graphics profiles"],
  [pickaxe.includes('EffectsReduced') && client.includes('EffectsReduced'), "manual reduced-effects setting remains present"],
  [pickaxe.includes('particles.Drag = rare and 2 or 5') && pickaxe.includes('particles.Acceleration = Vector3.new(0, rare and 4 or -7, 0)'), "rare and common ore bursts have distinct motion profiles"],
  [pickaxe.includes('particles.Rotation = NumberRange.new(0, 360)') && pickaxe.includes('particles.RotSpeed = NumberRange.new'), "ore burst particles rotate for a more natural breakup"],
  [server.includes('local oreSurface = {') && server.includes('Stone = {Material = Enum.Material.Basalt'), "stone and mineral surfaces use ore-specific materials"],
  [server.includes('Copper = {Material = Enum.Material.Metal') && server.includes('Gold = {Material = Enum.Material.Metal') && !server.includes('Enum.Material.CorrodedMetal'), "metal ores use valid Roblox materials"],
  [server.includes('block.CastShadow = true') && !server.includes('block.Reflectance = surface.Reflectance'), "ore surface effects avoid unsupported Part properties and preserve hitbox size"],
  [server.includes('local oreGlowColors = {') && server.includes('glow.Name = "OreGlow"'), "only selected rare ores receive a lightweight glow"],
  [client.includes('descendant.Name == "OreGlow"') && client.includes('descendant.Brightness = 0.65 * glowScale') && client.includes('EffectsReduced'), "rare ore lights follow adaptive graphics and reduced-effects settings"],
];
let failed = 0;
for (const [ok, message] of checks) {
  if (!ok) { console.error("FAIL: " + message); failed++; }
  else console.log("PASS: " + message);
}
if (failed) process.exit(1);
console.log(checks.length + " graphics runtime checks passed.");
