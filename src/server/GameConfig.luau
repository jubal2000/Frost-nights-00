-- ServerScriptService -> GameConfig (ModuleScript)
-- 로컬 파일: src/server/GameConfig.luau
-- Frost Nights 의 모든 설정값을 모아 두는 곳

local GameConfig = {}

GameConfig.GameName = "Frost Nights"
GameConfig.KoreanInStudio = true -- Studio 의 Play 에서는 항상 한국어로 나옴 (Play 마다 게임 언어가 영어로 시작하므로). 영어 번역을 확인할 때는 false. 실제 게임에는 영향 없음

-- 버틴 밤의 기록과 로비·게임 중의 인원별 랭킹 보드 (RecordService). 인원의 종류는 1 ~ Lobby.MaxMembers
GameConfig.Records = {
	BoardSize = 20,            -- 인원마다 보여 주는 등수 (최대 100)
	RefreshSeconds = 90,       -- 랭킹을 새로 읽는 간격 (초. 너무 줄이면 저장소의 읽기 제한에 걸림)
}

-- 로비: 방을 만들거나 방 목록에서 참여해 함께 섬으로 감
GameConfig.Lobby = {
	ShowInStudio = false,       -- Studio 의 Play 에서도 로비부터 시작할지. false 면 바로 섬에서 시작 (맵 에디터를 쓸 때 편함)
	MaxMembers = 4,            -- 방 하나의 최대 인원으로 고를 수 있는 가장 큰 수
	TitleLength = 20,          -- 방 제목의 최대 글자 수
	PasswordLength = 12,       -- 암호의 최대 글자 수
	PasswordTries = 5,         -- 암호를 이만큼 틀리면
	PasswordLockSeconds = 30,  -- 이 시간 동안 다시 시도할 수 없음 (초)
	CountdownSeconds = 10,     -- 모두 OK 한 뒤 저절로 시작할 때까지 (초). 그 사이에 취소하거나, 방장이 시작하기를 눌러 바로 떠날 수 있음
	MoveSeconds = 30,          -- 섬으로 떠나지 못하고 이만큼 남아 있으면 로비로 되돌림 (초)
	ListSize = 30,             -- 다른 서버의 방을 이만큼까지 보여 줌
	ListSeconds = 10,          -- 방 목록을 새로 읽는 간격 (초)
	RefreshSeconds = 25,       -- 방이 살아 있다고 다시 알리는 간격 (초)
	EntrySeconds = 90,         -- 다시 알리지 않은 방이 목록에서 사라지는 시간 (초, RefreshSeconds 보다 넉넉히)
	SeatSeconds = 43200,       -- 하던 판으로 돌아갈 수 있게 기억하는 시간 (초. 판이 끝나 서버가 닫히면 그 전에도 돌아갈 수 없음)
}

-- 시간: 낮에 모으고, 밤에 버팀
GameConfig.Time = {
	DaySeconds = 600,          -- 낮 길이 (초)
	NightSeconds = 180,        -- 밤 길이 (초)
	NightWarnings = { 120, 30 }, -- 밤이 되기 이만큼 전에 불을 준비하라는 경고 알림 (초, 큰 수부터)
	RestartDelay = 10,         -- 전원이 기절한 뒤 새 판까지 (초. Knockout.WakeAtBed 를 껐을 때만)
}

-- 날씨와 바람 (온도 단위: 도, 바람 단위: m/s)
GameConfig.Weather = {
	NormalZoom = 64,           -- 평소에 카메라를 멀리 뺄 수 있는 최대 거리 (스터드. Roblox 기본값은 128). 눈보라 때는 날씨의 MaxZoom
	DayTemperature = 11,       -- 낮 기온. 첫날의 날씨(눈)가 1도 낮추므로 화면에는 10도로 시작함
	NightTemperature = -20,    -- 밤에 가장 추울 때(해 뜨기 직전)의 기온. 해가 지면 낮 기온에서 여기까지 서서히 내려감
	MorningWarmSeconds = 90,   -- 해가 뜬 뒤 낮 기온까지 서서히 오르는 시간 (초)
	ColderPerNight = 5,        -- 하루가 지날 때마다 낮·밤 모두 이만큼 더 추워짐
	FireSafeWind = 8,          -- 이보다 센 바람이 가려지지 않은 불에 닿으면 점점 약해지다가 꺼짐
	LightWind = 4,             -- 화면의 바람 아이콘: 이 이하면 1개, FireSafeWind 이하면 2개, 넘으면 3개(불이 꺼질 수 있음)
	FireLossPerWind = 1 / 120, -- 위 값보다 1 셀 때마다 초당 약해지는 정도 (12 m/s 면 30초, 15 m/s 면 약 17초 만에 꺼짐)
	ShelterDistance = 40,      -- 바람이 불어오는 쪽으로 이 거리 안에 막아 주는 것이 있으면 가려진 불
	First = "Snow",            -- 판을 시작할 때의 날씨
	CalmNights = 1,            -- 이만큼 밤을 버틸 때까지는 First 날씨 그대로. 그 뒤부터 날씨가 바뀌고 눈보라도 생김
	CheckSeconds = 60,         -- 이 시간마다 날씨가 바뀔지 정함 (초. 게임 속 한 시간으로 침)
	ChangeChance = 0.25,       -- 그때마다 날씨가 바뀔 확률
	-- 바뀔 때 한 단계 험해질 확률 { 버틴 밤 수, 확률 }. 아니면 한 단계 누그러짐. 사이의 날은 고르게 이어지고, 마지막 날부터는 그대로
	--   30밤쯤에는 극한 눈보라가 전체 시간의 절반, 60밤부터는 항상 극한 눈보라가 되게 계산한 값
	Worsen = { { 0, 0.35 }, { 30, 0.68 }, { 60, 1 } },
	-- 날씨의 단계 (약한 것부터). 날씨는 이 순서에서 바로 옆으로만 바뀜. Studio 에서는 화면 위의 날씨 표시를 누르면 이 순서로 바뀜 (테스트용)
	Order = { "Clear", "Cloudy", "Snow", "Windy", "Blizzard", "Whiteout", "Extreme" },
	-- Cold: 더 추워지는 온도 (음수면 따뜻해짐. 바람의 추위는 Clothing.MaxWindChill 로 따로 더함), Wind: 바람 세기 { 최소, 최대 }, Snow: 내리는 눈의 양 (0~1)
	-- MinNights: 이만큼 밤을 버틴 뒤부터 나옴
	-- IsStorm: 낚시를 할 수 없음, Speed: 이동 속도 배율, Fog: 안개 짙기 (0~1, 클수록 가까운 곳까지 뿌옇게), Cloud: 구름 (0~1)
	-- Sight: 캐릭터에서 이 거리까지만 보이는 아주 짙은 안개 (스터드, 생략하면 없음)
	-- WindSound: 바람 소리 크기 (0~1, 생략하면 소리 없음), MaxZoom: 카메라를 멀리 뺄 수 있는 거리 (스터드, 생략하면 제한 없음)
	Kinds = {
		Clear = { Id = "Clear", Name = "맑음", Icon = "☀️", Cold = -3, Wind = { 1, 3 }, Snow = 0, Speed = 1, Fog = 0.42, Cloud = 0.3 },
		Cloudy = { Id = "Cloudy", Name = "흐림", Icon = "☁️", Cold = 0, Wind = { 2, 6 }, Snow = 0.05, Speed = 1, Fog = 0.46, Cloud = 0.85 },
		Snow = { Id = "Snow", Name = "눈", Icon = "❄️", Cold = 1, Wind = { 3, 7 }, Snow = 0.25, Speed = 1, Fog = 0.52, Cloud = 0.9 },
		Windy = { Id = "Windy", Name = "강풍", Icon = "🍃", Cold = 0, Wind = { 10, 13 }, Snow = 0.15, MinNights = 1, Speed = 0.95, Fog = 0.47, Cloud = 0.6,
			Notice = "💨 강풍이 불기 시작했어요! 바람이 불어오는 쪽을 막지 않으면 불이 꺼져요." },
		Blizzard = { Id = "Blizzard", Name = "눈보라", Icon = "🌨️", Cold = 4, Wind = { 13, 17 }, Snow = 0.7, MinNights = 1, IsStorm = true, Speed = 0.8, Fog = 0.68, Cloud = 1, WindSound = 0.45, MaxZoom = 45,
			Notice = "🌨️ 눈보라가 몰려옵니다! 바람이 불어오는 쪽을 막아 불을 지키세요!" },
		Whiteout = { Id = "Whiteout", Name = "완전 눈보라", Icon = "🌪️", Cold = 8, Wind = { 19, 23 }, Snow = 1, MinNights = 2, IsStorm = true, Speed = 0.65, Fog = 0.85, Cloud = 1, WindSound = 0.7, MaxZoom = 25,
			Notice = "🌪️ 완전 눈보라! 앞이 잘 보이지 않아요. 당장 불 곁이나 집으로 피하세요!" },
		-- 가장 센 눈보라. Sight 가 있으면 캐릭터에서 그 거리(스터드)까지만 보임
		Extreme = { Id = "Extreme", Name = "극한 눈보라", Icon = "🌫️", Cold = 11, Wind = { 24, 28 }, Snow = 1, MinNights = 3, IsStorm = true, Speed = 0.55, Fog = 0.85, Cloud = 1, Sight = 14, WindSound = 1, MaxZoom = 11,
			Notice = "🌫️ 극한 눈보라! 바로 앞도 보이지 않아요. 움직이지 말고 동료와 붙어 있거나 가까운 곳으로 피하세요!" },
	},
}

-- 체온과 포만감 (0 ~ 100)
GameConfig.Survival = {
	Max = 100,
	-- 체감온도(기온 + 집의 온기 - 바람)를 옷의 방한 온도와 비교
	WarmthLossPerDegree = 0.04, -- 체감온도가 방한 온도보다 1도 낮을 때마다 초당 줄어드는 체온
	WarmthGainPerDegree = 0.04, -- 반대로 1도 높을 때마다 초당 오르는 체온
	WarmthGainMax = 2,         -- 옷만으로 오르는 체온은 초당 최대 이만큼 (불 곁이 더 빠르게)
	ShelterLossScale = 0.5,    -- 동굴 안에서는 체온이 이만큼만 줄어듦
	BodyHeatRange = 8,         -- 이 거리 안의 동료끼리 체온을 나눔 (스터드)
	BodyHeatPerFriend = 0.2,   -- 동료 1명마다 체온 손실 -20%
	BodyHeatMax = 0.6,         -- 최대 -60%
	HungerLoss = 0.125,        -- 초당 줄어드는 포만감
	StarvingScale = 2,         -- 포만감이 0이면 체온이 이만큼 빨리 줄어듦
	WalkSpeed = 16,
}

-- HP (0 ~ 100). 춥거나 배고프면 줄고, 0이 되면 기절함 (동료가 심폐소생술로 살릴 수 있음)
GameConfig.Health = {
	Max = 100,
	ColdBelow = 30,            -- 체온이 이 값 이하면 HP 감소
	StarvingBelow = 20,        -- 포만감이 이 값 이하면 배고픔 상태 (아이콘이 뜨고 기력이 불리해짐. Stamina 의 StarvingCost, StarvingRecover)
	HungryBelow = 10,          -- 포만감이 이 값 이하면 HP 도 감소
	ColdLoss = 1,              -- 추울 때 초당 감소
	HungryLoss = 0.2,          -- 배고플 때 초당 감소 (0.2 = 5초에 1. 추위와 둘 다면 합쳐서 감소)
	Recover = 0.5,             -- 둘 다 괜찮을 때 초당 회복 (0이면 회복 안 함)
}

-- 구급상자: 회복하는 HP 는 ItemCatalog 의 Heal. 보관함에서 나올 비중은 Containers.Loot.MedicineWeights
GameConfig.FirstAid = { Seconds = 5 } -- 사용하는 데 걸리는 시간 (초). 그동안 기절하면 취소되고 구급상자는 남음

-- 추락 피해: 떨어진 높이를 캐릭터의 키와 비교함 (FallService). 옷의 방어력으로는 막지 못함
GameConfig.Fall = {
	SafeHeights = 3,           -- 키의 이 배수까지는 다치지 않음 (키가 5.5 스터드면 16.5 스터드)
	DamagePerHeight = 25,      -- 그보다 키만큼 더 높을 때마다 늘어나는 피해 (키의 4배 25, 5배 50, 7배면 HP 가 가득해도 기절)
	FracturePerDamage = 0.01,  -- 피해 1마다 늘어나는 골절 확률 (0.01 = 1%. 피해 25 면 25%, 50 이면 50%)
}

