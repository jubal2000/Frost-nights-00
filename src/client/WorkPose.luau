-- StarterPlayer -> StarterPlayerScripts -> WorkPose (ModuleScript)
-- 로컬 파일: src/client/WorkPose.luau
--
-- 시간이 걸리는 일을 하는 동안의 몸동작과 효과 (표시만). 플레이어 속성 WorkPose 를 보고 모든 플레이어에게 그림
--   Kindle·Fire: 무릎을 꿇고 돌 두 개를 "탁 탁" 부딪쳐 불꽃을 튀김. 진행될수록 연기가 짙어짐. Kindle 은 쌓아 둔 장작도 그림
--   Craft: 나무망치로 두드림 / Sew: 바느질 / Cook: 그릇을 저음 / Roast: 꼬치를 불에 돌려 구움 / Heal: 팔에 붕대를 감음 / Search: 무릎을 꿇고 잡은 동물을 살핌
--   움직이거나, 총을 겨누거나, 도구를 휘두르는 동안에는 동작을 쉬었다가 멈추면 이어서 함
--   손에 든 장비는 동작을 하는 동안 내 화면에서만 감추고, 대신 간단한 물건을 손에 쥠
--   관절의 각도는 AimPose.GetHands 가 계산하고, 관절에 쓰는 것은 SwingMotion
-- 새 동작을 더하려면 STYLES 에 한 벌 적고, 서버에서 CraftService.StartPose 나 Wait 로 이름을 알려 주면 됨

local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local AimPose = require(script.Parent:WaitForChild("AimPose"))

local WorkPose = {}

local V = Vector3.new
local BLEND_SECONDS = 0.25 -- 자세로 바뀌거나 돌아오는 데 걸리는 시간 (초)
local STILL_SPEED = 1 -- 이보다 빠르면 움직이는 것 (스터드/초)
local SEE_DISTANCE = 150 -- 이보다 먼 플레이어는 그리지 않음 (스터드)
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local TAP_SOUND = "rbxasset://sounds/action_jump_land.mp3"

local WOOD, DARK_WOOD = Color3.fromRGB(158, 112, 70), Color3.fromRGB(94, 64, 44)
local STONE, IRON = Color3.fromRGB(150, 152, 158), Color3.fromRGB(78, 82, 92)
local CLOTH, WHITE = Color3.fromRGB(196, 92, 84), Color3.fromRGB(244, 244, 240)

-- 손에 쥐는 물건의 조각. 손 기준으로 -Y 가 손끝, 팔을 앞으로 뻗었을 때 -Z 가 위
type Piece = { Hand: string, Size: Vector3, At: CFrame, Color: Color3, Material: Enum.Material, Shape: Enum.PartType? }
local function piece(hand: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?): Piece
	return { Hand = hand, Size = size, At = at, Color = color, Material = material, Shape = shape }
end
local ALONG_Z = CFrame.Angles(0, math.pi / 2, 0) -- 원기둥(기본은 X 방향)을 Z 방향으로
local ALONG_Y = CFrame.Angles(0, 0, math.pi / 2)
local DRAPE = CFrame.Angles(math.rad(-50), 0, 0) -- 손에서 아래로 늘어진 천
local HAMMER = CFrame.new(0, -0.15, 0) * CFrame.Angles(math.rad(-50), 0, 0) -- 망치 자루가 손에서 앞으로 기울어진 방향
local Wood, Rock, Fabric, Smooth = Enum.Material.Wood, Enum.Material.Slate, Enum.Material.Fabric, Enum.Material.SmoothPlastic
local Rod, Ball = Enum.PartType.Cylinder, Enum.PartType.Ball

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- 때리는 순간(taps)에 1 이 되고 그 앞뒤로 0 이 되는 값. 빠르게 다가가서 천천히 돌아옴
local function strike(time: number, taps: { number }): number
	local near = 0
	for _, tap in taps do
		local offset = time - tap
		near = math.max(near, if offset < 0 then 1 - smooth(-offset / 0.12) else 1 - smooth(offset / 0.2))
	end
	return near
end

-- Cycle: 한 번 되풀이하는 시간(초), Taps: 부딪치는 순간, Move: 그 시각의 두 손
type Style = { Cycle: number, Taps: { number }, Pieces: { Piece }, IsFire: boolean?, HasPile: boolean?, HasSteam: boolean?, Move: (number) -> AimPose.Hands }

