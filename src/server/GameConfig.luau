-- ServerScriptService -> GameConfig (ModuleScript)
-- 로컬 파일: src/server/GameConfig.luau
-- Frost Nights 의 모든 설정값을 모아 두는 곳

local GameConfig = {}

GameConfig.GameName = "Frost Nights"

-- 시간: 낮에 모으고, 밤에 버팀
GameConfig.Time = {
	DaySeconds = 600,          -- 낮 길이 (초)
	NightSeconds = 180,        -- 밤 길이 (초)
	RestartDelay = 10,         -- 전원이 기절한 뒤 새 판까지 (초)
}

-- 날씨와 바람 (온도 단위: 도, 바람 단위: m/s)
GameConfig.Weather = {
	NormalZoom = 64,           -- 평소에 카메라를 멀리 뺄 수 있는 최대 거리 (스터드. Roblox 기본값은 128). 눈보라 때는 날씨의 MaxZoom
	DayTemperature = -5,
	NightTemperature = -20,
	ColderPerNight = 5,        -- 하루가 지날 때마다 낮·밤 모두 이만큼 더 추워짐
	FireSafeWind = 8,          -- 이보다 센 바람이 가려지지 않은 불에 닿으면 점점 약해지다가 꺼짐
	LightWind = 4,             -- 화면의 바람 아이콘: 이 이하면 1개, FireSafeWind 이하면 2개, 넘으면 3개(불이 꺼질 수 있음)
	FireLossPerWind = 1 / 120, -- 위 값보다 1 셀 때마다 초당 약해지는 정도 (12 m/s 면 30초, 15 m/s 면 약 17초 만에 꺼짐)
	ShelterDistance = 40,      -- 바람이 불어오는 쪽으로 이 거리 안에 막아 주는 것이 있으면 가려진 불
	First = "Clear",           -- 판을 시작할 때의 날씨
	-- 테스트용: Studio 에서 화면 위의 날씨 표시를 누를 때마다 이 순서로 바뀜 (실제 게임에서는 작동하지 않음)
	TestOrder = { "Clear", "Cloudy", "Snow", "Windy", "Blizzard", "Whiteout", "Extreme" },
	-- Cold: 더 추워지는 온도 (음수면 따뜻해짐. 바람의 추위는 Clothing.ChillPerWind 로 따로 더함), Wind: 바람 세기 { 최소, 최대 }, Snow: 내리는 눈의 양 (0~1)
	-- Seconds: 이어지는 시간 { 최소, 최대 }, DayWeight·NightWeight: 낮과 밤에 나올 비중, MinNights: 이만큼 밤을 버틴 뒤부터 나옴
	-- IsStorm: 옷이 빨리 닳음, Speed: 이동 속도 배율, Fog: 안개 짙기 (0~1, 클수록 가까운 곳까지 뿌옇게), Cloud: 구름 (0~1)
	-- Sight: 캐릭터에서 이 거리까지만 보이는 아주 짙은 안개 (스터드, 생략하면 없음)
	-- WindSound: 바람 소리 크기 (0~1, 생략하면 소리 없음), MaxZoom: 카메라를 멀리 뺄 수 있는 거리 (스터드, 생략하면 제한 없음)
	Kinds = {
		Clear = { Id = "Clear", Name = "맑음", Icon = "☀️", Cold = -3, Wind = { 1, 3 }, Snow = 0, Seconds = { 45, 80 }, DayWeight = 40, NightWeight = 25, Speed = 1, Fog = 0.42, Cloud = 0.3 },
		Cloudy = { Id = "Cloudy", Name = "흐림", Icon = "☁️", Cold = 0, Wind = { 2, 6 }, Snow = 0.05, Seconds = { 45, 80 }, DayWeight = 30, NightWeight = 25, Speed = 1, Fog = 0.46, Cloud = 0.85 },
		Snow = { Id = "Snow", Name = "눈", Icon = "❄️", Cold = 1, Wind = { 3, 7 }, Snow = 0.25, Seconds = { 45, 80 }, DayWeight = 20, NightWeight = 20, Speed = 1, Fog = 0.52, Cloud = 0.9 },
		Windy = { Id = "Windy", Name = "강풍", Icon = "🍃", Cold = 0, Wind = { 10, 13 }, Snow = 0.15, Seconds = { 40, 65 }, DayWeight = 10, NightWeight = 12, MinNights = 1, Speed = 0.95, Fog = 0.47, Cloud = 0.6,
			Notice = "💨 강풍이 불기 시작했어요! 바람이 불어오는 쪽을 막지 않으면 불이 꺼져요." },
		Blizzard = { Id = "Blizzard", Name = "눈보라", Icon = "🌨️", Cold = 4, Wind = { 13, 17 }, Snow = 0.7, Seconds = { 40, 65 }, DayWeight = 6, NightWeight = 18, MinNights = 1, IsStorm = true, Speed = 0.8, Fog = 0.68, Cloud = 1, WindSound = 0.45, MaxZoom = 45,
			Notice = "🌨️ 눈보라가 몰려옵니다! 바람이 불어오는 쪽을 막아 불을 지키세요!" },
		Whiteout = { Id = "Whiteout", Name = "완전 눈보라", Icon = "🌪️", Cold = 8, Wind = { 19, 23 }, Snow = 1, Seconds = { 30, 45 }, DayWeight = 2, NightWeight = 7, MinNights = 2, IsStorm = true, Speed = 0.65, Fog = 0.85, Cloud = 1, WindSound = 0.7, MaxZoom = 25,
			Notice = "🌪️ 완전 눈보라! 앞이 잘 보이지 않아요. 당장 불 곁이나 집으로 피하세요!" },
		-- 가장 센 눈보라. Sight 가 있으면 캐릭터에서 그 거리(스터드)까지만 보임
		Extreme = { Id = "Extreme", Name = "극한 눈보라", Icon = "🌫️", Cold = 11, Wind = { 24, 28 }, Snow = 1, Seconds = { 30, 45 }, DayWeight = 1, NightWeight = 5, MinNights = 3, IsStorm = true, Speed = 0.55, Fog = 0.85, Cloud = 1, Sight = 14, WindSound = 1, MaxZoom = 11,
			Notice = "🌫️ 극한 눈보라! 바로 앞도 보이지 않아요. 움직이지 말고 동료와 붙어 있거나 가까운 곳으로 피하세요!" },
	},
}

