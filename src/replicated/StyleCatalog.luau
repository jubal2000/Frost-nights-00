-- ReplicatedStorage -> StyleCatalog (ModuleScript)
-- 로컬 파일: src/replicated/StyleCatalog.luau
--
-- 유료 꾸미기 옷의 목록과 규칙. 세트로 팔고(StyleService), 산 세트의 옷은 칸마다 따로 섞어 입을 수 있음
--   겉모습만 바뀌고 방한·방풍·방어력은 일반 장비 그대로
--   세트의 Id 는 모델과 텍스처의 이름(tools/style_designs.py)과 같음. 세트마다 어느 칸의 옷이 있는지는 StyleMeshData 의 Looks
--   플레이어 속성: StyleOwned("S01,P03" 산 세트), Style_칸이름(입은 세트의 Id, "Hide" 는 일반 장비를 감춤, "" 는 일반 장비가 보임), StyleOn(꾸미기를 켰는지)
--   플레이어 속성 Gender("M" 남, "F" 여): 얼굴과 기본 헤어가 달라짐. 꾸미기를 꺼도 그대로이고, 옷은 성별과 상관없이 입음
--   플레이어 속성 StyleFace(눈의 모양과 눈동자 색), StyleMouth(입 모양), StyleHair(무료 헤어의 모양과 색, 예: "Bob3"): 고른 것의 Id, "" 는 기본. 꾸미기를 꺼도 그대로
--   날개(W01~)와 오로라(A01~)는 한 가지만 든 세트(SlotId). 옷 세트와 따로 사고 따로 입으며, 옷 세트를 갈아입어도 그대로 남음
--   내 화면에만 있는 속성(서버에는 보내지 않음): TryStyle(미리 입어보는 세트), StyleView(장비 창에서 보는 것. "Try" 는 미리보기 탭이고, 이때만 입어보는 옷이 보임), TryStyleOff(미리보기에서 끈 칸들 "Hat,Bag")

local StyleMeshData = require(script.Parent:WaitForChild("StyleMeshData")) :: any

local StyleCatalog = {}

-- SlotId: 이 칸의 것 하나만 든 세트 (날개, 오로라), IsFree: 사지 않아도 모두가 가진 것
export type Set = { Id: string, Name: string, Group: string, Text: string, SlotId: string?, IsFree: boolean? }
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
	{ Id = "J01", Name = "반쪽 광대", Group = "Jester", Text = "두 뿔 두건과 얼굴을 가린 가면, 빨강과 검정이 갈린 나팔바지" },
	{ Id = "J02", Name = "서커스 소녀", Group = "Jester", Text = "고깔모자와 주름 깃, 양쪽 무늬가 다른 스타킹" },
	{ Id = "J03", Name = "하트 인형", Group = "Jester", Text = "하트를 단 작은 실크해트와 호박 치마, 긴 뒷자락" },
	{ Id = "J04", Name = "세 뿔 광대", Group = "Jester", Text = "세 뿔 모자와 반쪽 가면, 마름모 풍선 바지와 코가 말린 신발" },
	{ Id = "J05", Name = "서커스 소년", Group = "Jester", Text = "데이지를 꽂은 중산모와 빨간 코, 물방울 셔츠와 통 넓은 바지" },
	{ Id = "J06", Name = "하트 신사", Group = "Jester", Text = "깃털 실크해트와 하트 외알 안경, 긴 뒷자락의 연미복" },
	{ Id = "W01", Name = "하얀 깃털 날개", Group = "Extra", Text = "겹겹이 포개진 하얀 깃털. 천천히 퍼덕여요", SlotId = "Wings", IsFree = true },
	{ Id = "W02", Name = "검은 깃털 날개", Group = "Extra", Text = "밤처럼 검은 깃털. 천천히 퍼덕여요", SlotId = "Wings" },
	{ Id = "W03", Name = "보라 박쥐 날개", Group = "Extra", Text = "끝으로 갈수록 분홍빛이 도는 날개막", SlotId = "Wings" },
	{ Id = "W04", Name = "분홍 나비 날개", Group = "Extra", Text = "하얀 점무늬를 두른 분홍 나비", SlotId = "Wings" },
	{ Id = "W05", Name = "얼음 수정 날개", Group = "Extra", Text = "부채처럼 펼쳐진 얼음 조각", SlotId = "Wings" },
	{ Id = "W06", Name = "푸른 나비 날개", Group = "Extra", Text = "깊은 밤빛 테두리의 푸른 나비", SlotId = "Wings" },
	{ Id = "A01", Name = "초록 오로라", Group = "Extra", Text = "몸을 감싸고 피어오르는 초록 빛의 장막", SlotId = "Aura", IsFree = true },
	{ Id = "A02", Name = "노을 오로라", Group = "Extra", Text = "분홍과 주황이 섞인 빛의 장막", SlotId = "Aura" },
	{ Id = "A03", Name = "보랏빛 오로라", Group = "Extra", Text = "보라와 파랑이 섞인 빛의 장막", SlotId = "Aura" },
	{ Id = "A04", Name = "서리 결정", Group = "Extra", Text = "둘레를 떠다니는 차가운 얼음 가루", SlotId = "Aura" },
	{ Id = "A05", Name = "금빛 별무리", Group = "Extra", Text = "반짝이며 떠오르는 금빛 별가루", SlotId = "Aura" },
	{ Id = "A06", Name = "잉걸불", Group = "Extra", Text = "발밑에서 피어오르는 붉은 불티", SlotId = "Aura" },
} :: { Set }
StyleCatalog.Groups = { { Id = "All", Name = "전체" }, { Id = "Street", Name = "스트리트" }, { Id = "Pink", Name = "핑크" }, { Id = "Jester", Name = "광대" }, { Id = "Extra", Name = "날개·오로라" }, { Id = "Mine", Name = "내 옷" } }

