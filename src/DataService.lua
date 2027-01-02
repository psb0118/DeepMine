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
        TutorialStep = 0, FoundTreasures = {}, ExplorationFinds = {}, MineGoals = {}, DailyGoalDay = 0, DailyGoals = {},
        WeeklyGoalWeek = 0, WeeklyGoals = {}, WeeklyBonusWeek = 0, MinerRank = 1,
        PickaxeSkin = Config.DEFAULT_PICKAXE_SKIN, SpecialAbility = "",
        HotbarSlots = {"StarterPickaxe", "", "", "", ""},
        ProcessedReceipts = {}, ProcessedReceiptOrder = {}, StarterPackGranted = false,
        Pets = {}, EquippedPet = "",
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
    d.SpecialAbility = Config.abilityUnlocked(d.Rebirths, raw.SpecialAbility) and raw.SpecialAbility or ""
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
    -- 펫: 보유한 펫과 레벨만 남기고, 장착 펫은 실제로 보유한 펫일 때만 유지한다.
    if type(raw.Pets) == "table" then
        for id, level in pairs(raw.Pets) do
            if type(id) == "string" and Config.petById(id) and type(level) == "number" then
                local n = math.floor(level)
                if n == n and n >= 1 then
                    d.Pets[id] = math.clamp(n, 1, Config.PET_MAX_LEVEL)
                end
            end
        end
    end
    if type(raw.EquippedPet) == "string" and d.Pets[raw.EquippedPet] then
        d.EquippedPet = raw.EquippedPet
    end
    -- 실제 보유 여부는 서버의 슬롯 변경 요청에서 다시 검증한다.
    if type(raw.HotbarSlots) == "table" then
        local seenSlots = {}
        for index = 1, 5 do
            local name = raw.HotbarSlots[index]
            if type(name) == "string" and #name > 0 and #name <= 64 and not seenSlots[name] then
                d.HotbarSlots[index] = name
                seenSlots[name] = true
            else d.HotbarSlots[index] = "" end
        end
    end
    if type(raw.VisitedMines) == "table" then
        for id in pairs(Config.MINE_FIRST_VISIT_REWARDS) do if raw.VisitedMines[id] then d.VisitedMines[id] = true end end
    end
    if type(raw.FoundTreasures) == "table" then
        for id in pairs(Config.MINE_TREASURES) do if raw.FoundTreasures[id] then d.FoundTreasures[id] = true end end
    end
    if type(raw.ExplorationFinds) == "table" then
        for id in pairs(Config.EXPLORATION_FIRST_FINDS) do if raw.ExplorationFinds[id] == true then d.ExplorationFinds[id] = true end end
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

return DataService