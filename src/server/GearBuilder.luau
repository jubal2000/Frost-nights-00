-- ServerScriptService -> GearBuilder (ModuleScript)
-- 로컬 파일: src/server/GearBuilder.luau
--
-- 손에 드는 장비를 만듦. 모양은 Blender 로 만든 모델(GearMeshes)이고, 아직 Studio 로 가져오지 않았으면 아래의 코드로 만든 모양
-- Tool 을 캐릭터에 넣으면 로블록스가 손에 붙이고 팔을 들어 줌
-- 방향: 손이 (0, 0, 0), 위쪽이 +Y, 캐릭터 앞쪽이 -Z
-- 2등급부터는 쇠와 황동 부분에 등급 색이 섞임

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local GearMeshes = require(ReplicatedStorage:WaitForChild("GearMeshes"))
local ItemLooks = require(ReplicatedStorage:WaitForChild("ItemLooks"))

local GearBuilder = {}

-- 색은 가방의 그림과 함께 쓰므로 ItemLooks 에 있음
local C = ItemLooks.GearColors
local WOOD, DARK_WOOD, LEATHER, STEEL, EDGE, BLACK, BRASS, OLIVE = C.Wood, C.DarkWood, C.Leather, C.Steel, C.Edge, C.Black, C.Brass, C.Olive
local V = Vector3.new
local W, M, P, F = Enum.Material.Wood, Enum.Material.Metal, Enum.Material.SmoothPlastic, Enum.Material.Fabric

-- 낚싯대: 손에서 distance 만큼 떨어진 자리. 앞으로 40도 기울어짐
local ROD_TILT = -40
local function rod(distance: number): Vector3
	return Vector3.new(0, distance * math.cos(math.rad(ROD_TILT)), distance * math.sin(math.rad(ROD_TILT)))
end

