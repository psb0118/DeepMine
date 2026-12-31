-- Deep Mine: 곡괭이 클라이언트 (스윙, 타격/파괴 효과, 강화 단계 색상)
local tool = script.Parent
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GameConfig"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local remote = remotes:WaitForChild("MineRequest")
local mineResult = remotes:WaitForChild("MineResult")
local oreBroken = remotes:WaitForChild("OreBroken")

-- 설정 패널에서 바꾸는 값. 플레이어 속성으로 두어 이 스크립트와 HUD가 함께 읽는다.
local function soundMuted()
    return player:GetAttribute("SoundMuted") == true
end
local function effectsReduced()
    return player:GetAttribute("EffectsReduced") == true
end

local function graphicsParticleScale()
    local scale = tonumber(player:GetAttribute("GraphicsParticleScale"))
    return math.clamp(scale or 1, 0.25, 1)
end

local function graphicsLightScale()
    local scale = tonumber(player:GetAttribute("GraphicsLightScale"))
    return math.clamp(scale or 1, 0.25, 1)
end

-- 멀리 있는 다른 플레이어의 채굴 효과는 각 클라이언트에서 만들지 않는다.
local MAX_LOCAL_EFFECT_DISTANCE = 110
local MAX_BREAK_BURST_PARTICLES = 72

local function isLocalEffectInRange(position)
    local camera = workspace.CurrentCamera
    local origin = camera and camera.CFrame and camera.CFrame.Position
    if not origin then
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        origin = root and root.Position
    end
    if not origin then return true end
    local offset = position - origin
    return offset.Magnitude <= MAX_LOCAL_EFFECT_DISTANCE
end

local mouse
local busy = false
-- Tool.Grip controls how the entire pickaxe sits in the hand; tilt it diagonally instead of laying the head across the shoulders.
local GRIP_TILT_Z = 35
local originalGrip = tool.Grip * CFrame.Angles(0, 0, math.rad(GRIP_TILT_Z))
local visualsMade = false
local swingTween, resetTween
local headParts = {}

-- 자주 쓰는 TweenInfo는 한 번만 만들어 둔다. (휘두름 트윈은 강화 단계에 따라 길이가 달라져 그때그때 만든다)
local FLOAT_MOVE_INFO = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local FLOAT_FADE_INFO = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local IMPACT_LIGHT_INFO = TweenInfo.new(0.16)

-- 효과마다 새 인스턴스를 만들지 않고 하나씩 돌려 쓴다.
local burstHost, burstEmitter
local impactHost, impactLight, impactTween
local SOUND_POOL_SIZE = 4
local soundPool = {}
local soundCursor = 0

local function makeEffectHost(name)
    local host = Instance.new("Part")
    host.Name = name
    host.Size = Vector3.new(0.2, 0.2, 0.2)
    host.Anchored = true
    host.Transparency = 1
    host.CanCollide = false
    host.CanTouch = false
    host.CanQuery = false
    host.Parent = workspace
    return host
end

local function cancelSwingTweens()
    if swingTween then swingTween:Cancel() end
    if resetTween then resetTween:Cancel() end
end

-- 공격력에 따른 곡괭이 머리 색/재질
local HEAD_TIERS = {
    {Power = 1, Color = Color3.fromRGB(167, 184, 199), Material = Enum.Material.Metal},
    {Power = 3, Color = Color3.fromRGB(226, 140, 82),  Material = Enum.Material.Metal},
    {Power = 5, Color = Color3.fromRGB(255, 205, 80),  Material = Enum.Material.Metal},
    {Power = 8, Color = Color3.fromRGB(110, 230, 255), Material = Enum.Material.Metal},
}

local function oreColor(oreId)
    local ore = Config.oreById(oreId)
    return ore and ore.Color or Color3.fromRGB(210, 232, 255)
end

local function applyPowerVisual(power, skinId)
    power = tonumber(power) or 1
    local tier = HEAD_TIERS[1]
    for _, t in ipairs(HEAD_TIERS) do
        if power >= t.Power then
            tier = t
        end
    end
    -- 외형 패스로 고른 외형이 있으면 강화 단계 색 대신 외형 색을 쓴다. 기본 외형은 강화 단계 색을 유지한다.
    local skin = Config.pickaxeSkinById(skinId)
    local headColor = tier.Color
    if skin and skin.Id ~= Config.DEFAULT_PICKAXE_SKIN then
        headColor = skin.Color
    end
    for _, p in ipairs(headParts) do
        if p and p.Parent then
            p.Color = headColor
            p.Material = tier.Material
        end
    end
