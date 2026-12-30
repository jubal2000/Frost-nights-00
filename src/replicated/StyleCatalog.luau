-- ReplicatedStorage -> StyleCatalog (ModuleScript)
-- 로컬 파일: src/replicated/StyleCatalog.luau
--
-- 유료 꾸미기 옷의 목록과 규칙. 세트로 팔고(StyleService), 산 세트의 옷은 칸마다 따로 섞어 입을 수 있음
--   겉모습만 바뀌고 방한·방풍·방어력은 일반 장비 그대로
--   세트의 Id 는 모델과 텍스처의 이름(tools/style_designs.py)과 같음. 세트마다 어느 칸의 옷이 있는지는 StyleMeshData 의 Looks
--   플레이어 속성: StyleOwned("S01,P03" 산 세트), Style_칸이름(입은 세트의 Id, "Hide" 는 일반 장비를 감춤, "" 는 일반 장비가 보임), StyleOn(꾸미기를 켰는지)
--   내 화면에만 있는 속성: TryStyle(미리 입어보는 세트. 서버에는 보내지 않음)

local StyleMeshData = require(script.Parent:WaitForChild("StyleMeshData")) :: any

local StyleCatalog = {}

export type Set = { Id: string, Name: string, Group: string, Text: string }
StyleCatalog.Sets = {
	{ Id = "S01", Name = "별밤 후드", Group = "Street", Text = "작은 별을 단 검은 후드티와 카고 바지" },
	{ Id = "S02", Name = "설원 대학", Group = "Street", Text = "글자를 새긴 크림색 스웨터와 청바지" },
	{ Id = "S03", Name = "검은 셔츠", Group = "Street", Text = "소매를 걷은 셔츠와 사슬을 단 카고 바지" },
	{ Id = "S04", Name = "서리 낙서", Group = "Street", Text = "붓글씨 후드티와 옆줄 바지, 목에 건 헤드폰" },
	{ Id = "S05", Name = "숲지기 재킷", Group = "Street", Text = "올리브색 작업복과 베이지색 카고 바지" },
	{ Id = "S06", Name = "얼음 불꽃", Group = "Street", Text = "하얀 불꽃이 타오르는 티셔츠와 긴소매" },
	{ Id = "S07", Name = "잿빛 집업", Group = "Street", Text = "깃을 세운 회색 상의와 검은 카고 바지" },
	{ Id = "S08", Name = "느슨한 넥타이", Group = "Street", Text = "하얀 셔츠에 느슨하게 맨 검은 넥타이" },
	{ Id = "S09", Name = "줄무늬 니트", Group = "Street", Text = "굵은 줄무늬 니트와 물 빠진 청바지" },
	{ Id = "S10", Name = "가시 서리", Group = "Street", Text = "가시 글자 후드티와 사슬을 단 회색 바지" },
	{ Id = "P01", Name = "장미 안개", Group = "Pink", Text = "장미 티셔츠, 주름치마, 분홍 레그워머" },
	{ Id = "P02", Name = "분홍 소동", Group = "Pink", Text = "짧은 집업과 분홍 버클 부츠, 곰 인형 고리" },
	{ Id = "P03", Name = "밤 고양이", Group = "Pink", Text = "고양이 귀, 줄무늬 니트, 하트 가방" },
	{ Id = "P04", Name = "체크 리본", Group = "Pink", Text = "베레모, 리본 상의, 체크 주름치마" },
	{ Id = "P05", Name = "레이스 자락", Group = "Pink", Text = "검은 카디건과 뒤로 길게 끌리는 레이스" },
	{ Id = "P06", Name = "하트 선글라스", Group = "Pink", Text = "하트 티셔츠, 청치마, 분홍 선글라스" },
	{ Id = "P07", Name = "검은 장미", Group = "Pink", Text = "장미 다발 티셔츠와 사슬을 단 치마" },
	{ Id = "P08", Name = "분홍 봄버", Group = "Pink", Text = "분홍 재킷과 나팔바지, 모자와 헤드폰" },
} :: { Set }
StyleCatalog.Groups = { { Id = "All", Name = "전체" }, { Id = "Street", Name = "스트리트" }, { Id = "Pink", Name = "핑크" }, { Id = "Mine", Name = "내 옷" } }

-- 꾸미기 전용 칸. Replaces: 이 칸에 꾸미기 옷을 입거나 감추면 보이지 않는 일반 장비 칸
export type Slot = { Id: string, Name: string, Icon: string, Replaces: { string } }
StyleCatalog.Slots = {
	{ Id = "Hat", Name = "머리", Icon = "🎩", Replaces = { "Hat" } },
	{ Id = "Face", Name = "얼굴", Icon = "🕶️", Replaces = { "Face" } },
	{ Id = "Neck", Name = "목", Icon = "📿", Replaces = { "Neck" } },
	{ Id = "Top", Name = "윗옷", Icon = "👕", Replaces = { "Coat", "Jumper", "Shirt" } },
	{ Id = "Arms", Name = "팔", Icon = "🧤", Replaces = { "Gloves" } },
	{ Id = "Bag", Name = "가방", Icon = "🎒", Replaces = {} },
	{ Id = "Bottom", Name = "아래옷", Icon = "👖", Replaces = { "OuterPants", "Pants" } },
	{ Id = "Legs", Name = "다리", Icon = "🧦", Replaces = {} },
	{ Id = "Shoes", Name = "신발", Icon = "👟", Replaces = { "Shoes", "Socks1", "Socks2" } },
} :: { Slot }

