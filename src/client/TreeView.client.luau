-- StarterPlayer -> StarterPlayerScripts -> TreeView (LocalScript)
-- 로컬 파일: src/client/TreeView.client.luau
--
-- 나무 꾸미기. 서버의 나무는 기둥 파트 하나뿐이고, 가까운 나무에만 여기서 둥근 줄기·가지·쌓인 눈을 붙임
--   나무가 수백 그루라서 모두 자세히 만들면 느려짐. 멀어지면 다시 떼어 냄
--   줄기와 가지는 기둥에 용접하므로 도끼에 흔들리거나 쓰러질 때 함께 움직임

local world = workspace:WaitForChild("FrostWorld")

local SHOW_DISTANCE, HIDE_DISTANCE = 190, 230
local BUILDS_PER_STEP = 8 -- 한 번에 꾸미는 나무 수 (끊기지 않게 나눠서)
local SNOW = Color3.fromRGB(236, 243, 250)

local trunks: { [BasePart]: Folder | boolean } = {} -- 기둥 → 붙여 둔 장식 (없으면 false)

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

local function build(trunk: BasePart): Folder
	local folder = Instance.new("Folder")
	folder.Name = "TreeDetail"
	-- 자리마다 모양이 정해져 있어서, 멀어졌다 돌아와도 같은 나무로 보임
	local random = Random.new(math.floor(trunk.Position.X * 13 + trunk.Position.Z * 71))
	local height = trunk.Size.Y
	local bark = trunk.Color:Lerp(Color3.fromRGB(104, 88, 74), random:NextNumber(0, 0.6))

	-- offset: 기둥 가운데에서의 위치와 방향
	local function attach(part: Part, offset: CFrame)
		part.CFrame = trunk.CFrame * offset
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1, weld.C0 = trunk, part, offset
		weld.Parent = part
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
	-- 밑동에 쌓인 눈 (쓰러질 때 따라가지 않게 땅에 고정)
	local mound = makePart(Vector3.new(random:NextNumber(3.6, 5), 1.5, random:NextNumber(3.6, 5)), SNOW, Enum.Material.Snow, folder)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = mound
	mound.Anchored = true
	mound.CFrame = CFrame.new((trunk.CFrame * CFrame.new(0, bottom + 1.5, 0)).Position)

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
end

local function add(child: Instance)
	if child.Name == "DeadTree" and child:IsA("BasePart") then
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
			if not folder and distance < SHOW_DISTANCE and built < BUILDS_PER_STEP then
				trunks[trunk] = build(trunk)
				built += 1
			elseif folder and distance > HIDE_DISTANCE then
				clear(trunk)
				trunks[trunk] = false
			end
		end
	end
	task.wait(if built > 0 then 0.05 else 0.4)
end
