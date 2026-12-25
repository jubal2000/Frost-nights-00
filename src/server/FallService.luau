-- ServerScriptService -> FallService (ModuleScript)
-- 로컬 파일: src/server/FallService.luau
--
-- 추락 피해. 떨어지는 동안 가장 높았던 곳에서 땅에 닿은 곳까지의 높이를 캐릭터의 키와 비교함
--   키의 GameConfig.Fall.SafeHeights 배까지는 다치지 않고, 그보다 높으면 넘은 만큼 피해가 커짐. 물에 떨어지면 다치지 않음
--   판정은 모두 서버에서 함. HP 를 줄이고 기절시키는 것은 MainGameServer (Start 에 넘긴 함수)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local Config = GameConfig.Fall

local FallService = {}

local GROUND_GAP = 1  -- 발밑으로 이 거리(스터드) 안에 바닥이 있으면 서 있는 것으로 침
local TELEPORT = 40   -- 한 프레임에 이보다 멀리 움직였으면 떨어진 것이 아니라 순간 이동한 것

type State = { Character: Model, Last: Vector3, Peak: number? } -- Peak: 바닥을 떠난 뒤 가장 높았던 몸통의 높이. 아직 바닥을 밟은 적이 없으면 nil
local states: { [Player]: State } = {}

local waterParams = RaycastParams.new()
waterParams.FilterType = Enum.RaycastFilterType.Include
waterParams.FilterDescendantsInstances = { workspace.Terrain }
waterParams.IgnoreWater = false

-- 몸통 가운데에서 발바닥까지의 길이
local function getStand(humanoid: Humanoid, root: BasePart): number
	return root.Size.Y / 2 + humanoid.HipHeight + (if humanoid.RigType == Enum.HumanoidRigType.R6 then 2 else 0)
end

-- 발바닥에서 머리 꼭대기까지의 키 (모자와 머리카락은 뺌)
local function getHeight(character: Model, root: BasePart, stand: number): number
	local head = character:FindFirstChild("Head")
	return if head and head:IsA("BasePart") then stand + root.CFrame:PointToObjectSpace(head.Position).Y + head.Size.Y / 2 else stand * 1.8
end

-- 떨어진 높이(스터드)와 키로 피해를 계산. 다치지 않으면 0
local function getDamage(fallen: number, height: number): number
	local over = fallen / height - Config.SafeHeights
	return if over <= 0 then 0 else math.max(1, math.round(over * Config.DamagePerHeight))
end

local function step(player: Player, onFall: (Player, number) -> ())
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or not root or root.Anchored or humanoid.Health <= 0
		or player:GetAttribute("Downed") or player:GetAttribute("Editing") or (player:GetAttribute("Resting") or "") ~= "" then
		states[player] = nil
		return
	end
	local position = root.Position
	local state = states[player]
	if not state or state.Character ~= character or (position - state.Last).Magnitude > TELEPORT then
		state = { Character = character, Last = position, Peak = nil }
		states[player] = state
	end
	state.Last = position

	local stand = getStand(humanoid, root)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local hit = workspace:Raycast(position, Vector3.new(0, -(stand + GROUND_GAP), 0), params)
	local peak = state.Peak
	if peak and (not hit or peak - position.Y > stand) then -- 공중이거나 방금 떨어짐: 물에 닿았으면 다치지 않음
		local water = workspace:Raycast(position + Vector3.new(0, 4, 0), Vector3.new(0, -(stand + GROUND_GAP + 4), 0), waterParams)
		if water and water.Material == Enum.Material.Water then
			state.Peak = position.Y
			return
		end
	end
	if not hit then
		if peak then
			state.Peak = math.max(peak, position.Y)
		end
		return
	end
	local floor = hit.Position.Y + stand -- 다 내려섰을 때 몸통의 높이
	state.Peak = math.max(floor, position.Y)
	if peak then
		local damage = getDamage(peak - floor, getHeight(character, root, stand))
		if damage > 0 then
			onFall(player, damage)
		end
	end
end

-- onFall(player, damage): 떨어져서 다쳤을 때
function FallService.Start(onFall: (Player, number) -> ())
	RunService.Heartbeat:Connect(function()
		for _, player in Players:GetPlayers() do
			step(player, onFall)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return FallService
