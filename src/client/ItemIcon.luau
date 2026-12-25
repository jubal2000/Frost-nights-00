-- StarterPlayer -> StarterPlayerScripts -> ItemIcon (ModuleScript)
-- 로컬 파일: src/client/ItemIcon.luau
--
-- 아이템 그림 그리기: ItemImages 에 이미지가 있으면 이미지를, 없으면 이모지를 보여 줌
--   이미지를 다 불러오기 전이나 불러오지 못했을 때(번호가 틀림, 검수 중)에도 이모지가 나옴
--   이미지는 label 안의 ImageLabel "Picture" 로 그리고, 색과 투명도는 label 의 글자색을 따름 (검은색이면 그림자 모양)

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local EquipmentSlots = require(ReplicatedStorage:WaitForChild("EquipmentSlots"))
local ItemImages = require(ReplicatedStorage:WaitForChild("ItemImages"))

local ItemIcon = {}

type Shown = { Image: string?, Emoji: string }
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

local function draw(label: TextLabel)
	local info = shown[label]
	local isReady = info.Image ~= nil and states[info.Image] == "Ready"
	local picture = label:FindFirstChild("Picture") :: ImageLabel?
	label.Text = if isReady then "" else info.Emoji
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
			picture.ImageColor3 = label.TextColor3
			picture.ImageTransparency = label.TextTransparency
		end
	end
end

local function load(image: string)
	states[image] = "Loading"
	task.spawn(function()
		local isLoaded = false
		pcall(function()
			ContentProvider:PreloadAsync({ image }, function(_, status)
				isLoaded = status == Enum.AssetFetchStatus.Success
			end)
		end)
		states[image] = if isLoaded then "Ready" else "Failed"
		if not isLoaded then
			warn("[ItemIcon] 이미지를 불러오지 못해 이모지로 보여 줍니다: " .. image)
			return
		end
		for label, info in shown do -- 기다리던 칸을 다시 그림
			if info.Image == image then
				draw(label)
			end
		end
	end)
end

-- label 에 아이템(또는 장착 칸) id 의 그림을 보여 줌. emoji: 이미지가 없을 때 쓸 이모지
-- label 의 글자색과 투명도를 정한 다음에 부름
function ItemIcon.Set(label: TextLabel, id: string, emoji: string)
	local image = findImage(id)
	if image and not states[image] then
		load(image)
	end
	if not shown[label] then
		label.Destroying:Once(function()
			shown[label] = nil
		end)
	end
	shown[label] = { Image = image, Emoji = emoji }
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
	for key in ItemImages do
		if not known[key] then
			warn("[ItemIcon] ItemImages 에 없는 아이템 이름이 있습니다: " .. key)
		end
	end
end

return ItemIcon
