-- Deep Mine: 화면 UI (상태/목표 패널, 가방 목록, 판매·강화 버튼, 길 안내 빛 기둥, 알림)
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local touchLayout = UserInputService.TouchEnabled == true
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local Config = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))

local PANEL_BG = Color3.fromRGB(20, 26, 38)
local PANEL_ROW = Color3.fromRGB(36, 45, 61)
local DIVIDER_COLOR = Color3.fromRGB(72, 90, 114)
local STROKE_COLOR = Color3.fromRGB(84, 142, 196)
local ACCENT = Color3.fromRGB(255, 198, 86)
local TEXT_COLOR = Color3.fromRGB(238, 243, 250)
local MUTED = Color3.fromRGB(152, 166, 188)
local GOLD = Color3.fromRGB(255, 214, 102)
local VIOLET = Color3.fromRGB(188, 146, 255)
local GREEN = Color3.fromRGB(92, 224, 162)
local DISABLED_TOP = Color3.fromRGB(76, 84, 100)
local DISABLED_BOTTOM = Color3.fromRGB(44, 52, 66)
local BUTTON_BORDER = Color3.fromRGB(10, 14, 22)

local DEFAULTS = Config.DEFAULT_DATA
local FIRST_QUEST = Config.QUESTS[1]
-- 첫 서버 상태가 오기 전에는 기기 언어를 사용하고, 서버가 저장 언어를 보내면 즉시 교체한다.
local languageReady = player:GetAttribute("LanguageReady") == true
local initialLanguage = player:GetAttribute("Language")
if initialLanguage ~= "ko" and initialLanguage ~= "en" then
    local locale = string.lower(tostring(player.LocaleId or ""))
    initialLanguage = string.sub(locale, 1, 2) == "en" and "en" or DEFAULTS.Language
end
local language = Config.normalizeLanguage(initialLanguage)
local function pick(ko, en)
    if language == "en" then return en end
    return ko
end

-- 같은 값을 다시 쓰지 않는다. Roblox는 값이 같아도 변경 신호를 보낼 수 있어 그래픽 재계산을 막는다.
local function setPlayerAttributeIfChanged(name, value)
    if player:GetAttribute(name) ~= value then
        player:SetAttribute(name, value)
    end
end
-- 정의 표에 있는 한국어/영어 문구 중 현재 언어의 것을 고른다.
local function defText(def, field)
    if language == "en" then return def[field .. "En"] or def[field] end
    return def[field]
end

-- 현재 공격력에 맞는 곡괭이 이름과 단계(1부터 시작)를 찾는다.
local function pickaxeTierInfo(power)
    local powerValue = tonumber(power) or DEFAULTS.PickaxePower
    local tiers = Config.PICKAXE_TIERS
    local index = 1
    for i, tier in ipairs(tiers) do
        if powerValue >= tier.Power then index = i end
    end
    return tiers[index], index, #tiers
end

-- 바로 위 공격력 줄이 이미 "곡괭이"를 말하므로 이름과 단계만 적는다.
local function pickaxeInfoText(power)
    local tier, index, total = pickaxeTierInfo(power)
    local name = defText(tier, "Name")
    if language == "en" then
        return name .. " · Lv " .. index .. "/" .. total
    end
    return name .. " · " .. index .. "/" .. total .. "단계"
end

-- 현재 위치, 캘 수 있는 광물, 다음 구역 조건을 문구로 만든다.
local function areaInfoTexts(areaId, rebirths)
    local areaIndex
    local area
    for i, entry in ipairs(Config.MINE_AREAS) do
        if entry.Id == areaId then
            area = entry
            areaIndex = i
            break
        end
    end
    if not area then
        -- 로비에서는 광물 대신 입장 안내와 아직 안 열린 다음 광산 조건을 보여 준다.
        local nextMine = Config.nextLockedMine(rebirths)
        local nextText
        if nextMine then
            nextText = pick("다음: %s (환생 %d회 필요)", "Next: %s (Rebirth %d required)"):format(defText(nextMine, "Title"), nextMine.Required)
        else
            nextText = pick("모든 광산 입장 가능", "All mines open")
        end
        return {
            area = pick("위치: 로비", "Location: Lobby"),
            ores = pick("광산 입장 발판으로 이동하세요", "Use a mine gate pad to enter"),
            nextArea = nextText,
        }
    end
    local names = {}
    for _, ore in ipairs(Config.ORES) do
        if ore.Depth >= area.MinDepth and ore.Depth <= area.MaxDepth then
            names[#names + 1] = defText(ore, "Name")
        end
    end
    local areaName = pick("위치: ", "Location: ") .. defText(area, "Title")
    local oreText = pick("광물: ", "Ores: ") .. table.concat(names, ", ")
    local nextArea = Config.MINE_AREAS[areaIndex + 1]
    local nextText
    if not nextArea then
        nextText = pick("최종 구역입니다", "Final area")
    else
        local nextName = defText(nextArea, "Title")
        if (tonumber(rebirths) or 0) >= nextArea.Required then
            nextText = pick("다음: %s (입장 가능)", "Next: %s (open)"):format(nextName)
        else
            nextText = pick("다음: %s (환생 %d회 필요)", "Next: %s (Rebirth %d required)"):format(nextName, nextArea.Required)
        end
    end
    return {area = areaName, ores = oreText, nextArea = nextText}
end

local gui = Instance.new("ScreenGui")
gui.Name = "DeepMineHUD"
gui.Enabled = languageReady
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
-- CoreUISafeInsets(기본값): 상단 바와 기기 노치를 피한 안전 영역 안에 UI를 둔다.
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
gui.Parent = player:WaitForChild("PlayerGui")

-- 모든 HUD 요소를 담는 투명 루트. UIScale은 GuiObject인 이 프레임에 붙인다.
local hudRoot = Instance.new("Frame")
hudRoot.Name = "HudRoot"
hudRoot.BackgroundTransparency = 1
hudRoot.Size = UDim2.fromScale(1, 1)
hudRoot.Parent = gui

local uiScale = Instance.new("UIScale")
uiScale.Name = "HudScale"
uiScale.Scale = 1
uiScale.Parent = hudRoot

-- 왼쪽 상태창과 오른쪽 가방창이 겹치지 않도록 화면 폭에 맞춰 HUD 전체를 줄인다.
-- 루트 크기도 1/scale로 키워, 줄인 뒤에도 화면 가장자리에 맞게 배치되도록 한다.
local uiLayout = {
    StatusWidth = touchLayout and 240 or 272,
    BagWidth = touchLayout and 200 or 228,
    ButtonWidth = touchLayout and 74 or 80,
    ButtonHeight = 36,
    ButtonGap = touchLayout and 6 or 6,
    ButtonRowGap = 6,
    StatusHeight = 190,
    ObjectiveWidth = touchLayout and 360 or 420,
    ObjectiveHeight = 78,
    ObjectiveCompactY = 206,
    CompactThreshold = 980,
    QuestStepWidth = touchLayout and 64 or 108,
    QuestTextWidth = touchLayout and 120 or 176,
    QuestRewardX = touchLayout and 142 or 178,
    QuestRewardWidth = touchLayout and 84 or 80,
}
uiLayout.StatusInnerWidth = uiLayout.StatusWidth - 28
uiLayout.BagInnerWidth = uiLayout.BagWidth - 28
uiLayout.BagNextWidth = touchLayout and 84 or 98
uiLayout.BagCountWidth = uiLayout.BagInnerWidth - uiLayout.BagNextWidth - 4
uiLayout.BagRowsTop = 62
uiLayout.BagCollapsedHeight = 86
uiLayout.ButtonX1 = 0
uiLayout.ButtonX2 = uiLayout.ButtonWidth + uiLayout.ButtonGap
uiLayout.ButtonX3 = uiLayout.ButtonX2 * 2
uiLayout.ButtonY2 = uiLayout.ButtonHeight + uiLayout.ButtonRowGap
uiLayout.ButtonY3 = uiLayout.ButtonY2 * 2
uiLayout.ButtonRowWidth = uiLayout.ButtonX3 + uiLayout.ButtonWidth
uiLayout.ButtonRowFits = uiLayout.ButtonRowWidth <= uiLayout.StatusWidth
uiLayout.ButtonGridWidth = uiLayout.ButtonX2 + uiLayout.ButtonWidth
uiLayout.ButtonGridHeight = uiLayout.ButtonY3 + uiLayout.ButtonHeight
uiLayout.RequiredWidth = uiLayout.StatusWidth + uiLayout.BagWidth + 24
uiLayout.Compact = false
uiLayout.VirtualWidth = 1280
uiLayout.VirtualHeight = 720
uiLayout.ToastBottom = 96
uiLayout.HotbarHeight = 72
uiLayout.ShopPanelHeight = 52 + #Config.REBIRTH_SHOP * 46 + 22 + #Config.ABILITIES * 38 + 6
uiLayout.AchievementsPanelHeight = 40 + 46 + 46 + #Config.ACHIEVEMENTS * 46 + 6
uiLayout.CollectionColumns = 2
uiLayout.CollectionWidth = 420
uiLayout.CollectionHeight = 52 + math.ceil(#Config.ORES / uiLayout.CollectionColumns) * 44 + 24
local mineGoalTotal = 0
for _, info in ipairs(Config.MINE_GOAL_AREAS) do
    mineGoalTotal += #(Config.MINE_GOALS[info.Id] or {})
end
uiLayout.MineGoalRowHeight = 60
local MINE_GOALS_PANEL_HEIGHT = 40 + mineGoalTotal * uiLayout.MineGoalRowHeight + 10
-- 일일 목표 4행 아래에 주간 목표 3행과 완주 보너스 줄이 붙는다.
uiLayout.DailyGoalsPanelHeight = 40 + #Config.DAILY_GOALS * 58 + 24 + #Config.WEEKLY_GOALS * 58 + 26
uiLayout.RequiredHeight = 16 + math.max(uiLayout.ShopPanelHeight, uiLayout.AchievementsPanelHeight, uiLayout.CollectionHeight, MINE_GOALS_PANEL_HEIGHT, uiLayout.DailyGoalsPanelHeight)
-- HUD 크기 계산과 카메라 연결은 길잡이 레이아웃 생성 뒤 함께 설정한다.

local function corner(parent, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius)
    c.Parent = parent
    return c
end

local function stroke(parent)
    local s = Instance.new("UIStroke")
    s.Color = STROKE_COLOR
    s.Transparency = 0.05
    s.Thickness = 2
    s.Parent = parent
    return s
end

local buttonStyles = {}

local function setButtonColors(button, topColor, bottomColor)
    local style = buttonStyles[button]
    if not style then return end
    style.Gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, topColor),
        ColorSequenceKeypoint.new(1, bottomColor),
    })
end

-- 모든 TextButton에 세로 그라데이션과 어두운 외곽선을 넣는다.
local function styleButton(button, topColor, bottomColor)
    local gradient = Instance.new("UIGradient")
    gradient.Name = "Shade"
    gradient.Rotation = 90
    gradient.Parent = button
    local outline = Instance.new("UIStroke")
    outline.Name = "Outline"
    outline.Color = BUTTON_BORDER
    outline.Transparency = 0.1
    outline.Thickness = 1.5
    outline.Parent = button
    local buttonCorner = button:FindFirstChildOfClass("UICorner")
    if buttonCorner then buttonCorner.CornerRadius = UDim.new(0, 8) end
    button.TextTruncate = Enum.TextTruncate.AtEnd
    buttonStyles[button] = {Gradient = gradient, Top = topColor, Bottom = bottomColor}
    setButtonColors(button, topColor, bottomColor)
end

local function setButtonEnabled(button, enabled)
    local style = buttonStyles[button]
    if not style then return end
    button.Active = enabled
    button.AutoButtonColor = enabled
    if enabled then
        setButtonColors(button, style.Top, style.Bottom)
        button.TextColor3 = Color3.new(1, 1, 1)
    else
        setButtonColors(button, DISABLED_TOP, DISABLED_BOTTOM)
        button.TextColor3 = Color3.fromRGB(170, 160, 146)
    end
end

-- 버튼의 켜짐/꺼짐 모양이 그대로면 색을 다시 계산하지 않는다.
local buttonEnabledShown = {}
local function showButtonEnabled(button, enabled)
    if buttonEnabledShown[button] ~= enabled then
        buttonEnabledShown[button] = enabled
        setButtonEnabled(button, enabled)
    end
end

local function makeSmallButton(parent, name, text, x, y, width, height)
    local b = Instance.new("TextButton")
    b.Name = name
    b.Position = UDim2.fromOffset(x, y)
    b.Size = UDim2.fromOffset(width, height)
    b.BackgroundColor3 = Color3.fromRGB(58, 50, 42)
    b.AutoButtonColor = true
    b.Text = text
    b.TextSize = 11
    b.Font = Enum.Font.SourceSansBold
    Config.applyKoreanFont(b)
    b.TextColor3 = TEXT_COLOR
    b.Parent = parent
    corner(b, 6)
    styleButton(b, Color3.fromRGB(98, 86, 72), Color3.fromRGB(58, 50, 42))
    return b
end

local function label(parent, name, text, position, size, textSize, color, font, xAlign)
    local l = Instance.new("TextLabel")
    l.Name = name
    l.BackgroundTransparency = 1
    l.Position = position
    l.Size = size
    l.Font = font or Enum.Font.SourceSans
    Config.applyKoreanFont(l)
    l.Text = text
    l.TextSize = textSize
    l.TextColor3 = color
    l.TextXAlignment = xAlign or Enum.TextXAlignment.Left
    l.Parent = parent
    return l
end

local clickSound = Instance.new("Sound")
clickSound.SoundId = "rbxasset://sounds/electronicpingshort.wav"
clickSound.Volume = 0.25
clickSound.PlaybackSpeed = 1.2
clickSound.Parent = SoundService

-- 설정 패널에서 바꾸는 값. 플레이어 속성으로 두어 곡괭이 스크립트도 함께 읽는다.
local soundMuted = false
local effectsReduced = false
local settingsInitialized = false

do
-- 기기 성능에 맞춰 그래픽 효과의 예산을 자동 조절한다.
-- 실제 GPU 모델을 추측하지 않고, 입력 장치·화면 크기와 일정 구간의 렌더 프레임 시간을 사용한다.
local RunService
pcall(function() RunService = game:GetService("RunService") end)
local GRAPHICS_PROFILES = {
    [1] = {Name = "Low", ParticleScale = 0.35, LightScale = 0.35, AmbientScale = 0, ShaftTransparency = 1, VolumetricLightScale = 0, LampShadows = false, EnvironmentDiffuseScale = 0.25, EnvironmentSpecularScale = 0.10, ReflectanceScale = 0.35, Shadows = false, ShadowSoftness = 0, AtmosphereDensity = 0.10, AtmosphereHaze = 0.45, BloomIntensity = 0.04, ColorContrast = 0.025, ColorSaturation = 0.015},
    [2] = {Name = "Medium", ParticleScale = 0.65, LightScale = 0.65, AmbientScale = 0.5, ShaftTransparency = 0.96, VolumetricLightScale = 0.35, LampShadows = false, EnvironmentDiffuseScale = 0.45, EnvironmentSpecularScale = 0.22, ReflectanceScale = 0.65, Shadows = true, ShadowSoftness = 0.45, AtmosphereDensity = 0.14, AtmosphereHaze = 0.75, BloomIntensity = 0.09, ColorContrast = 0.05, ColorSaturation = 0.035},
    [3] = {Name = "High", ParticleScale = 1, LightScale = 1, AmbientScale = 1, ShaftTransparency = 0.93, VolumetricLightScale = 0.7, LampShadows = true, EnvironmentDiffuseScale = 0.65, EnvironmentSpecularScale = 0.35, ReflectanceScale = 1, Shadows = true, ShadowSoftness = 0.7, AtmosphereDensity = 0.18, AtmosphereHaze = 1.0, BloomIntensity = 0.14, ColorContrast = 0.075, ColorSaturation = 0.055},
}
-- 나중에 Roblox에 올린 이미지의 에셋 ID(숫자)를 여기에 넣는다. 0이면 그 효과는 꺼진 상태로 둔다.
-- 표면은 9세트(바위·금속·수정·루비·다이아몬드·사파이어·에메랄드·자수정·황금)이고, Color·Normal·Roughness가 모두 있어야 켜지며 Metalness는 있을 때만 쓴다.
-- 하늘은 6면(Up·Down·Left·Right·Front·Back)이 모두 있어야 켜진다. 에메랄드·자수정은 아직 광물이 없어 칸만 둔다.
local GRAPHICS_ASSETS = {
    Sky = {
        Up = 112056338231037, Down = 79124020762590,
        Left = 136383780589674, Right = 119244761651641,
        Front = 113793109793024, Back = 93371555008477,
    },
    Surfaces = {
        Rock = { Color = 98219158332018, Normal = 102949345260921, Roughness = 127517106501821, Metalness = 96076109654538 },
        Metal = { Color = 90245540895909, Normal = 91778559589645, Roughness = 110358920144982, Metalness = 115872791584575 },
        Crystal = { Color = 106864555442043, Normal = 116006310123457, Roughness = 118365842806116, Metalness = 119409383785537 },
        Ruby = { Color = 91671601500840, Normal = 103169613569999, Roughness = 105431105566332, Metalness = 75819523204792 },
        Diamond = { Color = 135823611322454, Normal = 117531168887348, Roughness = 73793286345591, Metalness = 128845328118954 },
        Sapphire = { Color = 138751806976652, Normal = 95778969741639, Roughness = 135166700632988, Metalness = 81642003406035 },
        Emerald = { Color = 0, Normal = 0, Roughness = 0, Metalness = 0 },
        Amethyst = { Color = 0, Normal = 0, Roughness = 0, Metalness = 0 },
        Gold = { Color = 123733754772528, Normal = 115833721111721, Roughness = 81418042384760, Metalness = 117714674850411 },
    },
}
-- MaterialVariant는 place에 미리 저장하고, NotReplicated인 Part 속성은 각 클라이언트에서 지정한다.
local ORE_TEXTURE_VARIANTS = {
    Stone = "DeepMine_Rock", Obsidian = "DeepMine_Rock",
    Copper = "DeepMine_Metal", Iron = "DeepMine_Metal",
    Crystal = "DeepMine_Crystal", Magma = "DeepMine_Crystal",
    Prism = "DeepMine_Crystal", StarStone = "DeepMine_Crystal",
    Ruby = "DeepMine_Ruby", Diamond = "DeepMine_Diamond",
    Sapphire = "DeepMine_Sapphire", Gold = "DeepMine_Gold",
}
local graphicsCamera = workspace.CurrentCamera
local graphicsWidth = graphicsCamera and graphicsCamera.ViewportSize.X or 1280
local graphicsDeviceCap = touchLayout and (graphicsWidth < 700 and 1 or 2) or 3
local graphicsProfileIndex = graphicsDeviceCap
local graphicsSampleStarted = os.clock()
local graphicsFrameCount = 0
local graphicsGoodWindows = 0
-- 이동 중에만 FOV를 아주 조금 넓혀 속도감을 준다. 카메라 교체·줌 변경은 기준값에 반영한다.
local motionFovState = { Camera = nil, Base = 70, LastApplied = 70 }
-- 월드 조명·램프 빛줄기·환경 입자는 이 표 하나에 모아 관리한다.
local gfx = { Lights = {}, OreGlows = {}, Shafts = {}, ShaftLights = {}, Scanned = false, ShadowLights = {}, ShadowByKind = {}, Reflective = {}, LightWatchers = {} }
-- 속성 변경 신호와 프로필 게시가 같은 갱신을 연달아 요청할 때 캐시 순회를 한 번만 수행한다.
local lastOreGlowScale, lastOreGlowReduced
local lastWorldLightScale, lastWorldLightReduced, lastWorldLightProfile
local lastReflectanceScale, lastReflectanceReduced


-- 희귀 광물 발광은 이 함수 하나만 Enabled·밝기·범위를 관리한다.
local function applyOreGlowSetting(light)
    local glowScale = tonumber(player:GetAttribute("GraphicsLightScale")) or 1
    glowScale = math.clamp(glowScale, 0, 1)
    if player:GetAttribute("EffectsReduced") == true then
        glowScale = 0
    end
    light.Brightness = 0.65 * glowScale
    light.Range = 7 * glowScale
    light.Enabled = glowScale > 0.05
end

local function updateOreGlowSettings()
    local scale = math.clamp(tonumber(player:GetAttribute("GraphicsLightScale")) or 1, 0, 1)
    local reduced = player:GetAttribute("EffectsReduced") == true
    if lastOreGlowScale == scale and lastOreGlowReduced == reduced then return end
    lastOreGlowScale, lastOreGlowReduced = scale, reduced
    for light in pairs(gfx.OreGlows) do
        if light:IsDescendantOf(workspace) then
            applyOreGlowSetting(light)
        else
            gfx.OreGlows[light] = nil
        end
    end
end

-- 광산 월드의 램프·탐험등·보물등은 밝기와 범위를 프로필 배율로 줄이고, 효과 줄이기에서는 끈다.
-- 그림자는 High 프로필에서 광산마다 고른 램프 하나만 만든다.
local function applyWorldLight(light)
    if not light or not light.Parent then return end
    local lightScale = math.clamp(tonumber(player:GetAttribute("GraphicsLightScale")) or 1, 0, 1)
    local reduced = player:GetAttribute("EffectsReduced") == true
    local profile = GRAPHICS_PROFILES[graphicsProfileIndex]
    -- 룬 조명처럼 서버가 기준 밝기를 바꾸는 조명은 그 값을 우선 읽는다.
    local baseBrightness = tonumber(light:GetAttribute("LightBaseBrightness"))
    if baseBrightness == nil then
        baseBrightness = light:GetAttribute("GraphicsBaseBrightness")
        if baseBrightness == nil then
            baseBrightness = tonumber(light.Brightness) or 0
            light:SetAttribute("GraphicsBaseBrightness", baseBrightness)
        end
    end
    local baseRange = light:GetAttribute("GraphicsBaseRange")
    if baseRange == nil then
        baseRange = tonumber(light.Range) or 0
        light:SetAttribute("GraphicsBaseRange", baseRange)
    end
    light.Brightness = baseBrightness * lightScale
    light.Range = baseRange * lightScale
    light.Enabled = not reduced
    light.Shadows = profile.LampShadows == true and not reduced and gfx.ShadowLights[light] == true
end

-- 서버가 기준 밝기를 바꾸는 조명(탐험 룬 등)은 바뀔 때마다 현재 그래픽 배율을 다시 적용한다.
local function watchWorldLightBase(light)
    if gfx.LightWatchers[light] or light:GetAttribute("LightBaseBrightness") == nil then return end
    gfx.LightWatchers[light] = light:GetAttributeChangedSignal("LightBaseBrightness"):Connect(function()
        applyWorldLight(light)
    end)
end

local function updateWorldLights()
    local scale = math.clamp(tonumber(player:GetAttribute("GraphicsLightScale")) or 1, 0, 1)
    local reduced = player:GetAttribute("EffectsReduced") == true
    if lastWorldLightScale == scale and lastWorldLightReduced == reduced
        and lastWorldLightProfile == graphicsProfileIndex then return end
    lastWorldLightScale, lastWorldLightReduced, lastWorldLightProfile = scale, reduced, graphicsProfileIndex
    for light in pairs(gfx.Lights) do
        if light:IsDescendantOf(workspace) then
            watchWorldLightBase(light)
            applyWorldLight(light)
        else
            local watcher = gfx.LightWatchers[light]
            if watcher then watcher:Disconnect() end
            gfx.LightWatchers[light] = nil
            gfx.Lights[light] = nil
        end
    end
end

-- 평면 반사는 Roblox에 없어서, 금속·수정 광물 표면의 환경 반사를 프로필 배율로 조절해 근사한다.
local function applySurfaceReflection(worldPart)
    if not worldPart or not worldPart.Parent then return end
    local reflectScale = math.clamp(tonumber(player:GetAttribute("GraphicsReflectanceScale")) or 1, 0, 1)
    if player:GetAttribute("EffectsReduced") == true then reflectScale = 0 end
    local baseReflectance = worldPart:GetAttribute("GraphicsBaseReflectance")
    if baseReflectance == nil then
        baseReflectance = tonumber(worldPart.Reflectance) or 0
        worldPart:SetAttribute("GraphicsBaseReflectance", baseReflectance)
    end
    worldPart.Reflectance = baseReflectance * reflectScale
end

local function updateSurfaceReflections()
    local scale = math.clamp(tonumber(player:GetAttribute("GraphicsReflectanceScale")) or 1, 0, 1)
    local reduced = player:GetAttribute("EffectsReduced") == true
    if lastReflectanceScale == scale and lastReflectanceReduced == reduced then return end
    lastReflectanceScale, lastReflectanceReduced = scale, reduced
    for worldPart in pairs(gfx.Reflective) do
        if worldPart:IsDescendantOf(workspace) then
            applySurfaceReflection(worldPart)
        else
            gfx.Reflective[worldPart] = nil
        end
    end
end

local function assetImageUrl(assetId)
    local numericId = tonumber(assetId)
    if not numericId or numericId <= 0 then return nil end
    return "rbxassetid://" .. tostring(math.floor(numericId))
end

-- 일반 Part 광물에는 MaterialService의 MaterialVariant를 적용한다.
-- PBR 맵은 Plugin Security 속성이므로 place에 저장하고, NotReplicated 속성만 클라이언트에서 지정한다.
local function applyOreMaterialVariant(block)
    if not block or not block:IsA("BasePart") then return false end
    local oreId = block:GetAttribute("OreId")
    local variantName = oreId and ORE_TEXTURE_VARIANTS[oreId]
    if not variantName then return false end
    local materialService
    local serviceOk = pcall(function() materialService = game:GetService("MaterialService") end)
    if not serviceOk or not materialService then return false end
    local variant = materialService:FindFirstChild(variantName)
    if not variant or not variant:IsA("MaterialVariant") then return false end
    return pcall(function()
        block.MaterialVariant = variantName
    end)
end

-- 하늘 텍스처: 6면 ID가 모두 있을 때만 Sky를 만들고, 하나라도 비면 기존 DeepMineSky를 지워 기본 하늘로 둔다.
local function applySky()
    pcall(function()
        local lightingService = game:GetService("Lighting")
        local existing = lightingService:FindFirstChild("DeepMineSky")
        local sky = GRAPHICS_ASSETS.Sky
        local upMap = assetImageUrl(sky.Up)
        local downMap = assetImageUrl(sky.Down)
        local leftMap = assetImageUrl(sky.Left)
        local rightMap = assetImageUrl(sky.Right)
        local frontMap = assetImageUrl(sky.Front)
        local backMap = assetImageUrl(sky.Back)
        if not (upMap and downMap and leftMap and rightMap and frontMap and backMap) then
            if existing then existing:Destroy() end
            return
        end
        if not existing then
            existing = Instance.new("Sky")
            existing.Name = "DeepMineSky"
            existing.Parent = lightingService
        end
        existing.SkyboxUp = upMap
        existing.SkyboxDn = downMap
        existing.SkyboxLf = leftMap
        existing.SkyboxRt = rightMap
        existing.SkyboxFt = frontMap
        existing.SkyboxBk = backMap
    end)
end

