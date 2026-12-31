-- StarterPlayer -> StarterPlayerScripts -> ClothingView (LocalScript)
-- 로컬 파일: src/client/ClothingView.client.luau
--
-- 입은 옷을 캐릭터의 몸에 그림. 모든 플레이어의 속성 "Equip_칸이름" 을 읽어 내 화면에만 만듦 (능력치와 판정은 그대로)
--   겹쳐 입는 것은 가장 겉의 옷만: 외투 > 점퍼 > 셔츠, 겉 바지 > 바지, 신발 > 양말
--   모양은 Blender 로 만든 모델(GearMeshes). 아직 Studio 로 가져오지 않았으면 ClothingShapes 의 네모 조각
--   ReplicatedStorage 의 ClothingModels 폴더에 옷의 Id 로 이름 지은 3D 옷(Accessory)이 있으면 그것을 대신 입힘
--   장갑·신발·양말은 맨몸의 손발 모델에 색을 칠함 (모델이 없으면 손발의 모양을 본떠 얇게 덧씌움. 옛 몸 R6 는 네모 조각)
--   옷이 덮지 않은 맨몸은 체형에 맞춘 매끈한 모델(Body_...)로 덮어 그림: 잘록한 허리, 네모난 다리, 둥근 손, 목 (drawBody)
--   아바타가 원래 하고 있던 모자·머리카락·입체 옷 가운데 겹치는 것은 숨겼다가 벗으면 다시 보여 줌
--   유료 꾸미기 옷(StyleCatalog.GetLook)을 켜면 그 칸의 일반 장비 대신 꾸미기 옷을 그림. 능력치는 일반 장비 그대로 (R15 몸에서, FrostStyle 모델을 가져왔을 때만)
--   얼굴과 헤어도 새로 그림(drawHead, FrostStyle 모델). 성별(속성 Gender)마다 얼굴·기본 헤어·몸통이 다르고, 윗몸과 골반의 옷은 남자용 모델을 씀
--   FrostStyle 을 가져오지 않았으면 아바타의 얼굴 그대로이고, 모자를 쓰면 숨긴 머리카락 대신 모자 아래로 보이는 머리카락을 그림 (바라클라바를 쓰면 안 그림)
--
-- 3D 옷 넣기 (R15 몸에서만): Studio 의 ReplicatedStorage → ClothingModels 에 Accessory 를 넣고 옷의 Id 로 이름을 지음
--   Coat = 외투 전부, Coat3 = 외투 3등급 전부, Coat32 = 외투 3등급의 두 번째 옷
--   신발이나 장갑처럼 왼쪽과 오른쪽이 나뉘면 그 이름의 Folder 안에 Accessory 를 여러 개 넣음

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local GearMeshes = require(ReplicatedStorage:WaitForChild("GearMeshes"))
local StyleCatalog = require(ReplicatedStorage:WaitForChild("StyleCatalog"))
local AuraView = require(script.Parent:WaitForChild("AuraView")) -- 꾸미기의 오로라
local LowSpec = require(script.Parent:WaitForChild("LowSpec")) -- 저사양 모드를 켜고 끄면 오로라를 다시 그림
local WingOffset = require(script.Parent:WaitForChild("StylePreview")).WingOffset
local ClothingShapes = require(script.Parent:WaitForChild("ClothingShapes"))
local models = ReplicatedStorage:WaitForChild("ClothingModels")

local CHECK_SECONDS = 0.25
local SHOW_DISTANCE, HIDE_DISTANCE = 220, 250 -- 이보다 먼 사람의 옷은 그리지 않음 (스터드)

-- 겹치는 칸끼리 묶음. 앞에 있는 것이 겉
local LAYERS = { { "Hat" }, { "Face" }, { "Coat", "Jumper", "Shirt" }, { "Neck" }, { "Gloves" }, { "OuterPants", "Pants" }, { "Shoes", "Socks1", "Socks2" } }
-- 입으면 숨길 아바타의 액세서리 종류 (Accessory 의 AccessoryType)
local TOPS = { "Jacket", "Sweater", "Shirt", "TShirt", "Front", "Shoulder", "Waist" }
local BOTTOMS = { "Pants", "Shorts", "DressSkirt" }
local HIDES = {
	Hat = { "Hat", "Hair" }, Face = { "Face" }, Neck = { "Neck" }, Coat = TOPS, Jumper = TOPS, Shirt = TOPS,
	OuterPants = BOTTOMS, Pants = BOTTOMS, Shoes = { "LeftShoe", "RightShoe" },
}
-- 옛 몸(R6)은 팔다리가 한 파트라서 나눠 씀: { 파트 이름, 위에서부터의 시작, 끝 }
local R6 = {
	Head = { "Head", 0, 1 }, UpperTorso = { "Torso", 0, 0.8 }, LowerTorso = { "Torso", 0.8, 1 },
}
for _, side in { "Left", "Right" } do
	R6[side .. "UpperArm"] = { side .. " Arm", 0, 0.45 }
	R6[side .. "LowerArm"] = { side .. " Arm", 0.45, 0.85 }
	R6[side .. "Hand"] = { side .. " Arm", 0.85, 1 }
	R6[side .. "UpperLeg"] = { side .. " Leg", 0, 0.45 }
	R6[side .. "LowerLeg"] = { side .. " Leg", 0.45, 0.85 }
	R6[side .. "Foot"] = { side .. " Leg", 0.85, 1 }
end

-- 치마: 다리가 움직이는 만큼 벌어지게 매 프레임 폭을 고침. Pieces: 골반에 붙인 옷 조각의 원래 크기와 자리, Ratio: 표준 몸과의 비율, X·Z: 지금의 배율
type SkirtPiece = { Part: BasePart, Weld: Weld, Size: Vector3, Offset: CFrame }
type SkirtView = { Shape: StyleCatalog.Skirt, Body: BasePart, Ratio: Vector3, Pieces: { SkirtPiece }, X: number, Z: number }
type WingPiece = { Weld: Weld, Side: number, Offset: CFrame, Root: Vector3 } -- Side: 오른쪽 1, 왼쪽 -1. Root: 등에 붙은 자리 (이곳을 중심으로 퍼덕임)
type Look = { Character: Model, Key: string, Folder: Model?, Accessories: { Accessory }, Restores: { () -> () }, Covered: { [string]: boolean }, Skirt: SkirtView?, Wings: { WingPiece }?, Flap: number?, Power: number? } -- Restores: 벗을 때 몸의 원래 모습으로 되돌리는 함수들, Covered: 옷이 덮은 부위
local looks: { [Player]: Look } = {}