-- 꾸미기 전용 칸. Replaces: 이 칸에 꾸미기 옷을 입거나 감추면 보이지 않는 일반 장비 칸
export type Slot = { Id: string, Name: string, Icon: string, Replaces: { string } }
StyleCatalog.Slots = {
	{ Id = "Hat", Name = "모자", Icon = "🎩", Replaces = { "Hat" } },
	{ Id = "Hair", Name = "헤어", Icon = "💇", Replaces = {} }, -- 세트의 헤어. 비어 있으면 고른 무료 헤어 (GetHair). 이 칸만 캐릭터의 위쪽에 놓임 (StyleTab)
	{ Id = "Face", Name = "안경", Icon = "🕶️", Replaces = { "Face" } },
	{ Id = "Neck", Name = "목", Icon = "📿", Replaces = { "Neck" } },
	{ Id = "Top", Name = "윗옷", Icon = "👕", Replaces = { "Coat", "Jumper", "Shirt" } },
	{ Id = "Arms", Name = "팔", Icon = "🧤", Replaces = { "Gloves" } },
	{ Id = "Bag", Name = "가방", Icon = "🎒", Replaces = {} },
	{ Id = "Bottom", Name = "아래옷", Icon = "👖", Replaces = { "OuterPants", "Pants" } },
	{ Id = "Legs", Name = "다리", Icon = "🧦", Replaces = {} },
	{ Id = "Shoes", Name = "신발", Icon = "👟", Replaces = { "Shoes", "Socks1", "Socks2" } },
	{ Id = "Wings", Name = "날개", Icon = "🦋", Replaces = {} },
	{ Id = "Aura", Name = "오로라", Icon = "🌌", Replaces = {} },
} :: { Slot }

StyleCatalog.ById = {} :: { [string]: Set }
for _, set in StyleCatalog.Sets do
	StyleCatalog.ById[set.Id] = set
end
StyleCatalog.SlotById = {} :: { [string]: Slot }
for _, slot in StyleCatalog.Slots do
	StyleCatalog.SlotById[slot.Id] = slot
end

