-- ServerScriptService -> FacilityShapes (ModuleScript)
-- 로컬 파일: src/server/FacilityShapes.luau
--
-- 야외시설(담장, 놀이터, 야외 가구, 표지판, 보관함 등)의 모양. 놓기와 저장은 FacilityService
--   여기의 크기는 키우기 전의 것. 놓을 때 GameConfig.Facilities.Scale 배로 커짐
--   FacilityShapes.Build[종류](frame, model, getDrop, length) 이 모델 하나를 채움. frame 은 바닥의 가운데이고 앞쪽은 -Z
--   getDrop(x): frame 에서 옆으로 x 만큼 떨어진 땅이 가운데보다 얼마나 높은지. 비탈을 따라 이어지는 담장만 씀. length: 담장의 길이 (다른 시설은 안 씀)
--   땅이 조금 기울어도 뜨지 않게 기둥과 다리는 땅속으로 조금 더 내려감
--   부딪히는 것은 solid, 장식은 ShapeKit. 부딪히는 판은 바람도 막아 줌

local CollectionService = game:GetService("CollectionService")
local ServerScriptService = game:GetService("ServerScriptService")

local ContainerBuilder = require(ServerScriptService:WaitForChild("ContainerBuilder"))
local CrystalShape = require(ServerScriptService:WaitForChild("CrystalShape"))
local ShapeKit = require(ServerScriptService:WaitForChild("ShapeKit"))
local StaminaService = require(ServerScriptService:WaitForChild("StaminaService"))

local FacilityShapes = {}

type GetDrop = (number) -> number
type Builder = (CFrame, Model, GetDrop, number) -> ()

local V, C = Vector3.new, CFrame.new
local detail, rod = ShapeKit.Detail, ShapeKit.Rod
local HALF = math.pi / 2

local WOOD, DARK_WOOD, PALE_WOOD = Color3.fromRGB(126, 96, 68), Color3.fromRGB(84, 62, 46), Color3.fromRGB(166, 136, 100)
local SNOW = Color3.fromRGB(236, 243, 250)
local IRON, STEEL = Color3.fromRGB(62, 64, 70), Color3.fromRGB(140, 146, 154)
local WHITE, BLACK = Color3.fromRGB(240, 240, 236), Color3.fromRGB(28, 28, 32)
local RED, YELLOW, BLUE, GREEN = Color3.fromRGB(190, 44, 40), Color3.fromRGB(240, 192, 50), Color3.fromRGB(40, 92, 160), Color3.fromRGB(38, 110, 72)
local PLANKS, WOODEN, METAL, PLASTIC, SNOWY = Enum.Material.WoodPlanks, Enum.Material.Wood, Enum.Material.Metal, Enum.Material.SmoothPlastic, Enum.Material.Snow