-- 기력 (100 ~ 0). 가득 찬 채로 시작해 걷고 일할수록 줄고, 침대나 불 앞에서 쉬면 다시 참
GameConfig.Stamina = {
	Max = 100,
	MovePerSecond = 0.12,      -- 걷는 동안 초당 줄어드는 양 (계속 걸으면 약 14분에 바닥남)
	HaulScale = 1.5,           -- 가구를 들거나 썰매를 끌며 걸을 때의 배율
	WorkPerSecond = 0.2,       -- 짓거나 만드는 동안 초당 줄어드는 양
	AimPerSecond = 0.5,        -- 총이나 활을 겨누는 동안 초당 줄어드는 양 (걸으면 걷는 양도 더해짐)
	Swing = 0.3,               -- 도구를 한 번 휘두를 때 줄어드는 양
	LaborScale = 3,            -- 힘든 노동의 배율. 나무·궤짝·화강암·얼음을 칠 때(Swing)와 짓고 철거할 때(WorkPerSecond) 곱함. 허공에 휘두르기, 전투, 제작·요리는 그대로
	Gather = 0.2,              -- 자원을 하나 주울 때 줄어드는 양
	BedRecover = 2,            -- 침대에서 쉴 때 초당 차는 양
	FireScale = 1,             -- 불 앞에서 쉴 때는 침대의 이만큼 (1 = 침대와 같음)
	ChairScale = 0.25,         -- 의자에 앉아 쉴 때는 침대의 이만큼
	StarvingCost = 2,          -- 배고픔 상태(포만감이 Health.StarvingBelow 이하)에서 기력이 줄어드는 양의 배율. 아래 값과 함께 바꾸면 SurvivalHUD 의 배고픔 설명(Effects)도 고칠 것
	StarvingRecover = 0.5,     -- 배고픔 상태에서 쉴 때 기력이 차는 양의 배율
	SlowBelow = 20,            -- 기력이 이 값 아래로 내려가면 점점 느려짐
	SlowestScale = 0.6,        -- 기력이 바닥났을 때의 이동 속도 배율
}

-- 침대. 등급마다 오르는 체감온도는 ReplicatedStorage 의 ItemCatalog 에 있음 (BedWarmth)
GameConfig.Beds = {
	TierWeights = { 40, 28, 18, 10, 4 }, -- 새 판마다 침대 자리에 1~5등급이 놓일 비중
}

-- 부상: 동물에게 공격당할 때마다 종류별로 확률을 따로 굴림. 방어력이 높으면 덜 다침. 치료 도구는 ItemCatalog 의 Cures
GameConfig.Injuries = {
	Chance = {                 -- 한 번 맞을 때의 확률 (0.3 = 30%)
		Wolf = { Fracture = 0.05, Bleeding = 0.25, Infection = 0.12 },
		Bear = { Fracture = 0.4, Bleeding = 0.4, Infection = 0.2 },
		Yeti = { Fracture = 0.5, Bleeding = 0.2, Infection = 0.1 },
		PolarBear = { Fracture = 0.45, Bleeding = 0.45, Infection = 0.2 },
		RainbowWolf = { Fracture = 0.1, Bleeding = 0.4, Infection = 0.15 },
	},
	BleedingLoss = 0.5,        -- 출혈: 초당 줄어드는 HP
	FractureSpeed = 0.55,      -- 골절: 이동 속도 배율
	InfectionSeconds = 60,     -- 상처 감염을 치료하지 않으면 심각한 상처가 되기까지 (초. 게임 속 한 시간으로 침. 실제 한 시간은 3600)
	SevereLoss = 1.5,          -- 심각한 상처: 초당 줄어드는 HP
}

-- 감염(코드 이름은 Parasite): 날고기나 날생선을 먹으면 확률로 걸림. 항생제나 항생버섯으로 치료할 때까지 이어짐
GameConfig.Parasite = {
	Chance = 0.35,             -- 한 번 먹을 때의 확률
	HungerScale = 2,           -- 감염된 동안 포만감이 이만큼 빨리 줄어듦
}

-- 음식의 내구도: 고기, 생선·해산물, 요리는 시간이 지나면 상함 (SpoilService. 음식마다의 종류는 ItemCatalog 의 Fresh)
--   하루는 낮과 밤을 합친 길이. 건조대에 걸려 있는 동안과 아무도 없는 서버에서는 상하지 않음
GameConfig.Spoil = {
	Days = { Meat = 3, Fish = 1, Dish = 2 }, -- 내구도가 0이 되어 못쓰게 될 때까지의 날
	PoisonBelow = 0.3,         -- 내구도가 이 비율 이하이면 먹을 때 확률로 식중독
	PoisonChance = { 0.2, 0.6 }, -- 식중독 확률 { 위의 비율일 때, 0에 가까울 때 }
}
-- 식중독: 상한 음식을 먹고 걸림. 시간이 지나면 저절로 낫고, 항생제나 항생버섯으로 바로 치료
GameConfig.FoodPoison = {
	Seconds = 180,             -- 이어지는 시간 (초)
	HPLoss = 0.1,              -- 초당 줄어드는 HP. 바꾸면 SurvivalHUD 의 설명도 고칠 것
	StaminaLoss = 0.2,         -- 초당 줄어드는 기력
}

-- 괴혈병: 구운 고기와 고기 요리만 먹으면 비타민이 줄어 걸림 (ScurvyService). 회복하는 양은 ItemCatalog 의 Vitamin
GameConfig.Scurvy = {
	Max = 100,                 -- 처음 비타민이자 최대. 화면에는 보여 주지 않음
	MeatLoss = { 5, 10 },      -- 고기나 고기 요리 하나를 먹을 때 줄어드는 비타민 { 최소, 최대 }
	RiskBelow = 20,            -- 이 값 이하면 "괴혈병 위험" 표시
	CuredAt = 50,              -- 괴혈병에 걸리면(비타민 0) 이 값 이상으로 올려야 나음. 바꾸면 SurvivalHUD 의 괴혈병 설명(Effects)도 고칠 것
	HPLoss = 0.1,              -- 괴혈병: 초당 줄어드는 HP (0.1 = 10초에 1). 아래 값과 함께 바꾸면 SurvivalHUD 의 설명도 고칠 것
	StaminaLoss = 0.1,         -- 괴혈병: 초당 줄어드는 기력 (쉬는 중에도 줄어듦)
}

-- 굽기: 타고 있는 모닥불이나 난로 옆에서 날고기, 물고기, 옥수수, 감자를 익힘
GameConfig.Cooking = { Seconds = 4 } -- 한 칸에 든 것을 한꺼번에 굽는 데 걸리는 시간 (초)

-- 설원에서 모으는 자원 (매일 아침 새로 생김)
GameConfig.Resources = {
	WoodBase = 14, WoodPerPlayer = 4,
	FoodBase = 6, FoodPerPlayer = 2,
	MinDistance = 55,          -- 비행기에서 떨어진 거리
	MaxDistance = 190,
}

-- 바닥에 놓인 것을 줍는 시간 (E 를 꾹 누르는 초) = Seconds + 무게 x SecondsPerWeight. 무게(kg)는 ItemCatalog 와 GearCatalog 의 Weight
-- 나뭇가지(1kg) 0.75초, 나무토막(3kg) 1.25초, 돌(4kg) 0.75초 (1.5초의 절반)
GameConfig.Pickup = {
	Seconds = 0.5,
	SecondsPerWeight = 0.25,
	MaxSeconds = 3,            -- 버린 묶음은 개수만큼 무거워지지만 이보다 오래 걸리지는 않음
	DefaultWeight = 1,         -- 무게가 없는 것 (베리 덤불)
	Scales = { Stone = 0.5, Granite = 0.5 },  -- 종류마다 줍는 시간의 배율. 없으면 1
}

-- 설원과 보관함에서 식량이 나올 때 어떤 음식인지의 비중. 채워지는 포만감은 ItemCatalog 의 Hunger
GameConfig.FoodWeights = {
	Snack = 12, Cracker = 12, EnergyBar = 11, Soda = 10, Cheese = 8, CannedFood = 8,
	-- 밀봉 보존식 (여기에 더하면 WorldBuilder 의 RESOURCE_LOOKS 에도 바닥에 놓이는 모양이 있어야 함)
	TunaCan = 6, BeanCan = 5, FruitCan = 5, HamCan = 3, Jerky = 6, Hardtack = 5, JamJar = 3, PeanutButter = 2, RetortStew = 3, FieldRation = 1,
}

-- 숲에서 나는 것(베리, 버섯, 약초): 매일 아침 숲마다 나무 한 그루에 PerTree 개꼴로 놓고, 무엇이 날지는 하나마다 비중(Weight)으로 뽑음
-- 0.1 = 종류를 모두 합쳐 나무 10그루에 1개쯤. 나무 아래의 나뭇가지(GameConfig.Branches)는 여기에 들어가지 않고 따로 놓임
-- 섬의 모든 숲에 똑같이 적용됨. 숲 밖에 따로 선 나무에는 나지 않음
GameConfig.ForestItems = { PerTree = 0.1 }

-- 숲에 놓이는 나무토막: 매일 아침 숲마다 Count 개. 위의 PerTree 와 따로 셈
-- MushroomChance: 나무토막 하나마다 옆에 버섯이 돋을 확률 (0.1 = 10%). 식용버섯과 항생버섯 중 하나를 비중(Weight)으로 뽑음
GameConfig.ForestWood = { Count = { 1, 3 }, MushroomChance = 0.1 }

-- 베리 덤불: 나무숲에서만 매일 아침 새로 생김. 찾을 확률은 자연지식 스킬
-- Weight: 숲에서 나는 것 가운데 이것이 뽑히는 비중. Amount: 덤불 하나에서 얻는 베리 { 최소, 최대 }
GameConfig.Berries = { Weight = 16, Amount = { 1, 3 } }

-- 소독이끼: 상처 감염을 치료. 동굴 안에서만 매일 아침 새로 생김 (동굴마다 고르게)
GameConfig.Moss = { Base = 3, PerPlayer = 2 / 3 } -- 모든 동굴에 나눠서 생기는 수. 맵 에디터로 놓은 동굴이 없으면 이끼도 없음

-- 석탄: 동굴 바닥에서 줍는 연료. 새 판에 놓이고, 아침이 RegrowDays 번 지날 때마다 남은 것을 치우고 새 자리에 다시 놓음
-- 동굴 바닥을 건축 바닥 한 칸(BlockSize 스터드) 크기의 블럭으로 나누고, 이웃한 Blocks 블럭마다 Chance 확률로 하나 놓음 (0개 아니면 1개)
GameConfig.Coal = { RegrowDays = 7, BlockSize = 12, Blocks = 3, Chance = 0.5 }

-- 불에 넣는 연료. Burn: 타는 시간이 나무토막의 몇 배인지, Heat: 타는 동안 오르는 체온이 나무토막의 몇 배인지
-- 섞어 넣으면 석탄부터 타고, 석탄이 타는 동안만 Heat 배로 따뜻함. Heat 는 Coal 의 것만 씀
GameConfig.Fuels = {
	Wood = { Name = "나무토막", Icon = "🪵", Burn = 1, Heat = 1, Where = "설원에서" },
	Coal = { Name = "석탄", Icon = "⚫", Burn = 2, Heat = 2, Where = "동굴에서" },
}
-- 항생버섯: 날것을 먹고 걸린 감염을 치료. 나무숲에서만 매일 아침 새로 생김. 따서 얻을 확률은 자연지식 스킬
GameConfig.Mushroom = { Weight = 12 } -- 뜻은 Berries 와 같음

-- 식용버섯: 버섯볶음의 재료. 나무숲에서만 매일 아침 새로 생기고, 따면 항상 얻음
GameConfig.EdibleMushroom = { Weight = 12 } -- 뜻은 Berries 와 같음

-- 약초: 약품을 만드는 재료 (RecipeCatalog)와 바로 써서 치료하는 것 (ItemCatalog 의 Cures). 나무숲에서만 매일 아침 새로 생기고, 따면 항상 얻음
-- 뜻은 Berries 와 같음
GameConfig.Herbs = {
	Yarrow = { Weight = 12 }, -- 지혈초
	Vine = { Weight = 14 }, -- 질긴 덩굴
	Resin = { Weight = 10 }, -- 송진
	Ginseng = { Weight = 2 }, -- 산삼 (드묾)
	-- 바로 써서 치료하는 약초. 만드는 약의 재료보다 적게 남
	Mugwort = { Weight = 5 }, -- 쑥 (출혈)
	Fishwort = { Weight = 5 }, -- 어성초 (상처 감염)
	Comfrey = { Weight = 3 }, -- 접골초 (골절. 조금 드묾)
}

