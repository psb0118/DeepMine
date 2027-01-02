-- Deep Mine: 게임 설정 (서버와 클라이언트가 함께 읽는 모듈)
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

-- 탐험 퍼즐: 광산마다 푸는 방식이 다르다.
-- Deep은 룬 순서, Lava는 8초 안에 밸브 3개를 모두 열기, Frost는 15초 안에 룬 3개를 모두 공명시키기다.
Config.EXPLORATION_PUZZLES = {
    Deep = {Type = "Sequence"},
    Lava = {Type = "Valves", Window = 8},
    Frost = {Type = "Simultaneous", Window = 15},
}
-- 광산별 탐험 퍼즐을 처음 풀었을 때 한 번만 주는 발견 보상.
Config.EXPLORATION_FIRST_FINDS = {
    Deep = 600,
    Lava = 2500,
    Frost = 10000,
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
    {Id = "Mine",  Title = "일반 광산", TitleEn = "Main Mine",  Short = "일반", ShortEn = "Main",  Required = 0, RebirthMinTier = 5,  MinDepth = 0, MaxDepth = 3},
    {Id = "Deep",  Title = "심층 광산", TitleEn = "Deep Mine",  Short = "심층", ShortEn = "Deep",  Required = 1, RebirthMinTier = 10, MinDepth = 4, MaxDepth = 6},
    {Id = "Lava",  Title = "용암 광산", TitleEn = "Lava Mine",  Short = "용암", ShortEn = "Lava",  Required = 3, RebirthMinTier = 15, MinDepth = 7, MaxDepth = 8},
    {Id = "Frost", Title = "빙하 광산", TitleEn = "Frost Mine", Short = "빙하", ShortEn = "Frost", Required = 5, RebirthMinTier = 20, MinDepth = 9, MaxDepth = 9},
}

Config.ORES = {
    {Id = "Stone",    Name = "돌",     NameEn = "Stone",     Value = 2,    Health = 3,  Chance = 62, Depth = 0, DiscoverReward = 10,   Trait = "Plain", Color = Color3.fromRGB(105, 112, 122), Material = Enum.Material.Slate},
    {Id = "Copper",   Name = "구리",   NameEn = "Copper",    Value = 8,    Health = 5,  Chance = 22, Depth = 0, DiscoverReward = 25,   Trait = "Plain", Color = Color3.fromRGB(190, 112, 68),  Material = Enum.Material.Metal},
    {Id = "Iron",     Name = "철",     NameEn = "Iron",      Value = 18,   Health = 8,  Chance = 11, Depth = 1, DiscoverReward = 60,   Trait = "Plain", Color = Color3.fromRGB(155, 165, 177), Material = Enum.Material.Metal},
    {Id = "Gold",     Name = "금",     NameEn = "Gold",      Value = 55,   Health = 12, Chance = 4,  Depth = 2, DiscoverReward = 150,  Trait = "Plain", Color = Color3.fromRGB(255, 196, 54),  Material = Enum.Material.Metal},
    {Id = "Crystal",  Name = "수정",   NameEn = "Crystal",   Value = 160,  Health = 18, Chance = 1,  Depth = 3, DiscoverReward = 400,  Trait = "Gem", Color = Color3.fromRGB(93, 220, 255),  Material = Enum.Material.Neon},
    {Id = "Obsidian", Name = "흑요석", NameEn = "Obsidian",  Value = 420,  Health = 24, Chance = 20, Depth = 4, DiscoverReward = 300,  Trait = "Plain", Color = Color3.fromRGB(120, 85, 165),  Material = Enum.Material.Slate},
    {Id = "Ruby",     Name = "루비",   NameEn = "Ruby",      Value = 900,  Health = 32, Chance = 12, Depth = 5, DiscoverReward = 600,  Trait = "Gem", Color = Color3.fromRGB(225, 55, 85),   Material = Enum.Material.Neon},
    {Id = "Diamond",  Name = "다이아", NameEn = "Diamond",   Value = 2000, Health = 46, Chance = 6,  Depth = 6, DiscoverReward = 1500, Trait = "Gem", Color = Color3.fromRGB(150, 235, 255), Material = Enum.Material.Neon},
    {Id = "Magma",    Name = "용암석", NameEn = "Magma",     Value = 3000, Health = 40, Chance = 30, Depth = 7, DiscoverReward = 1500, Trait = "Volatile", Color = Color3.fromRGB(255, 120, 70),  Material = Enum.Material.Neon},
    {Id = "Prism",    Name = "프리즘", NameEn = "Prism",     Value = 7000, Health = 55, Chance = 10, Depth = 8, DiscoverReward = 3000, Trait = "Gem", Color = Color3.fromRGB(190, 255, 240), Material = Enum.Material.Neon},
    {Id = "Sapphire", Name = "사파이어", NameEn = "Sapphire", Value = 16000, Health = 70, Chance = 25, Depth = 9, DiscoverReward = 2500, Trait = "Gem", Color = Color3.fromRGB(80, 140, 255),  Material = Enum.Material.Neon},
    {Id = "StarStone", Name = "별빛석", NameEn = "StarStone", Value = 40000, Health = 90, Chance = 6,  Depth = 9, DiscoverReward = 4000, Trait = "Gem", Color = Color3.fromRGB(255, 245, 190), Material = Enum.Material.Neon},
}

