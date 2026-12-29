-- SlotMark (ModuleScript)
-- 로컬 파일: src/client/SlotMark.luau
--
-- 아이템 칸의 꾸밈
--   종류 표시: 칸의 왼쪽 위에 무엇에 쓰는 아이템인지 흰색 한 가지로 그린 작은 아이콘으로 보여 줌 (가방과 가구 창 InventoryUI)
--     local update = SlotMark.Add(칸)  →  update(아이템 Id). 종류가 없는 아이템(부러진 화살, 가구)이나 빈칸이면 감춤
--   종류 아이콘은 가방의 필터 탭도 함께 씀: SlotMark.Kinds, GetKind(아이템 Id), DrawIcon
--   등급 배경색: SlotMark.GetBackground(아이템, 원래 색). 2등급부터 색이 있음 (가방, 가구, 장비 창, 장비 막대가 함께 사용)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BuildCatalog = require(ReplicatedStorage:WaitForChild("BuildCatalog"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local RecipeCatalog = require(ReplicatedStorage:WaitForChild("RecipeCatalog"))

local SlotMark = {}

local SIZE, CANVAS = 16, 12 -- 표시의 크기와 그 안에 그리는 아이콘의 크기 (픽셀)
local BADGE_COLOR, BADGE_TRANSPARENCY = Color3.fromRGB(16, 21, 31), 0.55 -- 뒤의 등급 색이 비침
local ICON_COLOR = Color3.fromRGB(240, 244, 250)

-- 종류 아이콘. 이미지를 올리지 않아도 되게 12 x 12 픽셀 안에 네모를 겹쳐 그림
--   { 왼쪽, 위, 너비, 높이, 모서리 둥글기, 고리의 굵기, 고리에서 잘라 낼 위쪽 높이 }. 굵기를 적으면 속이 빈 고리. 바탕이 비치므로 파인 곳은 덧칠하지 말고 비워 둘 것
--   스크롤되는 칸 밖에서도 잘리지 않고 보이게 되므로 돌린(Rotation) 네모는 쓰지 말 것
local ICONS: { [string]: { { number } } } = {
	Clothes = { -- 티셔츠
		{ 0, 1, 4, 4, 1 }, { 2, 1, 2, 2, 0 }, { 3, 2, 2, 2, 0 }, { 8, 1, 4, 4, 1 }, { 8, 1, 2, 2, 0 }, { 7, 2, 2, 2, 0 }, { 2, 3, 8, 9, 1 },
	},
	Food = { -- 포크와 나이프
		{ 1, 0, 1, 5, 0 }, { 3, 0, 1, 5, 0 }, { 5, 0, 1, 5, 0 }, { 1, 4, 5, 2, 1 }, { 3, 5, 1, 7, 0 },
		{ 8, 0, 3, 7, 1 }, { 9, 0, 2, 12, 1 },
	},
	Ammo = { { 3, 0, 6, 5, 2 }, { 3, 3, 6, 2, 0 }, { 3, 6, 6, 5, 0 }, { 2, 10, 8, 2, 1 } }, -- 총알
	Tool = { { 5, 0, 6, 5, 1 }, { 1, 1, 5, 3, 1 }, { 6, 4, 2, 8, 1 } }, -- 망치
	Recipe = { -- 글이 적힌 종이 (글줄 자리를 비움)
		{ 2, 0, 8, 3, 1 }, { 2, 2, 2, 8, 0 }, { 8, 2, 2, 8, 0 }, { 4, 4, 4, 1, 0 }, { 4, 6, 4, 1, 0 }, { 7, 7, 1, 1, 0 }, { 2, 8, 8, 4, 1 },
	},
	Material = { { 3, 1, 6, 4, 1 }, { 0, 6, 5, 4, 1 }, { 7, 6, 5, 4, 1 } }, -- 쌓은 벽돌
	Medicine = { { 4, 0, 4, 12, 1 }, { 0, 4, 12, 4, 1 } }, -- 십자
	Bait = { -- 낚시바늘: 고리, 곧은 대, 둥근 바닥, 안쪽으로 난 미늘
		{ 6, 0, 4, 4, 2, 1 }, { 7, 3, 2, 6, 0 }, { 1, 4, 8, 8, 4, 2, 4 }, { 1, 5, 2, 4, 1 }, { 2, 6, 2, 2, 1 },
	},
	Herb = { -- 잎이 두 장 난 새싹 (잎마다 마주 보는 두 모서리만 뾰족함)
		{ 5, 5, 2, 7, 1 },
		{ 0, 3, 6, 4, 2 }, { 0, 3, 2, 2, 0 }, { 4, 5, 2, 2, 0 },
		{ 6, 0, 6, 5, 2 }, { 10, 0, 2, 2, 0 }, { 6, 3, 2, 2, 0 },
	},
}
-- 이름과 그림이 잘 보이게 등급 색(Inventory.TierColors)보다 어두운 색
local TIER_BACKGROUNDS: { [number]: Color3 } = {
	[2] = Color3.fromRGB(32, 96, 60), -- 녹색
	[3] = Color3.fromRGB(26, 82, 156), -- 파란색
	[4] = Color3.fromRGB(92, 48, 142), -- 보라색
	[5] = Color3.fromRGB(140, 96, 20), -- 금색
}

-- 총과 활에 넣는 것, 제작·재봉·건축의 재료는 목록에서 찾음 (새 제작법을 더하면 저절로 맞음)
local isAmmo: { [string]: boolean } = {}
local isMaterial: { [string]: boolean } = { Sinew = true } -- 힘줄은 말려야 재료가 되므로 직접 적음
for _, item in Inventory.Items do
	if item.Ammo then
		isAmmo[item.Ammo] = true
	end
end
-- 제작에 쓰지만 재료가 아니라 약초로 표시하는 것. 약초를 더하면 여기에도 적을 것
local HERBS = { Yarrow = true, Vine = true, Resin = true, Ginseng = true }
local function addMaterials(cost: { any })
	for _, entry in cost do
		isMaterial[entry[1]] = true
	end
end
for _, recipe in RecipeCatalog.List do
	if recipe.Skill ~= "Cook" then
		addMaterials(recipe.Cost)
	end
end
for _, part in BuildCatalog.List do
	addMaterials(part.Cost)
end

-- 아이템의 종류. 위에서부터 맞는 첫 번째 것 (먹을 수 있는 재료는 식량)
-- 가방의 필터 탭에 나오는 순서와 이름. 종류를 더하면 ICONS 와 여기에 함께 적을 것
SlotMark.Kinds = {
	{ Id = "Clothes", Name = "옷" }, { Id = "Food", Name = "식량" }, { Id = "Ammo", Name = "탄환" },
	{ Id = "Tool", Name = "도구" }, { Id = "Recipe", Name = "조리법" }, { Id = "Material", Name = "제작 재료" },
	{ Id = "Herb", Name = "약초" }, { Id = "Bait", Name = "미끼" }, { Id = "Medicine", Name = "치료" },
}

local function getKind(id: string): string?
	local item = Inventory.Items[id]
	if not item then
		return nil
	elseif id == "Cloth" then
		return "Material" -- 출혈도 막지만 주로 옷을 만들고 고치는 재료
	elseif item.Cures or item.Heal or item.Energy or item.FoodEnergy or (item.Vitamin and not item.Hunger) then
		return "Medicine" -- 부상을 치료하거나 HP·기력을 회복하면 소독이끼(약초), 과일 통조림(식량)도
	elseif item.IsGear or item.IsCookTool or item.IsSewTool or id == "Match" then
		return "Tool"
	elseif item.Slots then
		return "Clothes" -- 허리에 차는 가방과 홀스터도
	elseif item.Teaches then
		return "Recipe"
	elseif isAmmo[id] then
		return "Ammo"
	elseif item.IsBait then
		return "Bait" -- 먹을 수도 있는 민물새우도
	elseif item.Hunger then
		return "Food"
	elseif HERBS[id] then
		return "Herb"
	elseif isMaterial[id] or id == "Coal" then -- 석탄은 만드는 데 쓰지 않지만 나무토막과 함께 보이게
		return "Material"
	end
	return nil
end

local function addBox(parent: Instance, x: number, y: number, width: number, height: number, radius: number, color: Color3): Frame
	local box = Instance.new("Frame")
	box.Position = UDim2.fromOffset(x, y)
	box.Size = UDim2.fromOffset(width, height)
	box.BackgroundColor3 = color
	box.BorderSizePixel = 0
	box.ZIndex = 2 -- 아이템 그림보다 위
	if radius > 0 then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, radius)
		corner.Parent = box
	end
	box.Parent = parent
	return box
end

SlotMark.GetKind = getKind

-- parent 안의 (x, y) 에 종류 아이콘을 size 픽셀 크기로 그림. 네모마다 양 끝을 픽셀에 맞춰서 틈이 벌어지지 않음
local function drawIcon(parent: Instance, kind: string, x: number, y: number, size: number): Frame
	local icon = addBox(parent, x, y, size, size, 0, ICON_COLOR)
	icon.BackgroundTransparency = 1
	local scale = size / CANVAS
	for _, shape in ICONS[kind] do
		local left, top = math.round(shape[1] * scale), math.round(shape[2] * scale)
		local right, bottom = math.round((shape[1] + shape[3]) * scale), math.round((shape[2] + shape[4]) * scale)
		local width, height, radius = right - left, bottom - top, math.round(shape[5] * scale)
		if not shape[6] then
			addBox(icon, left, top, width, height, radius, ICON_COLOR)
			continue
		end
		-- 고리: 속이 투명한 네모에 바깥쪽 테두리를 두름. 잘라 낼 만큼은 틀 밖으로 밀어 올려 가림
		local line, cut = math.round(shape[6] * scale), math.round((shape[7] or 0) * scale)
		local holder = addBox(icon, left, top + cut, width, height - cut, 0, ICON_COLOR)
		holder.BackgroundTransparency = 1
		holder.ClipsDescendants = true
		local ring = addBox(holder, line, line - cut, width - line * 2, height - line * 2, math.max(1, radius - line), ICON_COLOR)
		ring.BackgroundTransparency = 1
		local stroke = Instance.new("UIStroke")
		stroke.Color = ICON_COLOR
		stroke.Thickness = line
		stroke.Parent = ring
	end
	return icon
end
SlotMark.DrawIcon = drawIcon

function SlotMark.Add(slot: GuiObject): (string) -> ()
	local badge = addBox(slot, 0, 0, SIZE, SIZE, 5, BADGE_COLOR) -- 칸의 왼쪽 위 테두리에 딱 붙임
	badge.BackgroundTransparency = BADGE_TRANSPARENCY
	badge.Name = "Kind"
	badge.Visible = false
	local icons: { [string]: Frame } = {} -- 이 칸에 한 번이라도 나온 종류의 아이콘. 다시 쓸 때는 보이기만 함
	local shown: string? = nil

	return function(id: string)
		local kind = getKind(id)
		if kind == shown then
			return
		end
		if shown then
			icons[shown].Visible = false
		end
		shown = kind
		badge.Visible = kind ~= nil
		if not kind then
			return
		end
		if not icons[kind] then
			local margin = (SIZE - CANVAS) / 2
			icons[kind] = drawIcon(badge, kind, margin, margin, CANVAS)
		end
		icons[kind].Visible = true
	end
end

function SlotMark.GetBackground(item: any, plain: Color3): Color3
	return TIER_BACKGROUNDS[item.Tier or item.BedTier or 1] or plain
end

return SlotMark
