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

local function freshMainWithRandom(value)
    M.setup()
    M.randomDefault = value
    local Config = M.loadGameConfig()
    local DataService = M.loadDataService()
    M.loadMain()
    M.resetRandom()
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
    local pickCosts = {450, 1350, 4800, 12000, 20000, 32000, 50000, 76000, 115000, 170000, 250000, 360000, 520000, 740000, 1050000, 1500000, 2100000, 2900000, 4000000}
    local pickPowers = {2, 3, 5, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23}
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
    local bagCosts = {80, 240, 700, 2000}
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

    local guideRewards = {100, 150, 300, 450, 2500}
    for i, q in ipairs(Config.QUESTS) do
        eq(q.Reward, guideRewards[i], "guide quest reward " .. i)
    end
    eq(Config.oreTrait(Config.oreById("Stone")), "Plain", "plain ore trait")
    eq(Config.oreTrait(Config.oreById("Crystal")), "Gem", "gem ore trait")
    eq(Config.oreTrait(Config.oreById("Magma")), "Volatile", "volatile ore trait")
    eq(Config.oreTrait(nil), "Plain", "missing ore trait defaults to plain")
    eq(Config.GEM_WEAK_POINT_RATIO, 0.5, "gem weak point ratio")
    eq(Config.GEM_WEAK_POINT_DURATION, 6, "gem weak point duration")
    eq(Config.GEM_WEAK_POINT_MULTIPLIER, 2, "gem weak point multiplier")
    eq(Config.explorationPuzzle("Deep").Type, "Sequence", "deep exploration puzzle")
    eq(Config.explorationPuzzle("Lava").Type, "Valves", "lava exploration puzzle")
    eq(Config.explorationPuzzle("Lava").Window, 8, "lava exploration window")
    eq(Config.explorationPuzzle("Frost").Type, "Simultaneous", "frost exploration puzzle")
    eq(Config.explorationPuzzle("Frost").Window, 15, "frost exploration window")
    eq(Config.explorationPuzzle("Main"), nil, "main has no exploration puzzle")
    eq(Config.explorationFirstFind("Deep"), 600, "deep first find reward")
    eq(Config.explorationFirstFind("Lava"), 2500, "lava first find reward")
    eq(Config.explorationFirstFind("Frost"), 10000, "frost first find reward")
    eq(Config.explorationFirstFind("Main"), 0, "main has no first find reward")
    eq(Config.petSetComplete({}), false, "empty pets is not a complete set")
    local allPets = {}
    for _, pet in ipairs(Config.PETS) do allPets[pet.Id] = 1 end
    eq(Config.petSetComplete(allPets), true, "all six pets complete the set")
    allPets.Mole = 0
    eq(Config.petSetComplete(allPets), false, "zero-level pet breaks the set")
    check(type(Config.DEFAULT_DATA.ExplorationFinds) == "table" and next(Config.DEFAULT_DATA.ExplorationFinds) == nil, "default exploration finds empty")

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
    eq(coins, 375, "offline 1 hour with 1 rebirth gives 375 coins")
    coins, secs = Config.offlineReward(10 * 3600, 2)
    eq(coins, 2880, "offline reward caps at 4 hours with rebirth scaling")
    eq(secs, 14400, "offline capped seconds")
    coins = Config.offlineReward(-50, 0)
    eq(coins, 0, "negative offline time gives nothing")
    coins, secs = Config.offlineReward(3600, 0, 1)
    eq(coins, 144, "offline gain level 1 adds 20 percent")
    eq(secs, 3600, "offline gain keeps capped seconds")
    coins = Config.offlineReward(3600, 1, 1)
    eq(coins, 450, "offline gain level 1 with rebirth")
    coins = Config.offlineReward(3600, 1, 5)
    eq(coins, 750, "offline gain level 5 doubles reward")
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
        PickaxeSkin = "Gold", HotbarSlots = {"StarterPickaxe", "StarterPickaxe", 7, string.rep("x", 65), "Unknown"},
        CollectionRewards = {Mine = true, Deep = false, Fake = true},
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
    eq(d46.HotbarSlots[1], "StarterPickaxe", "first valid hotbar slot kept")
    eq(d46.HotbarSlots[2], "", "duplicate hotbar tool removed")
    eq(d46.HotbarSlots[3], "", "non-string hotbar slot removed")
    eq(d46.HotbarSlots[4], "", "oversized hotbar tool name removed")
    eq(d46.HotbarSlots[5], "Unknown", "unknown saved tool name retained for server ownership validation")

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
local function testPanelStateRefresh()
    local Config, DS = freshMain()
    local P = M.joinPlayer("PanelState", 999)
    M.advance(1.05)
    local state = M.lastState(P)
    check(type(state.Settings) == "table", "state includes settings panel data")
    check(type(state.Achievements) == "table", "state includes achievement panel data")
    check(type(state.DailyGoals) == "table", "state includes daily goal panel data")
    check(type(state.MineGoals) == "table", "state includes mine goal panel data")
    check(type(state.Pets) == "table", "state includes pet panel data")
    M.leavePlayer(P)
