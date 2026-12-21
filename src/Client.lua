-- Deep Mine: 화면 UI (상태/목표 패널, 가방 목록, 판매·강화 버튼, 길 안내 빛 기둥, 알림)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local Config = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))

local PANEL_BG = Color3.fromRGB(34, 32, 30)
local PANEL_ROW = Color3.fromRGB(50, 45, 40)
local DIVIDER_COLOR = Color3.fromRGB(96, 82, 64)
local STROKE_COLOR = Color3.fromRGB(198, 162, 98)
local ACCENT = Color3.fromRGB(255, 200, 96)
local TEXT_COLOR = Color3.fromRGB(244, 238, 228)
local MUTED = Color3.fromRGB(178, 168, 154)
local GOLD = Color3.fromRGB(255, 224, 130)
local VIOLET = Color3.fromRGB(214, 160, 255)
local GREEN = Color3.fromRGB(110, 230, 160)
local DISABLED_TOP = Color3.fromRGB(92, 86, 78)
local DISABLED_BOTTOM = Color3.fromRGB(54, 50, 45)
local BUTTON_BORDER = Color3.fromRGB(18, 15, 12)

local DEFAULTS = Config.DEFAULT_DATA
local FIRST_QUEST = Config.QUESTS[1]

local gui = Instance.new("ScreenGui")
gui.Name = "DeepMineHUD"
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
local HUD_REQUIRED_WIDTH = 524
local SHOP_PANEL_HEIGHT = 52 + #Config.REBIRTH_SHOP * 46 + 10
local ACHIEVEMENTS_PANEL_HEIGHT = 40 + #Config.ACHIEVEMENTS * 46 + 6
local COLLECTION_COLUMNS = 2
local COLLECTION_PANEL_WIDTH = 420
local COLLECTION_PANEL_HEIGHT = 52 + math.ceil(#Config.ORES / COLLECTION_COLUMNS) * 44 + 10
local MINE_GOALS_PANEL_HEIGHT = 40 + #Config.MINE_GOAL_AREAS * 70 + 10
local DAILY_GOALS_PANEL_HEIGHT = 40 + #Config.DAILY_GOALS * 58 + 10
local HUD_REQUIRED_HEIGHT = 16 + math.max(SHOP_PANEL_HEIGHT, ACHIEVEMENTS_PANEL_HEIGHT, COLLECTION_PANEL_HEIGHT, MINE_GOALS_PANEL_HEIGHT, DAILY_GOALS_PANEL_HEIGHT)
local function updateHudScale()
    local camera = workspace.CurrentCamera
    local viewport = camera and camera.ViewportSize
    local width = viewport and viewport.X or 1280
    local height = viewport and viewport.Y or 720
    local scale = math.min((width - 8) / HUD_REQUIRED_WIDTH, (height - 8) / HUD_REQUIRED_HEIGHT)
    scale = math.clamp(scale, 0.58, 1)
    uiScale.Scale = scale
    hudRoot.Size = UDim2.fromScale(1 / scale, 1 / scale)
end
updateHudScale()
local camera = workspace.CurrentCamera
if camera then
    if camera.GetPropertyChangedSignal then
        camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateHudScale)
    else
        camera.Changed:Connect(updateHudScale)
    end
end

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
    outline.Thickness = 2
    outline.Parent = button
    buttonStyles[button] = {Gradient = gradient, Top = topColor, Bottom = bottomColor}
    setButtonColors(button, topColor, bottomColor)
end

local function setButtonEnabled(button, enabled)
    local style = buttonStyles[button]
    if not style then return end
    if enabled then
        setButtonColors(button, style.Top, style.Bottom)
        button.TextColor3 = Color3.new(1, 1, 1)
    else
        setButtonColors(button, DISABLED_TOP, DISABLED_BOTTOM)
        button.TextColor3 = Color3.fromRGB(170, 160, 146)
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
    p.BackgroundColor3 = PANEL_BG
    p.BackgroundTransparency = 0.05
    p.Visible = false
    p.ZIndex = 10
    p.Parent = hudRoot
    corner(p, 12)
    stroke(p)
    return p
end

local function makeCloseButton(panel, x)
    local b = makeSmallButton(panel, "Close", "닫기", x, 7, 46, 24)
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

-- 왼쪽 위 패널: 상태 + 안내 목표 --------------------------------

local panel = Instance.new("Frame")
panel.Name = "Status"
panel.Position = UDim2.fromOffset(12, 8)
panel.Size = UDim2.fromOffset(272, 172)
panel.BackgroundColor3 = PANEL_BG
panel.BackgroundTransparency = 0.1
panel.Parent = hudRoot
corner(panel, 12)
stroke(panel)

