-- ServerScriptService -> BuildService (ModuleScript)
-- 로컬 파일: src/server/BuildService.luau
--
-- 건축기술: 플레이어가 재료로 짓는 집. 부품 목록과 놓는 규칙은 ReplicatedStorage 의 BuildCatalog
--   자리·거리·재료·짓는 시간·철거를 모두 서버가 판단. 지은 것은 새 판이 시작되면 사라짐
--   부품마다 Workspace.Buildings 안의 Model. 속성 Key, Kind, X, Z, Level, Turn, Base 를 클라이언트가 미리보기에 사용
--   짓는 동안 플레이어 속성 BuildEndsAt(끝나는 서버 시각, 아니면 0), BuildSeconds(걸리는 시간)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local BuildCatalog = require(ReplicatedStorage:WaitForChild("BuildCatalog"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))
local SwingMotions = require(ReplicatedStorage:WaitForChild("SwingMotions"))
local ContainerBuilder = require(ServerScriptService:WaitForChild("ContainerBuilder"))
local GameConfig = require(ServerScriptService:WaitForChild("GameConfig"))
local CrystalShape = require(ServerScriptService:WaitForChild("CrystalShape"))
local CampBuilder = require(ServerScriptService:WaitForChild("CampBuilder"))
local LandscapeBuilder = require(ServerScriptService:WaitForChild("LandscapeBuilder"))
local PropService = require(ServerScriptService:WaitForChild("PropService"))
local ShapeKit = require(ServerScriptService:WaitForChild("ShapeKit"))
local SkillService = require(ServerScriptService:WaitForChild("SkillService"))

local BuildService = {}

local Config = GameConfig.Building
local CELL = BuildCatalog.Cell
local WOOD, PLANKS, STONE = Enum.Material.Wood, Enum.Material.WoodPlanks, Enum.Material.Cobblestone
local LOG_COLOR, DARK_WOOD, FLOOR_COLOR = Color3.fromRGB(134, 98, 66), Color3.fromRGB(86, 60, 42), Color3.fromRGB(156, 118, 80)
local STONE_COLOR, SNOW_COLOR = Color3.fromRGB(132, 135, 142), Color3.fromRGB(236, 243, 250)
local GRANITE_COLOR = Color3.fromRGB(150, 141, 140)
local FIRE_COLOR, ASH_COLOR = Color3.fromRGB(255, 130, 45), Color3.fromRGB(52, 48, 46)

local folder = Instance.new("Folder")
folder.Name = "Buildings"
folder.Parent = workspace

local pieces: { [string]: any } = {} -- BuildCatalog.Piece 에 Key, Model, Paid(쓴 재료), 벽난로는 Seconds·Kept·Coal(남은 시간 가운데 석탄으로 타는 시간)·Ember·Prompt 를 더한 것
local pieceCount = 0
local jobs: { [Player]: { IsCancelled: boolean } } = {} -- 짓고 있는 작업
local lastRemove: { [Player]: number } = {}
local runId = 0 -- 새 판이 시작되면 바뀜. 짓던 것을 취소할 때 사용
Players.PlayerRemoving:Connect(function(player)
	jobs[player] = nil
	lastRemove[player] = nil
end)

-- 망치를 한 번 씀. 닳고 부서지는 것은 MainGameServer 가 처리하므로 시작할 때 넣어 줌
local onUseTool: (Player) -> () = function() end
function BuildService.SetToolHandler(handler: (Player) -> ())
	onUseTool = handler
end

-- 새로 하나를 다 지었을 때 (바꿔 지은 것은 제외). 임무가 세는 데 씀
local onBuilt: (Player, string, Model) -> () = function() end
local onRemoved: (Player, string) -> () = function() end
function BuildService.SetBuiltHandler(builtHandler: (Player, string, Model) -> (), removedHandler: (Player, string) -> ())
	onBuilt, onRemoved = builtHandler, removedHandler
end

-- 공용상자를 열었을 때 (창을 띄우는 것은 MainGameServer 가 처리)
local onOpenChest: (Player, Model) -> () = function() end
function BuildService.SetChestHandler(handler: (Player, Model) -> ())
	onOpenChest = handler
end

function BuildService.IsChest(container: Instance): boolean
	return container:IsDescendantOf(folder) and CollectionService:HasTag(container, "SharedChest")
end

local function notify(player: Player, message: string, color: string)
	GameEvent:FireClient(player, "Notify", { Message = message, Color = color })
end

