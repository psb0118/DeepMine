-- Deep Mine: 서버 메인 스크립트 (월드 생성, 채굴, 판매, 강화, 환생)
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
    return Config.valueMultiplier(d)
end

local function coinMultiplierFor(player)
    if not doubleCoinsActive[player] then return 1 end
    local config = Config.MONETIZATION and Config.MONETIZATION.DOUBLE_COINS
    return math.max(1, math.floor(tonumber(config and config.Multiplier) or 2))
end

-- 장착한 펫의 레벨에 따른 광물 판매 보너스와 추가 광물 확률 보너스.
-- 펫 6종을 모두 보유하면 장착한 펫과 별개로 도감 완성 보너스가 더해진다.
local function petBonuses(d)
    local sell, luck = 0, 0
    if type(d) ~= "table" then return 0, 0 end
    local pet = Config.petById(d.EquippedPet)
    local owned = pet and type(d.Pets) == "table" and d.Pets[pet.Id] or nil
    local level = math.clamp(math.floor(tonumber(owned) or 0), 0, Config.PET_MAX_LEVEL)
    if pet and level > 0 then
        if pet.Effect == "Sell" then sell = pet.Bonus * level
        elseif pet.Effect == "Luck" then luck = pet.Bonus * level end
    end
    if Config.petSetComplete(d.Pets) then
        sell += Config.PET_SET_SELL_BONUS
        luck += Config.PET_SET_LUCK_BONUS
    end
    return sell, luck
end

-- 광물 종류별로 반올림해서 더한다. 화면의 가방 목록 합계와 판매 금액이 항상 같도록.
local function sellTotal(d, coinMultiplier)
    local mult = valueMultiplier(d)
    local coinMult = math.max(1, math.floor(tonumber(coinMultiplier) or 1))
    local petSell = petBonuses(d)
    local total = 0
    for _, ore in ipairs(Config.ORES) do
        local n = d.Ores[ore.Id]
        if n and n > 0 then
            local value = Config.stackValue(ore, n, mult) * coinMult
            if petSell > 0 then value = math.floor(value * (1 + petSell)) end
            total += value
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

-- 특수 능력과 환생 상점 속도를 합친 실제 채굴 간격
local function miningCooldownFor(d, others)
    local ability = Config.abilityFor(d)
    local mult = ability and (tonumber(ability.CooldownMultiplier) or 1) or 1
    return Config.coopMineCooldown(d.RebirthShop and d.RebirthShop.MiningSpeed or 0, others) * mult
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

local function sendState(player, extra)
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
    local payload = {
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
        HotbarSlots = d.HotbarSlots or {"StarterPickaxe", "", "", "", ""},
        Pets = d.Pets or {},
        EquippedPet = d.EquippedPet or "",
        PetSellBonus = petBonuses(d),
        PetLuckBonus = select(2, petBonuses(d)),
        PetSetComplete = Config.petSetComplete(d.Pets),
        ExplorationFinds = d.ExplorationFinds or {},
        SpecialAbility = d.SpecialAbility or "",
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
    }
    if type(extra) == "table" then
        for key, value in pairs(extra) do payload[key] = value end
    end
    Remotes.StateUpdate:FireClient(player, payload)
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

