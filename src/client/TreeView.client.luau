-- StarterPlayer -> StarterPlayerScripts -> TreeView (LocalScript)
-- 로컬 파일: src/client/TreeView.client.luau
--
-- 나무 꾸미기. 서버의 나무는 기둥 파트 하나뿐이고, 가까운 나무에만 여기서 둥근 줄기·가지·쌓인 눈을 붙임
--   나무가 수백 그루라서 모두 자세히 만들면 느려짐. 멀어지면 다시 떼어 냄
--   종류는 기둥 파트의 이름으로 앎: DeadTree(말라 죽은 나무), Conifer(눈 덮인 침엽수)
--   침엽수는 멀리서도 앙상한 기둥으로 보이지 않게, 먼 나무에는 삼각형 몇 개로 된 간단한 모양을 붙임
--   침엽수의 잎과 꼭대기는 모두 쐐기로 된 얇은 삼각형(addTriangle)이고, 두 모양이 같은 층 표(CROWN)를 씀
--   줄기와 가지는 기둥에 용접하므로 도끼에 흔들리거나 쓰러질 때 함께 움직임

local world = workspace:WaitForChild("FrostWorld")

local SHOW_DISTANCE, HIDE_DISTANCE = 190, 230
local BUILDS_PER_STEP = 8 -- 한 번에 꾸미는 나무 수 (끊기지 않게 나눠서)
local CONIFER_COST, FAR_COST = 2, 0.2 -- 침엽수는 파트가 많아서 나무 두 그루로, 먼 침엽수의 간단한 모양은 0.2그루로 셈
local SNOW = Color3.fromRGB(236, 243, 250)

local NEEDLES = Color3.fromRGB(44, 82, 62) -- 침엽수의 잎

local trunks: { [BasePart]: Folder | boolean } = {} -- 기둥 → 붙여 둔 장식 (없으면 false)
local detailed: { [BasePart]: boolean } = {} -- 가까워서 자세한 모양을 붙인 기둥