-- 클라이언트 전용 하향 SpotLight와 반투명 원통을 결합해 광산의 볼류메트릭 조명을 근사한다.
local function ensureLampShaft(lamp)
    if not lamp or not lamp:IsA("BasePart") then return end
    if string.sub(lamp.Name, -4) ~= "Lamp" then return end
    local light = lamp:FindFirstChildOfClass("PointLight")
    if not light then return end
    -- 광산마다 첫 번째 천장 램프 하나만 그림자를 만든다. 램프 자체는 그림자를 막지 않게 한다.
    if (lamp.Name == "MineLamp" or lamp.Name == "DeepLamp" or lamp.Name == "LavaLamp" or lamp.Name == "FrostLamp")
        and not gfx.ShadowByKind[lamp.Name] then
        gfx.ShadowByKind[lamp.Name] = light
        gfx.ShadowLights[light] = true
        lamp.CastShadow = false
    end
    -- 실제 광원은 SpotLight로 아래쪽에 제한하고, 기존 반투명 원통은 공기 중 빛줄기 표현에만 사용한다.
    local volumetric = lamp:FindFirstChild("DeepMineVolumetric")
    if not volumetric then
        volumetric = Instance.new("SpotLight")
        volumetric.Name = "DeepMineVolumetric"
        volumetric.Face = Enum.NormalId.Bottom
        volumetric.Angle = 58
        volumetric.Range = 22
        volumetric.Brightness = 0
        volumetric.Color = light.Color or Color3.fromRGB(255, 220, 160)
        volumetric.Shadows = false
        volumetric.Enabled = false
        volumetric.Parent = lamp
    end
    gfx.ShaftLights[volumetric] = true
    local profile = GRAPHICS_PROFILES[graphicsProfileIndex]
    local reduced = player:GetAttribute("EffectsReduced") == true
    local volumeScale = reduced and 0 or profile.VolumetricLightScale
    volumetric.Brightness = 0.55 * volumeScale
    volumetric.Enabled = volumeScale > 0.05

    local existingShaft = lamp:FindFirstChild("LightShaft")
    if existingShaft then
        gfx.Shafts[existingShaft] = true
        return
    end
    local shaft = Instance.new("Part")
    shaft.Name = "LightShaft"
    shaft.Shape = Enum.PartType.Cylinder
    shaft.Size = Vector3.new(18, 5.5, 5.5)
    shaft.Anchored = true
    shaft.CanCollide = false
    shaft.CanTouch = false
    shaft.CanQuery = false
    shaft.CastShadow = false
    shaft.Material = Enum.Material.Neon
    shaft.Color = light.Color or Color3.fromRGB(255, 220, 160)
    shaft.Transparency = 1
    local lampCFrame = lamp.CFrame
    if lampCFrame then
        shaft.CFrame = lampCFrame * CFrame.new(0, -(lamp.Size.Y * 0.5 + 9.3), 0) * CFrame.Angles(0, 0, math.rad(90))
    end
    shaft.Parent = lamp
    gfx.Shafts[shaft] = true
    shaft.Transparency = reduced and 1 or profile.ShaftTransparency
end

local function applyLampShafts()
    local profile = GRAPHICS_PROFILES[graphicsProfileIndex]
    local reduced = player:GetAttribute("EffectsReduced") == true
    local transparency = reduced and 1 or profile.ShaftTransparency
    local volumeScale = reduced and 0 or profile.VolumetricLightScale
    for shaft in pairs(gfx.Shafts) do
        if shaft:IsDescendantOf(workspace) then
            shaft.Transparency = transparency
        else
            gfx.Shafts[shaft] = nil
        end
    end
    for light in pairs(gfx.ShaftLights) do
        if light:IsDescendantOf(workspace) then
            light.Brightness = 0.55 * volumeScale
            light.Range = 22
            light.Enabled = volumeScale > 0.05
        else
            gfx.ShaftLights[light] = nil
        end
    end
end

local function scanWorldGraphics()
    if gfx.Scanned then return end
    local world = workspace:FindFirstChild("DeepMineWorld")
    if not world then return end
    for _, descendant in ipairs(world:GetDescendants()) do
        if descendant:IsA("PointLight") then
            if descendant.Name == "OreGlow" then
                gfx.OreGlows[descendant] = true
            else
                gfx.Lights[descendant] = true
            end
        elseif descendant:IsA("BasePart") then
            if string.sub(descendant.Name, -4) == "Lamp" then
                ensureLampShaft(descendant)
            end
            if (tonumber(descendant.Reflectance) or 0) > 0 then
                gfx.Reflective[descendant] = true
            end
            if descendant:GetAttribute("OreId") ~= nil then
                applyOreMaterialVariant(descendant)
            end
        end
    end
    gfx.Scanned = true
end

-- 구역별 환경 입자: 광산은 먼지, 용암 광산은 불씨와 연기, 빙하 광산은 눈을 띄운다.
local function applyAmbientParticles()
    if not gfx.Host or not gfx.Host.Parent then
        local host = Instance.new("Part")
        host.Name = "DeepMineAmbientHost"
        host.Size = Vector3.new(0.2, 0.2, 0.2)
        host.Anchored = true
        host.CanCollide = false
        host.CanTouch = false
        host.CanQuery = false
        host.CastShadow = false
        host.Transparency = 1
        host.Parent = workspace
        local emitter = Instance.new("ParticleEmitter")
        emitter.Name = "AmbientParticles"
        emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        emitter.Rate = 0
        emitter.Enabled = false
        emitter.Parent = host
        local smoke = Instance.new("ParticleEmitter")
        smoke.Name = "AmbientSmoke"
        smoke.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        smoke.Rate = 0
        smoke.Enabled = false
        smoke.Parent = host
        gfx.Host = host
        gfx.Emitter = emitter
        gfx.Smoke = smoke
    end
    local emitter, smoke = gfx.Emitter, gfx.Smoke
    local area = player:GetAttribute("GraphicsArea") or "Lobby"
    local profile = GRAPHICS_PROFILES[graphicsProfileIndex]
    local scale = player:GetAttribute("EffectsReduced") == true and 0 or profile.AmbientScale
    if area == "Lobby" or scale <= 0 then
        emitter.Enabled = false
        emitter.Rate = 0
        smoke.Enabled = false
        smoke.Rate = 0
        return
    end
    emitter.Enabled = true
    emitter.SpreadAngle = Vector2.new(180, 180)
    if area == "Frost" then
        emitter.Rate = 20 * scale
        emitter.Color = ColorSequence.new(Color3.fromRGB(225, 242, 255))
        emitter.Lifetime = NumberRange.new(4.5, 6.5)
        emitter.Speed = NumberRange.new(0.8, 1.6)
        emitter.LightEmission = 0.35
        emitter.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0.06)})
        emitter.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.15),
            NumberSequenceKeypoint.new(0.65, 0.45),
            NumberSequenceKeypoint.new(1, 1),
        })
        smoke.Enabled = false
        smoke.Rate = 0
    elseif area == "Lava" then
        emitter.Rate = 18 * scale
        emitter.Color = ColorSequence.new(Color3.fromRGB(255, 150, 80))
        emitter.Lifetime = NumberRange.new(1.6, 2.8)
        emitter.Speed = NumberRange.new(1.8, 3.6)
        emitter.LightEmission = 0.65
        emitter.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.16), NumberSequenceKeypoint.new(1, 0.04)})
        emitter.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.05),
            NumberSequenceKeypoint.new(0.65, 0.4),
            NumberSequenceKeypoint.new(1, 1),
        })
        smoke.Enabled = true
        smoke.Rate = 5 * scale
        smoke.SpreadAngle = Vector2.new(180, 180)
        smoke.Color = ColorSequence.new(Color3.fromRGB(92, 84, 80))
        smoke.Lifetime = NumberRange.new(3, 5)
        smoke.Speed = NumberRange.new(0.5, 1.1)
        smoke.LightEmission = 0
        smoke.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 1.8), NumberSequenceKeypoint.new(1, 3.2)})
        smoke.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.86),
            NumberSequenceKeypoint.new(0.65, 0.92),
            NumberSequenceKeypoint.new(1, 1),
        })
    else
        emitter.Rate = 12 * scale
        emitter.Color = ColorSequence.new(Color3.fromRGB(228, 222, 200))
        emitter.Lifetime = NumberRange.new(5, 7)
        emitter.Speed = NumberRange.new(0.5, 1.1)
        emitter.LightEmission = 0.1
        emitter.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.14), NumberSequenceKeypoint.new(1, 0.04)})
        emitter.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.72),
            NumberSequenceKeypoint.new(0.65, 0.88),
            NumberSequenceKeypoint.new(1, 1),
        })
        smoke.Enabled = false
        smoke.Rate = 0
    end
end

-- 기존 전체 화면 색 보정 효과 하나에 광산별 색조를 합친다. 후처리 효과가 중첩되지 않게 한다.
local function applyAreaColorGrade()
    pcall(function()
        local lightingService = game:GetService("Lighting")
        local colorGrade = lightingService:FindFirstChild("DeepMineColorGrade")
        if not colorGrade then return end
        local area = player:GetAttribute("GraphicsArea") or "Lobby"
        local tints = {
            Mine = Color3.fromRGB(255, 252, 245),
            Deep = Color3.fromRGB(245, 238, 255),
            Lava = Color3.fromRGB(255, 241, 232),
            Frost = Color3.fromRGB(232, 246, 255),
        }
        colorGrade.TintColor = tints[area] or Color3.fromRGB(250, 246, 235)
    end)
end

local function publishGraphicsProfile(index)
    graphicsProfileIndex = math.clamp(index, 1, graphicsDeviceCap)
    local profile = GRAPHICS_PROFILES[graphicsProfileIndex]
    local reduced = player:GetAttribute("EffectsReduced") == true
    setPlayerAttributeIfChanged("GraphicsProfile", profile.Name)
    setPlayerAttributeIfChanged("GraphicsParticleScale", profile.ParticleScale)
    setPlayerAttributeIfChanged("GraphicsLightScale", profile.LightScale)
    setPlayerAttributeIfChanged("GraphicsReflectanceScale", profile.ReflectanceScale)

    -- 조명·안개·후처리 효과를 현재 그래픽 예산과 효과 줄이기 설정에 맞춘다. 별도 최상위 변수를 늘리지 않는다.
    pcall(function()
        local lightingService = game:GetService("Lighting")
        lightingService.GlobalShadows = profile.Shadows and not reduced
        lightingService.ShadowSoftness = reduced and 0 or profile.ShadowSoftness
        -- 하늘 텍스처 없이 기본 하늘·안개가 주는 환경 확산 빛과 표면 반사를 프로필별로 조절한다.
        lightingService.EnvironmentDiffuseScale = reduced and 0.10 or profile.EnvironmentDiffuseScale
        lightingService.EnvironmentSpecularScale = reduced and 0.04 or profile.EnvironmentSpecularScale

        local atmosphere = lightingService:FindFirstChild("DeepMineAtmosphere")
        if not atmosphere then
            atmosphere = Instance.new("Atmosphere")
            atmosphere.Name = "DeepMineAtmosphere"
            atmosphere.Parent = lightingService
        end
        atmosphere.Color = Color3.fromRGB(190, 205, 225)
        atmosphere.Decay = Color3.fromRGB(105, 125, 155)
        atmosphere.Density = reduced and 0.04 or profile.AtmosphereDensity
        atmosphere.Haze = reduced and 0.15 or profile.AtmosphereHaze
        atmosphere.Glare = reduced and 0 or profile.BloomIntensity * 0.35
        atmosphere.Offset = 0.05

        local bloom = lightingService:FindFirstChild("DeepMineBloom")
        if not bloom then
            bloom = Instance.new("BloomEffect")
            bloom.Name = "DeepMineBloom"
            bloom.Parent = lightingService
        end
        bloom.Enabled = not reduced
        bloom.Intensity = reduced and 0 or profile.BloomIntensity
        bloom.Size = profile.Name == "High" and 22 or (profile.Name == "Medium" and 16 or 10)
        bloom.Threshold = 1.25

        local colorGrade = lightingService:FindFirstChild("DeepMineColorGrade")
        if not colorGrade then
            colorGrade = Instance.new("ColorCorrectionEffect")
            colorGrade.Name = "DeepMineColorGrade"
            colorGrade.Parent = lightingService
        end
        colorGrade.Enabled = not reduced
        colorGrade.Brightness = reduced and 0 or 0.01
        colorGrade.Contrast = reduced and 0 or profile.ColorContrast
        colorGrade.Saturation = reduced and 0 or profile.ColorSaturation
        colorGrade.TintColor = Color3.fromRGB(250, 246, 235)
    end)
    scanWorldGraphics()
    updateOreGlowSettings()
    updateWorldLights()
    updateSurfaceReflections()
    applySky()
    applyLampShafts()
    applyAmbientParticles()
    applyAreaColorGrade()
end

publishGraphicsProfile(graphicsProfileIndex)

-- 화면 회전·창 크기 변경·카메라 교체 뒤에도 기기 성능 상한을 현재 뷰포트에 맞춘다.
-- 상한이 낮아질 때만 즉시 제한하고, 넓어진 경우에는 FPS 안정 구간을 거쳐 단계적으로 복구한다.
local graphicsViewportConnection
local function refreshGraphicsDeviceCap()
    local camera = workspace.CurrentCamera
    local width = camera and camera.ViewportSize.X or 1280
    local nextCap = touchLayout and (width < 700 and 1 or 2) or 3
    if nextCap == graphicsDeviceCap then return end

    graphicsDeviceCap = nextCap
    graphicsGoodWindows = 0
    if graphicsProfileIndex > graphicsDeviceCap then
        publishGraphicsProfile(graphicsDeviceCap)
    end
end

local function bindGraphicsViewport(camera)
    if graphicsViewportConnection then
        graphicsViewportConnection:Disconnect()
        graphicsViewportConnection = nil
    end
    if camera then
        graphicsViewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshGraphicsDeviceCap)
    end
    refreshGraphicsDeviceCap()
end

bindGraphicsViewport(workspace.CurrentCamera)
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    bindGraphicsViewport(workspace.CurrentCamera)
end)

-- 최초 광물과 이후 재생성되는 광물·조명 모두 현재 플레이어의 그래픽 설정을 적용한다.
workspace.DescendantAdded:Connect(function(descendant)
    if descendant:IsA("PointLight") then
        if descendant.Name == "OreGlow" then
            gfx.OreGlows[descendant] = true
            applyOreGlowSetting(descendant)
            return
        end
        local world = workspace:FindFirstChild("DeepMineWorld")
        if world and descendant:IsDescendantOf(world) then
            gfx.Lights[descendant] = true
            ensureLampShaft(descendant.Parent)
            watchWorldLightBase(descendant)
            applyWorldLight(descendant)
        end
    elseif descendant:IsA("BasePart") then
        local world = workspace:FindFirstChild("DeepMineWorld")
        if world and descendant:IsDescendantOf(world) then
            if string.sub(descendant.Name, -4) == "Lamp" then
                ensureLampShaft(descendant)
            end
            if (tonumber(descendant.Reflectance) or 0) > 0 then
                gfx.Reflective[descendant] = true
                applySurfaceReflection(descendant)
            end
            if descendant:GetAttribute("OreId") ~= nil then
                applyOreMaterialVariant(descendant)
            end
        end
    end
end)

local function promoteShadowLamp(kind, removedRoot)
    if not kind then return end
    for volumetric in pairs(gfx.ShaftLights) do
        local candidateLamp = volumetric.Parent
        if candidateLamp and candidateLamp.Name == kind
            and candidateLamp:IsDescendantOf(workspace)
            and not (removedRoot and (candidateLamp == removedRoot or candidateLamp:IsDescendantOf(removedRoot))) then
            local candidateLight = candidateLamp:FindFirstChildOfClass("PointLight")
            if candidateLight then
                gfx.ShadowByKind[kind] = candidateLight
                gfx.ShadowLights[candidateLight] = true
                candidateLamp.CastShadow = false
                applyWorldLight(candidateLight)
                return
            end
        end
    end
end

workspace.DescendantRemoving:Connect(function(descendant)
    local lightWatcher = gfx.LightWatchers[descendant]
    if lightWatcher then lightWatcher:Disconnect() end
    gfx.LightWatchers[descendant] = nil
    gfx.OreGlows[descendant] = nil
    gfx.Lights[descendant] = nil
    gfx.Reflective[descendant] = nil
    gfx.Shafts[descendant] = nil
    gfx.ShaftLights[descendant] = nil
    gfx.ShadowLights[descendant] = nil

    if descendant:IsA("BasePart") and string.sub(descendant.Name, -4) == "Lamp" then
        local shaftLight = descendant:FindFirstChildOfClass("PointLight")
        if shaftLight and gfx.ShadowByKind[descendant.Name] == shaftLight then
            gfx.ShadowByKind[descendant.Name] = nil
            gfx.ShadowLights[shaftLight] = nil
            promoteShadowLamp(descendant.Name, descendant)
        end
        local volumetric = descendant:FindFirstChild("DeepMineVolumetric")
        local shaft = descendant:FindFirstChild("LightShaft")
        if volumetric then gfx.ShaftLights[volumetric] = nil end
        if shaft then gfx.Shafts[shaft] = nil end
    elseif descendant:IsA("PointLight") and descendant.Parent then
        local lamp = descendant.Parent
        if gfx.ShadowByKind[lamp.Name] == descendant then
            gfx.ShadowByKind[lamp.Name] = nil
            gfx.ShadowLights[descendant] = nil
            promoteShadowLamp(lamp.Name, lamp)
        end
    end
end)
updateOreGlowSettings()
pcall(function()
    -- 효과 줄이기는 조명·후처리·빛줄기·환경 입자도 다시 계산한다.
    player:GetAttributeChangedSignal("EffectsReduced"):Connect(function()
        publishGraphicsProfile(graphicsProfileIndex)
    end)
    player:GetAttributeChangedSignal("GraphicsLightScale"):Connect(function()
        updateOreGlowSettings()
        updateWorldLights()
    end)
    player:GetAttributeChangedSignal("GraphicsReflectanceScale"):Connect(updateSurfaceReflections)
    player:GetAttributeChangedSignal("GraphicsArea"):Connect(function()
        applyAmbientParticles()
        applyAreaColorGrade()
    end)
end)

-- 6초 단위 평균 FPS를 이용한다. 한두 번의 순간적인 끊김으로 설정이 흔들리지 않게 한다.
if RunService then
RunService.RenderStepped:Connect(function(deltaTime)
    local currentCamera = workspace.CurrentCamera
    if currentCamera then
        if motionFovState.Camera ~= currentCamera then
            motionFovState.Camera = currentCamera
            motionFovState.Base = currentCamera.FieldOfView
            motionFovState.LastApplied = currentCamera.FieldOfView
        else
            -- 다른 카메라 시스템이 FOV를 바꾼 경우, 그 변경분을 기준 FOV에 보존한다.
            local externalDelta = currentCamera.FieldOfView - motionFovState.LastApplied
            if math.abs(externalDelta) > 0.05 then
                motionFovState.Base = math.clamp(motionFovState.Base + externalDelta, 40, 100)
            end
        end
        local moveAmount = 0
        local character = player.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if humanoid and humanoid.MoveDirection.Magnitude > 0.05 then
            moveAmount = math.clamp(humanoid.MoveDirection.Magnitude, 0, 1)
        end
        local profile = GRAPHICS_PROFILES[graphicsProfileIndex]
        local maxFovBoost = profile.Name == "Low" and 1 or (profile.Name == "Medium" and 1.7 or 2.4)
        if player:GetAttribute("EffectsReduced") == true then
            maxFovBoost = 0
        end
        local targetFov = motionFovState.Base + maxFovBoost * moveAmount
        local smoothing = 1 - math.exp(-math.max(tonumber(deltaTime) or 0, 0) * 6)
        currentCamera.FieldOfView += (targetFov - currentCamera.FieldOfView) * smoothing
        motionFovState.LastApplied = currentCamera.FieldOfView
    end
    if currentCamera and gfx.Host and gfx.Host.Parent then
        gfx.Host.CFrame = CFrame.new(currentCamera.CFrame.Position)
    end
    graphicsFrameCount += 1
    local now = os.clock()
    local elapsed = now - graphicsSampleStarted
    if elapsed < 6 then return end

    local averageFps = graphicsFrameCount / math.max(elapsed, 0.001)
    local nextIndex = graphicsProfileIndex
    if averageFps < 32 then
        nextIndex = 1
        graphicsGoodWindows = 0
    elseif averageFps < 46 then
        nextIndex = math.min(graphicsProfileIndex, 2)
        graphicsGoodWindows = 0
    elseif averageFps >= 58 then
        graphicsGoodWindows += 1
        if graphicsGoodWindows >= 3 then
            nextIndex = math.min(graphicsDeviceCap, graphicsProfileIndex + 1)
            graphicsGoodWindows = 0
        end
    else
        graphicsGoodWindows = 0
    end

    if nextIndex ~= graphicsProfileIndex then
        publishGraphicsProfile(nextIndex)
    end
    graphicsFrameCount = 0
    graphicsSampleStarted = now
end)
end
end
local languageToggle -- 설정 패널의 언어 버튼. 아래에서 만든다.
local applyLanguageUI -- 아래에서 정의한다. 언어가 바뀌면 화면 전체를 다시 그린다.
local function playClick()
    if not soundMuted then
        SoundService:PlayLocalSound(clickSound)
    end
end

-- 화면 가운데 뜨는 닫힌 패널의 공통 틀
local function makePopupPanel(name, width, height)
    local p = Instance.new("Frame")
    p.Name = name
    p.AnchorPoint = Vector2.new(0.5, 0.5)
    p.Position = UDim2.new(0.5, 0, 0.5, 0)
    p.Size = UDim2.fromOffset(width, height)
    -- UIGradient 색은 바탕색과 곱해진다. 그라데이션 색을 그대로 보이려고 바탕을 흰색으로 둔다.
    p.BackgroundColor3 = Color3.new(1, 1, 1)
    p.BackgroundTransparency = 0.04
    p.Visible = false
    p.ZIndex = 10
    p.Parent = hudRoot
    corner(p, 16)
    stroke(p)
    local gradient = Instance.new("UIGradient")
    gradient.Name = "PanelShade"
    gradient.Rotation = 90
    gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(46, 60, 82)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(16, 21, 32)),
    })
    gradient.Parent = p
    -- 모든 팝업이 같은 제목 표시선을 써서 열린 창마다 같은 인상을 준다.
    local accentBar = Instance.new("Frame")
    accentBar.Name = "TitleAccent"
    accentBar.Position = UDim2.fromOffset(7, 10)
    accentBar.Size = UDim2.fromOffset(3, 16)
    accentBar.BackgroundColor3 = ACCENT
    accentBar.BorderSizePixel = 0
    accentBar.Parent = p
    corner(accentBar, 2)
    return p
end

local closeButtons = {}
local function makeCloseButton(panel, x)
    local b = makeSmallButton(panel, "Close", "닫기", x, 7, 46, 24)
    closeButtons[#closeButtons + 1] = b
    b.Activated:Connect(function()
        playClick()
        panel.Visible = false
    end)
    return b
end

local function formatNumber(value)
    local text = tostring(math.floor(tonumber(value) or 0))
    while true do
        local replaced
        text, replaced = text:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        if replaced == 0 then break end
    end
    return text
end

-- 화면에 이미 보여 준 값과 같으면 다시 쓰지 않는다. 같은 상태가 여러 번 와도 글자·색·막대를 새로 대입하지 않는다.
-- 약한 키를 써서, 지운 가방 줄처럼 사라진 UI가 캐시에 남아 메모리를 차지하지 않게 한다.
local shownProps = setmetatable({}, {__mode = "k"})
local function setShown(inst, prop, value)
    local cache = shownProps[inst]
    if not cache then
        cache = {}
        shownProps[inst] = cache
    end
    if cache[prop] ~= value then
        cache[prop] = value
        inst[prop] = value
    end
end
local function setShownText(inst, text)
    setShown(inst, "Text", text)
end
local function setShownBar(fill, scale)
    local cache = shownProps[fill]
    if not cache then
        cache = {}
        shownProps[fill] = cache
    end
    if cache.FillScale ~= scale then
        cache.FillScale = scale
        fill.Size = UDim2.fromScale(scale, 1)
    end
end

-- 왼쪽 위 패널: 코인·현재 광산·환생·곡괭이 정보만 상시 표시한다. ----------------

local panel = Instance.new("Frame")
panel.Name = "Status"
panel.Position = UDim2.fromOffset(12, 8)
panel.Size = UDim2.fromOffset(uiLayout.StatusWidth, uiLayout.StatusHeight)
-- UIGradient 색은 바탕색과 곱해지므로 바탕을 흰색으로 두고 그라데이션 색을 그대로 쓴다.
panel.BackgroundColor3 = Color3.new(1, 1, 1)
panel.BackgroundTransparency = 0.06
panel.Parent = hudRoot
corner(panel, 16)
stroke(panel)
local panelShade = Instance.new("UIGradient")
panelShade.Name = "PanelShade"
panelShade.Rotation = 90
panelShade.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(44, 58, 80)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(16, 21, 32)),
})
panelShade.Parent = panel

do
    local titleAccent = Instance.new("Frame")
    titleAccent.Name = "TitleAccent"
    titleAccent.Position = UDim2.fromOffset(14, 7)
    titleAccent.Size = UDim2.fromOffset(3, 18)
    titleAccent.BackgroundColor3 = ACCENT
    titleAccent.BorderSizePixel = 0
    titleAccent.Parent = panel
    corner(titleAccent, 2)
end

label(panel, "Title", "DEEP MINE", UDim2.fromOffset(22, 8), UDim2.fromOffset(140, 18), 14, ACCENT, Enum.Font.SourceSansBold)
-- 첫 상태가 오기 전까지는 새 플레이어 기준 기본값을 보여 준다.
local coinsLabel = label(panel, "Coins", "코인 " .. formatNumber(DEFAULTS.Coins), UDim2.fromOffset(14, 27), UDim2.fromOffset(uiLayout.StatusInnerWidth, 26), 20, GOLD, Enum.Font.SourceSansBold)
local initialArea = areaInfoTexts("Lobby", 0)
local areaLabel = label(panel, "Area", initialArea.area, UDim2.fromOffset(14, 57), UDim2.fromOffset(uiLayout.StatusInnerWidth, 16), 13, Color3.fromRGB(210, 226, 242), Enum.Font.SourceSansBold)
local areaOresLabel = label(panel, "AreaOres", initialArea.ores, UDim2.fromOffset(14, 74), UDim2.fromOffset(uiLayout.StatusInnerWidth, 14), 11, MUTED)
local nextAreaLabel = label(panel, "NextArea", initialArea.nextArea, UDim2.fromOffset(14, 89), UDim2.fromOffset(uiLayout.StatusInnerWidth, 14), 11, Color3.fromRGB(174, 196, 220))
do
    local statusDivider = Instance.new("Frame")
    statusDivider.Name = "Divider"
    statusDivider.Position = UDim2.fromOffset(14, 108)
    statusDivider.Size = UDim2.fromOffset(uiLayout.StatusInnerWidth, 1)
    statusDivider.BackgroundColor3 = DIVIDER_COLOR
    statusDivider.BackgroundTransparency = 0.45
    statusDivider.BorderSizePixel = 0
    statusDivider.Parent = panel
end
local rebirthLabel = label(panel, "Rebirth", "환생 0회 · 광물 가치 +0%", UDim2.fromOffset(14, 115), UDim2.fromOffset(uiLayout.StatusInnerWidth, 17), 13, VIOLET, Enum.Font.SourceSansBold)
local pickaxeLabel = label(panel, "PickaxeInfo", pickaxeInfoText(DEFAULTS.PickaxePower), UDim2.fromOffset(14, 134), UDim2.fromOffset(uiLayout.StatusInnerWidth, 15), 12, GOLD, Enum.Font.SourceSans)
local powerLabel = label(panel, "Power", ("곡괭이 공격력 %d"):format(DEFAULTS.PickaxePower), UDim2.fromOffset(14, 150), UDim2.fromOffset(uiLayout.StatusInnerWidth, 15), 12, TEXT_COLOR)
local bossLabel = label(panel, "Boss", "", UDim2.fromOffset(14, 168), UDim2.fromOffset(uiLayout.StatusInnerWidth, 16), 13, VIOLET, Enum.Font.SourceSansBold)
bossLabel.Visible = false

-- 화면 중앙 위쪽 목표 패널: 현재 목표만 간결하게 보여 준다. --------------------

