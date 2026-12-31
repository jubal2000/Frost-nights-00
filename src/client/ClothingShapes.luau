-- StarterPlayer -> StarterPlayerScripts -> ClothingShapes (ModuleScript)
-- 로컬 파일: src/client/ClothingShapes.luau
--
-- 옷의 모양: 몸의 부위마다 덧씌울 네모 조각의 목록을 만듦. 몸에 붙이는 것은 ClothingView
--   종류(모자, 외투 ...)마다 모양이 있고, 색은 등급과 종(방한형, 방풍형, 튼튼형), 두께는 등급에 따라 달라짐
--   모자·얼굴·목은 이름에 든 낱말로 모양을 고름 (고글, 후드, 목도리 ...)
-- 조각의 크기 = 부위의 크기 x Scale + Add, 위치 = 부위의 크기 x At + Shift
--   앞은 -Z, 왼쪽은 -X, 위는 +Y. At 의 0.5 는 부위의 끝

local ClothingLooks = require(script.Parent:WaitForChild("ClothingLooks"))

local ClothingShapes = {}

export type Piece = {
	Region: string, -- 부위 이름. R15 몸의 파트 이름과 같음
	Scale: Vector3,
	Add: Vector3,
	At: Vector3,
	Shift: Vector3,
	Color: Color3,
	Material: Enum.Material,
	IsBall: boolean?,
}

local FABRIC, SMOOTH, LEATHER = Enum.Material.Fabric, Enum.Material.SmoothPlastic, Enum.Material.Leather
local FUR = Color3.fromRGB(250, 244, 232) -- 털 장식
local DARK = Color3.fromRGB(40, 42, 62) -- 밑창, 지퍼, 고글 테
local ZERO = Vector3.zero
local CLOTH = SMOOTH -- 색이 가장 선명한 재질 (Fabric 은 나무껍질처럼 보이고, Rubber 는 색이 탁해짐)

-- 모자 아래로 보이는 머리카락의 색. 사람마다 하나로 정해짐 (아바타의 머리카락은 그림이라서 색을 읽을 수 없음)
local HAIRS = {
	Color3.fromRGB(92, 58, 40), Color3.fromRGB(44, 36, 40), Color3.fromRGB(150, 96, 52),
	Color3.fromRGB(222, 178, 98), Color3.fromRGB(176, 74, 40),
}

-- 네모 모양(Build)의 색 [종][등급]: 바탕색과 포인트색. 디자인의 색은 모두 ClothingLooks 에 있음
local function readColors(rows: { { string } }): { { Color3 } }
	local list = {}
	for variant, row in rows do
		list[variant] = {}
		for tier, hex in row do
			list[variant][tier] = Color3.fromHex(hex)
		end
	end
	return list
end
local COLORS, ACCENTS = readColors(ClothingLooks.Blocks.Main), readColors(ClothingLooks.Blocks.Accent)
-- 종류마다 색을 조금 어둡거나 밝게 해서 겹쳐 입어도 구분됨
local SHADES = {
	Hat = 1, Face = 1, Neck = 1, Coat = 1, Jumper = 1, Shirt = 1,
	Gloves = 1, OuterPants = 0.8, Pants = 0.8, Socks = 1, Shoes = 1,
}

local function shade(color: Color3, amount: number): Color3
	return Color3.new(math.min(1, color.R * amount), math.min(1, color.G * amount), math.min(1, color.B * amount))
end

local function has(name: string, ...: string): boolean
	for _, word in { ... } do
		if string.find(name, word, 1, true) then
			return true
		end
	end
	return false
end

-- 윗옷과 바지의 두께 (스터드). 겉에 입는 것이 항상 더 두꺼움
local function getPad(kind: string, tier: number): number
	if kind == "Coat" then
		return 0.16 + 0.03 * tier
	elseif kind == "Jumper" then
		return 0.12 + 0.02 * tier
	elseif kind == "OuterPants" then
		return 0.1 + 0.015 * tier
	end
	return 0.05
end
ClothingShapes.GetPad = getPad