-- 체온과 허기 (0 ~ 100)
GameConfig.Survival = {
	Max = 100,
	-- 체감온도(기온 + 집의 온기 - 바람)를 옷의 방한 온도와 비교
	WarmthLossPerDegree = 0.04, -- 체감온도가 방한 온도보다 1도 낮을 때마다 초당 줄어드는 체온
	WarmthGainPerDegree = 0.04, -- 반대로 1도 높을 때마다 초당 오르는 체온
	WarmthGainMax = 2,         -- 옷만으로 오르는 체온은 초당 최대 이만큼 (불 곁이 더 빠르게)
	ShelterLossScale = 0.5,    -- 동굴 안에서는 체온이 이만큼만 줄어듦
	HeatGain = 6,              -- 모닥불 열기 안에서 초당 오르는 체온
	BodyHeatRange = 8,         -- 이 거리 안의 동료끼리 체온을 나눔 (스터드)
	BodyHeatPerFriend = 0.2,   -- 동료 1명마다 체온 손실 -20%
	BodyHeatMax = 0.6,         -- 최대 -60%
	HungerLoss = 0.125,        -- 초당 줄어드는 허기
	StarvingScale = 2,         -- 허기가 0이면 체온이 이만큼 빨리 줄어듦
	WalkSpeed = 16,
}

-- HP (0 ~ 100). 춥거나 배고프면 줄고, 0이 되면 기절함 (동료가 심폐소생술로 살릴 수 있음)
GameConfig.Health = {
	Max = 100,
	ColdBelow = 30,            -- 체온이 이 값 이하면 HP 감소
	HungryBelow = 10,          -- 허기가 이 값 이하면 HP 감소
	ColdLoss = 1,              -- 추울 때 초당 감소
	HungryLoss = 1,            -- 배고플 때 초당 감소 (둘 다면 합쳐서 감소)
	Recover = 0.5,             -- 둘 다 괜찮을 때 초당 회복 (0이면 회복 안 함)
}

-- 피로도 (0 ~ 100). 걷고 일할수록 쌓이고, 침대나 불 앞에서 쉬면 줄어듦
GameConfig.Fatigue = {
	Max = 100,
	MovePerSecond = 0.12,      -- 걷는 동안 초당 쌓이는 양 (계속 걸으면 약 14분에 가득 참)
	HaulScale = 1.5,           -- 가구를 들거나 썰매를 끌며 걸을 때의 배율
	WorkPerSecond = 0.2,       -- 짓거나 만드는 동안 초당 쌓이는 양
	Swing = 0.3,               -- 도구를 한 번 휘두를 때
	Gather = 0.2,              -- 자원을 하나 주울 때
	BedRecover = 2,            -- 침대에서 쉴 때 초당 줄어드는 양
	FireScale = 0.5,           -- 불 앞에서 쉴 때는 침대의 이만큼
	ChairScale = 0.25,         -- 의자에 앉아 쉴 때는 침대의 이만큼
	SlowFrom = 80,             -- 피로도가 이 값을 넘으면 점점 느려짐
	SlowestScale = 0.6,        -- 피로도가 가득 찼을 때의 이동 속도 배율
}

-- 부상: 동물에게 공격당할 때마다 종류별로 확률을 따로 굴림. 방어력이 높으면 덜 다침. 치료 도구는 ItemCatalog 의 Cures
GameConfig.Injuries = {
	Chance = {                 -- 한 번 맞을 때의 확률 (0.3 = 30%)
		Wolf = { Fracture = 0.05, Bleeding = 0.25, Infection = 0.12 },
		Bear = { Fracture = 0.4, Bleeding = 0.4, Infection = 0.2 },
	},
	BleedingLoss = 0.5,        -- 출혈: 초당 줄어드는 HP
	FractureSpeed = 0.55,      -- 골절: 이동 속도 배율
	InfectionSeconds = 60,     -- 감염을 치료하지 않으면 심각한 상처가 되기까지 (초. 게임 속 한 시간으로 침. 실제 한 시간은 3600)
	SevereLoss = 1.5,          -- 심각한 상처: 초당 줄어드는 HP
}

-- 기생충: 날고기를 먹으면 확률로 감염. 항생제나 항생버섯으로 치료할 때까지 이어짐
GameConfig.Parasite = {
	Chance = 0.35,             -- 한 번 먹을 때의 확률
	HungerScale = 2,           -- 감염된 동안 허기가 이만큼 빨리 줄어듦
}

-- 굽기: 타고 있는 모닥불이나 난로 옆에서 날고기를 익힘
GameConfig.Cooking = { Seconds = 4 } -- 한 칸에 든 것을 한꺼번에 굽는 데 걸리는 시간 (초)

