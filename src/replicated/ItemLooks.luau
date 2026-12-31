-- ReplicatedStorage -> ItemLooks (ModuleScript)
-- 로컬 파일: src/replicated/ItemLooks.luau
--
-- 아이템과 장비의 Blender 모델에 칠할 색과, 아이템마다 어느 모델을 쓸지. 서버(ItemModels, GearBuilder)와 클라이언트(ItemIcon)가 함께 사용
--   모델 이름은 "모양_색". 아이템을 더하면 tools/item_shapes.py 에 모양을 만들고, 새 색은 아래의 COLORS 에 더할 것 (미리보기도 이 색을 읽음)

local Inventory = require(script.Parent:WaitForChild("Inventory"))

local ItemLooks = {}

local M = Enum.Material
local P = M.SmoothPlastic
type Look = { Color: Color3, Material: Enum.Material }
local function look(r: number, g: number, b: number, material: Enum.Material): Look
	return { Color = Color3.fromRGB(r, g, b), Material = material }
end
-- 색 이름마다의 색과 재질
local COLORS: { [string]: Look } = {
	-- 쇠, 나무, 돌, 천
	Dark = look(52, 54, 60, M.Metal), Metal = look(176, 182, 190, M.Metal), Gold = look(214, 172, 74, M.Metal), Brass = look(200, 162, 84, M.Metal), Copper = look(186, 104, 62, M.Metal), Rust = look(158, 86, 52, M.CorrodedMetal),
	Wood = look(126, 88, 56, M.Wood), Bark = look(104, 76, 54, M.Wood), Cut = look(202, 164, 116, M.Wood), Ring = look(160, 118, 78, M.Wood),
	Slate = look(128, 132, 140, M.Slate), SlateDark = look(104, 108, 116, M.Slate), Coal = look(34, 35, 40, M.Slate), CoalLight = look(74, 77, 86, M.Slate), Crystal = look(120, 215, 255, M.Neon), CrystalDeep = look(70, 140, 255, M.Glass), Snow = look(236, 243, 250, M.Snow), Dirt = look(78, 56, 42, M.Ground),
	Linen = look(206, 196, 172, M.Fabric), LinenDark = look(170, 158, 134, M.Fabric), Fur = look(120, 84, 56, M.Fabric), FurLight = look(172, 134, 96, M.Fabric), Leather = look(92, 60, 40, M.Leather),
	Silver = look(192, 198, 204, M.Foil), Clear = look(206, 214, 220, P),
	-- 여러 곳에 쓰는 색
	White = look(240, 240, 236, P), Cream = look(244, 228, 188, P), Gray = look(150, 156, 166, P), Black = look(30, 32, 38, P), Red = look(196, 48, 44, P), Pink = look(232, 138, 132, P), Orange = look(228, 120, 44, P), Yellow = look(240, 192, 66, P),
	Green = look(72, 122, 66, P), Teal = look(48, 132, 140, P), Blue = look(46, 96, 158, P), Navy = look(38, 54, 92, P), Brown = look(112, 66, 40, P), Tan = look(184, 150, 100, P), Olive = look(88, 96, 62, P), Glass = look(122, 66, 26, P),
	-- 숲에서 나는 것
	Leaf = look(98, 150, 72, P), LeafDark = look(58, 100, 62, P), Moss = look(104, 160, 92, M.Grass), MossLight = look(140, 188, 108, M.Grass), Cap = look(156, 106, 68, P), Berry = look(196, 44, 66, P), BlueBerry = look(62, 72, 142, P),
	Resin = look(228, 150, 50, P), Root = look(222, 190, 136, P), Purple = look(150, 104, 196, P), Bottle = look(96, 150, 128, P),
	-- 음식
	Meat = look(104, 44, 32, P), Flesh = look(178, 66, 60, P), Fat = look(240, 214, 204, P), Roast = look(134, 78, 42, P), Toast = look(206, 150, 88, P), Char = look(62, 40, 30, P),
	Biscuit = look(218, 176, 108, P), Oat = look(196, 150, 92, P), Chip = look(246, 204, 92, P), Jam = look(150, 22, 36, P), Butter = look(188, 124, 58, P), CheeseDark = look(214, 160, 44, P), Potato = look(196, 156, 100, P),
	Bowl = look(224, 218, 206, P), Plate = look(222, 226, 230, P), Porridge = look(244, 214, 132, P), SoupRed = look(196, 78, 40, P), SoupBrown = look(116, 68, 38, P), SoupCream = look(240, 218, 180, P), SoupGreen = look(108, 128, 80, P),
	-- 그림에만 쓰는 색. Main(옷)과 Blanket(침대)은 ItemIcon 이 다른 색으로 바꿈
	Sky = look(150, 196, 224, P), Main = look(150, 156, 166, M.Fabric), Blanket = look(150, 156, 166, M.Fabric),
	-- 물고기와 해산물
	FishBlue = look(74, 106, 140, P), FishGray = look(136, 148, 160, P), FishGreen = look(98, 122, 84, P), FishBrown = look(128, 100, 66, P), FishOlive = look(96, 92, 58, P), FishGold = look(206, 168, 92, P),
	Shrimp = look(226, 160, 130, P), Octopus = look(170, 78, 84, P), OctopusCooked = look(182, 70, 78, P), LobsterBlue = look(66, 88, 118, P),
}
local GRANITE: { [string]: Look } = {
	Stone = look(150, 141, 140, M.Granite), Light = look(172, 160, 156, M.Granite), Dark = look(118, 112, 114, M.Granite),
	Snow = look(236, 243, 250, M.Snow),
}

