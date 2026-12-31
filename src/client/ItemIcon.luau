-- StarterPlayer -> StarterPlayerScripts -> ItemIcon (ModuleScript)
-- 로컬 파일: src/client/ItemIcon.luau
--
-- 아이템 그림 그리기. 위에서부터 있는 것을 씀
--   1. ItemImages 에 직접 적은 이미지
--   2. 모델을 그린 PNG (IconSheets. tools/make_item_icons.py 가 만들고 올림. 한 장에 여러 아이템이 있어서 자기 칸만 보여 줌)
--   3. 아직 올리지 않았거나 불러오지 못했으면(검수 중 등) Blender 로 만든 3D 모델을 그 자리에서 그림
--   4. 모델도 Studio 로 가져오지 않았으면 이모지
--   이미지는 label 안의 ImageLabel "Picture", 모델은 ViewportFrame "Model" 로 그리고, 색과 투명도는 label 의 글자색을 따름 (검은색이면 그림자 모양)
--   모델은 아이템 묶음(FrostItems)과 옷·장비 묶음(FrostGear)에서 꺼냄. 옷은 표준 몸에 입힌 모습으로 조립함

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local EquipmentSlots = require(ReplicatedStorage:WaitForChild("EquipmentSlots"))
local GearMeshes = require(ReplicatedStorage:WaitForChild("GearMeshes"))
local ItemImages = require(ReplicatedStorage:WaitForChild("ItemImages"))
local ItemLooks = require(ReplicatedStorage:WaitForChild("ItemLooks"))
local ClothingShapes = require(script.Parent:WaitForChild("ClothingShapes"))
local IconBounds = require(script.Parent:WaitForChild("IconBounds"))
local IconSheets = require(script.Parent:WaitForChild("IconSheets"))

local ItemIcon = {}

type Shown = { Image: string?, Corner: Vector2?, Emoji: string, Id: string, Count: number }
local shown: { [TextLabel]: Shown } = {} -- 그림을 보여 주고 있는 글자들. 없어지면(Destroying) 뺌
local states: { [string]: string } = {} -- 이미지마다 "Loading"(불러오는 중), "Ready"(보여 줄 수 있음), "Failed"

-- 아이템의 이미지 주소. 자기 번호가 없으면 Id 끝의 숫자를 하나씩 떼면서 찾음 (Coat32 → Coat3 → Coat). 없으면 nil
local function findImage(id: string): string?
	local key = id
	while key ~= "" do
		local number = ItemImages[key]
		if number and number ~= 0 then
			return "rbxassetid://" .. string.format("%d", number)
		end
		local shorter = string.match(key, "^(.*)%d$")
		if not shorter then
			return nil
		end
		key = shorter
	end
	return nil
end

-- 그릴 아이템의 Id. 등급까지만 적힌 제작 목록의 옷("Coat3")은 그 등급의 첫 번째 옷, 장비 창의 빈칸은 EMPTY_SLOTS 의 모양
local EMPTY_SLOTS: { [string]: string } = {
	Hat = "Hat11", Face = "Face22", Neck = "Neck11", Coat = "Coat32", Jumper = "Jumper11", Shirt = "Shirt11", OuterPants = "OuterPants11", Pants = "Pants11",
	Gear = "Axe", Gear4 = "Pistol", Back = "Backpack", Waist = "PouchBelt",
}
local function strip(id: string): string
	return (string.gsub(id, "%d+$", ""))
end
local function resolve(id: string): string
	if id == "" or Inventory.Items[id] then
		return id
	elseif Inventory.Items[id .. "1"] then
		return id .. "1"
	end
	return EMPTY_SLOTS[id] or EMPTY_SLOTS[strip(id)] or strip(id)
end