-- 바닷가(발목 깊이의 바다와 물에 가까운 육지)에 놓이는 것. 매일 아침 남은 것을 치우고 섬의 해안을 따라 새로 놓음
GameConfig.Seaside = {
	Kinds = {                  -- 섬 전체에 놓이는 수
		Clam = { Base = 90, PerPlayer = 15 }, -- 조개. 확인하면 조갯살(ClamMeat)이 나옴
		Seaweed = { Base = 70, PerPlayer = 10 }, -- 해초
		Octopus = { Base = 8, PerPlayer = 2 }, -- 문어 (드묾)
	},
	ClamMeat = { 1, 2 },       -- 조개 하나에서 나오는 조갯살 { 최소, 최대 }
	WaterChance = 0.5,         -- 물속에 놓일 확률. 나머지는 물에 가까운 육지
	Water = { -2, 5 },         -- 물속: 해안선에서 바다 쪽으로 떨어진 거리 { 최소, 최대 } (스터드). 이 가운데 사람이 들어갈 수 있는 곳(World.Coast.Ankle)에만
	Land = { 1, 12 },          -- 육지: 해안선에서 섬 쪽으로 떨어진 거리 { 최소, 최대 }
	LandHeight = 3,            -- 육지: 바닷물보다 이만큼 넘게 높은 곳(절벽 위)에는 놓이지 않음
	Show = 0.45,               -- 물이 어두우므로 윗부분이 이만큼 물 위로 나오게 함
}

-- 나뭇가지: 부목, 화살, 활의 재료. 새 판을 시작할 때 나무마다 Chance 확률로 아래에 하나 놓임
-- 주워 간 나무 아래에는 센 바람(강풍, 눈보라)이 지나간 뒤 다시 하나 떨어짐
GameConfig.Branches = { Chance = 0.5 }

-- 돌: 매일 아침 비행기 근처 설원에 놓이는 수. 돌벽과 벽난로의 재료
GameConfig.Stones = {
	Base = 20, PerPlayer = 6,
	Island = {                 -- 섬 전체에 놓이는 돌. 줍지 않은 것은 그대로 남고, 아침마다 이 수가 되도록 모자란 만큼 채움
		Base = 450, PerPlayer = 40,
		Foot = 0.5,            -- 벼랑이나 가파른 비탈 바로 아래에 놓이는 비율
		Rock = 0.25,           -- 바위가 드러난 땅(온천 지대, 바위 해안, 맵 에디터로 칠한 돌바닥·바위)에 놓이는 비율. 나머지는 섬 아무 데나
		FootRise = 10,         -- 16 스터드 옆의 땅이 이만큼 넘게 높으면 벼랑 아래로 침
	},
}

-- 화강암 덩어리: 곡괭이를 손에 들고 앞에서 클릭하면 화강암이 하나씩 떨어짐 (GraniteService). 다 캐면 사라지고 새 판에 다시 생김
GameConfig.Granite = {
	Amount = { 4, 5 },         -- 한 덩어리에서 나오는 화강암 { 최소, 최대 }
	HitsPerPiece = 3,          -- 하나가 떨어질 때까지 치는 횟수 (곡괭이의 효율이 높으면 줄어듦)
	WearPerHit = 1,            -- 한 번 칠 때 닳는 곡괭이 내구도
	Range = 7.5,               -- 덩어리의 가운데까지 이 거리 안이어야 캘 수 있음 (스터드)
	Count = 60,                -- 바위 땅과 벼랑 아래에 저절로 놓이는 덩어리의 수 (맵 에디터로 놓은 것은 따로)
	Foot = 0.35,               -- 그 가운데 벼랑이나 가파른 비탈 바로 아래에 놓이는 비율. 나머지는 바위가 드러난 땅
	PerCave = 4,               -- 동굴 하나에 저절로 놓이는 수
	Spacing = 24,              -- 저절로 놓일 때 덩어리 사이의 최소 거리
	MaxSlope = 40,             -- 이보다 가파른 곳(절벽의 중간과 끝)에 놓이면 절벽 아래의 땅까지 굴러 내려감 (도)
}

-- 빗맞은 화살: 바닥에 떨어져 다시 주울 수 있음 (맞힌 화살은 잡은 동물의 칸이나 맞은 자리의 바닥에서 회수). 부러질 확률은 SkillCatalog 의 GetArrowBreakChance
GameConfig.Arrows = {
	PassBehind = { 4, 10 },    -- 겨눈 동물을 지나쳐 떨어지는 거리 { 최소, 최대 } (스터드)
	PassSide = { 2.5, 4 },     -- 동물의 옆으로 비켜 가는 거리 { 최소, 최대 }
}

-- 동물. 행동은 AnimalService, 모양은 ReplicatedStorage 의 AnimalShapes
GameConfig.Animals = {
	Count = 150,               -- 섬 전체에서 함께 돌아다니는 수. 매일 아침 모자란 만큼 다시 생김
	Extra = {                  -- 위의 Count 와 따로 더 생기는 동물. Near: "Grass" 마른풀밭 안, "Conifer" 침엽수림 안. Count 마리에서 모자란 만큼 매일 아침 다시 생김
		{ Kind = "Rabbit", Near = "Grass", Count = 30 },
		{ Kind = "Deer", Near = "Conifer", Count = 25 },
	},
	PlaneRadius = 60,          -- 비행기에서 이 거리 안으로는 오지 못함 (안전한 곳)
	WanderRadius = 220,        -- 비행기에서 이 거리 안으로는 배회하지 않음. NearPlane 인 동물(토끼)은 예외 (쫓거나 도망칠 때는 들어올 수 있음)
	MinDistance = 100,         -- 생기는 곳이 비행기에서 떨어지는 최소 거리
	Spawn = {                  -- 생기는 곳 (스터드). 곰은 동굴 근처, 늑대는 숲 근처, 토끼는 마른풀밭 안, 초식동물은 섬 안쪽에 많고 해변 근처에는 적게. 사슴과 토끼는 ShoreChance 만큼 해변에도
		Cave = { 55, 140 },    -- 곰: 동굴 입구에서 떨어진 거리 { 최소, 최대 }. 입구가 하나도 없으면 섬 전체에서 생김
		Forest = { 5, 40 },    -- 늑대: 숲의 나무에서 떨어진 거리 { 최소, 최대 }
		Conifer = { 4, 12 },   -- Extra 의 사슴: 침엽수림의 나무에서 떨어진 거리 { 최소, 최대 }
		Inland = 450,          -- 초식동물: 해안에서 이만큼 안쪽부터 많이 생김
		Beach = { Inland = 90, Chance = 0.4 }, -- 초식동물: 위의 Inland 보다 해변 쪽. 해안에서 Inland 만큼 안쪽부터, 섬 안쪽의 Chance 배로 드물게 생김 (0 이면 안 생김)
		Shore = { 45, 250 },   -- 해변: 해안에서 안쪽으로 들어온 거리 { 최소, 최대 }. Kinds 에 ShoreChance 가 있는 동물(사슴, 토끼)이 따로 생기는 곳
		PredatorDistance = 250, -- 초식동물: 늑대와 곰에게서 이만큼은 떨어진 곳
		StartDistance = 900,   -- 늑대와 곰: 시작 지점에서 이만큼은 떨어진 곳에만 생김
		PlayerDistance = 80,   -- 모든 동물: 사람 바로 옆에는 생기지 않음
	},
	-- 총이나 활을 겨누며 다가가는 사람: 알아채는 거리(Kinds 의 Range)가 RangeScale 배로 줄고, 그 안에 들어온 순간과 그 뒤 Seconds 초마다 확률로만 알아챔 (확률은 동물추적 레벨에 따라 SkillCatalog 의 GetNoticeChance)
	Stealth = { RangeScale = 0.8, Seconds = 5 },
	WoundedFlee = 240,         -- 다친(HP 가 줄어든) 초식동물이 한 번에 달아나는 거리 (스터드). 다치지 않았으면 70 안팎
	WarnSeconds = 10,          -- 늑대와 곰이 위협하다가 공격하기까지 (초)
	TrackSpacing = 7,          -- 발자국 간격 (스터드)
	TrackCount = 12,           -- 한 마리가 남기는 발자국 수 (오래된 것부터 지워짐)
	CarcassSeconds = 180,      -- 잡은 뒤 루팅할 수 있는 시간
	CarcassSlots = 8,
	SearchSeconds = 10,        -- 잡은 동물을 처음 확인하는 데 걸리는 시간 (초). 한 번 확인한 것은 누구나 바로 엶
	MeleeRange = 8,            -- 손에 든 도구로 때릴 수 있는 거리
	WearPerHit = 1,            -- 쏘거나 때릴 때 닳는 내구도
	-- 늑대와 곰은 전투가 끝나면(상대가 기절하거나 달아나거나, 길이 막혀 포기하면) 싸우던 곳에서 Distance 만큼 떠남. 떠나는 동안은 맞지 않는 한 사람을 건드리지 않음
	--   Speed: 달리는 속도(RunSpeed)의 비율, Seconds: 길이 막혀 다 가지 못해도 이 시간이 지나면 멈춤
	Leave = { Distance = 300, Speed = 0.7, Seconds = 45 },
	Gunshot = { Range = 260, Seconds = 6 }, -- 총소리: 쏜 사람에게서 이 거리 안의 동물이 이 시간(초) 동안 반대쪽으로 달아남. 활은 조용함
	Hunt = {                   -- 늑대와 곰이 초식동물을 사냥
		Range = 70,            -- 이 거리 안의 초식동물을 노림
		ChaseSeconds = 14,     -- 이 시간 안에 못 잡으면 포기 (Kinds 에 ChaseSeconds 가 있으면 그 값을 씀)
		EatSeconds = 20,       -- 먹는 시간. 다 먹으면 사체가 사라짐
		HungryAfter = { 90, 180 }, -- 먹은 뒤 다시 사냥하기까지 (초)
		RetryAfter = 30,       -- 놓친 뒤 다시 사냥하기까지 (초)
	},
	-- HuntSpeed, HuntDamage: 초식동물을 쫓는 속도와 한 번에 주는 피해
	-- Weight: 생길 비중, Range: 도망형은 사람과 육식동물을 알아채고 달아나는 거리 (돌아다니기만 하는 육식동물은 절반) / 늑대와 곰은 위협하는 거리, Loot: { 최소, 최대 }
	-- MinDistance: 비행기에서 이만큼은 떨어진 곳에 생김 (생략하면 위의 값), Near: 생기는 곳 ("Cave" 동굴, "Forest" 숲, "Grass" 맵 에디터로 놓은 마른풀밭. 생략하면 섬 전체. 해변 근처에는 적게)
	-- ShoreChance: 위의 곳 대신 해변(Spawn.Shore)에 생길 확률
	-- FleeScale: 달아나는 거리(위의 WoundedFlee 와, 다치지 않았을 때의 70)의 배율. 생략하면 1
	-- Damage 가 있으면 사람을 공격함. Reach: 닿는 거리, AttackCooldown: 공격 간격 (초)
	Kinds = {
		Pheasant = { Name = "꿩", Weight = 24, MinDistance = 220, HP = 12, WalkSpeed = 4, RunSpeed = 17, Range = 84, TrackSize = 0.6, Loot = { Meat = { 1, 1 }, Feather = { 3, 6 } } },
		Rabbit = { Name = "토끼", NearPlane = true, Near = "Grass", ShoreChance = 0.5, Weight = 26, HP = 20, WalkSpeed = 5, RunSpeed = 14, Range = 66, TrackSize = 0.9, Loot = { Meat = { 1, 1 }, Hide = { 1, 1 } } },
		Deer = { Name = "사슴", ShoreChance = 0.5, Weight = 20, MinDistance = 220, HP = 70, WalkSpeed = 5, RunSpeed = 20, Range = 120, TrackSize = 1.4, Loot = { Meat = { 2, 4 }, Hide = { 1, 2 }, Sinew = { 1, 3 } } },
		Reindeer = { Name = "순록", Weight = 14, MinDistance = 220, HP = 100, WalkSpeed = 5, RunSpeed = 19, Range = 105, TrackSize = 1.6, Loot = { Meat = { 3, 5 }, Hide = { 2, 3 }, Sinew = { 1, 3 } } },
		Wolf = {
			Name = "늑대", Weight = 5, HP = 60, WalkSpeed = 6, RunSpeed = 18, Range = 40, TrackSize = 1.2, Loot = { Meat = { 1, 2 }, Hide = { 1, 2 } },
			Near = "Forest", MinDistance = 300, Pack = { 2, 3 }, CallRange = 130, WarnDistance = 18, HuntSpeed = 25, HuntDamage = 20, ChaseSeconds = 30, Damage = 10, Reach = 5, AttackCooldown = 1.5,
		},
		Bear = {
			Name = "곰", Weight = 4, HP = 220, WalkSpeed = 4, RunSpeed = 27, Range = 35, TrackSize = 2, Loot = { Meat = { 4, 6 }, Hide = { 3, 4 } },
			Near = "Cave", MinDistance = 300, WarnDistance = 22, HuntSpeed = 27, HuntDamage = 70, ChaseSeconds = 30, Damage = 35, Reach = 6, AttackCooldown = 1,
			Charge = { Overrun = 14, Rest = 2.5 }, -- 돌진할 때 사람을 지나쳐 가는 거리, 돌진 뒤 쉬는 시간 (초)
		},
		-- 전설의 동물 (Legend): 종류마다 섬에 한 마리뿐이고 Count 에 세지 않음. 잡으면 보상 상자가 떨어짐 (아래의 GameConfig.Legends)
		--   예티 말고는 Near 가 없어서 섬 전체의 무작위 자리에, 모든 사람과 다른 전설의 동물에게서 멀리 떨어져 생김 (Legends 의 PlayerDistance, LegendDistance)
		--   Defense: 방어력. 1마다 사람에게 받는 피해를 1% 막음 (최대 Legends.DefenseMax). 생략하면 0
		--   Hide: 상자에 하나 들어가는 특수 가죽, Loot: 상자에 함께 들어가는 고기
		--   Size: 몸이 커서 때릴 때 더 닿는 거리, HitSize: 쏘거나 던질 때 가운데에서 이만큼 벗어나도 맞은 것으로 봄 (보통 동물은 3), IsFearless: 총소리에 달아나지 않음
		--   Bathes: 온천 둘레(Home)에 살며 가끔 온천에 들어감. StartDistance: Spawn.StartDistance 대신 쓰는 거리
		Yeti = {
			Name = "거대 예티", Legend = true, Weight = 0, HP = 900, Defense = 20, WalkSpeed = 6, RunSpeed = 17, Range = 38, TrackSize = 3.2, Loot = { Meat = { 5, 7 } }, Hide = "YetiHide",
			Near = "Spring", Bathes = true, IsFearless = true, StartDistance = 150, Size = 4, HitSize = 5, WarnDistance = 24, Damage = 40, Reach = 9, AttackCooldown = 2.2,
		},
		PolarBear = {
			Name = "거대 백곰", Legend = true, Weight = 0, HP = 700, Defense = 30, WalkSpeed = 5, RunSpeed = 28, Range = 42, TrackSize = 3.2, Loot = { Meat = { 6, 8 } }, Hide = "PolarBearHide",
			IsFearless = true, Size = 5, HitSize = 5, WarnDistance = 28, HuntSpeed = 27, HuntDamage = 100, ChaseSeconds = 30, Damage = 45, Reach = 10, AttackCooldown = 1.2,
			Charge = { Overrun = 18, Rest = 2.5 },
		},
		RainbowWolf = {
			Name = "무지개 늑대", Legend = true, Weight = 0, HP = 380, Defense = 15, WalkSpeed = 7, RunSpeed = 20, Range = 44, TrackSize = 1.9, Loot = { Meat = { 3, 4 } }, Hide = "RainbowWolfHide",
			IsFearless = true, Size = 2, HitSize = 3.5, WarnDistance = 20, HuntSpeed = 26, HuntDamage = 40, ChaseSeconds = 30, Damage = 18, Reach = 6.5, AttackCooldown = 1.2,
		},
		RedNose = { -- 사람을 보면 달아남. 늑대와 곰은 노리지 않음
			Name = "루돌프", Legend = true, Weight = 0, MinDistance = 220, HP = 240, Defense = 10, WalkSpeed = 18, RunSpeed = 66, FleeScale = 3, Range = 115, TrackSize = 1.8, Loot = { Meat = { 4, 6 } }, Hide = "RedNoseHide",
			Size = 1,
		},
	},
}