-- 광물 특성: Gem은 체력이 절반 이하로 내려가면 6초 동안 약점이 열려 피해가 2배다.
-- Volatile(용암석)은 부술 때 가방에 자리가 있으면 한 개를 더 준다.
Config.GEM_WEAK_POINT_RATIO = 0.5
Config.GEM_WEAK_POINT_DURATION = 6
Config.GEM_WEAK_POINT_MULTIPLIER = 2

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
    {Id = "Mine",    Target = "MineBeacon", TextEn = "Mine 3 ores", Text = "광물 3개 캐기",       HintEn = "Follow the light beam and mine ores", Hint = "빛 기둥을 따라가 광물을 채굴하세요", Count = 3, Reward = 100},
    {Id = "Sell",    Target = "SellPad",    TextEn = "Sell ores at the sales pad", Text = "판매소에서 광물 팔기", HintEn = "Use the green sales pad", Hint = "초록색 판매소 발판을 이용하세요",   Count = 1, Reward = 150},
    {Id = "Pickaxe", Target = "PickaxePad", TextEn = "Upgrade your pickaxe", Text = "곡괭이 강화하기",      HintEn = "Use the yellow pickaxe pad", Hint = "노란색 곡괭이 강화 발판을 이용하세요",     Count = 1, Reward = 300},
    {Id = "Bag",     Target = "BagPad",     TextEn = "Upgrade your bag", Text = "가방 강화하기",        HintEn = "Use the blue bag pad", Hint = "파란색 가방 발판을 이용하세요",     Count = 1, Reward = 450},
    {Id = "Rebirth", Target = "RebirthPad", TextEn = "Rebirth", Text = "환생하기",             HintEn = "Hold the purple rebirth pad", Hint = "보라색 환생 발판에서 길게 누르세요",   Count = 1, Reward = 2500},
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
    {Id = "PickaxeMax", Name = "곡괭이 장인", NameEn = "Pickaxe Master",  Text = "곡괭이 최고 강화",        TextEn = "Max out your pickaxe",           Stat = "Power",       Goal = 23,  Reward = 400},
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

-- 펫: 펫 알을 부화해 얻고, 한 마리를 장착해 효과를 받는다. 중복 펫은 합성해 최대 5레벨까지 오른다.
-- Effect가 Sell이면 광물 판매 코인, Luck이면 추가 광물 확률이 레벨마다 Bonus만큼 오른다.
Config.PET_MAX_LEVEL = 5
-- 펫 6종을 모두 보유하면 장착한 펫과 별개로 주는 도감 완성 보너스.
Config.PET_SET_SELL_BONUS = 0.05
Config.PET_SET_LUCK_BONUS = 0.05
Config.PETS = {
    {Id = "Pebble",      Name = "조약돌",     NameEn = "Pebble",      Effect = "Sell", Bonus = 0.02},
    {Id = "Mole",        Name = "두더지",     NameEn = "Mole",        Effect = "Luck", Bonus = 0.01},
    {Id = "GlowBat",     Name = "발광 박쥐",  NameEn = "Glow Bat",    Effect = "Sell", Bonus = 0.03},
    {Id = "CrystalFox",  Name = "수정 여우",  NameEn = "Crystal Fox", Effect = "Luck", Bonus = 0.02},
    {Id = "MagmaTurtle", Name = "용암 거북",  NameEn = "Magma Turtle", Effect = "Sell", Bonus = 0.05},
    {Id = "FrostOwl",    Name = "빙하 부엉이", NameEn = "Frost Owl",   Effect = "Luck", Bonus = 0.03},
}
Config.PET_EGGS = {
    {Id = "StoneEgg", Name = "돌 알",   NameEn = "Stone Egg", Cost = 150,   Rebirth = 0, DuplicateCoins = 40,
        Pets = {{Id = "Pebble", Weight = 60}, {Id = "Mole", Weight = 40}}},
    {Id = "DeepEgg",  Name = "심층 알", NameEn = "Deep Egg",  Cost = 1200,  Rebirth = 1, DuplicateCoins = 300,
        Pets = {{Id = "Pebble", Weight = 20}, {Id = "Mole", Weight = 20}, {Id = "GlowBat", Weight = 35}, {Id = "CrystalFox", Weight = 25}}},
    {Id = "LavaEgg",  Name = "용암 알", NameEn = "Lava Egg",  Cost = 5000,  Rebirth = 3, DuplicateCoins = 1250,
        Pets = {{Id = "GlowBat", Weight = 25}, {Id = "CrystalFox", Weight = 25}, {Id = "MagmaTurtle", Weight = 50}}},
    {Id = "FrostEgg", Name = "빙하 알", NameEn = "Frost Egg", Cost = 15000, Rebirth = 5, DuplicateCoins = 3750,
        Pets = {{Id = "CrystalFox", Weight = 25}, {Id = "MagmaTurtle", Weight = 20}, {Id = "FrostOwl", Weight = 55}}},
}

