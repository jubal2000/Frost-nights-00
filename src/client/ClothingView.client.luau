-- StarterPlayer -> StarterPlayerScripts -> ClothingView (LocalScript)
-- 로컬 파일: src/client/ClothingView.client.luau
--
-- 입은 옷을 캐릭터의 몸에 그림. 모든 플레이어의 속성 "Equip_칸이름" 을 읽어 내 화면에만 만듦 (능력치와 판정은 그대로)
--   겹쳐 입는 것은 가장 겉의 옷만: 외투 > 점퍼 > 셔츠, 겉 바지 > 바지, 신발 > 양말
--   모양은 Blender 로 만든 모델(GearMeshes). 아직 Studio 로 가져오지 않았으면 ClothingShapes 의 네모 조각
--   ReplicatedStorage 의 ClothingModels 폴더에 옷의 Id 로 이름 지은 3D 옷(Accessory)이 있으면 그것을 대신 입힘
--   장갑·신발·양말은 모델 없이 손과 발의 모양을 본떠 얇게 덧씌움 (옛 몸 R6 는 손발이 따로 없어서 네모 조각)
--   아바타가 원래 하고 있던 모자·머리카락·입체 옷 가운데 겹치는 것은 숨겼다가 벗으면 다시 보여 줌
--   모자를 쓰면 숨긴 머리카락 대신 모자 아래로 보이는 머리카락을 그림 (바라클라바를 쓰면 안 그림)
--
-- 3D 옷 넣기 (R15 몸에서만): Studio 의 ReplicatedStorage → ClothingModels 에 Accessory 를 넣고 옷의 Id 로 이름을 지음
--   Coat = 외투 전부, Coat3 = 외투 3등급 전부, Coat32 = 외투 3등급의 두 번째 옷
--   신발이나 장갑처럼 왼쪽과 오른쪽이 나뉘면 그 이름의 Folder 안에 Accessory 를 여러 개 넣음

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local GearMeshes = require(ReplicatedStorage:WaitForChild("GearMeshes"))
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

type Look = { Character: Model, Key: string, Folder: Model?, Accessories: { Accessory }, Restores: { () -> () } } -- Restores: 벗을 때 몸의 원래 모습으로 되돌리는 함수들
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
local function getLegRoom(character: Model): (number, number)
	local width, depth = 0, 0
	for _, side in { "Left", "Right" } do
		local leg = character:FindFirstChild(side .. "UpperLeg")
		local lower = character:FindFirstChild("LowerTorso")
		local inTorso = lower and lower:FindFirstChild(side .. "HipRigAttachment")
		local inLeg = leg and leg:FindFirstChild(side .. "HipRigAttachment")
		if leg and leg:IsA("BasePart") and inTorso and inTorso:IsA("Attachment") and inLeg and inLeg:IsA("Attachment") then
			local center = inTorso.Position - inLeg.Position
			-- 1.14: 가장 두꺼운 바지의 굵기. 1.05 와 0.6: 모델에서 윗옷의 폭과 두께의 절반
			width = math.max(width, (math.abs(center.X) + leg.Size.X / 2 * 1.14) / 1.05)
			depth = math.max(depth, (math.abs(center.Z) + leg.Size.Z / 2 * 1.14) / 0.6)
		end
	end
	return width, depth
end

-- Blender 로 만든 모델 하나를 몸에 붙임. 팔다리의 모델은 왼쪽과 오른쪽에 하나씩
local function addMesh(character: Model, model: ClothingShapes.Model, folder: Model)
	local region = string.match(model.Name, "_(%a+)_") :: string
	local isMiddle = region == "Head" or region == "UpperTorso" or region == "LowerTorso"
	for _, side in if isMiddle then { "" } else { "Left", "Right" } do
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
			elseif region == "UpperTorso" then
				local width, depth = getLegRoom(character)
				ratio = Vector3.new(math.clamp(width, ratio.X, ratio.X * 1.35), ratio.Y, math.clamp(depth, ratio.Z, ratio.Z * 1.35))
			end
			local sleeve = if string.find(model.Name, "Cuff", 1, true) then nil else SLEEVES[region] -- 소매 끝의 단은 손목 자리 그대로
			if sleeve then
				height += sleeve[2] * (1 - sleeve[1]) * ratio.Y
				ratio *= Vector3.new(1, sleeve[1], 1)
			end
			local scale = ratio * Vector3.new(model.Grow, 1, model.Grow)
			local part, place = GearMeshes.Make(model.Name, scale, model.Color, model.Material)
			part.Name = "Cloth"
			if side == "Left" and string.match(model.Name, "^Side") then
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
local COVERS = { Tops = { "UpperTorso", "LowerTorso", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm" }, ShortTops = { "UpperTorso", "LowerTorso", "LeftUpperArm", "RightUpperArm" }, Bottoms = { "LowerTorso", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg" } }
local COVER_OF: { [string]: { string } } = { Coat = COVERS.Tops, Jumper = COVERS.Tops, Shirt = COVERS.Tops, OuterPants = COVERS.Bottoms, Pants = COVERS.Bottoms }
local function hideBody(character: Model, regions: { string }, look: Look)
	for _, region in regions do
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

