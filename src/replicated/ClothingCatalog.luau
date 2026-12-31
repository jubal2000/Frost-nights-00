-- ReplicatedStorage -> ClothingCatalog (ModuleScript)
-- 로컬 파일: src/replicated/ClothingCatalog.luau
--
-- 입을 수 있는 옷 목록을 만듦: 종류마다 1~5등급, 등급마다 3종
--   Names 는 [등급][종] 순서. 1번째는 방한형, 2번째는 방풍형, 3번째는 튼튼형
--   능력치 = 종류의 기본값 x 등급 x 종의 배율
--   방한만 등급 대신 WARMTH_PER_TIER 를 곱하고 소수 첫째 자리까지 씀 (어떤 종이든 높은 등급이 항상 더 높음)
--   모든 옷 칸(양말은 두 칸)을 같은 등급으로 입으면 방한 합계가 약 20 / 32 / 46 / 62 / 85 (방한형만 입으면 22 / 34 / 49 / 66 / 90)
--   방풍도 WINDPROOF_SCALE 을 곱하고 소수 첫째 자리까지 씀. 같은 등급의 방풍형을 모두 입으면 합계가 약 20 / 40 / 60 / 80 / 100 (방한형은 68, 튼튼형은 80 까지)
--   방어력도 DEFENSE_SCALE 을 곱함. 같은 등급의 튼튼형을 모두 입으면 합계가 약 18 / 36 / 54 / 72 / 90 (방한형은 62, 방풍형은 66 까지)
--   Slots: 입을 수 있는 장착 칸 (양말은 두 칸 모두 가능)
--   Salvage: 분해하면 나오는 재료. 이름에 가죽이나 모피가 들어가면 가죽, 나머지는 천
--   Volume: 옷의 부피. 분해하면 나오는 재료의 개수이고, 재봉에 드는 천도 부피만큼 늘어남 (RecipeCatalog)
-- 수제 가죽 옷 5종은 맨 아래의 HANDMADE. 만들 때마다 성능이 2~3등급 사이에서 무작위로 정해짐
-- 전설의 동물의 특수 가죽으로 만드는 옷 44종(가죽 4 x 종류 11, 모두 3등급)은 LEGENDS
-- 능력치가 게임에 주는 효과의 크기는 GameConfig.Clothing 에 있음

local VARIANTS = {
	{ Warmth = 1.06, Windproof = 0.85, Defense = 0.9, Durability = 0.95 }, -- 방한형
	{ Warmth = 1, Windproof = 1.25, Defense = 0.95, Durability = 1 }, -- 방풍형
	{ Warmth = 0.94, Windproof = 1, Defense = 1.3, Durability = 1.25 }, -- 튼튼형
}
-- 1등급의 몇 배인지. 기준: 5등급 방한형을 모두 입으면 방한 90 = 14일 밤을 버틴 뒤의 가장 추운 새벽(-20 - 5 x 14 = -90도)에 바람이 없으면 체감 0도
--   GameConfig.Weather 의 NightTemperature 나 ColderPerNight 를 바꾸면 여기도 다시 맞출 것
local WARMTH_PER_TIER = { 1, 1.6, 2.3, 3.1, 4.25 }
-- 종류마다 적은 방풍(Windproof)에 곱하는 값. 기준: 5등급 방풍형을 모두 입으면 방풍 100 = 바람의 영향을 모두 막음 (GameConfig.Clothing.WindproofFull)
local WINDPROOF_SCALE = 0.309
-- 종류마다 적은 방어력(Defense)에 곱하는 값. 기준: 5등급 튼튼형을 모두 입으면 방어력 90 = 동물에게 받는 피해를 90% 막음
local DEFENSE_SCALE = 0.448
local MIN_WARMTH = 1
local BASE_DURABILITY, DURABILITY_PER_TIER = 60, 40