local function makePart(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- =========================================================================
-- 부품 모양
-- =========================================================================
local function addPrompt(parent: Instance, action: string, object: string): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Style = Enum.ProximityPromptStyle.Custom -- 안내는 클라이언트의 PromptBar 가 화면 아래에 그림
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	return prompt
end

-- 벽: 나무는 통나무 줄무늬와 기둥, 돌은 튀어나온 돌덩이, 화강암은 반듯하게 쌓은 큰 벽돌. material: BuildCatalog.GetMaterial
local function decorateWall(frame: CFrame, size: Vector3, at: CFrame, material: string, model: Instance)
	local center = frame * at
	if material == "Granite" then
		for row = 0, math.max(1, math.round(size.Y / 2)) - 1 do
			local height = size.Y / math.max(1, math.round(size.Y / 2))
			local count = math.max(1, math.round(size.X / 3))
			local width = size.X / count
			for column = 0, count - 1 do
				if (row + column) % 2 == 0 then -- 한 장씩 걸러 살짝 튀어나오게 해서 줄눈처럼 보임
					local block = Vector3.new(width - 0.12, height - 0.12, size.Z + 0.14)
					ShapeKit.Detail(block, center * CFrame.new(-size.X / 2 + (column + 0.5) * width, -size.Y / 2 + (row + 0.5) * height, 0), ShapeKit.Vary(GRANITE_COLOR, 0.07), Enum.Material.Granite, model)
				end
			end
		end
		return
	elseif material == "Stone" then
		for y = -size.Y / 2 + 1, size.Y / 2 - 0.8, 2 do
			for x = -size.X / 2 + 0.8, size.X / 2 - 0.8, 2.6 do
				if math.random() < 0.45 then
					local block = Vector3.new(1.2 + math.random() * 0.5, 1 + math.random() * 0.4, size.Z + 0.16)
					ShapeKit.Detail(block, center * CFrame.new(x, y, 0), ShapeKit.Vary(STONE_COLOR, 0.12), Enum.Material.Slate, model)
				end
			end
		end
		return
	end
	for y = -size.Y / 2 + 1, size.Y / 2 - 0.5, 2 do -- 통나무 사이의 어두운 틈
		ShapeKit.Detail(Vector3.new(size.X, 0.14, size.Z + 0.08), center * CFrame.new(0, y, 0), DARK_WOOD, WOOD, model)
	end
end

-- 문의 한쪽(side: -1 이면 -Z, 1 이면 +Z)이 얼마나 집 안에 가까운지. 막힌 방 3, 지붕이 있는 바닥 2, 바닥만 1, 바닥 없음 0
local function getInsideScore(frame: CFrame, level: number, side: number): number
	local spot = (frame * CFrame.new(0, 3, side * 3)).Position
	local x, z = BuildCatalog.GetCellAt(spot)
	if not BuildCatalog.HasFloor(pieces, x, z, level) then
		return 0
	elseif BuildService.GetRoom(spot).Warmth > 0 then
		return 3
	end
	return if pieces[BuildCatalog.GetKey("Top", x, z, level, 0)] then 2 else 1
end

-- 문이 열릴 쪽: 집 바깥. 방과 방 사이처럼 안팎을 가릴 수 없으면 여는 사람의 반대쪽
local function getOpenSide(frame: CFrame, level: number, player: Player): number
	local back, front = getInsideScore(frame, level, -1), getInsideScore(frame, level, 1)
	if back ~= front then
		return if back < front then -1 else 1
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root and frame:PointToObjectSpace(root.Position).Z < 0 then 1 else -1
end

local function buildDoor(frame: CFrame, isStone: boolean, level: number, model: Model)
	local door = Instance.new("Model") -- 경첩을 축으로 문짝 전체를 돌림
	door.Name = "Door"
	local hinge = frame * CFrame.new(-2.5, 0, 0)
	local panel = makePart("Panel", Vector3.new(4.9, 7.9, 0.4), frame * CFrame.new(0, 3.98, 0), Color3.fromRGB(116, 78, 50), PLANKS, door)
	for _, y in { 1.4, 6.6 } do
		ShapeKit.Detail(Vector3.new(4.6, 0.5, 0.56), frame * CFrame.new(0, y, 0), DARK_WOOD, WOOD, door)
	end
	ShapeKit.Blob(Vector3.new(0.45, 0.45, 1), frame * CFrame.new(1.9, 4, 0), if isStone then Color3.fromRGB(70, 72, 78) else Color3.fromRGB(186, 150, 92), Enum.Material.Metal, door)
	door.WorldPivot = hinge
	door.Parent = model
	local prompt = addPrompt(panel, "열기", "문")
	local isOpen = false
	prompt.Triggered:Connect(function(player)
		if player:GetAttribute("Downed") then
			return
		end
		isOpen = not isOpen
		prompt.ActionText = if isOpen then "닫기" else "열기"
		local angle = if isOpen then math.rad(-100) * getOpenSide(frame, level, player) else 0 -- 각도가 +면 -Z 쪽으로 열림
		door:PivotTo(hinge * CFrame.Angles(0, angle, 0))
	end)
end

-- 바닥이 땅보다 높으면 문 바깥에 걸어 올라올 경사로를 놓음
local function buildDoorRamp(frame: CFrame, piece: any, model: Model)
	if piece.Level ~= 1 then
		return
	end
	for _, side in { -1, 1 } do
		local outside = frame * CFrame.new(0, 0, side * 3)
		local x, z = BuildCatalog.GetCellAt(outside.Position)
		local ground = BuildCatalog.GetGround(outside.X, outside.Z)
		if not ground or BuildCatalog.HasFloor(pieces, x, z, 1) or piece.Base - ground < 0.8 then
			continue
		end
		local length = math.max(3, (piece.Base - ground) * 1.4)
		local far = frame * CFrame.new(0, 0, side * length)
		local rise = piece.Base - math.min(ground, BuildCatalog.GetGround(far.X, far.Z) or ground) + 0.3
		local slope = math.sqrt(length * length + rise * rise)
		-- 문 앞에서 바깥(-Z)으로 내려가게 돌려 놓음
		local start = frame * CFrame.new(0, 0, side * 0.45) * CFrame.Angles(0, if side == 1 then math.pi else 0, 0)
		local ramp = start * CFrame.Angles(-math.atan2(rise, length), 0, 0) * CFrame.new(0, -0.2, -slope / 2)
		makePart("Ramp", Vector3.new(4.6, 0.4, slope), ramp, FLOOR_COLOR, PLANKS, model)
	end
end

-- 벽 조명: 나무 받침에서 나온 팔 위에 수정 조각이 서 있음. frame: 벽에 닿는 자리이고 +Z 가 방 쪽
local function buildLamp(frame: CFrame, model: Model)
	local plate = makePart("Lamp", Vector3.new(0.9, 2, 0.24), frame * CFrame.new(0, 0, 0.12), DARK_WOOD, WOOD, model) -- 철거할 때 가리킬 수 있는 것은 이 판
	plate.CanCollide = false
	ShapeKit.Detail(Vector3.new(0.28, 0.28, 1.1), frame * CFrame.new(0, -0.55, 0.7), LOG_COLOR, WOOD, model)
	ShapeKit.Detail(Vector3.new(0.2, 0.2, 0.95), frame * CFrame.new(0, -0.75, 0.5) * CFrame.Angles(math.rad(-40), 0, 0), LOG_COLOR, WOOD, model)
	ShapeKit.Detail(Vector3.new(0.8, 0.22, 0.8), frame * CFrame.new(0, -0.35, 0.95), DARK_WOOD, WOOD, model)
	local crystal = GameConfig.CaveCrystal
	for _, pillar in { { 0.5, 1.5, 0, 0, 0 }, { 0.34, 0.95, -0.2, 0.08, 20 }, { 0.3, 0.8, 0.22, -0.06, -24 } } do
		CrystalShape.AddPillar(pillar[1], pillar[2], frame * CFrame.new(pillar[3], -0.3, 0.95 + pillar[4]) * CFrame.Angles(0, 0, math.rad(pillar[5])), if pillar[1] > 0.4 then crystal.Color else crystal.DeepColor, model)
	end
	local light = Instance.new("PointLight")
	light.Color = crystal.Color
	light.Range, light.Brightness = GameConfig.WallLamp.Range, GameConfig.WallLamp.Brightness
	local source = ShapeKit.Detail(Vector3.one * 0.2, frame * CFrame.new(0, 0.3, 1.8), crystal.Color, Enum.Material.Neon, model) -- 빛이 벽에 묻히지 않게 조금 앞에서
	source.Transparency = 1
	light.Parent = source
end

-- 지붕과 굴뚝: 이웃에 맞춘 모양을 Shape 폴더에 그림. 모양이 그대로면 아무것도 하지 않음
local function drawShape(piece: any)
	local info = BuildCatalog.ById[piece.Kind]
	local boxes, name = BuildCatalog.GetBoxes(pieces, info, piece.X, piece.Z, piece.Level, piece.Turn)
	if piece.ShapeName == name then
		return
	end
	piece.ShapeName = name
	local old = piece.Model:FindFirstChild("Shape")
	if old then
		old:Destroy()
	end
	local shape = Instance.new("Folder")
	shape.Name = "Shape"
	local frame = BuildCatalog.GetFrame(info, piece.X, piece.Z, piece.Level, piece.Turn, piece.Base)
	if info.Id == "Roof" then
		for _, box in boxes do
			local part = makePart("Roof", box[1], frame * box[2], FLOOR_COLOR, PLANKS, shape)
			part.Shape = if box[3] == "Wedge" then Enum.PartType.Wedge else Enum.PartType.Block
		end
		for _, box in BuildCatalog.GetBoxes(pieces, info, piece.X, piece.Z, piece.Level, piece.Turn, true) do
			local snow = ShapeKit.Detail(box[1], frame * box[2], SNOW_COLOR, Enum.Material.Snow, shape)
			snow.Shape = if box[3] == "Wedge" then Enum.PartType.Wedge else Enum.PartType.Block
		end
	else
		for _, box in boxes do
			local isCap = box[3] == "Cap"
			local part = makePart(box[3], box[1], frame * box[2], if isCap then Color3.fromRGB(104, 106, 112) else STONE_COLOR, if isCap then Enum.Material.Slate else STONE, shape)
			if isCap then
				local smoke = Instance.new("Smoke") -- 아래 벽난로가 타는 동안에만 나옴
				smoke.Color = Color3.fromRGB(190, 190, 196)
				smoke.Opacity, smoke.Size, smoke.RiseVelocity = 0.15, 1.5, 6
				smoke.Enabled = false
				smoke.Parent = part
				piece.Smoke = smoke
			else
				decorateWall(frame, box[1], box[2], "Stone", shape)
			end
		end
	end
	shape.Parent = piece.Model
end

-- 부품이 생기거나 없어진 칸과 이웃 칸의 지붕, 굴뚝을 다시 맞춤
local function refreshShapes(x: number, z: number)
	for level = 1, 2 do
		for dx = -1, 1 do
			for dz = -1, 1 do
				for _, place in { "Top", "Chimney" } do
					local piece = pieces[BuildCatalog.GetKey(place, x + dx, z + dz, level, 0)]
					if piece and piece.Kind ~= "UpperFloor" then
						drawShape(piece)
					end
				end
			end
		end
	end
end

local FLAME_SIZE, LIGHT_RANGE = 4, 26 -- 벽난로가 가장 셀 때
local function setFireplace(piece: any, seconds: number)
	local lit, wasLit = seconds > 0, piece.Model:GetAttribute("Lit")
	piece.Seconds = seconds
	piece.Model:SetAttribute("BurnSeconds", math.ceil(seconds)) -- 불 메뉴에 나오는 남은 시간
	piece.Model:SetAttribute("IsCoal", lit and piece.Coal > 0)
	piece.Prompt.ObjectText = if lit then string.format("벽난로 (%d초 남음)", math.ceil(seconds)) else "꺼진 벽난로"
	if lit then
		CampBuilder.ShrinkFlame(piece.Ember, seconds, FLAME_SIZE, LIGHT_RANGE)
	end
	if lit == wasLit then
		return
	end
	piece.Model:SetAttribute("Lit", lit)
	piece.Ember.Material = if lit then Enum.Material.Neon else Enum.Material.Slate
	piece.Ember.Color = if lit then FIRE_COLOR else ASH_COLOR
	for _, effect in piece.Ember:GetChildren() do
		if effect:IsA("Fire") or effect:IsA("PointLight") then
			effect.Enabled = lit
		end
	end
end

local function buildFireplace(frame: CFrame, piece: any, model: Model)
	for y = 0.6, 4.6, 1.3 do
		for _, side in { -1, 1 } do
			ShapeKit.Detail(Vector3.new(1.3, 1, 0.3), frame * CFrame.new(side * 2.3, y, -2.5), ShapeKit.Vary(STONE_COLOR, 0.12), Enum.Material.Slate, model)
		end
	end
	ShapeKit.Detail(Vector3.new(6.6, 0.5, 3.6), frame * CFrame.new(0, 5.1, -3.9), DARK_WOOD, WOOD, model) -- 선반
	ShapeKit.Detail(Vector3.new(3.2, 3, 0.2), frame * CFrame.new(0, 1.8, -2.45), Color3.fromRGB(28, 26, 28), Enum.Material.Slate, model) -- 아궁이
	ShapeKit.Detail(Vector3.new(4.6, 0.25, 1.6), frame * CFrame.new(0, 0.12, -1.8), STONE_COLOR, Enum.Material.Slate, model)
	for i = -1, 1 do
		ShapeKit.Log(0.5, 2.4, frame * CFrame.new(0, 0.5 + math.abs(i) * -0.05, -1.95 + i * 0.4) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(84, 58, 40), model)
	end
	local ember = makePart("Ember", Vector3.new(2.2, 0.5, 0.7), frame * CFrame.new(0, 0.75, -2), ASH_COLOR, Enum.Material.Slate, model)
	ember.CanCollide = false
	local flame = Instance.new("Fire")
	flame.Size, flame.Heat = FLAME_SIZE, 5
	flame.Parent = ember
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 160, 80)
	light.Range, light.Brightness = LIGHT_RANGE, 2
	light.Parent = ember
	piece.Ember = ember
	piece.Prompt = addPrompt(ember, "불 다루기", "꺼진 벽난로") -- 메뉴는 클라이언트의 FireMenu 가 띄움
	piece.Kept, piece.Coal = 0, 0
	model:SetAttribute("FireName", "벽난로")
	CollectionService:AddTag(model, "FireSource")
	setFireplace(piece, 0)