-- 부딪히는 파트
local function solid(size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = detail(size, cframe, color, material, parent)
	part.Name = "Solid"
	part.CanCollide, part.CanQuery, part.CanTouch = true, true, true
	return part
end

-- 부딪히는 둥근 기둥. cframe 의 위쪽(Y)이 길이 방향
local function pole(diameter: number, length: number, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = rod(diameter, length, cframe, color, material, parent)
	part.CanCollide, part.CanQuery, part.CanTouch = true, true, true
	return part
end

-- from 에서 to 까지 잇는 각재 (frame 에서 잰 위치). width: 옆 너비, height: 두께. 똑바로 선 것에는 쓰지 않음
local function beam(frame: CFrame, from: Vector3, to: Vector3, width: number, height: number, color: Color3, material: Enum.Material, parent: Instance): Part
	return detail(V(width, height, (to - from).Magnitude), frame * CFrame.lookAt((from + to) / 2, to), color, material, parent)
end

local function makeSolid(part: Part): Part
	part.Name = "Solid"
	part.CanCollide, part.CanQuery, part.CanTouch = true, true, true
	return part
end

-- 앞쪽(-Z)을 보는 글자. cframe 은 글자 판의 가운데
local function write(text: string, width: number, height: number, cframe: CFrame, color: Color3, parent: Instance)
	local board = detail(V(width, height, 0.04), cframe, WHITE, PLASTIC, parent)
	board.Transparency = 1
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 1
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
end

-- 담장 ------------------------------------------------------------------------
-- 양 끝이 다음 담장과 이어짐. 선으로 그린 담장은 선에 딱 맞게 하나하나의 길이가 조금씩 다름. 비탈에서는 판자를 땅 높이에 맞춰 조금씩 올리고 내림
local SPAN = 4
FacilityShapes.FenceLength = SPAN * 2 -- 담장 문의 길이이자, 선으로 그린 담장 하나의 보통 길이

-- 담장을 따라가는 보이지 않는 벽. reach: 길이의 절반
local function addBarrier(frame: CFrame, height: number, reach: number, left: number, right: number, model: Model)
	local barrier = makeSolid(beam(frame, V(-reach, left + height / 2, 0), V(reach, right + height / 2, 0), 0.35, height, WOOD, WOODEN, model))
	barrier.Transparency = 1
end

local function buildWoodFence(frame: CFrame, model: Model, getDrop: GetDrop, length: number)
	local reach = length / 2
	local left, right = getDrop(-reach), getDrop(reach)
	for _, y in { 1.2, 3.8 } do
		beam(frame, V(-reach, left + y, 0.2), V(reach, right + y, 0.2), 0.2, 0.35, DARK_WOOD, WOODEN, model)
	end
	for side, drop in { [-1] = left, [1] = right } do
		solid(V(0.5, 6.4, 0.5), frame * C(side * reach, drop + 1.8, 0.1), DARK_WOOD, WOODEN, model)
		detail(V(0.6, 0.15, 0.6), frame * C(side * reach, drop + 5.05, 0.1), SNOW, SNOWY, model)
	end
	local count = math.max(1, math.round((length - 0.2) / 0.98)) -- 판자 수. 너비는 길이에 딱 맞게 조금 바뀜
	local step = (length - 0.2) / count
	for i = 0, count - 1 do
		local x = -reach + 0.1 + (i + 0.5) * step
		local drop = left + (right - left) * (x + reach) / length
		local height = 4.7 + (i * 5 % 3) * 0.12
		detail(V(step - 0.12, height, 0.16), frame * C(x, drop + height / 2 - 0.1, 0) * CFrame.Angles(0, 0, math.rad((i * 7 % 5 - 2) * 0.7)), ShapeKit.Vary(WOOD, 0.07), WOODEN, model)
	end
	addBarrier(frame, 4.8, reach, left, right, model)
end

local function buildRailFence(frame: CFrame, model: Model, getDrop: GetDrop, length: number)
	local reach = length / 2
	local left, middle, right = getDrop(-reach), getDrop(0), getDrop(reach)
	local posts = { [-reach] = left, [reach] = right }
	if length > 5 then
		posts[0] = middle
	end
	for x, drop in posts do
		pole(0.55, 4.4, frame * C(x, drop + 1.1, 0), DARK_WOOD, WOODEN, model)
		ShapeKit.Blob(V(0.7, 0.35, 0.7), frame * C(x, drop + 3.35, 0), SNOW, SNOWY, model)
	end
	for _, y in { 1.2, 2.5 } do
		beam(frame, V(-reach, left + y, -0.2), V(0, middle + y, -0.2), 0.25, 0.35, WOOD, WOODEN, model)
		beam(frame, V(0, middle + y, -0.2), V(reach, right + y, -0.2), 0.25, 0.35, WOOD, WOODEN, model)
	end
	addBarrier(frame, 3, reach, left, right, model)
end

-- 활짝 열린 담장 문. 가운데로 지나다닐 수 있음
local function buildFenceGate(frame: CFrame, model: Model, getDrop: GetDrop)
	for _, side in { -1, 1 } do
		local drop = getDrop(side * SPAN)
		solid(V(0.6, 8.4, 0.6), frame * C(side * SPAN, drop + 2.8, 0.1), DARK_WOOD, WOODEN, model)
		detail(V(0.75, 0.18, 0.75), frame * C(side * SPAN, drop + 7.05, 0.1), SNOW, SNOWY, model)
		local leaf = frame * C(side * (SPAN - 0.4), drop + 2.4, 0.3) * CFrame.Angles(0, -side * math.rad(100), 0) * C(-side * 1.7, 0, 0)
		solid(V(3.4, 4, 0.2), leaf, WOOD, PLANKS, model)
		for _, y in { -1.5, 1.5 } do
			detail(V(3.4, 0.35, 0.35), leaf * C(0, y, 0), DARK_WOOD, WOODEN, model)
		end
		detail(V(4.2, 0.35, 0.32), leaf * CFrame.Angles(0, 0, 0.72), DARK_WOOD, WOODEN, model)
		rod(0.14, 0.8, leaf * C(-side * 1.35, 0, -0.25), IRON, METAL, model)
	end
end

-- 놀이터 ------------------------------------------------------------------------
local function buildSwing(frame: CFrame, model: Model)
	local TOP = 8.4
	for _, side in { -1, 1 } do
		for _, z in { -1, 1 } do
			makeSolid(beam(frame, V(side * 4.6, -0.8, z * 2.8), V(side * 4.2, TOP, 0), 0.35, 0.35, RED, METAL, model))
		end
		beam(frame, V(side * 4.42, 3.4, -1.55), V(side * 4.42, 3.4, 1.55), 0.25, 0.25, RED, METAL, model)
	end
	rod(0.4, 9, frame * C(0, TOP, 0) * CFrame.Angles(0, 0, HALF), STEEL, METAL, model)
	detail(V(8.6, 0.12, 0.35), frame * C(0, TOP + 0.24, 0), SNOW, SNOWY, model)
	for _, x in { -1.9, 1.9 } do
		local seat = solid(V(1.9, 0.18, 0.9), frame * C(x, 1.9, 0), DARK_WOOD, WOODEN, model)
		for _, side in { -1, 1 } do
			rod(0.1, TOP - 1.95, frame * C(x + side * 0.85, (TOP + 1.95) / 2, 0), IRON, METAL, seat) -- 줄은 앉는 판과 함께 흔들림
		end
		StaminaService.AddChair(seat, frame * C(x, 2, 0), "그네")
		CollectionService:AddTag(seat, "SwingSeat") -- 누가 앉으면 클라이언트의 SwingView 가 흔듦
	end
end

local function buildSlide(frame: CFrame, model: Model)
	local TOP = 5
	for i = 1, 6 do -- 뒤쪽의 계단
		solid(V(2, 0.2, 0.75), frame * C(0, i * 0.78, 5.4 - i * 0.58), STEEL, METAL, model)
	end
	for _, side in { -1, 1 } do
		beam(frame, V(side * 1.05, -0.4, 5.9), V(side * 1.05, TOP, 1.9), 0.16, 0.5, BLUE, METAL, model)
		beam(frame, V(side * 1.05, 2.6, 5.5), V(side * 1.05, TOP + 2, 2), 0.14, 0.14, BLUE, METAL, model)
		for _, z in { -0.2, 1.8 } do
			pole(0.25, TOP + 3, frame * C(side * 1.15, (TOP + 1) / 2, z), BLUE, METAL, model)
		end
		rod(0.16, 2, frame * C(side * 1.15, TOP + 2, 0.8) * CFrame.Angles(HALF, 0, 0), BLUE, METAL, model)
		beam(frame, V(side * 1.05, TOP + 0.35, -0.2), V(side * 1.05, 0.95, -6), 0.14, 0.7, YELLOW, PLASTIC, model) -- 미끄럼판의 옆 턱
	end
	solid(V(2.3, 0.2, 2.2), frame * C(0, TOP, 0.8), STEEL, METAL, model)
	makeSolid(beam(frame, V(0, TOP, -0.2), V(0, 0.6, -6), 2, 0.18, YELLOW, PLASTIC, model))
	solid(V(2, 0.18, 1.2), frame * C(0, 0.55, -6.5), YELLOW, PLASTIC, model)
	pole(0.25, 1.6, frame * C(0, -0.3, -6.3), BLUE, METAL, model)
	detail(V(1.8, 0.12, 1.5), frame * C(0, TOP + 0.15, 0.8), SNOW, SNOWY, model)
end

local function buildSeesaw(frame: CFrame, model: Model)
	for _, z in { -1, 1 } do
		makeSolid(beam(frame, V(-1, -0.5, z * 0.8), V(0, 1.9, z * 0.4), 0.3, 0.3, BLUE, METAL, model))
		makeSolid(beam(frame, V(1, -0.5, z * 0.8), V(0, 1.9, z * 0.4), 0.3, 0.3, BLUE, METAL, model))
	end
	rod(0.3, 1.4, frame * C(0, 1.8, 0) * CFrame.Angles(HALF, 0, 0), STEEL, METAL, model)
	local plank = frame * C(0, 2, 0) * CFrame.Angles(0, 0, math.rad(-15))
	solid(V(11, 0.25, 1), plank, RED, WOODEN, model)
	for _, side in { -1, 1 } do
		detail(V(1.6, 0.12, 0.95), plank * C(side * 4.6, 0.18, 0), YELLOW, PLASTIC, model)
		rod(0.14, 1.1, plank * C(side * 3.4, 0.6, 0), STEEL, METAL, model)
		rod(0.14, 1.2, plank * C(side * 3.4, 1.15, 0) * CFrame.Angles(HALF, 0, 0), STEEL, METAL, model)
	end
	detail(V(3, 0.1, 0.8), plank * C(0, 0.16, 0), SNOW, SNOWY, model)
end

-- 야외 가구 ----------------------------------------------------------------------
FacilityShapes.TableTop = 3 -- 야외 테이블 윗면의 높이

-- 양쪽에 긴 의자가 붙은 나무 테이블. 한쪽에 두 명씩 앉음
local function buildPicnicTable(frame: CFrame, model: Model)
	local TOP = FacilityShapes.TableTop
	solid(V(6.4, 0.25, 2.8), frame * C(0, TOP - 0.125, 0), WOOD, PLANKS, model)
	for _, z in { -0.95, 0, 0.95 } do -- 판자 사이의 틈
		detail(V(6.42, 0.26, 0.06), frame * C(0, TOP - 0.125, z), DARK_WOOD, WOODEN, model)
	end
	for _, x in { -2.3, 2.3 } do
		detail(V(0.3, 0.35, 6.2), frame * C(x, 1.45, 0), DARK_WOOD, WOODEN, model)
		for _, side in { -1, 1 } do
			beam(frame, V(x, -0.6, side * 2.2), V(x, TOP - 0.25, side * 0.9), 0.3, 0.35, DARK_WOOD, WOODEN, model)
		end
	end
	for _, side in { -1, 1 } do
		for _, x in { -1.6, 1.6 } do
			local at = frame * C(x, 1.75, side * 2.7)
			local seat = solid(V(3.18, 0.22, 1.1), at, WOOD, WOODEN, model)
			StaminaService.AddChair(seat, at * C(0, 0.11, 0) * CFrame.Angles(0, if side < 0 then math.pi else 0, 0), "야외 테이블") -- 테이블을 바라봄
		end
	end
end

local function buildOutdoorChair(frame: CFrame, model: Model)
	local seat = solid(V(2.2, 0.2, 2), frame * C(0, 1.6, 0), PALE_WOOD, PLANKS, model)
	for i = -2, 2 do -- 뒤로 기운 등받이
		local height = 3 - math.abs(i) * 0.25
		detail(V(0.4, height, 0.14), frame * C(i * 0.45, 1.6 + height / 2 * 0.95, 1.05 + height / 2 * 0.27) * CFrame.Angles(math.rad(15), 0, 0), PALE_WOOD, WOODEN, model)
	end
	for _, side in { -1, 1 } do
		detail(V(0.55, 0.14, 2.4), frame * C(side * 1.25, 2.7, 0), PALE_WOOD, WOODEN, model)
		detail(V(0.25, 3.4, 0.35), frame * C(side * 1.25, 1, -0.9), PALE_WOOD, WOODEN, model)
		detail(V(0.25, 3.4, 0.35), frame * C(side * 1.25, 1, 0.95), PALE_WOOD, WOODEN, model)
	end
	StaminaService.AddChair(seat, frame * C(0, 1.7, 0), "야외 의자")
end

-- 두 명이 앉는 긴 의자 (벤치와 버스 정류장)
local function addBench(frame: CFrame, model: Model, name: string)
	for _, x in { -1.5, 1.5 } do
		local seat = solid(V(2.98, 0.2, 1.4), frame * C(x, 1.7, 0), WOOD, PLANKS, model)
		StaminaService.AddChair(seat, frame * C(x, 1.8, 0), name)
	end
	for _, x in { -2.4, 2.4 } do
		detail(V(0.25, 2.4, 0.3), frame * C(x, 0.5, -0.5), IRON, METAL, model)
		detail(V(0.25, 2.4, 0.3), frame * C(x, 0.5, 0.5), IRON, METAL, model)
	end
end

local function buildBench(frame: CFrame, model: Model)
	addBench(frame, model, "벤치")
	for _, y in { 2.4, 3, 3.6 } do
		detail(V(6, 0.45, 0.15), frame * C(0, y, 0.75 + (y - 2) * 0.16) * CFrame.Angles(math.rad(9), 0, 0), WOOD, WOODEN, model)
	end
	for _, x in { -2.4, 2.4 } do
		beam(frame, V(x, 1.6, 0.75), V(x, 3.9, 1.13), 0.25, 0.2, IRON, METAL, model)
	end
	detail(V(5.9, 0.1, 0.3), frame * C(0, 3.88, 1.05), SNOW, SNOWY, model)
end

-- 교통 표지판 --------------------------------------------------------------------
local SIGN_HEIGHT = 7 -- 판의 가운데

-- 기둥을 세우고 판을 붙일 자리를 돌려줌
local function addSignPost(frame: CFrame, model: Model, height: number): CFrame
	pole(0.28, height + 2.4, frame * C(0, (height + 0.4) / 2, 0.2), STEEL, METAL, model)
	ShapeKit.Blob(V(1.8, 0.7, 1.6), frame * C(0, 0.05, 0.2), SNOW, SNOWY, model)
	return frame * C(0, height, 0)
end

-- 앞을 보는 납작한 원판
local function addDisk(diameter: number, thick: number, cframe: CFrame, color: Color3, model: Model)
	rod(diameter, thick, cframe * CFrame.Angles(HALF, 0, 0), color, PLASTIC, model)
end

-- 앞을 보는 삼각형 (쐐기 두 개). cframe 은 삼각형의 가운데, 꼭짓점이 위쪽
local function addTriangle(width: number, height: number, thick: number, cframe: CFrame, color: Color3, model: Model)
	for _, side in { -1, 1 } do
		local wedge = Instance.new("WedgePart")
		wedge.Name = "Detail"
		wedge.Anchored = true
		wedge.CanCollide, wedge.CanQuery, wedge.CanTouch = false, false, false
		wedge.Size = V(thick, height, width / 2)
		wedge.CFrame = cframe * C(side * width / 4, 0, 0) * CFrame.Angles(0, -side * HALF, 0)
		wedge.Color, wedge.Material = color, PLASTIC
		wedge.Parent = model
	end
end

-- 둥근 표지판: 빨간 테두리에 흰 바탕
local function buildSpeedSign(frame: CFrame, model: Model)
	local at = addSignPost(frame, model, SIGN_HEIGHT)
	addDisk(3, 0.12, at, RED, model)
	addDisk(2.35, 0.14, at * C(0, 0, -0.03), WHITE, model)
	write("30", 1.9, 1.5, at * C(0, 0, -0.14), BLACK, model)
end

local function buildNoEntrySign(frame: CFrame, model: Model)
	local at = addSignPost(frame, model, SIGN_HEIGHT)
	addDisk(3, 0.12, at, WHITE, model)
	addDisk(2.8, 0.14, at * C(0, 0, -0.03), RED, model)
	detail(V(2, 0.55, 0.06), at * C(0, 0, -0.12), WHITE, PLASTIC, model)
	detail(V(2.4, 0.7, 0.1), at * C(0, -2.05, 0), WHITE, PLASTIC, model)
	write("진입 금지", 2.2, 0.55, at * C(0, -2.05, -0.08), RED, model)
end

-- 여덟 모: 가운데를 지나는 네모 네 개를 45도씩 돌려 겹침
local function buildStopSign(frame: CFrame, model: Model)
	local at = addSignPost(frame, model, SIGN_HEIGHT)
	for layer, width in { 3, 2.75 } do
		for i = 0, 3 do
			detail(V(width, width * 0.4142, 0.1), at * C(0, 0, -0.04 * (layer - 1)) * CFrame.Angles(0, 0, i * math.pi / 4), if layer == 1 then WHITE else RED, PLASTIC, model)
		end
	end
	write("정지", 2.2, 1.2, at * C(0, 0, -0.13), WHITE, model)
end

local function buildYieldSign(frame: CFrame, model: Model)
	local at = addSignPost(frame, model, SIGN_HEIGHT)
	addTriangle(3.4, 3, 0.1, at * CFrame.Angles(0, 0, math.pi), RED, model)
	addTriangle(2.4, 2.1, 0.12, at * C(0, 0.13, -0.03) * CFrame.Angles(0, 0, math.pi), WHITE, model)
	write("양보", 1.2, 0.7, at * C(0, 0.55, -0.13), BLACK, model)
end

-- 노란 세모의 주의 표지판과, 아래에 붙은 설명
local function warningSign(symbol: string, text: string): Builder
	return function(frame, model)
		local at = addSignPost(frame, model, SIGN_HEIGHT)
		addTriangle(3.4, 3, 0.1, at, RED, model)
		addTriangle(2.5, 2.2, 0.12, at * C(0, -0.12, -0.03), YELLOW, model)
		write(symbol, 1.1, 1.1, at * C(0, -0.5, -0.13), BLACK, model)
		detail(V(3, 0.75, 0.1), at * C(0, -2.1, 0), WHITE, PLASTIC, model)
		write(text, 2.8, 0.6, at * C(0, -2.1, -0.08), BLACK, model)
	end
end

-- 굽은 길을 알려 주는 갈매기 표지. 보는 사람의 오른쪽을 가리킴
local function buildCurveSign(frame: CFrame, model: Model)
	local at = addSignPost(frame, model, 4.6)
	detail(V(3, 3, 0.12), at, YELLOW, PLASTIC, model)
	for _, side in { -1, 1 } do
		detail(V(1.7, 0.6, 0.06), at * C(0, side * 0.5, -0.08) * CFrame.Angles(0, 0, side * math.rad(-45)), BLACK, PLASTIC, model)
	end
end

local function guideSign(text: string, color: Color3): Builder
	return function(frame, model)
		for _, x in { -2, 2 } do
			pole(0.28, 9.4, frame * C(x, 3.7, 0.2), STEEL, METAL, model)
		end
		local at = frame * C(0, 6.8, 0)
		solid(V(6, 2.4, 0.14), at, WHITE, PLASTIC, model)
		detail(V(5.75, 2.15, 0.1), at * C(0, 0, -0.04), color, PLASTIC, model)
		write(text, 5.2, 1.4, at * C(0, 0, -0.12), WHITE, model)
		detail(V(5.8, 0.16, 0.35), at * C(0, 1.27, 0), SNOW, SNOWY, model)
	end
end

-- 물건을 넣는 시설 (칸 수는 GameConfig.Containers.Kinds) --------------------------------
local addMoving = ContainerBuilder.AddMoving

-- 뚜껑이 뒤로 젖혀지는 넓은 나무 보관함
local function buildOutdoorBox(frame: CFrame, model: Model)
	local w, h, d, wall = 5, 2.4, 2.6, 0.25
	solid(V(w, wall, d), frame * C(0, 0.2, 0), GREEN, PLANKS, model)
	for _, side in { -1, 1 } do
		solid(V(wall, h, d), frame * C(side * (w - wall) / 2, h / 2, 0), GREEN, PLANKS, model)
		solid(V(w - wall * 2, h, wall), frame * C(0, h / 2, side * (d - wall) / 2), GREEN, PLANKS, model)
		for _, edge in { -1, 1 } do
			detail(V(0.4, h + 0.9, 0.4), frame * C(side * (w / 2 - 0.1), h / 2 - 0.45, edge * (d / 2 - 0.1)), DARK_WOOD, WOODEN, model)
		end
	end
	detail(V(1.8, 0.7, 0.08), frame * C(0, 1.4, -d / 2 - 0.02), PALE_WOOD, WOODEN, model)
	local hinge, toCenter = frame * C(0, h, d / 2), C(0, 0.15, -d / 2)
	local closed, open = hinge * toCenter, hinge * CFrame.Angles(math.rad(95), 0, 0) * toCenter
	addMoving(V(w + 0.3, 0.3, d + 0.3), closed, open, DARK_WOOD, PLANKS, model)
	addMoving(V(w, 0.14, d), closed * C(0, 0.2, 0), open * C(0, 0.2, 0), SNOW, SNOWY, model)
	addMoving(V(0.9, 0.2, 0.2), closed * C(0, 0, -d / 2 - 0.2), open * C(0, 0, -d / 2 - 0.2), IRON, METAL, model)
end

-- 문 두 짝이 열리는 공구 창고: 캐비닛의 모양을 나무로 바꾸고 지붕을 얹음
local function buildToolShed(frame: CFrame, model: Model)
	ContainerBuilder.Builders.Cabinet(frame, model)
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			if part.Material == Enum.Material.Cardboard then
				part:Destroy()
			elseif math.max(part.Size.X, part.Size.Y, part.Size.Z) > 1.5 then
				part.Material = PLANKS
				part.Color = if part.Name == "Moving" then WOOD else DARK_WOOD
			end
		end
	end
	local roof = frame * C(0, 7.5, 0) * CFrame.Angles(math.rad(-10), 0, 0)
	detail(V(4, 0.7, 2.2), frame * C(0, 7.2, 0), DARK_WOOD, PLANKS, model)
	solid(V(5, 0.25, 3.6), roof * C(0, 0.2, 0), IRON, METAL, model)
	detail(V(4.8, 0.2, 3.4), roof * C(0, 0.42, 0), SNOW, SNOWY, model)
end

-- 옆으로 쌓은 통나무 열두 개. 들어 있는 물건이 줄면 위에서부터 사라짐 (FacilityService)
local LOG = 0.85
local function buildWoodPile(frame: CFrame, model: Model)
	local index = 0
	for row, count in { 5, 4, 3 } do
		for i = 1, count do
			index += 1
			local log = Instance.new("Folder")
			log.Name = "Log" .. index
			local at = frame * C((i - (count + 1) / 2) * LOG, LOG * 0.45 + (row - 1) * LOG * 0.87, (index * 7 % 5 - 2) * 0.06) * CFrame.Angles(HALF, 0, 0)
			pole(LOG, 3.6, at, ShapeKit.Vary(WOOD, 0.08), WOODEN, log)
			rod(LOG * 0.8, 3.66, at, Color3.fromRGB(196, 158, 112), WOODEN, log)
			if row == 3 then
				detail(V(LOG * 0.8, 0.14, 3.2), at * CFrame.Angles(-HALF, 0, 0) * C(0, LOG * 0.47, 0), SNOW, SNOWY, log)
			end
			log.Parent = model
		end
	end
	for _, side in { -1, 1 } do
		for _, z in { -1.2, 1.2 } do
			solid(V(0.25, 3.2, 0.25), frame * C(side * 2.4, 1, z), DARK_WOOD, WOODEN, model)
		end
	end
end
FacilityShapes.LogCount = 12

local function buildMailbox(frame: CFrame, model: Model)
	solid(V(1.8, 4.2, 1.6), frame * C(0, 1.9, 0), RED, METAL, model)
	detail(V(2, 0.5, 1.8), frame * C(0, 4.05, 0), Color3.fromRGB(150, 34, 32), METAL, model)
	detail(V(1.9, 0.14, 1.7), frame * C(0, 4.36, 0), SNOW, SNOWY, model)
	detail(V(1.3, 0.16, 0.08), frame * C(0, 3.5, -0.8), BLACK, METAL, model)
	local hinge, toCenter = frame * C(0.65, 1.7, -0.84), C(-0.65, 0, 0)
	addMoving(V(1.3, 1.5, 0.1), hinge * toCenter, hinge * CFrame.Angles(0, math.rad(-105), 0) * toCenter, Color3.fromRGB(150, 34, 32), METAL, model)
end

-- 둥근 통과 옆으로 젖혀지는 뚜껑 (쓰레기통, 드럼통)
local function barrel(color: Color3, width: number, height: number, isRibbed: boolean): Builder
	return function(frame, model)
		pole(width, height, frame * C(0, height / 2 - 0.1, 0), color, METAL, model)
		for i = 1, if isRibbed then 2 else 1 do
			rod(width + 0.12, 0.14, frame * C(0, if isRibbed then height * i / 3 else height * 0.8, 0), color:Lerp(BLACK, 0.3), METAL, model)
		end
		local lid = frame * C(0, height, 0)
		local open = lid * C(width / 2 + 0.2, -0.3, 0) * CFrame.Angles(0, 0, math.rad(-75))
		addMoving(V(width * 0.8, 0.2, width * 0.8), lid, open, IRON, METAL, model)
		addMoving(V(width * 0.72, 0.1, width * 0.72), lid * C(0, 0.14, 0), open * C(0, 0.14, 0), SNOW, SNOWY, model)
	end
end

-- 맞배지붕. width: 지붕이 덮는 너비(X), depth: 깊이(Z), low·high: 처마와 용마루의 높이
local function addRoof(frame: CFrame, width: number, depth: number, low: number, high: number, color: Color3, model: Model)
	for _, side in { -1, 1 } do
		makeSolid(beam(frame, V(0, high, 0), V(side * width / 2, low, 0), depth, 0.2, color, PLANKS, model))
		beam(frame, V(0, high + 0.18, 0), V(side * width * 0.47, low + 0.24, 0), depth - 0.2, 0.14, SNOW, SNOWY, model)
	end
end

local function buildDogHouse(frame: CFrame, model: Model)
	solid(V(3, 0.3, 3.4), frame * C(0, 0.1, 0), DARK_WOOD, PLANKS, model)
	for _, side in { -1, 1 } do
		solid(V(0.2, 2.2, 3.2), frame * C(side * 1.4, 1.3, 0), WOOD, PLANKS, model)
		detail(V(0.75, 2.2, 0.2), frame * C(side * 1.05, 1.3, -1.5), WOOD, PLANKS, model)
	end
	solid(V(2.8, 2.2, 0.2), frame * C(0, 1.3, 1.5), WOOD, PLANKS, model)
	detail(V(2.8, 0.5, 0.2), frame * C(0, 2.3, -1.5), WOOD, PLANKS, model)
	for _, z in { -1.5, 1.5 } do
		detail(V(1.6, 0.6, 0.18), frame * C(0, 2.7, z), WOOD, PLANKS, model)
	end
	addRoof(frame, 4, 3.9, 2.2, 3.5, RED, model)
end

-- 길가의 시설 --------------------------------------------------------------------
-- 불이 나간 가로등
local function buildStreetLamp(frame: CFrame, model: Model)
	pole(0.9, 1.6, frame * C(0, 0.3, 0), IRON, METAL, model)
	pole(0.4, 14, frame * C(0, 6.4, 0), IRON, METAL, model)
	beam(frame, V(0, 13, 0), V(0, 13.8, -2.6), 0.25, 0.25, IRON, METAL, model)
	detail(V(0.9, 0.35, 1.8), frame * C(0, 13.8, -3.2), IRON, METAL, model)
	detail(V(0.7, 0.1, 1.5), frame * C(0, 13.6, -3.2), Color3.fromRGB(200, 204, 196), Enum.Material.Glass, model)
	detail(V(0.85, 0.12, 1.7), frame * C(0, 14.02, -3.2), SNOW, SNOWY, model)
end

local function buildUtilityPole(frame: CFrame, model: Model)
	pole(0.9, 28, frame * C(0, 12.8, 0), DARK_WOOD, WOODEN, model)
	for _, y in { 22, 25 } do
		detail(V(6.4, 0.35, 0.35), frame * C(0, y, -0.5), WOOD, WOODEN, model)
		detail(V(6.3, 0.1, 0.35), frame * C(0, y + 0.22, -0.5), SNOW, SNOWY, model)
		for _, x in { -2.9, -1.4, 1.4, 2.9 } do
			rod(0.3, 0.6, frame * C(x, y + 0.45, -0.5), WHITE, PLASTIC, model)
		end
	end
	rod(1.6, 2.6, frame * C(1.2, 18.5, 0), STEEL, METAL, model) -- 변압기
	beam(frame, V(2.8, 25.4, -0.5), V(2.2, 14, -1.4), 0.08, 0.08, BLACK, PLASTIC, model) -- 끊어져 늘어진 전선
end

local function buildWell(frame: CFrame, model: Model)
	for i = 0, 7 do -- 둥글게 쌓은 돌
		local at = frame * CFrame.Angles(0, i * math.pi / 4, 0) * C(0, 1, -2.1)
		solid(V(1.9, 3.4, 0.8), at, ShapeKit.Vary(Color3.fromRGB(128, 130, 136), 0.06), Enum.Material.Cobblestone, model)
		detail(V(1.8, 0.14, 0.75), at * C(0, 1.76, 0), SNOW, SNOWY, model)
	end
	local ice = solid(V(3.6, 0.3, 3.6), frame * C(0, 1.4, 0), Color3.fromRGB(176, 214, 234), Enum.Material.Ice, model)
	ice.CastShadow = false
	for _, side in { -1, 1 } do
		solid(V(0.4, 7.8, 0.4), frame * C(side * 2.5, 3.4, 0), DARK_WOOD, WOODEN, model)
	end
	rod(0.4, 5, frame * C(0, 5.6, 0) * CFrame.Angles(0, 0, HALF), WOOD, WOODEN, model)
	rod(0.08, 1.6, frame * C(0, 4.7, 0), PALE_WOOD, Enum.Material.Fabric, model)
	rod(0.9, 0.9, frame * C(0, 3.5, 0), WOOD, WOODEN, model) -- 두레박
	addRoof(frame, 6.4, 4.4, 6.6, 8.4, DARK_WOOD, model)
end

-- 바람을 막아 주는 버스 정류장. 앞쪽만 열려 있음
local function buildBusStop(frame: CFrame, model: Model)
	solid(V(11, 0.6, 5), frame * C(0, -0.15, 0), Color3.fromRGB(142, 145, 148), Enum.Material.Concrete, model)
	local floor = frame * C(0, 0.15, 0)
	solid(V(10.4, 7, 0.25), floor * C(0, 3.5, 2.2), BLUE, METAL, model)
	for _, side in { -1, 1 } do
		solid(V(0.25, 7, 4), floor * C(side * 5.1, 3.5, 0.3), BLUE, METAL, model)
	end
	solid(V(11.2, 0.3, 5.6), floor * C(0, 7.2, -0.1) * CFrame.Angles(math.rad(-3), 0, 0), IRON, METAL, model)
	detail(V(11, 0.3, 5.4), floor * C(0, 7.48, -0.1) * CFrame.Angles(math.rad(-3), 0, 0), SNOW, SNOWY, model)
	detail(V(6, 1.1, 0.15), floor * C(0, 6.5, -2.5), WHITE, PLASTIC, model)
	write("버스 정류장", 5.6, 0.9, floor * C(0, 6.5, -2.62), BLUE, model)
	detail(V(2, 2.8, 0.06), floor * C(3.7, 4, 2.05), WHITE, PLASTIC, model) -- 빛바랜 노선도
	addBench(floor * C(-1, 0, 1.1), model, "버스 정류장")
end

local function buildTrafficCone(frame: CFrame, model: Model)
	local ORANGE = Color3.fromRGB(232, 98, 36)
	solid(V(1.7, 0.2, 1.7), frame * C(0, 0.08, 0), BLACK, PLASTIC, model)
	for i, width in { 1.25, 1, 0.76, 0.5 } do
		pole(width, 0.65, frame * C(0, i * 0.62 - 0.15, 0), if i % 2 == 0 then WHITE else ORANGE, PLASTIC, model)
	end
end

-- 길을 막는 줄무늬 울타리
local function buildBarricade(frame: CFrame, model: Model)
	for _, x in { -2.4, 2.4 } do
		for _, z in { -1, 1 } do
			beam(frame, V(x, -0.4, z * 1.1), V(x, 3.9, z * 0.1), 0.25, 0.25, STEEL, METAL, model)
		end
	end
	for _, y in { 1.9, 3.3 } do
		solid(V(6.4, 0.8, 0.2), frame * C(0, y, -0.35), WHITE, PLASTIC, model)
		for i = -2, 2 do
			detail(V(0.62, 0.8, 0.22), frame * C(i * 1.28, y, -0.35), RED, PLASTIC, model)
		end
	end
	detail(V(6.3, 0.12, 0.3), frame * C(0, 3.76, -0.35), SNOW, SNOWY, model)
end

FacilityShapes.Build = {
	WoodFence = buildWoodFence, RailFence = buildRailFence, FenceGate = buildFenceGate,
	Swing = buildSwing, Slide = buildSlide, Seesaw = buildSeesaw,
	PicnicTable = buildPicnicTable, OutdoorChair = buildOutdoorChair, Bench = buildBench,
	SignStop = buildStopSign, SignYield = buildYieldSign, SignSpeed = buildSpeedSign, SignNoEntry = buildNoEntrySign, SignCurve = buildCurveSign,
	SignSlippery = warningSign("!", "미끄럼 주의"), SignAnimal = warningSign("🦌", "야생동물 주의"),
	SignVillage = guideSign("마을 →", GREEN), SignBeach = guideSign("해변 →", BLUE),
	OutdoorBox = buildOutdoorBox, ToolShed = buildToolShed, WoodPile = buildWoodPile, Mailbox = buildMailbox,
	TrashCan = barrel(GREEN, 2, 3, false), Barrel = barrel(Color3.fromRGB(58, 98, 138), 2.4, 3.6, true), DogHouse = buildDogHouse,
	StreetLamp = buildStreetLamp, UtilityPole = buildUtilityPole, Well = buildWell, BusStop = buildBusStop,
	TrafficCone = buildTrafficCone, Barricade = buildBarricade,
	CaveCrystal = CrystalShape.Build, -- 지형 탭에서 놓는 동굴의 조명
} :: { [string]: Builder }

-- 동굴 위에 놓으면 땅 위가 아니라 동굴 바닥에 놓이는 것
FacilityShapes.InCaves = { CaveCrystal = true } :: { [string]: boolean }
-- 선으로 그려서 놓는 담장
FacilityShapes.Lines = { WoodFence = true, RailFence = true } :: { [string]: boolean }
-- 끝끼리 이어지는 담장
FacilityShapes.Fences = { WoodFence = true, RailFence = true, FenceGate = true } :: { [string]: boolean }

return FacilityShapes
