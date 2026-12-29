-- ServerScriptService -> HouseBuilder (ModuleScript)
-- 로컬 파일: src/server/HouseBuilder.luau
--
-- 걸어서 들어가는 집을 만듭니다. 부서진 집과, 맵 에디터로만 놓는 온전한 집(지붕과 벽이 모두 있고 문을 여닫음)이 있음
-- 창문과 가구는 자리만 정하고, 놓고 떼는 것은 PropService 가 처리
-- 난로를 누르면 클라이언트의 FireMenu 가 메뉴를 띄움. 불이 켜지면 불꽃이 밝음

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildCatalog = require(ReplicatedStorage:WaitForChild("BuildCatalog"))
local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local LandscapeBuilder = require(script.Parent:WaitForChild("LandscapeBuilder"))
local MapLayout = require(script.Parent:WaitForChild("MapLayout"))
local PropService = require(script.Parent:WaitForChild("PropService"))
local ShapeKit = require(script.Parent:WaitForChild("ShapeKit"))

local HouseBuilder = {}


-- 집마다: 불과 함께 켜지는 파트들, 난로 프롬프트, 지금 표시 중인 상태
-- 안쪽 영역(Center 기준 Size)
type House = {
	Glowing: { BasePart },
	Prompt: ProximityPrompt,
	Seconds: number?,
	Center: CFrame,
	Size: Vector3,
	Stove: BasePart,
	Frame: CFrame, -- 집 바닥의 가운데. 앞(-Z)이 입구
	Style: number, -- STYLES 의 번호
	IsWhole: boolean, -- 부서지지 않은 집
	Plan: number, -- PLANS 의 번호 (음수면 좌우를 뒤집은 것)
	Model: Model,
	IsRemoved: boolean, -- 맵 에디터로 없앤 집
	Kept: number, -- 꺼진 난로에 들어 있는 나무토막이 탈 시간 (초). 불피우기로 피우면 이만큼 더 탐
}
local houses: { House } = {}

-- 집 크기. 지붕·굴뚝·처마는 BASE 크기로 만든 뒤 SCALE 배로 키움 (scaleUp). 가구와 창문은 원래 크기 그대로
local SCALE = GameConfig.Houses.Scale
local BASE = Vector3.new(18, 9, 16)
local RUIN = BASE * SCALE

-- 집 안의 구조. 새로 세울 때마다 무작위로 고르고, 절반은 좌우를 뒤집음 (번호를 음수로 적음). 맵 에디터로 저장하면 번호도 함께 저장되므로 순서를 바꾸지 말고 뒤에 더할 것
--   위치는 집 바닥 가운데 기준이고, 벽에 붙는 것은 벽에서 잰 거리로 적어 집 크기가 바뀌어도 벽에 붙음. 앞(-Z)이 입구
--   Stove: { x, z, 각도 }, LogSide: 난로 옆 장작이 놓이는 쪽, Window: 뒷벽 세 칸 중 창문이 난 칸 (-1, 0, 1. 양 옆벽의 창문은 늘 z = BACK / 4)
--   Walls: 칸막이 { x1, z1, x2, z2 } (사람이 지나는 틈은 4 스터드 넘게), Props: 가구 { 종류, x, z, 각도 }. 각도 0 은 뒷벽, 90 은 오른쪽 벽, -90 은 왼쪽 벽, 180 은 앞벽을 등진 것
local SIDE, BACK = RUIN.X / 2, RUIN.Z / 2
local PLANS = {
	{ -- 1. 칸막이 없는 방 하나
		Stove = { 0, BACK - 2.6, 0 }, LogSide = 1, Window = 1,
		Walls = {},
		Props = {
			{ "Cabinet", -SIDE + 2.7, BACK - 1.7, 0 },
			{ "Drawers", RUIN.X / 3 - 0.2, BACK - 1.6, 0 },
			{ "Chest", SIDE - 2.2, 0.8, 90 },
			{ "Bed", SIDE - 2.4, -BACK + 4.4, 180 }, -- 베개가 앞벽 쪽
			{ "Table", -SIDE + 3.5, 0, 0 },
			{ "Chair", -SIDE + 6.7, 0.2, 90 },
			{ "Chair", -SIDE + 3.6, -3.2, 180 },
		},
	},
	{ -- 2. 오른쪽 뒤에 침실
		Stove = { -1.6, BACK - 2.6, 0 }, LogSide = -1, Window = 1,
		Walls = { { 2.4, -0.5, 2.4, BACK }, { 7.4, -0.5, SIDE, -0.5 } },
		Props = {
			{ "Bed", SIDE - 2.4, BACK - 4.2, 0 },
			{ "Drawers", 5.05, BACK - 1.6, 0 },
			{ "Cabinet", -SIDE + 2.5, BACK - 1.7, 0 },
			{ "Chest", SIDE - 2.2, -4.2, 90 },
			{ "Table", -SIDE + 3.5, 0, 0 },
			{ "Chair", -SIDE + 6.7, 0.2, 90 },
			{ "Chair", -SIDE + 3.6, -3.2, 180 },
		},
	},
	{ -- 3. 앞쪽은 창고 겸 현관, 뒤쪽은 난로가 오른쪽 벽에 붙은 살림방
		Stove = { SIDE - 2.6, BACK - 3.6, 90 }, LogSide = 1, Window = 0,
		Walls = { { -SIDE, -1, -8.4, -1 }, { -3.4, -1, SIDE, -1 } },
		Props = {
			{ "Bed", -SIDE + 2.4, BACK - 4.2, 0 },
			{ "Table", -1, BACK - 2.9, 0 },
			{ "Chair", 2.2, BACK - 2.9, 90 },
			{ "Chair", -1, BACK - 6, 180 },
			{ "Cabinet", -SIDE + 1.7, -5.4, -90 },
			{ "Drawers", 3.4, -2.5, 0 },
			{ "Chest", SIDE - 2.2, -5.6, 90 },
		},
	},
	{ -- 4. 왼쪽에 길쭉한 창고
		Stove = { 0.6, BACK - 2.6, 0 }, LogSide = 1, Window = 1,
		Walls = { { -4.5, -BACK, -4.5, -3.2 }, { -4.5, 1.6, -4.5, BACK } },
		Props = {
			{ "Bed", SIDE - 2.4, BACK - 4.2, 0 },
			{ "Table", SIDE - 3.2, -2.5, 0 },
			{ "Chair", SIDE - 6.3, -2.5, -90 },
			{ "Chair", SIDE - 3.2, -5.7, 180 },
			{ "Chest", -8, BACK - 1.8, 0 },
			{ "Drawers", -SIDE + 1.6, 3.4, -90 },
			{ "Cabinet", -SIDE + 1.7, -5.8, -90 },
		},
	},
	{ -- 5. 난로는 왼쪽 벽, 침대는 오른쪽 앞의 칸막이 뒤
		Stove = { -SIDE + 2.6, BACK - 3.6, -90 }, LogSide = -1, Window = 1,
		Walls = { { 6.4, -1.8, SIDE, -1.8 } },
		Props = {
			{ "Bed", SIDE - 2.4, -BACK + 4.4, 180 },
			{ "Cabinet", SIDE - 2.5, -0.15, 180 },
			{ "Drawers", SIDE - 3, BACK - 1.6, 0 },
			{ "Table", 1.5, BACK - 3.4, 0 },
			{ "Chair", 4.7, BACK - 3.4, 90 },
			{ "Chair", 1.5, BACK - 6.6, 180 },
			{ "Chest", -SIDE + 2.2, -4.6, -90 },
		},
	},
	{ -- 6. 난로 양옆을 칸막이로 막아 뒤쪽이 세 칸
		Stove = { 0, BACK - 2.6, 0 }, LogSide = 1, Window = 1,
		Walls = { { -4.2, 3, -4.2, BACK }, { 6.2, 3, 6.2, BACK } },
		Props = {
			{ "Bed", -SIDE + 2.4, BACK - 4.2, 0 },
			{ "Chest", SIDE - 2.6, BACK - 1.8, 0 },
			{ "Cabinet", SIDE - 1.7, -1.6, 90 },
			{ "Drawers", -SIDE + 1.6, -4.4, -90 },
			{ "Table", 7, -6.4, 0 },
			{ "Chair", 7, -3.2, 0 },
			{ "Chair", 3.9, -6.4, -90 },
		},
	},
}

