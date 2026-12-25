-- ServerScriptService -> BodyService (ModuleScript)
-- 로컬 파일: src/server/BodyService.luau
--
-- 모든 플레이어의 몸매를 맞춤: GameConfig.Body 의 굵기보다 굵은 부위만 그 굵기로 줄임. 이미 날씬한 아바타는 그대로
--   파트의 크기만 줄이면 관절이 벌어지므로, 그 부위에 있는 관절과 Attachment 의 자리도 같은 비율로 옮김
--   길이(Y)는 그대로라서 키, 걷는 높이, 동작은 달라지지 않음
--   옷(ClothingView)은 부위의 크기와 관절을 보고 입히므로 저절로 가는 팔다리에 맞음
--   옛 몸(R6)은 부위가 나뉘어 있지 않아서 바꾸지 않음

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))

local Config = GameConfig.Body

local BodyService = {}

local function move(frame: CFrame, scale: Vector3): CFrame
	return CFrame.new(frame.Position * scale) * frame.Rotation
end

-- 아바타의 모습이 다 갖춰진 뒤에 불러야 함 (부위가 나중에 바뀌면 원래 굵기로 돌아감)
local function slim(character: Model, humanoid: Humanoid)
	local scales: { [Instance]: Vector3 } = {}
	for name, limit in Config.MaxThickness do
		for _, side in { "", "Left", "Right" } do
			local part = character:FindFirstChild(side .. name)
			if part and part:IsA("BasePart") and not part:GetAttribute("IsSlim") then
				local scale = Vector3.new(math.min(1, limit[1] / part.Size.X), 1, math.min(1, limit[2] / part.Size.Z))
				if scale ~= Vector3.one then
					scales[part] = scale
				end
			end
		end
	end
	if next(scales) == nil then
		return -- 이미 날씬한 아바타
	end
	humanoid.AutomaticScalingEnabled = false -- Roblox 가 크기를 다시 계산해 되돌리지 않게
	for _, object in character:GetDescendants() do
		if object:IsA("JointInstance") then
			local first, second = scales[object.Part0 :: any], scales[object.Part1 :: any]
			if first then
				object.C0 = move(object.C0, first)
			end
			if second then
				object.C1 = move(object.C1, second)
			end
		elseif object:IsA("Attachment") and scales[object.Parent :: any] then
			local scale = scales[object.Parent :: any]
			object.Position *= scale
			local original = object:FindFirstChild("OriginalPosition")
			if original and original:IsA("Vector3Value") then
				original.Value *= scale
			end
		end
	end
	for part, scale in scales do
		local body = part :: BasePart
		body.Size *= scale
		body:SetAttribute("IsSlim", true) -- 두 번 줄이지 않게
		local original = body:FindFirstChild("OriginalSize")
		if original and original:IsA("Vector3Value") then
			original.Value *= scale
		end
	end
end

-- 캐릭터가 새로 생길 때마다 부름. 아바타의 모습을 기다리므로 잠깐 멈출 수 있음
function BodyService.Apply(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not Config.IsSlim or not (humanoid and humanoid:IsA("Humanoid")) then
		return
	end
	local limit = os.clock() + 8
	while not player:HasAppearanceLoaded() and os.clock() < limit do
		task.wait(0.1)
	end
	if player.Character == character and humanoid.RigType == Enum.HumanoidRigType.R15 then
		slim(character, humanoid)
	end
end

return BodyService