-- 전설의 동물 (위의 Animals.Kinds 에서 Legend 인 것). 잡으면 보상 상자가 하나 떨어지고, 사람마다 자기 몫이 따로 들어 있어 각자 한 번씩 꺼냄
GameConfig.Legends = {
	RespawnDays = 7,           -- 잡힌 뒤 이만큼 아침이 지나면 다시 생김
	PlayerDistance = 700,      -- 예티 말고는 모든 사람에게서 이만큼은 떨어진 무작위 자리에 생김 (스터드). 예티는 온천 둘레(Spring)
	LegendDistance = 600,      -- 예티 말고는 다른 전설의 동물과 온천(예티가 사는 곳)에서도 이만큼은 떨어져 생김 (스터드)
	GrowthPerKill = 0.2,       -- 잡혔다가 다시 생길 때마다 HP, 공격력, 방어력이 처음 값의 이만큼씩 더해짐 (0.2 = 20%: 1.2배, 1.4배, 1.6배...). 종류마다 따로 세고 새 판이면 처음으로
	DefenseMax = 75,           -- 방어력은 아무리 커져도 여기까지만 (75 = 피해의 75% 를 막음). 100 에 가까우면 잡을 수 없게 됨
	Items = 3,                 -- 상자에 들어 있는 물건의 수. 하나마다 옷, 도구, 기본 요리 가운데 무작위 (같은 물건은 한 번만). 고기와 특수 가죽 1개는 별도
	Tiers = { [1] = 45, [2] = 45, [3] = 10 }, -- 옷과 도구의 등급 비중 (더해서 100 이면 %)
	VanishSeconds = 600,       -- 이 시간이 지나면 물건이 남아 있어도 상자가 사라짐 (초)
	Spring = { 25, 85 },       -- 예티가 생기는 곳: 온천 가운데에서 떨어진 거리 { 최소, 최대 }
	HomeRadius = 110,          -- 예티가 온천 가운데에서 이만큼 벗어나면 돌아감 (스터드)
	BatheEvery = { 90, 180 },  -- 온천욕을 하고 나서 다시 하기까지 (초)
	BatheSeconds = { 35, 60 }, -- 한 번 물에 앉아 있는 시간. 그동안은 맞지 않는 한 사람을 건드리지 않음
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
	GraniteWarmth = 15,        -- 사방이 모두 화강암 벽(문과 창문 포함)인 방의 온도 상승
	StoneWarmth = 10,          -- 사방이 모두 돌벽이나 화강암 벽(문과 창문 포함)인 방의 온도 상승
	WoodWarmth = 5,            -- 사방이 막혔지만 나무벽이 섞인 방의 온도 상승
	HammerWear = 1,            -- 부품 하나를 짓거나 철거할 때 닳는 망치 내구도
	RefundRatio = 2 / 3,       -- 철거하면 돌려받는 재료의 비율 (내림). 바꾸면 BuildUI 와 TutorialSteps 의 "3분의 2" 도 고칠 것
	RemoveHits = 2,            -- 철거하는 데 필요한 망치질 횟수
	RemoveHitSeconds = 0.7,    -- 망치질 한 번에 걸리는 시간 (초)
	MaxPieces = 600,           -- 서버 전체에 지을 수 있는 부품 수
	SecondsPerWood = 80,       -- 벽난로: 나무토막 하나로 타는 시간 (초)
	MaxSeconds = 480,          -- 벽난로에 채울 수 있는 최대 시간 (초)
	FireRadius = 10,           -- 사방이 막히지 않은 곳에서 벽난로의 열기가 닿는 거리 (불이 줄면 좁아짐, Camp.HeatShrink). 막힌 방에서는 방 전체가 따뜻함
}

-- 스킬로 만드는 것 (레벨별 효과는 ReplicatedStorage 의 SkillCatalog)
GameConfig.Camp = {
	Fire = { Wood = 2, Seconds = 240, SecondsPerWood = 120, MaxSeconds = 480, Radius = 11, HeatGain = 4, Cooldown = 3, IgniteSeconds = 5, -- 작은 모닥불. 실패하면 나무토막을 하나만 잃음. IgniteSeconds: 피우는 데 걸리는 시간 (실패하면 Crafting.FailAt 의 자리에서 멈춤)
		-- 꺼진 모닥불: Seconds 동안 검게 탄 채로 남고, Range 안에서 불피우기를 쓰면 새로 만들지 않고 그 불을 다시 피움. Bonus: 이때 더해지는 성공률 (0.2 = 20%)
		Burnt = { Seconds = 120, Range = 8, Bonus = 0.2 }, -- 120초 = 게임 속 두 시간
	},
	-- 불이 다 타 갈수록 열기가 닿는 거리가 좁아짐 (작은 모닥불, 막히지 않은 곳의 벽난로). 남은 시간이 FullSeconds 이상이면 원래 거리, 꺼지기 직전에는 MinScale 배
	HeatShrink = { FullSeconds = 120, MinScale = 0.45 },
	-- 동물추적: 오른쪽 클릭으로 고른 동물(TargetRange 스터드 안)이나, 고르지 않았으면 가장 가까운 동물을 Seconds 초 동안 화살표로 가리킴
	--   레벨마다의 대기 시간, 탐색 범위, 더해지는 정보는 SkillCatalog 의 GetTrackCooldown·GetTrackRange·TrackInfo
	Track = { Seconds = 5, TargetRange = 850 }, -- TargetRange: AnimalSelect 에서 고른 것이 풀리는 거리(820)보다 조금 넓게
}

-- 플레이어 가방 (한 칸에 겹치는 개수는 ReplicatedStorage 의 ItemCatalog 에 있음)
GameConfig.Inventory = {
	Slots = 30,                -- 6 x 5 칸. 구매 아이템(화려한 미끼)은 칸을 차지하지 않음
	UseDistance = 12,          -- 가방에서 나무토막이나 성냥을 사용할 때 불이 이 안에 있어야 함
	Start = { FirstAidKit = 1, Match = 1, FishingRod = 1, Bait = 10, Bullet = 10 }, -- 판을 시작할 때 가방에 들어 있는 아이템 (성냥 1갑은 8회 사용, 낚싯대는 장비 칸 3개가 차 있어 가방에)
	StartBundles = { { "Wood", 200 }, { "Stone", 200 }, { "Branch", 20 }, { "Cloth", 20 } }, -- 시작할 때 주는 건축·제작 재료. 한 칸 최대 개수를 넘어도 한 칸에 모두 담음
}

-- 플레이어의 체형 (BodyService). 어떤 아바타든 이 비율로 맞춤: 작은 머리, 좁고 처진 어깨, 가는 팔다리, 큼직한 발
-- 옷 모델도 이 값으로 만들므로(tools/body_shape.py), 바꾸면 두 도구를 다시 실행하고 glb 를 다시 가져와야 함
GameConfig.Body = {
	IsCustom = true,           -- false 면 모두 아바타의 원래 체형
	Size = {                   -- 부위마다의 { 좌우 폭, 높이, 앞뒤 두께 } (스터드). 네모난 기본 아바타는 머리 1.2, 몸통 2 x 1.6 x 1, 팔다리의 굵기 1
		Head = { 1.08, 1.12, 1.08 },
		UpperTorso = { 0.92, 1.03, 0.5 }, LowerTorso = { 1.0, 0.4, 0.54 },
		UpperArm = { 0.32, 1.06, 0.34 }, LowerArm = { 0.32, 0.94, 0.34 }, Hand = { 0.42, 0.3, 0.34 },
		UpperLeg = { 0.5, 1.26, 0.52 }, LowerLeg = { 0.54, 1.26, 0.56 }, Foot = { 0.62, 0.36, 0.8 },
	},
	NeckLength = 0.1,          -- 몸통과 머리 사이에 보이는 목의 길이 (스터드)
	ShoulderWidth = 0.8,       -- 두 어깨 관절 사이의 거리 (스터드)
	ShoulderIn = 0.4,          -- 팔이 몸통에 붙는 정도 (1 = 어깨 관절 바로 바깥, 작을수록 어깨가 좁아짐)
	ShoulderDown = 0.07,       -- 목에서 어깨 관절까지 내려가는 거리 (스터드). 크면 몸통이 어깨 위로 솟아 보임 (UpperTorso 의 높이와 함께 줄이면 팔의 자리는 그대로임)
	-- 남자를 골랐을 때 달라지는 값 (위의 것은 여자의 체형). 허리가 들어간 정도는 모델에 있음 (tools/body_shape.py 의 _WAIST)
	Male = {
		Size = {
			UpperTorso = { 1.06, 1.03, 0.52 }, UpperArm = { 0.36, 1.06, 0.38 }, LowerArm = { 0.36, 0.94, 0.38 }, Hand = { 0.45, 0.3, 0.36 },
		},
		ShoulderWidth = 0.96,
	},
	ArmTilt = 9,               -- 팔을 몸에서 벌리는 각도 (도). 넓은 골반에 팔이 파묻히지 않게
}