-- 모델을 그린 PNG 에서 찾음: 그 장의 이미지 주소와 자기 칸의 왼쪽 위 (픽셀). 아직 올리지 않았으면 nil
local function findSheet(id: string, count: number): (string?, Vector2?)
	local key = resolve(id)
	local item = Inventory.Items[key]
	key = if item and item.Look then item.Look else key -- 수제 옷은 성능이 달라도 그림이 같음
	local place = IconSheets.Icons[ItemLooks.GetIcon(key, count)] or IconSheets.Icons[key .. "11"] -- "11": 장갑, 양말, 신발의 빈칸
	local number = if place then IconSheets.Sheets[place[1]] else nil
	if not place or not number or number == 0 then
		return nil, nil
	end
	return "rbxassetid://" .. string.format("%d", number), Vector2.new(place[2], place[3])
end

-- ==== 모델로 그리기 ====
type Piece = { Name: string, Scale: Vector3, Color: Color3, Material: Enum.Material, Offset: CFrame }

-- 옷을 조립할 표준 몸에서 부위의 가운데 (윗몸통이 0). 팔과 다리는 오른쪽 자리이고 왼쪽은 X 를 뒤집음
local REGIONS: { [string]: Vector3 } = {
	Head = Vector3.new(0, 1.4, 0), UpperTorso = Vector3.zero, LowerTorso = Vector3.new(0, -1, 0),
	UpperArm = Vector3.new(1.42, 0.17, 0), LowerArm = Vector3.new(1.42, -0.42, 0),
	UpperLeg = Vector3.new(0.5, -1.62, 0), LowerLeg = Vector3.new(0.5, -2.4, 0),
}
local ARM_SCALE = Vector3.new(0.85, 1, 0.85)

local FIELD_OF_VIEW = 15 -- 좁을수록 멀리서 본 것처럼 반듯함
local CLOTHES_VIEW = CFrame.Angles(math.rad(8), 0, 0) * CFrame.Angles(0, math.rad(200), 0) -- 앞(-Z)에서 살짝 옆으로

-- 모양마다 보여 주는 각도. 아이템은 비스듬히 위에서, 손에 드는 장비는 옆에서 (각도는 tools/make_icon_bounds.py 에서 정함)
local function getView(shape: string): CFrame
	local angles = IconBounds.Views[IconBounds.Kinds[shape] or "Item"]
	return CFrame.Angles(math.rad(angles[1]), 0, 0) * CFrame.Angles(0, 0, math.rad(angles[2])) * CFrame.Angles(0, math.rad(angles[3]), 0)
end

local function addPieces(pieces: { Piece }, shape: string, tint: Color3?, id: string?)
	for _, name in GearMeshes.GetNames(shape) do
		local color, material = ItemLooks.GetLook(name, id)
		local role = string.match(name, "_(%a+)$")
		if tint and (role == "Main" or role == "Blanket") then
			color = tint
		end
		table.insert(pieces, { Name = name, Scale = Vector3.one, Color = color, Material = material, Offset = CFrame.new() })
	end
end

-- 아이템을 그릴 모델 조각들과, 카메라(+Z)를 보게 돌리는 방향. 모델이 없는 아이템이면 빈 표
local function getPieces(id: string, count: number): ({ Piece }, CFrame)
	local pieces: { Piece } = {}
	id = resolve(id)
	local item, kind = Inventory.Items[id], strip(id)

	if item and item.Kind then -- 손에 드는 장비: 옆모습을 비스듬히 세움
		local shape = item.Shape or item.Kind
		for _, name in GearMeshes.GetNames(shape) do
			local color, material = ItemLooks.GetGearLook(string.match(name, "_(%a+)$") :: string, item.Tier)
			table.insert(pieces, { Name = name, Scale = Vector3.one, Color = color, Material = material, Offset = CFrame.new() })
		end
		return pieces, getView(shape)
	end

	if kind == "Gloves" or kind == "Socks" or kind == "Shoes" then -- 몸에는 색만 칠하는 옷이라 그림에 쓸 모양이 따로 있음
		local tint = nil
		if item and item.Tier then
			_, tint = ClothingShapes.GetPaint(item, kind)
		end
		addPieces(pieces, kind, tint)
		return pieces, getView(kind)
	end

	if item and item.Slots and not item.IsWaist then -- 옷
		for _, model in ClothingShapes.GetModels(item, kind) do
			local region = string.match(model.Name, "_(%a+)_") :: string
			local spot = REGIONS[region]
			if spot then
				local scale = Vector3.new(model.Grow, 1, model.Grow) * (if string.find(region, "Arm", 1, true) then ARM_SCALE else Vector3.one)
				for _, side in if spot.X == 0 then { 1 } else { 1, -1 } do
					local offset = CFrame.new(spot * Vector3.new(side, 1, 1))
					if side == -1 and string.match(model.Name, "^Side") then
						offset *= CFrame.Angles(0, math.pi, 0) -- 바깥쪽에만 있는 장식
					end
					table.insert(pieces, { Name = model.Name, Scale = scale, Color = model.Color, Material = model.Material, Offset = offset })
				end
			end
		end
		return pieces, CLOTHES_VIEW
	end

	if kind == "Bed" then
		addPieces(pieces, "Bed", Inventory.TierColors[if item then item.BedTier else 1])
	else
		addPieces(pieces, ItemLooks.GetShape(id, count), nil, id)
	end
	return pieces, getView("")