-- 오로라: 캐릭터 둘레의 빛과 입자 (그리는 것은 클라이언트의 AuraView). 주위를 밝히지는 않음 (어두운 동굴에서 유리해지지 않게)
-- Kind: Curtain 은 피어오르는 빛의 장막, Snow 는 떠다니는 가루, Star 는 반짝이는 별, Ember 는 불티. Colors: 아래, 가운데, 위의 색
export type Aura = { Kind: string, Colors: { Color3 } }
StyleCatalog.Auras = {
	A01 = { Kind = "Curtain", Colors = { Color3.fromRGB(40, 220, 170), Color3.fromRGB(90, 255, 140), Color3.fromRGB(80, 150, 255) } },
	A02 = { Kind = "Curtain", Colors = { Color3.fromRGB(255, 120, 90), Color3.fromRGB(255, 120, 190), Color3.fromRGB(190, 110, 255) } },
	A03 = { Kind = "Curtain", Colors = { Color3.fromRGB(90, 90, 255), Color3.fromRGB(170, 100, 255), Color3.fromRGB(90, 220, 255) } },
	A04 = { Kind = "Snow", Colors = { Color3.fromRGB(70, 150, 255), Color3.fromRGB(120, 200, 255), Color3.fromRGB(190, 235, 255) } },
	A05 = { Kind = "Star", Colors = { Color3.fromRGB(255, 160, 20), Color3.fromRGB(255, 195, 50), Color3.fromRGB(255, 230, 130) } },
	A06 = { Kind = "Ember", Colors = { Color3.fromRGB(255, 70, 30), Color3.fromRGB(255, 130, 40), Color3.fromRGB(255, 210, 110) } },
} :: { [string]: Aura }

-- 이 세트의 이 칸에 입힐 모델의 이름들. 없으면 빈 표
function StyleCatalog.GetModels(setId: string, slotId: string): { string }
	local look = StyleMeshData.Looks[setId]
	return look and look[slotId] or {}
end

function StyleCatalog.Has(setId: string, slotId: string): boolean
	return #StyleCatalog.GetModels(setId, slotId) > 0 or (slotId == "Aura" and StyleCatalog.Auras[setId] ~= nil)
end

-- 이 세트를 입으면 바뀌는 칸들. 옷 세트는 날개와 오로라를 뺀 모든 칸, 날개와 오로라는 그 칸 하나
function StyleCatalog.GetSetSlots(setId: string): { string }
	local set = StyleCatalog.ById[setId]
	if set and set.SlotId then
		return { set.SlotId }
	end
	local ids = {}
	for _, slot in StyleCatalog.Slots do
		if slot.Id ~= "Wings" and slot.Id ~= "Aura" then
			table.insert(ids, slot.Id)
		end
	end
	return ids
end

function StyleCatalog.Owns(player: Player, setId: string): boolean
	return table.find(string.split(player:GetAttribute("StyleOwned") or "", ","), setId) ~= nil
end

function StyleCatalog.IsTryOff(player: Player, slotId: string): boolean -- 미리보기에서 끈 칸인지
	return table.find(string.split(player:GetAttribute("TryStyleOff") or "", ","), slotId) ~= nil
end

-- 지금 보여 줄 꾸미기: 칸 Id → 세트 Id 또는 "Hide". 꺼 두었거나 비어 있는 칸은 없음
function StyleCatalog.GetLook(player: Player): { [string]: string }
	local look: { [string]: string } = {}
	if player:GetAttribute("StyleOn") then
		for _, slot in StyleCatalog.Slots do
			local id = player:GetAttribute("Style_" .. slot.Id) or ""
			look[slot.Id] = if id ~= "" then id else nil :: any
		end
	end
	local try = if player:GetAttribute("StyleView") == "Try" then player:GetAttribute("TryStyle") else nil -- 미리보기 탭에서는 입어보는 세트를 지금 모습 위에 덧입힘
	if try and StyleCatalog.ById[try] then
		for _, slotId in StyleCatalog.GetSetSlots(try) do
			if not StyleCatalog.IsTryOff(player, slotId) then -- 끈 칸은 원래 입은 것이 보임
				look[slotId] = if StyleCatalog.Has(try, slotId) then try else "Hide"
			end
		end
		for _, slot in StyleCatalog.Slots do -- 세트에 없는 칸(옷을 입어 볼 때의 날개와 오로라 등)은 끄면 원래 입은 것이 사라짐
			if StyleCatalog.IsTryOff(player, slot.Id) and not table.find(StyleCatalog.GetSetSlots(try), slot.Id) then
				look[slot.Id] = nil :: any
			end
		end
	end
	return look
end