uiLayout.ObjectivePanel = Instance.new("Frame")
uiLayout.ObjectivePanel.Name = "Objective"
uiLayout.ObjectivePanel.AnchorPoint = Vector2.new(0.5, 0)
uiLayout.ObjectivePanel.Position = UDim2.new(0.5, 0, 0, 8)
uiLayout.ObjectivePanel.Size = UDim2.fromOffset(uiLayout.ObjectiveWidth, uiLayout.ObjectiveHeight)
uiLayout.ObjectivePanel.BackgroundColor3 = Color3.new(1, 1, 1)
uiLayout.ObjectivePanel.BackgroundTransparency = 0.06
uiLayout.ObjectivePanel.Parent = hudRoot
corner(uiLayout.ObjectivePanel, 16)
stroke(uiLayout.ObjectivePanel)
do
    local objectiveShade = Instance.new("UIGradient")
    objectiveShade.Name = "PanelShade"
    objectiveShade.Rotation = 90
    objectiveShade.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(44, 58, 80)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(16, 21, 32)),
    })
    objectiveShade.Parent = uiLayout.ObjectivePanel
    local objectiveAccent = Instance.new("Frame")
    objectiveAccent.Name = "TitleAccent"
    objectiveAccent.Position = UDim2.fromOffset(14, 9)
    objectiveAccent.Size = UDim2.fromOffset(3, 16)
    objectiveAccent.BackgroundColor3 = ACCENT
    objectiveAccent.BorderSizePixel = 0
    objectiveAccent.Parent = uiLayout.ObjectivePanel
    corner(objectiveAccent, 2)
end
local questStepLabel = label(uiLayout.ObjectivePanel, "QuestStep", ("목표 1 / %d"):format(#Config.QUESTS), UDim2.fromOffset(22, 8), UDim2.fromOffset(uiLayout.ObjectiveWidth - 130, 18), touchLayout and 10 or 11, Color3.fromRGB(190, 208, 226), Enum.Font.SourceSansBold)
local questTextLabel = label(uiLayout.ObjectivePanel, "QuestText", FIRST_QUEST.Text, UDim2.fromOffset(14, 30), UDim2.fromOffset(uiLayout.ObjectiveWidth - 28 - 92, 20), touchLayout and 14 or 15, TEXT_COLOR, Enum.Font.SourceSansBold)
local questRewardLabel = label(uiLayout.ObjectivePanel, "QuestReward", ("보상 %d 코인"):format(FIRST_QUEST.Reward), UDim2.fromOffset(uiLayout.ObjectiveWidth - 14 - 90, 31), UDim2.fromOffset(90, 18), 12, GOLD, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
local questHintLabel = label(uiLayout.ObjectivePanel, "QuestHint", FIRST_QUEST.Hint, UDim2.fromOffset(14, 50), UDim2.fromOffset(uiLayout.ObjectiveWidth - 28, 15), 12, MUTED, Enum.Font.SourceSans)

local barBg = Instance.new("Frame")
barBg.Name = "BarBg"
barBg.Position = UDim2.fromOffset(14, 68)
barBg.Size = UDim2.fromOffset(uiLayout.ObjectiveWidth - 28, 6)
barBg.BackgroundColor3 = Color3.fromRGB(27, 35, 49)
barBg.BorderSizePixel = 0
barBg.Parent = uiLayout.ObjectivePanel
corner(barBg, 4)

local barFill = Instance.new("Frame")
barFill.Name = "BarFill"
barFill.Size = UDim2.fromScale(0, 1)
barFill.BackgroundColor3 = ACCENT
barFill.BorderSizePixel = 0
barFill.Parent = barBg
corner(barFill, 4)

-- 상태 갱신 때마다 클라이언트가 받은 최신 상태를 기억해 둔다.
local currentState = nil

-- 보스 광물이 살아 있으면 남은 시간과 체력을 HUD 라벨에 반영한다.
local refreshBossLabel
refreshBossLabel = function(state)
    state = state or currentState
    local boss = type(state) == "table" and state.Boss or nil
    if type(boss) == "table" then
        local phaseRemaining = math.max(0, math.floor((tonumber(boss.PhaseEndsAt) or 0) - os.time()))
        local hp = math.floor(tonumber(boss.Health) or 0)
        local maxHp = math.floor(tonumber(boss.MaxHealth) or 0)
        -- 다른 광산에 있는 보스는 어느 광산인지 함께 보여 준다.
        local areaPrefix = ""
        if boss.Area ~= nil and state.Area ~= boss.Area then
            local bossArea = Config.mineAreaById(boss.Area)
            if bossArea then
                areaPrefix = Config.textFor(bossArea, "Title", language) .. " · "
            end
        end
        -- 광산 이름이 붙으면 휴대폰 너비에서도 잘리지 않게 글자를 한 단계 줄인다.
        setShown(bossLabel, "TextColor3", Color3.fromRGB(188, 146, 255))
        bossLabel.TextSize = (areaPrefix ~= "") and 12 or 13
        -- 광산 이름이 붙어도 휴대폰 너비에 들어가게 단계 문구는 짧게 쓴다.
        if language == "en" then
            local phaseText = boss.WeakPointActive and ("WEAK " .. phaseRemaining .. "s") or ("WAVE " .. phaseRemaining .. "s")
            setShownText(bossLabel, ("%s%s · %d/%d"):format(areaPrefix, phaseText, hp, maxHp))
        else
            local phaseText = boss.WeakPointActive and ("약점 " .. phaseRemaining .. "초") or ("파동 " .. phaseRemaining .. "초")
            setShownText(bossLabel, ("%s%s · %d/%d"):format(areaPrefix, phaseText, hp, maxHp))
        end
        bossLabel.Visible = true
    else
        -- 보스가 없을 때는 행운 광맥, 그다음으로 함께 채굴 보너스를 보여 준다.
        local lucky = type(state) == "table" and state.LuckyVein or nil
        local luckyActive = type(lucky) == "table" and lucky.Active == true
        local combo = type(state) == "table" and state.Combo or nil
        local comboCount = type(combo) == "table" and math.max(0, math.floor(tonumber(combo.Count) or 0)) or 0
        local comboActive = comboCount > 0 and os.time() < (tonumber(combo.EndsAt) or 0)
        local coop = type(state) == "table" and state.Coop or nil
        local others = type(coop) == "table" and math.max(0, math.floor(tonumber(coop.Others) or 0)) or 0
        if luckyActive then
            local remaining = math.max(0, math.floor((tonumber(lucky.EndsAt) or 0) - os.time()))
            local luckyArea = Config.mineAreaById(lucky.Area)
            bossLabel.TextSize = 12
            setShown(bossLabel, "TextColor3", Color3.fromRGB(255, 214, 64))
            if lucky.Area ~= nil and state.Area ~= lucky.Area and luckyArea then
                local title = Config.textFor(luckyArea, "Title", language)
                if language == "en" then
                    setShownText(bossLabel, ("Lucky Vein · %s · %ds left"):format(title, remaining))
                else
                    setShownText(bossLabel, ("%s 행운 광맥 · 남은 %d초"):format(title, remaining))
                end
            elseif language == "en" then
                setShownText(bossLabel, ("Lucky Vein · %ds left"):format(remaining))
            else
                setShownText(bossLabel, ("행운 광맥 · 남은 %d초"):format(remaining))
            end
            bossLabel.Visible = true
        elseif comboActive then
            bossLabel.TextSize = 12
            setShown(bossLabel, "TextColor3", GOLD)
            setShownText(bossLabel, pick(("연속 채굴 %d콤보"):format(comboCount), ("Mining combo x%d"):format(comboCount)))
            bossLabel.Visible = true
        elseif others > 0 then
            local bonus = Config.coopBonus(others)
            local speedPct = math.floor((tonumber(bonus.SpeedBonus) or 0) * 100 + 0.5)
            local luckPct = math.floor((tonumber(bonus.LuckBonus) or 0) * 100 + 0.5)
            bossLabel.TextSize = 12
            setShown(bossLabel, "TextColor3", GREEN)
            if luckPct > 0 then
                setShownText(bossLabel, pick(("함께 채굴 %d명 · 속도 +%d%% · 행운 +%d%%"):format(others + 1, speedPct, luckPct), ("Mining together x%d · speed +%d%% · luck +%d%%"):format(others + 1, speedPct, luckPct)))
            else
                setShownText(bossLabel, pick(("함께 채굴 %d명 · 속도 +%d%%"):format(others + 1, speedPct), ("Mining together x%d · speed +%d%%"):format(others + 1, speedPct)))
            end
            bossLabel.Visible = true
        elseif type(state) == "table" and type(state.Area) == "string" and state.Area ~= "Lobby" and type(state.NextBoss) == "number" then
            -- 다음 보스 광물까지 남은 광물 수를 보여 준다.
            local remaining = math.max(0, math.floor(state.NextBoss))
            bossLabel.TextSize = 11
            setShown(bossLabel, "TextColor3", MUTED)
            if remaining > 0 then
                setShownText(bossLabel, pick(("다음 보스 광물까지 %d개"):format(remaining), ("Next boss ore in %d ores"):format(remaining)))
            else
                setShownText(bossLabel, pick("다음 광물: 보스 출현", "Next ore: boss appears"))
            end
            bossLabel.Visible = true
        else
            setShownText(bossLabel, "")
            bossLabel.Visible = false
        end
    end
end



-- 버튼 ------------------------------------------------------

local shopPanel, achievementsPanel, collectionPanel, settingsPanel, mineGoalsPanel, dailyGoalsPanel, specialShopPanel -- 아래에서 만든다. 버튼이 여닫는다.
local showToast -- 아래에서 만든다. 버튼이 안내를 띄운다.
local refreshSpecialShopPrices -- 아래 특별 상점 패널에서 만든다.
local updatePetPanel -- 아래 펫 상점 패널에서 만든다.
local openPetPanel -- 아래 펫 상점 패널에서 만든다.

-- 한 번에 하나의 패널만 연다. 같은 버튼을 다시 누르면 닫힌다.
local function togglePanel(target)
    local show = not target.Visible
    shopPanel.Visible = false
    achievementsPanel.Visible = false
    collectionPanel.Visible = false
    settingsPanel.Visible = false
    mineGoalsPanel.Visible = false
    dailyGoalsPanel.Visible = false
    specialShopPanel.Visible = false
    local petPanelRef = hudRoot:FindFirstChild("PetPanel")
    if petPanelRef then petPanelRef.Visible = false end
    target.Visible = show
end

local buttons = Instance.new("Frame")
buttons.Name = "Buttons"
buttons.BackgroundTransparency = 1
buttons.AnchorPoint = Vector2.new(0, 1)
buttons.Position = UDim2.new(0, 12, 1, -12)
buttons.Size = UDim2.fromOffset(uiLayout.ButtonGridWidth, uiLayout.ButtonGridHeight)
buttons.Visible = not touchLayout
buttons.Parent = hudRoot

local function makeButton(name, text, x, y, topColor, bottomColor)
    local b = Instance.new("TextButton")
    b.Name = name
    b.Position = UDim2.fromOffset(x, y)
    b.Size = UDim2.fromOffset(uiLayout.ButtonWidth, uiLayout.ButtonHeight)
    b.BackgroundColor3 = bottomColor
    b.AutoButtonColor = true
    b.Text = text
    b.TextSize = 12
    b.Font = Enum.Font.SourceSansBold
    Config.applyKoreanFont(b)
    b.TextColor3 = Color3.fromRGB(236, 242, 250)
    b.TextTruncate = Enum.TextTruncate.AtEnd
    b.ZIndex = 18
    b.Parent = buttons
    corner(b, 8)
    styleButton(b, topColor, bottomColor)
    return b
end

-- 메뉴는 같은 색·같은 크기의 두 열 격자로 정리한다.
local dailyBtn = makeButton("Daily", "일일 보상", uiLayout.ButtonX1, 0, Color3.fromRGB(58, 76, 100), Color3.fromRGB(30, 42, 60))
-- 오늘 일일 보상을 아직 받지 않았을 때 버튼 위에 붙는 작은 표시.
local dailyBadge = Instance.new("TextLabel")
dailyBadge.Name = "Badge"
dailyBadge.AnchorPoint = Vector2.new(0.5, 0.5)
dailyBadge.Position = UDim2.new(1, -9, 0, 9)
dailyBadge.Size = UDim2.fromOffset(15, 15)
dailyBadge.BackgroundColor3 = GOLD
dailyBadge.BorderSizePixel = 0
dailyBadge.Text = "!"
dailyBadge.TextColor3 = Color3.fromRGB(64, 42, 12)
dailyBadge.TextSize = 12
dailyBadge.Font = Enum.Font.SourceSansBold
Config.applyKoreanFont(dailyBadge)
dailyBadge.ZIndex = (dailyBtn.ZIndex or 1) + 1
dailyBadge.Parent = dailyBtn
corner(dailyBadge, 8)
local shopBtn = makeButton("ShopBtn", "환생 상점", uiLayout.ButtonX2, 0, Color3.fromRGB(58, 76, 100), Color3.fromRGB(30, 42, 60))
local achievementsBtn = makeButton("AchievementsBtn", "업적", uiLayout.ButtonX1, uiLayout.ButtonY2, Color3.fromRGB(58, 76, 100), Color3.fromRGB(30, 42, 60))
local mineGoalsBtn = makeButton("MineGoalsBtn", "광산 목표", uiLayout.ButtonX2, uiLayout.ButtonY2, Color3.fromRGB(58, 76, 100), Color3.fromRGB(30, 42, 60))
local dailyGoalsBtn = makeButton("DailyGoalsBtn", "일일 목표", uiLayout.ButtonX1, uiLayout.ButtonY3, Color3.fromRGB(58, 76, 100), Color3.fromRGB(30, 42, 60))
local guideBtn = makeButton("GuideBtn", "길잡이", 0, 0, Color3.fromRGB(58, 76, 100), Color3.fromRGB(30, 42, 60))
guideBtn.Parent = hudRoot
guideBtn.AnchorPoint = Vector2.new(1, 0)
guideBtn.Position = UDim2.new(0.5, 200, 0, 13)
guideBtn.Size = UDim2.fromOffset(88, 24)
guideBtn.ZIndex = 16
guideBtn.TextSize = 11
guideBtn.Visible = false

-- 터치 기기에서는 이동 스틱과 점프 버튼을 가리지 않도록 메뉴를 기본 접어 둔다.
uiLayout.MobileMenu = {Open = false, Button = nil}
function uiLayout.MobileMenu.LabelText()
    return uiLayout.MobileMenu.Open and pick("메뉴 닫기", "Close Menu") or pick("메뉴 열기", "Open Menu")
end
function uiLayout.MobileMenu.Sync()
    if uiLayout.MobileMenu.Button then setShownText(uiLayout.MobileMenu.Button, uiLayout.MobileMenu.LabelText()) end
end
function uiLayout.MobileMenu.Close()
    if not touchLayout or not uiLayout.MobileMenu.Open then return end
    uiLayout.MobileMenu.Open = false
    buttons.Visible = false
    uiLayout.MobileMenu.Sync()
end
if touchLayout then
    uiLayout.MobileMenu.Button = makeSmallButton(hudRoot, "MobileMenuToggle", "메뉴 열기", 12, uiLayout.ObjectiveCompactY, 80, 44)
    uiLayout.MobileMenu.Button.Visible = true
    uiLayout.MobileMenu.Button.TextSize = 11
    uiLayout.MobileMenu.Button.ZIndex = 18
    uiLayout.MobileMenu.Button.Activated:Connect(function()
        uiLayout.MobileMenu.Open = not uiLayout.MobileMenu.Open
        buttons.Visible = uiLayout.MobileMenu.Open
        uiLayout.MobileMenu.Sync()
        playClick()
    end)
    for _, actionButton in ipairs({
        dailyBtn, shopBtn, achievementsBtn, mineGoalsBtn, dailyGoalsBtn,
    }) do
        actionButton.Activated:Connect(function() uiLayout.MobileMenu.Close() end)
    end
end

shopBtn.Activated:Connect(function()
    playClick()
    togglePanel(shopPanel)
end)

achievementsBtn.Activated:Connect(function()
    playClick()
    togglePanel(achievementsPanel)
end)

mineGoalsBtn.Activated:Connect(function()
    playClick()
    togglePanel(mineGoalsPanel)
end)

dailyGoalsBtn.Activated:Connect(function()
    playClick()
    togglePanel(dailyGoalsPanel)
end)

dailyBtn.Activated:Connect(function()
    playClick()
    remotes:WaitForChild("DailyRequest"):FireServer()
end)

DeepMineGuideOpen = false
-- 보스·행운 광맥·연속 채굴 콤보가 살아 있는 동안 1초마다 표시를 다시 계산해 HUD에 반영한다.
task.spawn(function()
    while true do
        task.wait(1)
        if currentState then
            local combo = type(currentState.Combo) == "table" and currentState.Combo or nil
            local comboShown = combo ~= nil and (tonumber(combo.Count) or 0) > 0
            if comboShown and os.time() >= (tonumber(combo.EndsAt) or 0) then
                combo.Count = 0
                combo.EndsAt = 0
            end
            if (type(currentState.Boss) == "table"
                or (type(currentState.LuckyVein) == "table" and currentState.LuckyVein.Active == true)
                or comboShown) then
                refreshBossLabel()
            end
        end
    end
end)

local function updateActionButtons(state)
    currentState = state
    if state then dailyBadge.Visible = state.DailyAvailable == true end

    -- NPC 상점 창은 기존 상태 갱신 함수 안에서 한 번만 만들며, 별도 최상위 지역 변수를 추가하지 않는다.
    local function nextStationUpgrade(upgrades, key, current)
        for _, upgrade in ipairs(upgrades) do
            if upgrade[key] > current then return upgrade end
        end
        return nil
    end
    local function stationDetails(station)
        local coins = math.max(0, math.floor(tonumber(currentState and currentState.Coins) or 0))
        if station == "Sell" then
            local total = math.max(0, math.floor(tonumber(currentState and currentState.SellTotal) or 0))
            local used = math.max(0, math.floor(tonumber(currentState and currentState.Used) or 0))
            local capacity = math.max(0, math.floor(tonumber(currentState and currentState.Capacity) or 0))
            return pick("광물 %d개를 판매해 %s 코인을 받습니다.\\n가방: %d / %d", "Sell %d ores for %s coins.\\nBag: %d / %d")
                :format(used, formatNumber(total), used, capacity),
                total > 0, pick("판매하면 가방의 광물이 모두 정리됩니다.", "Selling clears all ores from your bag."),
                pick("판매하기", "Sell")
        elseif station == "Pickaxe" then
            local power = math.max(1, math.floor(tonumber(currentState and currentState.Power) or 1))
            local upgrade = nextStationUpgrade(Config.PICKAXE_UPGRADES, "Power", power)
            if not upgrade then
                return pick("곡괭이가 최고 단계입니다.\\n현재 공격력: %d", "Your pickaxe is at max level.\\nCurrent power: %d"):format(power),
                    false, pick("더 높은 단계가 없습니다.", "No higher tier available."), pick("최고 단계", "Maxed")
            end
            local currentName, nextName = tostring(power), tostring(upgrade.Power)
            for _, tier in ipairs(Config.PICKAXE_TIERS or {}) do
                if tier.Power == power then currentName = Config.textFor(tier, "Name", language) end
                if tier.Power == upgrade.Power then nextName = Config.textFor(tier, "Name", language) end
            end
            return pick("%s → %s\\n공격력 %d → %d", "%s → %s\\nPower %d → %d")
                :format(currentName, nextName, power, upgrade.Power),
                coins >= upgrade.Cost, pick("강화 비용: %s 코인 · 보유: %s 코인", "Cost: %s coins · You have: %s coins")
                    :format(formatNumber(upgrade.Cost), formatNumber(coins)), pick("강화하기", "Upgrade")
        elseif station == "Bag" then
            local capacity = math.max(0, math.floor(tonumber(currentState and currentState.Capacity) or Config.DEFAULT_DATA.BagCapacity))
            local upgrade = nextStationUpgrade(Config.BAG_UPGRADES, "Capacity", capacity)
            local used = math.max(0, math.floor(tonumber(currentState and currentState.Used) or 0))
            if not upgrade then
                return pick("가방이 최고 단계입니다.\\n현재 용량: %d칸", "Your bag is at max level.\\nCurrent capacity: %d"):format(capacity),
                    false, pick("더 높은 단계가 없습니다.", "No higher tier available."), pick("최고 단계", "Maxed")
            end
            return pick("가방 용량 %d칸 → %d칸\\n현재 사용량: %d칸", "Bag capacity %d → %d\\nCurrently used: %d")
                :format(capacity, upgrade.Capacity, used),
                coins >= upgrade.Cost, pick("강화 비용: %s 코인 · 보유: %s 코인", "Cost: %s coins · You have: %s coins")
                    :format(formatNumber(upgrade.Cost), formatNumber(coins)), pick("가방 강화하기", "Upgrade Bag")
        end
        return "", false, "", ""
    end

    local stationPanel = hudRoot:FindFirstChild("StationPanel")
    if not stationPanel then
        stationPanel = makePopupPanel("StationPanel", touchLayout and 340 or 420, 258)
        stationPanel.ZIndex = 30
        local title = label(stationPanel, "Title", "판매소", UDim2.fromOffset(20, 16), UDim2.new(1, -88, 0, 30), 22, GOLD, Enum.Font.SourceSansBold)
        title.ZIndex = 31
        local close = makeSmallButton(stationPanel, "Close", "닫기", (touchLayout and 340 or 420) - 68, 16, 50, 28)
        close.ZIndex = 32
        close.Activated:Connect(function()
            playClick()
            stationPanel.Visible = false
        end)
        local description = label(stationPanel, "Description", "", UDim2.fromOffset(22, 58), UDim2.new(1, -44, 0, 82), 16, TEXT_COLOR)
        description.TextWrapped = true
        description.TextYAlignment = Enum.TextYAlignment.Top
        description.ZIndex = 31
        local hint = label(stationPanel, "Hint", "", UDim2.fromOffset(22, 148), UDim2.new(1, -44, 0, 24), 13, MUTED)
        hint.ZIndex = 31
        local confirm = makeSmallButton(stationPanel, "Confirm", "판매하기", 22, 202, (touchLayout and 340 or 420) - 44, 38)
        confirm.ZIndex = 32
        confirm.TextSize = 16

        local function refreshPanel(station)
            local detail, enabled, note, buttonText = stationDetails(station)
            title.Text = station == "Sell" and pick("광물 판매소", "Ore Sales")
                or station == "Pickaxe" and pick("곡괭이 강화", "Pickaxe Upgrade")
                or pick("가방 강화", "Bag Upgrade")
            description.Text = detail
            hint.Text = note
            confirm.Text = buttonText
            setButtonEnabled(confirm, enabled)
        end

        local function openPanel(station)
            if station ~= "Sell" and station ~= "Pickaxe" and station ~= "Bag" then return end
            if type(currentState) ~= "table" then
                showToast(pick("플레이어 정보를 불러오는 중입니다. 잠시 후 다시 시도해 주세요.", "Loading player data. Please try again."))
                return
            end
            for _, otherPanel in ipairs({shopPanel, achievementsPanel, collectionPanel, settingsPanel, mineGoalsPanel, dailyGoalsPanel, specialShopPanel}) do
                if otherPanel then otherPanel.Visible = false end
            end
            stationPanel:SetAttribute("ActiveStation", station)
            refreshPanel(station)
            stationPanel.Visible = true
            playClick()
        end

        confirm.Activated:Connect(function()
            local station = stationPanel:GetAttribute("ActiveStation")
            if type(station) ~= "string" then return end
            local _, enabled = stationDetails(station)
            if not enabled then return end
            playClick()
            stationPanel.Visible = false
            if station == "Sell" then
                remotes:WaitForChild("SellRequest"):FireServer()
            elseif station == "Pickaxe" then
                remotes:WaitForChild("UpgradeRequest"):FireServer()
            elseif station == "Bag" then
                remotes:WaitForChild("BagUpgradeRequest"):FireServer()
            end
        end)

        local function openSpecialShop()
            if not Config.hasMonetization() then return end
            if type(currentState) ~= "table" then
                showToast(pick("플레이어 정보를 불러오는 중입니다. 잠시 후 다시 시도해 주세요.", "Loading player data. Please try again."))
                return
            end
            local petPanelRef = hudRoot:FindFirstChild("PetPanel")
            if petPanelRef then petPanelRef.Visible = false end
            for _, otherPanel in ipairs({shopPanel, achievementsPanel, collectionPanel, settingsPanel, mineGoalsPanel, dailyGoalsPanel, stationPanel}) do
                if otherPanel then otherPanel.Visible = false end
            end
            specialShopPanel.Visible = true
            refreshSpecialShopPrices()
            playClick()
        end

        local function connectStationPrompt(inst)
            if not inst:IsA("ProximityPrompt") or inst.Name ~= "StationPrompt" then return end
            if not inst.Parent or inst.Parent.Name ~= "InteractionAnchor" then return end
            local pad = inst.Parent.Parent
            local station = pad and pad.Name:match("^(%a+)Pad$")
            if station == "Special" then
                inst.Triggered:Connect(openSpecialShop)
                return
            end
            if station == "Pet" then
                inst.Triggered:Connect(function()
                    if openPetPanel then openPetPanel() end
                end)
                return
            end
            if station ~= "Sell" and station ~= "Pickaxe" and station ~= "Bag" then return end
            inst.Triggered:Connect(function()
                openPanel(station)
            end)
        end
        for _, inst in ipairs(workspace:GetDescendants()) do
            connectStationPrompt(inst)
        end
        workspace.DescendantAdded:Connect(connectStationPrompt)
    elseif stationPanel.Visible then
        local station = stationPanel:GetAttribute("ActiveStation")
        if type(station) == "string" then
            local detail, enabled, note, buttonText = stationDetails(station)
            stationPanel.Description.Text = detail
            stationPanel.Hint.Text = note
            stationPanel.Confirm.Text = buttonText
            setButtonEnabled(stationPanel.Confirm, enabled)
            stationPanel.Confirm.BackgroundTransparency = enabled and 0 or 0.45
            stationPanel.Confirm.TextTransparency = enabled and 0 or 0.25
        end
    end

    -- 펫 상점 창: 펫 알 부화와 보유 펫 장착·해제를 한 창에서 한다.
    local petPanel = hudRoot:FindFirstChild("PetPanel")
    if not petPanel then
        local petWidth = touchLayout and 340 or 400
        local petEggTop = 82
        local petRowTop = petEggTop + #Config.PET_EGGS * 38 + 24
        local petHeight = petRowTop + #Config.PETS * 30 + 12
        petPanel = makePopupPanel("PetPanel", petWidth, petHeight)
        petPanel.ZIndex = 30
        local petTitle = label(petPanel, "Title", "펫 상점", UDim2.fromOffset(20, 10), UDim2.new(1, -88, 0, 28), 18, ACCENT, Enum.Font.SourceSansBold)
        petTitle.ZIndex = 31
        local petClose = makeSmallButton(petPanel, "Close", "닫기", petWidth - 68, 10, 50, 26)
        petClose.ZIndex = 32
        petClose.Activated:Connect(function()
            playClick()
            petPanel.Visible = false
        end)
        local petSummary = label(petPanel, "Summary", "", UDim2.fromOffset(20, 42), UDim2.new(1, -40, 0, 20), 12, GOLD)
        petSummary.ZIndex = 31
        local eggHeader = label(petPanel, "EggHeader", "펫 알", UDim2.fromOffset(20, 64), UDim2.new(1, -40, 0, 16), 12, MUTED, Enum.Font.SourceSansBold)
        eggHeader.ZIndex = 31
        local eggRows = {}
        local y = petEggTop
        for _, egg in ipairs(Config.PET_EGGS) do
            local row = Instance.new("Frame")
            row.Name = egg.Id
            row.BackgroundColor3 = PANEL_ROW
            row.BackgroundTransparency = 0.35
            row.Position = UDim2.fromOffset(14, y)
            row.Size = UDim2.fromOffset(petWidth - 28, 34)
            row.ZIndex = 31
            row.Parent = petPanel
            corner(row, 8)
            local eggLabel = label(row, "Name", "", UDim2.fromOffset(10, 7), UDim2.fromOffset(petWidth - 134, 20), 12, TEXT_COLOR, Enum.Font.SourceSansBold)
            eggLabel.ZIndex = 32
            local hatch = makeSmallButton(row, "Hatch", "부화", petWidth - 28 - 84, 3, 76, 28)
            hatch.ZIndex = 32
            local eggDef = egg
            hatch.Activated:Connect(function()
                playClick()
                remotes:WaitForChild("StateRequest"):FireServer("PetHatch", eggDef.Id)
            end)
            eggRows[egg.Id] = {Name = eggLabel, Button = hatch}
            y += 38
        end
        local petHeader = label(petPanel, "PetHeader", "보유 펫", UDim2.fromOffset(20, petRowTop - 22), UDim2.new(1, -40, 0, 16), 12, MUTED, Enum.Font.SourceSansBold)
        petHeader.ZIndex = 31
        local petRows = {}
        y = petRowTop
        for _, pet in ipairs(Config.PETS) do
            local row = Instance.new("Frame")
            row.Name = pet.Id
            row.BackgroundColor3 = PANEL_ROW
            row.BackgroundTransparency = 0.35
            row.Position = UDim2.fromOffset(14, y)
            row.Size = UDim2.fromOffset(petWidth - 28, 28)
            row.ZIndex = 31
            row.Parent = petPanel
            corner(row, 8)
            local petName = label(row, "Name", "", UDim2.fromOffset(10, 5), UDim2.fromOffset(petWidth - 118, 18), 11, TEXT_COLOR, Enum.Font.SourceSansBold)
            petName.ZIndex = 32
            local equip = makeSmallButton(row, "Equip", "장착", petWidth - 28 - 84, 1, 76, 26)
            equip.ZIndex = 32
            local petDef = pet
            equip.Activated:Connect(function()
                playClick()
                if not Config.petById(petDef.Id) then return end
                local equipped = type(currentState) == "table" and currentState.EquippedPet or ""
                remotes:WaitForChild("StateRequest"):FireServer("PetEquip", equipped == petDef.Id and "" or petDef.Id)
            end)
            petRows[pet.Id] = {Name = petName, Button = equip}
            y += 30
        end

        updatePetPanel = function(state)
            setShownText(petTitle, pick("펫 상점", "Pet Shop"))
            setShownText(petClose, pick("닫기", "Close"))
            setShownText(eggHeader, pick("펫 알", "Pet Eggs"))
            local setComplete = type(state) == "table" and state.PetSetComplete == true
            setShownText(petHeader, setComplete and pick("보유 펫 · 도감 완성 보너스", "Your Pets · collection bonus") or pick("보유 펫", "Your Pets"))
            local coins = math.max(0, math.floor(tonumber(type(state) == "table" and state.Coins) or 0))
            local rebirths = math.max(0, math.floor(tonumber(type(state) == "table" and state.Rebirths) or 0))
            local pets = type(state) == "table" and type(state.Pets) == "table" and state.Pets or {}
            local equippedId = type(state) == "table" and state.EquippedPet or ""
            local equippedPet = Config.petById(equippedId)
            local equippedLevel = equippedPet and math.clamp(math.floor(tonumber(pets[equippedPet.Id]) or 0), 0, Config.PET_MAX_LEVEL) or 0
            if equippedPet and equippedLevel > 0 then
                setShownText(petSummary, pick("장착: %s Lv.%d · %s", "Equipped: %s Lv.%d · %s"):format(
                    Config.textFor(equippedPet, "Name", language), equippedLevel, Config.petEffectText(equippedPet, equippedLevel, language)))
            else
                setShownText(petSummary, pick("장착한 펫 없음", "No pet equipped"))
            end
            for _, egg in ipairs(Config.PET_EGGS) do
                local row = eggRows[egg.Id]
                local text = pick("%s · %s 코인", "%s · %s coins"):format(Config.textFor(egg, "Name", language), formatNumber(egg.Cost))
                if (egg.Rebirth or 0) > 0 then
                    text ..= pick(" · 환생 %d회", " · Rebirth %d"):format(egg.Rebirth)
                end
                setShownText(row.Name, text)
                local enabled = rebirths >= (egg.Rebirth or 0) and coins >= egg.Cost
                setShownText(row.Button, pick("부화", "Hatch"))
                showButtonEnabled(row.Button, enabled)
                row.Button.BackgroundTransparency = enabled and 0 or 0.45
                row.Button.TextTransparency = enabled and 0 or 0.25
            end
            for _, pet in ipairs(Config.PETS) do
                local row = petRows[pet.Id]
                local level = math.clamp(math.floor(tonumber(pets[pet.Id]) or 0), 0, Config.PET_MAX_LEVEL)
                local owned = level > 0
                if owned then
                    setShownText(row.Name, ("%s Lv.%d · %s"):format(Config.textFor(pet, "Name", language), level, Config.petEffectText(pet, level, language)))
                    setShownText(row.Button, equippedId == pet.Id and pick("해제", "Unequip") or pick("장착", "Equip"))
                else
                    setShownText(row.Name, Config.textFor(pet, "Name", language))
                    setShownText(row.Button, pick("미보유", "Locked"))
                end
                showButtonEnabled(row.Button, owned)
                row.Button.BackgroundTransparency = owned and 0 or 0.45
                row.Button.TextTransparency = owned and 0 or 0.25
            end
        end

        openPetPanel = function()
            if type(currentState) ~= "table" then
                showToast(pick("플레이어 정보를 불러오는 중입니다. 잠시 후 다시 시도해 주세요.", "Loading player data. Please try again."))
                return
            end
            for _, otherPanel in ipairs({shopPanel, achievementsPanel, collectionPanel, settingsPanel, mineGoalsPanel, dailyGoalsPanel, stationPanel, specialShopPanel}) do
                if otherPanel then otherPanel.Visible = false end
            end
            petPanel.Visible = true
            playClick()
            updatePetPanel(currentState)
        end
    end
    if updatePetPanel then updatePetPanel(state) end
end

updateActionButtons(nil)

-- 오른쪽 위 패널: 가방 용량·보관 광물·판매 예상 금액 --------------------------

local bagPanel = Instance.new("Frame")
bagPanel.Name = "BagPanel"
bagPanel.AnchorPoint = Vector2.new(1, 0)
bagPanel.Position = UDim2.new(1, -12, 0, 8)
bagPanel.Size = UDim2.fromOffset(uiLayout.BagWidth, 112)
-- 가방 패널도 상태창·팝업과 같은 어두운 세로 그라데이션 표면을 사용한다.
bagPanel.BackgroundColor3 = Color3.new(1, 1, 1)
bagPanel.BackgroundTransparency = 0.06
bagPanel.Parent = hudRoot
corner(bagPanel, 16)
stroke(bagPanel)
panelShade = Instance.new("UIGradient")
panelShade.Name = "PanelShade"
panelShade.Rotation = 90
panelShade.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(44, 58, 80)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(16, 21, 32)),
})
panelShade.Parent = bagPanel

