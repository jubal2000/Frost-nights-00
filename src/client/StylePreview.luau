-- StarterPlayer -> StarterPlayerScripts -> StylePreview (ModuleScript)
-- 로컬 파일: src/client/StylePreview.luau
--
-- 유료 꾸미기 옷을 ViewportFrame 에 그림 (상점의 세트 카드, 꾸미기 칸의 그림)
--   몸 없이 옷만, 표준 몸의 자리에 놓음. 모델을 아직 가져오지 않았으면 비어 있음

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GearMeshes = require(ReplicatedStorage:WaitForChild("GearMeshes"))
local StyleCatalog = require(ReplicatedStorage:WaitForChild("StyleCatalog"))

local StylePreview = {}

-- 서 있는 표준 몸(LowerTorso 가 0)에서 부위마다의 자리와 굵기의 배율 (GameConfig.Body.MaxThickness 와 같은 비율)
local PLACES: { [string]: { Vector3 } } = {
	Head = { Vector3.new(0, 2.4, 0), Vector3.one }, UpperTorso = { Vector3.new(0, 1, 0), Vector3.new(0.9, 1, 0.94) }, LowerTorso = { Vector3.zero, Vector3.new(0.9, 1, 0.94) },
	UpperArm = { Vector3.new(1.27, 1.17, 0), Vector3.new(0.74, 0.94, 0.74) }, LowerArm = { Vector3.new(1.27, 0.58, 0), Vector3.new(0.7, 0.9, 0.7) },
	UpperLeg = { Vector3.new(0.45, -0.62, 0), Vector3.new(0.78, 1, 0.8) }, LowerLeg = { Vector3.new(0.45, -1.4, 0), Vector3.new(0.74, 1, 0.76) }, Foot = { Vector3.new(0.45, -2.05, 0), Vector3.new(0.8, 1, 0.95) },
}

function StylePreview.IsReady(): boolean
	return GearMeshes.IsReady("Style")
end

-- frame 안의 그림을 이 세트로 바꿈. slotId 를 적으면 그 칸의 옷만, 생략하면 한 벌. setId 가 nil 이면 지움
function StylePreview.Set(frame: ViewportFrame, setId: string?, slotId: string?)
	frame:ClearAllChildren()
	if not setId or not StylePreview.IsReady() then
		return
	end
	local isLong = slotId == nil and not StyleCatalog.IsSkirt(setId)
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	local model = Instance.new("Model")
	for _, slot in StyleCatalog.Slots do
		for _, name in if slotId == nil or slotId == slot.Id then StyleCatalog.GetModels(setId, slot.Id) else {} do
			local region = string.match(name, "_(%a+)_") :: string
			local side = string.match(region, "^Left") or string.match(region, "^Right")
			local place = PLACES[if side then string.sub(region, #side + 1) else region]
			if not (isLong and slot.Id == "Shoes" and string.find(name, "LowerLeg_", 1, true)) then -- 긴 바지 안에 들어간 부츠의 목
				local at = place[1] * Vector3.new(if side == "Left" then -1 else 1, 1, 1)
				local part, offset = GearMeshes.MakeStyle(name, setId, place[2])
				part.Anchored = true
				part.CFrame = CFrame.new(at) * offset
				part.Parent = model
				local _, size, center = GearMeshes.GetInfo(name)
				local middle, half = at + center * place[2], size * place[2] / 2
				low, high = low:Min(middle - half), high:Max(middle + half)
			end
		end
	end
	model.Parent = frame
	-- 살짝 왼쪽 위에서 비스듬히. 가방은 뒤에 메므로 뒤에서 봄
	local center, size = (low + high) / 2, high - low
	local isBack = slotId == "Bag" and size.Z > size.X * 0.8
	local camera = Instance.new("Camera")
	camera.FieldOfView = 20
	local distance = math.max(size.Y, math.max(size.X, size.Z) * 1.05) / 2 / math.tan(math.rad(10)) * 1.08 + size.Z / 2
	camera.CFrame = CFrame.lookAt(center + CFrame.Angles(0, math.rad(if isBack then 200 else 18), 0):VectorToWorldSpace(Vector3.new(0, 0.12, -1).Unit * distance), center)
	camera.Parent = frame
	frame.CurrentCamera = camera
	frame.Ambient = Color3.fromRGB(235, 238, 245)
	frame.LightColor = Color3.fromRGB(150, 146, 138)
	frame.LightDirection = Vector3.new(0.4, -1, 0.8)
end

return StylePreview