-- 얼굴: 피부색을 칠하는 머리와 볼, 텍스처(세트 "Face")를 입히는 눈·눈썹과 입
export type Hair = { Models: { string }, SetId: string, Color: Color3 }
local BASIC_HAIR = { M = "Shag", F = "Long" } -- 고르기 전의 성별마다의 기본 헤어 (tools/face_shapes.py 의 모양 이름)
-- 무료로 고를 수 있는 헤어의 모양과 색. 고른 것의 Id 는 모양과 색의 순서를 이은 글자 ("Bob3")
-- 늑대 머리(Wolf), 양 갈래(Twin), 긴 웨이브(Wave)와 화려한 색은 세트의 헤어에만 있음
StyleCatalog.HairShapes = { { Id = "Shag", Name = "덥수룩" }, { Id = "Crop", Name = "짧은 머리" }, { Id = "Curtain", Name = "가르마" }, { Id = "Long", Name = "긴 머리" }, { Id = "Bob", Name = "단발" }, { Id = "Pony", Name = "묶은 머리" } }
-- Sheet: 색을 빌려 올 세트의 텍스처 (자연스러운 색만). 고르기 전에는 사람마다 다름
StyleCatalog.HairColors = { { Name = "밤색", Sheet = "S02" }, { Name = "검정", Sheet = "S03" }, { Name = "갈색", Sheet = "P04" }, { Name = "진갈색", Sheet = "S05" }, { Name = "먹색", Sheet = "P03" }, { Name = "금발", Sheet = "S09" } }
function StyleCatalog.GetGender(player: Player?): string
	return if player and player:GetAttribute("Gender") == "F" then "F" else "M"
end
function StyleCatalog.GetFace(gender: string): string -- 눈·눈썹의 모델
	return StyleCatalog.GetModels("Face", gender)[1]