-- 구조를 번호로 꺼냄. 음수면 좌우를 뒤집음
type Plan = { Stove: { number }, LogSide: number, Window: number, Walls: { { number } }, Props: { { any } } }
local function getPlan(number: number): Plan
	local plan: Plan = PLANS[math.abs(number)] or PLANS[1]
	local flip = if number < 0 then -1 else 1
	local walls, props = {}, {}
	for i, wall in plan.Walls do
		walls[i] = { wall[1] * flip, wall[2], wall[3] * flip, wall[4] }
	end
	for i, prop in plan.Props do
		props[i] = { prop[1], prop[2] * flip, prop[3], prop[4] * flip }
	end
	return { Stove = { plan.Stove[1] * flip, plan.Stove[2], plan.Stove[3] * flip }, LogSide = plan.LogSide * flip, Window = plan.Window * flip, Walls = walls, Props = props }
end

-- 새 집의 구조를 무작위로 고름. 바로 앞에 세운 집과는 다르게
local lastPlan = 0
local function pickPlan(random: Random): number
	local number = random:NextInteger(1, #PLANS - (if lastPlan > 0 then 1 else 0))
	if lastPlan > 0 and number >= lastPlan then
		number += 1
	end
	lastPlan = number
	return if random:NextNumber() < 0.5 then -number else number
end

local LOG = Color3.fromRGB(104, 76, 54)
local DARK_WOOD = Color3.fromRGB(70, 50, 38)
local LIGHT_WOOD = Color3.fromRGB(142, 106, 74)
local IRON = Color3.fromRGB(46, 48, 54)
local WARM_LIGHT = Color3.fromRGB(255, 190, 110)
local UNLIT = Color3.fromRGB(38, 44, 54) -- 불 꺼진 창문·등불
local SNOW = Color3.fromRGB(232, 240, 248)

-- 모든 위치는 frame(집 또는 방의 바닥 가운데) 기준. 앞쪽은 -Z
local function makePart(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance, className: string?): BasePart
	local part = Instance.new(className or "Part") :: BasePart
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Parent = parent
	return part
end

local function addLight(parent: Instance, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = WARM_LIGHT
	light.Range = range
	light.Brightness = brightness
	light.Parent = parent
end

local function addPrompt(part: BasePart, action: string, object: string, onTriggered: (Player) -> ()): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Style = Enum.ProximityPromptStyle.Custom -- 안내는 클라이언트의 PromptBar 가 화면 아래에 그림
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(onTriggered)
	return prompt
end

local WOOD, METAL, FABRIC, STONE = Enum.Material.Wood, Enum.Material.Metal, Enum.Material.Fabric, Enum.Material.Cobblestone
local ALONG_X, ALONG_Z = CFrame.Angles(0, 0, math.pi / 2), CFrame.Angles(math.pi / 2, 0, 0) -- 둥근 막대를 눕히는 방향

-- 바닥에 쌓인 눈 더미
local function addDrift(place: CFrame, size: Vector3, parent: Instance)
	ShapeKit.Blob(size, place, SNOW, Enum.Material.Snow, parent)
end

-- 난로. frame 은 난로 바닥 가운데, 연통은 pipeTop 높이까지, logSide 는 장작이 놓이는 쪽 (-1 또는 1)
local function buildStove(frame: CFrame, pipeTop: number, logSide: number, parent: Instance, glowing: { BasePart }): BasePart
	local group = Instance.new("Model") -- 집 모델에 바로 넣으면 안내의 노란 점과 정면 판정이 집 전체의 가운데로 잡힘
	group.Name = "StoveGroup"
	group.Parent = parent
	local stove = makePart("Stove", Vector3.new(5, 4.5, 3.5), frame * CFrame.new(0, 2.25, 0), IRON, Enum.Material.Metal, group)
	makePart("StovePipe", Vector3.new(1.2, pipeTop - 4.5, 1.2), frame * CFrame.new(0, (pipeTop + 4.5) / 2, 0.8), IRON, Enum.Material.Metal, parent)
	local fire = makePart("StoveFire", Vector3.new(2.8, 1.8, 0.2), frame * CFrame.new(0, 2, -1.8), WARM_LIGHT, Enum.Material.Neon, stove) -- 불꽃을 눌러도 메뉴가 나오게 난로 아래에 넣음
	addLight(fire, 30, 2.5)
	-- 받침돌, 다리, 윗판, 화구 창살, 손잡이, 연통 마디, 주전자, 옆에 쌓은 장작
	ShapeKit.Detail(Vector3.new(6.4, 0.3, 5.4), frame * CFrame.new(0, 0.1, -0.4), Color3.fromRGB(104, 102, 104), STONE, stove)
	ShapeKit.Detail(Vector3.new(5.5, 0.3, 4), frame * CFrame.new(0, 4.6, 0), Color3.fromRGB(34, 36, 40), METAL, stove)
	ShapeKit.Detail(Vector3.new(5.2, 0.3, 3.7), frame * CFrame.new(0, 0.5, 0), Color3.fromRGB(34, 36, 40), METAL, stove)
	for _, side in { -1, 1 } do
		ShapeKit.Detail(Vector3.new(0.3, 2.4, 0.3), frame * CFrame.new(side * 1.55, 2, -1.85), Color3.fromRGB(74, 76, 82), METAL, stove)
		ShapeKit.Detail(Vector3.new(3.4, 0.3, 0.3), frame * CFrame.new(0, 2 + side * 1.05, -1.85), Color3.fromRGB(74, 76, 82), METAL, stove)
		ShapeKit.Rod(0.14, 1.9, frame * CFrame.new(side * 0.7, 2, -1.95), IRON, METAL, stove)
	end
	ShapeKit.Rod(0.18, 0.9, frame * CFrame.new(1.9, 2.1, -2.05), Color3.fromRGB(186, 150, 92), METAL, stove)
	for y = 6, pipeTop - 1, 2.5 do
		ShapeKit.Detail(Vector3.new(1.45, 0.25, 1.45), frame * CFrame.new(0, y, 0.8), Color3.fromRGB(70, 72, 78), METAL, stove)
	end
	local kettle = frame * CFrame.new(-1.5, 5.3, -0.4)
	ShapeKit.Blob(Vector3.new(1.4, 1.2, 1.4), kettle, Color3.fromRGB(120, 126, 134), METAL, stove)
	ShapeKit.Rod(0.22, 0.9, kettle * CFrame.new(-0.75, 0.15, 0) * CFrame.Angles(0, 0, math.rad(48)), Color3.fromRGB(120, 126, 134), METAL, stove)
	ShapeKit.Blob(Vector3.new(0.3, 0.3, 0.3), kettle * CFrame.new(0, 0.65, 0), IRON, METAL, stove)
	for i, spot in { { 0, 0.5 }, { 0.8, 0.5 }, { 1.6, 0.5 }, { 0.4, 1.15 }, { 1.2, 1.15 } } do
		ShapeKit.Log(0.75, 2.4 + i % 2 * 0.3, frame * CFrame.new((3.5 + spot[1]) * logSide, spot[2], 0.4) * ALONG_Z, ShapeKit.Vary(LIGHT_WOOD, 0.08), parent)
	end
	local flame = Instance.new("Fire") -- 난로 앞의 작은 불꽃
	flame.Size = 2
	flame.Heat = 3
	flame.Parent = fire
	table.insert(glowing, fire)
	return stove
end

-- 집 모양 -------------------------------------------------------------------
-- 부서진 집은 앞의 것들(RUIN_STYLES 개)을 세워지는 순서대로 돌아가며 사용. 맵에 번호로 저장되므로 순서를 바꾸지 말 것
-- IsWhole: 온전한 집. Roof: 지붕 모양, HasTallSide: 옆벽 한쪽이 앞까지 온전함, Extra: 덧붙은 것
local STYLES = {
	{ Roof = "Gable", HasTallSide = true, Extra = "Porch", Color = Color3.fromRGB(104, 82, 64), Material = Enum.Material.WoodPlanks },
	{ Roof = "Cross", HasTallSide = true, Extra = "Chimney", Color = Color3.fromRGB(112, 62, 52), Material = Enum.Material.WoodPlanks },
	{ Roof = "Spire", HasTallSide = true, Color = Color3.fromRGB(118, 120, 126), Material = Enum.Material.Cobblestone },
	{ Roof = "Shed", Extra = "Porch", Color = Color3.fromRGB(78, 92, 104), Material = Enum.Material.WoodPlanks },
	{ Roof = "Flat", Extra = "Chimney", Color = Color3.fromRGB(92, 78, 68), Material = Enum.Material.WoodPlanks },
	{ IsWhole = true, Roof = "Gable", Extra = "Porch", Color = Color3.fromRGB(150, 110, 76), Material = Enum.Material.WoodPlanks },
	{ IsWhole = true, Roof = "Cross", Extra = "Chimney", Color = Color3.fromRGB(136, 72, 58), Material = Enum.Material.WoodPlanks },
	{ IsWhole = true, Roof = "Hip", Extra = "Porch", Color = Color3.fromRGB(134, 136, 142), Material = Enum.Material.Cobblestone },
}
local RUIN_STYLES = 5
local V = Vector3.new

-- 지붕 짓기. 돌려주는 값: 난로 연통이 지붕 밖으로 나오는 높이
-- 좌표는 집 바닥 가운데 기준이고, side 는 벽이 앞까지 남은 쪽 (-1 또는 1)
local function buildRoof(frame: CFrame, parent: Instance, style: any, side: number): number
	local w, h, d = BASE.X, BASE.Y, BASE.Z
	local outX, outZ = w / 2 + 1, d / 2 + 1 -- 처마 끝

	-- 꼭짓점 3개나 4개(둘레 순서)로 된 판
	local function plate(points: { Vector3 }, thickness: number, color: Color3, material: Enum.Material)
		local boxes = {}
		for i = 3, #points do
			BuildCatalog.AddTriangle(boxes, points[1], points[i - 1], points[i], thickness)
		end
		for _, box in boxes do
			makePart("RuinRoof", box[1], frame * box[2], color, material, parent, "WedgePart")
		end
	end
	-- 널빤지 위에 눈이 덮인 지붕면
	local function slope(points: { Vector3 })
		local normal = (points[2] - points[1]):Cross(points[3] - points[1]).Unit
		normal = if normal.Y < 0 then -normal else normal
		local wood, snow = {}, {}
		for i, point in points do
			wood[i], snow[i] = point + normal * 0.35, point + normal * 0.75
		end
		plate(wood, 0.35, DARK_WOOD, Enum.Material.WoodPlanks)
		plate(snow, 0.5, SNOW, Enum.Material.Snow)
	end
	-- 지붕 아래의 세모난 벽
	local function gable(a: Vector3, b: Vector3, c: Vector3)
		plate({ a, b, c }, 0.7, style.Color, style.Material)
	end
	-- 두 점을 잇는 나무. reach 가 1보다 작으면 중간에서 부러진 것
	local function beam(from: Vector3, to: Vector3, thickness: number, reach: number?)
		local tip = from:Lerp(to, reach or 1)
		ShapeKit.Detail(V(thickness, thickness, (tip - from).Magnitude), frame * CFrame.lookAt((from + tip) / 2, tip), LOG, WOOD, parent)
	end
	local function icicles(from: Vector3, to: Vector3)
		for i = 0, 9 do
			local length = 0.4 + math.random() * 1.4
			ShapeKit.Blob(V(0.24, length, 0.24), frame * CFrame.new(from:Lerp(to, (i + 0.5) / 10) - V(0, length / 2, 0)), Color3.fromRGB(196, 224, 244), Enum.Material.Ice, parent)
		end
	end

	if style.IsWhole then -- 온전한 지붕: 네 방향이 모두 덮임
		local top = h + 7
		if style.Roof == "Gable" then -- 앞뒤로 긺
			local eave = h - 7 / 9
			for _, x in { -outX, outX } do
				slope({ V(x, eave, -outZ), V(x, eave, outZ), V(0, top, outZ), V(0, top, -outZ) })
				icicles(V(x, eave, -outZ), V(x, eave, outZ))
			end
			for _, z in { -d / 2, d / 2 } do
				gable(V(-w / 2, h, z), V(w / 2, h, z), V(0, top, z))
			end
			beam(V(0, top - 0.2, -outZ), V(0, top - 0.2, outZ), 0.7)
			for _, z in { -5, 0, 5 } do
				beam(V(-w / 2, h - 0.4, z), V(w / 2, h - 0.4, z), 0.6)
			end
			return top + 2
		elseif style.Roof == "Cross" then -- 양옆으로 긺
			local eave = h - 7 / 8
			for _, z in { -outZ, outZ } do
				slope({ V(-outX, eave, z), V(outX, eave, z), V(outX, top, 0), V(-outX, top, 0) })
				icicles(V(-outX, eave, z), V(outX, eave, z))
			end
			for _, x in { -w / 2, w / 2 } do
				gable(V(x, h, -d / 2), V(x, h, d / 2), V(x, top, 0))
			end
			beam(V(-outX, top - 0.2, 0), V(outX, top - 0.2, 0), 0.7)
		else -- 네 면이 가운데 꼭대기로 모임
			local peak, eave = V(0, top, 0), h - 0.8
			local corners = { V(-outX, eave, -outZ), V(outX, eave, -outZ), V(outX, eave, outZ), V(-outX, eave, outZ) }
			for i, corner in corners do
				local nextCorner = corners[i % 4 + 1]
				slope({ corner, nextCorner, peak })
				icicles(corner, nextCorner)
				beam(peak - V(0, 0.3, 0), corner - V(0, 0.3, 0), 0.5)
			end
		end
		beam(V(-w / 2, h - 0.4, 0), V(w / 2, h - 0.4, 0), 0.6)
		return h + 4.5
	elseif style.Roof == "Gable" then -- 앞뒤로 긴 뾰족한 지붕. 한쪽 면은 앞부분이 무너짐
		local top, eave = h + 7, h - 7 / 9
		local broken = math.random(-10, 20) / 10
		slope({ V(side * outX, eave, -outZ), V(side * outX, eave, outZ), V(0, top, outZ), V(0, top, -outZ) })
		slope({ V(-side * outX, eave, broken), V(-side * outX, eave, outZ), V(0, top, outZ), V(0, top, broken) })
		gable(V(-w / 2, h, d / 2), V(w / 2, h, d / 2), V(0, top, d / 2))
		beam(V(0, top - 0.2, -outZ), V(0, top - 0.2, d / 2), 0.7)
		for _, z in { -7, -4.6, -2.2 } do
			beam(V(0, top - 0.2, z), V(-side * outX, eave, z), 0.4, math.random(30, 80) / 100)
		end
		for _, z in { -5, 0.5 } do
			beam(V(side * w / 2, h - 0.4, z), V(-side * w / 2, h - 0.4, z), 0.6, if z < 0 then 0.6 else 1)
		end
		icicles(V(side * outX, eave, -outZ), V(side * outX, eave, outZ))
		return top + 2
	elseif style.Roof == "Cross" then -- 양옆으로 긴 뾰족한 지붕. 앞면은 한쪽 위만 남음
		local top, eave = h + 7, h - 7 / 8
		slope({ V(-outX, eave, outZ), V(outX, eave, outZ), V(outX, top, 0), V(-outX, top, 0) })
		slope({ V(side * outX, top, 0), V(side * 1, top, 0), V(side * 2.5, top - 4, -4 * 8 / 7), V(side * outX, top - 5.5, -5.5 * 8 / 7) })
		gable(V(side * w / 2, h, -d / 2), V(side * w / 2, h, d / 2), V(side * w / 2, top, 0))
		gable(V(-side * w / 2, h, 0), V(-side * w / 2, h, d / 2), V(-side * w / 2, top, 0))
		beam(V(-w / 2, top - 0.2, 0), V(w / 2, top - 0.2, 0), 0.7)
		for _, x in { 0.5, 3.5, 6.5 } do
			beam(V(-side * x, top - 0.2, 0), V(-side * x, eave, -outZ), 0.4, math.random(30, 80) / 100)
		end
		beam(V(-w / 2, h - 0.4, 0.4), V(w / 2, h - 0.4, 0.4), 0.6)
		icicles(V(-outX, eave, outZ), V(outX, eave, outZ))
		return h + 4.5
	elseif style.Roof == "Spire" then -- 가운데가 높이 솟은 뾰족탑. 앞면과 한쪽 앞이 무너짐
		local peak, eave = V(0, h + 10, 0), h - 1
		local tall, low = side * outX, -side * outX
		slope({ V(-outX, eave, outZ), V(outX, eave, outZ), peak })
		slope({ V(tall, eave, -outZ), V(tall, eave, outZ), peak })
		slope({ V(low, eave, 0), V(low, eave, outZ), peak })
		beam(peak, V(low, eave, -outZ), 0.6, 0.65)
		beam(peak, V(0, eave, -outZ), 0.5, 0.45)
		beam(peak, V(tall, eave, -outZ), 0.6)
		beam(V(-w / 2, h - 0.4, 0.4), V(w / 2, h - 0.4, 0.4), 0.6)
		ShapeKit.Rod(0.3, 3, frame * CFrame.new(0, h + 12, 0), IRON, METAL, parent) -- 꼭대기 장식
		ShapeKit.Blob(V(0.8, 0.8, 0.8), frame * CFrame.new(0, h + 13.4, 0), IRON, METAL, parent)
		icicles(V(tall, eave, -outZ), V(tall, eave, outZ))
		return h + 5
	elseif style.Roof == "Shed" then -- 앞이 높고 뒤로 기운 외쪽지붕. 가운데에 구멍
		local top, eave = h + 5 * 9 / 8, h - 5 / 8
		slope({ V(-outX, eave, outZ), V(2.2, eave, outZ), V(1.4, top, -1), V(-outX, top, -1) })
		slope({ V(5.4, eave, outZ), V(outX, eave, outZ), V(outX, top, -1), V(4.4, top, -1) })
		for _, x in { -1, 1 } do
			gable(V(x * w / 2, h, 0), V(x * w / 2, h, d / 2), V(x * w / 2, h + 5, 0))
		end
		beam(V(-w / 2, h + 4.7, 0), V(w / 2, h + 4.7, 0), 0.7)
		beam(V(-w / 2, h - 0.4, 0), V(w / 2, h - 0.4, 0), 0.6)
		beam(V(3.4, h + 4.7, 0), V(3.4, h, d / 2), 0.4)
		icicles(V(-outX, top, -1), V(1.4, top, -1))
		return h + 4.5
	end
	-- 평평한 지붕의 뒤쪽 절반과 드러난 들보
	makePart("RuinRoof", V(w + 1.5, 0.7, d / 2 + 1), frame * CFrame.new(0, h + 0.3, d / 4 + 0.3), SNOW, Enum.Material.Snow, parent)
	ShapeKit.Detail(V(w + 1.7, 0.3, d / 2 + 1.2), frame * CFrame.new(0, h - 0.1, d / 4 + 0.3), DARK_WOOD, Enum.Material.WoodPlanks, parent)
	beam(V(-w / 4, h - 0.6, -d * 0.42), V(-w / 4, h - 0.6, d * 0.18), 0.7)
	beam(V(w / 4, h - 0.6, -d * 0.24), V(w / 4, h - 0.6, d * 0.2), 0.7)
	icicles(V(-w / 2, h - 0.2, -0.1), V(w / 2, h - 0.2, -0.1))
	return h + 3
end

-- 집 뒤의 돌 굴뚝(chimneySide 쪽. isWhole 이 아니면 무너짐), 또는 입구 앞의 기운 처마
local function buildExtra(frame: CFrame, parent: Instance, kind: string?, chimneySide: number, isWhole: boolean)
	local d = BASE.Z
	if kind == "Chimney" then
		local base = frame * CFrame.new(5.5 * chimneySide, 0, d / 2 + 1.5)
		local color = Color3.fromRGB(112, 110, 114)
		makePart("RuinChimney", V(3, 15, 2.2), base * CFrame.new(0, 7.5, 0), color, STONE, parent)
		if isWhole then -- 갓돌과 그 위의 눈
			ShapeKit.Detail(V(3.6, 0.8, 2.8), base * CFrame.new(0, 15.3, 0), ShapeKit.Vary(color, 0.05), STONE, parent)
			addDrift(base * CFrame.new(0, 15.7, 0), V(3.4, 0.8, 2.6), parent)
			return
		end
		for _ = 1, 5 do -- 부서진 윗부분과 떨어진 돌
			ShapeKit.Detail(V(1.2, 1 + math.random() * 1.6, 1), base * CFrame.new(math.random(-9, 9) / 10, 15.2, math.random(-5, 5) / 10), ShapeKit.Vary(color, 0.08), STONE, parent)
			ShapeKit.Detail(V(1.1, 0.9, 1), base * CFrame.new(math.random(-40, 40) / 10, 0.4, math.random(15, 40) / 10) * CFrame.Angles(0, math.random() * 3, 0), ShapeKit.Vary(color, 0.08), STONE, parent)
		end
	elseif kind == "Porch" then
		for _, side in { -1, 1 } do
			for _, spot in { { -d / 2 - 0.9, 8.2 }, { -d / 2 - 4.4, 7 } } do
				makePart("RuinPost", V(0.6, spot[2], 0.6), frame * CFrame.new(side * 4.8, spot[2] / 2, spot[1]), DARK_WOOD, WOOD, parent)
			end
		end
		local tilt = frame * CFrame.new(0, 7.8, -d / 2 - 2.7) * CFrame.Angles(math.rad(-19), 0, math.rad(2))
		makePart("RuinRoof", V(11, 0.35, 5.2), tilt, DARK_WOOD, Enum.Material.WoodPlanks, parent)
		ShapeKit.Detail(V(10.6, 0.45, 5), tilt * CFrame.new(0, 0.38, 0), SNOW, Enum.Material.Snow, parent)
	end
end

-- folder 안의 파트를 집 바닥 가운데(frame) 기준으로 SCALE 배 키우고 parent 로 옮김
local function scaleUp(frame: CFrame, folder: Instance, parent: Instance)
	for _, part in folder:GetChildren() do
		if part:IsA("BasePart") then
			local offset = frame:ToObjectSpace(part.CFrame)
			part.Size *= SCALE
			part.CFrame = frame * (offset.Rotation + offset.Position * SCALE)
		end
		part.Parent = parent
	end
	folder:Destroy()
end

-- 온전한 집의 문. offset: 집 바닥 가운데에서 잰 문의 자리. 바깥쪽으로 열림
local DOOR_WIDTH, DOOR_HEIGHT = 5, 8
local function buildDoor(house: Model, offset: CFrame)
	local door = Instance.new("Model") -- 경첩을 축으로 문짝 전체를 돌림
	door.Name = "Door"
	local frame, hinge = house.WorldPivot * offset, offset * CFrame.new(-DOOR_WIDTH / 2, 0, 0)
	local tall = DOOR_HEIGHT - 0.5
	local panel = makePart("Panel", Vector3.new(DOOR_WIDTH - 0.1, tall, 0.4), frame * CFrame.new(0, 0.42 + tall / 2, 0), Color3.fromRGB(116, 78, 50), Enum.Material.WoodPlanks, door)
	for _, y in { 1.6, 6.6 } do
		ShapeKit.Detail(Vector3.new(DOOR_WIDTH - 0.4, 0.5, 0.56), frame * CFrame.new(0, y, 0), DARK_WOOD, WOOD, door)
	end
	ShapeKit.Blob(Vector3.new(0.45, 0.45, 1), frame * CFrame.new(1.9, 4, 0), Color3.fromRGB(186, 150, 92), METAL, door)
	door.WorldPivot = house.WorldPivot * hinge
	door.Parent = house
	local isOpen = false
	local prompt: ProximityPrompt
	prompt = addPrompt(panel, "열기", "문", function(player)
		if player:GetAttribute("Downed") then
			return
		end
		isOpen = not isOpen
		prompt.ActionText = if isOpen then "닫기" else "열기"
		door:PivotTo(house:GetPivot() * hinge * CFrame.Angles(0, if isOpen then math.rad(100) else 0, 0)) -- 맵 에디터로 옮긴 뒤에도 맞게 집의 지금 자리에서 계산
	end)
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 8
end

-- 부서진 집: 벽 높이가 들쭉날쭉하고 지붕이 일부만 남음. 온전한 집(style.IsWhole): 벽과 지붕이 모두 있고 앞에 창문 둘과 문이 있음. 모양은 style(STYLES 중 하나), 안의 구조는 plan. 돌려주는 값: 난로
local function buildHouse(frame: CFrame, parent: Model, glowing: { BasePart }, style: any, plan: Plan): BasePart
	local w, h, d = RUIN.X, RUIN.Y, RUIN.Z
	local wallColor, wallMaterial = style.Color, style.Material
	local isWhole = style.IsWhole == true
	local tallSide = if style.HasTallSide then (if math.random() < 0.5 then -1 else 1) else 0 -- 앞쪽까지 벽이 남아 있는 옆면
	local function add(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material): BasePart
		return makePart(name, size, frame * offset, color, material, parent)
	end
	add("RuinFloor", Vector3.new(w, 0.6, d), CFrame.new(0, 0.1, 0), DARK_WOOD, Enum.Material.WoodPlanks)

	-- 벽: 세로 판을 이어 붙이고, 앞쪽으로 갈수록 많이 무너짐
	-- hasWindow: 높이 3 ~ 7 에 4 x 4 구멍을 내고 떼어 낼 수 있는 창문을 끼움
	local function addWall(size: Vector3, x: number, z: number, height: number, hasWindow: boolean?)
		local wide = size.X > size.Z
		local length = math.max(size.X, size.Z)
		if hasWindow then
			add("RuinWall", Vector3.new(size.X, 3, size.Z), CFrame.new(x, 1.5, z), wallColor, wallMaterial)
			add("RuinWall", Vector3.new(size.X, height - 7, size.Z), CFrame.new(x, (height + 7) / 2, z), wallColor, wallMaterial)
			local post = (length - 4) / 2
			if post > 0 then
				for _, side in { -1, 1 } do
					local along = side * (2 + post / 2)
					add("RuinWall", if wide then Vector3.new(post, 4, size.Z) else Vector3.new(size.X, 4, post), CFrame.new(x + (if wide then along else 0), 5, z + (if wide then 0 else along)), wallColor, wallMaterial)
				end
			end
			PropService.AddHome("Window", frame * CFrame.new(x, 3, z) * CFrame.Angles(0, if wide then 0 else math.pi / 2, 0))
		else
			add("RuinWall", Vector3.new(size.X, height, size.Z), CFrame.new(x, height / 2, z), wallColor, wallMaterial)
		end
		-- 부러진 판자 끝과 벽 위에 얹힌 눈
		for i = 1, 3 do
			local along = (i - 2) * length / 3
			local rise = if height < h - 0.1 then 0.4 + math.random() * 1.3 else 0
			if rise > 0 then
				ShapeKit.Detail(if wide then Vector3.new(length / 4, rise * 2, 0.45) else Vector3.new(0.45, rise * 2, length / 4), frame * CFrame.new(x + (if wide then along else 0), height, z + (if wide then 0 else along)) * CFrame.Angles(if wide then 0 else math.rad(math.random(-9, 9)), 0, if wide then math.rad(math.random(-9, 9)) else 0), ShapeKit.Vary(wallColor, 0.08), wallMaterial, parent)
			end
			-- 벽에 덧댄 세로 띠
			if hasWindow then
				continue -- 창문을 가리지 않게
			end
			ShapeKit.Detail(if wide then Vector3.new(0.3, height, 0.95) else Vector3.new(0.95, height, 0.3), frame * CFrame.new(x + (if wide then along else 0), height / 2, z + (if wide then 0 else along)), DARK_WOOD, WOOD, parent)
		end
		if isWhole then
			return -- 지붕 아래라 벽 위에 눈이 없음
		end
		ShapeKit.Blob(if wide then Vector3.new(length * 0.7, 0.5, 1.1) else Vector3.new(1.1, 0.5, length * 0.7), frame * CFrame.new(x, height + 0.05, z), SNOW, Enum.Material.Snow, parent)
	end
	for i = -1, 1 do
		addWall(Vector3.new(w / 3, 0, 0.7), i * w / 3, d / 2, h, i == plan.Window) -- 뒷벽 (창문 하나)
	end
	for _, side in { -1, 1 } do
		for i = 1, 4 do -- 옆벽: i 가 작을수록 앞쪽
			local height = if isWhole or i >= 3 or side == tallSide then h else (math.random(10, 55) / 10 + (i - 1) * 2) * SCALE
			addWall(Vector3.new(0.7, 0, d / 4), side * w / 2, -d / 2 + (i - 0.5) * d / 4, height, i == 3)
		end
		local gate = if isWhole then DOOR_WIDTH else 6 * SCALE -- 앞벽 가운데의 입구 너비
		local frontWidth = (w - gate) / 2
		addWall(Vector3.new(frontWidth, 0, 0.7), side * (gate + frontWidth) / 2, -d / 2, if isWhole then h else math.random(20, 70) / 10 * SCALE, isWhole)
	end
	if isWhole then -- 문 위의 벽과 문
		add("RuinWall", Vector3.new(DOOR_WIDTH, h - DOOR_HEIGHT, 0.7), CFrame.new(0, (h + DOOR_HEIGHT) / 2, -d / 2), wallColor, wallMaterial)
		buildDoor(parent, CFrame.new(0, 0, -d / 2))
	end

	for _, wall in plan.Walls do -- 방을 나누는 칸막이. 부서진 집에서는 천장까지 닿지 않고 위가 부서짐
		local isWide = wall[2] == wall[4]
		local length = math.abs(wall[3] - wall[1]) + math.abs(wall[4] - wall[2])
		addWall(if isWide then Vector3.new(length, 0, 0.6) else Vector3.new(0.6, 0, length), (wall[1] + wall[3]) / 2, (wall[2] + wall[4]) / 2, if isWhole then h else h * math.random(60, 85) / 100)
	end

	-- 지붕, 덧붙은 것, 바깥으로 떨어진 조각, 쌓인 눈: BASE 크기로 만든 뒤 한꺼번에 키움
	local shell = Instance.new("Folder")
	local pipeTop = buildRoof(frame, shell, style, tallSide) * SCALE
	buildExtra(frame, shell, style.Extra, if plan.Window == 0 then -1 else -plan.Window, isWhole) -- 굴뚝이 뒷벽의 창문을 가리지 않게
	local halfX, halfZ = BASE.X / 2, BASE.Z / 2
	if not isWhole then
		makePart("FallenRoof", Vector3.new(7, 0.6, 6), frame * CFrame.new(halfX + 3.4, 1.6, -3) * CFrame.Angles(0, 0, math.rad(-32)), SNOW, Enum.Material.Snow, shell)
		makePart("FallenBeam", Vector3.new(0.7, 0.7, 8), frame * CFrame.new(-halfX - 3, 0.6, -5) * CFrame.Angles(math.rad(4), math.rad(30), 0), DARK_WOOD, WOOD, shell)
		addDrift(frame * CFrame.new(-4.5, 0.35, -5.4), Vector3.new(7, 1.6, 5), shell)
		addDrift(frame * CFrame.new(5.6, 0.35, -5.8), Vector3.new(5, 1.2, 4), shell)
	end
	addDrift(frame * CFrame.new(-halfX - 0.8, 0, 2), Vector3.new(4, 2.4, BASE.Z * 0.8), shell)
	addDrift(frame * CFrame.new(0, 0, halfZ + 0.8), Vector3.new(BASE.X * 0.9, 2.6, 4), shell)
	scaleUp(frame, shell, parent)
	-- 바닥에 흩어진 널빤지
	for _ = 1, if isWhole then 0 else 7 do
		local plank = CFrame.new(math.random(-60, 60) / 10 * SCALE, 0.5, math.random(-70, 5) / 10 * SCALE) * CFrame.Angles(0, math.random() * math.pi, math.rad(math.random(-5, 5)))
		ShapeKit.Detail(Vector3.new(1.5 + math.random() * 2, 0.14, 0.5), frame * plank, ShapeKit.Vary(DARK_WOOD, 0.1), WOOD, parent)
	end
	local stove = plan.Stove
	if stove[3] ~= 0 then -- 옆벽 쪽은 지붕이 낮아서 연통도 짧게
		pipeTop = math.min(pipeTop, (BASE.Y + 4.5) * SCALE)
	end
	return buildStove(frame * CFrame.new(stove[1], 0.4, stove[2]) * CFrame.Angles(0, math.rad(stove[3]), 0), pipeTop, plan.LogSide, parent, glowing)
end

-- 꺼진 난로를 불피우기로 피우려면 더 넣어야 하는 나무토막. 이미 넣어 둔 것은 뺌
function HouseBuilder.GetMissingWood(index: number): number
	local config = GameConfig.Houses
	return math.max(0, config.StoveIgnite.Wood - math.floor(houses[index].Kept / config.StoveSecondsPerWood))
end

-- 불 메뉴가 보는 속성 IgniteWood: 꺼진 난로에만 있음
local function updateIgniteWood(index: number)
	local house = houses[index]
	house.Stove:SetAttribute("IgniteWood", if (house.Seconds or 0) > 0 then nil else HouseBuilder.GetMissingWood(index))
end

-- 꺼진 난로에 들어 있는 나무토막의 시간 (초)
function HouseBuilder.GetKept(index: number): number
	return houses[index].Kept
end

function HouseBuilder.SetKept(index: number, seconds: number)
	houses[index].Kept = math.max(0, seconds)
	updateIgniteWood(index)
end

-- 난로의 남은 시간 가운데 석탄으로 타는 시간 (초). 석탄부터 탐
function HouseBuilder.GetCoal(index: number): number
	return houses[index].Coal
end

function HouseBuilder.SetCoal(index: number, seconds: number)
	houses[index].Coal = math.max(0, seconds)
	houses[index].Stove:SetAttribute("IsCoal", seconds > 0) -- 불 메뉴의 표시
end

-- 난로에 남은 시간(초)을 알려 주면 불·창문·등불과 안내 글자를 맞춤. 0 이면 꺼짐
function HouseBuilder.SetStove(index: number, seconds: number)
	local house = houses[index]
	seconds = math.ceil(seconds)
	if house.IsRemoved or house.Seconds == seconds then
		return
	end
	local lit = seconds > 0
	local wasLit = house.Seconds ~= nil and house.Seconds > 0
	local isFirst = house.Seconds == nil
	house.Seconds = seconds
	house.Stove:SetAttribute("BurnSeconds", seconds) -- 불 메뉴에 나오는 남은 시간
	house.Prompt.ObjectText = if lit then string.format("난로 (%d초 남음)", seconds) else "꺼진 난로"
	if lit == wasLit and not isFirst then
		return
	end
	updateIgniteWood(index)
	house.Stove:SetAttribute("Lit", lit)
	for _, part in house.Glowing do
		part.Material = if lit then Enum.Material.Neon else Enum.Material.Glass
		part.Color = if lit then WARM_LIGHT else UNLIT
		for _, effect in part:GetChildren() do
			if effect:IsA("PointLight") or effect:IsA("Fire") then
				effect.Enabled = lit
			end
		end
	end
end

-- 집을 목록에 올리고 난로를 연결
local function register(stove: BasePart, glowing: { BasePart }, frame: CFrame, style: number, plan: number, model: Model)
	local index = #houses + 1
	local prompt = addPrompt(stove, "불 다루기", "꺼진 난로", function() end) -- 메뉴는 클라이언트의 FireMenu 가 띄움
	prompt.HoldDuration = 0
	stove:SetAttribute("FireName", "난로")
	stove:SetAttribute("IgniteBonus", GameConfig.Houses.StoveIgnite.Bonus) -- 불 메뉴에 나오는 성공률에 더함
	CollectionService:AddTag(stove, "FireSource")
	houses[index] = {
		Stove = stove,
		Glowing = glowing,
		Prompt = prompt,
		Seconds = nil,
		Center = frame * CFrame.new(0, RUIN.Y / 2, 0),
		Size = RUIN,
		Frame = frame,
		Style = style,
		Plan = plan,
		IsWhole = STYLES[style].IsWhole == true,
		Model = model,
		IsRemoved = false,
		Kept = 0,
		Coal = 0,
	}
	HouseBuilder.SetStove(index, 0) -- 처음에는 꺼진 상태
end

local folder = Instance.new("Folder")
folder.Name = "Houses"

-- 온전한 집의 모양을 돌아가며 고름. 돌려주는 값: Add 에 넣을 style
local wholeCount = 0
function HouseBuilder.PickWholeStyle(): number
	wholeCount += 1
	return RUIN_STYLES + (wholeCount - 1) % (#STYLES - RUIN_STYLES) + 1
end

-- 집 하나를 세움. style 을 생략하면 부서진 집. 창문과 가구 자리는 이 집("H번호")의 것이 됨. plan(안의 구조)을 생략하면 무작위. 돌려주는 값: 집의 번호
function HouseBuilder.Add(frame: CFrame, style: number?, planNumber: number?): number
	local number = planNumber or pickPlan(Random.new())
	local plan = getPlan(number)
	local index = #houses + 1
	local kind = if style and STYLES[style] then style else (index - 1) % RUIN_STYLES + 1
	local model = Instance.new("Model")
	model.Name = "House"
	model:SetAttribute("RoomSize", RUIN) -- 집 안팎을 가려 상호작용을 막는 데 씀 (클라이언트의 Reach)
	CollectionService:AddTag(model, "Room")
	model.WorldPivot = frame
	local glowing, stove = {}, nil
	PropService.WithOwner("H" .. index, function()
		stove = buildHouse(frame, model, glowing, STYLES[kind], plan)
		for _, prop in plan.Props do -- 바닥 판 윗면이 y = 0.4
			PropService.AddHome(prop[1], frame * CFrame.new(prop[2], 0.4, prop[3]) * CFrame.Angles(0, math.rad(prop[4]), 0))
		end
	end)
	register(stove, glowing, frame, kind, number, model)
	model.Parent = folder
	return index
end

-- 맵 에디터: 집을 통째로 옮기거나 없앰 (가구와 창문은 MapEditService 가 함께 옮김). 번호가 밀리지 않게 없앤 집도 목록에는 남겨 둠
function HouseBuilder.Move(index: number, frame: CFrame)
	local house = houses[index]
	house.Model:PivotTo(frame)
	house.Frame, house.Center = frame, frame * CFrame.new(0, RUIN.Y / 2, 0)
end

function HouseBuilder.Remove(index: number)
	houses[index].IsRemoved = true
	houses[index].Model:Destroy()
end

function HouseBuilder.GetAll(): { House }
	return houses
end
HouseBuilder.Footprint = RUIN

-- 모든 마을의 집을 세움. 맵 에디터로 저장한 배치가 있으면 그대로 세움
function HouseBuilder.Build(parent: Instance)
	local random = Random.new(1) -- 다시 저장할 때까지 Play 할 때마다 같은 구조가 나오게 씨앗을 고정
	for _, saved in MapLayout.Houses or {} do
		local isOld = saved[7] == nil -- 구조 번호가 생기기 전에 저장한 집: 새 구조와 그 구조의 가구로 바꿈
		local index = HouseBuilder.Add(CFrame.new(saved[1], saved[2], saved[3]) * CFrame.Angles(0, math.rad(saved[4]), 0), saved[5], saved[7] or pickPlan(random))
		if isOld then
			PropService.SkipSaved("H" .. index)
		else
			PropService.ClearFurniture("H" .. index) -- 가구는 저장된 자리에
		end
	end
	if not MapLayout.Houses then
		-- 마을마다 집을 둥글게 세움. 앞면(입구)은 마을 가운데를, 외딴집은 비행기를 바라봄
		for villageIndex, village in LandscapeBuilder.Villages do
			local center = Vector3.new(village.X, village.Y, village.Z)
			local count = village.Houses
			for i = 1, count do
				local angle = i / count * math.pi * 2 + villageIndex
				local position = center + Vector3.new(math.cos(angle), 0, math.sin(angle)) * village.Ring
				HouseBuilder.Add(CFrame.lookAt(position, if count > 1 then center else Vector3.new(0, village.Y, 0)))
			end
		end
	end
	folder.Parent = parent
end

-- 이 집의 난로. 맵 에디터로 없앤 집이면 nil
function HouseBuilder.GetStove(index: number): BasePart?
	local house = houses[index]
	return if house and not house.IsRemoved then house.Stove else nil
end

-- 난로가 있는 집의 번호. 난로가 아니면 nil
function HouseBuilder.GetStoveIndex(stove: Instance): number?
	for index, house in houses do
		if house.Stove == stove then
			return index
		end
	end
	return nil
end

-- 집의 수
function HouseBuilder.GetCount(): number
	return #houses
end

-- 이 위치가 들어 있는 집의 번호, 안쪽이 바깥보다 따뜻한 정도(도). 집 안이 아니면 nil, 0
function HouseBuilder.GetHouseAt(position: Vector3): (number?, number)
	for index, house in houses do
		local offset = house.Center:PointToObjectSpace(position)
		if not house.IsRemoved and math.abs(offset.X) < house.Size.X / 2 and math.abs(offset.Y) < house.Size.Y / 2 and math.abs(offset.Z) < house.Size.Z / 2 then
			return index, if house.IsWhole then GameConfig.Houses.WholeWarmthBonus else GameConfig.Houses.WarmthBonus
		end
	end
	return nil, 0
end

return HouseBuilder