-- 모닥불(코드 이름은 Boiler): 모두가 함께 지키는 열원
GameConfig.Boiler = {
	StartFuel = 60,
	MaxFuel = 100,
	DayBurn = 0.175,           -- 초당 연료 소모 (낮)
	NightBurn = 0.35,          -- 초당 연료 소모 (밤)
	BurnPerExtraPlayer = 0.1,  -- 2명째부터 1명마다 소모 +10%
	MinRadius = 14,            -- 연료가 거의 없을 때 열기 범위
	MaxRadius = 40,            -- 연료가 가득할 때 열기 범위
	FuelPerWood = 12,
}

-- 설원에서 모으는 자원 (매일 아침 새로 생김)
GameConfig.Resources = {
	WoodBase = 14, WoodPerPlayer = 4,
	FoodBase = 6, FoodPerPlayer = 2,
	MinDistance = 55,          -- 비행기에서 떨어진 거리
	MaxDistance = 190,
	ForestMaxDistance = 450,   -- 베리와 버섯이 나는 가까운 숲: 가운데가 비행기에서 이 거리 안에 있는 숲들 (골짜기 숲에는 거리와 상관없이 남)
}

-- 바닥에 놓인 것을 줍는 시간 (E 를 꾹 누르는 초) = Seconds + 무게 x SecondsPerWeight. 무게(kg)는 ItemCatalog 와 GearCatalog 의 Weight
-- 나뭇가지(1kg) 0.75초, 땔감(3kg) 1.25초, 돌(4kg) 1.5초
GameConfig.Pickup = {
	Seconds = 0.5,
	SecondsPerWeight = 0.25,
	MaxSeconds = 3,            -- 버린 묶음은 개수만큼 무거워지지만 이보다 오래 걸리지는 않음
	DefaultWeight = 1,         -- 무게가 없는 것 (베리 덤불)
}

-- 설원과 보관함에서 식량이 나올 때 어떤 음식인지의 비중. 채워지는 허기는 ItemCatalog 의 Hunger
GameConfig.FoodWeights = { Snack = 20, Cracker = 20, EnergyBar = 18, Soda = 16, Cheese = 13, CannedFood = 13 }

-- 베리 덤불: 나무숲에서만 매일 아침 새로 생김. 찾을 확률은 자연지식 스킬
-- Base 와 PerPlayer 는 가까운 숲 전체의 수, PerValley 는 골짜기 숲 한 곳마다 따로 나는 수
GameConfig.Berries = { Base = 8, PerPlayer = 3, PerValley = 2, Amount = { 1, 3 } }

-- 소독이끼: 감염을 치료. 동굴 안에서만 매일 아침 새로 생김 (동굴마다 고르게)
GameConfig.Moss = { Base = 9, PerPlayer = 2 } -- 동굴이 9개라서 Base 가 9면 동굴마다 적어도 하나
-- 항생버섯: 기생충을 치료. 나무숲에서만 매일 아침 새로 생김. 따서 얻을 확률은 자연지식 스킬
GameConfig.Mushroom = { Base = 6, PerPlayer = 2, PerValley = 1 } -- 뜻은 Berries 와 같음

-- 나뭇가지: 부목, 화살, 활의 재료. 새 판을 시작할 때 나무마다 Chance 확률로 아래에 하나 놓임
-- 주워 간 나무 아래에는 센 바람(강풍, 눈보라)이 지나간 뒤 다시 하나 떨어짐
GameConfig.Branches = { Chance = 0.5 }

-- 돌: 매일 아침 설원에 놓이는 수. 돌벽과 벽난로의 재료
GameConfig.Stones = { Base = 20, PerPlayer = 6 }