function Config.petById(id)
    for _, pet in ipairs(Config.PETS) do
        if pet.Id == id then return pet end
    end
    return nil
end

function Config.petEggById(id)
    for _, egg in ipairs(Config.PET_EGGS) do
        if egg.Id == id then return egg end
    end
    return nil
end

-- 광물 특성. 모르는 값은 기본 특성 Plain으로 본다.
function Config.oreTrait(ore)
    if type(ore) ~= "table" then return "Plain" end
    return ore.Trait or "Plain"
end

-- 펫을 한 마리 이상 보유했는지, 6종을 모두 보유했는지 본다.
function Config.petSetComplete(pets)
    if type(pets) ~= "table" then return false end
    for _, pet in ipairs(Config.PETS) do
        local level = math.floor(tonumber(pets[pet.Id]) or 0)
        if level < 1 then return false end
    end
    return true
end

-- 광산별 탐험 퍼즐 설정과 첫 발견 보상.
function Config.explorationPuzzle(areaId)
    local id = areaId == "Main" and "Mine" or areaId
    return Config.EXPLORATION_PUZZLES[id]
end

function Config.explorationFirstFind(areaId)
    local id = areaId == "Main" and "Mine" or areaId
    return Config.EXPLORATION_FIRST_FINDS[id] or 0
end

-- 펫 레벨에 따른 효과 문구. 레벨이 0 이하면 빈 문자열이다.
function Config.petEffectText(pet, level, lang)
    if not pet then return "" end
    local n = math.clamp(math.floor(tonumber(level) or 0), 0, Config.PET_MAX_LEVEL)
    if n <= 0 then return "" end
    local pct = math.floor(pet.Bonus * n * 1000 + 0.5) / 10
    local amount = tostring(pct):gsub("%.0$", "")
    if pet.Effect == "Sell" then
        if lang == "en" then return ("Ore sale coins +%s%%"):format(amount) end
        return ("광물 판매 코인 +%s%%"):format(amount)
    end
    if lang == "en" then return ("Luck +%s%%p (extra ore)"):format(amount) end
    return ("행운 +%s%%p (추가 광물)"):format(amount)
end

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
    Pets = {}, EquippedPet = "", ExplorationFinds = {}, SpecialAbility = "",
}

Config.PICKAXE_UPGRADES = {
    {Power = 2, Cost = 450},
    {Power = 3, Cost = 1350},
    {Power = 5, Cost = 4800},
    {Power = 8, Cost = 12000},
    {Power = 9, Cost = 20000},
    {Power = 10, Cost = 32000},
    {Power = 11, Cost = 50000},
    {Power = 12, Cost = 76000},
    {Power = 13, Cost = 115000},
    {Power = 14, Cost = 170000},
    {Power = 15, Cost = 250000},
    {Power = 16, Cost = 360000},
    {Power = 17, Cost = 520000},
    {Power = 18, Cost = 740000},
    {Power = 19, Cost = 1050000},
    {Power = 20, Cost = 1500000},
    {Power = 21, Cost = 2100000},
    {Power = 22, Cost = 2900000},
    {Power = 23, Cost = 4000000},
}

