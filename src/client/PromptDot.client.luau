-- StarterPlayer -> StarterPlayerScripts -> PromptDot (LocalScript)
-- 로컬 파일: src/client/PromptDot.client.luau
--
-- 상호작용 안내(PromptBar)가 나오는 사물의 가운데에 노란 사각형 점을 찍음. 내 화면에만 보임 (정면에 있는 사물만 안내가 나오게 하는 것은 PromptFacing)

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")

local COLOR = Color3.fromRGB(253, 224, 71)
local DOT_SIZE = 6 -- 사각형 점의 한 변 (픽셀. 멀리 있어도 같은 크기)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

type Dot = { Gui: BillboardGui, Point: Attachment, Connections: { RBXScriptConnection }, Prompts: { [ProximityPrompt]: boolean } }
local dots: { [Instance]: Dot } = {} -- 사물 → 점
local targets: { [ProximityPrompt]: Instance } = {} -- 안내 → 사물

local function remove(prompt: ProximityPrompt)
	local target = targets[prompt]
	if not target then
		return
	end
	targets[prompt] = nil
	local dot = dots[target]
	dot.Prompts[prompt] = nil
	if next(dot.Prompts) then
		return -- 같은 사물의 다른 안내("열기"와 "들기")가 아직 있음
	end
	dots[target] = nil
	for _, connection in dot.Connections do
		connection:Disconnect()
	end
	dot.Gui:Destroy()
	dot.Point:Destroy()
end

local function add(prompt: ProximityPrompt)
	remove(prompt)
	local part = prompt.Parent
	if not part or not part:IsA("BasePart") then
		return
	end
	local model = part:FindFirstAncestorOfClass("Model")
	local target: Instance = model or part
	targets[prompt] = target
	if dots[target] then
		dots[target].Prompts[prompt] = true
		return
	end

	-- 사물의 가운데. 잡은 동물은 서버의 모델이 보이지 않으므로 AnimalView 가 그린 몸(BodyLink)의 가운데
	local link = part:FindFirstChild("BodyLink")
	local shape = link and link.Value or model
	local center = if shape then (shape:GetBoundingBox()).Position else part.Position
	local point = Instance.new("Attachment") -- 문이나 썰매가 움직이면 점도 함께 움직임
	point.Name = "PromptDotPoint"
	point.Parent = part
	point.WorldPosition = center

	local gui = Instance.new("BillboardGui")
	gui.Name = "PromptDot"
	gui.ResetOnSpawn = false
	gui.AlwaysOnTop = true -- 가운데는 사물의 속이라서, 겉에 가려지지 않게
	gui.Size = UDim2.fromOffset(DOT_SIZE + 4, DOT_SIZE + 4)
	gui.Adornee = point
	local square = Instance.new("Frame")
	square.AnchorPoint = Vector2.new(0.5, 0.5)
	square.Position = UDim2.fromScale(0.5, 0.5)
	square.Size = UDim2.fromOffset(DOT_SIZE, DOT_SIZE)
	square.BackgroundColor3 = COLOR
	square.BorderSizePixel = 0
	square.Parent = gui
	local border = Instance.new("UIStroke") -- 흰 눈 위에서도 보이게 옅은 테두리
	border.Color = Color3.fromRGB(40, 34, 10)
	border.Transparency = 0.4
	border.LineJoinMode = Enum.LineJoinMode.Miter -- 모서리를 각지게
	border.Parent = square
	gui.Parent = playerGui

	-- 줍거나 치워서 사라지면 바로 지움
	local removed = target.AncestryChanged:Connect(function()
		if not target:IsDescendantOf(workspace) and dots[target] then
			for each in table.clone(dots[target].Prompts) do
				remove(each)
			end
		end
	end)
	-- 내가 끌고 있는 썰매는 안내가 늘 나오므로 점은 뺌 (끌기 시작하거나 놓을 때 바뀜)
	local function refresh()
		gui.Enabled = target:GetAttribute("Puller") ~= player.UserId
	end
	refresh()
	local pulled = target:GetAttributeChangedSignal("Puller"):Connect(refresh)
	dots[target] = { Gui = gui, Point = point, Connections = { removed, pulled }, Prompts = { [prompt] = true } }
end

ProximityPromptService.PromptShown:Connect(add)
ProximityPromptService.PromptHidden:Connect(remove)
ProximityPromptService:GetPropertyChangedSignal("Enabled"):Connect(function()
	if not ProximityPromptService.Enabled then -- 기절하면 모두 지움
		for prompt in table.clone(targets) do
			remove(prompt)
		end
	end
end)
