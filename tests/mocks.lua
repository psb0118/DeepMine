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
    CoreGuiType = { Backpack = true },
    KeyCode = { One = true, Two = true, Three = true, Four = true, Five = true },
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
    Folder = true, Frame = true, Highlight = true, ScrollingFrame = true,
    IntValue = true, MaterialVariant = true, Part = true, ParticleEmitter = true, PointLight = true, SpotLight = true, ProximityPrompt = true,
    ScreenGui = true, Sky = true, Sound = true, SpawnLocation = true, SurfaceAppearance = true, SurfaceGui = true, TextButton = true,
    TextLabel = true, UICorner = true, UIGradient = true, UIPadding = true, UIScale = true,
    UISizeConstraint = true, UIStroke = true, WedgePart = true, WeldConstraint = true,
}
local VALID_SERVICES = {
    AnalyticsService = true, DataStoreService = true, Debris = true, HttpService = true, StarterGui = true,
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
    UserInputService = { InputBegan = true },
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
    ScrollingFrame = extendProps(GUI_PROPS, { "CanvasSize", "CanvasPosition", "ScrollBarThickness", "ScrollingDirection" }),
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
    StarterGui = { SetCoreGuiEnabled = true },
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
function InstanceMethods:SetCoreGuiEnabled(coreType, enabled)
    M.coreGuiEnabled = M.coreGuiEnabled or {}
    M.coreGuiEnabled[coreType and coreType.Name or tostring(coreType)] = enabled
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
    M.starterGui = gameObj:GetService("StarterGui")
    M.coreGuiEnabled = {}
    M.userInputService = gameObj:GetService("UserInputService")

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
