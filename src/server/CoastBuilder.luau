-- ServerScriptService -> CoastBuilder (ModuleScript)
-- 로컬 파일: src/server/CoastBuilder.luau
--
-- 해변의 부서진 시설(고래공장, 통조림 공장, 등대)과 그 주위의 녹슨 주거용 컨테이너,
-- 그리고 분지 테두리의 높은 곳에 선 전파 송신탑과 관제건물을 만듦 (모양 도구를 함께 쓰려고 여기에 있음)
--   자리는 GameConfig.Coast.Sites, 땅을 평평하게 고르는 것은 LandscapeBuilder 가 처리
--   모든 위치는 자리(frame) 기준: 앞쪽 -Z 가 섬 안쪽, +Z 가 바다. 땅은 frame 의 높이 (등대만 언덕 위)
--   컨테이너 안은 불이 없어도 바깥보다 따뜻함(GetWarmthAt). 가구와 창문은 PropService 로 떼어 갈 수 있음

local FatigueService = require(script.Parent:WaitForChild("FatigueService"))
local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local LandscapeBuilder = require(script.Parent:WaitForChild("LandscapeBuilder"))
local PropService = require(script.Parent:WaitForChild("PropService"))
local ShapeKit = require(script.Parent:WaitForChild("ShapeKit"))

local CoastBuilder = {}

local V, C = Vector3.new, CFrame.new
local RUST, METAL, BRICK, WOOD, PLANKS, CONCRETE = Enum.Material.CorrodedMetal, Enum.Material.Metal, Enum.Material.Brick, Enum.Material.Wood, Enum.Material.WoodPlanks, Enum.Material.Concrete
local RUST_COLOR, STEEL, DARK = Color3.fromRGB(128, 78, 54), Color3.fromRGB(96, 104, 112), Color3.fromRGB(52, 54, 60)
local BRICK_COLOR, CONCRETE_COLOR = Color3.fromRGB(126, 70, 58), Color3.fromRGB(134, 136, 140)
local OLD_WOOD, BONE = Color3.fromRGB(94, 76, 62), Color3.fromRGB(226, 220, 202)
local SNOW, WHITE = Color3.fromRGB(232, 240, 248), Color3.fromRGB(222, 220, 214)

local rooms: { { Center: CFrame, Size: Vector3, Warmth: number } } = {} -- 컨테이너, 등대 사무실, 관제건물, 발전소의 안쪽