local FIRE_TAPS = { 0.35, 0.68 } -- 탁 탁, 그리고 잠깐 쉼
local FIRE: Style = {
	Cycle = 1.25, Taps = FIRE_TAPS, IsFire = true,
	Pieces = {
		piece("RightHand", V(0.34, 0.4, 0.32), CFrame.new(0, -0.26, 0) * CFrame.Angles(0.3, 0.4, 0.2), STONE, Rock),
		piece("LeftHand", V(0.36, 0.36, 0.4), CFrame.new(0, -0.26, 0) * CFrame.Angles(0.2, -0.3, 0.4), IRON, Rock),
	},
	Move = function(time)
		local hit = strike(time, FIRE_TAPS)
		return {
			Right = V(0.62, -0.62, -0.85):Lerp(V(0.27, -0.93, -0.95), hit), Left = V(-0.3, -1, -0.95) + V(0, -0.05, 0) * hit,
			RightBend = 0, LeftBend = 0, Lean = 20 + 4 * hit, Nod = 34, Twist = -4 + 6 * hit, IsKneeling = true,
		}
	end,
}
local KINDLE = table.clone(FIRE)
KINDLE.HasPile = true

local CRAFT_TAPS = { 0.45 }
local STYLES: { [string]: Style } = {
	Fire = FIRE,
	Kindle = KINDLE,
	Craft = {
		Cycle = 0.75, Taps = CRAFT_TAPS,
		Pieces = {
			piece("RightHand", V(1.05, 0.13, 0.13), HAMMER * CFrame.new(0, 0, -0.35) * ALONG_Z, WOOD, Wood, Rod),
			piece("RightHand", V(0.62, 0.42, 0.42), HAMMER * CFrame.new(0, 0, -0.88) * ALONG_Y, DARK_WOOD, Wood, Rod),
			piece("LeftHand", V(0.95, 0.24, 0.24), CFrame.new(0.1, -0.3, -0.12), WOOD, Wood, Rod),
		},
		Move = function(time)
			local hit = strike(time, CRAFT_TAPS)
			return {
				Right = V(0.5, -0.25, -0.5):Lerp(V(0.2, -0.5, -0.42), hit), Left = V(-0.3, -0.98, -0.95),
				RightBend = -75 * hit, LeftBend = 0, Lean = 7 + 3 * hit, Nod = 24, Twist = 0, IsKneeling = false,
			}
		end,
	},
	Sew = {
		Cycle = 1.4, Taps = {},
		Pieces = {
			piece("LeftHand", V(0.95, 0.75, 0.08), CFrame.new(0.2, -0.36, 0.08) * DRAPE, CLOTH, Fabric),
			piece("LeftHand", V(0.5, 0.35, 0.1), CFrame.new(0.25, -0.38, 0.06) * DRAPE, WHITE, Smooth), -- 덧댄 천
			piece("RightHand", V(0.4, 0.05, 0.05), CFrame.new(0, -0.35, 0) * ALONG_Y, WHITE, Enum.Material.Metal, Rod),
		},
		Move = function(time)
			local pull = smooth(math.sin(time / 1.4 * math.pi) ^ 2) -- 바늘을 꽂았다가 실을 위로 당김
			return {
				Right = V(0.22, -0.8, -0.85):Lerp(V(0.72, -0.3, -0.85), pull), Left = V(-0.3, -0.85, -0.95),
				RightBend = -10 + 30 * pull, LeftBend = 0, Lean = 5, Nod = 26 - 6 * pull, Twist = 0, IsKneeling = false,
			}
		end,
	},
	Cook = {
		Cycle = 1.2, Taps = {}, HasSteam = true,
		Pieces = {
			piece("LeftHand", V(0.36, 1.1, 1.1), CFrame.new(0.32, -0.55, -0.12) * ALONG_Z, IRON, Smooth, Rod),
			piece("LeftHand", V(0.06, 0.94, 0.94), CFrame.new(0.32, -0.55, -0.29) * ALONG_Z, Color3.fromRGB(206, 128, 66), Smooth, Rod), -- 끓는 음식
			piece("RightHand", V(1.1, 0.1, 0.1), CFrame.new(0, -0.6, 0.05) * ALONG_Y, WOOD, Wood, Rod),
		},
		Move = function(time)
			local angle = time / 1.2 * math.pi * 2
			return {
				Right = V(0.38 + math.cos(angle) * 0.14, -0.2, -0.75 + math.sin(angle) * 0.14), Left = V(-0.35, -0.98, -0.72),
				RightBend = -82, LeftBend = 0, Lean = 6, Nod = 26, Twist = 0, IsKneeling = false,
			}
		end,
	},
	Roast = {
		Cycle = 3, Taps = {},
		Pieces = {
			piece("RightHand", V(2.2, 0.09, 0.09), CFrame.new(0, -1, 0) * ALONG_Y, WOOD, Wood, Rod),
			piece("RightHand", V(0.5, 0.62, 0.44), CFrame.new(0, -1.85, 0), Color3.fromRGB(150, 84, 52), Smooth, Ball),
		},
		Move = function(time)
			local sway = math.sin(time / 3 * math.pi * 2)
			return {
				Right = V(0.3 + sway * 0.06, -0.72, -1 + sway * 0.08), Left = V(-0.12 + sway * 0.06, -0.9, -0.9),
				RightBend = -6 + 5 * sway, LeftBend = 0, Lean = 8, Nod = 18, Twist = 0, IsKneeling = false,
			}
		end,
	},
	Search = {
		Cycle = 1.6, Taps = {},
		Pieces = { -- 끝이 뭉툭한 손질 도구
			piece("RightHand", V(0.5, 0.15, 0.15), CFrame.new(0, -0.3, 0) * ALONG_Z, WOOD, Wood, Rod),
			piece("RightHand", V(0.08, 0.2, 0.5), CFrame.new(0, -0.3, -0.48), IRON, Smooth),
		},
		Move = function(time)
			local sway = math.sin(time / 1.6 * math.pi * 2) -- 왼손으로 누르고 오른손을 앞뒤로 움직임
			return {
				Right = V(0.32 + sway * 0.1, -0.95, -0.85 - sway * 0.2), Left = V(-0.34, -1, -0.95),
				RightBend = 0, LeftBend = 0, Lean = 22 + 2 * sway, Nod = 34, Twist = 3 * sway, IsKneeling = true,
			}
		end,
	},
	Heal = {
		Cycle = 0.9, Taps = {},
		Pieces = {
			piece("RightHand", V(0.36, 0.4, 0.4), CFrame.new(0, -0.3, 0), WHITE, Smooth, Rod),
			piece("LeftLowerArm", V(0.5, 1.06, 1.06), CFrame.new(0, -0.12, 0) * ALONG_Y, WHITE, Smooth, Rod), -- 감은 붕대. 굵기는 팔에 맞춤 (makePieces)
		},
		Move = function(time)
			local angle = time / 0.9 * math.pi * 2 -- 왼팔 둘레를 돎
			return {
				Right = V(0.42 + math.cos(angle) * 0.1, -0.72 + math.sin(angle) * 0.26, -0.72 - math.cos(angle) * 0.14), Left = V(0.12, -0.72, -1.15),
				RightBend = 0, LeftBend = 0, Lean = 5, Nod = 24, Twist = 0, IsKneeling = false,
			}
		end,
	},
}