-- item: 옷 정보, kind: 종류(예: "Coat"), chestPad: 지금 몸통에 보이는 윗옷의 두께 (목도리가 파묻히지 않게)
function ClothingShapes.Build(item: any, kind: string, chestPad: number): { Piece }
	local pieces: { Piece } = {}
	local tier: number, name: string = item.Tier, item.Name
	local variant = if item.Quality or item.LegendHide then 3 else tonumber(string.sub(item.Id, -1)) or 1 -- 수제 옷은 튼튼형의 색
	local main = shade(COLORS[variant][tier], SHADES[kind] or 1)
	local dark = ACCENTS[variant][tier]
	local legend = ClothingLooks.Legend[item.LegendHide or ""]
	if legend then -- 특수 가죽 옷은 가죽의 색
		main, dark = Color3.fromHex(legend.Main), Color3.fromHex(legend.Accent)
	end
	local material = if has(name, "가죽") then LEATHER elseif variant == 2 then SMOOTH else FABRIC
	local isFurry = tier >= 4 or has(name, "모피", "양털", "파카")

	local function add(region: string, scale: Vector3, plus: Vector3, at: Vector3?, shift: Vector3?, color: Color3?, look: Enum.Material?): Piece
		local piece: Piece = {
			Region = region, Scale = scale, Add = plus, At = at or ZERO, Shift = shift or ZERO,
			Color = color or main, Material = look or material,
		}
		table.insert(pieces, piece)
		return piece
	end
	-- 부위 전체를 두께만큼 감쌈
	local function wrap(region: string, pad: number, color: Color3?)
		add(region, Vector3.one, Vector3.new(pad, 0.02, pad), nil, nil, color)
	end

	if kind == "Hat" then
		if has(name, "후드") then
			add("Head", Vector3.new(1, 1.05, 0.7), Vector3.new(0.2, 0, 0.1), Vector3.new(0, 0, 0.2))
			add("Head", Vector3.new(1, 0.2, 1), Vector3.new(0.21, 0, 0.16), Vector3.new(0, 0.47, 0))
			local trim = if isFurry then FUR else dark
			for _, side in { -1, 1 } do
				add("Head", Vector3.new(0, 1, 0), Vector3.new(0.14, 0.05, 0.16), Vector3.new(0.52 * side, 0, -0.16), nil, trim, FABRIC)
			end
			add("Head", Vector3.new(1, 0, 0), Vector3.new(0.26, 0.16, 0.14), Vector3.new(0, 0.5, -0.5), Vector3.new(0, 0, -0.08), trim, FABRIC)
		else
			add("Head", Vector3.new(1, 0.36, 1), Vector3.new(0.16, 0, 0.16), Vector3.new(0, 0.37, 0)) -- 머리 위
			add("Head", Vector3.new(1, 0.66, 0.3), Vector3.new(0.15, 0, 0.07), Vector3.new(0, -0.1, 0.36)) -- 뒷머리
			if has(name, "귀덮개", "방한모", "모피모", "방풍모") then
				local fur = if isFurry then FUR else dark
				add("Head", Vector3.new(1, 0.24, 0), Vector3.new(0.18, 0, 0.12), Vector3.new(0, 0.34, -0.5), Vector3.new(0, 0, -0.1), fur, FABRIC)
				for _, side in { -1, 1 } do
					add("Head", Vector3.new(0, 0.55, 0.42), Vector3.new(0.14, 0, 0), Vector3.new(0.5 * side, -0.02, 0.08), Vector3.new(0.06 * side, 0, 0), fur, FABRIC)
				end
			elseif has(name, "작업모", "캔버스", "캡", "탐사모") then
				add("Head", Vector3.new(0.86, 0, 0.38), Vector3.new(0, 0.07, 0), Vector3.new(0, 0.27, -0.66), nil, dark)
			else -- 털실 모자: 접힌 단과 방울
				add("Head", Vector3.new(1, 0.16, 1), Vector3.new(0.24, 0, 0.24), Vector3.new(0, 0.26, 0), nil, dark)
				add("Head", ZERO, Vector3.one * 0.36, Vector3.new(0, 0.58, 0), Vector3.new(0, 0.08, 0), FUR).IsBall = true
			end
		end
	elseif kind == "Face" then
		if has(name, "고글") then
			local lens = shade(COLORS[variant][tier], 1.3)
			add("Head", Vector3.new(1, 0.12, 1), Vector3.new(0.09, 0, 0.09), Vector3.new(0, 0.07, 0), nil, DARK, FABRIC) -- 끈
			add("Head", Vector3.new(0.86, 0.3, 0), Vector3.new(0, 0, 0.16), Vector3.new(0, 0.07, -0.5), Vector3.new(0, 0, -0.03), DARK, SMOOTH)
			add("Head", Vector3.new(0.74, 0.2, 0), Vector3.new(0, 0, 0.16), Vector3.new(0, 0.07, -0.5), Vector3.new(0, 0, -0.06), lens, SMOOTH)
		elseif has(name, "바라클라바") then -- 눈만 남기고 덮음
			add("Head", Vector3.new(1, 0.48, 1), Vector3.new(0.1, 0, 0.1), Vector3.new(0, -0.26, 0))
			add("Head", Vector3.new(1, 0.28, 1), Vector3.new(0.1, 0, 0.1), Vector3.new(0, 0.37, 0))
			add("Head", Vector3.new(1, 0.3, 0.6), Vector3.new(0.09, 0, 0.05), Vector3.new(0, 0.1, 0.2))
		else
			add("Head", Vector3.new(0.9, 0.42, 0.45), Vector3.new(0.08, 0, 0.06), Vector3.new(0, -0.25, -0.28))
			add("Head", Vector3.new(1, 0.08, 1), Vector3.new(0.07, 0, 0.07), Vector3.new(0, -0.14, 0), nil, dark)
			if has(name, "보호대", "강화") then
				add("Head", Vector3.new(0.4, 0.2, 0), Vector3.new(0, 0, 0.1), Vector3.new(0, -0.28, -0.5), Vector3.new(0, 0, -0.08), DARK, SMOOTH)
			end
		end
	elseif kind == "Neck" then
		add("UpperTorso", Vector3.new(0.62, 0, 0.9), Vector3.new(0.1, 0.34, 0.24 + 0.01 * tier), Vector3.new(0, 0.5, 0), Vector3.new(0, 0.04, 0))
		if has(name, "목도리", "스카프") then -- 앞으로 늘어진 끝자락
			local front = -(chestPad / 2 + 0.05)
			add("UpperTorso", Vector3.new(0.18, 0.5, 0), Vector3.new(0, 0, 0.12), Vector3.new(0.17, 0.2, -0.5), Vector3.new(0, 0, front))
			add("UpperTorso", Vector3.new(0.18, 0.06, 0), Vector3.new(0.01, 0, 0.13), Vector3.new(0.17, -0.02, -0.5), Vector3.new(0, 0, front), if isFurry then FUR else dark)
		end
	elseif kind == "Coat" or kind == "Jumper" or kind == "Shirt" then
		local pad = getPad(kind, tier)
		local front = -(pad / 2)
		wrap("UpperTorso", pad)
		wrap("LowerTorso", pad)
		for _, side in { "Left", "Right" } do
			wrap(side .. "UpperArm", pad - 0.02)
			wrap(side .. "LowerArm", pad - 0.03)
			if kind ~= "Shirt" then -- 소매 끝
				local cuff = if kind == "Coat" and isFurry then FUR else dark
				add(side .. "LowerArm", Vector3.new(1, 0.14, 1), Vector3.new(pad + 0.03, 0, pad + 0.03), Vector3.new(0, -0.42, 0), nil, cuff, FABRIC)
			end
		end
		if kind == "Shirt" then
			add("UpperTorso", Vector3.new(0.05, 0.9, 0), Vector3.new(0, 0, 0.03), Vector3.new(0, 0, -0.5), Vector3.new(0, 0, front), dark)
		else
			-- 지퍼, 옷깃, 주머니
			add("UpperTorso", Vector3.new(0.05, 0.98, 0), Vector3.new(0, 0, 0.05), Vector3.new(0, 0, -0.5), Vector3.new(0, 0, front), DARK, SMOOTH)
			add("UpperTorso", Vector3.new(0.58, 0, 0.84), Vector3.new(0.1, 0.24, 0.2), Vector3.new(0, 0.5, 0), Vector3.new(0, 0.03, 0),
				if kind == "Coat" and isFurry then FUR else dark, FABRIC)
			for _, side in { -1, 1 } do
				add("UpperTorso", Vector3.new(0.28, 0.2, 0), Vector3.new(0, 0, 0.08), Vector3.new(0.27 * side, -0.3, -0.5), Vector3.new(0, 0, front), dark)
			end
			if variant == 1 and tier >= 2 then -- 누빔 줄
				for _, y in { -0.12, 0.12, 0.34 } do
					add("UpperTorso", Vector3.new(1, 0.03, 1), Vector3.new(pad + 0.02, 0, pad + 0.02), Vector3.new(0, y, 0), nil, dark)
				end
			elseif variant == 2 and tier >= 3 then -- 가슴의 반사 띠
				add("UpperTorso", Vector3.new(1, 0.08, 1), Vector3.new(pad + 0.02, 0, pad + 0.02), Vector3.new(0, 0.16, 0), nil, Color3.fromRGB(222, 228, 232), SMOOTH)
			elseif variant == 3 and tier >= 3 then -- 덧댄 어깨
				add("UpperTorso", Vector3.new(1, 0.2, 1), Vector3.new(pad + 0.03, 0.02, pad + 0.03), Vector3.new(0, 0.41, 0), nil, dark)
			end
		end
		if kind == "Coat" then
			add("LowerTorso", Vector3.new(1, 0, 1), Vector3.new(pad + 0.04, 0.5, pad + 0.04), Vector3.new(0, -0.5, 0), Vector3.new(0, -0.18, 0)) -- 아랫자락
			add("LowerTorso", Vector3.new(1, 0, 1), Vector3.new(pad + 0.05, 0.14, pad + 0.05), Vector3.new(0, 0.5, 0), nil, DARK, LEATHER) -- 허리띠
		end
	elseif kind == "OuterPants" or kind == "Pants" then
		local pad = getPad(kind, tier)
		wrap("LowerTorso", pad)
		for _, side in { "Left", "Right" } do
			wrap(side .. "UpperLeg", pad)
			wrap(side .. "LowerLeg", pad - 0.01)
			if variant == 3 then -- 덧댄 무릎
				add(side .. "LowerLeg", Vector3.new(0.7, 0.26, 0), Vector3.new(0, 0, 0.08), Vector3.new(0, 0.38, -0.5), Vector3.new(0, 0, -pad / 2), dark)
			end
		end
	elseif kind == "Gloves" then
		for _, side in { "Left", "Right" } do
			add(side .. "Hand", Vector3.one, Vector3.new(0.12, 0.06, 0.12))
			add(side .. "LowerArm", Vector3.new(1, 0.12, 1), Vector3.new(0.09, 0, 0.09), Vector3.new(0, -0.45, 0), nil, dark) -- 소매 밖으로 보이는 목
		end
	elseif kind == "Socks" then
		for _, side in { "Left", "Right" } do
			add(side .. "Foot", Vector3.one, Vector3.new(0.05, 0.02, 0.05))
			add(side .. "LowerLeg", Vector3.new(1, 0.4, 1), Vector3.new(0.05, 0, 0.05), Vector3.new(0, -0.3, 0))
		end
	elseif kind == "Shoes" then
		for _, side in { "Left", "Right" } do
			add(side .. "Foot", Vector3.one, Vector3.new(0.2, 0.04, 0.28), nil, Vector3.new(0, 0.02, -0.06))
			add(side .. "Foot", Vector3.new(1, 0, 1), Vector3.new(0.24, 0.1, 0.34), Vector3.new(0, -0.5, 0), Vector3.new(0, 0.05, -0.06), DARK, SMOOTH) -- 밑창
			if not has(name, "운동화") then -- 부츠의 목
				add(side .. "LowerLeg", Vector3.new(1, 0.4, 1), Vector3.new(0.2, 0, 0.2), Vector3.new(0, -0.32, 0))
				add(side .. "LowerLeg", Vector3.new(1, 0.1, 1), Vector3.new(0.25, 0, 0.25), Vector3.new(0, -0.12, 0), nil, if isFurry then FUR else dark, FABRIC)
			end
		end
	end
	return pieces