-- 부위의 파트, 크기, 파트 가운데에서 부위 가운데까지의 높이. 아직 없으면(스트리밍) nil
local function getRegion(character: Model, region: string): (BasePart?, Vector3, number)
	local part = character:FindFirstChild(region)
	local from, to = 0, 1
	if character:FindFirstChild("Torso") then
		local info = R6[region]
		part, from, to = character:FindFirstChild(info[1]), info[2], info[3]
	end
	if not (part and part:IsA("BasePart")) then
		return nil, Vector3.zero, 0
	end
	local size = part.Size
	if region == "Head" and part:FindFirstChildWhichIsA("SpecialMesh") then
		size = Vector3.one * part.Size.Y * 1.2 -- 옛 머리는 파트보다 보이는 모양이 좁음
	end
	return part, Vector3.new(size.X, size.Y * (to - from), size.Z), size.Y * (0.5 - (from + to) / 2)
end

local function addPiece(character: Model, piece: ClothingShapes.Piece, folder: Model)
	local body, size, height = getRegion(character, piece.Region)
	if not body then
		return
	end
	local part = Instance.new("Part")
	part.Name = "Cloth"
	part.Size = size * piece.Scale + piece.Add
	part.Color = piece.Color
	part.Material = piece.Material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if piece.IsBall then
		part.Shape = Enum.PartType.Ball
	end
	-- 무게도 부딪힘도 없어서 움직임과 판정이 달라지지 않음
	part.Massless = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	local offset = CFrame.new(size * piece.At + piece.Shift + Vector3.new(0, height, 0))
	part.CFrame = body.CFrame * offset
	local weld = Instance.new("Weld")
	weld.Part0 = body
	weld.Part1 = part
	weld.C0 = offset
	weld.Parent = part
	part.Parent = folder
end

-- 모델을 만든 표준 몸의 부위 크기. 실제 몸과의 비율만큼 늘이거나 줄여서 입힘
local STANDARD = {
	Head = Vector3.new(1.2, 1.2, 1.2), UpperTorso = Vector3.new(2, 1.6, 1), LowerTorso = Vector3.new(2, 0.4, 1),
	UpperArm = Vector3.new(1, 1.17, 1), LowerArm = Vector3.new(1, 1.05, 1), Hand = Vector3.new(1, 0.3, 1),
	UpperLeg = Vector3.new(1, 1.2, 1), LowerLeg = Vector3.new(1, 1.2, 1), Foot = Vector3.new(1, 0.3, 1),
}

-- 표준 몸에서 부위마다 위아래 관절의 높이 { 위 관절, 높이, 아래 관절, 높이 }
-- 아바타마다 부위의 상자 크기와 관절 간격의 비율이 달라서, 상자 대신 관절에 맞춰야 무릎과 팔꿈치가 어긋나지 않음
local JOINTS: { [string]: { any } } = {
	UpperArm = { "Shoulder", 0.394, "Elbow", -0.334 }, LowerArm = { "Elbow", 0.259, "Wrist", -0.501 },
	UpperLeg = { "Hip", 0.421, "Knee", -0.401 }, LowerLeg = { "Knee", 0.379, "Ankle", -0.547 },
}

-- 소매의 길이 조절 { 배율, 줄일 때 움직이지 않는 높이 }. 팔꿈치 쪽의 둥근 끝이 관절을 감싸게 해서, 팔을 굽혀도 튀어나오지 않음
local SLEEVES: { [string]: { number } } = { UpperArm = { 0.94, 0.72 }, LowerArm = { 0.86, -0.5 } }

-- 관절에 맞춘 높이의 배율과 옮길 거리. 관절을 못 찾으면 nil (그때는 상자 크기에 맞춤)
local function fitJoints(character: Model, body: BasePart, side: string, region: string): (number?, number)
	local function find(part: Instance?, name: string): number?
		local point = if part then part:FindFirstChild(name .. "RigAttachment") else nil
		return if point and point:IsA("Attachment") then point.Position.Y else nil
	end
	local top: number?, bottom: number?, standardTop, standardBottom
	if region == "UpperTorso" then
		-- 윗옷은 목에서 다리가 시작되는 곳까지
		local lower = character:FindFirstChild("LowerTorso")
		local waist, lowerWaist, hip = find(body, "Waist"), find(lower, "Waist"), find(lower, "LeftHip")
		top, standardTop, standardBottom = find(body, "Neck"), 0.8, -1.2
		bottom = if waist and lowerWaist and hip then waist - (lowerWaist - hip) else nil
	elseif JOINTS[region] then
		local info = JOINTS[region]
		top, bottom = find(body, side .. info[1]), find(body, side .. info[3])
		standardTop, standardBottom = info[2], info[4]
	end
	if not (top and bottom) or top - bottom < 0.05 then
		return nil, 0
	end
	local scale = (top - bottom) / (standardTop - standardBottom)
	return scale, bottom - standardBottom * scale
end

-- 윗옷의 폭과 두께가 적어도 이만큼은 되어야 골반과 다리의 옷이 옆구리로 비져나오지 않음 (윗몸보다 골반이 넓은 아바타)
local function getLegRoom(character: Model, isMale: boolean): (number, number)
	local width, depth = 0, 0
	for _, side in { "Left", "Right" } do
		local leg = character:FindFirstChild(side .. "UpperLeg")
		local lower = character:FindFirstChild("LowerTorso")
		local inTorso = lower and lower:FindFirstChild(side .. "HipRigAttachment")
		local inLeg = leg and leg:FindFirstChild(side .. "HipRigAttachment")
		if leg and leg:IsA("BasePart") and inTorso and inTorso:IsA("Attachment") and inLeg and inLeg:IsA("Attachment") then
			local center = inTorso.Position - inLeg.Position
			-- 1.14: 골반에서 가장 두꺼운 바지의 굵기. 1.12 와 0.64: 모델에서 윗옷 밑단의 폭과 두께의 절반 (밑단으로 갈수록 넓어짐. body_shape.py 의 HEM)
			width = math.max(width, (math.abs(center.X) + leg.Size.X / 2 * 1.14) / (if isMale then 1.0 else 1.12))
			depth = math.max(depth, (math.abs(center.Z) + leg.Size.Z / 2 * 1.14) / 0.64)
		end
	end
	return width, depth
end

