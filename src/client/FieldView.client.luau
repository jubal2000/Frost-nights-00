-- StarterPlayer -> StarterPlayerScripts -> FieldView (LocalScript)
-- 로컬 파일: src/client/FieldView.client.luau
--
-- 밭(옥수수·감자·당근)과 부들밭 그리기. 서버의 FieldService 는 자리만 정하고, 가까운 곳에만 여기서 그림
--   작물은 서버가 놓은 한 포기 자리(FrostWorld.Crops 의 파트)마다 하나씩 그림. 거두면 그 파트가 없어지므로 모양도 치움
--   거둘 수 있는 것(속성 Ripe)만 열매가 달리고 잎이 싱싱함. 나머지는 열매 없이 시든 모양
--   마른풀밭은 엔진의 지형 잔디가 모두 그리므로 여기서는 심지 않음. 부들밭의 바닥 풀도 지형 잔디임 (서버의 LandscapeBuilder)
--   부들·옥수수·당근은 바람(Workspace 속성 Wind)이 부는 쪽으로 눕고, 돌풍이 물결처럼 지나가며 흔들림. 바람이 셀수록 크게 움직임

local RunService = game:GetService("RunService")

local LowSpec = require(script.Parent:WaitForChild("LowSpec")) -- 그리는 거리와 파트의 최대 개수 (저사양 모드에서 줄어듦)

local world = workspace:WaitForChild("FrostWorld")
local fields = world:WaitForChild("Fields")
local crops = world:WaitForChild("Crops")

local CELL = 24              -- 넓은 밭을 이 크기의 칸으로 나눠, 가까운 칸만 심음 (흙 이랑 한 토막의 길이 6 의 배수)
local PART_SLACK = 400       -- 최대 개수(LowSpec 의 FieldParts)를 이만큼 넘으면 먼 칸을 치움. 한 칸의 파트 수보다 커야 심고 치우기를 되풀이하지 않음
local PLANTS_PER_STEP = 30   -- 한 프레임에 심는 부들의 포기 수 (끊기지 않게 나눠서)
local CROPS_PER_STEP = 10    -- 한 프레임에 그리는 작물의 포기 수

local SOIL = Color3.fromRGB(74, 54, 40)
local SNOW = Color3.fromRGB(236, 243, 250)

-- 흔들리는 포기 하나. Lower 는 밑동에서, Upper 는 높이 Joint 에서 한 번 더 휘어짐
type Plant = {
	Position: Vector3,
	Joint: number,
	Phase: number,
	Lower: { { Part: BasePart, Offset: CFrame } },
	Upper: { { Part: BasePart, Offset: CFrame } },
}
-- 밭 한 칸, 또는 작물 한 포기(Crop 이 true. 이때 Field 는 그 포기의 파트). Frame: 밭의 가운데 (X 가 이랑 방향), X0·Z0: Frame 에서 잰 칸의 시작, Corners: Frame 에서 잰 밭의 꼭짓점들, Mountains: 부들이 자라지 않는 바위산들의 꼭짓점 (실제 자리)
type Cell = {
	Field: BasePart,
	Crop: boolean?,
	Frame: CFrame,
	Corners: { Vector2 },
	Mountains: { { Vector2 } }?,
	X0: number,
	Z0: number,
	Center: Vector3,
	Index: number,
	RetryAt: number,
	Folder: Folder?, -- 심었을 때만 있음
	Plants: { Plant },
	Softness: number,
	Count: number,   -- 심은 파트 수
}
local cells: { Cell } = {}
local partCount, cellCount = 0, 0

