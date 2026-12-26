-- ReplicatedStorage -> GearMeshes (ModuleScript)
-- 로컬 파일: src/replicated/GearMeshes.luau
--
-- Blender 로 만든 옷과 장비의 모델(assets/FrostGear.glb)을 꺼내 씀. 서버(GearBuilder)와 클라이언트(ClothingView)가 함께 사용
--   Studio 의 3D Importer 로 FrostGear.glb 를 가져오면 Workspace 에 FrostGear 모델이 생김. 그대로 두면
--   게임이 시작될 때 서버가 ReplicatedStorage 의 ClothingModels 폴더로 옮김 (직접 옮겨 두어도 됨)
--   아직 가져오지 않았으면 IsReady 가 false 이고, 코드로 만든 네모 모양을 대신 씀
--   모델의 크기와 자리는 GearMeshData 에 있어서, 가져올 때의 크기나 방향이 달라도 맞춰 씀

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GearMeshData = require(script.Parent:WaitForChild("GearMeshData"))

local GearMeshes = {}

local VERSION = "Mark_V9" -- 모델 파일의 판. tools/make_gear_models.py 의 MARK 와 같아야 함. 옛 파일로 가져온 모델은 쓰지 않음

local library: { [string]: MeshPart }? = nil
local axes = CFrame.new() -- 모델을 만든 좌표(앞 -Z)를 가져온 모델의 좌표로 바꾸는 회전

-- 가져온 모델에서 이름이 같은 MeshPart 를 모두 찾음. 하나라도 없으면(내려받는 중) nil
local function load(): { [string]: MeshPart }?
	local folder = ReplicatedStorage:FindFirstChild("ClothingModels")
	local model: Instance? = nil
	for _, object in if folder then folder:GetChildren() else {} do
		if object:FindFirstChild(VERSION, true) then
			model = object
			break
		end
	end
	if not model then
		return nil
	end
	local found: { [string]: MeshPart } = {}
	for _, object in model:GetDescendants() do
		local name = object.Name
		if (GearMeshData[name] or name == VERSION or string.match(name, "^Mark_%u$")) and not found[name] then
			local mesh = if object:IsA("MeshPart") then object else object:FindFirstChildWhichIsA("MeshPart", true)
			if mesh then
				found[name] = mesh :: MeshPart
			end
		end
	end
	for name in GearMeshData do
		if not found[name] then
			return nil
		end
	end
	-- 표식의 자리로 가져온 모델이 어느 쪽으로 돌아가 있는지 알아냄
	local o, x, y = found[VERSION], found.Mark_X, found.Mark_Y
	if o and x and y and (x.Position - o.Position).Magnitude > 0.001 and (y.Position - o.Position).Magnitude > 0.001 then
		axes = CFrame.fromMatrix(Vector3.zero, (x.Position - o.Position).Unit, (y.Position - o.Position).Unit)
	end
	return found
end

function GearMeshes.IsReady(): boolean
	if not library then
		library = load()
	end
	return library ~= nil
end

-- 서버에서만: Workspace 에 가져온 모델을 ClothingModels 폴더로 옮김. 물리가 움직이기 전에(로비에서 기다리기 전에) 불러야 함
function GearMeshes.Collect()
	local folder = ReplicatedStorage:FindFirstChild("ClothingModels")
	for _, object in workspace:GetChildren() do
		if folder and object:FindFirstChild(VERSION, true) then
			object.Parent = folder
		elseif object:IsA("Model") and object:FindFirstChild("Mark_X", true) then
			object:Destroy() -- 예전에 가져온 옛 모델이 눈밭에 보이지 않게 (Play 하는 동안에만)
		end
	end
	if not (folder and folder:FindFirstChild(VERSION, true)) then
		warn("[GearMeshes] 최신 FrostGear 모델이 없어 네모 모양을 씁니다. assets/FrostGear.glb 를 가져오세요.")
	elseif not GearMeshes.IsReady() then
		warn("[GearMeshes] 가져온 FrostGear 에 빠진 모델이 있어 네모 모양을 씁니다. FrostGear.glb 를 다시 가져오세요.")
	end
end

-- 이름이 prefix 로 시작하는 모델의 이름들. 예: "Axe" → { "Axe_Brass", "Axe_Edge", ... }
function GearMeshes.GetNames(prefix: string): { string }
	local names = {}
	for name in GearMeshData do
		if string.sub(name, 1, #prefix + 1) == prefix .. "_" then
			table.insert(names, name)
		end
	end
	table.sort(names)
	return names
end

local function abs(v: Vector3): Vector3
	return Vector3.new(math.abs(v.X), math.abs(v.Y), math.abs(v.Z))
end

-- 모델 하나를 복제함. scale: 축마다의 크기 배율. 돌려주는 CFrame 은 기준점(몸 부위의 가운데나 손)에서의 자리
function GearMeshes.Make(name: string, scale: Vector3, color: Color3, material: Enum.Material): (MeshPart, CFrame)
	local source = (library :: any)[name] :: MeshPart
	local data = GearMeshData[name]
	local turn = source.CFrame.Rotation:Inverse() * axes
	local part = source:Clone()
	part:ClearAllChildren()
	part.TextureID = ""
	part.Size = abs(turn * (data[1] * scale))
	part.Color = color
	part.Material = material
	part.Transparency = 0
	-- 무게도 부딪힘도 없어서 움직임과 판정이 달라지지 않음
	part.Anchored = false
	part.Massless = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	return part, CFrame.new(data[2] * scale) * turn:Inverse()
end

return GearMeshes