-- 묶음마다 겉에 보이는 옷의 Id
local function getVisible(player: Player): { string }
	local ids = {}
	for _, layer in LAYERS do
		for _, slotId in layer do
			local id = Inventory.GetEquipped(player, slotId)
			if Inventory.Items[id] then
				table.insert(ids, id)
				break
			end
		end
	end
	return ids
end

-- 지금 모습을 나타내는 글자. 옷이나 몸이 바뀌면 달라져서 다시 그림 (아바타의 몸과 액세서리는 나중에 도착하기도 함)
local function getKey(character: Model, ids: { string }): string
	local count, total = 0, Vector3.zero
	for _, object in character:GetChildren() do
		if object:IsA("BasePart") then
			count += 1
			total += object.Size
		elseif object:IsA("Accessory") and not object:GetAttribute("IsWorn") and object:FindFirstChild("Handle") then
			count += 100
		end
	end
	return string.format("%s|%s|%d|%.2f,%.2f,%.2f", table.concat(ids, ","), tostring(GearMeshes.IsReady()), count, total.X, total.Y, total.Z)
end

local function draw(player: Player, character: Model, ids: { string }, key: string)
	clear(player)
	local folder = Instance.new("Model")
	folder.Name = "Clothes"
	local look: Look = { Character = character, Key = key, Folder = folder, Accessories = {}, Restores = {} }
	looks[player] = look
	local hidden: { [string]: boolean } = {}
	local isR15 = character:FindFirstChild("UpperTorso") ~= nil
	local chestPad = 0
	-- 윗옷은 골반까지 덮으므로, 입고 있으면 바지의 허리 부분은 그리지 않음
	-- 모자를 썼으면 바라클라바는 모자 아래까지만 있는 모양으로 (모자를 뚫고 나오지 않게). 후드는 안이 넓고 이마가 보여서 전체 모양 그대로
	-- 목도리나 넥워머를 하면 옷의 목 깃은 그리지 않음 (셔츠 깃은 그대로) (뚫고 나오지 않게)
	local hasTop, hasHat, hasNeck = false, false, false
	local isHood, coversHead = false, false -- 후드를 썼는지, 바라클라바가 머리를 다 덮는지
	for _, id in ids do
		hasHat = hasHat or string.match(id, "^%a+") == "Hat"
		hasNeck = hasNeck or string.match(id, "^%a+") == "Neck"
		hasTop = hasTop or COVER_OF[string.match(id, "^%a+") :: string] == COVERS.Tops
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
		if #worn == 0 and regions and isR15 then
			for _, region in regions do
				coverPart(character, region, color, material, folder)
			end
		elseif #worn == 0 and not regions and GearMeshes.IsReady() then
			local hasLowerSleeve = false -- 반소매면 아래팔은 그대로 보임
			for _, model in ClothingShapes.GetModels(item, kind) do
				hasLowerSleeve = hasLowerSleeve or string.find(model.Name, "_LowerArm_", 1, true) ~= nil
				isHood = isHood or model.Name == "Hood_Head_Main"
				coversHead = coversHead or model.Name == "Balaclava_Head_Main"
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
				hideBody(character, if isShort then COVERS.ShortTops else COVER_OF[kind], look)
			end
		elseif #worn == 0 then
			for _, piece in ClothingShapes.Build(item, kind, chestPad) do
				addPiece(character, piece, folder)
			end
		end
	end
	-- 모자를 쓰면 아바타의 머리카락을 숨기므로, 대머리로 보이지 않게 모자 아래의 머리카락을 그림
	if hasHat and not coversHead and GearMeshes.IsReady() then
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
	local ids = getVisible(player)
	local key = getKey(character, ids)
	if not look or look.Character ~= character or look.Key ~= key then
		draw(player, character, ids, key)
	end
end

Players.PlayerRemoving:Connect(clear)
while true do
	for _, player in Players:GetPlayers() do
		update(player)
	end
	task.wait(CHECK_SECONDS)
end
