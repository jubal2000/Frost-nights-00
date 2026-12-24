-- ServerScriptService -> ShapeKit (ModuleScript)
-- 로컬 파일: src/server/ShapeKit.luau
--
-- 물건을 실감나게 꾸미는 장식 파트. WorldBuilder, HouseBuilder, ContainerBuilder, CampBuilder 가 함께 사용
-- 장식은 부딪히지 않고 바람 막기·바닥 찾기 판정에도 걸리지 않음. 그래서 붙이거나 떼어도 게임 규칙은 그대로임

local ShapeKit = {}

-- 네모난 장식
function ShapeKit.Detail(size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = "Detail"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- 둥근 막대. cframe 의 위쪽(Y)이 길이 방향
function ShapeKit.Rod(diameter: number, length: number, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = ShapeKit.Detail(Vector3.new(length, diameter, diameter), cframe * CFrame.Angles(0, 0, math.pi / 2), color, material, parent)
	part.Shape = Enum.PartType.Cylinder
	return part
end

-- 찌그러진 공 모양 (눈 더미, 잎 뭉치, 고드름 등)
function ShapeKit.Blob(size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = ShapeKit.Detail(size, cframe, color, material, parent)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

-- 통나무: 껍질과 양 끝의 밝은 단면
function ShapeKit.Log(diameter: number, length: number, cframe: CFrame, bark: Color3, parent: Instance)
	ShapeKit.Rod(diameter, length, cframe, bark, Enum.Material.Wood, parent)
	ShapeKit.Rod(diameter * 0.8, length + 0.06, cframe, Color3.fromRGB(196, 158, 112), Enum.Material.Wood, parent)
end

-- 같은 물건도 조금씩 달라 보이게 색의 밝기를 흔듦
function ShapeKit.Vary(color: Color3, amount: number): Color3
	local hue, saturation, value = color:ToHSV()
	return Color3.fromHSV(hue, saturation, math.clamp(value + (math.random() * 2 - 1) * amount, 0, 1))
end

return ShapeKit
