-- Deep Mine: 플레이어 데이터 저장/불러오기
local DataStoreService = game:GetService("DataStoreService")
local Config = require(game:GetService("ReplicatedStorage").Modules.GameConfig)

-- Studio API 접근이 꺼져 있거나 게시하지 않은 로컬 파일이면 여기서 오류가 난다.
-- 이때는 모듈이 멈추지 않게 저장소를 비워 두고, 플레이 중에는 저장하지 않는다(sessionOnly).
local store
local storeError
do
    local ok, result = pcall(function()
        return DataStoreService:GetDataStore(Config.DATASTORE_NAME)
    end)
    if ok then
        store = result
    else
        storeError = tostring(result)
        warn(("[DeepMine] 데이터 저장소를 열지 못했습니다: %s"):format(storeError))
    end
end
local DataService = {}
local cache = {}
local sessionOnly = {} -- DataStore를 쓸 수 없어 저장하지 않는 플레이어
local saving = {}
local RETRY_ATTEMPTS = 3

local function defaults()
    local d = Config.DEFAULT_DATA
    return {
        Version = Config.DATA_VERSION,
        Coins = d.Coins, PickaxePower = d.PickaxePower, BagCapacity = d.BagCapacity,
        Ores = {}, Rebirths = d.Rebirths, RebirthCoins = d.RebirthCoins,
        RebirthShop = Config.defaultRebirthShop(),
        Stats = Config.defaultStats(), Achievements = {}, Discoveries = {}, LastDaily = 0, DailyStreak = 0,
        QuestStep = d.QuestStep, QuestProgress = d.QuestProgress,
        RepeatStep = d.RepeatStep, RepeatProgress = d.RepeatProgress, LastSeen = 0,
        SoundMuted = d.SoundMuted == true, EffectsReduced = d.EffectsReduced == true, VisitedMines = {},
        TutorialStep = 0, FoundTreasures = {}, MineGoals = {}, DailyGoalDay = 0, DailyGoals = {},
    }
end

local function dataKey(player) return "u_" .. player.UserId end
local function backupKey(player) return "u_" .. player.UserId .. "_backup" end