end

local function weldPart(handle, name, size, offset, color, material, shape)
    local part = Instance.new(shape or "Part")
    part.Name = name
    part.Size = size
    part.Color = color
    part.Material = material
    part.CanCollide = false
    part.CanTouch = false
    part.CanQuery = false
    part.Massless = true
    part.Anchored = false
    part.CFrame = handle.CFrame * offset
    part.Parent = tool

    local weld = Instance.new("WeldConstraint")
    weld.Part0 = handle
    weld.Part1 = part
    weld.Parent = part
    return part
end

local function buildPickaxe()
    if visualsMade then return end
    local handle = tool:FindFirstChild("Handle")
    if not handle then return end
    visualsMade = true

    handle.Color = Color3.fromRGB(116, 72, 39)
    handle.Material = Enum.Material.Wood
    handle.Size = Vector3.new(0.32, 3.1, 0.32)

    local steel = Color3.fromRGB(167, 184, 199)
    local darkSteel = Color3.fromRGB(83, 101, 119)
    local head = weldPart(handle, "PickaxeHead", Vector3.new(2.15, 0.38, 0.48),
        CFrame.new(0, 1.35, 0), steel, Enum.Material.Metal)
    local leftBeak = weldPart(handle, "LeftBeak", Vector3.new(0.62, 0.32, 0.42),
        CFrame.new(-1.28, 1.35, 0) * CFrame.Angles(0, 0, math.rad(-18)),
        darkSteel, Enum.Material.Metal, "WedgePart")
    local rightBeak = weldPart(handle, "RightBeak", Vector3.new(0.62, 0.32, 0.42),
        CFrame.new(1.28, 1.35, 0) * CFrame.Angles(0, 0, math.rad(18)),
        darkSteel, Enum.Material.Metal, "WedgePart")
    weldPart(handle, "PowerCore", Vector3.new(0.42, 0.42, 0.56),
        CFrame.new(0, 1.35, 0), Color3.fromRGB(120, 225, 255), Enum.Material.Neon)
    weldPart(handle, "GripBand", Vector3.new(0.38, 0.18, 0.38),
        CFrame.new(0, -0.92, 0), Color3.fromRGB(65, 47, 36), Enum.Material.Metal)

    headParts = {head, leftBeak, rightBeak}
    applyPowerVisual(tool:GetAttribute("Power"), tool:GetAttribute("Skin"))
    tool:GetAttributeChangedSignal("Power"):Connect(function()
        applyPowerVisual(tool:GetAttribute("Power"), tool:GetAttribute("Skin"))
    end)
    tool:GetAttributeChangedSignal("Skin"):Connect(function()
        applyPowerVisual(tool:GetAttribute("Power"), tool:GetAttribute("Skin"))
    end)
end

-- 소리는 4개를 돌려 쓰고, 위치만 맞춰 재생한다.
local function playSound(position, soundId, volume, pitch)
    if soundMuted() then return end
    soundCursor = soundCursor % SOUND_POOL_SIZE + 1
    local entry = soundPool[soundCursor]
    if not entry or not entry.Host.Parent then
        local host = makeEffectHost("LocalSoundHost")
        local s = Instance.new("Sound")
        s.Parent = host
        entry = { Host = host, Sound = s }
        soundPool[soundCursor] = entry
    end
    entry.Host.CFrame = CFrame.new(position)
    local s = entry.Sound
    s.SoundId = soundId
    s.Volume = volume or 0.5
    s.PlaybackSpeed = pitch or 1
    s:Play()
end

-- 파티클 방출기 하나를 옮겨 가며 쓴다. 이미 나온 파티클은 그 자리에 남는다.
local function makeBurst(position, color, count, lifetime, speed, sizeStart, sizeEnd, rare)
    if not burstEmitter or not burstHost.Parent then
        burstHost = makeEffectHost("LocalBurstHost")
        local attachment = Instance.new("Attachment")
        attachment.Parent = burstHost
        burstEmitter = Instance.new("ParticleEmitter")
        burstEmitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        burstEmitter.Rate = 0
        burstEmitter.LightEmission = 0.45
        burstEmitter.Parent = attachment
    end
    burstHost.CFrame = CFrame.new(position)
    local particles = burstEmitter
    particles.Color = ColorSequence.new(color)
    particles.Lifetime = NumberRange.new(lifetime * 0.75, lifetime)
    particles.Speed = NumberRange.new(speed * (rare and 0.4 or 0.65), speed)
    particles.SpreadAngle = Vector2.new(180, 180)
    particles.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, sizeStart),
        NumberSequenceKeypoint.new(1, sizeEnd)
    })
    particles.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, rare and 0 or 0.08),
        NumberSequenceKeypoint.new(0.65, rare and 0.18 or 0.45),
        NumberSequenceKeypoint.new(1, 1)
    })
    particles:Emit(count)