type Work = {
	Character: Model, Name: string, Style: Style, Weight: number, Time: number, Parts: { BasePart }, Hidden: { [Instance]: boolean },
	Sparks: ParticleEmitter?, Light: PointLight?, Sound: Sound?, Smoke: ParticleEmitter?, Ember: BasePart?, Spot: Vector3?,
}
local works: { [Player]: Work } = {}

-- 물건과 효과 -----------------------------------------------------------------
local function makePart(size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Name = "WorkPiece"
	part.CanCollide, part.CanTouch, part.CanQuery, part.Massless = false, false, false, true
	part.Shape = shape or Enum.PartType.Block
	part.Size, part.Color, part.Material = size, color, material
	return part
end

local function makePieces(work: Work)
	for _, info in work.Style.Pieces do
		local hand = work.Character:FindFirstChild(info.Hand)
		if not hand or not hand:IsA("BasePart") then
			continue
		end
		local size = info.Size
		if info.Hand == "LeftLowerArm" then -- 옷 위에 감기게 팔보다 조금 굵게
			local thick = math.max(hand.Size.X, hand.Size.Z) * 1.35
			size = V(size.X, thick, thick)
		end
		local part = makePart(size, info.Color, info.Material, info.Shape)
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1, weld.C0 = hand, part, info.At
		weld.Parent = part
		part.CFrame = hand.CFrame * info.At
		part.Parent = Workspace
		table.insert(work.Parts, part)
	end
end

local function makeSmoke(parent: Instance, rate: number, size: number): ParticleEmitter
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = SMOKE
	smoke.Color = ColorSequence.new(Color3.fromRGB(214, 218, 224))
	smoke.Size = NumberSequence.new(size, size * 3)
	smoke.Transparency = NumberSequence.new(0.6, 1)
	smoke.Lifetime = NumberRange.new(0.9, 1.6)
	smoke.Speed = NumberRange.new(1, 2)
	smoke.SpreadAngle = Vector2.new(12, 12)
	smoke.Rate = rate
	smoke.Parent = parent
	return smoke
end

local function makeFireEffects(work: Work)
	local stone = work.Parts[2] -- 왼손의 돌에서 불꽃이 튐
	if stone then
		local point = Instance.new("Attachment")
		point.Name = "Sparks"
		point.Parent = stone
		local sparks = Instance.new("ParticleEmitter")
		sparks.Enabled = false
		sparks.Texture = SPARK
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 196, 84), Color3.fromRGB(255, 84, 16))
		sparks.Size = NumberSequence.new(0.34, 0)
		sparks.Lifetime = NumberRange.new(0.25, 0.6)
		sparks.Speed = NumberRange.new(4, 11)
		sparks.SpreadAngle = Vector2.new(38, 38)
		sparks.Acceleration = V(0, -18, 0)
		sparks.LightEmission, sparks.LightInfluence = 0.5, 0
		sparks.Parent = point
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = Color3.fromRGB(255, 160, 70), 10, 0
		light.Parent = stone
		local sound = Instance.new("Sound")
		sound.SoundId = TAP_SOUND
		sound.Volume, sound.RollOffMaxDistance = 0.5, 60
		sound.Parent = stone
		work.Sparks, work.Light, work.Sound = sparks, light, sound
	end
	local spot = work.Spot
	if not spot then
		return
	end
	local function addStill(part: BasePart, frame: CFrame)
		part.Anchored, part.CFrame, part.Parent = true, frame, Workspace
		table.insert(work.Parts, part)
	end
	local base = makePart(V(0.2, 0.2, 0.2), WOOD, Smooth)
	base.Transparency = 1
	addStill(base, CFrame.new(spot + V(0, 0.4, 0)))
	work.Smoke = makeSmoke(base, 0, 0.35)
	if work.Style.HasPile then
		for index = 1, 5 do -- 서로 기대어 세운 장작
			local turn = CFrame.new(spot) * CFrame.Angles(0, index / 5 * math.pi * 2, 0)
			local log = makePart(V(1.5, 0.26, 0.26), if index % 2 == 0 then WOOD else DARK_WOOD, Wood, Rod)
			addStill(log, turn * CFrame.new(0.42, 0.5, 0) * CFrame.Angles(0, 0, math.rad(130)))
		end
		local ember = makePart(V(0.7, 0.7, 0.7), Color3.fromRGB(255, 110, 30), Enum.Material.Neon, Ball) -- 점점 달아오르는 불씨
		ember.Transparency = 1
		addStill(ember, CFrame.new(spot + V(0, 0.2, 0)))
		work.Ember = ember
	end