local function makePart(size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function vary(color: Color3, random: Random): Color3
	return color:Lerp(if random:NextNumber() < 0.5 then Color3.new(0, 0, 0) else Color3.new(1, 1, 1), random:NextNumber(0, 0.14))
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { workspace.Terrain }
-- 바위지대의 재질. 부들이 자라지 않음 (서버의 LandscapeBuilder 의 ROCKY 와 같게)
local ROCKY: { [Enum.Material]: boolean } = { [Enum.Material.Rock] = true, [Enum.Material.Cobblestone] = true }
-- 그 자리의 땅과 재질. 물이거나, 얼음인데 얼음에 자라지 않는 것이면 nil
local function getGround(position: Vector3, canGrowOnIce: boolean): (Vector3?, Enum.Material?)
	local hit = workspace:Raycast(position + Vector3.new(0, 150, 0), Vector3.new(0, -300, 0), groundParams)
	if not hit or hit.Material == Enum.Material.Water or (hit.Material == Enum.Material.Ice and not canGrowOnIce) then
		return nil, nil
	end
	return hit.Position, hit.Material
end

-- 포기의 모양 ------------------------------------------------------------------
type Adder = (isUpper: boolean, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material, form: string?) -> () -- form: "Oval" 양 끝이 모이는 타원, "Cylinder" 둥근 막대(X 가 길이 방향), 없으면 네모
type Shape = {
	Spacing: Vector2?,     -- 포기 사이의 간격 (가로, 세로). 작물은 서버가 자리를 정하므로 없음 (GameConfig.Fields)
	Jitter: number?,       -- 자리를 흐트러뜨리는 정도
	Softness: number,      -- 바람에 휘는 정도. 0 이면 흔들리지 않음
	HasSoil: boolean,      -- 흙을 돋운 이랑이 있는 밭인지
	Build: (Adder, Random, isRipe: boolean, yield: number) -> number, -- yield: 달린 열매의 개수 (서버가 정함). -- 돌려주는 값: 휘어지는 마디의 높이
}
local function turned(random: Random): CFrame
	return CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0)
end