end

local ready: { [string]: boolean } = { Gear = GearMeshes.IsReady("Gear"), Item = GearMeshes.IsReady("Item") } -- 묶음마다 모델을 쓸 수 있는지
local templates: { [string]: ViewportFrame } = {} -- 한 번 만든 그림은 복제해서 씀

-- 모델 그림의 이름. 총알처럼 개수에 따라 모양이 다른 것은 개수로도 나뉨
local function getKey(info: Shown): string
	return info.Id .. "|" .. ItemLooks.GetShape(info.Id, info.Count)
end

-- 그림 하나를 만듦. 모델이 없거나 아직 준비되지 않았으면 nil
local function getTemplate(info: Shown): ViewportFrame?
	local key = getKey(info)
	if templates[key] then
		return templates[key]
	end
	local pieces, view = getPieces(info.Id, info.Count)
	if #pieces == 0 then
		return nil
	end
	for _, piece in pieces do
		if not ready[(GearMeshes.GetInfo(piece.Name))] then
			return nil
		end
	end
	local frame = Instance.new("ViewportFrame")
	frame.Name = "Model"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.fromRGB(150, 156, 170)
	frame.LightColor = Color3.fromRGB(255, 250, 240)
	frame.LightDirection = Vector3.new(0.5, -1, -0.8) -- 왼쪽 위 앞에서 비춤
	local square = Instance.new("UIAspectRatioConstraint") -- 항상 정사각형으로 칸 가운데에
	square.Parent = frame

	-- 조각을 놓으면서 화면에서 차지하는 범위를 잼. 미리 재 둔 것이 없으면(옷) 상자의 꼭짓점으로
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, piece in pieces do
		local part, place = GearMeshes.Make(piece.Name, piece.Scale, piece.Color, piece.Material)
		part.Anchored = true
		part.CFrame = view * piece.Offset * place
		part.Parent = frame
		local _, size, center = GearMeshes.GetInfo(piece.Name)
		local bound = IconBounds.Bounds[piece.Name]
		for _, x in { -0.5, 0.5 } do
			for _, y in { -0.5, 0.5 } do
				for _, z in { -0.5, 0.5 } do
					local corner = (view * piece.Offset) * ((center + size * Vector3.new(x, y, z)) * piece.Scale)
					if bound then -- 상자보다 실제 모양이 작으므로 가로와 세로는 재 둔 값으로
						low = low:Min(Vector3.new(bound[1], bound[2], corner.Z))
						high = high:Max(Vector3.new(bound[3], bound[4], corner.Z))
					else
						low, high = low:Min(corner), high:Max(corner)
					end
				end
			end
		end
	end
	local half = math.max(high.X - low.X, high.Y - low.Y) / 2 * 1.03
	local x, y = (low.X + high.X) / 2, (low.Y + high.Y) / 2
	local zoom = IconBounds.Zooms[string.match(pieces[1].Name, "^(%a+)_") :: string]
	if zoom then -- 얇고 긴 것은 손잡이 쪽만 크게
		x, y, half = zoom[1], zoom[2], zoom[3]
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD_OF_VIEW
	camera.CFrame = CFrame.new(x, y, high.Z + half / math.tan(math.rad(FIELD_OF_VIEW / 2)))
	camera.Parent = frame
	frame.CurrentCamera = camera
	templates[key] = frame
	return frame