local TYPES = {
	{
		Id = "Hat", Volume = 2, Slots = { "Hat" }, Icon = "🧢", Warmth = 1.1, Windproof = 4, Defense = 3,
		Names = {
			{ "낡은 털실 모자", "얇은 후드캡", "빛바랜 작업모" },
			{ "두꺼운 비니", "귀덮개 모자", "캔버스 모자" },
			{ "양털 모자", "방풍 후드", "가죽 방한모" },
			{ "모피 방한모", "고산 방풍모", "강화 방한모" },
			{ "극지 모피모", "극지 방풍 후드", "극지 탐사모" },
		},
	},
	{
		Id = "Face", Volume = 1, Slots = { "Face" }, Icon = "🥽", Warmth = 1, Windproof = 6, Defense = 2,
		Names = {
			{ "천 마스크", "낡은 고글", "작업용 마스크" },
			{ "털실 마스크", "스키 고글", "가죽 마스크" },
			{ "플리스 바라클라바", "방풍 마스크", "강화 고글" },
			{ "양털 바라클라바", "고산 고글", "강화 안면 보호대" },
			{ "극지 바라클라바", "극지 방풍 고글", "극지 안면 보호대" },
		},
	},
	{
		Id = "Neck", Volume = 1, Slots = { "Neck" }, Icon = "🧣", Warmth = 1, Windproof = 4, Defense = 1,
		Names = {
			{ "해진 목도리", "얇은 스카프", "면 손수건" },
			{ "털실 목도리", "넥게이터", "캔버스 목가리개" },
			{ "양털 목도리", "방풍 넥워머", "가죽 목보호대" },
			{ "캐시미어 목도리", "고산 넥워머", "강화 목보호대" },
			{ "극지 모피 목도리", "극지 넥워머", "극지 목보호대" },
		},
	},
	{
		Id = "Coat", Volume = 5, Slots = { "Coat" }, Icon = "🧥", Warmth = 8, Windproof = 12, Defense = 6,
		Names = {
			{ "낡은 모직 코트", "얇은 바람막이", "작업용 겉옷" },
			{ "누빔 코트", "방수 바람막이", "캔버스 코트" },
			{ "오리털 외투", "방풍 파카", "가죽 외투" },
			{ "거위털 외투", "고산 파카", "강화 파카" },
			{ "극지 모피 외투", "극지 방풍 파카", "극지 탐사 외투" },
		},
	},
	{
		Id = "Jumper", Volume = 4, Slots = { "Jumper" }, Icon = "🦺", Warmth = 1.5, Windproof = 4, Defense = 3,
		Names = {
			{ "보풀 난 점퍼", "얇은 집업", "작업용 점퍼" },
			{ "플리스 점퍼", "방풍 집업", "데님 점퍼" },
			{ "양털 점퍼", "소프트셸 점퍼", "가죽 점퍼" },
			{ "오리털 점퍼", "고산 점퍼", "강화 점퍼" },
			{ "극지 다운 점퍼", "극지 방풍 점퍼", "극지 탐사 점퍼" },
		},
	},
	{
		Id = "Shirt", Volume = 2, Slots = { "Shirt" }, Icon = "👔", Warmth = 1, Windproof = 1, Defense = 1,
		Names = {
			{ "해진 면 셔츠", "얇은 긴팔", "작업 셔츠" },
			{ "플란넬 셔츠", "촘촘한 긴팔", "데님 셔츠" },
			{ "기모 셔츠", "터틀넥", "두꺼운 작업 셔츠" },
			{ "메리노 셔츠", "고산 터틀넥", "강화 셔츠" },
			{ "극지 발열 셔츠", "극지 터틀넥", "극지 탐사 셔츠" },
		},
	},
	{
		Id = "Gloves", Volume = 1, Slots = { "Gloves" }, Icon = "🧤", Warmth = 1, Windproof = 4, Defense = 3,
		Names = {
			{ "구멍 난 털장갑", "얇은 장갑", "목장갑" },
			{ "털실 장갑", "스키 장갑", "작업용 장갑" },
			{ "양털 벙어리장갑", "방풍 장갑", "가죽 장갑" },
			{ "모피 장갑", "고산 장갑", "강화 장갑" },
			{ "극지 벙어리장갑", "극지 방풍 장갑", "극지 탐사 장갑" },
		},
	},
	{
		Id = "OuterPants", Volume = 4, Slots = { "OuterPants" }, Icon = "👖", Warmth = 1.3, Windproof = 8, Defense = 4,
		Names = {
			{ "낡은 누빔 바지", "얇은 방수 바지", "작업용 덧바지" },
			{ "솜 덧바지", "스키 바지", "캔버스 덧바지" },
			{ "오리털 덧바지", "방풍 덧바지", "가죽 덧바지" },
			{ "거위털 덧바지", "고산 덧바지", "강화 덧바지" },
			{ "극지 모피 덧바지", "극지 방풍 덧바지", "극지 탐사 덧바지" },
		},
	},
	{
		Id = "Pants", Volume = 3, Slots = { "Pants" }, Icon = "👖", Warmth = 1, Windproof = 2, Defense = 2,
		Names = {
			{ "해진 면바지", "얇은 운동복 바지", "낡은 청바지" },
			{ "코듀로이 바지", "촘촘한 면바지", "두꺼운 청바지" },
			{ "기모 바지", "소프트셸 바지", "카고 바지" },
			{ "모직 바지", "고산 바지", "강화 카고 바지" },
			{ "극지 발열 바지", "극지 방풍 바지", "극지 탐사 바지" },
		},
	},
	{
		Id = "Socks", Volume = 1, Slots = { "Socks1", "Socks2" }, Icon = "🧦", Warmth = 1, Windproof = 1, Defense = 1,
		Names = {
			{ "구멍 난 양말", "얇은 양말", "면 양말" },
			{ "털실 양말", "긴 양말", "작업용 양말" },
			{ "양털 양말", "방풍 양말", "등산 양말" },
			{ "메리노 양말", "고산 양말", "강화 양말" },
			{ "극지 발열 양말", "극지 방풍 양말", "극지 탐사 양말" },
		},
	},
	{
		Id = "Shoes", Volume = 2, Slots = { "Shoes" }, Icon = "🥾", Warmth = 1.1, Windproof = 5, Defense = 4,
		Names = {
			{ "낡은 털신", "해진 운동화", "작업화" },
			{ "누빔 부츠", "방수 장화", "가죽 부츠" },
			{ "양털 부츠", "방풍 부츠", "등산화" },
			{ "모피 부츠", "고산 부츠", "강화 등산화" },
			{ "극지 모피 부츠", "극지 방풍 부츠", "극지 탐사 부츠" },
		},
	},
}