-- 옷의 효과 (옷마다의 능력치는 ReplicatedStorage 의 ClothingCatalog 에 있음)
GameConfig.Clothing = {
	StartTier = 1,             -- 판을 시작할 때 모든 옷 칸에 입고 있는 옷의 등급 (1~5, 0이면 맨몸). 칸마다 3종 중 무작위
	JoinTiers = { { 3, 2 }, { 6, 3 }, { 9, 4 }, { 14, 5 } }, -- 판의 중간에 처음 들어온 사람의 시작 옷: { 버틴 밤 수, 등급 }. 그 밤 수부터 이 등급으로 (StartTier 가 더 높으면 StartTier)
	DegreesPerWarmth = 1,      -- 방한 1마다 버틸 수 있는 온도 (방한 50 이면 영하 50도까지 체온이 줄지 않음)
	WindproofFull = 100,       -- 방풍이 이만큼이면 바람의 영향(추위와 눈보라 속에서 느려지는 것)을 100% 막음. 50 이면 절반
	MaxWindChill = 20,         -- 가장 센 바람(Weather.Kinds 의 Wind 가운데 가장 큰 값)을 하나도 막지 못했을 때 내려가는 체감온도 (도). 바람이 절반이면 추위도 절반
	DefenseMax = 95,           -- 방어력 1마다 동물에게 받는 피해와 다칠 확률을 1% 막음. 방어력은 최대 여기까지만 셈 (95 = 95%)
	-- 바람에 닳는 속도: 바깥에 계속 있을 때 가장 밖에 입은 옷이 다 해지기까지의 날수 (하루 = 낮 + 밤). 다른 날씨는 바람의 세기에 맞춰 그 사이의 값
	--   집과 동굴 안에는 바람이 없어서 닳지 않음. WearDurability: 이 내구도의 옷이 기준 (1등급이 100쯤. 내구도가 두 배인 옷은 두 배 오래 감)
	WearDays = { Clear = 5, Extreme = 2 },
	WearDurability = 100,
	InnerWear = 0.5,           -- 다른 옷 안에 입은 옷이 바람에 닳는 비율 (0.5 = 두 배 오래 감). 무엇이 안쪽인지는 HitAreas 의 순서로 정하고, 다 해진 겉옷은 가려 주지 못함
	HitWear = { 0.5, 1 },      -- 동물에게 맞거나 떨어져 다칠 때 옷이 닳는 내구도: 피해 1마다 { 최소, 최대 } (동물은 방어력으로 막기 전의 피해)
	-- 다칠 때 닳는 곳. Weight: 뽑힐 비중, Slots: 밖에 입은 것부터. 겉옷이 다 해지면 남은 만큼 안쪽 옷이 닳음
	HitAreas = {
		{ Weight = 40, Slots = { "Coat", "Jumper", "Shirt" } },
		{ Weight = 25, Slots = { "OuterPants", "Pants" } },
		{ Weight = 10, Slots = { "Hat" } },
		{ Weight = 5, Slots = { "Face" } },
		{ Weight = 5, Slots = { "Neck" } },
		{ Weight = 7, Slots = { "Gloves" } },
		{ Weight = 8, Slots = { "Shoes", "Socks2", "Socks1" } },
	},
	TierWeights = { 50, 28, 14, 6, 2 }, -- 보관함에서 1~5등급이 나올 비중
}

-- 조준: 왼쪽 버튼을 누르고 있는 동안 겨누고(소총은 조준경) 오른쪽 클릭으로 쏨. 쏴도 조준은 유지되고, 떼면 풀림
GameConfig.Aiming = {
	Seconds = 0.8,             -- 완전히 조준하기까지 걸리는 시간 (초). 그 전에 쏘면 효과도 그만큼만
	MissReduction = 0.6,       -- 완전히 조준하면 빗나갈 확률이 이만큼 줄어듦 (0.6 = 60%)
	WalkScale = 0.5,           -- 조준하는 동안 이동 속도 배율
}

-- 돌 던지기 (H 키나 가방 메뉴). 던진 돌은 사라짐. 명중률은 던지기 스킬 (SkillCatalog 의 GetThrowChance)
GameConfig.Throwing = {
	Range = 60,                -- 닿는 거리 (스터드)
	Damage = 14,               -- 동물에게 주는 피해 (꿩은 한 번, 토끼는 두 번 맞으면 잡힘)
	Cooldown = 1,              -- 던지는 간격 (초)
	Speed = 90,                -- 날아가는 속도 (초당 스터드)
}

-- 손에 드는 장비 (공격력 등 능력치는 ReplicatedStorage 의 GearCatalog 에 있음)
GameConfig.Gear = {
	Start = { Gear1 = "Axe", Gear2 = "Hammer", Gear3 = "Pickaxe" }, -- 판을 시작할 때 장착하고 있는 장비 (장착 칸 = 아이템 Id)
	StartAlways = { Waist1 = "WaistBag", Waist2 = "Holster", Gear4 = "Pistol" }, -- 임무를 하는 사람도 처음부터 장착하고 있는 것 (Gear4 는 홀스터가 있어야 생기는 칸)
	StartHeld = "Gear1",       -- 시작할 때 손에 들고 있는 칸 ("" 이면 빈손)
	Weights = { Torch = 30, Knife = 22, Hammer = 18, Axe = 16, Pickaxe = 14, Pistol = 9, Rifle = 7, Bow = 8, FishingRod = 14 }, -- 보관함에서 장비가 나올 때 어떤 종류인지의 비중
	TierWeights = { 50, 28 },  -- 맵(보관함, 테이블, 바닥)에 나오는 장비의 1, 2등급 비중. 3등급부터는 낚시 상자(Fishing.Chest)에서만 나옴. 숫자를 더 적으면 그 등급까지 나옴
}

-- 나무 베기: 도끼를 손에 들고 나무 앞에서 클릭
GameConfig.Chopping = {
	Range = 7,                 -- 이 거리 안의 나무만 벨 수 있음 (스터드)
	Cooldown = 0.6,            -- 도끼질 간격 (초)
	HitsPerTree = 5,           -- 나무 한 그루를 쓰러뜨리는 횟수
	WoodPerTree = 3,           -- 한 그루에서 얻는 나무토막
	BranchesPerTree = { 2, 3 }, -- 한 그루에서 함께 떨어지는 나뭇가지 { 최소, 최대 }
	WearPerHit = 1,            -- 나무를 한 번 칠 때 닳는 도끼 내구도
}

-- 낚시: 낚싯대를 손에 들고 바닷물이나 얼어붙은 호수·강의 얼음 구멍을 클릭. 구멍은 도끼나 망치로 얼음을 쳐서 뚫음. 레벨별 효과는 ReplicatedStorage 의 SkillCatalog
GameConfig.Fishing = {
	MinRange = 5,              -- 찌를 던지는 가장 가까운 거리 (스터드)
	SeaRange = 34,             -- 바다에서 찌를 던질 수 있는 거리
	IceRange = 13,             -- 얼음 구멍에 찌를 넣을 수 있는 거리
	SeaDrop = 32,              -- 물보다 이만큼 높은 곳까지 (부두와 낮은 바위)
	IceDrop = 9,               -- 얼음은 바로 옆에 서야 함
	HoleHits = 5,              -- 구멍 하나를 뚫으려고 도끼나 망치로 치는 횟수
	HoleWear = 1,              -- 얼음을 한 번 칠 때 닳는 도끼·망치 내구도
	HoleReach = { 4.5, 3.2, 6 }, -- 캐릭터 앞의 이 거리에 있는 얼음을 침 (앞의 값부터 찾음)
	HoleSeconds = 360,         -- 뚫은 구멍이 다시 얼어 막히는 시간. 그 전에는 누구나 쓸 수 있음 (초. 60초를 게임 속 한 시간으로 쳐서 여섯 시간)
	HoleCrackSeconds = 5,      -- 다 뚫지 않고 치다 만 자국이 사라지는 시간. 마지막으로 친 때부터 (초)
	HoleShrinkSeconds = 60,    -- 막히기 전 이 시간 동안 구멍이 서서히 작아짐 (초. 다섯 시간째부터 여섯 시간째까지)
	HoleEndScale = 0.5,        -- 막혀서 사라지기 직전의 크기 (0.5 = 처음의 절반)
	HoleSpacing = 4,           -- 구멍끼리 떨어지는 가장 가까운 거리. 이보다 가까운 곳을 치면 치던 자리를 이어서 침
	BiteSeconds = { 7, 16 },   -- 미끼가 있을 때 입질까지 기다리는 시간 { 최소, 최대 } (레벨이 오르면 짧아짐)
	NoBaitScale = 2,           -- 미끼가 없으면 이만큼 오래 걸림
	Baits = { Sea = { "Shrimp", "Bait", "FancyBait" }, Ice = { "Bait", "FancyBait" } }, -- 물의 종류마다 쓸 수 있는 미끼. 플레이어가 고른 것만 씀
	FancyShrimpChance = 0.01,  -- 민물에서 챌 때마다 고급 새우가 낚일 확률. 가방에 들어가지 않고 화려한 미끼(FancyBait)가 1개 늘어남
	Shrimp = { BigBonus = 0.25, GiantScale = 3 }, -- 민물새우 미끼: 큰 것이 낚일 확률에 더하는 값, 아주 큰 것(IsGiant)의 비중 배율
	Chest = {                  -- 낚시로 건지는 상자 (뽑는 규칙은 ChestLoot). 건질 확률은 SkillCatalog 의 GetFishingChestChance (낚시기술 9레벨부터)
		TestAlways = false,    -- 테스트용: true 면 레벨과 상관없이 챌 때마다 상자가 나옴 (Studio 에서만)
		Items = { 0, 1 },      -- 들어 있는 물건 수 { 최소, 최대 }
		EmptySeaweed = { 1, 3 }, -- 물건이 0개면 대신 들어 있는 해초 수 { 최소, 최대 }
		Tier4Chance = 0.01,    -- 첫 번째 물건이 4등급일 확률
		ToolChance = 0.1,      -- 첫 번째 물건이 도구(종류는 Gear.Weights 의 비중)일 확률. 아니면 옷. 화려한 상자도 같음
		Tiers = { 40, 30, 20 }, -- 4등급이 아닐 때의 1~3등급 비중
		RecipeChance = 0.01,   -- 건져 올린 상자에 다른 물건과 별도로 고급요리의 조리법(ItemCatalog 의 Source = "Fishing" 중 하나)이 더 들어 있을 확률
		OtherTiers = { 60, 40 }, -- 두 번째 물건부터(옷)의 1~2등급 비중. Items 의 최대가 1이면 쓰이지 않음
		-- 화려한 상자: 화려한 미끼로만 건짐 (FancyBait)
		-- 언제나 2등급 이상의 옷이나 도구 1개 + 음식이나 요리 1개
		FancyTier5Chance = 0.01, -- 그 옷이나 도구가 5등급일 확률
		FancyTier4Chance = 0.1, -- 그 옷이나 도구가 4등급일 확률
		FancyTiers = { [2] = 30, [3] = 20 }, -- 4등급도 5등급도 아닐 때의 등급 비중
		FancyRecipeChance = 0.05, -- 위의 두 가지와 별도로 조리법(RecipeChance 와 같은 종류)이 하나 더 들어 있을 확률. 구입 창의 확률표도 이 값을 따름
		FancyDishChance = 0.5, -- 먹을 것이 요리(고급요리를 뺀 요리 전부, 똑같은 확률)일 확률. 아니면 음식(FoodWeights 의 비중)
		VanishSeconds = 120,   -- 두 상자 모두 안에 물건이 남아 있어도 이 시간이 지나면 사라짐 (초. 60초를 게임 속 한 시간으로 쳐서 두 시간)
	},
	HookSeconds = 1.6,         -- 입질이 온 뒤 이 안에 클릭해야 함 (초)
	MoveLimit = 3,             -- 던진 자리에서 이만큼 움직이면 줄을 거둠
	WearPerHook = 1,           -- 물고기를 챌 때마다 닳는 낚싯대 내구도
	-- 물의 종류마다 낚이는 것. 한 번에 하나씩. 먼저 작은 것(Small)과 큰 것(Big) 중에서 정하고(낚시기술 레벨), 그 안에서 Weight 비중으로 고름
	-- Unit: 세는 말 (생략하면 "마리"), IsGiant: 민물새우를 미끼로 쓰면 더 잘 낚이는 아주 큰 물고기
	Fish = {
		Sea = { -- 바다
			Small = { { Id = "Herring", Weight = 65 }, { Id = "Seaweed", Weight = 35, Unit = "줄기" } },
			Big = {
				{ Id = "Cod", Weight = 35 }, { Id = "Octopus", Weight = 22 }, { Id = "Lobster", Weight = 18 }, { Id = "Yellowtail", Weight = 15 },
				{ Id = "Tuna", Weight = 6, IsGiant = true }, { Id = "Marlin", Weight = 4, IsGiant = true },
			},
		},
		Ice = { -- 언 호수와 강 (민물)
			Small = { { Id = "Smelt", Weight = 40 }, { Id = "Crucian", Weight = 25 }, { Id = "Shrimp", Weight = 35 } },
			Big = { { Id = "Trout", Weight = 45 }, { Id = "Carp", Weight = 30 }, { Id = "Eel", Weight = 25 } },
		},
	},
}
-- 맵 에디터로 만든 물(Pond)도 민물이라 언 호수와 똑같음. 얼지 않아서 구멍은 필요 없음
GameConfig.Fishing.Baits.Pond = GameConfig.Fishing.Baits.Ice
GameConfig.Fishing.Fish.Pond = GameConfig.Fishing.Fish.Ice

