-- ServerScriptService -> ContainerBuilder (ModuleScript)
-- 로컬 파일: src/server/ContainerBuilder.luau
--
-- 열어서 물건을 꺼내고 넣는 수납 가구(캐비닛·서랍장·상자·여행가방)의 모양을 만듭니다.
-- 내용물은 가구 Model 의 속성으로 공개: DisplayName, Checked(누군가 열어 봤는지), 그리고 Inventory 모듈의 칸(Capacity, Slot1 ~ SlotN)
-- 여닫히는 파트에는 Closed / Open 위치(CFrame)를 속성으로 적어 두고, 움직임은 클라이언트(ContainerDoors)가 보여 줌

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local ShapeKit = require(script.Parent:WaitForChild("ShapeKit"))

local ContainerBuilder = {}

local WOOD = Color3.fromRGB(120, 86, 58)
local DARK_WOOD = Color3.fromRGB(82, 58, 42)
local METAL = Color3.fromRGB(96, 108, 116)
local HANDLE = Color3.fromRGB(196, 170, 110)
local WALL = 0.25 -- 가구 판의 두께

local function makePart(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Parent = parent
	return part
end

-- 여닫히는 파트
local function makeMoving(size: Vector3, closed: CFrame, open: CFrame, color: Color3, material: Enum.Material, parent: Instance)
	local part = makePart("Moving", size, closed, color, material, parent)
	part.CanCollide = false -- 열릴 때 플레이어를 밀지 않게
	part:SetAttribute("Closed", closed)
	part:SetAttribute("Open", open)
end

-- 여닫히는 파트에 붙은 장식: 문이나 뚜껑의 가운데에서 offset 만큼 떨어져 함께 움직임
local function addToMoving(size: Vector3, closed: CFrame, open: CFrame, offset: CFrame, color: Color3, material: Enum.Material, parent: Instance)
	makeMoving(size, closed * offset, open * offset, color, material, parent)
end

ContainerBuilder.AddMoving = makeMoving -- 야외 보관함(FacilityShapes)의 뚜껑과 문도 같은 방법으로

local IRON = Color3.fromRGB(62, 62, 66)

-- 아래 함수들의 frame 은 가구 바닥의 가운데, 앞쪽은 -Z

-- 캐비닛: 문 두 짝이 양옆으로 열림
local function buildCabinet(frame: CFrame, model: Model)
	local w, h, d = 4, 7, 2.4
	makePart("Back", Vector3.new(w, h, WALL), frame * CFrame.new(0, h / 2, d / 2 - WALL / 2), METAL, Enum.Material.Metal, model)
	for _, side in { -1, 1 } do
		makePart("Side", Vector3.new(WALL, h, d), frame * CFrame.new(side * (w - WALL) / 2, h / 2, 0), METAL, Enum.Material.Metal, model)
	end
	for _, y in { WALL / 2, h * 0.36, h * 0.68, h - WALL / 2 } do
		makePart("Board", Vector3.new(w - WALL * 2, WALL, d - WALL), frame * CFrame.new(0, y, -WALL / 2), METAL, Enum.Material.Metal, model)
	end
	for _, side in { -1, 1 } do
		local hinge = frame * CFrame.new(side * w / 2, h / 2, -d / 2 - 0.1)
		local toCenter = CFrame.new(-side * w / 4, 0, 0)
		local closed, open = hinge * toCenter, hinge * CFrame.Angles(0, math.rad(-side * 105), 0) * toCenter
		makeMoving(Vector3.new(w / 2 - 0.05, h, 0.2), closed, open, Color3.fromRGB(82, 96, 106), Enum.Material.Metal, model)
		-- 문의 움푹한 판, 통풍구, 손잡이, 경첩
		addToMoving(Vector3.new(w / 2 - 0.5, 3.2, 0.06), closed, open, CFrame.new(0, -1.1, -0.12), METAL, Enum.Material.Metal, model)
		for i = 0, 3 do
			addToMoving(Vector3.new(1.1, 0.1, 0.08), closed, open, CFrame.new(0, 1.7 + i * 0.35, -0.11), IRON, Enum.Material.Metal, model)
		end
		addToMoving(Vector3.new(0.14, 0.9, 0.2), closed, open, CFrame.new(-side * (w / 4 - 0.25), 0.4, -0.18), HANDLE, Enum.Material.Metal, model)
		for _, y in { -2.6, 2.6 } do
			ShapeKit.Rod(0.2, 0.6, frame * CFrame.new(side * w / 2, h / 2 + y, -d / 2 - 0.1), IRON, Enum.Material.Metal, model)
			ShapeKit.Detail(Vector3.new(0.4, 0.3, 0.4), frame * CFrame.new(side * (w / 2 - 0.25), 0.05, y / 2.6 * (d / 2 - 0.25)), IRON, Enum.Material.Metal, model)
		end
	end
	ShapeKit.Detail(Vector3.new(w + 0.25, 0.2, d + 0.25), frame * CFrame.new(0, h + 0.08, 0), Color3.fromRGB(74, 86, 94), Enum.Material.Metal, model)
	ShapeKit.Detail(Vector3.new(1.2, 0.8, 0.9), frame * CFrame.new(-0.9, h + 0.58, 0.2) * CFrame.Angles(0, 0.3, 0), Color3.fromRGB(162, 126, 86), Enum.Material.Cardboard, model) -- 위에 올려 둔 상자
end

-- 서랍장: 맨 위 서랍이 앞으로 나옴
local function buildDrawers(frame: CFrame, model: Model)
	local w, h, d = 4.5, 3.6, 2.2
	makePart("Back", Vector3.new(w, h, WALL), frame * CFrame.new(0, h / 2, d / 2 - WALL / 2), DARK_WOOD, Enum.Material.Wood, model)
	makePart("Top", Vector3.new(w + 0.2, WALL, d + 0.2), frame * CFrame.new(0, h, 0), DARK_WOOD, Enum.Material.Wood, model)
	for _, side in { -1, 1 } do
		makePart("Side", Vector3.new(WALL, h, d), frame * CFrame.new(side * (w - WALL) / 2, h / 2, 0), DARK_WOOD, Enum.Material.Wood, model)
	end
	-- 다리, 아래 띠판, 위에 놓인 천과 액자
	for _, side in { -1, 1 } do
		for _, edge in { -1, 1 } do
			ShapeKit.Detail(Vector3.new(0.4, 0.5, 0.4), frame * CFrame.new(side * (w / 2 - 0.15), 0.2, edge * (d / 2 - 0.15)), Color3.fromRGB(58, 40, 30), Enum.Material.Wood, model)
		end
	end
	ShapeKit.Detail(Vector3.new(2.4, 0.05, d + 0.3), frame * CFrame.new(0, h + 0.15, 0), Color3.fromRGB(206, 198, 180), Enum.Material.Fabric, model)
	local photo = frame * CFrame.new(1.2, h + 0.7, 0.3) * CFrame.Angles(math.rad(-12), math.rad(16), 0)
	ShapeKit.Detail(Vector3.new(0.9, 1.1, 0.12), photo, HANDLE, Enum.Material.Wood, model)
	ShapeKit.Detail(Vector3.new(0.66, 0.86, 0.14), photo, Color3.fromRGB(150, 176, 196), Enum.Material.SmoothPlastic, model)
	local drawerSize = Vector3.new(w - WALL * 2 - 0.1, 1, d - WALL)
	for i = 0, 2 do
		local place = frame * CFrame.new(0, 0.6 + i * 1.12, -WALL / 2)
		local handle = CFrame.new(0, 0, -drawerSize.Z / 2 - 0.1)
		local panel = CFrame.new(0, 0, -drawerSize.Z / 2 - 0.02) -- 서랍 앞의 덧댄 판
		local panelSize = Vector3.new(drawerSize.X - 0.5, 0.65, 0.08)
		if i == 2 then
			local pull = CFrame.new(0, 0, -1.3)
			addToMoving(panelSize, place, place * pull, panel, Color3.fromRGB(138, 102, 70), Enum.Material.Wood, model)
			makeMoving(drawerSize, place, place * pull, WOOD, Enum.Material.Wood, model)
			makeMoving(Vector3.new(1, 0.2, 0.2), place * handle, place * pull * handle, HANDLE, Enum.Material.Metal, model)
		else
			makePart("Drawer", drawerSize, place, WOOD, Enum.Material.Wood, model)
			ShapeKit.Detail(panelSize, place * panel, Color3.fromRGB(138, 102, 70), Enum.Material.Wood, model)
			makePart("Handle", Vector3.new(1, 0.2, 0.2), place * handle, HANDLE, Enum.Material.Metal, model)
		end
	end
end

-- 상자: 뚜껑이 뒤로 젖혀짐
local function buildChest(frame: CFrame, model: Model)
	local w, h, d = 4.5, 2, 2.8
	makePart("Bottom", Vector3.new(w, WALL, d), frame * CFrame.new(0, WALL / 2, 0), WOOD, Enum.Material.WoodPlanks, model)
	for _, side in { -1, 1 } do
		makePart("Side", Vector3.new(WALL, h, d), frame * CFrame.new(side * (w - WALL) / 2, h / 2, 0), WOOD, Enum.Material.WoodPlanks, model)
		makePart("Side", Vector3.new(w - WALL * 2, h, WALL), frame * CFrame.new(0, h / 2, side * (d - WALL) / 2), WOOD, Enum.Material.WoodPlanks, model)
	end
	makePart("Lock", Vector3.new(0.7, 0.7, 0.2), frame * CFrame.new(0, h - 0.4, -d / 2 - 0.1), HANDLE, Enum.Material.Metal, model)
	local hinge = frame * CFrame.new(0, h, d / 2)
	local toCenter = CFrame.new(0, 0.2, -d / 2)
	local closed, open = hinge * toCenter, hinge * CFrame.Angles(math.rad(100), 0, 0) * toCenter
	makeMoving(Vector3.new(w + 0.2, 0.4, d + 0.2), closed, open, DARK_WOOD, Enum.Material.WoodPlanks, model)
	-- 볼록한 뚜껑, 쇠띠, 모서리 쇠, 밧줄 손잡이
	addToMoving(Vector3.new(w + 0.1, 0.3, d * 0.7), closed, open, CFrame.new(0, 0.33, 0), DARK_WOOD, Enum.Material.WoodPlanks, model)
	addToMoving(Vector3.new(0.6, 0.6, 0.12), closed, open, CFrame.new(0, -0.1, -d / 2 - 0.16), HANDLE, Enum.Material.Metal, model)
	for _, x in { -1.5, 1.5 } do
		addToMoving(Vector3.new(0.35, 0.48, d + 0.3), closed, open, CFrame.new(x, 0, 0), IRON, Enum.Material.Metal, model)
		addToMoving(Vector3.new(0.35, 0.36, d * 0.7 + 0.08), closed, open, CFrame.new(x, 0.33, 0), IRON, Enum.Material.Metal, model)
		ShapeKit.Detail(Vector3.new(0.35, h, 0.1), frame * CFrame.new(x, h / 2, -d / 2 - 0.03), IRON, Enum.Material.Metal, model)
	end
	for _, side in { -1, 1 } do
		for _, edge in { -1, 1 } do
			ShapeKit.Detail(Vector3.new(0.4, h + 0.02, 0.4), frame * CFrame.new(side * (w / 2 - 0.12), h / 2, edge * (d / 2 - 0.12)), IRON, Enum.Material.Metal, model)
		end
		ShapeKit.Rod(0.2, 1.2, frame * CFrame.new(side * (w / 2 + 0.15), h * 0.6, 0) * CFrame.Angles(math.pi / 2, 0, 0), Color3.fromRGB(178, 150, 104), Enum.Material.Fabric, model)
	end
end

-- 여행가방: 눈 위에 눕혀 있는 작고 길쭉한 직사각형. 윗면이 뒤로 젖혀짐
local SUITCASE_COLORS = { Color3.fromRGB(255, 92, 84), Color3.fromRGB(70, 190, 255), Color3.fromRGB(255, 214, 70), Color3.fromRGB(120, 225, 120) }
local suitcaseCount = 0
local function buildSuitcase(frame: CFrame, model: Model)
	local w, h, d = 1.9, 0.4, 1.1
	local wall = 0.1
	suitcaseCount += 1
	local color = SUITCASE_COLORS[(suitcaseCount - 1) % #SUITCASE_COLORS + 1]
	local material = Enum.Material.SmoothPlastic
	makePart("Bottom", Vector3.new(w, wall, d), frame * CFrame.new(0, wall / 2, 0), color, material, model)
	for _, side in { -1, 1 } do
		makePart("Side", Vector3.new(wall, h, d), frame * CFrame.new(side * (w - wall) / 2, h / 2, 0), color, material, model)
		makePart("Side", Vector3.new(w - wall * 2, h, wall), frame * CFrame.new(0, h / 2, side * (d - wall) / 2), color, material, model)
	end
	makePart("Handle", Vector3.new(0.6, 0.1, 0.16), frame * CFrame.new(0, h * 0.6, -d / 2 - 0.08), Color3.fromRGB(245, 245, 245), material, model)
	local hinge = frame * CFrame.new(0, h, d / 2)
	local toCenter = CFrame.new(0, 0.12, -d / 2)
	local closed, open = hinge * toCenter, hinge * CFrame.Angles(math.rad(110), 0, 0) * toCenter
	makeMoving(Vector3.new(w, 0.24, d), closed, open, color, material, model)
	-- 뚜껑의 골과 띠, 모서리 보호대, 바퀴, 잠금쇠, 이름표
	local darker = color:Lerp(Color3.new(0, 0, 0), 0.25)
	for i = -2, 2 do
		addToMoving(Vector3.new(0.12, 0.06, d * 0.86), closed, open, CFrame.new(i * 0.32, 0.13, 0), darker, material, model)
	end
	for _, side in { -1, 1 } do
		for _, edge in { -1, 1 } do
			addToMoving(Vector3.new(0.22, 0.28, 0.22), closed, open, CFrame.new(side * (w / 2 - 0.09), 0.01, edge * (d / 2 - 0.09)), IRON, material, model)
			ShapeKit.Detail(Vector3.new(0.22, 0.3, 0.22), frame * CFrame.new(side * (w / 2 - 0.09), 0.15, edge * (d / 2 - 0.09)), IRON, material, model)
		end
		ShapeKit.Rod(0.22, 0.14, frame * CFrame.new(-w / 2 - 0.08, 0.16, side * 0.34) * CFrame.Angles(math.pi / 2, 0, 0), Color3.fromRGB(30, 30, 34), material, model)
		ShapeKit.Detail(Vector3.new(0.16, 0.16, 0.06), frame * CFrame.new(side * 0.55, h - 0.06, -d / 2 - 0.02), HANDLE, Enum.Material.Metal, model)
	end
	ShapeKit.Detail(Vector3.new(0.26, 0.03, 0.4), frame * CFrame.new(0.45, 0.06, -d / 2 - 0.26) * CFrame.Angles(0, 0.4, 0), Color3.fromRGB(240, 232, 208), Enum.Material.Cardboard, model)
end

-- 공용상자: 상자에 푸른 천과 나무토막·돌 표시를 더해 구분되게
local function buildSharedChest(frame: CFrame, model: Model)
	buildChest(frame, model)
	ShapeKit.Detail(Vector3.new(1.6, 1.3, 0.08), frame * CFrame.new(0, 0.85, -1.46), Color3.fromRGB(56, 118, 176), Enum.Material.Fabric, model)
	ShapeKit.Log(0.3, 0.9, frame * CFrame.new(-0.35, 0.8, -1.52) * CFrame.Angles(0, 0, math.rad(35)), Color3.fromRGB(126, 88, 56), model)
	ShapeKit.Blob(Vector3.new(0.55, 0.45, 0.2), frame * CFrame.new(0.4, 0.75, -1.5), Color3.fromRGB(150, 154, 162), Enum.Material.Slate, model)
end

local FISHED_SCALE = 0.5 -- 건져 올린 상자의 크기 (집의 상자가 1)

-- 다 만든 모양을 바닥의 가운데(frame)를 기준으로 키우거나 줄임. 뚜껑이 여닫히는 위치도 함께
local function resize(frame: CFrame, model: Model, scale: number)
	local function move(cframe: CFrame): CFrame
		local offset = frame:ToObjectSpace(cframe)
		return frame * (offset.Rotation + offset.Position * scale)
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Size *= scale
			part.CFrame = move(part.CFrame)
			for _, name in { "Closed", "Open" } do
				local place = part:GetAttribute(name)
				if place then
					part:SetAttribute(name, move(place))
				end
			end
		end
	end
end

ContainerBuilder.Resize = resize -- 야외시설(FacilityService)도 같은 방법으로 키움

-- 건져 올린 상자를 줄임. 물가의 좁은 곳에도 놓이므로 부딪히지 않게 함
local function shrinkChest(frame: CFrame, model: Model)
	resize(frame, model, FISHED_SCALE)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
		end
	end
end

-- 건져 올린 상자: 물에 오래 잠겨 해초와 따개비가 붙은 작은 상자
local function buildFishedChest(frame: CFrame, model: Model)
	buildChest(frame, model)
	for index, x in { -1.9, -0.7, 0.8, 1.8 } do
		ShapeKit.Detail(Vector3.new(0.3, 0.9 + index % 2 * 0.5, 0.08), frame * CFrame.new(x, 1.1, -1.5) * CFrame.Angles(0, 0, math.rad(index * 9 - 22)), Color3.fromRGB(62, 104, 58), Enum.Material.Grass, model)
		ShapeKit.Blob(Vector3.new(0.35, 0.3, 0.25), frame * CFrame.new(-x, 0.3, -1.45), Color3.fromRGB(196, 190, 172), Enum.Material.Slate, model)
	end
	shrinkChest(frame, model)
end

-- 금장식과 보석이 달리고 은은하게 빛나며 반짝이는 상자. body, lid: 몸통과 뚜껑의 색
local function buildShinyChest(frame: CFrame, model: Model, body: Color3, lid: Color3, glow: Color3)
	buildChest(frame, model)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			if part.Material == Enum.Material.Metal or part.Material == Enum.Material.Fabric then
				part.Color, part.Material = Color3.fromRGB(255, 200, 60), Enum.Material.Metal
			else
				part.Color = if part.Name == "Moving" then lid else body
			end
		end
	end
	for index, x in { -0.9, 0, 0.9 } do
		local colors = { Color3.fromRGB(80, 220, 255), Color3.fromRGB(255, 80, 120), Color3.fromRGB(110, 255, 150) }
		ShapeKit.Blob(Vector3.new(0.45, 0.45, 0.3), frame * CFrame.new(x, 0.75, -1.45), colors[index], Enum.Material.Neon, model)
	end
	shrinkChest(frame, model)
	local base = model:FindFirstChild("Bottom") :: BasePart
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = glow, 10, 1.5
	light.Parent = base
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkles.Color = ColorSequence.new(glow)
	sparkles.LightEmission = 1
	sparkles.Size = NumberSequence.new(0.25, 0)
	sparkles.Lifetime = NumberRange.new(0.8, 1.4)
	sparkles.Speed = NumberRange.new(1, 2)
	sparkles.SpreadAngle = Vector2.new(60, 60)
	sparkles.Rate = 10
	sparkles.Parent = base
end

-- 화려한 상자: 보랏빛
local function buildFancyChest(frame: CFrame, model: Model)
	buildShinyChest(frame, model, Color3.fromRGB(134, 58, 176), Color3.fromRGB(112, 44, 150), Color3.fromRGB(255, 220, 125))
end

-- 전설의 상자: 얼음처럼 푸른빛
local function buildLegendChest(frame: CFrame, model: Model)
	buildShinyChest(frame, model, Color3.fromRGB(52, 128, 190), Color3.fromRGB(34, 92, 156), Color3.fromRGB(150, 230, 255))
end

-- 썰매: 휘어 올라간 날 두 개 위에 널빤지. 앞쪽(-Z)에 밧줄을 묶음. Base 는 다른 파트를 붙이는 기준 (SledService)
local function buildSled(frame: CFrame, model: Model)
	makePart("Base", Vector3.new(3.8, 0.25, 6), frame * CFrame.new(0, 0.95, 0), WOOD, Enum.Material.WoodPlanks, model)
	for i = -2, 2 do -- 널빤지 사이의 틈
		ShapeKit.Detail(Vector3.new(0.08, 0.28, 6.02), frame * CFrame.new(i * 0.72 + 0.36, 0.95, 0), DARK_WOOD, Enum.Material.Wood, model)
	end
	for _, side in { -1, 1 } do
		ShapeKit.Detail(Vector3.new(0.25, 0.3, 6.4), frame * CFrame.new(side * 1.5, 0.15, 0.1), DARK_WOOD, Enum.Material.Wood, model)
		ShapeKit.Detail(Vector3.new(0.27, 0.08, 6.4), frame * CFrame.new(side * 1.5, 0.03, 0.1), METAL, Enum.Material.Metal, model)
		ShapeKit.Detail(Vector3.new(0.25, 0.3, 1), frame * CFrame.new(side * 1.5, 0.38, -3.45) * CFrame.Angles(math.rad(32), 0, 0), DARK_WOOD, Enum.Material.Wood, model)
		ShapeKit.Detail(Vector3.new(0.25, 0.3, 0.9), frame * CFrame.new(side * 1.5, 0.98, -3.95) * CFrame.Angles(math.rad(68), 0, 0), DARK_WOOD, Enum.Material.Wood, model)
		for _, z in { -2.2, 0, 2.2 } do
			ShapeKit.Detail(Vector3.new(0.22, 0.6, 0.3), frame * CFrame.new(side * 1.5, 0.55, z), DARK_WOOD, Enum.Material.Wood, model)
		end
		ShapeKit.Rod(0.16, 5.6, frame * CFrame.new(side * 1.85, 1.6, 0) * CFrame.Angles(math.pi / 2, 0, 0), DARK_WOOD, Enum.Material.Wood, model) -- 옆 난간
		for _, z in { -2.6, 0, 2.6 } do
			ShapeKit.Detail(Vector3.new(0.14, 0.6, 0.14), frame * CFrame.new(side * 1.85, 1.3, z), DARK_WOOD, Enum.Material.Wood, model)
		end
	end
	ShapeKit.Rod(0.22, 3.2, frame * CFrame.new(0, 1.3, -4.1) * CFrame.Angles(0, 0, math.pi / 2), DARK_WOOD, Enum.Material.Wood, model) -- 날 끝을 잇는 막대
end

-- 건조대: 기둥 네 개에 가로대 세 줄, 한 줄에 네 칸. 칸마다 걸릴 조각(Strand1 ~ Strand12)은 투명하게 만들어 두고 DryingService 가 보여 줌
local function buildDryingRack(frame: CFrame, model: Model)
	local w, h, d = 4.6, 4.4, 1.8
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			makePart("Post", Vector3.new(0.3, h, 0.3), frame * CFrame.new(x * w / 2, h / 2, z * d / 2), DARK_WOOD, Enum.Material.Wood, model)
		end
		for _, y in { 0.7, h - 0.3 } do -- 위쪽은 가운데 가로대까지 받침
			ShapeKit.Rod(0.2, d, frame * CFrame.new(x * w / 2, y, 0) * CFrame.Angles(math.pi / 2, 0, 0), WOOD, Enum.Material.Wood, model)
		end
	end
	for row, z in { -0.8, 0, 0.8 } do
		ShapeKit.Rod(0.22, w + 0.7, frame * CFrame.new(0, h - 0.25, z) * CFrame.Angles(0, 0, math.pi / 2), WOOD, Enum.Material.Wood, model)
		for index = 1, 4 do
			local hang = Vector3.new((index - 2.5) * 1.05, h - 0.3, z)
			local strand = makePart("Strand" .. (row - 1) * 4 + index, Vector3.new(0.2, 1, 0.2), frame * CFrame.new(hang), WOOD, Enum.Material.Fabric, model)
			strand:SetAttribute("Hang", hang)
			strand.Transparency = 1
			strand.CanCollide, strand.CanQuery, strand.CanTouch = false, false, false
		end
	end
end

local BUILDERS = { DryingRack = buildDryingRack, Cabinet = buildCabinet, Drawers = buildDrawers, Chest = buildChest, SharedChest = buildSharedChest, FishedChest = buildFishedChest, FancyChest = buildFancyChest, LegendChest = buildLegendChest, Suitcase = buildSuitcase, MySuitcase = buildSuitcase, Sled = buildSled }
ContainerBuilder.Builders = BUILDERS :: { [string]: (CFrame, Model) -> () } -- 야외 보관함은 FacilityService 가 여기에 더함

-- "열기" 프롬프트를 part 에 붙임. action: 열기 대신 쓸 말 (잡은 동물은 "확인")
-- 한 번이라도 열어 봤으면 이름 아래에 "확인완료(남은 개수)" 표시. 내용물이 바뀌면 숫자도 바뀜
function ContainerBuilder.AddPrompt(model: Model, part: BasePart, name: string, onOpen: (Player, Model) -> (), action: string?)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Style = Enum.ProximityPromptStyle.Custom -- 안내는 클라이언트의 PromptBar 가 화면 아래에 그림
	prompt.ActionText = action or "열기"
	prompt.ObjectText = name
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		onOpen(player, model)
	end)
	model.AttributeChanged:Connect(function()
		prompt.ActionText = if model:GetAttribute("Checked")
			then string.format(if action then "확인완료(%d)" else "열기 · 확인완료(%d)", Inventory.CountAll(model))
			else action or "열기"
	end)
end

-- 가구 하나 만들기. kind 는 GameConfig.Containers.Kinds 의 이름
function ContainerBuilder.Create(kind: string, frame: CFrame, parent: Instance, onOpen: (Player, Model) -> ()): Model
	local config = GameConfig.Containers.Kinds[kind]
	local model = Instance.new("Model")
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- 스트리밍: 부품이 따로 나타나지 않고 통째로
	model.Name = kind
	BUILDERS[kind](frame, model)
	if config.Scale then
		resize(frame, model, config.Scale)
	end
	model.WorldPivot = frame
	model:SetAttribute("DisplayName", config.Name)
	model:SetAttribute("StackScale", config.StackScale)
	Inventory.Setup(model, config.Capacity)

	-- 프롬프트는 가구 앞쪽의 보이지 않는 점에 붙임
	local point = makePart("PromptPoint", Vector3.new(0.2, 0.2, 0.2), frame * CFrame.new(0, 2.2, -1.5), WOOD, Enum.Material.Wood, model)
	point.Transparency = 1
	point.CanCollide = false
	point.CanQuery = false
	ContainerBuilder.AddPrompt(model, point, config.Name, onOpen)
	if model:FindFirstChild("Moving") then
		CollectionService:AddTag(model, "Doors") -- 문·서랍·뚜껑은 클라이언트의 ContainerDoors 가 여닫음
	end
	model.Parent = parent
	return model
end

-- 맵 에디터: 가구를 통째로 옮김. 여닫히는 자리(Closed / Open)도 함께 옮겨서 뚜껑이 예전 자리로 날아가지 않게 함
function ContainerBuilder.Move(model: Model, frame: CFrame)
	local shift = frame * model:GetPivot():Inverse()
	model:PivotTo(frame)
	for _, part in model:GetChildren() do
		for _, name in { "Closed", "Open" } do
			local place = part:GetAttribute(name)
			if place then
				part:SetAttribute(name, shift * place)
			end
		end
	end
end

return ContainerBuilder