-- { 크기, 손에서의 위치, 색, 재질, 앞뒤로 기울인 각도(생략하면 0), 모양 }. 첫 번째가 손잡이
-- 모양: 생략하면 상자, "X"·"Y"·"Z" 는 그 방향으로 긴 둥근 막대, "Ball" 은 타원
local SHAPES = {
	Rifle = {
		{ V(0.25, 0.7, 0.35), V(0, 0, 0), WOOD, W, 14 },
		{ V(0.32, 0.36, 2.2), V(0, 0.42, -0.9), WOOD, W }, -- 앞 총열덮개
		{ V(0.24, 0.34, 0.9), V(0, 0.32, 0.7), WOOD, W, 8 }, -- 개머리판으로 이어지는 목
		{ V(0.28, 0.62, 1.1), V(0, 0.1, 1.5), WOOD, W, 8 },
		{ V(0.3, 0.72, 0.12), V(0, 0.02, 2.06), BLACK, P, 8 }, -- 어깨받이
		{ V(0.17, 0.17, 2.6), V(0, 0.62, -2.2), BLACK, M, 0, "Z" }, -- 총열
		{ V(0.22, 0.22, 0.3), V(0, 0.62, -3.4), STEEL, M, 0, "Z" },
		{ V(0.26, 0.28, 1.2), V(0, 0.62, 0), STEEL, M }, -- 몸통
		{ V(0.4, 0.1, 0.1), V(0.25, 0.62, 0.3), STEEL, M, 0, "X" }, -- 노리쇠
		{ V(0.17, 0.17, 0.17), V(0.46, 0.58, 0.3), BLACK, M, 0, "Ball" },
		{ V(0.08, 0.06, 0.4), V(0, -0.02, -0.34), BLACK, M }, -- 방아쇠울
		{ V(0.05, 0.2, 0.06), V(0, 0.1, -0.3), STEEL, M, -12 },
		{ V(0.36, 0.4, 0.1), V(0, 0.44, -1.7), BLACK, M }, -- 총열을 묶은 띠
		{ V(0.06, 0.16, 0.08), V(0, 0.8, -3.35), BLACK, M }, -- 가늠쇠
		{ V(0.2, 0.12, 0.12), V(0, 0.82, -0.4), BLACK, M }, -- 가늠자
		{ V(0.06, 0.05, 2.9), V(0, -0.14, 0.2), LEATHER, F, 3 }, -- 멜빵
	},
	FineRifle = { -- 검은 총열이 더 길고 큰 조준경이 달림
		{ V(0.25, 0.7, 0.35), V(0, 0, 0), BLACK, P, 14 },
		{ V(0.34, 0.38, 2.2), V(0, 0.44, -1.1), OLIVE, P },
		{ V(0.3, 0.42, 1.4), V(0, 0.46, 0.2), BLACK, M },
		{ V(0.26, 0.32, 0.8), V(0, 0.36, 1), OLIVE, P },
		{ V(0.3, 0.72, 1), V(0, 0.16, 1.7), OLIVE, P },
		{ V(0.28, 0.16, 0.8), V(0, 0.6, 1.6), BLACK, P }, -- 볼 받침
		{ V(0.32, 0.8, 0.12), V(0, 0.12, 2.24), BLACK, P },
		{ V(0.19, 0.19, 3), V(0, 0.6, -2.8), BLACK, M, 0, "Z" },
		{ V(0.28, 0.28, 0.5), V(0, 0.6, -4.1), STEEL, M, 0, "Z" }, -- 소염기
		{ V(0.24, 0.6, 0.45), V(0, 0.02, -0.75), BLACK, M, -8 }, -- 탄창
		{ V(0.24, 0.24, 1.5), V(0, 1, -0.2), BLACK, M, 0, "Z" }, -- 조준경
		{ V(0.36, 0.36, 0.4), V(0, 1, -1.05), BLACK, M, 0, "Z" },
		{ V(0.32, 0.32, 0.3), V(0, 1, 0.65), BLACK, M, 0, "Z" },
		{ V(0.3, 0.3, 0.04), V(0, 1, -1.26), Color3.fromRGB(110, 170, 220), Enum.Material.Glass, 0, "Z" },
		{ V(0.14, 0.18, 0.14), V(0, 1.18, -0.2), STEEL, M, 0, "Y" }, -- 조절 나사
		{ V(0.16, 0.24, 0.16), V(0, 0.8, -0.6), STEEL, M },
		{ V(0.16, 0.24, 0.16), V(0, 0.8, 0.25), STEEL, M },
		{ V(0.4, 0.1, 0.1), V(0.27, 0.6, 0.35), STEEL, M, 0, "X" },
		{ V(0.18, 0.18, 0.18), V(0.48, 0.56, 0.35), BLACK, M, 0, "Ball" },
		{ V(0.08, 0.06, 0.4), V(0, -0.02, -0.34), BLACK, M },
		{ V(0.07, 0.07, 1.3), V(-0.13, 0.22, -2.3), STEEL, M, 0, "Z" }, -- 접은 두 다리
		{ V(0.07, 0.07, 1.3), V(0.13, 0.22, -2.3), STEEL, M, 0, "Z" },
	},
	Pistol = {
		{ V(0.24, 0.65, 0.35), V(0, 0, 0), DARK_WOOD, W, 12 },
		{ V(0.24, 0.26, 1.25), V(0, 0.46, -0.38), STEEL, M }, -- 슬라이드
		{ V(0.22, 0.14, 1.1), V(0, 0.28, -0.3), BLACK, M },
		{ V(0.13, 0.13, 0.16), V(0, 0.46, -1.02), BLACK, M, 0, "Z" }, -- 총구
		{ V(0.26, 0.2, 0.05), V(0, 0.46, 0), BLACK, M }, -- 미끄럼 방지 홈
		{ V(0.26, 0.2, 0.05), V(0, 0.46, 0.1), BLACK, M },
		{ V(0.26, 0.2, 0.05), V(0, 0.46, 0.2), BLACK, M },
		{ V(0.06, 0.09, 0.08), V(0, 0.62, -0.92), BLACK, M },
		{ V(0.16, 0.08, 0.08), V(0, 0.62, 0.18), BLACK, M },
		{ V(0.07, 0.05, 0.36), V(0, 0.02, -0.38), BLACK, M },
		{ V(0.05, 0.18, 0.06), V(0, 0.13, -0.32), STEEL, M, -12 },
		{ V(0.28, 0.08, 0.38), V(0, -0.35, 0.08), BLACK, P, 12 },
	},
	Axe = {
		{ V(0.24, 2.8, 0.24), V(0, 0.7, 0), WOOD, W, 0, "Y" },
		{ V(0.25, 0.6, 0.62), V(0, 1.85, -0.12), BLACK, M }, -- 도끼머리
		{ V(0.17, 0.78, 0.36), V(0, 1.85, -0.5), STEEL, M },
		{ V(0.08, 1.02, 0.16), V(0, 1.85, -0.74), EDGE, M },
		{ V(0.28, 0.4, 0.14), V(0, 1.85, 0.24), STEEL, M }, -- 뒷머리
		{ V(0.14, 0.12, 0.2), V(0, 2.13, 0), BRASS, M }, -- 박아 넣은 쐐기
		{ V(0.28, 0.7, 0.28), V(0, -0.25, 0), LEATHER, F, 0, "Y" }, -- 가죽을 감은 손잡이
		{ V(0.3, 0.16, 0.3), V(0, -0.7, 0), DARK_WOOD, W, 0, "Ball" },
	},
	Pickaxe = {
		{ V(0.24, 3, 0.24), V(0, 0.8, 0), WOOD, W, 0, "Y" },
		{ V(0.36, 0.42, 0.5), V(0, 2.1, 0), BLACK, M }, -- 자루를 끼운 가운데
		{ V(0.24, 0.32, 0.75), V(0, 2.06, -0.52), STEEL, M, -12 }, -- 앞뒤로 휘어 내려가는 날
		{ V(0.18, 0.24, 0.65), V(0, 1.86, -1.13), STEEL, M, -24 },
		{ V(0.09, 0.14, 0.45), V(0, 1.62, -1.58), EDGE, M, -34 },
		{ V(0.24, 0.32, 0.75), V(0, 2.06, 0.52), STEEL, M, 12 },
		{ V(0.24, 0.2, 0.65), V(0, 1.86, 1.13), STEEL, M, 24 },
		{ V(0.34, 0.1, 0.35), V(0, 1.66, 1.53), EDGE, M, 30 },
		{ V(0.28, 0.7, 0.28), V(0, -0.25, 0), LEATHER, F, 0, "Y" }, -- 가죽을 감은 손잡이
		{ V(0.3, 0.16, 0.3), V(0, -0.7, 0), DARK_WOOD, W, 0, "Ball" },
	},
	Knife = {
		{ V(0.22, 0.7, 0.28), V(0, 0, 0), LEATHER, F, 0, "Y" },
		{ V(0.24, 0.05, 0.3), V(0, -0.15, 0), BLACK, F, 0, "Y" }, -- 손잡이의 감은 줄
		{ V(0.24, 0.05, 0.3), V(0, 0.02, 0), BLACK, F, 0, "Y" },
		{ V(0.24, 0.05, 0.3), V(0, 0.19, 0), BLACK, F, 0, "Y" },
		{ V(0.26, 0.14, 0.32), V(0, -0.38, 0), STEEL, M, 0, "Ball" },
		{ V(0.24, 0.1, 0.56), V(0, 0.4, 0), BRASS, M },
		{ V(0.08, 0.95, 0.28), V(0, 0.92, 0.01), STEEL, M },
		{ V(0.04, 0.95, 0.1), V(0, 0.92, -0.15), EDGE, M }, -- 날
		{ V(0.06, 0.38, 0.2), V(0, 1.48, 0.02), STEEL, M, 14 }, -- 뾰족한 끝
		{ V(0.1, 0.6, 0.05), V(0, 0.85, 0.04), BLACK, M }, -- 홈
	},
	Bow = {
		{ V(0.22, 0.9, 0.28), V(0, 0, 0), LEATHER, F, 0, "Y" },
		{ V(0.18, 0.95, 0.2), V(0, 0.85, 0.1), WOOD, W, 10, "Y" },
		{ V(0.18, 0.95, 0.2), V(0, -0.85, 0.1), WOOD, W, -10, "Y" },
		{ V(0.14, 0.75, 0.15), V(0, 1.6, 0.34), WOOD, W, 24, "Y" },
		{ V(0.14, 0.75, 0.15), V(0, -1.6, 0.34), WOOD, W, -24, "Y" },
		{ V(0.15, 0.2, 0.15), V(0, 1.95, 0.48), BRASS, M, 24, "Y" }, -- 시위를 건 끝
		{ V(0.15, 0.2, 0.15), V(0, -1.95, 0.48), BRASS, M, -24, "Y" },
		{ V(0.05, 3.9, 0.05), V(0, 0, 0.5), Color3.fromRGB(235, 235, 225), F, 0, "Y" },
		{ V(0.24, 0.07, 0.3), V(0, 0.46, 0.02), BRASS, M, 0, "Y" },
		{ V(0.24, 0.07, 0.3), V(0, -0.46, 0.02), BRASS, M, 0, "Y" },
		{ V(0.08, 0.3, 0.1), V(0, 0, 0.5), LEATHER, F }, -- 화살을 거는 자리
	},
	Hammer = {
		{ V(0.22, 2, 0.22), V(0, 0.5, 0), WOOD, W, 0, "Y" },
		{ V(0.4, 0.44, 0.6), V(0, 1.6, 0), BLACK, M },
		{ V(0.44, 0.44, 0.3), V(0, 1.6, -0.42), STEEL, M, 0, "Z" }, -- 치는 면
		{ V(0.5, 0.5, 0.1), V(0, 1.6, -0.6), EDGE, M, 0, "Z" },
		{ V(0.14, 0.26, 0.55), V(-0.11, 1.56, 0.5), STEEL, M, 18 }, -- 못뽑이
		{ V(0.14, 0.26, 0.55), V(0.11, 1.56, 0.5), STEEL, M, 18 },
		{ V(0.27, 0.8, 0.27), V(0, -0.05, 0), LEATHER, F, 0, "Y" },
		{ V(0.29, 0.06, 0.29), V(0, 0.36, 0), BLACK, F, 0, "Y" },
	},
	Torch = { -- 두 번째 파트에 불꽃이 붙음
		{ V(0.26, 2, 0.26), V(0, 0.5, 0), WOOD, W, 0, "Y" },
		{ V(0.46, 0.6, 0.46), V(0, 1.7, 0), Color3.fromRGB(70, 52, 40), F, 0, "Y" },
		{ V(0.52, 0.1, 0.52), V(0, 1.5, 0), Color3.fromRGB(116, 92, 66), F, 6, "Y" }, -- 감은 천과 끈
		{ V(0.52, 0.1, 0.52), V(0, 1.7, 0), Color3.fromRGB(116, 92, 66), F, -6, "Y" },
		{ V(0.42, 0.3, 0.42), V(0, 2, 0), Color3.fromRGB(36, 30, 28), F, 0, "Ball" }, -- 그을린 끝
		{ V(0.3, 0.12, 0.3), V(0, 1.36, 0), BLACK, M, 0, "Y" },
		{ V(0.28, 0.1, 0.28), V(0, -0.45, 0), DARK_WOOD, W, 0, "Y" },
	},
	FishingRod = { -- 나뭇가지를 이어 만든 낚싯대. 끝으로 갈수록 가늘어짐
		{ V(0.24, 1.2, 0.24), V(0, 0, 0), LEATHER, F, ROD_TILT, "Y" },
		{ V(0.28, 0.12, 0.28), rod(-0.62), DARK_WOOD, W, ROD_TILT, "Y" },
		{ V(0.18, 2.2, 0.18), rod(1.6), WOOD, W, ROD_TILT, "Y" },
		{ V(0.12, 2.2, 0.12), rod(3.7), WOOD, W, ROD_TILT, "Y" },
		{ V(0.07, 1.8, 0.07), rod(5.6), DARK_WOOD, W, ROD_TILT, "Y" },
		{ V(0.22, 0.14, 0.22), rod(2.65), Color3.fromRGB(222, 214, 196), F, ROD_TILT, "Y" }, -- 이은 자리를 감은 천
		{ V(0.16, 0.12, 0.16), rod(4.75), Color3.fromRGB(222, 214, 196), F, ROD_TILT, "Y" },
		{ V(0.34, 0.46, 0.46), rod(0.95) + V(0, -0.2, -0.22), DARK_WOOD, W, 0, "X" }, -- 줄을 감은 나무 실패
		{ V(0.24, 0.5, 0.5), rod(0.95) + V(0, -0.2, -0.22), Color3.fromRGB(235, 235, 225), F, 0, "X" },
		{ V(0.3, 0.06, 0.06), rod(0.95) + V(0.28, -0.2, -0.22), STEEL, M, 0, "X" }, -- 손잡이
	},
}