end

-- parent: 견본을 만들 때만 적음. 없으면 Workspace.Buildings
local function buildModel(info: any, piece: any, parent: Instance?): Model
	local model = Instance.new("Model")
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- 스트리밍: 부품이 따로 나타나지 않고 통째로
	model.Name = info.Id
	for _, name in { "Key", "Kind", "X", "Z", "Level", "Turn", "Base" } do
		model:SetAttribute(name, piece[name])
	end
	piece.Model = model
	local isStone, material = info.IsStone == true, BuildCatalog.GetMaterial(info)
	local wallColor = if material == "Granite" then GRANITE_COLOR elseif isStone then STONE_COLOR else LOG_COLOR
	local wallMaterial = if material == "Granite" then Enum.Material.Granite elseif isStone then STONE else WOOD
	local frame = BuildCatalog.GetFrame(info, piece.X, piece.Z, piece.Level, piece.Turn, piece.Base)
	model.WorldPivot = frame
	for _, box in BuildCatalog.Boxes[info.Id] or {} do -- 지붕과 굴뚝은 refreshShapes 가 그림
		local size, at, role = box[1], box[2], box[3]
		if role == "Door" then
			buildDoor(frame, isStone, piece.Level, model)
		elseif role == "Glass" then
			local glass = makePart("Glass", size, frame * at, Color3.fromRGB(190, 220, 236), Enum.Material.Glass, model)
			glass.Transparency = 0.6
			ShapeKit.Detail(Vector3.new(0.2, 4, 0.3), frame * at, DARK_WOOD, WOOD, model)
			ShapeKit.Detail(Vector3.new(4, 0.2, 0.3), frame * at, DARK_WOOD, WOOD, model)
		elseif role == "Wall" then
			makePart("Wall", size, frame * at, wallColor, wallMaterial, model)
			decorateWall(frame, size, at, material, model)
		elseif role == "Lamp" then
			buildLamp(frame * BuildCatalog.LampFrame, model)
		elseif role == "Hearth" then
			makePart(role, size, frame * at, STONE_COLOR, STONE, model)
		elseif role == "Chest" then
			local chest = ContainerBuilder.Create("SharedChest", frame * BuildCatalog.ChestFrame, model, onOpenChest)
			CollectionService:AddTag(chest, "SharedChest")
			piece.Chest = chest
		else -- 바닥, 천장, 계단
			makePart(role, size, frame * at, FLOOR_COLOR, PLANKS, model)
		end
	end

	if info.Place == "Edge" then
		for _, side in { -1, 1 } do -- 모서리 기둥. 돌 기둥이 조금 굵어서 나무 기둥과 겹쳐도 깜빡이지 않음
			local width = if material == "Granite" then 1.4 elseif isStone then 1.3 else 1.15
			ShapeKit.Detail(Vector3.new(width, BuildCatalog.WallHeight, width), frame * CFrame.new(side * CELL / 2, BuildCatalog.WallHeight / 2, 0), if isStone then wallColor else DARK_WOOD, wallMaterial, model)
		end
		if info.Id == "DoorWall" or info.Id == "StoneDoor" or info.Id == "GraniteDoor" then
			buildDoorRamp(frame, piece, model)
		end
	elseif info.Id == "Floor" then
		-- 땅까지 이어지는 받침. 밑으로 들어가지 못하게 막음
		local _, low = BuildCatalog.GetGroundRange(piece.X, piece.Z)
		local depth = piece.Base - 1 - ((low or piece.Base) - 1)
		if depth > 0.1 then
			makePart("Foundation", Vector3.new(CELL - 0.4, depth, CELL - 0.4), frame * CFrame.new(0, -1 - depth / 2, 0), Color3.fromRGB(110, 112, 118), STONE, model)
		end
	elseif info.Id == "Stairs" then
		for i = 1, 11 do -- 디딤판. 실제로 밟는 것은 보이지 않게 이어진 경사
			local t = (i - 0.5) / 11
			ShapeKit.Detail(Vector3.new(5.2, 0.35, 1.3), frame * CFrame.new(0, t * BuildCatalog.LevelHeight, CELL / 2 - t * CELL), DARK_WOOD, PLANKS, model)
		end
		for _, side in { -1, 1 } do
			ShapeKit.Detail(Vector3.new(0.3, 1, BuildCatalog.RampLength - 0.3), frame * CFrame.new(side * 2.6, BuildCatalog.LevelHeight / 2, 0) * CFrame.Angles(BuildCatalog.RampAngle, 0, 0), LOG_COLOR, WOOD, model)
		end
	elseif info.Id == "Fireplace" then
		buildFireplace(frame, piece, model)
	end
	model.Parent = parent or folder
	return model