end

-- 타격 조명도 하나를 옮겨 가며 밝기만 다시 올린다.
local function flashImpactLight(position, color)
    if not impactLight or not impactHost.Parent then
        impactHost = makeEffectHost("LocalImpactLight")
        impactLight = Instance.new("PointLight")
        impactLight.Range = 8
        impactLight.Parent = impactHost
    end
    if impactTween then impactTween:Cancel() end
    impactHost.CFrame = CFrame.new(position)
    impactLight.Color = color
    impactLight.Range = 8 * graphicsLightScale()
    impactLight.Brightness = 1.4 * graphicsLightScale()
    impactTween = TweenService:Create(impactLight, IMPACT_LIGHT_INFO, {Brightness = 0})
    impactTween:Play()
end

-- 타격 소리·파편·조명은 클라이언트가 먼저 내지 않고, 서버가 채굴을 확정했을 때(MineResult)만 그 위치에 재생한다.
local function impactAt(oreId, position)
    if typeof(position) ~= "Vector3" or not isLocalEffectInRange(position) then return end
    playSound(position, "rbxasset://sounds/snap.mp3", 0.4, 0.85 + math.random() * 0.25)
    if effectsReduced() then return end
    local color = oreColor(oreId)
    makeBurst(position, color, math.max(3, math.floor(9 * graphicsParticleScale() + 0.5)), 0.28, 6, 0.22, 0.04)
    flashImpactLight(position, color)
end

mineResult.OnClientEvent:Connect(function(oreId, position)
    impactAt(oreId, position)
end)

-- 광물 파괴 연출은 고정 크기의 슬롯 풀에서 재사용한다.
-- 채굴 속도가 빨라도 동시에 보이는 효과를 유지하도록 8개 슬롯을 순환한다.
local BREAK_EFFECT_POOL_SIZE = 8
local BREAK_FLOAT_INFO = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local BREAK_FADE_INFO = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local BREAK_FLASH_COMMON_INFO = TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local BREAK_FLASH_RARE_INFO = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local BREAK_EFFECT_POOL = {}
local breakEffectCursor = 0

local function createBreakEffectSlot()
    local anchor = makeEffectHost("LocalOreBreakEffect")

    local gui = Instance.new("BillboardGui")
    gui.Name = "FloatText"
    gui.Size = UDim2.fromOffset(180, 36)
    gui.StudsOffset = Vector3.new(0, 3.4, 0)
    gui.LightInfluence = 0
    gui.Parent = anchor

    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Size = UDim2.fromScale(1, 1)
    label.Font = Enum.Font.SourceSansBold
    Config.applyKoreanFont(label)
    label.TextSize = 26
    label.TextStrokeTransparency = 0.2
    label.TextStrokeColor3 = Color3.fromRGB(10, 15, 22)
    label.Parent = gui

    -- 저사양/효과 감소 설정에서는 플래시 파트를 아예 만들지 않는다.
    return {
        Anchor = anchor,
        Gui = gui,
        Label = label,
        Sphere = nil,
        FloatMoveTween = nil,
        FloatFadeTween = nil,
        FlashTween = nil,
    }
end
local function acquireBreakEffectSlot(position)
    breakEffectCursor = breakEffectCursor % BREAK_EFFECT_POOL_SIZE + 1
    local slot = BREAK_EFFECT_POOL[breakEffectCursor]
    if not slot then
        slot = createBreakEffectSlot()
        BREAK_EFFECT_POOL[breakEffectCursor] = slot
    end

    -- 슬롯이 재사용될 때 이전 트윈이 새 연출의 속성을 덮지 않게 먼저 취소한다.
    if slot.FloatMoveTween then slot.FloatMoveTween:Cancel() end
    if slot.FloatFadeTween then slot.FloatFadeTween:Cancel() end
    if slot.FlashTween then slot.FlashTween:Cancel() end

    slot.Anchor.CFrame = CFrame.new(position)
    slot.Gui.StudsOffset = Vector3.new(0, 3.4, 0)
    slot.Label.TextTransparency = 0
    slot.Label.TextStrokeTransparency = 0.2
    if slot.Sphere then
        slot.Sphere.CFrame = CFrame.new(position)
        slot.Sphere.Size = Vector3.new(1, 1, 1)
        slot.Sphere.Transparency = 1
    end
    return slot
