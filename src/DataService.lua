-- Deep Mine: 플레이어 데이터 저장/불러오기 + 세션 잠금 + 구매 영수증 원자 처리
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
local leaving = {} -- Release에서 저장이 실패해 자동 저장으로 재시도 중인 나간 플레이어
local lockLeaveDeadline = {} -- 나간 플레이어의 저장 재시도·잠금 유지 기한
local RETRY_ATTEMPTS = 3
local LOCK_LEASE_SECONDS = 180
local LOCK_RENEW_SECONDS = 45
-- 나간 플레이어의 저장이 계속 실패해도 잠금은 최대 이 시간 뒤에 풀리고 재시도도 멈춘다.
local LOCK_LEAVE_SECONDS = 120

local function defaults()
    local d = Config.DEFAULT_DATA
    return {
        Version = Config.DATA_VERSION, Coins = d.Coins, PickaxePower = d.PickaxePower, BagCapacity = d.BagCapacity,
        Ores = {}, Rebirths = d.Rebirths, RebirthCoins = d.RebirthCoins,
        RebirthShop = Config.defaultRebirthShop(), Stats = Config.defaultStats(),
        Progression = {
            TotalPlaySeconds = 0, CurrentRebirthSeconds = 0,
            CurrentRebirthMined = 0, CurrentRebirthSold = 0, CoinsFromSales = 0,
            MinedByMine = {Main = 0, Deep = 0, Lava = 0, Frost = 0},
            TimeByMine = {Main = 0, Deep = 0, Lava = 0, Frost = 0},
            CurrentRebirthTimeByMine = {Main = 0, Deep = 0, Lava = 0, Frost = 0},
            RebirthHistory = {},
        },
        Achievements = {}, Discoveries = {}, LastDaily = 0, DailyStreak = 0,
        QuestStep = d.QuestStep, QuestProgress = d.QuestProgress,
        RepeatStep = d.RepeatStep, RepeatProgress = d.RepeatProgress, LastSeen = 0,
        SoundMuted = d.SoundMuted == true, EffectsReduced = d.EffectsReduced == true, VisitedMines = {},
        TutorialStep = 0, FoundTreasures = {}, MineGoals = {}, DailyGoalDay = 0, DailyGoals = {},
        ProcessedReceipts = {},
    }