uiLayout.BagTitleLabel = label(bagPanel, "Title", "광물 가방", UDim2.fromOffset(14, 6), UDim2.fromOffset(52, 18), 13, ACCENT, Enum.Font.SourceSansBold)

local collectionBtn = makeSmallButton(bagPanel, "CollectionBtn", "도감", touchLayout and 60 or 68, 5, touchLayout and 40 or 48, 22)
local settingsBtn = makeSmallButton(bagPanel, "SettingsBtn", "설정", touchLayout and 104 or 116, 5, touchLayout and 40 or 48, 22)
local bagToggle = makeSmallButton(bagPanel, "BagToggle", "접기", touchLayout and 148 or 164, 5, touchLayout and 52 or 62, 22)
-- 상단 우측의 작은 버튼은 어두운 패널 위에서도 글자가 또렷하게 보이도록 대비를 고정한다.
for _, button in ipairs({collectionBtn, settingsBtn, bagToggle}) do
    setButtonColors(button, Color3.fromRGB(88, 126, 166), Color3.fromRGB(48, 76, 112))
    button.TextColor3 = Color3.new(1, 1, 1)
    button.TextStrokeColor3 = Color3.fromRGB(12, 20, 32)
    button.TextStrokeTransparency = 0.3
    button.TextSize = 12
end
collectionBtn.Activated:Connect(function()
    playClick()
    togglePanel(collectionPanel)
end)
settingsBtn.Activated:Connect(function()
    playClick()
    togglePanel(settingsPanel)
end)