end

local PLAIN = Color3.fromRGB(70, 80, 96) -- 뒤에 칸이 없을 때 (줍는 애니메이션)
-- 배경이 투명해도 그림의 가장자리에는 ViewportFrame 의 배경색(기본은 밝은 회색)이 섞여 흰 테두리처럼 보임.
-- 그래서 바로 뒤에 보이는 칸의 색과 같게 맞춤. 칸의 색이 바뀌면 따라 바뀜
local function matchBackground(frame: ViewportFrame, label: TextLabel)
	local back: Instance? = label
	while back and not (back:IsA("GuiObject") and back.BackgroundTransparency < 1) do
		back = back.Parent
	end
	if not back then
		frame.BackgroundColor3 = PLAIN
		return
	end
	local panel = back :: GuiObject
	frame.BackgroundColor3 = panel.BackgroundColor3
	local connection = panel:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
		frame.BackgroundColor3 = panel.BackgroundColor3
	end)
	frame.Destroying:Once(function()
		connection:Disconnect()
	end)
end

-- label 에 모델 그림을 보여 줌. 이미 같은 그림이면 색만 맞춤. 돌려주는 값: 모델로 그렸는지
local function drawModel(label: TextLabel, info: Shown, isWanted: boolean): boolean
	local old = label:FindFirstChild("Model") :: ViewportFrame?
	local template = if isWanted then getTemplate(info) else nil
	local key = getKey(info)
	if old and (not template or old:GetAttribute("Key") ~= key) then
		old:Destroy()
		old = nil
	end
	if not template then
		return false
	end
	local frame = old
	if not frame then
		local new = template:Clone()
		new.CurrentCamera = new:FindFirstChildOfClass("Camera")
		new:SetAttribute("Key", key)
		new.ZIndex = label.ZIndex
		new.Parent = label
		matchBackground(new, label)
		frame = new
	end
	(frame :: ViewportFrame).ImageColor3 = label.TextColor3;
	(frame :: ViewportFrame).ImageTransparency = label.TextTransparency
	return true
end

local function draw(label: TextLabel)
	local info = shown[label]
	local state = if info.Image then states[info.Image] else nil
	local isReady, isLoading = state == "Ready", state == "Loading" -- 불러오는 잠깐 동안은 비워 둠 (모델이 나왔다가 바뀌지 않게)
	local picture = label:FindFirstChild("Picture") :: ImageLabel?
	local isModel = drawModel(label, info, not isReady and not isLoading and info.Id ~= "")
	label.Text = if isReady or isLoading or isModel then "" else info.Emoji
	if isReady and not picture then
		local new = Instance.new("ImageLabel")
		new.Name = "Picture"
		new.Size = UDim2.fromScale(1, 1)
		new.BackgroundTransparency = 1
		new.ScaleType = Enum.ScaleType.Fit -- 비율을 지키며 칸에 맞춤
		new.ZIndex = label.ZIndex
		new.Parent = label
		picture = new
	end
	if picture then
		picture.Visible = isReady
		if isReady then
			picture.Image = info.Image :: string
			picture.ImageRectOffset = info.Corner or Vector2.zero
			picture.ImageRectSize = if info.Corner then Vector2.one * IconSheets.Cell else Vector2.zero -- 0 이면 이미지 전체
			picture.ImageColor3 = label.TextColor3
			picture.ImageTransparency = label.TextTransparency
		end
	end
end