-- 모양 도구 ------------------------------------------------------------------
-- 부딪히는 파트
local function solid(size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = "Wreck"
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

-- 부딪히는 원통. cframe 의 위쪽(Y)이 길이 방향
local function drum(diameter: number, length: number, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = solid(V(length, diameter, diameter), cframe * CFrame.Angles(0, 0, math.pi / 2), color, material, parent)
	part.Shape = Enum.PartType.Cylinder
	return part
end

-- 두 점을 잇는 장식 막대. reach 가 1보다 작으면 중간에서 부러진 것
local function beam(frame: CFrame, from: Vector3, to: Vector3, thickness: number, color: Color3, material: Enum.Material, parent: Instance, reach: number?)
	local tip = from:Lerp(to, reach or 1)
	local direction = (tip - from).Unit
	local up = if math.abs(direction.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis
	ShapeKit.Detail(V(thickness, thickness, (tip - from).Magnitude), frame * CFrame.lookAt((from + tip) / 2, tip, up), color, material, parent)
end

-- 무너진 벽: 세로로 나눈 조각마다 높이가 다름. gaps 번째 조각은 비움
local function brokenWall(frame: CFrame, from: Vector3, to: Vector3, height: number, color: Color3, material: Enum.Material, parent: Instance, lowest: number, gaps: { [number]: boolean }?)
	local length = (to - from).Magnitude
	local count = math.max(1, math.floor(length / 4))
	local width = length / count
	local along = frame * CFrame.lookAt(from, to)
	for i = 1, count do
		if gaps and gaps[i] then
			continue
		end
		local tall = height * (lowest + math.random() * (1 - lowest))
		local place = along * C(0, 0, -(i - 0.5) * width)
		solid(V(0.8, tall, width), place * C(0, tall / 2, 0), ShapeKit.Vary(color, 0.05), material, parent)
		if tall < height * 0.9 then -- 부서진 끝과 쌓인 눈
			ShapeKit.Detail(V(0.7, 1.4, width * 0.5), place * C(0, tall, width * 0.15) * CFrame.Angles(math.rad(math.random(-20, 20)), 0, 0), color, material, parent)
		end
		ShapeKit.Blob(V(1.2, 0.5, width * 0.8), place * C(0, tall + 0.05, 0), SNOW, Enum.Material.Snow, parent)
	end
end

-- 바닥에 흩어진 부서진 조각
local function rubble(center: CFrame, radius: number, count: number, color: Color3, material: Enum.Material, parent: Instance)
	for _ = 1, count do
		local angle, away = math.random() * math.pi * 2, math.sqrt(math.random()) * radius
		local size = V(0.8 + math.random() * 2, 0.5 + math.random() * 1.1, 0.7 + math.random() * 1.5)
		ShapeKit.Detail(size, center * C(math.cos(angle) * away, size.Y * 0.3, math.sin(angle) * away) * CFrame.Angles(math.random() * 0.6, math.random() * 6, math.random() * 0.6), ShapeKit.Vary(color, 0.08), material, parent)
	end
end

local function drift(cframe: CFrame, size: Vector3, parent: Instance)
	ShapeKit.Blob(size, cframe, SNOW, Enum.Material.Snow, parent)
end

-- 기울어진 낡은 간판. 앞면은 -Z
local function sign(cframe: CFrame, size: Vector3, text: string, parent: Instance)
	local board = solid(size, cframe, OLD_WOOD, PLANKS, parent)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 1
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(226, 214, 190)
	label.TextTransparency = 0.15
	label.Text = text
	label.Parent = gui
end

-- 부러진 네모 벽돌 굴뚝과 옆에 쓰러진 윗부분
local function chimney(frame: CFrame, height: number, fallenAt: CFrame, parent: Instance)
	solid(V(5, height, 5), frame * C(0, height / 2, 0), BRICK_COLOR, BRICK, parent)
	for i = 1, 4 do
		local tall = 1 + math.random() * 3
		ShapeKit.Detail(V(2.2, tall, 2.2), frame * C(if i % 2 == 0 then 1.3 else -1.3, height + tall / 2 - 0.2, if i > 2 then 1.3 else -1.3), BRICK_COLOR, BRICK, parent)
	end
	solid(V(4.6, 4.6, 13), fallenAt * C(0, 2, 0) * CFrame.Angles(math.rad(3), 0, math.rad(8)), BRICK_COLOR, BRICK, parent)
	rubble(fallenAt * C(0, 0, 8), 6, 14, BRICK_COLOR, BRICK, parent)
end

-- 고래공장 ------------------------------------------------------------------
local function buildWhaleFactory(frame: CFrame, parent: Instance)
	local x, back, front, h, ridge = 22, 21, -5, 14, 21 -- 건물의 반 너비, 뒤와 앞의 z, 벽 높이, 지붕 꼭대기
	local middle = (back + front) / 2
	solid(V(x * 2 + 2, 0.6, back - front + 2), frame * C(0, 0.1, middle), CONCRETE_COLOR, CONCRETE, parent)
	brokenWall(frame, V(-x, 0, front), V(x, 0, front), h, RUST_COLOR, RUST, parent, 0.3, { [5] = true, [6] = true, [7] = true })
	brokenWall(frame, V(-x, 0, back), V(x, 0, back), h, RUST_COLOR, RUST, parent, 0.45, { [5] = true, [6] = true, [7] = true }) -- 뒤는 바다로 열림
	brokenWall(frame, V(-x, 0, front), V(-x, 0, back), h, RUST_COLOR, RUST, parent, 0.6)
	brokenWall(frame, V(x, 0, front), V(x, 0, back), h, RUST_COLOR, RUST, parent, 0.25, { [3] = true })
	-- 철골 다섯 줄. 오른쪽으로 갈수록 무너짐
	for i = 0, 4 do
		local at = -x + i * 11
		local reach = if i < 3 then 1 else 0.7 - (i - 3) * 0.3
		for _, z in { front, back } do
			solid(V(0.9, h * reach, 0.9), frame * C(at, h * reach / 2, z), DARK, METAL, parent)
			if i < 4 then
				beam(frame, V(at, h, z), V(at, ridge, middle), 0.7, DARK, METAL, parent, if i == 3 then 0.5 else 1)
			end
		end
	end
	beam(frame, V(-x, ridge, middle), V(3, ridge, middle), 0.7, DARK, METAL, parent)
	-- 남은 지붕 철판과 바닥에 떨어진 철판
	local slope = math.sqrt((ridge - h) ^ 2 + ((back - front) / 2) ^ 2)
	for _, sheet in { { 0, back }, { 1, back }, { 0, front } } do
		local eave = V(-x + sheet[1] * 11 + 5.5, h + 0.5, sheet[2])
		local top = V(eave.X, ridge + 0.5, middle)
		solid(V(11, 0.3, slope), frame * CFrame.lookAt((eave + top) / 2, top), RUST_COLOR, RUST, parent)
		ShapeKit.Detail(V(10, 0.5, slope * 0.8), frame * CFrame.lookAt((eave + top) / 2 + V(0, 0.4, 0), top + V(0, 0.4, 0)), SNOW, Enum.Material.Snow, parent)
	end
	solid(V(11, 0.3, 13), frame * C(12, 2.6, 9) * CFrame.Angles(math.rad(-14), 0.4, math.rad(16)), RUST_COLOR, RUST, parent)
	solid(V(9, 0.3, 11), frame * C(27, 1.8, 22) * CFrame.Angles(math.rad(10), 1, math.rad(-14)), RUST_COLOR, RUST, parent)

	-- 기름 탱크: 둘은 서 있고 하나는 쓰러짐
	for _, z in { -6, 10 } do
		drum(11, 13, frame * C(36, 6.5, z), ShapeKit.Vary(RUST_COLOR, 0.08), RUST, parent)
		for _, y in { 1, 6.5, 12 } do
			ShapeKit.Rod(11.3, 0.4, frame * C(36, y, z), DARK, METAL, parent)
		end
		drift(frame * C(36, 13, z), V(10, 1.6, 10), parent)
		beam(frame, V(30.5, 9, z), V(x, 9, z), 0.9, STEEL, METAL, parent, if z > 0 then 0.55 else 1)
	end
	drum(10, 14, frame * C(-35, 4.6, 12) * CFrame.Angles(math.pi / 2, 0, 0.5), RUST_COLOR, RUST, parent)
	-- 가마솥과 건져 올리는 도르래
	for i = 0, 2 do
		drum(5, 3.6, frame * C(-16 + i * 6.5, 2.2, 15), DARK, METAL, parent)
		ShapeKit.Rod(4.4, 0.1, frame * C(-16 + i * 6.5, 4, 15), Color3.fromRGB(176, 206, 224), Enum.Material.Ice, parent)
	end
	ShapeKit.Rod(2.4, 6, frame * C(0, 2.6, 25) * CFrame.Angles(0, 0, math.pi / 2), RUST_COLOR, RUST, parent)
	for _, side in { -1, 1 } do
		solid(V(0.8, 4.4, 2.6), frame * C(side * 3.6, 2.2, 25), OLD_WOOD, WOOD, parent)
	end
	-- 고래를 끌어 올리던 비탈: 바다까지 이어지는 널빤지
	solid(V(12, 0.5, 32), frame * C(0, 0.15, 43), OLD_WOOD, PLANKS, parent)
	solid(V(12, 0.5, 34), frame * C(0, -2, 75) * CFrame.Angles(math.rad(8), 0, 0), OLD_WOOD, PLANKS, parent)
	for _, side in { -1, 1 } do
		beam(frame, V(side * 5, 0.6, 27), V(side * 5, 0.6, 59), 0.5, RUST_COLOR, RUST, parent)
	end

	-- 고래 뼈: 등뼈, 위로 휜 갈비뼈, 머리뼈
	local bones = frame * C(-34, 0, 40) * CFrame.Angles(0, 0.35, 0)
	for i = 0, 15 do
		ShapeKit.Blob(V(2, 1.6, 1.7), bones * C(-14 + i * 1.9, 0.7, 0), BONE, Enum.Material.Limestone, parent)
	end
	for i = 0, 7 do
		local size = 0.65 + 0.35 * math.sin((i + 1) / 9 * math.pi)
		local place = bones * C(-8 + i * 2.1, 0.5, 0)
		for _, side in { -1, 1 } do
			if i == 5 and side == 1 then
				continue -- 부러져 없어진 갈비뼈
			end
			local points = { V(0, 0.3, 0), V(0, 3.5, side * 4.4), V(-0.4, 7.5, side * 4.8), V(-0.9, 10.5, side * 2.6) }
			for p = 1, 3 do
				beam(place, points[p] * size, points[p + 1] * size, 0.75 - p * 0.12, BONE, Enum.Material.Limestone, parent)
			end
		end
	end
	ShapeKit.Blob(V(7, 4, 5), bones * C(-18, 1.6, 0), BONE, Enum.Material.Limestone, parent)
	for _, side in { -1, 1 } do
		beam(bones, V(-18, 0.8, side * 2.6), V(-29, 0.8, side * 0.6), 1.1, BONE, Enum.Material.Limestone, parent)
	end

	chimney(frame * C(17, 0, 25), 24, frame * C(24, 0, 38) * CFrame.Angles(0, 0.6, 0), parent)
	rubble(frame * C(8, 0.4, 6), 11, 26, RUST_COLOR, RUST, parent)
	drift(frame * C(-x - 2, 0, 6), V(6, 4, 24), parent)
	drift(frame * C(14, 0.2, 0), V(12, 2.4, 9), parent)
	sign(frame * C(-12, 5.5, front - 3) * CFrame.Angles(0, 0, math.rad(-7)), V(14, 3, 0.4), "고래 가공 공장", parent)
	for _, side in { -5, 5 } do
		solid(V(0.6, 5, 0.6), frame * C(-12 + side, 2.5, front - 2.4), OLD_WOOD, WOOD, parent)
	end

	PropService.AddHome("Chest", frame * C(-18.5, 0.4, 3) * CFrame.Angles(0, -math.pi / 2, 0), "Scrap")
	PropService.AddHome("Cabinet", frame * C(-9, 0.4, -2.8) * CFrame.Angles(0, math.pi, 0), "Scrap")
end

-- 통조림 공장 ----------------------------------------------------------------
local CAN_COLORS = { Color3.fromRGB(176, 52, 46), Color3.fromRGB(52, 104, 158), Color3.fromRGB(198, 154, 60) }
local function can(cframe: CFrame, diameter: number, height: number, color: Color3, parent: Instance, isSolid: boolean?)
	if isSolid then
		drum(diameter, height, cframe, STEEL, METAL, parent)
	else
		ShapeKit.Rod(diameter, height, cframe, STEEL, METAL, parent)
	end
	ShapeKit.Rod(diameter * 1.02, height * 0.66, cframe, color, Enum.Material.SmoothPlastic, parent) -- 종이 띠
end

local function buildCannery(frame: CFrame, parent: Instance)
	local x, back, front, h = 20, 20, -4, 15
	local middle, depth = (back + front) / 2, back - front
	solid(V(x * 2 + 2, 0.6, depth + 2), frame * C(0, 0.1, middle), CONCRETE_COLOR, CONCRETE, parent)
	brokenWall(frame, V(-x, 0, front), V(x, 0, front), h, BRICK_COLOR, BRICK, parent, 0.35, { [5] = true, [6] = true })
	brokenWall(frame, V(-x, 0, back), V(x, 0, back), h, BRICK_COLOR, BRICK, parent, 0.5, { [8] = true, [9] = true })
	brokenWall(frame, V(-x, 0, front), V(-x, 0, back), h, BRICK_COLOR, BRICK, parent, 0.75)
	brokenWall(frame, V(x, 0, front), V(x, 0, back), h, BRICK_COLOR, BRICK, parent, 0.2, { [4] = true })
	-- 톱니 모양 지붕: 네 칸 중 왼쪽 두 칸은 남고, 셋째는 반만, 넷째는 떨어짐
	for i = 0, 3 do
		local low, high = V(-x + i * 10, h, 0), V(-x + i * 10 + 10, h + 6, 0)
		if i < 3 then
			local wide = if i == 2 then depth * 0.45 else depth
			local z = back - wide / 2
			local from, to = low + V(0, 0, z), high + V(0, 0, z)
			local place = frame * CFrame.lookAt((from + to) / 2, to)
			solid(V(wide, 0.4, (to - from).Magnitude), place, STEEL, RUST, parent)
			ShapeKit.Detail(V(wide * 0.95, 0.5, (to - from).Magnitude * 0.9), place * C(0, 0.4, 0), SNOW, Enum.Material.Snow, parent)
			for pane = 0, 4 do -- 톱니의 세로 창. 군데군데 깨짐
				beam(frame, V(high.X, h, z - wide / 2 + pane * wide / 4), V(high.X, h + 6, z - wide / 2 + pane * wide / 4), 0.35, DARK, METAL, parent)
				if pane < 4 and math.random() < 0.5 then
					local glass = ShapeKit.Detail(V(0.12, 5, wide / 4 - 0.4), frame * C(high.X, h + 3, z - wide / 2 + (pane + 0.5) * wide / 4), Color3.fromRGB(150, 185, 205), Enum.Material.Glass, parent)
					glass.Transparency = 0.5
				end
			end
		end
		solid(V(0.9, h, 0.9), frame * C(high.X - 0.6, h / 2, middle + 4), DARK, METAL, parent) -- 기둥
		beam(frame, V(high.X, h - 0.4, front), V(high.X, h - 0.4, back), 0.8, DARK, METAL, parent, if i > 1 then 0.6 else 1)
	end
	solid(V(9, 0.4, 14), frame * C(13, 3, 5) * CFrame.Angles(math.rad(12), 0.3, math.rad(-22)), STEEL, RUST, parent)

	-- 통조림을 나르던 벨트 두 줄과 그 위에 남은 깡통
	for line, z in { 4, 12.5 } do
		solid(V(22, 0.5, 2.6), frame * C(-6, 2.8, z), DARK, METAL, parent)
		for i = 0, 11 do
			ShapeKit.Rod(0.5, 2.8, frame * C(-16.5 + i * 1.9, 3.1, z) * CFrame.Angles(math.pi / 2, 0, 0), STEEL, METAL, parent)
		end
		for i = 0, 3 do
			solid(V(0.5, 2.4, 2.2), frame * C(-16 + i * 6.6, 1.4, z), DARK, METAL, parent)
		end
		for i = 1, 7 do
			local isFallen = math.random() < 0.3
			can(frame * C(-17 + i * 2.7, if isFallen then 3.8 else 4, z + math.random(-5, 5) / 10) * CFrame.Angles(if isFallen then math.pi / 2 else 0, math.random() * 3, 0), 0.9, 1.2, CAN_COLORS[(i + line) % 3 + 1], parent)
		end
	end
	for _ = 1, 26 do -- 바닥에 흩어진 깡통
		can(frame * C(math.random(-180, 180) / 10, 0.85, math.random(-90, 180) / 10) * CFrame.Angles(math.pi / 2, 0, math.random() * 6), 0.9, 1.2, CAN_COLORS[math.random(3)], parent)
	end
	-- 깡통 모양 물탱크: 다리가 부러져 옆으로 쓰러짐
	can(frame * C(33, 4.4, 2) * CFrame.Angles(math.rad(82), 0.5, 0), 9, 13, CAN_COLORS[1], parent, true)
	for i = 0, 3 do
		beam(frame, V(28 + i % 2 * 7, 0, 14 + i // 2 * 7), V(29.5 + i % 2 * 4, 15, 15.5 + i // 2 * 4), 0.7, RUST_COLOR, RUST, parent, 0.25 + math.random() * 0.5)
	end

	-- 바다로 뻗은 부두. 끝으로 갈수록 널빤지가 빠지고 기둥만 남음
	for i = 0, 15 do
		local z = 46 + i * 5
		for _, side in { -1, 1 } do
			local tall = 9 + math.random() * 3
			ShapeKit.Rod(1.1, tall, frame * C(side * 4.6 - 8, tall / 2 - 7.5, z) * CFrame.Angles(math.rad(math.random(-4, 4)), 0, math.rad(math.random(-4, 4))), OLD_WOOD, WOOD, parent)
		end
		if i < 7 or i == 8 or i == 11 then
			solid(V(10, 0.5, 4.8), frame * C(-8, 0.4, z + 2) * CFrame.Angles(0, 0, math.rad(if i > 5 then math.random(-9, 9) else 0)), OLD_WOOD, PLANKS, parent)
		end
	end
	for i, spot in { V(14, 0, 32), V(18.5, 0, 33), V(16, 3.6, 32.4), V(-28, 0, 14), V(-27, 0, 19) } do -- 나무 궤짝
		solid(V(3.8, 3.6, 3.8), frame * C(spot + V(0, 1.8, 0)) * CFrame.Angles(0, i * 0.7, 0), OLD_WOOD, PLANKS, parent)
	end

	chimney(frame * C(-25, 0, 6), 30, frame * C(-38, 0, 18) * CFrame.Angles(0, -0.5, 0), parent)
	rubble(frame * C(11, 0.4, 8), 9, 28, BRICK_COLOR, BRICK, parent)
	rubble(frame * C(x + 3, 0, 8), 6, 16, BRICK_COLOR, BRICK, parent)
	drift(frame * C(12, 0.2, -1), V(12, 2.6, 8), parent)
	drift(frame * C(0, 0, back + 2), V(26, 3, 6), parent)
	sign(frame * C(-11, h - 3, front - 0.8) * CFrame.Angles(0, 0, math.rad(9)), V(15, 3, 0.4), "통조림 공장", parent)

	PropService.AddHome("Chest", frame * C(-17.6, 0.4, 17) * CFrame.Angles(0, -math.pi / 2, 0), "CannedFood")
	PropService.AddHome("Cabinet", frame * C(-9, 0.4, 18) , "CannedFood")
	PropService.AddHome("Chest", frame * C(-10, 0.4, -1.4) * CFrame.Angles(0, math.pi, 0), "CannedFood")
end

-- 등대 ----------------------------------------------------------------------
-- 구멍을 남기고 채우는 벽. frame: 벽 바닥의 가운데, X 가 길이 방향
-- holes: 왼쪽부터 { 가운데 x, 너비, 아래 높이, 위 높이, 창문인지 }. 창문이면 떼어 낼 수 있는 창문을 끼움
local function holedWall(frame: CFrame, length: number, height: number, holes: { any }, color: Color3, parent: Instance)
	local function fill(from: number, to: number, low: number, high: number)
		if to - from > 0.05 and high - low > 0.05 then
			solid(V(to - from, high - low, 1), frame * C((from + to) / 2, (low + high) / 2, 0), color, CONCRETE, parent)
		end
	end
	local at = -length / 2
	for _, hole in holes do
		local left, right = hole[1] - hole[2] / 2, hole[1] + hole[2] / 2
		fill(at, left, 0, height)
		fill(left, right, 0, hole[3])
		fill(left, right, hole[4], height)
		if hole[5] then
			PropService.AddHome("Window", frame * C(hole[1], hole[3], 0), nil)
		end
		at = right
	end
	fill(at, length / 2, 0, height)
end

-- 등대 밑의 사무실: 앞(-Z)에 문, 오른쪽 바깥에 옥상으로 오르는 계단. 돌려주는 값: 탑이 설 옥상 가운데
local OFFICE = V(30, 12, 32) -- 옥상까지의 높이 12
local function buildOffice(frame: CFrame, parent: Instance): CFrame
	local w, h, d = OFFICE.X, OFFICE.Y, OFFICE.Z
	local red = Color3.fromRGB(150, 52, 46)
	local base = frame * C(0, 0, -1.5) -- 탑의 입구 앞에 옥상 마당이 남게 앞으로 조금 내밂
	local wall = h - 1
	solid(V(w, 0.6, d), base * C(0, 0.1, 0), CONCRETE_COLOR, CONCRETE, parent)
	solid(V(w, 1, d), base * C(0, h - 0.5, 0), CONCRETE_COLOR, CONCRETE, parent)
	holedWall(base * C(0, 0, -d / 2 + 0.5), w, wall, { { -9, 4, 3, 7, true }, { 0, 6, 0, 8 }, { 9, 4, 3, 7, true } }, WHITE, parent)
	holedWall(base * C(0, 0, d / 2 - 0.5), w, wall, { { -9, 4, 3, 7, true }, { 9, 4, 3, 7, true } }, WHITE, parent)
	holedWall(base * C(-w / 2 + 0.5, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), d - 2, wall, { { -8, 4, 3, 7, true }, { 8, 4, 3, 7, true } }, WHITE, parent)
	holedWall(base * C(w / 2 - 0.5, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), d - 2, wall, {}, WHITE, parent) -- 계단이 있는 쪽
	for _, side in { -1, 1 } do -- 탑을 받치는 기둥
		for _, edge in { -1, 1 } do
			solid(V(1.2, wall, 1.2), frame * C(side * 5.5, wall / 2, edge * 5.5), CONCRETE_COLOR, CONCRETE, parent)
		end
	end
	ShapeKit.Detail(V(w + 0.4, 0.6, d + 0.4), base * C(0, h - 0.5, 0), red, CONCRETE, parent) -- 붉은 처마 띠
	sign(base * C(0, 9.6, -d / 2 - 0.2), V(11, 2, 0.4), "등대 관리소", parent)

	-- 옥상 계단: 뒤에서 앞으로 오르고, 꼭대기에서 왼쪽이 옥상
	for i = 1, 15 do
		solid(V(4, 0.6, 1.7), frame * C(w / 2 + 2, i * 0.8 - 0.3, 11 - i * 1.6), RUST_COLOR, RUST, parent)
	end
	beam(frame, V(w / 2 + 3.9, 3.4, 9.4), V(w / 2 + 3.9, 14.6, -13), 0.3, DARK, METAL, parent)
	for i = 0, 5 do
		local rise = 0.8 + i * 2.24
		ShapeKit.Detail(V(0.25, rise + 2.6, 0.25), frame * C(w / 2 + 3.9, (rise + 2.6) / 2, 9.4 - i * 4.48), DARK, METAL, parent)
	end
	-- 옥상 난간 (계단이 닿는 곳만 비움)
	local function rail(size: Vector3, place: CFrame)
		solid(size, place, WHITE, CONCRETE, parent)
	end
	rail(V(w, 2.4, 0.6), base * C(0, h + 1.2, -d / 2 + 0.3))
	rail(V(w, 2.4, 0.6), base * C(0, h + 1.2, d / 2 - 0.3))
	rail(V(0.6, 2.4, d), base * C(-w / 2 + 0.3, h + 1.2, 0))
	rail(V(0.6, 2.4, 25), frame * C(w / 2 - 0.3, h + 1.2, 2)) -- z -10.5 ~ 14.5

	-- 안: 책상과 서류함, 당직 침대, 흩어진 종이, 희미한 등
	PropService.AddHome("Table", frame * C(-9.5, 0.4, 6.5), nil)
	PropService.AddHome("Chair", frame * C(-9.5, 0.4, 3.4) * CFrame.Angles(0, math.pi, 0), nil)
	PropService.AddHome("Table", frame * C(-9.5, 0.4, -7.5), nil)
	PropService.AddHome("Chair", frame * C(-9.5, 0.4, -10.6) * CFrame.Angles(0, math.pi, 0), nil)
	PropService.AddHome("Cabinet", frame * C(-3.5, 0.4, 11.8), nil)
	PropService.AddHome("Drawers", frame * C(3, 0.4, 11.9), nil)
	PropService.AddHome("Bed", frame * C(11.5, 0.4, 8.5), nil)
	for _ = 1, 16 do
		ShapeKit.Detail(V(0.8, 0.04, 1.1), frame * C(math.random(-120, 120) / 10, 0.43, math.random(-140, 100) / 10) * CFrame.Angles(0, math.random() * math.pi, 0), Color3.fromRGB(214, 208, 192), Enum.Material.SmoothPlastic, parent)
	end
	for _, z in { -8, 6 } do
		local lamp = ShapeKit.Detail(V(5, 0.2, 0.7), frame * C(0, wall - 0.3, z), Color3.fromRGB(190, 200, 206), Enum.Material.Glass, parent)
		local glow = Instance.new("PointLight") -- 안이 아주 캄캄하지 않게
		glow.Color = Color3.fromRGB(150, 178, 214)
		glow.Range = 20
		glow.Brightness = 0.5
		glow.Parent = lamp
	end
	table.insert(rooms, { Center = base * C(0, wall / 2, 0), Size = V(w, wall, d), Warmth = GameConfig.Coast.OfficeWarmth })
	return frame * C(0, h, 0)
end

-- 사무실 옥상에 선 속이 빈 탑. 안쪽 벽을 따라 도는 계단으로 꼭대기의 등실까지. 윗부분은 무너지지 않고 남아 있음 올라갈 수 있음
local STEP_RISE, STEPS, LEVEL = 0.8, 45, 7.2 -- 계단 한 칸의 높이, 칸 수, 벽 한 층의 높이 (탑의 바닥에서 꼭대기까지 36)
local function buildLighthouse(ground: CFrame, parent: Instance)
	local frame = buildOffice(ground, parent)
	local radius, sides = 10, 12
	local top = STEP_RISE * STEPS + 0.4
	-- degrees 방향으로 away 만큼 떨어진 자리. 가운데를 바라봄
	local function around(degrees: number, away: number, y: number): CFrame
		local angle = math.rad(degrees)
		return frame * CFrame.lookAt(V(math.cos(angle) * away, y, math.sin(angle) * away), V(0, y, 0))
	end
	drum(26, 0.8, frame * C(0, 0, 0), CONCRETE_COLOR, CONCRETE, parent)
	local width = 2 * (radius + 0.6) * math.tan(math.pi / sides)
	for level = 0, 4 do
		for i = 0, sides - 1 do
			local degrees = i * 360 / sides
			if level == 0 and degrees == 270 then
				continue -- 입구 (섬 안쪽)
			end
			local chance = if level == 2 or level == 3 then 0.14 else 0 -- 중간만 조금 무너짐
			if math.random() < chance then
				continue -- 무너진 자리
			end
			solid(V(width, LEVEL, 1.2), around(degrees, radius, 0.4 + (level + 0.5) * LEVEL), if level % 2 == 0 then WHITE else Color3.fromRGB(150, 52, 46), CONCRETE, parent)
		end
	end
	-- 가운데 기둥과 계단. 입구 옆(-60도)에서 시작해 15도씩 돎
	drum(1.8, top, frame * C(0, top / 2, 0), DARK, METAL, parent)
	for i = 1, STEPS do
		solid(V(2.6, 0.5, 4.8), around(-60 + i * 15, 6.5, 0.4 + i * STEP_RISE - 0.25), RUST_COLOR, RUST, parent)
	end
	-- 꼭대기 바닥: 계단이 올라오는 쪽(135 ~ 255도)은 비움
	for i = 0, sides - 1 do
		local degrees = i * 30
		if degrees < 150 or degrees > 240 then
			solid(V(5.1, 0.6, 8.4), around(degrees, 5.2, top - 0.3 - i % 2 * 0.02), DARK, METAL, parent)
		end
	end
	-- 등실: 붉은 난간벽, 기둥과 유리창(몇 장은 깨져 없음), 붉은 지붕
	local red = Color3.fromRGB(150, 52, 46)
	for i = 0, sides - 1 do
		local degrees = i * 360 / sides
		solid(V(width, 2.6, 1.2), around(degrees, radius, top + 1.3), red, CONCRETE, parent)
		solid(V(0.6, 5.6, 0.6), around(degrees + 180 / sides, radius, top + 5.3), DARK, METAL, parent)
		if math.random() > 0.25 then
			solid(V(width - 0.4, 5.4, 0.2), around(degrees, radius - 0.1, top + 5.3), Color3.fromRGB(170, 206, 220), Enum.Material.Glass, parent).Transparency = 0.6
		end
	end
	for index, wide in { 23.5, 18, 12, 6 } do -- 위로 갈수록 좁아지는 지붕
		drum(wide, 1.3, frame * C(0, top + 7.4 + index * 1.3, 0), if index % 2 == 0 then ShapeKit.Vary(red, 0.05) else red, RUST, parent)
	end
	ShapeKit.Rod(0.5, 4, frame * C(0, top + 15, 0), DARK, METAL, parent) -- 피뢰침
	-- 꺼진 커다란 등
	drum(1.4, 2, frame * C(0, top + 1, 0), DARK, METAL, parent)
	drum(4.4, 3.4, frame * C(0, top + 3.7, 0), Color3.fromRGB(190, 216, 226), Enum.Material.Glass, parent).Transparency = 0.35
	drum(4.8, 0.3, frame * C(0, top + 5.55, 0), DARK, METAL, parent)
	rubble(ground * C(-12, 0, 21), 7, 18, Color3.fromRGB(150, 52, 46), CONCRETE, parent)
	drift(ground * C(0, 0, 17), V(26, 3.4, 7), parent)

	PropService.AddHome("Chest", around(60, 6, top) , nil)
end

-- 해안의 컨테이너 마을 가운데에 있는, 벽만 남은 등대지기 집
local function buildKeeperHouse(frame: CFrame, parent: Instance)
	local house = frame
	solid(V(18, 0.6, 14), house * C(0, 0.1, 0), CONCRETE_COLOR, CONCRETE, parent)
	brokenWall(house, V(-9, 0, -7), V(9, 0, -7), 9, WHITE, BRICK, parent, 0.2, { [2] = true })
	brokenWall(house, V(-9, 0, 7), V(9, 0, 7), 9, WHITE, BRICK, parent, 0.5)
	brokenWall(house, V(-9, 0, -7), V(-9, 0, 7), 9, WHITE, BRICK, parent, 0.6)
	brokenWall(house, V(9, 0, -7), V(9, 0, 7), 9, WHITE, BRICK, parent, 0.15)
	rubble(house * C(3, 0.4, 0), 7, 16, WHITE, BRICK, parent)
	drift(house * C(0, 0.2, -3), V(10, 2, 6), parent)

	PropService.AddHome("Cabinet", house * C(-5, 0.4, 5.2), nil)
	PropService.AddHome("Table", house * C(-4.5, 0.4, 0), nil)
end

-- 주거용 컨테이너 --------------------------------------------------------------
-- 녹슬고 찌그러졌지만 안은 막혀 있어 따뜻함. 앞(-Z)에 문과 창문
local HOME = V(20, 9, 9) -- 겉 크기
local HOME_COLORS = { Color3.fromRGB(140, 66, 48), Color3.fromRGB(58, 92, 112), Color3.fromRGB(86, 104, 74) }
local function buildHome(frame: CFrame, index: number, parent: Instance)
	local w, h, d = HOME.X, HOME.Y, HOME.Z
	local color = HOME_COLORS[(index - 1) % #HOME_COLORS + 1]
	local front = -d / 2 + 0.2
	solid(V(w, 0.6, d), frame * C(0, 0.1, 0), OLD_WOOD, PLANKS, parent)
	solid(V(w, 0.4, d), frame * C(0, h - 0.2, 0), color, RUST, parent)
	solid(V(w, h, 0.4), frame * C(0, h / 2, d / 2 - 0.2), color, RUST, parent)
	for _, side in { -1, 1 } do
		solid(V(0.4, h, d), frame * C(side * (w / 2 - 0.2), h / 2, 0), color, RUST, parent)
	end
	-- 앞벽: 문(x -2.5 ~ 2.5, 높이 7.4)과 창문 구멍(x 4 ~ 8, 높이 3 ~ 7)을 남기고 채움
	for _, piece in { { V(7.5, h, 0.4), V(-6.25, h / 2, front) }, { V(5, h - 7.4, 0.4), V(0, (h + 7.4) / 2, front) }, { V(1.5, h, 0.4), V(3.25, h / 2, front) }, { V(2, h, 0.4), V(9, h / 2, front) }, { V(4, 3, 0.4), V(6, 1.5, front) }, { V(4, h - 7, 0.4), V(6, (h + 7) / 2, front) } } do
		solid(piece[1], frame * C(piece[2]), color, RUST, parent)
	end
	-- 골이 진 철판, 모서리 쇠, 녹
	for i = 0, 12 do
		local at = -w / 2 + 0.8 + i * 1.53
		ShapeKit.Detail(V(0.45, h - 1, 0.2), frame * C(at, h / 2, d / 2 + 0.05), ShapeKit.Vary(color, 0.05), RUST, parent)
		if at < -2.8 then
			ShapeKit.Detail(V(0.45, h - 1, 0.2), frame * C(at, h / 2, -d / 2 - 0.05), ShapeKit.Vary(color, 0.05), RUST, parent)
		end
	end
	for _, side in { -1, 1 } do
		for _, edge in { -1, 1 } do
			ShapeKit.Detail(V(0.6, h + 0.2, 0.6), frame * C(side * (w / 2 - 0.1), h / 2, edge * (d / 2 - 0.1)), DARK, METAL, parent)
			ShapeKit.Detail(V(2.4 + math.random() * 2, 1.6 + math.random() * 2, 0.08), frame * C(side * math.random(3, 8), math.random(2, 6), d / 2 + 0.18) * CFrame.Angles(0, 0, math.random() * 3), RUST_COLOR, RUST, parent)
		end
	end
	-- 경첩이 빠져 비스듬히 매달린 문
	ShapeKit.Detail(V(0.25, 7.2, 4.8), frame * C(-2.9, 3.7, -d / 2 - 2.3) * CFrame.Angles(math.rad(5), math.rad(-14), 0), color, RUST, parent)
	drift(frame * C(0, h, 0), V(w * 0.95, 1.4, d * 0.95), parent)
	drift(frame * C(-w / 2 - 0.6, 0, 1), V(4, 3, 8), parent)
	drift(frame * C(3, 0, d / 2 + 1), V(16, 2.6, 4), parent)
	-- 안: 이층 침대, 꺼진 전등, 벽에 붙인 단열재
	local bed = frame * C(-w / 2 + 2.3, 0.4, 0)
	for _, y in { 1.4, 5 } do
		ShapeKit.Detail(V(3.4, 0.3, 7), bed * C(0, y, 0), DARK, METAL, parent)
		local mattress = ShapeKit.Detail(V(3.2, 0.5, 6.7), bed * C(0, y + 0.35, 0), Color3.fromRGB(98, 112, 128), Enum.Material.Fabric, parent)
		if y < 2 then -- 아래층에만 누울 수 있음
			FatigueService.AddBed(mattress, bed * C(0, y + 0.6, 0))
		end
		ShapeKit.Detail(V(2.4, 0.5, 1.3), bed * C(0, y + 0.75, 2.5), Color3.fromRGB(206, 202, 190), Enum.Material.Fabric, parent)
	end
	for _, side in { -1, 1 } do
		for _, edge in { -1, 1 } do
			ShapeKit.Detail(V(0.2, 6.4, 0.2), bed * C(side * 1.6, 3.2, edge * 3.4), DARK, METAL, parent)
		end
	end
	ShapeKit.Detail(V(w - 1, h - 1.2, 0.1), frame * C(0, h / 2, d / 2 - 0.45), Color3.fromRGB(150, 134, 104), Enum.Material.Fabric, parent)
	local lamp = ShapeKit.Detail(V(2.4, 0.2, 0.5), frame * C(0, h - 0.5, 0), Color3.fromRGB(190, 200, 206), Enum.Material.Glass, parent)
	local glow = Instance.new("PointLight") -- 안이 아주 캄캄하지 않게
	glow.Color = Color3.fromRGB(150, 178, 214)
	glow.Range = 16
	glow.Brightness = 0.5
	glow.Parent = lamp

	PropService.AddHome("Window", frame * C(6, 3, front), nil)
	PropService.AddHome("Cabinet", frame * C(7.4, 0.4, 2.7), nil)
	PropService.AddHome(if index % 2 == 0 then "Chest" else "Drawers", frame * C(1, 0.4, 2.6), nil)
	PropService.AddHome("Table", frame * C(7.4, 0.4, -1.8), nil)
	PropService.AddHome("Chair", frame * C(4.3, 0.4, -1.8) * CFrame.Angles(0, -math.pi / 2, 0), nil)
	table.insert(rooms, { Center = frame * C(0, h / 2, 0), Size = V(w, h, d), Warmth = GameConfig.Coast.HomeWarmth })
end

-- ---------------------------------------------------------------------------
local BUILDERS = { Whale = buildWhaleFactory, Cannery = buildCannery, Lighthouse = buildLighthouse, Homes = buildKeeperHouse }
local HOME_SPOTS = { V(-42, 0, -30), V(0, 0, -44), V(42, 0, -30) } -- 시설을 바라보며 섬 안쪽에 둘러섬

-- 전파 송신탑과 관제건물 ---------------------------------------------------------
-- 네 다리의 철탑. frame: 탑 바닥의 가운데
local function buildMast(frame: CFrame, parent: Instance)
	local red, white = Color3.fromRGB(168, 58, 48), Color3.fromRGB(214, 212, 206)
	local height, bands = GameConfig.Tower.Height, 8
	local function getHalf(y: number): number -- 높이마다 가운데에서 다리까지의 거리
		return 8 - 6.6 * (y / height)
	end
	local corners = { V(-1, 0, -1), V(1, 0, -1), V(1, 0, 1), V(-1, 0, 1) }
	for _, corner in corners do
		solid(V(4, 2, 4), frame * C(corner * 8 + V(0, 0.4, 0)), CONCRETE_COLOR, CONCRETE, parent)
	end
	for band = 1, bands do
		local low, high = (band - 1) / bands * height, band / bands * height
		local color = if band % 2 == 1 then red else white
		for i, corner in corners do
			local nextCorner = corners[i % 4 + 1]
			local from, to = corner * getHalf(low) + V(0, low, 0), corner * getHalf(high) + V(0, high, 0)
			local nextFrom, nextTo = nextCorner * getHalf(low) + V(0, low, 0), nextCorner * getHalf(high) + V(0, high, 0)
			solid(V(0.9, 0.9, (to - from).Magnitude + 0.5), frame * CFrame.lookAt((from + to) / 2, to), color, METAL, parent) -- 다리
			beam(frame, to, nextTo, 0.45, color, METAL, parent)
			if math.random() > 0.12 then -- 몇 개는 떨어져 나감
				beam(frame, from, nextTo, 0.35, color, METAL, parent)
			end
			if math.random() > 0.12 then
				beam(frame, nextFrom, to, 0.35, color, METAL, parent)
			end
		end
	end
	-- 접시 안테나와 막대 안테나
	for _, dish in { { 62, 0, 7 }, { 78, 130, 6 }, { 92, 235, 5 } } do -- 높이, 방향(도), 지름
		local place = frame * C(0, dish[1], 0) * CFrame.Angles(0, math.rad(dish[2]), 0) * C(0, 0, -getHalf(dish[1]) - 1.4)
		drum(dish[3], 0.8, place * CFrame.Angles(math.pi / 2, 0, 0), WHITE, METAL, parent)
		ShapeKit.Rod(0.3, 2.4, place * C(0, 0, -1.4) * CFrame.Angles(math.pi / 2, 0, 0), DARK, METAL, parent)
	end
	solid(V(4, 0.5, 4), frame * C(0, height, 0), DARK, METAL, parent)
	ShapeKit.Rod(0.5, 18, frame * C(0, height + 9, 0), white, METAL, parent)
	-- 꼭대기와 중간의 붉은 경고등 (멀리서 길잡이가 됨)
	for _, y in { height + 18.5, height * 0.5 } do
		local lamp = ShapeKit.Blob(V(1.8, 1.8, 1.8), frame * C(0, y, 0), Color3.fromRGB(255, 60, 48), Enum.Material.Neon, parent)
		local light = Instance.new("PointLight")
		light.Color = lamp.Color
		light.Range = 45
		light.Brightness = 2
		light.Parent = lamp
	end
	-- 탑을 붙드는 쇠줄
	for _, degrees in { 45, 150, -70 } do
		local angle = math.rad(degrees)
		local anchor = V(math.cos(angle) * 32, 0, math.sin(angle) * 32)
		beam(frame, V(0, height * 0.6, 0), anchor, 0.2, DARK, METAL, parent)
		solid(V(2.6, 2, 2.6), frame * C(anchor + V(0, 0.4, 0)), CONCRETE_COLOR, CONCRETE, parent)
	end
end

-- 관제건물: 1층은 기계실, 오른쪽 바깥 계단으로 오르는 옥상에 창문이 많은 관제실
local function buildControl(frame: CFrame, parent: Instance)
	local w, h, d = 28, 12, 22
	local wall, half = h - 1, math.pi / 2
	local paint, green = Color3.fromRGB(176, 182, 178), Color3.fromRGB(70, 96, 88)
	solid(V(w, 0.6, d), frame * C(0, 0.1, 0), CONCRETE_COLOR, CONCRETE, parent)
	solid(V(w, 1, d), frame * C(0, h - 0.5, 0), CONCRETE_COLOR, CONCRETE, parent)
	holedWall(frame * C(0, 0, -d / 2 + 0.5), w, wall, { { -8.5, 4, 3, 7, true }, { 0, 6, 0, 8 }, { 8.5, 4, 3, 7, true } }, paint, parent)
	holedWall(frame * C(0, 0, d / 2 - 0.5), w, wall, { { 7, 4, 3, 7, true } }, paint, parent)
	holedWall(frame * C(-w / 2 + 0.5, 0, 0) * CFrame.Angles(0, half, 0), d - 2, wall, { { 0, 4, 3, 7, true } }, paint, parent)
	holedWall(frame * C(w / 2 - 0.5, 0, 0) * CFrame.Angles(0, half, 0), d - 2, wall, {}, paint, parent) -- 계단이 있는 쪽
	ShapeKit.Detail(V(w + 0.4, 0.6, d + 0.4), frame * C(0, h - 0.5, 0), green, CONCRETE, parent) -- 처마 띠
	sign(frame * C(0, 9.6, -d / 2 - 0.2), V(13, 2, 0.4), "전파 송신소", parent)

	-- 옥상 계단: 뒤에서 앞으로 오르고, 꼭대기에서 왼쪽이 옥상
	for i = 1, 15 do
		solid(V(4, 0.6, 1.5), frame * C(w / 2 + 2, i * 0.8 - 0.3, 11.5 - i * 1.4), RUST_COLOR, RUST, parent)
	end
	beam(frame, V(w / 2 + 3.9, 3.4, 10.1), V(w / 2 + 3.9, 14.6, -9.5), 0.3, DARK, METAL, parent)
	-- 옥상 난간 (계단이 닿는 앞쪽만 비움)
	for _, rail in {
		{ V(w, 2.4, 0.6), C(0, h + 1.2, -d / 2 + 0.3) },
		{ V(w, 2.4, 0.6), C(0, h + 1.2, d / 2 - 0.3) },
		{ V(0.6, 2.4, d), C(-w / 2 + 0.3, h + 1.2, 0) },
		{ V(0.6, 2.4, 16), C(w / 2 - 0.3, h + 1.2, 3) }, -- z -5 ~ 11
	} do
		solid(rail[1], frame * rail[2], paint, CONCRETE, parent)
	end

	-- 옥상의 관제실. 앞쪽 오른편에 문
	local rw, rh, rd = 20, 9, 13
	local room = frame * C(-3, h, 3.5)
	holedWall(room * C(0, 0, -rd / 2 + 0.5), rw, rh - 0.6, { { -6.5, 4, 3, 7, true }, { -1, 4, 3, 7, true }, { 6, 4.4, 0, 7.4 } }, paint, parent)
	holedWall(room * C(0, 0, rd / 2 - 0.5), rw, rh - 0.6, { { -6, 4, 3, 7, true }, { 0, 4, 3, 7, true }, { 6, 4, 3, 7, false } }, paint, parent)
	for _, side in { -1, 1 } do
		holedWall(room * C(side * (rw / 2 - 0.5), 0, 0) * CFrame.Angles(0, half, 0), rd - 2, rh - 0.6, { { 0, 4, 3, 7, side < 0 } }, paint, parent)
	end
	solid(V(rw + 1.6, 0.8, rd + 1.6), room * C(0, rh - 0.2, 0), green, RUST, parent)
	drift(room * C(-4, rh + 0.4, 1), V(11, 1.6, 8), parent)
	-- 지붕 위의 기울어진 접시 안테나
	ShapeKit.Rod(0.7, 3, room * C(6, rh + 1.6, 2), DARK, METAL, parent)
	drum(6, 0.8, room * C(6, rh + 4.2, 1.4) * CFrame.Angles(math.rad(48), 0, math.rad(12)), WHITE, METAL, parent)

	-- 관제실 안: 창가의 관제 책상과 꺼진 화면, 하나만 희미하게 켜져 있음
	solid(V(9, 2.6, 2), room * C(-3.6, 1.3, rd / 2 - 2.2), Color3.fromRGB(84, 92, 96), METAL, parent)
	for i = -1, 1 do
		local isOn = i == 0
		local screen = ShapeKit.Detail(V(2, 1.5, 0.3), room * C(-3.6 + i * 2.8, 3.4, rd / 2 - 1.7) * CFrame.Angles(math.rad(-8), 0, 0),
			if isOn then Color3.fromRGB(96, 200, 140) else DARK, if isOn then Enum.Material.Neon else Enum.Material.SmoothPlastic, parent)
		if isOn then
			local glow = Instance.new("PointLight")
			glow.Color = screen.Color
			glow.Range = 16
			glow.Brightness = 0.8
			glow.Parent = screen
		end
	end
	PropService.AddHome("Chair", room * C(-3.6, 0, 1.4) * CFrame.Angles(0, math.pi, 0), nil)
	PropService.AddHome("Cabinet", room * C(-8, 0, -1) * CFrame.Angles(0, -half, 0), "Scrap")
	PropService.AddHome("Drawers", room * C(5.5, 0, rd / 2 - 2.4), nil)

	-- 1층 기계실: 기계함, 당직 침대, 책상
	for i = 0, 3 do
		solid(V(2.6, 6.5, 2), frame * C(-11.4 + i * 2.8, 3.6, d / 2 - 2.2), ShapeKit.Vary(Color3.fromRGB(78, 88, 94), 0.05), METAL, parent)
	end
	PropService.AddHome("Bed", frame * C(10.6, 0.4, 2), nil)
	PropService.AddHome("Table", frame * C(-9, 0.4, -2), nil)
	PropService.AddHome("Chair", frame * C(-9, 0.4, -5.2) * CFrame.Angles(0, math.pi, 0), nil)
	PropService.AddHome("Chest", frame * C(2.6, 0.4, d / 2 - 2.6), "Scrap")
	local lamp = ShapeKit.Detail(V(5, 0.2, 0.7), frame * C(0, wall - 0.3, 0), Color3.fromRGB(190, 200, 206), Enum.Material.Glass, parent)
	local glow = Instance.new("PointLight") -- 안이 아주 캄캄하지 않게
	glow.Color = Color3.fromRGB(150, 178, 214)
	glow.Range = 24
	glow.Brightness = 0.5
	glow.Parent = lamp
	rubble(frame * C(-9, 0, -d / 2 - 5), 5, 12, paint, CONCRETE, parent)
	drift(frame * C(-w / 2 - 1, 0, 2), V(6, 4, 16), parent)
	table.insert(rooms, { Center = frame * C(0, wall / 2, 0), Size = V(w, wall, d), Warmth = GameConfig.Coast.OfficeWarmth })
	table.insert(rooms, { Center = room * C(0, rh / 2, 0), Size = V(rw, rh, rd), Warmth = GameConfig.Coast.OfficeWarmth })
end

function CoastBuilder.Build(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Coast"
	for _, site in LandscapeBuilder.CoastSites do
		BUILDERS[site.Kind](site.Frame, folder)
		if site.Kind == "Lighthouse" then
			continue -- 언덕 위에는 등대만
		end
		for index, spot in HOME_SPOTS do
			buildHome(site.Frame * CFrame.lookAt(spot, V(0, 0, 0)) * CFrame.Angles(0, math.rad(math.random(-9, 9)), 0), index, folder)
		end
	end
	buildMast(LandscapeBuilder.TowerFrame * C(20, 0, 14), folder)
	buildControl(LandscapeBuilder.TowerFrame * C(-18, 0, -8), folder)
	folder.Parent = parent
end

-- 다른 모듈(RiverBuilder)도 쓰는 모양 도구
CoastBuilder.Kit = { solid = solid, drum = drum, beam = beam, holedWall = holedWall, sign = sign, rubble = rubble, drift = drift }

-- 바깥보다 따뜻한 방을 더함. center: 방의 가운데
function CoastBuilder.AddRoom(center: CFrame, size: Vector3, warmth: number)
	table.insert(rooms, { Center = center, Size = size, Warmth = warmth })
end

-- 이 위치가 컨테이너, 등대 사무실, 관제건물, 발전소 안이면 바깥보다 따뜻한 정도(도). 아니면 nil
function CoastBuilder.GetWarmthAt(position: Vector3): number?
	for _, room in rooms do
		local offset = room.Center:PointToObjectSpace(position)
		if math.abs(offset.X) < room.Size.X / 2 and math.abs(offset.Y) < room.Size.Y / 2 and math.abs(offset.Z) < room.Size.Z / 2 then
			return room.Warmth
		end
	end
	return nil
end

return CoastBuilder
