-- StarterPlayer -> StarterPlayerScripts -> PickupFly (LocalScript)
-- 로컬 파일: src/client/PickupFly.client.luau
--
-- 바닥의 아이템을 줍거나 따면, 그 자리에서 가방 버튼까지 아이템 그림이 포물선을 그리며 날아 들어감 (표시만, 내 화면에만)
--   정말 가방에 들어왔는지는 서버가 GameEvent "Picked" 로 알려 줌. 날아가기 시작하는 자리는 방금 누른 안내의 사물

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local GuideTarget = require(script.Parent:WaitForChild("GuideTarget"))
local ItemIcon = require(script.Parent:WaitForChild("ItemIcon"))

local FLY_SECONDS = 0.6 -- 날아가는 시간
local ARC = 0.22 -- 포물선의 높이 (화면 높이의 비율)
local BIG, SMALL = 76, 32 -- 그림의 크기: 출발할 때, 가방에 들어갈 때
local MAX_ICONS, GAP_SECONDS = 5, 0.07 -- 여러 개를 얻으면 이만큼까지 하나씩 이어서 날아감
local KEEP_SECONDS = 3 -- 누른 자리를 기억하는 시간

local gui = Instance.new("ScreenGui")
gui.Name = "PickupFly"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 8 -- 가방 창(6)보다 위
gui.Parent = player:WaitForChild("PlayerGui")

-- 누른 자리. 서버의 답을 기다리는 사이에 다음 것을 누를 수 있어서 차례로 적어 둠
local spots: { { Kind: string, Position: Vector3, At: number } } = {}
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	local part = prompt.Parent
	local kind = part and part:GetAttribute("Pickup")
	if kind and part:IsA("BasePart") then
		table.insert(spots, { Kind = kind, Position = part.Position, At = os.clock() })
	end
end)

local function takeSpot(kind: string): Vector3?
	while spots[1] and os.clock() - spots[1].At > KEEP_SECONDS do
		table.remove(spots, 1)
	end
	for index, spot in spots do
		if spot.Kind == kind then
			table.remove(spots, index)
			return spot.Position
		end
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.Position
end

-- 가방 버튼의 가운데. 보이지 않으면 오른쪽 아래 구석
local function getGoal(screen: Vector2): (Vector2, GuiObject?)
	local button = GuideTarget.Find("OpenBag")
	if button then
		return button.AbsolutePosition + button.AbsoluteSize / 2 + GuiService:GetGuiInset(), button
	end
	return Vector2.new(screen.X - 60, screen.Y - 60), nil
end

-- 가방에 들어간 순간 버튼이 살짝 커졌다 돌아옴
local function pulse(button: GuiObject)
	local scale = button:FindFirstChild("PickupPulse") :: UIScale?
	if not scale then
		local new = Instance.new("UIScale")
		new.Name = "PickupPulse"
		new.Parent = button
		scale = new
	end
	(scale :: UIScale).Scale = 1.12
	TweenService:Create(scale :: UIScale, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

local function fly(id: string, position: Vector3)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local point = camera:WorldToViewportPoint(position)
	local screen = camera.ViewportSize
	local from = if point.Z > 0
		then Vector2.new(math.clamp(point.X, 0, screen.X), math.clamp(point.Y, 0, screen.Y))
		else Vector2.new(screen.X / 2, screen.Y * 0.7) -- 카메라 뒤에 있는 것

	local icon = Instance.new("TextLabel")
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.BackgroundTransparency = 1
	icon.Font = Enum.Font.GothamBold
	icon.TextScaled = true
	icon.TextColor3 = Color3.new(1, 1, 1)
	icon.Position = UDim2.fromOffset(from.X, from.Y)
	icon.Size = UDim2.fromOffset(BIG, BIG)
	icon.Parent = gui
	ItemIcon.Set(icon, id, Inventory.Items[id].Icon)

	local startedAt = os.clock()
	while true do
		local t = math.min(1, (os.clock() - startedAt) / FLY_SECONDS)
		local goal, button = getGoal(camera.ViewportSize)
		local ease = t * t * (3 - 2 * t)
		local spot = from:Lerp(goal, ease) - Vector2.new(0, screen.Y * ARC * 4 * ease * (1 - ease))
		local size = BIG + (SMALL - BIG) * ease
		icon.Position = UDim2.fromOffset(spot.X, spot.Y)
		icon.Size = UDim2.fromOffset(size, size)
		icon.Rotation = 25 * math.sin(t * math.pi * 2)
		if t >= 1 then
			if button then
				pulse(button)
			end
			break
		end
		RunService.RenderStepped:Wait()
	end
	icon:Destroy()
end

GameEvent.OnClientEvent:Connect(function(eventType, payload)
	if eventType ~= "Picked" or not Inventory.Items[payload.Id] then
		return
	end
	local position = takeSpot(payload.Source or payload.Id)
	if not position then
		return
	end
	for _ = 1, math.min(payload.Count, MAX_ICONS) do
		task.spawn(fly, payload.Id, position)
		task.wait(GAP_SECONDS)
	end
end)