-- HUD에 보여 주는 곡괭이 단계 이름. Power 오름차순이다. 모두 20단계다.
Config.PICKAXE_TIERS = {
    {Power = 1, Name = "나무 곡괭이", NameEn = "Wooden Pickaxe"},
    {Power = 2, Name = "돌 곡괭이", NameEn = "Stone Pickaxe"},
    {Power = 3, Name = "철 곡괭이", NameEn = "Iron Pickaxe"},
    {Power = 5, Name = "금 곡괭이", NameEn = "Golden Pickaxe"},
    {Power = 8, Name = "다이아 곡괭이", NameEn = "Diamond Pickaxe"},
    {Power = 9, Name = "흑요석 곡괭이", NameEn = "Obsidian Pickaxe"},
    {Power = 10, Name = "루비 곡괭이", NameEn = "Ruby Pickaxe"},
    {Power = 11, Name = "사파이어 곡괭이", NameEn = "Sapphire Pickaxe"},
    {Power = 12, Name = "에메랄드 곡괭이", NameEn = "Emerald Pickaxe"},
    {Power = 13, Name = "토파즈 곡괭이", NameEn = "Topaz Pickaxe"},
    {Power = 14, Name = "자수정 곡괭이", NameEn = "Amethyst Pickaxe"},
    {Power = 15, Name = "유성 곡괭이", NameEn = "Meteor Pickaxe"},
    {Power = 16, Name = "심해 곡괭이", NameEn = "Abyssal Pickaxe"},
    {Power = 17, Name = "용암 곡괭이", NameEn = "Magma Pickaxe"},
    {Power = 18, Name = "빙하 곡괭이", NameEn = "Glacial Pickaxe"},
    {Power = 19, Name = "별빛 곡괭이", NameEn = "Starlight Pickaxe"},
    {Power = 20, Name = "고대 곡괭이", NameEn = "Ancient Pickaxe"},
    {Power = 21, Name = "핵 곡괭이", NameEn = "Core Pickaxe"},
    {Power = 22, Name = "우주 곡괭이", NameEn = "Cosmic Pickaxe"},
    {Power = 23, Name = "전설 곡괭이", NameEn = "Legendary Pickaxe"},
}

-- 특수 능력: 첫 환생 후 하나를 골라 자유롭게 바꿀 수 있다. 저장 필드는 SpecialAbility다.
Config.ABILITY_MIN_REBIRTHS = 1
Config.ABILITIES = {
    {Id = "Prospector", Name = "광부의 눈", NameEn = "Prospector's Eye", Desc = "광물 가치 +10%", DescEn = "Ore value +10%", ValueBonus = 0.10},
    {Id = "Lucky", Name = "행운의 손", NameEn = "Lucky Hands", Desc = "추가 광물 확률 +8%", DescEn = "Extra ore chance +8%", LuckBonus = 0.08},
    {Id = "Swift", Name = "신속한 손", NameEn = "Quick Hands", Desc = "채굴 간격 -10% · 이동 속도 +1", DescEn = "Mine interval -10% · Move speed +1", CooldownMultiplier = 0.90, SpeedBonus = 1},
}