-- 둥근 막대: 로블록스의 원기둥은 X 방향이 길이라서 크기를 바꿔 적고 돌림
local TURNS = { X = CFrame.new(), Y = CFrame.Angles(0, 0, math.pi / 2), Z = CFrame.Angles(0, math.pi / 2, 0) }

local function applyShape(part: Part, size: Vector3, kind: string?): CFrame
	part.Size = size
	if kind == "Ball" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
		return CFrame.new()
	elseif not kind then
		return CFrame.new()
	end
	part.Shape = Enum.PartType.Cylinder
	part.Size = if kind == "Y" then V(size.Y, size.X, size.Z) elseif kind == "Z" then V(size.Z, size.Y, size.X) else size
	return TURNS[kind]
end

-- 총알과 화살이 나가는 자리 (손 기준)
local MUZZLES = {
	Rifle = Vector3.new(0, 0.6, -3.5),
	FineRifle = Vector3.new(0, 0.6, -4.4),
	Pistol = Vector3.new(0, 0.42, -1),
	Bow = Vector3.new(0, 0, -0.6),
	FishingRod = rod(6.5), -- 낚싯줄이 시작되는 끝
}

-- 보이지 않는 손잡이에 Blender 모델을 붙임
local function addMeshes(tool: Tool, handle: BasePart, shapeId: string, tier: number, gripPosition: Vector3)
	for _, name in GearMeshes.GetNames(shapeId) do
		local role = string.match(name, "_(%a+)$") :: string
		local color, material = ItemLooks.GetGearLook(role, tier)
		local part, place = GearMeshes.Make(name, Vector3.one, color, material)
		part.Name = if role == "Cloth" then "ToolHead" else "ToolPart" -- 횃불의 불꽃은 천(ToolHead)에 붙음
		part:SetAttribute("Role", role) -- 활의 시위(String)는 당길 때 클라이언트(AimPose)가 감춤
		local weld = Instance.new("Weld")
		weld.Part0 = handle
		weld.Part1 = part
		weld.C0 = CFrame.new(-gripPosition) * place
		weld.Parent = part
		part.Parent = tool
	end