-- 네모난 다리의 바닥을 이 아바타의 발바닥에 맞추려고 옮길 높이. 모델은 발목에서 바닥까지가 FOOT_DROP 인 몸으로 만듦 (body_shape.py)
local FOOT_DROP, SHIN_SCALE = 0.302, 1.05
local function getFootLift(character: Model, side: string, scale: number): number
	local foot = character:FindFirstChild(side .. "Foot")
	local ankle = foot and foot:FindFirstChild(side .. "AnkleRigAttachment")
	if foot and foot:IsA("BasePart") and ankle and ankle:IsA("Attachment") then
		return FOOT_DROP * scale / SHIN_SCALE - (ankle.Position.Y + foot.Size.Y / 2)
	end
	return 0
end

-- Blender 로 만든 모델 하나를 몸에 붙임. 팔다리의 모델은 왼쪽과 오른쪽에 하나씩
-- setId: 꾸미기 옷의 세트. 꾸미기 옷은 왼쪽과 오른쪽의 모델이 따로 있어서 이름에 쪽이 들어 있음 ("StHoodie_LeftUpperArm_Top")
local function addMesh(character: Model, model: ClothingShapes.Model, folder: Model, setId: string?, isBottom: boolean?)
	local region = string.match(model.Name, "_(%a+)_") :: string
	local fixedSide = string.match(region, "^Left") or string.match(region, "^Right")
	if fixedSide then
		region = string.sub(region, #fixedSide + 1)
	end
	local isBody = string.match(model.Name, "^Body") ~= nil -- 맨몸의 모델
	local gender = StyleCatalog.GetGender(Players:GetPlayerFromCharacter(character))
	local modelName = GearMeshes.ForGender(model.Name, gender)
	local isMiddle = region == "Head" or region == "UpperTorso" or region == "LowerTorso"
	for _, side in if fixedSide then { fixedSide } elseif isMiddle then { "" } else { "Left", "Right" } do
		local body, size, height = getRegion(character, side .. region)
		if body then
			local ratio = size / STANDARD[region]
			local fit, lift = fitJoints(character, body, side, region)
			if fit then
				ratio, height = Vector3.new(ratio.X, fit, ratio.Z), lift
			end
			if string.match(model.Name, "^Scarf") or string.match(model.Name, "^KnitScarf") or string.match(model.Name, "^Gaiter") then
				-- 목에 두르는 것은 머리에 파묻히지 않게 머리의 굵기에도 맞춤
				local head, headSize = getRegion(character, "Head")
				if head then
					local width = math.max(ratio.X, headSize.X / STANDARD.Head.X)
					ratio = Vector3.new(width, ratio.Y, math.max(ratio.Z, headSize.Z / STANDARD.Head.Z))
				end
			elseif region == "UpperTorso" and not isBody then
				local width, depth = getLegRoom(character, gender == "M")
				ratio = Vector3.new(math.clamp(width, ratio.X, ratio.X * 1.35), ratio.Y, math.clamp(depth, ratio.Z, ratio.Z * 1.35))
			end
			if region == "Foot" and not isBody then
				-- 발은 아바타마다 높이가 많이 달라서, 세로로 늘리지 않고 발바닥에 맞춰 붙임 (꾸미기 신발)
				local tall = math.min(ratio.Y, ratio.Z * 1.1)
				height += (tall * STANDARD.Foot.Y - size.Y) / 2
				ratio = Vector3.new(ratio.X, tall, ratio.Z)
			end
			local sleeve = if isBody or string.find(model.Name, "Cuff", 1, true) then nil else SLEEVES[region] -- 소매 끝의 단은 손목 자리 그대로
			if sleeve then
				height += sleeve[2] * (1 - sleeve[1]) * ratio.Y
				ratio *= Vector3.new(1, sleeve[1], 1)
			end
			height -= (model.Drop or 0) * ratio.Y
			local scale = ratio * Vector3.new(model.Grow, model.Squash or 1, model.Grow)
			local part, place
			if setId then
				part, place = GearMeshes.MakeStyle(modelName, setId, scale)
			else
				part, place = GearMeshes.Make(modelName, scale, model.Color, model.Material)
			end
			part.Transparency = model.Transparency or 0
			part.Name = "Cloth"
			if isBottom then
				part:SetAttribute("IsBottom", true)
			end
			if isBody and region == "LowerLeg" then
				height += getFootLift(character, side, ratio.Y)
			end
			if side == "Left" and (string.match(model.Name, "^Side") or isBody and region ~= "Foot") then
				place = CFrame.Angles(0, math.pi, 0) * place -- 바깥쪽에만 있는 장식은 왼팔과 왼다리에서 반대로
			end
			local offset = CFrame.new(0, height, 0) * place
			part.CFrame = body.CFrame * offset
			local weld = Instance.new("Weld")
			weld.Part0 = body
			weld.Part1 = part
			weld.C0 = offset
			weld.Parent = part
			part.Parent = folder
		end
	end
end

-- 손과 발의 모양을 복제해 색을 바꾸고 아주 조금 크게 덧씌움 (장갑, 신발, 양말)
-- 몸의 파트 자체의 색은 바꿔도 아바타의 설정 때문에 화면에 나오지 않을 수 있음
local function coverPart(character: Model, region: string, color: Color3, material: Enum.Material, folder: Model)
	local body = character:FindFirstChild(region)
	if not (body and body:IsA("BasePart")) then
		return
	end
	local part = body:Clone()
	part.Name = "Cloth"
	for _, child in part:GetChildren() do
		if child:IsA("SpecialMesh") then
			child.TextureId = "" -- 모양은 남기고 그림만 지움
		else
			child:Destroy()
		end
	end
	if part:IsA("MeshPart") then
		part.TextureID = ""
	end
	part.Size = body.Size + Vector3.one * 0.06
	part.Color, part.Material, part.Transparency = color, material, 0
	part.Anchored, part.Massless = false, true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.CFrame = body.CFrame
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1 = body, part
	weld.Parent = part
	part.Parent = folder
end

-- 옷 모델이 덮는 몸의 부위. 입고 있는 동안 숨겨서 살이 옷을 뚫고 나오지 않게 함
-- 윗옷은 골반(LowerTorso)을 덮지 않는 것으로 침. 바지나 치마를 안 입었으면 골반을 그려야 몸이 끊겨 보이지 않음
local COVERS = { Tops = { "UpperTorso", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm" }, ShortTops = { "UpperTorso", "LeftUpperArm", "RightUpperArm" }, Bottoms = { "LowerTorso", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg" } }
local COVER_OF: { [string]: { string } } = { Coat = COVERS.Tops, Jumper = COVERS.Tops, Shirt = COVERS.Tops, OuterPants = COVERS.Bottoms, Pants = COVERS.Bottoms }
local function hideBody(character: Model, regions: { string }, look: Look)
	for _, region in regions do
		look.Covered[region] = true
		local part = character:FindFirstChild(region)
		if part and part:IsA("BasePart") and part.Transparency < 1 then
			local original = part.Transparency
			part.Transparency = 1
			table.insert(look.Restores, function()
				part.Transparency = original
			end)
		end
	end
end

-- 손과 발에 칠하는 옷을 맨몸의 모델로 그림: 종류 → { 모델의 이름, 몸보다 커지는 비율 }
local PAINTED: { [string]: { any } } = { Gloves = { "Body_Hand_Skin", 1.1 }, Shoes = { "BodyShoe_Foot_Skin", 1 }, Socks = { "BodyFoot_LowerLeg_Skin", 1.05 } }

-- 얼굴과 헤어: 아바타의 머리 대신 눈이 큰 얼굴을 그림. 눈썹과 입은 성별(속성 Gender)마다 다르고, 눈은 고른 것(속성 StyleFace), 피부색은 아바타의 색
-- 얼굴에 쓰는 일반 장비는 예전 얼굴의 눈높이로 만들었으므로 새 눈(tools/face_shapes.py 의 EYE_Y·EYES)에 맞게 내림: { 내릴 거리, 위아래로 줄이는 배율 }
local FACE_FITS = {
	Balaclava = { 0.14, 1 },
	Goggles = { 0.29, 1 }, -- 눈을 덮어야 해서 더 내림
	FacePlate = { 0.19, 1 },
	Mask = { 0.294, 0.675 }, -- 윗선은 눈 바로 아래, 아랫선은 턱에 맞춤
} :: { [string]: { number } }
local function getFaceFit(models: { ClothingShapes.Model }): { number }
	for _, model in models do
		local fit = FACE_FITS[string.match(model.Name, "^(%a+)_") :: string]
		if fit then
			return fit
		end
	end
	return FACE_FITS.Balaclava
end
local HEAD_ITEMS = { "Hair", "Hat", "Face", "Eyebrow", "Eyelash" } -- 새 머리와 겹쳐서 숨길 아바타의 액세서리 (머리카락이 Hat 종류인 아바타도 있음)
local function canDrawHead(character: Model): boolean
	return character:FindFirstChild("UpperTorso") ~= nil and GearMeshes.IsReady("Style")
end
local function drawHead(player: Player, character: Model, folder: Model, look: Look, hairSet: string?, hasHat: boolean, isHood: boolean, coversHead: boolean)
	local head = character:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return
	end
	local smooth = Enum.Material.SmoothPlastic
	addMesh(character, { Name = StyleCatalog.HeadModel, Color = head.Color, Material = smooth, Grow = 1 }, folder)
	addMesh(character, { Name = StyleCatalog.BlushModel, Color = StyleCatalog.BlushColor, Material = smooth, Grow = 1, Transparency = StyleCatalog.BlushTransparency }, folder)
	addMesh(character, { Name = StyleCatalog.GetFace(StyleCatalog.GetGender(player)), Color = Color3.new(1, 1, 1), Material = smooth, Grow = 1 }, folder, StyleCatalog.GetPickedFace(player).Sheet)
	addMesh(character, { Name = StyleCatalog.GetMouthModel(StyleCatalog.GetPickedMouth(player)), Color = Color3.new(1, 1, 1), Material = smooth, Grow = 1 }, folder, "Face")
	hideBody(character, { "Head" }, look)
	for _, decal in head:GetChildren() do -- 예전 얼굴 그림은 머리를 숨겨도 남아 있음
		if decal:IsA("Decal") and decal.Transparency < 1 then
			local original = decal.Transparency
			decal.Transparency = 1
			table.insert(look.Restores, function()
				decal.Transparency = original
			end)
		end
	end
	if coversHead then
		return -- 바라클라바 안에 다 들어감
	end
	local hair = StyleCatalog.GetHair(player, hairSet)
	if isHood then
		addMesh(character, ClothingShapes.GetHair(player.UserId, true, hair.Color), folder) -- 후드 안에는 이마 쪽의 머리카락만
		return
	end
	for _, name in hair.Models do
		if StyleCatalog.IsHairShown(name, hasHat) then
			addMesh(character, { Name = name, Color = Color3.new(1, 1, 1), Material = smooth, Grow = 1 }, folder, hair.SetId)
		end
	end
end

-- 옷이 덮지 않은 부위를 매끈한 몸으로 덮어 그리고, 아바타의 원래 부위는 숨김
local UNDERSHIRT, UNDERPANTS = Color3.fromRGB(214, 217, 222), Color3.fromRGB(70, 74, 84) -- 윗옷이나 바지를 입지 않았을 때의 속옷
local function drawBody(character: Model, folder: Model, look: Look)
	local head = character:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return
	end
	local function add(name: string, color: Color3, grow: number?)
		addMesh(character, { Name = name, Color = color, Material = Enum.Material.SmoothPlastic, Grow = grow or 1 }, folder)
	end
	add("BodyNeck_UpperTorso_Skin", head.Color)
	for region, color in { UpperTorso = UNDERSHIRT, LowerTorso = UNDERPANTS } do
		if not look.Covered[region] then
			add("Body_" .. region .. "_Skin", color, if region == "LowerTorso" and not look.Covered.UpperTorso then 1.07 else 1) -- 겹치는 허리에서는 아래가 겉으로 보이게. 윗옷을 입었으면 옷 안으로
			hideBody(character, { region }, look)
		end
	end
	-- 팔다리는 옷이 왼쪽과 오른쪽을 늘 같이 덮으므로 왼쪽만 확인함
	for _, region in { "UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot" } do
		local part = character:FindFirstChild("Left" .. region)
		if part and part:IsA("BasePart") and not look.Covered["Left" .. region] then
			local name = "Body_" .. region .. "_Skin"
			if region == "LowerLeg" and not look.Covered.LeftFoot then
				name = "BodyLong_LowerLeg_Skin" -- 맨발이면 바닥까지 하나로 이어진 다리
				hideBody(character, { "LeftFoot", "RightFoot" }, look)
			elseif region == "Foot" then
				name = "BodyFoot_LowerLeg_Skin"
			end
			add(name, head.Color) -- 아바타의 팔다리 색은 얼굴과 다를 수 있어서(파란 다리 등) 얼굴의 피부색으로
			hideBody(character, { "Left" .. region, "Right" .. region }, look)
		end
	end
end

-- 3D 옷을 찾음. Id 끝의 숫자를 하나씩 떼면서 찾음 (Coat32 → Coat3 → Coat)
local function findModels(id: string): { Accessory }
	local key = id
	while true do
		local found = models:FindFirstChild(key)
		if found then
			local list = {}
			for _, object in if found:IsA("Accessory") then { found } else found:GetChildren() do
				if object:IsA("Accessory") and object:FindFirstChild("Handle") then
					table.insert(list, object)
				end
			end
			if #list > 0 then
				return list
			end
		end
		local shorter = string.match(key, "^(.+)%d$")
		if not shorter then
			return {}
		end
		key = shorter
	end
end

local function wearModel(character: Model, model: Accessory, look: Look)
	local accessory = model:Clone()
	accessory:SetAttribute("IsWorn", true) -- 아바타가 원래 하고 있던 것과 구분
	local handle = accessory:FindFirstChild("Handle") :: BasePart
	for _, object in accessory:GetDescendants() do
		if object:IsA("BasePart") then
			object.Anchored = false
			object.Massless = true
			object.CanCollide = false
			object.CanQuery = false
			object.CanTouch = false
		end
	end
	-- 이름이 같은 Attachment 끼리 맞춰 붙임. 클라이언트에서 넣은 Accessory 는 저절로 붙지 않을 수 있어서 직접 함
	local own = handle:FindFirstChildWhichIsA("Attachment")
	local body: BasePart? = nil
	local target: Attachment? = nil
	if own then
		for _, part in character:GetChildren() do
			local match = if part:IsA("BasePart") then part:FindFirstChild(own.Name) else nil
			if match and match:IsA("Attachment") then
				body, target = part :: BasePart, match
				break
			end
		end
	end
	if not (own and body and target) then
		accessory:Destroy()
		warn("[ClothingView] 3D 옷의 Attachment 와 이름이 같은 것이 몸에 없습니다: " .. model:GetFullName())
		return
	end
	local old = handle:FindFirstChild("AccessoryWeld")
	if old then
		old:Destroy()
	end
	handle.CFrame = body.CFrame * target.CFrame * own.CFrame:Inverse()
	local weld = Instance.new("Weld")
	weld.Name = "AccessoryWeld"
	weld.Part0 = handle
	weld.Part1 = body
	weld.C0 = own.CFrame
	weld.C1 = target.CFrame
	weld.Parent = handle
	accessory.Parent = character
	table.insert(look.Accessories, accessory)
end

-- 아바타의 액세서리를 숨기거나 다시 보여 줌. hidden: 숨길 종류의 이름
local function hideAccessories(character: Model, hidden: { [string]: boolean })
	for _, accessory in character:GetChildren() do
		local handle = if accessory:IsA("Accessory") and not accessory:GetAttribute("IsWorn") then accessory:FindFirstChild("Handle") else nil
		if handle and handle:IsA("BasePart") then
			local original = handle:GetAttribute("OwnTransparency")
			if hidden[(accessory :: Accessory).AccessoryType.Name] then
				if original == nil then
					handle:SetAttribute("OwnTransparency", handle.Transparency)
				end
				handle.Transparency = 1
			elseif original ~= nil then
				handle.Transparency = original
				handle:SetAttribute("OwnTransparency", nil)
			end
		end
	end
end

local function clear(player: Player)
	local look = looks[player]
	if not look then
		return
	end
	looks[player] = nil
	if look.Folder then
		look.Folder:Destroy()
	end
	for _, accessory in look.Accessories do
		accessory:Destroy()
	end
	for _, restore in look.Restores do
		restore()
	end
	hideAccessories(look.Character, {})
end

-- 지금 그릴 꾸미기 옷. 칸 → 세트 Id 또는 "Hide"
local function getStyle(player: Player, character: Model): { [string]: string }
	if not (character:FindFirstChild("UpperTorso") and GearMeshes.IsReady("Style")) then
		return {}
	end
	return StyleCatalog.GetLook(player)
end

-- 묶음마다 겉에 보이는 옷의 Id. 꾸미기 옷이 대신하는 칸은 뺌
local function getVisible(player: Player, style: { [string]: string }): { string }
	local replaced: { [string]: boolean } = {}
	for _, slot in StyleCatalog.Slots do
		for _, slotId in if style[slot.Id] then slot.Replaces else {} do
			replaced[slotId] = true
		end
	end
	local ids = {}
	for _, layer in LAYERS do
		for _, slotId in if replaced[layer[1]] then {} else layer do
			local id = Inventory.GetEquipped(player, slotId)
			if Inventory.Items[id] then
				table.insert(ids, id)
				break
			end
		end
	end
	return ids
end

-- 꾸미기 창에서 머리·눈·입을 고르는 동안(속성 StylePick)에는 그것을 가리는 것을 그리지 않음. 내 화면의 내 캐릭터만이고, 입은 것은 그대로
-- Style: 감출 꾸미기 칸(그 칸의 일반 장비도 함께), Gear: 더 감출 일반 장비의 종류
local PICK_HIDES: { [string]: { Style: string, Gear: string? } } = {
	Hair = { Style = "Hat" },
	Eyes = { Style = "Face" }, -- 안경, 고글
	Mouth = { Style = "Face", Gear = "Neck" }, -- 마스크와, 입까지 올라오는 넥워머·목도리
}
local function isBalaclava(id: string): boolean -- 머리카락까지 다 덮는 것
	if string.match(id, "^%a+") == "Face" then
		for _, model in ClothingShapes.GetModels(Inventory.Items[id], "Face") do
			if string.match(model.Name, "^Balaclava") then
				return true
			end
		end
	end
	return false
end
local function getPickView(part: string, style: { [string]: string }, player: Player): ({ string }, { [string]: string })
	local hides = PICK_HIDES[part]
	local shown = table.clone(style)
	if hides then
		shown[hides.Style] = "Hide"
	end
	local ids = {}
	for _, id in getVisible(player, shown) do
		if not (hides and string.match(id, "^%a+") == hides.Gear) and not (part == "Hair" and isBalaclava(id)) then
			table.insert(ids, id)
		end
	end
	return ids, shown
end

-- 지금 모습을 나타내는 글자. 옷이나 몸이 바뀌면 달라져서 다시 그림 (아바타의 몸과 액세서리는 나중에 도착하기도 함)
local function getKey(character: Model, ids: { string }, style: { [string]: string }, gender: string): string
	local count, total = 0, Vector3.zero
	for _, object in character:GetChildren() do
		if object:IsA("BasePart") then
			count += 1
			total += object.Size
		elseif object:IsA("Accessory") and not object:GetAttribute("IsWorn") and object:FindFirstChild("Handle") then
			count += 100
		end
	end
	local styles = {}
	for _, slot in StyleCatalog.Slots do
		table.insert(styles, style[slot.Id] or "")
	end
	local head = character:FindFirstChild("Head")
	local skin = if head and head:IsA("BasePart") then head.Color:ToHex() else "" -- 피부색은 늦게 정해지기도 함
	return skin .. gender .. tostring(GearMeshes.IsReady("Style")) .. string.format("|%s|%s|%s|%d|%.2f,%.2f,%.2f", table.concat(ids, ","), table.concat(styles, ","), tostring(GearMeshes.IsReady()), count, total.X, total.Y, total.Z)
end

-- 꾸미기 옷이 덮어서 숨길 몸의 부위와, 칸마다 숨길 아바타의 액세서리
local STYLE_HIDES: { [string]: { string } } = { Hat = { "Hat" }, Face = HIDES.Face, Neck = HIDES.Neck, Top = TOPS, Bottom = BOTTOMS, Bag = { "Back" }, Wings = { "Back" }, Shoes = HIDES.Shoes }
local LOWER_ARMS, LOWER_LEGS = { "LeftLowerArm", "RightLowerArm" }, { "LeftLowerLeg", "RightLowerLeg" }
local UPPER_LEGS, FEET = { "LeftUpperLeg", "RightUpperLeg" }, { "LeftFoot", "RightFoot" }

-- 날개: 몸에 맞춰 늘이지 않고 등에 붙임. 퍼덕이는 것은 아래의 PreRender 에서
local function addWings(character: Model, setId: string, folder: Model, look: Look)
	local body = character:FindFirstChild("UpperTorso")
	if not (body and body:IsA("BasePart")) then
		return
	end
	look.Wings = {}
	local root = WingOffset + Vector3.new(0, 0, body.Size.Z / 2)
	for _, name in StyleCatalog.GetModels(setId, "Wings") do
		local part, place = GearMeshes.MakeStyle(name, setId, Vector3.one)
		part.Name = "Cloth"
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1, weld.C0 = body, part, CFrame.new(root) * place
		weld.Parent = part
		part.CFrame = body.CFrame * weld.C0
		part.Parent = folder
		table.insert(look.Wings :: any, { Weld = weld, Side = if string.find(name, "_Left", 1, true) then -1 else 1, Offset = place, Root = root })
	end
end

-- 꾸미기 옷을 그림. hasPants: 일반 바지가 보이는지, hasLongSleeve: 일반 윗옷의 소매가 아래팔을 덮는지. 모자가 머리카락을 숨기는지를 돌려줌
local function drawStyle(character: Model, style: { [string]: string }, folder: Model, look: Look, hidden: { [string]: boolean }, hasPants: boolean, hasLongSleeve: boolean): boolean
	local worn: { [string]: string } = {}
	for slotId, setId in style do
		if setId ~= "Hide" and slotId ~= "Hair" and StyleCatalog.Has(setId, slotId) then -- 헤어는 drawHead 가 그림
			worn[slotId] = setId
		end
	end
	local isLong = hasPants or (worn.Bottom ~= nil and not StyleCatalog.IsSkirt(worn.Bottom)) -- 긴 바지: 스타킹과 부츠의 목이 안에 들어감
	if hasLongSleeve or (worn.Top and not StyleCatalog.IsShortSleeve(worn.Top)) then
		worn.Arms = nil :: any -- 소매 안에 들어감
	end
	if isLong then
		worn.Legs = nil :: any
	end
	for slotId, setId in worn do
		for _, name in STYLE_HIDES[slotId] or {} do
			hidden[name] = true
		end
		if slotId == "Wings" then
			addWings(character, setId, folder, look)
		elseif slotId == "Aura" then
			AuraView.Attach(character, folder, setId)
		end
		for _, name in if slotId == "Wings" then {} else StyleCatalog.GetModels(setId, slotId) do
			if not (isLong and slotId == "Shoes" and string.find(name, "LowerLeg_", 1, true)) then
				addMesh(character, { Name = name, Color = Color3.new(1, 1, 1), Material = Enum.Material.SmoothPlastic, Grow = 1 }, folder, setId, slotId == "Bottom")
			end
		end
	end
	local shape, hips = StyleCatalog.GetSkirt(worn.Bottom), character:FindFirstChild("LowerTorso")
	if shape and hips and hips:IsA("BasePart") then
		local skirt: SkirtView = { Shape = shape, Body = hips, Ratio = hips.Size / STANDARD.LowerTorso, Pieces = {}, X = 1, Z = 1 }
		for _, part in folder:GetChildren() do
			local weld = part:FindFirstChildOfClass("Weld")
			if part:IsA("BasePart") and part:GetAttribute("IsBottom") and weld and weld.Part0 == hips then
				table.insert(skirt.Pieces, { Part = part, Weld = weld, Size = part.Size, Offset = weld.C0 }) -- 허리띠와 사슬도 치마와 함께
			end
		end
		look.Skirt = skirt
	end
	if worn.Top then
		hideBody(character, if StyleCatalog.IsShortSleeve(worn.Top) then COVERS.ShortTops else COVERS.Tops, look)
	end
	if worn.Arms then
		hideBody(character, LOWER_ARMS, look)
	end
	if worn.Bottom then
		hideBody(character, if isLong then COVERS.Bottoms else { "LowerTorso" }, look)
	end
	if worn.Legs then
		hideBody(character, LOWER_LEGS, look)
		if StyleCatalog.CoversLegs(worn.Legs) then
			hideBody(character, UPPER_LEGS, look)
		end
	end
	if worn.Shoes then
		hideBody(character, FEET, look)
	end
	local hidesHair = StyleCatalog.HidesHair(worn.Hat)
	hidden.Hair = hidden.Hair or hidesHair
	return hidesHair
end

local function draw(player: Player, character: Model, ids: { string }, style: { [string]: string }, key: string)
	clear(player)
	local folder = Instance.new("Model")
	folder.Name = "Clothes"
	local look: Look = { Character = character, Key = key, Folder = folder, Accessories = {}, Restores = {}, Covered = {} }
	looks[player] = look
	local hidden: { [string]: boolean } = {}
	local isR15 = character:FindFirstChild("UpperTorso") ~= nil
	local hasNewHead = canDrawHead(character)
	local chestPad = 0
	-- 윗옷은 골반까지 덮으므로, 입고 있으면 바지의 허리 부분은 그리지 않음
	-- 모자를 썼으면 바라클라바는 모자 아래까지만 있는 모양으로 (모자를 뚫고 나오지 않게). 후드는 안이 넓고 이마가 보여서 전체 모양 그대로
	-- 목도리나 넥워머를 하면 옷의 목 깃은 그리지 않음 (셔츠 깃은 그대로) (뚫고 나오지 않게)
	-- 꾸미기 윗옷도 같지만, 허리가 드러나는 짧은 것이면 허리 부분을 그림
	local styleTop = if style.Top and style.Top ~= "Hide" and StyleCatalog.Has(style.Top, "Top") then style.Top else nil
	local hasTop, hasHat, hasNeck = styleTop ~= nil and not StyleCatalog.IsCropped(styleTop), false, false
	local hasPants, hasLongSleeve = false, false
	local isHood, coversHead = false, false -- 후드를 썼는지, 바라클라바가 머리를 다 덮는지
	for _, id in ids do
		hasHat = hasHat or string.match(id, "^%a+") == "Hat"
		hasNeck = hasNeck or string.match(id, "^%a+") == "Neck"
		hasTop = hasTop or COVER_OF[string.match(id, "^%a+") :: string] == COVERS.Tops
		hasPants = hasPants or COVER_OF[string.match(id, "^%a+") :: string] == COVERS.Bottoms
	end
	for _, id in ids do
		local item = Inventory.Items[id]
		local kind = string.match(id, "^%a+") :: string
		for _, name in HIDES[kind] or {} do
			hidden[name] = true
		end
		if kind == "Coat" or kind == "Jumper" or kind == "Shirt" then
			chestPad = ClothingShapes.GetPad(kind, item.Tier)
		end
		local worn = if isR15 then findModels(id) else {}
		for _, model in worn do
			wearModel(character, model, look)
		end
		local regions, color, material = ClothingShapes.GetPaint(item, kind)
		if #worn == 0 and regions and isR15 and GearMeshes.IsReady() then
			local info = PAINTED[kind]
			addMesh(character, { Name = info[1], Color = color, Material = material, Grow = info[2] }, folder)
			hideBody(character, regions, look)
		elseif #worn == 0 and regions and isR15 then
			for _, region in regions do
				coverPart(character, region, color, material, folder)
			end
		elseif #worn == 0 and not regions and GearMeshes.IsReady() then
			local hasLowerSleeve = false -- 반소매면 아래팔은 그대로 보임
			local models = ClothingShapes.GetModels(item, kind)
			local faceFit = if kind == "Face" and hasNewHead then getFaceFit(models) else nil
			for _, model in models do
				hasLowerSleeve = hasLowerSleeve or string.find(model.Name, "_LowerArm_", 1, true) ~= nil
				isHood = isHood or model.Name == "Hood_Head_Main"
				coversHead = coversHead or model.Name == "Balaclava_Head_Main"
				if faceFit then
					model.Drop, model.Squash = faceFit[1], faceFit[2]
				end
				if hasHat and not isHood and model.Name == "Balaclava_Head_Main" then
					model.Name = "BalaclavaLow_Head_Main"
				end
				local isCollar = string.match(model.Name, "^Turtle") or (string.match(model.Name, "Collar_") and not string.match(model.Name, "^Shirt"))
				if not (hasTop and string.match(model.Name, "^Waist")) and not (hasNeck and isCollar) then
					addMesh(character, model, folder)
				end
			end
			if isR15 and COVER_OF[kind] then
				local isShort = COVER_OF[kind] == COVERS.Tops and not hasLowerSleeve
				hasLongSleeve = hasLongSleeve or (COVER_OF[kind] == COVERS.Tops and hasLowerSleeve)
				hideBody(character, if isShort then COVERS.ShortTops else COVER_OF[kind], look)
			end
		elseif #worn == 0 then
			for _, piece in ClothingShapes.Build(item, kind, chestPad) do
				addPiece(character, piece, folder)
			end
		end
	end
	if next(style) and drawStyle(character, style, folder, look, hidden, hasPants, hasLongSleeve) then
		hasHat = true
		coversHead = coversHead or StyleCatalog.CoversHair(style.Hat)
	end
	if isR15 and GearMeshes.IsReady() then
		drawBody(character, folder, look)
	end
	-- 모자를 쓰면 아바타의 머리카락을 숨기므로, 대머리로 보이지 않게 모자 아래의 머리카락을 그림
	if hasNewHead then
		for _, name in HEAD_ITEMS do
			hidden[name] = true
		end
		drawHead(player, character, folder, look, style.Hair, hasHat, isHood, coversHead)
	elseif hasHat and not coversHead and GearMeshes.IsReady() then
		addMesh(character, ClothingShapes.GetHair(player.UserId, isHood), folder)
	end
	hideAccessories(character, hidden)
	folder.Parent = character
end

local function update(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	if not (character and character.Parent and root and root:IsA("BasePart") and camera) then
		clear(player)
		return
	end
	local look = looks[player]
	local limit = if look then HIDE_DISTANCE else SHOW_DISTANCE
	if player ~= Players.LocalPlayer and (root.Position - camera.CFrame.Position).Magnitude > limit then
		clear(player)
		return
	end
	local style = getStyle(player, character)
	local ids = getVisible(player, style)
	local part = if player == Players.LocalPlayer then player:GetAttribute("StylePick") else nil
	if part then
		ids, style = getPickView(part, style, player)
	end
	local key = getKey(character, ids, style, StyleCatalog.GetGender(player) .. StyleCatalog.GetPickedFace(player).Id .. StyleCatalog.GetPickedMouth(player).Id .. table.concat({ StyleCatalog.GetFreeHair(player) }, "") .. tostring(LowSpec.IsOn()))
	if not look or look.Character ~= character or look.Key ~= key then
		draw(player, character, ids, style, key)
	end
end

-- 다리가 치마를 뚫고 나오지 않게: 걸을 때 허벅지가 앞뒤로 움직이는 각도를 줄이고, 남은 만큼은 치마를 조금 넓힘
-- 앞뒤(Z)는 걸을 때마다 바뀌고, 좌우(X)는 다리가 벌어진 만큼
local SKIRT_ROUND = 2.4 -- 치마를 위에서 본 모양: 2 는 타원, 클수록 네모남 (style_shapes.py 의 skirt)
local SKIRT_LIMIT = 1.2 -- 가장 넓어지는 배율. 더 키우면 허리에 틈이 보임 (의자에 앉으면 무릎이 앞으로 나오는 것이 자연스러움)
local SKIRT_LEGS = { "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg" }
local STEP_ANGLE = math.rad(20) -- 치마를 입었을 때 허벅지가 움직이는 가장 큰 각도
local THIGH = 1.17 -- 다리의 폭에 견준, 스타킹과 반바지까지 입은 허벅지의 굵기
local function fitSkirt(skirt: SkirtView, character: Model)
	local shape, ratio = skirt.Shape, skirt.Ratio
	local top = StyleCatalog.SkirtTop
	local length = (top - shape.Low) * StyleCatalog.SkirtLength
	local spots: { { number } } = {} -- 허벅지 둘레의 점마다 { 치마 폭에 견준 좌우, 치마 두께에 견준 앞뒤 }
	local needX = 1
	for _, name in SKIRT_LEGS do
		local leg = character:FindFirstChild(name)
		if leg and leg:IsA("BasePart") then
			local place = skirt.Body.CFrame:ToObjectSpace(leg.CFrame)
			for along = if string.find(name, "Lower") then 0.1 else -0.5, 0.5, 0.1 do -- 종아리는 굽힌 무릎이 되는 윗부분만
				for turn = 0, 7 do
					local angle = turn * math.pi / 4
					local at = place * (leg.Size * Vector3.new(math.cos(angle) * THIGH / 2, along, math.sin(angle) * THIGH / 2)) / ratio
					local down = (top - at.Y) / length
					if down > 0.15 and down < 1.06 then -- 치마 안에 있는 곳만
						local wide = math.min(down, 1) ^ 0.85
						local x = math.abs(at.X) / (1.05 + (shape.X - 1.05) * wide - 0.07)
						needX = math.max(needX, x / 0.88)
						table.insert(spots, { x, math.abs(at.Z) / (0.63 + (shape.Z - 0.63) * wide - 0.07) })
					end
				end
			end
		end
	end
	needX = math.min(needX, SKIRT_LIMIT)
	local needZ = 1
	for _, spot in spots do
		local left = 1 - math.min(spot[1] / needX, 0.95) ^ SKIRT_ROUND
		needZ = math.max(needZ, spot[2] / left ^ (1 / SKIRT_ROUND))
	end
	needZ = math.min(needZ, SKIRT_LIMIT)
	-- 넓어질 때는 바로, 좁아질 때는 천천히 (천이 떨어지듯이)
	local x = if needX > skirt.X then needX else skirt.X + (needX - skirt.X) * 0.12
	local z = if needZ > skirt.Z then needZ else skirt.Z + (needZ - skirt.Z) * 0.12
	if math.abs(x - skirt.X) < 0.004 and math.abs(z - skirt.Z) < 0.004 then
		return
	end
	skirt.X, skirt.Z = x, z
	for _, piece in skirt.Pieces do
		local turned = piece.Offset.Rotation:Inverse() * Vector3.new(x, 1, z) -- 모델이 돌아가 있어도 몸의 좌우와 앞뒤로 늘어나게
		piece.Part.Size = piece.Size * Vector3.new(math.abs(turned.X), math.abs(turned.Y), math.abs(turned.Z))
		piece.Weld.C0 = CFrame.new(piece.Offset.Position * Vector3.new(x, 1, z)) * piece.Offset.Rotation
	end
end
-- 애니메이션이 정한 허벅지의 각도를 STEP_ANGLE 안으로 부드럽게 줄임 (Transform 은 애니메이션이 매 프레임 새로 정함)
RunService.Stepped:Connect(function()
	for player, look in looks do
		if look.Skirt and (player:GetAttribute("Resting") or "") == "" then
			for _, side in { "Left", "Right" } do
				local leg = look.Character:FindFirstChild(side .. "UpperLeg")
				local hip = leg and leg:FindFirstChild(side .. "Hip") :: any
				if hip and (hip:IsA("Motor6D") or hip:IsA("AnimationConstraint")) then
					local axis, angle = hip.Transform:ToAxisAngle()
					if angle > 0.01 then
						hip.Transform = CFrame.fromAxisAngle(axis, STEP_ANGLE * math.tanh(angle / STEP_ANGLE)) + hip.Transform.Position
					end
				end
			end
		end
	end
end)
-- 날개가 퍼덕이는 빠르기와 각도: { 가만히 있을 때, 달리거나 떨어질 때 }
local FLAP_SPEED, FLAP_ANGLE = { 1.6, 7 }, { math.rad(7), math.rad(16) }
RunService.PreRender:Connect(function(deltaTime)
	for player, look in looks do
		local root = if look.Wings then look.Character:FindFirstChild("HumanoidRootPart") else nil
		if look.Wings and root and root:IsA("BasePart") then
			local target = math.clamp(root.AssemblyLinearVelocity.Magnitude / 16, 0, 1)
			local power = (look.Power or 0) + (target - (look.Power or 0)) * math.min(1, deltaTime * 3)
			look.Power = power
			look.Flap = (look.Flap or player.UserId % 7) + deltaTime * (FLAP_SPEED[1] + (FLAP_SPEED[2] - FLAP_SPEED[1]) * power)
			local angle = math.sin(look.Flap :: number) * (FLAP_ANGLE[1] + (FLAP_ANGLE[2] - FLAP_ANGLE[1]) * power)
			for _, wing in look.Wings do
				wing.Weld.C0 = CFrame.new(wing.Root) * CFrame.Angles(0, angle * wing.Side, 0) * wing.Offset
			end
		end
		local skirt = look.Skirt
		if skirt and skirt.Body.Parent then
			fitSkirt(skirt, look.Character)
		end
	end
end)

-- 옷이나 꾸미기 속성이 바뀌면 다음 확인을 기다리지 않고 바로 다시 그림. 한꺼번에 여러 개가 바뀌어도 한 번만
local waiting: { [Player]: boolean } = {}
local function watch(player: Player)
	player.AttributeChanged:Connect(function(name)
		if waiting[player] or not (string.find(name, "Style", 1, true) or string.find(name, "^Equip_") or name == "Gender") then
			return
		end
		waiting[player] = true
		task.defer(function()
			waiting[player] = nil
			if player.Parent then
				update(player)
			end
		end)
	end)
end
Players.PlayerAdded:Connect(watch)
for _, player in Players:GetPlayers() do
	watch(player)
end

Players.PlayerRemoving:Connect(clear)
while true do
	for _, player in Players:GetPlayers() do
		update(player)
	end
	task.wait(CHECK_SECONDS)
end
