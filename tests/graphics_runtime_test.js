// Regression checks for the client graphics auto-profile bootstrap.
const fs = require("fs");
const path = require("path");
const ROOT = path.join(__dirname, "..");
const client = fs.readFileSync(path.join(ROOT, "src/Client.lua"), "utf8");
const pickaxe = fs.readFileSync(path.join(ROOT, "src/PickaxeClient.lua"), "utf8");
const server = fs.readFileSync(path.join(ROOT, "src/Main.lua"), "utf8");
const mocks = fs.readFileSync(path.join(ROOT, "tests/mocks.lua"), "utf8");
const place = fs.readFileSync(path.join(ROOT, "DeepMine_PC_Mobile_Ore_Effects.rbxlx"), "utf8");
const snapshot = JSON.parse(fs.readFileSync(path.join(ROOT, "tests/roblox_api_snapshot.json"), "utf8"));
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
  [pickaxe.includes('rare and 1.15 or 0.7') && pickaxe.includes('rare and 12 or 13'), "rare and common ore bursts have distinct lifetime and speed"],
  [pickaxe.includes('NumberSequenceKeypoint.new(0.65, rare and 0.18 or 0.45)'), "rare ore particles remain visible longer during their fade"],
  [server.includes('local oreSurface = {') && server.includes('Stone = {Material = Enum.Material.Basalt'), "stone and mineral surfaces use ore-specific materials"],
  [server.includes('Copper = {Material = Enum.Material.Metal') && server.includes('Gold = {Material = Enum.Material.Metal') && !server.includes('Enum.Material.CorrodedMetal'), "metal ores use valid Roblox materials"],
  [server.includes('block.CastShadow = true') && server.includes('block.Reflectance = surface.Reflectance') && server.includes('pcall(function()'), "ore reflectance is applied safely without changing hitbox size"],
  [server.includes('local oreGlowColors = {') && server.includes('glow.Name = "OreGlow"'), "only selected rare ores receive a lightweight glow"],
  [client.includes('updateOreGlowSettings()') && client.includes('workspace.DescendantAdded:Connect(function(descendant)') && client.includes('GetAttributeChangedSignal("EffectsReduced")'), "existing and newly spawned rare ore lights follow live graphics settings"],
  [client.includes('local function applyOreGlowSetting(light)') && client.includes('light.Enabled = glowScale > 0.05') && client.includes('applyOreGlowSetting(descendant)'), "one helper owns ore glow scaling and enabled state"],
  [client.includes('glowScale = 0') && client.includes('inst:IsA("PointLight") and inst.Name ~= "OreGlow"'), "reduced effects disable ore glow without a second PointLight owner"],
  [client.includes('lightingService.GlobalShadows = profile.Shadows and not reduced') && client.includes('lightingService.ShadowSoftness = reduced and 0 or profile.ShadowSoftness'), "reduced effects change world shadow settings with the profile"],
  [client.includes('atmosphere.Density = reduced and 0.04 or profile.AtmosphereDensity') && client.includes('atmosphere.Haze = reduced and 0.15 or profile.AtmosphereHaze') && client.includes('atmosphere.Glare = reduced and 0 or profile.BloomIntensity * 0.35'), "reduced effects lower atmosphere density, haze, and glare"],
  [client.includes('bloom.Enabled = not reduced') && client.includes('bloom.Intensity = reduced and 0 or profile.BloomIntensity') && client.includes('colorGrade.Enabled = not reduced') && client.includes('colorGrade.Contrast = reduced and 0 or profile.ColorContrast'), "reduced effects disable bloom and color grading"],
  [client.includes('GetAttributeChangedSignal("EffectsReduced"):Connect(function()') && client.includes('publishGraphicsProfile(graphicsProfileIndex)'), "changing reduced effects republishes the graphics profile"],
  [mocks.includes('Lighting = true') && mocks.includes('Atmosphere = true') && mocks.includes('BloomEffect = true') && mocks.includes('ColorCorrectionEffect = true'), "test mocks include Lighting and post-processing effect classes"],
  [snapshot.details && snapshot.details.Lighting && snapshot.details.Atmosphere && snapshot.details.BloomEffect && snapshot.details.ColorCorrectionEffect, "Roblox API snapshot covers Lighting and post-processing effect classes"],
  [client.includes('AmbientScale = 0, ShaftTransparency = 1') && client.includes('AmbientScale = 0.5, ShaftTransparency = 0.96') && client.includes('AmbientScale = 1, ShaftTransparency = 0.93'), "graphics profiles scale ambient particles and light shafts"],
  [client.includes('shaft.Name = "LightShaft"') && client.includes('Enum.PartType.Cylinder') && client.includes('shaft.CanQuery = false') && client.includes('shaft.CastShadow = false'), "lamps get local-only translucent light shaft parts"],
  [client.includes('DeepMineAmbientHost') && client.includes('AmbientParticles') && client.includes('AmbientSmoke') && client.includes('emitter.Rate = 20 * scale') && client.includes('emitter.Rate = 18 * scale') && client.includes('smoke.Rate = 5 * scale') && client.includes('emitter.Rate = 12 * scale'), "area ambient particles cover dust, embers, smoke, and snow"],
  [client.includes('light:GetAttribute("GraphicsBaseBrightness")') && client.includes('light.Brightness = baseBrightness * lightScale') && client.includes('light.Enabled = not reduced'), "world lamps and exploration lights follow the graphics light budget"],
  [client.includes('not (world and inst:IsDescendantOf(world))') && client.includes('updateWorldLights()'), "world lights have one owner separate from the settings sweep"],
  [client.includes('GetAttributeChangedSignal("GraphicsArea"):Connect(applyAmbientParticles)') && client.includes('player:SetAttribute("GraphicsArea"'), "area changes update ambient particles"],
  [client.includes('ensureLampShaft(descendant.Parent)') && client.includes('ensureLampShaft(descendant)'), "new lamps and their lights receive shafts and budgets"],
  [client.includes('AmbientScale = 0, ShaftTransparency = 1, LampShadows = false') && client.includes('AmbientScale = 0.5, ShaftTransparency = 0.96, LampShadows = false') && client.includes('AmbientScale = 1, ShaftTransparency = 0.93, LampShadows = true'), "lamp shadows are limited to the High profile"],
  [client.includes('local castShadows = profile.LampShadows == true and not reduced') && client.includes('light.Shadows = castShadows and gfx.ShadowLights[light] == true'), "world lights apply lamp shadows through the shared budget"],
  [client.includes('gfx.ShadowByKind[lamp.Name] = light') && client.includes('lamp.Name == "MineLamp"') && client.includes('lamp.Name == "DeepLamp"') && client.includes('lamp.Name == "LavaLamp"') && client.includes('lamp.Name == "FrostLamp"') && client.includes('lamp.CastShadow = false'), "one main lamp per mine casts shadows on High"],
  [client.includes('LampShadows = false, EnvironmentDiffuseScale = 0.25, EnvironmentSpecularScale = 0.10') && client.includes('LampShadows = false, EnvironmentDiffuseScale = 0.45, EnvironmentSpecularScale = 0.22') && client.includes('LampShadows = true, EnvironmentDiffuseScale = 0.65, EnvironmentSpecularScale = 0.35'), "environment diffuse and specular scales follow each graphics profile"],
  [client.includes('lightingService.EnvironmentDiffuseScale = reduced and 0.10 or profile.EnvironmentDiffuseScale') && client.includes('lightingService.EnvironmentSpecularScale = reduced and 0.04 or profile.EnvironmentSpecularScale'), "reduced effects lower environment diffuse and specular scales"],
  [mocks.includes('"EnvironmentDiffuseScale"') && mocks.includes('"EnvironmentSpecularScale"') && snapshot.details.Lighting, "test mocks and the API snapshot cover environment lighting scales"],
  [client.includes('EnvironmentSpecularScale = 0.10, ReflectanceScale = 0.35, Shadows = false') && client.includes('EnvironmentSpecularScale = 0.22, ReflectanceScale = 0.65, Shadows = true') && client.includes('EnvironmentSpecularScale = 0.35, ReflectanceScale = 1, Shadows = true'), "surface reflectance scale follows each graphics profile"],
  [client.includes('local function updateSurfaceReflections()') && client.includes('player:SetAttribute("GraphicsReflectanceScale", profile.ReflectanceScale)') && client.includes('worldPart.Reflectance = baseReflectance * reflectScale') && client.includes('GetAttributeChangedSignal("GraphicsReflectanceScale"):Connect(updateSurfaceReflections)'), "surface reflections have one profile-scaled owner"],
  [client.includes('gfx.Reflective[descendant] = true') && client.includes('updateSurfaceReflections()') && client.includes('GraphicsBaseReflectance') && mocks.includes('"Reflectance"'), "new reflective parts and test mocks support the surface reflection budget"],
  [client.includes('if not worldPart:IsDescendantOf(workspace) then') && client.includes('gfx.Reflective[worldPart] = nil'), "destroyed parts are dropped from the surface reflection list"],
  [client.includes('local GRAPHICS_ASSETS = {') && client.includes('Sky = { Up = 0, Down = 0, Left = 0, Right = 0, Front = 0, Back = 0 }') && client.includes('Rock = { Color = 0, Normal = 0, Roughness = 0, Metalness = 0 }') && client.includes('ORE_TEXTURE_KINDS'), "surface and sky asset ID slots start empty"],
  [client.includes('local function applyOreMaterialVariant(block)') && client.includes('block.MaterialVariant = variantName') && client.includes('game:GetService("MaterialService")') && !client.includes('SurfaceAppearance'), "ore PBR uses client-local MaterialVariants instead of SurfaceAppearance on Parts"],
  [["98219158332018", "102949345260921", "127517106501821", "96076109654538", "90245540895909", "91778559589645", "110358920144982", "115872791584575", "106864555442043", "116006310123457", "118365842806116", "119409383785537", "91671601500840", "103169613569999", "105431105566332", "75819523204792", "135823611322454", "117531168887348", "73793286345591", "128845328118954", "138751806976652", "95778969741639", "135166700632988", "81642003406035", "123733754772528", "115833721111721", "81418042384760", "117714674850411"].every((id) => client.includes(id)), "all 28 PBR map IDs are configured"],
  [["112056338231037", "79124020762590", "113793109793024", "119244761651641", "136383780589674", "93371555008477"].every((id) => client.includes(id)), "all six skybox face IDs are configured"],
  [place.includes('<Item class="MaterialService">') && ["DeepMine_Rock", "DeepMine_Metal", "DeepMine_Crystal", "DeepMine_Ruby", "DeepMine_Diamond", "DeepMine_Sapphire", "DeepMine_Gold"].every((name) => place.includes('<string name="Name">' + name + '</string>')) && place.includes('<token name="BaseMaterial">788</token>') && place.includes('<token name="BaseMaterial">1088</token>') && place.includes('<token name="BaseMaterial">288</token>'), "place contains seven MaterialVariants with correct base material categories"],
  [place.includes('<Content name="ColorMap"><url>rbxassetid://98219158332018</url></Content>') && place.includes('<Content name="MetalnessMap"><url>rbxassetid://117714674850411</url></Content>'), "place stores MaterialVariant PBR content IDs"],
  [client.includes('local function applySky()') && client.includes('if not (upMap and downMap and leftMap and rightMap and frontMap and backMap) then') && client.includes('lightingService:FindFirstChild("DeepMineSky")') && client.includes('existing.SkyboxUp = upMap') && client.includes('existing.SkyboxBk = backMap'), "the sky stays off until all six face IDs are set"],
  [client.includes('if descendant:GetAttribute("OreId") ~= nil then') && client.includes('applySurfaceAppearance(descendant)') && client.includes('applySky()') && mocks.includes('Sky = true') && mocks.includes('SurfaceAppearance = true') && snapshot.details.Sky && snapshot.details.SurfaceAppearance, "new ores and test mocks support the surface and sky asset slots"],
  [["Rock", "Metal", "Crystal", "Ruby", "Diamond", "Sapphire", "Emerald", "Amethyst", "Gold"].every((name) => client.includes(name + ' = { Color = 0, Normal = 0, Roughness = 0, Metalness = 0 }')) && ['Ruby = "Ruby"', 'Diamond = "Diamond"', 'Sapphire = "Sapphire"', 'Gold = "Gold"'].every((pair) => client.includes(pair)) && !client.includes('Emerald = "Emerald"') && !client.includes('Amethyst = "Amethyst"'), "nine surface texture slots exist and unused gem slots stay unmapped"],
];
let failed = 0;
for (const [ok, message] of checks) {
  if (!ok) { console.error("FAIL: " + message); failed++; }
  else console.log("PASS: " + message);
}
if (failed) process.exit(1);
console.log(checks.length + " graphics runtime checks passed.");