end

-- 손에 든 장비를 내 화면에서 감춤. 횃불의 불빛은 그대로 두어 어두운 곳에서도 보임
local function hideTool(work: Work)
	local tool = work.Character:FindFirstChildOfClass("Tool")
	for _, object in if tool then tool:GetDescendants() else {} do
		if object:IsA("BasePart") then
			object.LocalTransparencyModifier = 1
			work.Hidden[object] = true
		elseif (object:IsA("ParticleEmitter") or object:IsA("Fire")) and object.Enabled then
			object.Enabled = false
			work.Hidden[object] = true
		end
	end
end
local function showTool(work: Work)
	for object in work.Hidden do
		if object:IsA("BasePart") then
			object.LocalTransparencyModifier = 0
		else
			(object :: any).Enabled = true
		end
	end
	table.clear(work.Hidden)
end

local function clearPieces(work: Work)
	if work.Smoke and work.Smoke.Parent then -- 피어오르던 연기는 저절로 사라지게 남겨 둠
		local base = work.Smoke.Parent
		work.Smoke.Enabled = false
		table.remove(work.Parts, table.find(work.Parts, base :: BasePart))
		Debris:AddItem(base, 2)
	end
	for _, part in work.Parts do
		part:Destroy()
	end
	table.clear(work.Parts)
	work.Sparks, work.Light, work.Sound, work.Smoke, work.Ember = nil, nil, nil, nil, nil
	showTool(work)
end