-- 가방 용량과 다음 강화 가격. 접어 두어도 이 두 줄과 막대, 판매 합계는 보인다.
local bagLabel = label(bagPanel, "Bag", ("가방 0 / %d"):format(DEFAULTS.BagCapacity), UDim2.fromOffset(14, 29), UDim2.fromOffset(uiLayout.BagCountWidth, 18), touchLayout and 12 or 13, TEXT_COLOR, Enum.Font.SourceSansBold)
uiLayout.BagNextLabel = label(bagPanel, "BagNext",
    pick(
        ("다음 %d칸 · %s 코인"):format(Config.BAG_UPGRADES[1].Capacity, formatNumber(Config.BAG_UPGRADES[1].Cost)),
        ("Next %d · %s coins"):format(Config.BAG_UPGRADES[1].Capacity, formatNumber(Config.BAG_UPGRADES[1].Cost))
    ),
    UDim2.fromOffset(uiLayout.BagWidth - 14 - uiLayout.BagNextWidth, 29), UDim2.fromOffset(uiLayout.BagNextWidth, 18), 10, MUTED, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
uiLayout.BagCapBg = Instance.new("Frame")
uiLayout.BagCapBg.Name = "BagCapBg"
uiLayout.BagCapBg.Position = UDim2.fromOffset(14, 50)
uiLayout.BagCapBg.Size = UDim2.fromOffset(uiLayout.BagInnerWidth, 5)
uiLayout.BagCapBg.BackgroundColor3 = Color3.fromRGB(27, 35, 49)
uiLayout.BagCapBg.BorderSizePixel = 0
uiLayout.BagCapBg.Parent = bagPanel
corner(uiLayout.BagCapBg, 3)
uiLayout.BagCapFill = Instance.new("Frame")
uiLayout.BagCapFill.Name = "BagCapFill"
uiLayout.BagCapFill.Size = UDim2.fromScale(0, 1)
uiLayout.BagCapFill.BackgroundColor3 = ACCENT
uiLayout.BagCapFill.BorderSizePixel = 0
uiLayout.BagCapFill.Parent = uiLayout.BagCapBg
corner(uiLayout.BagCapFill, 3)

local bagRows = Instance.new("Frame")
bagRows.Name = "Rows"
bagRows.BackgroundTransparency = 1
bagRows.Position = UDim2.fromOffset(14, uiLayout.BagRowsTop)
bagRows.Size = UDim2.fromOffset(uiLayout.BagInnerWidth, 20)
bagRows.Parent = bagPanel

uiLayout.BagEmpty = label(bagPanel, "Empty", "비어 있음", UDim2.fromOffset(14, uiLayout.BagRowsTop), UDim2.fromOffset(uiLayout.BagInnerWidth, 20), 14, MUTED)

local bagTotalLabel = label(bagPanel, "TotalLabel", "판매 합계", UDim2.fromOffset(14, 84), UDim2.fromOffset(touchLayout and 64 or 90, 20), touchLayout and 11 or 13, MUTED)
local bagTotalValue = label(bagPanel, "TotalValue", "0 코인", UDim2.fromOffset(touchLayout and 82 or 112, 84), UDim2.fromOffset(touchLayout and 104 or 102, 20), 14, GOLD, Enum.Font.SourceSansBold, Enum.TextXAlignment.Right)

local bagCollapsed = touchLayout
local bagExpandedHeight = 112
uiLayout.BagTotalY = 84
local bagEmptyShown = true

local function applyBagLayout()
    bagRows.Visible = not bagCollapsed
    uiLayout.BagEmpty.Visible = (not bagCollapsed) and bagEmptyShown
    local totalY = bagCollapsed and 60 or uiLayout.BagTotalY
    bagTotalLabel.Position = UDim2.fromOffset(14, totalY)
    bagTotalValue.Position = UDim2.fromOffset(touchLayout and 82 or 112, totalY)
    bagToggle.Text = bagCollapsed and pick("펼치기", "Show") or pick("접기", "Hide")
    bagPanel.Size = UDim2.fromOffset(uiLayout.BagWidth, bagCollapsed and uiLayout.BagCollapsedHeight or bagExpandedHeight)
end

bagToggle.Activated:Connect(function()
    playClick()
    bagCollapsed = not bagCollapsed
    applyBagLayout()
end)
applyBagLayout()

-- 가방 줄은 한 번 만들고 그대로 쓴다. 개수·가치가 바뀐 줄만 글자를 고치고, 사라진 광물의 줄만 지운다.
local bagRowCache = {}
local bagShownCount = nil

local function makeBagRow(ore)
    local rowFrame = Instance.new("Frame")
    rowFrame.Name = ore.Id
    rowFrame.BackgroundTransparency = 1
    rowFrame.Position = UDim2.fromOffset(0, 0)
    rowFrame.Size = UDim2.fromOffset(uiLayout.BagInnerWidth, 20)
    rowFrame.Parent = bagRows

    local dot = Instance.new("Frame")
    dot.Name = "Dot"
    dot.Position = UDim2.fromOffset(0, 5)
    dot.Size = UDim2.fromOffset(10, 10)
    dot.BackgroundColor3 = ore.Color
    dot.BorderSizePixel = 0
    dot.Parent = rowFrame
    corner(dot, 5)

    local name = label(rowFrame, "Name", Config.textFor(ore, "Name", language), UDim2.fromOffset(16, 0), UDim2.fromOffset(touchLayout and 48 or 54, 20), language == "en" and 11 or 12, TEXT_COLOR)
    local count = label(rowFrame, "Count", "", UDim2.fromOffset(touchLayout and 66 or 70, 0), UDim2.fromOffset(touchLayout and 34 or 44, 20), 14, TEXT_COLOR, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
    local value = label(rowFrame, "Value", "", UDim2.fromOffset(touchLayout and 102 or 114, 0), UDim2.fromOffset(touchLayout and 70 or 86, 20), 13, GOLD, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
    return { Row = rowFrame, Name = name, Count = count, Value = value, Y = -1 }
end

local function updateBagPanel(state)
    local ores = state.Ores or {}
    local mult = state.Multiplier or 1
    local coinMult = math.max(1, math.floor(tonumber(state.CoinMultiplier) or 1))
    local y = 0
    local shown = 0
    for _, ore in ipairs(Config.ORES) do
        local n = math.floor(ores[ore.Id] or 0)
        local entry = bagRowCache[ore.Id]
        if n > 0 then
            if not entry then
                entry = makeBagRow(ore)
                bagRowCache[ore.Id] = entry
            end
            setShownText(entry.Name, Config.textFor(ore, "Name", language))
            setShownText(entry.Count, "×" .. n)
            local value = Config.stackValue(ore, n, mult) * coinMult
            if language == "en" then
                setShownText(entry.Value, formatNumber(value) .. " coins")
            else
                setShownText(entry.Value, formatNumber(value) .. " 코인")
            end
            if entry.Y ~= y then
                entry.Y = y
                entry.Row.Position = UDim2.fromOffset(0, y)
            end
            y += 20
            shown += 1
        elseif entry then
            entry.Row:Destroy()
            bagRowCache[ore.Id] = nil
        end
    end
    if language == "en" then
        setShownText(bagTotalValue, formatNumber(state.SellTotal or 0) .. " coins")
    else
        setShownText(bagTotalValue, formatNumber(state.SellTotal or 0) .. " 코인")
    end
    if bagShownCount ~= shown then
        bagShownCount = shown
        local rowsHeight = math.max(shown, 1) * 20
        local totalY = uiLayout.BagRowsTop + rowsHeight + 2
        bagEmptyShown = shown == 0
        bagRows.Size = UDim2.fromOffset(uiLayout.BagInnerWidth, rowsHeight)
        uiLayout.BagTotalY = totalY
        bagExpandedHeight = totalY + 28
        applyBagLayout()
    else
        applyBagLayout()
    end
end

-- 환생 상점 패널: 환생 코인으로 영구 혜택을 산다 ---------------

shopPanel = makePopupPanel("ShopPanel", 320, uiLayout.ShopPanelHeight)

local shopTitleLabel = label(shopPanel, "Title", "환생 상점", UDim2.fromOffset(14, 8), UDim2.fromOffset(140, 20), 15, ACCENT, Enum.Font.SourceSansBold)
local shopCoinLabel = label(shopPanel, "Coins", "환생 코인 0", UDim2.fromOffset(14, 29), UDim2.fromOffset(130, 18), 13, GOLD, Enum.Font.SourceSansBold)
local shopHintLabel = label(shopPanel, "Hint", "다음 환생: 환생 코인 +1개", UDim2.fromOffset(146, 29), UDim2.fromOffset(160, 18), 11, MUTED, Enum.Font.SourceSans, Enum.TextXAlignment.Right)

makeCloseButton(shopPanel, 262)

local shopRows = {}
-- 설정/저장 순서는 그대로 두고, 플레이어가 찾기 쉽도록 화면 표시 순서만 조정한다.
local shopDisplayItems = {
    Config.shopItemById("Speed"),
    Config.shopItemById("Value"),
    Config.shopItemById("Luck"),
    Config.shopItemById("MiningSpeed"),
    Config.shopItemById("AutoSell"),
    Config.shopItemById("AutoMine"),
    Config.shopItemById("Reach"),
    Config.shopItemById("RebirthGain"),
    Config.shopItemById("OfflineGain"),
}
for i, item in ipairs(shopDisplayItems) do
    local row = Instance.new("Frame")
    row.Name = item.Id
    row.BackgroundColor3 = item.Id == "MiningSpeed" and Color3.fromRGB(62, 68, 96) or PANEL_ROW
    row.BackgroundTransparency = item.Id == "MiningSpeed" and 0.12 or 0.35
    row.Position = UDim2.fromOffset(14, 52 + (i - 1) * 46)
    row.Size = UDim2.fromOffset(292, 42)
    row.Parent = shopPanel
    corner(row, 8)

    local nameLabel = label(row, "Name", item.Name, UDim2.fromOffset(10, 3), UDim2.fromOffset(94, 18), 14, item.Id == "MiningSpeed" and ACCENT or TEXT_COLOR, Enum.Font.SourceSansBold)
    local levelLabel = label(row, "Level", "", UDim2.fromOffset(70, 3), UDim2.fromOffset(116, 18), 12, ACCENT, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
    local effectLabel = label(row, "Effect", "", UDim2.fromOffset(10, 21), UDim2.fromOffset(176, 16), 11, MUTED, Enum.Font.SourceSans)

    local buy = Instance.new("TextButton")
    buy.Name = "Buy"
    buy.Position = UDim2.fromOffset(192, 5)
    buy.Size = UDim2.fromOffset(90, 32)
    buy.BackgroundColor3 = Color3.fromRGB(108, 62, 150)
    buy.AutoButtonColor = true
    buy.Text = ""
    buy.TextSize = 11
    buy.Font = Enum.Font.SourceSansBold
    Config.applyKoreanFont(buy)
    buy.TextColor3 = Color3.new(1, 1, 1)
    buy.Parent = row
    corner(buy, 8)
    styleButton(buy, Color3.fromRGB(160, 104, 214), Color3.fromRGB(94, 56, 148))

    local remote = remotes:WaitForChild("ShopRequest")
    buy.Activated:Connect(function()
        playClick()
        remote:FireServer(item.Id)
    end)

    shopRows[item.Id] = { Name = nameLabel, Level = levelLabel, Effect = effectLabel, Button = buy }
end

-- 환생 상점 아래 특수 능력 선택 칸. 첫 환생 후 하나를 고르고 자유롭게 바꾼다.
local abilityStartY = 52 + #Config.REBIRTH_SHOP * 46 + 22
uiLayout.ShopAbilityTitle = label(shopPanel, "AbilityTitle", "특수 능력", UDim2.fromOffset(14, abilityStartY - 20), UDim2.fromOffset(120, 16), 12, GOLD, Enum.Font.SourceSansBold)
uiLayout.ShopAbilityHint = label(shopPanel, "AbilityHint", "첫 환생 후 선택", UDim2.fromOffset(146, abilityStartY - 20), UDim2.fromOffset(160, 16), 10, MUTED, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
shopRows.Ability = {}
for i, ability in ipairs(Config.ABILITIES) do
    local row = Instance.new("Frame")
    row.Name = ability.Id
    row.BackgroundColor3 = PANEL_ROW
    row.BackgroundTransparency = 0.35
    row.Position = UDim2.fromOffset(14, abilityStartY + (i - 1) * 38)
    row.Size = UDim2.fromOffset(292, 34)
    row.Parent = shopPanel
    corner(row, 8)

    local nameLabel = label(row, "Name", ability.Name, UDim2.fromOffset(10, 2), UDim2.fromOffset(120, 16), 12, TEXT_COLOR, Enum.Font.SourceSansBold)
    local descLabel = label(row, "Desc", ability.Desc, UDim2.fromOffset(10, 18), UDim2.fromOffset(184, 14), 10, MUTED, Enum.Font.SourceSans)
    local choose = Instance.new("TextButton")
    choose.Name = "Choose"
    choose.Position = UDim2.fromOffset(198, 4)
    choose.Size = UDim2.fromOffset(86, 26)
    choose.BackgroundColor3 = Color3.fromRGB(58, 128, 118)
    choose.AutoButtonColor = true
    choose.Text = ""
    choose.TextSize = 10
    choose.Font = Enum.Font.SourceSansBold
    Config.applyKoreanFont(choose)
    choose.TextColor3 = Color3.new(1, 1, 1)
    choose.Parent = row
    corner(choose, 8)
    styleButton(choose, Color3.fromRGB(72, 180, 164), Color3.fromRGB(34, 106, 96))
    choose.Activated:Connect(function()
        playClick()
        remotes:WaitForChild("StateRequest"):FireServer("Ability", ability.Id)
    end)
    shopRows.Ability[ability.Id] = { Row = row, Name = nameLabel, Desc = descLabel, Button = choose }
end

local function updateShop(state)
    local coins = math.floor(state.RebirthCoins or 0)
    local levels = state.Shop or {}
    -- 환생 상점 머리말: 다음 환생에서 받을 환생 코인 수를 미리 보여 준다.
    local gainLevel = math.max(0, math.floor(tonumber(levels.RebirthGain) or 0))
    local rebirths = math.max(0, math.floor(tonumber(state.Rebirths) or 0))
    local nextReward = Config.nextRebirthReward(rebirths, gainLevel)
    setShownText(shopHintLabel, pick(("다음 환생: 환생 코인 +%d개"):format(nextReward), ("Next: +%d Rebirth coins"):format(nextReward)))
    -- 위에서 정의한 표시 순서로 행 상태도 갱신한다.
    if language == "en" then
        setShownText(shopCoinLabel, "Rebirth coins " .. formatNumber(coins))
    else
        setShownText(shopCoinLabel, "환생 코인 " .. formatNumber(coins))
    end
    for _, item in ipairs(shopDisplayItems) do
        local row = shopRows[item.Id]
        local level = math.clamp(math.floor(tonumber(levels[item.Id]) or 0), 0, item.MaxLevel)
        setShownText(row.Level, ("%d / %d"):format(level, item.MaxLevel))
        -- 0단계일 때는 다음 단계(1단계)에서 얻는 효과를 미리 보여 준다.
        setShownText(row.Effect, Config.shopEffectText(item.Id, math.max(level, 1), language))
        if level >= item.MaxLevel then
            setShownText(row.Button, pick("최고 단계", "MAX"))
            showButtonEnabled(row.Button, false)
        else
            local cost = Config.shopCost(item, level)
            setShownText(row.Button, pick(formatNumber(cost) .. " 환생 코인", formatNumber(cost) .. " Rebirth coins"))
            showButtonEnabled(row.Button, coins >= cost)
        end
    end
    local selectedAbility = type(state.SpecialAbility) == "string" and state.SpecialAbility or ""
    for _, ability in ipairs(Config.ABILITIES) do
        local row = shopRows.Ability[ability.Id]
        if row then
            local unlocked = Config.abilityUnlocked(rebirths, ability.Id)
            local selected = unlocked and selectedAbility == ability.Id
            setShownText(row.Name, Config.textFor(ability, "Name", language))
            setShownText(row.Desc, Config.textFor(ability, "Desc", language))
            if not unlocked then
                setShownText(row.Button, pick("잠금", "Locked"))
                showButtonEnabled(row.Button, false)
                setShown(row.Name, "TextColor3", MUTED)
                setShown(row.Desc, "TextColor3", MUTED)
            elseif selected then
                setShownText(row.Button, pick("선택됨", "Selected"))
                showButtonEnabled(row.Button, false)
                setShown(row.Name, "TextColor3", GREEN)
                setShown(row.Desc, "TextColor3", GREEN)
            else
                setShownText(row.Button, pick("선택", "Choose"))
                showButtonEnabled(row.Button, true)
                setShown(row.Name, "TextColor3", TEXT_COLOR)
                setShown(row.Desc, "TextColor3", MUTED)
            end
        end
    end
end

updateShop({RebirthCoins = DEFAULTS.RebirthCoins, Shop = DEFAULTS.RebirthShop})

-- 환생 미리보기 패널: 확인을 누르기 전에는 아무것도 초기화하지 않는다 ---------------
uiLayout.RebirthPanel = makePopupPanel("RebirthPreviewPanel", 320, 300)
uiLayout.RebirthTitle = label(uiLayout.RebirthPanel, "Title", "환생 미리보기", UDim2.fromOffset(14, 8), UDim2.fromOffset(180, 20), 15, VIOLET, Enum.Font.SourceSansBold)
uiLayout.RebirthClose = makeCloseButton(uiLayout.RebirthPanel, 262)
uiLayout.RebirthText = label(uiLayout.RebirthPanel, "PreviewText", "", UDim2.fromOffset(16, 46), UDim2.fromOffset(288, 148), 13, TEXT_COLOR, Enum.Font.SourceSans)
uiLayout.RebirthText.TextWrapped = true
uiLayout.RebirthText.TextYAlignment = Enum.TextYAlignment.Top
uiLayout.RebirthRequirement = label(uiLayout.RebirthPanel, "Requirement", "", UDim2.fromOffset(16, 200), UDim2.fromOffset(288, 44), 12, MUTED, Enum.Font.SourceSans)
uiLayout.RebirthRequirement.TextWrapped = true
uiLayout.RebirthRequirement.TextYAlignment = Enum.TextYAlignment.Top
uiLayout.RebirthConfirm = makeSmallButton(uiLayout.RebirthPanel, "Confirm", "환생하기", 14, 252, 292, 38)
uiLayout.RebirthConfirm.TextSize = 15
uiLayout.RebirthClose.Activated:Connect(function()
    remotes:WaitForChild("StateRequest"):FireServer("RebirthCancel")
end)
uiLayout.RebirthConfirm.Activated:Connect(function()
    local preview = currentState and currentState.RebirthPreview
    if type(preview) ~= "table" or preview.Ready ~= true then return end
    playClick()
    uiLayout.RebirthPanel.Visible = false
    remotes:WaitForChild("StateRequest"):FireServer("RebirthConfirm")
end)
uiLayout.UpdateRebirthPreview = function(preview, state)
    local mine = Config.mineAreaById(preview.RequiredMine)
    local mineTitle = mine and defText(mine, "Title") or tostring(preview.RequiredMine or "")
    local rebirths = math.max(0, math.floor(tonumber(preview.NextRebirths) or 1) - 1)
    local capacity = math.max(1, math.floor(tonumber(state and state.Capacity) or DEFAULTS.BagCapacity))
    local lines = {
        pick(("환생 %d회차 → %d회차"):format(rebirths, preview.NextRebirths),
            ("Rebirth %d → %d"):format(rebirths, preview.NextRebirths)),
        pick(("광물 가치 +%d%% → +%d%%"):format(preview.ValueBonusBefore, preview.ValueBonusAfter),
            ("Ore value +%d%% → +%d%%"):format(preview.ValueBonusBefore, preview.ValueBonusAfter)),
        pick(("환생 코인 +%d"):format(preview.CoinReward),
            ("Rebirth coins +%d"):format(preview.CoinReward)),
        "",
        pick("초기화", "Reset"),
        pick(("· 코인 %s → 0"):format(formatNumber(preview.Coins)),
            ("· Coins %s → 0"):format(formatNumber(preview.Coins))),
        pick(("· 가방 %d칸 → %d칸 · 광물 %d개 제거"):format(capacity, preview.ResetBagCapacity, preview.OresCleared),
            ("· Bag %d → %d · %d ores removed"):format(capacity, preview.ResetBagCapacity, preview.OresCleared)),
        pick(("· 곡괭이 %d단계 → %d단계"):format(preview.CurrentTier, preview.NextStartingTier),
            ("· Pickaxe tier %d → %d"):format(preview.CurrentTier, preview.NextStartingTier)),
        "",
        pick("유지", "Kept"),
        pick("· 환생 상점 · 특수 능력 · 도감 · 업적", "· Shop · Special ability · Collection · Achievements"),
    }
    setShownText(uiLayout.RebirthText, table.concat(lines, "\n"))
    local requirement
    if preview.Ready then
        requirement = pick(("준비 완료 · %s 기준 곡괭이 %d단계"):format(mineTitle, preview.RequiredTier),
            ("Ready · Tier %d for %s"):format(preview.RequiredTier, mineTitle))
        setShown(uiLayout.RebirthRequirement, "TextColor3", GREEN)
    else
        local missing = {}
        if not preview.TierMet then
            missing[#missing + 1] = pick(("곡괭이 %d단계 필요 (현재 %d단계)"):format(preview.RequiredTier, preview.CurrentTier),
                ("Pickaxe tier %d required (current tier %d)"):format(preview.RequiredTier, preview.CurrentTier))
        end
        if not preview.CostMet then
            missing[#missing + 1] = pick(("코인 %s 부족"):format(formatNumber(math.max(0, preview.Cost - preview.Coins))),
                ("Need %s more coins"):format(formatNumber(math.max(0, preview.Cost - preview.Coins))))
        end
        requirement = table.concat(missing, " · ")
        setShown(uiLayout.RebirthRequirement, "TextColor3", Color3.fromRGB(255, 116, 104))
    end
    setShownText(uiLayout.RebirthRequirement, requirement)
    setShownText(uiLayout.RebirthConfirm, pick("환생하기", "Rebirth"))
    showButtonEnabled(uiLayout.RebirthConfirm, preview.Ready == true)
    for _, other in ipairs({shopPanel, achievementsPanel, collectionPanel, settingsPanel, mineGoalsPanel, dailyGoalsPanel, specialShopPanel}) do
        if other then other.Visible = false end
    end
    uiLayout.RebirthPanel.Visible = true
end

-- 업적 패널: 조건을 채우면 보상을 자동으로 받는다 ---------------

achievementsPanel = makePopupPanel("AchievementsPanel", 320, uiLayout.AchievementsPanelHeight)

local achievementsTitleLabel = label(achievementsPanel, "Title", "업적", UDim2.fromOffset(14, 8), UDim2.fromOffset(120, 20), 15, ACCENT, Enum.Font.SourceSansBold)
local achievementCountLabel = label(achievementsPanel, "Count", ("0 / %d"):format(#Config.ACHIEVEMENTS), UDim2.fromOffset(140, 10), UDim2.fromOffset(112, 18), 12, MUTED, Enum.Font.SourceSans, Enum.TextXAlignment.Right)

makeCloseButton(achievementsPanel, 262)

-- 업적 맨 위에는 지금 광부 등급과 다음 등급까지의 진행도를 보여 준다.
local minerRankUI = {
    Caption = label(achievementsPanel, "RankCaption", "광부 등급", UDim2.fromOffset(14, 44), UDim2.fromOffset(140, 18), 13, GOLD, Enum.Font.SourceSansBold),
    Reward = label(achievementsPanel, "RankReward", "", UDim2.fromOffset(154, 44), UDim2.fromOffset(152, 18), 11, GOLD, Enum.Font.SourceSans, Enum.TextXAlignment.Right),
    Name = label(achievementsPanel, "RankName", "광부 지망생", UDim2.fromOffset(14, 62), UDim2.fromOffset(170, 16), 11, ACCENT, Enum.Font.SourceSans),
    Progress = label(achievementsPanel, "RankProgress", "", UDim2.fromOffset(184, 62), UDim2.fromOffset(122, 16), 11, ACCENT, Enum.Font.SourceSans, Enum.TextXAlignment.Right),
}

-- 광부 등급 아래에는 보스 누적 격파 보상 진행도를 보여 준다.
minerRankUI.BossCaption = label(achievementsPanel, "BossCaption", "보스 누적 보상", UDim2.fromOffset(14, 90), UDim2.fromOffset(140, 18), 13, VIOLET, Enum.Font.SourceSansBold)
minerRankUI.BossReward = label(achievementsPanel, "BossReward", "", UDim2.fromOffset(154, 90), UDim2.fromOffset(152, 18), 11, GOLD, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
minerRankUI.BossCount = label(achievementsPanel, "BossCount", "누적 0번 격파", UDim2.fromOffset(14, 108), UDim2.fromOffset(170, 16), 11, VIOLET, Enum.Font.SourceSans)
minerRankUI.BossProgress = label(achievementsPanel, "BossProgress", "", UDim2.fromOffset(184, 108), UDim2.fromOffset(122, 16), 11, ACCENT, Enum.Font.SourceSans, Enum.TextXAlignment.Right)

local achievementRows = {}
for i, achievement in ipairs(Config.ACHIEVEMENTS) do
    local row = Instance.new("Frame")
    row.Name = achievement.Id
    row.BackgroundColor3 = PANEL_ROW
    row.BackgroundTransparency = 0.35
    row.Position = UDim2.fromOffset(14, 40 + 46 + 46 + (i - 1) * 46)
    row.Size = UDim2.fromOffset(292, 42)
    row.Parent = achievementsPanel
    corner(row, 8)

    local nameLabel = label(row, "Name", achievement.Name, UDim2.fromOffset(10, 3), UDim2.fromOffset(150, 18), 13, TEXT_COLOR, Enum.Font.SourceSansBold)
    local rewardLabel = label(row, "Reward", ("+%d 코인"):format(achievement.Reward), UDim2.fromOffset(160, 3), UDim2.fromOffset(122, 18), 11, GOLD, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
    local textLabel = label(row, "Text", achievement.Text, UDim2.fromOffset(10, 21), UDim2.fromOffset(190, 16), 11, MUTED, Enum.Font.SourceSans)
    local progressLabel = label(row, "Progress", "", UDim2.fromOffset(200, 21), UDim2.fromOffset(82, 16), 11, ACCENT, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
    achievementRows[achievement.Id] = { Name = nameLabel, Reward = rewardLabel, Text = textLabel, Progress = progressLabel }
end

-- 업적 표시에 쓰는 값만 모아 서명을 만든다. 서명이 그대로면 진행도를 다시 계산하지 않는다.
local achievementKey = nil
local function achievementSignature(state)
    local stats = state.Stats or {}
    local unlocked = state.Achievements or {}
    local shop = state.Shop or {}
    local parts = {
        "m" .. tostring(stats.Mined or 0),
        "k" .. tostring(state.MinerRank or 1),
        "s" .. tostring(stats.Sold or 0),
        "p" .. tostring(state.Power or 1),
        "c" .. tostring(state.Capacity or 0),
        "r" .. tostring(state.Rebirths or 0),
        "b" .. tostring(state.BossKills or 0),
    }
    for _, item in ipairs(Config.REBIRTH_SHOP) do
        parts[#parts + 1] = tostring(shop[item.Id] or 0)
    end
    local discoveries = state.Discoveries or {}
    for _, ore in ipairs(Config.ORES) do
        parts[#parts + 1] = discoveries[ore.Id] and "1" or "0"
    end
    local treasures = state.FoundTreasures or {}
    for _, info in ipairs(Config.MINE_GOAL_AREAS) do
        parts[#parts + 1] = treasures[info.Id] and "1" or "0"
    end
    for _, achievement in ipairs(Config.ACHIEVEMENTS) do
        parts[#parts + 1] = unlocked[achievement.Id] and "1" or "0"
    end
    return table.concat(parts, ",")
end

local function updateAchievements(state)
    local key = achievementSignature(state)
    if key == achievementKey then return end
    achievementKey = key
    local unlocked = state.Achievements or {}
    -- 서버 데이터와 같은 이름으로 맞춰 진행도를 계산한다.
    local data = {
        Stats = state.Stats or {},
        PickaxePower = state.Power or 1,
        BagCapacity = state.Capacity or 0,
        Rebirths = state.Rebirths or 0,
        RebirthShop = state.Shop or {},
        Discoveries = state.Discoveries or {},
        FoundTreasures = state.FoundTreasures or {},
    }
    -- 광부 등급: 지금 등급 이름과 다음 등급까지의 누적 채굴 수를 보여 준다.
    local rankIndex = math.clamp(math.floor(tonumber(state.MinerRank) or 1), 1, #Config.MINER_RANKS)
    local rank = Config.MINER_RANKS[rankIndex] or Config.MINER_RANKS[1]
    local nextRank = Config.MINER_RANKS[rankIndex + 1]
    local mined = math.max(0, math.floor(tonumber((state.Stats or {}).Mined) or 0))
    setShownText(minerRankUI.Name, Config.textFor(rank, "Name", language))
    if nextRank then
        setShownText(minerRankUI.Reward, pick("다음 +%d 코인", "Next +%d coins"):format(nextRank.Reward))
        setShownText(minerRankUI.Progress, ("%d / %d"):format(math.clamp(mined, 0, nextRank.Mined), nextRank.Mined))
        setShown(minerRankUI.Progress, "TextColor3", ACCENT)
    else
        setShownText(minerRankUI.Reward, "")
        setShownText(minerRankUI.Progress, pick("최고 등급", "Max rank"))
        setShown(minerRankUI.Progress, "TextColor3", GREEN)
    end
    -- 보스 누적 보상: 현재 격파 수와 다음 보상까지의 진행도를 보여 준다.
    local kills = math.max(0, math.floor(tonumber(state.BossKills) or 0))
    local _, nextBoss = Config.nextBossMilestone(kills)
    local killText
    if language == "en" then
        killText = (kills == 1) and "1 defeat" or (tostring(kills) .. " defeats")
    else
        killText = ("누적 %d번 격파"):format(kills)
    end
    setShownText(minerRankUI.BossCount, killText)
    if nextBoss then
        setShownText(minerRankUI.BossReward, pick("다음 +%d 코인", "Next +%d coins"):format(nextBoss.Reward))
        setShownText(minerRankUI.BossProgress, ("%d / %d"):format(math.clamp(kills, 0, nextBoss.Kills), nextBoss.Kills))
        setShown(minerRankUI.BossProgress, "TextColor3", ACCENT)
    else
        setShownText(minerRankUI.BossReward, "")
        setShownText(minerRankUI.BossProgress, pick("모두 달성", "All done"))
        setShown(minerRankUI.BossProgress, "TextColor3", GREEN)
    end
    local doneCount = 0
    for _, achievement in ipairs(Config.ACHIEVEMENTS) do
        local row = achievementRows[achievement.Id]
        if unlocked[achievement.Id] then
            doneCount += 1
            setShown(row.Name, "TextColor3", GREEN)
            setShownText(row.Progress, pick("완료", "Done"))
            setShown(row.Progress, "TextColor3", GREEN)
        else
            local progress = math.clamp(math.floor(Config.achievementProgress(data, achievement)), 0, achievement.Goal)
            setShown(row.Name, "TextColor3", TEXT_COLOR)
            setShownText(row.Progress, ("%d / %d"):format(progress, achievement.Goal))
            setShown(row.Progress, "TextColor3", ACCENT)
        end
    end
    setShownText(achievementCountLabel, ("%d / %d"):format(doneCount, #Config.ACHIEVEMENTS))
end

updateAchievements({})

-- 광산 목표 패널: 광산별 목표 진행도와 보상 --------------------

mineGoalsPanel = makePopupPanel("MineGoalsPanel", 320, MINE_GOALS_PANEL_HEIGHT)

local mineGoalsTitleLabel = label(mineGoalsPanel, "Title", "광산 목표", UDim2.fromOffset(14, 8), UDim2.fromOffset(120, 20), 15, ACCENT, Enum.Font.SourceSansBold)
local mineGoalsCountLabel = label(mineGoalsPanel, "Count", ("0 / %d"):format(mineGoalTotal), UDim2.fromOffset(140, 10), UDim2.fromOffset(112, 18), 12, MUTED, Enum.Font.SourceSans, Enum.TextXAlignment.Right)

makeCloseButton(mineGoalsPanel, 262)

local mineGoalRows = {}
local mineGoalIndex = 0
for _, info in ipairs(Config.MINE_GOAL_AREAS) do
    for stage, goal in ipairs(Config.MINE_GOALS[info.Id] or {}) do
        mineGoalIndex += 1
        local row = Instance.new("Frame")
        row.Name = goal.Id
        row.BackgroundColor3 = PANEL_ROW
        row.BackgroundTransparency = 0.35
        row.Position = UDim2.fromOffset(14, 40 + (mineGoalIndex - 1) * uiLayout.MineGoalRowHeight)
        row.Size = UDim2.fromOffset(292, 54)
        row.Parent = mineGoalsPanel
        corner(row, 8)

        local nameLabel = label(row, "Name", info.Title, UDim2.fromOffset(10, 4), UDim2.fromOffset(130, 18), 13, TEXT_COLOR, Enum.Font.SourceSansBold)
        local rewardLabel = label(row, "Reward", ("+%d 코인"):format(goal.Reward), UDim2.fromOffset(150, 4), UDim2.fromOffset(132, 18), 11, GOLD, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
        local goalLabel = label(row, "Goal", goal.Text, UDim2.fromOffset(10, 23), UDim2.fromOffset(190, 16), 11, MUTED, Enum.Font.SourceSans)
        local progress = label(row, "Progress", "", UDim2.fromOffset(190, 23), UDim2.fromOffset(92, 16), 11, ACCENT, Enum.Font.SourceSansBold, Enum.TextXAlignment.Right)

        local barBg = Instance.new("Frame")
        barBg.Name = "BarBg"
        barBg.Position = UDim2.fromOffset(10, 42)
        barBg.Size = UDim2.fromOffset(272, 6)
        barBg.BackgroundColor3 = Color3.fromRGB(27, 35, 49)
        barBg.BorderSizePixel = 0
        barBg.Parent = row
        corner(barBg, 4)

        local barFill = Instance.new("Frame")
        barFill.Name = "BarFill"
        barFill.Size = UDim2.fromScale(0, 1)
        barFill.BackgroundColor3 = ACCENT
        barFill.BorderSizePixel = 0
        barFill.Parent = barBg
        corner(barFill, 4)

        mineGoalRows[goal.Id] = { Name = nameLabel, Reward = rewardLabel, GoalText = goalLabel, Progress = progress, BarFill = barFill, Goal = goal, Info = info, Stage = stage }
    end
end

local mineGoalsKey = nil
local function updateMineGoals(state)
    local saved = (state and state.MineGoals) or {}
    local rebirths = math.floor((state and state.Rebirths) or 0)
    -- 화면에 실제로 보여 줄 값(환생 횟수·목표 진행도)으로 서명을 만든다.
    local parts = { tostring(rebirths) }
    for _, info in ipairs(Config.MINE_GOAL_AREAS) do
        for _, goal in ipairs(Config.MINE_GOALS[info.Id] or {}) do
            local progress = math.clamp(math.floor(tonumber(saved[goal.Id]) or 0), 0, goal.Count)
            parts[#parts + 1] = tostring(progress)
        end
    end
    local key = table.concat(parts, ",")
    if key == mineGoalsKey then return end
    mineGoalsKey = key
    local doneCount, totalCount = 0, 0
    for _, info in ipairs(Config.MINE_GOAL_AREAS) do
        local previousDone = true
        for _, goal in ipairs(Config.MINE_GOALS[info.Id] or {}) do
            totalCount += 1
            local row = mineGoalRows[goal.Id]
            local progress = math.clamp(math.floor(tonumber(saved[goal.Id]) or 0), 0, goal.Count)
            if progress >= goal.Count then doneCount += 1 end
            if rebirths < info.Required then
                if language == "en" then
                    setShownText(row.Progress, ("Rebirth %d+"):format(info.Required))
                else
                    setShownText(row.Progress, ("환생 %d회 후"):format(info.Required))
                end
                setShown(row.Progress, "TextColor3", MUTED)
                setShownBar(row.BarFill, 0)
                setShown(row.BarFill, "BackgroundColor3", MUTED)
            elseif not previousDone then
                setShownText(row.Progress, pick("1단계 완료 후", "After stage 1"))
                setShown(row.Progress, "TextColor3", MUTED)
                setShownBar(row.BarFill, 0)
                setShown(row.BarFill, "BackgroundColor3", MUTED)
            elseif progress >= goal.Count then
                setShownText(row.Progress, pick("완료", "Done"))
                setShown(row.Progress, "TextColor3", GREEN)
                setShownBar(row.BarFill, 1)
                setShown(row.BarFill, "BackgroundColor3", GREEN)
            else
                setShownText(row.Progress, ("%d / %d"):format(progress, goal.Count))
                setShown(row.Progress, "TextColor3", ACCENT)
                setShownBar(row.BarFill, math.clamp(progress / goal.Count, 0, 1))
                setShown(row.BarFill, "BackgroundColor3", ACCENT)
            end
            previousDone = previousDone and progress >= goal.Count
        end
    end
    setShownText(mineGoalsCountLabel, ("%d / %d"):format(doneCount, totalCount))
end

updateMineGoals({})

-- 일일 목표 패널: 매일 자정에 새로 시작하는 목표 4개 ---------------

dailyGoalsPanel = makePopupPanel("DailyGoalsPanel", 320, uiLayout.DailyGoalsPanelHeight)


makeCloseButton(dailyGoalsPanel, 262)

local dailyGoalRows = {}
dailyGoalRows.Title = label(dailyGoalsPanel, "Title", "일일 · 주간 목표", UDim2.fromOffset(14, 8), UDim2.fromOffset(160, 20), 14, ACCENT, Enum.Font.SourceSansBold)
dailyGoalRows.Count = label(dailyGoalsPanel, "Count", ("0 / %d"):format(#Config.DAILY_GOALS), UDim2.fromOffset(170, 10), UDim2.fromOffset(82, 18), 12, MUTED, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
for i, goal in ipairs(Config.DAILY_GOALS) do
    local row = Instance.new("Frame")
    row.Name = goal.Id
    row.BackgroundColor3 = PANEL_ROW
    row.BackgroundTransparency = 0.35
    row.Position = UDim2.fromOffset(14, 40 + (i - 1) * 58)
    row.Size = UDim2.fromOffset(292, 50)
    row.Parent = dailyGoalsPanel
    corner(row, 8)

    local textLabel = label(row, "Text", goal.Text, UDim2.fromOffset(10, 4), UDim2.fromOffset(180, 18), 12, TEXT_COLOR, Enum.Font.SourceSansBold)
    local rewardLabel = label(row, "Reward", ("+%d 코인"):format(goal.Reward), UDim2.fromOffset(176, 4), UDim2.fromOffset(106, 18), 11, GOLD, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
    local progress = label(row, "Progress", "", UDim2.fromOffset(10, 21), UDim2.fromOffset(272, 15), 11, ACCENT, Enum.Font.SourceSans)

    local barBg = Instance.new("Frame")
    barBg.Name = "BarBg"
    barBg.Position = UDim2.fromOffset(10, 39)
    barBg.Size = UDim2.fromOffset(272, 5)
    barBg.BackgroundColor3 = Color3.fromRGB(27, 35, 49)
    barBg.BorderSizePixel = 0
    barBg.Parent = row
    corner(barBg, 3)

    local barFill = Instance.new("Frame")
    barFill.Name = "BarFill"
    barFill.Size = UDim2.fromScale(0, 1)
    barFill.BackgroundColor3 = ACCENT
    barFill.BorderSizePixel = 0
    barFill.Parent = barBg
    corner(barFill, 3)

    dailyGoalRows[goal.Id] = { Text = textLabel, Reward = rewardLabel, Progress = progress, BarFill = barFill }
end

local dailyGoalsKey = nil
local function dailyGoalDayOf(state)
    local day = math.floor(tonumber(state and state.DailyGoalDay) or 0)
    if day <= 0 then day = Config.dayNumber(os.time()) end
    return day
end
local function updateDailyGoals(state)
    local saved = (state and state.DailyGoals) or {}
    local day = dailyGoalDayOf(state)
    local rebirths = math.max(0, math.floor(tonumber(state and state.Rebirths) or 0))
    local power = math.max(0, math.floor(tonumber(state and state.Power) or 0))
    local capacity = math.max(0, math.floor(tonumber(state and state.Capacity) or 0))
    local upgradeMaxed = power >= Config.maxPickaxePower() and capacity >= Config.maxBagCapacity()
    local dailyArea = Config.mineAreaById(Config.dailyMineAreaId(day))
    -- 화면에 실제로 보여 줄 진행도·날짜·언어·환생 횟수·최고 단계 여부만 모아 서명을 만든다. 그대로면 다시 계산하지 않는다.
    local parts = { tostring(day), language, tostring(rebirths), tostring(upgradeMaxed) }
    for _, goal in ipairs(Config.DAILY_GOALS) do
        local progress = math.clamp(math.floor(tonumber(saved[goal.Id]) or 0), 0, goal.Count)
        parts[#parts + 1] = tostring(progress)
    end
    local key = table.concat(parts, ",")
    if key == dailyGoalsKey then return end
    dailyGoalsKey = key
    local doneCount = 0
    for _, goal in ipairs(Config.DAILY_GOALS) do
        local row = dailyGoalRows[goal.Id]
        local progress = math.clamp(math.floor(tonumber(saved[goal.Id]) or 0), 0, goal.Count)
        setShownText(row.Text, Config.dailyGoalText(goal, day, language))
        if progress >= goal.Count then
            doneCount += 1
            setShownText(row.Progress, pick("완료", "Done"))
            setShown(row.Progress, "TextColor3", GREEN)
            setShownBar(row.BarFill, 1)
            setShown(row.BarFill, "BackgroundColor3", GREEN)
        elseif goal.AreaGoal and dailyArea and rebirths < dailyArea.Required then
            -- 아직 못 들어가는 광산이 오늘의 목표 광산이면 잠금 문구를 보여 준다.
            setShownText(row.Progress, pick(("환생 %d회 후"):format(dailyArea.Required), ("Rebirth %d+"):format(dailyArea.Required)))
            setShown(row.Progress, "TextColor3", MUTED)
            setShownBar(row.BarFill, 0)
            setShown(row.BarFill, "BackgroundColor3", MUTED)
        elseif goal.Id == "DailyUpgrade" and upgradeMaxed then
            -- 곡괭이와 가방이 모두 최고 단계이면 환생 뒤에 다시 강화할 수 있다고 알려 준다.
            setShownText(row.Progress, pick("환생 후 강화 가능", "Rebirth to upgrade"))
            setShown(row.Progress, "TextColor3", MUTED)
            setShownBar(row.BarFill, 0)
            setShown(row.BarFill, "BackgroundColor3", MUTED)
        else
            if language == "en" then
                setShownText(row.Progress, ("Progress %d / %d"):format(progress, goal.Count))
            else
                setShownText(row.Progress, ("진행 %d / %d"):format(progress, goal.Count))
            end
            setShown(row.Progress, "TextColor3", ACCENT)
            setShownBar(row.BarFill, math.clamp(progress / goal.Count, 0, 1))
            setShown(row.BarFill, "BackgroundColor3", ACCENT)
        end
    end
    setShownText(dailyGoalRows.Count, ("%d / %d"):format(doneCount, #Config.DAILY_GOALS))
end

updateDailyGoals({})

-- 주간 목표: 같은 패널 아래쪽에 월요일마다 새로 시작하는 목표 3개와 완주 보너스를 보여 준다.
local weeklyUI = (function()
    local ui = { Rows = {} }
    local baseY = 40 + #Config.DAILY_GOALS * 58
    ui.Header = label(dailyGoalsPanel, "WeeklyHeader", "주간 목표 · 월요일 초기화", UDim2.fromOffset(14, baseY + 2), UDim2.fromOffset(210, 18), 12, GOLD, Enum.Font.SourceSansBold)
    ui.Count = label(dailyGoalsPanel, "WeeklyCount", ("0 / %d"):format(#Config.WEEKLY_GOALS), UDim2.fromOffset(170, baseY + 4), UDim2.fromOffset(82, 16), 11, MUTED, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
    for i, goal in ipairs(Config.WEEKLY_GOALS) do
        local row = Instance.new("Frame")
        row.Name = goal.Id
        row.BackgroundColor3 = PANEL_ROW
        row.BackgroundTransparency = 0.35
        row.Position = UDim2.fromOffset(14, baseY + 24 + (i - 1) * 58)
        row.Size = UDim2.fromOffset(292, 50)
        row.Parent = dailyGoalsPanel
        corner(row, 8)

        local textLabel = label(row, "Text", goal.Text, UDim2.fromOffset(10, 4), UDim2.fromOffset(180, 18), 12, TEXT_COLOR, Enum.Font.SourceSansBold)
        local rewardLabel = label(row, "Reward", ("+%d 코인"):format(goal.Reward), UDim2.fromOffset(176, 4), UDim2.fromOffset(106, 18), 11, GOLD, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
        local progress = label(row, "Progress", "", UDim2.fromOffset(10, 21), UDim2.fromOffset(272, 15), 11, ACCENT, Enum.Font.SourceSans)

        local barBg = Instance.new("Frame")
        barBg.Name = "BarBg"
        barBg.Position = UDim2.fromOffset(10, 39)
        barBg.Size = UDim2.fromOffset(272, 5)
        barBg.BackgroundColor3 = Color3.fromRGB(27, 35, 49)
        barBg.BorderSizePixel = 0
        barBg.Parent = row
        corner(barBg, 3)

        local barFill = Instance.new("Frame")
        barFill.Name = "BarFill"
        barFill.Size = UDim2.fromScale(0, 1)
        barFill.BackgroundColor3 = ACCENT
        barFill.BorderSizePixel = 0
        barFill.Parent = barBg
        corner(barFill, 3)

        ui.Rows[goal.Id] = { Text = textLabel, Reward = rewardLabel, Progress = progress, BarFill = barFill }
    end
    ui.Bonus = label(dailyGoalsPanel, "WeeklyBonus", "", UDim2.fromOffset(14, baseY + 24 + #Config.WEEKLY_GOALS * 58 + 4), UDim2.fromOffset(292, 18), 12, GOLD, Enum.Font.SourceSansBold)
    ui.Key = nil
ui.Update = function(state)
    local saved = (state and state.WeeklyGoals) or {}
    local week = math.floor(tonumber(state and state.WeeklyGoalWeek) or 0)
    local bonusClaimed = week > 0 and math.floor(tonumber(state and state.WeeklyBonusWeek) or 0) == week
    -- 화면에 보이는 주 번호·언어·보너스 수령 여부·목표 진행도만 모아 서명을 만든다.
    local parts = { tostring(week), language, bonusClaimed and "1" or "0" }
    for _, goal in ipairs(Config.WEEKLY_GOALS) do
        parts[#parts + 1] = tostring(math.clamp(math.floor(tonumber(saved[goal.Id]) or 0), 0, goal.Count))
    end
    local key = table.concat(parts, ",")
    if key == ui.Key then return end
    ui.Key = key
    local doneCount = 0
    for _, goal in ipairs(Config.WEEKLY_GOALS) do
        local row = ui.Rows[goal.Id]
        local progress = math.clamp(math.floor(tonumber(saved[goal.Id]) or 0), 0, goal.Count)
        setShownText(row.Text, Config.textFor(goal, "Text", language))
        setShownText(row.Reward, pick("+%d 코인", "+%d coins"):format(goal.Reward))
        if progress >= goal.Count then
            doneCount += 1
            setShownText(row.Progress, pick("완료", "Done"))
            setShown(row.Progress, "TextColor3", GREEN)
            setShownBar(row.BarFill, 1)
            setShown(row.BarFill, "BackgroundColor3", GREEN)
        else
            if language == "en" then
                setShownText(row.Progress, ("Progress %d / %d"):format(progress, goal.Count))
            else
                setShownText(row.Progress, ("진행 %d / %d"):format(progress, goal.Count))
            end
            setShown(row.Progress, "TextColor3", ACCENT)
            setShownBar(row.BarFill, math.clamp(progress / goal.Count, 0, 1))
            setShown(row.BarFill, "BackgroundColor3", ACCENT)
        end
    end
    setShownText(ui.Count, ("%d / %d"):format(doneCount, #Config.WEEKLY_GOALS))
    local bonusCoins = Config.WEEKLY_BONUS_REBIRTH_COINS
    if bonusClaimed then
        setShownText(ui.Bonus, pick("이번 주 완주 보너스 받음", "Weekly bonus claimed this week"))
        setShown(ui.Bonus, "TextColor3", GREEN)
    else
        setShownText(ui.Bonus, pick("%d개 완료 보너스: 환생 코인 +%d개", "All %d done: +%d Rebirth %s"):format(#Config.WEEKLY_GOALS, bonusCoins, bonusCoins == 1 and "coin" or "coins"))
        setShown(ui.Bonus, "TextColor3", GOLD)
    end
end
    ui.Update({})
    return ui
end)()

-- 특별 상점 패널: Robux로 스타터 팩·2배 코인 패스·코인 묶음을 판다 ---

local SPECIAL_SHOP_OFFERS = {}
local function addSpecialShopOffer(key, kind, id, nameKo, nameEn, descKo, descEn)
    if (tonumber(id) or 0) <= 0 then return end
    SPECIAL_SHOP_OFFERS[#SPECIAL_SHOP_OFFERS + 1] = {
        Key = key, Kind = kind, Id = id,
        NameKo = nameKo, NameEn = nameEn, DescKo = descKo, DescEn = descEn,
    }
end

local monetization = Config.MONETIZATION or {}
local starterOffer = monetization.STARTER_PACK
if starterOffer then
    addSpecialShopOffer("StarterPack", "Pass", starterOffer.PassId, "스타터 팩", "Starter Pack",
        "코인 " .. formatNumber(starterOffer.Coins) .. "개 + 환생 코인 " .. formatNumber(starterOffer.RebirthCoins) .. "개 · 계정당 1회",
        formatNumber(starterOffer.Coins) .. " coins + " .. formatNumber(starterOffer.RebirthCoins) .. " Rebirth coin · once per account")
end
local doubleOffer = monetization.DOUBLE_COINS
if doubleOffer then
    addSpecialShopOffer("DoubleCoins", "Pass", doubleOffer.PassId, "2배 코인 패스", "2x Coins Pass",
        "광물 판매 코인 2배 · 영구", "2x ore sale coins · permanent")
end
local skinOffer = monetization.PICKAXE_SKIN
if skinOffer then
    addSpecialShopOffer("PickaxeSkin", "SkinPass", skinOffer.PassId, "곡괭이 외형 패스", "Pickaxe Skin Pass",
        "곡괭이 외형 3종 · 영구", "3 pickaxe skins · permanent")
end
local hasCoinPacks = false
for _, pack in ipairs(monetization.COIN_PACKS or {}) do
    if (tonumber(pack.ProductId) or 0) > 0 then hasCoinPacks = true end
    addSpecialShopOffer(pack.Id, "Product", pack.ProductId,
        "코인 " .. formatNumber(pack.Coins) .. "개", formatNumber(pack.Coins) .. " coins",
        "즉시 지급", "Instant delivery")
end

local specialShopHeight = 44 + #SPECIAL_SHOP_OFFERS * 62 + 10
if hasCoinPacks then specialShopHeight += 24 end
specialShopPanel = makePopupPanel("SpecialShopPanel", 320, specialShopHeight)
local specialShopTitleLabel = label(specialShopPanel, "Title", "특별 상점", UDim2.fromOffset(14, 8), UDim2.fromOffset(180, 20), 15, ACCENT, Enum.Font.SourceSansBold)
makeCloseButton(specialShopPanel, 262)

local specialOffersEnabled = {}
local specialOfferInfo = {}
local specialShopRows = {}
local specialShopCoinHeader = nil
local specialShopY = 44
local coinHeaderShown = false
for _, offer in ipairs(SPECIAL_SHOP_OFFERS) do
    if offer.Kind == "Product" and not coinHeaderShown then
        coinHeaderShown = true
        specialShopCoinHeader = label(specialShopPanel, "CoinHeader", "코인 묶음", UDim2.fromOffset(14, specialShopY), UDim2.fromOffset(200, 18), 13, GOLD, Enum.Font.SourceSansBold)
        specialShopY += 24
    end
    local row = Instance.new("Frame")
    row.Name = offer.Key
    row.BackgroundColor3 = PANEL_ROW
    row.BackgroundTransparency = 0.35
    row.Position = UDim2.fromOffset(14, specialShopY)
    row.Size = UDim2.fromOffset(292, 54)
    row.Parent = specialShopPanel
    corner(row, 8)

    local nameLabel = label(row, "Name", offer.NameKo, UDim2.fromOffset(10, 4), UDim2.fromOffset(170, 18), 13, TEXT_COLOR, Enum.Font.SourceSansBold)
    local descLabel = label(row, "Desc", offer.DescKo, UDim2.fromOffset(10, 22), UDim2.fromOffset(172, 28), 10, MUTED, Enum.Font.SourceSans)
    descLabel.TextWrapped = true

    local buy = Instance.new("TextButton")
    buy.Name = "Buy"
    buy.Position = UDim2.fromOffset(188, 11)
    buy.Size = UDim2.fromOffset(94, 32)
    buy.BackgroundColor3 = Color3.fromRGB(140, 82, 28)
    buy.AutoButtonColor = true
    buy.Text = ""
    buy.TextSize = 11
    buy.Font = Enum.Font.SourceSansBold
    Config.applyKoreanFont(buy)
    buy.TextColor3 = Color3.new(1, 1, 1)
    buy.Parent = row
    corner(buy, 8)
    styleButton(buy, Color3.fromRGB(232, 158, 66), Color3.fromRGB(140, 82, 28))

    local offerDef = offer
    buy.Activated:Connect(function()
        playClick()
        -- 외형 패스를 보유하면 버튼으로 다음 외형을 골라 바꾼다.
        if offerDef.Kind == "SkinPass" and type(currentState) == "table" and currentState.SkinPassOwned == true then
            remotes:WaitForChild("StateRequest"):FireServer("Skin", Config.nextPickaxeSkin(currentState.PickaxeSkin))
            return
        end
        if not specialOffersEnabled[offerDef.Key] then return end
        local ok
        if offerDef.Kind == "Pass" or offerDef.Kind == "SkinPass" then
            ok = pcall(function() MarketplaceService:PromptGamePassPurchase(player, offerDef.Id) end)
        else
            ok = pcall(function() MarketplaceService:PromptProductPurchase(player, offerDef.Id) end)
        end
        if not ok then
            showToast(pick("결제 창을 열 수 없습니다. 잠시 후 다시 시도해 주세요.", "Could not open the purchase prompt. Please try again."))
        end
    end)

    specialShopRows[offer.Key] = {Offer = offer, Row = row, Name = nameLabel, Desc = descLabel, Button = buy}
    specialShopY += 62
end

local function updateSpecialShop(state)
    if #SPECIAL_SHOP_OFFERS == 0 then return end
    setShownText(specialShopTitleLabel, pick("특별 상점", "Special Shop"))
    if specialShopCoinHeader then
        setShownText(specialShopCoinHeader, pick("코인 묶음", "Coin Packs"))
    end
    local starterGranted = type(state) == "table" and state.StarterPackGranted == true
    local starterOwned = type(state) == "table" and state.StarterPackOwned == true
    local doubleActive = type(state) == "table" and (state.DoubleCoinsActive == true or (tonumber(state.CoinMultiplier) or 1) > 1)
    local skinOwned = type(state) == "table" and state.SkinPassOwned == true
    local currentSkin = Config.pickaxeSkinById(type(state) == "table" and state.PickaxeSkin or nil)
    for _, offer in ipairs(SPECIAL_SHOP_OFFERS) do
        local row = specialShopRows[offer.Key]
        setShownText(row.Name, pick(offer.NameKo, offer.NameEn))
        setShownText(row.Desc, pick(offer.DescKo, offer.DescEn))
        if offer.Key == "PickaxeSkin" and skinOwned then
            setShownText(row.Desc, pick("현재 외형: %s · 누르면 다음 외형", "Current skin: %s · tap for next"):format(pick(currentSkin.Name, currentSkin.NameEn)))
        end
        local lockedText = nil
        if offer.Key == "StarterPack" then
            if starterGranted then lockedText = pick("구매 완료", "Complete")
            elseif starterOwned then lockedText = pick("지급 확인 중", "Granting") end
        elseif offer.Key == "DoubleCoins" and doubleActive then
            lockedText = pick("보유 중", "Owned")
        elseif offer.Key == "PickaxeSkin" and skinOwned then
            lockedText = pick("외형 바꾸기", "Change Skin")
        end
        local enabled = false
        local buttonText = lockedText
        if not buttonText then
            local info = specialOfferInfo[offer.Key]
            if info and not info.Failed and info.IsForSale and info.Price then
                buttonText = formatNumber(info.Price) .. " Robux"
                enabled = true
            elseif info and info.Loaded then
                buttonText = pick("구매 불가", "Unavailable")
            else
                buttonText = pick("확인 중", "Loading")
            end
        end
                setShownText(row.Button, buttonText)
        if offer.Key == "PickaxeSkin" and skinOwned then enabled = true end
        showButtonEnabled(row.Button, enabled)
        specialOffersEnabled[offer.Key] = enabled
    end
end

local function fetchSpecialOfferInfo(offer)
    local infoType = offer.Kind == "Pass" and Enum.InfoType.GamePass or Enum.InfoType.Product
    local ok, info = pcall(function()
        return MarketplaceService:GetProductInfo(offer.Id, infoType)
    end)
    if ok and type(info) == "table" then
        local price = tonumber(info.PriceInRobux)
        specialOfferInfo[offer.Key] = {
            Loaded = true, Failed = false, Price = price,
            IsForSale = info.IsForSale == true and price ~= nil,
        }
    else
        specialOfferInfo[offer.Key] = {Loaded = true, Failed = true, IsForSale = false}
    end
    updateSpecialShop(currentState)
end

refreshSpecialShopPrices = function()
    for _, offer in ipairs(SPECIAL_SHOP_OFFERS) do
        if (tonumber(offer.Id) or 0) > 0 then
            local info = specialOfferInfo[offer.Key]
            if not info or info.Failed then
                task.spawn(fetchSpecialOfferInfo, offer)
            end
        end
    end
end

updateSpecialShop(nil)

-- 광물 도감 패널: 처음 캔 광물을 기록하고 보상을 준다 ---------------

collectionPanel = makePopupPanel("CollectionPanel", uiLayout.CollectionWidth, uiLayout.CollectionHeight)

local collectionTitleLabel = label(collectionPanel, "Title", "광물 도감", UDim2.fromOffset(14, 8), UDim2.fromOffset(120, 20), 15, ACCENT, Enum.Font.SourceSansBold)
local collectionCountLabel = label(collectionPanel, "Count", ("0 / %d"):format(#Config.ORES), UDim2.fromOffset(250, 10), UDim2.fromOffset(100, 18), 12, MUTED, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
makeCloseButton(collectionPanel, uiLayout.CollectionWidth - 60)

local collectionRows = {}
for i, ore in ipairs(Config.ORES) do
    local column = (i - 1) % uiLayout.CollectionColumns
    local rowIndex = math.floor((i - 1) / uiLayout.CollectionColumns)
    local row = Instance.new("Frame")
    row.Name = ore.Id
    row.BackgroundColor3 = PANEL_ROW
    row.BackgroundTransparency = 0.35
    row.Position = UDim2.fromOffset(14 + column * 198, 52 + rowIndex * 44)
    row.Size = UDim2.fromOffset(192, 40)
    row.Parent = collectionPanel
    corner(row, 8)

    local dot = Instance.new("Frame")
    dot.Name = "Dot"
    dot.Position = UDim2.fromOffset(10, 14)
    dot.Size = UDim2.fromOffset(10, 10)
    dot.BackgroundColor3 = ore.Color
    dot.BorderSizePixel = 0
    dot.Parent = row
    corner(dot, 5)

    local nameLabel = label(row, "Name", ore.Name, UDim2.fromOffset(26, 3), UDim2.fromOffset(94, 18), 13, TEXT_COLOR, Enum.Font.SourceSansBold)
    local rewardLabel = label(row, "Reward", ("첫 발견 +%d 코인"):format(ore.DiscoverReward or 0), UDim2.fromOffset(26, 21), UDim2.fromOffset(94, 16), 10, MUTED, Enum.Font.SourceSans)
    local recordLabel = label(row, "Record", "", UDim2.fromOffset(118, 21), UDim2.fromOffset(64, 16), 9, ACCENT, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
    local statusLabel = label(row, "Status", "미발견", UDim2.fromOffset(120, 4), UDim2.fromOffset(64, 18), 10, MUTED, Enum.Font.SourceSansBold, Enum.TextXAlignment.Right)
    collectionRows[ore.Id] = { Name = nameLabel, Reward = rewardLabel, Record = recordLabel, Status = statusLabel }
end
-- 완성 보상 줄은 새 최상위 local을 만들지 않으려고 같은 표에 담아 둔다.
collectionRows.Bonus = label(collectionPanel, "Bonus", "", UDim2.fromOffset(14, 52 + math.ceil(#Config.ORES / uiLayout.CollectionColumns) * 44 + 2), UDim2.fromOffset(uiLayout.CollectionWidth - 28, 16), 10, MUTED, Enum.Font.SourceSans)

local collectionKey = nil
local function updateCollection(state)
    local discovered = state.Discoveries or {}
    local records = state.DiscoveryRecords or {}
    local rewards = type(state.CollectionRewards) == "table" and state.CollectionRewards or {}
    local parts = {}
    for _, ore in ipairs(Config.ORES) do
        local rec = discovered[ore.Id] and records[ore.Id]
        parts[#parts + 1] = discovered[ore.Id] and ("1:" .. tostring(rec and rec.Area or "")) or "0"
    end
    for _, area in ipairs(Config.MINE_AREAS) do
        parts[#parts + 1] = rewards[area.Id] and "1" or "0"
    end
    local key = table.concat(parts, ",")
    if key == collectionKey then return end
    collectionKey = key
    local count = 0
    for _, ore in ipairs(Config.ORES) do
        local row = collectionRows[ore.Id]
        if discovered[ore.Id] then
            count += 1
            setShownText(row.Status, pick("발견", "Found"))
            setShown(row.Status, "TextColor3", GREEN)
            local rec = records[ore.Id]
            local area = rec and rec.Area and Config.mineAreaById(rec.Area)
            setShownText(row.Record, area and Config.textFor(area, "Title", language) or "")
            setShown(row.Record, "TextColor3", ACCENT)
        else
            setShownText(row.Status, pick("미발견", "Not found"))
            setShown(row.Status, "TextColor3", MUTED)
            -- 아직 못 찾은 광물은 어느 광산에서 나오는지 흐리게 알려 준다.
            local sourceArea = Config.oreMineArea(ore.Id)
            setShownText(row.Record, sourceArea and Config.textFor(sourceArea, "Title", language) or "")
            setShown(row.Record, "TextColor3", MUTED)
        end
    end
    setShownText(collectionCountLabel, ("%d / %d"):format(count, #Config.ORES))
    local bonusParts = {}
    for _, area in ipairs(Config.MINE_AREAS) do
        local title = Config.textFor(area, "Short", language)
        if rewards[area.Id] then
            bonusParts[#bonusParts + 1] = title .. " ✓"
        else
            bonusParts[#bonusParts + 1] = ("%s %d"):format(title, Config.COLLECTION_REWARDS[area.Id] or 0)
        end
    end
    setShownText(collectionRows.Bonus, pick("광산 도감 완성 보상: ", "Collection bonus: ") .. table.concat(bonusParts, " · "))
end

updateCollection({})

-- 설정 패널: 소리와 화면 효과를 기기에서 바꾼다 ---------------

settingsPanel = makePopupPanel("SettingsPanel", 320, 52 + 3 * 46 + 10)

local settingsTitleLabel = label(settingsPanel, "Title", "설정", UDim2.fromOffset(14, 8), UDim2.fromOffset(120, 20), 15, ACCENT, Enum.Font.SourceSansBold)
makeCloseButton(settingsPanel, 262)

local soundToggle = makeSmallButton(settingsPanel, "SoundToggle", "소리: 켜짐", 14, 52, 292, 40)
soundToggle.TextSize = 14
local effectsToggle = makeSmallButton(settingsPanel, "EffectsToggle", "효과: 보통", 14, 98, 292, 40)
effectsToggle.TextSize = 14
languageToggle = makeSmallButton(settingsPanel, "LanguageToggle", "언어: 한국어 → English", 14, 144, 292, 40)
languageToggle.TextSize = 14

local function applySettings()
    if language == "en" then
        setShownText(soundToggle, soundMuted and "Sound: Off" or "Sound: On")
        setShownText(effectsToggle, effectsReduced and "Effects: Reduced" or "Effects: Normal")
        setShownText(languageToggle, "Language: English → 한국어")
    else
        setShownText(soundToggle, soundMuted and "소리: 꺼짐" or "소리: 켜짐")
        setShownText(effectsToggle, effectsReduced and "효과: 줄이기" or "효과: 보통")
        setShownText(languageToggle, "언어: 한국어 → English")
    end
    setPlayerAttributeIfChanged("SoundMuted", soundMuted)
    setPlayerAttributeIfChanged("EffectsReduced", effectsReduced)
    if languageReady then setPlayerAttributeIfChanged("Language", language) end
    -- EffectsReduced 변경 신호가 그래픽 프로필을 다시 적용하고 캐시된 효과를 갱신한다.
end

local function sendSettings()
    remotes:WaitForChild("StateRequest"):FireServer("Settings", {
        SoundMuted = soundMuted,
        EffectsReduced = effectsReduced,
        Language = language,
    })
end

soundToggle.Activated:Connect(function()
    soundMuted = not soundMuted
    playClick()
    applySettings()
    sendSettings()
    if language == "en" then
        showToast(soundMuted and "Sound off." or "Sound on.")
    else
        showToast(soundMuted and "소리를 껐습니다." or "소리를 켰습니다.")
    end
end)

effectsToggle.Activated:Connect(function()
    effectsReduced = not effectsReduced
    playClick()
    applySettings()
    sendSettings()
    if language == "en" then
        showToast(effectsReduced and "Effects reduced." or "Effects set to normal.")
    else
        showToast(effectsReduced and "화면 효과를 줄였습니다." or "화면 효과를 보통으로 되돌렸습니다.")
    end
end)

-- 언어 버튼: 누르는 즉시 화면을 바꾸고 서버 저장 데이터에도 언어를 보낸다.
languageToggle.Activated:Connect(function()
    language = language == "en" and "ko" or "en"
    playClick()
    applySettings()
    applyLanguageUI()
    sendSettings()
    if language == "en" then
        showToast("Language set to English.")
    else
        showToast("언어를 한국어로 바꿨습니다.")
    end
end)

-- 서버 저장 데이터의 설정을 화면에 적용한다. 값이 그대로면 화면을 다시 계산하지 않는다.
local function applySettingsFromState(settings)
    if type(settings) ~= "table" then return end
    local muted = settings.SoundMuted == true
    local reduced = settings.EffectsReduced == true
    local lang = Config.normalizeLanguage(settings.Language)
    if settingsInitialized and muted == soundMuted and reduced == effectsReduced and lang == language then return end
    local languageChanged = lang ~= language
    settingsInitialized = true
    soundMuted = muted
    effectsReduced = reduced
    language = lang
    applySettings()
    if languageChanged then applyLanguageUI() end
end

-- 월드 간판과 프롬프트 문구도 화면 언어에 맞춘다. 원래 한국어 문구를 기억해 두고 되돌린다.
local WORLD_EN = {
    ["광물을 캐고, 팔고, 환생하세요!"] = "Mine, sell, and rebirth!",
    ["판매소"] = "Sales Pad",
    ["광물을 코인으로"] = "Turn ores into coins",
    ["곡괭이 강화"] = "Pickaxe Upgrade",
    ["공격력 강화"] = "Increase power",
    ["가방 강화"] = "Bag Upgrade",
    ["최대 칸 수 확장"] = "Expand bag capacity",
    ["환생"] = "Rebirth",
    ["가치 +25%, 처음부터"] = "Value +25%, start over",
    ["심층 광산"] = "Deep Mine",
    ["용암 광산"] = "Lava Mine",
    ["빙하 광산"] = "Frost Mine",
    ["광물 판매"] = "Sell ores",
    ["강화하기"] = "Upgrade",
    ["환생하기 (길게 누르기)"] = "Rebirth (hold)",
    ["들어가기"] = "Enter",
    ["열기"] = "Open",
    ["숨은 보물상자"] = "Hidden Treasure",
    ["작동하기"] = "Activate",
    ["탐사 장치"] = "Exploration Device",
    ["공명시키기"] = "Align",
    ["룬 1"] = "Rune 1",
    ["룬 2"] = "Rune 2",
    ["룬 3"] = "Rune 3",
    ["수령하기"] = "Claim",
    ["탐험 보상"] = "Exploration Reward",
    ["나가기"] = "Exit",
    ["로비"] = "Lobby",
    ["채굴"] = "Mine",
    ["봉인된 옛 갱도"] = "Sealed Old Tunnel",
    ["환생하면 로비에서 더 깊은 광산이 열립니다"] = "Rebirth opens the deeper mines in the lobby",
    ["로비 안내"] = "Lobby Guide",
    ["왼쪽 판매·환생 · 오른쪽 강화 · 앞쪽 광산"] = "Left: Sell & Rebirth · Right: Upgrades · Ahead: Mines",
    ["특별 상점"] = "Special Shop",
    ["한정 상품 · 코인 팩"] = "Limited offers · Coin packs",
    ["펫 상점"] = "Pet Shop",
    ["펫 알 부화 · 펫 장착"] = "Hatch pet eggs · Equip pets",
    ["펫 보기"] = "View pets",
}
-- 광물 이름은 광물 표의 영문 이름을 그대로 쓴다. 채굴 프롬프트의 광물 이름과 동작 문구도 함께 바뀐다.
for _, ore in ipairs(Config.ORES) do
    WORLD_EN[ore.Name] = Config.textFor(ore, "Name", "en")
end
local WORLD_EN_PATTERNS = {
    { "^환생 (%d+)회 후 개방$", function(count)
        return "Unlocks after " .. count .. (count == "1" and " rebirth" or " rebirths")
    end },
}
local worldTextOriginals = setmetatable({}, {__mode = "k"})
local worldVisibilityOriginals = setmetatable({}, {__mode = "k"})

local function translateWorldText(text)
    if language ~= "en" or type(text) ~= "string" then return text end
    local direct = WORLD_EN[text]
    if direct then return direct end
    for _, pair in ipairs(WORLD_EN_PATTERNS) do
        local out, count = text:gsub(pair[1], pair[2])
        if count > 0 then return out end
    end
    return text
end

local function localizeWorldInstance(inst)
    if not languageReady then
        if inst:IsA("TextLabel") then
            if not worldVisibilityOriginals[inst] then
                worldVisibilityOriginals[inst] = {Visible = inst.Visible}
            end
            inst.Visible = false
        elseif inst:IsA("ProximityPrompt") then
            if not worldVisibilityOriginals[inst] then
                worldVisibilityOriginals[inst] = {Enabled = inst.Enabled}
            end
            inst.Enabled = false
        end
        return
    end

    if inst:IsA("TextLabel") then
        local current = inst.Text
        local entry = worldTextOriginals[inst]
        if type(entry) ~= "table" or entry.Original == nil then
            entry = {Original = current, Applied = current}
            worldTextOriginals[inst] = entry
        elseif entry.Applied ~= current then
            -- 체력 표시처럼 다른 코드가 글자를 바꿨으면 바뀐 글자를 새 기준으로 삼는다.
            entry.Original = current
        end
        local mapped = translateWorldText(entry.Original)
        if inst.Text ~= mapped then inst.Text = mapped end
        entry.Applied = mapped
    elseif inst:IsA("ProximityPrompt") then
        local actionText = inst.ActionText
        local objectText = inst.ObjectText
        local entry = worldTextOriginals[inst]
        if type(entry) ~= "table" or entry.ActionOriginal == nil then
            entry = {
                ActionOriginal = actionText,
                ActionApplied = actionText,
                ObjectOriginal = objectText,
                ObjectApplied = objectText,
            }
            worldTextOriginals[inst] = entry
        else
            -- 실행 중 다른 코드가 프롬프트 문구를 바꿨으면 바뀐 문구를 새 기준으로 삼는다.
            if entry.ActionApplied ~= actionText then entry.ActionOriginal = actionText end
            if entry.ObjectApplied ~= objectText then entry.ObjectOriginal = objectText end
        end
        local action = translateWorldText(entry.ActionOriginal or "")
        local object = translateWorldText(entry.ObjectOriginal or "")
        if inst.ActionText ~= action then inst.ActionText = action end
        if inst.ObjectText ~= object then inst.ObjectText = object end
        entry.ActionApplied = action
        entry.ObjectApplied = object
    end

    local visibility = worldVisibilityOriginals[inst]
    if inst:IsA("TextLabel") then
        -- 다른 스크립트가 먼저 숨겼거나 기록이 없어도 준비가 끝나면 기본값(true)으로 보여 준다.
        local wantVisible = true
        if visibility and visibility.Visible ~= nil then wantVisible = visibility.Visible end
        if inst.Visible ~= wantVisible then inst.Visible = wantVisible end
    elseif inst:IsA("ProximityPrompt") then
        local wantEnabled = true
        if visibility and visibility.Enabled ~= nil then wantEnabled = visibility.Enabled end
        if inst.Enabled ~= wantEnabled then inst.Enabled = wantEnabled end
    end
    if visibility then worldVisibilityOriginals[inst] = nil end
end

local function applyWorldLanguage()
    for _, inst in ipairs(workspace:GetDescendants()) do
        localizeWorldInstance(inst)
    end
end

if workspace.DescendantAdded then
    workspace.DescendantAdded:Connect(function(inst)
        localizeWorldInstance(inst)
        if inst.GetDescendants then
            for _, child in ipairs(inst:GetDescendants()) do
                localizeWorldInstance(child)
            end
        end
    end)
end

applySettings()
applyWorldLanguage()

-- 다음에 갈 곳을 알려 주는 빛 기둥 ----------------------------

local GUIDE_COLOR = Color3.fromRGB(120, 225, 255)
local beam = nil
local beamTarget = nil
local guideHighlight = nil
local guideHighlightTarget = nil
local oreHighlight = nil
local oreHighlightTarget = nil

local function clearBeam()
    if beam then
        beam:Destroy()
        beam = nil
    end
    if guideHighlight then
        guideHighlight:Destroy()
        guideHighlight = nil
    end
    if oreHighlight then
        oreHighlight:Destroy()
        oreHighlight = nil
    end
    beamTarget = nil
    guideHighlightTarget = nil
    oreHighlightTarget = nil
end

-- 로비 부품은 Workspace.DeepMineWorld.Lobby 안에 있다.
local function findLobbyPart(name)
    local world = workspace:FindFirstChild("DeepMineWorld")
    if not world then
        world = workspace:WaitForChild("DeepMineWorld", 10)
    end
    local lobby = world and world:FindFirstChild("Lobby")
    return lobby and lobby:FindFirstChild(name)
end

local BEAM_HEIGHT = 46

-- 목표 발판과 광물에 같은 색 테두리 발광을 씌워 빛 기둥만으로 놓치지 않게 한다.
local function guideHighlightFor(existing, name)
    if existing and existing.Parent then return existing end
    local highlight = Instance.new("Highlight")
    highlight.Name = name
    highlight.FillColor = GUIDE_COLOR
    highlight.OutlineColor = Color3.fromRGB(190, 245, 255)
    highlight.FillTransparency = 0.65
    highlight.OutlineTransparency = 0.05
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.Enabled = false
    highlight.Parent = workspace
    return highlight
end

-- 일반 광산 안에 있을 때만 가장 가까운 살아 있는 광물을 고른다. 로비에서는 발판만 강조한다.
local function findGuideOre(target)
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local origin = hrp and hrp.Position
    if not origin or origin.Y < -10 or origin.Y > 40 then return nil end
    if math.abs(origin.X) > 45 or origin.Z < -202 or origin.Z > -22 then return nil end
    local world = workspace:FindFirstChild("DeepMineWorld")
    local folder = world and world:FindFirstChild("Mine")
    if not folder then return nil end
    local best, bestDistance = nil, math.huge
    for _, block in ipairs(folder:GetChildren()) do
        if block:IsA("BasePart") and block:GetAttribute("OreId") ~= nil then
            local health = block:GetAttribute("Health")
            if type(health) ~= "number" or health > 0 then
                local distance = (block.Position - origin).Magnitude
                if distance < bestDistance then
                    best, bestDistance = block, distance
                end
            end
        end
    end
    return best
end

-- 같은 대상에 빛 기둥이 이미 서 있으면 부품을 다시 찾지 않는다.
-- 기둥이 없을 때(로비 부품이 늦게 준비된 경우 등)는 다시 찾아 세운다.
local function setGuideTarget(quest)
    local targetName = quest and quest.Target or nil
    local target = targetName and findLobbyPart(targetName) or nil
    if not target then
        clearBeam()
        return
    end
    local newBeam = false
    if not beam or not beam.Parent then
        beam = Instance.new("Part")
        beam.Name = "GuideBeam"
        beam.Anchored = true
        beam.CanCollide = false
        beam.CanTouch = false
        beam.CanQuery = false
        beam.Material = Enum.Material.Neon
        beam.Color = GUIDE_COLOR
        beam.Transparency = 0.45
        beam.Size = Vector3.new(2.2, BEAM_HEIGHT, 2.2)
        beam.Parent = workspace
        newBeam = true
    end
    if newBeam or beamTarget ~= targetName then
        local p = target.Position
        beam.CFrame = CFrame.new(p.X, BEAM_HEIGHT / 2, p.Z)
    end
    beamTarget = targetName
    guideHighlight = guideHighlightFor(guideHighlight, "GuideHighlight")
    if guideHighlightTarget ~= target or not guideHighlight.Adornee then
        guideHighlight.Adornee = target
        guideHighlightTarget = target
    end
    if not guideHighlight.Enabled then guideHighlight.Enabled = true end

    local ore = nil
    if targetName == "MineBeacon" then
        ore = findGuideOre(target)
    end
    oreHighlight = guideHighlightFor(oreHighlight, "GuideOreHighlight")
    if ore then
        if oreHighlightTarget ~= ore or not oreHighlight.Adornee then
            oreHighlight.Adornee = ore
            oreHighlightTarget = ore
        end
        if not oreHighlight.Enabled then oreHighlight.Enabled = true end
    else
        if oreHighlight.Enabled then oreHighlight.Enabled = false end
        if oreHighlightTarget ~= nil or oreHighlight.Adornee ~= nil then
            oreHighlight.Adornee = nil
            oreHighlightTarget = nil
        end
    end
end

-- 목표 표시 갱신 ---------------------------------------------

-- 환생 목표에서는 지금 부족한 조건을 한 줄로 알려 준다.
local function questHintText(quest, state)
    if type(quest) ~= "table" then return "" end
    -- 반복 강화 목표에서 곡괭이와 가방이 모두 최고 단계이면 환생 뒤에 다시 강화할 수 있다고 알려 준다.
    if quest.Id == "Pickaxe" and quest.Repeat and type(state) == "table" then
        local power = math.floor(tonumber(state.Power) or 0)
        local capacity = math.floor(tonumber(state.Capacity) or 0)
        if power >= Config.maxPickaxePower() and capacity >= Config.maxBagCapacity() then
            return pick("둘 다 최고 단계 · 환생 후 다시 강화", "Both maxed · Rebirth to upgrade")
        end
    end
    if quest.Id ~= "Rebirth" then return quest.Hint or "" end
    local rebirths = math.floor(tonumber(type(state) == "table" and state.Rebirths or 0) or 0)
    local coins = math.floor(tonumber(type(state) == "table" and state.Coins or 0) or 0)
    local power = math.floor(tonumber(type(state) == "table" and state.Power or DEFAULTS.PickaxePower) or DEFAULTS.PickaxePower)
    local cost = Config.rebirthCost(rebirths)
    if coins < cost then
        local remaining = cost - coins
        return pick(("환생까지 %s 코인 남음"):format(formatNumber(remaining)), ("%s coins to rebirth"):format(formatNumber(remaining)))
    end
    local minTier = Config.rebirthMinTier(rebirths)
    local minPower = Config.pickaxeTierPower(minTier)
    if power < minPower then
        return pick(("곡괭이를 %d단계까지 강화하세요"):format(minTier), ("Upgrade your pickaxe to tier %d"):format(minTier))
    end
    return quest.Hint or ""
end

local questShownKey = nil
local function updateQuest(quest, state)
    -- 표시에 쓰는 값이 모두 같으면 빛 기둥 위치도 다시 잡지 않는다.
    local hintText = nil
    if quest then hintText = questHintText(quest, state) end
    local key
    if quest then
        key = table.concat({
            tostring(quest.Label or quest.Step or ""), tostring(quest.Total or ""),
            tostring(quest.Text or ""), tostring(quest.Reward or ""), tostring(quest.Hint or ""),
            tostring(quest.Progress or ""), tostring(quest.Count or ""), tostring(quest.Target or ""),
            tostring(hintText or ""),
        }, "\0")
    else
        key = "none"
    end
    if key ~= questShownKey then
        questShownKey = key
        if quest then
            if language == "en" then
                setShownText(questStepLabel, quest.Label or ("Quest %d / %d"):format(quest.Step, quest.Total))
            else
                setShownText(questStepLabel, quest.Label or ("목표 %d / %d"):format(quest.Step, quest.Total))
            end
            setShownText(questTextLabel, quest.Text)
            if language == "en" then
                setShownText(questRewardLabel, ("+%d coins"):format(quest.Reward))
            else
                setShownText(questRewardLabel, ("보상 %d 코인"):format(quest.Reward))
            end
            setShownText(questHintLabel, hintText)
            setShown(barFill, "BackgroundColor3", ACCENT)
            setShownBar(barFill, math.clamp(quest.Progress / quest.Count, 0, 1))
        else
            if language == "en" then
                setShownText(questStepLabel, "Guide")
                setShownText(questTextLabel, "All goals complete!")
                setShownText(questRewardLabel, "")
                setShownText(questHintLabel, "Play freely now.")
            else
                setShownText(questStepLabel, "안내 목표")
                setShownText(questTextLabel, "모든 목표 완료!")
                setShownText(questRewardLabel, "")
                setShownText(questHintLabel, "이제 자유롭게 플레이하세요.")
            end
            setShown(barFill, "BackgroundColor3", GREEN)
            setShownBar(barFill, 1)
        end
    end
    -- 표시가 그대로여도 빛 기둥이 없으면 다시 세운다. 같은 대상에 서 있으면 바로 돌아온다.
    setGuideTarget(quest)
end

local function updateStatus(state)
    local used = math.max(0, math.floor(tonumber(state.Used) or 0))
    local capacity = math.max(1, math.floor(tonumber(state.Capacity) or DEFAULTS.BagCapacity))
    local bagFull = used >= capacity
    local nextBagUpgrade = nil
    for _, upgrade in ipairs(Config.BAG_UPGRADES) do
        if upgrade.Capacity > capacity then
            nextBagUpgrade = upgrade
            break
        end
    end
    local bagNextText, bagNextColor
    if bagFull then
        bagNextText = pick("가득 참! 판매소로", "Full! Sell at pad")
        bagNextColor = Color3.fromRGB(255, 116, 104)
    elseif nextBagUpgrade then
        bagNextText = pick(
            ("다음 %d칸 · %s 코인"):format(nextBagUpgrade.Capacity, formatNumber(nextBagUpgrade.Cost)),
            ("Next %d · %s coins"):format(nextBagUpgrade.Capacity, formatNumber(nextBagUpgrade.Cost))
        )
        bagNextColor = MUTED
    else
        bagNextText = pick("최대 용량", "Max capacity")
        bagNextColor = MUTED
    end
    if language == "en" then
        setShownText(coinsLabel, "Coins " .. formatNumber(state.Coins or 0))
        setShownText(bagLabel, ("Bag %d / %d"):format(used, capacity))
        setShownText(powerLabel, ("Pickaxe power %d"):format(math.floor(state.Power or 1)))
    else
        setShownText(coinsLabel, "코인 " .. formatNumber(state.Coins or 0))
        setShownText(bagLabel, ("가방 %d / %d"):format(used, capacity))
        setShownText(powerLabel, ("곡괭이 공격력 %d"):format(math.floor(state.Power or 1)))
    end
    setShown(bagLabel, "TextColor3", bagFull and Color3.fromRGB(255, 116, 104) or TEXT_COLOR)
    setShownText(uiLayout.BagNextLabel, bagNextText)
    setShown(uiLayout.BagNextLabel, "TextColor3", bagNextColor)
    setShown(uiLayout.BagCapFill, "BackgroundColor3", bagFull and Color3.fromRGB(255, 116, 104) or ACCENT)
    setShownBar(uiLayout.BagCapFill, math.clamp(used / capacity, 0, 1))
    setShownText(pickaxeLabel, pickaxeInfoText(state.Power or 1))
    local areaTexts = areaInfoTexts(state.Area or "Lobby", state.Rebirths or 0)
    -- 구역이 바뀔 때만 클라이언트 환경 입자(눈·먼지·불씨)와 색 보정을 다시 맞춘다.
    setPlayerAttributeIfChanged("GraphicsArea", type(state.Area) == "string" and state.Area or "Lobby")
    setShownText(areaLabel, areaTexts.area)
    setShownText(areaOresLabel, areaTexts.ores)
    setShownText(nextAreaLabel, areaTexts.nextArea)
    local mult = state.Multiplier or (1 + (state.Rebirths or 0) * Config.REBIRTH_VALUE_BONUS)
    local bonus = math.floor((mult - 1) * 100 + 0.5)
    if language == "en" then
        setShownText(rebirthLabel, ("Rebirth %d · Ore value +%d%%"):format(math.floor(state.Rebirths or 0), bonus))
    else
        setShownText(rebirthLabel, ("환생 %d회 · 광물 가치 +%d%%"):format(math.floor(state.Rebirths or 0), bonus))
    end
    updateShop(state)
    updateSpecialShop(state)
    if type(state.RebirthPreview) == "table" then
        uiLayout.UpdateRebirthPreview(state.RebirthPreview, state)
    elseif uiLayout.RebirthPanel.Visible then
        uiLayout.RebirthPanel.Visible = false
    end
    updateAchievements(state)
    updateMineGoals(state)
    updateDailyGoals(state)
    weeklyUI.Update(state)
    updateCollection(state)
    updateActionButtons(state)
    refreshBossLabel(state)
    local shop = state.Shop or {}
    local reachLevel = math.max(0, math.floor(tonumber(shop.Reach) or 0))
    setPlayerAttributeIfChanged("MiningReach", Config.MAX_MINE_DISTANCE + Config.SHOP_REACH_PER_LEVEL * reachLevel)
    -- 곡괭이 속도 강화에 맞춘 서버 채굴 간격을 클라이언트 곡괭이에 알려 준다.
    local speedLevel = math.max(0, math.floor(tonumber(shop.MiningSpeed) or 0))
    local coop = type(state.Coop) == "table" and state.Coop or nil
    local coopOthers = coop and math.max(0, math.floor(tonumber(coop.Others) or 0)) or 0
    local ability = Config.abilityFor({Rebirths = state.Rebirths or 0, SpecialAbility = state.SpecialAbility or "", RebirthShop = shop})
    local cooldownMult = ability and (tonumber(ability.CooldownMultiplier) or 1) or 1
    setPlayerAttributeIfChanged("MiningCooldown", Config.coopMineCooldown(speedLevel, coopOthers) * cooldownMult)
    applySettingsFromState(state.Settings)
end

-- 언어가 바뀌면 고정 라벨과 패널 행 이름을 새 언어로 바꾸고, 캐시를 비워 다시 그린다.
local tutorialSkip
local tutorialShownKey = nil
local updateTutorial
local refreshHotbar

applyLanguageUI = function()
    if languageReady then setPlayerAttributeIfChanged("Language", language) end
    setShownText(uiLayout.BagTitleLabel, pick("광물 가방", "Ore Bag"))
    setShownText(collectionBtn, pick("도감", "Ore Book"))
    if touchLayout then uiLayout.MobileMenu.Sync() end
    setShownText(settingsBtn, pick("설정", "Settings"))
    setShownText(uiLayout.BagEmpty, pick("비어 있음", "Empty"))
    setShownText(bagTotalLabel, pick("판매 합계", "Total value"))
    setShownText(tutorialSkip, pick("건너뛰기", "Skip"))
    setShownText(guideBtn, pick("현재 목표", "Current Goal"))
    setShownText(shopTitleLabel, pick("환생 상점", "Rebirth Shop"))
    setShownText(uiLayout.ShopAbilityTitle, pick("특수 능력", "Special Ability"))
    setShownText(uiLayout.ShopAbilityHint, pick("첫 환생 후 선택", "Choose after first rebirth"))
    setShownText(uiLayout.RebirthTitle, pick("환생 미리보기", "Rebirth Preview"))
    setShownText(achievementsTitleLabel, pick("업적", "Achievements"))
    setShownText(mineGoalsTitleLabel, pick("광산 목표", "Mine Goals"))
    setShownText(dailyGoalRows.Title, pick("일일 · 주간 목표", "Daily & Weekly Goals"))
    setShownText(weeklyUI.Header, pick("주간 목표 · 월요일 초기화", "Weekly Goals · Resets Monday"))
    setShownText(collectionTitleLabel, pick("광물 도감", "Ore Collection"))
    setShownText(settingsTitleLabel, pick("설정", "Settings"))
    for _, b in ipairs(closeButtons) do
        setShownText(b, pick("닫기", "Close"))
    end
    setShownText(dailyBtn, pick("일일 보상", "Daily Reward"))
    setShownText(shopBtn, pick("환생 상점", "Rebirth Shop"))
    setShownText(achievementsBtn, pick("업적", "Achievements"))
    setShownText(mineGoalsBtn, pick("광산 목표", "Mine Goals"))
    setShownText(dailyGoalsBtn, pick("일일 목표", "Daily Goals"))
    for _, item in ipairs(Config.REBIRTH_SHOP) do
        setShownText(shopRows[item.Id].Name, Config.textFor(item, "Name", language))
    end
    setShownText(minerRankUI.Caption, pick("광부 등급", "Miner Rank"))
    setShownText(minerRankUI.BossCaption, pick("보스 누적 보상", "Boss Milestones"))
    for _, achievement in ipairs(Config.ACHIEVEMENTS) do
        local row = achievementRows[achievement.Id]
        setShownText(row.Name, Config.textFor(achievement, "Name", language))
        setShownText(row.Reward, pick(("+%d 코인"):format(achievement.Reward), ("+%d coins"):format(achievement.Reward)))
        setShownText(row.Text, Config.textFor(achievement, "Text", language))
    end
    for _, info in ipairs(Config.MINE_GOAL_AREAS) do
        for stage, goal in ipairs(Config.MINE_GOALS[info.Id] or {}) do
            local row = mineGoalRows[goal.Id]
            if language == "en" then
                setShownText(row.Name, ("%s · Stage %d"):format(Config.textFor(info, "Title", language), stage))
            else
                setShownText(row.Name, ("%s · %d단계"):format(Config.textFor(info, "Title", language), stage))
            end
            setShownText(row.Reward, pick(("+%d 코인"):format(goal.Reward), ("+%d coins"):format(goal.Reward)))
            setShownText(row.GoalText, Config.textFor(goal, "Text", language))
        end
    end
    for _, goal in ipairs(Config.DAILY_GOALS) do
        local row = dailyGoalRows[goal.Id]
        setShownText(row.Text, Config.dailyGoalText(goal, Config.dayNumber(os.time()), language))
        setShownText(row.Reward, pick(("+%d 코인"):format(goal.Reward), ("+%d coins"):format(goal.Reward)))
    end
    for _, ore in ipairs(Config.ORES) do
        local row = collectionRows[ore.Id]
        setShownText(row.Name, Config.textFor(ore, "Name", language))
        setShownText(row.Reward, pick(("첫 발견 +%d 코인"):format(ore.DiscoverReward or 0), ("First find +%d coins"):format(ore.DiscoverReward or 0)))
    end
    questShownKey = nil
    achievementKey = nil
    mineGoalsKey = nil
    dailyGoalsKey = nil
    weeklyUI.Key = nil
    collectionKey = nil
    tutorialShownKey = nil
    for id, entry in pairs(bagRowCache) do
        entry.Row:Destroy()
        bagRowCache[id] = nil
    end
    bagShownCount = nil
    if refreshHotbar then refreshHotbar() end
    applyWorldLanguage()
    applySettings()
    -- 토글 직후에는 아직 이전 언어가 담긴 상태가 남아 있다. 다시 그리는 동안 언어가 되돌아가지 않게 맞춘다.
    if currentState and type(currentState.Settings) == "table" then
        currentState.Settings.Language = language
    end
    if currentState then
        updateStatus(currentState)
        updateBagPanel(currentState)
        updateQuest(currentState.Quest, currentState)
        updateTutorial(currentState)
        if updatePetPanel then updatePetPanel(currentState) end
    else
        local firstBagUpgrade = Config.BAG_UPGRADES[1]
        setShownText(uiLayout.BagNextLabel, pick(
            ("다음 %d칸 · %s 코인"):format(firstBagUpgrade.Capacity, formatNumber(firstBagUpgrade.Cost)),
            ("Next %d · %s coins"):format(firstBagUpgrade.Capacity, formatNumber(firstBagUpgrade.Cost))
        ))
        setShown(uiLayout.BagNextLabel, "TextColor3", MUTED)
        updateShop({RebirthCoins = DEFAULTS.RebirthCoins, Shop = DEFAULTS.RebirthShop})
        updateSpecialShop(nil)
        if updatePetPanel then updatePetPanel(nil) end
    end
end

-- 서버가 저장 언어를 확정하기 전에는 HUD·월드 문구·상호작용 프롬프트를 숨겨 언어가 섞여 보이지 않게 한다.
local function adoptServerLanguage()
    local serverLanguage = player:GetAttribute("Language")
    if serverLanguage == "ko" or serverLanguage == "en" then
        language = serverLanguage
    end
end

player:GetAttributeChangedSignal("Language"):Connect(function()
    if languageReady then
        local serverLanguage = player:GetAttribute("Language")
        if (serverLanguage == "ko" or serverLanguage == "en") and serverLanguage ~= language then
            language = serverLanguage
            applyLanguageUI()
        end
    end
end)

local function finishLanguageReady(serverLanguage)
    if languageReady then return end
    if serverLanguage == "ko" or serverLanguage == "en" then
        language = serverLanguage
    end
    languageReady = true
    applyLanguageUI()
    gui.Enabled = true
end

local function syncLanguageReadyFromAttribute()
    if languageReady then return end
    if player:GetAttribute("LanguageReady") ~= true then return end
    adoptServerLanguage()
    finishLanguageReady(player:GetAttribute("Language"))
end

player:GetAttributeChangedSignal("LanguageReady"):Connect(syncLanguageReadyFromAttribute)

if languageReady then
    adoptServerLanguage()
end
-- 리스너를 연결하기 전에 LanguageReady가 이미 바뀌었어도 놓치지 않는다.
syncLanguageReadyFromAttribute()

-- 화면 위쪽 알림 메시지 ----------------------------------------

local toast = nil
local toastFadeTween = nil
local toastVersion = 0
local TOAST_FADE_INFO = TweenInfo.new(0.4)

local function makeToastLabel()
    local t = Instance.new("TextLabel")
    t.Name = "Toast"
    t.AnchorPoint = Vector2.new(0.5, 1)
    t.Position = UDim2.new(0.5, 0, 1, -uiLayout.ToastBottom)
    t.AutomaticSize = Enum.AutomaticSize.Y
    t.Size = UDim2.new(1, -24, 0, 0)
    t.TextWrapped = true
    t.BackgroundColor3 = PANEL_BG
    t.BackgroundTransparency = 0.1
    t.Font = Enum.Font.SourceSansBold
    Config.applyKoreanFont(t)
    t.TextSize = 17
    t.TextColor3 = TEXT_COLOR
    t.Visible = true
    t.ZIndex = 20
    t.Parent = hudRoot
    uiLayout.Toast = t
    corner(t, 12)
    stroke(t)
    -- 넓은 화면에서는 너무 길어지지 않게 막고, 좁은 화면에서는 줄바꿈해 화면 안에 넣는다.
    local limit = Instance.new("UISizeConstraint")
    limit.MaxSize = Vector2.new(560, 10000)
    limit.Parent = t
    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 14)
    pad.PaddingRight = UDim.new(0, 14)
    pad.PaddingTop = UDim.new(0, 10)
    pad.PaddingBottom = UDim.new(0, 10)
    pad.Parent = t
    return t
end

-- 알림은 라벨 하나를 다시 쓴다. 새 알림이 오면 번호가 달라져 이전 알림의 타이머는 건너뛴다.
showToast = function(msg)
    toastVersion += 1
    local version = toastVersion
    if toastFadeTween then
        toastFadeTween:Cancel()
        toastFadeTween = nil
    end
    local t = toast
    if t and t.Parent then
        t.Text = msg
        t.BackgroundTransparency = 0.1
        t.TextTransparency = 0
    else
        t = makeToastLabel()
        t.Text = msg
        toast = t
    end
    task.delay(2.7, function()
        if toast == t and toastVersion == version and t.Parent then
            toastFadeTween = TweenService:Create(t, TOAST_FADE_INFO, {BackgroundTransparency = 1, TextTransparency = 1})
            toastFadeTween:Play()
        end
    end)
    task.delay(3.15, function()
        if toast == t and toastVersion == version then
            toast = nil
            toastFadeTween = nil
            if uiLayout.Toast == t then uiLayout.Toast = nil end
            t:Destroy()
        end
    end)
end

-- 첫 판매·강화·환생처럼 초반에 한 번 겪는 순간에 짧게 보여 줄 문구.
-- 직전 상태와 새 상태만 비교하므로 서버·저장 데이터는 바꾸지 않는다.
local function feedbackSnapshot(state)
    local stats = type(state) == "table" and state.Stats or nil
    return {
        Sold = math.floor(tonumber(type(stats) == "table" and stats.Sold or 0) or 0),
        Power = math.floor(tonumber(type(state) == "table" and state.Power or 1) or 1),
        Capacity = math.floor(tonumber(type(state) == "table" and state.Capacity or 0) or 0),
        Rebirths = math.floor(tonumber(type(state) == "table" and state.Rebirths or 0) or 0),
    }
end

local function actionFeedback(prev, state)
    if type(prev) ~= "table" or type(state) ~= "table" then return nil end
    local stats = type(state.Stats) == "table" and state.Stats or {}
    local sold = math.floor(tonumber(stats.Sold) or 0)
    local power = math.floor(tonumber(state.Power) or 1)
    local capacity = math.floor(tonumber(state.Capacity) or 0)
    local rebirths = math.floor(tonumber(state.Rebirths) or 0)
    local prevRebirths = math.floor(tonumber(prev.Rebirths) or 0)
    local prevPower = math.floor(tonumber(prev.Power) or 1)
    local prevCapacity = math.floor(tonumber(prev.Capacity) or 0)
    if prevRebirths == 0 and rebirths > 0 then
        return pick("첫 환생 성공!", "First rebirth!")
    end
    if (tonumber(prev.Sold) or 0) == 0 and sold > 0 then
        return pick("첫 판매 성공!", "First sale!")
    end
    if prevRebirths == 0 and prevPower == 1 and power > 1 then
        return pick(("곡괭이 강화 성공! 공격력 %d"):format(power), ("Pickaxe upgraded! Power %d"):format(power))
    end
    if prevRebirths == 0 and prevCapacity == 30 and capacity > 30 then
        return pick(("가방 강화 성공! %d칸"):format(capacity), ("Bag upgraded! %d slots"):format(capacity))
    end
    return nil
end

-- 튜토리얼 오버레이: 지금 할 일을 한 줄로 고정해서 보여 준다. ----------

local tutorialFrame = Instance.new("Frame")
tutorialFrame.Name = "Tutorial"
tutorialFrame.AnchorPoint = Vector2.new(0.5, 0)
tutorialFrame.Position = UDim2.new(0.5, 0, 0, 96)
tutorialFrame.Size = UDim2.fromOffset(420, 46)
tutorialFrame.BackgroundColor3 = PANEL_BG
tutorialFrame.BackgroundTransparency = 0.1
tutorialFrame.Visible = false
tutorialFrame.ZIndex = 15
tutorialFrame.Parent = hudRoot
corner(tutorialFrame, 12)
stroke(tutorialFrame)

local tutorialText = label(tutorialFrame, "Text", "", UDim2.fromOffset(12, 6), UDim2.fromOffset(300, 34), 14, TEXT_COLOR, Enum.Font.SourceSansBold)
tutorialText.TextWrapped = false
tutorialText.TextTruncate = Enum.TextTruncate.AtEnd
tutorialText.TextYAlignment = Enum.TextYAlignment.Center

tutorialSkip = makeSmallButton(tutorialFrame, "Skip", "건너뛰기", 318, 11, 90, 24)

-- HUD 배치: 넓은 화면은 가운데 위 목표, 좁은 화면은 위쪽 상태·가방 아래 목표 순서로 쌓는다.
local function updateTutorialLayout()
    local compact = uiLayout.Compact == true
    local virtualWidth = uiLayout.VirtualWidth or 1280
    local objectiveWidth = math.min(uiLayout.ObjectiveWidth, math.max(240, virtualWidth - 24))
    local objectiveY = compact and uiLayout.ObjectiveCompactY or 8
    uiLayout.ObjectivePanel.Position = UDim2.new(0.5, 0, 0, objectiveY)
    uiLayout.ObjectivePanel.Size = UDim2.fromOffset(objectiveWidth, uiLayout.ObjectiveHeight)
    questStepLabel.Position = UDim2.fromOffset(22, 8)
    questStepLabel.Size = UDim2.fromOffset(math.max(80, objectiveWidth - 130), 18)
    questTextLabel.Position = UDim2.fromOffset(14, 30)
    questTextLabel.Size = UDim2.fromOffset(math.max(90, objectiveWidth - 28 - 92), 20)
    questRewardLabel.Position = UDim2.fromOffset(objectiveWidth - 14 - 90, 31)
    questRewardLabel.Size = UDim2.fromOffset(90, 18)
    questHintLabel.Position = UDim2.fromOffset(14, 50)
    questHintLabel.Size = UDim2.fromOffset(objectiveWidth - 28, 15)
    barBg.Position = UDim2.fromOffset(14, 68)
    barBg.Size = UDim2.fromOffset(objectiveWidth - 28, 6)
    guideBtn.AnchorPoint = Vector2.new(1, 0)
    guideBtn.Position = UDim2.new(0.5, math.floor(objectiveWidth / 2) - 10, 0, objectiveY + 5)
    guideBtn.Size = UDim2.fromOffset(88, 24)

    local frameWidth = math.min(420, math.max(240, virtualWidth - 24))
    local tutorialTop = compact and 295 or 96
    tutorialFrame.AnchorPoint = Vector2.new(0.5, 0)
    tutorialFrame.Position = UDim2.new(0.5, 0, 0, tutorialTop)
    tutorialFrame.Size = UDim2.fromOffset(frameWidth, 46)
    tutorialText.Size = UDim2.fromOffset(math.max(96, frameWidth - 96), 34)
    tutorialText.TextSize = touchLayout and 12 or 14
    tutorialSkip.Position = UDim2.fromOffset(frameWidth - 78, 11)
    tutorialSkip.Size = UDim2.fromOffset(68, 24)

    if uiLayout.FeedbackFrame then
        uiLayout.FeedbackFrame.Position = UDim2.new(0.5, 0, 0, compact and 352 or 148)
    end
    local liftHotbar = compact and (uiLayout.VirtualHeight or 720) >= 760
    local hotbarBottom = 12
    if liftHotbar then
        -- 터치 조이스틱·점프 버튼 위로 단축 슬롯을 올린다.
        hotbarBottom = math.ceil(152 / math.max(uiScale.Scale or 0.48, 0.48))
    end
    if uiLayout.HotbarFrame then
        uiLayout.HotbarFrame.Position = UDim2.new(0.5, 0, 1, -hotbarBottom)
    end
    uiLayout.ToastBottom = liftHotbar and 350 or (compact and 197 or 96)
    if uiLayout.Toast then
        uiLayout.Toast.Position = UDim2.new(0.5, 0, 1, -uiLayout.ToastBottom)
    end
    if touchLayout then
        if uiLayout.MobileMenu.Button then uiLayout.MobileMenu.Button.Position = UDim2.fromOffset(12, 206) end
        buttons.AnchorPoint = Vector2.new(0, 0)
        buttons.Position = UDim2.fromOffset(12, 254)
    else
        buttons.AnchorPoint = Vector2.new(0, 1)
        buttons.Position = UDim2.new(0, 12, 1, -12)
    end
end

updateTutorialLayout()

-- 배율 갱신은 길잡이·목표·단축 슬롯 배치도 함께 다시 계산한다.
uiLayout.UpdateScale = function()
    local camera = workspace.CurrentCamera
    local viewport = camera and camera.ViewportSize
    local width = math.max(1, viewport and viewport.X or 1280)
    local height = math.max(1, viewport and viewport.Y or 720)
    -- 화면 가장자리 12px씩을 비워 두고, 가로·세로 중 더 빡빡한 쪽에 맞춘다.
    local availableWidth = math.max(1, width - 24)
    local availableHeight = math.max(1, height - 24)
    local scale = math.min(availableWidth / uiLayout.RequiredWidth, availableHeight / uiLayout.RequiredHeight)
    -- 극단적으로 작은 창에서도 HUD가 화면 밖으로 밀려나지 않도록 축소 한계를 둔다.
    scale = math.clamp(scale, 0.48, 1)
    uiScale.Scale = scale
    uiLayout.VirtualWidth = width / scale
    uiLayout.VirtualHeight = height / scale
    uiLayout.Compact = uiLayout.VirtualWidth < uiLayout.CompactThreshold
    hudRoot.Size = UDim2.fromScale(1 / scale, 1 / scale)
    updateTutorialLayout()
end

-- 카메라 교체 시 이전 연결을 끊고 새 카메라 하나에만 연결한다.
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    if uiLayout.CameraConnection then
        uiLayout.CameraConnection:Disconnect()
        uiLayout.CameraConnection = nil
    end
    if workspace.CurrentCamera then
        uiLayout.CameraConnection = workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(uiLayout.UpdateScale)
    end
    uiLayout.UpdateScale()
end)
if workspace.CurrentCamera then
    uiLayout.CameraConnection = workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(uiLayout.UpdateScale)
end
uiLayout.UpdateScale()
tutorialShownKey = nil
tutorialSkip.Activated:Connect(function()
    playClick()
    local step = currentState and currentState.TutorialStep
    if DeepMineGuideOpen and type(step) == "number" and step < 0 then
        -- 건너뛴 뒤 다시 연 길잡이는 서버 상태를 바꾸지 않고 화면에서만 닫는다.
        DeepMineGuideOpen = false
        updateTutorial(currentState)
        return
    end
    remotes:WaitForChild("StateRequest"):FireServer("TutorialSkip", {})
    DeepMineGuideOpen = false
    -- 직접 숨긴 것도 캐시에 적어 둔다. 나중에 상태가 다시 보이기로 하면 그때 다시 그린다.
    tutorialShownKey = "hidden"
    tutorialFrame.Visible = false
end)

function updateTutorial(state)
    local step = state and state.TutorialStep
    local quest = state and state.Quest
    local activeTutorial = type(step) == "number" and step >= 0
    local hasQuest = type(quest) == "table" and type(quest.Text) == "string"
    if activeTutorial then
        DeepMineGuideOpen = false
    elseif not hasQuest then
        DeepMineGuideOpen = false
    end
    guideBtn.Visible = hasQuest and not activeTutorial
    setShownText(guideBtn, DeepMineGuideOpen and pick("목표 숨기기", "Hide Goal") or pick("현재 목표", "Current Goal"))
    local localGuide = not activeTutorial and DeepMineGuideOpen and hasQuest
    if not activeTutorial then
        if not localGuide then
            if tutorialShownKey ~= "hidden" then
                tutorialShownKey = "hidden"
                tutorialFrame.Visible = false
            end
            return
        end
    end
    local guideQuest = nil
    if activeTutorial then guideQuest = Config.QUESTS and Config.QUESTS[step + 1] end
    local taskText
    if guideQuest then
        taskText = Config.textFor(guideQuest, "Text", language)
    elseif type(quest) == "table" and type(quest.Text) == "string" then
        taskText = quest.Text
    else
        taskText = pick("자유롭게 플레이하세요", "Play freely")
    end
    local text
    if language == "en" then
        text = ("To do: %s"):format(taskText)
    else
        text = ("지금 할 일: %s"):format(taskText)
    end
    local count = nil
    if type(quest) == "table" and quest.Repeat ~= true and tonumber(quest.Count) then
        count = tonumber(quest.Count)
    elseif localGuide and type(quest) == "table" and tonumber(quest.Count) then
        count = tonumber(quest.Count)
    end
    if count and count > 1 then
        count = math.floor(count)
        local progress = math.clamp(math.floor(tonumber(quest.Progress) or 0), 0, count)
        text ..= (" (%d/%d)"):format(progress, count)
    end
    setShownText(tutorialSkip, localGuide and pick("숨기기", "Hide") or pick("건너뛰기", "Skip"))
    local key = (localGuide and "guide\0" or "shown\0") .. text
    if key == tutorialShownKey then
        tutorialFrame.Visible = true
        return
    end
    tutorialShownKey = key
    setShownText(tutorialText, text)
    tutorialFrame.Visible = true
end

guideBtn.Activated:Connect(function()
    playClick()
    if type(currentState) ~= "table" or type(currentState.Quest) ~= "table" then return end
    DeepMineGuideOpen = not DeepMineGuideOpen
    updateTutorial(currentState)
end)

local applyHotbarState

local function buildHotbar()
-- 아이템 단축 슬롯 ------------------------------------------------
-- 실제 Backpack/Character 안에 있는 Tool만 표시한다. 광물 가방 데이터와는 분리한다.
local StarterGui
pcall(function()
    StarterGui = game:GetService("StarterGui")
    StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

local HOTBAR_SLOT_COUNT = 5
local HOTBAR_SLOT_SIZE = 58
local HOTBAR_GAP = 7
local HOTBAR_WIDTH = HOTBAR_SLOT_COUNT * HOTBAR_SLOT_SIZE + (HOTBAR_SLOT_COUNT - 1) * HOTBAR_GAP
local hotbarFrame = Instance.new("Frame")
hotbarFrame.Name = "Hotbar"
hotbarFrame.AnchorPoint = Vector2.new(0.5, 1)
hotbarFrame.Position = UDim2.new(0.5, 0, 1, -12)
hotbarFrame.Size = UDim2.fromOffset(HOTBAR_WIDTH + 80, 72)
hotbarFrame.BackgroundColor3 = Color3.new(1, 1, 1)
hotbarFrame.BackgroundTransparency = 0.06
hotbarFrame.ZIndex = 8
hotbarFrame.Parent = hudRoot
corner(hotbarFrame, 16)
stroke(hotbarFrame)
local hotbarGradient = Instance.new("UIGradient")
hotbarGradient.Name = "PanelShade"
hotbarGradient.Rotation = 90
hotbarGradient.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(44, 58, 80)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(16, 21, 32)),
})
hotbarGradient.Parent = hotbarFrame
uiLayout.HotbarFrame = hotbarFrame

local hotbarSlots = {}
local slotTools = {}
local savedSlotNames = {"StarterPickaxe", "", "", "", ""}
local selectedSlotIndex = nil
for index = 1, HOTBAR_SLOT_COUNT do
    local slot = Instance.new("TextButton")
    slot.Name = "Slot" .. index
    slot.Position = UDim2.fromOffset((index - 1) * (HOTBAR_SLOT_SIZE + HOTBAR_GAP), 4)
    slot.Size = UDim2.fromOffset(HOTBAR_SLOT_SIZE, HOTBAR_SLOT_SIZE)
    slot.BackgroundColor3 = Color3.fromRGB(26, 36, 52)
    slot.BackgroundTransparency = 0.06
    slot.BorderSizePixel = 0
    slot.Text = ""
    slot.Font = Enum.Font.SourceSansBold
    Config.applyKoreanFont(slot)
    slot.AutoButtonColor = true
    slot.ZIndex = 9
    slot.Parent = hotbarFrame
    corner(slot, 10)
    local outline = stroke(slot)
    outline.Name = "Selection"
    outline.Thickness = 1.5
    local keyBg = Instance.new("Frame")
    keyBg.Name = "KeyBg"
    keyBg.Position = UDim2.fromOffset(4, 3)
    keyBg.Size = UDim2.fromOffset(16, 14)
    keyBg.BackgroundColor3 = Color3.fromRGB(18, 26, 40)
    keyBg.BackgroundTransparency = 0.1
    keyBg.BorderSizePixel = 0
    keyBg.ZIndex = 10
    keyBg.Parent = slot
    corner(keyBg, 4)
    local keyLabel = label(slot, "Key", tostring(index), UDim2.fromOffset(4, 3), UDim2.fromOffset(16, 14), 10, Color3.fromRGB(176, 196, 220), Enum.Font.SourceSansBold, Enum.TextXAlignment.Center)
    keyLabel.TextYAlignment = Enum.TextYAlignment.Center
    keyLabel.ZIndex = 11
    local iconLabel = label(slot, "Icon", "", UDim2.fromOffset(5, 11), UDim2.fromOffset(HOTBAR_SLOT_SIZE - 10, 28), 21, TEXT_COLOR, Enum.Font.SourceSansBold, Enum.TextXAlignment.Center)
    iconLabel.ZIndex = 11
    local nameLabel = label(slot, "ItemName", "", UDim2.fromOffset(2, 39), UDim2.fromOffset(HOTBAR_SLOT_SIZE - 4, 14), 10, TEXT_COLOR, Enum.Font.SourceSansBold, Enum.TextXAlignment.Center)
    nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
    nameLabel.ZIndex = 11
    hotbarSlots[index] = {Button = slot, Icon = iconLabel, Name = nameLabel, Outline = outline}
end

local inventoryButton = Instance.new("TextButton")
inventoryButton.Name = "InventoryButton"
inventoryButton.Position = UDim2.fromOffset(HOTBAR_WIDTH + 8, 4)
inventoryButton.Size = UDim2.fromOffset(72, HOTBAR_SLOT_SIZE)
inventoryButton.BackgroundColor3 = Color3.fromRGB(38, 54, 76)
inventoryButton.BackgroundTransparency = 0.04
inventoryButton.BorderSizePixel = 0
inventoryButton.Text = pick("인벤토리", "Inventory")
inventoryButton.TextSize = 11
inventoryButton.TextWrapped = true
inventoryButton.Font = Enum.Font.SourceSansBold
Config.applyKoreanFont(inventoryButton)
inventoryButton.TextColor3 = TEXT_COLOR
inventoryButton.ZIndex = 9
inventoryButton.Parent = hotbarFrame
corner(inventoryButton, 10)
stroke(inventoryButton)

-- 아이템 인벤토리도 다른 팝업과 같은 테두리·그라데이션·닫기 버튼을 쓴다.
local inventoryPanel = makePopupPanel("ItemInventoryPanel", 340, 270)
inventoryPanel.Name = "ItemInventoryPanel"
inventoryPanel.ZIndex = 30
local inventoryTitle = label(inventoryPanel, "Title", pick("아이템 인벤토리", "Item Inventory"), UDim2.fromOffset(14, 8), UDim2.fromOffset(250, 20), 15, ACCENT, Enum.Font.SourceSansBold)
inventoryTitle.ZIndex = 31
local inventoryClose = makeCloseButton(inventoryPanel, 276)
inventoryClose.ZIndex = 32
local inventoryHint = label(inventoryPanel, "Hint", pick("슬롯을 먼저 선택한 뒤 도구를 누르세요", "Select a slot, then choose a tool"), UDim2.fromOffset(14, 36), UDim2.fromOffset(312, 22), 12, MUTED, Enum.Font.SourceSans)
inventoryHint.ZIndex = 31
local inventoryList = Instance.new("Frame")
inventoryList.Name = "Items"
inventoryList.Position = UDim2.fromOffset(12, 64)
inventoryList.Size = UDim2.fromOffset(316, 152)
inventoryList.BackgroundTransparency = 1
inventoryList.BorderSizePixel = 0
inventoryList.ClipsDescendants = true
inventoryList.ZIndex = 31
inventoryList.Parent = inventoryPanel
local inventoryEmpty = label(inventoryList, "Empty", pick("추가 아이템이 없습니다", "No extra items"), UDim2.fromOffset(8, 12), UDim2.fromOffset(300, 30), 14, MUTED, Enum.Font.SourceSans, Enum.TextXAlignment.Center)
inventoryEmpty.ZIndex = 32
local inventoryPage = 1
local inventoryPageSize = 4
local inventoryPageLabel = label(inventoryPanel, "Page", "1 / 1", UDim2.fromOffset(138, 224), UDim2.fromOffset(64, 24), 12, MUTED, Enum.Font.SourceSansBold, Enum.TextXAlignment.Center)
inventoryPageLabel.ZIndex = 32
local inventoryPrev = makeSmallButton(inventoryPanel, "Previous", pick("이전", "Prev"), 12, 222, 64, 26)
local inventoryNext = makeSmallButton(inventoryPanel, "Next", pick("다음", "Next"), 264, 222, 64, 26)
inventoryPrev.ZIndex = 32
inventoryNext.ZIndex = 32

local function toolDisplay(tool)
    if tool.Name == "StarterPickaxe" then
        return pick("곡괭이", "Pickaxe"), "⛏"
    end
    return tool.Name, "◆"
end

local function collectPlayerTools()
    local found, seen = {}, {}
    local backpack = player:FindFirstChildOfClass("Backpack") or player:FindFirstChild("Backpack")
    local character = player.Character
    local function collect(container)
        if not container then return end
        for _, child in ipairs(container:GetChildren()) do
            if child.ClassName == "Tool" and not seen[child] then
                seen[child] = true
                found[#found + 1] = child
            end
        end
    end
    collect(backpack)
    collect(character)
    table.sort(found, function(a, b) return a.Name < b.Name end)
    return found
end

local function equipHotbarTool(tool)
    if not tool or not tool.Parent then return end
    local character = player.Character
    local backpack = player:FindFirstChildOfClass("Backpack") or player:FindFirstChild("Backpack")
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not (character and backpack and humanoid) then return end
    if tool.Parent == character then
        tool.Parent = backpack
        return
    end
    for _, child in ipairs(character:GetChildren()) do
        if child.ClassName == "Tool" then child.Parent = backpack end
    end
    humanoid:EquipTool(tool)
end

local function findToolByName(tools, name)
    if type(name) ~= "string" or name == "" then return nil end
    for _, tool in ipairs(tools) do if tool.Name == name then return tool end end
    return nil
end
local function requestHotbarSave()
    local payload = {}
    for index = 1, HOTBAR_SLOT_COUNT do payload[index] = savedSlotNames[index] or "" end
    remotes:WaitForChild("StateRequest"):FireServer("HotbarSlots", payload)
end
refreshHotbar = function()
    setShownText(inventoryButton, pick("인벤토리", "Inventory"))
    setShownText(inventoryTitle, pick("아이템 인벤토리", "Item Inventory"))
    setShownText(inventoryClose, pick("닫기", "Close"))
    setShownText(inventoryEmpty, pick("추가 아이템이 없습니다", "No extra items"))
    setShownText(inventoryPrev, pick("이전", "Prev"))
    setShownText(inventoryNext, pick("다음", "Next"))
    local tools = collectPlayerTools()
    local assigned = {}
    for index = 1, HOTBAR_SLOT_COUNT do
        local item = findToolByName(tools, savedSlotNames[index])
        slotTools[index] = item
        if item then assigned[item.Name] = true end
        local slot = hotbarSlots[index]
        local title, glyph = "", ""
        if item then title, glyph = toolDisplay(item) end
        setShownText(slot.Name, title)
        setShownText(slot.Icon, glyph)
        slot.Button.Active = true
        slot.Button.AutoButtonColor = true
        local selected = selectedSlotIndex == index and inventoryPanel.Visible
        local equipped = item ~= nil and item.Parent == player.Character
        slot.Outline.Color = selected and GOLD or (item and (equipped and ACCENT or STROKE_COLOR) or DIVIDER_COLOR)
        slot.Outline.Transparency = selected and 0 or (item and 0.04 or 0.7)
        setShown(slot.Button, "BackgroundColor3", selected and Color3.fromRGB(52, 68, 92) or Color3.fromRGB(26, 36, 52))
        setShown(slot.Button, "BackgroundTransparency", selected and 0 or (item and 0.06 or 0.42))
    end
    if selectedSlotIndex then
        setShownText(inventoryHint, pick("선택한 슬롯: %d번 · 다른 슬롯을 누르면 교환됩니다", "Selected slot: %d · tap another slot to swap"):format(selectedSlotIndex))
    else
        setShownText(inventoryHint, pick("슬롯을 먼저 선택한 뒤 도구를 누르세요", "Select a slot, then choose a tool"))
    end
    local unassigned = {}
    for _, tool in ipairs(tools) do if not assigned[tool.Name] then unassigned[#unassigned + 1] = tool end end
    for _, child in ipairs(inventoryList:GetChildren()) do if child.Name ~= "Empty" then child:Destroy() end end
    local extraCount = #unassigned
    local totalPages = math.max(1, math.ceil(extraCount / inventoryPageSize))
    inventoryPage = math.clamp(inventoryPage, 1, totalPages)
    inventoryPageLabel.Text = tostring(inventoryPage) .. " / " .. tostring(totalPages)
    inventoryPrev.Active = inventoryPage > 1
    inventoryPrev.AutoButtonColor = inventoryPage > 1
    inventoryNext.Active = inventoryPage < totalPages
    inventoryNext.AutoButtonColor = inventoryPage < totalPages
    inventoryEmpty.Visible = extraCount == 0
    if extraCount > 0 then
        inventoryEmpty.Visible = false
        local firstIndex = 1 + (inventoryPage - 1) * inventoryPageSize
        local lastIndex = math.min(#unassigned, firstIndex + inventoryPageSize - 1)
        for index = firstIndex, lastIndex do
            local item = unassigned[index]
            local title, glyph = toolDisplay(item)
            local row = Instance.new("TextButton")
            row.Name = "Item_" .. tostring(index)
            row.Position = UDim2.fromOffset(4, (index - firstIndex) * 38)
            row.Size = UDim2.fromOffset(306, 32)
            row.BackgroundColor3 = PANEL_ROW
            row.BorderSizePixel = 0
            row.Text = glyph .. "  " .. title .. "  ·  " .. pick("배치", "Assign")
            row.TextSize = 13
            row.Font = Enum.Font.SourceSansBold
            Config.applyKoreanFont(row)
            row.TextColor3 = TEXT_COLOR
            row.ZIndex = 32
            row.Parent = inventoryList
            corner(row, 7)
            row.Activated:Connect(function()
                if not selectedSlotIndex then
                    setShownText(inventoryHint, pick("먼저 배치할 슬롯을 선택하세요", "Select a hotbar slot first"))
                    return
                end
                savedSlotNames[selectedSlotIndex] = item.Name
                selectedSlotIndex = nil
                requestHotbarSave()
                refreshHotbar()
            end)
        end
    end
end
local hotbarStateApplied = false
applyHotbarState = function(names)
    if type(names) ~= "table" then return end
    local nextNames, seen = {}, {}
    local changed = not hotbarStateApplied
    for index = 1, HOTBAR_SLOT_COUNT do
        local name = names[index]
        if type(name) ~= "string" then name = "" end
        if name ~= "" and (seen[name] or #name > 64) then name = "" end
        if name ~= "" then seen[name] = true end
        nextNames[index] = name
        if savedSlotNames[index] ~= name then changed = true end
    end
    hotbarStateApplied = true
    savedSlotNames = nextNames
    if changed then refreshHotbar() end
end

for index = 1, HOTBAR_SLOT_COUNT do
    hotbarSlots[index].Button.Activated:Connect(function()
        if inventoryPanel.Visible then
            if selectedSlotIndex == index then
                savedSlotNames[index] = ""
                selectedSlotIndex = nil
                requestHotbarSave()
            elseif selectedSlotIndex then
                local fromIndex = selectedSlotIndex
                savedSlotNames[fromIndex], savedSlotNames[index] = savedSlotNames[index] or "", savedSlotNames[fromIndex] or ""
                selectedSlotIndex = nil
                requestHotbarSave()
            else
                selectedSlotIndex = index
            end
            refreshHotbar()
            return
        end
        equipHotbarTool(slotTools[index])
        refreshHotbar()
    end)
end
inventoryButton.Activated:Connect(function()
    inventoryPanel.Visible = not inventoryPanel.Visible
    refreshHotbar()
end)
inventoryClose.Activated:Connect(function() inventoryPanel.Visible = false end)
inventoryPrev.Activated:Connect(function()
    inventoryPage = math.max(1, inventoryPage - 1)
    refreshHotbar()
end)
inventoryNext.Activated:Connect(function()
    inventoryPage += 1
    refreshHotbar()
end)

local function bindToolContainer(container)
    if not container then return end
    container.DescendantAdded:Connect(refreshHotbar)
    container.DescendantRemoving:Connect(refreshHotbar)
end
local backpack = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack")
bindToolContainer(backpack)
if player.Character then bindToolContainer(player.Character) end
player.CharacterAdded:Connect(function(character)
    bindToolContainer(character)
    task.defer(refreshHotbar)
end)
pcall(function()
    UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then return end
        local key = input and input.KeyCode
        local keyName = key and key.Name or tostring(key)
        local index = tonumber(string.match(keyName, "One$") and "1"
            or string.match(keyName, "Two$") and "2"
            or string.match(keyName, "Three$") and "3"
            or string.match(keyName, "Four$") and "4"
            or string.match(keyName, "Five$") and "5")
        if index and slotTools[index] then
            equipHotbarTool(slotTools[index])
            refreshHotbar()
        end
    end)
end)
refreshHotbar()
uiLayout.UpdateScale()

end
buildHotbar()

-- 첫 행동 피드백: 몇 초만 보였다가 사라지는 짧은 배너 --------------------

local feedbackFrame = Instance.new("Frame")
feedbackFrame.Name = "Feedback"
feedbackFrame.AnchorPoint = Vector2.new(0.5, 0)
feedbackFrame.Position = UDim2.new(0.5, 0, 0, 148)
feedbackFrame.Size = UDim2.fromOffset(320, 36)
feedbackFrame.BackgroundColor3 = Color3.fromRGB(20, 48, 40)
feedbackFrame.BackgroundTransparency = 0.08
feedbackFrame.Visible = false
feedbackFrame.ZIndex = 16
feedbackFrame.Parent = hudRoot
uiLayout.FeedbackFrame = feedbackFrame
uiLayout.UpdateScale()
corner(feedbackFrame, 12)
local feedbackStroke = stroke(feedbackFrame)
feedbackStroke.Color = GREEN
feedbackStroke.Thickness = 1.5
local feedbackLabel = label(feedbackFrame, "Text", "", UDim2.fromOffset(10, 4), UDim2.fromOffset(300, 28), 14, Color3.fromRGB(190, 255, 222), Enum.Font.SourceSansBold, Enum.TextXAlignment.Center)

local feedbackVersion = 0
local function showFeedback(text)
    feedbackVersion += 1
    local version = feedbackVersion
    setShownText(feedbackLabel, text)
    feedbackFrame.Visible = true
    task.delay(1.8, function()
        if feedbackVersion == version then
            feedbackFrame.Visible = false
        end
    end)
end

-- 서버 연결 -------------------------------------------------

-- 첫 화면은 서버 상태를 기다리지 않고도 저장 언어/기기 언어에 맞게 그린다.
applyLanguageUI()

local welcomeShown = false
local feedbackPrev = nil
local function welcomeText()
    return pick("DEEP MINE에 오신 것을 환영합니다! 빛 기둥을 따라가 광물을 채굴해 보세요.", "Welcome to DEEP MINE! Follow the light beam and mine some ores.")
end

remotes:WaitForChild("StateUpdate").OnClientEvent:Connect(function(state)
    if type(state) ~= "table" then return end
    if applyHotbarState then applyHotbarState(state.HotbarSlots) end
    -- LanguageReady 신호를 놓쳤더라도 첫 상태의 저장 언어로 화면과 월드를 확실히 보여 준다.
    if not languageReady then
        local settings = state.Settings
        local serverLanguage = type(settings) == "table" and settings.Language or player:GetAttribute("Language")
        finishLanguageReady(serverLanguage)
    end
    local prevFeedback = feedbackPrev
    feedbackPrev = feedbackSnapshot(state)
    updateStatus(state)
    updateBagPanel(state)
    updateQuest(state.Quest, state)
    updateTutorial(state)
    local feedbackText = actionFeedback(prevFeedback, state)
    if feedbackText then showFeedback(feedbackText) end
    -- 첫 상태에서 저장된 언어를 확인한 뒤 환영 알림을 띄운다.
    if not welcomeShown then
        welcomeShown = true
        showToast(welcomeText())
    end
end)

remotes:WaitForChild("Notify").OnClientEvent:Connect(function(msg)
    if type(msg) == "string" then
        showToast(msg)
    end
end)

-- 화면이 준비되면 서버에 현재 상태를 다시 보내 달라고 요청한다.
remotes:WaitForChild("StateRequest"):FireServer()