-- 손에 드는 장비의 색
local WOOD = Color3.fromRGB(126, 88, 56)
local DARK_WOOD = Color3.fromRGB(88, 58, 38)
local LEATHER = Color3.fromRGB(92, 60, 40)
local STEEL = Color3.fromRGB(150, 158, 168)
local EDGE = Color3.fromRGB(206, 212, 220) -- 갈아 둔 날
local BLACK = Color3.fromRGB(44, 47, 52)
local BRASS = Color3.fromRGB(190, 154, 88)
local OLIVE = Color3.fromRGB(74, 86, 78)
ItemLooks.GearColors = { Wood = WOOD, DarkWood = DARK_WOOD, Leather = LEATHER, Steel = STEEL, Edge = EDGE, Black = BLACK, Brass = BRASS, Olive = OLIVE }
local ROLES: { [string]: Look } = {
	Wood = { Color = WOOD, Material = M.Wood }, DarkWood = { Color = DARK_WOOD, Material = M.Wood }, Leather = { Color = LEATHER, Material = M.Leather },
	Steel = { Color = STEEL, Material = M.Metal }, Edge = { Color = EDGE, Material = M.Metal }, Black = { Color = BLACK, Material = M.Metal }, Brass = { Color = BRASS, Material = M.Metal },
	Cloth = look(100, 78, 56, M.Fabric), Olive = { Color = OLIVE, Material = P }, Glass = look(110, 170, 220, M.Glass), String = look(235, 235, 225, M.Fabric),
}

-- 등급 색을 섞음: 2등급부터 쇠, 갈아 둔 날, 황동에만
function ItemLooks.TintGear(color: Color3, tier: number): Color3
	if tier > 1 and (color == STEEL or color == EDGE or color == BRASS) then
		return color:Lerp(Inventory.TierColors[tier], 0.55)
	end
	return color
end

-- 장비 모델의 색 이름 → 색과 재질
function ItemLooks.GetGearLook(role: string, tier: number): (Color3, Enum.Material)
	local info = ROLES[role]
	return ItemLooks.TintGear(info.Color, tier), info.Material
end

-- 다른 아이템의 모델(Shape)을 색만 바꿔 쓰는 것. 모델을 다시 가져오지 않아도 되고, 그림은 따로 그림 (make_item_icons.py 가 이 표를 읽음)
local RECOLORED: { [string]: { Shape: string, Colors: { [string]: Look } } } = {
	YetiHide = { Shape = "Hide", Colors = { Fur = look(150, 186, 214, M.Fabric), FurLight = look(226, 240, 250, M.Fabric) } },
	PolarBearHide = { Shape = "Hide", Colors = { Fur = look(214, 206, 188, M.Fabric), FurLight = look(250, 248, 240, M.Fabric) } },
	RainbowWolfHide = { Shape = "Hide", Colors = { Fur = look(196, 96, 220, M.Fabric), FurLight = look(96, 220, 214, M.Fabric) } },
	RedNoseHide = { Shape = "Hide", Colors = { Fur = look(150, 52, 44, M.Fabric), FurLight = look(222, 178, 132, M.Fabric) } },
}

-- 다른 아이템의 모델을 함께 쓰는 것
local SAME: { [string]: string } = {
	HotBeans = "BeanCan", HotHam = "HamCan", HotStew = "RetortStew",
	-- 조리법: 섬의 보관함에서 나오는 것은 공책, 낚시로 건지는 것은 병에 든 쪽지
	RecipeHunterStew = "RecipeBook",
	RecipeMushroomCream = "RecipeBook",
	RecipeCheesePotato = "RecipeBook",
	RecipeBerrySteak = "RecipeBook",
	RecipeGinsengSoup = "RecipeBook",
	RecipeCornChowder = "RecipeBook",
	RecipeSeafoodHotpot = "RecipeBottle",
	RecipeShrimpStirFry = "RecipeBottle",
	RecipeTunaStew = "RecipeBottle",
	RecipeYellowtailStirFry = "RecipeBottle",
	RecipeSpicyEel = "RecipeBottle",
	RecipeMarlinFeast = "RecipeBottle",
}

-- 아이템이 쓸 모델의 모양. 총알은 2개 이상이면 상자
function ItemLooks.GetShape(id: string, count: number?): string
	if id == "Bullet" and (count or 1) > 1 then
		return "BulletBox"
	end
	return if RECOLORED[id] then RECOLORED[id].Shape else SAME[id] or id
end

-- PNG 그림의 이름 (IconSheets 의 Icons). 색만 바꿔 쓰는 아이템은 모양이 같아도 그림이 따로 있음
function ItemLooks.GetIcon(id: string, count: number?): string
	return if RECOLORED[id] then id else ItemLooks.GetShape(id, count)
end

-- 아이템 모델의 이름("모양_색") → 색과 재질. id: 그 모델을 쓰는 아이템 (색만 바꿔 쓰는 아이템일 때 필요)
function ItemLooks.GetLook(name: string, id: string?): (Color3, Enum.Material)
	local shape, role = string.match(name, "^(%w+)_(%a+)$")
	local recolored = if id and RECOLORED[id] then RECOLORED[id].Colors[role :: string] else nil
	if recolored then
		return recolored.Color, recolored.Material
	end
	local info = (if string.match(shape :: string, "^Granite") then GRANITE else COLORS)[role :: string]
	return info.Color, info.Material
end

return ItemLooks