-- 화려한 미끼: Robux 로 사는 개발자 상품. 달고 낚으면 반드시 화려한 상자가 나옴 (BaitService)
GameConfig.FancyBait = {
	ProductId = 0,             -- Creator Hub 에서 만든 개발자 상품의 번호. 0 이면 실제 게임에서는 팔지 않고, Studio 에서는 테스트용으로 공짜로 받음
	Amount = 5,                -- 한 번 살 때 받는 개수
}

-- 유료 꾸미기 옷: 세트마다 게임패스 하나 (StyleService). 겉모습만 바뀌고 능력치는 그대로. 목록은 StyleCatalog
GameConfig.Styles = {
	IsFree = true,             -- 켜면 모든 세트를 무료로 받음 (실제 게임에서도). 끄면 아래의 게임패스로 팔고, 무료로 받았던 세트는 사야 다시 입을 수 있음
	-- Creator Hub 에서 만든 게임패스의 번호. 0 이면 실제 게임에서는 팔지 않고, Studio 에서는 테스트용으로 공짜로 받음. 가격은 Creator Hub 에서 정함
	Passes = {
		S01 = 0, S02 = 0, S03 = 0, S04 = 0, S05 = 0, S06 = 0, S07 = 0, S08 = 0, S09 = 0, S10 = 0, -- 스트리트
		P01 = 0, P02 = 0, P03 = 0, P04 = 0, P05 = 0, P06 = 0, P07 = 0, P08 = 0, -- 핑크
		J01 = 0, J02 = 0, J03 = 0, J04 = 0, J05 = 0, J06 = 0, -- 광대 (J04~J06 은 남자용 디자인. 누구나 입을 수 있음)
		W02 = 0, W03 = 0, W04 = 0, W05 = 0, W06 = 0, -- 날개 (W01 은 누구에게나 무료. StyleCatalog 의 IsFree)
		A02 = 0, A03 = 0, A04 = 0, A05 = 0, A06 = 0, -- 오로라 (A01 은 누구에게나 무료)
	} :: { [string]: number },
	SaveDelay = 5,             -- 갈아입은 것을 모아서 저장하는 시간 (초)
	RecheckSeconds = 30,       -- 상점을 열 때 산 세트를 다시 확인하는 간격 (초)
	VerifyTries = 8,           -- 결제한 뒤 2초마다 이만큼 확인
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
	MinHunger = 20,            -- 깨어난 뒤 최소 포만감 (Health.HungryBelow 보다 커야 함)
	-- 심폐소생술을 못 받거나 전원이 기절하면 마지막으로 누운 침대 옆(누운 적이 없으면 시작 지점)에서 깨어나고, 장착한 것 말고 가방에 든 것을 모두 잃음
	WakeAtBed = true,          -- false 면 예전처럼 그 판에는 못 깨어나고, 전원이 기절하면 새 판
	WipeSeconds = 5,           -- 전원이 기절하면 살려 줄 사람이 없으므로 이만큼만 기다림 (초)
	Wake = { Health = 50, MinWarmth = 70, MinHunger = 50, MinStamina = 50 }, -- 그렇게 깨어났을 때의 HP 와, 체온·포만감·기력의 최소값
}