end

local function showFloatText(slot, text, color)
    slot.Label.Text = text
    slot.Label.TextColor3 = color
    slot.FloatMoveTween = TweenService:Create(slot.Gui, BREAK_FLOAT_INFO, {
        StudsOffset = Vector3.new(0, 8.4, 0)
    })
    slot.FloatFadeTween = TweenService:Create(slot.Label, BREAK_FADE_INFO, {
        TextTransparency = 1,
        TextStrokeTransparency = 1
    })
    slot.FloatMoveTween:Play()
    slot.FloatFadeTween:Play()
end

local function showBreakFlash(slot, position, color, rare, comboBonus)
    if not slot.Sphere or not slot.Sphere.Parent then
        local sphere = Instance.new("Part")
        sphere.Name = "LocalOreBreakFlash"
        sphere.Shape = Enum.PartType.Ball
        sphere.Size = Vector3.new(1, 1, 1)
        sphere.Anchored = true
        sphere.Material = Enum.Material.Neon
        sphere.Transparency = 1
        sphere.CanCollide = false
        sphere.CanTouch = false
        sphere.CanQuery = false
        sphere.Parent = workspace
        slot.Sphere = sphere
    end
    local sphere = slot.Sphere
    sphere.CFrame = CFrame.new(position)
    sphere.Color = color
    sphere.Transparency = rare and 0.12 or 0.22

    local flashSize = (rare and 10 or 7) + comboBonus * 3
    slot.FlashTween = TweenService:Create(
        sphere,
        rare and BREAK_FLASH_RARE_INFO or BREAK_FLASH_COMMON_INFO,
        {Size = Vector3.new(flashSize, flashSize, flashSize), Transparency = 1}
    )
    slot.FlashTween:Play()
end

local function breakEffect(oreId, position, count, combo)
    if typeof(position) ~= "Vector3" or not isLocalEffectInRange(position) then return end
    count = math.max(1, math.floor(tonumber(count) or 1))
    combo = math.max(1, math.floor(tonumber(combo) or 1))

    local color = oreColor(oreId)
    local ore = Config.oreById(oreId)
    local rare = ore and (Config.isRareOre(ore) or ore.Id == Config.BOSS_ORE.Id)
    local comboBonus = math.clamp(combo - 1, 0, 4)
    local slot = acquireBreakEffectSlot(position)

    playSound(position, "rbxasset://sounds/electronicpingshort.wav", rare and 0.7 or 0.55, oreId == "Crystal" and 0.7 or (rare and 0.6 or 0.9) + comboBonus * 0.05)
    local oreName = ore and Config.textFor(ore, "Name", Config.normalizeLanguage(player:GetAttribute("Language"))) or oreId
    showFloatText(slot, ("+%d %s"):format(count, oreName), color)

    if not effectsReduced() then
        local burstCount = rare and 40 or (oreId == "Crystal" and 34 or 24)
        burstCount += comboBonus * 10
        local particleScale = graphicsParticleScale()
        burstCount = math.max(particleScale < 0.5 and 3 or 6, math.floor(burstCount * particleScale + 0.5))
        burstCount = math.min(burstCount, MAX_BREAK_BURST_PARTICLES)
        makeBurst(position, color, burstCount, rare and 1.15 or 0.7, rare and 12 or 13, rare and 0.7 or 0.42, 0.03, rare)
        showBreakFlash(slot, position, color, rare, comboBonus)
    end
end

oreBroken.OnClientEvent:Connect(breakEffect)

-- 기본 휘두름 길이(0.10 + 0.14초)는 기본 채굴 간격 0.30초에 맞춘 값이다.
local BASE_SWING_OUT = 0.10
local BASE_SWING_RESET = 0.14
-- 서버 채굴 간격에 이 여유를 더해, 서버가 거절할 휘두름은 소리·타격 없이 기다린다.
local HIT_SYNC_MARGIN = 0.03
local swingLockId = 0