-- 동물. 행동은 AnimalService, 모양은 ReplicatedStorage 의 AnimalShapes
GameConfig.Animals = {
	Count = 22,                -- 함께 돌아다니는 수. 매일 아침 모자란 만큼 다시 생김
	PlaneRadius = 60,          -- 비행기에서 이 거리 안으로는 오지 못함 (안전한 곳)
	WanderRadius = 220,        -- 비행기에서 이 거리 안으로는 배회하지 않음. NearPlane 인 동물(토끼)은 예외 (쫓거나 도망칠 때는 들어올 수 있음)
	MinDistance = 100,         -- 생기는 곳의 비행기에서 떨어진 거리
	MaxDistance = 450,
	WarnSeconds = 10,          -- 늑대와 곰이 위협하다가 공격하기까지 (초)
	TrackSpacing = 7,          -- 발자국 간격 (스터드)
	TrackCount = 12,           -- 한 마리가 남기는 발자국 수 (오래된 것부터 지워짐)
	CarcassSeconds = 180,      -- 잡은 뒤 루팅할 수 있는 시간
	CarcassSlots = 8,
	MeleeRange = 8,            -- 손에 든 도구로 때릴 수 있는 거리
	WearPerHit = 1,            -- 쏘거나 때릴 때 닳는 내구도
	Hunt = {                   -- 늑대와 곰이 초식동물을 사냥
		Range = 70,            -- 이 거리 안의 초식동물을 노림
		ChaseSeconds = 14,     -- 이 시간 안에 못 잡으면 포기 (Kinds 에 ChaseSeconds 가 있으면 그 값을 씀)
		EatSeconds = 20,       -- 먹는 시간. 다 먹으면 사체가 사라짐
		HungryAfter = { 90, 180 }, -- 먹은 뒤 다시 사냥하기까지 (초)
		RetryAfter = 30,       -- 놓친 뒤 다시 사냥하기까지 (초)
	},
	-- HuntSpeed, HuntDamage: 초식동물을 쫓는 속도와 한 번에 주는 피해
	-- Weight: 생길 비중, Range: 도망형은 사람과 육식동물을 알아채고 달아나는 거리 (돌아다니기만 하는 육식동물은 절반) / 늑대와 곰은 위협하는 거리, Loot: { 최소, 최대 }
	-- MinDistance, MaxDistance: 이 동물이 생기는 거리 (시작 지점인 비행기에서. 생략하면 위의 값)
	-- Damage 가 있으면 사람을 공격함. Reach: 닿는 거리, AttackCooldown: 공격 간격 (초)
	Kinds = {
		Pheasant = { Name = "꿩", Weight = 24, MinDistance = 220, HP = 12, WalkSpeed = 4, RunSpeed = 17, Range = 84, TrackSize = 0.6, Loot = { Meat = { 1, 1 }, Feather = { 2, 4 } } },
		Rabbit = { Name = "토끼", NearPlane = true, Weight = 26, HP = 20, WalkSpeed = 5, RunSpeed = 14, Range = 66, TrackSize = 0.9, Loot = { Meat = { 1, 1 }, Hide = { 1, 1 } } },
		Deer = { Name = "사슴", Weight = 20, MinDistance = 220, HP = 70, WalkSpeed = 5, RunSpeed = 20, Range = 120, TrackSize = 1.4, Loot = { Meat = { 2, 4 }, Hide = { 1, 2 } } },
		Reindeer = { Name = "순록", Weight = 14, MinDistance = 220, HP = 100, WalkSpeed = 5, RunSpeed = 19, Range = 105, TrackSize = 1.6, Loot = { Meat = { 3, 5 }, Hide = { 2, 3 } } },
		Wolf = {
			Name = "늑대", Weight = 9, HP = 60, WalkSpeed = 6, RunSpeed = 18, Range = 40, TrackSize = 1.2, Loot = { Meat = { 1, 2 }, Hide = { 1, 2 } },
			MinDistance = 300, MaxDistance = 600, Pack = { 2, 3 }, CallRange = 130, WarnDistance = 18, HuntSpeed = 25, HuntDamage = 20, ChaseSeconds = 30, Damage = 10, Reach = 5, AttackCooldown = 1.5,
		},
		Bear = {
			Name = "곰", Weight = 7, HP = 220, WalkSpeed = 4, RunSpeed = 27, Range = 35, TrackSize = 2, Loot = { Meat = { 4, 6 }, Hide = { 3, 4 } },
			MinDistance = 300, MaxDistance = 600, WarnDistance = 22, HuntSpeed = 27, HuntDamage = 70, ChaseSeconds = 30, Damage = 35, Reach = 6, AttackCooldown = 1,
			Charge = { Overrun = 14, Rest = 2.5 }, -- 돌진할 때 사람을 지나쳐 가는 거리, 돌진 뒤 쉬는 시간 (초)
		},
	},
}

-- 제작, 재봉, 수선에 걸리는 시간 (초)
GameConfig.Crafting = {
	Seconds = 2.5,             -- 기본 시간
	SecondsPerLevel = 0.5,     -- 필요한 레벨 1마다 더 걸리는 시간 (1레벨 3초, 5레벨 5초)
	RepairSeconds = 3,         -- 옷 수선
	FailAt = { 0.35, 0.85 },   -- 실패할 때 멈추는 자리 { 가장 빨리, 가장 늦게 } (0.5 = 절반쯤)
}

-- 플레이어가 짓는 집 (부품 목록, 재료, 짓는 시간은 ReplicatedStorage 의 BuildCatalog)
GameConfig.Building = {
	StoneWarmth = 10,          -- 사방이 모두 돌벽(돌벽 문과 창문 포함)인 방의 온도 상승
	WoodWarmth = 5,            -- 사방이 막혔지만 나무벽이 섞인 방의 온도 상승
	HammerWear = 1,            -- 부품 하나를 짓거나 철거할 때 닳는 망치 내구도
	RefundRatio = 0.5,         -- 철거하면 돌려받는 재료의 비율 (내림)
	MaxPieces = 600,           -- 서버 전체에 지을 수 있는 부품 수
	SecondsPerWood = 40,       -- 벽난로: 땔감 하나로 타는 시간 (초)
	MaxSeconds = 240,          -- 벽난로에 채울 수 있는 최대 시간 (초)
	FireRadius = 10,           -- 사방이 막히지 않은 곳에서 벽난로의 열기가 닿는 거리. 막힌 방에서는 방 전체가 따뜻함
}

-- 스킬로 만드는 것 (레벨별 효과는 ReplicatedStorage 의 SkillCatalog)
GameConfig.Camp = {
	Fire = { Wood = 2, Seconds = 120, SecondsPerWood = 60, MaxSeconds = 240, Radius = 11, HeatGain = 4, Cooldown = 3 }, -- 작은 모닥불. 실패하면 땔감을 하나만 잃음
	Track = { Range = 60, Seconds = 15, Cooldown = 8 },     -- 이 거리 안에 발자국이 있어야 추적할 수 있음
}

