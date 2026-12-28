-- StarterPlayer -> StarterPlayerScripts -> FootprintView (LocalScript)
-- 로컬 파일: src/client/FootprintView.client.luau
--
-- 플레이어의 발자국. 가까운 사람들이 걸어간 눈밭과 모래·흙 위에 왼발과 오른발을 번갈아 남김
--   지형의 한 칸(4 스터드)이 발보다 커서 땅을 진짜로 파지는 못함. 대신 발 모양으로 파낸 눈 둔덕(Rim)과 어두운 바닥(Floor)을 놓아 움푹 파인 것처럼 보이게 함
--   모양은 시작할 때 GeometryService 로 한 번만 만들고 복제해서 씀. 만들지 못하면 납작한 발자국만 나옴
--   내 화면에만 그리므로 서버는 하는 일이 없음. 시간이 지나면 서서히 메워지고, 너무 많으면 오래된 것부터 치움
--   동물의 발자국은 서버(AnimalService)가 따로 남김. 플레이어의 발자국은 추적 스킬과 상관없음

local GeometryService = game:GetService("GeometryService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local LowSpec = require(script.Parent:WaitForChild("LowSpec"))

local STEP = 2.6 -- 발자국 사이의 거리 (스터드)
local SIDE = 0.45 -- 몸 가운데에서 왼발·오른발까지
local KEEP_SECONDS = 60 -- 남아 있는 시간
local FADE_SECONDS = 12 -- 그중 마지막에 서서히 메워지는(땅속으로 가라앉는) 시간
local SINK = 0.3 -- 메워질 때 가라앉는 깊이 (스터드). 둔덕의 높이보다 커야 다 사라짐
local TOE_OUT = math.rad(7) -- 발끝이 바깥으로 벌어진 각도
local SHOW_DISTANCE = 160 -- 이보다 멀리 있는 사람의 발자국은 그리지 않음
local JUMP_DISTANCE = 20 -- 한 번에 이보다 멀리 갔으면 순간 이동으로 보고 잇지 않음
local SHADE = 0.68 -- 파인 바닥의 밝기 (둘레의 땅이 1)
local SOFT = { -- 발자국이 남는 땅. 얼음, 바위, 풀밭, 건물 바닥에는 남지 않음. 색은 지형의 색을 그대로 씀
	[Enum.Material.Snow] = true, [Enum.Material.Sand] = true, [Enum.Material.Ground] = true, [Enum.Material.Mud] = true,
}
-- 발바닥: 앞꿈치와 뒤꿈치의 동그라미와 그 사이를 잇는 네모 (앞은 -Z, 단위는 스터드)
local TOE = { Z = -0.28, Radius = 0.27, RimRadius = 0.44 } -- RimRadius: 밀려 올라온 둔덕의 바깥까지
local HEEL = { Z = 0.33, Radius = 0.21, RimRadius = 0.37 }
local ARCH_WIDTH = 0.36
local RIM_HEIGHT = 0.17 -- 둔덕을 이루는 둥근 면의 꼭대기 높이. 가운데를 파내므로 실제로 보이는 높이는 0.1 쯤

type Print = { Rim: BasePart?, Floor: BasePart, Frame: CFrame, At: number }
local prints: { Print } = {} -- 오래된 것부터
local walkers: { [Player]: { Position: Vector3, IsLeft: boolean } } = {} -- 사람마다 마지막으로 발을 디딘 곳

local folder = Instance.new("Folder")
folder.Name = "Footprints"
folder.Parent = workspace

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true

local function makePart(shape: Enum.PartType, size: Vector3, frame: CFrame): Part
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.CFrame = frame
	return part
end

-- 발바닥 모양의 조각 세 개. bottom 부터 top 까지의 높이로 만듦
local function makeSole(bottom: number, top: number): { Part }
	local height, middle = top - bottom, (top + bottom) / 2
	local parts = { makePart(Enum.PartType.Block, Vector3.new(ARCH_WIDTH, height, HEEL.Z - TOE.Z), CFrame.new(0, middle, (HEEL.Z + TOE.Z) / 2)) }
	for _, round in { TOE, HEEL } do -- 원기둥은 X 축으로 누워 있으므로 세움
		table.insert(parts, makePart(Enum.PartType.Cylinder, Vector3.new(height, round.Radius * 2, round.Radius * 2), CFrame.new(0, middle, round.Z) * CFrame.Angles(0, 0, math.pi / 2)))
	end
	return parts
end

local function finish(part: BasePart, name: string)
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
end

-- 복제해서 쓸 모양. 땅의 표면을 y = 0 으로 보고 원점에서 만들었으므로, 만들어진 파트의 CFrame 이 곧 발자국 가운데에서의 자리
local rimTemplate: BasePart? = nil
local floorTemplate: BasePart? = nil
local function buildTemplates()
	local options = { CollisionFidelity = Enum.CollisionFidelity.Box, SplitApart = false }
	-- 바닥: 땅 바로 위의 얇은 발바닥
	local sole = makeSole(-0.06, 0.02)
	local floor = GeometryService:UnionAsync(sole[1], { sole[2], sole[3] }, options)[1]
	-- 둔덕: 대부분 땅속에 묻힌 공 두 개. 땅 위로는 완만하게 볼록한 윗부분만 나옴. 거기서 발바닥을 파냄
	local balls = {}
	for _, round in { TOE, HEEL } do
		local radius = (round.RimRadius ^ 2 + RIM_HEIGHT ^ 2) / (2 * RIM_HEIGHT)
		table.insert(balls, makePart(Enum.PartType.Ball, Vector3.one * radius * 2, CFrame.new(0, RIM_HEIGHT - radius, round.Z)))
	end
	local mound = GeometryService:UnionAsync(balls[1], { balls[2] }, options)[1]
	local rim = GeometryService:SubtractAsync(mound, makeSole(-0.06, 0.5), options)[1]
	for name, part in { Floor = floor, Rim = rim } do
		finish(part, name)
		part.UsePartColor = true
	end
	floorTemplate, rimTemplate = floor, rim
end

local function clearPrint(mark: Print)
	mark.Floor:Destroy()
	if mark.Rim then
		mark.Rim:Destroy()
	end
end

-- 발자국을 제자리에서 sink 만큼 땅속으로 내림
local function placePrint(mark: Print, sink: number)
	local frame = mark.Frame * CFrame.new(0, -sink, 0)
	mark.Floor.CFrame = frame * (floorTemplate :: BasePart).CFrame
	if mark.Rim then
		mark.Rim.CFrame = frame * (rimTemplate :: BasePart).CFrame
	end
end

-- from(몸 높이) 아래의 땅에 발자국 하나. 발이 땅에 닿아 있지 않으면(뛰는 중 등) 남기지 않음
local function addPrint(from: Vector3, direction: Vector3, reach: number, isLeft: boolean)
	local hit = workspace:Raycast(from, Vector3.new(0, -reach, 0), params)
	if not hit or hit.Instance ~= workspace.Terrain or not SOFT[hit.Material] then
		return
	end
	local mark: Print
	if #prints >= math.max(1, math.floor(LowSpec.Get("Footprints"))) then
		mark = table.remove(prints, 1) :: Print -- 가득 찼으면 가장 오래된 것을 옮겨 씀
	else
		mark = { Floor = (floorTemplate :: BasePart):Clone(), Rim = if rimTemplate then rimTemplate:Clone() else nil, Frame = CFrame.identity, At = 0 }
	end
	local spot = hit.Position + hit.Normal * 0.03
	local turn = (if isLeft then TOE_OUT else -TOE_OUT) + (math.random() - 0.5) * 0.12 -- 걸음마다 조금씩 다르게
	mark.Frame = CFrame.lookAt(spot, spot + direction, hit.Normal) * CFrame.Angles(0, turn, 0) -- 비탈에서는 땅을 따라 기울어짐
	mark.At = os.clock()
	placePrint(mark, 0)
	local color = workspace.Terrain:GetMaterialColor(hit.Material)
	mark.Floor.Material = hit.Material
	mark.Floor.Color = Color3.new(color.R * SHADE, color.G * SHADE, color.B * SHADE)
	mark.Floor.Parent = folder
	if mark.Rim then
		mark.Rim.Material = hit.Material
		mark.Rim.Color = color
		mark.Rim.Parent = folder
	end
	table.insert(prints, mark)
end

local function follow(player: Player, eye: Vector3)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or (root.Position - eye).Magnitude > SHOW_DISTANCE then
		walkers[player] = nil
		return
	end
	local walker = walkers[player]
	local offset = if walker then (root.Position - walker.Position) * Vector3.new(1, 0, 1) else Vector3.zero
	if not walker or offset.Magnitude > JUMP_DISTANCE then
		walkers[player] = { Position = root.Position, IsLeft = false }
		return
	elseif offset.Magnitude < STEP then
		return
	end
	-- 몸 가운데에서 발밑까지에 조금 더한 만큼만 아래를 찾음 (R6 는 HipHeight 가 0 이라 다리 길이를 더함)
	local reach = root.Size.Y / 2 + humanoid.HipHeight + (if humanoid.RigType == Enum.HumanoidRigType.R6 then 2 else 0) + 0.8
	local direction = offset.Unit
	local side = direction:Cross(Vector3.yAxis)
	local start, rise = walker.Position, root.Position.Y - walker.Position.Y
	local count = math.floor(offset.Magnitude / STEP)
	for index = 1, count do
		local passed = index * STEP
		walker.IsLeft = not walker.IsLeft
		walker.Position = start + direction * passed + Vector3.new(0, rise * passed / offset.Magnitude, 0)
		addPrint(walker.Position + side * (if walker.IsLeft then -SIDE else SIDE), direction, reach, walker.IsLeft)
	end
end

local elapsed = 0
RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	if elapsed < 0.1 or not floorTemplate then
		return
	end
	elapsed = 0
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local characters: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(characters, player.Character)
		end
	end
	params.FilterDescendantsInstances = characters
	for _, player in Players:GetPlayers() do
		follow(player, camera.CFrame.Position)
	end

	-- 오래된 것은 땅속으로 가라앉으며 서서히 메워짐. 앞쪽이 가장 오래된 것이라 아직 새것이 나오면 멈춤
	local now = os.clock()
	while prints[1] and now - prints[1].At >= KEEP_SECONDS do
		clearPrint(table.remove(prints, 1) :: Print)
	end
	for _, mark in prints do
		local left = KEEP_SECONDS - (now - mark.At)
		if left > FADE_SECONDS then
			break
		end
		placePrint(mark, SINK * (1 - left / FADE_SECONDS))
	end
end)

-- 저사양 모드를 켜거나 오브젝트 수를 줄이면 넘치는 만큼 바로 치움
LowSpec.OnChange(function()
	while #prints > math.max(1, math.floor(LowSpec.Get("Footprints"))) do
		clearPrint(table.remove(prints, 1) :: Print)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	walkers[player] = nil
end)

local isBuilt, problem = pcall(buildTemplates)
if not isBuilt then
	warn("[FootprintView] 파인 발자국을 만들지 못해서 납작한 발자국을 씀: " .. tostring(problem))
	local flat = makePart(Enum.PartType.Block, Vector3.new(0.45, 0.08, 1.05), CFrame.new(0, -0.02, 0))
	finish(flat, "Floor")
	floorTemplate = flat
end