-- 채굴 간격이 짧아진 만큼 휘두름 동작도 같은 비율로 줄인다.
-- 기본 0.30초(동작 0.10 + 0.14초)에서 최소 0.15초(동작 0.05 + 0.07초)까지 짧아진다.
local function swingTimes(cooldown)
    local scale = math.clamp(cooldown / Config.mineCooldown(0), 0.4, 1)
    return BASE_SWING_OUT * scale, BASE_SWING_RESET * scale
end

local function swing(outTime, resetTime, lockTime)
    if busy then return end
    busy = true
    swingLockId += 1
    local lockId = swingLockId
    cancelSwingTweens()
    swingTween = TweenService:Create(
        tool,
        TweenInfo.new(outTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        {Grip = originalGrip * CFrame.Angles(math.rad(-38), 0, math.rad(22))}
    )
    resetTween = TweenService:Create(
        tool,
        TweenInfo.new(resetTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        {Grip = originalGrip}
    )
    swingTween:Play()
    swingTween.Completed:Once(function()
        resetTween:Play()
    end)
    -- 휘두름 동작이 끝난 뒤 잠금을 푼다. 광물을 칠 때는 서버 채굴 간격만큼 기다린다.
    task.delay(lockTime or (outTime + resetTime), function()
        if swingLockId == lockId then busy = false end
    end)
end

tool.Equipped:Connect(function(currentMouse)
    mouse = currentMouse
    tool.Grip = originalGrip
    buildPickaxe()
end)

-- 광물 탐색 캐시: 매 휘두름마다 workspace 전체를 훑지 않는다.
-- 처음 한 번만 훑어 캐시를 만들고, 그 뒤에는 서버가 광물을 만들고 없애면 오는 추가·삭제 신호로 목록을 갱신한다.
local oreCache = {}
local oreIndex = {}
local oreCacheReady = false
local oreCacheStale = false
-- 휘두를 때마다 새 RaycastParams와 제외 목록을 만들지 않고 재사용한다.
local miningRaycastParams = RaycastParams.new()
local miningRaycastIgnored = {}

local function isOreBlock(inst)
    return inst:IsA("BasePart") and inst:GetAttribute("OreId") ~= nil
end

local function cacheOre(inst)
    if oreIndex[inst] or not isOreBlock(inst) then return end
    oreCache[#oreCache + 1] = inst
    oreIndex[inst] = #oreCache
end

local function dropOre(inst)
    if oreIndex[inst] then
        oreIndex[inst] = nil
        oreCacheStale = true
    end
end

local function refreshOreCache()
    if not oreCacheReady then
        oreCacheReady = true
        for _, inst in ipairs(workspace:GetDescendants()) do
            cacheOre(inst)
        end
        return
    end
    if oreCacheStale then
        -- 같은 광물이 잠깐 빠졌다가 다시 들어오면 이전 항목은 색인과 달라져 중복으로 남지 않는다.
        local kept = {}
        for index, inst in ipairs(oreCache) do
            if oreIndex[inst] == index then
                if inst.Parent ~= nil and isOreBlock(inst) then
                    kept[#kept + 1] = inst
                    oreIndex[inst] = #kept
                else
                    oreIndex[inst] = nil
                end
            end
        end
        oreCache = kept
        oreCacheStale = false
    end
end

workspace.DescendantAdded:Connect(function(inst)
    if oreCacheReady then cacheOre(inst) end
end)
workspace.DescendantRemoving:Connect(function(inst)
    if oreCacheReady then dropOre(inst) end
end)

-- 곡괭이를 휘두를 때 사거리 안에서 가장 가까운 광물을 고른다.
-- 마우스로 광물을 정확히 클릭하지 않아도 되고, 사거리 밖 광물에는 소리와 타격이 나지 않는다.
local function findSwingTarget()
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil end
    local reach = tonumber(player:GetAttribute("MiningReach")) or Config.MAX_MINE_DISTANCE
    local origin = hrp.Position
    local look = hrp.CFrame and hrp.CFrame.LookVector
    local maxReach = reach + 0.5
    local maxReachSquared = maxReach * maxReach
    local best, bestScore = nil, nil
    refreshOreCache()
    for index, inst in ipairs(oreCache) do
        if inst.Parent == nil then
            if oreIndex[inst] == index then
                oreIndex[inst] = nil
                oreCacheStale = true
            end
        else
            local offset = inst.Position - origin
            local distSquared = offset.X * offset.X + offset.Y * offset.Y + offset.Z * offset.Z
            if distSquared > 0 and distSquared <= maxReachSquared then
                -- 사거리 밖 광물은 제곱근 계산을 생략하고, 후보만 기존 거리 점수를 계산한다.
                local dist = math.sqrt(distSquared)
                local dot = 1
                if look then
                    dot = (offset.X * look.X + offset.Y * look.Y + offset.Z * look.Z) / dist
                end
                local inFront = dot >= 0.15 or dist <= 5
                if inFront then
                    local score = dist - dot * 2
                    if not bestScore or score < bestScore then
                        -- 삭제 신호를 놓친 광물은 후보에서 건너뛰고 다음 휘두름 때 캐시에서도 지운다.
                        if isOreBlock(inst) then
                            best, bestScore = inst, score
                        elseif oreIndex[inst] == index then
                            oreIndex[inst] = nil
                            oreCacheStale = true
                        end
                    end
                end
            end
        end
    end
    if best then
        -- 벽이나 다른 구조물 뒤에 있는 광물은 서버가 거부하므로 클라이언트도 소리를 내지 않는다.
        local params = miningRaycastParams
        table.clear(miningRaycastIgnored)
        params.FilterType = Enum.RaycastFilterType.Exclude
        local ignored = miningRaycastIgnored
        if char then ignored[#ignored + 1] = char end
        -- 서버 시야 판정과 같게, 다른 플레이어 캐릭터는 광물을 가리지 않는다.
        for _, other in ipairs(Players:GetPlayers()) do
            if other ~= player and other.Character then
                ignored[#ignored + 1] = other.Character
            end
        end
        for _, inst in ipairs(oreCache) do
            if inst ~= best and inst.Parent ~= nil then
                ignored[#ignored + 1] = inst
            end
        end
        params.FilterDescendantsInstances = ignored
        params.IgnoreWater = true
        local hit = workspace:Raycast(origin, best.Position - origin, params)
        if hit and hit.Instance ~= best then return nil end
    end
    return best
end

local function miningCooldown()
    local cooldown = tonumber(player:GetAttribute("MiningCooldown")) or Config.mineCooldown(0)
    return math.max(Config.MINE_COOLDOWN_MIN, cooldown)
end

tool.Activated:Connect(function()
    if busy then return end
    local cooldown = miningCooldown()
    local outTime, resetTime = swingTimes(cooldown)
    local target = findSwingTarget()
    if target then
        -- 서버 채굴 간격보다 빠른 다음 휘두름은 소리만 나고 데미지가 없는 일이 없게 잠근다.
        -- 동작이 끝날 시간이 남으면 그만큼도 기다린 뒤 잠금을 푼다.
        -- 타격 효과는 요청을 보낸 뒤 서버가 성공을 확정했을 때(MineResult) 재생한다.
        swing(outTime, resetTime, math.max(outTime + resetTime, cooldown + HIT_SYNC_MARGIN))
        remote:FireServer(target)
    else
        swing(outTime, resetTime)
    end
end)

-- Tool/Script가 제거될 때 workspace에 남은 재사용 효과 파트도 함께 정리한다.
local function destroyEffectPools()
    if impactTween then impactTween:Cancel() end

    if burstHost and burstHost.Parent then burstHost:Destroy() end
    burstHost = nil
    burstEmitter = nil

    if impactHost and impactHost.Parent then impactHost:Destroy() end
    impactHost = nil
    impactLight = nil
    impactTween = nil

    for _, entry in ipairs(soundPool) do
        if entry and entry.Host and entry.Host.Parent then
            entry.Host:Destroy()
        end
    end
    table.clear(soundPool)

    for _, slot in ipairs(BREAK_EFFECT_POOL) do
        if slot.FloatMoveTween then slot.FloatMoveTween:Cancel() end
        if slot.FloatFadeTween then slot.FloatFadeTween:Cancel() end
        if slot.FlashTween then slot.FlashTween:Cancel() end
        if slot.Anchor and slot.Anchor.Parent then slot.Anchor:Destroy() end
        if slot.Sphere and slot.Sphere.Parent then slot.Sphere:Destroy() end
    end
    table.clear(BREAK_EFFECT_POOL)
    table.clear(oreCache)
    table.clear(oreIndex)
    table.clear(miningRaycastIgnored)
    oreCacheReady = false
    oreCacheStale = false
end

script.Destroying:Connect(destroyEffectPools)

tool.Unequipped:Connect(function()
    mouse = nil
    cancelSwingTweens()
    swingLockId += 1
    busy = false
    tool.Grip = originalGrip
end)

-- 광물에는 E 키 프롬프트를 두지 않는다. 채굴은 곡괭이 휘두름으로만 한다.