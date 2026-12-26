-- StarterPlayer -> StarterPlayerScripts -> SledView (LocalScript)
-- 로컬 파일: src/client/SledView.client.luau
--
-- 끌려가는 썰매가 밧줄 길이만큼 떨어져 부드럽게 따라오고 땅의 기울기에 맞게 그림
--   서버가 썰매를 끄는 사람 몸통에 용접해 두었으므로(Base 안의 PullWeld), 화면마다 용접 위치만 바꿈
-- Q: 끌던 썰매 놓기 (끌기는 썰매의 안내가 처리)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local folder = workspace:WaitForChild("Sleds")

local FLAT = Vector3.new(1, 0, 1)

type View = { Position: Vector3, Up: Vector3, Look: Vector3 }
local views: { [Model]: View } = {}

local function getParams(): RaycastParams
	local ignored: { Instance } = { folder }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignored, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true
	return params
end

local function follow(model: Model, dt: number)
	local puller = Players:GetPlayerByUserId(model:GetAttribute("Puller") or 0)
	local root = puller and puller.Character and puller.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local base = model.PrimaryPart
	local weld = base and base:FindFirstChild("PullWeld") :: Weld?
	if not root or not base or not weld then
		views[model] = nil
		return
	end
	local view = views[model]
	if not view then
		local pivot = model:GetPivot()
		view = { Position = pivot.Position, Up = pivot.UpVector, Look = pivot.LookVector }
		views[model] = view
	end
	-- 밧줄 길이보다 멀어지면 그만큼 끌려옴
	local length = model:GetAttribute("RopeLength") or 6
	local offset = (view.Position - root.Position) * FLAT
	if offset.Magnitude > length then
		offset = offset.Unit * length
	end
	if offset.Magnitude > 0.5 then
		view.Look = view.Look:Lerp(-offset.Unit, 1 - math.exp(-dt * 10))
	end
	local spot = root.Position + offset
	local hit = workspace:Raycast(spot + Vector3.new(0, 5, 0), Vector3.new(0, -30, 0), getParams())
	local height = if hit then hit.Position.Y else root.Position.Y - 3
	local smooth = 1 - math.exp(-dt * 14)
	view.Position = Vector3.new(spot.X, view.Position.Y + (height - view.Position.Y) * smooth, spot.Z)
	view.Up = view.Up:Lerp(if hit and hit.Normal.Y > 0.6 then hit.Normal else Vector3.yAxis, smooth)

	local right = view.Look:Cross(view.Up)
	if right.Magnitude < 0.05 then -- 거의 반대로 돌아서는 순간
		view.Look = -offset.Unit
		return
	end
	local pose = CFrame.fromMatrix(view.Position, right.Unit, view.Up.Unit)
	weld.C0 = root.CFrame:ToObjectSpace(pose * base.PivotOffset:Inverse())
end

RunService.RenderStepped:Connect(function(dt)
	for _, model in folder:GetChildren() do
		if model:IsA("Model") then
			follow(model, dt)
		end
	end
	for model in views do
		if not model.Parent then
			views[model] = nil
		end
	end
end)

UserInputService.InputBegan:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Q and player:GetAttribute("Pulling") and not player:GetAttribute("ModalOpen") and not UserInputService:GetFocusedTextBox() then
		PlayerAction:FireServer("ReleaseSled")
	end
end)