Config.BAG_UPGRADES = {
    {Capacity = 50,  Cost = 80},
    {Capacity = 80,  Cost = 240},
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

-- 공격력에서 곡괭이 단계(1부터)를 찾는다. 오래된 저장의 1·2·3·5·8도 그대로 맞는 단계가 된다.
function Config.pickaxeTierForPower(power)
    local value = tonumber(power) or 1
    local index = 1
    for i, tier in ipairs(Config.PICKAXE_TIERS) do
        if value >= tier.Power then index = i end
    end
    return index
end

-- 곡괭이 단계의 공격력. 범위 밖 번호는 가까운 단계로 맞춘다.
function Config.pickaxeTierPower(tier)
    local index = math.clamp(math.floor(tonumber(tier) or 1), 1, #Config.PICKAXE_TIERS)
    return Config.PICKAXE_TIERS[index].Power
end

function Config.abilityById(id)
    if type(id) ~= "string" then return nil end
    for _, ability in ipairs(Config.ABILITIES) do
        if ability.Id == id then return ability end
    end
    return nil
end

function Config.abilityUnlocked(rebirths, id)
    local count = math.max(0, math.floor(tonumber(rebirths) or 0))
    return count >= Config.ABILITY_MIN_REBIRTHS and Config.abilityById(id) ~= nil
end

-- 지금 저장 데이터에서 적용되는 특수 능력. 잠금 상태의 Id는 적용하지 않는다.
function Config.abilityFor(data)
    if type(data) ~= "table" then return nil end
    local ability = Config.abilityById(data.SpecialAbility)
    if ability and Config.abilityUnlocked(data.Rebirths, ability.Id) then return ability end
    return nil
end

function Config.valueMultiplier(data)
    if type(data) ~= "table" then data = {} end
    local rebirths = math.max(0, math.floor(tonumber(data.Rebirths) or 0))
    local shop = type(data.RebirthShop) == "table" and data.RebirthShop or {}
    local valueLevel = math.max(0, math.floor(tonumber(shop.Value) or 0))
    local ability = Config.abilityFor(data)
    local abilityBonus = ability and (tonumber(ability.ValueBonus) or 0) or 0
    return 1 + Config.REBIRTH_VALUE_BONUS * rebirths + Config.SHOP_VALUE_PER_LEVEL * valueLevel + abilityBonus
end

-- 환생 횟수에서 가장 깊게 열린 광산. 그 광산의 RebirthMinTier가 다음 환생 최소 곡괭이 단계다.
function Config.rebirthRequirementMine(rebirths)
    local count = math.max(0, math.floor(tonumber(rebirths) or 0))
    local best
    for _, info in ipairs(Config.MINE_AREAS) do
        if (info.Required or 0) <= count then
            if not best or (info.RebirthMinTier or 1) > (best.RebirthMinTier or 1) then
                best = info
            end
        end
    end
    return best or Config.MINE_AREAS[1]
end

function Config.rebirthMinTier(rebirths)
    local info = Config.rebirthRequirementMine(rebirths)
    return info and (info.RebirthMinTier or 1) or 1
end

function Config.rebirthMinPower(rebirths)
    return Config.pickaxeTierPower(Config.rebirthMinTier(rebirths))
end

-- 환생 전 미리보기: 바뀌는 값과 유지되는 값을 한 번에 계산한다.
function Config.rebirthPreview(data)
    if type(data) ~= "table" then data = {} end
    local rebirths = math.max(0, math.floor(tonumber(data.Rebirths) or 0))
    local power = math.max(1, math.floor(tonumber(data.PickaxePower) or 1))
    local shop = type(data.RebirthShop) == "table" and data.RebirthShop or {}
    local mine = Config.rebirthRequirementMine(rebirths)
    local minTier = mine and (mine.RebirthMinTier or 1) or 1
    local minPower = Config.pickaxeTierPower(minTier)
    local cost = Config.rebirthCost(rebirths)
    local coins = math.max(0, math.floor(tonumber(data.Coins) or 0))
    local nextPower = Config.rebirthStartingPower(rebirths + 1)
    local before = Config.valueMultiplier(data)
    local after = Config.valueMultiplier({Rebirths = rebirths + 1, RebirthShop = shop, SpecialAbility = data.SpecialAbility})
    local oresCleared = 0
    if type(data.Ores) == "table" then
        for _, n in pairs(data.Ores) do
            oresCleared += math.max(0, math.floor(tonumber(n) or 0))
        end
    end
    local tierMet = power >= minPower
    local costMet = coins >= cost
    return {
        NextRebirths = rebirths + 1,
        CurrentTier = Config.pickaxeTierForPower(power),
        CurrentPower = power,
        RequiredMine = mine and mine.Id or "Mine",
        RequiredTier = minTier,
        RequiredPower = minPower,
        TierMet = tierMet,
        Cost = cost,
        Coins = coins,
        CostMet = costMet,
        Ready = tierMet and costMet,
        CoinReward = Config.nextRebirthReward(rebirths, shop.RebirthGain),
        ValueBonusBefore = math.floor((before - 1) * 100 + 0.5),
        ValueBonusAfter = math.floor((after - 1) * 100 + 0.5),
        NextStartingPower = nextPower,
        NextStartingTier = Config.pickaxeTierForPower(nextPower),
        ResetBagCapacity = Config.DEFAULT_DATA.BagCapacity,
        OresCleared = oresCleared,
    }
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
    -- 환생할수록 광물 가치와 함께 오프라인 보상도 커진다.
    local rebirthScale = 1 + Config.REBIRTH_VALUE_BONUS * math.max(0, math.floor(reb))
    local coins = math.floor(math.floor(seconds / 60) * perMinute * bonus * rebirthScale + 0.5)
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