end
-- 고를 수 있는 얼굴. 모두 무료이고, SetId 를 적은 것은 그 세트를 가진 사람의 목록에만 나옴 (유료 세트에 얼굴을 넣을 때)
--   Sheet: 눈의 텍스처 (tools/face_shapes.py 의 FACES 와 같은 번호). 첫 번째가 기본.
export type Face = { Id: string, Name: string, Group: string, Sheet: string, SetId: string? }
StyleCatalog.FaceGroups = { { Id = "Star", Name = "✨ 반짝이는 눈" }, { Id = "Flat", Name = "👁️ 진한 눈" }, { Id = "Set", Name = "👗 내 세트의 얼굴" } }
local EYE_COLORS = { "보라", "파랑", "하늘", "청록", "초록", "호박", "갈색", "빨강", "분홍", "회색" }
StyleCatalog.Faces = {} :: { Face }
for _, group in { "Star", "Flat" } do
	for index, color in EYE_COLORS do
		local id = string.format("%s%02d", group, index)
		table.insert(StyleCatalog.Faces, { Id = id, Name = color, Group = group, Sheet = if #StyleCatalog.Faces == 0 then "Face" else "Face" .. id })
	end
end
-- 세트에 든 얼굴은 여기에 더함: table.insert(StyleCatalog.Faces, { Id = "P04", Name = "체크 리본", Group = "Set", Sheet = "FaceP04", SetId = "P04" })
StyleCatalog.FaceById = {} :: { [string]: Face }
for _, face in StyleCatalog.Faces do
	StyleCatalog.FaceById[face.Id] = face
end
function StyleCatalog.GetPickedFace(player: Player?): Face
	return StyleCatalog.FaceById[player and player:GetAttribute("StyleFace") or ""] or StyleCatalog.Faces[1]
end
-- 고를 수 있는 입 모양. 모두 무료이고 첫 번째가 기본. 모델의 이름은 "StMouth번호_Head_Low" (tools/face_shapes.py)
export type Mouth = { Id: string, Name: string }
StyleCatalog.Mouths = {
	{ Id = "Smile", Name = "미소" }, { Id = "Flat", Name = "무표정" }, { Id = "Laugh", Name = "활짝" }, { Id = "Grin", Name = "이 보이기" }, { Id = "Cat", Name = "고양이" },
	{ Id = "Sad", Name = "시무룩" }, { Id = "Oh", Name = "깜짝" }, { Id = "Tongue", Name = "메롱" }, { Id = "Fang", Name = "송곳니" },
} :: { Mouth }
StyleCatalog.MouthById = {} :: { [string]: Mouth }
for _, mouth in StyleCatalog.Mouths do
	StyleCatalog.MouthById[mouth.Id] = mouth
end
function StyleCatalog.GetPickedMouth(player: Player?): Mouth
	return StyleCatalog.MouthById[player and player:GetAttribute("StyleMouth") or ""] or StyleCatalog.Mouths[1]
end
function StyleCatalog.GetMouthModel(mouth: Mouth): string
	return "StMouth" .. mouth.Id .. "_Head_Low"
end
StyleCatalog.HeadModel, StyleCatalog.BlushModel = StyleCatalog.GetModels("Face", "Skin")[1], StyleCatalog.GetModels("Face", "Blush")[1]
StyleCatalog.BlushColor, StyleCatalog.BlushTransparency = Color3.fromRGB(240, 130, 140), 0.94
-- 무료 헤어의 Id 를 모양과 색의 번호로 나눔. 없는 것이면 nil
function StyleCatalog.ReadFreeHair(id: string): (string?, number?)
	local shapeId, number = string.match(id, "^(%a+)(%d+)$")
	local color = tonumber(number)
	for _, shape in StyleCatalog.HairShapes do
		if shape.Id == shapeId and color and StyleCatalog.HairColors[color] then
			return shape.Id, color
		end
	end
	return nil, nil
end
function StyleCatalog.GetFreeHair(player: Player): (string, number) -- 고른 무료 헤어 (고르기 전이면 기본)
	local shape, color = StyleCatalog.ReadFreeHair(player:GetAttribute("StyleHair") or "")
	return shape or BASIC_HAIR[StyleCatalog.GetGender(player)], color or math.abs(player.UserId) // 2 % #StyleCatalog.HairColors + 1
end
function StyleCatalog.MakeFreeHair(shape: string, color: number): Hair
	local sheet = StyleCatalog.HairColors[color].Sheet
	return { Models = { "StHair" .. shape .. "_Head_Hair", "StHair" .. shape .. "Low_Head_Hair" }, SetId = sheet, Color = Color3.fromHex(StyleMeshData.Hair[sheet]) }
end
-- 헤어. setId: 꾸미기 칸에 고른 세트(없으면 고른 무료 헤어). Models 는 온전한 머리와 모자 아래로 보이는 부분(이름의 끝이 Low) 둘이고, IsHairShown 으로 하나만 골라 그림
function StyleCatalog.IsHairShown(name: string, hasHat: boolean): boolean
	return (string.find(name, "Low_Head_", 1, true) ~= nil) == hasHat
end
function StyleCatalog.GetHair(player: Player, setId: string?): Hair
	if setId and StyleCatalog.Has(setId, "Hair") then
		return { Models = StyleCatalog.GetModels(setId, "Hair"), SetId = setId, Color = Color3.fromHex(StyleMeshData.Hair[setId]) }
	end
	return StyleCatalog.MakeFreeHair(StyleCatalog.GetFreeHair(player))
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
	StPeakSkirt = { Low = -0.49, X = 1.48, Z = 1.15 }, StPumpkinSkirt = { Low = -0.8, X = 1.3, Z = 1.0 }, -- 광대 세트 (tools/jester_shapes.py)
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
	return hasModel(setId, "Top", "Crop_") or hasModel(setId, "Top", "^StBomber_") or hasModel(setId, "Top", "^StCorset_") or hasModel(setId, "Top", "Bodice_")
end
function StyleCatalog.HidesHair(setId: string?): boolean -- 머리카락과 겹치는 모자인지 (고양이 귀는 그대로)
	return hasModel(setId, "Hat", "^StCap_") or hasModel(setId, "Hat", "^StTrioCap_") or StyleCatalog.CoversHair(setId)
end
function StyleCatalog.CoversHair(setId: string?): boolean -- 머리카락이 하나도 안 보이게 다 감싸는 두건인지
	return hasModel(setId, "Hat", "^StJesterHood_")
end
function StyleCatalog.CoversLegs(setId: string?): boolean -- 허벅지까지 다 덮는 스타킹인지
	return hasModel(setId, "Legs", "Tights_")
end
-- 다리 옷이 긴 바지에 가려지는지. 꾸미기 아래옷이 없으면 입고 있는 일반 바지가 보임
function StyleCatalog.IsLegsCovered(player: Player): boolean
	local bottom = StyleCatalog.GetLook(player).Bottom
	if bottom then
		return bottom ~= "Hide" and not StyleCatalog.IsSkirt(bottom)
	end
	return (player:GetAttribute("Equip_OuterPants") or "") ~= "" or (player:GetAttribute("Equip_Pants") or "") ~= ""
end

return StyleCatalog