end

function GearBuilder.Build(id: string): Tool
	local item = Inventory.Items[id]
	local shapeId = item.Shape or item.Kind
	local shapes = SHAPES[shapeId]
	local tool = Instance.new("Tool")
	tool.Name = id
	tool.CanBeDropped = false
	local handle: BasePart
	local gripPosition = shapes[1][2]
	tool.Grip = CFrame.new(-gripPosition) -- 손잡이의 가운데가 아니라 손 위치를 잡게 함
	local handleSize = shapes[1][1]
	local hasMeshes = GearMeshes.Has(shapeId) -- 곡괭이의 모델은 FrostItems.glb, 나머지는 FrostGear.glb
	for index, shape in shapes do
		if hasMeshes and index > 1 then
			break -- 모델을 쓰면 손잡이만 필요함
		end
		local part = Instance.new("Part")
		local turn = CFrame.new()
		if index > 1 then
			turn = applyShape(part, shape[1], shape[6])
		else
			part.Size = handleSize
			part.Transparency = if shape[6] or shape[5] then 1 else 0 -- 손잡이는 손에 붙는 기준이라 돌릴 수 없음. 보이는 모양은 따로 붙임
		end
		part.Color = ItemLooks.TintGear(shape[3], item.Tier)
		part.Material = shape[4]
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Massless = true
		if index == 1 then
			part.Name = "Handle" -- Tool 이 손에 붙이는 파트의 정해진 이름
			handle = part
		else
			part.Name = "ToolHead"
			local weld = Instance.new("Weld")
			weld.Part0 = handle
			weld.Part1 = part
			weld.C0 = CFrame.new(shape[2] - gripPosition) * CFrame.Angles(math.rad(shape[5] or 0), 0, 0) * turn
			weld.Parent = part
			if shapeId == "Bow" and index == 8 then
				part:SetAttribute("Role", "String")
			end
		end
		part.Parent = tool
	end
	if hasMeshes then
		handle.Transparency = 1
		addMeshes(tool, handle, shapeId, item.Tier, gripPosition)
	elseif handle.Transparency == 1 then
		local first = shapes[1]
		local grip = Instance.new("Part")
		grip.Name = "Grip"
		local turn = applyShape(grip, first[1], first[6])
		grip.Color, grip.Material = first[3], first[4]
		grip.CanCollide, grip.CanTouch, grip.CanQuery, grip.Massless = false, false, false, true
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1 = handle, grip
		weld.C0 = CFrame.Angles(math.rad(first[5] or 0), 0, 0) * turn
		weld.Parent = grip
		grip.Parent = tool
	end
	if MUZZLES[shapeId] then
		local muzzle = Instance.new("Attachment")
		muzzle.Name = "Muzzle"
		muzzle.Position = MUZZLES[shapeId] - gripPosition
		muzzle.Parent = tool:FindFirstChild("Handle")
	end
	if item.Kind == "Torch" then
		local head = tool:FindFirstChild("ToolHead") :: BasePart
		local fire = Instance.new("Fire")
		fire.Size = 3
		fire.Heat = 6
		fire.Parent = head
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 170, 90)
		light.Range = 32
		light.Brightness = 2
		light.Parent = head
	end
	return tool
end

-- 횃불의 불꽃과 빛 켜기·끄기 (다른 장비는 해당 없음)
function GearBuilder.SetLit(tool: Tool, isLit: boolean)
	for _, effect in tool:GetDescendants() do
		if effect:IsA("Fire") or effect:IsA("PointLight") then
			effect.Enabled = isLit
		end
	end
end

return GearBuilder
