-- StarterPlayer -> StarterPlayerScripts -> StylePreview (ModuleScript)
-- 로컬 파일: src/client/StylePreview.luau
--
-- 유료 꾸미기 옷을 ViewportFrame 에 그림 (상점의 세트 카드, 꾸미기 칸의 그림)
--   몸 없이 옷만, 고른 성별의 몸 자리에 놓음. 한 벌이나 헤어를 그릴 때는 얼굴도 함께. 모델을 아직 가져오지 않았으면 비어 있음

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GearMeshes = require(ReplicatedStorage:WaitForChild("GearMeshes"))
local StyleCatalog = require(ReplicatedStorage:WaitForChild("StyleCatalog"))

local AuraView = require(script.Parent:WaitForChild("AuraView"))

local StylePreview = {}

-- 서 있는 몸(LowerTorso 가 0)에서 부위마다의 자리와 표준 몸에 견준 배율 (GameConfig.Body 의 체형. 체형을 바꾸면 함께 고칠 것)
local PLACES: { [string]: { Vector3 } } = {
	Head = { Vector3.new(0.000, 1.690, 0), Vector3.new(0.9, 0.933, 0.9) },
	UpperTorso = { Vector3.new(0.000, 0.458, 0), Vector3.new(0.46, 0.715, 0.5) },
	LowerTorso = { Vector3.new(0.000, -0.200, 0), Vector3.new(0.5, 1.000, 0.54) },
	UpperArm = { Vector3.new(0.519, 0.617, 0), Vector3.new(0.32, 0.906, 0.34) },
	LowerArm = { Vector3.new(0.603, 0.090, 0), Vector3.new(0.32, 0.895, 0.34) },
	UpperLeg = { Vector3.new(0.250, -0.842, 0), Vector3.new(0.5, 1.050, 0.52) },
	LowerLeg = { Vector3.new(0.250, -1.661, 0), Vector3.new(0.54, 1.050, 0.56) },
	Foot = { Vector3.new(0.250, -2.358, 0), Vector3.new(0.62, 1.200, 0.8) },
}
-- 남자의 체형에서 달라지는 것 (GameConfig.Body.Male)
local MALE_PLACES: { [string]: { Vector3 } } = {
	UpperTorso = { Vector3.new(0.000, 0.458, 0), Vector3.new(0.53, 0.715, 0.52) },
	UpperArm = { Vector3.new(0.607, 0.617, 0), Vector3.new(0.36, 0.906, 0.38) },
	LowerArm = { Vector3.new(0.691, 0.090, 0), Vector3.new(0.36, 0.895, 0.38) },
}
local SKIN = Color3.fromRGB(242, 211, 188) -- 그림에 쓰는 얼굴의 피부색
StylePreview.WingOffset = Vector3.new(0, 0.12, 0.01) -- 날개가 붙는 자리: 윗몸의 등에서 이만큼 (ClothingView 도 함께 사용)
local ARM_TILT = 9 -- 팔을 벌린 각도 (GameConfig.Body.ArmTilt)

function StylePreview.IsReady(): boolean
	return GearMeshes.IsReady("Style")
end

-- 미리 입어보기를 시작하고 장비 창의 미리보기 탭을 보여 줌. nil 이면 끝내고 꾸미기 탭으로 (내 화면에서만)
function StylePreview.TryOn(setId: string?)
	local player = Players.LocalPlayer
	if player:GetAttribute("TryStyle") ~= setId then
		player:SetAttribute("TryStyleOff", nil) -- 다른 세트는 모두 켠 채로 시작
	end
	player:SetAttribute("TryStyle", setId)
	player:SetAttribute("StyleView", if setId then "Try" else "Worn")
end