-- 두 물건이 부딪치는 순간
local function onTap(work: Work)
	local sound = work.Sound
	if sound then
		sound.PlaybackSpeed = 2.4 + math.random() * 0.4 -- 높게 틀어 "탁" 하는 짧은 소리로
		sound:Play()
	end
	local sparks, light = work.Sparks, work.Light
	if sparks and light then
		local point = sparks.Parent :: Attachment
		local toward = if work.Spot then work.Spot - point.WorldPosition else -Vector3.yAxis
		local up = (toward.Unit + V(0, 0.35, 0)).Unit -- 입자는 Attachment 의 위쪽으로 나감
		local side = up:Cross(V(0.31, 0.2, 0.93)).Unit
		point.WorldCFrame = CFrame.fromMatrix(point.WorldPosition, side, up)
		sparks:Emit(16)
		light.Brightness = 3
	end
end

-- 진행 ------------------------------------------------------------------------
-- 매 프레임, 캐릭터마다 한 번. isBusy: 겨누거나 휘두르는 중
-- 돌려주는 값: 관절마다의 값과 섞는 정도(0~1). 하는 일이 없으면 nil
function WorkPose.Update(player: Player, character: Model, isBusy: boolean, dt: number): ({ [any]: CFrame }?, number)
	local name = player:GetAttribute("WorkPose") or ""
	local work = works[player]
	if work and (work.Character ~= character or (name ~= "" and name ~= work.Name)) then -- 다시 태어났거나 다른 일을 시작함
		clearPieces(work)
		works[player], work = nil, nil :: any
	end
	if not work then
		local style = STYLES[name]
		if not style then
			return nil, 0
		end
		work = { Character = character, Name = name, Style = style, Weight = 0, Time = 0, Parts = {}, Hidden = {}, Spot = player:GetAttribute("WorkSpot") }
		works[player] = work
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local camera = Workspace.CurrentCamera
	local isShown = name ~= "" and not isBusy and root ~= nil and root:IsA("BasePart") and root.AssemblyLinearVelocity.Magnitude < STILL_SPEED
		and (player:GetAttribute("Carrying") or "") == "" and player:GetAttribute("Resting") ~= "Bed" and not player:GetAttribute("Downed")
		and camera ~= nil and (camera.CFrame.Position - root.Position).Magnitude < SEE_DISTANCE
	work.Weight = math.clamp(work.Weight + (if isShown then dt else -dt) / BLEND_SECONDS, 0, 1)
	if work.Weight <= 0 then
		clearPieces(work)
		if name == "" then
			works[player] = nil
		end
		return nil, 0
	end

	local style = work.Style
	local before = work.Time
	work.Time += dt
	local hands = style.Move(work.Time % style.Cycle)
	if (player:GetAttribute("Resting") or "") ~= "" then
		hands.IsKneeling = false -- 앉아서 하는 중
	end
	local turns = AimPose.GetHands(character, hands)
	if not turns then
		return nil, 0 -- 옛 몸(R6)이나 덜 불러온 캐릭터
	end
	if isShown and #work.Parts == 0 then
		makePieces(work)
		if style.IsFire then
			makeFireEffects(work)
		elseif style.HasSteam and work.Parts[2] then
			makeSmoke(work.Parts[2], 5, 0.3)
		end
	end
	if #work.Parts > 0 then
		hideTool(work)
	end
	for _, tap in style.Taps do
		if isShown and math.floor((work.Time - tap) / style.Cycle) > math.floor((before - tap) / style.Cycle) then
			onTap(work)
		end
	end
	if work.Light then
		work.Light.Brightness = math.max(0, work.Light.Brightness - dt * 24)
	end
	if work.Smoke then -- 진행될수록 연기가 짙어지고 불씨가 달아오름
		local passed = Workspace:GetServerTimeNow() - (player:GetAttribute("CraftStartedAt") or 0)
		local ratio = math.clamp(passed / math.max(0.1, player:GetAttribute("CraftSeconds") or 1), 0, 1)
		work.Smoke.Rate = ratio * 14
		if work.Ember then
			work.Ember.Transparency = 1 - ratio * 0.8
		end
	end
	return turns, smooth(work.Weight)
end

-- 나갔거나 캐릭터가 없어진 플레이어의 것을 치움
function WorkPose.Clean()
	for player, work in works do
		if not player.Parent or player.Character ~= work.Character or not work.Character.Parent then
			clearPieces(work)
			works[player] = nil
		end
	end
end

return WorkPose