GameConfig.World = {
	Size = 4600,               -- 지형을 만드는 한 변 길이. 섬과 그 둘레의 바다가 들어감
	Center = { X = 116, Z = -1900 }, -- 섬의 가운데. 비행기는 항상 (0, 0)이고, 여기서는 남쪽(+Z) 해변 근처·등대 옆에 있게 됨 (4 의 배수로)
	Coast = {                  -- 섬의 해안선
		Distance = 2080,       -- 섬 가운데에서 해안까지의 대략적인 거리 
		Bay = 210,             -- 만과 곶이 들쭉날쭉한 정도 (키우면 Size 밖으로 나가 잘릴 수 있음)
		Ankle = 0.8,           -- 사람이 들어갈 수 있는 바닷물의 깊이 (발목). 이보다 깊어지는 곳에 보이지 않는 벽(SeaWall)이 있음
		Shore = 90,            -- 해안에서 이만큼 안쪽부터 땅이 바다 높이로 낮아짐
	},
	TreelessShore = 250,       -- 해안에서 이만큼 안쪽까지는 숲도 나무도 없음
	SeaWidth = 1024,           -- Size 바깥으로 더 펼쳐지는 바다의 너비 (1024 의 배수가 알맞음)
	Forests = {                -- 나무는 숲을 이루고, 숲 자리는 서버를 켤 때마다 달라짐
		Count = 26,
		Near = 3,              -- 이 가운데 비행기 근처(NearDistance 안)에 생기는 숲의 수. 나머지는 섬 전체에 고르게
		NearDistance = 450,
		Trees = { 14, 27 },    -- 숲 하나의 나무 수 { 최소, 최대 }
		Radius = { 35, 65 },   -- 숲의 반지름
		Spacing = 7,           -- 나무 사이의 최소 거리
		ConiferChance = 0.35,  -- 자동 배치에서 숲이 눈 덮인 침엽수 숲이 될 확률 (맵 에디터로 저장한 맵에서는 쓰지 않음)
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
	LoneTrees = 28,            -- 숲 밖에 1~2그루씩 따로 서 있는 자리 수
}

-- 지형: 산·언덕·강·호수·분지 (동굴은 맵 에디터로 놓음. GameConfig.Terrain.Cave). (비행기가 (0, 0). 단위: 스터드)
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
	Mountains = {              -- 비탈 위의 낮고 둥근 산. Height 는 땅에서 잰 높이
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
	ShoreAngle = 40,           -- 물이나 얼음과 땅이 만나는 곳의 비탈 각도 (도). 강과 호수, 맵 에디터로 그리는 물에 모두 쓰임
	Bank = {                   -- 얼어붙은 강과 호수의 물가 (저장된 맵이 있을 때 바꾸면 물가의 집이나 가구가 뜨거나 묻힐 수 있음)
		Drop = 3,              -- 얼음은 물가의 땅보다 적어도 이만큼 낮음 (스터드)
		Lip = 5,               -- 얼음에서 이 높이까지는 ShoreAngle 각도로 올라가고, 그 위부터 완만해짐
		Slope = 5,             -- 완만한 비탈의 너비가 땅과 얼음의 높이 차이의 몇 배인지. 클수록 완만함
		MaxWidth = 240,        -- 비탈의 가장 넓은 너비
	},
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
	HeatGain = 5,              -- 초당 오르는 체온
	SoakSeconds = 120,         -- 마른 옷이 다 젖기까지 머무는 시간 (초)
	DampWarmthLoss = 0.5,      -- 다 젖었을 때 줄어드는 옷의 방한 (0.5 = 절반)
	DrySeconds = 180,          -- 다 젖은 옷이 온천 밖에서 마르는 시간 (초)
	FireDryScale = 3,          -- 모닥불·난로 곁에서는 이만큼 빨리 마름
	DizzyFrom = 50,            -- 젖은 정도가 이 값을 넘도록 머물면 어지러워짐 (SoakSeconds 가 120 이면 60초)
	DizzyHungerScale = 3,      -- 어지러운 동안 포만감이 줄어드는 배율
}

-- 마을: 부서진 집(Houses 채)이 가운데를 바라보며 둥글게 모여 있음. 한 채뿐이면 외딴집
-- 자리를 바꿀 때는 두 강과 100 스터드 넘게 떨어뜨리기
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

-- 집: 걸어서 바로 들어감. 온전한 집은 맵 에디터로만 놓음. 난로와 떼어 낼 수 있는 창문·가구가 있음
GameConfig.Houses = {
	Scale = 1.3,               -- 집 크기 배율 (1 = 가로 18, 벽 높이 9, 세로 16 스터드). 가구와 창문 크기는 그대로. 1.5 까지 권장
	WarmthBonus = 5,           -- 부서진 집은 불을 안 피워도 안쪽이 바깥보다 이만큼 따뜻함 (도)
	WholeWarmthBonus = 10,     -- 부서지지 않은 온전한 집은 이만큼
	StoveHeatGain = 3,         -- 불 켜진 난로가 초당 올려 주는 체온
	StoveSecondsPerWood = 60,  -- 나무토막 하나로 타는 시간 (초). 처음에는 모두 꺼져 있음
	StoveMaxSeconds = 240,     -- 난로에 채울 수 있는 최대 시간 (초)
	StoveIgnite = { Wood = 1, Bonus = 0.2 }, -- 꺼진 난로는 불피우기 스킬로 피움. Wood: 필요한 나무토막(미리 넣어 둔 것은 뺌), Bonus: 더해지는 성공률 (0.2 = 20%). 걸리는 시간은 모닥불과 같음 (Camp.Fire.IgniteSeconds)
}

-- 해변의 부서진 시설과 그 주위의 주거용 컨테이너 (등대를 뺀 자리마다 3채)
GameConfig.Coast = {
	HomeWarmth = 7,            -- 불을 안 피워도 컨테이너 안은 바깥보다 이만큼 따뜻함 (도)
	OfficeWarmth = 5,          -- 등대 밑 사무실 안은 바깥보다 이만큼 따뜻함 (부서진 집과 같음)
	Radius = 66,               -- 평평하게 고르는 땅의 반지름
	Inland = 85,               -- 시설 가운데가 해안선에서 안쪽으로 들어온 거리
	BonusAmount = { 1, 2 },    -- 공장 보관함에 더 들어가는 아이템 수 (통조림 공장은 통조림, 생선 공장은 고철)
	Sites = {                  -- Angle: 섬 가운데에서 본 방향 (도, 0 = +X, 90 = +Z). 산과 강을 피해 고른 자리
		{ Kind = "Cannery", Angle = 18 },
		{ Kind = "Lighthouse", Angle = 99, Height = 26 }, -- Height: 땅을 이만큼 높여 언덕 위에 세움. 바다 쪽은 바위 절벽이 됨
		{ Kind = "Homes", Angle = 124 }, -- 등대지기 집과 컨테이너만 모여 있는 자리
		{ Kind = "Fish", Angle = 243 },
	},
}

-- 통조림 공장에 남은 통조림과 도끼로 부수는 나무 궤짝. 새 판마다 다시 채워짐
GameConfig.Cannery = {
	BeltCans = 7,              -- 벨트 위에 놓이는 통조림 수
	FloorCans = 13,            -- 바닥에 흩어진 통조림 수
	CrateHits = 3,             -- 궤짝 하나를 부수는 도끼질 횟수
	CrateRange = 7,            -- 이 거리 안의 궤짝만 칠 수 있음 (스터드)
	CansPerCrate = { 3, 5 },   -- 궤짝 하나에서 떨어지는 통조림 { 최소, 최대 }
}

-- 집에서 떼어 옮기는 창문과 가구
GameConfig.Props = {
	Hits = 2,                  -- 창문을 떼어 내는 데 필요한 망치질 횟수
	HitSeconds = 0.7,          -- 망치질 한 번에 걸리는 시간 (초)
	HoldSeconds = 0.3,         -- G 를 누르고 있어야 하는 시간 (초)
	-- 건물 안의 가구는 새 판마다 자리마다 이 확률로만 나옴 (0~1. 1 이면 항상). 창문, 맵 에디터로 건물 밖에 놓은 가구, 꼭 들어가는 물건이 정해진 보관함은 늘 나옴
	Chance = { Cabinet = 0.8, Drawers = 0.8, Chest = 0.8, Bed = 0.7, Table = 0.7, Chair = 0.6 },
	Swap = { "Cabinet", "Drawers", "Chest" }, -- 이 가구의 자리에는 이 가운데 하나가 무작위로 나옴
}

-- 건조대: 힘줄·고기·생선·가죽을 걸어 두면 마름 (DryingService. 무엇이 되는지는 ItemCatalog 의 DriesTo. 칸 수는 Containers.Kinds.DryingRack)
GameConfig.Drying = {
	Days = { Sinew = 3, Meat = 3, Fish = 2, Hide = 5 }, -- 다 마를 때까지 지나야 하는 아침의 수
}

-- 제작으로 만드는 썰매 (칸 수는 Containers.Kinds.Sled)
GameConfig.Sled = {
	RopeLength = 6.5,          -- 끄는 사람과 썰매 가운데의 거리 (스터드)
	Max = 10,                  -- 서버 전체에 있을 수 있는 썰매 수
}

-- 판을 시작할 때의 추락 장면 (클라이언트의 OpeningUI). 각자의 화면에만 거센 눈보라가 보이고 실제 날씨는 바뀌지 않음
GameConfig.Opening = {
	Enabled = true,            -- false 면 실제 게임에서도 추락 장면 없이 바로 시작
	ShowInStudio = false,      -- Studio 의 Play 에서도 보여 줄지. false 면 테스트할 때는 안내 없이 바로 시작 (실제 게임에는 영향 없음)
	MessageSeconds = 10,       -- 다른 UI 를 감추고 안내를 보여 주는 시간
	FadeSeconds = 12,          -- 그 뒤 눈보라가 서서히 약해지는 시간
}

-- 임무 (튜토리얼): 첫날에 시작한 사람이 한 명씩 따로 진행. 순서와 문구, 보상은 ReplicatedStorage 의 TutorialSteps, 판정은 TutorialService
GameConfig.Tutorial = {
	Enabled = true,            -- (Skip 이 false 일 때) false 면 임무 없이 Gear.Start 와 Inventory.Start, StartBundles 의 물건을 모두 가지고 시작
	SaveFinished = false,      -- 임무를 마친 기록을 계정에 저장해 다음부터 나오지 않게 할지. 지금은 꺼 둠 (false 면 서버를 새로 들어올 때마다 다시 나옴)
	SaveInStudio = false,      -- Studio 에서도 마친 기록을 저장하고 읽을지. false 면 Play 할 때마다 임무가 나와서 테스트하기 좋음
	CanChooseStart = true,     -- 임무 1의 시작 패널에서 몇 번째 임무부터 할지 고를 수 있게 할지. 앞 임무는 마친 것으로 하고 보상을 받음
	Skip = true,               -- 모두 임무를 건너뛰고, 원래의 시작 물건(옷, 장비, 가방 속 물건) 없이 임무에서 얻는 것만 가지고 시작 (중간 참가도 같음). false 면 임무를 함
	SkipClothes = { "Shirt", "Pants", "Socks1", "Shoes" }, -- (Skip 일 때) 임무에서 얻는 옷 말고도 입고 시작하는 칸. 1등급 3종 중 무작위
	SkipBundles = { { "Wood", 100 } }, -- (Skip 일 때) 시작할 때 더 주는 재료. 한 칸 최대 개수를 넘어도 한 칸에 모두 담음. 안 주려면 {}
	StudioMission = 1,         -- 테스트용 (Studio 에서만): 이 번호의 임무부터 시작. 앞 임무의 보상은 받은 상태로 시작함
	Start = {                  -- 추락 직후의 상태. 골절된 채로 시작함
		HP = 50, Hunger = 60,
		Items = { FirstAidKit = 1, FishingRod = 1, Bait = 10, Pickaxe = 1, Bullet = 10 }, -- 가방에 든 것 (임무 1에 쓰는 구급상자와 낚시 도구, 곡괭이, 권총의 총알). 부목의 천은 임무 1의 보상이고 나뭇가지는 직접 주움
		NoClothes = { "Hat", "Gloves", "Jumper" }, -- 이 칸은 비워 두고, 아래의 내 여행가방에 넣어 둠
	},
	SuitcaseTier = 1,          -- 내 여행가방에 든 옷의 등급
	FeedWood = 1,              -- 기력 임무에서 나무를 벤 뒤 모닥불에 넣을 나무토막
	FireSeconds = 600,         -- 불 임무에서 피운 모닥불과 기력 임무에서 나무토막을 넣은 모닥불은 다음 임무까지 쓸 수 있게 이만큼 탐 (초)
	ChopStamina = 55,          -- 임무에서 나무를 쓰러뜨리면 기력이 여기까지 내려감 (줄어든 기력을 보여 주기 위해)
	RestGain = 15,             -- 불 앞에서 쉬어 이만큼 회복하면 휴식 임무 완료
	PheasantFeathers = 5,      -- 활 만들기 임무 중에 잡은 꿩에서 항상 나오는 깃털 (화살 하나에 1개)
	Arrows = 5,                -- 토끼 사냥 중 화살이 떨어지면 다시 주는 개수
	GiveSeconds = 15,          -- 임무에 꼭 필요한 물건을 잃었을 때 다시 주는 간격 (초)
	SearchRange = 110,         -- 필요한 재료가 이 거리 안에 모자라면
	PlaceRange = { 25, 55 },   -- 이만큼 떨어진 곳에 새로 놓음 (스터드)
	-- 임무용 동물. 가까이에 없으면 Range { 최소, 최대 } 만큼 떨어진 곳에 한 마리가 생김. Alert: 사람을 알아채는 거리 (짧을수록 잡기 쉬움. 생략하면 원래대로)
	Animals = {
		Pheasant = { Range = { 35, 60 }, Alert = 12 },
		Rabbit = { Range = { 35, 60 }, Alert = 14 },
	},
	AnimalSearch = 200,        -- 이 거리 안에 있으면 새로 만들지 않음
}

-- 집 안의 수납 가구와 비행기 옆의 내 여행가방. 새 판이 시작될 때 모두 Loot 규칙으로 채워짐
GameConfig.Containers = {
	Suitcases = {              -- 비행기 주변의 내 여행가방 자리: 임무를 하는 사람마다 하나씩 (Turn: 돌아간 각도)
		{ X = -10, Z = 4, Turn = 35 },
		{ X = 25, Z = 10, Turn = -70 },
		{ X = -20, Z = -36, Turn = 160 },
		{ X = 21, Z = 38, Turn = 100 },
	},
	Loot = {
		MaxItems = 3,          -- 보관함 하나에 처음 들어 있는 물건의 최대 개수 (종류가 달라도 모두 합쳐서)
		Bundles = { Bullet = true, Arrow = true }, -- 여러 개가 한 묶음인 것. 위의 개수를 셀 때 몇 개든 1개로 침
		-- 새 판마다 맵의 보관함 전체에 적어도 이만큼은 있음 (장비는 등급을 합쳐서, 화살은 묶음 수). 무작위로 뽑은 것이 모자라면 자리가 있는 보관함에 더 넣음
		AtLeast = { Pickaxe = 5, Bow = 5, Rifle = 5, Pistol = 5, FishingRod = 5, Arrow = 5 },
		OnlyOne = { Clothes = true, Gear = true, CookTool = true, Waist = true, SewingKit = true }, -- 도구와 옷: 보관함이나 테이블 하나에 이 가운데 하나만 나옴 (이름은 아래 Weights 의 종류)
		Kinds = { 0, 1 },      -- 보관함 하나에 들어가는 아이템 종류 수 { 최소, 최대 }
		RuinKinds = { 0, 2 },  -- 부서진 집에 있는 가구. 비어 있을 수도 있지만 조금 더 많이 들어 있음
		Amount = { 1, 3 },     -- 종류마다 개수 { 최소, 최대 } (옷과 장비는 항상 1개)
		AmountByItem = {       -- 개수를 따로 정한 아이템
			Bullet = { 1, 10 },
			Arrow = { 3, 8 },
			Match = { 1, 1 },
			Bandage = { 1, 2 },
			Splint = { 1, 1 },
			Disinfectant = { 1, 2 },
			Antibiotic = { 1, 2 },
			VitaminCapsule = { 1, 2 },
			FirstAidKit = { 1, 1 },
			Pot = { 1, 1 },
			FryingPan = { 1, 1 },
			WaistBag = { 1, 1 },
			Holster = { 1, 1 },
			SewingKit = { 1, 1 },
		},
		Weights = { Food = 30, Clothes = 40, Gear = 20, Cloth = 25, Scrap = 12, Bullet = 20, Arrow = 10, Match = 10, Medicine = 18, CookTool = 8, Waist = 5, SewingKit = 6 }, -- 무엇이 나올지의 비중. 나무토막은 일부러 뺌: 숲과 설원, 장작더미에서만 나옴 (옷의 등급은 Clothing.TierWeights, 장비 종류는 Gear.Weights, 음식 종류는 FoodWeights)
		MedicineWeights = { Bandage = 40, Disinfectant = 35, Splint = 25, Antibiotic = 30, VitaminCapsule = 20, FirstAidKit = 10 }, -- 치료 도구(Medicine)가 나올 때 어떤 것인지의 비중
		CookToolWeights = { Pot = 50, FryingPan = 50 }, -- 요리 도구(CookTool)가 나올 때
		WaistWeights = { WaistBag = 50, Holster = 50 }, -- 허리에 차는 것(Waist)이 나올 때
	},
	UseDistance = 12,          -- 이 거리 안에서만 꺼내고 넣을 수 있음 (스터드)
	Kinds = {                  -- Capacity: 격자 칸 수, Clothes: Loot 와 별도로 반드시 들어가는 옷 수 { 최소, 최대 }
		Cabinet = { Name = "캐비닛", Capacity = 12 },
		Drawers = { Name = "서랍장", Capacity = 8 },
		Suitcase = { Name = "여행가방", Capacity = 8, Scale = 1.5, --[[ 모양의 크기 배율 ]] Clothes = { 1, 1 } },
		MySuitcase = { Name = "내 여행가방", Capacity = 8, Scale = 1.5 }, -- 임무를 하는 사람마다 하나. 주인만 열 수 있음 (TutorialService)
		Chest = { Name = "상자", Capacity = 16 },
		-- 야외시설 (FacilityService). Only: 무작위 물건 대신 늘 이것만 들어감 { 최소, 최대 개수 }
		-- OnlyRecipes: 다른 물건 없이 고급요리의 조리법만 들어감. 섬에서 찾는 6종(ItemCatalog 의 Source = "World")이 새 판마다 이런 보관함들에 종류마다 하나씩 나뉘어 들어가고, 남는 곳은 비어 있음
		OutdoorBox = { Name = "야외 보관함", Capacity = 12 },
		ToolShed = { Name = "공구 창고", Capacity = 16 },
		WoodPile = { Name = "장작더미", Capacity = 4, Only = { Id = "Wood", Amount = { 1, 3 } } },
		Mailbox = { Name = "우체통", Capacity = 4, OnlyRecipes = true },
		TrashCan = { Name = "쓰레기통", Capacity = 4 },
		Barrel = { Name = "드럼통", Capacity = 6 },
		DogHouse = { Name = "개집", Capacity = 4 },
		FishedChest = { Name = "건져 올린 상자", Capacity = 4 }, -- 낚시로 건짐 (Fishing.Chest). 다 꺼내거나 시간이 지나면 사라짐
		FancyChest = { Name = "화려한 상자", Capacity = 4 }, -- 화려한 미끼로 건짐. 다 꺼내거나 시간이 지나면 사라짐
		LegendChest = { Name = "전설의 상자", Capacity = 12, Scale = 1.6 }, -- 전설의 동물이 떨어뜨림 (Legends). 칸은 사람마다 따로 있음
		Sled = { Name = "썰매", Capacity = 4, StackScale = 1 }, -- 제작으로 만듦. 아이템과 떼어 온 창문·가구를 실음 (가구는 한 칸에 하나)
		DryingRack = { Name = "건조대", Capacity = 12 }, -- 제작으로 만듦 (4칸씩 3줄). 말릴 수 있는 것만, 한 칸에 하나씩 걸림. 칸을 바꾸면 ContainerBuilder 의 끈 자리도
		SharedChest = { Name = "공용상자", Capacity = 20, StackScale = 10 }, -- 건축으로 만듦. 건축 재료와 떼어 온 창문·가구만 들어가고, StackScale: 한 칸에 가방의 몇 배까지 겹치는지 (나무토막 50, 돌 100, 창문과 가구 10)
	},
}

-- 테이블 위와 집 바닥에 놓이는 물건 (LooseItems). 새 판마다 새로 놓음
GameConfig.LooseItems = {
	Amount = { 1, 2 },         -- 테이블 하나, 집(컨테이너) 바닥 하나마다 놓이는 물건 수 { 최소, 최대 }
	OutdoorChance = 0.25,      -- 야외 테이블(맵 에디터의 야외시설) 위에 물건이 놓일 확률 (0~1)
	AmountByItem = { Bullet = { 2, 5 } }, -- 물건 하나가 여러 개의 묶음인 것. 없으면 1개
	-- Weights: 무엇이 나올지의 비중. Gear 는 GearWeights 의 종류(등급은 Gear.TierWeights), Food 는 FoodWeights, Medicine 과 CookTool 은 Containers.Loot 의 비중
	Table = {                  -- 테이블 위: 쓰다 둔 도구, 먹을 것, 살림살이
		Weights = { Gear = 35, Food = 30, Medicine = 10, CookTool = 8, Match = 8, SewingKit = 5, Cloth = 4 },
		GearWeights = { Knife = 35, Hammer = 30, Axe = 20, Torch = 15 }, -- 테이블(4 x 4)보다 긴 낚싯대와 곡괭이는 뺌
	},
	Floor = {                  -- 바닥: 부서지고 떨어진 것 (집 안이라 나무토막은 나오지 않음)
		Weights = { Branch = 18, Cloth = 18, Scrap = 14, Food = 14, Bullet = 6, Gear = 4 },
		GearWeights = { Torch = 50, Hammer = 25, Axe = 25 },
	},
}

-- 맵 에디터로 놓는 밭과 풀밭
GameConfig.Fields = {
	MaxRadius = 150, -- 가운데에서 꼭짓점까지의 가장 먼 거리 (스터드)
	MinArea = 60,    -- 가장 작은 넓이 (제곱 스터드)
	-- 작물마다의 간격 (스터드). Spacing: 이랑을 따라 포기 사이, Row: 이랑 사이. 줄이면 포기가 많아지고 느려짐
	-- Yield: 익은 한 포기에 달리는 개수 { 최소, 최대 }. 거두면 그만큼 얻음
	Crops = {
		Corn = { Spacing = 7.5, Row = 9, Yield = { 1, 2 } },
		Potato = { Spacing = 6.5, Row = 9, Yield = { 1, 3 } },
		Carrot = { Spacing = 4.75, Row = 9, Yield = { 1, 1 } },
	},
	EmptyChance = 0.07,   -- 드문드문 비어 있는 자리의 비율
	MaxCrops = 500,       -- 밭 하나의 최대 포기 수. 넓은 밭은 이 수에 맞춰 포기 사이를 넓힘
	RipeEvery = 5,        -- 이만큼의 포기 가운데 하나만 익어서 거둘 수 있음 (1 이면 모두). 나머지는 시든 풍경
	HarvestSeconds = 0.8, -- 한 포기를 거두는 데 걸리는 시간 (초)
	RegrowDays = 3,       -- 거둔 자리에 이만큼의 아침이 지나면 다시 자람. 새 판에는 모두 다시 자람
	-- 마른풀밭에 나는 괴혈초. 풀밭 하나마다 Count { 최소, 최대 } 포기가 무작위 자리에 나고, 캔 것은 RegrowDays 만큼 아침이 지나면 새 자리에 다시 남
	Herb = { Id = "ScurvyGrass", Count = { 3, 5 }, RegrowDays = 7 },
}

-- 맵 에디터의 "지형" 탭으로 바꾸는 땅. 종류를 더하면 클라이언트 MapEditor 의 KINDS 에도 한 줄 더할 것
GameConfig.Terrain = {
	-- 바닥 재질만 바꾸는 종류. Color: 그 재질의 색 (섬 전체의 같은 재질에 함께 적용됨. 없으면 LandscapeBuilder 가 정한 색 그대로)
	Floors = {
		FloorStone = { Material = Enum.Material.Cobblestone, Color = Color3.fromRGB(122, 126, 134) }, -- 돌바닥
		FloorConcrete = { Material = Enum.Material.Concrete, Color = Color3.fromRGB(142, 145, 148) },
		FloorAsphalt = { Material = Enum.Material.Asphalt, Color = Color3.fromRGB(62, 65, 72) },
		FloorBrick = { Material = Enum.Material.Brick, Color = Color3.fromRGB(128, 74, 62) },
		FloorWood = { Material = Enum.Material.WoodPlanks, Color = Color3.fromRGB(122, 92, 66) },
		FloorSand = { Material = Enum.Material.Sand, Color = Color3.fromRGB(186, 170, 138) },
		FloorSoil = { Material = Enum.Material.Ground },
		FloorRock = { Material = Enum.Material.Rock },
		FloorSnow = { Material = Enum.Material.Snow }, -- 바위가 드러난 곳이나 다른 바닥 위를 다시 눈으로 덮을 때
	},
	Water = {
		Drop = 2,              -- 수면이 둘레의 가장 낮은 땅보다 적어도 이만큼 낮음 (수면은 지형 칸 4 스터드의 경계에 맞춰지므로 실제로는 여기서 4 까지 더 낮을 수 있음)
		Depth = 8,             -- 물의 깊이 (스터드. 좁은 영역은 더 얕아짐). 물가의 각도는 Landscape.ShoreAngle
		Edge = 36,             -- 물가의 비탈이 차지할 수 있는 가장 넓은 너비. 이보다 좁은 영역은 각도가 더 가팔라질 수 있음
		MinInner = 8,          -- 영역 안에 들어가는 원의 반지름이 이보다 작으면 놓을 수 없음
		MaxSlope = 20,         -- 물가의 높이 차이가 이보다 크면 놓을 수 없음 (수면은 가장 낮은 물가에 맞춰 평평함)
	},
	Cliff = {
		-- 섬 가운데 쪽 테두리가 절벽 위, 바깥쪽 테두리가 절벽 아래
		Height = 24,           -- 절벽의 가장 낮은 높이. 비탈이 이보다 가파르면 높은 쪽 땅을 그대로 잇고, 모자라면 위쪽 땅이 이만큼 되도록 올라옴
		BackSlope = 5,         -- 올라온 땅이 절벽 뒤로 완만하게 이어지는 너비 (올라온 높이의 몇 배. 클수록 완만하지만 넓은 땅이 바뀜)
		Fade = 80,             -- 올라온 절벽이 양 끝에서 서서히 낮아지는 길이
		Edge = 6,              -- 절벽 면의 너비 (작을수록 가파름)
		MinInner = 6,
	},
	RockMountain = {           -- 바위산: 그린 모양 전체가 원래 땅보다 솟음. 둘레는 모두 바위 면
		Height = 24,           -- 솟는 높이. 바위산끼리 겹쳐 그리면 그만큼 더 높아짐
		Edge = 6,              -- 둘레의 바위 면의 너비 (작을수록 가파름)
		MinInner = 6,
	},
	Cave = {                   -- 동굴: 입구와 다각형 동굴을 따로 놓으면 가까운 것끼리 길로 이어짐. 바닥은 입구의 높이와 같음
		RoomHeight = 26,       -- 동굴 가운데의 천장 높이. 위를 덮은 땅이 모자라면 그만큼 낮아짐
		TunnelHeight = 15,     -- 입구와 길의 천장 높이
		TunnelRadius = 9,      -- 입구와 길의 너비의 절반
		Edge = 10,             -- 동굴의 벽에서 천장이 다 높아지기까지의 너비
		MinInner = 8,          -- 영역 안에 들어가는 원의 반지름이 이보다 작으면 놓을 수 없음
		Roof = 6,              -- 천장 위에 남겨 두는 땅의 두께
		MinHeight = 8,         -- 천장이 이보다 낮아지는 곳으로는 길을 잇지 않음 (Roof 와 더한 만큼의 땅이 동굴 바닥 위에 있어야 함)
		MouthDepth = 14,       -- 입구만 놓았을 때 비탈이나 절벽을 파낸 깊이
		MouthReach = 60,       -- 입구에서 안쪽으로 이 거리 안에 땅이 충분히 높아져야 놓을 수 있음 (평지에는 놓을 수 없음)
		MouthSpacing = 26,     -- 입구 사이의 최소 거리
		LinkDistance = 200,    -- 입구와 동굴이 저절로 이어지는 가장 먼 거리
		DarkDistance = 45,     -- 입구에서 이만큼(스터드) 들어가면 불빛 없이는 아무것도 보이지 않음. 들어갈수록 서서히 어두워짐
		MaxSlope = 0.5,        -- 입구와 동굴의 높이가 다를 때 잇는 길의 가장 가파른 경사
	},
}

-- 지금 스테이지의 이름. 맵 에디터로 저장한 배치를 스테이지마다 따로 둠 (MapLayouts 폴더의 파일 이름, 영어로)
GameConfig.Stage = "Island"

-- 수정 광석: 동굴의 조명 (CrystalShape). 저절로 놓이지 않고, 맵 에디터의 지형 탭에서 직접 놓음
GameConfig.CaveCrystal = {
	Color = Color3.fromRGB(120, 215, 255),    -- 빛과 수정의 밝은 색
	DeepColor = Color3.fromRGB(70, 140, 255), -- 수정의 짙은 색. 기둥마다 두 색 사이에서 고름
	Range = 40,            -- 빛이 닿는 거리 (스터드)
	Brightness = 1.6,
	-- 곡괭이나 망치로 깨면 수정 조각(CrystalShard)이 1개 나옴. 깨진 수정은 새 판에 다시 생김
	Hits = 5,              -- 깨질 때까지 치는 횟수 (도구의 효율이 높으면 줄어듦)
	HitRange = 7.5,        -- 수정의 가운데까지 이 거리 안이어야 칠 수 있음 (스터드)
	WearPerHit = 1,        -- 한 번 칠 때 닳는 도구의 내구도
}

-- 벽 조명: 수정 조각으로 만들어, 플레이어가 지은 집의 벽에 설치함 (BuildService 의 WallLamp). 꺼지지 않음
GameConfig.WallLamp = {
	Range = 22,            -- 빛이 닿는 거리 (스터드). 한 칸의 너비는 12
	Brightness = 1.3,
}

-- 야외시설 (FacilityService)
GameConfig.Facilities = {
	-- FacilityShapes 의 모양을 이만큼 키움 (1 = 그대로, 적지 않은 것도 1). 캐릭터의 어깨가 4 스터드라 실제 물건보다 넉넉하게. 바꾸면 이미 놓은 것도 함께 바뀜
	Scale = {
		Swing = 1.5, Slide = 1.6, Seesaw = 1.5,
		PicnicTable = 1.4, OutdoorChair = 1.35, Bench = 1.35,
		SignStop = 1.25, SignYield = 1.25, SignSpeed = 1.25, SignNoEntry = 1.25, SignCurve = 1.25, SignSlippery = 1.25, SignAnimal = 1.25,
		SignVillage = 1.3, SignBeach = 1.3,
		OutdoorBox = 1.3, ToolShed = 1.25, WoodPile = 1.3, Mailbox = 1.3, TrashCan = 1.3, Barrel = 1.25, DogHouse = 1.25,
		StreetLamp = 1.25, UtilityPole = 1.15, Well = 1.35, BusStop = 1.4, TrafficCone = 1.25, Barricade = 1.25,
	},
}

-- 맵 에디터 (Studio 에서만. M 키). 저장한 배치는 MapLayout
GameConfig.MapEditor = {
	MapCells = 460,            -- 지도 그림의 한 변 칸 수 (클수록 자세하지만 처음 열 때 오래 걸림. 1024 까지)
	PadRadius = { House = 17, WholeHouse = 17, Home = 13 }, -- 건물을 옮긴 자리에서 평평하게 고르는 땅의 반지름 (부서진 집, 온전한 집, 주거용 컨테이너)
	PadEdge = 22,              -- 그 둘레에서 원래 땅과 완만하게 이어지는 너비
	AreaPerTree = 200,         -- 영역으로 심을 때 나무 한 그루가 차지하는 넓이 (제곱 스터드. 작을수록 빽빽함. 나무 사이의 최소 거리는 World.Forests.Spacing)
	WatcherPort = 34874,       -- tools/save_map.py --watch 가 켜져 있는지 물어보는 포트 (그 파일의 PORT 와 같아야 함)
	FenceSnap = 2.5,           -- 야외시설의 담장 끝이 다른 담장의 끝과 이만큼 가까우면 딱 맞게 이어짐 (스터드)
	ForestTrees = 8,           -- 영역에 이만큼 넘게 심으면 새 숲으로 침 (베리와 버섯이 날 수 있음)
}

-- 로컬 LLM 테스터 (Studio 의 여러 명 테스트에서만. TesterService). 인원과 성격은 tools/testers.py 에서 정함
GameConfig.Testers = {
	Enabled = true,            -- false 면 tools/testers.py 가 켜져 있어도 테스터가 움직이지 않음
	Port = 34875,              -- tools/testers.py 의 PORT 와 같아야 함
	StatusSeconds = 2,         -- 대시보드에 상태와 오류를 보내는 간격 (초)
}

return GameConfig