end

-- Blender 로 만든 모델(GearMeshes)로 입힐 때: 옷마다 쓸 모델의 이름과 색
--   Grow 는 둘레의 배율. 두꺼운 옷일수록, 등급이 높을수록 조금 큼
-- Transparency: 비치는 정도, Drop: 아래로 옮길 거리 (표준 몸의 스터드), Squash: 위아래로 줄이는 배율
export type Model = { Name: string, Color: Color3, Material: Enum.Material, Grow: number, Transparency: number?, Drop: number?, Squash: number? }

-- 모델 없이 손과 발의 모양을 그대로 본떠 얇게 덧씌우는 옷: 종류 → 부위
local PAINTS = { Gloves = { "LeftHand", "RightHand" }, Shoes = { "LeftFoot", "RightFoot" }, Socks = { "LeftFoot", "RightFoot" } }
function ClothingShapes.GetPaint(item: any, kind: string): ({ string }?, Color3, Enum.Material)
	local regions = PAINTS[kind]
	if not regions then
		return nil, Color3.new(1, 1, 1), CLOTH
	end
	local variant = tonumber(string.sub(item.Id, -1)) or 1
	return regions, Color3.fromHex(if item.LegendHide then ClothingLooks.Legend[item.LegendHide][kind] elseif item.Quality then ClothingLooks.Handmade[kind] else ClothingLooks.Paint[kind][item.Tier][variant]), if has(item.Name, "가죽") then LEATHER else CLOTH