-- 플레이어 가방 (한 칸에 겹치는 개수는 ReplicatedStorage 의 ItemCatalog 에 있음)
GameConfig.Inventory = {
	Slots = 20,                -- 5 x 4 칸
	UseDistance = 12,          -- 가방에서 땔감이나 성냥을 사용할 때 불이 이 안에 있어야 함
	Start = { Match = 1, Bullet = 20 }, -- 판을 시작할 때 들어 있는 아이템 (성냥 1갑은 8회 사용)
	StartBundles = { { "Wood", 200 }, { "Stone", 200 }, { "Branch", 20 }, { "Cloth", 20 } }, -- 시작할 때 주는 건축·제작 재료. 한 칸 최대 개수를 넘어도 한 칸에 모두 담음
}

-- 옷의 효과 (옷마다의 능력치는 ReplicatedStorage 의 ClothingCatalog 에 있음)
GameConfig.Clothing = {
	StartTier = 1,             -- 판을 시작할 때 모든 옷 칸에 입고 있는 옷의 등급 (1~5, 0이면 맨몸). 칸마다 3종 중 무작위
	DegreesPerWarmth = 0.2,    -- 방한 1마다 버틸 수 있는 온도 (방한 50 이면 영하 10도까지 체온이 줄지 않음)
	WindPerWindproof = 0.1,    -- 방풍 1마다 막는 바람 세기 (방풍 50 이면 5 m/s 까지 막음)
	ChillPerWind = 0.6,        -- 막지 못한 바람 1 m/s 마다 내려가는 체감온도 (도)
	WindproofFull = 300,       -- 방풍이 이만큼이면 눈보라 속에서 느려지는 것을 100% 막음
	WindproofMax = 0.9,        -- 하지만 최대 이 비율까지만 막음
	DefenseFull = 300,         -- 방어력이 이만큼이면 동물에게 받는 피해를 100% 막음
	DefenseMax = 0.6,          -- 하지만 최대 이 비율까지만 막음
	WearPerSecond = 0.05,      -- 밖에 있을 때 초당 닳는 내구도 (집과 동굴 안에서는 닳지 않음)
	BlizzardWearScale = 2,     -- 눈보라 때는 이만큼 빨리 닳음
	TierWeights = { 50, 28, 14, 6, 2 }, -- 보관함에서 1~5등급이 나올 비중
}

-- 조준: 총이나 활을 들고 왼쪽 버튼을 길게 누르면 조준하고, 그동안 오른쪽 클릭으로 쏨 (쏴도 조준은 유지)
GameConfig.Aiming = {
	Seconds = 0.8,             -- 완전히 조준하기까지 걸리는 시간 (초). 그 전에 쏘면 효과도 그만큼만
	MissReduction = 0.6,       -- 완전히 조준하면 빗나갈 확률이 이만큼 줄어듦 (0.6 = 60%)
	WalkScale = 0.5,           -- 조준하는 동안 이동 속도 배율
}

-- 손에 드는 장비 (공격력 등 능력치는 ReplicatedStorage 의 GearCatalog 에 있음)
GameConfig.Gear = {
	Start = { Gear1 = "Axe", Gear2 = "Rifle", Gear3 = "Hammer" }, -- 판을 시작할 때 장착하고 있는 장비 (장착 칸 = 아이템 Id)
	StartHeld = "Gear1",       -- 시작할 때 손에 들고 있는 칸 ("" 이면 빈손)
	Weights = { Torch = 30, Knife = 22, Hammer = 18, Axe = 16, Pistol = 9, Rifle = 5, FineRifle = 2 }, -- 보관함에서 장비가 나올 때 어떤 것인지의 비중
}

-- 나무 베기: 도끼를 손에 들고 나무 앞에서 클릭
GameConfig.Chopping = {
	Range = 7,                 -- 이 거리 안의 나무만 벨 수 있음 (스터드)
	Cooldown = 0.6,            -- 도끼질 간격 (초)
	HitsPerTree = 5,           -- 나무 한 그루를 쓰러뜨리는 횟수
	WoodPerTree = 3,           -- 한 그루에서 얻는 땔감
	BranchesPerTree = { 2, 3 }, -- 한 그루에서 함께 떨어지는 나뭇가지 { 최소, 최대 }
	WearPerHit = 1,            -- 나무를 한 번 칠 때 닳는 도끼 내구도
}

-- 손에 드는 장비는 맞히거나 쏠 때마다 닳고, 내구도가 0이 되면 부서져 없어짐. 이 비율 이하로 남으면 한 번 알려 줌
GameConfig.GearLowRatio = 0.1

-- 기절과 심폐소생술. HP가 0이 되면 기절
GameConfig.Knockout = {
	Seconds = 60,              -- 이 시간 안에 심폐소생술을 해야 살아남 (초. 게임 속 한 시간으로 침. 실제 한 시간은 3600)
	CprSeconds = 5,            -- 심폐소생술에 걸리는 시간. E 를 꾹 누름 (초)
	CprRange = 8,              -- 심폐소생술을 할 수 있는 거리 (스터드)
	Health = 20,               -- 깨어난 뒤 HP
	MinWarmth = 40,            -- 깨어난 뒤 최소 체온 (Health.ColdBelow 보다 커야 바로 HP가 줄지 않음)
	MinHunger = 20,            -- 깨어난 뒤 최소 허기 (Health.HungryBelow 보다 커야 함)
}