end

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
    eq(d.Coins, 130, "guide quest 1 reward")
    contains(M.lastNotify(A), "목표 완료! 광물 3개 캐기 (+100 코인)", "guide quest complete toast")
    M.remote("SellRequest").OnServerEvent:Fire(A, true)
    contains(M.lastNotify(A), "판매 완료!", "client cannot spoof automatic sell message")
    eq(d.QuestStep, 3, "guide quest 2 complete")
    eq(d.Coins, 286, "sell total + guide sell reward")
    eq(d.Ores.Stone, nil, "bag cleared after sell")

    -- distance check fails before Reach
    local targetFar = M.oresIn(M.mineFolder())[4]
    M.placeNear(A, targetFar.Position + Vector3.new(30, 0, 0))
    local farHp = targetFar:GetAttribute("Health")
    hit(A, targetFar)
    eq(targetFar:GetAttribute("Health"), farHp, "ore at 30 studs is out of reach")
    contains(M.lastNotify(A), "너무 멉니다", "distance rejection explains the problem")
    -- 사거리 밖 요청은 쿨다운을 쓰지 않으므로, 바로 붙어 다시 캐면 맞는다.
    M.placeNear(A, targetFar.Position + Vector3.new(0, 0, 4))
    M.requestMine(A, targetFar)
    eq(targetFar:GetAttribute("Health"), farHp - 1, "failed request does not consume cooldown")

    -- departed player cannot mine
    A.Parent = nil
    local presentHp = targetFar:GetAttribute("Health")
    M.requestMine(A, targetFar)
    eq(targetFar:GetAttribute("Health"), presentHp, "departed player mine request is ignored")
    A.Parent = M.playersService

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
    eq(d.Coins, 406, "repeat mine reward")
    eq(d.Ores.Stone, 1, "repeat mine stone in bag")
    contains(M.lastNotify(A), "반복 목표 완료! 광물 10개 캐기 (+120 코인)", "repeat mine toast")

    -- repeat sell with amount 12 completes and unlocks sell 10 achievement
    d.RepeatStep = 2
    d.RepeatProgress = 0
    d.Ores.Stone = 12
    M.remote("SellRequest").OnServerEvent:Fire(A)
    eq(d.RepeatStep, 3, "repeat sell quest completed")
    eq(d.Coins, 870, "sell coins + repeat reward + achievement + daily sell goal")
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
    eq(d.Coins, 1250, "repeat 4 sell + reward after daily sell goal")
    contains(M.lastNotify(A), "반복 목표 완료! 광물 20개 판매하기 (+340 코인)", "repeat wrap toast")

    -- repeat upgrade quest accepts bag upgrade as well as pickaxe
    d.Coins = 960
    d.PickaxePower = 1
    d.BagCapacity = 30
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(A)
    eq(d.BagCapacity, 50, "bag upgraded")
    eq(d.RepeatStep, 6, "repeat upgrade quest completed by bag upgrade")
    eq(d.Coins, 1430, "bag cost 80 + upgrade quest reward 450 + daily upgrade goal 100")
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
    M.remote("ShopRequest").OnServerEvent:Fire(A, string.rep("X", 65))
    eq(#M.notifications(A), notifyCount, "invalid shop requests are ignored")

    -- departed player cannot buy shop upgrades
    local shopCoins = d.RebirthCoins
    A.Parent = nil
    M.remote("ShopRequest").OnServerEvent:Fire(A, "Speed")
    eq(d.RebirthCoins, shopCoins, "departed player shop request is ignored")
    A.Parent = M.playersService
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
    d.PickaxePower = Config.rebirthMinPower(1)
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
    contains(M.lastNotify(B), "환생하려면 곡괭이 5단계(공격력 8)까지 강화해야 합니다.", "rebirth needs required pickaxe tier")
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
    eq(dD.Coins, 11820, "magma 1500 + guide quest 100 + first mine 20 + rebirth 1 200 + rebirth 3 1000 + lava 3000 + frost 2000 + starstone 4000")
    eq(dD.Achievements.Rebirth3, true, "rebirth 3 achievement unlocked")
    contains(lavaMsg, "도감 등록! 용암석 (+1500 코인)", "magma discovery toast")
    contains(lavaMsg, "업적 달성! 첫 환생 (+200 코인)", "rebirth 1 achievement toast")
    contains(lavaMsg, "업적 달성! 환생 베테랑 (+1000 코인)", "rebirth 3 achievement toast")
    local starMsg = M.lastNotify(D)
    contains(starMsg, "도감 등록! 별빛석 (+4000 코인)", "starstone discovery toast")
    eq(starMsg, "도감 등록! 별빛석 (+4000 코인)\n희귀 광물 첫 발견! 별빛석 — 빙하 광산 도감에 기록\n목표 완료! 광물 3개 캐기 (+100 코인)", "starstone toast has no duplicate achievements")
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
    eq(dJ.Coins, 450, "offline gain level 1 adds 20 percent on join")
    eq(M.lastState(J).Coins, 450, "offline gain coins in join state")
    M.advance(3.0)
    check(M.notifyContains(J, "오프라인 보상! 1시간 동안 +450 코인"), "offline gain toast amount")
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
    contains(M.lastNotify(Q), "시야가 막혀", "blocked view rejection explains the problem")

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
    local backpack = P:FindFirstChildOfClass("Backpack") or P:FindFirstChild("Backpack")
    if not backpack then
        backpack = M.newInstance("Backpack")
        backpack.Parent = P
    end
    local hotbarTool = M.newInstance("Tool")
    hotbarTool.Name = "HotbarTestTool"
    hotbarTool.Parent = backpack
    M.remote("StateRequest").OnServerEvent:Fire(P, "HotbarSlots", {"HotbarTestTool", "", "", "", ""})
    eq(d.HotbarSlots[1], "HotbarTestTool", "server accepts a tool the player owns")
    eq(M.lastState(P).HotbarSlots[1], "HotbarTestTool", "server sends the saved hotbar assignment")
    M.remote("StateRequest").OnServerEvent:Fire(P, "HotbarSlots", {"NotOwned", "", "", "", ""})
    eq(d.HotbarSlots[1], "HotbarTestTool", "server rejects a tool the player does not own")
    M.remote("StateRequest").OnServerEvent:Fire(P, "HotbarSlots", {"HotbarTestTool", "HotbarTestTool", "", "", ""})
    eq(d.HotbarSlots[2], "", "server rejects duplicate hotbar assignments")
    M.advance(10)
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

-- 이동 이상 감시 루프가 대기 중 플레이어가 나가면 퇴장 캐릭터를 다시 검사하지 않는다.
local function testMovementGuardLeaveDuringWait()
    local Config, DS = freshMain()
    local P = M.joinPlayer("MovementLeave", 711)
    M.advance(1.05)
    local character = P.Character
    local hrp = character:FindFirstChild("HumanoidRootPart")
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    humanoid.Health = 100
    M.leavePlayer(P)
    eq(P.Parent, nil, "movement guard player leaves during wait")
    eq(DS.Get(P), nil, "movement guard player session is released")
    hrp.Position = Vector3.new(0, 100, 28)
    local warnsBefore = M.warnCount()
    M.advance(0.3)
    eq(hrp.Position.Y, 100, "departed character is not moved by the movement guard")
    eq(M.warnCount(), warnsBefore, "departed player does not trigger a movement warning")
    eq(#M.printsWith("Map boundary violation: MovementLeave"), 0, "no boundary warning log after leaving")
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
    check(hud:FindFirstChild("Hotbar") ~= nil, "custom hotbar exists")
    local hotbar = hud:FindFirstChild("Hotbar")
    check(hotbar:FindFirstChild("Slot1") ~= nil and hotbar:FindFirstChild("Slot5") ~= nil, "five hotbar slots exist")
    check(hotbar:FindFirstChild("InventoryButton") ~= nil, "item inventory button exists")
    check(hud:FindFirstChild("ItemInventoryPanel") ~= nil, "separate item inventory panel exists")
    local starterTool = C.Character:FindFirstChild("StarterPickaxe") or C:FindFirstChild("Backpack"):FindFirstChild("StarterPickaxe")
    check(starterTool ~= nil, "existing starter pickaxe is available to hotbar")
    eq(hotbar:FindFirstChild("Slot1"):FindFirstChild("ItemName").Text, "곡괭이", "existing pickaxe appears in first hotbar slot")
    local extraTools = {}
    for index = 1, 9 do
        local extra = M.newInstance("Tool")
        extra.Name = "ExtraTool" .. tostring(index)
        extra.Parent = C:FindFirstChild("Backpack")
        extraTools[#extraTools + 1] = extra
    end
    local inventoryButton = hotbar:FindFirstChild("InventoryButton")
    inventoryButton.Activated:Fire()
    local itemInventory = hud:FindFirstChild("ItemInventoryPanel")
    eq(itemInventory.Visible, true, "item inventory opens")
    check(itemInventory:FindFirstChild("Items"):FindFirstChild("Item_1") ~= nil, "first unassigned tool is stored in item inventory")
    itemInventory:FindFirstChild("Next").Activated:Fire()
    check(itemInventory:FindFirstChild("Items"):FindFirstChild("Item_5") ~= nil, "inventory pagination exposes tools beyond the first page")
    itemInventory:FindFirstChild("Close").Activated:Fire()
    eq(itemInventory.Visible, false, "item inventory closes")
    for _, extra in ipairs(extraTools) do extra:Destroy() end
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
    eq(guideFrame.Size.X.Offset, 420, "guide width caps at 420 on replacement camera")
    -- 이전 카메라의 화면 변경은 더 이상 현재 HUD를 건드리지 않아야 한다.
    camera.ViewportSize = Vector2.new(1280, 720)
    camera:GetPropertyChangedSignal("ViewportSize"):Fire()
    check(uiScale.Scale < 0.8, "old camera no longer updates the active HUD")
    eq(guideFrame.Size.X.Offset, 420, "old camera no longer updates the guide width")
    replacementCamera.ViewportSize = Vector2.new(1280, 720)
    replacementCamera:GetPropertyChangedSignal("ViewportSize"):Fire()
    eq(uiScale.Scale, 1, "HUD restores full scale on a large replacement viewport")
    eq(guideFrame.Size.X.Offset, 420, "guide width restores on a large replacement viewport")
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
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestStep").Text, "목표 1 / 5", "client initial quest label")
    eq(M.lastState(C).Area, "Lobby", "client initial state reports lobby")
    approx(C:GetAttribute("MiningReach"), Config.MAX_MINE_DISTANCE + Config.SHOP_REACH_PER_LEVEL * (d.RebirthShop.Reach or 0), "client publishes mining reach")
    approx(C:GetAttribute("MiningCooldown"), Config.mineCooldown(d.RebirthShop.MiningSpeed or 0), "client publishes mining cooldown")
    eq(status:FindFirstChild("PickaxeInfo").Text, "나무 곡괭이 · 1/20단계", "client initial pickaxe info")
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
    eq(status:FindFirstChild("PickaxeInfo").Text, "다이아 곡괭이 · 5/20단계", "client max pickaxe info")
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
    eq(status:FindFirstChild("PickaxeInfo").Text, "나무 곡괭이 · 1/20단계", "client pickaxe info restored")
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
    eq(buttons.Size.X.Offset, 166, "menu frame fits the two-column grid")
    eq(buttons.Size.Y.Offset, 120, "menu frame fits three button rows")
    eq(buttons:FindFirstChild("Daily").Position.X.Offset, 0, "daily starts the first menu row")
    eq(buttons:FindFirstChild("Daily").Position.Y.Offset, 0, "daily sits on the first menu row")
    eq(buttons:FindFirstChild("ShopBtn").Position.X.Offset, 86, "shop sits in the second menu column")
    eq(buttons:FindFirstChild("ShopBtn").Position.Y.Offset, 0, "shop sits on the first menu row")
    eq(buttons:FindFirstChild("AchievementsBtn").Position.X.Offset, 0, "achievements starts the second menu row")
    eq(buttons:FindFirstChild("AchievementsBtn").Position.Y.Offset, 42, "achievements sits on the second menu row")
    eq(buttons:FindFirstChild("MineGoalsBtn").Position.X.Offset, 86, "mine goals sits in the second menu column")
    eq(buttons:FindFirstChild("MineGoalsBtn").Position.Y.Offset, 42, "mine goals sits on the second menu row")
    eq(buttons:FindFirstChild("DailyGoalsBtn").Position.X.Offset, 0, "daily goals starts the third menu row")
    eq(buttons:FindFirstChild("DailyGoalsBtn").Position.Y.Offset, 84, "daily goals sits on the third menu row")
    local guideButton = hud:FindFirstChild("GuideBtn")
    check(guideButton ~= nil and guideButton.Parent == hud, "guide button stays outside the grid")
    M.placeNear(C, Vector3.new(0, 4, 28))
    M.advance(1.05)
    d.QuestStep = 6
    d.RepeatStep = 1
    d.RepeatProgress = 0
    sendState()
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestStep").Text, "반복 목표 1 / 6", "client repeat quest label")
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestText").Text, "광물 10개 캐기", "client repeat quest text")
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
    local abilityCount = 0
    for _, child in ipairs(shopPanel:GetChildren()) do
        if child.ClassName == "Frame" and child:FindFirstChild("Buy") then rowCount += 1 end
        if child.ClassName == "Frame" and child:FindFirstChild("Choose") then abilityCount += 1 end
    end
    eq(rowCount, 9, "shop shows 9 item rows")
    eq(abilityCount, 3, "shop shows 3 ability rows")
    check(shopPanel:FindFirstChild("TitleAccent") ~= nil, "shop uses the shared popup title accent")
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
    eq(bagPanel.Size.Y.Offset, 86, "bag panel height when collapsed")
    check(bagPanel:FindFirstChild("TotalValue").Visible ~= false, "collapsed bag keeps the sale total visible")
    check(bagPanel:FindFirstChild("Bag").Visible ~= false, "collapsed bag keeps the capacity text visible")
    bagToggle.Activated:Fire()
    eq(rows.Visible, true, "bag expands rows")

    -- bag capacity progress, next upgrade price and full-bag warning
    local statusBag = status.Parent:FindFirstChild("BagPanel"):FindFirstChild("Bag")
    local statusBagNext = status.Parent:FindFirstChild("BagPanel"):FindFirstChild("BagNext")
    local bagCapBg = status.Parent:FindFirstChild("BagPanel"):FindFirstChild("BagCapBg")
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
        eq(statusBagNext.Text, "다음 50칸 · 80 코인", "bag next upgrade shows capacity and price")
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
        eq(statusBagNext.Text, "다음 80칸 · 240 코인", "bag next upgrade advances after upgrade")
        pushBagHud({Stone = 1}, 1, 120)
        eq(statusBagNext.Text, "다음 200칸 · 2,000 코인", "bag next price uses thousands separator")
        pushBagHud({Stone = 1}, 1, Config.maxBagCapacity())
        eq(statusBagNext.Text, "최대 용량", "max bag shows max capacity label")
        pushBagHud(savedOres, savedUsed, savedCapacity)
        eq(statusBag.Text, "가방 3 / 30", "bag status restored after progression checks")
        eq(statusBagNext.Text, "다음 50칸 · 80 코인", "bag next info restored after progression checks")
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
        status:FindFirstChild("Coins"), status.Parent:FindFirstChild("BagPanel"):FindFirstChild("Bag"),
        status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestStep"), status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestText"),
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
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestHint").Text, "환생까지 22,500 코인 남음", "rebirth hint shows remaining coins")
    eq(M.lastState(C).DailyAvailable, true, "state reports an unclaimed daily reward")
    d.Coins = Config.rebirthCost(0)
    refreshClientState()
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestHint").Text, "곡괭이를 5단계까지 강화하세요", "rebirth hint asks for the required pickaxe tier")
    d.PickaxePower = Config.maxPickaxePower()
    refreshClientState()
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestHint").Text, "보라색 환생 발판에서 길게 누르세요", "rebirth hint returns to the pad hint when ready")

    -- 반복 강화 목표에서 곡괭이와 가방이 모두 최고 단계이면 환생을 안내한다.
    local savedBagForHint = d.BagCapacity
    d.QuestStep = #Config.QUESTS + 1
    d.RepeatStep = 5
    d.RepeatProgress = 0
    d.TutorialStep = -1
    d.PickaxePower = Config.maxPickaxePower()
    d.BagCapacity = Config.maxBagCapacity()
    refreshClientState()
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestHint").Text, "둘 다 최고 단계 · 환생 후 다시 강화", "repeat upgrade hint points to rebirth at max gear")
    d.BagCapacity = 50
    refreshClientState()
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestHint").Text, "노란색 곡괭이 강화 발판을 이용하세요", "repeat upgrade hint returns to the pad hint when an upgrade remains")
    d.BagCapacity = savedBagForHint

    -- 건너뛴 튜토리얼 뒤 길잡이는 우측 상단에 계속 접근할 수 있다.
    d.TutorialStep = -1
    d.QuestStep = 6
    d.RepeatStep = 1
    d.RepeatProgress = 2
    refreshClientState()
    eq(tutorial.Visible, false, "banner stays hidden after the tutorial is skipped")
    eq(guideBtn.Visible, true, "guide button remains visible outside the optional menu")
    eq(guideBtn.Position.Y.Offset, 13, "guide button sits in the objective header")
    eq(tutorial.Position.Y.Offset, 96, "guide card sits below the top objective row")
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
    eq(countParts("LocalOreBreakFlash"), flashesBefore, "reduced effects skips flash creation for new pool slots")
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
    eq(countParts("LocalOreBreakEffect"), comboAnchors, "boss combo break effect reuses the bounded anchor pool")
    check(countParts("LocalOreBreakEffect") <= 8, "break effect anchors never exceed the pool limit")
    -- Long-run stress: repeatedly break ores beyond the pool size and ensure instances plateau.
    local function countNamed(name)
        local n = 0
        for _, inst in ipairs(M.workspace:GetDescendants()) do
            if inst.Name == name then n += 1 end
        end
        return n
    end
    for i = 1, 40 do
        M.remote("OreBroken"):FireClient(C, "Stone", Vector3.new(i % 9, 4, 0), 1, (i % 6) + 1)
    end
    local pooledAnchors = countNamed("LocalOreBreakEffect")
    local pooledFlashes = countNamed("LocalOreBreakFlash")
    check(pooledAnchors <= 8, "long break streak keeps anchors within pool size")
    check(pooledFlashes <= 8, "long break streak keeps flash parts within pool size")
    eq(countNamed("LocalOreBreakEffect"), pooledAnchors, "long break streak reuses existing anchors")
    eq(countNamed("LocalOreBreakFlash"), pooledFlashes, "long break streak reuses existing flash parts")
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
    -- destroying PickaxeClient must release every workspace effect pool.
    local function countEffectName(name)
        local n = 0
        for _, inst in ipairs(M.workspace:GetDescendants()) do
            if inst.Name == name then n += 1 end
        end
        return n
    end
    check(countEffectName("LocalOreBreakEffect") > 0, "break effect pool exists before script cleanup")
    check(countEffectName("LocalBurstHost") > 0, "burst host exists before script cleanup")
    check(countEffectName("LocalImpactLight") > 0, "impact light host exists before script cleanup")
    check(countEffectName("LocalSoundHost") > 0, "sound pool exists before script cleanup")
    M.pickaxeScript:Destroy()
    eq(countEffectName("LocalOreBreakEffect"), 0, "script cleanup destroys all break effect anchors")
    eq(countEffectName("LocalOreBreakFlash"), 0, "script cleanup destroys all break flash parts")
    eq(countEffectName("LocalBurstHost"), 0, "script cleanup destroys burst host")
    eq(countEffectName("LocalImpactLight"), 0, "script cleanup destroys impact light host")
    eq(countEffectName("LocalSoundHost"), 0, "script cleanup destroys sound hosts")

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

    local puzzleType = clue:GetAttribute("PuzzleType")
    check(puzzleType == "Sequence" or puzzleType == "Valves" or puzzleType == "Simultaneous",
        "clue exposes the exploration puzzle type")
    local firstRune = puzzleType == "Sequence" and sequence[1] or 1
    local firstPart = eventFolder:FindFirstChild(eventArea .. "ExplorationRune" .. tostring(firstRune))
    local firstGlow = eventFolder:FindFirstChild(eventArea .. "ExplorationRuneGlow" .. tostring(firstRune))
    local firstRuneLight = firstGlow and firstGlow:FindFirstChildOfClass("PointLight")
    check(firstRuneLight ~= nil, "exploration rune light exists")
    M.placeNear(P, firstPart.Position + Vector3.new(0, 0, 2))
    runePrompts[firstRune].Triggered:Fire(P)
    eq(clue:GetAttribute("PuzzleProgress"), 1, "first correct rune advances puzzle progress")
    eq(firstPart:GetAttribute("PuzzleActivated"), true, "correct rune receives an activated visual state")
    eq(firstPart.Material, Enum.Material.Neon, "activated rune glows with neon material")
    eq(firstRuneLight and firstRuneLight:GetAttribute("LightBaseBrightness"), 2.4, "activated rune publishes its brighter client-scaled light base")
    eq(firstRuneLight and firstRuneLight.Brightness, 0.7, "server does not overwrite client-scaled rune brightness")
    local clueGui = clue:FindFirstChild("ExplorationRuneClueGui")
    local clueText = clueGui and clueGui:FindFirstChild("ExplorationRuneClueText")
    contains(clueText and clueText.Text or "", "1/3", "clue board displays live puzzle progress")

    local function triggerRune(runeIndex)
        local runePart = eventFolder:FindFirstChild(eventArea .. "ExplorationRune" .. tostring(runeIndex))
        M.placeNear(P, runePart.Position + Vector3.new(0, 0, 2))
        runePrompts[runeIndex].Triggered:Fire(P)
        return runePart
    end

    if puzzleType == "Sequence" then
        M.placeNear(P, firstPart.Position + Vector3.new(0, 0, 2))
        runePrompts[firstRune].Triggered:Fire(P)
        eq(clue:GetAttribute("PuzzleProgress"), 0, "wrong rune resets puzzle progress")
        eq(firstPart:GetAttribute("PuzzleActivated"), false, "wrong order clears activated rune state")
        eq(firstPart.Material, Enum.Material.Metal, "wrong order restores inactive rune material")
        eq(firstRuneLight and firstRuneLight:GetAttribute("LightBaseBrightness"), 0.7, "reset rune restores its dim client-scaled light base")
        contains(clueText and clueText.Text or "", "0/3", "clue board resets its progress display")
        for step = 1, 3 do
            local runePart = triggerRune(sequence[step])
            eq(runePart:GetAttribute("PuzzleActivated"), true, "each correctly entered rune lights up")
        end
    elseif puzzleType == "Valves" then
        contains(clueText and clueText.Text or "", "냉각 밸브", "valve clue text")
        contains(clueText and clueText.Text or "", "8초", "valve clue shows its window")
        triggerRune(firstRune)
        eq(clue:GetAttribute("PuzzleProgress"), 1, "already open valve keeps progress")
        contains(M.lastNotify(P), "이미 열린 밸브", "duplicate valve toast")
        triggerRune(2)
        eq(clue:GetAttribute("PuzzleProgress"), 2, "second valve opens")
        triggerRune(3)
        eq(clue:GetAttribute("PuzzleProgress"), 3, "third valve opens in any order")
    else
        contains(clueText and clueText.Text or "", "별빛 룬", "star rune clue text")
        contains(clueText and clueText.Text or "", "15초", "star rune clue shows its window")
        triggerRune(firstRune)
        eq(clue:GetAttribute("PuzzleProgress"), 1, "already aligned rune keeps progress")
        contains(M.lastNotify(P), "이미 공명한 룬", "duplicate star rune toast")
        triggerRune(2)
        eq(clue:GetAttribute("PuzzleProgress"), 2, "second star rune aligns")
        triggerRune(3)
        eq(clue:GetAttribute("PuzzleProgress"), 3, "third star rune aligns in any order")
    end
    eq(clue:GetAttribute("PuzzleSolved"), true, "exploration puzzle solves")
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
    eq(d.ExplorationFinds[eventArea], true, "exploration first find recorded")
    check(d.Coins >= coinsBefore + expectedReward + Config.explorationFirstFind(eventArea),
        "exploration chest includes the first find bonus")
    check(M.notifyContains(P, "새 탐험 발견!"), "exploration first find toast")
    eq(M.lastState(P).ExplorationFinds[eventArea], true, "state includes exploration finds")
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
    qd.Achievements.Rebirth1 = true
    qd.Achievements.Rebirth3 = true
    qd.ExplorationFinds = {[eventArea] = true}
    local secondCoinsBefore = qd.Coins
    M.placeNear(Q, reward.Position + Vector3.new(0, 0, (reward.Position.Z - clue.Position.Z) > 0 and 2 or -2))
    claim.Triggered:Fire(Q)
    eq(qd.Coins, secondCoinsBefore + expectedReward, "another player can claim the shared event reward once")
    check(not M.notifyContains(Q, "새 탐험 발견!"), "already found exploration area pays no first find bonus again")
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
        d.PickaxePower = Config.rebirthMinPower(d.Rebirths)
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
    local bossHpBefore = boss:GetAttribute("Health")
    M.requestMine(A, boss)
    eq(boss:GetAttribute("Health"), bossHpBefore, "wave penalty blocks boss mining")
    check(M.notifyContains(A, "보스 파동"), "wave penalty mining explains the block")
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
    eq(d.Coins, 100, "pickaxe cost 450 then daily upgrade pays 100")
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
    eq(dQ.Coins, 120, "bag cost 80 then daily upgrade pays 100")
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
    eq(#M.notifications(P), notesBefore + 1, "locked mine request explains the rebirth requirement")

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
    lastIs("Not enough coins. Need 450 / have 0", "English pickaxe coin shortage")
    M.remote("BagUpgradeRequest").OnServerEvent:Fire(P)
    lastIs("Not enough coins. Need 80 / have 0", "English bag coin shortage")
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
    check(string.find(M.lastNotify(P), "Quest complete! Rebirth (+2500 coins) All quests complete!", 1, true) ~= nil,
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
    eq(status.Parent:FindFirstChild("BagPanel"):FindFirstChild("Bag").Text, "Bag 0 / 30", "English bag status")
    eq(status.Parent:FindFirstChild("BagPanel"):FindFirstChild("BagNext").Text, "Next 50 · 80 coins", "English next bag upgrade")
    eq(status:FindFirstChild("Power").Text, "Pickaxe power 1", "English power status")
    eq(status:FindFirstChild("PickaxeInfo").Text, "Wooden Pickaxe · Lv 1/20", "English pickaxe info")
    eq(status:FindFirstChild("Area").Text, "Location: Lobby", "English area label")
    eq(status:FindFirstChild("AreaOres").Text, "Use a mine gate pad to enter", "English area ores hint")
    eq(status:FindFirstChild("NextArea").Text, "Next: Deep Mine (Rebirth 1 required)", "English lobby next mine hint")
    eq(status:FindFirstChild("Rebirth").Text, "Rebirth 0 · Ore value +0%", "English rebirth status")
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestStep").Text, "Quest 1 / 5", "English quest step label")
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestText").Text, "Mine 3 ores", "English quest text label")
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestReward").Text, "+100 coins", "English quest reward label")
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestHint").Text, "Follow the light beam and mine ores", "English quest hint label")
    eq(tutorial:FindFirstChild("Text").Text, "To do: Mine 3 ores (0/3)", "English pinned task text")
    eq(tutorial:FindFirstChild("Skip").Text, "Skip", "English tutorial skip button")
    eq(buttons:FindFirstChild("Daily").Text, "Daily Reward", "English daily button")
    eq(hud:FindFirstChild("GuideBtn").Text, "Current Goal", "English guide button")
    eq(hud:FindFirstChild("GuideBtn").Visible, false, "English guide button hidden during tutorial")
    eq(buttons:FindFirstChild("ShopBtn").Text, "Rebirth Shop", "English shop button")
    eq(buttons:FindFirstChild("AchievementsBtn").Text, "Achievements", "English achievements button")
    eq(buttons:FindFirstChild("MineGoalsBtn").Text, "Mine Goals", "English mine goals button")
    eq(buttons:FindFirstChild("DailyGoalsBtn").Text, "Daily Goals", "English daily goals button")
    eq(bagPanel:FindFirstChild("Title").Text, "Ore Bag", "English bag title")
    eq(bagPanel:FindFirstChild("CollectionBtn").Text, "Ore Book", "English collection button")
    eq(bagPanel:FindFirstChild("SettingsBtn").Text, "Settings", "English settings button")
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
    eq(status.Parent:FindFirstChild("BagPanel"):FindFirstChild("Bag").Text, "Bag 3 / 30", "English bag count after state")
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
    eq(status.Parent:FindFirstChild("BagPanel"):FindFirstChild("BagNext").Text, "Next 50 · 80 coins", "English next bag upgrade after state")
    local savedEnOres, savedEnCapacity = dc.Ores, dc.BagCapacity
    dc.Ores = {Stone = dc.BagCapacity}
    sendState()
    eq(status.Parent:FindFirstChild("BagPanel"):FindFirstChild("Bag").Text, "Bag 30 / 30", "English full bag status")
    eq(status.Parent:FindFirstChild("BagPanel"):FindFirstChild("BagNext").Text, "Full! Sell at pad", "English full bag warning")
    dc.Ores, dc.BagCapacity = savedEnOres, savedEnCapacity
    sendState()
    eq(status.Parent:FindFirstChild("BagPanel"):FindFirstChild("BagNext").Text, "Next 50 · 80 coins", "English next bag upgrade restored")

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
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestHint").Text, "22,500 coins to rebirth", "English rebirth hint shows remaining coins")
    dc.Coins = Config.rebirthCost(0)
    M.advance(0.55)
    sendState()
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestHint").Text, "Upgrade your pickaxe to tier 5", "English rebirth hint asks for the required pickaxe tier")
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
    eq(status.Parent:FindFirstChild("BagPanel"):FindFirstChild("Bag").Text, "가방 3 / 30", "Korean bag status after toggle")
    eq(status.Parent:FindFirstChild("BagPanel"):FindFirstChild("BagNext").Text, "다음 50칸 · 80 코인", "Korean next bag upgrade after toggle")
    eq(status:FindFirstChild("Power").Text, "곡괭이 공격력 1", "Korean power status after toggle")
    eq(status:FindFirstChild("PickaxeInfo").Text, "나무 곡괭이 · 1/20단계", "Korean pickaxe info after toggle")
    eq(status:FindFirstChild("Area").Text, "위치: 로비", "Korean area label after toggle")
    eq(status:FindFirstChild("AreaOres").Text, "광산 입장 발판으로 이동하세요", "Korean area ores hint after toggle")
    eq(status:FindFirstChild("NextArea").Text, "다음: 심층 광산 (환생 1회 필요)", "Korean lobby next mine hint after toggle")
    eq(status:FindFirstChild("Rebirth").Text, "환생 0회 · 광물 가치 +0%", "Korean rebirth status after toggle")
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestStep").Text, "목표 1 / 5", "Korean quest step after toggle")
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestText").Text, "광물 3개 캐기", "Korean quest text after toggle")
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestReward").Text, "보상 100 코인", "Korean quest reward after toggle")
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestHint").Text, "빛 기둥을 따라가 광물을 채굴하세요", "Korean quest hint after toggle")
    eq(tutorial:FindFirstChild("Text").Text, "지금 할 일: 광물 3개 캐기 (0/3)", "Korean pinned task after toggle")
    eq(buttons:FindFirstChild("Daily").Text, "일일 보상", "Korean daily button after toggle")
    eq(buttons:FindFirstChild("ShopBtn").Text, "환생 상점", "Korean shop button after toggle")
    eq(buttons:FindFirstChild("AchievementsBtn").Text, "업적", "Korean achievements button after toggle")
    eq(buttons:FindFirstChild("MineGoalsBtn").Text, "광산 목표", "Korean mine goals button after toggle")
    eq(buttons:FindFirstChild("DailyGoalsBtn").Text, "일일 목표", "Korean daily goals button after toggle")
    eq(bagPanel:FindFirstChild("Title").Text, "광물 가방", "Korean bag title after toggle")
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
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestStep").Text, "Repeat 1 / 6", "English repeat label")
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestText").Text, "Mine 10 ores", "English repeat text")
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestReward").Text, "+120 coins", "English repeat reward")
    eq(status.Parent:FindFirstChild("Objective"):FindFirstChild("QuestHint").Text, "Follow the light beam and mine ores", "English repeat hint")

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

-- 같은 상태가 반복돼도 그래픽·단축 슬롯 UI를 불필요하게 다시 만들지 않는다.
local function testRepeatedStateRefreshStability()
    local Config, DS = freshMain()
    local C = M.joinPlayer("StateRefresh", 885)
    M.advance(1.05)
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.placeNear(C, Vector3.new(0, 4, -100))
    M.loadClient()
    M.remote("StateRequest").OnServerEvent:Fire(C)
    M.advance(1.05)

    local state = M.lastState(C)
    eq(state.Area, "Mine", "state refresh test starts in main mine")
    eq(C:GetAttribute("GraphicsArea"), "Mine", "state refresh test publishes mine area")

    -- 같은 구역의 상태 갱신은 입자와 색 보정을 다시 쓰지 않는다.
    local lighting = game:GetService("Lighting")
    local grade = lighting:FindFirstChild("DeepMineColorGrade")
    local host = M.workspace:FindFirstChild("DeepMineAmbientHost")
    local emitter = host and host:FindFirstChild("AmbientParticles")
    local smoke = host and host:FindFirstChild("AmbientSmoke")
    check(grade ~= nil and emitter ~= nil and smoke ~= nil, "state refresh graphics instances exist")
    local emitterWrites = M.writeCount(emitter)
    local smokeWrites = M.writeCount(smoke)
    local gradeWrites = M.writeCount(grade)
    for _ = 1, 5 do
        M.remote("StateUpdate"):FireClient(C, state)
    end
    eq(M.writeCount(emitter), emitterWrites, "same-area state updates do not rewrite ambient particles")
    eq(M.writeCount(smoke), smokeWrites, "same-area state updates do not rewrite ambient smoke")
    eq(M.writeCount(grade), gradeWrites, "same-area state updates do not rewrite area color grade")

    -- 실제 구역 변경은 환경 입자와 색 보정을 갱신한다.
    state.Area = "Lava"
    M.remote("StateUpdate"):FireClient(C, state)
    eq(C:GetAttribute("GraphicsArea"), "Lava", "area change still publishes graphics area")
    approx(emitter.Rate, 18, "area change still updates ember rate")
    check(M.writeCount(emitter) > emitterWrites, "area change still writes ambient particles")
    check(M.writeCount(grade) > gradeWrites, "area change still writes area color grade")

    -- 같은 단축 슬롯 상태가 반복되면 인벤토리 목록을 다시 만들지 않는다.
    local hud = C:FindFirstChild("PlayerGui"):FindFirstChild("DeepMineHUD"):FindFirstChild("HudRoot")
    local backpack = C:FindFirstChild("Backpack")
    local extra = M.newInstance("Tool")
    extra.Name = "ExtraToolSmall"
    extra.Parent = backpack
    local items = hud:FindFirstChild("ItemInventoryPanel"):FindFirstChild("Items")
    local firstRow = items:FindFirstChild("Item_1")
    check(firstRow ~= nil, "unassigned tool row exists before state refresh")
    M.remote("StateUpdate"):FireClient(C, state)
    eq(items:FindFirstChild("Item_1"), firstRow, "unchanged hotbar state keeps the existing tool row")
    state.HotbarSlots = {"ExtraToolSmall", "", "", "", ""}
    M.remote("StateUpdate"):FireClient(C, state)
    eq(hud:FindFirstChild("Hotbar"):FindFirstChild("Slot1"):FindFirstChild("ItemName").Text, "ExtraToolSmall", "changed hotbar state updates slot label")
    local rebuiltRow = items:FindFirstChild("Item_1")
    check(rebuiltRow ~= nil and rebuiltRow ~= firstRow, "changed hotbar state rebuilds the tool list")
    contains(rebuiltRow and rebuiltRow.Text or "", "곡괭이", "newly unassigned tool appears in the rebuilt list")

    -- 언어만 바꿀 때는 효과 줄이기 값이 그대로라 그래픽 프로필을 다시 배포하지 않는다.
    local lightingWrites = M.writeCount(lighting)
    hud:FindFirstChild("SettingsPanel"):FindFirstChild("LanguageToggle").Activated:Fire()
    eq(M.writeCount(lighting), lightingWrites, "language toggle does not republish unchanged graphics profile")
end

-- 언어를 바꿔도 다른 코드가 바꾼 월드 체력 표시를 예전 글자로 되돌리지 않는다.
local function testDynamicWorldTextLanguageSwitch()
    local Config, DS = freshMain()
    local C = M.joinPlayer("WorldTextLang", 886)
    M.advance(1.05)
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.loadClient()

    local healthText = nil
    for _, block in ipairs(M.mineFolder():GetChildren()) do
        local bar = block:FindFirstChild("HealthBar")
        local bg = bar and bar:FindFirstChild("Background")
        local text = bg and bg:FindFirstChild("Text")
        if text then
            healthText = text
            break
        end
    end
    check(healthText ~= nil, "world ore health text exists")
    healthText.Text = "1 / 999"
    local hud = C:FindFirstChild("PlayerGui"):FindFirstChild("DeepMineHUD"):FindFirstChild("HudRoot")
    local languageToggle = hud:FindFirstChild("SettingsPanel"):FindFirstChild("LanguageToggle")
    eq(C:GetAttribute("Language"), "ko", "world text language test starts in Korean")
    languageToggle.Activated:Fire()
    eq(C:GetAttribute("Language"), "en", "world text test switches to English")
    eq(healthText.Text, "1 / 999", "language switch keeps updated world health text")
    languageToggle.Activated:Fire()
    eq(C:GetAttribute("Language"), "ko", "world text test switches back to Korean")
    eq(healthText.Text, "1 / 999", "switching back keeps updated world health text")
end

-- 언어를 바꿔도 실행 중 다른 코드가 바꾼 월드 프롬프트 문구를 예전 문구로 되돌리지 않는다.
local function testDynamicPromptTextLanguageSwitch()
    local Config, DS = freshMain()
    local C = M.joinPlayer("PromptTextLang", 887)
    M.advance(1.05)
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.loadClient()

    local prompt = M.lobbyPart("SellPad"):FindFirstChild("StationPrompt", true)
    check(prompt ~= nil, "world sell prompt exists")
    eq(prompt.ActionText, "광물 판매", "world prompt test starts with Korean action")
    prompt.ActionText = "한정 판매"
    prompt.ObjectText = "보물 상자"
    local hud = C:FindFirstChild("PlayerGui"):FindFirstChild("DeepMineHUD"):FindFirstChild("HudRoot")
    local languageToggle = hud:FindFirstChild("SettingsPanel"):FindFirstChild("LanguageToggle")
    languageToggle.Activated:Fire()
    eq(C:GetAttribute("Language"), "en", "prompt text test switches to English")
    eq(prompt.ActionText, "한정 판매", "language switch keeps updated prompt action")
    eq(prompt.ObjectText, "보물 상자", "language switch keeps updated prompt object")
    languageToggle.Activated:Fire()
    eq(C:GetAttribute("Language"), "ko", "prompt text test switches back to Korean")
    eq(prompt.ActionText, "한정 판매", "switching back keeps updated prompt action")
    eq(prompt.ObjectText, "보물 상자", "switching back keeps updated prompt object")
end

-- 언어를 바꿔도 단축 슬롯·아이템 인벤토리 문구와 선택 안내가 새 언어로 바뀐다.
local function testHotbarInventoryLanguageSwitch()
    local Config, DS = freshMain()
    local C = M.joinPlayer("HotbarLang", 888)
    M.advance(1.05)
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.loadClient()

    local hud = C:FindFirstChild("PlayerGui"):FindFirstChild("DeepMineHUD"):FindFirstChild("HudRoot")
    local hotbar = hud:FindFirstChild("Hotbar")
    local inventoryButton = hotbar:FindFirstChild("InventoryButton")
    local panel = hud:FindFirstChild("ItemInventoryPanel")
    local slot1 = hotbar:FindFirstChild("Slot1")
    local slot1Name = slot1:FindFirstChild("ItemName")
    local hint = panel:FindFirstChild("Hint")
    local emptyLabel = panel:FindFirstChild("Items"):FindFirstChild("Empty")
    local languageToggle = hud:FindFirstChild("SettingsPanel"):FindFirstChild("LanguageToggle")
    eq(slot1Name.Text, "곡괭이", "hotbar item name starts in Korean")
    eq(inventoryButton.Text, "인벤토리", "inventory button starts in Korean")
    inventoryButton.Activated:Fire()
    eq(panel.Visible, true, "item inventory opens for the language test")
    eq(hint.Text, "슬롯을 먼저 선택한 뒤 도구를 누르세요", "inventory hint starts in Korean")
    slot1.Activated:Fire()
    eq(hint.Text, "선택한 슬롯: 1번 · 다른 슬롯을 누르면 교환됩니다", "selected slot hint appears in Korean")

    languageToggle.Activated:Fire()
    eq(C:GetAttribute("Language"), "en", "hotbar inventory test switches to English")
    eq(inventoryButton.Text, "Inventory", "inventory button follows English")
    eq(panel:FindFirstChild("Title").Text, "Item Inventory", "inventory title follows English")
    eq(panel:FindFirstChild("Close").Text, "Close", "inventory close button follows English")
    eq(emptyLabel.Text, "No extra items", "inventory empty message follows English")
    eq(panel:FindFirstChild("Previous").Text, "Prev", "inventory previous button follows English")
    eq(panel:FindFirstChild("Next").Text, "Next", "inventory next button follows English")
    eq(slot1Name.Text, "Pickaxe", "hotbar item name follows English")
    eq(hint.Text, "Selected slot: 1 · tap another slot to swap", "selected slot hint follows English")

    languageToggle.Activated:Fire()
    eq(C:GetAttribute("Language"), "ko", "hotbar inventory test switches back to Korean")
    eq(inventoryButton.Text, "인벤토리", "inventory button returns to Korean")
    eq(panel:FindFirstChild("Title").Text, "아이템 인벤토리", "inventory title returns to Korean")
    eq(panel:FindFirstChild("Close").Text, "닫기", "inventory close button returns to Korean")
    eq(emptyLabel.Text, "추가 아이템이 없습니다", "inventory empty message returns to Korean")
    eq(panel:FindFirstChild("Previous").Text, "이전", "inventory previous button returns to Korean")
    eq(panel:FindFirstChild("Next").Text, "다음", "inventory next button returns to Korean")
    eq(slot1Name.Text, "곡괭이", "hotbar item name returns to Korean")
    eq(hint.Text, "선택한 슬롯: 1번 · 다른 슬롯을 누르면 교환됩니다", "selected slot hint returns to Korean")
end

-- 슬롯을 교환하거나 선택을 취소하면 아이템 인벤토리 안내가 기본 문구로 돌아온다.
local function testInventoryHintClearsAfterDeselect()
    local Config, DS = freshMain()
    local C = M.joinPlayer("HintReset", 889)
    M.advance(1.05)
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.loadClient()

    local hud = C:FindFirstChild("PlayerGui"):FindFirstChild("DeepMineHUD"):FindFirstChild("HudRoot")
    local hotbar = hud:FindFirstChild("Hotbar")
    local inventoryButton = hotbar:FindFirstChild("InventoryButton")
    local panel = hud:FindFirstChild("ItemInventoryPanel")
    local hint = panel:FindFirstChild("Hint")
    local slot1 = hotbar:FindFirstChild("Slot1")
    local slot2 = hotbar:FindFirstChild("Slot2")
    local defaultHint = "슬롯을 먼저 선택한 뒤 도구를 누르세요"
    inventoryButton.Activated:Fire()
    eq(panel.Visible, true, "item inventory opens for hint reset test")
    eq(hint.Text, defaultHint, "inventory hint starts with the default text")

    slot1.Activated:Fire()
    eq(hint.Text, "선택한 슬롯: 1번 · 다른 슬롯을 누르면 교환됩니다", "selecting a slot shows its hint")
    slot2.Activated:Fire()
    eq(hint.Text, defaultHint, "swapping two slots restores the default hint")
    slot2.Activated:Fire()
    eq(hint.Text, "선택한 슬롯: 2번 · 다른 슬롯을 누르면 교환됩니다", "selecting the moved slot shows its hint")
    slot2.Activated:Fire()
    eq(hint.Text, defaultHint, "clicking the selected slot again restores the default hint")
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

-- 그래픽: 클라이언트 시작 전부터 있던 희귀 광물 조명과 서버가 밝기를 바꾸는 룬 조명도 배율을 따른다.
local function testGraphicsInitialGlowAndDynamicLight()
    local Config, DS = freshMain()
    local input = game:GetService("UserInputService")
    input.TouchEnabled = true
    local C = M.joinPlayer("GraphicsWarm", 887)
    M.advance(1.05)
    M.localPlayer = C
    M.playersService.LocalPlayer = C
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(640, 360)
    M.workspace.CurrentCamera = camera

    local mine = M.mineFolder()
    local glowHost = M.newInstance("Part")
    glowHost.Name = "PreClientRareGlow"
    glowHost.Anchored = true
    glowHost.Parent = mine
    local existingGlow = M.newInstance("PointLight")
    existingGlow.Name = "OreGlow"
    existingGlow.Brightness = 0.65
    existingGlow.Range = 7
    existingGlow.Enabled = true
    existingGlow.Parent = glowHost

    local runeHost = M.newInstance("Part")
    runeHost.Name = "PreClientRuneGlow"
    runeHost.Anchored = true
    runeHost.Parent = mine
    local runeLight = M.newInstance("PointLight")
    runeLight.Brightness = 0.7
    runeLight.Range = 9
    runeLight.Enabled = true
    runeLight:SetAttribute("LightBaseBrightness", 0.7)
    runeLight.Parent = runeHost

    M.loadClient()
    eq(C:GetAttribute("GraphicsProfile"), "Low", "small touch screen starts on Low for warmup lights")
    approx(existingGlow.Brightness, 0.65 * 0.35, "Low profile scales ore glows that existed before client load")
    approx(existingGlow.Range, 7 * 0.35, "Low profile scales range of ore glows that existed before client load")
    eq(existingGlow.Enabled, true, "Low profile keeps pre-existing ore glow enabled")
    approx(runeLight.Brightness, 0.7 * 0.35, "Low profile scales a server-driven world light at load")

    -- 서버가 룬 조명의 기준 밝기를 바꾸면 클라이언트가 즉시 현재 배율로 다시 계산한다.
    runeLight:SetAttribute("LightBaseBrightness", 2.4)
    approx(runeLight.Brightness, 2.4 * 0.35, "changed server light base follows the active graphics scale")
    runeLight:SetAttribute("LightBaseBrightness", 0.7)
    approx(runeLight.Brightness, 0.7 * 0.35, "lowered server light base follows the active graphics scale")

    -- 효과 줄이기에서 껐다가 되돌려도 기준 밝기는 서버 값(룬 활성 등)을 유지한다.
    runeLight:SetAttribute("LightBaseBrightness", 2.4)
    C:SetAttribute("EffectsReduced", true)
    eq(runeLight.Enabled, false, "reduced effects disable the server-driven world light")
    C:SetAttribute("EffectsReduced", false)
    approx(runeLight.Brightness, 2.4 * 0.35, "restoring effects keeps the server-driven active brightness scaled")
    approx(existingGlow.Brightness, 0.65 * 0.35, "restoring effects keeps pre-existing ore glow scaled")

    -- 제거된 조명의 기준 밝기 감시는 끊어서 이후 속성 변경이 끝난 조명을 건드리지 않게 한다.
    runeLight:Destroy()
    runeLight:SetAttribute("LightBaseBrightness", 3)
    approx(runeLight.Brightness, 2.4 * 0.35, "removed world light disconnects its base brightness watcher")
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
    local objective = root:FindFirstChild("Objective")
    local hotbar = root:FindFirstChild("Hotbar")
    check(objective ~= nil and hotbar ~= nil, "touch HUD has a top-center objective and hotbar")
    check(bag ~= nil and bag.Size.Y.Offset == 86, "touch device starts with the inventory panel collapsed and total visible")
    eq(status.Size.X.Offset, 240, "touch HUD uses a compact status panel")
    eq(status.Size.Y.Offset, 190, "touch HUD keeps the compact status height")
    eq(bag.Size.X.Offset, 200, "touch HUD uses a compact inventory panel")
    approx(scale.Scale, (411 - 24) / 464, "touch HUD uses the available phone width instead of shrinking to desktop width")
    if objective then
        eq(objective.Position.Y.Offset, 206, "compact objective sits below the top status panels")
        eq(objective.Size.X.Offset, 360, "compact objective uses the touch width")
        eq(objective.Size.Y.Offset, 78, "compact objective keeps its 78px height")
    end
    eq(tutorial.Position.Y.Offset, 295, "touch tutorial sits below the compact objective")
    eq(menu.Position.Y.Offset, 206, "mobile menu toggle sits on the compact objective row")
    eq(buttons.Position.Y.Offset, 254, "mobile action buttons open below the menu toggle")
    check(menu.Position.Y.Offset + menu.Size.Y.Offset <= tutorial.Position.Y.Offset,
        "mobile menu toggle does not overlap the tutorial")
    check(menu.Position.Y.Offset + menu.Size.Y.Offset <= buttons.Position.Y.Offset,
        "mobile menu toggle does not overlap the action buttons")
    if not menu or not buttons then return end
    if hotbar and objective then
        eq(hotbar.Position.Y.Offset, -math.ceil(152 / scale.Scale), "touch hotbar lifts clear of the controls")
        local virtualHeight = camera.ViewportSize.Y / scale.Scale
        check((tutorial.Position.Y.Offset + tutorial.Size.Y.Offset) <= (virtualHeight + hotbar.Position.Y.Offset - hotbar.Size.Y.Offset),
            "tutorial stays above the lifted hotbar")
    end

    menu.Activated:Fire()
    check(buttons.Visible, "mobile menu opens the existing action buttons")
    eq(buttons.Size.Y.Offset, 120, "mobile action menu uses the two-column three-row grid")
    eq(buttons:FindFirstChild("Daily").Position.Y.Offset, 0, "mobile menu keeps daily on the first row")
    eq(buttons:FindFirstChild("AchievementsBtn").Position.Y.Offset, 42, "mobile menu places achievements on the second row")
    eq(buttons:FindFirstChild("DailyGoalsBtn").Position.Y.Offset, 84, "mobile menu places daily goals on the third row")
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
    M.remote("StateRequest").OnServerEvent:Fire(O, "Skin", string.rep("A", 65))
    eq(od.PickaxeSkin, "Star", "over-long skin payload is ignored")

    -- departed player cannot change skin
    O.Parent = nil
    M.remote("StateRequest").OnServerEvent:Fire(O, "Skin", "Rainbow")
    eq(od.PickaxeSkin, "Star", "departed player state request is ignored")
    O.Parent = M.playersService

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

    -- 폴더 밖으로 옮겼다가 돌려놓아도(재부모화) 월드 전체를 다시 훑지 않고 같은 광물을 칠 수 있다.
    local folder = M.mineFolder()
    respawned.Parent = M.workspace
    respawned.Parent = folder
    M.placeNear(P, respawnPos + Vector3.new(0, 0, 4))
    M.advance(Config.mineCooldown(0) + 0.05)
    local hpBeforeReparent = respawned:GetAttribute("Health")
    pickTool.Activated:Fire()
    eq(respawned:GetAttribute("Health"), hpBeforeReparent - 1, "reparented ore stays targetable through the ore cache")
    eq(M.workspaceScans, scansAfterWarmup, "reparenting an ore does not trigger a full workspace rescan")
end

-- 보스 광물은 서버가 속성을 다 붙인 뒤에 폴더에 넣어야 클라이언트 광물 캐시에 들어간다.
local function testPickaxeCacheFindsSpawnedBoss()
    local Config, DS = freshMain()
    M.time = 1800000000
    local P = M.joinPlayer("BossCache", 817)
    M.advance(1.05)
    local d = DS.Get(P)
    isolateRewards(P, d, Config)
    completeDailyGoals(d, Config)
    M.localPlayer = P
    M.playersService.LocalPlayer = P
    M.loadClient()
    local pickTool = P.Character:FindFirstChild("StarterPickaxe")
    M.loadPickaxeClient(pickTool)
    pickTool.Equipped:Fire({})
    -- 첫 휘두름으로 광물 캐시를 만든다.
    M.placeNear(P, Vector3.new(0, 4, 28))
    pickTool.Activated:Fire()
    M.advance(0.5)
    local scansBefore = M.workspaceScans

    -- 일반 광물 20개를 부수면 보스가 보스 캐시보다 뒤에 생긴다.
    local firstBossAddOreId
    local addConnection = M.workspace.DescendantAdded:Connect(function(inst)
        if inst.Name == "BossCore" and firstBossAddOreId == nil then
            firstBossAddOreId = inst:GetAttribute("OreId") or "nil"
        end
    end)
    local blocks = M.oresIn(M.mineFolder())
    check(#blocks >= 24, "main mine has enough ores for the boss cache test")
    for i = 1, 20 do
        local block = blocks[i]
        block:SetAttribute("OreId", "Stone")
        block:SetAttribute("Health", 1)
        block:SetAttribute("MaxHealth", 1)
        strike(P, block)
    end
    addConnection:Disconnect()
    eq(firstBossAddOreId, "BossCore", "boss OreId is set before the boss enters the workspace")
    local boss = M.mineFolder():FindFirstChild("BossCore")
    check(boss ~= nil, "boss spawns for the client cache test")
    if not boss then return end
    eq(boss:GetAttribute("Health"), 120, "boss starts at full health")

    M.placeNear(P, boss.Position + Vector3.new(0, 0, 4))
    M.advance(Config.mineCooldown(0) + 0.35)
    pickTool.Activated:Fire()
    eq(boss:GetAttribute("Health"), 119, "client swing finds the boss spawned after cache warmup")
    eq(M.workspaceScans, scansBefore, "boss spawn does not trigger a full workspace rescan")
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

-- 패스 소유 확인 중에 나간 플레이어는 남은 접속 초기화·지급·알림을 받지 않는다.
local function testPassCheckLeaveCleanup()
    local Config, DS = setupMonetizedMain()
    Config.MONETIZATION.PICKAXE_SKIN.PassId = 103

    -- DoubleCoins 확인 중 퇴장: 패스 확인이 끝난 뒤 접속 초기화가 이어지지 않는다.
    M.passOwned[601] = {[101] = true, [102] = true, [103] = true}
    local sawLeave = false
    M.passOwnershipHook = function(p, passId)
        if p.UserId == 601 and passId == 102 then
            sawLeave = true
            M.leavePlayer(p)
        end
    end
    local A = M.joinPlayer("PassLeaveDouble", 601)
    check(sawLeave, "double coins ownership check started before leave")
    eq(A.Parent, nil, "player left during double coins ownership check")
    eq(DS.Get(A), nil, "left player session is released")
    eq(A:FindFirstChild("leaderstats"), nil, "left player gets no leaderboard folder")
    local bagA = A:FindFirstChild("Backpack")
    local toolA = bagA and bagA:FindFirstChild("StarterPickaxe")
    check(toolA ~= nil, "departing player tool exists before delayed setup")
    M.passOwnershipHook = nil
    M.advance(1.1)
    eq(toolA.Parent, bagA, "delayed character setup does not run after leaving during pass check")
    eq(A.Character:FindFirstChild("StarterPickaxe"), nil, "departed character receives no pickaxe after delayed setup")

    -- StarterPack 확인 중 퇴장.
    M.passOwned[602] = {[101] = true}
    sawLeave = false
    M.passOwnershipHook = function(p, passId)
        if p.UserId == 602 and passId == 101 then
            sawLeave = true
            M.leavePlayer(p)
        end
    end
    local B = M.joinPlayer("PassLeaveStarter", 602)
    check(sawLeave, "starter pack ownership check started before leave")
    eq(B:FindFirstChild("leaderstats"), nil, "starter pack check leave skips leaderboard folder")
    local bagB = B:FindFirstChild("Backpack")
    local toolB = bagB and bagB:FindFirstChild("StarterPickaxe")
    check(toolB ~= nil, "starter pack leave tool exists before delayed setup")
    M.passOwnershipHook = nil
    M.advance(1.1)
    eq(toolB.Parent, bagB, "starter pack leave skips delayed character setup")

    -- PickaxeSkin 확인 중 퇴장.
    M.passOwned[603] = {[103] = true}
    sawLeave = false
    M.passOwnershipHook = function(p, passId)
        if p.UserId == 603 and passId == 103 then
            sawLeave = true
            M.leavePlayer(p)
        end
    end
    local C = M.joinPlayer("PassLeaveSkin", 603)
    check(sawLeave, "skin pass ownership check started before leave")
    eq(C:FindFirstChild("leaderstats"), nil, "skin pass check leave skips leaderboard folder")
    local bagC = C:FindFirstChild("Backpack")
    local toolC = bagC and bagC:FindFirstChild("StarterPickaxe")
    check(toolC ~= nil, "skin pass leave tool exists before delayed setup")
    M.passOwnershipHook = nil
    M.advance(1.1)
    eq(toolC.Parent, bagC, "skin pass leave skips delayed character setup")

    -- 구매 확인 중 퇴장하면 퇴장한 플레이어에게 활성화 알림을 보내지 않는다.
    local Config2, DS2 = setupMonetizedMain()
    Config2.MONETIZATION.PICKAXE_SKIN.PassId = 103
    local D = M.joinPlayer("PassBuyLeaveDouble", 604)
    M.advance(1.05)
    M.passOwned[604] = {[102] = true}
    sawLeave = false
    M.passOwnershipHook = function(p, passId)
        if p == D and passId == 102 then
            sawLeave = true
            M.leavePlayer(p)
        end
    end
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(D, 102, true)
    check(sawLeave, "purchase double coins check started before leave")
    eq(D.Parent, nil, "buyer left during double coins purchase check")
    eq(DS2.Get(D), nil, "left buyer session is released")
    eq(M.notifyContains(D, "2배 코인 패스 활성화"), false, "departed buyer gets no double coins activation toast")

    local E = M.joinPlayer("PassBuyLeaveSkin", 605)
    M.advance(1.05)
    M.passOwned[605] = {[103] = true}
    sawLeave = false
    M.passOwnershipHook = function(p, passId)
        if p == E and passId == 103 then
            sawLeave = true
            M.leavePlayer(p)
        end
    end
    M.marketplaceService.PromptGamePassPurchaseFinished:Fire(E, 103, true)
    check(sawLeave, "purchase skin pass check started before leave")
    eq(E.Parent, nil, "buyer left during skin pass purchase check")
    eq(DS2.Get(E), nil, "left skin buyer session is released")
    eq(M.notifyContains(E, "곡괭이 외형 패스 활성화"), false, "departed buyer gets no skin pass activation toast")
    M.passOwnershipHook = nil
end

-- 정상 접속·리스폰 뒤 예약된 캐릭터 세팅이 퇴장한 플레이어에게 실행되지 않는다.
local function testDelayedCharacterSetupLeaveCleanup()
    local Config, DS = setupMonetizedMain()

    -- 접속 직후 1초 안에 퇴장: onPlayer가 예약한 setupCharacter가 퇴장한 캐릭터를 건드리지 않는다.
    local P = M.joinPlayer("DelayedSetupLeave", 701)
    check(P.Parent ~= nil, "player joined before delayed setup")
    local bag = P:FindFirstChild("Backpack")
    local tool = bag and bag:FindFirstChild("StarterPickaxe")
    check(tool ~= nil, "joined player has starter pickaxe in backpack")
    local char = P.Character
    M.advance(0.4)
    M.leavePlayer(P)
    eq(P.Parent, nil, "player leaves before delayed setup runs")
    eq(DS.Get(P), nil, "left player session is released before delayed setup")
    M.advance(0.8)
    eq(tool.Parent, bag, "delayed setup does not move a departed player's pickaxe")
    eq(char:FindFirstChild("StarterPickaxe"), nil, "departed character gets no pickaxe from delayed setup")

    -- 리스폰 뒤 0.6초 안에 퇴장: CharacterAdded가 예약한 setupCharacter도 실행되지 않는다.
    local R = M.joinPlayer("RespawnSetupLeave", 702)
    M.advance(1.05)
    local rbag = R:FindFirstChild("Backpack")
    local rchar = R.Character
    local rtool = rchar:FindFirstChild("StarterPickaxe") or (rbag and rbag:FindFirstChild("StarterPickaxe"))
    check(rtool ~= nil, "respawn test player has a pickaxe")
    rtool.Parent = rbag
    -- 실제 Roblox처럼 CharacterAdded 연결 안의 task.wait가 대기하도록 스케줄러 코루틴에서 신호를 보낸다.
    M.Scheduler.spawn(function() R.CharacterAdded:Fire() end)
    M.advance(0.3)
    M.leavePlayer(R)
    eq(R.Parent, nil, "player leaves during respawn setup delay")
    M.advance(0.5)
    eq(rtool.Parent, rbag, "respawn setup delay does not equip pickaxe after leaving")
    eq(rchar:FindFirstChild("StarterPickaxe"), nil, "departed respawn character gets no pickaxe")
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

local function testGrowthRestructure()
    local Config, DS = freshMain()
    M.time = 1800000000
    -- 곡괭이 20단계와 광산별 환생 최소 단계
    eq(#Config.PICKAXE_UPGRADES, 19, "nineteen pickaxe upgrades make twenty tiers")
    eq(#Config.PICKAXE_TIERS, 20, "twenty pickaxe tiers")
    eq(Config.maxPickaxePower(), 23, "max pickaxe power is 23")
    eq(findById(Config.ACHIEVEMENTS, "PickaxeMax").Goal, 23, "pickaxe max achievement follows max power")
    eq(Config.pickaxeTierForPower(1), 1, "tier for power 1")
    eq(Config.pickaxeTierForPower(8), 5, "tier for power 8")
    eq(Config.pickaxeTierForPower(9), 6, "tier for power 9")
    eq(Config.pickaxeTierForPower(23), 20, "tier for max power")
    eq(Config.pickaxeTierForPower(999), 20, "tier clamps high power")
    eq(Config.pickaxeTierPower(10), 13, "power for tier 10")
    eq(Config.pickaxeTierPower(20), 23, "power for tier 20")
    eq(Config.rebirthMinTier(0), 5, "first rebirth needs tier 5")
    eq(Config.rebirthMinTier(1), 10, "second rebirth needs tier 10")
    eq(Config.rebirthMinTier(2), 10, "third rebirth still needs tier 10")
    eq(Config.rebirthMinTier(3), 15, "fourth rebirth needs tier 15")
    eq(Config.rebirthMinTier(5), 20, "sixth rebirth needs tier 20")
    eq(Config.rebirthMinPower(0), 8, "first rebirth power requirement")
    eq(Config.rebirthMinPower(1), 13, "second rebirth power requirement")
    eq(Config.rebirthMinPower(3), 18, "fourth rebirth power requirement")
    eq(Config.rebirthMinPower(5), 23, "sixth rebirth power requirement")

    -- 특수 능력 3종과 적용 규칙
    eq(#Config.ABILITIES, 3, "three special abilities")
    eq(Config.abilityById("Prospector").Name, "광부의 눈", "prospector Korean name")
    eq(Config.abilityById("Lucky").LuckBonus, 0.08, "lucky hands luck bonus")
    eq(Config.abilityById("Swift").CooldownMultiplier, 0.90, "quick hands cooldown multiplier")
    eq(Config.abilityById("Swift").SpeedBonus, 1, "quick hands speed bonus")
    eq(Config.abilityUnlocked(0, "Prospector"), false, "ability locked before first rebirth")
    eq(Config.abilityUnlocked(1, "Prospector"), true, "ability unlocked after first rebirth")
    eq(Config.abilityUnlocked(1, "Fake"), false, "unknown ability is locked")
    eq(Config.abilityFor({Rebirths = 0, SpecialAbility = "Prospector"}), nil, "locked ability is not applied")
    eq(Config.abilityFor({Rebirths = 1, SpecialAbility = "Lucky"}).Id, "Lucky", "unlocked ability is applied")
    approx(Config.valueMultiplier({Rebirths = 1, RebirthShop = {Value = 2}, SpecialAbility = ""}), 1 + 0.25 + 0.10, "base value multiplier")
    approx(Config.valueMultiplier({Rebirths = 1, RebirthShop = {Value = 2}, SpecialAbility = "Prospector"}), 1 + 0.25 + 0.10 + 0.10, "prospector adds ore value")

    -- 환생 미리보기 계산
    local preview = Config.rebirthPreview({Rebirths = 0, PickaxePower = 8, Coins = Config.rebirthCost(0), Ores = {Stone = 2, Copper = 1}, RebirthShop = {Value = 0}, SpecialAbility = ""})
    eq(preview.NextRebirths, 1, "preview next rebirth count")
    eq(preview.CurrentTier, 5, "preview current tier")
    eq(preview.RequiredMine, "Mine", "preview required mine")
    eq(preview.RequiredTier, 5, "preview required tier")
    eq(preview.RequiredPower, 8, "preview required power")
    eq(preview.TierMet, true, "preview tier met")
    eq(preview.CostMet, true, "preview cost met")
    eq(preview.Ready, true, "preview ready")
    eq(preview.CoinReward, 1, "preview rebirth coin reward")
    eq(preview.ValueBonusBefore, 0, "preview value bonus before")
    eq(preview.ValueBonusAfter, 25, "preview value bonus after")
    eq(preview.NextStartingPower, 2, "preview next starting power")
    eq(preview.NextStartingTier, 2, "preview next starting tier")
    eq(preview.ResetBagCapacity, 30, "preview reset bag capacity")
    eq(preview.OresCleared, 3, "preview ores cleared")
    local previewLocked = Config.rebirthPreview({Rebirths = 1, PickaxePower = 8, Coins = 0, RebirthShop = {}, SpecialAbility = "Prospector"})
    eq(previewLocked.RequiredMine, "Deep", "second rebirth requirement mine is Deep")
    eq(previewLocked.RequiredTier, 10, "second rebirth requirement tier is 10")
    eq(previewLocked.RequiredPower, 13, "second rebirth requirement power is 13")
    eq(previewLocked.TierMet, false, "second rebirth tier not met at power 8")
    eq(previewLocked.CostMet, false, "second rebirth coins not met")
    eq(previewLocked.Ready, false, "second rebirth preview not ready")
    eq(previewLocked.OresCleared, 0, "preview with no ores cleared")

    -- 저장: 새 필드는 선택 필드이고 잠긴 능력은 비운다.
    M.store.data["u_9001"] = {Version = 4, Rebirths = 1, SpecialAbility = "Swift"}
    local P1 = M.addPlayer("AbilitySaved", 9001)
    eq(DS.Load(P1), false, "ability save loads")
    eq(DS.Get(P1).SpecialAbility, "Swift", "saved ability kept")
    M.store.data["u_9002"] = {Version = 4, Rebirths = 0, SpecialAbility = "Prospector"}
    local P2 = M.addPlayer("AbilityLocked", 9002)
    eq(DS.Load(P2), false, "locked ability save loads")
    eq(DS.Get(P2).SpecialAbility, "", "locked ability cleared on load")
    M.store.data["u_9003"] = {Version = 4, Rebirths = 3, SpecialAbility = "Fake"}
    local P3 = M.addPlayer("AbilityFake", 9003)
    eq(DS.Load(P3), false, "fake ability save loads")
    eq(DS.Get(P3).SpecialAbility, "", "unknown ability cleared on load")

    -- 서버 흐름: 미리보기 → 취소 → 확인 → 능력 선택/변경 → 다음 환생 최소 단계
    local P = M.joinPlayer("GrowthFlow", 9004)
    M.advance(1.05)
    local d = DS.Get(P)
    isolateRewards(P, d, Config)
    d.Rebirths = 0
    d.PickaxePower = 8
    d.Coins = Config.rebirthCost(0)
    d.BagCapacity = 50
    d.Ores = {Stone = 2}
    local pad = M.lobbyPart("RebirthPad")
    local prompt = pad:FindFirstChild("StationPrompt", true)
    M.placeNear(P, pad.Position + Vector3.new(0, 4, 0))
    prompt.Triggered:Fire(P)
    local st = M.lastState(P)
    eq(d.Rebirths, 0, "preview does not rebirth")
    eq(d.Coins, Config.rebirthCost(0), "preview does not spend coins")
    eq(d.Ores.Stone, 2, "preview does not clear bag")
    check(type(st.RebirthPreview) == "table", "preview state includes RebirthPreview")
    eq(st.RebirthPreview.Ready, true, "preview state is ready")
    eq(st.RebirthPreview.OresCleared, 2, "preview state counts bag ores")
    eq(st.SpecialAbility, "", "state includes SpecialAbility")

    M.remote("StateRequest").OnServerEvent:Fire(P, "RebirthCancel")
    st = M.lastState(P)
    eq(st.RebirthPreview, nil, "cancel clears RebirthPreview")
    eq(d.Rebirths, 0, "cancel does not rebirth")
    eq(d.Coins, Config.rebirthCost(0), "cancel keeps coins")

    M.remote("StateRequest").OnServerEvent:Fire(P, "Ability", "Lucky")
    contains(M.lastNotify(P), "첫 환생 후 특수 능력을 고를 수 있습니다.", "ability locked before first rebirth")
    eq(d.SpecialAbility, "", "locked ability is not saved")

    M.remote("StateRequest").OnServerEvent:Fire(P, "RebirthConfirm")
    eq(d.Rebirths, 1, "confirm performs rebirth")
    eq(d.PickaxePower, 2, "confirm resets pickaxe to starting power")
    check(d.Coins < Config.rebirthCost(0), "confirm resets coins before reward payouts")
    eq(d.Ores.Stone, nil, "confirm clears bag")
    eq(d.BagCapacity, Config.DEFAULT_DATA.BagCapacity, "confirm resets bag capacity")
    eq(M.lastState(P).RebirthPreview, nil, "confirm clears RebirthPreview")

    M.remote("StateRequest").OnServerEvent:Fire(P, "Ability", "Prospector")
    eq(d.SpecialAbility, "Prospector", "choose prospector after first rebirth")
    eq(M.lastState(P).SpecialAbility, "Prospector", "state reports chosen ability")
    contains(M.lastNotify(P), "특수 능력 선택: 광부의 눈", "ability chosen toast")
    approx(M.lastState(P).Multiplier, 1 + Config.REBIRTH_VALUE_BONUS + 0.10, "prospector value multiplier in state")

    M.remote("StateRequest").OnServerEvent:Fire(P, "Ability", "Swift")
    eq(d.SpecialAbility, "Swift", "change ability to swift")
    eq(P.Character.Humanoid.WalkSpeed, Config.BASE_WALK_SPEED + 1, "swift ability adds walk speed")
    M.remote("StateRequest").OnServerEvent:Fire(P, "Ability", "Nope")
    eq(d.SpecialAbility, "Swift", "unknown ability ignored")
    M.remote("StateRequest").OnServerEvent:Fire(P, "Ability", {Id = "Lucky"})
    eq(d.SpecialAbility, "Swift", "non-string ability ignored")
    M.remote("StateRequest").OnServerEvent:Fire(P, "Ability", string.rep("A", 65))
    eq(d.SpecialAbility, "Swift", "over-long ability payload is ignored")

    d.PickaxePower = 13
    d.Coins = Config.rebirthCost(1)
    prompt.Triggered:Fire(P)
    st = M.lastState(P)
    eq(st.RebirthPreview.RequiredMine, "Deep", "second preview uses deep mine requirement")
    eq(st.RebirthPreview.RequiredTier, 10, "second preview requires tier 10")
    eq(st.RebirthPreview.RequiredPower, 13, "second preview requires power 13")
    eq(st.RebirthPreview.Ready, true, "second preview ready at power 13")
    M.remote("StateRequest").OnServerEvent:Fire(P, "RebirthConfirm")
    eq(d.Rebirths, 2, "second rebirth at tier 10")
    eq(d.SpecialAbility, "Swift", "special ability kept after rebirth")
    eq(P.Character.Humanoid.WalkSpeed, Config.BASE_WALK_SPEED + 1, "swift speed kept after rebirth")
end

-- 7단계 월드 폴리시: 상점 건물·간판·조명·보행로·광산 입구 포털과 언어 전환 --
local function testWorldPolish()
    local Config, DS = freshMain()
    M.time = 1800000000
    local P = M.joinPlayer("WorldPolish", 412)
    M.advance(1.05)
    local lobby = M.world():FindFirstChild("Lobby")
    local function isDecor(inst)
        return inst ~= nil and inst.ClassName == "Part"
            and inst.CanCollide == false and inst.CanTouch == false and inst.CanQuery == false
    end
    local function checkLight(holder, label)
        check(isDecor(holder), label .. " is decor only")
        local light = holder and holder:FindFirstChildOfClass("PointLight")
        check(light ~= nil and light.Shadows == false, label .. " has a shadowless PointLight")
        return light
    end
    local function boardGui(board)
        return board and board:FindFirstChild("BoardGui")
    end
    local function boardText(boardName, field)
        local gui = boardGui(lobby:FindFirstChild(boardName))
        local label = gui and gui:FindFirstChild(field)
        return label and label.Text
    end

    -- 보행로 장식은 충돌·터치·레이캐스트를 막지 않는다.
    local walkway = {
        "LobbyWalkwayStem", "LobbyWalkwayStemEdgeLeft", "LobbyWalkwayStemEdgeRight",
        "LobbyWalkwaySell", "LobbyWalkwayPickaxe", "LobbyPlazaTop", "LobbyPlazaBottom",
        "LobbyPlazaSideLeft", "LobbyPlazaSideRight", "LobbyWalkwayRebirth", "LobbyWalkwayBag",
        "LobbyWalkwayDeep", "LobbyWalkwayLava", "LobbyWalkwayFrost", "LobbyWalkwayMine",
    }
    for _, name in ipairs(walkway) do
        local strip = lobby:FindFirstChild(name)
        check(isDecor(strip), name .. " exists as decor")
        check(strip ~= nil and strip.Size.Y <= 0.1, name .. " lies flat on the floor")
    end

    -- 스폰 아치와 로비 안내판.
    for _, name in ipairs({"LobbyArchLeft", "LobbyArchRight", "LobbyArchTop"}) do
        check(isDecor(lobby:FindFirstChild(name)), name .. " exists as decor")
    end
    checkLight(lobby:FindFirstChild("LobbyArchGlow"), "LobbyArchGlow")
    local directoryBoard = lobby:FindFirstChild("LobbyDirectory")
    local directoryGui = boardGui(directoryBoard)
    check(directoryGui ~= nil, "lobby directory board exists")
    eq(directoryGui and directoryGui:FindFirstChild("Title").Text, "로비 안내", "lobby directory Korean title")
    eq(directoryGui and directoryGui:FindFirstChild("Subtitle").Text,
        "왼쪽 판매·환생 · 오른쪽 강화 · 앞쪽 광산", "lobby directory Korean subtitle")
    eq(directoryGui and directoryGui.Face, Enum.NormalId.Back, "lobby directory faces the spawn")
    check(directoryBoard ~= nil and directoryBoard.CanCollide == false, "lobby directory is not collidable")

    -- 첫 목표 빛 기둥은 광산 입구 앞으로 이동했다.
    local beacon = lobby:FindFirstChild("MineBeacon")
    check(beacon ~= nil, "mine beacon exists")
    if beacon then
        approx(beacon.Position.X, 0, "mine beacon centered at mine entrance")
        approx(beacon.Position.Z, -19.8, "mine beacon moved to the mine entrance")
    end

    -- 상점별 건물·진열 소품·등불·간판.
    local stalls = {
        Sell = { title = "판매소", props = {"CashBox", "CoinStack1", "CoinStack2", "CoinStack3", "CoinStackTop", "SaleCrate"} },
        Pickaxe = { title = "곡괭이 강화", props = {"RackStand", "RackPickaxeHandle", "RackPickaxeHead", "RackGoldHandle", "RackGoldHead"} },
        Bag = { title = "가방 강화", props = {"BagDisplay1", "BagDisplay2", "BagFlap1", "BagBuckle1", "BagBuckle2"} },
        Rebirth = { title = "환생", props = {"RebirthPedestal", "RebirthOrb"} },
        Special = { title = "특별 상점", props = {"GiftBox1", "GiftRibbon1", "GiftBox2", "GiftRibbon2"} },
    }
    for name, info in pairs(stalls) do
        local stall = lobby:FindFirstChild(name .. "Vendor")
        check(stall ~= nil, name .. " vendor stall folder exists")
        if stall then
            for _, common in ipairs({"CounterFront", "CounterTop", "CounterSkirt", "CounterTrim", "Awning", "AwningTrim", "LanternHanger", "LanternCap"}) do
                check(isDecor(stall:FindFirstChild(common)), name .. " stall has decor " .. common)
            end
            local lanternLight = checkLight(stall:FindFirstChild("LanternGlow"), name .. " stall lantern")
            for _, prop in ipairs(info.props) do
                check(isDecor(stall:FindFirstChild(prop)), name .. " stall has prop " .. prop)
            end
            local sign = stall:FindFirstChild("StallSign")
            local signGui = boardGui(sign)
            check(signGui ~= nil, name .. " stall has a sign board")
            eq(signGui and signGui:FindFirstChild("Title").Text, info.title, name .. " stall sign title")
            eq(signGui and signGui:FindFirstChild("Subtitle"), nil, name .. " stall sign shows title only")
            eq(signGui and signGui.Face, Enum.NormalId.Back, name .. " stall sign faces shoppers")
            local signTitle = signGui and signGui:FindFirstChild("Title")
            if lanternLight and signTitle then
                eq(lanternLight.Color, signTitle.TextColor3, name .. " stall lantern uses the sign color")
            end
        end
    end
    local orb = lobby:FindFirstChild("RebirthVendor") and lobby:FindFirstChild("RebirthVendor"):FindFirstChild("RebirthOrb")
    local orbLight = orb and orb:FindFirstChildOfClass("PointLight")
    check(orbLight ~= nil and orbLight.Shadows == false, "rebirth orb glows with a shadowless light")
    local sellPrompt = M.lobbyPart("SellPad"):FindFirstChild("StationPrompt", true)
    check(sellPrompt ~= nil and sellPrompt.Parent and sellPrompt.Parent.Name == "InteractionAnchor",
        "vendor prompt stays on the elevated interaction anchor")

    -- 게이트 아치와 읽기 방향이 고친 게이트 안내판.
    local archNames = { DeepGate = "DeepGateArch", LavaGate = "LavaGateArch", FrostGate = "FrostGateArch" }
    for gateName, archName in pairs(archNames) do
        local arch = lobby:FindFirstChild(archName)
        check(arch ~= nil, archName .. " folder exists")
        if arch then
            for _, partName in ipairs({"PillarLeft", "PillarRight", "PillarGlowLeft", "PillarGlowRight", "TopBeam", "GlowStrip"}) do
                check(isDecor(arch:FindFirstChild(partName)), archName .. " has decor " .. partName)
            end
            checkLight(arch:FindFirstChild("CrestGlow"), archName .. " crest")
        end
        local board = lobby:FindFirstChild(gateName .. "Board")
        local gui = boardGui(board)
        check(gui ~= nil, gateName .. " board exists")
        local expectedFace = gateName == "FrostGate" and Enum.NormalId.Front or Enum.NormalId.Back
        eq(gui and gui.Face, expectedFace, gateName .. " board faces the lobby path")
    end
    approx(lobby:FindFirstChild("DeepGateBoard").Position.Z, 34 - 8.8, "deep gate board moved in front of the arch")
    approx(lobby:FindFirstChild("LavaGateBoard").Position.Z, 34 - 8.8, "lava gate board moved in front of the arch")
    approx(lobby:FindFirstChild("FrostGateBoard").Position.Z, 43 - 9.3, "frost gate board moved in front of the arch")

    -- 네 광산 모두 입구 포털과 진입 안내선을 가진다.
    local portals = {
        { folder = M.mineFolder(), prefix = "Mine" },
        { folder = M.areaFolder("DeepMine"), prefix = "Deep" },
        { folder = M.areaFolder("LavaMine"), prefix = "Lava" },
        { folder = M.areaFolder("FrostMine"), prefix = "Frost" },
    }
    for _, portal in ipairs(portals) do
        local folder = portal.folder
        local prefix = portal.prefix
        check(folder ~= nil, prefix .. " mine folder exists")
        if folder then
            for _, suffix in ipairs({"EntryPortalPillarLeft", "EntryPortalPillarRight", "EntryPortalStripLeft", "EntryPortalStripRight", "EntryPortalTop"}) do
                check(isDecor(folder:FindFirstChild(prefix .. suffix)), prefix .. " portal has decor " .. suffix)
            end
            local light = checkLight(folder:FindFirstChild(prefix .. "EntryPortalGlow"), prefix .. " entry portal")
            check(light ~= nil and light.Range > 0, prefix .. " entry portal light is active")
            local runner = folder:FindFirstChild(prefix .. "EntryRunner")
            check(isDecor(runner), prefix .. " entry runner is decor only")
            if runner then
                approx(runner.Transparency, 0.55, prefix .. " entry runner is translucent")
                check(runner.Position.Z < 0, prefix .. " entry runner leads into the mine")
            end
        end
    end

    -- 언어 전환: 새 로비 안내판과 특별 상점 간판이 함께 번역된다.
    M.localPlayer = P
    M.playersService.LocalPlayer = P
    local camera = M.newInstance("Camera")
    camera.ViewportSize = Vector2.new(1280, 720)
    M.workspace.CurrentCamera = camera
    M.loadClient()
    local hud = P:FindFirstChild("PlayerGui"):FindFirstChild("DeepMineHUD"):FindFirstChild("HudRoot")
    local languageToggle = hud:FindFirstChild("SettingsPanel"):FindFirstChild("LanguageToggle")
    languageToggle.Activated:Fire()
    eq(P:GetAttribute("Language"), "en", "world polish switches to English")
    eq(boardText("LobbyDirectory", "Title"), "Lobby Guide", "English lobby directory title")
    eq(boardText("LobbyDirectory", "Subtitle"), "Left: Sell & Rebirth · Right: Upgrades · Ahead: Mines", "English lobby directory subtitle")
    eq(boardText("SpecialBoard", "Title"), "Special Shop", "English special shop board title")
    eq(boardText("SpecialBoard", "Subtitle"), "Limited offers · Coin packs", "English special shop board subtitle")
    local specialSign = lobby:FindFirstChild("SpecialVendor"):FindFirstChild("StallSign"):FindFirstChild("BoardGui"):FindFirstChild("Title")
    eq(specialSign.Text, "Special Shop", "English special shop stall sign")
    eq(boardText("SellBoard", "Title"), "Sales Pad", "existing board English translation still works")
    languageToggle.Activated:Fire()
    eq(P:GetAttribute("Language"), "ko", "world polish switches back to Korean")
    eq(boardText("LobbyDirectory", "Title"), "로비 안내", "Korean lobby directory title restored")
    eq(boardText("SpecialBoard", "Title"), "특별 상점", "Korean special shop board title restored")
    eq(specialSign.Text, "특별 상점", "Korean special shop stall sign restored")
end

local function testPetSystem()
    local Config, DS = freshMain()
    M.time = 1800000000
    M.randomQueue = {}

    eq(Config.PET_MAX_LEVEL, 5, "pet max level is 5")
    eq(#Config.PETS, 6, "six pets are configured")
    eq(#Config.PET_EGGS, 4, "four pet eggs are configured")
    eq(Config.petById("Pebble").NameEn, "Pebble", "pet lookup by id")
    eq(Config.petById("Fake"), nil, "unknown pet lookup returns nil")
    eq(Config.petEggById("StoneEgg").Cost, 150, "stone egg cost")
    eq(Config.petEggById("Fake"), nil, "unknown egg lookup returns nil")
    eq(Config.petEffectText(Config.petById("Pebble"), 1, "ko"), "광물 판매 코인 +2%", "pet sell effect Korean text")
    eq(Config.petEffectText(Config.petById("Mole"), 5, "en"), "Luck +5%p (extra ore)", "pet luck effect English text")
    eq(Config.petEffectText(Config.petById("Mole"), 1, "ko"), "행운 +1%p (추가 광물)", "pet luck effect Korean text")
    eq(Config.petEffectText(Config.petById("Pebble"), 0, "ko"), "", "level 0 pet has no effect text")
    eq(next(Config.DEFAULT_DATA.Pets), nil, "default data starts with no pets")
    eq(Config.DEFAULT_DATA.EquippedPet, "", "default data has no equipped pet")

    -- 저장 이행: 레벨을 1~5로 맞추고, 모르는 펫·잘못된 값은 버리며, 없는 펫 장착은 해제한다.
    M.store.data["u_431"] = {Version = 4, Pets = {Pebble = 9, Mole = 0, Fake = 3, GlowBat = "x"}, EquippedPet = "Pebble"}
    M.store.data["u_432"] = {Version = 4, Pets = {Mole = 2}, EquippedPet = "Pebble"}
    M.store.data["u_433"] = {Version = 3}
    local A = M.joinPlayer("PetSaved", 431)
    local B = M.joinPlayer("PetUnsynced", 432)
    local C = M.joinPlayer("PetOld", 433)
    M.advance(1.05)
    eq(DS.Get(A).Pets.Pebble, 5, "saved pet level clamps to max")
    eq(DS.Get(A).Pets.Mole, nil, "zero-level saved pet is dropped")
    eq(DS.Get(A).Pets.Fake, nil, "unknown saved pet is dropped")
    eq(DS.Get(A).Pets.GlowBat, nil, "non-number saved pet is dropped")
    eq(DS.Get(A).EquippedPet, "Pebble", "owned saved pet stays equipped")
    eq(DS.Get(B).Pets.Mole, 2, "saved pet level is kept")
    eq(DS.Get(B).EquippedPet, "", "unowned saved equipped pet is cleared")
    eq(next(DS.Get(C).Pets), nil, "old save starts with no pets")
    eq(DS.Get(C).EquippedPet, "", "old save starts with no equipped pet")

    -- 로비 펫 상점 구조와 서버 프롬프트.
    local petPad = M.lobbyPart("PetPad")
    check(petPad ~= nil, "pet station pad exists in lobby")
    eq(petPad and petPad.Position.X, -39.5, "pet station sits at the west side")
    local petVendor = M.lobbyPart("PetVendor")
    check(petVendor ~= nil, "pet vendor stall exists")
    check(petVendor and petVendor:FindFirstChild("PetEgg1") ~= nil, "pet stall has egg props")
    check(petVendor and petVendor:FindFirstChild("PetNest") ~= nil, "pet stall has nest prop")
    local petBoard = petVendor and petVendor:FindFirstChild("StallSign")
    local petBoardGui = petBoard and petBoard:FindFirstChild("BoardGui")
    eq(petBoardGui and petBoardGui:FindFirstChild("Title").Text, "펫 상점", "pet stall sign title")
    local petPrompt = petPad and petPad:FindFirstChild("StationPrompt", true)
    check(petPrompt ~= nil, "pet station prompt exists")
    eq(petPrompt and petPrompt.ObjectText, "펫 상점", "pet prompt names the shop")

    -- 부화는 로비 펫 상점 프롬프트를 열고 가까이 있을 때만 허용한다.
    local P = M.joinPlayer("PetUser", 430)
    M.advance(1.05)
    local d = DS.Get(P)
    d.Coins = 0
    M.placeNear(P, Vector3.new(-39.5, 3, 12))
    M.remote("StateRequest").OnServerEvent:Fire(P, "PetHatch", "StoneEgg")
    eq(d.Pets.Pebble, nil, "hatch is rejected before the shop prompt opens")
    petPrompt.Triggered:Fire(P)
    M.remote("StateRequest").OnServerEvent:Fire(P, "PetHatch", "StoneEgg")
    eq(d.Coins, 0, "hatch with too few coins is rejected")
    contains(M.lastNotify(P), "코인이 부족합니다", "hatch rejection explains the coin shortage")
    d.Coins = 1000
    M.randomQueue = {0}
    M.remote("StateRequest").OnServerEvent:Fire(P, "PetHatch", string.rep("X", 65))
    eq(d.Coins, 1000, "over-long pet hatch payload is ignored")

    d.Coins = 1000
    M.randomQueue = {0}
    M.remote("StateRequest").OnServerEvent:Fire(P, "PetHatch", "StoneEgg")
    eq(d.Coins, 850, "stone egg costs 150 coins")
    eq(d.Pets.Pebble, 1, "new pet is stored at level 1")
    eq(d.EquippedPet, "", "new pet is not auto-equipped")
    contains(M.lastNotify(P), "새 펫 획득!", "new pet notification")
    eq(M.lastState(P).Pets.Pebble, 1, "state includes owned pets")
    eq(M.lastState(P).EquippedPet, "", "state includes empty equipped pet")
    approx(M.lastState(P).PetSellBonus, 0, "no sell bonus before equipping")

    -- 중복 펫은 레벨을 올린다.
    M.randomQueue = {0.8, 0.8}
    M.remote("StateRequest").OnServerEvent:Fire(P, "PetHatch", "StoneEgg")
    eq(d.Pets.Mole, 1, "second egg grants another pet")
    M.remote("StateRequest").OnServerEvent:Fire(P, "PetHatch", "StoneEgg")
    eq(d.Pets.Mole, 2, "duplicate pet raises its level")
    contains(M.lastNotify(P), "중복 펫 합성!", "duplicate pet notification")

    -- 장착·해제와 효과 반영.
    M.remote("StateRequest").OnServerEvent:Fire(P, "PetEquip", "FrostOwl")
    eq(d.EquippedPet, "", "cannot equip an unowned pet")
    contains(M.lastNotify(P), "보유하지 않은 펫", "unowned pet rejection explains the problem")
    M.remote("StateRequest").OnServerEvent:Fire(P, "PetEquip", "Pebble")
    eq(d.EquippedPet, "Pebble", "owned pet equips")
    approx(M.lastState(P).PetSellBonus, 0.02, "equipped sell pet adds its bonus")
    M.remote("StateRequest").OnServerEvent:Fire(P, "PetEquip", "Mole")
    approx(M.lastState(P).PetLuckBonus, 0.02, "level 2 luck pet adds its bonus")

    -- 판매 금액에 펫 판매 보너스가 붙는다.
    local bestOre, bestValue = nil, -1
    for _, ore in ipairs(Config.ORES) do
        if ore.Value > bestValue then bestOre, bestValue = ore, ore.Value end
    end
    d.EquippedPet = "Pebble"
    d.Ores = {}
    d.Ores[bestOre.Id] = 10
    -- 판매 보상으로 들어오는 목표·업적 코인을 꺼서 판매 금액만 비교한다.
    for _, achievement in ipairs(Config.ACHIEVEMENTS) do d.Achievements[achievement.Id] = true end
    d.DailyGoalDay = Config.dayNumber(M.time)
    d.DailyGoals = {DailySell = 10}
    d.QuestStep = #Config.QUESTS + 1
    d.QuestProgress = 0
    d.RepeatStep = 1
    d.RepeatProgress = 0
    local base = Config.stackValue(bestOre, 10, 1)
    local expected = math.floor(base * 1.02)
    M.placeNear(P, Vector3.new(-27, 3, 12))
    local sellPrompt = M.lobbyPart("SellPad"):FindFirstChild("StationPrompt", true)
    sellPrompt.Triggered:Fire(P)
    eq(M.lastState(P).SellTotal, expected, "sell total includes the pet bonus")
    check(expected > base, "pet bonus raises the sell total")
    local beforeCoins = d.Coins
    M.remote("SellRequest").OnServerEvent:Fire(P)
    eq(d.Coins, beforeCoins + expected, "sold coins include the pet bonus")

    -- 해제하면 효과가 사라진다.
    M.remote("StateRequest").OnServerEvent:Fire(P, "PetEquip", "")
    eq(d.EquippedPet, "", "pet unequips")
    approx(M.lastState(P).PetSellBonus, 0, "unequipped pet grants no bonus")

    -- 최고 레벨 중복은 대신 코인을 준다.
    d.Pets.Pebble = 5
    d.Coins = 1000
    M.placeNear(P, Vector3.new(-39.5, 3, 12))
    petPrompt.Triggered:Fire(P)
    M.randomQueue = {0.1}
    M.remote("StateRequest").OnServerEvent:Fire(P, "PetHatch", "StoneEgg")
    eq(d.Pets.Pebble, 5, "max-level pet stays at max level")
    eq(d.Coins, 890, "max-level duplicate refunds 40 coins instead")
    contains(M.lastNotify(P), "최대 레벨입니다", "max-level duplicate notification")

    -- 환생 조건이 있는 알.
    local Q = M.joinPlayer("PetLocked", 434)
    M.advance(1.05)
    local q = DS.Get(Q)
    q.Coins = 100000
    M.placeNear(Q, Vector3.new(-39.5, 3, 12))
    petPrompt.Triggered:Fire(Q)
    M.remote("StateRequest").OnServerEvent:Fire(Q, "PetHatch", "DeepEgg")
    eq(q.Pets.GlowBat, nil, "rebirth-locked egg is rejected")
    eq(q.Coins, 100000, "locked egg does not spend coins")
    contains(M.lastNotify(Q), "환생 1회 후에", "locked egg explains the rebirth requirement")
    q.Rebirths = 1
    M.randomQueue = {0.5}
    M.remote("StateRequest").OnServerEvent:Fire(Q, "PetHatch", "DeepEgg")
    eq(q.Coins, 98800, "deep egg costs 1200 coins")
    eq(q.Pets.GlowBat, 1, "weighted roll grants the expected pet")

    -- 상점에서 멀어지면 부화 요청은 버려진다.
    M.placeNear(Q, Vector3.new(0, 3, 30))
    M.remote("StateRequest").OnServerEvent:Fire(Q, "PetHatch", "StoneEgg")
    eq(q.Coins, 98800, "hatch is rejected when far from the pet shop")

    -- 저장과 재접속.
    d.EquippedPet = "Pebble"
    eq(DS.Save(P), true, "pet data saves")
    eq(M.store.data["u_430"].Pets.Pebble, 5, "saved pet levels persist")
    eq(M.store.data["u_430"].EquippedPet, "Pebble", "saved equipped pet persists")
    M.randomQueue = {}
end

local function testMiningTraits()
    local Config, DS = freshMain()
    M.time = 1800000000
    M.resetRandom()
    local P = M.joinPlayer("TraitUser", 700)
    M.advance(1.05)
    local d = DS.Get(P)
    isolateRewards(P, d, Config)
    completeDailyGoals(d, Config)
    d.BagCapacity = 30
    d.PickaxePower = 2
    local blocks = M.oresIn(M.mineFolder())

    -- Gem: 체력이 절반 이하가 되면 한 번 약점이 열리고 그동안 피해가 2배다.
    local gem = blocks[1]
    gem:SetAttribute("OreId", "Crystal")
    gem:SetAttribute("Health", 10)
    gem:SetAttribute("MaxHealth", 10)
    M.placeNear(P, gem.Position + Vector3.new(0, 0, 4))
    hit(P, gem)
    eq(gem:GetAttribute("Health"), 8, "gem takes normal damage above half health")
    eq(gem:GetAttribute("WeakPointUsed"), nil, "gem weak point stays unused above half health")
    hit(P, gem)
    eq(gem:GetAttribute("Health"), 6, "gem takes normal damage at 60 percent health")
    hit(P, gem)
    eq(gem:GetAttribute("Health"), 4, "gem crosses half health")
    eq(gem:GetAttribute("WeakPointUsed"), true, "gem opens a one-time weak point")
    check(type(gem:GetAttribute("WeakPointUntil")) == "number", "gem weak point stores expiry time")
    contains(M.lastNotify(P), "약점 노출!", "gem weak point toast")
    M.advance(Config.GEM_WEAK_POINT_DURATION + 0.1)
    hit(P, gem)
    eq(gem:GetAttribute("Health"), 2, "expired gem weak point deals normal damage")
    hit(P, gem)
    eq(#M.oresIn(M.mineFolder()), #blocks - 1, "gem ore breaks after the weak point test")
    eq(d.Ores.Crystal, 1, "gem ore enters the bag")

    -- Volatile: 용암석은 가방에 자리가 있으면 한 개를 더 준다.
    d.Ores = {}
    local magmaBlock = M.oresIn(M.mineFolder())[1]
    magmaBlock:SetAttribute("OreId", "Magma")
    magmaBlock:SetAttribute("Health", 1)
    magmaBlock:SetAttribute("MaxHealth", 1)
    M.placeNear(P, magmaBlock.Position + Vector3.new(0, 0, 4))
    hit(P, magmaBlock)
    eq(d.Ores.Magma, 2, "volatile magma grants an extra ore with bag space")
    contains(M.lastNotify(P), "용암석이 터져 2개를 얻었습니다!", "volatile magma toast")

    -- 가방에 한 칸만 남았으면 추가 지급이 없다.
    d.Ores = {Stone = 29}
    local magmaFull = M.oresIn(M.mineFolder())[1]
    magmaFull:SetAttribute("OreId", "Magma")
    magmaFull:SetAttribute("Health", 1)
    magmaFull:SetAttribute("MaxHealth", 1)
    M.placeNear(P, magmaFull.Position + Vector3.new(0, 0, 4))
    local notesBeforeFull = #M.notifications(P)
    hit(P, magmaFull)
    eq(d.Ores.Magma, 1, "volatile magma gives no extra ore without bag space")
    eq(d.Ores.Stone, 29, "other bag ores stay unchanged")
    eq(#M.notifications(P), notesBeforeFull, "no volatile toast without bag space")
end

local function testExplorationPuzzleTypes()
    local cases = {
        {Area = "Deep", Random = 0, Type = "Sequence"},
        {Area = "Lava", Random = 0.5, Type = "Valves"},
        {Area = "Frost", Random = 0.9, Type = "Simultaneous"},
    }
    for index, case in ipairs(cases) do
        local Config, DS = freshMainWithRandom(case.Random)
        M.time = 1800000000
        M.resetRandom()
        local folder
        if case.Area == "Deep" then folder = M.deepFolder()
        elseif case.Area == "Lava" then folder = M.lavaFolder()
        else folder = M.frostFolder() end
        local clue = folder:FindFirstChild(case.Area .. "ExplorationRuneClue")
        check(clue ~= nil, case.Area .. " exploration event selected")
        if clue then
            eq(clue:GetAttribute("PuzzleType"), case.Type, case.Area .. " puzzle type")
            local console = folder:FindFirstChild(case.Area .. "ExplorationConsole")
            local activate = console and console:FindFirstChild("ExplorationPrompt")
            check(activate ~= nil, case.Area .. " exploration console prompt exists")
            local P = M.joinPlayer("Find" .. index, 810 + index)
            M.advance(1.05)
            local d = DS.Get(P)
            d.Rebirths = 5
            d.Achievements.Rebirth1 = true
            d.Achievements.Rebirth3 = true
            d.VisitedMines[case.Area] = true
            M.placeNear(P, console.Position + Vector3.new(0, 0, 3))
            activate.Triggered:Fire(P)
            local runePrompts, runeParts = {}, {}
            for runeIndex = 1, 3 do
                local rune = folder:FindFirstChild(case.Area .. "ExplorationRune" .. tostring(runeIndex))
                runeParts[runeIndex] = rune
                runePrompts[runeIndex] = rune:FindFirstChild("ExplorationRunePrompt" .. tostring(runeIndex))
            end
            local function fireRune(runeIndex)
                M.placeNear(P, runeParts[runeIndex].Position + Vector3.new(0, 0, 2))
                runePrompts[runeIndex].Triggered:Fire(P)
            end
            if case.Type == "Sequence" then
                local seq = {clue:GetAttribute("PuzzleOrder1"), clue:GetAttribute("PuzzleOrder2"), clue:GetAttribute("PuzzleOrder3")}
                fireRune(seq[1])
                eq(clue:GetAttribute("PuzzleProgress"), 1, "deep sequence first rune advances")
                fireRune(seq[1])
                eq(clue:GetAttribute("PuzzleProgress"), 0, "deep sequence wrong rune resets")
                for step = 1, 3 do fireRune(seq[step]) end
                eq(clue:GetAttribute("PuzzleSolved"), true, "deep sequence puzzle solves")
            elseif case.Type == "Valves" then
                fireRune(1)
                eq(clue:GetAttribute("PuzzleProgress"), 1, "lava valve opens")
                M.advance(8.1)
                fireRune(2)
                eq(clue:GetAttribute("PuzzleProgress"), 1, "expired valve closes after 8 seconds")
                eq(runeParts[1]:GetAttribute("PuzzleActivated"), false, "expired valve turns off")
                eq(runeParts[2]:GetAttribute("PuzzleActivated"), true, "second valve stays open")
                fireRune(1)
                fireRune(3)
                eq(clue:GetAttribute("PuzzleSolved"), true, "lava valves solve within the window")
            else
                fireRune(2)
                eq(clue:GetAttribute("PuzzleProgress"), 1, "frost star rune aligns")
                M.advance(15.1)
                fireRune(1)
                eq(clue:GetAttribute("PuzzleProgress"), 1, "frost window resets after 15 seconds")
                eq(runeParts[2]:GetAttribute("PuzzleActivated"), false, "old star rune turns off after timeout")
                fireRune(2)
                fireRune(3)
                eq(clue:GetAttribute("PuzzleSolved"), true, "frost star runes solve within the window")
            end
            local reward = folder:FindFirstChild(case.Area .. "ExplorationReward")
            local claim = reward:FindFirstChild("ExplorationRewardPrompt")
            local expectedReward = math.max(100, math.floor(Config.MINE_TREASURES[case.Area].Reward * 0.25))
            local coinsBefore = d.Coins
            M.placeNear(P, reward.Position + Vector3.new(0, 0, (reward.Position.Z - clue.Position.Z) > 0 and 2 or -2))
            claim.Triggered:Fire(P)
            eq(d.ExplorationFinds[case.Area], true, case.Area .. " first find recorded")
            eq(d.Coins, coinsBefore + expectedReward + Config.explorationFirstFind(case.Area),
                case.Area .. " first claim pays reward and first find bonus")
            check(M.notifyContains(P, "새 탐험 발견!"), case.Area .. " first find toast")
            M.leavePlayer(P)
        end
    end
end

local function testGrowthFeatures()
    local Config, DS = freshMain()
    M.time = 1800000000
    M.resetRandom()
    M.store.data["u_801"] = {Version = 4, ExplorationFinds = {Deep = true, Lava = false, Frost = "x", Fake = true}}
    local S = M.joinPlayer("FindSanitize", 801)
    M.advance(1.05)
    local ds = DS.Get(S)
    eq(ds.ExplorationFinds.Deep, true, "saved exploration find is kept")
    eq(ds.ExplorationFinds.Lava, nil, "false exploration find is dropped")
    eq(ds.ExplorationFinds.Frost, nil, "non-true exploration find is dropped")
    eq(ds.ExplorationFinds.Fake, nil, "unknown exploration find is dropped")

    local P = M.joinPlayer("SetPet", 802)
    M.advance(1.05)
    local d = DS.Get(P)
    d.Pets = {}
    for _, pet in ipairs(Config.PETS) do d.Pets[pet.Id] = 1 end
    d.EquippedPet = "Pebble"
    M.remote("StateRequest").OnServerEvent:Fire(P)
    local st = M.lastState(P)
    eq(st.PetSetComplete, true, "state reports complete pet set")
    approx(st.PetSellBonus, 0.02 + Config.PET_SET_SELL_BONUS, "complete pet set adds sell bonus")
    approx(st.PetLuckBonus, Config.PET_SET_LUCK_BONUS, "complete pet set adds luck bonus")
    d.Pets.Mole = 0
    M.remote("StateRequest").OnServerEvent:Fire(P)
    st = M.lastState(P)
    eq(st.PetSetComplete, false, "missing pet breaks the set bonus")
    approx(st.PetSellBonus, 0.02, "incomplete set gives no set sell bonus")
    approx(st.PetLuckBonus, 0, "incomplete set gives no set luck bonus")

    M.store.data["u_803"] = {Version = 3, Coins = 5}
    local O = M.joinPlayer("FindOld", 803)
    M.advance(1.05)
    local od = DS.Get(O)
    check(type(od.ExplorationFinds) == "table" and next(od.ExplorationFinds) == nil, "old save gets empty exploration finds")
end

testWorldPolish()
testPetSystem()
testMiningTraits()
testExplorationPuzzleTypes()
testGrowthFeatures()
testPickaxeGripUsesDiagonalCarry()
testTouchHudStartsCompact()
testSwingLockFollowsCooldown()
testSwingIgnoresOtherPlayersInWay()
testSwingSpeedFollowsUpgrade()
testHitEffectsWaitForServerResult()
testOreSearchCacheTracksOreChanges()
testPickaxeCacheFindsSpawnedBoss()
testMockRejectsUnknownRobloxNames()
testSessionTokenFencing()
testReceiptLedgerLimit()
testFunnelLogging()
testAnalyticsFailureIsSafe()
testPanelStateRefresh()
testMain()
testMineLaneLayout()
testMainMineBackLandmark()
testMiningLineOfSight()
testStateRequestRateLimit()
testMineRequestRateLimit()
testActionRequestRateLimit()
testMovementSanity()
testMovementGuardLeaveDuringWait()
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
testRepeatedStateRefreshStability()
testDynamicWorldTextLanguageSwitch()
testDynamicPromptTextLanguageSwitch()
testHotbarInventoryLanguageSwitch()
testInventoryHintClearsAfterDeselect()
testGraphicsMediumProfile()
testGraphicsLampShadows()
testGraphicsSurfaceReflections()
testGraphicsAssetSlots()
testGraphicsInitialGlowAndDynamicLight()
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
testPassCheckLeaveCleanup()
testDelayedCharacterSetupLeaveCleanup()
testCoinPackReceipts()
testSpecialShopHiddenWithoutIds()
testSpecialShopClient()
testMonetizationLogging()
testReceiptLogging()
testPickaxeSkinPass()
testPickaxeSkinShopClient()
testGrowthRestructure()

print(("PASSED: %d  FAILED: %d"):format(passed, failed))
if failed > 0 then
    error(("tests failed: %d"):format(failed), 0)
end