end

-- 건축 메뉴의 아이콘에 쓸 견본: 부품마다 실제로 짓는 모양을 하나씩 만들어 ReplicatedStorage.BuildSamples 에 둠 (BuildUI 가 그림)
-- 짓는 코드를 그대로 쓰므로, 부품의 모양을 바꾸거나 부품을 더하면 아이콘도 저절로 바뀜
local function buildSamples()
	local samples = Instance.new("Folder")
	samples.Name = "BuildSamples"
	for _, info in BuildCatalog.List do
		local far = 2000 -- 섬에서 멀리 떨어진 칸. 땅이나 이웃 부품에 맞춰 모양이 바뀌지 않음
		local piece: any = { Key = "Sample", Kind = info.Id, X = far, Z = far, Level = 1, Turn = if info.Place == "Edge" then 1 else 0, Base = 0 }
		local model = buildModel(info, piece, samples)
		if info.Id == "Roof" or info.Id == "Chimney" then
			drawShape(piece)
		end
		for _, item in model:GetDescendants() do -- 모양만 남김
			if item:IsA("ProximityPrompt") or item:IsA("Fire") or item:IsA("Light") or item:IsA("Smoke") then
				item:Destroy()
			end
		end
		for _, item in { model, table.unpack(model:GetDescendants()) } do
			for _, tag in CollectionService:GetTags(item) do -- 진짜 불이나 공용상자로 세지 않게
				CollectionService:RemoveTag(item, tag)
			end
		end
		model:PivotTo(CFrame.new())
	end
	samples.Parent = ReplicatedStorage