GameConfig.World = {
	Size = 4600,               -- 지형을 만드는 한 변 길이. 섬과 그 둘레의 바다가 들어감
	Center = { X = 116, Z = -1900 }, -- 섬의 가운데. 비행기는 항상 (0, 0)이고, 여기서는 남쪽(+Z) 해변 근처·등대 옆에 있게 됨 (4 의 배수로)
	Coast = {                  -- 섬의 해안선
		Distance = 2080,       -- 섬 가운데에서 해안까지의 대략적인 거리 
		Bay = 210,             -- 만과 곶이 들쭉날쭉한 정도 (키우면 Size 밖으로 나가 잘릴 수 있음)
		Shore = 90,            -- 해안에서 이만큼 안쪽부터 땅이 바다 높이로 낮아짐
	},
	TreelessShore = 250,       -- 해안에서 이만큼 안쪽까지는 숲도 나무도 없음
	SeaWidth = 1024,           -- Size 바깥으로 더 펼쳐지는 바다의 너비 (1024 의 배수가 알맞음)
	Forests = {                -- 나무는 숲을 이루고, 숲 자리는 서버를 켤 때마다 달라짐
		Count = 26,
		Near = 3,              -- 이 가운데 비행기 근처(NearDistance 안)에 생기는 숲의 수. 나머지는 섬 전체에 고르게
		NearDistance = 450,
		Trees = { 18, 34 },    -- 숲 하나의 나무 수 { 최소, 최대 }
		Radius = { 35, 65 },   -- 숲의 반지름
		Spacing = 7,           -- 나무 사이의 최소 거리
		MinDistance = 180,     -- 가장 가까운 숲의 가운데가 비행기에서 떨어진 거리
		Valley = 16,           -- 높은 언덕(Landscape.TallHills) 사이의 골짜기에 더 생기는 숲의 수 (Count 와 별도)
		ValleyDepth = 14,      -- 둘레의 언덕보다 평균 이만큼 낮은 곳을 골짜기로 봄
		ValleySpacing = 280,   -- 골짜기 숲끼리의 최소 거리
		Middle = 16,           -- 해변과 분지 사이의 중간지대에 더 생기는 숲의 수
		MiddleRange = { 900, 1550 }, -- 중간지대: 섬 가운데에서 떨어진 거리
		MiddleSpacing = 200,   -- 중간지대 숲이 다른 중간지대 숲, 골짜기 숲과 떨어지는 최소 거리
	},
	-- 임시: 캐릭터가 시작하는 자리 (섬 가운데 분지, 호수와 온천 사이). 비행기 옆에서 시작하게 되돌리려면 이 줄을 지우거나 nil 로
	TemporarySpawn = { X = -60, Z = -1650 },
	LoneTrees = 35,            -- 숲 밖에 1~2그루씩 따로 서 있는 자리 수
}

-- 지형: 산·언덕·강·호수·분지·동굴 (비행기가 (0, 0). 단위: 스터드)
GameConfig.Landscape = {
	PlaneFlat = { 90, 330 },   -- 비행기에서 첫째 거리까지는 평평하고, 둘째 거리까지 서서히 섬의 비탈과 이어짐
	FlatRadius = 210,          -- 이 안에는 산·언덕이 없고 완만한 굴곡만 있음
	Drift = { Large = 6, Small = 1.6 }, -- 눈밭 굴곡의 세기 (합이 8보다 작아야 안전 바닥이 드러나지 않음)
	TreeLine = 45,             -- 산이 비탈 위로 이보다 높이 솟은 곳에는 나무가 없음
	Slope = {                  -- 섬의 바탕 모양: 해안부터 완만하게 올라가 가운데가 높고, 그 안에 분지가 있음 (섬 가운데에서 잰 거리)
		OuterRadius = 2020,    -- 여기서부터 안쪽으로 오르막이 시작됨 (해안 바로 안쪽)
		RimRadius = 700,       -- 가장 높은 곳 (분지의 테두리)
		Height = 220,          -- 테두리의 높이 (300 까지 권장)
		BasinRadius = 330,     -- 분지의 평평한 바닥
		BasinDepth = 45,       -- 분지 바닥이 테두리보다 낮은 정도
	},
	Mountains = {              -- 비탈 위의 낮고 둥근 산. 산마다 해안 쪽(내리막 쪽) 기슭에 동굴이 하나씩 생김 (Height 는 땅에서 잰 높이. 50 보다 낮으면 동굴 천장이 뚫릴 수 있음)
		{ X = -600, Z = -1180, Radius = 330, Height = 60 },
		{ X = -950, Z = -2230, Radius = 380, Height = 65 },
		{ X = 180, Z = -2920, Radius = 380, Height = 65 },
		{ X = -1310, Z = -1620, Radius = 340, Height = 60 },
		{ X = 1460, Z = -2000, Radius = 400, Height = 70 },
		{ X = -1330, Z = -3020, Radius = 370, Height = 65 },
		{ X = 1420, Z = -740, Radius = 350, Height = 60 },
		{ X = -1100, Z = -740, Radius = 320, Height = 60 },
		{ X = 1480, Z = -3280, Radius = 410, Height = 70 },
	},
	Hills = { Height = 22, Spacing = 260 }, -- 언덕의 대략적인 높이와 간격
	TallHills = {              -- 해변과 분지 사이의 높은 언덕들. 사이사이가 골짜기가 되고, 골짜기에는 숲이 생김(World.Forests.Valley)
		Height = 70,           -- 땅에서 솟은 높이 (100 까지 권장)
		Spacing = 210,         -- 언덕 사이의 대략적인 간격. 작을수록 언덕이 많고 좁아짐
		Shore = { 250, 480 },  -- 해안에서 안쪽으로 첫째 거리부터 솟기 시작해 둘째 거리에서 다 높아짐
		Center = { 720, 950 }, -- 섬 가운데에서 첫째 거리까지는 없고(분지), 둘째 거리부터 다 높아짐
		Plane = { 450, 750 },  -- 비행기에서 떨어진 거리도 같은 방식
	},
	Lake = { X = 116, Z = -1900, Radius = 170 }, -- 분지 한가운데의 얼어붙은 호수
	River = { X = 740, Bend = 110, BendLength = 300, Width = 52, TurnLength = 900 }, -- 호수에서 흘러나와 분지 테두리를 깎고 남쪽(+Z) 바다로 내려감. TurnLength: 호수에서 X 자리까지 옮겨 가는 거리
	-- 두 번째 강: 분지 테두리 안에서 첫째 강과 갈라져(From) 비행기 동쪽 X 자리로 옮겨 온(To) 뒤 남쪽 바다로 내려감
	Branch = { X = 190, Bend = 25, BendLength = 180, Width = 36, From = -1580, To = -900 },
	-- 강이 한꺼번에 뚝 떨어지는 곳. River: 1 = 첫째 강, 2 = 두 번째 강. Dam 은 수력 발전소, Fall 은 얼어붙은 폭포 (RiverBuilder 가 만듦)
	-- 같은 강에서는 300 스터드 넘게 떨어뜨리기
	RiverSteps = {
		{ Kind = "Dam", River = 1, Z = -810, Drop = 16 },
		{ Kind = "Fall", River = 1, Z = -1130, Drop = 22 },
		{ Kind = "Fall", River = 2, Z = -560, Drop = 24 },
	},
	Bridges = {                -- 강을 건너는 나무다리
		{ River = 2, Z = -20 }, -- 비행기와 동쪽 외딴집 사이
		{ River = 1, Z = -150 }, -- 외딴집과 그 동쪽 마을 사이
		{ River = 2, Z = -780 },
	},
	Cave = { TunnelRadius = 11, RoomRadius = 26 },
}

