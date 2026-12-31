-- ReplicatedStorage -> GearMeshes (ModuleScript)
-- 로컬 파일: src/replicated/GearMeshes.luau
--
-- Blender 로 만든 옷과 장비의 모델(assets/FrostGear.glb)을 꺼내 씀. 서버(GearBuilder)와 클라이언트(ClothingView)가 함께 사용
--   Studio 의 3D Importer 로 FrostGear.glb 를 가져오면 Workspace 에 FrostGear 모델이 생김. 그대로 두면
--   게임이 시작될 때 서버가 ReplicatedStorage 의 ClothingModels 폴더로 옮김 (직접 옮겨 두어도 됨)
--   아직 가져오지 않았으면 IsReady 가 false 이고, 코드로 만든 네모 모양을 대신 씀
--   나중에 더한 아이템(곡괭이, 화강암 등)은 따로 만든 assets/FrostItems.glb 에 있고, 같은 방법으로 가져옴
--   유료 꾸미기 옷은 assets/FrostStyle.glb 에 있고 텍스처를 씀 (MakeStyle). 가져오지 않았으면 입히지 않음
--   모델의 크기와 자리는 GearMeshData 와 ItemMeshData 에 있어서, 가져올 때의 크기나 방향이 달라도 맞춰 씀

local ReplicatedStorage = game:GetService("ReplicatedStorage")


local StyleCatalog = require(script.Parent:WaitForChild("StyleCatalog")) :: any
local StyleMeshData = require(script.Parent:WaitForChild("StyleMeshData")) :: any

local GearMeshes = {}

-- 가져오는 파일마다의 묶음. Version: 모델 파일의 판. 만드는 도구의 MARK 와 같아야 함 (옛 파일로 가져온 모델은 쓰지 않음)
-- Mark: 방향을 알아내는 표식의 이름 앞부분, Library: 찾은 모델 (아직 없으면 nil)
-- Axes: 모델을 만든 좌표(앞 -Z)를 가져온 모델의 좌표로 바꾸는 회전
type Pack = { File: string, Version: string, Mark: string, Data: { [string]: { Vector3 } }, Sheets: { string }?, Library: { [string]: MeshPart }?, Axes: CFrame }
local PACKS: { [string]: Pack } = {
	Gear = { File = "FrostGear", Version = "Mark_V15", Mark = "Mark_", Data = require(script.Parent:WaitForChild("GearMeshData")) :: any, Library = nil, Axes = CFrame.new() }, -- tools/make_gear_models.py
	Item = { File = "FrostItems", Version = "ItemMark_V17", Mark = "ItemMark_", Data = require(script.Parent:WaitForChild("ItemMeshData")) :: any, Library = nil, Axes = CFrame.new() }, -- tools/make_item_models.py
	Style = { File = "FrostStyle", Version = "StyleMark_V22", Mark = "StyleMark_", Data = StyleMeshData.Meshes, Sheets = StyleMeshData.Sheets, Library = nil, Axes = CFrame.new() }, -- tools/make_style_models.py. Sheets: 텍스처를 들고 있는 네모
}

-- 가져온 모델에서 이름이 같은 MeshPart 를 모두 찾음. 하나라도 없으면(내려받는 중) nil
local function load(pack: Pack): { [string]: MeshPart }?
	local folder = ReplicatedStorage:FindFirstChild("ClothingModels")
	local model: Instance? = nil
	for _, object in if folder then folder:GetChildren() else {} do
		if object:FindFirstChild(pack.Version, true) then
			model = object
			break
		end
	end
	if not model then
		return nil
	end
	local needed: { [string]: boolean } = {}
	for name in pack.Data do
		needed[name] = true
	end
	for _, name in pack.Sheets or {} do
		needed[name] = true
	end
	local found: { [string]: MeshPart } = {}
	for _, object in model:GetDescendants() do
		local name = object.Name
		if (needed[name] or name == pack.Version or string.match(name, "^" .. pack.Mark .. "%u$")) and not found[name] then
			local mesh = if object:IsA("MeshPart") then object else object:FindFirstChildWhichIsA("MeshPart", true)
			if mesh then
				found[name] = mesh :: MeshPart
			end
		end
	end
	for name in needed do
		if not found[name] then
			return nil
		end
	end
	-- 표식의 자리로 가져온 모델이 어느 쪽으로 돌아가 있는지 알아냄
	local o, x, y = found[pack.Version], found[pack.Mark .. "X"], found[pack.Mark .. "Y"]
	if o and x and y and (x.Position - o.Position).Magnitude > 0.001 and (y.Position - o.Position).Magnitude > 0.001 then
		pack.Axes = CFrame.fromMatrix(Vector3.zero, (x.Position - o.Position).Unit, (y.Position - o.Position).Unit)
	end
	return found
end

-- packName: "Gear"(옷과 옛 장비. 생략하면 이것), "Item"(나중에 더한 아이템), "Style"(유료 꾸미기 옷)
function GearMeshes.IsReady(packName: string?): boolean
	local pack = PACKS[packName or "Gear"]
	if not pack.Library then
		pack.Library = load(pack)
	end
	return pack.Library ~= nil
end

-- 이 모델이 든 묶음
local function getPack(name: string): (string, Pack)
	local id = if PACKS.Item.Data[name] then "Item" elseif PACKS.Style.Data[name] then "Style" else "Gear"
	return id, PACKS[id]
end

-- 윗몸과 골반의 모델은 남자용이 따로 있음 ("Puffer_UpperTorso_Main" → "Puffer_UpperTorsoM_Main"). 없으면 그대로
function GearMeshes.ForGender(name: string, gender: string): string
	if gender == "M" then
		local other = string.gsub(name, "Torso_", "TorsoM_")
		local _, pack = getPack(other)
		if other ~= name and pack.Data[other] then
			return other
		end
	end
	return name