end
buildSamples()

-- =========================================================================
-- 짓기 / 철거
-- =========================================================================
-- 부품 수를 바꾸고, 더 지을 수 없으면 폴더의 속성 IsFull 로 알림 (BuildUI 가 미리 보여 줌)
local function setPieceCount(count: number)
	pieceCount = count
	folder:SetAttribute("IsFull", count >= Config.MaxPieces)
end

-- 재료가 충분한지, 모자라면 처음으로 모자란 재료의 Id
local function hasCost(player: Player, position: Vector3, cost: { any }): (boolean, string?)
	local sources = BuildCatalog.GetSources(player, position)
	for _, entry in cost do
		if BuildCatalog.CountIn(sources, entry[1]) < entry[2] then
			return false, entry[1]
		end
	end
	return true
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 or player:GetAttribute("Downed") then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function isNear(root: BasePart, frame: CFrame): boolean
	local offset = root.Position - frame.Position
	return Vector3.new(offset.X, 0, offset.Z).Magnitude <= BuildCatalog.Reach and math.abs(offset.Y) <= BuildCatalog.LevelHeight + 7
end

-- 바닥을 놓은 자리에 서 있던 사람을 바닥 위로 올림
local function liftPlayers(piece: any)
	for _, player in Players:GetPlayers() do
		local root = getRoot(player)
		if root then
			local x, z = BuildCatalog.GetCellAt(root.Position)
			local feet = root.Position.Y - 3
			if x == piece.X and z == piece.Z and feet < piece.Base and feet > piece.Base - 12 then
				(player.Character :: Model):PivotTo(root.CFrame + Vector3.new(0, piece.Base - feet + 0.5, 0))
			end
		end
	end
end

-- 지금 지을 수 있는지 모두 확인. 지을 수 있으면 재료 목록, 1층 높이, 바꿔 짓는 것인지
local function validate(player: Player, info: any, x: number, z: number, level: number, turn: number): ({ any }?, number, boolean)
	local root = getRoot(player)
	if not root then
		return nil, 0, false
	end
	if not BuildCatalog.IsHoldingTool(player) then
		notify(player, "🔨 망치를 손에 들고 있어야 지을 수 있어요!", "#FCA5A5")
		return nil, 0, false
	end
	local reason, base, isUpgrade = BuildCatalog.Check(pieces, info, x, z, level, turn)
	if LandscapeBuilder.IsInCave(root.Position) then
		reason = "동굴 안에는 지을 수 없어요"
	elseif pieceCount >= Config.MaxPieces and not isUpgrade then
		reason = "이 섬에는 더 지을 수 없어요"
	end
	if reason or not base then
		notify(player, string.format("🏗️ %s!", reason or "여기에는 지을 수 없어요"), "#FCA5A5")
		return nil, 0, false
	end
	if not isNear(root, BuildCatalog.GetFrame(info, x, z, level, turn, base)) then
		notify(player, "🏗️ 너무 멀어요!", "#FCA5A5")
		return nil, 0, false
	end
	local cost = BuildCatalog.GetCost(info, SkillCatalog.GetLevel(player, "Build"), isUpgrade)
	local isEnough, missing = hasCost(player, root.Position, cost)
	if not isEnough then
		notify(player, if missing == "Window" then "🪟 가까운 공용상자에 창문이 없어요! 부서진 집에서 떼어 와 넣으세요." elseif missing == "WallLamp" then "💡 벽 조명이 없어요! 제작 창에서 수정 조각으로 만드세요." else "🧺 가방과 가까운 공용상자에 재료가 모자라요!", "#FCA5A5")
		return nil, 0, false
	end
	return cost, base, isUpgrade
end

local function finish(player: Player, info: any, x: number, z: number, level: number, turn: number)
	local cost, base, isUpgrade = validate(player, info, x, z, level, turn) -- 짓는 동안 바뀌었을 수 있으므로 다시 확인
	if not cost then
		return
	end
	local key = BuildCatalog.GetKey(info.Place, x, z, level, turn)
	local paid: { [string]: number } = {}
	local old = pieces[key]
	if isUpgrade and old then
		paid = old.Paid
		old.Model:Destroy()
	else
		setPieceCount(pieceCount + 1)
	end
	-- 가방의 재료를 먼저 쓰고, 모자란 만큼 가까운 공용상자에서 꺼냄
	local sources = BuildCatalog.GetSources(player, (getRoot(player) :: BasePart).Position)
	for _, entry in cost do
		local left = entry[2]
		for _, source in sources do
			local taken = math.min(left, Inventory.Count(source, entry[1]))
			Inventory.Remove(source, entry[1], taken)
			left -= taken
		end
		paid[entry[1]] = (paid[entry[1]] or 0) + entry[2]
	end
	local piece = { Key = key, Kind = info.Id, X = x, Z = z, Level = level, Turn = turn, Base = base, Paid = paid }
	pieces[key] = piece
	buildModel(info, piece)
	refreshShapes(x, z)
	if info.Place == "Floor" then
		liftPlayers(piece)
		PropService.Settle(BuildCatalog.GetFrame(info, x, z, level, turn, base).Position, CELL, base)
	end
	onUseTool(player)
	SkillService.Use(player, "Build")
	if not isUpgrade then
		onBuilt(player, info.Id, (piece :: any).Model)
	end
end

local function isWhole(value: any, low: number, high: number): boolean
	return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

