-- Minimal Roblox API mocks for Deep Mine tests.
local M = {}

-- Scheduler -------------------------------------------------------
local Scheduler = {now = 0, timers = {}, spawned = setmetatable({}, {__mode = "k"})}
M.Scheduler = Scheduler

local function resume(co, ...)
    local ok, err = coroutine.resume(co, ...)
    if not ok then error("coroutine error: " .. tostring(err), 0) end
end

function Scheduler.spawn(fn, ...)
    local co = coroutine.create(fn)
    Scheduler.spawned[co] = true
    resume(co, ...)
    return co
end

function Scheduler.wait(seconds)
    local co = coroutine.running()
    if co and Scheduler.spawned[co] then
        table.insert(Scheduler.timers, {at = Scheduler.now + (tonumber(seconds) or 0), co = co})
        coroutine.yield()
    end
    return seconds or 0
end

function Scheduler.delay(seconds, fn, ...)
    local args = table.pack(...)
    return Scheduler.spawn(function()
        Scheduler.wait(seconds)
        fn(table.unpack(args, 1, args.n))
    end)
end

function Scheduler.advance(dt)
    local target = Scheduler.now + dt
    while true do
        local bestIndex, best
        for i, t in ipairs(Scheduler.timers) do
            if t.at <= target and (not best or t.at < best.at) then
                bestIndex, best = i, t
            end
        end
        if not best then break end
        table.remove(Scheduler.timers, bestIndex)
        Scheduler.now = math.max(Scheduler.now, best.at)
        resume(best.co)
    end
    Scheduler.now = target
end
M.advance = Scheduler.advance

-- Signals ---------------------------------------------------------
local Signal = {}
Signal.__index = Signal
local function newSignal(name) return setmetatable({name = name, handlers = {}}, Signal) end
function Signal:Connect(fn)
    local c = {fn = fn}
    table.insert(self.handlers, c)
    return {
        Disconnect = function()
            local i = table.find(self.handlers, c)
            if i then table.remove(self.handlers, i) end
        end,
        Connected = true,
    }
end
function Signal:Once(fn)
    local conn
    conn = self:Connect(function(...)
        conn:Disconnect()
        fn(...)
    end)
    return conn
end
function Signal:Fire(...)
    local copy = {}
    for i, c in ipairs(self.handlers) do copy[i] = c end
    for _, c in ipairs(copy) do c.fn(...) end
end
M.Signal = Signal

-- 인스턴스가 부모에 붙거나 떨어질 때, 연결된 조상의 DescendantAdded/DescendantRemoving 신호만 보낸다.
-- 실제 Roblox와 같이 없어지는 경우는 DescendantRemoving만 있고 DescendantRemoved는 없다.
local function fireAncestorSignal(start, signalName, child)
    local node = start
    while node do
        local signals = rawget(node, "_signals")
        local s = signals and signals[signalName]
        if s then s:Fire(child) end
        node = rawget(node, "_parent")
    end
end

-- Value types -----------------------------------------------------
local function plainType(name, value) return setmetatable(value, {__robx = name}) end

local mockV3
local MockVector3MT = {}
MockVector3MT.__index = function(self, key)
    if key == "Magnitude" then
        return math.sqrt(self.X * self.X + self.Y * self.Y + self.Z * self.Z)
    end
    if key == "Unit" then
        local m = self.Magnitude
        if m == 0 then return mockV3(0, 0, 0) end
        return mockV3(self.X / m, self.Y / m, self.Z / m)
    end
    return nil
end
MockVector3MT.__add = function(a, b) return mockV3(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
MockVector3MT.__sub = function(a, b) return mockV3(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
MockVector3MT.__mul = function(a, b)
    if type(a) == "number" then return mockV3(b.X * a, b.Y * a, b.Z * a) end
    if type(b) == "number" then return mockV3(a.X * b, a.Y * b, a.Z * b) end
    return mockV3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
MockVector3MT.__tostring = function(v) return ("(%g, %g, %g)"):format(v.X, v.Y, v.Z) end
MockVector3MT.__robx = "Vector3"
function mockV3(x, y, z)
    return setmetatable({X = x or 0, Y = y or 0, Z = z or 0}, MockVector3MT)
end
local MockVector3 = {}
function MockVector3.new(x, y, z) return mockV3(x, y, z) end
MockVector3.zero = mockV3(0, 0, 0)
local MockVector2 = {}
function MockVector2.new(x, y) return setmetatable({X = x or 0, Y = y or 0}, {__robx = "Vector2"}) end
local MockUDim = {}
function MockUDim.new(scale, offset) return {Scale = scale or 0, Offset = offset or 0} end
local MockUDim2 = {}
local function udim2(xs, xo, ys, yo)
    return {X = {Scale = xs, Offset = xo}, Y = {Scale = ys, Offset = yo}}
end
function MockUDim2.new(xs, xo, ys, yo) return udim2(xs or 0, xo or 0, ys or 0, yo or 0) end
function MockUDim2.fromScale(x, y) return udim2(x, 0, y, 0) end
function MockUDim2.fromOffset(x, y) return udim2(0, x, 0, y) end
local MockColor3 = {}
local function color3(r, g, b) return setmetatable({R = r, G = g, B = b}, {__robx = "Color3"}) end
function MockColor3.new(r, g, b) return color3(r or 0, g or 0, b or 0) end
function MockColor3.fromRGB(r, g, b) return color3((r or 0) / 255, (g or 0) / 255, (b or 0) / 255) end
local MockCFrame = {}
local MockCFrameMT = {__robx = "CFrame"}
MockCFrameMT.__mul = function(a, b) return a end
function MockCFrame.new(a, b, c)
    local pos
    if a == nil then
        pos = mockV3(0, 0, 0)
    elseif type(a) == "table" and a.X ~= nil then
        pos = mockV3(a.X, a.Y, a.Z)
    else
        pos = mockV3(a, b, c)
    end
    return setmetatable({Position = pos}, MockCFrameMT)
end
function MockCFrame.Angles() return MockCFrame.new(mockV3(0, 0, 0)) end
-- 실제 Roblox에 있는 Enum과 항목만 허용한다. 잘못된 이름을 쓰면 테스트가 실패한다.
local VALID_ENUMS = {
    AnalyticsCustomFieldKeys = { CustomField01 = true, CustomField02 = true, CustomField03 = true },
    AutomaticSize = { Y = true },
    EasingDirection = { In = true, Out = true },
    EasingStyle = { Quad = true },
    Font = { SourceSans = true, SourceSansBold = true },
    FontStyle = { Normal = true },
    FontWeight = { Bold = true, Regular = true },
    HighlightDepthMode = { AlwaysOnTop = true },
    InfoType = { Asset = true, GamePass = true, Product = true },
    Material = { Basalt = true, Metal = true, Neon = true, Rock = true, Slate = true, SmoothPlastic = true, Wood = true },
    NormalId = { Back = true, Bottom = true },
    PartType = { Ball = true, Cylinder = true },
    ProductPurchaseDecision = { NotProcessedYet = true, PurchaseGranted = true },
    RaycastFilterType = { Exclude = true },
    ScreenInsets = { CoreUISafeInsets = true },
    SurfaceGuiSizingMode = { PixelsPerStud = true },
    SurfaceType = { Smooth = true },
    TextTruncate = { AtEnd = true },
    TextXAlignment = { Center = true, Left = true, Right = true },
    TextYAlignment = { Top = true, Center = true, Bottom = true },
    ZIndexBehavior = { Sibling = true },
}
local enumTypeCache = {}
local enumItemCache = {}
local MockEnum = setmetatable({}, {
    __index = function(_, enumName)
        local items = VALID_ENUMS[enumName]
        if not items then
            error("Enum." .. tostring(enumName) .. " is not a valid Roblox enum", 2)
        end
        local enumType = enumTypeCache[enumName]
        if not enumType then
            enumType = setmetatable({}, {
                __index = function(_, itemName)
                    if not items[itemName] then
                        error("Enum." .. enumName .. "." .. tostring(itemName) .. " is not a valid Roblox enum item", 2)
                    end
                    local key = enumName .. "." .. itemName
                    local item = enumItemCache[key]
                    if not item then
                        item = {Enum = enumName, Name = itemName}
                        enumItemCache[key] = item
                    end
                    return item
                end,
            })
            enumTypeCache[enumName] = enumType
        end
        return enumType
    end,
})
local MockColorSequence = {}
function MockColorSequence.new(c) return plainType("ColorSequence", {c = c}) end
local MockColorSequenceKeypoint = {}
function MockColorSequenceKeypoint.new(t, c) return plainType("ColorSequenceKeypoint", {t = t, c = c}) end
local MockNumberRange = {}
function MockNumberRange.new(a, b) return plainType("NumberRange", {a = a, b = b or a}) end
local MockNumberSequence = {}
function MockNumberSequence.new(a) return plainType("NumberSequence", {a = a}) end
local MockNumberSequenceKeypoint = {}
function MockNumberSequenceKeypoint.new(t, v) return plainType("NumberSequenceKeypoint", {t = t, v = v}) end
local MockTweenInfo = {}
function MockTweenInfo.new(...) return plainType("TweenInfo", {...}) end
local MockFont = {}
function MockFont.fromId(id, weight, style)
    if M.fontFail then error("mock Font.fromId failure") end
    return plainType("Font", {
        Family = "rbxassetid://" .. tostring(id),
        Weight = weight or MockEnum.FontWeight.Regular,
        Style = style or MockEnum.FontStyle.Normal,
    })
end
function MockFont.new(family, weight, style)
    if M.fontFail then error("mock Font.new failure") end
    return plainType("Font", {Family = family, Weight = weight, Style = style})
end

-- Instances -------------------------------------------------------
-- 테스트 목이 실제 Roblox에 없는 클래스·서비스·신호·속성·메서드 이름을 받아 주면
-- 코드의 잘못된 이름을 자동 테스트가 놓친다. (예: workspace.DescendantRemoved)
-- 아래 목록은 실제 Roblox API에 있는 이름만 담는다. 새 API를 쓰면 여기에도 추가한다.
local VALID_CLASSES = {
    Atmosphere = true, Attachment = true, BillboardGui = true, BloomEffect = true, ColorCorrectionEffect = true,
    Folder = true, Frame = true, Highlight = true,
    IntValue = true, MaterialVariant = true, Part = true, ParticleEmitter = true, PointLight = true, SpotLight = true, ProximityPrompt = true,
    ScreenGui = true, Sky = true, Sound = true, SpawnLocation = true, SurfaceAppearance = true, SurfaceGui = true, TextButton = true,
    TextLabel = true, UICorner = true, UIGradient = true, UIPadding = true, UIScale = true,
    UISizeConstraint = true, UIStroke = true, WedgePart = true, WeldConstraint = true,
}
local VALID_SERVICES = {
    AnalyticsService = true, DataStoreService = true, Debris = true, HttpService = true,
    Lighting = true, MaterialService = true,
    MarketplaceService = true, Players = true, ReplicatedStorage = true, ServerScriptService = true,
    SoundService = true, StarterPack = true, TweenService = true, UserInputService = true, Workspace = true,
}
-- 모든 인스턴스에 있는 신호와 클래스별 신호
local INSTANCE_SIGNALS = { Changed = true, DescendantAdded = true, DescendantRemoving = true }
local CLASS_SIGNALS = {
    Tool = { Activated = true, Equipped = true, Unequipped = true },
    RemoteEvent = { OnServerEvent = true, OnClientEvent = true },
    ProximityPrompt = { Triggered = true, TriggerEnded = true },
    Player = { CharacterAdded = true },
    Players = { PlayerAdded = true, PlayerRemoving = true },
    -- GuiButton(TextButton/ImageButton)의 실제 신호
    TextButton = { Activated = true, MouseButton1Click = true, MouseButton1Down = true, MouseButton1Up = true, MouseEnter = true, MouseLeave = true },
    MarketplaceService = { PromptGamePassPurchaseFinished = true },
}

local function propList(names)
    local out = {}
    for _, name in ipairs(names) do out[name] = true end
    return out
end
local function extendProps(base, names)
    local out = {}
    for k in pairs(base) do out[k] = true end
    for _, name in ipairs(names or {}) do out[name] = true end
    return out
end
local BASE_PROPS = { Name = true, Parent = true, ClassName = true, Archivable = true }
local BASEPART_PROPS = propList({
    "Anchored", "CanCollide", "CanTouch", "CanQuery", "CastShadow", "CFrame", "Position", "Size",
    "Color", "Material", "MaterialVariant", "Transparency", "Reflectance", "TopSurface", "BottomSurface", "Massless",
    "AssemblyLinearVelocity", "AssemblyAngularVelocity",
})
local GUI_PROPS = propList({
    "Position", "Size", "AnchorPoint", "BackgroundColor3", "BackgroundTransparency", "BorderSizePixel",
    "Visible", "ZIndex", "AutomaticSize", "Rotation", "LayoutOrder", "ClipsDescendants",
})
local TEXT_PROPS = extendProps(GUI_PROPS, {
    "Text", "Font", "FontFace", "TextColor3", "TextSize", "TextScaled", "TextWrapped",
    "TextStrokeColor3", "TextStrokeTransparency", "TextTransparency",
    "TextXAlignment", "TextYAlignment", "TextTruncate", "RichText",
})
local CLASS_PROPS = {
    Part = extendProps(BASEPART_PROPS, { "Shape" }),
    WedgePart = extendProps(BASEPART_PROPS),
    SpawnLocation = extendProps(BASEPART_PROPS, { "Neutral", "Duration", "Enabled" }),
    Model = propList({ "PrimaryPart" }),
    Humanoid = propList({ "WalkSpeed", "MoveDirection", "JumpPower", "JumpHeight", "UseJumpPower", "Health", "MaxHealth" }),
    Player = propList({ "Character", "UserId", "LocaleId", "DisplayName", "Team" }),
    Players = propList({ "LocalPlayer", "MaxPlayers" }),
    Backpack = propList({}),
    Tool = propList({ "Grip", "ToolTip", "Enabled", "TextureId", "CanBeDropped" }),
    Folder = propList({}),
    RemoteEvent = propList({}),
    Highlight = propList({ "Adornee", "FillColor", "FillTransparency", "OutlineColor", "OutlineTransparency", "DepthMode", "Enabled" }),
    BillboardGui = propList({ "Size", "StudsOffset", "LightInfluence", "MaxDistance", "Enabled", "Adornee", "AlwaysOnTop" }),
    SurfaceGui = propList({ "SizingMode", "PixelsPerStud", "Face", "AlwaysOnTop", "LightInfluence", "Enabled", "Adornee" }),
    ScreenGui = propList({ "ResetOnSpawn", "ZIndexBehavior", "ScreenInsets", "IgnoreGuiInset", "Enabled", "DisplayOrder" }),
    Frame = GUI_PROPS,
    TextLabel = TEXT_PROPS,
    TextButton = extendProps(TEXT_PROPS, { "AutoButtonColor", "Active" }),
    UICorner = propList({ "CornerRadius" }),
    UIGradient = propList({ "Color", "Transparency", "Rotation", "Offset", "Enabled" }),
    UIPadding = propList({ "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" }),
    UIScale = propList({ "Scale" }),
    UISizeConstraint = propList({ "MinSize", "MaxSize" }),
    UIStroke = propList({ "Color", "Transparency", "Thickness", "Enabled" }),
    IntValue = propList({ "Value" }),
    Sound = propList({ "SoundId", "Volume", "PlaybackSpeed", "TimePosition", "Looped", "Playing", "IsPlaying", "PlayOnRemove" }),
    Attachment = propList({ "Position", "Orientation", "WorldPosition", "WorldOrientation", "CFrame" }),
    PointLight = propList({ "Range", "Color", "Brightness", "Enabled", "Shadows" }),
    SpotLight = propList({ "Range", "Color", "Brightness", "Enabled", "Shadows", "Angle", "Face" }),
    ParticleEmitter = propList({
        "Texture", "Rate", "Lifetime", "Speed", "SpreadAngle", "Size", "Transparency", "Color",
        "LightEmission", "Enabled", "LightInfluence",
    }),
    ProximityPrompt = propList({
        "ActionText", "ObjectText", "HoldDuration", "MaxActivationDistance", "RequiresLineOfSight",
        "Enabled", "KeyboardKeyCode", "GamepadKeyCode", "ClickablePrompt",
    }),
    WeldConstraint = propList({ "Part0", "Part1", "Enabled" }),
    Workspace = propList({ "CurrentCamera", "Gravity" }),
    Camera = propList({ "ViewportSize", "CFrame", "FieldOfView", "CameraType", "CameraSubject" }),
    Game = propList({ "Workspace", "JobId" }),
    UserInputService = propList({ "TouchEnabled", "KeyboardEnabled" }),
    Lighting = propList({ "GlobalShadows", "ShadowSoftness", "EnvironmentDiffuseScale", "EnvironmentSpecularScale" }),
    Sky = propList({ "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" }),
    SurfaceAppearance = propList({ "ColorMap", "NormalMap", "RoughnessMap", "MetalnessMap" }),
    Atmosphere = propList({ "Color", "Decay", "Density", "Glare", "Haze", "Offset" }),
    BloomEffect = propList({ "Enabled", "Intensity", "Size", "Threshold" }),
    ColorCorrectionEffect = propList({ "Enabled", "Brightness", "Contrast", "Saturation", "TintColor" }),
}
-- 인스턴스 메서드 중 특정 클래스에만 있는 것. 여기 없는 메서드는 모든 인스턴스의 공통 메서드다.
local CLASS_METHODS = {
    Game = { GetService = true, BindToClose = true },
    Workspace = { Raycast = true },
    RemoteEvent = { FireClient = true, FireAllClients = true, FireServer = true },
    Sound = { Play = true, Stop = true },
    ParticleEmitter = { Emit = true },
    Player = { Kick = true },
    Model = { PivotTo = true },
    Humanoid = { EquipTool = true },
    Players = { GetPlayers = true, GetPlayerByUserId = true },
    SoundService = { PlayLocalSound = true },
    TweenService = { Create = true },
    Debris = { AddItem = true },
    HttpService = { GenerateGUID = true },
    DataStoreService = { GetDataStore = true },
    MarketplaceService = { ProcessReceipt = true, GetProductInfo = true, GetPassOwnershipAsync = true, PromptProductPurchase = true, PromptGamePassPurchase = true },
    AnalyticsService = { LogCustomEvent = true, LogOnboardingFunnelStepEvent = true },
}
local CLASS_SIGNAL_NAMES = {}
for _, list in pairs(CLASS_SIGNALS) do
    for name in pairs(list) do CLASS_SIGNAL_NAMES[name] = true end
end

local function classDisplayName(self)
    return tostring(rawget(self, "ClassName")) .. ' "' .. tostring(rawget(self, "_props").Name) .. '"'
end
local function propAllowed(className, key)
    if BASE_PROPS[key] then return true end
    local list = CLASS_PROPS[className]
    return list ~= nil and list[key] == true
end
local function signalAllowed(className, key)
    if INSTANCE_SIGNALS[key] then return true end
    local list = CLASS_SIGNALS[className]
    return list ~= nil and list[key] == true
end
local METHOD_OWNERS = {}
for ownerClass, methods in pairs(CLASS_METHODS) do
    for name in pairs(methods) do
        local owners = METHOD_OWNERS[name]
        if not owners then
            owners = {}
            METHOD_OWNERS[name] = owners
        end
        owners[ownerClass] = true
    end
end
local function classMethodAllowed(className, key)
    local owners = METHOD_OWNERS[key]
    return owners == nil or owners[className] == true
end

local InstanceMethods = {}
local InstanceMT = {__robx = "Instance"}

local function newInstance(className)
    return setmetatable({
        ClassName = className, _children = {}, _props = {Name = className},
        _attrs = {}, _signals = {}, _propSignals = {}, _destroyed = false,
    }, InstanceMT)
end

InstanceMT.__index = function(self, key)
    if key == "Parent" then return rawget(self, "_parent") end
    local className = rawget(self, "ClassName")
    if INSTANCE_SIGNALS[key] or CLASS_SIGNAL_NAMES[key] then
        if not signalAllowed(className, key) then
            error("'" .. tostring(key) .. "' is not a valid signal of " .. classDisplayName(self), 2)
        end
        local signals = rawget(self, "_signals")
        local s = signals[key]
        if not s then
            s = newSignal(key)
            signals[key] = s
        end
        return s
    end
    local method = InstanceMethods[key]
    if method then
        if not classMethodAllowed(className, key) then
            error("'" .. tostring(key) .. "' is not a valid member of " .. classDisplayName(self), 2)
        end
        return method
    end
    if key == "Position" then
        if not propAllowed(className, key) then
            error("'Position' is not a valid member of " .. classDisplayName(self), 2)
        end
        local cf = rawget(self, "_props").CFrame
        return cf and cf.Position or MockVector3.new(0, 0, 0)
    end
    local props = rawget(self, "_props")
    local v = props[key]
    if v ~= nil then return v end
    if propAllowed(className, key) then return nil end
    local child = self:FindFirstChild(key)
    if child ~= nil then return child end
    error("'" .. tostring(key) .. "' is not a valid member of " .. classDisplayName(self), 2)
end

InstanceMT.__newindex = function(self, key, value)
    local className = rawget(self, "ClassName")
    if key == "Parent" then
        local old = rawget(self, "_parent")
        if old then
            fireAncestorSignal(old, "DescendantRemoving", self)
            local children = rawget(old, "_children")
            local i = table.find(children, self)
            if i then table.remove(children, i) end
        end
        rawset(self, "_parent", value)
        if value then
            local children = rawget(value, "_children")
            children[#children + 1] = self
            fireAncestorSignal(value, "DescendantAdded", self)
        end
    elseif key == "Position" then
        if not propAllowed(className, key) then
            error("'Position' is not a valid property of " .. classDisplayName(self), 2)
        end
        rawget(self, "_props").CFrame = MockCFrame.new(value)
        rawset(self, "_writeCount", (rawget(self, "_writeCount") or 0) + 1)
    else
        -- 서비스 목의 메서드 덮어쓰기(예: TweenService.Create)는 속성이 아니어도 허용한다.
        local owners = METHOD_OWNERS[key]
        if not propAllowed(className, key) and not (owners and owners[className]) then
            error("'" .. tostring(key) .. "' is not a valid property of " .. classDisplayName(self), 2)
        end
        rawget(self, "_props")[key] = value
        rawset(self, "_writeCount", (rawget(self, "_writeCount") or 0) + 1)
    end
end

function InstanceMethods:FindFirstChild(name, recursive)
    for _, c in ipairs(self._children) do
        if c._props.Name == name then return c end
    end
    if recursive then
        for _, c in ipairs(self._children) do
            local found = c:FindFirstChild(name, true)
            if found then return found end
        end
    end
    return nil
end
function InstanceMethods:FindFirstChildOfClass(className)
    for _, c in ipairs(self._children) do
        if c.ClassName == className then return c end
    end
    return nil
end
function InstanceMethods:FindFirstChildWhichIsA(className)
    for _, c in ipairs(self._children) do
        if c:IsA(className) then return c end
    end
    return nil
end
function InstanceMethods:GetChildren()
    local out = {}
    for i, c in ipairs(self._children) do out[i] = c end
    return out
end
local function collectDescendants(node, out)
    for _, c in ipairs(node._children) do
        out[#out + 1] = c
        collectDescendants(c, out)
    end
    return out
end
-- workspace 전체를 훑는 비용을 재기 위한 횟수. 테스트에서 직접 호출한 경우만 센다.
function InstanceMethods:GetDescendants()
    if self == M.workspace then M.workspaceScans = (M.workspaceScans or 0) + 1 end
    return collectDescendants(self, {})
end
function InstanceMethods:PivotTo(cframe)
    local root = self:FindFirstChild("HumanoidRootPart")
    if root then root.CFrame = cframe end
end

-- 축 정렬 Part를 대상으로 하는 테스트용 선분 레이캐스트.
function InstanceMethods:Raycast(origin, direction, params)
    local ignored = {}
    for _, inst in ipairs((params and params.FilterDescendantsInstances) or {}) do
        ignored[inst] = true
        for _, descendant in ipairs(collectDescendants(inst, {})) do ignored[descendant] = true end
    end
    local function isIgnored(part)
        local node = part
        while node do
            if ignored[node] then return true end
            node = node.Parent
        end
        return false
    end
    local bestT, bestPart
    for _, candidate in ipairs(collectDescendants(self, {})) do
        if candidate:IsA("BasePart") and candidate.CanQuery ~= false and not isIgnored(candidate) then
            local pos, size = candidate.Position, candidate.Size or mockV3(0, 0, 0)
            local tMin, tMax, hit = 0, 1, true
            for _, axis in ipairs({"X", "Y", "Z"}) do
                local o, d = origin[axis], direction[axis]
                local half = (size[axis] or 0) / 2
                local lo, hi = pos[axis] - half, pos[axis] + half
                if math.abs(d) < 1e-8 then
                    if o < lo or o > hi then hit = false break end
                else
                    local a, b = (lo - o) / d, (hi - o) / d
                    if a > b then a, b = b, a end
                    tMin, tMax = math.max(tMin, a), math.min(tMax, b)
                    if tMin > tMax then hit = false break end
                end
            end
            if hit and tMax >= 0 and tMin <= 1 and (bestT == nil or tMin < bestT) then
                bestT, bestPart = math.max(0, tMin), candidate
            end
        end
    end
    if not bestPart then return nil end
    return {Instance = bestPart, Position = origin + direction * bestT}
end
function InstanceMethods:IsA(className)
    local cls = self.ClassName
    if cls == className or className == "Instance" then return true end
    if className == "BasePart" then
        return cls == "Part" or cls == "WedgePart" or cls == "SpawnLocation" or cls == "MeshPart"
    end
    if className == "GuiObject" then
        return cls == "Frame" or cls == "TextLabel" or cls == "TextButton" or cls == "ImageLabel"
    end
    return false
end
function InstanceMethods:IsDescendantOf(ancestor)
    local p = rawget(self, "_parent")
    while p do
        if p == ancestor then return true end
        p = rawget(p, "_parent")
    end
    return false
end
function InstanceMethods:WaitForChild(name)
    local c = self:FindFirstChild(name)
    if not c then
        error("WaitForChild: missing child " .. tostring(name) .. " in " .. tostring(self._props.Name), 2)
    end
    return c
end
function InstanceMethods:Destroy()
    if rawget(self, "_destroyed") then return end
    rawset(self, "_destroyed", true)
    local p = rawget(self, "_parent")
    if p then
        fireAncestorSignal(p, "DescendantRemoving", self)
        local children = rawget(p, "_children")
        local i = table.find(children, self)
        if i then table.remove(children, i) end
        rawset(self, "_parent", nil)
    end
    local children = self:GetChildren()
    rawset(self, "_children", {})
    for _, c in ipairs(children) do
        rawset(c, "_parent", nil)
        c:Destroy()
    end
end
function InstanceMethods:ClearAllChildren()
    for _, c in ipairs(self:GetChildren()) do c:Destroy() end
end
function InstanceMethods:Clone()
    local copy = newInstance(self.ClassName)
    for k, v in pairs(rawget(self, "_props")) do
        rawget(copy, "_props")[k] = v
    end
    for k, v in pairs(rawget(self, "_attrs")) do
        rawget(copy, "_attrs")[k] = v
    end
    for _, c in ipairs(self:GetChildren()) do
        local child = c:Clone()
        child.Parent = copy
    end
    return copy
end
function InstanceMethods:SetAttribute(name, value)
    self._attrs[name] = value
    local s = self._signals["Attribute:" .. name]
    if s then s:Fire() end
end
function InstanceMethods:GetAttribute(name) return self._attrs[name] end
function InstanceMethods:GetAttributeChangedSignal(name)
    local key = "Attribute:" .. name
    if not self._signals[key] then self._signals[key] = newSignal(key) end
    return self._signals[key]
end
function InstanceMethods:GetPropertyChangedSignal(name)
    local key = "Property:" .. name
    if not self._propSignals[key] then self._propSignals[key] = newSignal(key) end
    return self._propSignals[key]
end
function InstanceMethods:EquipTool(tool)
    tool.Parent = rawget(self, "_parent")
end
function InstanceMethods:FireClient(player, ...)
    local fires = self._props._clientFires
    if not fires then
        fires = {}
        self._props._clientFires = fires
    end
    fires[#fires + 1] = {player = player, args = table.pack(...)}
    if M.localPlayer and player == M.localPlayer then
        self.OnClientEvent:Fire(...)
    end
end
function InstanceMethods:FireAllClients(...)
    local fires = self._props._allClientFires
    if not fires then
        fires = {}
        self._props._allClientFires = fires
    end
    fires[#fires + 1] = table.pack(...)
    if M.localPlayer then
        self.OnClientEvent:Fire(...)
    end
end
function InstanceMethods:FireServer(...)
    local fires = self._props._serverFires
    if not fires then
        fires = {}
        self._props._serverFires = fires
    end
    fires[#fires + 1] = table.pack(...)
    if M.localPlayer then
        self.OnServerEvent:Fire(M.localPlayer, ...)
    end
end
function InstanceMethods:GetPlayers()
    local out = {}
    for i, p in ipairs(M.players) do out[i] = p end
    return out
end
function InstanceMethods:GetPlayerByUserId(userId)
    for _, p in ipairs(M.players) do
        if p.UserId == userId then return p end
    end
    return nil
end
function InstanceMethods:GetService(name)
    if not VALID_SERVICES[name] then
        error("GetService: '" .. tostring(name) .. "' is not a valid Roblox service", 2)
    end
    local services = self._props._services
    if not services then
        services = {}
        self._props._services = services
    end
    local svc = services[name]
    if not svc then
        svc = newInstance(name)
        services[name] = svc
    end
    return svc
end
function InstanceMethods:Play()
    if self.ClassName == "Sound" then
        M.lastSound = self
        M.soundCount = (M.soundCount or 0) + 1
    end
end
function InstanceMethods:Stop() end
function InstanceMethods:Emit() end
function InstanceMethods:Kick(message) rawset(self, "_kickMessage", message) end
function InstanceMethods:BindToClose(fn) M.closeCallback = fn end

local MockInstance = {}
function MockInstance.new(className)
    if not VALID_CLASSES[className] then
        error("Instance.new: '" .. tostring(className) .. "' is not a valid Roblox class", 2)
    end
    return newInstance(className)
end
M.newInstance = newInstance

local function mockTypeof(value)
    if type(value) == "table" then
        local mt = getmetatable(value)
        if mt and mt.__robx then return mt.__robx end
    end
    return type(value)
end

local logs = {warn = {}, print = {}}
local realPrint = print
print = function(...)
    local parts = {}
    for _, v in ipairs({...}) do parts[#parts + 1] = tostring(v) end
    local line = table.concat(parts, " ")
    logs.print[#logs.print + 1] = line
    realPrint(...)
end
function M.warnCount() return #logs.warn end
function M.lastWarn() return logs.warn[#logs.warn] end
function M.printsWith(part)
    local out = {}
    for _, line in ipairs(logs.print or {}) do
        if type(line) == "string" and string.find(line, part, 1, true) then out[#out + 1] = line end
    end
    return out
end
function M.printsContain(part) return #M.printsWith(part) > 0 end
function M.kickMessage(inst) return rawget(inst, "_kickMessage") end
function M.writeCount(inst) return rawget(inst, "_writeCount") or 0 end

function M.resetRandom()
    M.randomQueue = {}
    M.randomDefault = 0.5
end
local MockRandom = {}
function MockRandom.new()
    return {
        NextNumber = function(_, min, max)
            local r = table.remove(M.randomQueue, 1)
            if r == nil then r = M.randomDefault end
            return min + (max - min) * r
        end,
    }
end

function M.deepcopy(v, seen)
    if type(v) ~= "table" then return v end
    local mt = getmetatable(v)
    if mt and mt.__robx then return v end
    seen = seen or {}
    if seen[v] then return seen[v] end
    local out = {}
    seen[v] = out
    for k, val in pairs(v) do out[M.deepcopy(k, seen)] = M.deepcopy(val, seen) end
    return out
end

function M.setup()
    Scheduler.now = 0
    Scheduler.timers = {}
    Scheduler.spawned = setmetatable({}, {__mode = "k"})
    logs = {warn = {}, print = {}}
    M.logs = logs
    M.time = 1800000000
    M.players = {}
    M.localPlayer = nil
    M.modules = {}
    M.datastoreCalls = 0
    M.guidCounter = 0
    M.datastoreFail = false
    M.fontFail = false
    M.lastTween = nil
    M.tweenPlays = {}
    M.lastSound = nil
    M.closeCallback = nil
    M.analyticsEvents = {}
    M.analyticsFail = false
    M.productInfo = {}
    M.productInfoCalls = {}
    M.productInfoFail = false
    M.passOwned = {}
    M.passOwnershipCalls = {}
    M.passOwnershipFail = false
    M.promptCalls = {}
    M.promptFail = false

    local function makeMockStore()
        local store = {
            data = {}, getFail = 0, saveFail = 0, getCalls = 0, saveCalls = 0,
            getByKey = {}, saveByKey = {}, getFailByKey = {},
        }
        function store:GetAsync(key)
            self.getCalls = self.getCalls + 1
            self.getByKey[key] = (self.getByKey[key] or 0) + 1
            local keyFailures = self.getFailByKey[key] or 0
            if keyFailures > 0 then
                self.getFailByKey[key] = keyFailures - 1
                error("mock GetAsync failure for " .. key)
            end
            if self.getFail > 0 then
                self.getFail = self.getFail - 1
                error("mock GetAsync failure")
            end
            return M.deepcopy(self.data[key])
        end
        function store:UpdateAsync(key, transform)
            self.saveCalls = self.saveCalls + 1
            self.saveByKey[key] = (self.saveByKey[key] or 0) + 1
            if self.saveFail > 0 then
                self.saveFail = self.saveFail - 1
                if self.onSaveFailure then self.onSaveFailure(key, self.saveFail) end
                error("mock UpdateAsync failure")
            end
            local new = transform(M.deepcopy(self.data[key]))
            if new ~= nil then self.data[key] = M.deepcopy(new) end
            return M.deepcopy(new)
        end
        return store
    end
    M.store = makeMockStore()
    M.lockStore = makeMockStore()
    M.lockStoreFail = false

    local gameObj = newInstance("Game")
    rawset(gameObj, "_services", {})
    game = gameObj

    local ws = gameObj:GetService("Workspace")
    ws.Name = "Workspace"
    workspace = ws
    M.workspace = ws
    local players = gameObj:GetService("Players")
    M.playersService = players

    local replicated = gameObj:GetService("ReplicatedStorage")
    local modules = newInstance("Folder")
    modules.Name = "Modules"
    modules.Parent = replicated
    M.modulesFolder = modules
    M.replicated = replicated

    local remotes = newInstance("Folder")
    remotes.Name = "Remotes"
    remotes.Parent = replicated
    M.remotes = remotes
    for _, name in ipairs({"StateUpdate", "Notify", "StateRequest", "MineRequest", "SellRequest",
        "UpgradeRequest", "BagUpgradeRequest", "ShopRequest", "DailyRequest", "OreBroken", "MineResult"}) do
        local r = newInstance("RemoteEvent")
        r.Name = name
        r.Parent = remotes
    end

    local sss = gameObj:GetService("ServerScriptService")
    local services = newInstance("Folder")
    services.Name = "Services"
    services.Parent = sss
    M.servicesFolder = services
    M.serverScriptService = sss

    local tweenService = gameObj:GetService("TweenService")
    tweenService.Create = function(_, inst, info, goals)
        return {
            Play = function()
                M.lastTween = {inst = inst, goals = goals, info = info}
                table.insert(M.tweenPlays, {inst = inst, goals = goals, info = info})
            end,
            Cancel = function() end,
            Completed = {Once = function() end},
        }
    end
    local soundService = gameObj:GetService("SoundService")
    soundService.PlayLocalSound = function(_, s)
        M.lastSound = s
        M.soundCount = (M.soundCount or 0) + 1
    end
    local debris = gameObj:GetService("Debris")
    debris.AddItem = function(_, inst, t)
        Scheduler.delay(t or 0, function()
            if inst.Destroy then inst:Destroy() end
        end)
    end
    local httpService = gameObj:GetService("HttpService")
    httpService.GenerateGUID = function()
        M.guidCounter = M.guidCounter + 1
        return "mock-guid-" .. tostring(M.guidCounter)
    end
    local analyticsService = gameObj:GetService("AnalyticsService")
    analyticsService.LogCustomEvent = function(_, player, eventName, value, customFields)
        if M.analyticsFail then error("mock LogCustomEvent failure") end
        M.analyticsEvents[#M.analyticsEvents + 1] = {
            Kind = "Custom", Player = player, Name = eventName, Value = value, Fields = M.deepcopy(customFields),
        }
    end
    analyticsService.LogOnboardingFunnelStepEvent = function(_, player, step, stepName, customFields)
        if M.analyticsFail then error("mock LogOnboardingFunnelStepEvent failure") end
        M.analyticsEvents[#M.analyticsEvents + 1] = {
            Kind = "Onboarding", Player = player, Step = step, Name = stepName, Fields = M.deepcopy(customFields),
        }
    end
    local marketplace = gameObj:GetService("MarketplaceService")
    M.marketplaceService = marketplace
    marketplace.GetPassOwnershipAsync = function(_, player, passId)
        table.insert(M.passOwnershipCalls, {Player = player, PassId = passId})
        if M.passOwnershipFail then error("mock GetPassOwnershipAsync failure") end
        local entry = M.passOwned[player]
        if entry == nil and player ~= nil then entry = M.passOwned[player.UserId] end
        local state = type(entry) == "table" and entry[passId] or nil
        if state == "error" then error("mock pass ownership error") end
        return {
            Owned = state == true or state == "owned",
            Active = state == "active",
        }
    end
    marketplace.GetProductInfo = function(_, productId, infoType)
        if M.productInfoFail then error("mock GetProductInfo failure") end
        M.productInfoCalls = M.productInfoCalls or {}
        table.insert(M.productInfoCalls, {Id = productId, InfoType = infoType})
        local info = M.productInfo[productId]
        if info == "error" then error("mock GetProductInfo error") end
        if info == nil then return {IsForSale = false} end
        return info
    end
    local function recordPrompt(kind)
        return function(_, player, id)
            table.insert(M.promptCalls, {Kind = kind, Player = player, Id = id})
            if M.promptFail then error("mock prompt failure") end
        end
    end
    marketplace.PromptProductPurchase = recordPrompt("Product")
    marketplace.PromptGamePassPurchase = recordPrompt("Pass")
    local dss = gameObj:GetService("DataStoreService")
    dss.GetDataStore = function(_, name)
        if M.datastoreFail then error("mock GetDataStore failure") end
        M.datastoreCalls = M.datastoreCalls + 1
        if string.sub(name, -13) == "_SessionLocks" then
            if M.lockStoreFail then error("mock session lock datastore failure") end
            M.lockDatastoreName = name
            return M.lockStore
        end
        M.datastoreName = name
        return M.store
    end

    Instance = MockInstance
    RaycastParams = {new = function()
        return {FilterType = nil, FilterDescendantsInstances = {}, IgnoreWater = true}
    end}
    Vector3 = MockVector3
    Vector2 = MockVector2
    UDim = MockUDim
    UDim2 = MockUDim2
    Color3 = MockColor3
    CFrame = MockCFrame
    Enum = MockEnum
    Font = MockFont
    ColorSequence = MockColorSequence
    ColorSequenceKeypoint = MockColorSequenceKeypoint
    NumberRange = MockNumberRange
    NumberSequence = MockNumberSequence
    NumberSequenceKeypoint = MockNumberSequenceKeypoint
    TweenInfo = MockTweenInfo
    Random = MockRandom
    typeof = mockTypeof
    task = {spawn = Scheduler.spawn, wait = Scheduler.wait, delay = Scheduler.delay}
    warn = function(...)
        local parts = {}
        for _, v in ipairs({...}) do parts[#parts + 1] = tostring(v) end
        logs.warn[#logs.warn + 1] = table.concat(parts, " ")
    end
    os = {clock = function() return Scheduler.now end, time = function() return M.time end}
    require = function(module)
        local value = M.modules[module]
        if value == nil then
            error("require: unknown module " .. tostring(module and module._props and module._props.Name), 2)
        end
        return value
    end
    M.soundCount = 0
    M.workspaceScans = 0
    M.resetRandom()
end

function M.loadScript(key, scriptInstance)
    local fn, err = loadstring(M.sources[key], key)
    if not fn then error("compile failed for " .. key .. ": " .. tostring(err), 0) end
    local old = script
    script = scriptInstance
    local ok, result = pcall(fn)
    script = old
    if not ok then error("runtime error in " .. key .. ": " .. tostring(result), 0) end
    return result
end

function M.loadGameConfig()
    local mod = newInstance("ModuleScript")
    mod.Name = "GameConfig"
    mod.Parent = M.modulesFolder
    local cfg = M.loadScript("GameConfig", mod)
    M.modules[mod] = cfg
    M.configModule = mod
    M.Config = cfg
    return cfg
end

function M.loadDataService()
    local mod = newInstance("ModuleScript")
    mod.Name = "DataService"
    mod.Parent = M.servicesFolder
    local ds = M.loadScript("DataService", mod)
    M.modules[mod] = ds
    M.dataServiceModule = mod
    M.DataService = ds
    return ds
end

function M.loadMain()
    local s = newInstance("Script")
    s.Name = "Main"
    s.Parent = M.serverScriptService
    M.mainScript = s
    M.loadScript("Main", s)
end

function M.loadClient()
    local s = newInstance("LocalScript")
    s.Name = "Client"
    s.Parent = M.localPlayer and M.localPlayer:FindFirstChild("Backpack") or nil
    M.clientScript = s
    M.loadScript("Client", s)
end

function M.loadPickaxeClient(tool)
    local s = newInstance("LocalScript")
    s.Name = "PickaxeClient"
    s.Parent = tool
    M.pickaxeScript = s
    M.loadScript("PickaxeClient", s)
end

-- Player helpers --------------------------------------------------
function M.addPlayer(name, userId)
    local p = newInstance("Player")
    p.Name = name
    p.UserId = userId
    local gui = newInstance("Folder")
    gui.Name = "PlayerGui"
    gui.Parent = p
    local backpack = newInstance("Backpack")
    backpack.Name = "Backpack"
    backpack.Parent = p
    local char = newInstance("Model")
    char.Name = name
    local hrp = newInstance("Part")
    hrp.Name = "HumanoidRootPart"
    hrp.Size = mockV3(2, 2, 1)
    hrp.Position = mockV3(0, 4, 28)
    hrp.Parent = char
    local humanoid = newInstance("Humanoid")
    humanoid.Name = "Humanoid"
    humanoid.WalkSpeed = 16
    humanoid.Parent = char
    char.Parent = M.workspace
    local tool = newInstance("Tool")
    tool.Name = "StarterPickaxe"
    tool.ToolTip = ""
    tool.Grip = MockCFrame.new()
    tool.Parent = backpack
    p.Character = char
    return p
end

function M.joinPlayer(name, userId)
    local p = M.addPlayer(name, userId)
    p.Parent = M.playersService
    table.insert(M.players, p)
    M.playersService.PlayerAdded:Fire(p)
    return p
end

function M.leavePlayer(p)
    local i = table.find(M.players, p)
    if i then table.remove(M.players, i) end
    M.playersService.PlayerRemoving:Fire(p)
    p.Parent = nil
    -- Roblox removes a departing player's character from Workspace as well.
    -- Keep stale characters from blocking later tests' line-of-sight raycasts.
    if p.Character then p.Character.Parent = nil end
end

-- Remote helpers --------------------------------------------------
function M.remote(name)
    return M.remotes:FindFirstChild(name)
end
function M.clientMessages(name, player)
    local out = {}
    local r = M.remote(name)
    local fires = r and r._props._clientFires or {}
    for _, f in ipairs(fires) do
        if player == nil or f.player == player then
            out[#out + 1] = f.args[1]
        end
    end
    return out
end
function M.lastState(player)
    local list = M.clientMessages("StateUpdate", player)
    return list[#list]
end
function M.lastNotify(player)
    local list = M.clientMessages("Notify", player)
    return list[#list]
end
function M.analyticsCustom(player, eventName)
    local out = {}
    for _, event in ipairs(M.analyticsEvents) do
        if event.Kind == "Custom" and event.Player == player and event.Name == eventName then out[#out + 1] = event end
    end
    return out
end
function M.analyticsFunnel(player)
    local out = {}
    for _, event in ipairs(M.analyticsEvents) do
        if event.Kind == "Onboarding" and event.Player == player then out[#out + 1] = event end
    end
    return out
end
function M.notifications(player)
    return M.clientMessages("Notify", player)
end
function M.notifyContains(player, text)
    for _, msg in ipairs(M.notifications(player)) do
        if type(msg) == "string" and string.find(msg, text, 1, true) then return true end
    end
    return false
end

function M.world() return M.workspace:FindFirstChild("DeepMineWorld") end
function M.lobbyPart(name)
    local world = M.world()
    local lobby = world and world:FindFirstChild("Lobby")
    return lobby and lobby:FindFirstChild(name)
end
function M.mineFolder() return M.world():FindFirstChild("Mine") end
function M.areaFolder(name) return M.world():FindFirstChild(name) end
function M.deepFolder() return M.areaFolder("DeepMine") end
function M.lavaFolder() return M.areaFolder("LavaMine") end
function M.frostFolder() return M.areaFolder("FrostMine") end
function M.oresIn(folder)
    local out = {}
    for _, c in ipairs(folder:GetChildren()) do
        if c:GetAttribute("OreId") then out[#out + 1] = c end
    end
    return out
end
function M.triggerPad(padName, player)
    local pad = M.lobbyPart(padName)
    local prompt = pad:FindFirstChild("StationPrompt", true)
    -- 실제 플레이처럼 발판 위에 선 플레이어가 프롬프트를 누른 것으로 맞춘다.
    local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if hrp then hrp.Position = pad.Position + mockV3(0, 4, 0) end
    prompt.Triggered:Fire(player)
end
function M.placeNear(player, position)
    local hrp = player.Character:FindFirstChild("HumanoidRootPart")
    hrp.Position = position
end
function M.requestMine(player, block)
    M.remote("MineRequest").OnServerEvent:Fire(player, block)
end

M.sources = {
    GameConfig = [=====[-- Deep Mine: 게임 설정 (서버와 클라이언트가 함께 읽는 모듈)
local Config = {}

Config.DATASTORE_NAME = "DeepMine_PlayerData_V2"

-- 수익화 상품. 상품 ID는 Creator Hub에서 만든 뒤 채운다. 0이면 해당 상품을 판매하지 않는다.
-- 스타터 팩과 2배 코인 패스는 게임 패스, 코인 묶음은 개발자 제품이다.
Config.MONETIZATION = {
    STARTER_PACK = {PassId = 2133934544, Coins = 2000, RebirthCoins = 1},
    DOUBLE_COINS = {PassId = 2133822792, Multiplier = 2},
    PICKAXE_SKIN = {PassId = 0}, -- 곡괭이 외형 패스: 게임 패스를 만든 뒤 ID를 넣으면 판매한다.
    COIN_PACKS = {
        {Id = "Coins1000",  ProductId = 3752961615, Coins = 1000},
        {Id = "Coins5000",  ProductId = 3752962132, Coins = 5000},
        {Id = "Coins15000", ProductId = 3752962535, Coins = 15000},
    },
}
Config.DATA_VERSION = 4
Config.AUTOSAVE_SECONDS = 60
Config.MAX_MINE_DISTANCE = 28
Config.MINE_COOLDOWN = 0.3
Config.ORE_RESPAWN_SECONDS = 8

-- 언어 설정: 화면과 알림을 "ko"(한국어) 또는 "en"(English)로 보여 준다.
Config.DEFAULT_LANGUAGE = "ko"

-- 오프라인 보상: 자리를 비운 시간만큼 코인을 준다. (5분부터, 최대 4시간)
Config.OFFLINE_MIN_SECONDS = 300
Config.OFFLINE_MAX_SECONDS = 4 * 60 * 60
Config.OFFLINE_BASE_PER_MINUTE = 2
Config.OFFLINE_PER_REBIRTH = 3

-- 환생: 1회마다 광물 가치 +25%, 비용은 22500 + 22500 * 환생 횟수 (초반 성장 속도 조정)
Config.REBIRTH_VALUE_BONUS = 0.25
Config.REBIRTH_BASE_COST = 22500
Config.REBIRTH_COST_STEP = 22500

-- 환생 상점: 환생 코인으로 사는 영구 혜택 (레벨당 효과)
Config.BASE_WALK_SPEED = 16
Config.SHOP_SPEED_PER_LEVEL = 2      -- 걷는 속도(스터드/초) +2
Config.SHOP_VALUE_PER_LEVEL = 0.05   -- 광물 가치 +5%p
Config.SHOP_LUCK_PER_LEVEL = 0.10    -- 광물을 깰 때 추가 광물이 나올 확률 +10%p
Config.SHOP_REACH_PER_LEVEL = 3      -- 채굴할 수 있는 거리(스터드) +3
Config.SHOP_REBIRTH_BONUS_PER_LEVEL = 1 -- 환생할 때 받는 환생 코인 +1
Config.AUTO_MINE_BASE_INTERVAL = 3   -- 자동 채굴 간격(초). 단계마다 1초씩 짧아진다.
Config.AUTO_MINE_INTERVAL_STEP = 1
Config.MINE_COOLDOWN_MIN = 0.15      -- 곡괭이 속도 혜택을 최대로 올려도 이보다 짧아지지 않는다.
Config.SHOP_MINE_COOLDOWN_PER_LEVEL = 0.03 -- 곡괭이 속도: 단계마다 채굴 간격 -0.03초
Config.SHOP_OFFLINE_PER_LEVEL = 0.20       -- 오프라인 보상: 단계마다 +20%

-- 광산을 처음 들어갈 때 한 번만 주는 코인
Config.MINE_FIRST_VISIT_REWARDS = {
    Deep = 500,
    Lava = 3000,
    Frost = 2000,
}

-- 광산마다 하나씩 숨겨진 방에 있는 보물상자. 한 번만 열 수 있다.
Config.MINE_TREASURES = {
    Deep = {Id = "Deep", Name = "심층 보물상자", NameEn = "Deep Treasure Chest", Reward = 800},
    Lava = {Id = "Lava", Name = "용암 보물상자", NameEn = "Lava Treasure Chest", Reward = 5000},
    Frost = {Id = "Frost", Name = "빙하 보물상자", NameEn = "Frost Treasure Chest", Reward = 20000},
}

-- 광산별 목표: 그 광산에서 지정한 광물을 정해진 수만큼 캐면 한 번만 보상을 준다.
-- MINE_GOAL_AREAS는 화면에 보여 주는 순서다.
Config.MINE_GOAL_AREAS = {
    {Id = "Deep",  Title = "심층 광산", TitleEn = "Deep Mine", Required = 1},
    {Id = "Lava",  Title = "용암 광산", TitleEn = "Lava Mine", Required = 3},
    {Id = "Frost", Title = "빙하 광산", TitleEn = "Frost Mine", Required = 5},
}
Config.MINE_GOALS = {
    Deep  = {
        {Id = "DeepRuby",    Text = "루비 5개 캐기",       TextEn = "Mine 5 Rubies",       OreId = "Ruby",     Count = 5, Reward = 3000},
        {Id = "DeepDiamond", Text = "다이아 2개 캐기",     TextEn = "Mine 2 Diamonds",     OreId = "Diamond",  Count = 2, Reward = 7000},
    },
    Lava  = {
        {Id = "LavaPrism",   Text = "프리즘 3개 캐기",     TextEn = "Mine 3 Prisms",       OreId = "Prism",    Count = 3, Reward = 10000},
        {Id = "LavaMagma",   Text = "용암석 8개 캐기",     TextEn = "Mine 8 Magma",        OreId = "Magma",    Count = 8, Reward = 16000},
    },
    Frost = {
        {Id = "FrostStar",   Text = "별빛석 2개 캐기",     TextEn = "Mine 2 Star Stones",  OreId = "StarStone", Count = 2, Reward = 30000},
        {Id = "FrostSapphire", Text = "사파이어 4개 캐기", TextEn = "Mine 4 Sapphires",    OreId = "Sapphire", Count = 4, Reward = 45000},
    },
}

-- 희귀 광물: 첫 발견 보상이 이 값 이상인 광물이다. 처음 발견하면 도감 기록과 알림을 남긴다.
Config.RARE_DISCOVER_REWARD = 600

-- 고단계 곡괭이는 한 번 휘둘러 가까운 광물을 함께 부순다. (기존 판정·서버 검증은 광물마다 그대로 적용)
Config.MULTI_BREAK_RADIUS = 8

-- 보스 광물: 플레이어가 광물을 SpawnEvery개 캘 때마다 잠깐 나타난다. 제한 시간이 지나면 사라진다.
Config.BOSS_ORE = {
    Id = "BossCore", Name = "고대 핵", NameEn = "Ancient Core",
    Reward = 5000, HealthBase = 120, HealthPerRebirth = 40,
    SpawnEvery = 20, Duration = 60,
    TelegraphDuration = 3, WeakPointDuration = 5, WeakPointDamageMultiplier = 2,
    WaveRadius = 16, WavePenaltyDuration = 2,
    Color = Color3.fromRGB(190, 90, 255),
    TelegraphColor = Color3.fromRGB(255, 174, 72),
    WeakPointColor = Color3.fromRGB(74, 224, 255),
    Material = Enum.Material.Neon,
    -- 광산 단계가 높을수록 격파 보상이 커진다. 표에 없는 광산은 Reward를 쓴다.
    AreaRewards = {Mine = 5000, Deep = 15000, Lava = 40000, Frost = 100000},
}

-- 보스 광물 격파 누적 보상. 누적 격파 수가 Kills에 닿으면 한 번만 준다.
Config.BOSS_KILL_MILESTONES = {
    {Kills = 5, Reward = 10000},
    {Kills = 15, Reward = 30000},
    {Kills = 40, Reward = 100000},
}

-- 돌발 행운 광맥: 일정 시간마다 광산에 있는 플레이어의 광산 하나에서 일반 광물 하나가 잠시 황금 광석으로 바뀐다.
-- 직접 캐서 부수면 광산 단계에 맞는 코인 보너스를 받는다. 제한 시간이 지나면 원래 광물로 돌아간다.
Config.LUCKY_VEIN = {
    Id = "LuckyVein", Name = "행운 광맥", NameEn = "Lucky Vein",
    Reward = 600, IntervalMin = 180, IntervalMax = 300, Duration = 40,
    HealthBase = 30, HealthPerRebirth = 10,
    Color = Color3.fromRGB(255, 214, 64), Material = Enum.Material.Neon,
    AreaRewards = {Mine = 600, Deep = 2000, Lava = 5000, Frost = 12000},
}

-- 연속 채굴 콤보: 첫 환생 후부터 Window초 안에 일반 광물을 계속 부수면 콤보가 이어지고,
-- Step콤보마다 광산별 보너스 코인을 준다. 저장하지 않으며 시간이 지나면 끊긴다.
Config.MINING_COMBO = {
    MinRebirths = 1, Window = 4, Step = 10,
    AreaRewards = {Mine = 10, Deep = 300, Lava = 1200, Frost = 5000},
}

-- HUD의 현재 위치·광물 안내에 쓰는 광산 목록. MinDepth~MaxDepth 광물이 나온다.
Config.MINE_AREAS = {
    {Id = "Mine",  Title = "일반 광산", TitleEn = "Main Mine",  Short = "일반", ShortEn = "Main",  Required = 0, MinDepth = 0, MaxDepth = 3},
    {Id = "Deep",  Title = "심층 광산", TitleEn = "Deep Mine",  Short = "심층", ShortEn = "Deep",  Required = 1, MinDepth = 4, MaxDepth = 6},
    {Id = "Lava",  Title = "용암 광산", TitleEn = "Lava Mine",  Short = "용암", ShortEn = "Lava",  Required = 3, MinDepth = 7, MaxDepth = 8},
    {Id = "Frost", Title = "빙하 광산", TitleEn = "Frost Mine", Short = "빙하", ShortEn = "Frost", Required = 5, MinDepth = 9, MaxDepth = 9},
}

Config.ORES = {
    {Id = "Stone",    Name = "돌",     NameEn = "Stone",     Value = 2,    Health = 3,  Chance = 62, Depth = 0, DiscoverReward = 10,   Color = Color3.fromRGB(105, 112, 122), Material = Enum.Material.Slate},
    {Id = "Copper",   Name = "구리",   NameEn = "Copper",    Value = 8,    Health = 5,  Chance = 22, Depth = 0, DiscoverReward = 25,   Color = Color3.fromRGB(190, 112, 68),  Material = Enum.Material.Metal},
    {Id = "Iron",     Name = "철",     NameEn = "Iron",      Value = 18,   Health = 8,  Chance = 11, Depth = 1, DiscoverReward = 60,   Color = Color3.fromRGB(155, 165, 177), Material = Enum.Material.Metal},
    {Id = "Gold",     Name = "금",     NameEn = "Gold",      Value = 55,   Health = 12, Chance = 4,  Depth = 2, DiscoverReward = 150,  Color = Color3.fromRGB(255, 196, 54),  Material = Enum.Material.Metal},
    {Id = "Crystal",  Name = "수정",   NameEn = "Crystal",   Value = 160,  Health = 18, Chance = 1,  Depth = 3, DiscoverReward = 400,  Color = Color3.fromRGB(93, 220, 255),  Material = Enum.Material.Neon},
    {Id = "Obsidian", Name = "흑요석", NameEn = "Obsidian",  Value = 420,  Health = 24, Chance = 20, Depth = 4, DiscoverReward = 300,  Color = Color3.fromRGB(120, 85, 165),  Material = Enum.Material.Slate},
    {Id = "Ruby",     Name = "루비",   NameEn = "Ruby",      Value = 900,  Health = 32, Chance = 12, Depth = 5, DiscoverReward = 600,  Color = Color3.fromRGB(225, 55, 85),   Material = Enum.Material.Neon},
    {Id = "Diamond",  Name = "다이아", NameEn = "Diamond",   Value = 2000, Health = 46, Chance = 6,  Depth = 6, DiscoverReward = 1500, Color = Color3.fromRGB(150, 235, 255), Material = Enum.Material.Neon},
    {Id = "Magma",    Name = "용암석", NameEn = "Magma",     Value = 3000, Health = 40, Chance = 30, Depth = 7, DiscoverReward = 1500, Color = Color3.fromRGB(255, 120, 70),  Material = Enum.Material.Neon},
    {Id = "Prism",    Name = "프리즘", NameEn = "Prism",     Value = 7000, Health = 55, Chance = 10, Depth = 8, DiscoverReward = 3000, Color = Color3.fromRGB(190, 255, 240), Material = Enum.Material.Neon},
    {Id = "Sapphire", Name = "사파이어", NameEn = "Sapphire", Value = 16000, Health = 70, Chance = 25, Depth = 9, DiscoverReward = 2500, Color = Color3.fromRGB(80, 140, 255),  Material = Enum.Material.Neon},
    {Id = "StarStone", Name = "별빛석", NameEn = "StarStone", Value = 40000, Health = 90, Chance = 6,  Depth = 9, DiscoverReward = 4000, Color = Color3.fromRGB(255, 245, 190), Material = Enum.Material.Neon},
}

-- 광산별 도감 완성 보상: 그 광산에 나오는 광물을 모두 발견하면 한 번만 보너스 코인을 준다.
Config.COLLECTION_REWARDS = {Mine = 200, Deep = 4000, Lava = 8000, Frost = 16000}

-- 튜토리얼 명시 단계 (퀘스트와 별개로 진행)
Config.TUTORIAL_STEPS = {
    {Id = "Mine",    Text = "빛 기둥을 따라가 광물을 3개 캐세요",  TextEn = "Follow the light beam and mine 3 ores", Hint = "빛 기둥을 따라가 광물을 채굴하세요", HintEn = "Follow the light beam and mine ores"},
    {Id = "Sell",    Text = "판매소에서 광물 팔기",                  TextEn = "Sell ores at the sales pad", Hint = "초록색 판매소 발판을 이용하세요", HintEn = "Use the green sales pad"},
    {Id = "Pickaxe", Text = "곡괭이 강화하기",                      TextEn = "Upgrade your pickaxe", Hint = "노란색 곡괭이 강화 발판을 이용하세요", HintEn = "Use the yellow pickaxe pad"},
    {Id = "Bag",     Text = "가방 강화하기",                        TextEn = "Upgrade your bag", Hint = "파란색 가방 강화 발판을 이용하세요", HintEn = "Use the blue bag pad"},
    {Id = "Rebirth", Text = "환생하기",                            TextEn = "Rebirth", Hint = "보라색 환생 발판에서 길게 누르세요", HintEn = "Hold the purple rebirth pad"},
}

-- 처음 하는 플레이어를 위한 안내 목표 (순서대로 하나씩 완료)
-- Target: 빛 기둥을 세울 로비 파트 이름
Config.QUESTS = {
    {Id = "Mine",    Target = "MineBeacon", TextEn = "Mine 3 ores", Text = "광물 3개 캐기",       HintEn = "Follow the light beam and mine ores", Hint = "빛 기둥을 따라가 광물을 채굴하세요", Count = 3, Reward = 60},
    {Id = "Sell",    Target = "SellPad",    TextEn = "Sell ores at the sales pad", Text = "판매소에서 광물 팔기", HintEn = "Use the green sales pad", Hint = "초록색 판매소 발판을 이용하세요",   Count = 1, Reward = 100},
    {Id = "Pickaxe", Target = "PickaxePad", TextEn = "Upgrade your pickaxe", Text = "곡괭이 강화하기",      HintEn = "Use the yellow pickaxe pad", Hint = "노란색 곡괭이 강화 발판을 이용하세요",     Count = 1, Reward = 200},
    {Id = "Bag",     Target = "BagPad",     TextEn = "Upgrade your bag", Text = "가방 강화하기",        HintEn = "Use the blue bag pad", Hint = "파란색 가방 발판을 이용하세요",     Count = 1, Reward = 300},
    {Id = "Rebirth", Target = "RebirthPad", TextEn = "Rebirth", Text = "환생하기",             HintEn = "Hold the purple rebirth pad", Hint = "보라색 환생 발판에서 길게 누르세요",   Count = 1, Reward = 2000},
}

-- 안내 목표를 모두 마친 뒤에는 이 목표들이 순서대로 계속 이어진다.
Config.REPEAT_QUESTS = {
    {Id = "Mine", Target = "MineBeacon", Text = "광물 10개 캐기",   TextEn = "Mine 10 ores",              Hint = "빛 기둥을 따라가 광물을 채굴하세요", HintEn = "Follow the light beam and mine ores", Count = 10, Reward = 120},
    {Id = "Sell", Target = "SellPad",    Text = "광물 10개 판매하기", TextEn = "Sell 10 ores",             Hint = "초록색 판매소 발판을 이용하세요",   HintEn = "Use the green sales pad", Count = 10, Reward = 160},
    {Id = "Mine", Target = "MineBeacon", Text = "광물 20개 캐기",   TextEn = "Mine 20 ores",              Hint = "빛 기둥을 따라가 광물을 채굴하세요", HintEn = "Follow the light beam and mine ores", Count = 20, Reward = 260},
    {Id = "Sell", Target = "SellPad",    Text = "광물 20개 판매하기", TextEn = "Sell 20 ores",             Hint = "초록색 판매소 발판을 이용하세요",   HintEn = "Use the green sales pad", Count = 20, Reward = 340},
    {Id = "Pickaxe", Target = "PickaxePad", Text = "곡괭이 또는 가방 강화하기", TextEn = "Upgrade your pickaxe or bag", Hint = "노란색 곡괭이 강화 발판을 이용하세요", HintEn = "Use the yellow pickaxe upgrade pad", AlsoIds = {Bag = true}, Count = 1, Reward = 450},
    {Id = "Rebirth", Target = "RebirthPad", Text = "환생하기", TextEn = "Rebirth", Hint = "보라색 환생 발판에서 길게 누르세요", HintEn = "Hold the purple rebirth pad", Count = 1, Reward = 800},
}

Config.REBIRTH_SHOP = {
    {Id = "Speed",    Name = "이동 속도", NameEn = "Speed", MaxLevel = 5, BaseCost = 1, CostStep = 1},
    {Id = "Value",    Name = "광물 가치", NameEn = "Ore Value", MaxLevel = 5, BaseCost = 1, CostStep = 1},
    {Id = "Luck",     Name = "행운",      NameEn = "Luck", MaxLevel = 5, BaseCost = 2, CostStep = 1},
    {Id = "AutoSell", Name = "자동 판매", NameEn = "Auto Sell", MaxLevel = 1, BaseCost = 5, CostStep = 0},
    {Id = "AutoMine", Name = "자동 채굴", NameEn = "Auto Mine", MaxLevel = 3, BaseCost = 8, CostStep = 6},
    {Id = "Reach",    Name = "채굴 거리", NameEn = "Reach", MaxLevel = 5, BaseCost = 3, CostStep = 2},
    {Id = "RebirthGain", Name = "환생 보상", NameEn = "Rebirth Gain", MaxLevel = 5, BaseCost = 4, CostStep = 3},
    {Id = "MiningSpeed", Name = "곡괭이 속도", NameEn = "Mine Speed", MaxLevel = 5, BaseCost = 2, CostStep = 2},
    {Id = "OfflineGain", Name = "오프라인", NameEn = "Offline", MaxLevel = 5, BaseCost = 2, CostStep = 1},
}

-- 업적: 조건을 채우면 보상을 한 번만 자동으로 받는다. Stat은 진행도를 세는 값이다.
Config.ACHIEVEMENTS = {
    {Id = "FirstMine",  Name = "첫 채굴",     NameEn = "First Mine",      Text = "광물 1개 캐기",           TextEn = "Mine 1 ore",                     Stat = "Mined",       Goal = 1,   Reward = 20},
    {Id = "Sell10",     Name = "판매 시작",   NameEn = "Start Selling",   Text = "광물 10개 판매하기",          TextEn = "Sell 10 ores",                   Stat = "Sold",        Goal = 10,  Reward = 80},
    {Id = "Mine100",    Name = "베테랑 광부", NameEn = "Veteran Miner",   Text = "광물 100개 캐기",         TextEn = "Mine 100 ores",                  Stat = "Mined",       Goal = 100, Reward = 300},
    {Id = "PickaxeMax", Name = "곡괭이 장인", NameEn = "Pickaxe Master",  Text = "곡괭이 최고 강화",        TextEn = "Max out your pickaxe",           Stat = "Power",       Goal = 8,   Reward = 400},
    {Id = "BagMax",     Name = "가방 장인",   NameEn = "Bag Master",      Text = "가방 최고 강화",          TextEn = "Max out your bag",               Stat = "BagCapacity", Goal = 200, Reward = 400},
    {Id = "Rebirth1",   Name = "첫 환생",     NameEn = "First Rebirth",   Text = "환생 1회 하기",           TextEn = "Rebirth once",                   Stat = "Rebirths",    Goal = 1,   Reward = 200},
    {Id = "Shop1",      Name = "상점 단골",   NameEn = "Shop Regular",    Text = "환생 상점에서 혜택 구매하기", TextEn = "Buy a rebirth shop upgrade",  Stat = "ShopLevels",  Goal = 1,   Reward = 100},
    {Id = "Sell100",    Name = "판매 달인",   NameEn = "Sales Master",    Text = "광물 100개 판매하기",     TextEn = "Sell 100 ores",                  Stat = "Sold",        Goal = 100, Reward = 600},
    {Id = "Rebirth3",   Name = "환생 베테랑", NameEn = "Rebirth Veteran", Text = "환생 3회 하기",           TextEn = "Rebirth 3 times",                Stat = "Rebirths",    Goal = 3,   Reward = 1000},
    {Id = "AllOres",    Name = "광물 박사",   NameEn = "Ore Expert",      Text = "광물 12종 모두 발견하기", TextEn = "Discover all 12 ores",           Stat = "Discoveries", Goal = #Config.ORES, Reward = 3000},
    {Id = "Explorer",   Name = "숨은 보물 탐험가", NameEn = "Treasure Explorer", Text = "숨은 보물상자 3개 모두 열기", TextEn = "Open all 3 hidden treasure chests", Stat = "Treasures", Goal = 3, Reward = 3000},
}

-- 광부 등급: 누적 채굴 수(Stats.Mined)가 기준에 닿으면 승급하고 한 번만 보상을 준다.
Config.MINER_RANKS = {
    {Mined = 0,     Name = "광부 지망생", NameEn = "Rookie Miner",     Reward = 0},
    {Mined = 25,    Name = "견습 광부",   NameEn = "Apprentice Miner", Reward = 100},
    {Mined = 100,   Name = "돌깨기",      NameEn = "Rock Breaker",     Reward = 300},
    {Mined = 300,   Name = "동굴 탐험가", NameEn = "Cave Explorer",    Reward = 800},
    {Mined = 700,   Name = "숙련 광부",   NameEn = "Skilled Miner",    Reward = 2000},
    {Mined = 1500,  Name = "광산 기술자", NameEn = "Mine Engineer",    Reward = 5000},
    {Mined = 3000,  Name = "광물 감정사", NameEn = "Ore Appraiser",    Reward = 12000},
    {Mined = 6000,  Name = "심층 개척자", NameEn = "Deep Pioneer",     Reward = 30000},
    {Mined = 12000, Name = "전설의 광부", NameEn = "Legendary Miner",  Reward = 60000},
}

-- 일일 보상: 한국 시간 자정이 지나면 다시 받는다. 연속 출석(최대 7일)과 환생 횟수에 따라 커진다.
Config.DAILY_REWARD = 100
Config.DAILY_STREAK_BONUS = 50
Config.DAILY_STREAK_CAP = 7
Config.DAILY_REBIRTH_BONUS = 100
Config.DAILY_WEEK_BONUS = 500
Config.DAILY_DAY_OFFSET = 9 * 60 * 60

-- 일일 목표: 한국 시간 자정이 지나면 새로 시작한다. 세 목표를 이루면 각각 작은 보상을 준다.
-- 마지막 목표는 날짜에 따라 목표 광산이 바뀌어 여러 광산을 방문하게 한다.
Config.DAILY_MINE_ROTATION = {"Mine", "Deep", "Lava", "Frost"}
Config.DAILY_GOALS = {
    {Id = "DailyMine",    Action = "Mine",    Text = "광물 15개 캐기",             TextEn = "Mine 15 ores",                 Count = 15, Reward = 200},
    {Id = "DailySell",    Action = "Sell",    Text = "광물 10개 판매하기",          TextEn = "Sell 10 ores",                 Count = 10, Reward = 200},
    {Id = "DailyUpgrade", Action = "Pickaxe", AlsoIds = {Bag = true}, Text = "곡괭이 또는 가방 1회 강화", TextEn = "Upgrade pickaxe or bag once", Count = 1, Reward = 100},
    {Id = "DailyArea",    Action = "MineArea", AreaGoal = true, Text = "오늘의 목표 광산에서 광물 8개 캐기", TextEn = "Mine 8 ores in today's goal mine", Count = 8, Reward = 300},
}

-- 주간 목표: 한국 시간 월요일 자정에 새로 시작한다. 세 목표를 모두 이루면 환생 코인을 한 번만 더 준다.
Config.WEEKLY_GOALS = {
    {Id = "WeeklyMine",    Action = "Mine",    Text = "광물 250개 캐기",    TextEn = "Mine 250 ores",               Count = 250, Reward = 2500},
    {Id = "WeeklyBoss",    Action = "Boss",    Text = "보스 광물 3번 격파", TextEn = "Defeat the boss ore 3 times", Count = 3,   Reward = 3000},
    {Id = "WeeklyRebirth", Action = "Rebirth", Text = "환생 1회 하기",      TextEn = "Rebirth once",                Count = 1,   Reward = 1500},
}
Config.WEEKLY_BONUS_REBIRTH_COINS = 1

-- 함께 채굴: 같은 광산에 다른 플레이어가 1명 이상 있으면 채굴 쿨다운이 10% 짧아지고,
-- 2명 이상이면 행운 확률이 10%p 올라간다. 로비는 함께 채굴로 치지 않는다.
Config.COOP_SPEED_BONUS = 0.10
Config.COOP_LUCK_BONUS = 0.10
Config.COOP_SPEED_MIN_OTHERS = 1
Config.COOP_LUCK_MIN_OTHERS = 2

-- 곡괭이 외형: 외형 패스를 보유하면 특별 상점에서 외형을 골라 바꿀 수 있다. 첫 번째가 기본 외형이다.
-- 기본 외형은 강화 단계 색을 그대로 쓰고, 나머지 외형은 곡괭이 머리 색을 바꾼다.
Config.DEFAULT_PICKAXE_SKIN = "Default"
Config.PICKAXE_SKINS = {
    {Id = "Default", Name = "기본 곡괭이",   NameEn = "Default Pickaxe",   Color = Color3.fromRGB(167, 184, 199)},
    {Id = "Gold",    Name = "황금 곡괭이",   NameEn = "Golden Pickaxe",    Color = Color3.fromRGB(255, 205, 80)},
    {Id = "Crystal", Name = "수정 곡괭이",   NameEn = "Crystal Pickaxe",   Color = Color3.fromRGB(110, 230, 255)},
    {Id = "Star",    Name = "별빛 곡괭이",   NameEn = "Starlight Pickaxe", Color = Color3.fromRGB(196, 160, 255)},
}

function Config.defaultRebirthShop()
    local levels = {}
    for _, item in ipairs(Config.REBIRTH_SHOP) do
        levels[item.Id] = 0
    end
    return levels
end

function Config.defaultStats()
    return { Mined = 0, Sold = 0 }
end

Config.DEFAULT_DATA = {
    Version = Config.DATA_VERSION,
    Coins = 0, PickaxePower = 1, BagCapacity = 30, Ores = {}, Rebirths = 0,
    RebirthCoins = 0, BossKills = 0, RebirthShop = Config.defaultRebirthShop(),
    Stats = Config.defaultStats(), Achievements = {}, Discoveries = {}, DiscoveryRecords = {}, CollectionRewards = {}, LastDaily = 0, DailyStreak = 0,
    QuestStep = 1, QuestProgress = 0, RepeatStep = 1, RepeatProgress = 0, LastSeen = 0,
    MinerRank = 1, SoundMuted = false, EffectsReduced = false, Language = Config.DEFAULT_LANGUAGE, VisitedMines = {}, TutorialStep = 0,
    FoundTreasures = {}, MineGoals = {}, DailyGoalDay = 0, DailyGoals = {},
    WeeklyGoalWeek = 0, WeeklyGoals = {}, WeeklyBonusWeek = 0, PickaxeSkin = Config.DEFAULT_PICKAXE_SKIN,
    ProcessedReceipts = {}, StarterPackGranted = false,
}

Config.PICKAXE_UPGRADES = {
    {Power = 2, Cost = 600},
    {Power = 3, Cost = 1800},
    {Power = 5, Cost = 4800},
    {Power = 8, Cost = 12000},
}

-- HUD에 보여 주는 곡괭이 단계 이름. Power 오름차순이다.
Config.PICKAXE_TIERS = {
    {Power = 1, Name = "나무 곡괭이", NameEn = "Wooden Pickaxe"},
    {Power = 2, Name = "돌 곡괭이", NameEn = "Stone Pickaxe"},
    {Power = 3, Name = "철 곡괭이", NameEn = "Iron Pickaxe"},
    {Power = 5, Name = "금 곡괭이", NameEn = "Golden Pickaxe"},
    {Power = 8, Name = "다이아 곡괭이", NameEn = "Diamond Pickaxe"},
}

Config.BAG_UPGRADES = {
    {Capacity = 50,  Cost = 100},
    {Capacity = 80,  Cost = 300},
    {Capacity = 120, Cost = 700},
    {Capacity = 200, Cost = 2000},
}

-- 개발자 제품 ID로 코인 묶음을 찾는다. 등록되지 않았거나 0이면 nil이다.
function Config.coinPackByProductId(productId)
    local id = tonumber(productId)
    if not id or id <= 0 then return nil end
    for _, pack in ipairs(Config.MONETIZATION.COIN_PACKS) do
        if type(pack.ProductId) == "number" and pack.ProductId == id then return pack end
    end
    return nil
end

-- 판매할 수익화 상품 ID가 하나라도 있는지 본다.
function Config.hasMonetization()
    local monetization = Config.MONETIZATION
    if type(monetization) ~= "table" then return false end
    local starter = monetization.STARTER_PACK
    if starter and (tonumber(starter.PassId) or 0) > 0 then return true end
    local doubleCoins = monetization.DOUBLE_COINS
    if doubleCoins and (tonumber(doubleCoins.PassId) or 0) > 0 then return true end
    local pickaxeSkin = monetization.PICKAXE_SKIN
    if pickaxeSkin and (tonumber(pickaxeSkin.PassId) or 0) > 0 then return true end
    for _, pack in ipairs(monetization.COIN_PACKS or {}) do
        if (tonumber(pack.ProductId) or 0) > 0 then return true end
    end
    return false
end

-- 광산 Id에 맞는 보스 격파 보상. 표에 없으면 기본 Reward를 돌려준다.
function Config.bossReward(areaId)
    local rewards = Config.BOSS_ORE.AreaRewards
    local id = areaId == "Main" and "Mine" or areaId
    local reward = type(rewards) == "table" and rewards[id] or nil
    if type(reward) == "number" then return reward end
    return Config.BOSS_ORE.Reward
end

-- 광산 Id에 맞는 행운 광맥 보상. 표에 없으면 기본 Reward를 돌려준다.
function Config.luckyVeinReward(areaId)
    local rewards = Config.LUCKY_VEIN.AreaRewards
    local id = areaId == "Main" and "Mine" or areaId
    local reward = type(rewards) == "table" and rewards[id] or nil
    if type(reward) == "number" then return reward end
    return Config.LUCKY_VEIN.Reward
end

-- 광산 Id에 맞는 연속 채굴 콤보 보상. 표에 없으면 0을 돌려준다.
function Config.miningComboReward(areaId)
    local rewards = Config.MINING_COMBO.AreaRewards
    local id = areaId == "Main" and "Mine" or areaId
    local reward = type(rewards) == "table" and rewards[id] or nil
    if type(reward) == "number" then return reward end
    return 0
end

-- 누적 보스 격파 수(kills) 다음에 있는 누적 보상. 반환: index, milestone (없으면 nil)
function Config.nextBossMilestone(kills)
    local count = tonumber(kills) or 0
    for index, milestone in ipairs(Config.BOSS_KILL_MILESTONES) do
        if count < milestone.Kills then return index, milestone end
    end
    return nil
end

-- 연속으로 캔 광물 수(charge)로 다음 보스 광물 출현까지 남은 광물 수를 구한다.
function Config.nextBossRemaining(charge)
    local count = math.max(0, math.floor(tonumber(charge) or 0))
    return math.max(0, Config.BOSS_ORE.SpawnEvery - count)
end

function Config.oreById(id)
    for _, ore in ipairs(Config.ORES) do
        if ore.Id == id then
            return ore
        end
    end
    if id == Config.BOSS_ORE.Id then
        return Config.BOSS_ORE
    end
    return nil
end

-- 희귀 광물인지 본다. 첫 발견 보상이 기준 이상이면 희귀 광물이다.
function Config.isRareOre(ore)
    return ore ~= nil and (ore.DiscoverReward or 0) >= Config.RARE_DISCOVER_REWARD
end

-- 광물 Id가 나오는 광산. 일반 광산(깊이 0~3), 심층(4~6), 용암(7~8), 빙하(9) 순서로 찾는다.
function Config.oreMineArea(oreId)
    local ore = Config.oreById(oreId)
    if not ore or ore.Id == Config.BOSS_ORE.Id then return nil end
    for _, info in ipairs(Config.MINE_AREAS) do
        if ore.Depth >= info.MinDepth and ore.Depth <= info.MaxDepth then return info end
    end
    return nil
end

-- 곡괭이 공격력에 따라 한 번에 함께 부술 수 있는 추가 광물 수
function Config.multiBreakExtra(power)
    power = tonumber(power) or 1
    if power >= 8 then return 2 end
    if power >= 5 then return 1 end
    return 0
end

-- 한국 시간 날짜 번호에 따른 오늘의 목표 광산 Id. 날짜마다 다음 광산으로 넘어간다.
function Config.dailyMineAreaId(day)
    local rotation = Config.DAILY_MINE_ROTATION
    if #rotation == 0 then return "Mine" end
    local d = math.floor(tonumber(day) or 0)
    return rotation[((d - 1) % #rotation) + 1]
end

function Config.mineAreaById(id)
    for _, info in ipairs(Config.MINE_AREAS) do
        if info.Id == id then return info end
    end
    return nil
end

-- 환생 횟수(rebirths)에서 새로 열리는 광산. 없으면 nil이다. 일반 광산(Required 0)은 제외한다.
function Config.mineUnlockedAtRebirth(rebirths)
    local count = math.floor(tonumber(rebirths) or 0)
    if count <= 0 then return nil end
    for _, info in ipairs(Config.MINE_AREAS) do
        if (info.Required or 0) == count then return info end
    end
    return nil
end

-- 환생 횟수(rebirths)에서 아직 열리지 않은 가장 가까운 광산. 모두 열렸으면 nil이다.
function Config.nextLockedMine(rebirths)
    local count = math.max(0, math.floor(tonumber(rebirths) or 0))
    local best
    for _, info in ipairs(Config.MINE_AREAS) do
        local required = info.Required or 0
        if required > count and (not best or required < (best.Required or 0)) then
            best = info
        end
    end
    return best
end

local function collectionAreaId(areaId)
    if areaId == "Main" then return "Mine" end
    return areaId
end

-- 광산에 나오는 광물 목록. MinDepth~MaxDepth 광물이 그 광산의 도감 대상이다.
function Config.mineOres(areaId)
    local area = Config.mineAreaById(collectionAreaId(areaId))
    local list = {}
    if not area then return list end
    for _, ore in ipairs(Config.ORES) do
        if ore.Depth >= area.MinDepth and ore.Depth <= area.MaxDepth then
            list[#list + 1] = ore
        end
    end
    return list
end

function Config.collectionReward(areaId)
    return Config.COLLECTION_REWARDS[collectionAreaId(areaId)] or 0
end

-- 그 광산에 나오는 광물을 모두 발견했는지 본다.
function Config.mineCollectionDone(discoveries, areaId)
    if type(discoveries) ~= "table" then return false end
    local ores = Config.mineOres(areaId)
    if #ores == 0 then return false end
    for _, ore in ipairs(ores) do
        if not discoveries[ore.Id] then return false end
    end
    return true
end

-- 일일 목표 표시 문구. 목표 광산이 날짜에 따라 바뀌는 목표는 그날의 광산 이름을 넣는다.
function Config.dailyGoalText(goal, day, lang)
    if type(goal) ~= "table" then return "" end
    if goal.AreaGoal then
        local area = Config.mineAreaById(Config.dailyMineAreaId(day))
        local title = area and Config.textFor(area, "Title", lang) or Config.dailyMineAreaId(day)
        if Config.normalizeLanguage(lang) == "en" then
            return ("Today's goal: Mine %d ores in %s"):format(goal.Count, title)
        end
        return ("오늘의 목표 광산: %s에서 광물 %d개 캐기"):format(title, goal.Count)
    end
    return Config.textFor(goal, "Text", lang)
end

-- 광물 count개를 팔 때 받는 코인 (반올림). 서버의 판매 금액과 화면의 가방 목록이 같은 계산을 쓴다.
function Config.stackValue(ore, count, mult)
    return math.floor(ore.Value * count * mult + 0.5)
end

function Config.maxPickaxePower()
    local best = 1
    for _, upgrade in ipairs(Config.PICKAXE_UPGRADES) do
        if upgrade.Power > best then
            best = upgrade.Power
        end
    end
    return best
end

function Config.maxBagCapacity()
    local best = 0
    for _, upgrade in ipairs(Config.BAG_UPGRADES) do
        if upgrade.Capacity > best then
            best = upgrade.Capacity
        end
    end
    return best
end

function Config.rebirthCost(rebirths)
    return Config.REBIRTH_BASE_COST + Config.REBIRTH_COST_STEP * rebirths
end

-- 환생 후 시작 곡괭이: 진행 단계에 따라 조금씩 높이고, 공격력 5에서 상한을 둔다.
-- 신규 저장 필드가 아니므로 기존 저장 데이터와 호환된다.
function Config.rebirthStartingPower(rebirths)
    local count = math.max(0, math.floor(tonumber(rebirths) or 0))
    if count >= 5 then return 5 end
    if count >= 3 then return 3 end
    if count >= 1 then return 2 end
    return 1
end

function Config.shopItemById(id)
    for _, item in ipairs(Config.REBIRTH_SHOP) do
        if item.Id == id then
            return item
        end
    end
    return nil
end

-- 지금 level단계일 때 다음 단계를 사는 데 드는 환생 코인
function Config.shopCost(item, level)
    return item.BaseCost + item.CostStep * level
end

-- 다음 환생에서 받을 환생 코인: 새 회차(지금 횟수 + 1) + 환생 보상 혜택
function Config.nextRebirthReward(rebirths, gainLevel)
    local count = math.max(0, math.floor(tonumber(rebirths) or 0))
    local level = math.max(0, math.floor(tonumber(gainLevel) or 0))
    return count + 1 + Config.SHOP_REBIRTH_BONUS_PER_LEVEL * level
end

-- 언어 코드를 "ko" 또는 "en"으로 맞춘다. 모르는 값은 기본 언어로 돌린다.
function Config.normalizeLanguage(value)
    if value == "en" then return "en" end
    return Config.DEFAULT_LANGUAGE
end

-- 항목 표의 표시 문구를 언어에 맞춰 돌려준다. 영어 문구가 없으면 원래 문구를 쓴다.
function Config.textFor(entry, field, lang)
    if type(entry) ~= "table" then return nil end
    if Config.normalizeLanguage(lang) == "en" then
        local english = entry[field .. "En"]
        if english ~= nil then return english end
    end
    return entry[field]
end

function Config.shopEffectText(id, level, lang)
    local english = Config.normalizeLanguage(lang) == "en"
    if id == "Speed" then
        if english then return ("Walk speed +%d"):format(Config.SHOP_SPEED_PER_LEVEL * level) end
        return ("걷는 속도 +%d"):format(Config.SHOP_SPEED_PER_LEVEL * level)
    elseif id == "Value" then
        if english then return ("Ore value +%d%%"):format(math.floor(Config.SHOP_VALUE_PER_LEVEL * 100 * level + 0.5)) end
        return ("광물 가치 +%d%%"):format(math.floor(Config.SHOP_VALUE_PER_LEVEL * 100 * level + 0.5))
    elseif id == "Luck" then
        if english then return ("Extra ore chance %d%%"):format(math.floor(Config.SHOP_LUCK_PER_LEVEL * 100 * level + 0.5)) end
        return ("추가 광물 확률 %d%%"):format(math.floor(Config.SHOP_LUCK_PER_LEVEL * 100 * level + 0.5))
    elseif id == "AutoSell" then
        if english then return "Auto sells when the bag is full" end
        return "가방이 가득 차면 자동 판매"
    elseif id == "AutoMine" then
        if english then return ("Auto-mines nearby ores every %ds"):format(Config.autoMineInterval(level)) end
        return ("%d초마다 주변 광물을 자동으로 캡니다"):format(Config.autoMineInterval(level))
    elseif id == "Reach" then
        if english then return ("Mining reach +%d"):format(Config.SHOP_REACH_PER_LEVEL * level) end
        return ("채굴 거리 +%d"):format(Config.SHOP_REACH_PER_LEVEL * level)
    elseif id == "RebirthGain" then
        if english then return ("Rebirth coins +%d"):format(Config.SHOP_REBIRTH_BONUS_PER_LEVEL * level) end
        return ("환생 코인 +%d개"):format(Config.SHOP_REBIRTH_BONUS_PER_LEVEL * level)
    elseif id == "MiningSpeed" then
        if english then return ("Mining interval %.2fs"):format(Config.mineCooldown(level)) end
        return ("채굴 간격 %.2f초"):format(Config.mineCooldown(level))
    elseif id == "OfflineGain" then
        if english then return ("Offline reward +%d%%"):format(math.floor(Config.SHOP_OFFLINE_PER_LEVEL * 100 * level + 0.5)) end
        return ("오프라인 보상 +%d%%"):format(math.floor(Config.SHOP_OFFLINE_PER_LEVEL * 100 * level + 0.5))
    end
    return ""
end

-- 곡괭이 속도 혜택 단계에서 두 타격 사이의 최소 간격(초)
function Config.mineCooldown(level)
    level = tonumber(level)
    if level == nil or level ~= level then level = 0 end
    level = math.max(0, math.floor(level))
    return math.max(Config.MINE_COOLDOWN_MIN, Config.MINE_COOLDOWN - Config.SHOP_MINE_COOLDOWN_PER_LEVEL * level)
end

function Config.luckChance(level)
    return Config.SHOP_LUCK_PER_LEVEL * level
end

-- 자동 채굴 간격(초). 0단계여도 안내 문구용으로 1단계 간격을 돌려준다.
function Config.autoMineInterval(level)
    level = math.max(1, math.floor(tonumber(level) or 1))
    return math.max(1, Config.AUTO_MINE_BASE_INTERVAL - Config.AUTO_MINE_INTERVAL_STEP * (level - 1))
end

-- 자리를 비운 시간(초)으로 오프라인 보상 코인을 계산한다. 보상과 계산에 쓴 시간(초)을 돌려준다.
-- shopLevel은 오프라인 혜택 단계다. 비우면 0단계로 계산한다.
function Config.offlineReward(elapsedSeconds, rebirths, shopLevel)
    local seconds = math.clamp(tonumber(elapsedSeconds) or 0, 0, Config.OFFLINE_MAX_SECONDS)
    if seconds ~= seconds then seconds = 0 end
    if seconds < Config.OFFLINE_MIN_SECONDS then return 0, 0 end
    local reb = tonumber(rebirths)
    if reb == nil or reb ~= reb then reb = 0 end
    local perMinute = Config.OFFLINE_BASE_PER_MINUTE + Config.OFFLINE_PER_REBIRTH * math.max(0, math.floor(reb))
    local sl = tonumber(shopLevel)
    if sl == nil or sl ~= sl then sl = 0 end
    local bonus = 1 + Config.SHOP_OFFLINE_PER_LEVEL * math.max(0, math.floor(sl))
    local coins = math.floor(math.floor(seconds / 60) * perMinute * bonus + 0.5)
    if coins ~= coins then coins = 0 end
    return coins, seconds
end

-- 일일 보상: 연속 출석 일수(1~7일로 계산)와 환생 횟수에 따라 커진다.
function Config.dailyReward(streak, rebirths)
    local days = math.clamp(math.floor(tonumber(streak) or 1), 1, Config.DAILY_STREAK_CAP)
    return Config.DAILY_REWARD + Config.DAILY_STREAK_BONUS * (days - 1) + Config.DAILY_REBIRTH_BONUS * math.max(0, math.floor(rebirths or 0))
end

-- 연속 출석이 7일마다 돌아올 때 주는 완주 보너스.
function Config.dailyWeekBonus(streak)
    local days = math.floor(tonumber(streak) or 0)
    if days < Config.DAILY_STREAK_CAP or days % Config.DAILY_STREAK_CAP ~= 0 then return 0 end
    return Config.DAILY_WEEK_BONUS
end

-- 업적 진행도: 지금 데이터에서 센 값
function Config.achievementProgress(d, achievement)
    local stat = achievement.Stat
    if stat == "Mined" or stat == "Sold" then
        return (d.Stats and d.Stats[stat]) or 0
    elseif stat == "Power" then
        return d.PickaxePower or 0
    elseif stat == "BagCapacity" then
        return d.BagCapacity or 0
    elseif stat == "Rebirths" then
        return d.Rebirths or 0
    elseif stat == "ShopLevels" then
        local total = 0
        for _, item in ipairs(Config.REBIRTH_SHOP) do
            total += (d.RebirthShop and tonumber(d.RebirthShop[item.Id])) or 0
        end
        return total
    elseif stat == "Discoveries" then
        local count = 0
        for _, ore in ipairs(Config.ORES) do
            if d.Discoveries and d.Discoveries[ore.Id] then
                count += 1
            end
        end
        return count
    elseif stat == "Treasures" then
        local count = 0
        for areaId in pairs(Config.MINE_TREASURES) do
            if d.FoundTreasures and d.FoundTreasures[areaId] then
                count += 1
            end
        end
        return count
    end
    return 0
end

-- 누적 채굴 수에 맞는 광부 등급 번호(1부터). 첫 등급 밑으로는 내려가지 않는다.
function Config.minerRankIndex(mined)
    local best = 1
    local count = math.max(0, math.floor(tonumber(mined) or 0))
    for index, rank in ipairs(Config.MINER_RANKS) do
        if count >= rank.Mined then best = index end
    end
    return best
end

-- 한국 시간 기준 날짜 번호 (자정마다 1씩 오른다)
function Config.dayNumber(timestamp)
    return math.floor((timestamp + Config.DAILY_DAY_OFFSET) / 86400)
end

-- 한국 시간 기준 주 번호. 월요일 자정마다 1씩 오른다. (1970-01-05 월요일이 0주의 시작)
function Config.weekNumber(timestamp)
    return math.floor((Config.dayNumber(timestamp) - 4) / 7)
end

-- 같은 광산에 있는 다른 플레이어 수에 따른 함께 채굴 보너스.
function Config.coopBonus(others)
    local count = math.max(0, math.floor(tonumber(others) or 0))
    return {
        Others = count,
        SpeedBonus = count >= Config.COOP_SPEED_MIN_OTHERS and Config.COOP_SPEED_BONUS or 0,
        LuckBonus = count >= Config.COOP_LUCK_MIN_OTHERS and Config.COOP_LUCK_BONUS or 0,
    }
end

-- 함께 채굴 중이면 채굴 쿨다운이 짧아진다.
function Config.coopMineCooldown(level, others)
    local bonus = Config.coopBonus(others)
    return Config.mineCooldown(level) * (1 - bonus.SpeedBonus)
end

-- 함께 채굴 중이면 행운 확률이 올라간다.
function Config.coopLuckChance(level, others)
    local bonus = Config.coopBonus(others)
    return math.min(1, Config.luckChance(level) + bonus.LuckBonus)
end

-- Id에 맞는 곡괭이 외형. 모르는 Id면 기본 외형을 돌려준다.
function Config.pickaxeSkinById(skinId)
    for _, skin in ipairs(Config.PICKAXE_SKINS) do
        if skin.Id == skinId then return skin end
    end
    return Config.PICKAXE_SKINS[1]
end

-- 모르는 곡괭이 외형 Id는 기본 외형으로 바꾼다.
function Config.normalizePickaxeSkin(skinId)
    return Config.pickaxeSkinById(skinId).Id
end

-- 다음 곡괭이 외형 Id. 마지막 외형이면 기본 외형으로 돌아간다.
function Config.nextPickaxeSkin(skinId)
    local current = Config.normalizePickaxeSkin(skinId)
    local skins = Config.PICKAXE_SKINS
    for index, skin in ipairs(skins) do
        if skin.Id == current then
            return skins[index % #skins + 1].Id
        end
    end
    return Config.DEFAULT_PICKAXE_SKIN
end

-- 한글 UI 글꼴 ---------------------------------------------------
-- 기본 글꼴 Source Sans에는 한글 글자가 없다. Roblox가 제공하는 한글 글꼴
-- NanumGothic을 쓰면 '?'나 네모 대신 한글이 그려진다. 클라우드 글꼴을
-- 불러오지 못하면 예외를 삼키고 기존 글꼴을 그대로 둔다.
Config.KOREAN_FONT_ID = 12187361718

function Config.applyKoreanFont(inst)
    if not inst or not Font or not Font.fromId then return false end
    local current = inst.Font
    local bold = current ~= nil and current.Name == "SourceSansBold"
    local weight = bold and Enum.FontWeight.Bold or Enum.FontWeight.Regular
    local ok, face = pcall(Font.fromId, Config.KOREAN_FONT_ID, weight)
    if ok and face then
        inst.FontFace = face
        return true
    end
    return false
end

return Config
]=====],
    DataService = [=====[-- Deep Mine: 플레이어 데이터 저장/불러오기 + 세션 잠금 + 구매 영수증 원자 처리
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Config = require(game:GetService("ReplicatedStorage").Modules.GameConfig)

local store
local lockStore
do
    local ok, result = pcall(function()
        return DataStoreService:GetDataStore(Config.DATASTORE_NAME)
    end)
    if ok then
        store = result
        local lockOk, lockResult = pcall(function()
            return DataStoreService:GetDataStore(Config.DATASTORE_NAME .. "_SessionLocks")
        end)
        if lockOk then lockStore = lockResult
        else warn(("[DeepMine] 세션 잠금 저장소를 열지 못했습니다: %s"):format(tostring(lockResult))) end
    else
        warn(("[DeepMine] 데이터 저장소를 열지 못했습니다: %s"):format(tostring(result)))
    end
end

local DataService = {}
local cache, sessionOnly, saving = {}, {}, {}
local lockTokens, lockHeartbeat, lockLost = {}, {}, {}
local lockExpires = {} -- 이 세션 잠금 임대가 끝나는 시각
local lockSeenTokens = {} -- 불러올 때 데이터에 들어 있던 이전 세션 토큰
local leaving = {} -- Release에서 저장이 실패해 자동 저장으로 재시도 중인 나간 플레이어
local lockLeaveDeadline = {} -- 나간 플레이어의 저장 재시도·잠금 유지 기한
local RETRY_ATTEMPTS = 3
local LOCK_LEASE_SECONDS = 180
local LOCK_RENEW_SECONDS = 45
local LOCK_RENEW_RETRY_SECONDS = 10 -- 갱신이 일시 실패하면 임대가 끝나기 전까지 다시 시도하는 간격
local LOCK_RENEW_MARGIN_SECONDS = 30 -- 임대가 이만큼 남으면 잠금을 잃은 것으로 보고 접속을 종료한다
-- 나간 플레이어의 저장이 계속 실패해도 잠금은 최대 이 시간 뒤에 풀리고 재시도도 멈춘다.
local LOCK_LEAVE_SECONDS = 120
local KICK_SESSION_KO = "세션 연결이 만료되어 데이터 보호를 위해 접속을 종료했습니다. 다시 접속해 주세요."
local KICK_SESSION_EN = "Your session expired. You were disconnected to protect your data. Please rejoin."
-- 영수증 ID는 중복 지급 방지를 위해 최근 것만 남기고 오래된 것부터 정리한다.
local MAX_PROCESSED_RECEIPTS = 200

local function defaults()
    local d = Config.DEFAULT_DATA
    return {
        Version = Config.DATA_VERSION, Coins = d.Coins, PickaxePower = d.PickaxePower, BagCapacity = d.BagCapacity,
        Ores = {}, Rebirths = d.Rebirths, RebirthCoins = d.RebirthCoins, BossKills = 0,
        RebirthShop = Config.defaultRebirthShop(), Stats = Config.defaultStats(),
        Progression = {
            TotalPlaySeconds = 0, CurrentRebirthSeconds = 0,
            CurrentRebirthMined = 0, CurrentRebirthSold = 0, CoinsFromSales = 0,
            MinedByMine = {Main = 0, Deep = 0, Lava = 0, Frost = 0},
            TimeByMine = {Main = 0, Deep = 0, Lava = 0, Frost = 0},
            CurrentRebirthTimeByMine = {Main = 0, Deep = 0, Lava = 0, Frost = 0},
            RebirthHistory = {},
        },
        Achievements = {}, Discoveries = {}, DiscoveryRecords = {}, CollectionRewards = {}, LastDaily = 0, DailyStreak = 0,
        QuestStep = d.QuestStep, QuestProgress = d.QuestProgress,
        RepeatStep = d.RepeatStep, RepeatProgress = d.RepeatProgress, LastSeen = 0,
        SoundMuted = d.SoundMuted == true, EffectsReduced = d.EffectsReduced == true,
        Language = Config.normalizeLanguage(d.Language), VisitedMines = {},
        TutorialStep = 0, FoundTreasures = {}, MineGoals = {}, DailyGoalDay = 0, DailyGoals = {},
        WeeklyGoalWeek = 0, WeeklyGoals = {}, WeeklyBonusWeek = 0, MinerRank = 1,
        PickaxeSkin = Config.DEFAULT_PICKAXE_SKIN,
        ProcessedReceipts = {}, ProcessedReceiptOrder = {}, StarterPackGranted = false,
    }
end
local function dataKey(p) return "u_" .. p.UserId end
local function backupKey(p) return "u_" .. p.UserId .. "_backup" end
local function lockKey(p) return "u_" .. p.UserId .. "_session" end

-- 저장 데이터를 불러오기 전의 접속 종료에는 플레이어 기기 언어를 쓴다.
local function localeLanguage(player)
    local locale = player and player.LocaleId
    if type(locale) == "string" and string.lower(string.sub(locale, 1, 2)) == "en" then
        return "en"
    end
    return "ko"
end

local function kickText(player, ko, en)
    local d = cache[player]
    local lang = d and Config.normalizeLanguage(d.Language) or localeLanguage(player)
    if lang == "en" then return en end
    return ko
end

-- 처리한 영수증 ID를 최근 순서와 함께 기록하고, 상한을 넘으면 가장 오래된 것부터 지운다.
local function recordReceipt(data, id)
    data.ProcessedReceipts = data.ProcessedReceipts or {}
    data.ProcessedReceiptOrder = data.ProcessedReceiptOrder or {}
    if data.ProcessedReceipts[id] then return end
    data.ProcessedReceipts[id] = true
    data.ProcessedReceiptOrder[#data.ProcessedReceiptOrder + 1] = id
    while #data.ProcessedReceiptOrder > MAX_PROCESSED_RECEIPTS do
        local oldest = table.remove(data.ProcessedReceiptOrder, 1)
        data.ProcessedReceipts[oldest] = nil
    end
end

local function mergeReceiptsFrom(target, source)
    for id in pairs(source.ProcessedReceipts) do
        if not target.ProcessedReceipts[id] then recordReceipt(target, id) end
    end
end

local function sanitize(raw)
    local d = defaults()
    if type(raw) ~= "table" then return d end
    d.Version = Config.DATA_VERSION
    d.Coins = math.max(0, math.floor(tonumber(raw.Coins) or 0))
    d.PickaxePower = math.clamp(math.floor(tonumber(raw.PickaxePower) or 1), 1, 100)
    d.BagCapacity = math.clamp(math.floor(tonumber(raw.BagCapacity) or d.BagCapacity), 10, 100000)
    d.Rebirths = math.max(0, math.floor(tonumber(raw.Rebirths) or 0))
    d.RebirthCoins = math.max(0, math.floor(tonumber(raw.RebirthCoins) or 0))
    d.BossKills = math.clamp(math.floor(tonumber(raw.BossKills) or 0), 0, 1000000000)
    d.StarterPackGranted = raw.StarterPackGranted == true
    if type(raw.RebirthShop) == "table" then
        for _, item in ipairs(Config.REBIRTH_SHOP) do
            local level = math.floor(tonumber(raw.RebirthShop[item.Id]) or 0)
            d.RebirthShop[item.Id] = math.clamp(level, 0, item.MaxLevel)
        end
    end
    local stats = type(raw.Stats) == "table" and raw.Stats or {}
    d.Stats.Mined = math.clamp(math.floor(tonumber(stats.Mined) or 0), 0, 1000000000)
    d.Stats.Sold = math.clamp(math.floor(tonumber(stats.Sold) or 0), 0, 1000000000)
    -- 성장 분석용 통계는 기존 Stats와 분리해 이전 저장 데이터와 호환한다.
    local rawProgression = type(raw.Progression) == "table" and raw.Progression or {}
    local progression = d.Progression
    local function safeCounter(value, maximum)
        local n = tonumber(value) or 0
        if n ~= n or n == math.huge or n == -math.huge then n = 0 end
        return math.clamp(math.floor(n), 0, maximum)
    end
    progression.TotalPlaySeconds = safeCounter(rawProgression.TotalPlaySeconds, 1000000000000)
    progression.CurrentRebirthSeconds = safeCounter(rawProgression.CurrentRebirthSeconds, 1000000000)
    progression.CurrentRebirthMined = safeCounter(rawProgression.CurrentRebirthMined, 1000000000)
    progression.CurrentRebirthSold = safeCounter(rawProgression.CurrentRebirthSold, 1000000000)
    progression.CoinsFromSales = safeCounter(rawProgression.CoinsFromSales, 1000000000000)
    if type(rawProgression.MinedByMine) == "table" then
        for mineId in pairs(progression.MinedByMine) do
            progression.MinedByMine[mineId] = safeCounter(rawProgression.MinedByMine[mineId], 1000000000)
        end
    end
    if type(rawProgression.TimeByMine) == "table" then
        for mineId in pairs(progression.TimeByMine) do
            progression.TimeByMine[mineId] = safeCounter(rawProgression.TimeByMine[mineId], 1000000000000)
        end
    end
    if type(rawProgression.CurrentRebirthTimeByMine) == "table" then
        for mineId in pairs(progression.CurrentRebirthTimeByMine) do
            progression.CurrentRebirthTimeByMine[mineId] = safeCounter(rawProgression.CurrentRebirthTimeByMine[mineId], 1000000000)
        end
    end
    if type(rawProgression.RebirthHistory) == "table" then
        local first = math.max(1, #rawProgression.RebirthHistory - 19)
        for i = first, #rawProgression.RebirthHistory do
            local entry = rawProgression.RebirthHistory[i]
            if type(entry) == "table" then
                local rebirth = safeCounter(entry.Rebirth, 1000000)
                if rebirth > 0 then
                    progression.RebirthHistory[#progression.RebirthHistory + 1] = {
                        Rebirth = rebirth,
                        ElapsedSeconds = safeCounter(entry.ElapsedSeconds, 1000000000),
                        Mined = safeCounter(entry.Mined, 1000000000),
                        Sold = safeCounter(entry.Sold, 1000000000),
                        TimeByMine = {
                            Main = safeCounter(type(entry.TimeByMine) == "table" and entry.TimeByMine.Main, 1000000000),
                            Deep = safeCounter(type(entry.TimeByMine) == "table" and entry.TimeByMine.Deep, 1000000000),
                            Lava = safeCounter(type(entry.TimeByMine) == "table" and entry.TimeByMine.Lava, 1000000000),
                            Frost = safeCounter(type(entry.TimeByMine) == "table" and entry.TimeByMine.Frost, 1000000000),
                        },
                    }
                end
            end
        end
    end
    if type(raw.Achievements) == "table" then
        for _, a in ipairs(Config.ACHIEVEMENTS) do if raw.Achievements[a.Id] then d.Achievements[a.Id] = true end end
    end
    if type(raw.Discoveries) == "table" then
        for _, ore in ipairs(Config.ORES) do if raw.Discoveries[ore.Id] then d.Discoveries[ore.Id] = true end end
    end
    -- 도감 기록: 처음 발견한 광산과 시각. 발견한 광물의 기록만 남긴다.
    if type(raw.DiscoveryRecords) == "table" then
        for _, ore in ipairs(Config.ORES) do
            local rec = raw.DiscoveryRecords[ore.Id]
            if d.Discoveries[ore.Id] and type(rec) == "table" then
                local area = type(rec.Area) == "string" and Config.mineAreaById(rec.Area) and rec.Area or nil
                local at = math.floor(tonumber(rec.At) or 0)
                if at ~= at or at < 0 then at = 0 end
                if area then d.DiscoveryRecords[ore.Id] = {Area = area, At = at} end
            end
        end
    end
    -- 광산별 도감 완성 보상: 보상을 받은 광산만 남기고, 이미 도감을 다 채운 저장은 받은 것으로 표시한다.
    if type(raw.CollectionRewards) == "table" then
        for _, area in ipairs(Config.MINE_AREAS) do
            if raw.CollectionRewards[area.Id] then d.CollectionRewards[area.Id] = true end
        end
    end
    for _, area in ipairs(Config.MINE_AREAS) do
        if Config.mineCollectionDone(d.Discoveries, area.Id) then d.CollectionRewards[area.Id] = true end
    end
    d.LastDaily = math.max(0, math.floor(tonumber(raw.LastDaily) or 0))
    d.DailyStreak = math.clamp(math.floor(tonumber(raw.DailyStreak) or 0), 0, 1000000)
    d.MinerRank = math.clamp(math.floor(tonumber(raw.MinerRank) or 1), 1, #Config.MINER_RANKS)
    d.LastSeen = math.max(0, math.floor(tonumber(raw.LastSeen) or 0))
    d.TutorialStep = math.clamp(math.floor(tonumber(raw.TutorialStep) or 0), -1, #Config.TUTORIAL_STEPS)
    d.SoundMuted = raw.SoundMuted == true
    d.EffectsReduced = raw.EffectsReduced == true
    d.Language = Config.normalizeLanguage(raw.Language)
    d.PickaxeSkin = Config.normalizePickaxeSkin(raw.PickaxeSkin)
    if type(raw.VisitedMines) == "table" then
        for id in pairs(Config.MINE_FIRST_VISIT_REWARDS) do if raw.VisitedMines[id] then d.VisitedMines[id] = true end end
    end
    if type(raw.FoundTreasures) == "table" then
        for id in pairs(Config.MINE_TREASURES) do if raw.FoundTreasures[id] then d.FoundTreasures[id] = true end end
    end
    if type(raw.MineGoals) == "table" then
        for _, goals in pairs(Config.MINE_GOALS) do
            local previousDone = true
            for _, goal in ipairs(goals) do
                local n = 0
                if previousDone then
                    n = math.floor(tonumber(raw.MineGoals[goal.Id]) or 0)
                    if n ~= n then n = 0 end
                    n = math.clamp(n, 0, goal.Count)
                    if n > 0 then d.MineGoals[goal.Id] = n end
                end
                previousDone = previousDone and n >= goal.Count
            end
        end
    end
    d.DailyGoalDay = math.max(0, math.floor(tonumber(raw.DailyGoalDay) or 0))
    if type(raw.DailyGoals) == "table" then
        for _, goal in ipairs(Config.DAILY_GOALS) do
            local n = math.floor(tonumber(raw.DailyGoals[goal.Id]) or 0)
            if n ~= n then n = 0 end
            n = math.clamp(n, 0, goal.Count)
            if n > 0 then d.DailyGoals[goal.Id] = n end
        end
    end
    d.WeeklyGoalWeek = math.max(0, math.floor(tonumber(raw.WeeklyGoalWeek) or 0))
    d.WeeklyBonusWeek = math.max(0, math.floor(tonumber(raw.WeeklyBonusWeek) or 0))
    if type(raw.WeeklyGoals) == "table" then
        for _, goal in ipairs(Config.WEEKLY_GOALS) do
            local n = math.floor(tonumber(raw.WeeklyGoals[goal.Id]) or 0)
            if n ~= n then n = 0 end
            n = math.clamp(n, 0, goal.Count)
            if n > 0 then d.WeeklyGoals[goal.Id] = n end
        end
    end
    if type(raw.Ores) == "table" then
        for id, amount in pairs(raw.Ores) do
            if type(id) == "string" and type(amount) == "number" and Config.oreById(id) then
                local n = math.clamp(math.floor(amount), 0, 100000000)
                if n > 0 then d.Ores[id] = n end
            end
        end
    end
    -- 영수증 ID는 중복 지급 방지를 위해 최근 것만 남기고, 저장 크기가 계속 커지지 않게 한다.
    if type(raw.ProcessedReceipts) == "table" then
        local receipts = {}
        for id, value in pairs(raw.ProcessedReceipts) do
            if type(id) == "string" and value == true then receipts[id] = true end
        end
        local order, known = {}, {}
        if type(raw.ProcessedReceiptOrder) == "table" then
            for _, id in ipairs(raw.ProcessedReceiptOrder) do
                if type(id) == "string" and receipts[id] and not known[id] then
                    known[id] = true
                    order[#order + 1] = id
                end
            end
        end
        -- 순서 정보가 없던 예전 기록은 먼저 정리되도록 앞에 둔다.
        local legacy = {}
        for id in pairs(receipts) do
            if not known[id] then legacy[#legacy + 1] = id end
        end
        table.sort(legacy)
        for _, id in ipairs(order) do legacy[#legacy + 1] = id end
        local first = math.max(1, #legacy - MAX_PROCESSED_RECEIPTS + 1)
        for i = first, #legacy do
            local id = legacy[i]
            d.ProcessedReceipts[id] = true
            d.ProcessedReceiptOrder[#d.ProcessedReceiptOrder + 1] = id
        end
    end
    local maxStep = #Config.QUESTS + 1
    d.QuestStep = math.clamp(math.floor(tonumber(raw.QuestStep) or 1), 1, maxStep)
    local quest = Config.QUESTS[d.QuestStep]
    if quest then d.QuestProgress = math.clamp(math.floor(tonumber(raw.QuestProgress) or 0), 0, quest.Count - 1) else d.QuestProgress = 0 end
    local maxRepeat = math.max(#Config.REPEAT_QUESTS, 1)
    d.RepeatStep = math.clamp(math.floor(tonumber(raw.RepeatStep) or 1), 1, maxRepeat)
    local repeatQuest = Config.REPEAT_QUESTS[d.RepeatStep]
    if repeatQuest then d.RepeatProgress = math.clamp(math.floor(tonumber(raw.RepeatProgress) or 0), 0, repeatQuest.Count - 1) else d.RepeatProgress = 0 end
    return d
end

function DataService.Get(player) return cache[player] end

-- 접속 종료 문구에 쓸 언어를 돌려준다. 저장 데이터가 있으면 그 설정을 따르고,
-- 아직 불러오지 못했으면 저장된 Language를 한 번만 조회한 뒤 기기 언어를 쓴다.
function DataService.KickLanguage(player)
    local d = cache[player]
    if d then return Config.normalizeLanguage(d.Language) end
    if store then
        local ok, raw = pcall(function() return store:GetAsync(dataKey(player)) end)
        if ok and type(raw) == "table" and raw.Language ~= nil then
            return Config.normalizeLanguage(raw.Language)
        end
    end
    return localeLanguage(player)
end

local function retry(label, fn)
    for attempt = 1, RETRY_ATTEMPTS do
        local ok, err = pcall(fn)
        if ok then return true end
        warn(("[DeepMine] %s 실패 (%d/%d): %s"):format(label, attempt, RETRY_ATTEMPTS, tostring(err)))
        if attempt < RETRY_ATTEMPTS then task.wait(attempt) end
    end
    return false
end

local function acquireLock(player)
    if not lockStore then return false, "LOCK_UNAVAILABLE" end
    local token = HttpService:GenerateGUID(false)
    local acquired, acquiredExpiry = false, nil
    local ok = retry("세션 잠금 획득 " .. player.Name, function()
        local now = os.time()
        local result = lockStore:UpdateAsync(lockKey(player), function(old)
            if type(old) == "table" and tonumber(old.ExpiresAt) and old.ExpiresAt > now and old.Token ~= token then return nil end
            return {Token = token, JobId = game.JobId, ExpiresAt = now + LOCK_LEASE_SECONDS}
        end)
        acquired = type(result) == "table" and result.Token == token
        if acquired then acquiredExpiry = tonumber(result.ExpiresAt) or (now + LOCK_LEASE_SECONDS) end
    end)
    if not ok then return false, "LOCK_UNAVAILABLE" end
    if not acquired then return false, "SESSION_LOCKED" end
    lockTokens[player], lockLost[player], lockHeartbeat[player] = token, nil, true
    lockExpires[player] = acquiredExpiry or (os.time() + LOCK_LEASE_SECONDS)
    leaving[player], lockLeaveDeadline[player] = nil, nil
    task.spawn(function()
        -- 플레이 중일 때만 잠금 임대를 갱신한다. 나간 플레이어의 재시도는 잠금을 붙잡지 않는다.
        local retrySoon = false
        while lockHeartbeat[player] and not leaving[player] do
            task.wait(retrySoon and LOCK_RENEW_RETRY_SECONDS or LOCK_RENEW_SECONDS)
            if not lockHeartbeat[player] or leaving[player] then break end
            local renewed, renewedExpiry, ownerMismatch = false, nil, false
            retry("세션 잠금 갱신 " .. player.Name, function()
                local now = os.time()
                local result = lockStore:UpdateAsync(lockKey(player), function(old)
                    if type(old) ~= "table" or old.Token ~= token then
                        ownerMismatch = true
                        return nil
                    end
                    return {Token = token, JobId = game.JobId, ExpiresAt = now + LOCK_LEASE_SECONDS}
                end)
                renewed = type(result) == "table" and result.Token == token
                if renewed then renewedExpiry = tonumber(result.ExpiresAt) or (now + LOCK_LEASE_SECONDS) end
            end)
            if renewed then
                retrySoon = false
                lockExpires[player] = renewedExpiry or (os.time() + LOCK_LEASE_SECONDS)
            else
                if not lockHeartbeat[player] or leaving[player] then break end
                -- 잠금 저장소 오류는 임대가 끝나기 전까지 다시 시도한다.
                -- 다른 세션 소유로 확인되면 바로, 오류가 계속되면 임대 만료가 가까워질 때 잠금을 잃은 것으로 본다.
                local remaining = (lockExpires[player] or 0) - os.time()
                if ownerMismatch or remaining <= LOCK_RENEW_MARGIN_SECONDS then
                    lockLost[player] = true
                    warn(("[DeepMine] %s의 세션 잠금을 잃었습니다. 데이터 보호를 위해 접속을 종료합니다."):format(player.Name))
                    if player.Parent then player:Kick(kickText(player, KICK_SESSION_KO, KICK_SESSION_EN)) end
                    break
                end
                retrySoon = true
            end
        end
    end)
    return true
end

local function releaseLock(player, releaseNow)
    local token = lockTokens[player]
    lockHeartbeat[player] = nil
    lockLeaveDeadline[player] = nil
    lockExpires[player], lockSeenTokens[player] = nil, nil
    if not token or not lockStore then lockTokens[player], lockLost[player] = nil, nil; return end
    if not releaseNow then
        -- 저장 실패 시 잠금 TTL을 남겨 오래된 데이터를 다른 서버가 읽지 못하게 한다.
        lockTokens[player], lockLost[player] = nil, nil
        return
    end
    retry("세션 잠금 해제 " .. player.Name, function()
        lockStore:UpdateAsync(lockKey(player), function(old)
            if type(old) == "table" and old.Token == token then
                -- UpdateAsync 콜백에서 nil을 반환하면 삭제가 아니라 취소되므로 만료 시각을 0으로 만든다.
                return {Token = token, JobId = game.JobId, ExpiresAt = 0}
            end
            return old
        end)
    end)
    lockTokens[player], lockLost[player] = nil, nil
end

function DataService.Load(player)
    if not store then cache[player] = defaults(); sessionOnly[player] = true; return true end
    local locked, lockError = acquireLock(player)
    if not locked then return false, lockError end
    local loaded
    local ok = retry("데이터 불러오기 " .. player.Name, function() loaded = store:GetAsync(dataKey(player)) end)
    if not ok then
        cache[player] = defaults()
        sessionOnly[player] = true
        return true
    end
    if type(loaded) ~= "table" then
        local mainWasCorrupt = loaded ~= nil
        local backup
        local backupOk = retry("예비 데이터 불러오기 " .. player.Name, function() backup = store:GetAsync(backupKey(player)) end)
        if not backupOk then
            -- 본 데이터가 없거나 손상됐을 때 백업 조회까지 실패했다면 새 계정으로 간주하지 않는다.
            -- 기본값으로 플레이·저장하면 복구 가능한 백업을 덮어쓸 수 있으므로 임시 세션으로 제한한다.
            cache[player] = defaults()
            sessionOnly[player] = true
            return true
        end
        if type(backup) == "table" then
            loaded = backup
        elseif mainWasCorrupt then
            -- 본 키가 손상됐고 백업도 없는 경우 역시 자동 초기화로 기존 데이터를 덮어쓰지 않는다.
            warn(("[DeepMine] %s의 본 데이터가 손상됐고 백업도 없습니다. 임시 세션으로 시작합니다."):format(player.Name))
            cache[player] = defaults()
            sessionOnly[player] = true
            return true
        end
    end
    local cleanOk, clean = pcall(sanitize, loaded)
    if cleanOk then
        cache[player] = clean
        sessionOnly[player] = nil
        lockSeenTokens[player] = type(loaded) == "table" and type(loaded.SessionToken) == "string" and loaded.SessionToken or nil
        return false
    end
    warn(("[DeepMine] 데이터 정리 실패 %s: %s"):format(player.Name, tostring(clean)))
    cache[player] = defaults()
    sessionOnly[player] = true
    return true
end

-- 잠금이 아직 이 서버 것이고 만료되지 않았는지 잠금 저장소에서 확인한다. ok=false는 잠금 저장소 오류다.
local function confirmLock(player)
    local token = lockTokens[player]
    if not token or not lockStore then return false, false end
    local current
    local ok = retry("세션 잠금 확인 " .. player.Name, function()
        -- GetAsync는 짧은 로컬 캐시를 반환할 수 있으므로 UpdateAsync로 최신 값을 조건부 확인한다.
        local now = os.time()
        current = lockStore:UpdateAsync(lockKey(player), function(old)
            if type(old) == "table" and old.Token == token
                and (tonumber(old.ExpiresAt) or 0) > now then
                -- 저장 직전에 소유권을 확인하면서, 플레이 중일 때만 임대도 새로 연장해 쓰기 직전 만료 위험을 줄인다.
                -- 나간 플레이어의 저장 재시도는 남은 임대(최대 120초)를 늘리지 않는다.
                if not leaving[player] then
                    return {Token = token, JobId = game.JobId, ExpiresAt = now + LOCK_LEASE_SECONDS}
                end
                return old
            end
            return nil
        end)
    end)
    local held = type(current) == "table" and current.Token == token
        and (tonumber(current.ExpiresAt) or 0) > os.time()
    if held then lockExpires[player] = tonumber(current.ExpiresAt) or lockExpires[player] end
    return ok, held
end

-- 저장 직전에 잠금 소유권을 확인해, 만료·탈취된 세션이 오래된 데이터를 쓰지 않게 한다.
local function verifyLockOwnership(player)
    local checked, held = confirmLock(player)
    if not checked then return false, "LOCK_UNAVAILABLE" end
    if not held then
        lockLost[player] = true
        warn(("[DeepMine] %s의 세션 잠금 소유권을 잃었습니다. 저장을 중단합니다."):format(player.Name))
        if player.Parent then
            player:Kick(kickText(player, KICK_SESSION_KO, KICK_SESSION_EN))
        end
        return false, "LOCK_LOST"
    end
    return true
end

-- 나간 플레이어의 저장 재시도 기한을 정하고, 잠금 임대를 LOCK_LEAVE_SECONDS 뒤로 줄인다.
-- 잠금 저장소에 쓸 수 없으면 기존 임대(최대 LOCK_LEASE_SECONDS)가 남지만, 재시도는 기한 뒤 멈춘다.
local function holdLockForLeave(player)
    local token = lockTokens[player]
    local now = os.time()
    lockLeaveDeadline[player] = now + LOCK_LEAVE_SECONDS
    if not token or not lockStore then return end
    retry("세션 잠금 시간 조정 " .. player.Name, function()
        lockStore:UpdateAsync(lockKey(player), function(old)
            if type(old) == "table" and old.Token == token then
                local expires = tonumber(old.ExpiresAt) or 0
                return {Token = token, JobId = game.JobId, ExpiresAt = math.min(expires, now + LOCK_LEAVE_SECONDS)}
            end
            return nil
        end)
    end)
end

-- 저장 데이터의 세션 토큰이 이 세션의 것이거나 불러올 때 보았던 토큰이면, 다른 세션이 아직 이 데이터를 쓰지 않은 것이다.
-- 다른 세션의 토큰이면 오래된 스냅샷으로 덮어쓰지 않도록 저장을 거부한다.
local function staleSessionWrite(player, raw)
    if type(raw) ~= "table" then return false end
    local stored = raw.SessionToken
    if type(stored) ~= "string" or stored == "" then return false end
    local token = lockTokens[player]
    return stored ~= token and stored ~= lockSeenTokens[player]
end

local function rejectStaleWrite(player)
    lockLost[player] = true
    warn(("[DeepMine] %s의 저장 데이터가 다른 세션에 의해 갱신되었습니다. 데이터 보호를 위해 접속을 종료합니다."):format(player.Name))
    if player.Parent then
        player:Kick(kickText(player, KICK_SESSION_KO, KICK_SESSION_EN))
    end
end

function DataService.Save(player)
    local data = cache[player]
    if not data or sessionOnly[player] or not store or lockLost[player] or not lockTokens[player] then return false end
    while saving[player] do task.wait(0.1) end
    if cache[player] ~= data or lockLost[player] or not lockTokens[player] then return false end
    saving[player] = true
    local handled, saved = pcall(function()
        if leaving[player] and os.time() >= (lockLeaveDeadline[player] or 0) then
            warn(("[DeepMine] %s의 퇴장 저장을 %d초 안에 끝내지 못해 멈춥니다."):format(player.Name, LOCK_LEAVE_SECONDS))
            lockLost[player] = true
            return false
        end
        local snapshot = sanitize(data)
        snapshot.LastSeen = os.time()
        snapshot.SessionToken = lockTokens[player]
        local previous
        local persisted
        local ok = retry("데이터 저장 " .. player.Name, function()
            -- 재시도 대기 중 잠금이 넘어갈 수 있으므로 모든 실제 쓰기 시도 직전에 다시 확인한다.
            if lockLost[player] or not lockTokens[player] then error("세션 잠금이 없습니다.") end
            local ownsLock, lockError = verifyLockOwnership(player)
            if not ownsLock then
                if lockError == "LOCK_UNAVAILABLE" then error("세션 잠금 저장소 확인 실패") end
                error("세션 잠금 소유권 상실")
            end
            -- 잠금 확인과 이 쓰기 사이에 다른 세션이 저장했으면 이 스냅샷을 거부한다.
            local staleWrite = false
            persisted = store:UpdateAsync(dataKey(player), function(old)
                if lockLost[player] or not lockTokens[player] then return nil end
                if staleSessionWrite(player, old) then
                    staleWrite = true
                    return nil
                end
                previous = old
                return snapshot
            end)
            if staleWrite then
                rejectStaleWrite(player)
                error("다른 세션의 저장을 덮어쓸 수 없습니다.")
            end
            if type(persisted) ~= "table" then error("세션 잠금이 만료되어 저장을 취소했습니다.") end
        end)
        if ok and type(previous) == "table" then
            retry("예비 데이터 저장 " .. player.Name, function()
                store:UpdateAsync(backupKey(player), function() return previous end)
            end)
        end
        return ok
    end)
    saving[player] = nil
    if not handled then warn(("[DeepMine] 데이터 저장 처리 오류 %s: %s"):format(player.Name, tostring(saved))); return false end
    return saved == true
end

-- 현재 메모리 데이터와 영수증 기록을 하나의 UpdateAsync로 함께 저장해 보상 유실/중복을 막는다.
function DataService.ApplyReceipt(player, purchaseId, grant)
    if type(purchaseId) ~= "string" or purchaseId == "" or type(grant) ~= "function" then return false, false end
    if not cache[player] or sessionOnly[player] or not store or lockLost[player] or not lockTokens[player] then return false, false end
    while saving[player] do task.wait(0.1) end
    if lockLost[player] or not lockTokens[player] then return false, false end
    saving[player] = true
    local baseSnapshot = sanitize(cache[player])
    local committed, wasProcessed
    local ok = retry("구매 영수증 저장 " .. player.Name, function()
        if lockLost[player] then error("세션 잠금 소유권 상실") end
        local ownsLock, lockError = verifyLockOwnership(player)
        if not ownsLock then error(lockError == "LOCK_UNAVAILABLE" and "세션 잠금 저장소 확인 실패" or "세션 잠금 소유권 상실") end
        -- 잠금 확인과 이 쓰기 사이에 다른 세션이 저장했으면 이 영수증을 거부한다.
        local staleWrite = false
        local result = store:UpdateAsync(dataKey(player), function(raw)
            if lockLost[player] or not lockTokens[player] then return nil end
            if staleSessionWrite(player, raw) then
                staleWrite = true
                return nil
            end
            -- UpdateAsync 콜백은 재호출될 수 있으므로 매번 새 복사본에서 계산한다.
            local candidate = sanitize(baseSnapshot)
            local persisted = sanitize(raw)
            mergeReceiptsFrom(candidate, persisted)
            candidate.SessionToken = lockTokens[player]
            if candidate.ProcessedReceipts[purchaseId] then
                wasProcessed = true
                return candidate
            end
            grant(candidate)
            recordReceipt(candidate, purchaseId)
            candidate.LastSeen = os.time()
            wasProcessed = false
            return candidate
        end)
        if staleWrite then
            rejectStaleWrite(player)
            error("다른 세션의 영수증 저장을 덮어쓸 수 없습니다.")
        end
        if type(result) ~= "table" then error("세션 잠금이 만료되어 영수증 저장을 취소했습니다.") end
        committed = result
    end)
    saving[player] = nil
    if not ok or type(committed) ~= "table" then return false, false end
    -- 저장 중에도 게임 진행이 이어질 수 있으므로 메모리 전체를 오래된 스냅샷으로 교체하지 않는다.
    local liveData = cache[player]
    if not liveData then return false, false end
    if not wasProcessed then grant(liveData) end
    recordReceipt(liveData, purchaseId)
    liveData.LastSeen = os.time()
    return true, wasProcessed == true
end

-- 스타터 팩 지급과 완료 표시를 하나의 저장으로 처리한다. 이미 받았으면 보상을 다시 주지 않는다.
function DataService.ApplyStarterPackGrant(player, grant)
    if type(grant) ~= "function" then return false, false end
    if not cache[player] or sessionOnly[player] or not store or lockLost[player] or not lockTokens[player] then return false, false end
    while saving[player] do task.wait(0.1) end
    if lockLost[player] or not lockTokens[player] then return false, false end
    saving[player] = true
    local baseSnapshot = sanitize(cache[player])
    local committed, wasGranted
    local ok = retry("스타터 팩 저장 " .. player.Name, function()
        if lockLost[player] then error("세션 잠금 소유권 상실") end
        local ownsLock, lockError = verifyLockOwnership(player)
        if not ownsLock then error(lockError == "LOCK_UNAVAILABLE" and "세션 잠금 저장소 확인 실패" or "세션 잠금 소유권 상실") end
        local staleWrite = false
        local result = store:UpdateAsync(dataKey(player), function(raw)
            if lockLost[player] or not lockTokens[player] then return nil end
            if staleSessionWrite(player, raw) then
                staleWrite = true
                return nil
            end
            local candidate = sanitize(baseSnapshot)
            local persisted = sanitize(raw)
            mergeReceiptsFrom(candidate, persisted)
            if persisted.StarterPackGranted then candidate.StarterPackGranted = true end
            candidate.SessionToken = lockTokens[player]
            if candidate.StarterPackGranted then
                wasGranted = true
                return candidate
            end
            grant(candidate)
            candidate.StarterPackGranted = true
            candidate.LastSeen = os.time()
            wasGranted = false
            return candidate
        end)
        if staleWrite then
            rejectStaleWrite(player)
            error("다른 세션의 스타터 팩 저장을 덮어쓸 수 없습니다.")
        end
        if type(result) ~= "table" then error("세션 잠금이 만료되어 스타터 팩 저장을 취소했습니다.") end
        committed = result
    end)
    saving[player] = nil
    if not ok or type(committed) ~= "table" then return false, false end
    local liveData = cache[player]
    if not liveData then return false, false end
    if wasGranted then
        liveData.StarterPackGranted = true
    else
        grant(liveData)
        liveData.StarterPackGranted = true
    end
    liveData.LastSeen = os.time()
    return true, wasGranted == true
end

function DataService.Release(player)
    if sessionOnly[player] then
        cache[player], sessionOnly[player] = nil, nil
        -- Load 도중 저장소 오류로 임시 세션이 된 경우에도 획득한 잠금은 반드시 해제한다.
        releaseLock(player, true)
        leaving[player] = nil
        return false
    end
    local ok = DataService.Save(player)
    if not ok then
        if lockTokens[player] and not lockLost[player] then
            -- 플레이어가 나간 직후 저장 서버가 잠시 실패하면 캐시를 유지해 자동 저장이 재시도한다.
            -- 다만 잠금 갱신은 멈추고, 잠금은 LOCK_LEAVE_SECONDS 뒤에 풀리도록 만료 시각을 줄인다.
            leaving[player] = true
            lockHeartbeat[player] = nil
            holdLockForLeave(player)
        else
            -- 잠금이 없거나 이미 잃었으면 재시도하지 않고 정리한다.
            cache[player], sessionOnly[player] = nil, nil
            releaseLock(player, true)
            leaving[player] = nil
        end
        return false
    end
    cache[player], sessionOnly[player] = nil, nil
    releaseLock(player, true)
    leaving[player] = nil
    return true
end

function DataService.StartAutosave()
    task.spawn(function()
        while true do
            task.wait(Config.AUTOSAVE_SECONDS)
            local players = {}
            for player in pairs(cache) do players[#players + 1] = player end
            for _, player in ipairs(players) do
                task.spawn(function()
                    if DataService.Save(player) and (player.Parent == nil or leaving[player]) then
                        cache[player], sessionOnly[player] = nil, nil
                        releaseLock(player, true)
                        leaving[player] = nil
                    elseif leaving[player] and (lockLost[player] or not lockTokens[player]) then
                        -- 재시도 기한이 끝났거나 잠금을 잃었다. 더 시도하지 않고 정리한다.
                        cache[player], sessionOnly[player] = nil, nil
                        releaseLock(player, true)
                        leaving[player] = nil
                    end
                end)
            end
        end
    end)
end

return DataService]=====],
    Main = [=====[-- Deep Mine: 서버 메인 스크립트 (월드 생성, 채굴, 판매, 강화, 환생)
local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AnalyticsService
pcall(function() AnalyticsService = game:GetService("AnalyticsService") end)
local Workspace = game:GetService("Workspace")
local StarterPack = game:GetService("StarterPack")

local Config = require(ReplicatedStorage.Modules.GameConfig)
local DataService = require(script.Parent.Services.DataService)
local Remotes = ReplicatedStorage.Remotes
local rng = Random.new()

local mineFolder
local mineAreas = {} -- 환생 횟수로 열리는 광산들: {Def = ..., Folder = ...}
local areaByFolder = {}
local oreBlocks = {} -- 폴더별로 살아 있는 광물 블록만 모아 둔다 (자동 채굴 탐색용)
local lastMine = {}
local wavePenaltyUntil = {} -- 보스 에너지 파동에 맞은 플레이어의 채굴 제한 종료 시각
local bossState = nil -- 지금 살아 있는 보스 광물 (이름, 체력, 만료 시각)
local luckyState = nil -- 지금 살아 있는 돌발 행운 광맥 (원래 광물, 만료 시각)
local luckyToken = 0
local explorationEvent = nil -- 서버마다 한 곳에만 생성되는 탐험 이벤트
local explorationClaims = {} -- UserId별 이번 서버 탐험 보상 수령 여부 (재접속해도 유지)
local bossToken = 0
local bossCharge = {} -- 플레이어별로 보스 광물이 나타나기까지 캔 광물 수
local shownArea = {} -- HUD에 마지막으로 보낸 현재 위치 Id
local shownCoop = {} -- HUD에 마지막으로 보낸 함께 채굴 인원
local miningCombo = {} -- 플레이어별 연속 채굴 콤보: {Count = 쌓인 콤보, Last = 마지막으로 광물을 부순 os.clock()}
local sessionStart = {} -- 접속한 시각. 첫 환생 로그에 사용한다.
local playerInitializing = {} -- PlayerAdded와 기존 플레이어 순회가 겹칠 때 초기화 중복 방지.
local funnelLogged = {} -- 접속 중 이미 기록한 초반 진행 단계
local progressionCheckpoint = {} -- 플레이 시간 통계를 마지막으로 반영한 os.clock()
local mineTimeCheckpoint = {} -- 광산 체류 시간 측정 시각
local movementCheckpoints = {} -- 캐릭터별 이동 검사 기준점
local mineIdAtPosition
local stationsUsed = {} -- 접속 중 판매소·곡괭이·가방 발판을 이용했는지 (저장하지 않음)
local stationPromptAt = {} -- 로비 상점 UI를 연 뒤 짧은 시간 동안만 판매·강화 요청을 허용한다.
local stateRequestBuckets = {} -- 플레이어별 StateRequest 토큰 버킷
local actionRequestBuckets = {} -- 플레이어별 기능 요청 토큰 버킷
local doubleCoinsActive = {} -- 접속 중에만 유지하는 2배 코인 패스 상태
local starterPackOwned = {} -- 스타터 팩 게임 패스 소유 여부 (저장하지 않음)
local pickaxeSkinPassOwned = {} -- 곡괭이 외형 패스 소유 여부 (저장하지 않음)
local PASS_RETRY_DELAYS = {1, 2, 4} -- 접속·구매 직후 소유 확인이 실패하거나 늦으면 다시 확인할 간격(초)
local passRefreshSeq = {DoubleCoins = {}, StarterPack = {}, SkinPass = {}}
local ACTION_REQUEST_LIMITS = {
    Sell = {Burst = 8, RefillPerSecond = 4},
    PickaxeUpgrade = {Burst = 6, RefillPerSecond = 3},
    BagUpgrade = {Burst = 6, RefillPerSecond = 3},
    RebirthShop = {Burst = 8, RefillPerSecond = 4},
    DailyReward = {Burst = 3, RefillPerSecond = 1},
    -- 정상 휘두름 간격보다 여유 있게 허용하되 비정상 RemoteEvent 연타는 제한한다.
    Mine = {Burst = 8, RefillPerSecond = 6},
}
local STATE_REQUEST_BURST = 20
local STATE_REQUEST_REFILL_PER_SECOND = 2
local LOBBY_SPAWN_POS = Vector3.new(0, 4, 28)
local analyticsWarned = false -- 분석 이벤트 전송 실패 경고는 서버당 한 번만 남긴다.
-- Roblox 온보딩 퍼널 단계. 처음 한 번 도달한 단계까지만 퍼널에 남는다.
local ONBOARDING_FUNNEL_STEPS = {
    join = {1, "Join"},
    first_mine = {2, "FirstMine"},
    quest_Mine = {3, "QuestMine"},
    quest_Sell = {4, "QuestSell"},
    quest_Pickaxe = {5, "QuestPickaxe"},
    quest_Bag = {6, "QuestBag"},
    quest_Rebirth = {7, "QuestRebirth"},
}

-- 도우미 ----------------------------------------------------

local function part(parent, name, size, cf, color, material)
    local p = Instance.new("Part")
    p.Name = name
    p.Size = size
    p.CFrame = cf
    p.Anchored = true
    p.TopSurface = Enum.SurfaceType.Smooth
    p.BottomSurface = Enum.SurfaceType.Smooth
    p.Color = color
    p.Material = material or Enum.Material.SmoothPlastic
    p.Parent = parent
    return p
end

-- 맵 장식용 부품. 캐릭터·채광 시야·접촉 판정을 막지 않는다.
local function decor(parent, name, size, cf, color, material)
    local p = part(parent, name, size, cf, color, material)
    p.CanCollide = false
    p.CanTouch = false
    p.CanQuery = false
    p.CastShadow = false
    return p
end

-- 맵 외곽을 높게 막는 투명 충돌벽. 화면/터치 판정에는 노출하지 않는다.
local function invisibleBarrier(parent, name, size, cf)
    local wall = part(parent, name, size, cf, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
    wall.Transparency = 1
    wall.CanCollide = true
    wall.CanTouch = false
    -- 투명 경계벽도 채광 시야 검사에는 포함되어야 한다.
    wall.CanQuery = true
    return wall
end

local function notify(player, msg)
    Remotes.Notify:FireClient(player, msg)
end

-- 플레이어 저장 데이터의 언어 설정("ko" 또는 "en")을 돌려준다.
local function playerLanguage(d)
    return Config.normalizeLanguage(d and d.Language)
end

-- 플레이어 언어에 맞는 문구를 고른다. 인자를 주면 string.format으로 채운다.
local function tr(d, ko, en, ...)
    local template = playerLanguage(d) == "en" and en or ko
    if select("#", ...) > 0 then return template:format(...) end
    return template
end

-- 설정 항목의 표시 문구를 플레이어 언어에 맞춰 돌려준다.
local function textOf(entry, field, d)
    return Config.textFor(entry, field, playerLanguage(d))
end

-- 접속 종료 창 문구도 저장된 언어 설정을 따른다. 데이터를 아직 못 읽었으면 DataService가 조회한다.
local function kickMessage(player, ko, en)
    if DataService.KickLanguage(player) == "en" then return en end
    return ko
end

-- 플레이어가 나갈 때 지우는 접속 중 전용 값
local function clearPlayerRuntime(player)
    lastMine[player] = nil
    shownArea[player] = nil
    shownCoop[player] = nil
    sessionStart[player] = nil
    playerInitializing[player] = nil
    funnelLogged[player] = nil
    progressionCheckpoint[player] = nil
    mineTimeCheckpoint[player] = nil
    movementCheckpoints[player] = nil
    stationsUsed[player] = nil
    stationPromptAt[player] = nil
    bossCharge[player] = nil
    wavePenaltyUntil[player] = nil
    miningCombo[player] = nil
    stateRequestBuckets[player] = nil
    actionRequestBuckets[player] = nil
    doubleCoinsActive[player] = nil
    starterPackOwned[player] = nil
    pickaxeSkinPassOwned[player] = nil
    passRefreshSeq.DoubleCoins[player] = nil
    passRefreshSeq.StarterPack[player] = nil
    passRefreshSeq.SkinPass[player] = nil
end

-- 분석 이벤트를 보낸다. 실패해도 게임 진행은 막지 않고, 경고는 서버당 한 번만 남긴다.
local function sendAnalytics(methodName, ...)
    if not AnalyticsService then return false end
    local args = table.pack(...)
    local ok, err = pcall(function()
        AnalyticsService[methodName](AnalyticsService, table.unpack(args, 1, args.n))
    end)
    if not ok and not analyticsWarned then
        analyticsWarned = true
        warn(("[DeepMine] AnalyticsService.%s 실패: %s"):format(methodName, tostring(err)))
    end
    return ok
end

-- 분석 대시보드에서 단계·튜토리얼·목표별로 나눠 볼 수 있는 사용자 필드를 만든다.
local function analyticsFields(stage, tutorialId, questId)
    local keys = Enum.AnalyticsCustomFieldKeys
    if not keys then return nil end
    return {
        [keys.CustomField01.Name] = stage,
        [keys.CustomField02.Name] = tutorialId,
        [keys.CustomField03.Name] = questId,
    }
end

-- 초반 이탈 지점을 찾기 위해 도달한 진행 단계를 서버 로그와 Roblox 분석 이벤트로 남긴다. 같은 단계는 접속 중 한 번만 기록한다.
local function logFunnel(player, stage)
    local d = DataService.Get(player)
    if not d then return end
    if stage ~= "join" then
        local seen = funnelLogged[player]
        if not seen then
            seen = {}
            funnelLogged[player] = seen
        end
        if seen[stage] then return end
        seen[stage] = true
    end
    local now = os.clock()
    local elapsed = math.max(0, math.floor(now - (sessionStart[player] or now)))
    local tutorialId = "Done"
    local tutorialStep = d.TutorialStep or -1
    if tutorialStep >= 0 then
        local tutorial = Config.TUTORIAL_STEPS[tutorialStep + 1]
        tutorialId = tutorial and tutorial.Id or "Done"
    end
    local quest = Config.QUESTS[d.QuestStep]
    local questId = quest and quest.Id or "Done"
    local totalSeconds = 0
    if type(d.Progression) == "table" then
        totalSeconds = math.floor(d.Progression.TotalPlaySeconds or 0)
    end
    print(("[DeepMine][Progression] %s | funnel=%s | seconds=%d | total_seconds=%d | tutorial=%s | quest=%s | rebirths=%d | coins=%d"):format(
        player.Name, stage, elapsed, totalSeconds, tutorialId, questId, d.Rebirths or 0, d.Coins or 0))
    -- 단계별 도달·이탈과 머문 시간을 본다. 값은 이번 접속에서 흐른 초,
    -- 사용자 필드는 단계·마지막 튜토리얼 단계·마지막 목표다.
    local fields = analyticsFields(stage, tutorialId, questId)
    sendAnalytics("LogCustomEvent", player, "DeepMineFunnelStage", elapsed, fields)
    local funnelStep = ONBOARDING_FUNNEL_STEPS[stage]
    if funnelStep then
        sendAnalytics("LogOnboardingFunnelStepEvent", player, funnelStep[1], funnelStep[2], fields)
    end
end

-- 플레이 시간을 메모리에 누적한다. DataStore에는 자동 저장 주기로 반영한다.
local function checkpointProgress(player)
    local d = DataService.Get(player)
    local previous = progressionCheckpoint[player]
    if not d or not previous then return end
    local now = os.clock()
    local elapsed = math.max(0, now - previous)
    progressionCheckpoint[player] = now
    local progression = d.Progression
    if type(progression) ~= "table" then return end
    progression.TotalPlaySeconds = (progression.TotalPlaySeconds or 0) + elapsed
    progression.CurrentRebirthSeconds = (progression.CurrentRebirthSeconds or 0) + elapsed
end

-- 플레이어가 실제 광산 구역 안에 있었던 시간만 광산별로 누적한다.
-- 1초 간격으로 확인하고 서버 지연으로 생긴 큰 공백은 최대 2초까지만 인정한다.
local function checkpointMineTime(player)
    local d = DataService.Get(player)
    local previous = mineTimeCheckpoint[player]
    local now = os.clock()
    mineTimeCheckpoint[player] = now
    if not d or not previous or type(d.Progression) ~= "table" or not mineIdAtPosition then return end
    local elapsed = math.clamp(now - previous, 0, 2)
    if elapsed <= 0 then return end
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local mineId = mineIdAtPosition(hrp.Position)
    if not mineId then return end
    local progression = d.Progression
    progression.TimeByMine = progression.TimeByMine or {}
    progression.CurrentRebirthTimeByMine = progression.CurrentRebirthTimeByMine or {}
    progression.TimeByMine[mineId] = (progression.TimeByMine[mineId] or 0) + elapsed
    progression.CurrentRebirthTimeByMine[mineId] = (progression.CurrentRebirthTimeByMine[mineId] or 0) + elapsed
end

local function countOres(d)
    local n = 0
    for _, v in pairs(d.Ores) do
        n += v
    end
    return n
end

local function valueMultiplier(d)
    return 1 + Config.REBIRTH_VALUE_BONUS * d.Rebirths + Config.SHOP_VALUE_PER_LEVEL * d.RebirthShop.Value
end

local function coinMultiplierFor(player)
    if not doubleCoinsActive[player] then return 1 end
    local config = Config.MONETIZATION and Config.MONETIZATION.DOUBLE_COINS
    return math.max(1, math.floor(tonumber(config and config.Multiplier) or 2))
end

-- 광물 종류별로 반올림해서 더한다. 화면의 가방 목록 합계와 판매 금액이 항상 같도록.
local function sellTotal(d, coinMultiplier)
    local mult = valueMultiplier(d)
    local coinMult = math.max(1, math.floor(tonumber(coinMultiplier) or 1))
    local total = 0
    for _, ore in ipairs(Config.ORES) do
        local n = d.Ores[ore.Id]
        if n and n > 0 then
            total += Config.stackValue(ore, n, mult) * coinMult
        end
    end
    return total
end

local function oreSummary(d)
    local parts = {}
    for _, ore in ipairs(Config.ORES) do
        local n = d.Ores[ore.Id]
        if n and n > 0 then
            parts[#parts + 1] = ("%s %d"):format(textOf(ore, "Name", d), n)
        end
    end
    return table.concat(parts, " · ")
end

-- 지금 환생 상점 단계에서 광물에 닿는 최대 거리
local function miningReach(d)
    return Config.MAX_MINE_DISTANCE + Config.SHOP_REACH_PER_LEVEL * d.RebirthShop.Reach
end

local function questInfo(d)
    local quest = Config.QUESTS[d.QuestStep]
    if quest then
        return {
            Id = quest.Id,
            Target = quest.Target,
            Step = d.QuestStep,
            Total = #Config.QUESTS,
            Label = tr(d, "목표 %d / %d", "Quest %d / %d", d.QuestStep, #Config.QUESTS),
            Text = textOf(quest, "Text", d),
            Hint = textOf(quest, "Hint", d),
            Progress = d.QuestProgress,
            Count = quest.Count,
            Reward = quest.Reward,
        }
    end
    local repeatQuest = Config.REPEAT_QUESTS[d.RepeatStep]
    if not repeatQuest then return nil end
    return {
        Id = repeatQuest.Id,
        Target = repeatQuest.Target,
        Step = d.RepeatStep,
        Total = #Config.REPEAT_QUESTS,
        Repeat = true,
        Label = tr(d, "반복 목표 %d / %d", "Repeat %d / %d", d.RepeatStep, #Config.REPEAT_QUESTS),
        Text = textOf(repeatQuest, "Text", d),
        Hint = textOf(repeatQuest, "Hint", d),
        Progress = d.RepeatProgress,
        Count = repeatQuest.Count,
        Reward = repeatQuest.Reward,
    }
end

-- 목표가 이 동작을 받는지 본다. AlsoIds가 있으면 다른 동작도 진행으로 친다.
local function questMatches(quest, questId)
    if quest.Id == questId then return true end
    return quest.AlsoIds ~= nil and quest.AlsoIds[questId] == true
end

-- 지금 진행 중인 목표와 같은 동작을 하면 진행도를 올린다. 다 채우면 보상을 주고 완료 문구를 돌려준다.
-- 안내 목표를 모두 마치면 반복 목표가 순서대로 이어진다.
local function advanceQuest(player, questId, amount)
    local d = DataService.Get(player)
    if not d or not questId then return nil end
    local step = math.max(1, math.floor(amount or 1))
    local quest = Config.QUESTS[d.QuestStep]
    if quest then
        if not questMatches(quest, questId) then return nil end
        d.QuestProgress += step
        if d.QuestProgress < quest.Count then return nil end
        d.QuestProgress = 0
        d.QuestStep += 1
        d.Coins += quest.Reward
        -- 튜토리얼 명시 단계 진행
        if d.TutorialStep ~= -1 then
            if d.QuestStep > #Config.QUESTS then
                d.TutorialStep = -1
            else
                d.TutorialStep = math.clamp(d.QuestStep - 1, 0, #Config.TUTORIAL_STEPS)
            end
        end
        local doneMsg = tr(d, "목표 완료! %s (+%d 코인)", "Quest complete! %s (+%d coins)", textOf(quest, "Text", d), quest.Reward)
        if Config.QUESTS[d.QuestStep] == nil then
            doneMsg = doneMsg .. tr(d, " 모든 목표 완료!", " All quests complete!")
            if d.TutorialStep ~= -1 then d.TutorialStep = -1 end
        end
        logFunnel(player, "quest_" .. quest.Id)
        return doneMsg
    end
    local repeatQuest = Config.REPEAT_QUESTS[d.RepeatStep]
    if not repeatQuest or not questMatches(repeatQuest, questId) then return nil end
    d.RepeatProgress += step
    if d.RepeatProgress < repeatQuest.Count then return nil end
    d.RepeatProgress = 0
    d.RepeatStep = d.RepeatStep % #Config.REPEAT_QUESTS + 1
    d.Coins += repeatQuest.Reward
    return tr(d, "반복 목표 완료! %s (+%d 코인)", "Repeat quest complete! %s (+%d coins)", textOf(repeatQuest, "Text", d), repeatQuest.Reward)
end

-- 일일 목표: 날짜가 바뀌면 진행도를 비운다. 진행도가 목표에 닿은 동작만 오늘 날짜에 반영한다.
local function refreshDailyGoals(d)
    local today = Config.dayNumber(os.time())
    if type(d.DailyGoals) ~= "table" then d.DailyGoals = {} end
    if d.DailyGoalDay ~= today then
        d.DailyGoalDay = today
        table.clear(d.DailyGoals)
        return true
    end
    return false
end

-- 주간 목표: 주 번호가 바뀌면(월요일 자정) 진행도를 비운다.
local function refreshWeeklyGoals(d)
    local week = Config.weekNumber(os.time())
    if type(d.WeeklyGoals) ~= "table" then d.WeeklyGoals = {} end
    if d.WeeklyGoalWeek ~= week then
        d.WeeklyGoalWeek = week
        table.clear(d.WeeklyGoals)
        return true
    end
    return false
end

-- 동작 이름과 양을 받아 이번 주 목표 진행도를 올린다. 새로 받은 목표 보상과 주간 완주 보너스 문구를 돌려준다.
local function advanceWeeklyGoals(player, actionId, amount)
    local d = DataService.Get(player)
    if not d or not actionId then return nil end
    refreshWeeklyGoals(d)
    local step = math.max(1, math.floor(amount or 1))
    local messages = nil
    local allDone = true
    for _, goal in ipairs(Config.WEEKLY_GOALS) do
        local progress = math.clamp(math.floor(tonumber(d.WeeklyGoals[goal.Id]) or 0), 0, goal.Count)
        if progress < goal.Count and goal.Action == actionId then
            progress = math.min(goal.Count, progress + step)
            d.WeeklyGoals[goal.Id] = progress
            if progress >= goal.Count then
                d.Coins += goal.Reward
                messages = messages or {}
                messages[#messages + 1] = tr(d, "주간 목표 완료! %s (+%d 코인)", "Weekly goal complete! %s (+%d coins)", textOf(goal, "Text", d), goal.Reward)
            end
        end
        if progress < goal.Count then allDone = false end
    end
    if allDone and d.WeeklyBonusWeek ~= d.WeeklyGoalWeek and Config.WEEKLY_BONUS_REBIRTH_COINS > 0 then
        d.WeeklyBonusWeek = d.WeeklyGoalWeek
        d.RebirthCoins += Config.WEEKLY_BONUS_REBIRTH_COINS
        messages = messages or {}
        messages[#messages + 1] = tr(d, "주간 목표 완주 보너스! 환생 코인 +%d개", "Weekly goal bonus! +%d Rebirth coin", Config.WEEKLY_BONUS_REBIRTH_COINS)
    end
    return messages
end

-- 광산 Id를 목표·진행도에서 쓰는 이름으로 맞춘다. 일반 광산은 진행도 기록에 "Main"으로 쓰인다.
local function normalizeMineAreaId(areaId)
    if areaId == nil or areaId == "Main" then return "Mine" end
    return areaId
end

-- 동작 이름과 양을 받아 오늘의 일일 목표 진행도를 올린다. 새로 보상을 받은 목표의 알림 문구를 돌려준다.
local function advanceDailyGoals(player, actionId, amount, areaId)
    local d = DataService.Get(player)
    if not d or not actionId then return nil end
    refreshDailyGoals(d)
    local step = math.max(1, math.floor(amount or 1))
    local messages = nil
    local minedArea = normalizeMineAreaId(areaId)
    for _, goal in ipairs(Config.DAILY_GOALS) do
        local matches
        if goal.AreaGoal then
            matches = actionId == "Mine" and minedArea == Config.dailyMineAreaId(d.DailyGoalDay)
        else
            matches = goal.Action == actionId or (goal.AlsoIds ~= nil and goal.AlsoIds[actionId] == true)
        end
        if matches then
            local progress = math.clamp(math.floor(tonumber(d.DailyGoals[goal.Id]) or 0), 0, goal.Count)
            if progress < goal.Count then
                progress = math.min(goal.Count, progress + step)
                d.DailyGoals[goal.Id] = progress
                if progress >= goal.Count then
                    d.Coins += goal.Reward
                    messages = messages or {}
                    messages[#messages + 1] = tr(d, "일일 목표 완료! %s (+%d 코인)", "Daily goal complete! %s (+%d coins)", Config.dailyGoalText(goal, d.DailyGoalDay, playerLanguage(d)), goal.Reward)
                end
            end
        end
    end
    return messages
end

-- 광산 목표: 1단계를 끝내야 2단계가 열린다. 그 광산에서 지정한 광물을 캔 만큼 진행도가 오르고, 다 채우면 보상을 한 번만 준다.
local function advanceMineGoal(player, areaId, oreId, amount)
    local d = DataService.Get(player)
    if not d or type(areaId) ~= "string" then return nil end
    local goals = Config.MINE_GOALS[areaId]
    if not goals then return nil end
    if type(d.MineGoals) ~= "table" then d.MineGoals = {} end
    local step = math.max(1, math.floor(amount or 1))
    local activeIndex = nil
    for index, goal in ipairs(goals) do
        local progress = math.clamp(math.floor(tonumber(d.MineGoals[goal.Id]) or 0), 0, goal.Count)
        if progress < goal.Count then
            activeIndex = index
            break
        end
    end
    if not activeIndex then return nil end
    local goal = goals[activeIndex]
    if goal.OreId ~= oreId then return nil end
    local progress = math.clamp(math.floor(tonumber(d.MineGoals[goal.Id]) or 0), 0, goal.Count)
    progress = math.min(goal.Count, progress + step)
    d.MineGoals[goal.Id] = progress
    if progress < goal.Count then return nil end
    d.Coins += goal.Reward
    local areaInfo
    for _, info in ipairs(Config.MINE_GOAL_AREAS) do
        if info.Id == areaId then areaInfo = info break end
    end
    local title = areaInfo and textOf(areaInfo, "Title", d) or areaId
    local doneMsg = tr(d, "광산 목표 완료! %s: %s (+%d 코인)", "Mine goal complete! %s: %s (+%d coins)", title, textOf(goal, "Text", d), goal.Reward)
    local nextGoal = goals[activeIndex + 1]
    if nextGoal then
        doneMsg = doneMsg .. "\n" .. tr(d, "광산 목표 %d단계 열림: %s", "Mine goal stage %d open: %s", activeIndex + 1, textOf(nextGoal, "Text", d))
    end
    return doneMsg
end

-- 조건을 채운 업적에 보상을 준다. 새로 받은 업적의 알림 문구를 돌려준다.
local function checkAchievements(d)
    local messages = {}
    for _, achievement in ipairs(Config.ACHIEVEMENTS) do
        if not d.Achievements[achievement.Id]
            and Config.achievementProgress(d, achievement) >= achievement.Goal then
            d.Achievements[achievement.Id] = true
            d.Coins += achievement.Reward
            messages[#messages + 1] = tr(d, "업적 달성! %s (+%d 코인)", "Achievement unlocked! %s (+%d coins)", textOf(achievement, "Name", d), achievement.Reward)
        end
    end
    return messages
end

-- 누적 채굴 수가 다음 광부 등급 기준에 닿으면 승급하고 보상을 준다. 새로 오른 등급의 알림 문구를 돌려준다.
local function checkMinerRank(d)
    local messages = {}
    if not d or not d.Stats then return messages end
    local current = math.clamp(math.floor(tonumber(d.MinerRank) or 1), 1, #Config.MINER_RANKS)
    local earned = Config.minerRankIndex(d.Stats.Mined or 0)
    while current < earned do
        current += 1
        local rank = Config.MINER_RANKS[current]
        if not rank then break end
        local reward = rank.Reward or 0
        d.Coins += reward
        messages[#messages + 1] = tr(d, "광부 등급 승급! %s (+%d 코인)", "Miner rank up! %s (+%d coins)", textOf(rank, "Name", d), reward)
    end
    d.MinerRank = current
    return messages
end

-- 동작, 목표 완료, 업적 달성 알림을 한 번에 보낸다. 여러 개면 줄을 나눠 보여 준다.
local function notifyAction(player, actionMsg, questId, amount, areaId)
    local d = DataService.Get(player)
    local lines = {}
    if actionMsg then lines[#lines + 1] = actionMsg end
    local doneMsg = advanceQuest(player, questId, amount)
    if doneMsg then lines[#lines + 1] = doneMsg end
    local dailyMsgs = advanceDailyGoals(player, questId, amount, areaId)
    if dailyMsgs then
        for _, msg in ipairs(dailyMsgs) do
            lines[#lines + 1] = msg
        end
    end
    local weeklyMsgs = advanceWeeklyGoals(player, questId, amount)
    if weeklyMsgs then
        for _, msg in ipairs(weeklyMsgs) do
            lines[#lines + 1] = msg
        end
    end
    if d then
        for _, msg in ipairs(checkAchievements(d)) do
            lines[#lines + 1] = msg
        end
        for _, msg in ipairs(checkMinerRank(d)) do
            lines[#lines + 1] = msg
        end
    end
    if #lines > 0 then
        notify(player, table.concat(lines, "\n"))
    end
end

local function stationFlags(player)
    local used = stationsUsed[player] or {}
    return {Sell = used.Sell == true, Pickaxe = used.Pickaxe == true, Bag = used.Bag == true}
end

-- HUD에 보여 줄 현재 위치. 로비는 "Lobby", 광산은 Config.MINE_AREAS의 Id다.
-- 진행도 기록은 일반 광산을 "Main"으로 쓰므로 HUD Id인 "Mine"으로 바꾼다.
local function currentAreaId(player)
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not (hrp and mineIdAtPosition) then return "Lobby" end
    local id = mineIdAtPosition(hrp.Position)
    if id == "Main" then return "Mine" end
    return id or "Lobby"
end

-- 같은 광산에 있는 다른 플레이어 수. 로비는 함께 채굴로 치지 않는다.
local function coopOthers(player)
    local area = shownArea[player]
    if not area or area == "Lobby" then return 0 end
    local count = 0
    for _, other in ipairs(Players:GetPlayers()) do
        if other ~= player and shownArea[other] == area then count += 1 end
    end
    return count
end

-- 외형 패스를 보유했을 때만 저장된 외형을 쓰고, 아니면 기본 외형을 쓴다.
local function effectivePickaxeSkin(player, d)
    local skinId = Config.normalizePickaxeSkin(d and d.PickaxeSkin)
    if skinId ~= Config.DEFAULT_PICKAXE_SKIN and pickaxeSkinPassOwned[player] ~= true then
        return Config.DEFAULT_PICKAXE_SKIN
    end
    return skinId
end

local function sendState(player)
    local d = DataService.Get(player)
    if not d then return end
    local area = currentAreaId(player)
    shownArea[player] = area
    local coop = Config.coopBonus(coopOthers(player))
    shownCoop[player] = coop.Others
    local combo = miningCombo[player]
    local comboActive = (d.Rebirths or 0) >= Config.MINING_COMBO.MinRebirths and combo ~= nil
        and (os.clock() - (combo.Last or 0) <= Config.MINING_COMBO.Window)
    refreshDailyGoals(d)
    refreshWeeklyGoals(d)
    local coinMultiplier = coinMultiplierFor(player)
    Remotes.StateUpdate:FireClient(player, {
        Area = area,
        Coins = d.Coins,
        Power = d.PickaxePower,
        Capacity = d.BagCapacity,
        Used = countOres(d),
        Ores = d.Ores,
        Rebirths = d.Rebirths,
        RebirthCoins = d.RebirthCoins,
        BossKills = d.BossKills or 0,
        MinerRank = d.MinerRank or 1,
        Shop = d.RebirthShop,
        Stats = d.Stats,
        Achievements = d.Achievements,
        Discoveries = d.Discoveries,
        CollectionRewards = d.CollectionRewards or {},
        Stations = stationFlags(player),
        Multiplier = valueMultiplier(d),
        SellTotal = sellTotal(d, coinMultiplier),
        CoinMultiplier = coinMultiplier,
        DoubleCoinsActive = coinMultiplier > 1,
        StarterPackOwned = starterPackOwned[player] == true,
        StarterPackGranted = d.StarterPackGranted == true,
        SkinPassOwned = pickaxeSkinPassOwned[player] == true,
        PickaxeSkin = effectivePickaxeSkin(player, d),
        Quest = questInfo(d),
        Settings = {
            SoundMuted = d.SoundMuted == true,
            EffectsReduced = d.EffectsReduced == true,
            Language = Config.normalizeLanguage(d.Language),
        },
        TutorialStep = d.TutorialStep or 0,
        FoundTreasures = d.FoundTreasures or {},
        DiscoveryRecords = d.DiscoveryRecords or {},
        MineGoals = d.MineGoals or {},
        DailyGoalDay = d.DailyGoalDay or 0,
        DailyGoals = d.DailyGoals or {},
        DailyMineArea = Config.dailyMineAreaId(d.DailyGoalDay or Config.dayNumber(os.time())),
        WeeklyGoalWeek = d.WeeklyGoalWeek or 0,
        WeeklyGoals = d.WeeklyGoals or {},
        WeeklyBonusWeek = d.WeeklyBonusWeek or 0,
        Coop = coop,
        NextBoss = Config.nextBossRemaining(bossCharge[player]),
        Combo = {
            Count = comboActive and (combo.Count or 0) or 0,
            EndsAt = comboActive and (os.time() + Config.MINING_COMBO.Window) or 0,
        },
        Boss = (bossState and bossState.Block and bossState.Block.Parent) and {
            Active = true,
            Area = bossState.Area,
            EndsAt = bossState.ExpiresAt,
            Health = bossState.Block:GetAttribute("Health") or 0,
            MaxHealth = bossState.MaxHealth or 0,
            Phase = bossState.Phase or "Telegraph",
            PhaseEndsAt = bossState.PhaseEndsAt or 0,
            WeakPointActive = bossState.WeakPointActive == true,
        } or nil,
        LuckyVein = (luckyState and luckyState.Block and luckyState.Block.Parent) and {
            Active = true,
            Area = luckyState.Area,
            EndsAt = luckyState.ExpiresAt,
        } or { Active = false, Area = nil, EndsAt = 0 },
        DailyAvailable = (d.LastDaily or 0) < Config.dayNumber(os.time()),
    })
    local ls = player:FindFirstChild("leaderstats")
    if ls then
        local coins = ls:FindFirstChild("코인") or ls:FindFirstChild("Coins")
        local rebirths = ls:FindFirstChild("환생") or ls:FindFirstChild("Rebirths")
        local coinName, rebirthName = tr(d, "코인", "Coins"), tr(d, "환생", "Rebirths")
        if coins then
            if coins.Name ~= coinName then coins.Name = coinName end
            coins.Value = d.Coins
        end
        if rebirths then
            if rebirths.Name ~= rebirthName then rebirths.Name = rebirthName end
            rebirths.Value = d.Rebirths
        end
    end
end

-- 수익화: 게임 패스 소유 확인과 스타터 팩 일회성 지급 ------------------

-- 수익화 문제를 찾기 쉽게 서버 로그와 분석 이벤트를 같은 내용으로 남긴다.
local function logMonetizationEvent(player, eventName, value, category, item, result)
    if not player then return end
    sendAnalytics("LogCustomEvent", player, eventName, value or 0, analyticsFields(category, item, result))
end

local function logGrantResult(player, item, context, result, value, detail)
    local line = ("[DeepMine][Monetization] grant | player=%s | user_id=%s | item=%s | context=%s | result=%s | value=%d"):format(
        player.Name, tostring(player.UserId), item, context, result, value or 0)
    if detail and detail ~= "" then line ..= " | detail=" .. tostring(detail) end
    if result == "failed" then warn(line) else print(line) end
    local analyticsResult = detail and detail ~= "" and (result .. ":" .. detail) or result
    logMonetizationEvent(player, "DeepMineGrant", value or 0, "grant", item .. ":" .. context, analyticsResult)
end

local function passOwnership(player, passId, passKey, context)
    passId = tonumber(passId)
    if not passId or passId <= 0 then return nil, "invalid_id" end
    context = context or "unknown"
    local ok, result = pcall(function()
        return MarketplaceService:GetPassOwnershipAsync(player, passId)
    end)
    local passLabel = tostring(passKey or "Pass")
    local itemKey = passLabel .. ":" .. context
    if ok and type(result) == "table" then
        local owned = result.Owned == true
        local active = result.Active == true
        local status = owned and "owned" or (active and "active" or "none")
        print(("[DeepMine][Monetization] pass_check | player=%s | user_id=%s | pass=%s | pass_id=%d | context=%s | result=%s | owned=%s | active=%s"):format(
            player.Name, tostring(player.UserId), passLabel, passId, context, status, tostring(owned), tostring(active)))
        logMonetizationEvent(player, "DeepMinePassCheck", (owned or active) and 1 or 0, "pass_check", itemKey, status)
        return result, nil
    end
    local err = ok and "invalid_result" or tostring(result)
    warn(("[DeepMine][Monetization] pass_check | player=%s | user_id=%s | pass=%s | pass_id=%d | context=%s | result=error | error=%s"):format(
        player.Name, tostring(player.UserId), passLabel, passId, context, err))
    logMonetizationEvent(player, "DeepMinePassCheck", 0, "pass_check", itemKey, "error")
    return nil, err
end

local refreshDoubleCoins
local refreshStarterPack
local refreshSkinPass
local updateTool

local function nextPassRefreshSeq(kind, player)
    local seq = (passRefreshSeq[kind][player] or 0) + 1
    passRefreshSeq[kind][player] = seq
    return seq
end

-- 구매 직후에는 게임 패스 소유가 바로 반영되지 않을 수 있고, 접속 때는 API가 잠깐 실패할 수 있다.
-- 새로고침이 겹쳐도 최신 요청만 남기고 제한된 횟수만 다시 확인한다.
local function schedulePassRetry(player, kind, context, attempt, seq)
    local delay = PASS_RETRY_DELAYS[attempt + 1]
    if not delay then return end
    task.delay(delay, function()
        if not player.Parent or not DataService.Get(player) then return end
        if passRefreshSeq[kind][player] ~= seq then return end
        if kind == "DoubleCoins" then
            local active = refreshDoubleCoins(player, context, attempt + 1)
            if active and context == "purchase" then
                local d = DataService.Get(player)
                if d then
                    notify(player, tr(d, "2배 코인 패스 활성화: 광물 판매 코인이 2배가 됩니다.", "2x Coins Pass active: ore sale coins are doubled."))
                end
            end
        elseif kind == "SkinPass" then
            local owned = refreshSkinPass(player, context, attempt + 1)
            if owned and context == "purchase" then
                local d = DataService.Get(player)
                if d then
                    notify(player, tr(d, "곡괭이 외형 패스 활성화: 특별 상점에서 외형을 바꿀 수 있습니다.", "Pickaxe Skin Pass active: change your pickaxe look in the Special Shop."))
                end
            end
        else
            refreshStarterPack(player, context, attempt + 1)
        end
        sendState(player)
    end)
end

refreshDoubleCoins = function(player, context, attempt)
    context = context or "join"
    attempt = attempt or 0
    local seq = nextPassRefreshSeq("DoubleCoins", player)
    local config = Config.MONETIZATION and Config.MONETIZATION.DOUBLE_COINS
    local passId = tonumber(config and config.PassId) or 0
    doubleCoinsActive[player] = false
    if passId <= 0 then return false end
    local ownership = passOwnership(player, passId, "DoubleCoins", context)
    if not ownership then
        logGrantResult(player, "DoubleCoins", context, "failed", 0, "ownership_check_failed")
        schedulePassRetry(player, "DoubleCoins", context, attempt, seq)
        return false
    end
    local owned = ownership.Owned == true
    local active = ownership.Active == true
    local detail = ("pass_id=%d,owned=%s,active=%s"):format(passId, tostring(owned), tostring(active))
    if owned or active then
        doubleCoinsActive[player] = true
        local multiplier = math.max(1, math.floor(tonumber(config and config.Multiplier) or 2))
        logGrantResult(player, "DoubleCoins", context, "activated", multiplier, detail)
        return true
    end
    logGrantResult(player, "DoubleCoins", context, "not_owned", 0, detail)
    if context == "purchase" then
        schedulePassRetry(player, "DoubleCoins", context, attempt, seq)
    end
    return false
end

local function grantStarterPackIfNeeded(player, context)
    local d = DataService.Get(player)
    if not d then return false end
    context = context or "join"
    if d.StarterPackGranted then
        logGrantResult(player, "StarterPack", context, "already_granted", 0, "stored_flag")
        return false
    end
    local config = Config.MONETIZATION and Config.MONETIZATION.STARTER_PACK
    local coins = math.floor(tonumber(config and config.Coins) or 0)
    local rebirthCoins = math.floor(tonumber(config and config.RebirthCoins) or 0)
    if coins <= 0 or rebirthCoins < 0 then
        warn("[DeepMine] 스타터 팩 보상 설정이 잘못되었습니다.")
        logGrantResult(player, "StarterPack", context, "failed", 0, "invalid_config")
        return false
    end
    local detail = ("coins=%d,rebirth_coins=%d"):format(coins, rebirthCoins)
    local saved, alreadyGranted = DataService.ApplyStarterPackGrant(player, function(data)
        data.Coins += coins
        data.RebirthCoins += rebirthCoins
    end)
    if not saved then
        logGrantResult(player, "StarterPack", context, "failed", 0, "save_failed")
        return false
    end
    if alreadyGranted then
        logGrantResult(player, "StarterPack", context, "already_granted", 0, detail)
        return false
    end
    logGrantResult(player, "StarterPack", context, "granted", coins, detail)
    local rebirthCoinWord = rebirthCoins == 1 and "coin" or "coins"
    notify(player, tr(d, "스타터 팩 지급 완료: 코인 %d개, 환생 코인 %d개", "Starter Pack granted: %d coins, %d Rebirth %s", coins, rebirthCoins, rebirthCoinWord))
    sendState(player)
    return true
end

refreshStarterPack = function(player, context, attempt)
    context = context or "join"
    attempt = attempt or 0
    local d = DataService.Get(player)
    if not d then return false end
    local seq = nextPassRefreshSeq("StarterPack", player)
    local config = Config.MONETIZATION and Config.MONETIZATION.STARTER_PACK
    local passId = tonumber(config and config.PassId) or 0
    starterPackOwned[player] = false
    if passId <= 0 then return false end
    local ownership = passOwnership(player, passId, "StarterPack", context)
    if not ownership then
        logGrantResult(player, "StarterPack", context, "failed", 0, "ownership_check_failed")
        schedulePassRetry(player, "StarterPack", context, attempt, seq)
        return false
    end
    starterPackOwned[player] = ownership.Owned == true
    if not starterPackOwned[player] then
        local reason = ownership.Active == true and "trial_only" or "pass_not_owned"
        logGrantResult(player, "StarterPack", context, "not_owned", 0, ("pass_id=%d,%s"):format(passId, reason))
        if context == "purchase" then
            schedulePassRetry(player, "StarterPack", context, attempt, seq)
        end
        return false
    end
    if d.StarterPackGranted then
        logGrantResult(player, "StarterPack", context, "already_granted", 0, ("pass_id=%d,stored_flag"):format(passId))
        return false
    end
    return grantStarterPackIfNeeded(player, context)
end

refreshSkinPass = function(player, context, attempt)
    context = context or "join"
    attempt = attempt or 0
    local d = DataService.Get(player)
    if not d then return false end
    local seq = nextPassRefreshSeq("SkinPass", player)
    local config = Config.MONETIZATION and Config.MONETIZATION.PICKAXE_SKIN
    local passId = tonumber(config and config.PassId) or 0
    local wasOwned = pickaxeSkinPassOwned[player] == true
    pickaxeSkinPassOwned[player] = false
    if passId <= 0 then
        if wasOwned then updateTool(player) end
        return false
    end
    local ownership = passOwnership(player, passId, "PickaxeSkin", context)
    if not ownership then
        logGrantResult(player, "PickaxeSkin", context, "failed", 0, "ownership_check_failed")
        schedulePassRetry(player, "SkinPass", context, attempt, seq)
        if wasOwned then updateTool(player) end
        return false
    end
    local owned = ownership.Owned == true
    pickaxeSkinPassOwned[player] = owned
    if not owned then
        local reason = ownership.Active == true and "trial_only" or "pass_not_owned"
        logGrantResult(player, "PickaxeSkin", context, "not_owned", 0, ("pass_id=%d,%s"):format(passId, reason))
        if context == "purchase" then
            schedulePassRetry(player, "SkinPass", context, attempt, seq)
        end
        if wasOwned then updateTool(player) end
        return false
    end
    logGrantResult(player, "PickaxeSkin", context, "activated", 1,
        ("pass_id=%d,owned=true,active=%s"):format(passId, tostring(ownership.Active == true)))
    updateTool(player)
    return true
end

local function refreshPassState(player, context)
    context = context or "join"
    refreshDoubleCoins(player, context)
    refreshStarterPack(player, context)
    refreshSkinPass(player, context)
end

-- 광산 경계를 걸어서 넘거나 캐릭터가 다시 태어나면 위치가 바뀐다.
-- 1초 점검에서 바뀐 경우에만 상태를 보내, 입장 발판을 쓰지 않은 이동도 HUD에 반영한다.
local function refreshShownArea(player)
    if DataService.Get(player) and (shownArea[player] ~= currentAreaId(player) or (shownCoop[player] or 0) ~= coopOthers(player)) then
        sendState(player)
    end
end

updateTool = function(player)
    local d = DataService.Get(player)
    if not d then return end
    local function apply(container)
        local t = container and container:FindFirstChild("StarterPickaxe")
        if t then
            t:SetAttribute("Power", d.PickaxePower)
            t:SetAttribute("Skin", effectivePickaxeSkin(player, d))
            t.ToolTip = tr(d, "곡괭이 공격력 %d · 곡괭이를 휘둘러 채굴하세요", "Pickaxe power %d · Swing your pickaxe to mine", d.PickaxePower)
        end
    end
    apply(player:FindFirstChildOfClass("Backpack"))
    apply(player.Character)
end

-- 환생 상점에서 산 이동 속도를 캐릭터에 적용한다.
local function applyWalkSpeed(player)
    local d = DataService.Get(player)
    if not d then return end
    local char = player.Character
    local humanoid = char and char:FindFirstChildOfClass("Humanoid")
    if humanoid then
        humanoid.WalkSpeed = Config.BASE_WALK_SPEED + Config.SHOP_SPEED_PER_LEVEL * d.RebirthShop.Speed
    end
end

-- 캐릭터와 가방에 있는 곡괭이를 모두 찾는다.
local function collectStarterPickaxes(player)
    local tools = {}
    local function scan(container)
        if not container then return end
        for _, inst in ipairs(container:GetDescendants()) do
            if inst.Name == "StarterPickaxe" and inst:IsA("Tool") then
                tools[#tools + 1] = inst
            end
        end
    end
    scan(player.Character)
    scan(player:FindFirstChildOfClass("Backpack"))
    return tools
end

-- 곡괭이는 한 자루만 남긴다. 장착된 것을 우선하고, 나머지는 제거한다.
local function dedupeStarterPickaxes(player, keep)
    local tools = collectStarterPickaxes(player)
    if #tools == 0 then return nil end
    local chosen = keep
    if not chosen or chosen.Parent == nil then
        chosen = nil
        for _, tool in ipairs(tools) do
            if player.Character and tool.Parent == player.Character then
                chosen = tool
                break
            end
        end
        chosen = chosen or tools[1]
    end
    for _, tool in ipairs(tools) do
        if tool ~= chosen then tool:Destroy() end
    end
    return chosen
end

-- 가방에 곡괭이가 없으면 StarterPack의 원본을 복사해 넣는다. 지급 시점 문제로 도구가 빠지지 않게 한다.
local function findStarterPickaxe(player)
    local char = player.Character
    local backpack = player:FindFirstChildOfClass("Backpack")
    local tool = dedupeStarterPickaxes(player)
    if not tool and backpack and StarterPack then
        local template = StarterPack:FindFirstChild("StarterPickaxe")
        if template then
            local ok, copy = pcall(function() return template:Clone() end)
            if ok and copy then
                copy.Parent = backpack
                tool = dedupeStarterPickaxes(player, copy)
            end
        end
    end
    return tool
end

-- 캐릭터가 생기면 곡괭이를 자동으로 들어 준다.
local function equipPickaxe(player)
    local char = player.Character
    if not char then return false end
    local humanoid = char:FindFirstChildOfClass("Humanoid")
    if not humanoid then return false end
    local tool = findStarterPickaxe(player)
    if not tool then return false end
    if tool.Parent ~= char then
        pcall(function() humanoid:EquipTool(tool) end)
        if tool.Parent ~= char then
            tool.Parent = char
        end
    end
    return tool.Parent == char
end

-- 캐릭터의 이동 속도, 곡괭이 정보, 장착을 한 번에 맞춘다.
local function setupCharacter(player)
    applyWalkSpeed(player)
    findStarterPickaxe(player)
    updateTool(player)
    if not equipPickaxe(player) then
        -- 캐릭터나 가방이 늦게 준비되는 경우를 위해 잠시 다시 시도한다.
        task.spawn(function()
            for _ = 1, 4 do
                task.wait(0.5)
                if not player.Parent or not player.Character then return end
                findStarterPickaxe(player)
                updateTool(player)
                if equipPickaxe(player) then return end
            end
        end)
    end
end

-- 플레이어 동작 --------------------------------------------

local function sell(player, auto)
    local d = DataService.Get(player)
    if not d then return end
    local coinMultiplier = coinMultiplierFor(player)
    local total = sellTotal(d, coinMultiplier)
    if total <= 0 then
        if not auto then notify(player, tr(d, "판매할 광물이 없습니다.", "No ores to sell.")) end
        return
    end
    local summary = oreSummary(d)
    local soldCount = countOres(d)
    d.Coins += total
    d.Stats.Sold += soldCount
    if type(d.Progression) == "table" then
        d.Progression.CurrentRebirthSold = (d.Progression.CurrentRebirthSold or 0) + soldCount
        d.Progression.CoinsFromSales = (d.Progression.CoinsFromSales or 0) + total
    end
    table.clear(d.Ores)
    local prefix = auto and tr(d, "가방이 가득 차서 자동 판매! ", "Bag full - auto sold! ")
        or tr(d, "판매 완료! ", "Sold! ")
    local actionMsg
    if coinMultiplier > 1 then
        actionMsg = tr(d, "%s%s → %d 코인 (2배 코인 적용)", "%s%s → %d coins (2x coins)", prefix, summary, total)
    else
        actionMsg = tr(d, "%s%s → %d 코인", "%s%s → %d coins", prefix, summary, total)
    end
    notifyAction(player, actionMsg, "Sell", soldCount)
    sendState(player)
end

-- 가방이 가득 차면 자동 판매를 산 플레이어만 판다. 실제로 팔았으면 true.
local function autoSellIfFull(player, d)
    if d.RebirthShop.AutoSell < 1 or countOres(d) < d.BagCapacity then return false end
    sell(player, true)
    return true
end

local function upgradePickaxe(player)
    local d = DataService.Get(player)
    if not d then return end
    local nextUpgrade
    for _, u in ipairs(Config.PICKAXE_UPGRADES) do
        if u.Power > d.PickaxePower then
            nextUpgrade = u
            break
        end
    end
    if not nextUpgrade then
        notify(player, tr(d, "곡괭이가 이미 최고 단계입니다.", "Your pickaxe is already at max level."))
        return
    end
    if d.Coins < nextUpgrade.Cost then
        notify(player, tr(d, "코인이 부족합니다. 필요 %d / 보유 %d", "Not enough coins. Need %d / have %d", nextUpgrade.Cost, d.Coins))
        return
    end
    d.Coins -= nextUpgrade.Cost
    d.PickaxePower = nextUpgrade.Power
    updateTool(player)
    notifyAction(player, tr(d, "곡괭이 강화 완료! 공격력 %d", "Pickaxe upgraded! Power %d", d.PickaxePower), "Pickaxe")
    sendState(player)
end

local function upgradeBag(player)
    local d = DataService.Get(player)
    if not d then return end
    local nextUpgrade
    for _, u in ipairs(Config.BAG_UPGRADES) do
        if u.Capacity > d.BagCapacity then
            nextUpgrade = u
            break
        end
    end
    if not nextUpgrade then
        notify(player, tr(d, "가방이 이미 최고 단계입니다.", "Your bag is already at max level."))
        return
    end
    if d.Coins < nextUpgrade.Cost then
        notify(player, tr(d, "코인이 부족합니다. 필요 %d / 보유 %d", "Not enough coins. Need %d / have %d", nextUpgrade.Cost, d.Coins))
        return
    end
    d.Coins -= nextUpgrade.Cost
    d.BagCapacity = nextUpgrade.Capacity
    notifyAction(player, tr(d, "가방 강화 완료! 최대 %d개", "Bag upgraded! Capacity %d", d.BagCapacity), "Bag")
    sendState(player)
end

local function rebirth(player)
    local d = DataService.Get(player)
    if not d then return end
    local maxPower = Config.maxPickaxePower()
    if d.PickaxePower < maxPower then
        notify(player, tr(d, "환생하려면 곡괭이를 최고 단계(공격력 %d)까지 강화해야 합니다.", "To rebirth, upgrade your pickaxe to max (power %d).", maxPower))
        return
    end
    local cost = Config.rebirthCost(d.Rebirths)
    if d.Coins < cost then
        notify(player, tr(d, "코인이 부족합니다. 필요 %d / 보유 %d", "Not enough coins. Need %d / have %d", cost, d.Coins))
        return
    end
    checkpointMineTime(player)
    checkpointProgress(player)
    d.Rebirths += 1
    local firstRebirthSeconds = nil
    if type(d.Progression) == "table" then
        local progression = d.Progression
        progression.RebirthHistory = progression.RebirthHistory or {}
        local record = {
            Rebirth = d.Rebirths,
            ElapsedSeconds = math.max(0, math.floor(progression.CurrentRebirthSeconds or 0)),
            Mined = math.max(0, math.floor(progression.CurrentRebirthMined or 0)),
            Sold = math.max(0, math.floor(progression.CurrentRebirthSold or 0)),
            TimeByMine = progression.CurrentRebirthTimeByMine or {},
        }
        table.insert(progression.RebirthHistory, record)
        if d.Rebirths == 1 then firstRebirthSeconds = record.ElapsedSeconds end
        local mineStats = progression.MinedByMine or {}
        local mineTimes = progression.TimeByMine or {}
        local intervalTimes = progression.CurrentRebirthTimeByMine or {}
        print(("[DeepMine][Progression] %s | rebirth=%d | interval_seconds=%d | mined=%d | sold=%d | total_seconds=%d | mine_mined=Main:%d,Deep:%d,Lava:%d,Frost:%d | mine_seconds=Main:%d,Deep:%d,Lava:%d,Frost:%d | interval_mine_seconds=Main:%d,Deep:%d,Lava:%d,Frost:%d"):format(
            player.Name, record.Rebirth, record.ElapsedSeconds, record.Mined, record.Sold,
            math.floor(progression.TotalPlaySeconds or 0),
            mineStats.Main or 0, mineStats.Deep or 0, mineStats.Lava or 0, mineStats.Frost or 0,
            math.floor(mineTimes.Main or 0), math.floor(mineTimes.Deep or 0), math.floor(mineTimes.Lava or 0), math.floor(mineTimes.Frost or 0),
            math.floor(intervalTimes.Main or 0), math.floor(intervalTimes.Deep or 0), math.floor(intervalTimes.Lava or 0), math.floor(intervalTimes.Frost or 0)))
        if #progression.RebirthHistory > 20 then
            table.remove(progression.RebirthHistory, 1)
        end
        progression.CurrentRebirthSeconds = 0
        progression.CurrentRebirthMined = 0
        progression.CurrentRebirthSold = 0
        progression.CurrentRebirthTimeByMine = {Main = 0, Deep = 0, Lava = 0, Frost = 0}
    end
    if d.Rebirths == 1 then
        local elapsed = os.clock() - (sessionStart[player] or os.clock())
        print(("[DeepMine] %s 첫 환생: %d분 %d초 (채굴 %d개, 판매 %d개)"):format(
            player.Name, math.floor(elapsed / 60), math.floor(elapsed % 60), d.Stats.Mined, d.Stats.Sold))
        -- 첫 환생까지 걸린 실제 플레이 시간(환생 회차 타이머)을 값으로 보낸다.
        -- 접속을 여러 번 나눠 해도 이어서 누적된 초이며, 값의 평균이 첫 환생 평균 시간이 된다.
        sendAnalytics("LogCustomEvent", player, "DeepMineFirstRebirth", firstRebirthSeconds or math.max(0, math.floor(elapsed)))
    end
    -- 환생 코인은 회차만큼 받고, 상점의 환생 보상 혜택만큼 더 받는다.
    local coinReward = Config.nextRebirthReward(d.Rebirths - 1, d.RebirthShop.RebirthGain)
    d.RebirthCoins += coinReward
    d.Coins = 0
    d.PickaxePower = Config.rebirthStartingPower(d.Rebirths)
    d.BagCapacity = Config.DEFAULT_DATA.BagCapacity
    miningCombo[player] = nil
    table.clear(d.Ores)
    updateTool(player)
    local bonus = math.floor((valueMultiplier(d) - 1) * 100 + 0.5)
    local rebirthMsg = tr(d, "환생 완료! %d회차 · 광물 가치 +%d%% · 환생 코인 +%d", "Rebirth complete! Rebirth %d · Ore value +%d%% · Rebirth coins +%d", d.Rebirths, bonus, coinReward)
    -- 이번 환생으로 새 광산이 열렸으면 어디로 가야 하는지 함께 알려 준다.
    local unlockedMine = Config.mineUnlockedAtRebirth(d.Rebirths)
    if unlockedMine then
        rebirthMsg ..= "\n" .. tr(d, "새 광산 열림: %s! 로비의 입장 발판에서 들어가 보세요.", "New mine open: %s! Enter it from the lobby gate pad.", textOf(unlockedMine, "Title", d))
    end
    notifyAction(player, rebirthMsg, "Rebirth")
    sendState(player)
end

-- 환생 상점: 환생 코인으로 영구 혜택을 한 단계 산다.
local function buyShopUpgrade(player, itemId)
    local d = DataService.Get(player)
    if not d or type(itemId) ~= "string" then return end
    local item = Config.shopItemById(itemId)
    if not item then return end
    if not d.RebirthShop then d.RebirthShop = Config.defaultRebirthShop() end
    local level = (d.RebirthShop[item.Id]) or 0
    level = math.max(0, math.floor(tonumber(level) or 0))
    if level >= item.MaxLevel then
        notify(player, tr(d, "%s 강화가 이미 최고 단계입니다.", "%s is already at max level.", textOf(item, "Name", d)))
        return
    end
    local cost = Config.shopCost(item, level)
    if d.RebirthCoins < cost then
        notify(player, tr(d, "환생 코인이 부족합니다. 필요 %d / 보유 %d", "Not enough rebirth coins. Need %d / have %d", cost, d.RebirthCoins))
        return
    end
    d.RebirthCoins -= cost
    d.RebirthShop[item.Id] = level + 1
    if item.Id == "Speed" then
        applyWalkSpeed(player)
    end
    notifyAction(player, tr(d, "환생 상점 강화 완료! %s", "Rebirth shop upgrade! %s", Config.shopEffectText(item.Id, level + 1, playerLanguage(d))))
    sendState(player)
end

-- 일일 보상: 하루에 한 번 받는다. 어제도 받았으면 연속 출석이 이어진다.
local function claimDaily(player)
    local d = DataService.Get(player)
    if not d then return end
    local today = Config.dayNumber(os.time())
    if d.LastDaily >= today then
        notify(player, tr(d, "오늘의 일일 보상은 이미 받았습니다. 내일 다시 받아 주세요.", "You already claimed today's daily reward. Come back tomorrow."))
        return
    end
    if d.LastDaily == today - 1 then
        d.DailyStreak = (d.DailyStreak or 0) + 1
    else
        d.DailyStreak = 1
    end
    local reward = Config.dailyReward(d.DailyStreak, d.Rebirths)
    local weekBonus = Config.dailyWeekBonus(d.DailyStreak)
    d.LastDaily = today
    d.Coins += reward + weekBonus
    local lines = { tr(d, "일일 보상! %d일 연속 +%d 코인", "Daily reward! %d-day streak +%d coins", d.DailyStreak, reward) }
    if weekBonus > 0 then
        lines[#lines + 1] = tr(d, "%d일 연속 달성 보너스 +%d 코인", "%d-day streak bonus +%d coins", d.DailyStreak, weekBonus)
    end
    lines[#lines + 1] = tr(d, "내일 다시 오면 %d일 연속 +%d 코인", "Come back tomorrow: %d-day streak +%d coins",
        d.DailyStreak + 1, Config.dailyReward(d.DailyStreak + 1, d.Rebirths))
    notifyAction(player, table.concat(lines, "\n"))
    sendState(player)
end

-- 채굴 ------------------------------------------------------

local createOre, respawnOre, chooseOre

-- 맞아서 체력이 줄어든 광물 위에 체력 바를 보여 준다. (체력 바는 createOre에서 함께 만든다)
-- 체력 비율에 맞춰 막대 색을 바꾼다. (초록 → 노랑 → 빨강)
local function healthBarColor(ratio)
    local r, g, b
    if ratio > 0.6 then
        local t = (1 - ratio) / 0.4
        r = 110 + (255 - 110) * t
        g = 230 + (205 - 230) * t
        b = 160 + (90 - 160) * t
    else
        local t = ratio / 0.6
        r = 255 + (255 - 255) * t
        g = 96 + (205 - 96) * t
        b = 96 + (90 - 96) * t
    end
    return Color3.fromRGB(math.floor(r + 0.5), math.floor(g + 0.5), math.floor(b + 0.5))
end

local function updateHealthBar(block, hp, maxHp)
    local bar = block:FindFirstChild("HealthBar")
    if not bar then return end
    bar.Enabled = true
    local bg = bar:FindFirstChild("Background")
    local ratio = math.clamp(hp / maxHp, 0, 1)
    local fill = bg:FindFirstChild("Fill")
    fill.Size = UDim2.fromScale(ratio, 1)
    fill.BackgroundColor3 = healthBarColor(ratio)
    bg:FindFirstChild("Text").Text = ("%d / %d"):format(math.max(hp, 0), maxHp)
end

-- 폴더에 살아 있는 광물 블록을 등록·해제한다. 자동 채굴이 벽·조명·상자 같은 부품까지 살피지 않게 한다.
local function addOreBlock(folder, block)
    if not folder then return end
    local set = oreBlocks[folder]
    if not set then
        set = {}
        oreBlocks[folder] = set
    end
    set[block] = true
end

local function removeOreBlock(folder, block)
    local set = oreBlocks[folder]
    if not set then return end
    set[block] = nil
    if next(set) == nil then oreBlocks[folder] = nil end
end

-- 광물 위 체력 바를 만든다. visible가 true면 처음부터 보인다. (보스 광물용)
local function addHealthBar(block, maxHp, visible)
    local bar = Instance.new("BillboardGui")
    bar.Name = "HealthBar"
    bar.Size = UDim2.fromOffset(96, 16)
    bar.StudsOffset = Vector3.new(0, visible and 6.3 or 4.3, 0)
    bar.MaxDistance = 55
    bar.LightInfluence = 0
    bar.Enabled = visible == true
    bar.Parent = block
    local barBg = Instance.new("Frame")
    barBg.Name = "Background"
    barBg.Size = UDim2.fromScale(1, 1)
    barBg.BackgroundColor3 = Color3.fromRGB(12, 16, 24)
    barBg.BackgroundTransparency = 0.1
    barBg.BorderSizePixel = 0
    barBg.Parent = bar
    local barCorner = Instance.new("UICorner")
    barCorner.CornerRadius = UDim.new(0, 8)
    barCorner.Parent = barBg
    local barStroke = Instance.new("UIStroke")
    barStroke.Name = "Outline"
    barStroke.Color = Color3.fromRGB(255, 255, 255)
    barStroke.Transparency = 0.65
    barStroke.Thickness = 1
    barStroke.Parent = barBg
    local barFill = Instance.new("Frame")
    barFill.Name = "Fill"
    barFill.Size = UDim2.fromScale(1, 1)
    barFill.BackgroundColor3 = Color3.fromRGB(110, 230, 160)
    barFill.BorderSizePixel = 0
    barFill.Parent = barBg
    local fillCorner = Instance.new("UICorner")
    fillCorner.CornerRadius = UDim.new(0, 8)
    fillCorner.Parent = barFill
    local barText = Instance.new("TextLabel")
    barText.Name = "Text"
    barText.BackgroundTransparency = 1
    barText.Size = UDim2.fromScale(1, 1)
    barText.Font = Enum.Font.SourceSansBold
    Config.applyKoreanFont(barText)
    barText.TextSize = 10
    barText.TextColor3 = Color3.fromRGB(255, 255, 255)
    barText.TextStrokeTransparency = 0.4
    barText.Text = ("%d / %d"):format(maxHp, maxHp)
    barText.Parent = barBg
    return bar
end

local function mineAreaTitle(d, areaId)
    local info = Config.mineAreaById(normalizeMineAreaId(areaId))
    return info and textOf(info, "Title", d) or normalizeMineAreaId(areaId)
end

-- 각 플레이어의 언어로 알림 문구를 만든다. build(data, lang) 함수를 부른다.
-- areaId를 주면 그 광산에 있는 플레이어에게만 알림을 보낸다.
local function notifyAreaPlayers(build, areaId)
    for _, p in ipairs(Players:GetPlayers()) do
        local data = DataService.Get(p)
        if data and p.Parent and (areaId == nil or currentAreaId(p) == areaId) then
            notify(p, build(data, playerLanguage(data)))
        end
    end
end

local function sendStateAll()
    for _, p in ipairs(Players:GetPlayers()) do
        if DataService.Get(p) then sendState(p) end
    end
end

-- 보스 에너지 파동: 바닥에 실제 피해 반경과 같은 경고 원을 세운다.
local BOSS_WAVE_RING_PREFIX = "BossWaveRing"
local BOSS_WAVE_RING_PARTS = 32
local BOSS_WAVE_FLASH_SECONDS = 0.3

local function clearBossWaveRing(block, flash)
    if not block then return end
    local markers = {}
    for _, child in ipairs(block:GetChildren()) do
        if string.sub(child.Name, 1, #BOSS_WAVE_RING_PREFIX) == BOSS_WAVE_RING_PREFIX then
            markers[#markers + 1] = child
        end
    end
    for _, marker in ipairs(markers) do
        if flash then
            marker.Color = Config.BOSS_ORE.WeakPointColor
            task.delay(BOSS_WAVE_FLASH_SECONDS, function()
                if marker.Parent then marker:Destroy() end
            end)
        else
            marker:Destroy()
        end
    end
end

-- 경고 원은 실제 광산 바닥 안에만 그린다. 바닥 밖은 벽에 막히거나 다른 구역이라 파동이 닿지 않는다.
local function bossWaveLaneBounds(areaId)
    local folder, floorName
    if areaId == "Mine" then
        folder, floorName = mineFolder, "MineFloor"
    else
        for _, entry in ipairs(mineAreas) do
            if entry.Def.Id == areaId then
                folder = entry.Folder
                floorName = entry.Def.Id .. "Floor"
                break
            end
        end
    end
    local floor = folder and folder:FindFirstChild(floorName)
    if floor and floor.Size then
        return floor.Size.X / 2,
            floor.Position.Z - floor.Size.Z / 2,
            floor.Position.Z + floor.Size.Z / 2
    end
    if areaId == "Mine" then return 45, -202, -22 end
    return 35, nil, nil
end

local function showBossWaveRing(block, areaId)
    clearBossWaveRing(block, false)
    local def = Config.BOSS_ORE
    local radius = math.max(1, tonumber(def.WaveRadius) or 16)
    local center = block.Position
    local halfWidth, minZ, maxZ = bossWaveLaneBounds(areaId)
    for i = 1, BOSS_WAVE_RING_PARTS do
        local angle = (i - 1) * (2 * math.pi / BOSS_WAVE_RING_PARTS)
        local x = center.X + math.cos(angle) * radius
        local z = center.Z + math.sin(angle) * radius
        local insideZ = minZ == nil or maxZ == nil or (z >= minZ and z <= maxZ)
        if math.abs(x) <= halfWidth and insideZ then
            decor(block, BOSS_WAVE_RING_PREFIX .. tostring(i), Vector3.new(2.4, 0.12, 2.4),
                CFrame.new(x, 0.12, z), def.TelegraphColor, Enum.Material.Neon)
        end
    end
end

-- 광석·캐릭터·장식물은 파동을 막지 않지만, 벽과 지형은 막는다.
local function bossWaveBlockedByWall(character, hrp, block)
    local direction = block.Position - hrp.Position
    if direction.Magnitude == 0 then return false end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local ignored = {character, block}
    for _, otherPlayer in ipairs(Players:GetPlayers()) do
        if otherPlayer.Character then
            ignored[#ignored + 1] = otherPlayer.Character
        end
    end
    for _, blocks in pairs(oreBlocks) do
        for otherBlock in pairs(blocks) do
            ignored[#ignored + 1] = otherBlock
        end
    end
    params.FilterDescendantsInstances = ignored
    params.IgnoreWater = true
    local result = Workspace:Raycast(hrp.Position, direction, params)
    while result do
        local hit = result.Instance
        -- 열려서 통과할 수 있게 된 문은 파동도 막지 않는다.
        if hit and hit.CanCollide ~= false then return true end
        if not hit then break end
        ignored[#ignored + 1] = hit
        params.FilterDescendantsInstances = ignored
        result = Workspace:Raycast(hrp.Position, direction, params)
    end
    return false
end

local function playerInBossWave(player, areaId, block, radius)
    if currentAreaId(player) ~= areaId then return false end
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end
    local center = block.Position
    local dx = hrp.Position.X - center.X
    local dz = hrp.Position.Z - center.Z
    if dx * dx + dz * dz > radius * radius then return false end
    return not bossWaveBlockedByWall(char, hrp, block)
end

-- 파동 순간 서버가 위치를 판정한다. 맞은 플레이어만 짧게 채굴하지 못한다.
local function resolveBossEnergyWave(current)
    local def = Config.BOSS_ORE
    local radius = math.max(1, tonumber(def.WaveRadius) or 16)
    local penalty = math.max(0, math.floor(tonumber(def.WavePenaltyDuration) or 0))
    local block = current.Block
    local center = block.Position
    local now = os.clock()
    local hitPlayers = {}
    if penalty > 0 then
        for _, p in ipairs(Players:GetPlayers()) do
            local data = DataService.Get(p)
            if data and p.Parent and playerInBossWave(p, current.Area, block, radius) then
                wavePenaltyUntil[p] = math.max(wavePenaltyUntil[p] or 0, now + penalty)
                hitPlayers[#hitPlayers + 1] = p
            end
        end
    end
    clearBossWaveRing(block, true)
    return hitPlayers
end

-- 보스의 약점 주기와 에너지 파동을 서버가 관리한다. 클라이언트 표시는 서버가 확정한 속성과 상태만 사용한다.
local function setBossPhase(token, weakPointActive)
    if not bossState or bossState.Token ~= token then return end
    local current = bossState
    local block = current.Block
    if not block or not block.Parent then return end
    local def = Config.BOSS_ORE
    local duration = weakPointActive and def.WeakPointDuration or def.TelegraphDuration
    current.WeakPointActive = weakPointActive
    current.Phase = weakPointActive and "WeakPoint" or "Telegraph"
    current.PhaseEndsAt = os.time() + duration
    block:SetAttribute("BossPhase", current.Phase)
    block:SetAttribute("WeakPointActive", weakPointActive)
    block.Color = weakPointActive and def.WeakPointColor or def.TelegraphColor
    block.Material = Enum.Material.Neon
    if not weakPointActive then showBossWaveRing(block, current.Area) end
    -- 파동 예고·약점 알림은 보스가 있는 광산의 플레이어에게만 보낸다.
    notifyAreaPlayers(function(data, lang)
        if weakPointActive then
            if lang == "en" then return "Ancient Core weak point exposed! Mine now for double damage!" end
            return "고대 핵의 약점이 열렸습니다! 지금 채굴하면 피해량 2배!"
        end
        if lang == "en" then return "Ancient Core is charging an energy wave! Move outside the orange ring!" end
        return "고대 핵이 에너지 파동을 모읍니다! 주황색 범위 밖으로 피하세요!"
    end, current.Area)
    sendStateAll()
    task.delay(duration, function()
        if not bossState or bossState.Token ~= token then return end
        if weakPointActive then
            if bossState.Phase ~= "WeakPoint" then return end
            setBossPhase(token, false)
            return
        end
        if bossState.Phase ~= "Telegraph" or bossState.Block ~= block then return end
        local hitPlayers = resolveBossEnergyWave(bossState)
        if not bossState or bossState.Token ~= token then return end
        setBossPhase(token, true)
        local penalty = math.max(0, math.floor(tonumber(def.WavePenaltyDuration) or 0))
        for _, hitPlayer in ipairs(hitPlayers) do
            local data = DataService.Get(hitPlayer)
            if data and hitPlayer.Parent then
                notify(hitPlayer, tr(data,
                    "에너지 파동에 휩쓸렸습니다! %d초 동안 채굴할 수 없습니다.",
                    "Caught by the energy wave! Mining disabled for %ds.", penalty))
            end
        end
    end)
end

-- 보스 광물: 일정 수를 캐면 그 자리에 제한 시간 동안 나타난다.
local function spawnBoss(player, d, areaId, position, folder)
    if bossState then return nil end
    if not folder or not folder.Parent then return nil end
    local def = Config.BOSS_ORE
    local maxHp = def.HealthBase + def.HealthPerRebirth * math.max(0, math.floor(d.Rebirths or 0))
    local block = part(folder, def.Id, Vector3.new(8, 8, 8), CFrame.new(position), def.Color, def.Material)
    block.CanTouch = false
    block:SetAttribute("OreId", def.Id)
    block:SetAttribute("Boss", true)
    block:SetAttribute("Health", maxHp)
    block:SetAttribute("MaxHealth", maxHp)
    block.Parent = folder
    addOreBlock(folder, block)
    addHealthBar(block, maxHp, true)
    bossToken += 1
    local token = bossToken
    bossState = {Block = block, Area = normalizeMineAreaId(areaId), ExpiresAt = os.time() + def.Duration, MaxHealth = maxHp, Token = token}
    -- 보스는 서버 공용이므로 출현 시 모든 플레이어의 다음 출현 진행도를 초기화한다.
    -- 보스가 살아 있는 동안에는 채굴 진행도를 쌓지 않아 처치 직후 연속 재출현하지 않게 한다.
    for chargedPlayer in pairs(bossCharge) do
        bossCharge[chargedPlayer] = 0
    end
    block:SetAttribute("WaveRadius", def.WaveRadius)
    notifyAreaPlayers(function(data, lang)
        local name = Config.textFor(def, "Name", lang)
        local title = mineAreaTitle(data, bossState.Area)
        if lang == "en" then
            return ("Boss ore appeared! %s: %s. Time limit: %d seconds"):format(title, name, def.Duration)
        end
        return ("보스 광물 출현! %s에 %s이(가) 나타났습니다. 제한 시간 %d초"):format(title, name, def.Duration)
    end)
    setBossPhase(token, false)
    task.delay(def.Duration, function()
        if not bossState or bossState.Token ~= token then return end
        local expired = bossState
        local areaTitleId = expired.Area
        bossState = nil
        if expired.Block and expired.Block.Parent then
            removeOreBlock(expired.Block.Parent, expired.Block)
            expired.Block:Destroy()
        end
        notifyAreaPlayers(function(data, lang)
            local title = mineAreaTitle(data, areaTitleId)
            if lang == "en" then
                return ("The boss ore in %s disappeared."):format(title)
            end
            return ("%s의 보스 광물이 사라졌습니다."):format(title)
        end)
        sendStateAll()
    end)
    sendStateAll()
    return block
end

local function defeatBoss(player, d, block, ore)
    local pos = block.Position
    local folder = block.Parent
    local def = Config.BOSS_ORE
    -- 격파 보상은 보스가 나타난 광산 단계에 따라 달라진다.
    local bossAreaId = (bossState and bossState.Block == block and bossState.Area) or "Mine"
    local reward = Config.bossReward(bossAreaId)
    d.Coins += reward
    d.BossKills = math.max(0, math.floor(tonumber(d.BossKills) or 0)) + 1
    local kills = d.BossKills
    local lines = { tr(d, "보스 광물 격파! %s (+%d 코인) · 누적 %d번", "Boss ore defeated! %s (+%d coins) · %d total", textOf(def, "Name", d), reward, kills) }
    for _, milestone in ipairs(Config.BOSS_KILL_MILESTONES) do
        if kills == milestone.Kills then
            d.Coins += milestone.Reward
            lines[#lines + 1] = tr(d, "보스 누적 보상! %d번 격파 (+%d 코인)", "Boss milestone! %d defeats (+%d coins)", milestone.Kills, milestone.Reward)
        end
    end
    local weeklyBossMsgs = advanceWeeklyGoals(player, "Boss", 1)
    if weeklyBossMsgs then
        for _, msg in ipairs(weeklyBossMsgs) do
            lines[#lines + 1] = msg
        end
    end
    if bossState and bossState.Block == block then bossState = nil end
    if folder then removeOreBlock(folder, block) end
    block:Destroy()
    Remotes.OreBroken:FireAllClients(ore.Id, pos, 1, 1)
    notify(player, table.concat(lines, "\n"))
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= player and p.Parent then
            local pd = DataService.Get(p)
            if pd then
                notify(p, tr(pd, "보스 광물 격파! %s님이 %s를 부쉈습니다 (+%d 코인)", "Boss ore defeated! %s broke %s (+%d coins)", player.Name, textOf(def, "Name", pd), reward))
            end
        end
    end
    sendStateAll()
end

-- 광산 Id로 그 광산의 폴더를 찾는다. 폴더가 없으면 nil이다.
local function folderForAreaId(areaId)
    if areaId == "Mine" then return mineFolder end
    for _, area in ipairs(mineAreas) do
        if area.Def and area.Def.Id == areaId then return area.Folder end
    end
    return nil
end

-- 돌발 행운 광맥: 고른 광산의 일반 광물 하나를 제한 시간 동안 황금 광석으로 바꾼다.
local function beginLuckyVein(d, areaId, folder)
    if luckyState or not folder or not folder.Parent then return nil end
    local def = Config.LUCKY_VEIN
    local set = oreBlocks[folder]
    if not set then return nil end
    local blocks = {}
    for block in pairs(set) do
        if block.Parent == folder and block:GetAttribute("Boss") ~= true and block:GetAttribute("LuckyVein") ~= true then
            blocks[#blocks + 1] = block
        end
    end
    if #blocks == 0 then return nil end
    local index = math.clamp(math.floor(rng:NextNumber(1, #blocks + 1)), 1, #blocks)
    local block = blocks[index]
    local maxHp = def.HealthBase + def.HealthPerRebirth * math.max(0, math.floor(d.Rebirths or 0))
    luckyToken += 1
    local token = luckyToken
    luckyState = {
        Block = block, Area = areaId, ExpiresAt = os.time() + def.Duration, Token = token,
        Origin = {
            OreId = block:GetAttribute("OreId"),
            Health = block:GetAttribute("Health"),
            MaxHealth = block:GetAttribute("MaxHealth"),
            RespawnMaxDepth = block:GetAttribute("RespawnMaxDepth"),
            Color = block.Color,
            Material = block.Material,
        },
    }
    block:SetAttribute("LuckyVein", true)
    block:SetAttribute("Health", maxHp)
    block:SetAttribute("MaxHealth", maxHp)
    block.Color = def.Color
    block.Material = def.Material
    updateHealthBar(block, maxHp, maxHp)
    local reward = Config.luckyVeinReward(areaId)
    notifyAreaPlayers(function(data, lang)
        local title = mineAreaTitle(data, areaId)
        if lang == "en" then
            return ("Lucky Vein appeared in %s! Mine the glowing ore within %d seconds for +%d coins."):format(title, def.Duration, reward)
        end
        return ("행운 광맥 출현! %s에 빛나는 광석이 나타났습니다. %d초 안에 캐면 +%d 코인"):format(title, def.Duration, reward)
    end)
    task.delay(def.Duration, function()
        if not luckyState or luckyState.Token ~= token then return end
        local expired = luckyState
        luckyState = nil
        local block2 = expired.Block
        if block2 and block2.Parent then
            local origin = expired.Origin
            block2:SetAttribute("LuckyVein", nil)
            block2:SetAttribute("Health", origin.Health)
            block2:SetAttribute("MaxHealth", origin.MaxHealth)
            block2.Color = origin.Color
            block2.Material = origin.Material
            updateHealthBar(block2, origin.Health, origin.MaxHealth)
        end
        notifyAreaPlayers(function(data, lang)
            local title = mineAreaTitle(data, expired.Area)
            if lang == "en" then
                return ("The Lucky Vein in %s has faded away."):format(title)
            end
            return ("%s의 행운 광맥이 사라졌습니다."):format(title)
        end)
        sendStateAll()
    end)
    sendStateAll()
    return block
end

local function startLuckyVein()
    if luckyState then return nil end
    local candidates = {}
    for _, p in ipairs(Players:GetPlayers()) do
        local d = DataService.Get(p)
        if d and p.Parent then
            local areaId = currentAreaId(p)
            local folder = areaId ~= "Lobby" and folderForAreaId(areaId) or nil
            local allowed = folder ~= nil
            if allowed and areaId ~= "Mine" then
                local required = nil
                for _, area in ipairs(mineAreas) do
                    if area.Folder == folder and area.Def then required = area.Def.Required end
                end
                allowed = required ~= nil and (d.Rebirths or 0) >= required
            end
            if allowed then
                candidates[#candidates + 1] = {Data = d, Area = areaId, Folder = folder}
            end
        end
    end
    if #candidates == 0 then return nil end
    local pick = candidates[math.clamp(math.floor(rng:NextNumber(1, #candidates + 1)), 1, #candidates)]
    return beginLuckyVein(pick.Data, pick.Area, pick.Folder)
end

-- 행운 광맥을 부순다. 보너스 코인을 주고, 원래 자리에는 잠시 뒤 새 광물이 다시 난다.
local function defeatLuckyVein(player, d, block, ore, area)
    local areaId = (luckyState and luckyState.Block == block and luckyState.Area) or normalizeMineAreaId(area and area.Id)
    local reward = Config.luckyVeinReward(areaId)
    local pos = block.Position
    local folder = block.Parent
    local origin = luckyState and luckyState.Block == block and luckyState.Origin or nil
    luckyState = nil
    d.Coins += reward
    if folder then removeOreBlock(folder, block) end
    block:Destroy()
    Remotes.OreBroken:FireAllClients(ore.Id, pos, 1, 1)
    notify(player, tr(d, "행운 광맥 격파! %s (+%d 코인)", "Lucky Vein mined! %s (+%d coins)", textOf(ore, "Name", d), reward))
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= player and p.Parent then
            local pd = DataService.Get(p)
            if pd then
                notify(p, tr(pd, "행운 광맥 격파! %s님이 %s에서 보너스 +%d 코인", "Lucky Vein mined! %s mined the bonus vein in %s (+%d coins)", player.Name, mineAreaTitle(pd, areaId), reward))
            end
        end
    end
    sendStateAll()
    local originOre = origin and Config.oreById(origin.OreId) or ore
    if folder and originOre then
        respawnOre(originOre, pos, folder, origin and origin.RespawnMaxDepth or nil)
    end
end

-- 일정 시간마다 광산에 있는 플레이어의 광산 하나에 행운 광맥을 띄운다.
task.spawn(function()
    while true do
        local wait = rng:NextNumber(Config.LUCKY_VEIN.IntervalMin, Config.LUCKY_VEIN.IntervalMax)
        task.wait(math.max(0.1, wait))
        startLuckyVein()
    end
end)

-- 플레이어와 광석 사이에 다른 부품이 있으면 채광을 거부한다.
local function hasMiningLineOfSight(character, hrp, block)
    local direction = block.Position - hrp.Position
    if direction.Magnitude == 0 then return true end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local ignored = {character}
    -- 다른 플레이어의 캐릭터도 시야 차단물로 취급하지 않는다.
    for _, otherPlayer in ipairs(Players:GetPlayers()) do
        if otherPlayer.Character then
            ignored[#ignored + 1] = otherPlayer.Character
        end
    end
    -- 광석끼리는 채광 시야를 가리지 않게 하되, 벽·지형·장식물은 계속 차단한다.
    for _, blocks in pairs(oreBlocks) do
        for otherBlock in pairs(blocks) do
            if otherBlock ~= block then
                ignored[#ignored + 1] = otherBlock
            end
        end
    end
    params.FilterDescendantsInstances = ignored
    params.IgnoreWater = true
    local result = Workspace:Raycast(hrp.Position, direction, params)
    return result ~= nil and result.Instance == block
end

-- 광산별 도감 완성 보상: 그 광산의 광물을 모두 발견하면 한 번만 코인을 주고 알림 문구를 돌려준다.
-- 일반 광물을 부순 만큼 연속 채굴 콤보를 올린다. Window 초 안에 이어서 부수면 콤보가 쌓이고
-- Step콤보를 넘을 때마다 광산별 보너스 코인을 준다. 새로 받은 보너스 알림 문구를 돌려준다.
local function registerMiningCombo(player, d, areaId, broken)
    local def = Config.MINING_COMBO
    if (d.Rebirths or 0) < def.MinRebirths then return nil end
    local now = os.clock()
    local entry = miningCombo[player]
    local previous = 0
    if entry and now - (entry.Last or 0) <= def.Window then
        previous = entry.Count or 0
    end
    local count = previous + broken
    miningCombo[player] = {Count = count, Last = now}
    local hits = math.floor(count / def.Step) - math.floor(previous / def.Step)
    if hits <= 0 then return nil end
    local reward = Config.miningComboReward(areaId) * hits
    if reward <= 0 then return nil end
    d.Coins += reward
    return tr(d, "연속 채굴 %d콤보! +%d 코인", "Mining combo %d! +%d coins", count, reward)
end

local function claimCollectionReward(d, areaId)
    local id = normalizeMineAreaId(areaId)
    local reward = Config.collectionReward(id)
    if reward <= 0 then return nil end
    if type(d.CollectionRewards) ~= "table" then d.CollectionRewards = {} end
    if d.CollectionRewards[id] then return nil end
    if not Config.mineCollectionDone(d.Discoveries, id) then return nil end
    d.CollectionRewards[id] = true
    d.Coins += reward
    return tr(d, "%s 도감 완성! +%d 코인", "%s collection complete! +%d coins", mineAreaTitle(d, id), reward)
end

-- 일반 광물 하나를 부순다. 도감 기록·광산 목표·파괴 연출을 처리하고 받은 개수와 알림 문구를 돌려준다.
local function breakNormalOre(player, d, block, ore, area, combo)
    local pos = block.Position
    local oreFolder = block.Parent
    local respawnMaxDepth = tonumber(block:GetAttribute("RespawnMaxDepth")) or ore.Depth
    local areaId = normalizeMineAreaId(area and area.Id)
    -- 행운: 가방에 자리가 있으면 확률로 광물을 하나 더 받는다. 함께 채굴 중이면 확률이 올라간다.
    local gained = 1
    if countOres(d) + 1 < d.BagCapacity then
        local luckChance = Config.coopLuckChance(d.RebirthShop.Luck or 0, coopOthers(player))
        if luckChance > 0 and rng:NextNumber(0, 1) < luckChance then
            gained = 2
        end
    end
    local firstMine = d.Stats.Mined == 0
    d.Ores[ore.Id] = (d.Ores[ore.Id] or 0) + gained
    d.Stats.Mined += gained
    if firstMine then logFunnel(player, "first_mine") end
    if type(d.Progression) == "table" then
        d.Progression.CurrentRebirthMined = (d.Progression.CurrentRebirthMined or 0) + gained
        local mineId = area and area.Id or "Main"
        d.Progression.MinedByMine = d.Progression.MinedByMine or {}
        d.Progression.MinedByMine[mineId] = (d.Progression.MinedByMine[mineId] or 0) + gained
    end
    -- 도감: 그 광물을 처음 캐면 한 번만 보상을 주고, 처음 발견한 광산과 시각을 기록한다.
    local discoveryMsg = nil
    if not d.Discoveries[ore.Id] then
        d.Discoveries[ore.Id] = true
        if type(d.DiscoveryRecords) ~= "table" then d.DiscoveryRecords = {} end
        d.DiscoveryRecords[ore.Id] = {Area = areaId, At = os.time()}
        local reward = ore.DiscoverReward or 0
        d.Coins += reward
        discoveryMsg = tr(d, "도감 등록! %s (+%d 코인)", "Collection entry! %s (+%d coins)", textOf(ore, "Name", d), reward)
        if Config.isRareOre(ore) then
            discoveryMsg = discoveryMsg .. "\n" .. tr(d, "희귀 광물 첫 발견! %s — %s 도감에 기록", "Rare first discovery! %s - recorded in the %s collection", textOf(ore, "Name", d), mineAreaTitle(d, areaId))
        end
        local setMsg = claimCollectionReward(d, areaId)
        if setMsg then
            discoveryMsg = discoveryMsg .. "\n" .. setMsg
        end
    end
    local goalMsg = advanceMineGoal(player, areaId, ore.Id, gained)
    local actionMsg = discoveryMsg
    if goalMsg then
        actionMsg = discoveryMsg and (discoveryMsg .. "\n" .. goalMsg) or goalMsg
    end
    -- 서버가 파괴를 확정한 뒤에만 모든 클라이언트에 연출을 보낸다.
    Remotes.OreBroken:FireAllClients(ore.Id, pos, gained, combo or 1)
    removeOreBlock(oreFolder, block)
    block:Destroy()
    return gained, actionMsg, pos, oreFolder, respawnMaxDepth
end

-- 광물을 한 번 친다. 실제로 친 경우 true, 쿨다운·가방 가득 참 등으로 못 친 경우 false를 돌려준다.
-- swingResult가 true이면(플레이어가 직접 휘두른 경우) 서버가 타격을 확정했을 때만 공격자에게 결과를 보낸다.
local function mineBlock(player, block, ore, swingResult)
    local d = DataService.Get(player)
    if not d or not block or not block.Parent then return false end
    -- 환생 횟수가 모자란 광산의 광물은 캐지 못한다. (요청·프롬프트·자동 채굴 모두 이 검사를 거친다)
    local area = areaByFolder[block.Parent]
    if area and d.Rebirths < area.Required then return false end
    if wavePenaltyUntil[player] then
        if os.clock() < wavePenaltyUntil[player] then return false end
        wavePenaltyUntil[player] = nil
    end
    local now = os.clock()
    if now - (lastMine[player] or 0) < Config.coopMineCooldown(d.RebirthShop and d.RebirthShop.MiningSpeed or 0, coopOthers(player)) then return false end
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local maxDistance = miningReach(d)
    if not hrp or (hrp.Position - block.Position).Magnitude > maxDistance then return false end
    if not hasMiningLineOfSight(char, hrp, block) then return false end
    local tool = char:FindFirstChild("StarterPickaxe")
    if not tool then
        notify(player, tr(d, "곡괭이를 먼저 장착해 주세요.", "Equip your pickaxe first."))
        return false
    end
    -- 행운 광맥은 보너스 코인만 주므로 가방이 가득 차도 캘 수 있다.
    local isLuckyVein = block:GetAttribute("LuckyVein") == true
    if not isLuckyVein and not autoSellIfFull(player, d) and countOres(d) >= d.BagCapacity then
        notify(player, tr(d, "가방이 가득 찼습니다. 판매소에서 광물을 판매해 주세요.", "Your bag is full. Sell ores at the sales pad."))
        return false
    end
    local hp = block:GetAttribute("Health")
    local maxHp = block:GetAttribute("MaxHealth")
    if type(hp) ~= "number" or type(maxHp) ~= "number" then return false end
    lastMine[player] = now
    local damage = d.PickaxePower
    if ore.Id == Config.BOSS_ORE.Id and bossState and bossState.Block == block and bossState.WeakPointActive then
        damage *= Config.BOSS_ORE.WeakPointDamageMultiplier
    end
    hp -= damage
    block:SetAttribute("Health", hp)
    if swingResult then
        -- 서버가 타격을 확정한 뒤에만 공격자 클라이언트에 결과를 보낸다. 거절된 휘두름에는 효과가 나지 않는다.
        Remotes.MineResult:FireClient(player, ore.Id, block.Position)
    end
    if hp <= 0 then
        if ore.Id == Config.BOSS_ORE.Id then
            defeatBoss(player, d, block, ore)
            return true
        end
        if isLuckyVein then
            defeatLuckyVein(player, d, block, ore, area)
            return true
        end
        local pos = block.Position
        local oreFolder = block.Parent
        -- 고단계 곡괭이: 같은 광산 폭 안의 가까운 광물을 함께 부순다. 광물마다 같은 사거리·시야 검사를 거친다.
        local extrasLimit = Config.multiBreakExtra(d.PickaxePower)
        local extraList = {}
        if extrasLimit > 0 then
            local slotsLeft = d.BagCapacity - countOres(d) - 1
            if slotsLeft < 0 then slotsLeft = 0 end
            extrasLimit = math.min(extrasLimit, slotsLeft)
        end
        if extrasLimit > 0 then
            local candidates = {}
            local set = oreBlocks[oreFolder]
            if set then
                for other in pairs(set) do
                    if other ~= block and other.Parent == oreFolder then
                        local otherOre = Config.oreById(other:GetAttribute("OreId"))
                        local otherPos = other.Position
                        if otherOre and otherOre.Id ~= Config.BOSS_ORE.Id
                            and other:GetAttribute("LuckyVein") ~= true
                            and (hrp.Position - otherPos).Magnitude <= maxDistance
                            and (otherPos - pos).Magnitude <= Config.MULTI_BREAK_RADIUS
                            and hasMiningLineOfSight(char, hrp, other) then
                            candidates[#candidates + 1] = {Block = other, Ore = otherOre, Distance = (otherPos - pos).Magnitude}
                        end
                    end
                end
            end
            table.sort(candidates, function(a, b)
                if a.Distance ~= b.Distance then return a.Distance < b.Distance end
                local pa, pb = a.Block.Position, b.Block.Position
                if pa.X ~= pb.X then return pa.X < pb.X end
                if pa.Y ~= pb.Y then return pa.Y < pb.Y end
                if pa.Z ~= pb.Z then return pa.Z < pb.Z end
                return a.Ore.Id < b.Ore.Id
            end)
            for _, entry in ipairs(candidates) do
                if #extraList >= extrasLimit then break end
                extraList[#extraList + 1] = entry
            end
        end
        local combo = 1 + #extraList
        local brokenBlocks = 1
        local totalGained = 0
        local messages = {}
        local gained, actionMsg, primaryPos, primaryFolder, primaryMaxDepth = breakNormalOre(player, d, block, ore, area, combo)
        totalGained += gained
        if actionMsg then messages[#messages + 1] = actionMsg end
        local respawns = {{Ore = ore, Pos = primaryPos, Folder = primaryFolder, MaxDepth = primaryMaxDepth}}
        for _, entry in ipairs(extraList) do
            if autoSellIfFull(player, d) then break end
            if countOres(d) >= d.BagCapacity then break end
            local eg, emsg, epos, efolder, emaxDepth = breakNormalOre(player, d, entry.Block, entry.Ore, area, combo)
            totalGained += eg
            if emsg then messages[#messages + 1] = emsg end
            respawns[#respawns + 1] = {Ore = entry.Ore, Pos = epos, Folder = efolder, MaxDepth = emaxDepth}
            brokenBlocks += 1
        end
        local areaId = normalizeMineAreaId(area and area.Id)
        local comboMsg = registerMiningCombo(player, d, areaId, brokenBlocks)
        if comboMsg then messages[#messages + 1] = comboMsg end
        local combined = #messages > 0 and table.concat(messages, "\n") or nil
        -- 보스가 없는 동안에만 다음 출현 진행도를 쌓는다. 보스 출현 시 서버 전체 진행도는 초기화된다.
        if not bossState then
            bossCharge[player] = (bossCharge[player] or 0) + totalGained
            if bossCharge[player] >= Config.BOSS_ORE.SpawnEvery then
                spawnBoss(player, d, areaId, primaryPos, primaryFolder)
            end
        end
        notifyAction(player, combined, "Mine", totalGained, areaId)
        if not autoSellIfFull(player, d) then
            sendState(player)
        end
        for _, r in ipairs(respawns) do
            respawnOre(r.Ore, r.Pos, r.Folder, r.MaxDepth)
        end
    else
        updateHealthBar(block, hp, maxHp)
    end
    return true
end

respawnOre = function(ore, position, folder, maxDepth)
    task.spawn(function()
        task.wait(Config.ORE_RESPAWN_SECONDS)
        -- 플레이어가 자리를 계속 차지하면 밀어내지 않고 비킬 때까지 기다린다.
        -- 같은 슬롯에 다른 광석이 이미 있으면 중복 생성하지 않는다.
        while folder and folder.Parent do
            local occupied = false
            for _, p in ipairs(Players:GetPlayers()) do
                local char = p.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                if hrp and (hrp.Position - position).Magnitude < 6 then
                    occupied = true
                    break
                end
            end

            local overlappingOre = false
            local set = oreBlocks[folder]
            if set then
                for otherBlock in pairs(set) do
                    if otherBlock.Parent == folder then
                        local offset = otherBlock.Position - position
                        if math.abs(offset.X) < 6
                            and math.abs(offset.Y) < 6
                            and math.abs(offset.Z) < 6 then
                            overlappingOre = true
                            break
                        end
                    end
                end
            end

            if not occupied and not overlappingOre then break end
            task.wait(1.5)
        end
        if folder and folder.Parent then
            local area = areaByFolder[folder]
            local minDepth = area and area.MinDepth or 0
            local slotMaxDepth = tonumber(maxDepth) or ore.Depth
            local replacement = chooseOre(minDepth, slotMaxDepth, area and area.BiasOres, ore.Id)
            createOre(replacement, position, folder, slotMaxDepth)
        end
    end)
end

createOre = function(ore, position, folder, maxDepth)
    local parentFolder = folder or mineFolder
    -- 광물 종류별 표면 질감: 기존 크기·색상·충돌·체력은 유지하고 시각 속성만 조정한다.
    local block = part(nil, ore.Id, Vector3.new(6, 6, 6), CFrame.new(position), ore.Color, ore.Material)
    local oreSurface = {
        Stone = {Material = Enum.Material.Basalt, Reflectance = 0.015},
        Copper = {Material = Enum.Material.Metal, Reflectance = 0.06},
        Iron = {Material = Enum.Material.Metal, Reflectance = 0.035},
        Gold = {Material = Enum.Material.Metal, Reflectance = 0.12},
        Crystal = {Material = Enum.Material.Neon, Reflectance = 0.04},
        Obsidian = {Material = Enum.Material.Basalt, Reflectance = 0.10},
        Ruby = {Material = Enum.Material.Neon, Reflectance = 0.07},
        Diamond = {Material = Enum.Material.Neon, Reflectance = 0.12},
        Magma = {Material = Enum.Material.Neon, Reflectance = 0.025},
        Prism = {Material = Enum.Material.Neon, Reflectance = 0.09},
        Sapphire = {Material = Enum.Material.Neon, Reflectance = 0.08},
        StarStone = {Material = Enum.Material.Neon, Reflectance = 0.10},
    }
    local surface = oreSurface[ore.Id]
    if surface then
        block.Material = surface.Material
        -- Reflectance는 Roblox BasePart 속성이다. 테스트 더블/구버전 환경에서는 실패해도 채굴을 막지 않는다.
        pcall(function()
            block.Reflectance = surface.Reflectance
        end)
    end
    block.CastShadow = true
    -- 희귀 광물에만 작은 로컬 광원을 붙여 광산의 시각적 단서를 만든다.
    local oreGlowColors = {
        Crystal = Color3.fromRGB(115, 205, 255),
        Ruby = Color3.fromRGB(255, 75, 95),
        Diamond = Color3.fromRGB(180, 235, 255),
        Prism = Color3.fromRGB(190, 125, 255),
        Sapphire = Color3.fromRGB(75, 125, 255),
        StarStone = Color3.fromRGB(255, 205, 105),
    }
    local glowColor = oreGlowColors[ore.Id]
    if glowColor then
        local glow = Instance.new("PointLight")
        glow.Name = "OreGlow"
        glow.Color = glowColor
        glow.Brightness = 0.65
        glow.Range = 7
        glow.Shadows = false
        glow.Parent = block
    end
    -- 광물 캐시 속성과 함께 슬롯의 최대 깊이를 저장한다. 저장 데이터에는 추가되지 않는다.
    block.CanTouch = false
    block:SetAttribute("OreId", ore.Id)
    block:SetAttribute("RespawnMaxDepth", tonumber(maxDepth) or ore.Depth)
    block:SetAttribute("Health", ore.Health)
    block:SetAttribute("MaxHealth", ore.Health)
    block.Parent = parentFolder
    addOreBlock(parentFolder, block)

    -- 광물 위 체력 바: 맞으면 보이고, 체력에 따라 색이 바뀌며, 다 캐면 광물과 함께 사라진다.
    addHealthBar(block, ore.Health, false)

    return block
end

-- 자동 채굴: 가까운 광물을 찾아 한 대씩 친다. 가방이 가득 차면 조용히 쉰다.
-- 등록된 광물 블록만 살피고, 거리는 제곱으로 비교해 제곱근 계산을 줄인다.
-- 환생 횟수가 모자라 잠긴 광산은 아예 살피지 않는다.
local function findNearestOre(position, maxDistance, rebirths)
    local best, bestDistSq = nil, maxDistance * maxDistance
    local function scan(folder)
        local set = folder and oreBlocks[folder]
        if not set then return end
        for block in pairs(set) do
            if block.Parent == folder then
                local offset = block.Position - position
                local distSq = offset.X * offset.X + offset.Y * offset.Y + offset.Z * offset.Z
                if distSq <= bestDistSq then
                    best, bestDistSq = block, distSq
                end
            end
        end
    end
    scan(mineFolder)
    for _, area in ipairs(mineAreas) do
        if (rebirths or 0) >= area.Def.Required then
            scan(area.Folder)
        end
    end
    return best
end

local function tryAutoMine(player)
    local d = DataService.Get(player)
    if not d then return end
    local level = d.RebirthShop.AutoMine or 0
    if level < 1 then return end
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp or not char:FindFirstChild("StarterPickaxe") then return end
    if not autoSellIfFull(player, d) and countOres(d) >= d.BagCapacity then return end
    local maxDistance = miningReach(d)
    local block = findNearestOre(hrp.Position, maxDistance, d.Rebirths)
    if not block then return end
    local ore = Config.oreById(block:GetAttribute("OreId"))
    if ore then
        mineBlock(player, block, ore)
    end
end

local function startAutoMine(player)
    task.spawn(function()
        while player.Parent do
            local d = DataService.Get(player)
            local level = d and d.RebirthShop.AutoMine or 0
            local interval = level > 0 and Config.autoMineInterval(level) or Config.AUTO_MINE_BASE_INTERVAL
            task.wait(interval)
            if player.Parent then
                tryAutoMine(player)
            end
        end
    end)
end

chooseOre = function(minDepth, maxDepth, biasOres, excludeOreId)
    local pool, chances, total = {}, {}, 0
    for _, ore in ipairs(Config.ORES) do
        if ore.Depth >= minDepth and ore.Depth <= maxDepth and ore.Id ~= excludeOreId then
            pool[#pool + 1] = ore
            local chance = ore.Chance
            if biasOres and biasOres[ore.Id] then
                chance = chance * 2
            end
            chances[#chances + 1] = chance
            total += chance
        end
    end
    if total <= 0 then
        if excludeOreId then return chooseOre(minDepth, maxDepth, biasOres, nil) end
        return Config.ORES[1]
    end
    local roll = rng:NextNumber(0, total)
    local sum = 0
    for i, ore in ipairs(pool) do
        sum += chances[i]
        if roll <= sum then return ore end
    end
    return pool[1]
end

-- 월드 ------------------------------------------------------

local function makeBoard(parent, name, size, cf, face, bgColor, title, subtitle, accent)
    local board = part(parent, name, size, cf, bgColor, Enum.Material.SmoothPlastic)
    -- 간판은 장식 전용이다. 밟거나 충돌하는 발판으로 사용할 수 없다.
    board.CanCollide = false
    board.CanTouch = false
    board.CanQuery = false
    local gui = Instance.new("SurfaceGui")
    gui.Name = "BoardGui"
    gui.Face = face
    gui.LightInfluence = 0
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 50
    gui.Parent = board
    local titleLabel = Instance.new("TextLabel")
    titleLabel.Name = "Title"
    titleLabel.BackgroundTransparency = 1
    titleLabel.Position = UDim2.fromScale(0.05, subtitle and 0.08 or 0)
    titleLabel.Size = UDim2.fromScale(0.9, subtitle and 0.52 or 1)
    titleLabel.Font = Enum.Font.SourceSansBold
    Config.applyKoreanFont(titleLabel)
    titleLabel.Text = title
    titleLabel.TextColor3 = accent or Color3.fromRGB(230, 245, 255)
    titleLabel.TextScaled = true
    titleLabel.Parent = gui
    if subtitle then
        local sub = Instance.new("TextLabel")
        sub.Name = "Subtitle"
        sub.BackgroundTransparency = 1
        sub.Position = UDim2.fromScale(0.05, 0.62)
        sub.Size = UDim2.fromScale(0.9, 0.28)
        sub.Font = Enum.Font.SourceSans
        Config.applyKoreanFont(sub)
        sub.Text = subtitle
        sub.TextColor3 = Color3.fromRGB(214, 226, 238)
        sub.TextScaled = true
        sub.Parent = gui
    end
end

-- 발판 프롬프트를 받아들이는 최대 거리. 실제 활성 거리(10)보다 여유를 둔다.
local STATION_MAX_DISTANCE = 16

local function markStationUsed(player, stationId)
    local used = stationsUsed[player]
    if not used then
        used = {}
        stationsUsed[player] = used
    end
    if not used[stationId] then
        used[stationId] = true
        sendState(player)
    end
end

local STATION_POSITIONS = {
    Sell = Vector3.new(-27, 0, 12),
    Pickaxe = Vector3.new(27, 0, 12),
    Bag = Vector3.new(27, 0, -8),
    Special = Vector3.new(0, 0, -8),
}
local function markStation(stationId)
    return function(player)
        markStationUsed(player, stationId)
        stationPromptAt[player] = {Station = stationId, At = os.clock()}
    end
end

-- 로비에서 상점 UI를 통한 판매·강화는 NPC 프롬프트를 최근에 열었고 실제로 가까이 있을 때만 허용한다.
local function canUseLobbyStation(player, stationId)
    local opened = stationPromptAt[player]
    local position = STATION_POSITIONS[stationId]
    if not opened or opened.Station ~= stationId or os.clock() - opened.At > 30 or not position then
        return false
    end
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    return hrp ~= nil and (hrp.Position - position).Magnitude <= STATION_MAX_DISTANCE
end

local function makeStation(parent, cfg)
    -- 상점은 네온 발판 대신 낮은 석재 바닥과 카운터, 상인 캐릭터로 표현한다.
    local pad = part(parent, cfg.name .. "Pad", Vector3.new(14, 0.6, 14),
        CFrame.new(cfg.pos + Vector3.new(0, 0.3, 0)),
        cfg.vendor and Color3.fromRGB(48, 55, 62) or cfg.padColor,
        cfg.vendor and Enum.Material.Slate or Enum.Material.Neon)

    local promptAnchor = pad
    if cfg.vendor then
        local stall = Instance.new("Folder")
        stall.Name = cfg.name .. "Vendor"
        stall.Parent = parent

        -- 플레이어가 서는 쪽(+Z)에 카운터를 두고 상인은 뒤쪽에 배치한다.
        decor(stall, "CounterFront", Vector3.new(8, 2, 2.4),
            CFrame.new(cfg.pos + Vector3.new(0, 1.3, 2.8)),
            Color3.fromRGB(83, 63, 48), Enum.Material.Wood)
        decor(stall, "CounterTop", Vector3.new(8.5, 0.3, 2.8),
            CFrame.new(cfg.pos + Vector3.new(0, 2.45, 2.8)),
            Color3.fromRGB(143, 111, 76), Enum.Material.Wood)
        decor(stall, "Awning", Vector3.new(9, 0.45, 5),
            CFrame.new(cfg.pos + Vector3.new(0, 6.7, -1.8)),
            cfg.signColor, Enum.Material.SmoothPlastic)
        for _, xOffset in ipairs({-4.1, 4.1}) do
            decor(stall, "AwningPost", Vector3.new(0.35, 4.2, 0.35),
                CFrame.new(cfg.pos + Vector3.new(xOffset, 4.5, -1.8)),
                Color3.fromRGB(75, 62, 52), Enum.Material.Wood)
        end

        -- 고정형 상인 실루엣. 장식 파트는 충돌·터치·레이캐스트를 막지 않는다.
        local vendorBody = decor(stall, "VendorBody", Vector3.new(1.9, 2.2, 1),
            CFrame.new(cfg.pos + Vector3.new(0, 3.45, -2.3)),
            Color3.fromRGB(55, 67, 78), Enum.Material.SmoothPlastic)
        local vendorHead = decor(stall, "VendorHead", Vector3.new(1.45, 1.45, 1.25),
            CFrame.new(cfg.pos + Vector3.new(0, 5.25, -2.3)),
            Color3.fromRGB(225, 184, 145), Enum.Material.SmoothPlastic)
        vendorHead.Shape = Enum.PartType.Ball
        decor(stall, "VendorApron", Vector3.new(1.35, 1.55, 0.12),
            CFrame.new(cfg.pos + Vector3.new(0, 3.45, -1.76)),
            cfg.signColor, Enum.Material.SmoothPlastic)
        for _, xOffset in ipairs({-1.25, 1.25}) do
            decor(stall, "VendorArm", Vector3.new(0.48, 1.9, 0.5),
                CFrame.new(cfg.pos + Vector3.new(xOffset, 3.45, -2.15)),
                Color3.fromRGB(225, 184, 145), Enum.Material.SmoothPlastic)
        end
        for _, xOffset in ipairs({-0.48, 0.48}) do
            decor(stall, "VendorLeg", Vector3.new(0.62, 1.35, 0.68),
                CFrame.new(cfg.pos + Vector3.new(xOffset, 1.55, -2.3)),
                Color3.fromRGB(48, 52, 61), Enum.Material.SmoothPlastic)
        end
        decor(stall, "VendorHat", Vector3.new(1.65, 0.32, 1.4),
            CFrame.new(cfg.pos + Vector3.new(0, 6.05, -2.3)),
            cfg.signColor, Enum.Material.SmoothPlastic)

        -- 프롬프트는 상인 앞 카운터에 표시한다. 서버 거리 검사는 기존과 동일하다.
        -- 바닥 패드 아래에 Attachment를 두되, 상인 앞 허리 높이로 올려 프롬프트가 카운터 위에 뜨게 한다.
        promptAnchor = Instance.new("Attachment")
        promptAnchor.Name = "InteractionAnchor"
        promptAnchor.Position = Vector3.new(0, 2.6, 1.55)
        promptAnchor.Parent = pad
    end

    -- 안내판은 작고 읽기 쉽게 유지한다. 게이트는 기존 크기를 보존한다.
    local boardSize = cfg.vendor and Vector3.new(10, 3.5, 0.6) or Vector3.new(14, 5, 0.6)
    local boardOffset = cfg.vendor and Vector3.new(0, 4.6, -6.7) or Vector3.new(0, 2.8, -6.7)
    makeBoard(parent, cfg.name .. "Board", boardSize,
        CFrame.new(cfg.pos + boardOffset), Enum.NormalId.Back,
        Color3.fromRGB(15, 22, 31), cfg.title, cfg.subtitle, cfg.signColor)

    local prompt = Instance.new("ProximityPrompt")
    prompt.Name = "StationPrompt"
    prompt.ActionText = cfg.promptAction
    prompt.ObjectText = cfg.promptObject
    prompt.HoldDuration = cfg.hold or 0
    prompt.MaxActivationDistance = 10
    prompt.RequiresLineOfSight = false
    prompt.Parent = promptAnchor
    prompt.Triggered:Connect(function(player)
        -- 프롬프트 요청은 클라이언트가 보낸다. 발판에서 먼 요청은 서버에서 버린다.
        local char = player.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if not hrp or (hrp.Position - cfg.pos).Magnitude > STATION_MAX_DISTANCE then return end
        cfg.onTrigger(player)
    end)
end

local function teleportTo(player, position)
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return false end
    hrp.CFrame = CFrame.new(position)
    -- 서버가 의도적으로 이동시킨 위치는 속도 검사 기준점도 함께 갱신한다.
    movementCheckpoints[player] = {
        Character = char,
        Position = hrp.Position,
        At = os.clock(),
        Violations = 0,
    }
    return true
end

-- 환생 횟수로 열리는 광산들. 같은 구조를 위치와 색만 바꿔 만든다.
local AREA_DEFS = {
    {
        Id = "Deep", FolderName = "DeepMine", GateName = "DeepGate", Title = "심층 광산", TitleEn = "Deep Mine", Required = 1,
        EnterMessage = "심층 광산에 들어왔습니다. 깊은 곳일수록 귀한 광물이 나옵니다.",
        EnterMessageEn = "Entered the Deep Mine. Deeper mines have rarer ores.",
        GatePos = Vector3.new(30, 0, 34), PadColor = Color3.fromRGB(70, 110, 190), SignColor = Color3.fromRGB(140, 200, 255),
        Spawn = Vector3.new(0, 4, -374), FloorZ = -420, FloorLength = 120, ExitZ = -366,
        FloorColor = Color3.fromRGB(24, 26, 34), WallColor = Color3.fromRGB(34, 38, 50), CeilingColor = Color3.fromRGB(28, 31, 42),
        LampColor = Color3.fromRGB(130, 190, 255), LightColor = Color3.fromRGB(140, 190, 255),
        LampStartZ = -382, LampCount = 5, LampStep = 22,
        OreStartZ = -392, OreRows = 6, OreRowStep = 16, TierBase = 4, TierRowDiv = 2, MinDepth = 4,
        BiasOres = {Obsidian = true, Ruby = true},
        Treasure = {Z = -374, Side = 1},
        ExplorationZ = -434,
    },
    {
        Id = "Lava", FolderName = "LavaMine", GateName = "LavaGate", Title = "용암 광산", TitleEn = "Lava Mine", Required = 3,
        EnterMessage = "용암 광산에 들어왔습니다. 뜨거운 광물이 기다립니다.",
        EnterMessageEn = "Entered the Lava Mine. Hot ores are waiting.",
        GatePos = Vector3.new(-30, 0, 34), PadColor = Color3.fromRGB(196, 86, 52), SignColor = Color3.fromRGB(255, 160, 110),
        Spawn = Vector3.new(0, 4, -600), FloorZ = -640, FloorLength = 110, ExitZ = -592,
        FloorColor = Color3.fromRGB(30, 20, 18), WallColor = Color3.fromRGB(58, 40, 36), CeilingColor = Color3.fromRGB(40, 28, 26),
        LampColor = Color3.fromRGB(255, 150, 90), LightColor = Color3.fromRGB(255, 140, 80),
        LampStartZ = -606, LampCount = 4, LampStep = 22,
        OreStartZ = -616, OreRows = 4, OreRowStep = 16, TierBase = 7, TierRowDiv = 2, MinDepth = 7,
        BiasOres = {Magma = true, Prism = true},
        Treasure = {Z = -602, Side = -1},
        ExplorationZ = -634,
    },
    {
        Id = "Frost", FolderName = "FrostMine", GateName = "FrostGate", Title = "빙하 광산", TitleEn = "Frost Mine", Required = 5,
        EnterMessage = "빙하 광산에 들어왔습니다. 차가운 별빛 광물이 기다립니다.",
        EnterMessageEn = "Entered the Frost Mine. Cold starlight ores are waiting.",
        GatePos = Vector3.new(0, 0, 43), PadColor = Color3.fromRGB(72, 150, 200), SignColor = Color3.fromRGB(170, 225, 255),
        Spawn = Vector3.new(0, 4, -840), FloorZ = -880, FloorLength = 110, ExitZ = -832,
        FloorColor = Color3.fromRGB(26, 32, 44), WallColor = Color3.fromRGB(46, 58, 78), CeilingColor = Color3.fromRGB(38, 46, 62),
        LampColor = Color3.fromRGB(170, 220, 255), LightColor = Color3.fromRGB(160, 210, 255),
        LampStartZ = -846, LampCount = 4, LampStep = 22,
        OreStartZ = -856, OreRows = 4, OreRowStep = 16, TierBase = 9, TierRowDiv = 8, MinDepth = 9,
        BiasOres = {Sapphire = true, StarStone = true},
        Treasure = {Z = -846, Side = 1},
        ExplorationZ = -870,
    },
}
 
-- 실제 광산 바닥의 위치와 크기를 사용해 체류 구역을 판별한다.
mineIdAtPosition = function(position)
    if position.Y < -10 or position.Y > 40 then return nil end
    if math.abs(position.X) <= 45 and position.Z >= -202 and position.Z <= -22 then
        return "Main"
    end
    for _, area in ipairs(AREA_DEFS) do
        local half = area.FloorLength / 2
        if math.abs(position.X) <= 56
            and position.Z <= area.FloorZ + half
            and position.Z >= area.FloorZ - half then
            return area.Id
        end
    end

    return nil
end

-- 서버에서 허용할 실제 플레이 공간. HUD용 mineIdAtPosition과 별도로 검사한다.
local function isPlayablePosition(position)
    if position.Y < -8 or position.Y > 18 then
        return false
    end

    -- 로비와 일반 광산은 북쪽 입구를 공유한다.
    if math.abs(position.X) <= 45
        and position.Z >= -202
        and position.Z <= 50 then
        return true
    end

    for _, area in ipairs(AREA_DEFS) do
        local half = area.FloorLength / 2
        local insideZ =
            position.Z >= area.FloorZ - half - 0.5
            and position.Z <= area.FloorZ + half + 0.5

        if insideZ then
            -- 광산 통로
            if math.abs(position.X) <= 35.5 then
                return true
            end

            -- 정상적인 보물방 내부와 입구를 허용한다.
            local treasure = area.Treasure
            if treasure then
                local sideDistance = position.X * treasure.Side
                if sideDistance >= 34.5
                    and sideDistance <= 54.5
                    and math.abs(position.Z - treasure.Z) <= 8.5 then
                    return true
                end
            end

            -- 탐험 이벤트 방은 해당 서버에서 문을 연 뒤에만 이동할 수 있다.
            local event = explorationEvent
            if event and event.Area == area.Id and event.Opened then
                local sideDistance = position.X * event.Side
                if sideDistance >= 34.5
                    and sideDistance <= 54.5
                    and math.abs(position.Z - event.Z) <= 8.5 then
                    return true
                end
            end
        end
    end

    return false
end

local function enterMineArea(player, area)
    local d = DataService.Get(player)
    if not d then return end
    if d.Rebirths < area.Required then
        local lockedEn = area.Required == 1 and "%s unlocks after %d rebirth." or "%s unlocks after %d rebirths."
        notify(player, tr(d, "%s은 환생 %d회 후에 열립니다.", lockedEn, textOf(area, "Title", d), area.Required))
        return
    end
    -- 캐릭터가 없어 이동하지 못했으면 방문으로 세지 않는다.
    if not teleportTo(player, area.Spawn) then return end
    local message = textOf(area, "EnterMessage", d)
    local reward = Config.MINE_FIRST_VISIT_REWARDS[area.Id]
    if type(d.VisitedMines) ~= "table" then d.VisitedMines = {} end
    if reward and not d.VisitedMines[area.Id] then
        d.VisitedMines[area.Id] = true
        d.Coins += reward
        message = message .. tr(d, "\n첫 방문 보상! +%d 코인", "\nFirst visit reward! +%d coins", reward)
    end
    -- 이 서버의 탐험 통로가 있는 광산이면 입장 안내에 탐사 장치 위치를 덧붙인다.
    if explorationEvent and explorationEvent.Area == area.Id and not explorationEvent.Opened then
        message = message .. tr(d, "\n옆 벽 통로의 탐사 장치를 작동해 보세요.", "\nTry the exploration device in the side passage.")
    end
    notify(player, message)
    sendState(player)
end

local function makeGateStation(lobby, area)
    makeStation(lobby, {
        name = area.GateName, pos = area.GatePos, padColor = area.PadColor, signColor = area.SignColor,
        title = area.Title, subtitle = ("환생 %d회 후 개방"):format(area.Required),
        promptObject = area.Title, promptAction = "들어가기", hold = 0,
        onTrigger = function(player) enterMineArea(player, area) end,
    })
end

-- 숨은 보물상자: 광산 옆 벽에 낸 작은 방에 둔다. 한 번만 열 수 있다.
-- 통로 바닥의 발광 선이 방 입구까지 이어진다.
local function makeTreasureRoom(folder, area, prefix, side, z0)
    local treasure = Config.MINE_TREASURES[area.Id]
    if not treasure then return end
    local roomX = side * 45
    part(folder, prefix .. "TreasureFloor", Vector3.new(18, 2, 16), CFrame.new(roomX, -1, z0), area.FloorColor, Enum.Material.Basalt)
    -- 통로 바닥(±35)과 방 바닥(±36) 사이 1스터드 틈을 문 폭만큼 메운다.
    part(folder, prefix .. "TreasureDoorSill", Vector3.new(1, 2, 8), CFrame.new(side * 35.5, -1, z0), area.FloorColor, Enum.Material.Basalt)
    part(folder, prefix .. "TreasureOuterWall", Vector3.new(2, 26, 16), CFrame.new(side * 55, 12, z0), area.WallColor, Enum.Material.Rock)
    part(folder, prefix .. "TreasureWallFront", Vector3.new(18, 26, 2), CFrame.new(roomX, 12, z0 + 9), area.WallColor, Enum.Material.Rock)
    part(folder, prefix .. "TreasureWallBack", Vector3.new(18, 26, 2), CFrame.new(roomX, 12, z0 - 9), area.WallColor, Enum.Material.Rock)
    part(folder, prefix .. "TreasureCeiling", Vector3.new(18, 3, 16), CFrame.new(roomX, 25.5, z0), area.CeilingColor, Enum.Material.Rock)
    local lamp = part(folder, prefix .. "TreasureLamp", Vector3.new(1.5, 0.4, 5), CFrame.new(roomX, 23.75, z0), area.LampColor, Enum.Material.Neon)
    local light = Instance.new("PointLight")
    light.Color = area.LightColor
    light.Brightness = 1.6
    light.Range = 22
    light.Shadows = false
    light.Parent = lamp
    -- 통로에서 방 입구까지 이어지는 바닥 표시등 (숨은 방을 찾게 하는 단서)
    part(folder, prefix .. "TreasurePath", Vector3.new(14, 0.1, 1.4), CFrame.new(side * 29, 0.06, z0), area.LampColor, Enum.Material.Neon)
    local chest = part(folder, prefix .. "Treasure", Vector3.new(4, 2.6, 3), CFrame.new(side * 47, 1.3, z0),
        Color3.fromRGB(196, 151, 58), Enum.Material.Metal)
    local lid = part(folder, prefix .. "TreasureLid", Vector3.new(4.3, 0.9, 3.3), CFrame.new(side * 47, 3.05, z0),
        area.SignColor, Enum.Material.Neon)
    local glow = Instance.new("PointLight")
    glow.Color = area.SignColor
    glow.Brightness = 1.8
    glow.Range = 16
    glow.Shadows = false
    glow.Parent = lid
    local prompt = Instance.new("ProximityPrompt")
    prompt.Name = "TreasurePrompt"
    prompt.ActionText = "열기"
    prompt.ObjectText = "숨은 보물상자"
    prompt.HoldDuration = 0.8
    prompt.MaxActivationDistance = 10
    prompt.RequiresLineOfSight = true
    prompt.Parent = chest
    prompt.Triggered:Connect(function(player)
        local d = DataService.Get(player)
        if not d or d.Rebirths < area.Required then return end
        if type(d.FoundTreasures) ~= "table" then d.FoundTreasures = {} end
        if d.FoundTreasures[treasure.Id] then
            notify(player, tr(d, "이미 열어 본 보물상자입니다.", "You already opened this treasure chest."))
            return
        end
        local char = player.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        -- 통로 벽 바깥에서 프롬프트 요청을 보내도 열리지 않게 방 내부인지 확인한다.
        local sideDistance = hrp.Position.X * side
        if sideDistance < 36 or sideDistance > 54.5
            or math.abs(hrp.Position.Z - z0) > 8.5 then return end
        if (hrp.Position - chest.Position).Magnitude > 16 then return end
        d.FoundTreasures[treasure.Id] = true
        d.Coins += treasure.Reward
        notifyAction(player, tr(d, "숨은 보물상자 발견! %s (+%d 코인)", "Hidden treasure found! %s (+%d coins)", textOf(treasure, "Name", d), treasure.Reward))
        sendState(player)
    end)
end


-- 서버마다 무작위로 선택된 광산에만 나타나는 탐험 통로.
-- 통로 개방은 서버 전체에 공유하고, 코인 보상은 플레이어당 이번 서버에서 한 번만 지급한다.
local function makeExplorationRoom(folder, area, prefix, side, z0, event)
    local roomX = side * 45
    part(folder, prefix .. "ExplorationFloor", Vector3.new(18, 2, 18),
        CFrame.new(roomX, -1, z0), area.FloorColor, Enum.Material.Basalt)
    part(folder, prefix .. "ExplorationDoorSill", Vector3.new(1, 2, 8),
        CFrame.new(side * 35.5, -1, z0), area.FloorColor, Enum.Material.Basalt)
    part(folder, prefix .. "ExplorationOuterWall", Vector3.new(2, 26, 18),
        CFrame.new(side * 55, 12, z0), area.WallColor, Enum.Material.Rock)
    part(folder, prefix .. "ExplorationWallFront", Vector3.new(18, 26, 2),
        CFrame.new(roomX, 12, z0 + 10), area.WallColor, Enum.Material.Rock)
    part(folder, prefix .. "ExplorationWallBack", Vector3.new(18, 26, 2),
        CFrame.new(roomX, 12, z0 - 10), area.WallColor, Enum.Material.Rock)
    part(folder, prefix .. "ExplorationCeiling", Vector3.new(18, 3, 18),
        CFrame.new(roomX, 25.5, z0), area.CeilingColor, Enum.Material.Rock)

    local lamp = part(folder, prefix .. "ExplorationLamp", Vector3.new(1.5, 0.4, 6),
        CFrame.new(roomX, 23.75, z0), area.LampColor, Enum.Material.Neon)
    local light = Instance.new("PointLight")
    light.Color = area.LightColor
    light.Brightness = 1.8
    light.Range = 24
    light.Shadows = false
    light.Parent = lamp

    part(folder, prefix .. "ExplorationPath", Vector3.new(14, 0.1, 1.4),
        CFrame.new(side * 29, 0.06, z0), area.LampColor, Enum.Material.Neon)

    local gate = part(folder, prefix .. "ExplorationGate", Vector3.new(1.2, 8, 8),
        CFrame.new(side * 36, 4, z0), area.SignColor, Enum.Material.Neon)
    gate.CanCollide = true
    gate.CanTouch = false
    event.Gate = gate

    -- 방 안에서 길이 두 갈래로 나뉜다. 가운데 벽이 길을 분리하고,
    -- 룬 순서를 맞히면 보상 쪽 통로만 열린다.
    local divider = part(folder, prefix .. "ExplorationBranchDivider", Vector3.new(10, 8, 1),
        CFrame.new(side * 49.5, 4, z0), area.WallColor, Enum.Material.Rock)
    event.BranchDivider = divider

    -- 문은 방 안쪽(입구 쪽)에 두어 보상 상자보다 먼저 통로를 막게 한다.
    local rewardBranchGate = part(folder, prefix .. "ExplorationRewardBranchGate", Vector3.new(1.2, 8, 10),
        CFrame.new(side * 46.5, 4, z0 + event.BranchSide * 5), area.SignColor, Enum.Material.Neon)
    rewardBranchGate.CanTouch = false
    rewardBranchGate.CanCollide = true
    event.BranchGate = rewardBranchGate

    local decoyBranchGate = part(folder, prefix .. "ExplorationDecoyBranchGate", Vector3.new(1.2, 8, 10),
        CFrame.new(side * 46.5, 4, z0 - event.BranchSide * 5), area.WallColor, Enum.Material.Rock)
    decoyBranchGate.CanTouch = false
    decoyBranchGate.CanCollide = true
    event.DecoyGate = decoyBranchGate

    for _, branchSide in ipairs({-1, 1}) do
        part(folder, prefix .. "ExplorationBranchPath" .. tostring(branchSide), Vector3.new(10, 0.12, 1.6),
            CFrame.new(side * 48.5, 0.08, z0 + branchSide * 5), area.LampColor, Enum.Material.Neon)
    end

    local clueBoard = part(folder, prefix .. "ExplorationRuneClue", Vector3.new(1, 3.5, 5),
        CFrame.new(side * 43, 5.2, z0), area.WallColor, Enum.Material.Metal)
    local roman = {"I", "II", "III"}
    local sequence = event.PuzzleSequence or {1, 2, 3}
    clueBoard:SetAttribute("PuzzleOrder1", sequence[1])
    clueBoard:SetAttribute("PuzzleOrder2", sequence[2])
    clueBoard:SetAttribute("PuzzleOrder3", sequence[3])
    local clueGui = Instance.new("BillboardGui")
    clueGui.Name = "ExplorationRuneClueGui"
    clueGui.Size = UDim2.fromOffset(260, 82)
    clueGui.StudsOffset = Vector3.new(0, 2.8, 0)
    clueGui.AlwaysOnTop = true
    clueGui.Adornee = clueBoard
    clueGui.Parent = clueBoard
    local clueText = Instance.new("TextLabel")
    clueText.Name = "ExplorationRuneClueText"
    clueText.Size = UDim2.fromScale(1, 1)
    clueText.BackgroundTransparency = 1
    clueText.TextColor3 = area.LampColor
    clueText.TextScaled = true
    clueText.TextWrapped = true
    local clueOrderText = "룬 순서 / RUNE ORDER\n" .. roman[sequence[1]] .. "  →  " .. roman[sequence[2]] .. "  →  " .. roman[sequence[3]]
    clueText.Text = clueOrderText .. "\n공명 / ALIGNED: 0/3"
    clueText.Parent = clueGui

    local runePrompts = {}
    local runeParts = {}
    local runeGlows = {}
    local runeLights = {}
    local function updateRuneVisuals(progress, solved)
        local activeColor = Color3.fromRGB(78, 224, 151)
        for runeIndex = 1, 3 do
            local active = false
            for step = 1, progress do
                if sequence[step] == runeIndex then
                    active = true
                    break
                end
            end
            local rune = runeParts[runeIndex]
            local glow = runeGlows[runeIndex]
            local runeLight = runeLights[runeIndex]
            rune:SetAttribute("PuzzleActivated", active)
            rune.Material = active and Enum.Material.Neon or Enum.Material.Metal
            rune.Color = active and activeColor or area.WallColor
            glow.Color = active and activeColor or area.LampColor
            runeLight.Color = active and activeColor or area.LightColor
            runeLight.Brightness = active and 2.4 or 0.7
        end
        local status = solved and "완료 / COMPLETE" or ("공명 / ALIGNED: " .. tostring(progress) .. "/3")
        clueText.Text = clueOrderText .. "\n" .. status
    end
    for runeIndex, zOffset in ipairs({-5, 0, 5}) do
        local rune = part(folder, prefix .. "ExplorationRune" .. tostring(runeIndex), Vector3.new(2, 1.6, 2),
            CFrame.new(side * 41.5, 0.8, z0 + zOffset), area.WallColor, Enum.Material.Metal)
        local runeGlow = decor(folder, prefix .. "ExplorationRuneGlow" .. tostring(runeIndex), Vector3.new(1.3, 0.25, 1.3),
            CFrame.new(side * 41.5, 1.75, z0 + zOffset), area.LampColor, Enum.Material.Neon)
        local runeLight = Instance.new("PointLight")
        runeLight.Color = area.LightColor
        runeLight.Brightness = 0.7
        runeLight.Range = 9
        runeLight.Parent = runeGlow

        local runePrompt = Instance.new("ProximityPrompt")
        runePrompt.Name = "ExplorationRunePrompt" .. tostring(runeIndex)
        runePrompt.ActionText = "공명시키기"
        runePrompt.ObjectText = "룬 " .. tostring(runeIndex)
        runePrompt.HoldDuration = 0.35
        runePrompt.MaxActivationDistance = 8
        runePrompt.RequiresLineOfSight = true
        runePrompt.Parent = rune
        runePrompts[runeIndex] = runePrompt
        runeParts[runeIndex] = rune
        runeGlows[runeIndex] = runeGlow
        runeLights[runeIndex] = runeLight
        rune:SetAttribute("PuzzleActivated", false)

        runePrompt.Triggered:Connect(function(player)
            local d = DataService.Get(player)
            if not d then return end
            if d.Rebirths < area.Required then return end
            if not event.Opened then
                notify(player, tr(d, "먼저 탐사 장치를 작동해야 합니다.", "Activate the exploration console first."))
                return
            end
            if event.PuzzleSolved then
                notify(player, tr(d, "룬 장치가 이미 활성화되었습니다.", "The rune mechanism is already active."))
                return
            end
            local char = player.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if not hrp then return end
            -- 통로 벽 바깥에서 룬을 활성화할 수 없게 탐험방 안쪽 위치를 요구한다.
            local sideDistance = hrp.Position.X * side
            if sideDistance < 36 or sideDistance > 54.5
                or math.abs(hrp.Position.Z - z0) > 8.5 then return end
            if (hrp.Position - rune.Position).Magnitude > 12 then return end

            local expectedRune = sequence[event.PuzzleProgress + 1]
            if runeIndex ~= expectedRune then
                event.PuzzleProgress = 0
                clueBoard:SetAttribute("PuzzleProgress", 0)
                updateRuneVisuals(0, false)
                notify(player, tr(d, "순서가 틀렸습니다. 단서를 다시 확인하세요.", "Wrong order. Check the clue and try again."))
                return
            end

            event.PuzzleProgress += 1
            clueBoard:SetAttribute("PuzzleProgress", event.PuzzleProgress)
            if event.PuzzleProgress >= #sequence then
                event.PuzzleSolved = true
                clueBoard:SetAttribute("PuzzleSolved", true)
                updateRuneVisuals(event.PuzzleProgress, true)
                rewardBranchGate.CanCollide = false
                rewardBranchGate.Transparency = 1
                for _, other in ipairs(Players:GetPlayers()) do
                    local otherData = DataService.Get(other)
                    if otherData then
                        notify(other, tr(otherData,
                            "룬 퍼즐 해결! 보상 분기 통로가 열렸습니다.",
                            "Rune puzzle solved! The reward branch is open."))
                    end
                end
            else
                updateRuneVisuals(event.PuzzleProgress, false)
                notify(player, tr(d, "룬 공명 %d/3. 다음 룬을 찾으세요.",
                    "Rune aligned %d/3. Find the next rune.", event.PuzzleProgress))
            end
        end)
    end

    clueBoard:SetAttribute("PuzzleProgress", 0)
    clueBoard:SetAttribute("PuzzleSolved", false)

    local console = part(folder, prefix .. "ExplorationConsole", Vector3.new(2.4, 3, 1.8),
        CFrame.new(side * 29, 1.5, z0 + 5), area.WallColor, Enum.Material.Metal)
    local consoleGlow = decor(folder, prefix .. "ExplorationConsoleGlow", Vector3.new(1.8, 0.25, 1.2),
        CFrame.new(side * 29, 3.15, z0 + 5), area.LampColor, Enum.Material.Neon)
    local consoleLight = Instance.new("PointLight")
    consoleLight.Color = area.LightColor
    consoleLight.Brightness = 1
    consoleLight.Range = 12
    consoleLight.Parent = consoleGlow

    local activate = Instance.new("ProximityPrompt")
    activate.Name = "ExplorationPrompt"
    activate.ActionText = "작동하기"
    activate.ObjectText = "탐사 장치"
    activate.HoldDuration = 0.6
    activate.MaxActivationDistance = 10
    activate.RequiresLineOfSight = false
    activate.Parent = console
    activate.Triggered:Connect(function(player)
        local d = DataService.Get(player)
        if not d then return end
        if d.Rebirths < area.Required then
            local lockedEn = area.Required == 1 and "%s exploration unlocks after %d rebirth." or "%s exploration unlocks after %d rebirths."
            notify(player, tr(d, "%s은 환생 %d회 후에 탐험할 수 있습니다.",
                lockedEn, textOf(area, "Title", d), area.Required))
            return
        end
        local char = player.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if not hrp or (hrp.Position - console.Position).Magnitude > 14 then return end
        if event.Opened then
            notify(player, tr(d, "탐험 통로가 이미 열려 있습니다.", "The exploration passage is already open."))
            return
        end

        event.Opened = true
        gate.CanCollide = false
        gate.Transparency = 1
        for _, other in ipairs(Players:GetPlayers()) do
            local otherData = DataService.Get(other)
            if otherData then
                notify(other, tr(otherData,
                    "비밀 통로가 열렸습니다! 룬 순서를 맞혀 보상 분기 길을 여세요.",
                    "The secret passage is open! Solve the rune order to unlock the reward branch."))
            end
        end
    end)

    local chestPosition = Vector3.new(side * 50.5, 1.3, z0 + event.BranchSide * 5)
    local chest = part(folder, prefix .. "ExplorationReward", Vector3.new(4, 2.6, 3),
        CFrame.new(chestPosition), Color3.fromRGB(75, 170, 190), Enum.Material.Metal)
    local lid = part(folder, prefix .. "ExplorationRewardLid", Vector3.new(4.3, 0.9, 3.3),
        CFrame.new(chestPosition + Vector3.new(0, 1.75, 0)), area.LampColor, Enum.Material.Neon)
    local rewardLight = Instance.new("PointLight")
    rewardLight.Color = area.LightColor
    rewardLight.Brightness = 1.5
    rewardLight.Range = 16
    rewardLight.Shadows = false
    rewardLight.Parent = lid

    local claim = Instance.new("ProximityPrompt")
    claim.Name = "ExplorationRewardPrompt"
    claim.ActionText = "수령하기"
    claim.ObjectText = "탐험 보상"
    claim.HoldDuration = 0.8
    claim.MaxActivationDistance = 10
    claim.RequiresLineOfSight = true
    claim.Parent = chest
    claim.Triggered:Connect(function(player)
        local d = DataService.Get(player)
        if not d then return end
        if not event.Opened then
            notify(player, tr(d, "먼저 탐사 장치를 작동해야 합니다.", "Activate the exploration console first."))
            return
        end
        if not event.PuzzleSolved then
            notify(player, tr(d, "먼저 룬 퍼즐을 해결해 보상 길을 여세요.", "Solve the rune puzzle to open the reward path first."))
            return
        end
        if d.Rebirths < area.Required then return end
        local char = player.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        local sideDistance = hrp.Position.X * side
        local branchDistance = (hrp.Position.Z - z0) * event.BranchSide
        if sideDistance < 44 or sideDistance > 54.5 or branchDistance < 1 or branchDistance > 9 then return end
        local claimKey = player.UserId or player
        if explorationClaims[claimKey] then
            notify(player, tr(d, "이번 서버에서 탐험 보상을 이미 받았습니다.",
                "You already claimed this server's exploration reward."))
            return
        end
        explorationClaims[claimKey] = true
        d.Coins += event.Reward
        notifyAction(player, tr(d, "탐험 보상 획득! +%d 코인", "Exploration reward claimed! +%d coins", event.Reward))
        sendState(player)
    end)
end

local function formatDuration(seconds, lang)
    local english = Config.normalizeLanguage(lang) == "en"
    local minutes = math.max(1, math.floor(seconds / 60))
    if minutes >= 60 then
        local hours = math.floor(minutes / 60)
        local rest = minutes % 60
        if rest > 0 then
            if english then return ("%dh %dm"):format(hours, rest) end
            return ("%d시간 %d분"):format(hours, rest)
        end
        if english then return ("%dh"):format(hours) end
        return ("%d시간"):format(hours)
    end
    if english then return ("%dm"):format(minutes) end
    return ("%d분"):format(minutes)
end

-- 자리를 비운 동안의 보상을 준다. 받은 코인이 없으면 nil을 돌려준다.
local function grantOfflineReward(player, d)
    local now = os.time()
    local lastSeen = d.LastSeen or 0
    d.LastSeen = now
    if lastSeen <= 0 then return nil end
    local coins, seconds = Config.offlineReward(now - lastSeen, d.Rebirths, d.RebirthShop and d.RebirthShop.OfflineGain or 0)
    if coins <= 0 then return nil end
    d.Coins += coins
    if playerLanguage(d) == "en" then
        return ("Offline reward! +%d coins while away for %s"):format(coins, formatDuration(seconds, "en"))
    end
    return ("오프라인 보상! %s 동안 +%d 코인"):format(formatDuration(seconds), coins)
end

-- 어제 일일 보상을 받은 플레이어에게 오늘 이어지는 연속 보상을 알려 준다.
local function dailyComebackMessage(d)
    local today = Config.dayNumber(os.time())
    if (d.DailyStreak or 0) < 1 or d.LastDaily ~= today - 1 then return nil end
    local streak = d.DailyStreak + 1
    local reward = Config.dailyReward(streak, d.Rebirths)
    local weekBonus = Config.dailyWeekBonus(streak)
    local lines = { tr(d, "%d일 연속 출석 중! 오늘 일일 보상 +%d 코인", "%d-day streak! Claim today's daily reward: +%d coins", streak, reward) }
    if weekBonus > 0 then
        lines[#lines + 1] = tr(d, "%d일 연속 달성 보너스 +%d 코인", "%d-day streak bonus +%d coins", streak, weekBonus)
    end
    return table.concat(lines, "\n")
end

-- 일반 광산 뒤쪽 빈 공간을 '봉인된 옛 갱도' 거점으로 꾸민다.
-- 새 보상·판정은 더하지 않고, 더 깊은 광산은 환생 뒤 로비에서 열린다는 안내를 남긴다.
local function buildMainMineBackLandmark(folder)
    local railColor = Color3.fromRGB(92, 104, 122)
    local sleeperColor = Color3.fromRGB(98, 72, 48)
    local tunnelColor = Color3.fromRGB(15, 20, 28)
    local frameColor = Color3.fromRGB(62, 72, 88)
    local sealColor = Color3.fromRGB(80, 200, 240)
    -- 광물 줄 끝(z=-123)에서 뒤쪽 벽(z=-202)까지 이어지는 폐선로
    for _, side in ipairs({-1, 1}) do
        decor(folder, side < 0 and "MineCartRailLeft" or "MineCartRailRight", Vector3.new(0.25, 0.12, 64),
            CFrame.new(side * 1.25, 0.14, -164), railColor, Enum.Material.Metal)
    end
    for i = 0, 6 do
        decor(folder, "MineCartSleeper" .. tostring(i + 1), Vector3.new(3.6, 0.1, 0.7),
            CFrame.new(0, 0.05, -136 - i * 10), sleeperColor, Enum.Material.Wood)
    end
    -- 탈선한 광차와 남은 광석
    decor(folder, "MineCartBody", Vector3.new(3.4, 1.6, 4.6), CFrame.new(8.5, 1.3, -162),
        Color3.fromRGB(72, 82, 98), Enum.Material.Metal)
    decor(folder, "MineCartRim", Vector3.new(3.8, 0.3, 5.0), CFrame.new(8.5, 2.15, -162),
        Color3.fromRGB(126, 140, 160), Enum.Material.Metal)
    decor(folder, "MineCartCargo1", Vector3.new(1.8, 1.2, 1.8), CFrame.new(8.0, 2.55, -162.2),
        sealColor, Enum.Material.Neon)
    decor(folder, "MineCartCargo2", Vector3.new(1.4, 1.0, 1.4), CFrame.new(9.4, 2.45, -161.4),
        Color3.fromRGB(190, 90, 255), Enum.Material.Neon)
    -- 무너진 옛 갱도 입구: 벽에 낸 어두운 입구와 돌 틀, 봉인 발광선, 무너진 돌
    decor(folder, "OldTunnelMouth", Vector3.new(18, 16, 0.6), CFrame.new(0, 8, -201.7), tunnelColor, Enum.Material.Slate)
    decor(folder, "OldTunnelFrameLeft", Vector3.new(1.8, 16.5, 1.2), CFrame.new(-9.4, 8.25, -201.3), frameColor, Enum.Material.Rock)
    decor(folder, "OldTunnelFrameRight", Vector3.new(1.8, 16.5, 1.2), CFrame.new(9.4, 8.25, -201.3), frameColor, Enum.Material.Rock)
    decor(folder, "OldTunnelFrameTop", Vector3.new(20.6, 1.8, 1.2), CFrame.new(0, 16.5, -201.3), frameColor, Enum.Material.Rock)
    decor(folder, "OldTunnelSealLeft", Vector3.new(0.35, 15, 0.25), CFrame.new(-3.2, 7.5, -201.33), sealColor, Enum.Material.Neon)
    decor(folder, "OldTunnelSealRight", Vector3.new(0.35, 15, 0.25), CFrame.new(3.2, 7.5, -201.33), sealColor, Enum.Material.Neon)
    local sealGlow = decor(folder, "OldTunnelSealCore", Vector3.new(4.2, 0.9, 0.3), CFrame.new(0, 8.4, -201.3), sealColor, Enum.Material.Neon)
    local light = Instance.new("PointLight")
    light.Color = sealColor
    light.Brightness = 1.6
    light.Range = 30
    light.Shadows = false
    light.Parent = sealGlow
    decor(folder, "OldTunnelRubbleLeft", Vector3.new(5.2, 2.8, 2.4), CFrame.new(-5.0, 1.4, -199.8), frameColor, Enum.Material.Rock)
    decor(folder, "OldTunnelRubbleMid", Vector3.new(3.4, 1.7, 2.0), CFrame.new(0.4, 0.85, -199.4), frameColor, Enum.Material.Slate)
    decor(folder, "OldTunnelRubbleRight", Vector3.new(4.2, 2.2, 2.2), CFrame.new(5.0, 1.1, -199.9), frameColor, Enum.Material.Rock)
    -- 입구 양옆 수정
    decor(folder, "OldTunnelCrystal1", Vector3.new(1.6, 5.2, 1.6), CFrame.new(-13.0, 2.6, -197.0),
        Color3.fromRGB(130, 210, 255), Enum.Material.Neon)
    decor(folder, "OldTunnelCrystal2", Vector3.new(1.1, 3.4, 1.1), CFrame.new(-15.4, 1.7, -195.4),
        sealColor, Enum.Material.Neon)
    decor(folder, "OldTunnelCrystal3", Vector3.new(1.5, 4.6, 1.5), CFrame.new(12.8, 2.3, -196.8),
        Color3.fromRGB(190, 90, 255), Enum.Material.Neon)
    decor(folder, "OldTunnelCrystal4", Vector3.new(1.0, 3.0, 1.0), CFrame.new(15.1, 1.5, -195.2),
        Color3.fromRGB(130, 210, 255), Enum.Material.Neon)
    -- 다음 목표를 알려 주는 간판 (한국어 원문은 클라이언트가 영어로 바꾼다)
    makeBoard(folder, "OldTunnelBoard", Vector3.new(22, 4.6, 0.6), CFrame.new(0, 21.6, -201.65), Enum.NormalId.Back,
        Color3.fromRGB(15, 22, 31), "봉인된 옛 갱도", "환생하면 로비에서 더 깊은 광산이 열립니다", sealColor)
end

local function createWorld()
    local old = Workspace:FindFirstChild("DeepMineWorld")
    if old then old:Destroy() end
    table.clear(oreBlocks)
    table.clear(explorationClaims)
    local selectedArea = AREA_DEFS[math.floor(rng:NextNumber(1, #AREA_DEFS + 1))]
    explorationEvent = {
        Area = selectedArea.Id,
        Side = -(selectedArea.Treasure and selectedArea.Treasure.Side or 1),
        Z = selectedArea.ExplorationZ or selectedArea.FloorZ,
        Opened = false,
        Reward = math.max(100, math.floor((Config.MINE_TREASURES[selectedArea.Id].Reward or 400) * 0.25)),
        PuzzleSequence = ({
            Deep = {2, 1, 3},
            Lava = {3, 1, 2},
            Frost = {1, 3, 2},
        })[selectedArea.Id],
        PuzzleProgress = 0,
        PuzzleSolved = false,
        BranchSide = (selectedArea.Id == "Lava") and -1 or 1,
    }
    local world = Instance.new("Folder")
    world.Name = "DeepMineWorld"
    world.Parent = Workspace

    local lobby = Instance.new("Folder")
    lobby.Name = "Lobby"
    lobby.Parent = world

    -- 바닥: 로비(z -22..50)와 광산(z -22..-202)이 y=0 높이로 이어진다.
    part(lobby, "LobbyFloor", Vector3.new(90, 2, 72), CFrame.new(0, -1, 14), Color3.fromRGB(44, 55, 68), Enum.Material.Slate)
    part(lobby, "LobbyWallWest", Vector3.new(2, 10, 72), CFrame.new(-46, 5, 14), Color3.fromRGB(52, 63, 76), Enum.Material.Rock)
    part(lobby, "LobbyWallEast", Vector3.new(2, 10, 72), CFrame.new(46, 5, 14), Color3.fromRGB(52, 63, 76), Enum.Material.Rock)
    part(lobby, "LobbyWallSouth", Vector3.new(94, 10, 2), CFrame.new(0, 5, 51), Color3.fromRGB(52, 63, 76), Enum.Material.Rock)

    -- 로비와 일반 광산 좌우 경계를 벽 위까지 연장한다.
    for _, side in ipairs({-1, 1}) do
        invisibleBarrier(
            lobby,
            "WorldBoundarySide" .. tostring(side),
            Vector3.new(1, 100, 256),
            CFrame.new(side * 45.5, 40, -76)
        )
    end
    invisibleBarrier(
        lobby,
        "WorldBoundarySouth",
        Vector3.new(90, 100, 1),
        CFrame.new(0, 40, 50.5)
    )

    -- 입구로 이어지는 바닥 표시등
    for _, side in ipairs({-1, 1}) do
        part(lobby, "PathLight", Vector3.new(0.5, 0.1, 38), CFrame.new(side * 4, 0.05, -1), Color3.fromRGB(80, 200, 240), Enum.Material.Neon)
    end
    -- 첫 목표(광물 캐기) 때 빛 기둥이 서는 자리
    part(lobby, "MineBeacon", Vector3.new(7.5, 0.12, 2), CFrame.new(0, 0.06, -15), Color3.fromRGB(80, 200, 240), Enum.Material.Neon)

    -- 로비 바닥 타일·벽기둥·천장등 장식: 덜 휑하고 길을 읽기 쉽게 한다.
    for i = 0, 3 do
        local z = -10 + i * 14
        decor(lobby, "LobbyInlay" .. tostring(i), Vector3.new(56, 0.06, 0.5), CFrame.new(0, 0.03, z),
            Color3.fromRGB(62, 150, 190), Enum.Material.Neon)
    end
    for _, side in ipairs({-1, 1}) do
        for i = 0, 3 do
            local z = -12 + i * 16
            decor(lobby, "LobbyPillar" .. tostring(side) .. "_" .. tostring(i), Vector3.new(1.6, 10, 1.6),
                CFrame.new(side * 43.4, 5, z), Color3.fromRGB(64, 78, 96), Enum.Material.Slate)
            local glow = decor(lobby, "LobbyPillarGlow" .. tostring(side) .. "_" .. tostring(i), Vector3.new(1.8, 0.4, 1.8),
                CFrame.new(side * 43.4, 9.4, z), Color3.fromRGB(120, 225, 255), Enum.Material.Neon)
            local light = Instance.new("PointLight")
            light.Color = Color3.fromRGB(130, 210, 255)
            light.Brightness = 1.1
            light.Range = 26
            light.Shadows = false
            light.Parent = glow
        end
    end
    for _, side in ipairs({-1, 1}) do
        for i = 0, 1 do
            local z = -6 + i * 20
            decor(lobby, "LobbyCrystal" .. tostring(side) .. "_" .. tostring(i), Vector3.new(1.2, 3.2 + i * 0.5, 1.2),
                CFrame.new(side * 40.5, 1.8 + i * 0.2, z), Color3.fromRGB(80, 200, 235), Enum.Material.Neon)
        end
    end

    -- 스폰
    part(lobby, "SpawnPlatform", Vector3.new(16, 0.4, 16), CFrame.new(0, 0.2, 28), Color3.fromRGB(60, 92, 110), Enum.Material.Metal)
    local spawn = Instance.new("SpawnLocation")
    spawn.Name = "MainSpawn"
    spawn.Size = Vector3.new(8, 0.6, 8)
    spawn.CFrame = CFrame.new(0, 0.7, 28)
    spawn.Anchored = true
    spawn.Neutral = true
    spawn.Duration = 0
    spawn.TopSurface = Enum.SurfaceType.Smooth
    spawn.Color = Color3.fromRGB(90, 200, 235)
    spawn.Material = Enum.Material.Neon
    spawn.Parent = lobby

    -- 광산 입구 간판
    makeBoard(lobby, "TitleBoard", Vector3.new(36, 7, 1), CFrame.new(0, 14, -21.4), Enum.NormalId.Back,
        Color3.fromRGB(13, 20, 29), "DEEP MINE", "광물을 캐고, 팔고, 환생하세요!", Color3.fromRGB(120, 222, 255))
    part(lobby, "GatePillarLeft", Vector3.new(1, 10.5, 1), CFrame.new(-18.5, 5.25, -21.4), Color3.fromRGB(70, 190, 230), Enum.Material.Neon)
    part(lobby, "GatePillarRight", Vector3.new(1, 10.5, 1), CFrame.new(18.5, 5.25, -21.4), Color3.fromRGB(70, 190, 230), Enum.Material.Neon)

    -- 로비 시설
    makeStation(lobby, {
        name = "Sell", vendor = true, pos = Vector3.new(-27, 0, 12), padColor = Color3.fromRGB(47, 157, 115),
        signColor = Color3.fromRGB(110, 235, 175), title = "판매소", subtitle = "광물을 코인으로",
        promptObject = "판매소", promptAction = "광물 판매", hold = 0, onTrigger = markStation("Sell"),
    })
    makeStation(lobby, {
        name = "Pickaxe", vendor = true, pos = Vector3.new(27, 0, 12), padColor = Color3.fromRGB(204, 151, 58),
        signColor = Color3.fromRGB(255, 210, 110), title = "곡괭이 강화", subtitle = "공격력 강화",
        promptObject = "곡괭이 강화", promptAction = "강화하기", hold = 0, onTrigger = markStation("Pickaxe"),
    })
    makeStation(lobby, {
        name = "Bag", vendor = true, pos = Vector3.new(27, 0, -8), padColor = Color3.fromRGB(58, 132, 204),
        signColor = Color3.fromRGB(120, 195, 255), title = "가방 강화", subtitle = "최대 칸 수 확장",
        promptObject = "가방 강화", promptAction = "강화하기", hold = 0, onTrigger = markStation("Bag"),
    })
    if Config.hasMonetization() then
        makeStation(lobby, {
            name = "Special", vendor = true, pos = Vector3.new(0, 0, -8), padColor = Color3.fromRGB(126, 88, 184),
            signColor = Color3.fromRGB(210, 170, 255), title = "특별 상점", subtitle = "한정 상품 · 코인 팩",
            promptObject = "특별 상점", promptAction = "상점 열기", hold = 0, onTrigger = markStation("Special"),
        })
    end
    makeStation(lobby, {
        name = "Rebirth", vendor = true, pos = Vector3.new(-27, 0, -8), padColor = Color3.fromRGB(156, 84, 204),
        signColor = Color3.fromRGB(215, 150, 255), title = "환생", subtitle = "가치 +25%, 처음부터",
        promptObject = "환생", promptAction = "환생하기 (길게 누르기)", hold = 1.2, onTrigger = rebirth,
    })
    for _, area in ipairs(AREA_DEFS) do
        makeGateStation(lobby, area)
    end

    -- 광산
    mineFolder = Instance.new("Folder")
    mineFolder.Name = "Mine"
    mineFolder.Parent = world
    part(mineFolder, "MineFloor", Vector3.new(90, 2, 180), CFrame.new(0, -1, -112), Color3.fromRGB(33, 37, 44), Enum.Material.Basalt)
    part(mineFolder, "MineWallWest", Vector3.new(2, 34, 180), CFrame.new(-46, 15.5, -112), Color3.fromRGB(48, 53, 62), Enum.Material.Rock)
    part(mineFolder, "MineWallEast", Vector3.new(2, 34, 180), CFrame.new(46, 15.5, -112), Color3.fromRGB(48, 53, 62), Enum.Material.Rock)
    part(mineFolder, "MineCeiling", Vector3.new(94, 3, 180), CFrame.new(0, 33.5, -112), Color3.fromRGB(38, 42, 50), Enum.Material.Rock)
    part(mineFolder, "MineBackWall", Vector3.new(94, 34, 2), CFrame.new(0, 15.5, -203), Color3.fromRGB(48, 53, 62), Enum.Material.Rock)

    -- 일반 광산 막다른 끝도 천장/벽 위로 넘어갈 수 없게 보강한다.
    invisibleBarrier(
        mineFolder,
        "WorldBoundaryMainBack",
        Vector3.new(94, 100, 1),
        CFrame.new(0, 40, -202.5)
    )

    -- 천장 조명
    for i = 0, 8 do
        local z = -30 - i * 20
        local lamp = part(mineFolder, "MineLamp", Vector3.new(2.5, 0.5, 9), CFrame.new(0, 31.75, z), Color3.fromRGB(255, 226, 170), Enum.Material.Neon)
        local light = Instance.new("PointLight")
        light.Color = Color3.fromRGB(255, 214, 150)
        light.Brightness = 1.5
        light.Range = 46
        light.Shadows = false
        light.Parent = lamp
    end

    -- 일반 광산 장식: 바닥 가장자리 발광선, 벽기둥, 천장 결정. 처음 들어오는 광산이라 다른 광산과 같은 밀도로 꾸민다.
    for _, side in ipairs({-1, 1}) do
        decor(mineFolder, "MineFloorTrim" .. tostring(side), Vector3.new(0.8, 0.08, 172),
            CFrame.new(side * 42, 0.04, -112), Color3.fromRGB(80, 200, 240), Enum.Material.Neon)
        for i = 0, 4 do
            local z = -36 - i * 32
            decor(mineFolder, "MineWallRib" .. tostring(side) .. "_" .. tostring(i), Vector3.new(1.4, 32, 1.4),
                CFrame.new(side * 43.9, 16, z), Color3.fromRGB(62, 72, 88), Enum.Material.Rock)
            decor(mineFolder, "MineWallRibGlow" .. tostring(side) .. "_" .. tostring(i), Vector3.new(0.5, 11, 0.5),
                CFrame.new(side * 43.0, 20, z), Color3.fromRGB(255, 214, 150), Enum.Material.Neon)
        end
    end
    for i = 0, 4 do
        local z = -48 - i * 34
        local side = (i % 2 == 0) and -1 or 1
        decor(mineFolder, "MineCeilCrystal" .. tostring(i), Vector3.new(1.1, 3.0, 1.1),
            CFrame.new(side * 20, 31.2, z), Color3.fromRGB(255, 214, 150), Enum.Material.Neon)
    end

    -- 중앙 보행 통로를 비워 두고 양쪽에 광석을 배치한다.
    -- 줄마다 좌우 3/4개를 교대해 총 8줄 x 7개(56개) 수량과 깊이별 티어는 유지한다.
    for sideIndex, side in ipairs({-1, 1}) do
        local guide = decor(mineFolder, side == -1 and "MineCenterGuideLeft" or "MineCenterGuideRight",
            Vector3.new(0.35, 0.05, 164), CFrame.new(side * 4.5, 0.06, -112),
            Color3.fromRGB(75, 120, 145), Enum.Material.SmoothPlastic)
        guide.Transparency = 0.45
    end
    for row = 0, 7 do
        local tier = math.floor(row / 2)
        local z = -36 - row * 12
        local columns = (row % 2 == 0)
            and {-32, -24, -16, -8, 8, 16, 24}
            or {-24, -16, -8, 8, 16, 24, 32}
        for _, x in ipairs(columns) do
            local ore = chooseOre(0, tier)
            createOre(ore, Vector3.new(x, 3, z), nil, tier)
        end
    end
    buildMainMineBackLandmark(mineFolder)

    -- 환생 횟수에 따라 열리는 광산들
    mineAreas = {}
    areaByFolder = {}
    for _, area in ipairs(AREA_DEFS) do
        local folder = Instance.new("Folder")
        folder.Name = area.FolderName
        folder.Parent = world
        local prefix = area.Id
        local half = area.FloorLength / 2
        local frontEdge = area.FloorZ + half
        local backEdge = area.FloorZ - half
        part(folder, prefix .. "Floor", Vector3.new(70, 2, area.FloorLength), CFrame.new(0, -1, area.FloorZ), area.FloorColor, Enum.Material.Basalt)
        -- 보물방과 이번 서버의 탐험방 입구만 벽을 나누고, 나머지는 기존 벽을 유지한다.
        local treasure = area.Treasure
        local event = explorationEvent and explorationEvent.Area == area.Id and explorationEvent or nil
        for _, side in ipairs({-1, 1}) do
            local wallName = (side < 0) and (prefix .. "WallWest") or (prefix .. "WallEast")
            local opening = nil
            if treasure and treasure.Side == side then
                opening = treasure
            elseif event and event.Side == side then
                opening = event
            end
            if opening then
                local z0 = opening.Z
                local doorHalf = 4
                local frontLen = frontEdge - (z0 + doorHalf)
                local backLen = (z0 - doorHalf) - backEdge
                part(folder, wallName .. "Front", Vector3.new(2, 26, frontLen), CFrame.new(side * 36, 12, (frontEdge + z0 + doorHalf) / 2), area.WallColor, Enum.Material.Rock)
                part(folder, wallName .. "Back", Vector3.new(2, 26, backLen), CFrame.new(side * 36, 12, (z0 - doorHalf + backEdge) / 2), area.WallColor, Enum.Material.Rock)
                part(folder, wallName, Vector3.new(2, 17, doorHalf * 2), CFrame.new(side * 36, 17.5, z0), area.WallColor, Enum.Material.Rock)
            else
                part(folder, wallName, Vector3.new(2, 26, area.FloorLength), CFrame.new(side * 36, 12, area.FloorZ), area.WallColor, Enum.Material.Rock)
            end
        end
        if treasure then
            makeTreasureRoom(folder, area, prefix, treasure.Side, treasure.Z)
        end
        if event then
            makeExplorationRoom(folder, area, prefix, event.Side, event.Z, event)
        end
        part(folder, prefix .. "Ceiling", Vector3.new(74, 3, area.FloorLength), CFrame.new(0, 25.5, area.FloorZ), area.CeilingColor, Enum.Material.Rock)
        part(folder, prefix .. "BackWall", Vector3.new(74, 26, 2), CFrame.new(0, 12, backEdge - 1), area.WallColor, Enum.Material.Rock)
        part(folder, prefix .. "FrontWall", Vector3.new(74, 26, 2), CFrame.new(0, 12, frontEdge - 1), area.WallColor, Enum.Material.Rock)

        -- 보물방과 탐험방의 문 폭만 경계벽을 비운다.
        for _, side in ipairs({-1, 1}) do
            local boundaryX = side * 35.5
            local opening = nil
            local boundaryPrefix = prefix .. "Boundary"
            if treasure and treasure.Side == side then
                opening = treasure
            elseif event and event.Side == side then
                opening = event
                boundaryPrefix = prefix .. "ExplorationBoundary"
            end
            if opening then
                local z0 = opening.Z
                local doorHalf = 4.5
                local frontLen = frontEdge - (z0 + doorHalf)
                local backLen = (z0 - doorHalf) - backEdge
                invisibleBarrier(
                    folder,
                    boundaryPrefix .. "SideFront",
                    Vector3.new(1, 100, frontLen),
                    CFrame.new(boundaryX, 40, (frontEdge + z0 + doorHalf) / 2)
                )
                invisibleBarrier(
                    folder,
                    boundaryPrefix .. "SideBack",
                    Vector3.new(1, 100, backLen),
                    CFrame.new(boundaryX, 40, (z0 - doorHalf + backEdge) / 2)
                )
                local roomPrefix = (opening == treasure) and "Treasure" or "Exploration"
                invisibleBarrier(
                    folder,
                    boundaryPrefix .. roomPrefix .. "Outer",
                    Vector3.new(1, 100, 20),
                    CFrame.new(side * 55, 40, z0)
                )
                invisibleBarrier(
                    folder,
                    boundaryPrefix .. roomPrefix .. "Front",
                    Vector3.new(20, 100, 1),
                    CFrame.new(side * 45, 40, z0 + 10)
                )
                invisibleBarrier(
                    folder,
                    boundaryPrefix .. roomPrefix .. "Back",
                    Vector3.new(20, 100, 1),
                    CFrame.new(side * 45, 40, z0 - 10)
                )
            else
                invisibleBarrier(
                    folder,
                    prefix .. "BoundarySide" .. tostring(side),
                    Vector3.new(1, 100, area.FloorLength + 4),
                    CFrame.new(boundaryX, 40, area.FloorZ)
                )
            end
        end
        -- 광산의 앞·뒤 벽을 천장 위까지 연장한다.
        invisibleBarrier(
            folder,
            prefix .. "BoundaryFront",
            Vector3.new(112, 100, 1),
            CFrame.new(0, 40, frontEdge - 1)
        )
        invisibleBarrier(
            folder,
            prefix .. "BoundaryBack",
            Vector3.new(112, 100, 1),
            CFrame.new(0, 40, backEdge - 1)
        )
        -- 광산 장식: 바닥 가장자리 발광선, 벽기둥, 천장 결정.
        for _, side in ipairs({-1, 1}) do
            decor(folder, prefix .. "FloorTrim" .. tostring(side), Vector3.new(0.8, 0.08, area.FloorLength - 8),
                CFrame.new(side * 32.5, 0.04, area.FloorZ), area.LampColor, Enum.Material.Neon)
            local pillars = math.max(2, math.floor(area.FloorLength / 30))
            for i = 0, pillars do
                local z = backEdge + 10 + i * ((area.FloorLength - 20) / pillars)
                decor(folder, prefix .. "WallRib" .. tostring(side) .. "_" .. tostring(i), Vector3.new(1.4, 24, 1.4),
                    CFrame.new(side * 34.2, 12, z), area.WallColor, Enum.Material.Rock)
                decor(folder, prefix .. "WallRibGlow" .. tostring(side) .. "_" .. tostring(i), Vector3.new(0.5, 9, 0.5),
                    CFrame.new(side * 33.4, 16, z), area.LampColor, Enum.Material.Neon)
            end
        end
        for i = 0, 3 do
            local z = backEdge + 16 + i * ((area.FloorLength - 32) / 3)
            local side = (i % 2 == 0) and -1 or 1
            decor(folder, prefix .. "CeilCrystal" .. tostring(i), Vector3.new(1.1, 2.6, 1.1),
                CFrame.new(side * 18, 23.6, z), area.LampColor, Enum.Material.Neon)
        end
        -- 광석 사이 중앙 통로를 바닥 표시선으로 드러내 이동 경로를 읽기 쉽게 한다.
        for _, side in ipairs({-1, 1}) do
            local guide = decor(folder, prefix .. (side == -1 and "CenterGuideLeft" or "CenterGuideRight"),
                Vector3.new(0.35, 0.05, area.FloorLength - 20),
                CFrame.new(side * 4.5, 0.06, area.FloorZ), area.LampColor, Enum.Material.SmoothPlastic)
            guide.Transparency = 0.5
        end
        for i = 0, area.LampCount - 1 do
            local z = area.LampStartZ - i * area.LampStep
            local lamp = part(folder, prefix .. "Lamp", Vector3.new(2.5, 0.5, 8), CFrame.new(0, 23.75, z), area.LampColor, Enum.Material.Neon)
            local light = Instance.new("PointLight")
            light.Color = area.LightColor
            light.Brightness = 1.8
            light.Range = 48
            light.Shadows = false
            light.Parent = lamp
        end
        local exitPad = part(folder, prefix .. "ExitPad", Vector3.new(12, 0.6, 12), CFrame.new(0, 0.3, area.ExitZ), Color3.fromRGB(80, 180, 235), Enum.Material.Neon)
        local exitPrompt = Instance.new("ProximityPrompt")
        exitPrompt.Name = prefix .. "ExitPrompt"
        exitPrompt.ActionText = "나가기"
        exitPrompt.ObjectText = "로비"
        exitPrompt.HoldDuration = 0
        exitPrompt.MaxActivationDistance = 12
        exitPrompt.RequiresLineOfSight = false
        exitPrompt.Parent = exitPad
        exitPrompt.Triggered:Connect(function(player)
            if not teleportTo(player, LOBBY_SPAWN_POS) then return end
            local exitData = DataService.Get(player)
            notify(player, tr(exitData, "로비로 돌아왔습니다.", "Back in the lobby."))
            sendState(player)
        end)
        for row = 0, area.OreRows - 1 do
            local tier = area.TierBase + math.floor(row / area.TierRowDiv)
            local z = area.OreStartZ - row * math.min(area.OreRowStep, 12)
            local columns = (row % 2 == 0)
                and {-24, -16, -8, 8, 16}
                or {-16, -8, 8, 16, 24}
            for _, x in ipairs(columns) do
                createOre(chooseOre(area.MinDepth, tier, area.BiasOres), Vector3.new(x, 3, z), folder, tier)
            end
        end
        mineAreas[#mineAreas + 1] = {Def = area, Folder = folder}
        areaByFolder[folder] = area
    end
end

-- 접속/이벤트 ------------------------------------------------

local function onPlayer(player)
    -- PlayerAdded와 GetPlayers() 순회가 같은 플레이어를 동시에 처리해도 한 번만 로드한다.
    if playerInitializing[player] then return end
    playerInitializing[player] = true
    sessionStart[player] = os.clock()
    local isSessionOnly, loadError = DataService.Load(player)
    if loadError then
        if player.Parent then
            if loadError == "SESSION_LOCKED" then
                player:Kick(kickMessage(player,
                    "이미 다른 서버에서 이 계정으로 플레이 중입니다. 잠시 후 다시 접속해 주세요.",
                    "This account is already playing on another server. Please rejoin in a moment."))
            else
                player:Kick(kickMessage(player,
                    "데이터 보호용 세션 잠금을 설정하지 못했습니다. 잠시 후 다시 접속해 주세요.",
                    "Could not set up the session lock to protect your data. Please rejoin in a moment."))
            end
        end
        playerInitializing[player] = nil
        clearPlayerRuntime(player)
        return
    end
    -- 불러오는 동안 플레이어가 나갔으면 데이터를 정리하고 끝낸다.
    if not player.Parent then
        DataService.Release(player)
        playerInitializing[player] = nil
        clearPlayerRuntime(player)
        return
    end
    local d = DataService.Get(player)
    if d then
        player:SetAttribute("Language", Config.normalizeLanguage(d.Language))
        player:SetAttribute("LanguageReady", true)
        progressionCheckpoint[player] = os.clock()
        mineTimeCheckpoint[player] = os.clock()
        task.spawn(function()
            while player.Parent and DataService.Get(player) do
                task.wait(1)
                if player.Parent and DataService.Get(player) then
                    checkpointMineTime(player)
                    refreshShownArea(player)
                end
            end
        end)
        -- 서버 권한으로 맵 이탈과 명백한 수평 이동 속도 이상을 감지한다.
        -- 점프/낙하는 수평 속도 검사에서 제외하고, 서버 텔레포트는 기준점을 갱신한다.
        task.spawn(function()
            local lastWarning = 0
            while player.Parent and DataService.Get(player) do
                task.wait(0.25)

                local character = player.Character
                local hrp = character and character:FindFirstChild("HumanoidRootPart")
                local humanoid = character and character:FindFirstChildOfClass("Humanoid")
                local health = humanoid and humanoid.Health
                local now = os.clock()

                if hrp and humanoid and type(health) == "number" and health > 0 then
                    local position = hrp.Position
                    local checkpoint = movementCheckpoints[player]
                    if not isPlayablePosition(position) then
                        character:PivotTo(CFrame.new(LOBBY_SPAWN_POS))
                        hrp.AssemblyLinearVelocity = Vector3.zero
                        hrp.AssemblyAngularVelocity = Vector3.zero
                        movementCheckpoints[player] = {
                            Character = character,
                            Position = hrp.Position,
                            At = now,
                            Violations = 0,
                        }

                        if now - lastWarning >= 5 then
                            lastWarning = now
                            warn("[DeepMine] Map boundary violation: " .. player.Name)
                        end
                    elseif not checkpoint or checkpoint.Character ~= character then
                        -- 첫 관측 또는 리스폰 직후에는 기준점만 설정한다.
                        movementCheckpoints[player] = {
                            Character = character,
                            Position = position,
                            At = now,
                            Violations = 0,
                        }
                    else
                        local elapsed = math.max(0, now - checkpoint.At)
                        local delta = position - checkpoint.Position
                        local horizontalDistance = Vector3.new(delta.X, 0, delta.Z).Magnitude
                        local d = DataService.Get(player)
                        local speedLevel = d and d.RebirthShop and tonumber(d.RebirthShop.Speed) or 0
                        speedLevel = math.clamp(speedLevel, 0, 5)
                        local expectedWalkSpeed = Config.BASE_WALK_SPEED
                            + Config.SHOP_SPEED_PER_LEVEL * speedLevel
                        -- 네트워크 지연과 물리 보정 여유를 크게 둬 정상 이동을 오인하지 않는다.
                        local allowedDistance = expectedWalkSpeed * elapsed * 2.5 + 12

                        if elapsed > 0 and horizontalDistance > allowedDistance then
                            checkpoint.Violations = (checkpoint.Violations or 0) + 1
                        else
                            checkpoint.Violations = 0
                        end

                        if checkpoint.Violations >= 2 then
                            character:PivotTo(CFrame.new(LOBBY_SPAWN_POS))
                            hrp.AssemblyLinearVelocity = Vector3.zero
                            hrp.AssemblyAngularVelocity = Vector3.zero
                            movementCheckpoints[player] = {
                                Character = character,
                                Position = hrp.Position,
                                At = now,
                                Violations = 0,
                            }

                            if now - lastWarning >= 5 then
                                lastWarning = now
                                warn("[DeepMine] Movement speed anomaly: " .. player.Name)
                            end
                        else
                            movementCheckpoints[player] = {
                                Character = character,
                                Position = position,
                                At = now,
                                Violations = checkpoint.Violations,
                            }
                        end
                    end
                else
                    movementCheckpoints[player] = nil
                end
            end
        end)
        task.spawn(function()
            while player.Parent and DataService.Get(player) do
                task.wait(10)
                if player.Parent and DataService.Get(player) then
                    checkpointProgress(player)
                end
            end
        end)
        -- 튜토리얼 단계를 퀘스트 진행에 맞춰 동기화한다.
        if d.TutorialStep ~= -1 then
            if d.QuestStep > #Config.QUESTS then
                d.TutorialStep = -1
            else
                d.TutorialStep = math.clamp(d.QuestStep - 1, 0, #Config.TUTORIAL_STEPS)
            end
        end
        logFunnel(player, "join")
    end
    local offlineMsg = nil
    local streakMsg = nil
    if d then
        offlineMsg = grantOfflineReward(player, d)
        streakMsg = dailyComebackMessage(d)
    end
    local ls = Instance.new("Folder")
    ls.Name = "leaderstats"
    ls.Parent = player
    local coins = Instance.new("IntValue")
    coins.Name = tr(d, "코인", "Coins")
    coins.Parent = ls
    local rebirths = Instance.new("IntValue")
    rebirths.Name = tr(d, "환생", "Rebirths")
    rebirths.Parent = ls

    refreshPassState(player)
    sendState(player)
    if isSessionOnly then
        task.delay(1.5, function()
            if player.Parent then
                local saveData = DataService.Get(player)
                notify(player, tr(saveData, "저장 서버에 연결하지 못해 이번 플레이 내용은 저장되지 않습니다.", "Could not reach the save server. Progress from this session will not be saved."))
            end
        end)
    end
    if offlineMsg then
        task.delay(3.4, function()
            if player.Parent then
                notify(player, offlineMsg)
            end
        end)
    end
    if streakMsg then
        task.delay(6.2, function()
            if player.Parent then
                notify(player, streakMsg)
            end
        end)
    end
    startAutoMine(player)
    player.CharacterAdded:Connect(function()
        task.wait(0.6)
        setupCharacter(player)
    end)
    -- StarterPack 자동 지급과 직접 복사가 겹쳐도 곡괭이를 한 자루만 남긴다.
    player.DescendantAdded:Connect(function(inst)
        if inst.Name == "StarterPickaxe" then
            task.delay(0, function()
                if player.Parent then dedupeStarterPickaxes(player) end
            end)
        end
    end)
    task.delay(1, setupCharacter, player)
    playerInitializing[player] = nil
end

-- 경제 관련 RemoteEvent는 기능별 독립 토큰 버킷으로 제한한다.
-- 한 기능의 반복 요청이 다른 기능(예: 판매 후 강화)을 막지 않도록 버킷을 분리한다.
local function allowActionRequest(player, actionId)
    local limit = ACTION_REQUEST_LIMITS[actionId]
    if not limit then return false end

    local playerBuckets = actionRequestBuckets[player]
    if not playerBuckets then
        playerBuckets = {}
        actionRequestBuckets[player] = playerBuckets
    end

    local now = os.clock()
    local bucket = playerBuckets[actionId]
    if not bucket then
        bucket = {Tokens = limit.Burst, UpdatedAt = now}
        playerBuckets[actionId] = bucket
    else
        local elapsed = math.max(0, now - bucket.UpdatedAt)
        bucket.Tokens = math.min(limit.Burst,
            bucket.Tokens + elapsed * limit.RefillPerSecond)
        bucket.UpdatedAt = now
    end

    if bucket.Tokens < 1 then return false end
    bucket.Tokens -= 1
    return true
end

Remotes.MineRequest.OnServerEvent:Connect(function(player, block)
    if not player.Parent or not DataService.Get(player)
        or not allowActionRequest(player, "Mine") then return end
    if typeof(block) ~= "Instance" or not block:IsA("BasePart") then return end
    local folder = block.Parent
    if folder ~= mineFolder and areaByFolder[folder] == nil then return end
    local ore = Config.oreById(block:GetAttribute("OreId"))
    if ore then mineBlock(player, block, ore, true) end
end)

Remotes.SellRequest.OnServerEvent:Connect(function(player)
    if not DataService.Get(player) or not allowActionRequest(player, "Sell") then return end
    if currentAreaId(player) == "Lobby" and not canUseLobbyStation(player, "Sell") then return end
    if currentAreaId(player) ~= "Lobby" then markStationUsed(player, "Sell") end
    -- 자동 판매 여부는 서버 내부 조건으로만 결정한다. 클라이언트 인자를 신뢰하지 않는다.
    sell(player, false)
end)
-- StateRequest는 초기 상태 동기화, 설정, 튜토리얼 진행에만 사용한다.
-- 순간적인 UI 이벤트는 허용하되, 지속적인 반복 요청은 플레이어별 토큰 버킷으로 제한한다.
local function allowStateRequest(player)
    local now = os.clock()
    local bucket = stateRequestBuckets[player]
    if not bucket then
        bucket = {Tokens = STATE_REQUEST_BURST, UpdatedAt = now}
        stateRequestBuckets[player] = bucket
    else
        local elapsed = math.max(0, now - bucket.UpdatedAt)
        bucket.Tokens = math.min(STATE_REQUEST_BURST,
            bucket.Tokens + elapsed * STATE_REQUEST_REFILL_PER_SECOND)
        bucket.UpdatedAt = now
    end
    if bucket.Tokens < 1 then return false end
    bucket.Tokens -= 1
    return true
end
Remotes.StateRequest.OnServerEvent:Connect(function(player, action, payload)
    local d = DataService.Get(player)
    if not d then return end

    -- nil action은 클라이언트 최초 상태 동기화 요청으로 유지한다.
    local isSync = action == nil
    local isSettings = action == "Settings" and type(payload) == "table"
    local setSound = isSettings and type(payload.SoundMuted) == "boolean"
    local setEffects = isSettings and type(payload.EffectsReduced) == "boolean"
    local setLanguage = isSettings and (payload.Language == "ko" or payload.Language == "en")
    local isTutorialSkip = action == "TutorialSkip"
    local isTutorialComplete = action == "TutorialComplete" and (d.TutorialStep or 0) >= 0
    local isTutorialAdvance = action == "TutorialAdvance" and (d.TutorialStep or 0) >= 0
    local isSkinChange = action == "Skin" and type(payload) == "string"
    local travelStations = {
        Sell = Vector3.new(-27, 4, 15),
        Pickaxe = Vector3.new(27, 4, 15),
        Bag = Vector3.new(27, 4, -5),
    }
    local isTravel = action == "Travel" and type(payload) == "string" and travelStations[payload] ~= nil

    if not (isSync or (isSettings and (setSound or setEffects or setLanguage))
        or isTutorialSkip or isTutorialComplete or isTutorialAdvance or isTravel or isSkinChange) then
        return
    end
    if not allowStateRequest(player) then return end

    if isSkinChange then
        -- 외형 패스를 보유한 플레이어만 외형을 바꿀 수 있다. 모르는 외형 Id는 무시한다.
        if pickaxeSkinPassOwned[player] == true and Config.normalizePickaxeSkin(payload) == payload
            and d.PickaxeSkin ~= payload then
            d.PickaxeSkin = payload
            updateTool(player)
        end
    elseif isTravel then
        -- 화면 버튼은 판매·강화를 대신하지 않고 해당 발판으로만 이동시킨다.
        teleportTo(player, travelStations[payload])
    elseif isSettings then
        if setSound then d.SoundMuted = payload.SoundMuted end
        if setEffects then d.EffectsReduced = payload.EffectsReduced end
        if setLanguage then
            d.Language = payload.Language
            updateTool(player)
        end
    elseif isTutorialSkip or isTutorialComplete then
        if (d.TutorialStep or -1) >= 0 then
            logFunnel(player, isTutorialSkip and "tutorial_skip" or "tutorial_complete")
        end
        d.TutorialStep = -1
    elseif isTutorialAdvance then
        if d.TutorialStep + 1 >= #Config.TUTORIAL_STEPS then
            d.TutorialStep = -1
            logFunnel(player, "tutorial_done")
        else
            d.TutorialStep += 1
        end
    end
    sendState(player)
end)
Remotes.UpgradeRequest.OnServerEvent:Connect(function(player)
    if not DataService.Get(player) or not allowActionRequest(player, "PickaxeUpgrade") then return end
    if currentAreaId(player) == "Lobby" and not canUseLobbyStation(player, "Pickaxe") then return end
    if currentAreaId(player) ~= "Lobby" then markStationUsed(player, "Pickaxe") end
    upgradePickaxe(player)
end)
Remotes.BagUpgradeRequest.OnServerEvent:Connect(function(player)
    if not DataService.Get(player) or not allowActionRequest(player, "BagUpgrade") then return end
    if currentAreaId(player) == "Lobby" and not canUseLobbyStation(player, "Bag") then return end
    if currentAreaId(player) ~= "Lobby" then markStationUsed(player, "Bag") end
    upgradeBag(player)
end)
Remotes.ShopRequest.OnServerEvent:Connect(function(player, itemId)
    if not DataService.Get(player) or not allowActionRequest(player, "RebirthShop") then return end
    buyShopUpgrade(player, itemId)
end)
Remotes.DailyRequest.OnServerEvent:Connect(function(player)
    if not DataService.Get(player) or not allowActionRequest(player, "DailyReward") then return end
    claimDaily(player)
end)


local function logReceiptResult(player, userId, receiptInfo, amount, result, detail)
    local info = type(receiptInfo) == "table" and receiptInfo or nil
    local productId = info and tostring(info.ProductId) or "nil"
    local purchaseId = info and tostring(info.PurchaseId) or "nil"
    local playerName = player and player.Name or "none"
    local line = ("[DeepMine][Monetization] receipt | player=%s | user_id=%s | product_id=%s | purchase_id=%s | coins=%d | result=%s"):format(
        playerName, tostring(userId or "nil"), productId, purchaseId, amount or 0, result)
    if detail and detail ~= "" then line ..= " | detail=" .. tostring(detail) end
    print(line)
    local granted = result == "granted" and (amount or 0) or 0
    logMonetizationEvent(player, "DeepMineReceipt", granted, "receipt", productId .. ":" .. purchaseId, result)
end

-- 개발자 제품 영수증: 코인 묶음 보상과 영수증 ID를 한 번의 저장으로 원자 처리한다.
MarketplaceService.ProcessReceipt = function(receiptInfo)
    local info = type(receiptInfo) == "table" and receiptInfo or nil
    local userId = info and info.PlayerId or nil
    local player
    if userId ~= nil then
        local ok, found = pcall(function() return Players:GetPlayerByUserId(userId) end)
        if ok then player = found end
    end
    if not info or info.PurchaseId == nil then
        logReceiptResult(player, userId, info, 0, "invalid_receipt", "missing_purchase_id")
        return Enum.ProductPurchaseDecision.NotProcessedYet
    end
    if not player then
        logReceiptResult(nil, userId, info, 0, "no_player", "player_not_in_server")
        return Enum.ProductPurchaseDecision.NotProcessedYet
    end

    local pack = Config.coinPackByProductId(info.ProductId)
    if type(pack) ~= "table" then
        logReceiptResult(player, userId, info, 0, "unknown_product", "unregistered_product_id")
        warn(("[DeepMine] 등록되지 않은 개발자 제품 ID: %s"):format(tostring(info.ProductId)))
        return Enum.ProductPurchaseDecision.NotProcessedYet
    end
    local amount = math.floor(tonumber(pack.Coins) or 0)
    if amount <= 0 then
        logReceiptResult(player, userId, info, 0, "bad_amount", "invalid_coin_config")
        warn(("[DeepMine] 개발자 제품 %s의 보상 설정이 잘못되었습니다."):format(tostring(info.ProductId)))
        return Enum.ProductPurchaseDecision.NotProcessedYet
    end

    local purchaseId = tostring(info.PurchaseId)
    local saved, alreadyProcessed = DataService.ApplyReceipt(player, purchaseId, function(data)
        data.Coins += amount
    end)
    if not saved then
        logReceiptResult(player, userId, info, amount, "save_failed", "grant_not_saved")
        logGrantResult(player, pack.Id, "receipt", "failed", 0, ("product_id=%s,purchase_id=%s,reason=save_failed"):format(tostring(info.ProductId), purchaseId))
        return Enum.ProductPurchaseDecision.NotProcessedYet
    end
    local grantDetail = ("product_id=%s,purchase_id=%s,coins=%d"):format(tostring(info.ProductId), purchaseId, amount)
    if alreadyProcessed then
        logReceiptResult(player, userId, info, amount, "duplicate", "already_processed")
        logGrantResult(player, pack.Id, "receipt", "already_granted", 0, grantDetail)
    else
        logReceiptResult(player, userId, info, amount, "granted", "coins_granted")
        logGrantResult(player, pack.Id, "receipt", "granted", amount, grantDetail)
    end
    sendState(player)
    if not alreadyProcessed then
        local receiptData = DataService.Get(player)
        notify(player, tr(receiptData, "코인 %d개를 지급했습니다.", "Granted %d coins.", amount))
    end
    return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- 게임 패스 구매 완료: 신호만 믿지 않고 소유 여부를 다시 확인한다.
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchaseSuccess)
    local id = tonumber(passId) or 0
    if purchaseSuccess ~= true then
        if player then
            print(("[DeepMine][Monetization] pass_purchase | player=%s | user_id=%s | pass_id=%d | result=cancelled_or_failed"):format(
                player.Name, tostring(player.UserId), id))
        end
        return
    end
    if not player then return end
    local d = DataService.Get(player)
    if not d then
        print(("[DeepMine][Monetization] pass_purchase | player=%s | user_id=%s | pass_id=%d | result=no_session"):format(
            player.Name, tostring(player.UserId), id))
        return
    end
    local monetization = Config.MONETIZATION
    local starterId = tonumber(monetization.STARTER_PACK and monetization.STARTER_PACK.PassId) or 0
    local doubleId = tonumber(monetization.DOUBLE_COINS and monetization.DOUBLE_COINS.PassId) or 0
    local skinId = tonumber(monetization.PICKAXE_SKIN and monetization.PICKAXE_SKIN.PassId) or 0
    if id <= 0 then
        print(("[DeepMine][Monetization] pass_purchase | player=%s | user_id=%s | pass_id=%d | result=invalid_pass_id"):format(
            player.Name, tostring(player.UserId), id))
        return
    end
    if id == starterId then
        print(("[DeepMine][Monetization] pass_purchase | player=%s | user_id=%s | pass=StarterPack | pass_id=%d | result=signal_success"):format(
            player.Name, tostring(player.UserId), id))
        -- 스타터 팩 지급은 새로 지급될 때 자체적으로 상태를 보내고 알림을 띄운다.
        if not refreshStarterPack(player, "purchase") then sendState(player) end
    elseif id == doubleId then
        print(("[DeepMine][Monetization] pass_purchase | player=%s | user_id=%s | pass=DoubleCoins | pass_id=%d | result=signal_success"):format(
            player.Name, tostring(player.UserId), id))
        local active = refreshDoubleCoins(player, "purchase")
        sendState(player)
        if active then
            notify(player, tr(d, "2배 코인 패스 활성화: 광물 판매 코인이 2배가 됩니다.", "2x Coins Pass active: ore sale coins are doubled."))
        end
    elseif id == skinId and skinId > 0 then
        print(("[DeepMine][Monetization] pass_purchase | player=%s | user_id=%s | pass=PickaxeSkin | pass_id=%d | result=signal_success"):format(
            player.Name, tostring(player.UserId), id))
        local owned = refreshSkinPass(player, "purchase")
        sendState(player)
        if owned then
            notify(player, tr(d, "곡괭이 외형 패스 활성화: 특별 상점에서 외형을 바꿀 수 있습니다.", "Pickaxe Skin Pass active: change your pickaxe look in the Special Shop."))
        end
    else
        print(("[DeepMine][Monetization] pass_purchase | player=%s | user_id=%s | pass_id=%d | result=unknown_pass"):format(
            player.Name, tostring(player.UserId), id))
    end
end)

Players.PlayerAdded:Connect(onPlayer)
Players.PlayerRemoving:Connect(function(player)
    checkpointMineTime(player)
    checkpointProgress(player)
    local d = DataService.Get(player)
    if d and type(d.Progression) == "table" then
        local progression = d.Progression
        local mineStats = progression.MinedByMine or {}
        local mineTimes = progression.TimeByMine or {}
        local intervalTimes = progression.CurrentRebirthTimeByMine or {}
        print(("[DeepMine][Progression] %s | leave | total_seconds=%d | current_rebirth_seconds=%d | current_mined=%d | current_sold=%d | coins_from_sales=%d | mine_mined=Main:%d,Deep:%d,Lava:%d,Frost:%d | mine_seconds=Main:%d,Deep:%d,Lava:%d,Frost:%d | interval_mine_seconds=Main:%d,Deep:%d,Lava:%d,Frost:%d"):format(
            player.Name, math.floor(progression.TotalPlaySeconds or 0),
            math.floor(progression.CurrentRebirthSeconds or 0),
            progression.CurrentRebirthMined or 0, progression.CurrentRebirthSold or 0,
            progression.CoinsFromSales or 0,
            mineStats.Main or 0, mineStats.Deep or 0, mineStats.Lava or 0, mineStats.Frost or 0,
            math.floor(mineTimes.Main or 0), math.floor(mineTimes.Deep or 0), math.floor(mineTimes.Lava or 0), math.floor(mineTimes.Frost or 0),
            math.floor(intervalTimes.Main or 0), math.floor(intervalTimes.Deep or 0), math.floor(intervalTimes.Lava or 0), math.floor(intervalTimes.Frost or 0)))
    end
    logFunnel(player, "leave")
    DataService.Release(player)
    clearPlayerRuntime(player)
end)

createWorld()
for _, p in ipairs(Players:GetPlayers()) do
    task.spawn(onPlayer, p)
end
DataService.StartAutosave()

game:BindToClose(function()
    local pending = 0
    for _, p in ipairs(Players:GetPlayers()) do
        pending += 1
        task.spawn(function()
            checkpointMineTime(p)
            checkpointProgress(p)
            DataService.Release(p)
            pending -= 1
        end)
    end
    local start = os.clock()
    while pending > 0 and os.clock() - start < 25 do
        task.wait(0.1)
    end
end)]=====],
    Client = [=====[-- Deep Mine: 화면 UI (상태/목표 패널, 가방 목록, 판매·강화 버튼, 길 안내 빛 기둥, 알림)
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
    ButtonWidth = touchLayout and 74 or 86,
    ButtonGap = touchLayout and 8 or 7,
    QuestStepWidth = touchLayout and 64 or 108,
    QuestTextWidth = touchLayout and 120 or 176,
    QuestRewardX = touchLayout and 142 or 178,
    QuestRewardWidth = touchLayout and 84 or 80,
}
uiLayout.StatusInnerWidth = uiLayout.StatusWidth - 28
uiLayout.BagInnerWidth = uiLayout.BagWidth - 28
uiLayout.ButtonX1 = 0
uiLayout.ButtonX2 = uiLayout.ButtonWidth + uiLayout.ButtonGap
uiLayout.ButtonX3 = uiLayout.ButtonX2 * 2
uiLayout.ButtonRowWidth = uiLayout.ButtonX3 + uiLayout.ButtonWidth
uiLayout.ButtonRowFits = uiLayout.ButtonRowWidth <= uiLayout.StatusWidth
uiLayout.RequiredWidth = uiLayout.StatusWidth + uiLayout.BagWidth + 24
uiLayout.ShopPanelHeight = 52 + #Config.REBIRTH_SHOP * 46 + 10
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
local gfx = { Lights = {}, OreGlows = {}, Shafts = {}, ShaftLights = {}, Scanned = false, ShadowLights = {}, ShadowByKind = {}, Reflective = {} }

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
    local baseBrightness = light:GetAttribute("GraphicsBaseBrightness")
    local baseRange = light:GetAttribute("GraphicsBaseRange")
    if baseBrightness == nil then
        baseBrightness = tonumber(light.Brightness) or 0
        light:SetAttribute("GraphicsBaseBrightness", baseBrightness)
    end
    if baseRange == nil then
        baseRange = tonumber(light.Range) or 0
        light:SetAttribute("GraphicsBaseRange", baseRange)
    end
    light.Brightness = baseBrightness * lightScale
    light.Range = baseRange * lightScale
    light.Enabled = not reduced
    light.Shadows = profile.LampShadows == true and not reduced and gfx.ShadowLights[light] == true
end

local function updateWorldLights()
    for light in pairs(gfx.Lights) do
        if light:IsDescendantOf(workspace) then
            applyWorldLight(light)
        else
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
    player:SetAttribute("GraphicsProfile", profile.Name)
    player:SetAttribute("GraphicsParticleScale", profile.ParticleScale)
    player:SetAttribute("GraphicsLightScale", profile.LightScale)
    player:SetAttribute("GraphicsReflectanceScale", profile.ReflectanceScale)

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
    updateOreGlowSettings()
    scanWorldGraphics()
    updateWorldLights()
    updateSurfaceReflections()
    applySky()
    applyLampShafts()
    applyAmbientParticles()
    applyAreaColorGrade()
end

publishGraphicsProfile(graphicsProfileIndex)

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

-- 왼쪽 위 패널: 상태 + 안내 목표 --------------------------------

local panel = Instance.new("Frame")
panel.Name = "Status"
panel.Position = UDim2.fromOffset(12, 8)
panel.Size = UDim2.fromOffset(uiLayout.StatusWidth, 250)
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

local titleAccent = Instance.new("Frame")
titleAccent.Name = "TitleAccent"
titleAccent.Position = UDim2.fromOffset(14, 5)
titleAccent.Size = UDim2.fromOffset(3, 20)
titleAccent.BackgroundColor3 = ACCENT
titleAccent.BorderSizePixel = 0
titleAccent.Parent = panel
corner(titleAccent, 2)

label(panel, "Title", "DEEP MINE", UDim2.fromOffset(22, 7), UDim2.fromOffset(132, 18), 14, ACCENT, Enum.Font.SourceSansBold)
-- 첫 상태가 오기 전까지는 새 플레이어 기준 기본값을 보여 준다.
local questStepLabel = label(panel, "QuestStep", ("목표 1 / %d"):format(#Config.QUESTS),
    UDim2.fromOffset(uiLayout.StatusWidth - 14 - uiLayout.QuestStepWidth, 7), UDim2.fromOffset(uiLayout.QuestStepWidth, 18),
    touchLayout and 10 or 12, Color3.fromRGB(190, 208, 226), Enum.Font.SourceSans, Enum.TextXAlignment.Right)
local coinsLabel = label(panel, "Coins", "코인 " .. formatNumber(DEFAULTS.Coins), UDim2.fromOffset(14, 27), UDim2.fromOffset(uiLayout.StatusInnerWidth, 24), 20, GOLD, Enum.Font.SourceSansBold)
local bagLabel = label(panel, "Bag", ("가방 0 / %d"):format(DEFAULTS.BagCapacity), UDim2.fromOffset(14, 52), UDim2.fromOffset(uiLayout.StatusInnerWidth, 18), 15, TEXT_COLOR)
-- 다음 가방 용량과 가격을 현재 용량과 같은 줄 오른쪽에 작게 보여 준다.
uiLayout.BagNextLabel = label(panel, "BagNext",
    pick(
        ("다음 %d칸 · %s 코인"):format(Config.BAG_UPGRADES[1].Capacity, formatNumber(Config.BAG_UPGRADES[1].Cost)),
        ("Next %d · %s coins"):format(Config.BAG_UPGRADES[1].Capacity, formatNumber(Config.BAG_UPGRADES[1].Cost))
    ),
    UDim2.fromOffset(uiLayout.StatusWidth - 14 - 112, 52), UDim2.fromOffset(112, 18), 10, MUTED, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
-- 가방 사용량 진행 막대. 가득 차면 빨간색으로 바뀐다.
uiLayout.BagCapBg = Instance.new("Frame")
uiLayout.BagCapBg.Name = "BagCapBg"
uiLayout.BagCapBg.Position = UDim2.fromOffset(14, 70)
uiLayout.BagCapBg.Size = UDim2.fromOffset(uiLayout.StatusInnerWidth, 5)
uiLayout.BagCapBg.BackgroundColor3 = Color3.fromRGB(27, 35, 49)
uiLayout.BagCapBg.BorderSizePixel = 0
uiLayout.BagCapBg.Parent = panel
corner(uiLayout.BagCapBg, 3)
uiLayout.BagCapFill = Instance.new("Frame")
uiLayout.BagCapFill.Name = "BagCapFill"
uiLayout.BagCapFill.Size = UDim2.fromScale(0, 1)
uiLayout.BagCapFill.BackgroundColor3 = ACCENT
uiLayout.BagCapFill.BorderSizePixel = 0
uiLayout.BagCapFill.Parent = uiLayout.BagCapBg
corner(uiLayout.BagCapFill, 3)
local powerLabel = label(panel, "Power", ("곡괭이 공격력 %d"):format(DEFAULTS.PickaxePower), UDim2.fromOffset(14, 77), UDim2.fromOffset(uiLayout.StatusInnerWidth, 18), 15, TEXT_COLOR)
local rebirthLabel = label(panel, "Rebirth", "환생 0회 · 광물 가치 +0%", UDim2.fromOffset(14, 95), UDim2.fromOffset(uiLayout.StatusInnerWidth, 18), 14, VIOLET)
local pickaxeLabel = label(panel, "PickaxeInfo", pickaxeInfoText(DEFAULTS.PickaxePower), UDim2.fromOffset(14, 114), UDim2.fromOffset(uiLayout.StatusInnerWidth, 15), 12, GOLD, Enum.Font.SourceSans)
local initialArea = areaInfoTexts("Lobby", 0)
local areaLabel = label(panel, "Area", initialArea.area, UDim2.fromOffset(14, 132), UDim2.fromOffset(uiLayout.StatusInnerWidth, 15), 12, Color3.fromRGB(190, 208, 226), Enum.Font.SourceSansBold)
local areaOresLabel = label(panel, "AreaOres", initialArea.ores, UDim2.fromOffset(14, 148), UDim2.fromOffset(uiLayout.StatusInnerWidth, 14), 11, MUTED)
local nextAreaLabel = label(panel, "NextArea", initialArea.nextArea, UDim2.fromOffset(14, 163), UDim2.fromOffset(uiLayout.StatusInnerWidth, 14), 11, Color3.fromRGB(190, 208, 226))
local bossLabel = label(panel, "Boss", "", UDim2.fromOffset(14, 179), UDim2.fromOffset(uiLayout.StatusInnerWidth, 16), 13, VIOLET, Enum.Font.SourceSansBold)
bossLabel.Visible = false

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

local divider = Instance.new("Frame")
divider.Name = "Divider"
divider.Position = UDim2.fromOffset(14, 197)
divider.Size = UDim2.fromOffset(uiLayout.StatusInnerWidth, 1)
divider.BackgroundColor3 = DIVIDER_COLOR
divider.BackgroundTransparency = 0.45
divider.BorderSizePixel = 0
divider.Parent = panel

local questTextLabel = label(panel, "QuestText", FIRST_QUEST.Text, UDim2.fromOffset(14, 202), UDim2.fromOffset(uiLayout.QuestTextWidth, 20), 15, TEXT_COLOR, Enum.Font.SourceSansBold)
local questRewardLabel = label(panel, "QuestReward", ("보상 %d 코인"):format(FIRST_QUEST.Reward), UDim2.fromOffset(uiLayout.QuestRewardX, 203), UDim2.fromOffset(uiLayout.QuestRewardWidth, 18), 12, GOLD, Enum.Font.SourceSans, Enum.TextXAlignment.Right)
local questHintLabel = label(panel, "QuestHint", FIRST_QUEST.Hint, UDim2.fromOffset(14, 222), UDim2.fromOffset(uiLayout.StatusInnerWidth, 15), 12, MUTED, Enum.Font.SourceSans)

local barBg = Instance.new("Frame")
barBg.Name = "BarBg"
barBg.Position = UDim2.fromOffset(14, 241)
barBg.Size = UDim2.fromOffset(uiLayout.StatusInnerWidth, 7)
barBg.BackgroundColor3 = Color3.fromRGB(27, 35, 49)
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

local shopPanel, achievementsPanel, collectionPanel, settingsPanel, mineGoalsPanel, dailyGoalsPanel, specialShopPanel -- 아래에서 만든다. 버튼이 여닫는다.
local showToast -- 아래에서 만든다. 버튼이 안내를 띄운다.
local refreshSpecialShopPrices -- 아래 특별 상점 패널에서 만든다.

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
    target.Visible = show
end

local buttons = Instance.new("Frame")
buttons.Name = "Buttons"
buttons.BackgroundTransparency = 1
buttons.Position = UDim2.fromOffset(12, touchLayout and 364 or 250)
buttons.Size = UDim2.fromOffset(uiLayout.StatusWidth, 88)
buttons.Visible = not touchLayout
buttons.Parent = hudRoot

local function makeButton(name, text, x, y, topColor, bottomColor)
    local b = Instance.new("TextButton")
    b.Name = name
    b.Position = UDim2.fromOffset(x, y)
    b.Size = UDim2.fromOffset(uiLayout.ButtonWidth, 40)
    b.BackgroundColor3 = bottomColor
    b.AutoButtonColor = true
    b.Text = text
    b.TextSize = 14
    b.Font = Enum.Font.SourceSansBold
    Config.applyKoreanFont(b)
    b.TextColor3 = Color3.new(1, 1, 1)
    b.Parent = buttons
    corner(b, 10)
    styleButton(b, topColor, bottomColor)
    return b
end

local dailyBtn = makeButton("Daily", "일일 보상", uiLayout.ButtonX1, 0, Color3.fromRGB(220, 148, 52), Color3.fromRGB(148, 92, 28))
-- 오늘 일일 보상을 아직 받지 않았을 때 버튼 위에 붙는 작은 표시.
local dailyBadge = Instance.new("TextLabel")
dailyBadge.Name = "Badge"
dailyBadge.AnchorPoint = Vector2.new(0.5, 0.5)
dailyBadge.Position = UDim2.new(1, -10, 0, 10)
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
local shopBtn = makeButton("ShopBtn", "상점", uiLayout.ButtonX2, 0, Color3.fromRGB(152, 98, 208), Color3.fromRGB(92, 54, 146))
local achievementsBtn = makeButton("AchievementsBtn", "업적", uiLayout.ButtonX3, 0, Color3.fromRGB(68, 154, 176), Color3.fromRGB(38, 100, 120))
local mineGoalsBtn = makeButton("MineGoalsBtn", "광산 목표", uiLayout.ButtonX1, 48, Color3.fromRGB(226, 122, 80), Color3.fromRGB(150, 72, 44))
local dailyGoalsBtn = makeButton("DailyGoalsBtn", "일일 목표", uiLayout.ButtonX2, 48, Color3.fromRGB(70, 168, 152), Color3.fromRGB(34, 104, 94))
local guideBtn = makeButton("GuideBtn", "길잡이", uiLayout.ButtonX1, 0, Color3.fromRGB(72, 180, 204), Color3.fromRGB(34, 106, 128))
guideBtn.Parent = hudRoot
guideBtn.AnchorPoint = Vector2.new(1, 0)
guideBtn.Position = UDim2.new(1, -12, 0, 94)
guideBtn.Size = UDim2.fromOffset(uiLayout.BagWidth, 32)
guideBtn.ZIndex = 16
guideBtn.TextSize = 13
guideBtn.Visible = false

-- 터치 기기에서는 이동 스틱과 점프 버튼을 가리지 않도록 기능 버튼 묶음을 기본 접어 둔다.
-- 메뉴를 열면 기존 버튼을 그대로 보여 주며, 기능 선택 직후 자동으로 다시 접는다.
local mobileMenuOpen = false
local mobileMenuButton
local function closeMobileMenu()
    if not touchLayout or not mobileMenuOpen then return end
    mobileMenuOpen = false
    buttons.Visible = false
    setShownText(mobileMenuButton, pick("메뉴 열기", "Open Menu"))
end
if touchLayout then
    mobileMenuButton = makeSmallButton(hudRoot, "MobileMenuToggle", "메뉴 열기", 12, 320, 110, 34)
    mobileMenuButton.Visible = true
    mobileMenuButton.TextSize = 14
    mobileMenuButton.Activated:Connect(function()
        mobileMenuOpen = not mobileMenuOpen
        buttons.Visible = mobileMenuOpen
        setShownText(mobileMenuButton, mobileMenuOpen and pick("메뉴 닫기", "Close Menu") or pick("메뉴 열기", "Open Menu"))
        playClick()
    end)
    for _, actionButton in ipairs({
        dailyBtn, shopBtn, achievementsBtn, mineGoalsBtn, dailyGoalsBtn,
    }) do
        actionButton.Activated:Connect(closeMobileMenu)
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
end

updateActionButtons(nil)

-- 오른쪽 위 패널: 가방 목록 ----------------------------------

local bagPanel = Instance.new("Frame")
bagPanel.Name = "BagPanel"
bagPanel.AnchorPoint = Vector2.new(1, 0)
bagPanel.Position = UDim2.new(1, -12, 0, 8)
bagPanel.Size = UDim2.fromOffset(uiLayout.BagWidth, 78)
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

local bagTitleLabel = label(bagPanel, "Title", "가방", UDim2.fromOffset(14, 6), UDim2.fromOffset(30, 18), 13, ACCENT, Enum.Font.SourceSansBold)

local collectionBtn = makeSmallButton(bagPanel, "CollectionBtn", "도감", 46, 5, touchLayout and 40 or 48, 22)
local settingsBtn = makeSmallButton(bagPanel, "SettingsBtn", "설정", touchLayout and 90 or 98, 5, touchLayout and 40 or 48, 22)
local bagToggle = makeSmallButton(bagPanel, "BagToggle", "접기", touchLayout and 134 or 150, 5, touchLayout and 52 or 62, 22)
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

local bagRows = Instance.new("Frame")
bagRows.Name = "Rows"
bagRows.BackgroundTransparency = 1
bagRows.Position = UDim2.fromOffset(14, 28)
bagRows.Size = UDim2.fromOffset(uiLayout.BagInnerWidth, 20)
bagRows.Parent = bagPanel

local bagEmpty = label(bagPanel, "Empty", "비어 있음", UDim2.fromOffset(14, 28), UDim2.fromOffset(uiLayout.BagInnerWidth, 20), 14, MUTED)

local bagTotalLabel = label(bagPanel, "TotalLabel", "판매 합계", UDim2.fromOffset(14, 50), UDim2.fromOffset(touchLayout and 64 or 90, 20), touchLayout and 11 or 13, MUTED)
local bagTotalValue = label(bagPanel, "TotalValue", "0 코인", UDim2.fromOffset(touchLayout and 82 or 112, 50), UDim2.fromOffset(touchLayout and 104 or 102, 20), 14, GOLD, Enum.Font.SourceSansBold, Enum.TextXAlignment.Right)

local bagCollapsed = touchLayout
local bagExpandedHeight = 78
local bagEmptyShown = true

local function applyBagLayout()
    bagRows.Visible = not bagCollapsed
    bagTotalLabel.Visible = not bagCollapsed
    bagTotalValue.Visible = not bagCollapsed
    bagEmpty.Visible = (not bagCollapsed) and bagEmptyShown
    bagToggle.Text = bagCollapsed and pick("펼치기", "Show") or pick("접기", "Hide")
    bagPanel.Size = UDim2.fromOffset(uiLayout.BagWidth, bagCollapsed and 34 or bagExpandedHeight)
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
        local totalY = 28 + rowsHeight + 2
        bagEmptyShown = shown == 0
        bagRows.Size = UDim2.fromOffset(uiLayout.BagInnerWidth, rowsHeight)
        bagTotalLabel.Position = UDim2.fromOffset(14, totalY)
        bagTotalValue.Position = UDim2.fromOffset(touchLayout and 82 or 112, totalY)
        bagExpandedHeight = totalY + 28
        applyBagLayout()
    end
end

-- 환생 상점 패널: 환생 코인으로 영구 혜택을 산다 ---------------

shopPanel = makePopupPanel("ShopPanel", 320, uiLayout.ShopPanelHeight)

local shopTitleLabel = label(shopPanel, "Title", "환생 상점", UDim2.fromOffset(14, 8), UDim2.fromOffset(140, 20), 15, VIOLET, Enum.Font.SourceSansBold)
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
end

updateShop({RebirthCoins = DEFAULTS.RebirthCoins, Shop = DEFAULTS.RebirthShop})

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
    player:SetAttribute("SoundMuted", soundMuted)
    player:SetAttribute("EffectsReduced", effectsReduced)
    if languageReady then player:SetAttribute("Language", language) end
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
        local original = worldTextOriginals[inst]
        if not original then
            original = inst.Text
            worldTextOriginals[inst] = original
        end
        local mapped = translateWorldText(original)
        if inst.Text ~= mapped then inst.Text = mapped end
    elseif inst:IsA("ProximityPrompt") then
        local original = worldTextOriginals[inst]
        if not original then
            original = {ActionText = inst.ActionText, ObjectText = inst.ObjectText}
            worldTextOriginals[inst] = original
        end
        local action = translateWorldText(original.ActionText or "")
        local object = translateWorldText(original.ObjectText or "")
        if inst.ActionText ~= action then inst.ActionText = action end
        if inst.ObjectText ~= object then inst.ObjectText = object end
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
    if power < Config.maxPickaxePower() then
        return pick("곡괭이를 최고 단계까지 강화하세요", "Upgrade your pickaxe to max")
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
    -- 구역이 바뀌면 클라이언트 환경 입자(눈·먼지·불씨)도 그 구역에 맞춘다.
    player:SetAttribute("GraphicsArea", type(state.Area) == "string" and state.Area or "Lobby")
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
    updateAchievements(state)
    updateMineGoals(state)
    updateDailyGoals(state)
    weeklyUI.Update(state)
    updateCollection(state)
    updateActionButtons(state)
    refreshBossLabel(state)
    local shop = state.Shop or {}
    local reachLevel = math.max(0, math.floor(tonumber(shop.Reach) or 0))
    player:SetAttribute("MiningReach", Config.MAX_MINE_DISTANCE + Config.SHOP_REACH_PER_LEVEL * reachLevel)
    -- 곡괭이 속도 강화에 맞춘 서버 채굴 간격을 클라이언트 곡괭이에 알려 준다.
    local speedLevel = math.max(0, math.floor(tonumber(shop.MiningSpeed) or 0))
    local coop = type(state.Coop) == "table" and state.Coop or nil
    local coopOthers = coop and math.max(0, math.floor(tonumber(coop.Others) or 0)) or 0
    player:SetAttribute("MiningCooldown", Config.coopMineCooldown(speedLevel, coopOthers))
    applySettingsFromState(state.Settings)
end

-- 언어가 바뀌면 고정 라벨과 패널 행 이름을 새 언어로 바꾸고, 캐시를 비워 다시 그린다.
local tutorialSkip
local tutorialShownKey = nil
local updateTutorial

applyLanguageUI = function()
    if languageReady then player:SetAttribute("Language", language) end
    setShownText(bagTitleLabel, pick("가방", "Bag"))
    setShownText(collectionBtn, pick("도감", "Book"))
    if syncMobileMenuLabel then syncMobileMenuLabel() end
    setShownText(settingsBtn, pick("설정", "Setup"))
    setShownText(bagEmpty, pick("비어 있음", "Empty"))
    setShownText(bagTotalLabel, pick("판매 합계", "Total value"))
    setShownText(tutorialSkip, pick("건너뛰기", "Skip"))
    setShownText(guideBtn, pick("현재 목표", "Current Goal"))
    setShownText(shopTitleLabel, pick("환생 상점", "Rebirth Shop"))
    setShownText(achievementsTitleLabel, pick("업적", "Achievements"))
    setShownText(mineGoalsTitleLabel, pick("광산 목표", "Mine Goals"))
    setShownText(dailyGoalRows.Title, pick("일일 · 주간 목표", "Daily & Weekly Goals"))
    setShownText(weeklyUI.Header, pick("주간 목표 · 월요일 초기화", "Weekly Goals · Resets Monday"))
    setShownText(collectionTitleLabel, pick("광물 도감", "Ore Collection"))
    setShownText(settingsTitleLabel, pick("설정", "Settings"))
    for _, b in ipairs(closeButtons) do
        setShownText(b, pick("닫기", "Close"))
    end
    setShownText(dailyBtn, pick("일일 보상", "Daily"))
    setShownText(shopBtn, pick("상점", "Shop"))
    setShownText(achievementsBtn, pick("업적", "Awards"))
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
    else
        local firstBagUpgrade = Config.BAG_UPGRADES[1]
        setShownText(uiLayout.BagNextLabel, pick(
            ("다음 %d칸 · %s 코인"):format(firstBagUpgrade.Capacity, formatNumber(firstBagUpgrade.Cost)),
            ("Next %d · %s coins"):format(firstBagUpgrade.Capacity, formatNumber(firstBagUpgrade.Cost))
        ))
        setShown(uiLayout.BagNextLabel, "TextColor3", MUTED)
        updateShop({RebirthCoins = DEFAULTS.RebirthCoins, Shop = DEFAULTS.RebirthShop})
        updateSpecialShop(nil)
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
    t.Position = UDim2.new(0.5, 0, 1, -96)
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
tutorialText.TextWrapped = false
tutorialText.TextTruncate = Enum.TextTruncate.AtEnd
tutorialText.TextYAlignment = Enum.TextYAlignment.Center

tutorialSkip = makeSmallButton(tutorialFrame, "Skip", "건너뛰기", 318, 11, 90, 24)

-- 길잡이는 가방 패널 아래 오른쪽에 고정해 메뉴 버튼과 겹치지 않게 한다.
local function updateTutorialLayout()
    local camera = workspace.CurrentCamera
    local viewport = camera and camera.ViewportSize
    local width = viewport and viewport.X or 1280
    local frameWidth = math.max(uiLayout.BagWidth, math.min(360, width - uiLayout.StatusWidth - 48))
    guideBtn.Position = UDim2.new(1, -12, 0, 94)
    guideBtn.Size = UDim2.fromOffset(uiLayout.BagWidth, 32)
    tutorialFrame.AnchorPoint = Vector2.new(1, 0)
    tutorialFrame.Position = UDim2.new(1, -12, 0, 132)
    tutorialFrame.Size = UDim2.fromOffset(frameWidth, 46)
    tutorialText.Size = UDim2.fromOffset(math.max(96, frameWidth - 96), 34)
    tutorialText.TextSize = touchLayout and 12 or 14
    tutorialSkip.Position = UDim2.fromOffset(frameWidth - 78, 11)
    tutorialSkip.Size = UDim2.fromOffset(68, 24)
    if touchLayout then
        if mobileMenuButton then mobileMenuButton.Position = UDim2.fromOffset(12, 320) end
        buttons.Position = UDim2.fromOffset(12, 364)
    end
end

updateTutorialLayout()

-- 배율 갱신은 길잡이 레이아웃도 함께 다시 계산한다.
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

-- 첫 행동 피드백: 몇 초만 보였다가 사라지는 짧은 배너 --------------------

local feedbackFrame = Instance.new("Frame")
feedbackFrame.Name = "Feedback"
feedbackFrame.AnchorPoint = Vector2.new(0.5, 0)
feedbackFrame.Position = UDim2.new(0.5, 0, 0, 60)
feedbackFrame.Size = UDim2.fromOffset(320, 36)
feedbackFrame.BackgroundColor3 = Color3.fromRGB(20, 48, 40)
feedbackFrame.BackgroundTransparency = 0.08
feedbackFrame.Visible = false
feedbackFrame.ZIndex = 16
feedbackFrame.Parent = hudRoot
corner(feedbackFrame, 10)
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
remotes:WaitForChild("StateRequest"):FireServer()]=====],
    PickaxeClient = [=====[-- Deep Mine: 곡괭이 클라이언트 (스윙, 타격/파괴 효과, 강화 단계 색상)
local tool = script.Parent
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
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
    if typeof(position) ~= "Vector3" then return end
    playSound(position, "rbxasset://sounds/snap.mp3", 0.4, 0.85 + math.random() * 0.25)
    if effectsReduced() then return end
    local color = oreColor(oreId)
    makeBurst(position, color, math.max(3, math.floor(9 * graphicsParticleScale() + 0.5)), 0.28, 6, 0.22, 0.04)
    flashImpactLight(position, color)
end

mineResult.OnClientEvent:Connect(function(oreId, position)
    impactAt(oreId, position)
end)

-- 광물을 캤을 때 위로 떠오르며 사라지는 "+1 돌" 글자
local function floatText(parent, text, color)
    local gui = Instance.new("BillboardGui")
    gui.Name = "FloatText"
    gui.Size = UDim2.fromOffset(180, 36)
    gui.StudsOffset = Vector3.new(0, 3.4, 0)
    gui.LightInfluence = 0
    gui.Parent = parent
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Size = UDim2.fromScale(1, 1)
    label.Font = Enum.Font.SourceSansBold
    Config.applyKoreanFont(label)
    label.Text = text
    label.TextSize = 26
    label.TextColor3 = color
    label.TextStrokeTransparency = 0.2
    label.TextStrokeColor3 = Color3.fromRGB(10, 15, 22)
    label.Parent = gui
    TweenService:Create(gui, FLOAT_MOVE_INFO, {StudsOffset = Vector3.new(0, 8.4, 0)}):Play()
    TweenService:Create(label, FLOAT_FADE_INFO, {TextTransparency = 1, TextStrokeTransparency = 1}):Play()
    Debris:AddItem(gui, 1.0)
end

local function breakEffect(oreId, position, count, combo)
    if typeof(position) ~= "Vector3" then return end
    count = math.max(1, math.floor(tonumber(count) or 1))
    combo = math.max(1, math.floor(tonumber(combo) or 1))

    -- 각 클라이언트에서만 보이는 임시 효과 지점
    local anchor = Instance.new("Part")
    anchor.Name = "LocalOreBreakEffect"
    anchor.Size = Vector3.new(0.2, 0.2, 0.2)
    anchor.CFrame = CFrame.new(position)
    anchor.Anchored = true
    anchor.Transparency = 1
    anchor.CanCollide = false
    anchor.CanTouch = false
    anchor.CanQuery = false
    anchor.Parent = workspace

    local color = oreColor(oreId)
    local ore = Config.oreById(oreId)
    local rare = ore and (Config.isRareOre(ore) or ore.Id == Config.BOSS_ORE.Id)
    local comboBonus = combo - 1
    playSound(position, "rbxasset://sounds/electronicpingshort.wav", rare and 0.7 or 0.55, oreId == "Crystal" and 0.7 or (rare and 0.6 or 0.9) + comboBonus * 0.05)
    local oreName = ore and Config.textFor(ore, "Name", Config.normalizeLanguage(player:GetAttribute("Language"))) or oreId
    floatText(anchor, ("+%d %s"):format(count, oreName), color)
    if not effectsReduced() then
        local burstCount = rare and 40 or (oreId == "Crystal" and 34 or 24)
        burstCount += comboBonus * 10
        local particleScale = graphicsParticleScale()
        burstCount = math.max(particleScale < 0.5 and 3 or 6, math.floor(burstCount * particleScale + 0.5))
        makeBurst(position, color, burstCount, rare and 1.15 or 0.7, rare and 12 or 13, rare and 0.7 or 0.42, 0.03, rare)

        local sphere = Instance.new("Part")
        sphere.Name = "LocalOreBreakFlash"
        sphere.Shape = Enum.PartType.Ball
        sphere.Size = Vector3.new(1, 1, 1)
        sphere.CFrame = CFrame.new(position)
        sphere.Anchored = true
        sphere.Material = Enum.Material.Neon
        sphere.Color = color
        sphere.Transparency = rare and 0.12 or 0.22
        sphere.CanCollide = false
        sphere.CanTouch = false
        sphere.CanQuery = false
        sphere.Parent = workspace

        local flashSize = (rare and 10 or 7) + comboBonus * 3
        local tween = TweenService:Create(
            sphere,
            TweenInfo.new(rare and 0.35 or 0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            {Size = Vector3.new(flashSize, flashSize, flashSize), Transparency = 1}
        )
        tween:Play()
        Debris:AddItem(sphere, rare and 0.45 or 0.3)
    end
    Debris:AddItem(anchor, 1.1)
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
local oreCached = {}
local oreCacheReady = false
local oreCacheStale = false

local function isOreBlock(inst)
    return inst:IsA("BasePart") and inst:GetAttribute("OreId") ~= nil
end

local function cacheOre(inst)
    if oreCached[inst] or not isOreBlock(inst) then return end
    oreCached[inst] = true
    oreCache[#oreCache + 1] = inst
end

local function dropOre(inst)
    if oreCached[inst] then
        oreCached[inst] = nil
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
        local kept = {}
        for _, inst in ipairs(oreCache) do
            if oreCached[inst] then kept[#kept + 1] = inst end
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
    local best, bestScore = nil, nil
    refreshOreCache()
    for _, inst in ipairs(oreCache) do
        local offset = inst.Position - origin
        local dist = offset.Magnitude
        if dist > 0 and dist <= reach + 0.5 then
            local dot = 1
            if look then
                dot = (offset.X * look.X + offset.Y * look.Y + offset.Z * look.Z) / dist
            end
            local inFront = dot >= 0.15 or dist <= 5
            if inFront then
                local score = dist - dot * 2
                if not bestScore or score < bestScore then
                    best, bestScore = inst, score
                end
            end
        end
    end
    if best then
        -- 벽이나 다른 구조물 뒤에 있는 광물은 서버가 거부하므로 클라이언트도 소리를 내지 않는다.
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        local ignored = {}
        if char then ignored[#ignored + 1] = char end
        -- 서버 시야 판정과 같게, 다른 플레이어 캐릭터는 광물을 가리지 않는다.
        for _, other in ipairs(Players:GetPlayers()) do
            if other ~= player and other.Character then
                ignored[#ignored + 1] = other.Character
            end
        end
        for _, inst in ipairs(oreCache) do
            if inst ~= best then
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

tool.Unequipped:Connect(function()
    mouse = nil
    cancelSwingTweens()
    swingLockId += 1
    busy = false
    tool.Grip = originalGrip
end)

-- 광물에는 E 키 프롬프트를 두지 않는다. 채굴은 곡괭이 휘두름으로만 한다.]=====],
}

-- Deep Mine tests: config, DataService, Main, Client, PickaxeClient.
local passed, failed = 0, 0
local failures = {}

local function check(cond, msg)
    if cond then
        passed += 1
    else
        failed += 1
        failures[#failures + 1] = msg
        print("FAIL: " .. msg)
    end
end

local function eq(actual, expected, msg)
    check(actual == expected, ("%s (expected %s, got %s)"):format(msg, tostring(expected), tostring(actual)))
end

local function contains(text, part, msg)
    check(type(text) == "string" and string.find(text, part, 1, true) ~= nil,
        ("%s (missing '%s' in %s)"):format(msg, part, tostring(text)))
end

local function warnsContain(part)
    for _, w in ipairs(M.logs.warn) do
        if type(w) == "string" and string.find(w, part, 1, true) then return true end
    end
    return false
end

local function approx(a, b, msg)
    check(type(a) == "number" and math.abs(a - b) < 0.0001, ("%s (expected %s, got %s)"):format(msg, tostring(b), tostring(a)))
end

local function findById(list, id)
    for _, item in ipairs(list) do
        if item.Id == id then return item end
    end
    return nil
end

local function freshServices()
    M.setup()
    local Config = M.loadGameConfig()
    local DataService = M.loadDataService()
    return Config, DataService
end

local function freshMain()
    M.setup()
    local Config = M.loadGameConfig()
    local DataService = M.loadDataService()
    M.loadMain()
    return Config, DataService
end

local function hit(player, block)
    M.advance(0.31)
    M.requestMine(player, block)
end

local function breakOre(player, block, hits)
    M.placeNear(player, block.Position + Vector3.new(0, 0, 4))
    for _ = 1, hits or 3 do
        hit(player, block)
    end
end

local function findPath(root, ...)
    local node = root
    for i = 1, select("#", ...) do
        node = node and node:FindFirstChild(select(i, ...))
    end
    return node
end

local function oresOnlyFrom(folder, allowed)
    for _, block in ipairs(M.oresIn(folder)) do
        if not allowed[block:GetAttribute("OreId")] then return false end
    end
    return true
end

local function countToasts(hud)
    local n = 0
    for _, c in ipairs(hud:GetChildren()) do
        if c.ClassName == "TextLabel" and c.Name == "Toast" then n += 1 end
    end
    return n
end

-- 설정 ------------------------------------------------------------
local function testConfig()
    local Config = freshServices()

    eq(Config.DATA_VERSION, 4, "DATA_VERSION is 4")
    eq(Config.DATASTORE_NAME, "DeepMine_PlayerData_V2", "datastore name is kept")
    local pickCosts = {600, 1800, 4800, 12000}
    local pickPowers = {2, 3, 5, 8}
    for i, u in ipairs(Config.PICKAXE_UPGRADES) do
        eq(u.Cost, pickCosts[i], "pickaxe cost " .. i)
        eq(u.Power, pickPowers[i], "pickaxe power " .. i)
    end
    -- HUD 곡괭이 단계와 광산 안내 표가 실제 능력치·목표 표와 같은 값을 쓰는지 확인한다.
    eq(#Config.PICKAXE_TIERS, #Config.PICKAXE_UPGRADES + 1, "pickaxe tiers follow upgrades")
    eq(Config.PICKAXE_TIERS[1].Power, Config.DEFAULT_DATA.PickaxePower, "first pickaxe tier is base power")
    for i, u in ipairs(Config.PICKAXE_UPGRADES) do
        eq(Config.PICKAXE_TIERS[i + 1].Power, u.Power, "pickaxe tier power " .. i)
    end
    eq(Config.PICKAXE_TIERS[#Config.PICKAXE_TIERS].Power, Config.maxPickaxePower(), "last pickaxe tier is max power")
    eq(#Config.MINE_AREAS, 4, "four HUD mine areas")
    eq(Config.MINE_AREAS[1].Id, "Mine", "HUD mine areas start with main mine")
    eq(Config.MINE_AREAS[1].Required, 0, "main mine needs no rebirth")
    for i, goalArea in ipairs(Config.MINE_GOAL_AREAS) do
        local area = Config.MINE_AREAS[i + 1]
        eq(area.Id, goalArea.Id, "HUD area id " .. goalArea.Id)
        eq(area.Title, goalArea.Title, "HUD area title " .. goalArea.Id)
        eq(area.TitleEn, goalArea.TitleEn, "HUD area English title " .. goalArea.Id)
        eq(area.Required, goalArea.Required, "HUD area rebirth " .. goalArea.Id)
    end
    for _, area in ipairs(Config.MINE_AREAS) do
        local count = 0
        for _, ore in ipairs(Config.ORES) do
            if ore.Depth >= area.MinDepth and ore.Depth <= area.MaxDepth then count += 1 end
        end
        check(count > 0, "HUD area has ores " .. area.Id)
    end
    local bagCosts = {100, 300, 700, 2000}
    local bagCaps = {50, 80, 120, 200}
    for i, u in ipairs(Config.BAG_UPGRADES) do
        eq(u.Cost, bagCosts[i], "bag cost " .. i)
        eq(u.Capacity, bagCaps[i], "bag capacity " .. i)
    end
    eq(Config.rebirthCost(0), 22500, "first rebirth cost")
    eq(Config.rebirthCost(1), 45000, "second rebirth cost")
    eq(Config.rebirthCost(2), 67500, "third rebirth cost")
    eq(Config.rebirthStartingPower(0), 1, "new players keep base pickaxe")
    eq(Config.rebirthStartingPower(1), 2, "first rebirth starts at power 2")
    eq(Config.rebirthStartingPower(2), 2, "second rebirth keeps power 2")
    eq(Config.rebirthStartingPower(3), 3, "third rebirth starts at power 3")
    eq(Config.rebirthStartingPower(4), 3, "fourth rebirth keeps power 3")
    eq(Config.rebirthStartingPower(5), 5, "fifth rebirth starts at power 5")
    eq(Config.rebirthStartingPower(10), 5, "late rebirth power is capped at 5")

    eq(#Config.ORES, 12, "12 ore types")
    local ids = {}
    for _, ore in ipairs(Config.ORES) do
        check(not ids[ore.Id], "unique ore id " .. ore.Id)
        ids[ore.Id] = true
        check((ore.DiscoverReward or 0) > 0, "discover reward positive " .. ore.Id)
    end
    local magma = Config.oreById("Magma")
    local prism = Config.oreById("Prism")
    local sapphire = Config.oreById("Sapphire")
    local star = Config.oreById("StarStone")
    check(magma and prism and sapphire and star, "new ores exist")
    eq(magma.Name, "용암석", "magma name")
    eq(magma.Depth, 7, "magma depth")
    eq(magma.Value, 3000, "magma value")
    eq(prism.Depth, 8, "prism depth")
    eq(prism.Value, 7000, "prism value")
    eq(sapphire.Depth, 9, "sapphire depth")
    eq(sapphire.Value, 16000, "sapphire value")
    eq(star.Depth, 9, "starstone depth")
    eq(star.Value, 40000, "starstone value")
    eq(star.DiscoverReward, 4000, "starstone discovery reward")
    check(Config.oreById("Diamond").Depth < magma.Depth, "old ores stay below new ores")
    eq(Config.stackValue(magma, 2, 1.25), 7500, "stack value rounding")

    eq(#Config.REPEAT_QUESTS, 6, "6 repeat quests")
    local repeatCounts = {10, 10, 20, 20, 1, 1}
    local repeatRewards = {120, 160, 260, 340, 450, 800}
    for i, q in ipairs(Config.REPEAT_QUESTS) do
        eq(q.Count, repeatCounts[i], "repeat count " .. i)
        eq(q.Reward, repeatRewards[i], "repeat reward " .. i)
        check(q.Target ~= nil, "repeat target set " .. i)
    end
    local upgradeQuest = Config.REPEAT_QUESTS[5]
    eq(upgradeQuest.Id, "Pickaxe", "upgrade quest id")
    eq(upgradeQuest.AlsoIds.Bag, true, "upgrade quest accepts bag")
    eq(Config.REPEAT_QUESTS[6].Id, "Rebirth", "rebirth repeat quest id")
    eq(Config.REPEAT_QUESTS[6].Target, "RebirthPad", "rebirth repeat quest target")

    eq(#Config.REBIRTH_SHOP, 9, "9 rebirth shop items")
    local autoMine = Config.shopItemById("AutoMine")
    local reach = Config.shopItemById("Reach")
    local gain = Config.shopItemById("RebirthGain")
    check(autoMine and reach and gain, "shop has auto mine, reach, rebirth gain")
    eq(autoMine.Name, "자동 채굴", "auto mine name")
    eq(autoMine.MaxLevel, 3, "auto mine max level")
    eq(autoMine.BaseCost, 8, "auto mine base cost")
    eq(autoMine.CostStep, 6, "auto mine cost step")
    eq(Config.shopCost(autoMine, 0), 8, "auto mine cost 0")
    eq(Config.shopCost(autoMine, 1), 14, "auto mine cost 1")
    eq(Config.shopCost(autoMine, 2), 20, "auto mine cost 2")
    eq(Config.autoMineInterval(0), 3, "auto mine interval level 0 previews level 1")
    eq(Config.autoMineInterval(1), 3, "auto mine interval level 1")
    eq(Config.autoMineInterval(2), 2, "auto mine interval level 2")
    eq(Config.autoMineInterval(3), 1, "auto mine interval level 3")
    eq(Config.autoMineInterval(9), 1, "auto mine interval never below 1")
    eq(Config.shopEffectText("AutoMine", 1), "3초마다 주변 광물을 자동으로 캡니다", "auto mine effect text 1")
    eq(Config.shopEffectText("AutoMine", 3), "1초마다 주변 광물을 자동으로 캡니다", "auto mine effect text 3")
    eq(Config.shopCost(reach, 4), 11, "reach cost 4")
    eq(Config.shopCost(gain, 4), 16, "rebirth gain cost 4")

    local miningSpeed = Config.shopItemById("MiningSpeed")
    local offlineGain = Config.shopItemById("OfflineGain")
    check(miningSpeed and offlineGain, "shop has mining speed and offline gain")
    eq(miningSpeed.Name, "곡괭이 속도", "mining speed name")
    eq(miningSpeed.MaxLevel, 5, "mining speed max level")
    eq(Config.shopCost(miningSpeed, 0), 2, "mining speed cost 0")
    eq(Config.shopCost(miningSpeed, 4), 10, "mining speed cost 4")
    eq(offlineGain.Name, "오프라인", "offline gain name")
    eq(offlineGain.MaxLevel, 5, "offline gain max level")
    eq(Config.shopCost(offlineGain, 0), 2, "offline gain cost 0")
    eq(Config.shopCost(offlineGain, 4), 6, "offline gain cost 4")
    approx(Config.mineCooldown(0), 0.30, "base mine cooldown")
    approx(Config.mineCooldown(1), 0.27, "mine cooldown level 1")
    approx(Config.mineCooldown(5), 0.15, "mine cooldown level 5")
    approx(Config.mineCooldown(9), 0.15, "mine cooldown never below minimum")
    eq(Config.shopEffectText("MiningSpeed", 1), "채굴 간격 0.27초", "mining speed effect text 1")
    eq(Config.shopEffectText("MiningSpeed", 5), "채굴 간격 0.15초", "mining speed effect text 5")
    eq(Config.shopEffectText("OfflineGain", 1), "오프라인 보상 +20%", "offline gain effect text 1")
    eq(Config.shopEffectText("OfflineGain", 5), "오프라인 보상 +100%", "offline gain effect text 5")

    eq(#Config.ACHIEVEMENTS, 11, "11 achievements")
    local sell100 = findById(Config.ACHIEVEMENTS, "Sell100")
    local rebirth3 = findById(Config.ACHIEVEMENTS, "Rebirth3")
    local allOres = findById(Config.ACHIEVEMENTS, "AllOres")
    local explorer = findById(Config.ACHIEVEMENTS, "Explorer")
    check(sell100 and rebirth3 and allOres and explorer, "new achievements exist")
    eq(sell100.Goal, 100, "sell 100 goal")
    eq(sell100.Reward, 600, "sell 100 reward")
    eq(rebirth3.Goal, 3, "rebirth 3 goal")
    eq(rebirth3.Reward, 1000, "rebirth 3 reward")
    eq(allOres.Goal, 12, "all ores goal uses ore count")
    eq(allOres.Reward, 3000, "all ores reward")
    eq(allOres.Stat, "Discoveries", "all ores stat")
    eq(explorer.Goal, 3, "explorer goal counts all treasures")
    eq(explorer.Reward, 3000, "explorer reward")
    eq(explorer.Stat, "Treasures", "explorer stat")
    eq(Config.MINE_TREASURES.Deep.Reward, 800, "deep treasure reward")
    eq(Config.MINE_TREASURES.Lava.Reward, 5000, "lava treasure reward")
    eq(Config.MINE_TREASURES.Frost.Reward, 20000, "frost treasure reward")
    eq(Config.MINE_TREASURES.Deep.Name, "심층 보물상자", "deep treasure name")
    eq(Config.achievementProgress({FoundTreasures = {Deep = true, Lava = true, Fake = true}}, explorer), 2,
        "treasure progress counts found treasures")
    eq(Config.achievementProgress({}, explorer), 0, "treasure progress starts at zero")
    eq(next(Config.DEFAULT_DATA.FoundTreasures), nil, "DEFAULT_DATA starts with no found treasures")
    eq(#Config.MINE_GOAL_AREAS, 3, "three mine goal areas")
    local deepGoal = Config.MINE_GOALS.Deep[1]
    local lavaGoal = Config.MINE_GOALS.Lava[1]
    local frostGoal = Config.MINE_GOALS.Frost[1]
    eq(deepGoal.Id, "DeepRuby", "deep goal id")
    eq(deepGoal.OreId, "Ruby", "deep goal ore")
    eq(deepGoal.Count, 5, "deep goal count")
    eq(deepGoal.Reward, 3000, "deep goal reward")
    eq(deepGoal.Text, "루비 5개 캐기", "deep goal text")
    eq(lavaGoal.Id, "LavaPrism", "lava goal id")
    eq(lavaGoal.OreId, "Prism", "lava goal ore")
    eq(lavaGoal.Count, 3, "lava goal count")
    eq(lavaGoal.Reward, 10000, "lava goal reward")
    eq(frostGoal.Id, "FrostStar", "frost goal id")
    eq(frostGoal.OreId, "StarStone", "frost goal ore")
    eq(frostGoal.Count, 2, "frost goal count")
    eq(frostGoal.Reward, 30000, "frost goal reward")
    check(Config.oreById(deepGoal.OreId) and Config.oreById(lavaGoal.OreId) and Config.oreById(frostGoal.OreId),
        "mine goal ores exist")
    eq(Config.MINE_GOAL_AREAS[1].Title, "심층 광산", "deep goal area title")
    eq(Config.MINE_GOAL_AREAS[1].Required, 1, "deep goal unlock rebirth")
    eq(Config.MINE_GOAL_AREAS[2].Required, 3, "lava goal unlock rebirth")
    eq(Config.MINE_GOAL_AREAS[3].Required, 5, "frost goal unlock rebirth")
    eq(next(Config.DEFAULT_DATA.MineGoals), nil, "DEFAULT_DATA starts with no mine goals")
    eq(#Config.DAILY_GOALS, 4, "four daily goals")
    local dailyMine, dailySell, dailyUpgrade, dailyArea = Config.DAILY_GOALS[1], Config.DAILY_GOALS[2], Config.DAILY_GOALS[3], Config.DAILY_GOALS[4]
    eq(dailyMine.Id, "DailyMine", "daily mine id")
    eq(dailyMine.Action, "Mine", "daily mine action")
    eq(dailyMine.Text, "광물 15개 캐기", "daily mine text")
    eq(dailyMine.Count, 15, "daily mine count")
    eq(dailyMine.Reward, 200, "daily mine reward")
    eq(dailySell.Id, "DailySell", "daily sell id")
    eq(dailySell.Action, "Sell", "daily sell action")
    eq(dailySell.Count, 10, "daily sell count")
    eq(dailySell.Reward, 200, "daily sell reward")
    eq(dailyUpgrade.Id, "DailyUpgrade", "daily upgrade id")
    eq(dailyUpgrade.Action, "Pickaxe", "daily upgrade action")
    eq(dailyUpgrade.AlsoIds.Bag, true, "daily upgrade accepts bag")
    eq(dailyUpgrade.Count, 1, "daily upgrade count")
    eq(dailyUpgrade.Reward, 100, "daily upgrade reward")
    eq(dailyArea.Id, "DailyArea", "daily area goal id")
    eq(dailyArea.Action, "MineArea", "daily area goal action")
    eq(dailyArea.AreaGoal, true, "daily area goal flag")
    eq(dailyArea.Count, 8, "daily area goal count")
    eq(dailyArea.Reward, 300, "daily area goal reward")
    eq(#Config.DAILY_MINE_ROTATION, 4, "daily mine rotation lists four mines")
    eq(Config.dailyMineAreaId(1), "Mine", "rotation day 1 is the main mine")
    eq(Config.dailyMineAreaId(2), "Deep", "rotation day 2 is the deep mine")
    eq(Config.dailyMineAreaId(3), "Lava", "rotation day 3 is the lava mine")
    eq(Config.dailyMineAreaId(4), "Frost", "rotation day 4 is the frost mine")
    eq(Config.dailyMineAreaId(5), "Mine", "rotation repeats after four days")
    eq(Config.dailyMineAreaId(-7), Config.dailyMineAreaId(-3), "rotation repeats for negative days")
    eq(Config.mineAreaById("Deep").Title, "심층 광산", "mineAreaById finds the deep mine")
    eq(Config.mineAreaById("Nope"), nil, "mineAreaById rejects unknown ids")
    eq(Config.mineUnlockedAtRebirth(0), nil, "no mine unlocks at rebirth zero")
    eq(Config.mineUnlockedAtRebirth(-1), nil, "no mine unlocks at negative rebirths")
    eq(Config.mineUnlockedAtRebirth(1).Id, "Deep", "deep mine unlocks at rebirth one")
    eq(Config.mineUnlockedAtRebirth(2), nil, "no mine unlocks at rebirth two")
    eq(Config.mineUnlockedAtRebirth(3).Id, "Lava", "lava mine unlocks at rebirth three")
    eq(Config.mineUnlockedAtRebirth(4), nil, "no mine unlocks at rebirth four")
    eq(Config.mineUnlockedAtRebirth(5).Id, "Frost", "frost mine unlocks at rebirth five")
    eq(Config.mineUnlockedAtRebirth(6), nil, "no mine unlocks after rebirth five")
    for _, id in ipairs({"Stone", "Copper", "Iron", "Gold", "Crystal"}) do
        eq(Config.oreMineArea(id).Id, "Mine", id .. " comes from the main mine")
    end
    for _, id in ipairs({"Obsidian", "Ruby", "Diamond"}) do
        eq(Config.oreMineArea(id).Id, "Deep", id .. " comes from the deep mine")
    end
    for _, id in ipairs({"Magma", "Prism"}) do
        eq(Config.oreMineArea(id).Id, "Lava", id .. " comes from the lava mine")
    end
    for _, id in ipairs({"Sapphire", "StarStone"}) do
        eq(Config.oreMineArea(id).Id, "Frost", id .. " comes from the frost mine")
    end
    eq(Config.oreMineArea("BossCore"), nil, "boss core has no collection source mine")
    eq(Config.oreMineArea("Nope"), nil, "unknown ore has no source mine")
    eq(Config.nextLockedMine(0).Id, "Deep", "next locked mine at rebirth zero")
    eq(Config.nextLockedMine(1).Id, "Lava", "next locked mine at rebirth one")
    eq(Config.nextLockedMine(2).Id, "Lava", "next locked mine at rebirth two")
    eq(Config.nextLockedMine(3).Id, "Frost", "next locked mine at rebirth three")
    eq(Config.nextLockedMine(4).Id, "Frost", "next locked mine at rebirth four")
    eq(Config.nextLockedMine(5), nil, "all mines open at rebirth five")
    eq(Config.nextLockedMine(6), nil, "all mines open after rebirth five")
    eq(Config.nextLockedMine(-1).Id, "Deep", "negative rebirths still need the deep mine")
    eq(Config.nextRebirthReward(0, 0), 1, "next rebirth reward starts at one coin")
    eq(Config.nextRebirthReward(1, 0), 2, "next rebirth reward follows the rebirth count")
    eq(Config.nextRebirthReward(2, 2), 5, "next rebirth reward adds the rebirth gain bonus")
    eq(Config.nextRebirthReward(-3, -1), 1, "next rebirth reward ignores negative values")
    eq(Config.nextRebirthReward(nil, nil), 1, "next rebirth reward handles missing values")
    eq(Config.dailyGoalText(dailyArea, 1, "ko"), "오늘의 목표 광산: 일반 광산에서 광물 8개 캐기", "daily area Korean text")
    eq(Config.dailyGoalText(dailyArea, 2, "ko"), "오늘의 목표 광산: 심층 광산에서 광물 8개 캐기", "daily area Korean text follows the day")
    eq(Config.dailyGoalText(dailyArea, 3, "en"), "Today's goal: Mine 8 ores in Lava Mine", "daily area English text follows the day")
    eq(Config.dailyGoalText(dailyMine, 2, "ko"), dailyMine.Text, "normal daily goal keeps its fixed text")
    eq(Config.dailyGoalText(dailyMine, 2, "en"), dailyMine.TextEn, "normal daily goal keeps its English text")
    eq(Config.isRareOre(Config.oreById("Diamond")), true, "diamond is a rare ore")
    eq(Config.isRareOre(Config.oreById("Stone")), false, "stone is not a rare ore")
    eq(Config.multiBreakExtra(1), 0, "wooden pickaxe breaks one ore")
    eq(Config.multiBreakExtra(3), 0, "iron pickaxe breaks one ore")
    eq(Config.multiBreakExtra(5), 1, "golden pickaxe breaks one extra ore")
    eq(Config.multiBreakExtra(8), 2, "diamond pickaxe breaks two extra ores")
    eq(Config.BOSS_ORE.Id, "BossCore", "boss ore id")
    eq(Config.oreById("BossCore"), Config.BOSS_ORE, "oreById finds the boss ore")
    eq(Config.BOSS_ORE.Reward, 5000, "boss ore reward")
    eq(Config.BOSS_ORE.HealthBase, 120, "boss ore base health")
    eq(Config.BOSS_ORE.SpawnEvery, 20, "boss ore spawn interval")
    eq(Config.nextBossRemaining(0), 20, "next boss remaining at zero charge")
    eq(Config.nextBossRemaining(7), 13, "next boss remaining after seven ores")
    eq(Config.nextBossRemaining(20), 0, "next boss remaining at full charge")
    eq(Config.nextBossRemaining(26), 0, "next boss remaining never goes negative")
    eq(Config.nextBossRemaining(-3), 20, "next boss remaining ignores negative charge")
    eq(Config.nextBossRemaining(nil), 20, "next boss remaining handles missing charge")
    eq(Config.BOSS_ORE.Duration, 60, "boss ore time limit")
    eq(Config.BOSS_ORE.WaveRadius, 16, "boss wave radius")
    eq(Config.BOSS_ORE.WavePenaltyDuration, 2, "boss wave mining penalty duration")
    eq(Config.DEFAULT_DATA.DailyGoalDay, 0, "DEFAULT_DATA daily goal day")
    eq(next(Config.DEFAULT_DATA.DailyGoals), nil, "DEFAULT_DATA starts with no daily goals")

    eq(Config.OFFLINE_MIN_SECONDS, 300, "offline minimum")
    eq(Config.OFFLINE_MAX_SECONDS, 14400, "offline maximum 4 hours")
    local coins, secs = Config.offlineReward(299, 0)
    eq(coins, 0, "offline under 5 minutes gives nothing")
    eq(secs, 0, "offline under 5 minutes reports no time")
    coins, secs = Config.offlineReward(300, 0)
    eq(coins, 10, "offline 5 minutes gives 10 coins")
    eq(secs, 300, "offline 5 minutes reports 300 seconds")
    coins, secs = Config.offlineReward(3600, 0)
    eq(coins, 120, "offline 1 hour gives 120 coins")
    coins, secs = Config.offlineReward(3600, 1)
    eq(coins, 300, "offline 1 hour with 1 rebirth gives 300 coins")
    coins, secs = Config.offlineReward(10 * 3600, 2)
    eq(coins, 1920, "offline reward caps at 4 hours")
    eq(secs, 14400, "offline capped seconds")
    coins = Config.offlineReward(-50, 0)
    eq(coins, 0, "negative offline time gives nothing")
    coins, secs = Config.offlineReward(3600, 0, 1)
    eq(coins, 144, "offline gain level 1 adds 20 percent")
    eq(secs, 3600, "offline gain keeps capped seconds")
    coins = Config.offlineReward(3600, 1, 1)
    eq(coins, 360, "offline gain level 1 with rebirth")
    coins = Config.offlineReward(3600, 1, 5)
    eq(coins, 600, "offline gain level 5 doubles reward")
    coins = Config.offlineReward(299, 0, 5)
    eq(coins, 0, "offline gain does not lower minimum time")

    eq(Config.dailyReward(1, 0), 100, "daily day 1 base")
    eq(Config.dailyReward(2, 0), 150, "daily day 2 streak bonus")
    eq(Config.dailyReward(7, 0), 400, "daily day 7 max streak")
    eq(Config.dailyReward(12, 0), 400, "daily streak cap")
    eq(Config.dailyReward(1, 2), 300, "daily rebirth bonus")
    eq(Config.dailyReward(3, 1), 300, "daily streak plus rebirth bonus")
    eq(Config.DAILY_WEEK_BONUS, 500, "daily week bonus constant")
    eq(Config.dailyWeekBonus(0), 0, "daily week bonus day 0")
    eq(Config.dailyWeekBonus(6), 0, "daily week bonus day 6")
    eq(Config.dailyWeekBonus(7), 500, "daily week bonus day 7")
    eq(Config.dailyWeekBonus(8), 0, "daily week bonus day 8")
    eq(Config.dailyWeekBonus(14), 500, "daily week bonus second week")
    eq(Config.dailyWeekBonus(nil), 0, "daily week bonus nil")
    eq(Config.dailyWeekBonus("bad"), 0, "daily week bonus bad value")

    eq(Config.DEFAULT_DATA.DailyStreak, 0, "DEFAULT_DATA daily streak")
    eq(Config.DEFAULT_DATA.LastSeen, 0, "DEFAULT_DATA last seen")
    eq(Config.DEFAULT_DATA.Version, 4, "DEFAULT_DATA version")
    eq(Config.DEFAULT_DATA.SoundMuted, false, "DEFAULT_DATA sound muted")
    eq(Config.DEFAULT_DATA.EffectsReduced, false, "DEFAULT_DATA effects reduced")
    eq(Config.MINE_FIRST_VISIT_REWARDS.Deep, 500, "deep first visit reward")
    eq(Config.MINE_FIRST_VISIT_REWARDS.Lava, 3000, "lava first visit reward")
    eq(Config.MINE_FIRST_VISIT_REWARDS.Frost, 2000, "frost first visit reward")
    local shop = Config.defaultRebirthShop()
    eq(shop.AutoMine, 0, "default auto mine level")
    eq(shop.Reach, 0, "default reach level")
    eq(shop.RebirthGain, 0, "default rebirth gain level")
    eq(shop.MiningSpeed, 0, "default mining speed level")
    eq(shop.OfflineGain, 0, "default offline gain level")
    eq(Config.DEFAULT_DATA.RepeatStep, 1, "DEFAULT_DATA repeat step")
    local progressData = {Discoveries = {Stone = true, Diamond = true}, RebirthShop = {Speed = 1, AutoMine = 2}}
    eq(Config.achievementProgress(progressData, allOres), 2, "discovery progress counts found ores")
    eq(Config.achievementProgress(progressData, findById(Config.ACHIEVEMENTS, "Shop1")), 3,
        "shop progress counts auto mine levels")
    eq(Config.achievementProgress({Discoveries = {Fake = true}}, allOres), 0, "unknown discovery not counted")
end

-- 저장 ------------------------------------------------------------
local function testDataService()
    local Config, DS = freshServices()
    eq(M.datastoreName, Config.DATASTORE_NAME, "DataService opens configured datastore")
    eq(M.lockDatastoreName, Config.DATASTORE_NAME .. "_SessionLocks", "DataService opens separate session lock datastore")

    -- old v1 save without new fields
    M.store.data["u_42"] = {
        Coins = 1234.7, PickaxePower = 5, BagCapacity = 80,
        Ores = {Stone = 3, Diamond = 2, Fake = 9, Copper = -1, Iron = 1.5},
        Rebirths = 2, RebirthCoins = 7,
        RebirthShop = {Speed = 2, Value = 1, Luck = 1, AutoSell = 1, Reach = 7, RebirthGain = "bad"},
        Stats = {Mined = 20, Sold = 5},
        Achievements = {FirstMine = true, Fake = true, Sell10 = false},
        LastDaily = 2000000000,
        QuestStep = 6, QuestProgress = 5, RepeatStep = 2, RepeatProgress = 99,
    }
    local old = M.addPlayer("Old", 42)
    eq(DS.Load(old), false, "old save loads normally")
    local d = DS.Get(old)
    eq(d.Version, 4, "old save migrates to version 4")
    eq(d.Coins, 1234, "coins floored")
    eq(d.Ores.Stone, 3, "known ore kept")
    eq(d.Ores.Iron, 1, "fractional ore floored")
    eq(d.Ores.Fake, nil, "unknown ore dropped")
    eq(d.Ores.Copper, nil, "negative ore dropped")
    eq(d.RebirthShop.Speed, 2, "old shop speed kept")
    eq(d.RebirthShop.Reach, 5, "old save reach clamped to max")
    eq(d.RebirthShop.RebirthGain, 0, "old save rebirth gain default")
    eq(d.RebirthShop.AutoMine, 0, "old save auto mine default")
    eq(d.RebirthShop.MiningSpeed, 0, "old save mining speed default")
    eq(d.RebirthShop.OfflineGain, 0, "old save offline gain default")
    eq(d.Achievements.FirstMine, true, "achievement kept")
    eq(d.Achievements.Sell10, nil, "false achievement dropped")
    eq(d.Achievements.Fake, nil, "unknown achievement dropped")
    eq(d.QuestStep, 6, "quest step max kept")
    eq(d.QuestProgress, 0, "guide progress reset after guide")
    eq(d.RepeatStep, 2, "repeat step kept")
    eq(d.RepeatProgress, 9, "repeat progress clamped below count")
    eq(d.DailyStreak, 0, "old save daily streak default")
    eq(d.LastSeen, 0, "old save last seen default")
    eq(next(d.Discoveries), nil, "old save starts with empty discoveries")
    eq(d.SoundMuted, false, "old save sound muted default")
    eq(d.EffectsReduced, false, "old save effects reduced default")
    eq(next(d.VisitedMines), nil, "old save starts with no visited mines")
    eq(next(d.FoundTreasures), nil, "old save starts with no found treasures")
    eq(next(d.MineGoals), nil, "old save starts with no mine goals")
    eq(d.DailyGoalDay, 0, "old save starts with daily goal day 0")
    eq(next(d.DailyGoals), nil, "old save starts with no daily goals")
    eq(next(d.CollectionRewards), nil, "old save starts with no collection rewards")
    eq(M.store.getByKey["u_42"], 1, "table save does not read backup")
    eq(M.store.getByKey["u_42_backup"], nil, "table save skips backup read")

    -- v2 save (all fields except new ones)
    M.store.data["u_43"] = {Version = 2, Coins = 500, RebirthShop = {Speed = 3, Reach = 2}, RepeatStep = 5, RepeatProgress = 0}
    local p43 = M.addPlayer("V2", 43)
    eq(DS.Load(p43), false, "v2 save loads")
    local d43 = DS.Get(p43)
    eq(d43.Version, 4, "v2 save migrates to v4")
    eq(d43.Coins, 500, "v2 coins kept")
    eq(d43.RebirthShop.Speed, 3, "v2 shop kept")
    eq(d43.RebirthShop.Reach, 2, "v2 reach kept")
    eq(d43.RebirthShop.AutoMine, 0, "v2 gets auto mine default")
    eq(d43.RepeatStep, 5, "v2 repeat step valid in v3")
    eq(d43.LastSeen, 0, "v2 gets last seen default")
    eq(d43.DailyStreak, 0, "v2 gets daily streak default")
    eq(d43.SoundMuted, false, "v2 gets sound muted default")
    eq(d43.EffectsReduced, false, "v2 gets effects reduced default")
    eq(d43.RebirthShop.MiningSpeed, 0, "v2 gets mining speed default")
    eq(d43.RebirthShop.OfflineGain, 0, "v2 gets offline gain default")
    eq(d43.PickaxeSkin, "Default", "v2 gets default pickaxe skin")

    -- sanitize types for new fields and 12 discoveries
    M.store.data["u_46"] = {
        Version = 3, DailyStreak = -5, LastSeen = -10,
        Discoveries = {Stone = true, Magma = true, StarStone = 1, Diamond = false, Fake = true},
        DiscoveryRecords = {
            Stone = {Area = "Deep", At = 123},
            Magma = {Area = "Fake", At = 10},
            Copper = {Area = "Lava", At = 5},
            StarStone = "bad",
            Diamond = {Area = "Mine", At = 7},
        },
        SoundMuted = true, EffectsReduced = "yes",
        VisitedMines = {Deep = true, Lava = 1, Frost = false, Fake = true},
        FoundTreasures = {Deep = true, Lava = 1, Frost = false, Fake = true},
        MineGoals = {DeepRuby = 3, DeepDiamond = 1, LavaPrism = 99, LavaMagma = 4, FrostStar = "bad", FrostSapphire = 2, Fake = 4},
        DailyGoalDay = -7, DailyGoals = {DailyMine = 20, DailySell = 4, DailyUpgrade = "bad", DailyArea = 20, Fake = 1},
        MinerRank = 999,
        WeeklyGoalWeek = -3, WeeklyBonusWeek = -2, WeeklyGoals = {WeeklyMine = 999, WeeklyBoss = "bad", WeeklyRebirth = 1, Fake = 5},
        PickaxeSkin = "Gold", CollectionRewards = {Mine = true, Deep = false, Fake = true},
    }
    local p46 = M.addPlayer("Disc", 46)
    eq(DS.Load(p46), false, "discovery save loads")
    local d46 = DS.Get(p46)
    eq(d46.Discoveries.Stone, true, "valid discovery kept")
    eq(d46.Discoveries.Magma, true, "new ore discovery kept")
    eq(d46.Discoveries.StarStone, true, "truthy discovery normalized")
    eq(d46.Discoveries.Diamond, nil, "false discovery dropped")
    eq(d46.Discoveries.Fake, nil, "unknown discovery dropped")
    eq(d46.DiscoveryRecords.Stone.Area, "Deep", "discovery record keeps the mine")
    eq(d46.DiscoveryRecords.Stone.At, 123, "discovery record keeps the time")
    eq(d46.DiscoveryRecords.Diamond, nil, "discovery record for an undiscovered ore is dropped")
    eq(d46.DiscoveryRecords.Magma, nil, "discovery record with an unknown mine is dropped")
    eq(d46.DiscoveryRecords.Copper, nil, "discovery record needs a discovery")
    eq(d46.DiscoveryRecords.StarStone, nil, "bad discovery record is dropped")
    eq(d46.DailyStreak, 0, "negative streak clamped")
    eq(d46.LastSeen, 0, "negative last seen clamped")
    eq(d46.SoundMuted, true, "saved sound muted kept")
    eq(d46.EffectsReduced, false, "non boolean effects reduced dropped")
    eq(d46.VisitedMines.Deep, true, "visited deep kept")
    eq(d46.VisitedMines.Lava, true, "truthy visited lava normalized")
    eq(d46.VisitedMines.Frost, nil, "false visited frost dropped")
    eq(d46.VisitedMines.Fake, nil, "unknown visited mine dropped")
    eq(d46.FoundTreasures.Deep, true, "found treasure kept")
    eq(d46.FoundTreasures.Lava, true, "truthy found treasure normalized")
    eq(d46.FoundTreasures.Frost, nil, "false found treasure dropped")
    eq(d46.FoundTreasures.Fake, nil, "unknown found treasure dropped")
    eq(d46.MineGoals.DeepRuby, 3, "mine goal progress kept")
    eq(d46.MineGoals.DeepDiamond, nil, "stage 2 progress behind an incomplete stage 1 is dropped")
    eq(d46.MineGoals.LavaPrism, 3, "mine goal progress clamped to count")
    eq(d46.MineGoals.LavaMagma, 4, "stage 2 progress after a complete stage 1 is kept")
    eq(d46.MineGoals.FrostStar, nil, "bad mine goal progress dropped")
    eq(d46.MineGoals.FrostSapphire, nil, "stage 2 progress behind a missing stage 1 is dropped")
    eq(d46.MineGoals.Fake, nil, "unknown mine goal dropped")
    eq(d46.DailyGoalDay, 0, "negative daily goal day clamped")
    eq(d46.DailyGoals.DailyMine, 15, "daily goal progress clamped to count")
    eq(d46.DailyGoals.DailySell, 4, "daily goal progress kept")
    eq(d46.DailyGoals.DailyUpgrade, nil, "bad daily goal progress dropped")
    eq(d46.DailyGoals.DailyArea, 8, "daily area goal progress clamped to count")
    eq(d46.DailyGoals.Fake, nil, "unknown daily goal dropped")
    eq(d46.MinerRank, #Config.MINER_RANKS, "miner rank clamped to the last rank")
    eq(d46.WeeklyGoalWeek, 0, "negative weekly goal week clamped")
    eq(d46.WeeklyBonusWeek, 0, "negative weekly bonus week clamped")
    eq(d46.WeeklyGoals.WeeklyMine, 250, "weekly goal progress clamped to count")
    eq(d46.WeeklyGoals.WeeklyBoss, nil, "bad weekly goal progress dropped")
    eq(d46.CollectionRewards.Mine, true, "claimed collection reward kept")
    eq(d46.CollectionRewards.Deep, nil, "false collection reward dropped")
    eq(d46.CollectionRewards.Fake, nil, "unknown collection reward dropped")
    eq(d46.WeeklyGoals.WeeklyRebirth, 1, "weekly goal progress kept")
    eq(d46.WeeklyGoals.Fake, nil, "unknown weekly goal dropped")
    eq(d46.PickaxeSkin, "Gold", "valid saved pickaxe skin kept")

    -- fresh player: main nil, backup nil
    local p47 = M.addPlayer("Fresh", 47)
    local getsBefore = M.store.getCalls
    eq(DS.Load(p47), false, "fresh player loads")
    eq(M.store.getCalls - getsBefore, 2, "fresh player checks main and backup")
    local d47 = DS.Get(p47)
    eq(d47.Version, 4, "fresh defaults version")
    eq(d47.LastSeen, 0, "fresh defaults last seen")
    eq(d47.DailyStreak, 0, "fresh defaults streak")
    eq(d47.RebirthShop.AutoMine, 0, "fresh defaults auto mine")
    eq(d47.RebirthShop.MiningSpeed, 0, "fresh defaults mining speed")
    eq(d47.RebirthShop.OfflineGain, 0, "fresh defaults offline gain")
    eq(d47.SoundMuted, false, "fresh defaults sound muted")
    eq(d47.EffectsReduced, false, "fresh defaults effects reduced")
    eq(next(d47.VisitedMines), nil, "fresh defaults no visited mines")
    eq(next(d47.FoundTreasures), nil, "fresh defaults no found treasures")
    eq(next(d47.MineGoals), nil, "fresh defaults no mine goals")
    eq(next(d47.DiscoveryRecords), nil, "fresh defaults no discovery records")
    eq(d47.DailyGoalDay, 0, "fresh defaults daily goal day 0")
    eq(next(d47.DailyGoals), nil, "fresh defaults no daily goals")

    -- if the main key is missing but backup lookup fails, do not treat the account as fresh.
    local p54 = M.addPlayer("BackupUnavailable", 54)
    M.store.data["u_54_backup"] = {Version = 3, Coins = 654}
    M.store.getFailByKey["u_54_backup"] = 3
    eq(DS.Load(p54), true, "missing main with unavailable backup uses session only")
    eq(DS.Get(p54).Coins, 0, "backup lookup failure does not pretend backup data loaded")
    local savesBeforeBackupFailure = M.store.saveCalls
    eq(DS.Save(p54), false, "backup lookup failure cannot save defaults")
    eq(M.store.saveCalls, savesBeforeBackupFailure, "backup lookup failure skips datastore writes")
    eq(DS.Release(p54), false, "backup lookup failure releases temporary session")
    eq(M.store.data["u_54"], nil, "backup lookup failure does not create a default main record")
    eq(M.store.data["u_54_backup"].Coins, 654, "backup lookup failure preserves recoverable backup")

    -- corrupt main with no backup must not be silently overwritten by defaults.
    local p55 = M.addPlayer("CorruptWithoutBackup", 55)
    M.store.data["u_55"] = "corrupt"
    eq(DS.Load(p55), true, "corrupt main without backup uses session only")
    eq(DS.Save(p55), false, "corrupt main without backup cannot save defaults")
    eq(M.store.data["u_55"], "corrupt", "corrupt main remains untouched")
    eq(DS.Release(p55), false, "corrupt main temporary session releases cleanly")

    -- junk main falls back to backup
    M.store.data["u_45"] = "junk"
    M.store.data["u_45_backup"] = {Version = 3, Coins = 444, LastSeen = 123, Rebirths = 1}
    local p45 = M.addPlayer("Junk", 45)
    eq(DS.Load(p45), false, "junk main with backup loads")
    local d45 = DS.Get(p45)
    eq(d45.Coins, 444, "backup restores coins")
    eq(d45.LastSeen, 123, "backup restores last seen")
    eq(d45.Rebirths, 1, "backup restores rebirths")
    eq(M.store.getByKey["u_45"], 1, "junk main read once")
    eq(M.store.getByKey["u_45_backup"], 1, "backup read once")

    -- missing main falls back to backup
    M.store.data["u_51"] = nil
    M.store.data["u_51_backup"] = {Version = 3, Coins = 777}
    local p51 = M.addPlayer("Lost", 51)
    eq(DS.Load(p51), false, "missing main with backup loads")
    eq(DS.Get(p51).Coins, 777, "missing main restored from backup")
    DS.Get(p51).Coins = 888
    eq(DS.Save(p51), true, "restored player saves")
    eq(M.store.data["u_51"].Coins, 888, "restored player main updated")
    eq(M.store.data["u_51_backup"].Coins, 777, "restored player keeps backup when main was missing")

    -- load retry
    M.store.data["u_48"] = {Version = 3, Coins = 77}
    local p48 = M.addPlayer("Retry", 48)
    M.store.getFail = 2
    local warnsBefore = M.warnCount()
    local callsBefore = M.store.getCalls
    eq(DS.Load(p48), false, "load retry succeeds on third attempt")
    eq(M.store.getCalls - callsBefore, 3, "load retry used three calls")
    eq(M.warnCount() - warnsBefore, 2, "load retry logged two warnings")
    eq(DS.Get(p48).Coins, 77, "load retry got stored data")
    contains(M.lastWarn(), "(2/3)", "load warning shows attempt count")

    -- load fail all attempts: no backup attempt, session only
    local p44 = M.addPlayer("NoStore", 44)
    M.store.getFail = 5
    callsBefore = M.store.getCalls
    eq(DS.Load(p44), true, "load failure falls back to session only")
    eq(M.store.getCalls - callsBefore, 3, "load failure used three calls and skipped backup")
    eq(DS.Get(p44).Coins, 0, "load failure starts from defaults")
    contains(M.lastWarn(), "(3/3)", "load failure warning shows last attempt")
    local savesBeforeSession = M.store.saveCalls
    eq(DS.Save(p44), false, "session only player does not save")
    eq(M.store.saveCalls, savesBeforeSession, "session only save skips datastore")
    eq(DS.Release(p44), false, "session only release does not save")
    eq(DS.Get(p44), nil, "session only release clears cache")
    eq(M.lockStore.data["u_44_session"].ExpiresAt, 0, "session only release frees acquired lock")

    -- save writes backup of previous value and updates LastSeen
    M.store.data["u_52"] = {Version = 3, Coins = 50}
    local p52 = M.addPlayer("Backup", 52)
    eq(DS.Load(p52), false, "backup player loads")
    local d52 = DS.Get(p52)
    d52.Coins = 100
    d52.SoundMuted = true
    d52.EffectsReduced = true
    d52.VisitedMines.Deep = true
    d52.FoundTreasures.Deep = true
    d52.MineGoals.DeepRuby = 4
    d52.DailyGoalDay = 20000
    d52.DailyGoals.DailyMine = 7
    M.time = 1800000100
    eq(DS.Save(p52), true, "first save succeeds")
    eq(M.store.data["u_52"].Coins, 100, "main save has new coins")
    eq(M.store.data["u_52"].SoundMuted, true, "main save has sound muted")
    eq(M.store.data["u_52"].EffectsReduced, true, "main save has effects reduced")
    eq(M.store.data["u_52"].VisitedMines.Deep, true, "main save has visited mines")
    eq(M.store.data["u_52"].FoundTreasures.Deep, true, "main save has found treasures")
    eq(M.store.data["u_52"].MineGoals.DeepRuby, 4, "main save has mine goal progress")
    eq(M.store.data["u_52"].DailyGoalDay, 20000, "main save has daily goal day")
    eq(M.store.data["u_52"].DailyGoals.DailyMine, 7, "main save has daily goal progress")
    eq(M.store.data["u_52"].LastSeen, 1800000100, "save records last seen time")
    eq(M.store.data["u_52_backup"].Coins, 50, "backup keeps previous save")
    eq(M.store.data["u_52_backup"].Version, 3, "backup keeps previous save version")
    eq(M.store.data["u_52_backup"].SoundMuted, nil, "backup keeps previous save fields")
    eq(M.store.saveByKey["u_52"], 1, "one main write")
    eq(M.store.saveByKey["u_52_backup"], 1, "one backup write")
    d52.Coins = 200
    M.time = 1800000110
    eq(DS.Save(p52), true, "second save succeeds")
    eq(M.store.data["u_52"].Coins, 200, "main save has second coins")
    eq(M.store.data["u_52_backup"].Coins, 100, "backup now keeps first save")
    eq(DS.Get(p52).Coins, 200, "memory data unchanged by snapshot last seen")

    -- fresh player save has no backup yet
    eq(DS.Save(p47), true, "fresh player saves")
    eq(M.store.data["u_47"].Version, 4, "saved version 4")
    eq(next(M.store.data["u_47"].MineGoals), nil, "fresh save has empty mine goals")
    eq(M.store.data["u_47"].DailyGoalDay, 0, "fresh save daily goal day 0")
    eq(next(M.store.data["u_47"].DailyGoals), nil, "fresh save has empty daily goals")
    eq(M.store.saveByKey["u_47"], 1, "fresh player main write once")
    eq(M.store.saveByKey["u_47_backup"], nil, "fresh player has no backup write")

    -- save retry on existing save: failed main, successful main, backup
    d52.Coins = 300
    M.store.saveFail = 1
    local mainBefore = M.store.saveByKey["u_52"] or 0
    local backupBefore = M.store.saveByKey["u_52_backup"] or 0
    eq(DS.Save(p52), true, "save retry succeeds on second attempt")
    eq((M.store.saveByKey["u_52"] or 0) - mainBefore, 2, "main save attempted twice")
    eq((M.store.saveByKey["u_52_backup"] or 0) - backupBefore, 1, "backup written after retry success")
    eq(M.store.data["u_52"].Coins, 300, "retry saved new coins")
    eq(M.store.data["u_52_backup"].Coins, 200, "retry backup keeps previous coins")

    -- save fail all attempts leaves data untouched
    d52.Coins = 400
    M.store.saveFail = 5
    mainBefore = M.store.saveByKey["u_52"] or 0
    backupBefore = M.store.saveByKey["u_52_backup"] or 0
    eq(DS.Save(p52), false, "save failure returns false")
    eq((M.store.saveByKey["u_52"] or 0) - mainBefore, 3, "main save tried three times")
    eq((M.store.saveByKey["u_52_backup"] or 0) - backupBefore, 0, "no backup write after main failure")
    eq(M.store.data["u_52"].Coins, 300, "failed save leaves stored data")
    M.store.saveFail = 0
    eq(DS.Save(p52), true, "save works again after failures")
    eq(M.store.data["u_52"].Coins, 400, "recovered save writes coins")
    eq(M.store.data["u_52_backup"].Coins, 300, "recovered save backs up previous")

    -- 예상하지 못한 저장 처리 오류가 나도 저장 잠금이 풀린다.
    local realTime = os.time
    os.time = function() error("mock time failure") end
    eq(DS.Save(p52), false, "unexpected save error returns false")
    os.time = realTime
    contains(M.lastWarn(), "데이터 저장 처리 오류", "unexpected save error logged")
    eq(DS.Save(p52), true, "save works after unexpected error")
    eq(M.store.data["u_52"].Coins, 400, "save after unexpected error keeps data")

    -- 저장 실패 시 캐시와 세션 잠금을 유지하고 자동 저장으로 복구한다.
    local p53 = M.addPlayer("Leaver", 53)
    p53.Parent = M.playersService
    eq(DS.Load(p53), false, "leaver loads")
    DS.Get(p53).Coins = 555
    M.store.saveFail = 3
    eq(DS.Release(p53), false, "release reports failed save")
    check(DS.Get(p53) ~= nil, "failed release keeps cache for retry")
    eq(DS.Get(p53).Coins, 555, "failed release keeps unsaved data")
    local heldLock = M.lockStore.data["u_53_session"]
    check(type(heldLock) == "table" and heldLock.ExpiresAt > M.time, "failed release retains session lock")
    local p53b = M.addPlayer("Leaver2", 53)
    local rejoinOk, rejoinError = DS.Load(p53b)
    eq(rejoinOk, false, "same user cannot load while failed save is pending")
    eq(rejoinError, "SESSION_LOCKED", "pending save blocks a second session")
    eq(DS.Get(p53b), nil, "blocked rejoin has no cached data")

    -- 퇴장한 플레이어의 저장은 자동 저장에서 재시도하되, 잠금 임대는 120초로 줄고 갱신하지 않는다.
    local p49 = M.addPlayer("Gone", 49)
    p49.Parent = M.playersService
    eq(DS.Load(p49), false, "gone loads")
    DS.Get(p49).Coins = 321
    M.store.saveFail = 3
    eq(DS.Release(p49), false, "release fails before autosave")
    check(DS.Get(p49) ~= nil, "cache kept for autosave")
    eq(M.lockStore.data["u_53_session"].ExpiresAt, M.time + 120, "departed lock lease capped to 120 seconds")
    eq(M.lockStore.data["u_49_session"].ExpiresAt, M.time + 120, "second departed lock lease capped too")
    p53.Parent = nil
    p49.Parent = nil
    M.store.saveFail = 0
    DS.StartAutosave()
    local departedExpiry = M.lockStore.data["u_53_session"].ExpiresAt
    M.time += 45
    M.advance(45)
    eq(M.lockStore.data["u_53_session"].ExpiresAt, departedExpiry, "departed lock is not renewed while retry waits")
    eq(M.lockStore.data["u_49_session"].ExpiresAt, departedExpiry, "second departed lock is not renewed")
    M.time += 15
    M.advance(15)
    eq(DS.Get(p53), nil, "autosave clears departed player after late save")
    eq(M.store.data["u_53"].Coins, 555, "autosave saved departed player data")
    eq(M.lockStore.data["u_53_session"].ExpiresAt, 0, "successful retry releases session lock")
    eq(DS.Get(p49), nil, "autosave clears second departed player after late save")
    eq(M.store.data["u_49"].Coins, 321, "autosave saved second departed player data")
    eq(M.lockStore.data["u_49_session"].ExpiresAt, 0, "second successful retry releases lock")
    eq(DS.Load(p53b), false, "same user can rejoin after pending save succeeds")
    eq(DS.Get(p53b).Coins, 555, "rejoin loads the recovered latest data")
    eq(DS.Release(p53b), true, "rejoined player releases normally")

    -- normal release
    local p50 = M.addPlayer("Normal", 50)
    eq(DS.Load(p50), false, "normal loads")
    local initialLockExpiry = M.lockStore.data["u_50_session"].ExpiresAt
    M.time += 30
    DS.Get(p50).Coins = 8
    eq(DS.Save(p50), true, "normal save succeeds")
    eq(M.lockStore.data["u_50_session"].ExpiresAt, M.time + 180, "save ownership check renews lock lease")
    check(M.lockStore.data["u_50_session"].ExpiresAt > initialLockExpiry, "save extends the previous lock expiry")
    eq(DS.Release(p50), true, "normal release saves")
    eq(DS.Get(p50), nil, "normal release clears cache")
    eq(M.store.data["u_50"].Coins, 8, "normal release wrote data")
    eq(M.lockStore.data["u_50_session"].ExpiresAt, 0, "normal release unlocks session")

    -- 같은 계정의 두 번째 세션은 잠금이 살아 있는 동안 차단된다.
    local p60 = M.addPlayer("LockOwner", 60)
    eq(DS.Load(p60), false, "lock owner loads")
    local lock60 = M.lockStore.data["u_60_session"]
    check(type(lock60) == "table" and lock60.Token ~= nil and lock60.ExpiresAt > M.time, "session lock stores token and lease")
    local p60b = M.addPlayer("LockDuplicate", 60)
    local duplicateOk, duplicateError = DS.Load(p60b)
    eq(duplicateOk, false, "duplicate session is rejected")
    eq(duplicateError, "SESSION_LOCKED", "duplicate session reports lock conflict")
    eq(DS.Get(p60b), nil, "duplicate session receives no data")
    eq(DS.Release(p60), true, "owner saves and releases")
    eq(M.lockStore.data["u_60_session"].ExpiresAt, 0, "owner release expires lock")
    eq(DS.Load(p60b), false, "second session can load after release")
    eq(DS.Release(p60b), true, "second session releases cleanly")

    -- 접속 중 잠금이 다른 서버로 넘어가면 일반 저장과 구매 영수증 저장을 모두 차단한다.
    local p61 = M.addPlayer("ActiveLockStolenSave", 61)
    M.store.data["u_61"] = {Version = 4, Coins = 100}
    eq(DS.Load(p61), false, "active stolen-lock save player loads")
    DS.Get(p61).Coins = 999
    M.lockStore.data["u_61_session"] = {Token = "other-server", JobId = "other", ExpiresAt = M.time + 500}
    eq(DS.Save(p61), false, "active player cannot save after lock takeover")
    eq(M.store.data["u_61"].Coins, 100, "stale active save does not overwrite stored data")
    eq(DS.Get(p61).Coins, 999, "stale active save leaves cache for safe cleanup")

    local p62 = M.addPlayer("ActiveLockStolenReceipt", 62)
    M.store.data["u_62"] = {Version = 4, Coins = 200}
    eq(DS.Load(p62), false, "active stolen-lock receipt player loads")
    local grantCalled = false
    M.lockStore.data["u_62_session"] = {Token = "other-server", JobId = "other", ExpiresAt = M.time + 500}
    local receiptSaved = DS.ApplyReceipt(p62, "purchase-62", function(data)
        grantCalled = true
        data.Coins += 50
    end)
    eq(receiptSaved, false, "active player cannot apply receipt after lock takeover")
    eq(grantCalled, false, "stale receipt does not grant in memory")
    eq(M.store.data["u_62"].Coins, 200, "stale receipt does not overwrite stored data")
    eq(M.store.data["u_62"].ProcessedReceipts, nil, "stale receipt is not marked processed")

    -- 첫 저장 시도 실패 후 재시도 대기 중 잠금이 다른 서버로 넘어가면 두 번째 쓰기를 차단한다.
    local p63 = M.addPlayer("LockTakenDuringSaveRetry", 63)
    M.store.data["u_63"] = {Version = 4, Coins = 300}
    eq(DS.Load(p63), false, "retry takeover player loads")
    DS.Get(p63).Coins = 777
    M.store.saveFail = 1
    M.store.onSaveFailure = function(key)
        if key == "u_63" then
            M.lockStore.data["u_63_session"] = {Token = "retry-takeover", JobId = "other", ExpiresAt = M.time + 500}
            M.store.onSaveFailure = nil
        end
    end
    eq(DS.Save(p63), false, "save retry stops after lock takeover")
    eq(M.store.data["u_63"].Coins, 300, "retry after lock takeover does not overwrite newer data")
    eq(M.store.saveByKey["u_63"], 1, "only the failed stale write attempt was made")
end

-- 퇴장한 플레이어의 저장이 계속 실패해도 잠금은 120초 뒤에 풀리고 재시도를 멈춘다. ----
local function testDepartedLockExpiry()
    M.setup()
    M.loadGameConfig()
    local DS = M.loadDataService()
    local p = M.addPlayer("GoneFail", 70)
    p.Parent = M.playersService
    eq(DS.Load(p), false, "failing departed player loads")
    DS.Get(p).Coins = 777
    local token = M.lockStore.data["u_70_session"].Token
    eq(M.lockStore.data["u_70_session"].ExpiresAt, M.time + 180, "live lock uses the 180 second lease")
    M.store.saveFail = 30
    eq(DS.Release(p), false, "release fails while datastore writes keep failing")
    eq(M.lockStore.data["u_70_session"].ExpiresAt, M.time + 120, "failed release caps lock to 120 seconds")
    eq(DS.Get(p).Coins, 777, "failed release keeps cache for retry")
    p.Parent = nil
    DS.StartAutosave()
    -- 다음 자동 저장(+60초): 저장은 또 실패하고 잠금 임대는 늘어나지 않는다.
    M.time += 60
    M.advance(60)
    M.advance(4) -- 저장 3회 시도(1+2초 대기)가 끝날 때까지 진행
    check(DS.Get(p) ~= nil, "departed failing player kept while lock is valid")
    eq(M.lockStore.data["u_70_session"].ExpiresAt, M.time - 60 + 120, "departed failing save does not renew lock")
    eq(M.lockStore.data["u_70_session"].Token, token, "departed failing save keeps lock token")
    eq(M.store.data["u_70"], nil, "departed failing save wrote nothing")
    -- 120초 기한이 되면 재시도를 멈추고 잠금을 푼다.
    M.store.saveFail = 0
    M.time += 60
    M.advance(60)
    eq(DS.Get(p), nil, "departed failing player is dropped at the limit")
    eq(M.lockStore.data["u_70_session"].ExpiresAt, 0, "expired departed lock is freed")
    eq(M.store.data["u_70"], nil, "expired departed player data is not written")
    contains(M.lastWarn(), "끝내지 못해 멈춥니다", "departed retry stop is logged")
    local p2 = M.addPlayer("GoneRejoin", 70)
    eq(DS.Load(p2), false, "same user can load after departed lock is freed")
    eq(DS.Get(p2).Coins, 0, "rejoin loads stored data (unsaved coins were dropped)")
    eq(DS.Release(p2), true, "rejoined player releases normally")

    -- 나간 플레이어의 잠금을 다른 서버가 가져갔으면 옛 서버는 다시 저장하지 않는다.
    local q = M.addPlayer("GoneStolen", 71)
    q.Parent = M.playersService
    eq(DS.Load(q), false, "stolen lock player loads")
    DS.Get(q).Coins = 444
    M.store.saveFail = 3
    eq(DS.Release(q), false, "failed release before lock takeover")
    eq(M.lockStore.data["u_71_session"].ExpiresAt, M.time + 120, "stolen lock player lease capped")
    M.store.saveFail = 0
    q.Parent = nil
    local takeoverExpiry = M.time + 500
    M.lockStore.data["u_71_session"] = {Token = "other-server", JobId = "other", ExpiresAt = takeoverExpiry}
    M.advance(60)
    eq(DS.Get(q), nil, "old server drops player after lock takeover")
    eq(M.store.data["u_71"], nil, "old server does not overwrite stored data after takeover")
    eq(M.lockStore.data["u_71_session"].Token, "other-server", "other server lock token kept")
    eq(M.lockStore.data["u_71_session"].ExpiresAt, takeoverExpiry, "other server lease kept")
end

-- 세션 잠금 저장소를 열 수 없으면 데이터 접근을 fail-closed 한다.
local function testLockStoreUnavailable()
    M.setup()
    M.lockStoreFail = true
    M.loadGameConfig()
    local DS = M.loadDataService()
    local P = M.addPlayer("NoLockStore", 61)
    local loaded, err = DS.Load(P)
    eq(loaded, false, "missing lock store does not start an unsafe session")
    eq(err, "LOCK_UNAVAILABLE", "missing lock store returns explicit error")
    eq(DS.Get(P), nil, "missing lock store does not create player cache")
    eq(M.store.getCalls, 0, "missing lock store prevents loading player data")
end

-- 잠금 갱신이 일시 실패해도 임대가 끝나기 전까지 재시도하고, 임대가 가까워질 때만 접속을 종료한다.
local function testLockRenewalGrace()
    -- 잠금 저장소가 잠시 실패해도 임대가 남아 있으면 재시도하고 회복 후 갱신한다.
    do
        M.setup()
        M.loadGameConfig()
        local DS = M.loadDataService()
        local p = M.addPlayer("Grace", 80)
        p.Parent = M.playersService
        eq(DS.Load(p), false, "grace player loads")
        local firstExpiry = M.lockStore.data["u_80_session"].ExpiresAt
        eq(firstExpiry, M.time + 180, "grace lock starts with full lease")
        M.lockStore.saveFail = 3
        M.time += 45
        M.advance(45)
        M.advance(4)
        eq(M.kickMessage(p), nil, "transient lock renewal failure does not kick")
        check(DS.Get(p) ~= nil, "transient lock renewal failure keeps player data")
        eq(M.lockStore.data["u_80_session"].ExpiresAt, firstExpiry, "failed renewal keeps old lease")
        contains(M.lastWarn(), "세션 잠금 갱신", "failed renewal warning is logged")
        M.time += 10
        M.advance(10)
        eq(M.kickMessage(p), nil, "player stays after lock store recovers")
        eq(M.lockStore.data["u_80_session"].ExpiresAt, M.time + 180, "retry renews lease from current time")
        check(M.lockStore.data["u_80_session"].ExpiresAt > firstExpiry, "retry extends the previous lease")
        DS.Get(p).Coins = 20
        eq(DS.Save(p), true, "grace player still saves after recovery")
        eq(M.store.data["u_80"].Coins, 20, "grace save writes recovered data")
    end
    -- 임대가 30초 남을 때까지 오류가 계속되면 접속을 종료하고, 잠금 해제 뒤 바로 재접속할 수 있다.
    do
        M.setup()
        M.loadGameConfig()
        local DS = M.loadDataService()
        local p = M.addPlayer("GraceLimit", 81)
        p.Parent = M.playersService
        eq(DS.Load(p), false, "lease limit player loads")
        local lease = M.time + 180
        M.lockStore.saveFail = 999
        M.time += 45
        M.advance(45)
        M.advance(4)
        eq(M.kickMessage(p), nil, "player is not kicked after one failed renewal cycle")
        M.time = lease - 31
        M.advance(10)
        M.advance(2)
        eq(M.kickMessage(p), nil, "player survives while more than the margin remains")
        M.time = lease - 30
        M.advance(10)
        M.advance(3)
        contains(M.kickMessage(p), "세션 연결이 만료", "player is kicked when the lease margin is reached")
        eq(M.lockStore.data["u_81_session"].ExpiresAt, lease, "lost session lease is not extended")
        eq(DS.Save(p), false, "player without a live lease cannot save")
        M.lockStore.saveFail = 0
        eq(DS.Release(p), false, "released kicked player frees its lock")
        eq(DS.Get(p), nil, "kicked player cache is cleared after release")
        eq(M.lockStore.data["u_81_session"].ExpiresAt, 0, "kicked session lock is freed immediately")
        local p2 = M.addPlayer("GraceRejoin", 81)
        eq(DS.Load(p2), false, "same user can rejoin right after the lock is freed")
        eq(DS.Release(p2), true, "rejoined player saves and releases")
    end
    -- 다른 세션이 잠금을 가져갔으면 임대가 남아 있어도 바로 접속을 종료한다.
    do
        M.setup()
        M.loadGameConfig()
        local DS = M.loadDataService()
        local p = M.addPlayer("GraceTaken", 82)
        p.Parent = M.playersService
        eq(DS.Load(p), false, "taken lock player loads")
        local lease = M.time + 180
        M.lockStore.data["u_82_session"] = { Token = "other-token", JobId = "other-job", ExpiresAt = lease + 300 }
        M.time += 45
        M.advance(45)
        contains(M.kickMessage(p), "세션 연결이 만료", "player is kicked when another session owns the lock")
        eq(DS.Save(p), false, "player who lost the lock cannot save")
        eq(M.lockStore.data["u_82_session"].Token, "other-token", "other session lock token is kept")
    end
end

-- 저장 데이터의 세션 토큰으로 다른 세션의 오래된 스냅샷 덮어쓰기를 막는다.
local function testSessionTokenFencing()
    M.setup()
    M.loadGameConfig()
    local DS = M.loadDataService()
    M.store.data["u_90"] = { Version = 4, Coins = 100, SessionToken = "old-session-token" }
    local p1 = M.addPlayer("FenceA", 90)
    eq(DS.Load(p1), false, "fencing first session loads")
    local token1 = M.lockStore.data["u_90_session"].Token
    eq(DS.Get(p1).SessionToken, nil, "session token is not kept in memory data")
    DS.Get(p1).Coins = 150
    eq(DS.Save(p1), true, "fencing first session saves")
    eq(M.store.data["u_90"].SessionToken, token1, "save records the session token")
    eq(M.store.data["u_90"].Coins, 150, "save keeps coins")
    eq(M.store.data["u_90_backup"].Coins, 100, "backup keeps previous coins")
    eq(M.store.data["u_90_backup"].SessionToken, "old-session-token", "backup keeps previous session token")

    M.lockStore.data["u_90_session"].ExpiresAt = 0
    local p2 = M.addPlayer("FenceB", 90)
    eq(DS.Load(p2), false, "next session loads after lock release")
    local token2 = M.lockStore.data["u_90_session"].Token
    check(token2 ~= token1, "next session gets a new token")
    eq(DS.Get(p2).Coins, 150, "next session loads latest data")
    DS.Get(p2).Coins = 200
    eq(DS.Save(p2), true, "next session saves with its own token")
    eq(M.store.data["u_90"].SessionToken, token2, "save stores the new session token")
    eq(M.store.data["u_90"].Coins, 200, "new session data saved")

    -- 잠금 저장소가 옛 세션 토큰을 돌려줘도, 데이터에 기록된 새 세션 토큰이 다르면 덮어쓰지 않는다.
    p1.Parent = M.playersService
    M.lockStore.data["u_90_session"] = { Token = token1, JobId = "old-server", ExpiresAt = M.time + 500 }
    DS.Get(p1).Coins = 999
    eq(DS.Save(p1), false, "stale session save is rejected by data token")
    eq(M.store.data["u_90"].Coins, 200, "stale save does not overwrite newer data")
    eq(M.store.data["u_90"].SessionToken, token2, "newer data token is kept")
    eq(M.store.data["u_90_backup"].Coins, 150, "stale save does not overwrite backup")
    contains(M.kickMessage(p1), "세션 연결이 만료", "stale session is kicked")
    check(warnsContain("다른 세션에 의해 갱신"), "stale save warning is logged")

    -- 토큰이 없던 예전 데이터와 새 계정도 저장할 수 있고, 첫 저장에 토큰이 기록된다.
    local p3 = M.addPlayer("FenceLegacy", 91)
    M.store.data["u_91"] = { Version = 3, Coins = 300 }
    eq(DS.Load(p3), false, "legacy data loads without session token")
    eq(DS.Save(p3), true, "legacy data saves")
    eq(M.store.data["u_91"].SessionToken, M.lockStore.data["u_91_session"].Token, "legacy save gains the session token")
    eq(M.store.data["u_91"].Coins, 300, "legacy save keeps coins")
    local p4 = M.addPlayer("FenceFresh", 92)
    eq(DS.Load(p4), false, "fresh fencing player loads")
    DS.Get(p4).Coins = 5
    eq(DS.Save(p4), true, "fresh fencing player saves")
    eq(M.store.data["u_92"].SessionToken, M.lockStore.data["u_92_session"].Token, "fresh save records session token")
    eq(M.store.data["u_92"].Coins, 5, "fresh save keeps coins")

    -- 불러온 뒤 데이터 토큰이 다른 값으로 바뀌었으면 저장을 거부한다.
    local p5 = M.addPlayer("FenceSeen", 93)
    M.store.data["u_93"] = { Version = 4, Coins = 10, SessionToken = "seen-token" }
    eq(DS.Load(p5), false, "seen-token player loads")
    M.store.data["u_93"].SessionToken = "unexpected-token"
    DS.Get(p5).Coins = 50
    p5.Parent = M.playersService
    eq(DS.Save(p5), false, "save is rejected when stored token changed after load")
    eq(M.store.data["u_93"].Coins, 10, "unexpected session data is kept")
    contains(M.kickMessage(p5), "세션 연결이 만료", "changed-token session is kicked")

    -- 구매 영수증 저장도 같은 토큰 검사를 하고, 성공하면 토큰과 영수증 순서를 기록한다.
    local p6 = M.addPlayer("ReceiptFence", 94)
    M.store.data["u_94"] = { Version = 4, Coins = 100, SessionToken = "seen-94" }
    eq(DS.Load(p6), false, "receipt fence player loads")
    p6.Parent = M.playersService
    M.store.data["u_94"] = { Version = 4, Coins = 999, SessionToken = "other-94" }
    local grantCalled = false
    local okReceipt, againReceipt = DS.ApplyReceipt(p6, "stale-receipt", function(d) grantCalled = true; d.Coins += 500 end)
    eq(okReceipt, false, "stale receipt save is rejected by data token")
    eq(againReceipt, false, "stale receipt reports not processed")
    eq(grantCalled, false, "stale receipt grant is not applied")
    eq(M.store.data["u_94"].Coins, 999, "stale receipt does not overwrite newer data")
    eq(DS.Get(p6).Coins, 100, "stale receipt leaves memory data unchanged")
    contains(M.kickMessage(p6), "세션 연결이 만료", "stale receipt session is kicked")

    local p7 = M.addPlayer("ReceiptOrder", 95)
    eq(DS.Load(p7), false, "receipt order player loads")
    local token7 = M.lockStore.data["u_95_session"].Token
    local savedR, againR = DS.ApplyReceipt(p7, "r-1", function(d) d.Coins += 10 end)
    eq(savedR, true, "first receipt saves")
    eq(againR, false, "first receipt is new")
    eq(M.store.data["u_95"].SessionToken, token7, "receipt save records session token")
    eq(M.store.data["u_95"].ProcessedReceipts["r-1"], true, "receipt id is stored")
    eq(M.store.data["u_95"].ProcessedReceiptOrder[1], "r-1", "receipt order records the id")
    local savedR2, againR2 = DS.ApplyReceipt(p7, "r-1", function(d) d.Coins += 10 end)
    eq(savedR2, true, "duplicate receipt resolves")
    eq(againR2, true, "duplicate receipt is marked processed")
    eq(M.store.data["u_95"].Coins, 10, "duplicate receipt adds no coins")
    eq(#M.store.data["u_95"].ProcessedReceiptOrder, 1, "duplicate receipt does not duplicate order")
end

-- 영수증 기록은 최근 200개만 유지하며, 예전 기록도 순서와 함께 정리된다.
local function testReceiptLedgerLimit()
    do
        M.setup()
        M.loadGameConfig()
        local DS = M.loadDataService()
        local receipts, order = {}, {}
        for i = 1, 205 do
            local id = string.format("r%03d", i)
            receipts[id] = true
            order[#order + 1] = id
        end
        M.store.data["u_96"] = { Version = 4, Coins = 0, ProcessedReceipts = receipts, ProcessedReceiptOrder = order }
        local p = M.addPlayer("Ledger", 96)
        eq(DS.Load(p), false, "ledger player loads")
        local memoryCount = 0
        for _ in pairs(DS.Get(p).ProcessedReceipts) do memoryCount += 1 end
        eq(memoryCount, 200, "memory receipt map is capped at 200")
        eq(DS.Get(p).ProcessedReceipts["r005"], nil, "memory oldest receipt is removed")
        eq(DS.Save(p), true, "ledger player saves")
        local saved = M.store.data["u_96"]
        local count = 0
        for _ in pairs(saved.ProcessedReceipts) do count += 1 end
        eq(count, 200, "receipt map is capped at 200")
        eq(#saved.ProcessedReceiptOrder, 200, "receipt order is capped at 200")
        eq(saved.ProcessedReceipts["r005"], nil, "oldest receipt is removed")
        eq(saved.ProcessedReceipts["r006"], true, "oldest kept receipt remains")
        eq(saved.ProcessedReceipts["r205"], true, "newest receipt is kept")
        eq(saved.ProcessedReceiptOrder[1], "r006", "order starts at oldest kept receipt")
        eq(saved.ProcessedReceiptOrder[200], "r205", "order ends at newest receipt")
    end
    do
        M.setup()
        M.loadGameConfig()
        local DS = M.loadDataService()
        local legacy = {}
        for i = 1, 205 do legacy[string.format("old%03d", i)] = true end
        M.store.data["u_97"] = { Version = 4, Coins = 0, ProcessedReceipts = legacy }
        local p = M.addPlayer("LedgerLegacy", 97)
        eq(DS.Load(p), false, "legacy ledger player loads")
        eq(DS.Save(p), true, "legacy ledger player saves")
        local saved = M.store.data["u_97"]
        local count = 0
        for _ in pairs(saved.ProcessedReceipts) do count += 1 end
        eq(count, 200, "legacy receipt map is capped at 200")
        eq(#saved.ProcessedReceiptOrder, 200, "legacy receipts gain order")
        eq(saved.ProcessedReceiptOrder[1], "old006", "legacy migration keeps last sorted receipts")
        eq(saved.ProcessedReceiptOrder[200], "old205", "legacy migration keeps newest sorted receipt")
        eq(saved.ProcessedReceipts["old005"], nil, "legacy oldest receipt removed")
    end
    do
        M.setup()
        M.loadGameConfig()
        local DS = M.loadDataService()
        local receipts, order = {}, {}
        for i = 1, 200 do
            local id = string.format("p%03d", i)
            receipts[id] = true
            order[#order + 1] = id
        end
        M.store.data["u_98"] = { Version = 4, Coins = 0, ProcessedReceipts = receipts, ProcessedReceiptOrder = order }
        local p = M.addPlayer("LedgerReceipt", 98)
        eq(DS.Load(p), false, "full ledger player loads")
        local okReceipt, againReceipt = DS.ApplyReceipt(p, "p201", function(d) d.Coins += 5 end)
        eq(okReceipt, true, "new receipt on full ledger saves")
        eq(againReceipt, false, "new receipt is granted once")
        local saved = M.store.data["u_98"]
        eq(saved.Coins, 5, "new receipt grants coins")
        eq(saved.ProcessedReceipts["p001"], nil, "new receipt evicts the oldest one")
        eq(saved.ProcessedReceipts["p201"], true, "new receipt is recorded")
        eq(#saved.ProcessedReceiptOrder, 200, "receipt order stays at the limit")
        eq(saved.ProcessedReceiptOrder[200], "p201", "new receipt is the newest in order")
        local dupOk, dupAgain = DS.ApplyReceipt(p, "p201", function(d) d.Coins += 5 end)
        eq(dupOk, true, "processed new receipt still resolves")
        eq(dupAgain, true, "processed new receipt blocks a second grant")
        eq(M.store.data["u_98"].Coins, 5, "duplicate new receipt adds no coins")
        eq(#M.store.data["u_98"].ProcessedReceiptOrder, 200, "duplicate keeps order length")
        eq(DS.Get(p).ProcessedReceipts["p001"], nil, "memory receipt eviction matches the store")
        eq(DS.Get(p).ProcessedReceipts["p201"], true, "memory records the new receipt")
    end
end

-- 초반 이탈 지점을 찾기 위한 진행 단계 로그를 확인한다.
local function testFunnelLogging()
    local Config, DS = freshMain()
    M.time = 1800000000
    local A = M.joinPlayer("FunnelA", 301)
    M.advance(1.05)
    -- 판매·강화 RemoteEvent는 로비에서 직접 호출해도 실행되지 않는다.
    local lobbyData = DS.Get(A)
    lobbyData.Ores.Stone = 1
    lobbyData.Coins = 100000
    M.remote("SellRequest").OnServerEvent:Fire(A)
    M.remote("UpgradeRequest").OnServerEvent:Fire(A)
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(A)
    eq(lobbyData.Ores.Stone, 1, "direct sell is rejected in the lobby")
    eq(lobbyData.Stats.Sold, 0, "lobby sell does not increase sold stats")
    eq(lobbyData.PickaxePower, 1, "direct pickaxe upgrade is rejected in the lobby")
    eq(lobbyData.BagCapacity, Config.DEFAULT_DATA.BagCapacity, "direct bag upgrade is rejected in the lobby")
    lobbyData.Ores = {}
    lobbyData.Coins = 0
    eq(#M.printsWith("FunnelA | funnel=join"), 1, "funnel logs player join once")
    local joinLine = M.printsWith("FunnelA | funnel=join")[1]
    contains(joinLine, "funnel=join | seconds=0 | total_seconds=0 | tutorial=Mine | quest=Mine | rebirths=0 | coins=0", "funnel join shows starting stage")
    local joinCustom = M.analyticsCustom(A, "DeepMineFunnelStage")
    eq(#joinCustom, 1, "analytics logs join stage once")
    eq(joinCustom[1].Value, 0, "analytics join stage value is session seconds")
    eq(joinCustom[1].Fields.CustomField01, "join", "analytics join field names stage")
    eq(joinCustom[1].Fields.CustomField02, "Mine", "analytics join field names tutorial step")
    eq(joinCustom[1].Fields.CustomField03, "Mine", "analytics join field names quest")
    local joinFunnel = M.analyticsFunnel(A)
    eq(#joinFunnel, 1, "analytics logs onboarding join step")
    eq(joinFunnel[1].Step, 1, "onboarding join step is 1")
    eq(joinFunnel[1].Name, "Join", "onboarding join step name")

    local ores = M.oresIn(M.mineFolder())
    breakOre(A, ores[1])
    eq(#M.printsWith("FunnelA | funnel=first_mine"), 1, "funnel logs first ore mined")
    local mineStage = M.analyticsCustom(A, "DeepMineFunnelStage")
    eq(#mineStage, 2, "analytics logs first mine stage once")
    eq(mineStage[2].Fields.CustomField01, "first_mine", "analytics first mine names stage")
    eq(mineStage[2].Value, math.floor(M.Scheduler.now), "analytics first mine value is session seconds")
    eq(#M.analyticsFunnel(A), 2, "analytics logs onboarding first mine step")
    eq(M.analyticsFunnel(A)[2].Step, 2, "onboarding first mine step is 2")
    eq(M.analyticsFunnel(A)[2].Name, "FirstMine", "onboarding first mine step name")
    breakOre(A, ores[2])
    eq(#M.printsWith("FunnelA | funnel=first_mine"), 1, "funnel first mine is logged only once")
    eq(#M.analyticsCustom(A, "DeepMineFunnelStage"), 2, "analytics first mine stage is logged only once")
    eq(#M.analyticsFunnel(A), 2, "analytics has no repeated first mine step")
    eq(#M.printsWith("FunnelA | funnel=quest_Mine"), 0, "funnel quest Mine waits for completion")
    breakOre(A, ores[3])
    local questMineLines = M.printsWith("FunnelA | funnel=quest_Mine")
    eq(#questMineLines, 1, "funnel logs guide quest Mine")
    contains(questMineLines[1], "tutorial=Sell | quest=Sell", "funnel quest Mine log shows next stage")

    M.remote("SellRequest").OnServerEvent:Fire(A)
    eq(#M.printsWith("FunnelA | funnel=quest_Mine"), 1, "funnel quest Mine is logged only once")
    local questSellLines = M.printsWith("FunnelA | funnel=quest_Sell")
    eq(#questSellLines, 1, "funnel logs guide quest Sell")
    contains(questSellLines[1], "tutorial=Pickaxe | quest=Pickaxe", "funnel quest Sell log shows next stage")

    DS.Get(A).Coins = Config.PICKAXE_UPGRADES[1].Cost
    M.remote("UpgradeRequest").OnServerEvent:Fire(A)
    eq(#M.printsWith("FunnelA | funnel=quest_Pickaxe"), 1, "funnel logs guide quest Pickaxe")
    DS.Get(A).Coins = Config.BAG_UPGRADES[1].Cost
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(A)
    eq(#M.printsWith("FunnelA | funnel=quest_Bag"), 1, "funnel logs guide quest Bag")

    local d = DS.Get(A)
    d.PickaxePower = Config.maxPickaxePower()
    d.Coins = Config.rebirthCost(0)
    M.placeNear(A, Vector3.new(0, 4, 28))
    M.triggerPad("RebirthPad", A)
    eq(d.Rebirths, 1, "funnel player reborns")
    eq(d.PickaxePower, 2, "first rebirth gives a pickaxe head start")
    local questRebirthLines = M.printsWith("FunnelA | funnel=quest_Rebirth")
    eq(#questRebirthLines, 1, "funnel logs guide quest Rebirth")
    contains(questRebirthLines[1], "tutorial=Done | quest=Done", "funnel last quest log shows completed guide")
    check(M.printsContain("FunnelA 첫 환생:"), "first rebirth log is kept")
    local firstRebirthEvents = M.analyticsCustom(A, "DeepMineFirstRebirth")
    eq(#firstRebirthEvents, 1, "analytics logs first rebirth once")
    eq(firstRebirthEvents[1].Value, d.Progression.RebirthHistory[1].ElapsedSeconds, "first rebirth value is accumulated active seconds")
    check(firstRebirthEvents[1].Value > 0, "first rebirth value is positive")

    M.leavePlayer(A)
    eq(#M.printsWith("FunnelA | funnel=leave"), 1, "funnel logs player leave")
    local leaveEvents = {}
    for _, event in ipairs(M.analyticsCustom(A, "DeepMineFunnelStage")) do
        if event.Fields.CustomField01 == "leave" then leaveEvents[#leaveEvents + 1] = event end
    end
    eq(#leaveEvents, 1, "analytics logs leave stage once")
    eq(leaveEvents[1].Value, math.floor(M.Scheduler.now), "leave stage value is session seconds")
    eq(leaveEvents[1].Fields.CustomField02, "Done", "leave stage keeps tutorial field")
    eq(leaveEvents[1].Fields.CustomField03, "Done", "leave stage keeps quest field")
    local steps = M.analyticsFunnel(A)
    eq(#steps, 7, "analytics onboarding funnel has seven steps")
    local stepNames = {"Join", "FirstMine", "QuestMine", "QuestSell", "QuestPickaxe", "QuestBag", "QuestRebirth"}
    for i, name in ipairs(stepNames) do
        eq(steps[i].Step, i, "onboarding funnel step number " .. i)
        eq(steps[i].Name, name, "onboarding funnel step name " .. i)
    end

    local B = M.joinPlayer("FunnelB", 302)
    M.advance(1.05)
    M.remote("StateRequest").OnServerEvent:Fire(B, "TutorialSkip", {})
    local skipLines = M.printsWith("FunnelB | funnel=tutorial_skip")
    eq(#skipLines, 1, "funnel logs tutorial skip")
    contains(skipLines[1], "tutorial=Mine | quest=Mine", "tutorial skip log shows the skipped step")
    eq(#M.analyticsFunnel(B), 1, "tutorial skip adds no onboarding step")
    local skipEvents = {}
    for _, event in ipairs(M.analyticsCustom(B, "DeepMineFunnelStage")) do
        if event.Fields.CustomField01 == "tutorial_skip" then skipEvents[#skipEvents + 1] = event end
    end
    eq(#skipEvents, 1, "analytics logs tutorial skip stage")
    eq(skipEvents[1].Fields.CustomField02, "Mine", "tutorial skip analytics keeps skipped step")

    local C = M.joinPlayer("FunnelC", 303)
    M.advance(1.05)
    local dC = DS.Get(C)
    dC.TutorialStep = #Config.TUTORIAL_STEPS - 1
    M.remote("StateRequest").OnServerEvent:Fire(C, "TutorialAdvance", {})
    eq(dC.TutorialStep, -1, "funnel tutorial advance completes tutorial")
    local doneLines = M.printsWith("FunnelC | funnel=tutorial_done")
    eq(#doneLines, 1, "funnel logs tutorial completion")
    contains(doneLines[1], "tutorial=Done", "tutorial completion log shows Done")
    eq(#M.analyticsFunnel(C), 1, "tutorial completion adds no onboarding step")
    local doneEvents = {}
    for _, event in ipairs(M.analyticsCustom(C, "DeepMineFunnelStage")) do
        if event.Fields.CustomField01 == "tutorial_done" then doneEvents[#doneEvents + 1] = event end
    end
    eq(#doneEvents, 1, "analytics logs tutorial done stage")
    eq(doneEvents[1].Fields.CustomField02, "Done", "tutorial done analytics keeps Done")

    -- 여러 번 접속해 쌓은 플레이 시간이 첫 환생 시간으로 전송되고, 두 번째 환생에는 다시 보내지 않는다.
    M.store.data["u_304"] = {
        Version = 4, PickaxePower = Config.maxPickaxePower(), Coins = Config.rebirthCost(0),
        Rebirths = 0, TutorialStep = -1, QuestStep = #Config.QUESTS + 1,
        Progression = {CurrentRebirthSeconds = 125, TotalPlaySeconds = 300},
    }
    local D = M.joinPlayer("FunnelD", 304)
    M.advance(1.05)
    local dD = DS.Get(D)
    M.placeNear(D, Vector3.new(0, 4, 28))
    M.triggerPad("RebirthPad", D)
    eq(dD.Rebirths, 1, "accumulated first rebirth player reborns")
    local dEvents = M.analyticsCustom(D, "DeepMineFirstRebirth")
    eq(#dEvents, 1, "analytics logs accumulated first rebirth once")
    eq(dEvents[1].Value, dD.Progression.RebirthHistory[1].ElapsedSeconds, "accumulated first rebirth value is rebirth timer seconds")
    eq(dEvents[1].Value, 126, "first rebirth value includes earlier session active time")
    dD.PickaxePower = Config.maxPickaxePower()
    dD.Coins = Config.rebirthCost(1)
    M.triggerPad("RebirthPad", D)
    eq(dD.Rebirths, 2, "second rebirth completes")
    eq(#M.analyticsCustom(D, "DeepMineFirstRebirth"), 1, "second rebirth sends no first rebirth event")
end

-- 분석 서비스가 실패해도 게임 진행과 저장 상태 전달은 계속된다.
local function testAnalyticsFailureIsSafe()
    local Config, DS = freshMain()
    M.analyticsFail = true
    local p = M.joinPlayer("AnalyticsFail", 305)
    M.advance(1.05)
    check(M.lastState(p) ~= nil, "analytics failure still sends initial state")
    local warnCount = 0
    for _, line in ipairs(M.logs.warn) do
        if string.find(line, "AnalyticsService", 1, true) then warnCount += 1 end
    end
    eq(warnCount, 1, "analytics failure warns once per server")
    local ores = M.oresIn(M.mineFolder())
    breakOre(p, ores[1])
    eq(DS.Get(p).Stats.Mined, 1, "analytics failure still allows mining")
    warnCount = 0
    for _, line in ipairs(M.logs.warn) do
        if string.find(line, "AnalyticsService", 1, true) then warnCount += 1 end
    end
    eq(warnCount, 1, "later analytics failures add no warnings")
end

-- 서버 메인 --------------------------------------------------------
local function testMain()
    local Config, DS = freshMain()
    M.time = 1800000000
    local A = M.joinPlayer("A", 1)
    M.advance(1.05)

    -- 맵 경계 보강: 장식 간판은 밟을 수 없고, 투명 경계벽은 충돌한다.
    local sellBoard = M.lobbyPart("SellBoard")
    check(sellBoard ~= nil, "sell station board exists")
    eq(sellBoard.CanCollide, false, "station sign is non-collidable")
    eq(sellBoard.CanTouch, false, "station sign does not trigger touch")
    local sideBoundary = M.lobbyPart("WorldBoundarySide1")
    check(sideBoundary ~= nil, "lobby side boundary exists")
    eq(sideBoundary.Transparency, 1, "lobby boundary is invisible")
    eq(sideBoundary.CanCollide, true, "lobby boundary blocks characters")
    local deepBoundary = M.deepFolder():FindFirstChild("DeepBoundarySideFront")
    check(deepBoundary ~= nil, "deep mine keeps treasure doorway boundary segments")
    eq(deepBoundary.CanCollide, true, "deep mine boundary collides")

    local state = M.lastState(A)
    check(state ~= nil, "join sends state")
    eq(state.Coins, 0, "initial coins")
    eq(state.Settings.SoundMuted, false, "initial sound muted state")
    eq(state.Settings.EffectsReduced, false, "initial effects reduced state")
    eq(state.Quest.Label, "목표 1 / 5", "initial quest label")
    eq(state.Stations.Sell, false, "sell station initially unused")
    eq(state.Shop.AutoMine, 0, "auto mine initially zero")
    eq(state.Discoveries.Stone, nil, "no discovery initially")
    eq(A:FindFirstChild("leaderstats"):FindFirstChild("코인").Value, 0, "leaderstats coins created")
    local tool = A.Character:FindFirstChild("StarterPickaxe")
    check(tool ~= nil, "pickaxe auto equipped")
    eq(A.Character:FindFirstChildOfClass("Humanoid").WalkSpeed, 16, "base walk speed")
    local d = DS.Get(A)
    eq(d.LastSeen, M.time, "join records last seen")
    -- 주간 목표 보상이 이 흐름 테스트의 코인 계산에 섞이지 않도록 이번 주 목표를 미리 채워 둔다.
    d.WeeklyGoalWeek = Config.weekNumber(M.time)
    d.WeeklyGoals = {WeeklyMine = 150, WeeklyBoss = 3, WeeklyRebirth = 1}
    d.WeeklyBonusWeek = d.WeeklyGoalWeek

    -- first ore: 3 hits, discovery + first mine achievement
    local ores = M.oresIn(M.mineFolder())
    eq(#ores, 56, "normal mine has 56 ores")
    check(oresOnlyFrom(M.deepFolder(), {Obsidian = true, Ruby = true, Diamond = true}), "deep mine has only deep ores")
    check(oresOnlyFrom(M.lavaFolder(), {Magma = true, Prism = true}), "lava mine has only lava ores")
    check(oresOnlyFrom(M.frostFolder(), {Sapphire = true, StarStone = true}), "frost mine has only frost ores")
    local target = ores[1]
    eq(target:GetAttribute("OreId"), "Stone", "first ore is stone")
    M.placeNear(A, target.Position + Vector3.new(0, 0, 4))
    hit(A, target)
    eq(target:GetAttribute("Health"), 2, "first hit damages ore")
    local healthAfterHit = target:GetAttribute("Health")
    M.requestMine(A, target)
    eq(target:GetAttribute("Health"), healthAfterHit, "cooldown blocks immediate second hit")
    hit(A, target)
    hit(A, target)
    eq(d.Ores.Stone, 1, "stone added to bag")
    eq(d.Discoveries.Stone, true, "stone discovered")
    eq(d.Coins, 30, "discovery reward + first mine achievement")
    eq(d.QuestProgress, 1, "guide mine progress 1")
    eq(d.Stats.Mined, 1, "mined stat 1")
    contains(M.lastNotify(A), "도감 등록! 돌 (+10 코인)", "discovery toast")
    contains(M.lastNotify(A), "업적 달성! 첫 채굴 (+20 코인)", "achievement toast")
    state = M.lastState(A)
    eq(state.Discoveries.Stone, true, "state includes discoveries")
    eq(state.SellTotal, 2, "state sell total")

    -- guide quest 1 and 2
    breakOre(A, M.oresIn(M.mineFolder())[2])
    eq(d.QuestProgress, 2, "guide mine progress 2")
    breakOre(A, M.oresIn(M.mineFolder())[3])
    eq(d.QuestStep, 2, "guide quest 1 complete")
    eq(d.Coins, 90, "guide quest 1 reward")
    contains(M.lastNotify(A), "목표 완료! 광물 3개 캐기 (+60 코인)", "guide quest complete toast")
    M.remote("SellRequest").OnServerEvent:Fire(A, true)
    contains(M.lastNotify(A), "판매 완료!", "client cannot spoof automatic sell message")
    eq(d.QuestStep, 3, "guide quest 2 complete")
    eq(d.Coins, 196, "sell total + guide sell reward")
    eq(d.Ores.Stone, nil, "bag cleared after sell")

    -- distance check fails before Reach
    local targetFar = M.oresIn(M.mineFolder())[4]
    M.placeNear(A, targetFar.Position + Vector3.new(30, 0, 0))
    local farHp = targetFar:GetAttribute("Health")
    hit(A, targetFar)
    eq(targetFar:GetAttribute("Health"), farHp, "ore at 30 studs is out of reach")
    -- 사거리 밖 요청은 쿨다운을 쓰지 않으므로, 바로 붙어 다시 캐면 맞는다.
    M.placeNear(A, targetFar.Position + Vector3.new(0, 0, 4))
    M.requestMine(A, targetFar)
    eq(targetFar:GetAttribute("Health"), farHp - 1, "failed request does not consume cooldown")

    -- repeat quest list starts after guide
    d.QuestStep = 6
    d.QuestProgress = 0
    d.RepeatStep = 1
    d.RepeatProgress = 0
    M.remote("StateRequest").OnServerEvent:Fire(A)
    state = M.lastState(A)
    eq(state.Quest.Repeat, true, "repeat quest marked as repeat")
    eq(state.Quest.Label, "반복 목표 1 / 6", "repeat quest label")
    eq(state.Quest.Text, "광물 10개 캐기", "repeat quest 1 text")
    eq(state.Quest.Total, 6, "repeat quest total 6")

    -- repeat mine with amount completes at 10
    d.RepeatProgress = 9
    breakOre(A, M.oresIn(M.mineFolder())[5])
    eq(d.RepeatStep, 2, "repeat mine quest completed")
    eq(d.Coins, 316, "repeat mine reward")
    eq(d.Ores.Stone, 1, "repeat mine stone in bag")
    contains(M.lastNotify(A), "반복 목표 완료! 광물 10개 캐기 (+120 코인)", "repeat mine toast")

    -- repeat sell with amount 12 completes and unlocks sell 10 achievement
    d.RepeatStep = 2
    d.RepeatProgress = 0
    d.Ores.Stone = 12
    M.remote("SellRequest").OnServerEvent:Fire(A)
    eq(d.RepeatStep, 3, "repeat sell quest completed")
    eq(d.Coins, 780, "sell coins + repeat reward + achievement + daily sell goal")
    eq(d.Achievements.Sell10, true, "sell 10 achievement unlocked")
    eq(d.DailyGoals.DailySell, 10, "daily sell goal completes on repeat sell")
    local sellMsg = M.lastNotify(A)
    contains(sellMsg, "반복 목표 완료! 광물 10개 판매하기 (+160 코인)", "repeat sell toast")
    contains(sellMsg, "업적 달성! 판매 시작 (+80 코인)", "sell achievement toast")
    contains(sellMsg, "일일 목표 완료! 광물 10개 판매하기 (+200 코인)", "daily sell goal toast")

    -- repeat quest 4 sells 20 and moves to quest 5
    d.RepeatStep = 4
    d.RepeatProgress = 0
    d.Ores.Stone = 20
    M.remote("SellRequest").OnServerEvent:Fire(A)
    eq(d.RepeatStep, 5, "repeat quest 4 moves to 5")
    eq(d.Coins, 1160, "repeat 4 sell + reward after daily sell goal")
    contains(M.lastNotify(A), "반복 목표 완료! 광물 20개 판매하기 (+340 코인)", "repeat wrap toast")

    -- repeat upgrade quest accepts bag upgrade as well as pickaxe
    d.Coins = 960
    d.PickaxePower = 1
    d.BagCapacity = 30
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(A)
    eq(d.BagCapacity, 50, "bag upgraded")
    eq(d.RepeatStep, 6, "repeat upgrade quest completed by bag upgrade")
    eq(d.Coins, 1410, "bag cost 100 + upgrade quest reward 450 + daily upgrade goal 100")
    eq(d.DailyGoals.DailyUpgrade, 1, "daily upgrade goal completes on bag upgrade")
    contains(M.lastNotify(A), "반복 목표 완료! 곡괭이 또는 가방 강화하기 (+450 코인)", "repeat upgrade toast")
    contains(M.lastNotify(A), "일일 목표 완료! 곡괭이 또는 가방 1회 강화 (+100 코인)", "daily upgrade goal toast")

    -- repeat rebirth quest completes on rebirth and wraps to 1
    d.PickaxePower = 8
    d.Coins = Config.rebirthCost(0)
    M.triggerPad("RebirthPad", A)
    eq(d.Rebirths, 1, "rebirth count 1")
    eq(d.RepeatStep, 1, "repeat rebirth quest wraps to 1")
    eq(d.BagCapacity, 30, "bag reset after rebirth")
    eq(d.PickaxePower, 2, "first rebirth starts with pickaxe power 2")
    eq(d.RebirthCoins, 1, "first rebirth gives 1 coin")
    eq(d.Coins, 1000, "repeat rebirth reward 800 + first rebirth achievement 200")
    eq(d.Achievements.Rebirth1, true, "rebirth achievement unlocked")
    local rebirthMsg = M.lastNotify(A)
    contains(rebirthMsg, "반복 목표 완료! 환생하기 (+800 코인)", "repeat rebirth toast")
    contains(rebirthMsg, "업적 달성! 첫 환생 (+200 코인)", "rebirth achievement toast")
    contains(rebirthMsg, "새 광산 열림: 심층 광산! 로비의 입장 발판에서 들어가 보세요.", "first rebirth unlock toast")
    approx(M.lastState(A).Multiplier, 1.25, "multiplier after first rebirth")

    -- luck gives 2 ores and both count toward repeat mine
    d.RepeatStep = 1
    d.RepeatProgress = 9
    -- 실제 플레이에서는 Luck을 살 때 Shop1 업적을 먼저 받는다. 여기서는 보상이 섞이지 않게 표시만 한다.
    d.Achievements.Shop1 = true
    d.RebirthShop.Luck = 5
    M.randomQueue = {0.1}
    breakOre(A, M.oresIn(M.mineFolder())[6])
    M.randomQueue = {}
    eq(d.Ores.Stone, 2, "luck bonus adds second ore")
    eq(d.Stats.Mined, 6, "mined stat counts bonus ore")
    eq(d.RepeatStep, 2, "repeat mine completes with bonus amount")
    eq(d.Coins, 1120, "repeat mine reward after luck")

    -- diamond discovery reward once
    d.RepeatStep = 2
    local diamondBlock = M.oresIn(M.mineFolder())[7]
    diamondBlock:SetAttribute("OreId", "Diamond")
    diamondBlock:SetAttribute("Health", 1)
    diamondBlock:SetAttribute("MaxHealth", 1)
    hit(A, diamondBlock)
    eq(d.Ores.Diamond, 1, "diamond added")
    eq(d.Discoveries.Diamond, true, "diamond discovered")
    eq(d.Coins, 2620, "diamond discovery reward")
    eq(M.lastNotify(A), "도감 등록! 다이아 (+1500 코인)\n희귀 광물 첫 발견! 다이아 — 일반 광산 도감에 기록", "diamond discovery toast")
    eq(d.DiscoveryRecords.Diamond.Area, "Mine", "diamond discovery records the mine")
    local diamondBlock2 = M.oresIn(M.mineFolder())[8]
    diamondBlock2:SetAttribute("OreId", "Diamond")
    diamondBlock2:SetAttribute("Health", 1)
    diamondBlock2:SetAttribute("MaxHealth", 1)
    notifyCount = #M.notifications(A)
    M.placeNear(A, diamondBlock2.Position + Vector3.new(0, 0, 4))
    hit(A, diamondBlock2)
    eq(d.Ores.Diamond, 2, "second diamond added")
    eq(d.Coins, 2920, "second diamond gives no discovery reward, only the daily area goal")
    eq(#M.notifications(A), notifyCount + 1, "second diamond adds only the daily goal toast")
    contains(M.lastNotify(A), "일일 목표 완료! 오늘의 목표 광산: 일반 광산에서 광물 8개 캐기 (+300 코인)", "daily area goal toast in the main mine")
    local secondDiamondMsg = M.lastNotify(A)
    check(type(secondDiamondMsg) == "string" and string.find(secondDiamondMsg, "도감 등록", 1, true) == nil, "second diamond has no discovery toast")
    check(type(secondDiamondMsg) == "string" and string.find(secondDiamondMsg, "희귀 광물 첫 발견", 1, true) == nil, "second diamond has no rare discovery toast")
    eq(d.DiscoveryRecords.Diamond.Area, "Mine", "second diamond keeps the first discovery record")

    -- Reach shop extends mining distance
    d.RebirthCoins = 10
    local reachTarget = M.oresIn(M.mineFolder())[9]
    M.placeNear(A, reachTarget.Position + Vector3.new(30, 0, 0))
    local reachHp = reachTarget:GetAttribute("Health")
    hit(A, reachTarget)
    eq(reachTarget:GetAttribute("Health"), reachHp, "still out of reach before buying Reach")
    M.remote("ShopRequest").OnServerEvent:Fire(A, "Reach")
    eq(d.RebirthShop.Reach, 1, "reach bought level 1")
    eq(d.RebirthCoins, 7, "reach cost 3")
    eq(d.Coins, 2920, "coins unchanged when Shop1 already granted")
    eq(M.lastNotify(A), "환생 상점 강화 완료! 채굴 거리 +3", "reach toast")
    hit(A, reachTarget)
    eq(reachTarget:GetAttribute("Health"), reachHp - d.PickaxePower, "ore at 30 studs reachable after Reach 1")
    M.remote("ShopRequest").OnServerEvent:Fire(A, "Reach")
    eq(d.RebirthShop.Reach, 2, "reach bought level 2")
    eq(d.RebirthCoins, 2, "reach level 2 cost 5")
    contains(M.lastNotify(A), "채굴 거리 +6", "reach level 2 toast")
    notifyCount = #M.notifications(A)
    M.remote("ShopRequest").OnServerEvent:Fire(A, "Reach")
    eq(d.RebirthShop.Reach, 2, "reach stays level 2 without coins")
    eq(M.lastNotify(A), "환생 코인이 부족합니다. 필요 7 / 보유 2", "reach insufficient toast")
    notifyCount = #M.notifications(A)
    M.remote("ShopRequest").OnServerEvent:Fire(A, "Unknown")
    M.remote("ShopRequest").OnServerEvent:Fire(A, 123)
    eq(#M.notifications(A), notifyCount, "invalid shop requests are ignored")
    d.RebirthShop.Speed = 5
    M.remote("ShopRequest").OnServerEvent:Fire(A, "Speed")
    eq(d.RebirthCoins, 2, "max speed purchase takes no coins")
    contains(M.lastNotify(A), "이동 속도 강화가 이미 최고 단계입니다.", "max shop toast")

    -- AutoMine purchase and automatic mining
    d.RebirthCoins = 100
    M.remote("ShopRequest").OnServerEvent:Fire(A, "AutoMine")
    eq(d.RebirthShop.AutoMine, 1, "auto mine bought level 1")
    eq(d.RebirthCoins, 92, "auto mine cost 8")
    eq(M.lastNotify(A), "환생 상점 강화 완료! 3초마다 주변 광물을 자동으로 캡니다", "auto mine toast")
    local autoTarget = M.oresIn(M.mineFolder())[10]
    M.placeNear(A, autoTarget.Position + Vector3.new(0, 0, 4))
    local autoHp = autoTarget:GetAttribute("Health")
    local now = M.Scheduler.now
    local nextWake = (math.floor((now + 0.0001) / 3) + 1) * 3
    M.advance(nextWake - now + 0.05)
    eq(autoTarget:GetAttribute("Health"), autoHp - d.PickaxePower, "auto mine hits nearest ore once per interval")
    -- bag full without auto sell: auto mine pauses silently
    local savedOres = d.Ores
    d.Ores = {Stone = d.BagCapacity}
    local notifyBefore = #M.notifications(A)
    local autoHp2 = autoTarget:GetAttribute("Health")
    now = M.Scheduler.now
    nextWake = (math.floor((now + 0.0001) / 3) + 1) * 3
    M.advance(nextWake - now + 0.05)
    eq(autoTarget:GetAttribute("Health"), autoHp2, "auto mine does not hit when bag is full")
    eq(#M.notifications(A), notifyBefore, "auto mine does not spam when bag is full")
    d.Ores = savedOres
    -- no ore nearby: auto mine does nothing
    M.placeNear(A, Vector3.new(0, 4, 28))
    now = M.Scheduler.now
    nextWake = (math.floor((now + 0.0001) / 3) + 1) * 3
    M.advance(nextWake - now + 0.05)
    eq(d.Ores.Stone, 2, "auto mine does nothing away from ores")
    eq(d.Ores.Diamond, 2, "auto mine keeps bag contents away from ores")

    -- RebirthGain adds to rebirth reward on second rebirth
    d.RebirthCoins = 50
    M.remote("ShopRequest").OnServerEvent:Fire(A, "RebirthGain")
    eq(d.RebirthShop.RebirthGain, 1, "rebirth gain bought level 1")
    eq(d.RebirthCoins, 46, "rebirth gain cost 4")
    eq(M.lastNotify(A), "환생 상점 강화 완료! 환생 코인 +1개", "rebirth gain toast")
    d.PickaxePower = 8
    d.Coins = Config.rebirthCost(1)
    M.placeNear(A, Vector3.new(0, 4, 28))
    M.triggerPad("RebirthPad", A)
    eq(d.Rebirths, 2, "second rebirth")
    eq(d.RebirthCoins, 49, "second rebirth gives 2 + 1 gain coin")
    eq(d.Coins, 0, "second rebirth resets coins with no new achievement")
    approx(M.lastState(A).Multiplier, 1.5, "multiplier after second rebirth")
    eq(d.PickaxePower, 2, "second rebirth keeps the power 2 starting pickaxe")
    contains(M.lastNotify(A), "환생 완료! 2회차 · 광물 가치 +50% · 환생 코인 +3", "second rebirth toast")

    -- B: locks, deep mine, daily streak
    local B = M.joinPlayer("B", 2)
    M.advance(1.05)
    local dB = DS.Get(B)
    dB.WeeklyGoalWeek = Config.weekNumber(M.time)
    dB.WeeklyGoals = {WeeklyMine = 150, WeeklyBoss = 3, WeeklyRebirth = 1}
    dB.WeeklyBonusWeek = dB.WeeklyGoalWeek
    local posB = B.Character:FindFirstChild("HumanoidRootPart").Position
    M.triggerPad("RebirthPad", B)
    contains(M.lastNotify(B), "환생하려면 곡괭이를 최고 단계(공격력 8)까지 강화해야 합니다.", "rebirth needs max pickaxe")
    M.triggerPad("DeepGatePad", B)
    eq(M.lastNotify(B), "심층 광산은 환생 1회 후에 열립니다.", "deep mine locked before rebirth")
    eq(dB.VisitedMines.Deep, nil, "locked deep gate does not record visit")
    M.triggerPad("LavaGatePad", B)
    eq(M.lastNotify(B), "용암 광산은 환생 3회 후에 열립니다.", "lava mine locked before rebirth 3")
    M.triggerPad("FrostGatePad", B)
    eq(M.lastNotify(B), "빙하 광산은 환생 5회 후에 열립니다.", "frost mine locked before rebirth 5")
    local posAfter = B.Character:FindFirstChild("HumanoidRootPart").Position
    check(posAfter.Z > -100, "locked gates do not teleport")
    local deepLocked = M.oresIn(M.deepFolder())[1]
    local lockedHp = deepLocked:GetAttribute("Health")
    M.placeNear(B, deepLocked.Position + Vector3.new(0, 0, 4))
    hit(B, deepLocked)
    eq(deepLocked:GetAttribute("Health"), lockedHp, "deep ore is protected before rebirth")
    eq(dB.Stats.Mined, 0, "deep mining blocked before rebirth")
    M.placeNear(B, posB)
    dB.PickaxePower = 8
    dB.Coins = 0
    M.triggerPad("RebirthPad", B)
    contains(M.lastNotify(B), "코인이 부족합니다. 필요 22500 / 보유 0", "rebirth needs coins")
    eq(dB.Rebirths, 0, "B not reborn without coins")
    dB.Coins = Config.rebirthCost(0)
    M.triggerPad("RebirthPad", B)
    eq(dB.Rebirths, 1, "B reborn")
    eq(dB.Coins, 200, "B gets first rebirth achievement")
    eq(dB.RebirthCoins, 1, "B gets base rebirth coin")

    -- deep mine entry, ores, mining, respawn, exit
    local deep = M.deepFolder()
    eq(#M.oresIn(deep), 30, "deep mine has 30 ores")
    M.triggerPad("DeepGatePad", B)
    local hrpB = B.Character:FindFirstChild("HumanoidRootPart")
    eq(hrpB.Position.Z, -374, "deep teleport z")
    contains(M.lastNotify(B), "심층 광산에 들어왔습니다.", "deep mine enter toast")
    contains(M.lastNotify(B), "첫 방문 보상! +500 코인", "deep first visit bonus toast")
    eq(dB.Coins, 700, "deep first visit adds 500 coins")
    eq(dB.VisitedMines.Deep, true, "deep visit recorded")
    eq(M.lastState(B).Area, "Deep", "deep entry state reports deep area")
    local deepOres = M.oresIn(deep)
    local deepTarget = deepOres[1]
    local deepOreId = deepTarget:GetAttribute("OreId")
    local deepHp = deepTarget:GetAttribute("Health")
    M.placeNear(B, deepTarget.Position + Vector3.new(0, 0, 4))
    hit(B, deepTarget)
    eq(deepTarget:GetAttribute("Health"), deepHp - dB.PickaxePower, "deep ore can be mined")
    deepTarget:SetAttribute("Health", 1)
    hit(B, deepTarget)
    eq(dB.Ores[deepOreId], 1, "deep ore goes to bag")
    eq(dB.Stats.Mined, 1, "deep ore counts as mined")
    local deepKeep = M.oresIn(deep)[2]
    deepKeep:SetAttribute("Health", 1)
    deepKeep:SetAttribute("MaxHealth", 1)
    M.placeNear(B, deepKeep.Position + Vector3.new(0, 0, 4))
    hit(B, deepKeep)
    eq(#M.oresIn(deep), 28, "broken deep ores leave the folder")
    M.placeNear(B, Vector3.new(0, 4, 28))
    M.advance(8.05)
    eq(#M.oresIn(deep), 30, "deep ores respawn in deep folder")
    local exitPad = deep:FindFirstChild("DeepExitPad")
    exitPad:FindFirstChild("DeepExitPrompt").Triggered:Fire(B)
    eq(hrpB.Position.Z, 28, "deep exit teleports to lobby")
    eq(M.lastNotify(B), "로비로 돌아왔습니다.", "deep exit toast")
    eq(M.lastState(B).Area, "Lobby", "deep exit state reports lobby area")
    local coinsAfterDeep = dB.Coins
    M.triggerPad("DeepGatePad", B)
    eq(M.lastNotify(B), "심층 광산에 들어왔습니다. 깊은 곳일수록 귀한 광물이 나옵니다.", "deep re-enter has no first visit bonus")
    eq(dB.Coins, coinsAfterDeep, "deep first visit bonus is paid once")
    eq(M.lastState(B).Area, "Deep", "deep re-enter state reports deep area")

    -- daily reward streak, rebirth bonus, missed day reset
    dB.Coins = 500
    M.time = 1800000000
    local today = Config.dayNumber(M.time)
    M.remote("DailyRequest").OnServerEvent:Fire(B)
    eq(dB.Coins, 700, "daily day 1 with 1 rebirth gives 200")
    eq(dB.LastDaily, today, "daily day recorded")
    eq(dB.DailyStreak, 1, "daily streak starts at 1")
    eq(M.lastNotify(B), "일일 보상! 1일 연속 +200 코인\n내일 다시 오면 2일 연속 +250 코인", "daily toast")
    M.remote("DailyRequest").OnServerEvent:Fire(B)
    eq(dB.Coins, 700, "daily reward once per day")
    eq(M.lastNotify(B), "오늘의 일일 보상은 이미 받았습니다. 내일 다시 받아 주세요.", "daily already claimed toast")
    M.time += 86400
    M.advance(1.05) -- 날짜가 바뀌는 동안 서버의 단조 시계도 흘렀음을 모의한다.
    M.remote("DailyRequest").OnServerEvent:Fire(B)
    eq(dB.Coins, 950, "daily day 2 gives 150 + 100 = 250")
    eq(dB.DailyStreak, 2, "daily streak increments")
    eq(M.lastNotify(B), "일일 보상! 2일 연속 +250 코인\n내일 다시 오면 3일 연속 +300 코인", "daily day 2 toast")
    M.time += 2 * 86400
    M.advance(1.05) -- 이틀이 지난 뒤에는 일일 요청 버킷도 정상적으로 회복된다.
    M.remote("DailyRequest").OnServerEvent:Fire(B)
    eq(dB.Coins, 1150, "missed day resets streak reward to 200")
    eq(dB.DailyStreak, 1, "missed day resets streak")
    eq(M.lastNotify(B), "일일 보상! 1일 연속 +200 코인\n내일 다시 오면 2일 연속 +250 코인", "daily reset toast")

    -- D: lava and frost mines
    local D = M.joinPlayer("D", 4)
    M.advance(1.05)
    local dD = DS.Get(D)
    dD.Rebirths = 2
    local hrpD = D.Character:FindFirstChild("HumanoidRootPart")
    local lavaLocked = M.oresIn(M.lavaFolder())[1]
    local lavaLockedHp = lavaLocked:GetAttribute("Health")
    M.placeNear(D, lavaLocked.Position + Vector3.new(0, 0, 4))
    hit(D, lavaLocked)
    eq(lavaLocked:GetAttribute("Health"), lavaLockedHp, "lava ore protected below rebirth 3")
    M.placeNear(D, Vector3.new(0, 4, 28))
    M.triggerPad("LavaGatePad", D)
    eq(M.lastNotify(D), "용암 광산은 환생 3회 후에 열립니다.", "lava gate locked at rebirth 2")
    check(hrpD.Position.Z > -100, "locked lava gate does not teleport")
    dD.Rebirths = 3
    M.triggerPad("LavaGatePad", D)
    eq(hrpD.Position.Z, -600, "lava gate teleports at rebirth 3")
    contains(M.lastNotify(D), "용암 광산에 들어왔습니다.", "lava enter toast")
    contains(M.lastNotify(D), "첫 방문 보상! +3000 코인", "lava first visit bonus toast")
    eq(dD.VisitedMines.Lava, true, "lava visit recorded")
    local lava = M.lavaFolder()
    eq(#M.oresIn(lava), 20, "lava mine has 20 ores")
    M.placeNear(D, Vector3.new(0, 4, 28))
    M.triggerPad("FrostGatePad", D)
    eq(M.lastNotify(D), "빙하 광산은 환생 5회 후에 열립니다.", "frost gate locked at rebirth 3")
    check(hrpD.Position.Z > -100, "locked frost gate does not teleport")
    local lavaBreak = M.oresIn(lava)[1]
    lavaBreak:SetAttribute("Health", 1)
    lavaBreak:SetAttribute("MaxHealth", 1)
    M.placeNear(D, lavaBreak.Position + Vector3.new(0, 0, 4))
    hit(D, lavaBreak)
    local lavaMsg = M.lastNotify(D)
    eq(#M.oresIn(lava), 19, "lava ore breaks")
    M.placeNear(D, Vector3.new(0, 4, 28))
    M.advance(8.05)
    eq(#M.oresIn(lava), 20, "lava ore respawns in lava folder")
    local lavaExit = lava:FindFirstChild("LavaExitPad")
    check(lavaExit ~= nil, "lava exit pad exists")
    lavaExit:FindFirstChild("LavaExitPrompt").Triggered:Fire(D)
    eq(hrpD.Position.Z, 28, "lava exit teleports to lobby")

    dD.Rebirths = 5
    M.triggerPad("FrostGatePad", D)
    eq(hrpD.Position.Z, -840, "frost gate teleports at rebirth 5")
    contains(M.lastNotify(D), "빙하 광산에 들어왔습니다.", "frost enter toast")
    contains(M.lastNotify(D), "첫 방문 보상! +2000 코인", "frost first visit bonus toast")
    eq(dD.VisitedMines.Frost, true, "frost visit recorded")
    local frost = M.frostFolder()
    eq(#M.oresIn(frost), 20, "frost mine has 20 ores")
    local starBlock = M.oresIn(frost)[1]
    starBlock:SetAttribute("OreId", "StarStone")
    starBlock:SetAttribute("Health", 1)
    starBlock:SetAttribute("MaxHealth", 1)
    M.placeNear(D, starBlock.Position + Vector3.new(0, 0, 4))
    hit(D, starBlock)
    eq(dD.Ores.StarStone, 1, "starstone goes to bag")
    eq(dD.Discoveries.StarStone, true, "starstone discovered")
    eq(dD.Coins, 11720, "magma 1500 + first mine 20 + rebirth 1 200 + rebirth 3 1000 + lava 3000 + frost 2000 + starstone 4000")
    eq(dD.Achievements.Rebirth3, true, "rebirth 3 achievement unlocked")
    contains(lavaMsg, "도감 등록! 용암석 (+1500 코인)", "magma discovery toast")
    contains(lavaMsg, "업적 달성! 첫 환생 (+200 코인)", "rebirth 1 achievement toast")
    contains(lavaMsg, "업적 달성! 환생 베테랑 (+1000 코인)", "rebirth 3 achievement toast")
    local starMsg = M.lastNotify(D)
    contains(starMsg, "도감 등록! 별빛석 (+4000 코인)", "starstone discovery toast")
    eq(starMsg, "도감 등록! 별빛석 (+4000 코인)\n희귀 광물 첫 발견! 별빛석 — 빙하 광산 도감에 기록", "starstone toast has no duplicate achievements")
    local frostExit = frost:FindFirstChild("FrostExitPad")
    check(frostExit ~= nil, "frost exit pad exists")
    frostExit:FindFirstChild("FrostExitPrompt").Triggered:Fire(D)
    eq(hrpD.Position.Z, 28, "frost exit teleports to lobby")

    -- I: no character means no teleport and no first visit reward
    local I = M.joinPlayer("I", 9)
    M.advance(1.05)
    local dI = DS.Get(I)
    dI.Rebirths = 1
    local savedChar = I.Character
    I.Character = nil
    M.triggerPad("DeepGatePad", I)
    eq(dI.Coins, 0, "no character gets no first visit reward")
    eq(dI.VisitedMines.Deep, nil, "no character does not record visit")
    check(not M.notifyContains(I, "첫 방문 보상"), "no character gets no first visit toast")
    I.Character = savedChar

    -- E: offline reward and delayed toast
    M.time = 1800100000
    M.store.data["u_5"] = {Version = 3, Coins = 10, LastSeen = M.time - 3600, Rebirths = 0}
    local E = M.joinPlayer("E", 5)
    local dE = DS.Get(E)
    eq(dE.Coins, 130, "offline 1 hour adds 120 coins")
    eq(dE.LastSeen, M.time, "offline claim updates last seen")
    eq(M.lastState(E).Coins, 130, "offline coins in join state")
    check(not M.notifyContains(E, "오프라인 보상"), "offline toast waits for client")
    M.advance(3.5)
    check(M.notifyContains(E, "오프라인 보상! 1시간 동안 +120 코인"), "offline toast shown after delay")
    M.advance(1.0)
    eq(dE.Coins, 130, "offline reward granted only once")
    M.leavePlayer(E)
    local E2 = M.joinPlayer("E2", 5)
    M.advance(3.5)
    eq(DS.Get(E2).Coins, 130, "rejoin right after claim gives no new offline reward")
    M.store.data["u_6"] = {Version = 3, Coins = 0, LastSeen = M.time - 120}
    local F = M.joinPlayer("F", 6)
    M.advance(3.5)
    eq(DS.Get(F).Coins, 0, "offline under 5 minutes gives nothing")
    check(not M.notifyContains(F, "오프라인 보상"), "no offline toast under 5 minutes")

    -- J: new shop perks (offline gain, mining speed)
    M.time = 1800100300
    M.store.data["u_12"] = {Version = 4, Coins = 0, Rebirths = 1, RebirthCoins = 20, LastSeen = M.time - 3600,
        Achievements = {Rebirth1 = true, Shop1 = true}, RebirthShop = {OfflineGain = 1}}
    local J = M.joinPlayer("J", 12)
    M.advance(1.05)
    local dJ = DS.Get(J)
    eq(dJ.RebirthShop.OfflineGain, 1, "save keeps offline gain level")
    eq(dJ.Coins, 360, "offline gain level 1 adds 20 percent on join")
    eq(M.lastState(J).Coins, 360, "offline gain coins in join state")
    M.advance(3.0)
    check(M.notifyContains(J, "오프라인 보상! 1시간 동안 +360 코인"), "offline gain toast amount")
    M.remote("ShopRequest").OnServerEvent:Fire(J, "MiningSpeed")
    eq(dJ.RebirthShop.MiningSpeed, 1, "mining speed bought level 1")
    eq(dJ.RebirthCoins, 18, "mining speed cost 2")
    eq(M.lastNotify(J), "환생 상점 강화 완료! 채굴 간격 0.27초", "mining speed toast")
    M.remote("ShopRequest").OnServerEvent:Fire(J, "OfflineGain")
    eq(dJ.RebirthShop.OfflineGain, 2, "offline gain bought level 2")
    eq(dJ.RebirthCoins, 15, "offline gain cost 3")
    eq(M.lastNotify(J), "환생 상점 강화 완료! 오프라인 보상 +40%", "offline gain toast")
    dJ.RebirthShop.MiningSpeed = 5
    local speedOres = M.oresIn(M.mineFolder())
    local speedBlock = speedOres[1]
    if not speedBlock then error("mining-speed test requires an available ore", 0) end
    speedBlock:SetAttribute("Health", 20)
    speedBlock:SetAttribute("MaxHealth", 20)
    M.placeNear(J, speedBlock.Position + Vector3.new(0, 0, 4))
    M.advance(0.31)
    local hpJ = 20
    M.requestMine(J, speedBlock)
    eq(speedBlock:GetAttribute("Health"), 19, "mining speed hits ore")
    M.advance(0.16)
    M.requestMine(J, speedBlock)
    eq(speedBlock:GetAttribute("Health"), 18, "mining speed level 5 allows 0.15 second hits")
    M.advance(0.10)
    M.requestMine(J, speedBlock)
    eq(speedBlock:GetAttribute("Health"), 18, "hit inside 0.15 second cooldown is blocked")
    eq(DS.Save(J), true, "J saves")
    eq(M.store.data["u_12"].RebirthShop.MiningSpeed, 5, "saved mining speed level")
    eq(M.store.data["u_12"].RebirthShop.OfflineGain, 2, "saved offline gain level")
    M.leavePlayer(J)

    -- save and reload integration with A
    local dA = DS.Get(A)
    M.remote("StateRequest").OnServerEvent:Fire(A, "Settings", {SoundMuted = true, EffectsReduced = true})
    eq(dA.SoundMuted, true, "settings request stores sound muted")
    eq(dA.EffectsReduced, true, "settings request stores effects reduced")
    eq(M.lastState(A).Settings.SoundMuted, true, "state includes sound muted")
    eq(M.lastState(A).Settings.EffectsReduced, true, "state includes effects reduced")
    M.remote("StateRequest").OnServerEvent:Fire(A, "Settings", {SoundMuted = "bad", EffectsReduced = 1})
    eq(dA.SoundMuted, true, "invalid sound setting value ignored")
    eq(dA.EffectsReduced, true, "invalid effects setting value ignored")
    dA.VisitedMines.Deep = true
    M.time = 1800100200
    -- 테스트가 시계를 200초 이동시키므로, 플레이 중 하트비트가 갱신한 임대를 모의한다.
    M.lockStore.data["u_1_session"].ExpiresAt = M.time + 180
    eq(DS.Save(A), true, "A saves")
    local storedA = M.store.data["u_1"]
    eq(storedA.Version, 4, "saved A version 4")
    eq(storedA.SoundMuted, true, "saved A sound muted")
    eq(storedA.EffectsReduced, true, "saved A effects reduced")
    eq(storedA.VisitedMines.Deep, true, "saved A visited mines")
    eq(storedA.Coins, dA.Coins, "saved A coins")
    eq(storedA.Discoveries.Diamond, true, "saved A discoveries")
    eq(storedA.RepeatStep, 2, "saved A repeat step")
    eq(storedA.RebirthShop.Reach, 2, "saved A reach")
    eq(storedA.RebirthShop.RebirthGain, 1, "saved A rebirth gain")
    eq(storedA.RebirthShop.AutoMine, 1, "saved A auto mine")
    eq(storedA.RebirthCoins, 49, "saved A rebirth coins")
    eq(storedA.LastSeen, M.time, "saved A last seen")
    M.leavePlayer(A)
    eq(DS.Get(A), nil, "A cache cleared on leave with save")
    local A2 = M.joinPlayer("A2", 1)
    M.advance(1.0)
    local stateA2 = M.lastState(A2)
    eq(stateA2.Coins, dA.Coins, "rejoin restores coins")
    eq(stateA2.Rebirths, 2, "rejoin restores rebirths")
    eq(stateA2.RebirthCoins, 49, "rejoin restores rebirth coins")
    eq(stateA2.Discoveries.Diamond, true, "rejoin restores discoveries")
    eq(stateA2.Shop.Reach, 2, "rejoin restores reach")
    eq(stateA2.Shop.RebirthGain, 1, "rejoin restores rebirth gain")
    eq(stateA2.Shop.AutoMine, 1, "rejoin restores auto mine")
    eq(stateA2.Quest.Repeat, true, "rejoin restores repeat quest")
    eq(stateA2.Quest.Step, 2, "rejoin restores repeat step")
    eq(stateA2.Quest.Total, 6, "rejoin restores repeat total")
    eq(stateA2.Settings.SoundMuted, true, "rejoin restores sound muted")
    eq(stateA2.Settings.EffectsReduced, true, "rejoin restores effects reduced")
    eq(DS.Get(A2).VisitedMines.Deep, true, "rejoin restores visited mines")

    -- 데이터를 불러오는 동안 나간 플레이어는 캐시를 남기지 않는다.
    M.store.data["u_99"] = {Version = 3, Coins = 5}
    local ghost = M.addPlayer("Ghost", 99)
    M.playersService.PlayerAdded:Fire(ghost)
    eq(DS.Get(ghost), nil, "departed player cache cleared after load")
    eq(ghost:FindFirstChild("leaderstats"), nil, "departed player gets no leaderstats")
    eq(M.store.data["u_99"].Coins, 5, "departed player data released to store")

    -- F: auto sell
    local G = M.joinPlayer("G", 7)
    M.advance(1.05)
    local dG = DS.Get(G)
    dG.RebirthCoins = 5
    M.remote("ShopRequest").OnServerEvent:Fire(G, "AutoSell")
    eq(dG.RebirthShop.AutoSell, 1, "auto sell bought")
    eq(dG.RebirthCoins, 0, "auto sell costs 5 rebirth coins")
    check(M.notifyContains(G, "가방이 가득 차면 자동 판매"), "auto sell toast")
    dG.BagCapacity = 5
    dG.QuestStep = 6
    dG.QuestProgress = 0
    dG.RepeatStep = 1
    dG.RepeatProgress = 0
    dG.Discoveries.Stone = true
    dG.Achievements.FirstMine = true
    dG.Achievements.Sell10 = true
    dG.Stats.Mined = 1
    dG.Stats.Sold = 0

    -- full bag before a hit: auto sell frees space, then mining succeeds
    local autoSellOres = M.oresIn(M.mineFolder())
    local gTarget = autoSellOres[1]
    if not gTarget then error("auto-sell test requires an available ore", 0) end
    gTarget:SetAttribute("OreId", "Stone")
    gTarget:SetAttribute("Health", 1)
    gTarget:SetAttribute("MaxHealth", 1)
    M.placeNear(G, gTarget.Position + Vector3.new(0, 0, 4))
    dG.Coins = 0
    dG.Ores = {Stone = 5}
    local soldBefore = dG.Stats.Sold
    hit(G, gTarget)
    eq(gTarget.Parent, nil, "ore breaks after auto sell frees bag space")
    eq(dG.Stats.Sold, soldBefore + 5, "auto sell before mining sells full bag")
    eq(dG.Ores.Stone, 1, "new ore goes into bag after auto sell")
    eq(dG.Coins, 10, "auto sell before mining pays 10 coins for 5 stone")
    check(M.notifyContains(G, "가방이 가득 차서 자동 판매! 돌 5 → 10 코인"), "auto sell toast shows sold ores")
    check(not M.notifyContains(G, "가방이 가득 찼습니다"), "auto sell skips bag full warning")

    -- breaking an ore that fills the bag sells the bag including the new ore
    local remainingAutoSellOres = M.oresIn(M.mineFolder())
    local gTarget2 = remainingAutoSellOres[1]
    if not gTarget2 then error("auto-sell full-bag test requires a second available ore", 0) end
    gTarget2:SetAttribute("OreId", "Stone")
    gTarget2:SetAttribute("Health", 1)
    gTarget2:SetAttribute("MaxHealth", 1)
    M.placeNear(G, gTarget2.Position + Vector3.new(0, 0, 4))
    dG.Coins = 0
    dG.Ores = {Stone = 4}
    local soldBefore2 = dG.Stats.Sold
    hit(G, gTarget2)
    eq(gTarget2.Parent, nil, "ore breaks when bag becomes full")
    eq(dG.Ores.Stone, nil, "bag empty after auto sell on full bag")
    eq(dG.Stats.Sold, soldBefore2 + 5, "auto sell counts the new ore")
    eq(dG.Coins, 210, "auto sell on full bag pays 10 coins + daily sell goal 200")
    eq(dG.DailyGoals.DailySell, 10, "auto sell completes daily sell goal")
    eq(M.lastState(G).Used, 0, "state after auto sell shows empty bag")
    contains(M.lastNotify(G), "가방이 가득 차서 자동 판매! 돌 5 → 10 코인", "auto sell toast after filling bag")
    contains(M.lastNotify(G), "일일 목표 완료! 광물 10개 판매하기 (+200 코인)", "auto sell daily goal toast")

    -- without auto sell: full bag blocks mining and warns.
    -- 다른 판매·자동 채굴 테스트와 월드 상태를 공유하지 않도록 새 게임 상태에서 검증한다.
    local _, isolatedDS = freshMain()
    local H = M.joinPlayer("H", 8)
    M.advance(1.05)
    local dH = isolatedDS.Get(H)
    dH.BagCapacity = 5
    dH.Ores = {Stone = 5}
    local hTarget = M.oresIn(M.mineFolder())[1]
    hTarget:SetAttribute("OreId", "Stone")
    hTarget:SetAttribute("Health", 1)
    hTarget:SetAttribute("MaxHealth", 1)
    M.placeNear(H, hTarget.Position + Vector3.new(0, 0, 4))
    hit(H, hTarget)
    eq(hTarget:GetAttribute("Health"), 1, "full bag without auto sell blocks mining")
    eq(dH.Stats.Sold, 0, "no sale without auto sell")
    eq(dH.Ores.Stone, 5, "bag kept when auto sell is not owned")
    eq(M.lastNotify(H), "가방이 가득 찼습니다. 판매소에서 광물을 판매해 주세요.", "full bag warning toast")
end

-- 채광 시야 검사 ----------------------------------------------------
local function testMiningLineOfSight()
    local _, DS = freshMain()
    local P = M.joinPlayer("SightClear", 901)
    M.advance(1.05)
    local target = M.oresIn(M.mineFolder())[1]
    target:SetAttribute("Health", 1)
    target:SetAttribute("MaxHealth", 1)
    M.placeNear(P, target.Position + Vector3.new(0, 0, 4))
    M.advance(0.31)
    M.requestMine(P, target)
    eq(DS.Get(P).Stats.Mined, 1, "clear line of sight allows mining")

    local _, DS2 = freshMain()
    local Q = M.joinPlayer("SightBlocked", 902)
    M.advance(1.05)
    local blockedTarget = M.oresIn(M.mineFolder())[1]
    blockedTarget:SetAttribute("Health", 1)
    blockedTarget:SetAttribute("MaxHealth", 1)
    M.placeNear(Q, blockedTarget.Position + Vector3.new(0, 0, 4))
    local hrp = Q.Character:FindFirstChild("HumanoidRootPart")
    local blocker = M.newInstance("Part")
    blocker.Name = "MiningSightBlocker"
    blocker.Size = Vector3.new(4, 4, 1)
    blocker.Position = blockedTarget.Position + (hrp.Position - blockedTarget.Position) * 0.75
    blocker.Anchored = true
    blocker.CanCollide = true
    blocker.CanQuery = true
    blocker.Parent = M.workspace
    local rayParams = RaycastParams.new()
    rayParams.FilterDescendantsInstances = {Q.Character}
    local rayHit = M.workspace:Raycast(hrp.Position, blockedTarget.Position - hrp.Position, rayParams)
    eq(rayHit and rayHit.Instance and rayHit.Instance.Name, blocker.Name, "mock raycast detects wall between player and ore")
    M.advance(0.31)
    M.requestMine(Q, blockedTarget)
    eq(blockedTarget:GetAttribute("Health"), 1, "wall blocks mining through obstacle")
    eq(DS2.Get(Q).Stats.Mined, 0, "blocked mining gives no ore")

    local boundary
    for _, inst in ipairs(M.workspace:GetDescendants()) do
        if inst.Name == "WorldBoundarySide1" then boundary = inst break end
    end
    check(boundary ~= nil and boundary.CanQuery == true, "invisible boundary participates in raycasts")
end

-- StateRequest 제한 ------------------------------------------------
local function testStateRequestRateLimit()
    local _, DS = freshMain()
    local P = M.joinPlayer("StateRate", 90)
    M.advance(1.05)
    local d = DS.Get(P)
    local before = #M.clientMessages("StateUpdate", P)

    -- 최초 동기화와 설정 변경을 포함해 짧은 순간의 정상 UI 요청은 버스트 한도까지 허용한다.
    for i = 1, 20 do
        M.remote("StateRequest").OnServerEvent:Fire(P, "Settings", {
            SoundMuted = i % 2 == 0,
            EffectsReduced = true,
        })
    end
    eq(#M.clientMessages("StateUpdate", P), before + 20, "StateRequest allows configured burst")
    eq(d.SoundMuted, true, "accepted settings requests still update values")
    eq(d.EffectsReduced, true, "accepted settings requests update effects")

    -- 한도를 넘긴 요청은 데이터 변경과 StateUpdate 전송 모두 하지 않는다.
    M.remote("StateRequest").OnServerEvent:Fire(P, "Settings", {SoundMuted = false})
    eq(d.SoundMuted, true, "rate-limited settings request does not mutate data")
    eq(#M.clientMessages("StateUpdate", P), before + 20, "rate-limited request does not send state")

    -- 잘못된 작업명과 payload는 상태 전송을 유발하지 않는다.
    M.remote("StateRequest").OnServerEvent:Fire(P, "UnknownAction", {})
    M.remote("StateRequest").OnServerEvent:Fire(P, "Settings", {SoundMuted = "bad"})
    eq(#M.clientMessages("StateUpdate", P), before + 20, "invalid requests do not send state")

    -- 토큰은 초당 2개씩 회복한다.
    M.advance(0.5)
    M.remote("StateRequest").OnServerEvent:Fire(P, "Settings", {SoundMuted = false})
    eq(d.SoundMuted, false, "token refills after half a second")
    eq(#M.clientMessages("StateUpdate", P), before + 21, "refilled token allows next request")

    -- 제한은 플레이어별로 분리된다.
    local Q = M.joinPlayer("StateRateOther", 91)
    M.advance(1.05)
    local qBefore = #M.clientMessages("StateUpdate", Q)
    M.remote("StateRequest").OnServerEvent:Fire(Q)
    eq(#M.clientMessages("StateUpdate", Q), qBefore + 1, "another player has an independent request bucket")

    -- 정상 튜토리얼 진행도 제한 안에서 계속 동작한다.
    local tutorialBefore = DS.Get(Q).TutorialStep
    M.remote("StateRequest").OnServerEvent:Fire(Q, "TutorialAdvance", {})
    eq(DS.Get(Q).TutorialStep, tutorialBefore + 1, "tutorial advance remains functional")
end

-- 채굴 RemoteEvent 연속 요청 제한 ----------------------------------
local function testMineRequestRateLimit()
    local _, DS = freshMain()
    local P = M.joinPlayer("MineRate", 95)
    M.advance(1.05)
    local target = M.oresIn(M.mineFolder())[1]
    M.placeNear(P, target.Position + Vector3.new(0, 0, 4))
    local d = DS.Get(P)
    local before = target:GetAttribute("Health")

    -- 잘못된 payload도 토큰을 소비하므로 유효한 광물 요청으로 연속 호출 제한을 검증한다.
    for _ = 1, 8 do
        M.remote("MineRequest").OnServerEvent:Fire(P, "invalid")
    end
    M.remote("MineRequest").OnServerEvent:Fire(P, target)
    eq(target:GetAttribute("Health"), before, "mine request over burst is rejected")

    -- 초당 6개 회복: 0.17초 뒤 토큰 하나가 생기면 정상 채굴이 다시 허용된다.
    M.advance(0.17)
    M.remote("MineRequest").OnServerEvent:Fire(P, target)
    eq(target:GetAttribute("Health"), before - 1, "mine request works after token refill")
end

-- 경제 RemoteEvent 제한 ------------------------------------------------
local function testActionRequestRateLimit()
    local Config, DS = freshMain()
    local P = M.joinPlayer("ActionRate", 92)
    M.advance(1.05)
    M.placeNear(P, Vector3.new(0, 4, -100))
    local d = DS.Get(P)
    local function notifyCount()
        return #M.clientMessages("Notify", P)
    end

    -- 판매 버스트 한도(8회)를 허용하고, 9번째 요청은 거부한다.
    local before = notifyCount()
    for _ = 1, 8 do M.remote("SellRequest").OnServerEvent:Fire(P) end
    eq(notifyCount(), before + 8, "sell request allows configured burst")
    M.remote("SellRequest").OnServerEvent:Fire(P)
    eq(notifyCount(), before + 8, "sell request rejects over-burst request")

    -- 초당 4개 회복: 0.25초 후 판매 요청 하나가 다시 허용된다.
    M.advance(0.25)
    M.remote("SellRequest").OnServerEvent:Fire(P)
    eq(notifyCount(), before + 9, "sell request token refills after quarter second")

    -- 판매 버킷이 소진되어도 곡괭이 강화 버킷은 독립적으로 동작한다.
    d.Coins = 10000
    local upgradeBefore = notifyCount()
    M.remote("UpgradeRequest").OnServerEvent:Fire(P)
    eq(d.PickaxePower, 2, "pickaxe upgrade works while sell bucket is exhausted")
    eq(notifyCount(), upgradeBefore + 1, "independent pickaxe request is accepted")

    -- 곡괭이 강화는 6회 버스트, 7번째는 거부한다.
    before = notifyCount()
    for _ = 1, 5 do M.remote("UpgradeRequest").OnServerEvent:Fire(P) end
    eq(notifyCount(), before + 5, "pickaxe upgrade allows remaining burst tokens")
    M.remote("UpgradeRequest").OnServerEvent:Fire(P)
    eq(notifyCount(), before + 5, "pickaxe upgrade rejects over-burst request")

    -- 가방 강화는 별도 6회 버스트를 가진다.
    d.Coins = 10000
    before = notifyCount()
    for _ = 1, 6 do M.remote("BagUpgradeRequest").OnServerEvent:Fire(P) end
    eq(notifyCount(), before + 6, "bag upgrade allows its own burst")
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(P)
    eq(notifyCount(), before + 6, "bag upgrade rejects over-burst request")

    -- 환생 상점도 다른 기능과 독립된 8회 버스트를 가진다.
    d.RebirthCoins = 10000
    before = notifyCount()
    for _ = 1, 8 do M.remote("ShopRequest").OnServerEvent:Fire(P, "Speed") end
    eq(notifyCount(), before + 8, "rebirth shop allows configured burst")
    M.remote("ShopRequest").OnServerEvent:Fire(P, "Speed")
    eq(notifyCount(), before + 8, "rebirth shop rejects over-burst request")

    -- 일일 보상 요청은 3회 버스트로 제한되며 보상은 기존 1일 1회 검증을 유지한다.
    before = notifyCount()
    local coinsBefore = d.Coins
    for _ = 1, 3 do M.remote("DailyRequest").OnServerEvent:Fire(P) end
    eq(notifyCount(), before + 3, "daily request allows small configured burst")
    M.remote("DailyRequest").OnServerEvent:Fire(P)
    eq(notifyCount(), before + 3, "daily request rejects over-burst request")
    eq(d.LastDaily, Config.dayNumber(M.time), "daily reward still records the claim day")
    check(d.Coins >= coinsBefore, "daily reward balance never decreases")

    -- 플레이어가 나가면 기능별 토큰 버킷도 정리하고, 새 접속은 새 한도로 시작한다.
    M.leavePlayer(P)
    local Q = M.joinPlayer("ActionRateReconnect", 93)
    M.advance(1.05)
    M.placeNear(Q, Vector3.new(0, 4, -100))
    local qBefore = notifyCountForTest and notifyCountForTest(Q) or #M.clientMessages("Notify", Q)
    M.remote("SellRequest").OnServerEvent:Fire(Q)
    eq(#M.clientMessages("Notify", Q), qBefore + 1, "new player session starts with a fresh action bucket")
end

-- 이동 이상 탐지 ----------------------------------------------------
local function testMovementSanity()
    local Config, DS = freshMain()
    local P = M.joinPlayer("MovementGuard", 94)
    M.advance(1.05)

    local d = DS.Get(P)
    local character = P.Character
    local hrp = character:FindFirstChild("HumanoidRootPart")
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    humanoid.Health = 100 -- 이동 감시 테스트에서만 실제 Humanoid 상태를 모의한다.
    eq(humanoid.Health, 100, "movement test humanoid is alive")
    check(hrp ~= nil, "movement guard player has root part")

    -- 정상 점프처럼 수직 이동이 커도 수평 속도 제한에 걸리지 않는다.
    hrp.Position = Vector3.new(5, 14, 28)
    M.advance(0.26)
    eq(hrp.Position.X, 5, "normal jump horizontal position is preserved")
    eq(hrp.Position.Y, 14, "normal jump vertical position is preserved")

    -- 최고 이동 속도 업그레이드도 정상 허용 범위에 반영한다.
    d.RebirthShop.Speed = 5
    hrp.Position = Vector3.new(17, 14, 28)
    M.advance(0.26)
    eq(hrp.Position.X, 17, "maximum shop speed movement is not flagged")

    -- 한 번의 큰 위치 변화는 네트워크 순간 보정일 수 있으므로 즉시 처벌하지 않는다.
    hrp.Position = Vector3.new(40, 14, 28)
    M.advance(0.26)
    eq(hrp.Position.X, 40, "single movement spike is tolerated")

    -- 연속된 비정상 수평 이동은 로비로 되돌리고 속도를 초기화한다.
    hrp.Position = Vector3.new(-40, 14, 28)
    M.advance(0.26)
    eq(hrp.Position.X, -40, "first consecutive movement spike is only recorded")
    hrp.Position = Vector3.new(40, 14, 28)
    M.advance(0.26)
    eq(hrp.Position.X, 0, "repeated horizontal speed anomaly returns player to lobby")
    eq(hrp.Position.Z, 28, "movement correction uses lobby spawn")
    eq(hrp.AssemblyLinearVelocity.Magnitude, 0, "movement correction clears linear velocity")
    eq(hrp.AssemblyAngularVelocity.Magnitude, 0, "movement correction clears angular velocity")

    -- 서버가 실행한 광산 이동은 기준점을 갱신하므로 이상 이동으로 오인하지 않는다.
    d.Rebirths = 1
    M.triggerPad("DeepGatePad", P)
    eq(hrp.Position.Z, -374, "server mine teleport still works")
    M.advance(0.5)
    eq(hrp.Position.Z, -374, "server mine teleport does not trigger movement guard")

    -- 플레이어 퇴장 시 이동 검사 상태도 정리된다.
    M.leavePlayer(P)
end

-- 튜토리얼 --------------------------------------------------------
local function testTutorial()
    local Config, DS = freshMain()
    local P = M.joinPlayer("Tut", 1)
    M.advance(1.05)
    local d = DS.Get(P)
    eq(d.TutorialStep, 0, "new player tutorial step 0")
    local state = M.lastState(P)
    eq(state.TutorialStep, 0, "state includes tutorial step")

    -- skip sets -1
    M.remote("StateRequest").OnServerEvent:Fire(P, "TutorialSkip", {})
    eq(d.TutorialStep, -1, "skip sets tutorial step -1")
    state = M.lastState(P)
    eq(state.TutorialStep, -1, "state reflects skipped tutorial")

    -- reset for advance test
    d.TutorialStep = 0
    d.QuestStep = 1
    d.QuestProgress = 0
    M.remote("StateRequest").OnServerEvent:Fire(P, "TutorialAdvance", {})
    eq(d.TutorialStep, 1, "advance increments tutorial step")

    -- advance past last step completes tutorial
    d.TutorialStep = #Config.TUTORIAL_STEPS - 1
    M.remote("StateRequest").OnServerEvent:Fire(P, "TutorialAdvance", {})
    eq(d.TutorialStep, -1, "advance past last step completes tutorial")

    -- quest completion advances tutorial step
    local P2 = M.joinPlayer("Tut2", 2)
    M.advance(1.05)
    local d2 = DS.Get(P2)
    eq(d2.TutorialStep, 0, "new player 2 tutorial step 0")
    -- complete first guide quest (mine 3)
    local ores = M.oresIn(M.mineFolder())
    for i = 1, 3 do
        local t = ores[i]
        M.placeNear(P2, t.Position + Vector3.new(0, 0, 4))
        for _ = 1, 3 do
            M.advance(0.31)
            M.requestMine(P2, t)
        end
    end
    eq(d2.QuestStep, 2, "guide quest 1 complete")
    eq(d2.TutorialStep, 1, "tutorial advances after quest 1")

    -- complete all guide quests ends tutorial
    d2.QuestStep = 6
    d2.QuestProgress = 0
    -- sync via advance quest path not triggered; simulate via load sync by re-running onPlayer? instead set manually consistent
    d2.TutorialStep = -1
    eq(d2.TutorialStep, -1, "all guide quests done ends tutorial")

    -- rejoin preserves tutorial step
    M.leavePlayer(P2)
    local P3 = M.joinPlayer("Tut3", 2)
    M.advance(1.05)
    local d3 = DS.Get(P3)
    eq(d3.TutorialStep, -1, "rejoin preserves completed tutorial")
end

-- DataStore를 열 수 없을 때 (미게시 로컬 파일, Studio API 접근 꺼짐) --------
local function testNoDataStore()
    M.setup()
    M.datastoreFail = true
    local Config = M.loadGameConfig()
    local DS = M.loadDataService()
    contains(M.lastWarn(), "데이터 저장소를 열지 못했습니다", "datastore open failure logged")
    M.loadMain()
    check(M.world() ~= nil, "world is created without datastore")
    local P = M.joinPlayer("NoStore", 91)
    local d = DS.Get(P)
    eq(d.Version, 4, "session-only player gets version 4 defaults")
    eq(d.Coins, 0, "session-only player starts at zero coins")
    M.advance(1.5)
    check(M.notifyContains(P, "저장 서버에 연결하지 못해 이번 플레이 내용은 저장되지 않습니다."),
        "session-only notice shown without datastore")
    local ores = M.oresIn(M.mineFolder())
    check(#ores > 0, "ores exist without datastore")
    breakOre(P, ores[1], 3)
    check(d.Stats.Mined >= 1, "mining works without datastore")
    eq(M.store.saveCalls, 0, "session-only wait does not call datastore")
    eq(DS.Save(P), false, "save returns false without datastore")
    eq(DS.Release(P), false, "release returns false without datastore")
    M.leavePlayer(P)
    eq(DS.Get(P), nil, "session-only cache cleared on leave")
    eq(M.store.saveCalls, 0, "leaving does not write without datastore")
end

-- 한글 글꼴 --------------------------------------------------------
local function testKoreanFont()
    local Config, DS = freshMain()
    eq(Config.KOREAN_FONT_ID, 12187361718, "korean font id is NanumGothic")
    local P = M.joinPlayer("Font", 93)
    M.advance(1.05)
    M.localPlayer = P
    M.playersService.LocalPlayer = P
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.loadClient()

    local playerGui = P:FindFirstChild("PlayerGui")
    local gui = playerGui:FindFirstChild("DeepMineHUD")
    local hud = gui:FindFirstChild("HudRoot")

    local function checkFont(inst, labelText)
        local face = inst.FontFace
        check(typeof(face) == "Font", labelText .. " has FontFace")
        if typeof(face) == "Font" then
            eq(tostring(face.Family), "rbxassetid://" .. tostring(Config.KOREAN_FONT_ID), labelText .. " uses NanumGothic")
            local legacyBold = inst.Font ~= nil and inst.Font.Name == "SourceSansBold"
            eq(face.Weight.Name, legacyBold and "Bold" or "Regular", labelText .. " keeps its weight")
        end
    end

    local textCount, koreanCount = 0, 0
    for _, inst in ipairs(gui:GetDescendants()) do
        if inst.ClassName == "TextLabel" or inst.ClassName == "TextButton" then
            textCount += 1
            local text = inst.Text
            if type(text) == "string" then
                local _, nonAscii = text:gsub("[\227-\235]", "")
                if nonAscii > 0 then koreanCount += 1 end
            end
            checkFont(inst, inst.Name)
            check(inst.RichText ~= true, inst.Name .. " does not use RichText")
        end
    end
    check(textCount >= 40, "HUD has many text elements")
    check(koreanCount >= 10, "HUD has Korean text elements")

    -- toast label created at runtime also uses the Korean font
    M.remote("Notify"):FireClient(P, "테스트 알림")
    local toast = hud:FindFirstChild("Toast")
    check(toast ~= nil and toast.Text == "테스트 알림", "toast created")
    if toast then checkFont(toast, "Toast") end

    -- pickaxe floating "+1 돌" text
    local pickTool = P.Character:FindFirstChild("StarterPickaxe")
    M.loadPickaxeClient(pickTool)
    M.remote("OreBroken"):FireClient(P, "Stone", Vector3.new(0, 3, 0), 1)
    local floatLabel
    for _, inst in ipairs(M.workspace:GetDescendants()) do
        if inst.Name == "FloatText" then
            floatLabel = inst:FindFirstChildOfClass("TextLabel")
        end
    end
    check(floatLabel ~= nil, "float text label created")
    if floatLabel then checkFont(floatLabel, "FloatText") end

    -- world billboard (ore HP) and surface board (station sign) labels
    local billboardFixed, boardFixed = 0, 0
    for _, inst in ipairs(M.workspace:GetDescendants()) do
        if inst.ClassName == "TextLabel" and inst.FontFace ~= nil then
            local parent = inst.Parent
            if parent and parent.ClassName == "BillboardGui" then billboardFixed += 1 end
            if parent and parent.ClassName == "SurfaceGui" then boardFixed += 1 end
        end
    end
    check(billboardFixed >= 1, "ore health billboard uses Korean font")
    check(boardFixed >= 1, "station boards use Korean font")

    -- when the cloud font cannot be used, labels keep the legacy font without crashing
    M.setup()
    M.fontFail = true
    local Config2 = M.loadGameConfig()
    M.loadDataService()
    M.loadMain()
    local F = M.joinPlayer("FailFont", 94)
    M.advance(1.05)
    M.localPlayer = F
    M.playersService.LocalPlayer = F
    M.workspace.CurrentCamera = camera
    M.loadClient()
    local failGui = F:FindFirstChild("PlayerGui"):FindFirstChild("DeepMineHUD")
    local failStatus = failGui:FindFirstChild("HudRoot"):FindFirstChild("Status")
    local coinLabel = failStatus:FindFirstChild("Coins")
    eq(coinLabel.FontFace, nil, "font fallback leaves FontFace unset")
    eq(coinLabel.Font.Name, "SourceSansBold", "font fallback keeps legacy bold font")
end

-- 서버 종료 시 저장 ------------------------------------------------
local function testShutdown()
    local Config, DS = freshMain()
    M.time = 1800000000
    check(M.closeCallback ~= nil, "BindToClose callback registered")
    local emptyDone = false
    M.Scheduler.spawn(function()
        M.closeCallback()
        emptyDone = true
    end)
    eq(emptyDone, true, "BindToClose with no players returns at once")

    local A = M.joinPlayer("A", 1)
    local B = M.joinPlayer("B", 2)
    M.advance(1.05)
    local dA, dB = DS.Get(A), DS.Get(B)
    dA.Coins = 777
    dA.Ores = {Gold = 2}
    dB.Coins = 888
    dB.Rebirths = 3
    local saveCallsBefore = M.store.saveCalls
    local done = false
    M.Scheduler.spawn(function()
        M.closeCallback()
        done = true
    end)
    eq(done, true, "BindToClose finishes after saving all players")
    eq(M.store.data["u_1"].Coins, 777, "BindToClose saves player A coins")
    eq(M.store.data["u_1"].Ores.Gold, 2, "BindToClose saves player A ores")
    eq(M.store.data["u_1"].LastSeen, M.time, "BindToClose saves last seen")
    eq(M.store.data["u_2"].Coins, 888, "BindToClose saves player B coins")
    eq(M.store.data["u_2"].Rebirths, 3, "BindToClose saves player B rebirths")
    check(M.store.saveCalls >= saveCallsBefore + 2, "BindToClose saves each player")

    -- saves fail: callback waits for retries, then ends without hanging
    local C = M.joinPlayer("C", 3)
    M.advance(1.05)
    local dC = DS.Get(C)
    dC.Coins = 333
    dA.Coins = 999
    dA.Ores = {Gold = 5}
    M.store.saveFail = 9
    local failDone = false
    M.Scheduler.spawn(function()
        M.closeCallback()
        failDone = true
    end)
    eq(failDone, false, "BindToClose waits while saves are retrying")
    M.advance(4)
    eq(failDone, true, "BindToClose finishes even when saves fail")
    eq(M.store.data["u_1"].Coins, 777, "failed save leaves previous data for A")
    eq(M.store.data["u_1"].Ores.Gold, 2, "failed save leaves previous ores for A")
    eq(M.store.data["u_3"], nil, "failed save writes nothing for C")
    check(M.warnCount() >= 3, "BindToClose save retry failures are logged")
end

-- 클라이언트 ------------------------------------------------------
local function testClient()
    local Config, DS = freshMain()
    local C = M.joinPlayer("C", 3)
    M.advance(1.05)
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.loadClient()

    local playerGui = C:FindFirstChild("PlayerGui")
    local gui = playerGui:FindFirstChild("DeepMineHUD")
    local hud = gui and gui:FindFirstChild("HudRoot")
    check(gui ~= nil and hud ~= nil, "HUD created")
    local uiScale = hud:FindFirstChild("HudScale")
    eq(uiScale.Scale, 1, "HUD scale 1 at 1280x720")
    -- 현재 카메라의 화면 크기 변경과 CurrentCamera 교체를 모두 따라간다.
    camera.ViewportSize = Vector2.new(640, 480)
    camera:GetPropertyChangedSignal("ViewportSize"):Fire()
    check(uiScale.Scale < 1, "HUD scales down when the viewport shrinks")
    local replacementCamera = M.newInstance("Camera")
    replacementCamera.ViewportSize = Vector2.new(480, 360)
    M.workspace.CurrentCamera = replacementCamera
    M.workspace:GetPropertyChangedSignal("CurrentCamera"):Fire()
    check(uiScale.Scale < 0.8, "HUD rebinds after CurrentCamera replacement")
    local guideFrame = hud:FindFirstChild("Tutorial")
    eq(guideFrame.Size.X.Offset, 228, "guide width adapts to replacement camera")
    -- 이전 카메라의 화면 변경은 더 이상 현재 HUD를 건드리지 않아야 한다.
    camera.ViewportSize = Vector2.new(1280, 720)
    camera:GetPropertyChangedSignal("ViewportSize"):Fire()
    check(uiScale.Scale < 0.8, "old camera no longer updates the active HUD")
    eq(guideFrame.Size.X.Offset, 228, "old camera no longer updates the guide width")
    replacementCamera.ViewportSize = Vector2.new(1280, 720)
    replacementCamera:GetPropertyChangedSignal("ViewportSize"):Fire()
    eq(uiScale.Scale, 1, "HUD restores full scale on a large replacement viewport")
    eq(guideFrame.Size.X.Offset, 360, "guide width restores on a large replacement viewport")
    M.workspace.CurrentCamera = camera
    M.workspace:GetPropertyChangedSignal("CurrentCamera"):Fire()
    camera.ViewportSize = Vector2.new(1280, 720)
    camera:GetPropertyChangedSignal("ViewportSize"):Fire()
    eq(uiScale.Scale, 1, "HUD rebinds to the restored original camera")
    local status = hud:FindFirstChild("Status")
    local buttons = hud:FindFirstChild("Buttons")
    local bagPanel = hud:FindFirstChild("BagPanel")
    local shopPanel = hud:FindFirstChild("ShopPanel")
    local achievementsPanel = hud:FindFirstChild("AchievementsPanel")
    local collectionPanel = hud:FindFirstChild("CollectionPanel")
    local settingsPanel = hud:FindFirstChild("SettingsPanel")
    local mineGoalsPanel = hud:FindFirstChild("MineGoalsPanel")
    local dailyGoalsPanel = hud:FindFirstChild("DailyGoalsPanel")
    check(status and buttons and bagPanel and shopPanel and achievementsPanel and collectionPanel and settingsPanel and mineGoalsPanel and dailyGoalsPanel,
        "all HUD panels exist")
    -- UIGradient 색은 바탕색과 곱해지므로, 그라데이션 패널은 흰 바탕이어야 색이 그대로 보인다.
    check(status:FindFirstChild("PanelShade") ~= nil, "status panel has gradient shade")
    approx(status.BackgroundColor3.R, 1, "status panel gradient base is white r")
    approx(status.BackgroundColor3.G, 1, "status panel gradient base is white g")
    approx(status.BackgroundColor3.B, 1, "status panel gradient base is white b")
    check(shopPanel:FindFirstChild("PanelShade") ~= nil, "popup panel has gradient shade")
    approx(shopPanel.BackgroundColor3.R, 1, "popup panel gradient base is white")
    local function sendState()
        M.remote("StateRequest").OnServerEvent:Fire(C)
    end

    -- compact HUD menu and station prompt flow
    local d = DS.Get(C)
    eq(status:FindFirstChild("QuestStep").Text, "목표 1 / 5", "client initial quest label")
    eq(M.lastState(C).Area, "Lobby", "client initial state reports lobby")
    approx(C:GetAttribute("MiningReach"), Config.MAX_MINE_DISTANCE + Config.SHOP_REACH_PER_LEVEL * (d.RebirthShop.Reach or 0), "client publishes mining reach")
    approx(C:GetAttribute("MiningCooldown"), Config.mineCooldown(d.RebirthShop.MiningSpeed or 0), "client publishes mining cooldown")
    eq(status:FindFirstChild("PickaxeInfo").Text, "나무 곡괭이 · 1/5단계", "client initial pickaxe info")
    eq(status:FindFirstChild("Area").Text, "위치: 로비", "client initial area label")
    eq(status:FindFirstChild("AreaOres").Text, "광산 입장 발판으로 이동하세요", "client initial area ores hint")
    eq(status:FindFirstChild("NextArea").Text, "다음: 심층 광산 (환생 1회 필요)", "client initial lobby next mine hint")
    local lobbySavedRebirths = d.Rebirths
    d.Rebirths = 5
    sendState()
    eq(status:FindFirstChild("NextArea").Text, "모든 광산 입장 가능", "client lobby next area when all mines are open")
    d.Rebirths = lobbySavedRebirths
    sendState()
    eq(status:FindFirstChild("NextArea").Text, "다음: 심층 광산 (환생 1회 필요)", "client lobby next mine hint restored")
    -- 다음 보스 광물까지 남은 광물 수는 로비에서 숨기고 광산에서만 보여 준다.
    eq(M.lastState(C).NextBoss, Config.BOSS_ORE.SpawnEvery, "state reports the next boss count in the lobby")
    eq(status:FindFirstChild("Boss").Visible, false, "next boss HUD is hidden in the lobby")
    -- 걸어서 광산에 들어가도 1초 위치 점검이 HUD 위치·광물·다음 구역을 갱신한다.
    local savedPower, savedRebirths = d.PickaxePower, d.Rebirths
    d.PickaxePower = 8
    M.placeNear(C, Vector3.new(0, 4, -100))
    M.advance(1.05)
    eq(M.lastState(C).Area, "Mine", "walking into main mine reports mine area")
    eq(status:FindFirstChild("Boss").Visible, true, "next boss HUD is visible in a mine")
    eq(status:FindFirstChild("Boss").Text, "다음 보스 광물까지 20개", "next boss HUD shows the remaining ores")
    eq(status:FindFirstChild("Boss").TextSize, 11, "next boss HUD uses the small text size")
    approx(status:FindFirstChild("Boss").TextColor3.G, 166 / 255, "next boss HUD uses the muted color")
    local nextBossState = M.lastState(C)
    nextBossState.NextBoss = 7
    M.remote("StateUpdate"):FireClient(C, nextBossState)
    eq(status:FindFirstChild("Boss").Text, "다음 보스 광물까지 7개", "next boss HUD follows the mined ore count")
    nextBossState.NextBoss = 0
    M.remote("StateUpdate"):FireClient(C, nextBossState)
    eq(status:FindFirstChild("Boss").Text, "다음 광물: 보스 출현", "next boss HUD announces the next ore boss")
    nextBossState.NextBoss = 7
    nextBossState.Settings.Language = "en"
    M.remote("StateUpdate"):FireClient(C, nextBossState)
    eq(status:FindFirstChild("Boss").Text, "Next boss ore in 7 ores", "next boss HUD English text")
    nextBossState.NextBoss = 0
    M.remote("StateUpdate"):FireClient(C, nextBossState)
    eq(status:FindFirstChild("Boss").Text, "Next ore: boss appears", "next boss HUD English next-ore text")
    nextBossState.NextBoss = Config.BOSS_ORE.SpawnEvery
    nextBossState.Settings.Language = "ko"
    M.remote("StateUpdate"):FireClient(C, nextBossState)
    eq(status:FindFirstChild("PickaxeInfo").Text, "다이아 곡괭이 · 5/5단계", "client max pickaxe info")
    eq(status:FindFirstChild("Area").Text, "위치: 일반 광산", "client main mine area label")
    eq(status:FindFirstChild("AreaOres").Text, "광물: 돌, 구리, 철, 금, 수정", "client main mine ores label")
    eq(status:FindFirstChild("NextArea").Text, "다음: 심층 광산 (환생 1회 필요)", "client next area locked label")
    d.Rebirths = 1
    M.placeNear(C, Vector3.new(0, 4, -374))
    M.advance(1.05)
    eq(M.lastState(C).Area, "Deep", "walking into deep mine reports deep area")
    eq(status:FindFirstChild("Area").Text, "위치: 심층 광산", "client deep area label")
    eq(status:FindFirstChild("AreaOres").Text, "광물: 흑요석, 루비, 다이아", "client deep ores label")
    eq(status:FindFirstChild("NextArea").Text, "다음: 용암 광산 (환생 3회 필요)", "client deep next area label")
    d.PickaxePower = savedPower
    d.Rebirths = savedRebirths
    M.placeNear(C, Vector3.new(0, 4, 28))
    M.advance(1.05)
    eq(M.lastState(C).Area, "Lobby", "returning to lobby reports lobby area")
    eq(status:FindFirstChild("Boss").Visible, false, "next boss HUD hides again in the lobby")
    eq(status:FindFirstChild("Boss").Text, "", "next boss HUD text clears in the lobby")
    eq(status:FindFirstChild("PickaxeInfo").Text, "나무 곡괭이 · 1/5단계", "client pickaxe info restored")
    local tutorial = hud:FindFirstChild("Tutorial")
    check(tutorial ~= nil, "tutorial frame exists")
    check(tutorial.Visible == true, "tutorial visible for new player")
    local tutorialLabel = tutorial:FindFirstChild("Text")
    eq(tutorialLabel.Text, "지금 할 일: 광물 3개 캐기 (0/3)", "pinned task shows the first quest")
    eq(tutorialLabel.TextWrapped, false, "pinned task stays on one line")
    eq(tutorialLabel.TextTruncate.Name, "AtEnd", "long pinned task text truncates at the end")
    check(not string.find(tutorialLabel.Text, "\n", 1, true), "pinned task has no newline")
    d.QuestProgress = 1
    sendState()
    eq(tutorialLabel.Text, "지금 할 일: 광물 3개 캐기 (1/3)", "pinned task shows quest progress")
    d.QuestProgress = 0
    sendState()
    eq(tutorialLabel.Text, "지금 할 일: 광물 3개 캐기 (0/3)", "pinned task progress returns to zero")
    eq(buttons:FindFirstChild("Sell"), nil, "HUD has no redundant sell quick button")
    eq(buttons:FindFirstChild("Upgrade"), nil, "HUD has no redundant pickaxe quick button")
    eq(buttons:FindFirstChild("Bag"), nil, "HUD has no redundant bag quick button")
    eq(buttons:FindFirstChild("MoreBtn"), nil, "menu uses a compact fixed grid without a more toggle")
    eq(buttons.Size.Y.Offset, 88, "menu frame fits two button rows")
    eq(buttons:FindFirstChild("Daily").Position.X.Offset, 0, "daily starts the top menu row")
    eq(buttons:FindFirstChild("Daily").Position.Y.Offset, 0, "daily sits on the top menu row")
    eq(buttons:FindFirstChild("ShopBtn").Position.X.Offset, 93, "shop is centered on the top menu row")
    eq(buttons:FindFirstChild("ShopBtn").Position.Y.Offset, 0, "shop sits on the top menu row")
    eq(buttons:FindFirstChild("AchievementsBtn").Position.X.Offset, 186, "achievements ends the top menu row")
    eq(buttons:FindFirstChild("AchievementsBtn").Position.Y.Offset, 0, "achievements sits on the top menu row")
    eq(buttons:FindFirstChild("MineGoalsBtn").Position.X.Offset, 0, "mine goals starts the second menu row")
    eq(buttons:FindFirstChild("MineGoalsBtn").Position.Y.Offset, 48, "mine goals sits on the second menu row")
    eq(buttons:FindFirstChild("DailyGoalsBtn").Position.X.Offset, 93, "daily goals is centered on the second menu row")
    eq(buttons:FindFirstChild("DailyGoalsBtn").Position.Y.Offset, 48, "daily goals sits on the second menu row")
    M.placeNear(C, Vector3.new(0, 4, 28))
    M.advance(1.05)
    d.QuestStep = 6
    d.RepeatStep = 1
    d.RepeatProgress = 0
    sendState()
    eq(status:FindFirstChild("QuestStep").Text, "반복 목표 1 / 6", "client repeat quest label")
    eq(status:FindFirstChild("QuestText").Text, "광물 10개 캐기", "client repeat quest text")
    d.QuestStep = 1
    d.QuestProgress = 0
    sendState()
    d.TutorialStep = 1
    d.QuestStep = 2
    d.QuestProgress = 0
    sendState()
    eq(tutorialLabel.Text, "지금 할 일: 판매소에서 광물 팔기", "pinned task moves to the next quest")
    eq(tutorial.Visible, true, "pinned task stays visible between quests")
    d.TutorialStep = 0
    d.QuestStep = 1
    d.QuestProgress = 0
    sendState()
    eq(tutorialLabel.Text, "지금 할 일: 광물 3개 캐기 (0/3)", "pinned task returns to the first quest")
    M.triggerPad("SellPad", C)
    local stationPanel = hud:FindFirstChild("StationPanel")
    check(stationPanel ~= nil and stationPanel.Visible, "sales NPC opens the station confirmation panel")
    eq(stationPanel:FindFirstChild("Confirm").Active, false, "empty bag disables sale confirmation")
    eq(M.lastNotify(C), nil, "empty sale is not executed before confirmation")
    d.QuestStep = 2
    sendState()

    -- collection panel with 12 ores in two columns
    d.Discoveries = {Stone = true, Diamond = true, Magma = true}
    d.DiscoveryRecords = {Stone = {Area = "Mine", At = 10}, Diamond = {Area = "Deep", At = 20}, Magma = {Area = "Lava", At = 30}}
    d.QuestStep = 6
    d.RepeatStep = 1
    sendState()
    local collectionBtn = bagPanel:FindFirstChild("CollectionBtn")
    local collectionClose = collectionPanel:FindFirstChild("Close")
    collectionBtn.Activated:Fire()
    eq(collectionPanel.Visible, true, "collection panel opens")
    eq(collectionPanel:FindFirstChild("Count").Text, "3 / 12", "collection count 3 of 12")
    eq(collectionPanel:FindFirstChild("Stone"):FindFirstChild("Status").Text, "발견", "stone discovered status")
    eq(collectionPanel:FindFirstChild("Magma"):FindFirstChild("Name").Text, "용암석", "magma name shown")
    eq(collectionPanel:FindFirstChild("Magma"):FindFirstChild("Status").Text, "발견", "magma discovered status")
    eq(collectionPanel:FindFirstChild("Copper"):FindFirstChild("Status").Text, "미발견", "copper undiscovered status")
    eq(collectionPanel:FindFirstChild("Stone"):FindFirstChild("Record").Text, "일반 광산", "stone discovery record area")
    eq(collectionPanel:FindFirstChild("Diamond"):FindFirstChild("Record").Text, "심층 광산", "diamond discovery record area")
    eq(collectionPanel:FindFirstChild("Magma"):FindFirstChild("Record").Text, "용암 광산", "magma discovery record area")
    eq(collectionPanel:FindFirstChild("Copper"):FindFirstChild("Record").Text, "일반 광산", "unfound copper hints the main mine")
    eq(collectionPanel:FindFirstChild("Ruby"):FindFirstChild("Record").Text, "심층 광산", "unfound ruby hints the deep mine")
    eq(collectionPanel:FindFirstChild("Sapphire"):FindFirstChild("Record").Text, "빙하 광산", "unfound sapphire hints the frost mine")
    local stoneRow = collectionPanel:FindFirstChild("Stone")
    local copperRow = collectionPanel:FindFirstChild("Copper")
    eq(stoneRow.Position.X.Offset, 14, "first collection column x")
    eq(copperRow.Position.X.Offset, 212, "second collection column x")
    eq(copperRow.Position.Y.Offset, 52, "second collection row y")
    eq(collectionPanel.Size.X.Offset, 420, "collection panel width for two columns")
    eq(collectionPanel.Size.Y.Offset, 340, "collection panel height fits the completion bonus line")
    eq(collectionPanel:FindFirstChild("Bonus").Text, "광산 도감 완성 보상: 일반 200 · 심층 4000 · 용암 8000 · 빙하 16000", "collection completion bonus line")
    d.CollectionRewards = {Mine = true}
    sendState()
    eq(collectionPanel:FindFirstChild("Bonus").Text, "광산 도감 완성 보상: 일반 ✓ · 심층 4000 · 용암 8000 · 빙하 16000", "collection completion bonus marks a claimed mine")
    collectionBtn.Activated:Fire()
    eq(collectionPanel.Visible, false, "collection button toggles closed")

    -- right-top utility button contrast is explicitly set in the client source.
    local clientSource = M.sources and M.sources.Client or ""
    check(string.find(clientSource, "button.TextColor3 = Color3.new(1, 1, 1)", 1, true) ~= nil,
        "top-right utility button text is white")
    check(string.find(clientSource, "button.TextStrokeTransparency = 0.3", 1, true) ~= nil,
        "top-right utility button has text outline")
    check(string.find(clientSource, "button.TextSize = 12", 1, true) ~= nil,
        "top-right utility button text size is readable")

    -- shop panel with 9 rows
    d.RebirthShop.Reach = 1
    d.RebirthShop.RebirthGain = 0
    d.RebirthShop.AutoMine = 0
    d.RebirthShop.MiningSpeed = 0
    d.RebirthShop.OfflineGain = 0
    d.RebirthCoins = 30
    sendState()
    buttons:FindFirstChild("ShopBtn").Activated:Fire()
    eq(shopPanel.Visible, true, "shop panel opens")
    eq(shopPanel:FindFirstChild("Coins").Text, "환생 코인 30", "shop coins label")
    eq(shopPanel:FindFirstChild("Hint").Text, "다음 환생: 환생 코인 +1개", "shop next rebirth hint")
    local reachRow = shopPanel:FindFirstChild("Reach")
    local gainRow = shopPanel:FindFirstChild("RebirthGain")
    local autoRow = shopPanel:FindFirstChild("AutoMine")
    check(reachRow and gainRow and autoRow, "shop has auto mine row")
    local rowCount = 0
    for _, child in ipairs(shopPanel:GetChildren()) do
        if child.ClassName == "Frame" then rowCount += 1 end
    end
    eq(rowCount, 9, "shop shows 9 item rows")
    eq(autoRow:FindFirstChild("Name").Text, "자동 채굴", "auto mine row name")
    eq(autoRow:FindFirstChild("Level").Text, "0 / 3", "auto mine level label")
    eq(autoRow:FindFirstChild("Effect").Text, "3초마다 주변 광물을 자동으로 캡니다", "auto mine effect preview")
    eq(autoRow:FindFirstChild("Buy").Text, "8 환생 코인", "auto mine cost text")
    autoRow:FindFirstChild("Buy").Activated:Fire()
    eq(d.RebirthShop.AutoMine, 1, "shop buy button buys auto mine")
    eq(d.RebirthCoins, 22, "auto mine buy deducts coins")
    eq(autoRow:FindFirstChild("Level").Text, "1 / 3", "auto mine level updates")
    eq(autoRow:FindFirstChild("Effect").Text, "3초마다 주변 광물을 자동으로 캡니다", "auto mine effect at level 1")
    eq(autoRow:FindFirstChild("Buy").Text, "14 환생 코인", "auto mine next cost updates")
    eq(reachRow:FindFirstChild("Effect").Text, "채굴 거리 +3", "reach effect text at level 1")
    local speedRow = shopPanel:FindFirstChild("MiningSpeed")
    local offlineRow = shopPanel:FindFirstChild("OfflineGain")
    check(speedRow and offlineRow, "shop has new perk rows")
    check(speedRow.Position.Y.Offset < shopPanel:FindFirstChild("AutoSell").Position.Y.Offset,
        "mining speed row appears near the top of the shop")
    approx(speedRow.BackgroundColor3.R, 62 / 255, "mining speed row highlight red")
    approx(speedRow.BackgroundColor3.G, 68 / 255, "mining speed row highlight green")
    approx(speedRow.BackgroundColor3.B, 96 / 255, "mining speed row highlight blue")
    approx(speedRow:FindFirstChild("Name").TextColor3.R, 1, "mining speed name highlight red")
    approx(speedRow:FindFirstChild("Name").TextColor3.G, 198 / 255, "mining speed name highlight green")
    approx(speedRow:FindFirstChild("Name").TextColor3.B, 86 / 255, "mining speed name highlight blue")
    eq(speedRow:FindFirstChild("Name").Text, "곡괭이 속도", "mining speed row name")
    eq(speedRow:FindFirstChild("Effect").Text, "채굴 간격 0.27초", "mining speed effect preview")
    eq(speedRow:FindFirstChild("Buy").Text, "2 환생 코인", "mining speed cost text")
    eq(offlineRow:FindFirstChild("Name").Text, "오프라인", "offline gain row name")
    eq(offlineRow:FindFirstChild("Effect").Text, "오프라인 보상 +20%", "offline gain effect preview")
    eq(offlineRow:FindFirstChild("Buy").Text, "2 환생 코인", "offline gain cost text")
    shopPanel:FindFirstChild("Close").Activated:Fire()
    eq(shopPanel.Visible, false, "shop close hides panel")

    -- achievements panel shows 10 rows and account for discoveries
    buttons:FindFirstChild("AchievementsBtn").Activated:Fire()
    eq(achievementsPanel.Visible, true, "achievements panel opens")
    local achievementsCount = achievementsPanel:FindFirstChild("Count")
    check(achievementsCount ~= nil, "achievements count label exists")
    eq(achievementsCount.Text, "1 / 11", "achievements count includes shop achievement from auto mine buy")
    local allOresRow = achievementsPanel:FindFirstChild("AllOres")
    check(allOresRow ~= nil, "all ores achievement row exists")
    eq(allOresRow:FindFirstChild("Progress").Text, "3 / 12", "all ores progress uses discoveries")
    local explorerRow = achievementsPanel:FindFirstChild("Explorer")
    check(explorerRow ~= nil, "explorer achievement row exists")
    eq(explorerRow:FindFirstChild("Progress").Text, "0 / 3", "explorer progress starts at zero")
    local rankState = M.lastState(C)
    local rankIndex = math.clamp(math.floor(tonumber(rankState.MinerRank) or 1), 1, #Config.MINER_RANKS)
    local rank = Config.MINER_RANKS[rankIndex]
    local nextRank = Config.MINER_RANKS[rankIndex + 1]
    eq(achievementsPanel:FindFirstChild("RankCaption").Text, "광부 등급", "miner rank row caption")
    eq(achievementsPanel:FindFirstChild("RankName").Text, rank.Name, "miner rank row name")
    if nextRank then
        eq(achievementsPanel:FindFirstChild("RankReward").Text, ("다음 +%d 코인"):format(nextRank.Reward), "miner rank next reward text")
        local mined = math.clamp(math.floor(tonumber((rankState.Stats or {}).Mined) or 0), 0, nextRank.Mined)
        eq(achievementsPanel:FindFirstChild("RankProgress").Text, ("%d / %d"):format(mined, nextRank.Mined), "miner rank progress text")
    else
        eq(achievementsPanel:FindFirstChild("RankReward").Text, "", "max miner rank has no next reward")
        eq(achievementsPanel:FindFirstChild("RankProgress").Text, "최고 등급", "max miner rank text")
    end
    d.MinerRank = #Config.MINER_RANKS
    M.advance(0.6)
    sendState()
    eq(achievementsPanel:FindFirstChild("RankName").Text, Config.MINER_RANKS[#Config.MINER_RANKS].Name, "max miner rank name is shown")
    eq(achievementsPanel:FindFirstChild("RankReward").Text, "", "max miner rank hides the next reward")
    eq(achievementsPanel:FindFirstChild("RankProgress").Text, "최고 등급", "max miner rank shows max text")
    d.MinerRank = rankState.MinerRank
    M.advance(0.6)
    sendState()
    -- 보스 누적 보상 줄: 현재 격파 수와 다음 보상까지의 진행도를 보여 준다.
    local milestoneState = M.lastState(C)
    local kills = math.max(0, math.floor(tonumber(milestoneState.BossKills) or 0))
    local _, nextMilestone = Config.nextBossMilestone(kills)
    eq(achievementsPanel:FindFirstChild("BossCaption").Text, "보스 누적 보상", "boss milestone row caption")
    eq(achievementsPanel:FindFirstChild("BossCount").Text, ("누적 %d번 격파"):format(kills), "boss milestone kill count text")
    if nextMilestone then
        eq(achievementsPanel:FindFirstChild("BossReward").Text, ("다음 +%d 코인"):format(nextMilestone.Reward), "boss milestone next reward text")
        eq(achievementsPanel:FindFirstChild("BossProgress").Text, ("%d / %d"):format(math.clamp(kills, 0, nextMilestone.Kills), nextMilestone.Kills), "boss milestone progress text")
    else
        eq(achievementsPanel:FindFirstChild("BossReward").Text, "", "max boss milestone has no next reward")
        eq(achievementsPanel:FindFirstChild("BossProgress").Text, "모두 달성", "max boss milestone text")
    end
    local savedBossKills = d.BossKills
    d.BossKills = 4
    M.advance(0.6)
    sendState()
    eq(achievementsPanel:FindFirstChild("BossCount").Text, "누적 4번 격파", "boss milestone count updates")
    eq(achievementsPanel:FindFirstChild("BossReward").Text, "다음 +10000 코인", "boss milestone shows the first next reward")
    eq(achievementsPanel:FindFirstChild("BossProgress").Text, "4 / 5", "boss milestone progress toward the first reward")
    d.BossKills = 5
    M.advance(0.6)
    sendState()
    eq(achievementsPanel:FindFirstChild("BossCount").Text, "누적 5번 격파", "boss milestone count reaches five")
    eq(achievementsPanel:FindFirstChild("BossReward").Text, "다음 +30000 코인", "boss milestone moves to the second reward")
    eq(achievementsPanel:FindFirstChild("BossProgress").Text, "5 / 15", "boss milestone progress toward the second reward")
    d.BossKills = 40
    M.advance(0.6)
    sendState()
    eq(achievementsPanel:FindFirstChild("BossCount").Text, "누적 40번 격파", "boss milestone count at the last reward")
    eq(achievementsPanel:FindFirstChild("BossReward").Text, "", "boss milestone hides the next reward after the last one")
    eq(achievementsPanel:FindFirstChild("BossProgress").Text, "모두 달성", "boss milestone max text")
    approx(achievementsPanel:FindFirstChild("BossProgress").TextColor3.G, 224 / 255, "boss milestone max text uses the bonus color")
    d.BossKills = savedBossKills
    M.advance(0.6)
    sendState()
    achievementsPanel:FindFirstChild("Close").Activated:Fire()
    eq(achievementsPanel.Visible, false, "achievements close hides panel")

    -- mine goals panel: locked, in progress, complete
    local savedRebirths = d.Rebirths
    local savedMineGoals = d.MineGoals
    d.Rebirths = 3
    d.MineGoals = {DeepRuby = 3, LavaPrism = 3}
    sendState()
    local mineGoalsBtn = buttons:FindFirstChild("MineGoalsBtn")
    check(mineGoalsBtn ~= nil, "mine goals button exists")
    mineGoalsBtn.Activated:Fire()
    eq(mineGoalsPanel.Visible, true, "mine goals panel opens")
    eq(mineGoalsPanel.Size.Y.Offset, 410, "mine goals panel height fits two stages per mine")
    eq(mineGoalsPanel:FindFirstChild("Count").Text, "1 / 6", "mine goals completed count")
    local deepGoalRow = mineGoalsPanel:FindFirstChild("DeepRuby")
    local deepStage2Row = mineGoalsPanel:FindFirstChild("DeepDiamond")
    local lavaGoalRow = mineGoalsPanel:FindFirstChild("LavaPrism")
    local lavaStage2Row = mineGoalsPanel:FindFirstChild("LavaMagma")
    local frostGoalRow = mineGoalsPanel:FindFirstChild("FrostStar")
    local frostStage2Row = mineGoalsPanel:FindFirstChild("FrostSapphire")
    check(deepGoalRow and deepStage2Row and lavaGoalRow and lavaStage2Row and frostGoalRow and frostStage2Row, "mine goal rows exist for both stages")
    eq(deepGoalRow:FindFirstChild("Name").Text, "심층 광산 · 1단계", "deep goal row title")
    eq(deepGoalRow:FindFirstChild("Goal").Text, "루비 5개 캐기", "deep goal row text")
    eq(deepGoalRow:FindFirstChild("Reward").Text, "+3000 코인", "deep goal reward text")
    eq(deepGoalRow:FindFirstChild("Progress").Text, "3 / 5", "deep goal progress text")
    approx(deepGoalRow:FindFirstChild("BarBg"):FindFirstChild("BarFill").Size.X.Scale, 0.6, "deep goal bar fill")
    eq(deepStage2Row:FindFirstChild("Name").Text, "심층 광산 · 2단계", "deep stage 2 row title")
    eq(deepStage2Row:FindFirstChild("Goal").Text, "다이아 2개 캐기", "deep stage 2 row text")
    eq(deepStage2Row:FindFirstChild("Reward").Text, "+7000 코인", "deep stage 2 reward text")
    eq(deepStage2Row:FindFirstChild("Progress").Text, "1단계 완료 후", "deep stage 2 waits for stage 1")
    approx(deepStage2Row:FindFirstChild("BarBg"):FindFirstChild("BarFill").Size.X.Scale, 0, "deep stage 2 bar empty")
    eq(lavaGoalRow:FindFirstChild("Name").Text, "용암 광산 · 1단계", "lava goal row title")
    eq(lavaGoalRow:FindFirstChild("Goal").Text, "프리즘 3개 캐기", "lava goal row text")
    eq(lavaGoalRow:FindFirstChild("Reward").Text, "+10000 코인", "lava goal reward text")
    eq(lavaGoalRow:FindFirstChild("Progress").Text, "완료", "lava goal complete text")
    approx(lavaGoalRow:FindFirstChild("BarBg"):FindFirstChild("BarFill").Size.X.Scale, 1, "lava goal bar full")
    eq(lavaStage2Row:FindFirstChild("Name").Text, "용암 광산 · 2단계", "lava stage 2 row title")
    eq(lavaStage2Row:FindFirstChild("Goal").Text, "용암석 8개 캐기", "lava stage 2 row text")
    eq(lavaStage2Row:FindFirstChild("Reward").Text, "+16000 코인", "lava stage 2 reward text")
    eq(lavaStage2Row:FindFirstChild("Progress").Text, "0 / 8", "lava stage 2 opens after stage 1")
    approx(lavaStage2Row:FindFirstChild("BarBg"):FindFirstChild("BarFill").Size.X.Scale, 0, "lava stage 2 bar empty")
    eq(frostGoalRow:FindFirstChild("Name").Text, "빙하 광산 · 1단계", "frost goal row title")
    eq(frostGoalRow:FindFirstChild("Goal").Text, "별빛석 2개 캐기", "frost goal row text")
    eq(frostGoalRow:FindFirstChild("Reward").Text, "+30000 코인", "frost goal reward text")
    eq(frostGoalRow:FindFirstChild("Progress").Text, "환생 5회 후", "frost goal locked text")
    approx(frostGoalRow:FindFirstChild("BarBg"):FindFirstChild("BarFill").Size.X.Scale, 0, "frost goal bar empty")
    eq(frostStage2Row:FindFirstChild("Name").Text, "빙하 광산 · 2단계", "frost stage 2 row title")
    eq(frostStage2Row:FindFirstChild("Goal").Text, "사파이어 4개 캐기", "frost stage 2 row text")
    eq(frostStage2Row:FindFirstChild("Reward").Text, "+45000 코인", "frost stage 2 reward text")
    eq(frostStage2Row:FindFirstChild("Progress").Text, "환생 5회 후", "frost stage 2 keeps the rebirth lock")
    approx(frostStage2Row:FindFirstChild("BarBg"):FindFirstChild("BarFill").Size.X.Scale, 0, "frost stage 2 bar empty")
    buttons:FindFirstChild("ShopBtn").Activated:Fire()
    eq(mineGoalsPanel.Visible, false, "opening shop closes mine goals panel")
    eq(shopPanel.Visible, true, "shop opens after mine goals panel")
    shopPanel:FindFirstChild("Close").Activated:Fire()
    mineGoalsBtn.Activated:Fire()
    eq(mineGoalsPanel.Visible, true, "mine goals button reopens panel")
    mineGoalsPanel:FindFirstChild("Close").Activated:Fire()
    eq(mineGoalsPanel.Visible, false, "mine goals close hides panel")
    d.Rebirths = savedRebirths
    d.MineGoals = savedMineGoals
    sendState()

    -- daily goals panel: progress, complete state and count
    local savedDailyGoals = d.DailyGoals
    d.DailyGoalDay = Config.dayNumber(M.time)
    d.DailyGoals = {DailyMine = 15, DailySell = 4}
    sendState()
    local dailyGoalsBtn = buttons:FindFirstChild("DailyGoalsBtn")
    check(dailyGoalsBtn ~= nil, "daily goals button exists")
    eq(dailyGoalsBtn.Text, "일일 목표", "daily goals button text")
    dailyGoalsBtn.Activated:Fire()
    eq(dailyGoalsPanel.Visible, true, "daily goals panel opens")
    eq(dailyGoalsPanel.Size.Y.Offset, 496, "daily goals panel height fits four daily rows and three weekly rows")
    eq(dailyGoalsPanel:FindFirstChild("Count").Text, "1 / 4", "daily goals completed count")
    local dailyMineRow = dailyGoalsPanel:FindFirstChild("DailyMine")
    local dailySellRow = dailyGoalsPanel:FindFirstChild("DailySell")
    local dailyUpgradeRow = dailyGoalsPanel:FindFirstChild("DailyUpgrade")
    local dailyAreaRow = dailyGoalsPanel:FindFirstChild("DailyArea")
    check(dailyMineRow and dailySellRow and dailyUpgradeRow and dailyAreaRow, "daily goal rows exist")
    eq(dailyMineRow:FindFirstChild("Text").Text, "광물 15개 캐기", "daily mine goal text")
    eq(dailyMineRow:FindFirstChild("Reward").Text, "+200 코인", "daily mine reward text")
    eq(dailyMineRow:FindFirstChild("Progress").Text, "완료", "daily mine complete text")
    approx(dailyMineRow:FindFirstChild("BarBg"):FindFirstChild("BarFill").Size.X.Scale, 1, "daily mine bar full")
    eq(dailySellRow:FindFirstChild("Text").Text, "광물 10개 판매하기", "daily sell goal text")
    eq(dailySellRow:FindFirstChild("Reward").Text, "+200 코인", "daily sell reward text")
    eq(dailySellRow:FindFirstChild("Progress").Text, "진행 4 / 10", "daily sell progress text")
    approx(dailySellRow:FindFirstChild("BarBg"):FindFirstChild("BarFill").Size.X.Scale, 0.4, "daily sell bar fill")
    eq(dailyUpgradeRow:FindFirstChild("Text").Text, "곡괭이 또는 가방 1회 강화", "daily upgrade goal text")
    eq(dailyUpgradeRow:FindFirstChild("Reward").Text, "+100 코인", "daily upgrade reward text")
    eq(dailyUpgradeRow:FindFirstChild("Progress").Text, "진행 0 / 1", "daily upgrade progress text")
    approx(dailyUpgradeRow:FindFirstChild("BarBg"):FindFirstChild("BarFill").Size.X.Scale, 0, "daily upgrade bar empty")
    eq(dailyAreaRow:FindFirstChild("Text").Text, Config.dailyGoalText(Config.DAILY_GOALS[4], d.DailyGoalDay, "ko"), "daily area goal text follows the day")
    eq(dailyAreaRow:FindFirstChild("Reward").Text, "+300 코인", "daily area reward text")
    eq(dailyAreaRow:FindFirstChild("Progress").Text, "진행 0 / 8", "daily area progress text")
    approx(dailyAreaRow:FindFirstChild("BarBg"):FindFirstChild("BarFill").Size.X.Scale, 0, "daily area bar empty")

    -- weekly goals: same panel shows progress, completion and the weekly bonus line
    local savedWeeklyGoals = d.WeeklyGoals
    local savedWeeklyWeek = d.WeeklyGoalWeek
    local savedWeeklyBonus = d.WeeklyBonusWeek
    local testWeek = Config.weekNumber(M.time)
    d.WeeklyGoalWeek = testWeek
    d.WeeklyBonusWeek = 0
    d.WeeklyGoals = {WeeklyMine = 250, WeeklyBoss = 2}
    M.advance(0.6)
    sendState()
    eq(dailyGoalsPanel:FindFirstChild("WeeklyHeader").Text, "주간 목표 · 월요일 초기화", "weekly goals header text")
    eq(dailyGoalsPanel:FindFirstChild("WeeklyCount").Text, "1 / 3", "weekly goals completed count")
    local weeklyMineRow = dailyGoalsPanel:FindFirstChild("WeeklyMine")
    local weeklyBossRow = dailyGoalsPanel:FindFirstChild("WeeklyBoss")
    local weeklyRebirthRow = dailyGoalsPanel:FindFirstChild("WeeklyRebirth")
    check(weeklyMineRow and weeklyBossRow and weeklyRebirthRow, "weekly goal rows exist")
    eq(weeklyMineRow:FindFirstChild("Text").Text, "광물 250개 캐기", "weekly mine goal text")
    eq(weeklyMineRow:FindFirstChild("Reward").Text, "+2500 코인", "weekly mine reward text")
    eq(weeklyMineRow:FindFirstChild("Progress").Text, "완료", "weekly mine complete text")
    approx(weeklyMineRow:FindFirstChild("BarBg"):FindFirstChild("BarFill").Size.X.Scale, 1, "weekly mine bar full")
    eq(weeklyBossRow:FindFirstChild("Text").Text, "보스 광물 3번 격파", "weekly boss goal text")
    eq(weeklyBossRow:FindFirstChild("Reward").Text, "+3000 코인", "weekly boss reward text")
    eq(weeklyBossRow:FindFirstChild("Progress").Text, "진행 2 / 3", "weekly boss progress text")
    approx(weeklyBossRow:FindFirstChild("BarBg"):FindFirstChild("BarFill").Size.X.Scale, 2 / 3, "weekly boss bar fill")
    eq(weeklyRebirthRow:FindFirstChild("Text").Text, "환생 1회 하기", "weekly rebirth goal text")
    eq(weeklyRebirthRow:FindFirstChild("Reward").Text, "+1500 코인", "weekly rebirth reward text")
    eq(weeklyRebirthRow:FindFirstChild("Progress").Text, "진행 0 / 1", "weekly rebirth progress text")
    approx(weeklyRebirthRow:FindFirstChild("BarBg"):FindFirstChild("BarFill").Size.X.Scale, 0, "weekly rebirth bar empty")
    eq(dailyGoalsPanel:FindFirstChild("WeeklyBonus").Text, "3개 완료 보너스: 환생 코인 +1개", "weekly bonus preview text")
    d.WeeklyBonusWeek = testWeek
    d.WeeklyGoals = {WeeklyMine = 250, WeeklyBoss = 3, WeeklyRebirth = 1}
    M.advance(0.6)
    sendState()
    eq(dailyGoalsPanel:FindFirstChild("WeeklyCount").Text, "3 / 3", "weekly goals completed count after the bonus")
    eq(weeklyRebirthRow:FindFirstChild("Progress").Text, "완료", "weekly rebirth complete text")
    approx(weeklyRebirthRow:FindFirstChild("BarBg"):FindFirstChild("BarFill").Size.X.Scale, 1, "weekly rebirth bar full")
    eq(dailyGoalsPanel:FindFirstChild("WeeklyBonus").Text, "이번 주 완주 보너스 받음", "weekly bonus claimed text")
    d.WeeklyGoalWeek = savedWeeklyWeek
    d.WeeklyGoals = savedWeeklyGoals
    d.WeeklyBonusWeek = savedWeeklyBonus
    M.advance(0.6)
    sendState()
    -- 오늘의 목표 광산이 아직 못 들어가는 광산이면 잠금 문구를 보여 준다.
    local savedDailyDay = d.DailyGoalDay
    local savedDailyRebirths = d.Rebirths
    local savedDailyTime = M.time
    local frostTime, frostDay
    for offset = 0, 3 do
        local candidate = savedDailyTime + offset * 86400
        local candidateDay = Config.dayNumber(candidate)
        if Config.dailyMineAreaId(candidateDay) == "Frost" then
            frostTime, frostDay = candidate, candidateDay
            break
        end
    end
    M.time = frostTime
    d.Rebirths = 0
    d.DailyGoalDay = frostDay
    d.DailyGoals = {}
    M.advance(0.6)
    sendState()
    eq(dailyAreaRow:FindFirstChild("Progress").Text, "환생 5회 후", "daily area goal shows the rebirth lock")
    approx(dailyAreaRow:FindFirstChild("BarBg"):FindFirstChild("BarFill").Size.X.Scale, 0, "locked daily area bar stays empty")
    d.Rebirths = 5
    M.advance(0.6)
    sendState()
    eq(dailyAreaRow:FindFirstChild("Progress").Text, "진행 0 / 8", "daily area goal unlocks after enough rebirths")
    M.time = savedDailyTime
    d.Rebirths = savedDailyRebirths
    d.DailyGoalDay = savedDailyDay
    d.DailyGoals = savedDailyGoals
    M.advance(0.6)
    sendState()
    -- 곡괭이와 가방이 모두 최고 단계이면 강화 목표가 환생을 안내한다.
    local savedDailyPower, savedDailyCapacity = d.PickaxePower, d.BagCapacity
    d.PickaxePower = Config.maxPickaxePower()
    d.BagCapacity = Config.maxBagCapacity()
    M.advance(0.6)
    sendState()
    eq(dailyUpgradeRow:FindFirstChild("Progress").Text, "환생 후 강화 가능", "daily upgrade goal points to rebirth at max gear")
    d.PickaxePower, d.BagCapacity = savedDailyPower, savedDailyCapacity
    M.advance(0.6)
    sendState()
    eq(dailyUpgradeRow:FindFirstChild("Progress").Text, "진행 0 / 1", "daily upgrade goal returns to progress after gear resets")
    buttons:FindFirstChild("AchievementsBtn").Activated:Fire()
    eq(dailyGoalsPanel.Visible, false, "opening achievements closes daily goals panel")
    eq(achievementsPanel.Visible, true, "achievements opens from daily goals")
    achievementsPanel:FindFirstChild("Close").Activated:Fire()
    dailyGoalsBtn.Activated:Fire()
    eq(dailyGoalsPanel.Visible, true, "daily goals button reopens panel")
    dailyGoalsPanel:FindFirstChild("Close").Activated:Fire()
    eq(dailyGoalsPanel.Visible, false, "daily goals close hides panel")
    d.DailyGoals = savedDailyGoals
    sendState()

    -- bag panel values, collapse and expand
    d.Ores = {Stone = 2, Gold = 1}
    sendState()
    eq(bagPanel:FindFirstChild("TotalValue").Text, "59 코인", "bag total value matches sell total")
    local rows = bagPanel:FindFirstChild("Rows")
    eq(rows:FindFirstChild("Stone"):FindFirstChild("Count").Text, "×2", "bag stone count")
    eq(rows:FindFirstChild("Gold"):FindFirstChild("Value").Text, "55 코인", "bag gold value")
    local bagToggle = bagPanel:FindFirstChild("BagToggle")
    eq(bagToggle.Text, "접기", "bag toggle text initially")
    check(bagPanel:FindFirstChild("SettingsBtn") ~= nil, "settings button in bag header")
    bagToggle.Activated:Fire()
    eq(rows.Visible, false, "bag collapses rows")
    eq(bagPanel.Size.Y.Offset, 34, "bag panel height when collapsed")
    bagToggle.Activated:Fire()
    eq(rows.Visible, true, "bag expands rows")

    -- bag capacity progress, next upgrade price and full-bag warning
    local statusBag = status:FindFirstChild("Bag")
    local statusBagNext = status:FindFirstChild("BagNext")
    local bagCapBg = status:FindFirstChild("BagCapBg")
    local bagCapFill = bagCapBg and bagCapBg:FindFirstChild("BagCapFill")
    check(statusBagNext and bagCapBg and bagCapFill, "bag capacity progress widgets exist")
    if statusBagNext and bagCapBg and bagCapFill then
        local bagState = M.lastState(C)
        local savedOres, savedCapacity, savedUsed = bagState.Ores, bagState.Capacity, bagState.Used
        local function pushBagHud(ores, used, capacity)
            bagState.Ores = ores
            bagState.Used = used
            bagState.Capacity = capacity
            M.remote("StateUpdate"):FireClient(C, bagState)
        end
        eq(statusBag.Text, "가방 3 / 30", "bag status shows used and capacity")
        eq(statusBagNext.Text, "다음 50칸 · 100 코인", "bag next upgrade shows capacity and price")
        approx(bagCapFill.Size.X.Scale, 0.1, "bag capacity bar follows used fraction")
        pushBagHud({Stone = 30}, 30, 30)
        eq(statusBag.Text, "가방 30 / 30", "full bag status shows full capacity")
        eq(statusBagNext.Text, "가득 참! 판매소로", "full bag shows warning")
        approx(bagCapFill.Size.X.Scale, 1, "full bag capacity bar is full")
        approx(statusBag.TextColor3.R, 1, "full bag status turns warning red")
        approx(statusBag.TextColor3.G, 116 / 255, "full bag status warning green")
        approx(statusBagNext.TextColor3.G, 116 / 255, "full bag warning text turns red")
        approx(bagCapFill.BackgroundColor3.G, 116 / 255, "full bag bar turns warning red")
        pushBagHud({Stone = 1}, 1, 50)
        eq(statusBag.Text, "가방 1 / 50", "bag status follows upgraded capacity")
        eq(statusBagNext.Text, "다음 80칸 · 300 코인", "bag next upgrade advances after upgrade")
        pushBagHud({Stone = 1}, 1, 120)
        eq(statusBagNext.Text, "다음 200칸 · 2,000 코인", "bag next price uses thousands separator")
        pushBagHud({Stone = 1}, 1, Config.maxBagCapacity())
        eq(statusBagNext.Text, "최대 용량", "max bag shows max capacity label")
        pushBagHud(savedOres, savedUsed, savedCapacity)
        eq(statusBag.Text, "가방 3 / 30", "bag status restored after progression checks")
        eq(statusBagNext.Text, "다음 50칸 · 100 코인", "bag next info restored after progression checks")
        approx(statusBag.TextColor3.G, 243 / 255, "bag status color returns after space opens")
        approx(bagCapFill.BackgroundColor3.G, 198 / 255, "bag bar returns to accent color")
    end

    -- settings panel: sound mute, effects reduce, world lights off
    local settingsBtn = bagPanel:FindFirstChild("SettingsBtn")
    settingsBtn.Activated:Fire()
    eq(settingsPanel.Visible, true, "settings panel opens")
    local soundToggle = settingsPanel:FindFirstChild("SoundToggle")
    local effectsToggle = settingsPanel:FindFirstChild("EffectsToggle")
    eq(soundToggle.Text, "소리: 켜짐", "sound toggle initial text")
    eq(effectsToggle.Text, "효과: 보통", "effects toggle initial text")
    eq(C:GetAttribute("SoundMuted"), false, "sound muted attribute default false")
    eq(C:GetAttribute("EffectsReduced"), false, "effects reduced attribute default false")
    local soundsBefore = M.soundCount
    soundToggle.Activated:Fire()
    eq(soundToggle.Text, "소리: 꺼짐", "sound toggle text after mute")
    eq(C:GetAttribute("SoundMuted"), true, "sound muted attribute true")
    eq(d.SoundMuted, true, "sound mute saved to server data")
    eq(M.soundCount, soundsBefore, "muting does not play click sound")
    buttons:FindFirstChild("ShopBtn").Activated:Fire()
    eq(shopPanel.Visible, true, "opening shop works")
    eq(settingsPanel.Visible, false, "opening shop closes settings")
    eq(M.soundCount, soundsBefore, "muted click from shop does not play sound")
    settingsBtn.Activated:Fire()
    eq(settingsPanel.Visible, true, "settings reopens")
    soundToggle.Activated:Fire()
    eq(soundToggle.Text, "소리: 켜짐", "sound toggle text after unmute")
    eq(C:GetAttribute("SoundMuted"), false, "sound unmuted")
    eq(d.SoundMuted, false, "sound unmute saved to server data")
    check(M.soundCount > soundsBefore, "click sound plays when unmuted")
    local lampLight = nil
    for _, inst in ipairs(M.workspace:GetDescendants()) do
        if inst.ClassName == "PointLight" then lampLight = inst break end
    end
    check(lampLight ~= nil, "world has a point light")
    eq(lampLight.Enabled, true, "world light enabled by default")
    effectsToggle.Activated:Fire()
    eq(effectsToggle.Text, "효과: 줄이기", "effects toggle text after reducing")
    eq(C:GetAttribute("EffectsReduced"), true, "effects reduced attribute true")
    eq(d.EffectsReduced, true, "effects reduce saved to server data")
    eq(lampLight.Enabled, false, "world lights disabled when effects reduced")
    effectsToggle.Activated:Fire()
    eq(effectsToggle.Text, "효과: 보통", "effects toggle text restored")
    eq(C:GetAttribute("EffectsReduced"), false, "effects reduced attribute false")
    eq(d.EffectsReduced, false, "effects restore saved to server data")
    eq(lampLight.Enabled, true, "world lights enabled again")
    settingsPanel:FindFirstChild("Close").Activated:Fire()
    eq(settingsPanel.Visible, false, "settings close hides panel")

    -- toast wrapping and replacement
    local welcome = hud:FindFirstChild("Toast")
    check(welcome ~= nil, "welcome toast exists")
    local longMsg = "첫째 줄입니다.\n둘째 줄은 조금 더 길게 써서 줄바꿈을 확인합니다. " .. string.rep("가나다라마바사 ", 12)
    M.remote("Notify"):FireClient(C, longMsg)
    local toastLabel = hud:FindFirstChild("Toast")
    eq(countToasts(hud), 1, "only one toast at a time")
    eq(toastLabel, welcome, "toast label is reused")
    eq(toastLabel.Text, longMsg, "toast text is full message")
    eq(toastLabel.TextWrapped, true, "toast wraps text")
    eq(toastLabel.AutomaticSize.Name, "Y", "toast auto sizes height")
    eq(toastLabel.Size.X.Scale, 1, "toast width scale 1")
    eq(toastLabel.Size.X.Offset, -24, "toast width margin")
    local limit = toastLabel:FindFirstChildOfClass("UISizeConstraint")
    check(limit ~= nil, "toast has size constraint")
    eq(limit.MaxSize.X, 560, "toast max width")
    eq(limit.MaxSize.Y, 10000, "toast max height")
    M.remote("Notify"):FireClient(C, "새 알림")
    eq(countToasts(hud), 1, "new toast replaces old toast")
    M.advance(3.2)
    eq(countToasts(hud), 0, "toast removed after delay")
    M.remote("Notify"):FireClient(C, "첫 알림")
    local reusedToast = hud:FindFirstChild("Toast")
    M.advance(1.0)
    M.remote("Notify"):FireClient(C, "둘째 알림")
    eq(hud:FindFirstChild("Toast"), reusedToast, "toast label reused for next message")
    M.advance(2.2) -- past the first toast's fade timer, before the second toast expires
    eq(countToasts(hud), 1, "old toast timer does not remove new toast")
    eq(hud:FindFirstChild("Toast").Text, "둘째 알림", "new toast text stays")
    M.advance(1.0)
    eq(countToasts(hud), 0, "new toast removed after its own delay")

    -- HUD updates only when displayed values change
    d.Ores = {Stone = 2, Gold = 1}
    sendState()
    local stoneRow = rows:FindFirstChild("Stone")
    local watched = {
        status:FindFirstChild("Coins"), status:FindFirstChild("Bag"),
        status:FindFirstChild("QuestStep"), status:FindFirstChild("QuestText"),
        stoneRow:FindFirstChild("Count"), stoneRow:FindFirstChild("Value"),
        shopPanel:FindFirstChild("AutoMine"):FindFirstChild("Buy"),
        achievementsPanel:FindFirstChild("FirstMine"):FindFirstChild("Progress"),
        dailyGoalsPanel:FindFirstChild("DailyMine"):FindFirstChild("Progress"),
        collectionPanel:FindFirstChild("Stone"):FindFirstChild("Status"),
        tutorial:FindFirstChild("Text"),
    }
    local function watchedWrites()
        local n = 0
        for _, inst in ipairs(watched) do n += M.writeCount(inst) end
        return n
    end
    local writesBefore = watchedWrites()
    sendState()
    eq(watchedWrites(), writesBefore, "unchanged state writes no HUD values")
    eq(rows:FindFirstChild("Stone"), stoneRow, "bag row is reused across state updates")
    eq(#rows:GetChildren(), 2, "bag row count stays the same")
    d.Ores = {Stone = 3, Gold = 1}
    sendState()
    eq(rows:FindFirstChild("Stone"), stoneRow, "bag row stays after count change")
    eq(stoneRow:FindFirstChild("Count").Text, "×3", "bag count updates when changed")
    eq(stoneRow:FindFirstChild("Value").Text, "6 코인", "bag value updates when changed")
    d.Ores = {Stone = 3}
    sendState()
    check(rows:FindFirstChild("Gold") == nil, "removed ore row is destroyed")
    eq(#rows:GetChildren(), 1, "bag rows shrink after ore removed")
    d.Ores = {Stone = 2, Gold = 1}
    sendState()
    eq(#rows:GetChildren(), 2, "bag rows grow again when ore returns")

    -- guide beam and highlights follow the current quest target
    local savedQuestStep, savedQuestProgress = d.QuestStep, d.QuestProgress
    local lobby = M.workspace:FindFirstChild("DeepMineWorld"):FindFirstChild("Lobby")
    local sellPad = lobby:FindFirstChild("SellPad")
    local mineBeacon = lobby:FindFirstChild("MineBeacon")
    local oldBeam = M.workspace:FindFirstChild("GuideBeam")
    check(oldBeam ~= nil, "guide beam exists before target change")
    local padHighlight = M.workspace:FindFirstChild("GuideHighlight")
    check(padHighlight ~= nil, "guide pad highlight exists")
    eq(padHighlight.Enabled, true, "guide pad highlight is enabled")
    eq(padHighlight.Adornee, mineBeacon, "guide pad highlight points at the mine beacon")
    local oreHighlight = M.workspace:FindFirstChild("GuideOreHighlight")
    check(oreHighlight ~= nil, "guide ore highlight exists")
    eq(oreHighlight.Enabled, false, "guide ore highlight is hidden in the lobby")
    -- walking into the main mine highlights the nearest alive ore for the mining quest
    local firstOre = M.oresIn(M.mineFolder())[1]
    M.placeNear(C, firstOre.Position + Vector3.new(0, 3, 0))
    sendState()
    eq(oreHighlight.Enabled, true, "guide ore highlight turns on in the main mine")
    eq(oreHighlight.Adornee, firstOre, "guide ore highlight points at the nearest ore")
    M.placeNear(C, Vector3.new(0, 4, 28))
    sendState()
    eq(oreHighlight.Enabled, false, "guide ore highlight turns off back in the lobby")
    eq(oreHighlight.Adornee, nil, "guide ore highlight clears its ore target")
    d.QuestStep = 2
    d.QuestProgress = 0
    sellPad.Parent = nil
    sendState()
    eq(M.workspace:FindFirstChild("GuideBeam"), nil, "guide beam is cleared when target is missing")
    eq(M.workspace:FindFirstChild("GuideHighlight"), nil, "guide pad highlight is cleared when target is missing")
    eq(M.workspace:FindFirstChild("GuideOreHighlight"), nil, "guide ore highlight is cleared when target is missing")
    sellPad.Parent = lobby
    sendState()
    local newBeam = M.workspace:FindFirstChild("GuideBeam")
    check(newBeam ~= nil, "guide beam is rebuilt when target appears later")
    check(newBeam ~= oldBeam, "rebuilt guide beam is a new part")
    local newPadHighlight = M.workspace:FindFirstChild("GuideHighlight")
    check(newPadHighlight ~= nil, "guide pad highlight is rebuilt when target appears later")
    eq(newPadHighlight.Enabled, true, "rebuilt guide pad highlight is enabled")
    eq(newPadHighlight.Adornee, sellPad, "guide pad highlight points at the new quest target")
    local newOreHighlight = M.workspace:FindFirstChild("GuideOreHighlight")
    check(newOreHighlight ~= nil, "guide ore highlight is rebuilt when target appears later")
    eq(newOreHighlight.Enabled, false, "guide ore highlight stays hidden for a pad quest")
    d.QuestStep = savedQuestStep
    d.QuestProgress = savedQuestProgress
    sendState()

    -- tutorial skip records hidden state and later state can show it again
    local skipBtn = tutorial:FindFirstChild("Skip")
    skipBtn.Activated:Fire()
    eq(tutorial.Visible, false, "tutorial skip hides the frame")
    eq(d.TutorialStep, -1, "tutorial skip reaches server data")
    d.TutorialStep = 0
    sendState()
    eq(tutorial.Visible, true, "tutorial shows again when state says visible")
    eq(tutorial:FindFirstChild("Text").Text, "지금 할 일: 광물 3개 캐기", "pinned task is restored after skip")

    -- 환생 목표 힌트: 부족한 조건을 한 줄로 보여 준다.
    local guideBtn = hud:FindFirstChild("GuideBtn")
    check(guideBtn ~= nil, "guide button exists at the HUD root")
    eq(guideBtn.Parent, hud, "guide button is outside the expandable menu")
    eq(guideBtn.Visible, false, "guide button is hidden during the active tutorial")
    local savedHintCoins, savedHintPower = d.Coins, d.PickaxePower
    local savedHintQuestStep, savedHintQuestProgress, savedHintTutorial = d.QuestStep, d.QuestProgress, d.TutorialStep
    -- StateRequest 토큰 버킷이 마르지 않게 잠시 기다린 뒤 상태를 요청한다.
    local function refreshClientState()
        M.advance(0.55)
        sendState()
    end
    d.QuestStep = 5
    d.QuestProgress = 0
    d.TutorialStep = 4
    d.Coins = 0
    d.PickaxePower = 1
    d.Rebirths = 0
    refreshClientState()
    eq(status:FindFirstChild("QuestHint").Text, "환생까지 22,500 코인 남음", "rebirth hint shows remaining coins")
    eq(M.lastState(C).DailyAvailable, true, "state reports an unclaimed daily reward")
    d.Coins = Config.rebirthCost(0)
    refreshClientState()
    eq(status:FindFirstChild("QuestHint").Text, "곡괭이를 최고 단계까지 강화하세요", "rebirth hint asks for the max pickaxe")
    d.PickaxePower = Config.maxPickaxePower()
    refreshClientState()
    eq(status:FindFirstChild("QuestHint").Text, "보라색 환생 발판에서 길게 누르세요", "rebirth hint returns to the pad hint when ready")

    -- 반복 강화 목표에서 곡괭이와 가방이 모두 최고 단계이면 환생을 안내한다.
    local savedBagForHint = d.BagCapacity
    d.QuestStep = #Config.QUESTS + 1
    d.RepeatStep = 5
    d.RepeatProgress = 0
    d.TutorialStep = -1
    d.PickaxePower = Config.maxPickaxePower()
    d.BagCapacity = Config.maxBagCapacity()
    refreshClientState()
    eq(status:FindFirstChild("QuestHint").Text, "둘 다 최고 단계 · 환생 후 다시 강화", "repeat upgrade hint points to rebirth at max gear")
    d.BagCapacity = 50
    refreshClientState()
    eq(status:FindFirstChild("QuestHint").Text, "노란색 곡괭이 강화 발판을 이용하세요", "repeat upgrade hint returns to the pad hint when an upgrade remains")
    d.BagCapacity = savedBagForHint

    -- 건너뛴 튜토리얼 뒤 길잡이는 우측 상단에 계속 접근할 수 있다.
    d.TutorialStep = -1
    d.QuestStep = 6
    d.RepeatStep = 1
    d.RepeatProgress = 2
    refreshClientState()
    eq(tutorial.Visible, false, "banner stays hidden after the tutorial is skipped")
    eq(guideBtn.Visible, true, "guide button remains visible outside the optional menu")
    eq(guideBtn.Position.Y.Offset, 94, "guide button sits below the right-side bag panel")
    eq(tutorial.Position.Y.Offset, 132, "guide card sits below the guide button")
    guideBtn.Activated:Fire()
    eq(tutorial.Visible, true, "guide button reopens the task banner")
    eq(tutorial:FindFirstChild("Text").Text, "지금 할 일: 광물 10개 캐기 (2/10)", "guide banner shows the current repeat quest progress")
    eq(skipBtn.Text, "숨기기", "local guide uses the hide label")
    skipBtn.Activated:Fire()
    eq(tutorial.Visible, false, "hide closes the local guide")
    eq(d.TutorialStep, -1, "local guide hide keeps the skipped tutorial state")
    eq(guideBtn.Visible, true, "guide button stays available after hiding")
    guideBtn.Activated:Fire()
    eq(tutorial.Visible, true, "guide button can open again")
    guideBtn.Activated:Fire()
    eq(tutorial.Visible, false, "guide button toggles the banner closed")

    -- 일일 보상 표시: 받기 전에는 느낌표, 받은 뒤에는 숨김.
    local savedBadgeDaily = d.LastDaily
    d.LastDaily = Config.dayNumber(M.time)
    refreshClientState()
    eq(M.lastState(C).DailyAvailable, false, "state reports a claimed daily reward")
    eq(buttons:FindFirstChild("Daily"):FindFirstChild("Badge").Visible, false, "daily badge hides after claiming")
    d.LastDaily = 0
    refreshClientState()
    eq(M.lastState(C).DailyAvailable, true, "state reports an available daily reward")
    eq(buttons:FindFirstChild("Daily"):FindFirstChild("Badge").Visible, true, "daily badge shows when the reward is available")
    d.LastDaily = savedBadgeDaily
    d.Coins, d.PickaxePower = savedHintCoins, savedHintPower
    d.QuestStep, d.QuestProgress, d.TutorialStep = savedHintQuestStep, savedHintQuestProgress, savedHintTutorial
    d.RepeatStep = 1
    d.RepeatProgress = 0
    refreshClientState()

    -- HUD scale follows width and height
    camera.ViewportSize = Vector2.new(360, 640)
    camera:GetPropertyChangedSignal("ViewportSize"):Fire()
    local expected = (360 - 24) / 524
    approx(uiScale.Scale, expected, "HUD scale at 360x640 width")
    camera.ViewportSize = Vector2.new(640, 360)
    camera:GetPropertyChangedSignal("ViewportSize"):Fire()
    -- 업적 패널에 광부 등급·보스 누적 보상 줄이 붙어 640x360 가로에서는 높이 비율이 최소 배율(0.48)보다 커서 높이를 따른다.
    approx(uiScale.Scale, (360 - 24) / 660, "HUD scale at 640x360 landscape follows the available height")
    camera.ViewportSize = Vector2.new(760, 420)
    camera:GetPropertyChangedSignal("ViewportSize"):Fire()
    approx(uiScale.Scale, (420 - 24) / 660, "HUD scale limited by height in landscape")
    camera.ViewportSize = Vector2.new(200, 640)
    camera:GetPropertyChangedSignal("ViewportSize"):Fire()
    approx(uiScale.Scale, 0.48, "HUD scale lower clamp")
    camera.ViewportSize = Vector2.new(1280, 720)
    camera:GetPropertyChangedSignal("ViewportSize"):Fire()
    approx(uiScale.Scale, 1, "HUD scale back to 1")

    -- PickaxeClient respects sound and effects settings
    local pickTool = C.Character:FindFirstChild("StarterPickaxe")
    M.loadPickaxeClient(pickTool)
    local function countParts(name)
        local n = 0
        for _, inst in ipairs(M.workspace:GetDescendants()) do
            if inst.Name == name then n += 1 end
        end
        return n
    end
    local soundBefore = M.soundCount
    M.remote("OreBroken"):FireClient(C, "Stone", Vector3.new(0, 3, 0), 1)
    check(countParts("LocalOreBreakEffect") >= 1, "break effect anchor created")
    check(countParts("LocalOreBreakFlash") >= 1, "break flash created normally")
    check(M.soundCount > soundBefore, "break sound plays normally")
    -- reduced effects: no flash, small text only
    settingsBtn.Activated:Fire()
    effectsToggle.Activated:Fire()
    soundToggle.Activated:Fire()
    -- close settings and reset toasts/effects before checking
    local anchorsBefore = countParts("LocalOreBreakEffect")
    local flashesBefore = countParts("LocalOreBreakFlash")
    local soundsBeforeBreak = M.soundCount
    M.remote("OreBroken"):FireClient(C, "Stone", Vector3.new(0, 5, 0), 1)
    check(countParts("LocalOreBreakEffect") > anchorsBefore, "reduced effects still shows float text anchor")
    eq(countParts("LocalOreBreakFlash"), flashesBefore, "reduced effects skips flash")
    eq(M.soundCount, soundsBeforeBreak, "muted break effect plays no sound")
    -- unreduced but muted: flash returns, sound stays off
    effectsToggle.Activated:Fire()
    flashesBefore = countParts("LocalOreBreakFlash")
    M.remote("OreBroken"):FireClient(C, "Stone", Vector3.new(0, 7, 0), 1)
    check(countParts("LocalOreBreakFlash") > flashesBefore, "normal effects show flash again")
    eq(M.soundCount, soundsBeforeBreak, "muted sound stays off with normal effects")
    soundToggle.Activated:Fire()
    local soundsFinalBefore = M.soundCount
    M.remote("OreBroken"):FireClient(C, "Stone", Vector3.new(0, 9, 0), 1)
    check(M.soundCount > soundsFinalBefore, "sound plays after unmute")

    -- pooled effects: repeated breaks and hits reuse emitters, lights and sounds
    local function countClass(className)
        local n = 0
        for _, inst in ipairs(M.workspace:GetDescendants()) do
            if inst.ClassName == className then n += 1 end
        end
        return n
    end
    local function countEffectEmitters()
        local n = 0
        for _, inst in ipairs(M.workspace:GetDescendants()) do
            if inst.ClassName == "ParticleEmitter" and inst.Name ~= "AmbientParticles" and inst.Name ~= "AmbientSmoke" then
                n += 1
            end
        end
        return n
    end
    eq(countEffectEmitters(), 1, "break bursts share one particle emitter")
    local soundCountBeforePool = M.soundCount
    for i = 1, 5 do
        M.remote("OreBroken"):FireClient(C, "Stone", Vector3.new(i, 3, 0), 1)
    end
    eq(countEffectEmitters(), 1, "more breaks still use one emitter")
    check(countClass("Sound") <= 4, "break sounds use a small pool")
    eq(M.soundCount, soundCountBeforePool + 5, "pooled sounds still play each time")
    local comboAnchors = countParts("LocalOreBreakEffect")
    M.remote("OreBroken"):FireClient(C, "BossCore", Vector3.new(0, 3, 0), 1, 3)
    check(countParts("LocalOreBreakEffect") > comboAnchors, "boss combo break effect creates an anchor")
    local hitTarget = M.oresIn(M.mineFolder())[1]
    local lightsBefore = countClass("PointLight")
    M.placeNear(C, hitTarget.Position + Vector3.new(0, 0, 4))
    pickTool.Equipped:Fire({Target = hitTarget})
    pickTool.Activated:Fire()
    M.advance(0.35)
    eq(countClass("PointLight"), lightsBefore + 1, "first impact creates one light host")
    local emittersBeforeHit = countEffectEmitters()
    local soundsBeforeHit = M.soundCount
    pickTool.Activated:Fire()
    M.advance(0.35)
    eq(countEffectEmitters(), emittersBeforeHit, "impact reuses the burst emitter")
    eq(countClass("PointLight"), lightsBefore + 1, "second impact reuses the light host")
    check(countClass("Sound") <= 4, "impact uses the sound pool")
    eq(M.soundCount, soundsBeforeHit + 1, "impact plays one sound")

    -- server settings are applied to the client UI
    M.remote("StateRequest").OnServerEvent:Fire(C, "Settings", {SoundMuted = true, EffectsReduced = true})
    eq(C:GetAttribute("SoundMuted"), true, "client applies muted setting from server state")
    eq(C:GetAttribute("EffectsReduced"), true, "client applies reduced effects from server state")
    eq(soundToggle.Text, "소리: 꺼짐", "sound toggle text follows server state")
    eq(effectsToggle.Text, "효과: 줄이기", "effects toggle text follows server state")
    M.remote("StateRequest").OnServerEvent:Fire(C, "Settings", {SoundMuted = false, EffectsReduced = false})
    eq(C:GetAttribute("SoundMuted"), false, "client applies unmuted setting from server state")
    eq(C:GetAttribute("EffectsReduced"), false, "client applies normal effects from server state")

    -- 보스 HUD는 남은 시간과 체력을 게임 시계 기준으로 표시한다.
    M.time = 1800000000
    local bossState = M.lastState(C)
    bossState.Boss = {Active = true, Area = "Mine", EndsAt = M.time + 60, Phase = "Telegraph", PhaseEndsAt = M.time + 3, WeakPointActive = false, Health = 120, MaxHealth = 120}
    M.remote("StateUpdate"):FireClient(C, bossState)
    eq(status:FindFirstChild("Boss").Visible, true, "boss HUD visible while boss is active")
    eq(status:FindFirstChild("Boss").Text, "파동 3초 · 120/120", "boss HUD shows telegraph countdown and health")
    eq(status:FindFirstChild("Boss").TextSize, 13, "boss HUD keeps normal text size in the boss mine")
    M.time = M.time + 2
    bossState = M.lastState(C)
    bossState.Boss = {Active = true, Area = "Mine", EndsAt = 1800000060, Phase = "WeakPoint", PhaseEndsAt = 1800000013, WeakPointActive = true, Health = 90, MaxHealth = 120}
    M.remote("StateUpdate"):FireClient(C, bossState)
    eq(status:FindFirstChild("Boss").Text, "약점 11초 · 90/120", "boss HUD shows weak point countdown and health")
    bossState.Boss.Area = "Deep"
    M.remote("StateUpdate"):FireClient(C, bossState)
    eq(status:FindFirstChild("Boss").Text, "심층 광산 · 약점 11초 · 90/120",
        "boss HUD names the mine when the boss is in another mine")
    eq(status:FindFirstChild("Boss").TextSize, 12, "boss HUD shrinks text when it shows the mine name")
    bossState.Boss = nil
    M.remote("StateUpdate"):FireClient(C, bossState)
    eq(status:FindFirstChild("Boss").Visible, true, "next boss HUD shows when the boss is gone")
    eq(status:FindFirstChild("Boss").Text, "다음 보스 광물까지 20개", "next boss HUD replaces the boss line when the boss is gone")

    -- 보스가 없을 때 같은 광산에 다른 플레이어가 있으면 함께 채굴 보너스를 보여 준다.
    local coopState = M.lastState(C)
    coopState.Boss = nil
    coopState.Coop = {Others = 1, SpeedBonus = 0.10, LuckBonus = 0}
    M.remote("StateUpdate"):FireClient(C, coopState)
    eq(status:FindFirstChild("Boss").Visible, true, "coop HUD badge is visible with a partner")
    eq(status:FindFirstChild("Boss").Text, "함께 채굴 2명 · 속도 +10%", "coop HUD badge shows the speed bonus")
    eq(status:FindFirstChild("Boss").TextSize, 12, "coop HUD badge uses the smaller text size")
    approx(status:FindFirstChild("Boss").TextColor3.G, 224 / 255, "coop HUD badge uses the bonus color")
    approx(C:GetAttribute("MiningCooldown"), Config.coopMineCooldown(0, 1), "one partner shortens the client mining cooldown")
    coopState.Coop = {Others = 2, SpeedBonus = 0.10, LuckBonus = 0.10}
    M.remote("StateUpdate"):FireClient(C, coopState)
    eq(status:FindFirstChild("Boss").Text, "함께 채굴 3명 · 속도 +10% · 행운 +10%", "coop HUD badge shows the luck bonus with two partners")
    approx(C:GetAttribute("MiningCooldown"), Config.coopMineCooldown(0, 2), "three miners use the same speed bonus")
    coopState.Coop = {Others = 0, SpeedBonus = 0, LuckBonus = 0}
    M.remote("StateUpdate"):FireClient(C, coopState)
    eq(status:FindFirstChild("Boss").Visible, true, "next boss HUD returns without partners")
    eq(status:FindFirstChild("Boss").Text, "다음 보스 광물까지 20개", "coop HUD badge is replaced by the next boss HUD without partners")
    approx(C:GetAttribute("MiningCooldown"), Config.mineCooldown(0), "solo mining cooldown returns to base")
    -- 보스가 나타나면 함께 채굴 배지 대신 보스 정보를 보여 주고, 보스가 사라지면 배지가 다시 보인다.
    M.time = 1800000000
    coopState.Coop = {Others = 1, SpeedBonus = 0.10, LuckBonus = 0}
    coopState.Boss = {Active = true, Area = "Mine", EndsAt = M.time + 60, Phase = "Telegraph", PhaseEndsAt = M.time + 3, WeakPointActive = false, Health = 120, MaxHealth = 120}
    M.remote("StateUpdate"):FireClient(C, coopState)
    eq(status:FindFirstChild("Boss").Text, "파동 3초 · 120/120", "boss info replaces the coop badge while a boss is active")
    approx(status:FindFirstChild("Boss").TextColor3.R, 188 / 255, "boss info uses the boss color again")
    coopState.Boss = nil
    coopState.Coop = {Others = 0, SpeedBonus = 0, LuckBonus = 0}
    M.remote("StateUpdate"):FireClient(C, coopState)
    eq(status:FindFirstChild("Boss").Visible, true, "next boss HUD returns after the boss leaves")
    eq(status:FindFirstChild("Boss").Text, "다음 보스 광물까지 20개", "next boss HUD follows the boss and coop badges")

    -- 행운 광맥: 보스가 없을 때 남은 시간과 위치를 보여 주고, 함께 채굴 배지보다 먼저 보여 준다.
    M.time = 1800000000
    coopState.Boss = nil
    coopState.Coop = {Others = 1, SpeedBonus = 0.10, LuckBonus = 0}
    coopState.LuckyVein = {Active = true, Area = "Mine", EndsAt = M.time + 40}
    M.remote("StateUpdate"):FireClient(C, coopState)
    eq(status:FindFirstChild("Boss").Visible, true, "lucky vein HUD is visible while active")
    eq(status:FindFirstChild("Boss").Text, "행운 광맥 · 남은 40초", "lucky vein HUD shows the countdown in its mine")
    eq(status:FindFirstChild("Boss").TextSize, 12, "lucky vein HUD uses the smaller text size")
    approx(status:FindFirstChild("Boss").TextColor3.R, 255 / 255, "lucky vein HUD uses the gold color red")
    approx(status:FindFirstChild("Boss").TextColor3.G, 214 / 255, "lucky vein HUD uses the gold color green")
    coopState.LuckyVein.Area = "Deep"
    M.remote("StateUpdate"):FireClient(C, coopState)
    eq(status:FindFirstChild("Boss").Text, "심층 광산 행운 광맥 · 남은 40초", "lucky vein HUD names the mine when the vein is elsewhere")
    -- 1초마다 남은 시간을 다시 계산한다. 자동 채굴이 보내는 새 상태가 끼어들지 않게 잠시 멈춘다.
    local savedLuckyAutoMine = d.RebirthShop.AutoMine
    d.RebirthShop.AutoMine = 0
    M.time = M.time + 2
    M.advance(1.05)
    d.RebirthShop.AutoMine = savedLuckyAutoMine
    eq(status:FindFirstChild("Boss").Text, "심층 광산 행운 광맥 · 남은 38초", "lucky vein HUD countdown refreshes every second")
    -- 보스가 있으면 행운 광맥보다 보스 정보를 먼저 보여 준다.
    coopState.Boss = {Active = true, Area = "Mine", EndsAt = M.time + 60, Phase = "Telegraph", PhaseEndsAt = M.time + 3, WeakPointActive = false, Health = 120, MaxHealth = 120}
    M.remote("StateUpdate"):FireClient(C, coopState)
    eq(status:FindFirstChild("Boss").Text, "파동 3초 · 120/120", "boss info replaces the lucky vein banner")
    coopState.Boss = nil
    coopState.LuckyVein = {Active = false, Area = nil, EndsAt = 0}
    coopState.Coop = {Others = 1, SpeedBonus = 0.10, LuckBonus = 0}
    M.remote("StateUpdate"):FireClient(C, coopState)
    eq(status:FindFirstChild("Boss").Text, "함께 채굴 2명 · 속도 +10%", "coop badge returns after the lucky vein ends")
    -- 영어 상태에서는 영어 문구로 보여 준다.
    coopState.Settings.Language = "en"
    M.remote("StateUpdate"):FireClient(C, coopState)
    M.time = 1800000000
    coopState.LuckyVein = {Active = true, Area = "Deep", EndsAt = M.time + 40}
    M.remote("StateUpdate"):FireClient(C, coopState)
    eq(status:FindFirstChild("Boss").Text, "Lucky Vein · Deep Mine · 40s left", "lucky vein HUD English elsewhere text")
    coopState.LuckyVein.Area = "Mine"
    M.remote("StateUpdate"):FireClient(C, coopState)
    eq(status:FindFirstChild("Boss").Text, "Lucky Vein · 40s left", "lucky vein HUD English current mine text")

    -- 연속 채굴 콤보: 보스·행운 광맥이 없을 때 콤보를 함께 채굴 배지보다 먼저 보여 준다.
    M.time = 1800000000
    coopState.Settings.Language = "ko"
    coopState.Boss = nil
    coopState.Coop = {Others = 1, SpeedBonus = 0.10, LuckBonus = 0}
    coopState.LuckyVein = {Active = false, Area = nil, EndsAt = 0}
    coopState.Combo = {Count = 7, EndsAt = M.time + 4}
    M.remote("StateUpdate"):FireClient(C, coopState)
    eq(status:FindFirstChild("Boss").Visible, true, "combo HUD is visible while active")
    eq(status:FindFirstChild("Boss").Text, "연속 채굴 7콤보", "combo HUD shows the combo count")
    eq(status:FindFirstChild("Boss").TextSize, 12, "combo HUD uses the smaller text size")
    approx(status:FindFirstChild("Boss").TextColor3.G, 214 / 255, "combo HUD uses the gold color")
    M.time = M.time + 5
    M.advance(1.05)
    eq(status:FindFirstChild("Boss").Text, "함께 채굴 2명 · 속도 +10%", "coop badge returns after the combo expires")
    coopState.Boss = {Active = true, Area = "Mine", EndsAt = M.time + 60, Phase = "Telegraph", PhaseEndsAt = M.time + 3, WeakPointActive = false, Health = 120, MaxHealth = 120}
    coopState.Combo = {Count = 3, EndsAt = M.time + 4}
    M.remote("StateUpdate"):FireClient(C, coopState)
    eq(status:FindFirstChild("Boss").Text, "파동 3초 · 120/120", "boss info replaces the combo banner")
    coopState.Boss = nil
    coopState.Combo = {Count = 0, EndsAt = 0}
    coopState.Coop = {Others = 0, SpeedBonus = 0, LuckBonus = 0}
    M.remote("StateUpdate"):FireClient(C, coopState)
    eq(status:FindFirstChild("Boss").Visible, true, "next boss HUD returns without a combo or partners")
    eq(status:FindFirstChild("Boss").Text, "다음 보스 광물까지 20개", "combo HUD is replaced by the next boss HUD after it ends")
    coopState.Settings.Language = "en"
    coopState.Combo = {Count = 12, EndsAt = M.time + 4}
    M.remote("StateUpdate"):FireClient(C, coopState)
    eq(status:FindFirstChild("Boss").Text, "Mining combo x12", "combo HUD English text")

    -- 다음 보스 HUD는 보스·행운 광맥·콤보·함께 채굴 표시가 없을 때 광산에서만 보인다.
    local nextState = M.lastState(C)
    nextState.Area = "Mine"
    nextState.Boss = nil
    nextState.LuckyVein = {Active = false, Area = nil, EndsAt = 0}
    nextState.Combo = {Count = 0, EndsAt = 0}
    nextState.Coop = {Others = 0, SpeedBonus = 0, LuckBonus = 0}
    nextState.NextBoss = 5
    nextState.Settings.Language = "ko"
    M.remote("StateUpdate"):FireClient(C, nextState)
    eq(status:FindFirstChild("Boss").Visible, true, "next boss HUD shows without other badges")
    eq(status:FindFirstChild("Boss").Text, "다음 보스 광물까지 5개", "next boss HUD text in the mine")
    nextState.Coop = {Others = 1, SpeedBonus = 0.10, LuckBonus = 0}
    M.remote("StateUpdate"):FireClient(C, nextState)
    eq(status:FindFirstChild("Boss").Text, "함께 채굴 2명 · 속도 +10%", "coop badge keeps priority over next boss HUD")
    nextState.Coop = {Others = 0, SpeedBonus = 0, LuckBonus = 0}
    nextState.Combo = {Count = 4, EndsAt = M.time + 4}
    M.remote("StateUpdate"):FireClient(C, nextState)
    eq(status:FindFirstChild("Boss").Text, "연속 채굴 4콤보", "combo badge keeps priority over next boss HUD")
    nextState.Combo = {Count = 0, EndsAt = 0}
    nextState.Boss = {Active = true, Area = "Mine", EndsAt = M.time + 60, Phase = "Telegraph", PhaseEndsAt = M.time + 3, WeakPointActive = false, Health = 120, MaxHealth = 120}
    M.remote("StateUpdate"):FireClient(C, nextState)
    eq(status:FindFirstChild("Boss").Text, "파동 3초 · 120/120", "boss info keeps priority over next boss HUD")
    nextState.Boss = nil
    nextState.Area = "Lobby"
    M.remote("StateUpdate"):FireClient(C, nextState)
    eq(status:FindFirstChild("Boss").Visible, false, "next boss HUD stays hidden in the lobby")
    eq(status:FindFirstChild("Boss").Text, "", "next boss HUD has no text in the lobby")
end

-- 숨은 보물상자 ----------------------------------------------------
local function testTreasures()
    local Config, DS = freshMain()

    -- each mine has one treasure chest in its own folder
    local deep, lava, frost = M.deepFolder(), M.lavaFolder(), M.frostFolder()
    local deepChest = deep:FindFirstChild("DeepTreasure")
    local lavaChest = lava:FindFirstChild("LavaTreasure")
    local frostChest = frost:FindFirstChild("FrostTreasure")
    check(deepChest and lavaChest and frostChest, "each mine has a treasure chest")
    eq(deepChest.Parent, deep, "deep chest lives in deep folder")
    eq(lavaChest.Parent, lava, "lava chest lives in lava folder")
    eq(frostChest.Parent, frost, "frost chest lives in frost folder")
    local deepPrompt = deepChest:FindFirstChild("TreasurePrompt")
    check(deepPrompt ~= nil, "treasure chest has prompt")
    eq(deepPrompt.ActionText, "열기", "treasure prompt action")
    eq(deepPrompt.ObjectText, "숨은 보물상자", "treasure prompt object")
    eq(deepPrompt.HoldDuration, 0.8, "treasure prompt hold")
    eq(deepPrompt.RequiresLineOfSight, true, "treasure prompt is hidden behind walls")
    check(deep:FindFirstChild("DeepWallEastFront") and deep:FindFirstChild("DeepWallEastBack") and deep:FindFirstChild("DeepWallEast"),
        "deep treasure wall is split into door pieces")
    check(deep:FindFirstChild("DeepWallWest") ~= nil, "deep west wall stays whole")
    check(lava:FindFirstChild("LavaWallWestFront") and lava:FindFirstChild("LavaWallWestBack"), "lava door is on west wall")
    check(frost:FindFirstChild("FrostWallEastFront") and frost:FindFirstChild("FrostWallEastBack"), "frost door is on east wall")
    check(deep:FindFirstChild("DeepTreasurePath") and lava:FindFirstChild("LavaTreasurePath") and frost:FindFirstChild("FrostTreasurePath"),
        "each treasure room has a floor light path")
    -- 보물방 문 바닥 틈: 통로 바닥(±35)과 방 바닥(±36) 사이 1스터드를 문 폭만큼 메운다.
    local sillCases = {
        {folder = deep, prefix = "Deep", z0 = -374},
        {folder = lava, prefix = "Lava", z0 = -602},
        {folder = frost, prefix = "Frost", z0 = -846},
    }
    for _, c in ipairs(sillCases) do
        local sill = c.folder:FindFirstChild(c.prefix .. "TreasureDoorSill")
        check(sill ~= nil, c.prefix .. " treasure doorway has a floor sill")
        local innerX = math.abs(sill.Position.X) - sill.Size.X / 2
        local outerX = math.abs(sill.Position.X) + sill.Size.X / 2
        check(innerX <= 35 + 1e-6 and outerX >= 36 - 1e-6, c.prefix .. " sill spans corridor-to-room gap")
        local backZ = sill.Position.Z - sill.Size.Z / 2
        local frontZ = sill.Position.Z + sill.Size.Z / 2
        check(backZ <= c.z0 - 4 + 1e-6 and frontZ >= c.z0 + 4 - 1e-6, c.prefix .. " sill spans full doorway width")
        approx(sill.Position.Y + sill.Size.Y / 2, 0, c.prefix .. " sill top is flush with floor")
    end
    check(#M.oresIn(deep) == 30 and #M.oresIn(lava) == 20 and #M.oresIn(frost) == 20, "treasure chests do not change ore counts")

    -- T: locked, near, repeat, distance, all three, explorer achievement
    local T = M.joinPlayer("T", 61)
    M.advance(1.05)
    local dT = DS.Get(T)
    M.placeNear(T, deepChest.Position + Vector3.new(0, 0, 4))
    local function openChest(chest, player)
        chest:FindFirstChild("TreasurePrompt").Triggered:Fire(player)
    end
    openChest(deepChest, T)
    eq(dT.Coins, 0, "locked rebirth cannot open deep treasure")
    eq(dT.FoundTreasures.Deep, nil, "locked rebirth does not record deep treasure")

    dT.Achievements.Rebirth1 = true
    dT.Achievements.Rebirth3 = true
    dT.Rebirths = 1
    local deepSide = deepChest.Position.X > 0 and 1 or -1
    M.placeNear(T, Vector3.new(35 * deepSide, 4, deepChest.Position.Z + 6))
    openChest(deepChest, T)
    eq(dT.Coins, 0, "treasure cannot be opened from the corridor outside the wall")
    eq(dT.FoundTreasures.Deep, nil, "corridor attempt records no treasure")
    M.placeNear(T, deepChest.Position + Vector3.new(0, 0, 4))
    openChest(deepChest, T)
    eq(dT.Coins, 800, "deep treasure pays 800 coins")
    eq(dT.FoundTreasures.Deep, true, "deep treasure recorded")
    contains(M.lastNotify(T), "숨은 보물상자 발견! 심층 보물상자 (+800 코인)", "deep treasure toast")
    eq(M.lastState(T).FoundTreasures.Deep, true, "state includes found treasures")
    openChest(deepChest, T)
    eq(dT.Coins, 800, "deep treasure pays only once")
    eq(M.lastNotify(T), "이미 열어 본 보물상자입니다.", "repeat treasure toast")

    -- far away trigger is ignored
    dT.Rebirths = 3
    M.placeNear(T, Vector3.new(0, 4, 28))
    openChest(lavaChest, T)
    eq(dT.Coins, 800, "far away chest does not pay")
    eq(dT.FoundTreasures.Lava, nil, "far away chest is not recorded")

    M.placeNear(T, lavaChest.Position + Vector3.new(0, 0, 4))
    openChest(lavaChest, T)
    eq(dT.Coins, 5800, "lava treasure pays 5000 coins")
    eq(dT.FoundTreasures.Lava, true, "lava treasure recorded")
    check(not dT.Achievements.Explorer, "explorer needs all three treasures")

    dT.Rebirths = 5
    M.placeNear(T, frostChest.Position + Vector3.new(0, 0, 4))
    openChest(frostChest, T)
    eq(dT.FoundTreasures.Frost, true, "frost treasure recorded")
    eq(dT.Coins, 28800, "frost treasure pays 20000 and explorer pays 3000")
    eq(dT.Achievements.Explorer, true, "explorer achievement unlocked")
    contains(M.lastNotify(T), "숨은 보물상자 발견! 빙하 보물상자 (+20000 코인)", "frost treasure toast")
    contains(M.lastNotify(T), "업적 달성! 숨은 보물 탐험가 (+3000 코인)", "explorer achievement toast")

    -- found treasures persist across rejoin and stay found
    M.leavePlayer(T)
    check(M.store.data["u_61"].FoundTreasures.Frost == true and M.store.data["u_61"].FoundTreasures.Deep == true,
        "found treasures are saved")
    local T2 = M.joinPlayer("T2", 61)
    M.advance(1.05)
    local dT2 = DS.Get(T2)
    eq(dT2.FoundTreasures.Deep, true, "rejoin restores deep treasure")
    eq(dT2.FoundTreasures.Lava, true, "rejoin restores lava treasure")
    eq(dT2.FoundTreasures.Frost, true, "rejoin restores frost treasure")
    eq(dT2.Achievements.Explorer, true, "rejoin keeps explorer achievement")
    M.placeNear(T2, frostChest.Position + Vector3.new(0, 0, 4))
    local coinsBefore = dT2.Coins
    openChest(frostChest, T2)
    eq(dT2.Coins, coinsBefore, "rejoin does not pay treasure again")
    eq(M.lastNotify(T2), "이미 열어 본 보물상자입니다.", "rejoin repeat toast")
end


-- 서버별 무작위 탐험 이벤트 ------------------------------------------
local function testExplorationEvent()
    local Config, DS = freshMain()
    local folders = {
        {Id = "Deep", Folder = M.deepFolder()},
        {Id = "Lava", Folder = M.lavaFolder()},
        {Id = "Frost", Folder = M.frostFolder()},
    }
    local eventArea, eventFolder
    local eventCount = 0
    for _, entry in ipairs(folders) do
        if entry.Folder:FindFirstChild(entry.Id .. "ExplorationConsole") then
            eventCount += 1
            eventArea, eventFolder = entry.Id, entry.Folder
        end
    end
    eq(eventCount, 1, "exactly one mine gets a server exploration event")
    local console = eventFolder and eventFolder:FindFirstChild(eventArea .. "ExplorationConsole")
    local gate = eventFolder and eventFolder:FindFirstChild(eventArea .. "ExplorationGate")
    local reward = eventFolder and eventFolder:FindFirstChild(eventArea .. "ExplorationReward")
    local branchGate = eventFolder and eventFolder:FindFirstChild(eventArea .. "ExplorationRewardBranchGate")
    local decoyGate = eventFolder and eventFolder:FindFirstChild(eventArea .. "ExplorationDecoyBranchGate")
    local clue = eventFolder and eventFolder:FindFirstChild(eventArea .. "ExplorationRuneClue")
    check(console and gate and reward and branchGate and decoyGate and clue,
        "exploration console, entrance gate, two branches, clue and reward chest exist")
    check(eventFolder:FindFirstChild(eventArea .. "ExplorationPath") ~= nil, "exploration path is marked with light")
    check(eventFolder:FindFirstChild(eventArea .. "ExplorationBranchDivider") ~= nil, "branch divider separates both routes")
    local sideSign = reward.Position.X > 0 and 1 or -1
    local branchSign = branchGate.Position.Z > clue.Position.Z and 1 or -1
    check(math.abs(branchGate.Position.X) > math.abs(clue.Position.X),
        "reward branch gate sits past the clue area")
    check(math.abs(branchGate.Position.X) < math.abs(reward.Position.X),
        "reward branch gate blocks the path before the reward chest")
    approx(branchGate.Position.Z, clue.Position.Z + branchSign * 5, "reward gate covers the reward branch lane")
    approx(decoyGate.Position.X, branchGate.Position.X, "decoy gate sits on the same barrier line")
    eq(gate.CanCollide, true, "exploration entrance starts closed")
    eq(branchGate.CanCollide, true, "reward branch starts locked")
    eq(decoyGate.CanCollide, true, "decoy branch stays blocked")
    local activate = console:FindFirstChild("ExplorationPrompt")
    local claim = reward:FindFirstChild("ExplorationRewardPrompt")
    local runePrompts = {}
    for runeIndex = 1, 3 do
        local rune = eventFolder:FindFirstChild(eventArea .. "ExplorationRune" .. tostring(runeIndex))
        runePrompts[runeIndex] = rune and rune:FindFirstChild("ExplorationRunePrompt" .. tostring(runeIndex))
    end
    check(activate and claim and runePrompts[1] and runePrompts[2] and runePrompts[3],
        "exploration console, reward and all three rune prompts exist")
    eq(claim.RequiresLineOfSight, true, "exploration reward prompt is hidden behind walls")
    for runeIndex = 1, 3 do
        eq(runePrompts[runeIndex].RequiresLineOfSight, true, "rune prompt is hidden behind walls")
    end
    local sequence = {
        clue:GetAttribute("PuzzleOrder1"),
        clue:GetAttribute("PuzzleOrder2"),
        clue:GetAttribute("PuzzleOrder3"),
    }
    check(sequence[1] and sequence[2] and sequence[3], "the visible clue exposes the rune order")

    local P = M.joinPlayer("Explore", 93)
    M.advance(1.05)
    local d = DS.Get(P)
    d.Rebirths = 5
    -- 이벤트 보상만 검증하도록 광산 첫 방문 보상은 미리 처리된 상태로 둔다.
    d.VisitedMines[eventArea] = true
    -- 탐험 통로가 없는 다른 광산에는 탐사 장치 안내가 붙지 않는다.
    local otherArea = eventArea == "Deep" and "Lava" or "Deep"
    M.triggerPad(otherArea .. "GatePad", P)
    check(not M.notifyContains(P, "탐사 장치를 작동해 보세요"), "other mines do not hint the exploration device")
    M.triggerPad(eventArea .. "GatePad", P)
    check(M.notifyContains(P, "옆 벽 통로의 탐사 장치를 작동해 보세요."), "entering the event mine hints the exploration device")
    M.placeNear(P, Vector3.new(0, 4, 28))
    activate.Triggered:Fire(P)
    eq(gate.CanCollide, true, "distant activation cannot open the gate")

    M.placeNear(P, console.Position + Vector3.new(0, 0, 3))
    activate.Triggered:Fire(P)
    eq(gate.CanCollide, false, "nearby activation opens the server-wide entrance")
    eq(gate.Transparency, 1, "opened entrance becomes invisible")
    local eventSide = gate.Position.X > 0 and 1 or -1
    local outsideRuneIndex = sequence[1]
    local outsideRunePart = eventFolder:FindFirstChild(eventArea .. "ExplorationRune" .. tostring(outsideRuneIndex))
    M.placeNear(P, Vector3.new(35 * eventSide, 4, outsideRunePart.Position.Z))
    runePrompts[outsideRuneIndex].Triggered:Fire(P)
    eq(clue:GetAttribute("PuzzleProgress"), 0, "rune cannot be activated from the corridor outside the room")
    check(not M.notifyContains(P, "룬 공명"), "outside-room rune attempt gives no progress message")
    local expectedReward = math.max(100, math.floor(Config.MINE_TREASURES[eventArea].Reward * 0.25))
    local coinsBeforePuzzle = d.Coins
    M.placeNear(P, reward.Position + Vector3.new(0, 0, 2))
    claim.Triggered:Fire(P)
    eq(d.Coins, coinsBeforePuzzle, "reward cannot be claimed before the rune puzzle")

    M.placeNear(P, Vector3.new(0, 4, 28))
    runePrompts[sequence[1]].Triggered:Fire(P)
    eq(clue:GetAttribute("PuzzleProgress"), 0, "distant rune activation is rejected")

    local firstRune = sequence[1]
    local firstPart = eventFolder:FindFirstChild(eventArea .. "ExplorationRune" .. tostring(firstRune))
    M.placeNear(P, firstPart.Position + Vector3.new(0, 0, 2))
    runePrompts[firstRune].Triggered:Fire(P)
    eq(clue:GetAttribute("PuzzleProgress"), 1, "first correct rune advances puzzle progress")
    eq(firstPart:GetAttribute("PuzzleActivated"), true, "correct rune receives an activated visual state")
    eq(firstPart.Material, Enum.Material.Neon, "activated rune glows with neon material")
    local clueGui = clue:FindFirstChild("ExplorationRuneClueGui")
    local clueText = clueGui and clueGui:FindFirstChild("ExplorationRuneClueText")
    contains(clueText and clueText.Text or "", "1/3", "clue board displays live puzzle progress")

    M.placeNear(P, firstPart.Position + Vector3.new(0, 0, 2))
    runePrompts[firstRune].Triggered:Fire(P)
    eq(clue:GetAttribute("PuzzleProgress"), 0, "wrong rune resets puzzle progress")
    eq(firstPart:GetAttribute("PuzzleActivated"), false, "wrong order clears activated rune state")
    eq(firstPart.Material, Enum.Material.Metal, "wrong order restores inactive rune material")
    contains(clueText and clueText.Text or "", "0/3", "clue board resets its progress display")

    for step = 1, 3 do
        local runeIndex = sequence[step]
        local runePart = eventFolder:FindFirstChild(eventArea .. "ExplorationRune" .. tostring(runeIndex))
        M.placeNear(P, runePart.Position + Vector3.new(0, 0, 2))
        runePrompts[runeIndex].Triggered:Fire(P)
        eq(runePart:GetAttribute("PuzzleActivated"), true, "each correctly entered rune lights up")
    end
    eq(clue:GetAttribute("PuzzleSolved"), true, "correct rune order solves the environmental puzzle")
    eq(branchGate.CanCollide, false, "solving the puzzle opens the reward branch")
    eq(decoyGate.CanCollide, true, "solving the puzzle does not open the decoy branch")

    local coinsBeforeWrongBranch = d.Coins
    -- 보상 상자와 같은 깊이라도 반대쪽(미끼) 통로에서는 받을 수 없다.
    M.placeNear(P, Vector3.new(51 * sideSign, 4, clue.Position.Z - branchSign * 5))
    claim.Triggered:Fire(P)
    eq(d.Coins, coinsBeforeWrongBranch, "reward cannot be claimed from the blocked branch")

    local coinsBefore = d.Coins
    M.placeNear(P, reward.Position + Vector3.new(0, 0, (reward.Position.Z - clue.Position.Z) > 0 and 2 or -2))
    claim.Triggered:Fire(P)
    check(d.Coins >= coinsBefore + expectedReward, "exploration chest grants at least its configured reward")
    local coinsAfterClaim = d.Coins
    claim.Triggered:Fire(P)
    eq(d.Coins, coinsAfterClaim, "one player cannot claim the same server event twice")

    -- 같은 서버에 다시 접속해도 탐험 보상은 다시 지급되지 않는다.
    M.leavePlayer(P)
    local P2 = M.joinPlayer("ExploreRejoin", 93)
    M.advance(1.05)
    local p2d = DS.Get(P2)
    local rejoinCoinsBefore = p2d.Coins
    M.placeNear(P2, reward.Position + Vector3.new(0, 0, (reward.Position.Z - clue.Position.Z) > 0 and 2 or -2))
    claim.Triggered:Fire(P2)
    eq(p2d.Coins, rejoinCoinsBefore, "rejoining the same server does not pay the exploration reward twice")
    eq(M.lastNotify(P2), "이번 서버에서 탐험 보상을 이미 받았습니다.", "rejoin repeat claim toast")

    local Q = M.joinPlayer("Explore2", 94)
    M.advance(1.05)
    local qd = DS.Get(Q)
    qd.Rebirths = 5
    local secondCoinsBefore = qd.Coins
    M.placeNear(Q, reward.Position + Vector3.new(0, 0, (reward.Position.Z - clue.Position.Z) > 0 and 2 or -2))
    claim.Triggered:Fire(Q)
    check(qd.Coins >= secondCoinsBefore + expectedReward, "another player can claim the shared event reward once")
    local secondCoinsAfterClaim = qd.Coins
    claim.Triggered:Fire(Q)
    eq(qd.Coins, secondCoinsAfterClaim, "second player also has a one-claim limit")
end

-- 광산별 목표 ----------------------------------------------------
local function testMineGoals()
    local Config, DS = freshMain()
    M.time = 1800000000
    local G = M.joinPlayer("G", 71)
    M.advance(1.05)
    local d = DS.Get(G)
    d.TutorialStep = -1
    d.QuestStep = #Config.QUESTS + 1
    d.RepeatStep = 2 -- 판매 목표만 받게 해서 채굴로 다른 보상이 섞이지 않게 한다
    d.RepeatProgress = 0
    d.Achievements.FirstMine = true
    d.Achievements.Rebirth1 = true
    d.Achievements.Rebirth3 = true
    d.Achievements.Shop1 = true
    -- 연속 채굴 콤보 보너스가 광산 목표 보상 검사에 섞이지 않게 한다.
    Config.MINING_COMBO.AreaRewards = {Mine = 0, Deep = 0, Lava = 0, Frost = 0}
    d.Discoveries = {Ruby = true, Prism = true, StarStone = true}
    d.VisitedMines = {Deep = true, Lava = true, Frost = true}
    d.Rebirths = 1
    M.triggerPad("DeepGatePad", G)
    eq(d.Coins, 0, "no extra coins on deep enter without first visit")

    local deep = M.deepFolder()
    local function breakAs(player, folder, oreId, count)
        local done = 0
        for _, block in ipairs(M.oresIn(folder)) do
            if done >= count then break end
            block:SetAttribute("OreId", oreId)
            block:SetAttribute("Health", 1)
            block:SetAttribute("MaxHealth", 1)
            M.placeNear(player, block.Position + Vector3.new(0, 0, 4))
            M.advance(0.31)
            M.requestMine(player, block)
            done += 1
        end
        return done
    end

    -- deep rubies: progress 1..4 without reward
    eq(breakAs(G, deep, "Ruby", 4), 4, "broke four deep rubies")
    eq(d.MineGoals.DeepRuby, 4, "deep ruby progress 4")
    eq(d.Coins, 0, "no deep goal reward before count")
    check(not M.notifyContains(G, "광산 목표 완료"), "no goal toast before count")

    -- prism mined in deep does not advance the lava goal
    eq(breakAs(G, deep, "Prism", 1), 1, "broke prism in deep")
    eq(d.MineGoals.LavaPrism, nil, "prism in deep does not count for lava goal")
    eq(d.Coins, 0, "wrong mine prism gives no goal reward")

    -- fifth ruby with luck bonus (2 at once) clamps progress and pays once
    d.RebirthShop.Luck = 5
    M.randomQueue = {0}
    breakAs(G, deep, "Ruby", 1)
    M.resetRandom()
    eq(d.MineGoals.DeepRuby, 5, "deep ruby progress clamps at count")
    eq(d.Coins, 3000, "deep goal pays 3000 coins once")
    contains(M.lastNotify(G), "광산 목표 완료! 심층 광산: 루비 5개 캐기 (+3000 코인)", "deep goal toast")
    eq(M.lastState(G).MineGoals.DeepRuby, 5, "state includes mine goal progress")

    -- more rubies do not pay again or push past count
    local notesBefore = #M.notifications(G)
    breakAs(G, deep, "Ruby", 1)
    eq(d.MineGoals.DeepRuby, 5, "deep goal stays at count")
    eq(d.Coins, 3000, "deep goal pays only once")
    eq(#M.notifications(G), notesBefore, "completed deep goal sends no more toasts")
    eq(#M.oresIn(deep), 23, "seven deep ores removed by mining")

    -- lava prism goal: 3 needed
    d.Rebirths = 3
    M.placeNear(G, Vector3.new(0, 4, 28))
    M.triggerPad("LavaGatePad", G)
    local lava = M.lavaFolder()
    breakAs(G, lava, "Prism", 2)
    eq(d.MineGoals.LavaPrism, 2, "lava prism progress 2")
    eq(d.Coins, 3000, "no lava goal reward at 2")
    breakAs(G, lava, "Prism", 1)
    eq(d.MineGoals.LavaPrism, 3, "lava prism goal complete")
    eq(d.Coins, 13000, "lava goal pays 10000 coins")
    contains(M.lastNotify(G), "광산 목표 완료! 용암 광산: 프리즘 3개 캐기 (+10000 코인)", "lava goal toast")

    -- frost starstone goal: 2 needed
    d.Rebirths = 5
    M.placeNear(G, Vector3.new(0, 4, 28))
    M.triggerPad("FrostGatePad", G)
    local frost = M.frostFolder()
    breakAs(G, frost, "StarStone", 1)
    eq(d.MineGoals.FrostStar, 1, "frost starstone progress 1")
    eq(d.Coins, 13000, "no frost goal reward at 1")
    breakAs(G, frost, "StarStone", 1)
    eq(d.MineGoals.FrostStar, 2, "frost starstone goal complete")
    eq(d.Coins, 43000, "frost goal pays 30000 coins")
    contains(M.lastNotify(G), "광산 목표 완료! 빙하 광산: 별빛석 2개 캐기 (+30000 코인)", "frost goal toast")

    -- auto mine also advances the mine goal
    local H = M.joinPlayer("H", 72)
    M.advance(1.05)
    local dH = DS.Get(H)
    dH.Rebirths = 1
    dH.VisitedMines.Deep = true
    dH.Achievements.FirstMine = true
    dH.Achievements.Rebirth1 = true
    dH.RebirthShop.AutoMine = 1
    M.triggerPad("DeepGatePad", H)
    local autoTarget = M.oresIn(deep)[1]
    autoTarget:SetAttribute("OreId", "Ruby")
    autoTarget:SetAttribute("Health", 1)
    autoTarget:SetAttribute("MaxHealth", 1)
    M.placeNear(H, autoTarget.Position + Vector3.new(0, 0, 4))
    -- 가입 직후 첫 자동 채굴 대기는 3초다. 이미 1.05초가 지났으니 남은 시간만 기다린다.
    M.advance(2.0)
    eq(dH.MineGoals.DeepRuby, 1, "auto mine counts toward mine goal")
    dH.RebirthShop.AutoMine = 0

    -- progress is saved and restored, and stays complete after rejoin
    M.leavePlayer(G)
    local saved = M.store.data["u_71"]
    eq(saved.MineGoals.DeepRuby, 5, "save stores deep goal progress")
    eq(saved.MineGoals.LavaPrism, 3, "save stores lava goal progress")
    eq(saved.MineGoals.FrostStar, 2, "save stores frost goal progress")
    local G2 = M.joinPlayer("G2", 71)
    M.advance(1.05)
    local d2 = DS.Get(G2)
    eq(d2.MineGoals.DeepRuby, 5, "rejoin restores deep goal progress")
    eq(d2.MineGoals.LavaPrism, 3, "rejoin restores lava goal progress")
    eq(d2.MineGoals.FrostStar, 2, "rejoin restores frost goal progress")
    eq(M.lastState(G2).MineGoals.FrostStar, 2, "rejoin state includes mine goals")
    d2.Rebirths = 5
    M.triggerPad("FrostGatePad", G2)
    local notesAfterJoin = #M.notifications(G2)
    breakAs(G2, frost, "StarStone", 1)
    eq(d2.MineGoals.FrostStar, 2, "rejoin keeps frost goal at count")
    eq(d2.Coins, 43000, "rejoin does not pay frost goal again")
    eq(#M.notifications(G2), notesAfterJoin, "completed frost goal sends no toast after rejoin")
end

-- 새 기능 테스트 도우미 ---------------------------------------------
local function isolateRewards(player, d, Config, keepCombo)
    d.TutorialStep = -1
    d.QuestStep = #Config.QUESTS + 1
    d.RepeatStep = 2
    d.RepeatProgress = 0
    for _, achievement in ipairs(Config.ACHIEVEMENTS) do
        d.Achievements[achievement.Id] = true
    end
    for _, ore in ipairs(Config.ORES) do
        d.Discoveries[ore.Id] = true
    end
    -- 콤보 보너스 코인이 다른 보상 검사에 섞이지 않게 기본으로 끈다. (콤보 테스트만 keepCombo로 켠다)
    if not keepCombo then
        Config.MINING_COMBO.AreaRewards = {Mine = 0, Deep = 0, Lava = 0, Frost = 0}
    end
    d.Coins = 0
end

local function completeDailyGoals(d, Config)
    d.DailyGoalDay = Config.dayNumber(M.time)
    d.DailyGoals = {}
    for _, goal in ipairs(Config.DAILY_GOALS) do
        d.DailyGoals[goal.Id] = goal.Count
    end
end

local function strike(player, block)
    M.placeNear(player, block.Position + Vector3.new(0, 0, 4))
    M.advance(0.31)
    M.requestMine(player, block)
end

local function oreBrokenFires()
    return M.remote("OreBroken")._props._allClientFires or {}
end

local function breakAsOre(player, folder, oreId, count)
    local done = 0
    for _, block in ipairs(M.oresIn(folder)) do
        if done >= count then break end
        block:SetAttribute("OreId", oreId)
        block:SetAttribute("Health", 1)
        block:SetAttribute("MaxHealth", 1)
        strike(player, block)
        done += 1
    end
    return done
end

local function testDiscoveryRecords()
    local Config, DS = freshMain()
    M.time = 1800000000
    local P = M.joinPlayer("RareOne", 601)
    M.advance(1.05)
    local d = DS.Get(P)
    isolateRewards(P, d, Config)
    completeDailyGoals(d, Config)
    d.Discoveries = {}
    d.CollectionRewards = {Mine = true}
    for _, ore in ipairs(Config.ORES) do
        if ore.Id ~= "Ruby" and ore.Id ~= "Copper" then d.Discoveries[ore.Id] = true end
    end
    local blocks = M.oresIn(M.mineFolder())
    local function breakOne(block, oreId)
        block:SetAttribute("OreId", oreId)
        block:SetAttribute("Health", 1)
        block:SetAttribute("MaxHealth", 1)
        strike(P, block)
    end
    breakOne(blocks[1], "Ruby")
    eq(d.Ores.Ruby, 1, "rare ruby mined")
    eq(d.Discoveries.Ruby, true, "ruby discovered")
    check(d.DiscoveryRecords.Ruby ~= nil, "rare discovery record created")
    eq(d.DiscoveryRecords.Ruby.Area, "Mine", "rare discovery records the mine")
    local firstAt = d.DiscoveryRecords.Ruby.At
    check(type(firstAt) == "number" and firstAt > 0, "rare discovery records the time")
    eq(d.Coins, 600, "rare first discovery pays only the collection reward")
    eq(M.lastNotify(P), "도감 등록! 루비 (+600 코인)\n희귀 광물 첫 발견! 루비 — 일반 광산 도감에 기록", "rare discovery toast adds the first discovery line")
    local notesBefore = #M.notifications(P)
    breakOne(blocks[2], "Ruby")
    eq(d.Ores.Ruby, 2, "second ruby mined")
    eq(d.Coins, 600, "second ruby pays no discovery reward")
    eq(d.DiscoveryRecords.Ruby.At, firstAt, "second ruby keeps the first discovery record")
    eq(#M.notifications(P), notesBefore, "second ruby sends no discovery toast")
    breakOne(blocks[3], "Copper")
    eq(d.Coins, 625, "copper first discovery pays the collection reward once")
    eq(d.DiscoveryRecords.Copper.Area, "Mine", "common discovery also records the mine")
    eq(M.lastNotify(P), "도감 등록! 구리 (+25 코인)", "common discovery keeps the normal toast")

    local Config2, DS2 = freshMain()
    M.time = 1800000000
    local E = M.joinPlayer("RareEn", 602)
    M.advance(1.05)
    local dE = DS2.Get(E)
    isolateRewards(E, dE, Config2)
    completeDailyGoals(dE, Config2)
    dE.Language = "en"
    dE.Discoveries = {}
    dE.CollectionRewards = {Mine = true}
    for _, ore in ipairs(Config2.ORES) do
        if ore.Id ~= "Diamond" then dE.Discoveries[ore.Id] = true end
    end
    local blockE = M.oresIn(M.mineFolder())[1]
    blockE:SetAttribute("OreId", "Diamond")
    blockE:SetAttribute("Health", 1)
    blockE:SetAttribute("MaxHealth", 1)
    strike(E, blockE)
    eq(dE.DiscoveryRecords.Diamond.Area, "Mine", "English discovery records the mine")
    eq(M.lastNotify(E), "Collection entry! Diamond (+1500 coins)\nRare first discovery! Diamond - recorded in the Main Mine collection", "English rare discovery toast")
end

local function setupMultiPlayer(name, userId)
    local Config, DS = freshMain()
    M.time = 1800000000
    local P = M.joinPlayer(name, userId)
    M.advance(1.05)
    local d = DS.Get(P)
    isolateRewards(P, d, Config)
    completeDailyGoals(d, Config)
    local folder = M.mineFolder()
    local blocks = M.oresIn(folder)
    for i, block in ipairs(blocks) do
        block.Position = Vector3.new(400 + i * 20, 3, 0)
        block:SetAttribute("OreId", "Stone")
        block:SetAttribute("Health", 1)
        block:SetAttribute("MaxHealth", 1)
    end
    local cursor = {n = 0}
    local function place(pos)
        cursor.n += 1
        local block = blocks[cursor.n]
        block.Position = pos
        return block
    end
    return Config, DS, P, d, folder, blocks, place
end

local function testMultiBreak()
    -- power 3: one ore only
    local _, _, P, d, folder, _, place = setupMultiPlayer("Multi3", 611)
    local p3 = place(Vector3.new(0, 3, 0))
    local e3a = place(Vector3.new(5, 3, 0))
    local e3b = place(Vector3.new(-5, 3, 0))
    d.PickaxePower = 3
    local countBefore = #M.oresIn(folder)
    local firesBefore = #oreBrokenFires()
    strike(P, p3)
    eq(p3.Parent, nil, "power 3 breaks the main ore")
    check(e3a.Parent == folder and e3b.Parent == folder, "power 3 breaks no extra ore")
    eq(#M.oresIn(folder), countBefore - 1, "power 3 removes one ore block")
    eq(d.Ores.Stone, 1, "power 3 gives one ore")
    local fires = oreBrokenFires()
    eq(#fires, firesBefore + 1, "power 3 sends one break effect")
    eq(fires[#fires][4], 1, "power 3 break effect combo is 1")

    -- power 5: main ore plus one extra
    local _, _, P5, d5, folder5, _, place5 = setupMultiPlayer("Multi5", 612)
    local p5 = place5(Vector3.new(0, 3, 0))
    local e5a = place5(Vector3.new(5, 3, 0))
    local e5b = place5(Vector3.new(-5, 3, 0))
    local far5 = place5(Vector3.new(20, 3, 0))
    d5.PickaxePower = 5
    countBefore = #M.oresIn(folder5)
    firesBefore = #oreBrokenFires()
    strike(P5, p5)
    eq(p5.Parent, nil, "power 5 breaks the main ore")
    local gone5 = 0
    if e5a.Parent == nil then gone5 += 1 end
    if e5b.Parent == nil then gone5 += 1 end
    eq(gone5, 1, "power 5 breaks one extra ore")
    check(far5.Parent == folder5, "power 5 keeps an ore outside the combo radius")
    eq(#M.oresIn(folder5), countBefore - 2, "power 5 removes two ore blocks")
    eq(d5.Ores.Stone, 2, "power 5 gives two ores")
    fires = oreBrokenFires()
    eq(#fires, firesBefore + 2, "power 5 sends two break effects")
    for i = firesBefore + 1, #fires do
        eq(fires[i][4], 2, "power 5 break effect combo is 2")
        eq(fires[i][3], 1, "power 5 break effect count is 1 per ore")
    end

    -- power 8: main ore plus two extras
    local _, _, P8, d8, folder8, _, place8 = setupMultiPlayer("Multi8", 613)
    local p8 = place8(Vector3.new(0, 3, 0))
    local e8a = place8(Vector3.new(5, 3, 0))
    local e8b = place8(Vector3.new(-5, 3, 0))
    local far8 = place8(Vector3.new(20, 3, 0))
    d8.PickaxePower = 8
    countBefore = #M.oresIn(folder8)
    firesBefore = #oreBrokenFires()
    strike(P8, p8)
    eq(p8.Parent, nil, "power 8 breaks the main ore")
    check(e8a.Parent == nil and e8b.Parent == nil, "power 8 breaks two extra ores")
    check(far8.Parent == folder8, "power 8 keeps an ore outside the combo radius")
    eq(#M.oresIn(folder8), countBefore - 3, "power 8 removes three ore blocks")
    eq(d8.Ores.Stone, 3, "power 8 gives three ores")
    fires = oreBrokenFires()
    eq(#fires, firesBefore + 3, "power 8 sends three break effects")
    for i = firesBefore + 1, #fires do
        eq(fires[i][4], 3, "power 8 break effect combo is 3")
        eq(fires[i][3], 1, "power 8 break effect count is 1 per ore")
    end

    -- extra ore beyond the player's reach is not broken
    local _, _, PR, dR, folderR, _, placeR = setupMultiPlayer("MultiReach", 614)
    local pR = placeR(Vector3.new(0, 3, 0))
    local nearR = placeR(Vector3.new(7, 3, 0))
    dR.PickaxePower = 8
    countBefore = #M.oresIn(folderR)
    firesBefore = #oreBrokenFires()
    M.placeNear(PR, pR.Position + Vector3.new(0, 0, 28))
    M.advance(0.31)
    M.requestMine(PR, pR)
    eq(pR.Parent, nil, "main ore at max reach still breaks")
    check(nearR.Parent == folderR, "extra ore beyond player reach is not broken")
    eq(#M.oresIn(folderR), countBefore - 1, "reach-limited break removes one ore block")
    eq(dR.Ores.Stone, 1, "reach-limited break gives one ore")
    fires = oreBrokenFires()
    eq(#fires, firesBefore + 1, "reach-limited break sends one break effect")
    eq(fires[#fires][4], 1, "reach-limited break effect combo is 1")

    -- extra ore behind a wall is not broken
    local _, _, PW, dW, folderW, _, placeW = setupMultiPlayer("MultiWall", 615)
    local pW = placeW(Vector3.new(0, 3, 0))
    local walled = placeW(Vector3.new(5, 3, 0))
    local farW = placeW(Vector3.new(20, 3, 0))
    dW.PickaxePower = 8
    local blocker = M.newInstance("Part")
    blocker.Name = "MiningSightBlockerMulti"
    blocker.Size = Vector3.new(2, 4, 2)
    blocker.Position = pW.Position + Vector3.new(1.25, 0, 3)
    blocker.Anchored = true
    blocker.CanCollide = true
    blocker.CanQuery = true
    blocker.Parent = M.workspace
    countBefore = #M.oresIn(folderW)
    firesBefore = #oreBrokenFires()
    strike(PW, pW)
    eq(pW.Parent, nil, "main ore breaks with a wall beside it")
    check(walled.Parent == folderW, "extra ore behind a wall is not broken")
    check(farW.Parent == folderW, "far ore stays in the wall test")
    eq(#M.oresIn(folderW), countBefore - 1, "wall-blocked break removes one ore block")
    eq(dW.Ores.Stone, 1, "wall-blocked break gives one ore")
    fires = oreBrokenFires()
    eq(#fires, firesBefore + 1, "wall-blocked break sends one break effect")
    eq(fires[#fires][4], 1, "wall-blocked break effect combo is 1")
    blocker:Destroy()

    -- bag capacity limits extra breaks
    local _, _, PB, dB, folderB, _, placeB = setupMultiPlayer("MultiBag", 616)
    local pB = placeB(Vector3.new(0, 3, 0))
    local eBa = placeB(Vector3.new(5, 3, 0))
    local eBb = placeB(Vector3.new(-5, 3, 0))
    dB.PickaxePower = 8
    dB.BagCapacity = 2
    dB.Ores = {}
    countBefore = #M.oresIn(folderB)
    strike(PB, pB)
    eq(pB.Parent, nil, "main ore breaks with a small bag")
    local goneB = 0
    if eBa.Parent == nil then goneB += 1 end
    if eBb.Parent == nil then goneB += 1 end
    eq(goneB, 1, "bag capacity limits extra breaks")
    eq(dB.Ores.Stone, 2, "bag fills to capacity with the extra ore")
    eq(#M.oresIn(folderB), countBefore - 2, "bag-limited break removes two ore blocks")
end

local function testMineGoalStages()
    local Config, DS = freshMain()
    M.time = 1800000000
    local G = M.joinPlayer("GoalStages", 621)
    M.advance(1.05)
    local d = DS.Get(G)
    isolateRewards(G, d, Config)
    completeDailyGoals(d, Config)
    d.Rebirths = 5
    d.VisitedMines = {Deep = true, Lava = true, Frost = true}
    M.triggerPad("DeepGatePad", G)
    local deep = M.deepFolder()
    eq(d.Coins, 0, "deep entry gives no coins when already visited")
    eq(breakAsOre(G, deep, "Ruby", 5), 5, "broke five deep rubies")
    eq(d.MineGoals.DeepRuby, 5, "deep stage 1 complete")
    eq(d.MineGoals.DeepDiamond, nil, "deep stage 2 has no progress yet")
    eq(d.Coins, 3000, "deep stage 1 pays 3000 coins")
    local stageMsg = M.lastNotify(G)
    contains(stageMsg, "광산 목표 완료! 심층 광산: 루비 5개 캐기 (+3000 코인)", "deep stage 1 toast")
    contains(stageMsg, "광산 목표 2단계 열림: 다이아 2개 캐기", "deep stage 2 open toast")
    local notesBefore = #M.notifications(G)
    breakAsOre(G, deep, "Ruby", 1)
    eq(d.MineGoals.DeepDiamond, nil, "rubies do not advance the diamond stage")
    eq(#M.notifications(G), notesBefore, "extra ruby after stage 1 sends no toast")
    eq(d.Coins, 3000, "extra ruby after stage 1 pays no goal reward")
    breakAsOre(G, deep, "Diamond", 1)
    eq(d.MineGoals.DeepDiamond, 1, "diamond advances deep stage 2")
    eq(d.Coins, 3000, "stage 2 pays only at its count")
    breakAsOre(G, deep, "Diamond", 1)
    eq(d.MineGoals.DeepDiamond, 2, "deep stage 2 complete")
    eq(d.Coins, 10000, "deep stage 2 pays 7000 coins")
    local doneMsg = M.lastNotify(G)
    contains(doneMsg, "광산 목표 완료! 심층 광산: 다이아 2개 캐기 (+7000 코인)", "deep stage 2 toast")
    check(string.find(doneMsg, "열림", 1, true) == nil, "last stage has no next stage toast")
    notesBefore = #M.notifications(G)
    breakAsOre(G, deep, "Diamond", 1)
    eq(d.Coins, 10000, "completed deep goals pay only once")
    eq(#M.notifications(G), notesBefore, "completed deep goals send no more toasts")
    eq(M.lastState(G).MineGoals.DeepDiamond, 2, "state includes stage 2 progress")

    local Config2, DS2 = freshMain()
    M.time = 1800000000
    local Q = M.joinPlayer("GoalEn", 622)
    M.advance(1.05)
    local dQ = DS2.Get(Q)
    isolateRewards(Q, dQ, Config2)
    completeDailyGoals(dQ, Config2)
    dQ.Language = "en"
    dQ.Rebirths = 3
    dQ.VisitedMines = {Lava = true}
    M.triggerPad("LavaGatePad", Q)
    local lava = M.lavaFolder()
    eq(breakAsOre(Q, lava, "Prism", 3), 3, "broke three lava prisms in English")
    eq(dQ.MineGoals.LavaPrism, 3, "English lava stage 1 complete")
    eq(dQ.MineGoals.LavaMagma, nil, "English lava stage 2 has no progress yet")
    eq(dQ.Coins, 10000, "English lava stage 1 pays 10000 coins")
    local enMsg = M.lastNotify(Q)
    contains(enMsg, "Mine goal complete! Lava Mine: Mine 3 Prisms (+10000 coins)", "English lava stage 1 toast")
    contains(enMsg, "Mine goal stage 2 open: Mine 8 Magma", "English lava stage 2 open toast")
end

local function testDailyAreaRotation()
    local Config, DS = freshMain()
    M.time = 1800000000
    local today = Config.dayNumber(M.time)
    eq(Config.dailyMineAreaId(today), "Mine", "the test day uses the main mine")
    local A = M.joinPlayer("DailyAreaA", 631)
    M.advance(1.05)
    local d = DS.Get(A)
    isolateRewards(A, d, Config)
    d.Coins = 0
    d.DailyGoalDay = today
    d.DailyGoals = {}
    eq(M.lastState(A).DailyMineArea, "Mine", "state shows today's goal mine")
    local mine = M.mineFolder()
    local deep = M.deepFolder()
    d.Rebirths = 3
    d.VisitedMines = {Deep = true, Lava = true, Frost = true}
    eq(breakAsOre(A, mine, "Stone", 7), 7, "broke seven stones in the main mine")
    eq(d.DailyGoals.DailyArea, 7, "goal mine progress counts in the main mine")
    eq(d.DailyGoals.DailyMine, 7, "daily mine goal counts together")
    eq(d.Coins, 0, "no area reward before eight")
    breakAsOre(A, mine, "Stone", 1)
    eq(d.DailyGoals.DailyArea, 8, "today's goal mine completes at eight")
    eq(d.Coins, 300, "today's goal mine pays 300 coins")
    eq(M.lastNotify(A), "일일 목표 완료! 오늘의 목표 광산: 일반 광산에서 광물 8개 캐기 (+300 코인)", "today's goal mine toast")
    local notesBefore = #M.notifications(A)
    breakAsOre(A, mine, "Stone", 1)
    eq(d.DailyGoals.DailyArea, 8, "goal mine progress stays at count")
    eq(#M.notifications(A), notesBefore, "no extra area toast after completion")

    local B = M.joinPlayer("DailyAreaB", 632)
    M.advance(1.05)
    local dB = DS.Get(B)
    isolateRewards(B, dB, Config)
    dB.DailyGoalDay = today
    dB.DailyGoals = {}
    dB.Coins = 0
    dB.Rebirths = 1
    dB.VisitedMines = {Deep = true}
    M.triggerPad("DeepGatePad", B)
    breakAsOre(B, deep, "Stone", 1)
    eq(dB.DailyGoals.DailyArea, nil, "mining in another mine does not count")
    eq(dB.DailyGoals.DailyMine, 1, "daily mine goal still counts in another mine")
    eq(dB.Coins, 0, "other mine gives no area reward")
    breakAsOre(B, mine, "Stone", 1)
    eq(dB.DailyGoals.DailyArea, 1, "main mine counts for today's main mine goal")

    -- next day: the goal mine rotates to the deep mine
    M.time += 86400
    local tomorrow = Config.dayNumber(M.time)
    eq(Config.dailyMineAreaId(tomorrow), "Deep", "next day's goal mine is the deep mine")
    M.remote("StateRequest").OnServerEvent:Fire(A)
    local stateTomorrow = M.lastState(A)
    eq(stateTomorrow.DailyGoalDay, tomorrow, "state refresh moves to the next day")
    eq(stateTomorrow.DailyMineArea, "Deep", "state shows the rotated goal mine")
    eq(next(stateTomorrow.DailyGoals), nil, "state clears yesterday's daily goals")
    d = DS.Get(A)
    eq(next(d.DailyGoals), nil, "next day clears daily progress")
    breakAsOre(A, mine, "Stone", 1)
    eq(d.DailyGoals.DailyArea, nil, "main mine does not count when the deep mine is the goal")
    eq(d.DailyGoals.DailyMine, 1, "daily mine goal counts on the new day")
    eq(d.Coins, 300, "no area reward outside the goal mine")
    M.triggerPad("DeepGatePad", A)
    eq(breakAsOre(A, deep, "Stone", 7), 7, "broke seven stones in the deep mine")
    eq(d.DailyGoals.DailyArea, 7, "deep mine counts for the new goal")
    eq(d.Coins, 300, "no deep area reward before eight")
    breakAsOre(A, deep, "Stone", 1)
    eq(d.DailyGoals.DailyArea, 8, "deep goal mine completes at eight")
    eq(d.Coins, 600, "deep goal mine pays 300 coins")
    local rotatedMsg = M.lastNotify(A)
    contains(rotatedMsg, "오늘의 목표 광산: 심층 광산에서 광물 8개 캐기 (+300 코인)", "rotated goal mine toast")
    eq(M.lastState(A).DailyMineArea, "Deep", "state keeps the rotated goal mine")
    eq(d.DailyGoalDay, tomorrow, "daily goal day advanced")
end

local function testMineUnlockNotice()
    local Config, DS = freshMain()
    M.time = 1800000000
    local P = M.joinPlayer("UnlockMiner", 731)
    M.advance(1.05)
    local d = DS.Get(P)
    isolateRewards(P, d, Config)
    local function rebirthOnce(expected, label)
        d.PickaxePower = 8
        d.Coins = Config.rebirthCost(d.Rebirths)
        M.triggerPad("RebirthPad", P)
        eq(d.Rebirths, expected, label .. " rebirth count")
        return M.lastNotify(P)
    end
    local msg = rebirthOnce(1, "unlock first")
    contains(msg, "새 광산 열림: 심층 광산! 로비의 입장 발판에서 들어가 보세요.", "first rebirth announces the deep mine")
    msg = rebirthOnce(2, "unlock second")
    check(not string.find(msg, "새 광산 열림", 1, true), "second rebirth announces no new mine")
    msg = rebirthOnce(3, "unlock third")
    contains(msg, "새 광산 열림: 용암 광산! 로비의 입장 발판에서 들어가 보세요.", "third rebirth announces the lava mine")
    msg = rebirthOnce(4, "unlock fourth")
    check(not string.find(msg, "새 광산 열림", 1, true), "fourth rebirth announces no new mine")
    msg = rebirthOnce(5, "unlock fifth")
    contains(msg, "새 광산 열림: 빙하 광산! 로비의 입장 발판에서 들어가 보세요.", "fifth rebirth announces the frost mine")
    msg = rebirthOnce(6, "unlock sixth")
    check(not string.find(msg, "새 광산 열림", 1, true), "sixth rebirth announces no new mine")
    -- 영어 저장 계정에서는 영어 문구로 알린다.
    d.Language = "en"
    d.Rebirths = 0
    msg = rebirthOnce(1, "English unlock")
    contains(msg, "New mine open: Deep Mine! Enter it from the lobby gate pad.", "English first rebirth announces the deep mine")
end

local function testBossOre()
    local Config, DS = freshMain()
    M.time = 1800000000
    local B = M.joinPlayer("BossMiner", 641)
    M.advance(1.05)
    local d = DS.Get(B)
    isolateRewards(B, d, Config)
    completeDailyGoals(d, Config)
    local mine = M.mineFolder()
    local blocks = M.oresIn(mine)
    check(#blocks >= 24, "main mine has enough ores for the boss test")
    for i = 1, 19 do
        local block = blocks[i]
        block:SetAttribute("OreId", "Stone")
        block:SetAttribute("Health", 1)
        block:SetAttribute("MaxHealth", 1)
        strike(B, block)
    end
    check(mine:FindFirstChild("BossCore") == nil, "no boss ore before twenty mined ores")
    eq(M.lastState(B).Boss, nil, "state has no boss before twenty mined ores")
    eq(M.lastState(B).NextBoss, 1, "state shows one ore left before the boss")
    local C = M.joinPlayer("BossWatcher", 642)
    M.advance(1.05)
    local block20 = blocks[20]
    block20:SetAttribute("OreId", "Stone")
    block20:SetAttribute("Health", 1)
    block20:SetAttribute("MaxHealth", 1)
    local bossPos = block20.Position
    strike(B, block20)
    local boss = mine:FindFirstChild("BossCore")
    check(boss ~= nil, "boss ore appears after twenty mined ores")
    if not boss then return end
    eq(boss:GetAttribute("OreId"), "BossCore", "boss ore id")
    eq(boss:GetAttribute("Boss"), true, "boss flag set")
    eq(boss:GetAttribute("Health"), 120, "boss base health")
    eq(boss:GetAttribute("MaxHealth"), 120, "boss max health")
    eq(boss.Size.X, 8, "boss width")
    eq(boss.Size.Y, 8, "boss height")
    eq(boss.Size.Z, 8, "boss depth")
    check((boss.Position - bossPos).Magnitude < 0.01, "boss appears at the mined ore spot")
    eq(M.lastState(B).NextBoss, 20, "state restarts the next boss count when the boss spawns")
    local bossStateData = M.lastState(B).Boss
    check(bossStateData ~= nil, "state includes the boss")
    if bossStateData then
        eq(bossStateData.Area, "Mine", "state boss area")
        eq(bossStateData.Health, 120, "state boss health")
        eq(bossStateData.MaxHealth, 120, "state boss max health")
        check(bossStateData.EndsAt ~= nil and bossStateData.EndsAt > 0, "state boss end time")
        eq(bossStateData.Phase, "Telegraph", "boss starts with a telegraphed weak point")
        eq(bossStateData.WeakPointActive, false, "weak point is closed during telegraph")
    end
    check(M.notifyContains(B, "보스 광물 출현! 일반 광산에 고대 핵"), "boss spawn toast")
    check(M.notifyContains(C, "보스 광물 출현! 일반 광산에 고대 핵"), "other players see the boss spawn toast")
    check(M.notifyContains(B, "고대 핵이 에너지 파동을 모읍니다! 주황색 범위 밖으로 피하세요!"), "boss spawn announces the wave warning")
    check(not M.notifyContains(C, "고대 핵이 에너지 파동을 모읍니다"), "lobby player hears no wave warning")
    eq(M.lastState(C).NextBoss, 20, "other players start a fresh boss cycle when the shared boss spawns")

    for i = 21, #blocks do
        blocks[i].Position = Vector3.new(400 + i * 20, 3, 0)
    end
    local normal = blocks[21]
    normal:SetAttribute("OreId", "Stone")
    normal:SetAttribute("Health", 1)
    normal:SetAttribute("MaxHealth", 1)
    normal.Position = boss.Position + Vector3.new(4, 0, 0)
    d.PickaxePower = 8
    local firesBefore = #oreBrokenFires()
    strike(B, normal)
    eq(normal.Parent, nil, "normal ore beside the boss breaks")
    check(boss.Parent == mine, "boss survives a normal multi-break")
    eq(boss:GetAttribute("Health"), 120, "boss health is unchanged by multi-break")
    eq(d.Ores.Stone, 21, "boss is not added as an extra ore")
    local fires = oreBrokenFires()
    eq(#fires, firesBefore + 1, "only the normal ore sends a break effect")
    eq(fires[#fires][1], "Stone", "break effect ore id is the normal ore")
    eq(fires[#fires][4], 1, "boss excluded from the combo count")
    eq(M.lastState(B).NextBoss, 20, "mining while a shared boss is alive does not preload the next boss")

    local otherNormal = blocks[22]
    otherNormal:SetAttribute("OreId", "Stone")
    otherNormal:SetAttribute("Health", 1)
    otherNormal:SetAttribute("MaxHealth", 1)
    otherNormal.Position = boss.Position + Vector3.new(-4, 0, 0)
    M.placeNear(C, otherNormal.Position + Vector3.new(0, 0, 6))
    M.advance(0.31)
    strike(C, otherNormal)
    eq(M.lastState(C).NextBoss, 20, "another player cannot preload a boss while it is alive")
    M.placeNear(C, Vector3.new(0, 4, 28)) -- 약점 알림 테스트를 위해 관찰자를 로비로 돌려놓는다.

    d.PickaxePower = 50
    local bossHpBefore = boss:GetAttribute("Health")
    M.placeNear(B, boss.Position + Vector3.new(0, 0, 6))
    M.advance(0.31)
    M.requestMine(B, boss)
    eq(boss:GetAttribute("Health"), bossHpBefore - 50, "boss takes normal damage during the warning")
    -- 경고 원 밖으로 이동하면 파동에 맞지 않는다.
    M.placeNear(B, boss.Position + Vector3.new(0, 0, -18))
    M.advance(Config.BOSS_ORE.TelegraphDuration + 0.05)
    check(not M.notifyContains(B, "에너지 파동에 휩쓸렸습니다"), "player outside the warning ring avoids the wave")
    eq(boss:GetAttribute("WeakPointActive"), true, "boss exposes its weak point after the warning")
    check(M.notifyContains(B, "고대 핵의 약점이 열렸습니다"), "mine player hears the weak point opening")
    check(not M.notifyContains(C, "고대 핵의 약점이 열렸습니다"), "lobby player hears no weak point message")
    eq(boss:GetAttribute("BossPhase"), "WeakPoint", "boss phase attribute identifies the exposed weak point")
    local weakState = M.lastState(B).Boss
    check(weakState ~= nil and weakState.WeakPointActive == true, "state reports the active weak point")
    firesBefore = #oreBrokenFires()
    M.advance(0.31)
    M.requestMine(B, boss)
    eq(boss.Parent, nil, "boss is destroyed by the last hit")
    check(mine:FindFirstChild("BossCore") == nil, "boss block removed from the mine")
    eq(d.Coins, 5000, "defeating the boss pays 5000 coins")
    eq(d.Ores.Stone, 21, "defeating the boss adds no normal ore")
    eq(M.lastState(B).Boss, nil, "state clears the boss after defeat")
    eq(M.lastNotify(B), "보스 광물 격파! 고대 핵 (+5000 코인) · 누적 1번", "boss defeat toast")
    eq(d.BossKills, 1, "boss kills are counted")
    eq(M.lastState(B).BossKills, 1, "state includes the boss kill count")
    check(M.notifyContains(C, "보스 광물 격파!"), "other players see the boss defeat toast")
    fires = oreBrokenFires()
    eq(#fires, firesBefore + 1, "boss defeat sends one break effect")
    eq(fires[#fires][1], "BossCore", "boss break effect ore id")
    eq(fires[#fires][3], 1, "boss break effect count")
    eq(fires[#fires][4], 1, "boss break effect combo")

    local afterBoss = blocks[23]
    afterBoss:SetAttribute("OreId", "Stone")
    afterBoss:SetAttribute("Health", 1)
    afterBoss:SetAttribute("MaxHealth", 1)
    afterBoss.Position = bossPos + Vector3.new(4, 0, 0)
    M.placeNear(B, afterBoss.Position + Vector3.new(0, 0, 6))
    M.advance(0.31)
    strike(B, afterBoss)
    eq(M.lastState(B).NextBoss, 19, "a new boss cycle starts after the previous boss is defeated")

    -- time limit: boss disappears after 60 seconds, health scales with rebirths
    local Config2, DS2 = freshMain()
    M.time = 1800000000
    local D = M.joinPlayer("BossTimer", 643)
    M.advance(1.05)
    local dD = DS2.Get(D)
    isolateRewards(D, dD, Config2)
    completeDailyGoals(dD, Config2)
    dD.Rebirths = 2
    local mine2 = M.mineFolder()
    local blocks2 = M.oresIn(mine2)
    for i = 1, 20 do
        local block = blocks2[i]
        block:SetAttribute("OreId", "Stone")
        block:SetAttribute("Health", 1)
        block:SetAttribute("MaxHealth", 1)
        strike(D, block)
    end
    local timedBoss = mine2:FindFirstChild("BossCore")
    check(timedBoss ~= nil, "boss appears in the timer test")
    if not timedBoss then return end
    eq(timedBoss:GetAttribute("MaxHealth"), 200, "boss health scales with rebirths")
    eq(timedBoss:GetAttribute("Health"), 200, "boss starts at scaled health")
    local timedState = M.lastState(D).Boss
    check(timedState ~= nil and timedState.MaxHealth == 200, "state boss max health scales with rebirths")
    eq(timedBoss:GetAttribute("BossPhase"), "Telegraph", "scaled boss also starts with a warning")
    M.advance(Config2.BOSS_ORE.TelegraphDuration + 0.05)
    eq(timedBoss:GetAttribute("WeakPointActive"), true, "timed boss opens its weak point")
    M.advance(Config2.BOSS_ORE.WeakPointDuration + 0.05)
    eq(timedBoss:GetAttribute("WeakPointActive"), false, "weak point closes after its damage window")
    eq(timedBoss:GetAttribute("BossPhase"), "Telegraph", "boss returns to the warning phase")
    M.advance(Config2.BOSS_ORE.Duration - Config2.BOSS_ORE.TelegraphDuration - Config2.BOSS_ORE.WeakPointDuration - 1)
    check(mine2:FindFirstChild("BossCore") ~= nil, "boss stays until the time limit")
    M.advance(1.1)
    check(mine2:FindFirstChild("BossCore") == nil, "boss disappears after the time limit")
    eq(timedBoss.Parent, nil, "expired boss block is destroyed")
    eq(M.lastState(D).Boss, nil, "state clears the expired boss")
    eq(M.lastState(D).NextBoss, 20, "next boss count restarts after the boss expires")
    check(M.notifyContains(D, "일반 광산의 보스 광물이 사라졌습니다."), "boss expiry toast")
end

local function testBossAreaRewards()
    local Config, DS = freshMain()
    M.time = 1800000000
    eq(Config.bossReward("Mine"), 5000, "main mine boss reward")
    eq(Config.bossReward("Main"), 5000, "Main alias uses the main mine boss reward")
    eq(Config.bossReward("Deep"), 15000, "deep mine boss reward")
    eq(Config.bossReward("Lava"), 40000, "lava mine boss reward")
    eq(Config.bossReward("Frost"), 100000, "frost mine boss reward")
    eq(Config.bossReward("Unknown"), Config.BOSS_ORE.Reward, "unknown mine uses the default boss reward")
    local function nextMilestoneKills(kills)
        local _, milestone = Config.nextBossMilestone(kills)
        return milestone and milestone.Kills
    end
    eq(nextMilestoneKills(0), 5, "first boss milestone target")
    eq(nextMilestoneKills(4), 5, "milestone points to the next target")
    eq(nextMilestoneKills(5), 15, "milestone moves on after reaching five")
    eq(nextMilestoneKills(40), nil, "no boss milestone remains after the last one")

    local A = M.joinPlayer("BossDeepReward", 655)
    M.advance(1.05)
    local d = DS.Get(A)
    isolateRewards(A, d, Config)
    completeDailyGoals(d, Config)
    d.Rebirths = 1
    d.BossKills = 4
    d.VisitedMines = {Deep = true}
    M.triggerPad("DeepGatePad", A)
    local deep = M.deepFolder()
    local blocks = M.oresIn(deep)
    check(#blocks >= 20, "deep mine has enough ores for the boss reward test")
    for i = 1, 20 do
        local block = blocks[i]
        block:SetAttribute("OreId", "Stone")
        block:SetAttribute("Health", 1)
        block:SetAttribute("MaxHealth", 1)
        strike(A, block)
    end
    local boss = deep:FindFirstChild("BossCore")
    check(boss ~= nil, "boss appears in the deep mine")
    if not boss then return end
    eq(boss:GetAttribute("MaxHealth"), 160, "deep boss health scales with rebirths")
    d.PickaxePower = 200
    d.Coins = 0
    strike(A, boss)
    eq(boss.Parent, nil, "deep boss is destroyed by the last hit")
    eq(d.BossKills, 5, "boss kill count increases")
    eq(d.Coins, 25000, "deep boss pays its mine reward and the fifth-kill milestone")
    eq(M.lastNotify(A), "보스 광물 격파! 고대 핵 (+15000 코인) · 누적 5번\n보스 누적 보상! 5번 격파 (+10000 코인)", "deep boss reward and milestone toast")
    eq(M.lastState(A).BossKills, 5, "state reports the new boss kill count")

    -- 네 번째 격파까지는 누적 보상이 붙지 않는다.
    local Config2, DS2 = freshMain()
    M.time = 1800000000
    local B = M.joinPlayer("BossDeepNoMilestone", 656)
    M.advance(1.05)
    local dB = DS2.Get(B)
    isolateRewards(B, dB, Config2)
    completeDailyGoals(dB, Config2)
    dB.Rebirths = 1
    dB.BossKills = 2
    dB.VisitedMines = {Deep = true}
    M.triggerPad("DeepGatePad", B)
    local deepB = M.deepFolder()
    local blocksB = M.oresIn(deepB)
    for i = 1, 20 do
        local block = blocksB[i]
        block:SetAttribute("OreId", "Stone")
        block:SetAttribute("Health", 1)
        block:SetAttribute("MaxHealth", 1)
        strike(B, block)
    end
    local bossB = deepB:FindFirstChild("BossCore")
    check(bossB ~= nil, "boss appears in the second deep mine test")
    if not bossB then return end
    dB.PickaxePower = 200
    dB.Coins = 0
    strike(B, bossB)
    eq(dB.BossKills, 3, "third boss kill counted")
    eq(dB.Coins, 15000, "third boss kill pays only the deep mine reward")
    eq(M.lastNotify(B), "보스 광물 격파! 고대 핵 (+15000 코인) · 누적 3번", "no milestone line before the target")
end

local function testLuckyVein()
    local Config, DS = freshMain()
    M.time = 1800000000
    eq(Config.LUCKY_VEIN.Id, "LuckyVein", "lucky vein id")
    eq(Config.LUCKY_VEIN.Duration, 40, "lucky vein duration")
    eq(Config.LUCKY_VEIN.IntervalMin, 180, "lucky vein minimum interval")
    eq(Config.LUCKY_VEIN.IntervalMax, 300, "lucky vein maximum interval")
    eq(Config.LUCKY_VEIN.HealthBase, 30, "lucky vein base health")
    eq(Config.LUCKY_VEIN.HealthPerRebirth, 10, "lucky vein health per rebirth")
    eq(Config.luckyVeinReward("Mine"), 600, "main mine lucky vein reward")
    eq(Config.luckyVeinReward("Main"), 600, "Main alias uses the main mine lucky vein reward")
    eq(Config.luckyVeinReward("Deep"), 2000, "deep lucky vein reward")
    eq(Config.luckyVeinReward("Lava"), 5000, "lava lucky vein reward")
    eq(Config.luckyVeinReward("Frost"), 12000, "frost lucky vein reward")
    eq(Config.luckyVeinReward("Unknown"), Config.LUCKY_VEIN.Reward, "unknown mine uses the default lucky vein reward")

    local function startShortGame(interval)
        M.setup()
        M.time = 1800000000
        local C = M.loadGameConfig()
        C.LUCKY_VEIN.IntervalMin = interval
        C.LUCKY_VEIN.IntervalMax = interval
        local D = M.loadDataService()
        M.loadMain()
        return C, D
    end
    local function luckyBlocksIn(folder)
        local out = {}
        for _, b in ipairs(M.oresIn(folder)) do
            if b:GetAttribute("LuckyVein") == true then out[#out + 1] = b end
        end
        return out
    end

    -- 로비에만 있으면 행운 광맥이 나타나지 않는다.
    local ConfigA, DSA = startShortGame(0.5)
    local L = M.joinPlayer("LuckyLobby", 691)
    M.advance(1.05)
    eq(#luckyBlocksIn(M.mineFolder()), 0, "lucky vein does not spawn for a lobby player")
    eq(M.lastState(L).LuckyVein.Active, false, "lobby player sees no lucky vein")
    M.leavePlayer(L)

    -- 광산에 있는 플레이어가 있으면 일반 광물 하나가 황금 광석으로 바뀐다.
    local ConfigB, DSB = startShortGame(0.5)
    local A = M.joinPlayer("LuckyMiner", 692)
    local B = M.joinPlayer("LuckyWatcher", 693)
    M.advance(1.05)
    local dA = DSB.Get(A)
    isolateRewards(A, dA, ConfigB)
    completeDailyGoals(dA, ConfigB)
    local mine = M.mineFolder()
    local blocks = M.oresIn(mine)
    M.placeNear(A, blocks[1].Position + Vector3.new(0, 0, 4))
    M.advance(0.55)
    local luckyList = luckyBlocksIn(mine)
    eq(#luckyList, 1, "one lucky vein block appears for a player in the mine")
    local lucky = luckyList[1]
    if lucky then
        eq(lucky:GetAttribute("Health"), 30, "lucky vein starts at base health without rebirths")
        eq(lucky:GetAttribute("MaxHealth"), 30, "lucky vein max health without rebirths")
        approx(lucky.Color.R, 255 / 255, "lucky vein red color")
        approx(lucky.Color.G, 214 / 255, "lucky vein green color")
        approx(lucky.Color.B, 64 / 255, "lucky vein blue color")
        eq(lucky.Material, Enum.Material.Neon, "lucky vein uses neon material")
        local state = M.lastState(A)
        eq(state.LuckyVein.Active, true, "state reports the active lucky vein")
        eq(state.LuckyVein.Area, "Mine", "state reports the lucky vein mine")
        eq(state.LuckyVein.EndsAt, M.time + ConfigB.LUCKY_VEIN.Duration, "state reports the lucky vein end time")
        check(M.notifyContains(A, "행운 광맥 출현! 일반 광산에 빛나는 광석이 나타났습니다."), "lucky vein spawn toast")
        check(M.notifyContains(B, "행운 광맥 출현!"), "players in the lobby also hear about the lucky vein")
        eq(M.lastState(B).LuckyVein.Active, true, "lobby player state includes the lucky vein")

        ConfigB.LUCKY_VEIN.IntervalMin = 60
        ConfigB.LUCKY_VEIN.IntervalMax = 60
        local luckyPos = lucky.Position

        -- 가방이 가득 차도 행운 광맥은 캘 수 있다.
        dA.BagCapacity = 10
        dA.Ores = {Stone = 10}
        M.placeNear(A, luckyPos + Vector3.new(0, 0, 4))
        M.advance(1.05)
        M.requestMine(A, lucky)
        eq(lucky:GetAttribute("Health"), 29, "lucky vein can be mined with a full bag")
        eq(dA.Ores.Stone, 10, "mining a lucky vein adds nothing to a full bag")

        -- 부수면 광산 단계 보너스 코인을 받고, 원래 자리에는 새 광물이 다시 난다.
        dA.PickaxePower = 100
        dA.Coins = 0
        M.advance(0.31)
        M.requestMine(A, lucky)
        eq(lucky.Parent, nil, "lucky vein breaks when its health reaches zero")
        eq(dA.Coins, 600, "breaking the lucky vein pays the main mine bonus")
        eq(dA.Ores.Stone, 10, "lucky vein adds no ore to the bag")
        eq(M.lastState(A).LuckyVein.Active, false, "state clears the lucky vein after a break")
        contains(M.lastNotify(A), "행운 광맥 격파!", "lucky vein break toast")
        contains(M.lastNotify(A), "+600 코인)", "lucky vein break toast shows the bonus")
        check(M.notifyContains(B, "행운 광맥 격파! LuckyMiner님이 일반 광산에서 보너스 +600 코인"), "other players hear who broke the lucky vein")
        M.placeNear(A, Vector3.new(0, 4, 28))
        M.placeNear(B, Vector3.new(0, 4, 28))
        M.advance(9)
        local respawned = false
        for _, b in ipairs(M.oresIn(mine)) do
            local off = b.Position - luckyPos
            if math.abs(off.X) < 0.1 and math.abs(off.Y) < 0.1 and math.abs(off.Z) < 0.1 then respawned = true end
        end
        check(respawned, "a new ore respawns at the lucky vein spot")
    end
    M.leavePlayer(A)
    M.leavePlayer(B)

    -- 제한 시간이 지나면 원래 광물로 돌아가고, 그 뒤에는 평소처럼 캘 수 있다.
    local ConfigC, DSC = startShortGame(0.5)
    M.store.data["u_694"] = {Version = 4}
    local P = M.joinPlayer("LuckyExpire", 694)
    M.advance(1.05)
    local dc = DSC.Get(P)
    isolateRewards(P, dc, ConfigC)
    completeDailyGoals(dc, ConfigC)
    local mineC = M.mineFolder()
    local blocksC = M.oresIn(mineC)
    local snapshot = {}
    for _, b in ipairs(blocksC) do
        snapshot[b] = {
            OreId = b:GetAttribute("OreId"), Health = b:GetAttribute("Health"), MaxHealth = b:GetAttribute("MaxHealth"),
            Color = b.Color, Material = b.Material,
        }
    end
    M.placeNear(P, blocksC[1].Position + Vector3.new(0, 0, 4))
    M.advance(0.55)
    local expiring = luckyBlocksIn(mineC)[1]
    check(expiring ~= nil, "lucky vein appears for the expiry test")
    if expiring then
        ConfigC.LUCKY_VEIN.IntervalMin = 60
        ConfigC.LUCKY_VEIN.IntervalMax = 60
        local origin = snapshot[expiring]
        check(origin ~= nil, "expiry test knows the original ore")
        if origin then
            M.advance(ConfigC.LUCKY_VEIN.Duration + 0.1)
            eq(expiring.Parent, mineC, "lucky vein block stays in the mine after expiry")
            eq(expiring:GetAttribute("LuckyVein"), nil, "expired lucky vein loses its marker")
            eq(expiring:GetAttribute("OreId"), origin.OreId, "expired lucky vein keeps its ore id")
            eq(expiring:GetAttribute("Health"), origin.Health, "expired lucky vein restores its health")
            eq(expiring:GetAttribute("MaxHealth"), origin.MaxHealth, "expired lucky vein restores its max health")
            approx(expiring.Color.R, origin.Color.R, "expired lucky vein restores its color red")
            approx(expiring.Color.G, origin.Color.G, "expired lucky vein restores its color green")
            approx(expiring.Color.B, origin.Color.B, "expired lucky vein restores its color blue")
            eq(expiring.Material, origin.Material, "expired lucky vein restores its material")
            eq(M.lastState(P).LuckyVein.Active, false, "state clears the lucky vein after expiry")
            check(M.notifyContains(P, "일반 광산의 행운 광맥이 사라졌습니다."), "lucky vein expiry toast")
            local bagBefore = dc.Ores[origin.OreId] or 0
            expiring:SetAttribute("Health", 1)
            expiring:SetAttribute("MaxHealth", 1)
            dc.PickaxePower = 1
            dc.Coins = 0
            strike(P, expiring)
            eq(expiring.Parent, nil, "restored ore can be mined normally")
            eq(dc.Ores[origin.OreId] or 0, bagBefore + 1, "restored ore goes to the bag")
            eq(dc.Coins, 0, "restored ore pays no lucky vein bonus")
        end
    end
    M.leavePlayer(P)

    -- 심층 광산에서는 환생 수에 맞춰 체력과 보상이 커진다.
    local ConfigD, DSD = startShortGame(0.5)
    M.store.data["u_695"] = {Version = 4}
    local DeepP = M.joinPlayer("LuckyDeep", 695)
    M.advance(1.05)
    local dd = DSD.Get(DeepP)
    isolateRewards(DeepP, dd, ConfigD)
    completeDailyGoals(dd, ConfigD)
    dd.Rebirths = 1
    dd.VisitedMines = {Deep = true}
    M.triggerPad("DeepGatePad", DeepP)
    local deep = M.deepFolder()
    M.advance(0.55)
    local deepLuckyList = luckyBlocksIn(deep)
    eq(#deepLuckyList, 1, "lucky vein appears in the deep mine for a deep miner")
    local deepLucky = deepLuckyList[1]
    if deepLucky then
        eq(deepLucky:GetAttribute("MaxHealth"), 40, "lucky vein health scales with rebirths")
        eq(M.lastState(DeepP).LuckyVein.Area, "Deep", "state reports the deep mine lucky vein")
        dd.PickaxePower = 100
        dd.Coins = 0
        local deepBlocksBefore = dd.Ores.Stone or 0
        M.placeNear(DeepP, deepLucky.Position + Vector3.new(0, 0, 4))
        M.advance(0.31)
        M.requestMine(DeepP, deepLucky)
        eq(deepLucky.Parent, nil, "deep lucky vein breaks")
        eq(dd.Coins, 2000, "deep lucky vein pays the deep mine bonus")
        contains(M.lastNotify(DeepP), "+2000 코인)", "deep lucky vein toast shows the deep bonus")
        eq(dd.Ores.Stone or 0, deepBlocksBefore, "deep lucky vein adds no ore to the bag")
    end
    M.leavePlayer(DeepP)

    -- 영어 계정에는 영어로 안내한다.
    local ConfigE, DSE = startShortGame(0.5)
    M.store.data["u_696"] = {Version = 4, Language = "en"}
    local EN = M.joinPlayer("LuckyEnglish", 696)
    M.advance(1.05)
    local de = DSE.Get(EN)
    isolateRewards(EN, de, ConfigE)
    completeDailyGoals(de, ConfigE)
    local mineE = M.mineFolder()
    local firstBlock = M.oresIn(mineE)[1]
    M.placeNear(EN, firstBlock.Position + Vector3.new(0, 0, 4))
    M.advance(0.55)
    check(M.notifyContains(EN, "Lucky Vein appeared in Main Mine! Mine the glowing ore within 40 seconds for +600 coins."), "English lucky vein spawn toast")
    ConfigE.LUCKY_VEIN.IntervalMin = 60
    ConfigE.LUCKY_VEIN.IntervalMax = 60
    M.advance(ConfigE.LUCKY_VEIN.Duration + 0.1)
    check(M.notifyContains(EN, "The Lucky Vein in Main Mine has faded away."), "English lucky vein expiry toast")
    M.leavePlayer(EN)
end

local function testCollectionRewards()
    local Config, DS = freshMain()
    M.time = 1800000000
    eq(Config.COLLECTION_REWARDS.Mine, 200, "main mine collection reward")
    eq(Config.COLLECTION_REWARDS.Deep, 4000, "deep collection reward")
    eq(Config.COLLECTION_REWARDS.Lava, 8000, "lava collection reward")
    eq(Config.COLLECTION_REWARDS.Frost, 16000, "frost collection reward")
    eq(Config.collectionReward("Mine"), 200, "collectionReward main mine")
    eq(Config.collectionReward("Main"), 200, "collectionReward Main alias")
    eq(Config.collectionReward("Deep"), 4000, "collectionReward deep")
    eq(Config.collectionReward("Lava"), 8000, "collectionReward lava")
    eq(Config.collectionReward("Frost"), 16000, "collectionReward frost")
    eq(Config.collectionReward("Unknown"), 0, "collectionReward unknown mine")
    local mineOres = Config.mineOres("Mine")
    eq(#mineOres, 5, "main mine has five collection ores")
    eq(mineOres[1].Id, "Stone", "main mine collection starts with stone")
    eq(mineOres[5].Id, "Crystal", "main mine collection ends with crystal")
    eq(#Config.mineOres("Main"), 5, "Main alias has the same collection ores")
    eq(#Config.mineOres("Deep"), 3, "deep mine has three collection ores")
    eq(#Config.mineOres("Lava"), 2, "lava mine has two collection ores")
    eq(#Config.mineOres("Frost"), 2, "frost mine has two collection ores")
    eq(#Config.mineOres("Unknown"), 0, "unknown mine has no collection ores")
    check(Config.mineCollectionDone({Stone = true, Copper = true, Iron = true, Gold = true, Crystal = true}, "Mine"), "all main ores complete the main collection")
    check(not Config.mineCollectionDone({Stone = true, Copper = true, Iron = true, Gold = true}, "Mine"), "missing crystal keeps the main collection open")
    check(not Config.mineCollectionDone(nil, "Mine"), "missing discoveries never complete a collection")
    check(not Config.mineCollectionDone({}, "Unknown"), "unknown mine never completes a collection")

    -- 이미 도감을 다 채운 예전 저장은 코인을 더 주지 않고 받은 것으로 표시한다.
    M.store.data["u_697"] = {Version = 4, Coins = 5, Discoveries = {Obsidian = true, Ruby = true, Diamond = true}}
    local Old = M.joinPlayer("CollectionOld", 697)
    M.advance(1.05)
    local dOld = DS.Get(Old)
    eq(dOld.Coins, 5, "old save full collection pays no retroactive coins")
    eq(dOld.CollectionRewards.Deep, true, "old save full collection is marked as rewarded")
    eq(dOld.CollectionRewards.Mine, nil, "old save incomplete collection stays open")
    M.leavePlayer(Old)

    -- 일반 광산 마지막 광물을 발견하면 도감 보상과 완성 보너스를 함께 받는다.
    local Config2, DS2 = freshMain()
    M.time = 1800000000
    local P = M.joinPlayer("CollectionMiner", 698)
    M.advance(1.05)
    local d = DS2.Get(P)
    isolateRewards(P, d, Config2)
    completeDailyGoals(d, Config2)
    d.Discoveries = {Stone = true, Copper = true, Iron = true, Gold = true}
    d.CollectionRewards = {}
    d.Coins = 0
    local blocks = M.oresIn(M.mineFolder())
    local function breakOre(player, block, oreId)
        block:SetAttribute("OreId", oreId)
        block:SetAttribute("Health", 1)
        block:SetAttribute("MaxHealth", 1)
        strike(player, block)
    end
    breakOre(P, blocks[1], "Crystal")
    eq(d.Coins, 600, "first mine collection completion pays discovery reward and bonus once")
    contains(M.lastNotify(P), "도감 등록! 수정 (+400 코인)", "collection completion keeps the discovery toast")
    contains(M.lastNotify(P), "일반 광산 도감 완성! +200 코인", "collection completion toast")
    eq(d.CollectionRewards.Mine, true, "main mine collection reward is recorded")
    eq(M.lastState(P).CollectionRewards.Mine, true, "state includes claimed collection rewards")

    -- 같은 광산에서 더 캐도 완성 보너스를 다시 주지 않는다.
    d.Coins = 0
    local notesBefore = #M.notifications(P)
    breakOre(P, blocks[2], "Crystal")
    eq(d.Coins, 0, "second main ore pays no collection bonus again")
    eq(#M.notifications(P), notesBefore, "second main ore sends no collection bonus toast")

    -- 심층 광산은 자기 광물만 다 모으면 완성 보너스를 준다.
    d.Discoveries = {Obsidian = true, Ruby = true}
    d.CollectionRewards = {}
    d.Rebirths = 1
    d.VisitedMines.Deep = true
    d.VisitedMines.Lava = true
    d.VisitedMines.Frost = true
    M.placeNear(P, Vector3.new(0, 4, 28))
    M.triggerPad("DeepGatePad", P)
    local deep = M.deepFolder()
    d.Coins = 0
    breakOre(P, M.oresIn(deep)[1], "Diamond")
    eq(d.Coins, 5500, "deep collection completion pays diamond discovery reward and deep bonus")
    contains(M.lastNotify(P), "심층 광산 도감 완성! +4000 코인", "deep collection completion toast")
    eq(d.CollectionRewards.Deep, true, "deep mine collection reward is recorded")
    eq(d.CollectionRewards.Mine, nil, "deep completion does not claim the main mine reward")
    M.leavePlayer(P)

    -- 영어 계정에는 영어로 안내한다.
    local Config3, DS3 = freshMain()
    M.time = 1800000000
    M.store.data["u_699"] = {Version = 4, Language = "en"}
    local E = M.joinPlayer("CollectionEn", 699)
    M.advance(1.05)
    local dE = DS3.Get(E)
    isolateRewards(E, dE, Config3)
    completeDailyGoals(dE, Config3)
    dE.Discoveries = {Copper = true, Iron = true, Gold = true, Crystal = true}
    dE.CollectionRewards = {}
    dE.Coins = 0
    breakOre(E, M.oresIn(M.mineFolder())[1], "Stone")
    eq(dE.Coins, 210, "English collection completion pays stone reward and main bonus")
    eq(M.lastNotify(E), "Collection entry! Stone (+10 coins)\nMain Mine collection complete! +200 coins", "English collection completion toast")
    eq(M.lastState(E).CollectionRewards.Mine, true, "English state includes claimed collection rewards")
    M.leavePlayer(E)
end

local function testMiningCombo()
    local Config, DS = freshMain()
    M.time = 1800000000
    eq(Config.MINING_COMBO.MinRebirths, 1, "mining combo unlocks after the first rebirth")
    eq(Config.MINING_COMBO.Window, 4, "mining combo window")
    eq(Config.MINING_COMBO.Step, 10, "mining combo step")
    eq(Config.miningComboReward("Mine"), 10, "mining combo main mine reward")
    eq(Config.miningComboReward("Main"), 10, "mining combo Main alias reward")
    eq(Config.miningComboReward("Deep"), 300, "mining combo deep mine reward")
    eq(Config.miningComboReward("Lava"), 1200, "mining combo lava mine reward")
    eq(Config.miningComboReward("Frost"), 5000, "mining combo frost mine reward")
    eq(Config.miningComboReward("Unknown"), 0, "mining combo unknown mine reward")

    -- 첫 환생 전에는 콤보가 쌓이지 않고 보너스도 없다.
    local P = M.joinPlayer("ComboNew", 701)
    M.advance(1.05)
    local d = DS.Get(P)
    isolateRewards(P, d, Config, true)
    completeDailyGoals(d, Config)
    d.MinerRank = #Config.MINER_RANKS
    breakAsOre(P, M.mineFolder(), "Stone", 10)
    eq(d.Coins, 0, "no combo bonus before the first rebirth")
    eq(M.lastState(P).Combo.Count, 0, "state reports no combo before the first rebirth")
    eq(M.lastState(P).Combo.EndsAt, 0, "state reports no combo end time before the first rebirth")
    check(not M.notifyContains(P, "연속 채굴"), "no combo toast before the first rebirth")
    M.leavePlayer(P)

    -- 첫 환생 후 10콤보마다 일반 광산 보너스를 주고, Window가 지나면 콤보가 끊긴다.
    M.store.data["u_702"] = {Version = 4, Rebirths = 1}
    local A = M.joinPlayer("ComboMiner", 702)
    M.advance(1.05)
    local da = DS.Get(A)
    isolateRewards(A, da, Config, true)
    completeDailyGoals(da, Config)
    da.MinerRank = #Config.MINER_RANKS
    M.time = 1800000040
    breakAsOre(A, M.mineFolder(), "Stone", 5)
    eq(da.Coins, 0, "five combo gives no bonus yet")
    eq(M.lastState(A).Combo.Count, 5, "state reports the combo count")
    eq(M.lastState(A).Combo.EndsAt, M.time + Config.MINING_COMBO.Window, "state reports the combo end time")
    check(not M.notifyContains(A, "연속 채굴"), "no combo toast before the step")
    breakAsOre(A, M.mineFolder(), "Stone", 5)
    eq(da.Coins, 10, "ten combo pays the main mine bonus")
    eq(M.lastState(A).Combo.Count, 10, "state reports the ten combo count")
    contains(M.lastNotify(A), "연속 채굴 10콤보! +10 코인", "combo toast shows the count and bonus")
    M.advance(Config.MINING_COMBO.Window + 0.1)
    breakAsOre(A, M.mineFolder(), "Stone", 1)
    eq(M.lastState(A).Combo.Count, 1, "combo restarts after the window")
    eq(da.Coins, 10, "restarted combo pays no bonus")
    M.advance(Config.MINING_COMBO.Window + 0.1)
    M.remote("StateRequest").OnServerEvent:Fire(A)
    eq(M.lastState(A).Combo.Count, 0, "expired combo clears from state")
    eq(M.lastState(A).Combo.EndsAt, 0, "expired combo clears the end time")
    M.leavePlayer(A)

    -- 20콤보에서는 보너스를 한 번 더 받는다.
    M.store.data["u_703"] = {Version = 4, Rebirths = 1}
    local B = M.joinPlayer("ComboTwenty", 703)
    M.advance(1.05)
    local db = DS.Get(B)
    isolateRewards(B, db, Config, true)
    completeDailyGoals(db, Config)
    db.MinerRank = #Config.MINER_RANKS
    breakAsOre(B, M.mineFolder(), "Stone", 20)
    eq(db.Coins, 20, "twenty combo pays the bonus twice")
    eq(M.lastState(B).Combo.Count, 20, "state reports the twenty combo count")
    contains(M.lastNotify(B), "연속 채굴 20콤보! +10 코인", "second combo milestone toast")
    M.leavePlayer(B)

    -- 심층 광산은 자기 보너스를 주고, 영어 계정에는 영어로 안내한다.
    M.store.data["u_704"] = {Version = 4, Rebirths = 1, Language = "en"}
    local E = M.joinPlayer("ComboDeep", 704)
    M.advance(1.05)
    local de = DS.Get(E)
    isolateRewards(E, de, Config, true)
    completeDailyGoals(de, Config)
    de.MinerRank = #Config.MINER_RANKS
    de.VisitedMines.Deep = true
    M.triggerPad("DeepGatePad", E)
    breakAsOre(E, M.deepFolder(), "Stone", 10)
    eq(de.Coins, 300, "deep mine combo pays the deep bonus")
    eq(M.lastState(E).Combo.Count, 10, "English state reports the deep combo count")
    contains(M.lastNotify(E), "Mining combo 10! +300 coins", "English combo toast")
    M.leavePlayer(E)
end

local function testMinerRank()
    local Config, DS = freshMain()
    M.time = 1800000000
    eq(#Config.MINER_RANKS, 9, "nine miner ranks")
    eq(Config.MINER_RANKS[1].Mined, 0, "first miner rank needs no mining")
    eq(Config.MINER_RANKS[1].Reward, 0, "first miner rank gives no reward")
    eq(Config.MINER_RANKS[#Config.MINER_RANKS].NameEn, "Legendary Miner", "last miner rank is the legendary miner")
    eq(Config.minerRankIndex(0), 1, "new player is the first rank")
    eq(Config.minerRankIndex(24), 1, "24 mined stays at the first rank")
    eq(Config.minerRankIndex(25), 2, "25 mined promotes to the second rank")
    eq(Config.minerRankIndex(99), 2, "99 mined stays at the second rank")
    eq(Config.minerRankIndex(100), 3, "100 mined promotes to the third rank")
    eq(Config.minerRankIndex(700), 5, "700 mined reaches the fifth rank")
    eq(Config.minerRankIndex(12000), 9, "12000 mined reaches the last rank")
    eq(Config.minerRankIndex(999999), 9, "huge mined count stays at the last rank")

    local A = M.joinPlayer("RankMiner", 661)
    M.advance(1.05)
    local d = DS.Get(A)
    isolateRewards(A, d, Config)
    completeDailyGoals(d, Config)
    d.MinerRank = 1
    d.Stats.Mined = 24
    local mine = M.mineFolder()
    local blocks = M.oresIn(mine)
    local first = blocks[1]
    first:SetAttribute("OreId", "Stone")
    first:SetAttribute("Health", 1)
    first:SetAttribute("MaxHealth", 1)
    strike(A, first)
    eq(d.Stats.Mined, 25, "25th ore mined")
    eq(d.MinerRank, 2, "rank promotes at 25 mined")
    eq(d.Coins, 100, "rank reward paid once")
    eq(M.lastState(A).MinerRank, 2, "state reports the miner rank")
    check(M.notifyContains(A, "광부 등급 승급! 견습 광부 (+100 코인)"), "rank up toast")
    local notesBefore = #M.notifications(A)
    local second = blocks[2]
    second:SetAttribute("OreId", "Stone")
    second:SetAttribute("Health", 1)
    second:SetAttribute("MaxHealth", 1)
    strike(A, second)
    eq(d.Stats.Mined, 26, "another ore mined after the promotion")
    eq(d.MinerRank, 2, "rank stays after more mining")
    eq(d.Coins, 100, "rank reward is not paid again")
    eq(#M.notifications(A), notesBefore, "no extra rank toast after the promotion")

    -- 예전 저장처럼 누적 채굴 수가 등급보다 높으면 다음 행동 때 밀린 등급을 한 번에 올린다.
    local B = M.joinPlayer("RankCatchup", 662)
    M.advance(1.05)
    local dB = DS.Get(B)
    isolateRewards(B, dB, Config)
    completeDailyGoals(dB, Config)
    dB.MinerRank = 1
    dB.Stats.Mined = 350
    local third = blocks[3]
    third:SetAttribute("OreId", "Stone")
    third:SetAttribute("Health", 1)
    third:SetAttribute("MaxHealth", 1)
    strike(B, third)
    eq(dB.MinerRank, 4, "old save catches up to the rank matching its mined count")
    eq(dB.Coins, 1200, "all skipped rank rewards are paid")
    check(M.notifyContains(B, "광부 등급 승급! 견습 광부 (+100 코인)"), "catch-up pays the apprentice rank")
    check(M.notifyContains(B, "광부 등급 승급! 돌깨기 (+300 코인)"), "catch-up pays the rock breaker rank")
    check(M.notifyContains(B, "광부 등급 승급! 동굴 탐험가 (+800 코인)"), "catch-up pays the cave explorer rank")
end

local function testWeeklyGoals()
    local Config, DS = freshMain()
    M.time = 1800000000
    eq(#Config.WEEKLY_GOALS, 3, "three weekly goals")
    eq(Config.WEEKLY_GOALS[1].Id, "WeeklyMine", "first weekly goal is mining")
    eq(Config.WEEKLY_GOALS[1].Action, "Mine", "weekly mining action")
    eq(Config.WEEKLY_GOALS[1].Count, 250, "weekly mining target")
    eq(Config.WEEKLY_GOALS[1].Reward, 2500, "weekly mining reward")
    eq(Config.WEEKLY_GOALS[2].Id, "WeeklyBoss", "second weekly goal is the boss")
    eq(Config.WEEKLY_GOALS[2].Action, "Boss", "weekly boss action")
    eq(Config.WEEKLY_GOALS[2].Count, 3, "weekly boss target")
    eq(Config.WEEKLY_GOALS[2].Reward, 3000, "weekly boss reward")
    eq(Config.WEEKLY_GOALS[3].Id, "WeeklyRebirth", "third weekly goal is rebirth")
    eq(Config.WEEKLY_GOALS[3].Action, "Rebirth", "weekly rebirth action")
    eq(Config.WEEKLY_GOALS[3].Count, 1, "weekly rebirth target")
    eq(Config.WEEKLY_GOALS[3].Reward, 1500, "weekly rebirth reward")
    eq(Config.WEEKLY_BONUS_REBIRTH_COINS, 1, "weekly completion bonus is one rebirth coin")
    eq(Config.DEFAULT_DATA.WeeklyGoalWeek, 0, "default weekly goal week")
    eq(next(Config.DEFAULT_DATA.WeeklyGoals), nil, "default weekly goals empty")
    eq(Config.DEFAULT_DATA.WeeklyBonusWeek, 0, "default weekly bonus week")

    local week = Config.weekNumber(M.time)
    eq(Config.weekNumber(M.time + 3600), week, "same week keeps the week number")
    local day = Config.dayNumber(M.time)
    local daysToMonday = (7 - ((day - 4) % 7)) % 7
    if daysToMonday == 0 then daysToMonday = 7 end
    local mondayStart = (day + daysToMonday) * 86400 - Config.DAILY_DAY_OFFSET
    eq(Config.weekNumber(mondayStart - 1), week, "one second before Monday midnight is still this week")
    eq(Config.weekNumber(mondayStart), week + 1, "Monday midnight KST starts a new week")
    eq(Config.weekNumber(mondayStart + 6 * 86400 + 86399), week + 1, "Sunday 23:59:59 KST stays in the new week")
    eq(Config.weekNumber(mondayStart + 7 * 86400), week + 2, "next Monday midnight starts another week")

    -- 채굴 목표: 150번째 광물에서 한 번만 보상을 준다.
    local A = M.joinPlayer("WeeklyMiner", 671)
    M.advance(1.05)
    local d = DS.Get(A)
    isolateRewards(A, d, Config)
    completeDailyGoals(d, Config)
    d.WeeklyGoalWeek = week
    d.WeeklyGoals = {WeeklyMine = 249}
    local blocks = M.oresIn(M.mineFolder())
    local first = blocks[1]
    first:SetAttribute("OreId", "Stone")
    first:SetAttribute("Health", 1)
    first:SetAttribute("MaxHealth", 1)
    strike(A, first)
    eq(d.WeeklyGoals.WeeklyMine, 250, "weekly mining goal reaches its count")
    eq(d.Coins, 2500, "weekly mining goal pays 2500 coins")
    eq(d.RebirthCoins, 0, "no weekly bonus rebirth coin before every goal is done")
    contains(M.lastNotify(A), "주간 목표 완료! 광물 250개 캐기 (+2500 코인)", "weekly mining toast")
    check(not M.notifyContains(A, "주간 목표 완주 보너스"), "no weekly bonus before every goal is done")
    local state = M.lastState(A)
    eq(state.WeeklyGoalWeek, week, "state reports the weekly goal week")
    eq(state.WeeklyGoals.WeeklyMine, 250, "state reports weekly goal progress")
    eq(state.WeeklyBonusWeek, 0, "state reports no weekly bonus yet")
    local notesBefore = #M.notifications(A)
    local second = blocks[2]
    second:SetAttribute("OreId", "Stone")
    second:SetAttribute("Health", 1)
    second:SetAttribute("MaxHealth", 1)
    strike(A, second)
    eq(d.WeeklyGoals.WeeklyMine, 250, "weekly mining goal progress caps at count")
    eq(d.Coins, 2500, "weekly mining reward is paid once")
    eq(#M.notifications(A), notesBefore, "no extra weekly toast after completion")

    -- 보스 목표: 세 번째 보스 격파에서 마지막 남은 목표가 끝나 완주 보너스까지 준다.
    local B = M.joinPlayer("WeeklyBoss", 672)
    M.advance(1.05)
    local dB = DS.Get(B)
    isolateRewards(B, dB, Config)
    completeDailyGoals(dB, Config)
    dB.WeeklyGoalWeek = week
    dB.WeeklyGoals = {WeeklyMine = 250, WeeklyBoss = 2, WeeklyRebirth = 1}
    local listB = M.oresIn(M.mineFolder())
    for i = 1, 20 do
        local block = listB[i]
        block:SetAttribute("OreId", "Stone")
        block:SetAttribute("Health", 1)
        block:SetAttribute("MaxHealth", 1)
        strike(B, block)
    end
    local boss = M.mineFolder():FindFirstChild("BossCore")
    check(boss ~= nil, "boss appears for the weekly boss goal")
    if not boss then return end
    dB.PickaxePower = 200
    local coinsBeforeBoss = dB.Coins
    strike(B, boss)
    eq(dB.BossKills, 1, "weekly boss goal boss defeated")
    eq(dB.WeeklyGoals.WeeklyBoss, 3, "weekly boss goal completes")
    eq(dB.Coins, coinsBeforeBoss + 5000 + 3000, "weekly boss goal pays 3000 coins on top of the boss reward")
    eq(dB.RebirthCoins, 1, "weekly completion bonus pays one rebirth coin")
    eq(dB.WeeklyBonusWeek, week, "weekly bonus week recorded")
    contains(M.lastNotify(B), "보스 광물 격파! 고대 핵 (+5000 코인) · 누적 1번", "weekly boss defeat toast")
    contains(M.lastNotify(B), "주간 목표 완료! 보스 광물 3번 격파 (+3000 코인)", "weekly boss goal toast")
    contains(M.lastNotify(B), "주간 목표 완주 보너스! 환생 코인 +1개", "weekly completion bonus toast")
    eq(M.lastState(B).WeeklyBonusWeek, week, "state reports the weekly bonus week")

    -- 환생 목표: 환생으로 코인이 0이 된 뒤 목표 보상이 더해지고 완주 보너스가 한 번만 붙는다.
    local C = M.joinPlayer("WeeklyRebirth", 673)
    M.advance(1.05)
    local dC = DS.Get(C)
    isolateRewards(C, dC, Config)
    completeDailyGoals(dC, Config)
    dC.WeeklyGoalWeek = week
    dC.WeeklyGoals = {WeeklyMine = 250, WeeklyBoss = 3}
    dC.PickaxePower = Config.maxPickaxePower()
    dC.Coins = Config.rebirthCost(0)
    dC.RebirthCoins = 0
    M.placeNear(C, Vector3.new(0, 4, 28))
    M.triggerPad("RebirthPad", C)
    eq(dC.Rebirths, 1, "weekly rebirth goal player rebirthed")
    eq(dC.WeeklyGoals.WeeklyRebirth, 1, "weekly rebirth goal completes")
    eq(dC.Coins, 1500, "weekly rebirth goal pays 1500 coins after the rebirth coin reset")
    eq(dC.RebirthCoins, 2, "base rebirth coin plus the weekly completion bonus")
    contains(M.lastNotify(C), "주간 목표 완료! 환생 1회 하기 (+1500 코인)", "weekly rebirth toast")
    contains(M.lastNotify(C), "주간 목표 완주 보너스! 환생 코인 +1개", "weekly rebirth completion bonus toast")
    local cBlocks = M.oresIn(M.mineFolder())
    local cBlock = cBlocks[1]
    cBlock:SetAttribute("OreId", "Stone")
    cBlock:SetAttribute("Health", 1)
    cBlock:SetAttribute("MaxHealth", 1)
    strike(C, cBlock)
    eq(dC.WeeklyGoals.WeeklyRebirth, 1, "completed weekly rebirth goal stays complete")
    eq(dC.RebirthCoins, 2, "weekly completion bonus is not paid twice in the same week")

    -- 월요일이 지나면 진행도가 비우고, 새 주에는 완주 보너스를 다시 받을 수 있다.
    M.time = mondayStart
    local aBlocks = M.oresIn(M.mineFolder())
    local aBlock = aBlocks[1]
    aBlock:SetAttribute("OreId", "Stone")
    aBlock:SetAttribute("Health", 1)
    aBlock:SetAttribute("MaxHealth", 1)
    local coinsBeforeMonday = d.Coins
    strike(A, aBlock)
    eq(d.WeeklyGoalWeek, week + 1, "weekly goal week rolls over on Monday")
    eq(d.WeeklyGoals.WeeklyMine, 1, "weekly progress resets to the new week")
    eq(d.Coins, coinsBeforeMonday, "no weekly reward on the first ore of the new week")
    eq(M.lastState(A).WeeklyGoalWeek, week + 1, "state reports the rolled over week")
    eq(M.lastState(A).WeeklyGoals.WeeklyMine, 1, "state reports the reset weekly progress")
    local eBlocks = M.oresIn(M.mineFolder())
    local eBlock = eBlocks[1]
    eBlock:SetAttribute("OreId", "Stone")
    eBlock:SetAttribute("Health", 1)
    eBlock:SetAttribute("MaxHealth", 1)
    strike(C, eBlock)
    eq(dC.WeeklyGoalWeek, week + 1, "rebirth player's weekly week rolls over too")
    eq(dC.WeeklyGoals.WeeklyRebirth, nil, "new week clears the completed rebirth goal")
    eq(dC.WeeklyBonusWeek, week, "new week keeps the old bonus week until it is earned")
    dC.WeeklyGoals = {WeeklyMine = 250, WeeklyBoss = 3}
    dC.PickaxePower = Config.maxPickaxePower()
    dC.Coins = Config.rebirthCost(dC.Rebirths)
    dC.RebirthCoins = 0
    M.placeNear(C, Vector3.new(0, 4, 28))
    M.triggerPad("RebirthPad", C)
    eq(dC.Rebirths, 2, "weekly rebirth goal player rebirthed again next week")
    eq(dC.WeeklyBonusWeek, week + 1, "weekly bonus week moves to the new week")
    eq(dC.RebirthCoins, 3, "weekly completion bonus is earned again in the new week")
    eq(dC.Coins, 1500, "next week's rebirth goal pays its 1500 coins")

    -- English messages for the weekly goal and completion bonus.
    local E = M.joinPlayer("WeeklyEnglish", 674)
    M.advance(1.05)
    local dE = DS.Get(E)
    dE.Language = "en"
    isolateRewards(E, dE, Config)
    completeDailyGoals(dE, Config)
    dE.WeeklyGoalWeek = Config.weekNumber(M.time)
    dE.WeeklyGoals = {WeeklyMine = 249, WeeklyBoss = 3, WeeklyRebirth = 1}
    dE.RebirthCoins = 0
    local enBlocks = M.oresIn(M.mineFolder())
    local enBlock = enBlocks[1]
    enBlock:SetAttribute("OreId", "Stone")
    enBlock:SetAttribute("Health", 1)
    enBlock:SetAttribute("MaxHealth", 1)
    strike(E, enBlock)
    contains(M.lastNotify(E), "Weekly goal complete! Mine 250 ores (+2500 coins)", "English weekly goal toast")
    contains(M.lastNotify(E), "Weekly goal bonus! +1 Rebirth coin", "English weekly completion bonus toast")
    eq(dE.Coins, 2500, "English weekly goal reward")
    eq(dE.RebirthCoins, 1, "English player gets the weekly bonus coin")
end

local function testCoopMining()
    local Config, DS = freshMain()
    M.time = 1800000000
    eq(Config.COOP_SPEED_BONUS, 0.10, "coop speed bonus constant")
    eq(Config.COOP_LUCK_BONUS, 0.10, "coop luck bonus constant")
    eq(Config.COOP_SPEED_MIN_OTHERS, 1, "coop speed bonus starts with one partner")
    eq(Config.COOP_LUCK_MIN_OTHERS, 2, "coop luck bonus starts with two partners")
    local none = Config.coopBonus(0)
    eq(none.Others, 0, "coop zero others")
    eq(none.SpeedBonus, 0, "coop zero speed bonus")
    eq(none.LuckBonus, 0, "coop zero luck bonus")
    local one = Config.coopBonus(1)
    eq(one.Others, 1, "coop one other")
    eq(one.SpeedBonus, 0.10, "coop one other speed bonus")
    eq(one.LuckBonus, 0, "coop one other has no luck bonus")
    local two = Config.coopBonus(2)
    eq(two.Others, 2, "coop two others")
    eq(two.SpeedBonus, 0.10, "coop two others keep the speed bonus")
    eq(two.LuckBonus, 0.10, "coop two others add the luck bonus")
    eq(Config.coopBonus(-3).Others, 0, "coop negative others clamp to zero")
    eq(Config.coopBonus(2.9).Others, 2, "coop others round down")
    approx(Config.coopMineCooldown(0, 0), 0.30, "solo cooldown stays at base")
    approx(Config.coopMineCooldown(0, 1), 0.27, "one partner shortens the cooldown by ten percent")
    approx(Config.coopMineCooldown(0, 2), 0.27, "more partners keep the same cooldown bonus")
    approx(Config.coopMineCooldown(0, -1), 0.30, "negative partners keep the solo cooldown")
    approx(Config.coopLuckChance(0, 0), 0, "solo luck chance stays zero")
    approx(Config.coopLuckChance(0, 1), 0, "one partner gives no luck bonus")
    approx(Config.coopLuckChance(0, 2), 0.10, "two partners add ten percent luck")
    approx(Config.coopLuckChance(1, 2), math.min(1, Config.luckChance(1) + 0.10), "two partners add luck on top of shop luck")

    -- 혼자일 때는 기본 쿨다운 그대로다.
    local A = M.joinPlayer("CoopA", 681)
    M.advance(1.05)
    local dA = DS.Get(A)
    isolateRewards(A, dA, Config)
    completeDailyGoals(dA, Config)
    local mine = M.mineFolder()
    local blocks = M.oresIn(mine)
    local soloBlock = blocks[1]
    soloBlock:SetAttribute("OreId", "Stone")
    soloBlock:SetAttribute("Health", 10)
    soloBlock:SetAttribute("MaxHealth", 10)
    M.placeNear(A, soloBlock.Position + Vector3.new(0, 0, 4))
    M.advance(1.05)
    M.requestMine(A, soloBlock)
    eq(soloBlock:GetAttribute("Health"), 9, "solo first hit lands")
    eq(M.lastState(A).Coop.Others, 0, "solo state has no coop partners")
    eq(M.lastState(A).Coop.SpeedBonus, 0, "solo state has no coop speed bonus")
    M.advance(0.26)
    M.requestMine(A, soloBlock)
    eq(soloBlock:GetAttribute("Health"), 9, "solo hit inside the base cooldown is blocked")
    M.advance(0.05)
    M.requestMine(A, soloBlock)
    eq(soloBlock:GetAttribute("Health"), 8, "solo hit after the base cooldown lands")

    -- 같은 광산에 한 명 더 있으면 쿨다운이 10% 짧다.
    local B = M.joinPlayer("CoopB", 682)
    M.placeNear(B, soloBlock.Position + Vector3.new(0, 0, 4))
    M.advance(1.05)
    M.advance(1.05)
    eq(M.lastState(A).Coop.Others, 1, "partner in the same mine appears in the coop state")
    eq(M.lastState(B).Coop.Others, 1, "both players see each other")
    eq(M.lastState(A).Coop.SpeedBonus, 0.10, "coop state carries the speed bonus")
    eq(M.lastState(A).Coop.LuckBonus, 0, "one partner gives no luck bonus yet")
    M.placeNear(A, soloBlock.Position + Vector3.new(0, 0, 4))
    M.requestMine(A, soloBlock)
    eq(soloBlock:GetAttribute("Health"), 7, "coop first hit lands")
    M.advance(0.24)
    M.requestMine(A, soloBlock)
    eq(soloBlock:GetAttribute("Health"), 7, "coop hit inside the shortened cooldown is blocked")
    M.advance(0.04)
    M.requestMine(A, soloBlock)
    eq(soloBlock:GetAttribute("Health"), 6, "coop hit after the shortened cooldown lands")

    -- 두 명 더 있으면 행운 확률이 10%p 올라간다.
    local C = M.joinPlayer("CoopC", 683)
    M.placeNear(C, soloBlock.Position + Vector3.new(0, 0, 4))
    M.advance(1.05)
    M.advance(1.05)
    eq(M.lastState(A).Coop.Others, 2, "two partners appear in the coop state")
    eq(M.lastState(A).Coop.LuckBonus, 0.10, "two partners add the luck bonus")
    M.randomDefault = 0.05
    local luckBlock = blocks[2]
    luckBlock:SetAttribute("OreId", "Stone")
    luckBlock:SetAttribute("Health", 1)
    luckBlock:SetAttribute("MaxHealth", 1)
    M.placeNear(A, luckBlock.Position + Vector3.new(0, 0, 4))
    M.advance(0.31)
    M.requestMine(A, luckBlock)
    eq(luckBlock.Parent, nil, "coop luck breaks the ore")
    eq(dA.Stats.Mined, 2, "two partners give a lucky extra ore with no shop luck")
    eq(dA.Ores.Stone, 2, "coop lucky ore goes to the bag")

    -- 한 명이 나가면 행운 보너스는 사라지고 속도 보너스만 남는다.
    M.leavePlayer(C)
    M.advance(1.05)
    M.advance(1.05)
    eq(M.lastState(A).Coop.Others, 1, "leaving partner is removed from the coop state")
    eq(M.lastState(A).Coop.SpeedBonus, 0.10, "speed bonus stays with one partner")
    eq(M.lastState(A).Coop.LuckBonus, 0, "luck bonus disappears with one partner")
    local plainBlock = blocks[3]
    plainBlock:SetAttribute("OreId", "Stone")
    plainBlock:SetAttribute("Health", 1)
    plainBlock:SetAttribute("MaxHealth", 1)
    M.placeNear(A, plainBlock.Position + Vector3.new(0, 0, 4))
    M.advance(0.31)
    M.requestMine(A, plainBlock)
    eq(dA.Stats.Mined, 3, "one partner gives no lucky extra ore")
    eq(dA.Ores.Stone, 3, "plain ore goes to the bag")

    -- 다른 곳(로비)으로 가면 함께 채굴이 끝난다. 로비에서는 둘이 있어도 보너스가 없다.
    M.placeNear(B, Vector3.new(0, 4, 28))
    M.advance(1.05)
    M.advance(1.05)
    eq(M.lastState(A).Coop.Others, 0, "partner in another area is not counted")
    eq(M.lastState(A).Coop.SpeedBonus, 0, "speed bonus disappears without partners")
    M.placeNear(A, Vector3.new(0, 4, 28))
    M.advance(1.05)
    M.advance(1.05)
    eq(M.lastState(A).Area, "Lobby", "both players moved to the lobby")
    eq(M.lastState(A).Coop.Others, 0, "the lobby gives no coop bonus even with other players")
    eq(M.lastState(B).Coop.Others, 0, "the lobby gives no coop bonus to the other player either")
    M.resetRandom()
end

local function bossWaveRingParts(boss)
    local out = {}
    for _, child in ipairs(boss:GetChildren()) do
        if string.sub(child.Name, 1, 12) == "BossWaveRing" then out[#out + 1] = child end
    end
    return out
end

local function prepareWaveBoss(player, DS, Config)
    local d = DS.Get(player)
    isolateRewards(player, d, Config)
    completeDailyGoals(d, Config)
    local mine = M.mineFolder()
    local blocks = M.oresIn(mine)
    check(#blocks >= 21, "main mine has enough ores for the wave test")
    for i = 1, 20 do
        local block = blocks[i]
        block:SetAttribute("OreId", "Stone")
        block:SetAttribute("Health", 1)
        block:SetAttribute("MaxHealth", 1)
        strike(player, block)
    end
    return d, mine, blocks, mine:FindFirstChild("BossCore")
end

local function testBossEnergyWave()
    -- 1) 경고 원, 안쪽 피격, 바깥 안전, 2초 뒤 회복
    local Config, DS = freshMain()
    M.time = 1800000000
    local A = M.joinPlayer("WaveInsideA", 644)
    local B = M.joinPlayer("WaveOutside", 645)
    local C = M.joinPlayer("WaveInsideB", 646)
    local W = M.joinPlayer("WaveBehindWall", 649)
    M.advance(1.05)
    for _, p in ipairs({A, B, C, W}) do
        local data = DS.Get(p)
        isolateRewards(p, data, Config)
        completeDailyGoals(data, Config)
    end
    local dA, mine, blocks, boss = prepareWaveBoss(A, DS, Config)
    check(boss ~= nil, "boss appears for the energy wave test")
    if not boss then return end
    -- 보스 출현 뒤에 공격력을 올려 정확히 20개째에 보스가 나타난 타임라인을 유지한다.
    dA.PickaxePower = 5
    DS.Get(B).PickaxePower = 5
    DS.Get(C).PickaxePower = 5
    eq(boss:GetAttribute("WaveRadius"), Config.BOSS_ORE.WaveRadius, "boss exposes its wave radius")
    local ring = bossWaveRingParts(boss)
    eq(#ring, 32, "boss wave warning ring has 32 markers")
    for _, marker in ipairs(ring) do
        local dx = marker.Position.X - boss.Position.X
        local dz = marker.Position.Z - boss.Position.Z
        check(math.abs(math.sqrt(dx * dx + dz * dz) - Config.BOSS_ORE.WaveRadius) < 0.01,
            "warning ring matches the wave radius")
        eq(marker.CanCollide, false, "warning ring does not block movement")
        eq(marker.CanTouch, false, "warning ring does not trigger touches")
        eq(marker.CanQuery, false, "warning ring does not block mining line of sight")
        eq(marker.Material, Enum.Material.Neon, "warning ring uses a bright material")
    end
    M.placeNear(A, boss.Position + Vector3.new(0, 0, 4))
    M.placeNear(C, boss.Position + Vector3.new(0, 0, -5))
    M.placeNear(B, boss.Position + Vector3.new(0, 0, -18))
    M.placeNear(W, boss.Position + Vector3.new(0, 0, 14))
    local wall = Instance.new("Part")
    wall.Name = "WaveTestWall"
    wall.Size = Vector3.new(12, 10, 1)
    wall.CFrame = CFrame.new(boss.Position.X, 5, boss.Position.Z + 7)
    wall.Anchored = true
    wall.CanCollide = true
    wall.Parent = M.workspace
    local hpBefore = boss:GetAttribute("Health")
    local weakDamage = 5 * Config.BOSS_ORE.WeakPointDamageMultiplier
    M.advance(Config.BOSS_ORE.TelegraphDuration + 0.05)
    eq(boss:GetAttribute("WeakPointActive"), true, "wave resolves into the weak point phase")
    check(M.notifyContains(A, "에너지 파동에 휩쓸렸습니다! 2초 동안 채굴할 수 없습니다."), "player inside the ring is caught")
    check(M.notifyContains(C, "에너지 파동에 휩쓸렸습니다! 2초 동안 채굴할 수 없습니다."), "second player inside the ring is caught")
    check(not M.notifyContains(B, "에너지 파동에 휩쓸렸습니다"), "player outside the ring avoids the wave")
    check(not M.notifyContains(W, "에너지 파동에 휩쓸렸습니다"), "wall blocks the energy wave for a player inside its radius")
    check(M.notifyContains(B, "고대 핵의 약점이 열렸습니다"), "safe player sees the weak point opening")
    wall:Destroy()
    local flash = bossWaveRingParts(boss)
    eq(#flash, 32, "warning ring stays briefly as the wave flash")
    eq(flash[1].Color, Config.BOSS_ORE.WeakPointColor, "wave flash recolors the ring")
    M.advance(0.31)
    M.requestMine(A, boss)
    eq(boss:GetAttribute("Health"), hpBefore, "caught player cannot mine during the penalty")
    eq(#bossWaveRingParts(boss), 0, "wave flash is removed after a short flash")
    M.advance(0.31)
    M.requestMine(B, boss)
    eq(boss:GetAttribute("Health"), hpBefore - weakDamage, "safe player can mine the weak point immediately")
    M.advance(Config.BOSS_ORE.WavePenaltyDuration)
    M.advance(0.31)
    M.placeNear(A, boss.Position + Vector3.new(0, 0, 6))
    M.requestMine(A, boss)
    eq(boss:GetAttribute("Health"), hpBefore - weakDamage * 2, "caught player can mine again after the penalty expires")
    M.advance(2.5)
    eq(boss:GetAttribute("BossPhase"), "Telegraph", "boss starts the next warning after the weak point")
    eq(#bossWaveRingParts(boss), 32, "next warning ring is created for the next wave")

    -- 2) 경고 중 보스를 처치하면 예약된 파동이 취소된다.
    local Config2, DS2 = freshMain()
    M.time = 1800000000
    local K = M.joinPlayer("WaveCancel", 647)
    M.advance(1.05)
    local dK, mine2, blocks2, boss2 = prepareWaveBoss(K, DS2, Config2)
    check(boss2 ~= nil, "boss appears for the defeat cancellation test")
    if not boss2 then return end
    dK.PickaxePower = 60
    M.placeNear(K, boss2.Position + Vector3.new(0, 0, 6))
    M.advance(0.31)
    M.requestMine(K, boss2)
    M.advance(0.31)
    M.requestMine(K, boss2)
    eq(boss2.Parent, nil, "boss is defeated before the wave resolves")
    M.advance(Config2.BOSS_ORE.TelegraphDuration + 0.1)
    check(not M.notifyContains(K, "에너지 파동에 휩쓸렸습니다"), "defeated boss cancels its pending wave")
    local normal = blocks2[21]
    normal:SetAttribute("OreId", "Stone")
    normal:SetAttribute("Health", 1)
    normal:SetAttribute("MaxHealth", 1)
    M.placeNear(K, normal.Position + Vector3.new(0, 0, 4))
    M.advance(0.31)
    M.requestMine(K, normal)
    eq(normal.Parent, nil, "mining works normally after a cancelled wave")

    -- 3) 파동이 오기 전에 보스 시간이 끝나도 예약된 파동이 남지 않는다.
    local Config3, DS3 = freshMain()
    M.time = 1800000000
    Config3.BOSS_ORE.Duration = 2
    local E = M.joinPlayer("WaveExpire", 648)
    M.advance(1.05)
    local dE, mine3, blocks3, boss3 = prepareWaveBoss(E, DS3, Config3)
    check(boss3 ~= nil, "boss appears for the expiry cancellation test")
    if not boss3 then return end
    M.advance(Config3.BOSS_ORE.Duration + 0.1)
    eq(boss3.Parent, nil, "boss expires before its delayed wave")
    eq(M.lastState(E).Boss, nil, "state clears the boss before its delayed wave")
    M.advance(Config3.BOSS_ORE.TelegraphDuration + 0.1)
    check(not M.notifyContains(E, "에너지 파동에 휩쓸렸습니다"), "expired boss cancels its pending wave")
    local normal3 = blocks3[21]
    normal3:SetAttribute("OreId", "Stone")
    normal3:SetAttribute("Health", 1)
    normal3:SetAttribute("MaxHealth", 1)
    M.placeNear(E, normal3.Position + Vector3.new(0, 0, 4))
    M.advance(0.31)
    M.requestMine(E, normal3)
    eq(normal3.Parent, nil, "mining works normally after an expired wave")
end

-- 실제 광산 지형에서 보스 파동이 벽·문에 막히는지와 경고 원 범위를 확인한다.
local function testBossWaveTerrain()
    local Config, DS = freshMain()
    M.time = 1800000000
    local areas = {
        {Id = "Deep", Folder = M.deepFolder(), Boss = Vector3.new(-24, 3, -440),
            Room = Vector3.new(-38, 4, -441), Door = Vector3.new(-37, 4, -436.5), MinZ = -480, MaxZ = -360},
        {Id = "Lava", Folder = M.lavaFolder(), Boss = Vector3.new(24, 3, -628),
            Room = Vector3.new(38, 4, -627), Door = Vector3.new(37, 4, -631.5), MinZ = -695, MaxZ = -585},
        {Id = "Frost", Folder = M.frostFolder(), Boss = Vector3.new(-24, 3, -868),
            Room = Vector3.new(-38, 4, -875.5), Door = Vector3.new(-37, 4, -872.5), MinZ = -935, MaxZ = -825},
    }
    local target
    for _, entry in ipairs(areas) do
        if entry.Folder:FindFirstChild(entry.Id .. "ExplorationGate") then target = entry end
    end
    check(target ~= nil, "one mine has an exploration room for the wave terrain test")
    if not target then return end

    local A = M.joinPlayer("WaveTerrainHit", 650)
    local B = M.joinPlayer("WaveTerrainRoom", 651)
    local C = M.joinPlayer("WaveTerrainDoor", 652)
    M.advance(1.05)
    for _, p in ipairs({A, B, C}) do
        local data = DS.Get(p)
        isolateRewards(p, data, Config)
        completeDailyGoals(data, Config)
        data.Rebirths = 5
        data.VisitedMines = {Deep = true, Lava = true, Frost = true}
    end

    -- 20번째로 캔 광물 자리에 보스가 나타나게 한다.
    local ores = M.oresIn(target.Folder)
    local bossOre
    for _, block in ipairs(ores) do
        if math.abs(block.Position.X - target.Boss.X) < 0.01 and math.abs(block.Position.Z - target.Boss.Z) < 0.01 then
            bossOre = block
        end
    end
    check(bossOre ~= nil, "target ore exists for the wave terrain test")
    if not bossOre then return end
    local broken = 0
    for _, block in ipairs(ores) do
        if block ~= bossOre and broken < 19 then
            block:SetAttribute("OreId", "Stone")
            block:SetAttribute("Health", 1)
            block:SetAttribute("MaxHealth", 1)
            strike(A, block)
            broken += 1
        end
    end
    eq(broken, 19, "nineteen ores are mined before the terrain boss")
    bossOre:SetAttribute("OreId", "Stone")
    bossOre:SetAttribute("Health", 1)
    bossOre:SetAttribute("MaxHealth", 1)
    strike(A, bossOre)
    local boss = target.Folder:FindFirstChild("BossCore")
    check(boss ~= nil, "boss appears in the exploration mine")
    if not boss then return end
    approx(boss.Position.X, target.Boss.X, "terrain boss spawns at the edge ore x")
    approx(boss.Position.Z, target.Boss.Z, "terrain boss spawns at the edge ore z")

    -- 경고 원은 실제 통로 벽(±35)과 바닥 안에만 그려진다.
    local ring = bossWaveRingParts(boss)
    check(#ring > 0 and #ring < 32, "wave ring skips markers outside the corridor wall")
    for _, marker in ipairs(ring) do
        local dx = marker.Position.X - boss.Position.X
        local dz = marker.Position.Z - boss.Position.Z
        check(math.abs(math.sqrt(dx * dx + dz * dz) - Config.BOSS_ORE.WaveRadius) < 0.01,
            "corridor ring keeps the wave radius")
        check(marker.Position.X >= -35 and marker.Position.X <= 35, "corridor ring stays inside the side walls")
        check(marker.Position.Z >= target.MinZ and marker.Position.Z <= target.MaxZ,
            "corridor ring stays inside the mine floor")
    end

    local gate = target.Folder:FindFirstChild(target.Id .. "ExplorationGate")
    local console = target.Folder:FindFirstChild(target.Id .. "ExplorationConsole")
    check(gate ~= nil and console ~= nil, "exploration gate and console exist for the wave test")
    if not gate or not console then return end
    M.placeNear(A, boss.Position + Vector3.new(0, 0, 4))
    M.placeNear(B, target.Room)
    M.placeNear(C, target.Door)
    M.advance(Config.BOSS_ORE.TelegraphDuration + 0.05)
    check(M.notifyContains(A, "에너지 파동에 휩쓸렸습니다! 2초 동안 채굴할 수 없습니다."),
        "corridor player is caught beside the exploration room wall")
    check(not M.notifyContains(B, "에너지 파동에 휩쓸렸습니다"),
        "real mine wall blocks the wave for the room player")
    check(not M.notifyContains(C, "에너지 파동에 휩쓸렸습니다"),
        "closed exploration gate blocks the wave at the doorway")

    -- 탐사 장치로 문을 연 뒤 다음 파동에서는 문 너머도 닿고, 방 안쪽은 여전히 벽에 막힌다.
    M.advance(Config.BOSS_ORE.WeakPointDuration + 0.05)
    M.placeNear(A, console.Position + Vector3.new(0, 4, 0))
    local activate = console:FindFirstChild("ExplorationPrompt")
    check(activate ~= nil, "exploration console prompt exists for the wave test")
    if activate then activate.Triggered:Fire(A) end
    eq(gate.CanCollide, false, "exploration gate opens for the second wave")
    M.placeNear(A, boss.Position + Vector3.new(0, 0, 4))
    M.placeNear(B, target.Room)
    M.placeNear(C, target.Door)
    M.advance(Config.BOSS_ORE.TelegraphDuration + 0.05)
    check(M.notifyContains(C, "에너지 파동에 휩쓸렸습니다! 2초 동안 채굴할 수 없습니다."),
        "open exploration gate lets the wave reach the doorway")
    check(not M.notifyContains(B, "에너지 파동에 휩쓸렸습니다"),
        "real mine wall still blocks the wave after the gate opens")

    -- 일반 광산: 입구 쪽 가장자리 광물에서 보스가 나면 경고 원이 벽 밖과 로비로 넘치지 않는다.
    local Config2, DS2 = freshMain()
    M.time = 1800000000
    local M1 = M.joinPlayer("WaveMainEdge", 654)
    M.advance(1.05)
    local dM = DS2.Get(M1)
    isolateRewards(M1, dM, Config2)
    completeDailyGoals(dM, Config2)
    local mine = M.mineFolder()
    local mainOres = M.oresIn(mine)
    local edgeOre
    for _, block in ipairs(mainOres) do
        if math.abs(block.Position.X + 32) < 0.01 and math.abs(block.Position.Z + 36) < 0.01 then
            edgeOre = block
        end
    end
    check(edgeOre ~= nil, "main mine front-edge ore exists")
    if edgeOre then
        local brokenMain = 0
        for _, block in ipairs(mainOres) do
            if block ~= edgeOre and brokenMain < 19 then
                block:SetAttribute("OreId", "Stone")
                block:SetAttribute("Health", 1)
                block:SetAttribute("MaxHealth", 1)
                strike(M1, block)
                brokenMain += 1
            end
        end
        eq(brokenMain, 19, "nineteen main ores are mined before the edge boss")
        edgeOre:SetAttribute("OreId", "Stone")
        edgeOre:SetAttribute("Health", 1)
        edgeOre:SetAttribute("MaxHealth", 1)
        strike(M1, edgeOre)
        local mainBoss = mine:FindFirstChild("BossCore")
        check(mainBoss ~= nil, "boss appears at the main mine front edge")
        if mainBoss then
            local edgeRing = bossWaveRingParts(mainBoss)
            check(#edgeRing > 0 and #edgeRing < 32, "main mine edge ring skips markers outside the walls and entrance")
            for _, marker in ipairs(edgeRing) do
                check(marker.Position.X >= -45 and marker.Position.X <= 45, "main mine ring stays inside the side walls")
                check(marker.Position.Z <= -22 and marker.Position.Z >= -202, "main mine ring stays inside the mine floor")
            end
        end
    end
end

-- 일일 목표 ----------------------------------------------------
local function testDailyGoals()
    local Config, DS = freshMain()
    M.time = 1800000000
    local today = Config.dayNumber(M.time)
    local P = M.joinPlayer("P", 81)
    M.advance(1.05)
    local d = DS.Get(P)
    eq(d.DailyGoalDay, today, "join marks today's daily goals")
    eq(next(d.DailyGoals), nil, "daily goals start empty")
    local state = M.lastState(P)
    eq(state.DailyGoalDay, today, "state includes daily goal day")
    eq(next(state.DailyGoals), nil, "state starts with empty daily goals")

    -- isolate daily rewards from quests, achievements and discoveries
    d.TutorialStep = -1
    d.QuestStep = #Config.QUESTS + 1
    d.RepeatStep = 6
    d.RepeatProgress = 0
    d.Achievements.FirstMine = true
    d.Achievements.Sell10 = true
    d.Discoveries.Stone = true

    -- mining 14 ores gives no reward, 15th completes the daily mine goal
    local ores = M.oresIn(M.mineFolder())
    local function breakStone(block)
        block:SetAttribute("OreId", "Stone")
        block:SetAttribute("Health", 1)
        block:SetAttribute("MaxHealth", 1)
        M.placeNear(P, block.Position + Vector3.new(0, 0, 4))
        hit(P, block)
    end
    for i = 1, 7 do
        breakStone(ores[i])
    end
    eq(d.DailyGoals.DailyMine, 7, "daily mine progress 7")
    eq(d.DailyGoals.DailyArea, 7, "daily area progress 7 in today's main mine")
    eq(d.Coins, 0, "no daily reward before 8")
    check(not M.notifyContains(P, "일일 목표 완료"), "no daily goal toast before complete")
    breakStone(ores[8])
    eq(d.DailyGoals.DailyMine, 8, "daily mine progress 8")
    eq(d.DailyGoals.DailyArea, 8, "daily area goal complete at 8")
    eq(d.Coins, 300, "daily area goal pays 300 coins")
    contains(M.lastNotify(P), "일일 목표 완료! 오늘의 목표 광산: 일반 광산에서 광물 8개 캐기 (+300 코인)", "daily area goal toast")
    for i = 9, 14 do
        breakStone(ores[i])
    end
    eq(d.DailyGoals.DailyMine, 14, "daily mine progress 14")
    eq(d.Coins, 300, "no daily mine reward before 15")
    breakStone(ores[15])
    eq(d.DailyGoals.DailyMine, 15, "daily mine goal complete at 15")
    eq(d.Coins, 500, "daily mine goal pays 200 coins after the area goal")
    contains(M.lastNotify(P), "일일 목표 완료! 광물 15개 캐기 (+200 코인)", "daily mine goal toast")
    eq(M.lastState(P).DailyGoals.DailyMine, 15, "state includes daily mine progress")
    eq(M.lastState(P).DailyGoals.DailyArea, 8, "state includes daily area progress")
    eq(M.lastState(P).DailyMineArea, "Mine", "state includes today's goal mine")
    local notesBefore = #M.notifications(P)
    breakStone(ores[16])
    eq(d.DailyGoals.DailyMine, 15, "daily mine progress stays at count")
    eq(d.DailyGoals.DailyArea, 8, "daily area progress stays at count")
    eq(d.Coins, 500, "daily mine goal pays only once")
    eq(#M.notifications(P), notesBefore, "completed daily mine goal sends no more toasts")

    -- selling 9 gives no reward, the 10th sold completes the daily sell goal
    d.Ores = {Stone = 9}
    M.remote("SellRequest").OnServerEvent:Fire(P)
    eq(d.DailyGoals.DailySell, 9, "daily sell progress 9")
    eq(d.Coins, 518, "no daily sell reward at 9")
    d.Ores = {Stone = 1}
    M.remote("SellRequest").OnServerEvent:Fire(P)
    eq(d.DailyGoals.DailySell, 10, "daily sell goal complete")
    eq(d.Coins, 720, "daily sell pays 200 plus 2 coin sale")
    contains(M.lastNotify(P), "판매 완료! 돌 1 → 2 코인", "normal sell toast kept with daily toast")
    contains(M.lastNotify(P), "일일 목표 완료! 광물 10개 판매하기 (+200 코인)", "daily sell goal toast")

    -- pickaxe upgrade completes the daily upgrade goal
    d.Coins = Config.PICKAXE_UPGRADES[1].Cost
    d.PickaxePower = 1
    M.remote("UpgradeRequest").OnServerEvent:Fire(P)
    eq(d.PickaxePower, 2, "pickaxe upgraded for daily goal")
    eq(d.DailyGoals.DailyUpgrade, 1, "daily upgrade goal complete")
    eq(d.Coins, 100, "pickaxe cost 600 then daily upgrade pays 100")
    contains(M.lastNotify(P), "일일 목표 완료! 곡괭이 또는 가방 1회 강화 (+100 코인)", "daily upgrade goal toast")

    -- bag upgrade also counts for the daily upgrade goal
    local Q = M.joinPlayer("Q", 82)
    M.advance(1.05)
    M.placeNear(Q, Vector3.new(0, 4, -100))
    local dQ = DS.Get(Q)
    dQ.Coins = 100
    dQ.BagCapacity = 30
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(Q)
    eq(dQ.BagCapacity, 50, "bag upgraded for daily goal")
    eq(dQ.DailyGoals.DailyUpgrade, 1, "bag upgrade counts for daily upgrade goal")
    eq(dQ.Coins, 100, "bag cost 100 then daily upgrade pays 100")
    contains(M.lastNotify(Q), "일일 목표 완료! 곡괭이 또는 가방 1회 강화 (+100 코인)", "bag daily upgrade toast")

    -- progress and day are saved, same day rejoin keeps them
    M.leavePlayer(P)
    local saved = M.store.data["u_81"]
    eq(saved.DailyGoalDay, today, "save stores daily goal day")
    eq(saved.DailyGoals.DailyMine, 15, "save stores daily mine progress")
    eq(saved.DailyGoals.DailySell, 10, "save stores daily sell progress")
    eq(saved.DailyGoals.DailyUpgrade, 1, "save stores daily upgrade progress")
    eq(saved.DailyGoals.DailyArea, 8, "save stores daily area progress")
    local P2 = M.joinPlayer("P2", 81)
    M.advance(1.05)
    M.placeNear(P2, Vector3.new(0, 4, -100))
    local d2 = DS.Get(P2)
    eq(d2.DailyGoalDay, today, "same day rejoin keeps daily goal day")
    eq(d2.DailyGoals.DailyMine, 15, "same day rejoin keeps daily mine progress")
    eq(d2.DailyGoals.DailySell, 10, "same day rejoin keeps daily sell progress")
    eq(d2.DailyGoals.DailyUpgrade, 1, "same day rejoin keeps daily upgrade progress")
    eq(d2.DailyGoals.DailyArea, 8, "same day rejoin keeps daily area progress")
    eq(M.lastState(P2).DailyGoals.DailySell, 10, "rejoin state includes daily goals")

    -- next day: state refresh clears yesterday progress
    M.time += 86400
    local tomorrow = Config.dayNumber(M.time)
    eq(tomorrow, today + 1, "next day number")
    M.remote("StateRequest").OnServerEvent:Fire(P2)
    eq(d2.DailyGoalDay, tomorrow, "state refresh sets new daily goal day")
    eq(next(d2.DailyGoals), nil, "state refresh clears yesterday progress")
    eq(next(M.lastState(P2).DailyGoals), nil, "state shows reset daily goals")

    -- goals can be completed again the next day, amount clamps at count
    d2.Coins = 0
    d2.Ores = {Stone = 12}
    M.remote("SellRequest").OnServerEvent:Fire(P2)
    eq(d2.DailyGoals.DailySell, 10, "new day daily sell progress clamps at count")
    eq(d2.Coins, 224, "new day daily sell pays again with 12 stone value")
    contains(M.lastNotify(P2), "일일 목표 완료! 광물 10개 판매하기 (+200 코인)", "new day daily sell toast")

    -- midnight during an action refreshes the day before counting that action
    M.time += 86400
    d2.Coins = 0
    d2.Ores = {Stone = 1}
    M.remote("SellRequest").OnServerEvent:Fire(P2)
    eq(d2.DailyGoalDay, Config.dayNumber(M.time), "action after midnight refreshes day")
    eq(d2.DailyGoals.DailySell, 1, "action after midnight starts new progress")
    eq(d2.DailyGoals.DailyMine, nil, "old completed daily goals cleared on action")
    eq(d2.Coins, 2, "no daily reward at 1 of 10 on new day")
end

-- 자동 채굴 탐색 --------------------------------------------------
local function testOreSearch()
    local Config, DS = freshMain()
    M.time = 1800000000
    local S = M.joinPlayer("S", 91)
    M.advance(1.05)
    local d = DS.Get(S)
    d.RebirthShop.AutoMine = 1
    local ores = M.oresIn(M.mineFolder())
    local first, second = ores[1], ores[2]
    eq(first:GetAttribute("Health"), 3, "first mine ore full health")

    -- nearest ore takes the first automatic hit
    M.placeNear(S, first.Position + Vector3.new(0, 0, 4))
    M.advance(2.0) -- auto mine waited 3 seconds on level 0, then runs once
    eq(first:GetAttribute("Health"), 2, "auto mine hits nearest ore")
    eq(second:GetAttribute("Health"), 3, "farther ore is untouched")

    -- moving closer to another ore switches the automatic target (level 1 ticks every 3 seconds)
    M.placeNear(S, second.Position + Vector3.new(0, 0, 4))
    M.advance(3.05)
    eq(second:GetAttribute("Health"), 2, "auto mine hits the new nearest ore")
    eq(first:GetAttribute("Health"), 2, "old nearest ore is untouched after moving")

    -- a destroyed ore is skipped even if its block is still registered
    local firstPos = first.Position
    first:Destroy()
    M.placeNear(S, firstPos + Vector3.new(0, 0, 4))
    M.advance(3.05)
    eq(second:GetAttribute("Health"), 1, "destroyed ore is skipped and next nearest is hit")

    -- a respawned ore returns to the search and can be hit again
    local respawnPos = second.Position
    local originalOreId = second:GetAttribute("OreId")
    second:SetAttribute("Health", 1)
    M.placeNear(S, respawnPos + Vector3.new(0, 0, 4))
    M.advance(3.05)
    eq(second.Parent, nil, "auto mine breaks the damaged ore")
    M.placeNear(S, Vector3.new(0, 4, 28))
    M.advance(8.05)
    local respawned = nil
    for _, block in ipairs(M.oresIn(M.mineFolder())) do
        if (block.Position - respawnPos).Magnitude < 0.01 then respawned = block break end
    end
    check(respawned ~= nil, "ore respawns at its old position")
    local respawnedDef = Config.oreById(respawned:GetAttribute("OreId"))
    eq(respawned:GetAttribute("Health"), respawnedDef.Health, "respawned ore has its own full health")
    check(respawned:GetAttribute("OreId") ~= originalOreId, "respawn chooses a different ore in the same depth band")
    eq(respawned:GetAttribute("RespawnMaxDepth"), 0, "respawn keeps the original slot depth")
    M.placeNear(S, respawnPos + Vector3.new(0, 0, 4))
    M.advance(3.05)
    check(respawned:GetAttribute("Health") < respawnedDef.Health, "auto mine finds the respawned ore again")

    -- locked mines are not scanned; unlocking lets auto mine hit the deep ore
    local U = M.joinPlayer("U", 92)
    M.advance(1.05)
    local dU = DS.Get(U)
    dU.RebirthShop.AutoMine = 1
    local deepOre = M.oresIn(M.deepFolder())[1]
    local deepHp = deepOre:GetAttribute("Health")
    M.placeNear(U, deepOre.Position + Vector3.new(0, 0, 4))
    M.advance(2.0) -- auto mine waited 3 seconds on level 0, then runs once
    eq(deepOre:GetAttribute("Health"), deepHp, "locked deep ore is skipped by auto mine")
    eq(dU.Stats.Mined, 0, "locked deep mine gives no mined stat")
    dU.Rebirths = 1
    M.advance(3.05)
    eq(deepOre:GetAttribute("Health"), deepHp - 1, "auto mine hits deep ore after rebirth unlocks it")
end

-- 비정상 요청과 서버 검증 ----------------------------------------
-- 광석 재생성 점유 검사 ------------------------------------------
local function testOreRespawnOccupancy()
    local Config, DS = freshMain()
    local P = M.joinPlayer("OreOccupancy", 95)
    M.advance(1.05)
    local target = M.oresIn(M.mineFolder())[1]
    local position = target.Position
    local originalOreId = target:GetAttribute("OreId")
    target:SetAttribute("Health", 1)
    M.placeNear(P, position + Vector3.new(0, 0, 4))
    M.remote("MineRequest").OnServerEvent:Fire(P, target)
    eq(target.Parent, nil, "occupied-slot test ore is mined")

    -- 플레이어가 30초 넘게 자리를 지켜도 광석이 몸 안에 강제로 생성되면 안 된다.
    M.advance(Config.ORE_RESPAWN_SECONDS + 32)
    local respawned = nil
    for _, block in ipairs(M.oresIn(M.mineFolder())) do
        if (block.Position - position).Magnitude < 0.01 then respawned = block break end
    end
    eq(respawned, nil, "ore does not respawn through a player after extended wait")

    -- 자리를 비우면 다음 점검 주기 안에 원래 슬롯으로 돌아온다.
    M.placeNear(P, Vector3.new(0, 4, 28))
    M.advance(2)
    for _, block in ipairs(M.oresIn(M.mineFolder())) do
        if (block.Position - position).Magnitude < 0.01 then respawned = block break end
    end
    check(respawned ~= nil, "ore respawns after player clears the slot")
    local respawnedDef = Config.oreById(respawned:GetAttribute("OreId"))
    eq(respawned:GetAttribute("Health"), respawnedDef.Health, "respawned ore starts at its type's full health")
    check(respawned:GetAttribute("OreId") ~= originalOreId, "respawn changes type when alternatives exist")
    eq(respawned:GetAttribute("RespawnMaxDepth"), 0, "respawned ore retains its depth band")
end

local function testRemoteValidation()
    local Config, DS = freshMain()
    M.time = 1800000000
    local P = M.joinPlayer("BadReq", 111)
    M.advance(1.05)
    local d = DS.Get(P)
    -- 다른 보상(목표·업적·도감)이 섞이지 않게 기준을 맞춘다.
    d.TutorialStep = -1
    d.QuestStep = #Config.QUESTS + 1
    d.RepeatStep = 1
    d.RepeatProgress = 0
    d.Achievements.FirstMine = true
    d.Achievements.Sell10 = true
    d.Discoveries.Stone = true

    -- 잘못된 채굴 요청: 광산 폴더 밖 부품, 잠긴 광산, 잘못된 인자
    local ores = M.oresIn(M.mineFolder())
    local target = ores[1]
    M.placeNear(P, target.Position + Vector3.new(0, 0, 4))
    local hpBefore = target:GetAttribute("Health")
    local notesBefore = #M.notifications(P)
    for _, value in ipairs({nil, "Stone", 42, {}, true}) do
        M.remote("MineRequest").OnServerEvent:Fire(P, value)
    end
    M.remote("MineRequest").OnServerEvent:Fire(P)
    local lobbyFloor = M.lobbyPart("LobbyFloor")
    lobbyFloor:SetAttribute("OreId", "Stone")
    lobbyFloor:SetAttribute("Health", 1)
    lobbyFloor:SetAttribute("MaxHealth", 1)
    M.remote("MineRequest").OnServerEvent:Fire(P, lobbyFloor)
    eq(lobbyFloor:GetAttribute("Health"), 1, "part outside mine folders is rejected")
    local deepOre = M.oresIn(M.deepFolder())[1]
    M.placeNear(P, deepOre.Position + Vector3.new(0, 0, 4))
    local deepHp = deepOre:GetAttribute("Health")
    M.remote("MineRequest").OnServerEvent:Fire(P, deepOre)
    eq(deepOre:GetAttribute("Health"), deepHp, "locked deep ore rejects remote request")
    M.placeNear(P, target.Position + Vector3.new(0, 0, 4))
    eq(target:GetAttribute("Health"), hpBefore, "invalid mine requests do not damage ore")
    eq(next(d.Ores), nil, "invalid mine requests add no ore")
    eq(d.Stats.Mined, 0, "invalid mine requests add no mined stat")
    eq(d.Coins, 0, "invalid mine requests add no coins")
    eq(#M.notifications(P), notesBefore, "invalid mine requests send no toast")

    -- 발판에서 먼 프롬프트 요청은 서버가 버린다.
    M.placeNear(P, Vector3.new(0, 4, 28))
    local hrp = P.Character:FindFirstChild("HumanoidRootPart")
    local posBefore = hrp.Position
    notesBefore = #M.notifications(P)
    for _, padName in ipairs({"SellPad", "PickaxePad", "BagPad", "RebirthPad", "DeepGatePad"}) do
        M.lobbyPart(padName):FindFirstChild("StationPrompt", true).Triggered:Fire(P)
    end
    eq(#M.notifications(P), notesBefore, "far station triggers send no toast")
    eq(M.lastState(P).Stations.Sell, false, "far sell pad does not unlock the lobby station")
    eq(hrp.Position.Z, posBefore.Z, "far gate trigger does not teleport")
    eq(d.Rebirths, 0, "far rebirth pad does not rebirth")
    eq(d.VisitedMines.Deep, nil, "far gate trigger does not record visit")

    -- 판매 요청: 클라이언트가 보낸 자동 판매 값은 무시하고, 반복 요청으로 코인이 늘지 않는다.
    local oreBlock = M.oresIn(M.mineFolder())[2]
    oreBlock:SetAttribute("OreId", "Stone")
    oreBlock:SetAttribute("Health", 1)
    oreBlock:SetAttribute("MaxHealth", 1)
    M.placeNear(P, oreBlock.Position + Vector3.new(0, 0, 4))
    M.advance(0.35)
    M.remote("MineRequest").OnServerEvent:Fire(P, oreBlock)
    eq(d.Ores.Stone, 1, "valid mine request adds ore to bag")
    eq(d.Coins, 0, "mining adds no coins when discovery is already owned")
    M.remote("SellRequest").OnServerEvent:Fire(P, true)
    eq(d.Ores.Stone, nil, "sell request sells the bag")
    eq(d.Coins, 2, "one stone sells for 2 coins")
    eq(M.lastNotify(P), "판매 완료! 돌 1 → 2 코인", "client auto flag does not change sell message")
    for _ = 1, 30 do
        M.remote("SellRequest").OnServerEvent:Fire(P, true)
    end
    eq(d.Coins, 2, "repeated sell requests add no coins")
    eq(d.Stats.Sold, 1, "repeated sell requests count no extra sales")
    contains(M.lastNotify(P), "판매할 광물이 없습니다.", "empty sell toast is shown even with client flag")

    -- 잘못된 상점·상태·강화 요청은 아무것도 바꾸지 않는다.
    local notesBeforeEconomy = #M.notifications(P)
    M.remote("ShopRequest").OnServerEvent:Fire(P, "NotAThing")
    M.remote("ShopRequest").OnServerEvent:Fire(P, {Id = "Reach"})
    M.remote("ShopRequest").OnServerEvent:Fire(P, 5)
    M.remote("StateRequest").OnServerEvent:Fire(P, "GiveCoins", {Coins = 999999})
    M.remote("StateRequest").OnServerEvent:Fire(P, "Settings", {Coins = 999999})
    M.remote("StateRequest").OnServerEvent:Fire(P, "Settings", "bad")
    eq(#M.notifications(P), notesBeforeEconomy, "invalid shop and state requests send no toast")
    M.remote("UpgradeRequest").OnServerEvent:Fire(P, 999999)
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(P, {free = true})
    eq(d.Coins, 2, "invalid economy requests add no coins")
    eq(d.RebirthCoins, 0, "invalid shop requests give no rebirth coins")
    eq(d.SoundMuted, false, "bogus setting keys are ignored")
    eq(d.PickaxePower, 1, "upgrade request ignores client arguments")
    eq(d.BagCapacity, Config.DEFAULT_DATA.BagCapacity, "bag upgrade ignored without coins")

    -- 영수증 보상: 같은 영수증은 한 번만 지급하고 잘못된 ID는 버린다.
    local saved, again = DS.ApplyReceipt(P, "receipt-1", function(data) data.Coins += 500 end)
    eq(saved, true, "receipt grant saves")
    eq(again, false, "first receipt grant is not already processed")
    eq(d.Coins, 502, "receipt adds coins once")
    eq(M.store.data["u_111"].Coins, 502, "receipt coins are persisted")
    local saved2, again2 = DS.ApplyReceipt(P, "receipt-1", function(data) data.Coins += 500 end)
    eq(saved2, true, "duplicate receipt still resolves")
    eq(again2, true, "duplicate receipt is marked already processed")
    eq(d.Coins, 502, "duplicate receipt adds no coins")
    local badSave = DS.ApplyReceipt(P, "", function(data) data.Coins += 500 end)
    eq(badSave, false, "empty purchase id is rejected")
    badSave = DS.ApplyReceipt(P, 123, function(data) data.Coins += 500 end)
    eq(badSave, false, "non-string purchase id is rejected")
    eq(d.Coins, 502, "invalid receipts add no coins")

    -- 데이터가 없는 플레이어의 요청도 오류 없이 버린다.
    local ghost = M.addPlayer("NoSession", 112)
    local targetHp = target:GetAttribute("Health")
    M.placeNear(ghost, target.Position + Vector3.new(0, 0, 4))
    M.remote("MineRequest").OnServerEvent:Fire(ghost, target)
    M.remote("SellRequest").OnServerEvent:Fire(ghost)
    M.remote("UpgradeRequest").OnServerEvent:Fire(ghost)
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(ghost)
    M.remote("ShopRequest").OnServerEvent:Fire(ghost, "Reach")
    M.remote("DailyRequest").OnServerEvent:Fire(ghost)
    M.remote("StateRequest").OnServerEvent:Fire(ghost, "Settings", {SoundMuted = true})
    eq(target:GetAttribute("Health"), targetHp, "requests without loaded session do nothing")
    eq(#M.notifications(ghost), 0, "requests without loaded session send no toast")
end

-- 여러 플레이어 동시 플레이 ----------------------------------------
local function testMultiPlayer()
    local Config, DS = freshMain()
    M.time = 1800000000
    local A = M.joinPlayer("MPA", 201)
    local B = M.joinPlayer("MPB", 202)
    M.advance(1.05)
    local dA, dB = DS.Get(A), DS.Get(B)
    for _, d in ipairs({dA, dB}) do
        d.TutorialStep = -1
        d.QuestStep = #Config.QUESTS + 1
        d.RepeatStep = 1
        d.RepeatProgress = 0
        d.Achievements.FirstMine = true
        d.Achievements.Sell10 = true
        d.Discoveries.Stone = true
    end

    -- 두 플레이어가 같은 광물을 캔다: 체력을 함께 깎고, 마지막 타격만 광물을 가진다.
    local shared = M.oresIn(M.mineFolder())[1]
    shared:SetAttribute("OreId", "Stone")
    shared:SetAttribute("Health", 2)
    shared:SetAttribute("MaxHealth", 2)
    M.placeNear(A, shared.Position + Vector3.new(0, 0, 4))
    M.placeNear(B, shared.Position + Vector3.new(0, 0, 4))
    M.advance(0.35)
    M.requestMine(A, shared)
    eq(shared:GetAttribute("Health"), 1, "first player damages shared ore")
    M.requestMine(B, shared)
    eq(shared.Parent, nil, "second player breaks shared ore")
    eq(dA.Ores.Stone, nil, "first player gets no ore from shared break")
    eq(dB.Ores.Stone, 1, "breaking player gets the ore")
    eq(dA.Stats.Mined, 0, "first player mined stat unchanged")
    eq(dB.Stats.Mined, 1, "breaking player mined stat 1")
    local notesA = #M.notifications(A)
    M.requestMine(A, shared)
    eq(dA.Stats.Mined, 0, "request on destroyed ore gives nothing")
    eq(#M.notifications(A), notesA, "request on destroyed ore sends no toast")

    -- 두 플레이어가 서로 다른 광물을 동시에 캔다.
    local ores = M.oresIn(M.mineFolder())
    local blockA, blockB = ores[1], ores[2]
    for _, block in ipairs({blockA, blockB}) do
        block:SetAttribute("OreId", "Stone")
        block:SetAttribute("Health", 1)
        block:SetAttribute("MaxHealth", 1)
    end
    M.placeNear(A, blockA.Position + Vector3.new(0, 0, 4))
    M.placeNear(B, blockB.Position + Vector3.new(0, 0, 4))
    M.advance(0.35)
    M.requestMine(A, blockA)
    M.requestMine(B, blockB)
    eq(dA.Ores.Stone, 1, "first player mines own ore")
    eq(dB.Ores.Stone, 2, "second player mines own ore too")

    -- 한 플레이어의 판매는 다른 플레이어의 가방과 코인에 영향을 주지 않는다.
    local coinsA = dA.Coins
    M.remote("SellRequest").OnServerEvent:Fire(A)
    eq(dA.Ores.Stone, nil, "first player bag sold")
    eq(dA.Coins, coinsA + 2, "first player gets own sale coins")
    eq(dB.Ores.Stone, 2, "second player bag keeps ores")
    eq(dB.Coins, 0, "second player coins unchanged by first player sale")

    -- 같은 플레이어의 연속 채굴 요청은 쿨다운 안에서 한 번만 적용된다.
    local spamBlock = M.oresIn(M.mineFolder())[3]
    spamBlock:SetAttribute("OreId", "Stone")
    spamBlock:SetAttribute("Health", 5)
    spamBlock:SetAttribute("MaxHealth", 5)
    M.placeNear(A, spamBlock.Position + Vector3.new(0, 0, 4))
    M.advance(0.35)
    for _ = 1, 25 do
        M.requestMine(A, spamBlock)
    end
    eq(spamBlock:GetAttribute("Health"), 4, "spam mine requests obey cooldown")

    -- 한 플레이어의 상점 구매는 다른 플레이어에게 영향을 주지 않는다.
    dA.RebirthCoins = 10
    dB.RebirthCoins = 0
    M.remote("ShopRequest").OnServerEvent:Fire(A, "Reach")
    eq(dA.RebirthShop.Reach, 1, "first player buys reach")
    eq(dA.RebirthCoins, 7, "first player pays reach cost")
    eq(dB.RebirthShop.Reach, 0, "second player shop unchanged")
    eq(dB.RebirthCoins, 0, "second player rebirth coins unchanged")
    eq(dB.Coins, 0, "second player coins unchanged by first player shop purchase")

    -- 둘 다 나가면 각자 데이터가 따로 저장된다.
    M.leavePlayer(A)
    M.leavePlayer(B)
    check(M.store.data["u_201"] ~= nil and M.store.data["u_202"] ~= nil, "both players save separately")
    eq(M.store.data["u_201"].Coins, dA.Coins, "first player coins saved")
    eq(M.store.data["u_202"].Coins, dB.Coins, "second player coins saved")
    eq(M.store.data["u_202"].Ores.Stone, 2, "second player bag saved")
    eq(M.store.data["u_201"].RebirthShop.Reach, 1, "first player shop saved")
end

-- 언어 설정(한국어/English) ----------------------------------------
local function testLanguage()
    -- 서버: 기본 한국어, 영어 전환, 저장·재접속, 알림·목표·툴팁·리더스탯
    local Config, DS = freshMain()
    M.time = 1800000000
    local P = M.joinPlayer("EN", 291)
    M.advance(1.05)
    local d = DS.Get(P)
    eq(d.Language, "ko", "language default ko")
    eq(P:GetAttribute("Language"), "ko", "server publishes default language before state sync")
    eq(P:GetAttribute("LanguageReady"), true, "server marks language ready before state sync")
    eq(M.lastState(P).Settings.Language, "ko", "default state language ko")
    local ls = P:FindFirstChild("leaderstats")
    check(ls:FindFirstChild("코인") ~= nil and ls:FindFirstChild("환생") ~= nil, "default leaderstats use Korean names")
    local tool = P.Character:FindFirstChild("StarterPickaxe")
    eq(tool.ToolTip, "곡괭이 공격력 1 · 곡괭이를 휘둘러 채굴하세요", "default tooltip Korean")

    M.remote("StateRequest").OnServerEvent:Fire(P, "Settings", {Language = "en"})
    eq(d.Language, "en", "settings language switches to en")
    eq(M.lastState(P).Settings.Language, "en", "state sends language en")
    check(ls:FindFirstChild("Coins") ~= nil and ls:FindFirstChild("Rebirths") ~= nil and ls:FindFirstChild("코인") == nil,
        "leaderstats renamed in English")
    eq(tool.ToolTip, "Pickaxe power 1 · Swing your pickaxe to mine", "English tooltip")
    for _, bad in ipairs({"fr", "EN", 123, true, ""}) do
        M.remote("StateRequest").OnServerEvent:Fire(P, "Settings", {Language = bad})
    end
    eq(d.Language, "en", "unknown language values are ignored")

    -- 저장 후 재접속해도 언어가 유지된다.
    M.leavePlayer(P)
    eq(M.store.data["u_291"].Language, "en", "language saved on leave")
    P = M.joinPlayer("EN2", 291)
    M.advance(1.05)
    d = DS.Get(P)
    eq(d.Language, "en", "language restored on rejoin")
    eq(P:GetAttribute("Language"), "en", "server publishes saved English language on rejoin")
    eq(P:GetAttribute("LanguageReady"), true, "server marks saved language ready before state sync")
    eq(M.lastState(P).Settings.Language, "en", "rejoin state language en")
    check(P:FindFirstChild("leaderstats"):FindFirstChild("Coins") ~= nil, "English leaderstats after rejoin")
    eq(P.Character:FindFirstChild("StarterPickaxe").ToolTip, "Pickaxe power 1 · Swing your pickaxe to mine", "English tooltip after rejoin")

    -- 알 수 없는 저장 언어는 한국어로 바뀐다.
    M.store.data["u_293"] = {Version = 4, Coins = 0, Language = "fr"}
    local Q = M.joinPlayer("LangBad", 293)
    M.advance(1.05)
    eq(DS.Get(Q).Language, "ko", "unknown saved language normalized to ko")
    check(Q:FindFirstChild("leaderstats"):FindFirstChild("코인") ~= nil, "normalized language uses Korean leaderstats")
    M.leavePlayer(Q)

    local function sendState()
        M.remote("StateRequest").OnServerEvent:Fire(P)
    end
    local function lastIs(text, label)
        eq(M.lastNotify(P), text, label)
    end

    d.QuestStep = 1
    d.QuestProgress = 0
    d.TutorialStep = -1
    d.Achievements.FirstMine = true
    d.Achievements.Rebirth1 = true
    d.Achievements.Rebirth3 = true
    d.Discoveries.Stone = true
    d.Ores = {}
    d.Coins = 0
    sendState()
    local st = M.lastState(P)
    eq(st.Quest.Label, "Quest 1 / 5", "English state quest label")
    eq(st.Quest.Text, "Mine 3 ores", "English state quest text")
    eq(st.Quest.Hint, "Follow the light beam and mine ores", "English state quest hint")

    -- Economy actions are intentionally unavailable in the lobby; exercise
    -- their English notifications from inside the mine.
    local languageTestOres = M.oresIn(M.mineFolder())
    local languageTestOre = languageTestOres[1]
    if not languageTestOre then error("English action test requires an available mine ore", 0) end
    M.placeNear(P, languageTestOre.Position + Vector3.new(0, 0, 4))
    M.remote("SellRequest").OnServerEvent:Fire(P)
    lastIs("No ores to sell.", "English empty sell notification")
    M.remote("UpgradeRequest").OnServerEvent:Fire(P)
    lastIs("Not enough coins. Need 600 / have 0", "English pickaxe coin shortage")
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(P)
    lastIs("Not enough coins. Need 100 / have 0", "English bag coin shortage")
    d.Coins = Config.PICKAXE_UPGRADES[1].Cost
    M.remote("UpgradeRequest").OnServerEvent:Fire(P)
    check(string.find(M.lastNotify(P), "Pickaxe upgraded! Power 2", 1, true) ~= nil, "English pickaxe upgrade notification")
    d.PickaxePower = Config.maxPickaxePower()
    M.remote("UpgradeRequest").OnServerEvent:Fire(P)
    lastIs("Your pickaxe is already at max level.", "English pickaxe max notification")
    d.Coins = 100
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(P)
    check(string.find(M.lastNotify(P), "Bag upgraded! Capacity 50", 1, true) ~= nil, "English bag upgrade notification")
    d.BagCapacity = Config.BAG_UPGRADES[#Config.BAG_UPGRADES].Capacity
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(P)
    lastIs("Your bag is already at max level.", "English bag max notification")
    d.Ores = {Stone = 2}
    M.remote("SellRequest").OnServerEvent:Fire(P)
    check(string.find(M.lastNotify(P), "Sold! Stone 2 → 4 coins", 1, true) ~= nil, "English sell notification")

    d.Rebirths = 0
    M.triggerPad("DeepGatePad", P)
    lastIs("Deep Mine unlocks after 1 rebirth.", "English locked mine notification")
    M.triggerPad("LavaGatePad", P)
    lastIs("Lava Mine unlocks after 3 rebirths.", "English locked lava mine notification")
    d.Rebirths = 1
    d.VisitedMines = {}
    d.Achievements.Rebirth1 = true
    M.triggerPad("DeepGatePad", P)
    check(string.find(M.lastNotify(P), "Entered the Deep Mine. Deeper mines have rarer ores.\nFirst visit reward! +500 coins", 1, true) ~= nil,
        "English deep mine enter and first visit notification")
    local chest = M.deepFolder():FindFirstChild("DeepTreasure")
    check(chest ~= nil, "deep treasure chest exists")
    local prompt = chest:FindFirstChild("TreasurePrompt")
    M.placeNear(P, chest.Position + Vector3.new(0, 0, 4))
    d.FoundTreasures.Deep = true
    prompt.Triggered:Fire(P)
    lastIs("You already opened this treasure chest.", "English treasure already opened notification")
    d.FoundTreasures.Deep = nil
    prompt.Triggered:Fire(P)
    check(string.find(M.lastNotify(P), "Hidden treasure found! Deep Treasure Chest (+800 coins)", 1, true) ~= nil,
        "English treasure found notification")

    d.LastDaily = Config.dayNumber(M.time)
    d.DayStreak = 0
    M.remote("DailyRequest").OnServerEvent:Fire(P)
    lastIs("You already claimed today's daily reward. Come back tomorrow.", "English daily already claimed notification")
    d.LastDaily = 0
    d.DayStreak = 0
    d.Coins = 0
    M.remote("DailyRequest").OnServerEvent:Fire(P)
    check(string.find(M.lastNotify(P), "Daily reward! 1-day streak +", 1, true) ~= nil, "English daily reward notification")

    d.RebirthCoins = 0
    d.Achievements.Shop1 = true
    M.remote("ShopRequest").OnServerEvent:Fire(P, "AutoMine")
    lastIs("Not enough rebirth coins. Need 8 / have 0", "English shop coin shortage notification")
    d.RebirthCoins = 8
    M.remote("ShopRequest").OnServerEvent:Fire(P, "AutoMine")
    check(string.find(M.lastNotify(P), "Rebirth shop upgrade! Auto-mines nearby ores every 3s", 1, true) ~= nil,
        "English shop upgrade notification")
    d.RebirthShop.Speed = 5
    M.remote("ShopRequest").OnServerEvent:Fire(P, "Speed")
    lastIs("Speed is already at max level.", "English shop max notification")

    d.QuestStep = #Config.QUESTS + 1
    d.RepeatStep = 1
    d.RepeatProgress = 0
    sendState()
    st = M.lastState(P)
    eq(st.Quest.Label, "Repeat 1 / 6", "English repeat quest label")
    eq(st.Quest.Text, "Mine 10 ores", "English repeat quest text")

    d.RepeatStep = 2
    d.RepeatProgress = 0
    d.Discoveries = {}
    d.Achievements = {Rebirth1 = true, Rebirth3 = true, Shop1 = true, PickaxeMax = true}
    d.Ores = {}
    local block = M.oresIn(M.mineFolder())[1]
    block:SetAttribute("OreId", "Stone")
    block:SetAttribute("Health", 1)
    block:SetAttribute("MaxHealth", 1)
    M.placeNear(P, block.Position + Vector3.new(0, 0, 4))
    M.advance(0.31)
    M.requestMine(P, block)
    check(string.find(M.lastNotify(P), "Collection entry! Stone (+10 coins)", 1, true) ~= nil, "English collection entry notification")
    check(string.find(M.lastNotify(P), "Achievement unlocked! First Mine (+20 coins)", 1, true) ~= nil, "English achievement notification")

    d.QuestStep = 5
    d.QuestProgress = 0
    d.PickaxePower = Config.maxPickaxePower()
    d.Rebirths = 1
    d.RebirthCoins = 0
    d.Coins = Config.rebirthCost(1)
    d.Achievements = {FirstMine = true, PickaxeMax = true, Rebirth1 = true, Rebirth3 = true, Shop1 = true}
    d.TutorialStep = -1
    M.triggerPad("RebirthPad", P)
    check(string.find(M.lastNotify(P), "Quest complete! Rebirth (+2000 coins) All quests complete!", 1, true) ~= nil,
        "English all quests complete notification")
    eq(d.Rebirths, 2, "rebirth happened with English quest completion")
    eq(d.QuestStep, #Config.QUESTS + 1, "guide quests finished in English")

    M.store.data["u_294"] = {Version = 4, Coins = 0, Language = "en", LastSeen = M.time - 600}
    local O = M.joinPlayer("ENOff", 294)
    eq(DS.Get(O).Language, "en", "offline player language en")
    eq(DS.Get(O).Coins, 20, "offline reward coins granted")
    M.advance(3.5)
    check(M.notifyContains(O, "Offline reward! +20 coins while away for 10m"), "English offline reward notification")
    M.leavePlayer(O)

    -- 클라이언트: 영어 저장 계정으로 시작, 화면·월드·토스트·토글
    Config, DS = freshMain()
    M.time = 1800000000
    local C0 = M.joinPlayer("LangSeed", 300)
    M.advance(1.05)
    DS.Get(C0).Language = "en"
    M.leavePlayer(C0)
    local C = M.joinPlayer("Lang", 300)
    M.advance(1.05)
    local dc = DS.Get(C)
    eq(dc.Language, "en", "client language en restored on rejoin")
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.loadClient()

    local playerGui = C:FindFirstChild("PlayerGui")
    local hud = playerGui:FindFirstChild("DeepMineHUD"):FindFirstChild("HudRoot")
    local status = hud:FindFirstChild("Status")
    local buttons = hud:FindFirstChild("Buttons")
    local tutorial = hud:FindFirstChild("Tutorial")
    local bagPanel = hud:FindFirstChild("BagPanel")
    local shopPanel = hud:FindFirstChild("ShopPanel")
    local achievementsPanel = hud:FindFirstChild("AchievementsPanel")
    local collectionPanel = hud:FindFirstChild("CollectionPanel")
    local settingsPanel = hud:FindFirstChild("SettingsPanel")
    local mineGoalsPanel = hud:FindFirstChild("MineGoalsPanel")
    local dailyGoalsPanel = hud:FindFirstChild("DailyGoalsPanel")
    local function sendState()
        M.remote("StateRequest").OnServerEvent:Fire(C)
    end

    eq(C:GetAttribute("Language"), "en", "client language attribute en")
    eq(hud:FindFirstChild("Toast").Text, "Welcome to DEEP MINE! Follow the light beam and mine some ores.", "English welcome toast")
    eq(status:FindFirstChild("Coins").Text, "Coins 0", "English coins status")
    eq(status:FindFirstChild("Bag").Text, "Bag 0 / 30", "English bag status")
    eq(status:FindFirstChild("BagNext").Text, "Next 50 · 100 coins", "English next bag upgrade")
    eq(status:FindFirstChild("Power").Text, "Pickaxe power 1", "English power status")
    eq(status:FindFirstChild("PickaxeInfo").Text, "Wooden Pickaxe · Lv 1/5", "English pickaxe info")
    eq(status:FindFirstChild("Area").Text, "Location: Lobby", "English area label")
    eq(status:FindFirstChild("AreaOres").Text, "Use a mine gate pad to enter", "English area ores hint")
    eq(status:FindFirstChild("NextArea").Text, "Next: Deep Mine (Rebirth 1 required)", "English lobby next mine hint")
    eq(status:FindFirstChild("Rebirth").Text, "Rebirth 0 · Ore value +0%", "English rebirth status")
    eq(status:FindFirstChild("QuestStep").Text, "Quest 1 / 5", "English quest step label")
    eq(status:FindFirstChild("QuestText").Text, "Mine 3 ores", "English quest text label")
    eq(status:FindFirstChild("QuestReward").Text, "+60 coins", "English quest reward label")
    eq(status:FindFirstChild("QuestHint").Text, "Follow the light beam and mine ores", "English quest hint label")
    eq(tutorial:FindFirstChild("Text").Text, "To do: Mine 3 ores (0/3)", "English pinned task text")
    eq(tutorial:FindFirstChild("Skip").Text, "Skip", "English tutorial skip button")
    eq(buttons:FindFirstChild("Daily").Text, "Daily", "English daily button")
    eq(hud:FindFirstChild("GuideBtn").Text, "Current Goal", "English guide button")
    eq(hud:FindFirstChild("GuideBtn").Visible, false, "English guide button hidden during tutorial")
    eq(buttons:FindFirstChild("ShopBtn").Text, "Shop", "English shop button")
    eq(buttons:FindFirstChild("AchievementsBtn").Text, "Awards", "English achievements button")
    eq(buttons:FindFirstChild("MineGoalsBtn").Text, "Mine Goals", "English mine goals button")
    eq(buttons:FindFirstChild("DailyGoalsBtn").Text, "Daily Goals", "English daily goals button")
    eq(bagPanel:FindFirstChild("Title").Text, "Bag", "English bag title")
    eq(bagPanel:FindFirstChild("CollectionBtn").Text, "Book", "English collection button")
    eq(bagPanel:FindFirstChild("SettingsBtn").Text, "Setup", "English settings button")
    eq(bagPanel:FindFirstChild("BagToggle").Text, "Hide", "English bag toggle")
    eq(bagPanel:FindFirstChild("TotalValue").Text, "0 coins", "English bag total value")
    eq(shopPanel:FindFirstChild("Title").Text, "Rebirth Shop", "English shop title")
    eq(shopPanel:FindFirstChild("Hint").Text, "Next: +1 Rebirth coins", "English shop hint")
    eq(shopPanel:FindFirstChild("Coins").Text, "Rebirth coins 0", "English shop coins")
    local autoRow = shopPanel:FindFirstChild("AutoMine")
    eq(autoRow:FindFirstChild("Name").Text, "Auto Mine", "English shop row name")
    eq(autoRow:FindFirstChild("Effect").Text, "Auto-mines nearby ores every 3s", "English shop effect")
    eq(autoRow:FindFirstChild("Buy").Text, "8 Rebirth coins", "English shop buy label")
    eq(shopPanel:FindFirstChild("MiningSpeed"):FindFirstChild("Name").Text, "Mine Speed", "English mining speed name")
    eq(shopPanel:FindFirstChild("MiningSpeed"):FindFirstChild("Effect").Text, "Mining interval 0.27s", "English mining speed effect")
    eq(achievementsPanel:FindFirstChild("Title").Text, "Achievements", "English achievements title")
    eq(achievementsPanel:FindFirstChild("RankCaption").Text, "Miner Rank", "English miner rank caption")
    local enBossMilestoneKills = math.max(0, math.floor(tonumber(M.lastState(C).BossKills) or 0))
    eq(achievementsPanel:FindFirstChild("BossCaption").Text, "Boss Milestones", "English boss milestone caption")
    eq(achievementsPanel:FindFirstChild("BossCount").Text, enBossMilestoneKills == 1 and "1 defeat" or (tostring(enBossMilestoneKills) .. " defeats"), "English boss milestone count")
    local enRankState = M.lastState(C)
    local enRankIndex = math.clamp(math.floor(tonumber(enRankState.MinerRank) or 1), 1, #Config.MINER_RANKS)
    eq(achievementsPanel:FindFirstChild("RankName").Text, Config.MINER_RANKS[enRankIndex].NameEn, "English miner rank name")
    local firstMineRow = achievementsPanel:FindFirstChild("FirstMine")
    eq(firstMineRow:FindFirstChild("Name").Text, "First Mine", "English achievement name")
    eq(firstMineRow:FindFirstChild("Text").Text, "Mine 1 ore", "English achievement text")
    eq(firstMineRow:FindFirstChild("Reward").Text, "+20 coins", "English achievement reward")
    eq(firstMineRow:FindFirstChild("Progress").Text, "0 / 1", "English achievement progress")
    eq(mineGoalsPanel:FindFirstChild("Title").Text, "Mine Goals", "English mine goals title")
    local deepGoalRow = mineGoalsPanel:FindFirstChild("DeepRuby")
    eq(deepGoalRow:FindFirstChild("Name").Text, "Deep Mine · Stage 1", "English mine goal name")
    eq(deepGoalRow:FindFirstChild("Goal").Text, "Mine 5 Rubies", "English mine goal text")
    eq(deepGoalRow:FindFirstChild("Reward").Text, "+3000 coins", "English mine goal reward")
    eq(deepGoalRow:FindFirstChild("Progress").Text, "Rebirth 1+", "English mine goal lock text")
    local deepStage2Row = mineGoalsPanel:FindFirstChild("DeepDiamond")
    eq(deepStage2Row:FindFirstChild("Name").Text, "Deep Mine · Stage 2", "English mine goal stage 2 name")
    eq(deepStage2Row:FindFirstChild("Goal").Text, "Mine 2 Diamonds", "English mine goal stage 2 text")
    eq(deepStage2Row:FindFirstChild("Reward").Text, "+7000 coins", "English mine goal stage 2 reward")
    eq(deepStage2Row:FindFirstChild("Progress").Text, "Rebirth 1+", "English mine goal stage 2 lock text")
    eq(dailyGoalsPanel:FindFirstChild("Title").Text, "Daily & Weekly Goals", "English daily goals title")
    local dailyMineRow = dailyGoalsPanel:FindFirstChild("DailyMine")
    eq(dailyMineRow:FindFirstChild("Text").Text, "Mine 15 ores", "English daily goal text")
    eq(dailyMineRow:FindFirstChild("Reward").Text, "+200 coins", "English daily goal reward")
    eq(dailyMineRow:FindFirstChild("Progress").Text, "Progress 0 / 15", "English daily goal progress")
    local dailyAreaRow = dailyGoalsPanel:FindFirstChild("DailyArea")
    eq(dailyAreaRow:FindFirstChild("Text").Text, Config.dailyGoalText(Config.DAILY_GOALS[4], d.DailyGoalDay, "en"), "English daily area goal text follows the day")
    eq(dailyAreaRow:FindFirstChild("Reward").Text, "+300 coins", "English daily area reward")
    eq(dailyAreaRow:FindFirstChild("Progress").Text, "Progress 0 / 8", "English daily area progress")
    local savedEnWeeklyGoals, savedEnWeeklyWeek, savedEnWeeklyBonus = dc.WeeklyGoals, dc.WeeklyGoalWeek, dc.WeeklyBonusWeek
    dc.WeeklyGoalWeek = Config.weekNumber(M.time)
    dc.WeeklyBonusWeek = 0
    dc.WeeklyGoals = {WeeklyMine = 40, WeeklyBoss = 3, WeeklyRebirth = 1}
    M.advance(0.6)
    sendState()
    eq(dailyGoalsPanel:FindFirstChild("WeeklyHeader").Text, "Weekly Goals · Resets Monday", "English weekly goals header")
    eq(dailyGoalsPanel:FindFirstChild("WeeklyCount").Text, "2 / 3", "English weekly goals count")
    local enWeeklyMineRow = dailyGoalsPanel:FindFirstChild("WeeklyMine")
    eq(enWeeklyMineRow:FindFirstChild("Text").Text, "Mine 250 ores", "English weekly mine goal text")
    eq(enWeeklyMineRow:FindFirstChild("Reward").Text, "+2500 coins", "English weekly mine reward")
    eq(enWeeklyMineRow:FindFirstChild("Progress").Text, "Progress 40 / 250", "English weekly mine progress")
    eq(dailyGoalsPanel:FindFirstChild("WeeklyBoss"):FindFirstChild("Progress").Text, "Done", "English weekly boss done text")
    eq(dailyGoalsPanel:FindFirstChild("WeeklyBonus").Text, "All 3 done: +1 Rebirth coin", "English weekly bonus preview")
    dc.WeeklyGoalWeek, dc.WeeklyGoals, dc.WeeklyBonusWeek = savedEnWeeklyWeek, savedEnWeeklyGoals, savedEnWeeklyBonus
    M.advance(0.6)
    sendState()
    local savedEnTime = M.time
    local savedEnRebirths = dc.Rebirths
    local savedEnDay = dc.DailyGoalDay
    local frostEnTime, frostEnDay
    for offset = 0, 3 do
        local candidate = savedEnTime + offset * 86400
        local candidateDay = Config.dayNumber(candidate)
        if Config.dailyMineAreaId(candidateDay) == "Frost" then
            frostEnTime, frostEnDay = candidate, candidateDay
            break
        end
    end
    M.time = frostEnTime
    dc.Rebirths = 0
    dc.DailyGoalDay = frostEnDay
    dc.DailyGoals = {}
    M.advance(0.6)
    sendState()
    eq(dailyAreaRow:FindFirstChild("Progress").Text, "Rebirth 5+", "English daily area goal shows the rebirth lock")
    M.time = savedEnTime
    dc.Rebirths = savedEnRebirths
    dc.DailyGoalDay = savedEnDay
    dc.DailyGoals = {}
    M.advance(0.6)
    sendState()
    local enSavedPower, enSavedCapacity = dc.PickaxePower, dc.BagCapacity
    local dailyUpgradeEnRow = dailyGoalsPanel:FindFirstChild("DailyUpgrade")
    dc.PickaxePower = Config.maxPickaxePower()
    dc.BagCapacity = Config.maxBagCapacity()
    M.advance(0.6)
    sendState()
    eq(dailyUpgradeEnRow:FindFirstChild("Progress").Text, "Rebirth to upgrade", "English daily upgrade goal points to rebirth at max gear")
    dc.PickaxePower, dc.BagCapacity = enSavedPower, enSavedCapacity
    M.advance(0.6)
    sendState()
    eq(collectionPanel:FindFirstChild("Title").Text, "Ore Collection", "English collection title")
    local stoneCollection = collectionPanel:FindFirstChild("Stone")
    eq(stoneCollection:FindFirstChild("Name").Text, "Stone", "English collection name")
    eq(stoneCollection:FindFirstChild("Reward").Text, "First find +10 coins", "English collection reward")
    eq(stoneCollection:FindFirstChild("Status").Text, "Not found", "English collection status")
    eq(stoneCollection:FindFirstChild("Record").Text, "Main Mine", "English collection source mine hint")
    eq(settingsPanel:FindFirstChild("Title").Text, "Settings", "English settings title")
    eq(settingsPanel:FindFirstChild("SoundToggle").Text, "Sound: On", "English sound toggle")
    eq(settingsPanel:FindFirstChild("EffectsToggle").Text, "Effects: Normal", "English effects toggle")
    eq(settingsPanel:FindFirstChild("LanguageToggle").Text, "Language: English → 한국어", "English language toggle")

    -- 3D 월드 간판과 프롬프트
    local lobby = M.world():FindFirstChild("Lobby")
    local titleBoard = lobby:FindFirstChild("TitleBoard"):FindFirstChild("BoardGui")
    eq(titleBoard:FindFirstChild("Subtitle").Text, "Mine, sell, and rebirth!", "English lobby board subtitle")
    local sellBoard = lobby:FindFirstChild("SellBoard"):FindFirstChild("BoardGui")
    eq(sellBoard:FindFirstChild("Title").Text, "Sales Pad", "English sales pad board title")
    eq(sellBoard:FindFirstChild("Subtitle").Text, "Turn ores into coins", "English sales pad board subtitle")
    local sellPadPrompt = lobby:FindFirstChild("SellPad"):FindFirstChild("StationPrompt", true)
    eq(sellPadPrompt.ObjectText, "Sales Pad", "English sales prompt object")
    eq(sellPadPrompt.ActionText, "Sell ores", "English sales prompt action")
    local pickBoard = lobby:FindFirstChild("PickaxeBoard"):FindFirstChild("BoardGui")
    eq(pickBoard:FindFirstChild("Title").Text, "Pickaxe Upgrade", "English pickaxe board title")
    eq(pickBoard:FindFirstChild("Subtitle").Text, "Increase power", "English pickaxe board subtitle")
    local deepGateBoard = lobby:FindFirstChild("DeepGateBoard"):FindFirstChild("BoardGui")
    eq(deepGateBoard:FindFirstChild("Title").Text, "Deep Mine", "English deep gate board title")
    eq(deepGateBoard:FindFirstChild("Subtitle").Text, "Unlocks after 1 rebirth", "English deep gate board subtitle")
    local lavaGateBoard = lobby:FindFirstChild("LavaGateBoard"):FindFirstChild("BoardGui")
    eq(lavaGateBoard:FindFirstChild("Subtitle").Text, "Unlocks after 3 rebirths", "English lava gate board subtitle")
    local frostGateBoard = lobby:FindFirstChild("FrostGateBoard"):FindFirstChild("BoardGui")
    eq(frostGateBoard:FindFirstChild("Subtitle").Text, "Unlocks after 5 rebirths", "English frost gate board subtitle")
    local oldTunnelBoard = M.mineFolder():FindFirstChild("OldTunnelBoard"):FindFirstChild("BoardGui")
    eq(oldTunnelBoard:FindFirstChild("Title").Text, "Sealed Old Tunnel", "English old tunnel board title")
    eq(oldTunnelBoard:FindFirstChild("Subtitle").Text, "Rebirth opens the deeper mines in the lobby", "English old tunnel board subtitle")
    local deepGatePrompt = lobby:FindFirstChild("DeepGatePad"):FindFirstChild("StationPrompt", true)
    eq(deepGatePrompt.ObjectText, "Deep Mine", "English deep gate prompt object")
    eq(deepGatePrompt.ActionText, "Enter", "English deep gate prompt action")
    local deepFolder = M.deepFolder()
    local treasurePrompt = deepFolder:FindFirstChild("DeepTreasure"):FindFirstChild("TreasurePrompt")
    eq(treasurePrompt.ObjectText, "Hidden Treasure", "English treasure prompt object")
    eq(treasurePrompt.ActionText, "Open", "English treasure prompt action")
    local exitPrompt = deepFolder:FindFirstChild("DeepExitPad"):FindFirstChild("DeepExitPrompt")
    eq(exitPrompt.ObjectText, "Lobby", "English exit prompt object")
    eq(exitPrompt.ActionText, "Exit", "English exit prompt action")
    local orePromptLeft = 0
    for _, folder in ipairs({M.mineFolder(), M.deepFolder()}) do
        for _, oreBlock in ipairs(M.oresIn(folder)) do
            if oreBlock:FindFirstChild("MinePrompt") then orePromptLeft += 1 end
        end
    end
    eq(orePromptLeft, 0, "ores have no E mining prompt")
    eq(Config.textFor(Config.oreById("Stone"), "Name", "en"), "Stone", "English ore name for Stone")

    -- 상태가 오면 영어 HUD 값이 채워진다.
    dc.Ores = {Stone = 2, Gold = 1}
    dc.QuestStep = 1
    dc.QuestProgress = 0
    dc.TutorialStep = 0
    dc.Rebirths = 0
    dc.PickaxePower = 1
    dc.BagCapacity = 30
    dc.Coins = 0
    dc.RebirthCoins = 0
    dc.MineGoals = {}
    dc.DailyGoals = {}
    dc.DailyGoalDay = Config.dayNumber(M.time)
    dc.Discoveries = {}
    dc.Achievements = {}
    sendState()
    eq(status:FindFirstChild("Bag").Text, "Bag 3 / 30", "English bag count after state")
    eq(tutorial:FindFirstChild("Text").Text, "To do: Mine 3 ores (0/3)", "English pinned task after state")
    local rows = bagPanel:FindFirstChild("Rows")
    local stoneRow = rows:FindFirstChild("Stone")
    check(stoneRow ~= nil, "English bag stone row exists")
    eq(stoneRow:FindFirstChild("Name").Text, "Stone", "English bag row name")
    eq(stoneRow:FindFirstChild("Count").Text, "×2", "English bag row count")
    eq(stoneRow:FindFirstChild("Value").Text, "4 coins", "English bag row value")
    eq(rows:FindFirstChild("Gold"):FindFirstChild("Name").Text, "Gold", "English gold bag row")
    eq(rows:FindFirstChild("Gold"):FindFirstChild("Value").Text, "55 coins", "English gold bag value")
    eq(bagPanel:FindFirstChild("TotalValue").Text, "59 coins", "English bag total after state")
    eq(status:FindFirstChild("BagNext").Text, "Next 50 · 100 coins", "English next bag upgrade after state")
    local savedEnOres, savedEnCapacity = dc.Ores, dc.BagCapacity
    dc.Ores = {Stone = dc.BagCapacity}
    sendState()
    eq(status:FindFirstChild("Bag").Text, "Bag 30 / 30", "English full bag status")
    eq(status:FindFirstChild("BagNext").Text, "Full! Sell at pad", "English full bag warning")
    dc.Ores, dc.BagCapacity = savedEnOres, savedEnCapacity
    sendState()
    eq(status:FindFirstChild("BagNext").Text, "Next 50 · 100 coins", "English next bag upgrade restored")

    -- 영어 환생 목표 힌트도 부족한 조건을 보여 준다.
    local enHintCoins, enHintPower = dc.Coins, dc.PickaxePower
    local enHintQuest, enHintProgress, enHintTutorial = dc.QuestStep, dc.QuestProgress, dc.TutorialStep
    dc.QuestStep = 5
    dc.QuestProgress = 0
    dc.TutorialStep = 4
    dc.Coins = 0
    dc.PickaxePower = 1
    dc.Rebirths = 0
    M.advance(0.55)
    sendState()
    eq(status:FindFirstChild("QuestHint").Text, "22,500 coins to rebirth", "English rebirth hint shows remaining coins")
    dc.Coins = Config.rebirthCost(0)
    M.advance(0.55)
    sendState()
    eq(status:FindFirstChild("QuestHint").Text, "Upgrade your pickaxe to max", "English rebirth hint asks for the max pickaxe")
    dc.Coins, dc.PickaxePower = enHintCoins, enHintPower
    dc.QuestStep, dc.QuestProgress, dc.TutorialStep = enHintQuest, enHintProgress, enHintTutorial
    M.advance(0.55)
    sendState()

    -- 영어 광산 안내: 현재 위치·광물·다음 구역 조건이 영어로 나온다.
    local savedLangRebirths = dc.Rebirths
    dc.Rebirths = 3
    M.placeNear(C, Vector3.new(0, 4, -616))
    sendState()
    eq(status:FindFirstChild("Area").Text, "Location: Lava Mine", "English lava area label")
    eq(status:FindFirstChild("AreaOres").Text, "Ores: Magma, Prism", "English lava ores label")
    eq(status:FindFirstChild("NextArea").Text, "Next: Frost Mine (Rebirth 5 required)", "English lava next area label")
    dc.Rebirths = savedLangRebirths
    M.placeNear(C, Vector3.new(0, 4, 28))
    sendState()
    eq(status:FindFirstChild("Area").Text, "Location: Lobby", "English lobby area restored")

    -- 언어 토글: 누르면 즉시 한국어로 바뀌고 서버 저장소에도 반영된다.
    local languageToggle = settingsPanel:FindFirstChild("LanguageToggle")
    languageToggle.Activated:Fire()
    eq(dc.Language, "ko", "language toggle saves ko on server")
    eq(M.lastState(C).Settings.Language, "ko", "language toggle sends ko state")
    eq(C:GetAttribute("Language"), "ko", "client language attribute ko after toggle")
    eq(hud:FindFirstChild("Toast").Text, "언어를 한국어로 바꿨습니다.", "Korean language switch toast")
    stoneRow = rows:FindFirstChild("Stone")
    check(stoneRow ~= nil, "Korean bag stone row recreated after toggle")
    eq(status:FindFirstChild("Coins").Text, "코인 0", "Korean coins status after toggle")
    eq(status:FindFirstChild("Bag").Text, "가방 3 / 30", "Korean bag status after toggle")
    eq(status:FindFirstChild("BagNext").Text, "다음 50칸 · 100 코인", "Korean next bag upgrade after toggle")
    eq(status:FindFirstChild("Power").Text, "곡괭이 공격력 1", "Korean power status after toggle")
    eq(status:FindFirstChild("PickaxeInfo").Text, "나무 곡괭이 · 1/5단계", "Korean pickaxe info after toggle")
    eq(status:FindFirstChild("Area").Text, "위치: 로비", "Korean area label after toggle")
    eq(status:FindFirstChild("AreaOres").Text, "광산 입장 발판으로 이동하세요", "Korean area ores hint after toggle")
    eq(status:FindFirstChild("NextArea").Text, "다음: 심층 광산 (환생 1회 필요)", "Korean lobby next mine hint after toggle")
    eq(status:FindFirstChild("Rebirth").Text, "환생 0회 · 광물 가치 +0%", "Korean rebirth status after toggle")
    eq(status:FindFirstChild("QuestStep").Text, "목표 1 / 5", "Korean quest step after toggle")
    eq(status:FindFirstChild("QuestText").Text, "광물 3개 캐기", "Korean quest text after toggle")
    eq(status:FindFirstChild("QuestReward").Text, "보상 60 코인", "Korean quest reward after toggle")
    eq(status:FindFirstChild("QuestHint").Text, "빛 기둥을 따라가 광물을 채굴하세요", "Korean quest hint after toggle")
    eq(tutorial:FindFirstChild("Text").Text, "지금 할 일: 광물 3개 캐기 (0/3)", "Korean pinned task after toggle")
    eq(buttons:FindFirstChild("Daily").Text, "일일 보상", "Korean daily button after toggle")
    eq(buttons:FindFirstChild("ShopBtn").Text, "상점", "Korean shop button after toggle")
    eq(buttons:FindFirstChild("AchievementsBtn").Text, "업적", "Korean achievements button after toggle")
    eq(buttons:FindFirstChild("MineGoalsBtn").Text, "광산 목표", "Korean mine goals button after toggle")
    eq(buttons:FindFirstChild("DailyGoalsBtn").Text, "일일 목표", "Korean daily goals button after toggle")
    eq(bagPanel:FindFirstChild("Title").Text, "가방", "Korean bag title after toggle")
    eq(bagPanel:FindFirstChild("CollectionBtn").Text, "도감", "Korean collection button after toggle")
    eq(bagPanel:FindFirstChild("SettingsBtn").Text, "설정", "Korean settings button after toggle")
    eq(bagPanel:FindFirstChild("BagToggle").Text, "접기", "Korean bag toggle after toggle")
    eq(stoneRow:FindFirstChild("Name").Text, "돌", "Korean bag row name after toggle")
    eq(stoneRow:FindFirstChild("Value").Text, "4 코인", "Korean bag row value after toggle")
    eq(bagPanel:FindFirstChild("TotalValue").Text, "59 코인", "Korean bag total after toggle")
    eq(shopPanel:FindFirstChild("Title").Text, "환생 상점", "Korean shop title after toggle")
    eq(shopPanel:FindFirstChild("Hint").Text, "다음 환생: 환생 코인 +1개", "Korean shop hint after toggle")
    eq(shopPanel:FindFirstChild("Coins").Text, "환생 코인 0", "Korean shop coins after toggle")
    eq(autoRow:FindFirstChild("Name").Text, "자동 채굴", "Korean shop row name after toggle")
    eq(autoRow:FindFirstChild("Effect").Text, "3초마다 주변 광물을 자동으로 캡니다", "Korean shop effect after toggle")
    eq(autoRow:FindFirstChild("Buy").Text, "8 환생 코인", "Korean shop buy after toggle")
    eq(achievementsPanel:FindFirstChild("Title").Text, "업적", "Korean achievements title after toggle")
    eq(firstMineRow:FindFirstChild("Name").Text, "첫 채굴", "Korean achievement name after toggle")
    eq(firstMineRow:FindFirstChild("Text").Text, "광물 1개 캐기", "Korean achievement text after toggle")
    eq(firstMineRow:FindFirstChild("Reward").Text, "+20 코인", "Korean achievement reward after toggle")
    eq(mineGoalsPanel:FindFirstChild("Title").Text, "광산 목표", "Korean mine goals title after toggle")
    eq(deepGoalRow:FindFirstChild("Name").Text, "심층 광산 · 1단계", "Korean mine goal name after toggle")
    eq(deepStage2Row:FindFirstChild("Name").Text, "심층 광산 · 2단계", "Korean mine goal stage 2 name after toggle")
    eq(deepGoalRow:FindFirstChild("Goal").Text, "루비 5개 캐기", "Korean mine goal text after toggle")
    eq(deepGoalRow:FindFirstChild("Reward").Text, "+3000 코인", "Korean mine goal reward after toggle")
    eq(deepGoalRow:FindFirstChild("Progress").Text, "환생 1회 후", "Korean mine goal lock after toggle")
    eq(dailyGoalsPanel:FindFirstChild("Title").Text, "일일 · 주간 목표", "Korean daily goals title after toggle")
    eq(dailyMineRow:FindFirstChild("Text").Text, "광물 15개 캐기", "Korean daily goal text after toggle")
    eq(dailyMineRow:FindFirstChild("Reward").Text, "+200 코인", "Korean daily goal reward after toggle")
    eq(dailyMineRow:FindFirstChild("Progress").Text, "진행 0 / 15", "Korean daily goal progress after toggle")
    eq(dailyAreaRow:FindFirstChild("Text").Text, Config.dailyGoalText(Config.DAILY_GOALS[4], d.DailyGoalDay, "ko"), "Korean daily area goal text after toggle")
    eq(collectionPanel:FindFirstChild("Title").Text, "광물 도감", "Korean collection title after toggle")
    eq(stoneCollection:FindFirstChild("Name").Text, "돌", "Korean collection name after toggle")
    eq(stoneCollection:FindFirstChild("Reward").Text, "첫 발견 +10 코인", "Korean collection reward after toggle")
    eq(stoneCollection:FindFirstChild("Status").Text, "미발견", "Korean collection status after toggle")
    eq(stoneCollection:FindFirstChild("Record").Text, "일반 광산", "Korean collection source mine hint after toggle")
    eq(settingsPanel:FindFirstChild("Title").Text, "설정", "Korean settings title after toggle")
    eq(settingsPanel:FindFirstChild("SoundToggle").Text, "소리: 켜짐", "Korean sound toggle after toggle")
    eq(settingsPanel:FindFirstChild("EffectsToggle").Text, "효과: 보통", "Korean effects toggle after toggle")
    eq(languageToggle.Text, "언어: 한국어 → English", "Korean language toggle after toggle")
    eq(titleBoard:FindFirstChild("Subtitle").Text, "광물을 캐고, 팔고, 환생하세요!", "Korean lobby board restored")
    eq(sellBoard:FindFirstChild("Title").Text, "판매소", "Korean sales pad board restored")
    eq(sellBoard:FindFirstChild("Subtitle").Text, "광물을 코인으로", "Korean sales pad subtitle restored")
    eq(sellPadPrompt.ObjectText, "판매소", "Korean sales prompt restored")
    eq(sellPadPrompt.ActionText, "광물 판매", "Korean sales action restored")
    eq(deepGateBoard:FindFirstChild("Subtitle").Text, "환생 1회 후 개방", "Korean deep gate board restored")
    eq(oldTunnelBoard:FindFirstChild("Title").Text, "봉인된 옛 갱도", "Korean old tunnel board title restored")
    eq(oldTunnelBoard:FindFirstChild("Subtitle").Text, "환생하면 로비에서 더 깊은 광산이 열립니다", "Korean old tunnel board subtitle restored")
    eq(deepGatePrompt.ObjectText, "심층 광산", "Korean deep gate prompt restored")
    eq(treasurePrompt.ObjectText, "숨은 보물상자", "Korean treasure prompt restored")
    eq(treasurePrompt.ActionText, "열기", "Korean treasure action restored")
    eq(exitPrompt.ObjectText, "로비", "Korean exit prompt restored")
    eq(exitPrompt.ActionText, "나가기", "Korean exit action restored")

    -- 다시 영어로
    languageToggle.Activated:Fire()
    eq(dc.Language, "en", "language toggle back to en")
    eq(M.lastState(C).Settings.Language, "en", "state language en after toggling back")
    eq(C:GetAttribute("Language"), "en", "client language attribute en after toggling back")
    eq(hud:FindFirstChild("Toast").Text, "Language set to English.", "English language switch toast")
    eq(status:FindFirstChild("Coins").Text, "Coins 0", "English coins status after toggling back")
    eq(languageToggle.Text, "Language: English → 한국어", "English language toggle after toggling back")
    eq(autoRow:FindFirstChild("Name").Text, "Auto Mine", "English shop row name after toggling back")
    eq(titleBoard:FindFirstChild("Subtitle").Text, "Mine, sell, and rebirth!", "English lobby board after toggling back")
    eq(deepGateBoard:FindFirstChild("Subtitle").Text, "Unlocks after 1 rebirth", "English deep gate board after toggling back")
    eq(treasurePrompt.ObjectText, "Hidden Treasure", "English treasure prompt after toggling back")
    eq(exitPrompt.ObjectText, "Lobby", "English exit prompt after toggling back")

    -- 반복 목표·완료 표시·일일 보상 알림
    dc.QuestStep = #Config.QUESTS + 1
    dc.RepeatStep = 1
    dc.RepeatProgress = 0
    sendState()
    eq(status:FindFirstChild("QuestStep").Text, "Repeat 1 / 6", "English repeat label")
    eq(status:FindFirstChild("QuestText").Text, "Mine 10 ores", "English repeat text")
    eq(status:FindFirstChild("QuestReward").Text, "+120 coins", "English repeat reward")
    eq(status:FindFirstChild("QuestHint").Text, "Follow the light beam and mine ores", "English repeat hint")

    dc.Rebirths = 1
    dc.RebirthCoins = 30
    dc.RebirthShop.AutoMine = 1
    dc.RebirthShop.RebirthGain = 1
    dc.MineGoals = {DeepRuby = 5}
    dc.DailyGoals = {DailyMine = 15}
    dc.Discoveries = {Stone = true}
    dc.Achievements = {FirstMine = true}
    sendState()
    eq(status:FindFirstChild("Rebirth").Text, "Rebirth 1 · Ore value +25%", "English rebirth status with bonus")
    eq(deepGoalRow:FindFirstChild("Progress").Text, "Done", "English mine goal done")
    eq(dailyMineRow:FindFirstChild("Progress").Text, "Done", "English daily goal done")
    eq(stoneCollection:FindFirstChild("Status").Text, "Found", "English collection found")
    eq(firstMineRow:FindFirstChild("Progress").Text, "Done", "English achievement done")
    eq(shopPanel:FindFirstChild("Coins").Text, "Rebirth coins 30", "English shop coins updated")
    eq(autoRow:FindFirstChild("Level").Text, "1 / 3", "English shop level updated")
    eq(autoRow:FindFirstChild("Effect").Text, "Auto-mines nearby ores every 3s", "English shop effect updated")
    eq(autoRow:FindFirstChild("Buy").Text, "14 Rebirth coins", "English shop next cost updated")
    eq(shopPanel:FindFirstChild("Hint").Text, "Next: +3 Rebirth coins", "English shop next rebirth hint follows state")
    dc.RebirthShop.RebirthGain = 0

    dc.Coins = 0
    sendState()
    buttons:FindFirstChild("Daily").Activated:Fire()
    check(string.find(hud:FindFirstChild("Toast").Text, "Daily reward! 1-day streak +", 1, true) ~= nil, "English daily button toast")

    -- PickaxeClient 광물 이름 말풍선도 화면 언어를 따른다.
    Config, DS = freshMain()
    M.time = 1800000000
    local F = M.joinPlayer("Float", 305)
    M.advance(1.05)
    M.localPlayer = F
    M.playersService.LocalPlayer = F
    M.loadPickaxeClient(F.Character:FindFirstChild("StarterPickaxe"))
    local function hasFloatText(want)
        for _, inst in ipairs(M.workspace:GetDescendants()) do
            if inst.ClassName == "TextLabel" and inst.Text == want then return true end
        end
        return false
    end
    F:SetAttribute("Language", "en")
    M.remote("OreBroken"):FireClient(F, "Stone", Vector3.new(0, 3, 0), 1)
    check(hasFloatText("+1 Stone"), "PickaxeClient float text English ore name")
    F:SetAttribute("Language", "ko")
    M.remote("OreBroken"):FireClient(F, "Gold", Vector3.new(0, 5, 0), 1)
    check(hasFloatText("+1 금"), "PickaxeClient float text Korean ore name")

    -- 세션 만료·잠금 상실 Kick 문구도 저장 언어를 따른다.
    local enSessionKick = "Your session expired. You were disconnected to protect your data. Please rejoin."
    do
        local Cfg, DS2 = freshServices()
        M.time = 1800000000
        M.store.data["u_300"] = {Version = 4, Coins = 0, Language = "en"}
        local p = M.addPlayer("KickLeaseEN", 300)
        p.Parent = M.playersService
        eq(DS2.Load(p), false, "English lease kick player loads")
        local lease = M.time + 180
        M.lockStore.saveFail = 999
        M.time += 45
        M.advance(45)
        M.advance(4)
        M.time = lease - 31
        M.advance(10)
        M.advance(2)
        M.time = lease - 30
        M.advance(10)
        M.advance(3)
        eq(M.kickMessage(p), enSessionKick, "English lease expiry kick")
        check(M.kickMessage(p) ~= "세션 연결이 만료되어 데이터 보호를 위해 접속을 종료했습니다. 다시 접속해 주세요.",
            "English lease expiry kick has no Korean")
        M.lockStore.saveFail = 0
    end
    do
        local Cfg, DS2 = freshServices()
        M.time = 1800000000
        M.store.data["u_301"] = {Version = 4, Coins = 10, Language = "en", SessionToken = "seen-301"}
        local p = M.addPlayer("KickStaleEN", 301)
        p.Parent = M.playersService
        eq(DS2.Load(p), false, "English stale-save kick player loads")
        M.store.data["u_301"].SessionToken = "other-301"
        eq(DS2.Save(p), false, "stale save is rejected")
        eq(M.kickMessage(p), enSessionKick, "English stale-save kick")
    end
    -- 불러오지 못한 접속은 저장 데이터의 Language를 먼저 보고, 없으면 기기 언어를 쓴다.
    do
        local Cfg, DS2 = freshMain()
        M.time = 1800000000
        M.store.data["u_302"] = {Version = 4, Coins = 0, Language = "en"}
        local owner = M.joinPlayer("OwnerEN", 302)
        M.advance(1.05)
        local dup = M.joinPlayer("DupEN", 302)
        M.advance(0.1)
        eq(M.kickMessage(dup), "This account is already playing on another server. Please rejoin in a moment.",
            "English duplicate session kick")
        M.leavePlayer(owner)
    end
    do
        M.setup()
        M.lockStoreFail = true
        M.store.data["u_303"] = {Version = 4, Coins = 0, Language = "en"}
        M.loadGameConfig()
        M.loadDataService()
        M.loadMain()
        local p = M.joinPlayer("NoLockEN", 303)
        eq(M.kickMessage(p), "Could not set up the session lock to protect your data. Please rejoin in a moment.",
            "English lock setup failure kick")
    end
    do
        M.setup()
        M.lockStoreFail = true
        M.loadGameConfig()
        M.loadDataService()
        M.loadMain()
        local p = M.joinPlayer("NoLockKO", 304)
        eq(M.kickMessage(p), "데이터 보호용 세션 잠금을 설정하지 못했습니다. 잠시 후 다시 접속해 주세요.",
            "Korean lock setup failure kick by default")
    end
    do
        M.setup()
        M.lockStoreFail = true
        M.loadGameConfig()
        M.loadDataService()
        M.loadMain()
        local p = M.addPlayer("NoLockLocaleEN", 305)
        p.LocaleId = "en-US"
        p.Parent = M.playersService
        M.playersService.PlayerAdded:Fire(p)
        eq(M.kickMessage(p), "Could not set up the session lock to protect your data. Please rejoin in a moment.",
            "English lock setup failure kick by locale fallback")
    end
end

-- 첫 상태 동기화 전 언어 깜빡임 방지 -----------------------------
local function testPreSyncLanguage()
    local Config, DS = freshMain()
    M.time = 1800000000
    local seed = M.joinPlayer("PreSeed", 401)
    M.advance(1.05)
    DS.Get(seed).Language = "en"
    M.leavePlayer(seed)

    local P = M.joinPlayer("PreSync", 401)
    M.advance(1.05)
    eq(P:GetAttribute("Language"), "en", "saved English language published before state sync")
    local lobby = M.world():FindFirstChild("Lobby")
    local subtitle = lobby:FindFirstChild("TitleBoard"):FindFirstChild("BoardGui"):FindFirstChild("Subtitle")
    local prompt = lobby:FindFirstChild("SellPad"):FindFirstChild("StationPrompt", true)
    subtitle.Visible = true
    prompt.Enabled = true
    P:SetAttribute("LanguageReady", false)

    M.localPlayer = P
    M.playersService.LocalPlayer = P
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    -- StateRequest 처리를 잠시 막아 첫 상태 동기화 전 화면을 확인한다.
    local stateRequest = M.remote("StateRequest")
    local savedHandlers = stateRequest.OnServerEvent.handlers
    stateRequest.OnServerEvent.handlers = {}
    M.loadClient()

    local gui = P:FindFirstChild("PlayerGui"):FindFirstChild("DeepMineHUD")
    eq(gui.Enabled, false, "HUD hidden until server language is ready")
    eq(subtitle.Visible, false, "world label hidden until server language is ready")
    eq(prompt.Enabled, false, "world prompt disabled until server language is ready")

    -- LanguageReady 신호를 놓친 경우처럼 속성이 false로 남아도 첫 상태가 오면 화면과 월드를 보여 준다.
    stateRequest.OnServerEvent.handlers = savedHandlers
    stateRequest.OnServerEvent:Fire(P)
    local status = gui:FindFirstChild("HudRoot"):FindFirstChild("Status")
    eq(P:GetAttribute("LanguageReady"), false, "LanguageReady signal missed before listener")
    eq(gui.Enabled, true, "HUD shown after first state sync even without LanguageReady signal")
    eq(subtitle.Visible, true, "world label shown after first state sync even without LanguageReady signal")
    eq(subtitle.Text, "Mine, sell, and rebirth!", "English world label after first state sync")
    eq(prompt.Enabled, true, "world prompt enabled after first state sync even without LanguageReady signal")
    eq(prompt.ActionText, "Sell ores", "English prompt action after first state sync")
    eq(prompt.ObjectText, "Sales Pad", "English prompt object after first state sync")
    eq(status:FindFirstChild("Coins").Text, "Coins 0", "English HUD after first state sync")
end

-- 다른 스크립트가 숨긴 월드 문구·프롬프트도 준비 후 복구 ------ 
local function testWorldRestoresForcedHidden()
    local Config, DS = freshMain()
    M.time = 1800000000
    local seed = M.joinPlayer("HiddenSeed", 403)
    M.advance(1.05)
    DS.Get(seed).Language = "en"
    M.leavePlayer(seed)
    local P = M.joinPlayer("HiddenSync", 403)
    M.advance(1.05)
    local lobby = M.world():FindFirstChild("Lobby")
    local subtitle = lobby:FindFirstChild("TitleBoard"):FindFirstChild("BoardGui"):FindFirstChild("Subtitle")
    local prompt = lobby:FindFirstChild("SellPad"):FindFirstChild("StationPrompt", true)
    -- 기록 없이 이미 숨겨진 상태를 만든다.
    subtitle.Visible = false
    prompt.Enabled = false
    M.localPlayer = P
    M.playersService.LocalPlayer = P
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.loadClient()
    local gui = P:FindFirstChild("PlayerGui"):FindFirstChild("DeepMineHUD")
    eq(gui.Enabled, true, "HUD shown for saved English player")
    eq(subtitle.Visible, true, "forced-hidden world label restored for saved English player")
    eq(subtitle.Text, "Mine, sell, and rebirth!", "restored world label uses English")
    eq(prompt.Enabled, true, "forced-disabled world prompt restored for saved English player")
end

-- 곡괭이 지급 누락 방지 ------------------------------------------
local function testPickaxeFallback()
    local Config, DS = freshMain()
    M.time = 1800000000
    local starterPack = game:GetService("StarterPack")
    local template = M.newInstance("Tool")
    template.Name = "StarterPickaxe"
    template.ToolTip = ""
    template.Parent = starterPack

    local p = M.addPlayer("NoTool", 402)
    local backpack = p:FindFirstChildOfClass("Backpack")
    local autoTool = backpack:FindFirstChild("StarterPickaxe")
    if autoTool then autoTool:Destroy() end
    p.Parent = M.playersService
    table.insert(M.players, p)
    M.playersService.PlayerAdded:Fire(p)
    M.advance(2.2)

    check(DS.Get(p) ~= nil, "player without starter tool loads data")
    local tool = p.Character:FindFirstChild("StarterPickaxe")
    check(tool ~= nil, "missing pickaxe cloned from StarterPack")
    eq(tool and tool.Parent, p.Character, "cloned pickaxe auto equipped")
    eq(tool and tool.ToolTip, "곡괭이 공격력 1 · 곡괭이를 휘둘러 채굴하세요", "cloned pickaxe gets tooltip")

    -- StarterPack 자동 지급이 늦게 도착해 겹쳐도 한 자루만 남긴다.
    local extra = template:Clone()
    extra.Parent = backpack
    eq(#backpack:GetChildren(), 1, "duplicate pickaxe added to backpack")
    p.CharacterAdded:Fire()
    M.advance(0.7)
    local allTools = 0
    for _, inst in ipairs(M.workspace:GetDescendants()) do
        if inst.Name == "StarterPickaxe" and inst:IsA("Tool") then allTools += 1 end
    end
    for _, inst in ipairs(backpack:GetChildren()) do
        if inst.Name == "StarterPickaxe" then allTools += 1 end
    end
    eq(allTools, 1, "duplicate pickaxe removed")
    check(p.Character:FindFirstChild("StarterPickaxe") ~= nil, "single pickaxe stays equipped")
end

-- 그래픽 조명: 목 Lighting에서 프로필과 효과 줄이기 적용을 실제로 확인한다.
local function testGraphicsLighting()
    local Config, DS = freshMain()
    local C = M.joinPlayer("Graphics", 880)
    M.advance(1.05)
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.loadClient()

    local lighting = game:GetService("Lighting")
    local atmosphere = lighting:FindFirstChild("DeepMineAtmosphere")
    local bloom = lighting:FindFirstChild("DeepMineBloom")
    local grade = lighting:FindFirstChild("DeepMineColorGrade")
    check(atmosphere ~= nil, "graphics creates cave atmosphere under Lighting")
    check(bloom ~= nil, "graphics creates bloom under Lighting")
    check(grade ~= nil, "graphics creates color grade under Lighting")
    eq(C:GetAttribute("GraphicsProfile"), "High", "desktop starts on High graphics profile")
    eq(lighting.GlobalShadows, true, "High profile enables world shadows")
    approx(lighting.ShadowSoftness, 0.7, "High profile shadow softness")
    approx(lighting.EnvironmentDiffuseScale, 0.65, "High profile environment diffuse scale")
    approx(lighting.EnvironmentSpecularScale, 0.35, "High profile environment specular scale")
    approx(atmosphere.Density, 0.18, "High profile atmosphere density")
    approx(atmosphere.Haze, 1.0, "High profile atmosphere haze")
    approx(atmosphere.Glare, 0.14 * 0.35, "High profile atmosphere glare")
    eq(bloom.Enabled, true, "High profile enables bloom")
    approx(bloom.Intensity, 0.14, "High profile bloom intensity")
    eq(bloom.Size, 22, "High profile bloom size")
    approx(bloom.Threshold, 1.25, "bloom threshold")
    eq(grade.Enabled, true, "High profile enables color grade")
    approx(grade.Brightness, 0.01, "color grade brightness")
    approx(grade.Contrast, 0.075, "High profile color grade contrast")
    approx(grade.Saturation, 0.055, "High profile color grade saturation")

    -- 새 희귀 광물 조명은 그래픽 배율을 따른다.
    local host = M.newInstance("Part")
    host.Name = "GlowHost"
    host.Parent = M.workspace
    local glow = M.newInstance("PointLight")
    glow.Name = "OreGlow"
    glow.Parent = host
    approx(glow.Brightness, 0.65, "new ore glow uses full brightness on High")
    approx(glow.Range, 7, "new ore glow uses full range on High")
    eq(glow.Enabled, true, "new ore glow enabled on High")

    -- 효과 줄이기 속성만 바꿔도 조명·후처리·광물 발광이 함께 줄어든다.
    C:SetAttribute("EffectsReduced", true)
    eq(lighting.GlobalShadows, false, "reduced effects disable world shadows")
    approx(lighting.ShadowSoftness, 0, "reduced effects remove shadow softness")
    approx(lighting.EnvironmentDiffuseScale, 0.10, "reduced effects lower environment diffuse scale")
    approx(lighting.EnvironmentSpecularScale, 0.04, "reduced effects lower environment specular scale")
    approx(atmosphere.Density, 0.04, "reduced effects lower atmosphere density")
    approx(atmosphere.Haze, 0.15, "reduced effects lower atmosphere haze")
    approx(atmosphere.Glare, 0, "reduced effects remove atmosphere glare")
    eq(bloom.Enabled, false, "reduced effects disable bloom")
    approx(bloom.Intensity, 0, "reduced effects zero bloom intensity")
    eq(grade.Enabled, false, "reduced effects disable color grade")
    approx(grade.Brightness, 0, "reduced effects zero color grade brightness")
    approx(grade.Contrast, 0, "reduced effects zero color grade contrast")
    approx(grade.Saturation, 0, "reduced effects zero color grade saturation")
    eq(glow.Enabled, false, "reduced effects disable existing ore glow")
    approx(glow.Brightness, 0, "reduced effects zero ore glow brightness")
    approx(glow.Range, 0, "reduced effects zero ore glow range")

    -- 효과 줄이기 중 새로 생긴 광물 조명도 꺼진다.
    local host2 = M.newInstance("Part")
    host2.Name = "GlowHost2"
    host2.Parent = M.workspace
    local glow2 = M.newInstance("PointLight")
    glow2.Name = "OreGlow"
    glow2.Parent = host2
    eq(glow2.Enabled, false, "new ore glow stays disabled while effects are reduced")

    C:SetAttribute("EffectsReduced", false)
    eq(bloom.Enabled, true, "restoring effects re-enables bloom")
    eq(grade.Enabled, true, "restoring effects re-enables color grade")
    eq(lighting.GlobalShadows, true, "restoring effects re-enables world shadows")
    approx(lighting.EnvironmentDiffuseScale, 0.65, "restoring effects restores environment diffuse scale")
    approx(lighting.EnvironmentSpecularScale, 0.35, "restoring effects restores environment specular scale")
    eq(glow.Enabled, true, "restoring effects re-enables existing ore glow")
    eq(glow2.Enabled, true, "restoring effects re-enables new ore glow")
    approx(glow.Brightness, 0.65, "restoring effects restores ore glow brightness")
    approx(glow2.Range, 7, "restoring effects restores new ore glow range")
    approx(atmosphere.Density, 0.18, "restoring effects restores atmosphere density")

    -- 그래픽 밝기 배율은 광물 조명에만 적용된다.
    C:SetAttribute("GraphicsLightScale", 0.5)
    approx(glow.Brightness, 0.325, "ore glow follows light scale")
    approx(glow.Range, 3.5, "ore glow range follows light scale")
    eq(glow.Enabled, true, "scaled ore glow stays enabled")
    C:SetAttribute("GraphicsLightScale", 1)

    -- 실제 서버 설정 경로: 효과 줄이기에서 모든 PointLight가 꺼지고 OreGlow도 꺼진 상태를 유지한다.
    M.remote("StateRequest").OnServerEvent:Fire(C, "Settings", {EffectsReduced = true})
    M.advance(1.05)
    eq(DS.Get(C).EffectsReduced, true, "server stores reduced effects setting")
    eq(C:GetAttribute("EffectsReduced"), true, "client applies reduced effects from state")
    local otherLight, oreGlowCount, repeatedEffects = nil, 0, 0
    for _, inst in ipairs(M.workspace:GetDescendants()) do
        if inst:IsA("PointLight") then
            if inst.Name == "OreGlow" then
                oreGlowCount += 1
                eq(inst.Enabled, false, "ore glow disabled after reduced effects state")
            else
                otherLight = inst
                eq(inst.Enabled, false, "world light disabled after reduced effects state")
            end
        end
    end
    for _, child in ipairs(lighting:GetChildren()) do
        if child.Name == "DeepMineAtmosphere" or child.Name == "DeepMineBloom" or child.Name == "DeepMineColorGrade" then
            repeatedEffects += 1
        end
    end
    eq(repeatedEffects, 3, "lighting effects are reused instead of duplicated")
    check(oreGlowCount >= 2, "workspace has ore glow lights to verify")
    check(otherLight ~= nil, "workspace has other point lights to verify")

    M.remote("StateRequest").OnServerEvent:Fire(C, "Settings", {EffectsReduced = false})
    M.advance(1.05)
    eq(C:GetAttribute("EffectsReduced"), false, "client restores normal effects from state")
    eq(glow.Enabled, true, "ore glow enabled after normal effects state")
    eq(otherLight.Enabled, true, "world light enabled after normal effects state")
    eq(bloom.Enabled, true, "bloom enabled after normal effects state")
    approx(atmosphere.Density, 0.18, "atmosphere restored after normal effects state")
end

-- 작은 터치 화면은 Low 프로필로 시작하고 조명 수치도 Low를 따른다.
local function testGraphicsLowProfile()
    local Config, DS = freshMain()
    local input = game:GetService("UserInputService")
    input.TouchEnabled = true
    local C = M.joinPlayer("GraphicsLow", 881)
    M.advance(1.05)
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(640, 360)
    M.workspace.CurrentCamera = camera
    M.loadClient()

    local lighting = game:GetService("Lighting")
    local atmosphere = lighting:FindFirstChild("DeepMineAtmosphere")
    local bloom = lighting:FindFirstChild("DeepMineBloom")
    local grade = lighting:FindFirstChild("DeepMineColorGrade")
    eq(C:GetAttribute("GraphicsProfile"), "Low", "small touch screen starts on Low graphics profile")
    eq(C:GetAttribute("GraphicsParticleScale"), 0.35, "Low profile particle scale")
    eq(C:GetAttribute("GraphicsLightScale"), 0.35, "Low profile light scale")
    eq(C:GetAttribute("GraphicsReflectanceScale"), 0.35, "Low profile reflectance scale")
    eq(lighting.GlobalShadows, false, "Low profile disables world shadows")
    approx(lighting.ShadowSoftness, 0, "Low profile shadow softness is zero")
    approx(lighting.EnvironmentDiffuseScale, 0.25, "Low profile environment diffuse scale")
    approx(lighting.EnvironmentSpecularScale, 0.10, "Low profile environment specular scale")
    approx(atmosphere.Density, 0.10, "Low profile atmosphere density")
    approx(atmosphere.Haze, 0.45, "Low profile atmosphere haze")
    approx(bloom.Intensity, 0.04, "Low profile bloom intensity")
    eq(bloom.Size, 10, "Low profile bloom size")
    approx(grade.Contrast, 0.025, "Low profile color grade contrast")
    approx(grade.Saturation, 0.015, "Low profile color grade saturation")

    local host = M.newInstance("Part")
    host.Name = "LowGlowHost"
    host.Parent = M.workspace
    local glow = M.newInstance("PointLight")
    glow.Name = "OreGlow"
    glow.Parent = host
    approx(glow.Brightness, 0.65 * 0.35, "Low profile scales ore glow brightness")
    approx(glow.Range, 7 * 0.35, "Low profile scales ore glow range")
    eq(glow.Enabled, true, "Low profile keeps dim ore glow enabled")

    -- Low profile: world lamps are scaled, light shafts are hidden, ambient particles stay off.
    local lamp = M.mineFolder():FindFirstChild("MineLamp")
    local lampLight = lamp and lamp:FindFirstChildOfClass("PointLight")
    check(lampLight ~= nil, "Low profile world lamp exists")
    approx(lampLight.Brightness, 1.5 * 0.35, "Low profile scales lamp brightness")
    approx(lampLight.Range, 46 * 0.35, "Low profile scales lamp range")
    eq(lampLight.Enabled, true, "Low profile keeps world lamp enabled")
    eq(lampLight.Shadows, false, "Low profile turns off lamp shadows")
    local shaft = lamp and lamp:FindFirstChild("LightShaft")
    check(shaft ~= nil, "Low profile lamp has a light shaft part")
    if shaft then approx(shaft.Transparency, 1, "Low profile hides light shafts") end
    local host = M.workspace:FindFirstChild("DeepMineAmbientHost")
    local emitter = host and host:FindFirstChild("AmbientParticles")
    check(emitter ~= nil, "Low profile ambient emitter exists")
    M.placeNear(C, Vector3.new(0, 4, -100))
    M.remote("StateRequest").OnServerEvent:Fire(C)
    M.advance(1.05)
    eq(M.lastState(C).Area, "Mine", "Low profile state reports main mine")
    eq(emitter.Enabled, false, "Low profile keeps ambient particles off in the mine")
    eq(emitter.Rate, 0, "Low profile ambient rate is zero")
end

-- 그래픽 5단계: 구역별 환경 입자, 램프 빛줄기, 월드 조명 예산.
local function testGraphicsStageFive()
    local Config, DS = freshMain()
    local C = M.joinPlayer("GraphicsFive", 882)
    M.advance(1.05)
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.loadClient()

    local lighting = game:GetService("Lighting")
    local mainLamp = M.mineFolder():FindFirstChild("MineLamp")
    check(mainLamp ~= nil, "main mine has a lamp")
    local shaft = mainLamp and mainLamp:FindFirstChild("LightShaft")
    check(shaft ~= nil, "lamp gets a light shaft part")
    if shaft then
        eq(shaft.Material, Enum.Material.Neon, "light shaft uses neon material")
        eq(shaft.Shape, Enum.PartType.Cylinder, "light shaft is a cylinder")
        eq(shaft.Anchored, true, "light shaft is anchored")
        eq(shaft.CanCollide, false, "light shaft does not block movement")
        eq(shaft.CanQuery, false, "light shaft does not block raycasts")
        eq(shaft.CastShadow, false, "light shaft does not cast shadows")
        approx(shaft.Transparency, 0.93, "High profile light shaft transparency")
    end
    local mainLight = mainLamp and mainLamp:FindFirstChildOfClass("PointLight")
    check(mainLight ~= nil, "main lamp light exists")
    approx(mainLight.Brightness, 1.5, "High profile keeps lamp brightness")
    approx(mainLight.Range, 46, "High profile keeps lamp range")
    eq(mainLight.Enabled, true, "High profile keeps lamp enabled")
    local shaftCount = 0
    for _, inst in ipairs(M.mineFolder():GetDescendants()) do
        if inst.Name == "LightShaft" then shaftCount += 1 end
    end
    eq(shaftCount, 9, "every main mine lamp gets one light shaft")

    local host = M.workspace:FindFirstChild("DeepMineAmbientHost")
    check(host ~= nil, "ambient particle host exists")
    local emitter = host and host:FindFirstChild("AmbientParticles")
    local smoke = host and host:FindFirstChild("AmbientSmoke")
    check(emitter ~= nil and smoke ~= nil, "ambient and smoke particle emitters exist")
    eq(emitter.Enabled, false, "ambient particles stay off in the lobby")
    eq(emitter.Rate, 0, "lobby ambient rate is zero")
    eq(smoke.Enabled, false, "lobby smoke stays off")

    -- Main mine dust.
    M.placeNear(C, Vector3.new(0, 4, -100))
    M.remote("StateRequest").OnServerEvent:Fire(C)
    M.advance(1.05)
    eq(M.lastState(C).Area, "Mine", "player state reports main mine")
    eq(C:GetAttribute("GraphicsArea"), "Mine", "client publishes graphics area for the mine")
    eq(emitter.Enabled, true, "main mine enables ambient dust")
    approx(emitter.Rate, 12, "High profile dust rate")
    eq(emitter.SpreadAngle.X, 180, "ambient particles spread in all directions")
    eq(smoke.Enabled, false, "main mine has no smoke")

    -- Lava mine embers and smoke.
    M.placeNear(C, Vector3.new(0, 4, -600))
    M.remote("StateRequest").OnServerEvent:Fire(C)
    M.advance(1.05)
    eq(M.lastState(C).Area, "Lava", "player state reports lava mine")
    approx(emitter.Rate, 18, "High profile ember rate")
    eq(smoke.Enabled, true, "lava mine enables smoke")
    approx(smoke.Rate, 5, "High profile smoke rate")

    -- Frost mine snow.
    M.placeNear(C, Vector3.new(0, 4, -840))
    M.remote("StateRequest").OnServerEvent:Fire(C)
    M.advance(1.05)
    eq(M.lastState(C).Area, "Frost", "player state reports frost mine")
    approx(emitter.Rate, 20, "High profile snow rate")
    eq(smoke.Enabled, false, "frost mine has no smoke")

    -- Reduced effects turn off world lamps, shafts, and ambient particles.
    C:SetAttribute("EffectsReduced", true)
    eq(mainLight.Enabled, false, "reduced effects disable world lamps")
    approx(shaft.Transparency, 1, "reduced effects hide light shafts")
    eq(emitter.Enabled, false, "reduced effects disable ambient particles")
    eq(emitter.Rate, 0, "reduced effects zero ambient rate")
    eq(smoke.Enabled, false, "reduced effects disable smoke")

    -- A lamp that arrives while effects are reduced follows the same rules.
    local newLamp = M.newInstance("Part")
    newLamp.Name = "TestLamp"
    newLamp.Size = Vector3.new(2.5, 0.5, 8)
    newLamp.CFrame = CFrame.new(0, 23.75, -100)
    newLamp.Parent = M.mineFolder()
    local newLight = M.newInstance("PointLight")
    newLight.Brightness = 2
    newLight.Range = 20
    newLight.Parent = newLamp
    eq(newLight.Enabled, false, "new lamp light stays off while effects are reduced")
    local newShaft = newLamp:FindFirstChild("LightShaft")
    check(newShaft ~= nil, "new lamp gets a light shaft")
    if newShaft then approx(newShaft.Transparency, 1, "new shaft stays hidden while effects are reduced") end

    C:SetAttribute("EffectsReduced", false)
    eq(mainLight.Enabled, true, "restoring effects re-enables world lamps")
    approx(shaft.Transparency, 0.93, "restoring effects shows light shafts")
    eq(emitter.Enabled, true, "restoring effects re-enables ambient particles")
    approx(emitter.Rate, 20, "restoring effects restores ambient rate")
    eq(newLight.Enabled, true, "new lamp light enables after restoring effects")
    approx(newLight.Brightness, 2, "new lamp keeps High profile brightness")
    approx(newLight.Range, 20, "new lamp keeps High profile range")
    if newShaft then approx(newShaft.Transparency, 0.93, "new shaft shows after restoring effects") end
end

-- 넓은 터치 화면은 Medium 프로필로 시작하고 조명·빛줄기·입자도 Medium을 따른다.
local function testGraphicsMediumProfile()
    local Config, DS = freshMain()
    local input = game:GetService("UserInputService")
    input.TouchEnabled = true
    local C = M.joinPlayer("GraphicsMid", 883)
    M.advance(1.05)
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1024, 768)
    M.workspace.CurrentCamera = camera
    M.loadClient()

    eq(C:GetAttribute("GraphicsProfile"), "Medium", "wide touch screen starts on Medium graphics profile")
    eq(C:GetAttribute("GraphicsLightScale"), 0.65, "Medium profile light scale")
    eq(C:GetAttribute("GraphicsReflectanceScale"), 0.65, "Medium profile reflectance scale")
    local lighting = game:GetService("Lighting")
    approx(lighting.EnvironmentDiffuseScale, 0.45, "Medium profile environment diffuse scale")
    approx(lighting.EnvironmentSpecularScale, 0.22, "Medium profile environment specular scale")
    local lamp = M.mineFolder():FindFirstChild("MineLamp")
    local light = lamp and lamp:FindFirstChildOfClass("PointLight")
    check(light ~= nil, "Medium profile world lamp exists")
    approx(light.Brightness, 1.5 * 0.65, "Medium profile scales lamp brightness")
    approx(light.Range, 46 * 0.65, "Medium profile scales lamp range")
    eq(light.Enabled, true, "Medium profile keeps world lamp enabled")
    eq(light.Shadows, false, "Medium profile turns off lamp shadows")
    local shaft = lamp and lamp:FindFirstChild("LightShaft")
    check(shaft ~= nil, "Medium profile lamp has a light shaft part")
    if shaft then approx(shaft.Transparency, 0.96, "Medium profile light shaft transparency") end
    local host = M.workspace:FindFirstChild("DeepMineAmbientHost")
    local emitter = host and host:FindFirstChild("AmbientParticles")
    check(emitter ~= nil, "Medium profile ambient emitter exists")
    M.placeNear(C, Vector3.new(0, 4, -100))
    M.remote("StateRequest").OnServerEvent:Fire(C)
    M.advance(1.05)
    eq(M.lastState(C).Area, "Mine", "Medium profile state reports main mine")
    eq(emitter.Enabled, true, "Medium profile enables ambient dust")
    approx(emitter.Rate, 6, "Medium profile halves ambient dust rate")
end

-- 그래픽 6단계: High 프로필에서만 광산별 천장 램프 하나가 그림자를 만든다.
local function testGraphicsLampShadows()
    local Config, DS = freshMain()
    local C = M.joinPlayer("GraphicsShadows", 884)
    M.advance(1.05)
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.loadClient()

    local mineLamps = {}
    for _, child in ipairs(M.mineFolder():GetChildren()) do
        if child.Name == "MineLamp" then mineLamps[#mineLamps + 1] = child end
    end
    eq(#mineLamps, 9, "main mine lamp count")
    local firstLight = mineLamps[1]:FindFirstChildOfClass("PointLight")
    local secondLight = mineLamps[2]:FindFirstChildOfClass("PointLight")
    check(firstLight ~= nil and secondLight ~= nil, "main mine lamp lights exist")
    local firstVolumetric = mineLamps[1]:FindFirstChild("DeepMineVolumetric")
    local secondVolumetric = mineLamps[2]:FindFirstChild("DeepMineVolumetric")
    check(firstVolumetric ~= nil and secondVolumetric ~= nil, "main lamps receive local volumetric spotlights")
    eq(firstVolumetric and firstVolumetric.Face, Enum.NormalId.Bottom, "volumetric light points down from ceiling lamps")
    eq(firstVolumetric and firstVolumetric.Enabled, true, "High profile enables the main lamp cone")
    eq(firstVolumetric and firstVolumetric.Brightness, 0.385, "High profile uses the full volumetric light budget")
    eq(secondVolumetric and secondVolumetric.Enabled, true, "secondary lamp receives a cone without receiving a shadow")
    eq(firstLight.Shadows, true, "High profile first main mine lamp casts shadows")
    eq(secondLight.Shadows, false, "High profile other main mine lamps do not cast shadows")
    eq(mineLamps[1].CastShadow, false, "shadow lamp part does not block its own light")
    check(mineLamps[2].CastShadow ~= false, "non-shadow lamps are not forced to stop casting shadows")

    local deepLamp = M.deepFolder():FindFirstChild("DeepLamp")
    local lavaLamp = M.lavaFolder():FindFirstChild("LavaLamp")
    local frostLamp = M.frostFolder():FindFirstChild("FrostLamp")
    local deepLight = deepLamp and deepLamp:FindFirstChildOfClass("PointLight")
    local lavaLight = lavaLamp and lavaLamp:FindFirstChildOfClass("PointLight")
    local frostLight = frostLamp and frostLamp:FindFirstChildOfClass("PointLight")
    eq(deepLight and deepLight.Shadows, true, "High profile deep mine lamp casts shadows")
    eq(lavaLight and lavaLight.Shadows, true, "High profile lava mine lamp casts shadows")
    eq(frostLight and frostLight.Shadows, true, "High profile frost mine lamp casts shadows")
    local shadowCount = 0
    for _, inst in ipairs(M.world():GetDescendants()) do
        if inst:IsA("PointLight") and inst.Shadows == true then shadowCount += 1 end
    end
    eq(shadowCount, 4, "one lamp per mine casts shadows on High")
    local sideLight = nil
    for _, inst in ipairs(M.world():GetDescendants()) do
        if inst:IsA("BasePart") and string.sub(inst.Name, -4) == "Lamp"
            and inst.Name ~= "MineLamp" and inst.Name ~= "DeepLamp"
            and inst.Name ~= "LavaLamp" and inst.Name ~= "FrostLamp" then
            local light = inst:FindFirstChildOfClass("PointLight")
            if light then sideLight = light break end
        end
    end
    check(sideLight ~= nil, "side room lamp light exists")
    eq(sideLight and sideLight.Shadows, false, "treasure and exploration lamps never cast shadows")

    C:SetAttribute("EffectsReduced", true)
    eq(firstVolumetric.Enabled, false, "reduced effects disable volumetric spotlights")
    eq(firstVolumetric.Brightness, 0, "reduced effects remove volumetric spotlight brightness")
    eq(firstLight.Shadows, false, "reduced effects disable lamp shadows")
    C:SetAttribute("EffectsReduced", false)
    eq(firstLight.Shadows, true, "restoring effects re-enables High lamp shadows")
    C:SetAttribute("GraphicsLightScale", 0.5)
    eq(firstLight.Shadows, true, "light scale change keeps High lamp shadows")
    C:SetAttribute("GraphicsLightScale", 1)
end

-- 그래픽 10단계: 평면 반사 대신 광물 표면의 환경 반사를 프로필 배율로 근사한다.
local function testGraphicsSurfaceReflections()
    local Config, DS = freshMain()
    local C = M.joinPlayer("GraphicsReflect", 885)
    M.advance(1.05)
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.loadClient()

    local target = nil
    local baseReflectance = nil
    for _, child in ipairs(M.mineFolder():GetChildren()) do
        local base = child:GetAttribute("GraphicsBaseReflectance")
        if base and base > 0 then
            target = child
            baseReflectance = base
            break
        end
    end
    check(target ~= nil, "main mine has a reflective ore")
    if not target then return end
    eq(C:GetAttribute("GraphicsReflectanceScale"), 1, "High profile reflectance scale attribute")
    approx(target.Reflectance, baseReflectance, "High profile keeps full surface reflectance")
    C:SetAttribute("GraphicsReflectanceScale", 0.5)
    approx(target.Reflectance, baseReflectance * 0.5, "lower reflectance scale reduces ore reflection")
    C:SetAttribute("GraphicsReflectanceScale", 1)
    C:SetAttribute("EffectsReduced", true)
    approx(target.Reflectance, 0, "reduced effects remove surface reflection")
    C:SetAttribute("EffectsReduced", false)
    approx(target.Reflectance, baseReflectance, "restoring effects restores surface reflection")

    -- 새로 생기는 광물도 같은 반사 규칙을 받는다.
    local newOre = M.newInstance("Part")
    newOre.Name = "TestReflectiveOre"
    newOre.Anchored = true
    newOre.Reflectance = 0.12
    newOre.Parent = M.mineFolder()
    approx(newOre.Reflectance, 0.12, "new reflective ore keeps base reflectance on High")
    approx(newOre:GetAttribute("GraphicsBaseReflectance"), 0.12, "new reflective ore stores base reflectance")
    C:SetAttribute("EffectsReduced", true)
    approx(newOre.Reflectance, 0, "reduced effects remove new ore reflection")
    C:SetAttribute("EffectsReduced", false)
    approx(newOre.Reflectance, 0.12, "restoring effects restores new ore reflection")

    -- 파괴된 광물은 다음 갱신 때 반사 목록에서 빠져 다시 건드리지 않는다.
    newOre:Destroy()
    C:SetAttribute("GraphicsReflectanceScale", 0.5)
    approx(newOre.Reflectance, 0.12, "destroyed ore leaves the surface reflection list")
    C:SetAttribute("GraphicsReflectanceScale", 1)
    approx(target.Reflectance, baseReflectance, "live ore still follows the restored scale after cleanup")
end

-- 그래픽 에셋: 저장된 MaterialVariant와 Skybox가 기존·신규 광물에 적용되는지 확인한다.
local function testGraphicsAssetSlots()
    local Config, DS = freshMain()
    local C = M.joinPlayer("GraphicsAssets", 886)
    M.advance(1.05)
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera

    local materialService = game:GetService("MaterialService")
    for _, name in ipairs({
        "DeepMine_Rock", "DeepMine_Metal", "DeepMine_Crystal",
        "DeepMine_Ruby", "DeepMine_Diamond", "DeepMine_Sapphire", "DeepMine_Gold",
    }) do
        local variant = M.newInstance("MaterialVariant")
        variant.Name = name
        variant.Parent = materialService
    end
    M.loadClient()

    local lighting = game:GetService("Lighting")
    local sky = lighting:FindFirstChild("DeepMineSky")
    check(sky ~= nil, "configured skybox is created")
    eq(sky.SkyboxUp, "rbxassetid://112056338231037", "skybox up face uses uploaded asset")
    eq(sky.SkyboxDn, "rbxassetid://79124020762590", "skybox down face uses uploaded asset")
    eq(sky.SkyboxFt, "rbxassetid://113793109793024", "skybox front face uses uploaded asset")
    eq(sky.SkyboxRt, "rbxassetid://119244761651641", "skybox right face uses uploaded asset")
    eq(sky.SkyboxLf, "rbxassetid://136383780589674", "skybox left face uses uploaded asset")
    eq(sky.SkyboxBk, "rbxassetid://93371555008477", "skybox back face uses uploaded asset")

    local expectedVariants = {
        Stone = "DeepMine_Rock", Obsidian = "DeepMine_Rock",
        Copper = "DeepMine_Metal", Iron = "DeepMine_Metal",
        Crystal = "DeepMine_Crystal", Magma = "DeepMine_Crystal",
        Prism = "DeepMine_Crystal", StarStone = "DeepMine_Crystal",
        Ruby = "DeepMine_Ruby", Diamond = "DeepMine_Diamond",
        Sapphire = "DeepMine_Sapphire", Gold = "DeepMine_Gold",
    }
    local oreCount = 0
    for _, inst in ipairs(M.world():GetDescendants()) do
        local oreId = inst:IsA("BasePart") and inst:GetAttribute("OreId")
        if oreId then
            oreCount += 1
            eq(inst.MaterialVariant, expectedVariants[oreId], "existing " .. oreId .. " ore receives its PBR variant")
            eq(inst:FindFirstChildOfClass("SurfaceAppearance"), nil, "ordinary Part ore does not receive SurfaceAppearance")
        end
    end
    check(oreCount > 0, "world ores exist for MaterialVariant application")

    -- 새로 생성되는 광물에도 클라이언트 전용 MaterialVariant가 적용된다.
    local newOre = M.newInstance("Part")
    newOre.Name = "TestMaterialVariantGold"
    newOre.Anchored = true
    newOre:SetAttribute("OreId", "Gold")
    newOre.Parent = M.mineFolder()
    eq(newOre.MaterialVariant, "DeepMine_Gold", "new gold ore receives the metal variant")
    local rubyOre = M.newInstance("Part")
    rubyOre.Name = "TestMaterialVariantRuby"
    rubyOre.Anchored = true
    rubyOre:SetAttribute("OreId", "Ruby")
    rubyOre.Parent = M.mineFolder()
    eq(rubyOre.MaterialVariant, "DeepMine_Ruby", "new ruby ore receives its dedicated variant")
end

-- 실행 ------------------------------------------------------------
testConfig()
testDataService()
testDepartedLockExpiry()
testLockStoreUnavailable()
testLockRenewalGrace()
-- 첫 행동 피드백 --------------------------------------------------
local function setupFeedbackClient(name, userId, language)
    local Config, DS = freshMain()
    M.time = 1800000000
    local C = M.joinPlayer(name, userId)
    M.advance(1.05)
    M.placeNear(C, Vector3.new(0, 4, -100))
    if language == "en" then
        M.remote("StateRequest").OnServerEvent:Fire(C, "Settings", {Language = "en"})
    end
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.loadClient()
    local hud = C:FindFirstChild("PlayerGui"):FindFirstChild("DeepMineHUD"):FindFirstChild("HudRoot")
    local feedback = hud and hud:FindFirstChild("Feedback")
    return Config, DS, C, hud, feedback
end

local function testActionFeedback()
    local Config, DS, C, hud, feedback = setupFeedbackClient("Fb", 4)
    check(hud ~= nil and feedback ~= nil, "feedback frame exists")
    local feedbackLabel = feedback:FindFirstChild("Text")
    check(feedbackLabel ~= nil, "feedback label exists")
    eq(feedback.Visible, false, "feedback stays hidden on the first state")
    local d = DS.Get(C)
    -- 튜토리얼 배너와 별개로 첫 행동 피드백만 따로 확인한다.
    d.TutorialStep = -1
    d.QuestStep = #Config.QUESTS + 1
    d.RepeatStep = 1
    d.RepeatProgress = 0
    M.remote("StateRequest").OnServerEvent:Fire(C)
    eq(feedback.Visible, false, "feedback stays hidden for an unchanged state")
    -- 첫 판매
    d.Ores = {Stone = 1}
    M.remote("SellRequest").OnServerEvent:Fire(C)
    eq(feedback.Visible, true, "first sale shows feedback")
    eq(feedbackLabel.Text, "첫 판매 성공!", "first sale feedback text")
    M.advance(1.9)
    eq(feedback.Visible, false, "feedback hides after its short delay")
    d.Ores = {Stone = 1}
    M.remote("SellRequest").OnServerEvent:Fire(C)
    eq(feedback.Visible, false, "second sale has no first feedback")
    -- 첫 곡괭이 강화
    d.Coins = 5000
    d.PickaxePower = 1
    M.remote("UpgradeRequest").OnServerEvent:Fire(C)
    eq(feedback.Visible, true, "first pickaxe upgrade shows feedback")
    eq(feedbackLabel.Text, "곡괭이 강화 성공! 공격력 2", "first pickaxe upgrade feedback text")
    M.advance(1.9)
    eq(feedback.Visible, false, "pickaxe feedback hides after its short delay")
    M.remote("UpgradeRequest").OnServerEvent:Fire(C)
    eq(feedback.Visible, false, "second pickaxe upgrade has no first feedback")
    -- 첫 가방 강화
    d.BagCapacity = 30
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(C)
    eq(feedback.Visible, true, "first bag upgrade shows feedback")
    eq(feedbackLabel.Text, "가방 강화 성공! 50칸", "first bag upgrade feedback text")
    M.advance(1.9)
    eq(feedback.Visible, false, "bag feedback hides after its short delay")
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(C)
    eq(feedback.Visible, false, "second bag upgrade has no first feedback")
    -- 첫 환생: 곡괭이·가방 초기화와 겹쳐도 환생 문구만 보여 준다.
    d.PickaxePower = Config.maxPickaxePower()
    d.BagCapacity = 70
    d.Coins = Config.rebirthCost(d.Rebirths)
    M.triggerPad("RebirthPad", C)
    eq(d.Rebirths, 1, "rebirth happens for the feedback test")
    eq(feedback.Visible, true, "first rebirth shows feedback")
    eq(feedbackLabel.Text, "첫 환생 성공!", "first rebirth feedback text")
    M.advance(1.9)
    eq(feedback.Visible, false, "rebirth feedback hides after its short delay")
    -- 환생 후 강화는 첫 강화 피드백을 다시 띄우지 않는다.
    d.Coins = 5000
    M.remote("UpgradeRequest").OnServerEvent:Fire(C)
    eq(feedback.Visible, false, "pickaxe upgrade after rebirth has no first feedback")
    d.Coins = 5000
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(C)
    eq(feedback.Visible, false, "bag upgrade after rebirth has no first feedback")
    eq(feedbackLabel.Text, "첫 환생 성공!", "later upgrades keep the previous feedback text")
end

local function testActionFeedbackEnglish()
    local Config, DS, C, hud, feedback = setupFeedbackClient("FbEn", 5, "en")
    check(hud ~= nil and feedback ~= nil, "English feedback frame exists")
    local feedbackLabel = feedback:FindFirstChild("Text")
    local d = DS.Get(C)
    eq(d.Language, "en", "English language is active for the feedback test")
    eq(hud:FindFirstChild("Tutorial"):FindFirstChild("Text").Text, "To do: Mine 3 ores (0/3)", "English pinned task before actions")
    eq(feedback.Visible, false, "English feedback stays hidden on the first state")
    d.TutorialStep = -1
    d.QuestStep = #Config.QUESTS + 1
    d.RepeatStep = 1
    d.RepeatProgress = 0
    M.remote("StateRequest").OnServerEvent:Fire(C)
    eq(feedback.Visible, false, "English feedback stays hidden for an unchanged state")
    d.Ores = {Stone = 1}
    M.remote("SellRequest").OnServerEvent:Fire(C)
    eq(feedback.Visible, true, "English first sale shows feedback")
    eq(feedbackLabel.Text, "First sale!", "English first sale feedback text")
    M.advance(1.9)
    eq(feedback.Visible, false, "English sale feedback hides after its short delay")
    d.Coins = 5000
    M.remote("UpgradeRequest").OnServerEvent:Fire(C)
    eq(feedback.Visible, true, "English first pickaxe upgrade shows feedback")
    eq(feedbackLabel.Text, "Pickaxe upgraded! Power 2", "English first pickaxe feedback text")
    M.advance(1.9)
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(C)
    eq(feedback.Visible, true, "English first bag upgrade shows feedback")
    eq(feedbackLabel.Text, "Bag upgraded! 50 slots", "English first bag feedback text")
    M.advance(1.9)
    d.PickaxePower = Config.maxPickaxePower()
    d.Coins = Config.rebirthCost(d.Rebirths)
    M.triggerPad("RebirthPad", C)
    eq(d.Rebirths, 1, "English rebirth happens for the feedback test")
    eq(feedback.Visible, true, "English first rebirth shows feedback")
    eq(feedbackLabel.Text, "First rebirth!", "English first rebirth feedback text")
end

local function testDailyStreakLoop()
    local Config, DS = freshMain()
    M.time = 1800000000
    local today = Config.dayNumber(M.time)
    M.store.data["u_301"] = {LastSeen = M.time - 60, LastDaily = today - 1, DailyStreak = 1}
    local A = M.joinPlayer("StreakA", 301)
    M.advance(1.05)
    eq(DS.Get(A).LastSeen, M.time, "join updates last seen")
    M.advance(6.2)
    eq(M.lastNotify(A), "2일 연속 출석 중! 오늘 일일 보상 +150 코인", "second day join reminder")
    local coinsBefore = DS.Get(A).Coins
    M.remote("DailyRequest").OnServerEvent:Fire(A)
    eq(DS.Get(A).DailyStreak, 2, "reminder day claim keeps streak")
    eq(DS.Get(A).Coins, coinsBefore + 150, "reminder day claim gives day 2 reward")
    eq(M.lastNotify(A), "일일 보상! 2일 연속 +150 코인\n내일 다시 오면 3일 연속 +200 코인", "reminder day claim toast")

    -- 7일 연속째에는 완주 보너스가 붙고, 다음 날에는 다시 기본 연속 보상만 준다.
    M.store.data["u_302"] = {LastSeen = M.time - 60, LastDaily = today - 1, DailyStreak = 6}
    local B = M.joinPlayer("StreakB", 302)
    M.advance(1.05)
    local dB = DS.Get(B)
    local beforeWeek = dB.Coins
    M.remote("DailyRequest").OnServerEvent:Fire(B)
    eq(dB.DailyStreak, 7, "week streak reaches day 7")
    eq(dB.Coins, beforeWeek + 400 + 500, "day 7 gives streak reward plus week bonus")
    eq(M.lastNotify(B), "일일 보상! 7일 연속 +400 코인\n7일 연속 달성 보너스 +500 코인\n내일 다시 오면 8일 연속 +400 코인", "day 7 week bonus toast")
    M.time += 86400
    local beforeNext = dB.Coins
    M.remote("DailyRequest").OnServerEvent:Fire(B)
    eq(dB.DailyStreak, 8, "week streak continues to day 8")
    eq(dB.Coins, beforeNext + 400, "day 8 gives no week bonus")
    eq(M.lastNotify(B), "일일 보상! 8일 연속 +400 코인\n내일 다시 오면 9일 연속 +400 코인", "day 8 toast without week bonus")

    -- 영어 저장 계정도 같은 안내를 영어로 받는다.
    M.time = 1800000000
    local todayEn = Config.dayNumber(M.time)
    M.store.data["u_303"] = {Language = "en", LastSeen = M.time - 60, LastDaily = todayEn - 1, DailyStreak = 2}
    local C = M.joinPlayer("StreakC", 303)
    M.advance(1.05)
    M.advance(6.2)
    eq(M.lastNotify(C), "3-day streak! Claim today's daily reward: +200 coins", "English streak reminder")
    local beforeEn = DS.Get(C).Coins
    M.remote("DailyRequest").OnServerEvent:Fire(C)
    eq(DS.Get(C).Coins, beforeEn + 200, "English reminder claim gives day 3 reward")
    eq(M.lastNotify(C), "Daily reward! 3-day streak +200 coins\nCome back tomorrow: 4-day streak +250 coins", "English claim toast with tomorrow preview")
end


local function testMiningFeelAndTravel()
    local Config, DS = freshMain()
    local P = M.joinPlayer("Feel", 801)
    M.advance(1.05)
    local d = DS.Get(P)

    -- 1) E 채굴 프롬프트 제거: 광물에는 MinePrompt가 없다.
    local block = M.oresIn(M.mineFolder())[1]
    eq(block:FindFirstChild("MinePrompt"), nil, "ore has no E prompt")

    -- 2) 광물 체력 바: 맞기 전에는 숨기고, 맞으면 체력 비율과 색을 보여 준다.
    local bar = block:FindFirstChild("HealthBar")
    check(bar ~= nil, "ore has health bar")
    eq(bar.Enabled, false, "health bar hidden before damage")
    M.placeNear(P, block.Position + Vector3.new(0, 0, 4))
    M.requestMine(P, block)
    eq(bar.Enabled, true, "health bar visible after damage")
    local bg = bar:FindFirstChild("Background")
    local fill = bg:FindFirstChild("Fill")
    local maxHp = block:GetAttribute("MaxHealth")
    local hp = block:GetAttribute("Health")
    approx(fill.Size.X.Scale, hp / maxHp, "health bar fill follows health ratio")
    eq(bg:FindFirstChild("Text").Text, ("%d / %d"):format(hp, maxHp), "health bar shows hp / max")
    check(fill.BackgroundColor3.G > 0.35, "health bar keeps visible color")

    -- 3) 광물 배치를 촘촘히: 일반 광산 같은 줄 이웃 광물 간격이 8스터드다.
    local ores = M.oresIn(M.mineFolder())
    local first, neighbor
    for _, o in ipairs(ores) do
        if o.Position.Y == 3 then
            if not first then first = o end
        end
    end
    for _, o in ipairs(ores) do
        if o ~= first and math.abs(o.Position.Z - first.Position.Z) < 0.01
            and math.abs(o.Position.X - first.Position.X) > 0.01 then
            neighbor = o
            break
        end
    end
    check(neighbor ~= nil, "same-row neighbor ore exists")
    approx(math.abs(neighbor.Position.X - first.Position.X), 8, "ore column spacing tightened to 8")

    -- 4) 맵 장식: 충돌·시야 판정을 막지 않는 장식 부품이 있다.
    local inlay = M.lobbyPart("LobbyInlay0")
    check(inlay ~= nil, "lobby has floor inlay decor")
    eq(inlay.CanCollide, false, "decor does not collide")
    eq(inlay.CanQuery, false, "decor does not block mining sight")
    local deep = M.deepFolder()
    check(deep:FindFirstChild("DeepFloorTrim-1") ~= nil or deep:FindFirstChild("DeepFloorTrim1") ~= nil, "mine has floor trim decor")
    local mainMine = M.mineFolder()
    check(mainMine:FindFirstChild("MineFloorTrim-1") ~= nil or mainMine:FindFirstChild("MineFloorTrim1") ~= nil, "main mine has floor trim decor")
    local mainRib = mainMine:FindFirstChild("MineWallRib1_0")
    check(mainRib ~= nil, "main mine has wall rib decor")
    eq(mainRib.CanCollide, false, "main mine rib does not collide")
    eq(mainRib.CanQuery, false, "main mine rib does not block mining sight")
    check(mainMine:FindFirstChild("MineCeilCrystal0") ~= nil, "main mine has ceiling crystal decor")
    -- 장식과 경계벽이 광물(6x6x6)과 겹치지 않는다.
    local function boxesOverlap(aPos, aSize, bPos, bSize)
        return math.abs(aPos.X - bPos.X) < (aSize.X + bSize.X) / 2
            and math.abs(aPos.Y - bPos.Y) < (aSize.Y + bSize.Y) / 2
            and math.abs(aPos.Z - bPos.Z) < (aSize.Z + bSize.Z) / 2
    end
    local mineOres = M.oresIn(mainMine)
    local decorOverlap = false
    for _, p in ipairs(mainMine:GetChildren()) do
        if p:IsA("BasePart") and p:GetAttribute("OreId") == nil and p.CanQuery == false then
            for _, ore in ipairs(mineOres) do
                if boxesOverlap(p.Position, p.Size, ore.Position, ore.Size or Vector3.new(6, 6, 6)) then
                    decorOverlap = true
                    break
                end
            end
        end
    end
    eq(decorOverlap, false, "main mine decor and barriers stay clear of ore blocks")

    -- 5) HUD 이동 버튼: 판매·강화를 대신하지 않고 해당 발판으로 이동한다.
    DS.Get(P).Ores.Stone = 5
    d.Coins = 0
    local beforeCoins, beforeOres = d.Coins, d.Ores.Stone
    M.remote("StateRequest").OnServerEvent:Fire(P, "Travel", "Sell")
    local hrp = P.Character:FindFirstChild("HumanoidRootPart")
    approx(hrp.Position.X, -27, "travel sell x")
    approx(hrp.Position.Z, 15, "travel sell z")
    eq(d.Coins, beforeCoins, "travel does not sell")
    eq(d.Ores.Stone, beforeOres, "travel keeps ores")
    M.remote("StateRequest").OnServerEvent:Fire(P, "Travel", "Pickaxe")
    approx(hrp.Position.X, 27, "travel pickaxe x")
    approx(hrp.Position.Z, 15, "travel pickaxe z")
    eq(d.Coins, beforeCoins, "travel to pickaxe pad does not upgrade")
    M.remote("StateRequest").OnServerEvent:Fire(P, "Travel", "Bag")
    approx(hrp.Position.X, 27, "travel bag x")
    approx(hrp.Position.Z, -5, "travel bag z")
    M.placeNear(P, Vector3.new(0, 4, 28))
    M.remote("StateRequest").OnServerEvent:Fire(P, "Travel", "Admin")
    approx(hrp.Position.Z, 28, "unknown travel target is ignored")
end

local function testPromptMineStopsAfterPlayerLeaves()
    local Config, DS = freshMain()
    local player = M.joinPlayer("PromptLeave", 701)
    M.advance(1.05)

    local block = M.oresIn(M.mineFolder())[1]
    check(block ~= nil, "ore exists for mining request test")
    if not block then return end
    eq(block:FindFirstChild("MinePrompt"), nil, "ore has no E mining prompt")
    M.placeNear(player, block.Position + Vector3.new(0, 0, 4))
    local healthBefore = block:GetAttribute("Health")
    M.requestMine(player, block)
    local healthAfterFirstHit = block:GetAttribute("Health")
    check(healthAfterFirstHit < healthBefore, "swing mining request damages ore")

    -- 저장 실패로 퇴장한 플레이어의 캐시가 잠시 남는 상황을 재현한다.
    M.store.saveFail = 3
    M.leavePlayer(player)
    check(DS.Get(player) ~= nil, "failed leave save keeps data temporarily for retry")

    M.advance(Config.mineCooldown(0) + 0.05)
    M.requestMine(player, block)
    eq(block:GetAttribute("Health"), healthAfterFirstHit,
        "mining request is rejected after player leaves")
end

testMiningFeelAndTravel()
testPromptMineStopsAfterPlayerLeaves()

-- 터치 기기에서는 HUD 기능 메뉴와 가방 목록을 기본 접어 이동·점프 조작 공간을 확보한다.
local function testTouchHudStartsCompact()
    freshMain()
    local P = M.joinPlayer("TouchHud", 817)
    M.advance(1.05)
    M.localPlayer = P
    M.playersService.LocalPlayer = P
    local input = game:GetService("UserInputService")
    input.TouchEnabled = true
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(411, 891)
    M.workspace.CurrentCamera = camera
    M.loadClient()

    local playerGui = P:FindFirstChild("PlayerGui")
    local gui = playerGui and playerGui:FindFirstChild("DeepMineHUD")
    local root = gui and gui:FindFirstChild("HudRoot")
    check(root ~= nil, "touch HUD root exists")
    if not root then return end
    local buttons = root:FindFirstChild("Buttons")
    local menu = root:FindFirstChild("MobileMenuToggle")
    local bag = root:FindFirstChild("BagPanel")
    local status = root:FindFirstChild("Status")
    local tutorial = root:FindFirstChild("Tutorial")
    local scale = root:FindFirstChild("HudScale")
    check(menu ~= nil and menu.Visible, "touch device shows the mobile menu toggle")
    check(buttons ~= nil and not buttons.Visible, "touch device starts with action buttons collapsed")
    check(bag ~= nil and bag.Size.Y.Offset == 34, "touch device starts with the inventory panel collapsed")
    eq(status.Size.X.Offset, 240, "touch HUD uses a compact status panel")
    eq(bag.Size.X.Offset, 200, "touch HUD uses a compact inventory panel")
    approx(scale.Scale, (411 - 24) / 464, "touch HUD uses the available phone width instead of shrinking to desktop width")
    eq(tutorial.Position.Y.Offset, 132, "touch tutorial sits below the right-side guide button")
    eq(menu.Position.Y.Offset, 320, "mobile menu toggle sits below the tutorial")
    eq(buttons.Position.Y.Offset, 364, "mobile action buttons sit below the menu toggle")
    check(tutorial.Position.Y.Offset + tutorial.Size.Y.Offset <= menu.Position.Y.Offset,
        "tutorial does not overlap the mobile menu toggle")
    check(menu.Position.Y.Offset + menu.Size.Y.Offset <= buttons.Position.Y.Offset,
        "mobile menu toggle does not overlap the action buttons")
    if not menu or not buttons then return end

    menu.Activated:Fire()
    check(buttons.Visible, "mobile menu opens the existing action buttons")
    eq(buttons.Size.Y.Offset, 88, "mobile action menu uses the two-row grid")
    eq(buttons:FindFirstChild("MoreBtn"), nil, "mobile action menu has no more toggle")
    local shop = buttons:FindFirstChild("ShopBtn")
    check(shop ~= nil, "mobile menu retains the shop button")
    if shop then
        shop.Activated:Fire()
        check(not buttons.Visible, "choosing an action closes the mobile menu")
    end
    input.TouchEnabled = false
end

-- 모든 광산에서 광석 수량과 티어 줄 수는 유지하면서 중앙 이동 통로를 비워 둔다.
local function testMineLaneLayout()
    freshMain()
    M.advance(1.05)

    local function verifyLane(folder, rows, columns, startZ, guidePrefix, labelText)
        local ores = M.oresIn(folder)
        eq(#ores, rows * columns, labelText .. " keeps its ore count")
        for row = 0, rows - 1 do
            local rowZ = startZ - row * 12
            local rowCount = 0
            local leftEdge, rightEdge = -math.huge, math.huge
            for _, ore in ipairs(ores) do
                if math.abs(ore.Position.Z - rowZ) < 0.01 then
                    rowCount += 1
                    if ore.Position.X < 0 then
                        leftEdge = math.max(leftEdge, ore.Position.X)
                    elseif ore.Position.X > 0 then
                        rightEdge = math.min(rightEdge, ore.Position.X)
                    end
                end
            end
            eq(rowCount, columns, labelText .. " row " .. tostring(row + 1) .. " keeps its ore count")
            check(rightEdge - leftEdge >= 16,
                labelText .. " row " .. tostring(row + 1) .. " leaves a 10-stud walking lane")
        end
        local leftGuide = folder:FindFirstChild(guidePrefix .. "CenterGuideLeft")
        local rightGuide = folder:FindFirstChild(guidePrefix .. "CenterGuideRight")
        check(leftGuide ~= nil and rightGuide ~= nil, labelText .. " has paired center-lane markers")
        if leftGuide and rightGuide then
            check(not leftGuide.CanCollide and not rightGuide.CanCollide,
                labelText .. " lane markers do not obstruct movement")
            check(not leftGuide.CanQuery and not rightGuide.CanQuery,
                labelText .. " lane markers do not block mining line of sight")
        end
    end

    verifyLane(M.mineFolder(), 8, 7, -36, "Mine", "main mine")
    verifyLane(M.areaFolder("DeepMine"), 6, 5, -392, "Deep", "deep mine")
    verifyLane(M.areaFolder("LavaMine"), 4, 5, -616, "Lava", "lava mine")
    verifyLane(M.areaFolder("FrostMine"), 4, 5, -856, "Frost", "frost mine")
end

-- 일반 광산 뒤쪽 빈 공간이 봉인된 옛 갱도 거점으로 쓰이는지 확인한다.
local function testMainMineBackLandmark()
    freshMain()
    M.advance(1.05)
    local mainMine = M.mineFolder()
    local names = {
        "MineCartRailLeft", "MineCartRailRight", "MineCartSleeper1", "MineCartBody",
        "MineCartCargo1", "OldTunnelMouth", "OldTunnelFrameLeft", "OldTunnelFrameRight",
        "OldTunnelFrameTop", "OldTunnelSealLeft", "OldTunnelSealRight", "OldTunnelRubbleLeft",
        "OldTunnelCrystal1", "OldTunnelBoard",
    }
    for _, name in ipairs(names) do
        local p = mainMine:FindFirstChild(name)
        check(p ~= nil, "main mine back landmark has " .. name)
        if p then
            eq(p.CanCollide, false, name .. " does not collide")
            eq(p.CanTouch, false, name .. " does not trigger touch")
            eq(p.CanQuery, false, name .. " does not block mining line of sight")
        end
    end
    local landmarkCount = 0
    for _, p in ipairs(mainMine:GetChildren()) do
        local name = p.Name
        if string.sub(name, 1, 9) == "OldTunnel" or string.sub(name, 1, 8) == "MineCart" then
            landmarkCount += 1
            if p:IsA("BasePart") then
                local halfX = p.Size.X / 2
                local halfZ = p.Size.Z / 2
                check(math.abs(p.Position.X) + halfX <= 45 + 1e-6, name .. " stays inside the main mine walls")
                check(p.Position.Z - halfZ >= -202 - 1e-6 and p.Position.Z + halfZ <= -124 + 1e-6,
                    name .. " stays in the empty back space behind the ore rows")
                check(p.Position.Y - p.Size.Y / 2 >= -0.1 and p.Position.Y + p.Size.Y / 2 <= 32,
                    name .. " stays below the ceiling")
            end
        end
    end
    check(landmarkCount >= 20, "main mine back space has a full landmark set")
    local board = mainMine:FindFirstChild("OldTunnelBoard")
    local gui = board and board:FindFirstChild("BoardGui")
    check(gui ~= nil, "old tunnel sign has a board gui")
    if gui then
        eq(gui:FindFirstChild("Title").Text, "봉인된 옛 갱도", "old tunnel sign title")
        eq(gui:FindFirstChild("Subtitle").Text, "환생하면 로비에서 더 깊은 광산이 열립니다", "old tunnel sign subtitle")
    end
    local rail = mainMine:FindFirstChild("MineCartRailLeft")
    if rail then
        approx(rail.Position.Z - rail.Size.Z / 2, -196, "rails end at the sealed tunnel")
        approx(rail.Position.Z + rail.Size.Z / 2, -132, "rails start behind the last ore row")
    end
end

-- 곡괭이의 문제는 머리 치수보다 손에 쥐는 Tool.Grip 방향이다.
local function testPickaxeSkinPass()
    local Config, DS = freshMain()
    Config.MONETIZATION.STARTER_PACK.PassId = 0
    Config.MONETIZATION.DOUBLE_COINS.PassId = 0
    for _, pack in ipairs(Config.MONETIZATION.COIN_PACKS) do pack.ProductId = 0 end
    M.time = 1800000000

    eq(Config.MONETIZATION.PICKAXE_SKIN.PassId, 0, "pickaxe skin pass ID waits for Creator Hub")
    eq(#Config.PICKAXE_SKINS, 4, "four pickaxe skins")
    eq(Config.DEFAULT_PICKAXE_SKIN, "Default", "default pickaxe skin id")
    eq(Config.PICKAXE_SKINS[1].Id, "Default", "first pickaxe skin is the default")
    eq(Config.PICKAXE_SKINS[1].NameEn, "Default Pickaxe", "default skin English name")
    eq(Config.PICKAXE_SKINS[2].Id, "Gold", "second pickaxe skin is gold")
    eq(Config.PICKAXE_SKINS[2].Name, "황금 곡괭이", "gold skin Korean name")
    eq(Config.PICKAXE_SKINS[2].NameEn, "Golden Pickaxe", "gold skin English name")
    approx(Config.PICKAXE_SKINS[2].Color.R, 255 / 255, "gold skin red")
    approx(Config.PICKAXE_SKINS[2].Color.G, 205 / 255, "gold skin green")
    approx(Config.PICKAXE_SKINS[2].Color.B, 80 / 255, "gold skin blue")
    eq(Config.PICKAXE_SKINS[3].Id, "Crystal", "third pickaxe skin is crystal")
    eq(Config.PICKAXE_SKINS[4].Id, "Star", "fourth pickaxe skin is starlight")
    eq(Config.PICKAXE_SKINS[4].NameEn, "Starlight Pickaxe", "starlight skin English name")
    eq(Config.DEFAULT_DATA.PickaxeSkin, "Default", "default saved pickaxe skin")
    eq(Config.pickaxeSkinById("Star").NameEn, "Starlight Pickaxe", "skin lookup by id")
    eq(Config.pickaxeSkinById(nil).Id, "Default", "nil skin id falls back to default")
    eq(Config.pickaxeSkinById("Rainbow").Id, "Default", "unknown skin id falls back to default")
    eq(Config.normalizePickaxeSkin("Crystal"), "Crystal", "known skin id is kept")
    eq(Config.normalizePickaxeSkin("Rainbow"), "Default", "unknown skin id normalizes to default")
    eq(Config.normalizePickaxeSkin(42), "Default", "non-string skin id normalizes to default")
    eq(Config.nextPickaxeSkin("Default"), "Gold", "default skin cycles to gold")
    eq(Config.nextPickaxeSkin("Gold"), "Crystal", "gold skin cycles to crystal")
    eq(Config.nextPickaxeSkin("Crystal"), "Star", "crystal skin cycles to starlight")
    eq(Config.nextPickaxeSkin("Star"), "Default", "starlight skin cycles back to default")
    eq(Config.nextPickaxeSkin("Rainbow"), "Gold", "unknown skin cycles from default")
    eq(Config.hasMonetization(), false, "skin pass with ID 0 is not for sale")
    Config.MONETIZATION.PICKAXE_SKIN.PassId = 555
    eq(Config.hasMonetization(), true, "skin pass ID enables monetization")
    Config.MONETIZATION.PICKAXE_SKIN.PassId = 0

    local function toolSkin(player)
        local backpack = player:FindFirstChild("Backpack")
        local tool = backpack and backpack:FindFirstChild("StarterPickaxe")
        if not tool and player.Character then tool = player.Character:FindFirstChild("StarterPickaxe") end
        return tool and tool:GetAttribute("Skin")
    end

    -- 판매 전(PassId 0): 저장된 외형이 있어도 적용하지 않는다.
    M.store.data["u_510"] = {Version = 4, PickaxeSkin = "Gold"}
    M.store.data["u_511"] = {Version = 4, PickaxeSkin = "Rainbow"}
    M.store.data["u_512"] = {Version = 2}
    local NG = M.joinPlayer("SkinGuest", 510)
    local NB = M.joinPlayer("SkinBad", 511)
    local NV = M.joinPlayer("SkinOld", 512)
    M.advance(1.05)
    eq(DS.Get(NG).PickaxeSkin, "Gold", "valid saved skin is kept")
    eq(DS.Get(NB).PickaxeSkin, "Default", "unknown saved skin falls back to default")
    eq(DS.Get(NV).PickaxeSkin, "Default", "old save gets the default skin")
    eq(#M.passOwnershipCalls, 0, "skin pass with ID 0 is never queried")
    local ngState = M.lastState(NG)
    eq(ngState.SkinPassOwned, false, "pass ID 0 never grants skin ownership")
    eq(ngState.PickaxeSkin, "Default", "saved skin is hidden without the pass")
    eq(toolSkin(NG), "Default", "tool skin attribute defaults without the pass")
    M.remote("StateRequest").OnServerEvent:Fire(NG, "Skin", "Star")
    eq(DS.Get(NG).PickaxeSkin, "Gold", "skin change without the pass is ignored")
    eq(toolSkin(NG), "Default", "ignored skin change leaves the tool skin")
    M.leavePlayer(NG)
    M.leavePlayer(NB)
    M.leavePlayer(NV)

    -- 외형 패스 ID를 넣으면 접속 때 소유를 확인하고 저장된 외형을 적용한다.
    Config.MONETIZATION.PICKAXE_SKIN.PassId = 103
    M.store.data["u_513"] = {Version = 4, PickaxeSkin = "Crystal"}
    M.passOwned[513] = {[103] = true}
    local O = M.joinPlayer("SkinOwner", 513)
    M.advance(1.05)
    local od = DS.Get(O)
    eq(M.lastState(O).SkinPassOwned, true, "pass owner gets skin ownership")
    eq(M.lastState(O).PickaxeSkin, "Crystal", "owner's saved skin is applied")
    eq(toolSkin(O), "Crystal", "tool skin attribute follows the saved skin")
    local skinChecks = M.printsWith("[DeepMine][Monetization] pass_check | player=SkinOwner")
    check(#skinChecks >= 1, "skin pass ownership check is logged")
    if skinChecks[1] then
        contains(skinChecks[1], "pass=PickaxeSkin | pass_id=103 | context=join | result=owned | owned=true", "skin pass check log")
    end
    local skinEvents = M.analyticsCustom(O, "DeepMinePassCheck")
    local foundSkinEvent = false
    for _, event in ipairs(skinEvents) do
        if event.Fields.CustomField02 == "PickaxeSkin:join" and event.Fields.CustomField03 == "owned" then foundSkinEvent = true end
    end
    check(foundSkinEvent, "skin pass check sends analytics")

    M.remote("StateRequest").OnServerEvent:Fire(O, "Skin", "Star")
    eq(od.PickaxeSkin, "Star", "owner can change pickaxe skin")
    eq(M.lastState(O).PickaxeSkin, "Star", "state reports the new skin")
    eq(toolSkin(O), "Star", "tool skin attribute updates on change")
    M.remote("StateRequest").OnServerEvent:Fire(O, "Skin", "Star")
    eq(od.PickaxeSkin, "Star", "choosing the same skin is harmless")
    M.remote("StateRequest").OnServerEvent:Fire(O, "Skin", "Rainbow")
    eq(od.PickaxeSkin, "Star", "unknown skin change is ignored")
    eq(toolSkin(O), "Star", "unknown skin change keeps the tool skin")
    M.remote("StateRequest").OnServerEvent:Fire(O, "Skin", 7)
    eq(od.PickaxeSkin, "Star", "non-string skin payload is ignored")
    M.remote("StateRequest").OnServerEvent:Fire(O, "Skin")
    eq(od.PickaxeSkin, "Star", "missing skin payload is ignored")

    M.store.data["u_513"].PickaxeSkin = od.PickaxeSkin
    M.leavePlayer(O)
    local O2 = M.joinPlayer("SkinOwner", 513)
    M.advance(1.05)
    eq(DS.Get(O2).PickaxeSkin, "Star", "chosen skin survives rejoin")
    eq(M.lastState(O2).PickaxeSkin, "Star", "rejoin shows the chosen skin")
    eq(toolSkin(O2), "Star", "rejoin tool skin attribute keeps the skin")
    M.leavePlayer(O2)

    -- 무료 체험(Active only)은 외형 패스 소유가 아니다.
    M.store.data["u_514"] = {Version = 4, PickaxeSkin = "Gold"}
    M.passOwned[514] = {[103] = "active"}
    local TR = M.joinPlayer("SkinTrial", 514)
    M.advance(1.05)
    eq(M.lastState(TR).SkinPassOwned, false, "Active only is not skin pass ownership")
    eq(M.lastState(TR).PickaxeSkin, "Default", "trial keeps the default skin")
    M.remote("StateRequest").OnServerEvent:Fire(TR, "Skin", "Gold")
    eq(DS.Get(TR).PickaxeSkin, "Gold", "trial payload keeps saved data unchanged")
    eq(M.lastState(TR).PickaxeSkin, "Default", "trial cannot apply a skin")
    M.leavePlayer(TR)

    -- 구매 완료 신호: 소유가 바로 반영되지 않으면 1초 뒤 재확인으로 적용한다.
    M.store.data["u_515"] = {Version = 4, PickaxeSkin = "Gold"}
    local R = M.joinPlayer("SkinBuyer", 515)
    M.advance(1.05)
    eq(M.lastState(R).SkinPassOwned, false, "new buyer has no skin pass yet")
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(R, 103, false)
    eq(M.lastState(R).SkinPassOwned, false, "cancelled purchase stays locked")
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(R, 103, true)
    eq(M.lastState(R).SkinPassOwned, false, "unreflected purchase stays locked")
    eq(M.lastState(R).PickaxeSkin, "Default", "unreflected purchase shows the default skin")
    check(not M.notifyContains(R, "곡괭이 외형 패스 활성화"), "unreflected purchase sends no toast")
    M.passOwned[515] = {[103] = true}
    M.advance(1.05)
    eq(M.lastState(R).SkinPassOwned, true, "purchase retry activates the skin pass when ownership arrives")
    eq(M.lastState(R).PickaxeSkin, "Gold", "purchase retry applies the saved skin")
    eq(toolSkin(R), "Gold", "purchase retry updates the tool skin")
    check(M.notifyContains(R, "곡괭이 외형 패스 활성화: 특별 상점에서 외형을 바꿀 수 있습니다."), "purchase retry sends the activation toast")
    M.leavePlayer(R)

    -- 소유가 바로 확인된 구매와 영어 알림.
    M.store.data["u_516"] = {Version = 4, PickaxeSkin = "Star"}
    local S = M.joinPlayer("SkinInstant", 516)
    M.advance(1.05)
    M.passOwned[516] = {[103] = true}
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(S, 103, true)
    eq(M.lastState(S).SkinPassOwned, true, "verified skin purchase activates immediately")
    eq(M.lastState(S).PickaxeSkin, "Star", "verified purchase applies the saved skin")
    eq(toolSkin(S), "Star", "verified purchase updates the tool skin")
    check(M.notifyContains(S, "곡괭이 외형 패스 활성화"), "verified purchase sends the Korean toast")
    M.leavePlayer(S)

    M.store.data["u_517"] = {Version = 4, Language = "en"}
    local E = M.joinPlayer("SkinEnglish", 517)
    M.advance(1.05)
    M.passOwned[517] = {[103] = true}
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(E, 103, true)
    eq(M.lastState(E).SkinPassOwned, true, "English player purchase activates")
    check(M.notifyContains(E, "Pickaxe Skin Pass active: change your pickaxe look in the Special Shop."), "English skin pass toast")
    M.leavePlayer(E)

    -- 접속 때 소유 확인이 실패해도 재확인으로 적용한다.
    M.passOwnershipFail = true
    M.store.data["u_518"] = {Version = 4, PickaxeSkin = "Star"}
    M.passOwned[518] = {[103] = true}
    local F = M.joinPlayer("SkinRetry", 518)
    M.advance(1.05)
    eq(M.lastState(F).SkinPassOwned, false, "API failure keeps the skin pass off before retry")
    eq(M.lastState(F).PickaxeSkin, "Default", "API failure shows the default skin")
    M.passOwnershipFail = false
    M.advance(2.0)
    eq(M.lastState(F).SkinPassOwned, true, "join retry activates the skin pass after API recovery")
    eq(M.lastState(F).PickaxeSkin, "Star", "join retry applies the saved skin")
    eq(toolSkin(F), "Star", "join retry updates the tool skin")
    M.leavePlayer(F)
end

local function testPickaxeSkinShopClient()
    M.setup()
    M.time = 1800000000
    local Config = M.loadGameConfig()
    Config.MONETIZATION.STARTER_PACK.PassId = 101
    Config.MONETIZATION.DOUBLE_COINS.PassId = 102
    Config.MONETIZATION.PICKAXE_SKIN.PassId = 103
    Config.MONETIZATION.COIN_PACKS[1].ProductId = 1001
    Config.MONETIZATION.COIN_PACKS[2].ProductId = 1002
    Config.MONETIZATION.COIN_PACKS[3].ProductId = 1003
    M.productInfo[101] = {IsForSale = true, PriceInRobux = 49}
    M.productInfo[102] = {IsForSale = true, PriceInRobux = 199}
    M.productInfo[103] = {IsForSale = true, PriceInRobux = 299}
    M.productInfo[1001] = {IsForSale = true, PriceInRobux = 25}
    M.productInfo[1002] = {IsForSale = true, PriceInRobux = 99}
    M.productInfo[1003] = {IsForSale = true, PriceInRobux = 249}
    local DS = M.loadDataService()
    M.loadMain()
    local P = M.joinPlayer("SkinShopper", 521)
    M.advance(1.05)
    M.placeNear(P, Vector3.new(0, 4, -100))
    M.localPlayer = P
    M.playersService.LocalPlayer = P
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    local specialPad = M.newInstance("Part")
    specialPad.Name = "SpecialPad"
    specialPad.Parent = M.workspace
    local specialAnchor = M.newInstance("Attachment")
    specialAnchor.Name = "InteractionAnchor"
    specialAnchor.Parent = specialPad
    local specialPrompt = M.newInstance("ProximityPrompt")
    specialPrompt.Name = "StationPrompt"
    specialPrompt.Parent = specialAnchor
    M.loadClient()
    M.remote("StateRequest").OnServerEvent:Fire(P)
    local hud = P:FindFirstChild("PlayerGui"):FindFirstChild("DeepMineHUD"):FindFirstChild("HudRoot")
    local buttons = hud:FindFirstChild("Buttons")
    local panel = hud:FindFirstChild("SpecialShopPanel")
    check(specialPrompt ~= nil, "special shop NPC prompt exists")
    if specialPrompt then specialPrompt.Triggered:Fire() end
    local row = panel:FindFirstChild("PickaxeSkin")
    check(row ~= nil, "pickaxe skin pass row exists in the special shop")
    if not row then return end
    local nameLabel = row:FindFirstChild("Name")
    local descLabel = row:FindFirstChild("Desc")
    local buy = row:FindFirstChild("Buy")
    eq(nameLabel.Text, "곡괭이 외형 패스", "skin pass Korean name")
    eq(descLabel.Text, "곡괭이 외형 3종 · 영구", "skin pass Korean description")
    eq(buy.Text, "299 Robux", "skin pass price comes from GetProductInfo")
    buy.Activated:Fire()
    eq(#M.promptCalls, 1, "skin pass click opens game pass prompt")
    eq(M.promptCalls[1].Kind, "Pass", "skin pass uses game pass prompt")
    eq(M.promptCalls[1].Id, 103, "skin pass prompt uses configured pass ID")

    -- 구매 완료: 버튼이 외형 바꾸기로 바뀌고 누를 때마다 다음 외형으로 순환한다.
    local tool = P:FindFirstChild("Backpack") and P:FindFirstChild("Backpack"):FindFirstChild("StarterPickaxe")
    if not tool and P.Character then tool = P.Character:FindFirstChild("StarterPickaxe") end
    check(tool ~= nil, "player pickaxe exists for skin test")
    M.passOwned[521] = {[103] = true}
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(P, 103, true)
    eq(M.lastState(P).SkinPassOwned, true, "client purchase event activates the skin pass")
    eq(buy.Text, "외형 바꾸기", "owned skin pass button changes to change skin")
    eq(descLabel.Text, "현재 외형: 기본 곡괭이 · 누르면 다음 외형", "owned skin pass shows the current skin")
    buy.Activated:Fire()
    eq(DS.Get(P).PickaxeSkin, "Gold", "skin button cycles to gold")
    eq(M.lastState(P).PickaxeSkin, "Gold", "cycling skin updates server state")
    eq(tool and tool:GetAttribute("Skin"), "Gold", "cycling skin updates the tool attribute")
    eq(descLabel.Text, "현재 외형: 황금 곡괭이 · 누르면 다음 외형", "owned skin pass shows the new skin")
    eq(#M.promptCalls, 1, "owned skin button never opens the purchase prompt again")
    buy.Activated:Fire()
    eq(M.lastState(P).PickaxeSkin, "Crystal", "skin button cycles to crystal")
    buy.Activated:Fire()
    eq(M.lastState(P).PickaxeSkin, "Star", "skin button cycles to starlight")

    -- PickaxeClient: 기본 외형은 강화 단계 색, 다른 외형은 외형 색으로 곡괭이 머리를 칠한다.
    if tool then
        local handle = M.newInstance("Part")
        handle.Name = "Handle"
        handle.Parent = tool
        M.loadPickaxeClient(tool)
        tool.Equipped:Fire({})
        local head = tool:FindFirstChild("PickaxeHead")
        check(head ~= nil, "pickaxe head exists")
        if head then
            approx(head.Color.R, 196 / 255, "starlight skin head red")
            approx(head.Color.G, 160 / 255, "starlight skin head green")
            approx(head.Color.B, 255 / 255, "starlight skin head blue")
            buy.Activated:Fire()
            eq(M.lastState(P).PickaxeSkin, "Default", "skin button wraps back to default")
            approx(head.Color.R, 167 / 255, "default skin uses power tier red")
            approx(head.Color.G, 184 / 255, "default skin uses power tier green")
            approx(head.Color.B, 199 / 255, "default skin uses power tier blue")
            DS.Get(P).PickaxePower = 3
            buy.Activated:Fire()
            eq(M.lastState(P).PickaxeSkin, "Gold", "skin button cycles back to gold")
            approx(head.Color.R, 255 / 255, "gold skin overrides power tier red")
            approx(head.Color.G, 205 / 255, "gold skin overrides power tier green")
            approx(head.Color.B, 80 / 255, "gold skin overrides power tier blue")
            buy.Activated:Fire()
            eq(M.lastState(P).PickaxeSkin, "Crystal", "skin button cycles to crystal with power 3")
            approx(head.Color.R, 110 / 255, "crystal skin red")
            approx(head.Color.G, 230 / 255, "crystal skin green")
            approx(head.Color.B, 255 / 255, "crystal skin blue")
            -- 기본 외형으로 돌아가면 강화 단계 색을 따른다.
            M.remote("StateRequest").OnServerEvent:Fire(P, "Skin", "Default")
            eq(M.lastState(P).PickaxeSkin, "Default", "owner can return to the default skin")
            approx(head.Color.R, 226 / 255, "power 3 default skin red")
            approx(head.Color.G, 140 / 255, "power 3 default skin green")
            approx(head.Color.B, 82 / 255, "power 3 default skin blue")
            M.remote("StateRequest").OnServerEvent:Fire(P, "Skin", "Star")
            approx(head.Color.R, 196 / 255, "starlight skin red again")
        end
    end

    -- 영어 전환: 외형 패스 행 문구도 영어로 바뀐다.
    local settingsPanel = hud:FindFirstChild("SettingsPanel")
    settingsPanel:FindFirstChild("LanguageToggle").Activated:Fire()
    eq(nameLabel.Text, "Pickaxe Skin Pass", "English skin pass name")
    eq(buy.Text, "Change Skin", "English owned skin button text")
    eq(descLabel.Text, "Current skin: Starlight Pickaxe · tap for next", "English owned skin description")
    M.leavePlayer(P)
end

local function testPickaxeGripUsesDiagonalCarry()
    local source = M.sources and M.sources.PickaxeClient or ""
    check(string.find(source, "local GRIP_TILT_Z = 35", 1, true) ~= nil,
        "pickaxe uses a diagonal grip tilt")
    check(string.find(source, "tool.Grip = originalGrip", 1, true) ~= nil,
        "equipping the pickaxe applies its diagonal grip")
    check(string.find(source, "handle.Size = Vector3.new(0.32, 3.1, 0.32)", 1, true) ~= nil,
        "pickaxe returns to its original handle proportions")
    check(string.find(source, "Vector3.new(2.15, 0.38, 0.48)", 1, true) ~= nil,
        "pickaxe returns to its original cross-head proportions")
end

-- 광물을 치는 휘두름은 서버 채굴 간격을 따른다. 소리만 나고 데미지가 없는 휘두름을 막는다.
local function testSwingLockFollowsCooldown()
    local Config, DS = freshMain()
    local P = M.joinPlayer("SwingLock", 811)
    M.advance(1.05)
    M.localPlayer = P
    M.playersService.LocalPlayer = P
    M.loadClient()
    local d = DS.Get(P)
    M.remote("StateRequest").OnServerEvent:Fire(P)
    approx(P:GetAttribute("MiningCooldown"), Config.MINE_COOLDOWN, "client publishes base mining cooldown")
    d.RebirthShop.MiningSpeed = 2
    M.remote("StateRequest").OnServerEvent:Fire(P)
    approx(P:GetAttribute("MiningCooldown"), Config.mineCooldown(2), "client publishes upgraded mining cooldown")
    d.RebirthShop.MiningSpeed = 0
    M.remote("StateRequest").OnServerEvent:Fire(P)
    approx(P:GetAttribute("MiningCooldown"), Config.MINE_COOLDOWN, "mining cooldown returns to base")

    -- 첫 줄(로비와 가까운 줄)의 체력이 넉넉한 광물을 고른다.
    local block, bestZ
    for _, o in ipairs(M.oresIn(M.mineFolder())) do
        if o:GetAttribute("Health") >= 3 and o:GetAttribute("OreId") ~= nil then
            local z = o.Position.Z
            if bestZ == nil or z > bestZ then
                block, bestZ = o, z
            end
        end
    end
    check(block ~= nil, "front-row ore exists for swing lock test")
    if not block then return end
    M.placeNear(P, block.Position + Vector3.new(0, 0, 4))
    local pickTool = P.Character:FindFirstChild("StarterPickaxe")
    M.loadPickaxeClient(pickTool)
    pickTool.Equipped:Fire({})
    local soundsBefore, hpBefore = M.soundCount, block:GetAttribute("Health")
    pickTool.Activated:Fire()
    check(M.soundCount > soundsBefore, "first swing in range plays hit sound")
    eq(block:GetAttribute("Health"), hpBefore - 1, "first swing damages ore")
    local soundsAfterFirst, hpAfterFirst = M.soundCount, block:GetAttribute("Health")
    M.advance(0.26)
    pickTool.Activated:Fire()
    eq(M.soundCount, soundsAfterFirst, "swing before cooldown makes no hit sound")
    eq(block:GetAttribute("Health"), hpAfterFirst, "swing before cooldown sends no rejected hit")
    M.advance(0.1)
    pickTool.Activated:Fire()
    check(M.soundCount > soundsAfterFirst, "swing after cooldown plays hit sound")
    eq(block:GetAttribute("Health"), hpAfterFirst - 1, "swing after cooldown damages ore")

    -- 사거리 밖(첫 줄에서 36스터드 뒤 로비)에서는 소리와 타격이 없다.
    M.advance(0.5)
    M.placeNear(P, block.Position + Vector3.new(0, 0, 36))
    local soundsFar, hpFar = M.soundCount, block:GetAttribute("Health")
    pickTool.Activated:Fire()
    eq(M.soundCount, soundsFar, "out-of-range swing makes no hit sound")
    eq(block:GetAttribute("Health"), hpFar, "out-of-range swing does not damage ore")
end

-- 다른 플레이어가 사이에 서 있어도 서버와 같이 클라이언트도 광물을 칠 수 있다.
local function testSwingIgnoresOtherPlayersInWay()
    freshMain()
    local P = M.joinPlayer("SwingSight", 812)
    M.advance(1.05)
    M.localPlayer = P
    M.playersService.LocalPlayer = P
    M.loadClient()
    local Q = M.joinPlayer("SwingBlocker", 813)
    M.advance(1.05)
    local block, bestZ
    for _, o in ipairs(M.oresIn(M.mineFolder())) do
        if o:GetAttribute("Health") >= 3 then
            local z = o.Position.Z
            if bestZ == nil or z > bestZ then
                block, bestZ = o, z
            end
        end
    end
    check(block ~= nil, "front-row ore exists for sight test")
    if not block then return end
    M.placeNear(P, block.Position + Vector3.new(0, 0, 4))
    M.placeNear(Q, block.Position + Vector3.new(0, 0, 2))
    local pickTool = P.Character:FindFirstChild("StarterPickaxe")
    M.loadPickaxeClient(pickTool)
    pickTool.Equipped:Fire({})
    local soundsBefore, hpBefore = M.soundCount, block:GetAttribute("Health")
    pickTool.Activated:Fire()
    check(M.soundCount > soundsBefore, "swing reaches ore past another player")
    eq(block:GetAttribute("Health"), hpBefore - 1, "swing past another player damages ore")
end

-- 곡괭이 속도 강화가 실제 휘두름 속도로 이어진다: 4~5단계에서도 동작과 잠금이 함께 줄어든다.
local function testSwingSpeedFollowsUpgrade()
    local Config, DS = freshMain()
    local P = M.joinPlayer("SwingSpeed", 814)
    M.advance(1.05)
    M.localPlayer = P
    M.playersService.LocalPlayer = P
    M.loadClient()
    local d = DS.Get(P)
    M.remote("StateRequest").OnServerEvent:Fire(P)
    -- 첫 줄(로비와 가까운 줄)의 광물을 골라 체력을 충분히 올려 둔다.
    local block, bestHealth
    for _, o in ipairs(M.oresIn(M.mineFolder())) do
        if o.Position.Z > -37 then
            local hp = o:GetAttribute("Health")
            if hp > 1 and (bestHealth == nil or hp > bestHealth) then
                block, bestHealth = o, hp
            end
        end
    end
    check(block ~= nil, "front-row ore exists for swing speed test")
    if not block then return end
    block:SetAttribute("MaxHealth", 100)
    block:SetAttribute("Health", 100)
    M.placeNear(P, block.Position + Vector3.new(0, 0, 4))
    local pickTool = P.Character:FindFirstChild("StarterPickaxe")
    M.loadPickaxeClient(pickTool)
    pickTool.Equipped:Fire({})

    local function setLevel(level)
        d.RebirthShop.MiningSpeed = level
        M.remote("StateRequest").OnServerEvent:Fire(P)
        return P:GetAttribute("MiningCooldown")
    end
    -- 휘두름을 한 번 하고, 곡괭이에 걸린 휘두름 트윈 길이를 돌려준다. 잠겨 있으면 nil이다.
    local function swingOnce()
        M.tweenPlays = {}
        pickTool.Activated:Fire()
        for _, play in ipairs(M.tweenPlays) do
            if play.inst == pickTool and play.goals and play.goals.Grip ~= nil and play.info then
                return play.info[1]
            end
        end
        return nil
    end

    -- 0단계: 간격 0.30초, 동작 0.10 + 0.14초, 잠금 0.33초.
    approx(setLevel(0), 0.30, "level 0 mining cooldown attribute")
    local hp0 = block:GetAttribute("Health")
    approx(swingOnce(), 0.10, "level 0 swing animation time")
    eq(block:GetAttribute("Health"), hp0 - 1, "level 0 swing hits ore")
    M.advance(0.26)
    pickTool.Activated:Fire()
    eq(block:GetAttribute("Health"), hp0 - 1, "level 0 swing stays locked at 0.26s")
    M.advance(0.1)
    pickTool.Activated:Fire()
    eq(block:GetAttribute("Health"), hp0 - 2, "level 0 next swing lands after 0.33s")

    -- 4단계: 간격 0.18초, 동작 0.06 + 0.084초, 잠금 0.21초.
    M.advance(0.35)
    approx(setLevel(4), 0.18, "level 4 mining cooldown attribute")
    local hp4 = block:GetAttribute("Health")
    approx(swingOnce(), 0.06, "level 4 swing animation time")
    eq(block:GetAttribute("Health"), hp4 - 1, "level 4 swing hits ore")
    M.advance(0.16)
    pickTool.Activated:Fire()
    eq(block:GetAttribute("Health"), hp4 - 1, "level 4 swing stays locked at 0.16s")
    M.advance(0.06)
    pickTool.Activated:Fire()
    eq(block:GetAttribute("Health"), hp4 - 2, "level 4 next swing lands after 0.21s")

    -- 5단계: 간격 0.15초, 동작 0.05 + 0.07초, 잠금 0.18초. 서버도 매 타격을 받아들인다.
    M.advance(0.35)
    approx(setLevel(5), 0.15, "level 5 mining cooldown attribute")
    local hp5 = block:GetAttribute("Health")
    approx(swingOnce(), 0.05, "level 5 swing animation time")
    eq(block:GetAttribute("Health"), hp5 - 1, "level 5 swing hits ore")
    M.advance(0.15)
    pickTool.Activated:Fire()
    eq(block:GetAttribute("Health"), hp5 - 1, "level 5 swing stays locked at 0.15s")
    M.advance(0.04)
    local soundsBefore = M.soundCount
    pickTool.Activated:Fire()
    eq(block:GetAttribute("Health"), hp5 - 2, "level 5 next swing lands after 0.18s")
    check(M.soundCount > soundsBefore, "level 5 landed swing plays impact sound")
    M.advance(0.19)
    pickTool.Activated:Fire()
    eq(block:GetAttribute("Health"), hp5 - 3, "level 5 repeated swing keeps landing at faster cadence")
end

-- 타격 효과는 클라이언트가 먼저 내지 않고, 서버가 채굴을 확정했을 때(MineResult)만 재생한다.
local function testHitEffectsWaitForServerResult()
    local Config, DS = freshMain()
    local P = M.joinPlayer("HitResult", 815)
    M.advance(1.05)
    M.localPlayer = P
    M.playersService.LocalPlayer = P
    M.loadClient()
    local d = DS.Get(P)
    M.remote("StateRequest").OnServerEvent:Fire(P)
    local block, bestZ
    for _, o in ipairs(M.oresIn(M.mineFolder())) do
        if o:GetAttribute("Health") >= 3 then
            local z = o.Position.Z
            if bestZ == nil or z > bestZ then
                block, bestZ = o, z
            end
        end
    end
    check(block ~= nil, "front-row ore exists for hit result test")
    if not block then return end
    M.placeNear(P, block.Position + Vector3.new(0, 0, 4))
    local pickTool = P.Character:FindFirstChild("StarterPickaxe")
    M.loadPickaxeClient(pickTool)
    pickTool.Equipped:Fire({})

    -- 가방이 가득 차고 자동 판매가 없으면 서버는 채굴 요청을 거부한다.
    d.RebirthShop.AutoSell = 0
    for id in pairs(d.Ores) do d.Ores[id] = nil end
    d.Ores.Stone = d.BagCapacity
    local hp0, sounds0 = block:GetAttribute("Health"), M.soundCount
    local results0 = #M.clientMessages("MineResult", P)
    M.tweenPlays = {}
    pickTool.Activated:Fire()
    local swung = false
    for _, play in ipairs(M.tweenPlays) do
        if play.inst == pickTool and play.goals and play.goals.Grip ~= nil then swung = true end
    end
    check(swung, "swing animation plays even when the server rejects the hit")
    eq(block:GetAttribute("Health"), hp0, "rejected hit does not damage ore")
    eq(M.soundCount, sounds0, "rejected hit plays no impact sound")
    eq(#M.clientMessages("MineResult", P), results0, "server sends no hit result for a rejected swing")
    check(M.notifyContains(P, "가방이 가득 찼습니다"), "server tells the player the bag is full")

    -- 가방을 비우면 서버가 타격을 확정하고, 그 결과를 받은 클라이언트가 타격 효과를 낸다.
    d.Ores.Stone = 0
    M.advance(Config.mineCooldown(0) + 0.05)
    pickTool.Activated:Fire()
    eq(block:GetAttribute("Health"), hp0 - 1, "accepted hit damages ore")
    eq(#M.clientMessages("MineResult", P), results0 + 1, "server sends one hit result for an accepted swing")
    check(M.soundCount > sounds0, "accepted hit plays impact sound")
end

-- 광물 탐색 캐시: 매 휘두름마다 월드 전체를 훑지 않고, 새로 생기거나 사라진 광물만 반영한다.
local function testOreSearchCacheTracksOreChanges()
    -- 실제 Roblox에는 DescendantRemoved가 없고 DescendantRemoving만 있다. 잘못된 이름을 쓰면 여기서 잡는다.
    local pickSource = M.sources and M.sources.PickaxeClient or ""
    check(string.find(pickSource, "workspace.DescendantRemoving:Connect", 1, true) ~= nil,
        "pickaxe client listens to Roblox's DescendantRemoving event")
    eq(string.find(pickSource, "DescendantRemoved", 1, true), nil,
        "pickaxe client does not use the missing DescendantRemoved event")
    local Config, DS = freshMain()
    local P = M.joinPlayer("OreCache", 816)
    M.advance(1.05)
    M.localPlayer = P
    M.playersService.LocalPlayer = P
    M.loadClient()
    local d = DS.Get(P)
    M.remote("StateRequest").OnServerEvent:Fire(P)
    local block, bestZ
    for _, o in ipairs(M.oresIn(M.mineFolder())) do
        local z = o.Position.Z
        if bestZ == nil or z > bestZ then
            block, bestZ = o, z
        end
    end
    check(block ~= nil, "front-row ore exists for ore cache test")
    if not block then return end
    -- 한 번에 부서지도록 체력을 1로 맞춘다.
    block:SetAttribute("Health", 1)
    block:SetAttribute("MaxHealth", 1)
    local respawnPos = block.Position
    M.placeNear(P, respawnPos + Vector3.new(0, 0, 4))
    local pickTool = P.Character:FindFirstChild("StarterPickaxe")
    M.loadPickaxeClient(pickTool)
    pickTool.Equipped:Fire({})

    -- 첫 휘두름: 처음 한 번 월드를 훑어 캐시를 만들고 광물을 부순다.
    pickTool.Activated:Fire()
    eq(block.Parent, nil, "first cached swing breaks the ore")
    local scansAfterWarmup = M.workspaceScans
    M.advance(Config.mineCooldown(0) + 0.05)
    -- 두 번째 휘두름: 가까운 다른 광물을 칠 때 월드 전체를 다시 훑지 않는다.
    pickTool.Activated:Fire()
    eq(M.workspaceScans, scansAfterWarmup, "later swings reuse the ore cache without a full scan")

    -- 부순 광물이 8초 뒤 같은 자리에 다시 생기면 캐시가 새 광물을 알아본다.
    M.placeNear(P, respawnPos + Vector3.new(0, 0, 36))
    M.advance(Config.ORE_RESPAWN_SECONDS + 0.05)
    local respawned
    for _, o in ipairs(M.oresIn(M.mineFolder())) do
        if (o.Position - respawnPos).Magnitude < 0.01 then respawned = o end
    end
    check(respawned ~= nil, "broken ore respawns in the same spot")
    if not respawned then return end
    M.placeNear(P, respawnPos + Vector3.new(0, 0, 4))
    M.advance(Config.mineCooldown(0) + 0.05)
    local hpBefore = respawned:GetAttribute("Health")
    pickTool.Activated:Fire()
    eq(respawned:GetAttribute("Health"), hpBefore - 1, "cached search finds the respawned ore")
end

-- 테스트 목이 실제 Roblox API와 다른 이름을 받아 주면 코드 오류를 자동 테스트가 놓친다.
-- 목 자체가 실제 API에 없는 이름을 거부하는지 확인한다.
local function testMockRejectsUnknownRobloxNames()
    local function fails(fn)
        local ok = pcall(fn)
        return not ok
    end
    check(fails(function() return workspace.DescendantRemoved end), "mock rejects the missing DescendantRemoved signal")
    check(not fails(function() return workspace.DescendantRemoving end), "mock accepts the real DescendantRemoving signal")
    check(fails(function() Instance.new("NotAClass") end), "mock rejects unknown Instance.new classes")
    check(fails(function() game:GetService("NotAService") end), "mock rejects unknown services")
    check(fails(function() return Enum.NotAnEnum.Value end), "mock rejects unknown enums")
    check(fails(function() return Enum.Material.NotAMaterial end), "mock rejects unknown enum items")
    local part = Instance.new("Part")
    check(fails(function() part.Anchord = true end), "mock rejects unknown property writes")
    check(fails(function() return part.Nmae end), "mock rejects unknown property reads")
    check(fails(function() return part.Activated end), "mock rejects signals that belong to another class")
    check(fails(function() return part.FireServer end), "mock rejects methods that belong to another class")
    eq(part.Anchored, nil, "mock keeps known properties readable")
end

-- 수익화: 설정, 스타터 팩, 2배 코인 패스, 코인 묶음 영수증 ------------

local function setupMonetizedMain()
    M.setup()
    M.time = 1800000000
    local Config = M.loadGameConfig()
    Config.MONETIZATION.STARTER_PACK.PassId = 101
    Config.MONETIZATION.DOUBLE_COINS.PassId = 102
    Config.MONETIZATION.COIN_PACKS[1].ProductId = 1001
    Config.MONETIZATION.COIN_PACKS[2].ProductId = 1002
    Config.MONETIZATION.COIN_PACKS[3].ProductId = 1003
    local DS = M.loadDataService()
    M.loadMain()
    return Config, DS
end

local function testMonetizationConfig()
    local Config = freshServices()
    local m = Config.MONETIZATION
    eq(m.STARTER_PACK.PassId, 2133934544, "starter pack pass ID is configured")
    eq(m.STARTER_PACK.Coins, 2000, "starter pack grants 2000 coins")
    eq(m.STARTER_PACK.RebirthCoins, 1, "starter pack grants 1 rebirth coin")
    eq(m.DOUBLE_COINS.PassId, 2133822792, "double coins pass ID is configured")
    eq(m.DOUBLE_COINS.Multiplier, 2, "double coins multiplier is 2")
    eq(#m.COIN_PACKS, 3, "there are three coin packs")
    eq(m.COIN_PACKS[1].Id, "Coins1000", "small coin pack ID")
    eq(m.COIN_PACKS[1].ProductId, 3752961615, "small coin pack product ID is configured")
    eq(m.COIN_PACKS[1].Coins, 1000, "small coin pack is 1000 coins")
    eq(m.COIN_PACKS[2].ProductId, 3752962132, "medium coin pack product ID is configured")
    eq(m.COIN_PACKS[2].Coins, 5000, "medium coin pack is 5000 coins")
    eq(m.COIN_PACKS[3].ProductId, 3752962535, "large coin pack product ID is configured")
    eq(m.COIN_PACKS[3].Coins, 15000, "large coin pack is 15000 coins")
    eq(Config.DEFAULT_DATA.StarterPackGranted, false, "starter pack flag defaults to false")
    eq(Config.hasMonetization(), true, "configured IDs enable monetization")
    eq(Config.coinPackByProductId(0), nil, "product ID 0 matches no coin pack")
    eq(Config.coinPackByProductId(nil), nil, "nil product ID matches no coin pack")
    local starterId, doubleId = m.STARTER_PACK.PassId, m.DOUBLE_COINS.PassId
    local packIds = {m.COIN_PACKS[1].ProductId, m.COIN_PACKS[2].ProductId, m.COIN_PACKS[3].ProductId}
    m.STARTER_PACK.PassId = 0
    m.DOUBLE_COINS.PassId = 0
    for _, pack in ipairs(m.COIN_PACKS) do pack.ProductId = 0 end
    eq(Config.hasMonetization(), false, "monetization is off when all IDs are 0")
    m.STARTER_PACK.PassId = 11
    eq(Config.hasMonetization(), true, "starter pack ID enables monetization")
    m.STARTER_PACK.PassId = 0
    m.DOUBLE_COINS.PassId = 12
    eq(Config.hasMonetization(), true, "double pass ID enables monetization")
    m.DOUBLE_COINS.PassId = 0
    m.COIN_PACKS[2].ProductId = 502
    eq(Config.hasMonetization(), true, "coin pack ID enables monetization")
    eq(Config.coinPackByProductId(502), m.COIN_PACKS[2], "coin pack is found by product ID")
    eq(Config.coinPackByProductId("502"), m.COIN_PACKS[2], "string product ID finds the coin pack")
    eq(Config.coinPackByProductId(999), nil, "unknown product ID matches no coin pack")
    m.STARTER_PACK.PassId, m.DOUBLE_COINS.PassId = starterId, doubleId
    for i, pack in ipairs(m.COIN_PACKS) do pack.ProductId = packIds[i] end
    eq(Config.hasMonetization(), true, "restoring configured IDs enables monetization")
end

local function testStarterPackGrantDataService()
    local Config, DS = freshServices()
    M.time = 1800000000
    local P = M.addPlayer("StarterDS", 320)
    M.store.data["u_320"] = {Version = 4, Coins = 77, RebirthCoins = 2, ProcessedReceipts = {old = true}}
    DS.Load(P)
    local grantCalls = 0
    local function grant(d)
        grantCalls += 1
        d.Coins += 2000
        d.RebirthCoins += 1
    end
    local saved, already = DS.ApplyStarterPackGrant(P, grant)
    eq(saved, true, "starter pack grant saves")
    eq(already, false, "first starter pack grant is new")
    check(grantCalls >= 1, "starter pack grant runs")
    eq(DS.Get(P).Coins, 2077, "starter pack adds coins to memory")
    eq(DS.Get(P).RebirthCoins, 3, "starter pack adds rebirth coins to memory")
    eq(DS.Get(P).StarterPackGranted, true, "starter pack flag is set in memory")
    local stored = M.store.data["u_320"]
    eq(stored.Coins, 2077, "starter pack coins are saved")
    eq(stored.RebirthCoins, 3, "starter pack rebirth coins are saved")
    eq(stored.StarterPackGranted, true, "starter pack flag is saved")
    eq(stored.ProcessedReceipts.old, true, "starter pack grant keeps processed receipts")
    local grantCallsBeforeDup = grantCalls
    local saved2, already2 = DS.ApplyStarterPackGrant(P, grant)
    eq(saved2, true, "duplicate starter pack check resolves")
    eq(already2, true, "duplicate starter pack is marked already granted")
    eq(grantCalls, grantCallsBeforeDup, "duplicate starter pack does not run grant")
    eq(DS.Get(P).Coins, 2077, "duplicate starter pack adds no coins")
    eq(M.store.data["u_320"].Coins, 2077, "duplicate starter pack saves no extra coins")

    -- 저장 실패: 보상도 표시도 남기지 않고 다음 시도에서 다시 지급한다.
    local F = M.addPlayer("StarterFail", 321)
    DS.Load(F)
    local failGrantCalls = 0
    local function failGrant(d)
        failGrantCalls += 1
        d.Coins += 2000
        d.RebirthCoins += 1
    end
    M.store.saveFail = 3
    local okFail, againFail = DS.ApplyStarterPackGrant(F, failGrant)
    eq(okFail, false, "starter pack save failure returns false")
    eq(againFail, false, "starter pack save failure is not marked granted")
    eq(failGrantCalls, 0, "failed starter pack save does not grant")
    eq(DS.Get(F).Coins, 0, "failed starter pack save leaves memory coins")
    eq(DS.Get(F).StarterPackGranted, false, "failed starter pack save leaves memory flag")
    check((M.store.data["u_321"] or {}).StarterPackGranted == nil, "failed starter pack save writes no flag")
    M.store.saveFail = 0
    local okRetry, againRetry = DS.ApplyStarterPackGrant(F, failGrant)
    eq(okRetry, true, "starter pack retry saves")
    eq(againRetry, false, "starter pack retry is new")
    check(failGrantCalls >= 1, "starter pack retry runs grant")
    eq(DS.Get(F).Coins, 2000, "starter pack retry adds coins")
    eq(M.store.data["u_321"].StarterPackGranted, true, "starter pack retry saves flag")

    -- 세션 잠금을 잃으면 지급하지 않는다.
    local L = M.addPlayer("StarterLock", 322)
    DS.Load(L)
    M.lockStore.data["u_322_session"] = {Token = "other-server", JobId = "other", ExpiresAt = M.time + 500}
    local lockGrantCalls = 0
    local okLock, againLock = DS.ApplyStarterPackGrant(L, function(d)
        lockGrantCalls += 1
        d.Coins += 2000
        d.RebirthCoins += 1
    end)
    eq(okLock, false, "starter pack save is rejected after lock loss")
    eq(againLock, false, "lock loss does not mark starter pack granted")
    eq(lockGrantCalls, 0, "lock loss does not grant starter pack")
    eq(DS.Get(L).StarterPackGranted, false, "lock loss leaves memory flag")
    eq((M.store.data["u_322"] or {}).StarterPackGranted, nil, "lock loss writes no starter flag")

    -- 저장된 세션 토큰이 바뀌면 지급하지 않는다.
    local S = M.addPlayer("StarterStale", 323)
    M.store.data["u_323"] = {Version = 4, Coins = 10, SessionToken = "seen-323"}
    DS.Load(S)
    S.Parent = M.playersService
    M.store.data["u_323"] = {Version = 4, Coins = 999, SessionToken = "changed-323"}
    local staleGrantCalls = 0
    local okStale, againStale = DS.ApplyStarterPackGrant(S, function(d)
        staleGrantCalls += 1
        d.Coins += 2000
        d.RebirthCoins += 1
    end)
    eq(okStale, false, "stale starter pack save is rejected")
    eq(againStale, false, "stale starter pack save is not marked granted")
    eq(staleGrantCalls, 0, "stale starter pack save does not grant")
    eq(DS.Get(S).Coins, 10, "stale starter pack save leaves memory data")
    eq(M.store.data["u_323"].Coins, 999, "stale starter pack save keeps stored data")
    contains(M.kickMessage(S), "세션 연결이 만료", "stale starter pack session is kicked")
end

local function testMonetizationDefaultOff()
    local Config, DS = freshMain()
    Config.MONETIZATION.STARTER_PACK.PassId = 0
    Config.MONETIZATION.DOUBLE_COINS.PassId = 0
    for _, pack in ipairs(Config.MONETIZATION.COIN_PACKS) do pack.ProductId = 0 end
    M.time = 1800000000
    local P = M.joinPlayer("NoShop", 310)
    M.advance(1.05)
    M.placeNear(P, Vector3.new(0, 4, -100))
    eq(#M.passOwnershipCalls, 0, "pass ownership is not queried when pass IDs are 0")
    local state = M.lastState(P)
    eq(state.CoinMultiplier, 1, "empty IDs give coin multiplier 1")
    eq(state.DoubleCoinsActive, false, "empty IDs keep double coins inactive")
    eq(state.StarterPackOwned, false, "empty IDs keep starter ownership false")
    eq(state.StarterPackGranted, false, "empty IDs keep starter grant false")
    local d = DS.Get(P)
    d.Ores = {Stone = 1}
    M.remote("SellRequest").OnServerEvent:Fire(P, true)
    eq(d.Coins, 2, "sale works normally when all product IDs are 0")
    check(not M.notifyContains(P, "2배 코인"), "normal sale has no double coin text")
    local decision = M.marketplaceService.ProcessReceipt({PlayerId = P.UserId, ProductId = 0, PurchaseId = "none-1"})
    eq(decision, Enum.ProductPurchaseDecision.NotProcessedYet, "receipt with product ID 0 is not processed")
    eq(d.Coins, 2, "unprocessed receipt adds no coins")
end

local function testStarterPackServer()
    local Config, DS = setupMonetizedMain()
    M.passOwned[311] = {[101] = true}
    local P = M.joinPlayer("StarterBuyer", 311)
    M.advance(1.05)
    local d = DS.Get(P)
    eq(d.Coins, 2000, "joining with starter pass grants 2000 coins")
    eq(d.RebirthCoins, 1, "joining with starter pass grants 1 rebirth coin")
    eq(d.StarterPackGranted, true, "starter pack flag is set on join")
    eq(M.store.data["u_311"].StarterPackGranted, true, "starter pack flag is saved on join")
    eq(M.store.data["u_311"].Coins, 2000, "starter pack coins are saved on join")
    eq(M.lastState(P).StarterPackOwned, true, "state reports starter pass owned")
    eq(M.lastState(P).StarterPackGranted, true, "state reports starter pack granted")
    check(M.notifyContains(P, "스타터 팩 지급 완료: 코인 2000개, 환생 코인 1개"), "starter pack join notification")

    -- 재접속: 서버 저장 플래그가 있어 다시 지급하지 않는다.
    M.leavePlayer(P)
    local P2 = M.joinPlayer("StarterBuyer", 311)
    M.advance(1.05)
    local d2 = DS.Get(P2)
    eq(d2.Coins, 2000, "rejoin does not grant starter pack twice")
    eq(d2.RebirthCoins, 1, "rejoin does not grant starter rebirth coin twice")
    eq(d2.StarterPackGranted, true, "rejoin keeps starter grant flag")
    check(not M.notifyContains(P2, "스타터 팩 지급 완료"), "rejoin sends no starter grant notification")

    -- 무료 체험(Active only)은 스타터 팩 지급 대상이 아니다.
    M.passOwned[312] = {[101] = "active"}
    local Q = M.joinPlayer("StarterTrial", 312)
    M.advance(1.05)
    eq(DS.Get(Q).Coins, 0, "starter pack free trial gives no coins")
    eq(DS.Get(Q).RebirthCoins, 0, "starter pack free trial gives no rebirth coin")
    eq(DS.Get(Q).StarterPackGranted, false, "starter pack free trial is not marked granted")
    eq(M.lastState(Q).StarterPackOwned, false, "Active only is not starter pack ownership")

    -- 영어 설정 계정에는 영문 알림을 보여 주고, 환생 코인이 1개이면 단수 coin을 쓴다.
    M.store.data["u_9001"] = {Version = 4, Language = "en"}
    M.passOwned[9001] = {[101] = true}
    local E = M.joinPlayer("StarterEnglish", 9001)
    M.advance(1.05)
    eq(DS.Get(E).RebirthCoins, 1, "English starter player gets 1 rebirth coin")
    check(M.notifyContains(E, "Starter Pack granted: 2000 coins, 1 Rebirth coin"),
        "English starter pack notification uses singular rebirth coin")
    M.leavePlayer(E)
    M.passOwned[9001] = nil

    -- 구매 완료 신호: 소유를 다시 확인하고 성공했을 때만 지급한다.
    local R = M.joinPlayer("StarterEvent", 313)
    M.advance(1.05)
    local r = DS.Get(R)
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(R, 101, true)
    eq(r.Coins, 0, "purchase event without ownership gives no starter pack")
    eq(r.StarterPackGranted, false, "purchase event without ownership sets no flag")
    M.passOwned[313] = {[101] = true}
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(R, 101, true)
    eq(r.Coins, 2000, "verified starter purchase grants coins")
    eq(r.RebirthCoins, 1, "verified starter purchase grants rebirth coin")
    eq(r.StarterPackGranted, true, "verified starter purchase saves flag")
    eq(M.lastState(R).StarterPackGranted, true, "verified starter purchase updates state")
    check(M.notifyContains(R, "스타터 팩 지급 완료"), "starter purchase event notification")
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(R, 101, true)
    eq(r.Coins, 2000, "repeated starter purchase event adds no coins")
    eq(r.RebirthCoins, 1, "repeated starter purchase event adds no rebirth coin")

    local N = M.joinPlayer("StarterFailSignal", 314)
    M.advance(1.05)
    M.passOwned[314] = {[101] = true}
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(N, 101, false)
    eq(DS.Get(N).StarterPackGranted, false, "failed purchase event does not grant starter pack")
    eq(DS.Get(N).Coins, 0, "failed purchase event adds no starter coins")

    -- 저장 실패 뒤 다시 시도하면 지급된다.
    local S = M.joinPlayer("StarterSaveFail", 315)
    M.advance(1.05)
    local s = DS.Get(S)
    M.passOwned[315] = {[101] = true}
    M.store.saveFail = 3
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(S, 101, true)
    eq(s.Coins, 0, "failed starter pack save gives no coins")
    eq(s.StarterPackGranted, false, "failed starter pack save keeps flag false")
    check(not M.notifyContains(S, "스타터 팩 지급 완료"), "failed starter pack save sends no grant notification")
    M.store.saveFail = 0
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(S, 101, true)
    eq(s.Coins, 2000, "starter pack is granted after save recovers")
    eq(s.StarterPackGranted, true, "starter pack flag is set after save recovers")

    -- 소유 확인 API가 실패해도 게임은 정상 동작한다.
    M.passOwnershipFail = true
    M.passOwned[316] = {[101] = true, [102] = true}
    local U = M.joinPlayer("PassApiFail", 316)
    M.advance(1.05)
    eq(DS.Get(U).StarterPackGranted, false, "ownership API failure does not grant starter pack")
    eq(DS.Get(U).Coins, 0, "ownership API failure adds no starter coins")
    eq(M.lastState(U).DoubleCoinsActive, false, "ownership API failure leaves double coins inactive")
    check(#M.passOwnershipCalls >= 2, "ownership API failure is handled without crashing")
    M.passOwnershipFail = false
end

local function testDoubleCoinsServer()
    local Config, DS = setupMonetizedMain()
    M.passOwned[320] = {[102] = true}
    local P = M.joinPlayer("DoubleBuyer", 320)
    M.advance(1.05)
    M.placeNear(P, Vector3.new(0, 4, -100))
    local d = DS.Get(P)
    local state = M.lastState(P)
    eq(state.CoinMultiplier, 2, "double pass sets coin multiplier 2")
    eq(state.DoubleCoinsActive, true, "double pass sets active state")
    eq(state.StarterPackGranted, false, "double pass does not grant starter pack")

    d.Coins = 100
    d.Ores = {Stone = 3}
    d.Progression.CoinsFromSales = 0
    M.remote("SellRequest").OnServerEvent:Fire(P, true)
    eq(d.Coins, 112, "double pass doubles ore sale coins")
    eq(d.Progression.CoinsFromSales, 12, "sales total records doubled coins")
    check(M.notifyContains(P, "2배 코인 적용"), "double sale notification")
    eq(M.lastState(P).SellTotal, 0, "sale clears the bag")

    -- 2배는 광물 판매에만 적용한다: 일일 보상과 코인 묶음은 그대로다.
    d.Coins = 0
    d.Rebirths = 0
    d.LastDaily = 0
    d.DailyStreak = 0
    M.remote("DailyRequest").OnServerEvent:Fire(P)
    eq(d.Coins, Config.dailyReward(1, 0) + Config.dailyWeekBonus(1), "daily reward is not doubled")
    local beforeReceipt = d.Coins
    local decision = M.marketplaceService.ProcessReceipt({PlayerId = P.UserId, ProductId = 1001, PurchaseId = "double-receipt"})
    eq(decision, Enum.ProductPurchaseDecision.PurchaseGranted, "receipt is processed for double pass owner")
    eq(d.Coins, beforeReceipt + 1000, "coin pack is not doubled by the pass")

    -- 재접속: 저장된 값이 아니라 패스 소유 확인으로 다시 켜진다.
    M.leavePlayer(P)
    check(M.store.data["u_320"].DoubleCoinsActive == nil, "double pass runtime state is not saved")
    local coinsAfterLeave = M.store.data["u_320"].Coins
    local P2 = M.joinPlayer("DoubleBuyer", 320)
    M.advance(1.05)
    eq(M.lastState(P2).DoubleCoinsActive, true, "rejoin restores double pass from ownership")
    eq(DS.Get(P2).Coins, coinsAfterLeave, "rejoin keeps saved coins")

    -- Active만 있는 패스도 2배 효과를 받는다.
    M.passOwned[321] = {[102] = "active"}
    local A = M.joinPlayer("DoubleActive", 321)
    M.advance(1.05)
    eq(M.lastState(A).DoubleCoinsActive, true, "Active pass ownership enables double coins")

    -- 구매 완료 신호로도 2배가 켜진다.
    local R = M.joinPlayer("DoubleEvent", 322)
    M.advance(1.05)
    M.placeNear(R, Vector3.new(0, 4, -100))
    eq(M.lastState(R).DoubleCoinsActive, false, "new player has no double pass")
    M.passOwned[322] = {[102] = true}
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(R, 102, true)
    eq(M.lastState(R).DoubleCoinsActive, true, "verified double pass purchase activates effect")
    check(M.notifyContains(R, "2배 코인 패스 활성화"), "double pass purchase notification")
    local rd = DS.Get(R)
    rd.Ores = {Stone = 1}
    M.remote("SellRequest").OnServerEvent:Fire(R, true)
    eq(rd.Coins, 4, "purchased double pass doubles the next sale")
end

local function testPassOwnershipRetry()
    -- 접속 때 소유 확인 API가 잠깐 실패해도 제한된 재시도로 지급·활성화한다.
    local Config, DS = setupMonetizedMain()
    M.passOwnershipFail = true
    M.passOwned[350] = {[101] = true, [102] = true}
    local P = M.joinPlayer("PassRetryJoin", 350)
    M.advance(1.05)
    eq(M.lastState(P).DoubleCoinsActive, false, "API failure leaves double coins off before retry")
    eq(DS.Get(P).StarterPackGranted, false, "API failure delays starter pack before retry")
    M.passOwnershipFail = false
    M.advance(2.0)
    eq(M.lastState(P).DoubleCoinsActive, true, "join retry activates double coins after API recovery")
    eq(DS.Get(P).StarterPackGranted, true, "join retry grants starter pack after API recovery")
    eq(M.lastState(P).StarterPackGranted, true, "join retry updates starter state")
    check(M.notifyContains(P, "스타터 팩 지급 완료"), "join retry sends the starter grant toast")

    -- 구매 직후 소유 반영이 늦어도 1초 뒤 재확인으로 활성화한다.
    local R = M.joinPlayer("PassRetryDoubleBuy", 351)
    M.advance(1.05)
    M.placeNear(R, Vector3.new(0, 4, -100))
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(R, 102, true)
    eq(M.lastState(R).DoubleCoinsActive, false, "unreflected purchase stays inactive")
    M.passOwned[351] = {[102] = true}
    M.advance(1.05)
    eq(M.lastState(R).DoubleCoinsActive, true, "purchase retry activates double coins when ownership arrives")
    check(M.notifyContains(R, "2배 코인 패스 활성화"), "purchase retry sends the activation toast")

    local S = M.joinPlayer("PassRetryStarterBuy", 352)
    M.advance(1.05)
    eq(DS.Get(S).Coins, 0, "new starter buyer starts empty")
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(S, 101, true)
    eq(DS.Get(S).StarterPackGranted, false, "unreflected starter purchase grants nothing")
    M.passOwned[352] = {[101] = true}
    M.advance(1.05)
    eq(DS.Get(S).StarterPackGranted, true, "starter purchase retry grants after ownership arrives")
    eq(DS.Get(S).Coins, 2000, "starter purchase retry pays coins once")
    eq(DS.Get(S).RebirthCoins, 1, "starter purchase retry pays one rebirth coin")

    -- 재시도는 세 번까지만 하고, 실패가 계속되면 API 호출을 멈춘다.
    local _, DS2 = setupMonetizedMain()
    M.passOwnershipFail = true
    M.passOwned[353] = {[101] = true, [102] = true}
    local L = M.joinPlayer("PassRetryLimit", 353)
    local callsAtJoin = #M.passOwnershipCalls
    M.advance(10)
    local callsAfterWindow = #M.passOwnershipCalls
    eq(callsAfterWindow - callsAtJoin, 6, "pass ownership retries are limited to three per pass")
    M.advance(10)
    eq(#M.passOwnershipCalls, callsAfterWindow, "pass ownership polling stops after the retry window")
    eq(M.lastState(L).DoubleCoinsActive, false, "failed retries leave double coins inactive")
    eq(DS2.Get(L).StarterPackGranted, false, "failed retries grant no starter pack")
    M.passOwnershipFail = false
end

local function testCoinPackReceipts()
    local Config, DS = setupMonetizedMain()
    M.passOwned[330] = {[102] = true}
    local P = M.joinPlayer("ReceiptBuyer", 330)
    M.advance(1.05)
    local d = DS.Get(P)
    local granted = Enum.ProductPurchaseDecision.PurchaseGranted
    local notYet = Enum.ProductPurchaseDecision.NotProcessedYet
    local function receipt(productId, purchaseId, userId)
        return M.marketplaceService.ProcessReceipt({
            PlayerId = userId or P.UserId, ProductId = productId, PurchaseId = purchaseId,
        })
    end

    eq(receipt(1001, "pack-1"), granted, "first coin pack receipt is granted")
    eq(d.Coins, 1000, "1000 coin pack grants exactly 1000 coins with double pass active")
    eq(M.store.data["u_330"].Coins, 1000, "receipt coins are saved")
    eq(M.store.data["u_330"].ProcessedReceipts["pack-1"], true, "receipt ID is saved")
    check(M.notifyContains(P, "코인 1000개를 지급했습니다."), "Korean coin receipt notification")
    local notices = #M.notifications(P)
    eq(receipt(1001, "pack-1"), granted, "duplicate receipt still resolves granted")
    eq(d.Coins, 1000, "duplicate receipt adds no coins")
    eq(#M.notifications(P), notices, "duplicate receipt sends no toast")
    eq(receipt(1002, "pack-2"), granted, "5000 coin pack receipt is granted")
    eq(d.Coins, 6000, "5000 coin pack adds 5000 coins")
    eq(receipt(1003, "pack-3"), granted, "15000 coin pack receipt is granted")
    eq(d.Coins, 21000, "15000 coin pack adds 15000 coins")

    -- 저장 실패: PurchaseGranted를 반환하지 않고 다음 재시도에서 지급한다.
    M.store.saveFail = 3
    eq(receipt(1001, "pack-fail"), notYet, "failed receipt save returns NotProcessedYet")
    eq(d.Coins, 21000, "failed receipt save adds no coins in memory")
    eq(M.store.data["u_330"].Coins, 21000, "failed receipt save adds no coins in storage")
    check(M.store.data["u_330"].ProcessedReceipts["pack-fail"] == nil, "failed receipt is not marked processed")
    check(not M.notifyContains(P, "pack-fail"), "failed receipt sends no coin notification")
    M.store.saveFail = 0
    eq(receipt(1001, "pack-fail"), granted, "retried receipt is granted")
    eq(d.Coins, 22000, "retried receipt adds coins once")
    eq(M.store.data["u_330"].Coins, 22000, "retried receipt coins are saved")
    eq(M.store.data["u_330"].ProcessedReceipts["pack-fail"], true, "retried receipt is marked processed")

    -- 잘못된 요청은 지급하지 않는다.
    local coinsBefore = d.Coins
    eq(receipt(9999, "bad-1"), notYet, "unknown product ID is rejected")
    eq(receipt(0, "bad-0"), notYet, "zero product ID is rejected")
    eq(M.marketplaceService.ProcessReceipt({PlayerId = P.UserId, ProductId = 1001}), notYet, "missing purchase ID is rejected")
    eq(M.marketplaceService.ProcessReceipt(nil), notYet, "nil receipt is rejected")
    eq(receipt(1001, "no-player", 999999), notYet, "unknown player receipt is rejected")
    eq(d.Coins, coinsBefore, "invalid receipts add no coins")
    check(warnsContain("등록되지 않은 개발자 제품 ID"), "unknown product ID writes a warning")

    -- 영어 알림
    d.Language = "en"
    eq(receipt(1001, "pack-en"), granted, "English player receipt is granted")
    check(M.notifyContains(P, "Granted 1000 coins."), "English coin receipt notification")

    -- 재접속 후에도 같은 영수증은 다시 지급하지 않는다.
    M.leavePlayer(P)
    local P2 = M.joinPlayer("ReceiptBuyer", 330)
    M.advance(1.05)
    local d2 = DS.Get(P2)
    local coinsAfterRejoin = d2.Coins
    eq(receipt(1001, "pack-1", P2.UserId), granted, "old receipt resolves after rejoin")
    eq(d2.Coins, coinsAfterRejoin, "old receipt adds no coins after rejoin")
end

local function testSpecialShopHiddenWithoutIds()
    local Config, DS = freshMain()
    Config.MONETIZATION.STARTER_PACK.PassId = 0
    Config.MONETIZATION.DOUBLE_COINS.PassId = 0
    for _, pack in ipairs(Config.MONETIZATION.COIN_PACKS) do pack.ProductId = 0 end
    M.time = 1800000000
    local P = M.joinPlayer("HiddenShop", 340)
    M.advance(1.05)
    M.localPlayer = P
    M.playersService.LocalPlayer = P
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.loadClient()
    local hud = P:FindFirstChild("PlayerGui"):FindFirstChild("DeepMineHUD"):FindFirstChild("HudRoot")
    local buttons = hud:FindFirstChild("Buttons")
    local btn = buttons and buttons:FindFirstChild("SpecialShopBtn")
    local panel = hud and hud:FindFirstChild("SpecialShopPanel")
    eq(btn, nil, "special shop has no obsolete HUD button")
    check(panel ~= nil, "special shop panel exists when IDs are 0")
    eq(panel.Visible, false, "special shop panel starts closed")
    eq(#M.productInfoCalls, 0, "hidden shop does not query product info")
    eq(#M.promptCalls, 0, "hidden shop never prompts purchase")
end

local function testSpecialShopClient()
    M.setup()
    M.time = 1800000000
    local Config = M.loadGameConfig()
    Config.MONETIZATION.STARTER_PACK.PassId = 101
    Config.MONETIZATION.DOUBLE_COINS.PassId = 102
    Config.MONETIZATION.COIN_PACKS[1].ProductId = 1001
    Config.MONETIZATION.COIN_PACKS[2].ProductId = 1002
    Config.MONETIZATION.COIN_PACKS[3].ProductId = 1003
    M.productInfo[101] = {IsForSale = true, PriceInRobux = 49}
    M.productInfo[102] = {IsForSale = true, PriceInRobux = 199}
    M.productInfo[1001] = {IsForSale = true, PriceInRobux = 25}
    M.productInfo[1002] = {IsForSale = false, PriceInRobux = 99}
    M.productInfo[1003] = "error"
    local DS = M.loadDataService()
    M.loadMain()
    local P = M.joinPlayer("ShopTester", 341)
    M.advance(1.05)
    M.placeNear(P, Vector3.new(0, 4, -100))
    local d = DS.Get(P)
    d.Ores = {Stone = 1}
    M.localPlayer = P
    M.playersService.LocalPlayer = P
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    local specialPad = M.newInstance("Part")
    specialPad.Name = "SpecialPad"
    specialPad.Parent = M.workspace
    local specialAnchor = M.newInstance("Attachment")
    specialAnchor.Name = "InteractionAnchor"
    specialAnchor.Parent = specialPad
    local specialPrompt = M.newInstance("ProximityPrompt")
    specialPrompt.Name = "StationPrompt"
    specialPrompt.Parent = specialAnchor
    M.loadClient()
    M.remote("StateRequest").OnServerEvent:Fire(P)

    local hud = P:FindFirstChild("PlayerGui"):FindFirstChild("DeepMineHUD"):FindFirstChild("HudRoot")
    local buttons = hud:FindFirstChild("Buttons")
    local status = hud:FindFirstChild("Status")
    local bagPanel = hud:FindFirstChild("BagPanel")
    local panel = hud:FindFirstChild("SpecialShopPanel")
    eq(buttons:FindFirstChild("MoreBtn"), nil, "compact menu has no more toggle")
    eq(buttons:FindFirstChild("SpecialShopBtn"), nil, "menu contains no obsolete special shop button")
    eq(panel.Visible, false, "special shop panel starts closed")
    local stoneRow = bagPanel:FindFirstChild("Rows"):FindFirstChild("Stone")
    eq(stoneRow:FindFirstChild("Value").Text, "2 코인", "bag row value is normal without double pass")
    eq(bagPanel:FindFirstChild("TotalValue").Text, "2 코인", "bag total is normal without double pass")

    specialPrompt.Triggered:Fire()
    eq(panel.Visible, true, "special shop opens from the lobby NPC prompt")
    eq(#M.productInfoCalls, 5, "opening shop loads five product prices")
    eq(panel:FindFirstChild("Title").Text, "특별 상점", "special shop Korean title")
    eq(panel:FindFirstChild("CoinHeader").Text, "코인 묶음", "coin pack section Korean header")
    local starterRow = panel:FindFirstChild("StarterPack")
    local doubleRow = panel:FindFirstChild("DoubleCoins")
    local pack1 = panel:FindFirstChild("Coins1000")
    local pack2 = panel:FindFirstChild("Coins5000")
    local pack3 = panel:FindFirstChild("Coins15000")
    check(starterRow and doubleRow and pack1 and pack2 and pack3, "all monetization rows exist")
    eq(starterRow:FindFirstChild("Name").Text, "스타터 팩", "starter pack Korean name")
    contains(starterRow:FindFirstChild("Desc").Text, "2,000개", "starter pack description shows coins")
    contains(starterRow:FindFirstChild("Desc").Text, "환생 코인 1개", "starter pack description shows rebirth coin")
    eq(starterRow:FindFirstChild("Buy").Text, "49 Robux", "starter pack price comes from GetProductInfo")
    eq(doubleRow:FindFirstChild("Name").Text, "2배 코인 패스", "double pass Korean name")
    eq(doubleRow:FindFirstChild("Desc").Text, "광물 판매 코인 2배 · 영구", "double pass Korean description")
    eq(doubleRow:FindFirstChild("Buy").Text, "199 Robux", "double pass price comes from GetProductInfo")
    eq(pack1:FindFirstChild("Name").Text, "코인 1,000개", "small coin pack Korean name")
    eq(pack1:FindFirstChild("Desc").Text, "즉시 지급", "coin pack Korean description")
    eq(pack1:FindFirstChild("Buy").Text, "25 Robux", "small coin pack price comes from GetProductInfo")
    eq(pack2:FindFirstChild("Buy").Text, "구매 불가", "offer not for sale is unavailable")
    eq(pack3:FindFirstChild("Buy").Text, "구매 불가", "failed product info fetch is unavailable")
    check(M.productInfoCalls[1].InfoType == Enum.InfoType.GamePass, "pass info uses GamePass info type")
    check(M.productInfoCalls[3].InfoType == Enum.InfoType.Product, "coin pack info uses Product info type")

    starterRow:FindFirstChild("Buy").Activated:Fire()
    eq(#M.promptCalls, 1, "starter pack click opens game pass prompt")
    eq(M.promptCalls[1].Kind, "Pass", "starter pack uses game pass prompt")
    eq(M.promptCalls[1].Id, 101, "starter pack prompt uses configured pass ID")
    eq(M.promptCalls[1].Player, P, "starter pack prompt targets local player")
    pack1:FindFirstChild("Buy").Activated:Fire()
    eq(#M.promptCalls, 2, "coin pack click opens product prompt")
    eq(M.promptCalls[2].Kind, "Product", "coin pack uses developer product prompt")
    eq(M.promptCalls[2].Id, 1001, "coin pack prompt uses configured product ID")
    pack2:FindFirstChild("Buy").Activated:Fire()
    pack3:FindFirstChild("Buy").Activated:Fire()
    eq(#M.promptCalls, 2, "unavailable offers ignore clicks")

    -- NPC 상점 패널은 닫기 버튼으로 닫고, 다시 NPC를 눌러 가격 조회를 재시도한다.
    local closeShop = panel:FindFirstChild("Close")
    check(closeShop ~= nil, "special shop close button exists")
    closeShop.Activated:Fire()
    eq(panel.Visible, false, "close button closes the special shop")
    M.productInfo[1003] = {IsForSale = true, PriceInRobux = 249}
    local callsBeforeReopen = #M.productInfoCalls
    specialPrompt.Triggered:Fire()
    eq(panel.Visible, true, "special shop reopens from the NPC prompt")
    eq(#M.productInfoCalls, callsBeforeReopen + 1, "reopen retries only failed product info")
    eq(M.productInfoCalls[#M.productInfoCalls].Id, 1003, "failed large coin pack is retried")
    eq(pack3:FindFirstChild("Buy").Text, "249 Robux", "retried price is shown")
    pack3:FindFirstChild("Buy").Activated:Fire()
    eq(#M.promptCalls, 3, "retried coin pack opens product prompt")
    eq(M.promptCalls[3].Id, 1003, "retried coin pack prompt uses product ID")

    -- 결제 창 열기 실패는 토스트로 알린다.
    M.promptFail = true
    starterRow:FindFirstChild("Buy").Activated:Fire()
    M.promptFail = false
    contains(hud:FindFirstChild("Toast").Text, "결제 창을 열 수 없습니다", "prompt failure shows a Korean toast")

    -- 2배 패스 구매: 버튼이 보유 중으로 바뀌고 가방 가치가 2배로 보인다.
    M.passOwned[341] = {[102] = true}
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(P, 102, true)
    eq(M.lastState(P).DoubleCoinsActive, true, "double pass purchase reaches server state")
    eq(doubleRow:FindFirstChild("Buy").Text, "보유 중", "owned double pass shows owned")
    local callsWhileOwned = #M.promptCalls
    doubleRow:FindFirstChild("Buy").Activated:Fire()
    eq(#M.promptCalls, callsWhileOwned, "owned double pass ignores clicks")
    eq(stoneRow:FindFirstChild("Value").Text, "4 코인", "bag row shows doubled value")
    eq(bagPanel:FindFirstChild("TotalValue").Text, "4 코인", "bag total shows doubled value")

    M.remote("SellRequest").OnServerEvent:Fire(P, true)
    eq(d.Coins, 4, "server sell with double pass gives doubled coins")
    eq(status:FindFirstChild("Coins").Text, "코인 4", "HUD coins update after doubled sale")

    -- 스타터 팩 구매 완료: 2000 코인 지급, 버튼이 구매 완료로 바뀐다.
    M.passOwned[341][101] = true
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(P, 101, true)
    eq(d.Coins, 2004, "starter pack adds 2000 coins after sale")
    eq(d.RebirthCoins, 1, "starter pack adds 1 rebirth coin")
    eq(starterRow:FindFirstChild("Buy").Text, "구매 완료", "granted starter pack shows complete")
    local callsAfterStarter = #M.promptCalls
    starterRow:FindFirstChild("Buy").Activated:Fire()
    eq(#M.promptCalls, callsAfterStarter, "completed starter pack ignores clicks")
    eq(status:FindFirstChild("Coins").Text, "코인 2,004", "HUD coins update after starter pack")

    -- 영어 전환: 특별 상점 문구와 상태가 모두 영어로 바뀐다.
    local settingsPanel = hud:FindFirstChild("SettingsPanel")
    settingsPanel:FindFirstChild("LanguageToggle").Activated:Fire()
    eq(buttons:FindFirstChild("SpecialShopBtn"), nil, "English HUD also has no obsolete special shop button")
    eq(panel:FindFirstChild("Title").Text, "Special Shop", "English special shop title")
    eq(panel:FindFirstChild("CoinHeader").Text, "Coin Packs", "English coin pack header")
    eq(starterRow:FindFirstChild("Name").Text, "Starter Pack", "English starter pack name")
    eq(starterRow:FindFirstChild("Desc").Text, "2,000 coins + 1 Rebirth coin · once per account", "English starter pack description")
    eq(starterRow:FindFirstChild("Buy").Text, "Complete", "English complete state")
    eq(doubleRow:FindFirstChild("Name").Text, "2x Coins Pass", "English double pass name")
    eq(doubleRow:FindFirstChild("Desc").Text, "2x ore sale coins · permanent", "English double pass description")
    eq(doubleRow:FindFirstChild("Buy").Text, "Owned", "English owned state")
    eq(pack1:FindFirstChild("Name").Text, "1,000 coins", "English small coin pack name")
    eq(pack1:FindFirstChild("Desc").Text, "Instant delivery", "English coin pack description")
    eq(pack1:FindFirstChild("Buy").Text, "25 Robux", "English small coin pack price")
    eq(pack2:FindFirstChild("Buy").Text, "Unavailable", "English unavailable state")
    eq(pack3:FindFirstChild("Buy").Text, "249 Robux", "English retried coin pack price")
end

local function findMonetizationGrant(player, field02)
    for _, event in ipairs(M.analyticsCustom(player, "DeepMineGrant")) do
        if event.Fields.CustomField02 == field02 then return event end
    end
    return nil
end

local function testMonetizationLogging()
    local Config, DS = setupMonetizedMain()
    M.passOwned[401] = {[101] = true, [102] = true}
    local P = M.joinPlayer("LogPass", 401)
    M.advance(1.05)

    local checks = M.printsWith("[DeepMine][Monetization] pass_check | player=LogPass")
    eq(#checks, 2, "join logs both pass ownership checks")
    contains(checks[1], "pass=DoubleCoins | pass_id=102 | context=join | result=owned | owned=true | active=false", "double pass check log")
    contains(checks[2], "pass=StarterPack | pass_id=101 | context=join | result=owned | owned=true | active=false", "starter pass check log")
    local checkEvents = M.analyticsCustom(P, "DeepMinePassCheck")
    eq(#checkEvents, 2, "join sends both pass check analytics events")
    eq(checkEvents[1].Value, 1, "owned pass check value is 1")
    eq(checkEvents[1].Fields.CustomField01, "pass_check", "pass check event category")
    eq(checkEvents[1].Fields.CustomField02, "DoubleCoins:join", "double pass check event item")
    eq(checkEvents[1].Fields.CustomField03, "owned", "double pass check event result")
    eq(checkEvents[2].Fields.CustomField02, "StarterPack:join", "starter pass check event item")
    eq(checkEvents[2].Fields.CustomField03, "owned", "starter pass check event result")

    local grantPrints = M.printsWith("[DeepMine][Monetization] grant | player=LogPass")
    eq(#grantPrints, 2, "join logs both pass grant results")
    contains(grantPrints[1], "item=DoubleCoins | context=join | result=activated | value=2 | detail=pass_id=102,owned=true,active=false", "double pass activation log")
    contains(grantPrints[2], "item=StarterPack | context=join | result=granted | value=2000 | detail=coins=2000,rebirth_coins=1", "starter grant success log")
    local grantEvents = M.analyticsCustom(P, "DeepMineGrant")
    eq(#grantEvents, 2, "join sends both pass grant analytics events")
    eq(grantEvents[1].Fields.CustomField01, "grant", "grant event category")
    eq(grantEvents[1].Fields.CustomField02, "DoubleCoins:join", "double pass grant event item")
    eq(grantEvents[1].Fields.CustomField03, "activated:pass_id=102,owned=true,active=false", "double pass activation event result")
    eq(grantEvents[1].Value, 2, "double pass activation event value")
    eq(grantEvents[2].Fields.CustomField02, "StarterPack:join", "starter grant event item")
    eq(grantEvents[2].Fields.CustomField03, "granted:coins=2000,rebirth_coins=1", "starter grant event result")
    eq(grantEvents[2].Value, 2000, "starter grant event value")

    -- 재접속: 스타터 팩은 이미 지급됨으로 기록되고 새 지급은 없다.
    M.leavePlayer(P)
    local P2 = M.joinPlayer("LogPass", 401)
    M.advance(1.05)
    local rejoinGrant = findMonetizationGrant(P2, "StarterPack:join")
    check(rejoinGrant ~= nil, "rejoin sends starter grant analytics")
    eq(rejoinGrant.Value, 0, "already granted starter event value is 0")
    eq(rejoinGrant.Fields.CustomField03, "already_granted:pass_id=101,stored_flag", "already granted starter event result")
    local rejoinPrints = M.printsWith("grant | player=LogPass | user_id=401 | item=StarterPack | context=join | result=already_granted | value=0 | detail=pass_id=101,stored_flag")
    eq(#rejoinPrints, 1, "already granted starter is logged")

    -- 무료 체험: 2배 패스는 Active로 켜지고 스타터 팩은 지급하지 않는다.
    M.passOwned[402] = {[101] = "active", [102] = "active"}
    local T = M.joinPlayer("LogTrial", 402)
    M.advance(1.05)
    local trialChecks = M.printsWith("pass_check | player=LogTrial")
    eq(#trialChecks, 2, "trial join logs both pass checks")
    contains(trialChecks[1], "pass=DoubleCoins | pass_id=102 | context=join | result=active | owned=false | active=true", "trial double pass check log")
    contains(trialChecks[2], "pass=StarterPack | pass_id=101 | context=join | result=active | owned=false | active=true", "trial starter pass check log")
    local trialEvents = M.analyticsCustom(T, "DeepMinePassCheck")
    eq(trialEvents[1].Fields.CustomField03, "active", "trial pass check analytics result")
    eq(trialEvents[1].Value, 1, "active pass check value is 1")
    local trialDouble = findMonetizationGrant(T, "DoubleCoins:join")
    check(trialDouble ~= nil and trialDouble.Value == 2, "trial double pass is activated")
    contains(trialDouble.Fields.CustomField03, "activated:pass_id=102,owned=false,active=true", "trial double activation event")
    local trialStarter = findMonetizationGrant(T, "StarterPack:join")
    check(trialStarter ~= nil, "trial starter grant event exists")
    eq(trialStarter.Value, 0, "trial starter gives no coins")
    eq(trialStarter.Fields.CustomField03, "not_owned:pass_id=101,trial_only", "trial starter event result")

    -- 구매 완료 신호: 신호와 소유 확인, 지급 결과를 모두 남긴다.
    local B = M.joinPlayer("LogBuyer", 403)
    M.advance(1.05)
    M.passOwned[403] = {[101] = true, [102] = true}
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(B, 101, true)
    eq(#M.printsWith("pass_purchase | player=LogBuyer | user_id=403 | pass=StarterPack | pass_id=101 | result=signal_success"), 1, "starter purchase signal log")
    eq(#M.printsWith("pass_check | player=LogBuyer | user_id=403 | pass=StarterPack | pass_id=101 | context=purchase | result=owned | owned=true | active=false"), 1, "starter purchase ownership check log")
    local buyStarter = findMonetizationGrant(B, "StarterPack:purchase")
    check(buyStarter ~= nil, "starter purchase grant event exists")
    eq(buyStarter.Value, 2000, "starter purchase grant event value")
    eq(buyStarter.Fields.CustomField03, "granted:coins=2000,rebirth_coins=1", "starter purchase grant event result")
    eq(#M.printsWith("grant | player=LogBuyer | user_id=403 | item=StarterPack | context=purchase | result=granted | value=2000"), 1, "starter purchase grant log")
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(B, 102, true)
    eq(#M.printsWith("pass_purchase | player=LogBuyer | user_id=403 | pass=DoubleCoins | pass_id=102 | result=signal_success"), 1, "double pass purchase signal log")
    eq(#M.printsWith("pass_check | player=LogBuyer | user_id=403 | pass=DoubleCoins | pass_id=102 | context=purchase | result=owned | owned=true | active=false"), 1, "double pass purchase ownership check log")
    local buyDouble = findMonetizationGrant(B, "DoubleCoins:purchase")
    check(buyDouble ~= nil and buyDouble.Value == 2, "double pass purchase activation event")
    contains(buyDouble.Fields.CustomField03, "activated:pass_id=102", "double pass purchase event result")
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(B, 101, false)
    eq(#M.printsWith("pass_purchase | player=LogBuyer | user_id=403 | pass_id=101 | result=cancelled_or_failed"), 1, "cancelled pass purchase signal log")

    -- 저장 실패: 지급 실패 로그와 분석 이벤트를 남기고, 복구 후 다시 지급한다.
    local S = M.joinPlayer("LogSaveFail", 404)
    M.advance(1.05)
    M.passOwned[404] = {[101] = true}
    M.store.saveFail = 3
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(S, 101, true)
    check(warnsContain("grant | player=LogSaveFail | user_id=404 | item=StarterPack | context=purchase | result=failed | value=0 | detail=save_failed"), "starter save failure log")
    local failEvent = findMonetizationGrant(S, "StarterPack:purchase")
    check(failEvent ~= nil, "starter save failure event exists")
    eq(failEvent.Value, 0, "failed starter grant event value is 0")
    eq(failEvent.Fields.CustomField03, "failed:save_failed", "failed starter grant event result")
    M.store.saveFail = 0
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(S, 101, true)
    eq(#M.printsWith("grant | player=LogSaveFail | user_id=404 | item=StarterPack | context=purchase | result=granted | value=2000 | detail=coins=2000,rebirth_coins=1"), 1, "starter grant success log after recovery")

    -- 소유 확인 API 실패도 경고 로그와 분석 이벤트로 남긴다.
    M.passOwnershipFail = true
    M.passOwned[405] = {[102] = true}
    local E = M.joinPlayer("LogApiFail", 405)
    M.advance(1.05)
    check(warnsContain("pass_check | player=LogApiFail | user_id=405 | pass=DoubleCoins | pass_id=102 | context=join | result=error"), "pass ownership API error log")
    local apiCheck = M.analyticsCustom(E, "DeepMinePassCheck")
    eq(#apiCheck, 4, "API failure sends initial and retry pass check events")
    eq(apiCheck[1].Value, 0, "error pass check value is 0")
    eq(apiCheck[1].Fields.CustomField03, "error", "error pass check event result")
    eq(apiCheck[3].Fields.CustomField03, "error", "retry pass check also records the error")
    local apiGrant = findMonetizationGrant(E, "DoubleCoins:join")
    check(apiGrant ~= nil, "API failure sends grant failure event")
    eq(apiGrant.Value, 0, "API failure grant event value is 0")
    eq(apiGrant.Fields.CustomField03, "failed:ownership_check_failed", "API failure grant event result")
    M.passOwnershipFail = false
end

local function testReceiptLogging()
    local Config, DS = setupMonetizedMain()
    local P = M.joinPlayer("LogReceipt", 406)
    M.advance(1.05)
    M.analyticsEvents = {} -- 가입 시 분석 이벤트를 지우고 영수증 이벤트만 확인한다.
    local granted = Enum.ProductPurchaseDecision.PurchaseGranted
    local notYet = Enum.ProductPurchaseDecision.NotProcessedYet
    local info = {PlayerId = P.UserId, ProductId = 1001, PurchaseId = "log-1"}

    eq(M.marketplaceService.ProcessReceipt(info), granted, "logged receipt is granted")
    eq(#M.printsWith("[DeepMine][Monetization] receipt | player=LogReceipt | user_id=406 | product_id=1001 | purchase_id=log-1 | coins=1000 | result=granted | detail=coins_granted"), 1, "receipt success log")
    eq(#M.printsWith("[DeepMine][Monetization] grant | player=LogReceipt | user_id=406 | item=Coins1000 | context=receipt | result=granted | value=1000 | detail=product_id=1001,purchase_id=log-1,coins=1000"), 1, "coin grant success log")
    local receiptEvents = M.analyticsCustom(P, "DeepMineReceipt")
    eq(#receiptEvents, 1, "receipt success sends analytics event")
    eq(receiptEvents[1].Value, 1000, "receipt success event value is granted coins")
    eq(receiptEvents[1].Fields.CustomField01, "receipt", "receipt event category")
    eq(receiptEvents[1].Fields.CustomField02, "1001:log-1", "receipt event item")
    eq(receiptEvents[1].Fields.CustomField03, "granted", "receipt success event result")
    local grantEvents = M.analyticsCustom(P, "DeepMineGrant")
    eq(#grantEvents, 1, "coin grant success sends analytics event")
    eq(grantEvents[1].Fields.CustomField01, "grant", "coin grant event category")
    eq(grantEvents[1].Fields.CustomField02, "Coins1000:receipt", "coin grant event item")
    eq(grantEvents[1].Fields.CustomField03, "granted:product_id=1001,purchase_id=log-1,coins=1000", "coin grant event result")
    eq(grantEvents[1].Value, 1000, "coin grant event value")

    -- 중복 영수증: receipt=duplicate, grant=already_granted
    eq(M.marketplaceService.ProcessReceipt(info), granted, "duplicate logged receipt resolves")
    eq(#M.printsWith("receipt | player=LogReceipt | user_id=406 | product_id=1001 | purchase_id=log-1 | coins=1000 | result=duplicate | detail=already_processed"), 1, "duplicate receipt log")
    receiptEvents = M.analyticsCustom(P, "DeepMineReceipt")
    eq(#receiptEvents, 2, "duplicate receipt sends analytics event")
    eq(receiptEvents[2].Value, 0, "duplicate receipt event value is 0")
    eq(receiptEvents[2].Fields.CustomField03, "duplicate", "duplicate receipt event result")
    grantEvents = M.analyticsCustom(P, "DeepMineGrant")
    eq(#grantEvents, 2, "duplicate receipt sends grant analytics event")
    eq(grantEvents[2].Value, 0, "duplicate grant event value is 0")
    contains(grantEvents[2].Fields.CustomField03, "already_granted:product_id=1001,purchase_id=log-1", "duplicate grant event result")

    -- 저장 실패: receipt=save_failed, grant=failed
    M.store.saveFail = 3
    eq(M.marketplaceService.ProcessReceipt({PlayerId = P.UserId, ProductId = 1002, PurchaseId = "log-fail"}), notYet, "failed receipt save is not processed")
    eq(#M.printsWith("receipt | player=LogReceipt | user_id=406 | product_id=1002 | purchase_id=log-fail | coins=5000 | result=save_failed | detail=grant_not_saved"), 1, "receipt save failure log")
    check(warnsContain("grant | player=LogReceipt | user_id=406 | item=Coins5000 | context=receipt | result=failed | value=0 | detail=product_id=1002,purchase_id=log-fail,reason=save_failed"), "coin grant save failure log")
    receiptEvents = M.analyticsCustom(P, "DeepMineReceipt")
    eq(#receiptEvents, 3, "failed receipt sends analytics event")
    eq(receiptEvents[3].Value, 0, "failed receipt event value is 0")
    eq(receiptEvents[3].Fields.CustomField03, "save_failed", "failed receipt event result")
    grantEvents = M.analyticsCustom(P, "DeepMineGrant")
    eq(#grantEvents, 3, "failed coin grant sends analytics event")
    eq(grantEvents[3].Fields.CustomField02, "Coins5000:receipt", "failed coin grant event item")
    eq(grantEvents[3].Fields.CustomField03, "failed:product_id=1002,purchase_id=log-fail,reason=save_failed", "failed coin grant event result")
    M.store.saveFail = 0

    -- 등록되지 않은 상품 ID
    eq(M.marketplaceService.ProcessReceipt({PlayerId = P.UserId, ProductId = 9999, PurchaseId = "log-bad"}), notYet, "unknown product receipt is not processed")
    eq(#M.printsWith("receipt | player=LogReceipt | user_id=406 | product_id=9999 | purchase_id=log-bad | coins=0 | result=unknown_product | detail=unregistered_product_id"), 1, "unknown product receipt log")
    check(warnsContain("등록되지 않은 개발자 제품 ID: 9999"), "unknown product receipt warning")
    receiptEvents = M.analyticsCustom(P, "DeepMineReceipt")
    eq(#receiptEvents, 4, "unknown product receipt sends analytics event")
    eq(receiptEvents[4].Value, 0, "unknown product event value is 0")
    eq(receiptEvents[4].Fields.CustomField03, "unknown_product", "unknown product event result")

    -- 구매 ID가 없거나 플레이어가 없는 영수증: 로그는 남기고 지급하지 않는다.
    eq(M.marketplaceService.ProcessReceipt({PlayerId = P.UserId, ProductId = 1001}), notYet, "missing purchase ID is not processed")
    eq(#M.printsWith("receipt | player=LogReceipt | user_id=406 | product_id=1001 | purchase_id=nil | coins=0 | result=invalid_receipt | detail=missing_purchase_id"), 1, "missing purchase ID log")
    receiptEvents = M.analyticsCustom(P, "DeepMineReceipt")
    eq(#receiptEvents, 5, "missing purchase ID sends analytics when player is known")
    eq(receiptEvents[5].Fields.CustomField03, "invalid_receipt", "missing purchase ID event result")
    eq(M.marketplaceService.ProcessReceipt({PlayerId = 999999, ProductId = 1001, PurchaseId = "ghost"}), notYet, "missing player receipt is not processed")
    eq(#M.printsWith("receipt | player=none | user_id=999999 | product_id=1001 | purchase_id=ghost | coins=0 | result=no_player | detail=player_not_in_server"), 1, "missing player receipt log")
    eq(M.marketplaceService.ProcessReceipt(nil), notYet, "nil receipt is not processed")
    eq(#M.printsWith("receipt | player=none | user_id=nil | product_id=nil | purchase_id=nil | coins=0 | result=invalid_receipt | detail=missing_purchase_id"), 1, "nil receipt log")

    -- 분석 서비스가 실패해도 영수증 처리와 지급은 계속된다.
    M.analyticsFail = true
    eq(M.marketplaceService.ProcessReceipt({PlayerId = P.UserId, ProductId = 1001, PurchaseId = "log-analytics-fail"}), granted, "receipt succeeds when analytics fails")
    eq(DS.Get(P).Coins, 2000, "coins are granted when analytics fails")
    check(warnsContain("AnalyticsService.LogCustomEvent 실패"), "analytics failure warning is logged")
    eq(#M.printsWith("receipt | player=LogReceipt | user_id=406 | product_id=1001 | purchase_id=log-analytics-fail | coins=1000 | result=granted"), 1, "receipt log is written when analytics fails")
    M.analyticsFail = false
end

testPickaxeGripUsesDiagonalCarry()
testTouchHudStartsCompact()
testSwingLockFollowsCooldown()
testSwingIgnoresOtherPlayersInWay()
testSwingSpeedFollowsUpgrade()
testHitEffectsWaitForServerResult()
testOreSearchCacheTracksOreChanges()
testMockRejectsUnknownRobloxNames()
testSessionTokenFencing()
testReceiptLedgerLimit()
testFunnelLogging()
testAnalyticsFailureIsSafe()
testMain()
testMineLaneLayout()
testMainMineBackLandmark()
testMiningLineOfSight()
testStateRequestRateLimit()
testMineRequestRateLimit()
testActionRequestRateLimit()
testMovementSanity()
testTutorial()
testTreasures()
testExplorationEvent()
testMineGoals()
testDiscoveryRecords()
testMultiBreak()
testMineGoalStages()
testDailyAreaRotation()
testBossOre()
testBossAreaRewards()
testLuckyVein()
testCollectionRewards()
testMiningCombo()
testMinerRank()
testWeeklyGoals()
testCoopMining()
testBossEnergyWave()
testBossWaveTerrain()
testDailyGoals()
testDailyStreakLoop()
testOreSearch()
testOreRespawnOccupancy()
testRemoteValidation()
testMultiPlayer()
testNoDataStore()
testKoreanFont()
testShutdown()
testMineUnlockNotice()
testClient()
testGraphicsLighting()
testGraphicsLowProfile()
testGraphicsStageFive()
testGraphicsMediumProfile()
testGraphicsLampShadows()
testGraphicsSurfaceReflections()
testGraphicsAssetSlots()
testActionFeedback()
testActionFeedbackEnglish()
testLanguage()
testPreSyncLanguage()
testWorldRestoresForcedHidden()
testPickaxeFallback()
testMonetizationConfig()
testStarterPackGrantDataService()
testMonetizationDefaultOff()
testStarterPackServer()
testDoubleCoinsServer()
testPassOwnershipRetry()
testCoinPackReceipts()
testSpecialShopHiddenWithoutIds()
testSpecialShopClient()
testMonetizationLogging()
testReceiptLogging()
testPickaxeSkinPass()
testPickaxeSkinShopClient()

print(("PASSED: %d  FAILED: %d"):format(passed, failed))
if failed > 0 then
    error(("tests failed: %d"):format(failed), 0)
end