local WITHERED = Color3.fromRGB(122, 104, 76) -- 시든 잎
local GRASS, FABRIC, PLASTIC = Enum.Material.Grass, Enum.Material.Fabric, Enum.Material.SmoothPlastic
local SHAPES: { [string]: Shape } = {
	-- 부들: 가는 줄기 끝에 갈색 방망이 모양 이삭이 달리고, 밑동에서 긴 잎이 곧게 섬. 바닥의 짧은 풀은 지형 잔디가 대신함
	Reed = { Spacing = Vector2.new(3.7, 3.7), Jitter = 1.7, Softness = 0.8, HasSoil = false, Build = function(add, random)
		local color = vary(Color3.fromRGB(190, 166, 104), random)
		local height = random:NextNumber(3.6, 5.6)
		local lean = turned(random) * CFrame.Angles(random:NextNumber(0.01, 0.1), 0, 0)
		add(false, Vector3.new(0.1, height + 0.3, 0.1), lean * CFrame.new(0, height / 2 - 0.15, 0), color, PLASTIC)
		if random:NextNumber() < 0.85 then -- 이삭. 위로 줄기 끝이 뾰족하게 남음
			local length = random:NextNumber(1, 1.5)
			add(false, Vector3.new(length, 0.38, 0.38), lean * CFrame.new(0, height - 0.45 - length / 2, 0) * CFrame.Angles(0, 0, math.pi / 2), vary(Color3.fromRGB(104, 64, 38), random), PLASTIC, "Cylinder")
		end
		for _ = 1, if random:NextNumber() < 0.4 then 2 else 1 do -- 밑동에서 올라오는 긴 잎
			local length = height * random:NextNumber(0.75, 1.05)
			add(false, Vector3.new(0.38, length, 0.07), turned(random) * CFrame.Angles(random:NextNumber(0.1, 0.32), 0, 0) * CFrame.new(0, length / 2 - 0.2, 0), vary(color, random), PLASTIC, "Oval")
		end
		return 0
	end },
	Corn = { Softness = 0.45, HasSoil = true, Build = function(add, random, isRipe, yield)
		local color = vary(if isRipe then Color3.fromRGB(136, 146, 70) else WITHERED, random)
		local low, high = random:NextNumber(2.8, 3.6), random:NextNumber(2.6, 3.4)
		add(false, Vector3.new(0.3, low + 0.4, 0.3), CFrame.new(0, low / 2 - 0.2, 0), color, GRASS)
		add(true, Vector3.new(0.22, high, 0.22), CFrame.new(0, high / 2, 0), color, GRASS)
		for i = 1, 4 do -- 옆으로 늘어진 긴 잎
			local isUpper = i > 2
			local at = if isUpper then (i - 2) * high * 0.35 else i * low * 0.4
			add(isUpper, Vector3.new(0.45, 0.07, 2.3), CFrame.new(0, at, 0) * CFrame.Angles(0, i * 2.4 + random:NextNumber(0, 0.6), 0) * CFrame.Angles(random:NextNumber(-0.1, 0.5), 0, 0) * CFrame.new(0, 0, -1.1), vary(color, random), GRASS)
		end
		if isRipe then -- 거두면 얻는 만큼 매달린 옥수수
			local side = random:NextNumber(0, math.pi * 2)
			for i = 0, yield - 1 do
				add(true, Vector3.new(0.55, 1.5, 0.55), CFrame.Angles(0, side + i * math.pi, 0) * CFrame.new(0.4, 0.3 + i * 0.7, 0) * CFrame.Angles(0, 0, -0.35), Color3.fromRGB(244, 196, 56), FABRIC)
			end
		end
		return low
	end },
	Potato = { Softness = 0, HasSoil = true, Build = function(add, random, isRipe, yield)
		local color = vary(if isRipe then Color3.fromRGB(80, 116, 58) else WITHERED, random)
		for i = 1, 5 do -- 낮고 넓게 퍼진 잎
			add(false, Vector3.new(0.8, 0.1, 1.2), CFrame.new(0, 0.7 + i * 0.12, 0) * CFrame.Angles(0, i * 1.9 + random:NextNumber(0, 0.6), 0) * CFrame.Angles(random:NextNumber(0, 0.6), 0, 0) * CFrame.new(0, 0, -0.55), vary(color, random), GRASS)
		end
		local side = random:NextNumber(0, math.pi * 2)
		for i = 1, if isRipe then yield else 0 do -- 거두면 얻는 만큼 흙 위로 드러난 감자. 겹쳐서 덜 보이지 않게 둘러 가며
			add(false, Vector3.new(0.75, 0.6, 0.6), CFrame.Angles(0, side + i / yield * math.pi * 2, 0) * CFrame.new(0.95, 0.7, 0) * turned(random), vary(Color3.fromRGB(190, 152, 98), random), Enum.Material.Slate)
		end
		return 0
	end },
	Carrot = { Softness = 0.35, HasSoil = true, Build = function(add, random, isRipe)
		local color = vary(if isRipe then Color3.fromRGB(78, 122, 62) else WITHERED, random)
		if isRipe then -- 흙 위로 나온 당근 머리
			add(false, Vector3.new(0.55, 0.7, 0.55), CFrame.new(0, 0.7, 0) * turned(random), Color3.fromRGB(238, 120, 36), Enum.Material.SmoothPlastic)
		end
		for i = 1, 4 do
			local height = random:NextNumber(1.2, 1.9)
			add(false, Vector3.new(0.3, height, 0.08), CFrame.new(0, 0.8, 0) * CFrame.Angles(0, i * math.pi / 2 + random:NextNumber(0, 0.6), 0) * CFrame.Angles(random:NextNumber(0.2, 0.6), 0, 0) * CFrame.new(0, height / 2, 0), vary(color, random), GRASS)
		end
		return 0
	end },
}