-- 짓고 있는지. 짓는 동안에는 걷는 속도가 0 (MainGameServer 의 속도 계산도 이것을 확인)
function BuildService.IsBuilding(player: Player): boolean
	return jobs[player] ~= nil
end

-- 걷거나 뛰어오르지 못하게 함. 돌려주는 함수를 부르면 풀림
local function holdStill(player: Player): () -> ()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return function() end
	end
	local speed, power, height = humanoid.WalkSpeed, humanoid.JumpPower, humanoid.JumpHeight
	humanoid.WalkSpeed, humanoid.JumpPower, humanoid.JumpHeight = 0, 0, 0
	return function()
		humanoid.WalkSpeed, humanoid.JumpPower, humanoid.JumpHeight = speed, power, height
	end
end

-- 클라이언트의 짓기 요청. 짓는 시간 동안 곁에 있어야 하고, 재료는 다 지었을 때 씀
function BuildService.Request(player: Player, kind: any, x: any, z: any, level: any, turn: any)
	local info = if type(kind) == "string" then BuildCatalog.ById[kind] else nil
	if not info or jobs[player] or not isWhole(x, -400, 400) or not isWhole(z, -400, 400) then
		return
	end
	local isOneLevel = info.Place == "Floor" or info.Id == "Stairs" or info.Id == "UpperFloor"
	if not isWhole(level, 1, if isOneLevel then 1 else 2) or not isWhole(turn, 0, if info.Place == "Edge" then 1 elseif info.Place == "Inside" or info.Place == "Lamp" or info.Place == "Storage" or info.Place == "Chimney" then 3 else 0) then
		return
	end
	local cost, base = validate(player, info, x, z, level, turn)
	if not cost then
		return
	end
	local job = { IsCancelled = false }
	jobs[player] = job
	local seconds = BuildCatalog.GetSeconds(info, SkillCatalog.GetLevel(player, "Build")) / BuildCatalog.GetToolWork(player)
	local startedRun, endsAt = runId, os.clock() + seconds
	local frame = BuildCatalog.GetFrame(info, x, z, level, turn, base)
	player:SetAttribute("BuildSeconds", seconds)
	player:SetAttribute("BuildEndsAt", workspace:GetServerTimeNow() + seconds)
	local nextHit, isStopped = 0, false
	local release = holdStill(player)
	while os.clock() < endsAt do
		local root = getRoot(player)
		if not root or not isNear(root, frame) or runId ~= startedRun or job.IsCancelled or not BuildCatalog.IsHoldingTool(player) then
			isStopped = true
			break
		end
		if os.clock() >= nextHit then
			nextHit = os.clock() + 0.7
			local tool = (player.Character :: Model):FindFirstChildOfClass("Tool")
			if tool then
				GameEvent:FireAllClients("Effect", { Kind = "Swing", Tool = tool }) -- 망치질 동작
			end
			GameEvent:FireAllClients("Effect", { Kind = "Build", Position = (frame * CFrame.new(math.random(-4, 4), math.random(0, 6), 0)).Position, IsStone = info.IsStone })
		end
		task.wait(math.min(0.2, math.max(0, endsAt - os.clock())))
	end
	jobs[player] = nil
	release()
	if not player.Parent then
		return
	end
	player:SetAttribute("BuildEndsAt", 0)
	if job.IsCancelled then
		notify(player, "🏗️ 짓기를 취소했어요. 재료는 그대로예요.", "#CBD5E1")
	elseif not isStopped and runId == startedRun and workspace:GetAttribute("Phase") ~= "Over" then
		finish(player, info, x, z, level, turn)
	elseif getRoot(player) and runId == startedRun then
		notify(player, if BuildCatalog.IsHoldingTool(player) then "🏗️ 자리에서 멀어져서 짓기를 멈췄어요." else "🔨 망치를 내려서 짓기를 멈췄어요.", "#CBD5E1")
	end
end

-- 짓고 있는 것을 취소. 재료는 다 지었을 때 쓰므로 잃는 것이 없음
function BuildService.Cancel(player: Player)
	local job = jobs[player]
	if job then
		job.IsCancelled = true
	end
end

-- 지금 철거할 수 있는 부품이면 그것과 몸통을 돌려줌. 공용상자가 비어 있지 않거나 다른 부품을 받치고 있으면 안 됨
local function checkRemove(player: Player, model: Instance): (any, BasePart?)
	local root = getRoot(player)
	local piece = pieces[model:GetAttribute("Key") or ""]
	if not root or not piece or piece.Model ~= model or not isNear(root, piece.Model:GetPivot()) then
		return nil, nil
	end
	if not BuildCatalog.IsHoldingTool(player) then
		notify(player, "🔨 망치를 손에 들고 있어야 철거할 수 있어요!", "#FCA5A5")
		return nil, nil
	end
	if piece.Chest and Inventory.CountAll(piece.Chest) > 0 then
		notify(player, "📦 공용상자를 비워야 철거할 수 있어요!", "#FCA5A5")
		return nil, nil
	end
	if BuildCatalog.ById[piece.Kind].IsLamp then
		local room = 0
		for _, source in BuildCatalog.GetSources(player, root.Position) do
			room += Inventory.GetRoom(source, piece.Kind)
		end
		if room <= 0 then
			notify(player, "🎒 가방에 벽 조명을 넣을 자리가 없어요!", "#FCA5A5")
			return nil, nil
		end
	end
	local held = BuildCatalog.GetHeld(pieces, piece.Key)
	if held then
		notify(player, string.format("🏗️ %s을(를) 받치고 있어서 철거할 수 없어요!", held.Name), "#FCA5A5")
		return nil, nil
	end
	return piece, root
end