label(panel, "Title", "DEEP MINE", UDim2.fromOffset(14, 7), UDim2.fromOffset(140, 18), 14, ACCENT, Enum.Font.SourceSansBold)
-- 첫 상태가 오기 전까지는 새 플레이어 기준 기본값을 보여 준다.
local questStepLabel = label(panel, "QuestStep", ("목표 1 / %d"):format(#Config.QUESTS), UDim2.fromOffset(150, 7), UDim2.fromOffset(108, 18), 12, Color3.fromRGB(190, 208, 226), Enum.Font.SourceSans, Enum.TextXAlignment.Right)
local coinsLabel = label(panel, "Coins", "코인 " .. formatNumber(DEFAULTS.Coins), UDim2.fromOffset(14, 27), UDim2.fromOffset(244, 24), 20, GOLD, Enum.Font.SourceSansBold)
local bagLabel = label(panel, "Bag", ("가방 0 / %d"):format(DEFAULTS.BagCapacity), UDim2.fromOffset(14, 52), UDim2.fromOffset(244, 18), 15, TEXT_COLOR)
local powerLabel = label(panel, "Power", ("곡괭이 공격력 %d"):format(DEFAULTS.PickaxePower), UDim2.fromOffset(14, 70), UDim2.fromOffset(244, 18), 15, TEXT_COLOR)
local rebirthLabel = label(panel, "Rebirth", "환생 0회 · 광물 가치 +0%", UDim2.fromOffset(14, 88), UDim2.fromOffset(244, 18), 14, VIOLET)

local divider = Instance.new("Frame")
divider.Name = "Divider"
divider.Position = UDim2.fromOffset(14, 111)
divider.Size = UDim2.fromOffset(244, 1)
divider.BackgroundColor3 = DIVIDER_COLOR
divider.BackgroundTransparency = 0.45
divider.BorderSizePixel = 0
divider.Parent = panel

local questTextLabel = label(panel, "QuestText", FIRST_QUEST.Text, UDim2.fromOffset(14, 116), UDim2.fromOffset(176, 20), 15, TEXT_COLOR, Enum.Font.SourceSansBold)
local questRewardLabel = label(panel, "QuestReward", ("보상 %d 코인"):format(FIRST_QUEST.Reward), UDim2.fromOffset(178, 117), UDim2.fromOffset(80, 18), 12, GOLD, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
local questHintLabel = label(panel, "QuestHint", FIRST_QUEST.Hint, UDim2.fromOffset(14, 136), UDim2.fromOffset(244, 15), 12, MUTED, Enum.Font.SourceSans)

local barBg = Instance.new("Frame")
barBg.Name = "BarBg"
barBg.Position = UDim2.fromOffset(14, 156)
barBg.Size = UDim2.fromOffset(244, 7)
barBg.BackgroundColor3 = Color3.fromRGB(54, 48, 42)
barBg.BorderSizePixel = 0
barBg.Parent = panel
corner(barBg, 4)

local barFill = Instance.new("Frame")
barFill.Name = "BarFill"
barFill.Size = UDim2.fromScale(0, 1)
barFill.BackgroundColor3 = ACCENT
barFill.BorderSizePixel = 0
barFill.Parent = barBg
corner(barFill, 4)

-- 버튼 ------------------------------------------------------

local shopPanel, achievementsPanel, collectionPanel, settingsPanel, mineGoalsPanel, dailyGoalsPanel -- 아래에서 만든다. 버튼이 여닫는다.
local showToast -- 아래에서 만든다. 버튼이 안내를 띄운다.

-- 한 번에 하나의 패널만 연다. 같은 버튼을 다시 누르면 닫힌다.
local function togglePanel(target)
    local show = not target.Visible
    shopPanel.Visible = false
    achievementsPanel.Visible = false
    collectionPanel.Visible = false
    settingsPanel.Visible = false
    mineGoalsPanel.Visible = false
    dailyGoalsPanel.Visible = false
    target.Visible = show
end

local buttons = Instance.new("Frame")
buttons.Name = "Buttons"
buttons.BackgroundTransparency = 1
buttons.Position = UDim2.fromOffset(12, 186)
buttons.Size = UDim2.fromOffset(272, 136)
buttons.Parent = hudRoot

local function makeButton(name, text, x, y, topColor, bottomColor)
    local b = Instance.new("TextButton")
    b.Name = name
    b.Position = UDim2.fromOffset(x, y)
    b.Size = UDim2.fromOffset(86, 40)
    b.BackgroundColor3 = bottomColor
    b.AutoButtonColor = true
    b.Text = text
    b.TextSize = 14
    b.Font = Enum.Font.SourceSansBold
    b.TextColor3 = Color3.new(1, 1, 1)
    b.Parent = buttons
    corner(b, 10)
    styleButton(b, topColor, bottomColor)
    return b
end

local sellBtn = makeButton("Sell", "판매", 0, 0, Color3.fromRGB(64, 186, 138), Color3.fromRGB(28, 118, 82))
local upgradeBtn = makeButton("Upgrade", "곡괭이", 93, 0, Color3.fromRGB(230, 170, 66), Color3.fromRGB(152, 98, 28))
local bagBtn = makeButton("Bag", "가방", 186, 0, Color3.fromRGB(68, 144, 220), Color3.fromRGB(34, 88, 154))
local dailyBtn = makeButton("Daily", "일일 보상", 186, 48, Color3.fromRGB(220, 148, 52), Color3.fromRGB(148, 92, 28))
local shopBtn = makeButton("ShopBtn", "상점", 0, 48, Color3.fromRGB(152, 98, 208), Color3.fromRGB(92, 54, 146))
local achievementsBtn = makeButton("AchievementsBtn", "업적", 93, 48, Color3.fromRGB(68, 154, 176), Color3.fromRGB(38, 100, 120))
local mineGoalsBtn = makeButton("MineGoalsBtn", "광산 목표", 186, 96, Color3.fromRGB(226, 122, 80), Color3.fromRGB(150, 72, 44))
local dailyGoalsBtn = makeButton("DailyGoalsBtn", "일일 목표", 0, 96, Color3.fromRGB(70, 168, 152), Color3.fromRGB(34, 104, 94))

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

-- 퀵 버튼: 로비 발판을 한 번 이용했거나 첫 목표를 마치면 열린다.
local quickButtons = {
    Sell = {Button = sellBtn, LockedText = "판매\n발판 이용",
        Guide = "로비의 초록색 판매소 발판을 먼저 이용해 주세요."},
    Pickaxe = {Button = upgradeBtn, LockedText = "곡괭이\n발판 이용",
        Guide = "로비의 노란색 곡괭이 강화 발판을 먼저 이용해 주세요.",
        Name = "곡괭이", Upgrades = Config.PICKAXE_UPGRADES, Stat = "Power", Default = DEFAULTS.PickaxePower,
        MaxText = "곡괭이 MAX", MaxToast = "곡괭이가 이미 최고 단계입니다.", Remote = "UpgradeRequest"},
    Bag = {Button = bagBtn, LockedText = "가방\n발판 이용",
        Guide = "로비의 파란색 가방 강화 발판을 먼저 이용해 주세요.",
        Name = "가방", Upgrades = Config.BAG_UPGRADES, Stat = "Capacity", Default = DEFAULTS.BagCapacity,
        MaxText = "가방 MAX", MaxToast = "가방이 이미 최고 단계입니다.", Remote = "BagUpgradeRequest"},
}
local currentState = nil
local quickUnlocked = {}

local function nextUpgradeFor(def, state)
    local current = math.floor(state[def.Stat] or def.Default)
    for _, upgrade in ipairs(def.Upgrades) do
        if upgrade[def.Stat] > current then return upgrade end
    end
    return nil
end

local function updateUpgradeButton(station, state, coins)
    local def = quickButtons[station]
    if not quickUnlocked[station] then
        def.Button.Text = def.LockedText
        def.Button.TextSize = 12
        setButtonEnabled(def.Button, false)
        return
    end
    local nextUpgrade = nextUpgradeFor(def, state)
    if not nextUpgrade then
        def.Button.Text = def.MaxText
        def.Button.TextSize = 13
        setButtonEnabled(def.Button, false)
        return
    end
    def.Button.Text = ("%s 강화\n%s 코인"):format(def.Name, formatNumber(nextUpgrade.Cost))
    def.Button.TextSize = 12
    setButtonEnabled(def.Button, coins >= nextUpgrade.Cost)
end

local function updateActionButtons(state)
    currentState = state
    if not state then
        for station, def in pairs(quickButtons) do
            quickUnlocked[station] = false
            def.Button.Text = def.LockedText
            def.Button.TextSize = 12
            setButtonEnabled(def.Button, false)
        end
        return
    end
    local quest = state.Quest
    -- 첫 안내 목표를 마쳤거나 반복 목표에 들어섰으면 퀵 버튼을 모두 연다.
    local firstDone = quest == nil or quest.Repeat == true or (quest.Step or 1) > 1
    local stations = state.Stations or {}
    for station in pairs(quickButtons) do
        quickUnlocked[station] = firstDone or stations[station] == true
    end

    local sell = quickButtons.Sell
    sell.Button.Text = quickUnlocked.Sell and "판매" or sell.LockedText
    sell.Button.TextSize = quickUnlocked.Sell and 14 or 12
    setButtonEnabled(sell.Button, quickUnlocked.Sell)

    local coins = math.floor(state.Coins or 0)
    updateUpgradeButton("Pickaxe", state, coins)
    updateUpgradeButton("Bag", state, coins)
end

local function handleQuickAction(station)
    local def = quickButtons[station]
    playClick()
    if not quickUnlocked[station] then
        showToast(def.Guide)
        return
    end
    if station == "Sell" then
        remotes:WaitForChild("SellRequest"):FireServer()
        return
    end
    local state = currentState or {}
    local coins = math.floor(state.Coins or 0)
    local nextUpgrade = nextUpgradeFor(def, state)
    if not nextUpgrade then
        showToast(def.MaxToast)
    elseif coins < nextUpgrade.Cost then
        showToast(("코인이 부족합니다. 필요 %s / 보유 %s"):format(formatNumber(nextUpgrade.Cost), formatNumber(coins)))
    else
        remotes:WaitForChild(def.Remote):FireServer()
    end
end

sellBtn.Activated:Connect(function() handleQuickAction("Sell") end)
upgradeBtn.Activated:Connect(function() handleQuickAction("Pickaxe") end)
bagBtn.Activated:Connect(function() handleQuickAction("Bag") end)
updateActionButtons(nil)

-- 오른쪽 위 패널: 가방 목록 ----------------------------------

local bagPanel = Instance.new("Frame")
bagPanel.Name = "BagPanel"
bagPanel.AnchorPoint = Vector2.new(1, 0)
bagPanel.Position = UDim2.new(1, -12, 0, 8)
bagPanel.Size = UDim2.fromOffset(228, 78)
bagPanel.BackgroundColor3 = PANEL_BG
bagPanel.BackgroundTransparency = 0.1
bagPanel.Parent = hudRoot
corner(bagPanel, 12)
stroke(bagPanel)

label(bagPanel, "Title", "가방", UDim2.fromOffset(14, 6), UDim2.fromOffset(30, 18), 13, ACCENT, Enum.Font.SourceSansBold)

local collectionBtn = makeSmallButton(bagPanel, "CollectionBtn", "도감", 46, 5, 48, 22)
local settingsBtn = makeSmallButton(bagPanel, "SettingsBtn", "설정", 98, 5, 48, 22)
local bagToggle = makeSmallButton(bagPanel, "BagToggle", "접기", 150, 5, 62, 22)
collectionBtn.Activated:Connect(function()
    playClick()
    togglePanel(collectionPanel)
end)
settingsBtn.Activated:Connect(function()
    playClick()
    togglePanel(settingsPanel)
end)

local bagRows = Instance.new("Frame")
bagRows.Name = "Rows"
bagRows.BackgroundTransparency = 1
bagRows.Position = UDim2.fromOffset(14, 28)
bagRows.Size = UDim2.fromOffset(200, 20)
bagRows.Parent = bagPanel

local bagEmpty = label(bagPanel, "Empty", "비어 있음", UDim2.fromOffset(14, 28), UDim2.fromOffset(200, 20), 14, MUTED)

local bagTotalLabel = label(bagPanel, "TotalLabel", "판매 합계", UDim2.fromOffset(14, 50), UDim2.fromOffset(90, 20), 13, MUTED)
local bagTotalValue = label(bagPanel, "TotalValue", "0 코인", UDim2.fromOffset(112, 50), UDim2.fromOffset(102, 20), 14, GOLD, Enum.Font.SourceSansBold, Enum.TextXAlignment.Right)

local bagCollapsed = false
local bagExpandedHeight = 78
local bagEmptyShown = true

local function applyBagLayout()
    bagRows.Visible = not bagCollapsed
    bagTotalLabel.Visible = not bagCollapsed
    bagTotalValue.Visible = not bagCollapsed
    bagEmpty.Visible = (not bagCollapsed) and bagEmptyShown
    bagToggle.Text = bagCollapsed and "펼치기" or "접기"
    bagPanel.Size = UDim2.fromOffset(228, bagCollapsed and 34 or bagExpandedHeight)
end

bagToggle.Activated:Connect(function()
    playClick()
    bagCollapsed = not bagCollapsed
    applyBagLayout()
end)
applyBagLayout()

local function updateBagPanel(state)
    local ores = state.Ores or {}
    local mult = state.Multiplier or 1
    for _, child in ipairs(bagRows:GetChildren()) do
        child:Destroy()
    end
    local y = 0
    local shown = 0
    for _, ore in ipairs(Config.ORES) do
        local n = math.floor(ores[ore.Id] or 0)
        if n > 0 then
            local rowFrame = Instance.new("Frame")
            rowFrame.Name = ore.Id
            rowFrame.BackgroundTransparency = 1
            rowFrame.Position = UDim2.fromOffset(0, y)
            rowFrame.Size = UDim2.fromOffset(200, 20)
            rowFrame.Parent = bagRows

            local dot = Instance.new("Frame")
            dot.Name = "Dot"
            dot.Position = UDim2.fromOffset(0, 5)
            dot.Size = UDim2.fromOffset(10, 10)
            dot.BackgroundColor3 = ore.Color
            dot.BorderSizePixel = 0
            dot.Parent = rowFrame
            corner(dot, 5)

            label(rowFrame, "Name", ore.Name, UDim2.fromOffset(16, 0), UDim2.fromOffset(54, 20), 14, TEXT_COLOR)
            label(rowFrame, "Count", "×" .. n, UDim2.fromOffset(70, 0), UDim2.fromOffset(44, 20), 14, TEXT_COLOR, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
            local value = Config.stackValue(ore, n, mult)
            label(rowFrame, "Value", formatNumber(value) .. " 코인", UDim2.fromOffset(114, 0), UDim2.fromOffset(86, 20), 13, GOLD, Enum.Font.SourceSans, Enum.TextXAlignment.Right)

            y += 20
            shown += 1
        end
    end
    local rowsHeight = math.max(shown, 1) * 20
    local totalY = 28 + rowsHeight + 2
    bagEmptyShown = shown == 0
    bagRows.Size = UDim2.fromOffset(200, rowsHeight)
    bagTotalLabel.Position = UDim2.fromOffset(14, totalY)
    bagTotalValue.Position = UDim2.fromOffset(112, totalY)
    bagTotalValue.Text = formatNumber(state.SellTotal or 0) .. " 코인"
    bagExpandedHeight = totalY + 28
    applyBagLayout()
end

-- 환생 상점 패널: 환생 코인으로 영구 혜택을 산다 ---------------

shopPanel = makePopupPanel("ShopPanel", 320, SHOP_PANEL_HEIGHT)

label(shopPanel, "Title", "환생 상점", UDim2.fromOffset(14, 8), UDim2.fromOffset(140, 20), 15, VIOLET, Enum.Font.SourceSansBold)
local shopCoinLabel = label(shopPanel, "Coins", "환생 코인 0", UDim2.fromOffset(14, 29), UDim2.fromOffset(130, 18), 13, GOLD, Enum.Font.SourceSansBold)
label(shopPanel, "Hint", "환생 시 획득", UDim2.fromOffset(146, 29), UDim2.fromOffset(160, 18), 11, MUTED, Enum.Font.SourceSans, Enum.TextXAlignment.Right)

makeCloseButton(shopPanel, 262)

local shopRows = {}
for i, item in ipairs(Config.REBIRTH_SHOP) do
    local row = Instance.new("Frame")
    row.Name = item.Id
    row.BackgroundColor3 = PANEL_ROW
    row.BackgroundTransparency = 0.35
    row.Position = UDim2.fromOffset(14, 52 + (i - 1) * 46)
    row.Size = UDim2.fromOffset(292, 42)
    row.Parent = shopPanel
    corner(row, 8)

    label(row, "Name", item.Name, UDim2.fromOffset(10, 3), UDim2.fromOffset(94, 18), 14, TEXT_COLOR, Enum.Font.SourceSansBold)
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
    buy.TextColor3 = Color3.new(1, 1, 1)
    buy.Parent = row
    corner(buy, 8)
    styleButton(buy, Color3.fromRGB(160, 104, 214), Color3.fromRGB(94, 56, 148))

    local remote = remotes:WaitForChild("ShopRequest")
    buy.Activated:Connect(function()
        playClick()
        remote:FireServer(item.Id)
    end)

    shopRows[item.Id] = { Level = levelLabel, Effect = effectLabel, Button = buy }
end

local function updateShop(state)
    local coins = math.floor(state.RebirthCoins or 0)
    local levels = state.Shop or {}
    shopCoinLabel.Text = "환생 코인 " .. formatNumber(coins)
    for _, item in ipairs(Config.REBIRTH_SHOP) do
        local row = shopRows[item.Id]
        local level = math.clamp(math.floor(tonumber(levels[item.Id]) or 0), 0, item.MaxLevel)
        row.Level.Text = ("%d / %d"):format(level, item.MaxLevel)
        -- 0단계일 때는 다음 단계(1단계)에서 얻는 효과를 미리 보여 준다.
        row.Effect.Text = Config.shopEffectText(item.Id, math.max(level, 1))
        if level >= item.MaxLevel then
            row.Button.Text = "최고 단계"
            setButtonEnabled(row.Button, false)
        else
            local cost = Config.shopCost(item, level)
            row.Button.Text = formatNumber(cost) .. " 환생 코인"
            setButtonEnabled(row.Button, coins >= cost)
        end
    end
end

updateShop({RebirthCoins = DEFAULTS.RebirthCoins, Shop = DEFAULTS.RebirthShop})

-- 업적 패널: 조건을 채우면 보상을 자동으로 받는다 ---------------

achievementsPanel = makePopupPanel("AchievementsPanel", 320, ACHIEVEMENTS_PANEL_HEIGHT)

label(achievementsPanel, "Title", "업적", UDim2.fromOffset(14, 8), UDim2.fromOffset(120, 20), 15, ACCENT, Enum.Font.SourceSansBold)
local achievementCountLabel = label(achievementsPanel, "Count", ("0 / %d"):format(#Config.ACHIEVEMENTS), UDim2.fromOffset(140, 10), UDim2.fromOffset(112, 18), 12, MUTED, Enum.Font.SourceSans, Enum.TextXAlignment.Right)

makeCloseButton(achievementsPanel, 262)

local achievementRows = {}
for i, achievement in ipairs(Config.ACHIEVEMENTS) do
    local row = Instance.new("Frame")
    row.Name = achievement.Id
    row.BackgroundColor3 = PANEL_ROW
    row.BackgroundTransparency = 0.35
    row.Position = UDim2.fromOffset(14, 40 + (i - 1) * 46)
    row.Size = UDim2.fromOffset(292, 42)
    row.Parent = achievementsPanel
    corner(row, 8)

    local nameLabel = label(row, "Name", achievement.Name, UDim2.fromOffset(10, 3), UDim2.fromOffset(150, 18), 13, TEXT_COLOR, Enum.Font.SourceSansBold)
    label(row, "Reward", ("+%d 코인"):format(achievement.Reward), UDim2.fromOffset(160, 3), UDim2.fromOffset(122, 18), 11, GOLD, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
    label(row, "Text", achievement.Text, UDim2.fromOffset(10, 21), UDim2.fromOffset(190, 16), 11, MUTED, Enum.Font.SourceSans)
    local progressLabel = label(row, "Progress", "", UDim2.fromOffset(200, 21), UDim2.fromOffset(82, 16), 11, ACCENT, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
    achievementRows[achievement.Id] = { Name = nameLabel, Progress = progressLabel }
end

local function updateAchievements(state)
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
    local doneCount = 0
    for _, achievement in ipairs(Config.ACHIEVEMENTS) do
        local row = achievementRows[achievement.Id]
        if unlocked[achievement.Id] then
            doneCount += 1
            row.Name.TextColor3 = GREEN
            row.Progress.Text = "완료"
            row.Progress.TextColor3 = GREEN
        else
            local progress = math.clamp(math.floor(Config.achievementProgress(data, achievement)), 0, achievement.Goal)
            row.Name.TextColor3 = TEXT_COLOR
            row.Progress.Text = ("%d / %d"):format(progress, achievement.Goal)
            row.Progress.TextColor3 = ACCENT
        end
    end
    achievementCountLabel.Text = ("%d / %d"):format(doneCount, #Config.ACHIEVEMENTS)
end

updateAchievements({})

-- 광산 목표 패널: 광산별 목표 진행도와 보상 --------------------

mineGoalsPanel = makePopupPanel("MineGoalsPanel", 320, MINE_GOALS_PANEL_HEIGHT)

label(mineGoalsPanel, "Title", "광산 목표", UDim2.fromOffset(14, 8), UDim2.fromOffset(120, 20), 15, ACCENT, Enum.Font.SourceSansBold)
local mineGoalsCountLabel = label(mineGoalsPanel, "Count", ("0 / %d"):format(#Config.MINE_GOAL_AREAS), UDim2.fromOffset(140, 10), UDim2.fromOffset(112, 18), 12, MUTED, Enum.Font.SourceSans, Enum.TextXAlignment.Right)

makeCloseButton(mineGoalsPanel, 262)

local mineGoalRows = {}
for i, info in ipairs(Config.MINE_GOAL_AREAS) do
    local row = Instance.new("Frame")
    row.Name = info.Id
    row.BackgroundColor3 = PANEL_ROW
    row.BackgroundTransparency = 0.35
    row.Position = UDim2.fromOffset(14, 40 + (i - 1) * 70)
    row.Size = UDim2.fromOffset(292, 62)
    row.Parent = mineGoalsPanel
    corner(row, 8)

    local goal = Config.MINE_GOALS[info.Id] and Config.MINE_GOALS[info.Id][1]
    label(row, "Name", info.Title, UDim2.fromOffset(10, 4), UDim2.fromOffset(130, 18), 13, TEXT_COLOR, Enum.Font.SourceSansBold)
    label(row, "Reward", goal and ("+%d 코인"):format(goal.Reward) or "", UDim2.fromOffset(160, 4), UDim2.fromOffset(122, 18), 11, GOLD, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
    label(row, "Goal", goal and goal.Text or "", UDim2.fromOffset(10, 23), UDim2.fromOffset(190, 16), 11, MUTED, Enum.Font.SourceSans)
    local progress = label(row, "Progress", "", UDim2.fromOffset(190, 23), UDim2.fromOffset(92, 16), 11, ACCENT, Enum.Font.SourceSansBold, Enum.TextXAlignment.Right)

    local barBg = Instance.new("Frame")
    barBg.Name = "BarBg"
    barBg.Position = UDim2.fromOffset(10, 46)
    barBg.Size = UDim2.fromOffset(272, 7)
    barBg.BackgroundColor3 = Color3.fromRGB(54, 48, 42)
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

    mineGoalRows[info.Id] = { Progress = progress, BarFill = barFill, Goal = goal }
end

local function updateMineGoals(state)
    local saved = (state and state.MineGoals) or {}
    local rebirths = math.floor((state and state.Rebirths) or 0)
    local doneCount = 0
    for _, info in ipairs(Config.MINE_GOAL_AREAS) do
        local row = mineGoalRows[info.Id]
        local goal = row.Goal
        if goal then
            local progress = math.clamp(math.floor(tonumber(saved[goal.Id]) or 0), 0, goal.Count)
            if progress >= goal.Count then doneCount += 1 end
            if rebirths < info.Required then
                row.Progress.Text = ("환생 %d회 후"):format(info.Required)
                row.Progress.TextColor3 = MUTED
                row.BarFill.Size = UDim2.fromScale(0, 1)
                row.BarFill.BackgroundColor3 = MUTED
            elseif progress >= goal.Count then
                row.Progress.Text = "완료"
                row.Progress.TextColor3 = GREEN
                row.BarFill.Size = UDim2.fromScale(1, 1)
                row.BarFill.BackgroundColor3 = GREEN
            else
                row.Progress.Text = ("%d / %d"):format(progress, goal.Count)
                row.Progress.TextColor3 = ACCENT
                row.BarFill.Size = UDim2.fromScale(math.clamp(progress / goal.Count, 0, 1), 1)
                row.BarFill.BackgroundColor3 = ACCENT
            end
        end
    end
    mineGoalsCountLabel.Text = ("%d / %d"):format(doneCount, #Config.MINE_GOAL_AREAS)
end

updateMineGoals({})

-- 일일 목표 패널: 매일 자정에 새로 시작하는 목표 3개 ---------------

dailyGoalsPanel = makePopupPanel("DailyGoalsPanel", 320, DAILY_GOALS_PANEL_HEIGHT)

label(dailyGoalsPanel, "Title", "일일 목표", UDim2.fromOffset(14, 8), UDim2.fromOffset(120, 20), 15, ACCENT, Enum.Font.SourceSansBold)
local dailyGoalsCountLabel = label(dailyGoalsPanel, "Count", ("0 / %d"):format(#Config.DAILY_GOALS), UDim2.fromOffset(140, 10), UDim2.fromOffset(112, 18), 12, MUTED, Enum.Font.SourceSans, Enum.TextXAlignment.Right)

makeCloseButton(dailyGoalsPanel, 262)

local dailyGoalRows = {}
for i, goal in ipairs(Config.DAILY_GOALS) do
    local row = Instance.new("Frame")
    row.Name = goal.Id
    row.BackgroundColor3 = PANEL_ROW
    row.BackgroundTransparency = 0.35
    row.Position = UDim2.fromOffset(14, 40 + (i - 1) * 58)
    row.Size = UDim2.fromOffset(292, 50)
    row.Parent = dailyGoalsPanel
    corner(row, 8)

    label(row, "Text", goal.Text, UDim2.fromOffset(10, 4), UDim2.fromOffset(180, 18), 12, TEXT_COLOR, Enum.Font.SourceSansBold)
    label(row, "Reward", ("+%d 코인"):format(goal.Reward), UDim2.fromOffset(176, 4), UDim2.fromOffset(106, 18), 11, GOLD, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
    local progress = label(row, "Progress", "", UDim2.fromOffset(10, 21), UDim2.fromOffset(272, 15), 11, ACCENT, Enum.Font.SourceSans)

    local barBg = Instance.new("Frame")
    barBg.Name = "BarBg"
    barBg.Position = UDim2.fromOffset(10, 39)
    barBg.Size = UDim2.fromOffset(272, 5)
    barBg.BackgroundColor3 = Color3.fromRGB(54, 48, 42)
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

    dailyGoalRows[goal.Id] = { Progress = progress, BarFill = barFill }
end

local function updateDailyGoals(state)
    local saved = (state and state.DailyGoals) or {}
    local doneCount = 0
    for _, goal in ipairs(Config.DAILY_GOALS) do
        local row = dailyGoalRows[goal.Id]
        local progress = math.clamp(math.floor(tonumber(saved[goal.Id]) or 0), 0, goal.Count)
        if progress >= goal.Count then
            doneCount += 1
            row.Progress.Text = "완료"
            row.Progress.TextColor3 = GREEN
            row.BarFill.Size = UDim2.fromScale(1, 1)
            row.BarFill.BackgroundColor3 = GREEN
        else
            row.Progress.Text = ("진행 %d / %d"):format(progress, goal.Count)
            row.Progress.TextColor3 = ACCENT
            row.BarFill.Size = UDim2.fromScale(math.clamp(progress / goal.Count, 0, 1), 1)
            row.BarFill.BackgroundColor3 = ACCENT
        end
    end
    dailyGoalsCountLabel.Text = ("%d / %d"):format(doneCount, #Config.DAILY_GOALS)
end

updateDailyGoals({})

-- 광물 도감 패널: 처음 캔 광물을 기록하고 보상을 준다 ---------------

collectionPanel = makePopupPanel("CollectionPanel", COLLECTION_PANEL_WIDTH, COLLECTION_PANEL_HEIGHT)

label(collectionPanel, "Title", "광물 도감", UDim2.fromOffset(14, 8), UDim2.fromOffset(120, 20), 15, ACCENT, Enum.Font.SourceSansBold)
local collectionCountLabel = label(collectionPanel, "Count", ("0 / %d"):format(#Config.ORES), UDim2.fromOffset(250, 10), UDim2.fromOffset(100, 18), 12, MUTED, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
makeCloseButton(collectionPanel, COLLECTION_PANEL_WIDTH - 60)

local collectionRows = {}
for i, ore in ipairs(Config.ORES) do
    local column = (i - 1) % COLLECTION_COLUMNS
    local rowIndex = math.floor((i - 1) / COLLECTION_COLUMNS)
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

    label(row, "Name", ore.Name, UDim2.fromOffset(26, 3), UDim2.fromOffset(94, 18), 13, TEXT_COLOR, Enum.Font.SourceSansBold)
    label(row, "Reward", ("첫 발견 +%d 코인"):format(ore.DiscoverReward or 0), UDim2.fromOffset(26, 21), UDim2.fromOffset(120, 16), 10, MUTED, Enum.Font.SourceSans)
    collectionRows[ore.Id] = label(row, "Status", "미발견", UDim2.fromOffset(120, 4), UDim2.fromOffset(64, 18), 10, MUTED, Enum.Font.SourceSansBold, Enum.TextXAlignment.Right)
end

local function updateCollection(state)
    local discovered = state.Discoveries or {}
    local count = 0
    for _, ore in ipairs(Config.ORES) do
        local statusLabel = collectionRows[ore.Id]
        if discovered[ore.Id] then
            count += 1
            statusLabel.Text = "발견"
            statusLabel.TextColor3 = GREEN
        else
            statusLabel.Text = "미발견"
            statusLabel.TextColor3 = MUTED
        end
    end
    collectionCountLabel.Text = ("%d / %d"):format(count, #Config.ORES)
end

updateCollection({})

-- 설정 패널: 소리와 화면 효과를 기기에서 바꾼다 ---------------

settingsPanel = makePopupPanel("SettingsPanel", 320, 52 + 2 * 46 + 10)

label(settingsPanel, "Title", "설정", UDim2.fromOffset(14, 8), UDim2.fromOffset(120, 20), 15, ACCENT, Enum.Font.SourceSansBold)
makeCloseButton(settingsPanel, 262)

local soundToggle = makeSmallButton(settingsPanel, "SoundToggle", "소리: 켜짐", 14, 52, 292, 40)
soundToggle.TextSize = 14
local effectsToggle = makeSmallButton(settingsPanel, "EffectsToggle", "효과: 보통", 14, 98, 292, 40)
effectsToggle.TextSize = 14

local function applySettings()
    soundToggle.Text = soundMuted and "소리: 꺼짐" or "소리: 켜짐"
    effectsToggle.Text = effectsReduced and "효과: 줄이기" or "효과: 보통"
    player:SetAttribute("SoundMuted", soundMuted)
    player:SetAttribute("EffectsReduced", effectsReduced)
    -- 조명도 함께 끄면 저사양 기기에서 화면 계산이 가벼워진다.
    for _, inst in ipairs(workspace:GetDescendants()) do
        if inst:IsA("PointLight") then
            inst.Enabled = not effectsReduced
        end
    end
end

local function sendSettings()
    remotes:WaitForChild("StateRequest"):FireServer("Settings", {
        SoundMuted = soundMuted,
        EffectsReduced = effectsReduced,
    })
end

soundToggle.Activated:Connect(function()
    soundMuted = not soundMuted
    playClick()
    applySettings()
    sendSettings()
    showToast(soundMuted and "소리를 껐습니다." or "소리를 켰습니다.")
end)

effectsToggle.Activated:Connect(function()
    effectsReduced = not effectsReduced
    playClick()
    applySettings()
    sendSettings()
    showToast(effectsReduced and "화면 효과를 줄였습니다." or "화면 효과를 보통으로 되돌렸습니다.")
end)

-- 서버 저장 데이터의 설정을 화면에 적용한다. 값이 그대로면 화면을 다시 계산하지 않는다.
local function applySettingsFromState(settings)
    if type(settings) ~= "table" then return end
    local muted = settings.SoundMuted == true
    local reduced = settings.EffectsReduced == true
    if settingsInitialized and muted == soundMuted and reduced == effectsReduced then return end
    settingsInitialized = true
    soundMuted = muted
    effectsReduced = reduced
    applySettings()
end

applySettings()

-- 다음에 갈 곳을 알려 주는 빛 기둥 ----------------------------

local beam = nil

local function clearBeam()
    if beam then
        beam:Destroy()
        beam = nil
    end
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

local function setGuideTarget(quest)
    local target = quest and quest.Target and findLobbyPart(quest.Target)
    if not target then
        clearBeam()
        return
    end
    if not beam then
        beam = Instance.new("Part")
        beam.Name = "GuideBeam"
        beam.Anchored = true
        beam.CanCollide = false
        beam.CanTouch = false
        beam.CanQuery = false
        beam.Material = Enum.Material.Neon
        beam.Color = Color3.fromRGB(120, 225, 255)
        beam.Transparency = 0.45
        beam.Size = Vector3.new(2.2, BEAM_HEIGHT, 2.2)
        beam.Parent = workspace
    end
    local p = target.Position
    beam.CFrame = CFrame.new(p.X, BEAM_HEIGHT / 2, p.Z)
end

-- 목표 표시 갱신 ---------------------------------------------

local function updateQuest(quest)
    if quest then
        questStepLabel.Text = quest.Label or ("목표 %d / %d"):format(quest.Step, quest.Total)
        questTextLabel.Text = quest.Text
        questRewardLabel.Text = ("보상 %d 코인"):format(quest.Reward)
        questHintLabel.Text = quest.Hint
        barFill.BackgroundColor3 = ACCENT
        barFill.Size = UDim2.fromScale(math.clamp(quest.Progress / quest.Count, 0, 1), 1)
    else
        questStepLabel.Text = "안내 목표"
        questTextLabel.Text = "모든 목표 완료!"
        questRewardLabel.Text = ""
        questHintLabel.Text = "이제 자유롭게 플레이하세요."
        barFill.BackgroundColor3 = GREEN
        barFill.Size = UDim2.fromScale(1, 1)
    end
    setGuideTarget(quest)
end

local function updateStatus(state)
    coinsLabel.Text = "코인 " .. formatNumber(state.Coins or 0)
    bagLabel.Text = ("가방 %d / %d"):format(math.floor(state.Used or 0), math.floor(state.Capacity or 0))
    powerLabel.Text = ("곡괭이 공격력 %d"):format(math.floor(state.Power or 1))
    local mult = state.Multiplier or (1 + (state.Rebirths or 0) * Config.REBIRTH_VALUE_BONUS)
    local bonus = math.floor((mult - 1) * 100 + 0.5)
    rebirthLabel.Text = ("환생 %d회 · 광물 가치 +%d%%"):format(math.floor(state.Rebirths or 0), bonus)
    updateShop(state)
    updateAchievements(state)
    updateMineGoals(state)
    updateDailyGoals(state)
    updateCollection(state)
    updateActionButtons(state)
    applySettingsFromState(state.Settings)
end

-- 화면 위쪽 알림 메시지 ----------------------------------------

local toast = nil

showToast = function(msg)
    if toast then
        toast:Destroy()
    end
    local t = Instance.new("TextLabel")
    t.Name = "Toast"
    t.AnchorPoint = Vector2.new(0.5, 1)
    t.Position = UDim2.new(0.5, 0, 1, -96)
    t.AutomaticSize = Enum.AutomaticSize.Y
    t.Size = UDim2.new(1, -24, 0, 0)
    t.TextWrapped = true
    t.BackgroundColor3 = PANEL_BG
    t.BackgroundTransparency = 0.1
    t.Font = Enum.Font.SourceSansBold
    t.Text = msg
    t.TextSize = 17
    t.TextColor3 = TEXT_COLOR
    t.Visible = true
    t.ZIndex = 20
    t.Parent = hudRoot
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
    toast = t
    task.delay(2.7, function()
        if toast == t then
            TweenService:Create(t, TweenInfo.new(0.4), {BackgroundTransparency = 1, TextTransparency = 1}):Play()
        end
    end)
    -- 새 알림이 먼저 사라졌더라도 이미 지운 알림을 또 지우는 것은 안전하다.
    task.delay(3.15, function()
        if toast == t then toast = nil end
        t:Destroy()
    end)
end

-- 튜토리얼 오버레이 ------------------------------------------

local tutorialFrame = Instance.new("Frame")
tutorialFrame.Name = "Tutorial"
tutorialFrame.AnchorPoint = Vector2.new(0.5, 0)
tutorialFrame.Position = UDim2.new(0.5, 0, 0, 8)
tutorialFrame.Size = UDim2.fromOffset(420, 46)
tutorialFrame.BackgroundColor3 = PANEL_BG
tutorialFrame.BackgroundTransparency = 0.1
tutorialFrame.Visible = false
tutorialFrame.ZIndex = 15
tutorialFrame.Parent = hudRoot
corner(tutorialFrame, 10)
stroke(tutorialFrame)

local tutorialText = label(tutorialFrame, "Text", "", UDim2.fromOffset(12, 6), UDim2.fromOffset(300, 34), 14, TEXT_COLOR, Enum.Font.SourceSansBold)
tutorialText.TextWrapped = true

local tutorialSkip = makeSmallButton(tutorialFrame, "Skip", "건너뛰기", 318, 11, 90, 24)
tutorialSkip.Activated:Connect(function()
    playClick()
    remotes:WaitForChild("StateRequest"):FireServer("TutorialSkip", {})
    tutorialFrame.Visible = false
end)

local tutorialInitialized = false
local function updateTutorial(state)
    local step = state and state.TutorialStep
    if type(step) ~= "number" or step < 0 then
        tutorialFrame.Visible = false
        return
    end
    local tutorialStep = Config.TUTORIAL_STEPS and Config.TUTORIAL_STEPS[step + 1]
    local text = ""
    if tutorialStep then
        text = ("튜토리얼: %s"):format(tutorialStep.Text)
    else
        local quest = state.Quest
        if quest then
            text = ("튜토리얼: %s"):format(quest.Text)
        else
            text = "튜토리얼: 자유롭게 플레이하세요"
        end
    end
    tutorialText.Text = text
    tutorialFrame.Visible = true
end

-- 서버 연결 -------------------------------------------------

remotes:WaitForChild("StateUpdate").OnClientEvent:Connect(function(state)
    if type(state) ~= "table" then return end
    updateStatus(state)
    updateBagPanel(state)
    updateQuest(state.Quest)
    updateTutorial(state)
end)

remotes:WaitForChild("Notify").OnClientEvent:Connect(function(msg)
    if type(msg) == "string" then
        showToast(msg)
    end
end)

-- 화면이 준비되면 서버에 현재 상태를 다시 보내 달라고 요청한다.
remotes:WaitForChild("StateRequest"):FireServer()

showToast("DEEP MINE에 오신 것을 환영합니다! 빛 기둥을 따라가 광물을 채굴해 보세요.")