-- 밭의 꼭짓점들 안쪽인지
local function isInside(corners: { Vector2 }, x: number, z: number): boolean
	local result = false
	for i, from in corners do
		local to = corners[i % #corners + 1]
		if (from.Y > z) ~= (to.Y > z) and x < from.X + (z - from.Y) / (to.Y - from.Y) * (to.X - from.X) then
			result = not result
		end
	end
	return result
end

-- 바위산 위인지
local function isOnMountain(cell: Cell, position: Vector3): boolean
	for _, mountain in cell.Mountains or {} do
		if isInside(mountain, position.X, position.Z) then
			return true
		end
	end
	return false
end

local function flat(position: Vector3): Vector3
	return position * Vector3.new(1, 0, 1)
end

-- 새 밭을 칸으로 나눔. 이랑은 가장 긴 변과 나란하게
local function addField(field: Instance)
	local text = field:GetAttribute("Corners")
	if not field:IsA("BasePart") or not SHAPES[field:GetAttribute("Kind") or ""] or typeof(text) ~= "string" then
		return
	end
	local values = string.split(text, ",")
	local points = {}
	for i = 1, #values - 1, 2 do
		table.insert(points, (field.CFrame * CFrame.new(tonumber(values[i]) or 0, 0, tonumber(values[i + 1]) or 0)).Position)
	end
	local longest = Vector3.xAxis * 0.01
	for i, from in points do
		local edge = points[i % #points + 1] - from
		if edge.Magnitude > longest.Magnitude then
			longest = edge
		end
	end
	local frame = CFrame.new(field.Position) * CFrame.Angles(0, field:GetAttribute("RowTurn") or -math.atan2(longest.Z, longest.X), 0) -- 작물 밭은 서버가 심은 이랑의 방향
	local corners, low, high = {}, Vector2.one * math.huge, Vector2.one * -math.huge
	for _, position in points do
		local offset = frame:PointToObjectSpace(position)
		local corner = Vector2.new(offset.X, offset.Z)
		table.insert(corners, corner)
		low, high = low:Min(corner), high:Max(corner)
	end
	local mountains: { { Vector2 } } = {}
	for _, shape in string.split(field:GetAttribute("Mountains") or "", ";") do
		local numbers, mountain = string.split(shape, ","), {}
		for i = 1, #numbers - 1, 2 do
			table.insert(mountain, Vector2.new(tonumber(numbers[i]) or 0, tonumber(numbers[i + 1]) or 0))
		end
		if #mountain >= 3 then
			table.insert(mountains, mountain)
		end
	end
	for x0 = low.X, high.X, CELL do
		for z0 = low.Y, high.Y, CELL do
			cellCount += 1
			table.insert(cells, {
				Field = field,
				Frame = frame,
				Corners = corners,
				Mountains = mountains,
				X0 = x0,
				Z0 = z0,
				Center = flat((frame * CFrame.new(x0 + CELL / 2, 0, z0 + CELL / 2)).Position),
				Index = cellCount,
				RetryAt = 0,
				Folder = nil,
				Plants = {},
				Softness = 0,
				Count = 0,
			})
		end
	end
end

-- 간격 spacing 으로 늘어선 줄 가운데 이 칸에 드는 첫 번째 (칸이 나뉘어도 줄이 이어지게)
local function getFirst(start: number, spacing: number): number
	return math.ceil(start / spacing) * spacing
end

-- 땅을 따라 이어지는 흙 이랑과 그 위의 눈
local function buildSoil(cell: Cell, spacing: number, random: Random, parent: Instance)
	local LENGTH = 6
	for z = getFirst(cell.Z0, spacing), cell.Z0 + CELL - 0.001, spacing do
		for x = cell.X0, cell.X0 + CELL - LENGTH, LENGTH do
			if not isInside(cell.Corners, x + LENGTH / 2, z) then
				continue
			end
			local from = getGround((cell.Frame * CFrame.new(x, 0, z)).Position, false)
			local to = getGround((cell.Frame * CFrame.new(x + LENGTH, 0, z)).Position, false)
			if from and to then
				local middle = CFrame.lookAt((from + to) / 2, to)
				local length = (to - from).Magnitude + 0.3
				makePart(Vector3.new(2.6, 0.7, length), middle, vary(SOIL, random), Enum.Material.Ground, parent)
				makePart(Vector3.new(1.5, 0.5, length), middle * CFrame.new(0, 0.35, 0), vary(SOIL, random), Enum.Material.Ground, parent)
				if random:NextNumber() < 0.5 then -- 군데군데 얹힌 눈
					makePart(Vector3.new(random:NextNumber(0.8, 1.7), 0.16, random:NextNumber(1.5, 4)), middle * CFrame.new(random:NextNumber(-0.4, 0.4), 0.58, random:NextNumber(-1, 1)), SNOW, Enum.Material.Snow, parent)
				end
			end
		end
	end
end

local function clear(cell: Cell)
	if cell.Folder then
		cell.Folder:Destroy()
		cell.Folder = nil
		cell.Plants = {}
		partCount -= cell.Count
		cell.Count = 0
	end
end

-- 땅 위의 position 에 한 포기를 그림
local function grow(cell: Cell, shape: Shape, position: Vector3, random: Random, folder: Folder)
	local plant: Plant = { Position = position, Joint = 0, Phase = random:NextNumber(0, 1.2), Lower = {}, Upper = {} }
	plant.Joint = shape.Build(function(isUpper, size, offset, color, material, form)
		local part = makePart(size, CFrame.new(position) * offset, color, material, folder)
		if form == "Cylinder" then
			part.Shape = Enum.PartType.Cylinder
		elseif form == "Oval" then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = part
		end
		table.insert(if isUpper then plant.Upper else plant.Lower, { Part = part, Offset = offset })
	end, random, cell.Field:GetAttribute("Ripe") == true, cell.Field:GetAttribute("Yield") or 1)
	for _, piece in plant.Upper do -- 바람이 불기 전의 자리
		piece.Part.CFrame = CFrame.new(position + Vector3.new(0, plant.Joint, 0)) * piece.Offset
	end
	if shape.Softness > 0 then
		table.insert(cell.Plants, plant)
	end
end

local function build(cell: Cell)
	local kind = cell.Field:GetAttribute("Kind")
	local shape = SHAPES[kind]
	local center = getGround(Vector3.new(cell.Center.X, cell.Field.Position.Y, cell.Center.Z), true)
	if not center then
		cell.RetryAt = os.clock() + 2 -- 아직 땅을 내려받지 못했거나 바다 위. 조금 뒤에 다시 시도
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "FieldDetail"
	folder.Parent = workspace
	cell.Folder, cell.Softness = folder, shape.Softness
	-- 자리마다 모양이 정해져 있어서, 멀어졌다 돌아와도 같은 밭으로 보임
	local random = Random.new(math.floor(cell.Center.X * 13 + cell.Center.Z * 71))
	if cell.Crop or shape.HasSoil then
		if cell.Crop then
			grow(cell, shape, center, random, folder)
		else
			buildSoil(cell, cell.Field:GetAttribute("RowSpacing") or 9, random, folder) -- 작물은 한 포기씩 따로 그림
		end
		cell.Count = #folder:GetChildren()
		partCount += cell.Count
		return
	end

	local built, spacing, jitter = 0, shape.Spacing :: Vector2, shape.Jitter or 0
	for z = getFirst(cell.Z0, spacing.Y), cell.Z0 + CELL - 0.001, spacing.Y do
		for x = getFirst(cell.X0, spacing.X), cell.X0 + CELL - 0.001, spacing.X do
			if cell.Folder ~= folder then
				return -- 심는 사이에 밭이 없어짐
			end
			local plantX, plantZ = x + random:NextNumber(-jitter, jitter), z + random:NextNumber(-jitter, jitter)
			if not isInside(cell.Corners, plantX, plantZ) or random:NextNumber() < 0.07 then
				continue -- 영역 밖이거나, 드문드문 비어 있는 자리
			end
			local position, material = getGround((cell.Frame * CFrame.new(plantX, 0, plantZ)).Position, kind == "Reed")
			if not position or (material and ROCKY[material]) or isOnMountain(cell, position) then
				continue -- 자랄 수 없는 땅 (물, 바위지대)
			end
			grow(cell, shape, position, random, folder)
			built += 1
			if built % PLANTS_PER_STEP == 0 then
				task.wait()
			end
		end
	end
	if cell.Folder == folder then
		cell.Count = #folder:GetChildren()
		partCount += cell.Count
	end
end

-- 서버가 놓은 작물 한 포기
local function addCrop(part: Instance)
	if not part:IsA("BasePart") or not SHAPES[part:GetAttribute("Kind") or ""] then
		return
	end
	cellCount += 1
	table.insert(cells, {
		Field = part, Crop = true, Frame = part.CFrame, Corners = {}, X0 = 0, Z0 = 0, Center = flat(part.Position),
		Index = cellCount, RetryAt = 0, Folder = nil, Plants = {}, Softness = 0, Count = 0,
	})
end

-- 밭이나 작물이 없어짐 (거뒀거나, 옮겼거나, 멀어져서 화면에서 내려감)
local function removeCells(field: Instance)
	for index = #cells, 1, -1 do
		if cells[index].Field == field then
			clear(cells[index])
			table.remove(cells, index)
		end
	end
end
fields.ChildAdded:Connect(addField)
fields.ChildRemoved:Connect(removeCells)
crops.ChildAdded:Connect(addCrop)
crops.ChildRemoved:Connect(removeCells)
for _, field in fields:GetChildren() do
	addField(field)
end
for _, part in crops:GetChildren() do
	addCrop(part)
end

-- 바람에 흔들기 -----------------------------------------------------------------
local wind = Vector3.zero -- 서서히 따라가는 바람
local clock, frame = 0, 0
local shownWind = Vector3.zero -- 지형 잔디에 마지막으로 알려 준 바람
RunService.RenderStepped:Connect(function(dt)
	local goal: Vector3 = workspace:GetAttribute("Wind") or Vector3.zero
	wind = wind:Lerp(goal * Vector3.new(1, 0, 1), math.min(1, dt * 0.8))
	if (wind - shownWind).Magnitude > 0.3 then -- 지형 잔디도 같은 바람에 흔들리게
		shownWind = wind
		workspace.GlobalWind = wind
	end
	local speed = wind.Magnitude
	clock += dt * (1.1 + math.min(speed, 60) * 0.05) -- 바람이 셀수록 빠르게
	frame += 1
	local camera = workspace.CurrentCamera
	if not camera or #cells == 0 then
		return
	end
	local direction = if speed > 0.1 then wind.Unit else Vector3.xAxis
	local axis = Vector3.yAxis:Cross(direction) -- 이 축으로 돌리면 바람이 가는 쪽으로 누움
	local lean, swing = math.min(0.42, speed * 0.014), math.min(0.26, 0.03 + speed * 0.009)

	local parts, cframes, eye = {}, {}, flat(camera.CFrame.Position)
	local near, still = LowSpec.Get("SwayNear"), LowSpec.Get("SwayStill")
	for _, cell in cells do
		local distance = (cell.Center - eye).Magnitude
		if #cell.Plants == 0 or distance > still or (distance > near and (frame + cell.Index) % 6 ~= 0) then
			continue
		end
		for _, plant in cell.Plants do
			local wave = clock * 2 - plant.Position:Dot(direction) * 0.16 + plant.Phase -- 바람을 따라 지나가는 물결
			local angle = (lean + swing * (math.sin(wave) + 0.35 * math.sin(wave * 2.3 + plant.Phase * 5))) * cell.Softness
			local tilt = CFrame.fromAxisAngle(axis, angle)
			local base = CFrame.new(plant.Position) * tilt
			for _, piece in plant.Lower do
				table.insert(parts, piece.Part)
				table.insert(cframes, base * piece.Offset)
			end
			if plant.Upper[1] then
				local joint = base * CFrame.new(0, plant.Joint, 0) * tilt
				for _, piece in plant.Upper do
					table.insert(parts, piece.Part)
					table.insert(cframes, joint * piece.Offset)
				end
			end
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)

-- 가까운 칸부터 심고 멀어지면 치움
local grown = 0
while true do
	local camera = workspace.CurrentCamera
	local nearest: Cell?, nearestDistance = nil, LowSpec.Get("FieldShow")
	local farthest: Cell?, farthestDistance = nil, 0
	local hide, limit = LowSpec.Get("FieldHide"), LowSpec.Get("FieldParts")
	if camera then
		local eye = flat(camera.CFrame.Position)
		for _, cell in cells do
			local distance = (cell.Center - eye).Magnitude
			if cell.Folder then
				if distance > hide then
					clear(cell)
				elseif distance > farthestDistance then
					farthest, farthestDistance = cell, distance
				end
			elseif distance < nearestDistance and os.clock() >= cell.RetryAt then
				nearest, nearestDistance = cell, distance
			end
		end
	end
	if farthest and partCount > limit + PART_SLACK then -- 저사양 모드를 켜서 최대 개수가 줄어듦
		clear(farthest)
		task.wait()
		continue
	end
	if nearest and partCount >= limit then
		if farthest and farthestDistance > nearestDistance + CELL then
			clear(farthest) -- 더 가까운 칸을 심을 자리를 냄
		else
			nearest = nil
		end
	end
	if nearest then
		build(nearest)
		grown += 1
		if not nearest.Crop or grown % CROPS_PER_STEP == 0 then
			task.wait()
		end
	else
		task.wait(0.4)
	end
end