-- 망치로 RemoveHits 번 두드림. 끝까지 두드렸으면 true. 그동안 움직일 수 없고, 짓기처럼 게이지가 나오고 취소할 수 있음
local function hitToRemove(player: Player, model: Model): boolean
	local info = BuildCatalog.ById[model:GetAttribute("Kind")]
	local job, startedRun = { IsCancelled = false }, runId
	jobs[player] = job
	local strike = SwingMotions[BuildCatalog.Tool].Strike -- 망치가 내려와 맞는 순간
	local seconds = (Config.RemoveHits - 1) * Config.RemoveHitSeconds + strike
	player:SetAttribute("BuildSeconds", seconds)
	player:SetAttribute("BuildEndsAt", workspace:GetServerTimeNow() + seconds)
	local release = holdStill(player)
	local isStopped = false
	for hit = 1, Config.RemoveHits do
		local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
		if tool then
			GameEvent:FireAllClients("Effect", { Kind = "Swing", Tool = tool })
		end
		task.wait(strike)
		isStopped = job.IsCancelled or runId ~= startedRun or not model.Parent or not getRoot(player) or not BuildCatalog.IsHoldingTool(player)
		if isStopped then
			break
		end
		local height = if info.Place == "Floor" then 0 else 3
		GameEvent:FireAllClients("Effect", { Kind = "Build", Position = (model:GetPivot() * CFrame.new(0, height, 0)).Position, IsStone = info.IsStone })
		if hit < Config.RemoveHits then
			task.wait(math.max(0, Config.RemoveHitSeconds - strike))
		end
	end
	jobs[player] = nil
	release()
	if not player.Parent then
		return false
	end
	player:SetAttribute("BuildEndsAt", 0)
	if job.IsCancelled then
		notify(player, "🔨 철거를 취소했어요.", "#CBD5E1")
	end
	return not isStopped and workspace:GetAttribute("Phase") ~= "Over"
end