-- 온천: 분지 서쪽의 따뜻한 웅덩이들. 불이 없어도 체온이 오르지만, 오래 머물면 옷이 젖고 어지러워짐 (SpringService)
GameConfig.Springs = {
	X = -265, Z = -1900,       -- 온천 지대의 가운데
	Radius = 75,               -- 평평하고 눈이 녹은 땅의 반지름
	Pools = {                  -- 웅덩이마다 온천 가운데에서 떨어진 자리와 반지름
		{ X = 0, Z = 4, Radius = 20 },
		{ X = 42, Z = -28, Radius = 13 },
		{ X = -36, Z = -34, Radius = 12 },
	},
	Depth = 3.2,               -- 웅덩이의 깊이 (허리까지 잠기고, 걸어서 드나들 수 있음)
	WaterDrop = 0.8,           -- 물 높이가 둘레의 땅보다 낮은 정도
	Reach = 6,                 -- 물가에서 이 거리까지 온기가 닿음 (스터드)
	HeatGain = 5,              -- 초당 오르는 체온 (모닥불은 Survival.HeatGain)
	SoakSeconds = 120,         -- 마른 옷이 다 젖기까지 머무는 시간 (초)
	DampWarmthLoss = 0.5,      -- 다 젖었을 때 줄어드는 옷의 방한 (0.5 = 절반)
	DrySeconds = 180,          -- 다 젖은 옷이 온천 밖에서 마르는 시간 (초)
	FireDryScale = 3,          -- 모닥불·난로 곁에서는 이만큼 빨리 마름
	DizzyFrom = 50,            -- 젖은 정도가 이 값을 넘도록 머물면 어지러워짐 (SoakSeconds 가 120 이면 60초)
	DizzyHungerScale = 3,      -- 어지러운 동안 허기가 줄어드는 배율
}

-- 마을: 부서진 집(Houses 채)이 가운데를 바라보며 둥글게 모여 있음. 한 채뿐이면 외딴집
-- 자리를 바꿀 때는 두 강·동굴 입구와 100 스터드 넘게 떨어뜨리기
GameConfig.Villages = {
	-- 해안에서 170 스터드쯤 안쪽. 섬을 빙 둘러 흩어져 있음
	{ X = 450, Z = 0, Houses = 1 },
	{ X = -670, Z = 50, Houses = 3 },
	{ X = 1300, Z = -150, Houses = 3 },
	{ X = -1910, Z = -1760, Houses = 2 },
	{ X = 2170, Z = -2810, Houses = 2 },
	{ X = 180, Z = -3810, Houses = 2 },
	-- 해변과 분지 사이의 중간지대. 높은 언덕 사이의 낮고 넓은 자리
	{ X = -430, Z = -580, Houses = 3 },
	{ X = 920, Z = -790, Houses = 2 },
	{ X = 1040, Z = -1450, Houses = 3 },
	{ X = 1190, Z = -2680, Houses = 2 },
	{ X = 720, Z = -3220, Houses = 3 },
	{ X = -380, Z = -3330, Houses = 2 },
}

-- 분지 테두리의 높은 곳에 선 전파 송신탑과 관제건물 (CoastBuilder 가 만듦)
GameConfig.Tower = {
	X = 796, Z = -1900,
	Raise = 35,                -- 둘레의 땅보다 더 높인 정도
	Flat = 60,                 -- 평평한 꼭대기의 반지름
	Slope = 170,               -- 이 거리까지 비탈로 내려감
	Height = 120,              -- 송신탑의 높이
}

