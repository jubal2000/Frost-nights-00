-- ServerScriptService -> RejoinService (ModuleScript)
-- 로컬 파일: src/server/RejoinService.luau
--
-- 나갔다가 같은 판에 다시 들어온 플레이어를 나가기 전 상태로 되돌림
--   나갈 때(Save) 상태·가방·장비·스킬과 서 있던 자리를 서버의 메모리에 적어 두고, 다시 들어오면(Restore) 그대로 돌려줌
--   기절한 채로 나가면 기절한 채로 돌아옴. 심폐소생술을 할 수 있는 시간과 상처 감염의 시간은 나가 있는 동안에도 흐름
--   새 판이 시작되면(Clear) 모두 잊음. 서버가 닫혀도 사라짐 (DataStore 에 저장하지 않음)

local Players = game:GetService("Players")

local RejoinService = {}

-- 적어 두는 플레이어 속성. 여기에 없는 것(체감온도, 쉬는 중인지 등)은 생존 계산 때 다시 정해짐
local SAVED = {
	HP = true, Warmth = true, Hunger = true, Starving = true, Stamina = true, Damp = true,
	Downed = true, DownUntil = true, SleepSpot = true,
	Fracture = true, Bleeding = true, InfectedUntil = true, SevereWound = true, Parasite = true, FoodPoisonUntil = true,
	Vitamin = true, ScurvyRisk = true, Scurvy = true,
	Capacity = true, HeldSlot = true, BaitChoice = true, RawMeatWarned = true, Shortcuts = true,
}
local SAVED_PATTERNS = { "^Slot%d+$", "^Equip_", "^Skill_", "^SkillUses_", "^Tutorial", "^Recipe_", "^Buff" } -- 가방 칸, 장착 칸, 스킬, 임무, 배운 고급요리, 요리의 효과

local function isSaved(name: string): boolean
	if SAVED[name] then
		return true
	end
	for _, pattern in SAVED_PATTERNS do
		if string.find(name, pattern) then
			return true
		end
	end
	return false
end

type Record = { Attributes: { [string]: any }, Spot: CFrame? }
local records: { [number]: Record } = {} -- UserId → 이번 판에서 나갈 때의 상태
local spots: { [Player]: CFrame } = {} -- 마지막으로 바닥에 서 있던 자리
local coming: { [Player]: CFrame } = {} -- 돌아왔지만 아직 나가기 전의 자리로 옮기지 않은 사람

-- 생존 계산 때마다 부름. 바닥에 서 있거나 기절해 있으면 그 자리를 기억함
function RejoinService.Track(player: Player, root: BasePart)
	if player:GetAttribute("Downed") then
		local last = spots[player]
		spots[player] = CFrame.new(root.Position) * (if last then last.Rotation else CFrame.identity) -- 누워 있으므로 방향은 서 있던 때의 것
		return
	elseif (player:GetAttribute("Resting") or "") ~= "" then
		return -- 침대나 의자 위 대신, 쉬기 전에 서 있던 자리를 남겨 둠
	end
	local ignored: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignored, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true
	params.IgnoreWater = true
	if workspace:Raycast(root.Position, Vector3.new(0, -6, 0), params) then
		local _, turn = root.CFrame:ToOrientation()
		spots[player] = CFrame.new(root.Position) * CFrame.Angles(0, turn, 0)
	end
end

-- 나갈 때 부름. isRunning: 판이 진행 중인지 (끝난 판의 상태는 적어 둘 필요가 없음)
function RejoinService.Save(player: Player, isRunning: boolean)
	local spot = coming[player] or spots[player]
	coming[player], spots[player] = nil, nil
	if not isRunning then
		records[player.UserId] = nil
		return
	end
	local attributes = {}
	for name, value in player:GetAttributes() do
		if isSaved(name) then
			attributes[name] = value
		end
	end
	records[player.UserId] = { Attributes = attributes, Spot = spot }
end

-- 이번 판에 있다가 나갔던 사람인지
function RejoinService.Has(player: Player): boolean
	return records[player.UserId] ~= nil
end

-- 나가기 전 상태로 되돌림. 이번 판에 처음 온 사람이면 false
function RejoinService.Restore(player: Player): boolean
	local record = records[player.UserId]
	if not record then
		return false
	end
	for name, value in record.Attributes do
		player:SetAttribute(name, value)
	end
	coming[player] = record.Spot
	return true
end

-- 아직 나가기 전의 자리로 옮기는 중인지
function RejoinService.IsComing(player: Player): boolean
	return coming[player] ~= nil
end

-- 새로 생긴 캐릭터를 나가기 전의 자리로 옮김. 주변 땅을 내려받는 동안 기다릴 수 있음
function RejoinService.Place(player: Player, character: Model)
	local spot = coming[player]
	if not spot then
		return
	end
	pcall(player.RequestStreamAroundAsync, player, spot.Position, 5) -- 땅이 없어서 떨어지지 않게 (스트리밍)
	if coming[player] ~= spot or player.Character ~= character then
		return -- 기다리는 사이에 새 판이 시작됐거나, 나갔거나, 캐릭터가 바뀜
	end
	character:PivotTo(spot + Vector3.new(0, 2, 0)) -- 바닥에 끼지 않게 조금 위에
	coming[player] = nil
end

-- 새 판: 지난 판의 기록을 모두 잊음
function RejoinService.Clear()
	table.clear(records)
	table.clear(spots)
	table.clear(coming)
end

return RejoinService
