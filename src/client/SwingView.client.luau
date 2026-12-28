-- StarterPlayer -> StarterPlayerScripts -> SwingView (LocalScript)
-- 로컬 파일: src/client/SwingView.client.luau
--
-- 누가 앉아 있는 그네(야외시설)를 앞뒤로 흔듦. 서버의 그네와 캐릭터는 그대로 있고 내 화면에서만 움직임
--   앉는 판에는 태그 "SwingSeat" 가 붙어 있고, 줄은 앉는 판 안에 들어 있음 (FacilityShapes)
--   앉는 판의 속성: Sitter = 앉은 사람의 UserId (없으면 nil), Pose = 앉는 판에서 잰 몸통의 자리 (StaminaService)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local MAX_ANGLE = math.rad(20) -- 가장 크게 흔들릴 때의 각도
local PERIOD = 3.2 -- 한 번 갔다 오는 데 걸리는 시간 (초)
local EASE_SECONDS = 1.6 -- 흔들림이 서서히 커지고 잦아드는 빠르기 (클수록 천천히)
local STOP_ANGLE = math.rad(0.3) -- 이보다 작게 흔들리면 멈춤

-- Rest: 멈춰 있을 때 앉는 판의 자리, Last: 지난번에 옮겨 놓은 자리, Ropes: 줄마다 앉는 판에서 잰 자리, Pivot: 줄이 매달린 곳 (앉는 판에서 잰 자리), Size: 지금 흔들리는 크기
type Swing = { Rest: CFrame, Last: CFrame, Ropes: { [BasePart]: CFrame }, Pivot: CFrame, Size: number }
local swings: { [BasePart]: Swing } = {}

-- 앉아 있는 사람의 몸통. 없으면 nil
local function getSitter(seat: BasePart): BasePart?
	local userId = seat:GetAttribute("Sitter")
	local player = if userId then Players:GetPlayerByUserId(userId) else nil
	local character = player and player:GetAttribute("Resting") == "Chair" and player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function startSwing(seat: BasePart): Swing?
	local ropes, top = {}, 0
	for _, rope in seat:GetChildren() do
		if rope:IsA("BasePart") then
			local offset = seat.CFrame:ToObjectSpace(rope.CFrame)
			ropes[rope] = offset
			top = math.max(top, offset.Position.Y + rope.Size.X / 2) -- 줄은 X 가 길이 방향
		end
	end
	if top == 0 then
		return nil -- 줄이 아직 나타나지 않음
	end
	seat.CanCollide = false -- 흔들리는 판이 옆 사람을 밀지 않게
	return { Rest = seat.CFrame, Last = seat.CFrame, Ropes = ropes, Pivot = CFrame.new(0, top, 0), Size = 0 }
end

local function place(seat: BasePart, swing: Swing, frame: CFrame)
	seat.CFrame = frame
	swing.Last = frame
	for rope, offset in swing.Ropes do
		rope.CFrame = frame * offset
	end
end

-- 카메라가 움직이기 바로 앞에서 옮겨야 앉은 사람의 화면이 떨리지 않음
RunService:BindToRenderStep("SwingView", Enum.RenderPriority.Camera.Value - 10, function(delta: number)
	for _, seat in CollectionService:GetTagged("SwingSeat") do
		if not seat:IsDescendantOf(workspace) then
			continue
		end
		local root = getSitter(seat)
		local swing = swings[seat]
		if not swing then
			if not root then
				continue
			end
			swing = startSwing(seat)
			if not swing then
				continue
			end
			swings[seat] = swing
		elseif not seat.CFrame:FuzzyEq(swing.Last, 0.001) then
			swing.Rest = seat.CFrame -- 맵 에디터로 그네를 옮김
		end
		swing.Size += ((if root then MAX_ANGLE else 0) - swing.Size) * (1 - math.exp(-delta / EASE_SECONDS))
		if not root and swing.Size < STOP_ANGLE then
			place(seat, swing, swing.Rest)
			seat.CanCollide = true
			swings[seat] = nil
			continue
		end
		-- 서버의 시각을 쓰므로 모두의 화면에서 같이 흔들림. 자리마다 조금씩 어긋나게 해서 나란히 앉아도 따로 흔들림
		local turns = workspace:GetServerTimeNow() / PERIOD + (swing.Rest.X + swing.Rest.Z) * 0.07
		local angle = swing.Size * math.sin(turns % 1 * math.pi * 2)
		local frame = swing.Rest * swing.Pivot * CFrame.Angles(angle, 0, 0) * swing.Pivot:Inverse()
		place(seat, swing, frame)
		local pose = seat:GetAttribute("Pose")
		if root and pose then
			root.CFrame = frame * pose
		end
	end
	for seat in swings do
		if not seat:IsDescendantOf(workspace) then -- 지워졌거나 멀어져서 사라짐
			swings[seat] = nil
		end
	end
end)
