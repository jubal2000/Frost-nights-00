-- StarterPlayer -> StarterPlayerScripts -> ContainerDoors (LocalScript)
-- 로컬 파일: src/client/ContainerDoors.client.luau
--
-- 수납 가구의 문·서랍·뚜껑을 여닫음. 태그 "Doors" 가 붙은 모델의 "Moving" 파트를 속성 Closed / Open 의 자리로 움직임
--   열려 있는 때: 내가 열어 보는 중(InventoryUI 가 내 화면에서만 켜는 속성 Opened)이거나, 누군가 이미 확인했고(Checked) 비어 있는 가구
--   물건이 남아 있으면 창을 닫을 때 문도 닫히고, 빈 가구에 물건을 다시 넣거나 새 판에 채워져도 닫힘

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))

local STAYS_OPEN = { Cabinet = true, Drawers = true, Chest = true, Suitcase = true, MySuitcase = true, OutdoorBox = true, ToolShed = true, Mailbox = true, TrashCan = true, Barrel = true } -- 비면 열어 두는 가구 (공용상자처럼 넣어 두는 상자는 늘 닫음)

type Watched = { IsOpen: boolean, Connections: { RBXScriptConnection } }
local watched: { [Instance]: Watched } = {}

local function shouldOpen(model: Instance): boolean
	if model:GetAttribute("Opened") then
		return true
	end
	return STAYS_OPEN[model.Name] == true and model:GetAttribute("Checked") == true and Inventory.CountAll(model) == 0
end

local function movePart(part: Instance, isOpen: boolean, isSmooth: boolean)
	local target = part:GetAttribute(if isOpen then "Open" else "Closed")
	if part.Name ~= "Moving" or not target then
		return
	elseif isSmooth then
		TweenService:Create(part, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { CFrame = target }):Play()
	else
		(part :: BasePart).CFrame = target
	end
end

local function unwatch(model: Instance)
	local now = watched[model]
	if now then
		watched[model] = nil
		for _, connection in now.Connections do
			connection:Disconnect()
		end
	end
end

local function watch(model: Instance)
	unwatch(model)
	local now: Watched = { IsOpen = shouldOpen(model), Connections = {} }
	watched[model] = now
	if now.IsOpen then -- 이미 비어 있던 가구: 다가가거나 옮겨 놓았을 때 처음부터 열린 모습으로
		for _, part in model:GetChildren() do
			movePart(part, true, false)
		end
	end
	local isQueued = false
	table.insert(now.Connections, model.AttributeChanged:Connect(function()
		if isQueued then
			return
		end
		isQueued = true
		task.defer(function() -- 한꺼번에 여러 칸이 바뀌어도 한 번만
			isQueued = false
			local isOpen = shouldOpen(model)
			if watched[model] == now and isOpen ~= now.IsOpen then
				now.IsOpen = isOpen
				for _, part in model:GetChildren() do
					movePart(part, isOpen, true)
				end
			end
		end)
	end))
	table.insert(now.Connections, model.ChildAdded:Connect(function(part) -- 부품이 모델보다 늦게 도착했을 때
		if now.IsOpen then
			movePart(part, true, false)
		end
	end))
end

CollectionService:GetInstanceAddedSignal("Doors"):Connect(watch)
CollectionService:GetInstanceRemovedSignal("Doors"):Connect(unwatch)
for _, model in CollectionService:GetTagged("Doors") do
	watch(model)
end