-- 철거: 망치로 두드린 뒤 사라지고, 쓴 재료의 일부를 돌려받음
function BuildService.Demolish(player: Player, model: any)
	if typeof(model) ~= "Instance" or jobs[player] or os.clock() - (lastRemove[player] or 0) < 0.4 then
		return
	end
	lastRemove[player] = os.clock()
	if not checkRemove(player, model) or not hitToRemove(player, model) then
		return
	end
	local piece, root = checkRemove(player, model) -- 두드리는 동안 바뀌었을 수 있으므로 다시 확인
	if not piece or not root then
		return
	end
	pieces[piece.Key] = nil
	setPieceCount(pieceCount - 1)
	model:Destroy()
	refreshShapes(piece.X, piece.Z)
	if piece.Kind == "Floor" or piece.Kind == "UpperFloor" then
		PropService.Settle(BuildCatalog.GetFrame(BuildCatalog.ById[piece.Kind], piece.X, piece.Z, piece.Level, piece.Turn, piece.Base).Position, CELL)
	end
	onUseTool(player)
	local parts = {}
	for id, count in piece.Paid do
		if Inventory.Items[id].IsProp or BuildCatalog.ById[piece.Kind].IsLamp then -- 창문과 벽 조명은 그대로 돌려받음: 가방이나 가까운 공용상자에, 창문은 자리가 없으면 앞 바닥에
			local storedIn: string? = nil
			for _, source in BuildCatalog.GetSources(player, root.Position) do
				if not storedIn and Inventory.GetRoom(source, id) > 0 then
					Inventory.Add(source, id, 1)
					storedIn = if source == player then "가방" else "공용상자"
				end
			end
			if not storedIn then
				PropService.Place(id, root.CFrame)
			end
			table.insert(parts, string.format("%s (%s)", Inventory.Items[id].Name, storedIn or "바닥"))
			continue
		end
		local back = math.min(math.floor(count * Config.RefundRatio + 0.001), Inventory.GetRoom(player, id))
		if back > 0 then
			Inventory.Add(player, id, back)
			table.insert(parts, string.format("%s %d개", Inventory.Items[id].Name, back))
		end
	end
	notify(player, string.format("🔨 %s을(를) 철거했어요!%s", BuildCatalog.ById[piece.Kind].Name, if #parts > 0 then " 돌려받음: " .. table.concat(parts, ", ") else ""), "#CBD5E1")
	onRemoved(player, piece.Kind)
end

-- 새 판: 모두 치움
function BuildService.Clear()
	runId += 1
	folder:ClearAllChildren()
	table.clear(pieces)
	setPieceCount(0)
end

-- =========================================================================
-- 다른 모듈이 묻는 것
-- =========================================================================

-- 그 자리에 지은 1층 바닥의 높이. 없으면 아주 낮은 값
function BuildService.GetFloorTop(x: number, z: number): number
	local cellX, cellZ = BuildCatalog.GetCellAt(Vector3.new(x, 0, z))
	local floor = pieces[BuildCatalog.GetKey("Floor", cellX, cellZ, 1, 0)]
	return if floor then floor.Base else -math.huge
end

-- 두 곳 사이를 지은 벽이 막고 있는지 (동물이 벽 너머로 물지 못하게)
local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Include
wallParams.FilterDescendantsInstances = { folder }
function BuildService.IsWallBetween(from: Vector3, to: Vector3): boolean
	return workspace:Raycast(from, to - from, wallParams) ~= nil
end

export type Room = {
	Warmth: number, -- 사방이 막혔을 때의 온도 상승
	IsSheltered: boolean, -- 사방이 막히고 머리 위도 덮였는지
	IsHeated: boolean, -- 벽난로로 따뜻한지
	Heat: number, -- 벽난로의 열기. 없으면 0, 나무토막이 타면 1, 석탄이 타면 GameConfig.Fuels 의 Heat
}
local NO_ROOM: Room = { Warmth = 0, IsSheltered = false, IsHeated = false, Heat = 0 }

local function getPieceHeat(piece: any): number
	return if not piece.Seconds or piece.Seconds <= 0 then 0 elseif piece.Coal > 0 then GameConfig.Fuels.Coal.Heat else 1
end

-- position 이 있는 방: 벽이 없는 쪽으로 이어진 칸을 모두 따라가서, 바닥 끝까지 벽으로 막혔는지 확인
function BuildService.GetRoom(position: Vector3): Room
	if pieceCount == 0 then
		return NO_ROOM
	end
	local heat = 0
	for _, piece in pieces do
		if piece.Seconds and piece.Seconds > 0 and (piece.Ember.Position - position).Magnitude <= Config.FireRadius * CampBuilder.GetHeatScale(piece.Seconds) then
			heat = math.max(heat, getPieceHeat(piece))
		end
	end
	local open: Room = { Warmth = 0, IsSheltered = false, IsHeated = heat > 0, Heat = heat }
	local startX, startZ = BuildCatalog.GetCellAt(position)
	local floor = pieces[BuildCatalog.GetKey("Floor", startX, startZ, 1, 0)]
	if not floor then
		return open
	end
	local height = position.Y - 3 - floor.Base
	local startLevel = BuildCatalog.GetLevelAt(height)
	if height < -3 or height > BuildCatalog.LevelHeight + 8 or not BuildCatalog.HasFloor(pieces, startX, startZ, startLevel) then
		return open
	end

	local function get(place: string, x: number, z: number, level: number): any
		return pieces[BuildCatalog.GetKey(place, x, z, level, 0)]
	end
	local function hasStairs(x: number, z: number): boolean
		local inside = get("Inside", x, z, 1)
		return inside ~= nil and inside.Kind == "Stairs"
	end
	local waiting = { { startX, startZ, startLevel } }
	local seen = { [string.format("%d|%d|%d", startX, startZ, startLevel)] = true }
	local function visit(x: number, z: number, level: number)
		local key = string.format("%d|%d|%d", x, z, level)
		if not seen[key] then
			seen[key] = true
			table.insert(waiting, { x, z, level })
		end
	end
	local isAllStone, isAllGranite = true, true
	while #waiting > 0 do
		local cell = table.remove(waiting) :: { number }
		local x, z, level = cell[1], cell[2], cell[3]
		for _, side in BuildCatalog.Sides do
			local wall = BuildCatalog.GetWall(pieces, x, z, level, side)
			if wall then
				isAllStone = isAllStone and BuildCatalog.ById[wall.Kind].IsStone == true
				isAllGranite = isAllGranite and BuildCatalog.ById[wall.Kind].IsGranite == true
			elseif BuildCatalog.HasFloor(pieces, x + side.X, z + side.Z, level) then
				visit(x + side.X, z + side.Z, level)
			else
				return open -- 벽이 없는 가장자리
			end
		end
		if hasStairs(x, z) then
			visit(x, z, 3 - level) -- 계단으로 이어진 위층과 아래층은 한 방
		end
		local inside = get("Inside", x, z, level)
		heat = math.max(heat, if inside then getPieceHeat(inside) else 0)
	end
	local isRoofed = get("Top", startX, startZ, startLevel) ~= nil or (startLevel == 1 and hasStairs(startX, startZ) and get("Top", startX, startZ, 2) ~= nil)
	return {
		Warmth = if isAllGranite then Config.GraniteWarmth elseif isAllStone then Config.StoneWarmth else Config.WoodWarmth,
		IsSheltered = isRoofed,
		IsHeated = heat > 0,
		Heat = heat,
	}
end

-- =========================================================================
-- 벽난로
-- =========================================================================
local function feed(piece: any, player: Player, fuelId: string)
	local fuel = GameConfig.Fuels[fuelId]
	if Inventory.Count(player, fuelId) <= 0 then
		notify(player, string.format("%s 넣을 %s이 없어요. %s 모아 오세요!", fuel.Icon, fuel.Name, fuel.Where), "#FCA5A5")
		return
	end
	if not BuildCatalog.GetVent(pieces, piece) then
		notify(player, "💨 연기가 빠질 곳이 없어요! 벽난로 위로 굴뚝을 지붕 밖까지 층마다 이어 주세요.", "#FCA5A5")
		return
	end
	local added = Config.SecondsPerWood * fuel.Burn
	local seconds = piece.Seconds + added
	if piece.Seconds <= 0 then
		seconds = math.min(Config.MaxSeconds, seconds + piece.Kept) -- 껐던 벽난로는 남은 시간부터 이어서
	end
	if seconds > Config.MaxSeconds then
		notify(player, "🔥 벽난로에 땔감이 충분해요!", "#FDBA74")
		return
	end
	piece.Kept = 0
	piece.Coal = math.min(seconds, piece.Coal + (if fuelId == "Coal" then added else 0))
	Inventory.Remove(player, fuelId, 1)
	setFireplace(piece, seconds)
end

-- 불 메뉴에서 고른 벽난로를 다루는 방법 (모양은 MainGameServer 의 FireHandle). 벽난로가 아니면 nil
function BuildService.GetFireHandle(player: Player, source: Instance): any
	local piece = pieces[source:GetAttribute("Key") or ""]
	if not piece or piece.Model ~= source or not piece.Seconds then
		return nil
	end
	return {
		IsLit = piece.Seconds > 0,
		AddFuel = function(fuelId: string)
			feed(piece, player, fuelId)
		end,
		Light = function() end, -- 집의 난로와 달리 나무토막을 넣으면 바로 탐
		SpendWood = function()
			if piece.Seconds <= Config.SecondsPerWood then
				return false
			end
			setFireplace(piece, piece.Seconds - Config.SecondsPerWood)
			return true
		end,
		PutOut = function()
			piece.Kept = piece.Seconds
			setFireplace(piece, 0)
			notify(player, "💨 벽난로를 껐어요. 나무토막을 넣으면 남은 불과 함께 다시 타요.", "#CBD5E1")
		end,
	}
end

function BuildService.Step(dt: number)
	for _, piece in pieces do
		if piece.Seconds and piece.Seconds > 0 then
			if BuildCatalog.GetVent(pieces, piece) then
				piece.Coal = math.clamp(piece.Coal - dt, 0, math.max(0, piece.Seconds - dt)) -- 석탄부터 탐
				setFireplace(piece, math.max(0, piece.Seconds - dt))
			else
				piece.Kept = piece.Seconds -- 굴뚝이 끊기면 꺼짐. 남은 불은 다시 이었을 때 이어서 탐
				setFireplace(piece, 0)
			end
		end
	end
	-- 불이 타는 굴뚝에서만 연기가 나옴
	local smoking: { [any]: boolean } = {}
	for _, piece in pieces do
		if piece.Seconds and piece.Seconds > 0 then
			local vent = BuildCatalog.GetVent(pieces, piece)
			if vent then
				smoking[vent] = true
			end
		end
	end
	for _, piece in pieces do
		if piece.Smoke and piece.Smoke.Parent then
			piece.Smoke.Enabled = smoking[piece] == true
		end
	end
end

return BuildService