end

-- ClothingLooks 에 적힌 재질의 이름
local MATERIALS: { [string]: Enum.Material } = { Metal = Enum.Material.Metal, Glass = Enum.Material.Glass, Neon = Enum.Material.Neon, Leather = LEATHER }

function ClothingShapes.GetModels(item: any, kind: string): { Model }
	local list: { Model } = {}
	local tier: number = item.Tier
	local grow = 1
	if kind == "Coat" then
		grow = 1.07 + 0.015 * tier -- 여러 벌 위에 입는 겉옷이라 조금 두툼하게
	elseif kind == "Shirt" or kind == "Pants" then
		grow = 0.98
	elseif kind == "OuterPants" then
		grow = 1.04 + 0.008 * (tier - 1)
	elseif kind == "Neck" then
		grow = 1.06 -- 두툼한 외투의 깃 위로 보이게
	end
	for _, piece in ClothingLooks.Looks[item.Look or item.Id] or {} do
		table.insert(list, {
			Name = piece[1], Color = Color3.fromHex(piece[2]), Material = MATERIALS[piece[3] or ""] or CLOTH,
			Grow = if kind == "Coat" and string.match(piece[1], "Arm_") then grow - 0.03 else grow, -- 소매까지 똑같이 두꺼우면 팔이 뭉툭해 보임
		})
	end
	return list
end

-- 모자를 썼을 때 그릴 머리카락. isHood: 후드는 얼굴 둘레가 넓게 보여서 이마 위까지 있는 모양
function ClothingShapes.GetHair(userId: number, isHood: boolean, color: Color3?): Model
	return {
		Name = if isHood then "Hair_Head_Main" else "HairLow_Head_Main",
		Color = color or HAIRS[math.abs(userId) % #HAIRS + 1], Material = CLOTH, Grow = 1,
	}
end

return ClothingShapes
