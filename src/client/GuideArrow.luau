-- StarterPlayer -> StarterPlayerScripts -> GuideArrow (ModuleScript)
-- 로컬 파일: src/client/GuideArrow.luau
--
-- 캐릭터 둘레를 돌며 가야 할 쪽을 가리키는 바닥 화살표. 임무(TutorialUI)와 동물추적(Hunting)이 함께 사용. 내 화면에만 보임
--   local arrow = GuideArrow.new(이름, 색, 캐릭터에서의 거리)
--   arrow.Target = 위치 또는 nil(숨김), arrow.Text = 화살표 위의 글 (""이면 없음), arrow.IsShown: 지금 보이는지

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local GuideArrow = {}

local HIDE_DISTANCE = 9 -- 이보다 가까우면 표식만으로 충분하므로 숨김
local HEAD_WIDTH, HEAD_LENGTH, SHAFT_LENGTH, THICK = 2.6, 1.8, 1.6, 0.15

local player = Players.LocalPlayer

function GuideArrow.new(name: string, color: Color3, radius: number): any
	local arrow: any = { Target = nil, Text = "", IsShown = false }
	local model = Instance.new("Model")
	model.Name = name
	local parts: { { Part: BasePart, Offset: CFrame } } = {} -- Offset: 화살표의 가운데 기준 자리 (앞은 -Z)
	local function addPart(className: string, size: Vector3, offset: CFrame): BasePart
		local part = Instance.new(className) :: any
		part.Anchored = true
		part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
		part.Material = Enum.Material.Neon
		part.Color = color
		part.Transparency = 0.45
		part.Size = size
		part.Parent = model
		table.insert(parts, { Part = part, Offset = offset })
		return part
	end
	-- 눕힌 삼각형 두 개와 막대
	for _, side in { 1, -1 } do -- 쐐기를 옆으로 눕혀 좌우 반쪽씩
		addPart("WedgePart", Vector3.new(THICK, HEAD_WIDTH / 2, HEAD_LENGTH),
			CFrame.fromMatrix(Vector3.new(side * HEAD_WIDTH / 4, 0, -HEAD_LENGTH / 2), Vector3.new(0, -side, 0), Vector3.new(side, 0, 0), Vector3.zAxis))
	end
	local shaft = addPart("Part", Vector3.new(1.1, THICK, SHAFT_LENGTH), CFrame.new(0, 0, SHAFT_LENGTH / 2))

	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(240, 110)
	board.SizeOffset = Vector2.new(0, 0.5) -- 글의 아래쪽이 화살표 위에 오게
	board.StudsOffset = Vector3.new(0, 0.8, 0)
	board.AlwaysOnTop = true
	board.Adornee = shaft
	board.Parent = model
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 15
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.TextYAlignment = Enum.TextYAlignment.Bottom
	label.Parent = board

	RunService.RenderStepped:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local offset = if arrow.Target and root then (arrow.Target - root.Position) * Vector3.new(1, 0, 1) else Vector3.zero
		if not character or not root or offset.Magnitude < HIDE_DISTANCE or player:GetAttribute("Downed") or workspace.CurrentCamera.CameraType == Enum.CameraType.Scriptable then
			model.Parent = nil
			arrow.IsShown = false
			return
		end
		local direction = offset.Unit
		local spot = root.Position + direction * (radius + math.sin(os.clock() * 5) * 0.35) -- 앞뒤로 조금씩 움직임
		-- 비탈에서도 눈에 묻히지 않게 바닥 바로 위에
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }
		local hit = workspace:Raycast(spot + Vector3.new(0, 4, 0), Vector3.new(0, -12, 0), params)
		local y = if hit then hit.Position.Y + 0.6 else root.Position.Y - 2
		local frame = CFrame.lookAlong(Vector3.new(spot.X, y, spot.Z), direction)
		for _, entry in parts do
			entry.Part.CFrame = frame * entry.Offset
		end
		label.Text = arrow.Text
		board.Enabled = arrow.Text ~= ""
		model.Parent = workspace
		arrow.IsShown = true
	end)
	return arrow
end

return GuideArrow