-- 패스 소유 확인은 네트워크를 기다리므로, 확인이 끝난 뒤 플레이어가 아직 접속 중인지 다시 본다.
local function passCheckPlayerActive(player)
    return player.Parent ~= nil and DataService.Get(player) ~= nil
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
    if not passCheckPlayerActive(player) then return false end
    local seq = nextPassRefreshSeq("DoubleCoins", player)
    local config = Config.MONETIZATION and Config.MONETIZATION.DOUBLE_COINS
    local passId = tonumber(config and config.PassId) or 0
    doubleCoinsActive[player] = false
    if passId <= 0 then return false end
    local ownership = passOwnership(player, passId, "DoubleCoins", context)
    if not passCheckPlayerActive(player) then return false end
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
    if not passCheckPlayerActive(player) then return false end
    local d = DataService.Get(player)
    local seq = nextPassRefreshSeq("StarterPack", player)
    local config = Config.MONETIZATION and Config.MONETIZATION.STARTER_PACK
    local passId = tonumber(config and config.PassId) or 0
    starterPackOwned[player] = false
    if passId <= 0 then return false end
    local ownership = passOwnership(player, passId, "StarterPack", context)
    if not passCheckPlayerActive(player) then return false end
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
    if not passCheckPlayerActive(player) then return false end
    local d = DataService.Get(player)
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
    if not passCheckPlayerActive(player) then return false end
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
        local ability = Config.abilityFor(d)
        humanoid.WalkSpeed = Config.BASE_WALK_SPEED + Config.SHOP_SPEED_PER_LEVEL * d.RebirthShop.Speed
            + (ability and (tonumber(ability.SpeedBonus) or 0) or 0)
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
    -- CharacterAdded·접속 지연 예약은 대기 중에 플레이어가 나갈 수 있으므로 실행 전에 확인한다.
    if not player.Parent or not DataService.Get(player) then return end
    applyWalkSpeed(player)
    findStarterPickaxe(player)
    updateTool(player)
    if not equipPickaxe(player) then
        -- 캐릭터나 가방이 늦게 준비되는 경우를 위해 잠시 다시 시도한다.
        task.spawn(function()
            for _ = 1, 4 do
                task.wait(0.5)
                if not player.Parent or not DataService.Get(player) or not player.Character then return end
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
    local firstSell = (d.Stats.Sold or 0) == 0 and soldCount > 0
    d.Coins += total
    d.Stats.Sold += soldCount
    if type(d.Progression) == "table" then
        d.Progression.CurrentRebirthSold = (d.Progression.CurrentRebirthSold or 0) + soldCount
        d.Progression.CoinsFromSales = (d.Progression.CoinsFromSales or 0) + total
    end
    table.clear(d.Ores)
    if firstSell then logFunnel(player, "first_sell") end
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
    local firstUpgrade = d.PickaxePower == 1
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
    if firstUpgrade then logFunnel(player, "first_pickaxe_upgrade") end
    notifyAction(player, tr(d, "곡괭이 강화 완료! 공격력 %d", "Pickaxe upgraded! Power %d", d.PickaxePower), "Pickaxe")
    sendState(player)
end

local function upgradeBag(player)
    local d = DataService.Get(player)
    if not d then return end
    local firstBag = d.BagCapacity == Config.DEFAULT_DATA.BagCapacity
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
    if firstBag then logFunnel(player, "first_bag_upgrade") end
    notifyAction(player, tr(d, "가방 강화 완료! 최대 %d개", "Bag upgraded! Capacity %d", d.BagCapacity), "Bag")
    sendState(player)
end

local function previewRebirth(player)
    local d = DataService.Get(player)
    if not d then return end
    -- 환생 전에는 아무것도 바꾸지 않고, 바뀔 값만 미리보기로 보낸다.
    sendState(player, {RebirthPreview = Config.rebirthPreview(d)})
end

local function rebirth(player)
    local d = DataService.Get(player)
    if not d then return end
    local minTier = Config.rebirthMinTier(d.Rebirths)
    local minPower = Config.rebirthMinPower(d.Rebirths)
    if d.PickaxePower < minPower then
        notify(player, tr(d, "환생하려면 곡괭이 %d단계(공격력 %d)까지 강화해야 합니다.", "To rebirth, upgrade your pickaxe to tier %d (power %d).", minTier, minPower))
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
    if d.Rebirths == 1 then logFunnel(player, "first_rebirth") end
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
    local firstShop = true
    for _, v in pairs(d.RebirthShop) do if (tonumber(v) or 0) > 0 then firstShop = false break end end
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
    if firstShop then logFunnel(player, "first_shop_purchase") end
    if item.Id == "Speed" then
        applyWalkSpeed(player)
    end
    notifyAction(player, tr(d, "환생 상점 강화 완료! %s", "Rebirth shop upgrade! %s", Config.shopEffectText(item.Id, level + 1, playerLanguage(d))))
    sendState(player)
end

-- 특수 능력 선택: 첫 환생 후 하나를 고르고 자유롭게 바꾼다.
local function chooseAbility(player, abilityId)
    local d = DataService.Get(player)
    if not d or type(abilityId) ~= "string" then return end
    local ability = Config.abilityById(abilityId)
    if not ability then return end
    if not Config.abilityUnlocked(d.Rebirths, ability.Id) then
        notify(player, tr(d, "첫 환생 후 특수 능력을 고를 수 있습니다.", "Choose a special ability after your first rebirth."))
        return
    end
    if d.SpecialAbility == ability.Id then return end
    d.SpecialAbility = ability.Id
    if ability.SpeedBonus then applyWalkSpeed(player) end
    notifyAction(player, tr(d, "특수 능력 선택: %s", "Special ability selected: %s", textOf(ability, "Name", d)), "Ability")
    sendState(player)
end

-- 일일 보상: 하루에 한 번 받는다. 어제도 받았으면 연속 출석이 이어진다.
local function claimDaily(player)
    local d = DataService.Get(player)
    if not d then return end
    local firstDaily = (d.LastDaily or 0) == 0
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
    if firstDaily then logFunnel(player, "first_daily_claim") end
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
    -- OreId를 먼저 붙인 뒤 폴더에 넣어야 클라이언트의 추가 신호가 보스를 광물 캐시에 바로 담는다.
    local block = part(nil, def.Id, Vector3.new(8, 8, 8), CFrame.new(position), def.Color, def.Material)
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
        local _, petLuck = petBonuses(d)
        local ability = Config.abilityFor(d)
        local luckChance = math.min(1, Config.coopLuckChance(d.RebirthShop.Luck or 0, coopOthers(player)) + petLuck
            + (ability and (tonumber(ability.LuckBonus) or 0) or 0))
        if luckChance > 0 and rng:NextNumber(0, 1) < luckChance then
            gained = 2
        end
    end
    -- 용암석(Volatile)은 부술 때 가방에 자리가 있으면 한 개를 더 준다.
    local volatileMsg = nil
    if Config.oreTrait(ore) == "Volatile" and countOres(d) + gained < d.BagCapacity then
        gained += 1
        volatileMsg = tr(d, "용암석이 터져 2개를 얻었습니다!", "Magma burst! You got 2.")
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
    local actionMsg = volatileMsg
    if discoveryMsg then
        actionMsg = actionMsg and (actionMsg .. "\n" .. discoveryMsg) or discoveryMsg
    end
    if goalMsg then
        actionMsg = actionMsg and (actionMsg .. "\n" .. goalMsg) or goalMsg
    end
    -- 서버가 파괴를 확정한 뒤에만 모든 클라이언트에 연출을 보낸다.
    Remotes.OreBroken:FireAllClients(ore.Id, pos, gained, combo or 1)
    removeOreBlock(oreFolder, block)
    block:Destroy()
    return gained, actionMsg, pos, oreFolder, respawnMaxDepth
end

-- 광물을 한 번 친다. 실제로 친 경우 true, 쿨다운·가방 가득 참 등으로 못 친 경우 false를 돌려준다.
-- swingResult가 true이면(플레이어가 직접 휘두른 경우) 서버가 타격을 확정했을 때만 공격자에게 결과를 보낸다.
local function mineBlock(player, block, ore, swingResult, showToast)
    showToast = showToast == true
    local d = DataService.Get(player)
    if not d or not block or not block.Parent then return false end
    -- 환생 횟수가 모자란 광산의 광물은 캐지 못한다. (요청·프롬프트·자동 채굴 모두 이 검사를 거친다)
    local area = areaByFolder[block.Parent]
    if area and d.Rebirths < area.Required then
        if showToast then notify(player, tr(d, "이 광산은 환생 %d회 후에 캐낼 수 있습니다.", "This mine unlocks after Rebirth %d.", area.Required)) end
        return false
    end
    if wavePenaltyUntil[player] then
        if os.clock() < wavePenaltyUntil[player] then
            if showToast then notify(player, tr(d, "보스 파동의 영향으로 잠시 채굴할 수 없습니다.", "Mining is paused by the boss wave.")) end
            return false
        end
        wavePenaltyUntil[player] = nil
    end
    local now = os.clock()
    if now - (lastMine[player] or 0) < miningCooldownFor(d, coopOthers(player)) then return false end
    local char = player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local maxDistance = miningReach(d)
    if not hrp or (hrp.Position - block.Position).Magnitude > maxDistance then
        if showToast then notify(player, tr(d, "광물이 너무 멉니다. 더 가까이 가 주세요.", "The ore is too far. Move closer.")) end
        return false
    end
    if not hasMiningLineOfSight(char, hrp, block) then
        if showToast then notify(player, tr(d, "광물까지 시야가 막혀 있습니다.", "Your view to the ore is blocked.")) end
        return false
    end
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
    -- Gem 광물: 약점이 열린 동안 피해가 2배다.
    if Config.oreTrait(ore) == "Gem" then
        local weakUntil = block:GetAttribute("WeakPointUntil")
        if type(weakUntil) == "number" and now < weakUntil then
            damage *= Config.GEM_WEAK_POINT_MULTIPLIER
        end
    end
    hp -= damage
    block:SetAttribute("Health", hp)
    -- Gem 광물은 체력이 절반 이하로 내려가는 순간 한 번 약점이 열린다.
    if hp > 0 and Config.oreTrait(ore) == "Gem" and block:GetAttribute("WeakPointUsed") ~= true
        and hp <= maxHp * Config.GEM_WEAK_POINT_RATIO then
        block:SetAttribute("WeakPointUsed", true)
        block:SetAttribute("WeakPointUntil", now + Config.GEM_WEAK_POINT_DURATION)
        notify(player, tr(d, "약점 노출! %s을(를) 지금 캐세요.", "Weak point exposed! Mine %s now.", textOf(ore, "Name", d)))
    end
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
    block:SetAttribute("Trait", Config.oreTrait(ore))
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
    Pet = Vector3.new(-39.5, 0, 12),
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
    local padSize = cfg.padSize or 14
    local pad = part(parent, cfg.name .. "Pad", Vector3.new(padSize, 0.6, padSize),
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

        -- 계산대 앞면 장식과 상점별 진열 소품
        decor(stall, "CounterSkirt", Vector3.new(7.6, 0.5, 0.18),
            CFrame.new(cfg.pos + Vector3.new(0, 0.55, 4.02)),
            Color3.fromRGB(58, 44, 34), Enum.Material.Wood)
        decor(stall, "CounterTrim", Vector3.new(8.1, 0.16, 0.14),
            CFrame.new(cfg.pos + Vector3.new(0, 2.3, 4.2)),
            cfg.signColor, Enum.Material.Neon)
        decor(stall, "AwningTrim", Vector3.new(9.0, 0.18, 0.2),
            CFrame.new(cfg.pos + Vector3.new(0, 6.42, 0.72)),
            cfg.signColor, Enum.Material.Neon)
        local gold = Color3.fromRGB(255, 205, 100)
        if cfg.name == "Sell" then
            decor(stall, "CashBox", Vector3.new(1.2, 0.55, 0.8),
                CFrame.new(cfg.pos + Vector3.new(-2.1, 2.88, 2.7)),
                Color3.fromRGB(66, 74, 86), Enum.Material.Metal)
            for index, offset in ipairs({{0.9, 2.65}, {1.32, 2.9}, {1.74, 2.55}}) do
                decor(stall, "CoinStack" .. tostring(index), Vector3.new(0.36, 0.34, 0.36),
                    CFrame.new(cfg.pos + Vector3.new(offset[1], 2.77, offset[2])),
                    gold, Enum.Material.Metal)
            end
            decor(stall, "CoinStackTop", Vector3.new(0.3, 0.16, 0.3),
                CFrame.new(cfg.pos + Vector3.new(0.9, 3.02, 2.65)),
                Color3.fromRGB(255, 230, 150), Enum.Material.Neon)
            decor(stall, "SaleCrate", Vector3.new(1.3, 1.0, 1.2),
                CFrame.new(cfg.pos + Vector3.new(4.9, 1.12, 3.6)),
                Color3.fromRGB(110, 80, 54), Enum.Material.Wood)
        elseif cfg.name == "Pickaxe" then
            decor(stall, "RackStand", Vector3.new(3.7, 0.25, 0.65),
                CFrame.new(cfg.pos + Vector3.new(0, 2.78, 2.75)),
                Color3.fromRGB(62, 48, 38), Enum.Material.Wood)
            decor(stall, "RackPickaxeHandle", Vector3.new(0.26, 1.8, 0.26),
                CFrame.new(cfg.pos + Vector3.new(-1.9, 3.55, 2.8)),
                Color3.fromRGB(122, 82, 48), Enum.Material.Wood)
            decor(stall, "RackPickaxeHead", Vector3.new(1.7, 0.36, 0.4),
                CFrame.new(cfg.pos + Vector3.new(-1.9, 4.35, 2.8)),
                Color3.fromRGB(190, 205, 220), Enum.Material.Metal)
            decor(stall, "RackGoldHandle", Vector3.new(0.22, 1.2, 0.22),
                CFrame.new(cfg.pos + Vector3.new(1.6, 3.25, 2.7)),
                Color3.fromRGB(122, 82, 48), Enum.Material.Wood)
            decor(stall, "RackGoldHead", Vector3.new(1.1, 0.3, 0.34),
                CFrame.new(cfg.pos + Vector3.new(1.6, 3.85, 2.7)),
                gold, Enum.Material.Metal)
        elseif cfg.name == "Bag" then
            decor(stall, "BagDisplay1", Vector3.new(1.3, 1.35, 0.9),
                CFrame.new(cfg.pos + Vector3.new(-1.6, 3.3, 2.8)),
                Color3.fromRGB(52, 86, 132), Enum.Material.SmoothPlastic)
            decor(stall, "BagFlap1", Vector3.new(1.25, 0.5, 0.2),
                CFrame.new(cfg.pos + Vector3.new(-1.6, 3.65, 2.32)),
                Color3.fromRGB(82, 124, 180), Enum.Material.SmoothPlastic)
            decor(stall, "BagBuckle1", Vector3.new(0.3, 0.3, 0.16),
                CFrame.new(cfg.pos + Vector3.new(-1.6, 3.45, 2.2)),
                cfg.signColor, Enum.Material.Neon)
            decor(stall, "BagDisplay2", Vector3.new(0.95, 1.0, 0.75),
                CFrame.new(cfg.pos + Vector3.new(1.4, 3.12, 2.95)),
                Color3.fromRGB(92, 72, 52), Enum.Material.SmoothPlastic)
            decor(stall, "BagBuckle2", Vector3.new(0.24, 0.24, 0.16),
                CFrame.new(cfg.pos + Vector3.new(1.4, 3.25, 2.55)),
                cfg.signColor, Enum.Material.Neon)
        elseif cfg.name == "Rebirth" then
            decor(stall, "RebirthPedestal", Vector3.new(1.5, 0.5, 1.1),
                CFrame.new(cfg.pos + Vector3.new(0, 2.85, 2.85)),
                Color3.fromRGB(56, 44, 76), Enum.Material.Slate)
            local orb = decor(stall, "RebirthOrb", Vector3.new(1.15, 1.15, 1.15),
                CFrame.new(cfg.pos + Vector3.new(0, 3.72, 2.85)),
                cfg.signColor, Enum.Material.Neon)
            orb.Shape = Enum.PartType.Ball
            local orbLight = Instance.new("PointLight")
            orbLight.Color = cfg.signColor
            orbLight.Brightness = 1.1
            orbLight.Range = 14
            orbLight.Shadows = false
            orbLight.Parent = orb
        elseif cfg.name == "Special" then
            decor(stall, "GiftBox1", Vector3.new(0.9, 1.0, 0.8),
                CFrame.new(cfg.pos + Vector3.new(-1.4, 3.15, 2.8)),
                Color3.fromRGB(126, 88, 184), Enum.Material.SmoothPlastic)
            decor(stall, "GiftRibbon1", Vector3.new(0.22, 1.04, 0.84),
                CFrame.new(cfg.pos + Vector3.new(-1.4, 3.15, 2.8)),
                cfg.signColor, Enum.Material.Neon)
            decor(stall, "GiftBox2", Vector3.new(0.7, 0.8, 0.7),
                CFrame.new(cfg.pos + Vector3.new(1.3, 3.05, 2.9)),
                Color3.fromRGB(64, 92, 150), Enum.Material.SmoothPlastic)
            decor(stall, "GiftRibbon2", Vector3.new(0.18, 0.84, 0.74),
                CFrame.new(cfg.pos + Vector3.new(1.3, 3.05, 2.9)),
                gold, Enum.Material.Neon)
        elseif cfg.name == "Pet" then
            -- 계산대 위 펫 알 세 개와 작은 둥지.
            local eggColors = {Color3.fromRGB(170, 170, 178), Color3.fromRGB(96, 142, 220), Color3.fromRGB(222, 128, 84)}
            for index, eggColor in ipairs(eggColors) do
                local egg = decor(stall, "PetEgg" .. tostring(index), Vector3.new(0.72, 0.95, 0.72),
                    CFrame.new(cfg.pos + Vector3.new(-2.1 + (index - 1) * 1.05, 3.1, 2.85)),
                    eggColor, Enum.Material.SmoothPlastic)
                egg.Shape = Enum.PartType.Ball
            end
            decor(stall, "PetNest", Vector3.new(3.2, 0.35, 1.5),
                CFrame.new(cfg.pos + Vector3.new(-1.05, 2.68, 2.85)),
                Color3.fromRGB(126, 96, 62), Enum.Material.Wood)
        end

        -- 처마 끝 등불: 상점 색으로 계산대와 간판을 비춘다.
        decor(stall, "LanternHanger", Vector3.new(0.16, 1.2, 0.16),
            CFrame.new(cfg.pos + Vector3.new(3.9, 6.05, 0.4)),
            Color3.fromRGB(48, 42, 38), Enum.Material.Metal)
        decor(stall, "LanternCap", Vector3.new(0.8, 0.16, 0.8),
            CFrame.new(cfg.pos + Vector3.new(3.9, 5.48, 0.4)),
            Color3.fromRGB(48, 42, 38), Enum.Material.Metal)
        local lanternGlow = decor(stall, "LanternGlow", Vector3.new(0.58, 0.62, 0.58),
            CFrame.new(cfg.pos + Vector3.new(3.9, 5.05, 0.4)),
            cfg.signColor, Enum.Material.Neon)
        local lanternLight = Instance.new("PointLight")
        lanternLight.Color = cfg.signColor
        lanternLight.Brightness = 1.1
        lanternLight.Range = 18
        lanternLight.Shadows = false
        lanternLight.Parent = lanternGlow

        -- 아치 위 상점 이름표. 큰 안내판과 같은 문구를 써서 언어 전환도 함께 따른다.
        makeBoard(stall, "StallSign", Vector3.new(6.4, 1.15, 0.2),
            CFrame.new(cfg.pos + Vector3.new(0, 7.55, 0.72)), Enum.NormalId.Back,
            Color3.fromRGB(15, 22, 31), cfg.title, nil, cfg.signColor)

        -- 프롬프트는 상인 앞 카운터에 표시한다. 서버 거리 검사는 기존과 동일하다.
        -- 바닥 패드 아래에 Attachment를 두되, 상인 앞 허리 높이로 올려 프롬프트가 카운터 위에 뜨게 한다.
        promptAnchor = Instance.new("Attachment")
        promptAnchor.Name = "InteractionAnchor"
        promptAnchor.Position = Vector3.new(0, 2.6, 1.55)
        promptAnchor.Parent = pad
    else
        -- 광산 게이트: 입구를 감싸는 아치와 양쪽 기둥, 꼭대기 등불을 세운다.
        local arch = Instance.new("Folder")
        arch.Name = cfg.name .. "Arch"
        arch.Parent = parent
        local horizontal = cfg.name == "DeepGate" or cfg.name == "LavaGate"
        local archZ = cfg.pos.Z - 3.1
        local archX = cfg.pos.X
        if cfg.name == "DeepGate" then
            archX = cfg.pos.X - 3.1
        elseif cfg.name == "LavaGate" then
            archX = cfg.pos.X + 3.1
        end
        local approach = cfg.name == "LavaGate" and 1 or -1
        local frameColor = Color3.fromRGB(56, 68, 84)
        if horizontal then
            for _, dz in ipairs({-4.9, 4.9}) do
                local label = dz < 0 and "Left" or "Right"
                decor(arch, "Pillar" .. label, Vector3.new(1.0, 8.4, 1.0),
                    CFrame.new(archX, 4.2, cfg.pos.Z + dz), frameColor, Enum.Material.Slate)
                decor(arch, "PillarGlow" .. label, Vector3.new(0.24, 5.8, 0.24),
                    CFrame.new(archX + approach * 0.56, 4.1, cfg.pos.Z + dz),
                    cfg.signColor, Enum.Material.Neon)
            end
            decor(arch, "TopBeam", Vector3.new(1.1, 0.95, 11.8),
                CFrame.new(archX, 8.65, cfg.pos.Z), frameColor, Enum.Material.Slate)
            decor(arch, "GlowStrip", Vector3.new(0.18, 0.25, 8.8),
                CFrame.new(archX + approach * 0.62, 8.45, cfg.pos.Z),
                cfg.signColor, Enum.Material.Neon)
        else
            for _, dx in ipairs({-4.9, 4.9}) do
                local label = dx < 0 and "Left" or "Right"
                decor(arch, "Pillar" .. label, Vector3.new(1.0, 8.4, 1.0),
                    CFrame.new(cfg.pos.X + dx, 4.2, archZ), frameColor, Enum.Material.Slate)
                decor(arch, "PillarGlow" .. label, Vector3.new(0.24, 5.8, 0.24),
                    CFrame.new(cfg.pos.X + dx, 4.1, archZ - 0.56),
                    cfg.signColor, Enum.Material.Neon)
            end
            decor(arch, "TopBeam", Vector3.new(11.8, 0.95, 1.1),
                CFrame.new(cfg.pos.X, 8.65, archZ), frameColor, Enum.Material.Slate)
            decor(arch, "GlowStrip", Vector3.new(8.8, 0.25, 0.18),
                CFrame.new(cfg.pos.X, 8.45, archZ - 0.62),
                cfg.signColor, Enum.Material.Neon)
        end
        local crestX = horizontal and archX or cfg.pos.X
        local crestZ = horizontal and cfg.pos.Z or archZ
        local crestGlow = decor(arch, "CrestGlow", Vector3.new(1.4, 0.6, 1.4),
            CFrame.new(crestX, 9.45, crestZ), cfg.signColor, Enum.Material.Neon)
        local crestLight = Instance.new("PointLight")
        crestLight.Color = cfg.signColor
        crestLight.Brightness = 1.2
        crestLight.Range = 24
        crestLight.Shadows = false
        crestLight.Parent = crestGlow
    end

    -- 안내판은 작고 읽기 쉽게 유지한다. 게이트는 기존 크기를 보존한다.
    local boardSize = cfg.vendor and Vector3.new(10, 3.5, 0.6) or Vector3.new(14, 5, 0.6)
    local boardOffset = Vector3.new(0, 4.6, -6.7)
    local boardFace = Enum.NormalId.Back
    if not cfg.vendor then
        if cfg.name == "FrostGate" then
            -- 빙하 게이트는 스폰 남쪽에서 북쪽을 보므로 앞면(-Z)을 스폰 쪽으로 둔다.
            boardOffset = Vector3.new(0, 4.2, -9.3)
            boardFace = Enum.NormalId.Front
        else
            boardOffset = Vector3.new(0, 4.2, -8.8)
        end
    end
    makeBoard(parent, cfg.name .. "Board", boardSize,
        CFrame.new(cfg.pos + boardOffset), boardFace,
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

-- 펫 알 부화: 로비 펫 상점에서만 열 수 있고, 코인과 환생 횟수를 서버에서 검증한다.
-- 새 펫은 1레벨로 기록하고, 중복은 최대 5레벨까지 합성하며, 최고 레벨이면 대신 코인을 준다.
local function hatchPet(player, eggId)
    local d = DataService.Get(player)
    if not d then return end
    local egg = Config.petEggById(eggId)
    if not egg then
        notify(player, tr(d, "알 수 없는 알입니다.", "Unknown egg."))
        return
    end
    local eggName = textOf(egg, "Name", d)
    if (d.Rebirths or 0) < (egg.Rebirth or 0) then
        notify(player, tr(d, "%s은(는) 환생 %d회 후에 부화할 수 있습니다.", "%s unlocks after Rebirth %d.", eggName, egg.Rebirth))
        return
    end
    if (d.Coins or 0) < egg.Cost then
        notify(player, tr(d, "코인이 부족합니다. %s 부화에 %d 코인이 필요합니다.", "Not enough coins. %s costs %d coins.", eggName, egg.Cost))
        return
    end
    local firstPet = not (type(d.Pets) == "table" and next(d.Pets) ~= nil)
    local totalWeight = 0
    for _, entry in ipairs(egg.Pets) do totalWeight += entry.Weight end
    local roll = rng:NextNumber(0, totalWeight)
    local chosen = egg.Pets[#egg.Pets]
    for _, entry in ipairs(egg.Pets) do
        if roll < entry.Weight then chosen = entry break end
        roll -= entry.Weight
    end
    local pet = Config.petById(chosen.Id)
    if not pet then return end
    d.Coins -= egg.Cost
    if type(d.Pets) ~= "table" then d.Pets = {} end
    local level = math.clamp(math.floor(tonumber(d.Pets[pet.Id]) or 0), 0, Config.PET_MAX_LEVEL)
    local petName = textOf(pet, "Name", d)
    local lang = Config.normalizeLanguage(d.Language)
    if level <= 0 then
        d.Pets[pet.Id] = 1
        notify(player, tr(d, "새 펫 획득! %s (Lv.1) · %s", "New pet! %s (Lv.1) · %s", petName, Config.petEffectText(pet, 1, lang)))
    elseif level < Config.PET_MAX_LEVEL then
        d.Pets[pet.Id] = level + 1
        notify(player, tr(d, "중복 펫 합성! %s Lv.%d · %s", "Duplicate pet upgraded! %s Lv.%d · %s", petName, level + 1, Config.petEffectText(pet, level + 1, lang)))
    else
        d.Coins += egg.DuplicateCoins
        notify(player, tr(d, "%s은(는) 최대 레벨입니다. 대신 %d 코인을 받았습니다.", "%s is already max level. You received %d coins instead.", petName, egg.DuplicateCoins))
    end
    if firstPet then logFunnel(player, "first_pet") end
end

-- 펫 장착·해제: 보유한 펫만 장착할 수 있고, 빈 문자열이면 해제한다.
local function equipPet(player, petId)
    local d = DataService.Get(player)
    if not d then return end
    if petId == "" then
        if d.EquippedPet == "" then return end
        d.EquippedPet = ""
        notify(player, tr(d, "펫 장착을 해제했습니다.", "Pet unequipped."))
        return
    end
    local pet = Config.petById(petId)
    if not pet then
        notify(player, tr(d, "알 수 없는 펫입니다.", "Unknown pet."))
        return
    end
    local level = type(d.Pets) == "table" and math.clamp(math.floor(tonumber(d.Pets[pet.Id]) or 0), 0, Config.PET_MAX_LEVEL) or 0
    if level <= 0 then
        notify(player, tr(d, "보유하지 않은 펫입니다.", "You do not own that pet."))
        return
    end
    if d.EquippedPet == petId then return end
    d.EquippedPet = petId
    notify(player, tr(d, "펫 장착: %s Lv.%d · %s", "Pet equipped: %s Lv.%d · %s",
        textOf(pet, "Name", d), level, Config.petEffectText(pet, level, Config.normalizeLanguage(d.Language))))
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
    local puzzleType = event.PuzzleType or "Sequence"
    local puzzleWindow = event.PuzzleWindow or 0
    clueBoard:SetAttribute("PuzzleType", puzzleType)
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
    if puzzleType == "Valves" then
        clueOrderText = "냉각 밸브 / COOLANT VALVES\n" .. tostring(puzzleWindow) .. "초 안에 3개 모두 열기 / OPEN ALL IN " .. tostring(puzzleWindow) .. "s"
    elseif puzzleType == "Simultaneous" then
        clueOrderText = "별빛 룬 / STAR RUNES\n" .. tostring(puzzleWindow) .. "초 안에 3개 모두 공명 / ALIGN ALL IN " .. tostring(puzzleWindow) .. "s"
    end
    clueText.Text = clueOrderText .. "\n" .. (puzzleType == "Valves" and "열림 / OPEN: 0/3" or "공명 / ALIGNED: 0/3")
    clueText.Parent = clueGui

    local runePrompts = {}
    local runeParts = {}
    local runeGlows = {}
    local runeLights = {}
    local function activeRuneSet()
        local active = {}
        local now = os.clock()
        if puzzleType == "Sequence" then
            for step = 1, event.PuzzleProgress do
                if sequence[step] then active[sequence[step]] = true end
            end
        elseif puzzleType == "Valves" then
            for runeIndex = 1, 3 do
                if event.RuneActive and event.RuneActive[runeIndex] then
                    if now < ((event.RuneActiveUntil and event.RuneActiveUntil[runeIndex]) or 0) then
                        active[runeIndex] = true
                    else
                        event.RuneActive[runeIndex] = nil
                    end
                end
            end
        else
            for runeIndex = 1, 3 do
                if event.RuneActive and event.RuneActive[runeIndex] then active[runeIndex] = true end
            end
        end
        return active
    end
    local function activeRuneCount()
        local count = 0
        for _ in pairs(activeRuneSet()) do count += 1 end
        return count
    end
    local function updateRuneVisuals(progress, solved)
        local activeColor = Color3.fromRGB(78, 224, 151)
        local activeSet = activeRuneSet()
        for runeIndex = 1, 3 do
            local active = activeSet[runeIndex] == true
            local rune = runeParts[runeIndex]
            local glow = runeGlows[runeIndex]
            local runeLight = runeLights[runeIndex]
            rune:SetAttribute("PuzzleActivated", active)
            rune.Material = active and Enum.Material.Neon or Enum.Material.Metal
            rune.Color = active and activeColor or area.WallColor
            glow.Color = active and activeColor or area.LampColor
            runeLight.Color = active and activeColor or area.LightColor
            -- 클라이언트가 그래픽 배율을 곱할 수 있게 기준 밝기만 서버 상태로 알린다.
            runeLight:SetAttribute("LightBaseBrightness", active and 2.4 or 0.7)
        end
        local status = solved and "완료 / COMPLETE"
            or ((puzzleType == "Valves" and "열림 / OPEN: " or "공명 / ALIGNED: ") .. tostring(progress) .. "/3")
        clueText.Text = clueOrderText .. "\n" .. status
    end
    local function refreshRuneState()
        local count = activeRuneCount()
        clueBoard:SetAttribute("PuzzleProgress", count)
        updateRuneVisuals(count, false)
        return count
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
        runeLight:SetAttribute("LightBaseBrightness", 0.7)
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

            if puzzleType == "Sequence" then
                local expectedRune = sequence[event.PuzzleProgress + 1]
                if runeIndex ~= expectedRune then
                    event.PuzzleProgress = 0
                    clueBoard:SetAttribute("PuzzleProgress", 0)
                    updateRuneVisuals(0, false)
                    notify(player, tr(d, "순서가 틀렸습니다. 단서를 다시 확인하세요.", "Wrong order. Check the clue and try again."))
                    return
                end
                event.PuzzleProgress += 1
            elseif puzzleType == "Valves" then
                local now = os.clock()
                if event.RuneActive[runeIndex] and now < (event.RuneActiveUntil[runeIndex] or 0) then
                    notify(player, tr(d, "이미 열린 밸브입니다.", "This valve is already open."))
                    return
                end
                event.RuneActive[runeIndex] = true
                event.RuneActiveUntil[runeIndex] = now + puzzleWindow
            else
                local now = os.clock()
                if event.FirstRuneAt == 0 or now - event.FirstRuneAt > puzzleWindow then
                    event.RuneActive = {}
                    event.FirstRuneAt = now
                end
                if event.RuneActive[runeIndex] then
                    notify(player, tr(d, "이미 공명한 룬입니다.", "This rune is already aligned."))
                    return
                end
                event.RuneActive[runeIndex] = true
            end
            local progress = refreshRuneState()
            if progress >= 3 then
                event.PuzzleSolved = true
                clueBoard:SetAttribute("PuzzleSolved", true)
                updateRuneVisuals(3, true)
                rewardBranchGate.CanCollide = false
                rewardBranchGate.Transparency = 1
                for _, other in ipairs(Players:GetPlayers()) do
                    local otherData = DataService.Get(other)
                    if otherData then
                        notify(other, tr(otherData,
                            "탐험 장치 해결! 보상 분기 통로가 열렸습니다.",
                            "Exploration device solved! The reward branch is open."))
                    end
                end
            elseif puzzleType == "Sequence" then
                notify(player, tr(d, "룬 공명 %d/3. 다음 룬을 찾으세요.",
                    "Rune aligned %d/3. Find the next rune.", progress))
            elseif puzzleType == "Valves" then
                notify(player, tr(d, "밸브 %d/3 열림. %d초 안에 나머지도 여세요.",
                    "Valve %d/3 open. Open the rest within %ds.", progress, puzzleWindow))
            else
                local remaining = math.max(0, math.ceil(puzzleWindow - (os.clock() - (event.FirstRuneAt or os.clock()))))
                notify(player, tr(d, "별빛 룬 %d/3 공명. 남은 시간 %d초.",
                    "Star rune %d/3 aligned. %ds left.", progress, remaining))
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
                    "비밀 통로가 열렸습니다! 탐험방의 장치를 풀어 보상 분기 길을 여세요.",
                    "The secret passage is open! Solve the puzzle inside to unlock the reward branch."))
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
            notify(player, tr(d, "먼저 탐험 장치를 풀어 보상 길을 여세요.", "Solve the exploration puzzle to open the reward path first."))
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
        local claimMsg = tr(d, "탐험 보상 획득! +%d 코인", "Exploration reward claimed! +%d coins", event.Reward)
        if type(d.ExplorationFinds) ~= "table" then d.ExplorationFinds = {} end
        if not d.ExplorationFinds[area.Id] then
            d.ExplorationFinds[area.Id] = true
            local firstFind = Config.explorationFirstFind(area.Id)
            if firstFind > 0 then
                d.Coins += firstFind
                claimMsg ..= "\n" .. tr(d, "새 탐험 발견! %s (+%d 코인)", "New exploration find! %s (+%d coins)", mineAreaTitle(d, area.Id), firstFind)
            end
        end
        notifyAction(player, claimMsg)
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
    local selectedPuzzle = Config.explorationPuzzle(selectedArea.Id) or {Type = "Sequence"}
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
        PuzzleType = selectedPuzzle.Type,
        PuzzleWindow = selectedPuzzle.Window or 0,
        RuneActive = {},
        RuneActiveUntil = {},
        FirstRuneAt = 0,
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

    -- 상점·게이트·광산 입구를 잇는 로비 보행로와 중앙 특별 상점 순환로.
    local lobbyCyan = Color3.fromRGB(80, 200, 240)
    local lobbyWalkway = Color3.fromRGB(52, 66, 82)
    local function addPath(name, position, size, color, transparency, material)
        local strip = decor(lobby, name, size, CFrame.new(position), color, material or Enum.Material.SmoothPlastic)
        if transparency then strip.Transparency = transparency end
        return strip
    end
    addPath("LobbyWalkwayStem", Vector3.new(0, 0.045, 11.4), Vector3.new(5.6, 0.06, 16.2), lobbyWalkway)
    for _, side in ipairs({-1, 1}) do
        addPath("LobbyWalkwayStemEdge" .. (side < 0 and "Left" or "Right"),
            Vector3.new(side * 2.95, 0.08, 11.4), Vector3.new(0.2, 0.04, 16.2), lobbyCyan, 0.15, Enum.Material.Neon)
    end
    addPath("LobbyWalkwaySell", Vector3.new(-11.45, 0.06, 12), Vector3.new(16.9, 0.06, 2.2), Color3.fromRGB(47, 157, 115), 0.3, Enum.Material.Neon)
    addPath("LobbyWalkwayPickaxe", Vector3.new(11.45, 0.06, 12), Vector3.new(16.9, 0.06, 2.2), Color3.fromRGB(204, 151, 58), 0.3, Enum.Material.Neon)
    addPath("LobbyPlazaTop", Vector3.new(0, 0.05, 2.0), Vector3.new(21.2, 0.06, 2.6), lobbyWalkway)
    addPath("LobbyPlazaBottom", Vector3.new(0, 0.05, -17.5), Vector3.new(21.2, 0.06, 2.6), lobbyWalkway)
    for _, side in ipairs({-1, 1}) do
        addPath("LobbyPlazaSide" .. (side < 0 and "Left" or "Right"),
            Vector3.new(side * 9.3, 0.05, -8.4), Vector3.new(2.6, 0.06, 18.2), lobbyWalkway)
    end
    addPath("LobbyWalkwayRebirth", Vector3.new(-15.25, 0.06, -8), Vector3.new(9.3, 0.06, 2.2), Color3.fromRGB(156, 84, 204), 0.3, Enum.Material.Neon)
    addPath("LobbyWalkwayBag", Vector3.new(15.25, 0.06, -8), Vector3.new(9.3, 0.06, 2.2), Color3.fromRGB(58, 132, 204), 0.3, Enum.Material.Neon)
    addPath("LobbyWalkwayDeep", Vector3.new(15.55, 0.06, 34), Vector3.new(14.7, 0.06, 2.4), Color3.fromRGB(70, 110, 190), 0.3, Enum.Material.Neon)
    addPath("LobbyWalkwayLava", Vector3.new(-15.55, 0.06, 34), Vector3.new(14.7, 0.06, 2.4), Color3.fromRGB(196, 86, 52), 0.3, Enum.Material.Neon)
    addPath("LobbyWalkwayFrost", Vector3.new(0, 0.43, 35.75), Vector3.new(7.4, 0.06, 0.55), Color3.fromRGB(72, 150, 200), 0.25, Enum.Material.Neon)
    addPath("LobbyWalkwayMine", Vector3.new(0, 0.05, -20.25), Vector3.new(5.6, 0.06, 2.9), lobbyWalkway)

    -- 스폰 플랫폼 앞 아치와 로비 안내판. 게시판 뒤(+)에서 스폰 쪽을 본다.
    for _, side in ipairs({-1, 1}) do
        decor(lobby, side < 0 and "LobbyArchLeft" or "LobbyArchRight", Vector3.new(0.85, 9.0, 0.85),
            CFrame.new(side * 9.2, 4.5, 20.4), Color3.fromRGB(56, 68, 84), Enum.Material.Slate)
    end
    decor(lobby, "LobbyArchTop", Vector3.new(19.0, 0.7, 0.9),
        CFrame.new(0, 9.15, 20.4), Color3.fromRGB(56, 68, 84), Enum.Material.Slate)
    local lobbyArchGlow = decor(lobby, "LobbyArchGlow", Vector3.new(11.5, 0.22, 0.28),
        CFrame.new(0, 9.6, 20.4), lobbyCyan, Enum.Material.Neon)
    local lobbyArchLight = Instance.new("PointLight")
    lobbyArchLight.Color = Color3.fromRGB(130, 210, 255)
    lobbyArchLight.Brightness = 1.4
    lobbyArchLight.Range = 26
    lobbyArchLight.Shadows = false
    lobbyArchLight.Parent = lobbyArchGlow
    makeBoard(lobby, "LobbyDirectory", Vector3.new(17, 2.3, 0.2), CFrame.new(0, 7.6, 20.98), Enum.NormalId.Back,
        Color3.fromRGB(13, 20, 29), "로비 안내", "왼쪽 판매·환생 · 오른쪽 강화 · 앞쪽 광산", lobbyCyan)

    -- 첫 목표(광물 캐기) 때 빛 기둥이 서는 자리. 특별 상점 뒤 광산 입구 앞으로 옮겼다.
    part(lobby, "MineBeacon", Vector3.new(7.5, 0.12, 2), CFrame.new(0, 0.13, -19.8), lobbyCyan, Enum.Material.Neon)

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
    makeStation(lobby, {
        name = "Pet", vendor = true, pos = Vector3.new(-39.5, 0, 12), padColor = Color3.fromRGB(196, 128, 90), padSize = 10,
        signColor = Color3.fromRGB(255, 190, 130), title = "펫 상점", subtitle = "펫 알 부화 · 펫 장착",
        promptObject = "펫 상점", promptAction = "펫 보기", hold = 0, onTrigger = markStation("Pet"),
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
        promptObject = "환생", promptAction = "환생하기 (길게 누르기)", hold = 1.2, onTrigger = previewRebirth,
    })
    for _, area in ipairs(AREA_DEFS) do
        makeGateStation(lobby, area)
    end

    -- 광산 입구 포털과 안내선. 모든 광산이 같은 구조를 쓰고 색만 달라진다.
    local function buildMineEntryPortal(folder, prefix, entryZ, accentColor, lightColor, runnerZ, runnerLength)
        local frameColor = Color3.fromRGB(56, 68, 84)
        for _, side in ipairs({-1, 1}) do
            local label = side < 0 and "Left" or "Right"
            decor(folder, prefix .. "EntryPortalPillar" .. label, Vector3.new(1.1, 8.6, 1.0),
                CFrame.new(side * 7.6, 4.3, entryZ), frameColor, Enum.Material.Slate)
            decor(folder, prefix .. "EntryPortalStrip" .. label, Vector3.new(0.24, 5.6, 0.24),
                CFrame.new(side * 6.98, 4.4, entryZ), accentColor, Enum.Material.Neon)
        end
        decor(folder, prefix .. "EntryPortalTop", Vector3.new(17.0, 1.0, 1.1),
            CFrame.new(0, 8.85, entryZ), frameColor, Enum.Material.Slate)
        local glow = decor(folder, prefix .. "EntryPortalGlow", Vector3.new(11.5, 0.26, 1.18),
            CFrame.new(0, 9.02, entryZ), accentColor, Enum.Material.Neon)
        local entryLight = Instance.new("PointLight")
        entryLight.Color = lightColor
        entryLight.Brightness = 1.3
        entryLight.Range = 22
        entryLight.Shadows = false
        entryLight.Parent = glow
        local runner = decor(folder, prefix .. "EntryRunner", Vector3.new(5.4, 0.06, runnerLength),
            CFrame.new(0, 0.06, runnerZ), accentColor, Enum.Material.Neon)
        runner.Transparency = 0.55
    end

    -- 광산
    mineFolder = Instance.new("Folder")
    mineFolder.Name = "Mine"
    mineFolder.Parent = world
    buildMineEntryPortal(mineFolder, "Mine", -24.5, Color3.fromRGB(80, 200, 240), Color3.fromRGB(130, 210, 255), -30.25, 9.0)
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
        do
            local runnerStart = area.ExitZ - 6
            local runnerEnd = area.OreStartZ + 2
            buildMineEntryPortal(folder, prefix, frontEdge - 2.2, area.SignColor, area.LightColor,
                (runnerStart + runnerEnd) / 2, runnerStart - runnerEnd)
        end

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

    -- 전체 월드를 감싸는 최종 안전 경계. 개별 경계에 빈틈이 있어도 맵 밖으로 나가지 못한다.
    local worldBoundary = Instance.new("Folder")
    worldBoundary.Name = "WorldBoundary"
    worldBoundary.Parent = world
    -- 로비부터 빙하 광산까지 전체 월드를 감싼다. 개별 광산 경계에 빈틈이 있어도 맵 밖으로 나가지 못한다.
    invisibleBarrier(worldBoundary, "WorldBoundaryNorth", Vector3.new(130, 130, 1), CFrame.new(0, 55, -900))
    invisibleBarrier(worldBoundary, "WorldBoundarySouth", Vector3.new(130, 130, 1), CFrame.new(0, 55, 60))
    invisibleBarrier(worldBoundary, "WorldBoundaryWest", Vector3.new(1, 130, 960), CFrame.new(-60, 55, -420))
    invisibleBarrier(worldBoundary, "WorldBoundaryEast", Vector3.new(1, 130, 960), CFrame.new(60, 55, -420))
    invisibleBarrier(worldBoundary, "WorldBoundaryCeiling", Vector3.new(130, 1, 960), CFrame.new(0, 115, -420))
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
                -- 대기 중에 나간 플레이어를 다시 검사하거나 퇴장 캐릭터를 옮기지 않는다.
                if not player.Parent or not DataService.Get(player) then break end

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
    -- 패스 확인이 네트워크를 기다리는 동안 플레이어가 나갈 수 있으므로 확인 뒤에 접속 마무리를 한다.
    refreshPassState(player)
    if not player.Parent or not DataService.Get(player) then
        playerInitializing[player] = nil
        clearPlayerRuntime(player)
        return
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
    if ore then mineBlock(player, block, ore, true, true) end
end)

Remotes.SellRequest.OnServerEvent:Connect(function(player)
    if not player.Parent or not DataService.Get(player) or not allowActionRequest(player, "Sell") then return end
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
    if not player.Parent then return end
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
    local isSkinChange = action == "Skin" and type(payload) == "string" and #payload <= 64
    local isPetHatch = action == "PetHatch" and type(payload) == "string" and #payload <= 64
    local isPetEquip = action == "PetEquip" and type(payload) == "string" and #payload <= 64
    local isHotbarSlots = action == "HotbarSlots" and type(payload) == "table"
    local isAbility = action == "Ability" and type(payload) == "string" and #payload <= 64
    local isRebirthConfirm = action == "RebirthConfirm"
    local isRebirthCancel = action == "RebirthCancel"
    local travelStations = {
        Sell = Vector3.new(-27, 4, 15),
        Pickaxe = Vector3.new(27, 4, 15),
        Bag = Vector3.new(27, 4, -5),
    }
    local isTravel = action == "Travel" and type(payload) == "string" and travelStations[payload] ~= nil

    if not (isSync or (isSettings and (setSound or setEffects or setLanguage))
        or isTutorialSkip or isTutorialComplete or isTutorialAdvance or isTravel or isSkinChange
        or isPetHatch or isPetEquip or isHotbarSlots
        or isAbility or isRebirthConfirm or isRebirthCancel) then
        return
    end
    if not allowStateRequest(player) then return end

    if isPetHatch then
        -- 펫 알 부화는 로비의 펫 상점 프롬프트를 최근에 열고 가까이 있을 때만 허용한다.
        if currentAreaId(player) ~= "Lobby" or not canUseLobbyStation(player, "Pet") then return end
        hatchPet(player, payload)
    elseif isPetEquip then
        equipPet(player, payload)
    elseif isHotbarSlots then
        -- 실제 Backpack/Character에 있는 Tool만 슬롯에 저장한다.
        local available, nextSlots, seen = {}, {}, {}
        local backpack = player:FindFirstChildOfClass("Backpack") or player:FindFirstChild("Backpack")
        local character = player.Character
        local function scanToolContainer(container)
            if not container then return end
            for _, child in ipairs(container:GetChildren()) do
                if child.ClassName == "Tool" then available[child.Name] = true end
            end
        end
        scanToolContainer(backpack)
        scanToolContainer(character)
        local valid = #payload == 5
        for index = 1, 5 do
            local name = payload[index]
            if type(name) ~= "string" or #name > 64 then valid = false break end
            if name ~= "" then
                if not available[name] or seen[name] then valid = false break end
                seen[name] = true
            end
            nextSlots[index] = name
        end
        if valid then d.HotbarSlots = nextSlots end
    elseif isSkinChange then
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
    elseif isAbility then
        chooseAbility(player, payload)
        return
    elseif isRebirthConfirm then
        rebirth(player)
        return
    elseif isRebirthCancel then
        sendState(player)
        return
    end
    sendState(player)
end)
Remotes.UpgradeRequest.OnServerEvent:Connect(function(player)
    if not player.Parent or not DataService.Get(player) or not allowActionRequest(player, "PickaxeUpgrade") then return end
    if currentAreaId(player) == "Lobby" and not canUseLobbyStation(player, "Pickaxe") then return end
    if currentAreaId(player) ~= "Lobby" then markStationUsed(player, "Pickaxe") end
    upgradePickaxe(player)
end)
Remotes.BagUpgradeRequest.OnServerEvent:Connect(function(player)
    if not player.Parent or not DataService.Get(player) or not allowActionRequest(player, "BagUpgrade") then return end
    if currentAreaId(player) == "Lobby" and not canUseLobbyStation(player, "Bag") then return end
    if currentAreaId(player) ~= "Lobby" then markStationUsed(player, "Bag") end
    upgradeBag(player)
end)
Remotes.ShopRequest.OnServerEvent:Connect(function(player, itemId)
    if not player.Parent or not DataService.Get(player) or not allowActionRequest(player, "RebirthShop") then return end
    if type(itemId) ~= "string" or #itemId == 0 or #itemId > 64 then return end
    buyShopUpgrade(player, itemId)
end)
Remotes.DailyRequest.OnServerEvent:Connect(function(player)
    if not player.Parent or not DataService.Get(player) or not allowActionRequest(player, "DailyReward") then return end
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
end)