local function makePart(size: Vector3, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Size = size
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- 기둥에 용접함. offset: 기둥 가운데에서의 위치와 방향
local function weldTo(trunk: BasePart, part: BasePart, offset: CFrame)
	part.CFrame = trunk.CFrame * offset
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1, weld.C0 = trunk, part, offset
	weld.Parent = part
end

-- 얇은 직각삼각형 (쐐기 하나). corner: 직각인 꼭짓점, a, b: 나머지 꼭짓점. 모두 기둥 가운데에서 잰 위치
local function addTriangle(trunk: BasePart, corner: Vector3, a: Vector3, b: Vector3, thick: number, color: Color3, material: Enum.Material, parent: Instance)
	local up, back = a - corner, corner - b
	if up.Magnitude < 0.05 or back.Magnitude < 0.05 then
		return -- 너무 가늘어서 보이지 않음
	end
	local part = Instance.new("WedgePart")
	part.Size = Vector3.new(thick, up.Magnitude, back.Magnitude)
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.Parent = parent
	weldTo(trunk, part, CFrame.fromMatrix((a + b) / 2, up.Unit:Cross(back.Unit), up.Unit, back.Unit))
end

-- 밑동에 쌓인 눈 (쓰러질 때 따라가지 않게 땅에 고정)
local function addMound(trunk: BasePart, random: Random, parent: Instance)
	local mound = makePart(Vector3.new(random:NextNumber(3.6, 5), 1.5, random:NextNumber(3.6, 5)), SNOW, Enum.Material.Snow, parent)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = mound
	mound.Anchored = true
	mound.CFrame = CFrame.new((trunk.CFrame * CFrame.new(0, 1.5 - trunk.Size.Y / 2, 0)).Position)
end

-- 자리마다 모양이 정해져 있어서, 멀어졌다 돌아와도 같은 나무로 보임
local function getRandom(trunk: BasePart): Random
	return Random.new(math.floor(trunk.Position.X * 13 + trunk.Position.Z * 71))
end

-- 침엽수의 줄기: 잎 아래로 보이는 만큼만. 꼭대기까지 솟은 네모난 기둥은 내 화면에서만 숨김
local function addStem(trunk: BasePart, parent: Instance)
	local length = 7
	local stem = makePart(Vector3.new(length, 1.5, 1.5), trunk.Color, Enum.Material.Wood, parent)
	stem.Shape = Enum.PartType.Cylinder
	weldTo(trunk, stem, CFrame.new(0, (length - trunk.Size.Y) / 2, 0) * CFrame.Angles(0, 0, math.pi / 2))
	trunk.Transparency = 1
end

-- 침엽수의 잎이 시작하는 높이와 끝나는 높이(기둥 가운데 기준), 맨 아래 가지가 뻗는 거리
local function getCrown(trunk: BasePart): (number, number, number)
	local height = trunk.Size.Y
	return 5.5 - height / 2, height / 2 + 0.5, height * 0.35 -- 0.35 를 키우면 전체가 더 넓고 완만한 삼각형이 됨
end

-- 침엽수의 잎 세 층. 가까운 모양과 먼 모양이 함께 써서 윤곽이 같음
--   Bottom: 아래 높이, Height: 높이 (둘 다 잎 전체 높이의 비율), Width: 뻗는 거리의 비율, Boughs: 가지 수 (가지 하나가 파트 6개)
local CROWN = {
	{ Bottom = -0.08, Height = 0.6, Width = 1, Boughs = 6 },
	{ Bottom = 0.24, Height = 0.52, Width = 0.72, Boughs = 5 },
	{ Bottom = 0.52, Height = 0.54, Width = 0.45, Boughs = 4 },
}

-- 눈 덮인 침엽수: 층마다 별 모양의 고깔을 씌움. 초록 잎은 가지마다 끝이 뾰족하게 늘어지고, 그 위를 조금 짧은 눈이 덮음
local function buildConifer(trunk: BasePart): Folder
	local folder = Instance.new("Folder")
	folder.Name = "TreeDetail"
	local random = getRandom(trunk)
	local bottom, top, reach = getCrown(trunk)

	local function at(away: number, y: number, angle: number): Vector3
		return Vector3.new(math.cos(angle) * away, y, math.sin(angle) * away)
	end
	local turn = random:NextNumber(0, math.pi * 2)
	for _, layer in CROWN do
		local peakY = bottom + (top - bottom) * (layer.Bottom + layer.Height)
		local drop, away = (top - bottom) * layer.Height, reach * layer.Width
		local peak, snowPeak = Vector3.new(0, peakY, 0), Vector3.new(0, peakY + 0.5, 0)
		local half = math.pi / layer.Boughs -- 가지와 옆 골 사이의 각도
		local steep = math.atan2(drop, away) + 0.1 -- 눈의 골은 가지보다 조금 가파름
		turn += 0.6
		for i = 1, layer.Boughs do
			local angle, stretch = turn + i * half * 2, random:NextNumber(0.96, 1.06)
			local tip = at(away * stretch, peakY - drop * stretch, angle)
			local snowTip = snowPeak + (at(away, peakY - drop, angle) - peak) * 0.84
			local green = NEEDLES:Lerp(Color3.fromRGB(74, 112, 84), random:NextNumber())
			for _, side in { -1, 1 } do
				-- 잎: 꼭대기 - 가지 끝 - 골의 삼각형을 골에서 내린 수선으로 나눠 직각삼각형 두 개로
				local valley = at(away * 0.66, peakY - drop * 0.76, angle + side * half)
				local ridge = tip - peak
				local foot = peak + ridge * ((valley - peak):Dot(ridge) / ridge:Dot(ridge))
				addTriangle(trunk, foot, valley, peak, 0.12, green, Enum.Material.Grass, folder)
				addTriangle(trunk, foot, valley, tip, 0.12, green, Enum.Material.Grass, folder)
				-- 눈: 골에서 직각이 되게 잡아서 쐐기 하나로
				local slope = at(math.cos(steep), -math.sin(steep), angle + side * half)
				local snowValley = snowPeak + slope * (snowTip - snowPeak):Dot(slope)
				addTriangle(trunk, snowValley, snowPeak, snowTip, 0.12, SNOW, Enum.Material.Snow, folder)
			end
		end
	end
	addStem(trunk, folder)
	addMound(trunk, random, folder)
	folder.Parent = trunk
	return folder
end

-- 먼 침엽수: 같은 세 층을 층마다 엇갈린 삼각형 두 장으로
local function buildFarConifer(trunk: BasePart): Folder
	local folder = Instance.new("Folder")
	folder.Name = "TreeDetail"
	local bottom, top, reach = getCrown(trunk)
	local color = NEEDLES:Lerp(SNOW, 0.75) -- 눈과 잎이 섞여 보이는 색
	for _, layer in CROWN do
		local low = Vector3.new(0, bottom + (top - bottom) * layer.Bottom, 0)
		local peak = low + Vector3.new(0, (top - bottom) * layer.Height, 0)
		local away = reach * layer.Width
		for _, side in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
			addTriangle(trunk, low, low + side * away, peak, 0.2, color, Enum.Material.Snow, folder)
		end
	end
	addStem(trunk, folder)
	folder.Parent = trunk
	return folder
end

local function build(trunk: BasePart): Folder
	local folder = Instance.new("Folder")
	folder.Name = "TreeDetail"
	local random = getRandom(trunk)
	local height = trunk.Size.Y
	local bark = trunk.Color:Lerp(Color3.fromRGB(104, 88, 74), random:NextNumber(0, 0.6))

	-- offset: 기둥 가운데에서의 위치와 방향
	local function attach(part: Part, offset: CFrame)
		weldTo(trunk, part, offset)
	end
	-- 둥근 막대: offset 의 오른쪽(X)이 길이 방향
	local function rod(diameter: number, length: number, offset: CFrame)
		local part = makePart(Vector3.new(length, diameter, diameter), bark, Enum.Material.Wood, folder)
		part.Shape = Enum.PartType.Cylinder
		attach(part, offset)
	end

	-- 위로 갈수록 가늘어지는 줄기
	local bottom = -height / 2
	for _, piece in { { 0, 0.42, 1.55 }, { 0.4, 0.34, 1.15 }, { 0.72, 0.32, 0.7 } } do
		local length = height * piece[2]
		rod(piece[3], length, CFrame.new(0, bottom + height * piece[1] + length / 2, 0) * CFrame.Angles(0, 0, math.pi / 2))
	end
	-- 가지: 아래쪽일수록 길고 굵음. 위에는 눈이 쌓임
	local count = random:NextInteger(6, 9)
	local turn = random:NextNumber(0, math.pi * 2)
	for i = 1, count do
		local rise = (i - 1) / (count - 1)
		turn += math.rad(137.5)
		local length = (1 - rise * 0.55) * random:NextNumber(3.6, 5.8)
		local thick = 0.5 - rise * 0.25
		local base = CFrame.new(0, height * (-0.12 + rise * 0.58), 0) * CFrame.Angles(0, turn, 0) * CFrame.Angles(0, 0, math.rad(random:NextNumber(18, 48)))
		rod(thick, length, base * CFrame.new(length / 2, 0, 0))
		local side = if i % 2 == 0 then 1 else -1
		rod(thick * 0.6, length * 0.55, base * CFrame.new(length * 0.55, 0, 0) * CFrame.Angles(0, side * 0.75, 0.25) * CFrame.new(length * 0.27, 0, 0))
		attach(makePart(Vector3.new(length * 0.6, 0.12, thick * 0.9), SNOW, Enum.Material.Snow, folder), base * CFrame.new(length * 0.45, thick / 2, 0))
	end
	addMound(trunk, random, folder)

	trunk.Transparency = 1 -- 네모난 기둥은 내 화면에서만 숨김
	folder.Parent = trunk
	return folder
end

local function clear(trunk: BasePart)
	local folder = trunks[trunk]
	if typeof(folder) == "Instance" then
		folder:Destroy()
		trunk.Transparency = 0
	end
	detailed[trunk] = nil
end

local function add(child: Instance)
	if (child.Name == "DeadTree" or child.Name == "Conifer") and child:IsA("BasePart") then
		trunks[child] = false
	end
end
world.ChildAdded:Connect(add)
world.ChildRemoved:Connect(function(child)
	if trunks[child] ~= nil then
		clear(child) -- 베였거나 멀어져서 내려받기가 풀림
		trunks[child] = nil
	end
end)
for _, child in world:GetChildren() do
	add(child)
end

while true do
	local camera = workspace.CurrentCamera
	local built = 0
	if camera then
		local eye = camera.CFrame.Position
		for trunk, folder in trunks do
			local distance = (trunk.Position - eye).Magnitude
			local isConifer = trunk.Name == "Conifer"
			if not detailed[trunk] and distance < SHOW_DISTANCE then
				if built < BUILDS_PER_STEP then
					clear(trunk) -- 먼 침엽수의 간단한 모양
					trunks[trunk] = if isConifer then buildConifer(trunk) else build(trunk)
					detailed[trunk] = true
					built += if isConifer then CONIFER_COST else 1
				end
			elseif detailed[trunk] and distance > HIDE_DISTANCE then
				clear(trunk)
				trunks[trunk] = if isConifer then buildFarConifer(trunk) else false
			elseif isConifer and not folder and built < BUILDS_PER_STEP then
				trunks[trunk] = buildFarConifer(trunk)
				built += FAR_COST
			end
		end
	end
	task.wait(if built > 0 then 0.05 else 0.4)
end