-- 이미지를 불러옴. 번호(글자)만 넘기면 멀쩡한 이미지도 실패로 나올 수 있어서 ImageLabel 을 만들어 넘김.
-- 실패하면 3D 모델로 보여 주면서 RETRY_SECONDS 뒤에 다시 해 봄
local RETRY_SECONDS = { 3, 10, 30 }
local function load(image: string)
	states[image] = "Loading"
	task.spawn(function()
		local sample = Instance.new("ImageLabel")
		sample.Image = image
		for try = 0, #RETRY_SECONDS do
			if try > 0 then
				task.wait(RETRY_SECONDS[try])
			end
			local result = "응답 없음"
			local isOk, problem = pcall(function()
				ContentProvider:PreloadAsync({ sample }, function(_, status)
					result = status.Name
				end)
			end)
			if not isOk then
				result = tostring(problem)
			end
			local isLoaded = result == "Success" or sample.IsLoaded
			states[image] = if isLoaded then "Ready" else "Failed"
			for label, info in shown do -- 기다리던 칸을 다시 그림
				if info.Image == image then
					draw(label)
				end
			end
			if isLoaded then
				break
			elseif try == #RETRY_SECONDS then
				warn("[ItemIcon] 이미지를 불러오지 못해 3D 모델이나 이모지로 보여 줍니다: " .. image .. " (" .. result .. ")")
			end
		end
		sample:Destroy()
	end)
end

-- 창을 열 때 바로 보이게 모아 둔 그림을 미리 불러옴
for _, number in IconSheets.Sheets do
	if number ~= 0 then
		load("rbxassetid://" .. string.format("%d", number))
	end
end

-- 가져온 모델이 서버에서 아직 다 오지 않았으면 기다렸다가, 이모지로 그려 둔 칸을 다시 그림
if not (ready.Gear and ready.Item) then
	task.spawn(function()
		while not (ready.Gear and ready.Item) do
			task.wait(2)
			for name, isReady in ready do
				if not isReady and GearMeshes.IsReady(name) then
					ready[name] = true
					for label in shown do
						draw(label)
					end
				end
			end
		end
	end)
end

-- label 에 아이템(또는 장착 칸) id 의 그림을 보여 줌. emoji: 이미지도 모델도 없을 때 쓸 이모지, count: 개수 (총알은 2개부터 상자. 생략하면 1)
-- label 의 글자색과 투명도를 정한 다음에 부름
function ItemIcon.Set(label: TextLabel, id: string, emoji: string, count: number?)
	local image, corner = findImage(id), nil :: Vector2?
	if not image and id ~= "" then
		image, corner = findSheet(id, count or 1)
	end
	if image and not states[image] then
		load(image)
	end
	if not shown[label] then
		label.Destroying:Once(function()
			shown[label] = nil
		end)
	end
	shown[label] = { Image = image, Corner = corner, Emoji = emoji, Id = id, Count = count or 1 }
	draw(label)
end

-- Studio 에서: ItemImages 에 잘못 적은 이름을 알려 줌
if RunService:IsStudio() then
	local known: { [string]: boolean } = {}
	local function learn(id: string)
		known[id] = true
		while string.match(id, "%d$") do
			id = string.sub(id, 1, -2)
			known[id] = true
		end
	end
	for id in Inventory.Items do
		learn(id)
	end
	for _, slot in EquipmentSlots do
		learn(slot.Id)
	end
	known.Sled = true -- 제작 목록에만 나옴
	for id, item in Inventory.Items do -- 아이템을 더하고 그림을 다시 만들지 않았을 때
		if not IconSheets.Icons[ItemLooks.GetIcon(item.Look or id)] then
			warn("[ItemIcon] PNG 그림이 없는 아이템입니다. python3 tools/make_item_icons.py 를 실행하세요: " .. id)
		end
	end
	for key in ItemImages do
		if not known[key] then
			warn("[ItemIcon] ItemImages 에 없는 아이템 이름이 있습니다: " .. key)
		end
	end
end

return ItemIcon
