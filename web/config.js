/* Deep Mine web preview config.
 * Numbers, texts and item lists are copied from src/GameConfig.lua so the
 * browser preview follows the same rules as the Roblox game.
 */
(function (root) {
  "use strict";

  const Config = {};

  Config.DATA_VERSION = 4;
  Config.MAX_MINE_DISTANCE = 28;
  Config.MINE_COOLDOWN = 0.3;
  Config.ORE_RESPAWN_SECONDS = 8;

  // Language setting: "ko" (Korean) or "en" (English) for the HUD and notifications.
  Config.DEFAULT_LANGUAGE = "ko";

  Config.OFFLINE_MIN_SECONDS = 300;
  Config.OFFLINE_MAX_SECONDS = 4 * 60 * 60;
  Config.OFFLINE_BASE_PER_MINUTE = 2;
  Config.OFFLINE_PER_REBIRTH = 3;

  Config.REBIRTH_VALUE_BONUS = 0.25;
  Config.REBIRTH_BASE_COST = 22500;
  Config.REBIRTH_COST_STEP = 22500;

  Config.BASE_WALK_SPEED = 16;
  Config.SHOP_SPEED_PER_LEVEL = 2;
  Config.SHOP_VALUE_PER_LEVEL = 0.05;
  Config.SHOP_LUCK_PER_LEVEL = 0.10;
  Config.SHOP_REACH_PER_LEVEL = 3;
  Config.SHOP_REBIRTH_BONUS_PER_LEVEL = 1;
  Config.AUTO_MINE_BASE_INTERVAL = 3;
  Config.AUTO_MINE_INTERVAL_STEP = 1;
  Config.MINE_COOLDOWN_MIN = 0.15;
  Config.SHOP_MINE_COOLDOWN_PER_LEVEL = 0.03;
  Config.SHOP_OFFLINE_PER_LEVEL = 0.20;

  // Roblox NanumGothic cloud font asset. The browser preview uses system Korean fonts.
  Config.KOREAN_FONT_ID = 12187361718;

  Config.MINE_FIRST_VISIT_REWARDS = {
    Deep: 500,
    Lava: 3000,
    Frost: 2000,
  };

  Config.MINE_TREASURES = {
    Deep: { Id: "Deep", Name: "심층 보물상자", NameEn: "Deep Treasure Chest", Reward: 800 },
    Lava: { Id: "Lava", Name: "용암 보물상자", NameEn: "Lava Treasure Chest", Reward: 5000 },
    Frost: { Id: "Frost", Name: "빙하 보물상자", NameEn: "Frost Treasure Chest", Reward: 20000 },
  };

  // 탐험 퍼즐: 광산마다 푸는 방식이 다르다.
  // Deep은 룬 순서, Lava는 8초 안에 밸브 3개를 모두 열기, Frost는 15초 안에 룬 3개를 모두 공명시키기다.
  Config.EXPLORATION_PUZZLES = {
    Deep: { Type: "Sequence" },
    Lava: { Type: "Valves", Window: 8 },
    Frost: { Type: "Simultaneous", Window: 15 },
  };
  // 광산별 탐험 퍼즐을 처음 풀었을 때 한 번만 주는 발견 보상.
  Config.EXPLORATION_FIRST_FINDS = {
    Deep: 600,
    Lava: 2500,
    Frost: 10000,
  };

  Config.MINE_GOAL_AREAS = [
    { Id: "Deep", Title: "심층 광산", TitleEn: "Deep Mine", Required: 1 },
    { Id: "Lava", Title: "용암 광산", TitleEn: "Lava Mine", Required: 3 },
    { Id: "Frost", Title: "빙하 광산", TitleEn: "Frost Mine", Required: 5 },
  ];
  Config.MINE_GOALS = {
    Deep: [
      { Id: "DeepRuby", Text: "루비 5개 캐기", TextEn: "Mine 5 Rubies", OreId: "Ruby", Count: 5, Reward: 3000 },
      { Id: "DeepDiamond", Text: "다이아 2개 캐기", TextEn: "Mine 2 Diamonds", OreId: "Diamond", Count: 2, Reward: 7000 },
    ],
    Lava: [
      { Id: "LavaPrism", Text: "프리즘 3개 캐기", TextEn: "Mine 3 Prisms", OreId: "Prism", Count: 3, Reward: 10000 },
      { Id: "LavaMagma", Text: "용암석 8개 캐기", TextEn: "Mine 8 Magma", OreId: "Magma", Count: 8, Reward: 16000 },
    ],
    Frost: [
      { Id: "FrostStar", Text: "별빛석 2개 캐기", TextEn: "Mine 2 Star Stones", OreId: "StarStone", Count: 2, Reward: 30000 },
      { Id: "FrostSapphire", Text: "사파이어 4개 캐기", TextEn: "Mine 4 Sapphires", OreId: "Sapphire", Count: 4, Reward: 45000 },
    ],
  };
  Config.RARE_DISCOVER_REWARD = 600;
  Config.MULTI_BREAK_RADIUS = 8;
  Config.BOSS_ORE = {
    Id: "BossCore", Name: "고대 핵", NameEn: "Ancient Core",
    Reward: 5000, HealthBase: 120, HealthPerRebirth: 40,
    SpawnEvery: 20, Duration: 60,
    TelegraphDuration: 3, WeakPointDuration: 5, WeakPointDamageMultiplier: 2,
    WaveRadius: 16, WavePenaltyDuration: 2,
    Color: "#be5aff", TelegraphColor: "#ffae48", WeakPointColor: "#4ae0ff", Material: "Neon",
    AreaRewards: { Mine: 5000, Deep: 15000, Lava: 40000, Frost: 100000 },
  };
  Config.BOSS_KILL_MILESTONES = [
    { Kills: 5, Reward: 10000 },
    { Kills: 15, Reward: 30000 },
    { Kills: 40, Reward: 100000 },
  ];
  Config.LUCKY_VEIN = {
    Id: "LuckyVein", NameEn: "Lucky Vein", Name: "행운 광맥", Reward: 600,
    IntervalMin: 180, IntervalMax: 300, Duration: 40,
    HealthBase: 30, HealthPerRebirth: 10,
    Color: "#ffd640", Material: "Neon",
    AreaRewards: { Mine: 600, Deep: 2000, Lava: 5000, Frost: 12000 },
  };
  // 연속 채굴 콤보: 첫 환생 후부터 Window초 안에 일반 광물을 계속 부수면 콤보가 이어지고, Step콤보마다 광산별 보너스 코인을 준다.
  Config.MINING_COMBO = {
    MinRebirths: 1, Window: 4, Step: 10,
    AreaRewards: { Mine: 10, Deep: 300, Lava: 1200, Frost: 5000 },
  };

  Config.MINE_AREAS = [
    { Id: "Mine", Title: "일반 광산", TitleEn: "Main Mine", Short: "일반", ShortEn: "Main", Required: 0, RebirthMinTier: 5, MinDepth: 0, MaxDepth: 3 },
    { Id: "Deep", Title: "심층 광산", TitleEn: "Deep Mine", Short: "심층", ShortEn: "Deep", Required: 1, RebirthMinTier: 10, MinDepth: 4, MaxDepth: 6 },
    { Id: "Lava", Title: "용암 광산", TitleEn: "Lava Mine", Short: "용암", ShortEn: "Lava", Required: 3, RebirthMinTier: 15, MinDepth: 7, MaxDepth: 8 },
    { Id: "Frost", Title: "빙하 광산", TitleEn: "Frost Mine", Short: "빙하", ShortEn: "Frost", Required: 5, RebirthMinTier: 20, MinDepth: 9, MaxDepth: 9 },
  ];

  Config.ORES = [
    { Id: "Stone", NameEn: "Stone", Name: "돌", Value: 2, Health: 3, Chance: 62, Depth: 0, DiscoverReward: 10, Trait: "Plain", Color: "#69707a", Material: "Slate" },
    { Id: "Copper", NameEn: "Copper", Name: "구리", Value: 8, Health: 5, Chance: 22, Depth: 0, DiscoverReward: 25, Trait: "Plain", Color: "#be7044", Material: "Metal" },
    { Id: "Iron", NameEn: "Iron", Name: "철", Value: 18, Health: 8, Chance: 11, Depth: 1, DiscoverReward: 60, Trait: "Plain", Color: "#9ba5b1", Material: "Metal" },
    { Id: "Gold", NameEn: "Gold", Name: "금", Value: 55, Health: 12, Chance: 4, Depth: 2, DiscoverReward: 150, Trait: "Plain", Color: "#ffc436", Material: "Metal" },
    { Id: "Crystal", NameEn: "Crystal", Name: "수정", Value: 160, Health: 18, Chance: 1, Depth: 3, DiscoverReward: 400, Trait: "Gem", Color: "#5ddcff", Material: "Neon" },
    { Id: "Obsidian", NameEn: "Obsidian", Name: "흑요석", Value: 420, Health: 24, Chance: 20, Depth: 4, DiscoverReward: 300, Trait: "Plain", Color: "#7855a5", Material: "Slate" },
    { Id: "Ruby", NameEn: "Ruby", Name: "루비", Value: 900, Health: 32, Chance: 12, Depth: 5, DiscoverReward: 600, Trait: "Gem", Color: "#e13755", Material: "Neon" },
    { Id: "Diamond", NameEn: "Diamond", Name: "다이아", Value: 2000, Health: 46, Chance: 6, Depth: 6, DiscoverReward: 1500, Trait: "Gem", Color: "#96ebff", Material: "Neon" },
    { Id: "Magma", NameEn: "Magma", Name: "용암석", Value: 3000, Health: 40, Chance: 30, Depth: 7, DiscoverReward: 1500, Trait: "Volatile", Color: "#ff7846", Material: "Neon" },
    { Id: "Prism", NameEn: "Prism", Name: "프리즘", Value: 7000, Health: 55, Chance: 10, Depth: 8, DiscoverReward: 3000, Trait: "Gem", Color: "#befff0", Material: "Neon" },
    { Id: "Sapphire", NameEn: "Sapphire", Name: "사파이어", Value: 16000, Health: 70, Chance: 25, Depth: 9, DiscoverReward: 2500, Trait: "Gem", Color: "#508cff", Material: "Neon" },
    { Id: "StarStone", NameEn: "StarStone", Name: "별빛석", Value: 40000, Health: 90, Chance: 6, Depth: 9, DiscoverReward: 4000, Trait: "Gem", Color: "#fff5be", Material: "Neon" },
  ];

  // 광물 특성: Gem은 체력이 절반 이하로 내려가면 6초 동안 약점이 열려 피해가 2배다.
  // Volatile(용암석)은 부술 때 가방에 자리가 있으면 한 개를 더 준다.
  Config.GEM_WEAK_POINT_RATIO = 0.5;
  Config.GEM_WEAK_POINT_DURATION = 6;
  Config.GEM_WEAK_POINT_MULTIPLIER = 2;

  // 광산별 도감 완성 보상: 그 광산에 나오는 광물을 모두 발견하면 한 번만 보너스 코인을 준다.
  Config.COLLECTION_REWARDS = { Mine: 200, Deep: 4000, Lava: 8000, Frost: 16000 };

  Config.TUTORIAL_STEPS = [
    { Id: "Mine", TextEn: "Follow the light beam and mine 3 ores", Text: "빛 기둥을 따라가 광물을 3개 캐세요", HintEn: "Follow the light beam and mine ores", Hint: "빛 기둥을 따라가 광물을 채굴하세요" },
    { Id: "Sell", TextEn: "Sell ores at the sales pad", Text: "판매소에서 광물 팔기", HintEn: "Use the green sales pad", Hint: "초록색 판매소 발판을 이용하세요" },
    { Id: "Pickaxe", TextEn: "Upgrade your pickaxe", Text: "곡괭이 강화하기", HintEn: "Use the yellow pickaxe pad", Hint: "노란색 곡괭이 강화 발판을 이용하세요" },
    { Id: "Bag", TextEn: "Upgrade your bag", Text: "가방 강화하기", HintEn: "Use the blue bag pad", Hint: "파란색 가방 강화 발판을 이용하세요" },
    { Id: "Rebirth", TextEn: "Rebirth", Text: "환생하기", HintEn: "Hold the purple rebirth pad", Hint: "보라색 환생 발판에서 길게 누르세요" },
  ];

  Config.QUESTS = [
    { Id: "Mine", Target: "MineBeacon", TextEn: "Mine 3 ores", Text: "광물 3개 캐기", HintEn: "Follow the light beam and mine ores", Hint: "빛 기둥을 따라가 광물을 채굴하세요", Count: 3, Reward: 100 },
    { Id: "Sell", Target: "SellPad", TextEn: "Sell ores at the sales pad", Text: "판매소에서 광물 팔기", HintEn: "Use the green sales pad", Hint: "초록색 판매소 발판을 이용하세요", Count: 1, Reward: 150 },
    { Id: "Pickaxe", Target: "PickaxePad", TextEn: "Upgrade your pickaxe", Text: "곡괭이 강화하기", HintEn: "Use the yellow pickaxe pad", Hint: "노란색 곡괭이 강화 발판을 이용하세요", Count: 1, Reward: 300 },
    { Id: "Bag", Target: "BagPad", TextEn: "Upgrade your bag", Text: "가방 강화하기", HintEn: "Use the blue bag pad", Hint: "파란색 가방 발판을 이용하세요", Count: 1, Reward: 450 },
    { Id: "Rebirth", Target: "RebirthPad", TextEn: "Rebirth", Text: "환생하기", HintEn: "Hold the purple rebirth pad", Hint: "보라색 환생 발판에서 길게 누르세요", Count: 1, Reward: 2500 },
  ];

  Config.REPEAT_QUESTS = [
    { Id: "Mine", Target: "MineBeacon", TextEn: "Mine 10 ores", Text: "광물 10개 캐기", HintEn: "Follow the light beam and mine ores", Hint: "빛 기둥을 따라가 광물을 채굴하세요", Count: 10, Reward: 120 },
    { Id: "Sell", Target: "SellPad", TextEn: "Sell 10 ores", Text: "광물 10개 판매하기", HintEn: "Use the green sales pad", Hint: "초록색 판매소 발판을 이용하세요", Count: 10, Reward: 160 },
    { Id: "Mine", Target: "MineBeacon", TextEn: "Mine 20 ores", Text: "광물 20개 캐기", HintEn: "Follow the light beam and mine ores", Hint: "빛 기둥을 따라가 광물을 채굴하세요", Count: 20, Reward: 260 },
    { Id: "Sell", Target: "SellPad", TextEn: "Sell 20 ores", Text: "광물 20개 판매하기", HintEn: "Use the green sales pad", Hint: "초록색 판매소 발판을 이용하세요", Count: 20, Reward: 340 },
    { Id: "Pickaxe", Target: "PickaxePad", TextEn: "Upgrade your pickaxe or bag", Text: "곡괭이 또는 가방 강화하기", HintEn: "Use the yellow pickaxe upgrade pad", Hint: "노란색 곡괭이 강화 발판을 이용하세요", AlsoIds: { Bag: true }, Count: 1, Reward: 450 },
    { Id: "Rebirth", Target: "RebirthPad", TextEn: "Rebirth", Text: "환생하기", HintEn: "Hold the purple rebirth pad", Hint: "보라색 환생 발판에서 길게 누르세요", Count: 1, Reward: 800 },
  ];

  Config.REBIRTH_SHOP = [
    { Id: "Speed", NameEn: "Speed", Name: "이동 속도", MaxLevel: 5, BaseCost: 1, CostStep: 1 },
    { Id: "Value", NameEn: "Ore Value", Name: "광물 가치", MaxLevel: 5, BaseCost: 1, CostStep: 1 },
    { Id: "Luck", NameEn: "Luck", Name: "행운", MaxLevel: 5, BaseCost: 2, CostStep: 1 },
    { Id: "AutoSell", NameEn: "Auto Sell", Name: "자동 판매", MaxLevel: 1, BaseCost: 5, CostStep: 0 },
    { Id: "AutoMine", NameEn: "Auto Mine", Name: "자동 채굴", MaxLevel: 3, BaseCost: 8, CostStep: 6 },
    { Id: "Reach", NameEn: "Reach", Name: "채굴 거리", MaxLevel: 5, BaseCost: 3, CostStep: 2 },
    { Id: "RebirthGain", NameEn: "Rebirth Gain", Name: "환생 보상", MaxLevel: 5, BaseCost: 4, CostStep: 3 },
    { Id: "MiningSpeed", NameEn: "Mine Speed", Name: "곡괭이 속도", MaxLevel: 5, BaseCost: 2, CostStep: 2 },
    { Id: "OfflineGain", NameEn: "Offline", Name: "오프라인", MaxLevel: 5, BaseCost: 2, CostStep: 1 },
  ];

  Config.ACHIEVEMENTS = [
    { Id: "FirstMine", NameEn: "First Mine", Name: "첫 채굴", TextEn: "Mine 1 ore", Text: "광물 1개 캐기", Stat: "Mined", Goal: 1, Reward: 20 },
    { Id: "Sell10", NameEn: "Start Selling", Name: "판매 시작", TextEn: "Sell 10 ores", Text: "광물 10개 판매하기", Stat: "Sold", Goal: 10, Reward: 80 },
    { Id: "Mine100", NameEn: "Veteran Miner", Name: "베테랑 광부", TextEn: "Mine 100 ores", Text: "광물 100개 캐기", Stat: "Mined", Goal: 100, Reward: 300 },
    { Id: "PickaxeMax", NameEn: "Pickaxe Master", Name: "곡괭이 장인", TextEn: "Max out your pickaxe", Text: "곡괭이 최고 강화", Stat: "Power", Goal: 23, Reward: 400 },
    { Id: "BagMax", NameEn: "Bag Master", Name: "가방 장인", TextEn: "Max out your bag", Text: "가방 최고 강화", Stat: "BagCapacity", Goal: 200, Reward: 400 },
    { Id: "Rebirth1", NameEn: "First Rebirth", Name: "첫 환생", TextEn: "Rebirth once", Text: "환생 1회 하기", Stat: "Rebirths", Goal: 1, Reward: 200 },
    { Id: "Shop1", NameEn: "Shop Regular", Name: "상점 단골", TextEn: "Buy a rebirth shop upgrade", Text: "환생 상점에서 혜택 구매하기", Stat: "ShopLevels", Goal: 1, Reward: 100 },
    { Id: "Sell100", NameEn: "Sales Master", Name: "판매 달인", TextEn: "Sell 100 ores", Text: "광물 100개 판매하기", Stat: "Sold", Goal: 100, Reward: 600 },
    { Id: "Rebirth3", NameEn: "Rebirth Veteran", Name: "환생 베테랑", TextEn: "Rebirth 3 times", Text: "환생 3회 하기", Stat: "Rebirths", Goal: 3, Reward: 1000 },
    { Id: "AllOres", NameEn: "Ore Expert", Name: "광물 박사", TextEn: "Discover all 12 ores", Text: "광물 12종 모두 발견하기", Stat: "Discoveries", Goal: 12, Reward: 3000 },
    { Id: "Explorer", NameEn: "Treasure Explorer", Name: "숨은 보물 탐험가", TextEn: "Open all 3 hidden treasure chests", Text: "숨은 보물상자 3개 모두 열기", Stat: "Treasures", Goal: 3, Reward: 3000 },
  ];

  Config.MINER_RANKS = [
    { Mined: 0, NameEn: "Rookie Miner", Name: "광부 지망생", Reward: 0 },
    { Mined: 25, NameEn: "Apprentice Miner", Name: "견습 광부", Reward: 100 },
    { Mined: 100, NameEn: "Rock Breaker", Name: "돌깨기", Reward: 300 },
    { Mined: 300, NameEn: "Cave Explorer", Name: "동굴 탐험가", Reward: 800 },
    { Mined: 700, NameEn: "Skilled Miner", Name: "숙련 광부", Reward: 2000 },
    { Mined: 1500, NameEn: "Mine Engineer", Name: "광산 기술자", Reward: 5000 },
    { Mined: 3000, NameEn: "Ore Appraiser", Name: "광물 감정사", Reward: 12000 },
    { Mined: 6000, NameEn: "Deep Pioneer", Name: "심층 개척자", Reward: 30000 },
    { Mined: 12000, NameEn: "Legendary Miner", Name: "전설의 광부", Reward: 60000 },
  ];

  Config.DAILY_REWARD = 100;
  Config.DAILY_STREAK_BONUS = 50;
  Config.DAILY_STREAK_CAP = 7;
  Config.DAILY_REBIRTH_BONUS = 100;
  Config.DAILY_WEEK_BONUS = 500;
  Config.DAILY_DAY_OFFSET = 9 * 60 * 60;

  Config.DAILY_MINE_ROTATION = ["Mine", "Deep", "Lava", "Frost"];
  Config.DAILY_GOALS = [
    { Id: "DailyMine", Action: "Mine", TextEn: "Mine 15 ores", Text: "광물 15개 캐기", Count: 15, Reward: 200 },
    { Id: "DailySell", Action: "Sell", TextEn: "Sell 10 ores", Text: "광물 10개 판매하기", Count: 10, Reward: 200 },
    { Id: "DailyUpgrade", Action: "Pickaxe", AlsoIds: { Bag: true }, TextEn: "Upgrade pickaxe or bag once", Text: "곡괭이 또는 가방 1회 강화", Count: 1, Reward: 100 },
    { Id: "DailyArea", Action: "MineArea", AreaGoal: true, TextEn: "Mine 8 ores in today's goal mine", Text: "오늘의 목표 광산에서 광물 8개 캐기", Count: 8, Reward: 300 },
  ];

  Config.WEEKLY_GOALS = [
    { Id: "WeeklyMine", Action: "Mine", TextEn: "Mine 250 ores", Text: "광물 250개 캐기", Count: 250, Reward: 2500 },
    { Id: "WeeklyBoss", Action: "Boss", TextEn: "Defeat the boss ore 3 times", Text: "보스 광물 3번 격파", Count: 3, Reward: 3000 },
    { Id: "WeeklyRebirth", Action: "Rebirth", TextEn: "Rebirth once", Text: "환생 1회 하기", Count: 1, Reward: 1500 },
  ];
  Config.WEEKLY_BONUS_REBIRTH_COINS = 1;

  Config.COOP_SPEED_BONUS = 0.1;
  Config.COOP_LUCK_BONUS = 0.1;
  Config.COOP_SPEED_MIN_OTHERS = 1;
  Config.COOP_LUCK_MIN_OTHERS = 2;

  Config.DEFAULT_PICKAXE_SKIN = "Default";
  Config.PICKAXE_SKINS = [
    { Id: "Default", NameEn: "Default Pickaxe", Name: "기본 곡괭이", Color: "#a7b8c7" },
    { Id: "Gold", NameEn: "Golden Pickaxe", Name: "황금 곡괭이", Color: "#ffcd50" },
    { Id: "Crystal", NameEn: "Crystal Pickaxe", Name: "수정 곡괭이", Color: "#6ee6ff" },
    { Id: "Star", NameEn: "Starlight Pickaxe", Name: "별빛 곡괭이", Color: "#c4a0ff" },
  ];

  Config.PET_MAX_LEVEL = 5;
  // 펫 6종을 모두 보유하면 장착한 펫과 별개로 주는 도감 완성 보너스.
  Config.PET_SET_SELL_BONUS = 0.05;
  Config.PET_SET_LUCK_BONUS = 0.05;
  Config.PETS = [
    { Id: "Pebble", Name: "조약돌", NameEn: "Pebble", Effect: "Sell", Bonus: 0.02 },
    { Id: "Mole", Name: "두더지", NameEn: "Mole", Effect: "Luck", Bonus: 0.01 },
    { Id: "GlowBat", Name: "발광 박쥐", NameEn: "Glow Bat", Effect: "Sell", Bonus: 0.03 },
    { Id: "CrystalFox", Name: "수정 여우", NameEn: "Crystal Fox", Effect: "Luck", Bonus: 0.02 },
    { Id: "MagmaTurtle", Name: "용암 거북", NameEn: "Magma Turtle", Effect: "Sell", Bonus: 0.05 },
    { Id: "FrostOwl", Name: "빙하 부엉이", NameEn: "Frost Owl", Effect: "Luck", Bonus: 0.03 },
  ];
  Config.PET_EGGS = [
    { Id: "StoneEgg", Name: "돌 알", NameEn: "Stone Egg", Cost: 150, Rebirth: 0, DuplicateCoins: 40,
      Pets: [{ Id: "Pebble", Weight: 60 }, { Id: "Mole", Weight: 40 }] },
    { Id: "DeepEgg", Name: "심층 알", NameEn: "Deep Egg", Cost: 1200, Rebirth: 1, DuplicateCoins: 300,
      Pets: [{ Id: "Pebble", Weight: 20 }, { Id: "Mole", Weight: 20 }, { Id: "GlowBat", Weight: 35 }, { Id: "CrystalFox", Weight: 25 }] },
    { Id: "LavaEgg", Name: "용암 알", NameEn: "Lava Egg", Cost: 5000, Rebirth: 3, DuplicateCoins: 1250,
      Pets: [{ Id: "GlowBat", Weight: 25 }, { Id: "CrystalFox", Weight: 25 }, { Id: "MagmaTurtle", Weight: 50 }] },
    { Id: "FrostEgg", Name: "빙하 알", NameEn: "Frost Egg", Cost: 15000, Rebirth: 5, DuplicateCoins: 3750,
      Pets: [{ Id: "CrystalFox", Weight: 25 }, { Id: "MagmaTurtle", Weight: 20 }, { Id: "FrostOwl", Weight: 55 }] },
  ];

  Config.PICKAXE_UPGRADES = [
    { Power: 2, Cost: 450 },
    { Power: 3, Cost: 1350 },
    { Power: 5, Cost: 4800 },
    { Power: 8, Cost: 12000 },
    { Power: 9, Cost: 20000 },
    { Power: 10, Cost: 32000 },
    { Power: 11, Cost: 50000 },
    { Power: 12, Cost: 76000 },
    { Power: 13, Cost: 115000 },
    { Power: 14, Cost: 170000 },
    { Power: 15, Cost: 250000 },
    { Power: 16, Cost: 360000 },
    { Power: 17, Cost: 520000 },
    { Power: 18, Cost: 740000 },
    { Power: 19, Cost: 1050000 },
    { Power: 20, Cost: 1500000 },
    { Power: 21, Cost: 2100000 },
    { Power: 22, Cost: 2900000 },
    { Power: 23, Cost: 4000000 },
  ];

  Config.PICKAXE_TIERS = [
    { Power: 1, Name: "나무 곡괭이", NameEn: "Wooden Pickaxe" },
    { Power: 2, Name: "돌 곡괭이", NameEn: "Stone Pickaxe" },
    { Power: 3, Name: "철 곡괭이", NameEn: "Iron Pickaxe" },
    { Power: 5, Name: "금 곡괭이", NameEn: "Golden Pickaxe" },
    { Power: 8, Name: "다이아 곡괭이", NameEn: "Diamond Pickaxe" },
    { Power: 9, Name: "흑요석 곡괭이", NameEn: "Obsidian Pickaxe" },
    { Power: 10, Name: "루비 곡괭이", NameEn: "Ruby Pickaxe" },
    { Power: 11, Name: "사파이어 곡괭이", NameEn: "Sapphire Pickaxe" },
    { Power: 12, Name: "에메랄드 곡괭이", NameEn: "Emerald Pickaxe" },
    { Power: 13, Name: "토파즈 곡괭이", NameEn: "Topaz Pickaxe" },
    { Power: 14, Name: "자수정 곡괭이", NameEn: "Amethyst Pickaxe" },
    { Power: 15, Name: "유성 곡괭이", NameEn: "Meteor Pickaxe" },
    { Power: 16, Name: "심해 곡괭이", NameEn: "Abyssal Pickaxe" },
    { Power: 17, Name: "용암 곡괭이", NameEn: "Magma Pickaxe" },
    { Power: 18, Name: "빙하 곡괭이", NameEn: "Glacial Pickaxe" },
    { Power: 19, Name: "별빛 곡괭이", NameEn: "Starlight Pickaxe" },
    { Power: 20, Name: "고대 곡괭이", NameEn: "Ancient Pickaxe" },
    { Power: 21, Name: "핵 곡괭이", NameEn: "Core Pickaxe" },
    { Power: 22, Name: "우주 곡괭이", NameEn: "Cosmic Pickaxe" },
    { Power: 23, Name: "전설 곡괭이", NameEn: "Legendary Pickaxe" },
  ];

  Config.ABILITY_MIN_REBIRTHS = 1;
  Config.ABILITIES = [
    { Id: "Prospector", Name: "광부의 눈", NameEn: "Prospector's Eye", Desc: "광물 가치 +10%", DescEn: "Ore value +10%", ValueBonus: 0.10 },
    { Id: "Lucky", Name: "행운의 손", NameEn: "Lucky Hands", Desc: "추가 광물 확률 +8%", DescEn: "Extra ore chance +8%", LuckBonus: 0.08 },
    { Id: "Swift", Name: "신속한 손", NameEn: "Quick Hands", Desc: "채굴 간격 -10% · 이동 속도 +1", DescEn: "Mine interval -10% · Move speed +1", CooldownMultiplier: 0.90, SpeedBonus: 1 },
  ];

  Config.BAG_UPGRADES = [
    { Capacity: 50, Cost: 80 },
    { Capacity: 80, Cost: 240 },
    { Capacity: 120, Cost: 700 },
    { Capacity: 200, Cost: 2000 },
  ];

  Config.MINES = {
    Mine: {
      Id: "Mine",
      Title: "일반 광산",
      TitleEn: "Main Mine",
      Subtitle: "DEEP MINE · 광물을 캐고, 팔고, 환생하세요!",
      SubtitleEn: "DEEP MINE · Mine, sell, and rebirth!",
      Required: 0,
      EnterMessage: "일반 광산에 들어왔습니다.",
      EnterMessageEn: "Entered the Main Mine.",
      Rows: 8,
      Cols: 7,
      TierForRow: (row) => Math.floor(row / 2),
      MinDepth: 0,
      BiasOres: null,
      Background: "linear-gradient(180deg, #1a1d24 0%, #232831 55%, #2b2f38 100%)",
      Accent: "#ffd28a",
      Wall: "#30353f",
      Lamp: "#ffe2aa",
      HasTreasure: false,
    },
    Deep: {
      Id: "Deep",
      Title: "심층 광산",
      TitleEn: "Deep Mine",
      Subtitle: "깊은 곳일수록 귀한 광물이 나옵니다",
      SubtitleEn: "Rarer ores appear deeper down",
      Required: 1,
      EnterMessage: "심층 광산에 들어왔습니다. 깊은 곳일수록 귀한 광물이 나옵니다.",
      EnterMessageEn: "Entered the Deep Mine. Deeper mines have rarer ores.",
      Rows: 6,
      Cols: 5,
      TierForRow: (row) => 4 + Math.floor(row / 2),
      MinDepth: 4,
      BiasOres: { Obsidian: true, Ruby: true },
      Background: "linear-gradient(180deg, #141723 0%, #1c2233 55%, #242c40 100%)",
      Accent: "#8cc8ff",
      Wall: "#222636",
      Lamp: "#8cbeff",
      HasTreasure: true,
    },
    Lava: {
      Id: "Lava",
      Title: "용암 광산",
      TitleEn: "Lava Mine",
      Subtitle: "뜨거운 광물이 기다립니다",
      SubtitleEn: "Hot ores are waiting",
      Required: 3,
      EnterMessage: "용암 광산에 들어왔습니다. 뜨거운 광물이 기다립니다.",
      EnterMessageEn: "Entered the Lava Mine. Hot ores are waiting.",
      Rows: 4,
      Cols: 5,
      TierForRow: (row) => 7 + Math.floor(row / 2),
      MinDepth: 7,
      BiasOres: { Magma: true, Prism: true },
      Background: "linear-gradient(180deg, #1d1210 0%, #2a1916 55%, #3a2420 100%)",
      Accent: "#ff9c66",
      Wall: "#3a2824",
      Lamp: "#ff965a",
      HasTreasure: true,
    },
    Frost: {
      Id: "Frost",
      Title: "빙하 광산",
      TitleEn: "Frost Mine",
      Subtitle: "차가운 별빛 광물이 기다립니다",
      SubtitleEn: "Cold starlight ores are waiting",
      Required: 5,
      EnterMessage: "빙하 광산에 들어왔습니다. 차가운 별빛 광물이 기다립니다.",
      EnterMessageEn: "Entered the Frost Mine. Cold starlight ores are waiting.",
      Rows: 4,
      Cols: 5,
      TierForRow: () => 9,
      MinDepth: 9,
      BiasOres: { Sapphire: true, StarStone: true },
      Background: "linear-gradient(180deg, #17202c 0%, #202a3a 55%, #2c3a50 100%)",
      Accent: "#aee1ff",
      Wall: "#2e3a4e",
      Lamp: "#aadcff",
      HasTreasure: true,
    },
  };

  Config.defaultRebirthShop = function () {
    const levels = {};
    for (const item of Config.REBIRTH_SHOP) levels[item.Id] = 0;
    return levels;
  };

  Config.defaultStats = function () {
    return { Mined: 0, Sold: 0 };
  };

  Config.defaultData = function () {
    return {
      Version: Config.DATA_VERSION,
      Coins: 0,
      PickaxePower: 1,
      BagCapacity: 30,
      Ores: {},
      Rebirths: 0,
      RebirthCoins: 0,
      BossKills: 0,
      RebirthShop: Config.defaultRebirthShop(),
      Stats: Config.defaultStats(),
      Achievements: {},
      Discoveries: {},
      DiscoveryRecords: {},
      CollectionRewards: {},
      LastDaily: 0,
      DailyStreak: 0,
      QuestStep: 1,
      QuestProgress: 0,
      RepeatStep: 1,
      RepeatProgress: 0,
      LastSeen: 0,
      SoundMuted: false,
      EffectsReduced: false,
      Language: Config.DEFAULT_LANGUAGE,
      VisitedMines: {},
      TutorialStep: 0,
      FoundTreasures: {},
      MineGoals: {},
      DailyGoalDay: 0,
      DailyGoals: {},
      WeeklyGoalWeek: 0,
      WeeklyGoals: {},
      WeeklyBonusWeek: 0,
      MinerRank: 1,
      PickaxeSkin: Config.DEFAULT_PICKAXE_SKIN,
      Pets: {},
      EquippedPet: "",
      ExplorationFinds: {},
      SpecialAbility: "",
    };
  };

  Config.petById = function (id) {
    for (const pet of Config.PETS) if (pet.Id === id) return pet;
    return null;
  };

  Config.petEggById = function (id) {
    for (const egg of Config.PET_EGGS) if (egg.Id === id) return egg;
    return null;
  };

  Config.oreTrait = function (ore) {
    if (!ore || typeof ore !== "object") return "Plain";
    return ore.Trait || "Plain";
  };

  Config.petSetComplete = function (pets) {
    if (!pets || typeof pets !== "object") return false;
    for (const pet of Config.PETS) {
      const level = Math.floor(Number(pets[pet.Id]) || 0);
      if (level < 1) return false;
    }
    return true;
  };

  Config.explorationPuzzle = function (areaId) {
    const id = areaId === "Main" ? "Mine" : areaId;
    return Config.EXPLORATION_PUZZLES[id] || null;
  };

  Config.explorationFirstFind = function (areaId) {
    const id = areaId === "Main" ? "Mine" : areaId;
    return Config.EXPLORATION_FIRST_FINDS[id] || 0;
  };

  Config.petEffectText = function (pet, level, lang) {
    if (!pet) return "";
    const n = Math.min(Config.PET_MAX_LEVEL, Math.max(0, Math.floor(Number(level) || 0)));
    if (n <= 0) return "";
    const pct = Math.floor(pet.Bonus * n * 1000 + 0.5) / 10;
    const amount = String(pct).replace(/\.0$/, "");
    if (pet.Effect === "Sell") {
      return lang === "en" ? "Ore sale coins +" + amount + "%" : "광물 판매 코인 +" + amount + "%";
    }
    return lang === "en" ? "Luck +" + amount + "%p (extra ore)" : "행운 +" + amount + "%p (추가 광물)";
  };

  Config.bossReward = function (areaId) {
    const rewards = Config.BOSS_ORE.AreaRewards;
    const id = areaId === "Main" ? "Mine" : areaId;
    const reward = rewards && typeof rewards === "object" ? rewards[id] : undefined;
    return typeof reward === "number" ? reward : Config.BOSS_ORE.Reward;
  };

  Config.nextBossMilestone = function (kills) {
    const count = Number(kills) || 0;
    for (let i = 0; i < Config.BOSS_KILL_MILESTONES.length; i++) {
      if (count < Config.BOSS_KILL_MILESTONES[i].Kills) return Config.BOSS_KILL_MILESTONES[i];
    }
    return null;
  };

  Config.luckyVeinReward = function (areaId) {
    const rewards = Config.LUCKY_VEIN.AreaRewards;
    const id = areaId === "Main" ? "Mine" : areaId;
    const reward = rewards && typeof rewards === "object" ? rewards[id] : undefined;
    return typeof reward === "number" ? reward : Config.LUCKY_VEIN.Reward;
  };

  Config.miningComboReward = function (areaId) {
    const rewards = Config.MINING_COMBO.AreaRewards;
    const id = areaId === "Main" ? "Mine" : areaId;
    const reward = rewards && typeof rewards === "object" ? rewards[id] : undefined;
    return typeof reward === "number" ? reward : 0;
  };

  Config.oreById = function (id) {
    for (const ore of Config.ORES) if (ore.Id === id) return ore;
    if (id === Config.BOSS_ORE.Id) return Config.BOSS_ORE;
    return null;
  };

  Config.isRareOre = function (ore) {
    return !!ore && (ore.DiscoverReward || 0) >= Config.RARE_DISCOVER_REWARD;
  };

  // 광물 Id가 나오는 광산. 일반 광산(깊이 0~3), 심층(4~6), 용암(7~8), 빙하(9) 순서로 찾는다.
  Config.oreMineArea = function (oreId) {
    const ore = Config.oreById(oreId);
    if (!ore || ore.Id === Config.BOSS_ORE.Id) return null;
    for (const info of Config.MINE_AREAS) {
      if (ore.Depth >= info.MinDepth && ore.Depth <= info.MaxDepth) return info;
    }
    return null;
  };

  Config.multiBreakExtra = function (power) {
    power = Number(power) || 1;
    if (power >= 8) return 2;
    if (power >= 5) return 1;
    return 0;
  };

  Config.dailyMineAreaId = function (day) {
    const rotation = Config.DAILY_MINE_ROTATION;
    if (!rotation || rotation.length === 0) return "Mine";
    const d = Math.floor(Number(day) || 0);
    return rotation[((d - 1) % rotation.length + rotation.length) % rotation.length];
  };

  Config.mineAreaById = function (id) {
    for (const info of Config.MINE_AREAS) if (info.Id === id) return info;
    return null;
  };

  // 환생 횟수(rebirths)에서 새로 열리는 광산. 없으면 null이다. 일반 광산(Required 0)은 제외한다.
  Config.mineUnlockedAtRebirth = function (rebirths) {
    const count = Math.floor(Number(rebirths) || 0);
    if (count <= 0) return null;
    for (const info of Config.MINE_AREAS) {
      if ((info.Required || 0) === count) return info;
    }
    return null;
  };

  // 환생 횟수(rebirths)에서 아직 열리지 않은 가장 가까운 광산. 모두 열렸으면 null이다.
  Config.nextLockedMine = function (rebirths) {
    const count = Math.max(0, Math.floor(Number(rebirths) || 0));
    let best = null;
    for (const info of Config.MINE_AREAS) {
      const required = info.Required || 0;
      if (required > count && (!best || required < (best.Required || 0))) best = info;
    }
    return best;
  };

  function collectionAreaId(areaId) {
    return areaId === "Main" ? "Mine" : areaId;
  }

  // 광산에 나오는 광물 목록. MinDepth~MaxDepth 광물이 그 광산의 도감 대상이다.
  Config.mineOres = function (areaId) {
    const area = Config.mineAreaById(collectionAreaId(areaId));
    if (!area) return [];
    return Config.ORES.filter(function (ore) {
      return ore.Depth >= area.MinDepth && ore.Depth <= area.MaxDepth;
    });
  };

  Config.collectionReward = function (areaId) {
    return Config.COLLECTION_REWARDS[collectionAreaId(areaId)] || 0;
  };

  Config.mineCollectionDone = function (discoveries, areaId) {
    if (!discoveries || typeof discoveries !== "object") return false;
    const ores = Config.mineOres(areaId);
    if (ores.length === 0) return false;
    for (const ore of ores) if (!discoveries[ore.Id]) return false;
    return true;
  };

  Config.dailyGoalText = function (goal, day, lang) {
    if (!goal || typeof goal !== "object") return "";
    if (goal.AreaGoal) {
      const areaId = Config.dailyMineAreaId(day);
      const area = Config.mineAreaById(areaId);
      const title = area ? Config.textFor(area, "Title", lang) : areaId;
      if (Config.normalizeLanguage(lang) === "en") return "Today's goal: Mine " + goal.Count + " ores in " + title;
      return "오늘의 목표 광산: " + title + "에서 광물 " + goal.Count + "개 캐기";
    }
    return Config.textFor(goal, "Text", lang);
  };

  Config.stackValue = function (ore, count, mult) {
    return Math.floor(ore.Value * count * mult + 0.5);
  };

  Config.maxPickaxePower = function () {
    let best = 1;
    for (const upgrade of Config.PICKAXE_UPGRADES) if (upgrade.Power > best) best = upgrade.Power;
    return best;
  };
  Config.maxBagCapacity = function () {
    let best = 0;
    for (const upgrade of Config.BAG_UPGRADES) if (upgrade.Capacity > best) best = upgrade.Capacity;
    return best;
  };

  Config.rebirthCost = function (rebirths) {
    return Config.REBIRTH_BASE_COST + Config.REBIRTH_COST_STEP * rebirths;
  };

  Config.rebirthStartingPower = function (rebirths) {
    const count = Math.max(0, Math.floor(Number(rebirths) || 0));
    if (count >= 5) return 5;
    if (count >= 3) return 3;
    if (count >= 1) return 2;
    return 1;
  };

  Config.pickaxeTierForPower = function (power) {
    const value = Number(power);
    const p = Number.isFinite(value) ? value : 1;
    let index = 1;
    for (let i = 0; i < Config.PICKAXE_TIERS.length; i++) {
      if (p >= Config.PICKAXE_TIERS[i].Power) index = i + 1;
    }
    return index;
  };

  Config.pickaxeTierPower = function (tier) {
    const index = Math.min(Config.PICKAXE_TIERS.length, Math.max(1, Math.floor(Number(tier) || 1)));
    return Config.PICKAXE_TIERS[index - 1].Power;
  };

  Config.abilityById = function (id) {
    if (typeof id !== "string") return null;
    for (const ability of Config.ABILITIES) if (ability.Id === id) return ability;
    return null;
  };

  Config.abilityUnlocked = function (rebirths, id) {
    const count = Math.max(0, Math.floor(Number(rebirths) || 0));
    return count >= Config.ABILITY_MIN_REBIRTHS && Config.abilityById(id) !== null;
  };

  Config.abilityFor = function (data) {
    if (!data || typeof data !== "object") return null;
    const ability = Config.abilityById(data.SpecialAbility);
    if (ability && Config.abilityUnlocked(data.Rebirths, ability.Id)) return ability;
    return null;
  };

  Config.valueMultiplier = function (data) {
    if (!data || typeof data !== "object") data = {};
    const rebirths = Math.max(0, Math.floor(Number(data.Rebirths) || 0));
    const shop = data.RebirthShop && typeof data.RebirthShop === "object" ? data.RebirthShop : {};
    const valueLevel = Math.max(0, Math.floor(Number(shop.Value) || 0));
    const ability = Config.abilityFor(data);
    const abilityBonus = ability && Number(ability.ValueBonus) || 0;
    return 1 + Config.REBIRTH_VALUE_BONUS * rebirths + Config.SHOP_VALUE_PER_LEVEL * valueLevel + abilityBonus;
  };

  Config.rebirthRequirementMine = function (rebirths) {
    const count = Math.max(0, Math.floor(Number(rebirths) || 0));
    let best = null;
    for (const info of Config.MINE_AREAS) {
      if ((info.Required || 0) <= count) {
        if (!best || (info.RebirthMinTier || 1) > (best.RebirthMinTier || 1)) best = info;
      }
    }
    return best || Config.MINE_AREAS[0];
  };

  Config.rebirthMinTier = function (rebirths) {
    const info = Config.rebirthRequirementMine(rebirths);
    return info ? (info.RebirthMinTier || 1) : 1;
  };

  Config.rebirthMinPower = function (rebirths) {
    return Config.pickaxeTierPower(Config.rebirthMinTier(rebirths));
  };

  Config.rebirthPreview = function (data) {
    if (!data || typeof data !== "object") data = {};
    const rebirths = Math.max(0, Math.floor(Number(data.Rebirths) || 0));
    const power = Math.max(1, Math.floor(Number(data.PickaxePower) || 1));
    const shop = data.RebirthShop && typeof data.RebirthShop === "object" ? data.RebirthShop : {};
    const mine = Config.rebirthRequirementMine(rebirths);
    const minTier = mine ? (mine.RebirthMinTier || 1) : 1;
    const minPower = Config.pickaxeTierPower(minTier);
    const cost = Config.rebirthCost(rebirths);
    const coins = Math.max(0, Math.floor(Number(data.Coins) || 0));
    const nextPower = Config.rebirthStartingPower(rebirths + 1);
    const before = Config.valueMultiplier(data);
    const after = Config.valueMultiplier({ Rebirths: rebirths + 1, RebirthShop: shop, SpecialAbility: data.SpecialAbility });
    let oresCleared = 0;
    if (data.Ores && typeof data.Ores === "object") {
      for (const id of Object.keys(data.Ores)) oresCleared += Math.max(0, Math.floor(Number(data.Ores[id]) || 0));
    }
    const tierMet = power >= minPower;
    const costMet = coins >= cost;
    return {
      NextRebirths: rebirths + 1,
      CurrentTier: Config.pickaxeTierForPower(power),
      CurrentPower: power,
      RequiredMine: mine ? mine.Id : "Mine",
      RequiredTier: minTier,
      RequiredPower: minPower,
      TierMet: tierMet,
      Cost: cost,
      Coins: coins,
      CostMet: costMet,
      Ready: tierMet && costMet,
      CoinReward: Config.nextRebirthReward(rebirths, shop.RebirthGain),
      ValueBonusBefore: Math.floor((before - 1) * 100 + 0.5),
      ValueBonusAfter: Math.floor((after - 1) * 100 + 0.5),
      NextStartingPower: nextPower,
      NextStartingTier: Config.pickaxeTierForPower(nextPower),
      ResetBagCapacity: Config.defaultData().BagCapacity,
      OresCleared: oresCleared,
    };
  };

  Config.shopItemById = function (id) {
    for (const item of Config.REBIRTH_SHOP) if (item.Id === id) return item;
    return null;
  };

  Config.shopCost = function (item, level) {
    return item.BaseCost + item.CostStep * level;
  };

  // 다음 환생에서 받을 환생 코인: 새 회차(지금 횟수 + 1) + 환생 보상 혜택
  Config.nextRebirthReward = function (rebirths, gainLevel) {
    const count = Math.max(0, Math.floor(Number(rebirths) || 0));
    const level = Math.max(0, Math.floor(Number(gainLevel) || 0));
    return count + 1 + Config.SHOP_REBIRTH_BONUS_PER_LEVEL * level;
  };

  Config.normalizeLanguage = function (value) {
    return value === "en" ? "en" : Config.DEFAULT_LANGUAGE;
  };

  Config.textFor = function (entry, field, lang) {
    if (!entry || typeof entry !== "object") return undefined;
    if (Config.normalizeLanguage(lang) === "en") {
      const english = entry[field + "En"];
      if (english !== undefined) return english;
    }
    return entry[field];
  };

  Config.shopEffectText = function (id, level, lang) {
    const en = Config.normalizeLanguage(lang) === "en";
    switch (id) {
      case "Speed": return en ? "Walk speed +" + Config.SHOP_SPEED_PER_LEVEL * level : "걷는 속도 +" + Config.SHOP_SPEED_PER_LEVEL * level;
      case "Value": return en ? "Ore value +" + Math.floor(Config.SHOP_VALUE_PER_LEVEL * 100 * level + 0.5) + "%" : "광물 가치 +" + Math.floor(Config.SHOP_VALUE_PER_LEVEL * 100 * level + 0.5) + "%";
      case "Luck": return en ? "Extra ore chance " + Math.floor(Config.SHOP_LUCK_PER_LEVEL * 100 * level + 0.5) + "%" : "추가 광물 확률 " + Math.floor(Config.SHOP_LUCK_PER_LEVEL * 100 * level + 0.5) + "%";
      case "AutoSell": return en ? "Auto sells when the bag is full" : "가방이 가득 차면 자동 판매";
      case "AutoMine": return en ? "Auto-mines nearby ores every " + Config.autoMineInterval(level) + "s" : Config.autoMineInterval(level) + "초마다 주변 광물을 자동으로 캡니다";
      case "Reach": return en ? "Mining reach +" + Config.SHOP_REACH_PER_LEVEL * level : "채굴 거리 +" + Config.SHOP_REACH_PER_LEVEL * level;
      case "RebirthGain": return en ? "Rebirth coins +" + Config.SHOP_REBIRTH_BONUS_PER_LEVEL * level : "환생 코인 +" + Config.SHOP_REBIRTH_BONUS_PER_LEVEL * level + "개";
      case "MiningSpeed": return en ? "Mining interval " + Config.mineCooldown(level).toFixed(2) + "s" : "채굴 간격 " + Config.mineCooldown(level).toFixed(2) + "초";
      case "OfflineGain": return en ? "Offline reward +" + Math.floor(Config.SHOP_OFFLINE_PER_LEVEL * 100 * level + 0.5) + "%" : "오프라인 보상 +" + Math.floor(Config.SHOP_OFFLINE_PER_LEVEL * 100 * level + 0.5) + "%";
    }
    return "";
  };

  Config.mineCooldown = function (level) {
    level = Number(level);
    if (!Number.isFinite(level)) level = 0;
    level = Math.max(0, Math.floor(level));
    return Math.max(Config.MINE_COOLDOWN_MIN, Config.MINE_COOLDOWN - Config.SHOP_MINE_COOLDOWN_PER_LEVEL * level);
  };

  Config.luckChance = function (level) {
    return Config.SHOP_LUCK_PER_LEVEL * level;
  };

  Config.autoMineInterval = function (level) {
    level = Math.max(1, Math.floor(Number(level) || 1));
    return Math.max(1, Config.AUTO_MINE_BASE_INTERVAL - Config.AUTO_MINE_INTERVAL_STEP * (level - 1));
  };

  Config.offlineReward = function (elapsedSeconds, rebirths, shopLevel) {
    let seconds = Number(elapsedSeconds) || 0;
    if (!Number.isFinite(seconds)) seconds = 0;
    seconds = Math.min(Config.OFFLINE_MAX_SECONDS, Math.max(0, seconds));
    if (seconds < Config.OFFLINE_MIN_SECONDS) return { coins: 0, seconds: 0 };
    const reb = Math.max(0, Math.floor(Number(rebirths) || 0));
    const perMinute = Config.OFFLINE_BASE_PER_MINUTE + Config.OFFLINE_PER_REBIRTH * reb;
    const sl = Math.max(0, Math.floor(Number(shopLevel) || 0));
    const bonus = 1 + Config.SHOP_OFFLINE_PER_LEVEL * sl;
    // 환생할수록 광물 가치와 함께 오프라인 보상도 커진다.
    const rebirthScale = 1 + Config.REBIRTH_VALUE_BONUS * reb;
    const coins = Math.floor(Math.floor(seconds / 60) * perMinute * bonus * rebirthScale + 0.5);
    return { coins: Number.isFinite(coins) ? coins : 0, seconds };
  };

  Config.dailyReward = function (streak, rebirths) {
    const days = Math.min(Config.DAILY_STREAK_CAP, Math.max(1, Math.floor(Number(streak) || 1)));
    return Config.DAILY_REWARD + Config.DAILY_STREAK_BONUS * (days - 1) + Config.DAILY_REBIRTH_BONUS * Math.max(0, Math.floor(Number(rebirths) || 0));
  };

  Config.dailyWeekBonus = function (streak) {
    const days = Math.floor(Number(streak) || 0);
    if (days < Config.DAILY_STREAK_CAP || days % Config.DAILY_STREAK_CAP !== 0) return 0;
    return Config.DAILY_WEEK_BONUS;
  };

  Config.achievementProgress = function (d, achievement) {
    const stat = achievement.Stat;
    if (stat === "Mined" || stat === "Sold") return (d.Stats && d.Stats[stat]) || 0;
    if (stat === "Power") return d.PickaxePower || 0;
    if (stat === "BagCapacity") return d.BagCapacity || 0;
    if (stat === "Rebirths") return d.Rebirths || 0;
    if (stat === "ShopLevels") {
      let total = 0;
      for (const item of Config.REBIRTH_SHOP) total += Number(d.RebirthShop && d.RebirthShop[item.Id]) || 0;
      return total;
    }
    if (stat === "Discoveries") {
      let count = 0;
      for (const ore of Config.ORES) if (d.Discoveries && d.Discoveries[ore.Id]) count += 1;
      return count;
    }
    if (stat === "Treasures") {
      let count = 0;
      for (const areaId of Object.keys(Config.MINE_TREASURES)) if (d.FoundTreasures && d.FoundTreasures[areaId]) count += 1;
      return count;
    }
    return 0;
  };

  Config.minerRankIndex = function (mined) {
    let best = 1;
    const count = Math.max(0, Math.floor(Number(mined) || 0));
    for (let i = 0; i < Config.MINER_RANKS.length; i++) {
      if (count >= Config.MINER_RANKS[i].Mined) best = i + 1;
    }
    return best;
  };

  Config.dayNumber = function (timestamp) {
    return Math.floor((timestamp + Config.DAILY_DAY_OFFSET) / 86400);
  };

  Config.weekNumber = function (timestamp) {
    return Math.floor((Config.dayNumber(timestamp) - 4) / 7);
  };

  Config.coopBonus = function (others) {
    const count = Math.max(0, Math.floor(Number(others) || 0));
    return {
      Others: count,
      SpeedBonus: count >= Config.COOP_SPEED_MIN_OTHERS ? Config.COOP_SPEED_BONUS : 0,
      LuckBonus: count >= Config.COOP_LUCK_MIN_OTHERS ? Config.COOP_LUCK_BONUS : 0,
    };
  };

  Config.coopMineCooldown = function (level, others) {
    const bonus = Config.coopBonus(others);
    return Config.mineCooldown(level) * (1 - bonus.SpeedBonus);
  };

  Config.coopLuckChance = function (level, others) {
    const bonus = Config.coopBonus(others);
    return Math.min(1, Config.luckChance(level) + bonus.LuckBonus);
  };

  // 연속으로 캔 광물 수(charge)로 다음 보스 광물 출현까지 남은 광물 수를 구한다.
  Config.nextBossRemaining = function (charge) {
    const count = Math.max(0, Math.floor(Number(charge) || 0));
    return Math.max(0, Config.BOSS_ORE.SpawnEvery - count);
  };

  Config.pickaxeSkinById = function (skinId) {
    for (const skin of Config.PICKAXE_SKINS) if (skin.Id === skinId) return skin;
    return Config.PICKAXE_SKINS[0];
  };

  Config.normalizePickaxeSkin = function (skinId) {
    return Config.pickaxeSkinById(skinId).Id;
  };

  Config.nextPickaxeSkin = function (skinId) {
    const current = Config.normalizePickaxeSkin(skinId);
    const skins = Config.PICKAXE_SKINS;
    for (let i = 0; i < skins.length; i++) {
      if (skins[i].Id === current) return skins[(i + 1) % skins.length].Id;
    }
    return Config.DEFAULT_PICKAXE_SKIN;
  };

  root.DeepMineConfig = Config;
  if (typeof module !== "undefined" && module.exports) module.exports = Config;
})(typeof globalThis !== "undefined" ? globalThis : this);