-- 예전 버전 저장은 빠진 항목을 sanitize가 기본값으로 채워 지금 구조로 바꾼다.
local function sanitize(raw)
    local d = defaults()
    if type(raw) ~= "table" then return d end
    d.Version = Config.DATA_VERSION
    d.Coins = math.max(0, math.floor(tonumber(raw.Coins) or 0))
    d.PickaxePower = math.clamp(math.floor(tonumber(raw.PickaxePower) or 1), 1, 100)
    d.BagCapacity = math.clamp(math.floor(tonumber(raw.BagCapacity) or d.BagCapacity), 10, 100000)
    d.Rebirths = math.max(0, math.floor(tonumber(raw.Rebirths) or 0))
    d.RebirthCoins = math.max(0, math.floor(tonumber(raw.RebirthCoins) or 0))
    if type(raw.RebirthShop) == "table" then
        for _, item in ipairs(Config.REBIRTH_SHOP) do
            local level = math.floor(tonumber(raw.RebirthShop[item.Id]) or 0)
            d.RebirthShop[item.Id] = math.clamp(level, 0, item.MaxLevel)
        end
    end
    local rawStats = type(raw.Stats) == "table" and raw.Stats or {}
    d.Stats.Mined = math.clamp(math.floor(tonumber(rawStats.Mined) or 0), 0, 1000000000)
    d.Stats.Sold = math.clamp(math.floor(tonumber(rawStats.Sold) or 0), 0, 1000000000)
    if type(raw.Achievements) == "table" then
        for _, achievement in ipairs(Config.ACHIEVEMENTS) do
            if raw.Achievements[achievement.Id] then
                d.Achievements[achievement.Id] = true
            end
        end
    end
    if type(raw.Discoveries) == "table" then
        for _, ore in ipairs(Config.ORES) do
            if raw.Discoveries[ore.Id] then
                d.Discoveries[ore.Id] = true
            end
        end
    end
    d.LastDaily = math.max(0, math.floor(tonumber(raw.LastDaily) or 0))
    d.DailyStreak = math.clamp(math.floor(tonumber(raw.DailyStreak) or 0), 0, 1000000)
    d.LastSeen = math.max(0, math.floor(tonumber(raw.LastSeen) or 0))
    d.TutorialStep = math.clamp(math.floor(tonumber(raw.TutorialStep) or 0), -1, #Config.TUTORIAL_STEPS)
    d.SoundMuted = raw.SoundMuted == true
    d.EffectsReduced = raw.EffectsReduced == true
    if type(raw.VisitedMines) == "table" then
        for areaId in pairs(Config.MINE_FIRST_VISIT_REWARDS) do
            if raw.VisitedMines[areaId] then
                d.VisitedMines[areaId] = true
            end
        end
    end
    if type(raw.FoundTreasures) == "table" then
        for areaId in pairs(Config.MINE_TREASURES) do
            if raw.FoundTreasures[areaId] then
                d.FoundTreasures[areaId] = true
            end
        end
    end
    if type(raw.MineGoals) == "table" then
        for _, goals in pairs(Config.MINE_GOALS) do
            for _, goal in ipairs(goals) do
                local n = math.floor(tonumber(raw.MineGoals[goal.Id]) or 0)
                if n ~= n then n = 0 end
                n = math.clamp(n, 0, goal.Count)
                if n > 0 then
                    d.MineGoals[goal.Id] = n
                end
            end
        end
    end
    d.DailyGoalDay = math.max(0, math.floor(tonumber(raw.DailyGoalDay) or 0))
    if type(raw.DailyGoals) == "table" then
        for _, goal in ipairs(Config.DAILY_GOALS) do
            local n = math.floor(tonumber(raw.DailyGoals[goal.Id]) or 0)
            if n ~= n then n = 0 end
            n = math.clamp(n, 0, goal.Count)
            if n > 0 then
                d.DailyGoals[goal.Id] = n
            end
        end
    end
    local maxStep = #Config.QUESTS + 1
    d.QuestStep = math.clamp(math.floor(tonumber(raw.QuestStep) or 1), 1, maxStep)
    local quest = Config.QUESTS[d.QuestStep]
    if quest then
        d.QuestProgress = math.clamp(math.floor(tonumber(raw.QuestProgress) or 0), 0, quest.Count - 1)
    else
        d.QuestProgress = 0
    end
    local maxRepeat = math.max(#Config.REPEAT_QUESTS, 1)
    d.RepeatStep = math.clamp(math.floor(tonumber(raw.RepeatStep) or 1), 1, maxRepeat)
    local repeatQuest = Config.REPEAT_QUESTS[d.RepeatStep]
    if repeatQuest then
        d.RepeatProgress = math.clamp(math.floor(tonumber(raw.RepeatProgress) or 0), 0, repeatQuest.Count - 1)
    else
        d.RepeatProgress = 0
    end
    if type(raw.Ores) == "table" then
        for id, amount in pairs(raw.Ores) do
            if type(id) == "string" and type(amount) == "number" and Config.oreById(id) then
                local n = math.clamp(math.floor(amount), 0, 100000000)
                if n > 0 then
                    d.Ores[id] = n
                end
            end
        end
    end
    return d
end

function DataService.Get(player)
    return cache[player]
end

-- 실패하면 1초, 2초 쉬고 다시 시도한다. 한 번이라도 성공하면 true.
local function retry(label, fn)
    for attempt = 1, RETRY_ATTEMPTS do
        local ok, err = pcall(fn)
        if ok then return true end
        warn(("[DeepMine] %s 실패 (%d/%d): %s"):format(label, attempt, RETRY_ATTEMPTS, tostring(err)))
        if attempt < RETRY_ATTEMPTS then
            task.wait(attempt)
        end
    end
    return false
end

-- 데이터를 불러온다. 저장 서버를 쓸 수 없으면(예: 스튜디오 API 접근 꺼짐)
-- 기본 데이터로 시작하고 true를 돌려준다. 이때는 저장하지 않는다.
function DataService.Load(player)
    -- 저장에 실패해 남아 있는 같은 유저의 예전 세션 데이터는 버린다.
    for old in pairs(cache) do
        if old ~= player and old.UserId == player.UserId then
            cache[old] = nil
            sessionOnly[old] = nil
        end
    end
    if not store then
        cache[player] = defaults()
        sessionOnly[player] = true
        return true
    end
    local loaded
    local ok = retry(("데이터 불러오기 " .. player.Name), function()
        loaded = store:GetAsync(dataKey(player))
    end)
    -- 본 저장이 비었거나 망가졌으면 예비 저장에서 되살린다.
    if ok and type(loaded) ~= "table" then
        local backup
        local backupOk = retry(("예비 데이터 불러오기 " .. player.Name), function()
            backup = store:GetAsync(backupKey(player))
        end)
        if backupOk and type(backup) == "table" then
            loaded = backup
        end
    end
    if ok then
        local cleanOk, clean = pcall(sanitize, loaded)
        if cleanOk then
            cache[player] = clean
            sessionOnly[player] = nil
            return false
        end
        warn(("[DeepMine] 데이터 정리 실패 %s: %s"):format(player.Name, tostring(clean)))
    end
    cache[player] = defaults()
    sessionOnly[player] = true
    return true
end

function DataService.Save(player)
    local data = cache[player]
    if not data then return false end
    if sessionOnly[player] then return false end
    if not store then return false end
    while saving[player] do
        task.wait(0.1)
    end
    if cache[player] ~= data then return false end
    saving[player] = true
    -- 예상하지 못한 오류가 나도 저장 잠금은 반드시 푼다.
    local handled, saved = pcall(function()
        local snapshot = sanitize(data)
        snapshot.LastSeen = os.time()
        local previous
        local ok = retry(("데이터 저장 " .. player.Name), function()
            store:UpdateAsync(dataKey(player), function(old)
                previous = old
                return snapshot
            end)
        end)
        if ok and type(previous) == "table" then
            -- 방금 덮어쓴 이전 저장을 예비 키에 남긴다. 실패해도 본 저장은 이미 성공이다.
            retry(("예비 데이터 저장 " .. player.Name), function()
                store:UpdateAsync(backupKey(player), function()
                    return previous
                end)
            end)
        end
        return ok
    end)
    saving[player] = nil
    if not handled then
        warn(("[DeepMine] 데이터 저장 처리 오류 %s: %s"):format(player.Name, tostring(saved)))
        return false
    end
    return saved == true
end

function DataService.Release(player)
    local ok = DataService.Save(player)
    if ok or sessionOnly[player] then
        cache[player] = nil
        sessionOnly[player] = nil
    end
    return ok
end

function DataService.StartAutosave()
    task.spawn(function()
        while true do
            task.wait(Config.AUTOSAVE_SECONDS)
            local players = {}
            for player in pairs(cache) do
                players[#players + 1] = player
            end
            for _, player in ipairs(players) do
                task.spawn(function()
                    -- 나간 플레이어의 마지막 저장이 뒤늦게 성공하면 메모리에서 지운다.
                    if DataService.Save(player) and player.Parent == nil then
                        cache[player] = nil
                    end
                end)
            end
        end
    end)
end

return DataService