StyleCatalog.ById = {} :: { [string]: Set }
for _, set in StyleCatalog.Sets do
	StyleCatalog.ById[set.Id] = set
end
StyleCatalog.SlotById = {} :: { [string]: Slot }
for _, slot in StyleCatalog.Slots do
	StyleCatalog.SlotById[slot.Id] = slot
end

-- 이 세트의 이 칸에 입힐 모델의 이름들. 없으면 빈 표
function StyleCatalog.GetModels(setId: string, slotId: string): { string }
	local look = StyleMeshData.Looks[setId]
	return look and look[slotId] or {}
end

function StyleCatalog.Has(setId: string, slotId: string): boolean
	return #StyleCatalog.GetModels(setId, slotId) > 0
end

function StyleCatalog.Owns(player: Player, setId: string): boolean
	return table.find(string.split(player:GetAttribute("StyleOwned") or "", ","), setId) ~= nil
end

-- 지금 보여 줄 꾸미기: 칸 Id → 세트 Id 또는 "Hide". 꺼 두었거나 비어 있는 칸은 없음
function StyleCatalog.GetLook(player: Player): { [string]: string }
	local look: { [string]: string } = {}
	local try = player:GetAttribute("TryStyle")
	if try and StyleCatalog.ById[try] then
		for _, slot in StyleCatalog.Slots do
			look[slot.Id] = if StyleCatalog.Has(try, slot.Id) then try else "Hide"
		end
	elseif player:GetAttribute("StyleOn") then
		for _, slot in StyleCatalog.Slots do
			local id = player:GetAttribute("Style_" .. slot.Id) or ""
			look[slot.Id] = if id ~= "" then id else nil :: any
		end
	end
	return look
end

-- 옷이 서로 가리는 규칙 (모델의 이름으로 알아냄)
local function hasModel(setId: string?, slotId: string, pattern: string): boolean
	for _, name in if setId then StyleCatalog.GetModels(setId, slotId) else {} do
		if string.find(name, pattern) then
			return true
		end
	end
	return false
end
-- 치마의 모양 (tools/style_shapes.py 의 skirt 와 같은 값). Low: 원래 모델의 밑단 높이, X·Z: 밑단의 폭과 두께의 절반
export type Skirt = { Low: number, X: number, Z: number }
StyleCatalog.Skirts = {
	StPleated = { Low = -0.98, X = 1.44, Z = 1.16 }, StDenimSkirt = { Low = -0.86, X = 1.36, Z = 1.1 }, StRuffle = { Low = -0.98, X = 1.36, Z = 1.08 },
} :: { [string]: Skirt }
StyleCatalog.SkirtTop = 0.2 -- 모든 치마의 허리 높이
StyleCatalog.SkirtLength = 0.8 -- 치마의 길이. 1 이면 모델 그대로이고, 0.8 이면 20% 짧음
StyleCatalog.ShortsLength = 0.65 -- 치마 안에 입는 반바지의 길이. 치마 밑으로 보이면 줄일 것

function StyleCatalog.GetSkirt(setId: string?): Skirt? -- 이 세트의 치마. 바지이면 nil
	for _, name in if setId then StyleCatalog.GetModels(setId, "Bottom") else {} do
		local skirt = StyleCatalog.Skirts[string.match(name, "^(%a+)_") :: string]
		if skirt then
			return skirt
		end
	end
	return nil
end
function StyleCatalog.IsSkirt(setId: string?): boolean -- 다리가 보이는 치마인지
	return StyleCatalog.GetSkirt(setId) ~= nil
end
function StyleCatalog.IsShortSleeve(setId: string?): boolean -- 아래팔이 보이는 윗옷인지
	return not hasModel(setId, "Top", "LowerArm") or hasModel(setId, "Top", "^StShirt_")
end
function StyleCatalog.IsCropped(setId: string?): boolean -- 허리가 드러나는 짧은 윗옷인지 (일반 바지의 허리 부분을 그려야 함)
	return hasModel(setId, "Top", "Crop_") or hasModel(setId, "Top", "^StBomber_") or hasModel(setId, "Top", "^StCorset_")
end
function StyleCatalog.HidesHair(setId: string?): boolean -- 머리카락과 겹치는 모자인지 (고양이 귀는 그대로)
	return hasModel(setId, "Hat", "^StCap_") or hasModel(setId, "Hat", "^StBeret_")
end
function StyleCatalog.CoversLegs(setId: string?): boolean -- 허벅지까지 다 덮는 스타킹인지
	return hasModel(setId, "Legs", "^StTights_")
end

return StyleCatalog