-- 말린 가죽으로 만드는 옷. 보관함이나 상자에서는 나오지 않음 (속성 Quality 가 있는 옷은 뽑기에서 빼는 것으로 구분)
--   한 종류가 성능만 다른 아이템 9개(예: Coat91 ~ Coat99)이고, 만들 때 그중 하나가 나옴. Quality: 성능 (2 ~ 3등급)
--   세 능력치는 방한형·방풍형·튼튼형의 배율 없이 종류의 기본값 그대로
--   Look: 옷의 모양과 색, 그림의 이름 (ClothingLooks)
local HANDMADE = { Gloves = "수제 가죽 장갑", Hat = "수제 가죽 모자", Shoes = "수제 가죽 신발", OuterPants = "수제 가죽 바지", Coat = "수제 가죽 외투" }
local HANDMADE_STEPS = 9

-- 전설의 동물의 특수 가죽으로 만드는 3등급 옷. 가죽마다 모든 종류가 하나씩 있고 Id 는 종류 + 6 + 순서 (예: Coat61 = 예티 가죽 외투)
--   제작으로만 얻음 (LegendHide 가 있는 옷은 뽑기에서 뺌). 보통의 3등급보다 좋고, 가죽마다 잘하는 능력치가 다름
--   방한은 1.26 배를 넘지 않게 할 것 (4등급 튼튼형보다 따뜻해짐). 순서를 바꾸면 tools/clothing_designs.py 의 LEGENDS 도 맞출 것
local LEGEND_TIER = 3
local LEGENDS = {
	{ Hide = "YetiHide", Name = "예티 가죽", Warmth = 1.2, Windproof = 1, Defense = 1, Durability = 1.25 }, -- 가장 따뜻함
	{ Hide = "PolarBearHide", Name = "백곰 가죽", Warmth = 1.06, Windproof = 1, Defense = 1.45, Durability = 1.25 }, -- 가장 튼튼함
	{ Hide = "RainbowWolfHide", Name = "무지개 늑대 가죽", Warmth = 1.06, Windproof = 1.4, Defense = 1, Durability = 1.25 }, -- 바람을 가장 잘 막음
	{ Hide = "RedNoseHide", Name = "루돌프 가죽", Warmth = 1.1, Windproof = 1.15, Defense = 1.15, Durability = 1.6 }, -- 고루 좋고 가장 오래 감
}
local LEGEND_NAMES = {
	Hat = "방한모", Face = "마스크", Neck = "목도리", Coat = "외투", Jumper = "점퍼", Shirt = "셔츠",
	Gloves = "장갑", OuterPants = "덧바지", Pants = "바지", Socks = "양말", Shoes = "부츠",
}