end

-- 이름이 prefix 로 시작하는 모델이 있고, 그 묶음을 가져왔는지
function GearMeshes.Has(prefix: string): boolean
	local names = GearMeshes.GetNames(prefix)
	return #names > 0 and GearMeshes.IsReady((getPack(names[1])))
end

-- 서버에서만: Workspace 에 가져온 모델을 ClothingModels 폴더로 옮김. 물리가 움직이기 전에(로비에서 기다리기 전에) 불러야 함
function GearMeshes.Collect()
	local folder = ReplicatedStorage:FindFirstChild("ClothingModels")
	for id, pack in PACKS do
		for _, object in workspace:GetChildren() do
			if folder and object:FindFirstChild(pack.Version, true) then
				object.Parent = folder
			elseif object:IsA("Model") and object:FindFirstChild(pack.Mark .. "X", true) then
				object:Destroy() -- 예전에 가져온 옛 모델이 눈밭에 보이지 않게 (Play 하는 동안에만)
			end
		end
		if not (folder and folder:FindFirstChild(pack.Version, true)) then
			warn(string.format("[GearMeshes] 최신 %s 모델이 없어 %s. assets/%s.glb 를 가져오세요.", pack.File, if id == "Style" then "꾸미기 옷이 나오지 않습니다" else "코드로 만든 모양을 씁니다", pack.File))
		elseif not GearMeshes.IsReady(id) then
			warn(string.format("[GearMeshes] 가져온 %s 에 빠진 모델이 있어 코드로 만든 모양을 씁니다. %s.glb 를 다시 가져오세요.", pack.File, pack.File))
		end
	end
end

-- 이름이 prefix 로 시작하는 모델의 이름들. 예: "Axe" → { "Axe_Brass", "Axe_Edge", ... }
local nameCache: { [string]: { string } } = {} -- 아이템을 많이 놓을 때마다 다시 찾지 않게 기억해 둠
function GearMeshes.GetNames(prefix: string): { string }
	if nameCache[prefix] then
		return nameCache[prefix]
	end
	local names = {}
	for _, pack in PACKS do
		for name in pack.Data do
			if string.sub(name, 1, #prefix + 1) == prefix .. "_" then
				table.insert(names, name)
			end
		end
	end
	table.sort(names)
	nameCache[prefix] = names
	return names
end

-- 모델이 든 묶음의 이름("Gear" 또는 "Item"), 크기, 기준점에서 모델 가운데까지
function GearMeshes.GetInfo(name: string): (string, Vector3, Vector3)
	local id, pack = getPack(name)
	return id, pack.Data[name][1], pack.Data[name][2]
end

-- 이름이 prefix 로 시작하는 모델을 모두 합친 크기
function GearMeshes.GetSize(prefix: string): Vector3
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, name in GearMeshes.GetNames(prefix) do
		local _, pack = getPack(name)
		local size, center = pack.Data[name][1], pack.Data[name][2]
		low, high = low:Min(center - size / 2), high:Max(center + size / 2)
	end
	return high - low
end

local function abs(v: Vector3): Vector3
	return Vector3.new(math.abs(v.X), math.abs(v.Y), math.abs(v.Z))
end

-- 모델 하나를 복제함. scale: 축마다의 크기 배율. 돌려주는 CFrame 은 기준점(몸 부위의 가운데나 손)에서의 자리
function GearMeshes.Make(name: string, scale: Vector3, color: Color3, material: Enum.Material): (MeshPart, CFrame)
	local _, pack = getPack(name)
	local source = (pack.Library :: any)[name] :: MeshPart
	local data = pack.Data[name]
	local turn = source.CFrame.Rotation:Inverse() * pack.Axes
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

-- 꾸미기 옷의 모델 하나. 같은 모양을 여러 세트가 함께 쓰므로 세트의 텍스처를 옮겨 붙임 (이름의 끝이 텍스처의 장: Top 또는 Low)
function GearMeshes.MakeStyle(name: string, setId: string, scale: Vector3): (MeshPart, CFrame)
	-- 치마와 그 안의 반바지는 허리를 그대로 두고 길이만 줄임
	local length, top = 1, 0
	if StyleCatalog.Skirts[string.match(name, "^(%a+)_") :: string] then
		if string.find(name, "_LowerTorsoM?_") then
			length, top = StyleCatalog.SkirtLength, StyleCatalog.SkirtTop
		else
			length, top = StyleCatalog.ShortsLength, 0.62
		end
	end
	local isSkin = string.find(name, "_Head_", 1, true) and not string.find(name, "_Hair$") -- 머리카락도 매끈한 재질이면 플라스틱처럼 번들거림
	local part, place = GearMeshes.Make(name, scale * Vector3.new(1, length, 1), Color3.new(1, 1, 1), if isSkin then Enum.Material.SmoothPlastic else Enum.Material.Fabric) -- 매끈한 재질은 검은 옷이 가죽처럼 번쩍임
	place = CFrame.new(0, top * (1 - length) * scale.Y, 0) * place
	local sheet = (PACKS.Style.Library :: any)[string.format("Sheet_%s_%s", setId, string.match(name, "_(%a+)$") :: string)] :: MeshPart
	part.TextureContent = sheet.TextureContent
	local surface = sheet:FindFirstChildWhichIsA("SurfaceAppearance") -- 가져올 때의 설정에 따라 여기에 들어 있기도 함
	if surface then
		surface:Clone().Parent = part
	end
	return part, place
end

return GearMeshes