-- 부서진 집: 걸어서 바로 들어감. 난로와 떼어 낼 수 있는 창문·가구가 있음
GameConfig.Houses = {
	Scale = 1.3,               -- 집 크기 배율 (1 = 가로 18, 벽 높이 9, 세로 16 스터드). 가구와 창문 크기는 그대로. 1.5 까지 권장
	WarmthBonus = 5,           -- 불을 안 피워도 안쪽은 바깥보다 이만큼 따뜻함 (도)
	StoveHeatGain = 3,         -- 불 켜진 난로가 초당 올려 주는 체온 (모닥불은 Survival.HeatGain)
	StoveSecondsPerWood = 30,  -- 땔감 하나로 타는 시간 (초). 처음에는 모두 꺼져 있음
	StoveMaxSeconds = 120,     -- 난로에 채울 수 있는 최대 시간 (초)
}

-- 해변의 부서진 시설과 그 주위의 주거용 컨테이너 (등대를 뺀 자리마다 3채)
GameConfig.Coast = {
	HomeWarmth = 7,            -- 불을 안 피워도 컨테이너 안은 바깥보다 이만큼 따뜻함 (도)
	OfficeWarmth = 5,          -- 등대 밑 사무실 안은 바깥보다 이만큼 따뜻함 (부서진 집과 같음)
	Radius = 66,               -- 평평하게 고르는 땅의 반지름
	Inland = 85,               -- 시설 가운데가 해안선에서 안쪽으로 들어온 거리
	BonusAmount = { 2, 4 },    -- 공장 보관함에 더 들어가는 아이템 수 (통조림 공장은 통조림, 고래공장은 고철)
	Sites = {                  -- Angle: 섬 가운데에서 본 방향 (도, 0 = +X, 90 = +Z). 산과 강을 피해 고른 자리
		{ Kind = "Cannery", Angle = 18 },
		{ Kind = "Lighthouse", Angle = 99, Height = 26 }, -- Height: 땅을 이만큼 높여 언덕 위에 세움. 바다 쪽은 바위 절벽이 됨
		{ Kind = "Homes", Angle = 124 }, -- 등대지기 집과 컨테이너만 모여 있는 자리
		{ Kind = "Whale", Angle = 243 },
	},
}

-- 집에서 떼어 옮기는 창문과 가구
GameConfig.Props = {
	Hits = 2,                  -- 창문을 떼어 내는 데 필요한 망치질 횟수
	HitSeconds = 0.7,          -- 망치질 한 번에 걸리는 시간 (초)
	HoldSeconds = 0.3,         -- G 를 누르고 있어야 하는 시간 (초)
}

-- 제작으로 만드는 썰매 (칸 수는 Containers.Kinds.Sled)
GameConfig.Sled = {
	RopeLength = 6.5,          -- 끄는 사람과 썰매 가운데의 거리 (스터드)
	Max = 10,                  -- 서버 전체에 있을 수 있는 썰매 수
}

-- 집 안의 수납 가구와 비행기 옆 여행가방. 새 판이 시작될 때 모두 Loot 규칙으로 채워짐
GameConfig.Containers = {
	Suitcases = {              -- 비행기 주변 여행가방 자리 (Turn: 돌아간 각도)
		{ X = -10, Z = 4, Turn = 35 },
		{ X = 25, Z = 10, Turn = -70 },
		{ X = -20, Z = -36, Turn = 160 },
		{ X = 21, Z = 38, Turn = 100 },
	},
	Loot = {
		Kinds = { 0, 2 },      -- 보관함 하나에 들어가는 아이템 종류 수 { 최소, 최대 }
		RuinKinds = { 1, 3 },  -- 부서진 집의 보관함은 비어 있지 않고 조금 더 많이 들어 있음
		Amount = { 1, 3 },     -- 종류마다 개수 { 최소, 최대 } (옷은 서로 다른 옷으로, 장비는 항상 1개)
		AmountByItem = {       -- 개수를 따로 정한 아이템
			Bullet = { 1, 10 },
			Match = { 1, 1 },
			Bandage = { 1, 2 },
			Splint = { 1, 1 },
			Disinfectant = { 1, 2 },
			Antibiotic = { 1, 2 },
		},
		Weights = { Wood = 30, Food = 30, Clothes = 40, Gear = 20, Cloth = 25, Scrap = 12, Bullet = 20, Match = 10, Medicine = 18 }, -- 무엇이 나올지의 비중 (옷의 등급은 Clothing.TierWeights, 장비 종류는 Gear.Weights, 음식 종류는 FoodWeights)
		MedicineWeights = { Bandage = 40, Disinfectant = 35, Splint = 25, Antibiotic = 30 }, -- 치료 도구(Medicine)가 나올 때 어떤 것인지의 비중
	},
	UseDistance = 12,          -- 이 거리 안에서만 꺼내고 넣을 수 있음 (스터드)
	Kinds = {                  -- Capacity: 격자 칸 수, Clothes: Loot 와 별도로 반드시 들어가는 옷 수 { 최소, 최대 }
		Cabinet = { Name = "캐비닛", Capacity = 12 },
		Drawers = { Name = "서랍장", Capacity = 8 },
		Suitcase = { Name = "여행가방", Capacity = 8, Clothes = { 1, 2 } },
		Chest = { Name = "상자", Capacity = 16 },
		Sled = { Name = "썰매", Capacity = 4, StackScale = 1 }, -- 제작으로 만듦. 아이템과 떼어 온 창문·가구를 실음 (가구는 한 칸에 하나)
		SharedChest = { Name = "공용상자", Capacity = 20, StackScale = 10 }, -- 건축으로 만듦. 건축 재료와 떼어 온 창문·가구만 들어가고, StackScale: 한 칸에 가방의 몇 배까지 겹치는지 (땔감 50, 돌 100, 창문과 가구 10)
	},
}

return GameConfig
