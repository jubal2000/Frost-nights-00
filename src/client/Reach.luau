-- StarterPlayer -> StarterPlayerScripts -> Reach (ModuleScript)
-- 로컬 파일: src/client/Reach.luau
--
-- 내 캐릭터가 사물에 손을 뻗을 수 있는지: 벽이나 다른 사물에 막히지 않았고, 집의 안과 밖으로 갈라져 있지 않은지
--   PromptFacing(상호작용 안내)과 FireTarget(불 클릭)이 함께 사용. 거리는 각자 확인함
--   집과 주거용 컨테이너는 서버가 "Room" 태그와 속성 RoomSize(가로, 높이, 세로)를 붙여 둠

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Reach = {}

local EDGE = 1.2 -- 벽에서 이 거리 안에 있는 것(창문)은 안팎 어느 쪽에서나 닿음 (스터드)
local TOLERANCE = 0.5 -- 사물에 이만큼 가까이 가서 막힌 것은 닿은 것으로 침. 바닥에 살짝 묻힌 나뭇가지 같은 것 (스터드)
local EYES = { Vector3.new(0, 1.5, 0), Vector3.zero } -- 몸통에서 살펴보는 높이: 머리와 가슴

-- 한쪽만 집 안에 있으면 true. 부서진 벽의 틈이나 창문 구멍으로도 손을 뻗지 못하게 함
local function isSplitByRoom(from: Vector3, target: Vector3): boolean
	for _, room in CollectionService:GetTagged("Room") do
		local size = room:GetAttribute("RoomSize")
		if not size or not room:IsDescendantOf(workspace) then
			continue
		end
		local pivot = room:GetPivot() -- 바닥의 가운데
		-- 벽에서 안쪽으로 들어온 거리 (음수면 집 밖)
		local function getDepth(point: Vector3): number
			local offset = pivot:PointToObjectSpace(point)
			if offset.Y < -2 or offset.Y > size.Y then
				return -math.huge -- 지붕 위나 땅 밑
			end
			return math.min(size.X / 2 - math.abs(offset.X), size.Z / 2 - math.abs(offset.Z))
		end
		local depth = getDepth(target)
		if math.abs(depth) > EDGE and (depth > 0) ~= (getDepth(from) > 0) then
			return true
		end
	end
	return false
end

-- root: 내 몸통, target: 사물의 모델이나 파트
function Reach.CanReach(root: BasePart, target: Instance): boolean
	local center: CFrame, size: Vector3
	if target:IsA("Model") then
		center, size = target:GetBoundingBox()
	else
		center, size = (target :: BasePart).CFrame, (target :: BasePart).Size
	end
	if isSplitByRoom(root.Position, center.Position) then
		return false
	end

	local ignored: { Instance } = { target }
	for _, player in Players:GetPlayers() do -- 사람은 막는 것으로 치지 않음
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true -- 눈 더미 같은 장식은 막지 않음

	-- 사물의 가운데, 나와 가장 가까운 부분(살짝 안쪽), 윗면 가운데 중 하나라도 보이면 닿음
	local half = size / 2
	local offset = center:PointToObjectSpace(root.Position)
	local nearest = center:PointToWorldSpace(Vector3.new(
		math.clamp(offset.X, -half.X, half.X), math.clamp(offset.Y, -half.Y, half.Y), math.clamp(offset.Z, -half.Z, half.Z)))
	local height = (math.abs(center.RightVector.Y) * size.X + math.abs(center.UpVector.Y) * size.Y + math.abs(center.LookVector.Y) * size.Z) / 2 -- 누워 있어도 맞는 높이의 절반
	local points = { center.Position, nearest:Lerp(center.Position, 0.3), center.Position + Vector3.new(0, height, 0) }
	for _, eye in EYES do
		local from = root.Position + eye
		for _, point in points do
			local hit = workspace:Raycast(from, point - from, params)
			if not hit or (hit.Position - point).Magnitude <= TOLERANCE then
				return true
			end
		end
	end
	return false
end

return Reach