local clothes = {}
for _, kind in TYPES do
	for tier, names in kind.Names do
		for variant, name in names do
			local scale = VARIANTS[variant]
			table.insert(clothes, {
				Id = kind.Id .. tier .. variant, -- 예: Coat32 = 외투 3등급 2번째
				Name = name,
				Icon = kind.Icon,
				Stack = 1,
				Slots = kind.Slots,
				Tier = tier,
				Volume = kind.Volume,
				Salvage = {
					Id = if string.find(name, "가죽", 1, true) or string.find(name, "모피", 1, true) then "Hide" else "Cloth",
					Count = kind.Volume, -- 만들 때 드는 재료보다 항상 적음
				},
				MainStat = "Warmth", -- 장착한 것과 비교할 주 스탯
				Warmth = math.max(MIN_WARMTH, math.round(kind.Warmth * WARMTH_PER_TIER[tier] * scale.Warmth * 10) / 10),
				Windproof = math.round(kind.Windproof * WINDPROOF_SCALE * tier * scale.Windproof * 10) / 10,
				Defense = math.round(kind.Defense * DEFENSE_SCALE * tier * scale.Defense * 10) / 10,
				Durability = math.round((BASE_DURABILITY + DURABILITY_PER_TIER * tier) * scale.Durability),
			})
		end
	end
	for step = 1, if HANDMADE[kind.Id] then HANDMADE_STEPS else 0 do
		local ratio = (step - 1) / (HANDMADE_STEPS - 1)
		local quality = 2 + ratio
		table.insert(clothes, {
			Id = kind.Id .. "9" .. step,
			Look = kind.Id .. "90",
			Name = HANDMADE[kind.Id],
			Icon = kind.Icon,
			Stack = 1,
			Slots = kind.Slots,
			Tier = math.round(quality), -- 이름의 색
			Quality = quality,
			Volume = kind.Volume,
			Salvage = { Id = "Hide", Count = kind.Volume },
			MainStat = "Warmth",
			Warmth = math.max(MIN_WARMTH, math.round(kind.Warmth * (WARMTH_PER_TIER[2] + (WARMTH_PER_TIER[3] - WARMTH_PER_TIER[2]) * ratio) * 10) / 10),
			Windproof = math.round(kind.Windproof * WINDPROOF_SCALE * quality * 10) / 10,
			Defense = math.round(kind.Defense * DEFENSE_SCALE * quality * 10) / 10,
			Durability = math.round(BASE_DURABILITY + DURABILITY_PER_TIER * quality),
		})
	end
	for index, legend in LEGENDS do
		table.insert(clothes, {
			Id = kind.Id .. "6" .. index,
			LegendHide = legend.Hide, -- 재료이자 색의 이름 (ClothingLooks.Legend)
			Name = legend.Name .. " " .. LEGEND_NAMES[kind.Id],
			Icon = kind.Icon,
			Stack = 1,
			Slots = kind.Slots,
			Tier = LEGEND_TIER,
			Volume = kind.Volume,
			Salvage = { Id = "Cloth", Count = kind.Volume }, -- 특수 가죽은 돌려받지 못함
			MainStat = "Warmth",
			Warmth = math.max(MIN_WARMTH, math.round(kind.Warmth * WARMTH_PER_TIER[LEGEND_TIER] * legend.Warmth * 10) / 10),
			Windproof = math.round(kind.Windproof * WINDPROOF_SCALE * LEGEND_TIER * legend.Windproof * 10) / 10,
			Defense = math.round(kind.Defense * DEFENSE_SCALE * LEGEND_TIER * legend.Defense * 10) / 10,
			Durability = math.round((BASE_DURABILITY + DURABILITY_PER_TIER * LEGEND_TIER) * legend.Durability),
		})
	end
end
return clothes