-- frame 안의 그림을 이 세트로 바꿈. slotId 를 적으면 그 칸의 옷만, 생략하면 한 벌. setId 가 nil 이면 지움
function StylePreview.Set(frame: ViewportFrame, setId: string?, slotId: string?)
	frame:ClearAllChildren()
	if not setId then
		return
	end
	slotId = slotId or (StyleCatalog.ById[setId] and StyleCatalog.ById[setId].SlotId) -- 날개와 오로라는 그것 하나만
	if slotId == "Aura" then
		AuraView.Draw(frame, setId)
		return
	elseif not StylePreview.IsReady() then
		return
	end
	local gender = StyleCatalog.GetGender(Players.LocalPlayer)
	local isLong = slotId == nil and not StyleCatalog.IsSkirt(setId)
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	local model = Instance.new("Model")
	for _, slot in StyleCatalog.Slots do
		for _, name in if slotId == nil or slotId == slot.Id then StyleCatalog.GetModels(setId, slot.Id) else {} do
			if slot.Id == "Hair" and not StyleCatalog.IsHairShown(name, slotId == nil and StyleCatalog.HidesHair(if StyleCatalog.Has(setId, "Hat") then setId else nil)) then
				continue
			end
			if slot.Id == "Hair" and slotId == nil and StyleCatalog.CoversHair(setId) then -- 두건 안에 다 들어감
				continue
			end
			local region = string.match(name, "_(%a+)_") :: string
			local side = string.match(region, "^Left") or string.match(region, "^Right")
			local short = if side then string.sub(region, #side + 1) else region
			local place = gender == "M" and MALE_PLACES[short] or PLACES[short]
			if not (isLong and slot.Id == "Shoes" and string.find(name, "LowerLeg_", 1, true)) then -- 긴 바지 안에 들어간 부츠의 목
				local at, size1 = place[1], place[2]
				if slot.Id == "Wings" then -- 스터드 크기 그대로 등에 붙음
					at, size1 = at + StylePreview.WingOffset + Vector3.new(0, 0, place[2].Z / 2), Vector3.one
				end
				at *= Vector3.new(if side == "Left" then -1 else 1, 1, 1)
				local part, offset = GearMeshes.MakeStyle(GearMeshes.ForGender(name, gender), setId, size1)
				part.Anchored = true
				local tilt = if string.find(region, "Arm", 1, true) then math.rad(ARM_TILT) * (if side == "Left" then -1 else 1) else 0
				part.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, tilt) * offset
				part.Parent = model
				local _, size, center = GearMeshes.GetInfo(name)
				local middle, half = at + center * size1, size * size1 / 2
				low, high = low:Min(middle - half), high:Max(middle + half)
			end
		end
	end
	if slotId == nil or slotId == "Hair" then -- 헤어만 떠 있지 않게 얼굴도 그림
		local place = PLACES.Head
		for _, name in { StyleCatalog.HeadModel, StyleCatalog.GetFace(gender), StyleCatalog.GetMouthModel(StyleCatalog.GetPickedMouth(Players.LocalPlayer)) } do
			local part, offset
			if name == StyleCatalog.HeadModel then
				part, offset = GearMeshes.Make(name, place[2], SKIN, Enum.Material.SmoothPlastic)
			else
				part, offset = GearMeshes.MakeStyle(name, if string.find(name, "^StMouth") then "Face" else StyleCatalog.GetPickedFace(Players.LocalPlayer).Sheet, place[2])
			end
			part.Anchored = true
			part.CFrame = CFrame.new(place[1]) * offset
			part.Parent = model
		end
	end
	model.Parent = frame
	-- 살짝 왼쪽 위에서 비스듬히. 가방은 뒤에 메므로 뒤에서 봄
	local center, size = (low + high) / 2, high - low
	local isBack = slotId == "Wings" or (slotId == "Bag" and size.Z > size.X * 0.8)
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

-- 얼굴을 그림 (머리·눈·입을 고르는 칸). 적지 않은 것은 지금 고른 것으로 그림
-- focus: "Eyes" 는 눈, "Mouth" 는 입이 크게, "Hair" 는 헤어가 다 보이게 (hair 를 적었을 때만 헤어를 그림)
local FOCUS: { [string]: { Vector3 } } = { -- { 카메라의 자리, 보는 곳 }
	Eyes = { Vector3.new(0, -0.14, -3.1), Vector3.new(0, -0.14, 0) },
	Mouth = { Vector3.new(0, -0.36, -1.9), Vector3.new(0, -0.36, 0) },
	Hair = { Vector3.new(-1.6, 0.3, -5.6), Vector3.new(0, -0.32, 0) },
}
function StylePreview.SetHead(frame: ViewportFrame, focus: string, face: StyleCatalog.Face?, mouth: StyleCatalog.Mouth?, hair: StyleCatalog.Hair?)
	frame:ClearAllChildren()
	if not StylePreview.IsReady() then
		return
	end
	local player = Players.LocalPlayer
	local scale = PLACES.Head[2]
	local function add(part: MeshPart, at: CFrame)
		part.Anchored = true
		part.CFrame = at
		part.Parent = frame
	end
	add(GearMeshes.Make(StyleCatalog.HeadModel, scale, SKIN, Enum.Material.SmoothPlastic))
	add(GearMeshes.MakeStyle(StyleCatalog.GetFace(StyleCatalog.GetGender(player)), (face or StyleCatalog.GetPickedFace(player)).Sheet, scale))
	add(GearMeshes.MakeStyle(StyleCatalog.GetMouthModel(mouth or StyleCatalog.GetPickedMouth(player)), "Face", scale))
	for _, name in if hair then hair.Models else {} do
		if StyleCatalog.IsHairShown(name, false) then
			add(GearMeshes.MakeStyle(name, (hair :: any).SetId, scale))
		end
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = 20
	camera.CFrame = CFrame.lookAt(FOCUS[focus][1], FOCUS[focus][2])
	camera.Parent = frame
	frame.CurrentCamera = camera
	frame.Ambient = Color3.fromRGB(235, 238, 245)
	frame.LightColor = Color3.fromRGB(110, 106, 98)
	frame.LightDirection = Vector3.new(0.4, -1, 0.8)
end

return StylePreview