end
local function dataKey(p) return "u_" .. p.UserId end
local function backupKey(p) return "u_" .. p.UserId .. "_backup" end
local function lockKey(p) return "u_" .. p.UserId .. "_session" end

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
    d.LastDaily = math.max(0, math.floor(tonumber(raw.LastDaily) or 0))
    d.DailyStreak = math.clamp(math.floor(tonumber(raw.DailyStreak) or 0), 0, 1000000)
    d.LastSeen = math.max(0, math.floor(tonumber(raw.LastSeen) or 0))
    d.TutorialStep = math.clamp(math.floor(tonumber(raw.TutorialStep) or 0), -1, #Config.TUTORIAL_STEPS)
    d.SoundMuted = raw.SoundMuted == true
    d.EffectsReduced = raw.EffectsReduced == true
    if type(raw.VisitedMines) == "table" then
        for id in pairs(Config.MINE_FIRST_VISIT_REWARDS) do if raw.VisitedMines[id] then d.VisitedMines[id] = true end end
    end
    if type(raw.FoundTreasures) == "table" then
        for id in pairs(Config.MINE_TREASURES) do if raw.FoundTreasures[id] then d.FoundTreasures[id] = true end end
    end
    if type(raw.MineGoals) == "table" then
        for _, goals in pairs(Config.MINE_GOALS) do
            for _, goal in ipairs(goals) do
                local n = math.floor(tonumber(raw.MineGoals[goal.Id]) or 0)
                if n ~= n then n = 0 end
                n = math.clamp(n, 0, goal.Count)
                if n > 0 then d.MineGoals[goal.Id] = n end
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
    if type(raw.Ores) == "table" then
        for id, amount in pairs(raw.Ores) do
            if type(id) == "string" and type(amount) == "number" and Config.oreById(id) then
                local n = math.clamp(math.floor(amount), 0, 100000000)
                if n > 0 then d.Ores[id] = n end
            end
        end
    end
    -- 영수증 ID는 중복 지급 방지를 위해 임의로 만료시키지 않는다.
    if type(raw.ProcessedReceipts) == "table" then
        for id, value in pairs(raw.ProcessedReceipts) do
            if type(id) == "string" and value == true then d.ProcessedReceipts[id] = true end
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
    local acquired = false
    local ok = retry("세션 잠금 획득 " .. player.Name, function()
        local now = os.time()
        local result = lockStore:UpdateAsync(lockKey(player), function(old)
            if type(old) == "table" and tonumber(old.ExpiresAt) and old.ExpiresAt > now and old.Token ~= token then return nil end
            return {Token = token, JobId = game.JobId, ExpiresAt = now + LOCK_LEASE_SECONDS}
        end)
        acquired = type(result) == "table" and result.Token == token
    end)
    if not ok then return false, "LOCK_UNAVAILABLE" end
    if not acquired then return false, "SESSION_LOCKED" end
    lockTokens[player], lockLost[player], lockHeartbeat[player] = token, nil, true
    leaving[player], lockLeaveDeadline[player] = nil, nil
    task.spawn(function()
        -- 플레이 중일 때만 잠금 임대를 갱신한다. 나간 플레이어의 재시도는 잠금을 붙잡지 않는다.
        while lockHeartbeat[player] and not leaving[player] do
            task.wait(LOCK_RENEW_SECONDS)
            if not lockHeartbeat[player] or leaving[player] then break end
            local renewed = false
            local renewOk = retry("세션 잠금 갱신 " .. player.Name, function()
                local now = os.time()
                local result = lockStore:UpdateAsync(lockKey(player), function(old)
                    if type(old) ~= "table" or old.Token ~= token then return nil end
                    return {Token = token, JobId = game.JobId, ExpiresAt = now + LOCK_LEASE_SECONDS}
                end)
                renewed = type(result) == "table" and result.Token == token
            end)
            if not renewOk or not renewed then
                lockLost[player] = true
                warn(("[DeepMine] %s의 세션 잠금을 잃었습니다. 데이터 보호를 위해 접속을 종료합니다."):format(player.Name))
                if player.Parent then player:Kick("세션 연결이 만료되어 데이터 보호를 위해 접속을 종료했습니다. 다시 접속해 주세요.") end
                break
            end
        end
    end)
    return true
end

local function releaseLock(player, releaseNow)
    local token = lockTokens[player]
    lockHeartbeat[player] = nil
    lockLeaveDeadline[player] = nil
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
            player:Kick("세션 연결이 만료되어 데이터 보호를 위해 접속을 종료했습니다. 다시 접속해 주세요.")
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
            persisted = store:UpdateAsync(dataKey(player), function(old)
                if lockLost[player] or not lockTokens[player] then return nil end
                previous = old
                return snapshot
            end)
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
        local result = store:UpdateAsync(dataKey(player), function(raw)
            if lockLost[player] or not lockTokens[player] then return nil end
            -- UpdateAsync 콜백은 재호출될 수 있으므로 매번 새 복사본에서 계산한다.
            local candidate = sanitize(baseSnapshot)
            local persisted = sanitize(raw)
            for id, v in pairs(persisted.ProcessedReceipts) do candidate.ProcessedReceipts[id] = v end
            if candidate.ProcessedReceipts[purchaseId] then
                wasProcessed = true
                return candidate
            end
            grant(candidate)
            candidate.ProcessedReceipts[purchaseId] = true
            candidate.LastSeen = os.time()
            wasProcessed = false
            return candidate
        end)
        if type(result) ~= "table" then error("세션 잠금이 만료되어 영수증 저장을 취소했습니다.") end
        committed = result
    end)
    saving[player] = nil
    if not ok or type(committed) ~= "table" then return false, false end
    -- 저장 중에도 게임 진행이 이어질 수 있으므로 메모리 전체를 오래된 스냅샷으로 교체하지 않는다.
    local liveData = cache[player]
    if not liveData then return false, false end
    if not wasProcessed then grant(liveData) end
    liveData.ProcessedReceipts = liveData.ProcessedReceipts or {}
    liveData.ProcessedReceipts[purchaseId] = true
    liveData.LastSeen = os.time()
    return true, wasProcessed == true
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

return DataService