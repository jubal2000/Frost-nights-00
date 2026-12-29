-- StarterPlayer -> StarterPlayerScripts -> MapEditor (LocalScript)
-- 로컬 파일: src/client/MapEditor.client.luau
--
-- 맵 에디터 화면 (Studio 에서 테스트할 때만). M 키 또는 "맵 에디터" 버튼으로 열고 닫음
--   섬 전체를 위에서 내려다본 지도. 휠로 확대·축소, 빈 곳이나 오른쪽 버튼을 끌어 이동. 가운데 버튼으로 끌면 영역의 점을 찍는 중이나 놓을 것을 고른 중에도 이동
--   "선택"은 고르기만 하고, "옮기기"를 켜야 이미 놓인 물건을 끌어서 옮길 수 있음 (지도를 끌다가 실수로 옮기지 않게)
--   "실외"·"야외시설"·"실내"·"지형" 탭에 따라 놓을 종류와 고를 수 있는 물건이 나뉨. 실내 탭은 가구만, 지형 탭은 바닥 재질·물·절벽·동굴만 다룸
--   "야외시설" 탭: 담장·놀이터·야외 가구·표지판·보관함 등. 담장 문은 다른 담장의 끝 가까이에 놓으면 딱 맞게 이어짐
--   나무 담장과 울타리는 선으로 그림: 꺾이는 곳마다 점을 찍고, 마지막 점을 한 번 더 클릭하거나 Enter 를 누르면 선을 따라 놓임. 시작점을 클릭하면 한 바퀴 둘러짐. 다른 담장의 끝에는 점이 달라붙음
--   동굴은 다각형으로, 동굴 입구는 절벽이나 비탈 앞을 클릭해서 놓음. 가까운 것끼리 저절로 이어지고, 이어진 길은 지도에 어두운 선으로 보임
--   지형도 밭처럼 다각형으로 그림. 겹치면 나중에 그린 바닥이 위에 덮이고, 지우면 원래 땅으로 돌아감
--   나무와 침엽수는 한 그루씩 놓거나, "영역" 버튼으로 다각형을 그려 그 안에 한꺼번에 심음 (바로 Delete 를 누르면 방금 심은 것을 모두 지움)
--   "영역 지우기"는 다각형을 그리면 그 안에 든 것의 수를 보여 주고, Delete 를 눌러야 모두 지움. 실내 탭에서는 가구만 지움
--   밭과 풀밭은 다각형으로 영역을 그림: 점을 둘레 순서로 3개 이상 찍고, 시작점 근처를 다시 찍으면 완성. 오른쪽 클릭은 마지막 점 취소. 그 밖의 것은 아래에서 종류를 고른 뒤 지도를 클릭하면 새로 놓음 (누른 채 좌우로 움직이면 회전. 나무는 무작위 방향). R 회전, Delete 삭제
--   여기서는 그리고 요청만 함. 실제로 바꾸는 것은 서버의 MapEditService

local AssetService = game:GetService("AssetService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

if not RunService:IsStudio() then
	return
end

local MenuButtons = require(script.Parent:WaitForChild("MenuButtons")) -- 오른쪽 아래 버튼 묶음의 크기와 자리

local player = Players.LocalPlayer
local AreaShape = require(ReplicatedStorage:WaitForChild("AreaShape"))
local MapEdit = ReplicatedStorage:WaitForChild("MapEdit") :: RemoteFunction

local STRUCTURE_ZOOM = 0.25 -- 이만큼 확대해야 비행기·다리 같은 시설의 모양이 보임 (섬 전체를 볼 때는 이름만)
local MAX_ZOOM = 14       -- 1 스터드를 가장 크게 볼 때의 픽셀 수
local PROP_ZOOM = 1.2     -- 이만큼 확대해야 가구가 보임
local CLOSE_DISTANCE = 14 -- 시작점에서 이만큼(픽셀) 안을 찍으면 영역이 완성됨
local DRAG_START = 5      -- 이만큼(픽셀) 움직여야 끌기로 침
local TURN_STEP = 15      -- R 한 번에 도는 각도
local DRAG_TURN = 0.8     -- 놓으면서 좌우로 1픽셀 움직일 때 도는 각도

local BACKGROUND = Color3.fromRGB(18, 24, 34)
local BUTTON_COLOR = Color3.fromRGB(38, 48, 64)
local ACTIVE_COLOR = Color3.fromRGB(46, 125, 80)
local WHITE = Color3.new(1, 1, 1)
local RED = Color3.fromRGB(252, 165, 165)
local SEA = Color3.fromRGB(22, 44, 62)

-- 놓을 수 있는 종류. Size: 지도에 그리는 크기 (스터드. 건물은 서버가 알려 줌), Least: 아무리 축소해도 이 픽셀보다 작아지지 않음,
--   IsSmall: 확대해야 보이는 가구 (실내 탭), IsTree: 나무 (방향은 서버가 무작위로 정함), IsField: 다각형으로 영역을 그리는 밭과 풀밭 (다른 것들 아래에 그림),
--   IsTreeArea: 다각형으로 그린 영역 안에 나무를 심음 (영역은 남지 않고 나무만 한 그루씩 남음), IsErase: 다각형으로 그린 영역 안의 것을 모두 지움 (모든 탭에 나옴),
--   IsFacility: 야외시설 탭 (서버의 FacilityShapes 의 Build 와 이름이 같아야 함. Size 는 GameConfig.Facilities.Scale 을 곱한 크기), IsFence: 끝끼리 이어지는 담장, IsLine: 선으로 그려서 놓는 담장,
--   IsTerrain: 바닥 재질·물·절벽·바위산·동굴·화강암 덩어리·수정 광석 (지형 탭. 화강암 덩어리와 수정 광석 말고는 서버의 GameConfig.Terrain 과 이름이 같아야 함)
type Kind = { Id: string, Name: string, Color: Color3, Size: Vector2, Least: number, IsBuilding: boolean?, IsSmall: boolean?, IsTree: boolean?, IsField: boolean?, IsTreeArea: boolean?, IsErase: boolean?, IsTerrain: boolean?, IsFacility: boolean?, IsFence: boolean?, IsLine: boolean? }
local KINDS: { Kind } = {
	{ Id = "WholeHouse", Name = "온전한 집", Color = Color3.fromRGB(176, 52, 44), Size = Vector2.new(23, 21), Least = 9, IsBuilding = true },
	{ Id = "House", Name = "부서진 집", Color = Color3.fromRGB(214, 120, 62), Size = Vector2.new(23, 21), Least = 9, IsBuilding = true },
	{ Id = "Home", Name = "컨테이너", Color = Color3.fromRGB(60, 150, 170), Size = Vector2.new(20, 9), Least = 9, IsBuilding = true },
	{ Id = "Pier", Name = "부두", Color = Color3.fromRGB(140, 104, 72), Size = Vector2.new(12, 65), Least = 7, IsBuilding = true }, -- 밝은 줄이 땅 쪽, 반대쪽이 바다
	{ Id = "Tree", Name = "나무", Color = Color3.fromRGB(36, 92, 58), Size = Vector2.new(4, 4), Least = 3, IsTree = true },
	{ Id = "Conifer", Name = "침엽수", Color = Color3.fromRGB(150, 214, 196), Size = Vector2.new(5, 5), Least = 3, IsTree = true },
	{ Id = "TreeArea", Name = "나무 영역", Color = Color3.fromRGB(36, 92, 58), Size = Vector2.zero, Least = 7, IsField = true, IsTreeArea = true },
	{ Id = "ConiferArea", Name = "침엽수 영역", Color = Color3.fromRGB(150, 214, 196), Size = Vector2.zero, Least = 7, IsField = true, IsTreeArea = true },
	{ Id = "Suitcase", Name = "여행가방", Color = Color3.fromRGB(240, 200, 60), Size = Vector2.new(3.3, 1.9), Least = 7 },
	{ Id = "Chest", Name = "상자", Color = Color3.fromRGB(150, 92, 48), Size = Vector2.new(3.4, 2.2), Least = 6, IsSmall = true },
	{ Id = "Cabinet", Name = "캐비닛", Color = Color3.fromRGB(110, 128, 142), Size = Vector2.new(3.4, 2), Least = 6, IsSmall = true },
	{ Id = "Drawers", Name = "서랍장", Color = Color3.fromRGB(176, 128, 84), Size = Vector2.new(3.4, 1.8), Least = 6, IsSmall = true },
	{ Id = "Bed", Name = "침대", Color = Color3.fromRGB(150, 70, 80), Size = Vector2.new(3.6, 7.2), Least = 6, IsSmall = true },
	{ Id = "Table", Name = "테이블", Color = Color3.fromRGB(196, 158, 110), Size = Vector2.new(4, 4), Least = 6, IsSmall = true },
	{ Id = "Chair", Name = "의자", Color = Color3.fromRGB(120, 96, 160), Size = Vector2.new(1.8, 1.8), Least = 5, IsSmall = true },
	{ Id = "Corn", Name = "옥수수밭", Color = Color3.fromRGB(222, 184, 66), Size = Vector2.zero, Least = 7, IsField = true },
	{ Id = "Potato", Name = "감자밭", Color = Color3.fromRGB(122, 90, 62), Size = Vector2.zero, Least = 7, IsField = true },
	{ Id = "Carrot", Name = "당근밭", Color = Color3.fromRGB(232, 122, 44), Size = Vector2.zero, Least = 7, IsField = true },
	{ Id = "Grass", Name = "마른풀밭", Color = Color3.fromRGB(196, 172, 112), Size = Vector2.zero, Least = 7, IsField = true },
	{ Id = "Reed", Name = "부들밭", Color = Color3.fromRGB(150, 128, 92), Size = Vector2.zero, Least = 7, IsField = true },
	{ Id = "FloorStone", Name = "돌바닥", Color = Color3.fromRGB(122, 126, 134), Size = Vector2.zero, Least = 7, IsField = true, IsTerrain = true },
	{ Id = "FloorConcrete", Name = "콘크리트", Color = Color3.fromRGB(142, 145, 148), Size = Vector2.zero, Least = 7, IsField = true, IsTerrain = true },
	{ Id = "FloorAsphalt", Name = "아스팔트", Color = Color3.fromRGB(62, 65, 72), Size = Vector2.zero, Least = 7, IsField = true, IsTerrain = true },
	{ Id = "FloorBrick", Name = "벽돌", Color = Color3.fromRGB(128, 74, 62), Size = Vector2.zero, Least = 7, IsField = true, IsTerrain = true },
	{ Id = "FloorWood", Name = "널빤지", Color = Color3.fromRGB(122, 92, 66), Size = Vector2.zero, Least = 7, IsField = true, IsTerrain = true },
	{ Id = "FloorSand", Name = "모래", Color = Color3.fromRGB(186, 170, 138), Size = Vector2.zero, Least = 7, IsField = true, IsTerrain = true },
	{ Id = "FloorSoil", Name = "흙", Color = Color3.fromRGB(92, 68, 50), Size = Vector2.zero, Least = 7, IsField = true, IsTerrain = true },
	{ Id = "FloorRock", Name = "바위", Color = Color3.fromRGB(98, 106, 118), Size = Vector2.zero, Least = 7, IsField = true, IsTerrain = true },
	{ Id = "FloorSnow", Name = "눈", Color = Color3.fromRGB(240, 246, 252), Size = Vector2.zero, Least = 7, IsField = true, IsTerrain = true },
	{ Id = "Water", Name = "물", Color = Color3.fromRGB(38, 92, 130), Size = Vector2.zero, Least = 7, IsField = true, IsTerrain = true },
	{ Id = "Cliff", Name = "절벽", Color = Color3.fromRGB(70, 64, 72), Size = Vector2.zero, Least = 7, IsField = true, IsTerrain = true },
	{ Id = "RockMountain", Name = "바위산", Color = Color3.fromRGB(112, 92, 84), Size = Vector2.zero, Least = 7, IsField = true, IsTerrain = true },
	{ Id = "CaveMouth", Name = "동굴 입구", Color = Color3.fromRGB(150, 96, 200), Size = Vector2.new(18, 14), Least = 10, IsTerrain = true }, -- 밝은 줄이 바깥쪽
	{ Id = "Cave", Name = "동굴", Color = Color3.fromRGB(46, 58, 80), Size = Vector2.zero, Least = 7, IsField = true, IsTerrain = true },
	{ Id = "Granite", Name = "화강암 덩어리", Color = Color3.fromRGB(196, 150, 140), Size = Vector2.new(5, 4.6), Least = 7, IsTerrain = true }, -- 곡괭이로 캠. 동굴 위에 놓으면 동굴 바닥에 놓임
	{ Id = "CaveCrystal", Name = "수정 광석", Color = Color3.fromRGB(110, 215, 255), Size = Vector2.new(5, 5), Least = 8, IsTerrain = true }, -- 동굴의 조명. 동굴이나 동굴 길 위에 놓으면 그 바닥에 놓임
	{ Id = "WoodFence", Name = "나무 담장", Color = Color3.fromRGB(126, 96, 68), Size = Vector2.new(8, 0.8), Least = 5, IsFacility = true, IsFence = true, IsLine = true },
	{ Id = "RailFence", Name = "울타리", Color = Color3.fromRGB(160, 122, 84), Size = Vector2.new(8, 0.8), Least = 5, IsFacility = true, IsFence = true, IsLine = true },
	{ Id = "FenceGate", Name = "담장 문", Color = Color3.fromRGB(200, 160, 110), Size = Vector2.new(8, 0.8), Least = 5, IsFacility = true, IsFence = true },
	{ Id = "Swing", Name = "그네", Color = Color3.fromRGB(190, 44, 40), Size = Vector2.new(14.4, 8.4), Least = 6, IsFacility = true },
	{ Id = "Slide", Name = "미끄럼틀", Color = Color3.fromRGB(240, 192, 50), Size = Vector2.new(4.2, 20.8), Least = 6, IsFacility = true },
	{ Id = "Seesaw", Name = "시소", Color = Color3.fromRGB(220, 90, 70), Size = Vector2.new(16.5, 3), Least = 6, IsFacility = true },
	{ Id = "PicnicTable", Name = "야외 테이블", Color = Color3.fromRGB(150, 110, 74), Size = Vector2.new(9, 9), Least = 6, IsFacility = true },
	{ Id = "OutdoorChair", Name = "야외 의자", Color = Color3.fromRGB(186, 152, 112), Size = Vector2.new(4.1, 4.1), Least = 6, IsFacility = true },
	{ Id = "Bench", Name = "벤치", Color = Color3.fromRGB(110, 82, 58), Size = Vector2.new(8.1, 2.7), Least = 6, IsFacility = true },
	{ Id = "SignStop", Name = "정지", Color = Color3.fromRGB(200, 40, 36), Size = Vector2.new(3.8, 1.5), Least = 7, IsFacility = true },
	{ Id = "SignYield", Name = "양보", Color = Color3.fromRGB(240, 140, 130), Size = Vector2.new(3.8, 1.5), Least = 7, IsFacility = true },
	{ Id = "SignSpeed", Name = "속도 제한", Color = Color3.fromRGB(250, 250, 250), Size = Vector2.new(3.8, 1.5), Least = 7, IsFacility = true },
	{ Id = "SignNoEntry", Name = "진입 금지", Color = Color3.fromRGB(170, 20, 30), Size = Vector2.new(3.8, 1.5), Least = 7, IsFacility = true },
	{ Id = "SignCurve", Name = "급커브", Color = Color3.fromRGB(250, 214, 70), Size = Vector2.new(3.8, 1.5), Least = 7, IsFacility = true },
	{ Id = "SignSlippery", Name = "미끄럼 주의", Color = Color3.fromRGB(255, 190, 40), Size = Vector2.new(3.8, 1.5), Least = 7, IsFacility = true },
	{ Id = "SignAnimal", Name = "동물 주의", Color = Color3.fromRGB(222, 166, 40), Size = Vector2.new(3.8, 1.5), Least = 7, IsFacility = true },
	{ Id = "SignVillage", Name = "마을 안내판", Color = Color3.fromRGB(38, 130, 82), Size = Vector2.new(7.8, 1.6), Least = 7, IsFacility = true },
	{ Id = "SignBeach", Name = "해변 안내판", Color = Color3.fromRGB(40, 100, 180), Size = Vector2.new(7.8, 1.6), Least = 7, IsFacility = true },
	{ Id = "OutdoorBox", Name = "야외 보관함", Color = Color3.fromRGB(38, 110, 72), Size = Vector2.new(6.5, 3.4), Least = 6, IsFacility = true },
	{ Id = "ToolShed", Name = "공구 창고", Color = Color3.fromRGB(100, 72, 52), Size = Vector2.new(6.2, 4.5), Least = 6, IsFacility = true },
	{ Id = "WoodPile", Name = "장작더미", Color = Color3.fromRGB(196, 158, 112), Size = Vector2.new(6.5, 4.8), Least = 6, IsFacility = true },
	{ Id = "Mailbox", Name = "우체통", Color = Color3.fromRGB(220, 30, 30), Size = Vector2.new(2.6, 2.3), Least = 6, IsFacility = true },
	{ Id = "TrashCan", Name = "쓰레기통", Color = Color3.fromRGB(70, 140, 90), Size = Vector2.new(2.6, 2.6), Least = 6, IsFacility = true },
	{ Id = "Barrel", Name = "드럼통", Color = Color3.fromRGB(58, 98, 138), Size = Vector2.new(3, 3), Least = 6, IsFacility = true },
	{ Id = "DogHouse", Name = "개집", Color = Color3.fromRGB(180, 90, 70), Size = Vector2.new(5, 4.9), Least = 6, IsFacility = true },
	{ Id = "StreetLamp", Name = "가로등", Color = Color3.fromRGB(80, 84, 92), Size = Vector2.new(2, 5), Least = 6, IsFacility = true },
	{ Id = "UtilityPole", Name = "전봇대", Color = Color3.fromRGB(90, 66, 50), Size = Vector2.new(7.4, 1.8), Least = 6, IsFacility = true },
	{ Id = "Well", Name = "우물", Color = Color3.fromRGB(128, 130, 136), Size = Vector2.new(8.6, 6.8), Least = 6, IsFacility = true },
	{ Id = "BusStop", Name = "버스 정류장", Color = Color3.fromRGB(60, 110, 180), Size = Vector2.new(15.4, 7.8), Least = 7, IsFacility = true },
	{ Id = "TrafficCone", Name = "교통콘", Color = Color3.fromRGB(232, 98, 36), Size = Vector2.new(2.1, 2.1), Least = 5, IsFacility = true },
	{ Id = "Barricade", Name = "바리케이드", Color = Color3.fromRGB(230, 120, 110), Size = Vector2.new(8, 3), Least = 6, IsFacility = true },
	{ Id = "Start", Name = "시작 지점", Color = Color3.fromRGB(225, 45, 70), Size = Vector2.new(8, 8), Least = 14 },
	{ Id = "Erase", Name = "영역 지우기", Color = Color3.fromRGB(235, 70, 70), Size = Vector2.zero, Least = 7, IsField = true, IsErase = true },
}
local kindOf: { [string]: Kind } = {}
for _, kind in KINDS do
	kindOf[kind.Id] = kind
end

-- 화면 만들기 ------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "MapEditor"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 100
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local function addCorner(instance: Instance)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = instance
end

local function addText(className: string, text: string, size: UDim2, parent: Instance): any
	local label = Instance.new(className) :: any
	label.Size = size
	label.BackgroundColor3 = BUTTON_COLOR
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBold
	label.TextSize = 14
	label.TextColor3 = WHITE
	label.Text = text
	label.Parent = parent
	return label
end

local openButton = addText("TextButton", "🗺️ 맵 에디터 (M)", UDim2.fromOffset(130, 30), gui)
openButton.AnchorPoint = Vector2.new(1, 1)
openButton.Position = UDim2.new(1, -16, 1, MenuButtons.Top - 10) -- 오른쪽 아래 버튼 묶음 바로 위
openButton.BackgroundColor3 = BACKGROUND
openButton.BackgroundTransparency = 0.3
openButton.TextSize = 13
addCorner(openButton)

local canvas = Instance.new("Frame")
canvas.Size = UDim2.fromScale(1, 1)
canvas.BackgroundColor3 = SEA
canvas.BorderSizePixel = 0
canvas.Active = true -- 클릭이 뒤의 게임 화면으로 새지 않게
canvas.Visible = false
canvas.Parent = gui

-- 지도와 표시들. 확대하면 이 틀의 크기를, 이동하면 위치를 바꿈 (안의 것은 비율로 놓여서 따라 움직임)
local content = Instance.new("Frame")
content.BackgroundTransparency = 1
content.Parent = canvas

local picture = Instance.new("ImageLabel")
picture.Size = UDim2.fromScale(1, 1)
picture.BackgroundTransparency = 1
picture.Parent = content

-- 지도 위에 쌓는 순서: 지형 영역과 밭(ground) → 비행기·다리·공장 같은 시설(structures) → 물건(markers) → 이름표(labels)
local ground = Instance.new("Frame")
ground.Size = UDim2.fromScale(1, 1)
ground.BackgroundTransparency = 1
ground.ZIndex = 2
ground.Parent = content

local links = Instance.new("Frame") -- 동굴과 입구를 이은 길 (지형 영역 위)
links.Size = UDim2.fromScale(1, 1)
links.BackgroundTransparency = 1
links.ZIndex = 3
links.Parent = content

local structures = Instance.new("Frame")
structures.Size = UDim2.fromScale(1, 1)
structures.BackgroundTransparency = 1
structures.ZIndex = 3
structures.Parent = content

local markers = Instance.new("Frame")
markers.Size = UDim2.fromScale(1, 1)
markers.BackgroundTransparency = 1
markers.ZIndex = 4
markers.Parent = content

local labels = Instance.new("Frame")
labels.Size = UDim2.fromScale(1, 1)
labels.BackgroundTransparency = 1
labels.ZIndex = 5
labels.Parent = content

-- 위: 제목과 안내 / 아래: 종류 고르기 / 오른쪽: 고른 것 다루기
local function addPanel(anchor: Vector2, position: UDim2, size: UDim2): Frame
	local panel = Instance.new("Frame")
	panel.AnchorPoint = anchor
	panel.Position = position
	panel.Size = size
	panel.BackgroundColor3 = BACKGROUND
	panel.BackgroundTransparency = 0.1
	panel.BorderSizePixel = 0
	panel.Active = true
	panel.ZIndex = 5
	panel.Parent = canvas
	addCorner(panel)
	return panel
end
local function addList(panel: Frame, direction: Enum.FillDirection)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = direction
	layout.Padding = UDim.new(0, 6)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel
end

local top = addPanel(Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 62), UDim2.fromOffset(760, 34))
local status = addText("TextLabel", "", UDim2.new(1, -20, 1, 0), top)
status.Position = UDim2.fromOffset(10, 0)
status.BackgroundTransparency = 1

local bottom = addPanel(Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -14), UDim2.fromOffset(8 * 82 + 14, 150))
-- 윗줄: 실외·야외시설·실내·지형 탭과 선택·옮기기 도구 / 아래: 놓을 종류 (여덟 개씩. 줄 수에 맞춰 refreshTools 가 높이를 바꿈)
local tools = Instance.new("Frame")
tools.Size = UDim2.new(1, 0, 0, 34)
tools.Position = UDim2.fromOffset(0, 8)
tools.BackgroundTransparency = 1
tools.Parent = bottom
addList(tools, Enum.FillDirection.Horizontal)
local palette = Instance.new("Frame")
palette.Size = UDim2.new(1, 0, 1, -46)
palette.Position = UDim2.fromOffset(0, 46)
palette.BackgroundTransparency = 1
palette.Parent = bottom
local grid = Instance.new("UIGridLayout")
grid.CellSize = UDim2.fromOffset(76, 44)
grid.CellPadding = UDim2.fromOffset(6, 6)
grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
grid.VerticalAlignment = Enum.VerticalAlignment.Top
grid.SortOrder = Enum.SortOrder.LayoutOrder
grid.Parent = palette
local side = addPanel(Vector2.new(1, 0.5), UDim2.new(1, -14, 0.5, 0), UDim2.fromOffset(150, 372))
addList(side, Enum.FillDirection.Vertical)

-- 저장을 파일로 옮기는 프로그램이 꺼져 있을 때의 경고 (종류 고르기 바로 위)
local warning = addPanel(Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -172), UDim2.fromOffset(8 * 82 + 14, 46))
warning.BackgroundColor3 = Color3.fromRGB(150, 32, 32)
warning.Visible = false
local warningText = addText("TextLabel", "", UDim2.new(1, -20, 1, 0), warning)
warningText.Position = UDim2.fromOffset(10, 0)
warningText.BackgroundTransparency = 1
warningText.TextWrapped = true
local WARNINGS = {
	Off = "⚠️ 저장 프로그램이 꺼져 있어서, 저장해도 다음 Play 에 나오지 않아요!\n터미널에서 sh tools/dev.sh 를 켜 주세요.",
	Blocked = "⚠️ 저장 프로그램이 켜져 있는지 확인할 수 없어요.\nStudio 의 게임 설정 → 보안에서 HTTP 요청 허용을 켜 주세요.",
}

local panels = { top, bottom, side, warning }

-- 상태 ----------------------------------------------------------------------
type Item = { Id: string, Kind: string, X: number, Z: number, Turn: number, Corners: { number }?, Length: number?, Size: Vector2? } -- Corners: 영역의 꼭짓점 (가운데에서 잰 x, z 쌍들), Size: 그것을 감싸는 크기
local items: { [string]: Item } = {}
local frames: { [string]: Frame } = {}
local isOpen, isBusy = false, false
local origin, mapSize = Vector2.zero, 1 -- 지도의 북서쪽 끝(스터드)과 한 변의 길이
local view, zoom = Vector2.zero, 1      -- 화면 가운데의 위치와 확대 정도(1 스터드가 몇 픽셀인지)
local placing: string? = nil            -- 놓으려고 고른 종류
local placingTurn = 0
local selected: string? = nil
local stage = ""
local tab = "Outdoor"                   -- 켜진 탭: Outdoor, Facility, Indoor, Terrain
local pan: { From: Vector2, View: Vector2 }? = nil -- 가운데 버튼으로 지도를 끄는 중: 누른 자리와 그때의 view
local isMoveMode = false                -- 옮기기 도구를 켰는지

local HELP = "휠: 확대·축소  |  끌기·가운데 버튼: 지도 이동  |  클릭: 고르기  |  R: 회전  |  Delete: 삭제"
local MOVE_HELP = "옮기기: 이미 놓인 물건을 끌어다 놓으세요  |  빈 곳 끌기·가운데 버튼: 지도 이동  |  R: 회전"
local function say(text: string?, isBad: boolean?)
	status.Text = text or string.format("[%s] %s", stage, if isMoveMode then MOVE_HELP else HELP)
	status.TextColor3 = if isBad then RED else WHITE
end

local selection = Instance.new("UIStroke") -- 고른 물건의 테두리
selection.Color = Color3.fromRGB(255, 230, 60)
selection.Thickness = 3
selection.LineJoinMode = Enum.LineJoinMode.Miter
selection.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

-- 좌표 바꾸기 -----------------------------------------------------------------
local function toWorld(screen: Vector2): Vector2
	return view + (screen - canvas.AbsolutePosition - canvas.AbsoluteSize / 2) / zoom
end

local function toScale(x: number, z: number): UDim2
	return UDim2.fromScale((x - origin.X) / mapSize, (z - origin.Y) / mapSize)
end

local function getPixels(kind: Kind, item: Item?): Vector2
	local size = item and item.Size or kind.Size
	return Vector2.new(math.max(size.X * zoom, kind.Least), math.max(size.Y * zoom, kind.Least))
end

local function getMinZoom(): number -- 섬 전체가 화면에 들어오는 크기
	return math.min(canvas.AbsoluteSize.X, canvas.AbsoluteSize.Y) / mapSize
end

-- 그리기 --------------------------------------------------------------------
local function isShown(kind: Kind): boolean
	return not kind.IsSmall or zoom >= PROP_ZOOM
end

-- 이 종류를 다루는 탭
local function getTab(kind: Kind): string
	return if kind.IsSmall then "Indoor" elseif kind.IsTerrain then "Terrain" elseif kind.IsFacility then "Facility" else "Outdoor"
end

local function newMarker(kind: Kind, parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.BackgroundColor3 = kind.Color
	frame.BorderSizePixel = if kind.IsTree or kind.IsField then 0 else 1
	frame.BorderColor3 = Color3.fromRGB(20, 20, 24)
	frame.BackgroundTransparency = if kind.IsField then 1 else 0 -- 밭은 안쪽의 띠(fillField)로 칠함
	frame.ZIndex = if kind.Id == "Cave" then 1 elseif kind.IsTerrain and kind.IsField then 0 elseif kind.IsField then 1 elseif kind.IsBuilding then 2 elseif kind.IsTree then 3 else 4
	if not kind.IsTree and kind.Id ~= "Table" and kind.Id ~= "Granite" and kind.Id ~= "CaveCrystal" and not kind.IsField then -- 밝은 줄이 앞쪽(집은 입구)
		local front = Instance.new("Frame")
		front.Size = UDim2.new(if kind.IsBuilding then 0.35 else 0.8, 0, 0.14, 0)
		front.AnchorPoint = Vector2.new(0.5, 0)
		front.Position = UDim2.fromScale(0.5, 0)
		front.BackgroundColor3 = Color3.fromRGB(255, 240, 190)
		front.BorderSizePixel = 0
		front.Parent = frame
	end
	frame.Parent = parent
	return frame
end

-- 다각형의 안쪽을 가로 띠로 칠함 (UI 에는 다각형이 없어서). 비율로 놓으므로 확대해도 그대로 맞음
local function fillField(frame: Frame, item: Item, color: Color3)
	local corners, size = item.Corners :: { number }, item.Size :: Vector2
	local count = #corners // 2
	local STRIPS = math.clamp(math.ceil(size.Y / 4), 24, 160) -- 큰 영역은 테두리가 거칠지 않게 더 잘게
	for strip = 1, STRIPS do
		local z = ((strip - 0.5) / STRIPS - 0.5) * size.Y
		local crossings = {}
		for i = 0, count - 1 do
			local j = (i + 1) % count
			local x1, z1, x2, z2 = corners[i * 2 + 1], corners[i * 2 + 2], corners[j * 2 + 1], corners[j * 2 + 2]
			if (z1 > z) ~= (z2 > z) then
				table.insert(crossings, x1 + (z - z1) / (z2 - z1) * (x2 - x1))
			end
		end
		table.sort(crossings)
		for i = 1, #crossings - 1, 2 do
			local band = Instance.new("Frame")
			band.Position = UDim2.fromScale(crossings[i] / size.X + 0.5, (strip - 1) / STRIPS)
			band.Size = UDim2.fromScale((crossings[i + 1] - crossings[i]) / size.X, 1 / STRIPS)
			band.BackgroundColor3 = color
			band.BackgroundTransparency = 0.25
			band.BorderSizePixel = 0
			band.Parent = frame
		end
	end
end

-- 가운데에서 잰 (x, z)가 다각형의 안쪽인지
local function isInField(corners: { number }, x: number, z: number): boolean
	local isInside, count = false, #corners // 2
	for i = 0, count - 1 do
		local j = (i + 1) % count
		local x1, z1, x2, z2 = corners[i * 2 + 1], corners[i * 2 + 2], corners[j * 2 + 1], corners[j * 2 + 2]
		if (z1 > z) ~= (z2 > z) and x < x1 + (z - z1) / (z2 - z1) * (x2 - x1) then
			isInside = not isInside
		end
	end
	return isInside
end

local function resize(frame: Frame, kind: Kind, item: Item?)
	local pixels = getPixels(kind, item)
	frame.Size = UDim2.fromOffset(pixels.X, pixels.Y)
	frame.Visible = isShown(kind)
end

local function draw(item: Item)
	local kind = kindOf[item.Kind]
	local corners = item.Corners
	if item.Length then -- 담장마다 길이가 다름
		item.Size = Vector2.new(item.Length, kind.Size.Y)
	end
	if corners then
		local width, depth = 0, 0
		for i = 1, #corners - 1, 2 do
			width, depth = math.max(width, math.abs(corners[i]) * 2), math.max(depth, math.abs(corners[i + 1]) * 2)
		end
		item.Size = Vector2.new(width, depth)
	end
	local frame = frames[item.Id]
	if not frame then
		frame = newMarker(kind, if kind.IsField then ground else markers)
		if corners then
			fillField(frame, item, kind.Color)
		end
	end
	frames[item.Id] = frame
	frame.Position = toScale(item.X, item.Z)
	frame.Rotation = -item.Turn -- 화면의 회전은 시계 방향이라 반대
	resize(frame, kind, item)
end

local ghost: Frame? = nil -- 놓기 전에 마우스를 따라다니는 모양

-- 밭의 영역 그리기: 지금까지 찍은 점(스터드)과, 점을 잇는 선. 마지막 점에서 마우스까지도 이어 보여 줌
local points: { Vector2 } = {}
local pendingErase: { string }? = nil -- 영역 지우기에서 다각형을 다 그리고 확인을 기다리는 물건들
local pointer = Vector2.zero -- 마우스의 위치 (스터드)
local sketch = Instance.new("Frame")
sketch.Size = UDim2.fromScale(1, 1)
sketch.BackgroundTransparency = 1
sketch.ZIndex = 4 -- 지도(content)보다 위, 창(panels)보다 아래
sketch.Parent = canvas
-- point 를 찍으면 영역이 완성되는지 (점이 3개 이상이고 시작점 근처)
local function isClosing(point: Vector2): boolean
	return #points >= AreaShape.MinPoints and (point - points[1]).Magnitude * zoom <= CLOSE_DISTANCE
end
-- 선으로 그리는 담장: 점을 근처에 있는 다른 담장의 끝에 붙임
local function snapPoint(point: Vector2): Vector2
	local best, found = CLOSE_DISTANCE / zoom, point
	for _, item in items do
		if kindOf[item.Kind].IsFence then
			local reach, turn = (item.Length or kindOf[item.Kind].Size.X) / 2, math.rad(item.Turn)
			local along = Vector2.new(math.cos(turn), -math.sin(turn)) * reach
			for _, side in { -1, 1 } do
				local tip = Vector2.new(item.X, item.Z) + along * side
				if (tip - point).Magnitude < best then
					best, found = (tip - point).Magnitude, tip
				end
			end
		end
	end
	return found
end
local function sayPoints(kindId: string)
	if kindOf[kindId].IsLine then
		local length = 0
		for i = 2, #points do
			length += (points[i] - points[i - 1]).Magnitude
		end
		say(string.format(
			if #points < 2 then "%s: 시작점을 찍었어요. 다음 점을 찍으세요. 오른쪽 클릭으로 점 취소" else "%s: 점 %d개, 길이 %.0f. 마지막 점을 다시 클릭하거나 Enter: 놓기, 시작점 클릭: 한 바퀴 두르기, 오른쪽 클릭: 점 취소",
			kindOf[kindId].Name, #points, length
		))
		return
	end
	say(string.format(
		if #points < AreaShape.MinPoints then "%s: 점 %d개. 둘레를 따라 계속 찍으세요. 오른쪽 클릭으로 점 취소" else "%s: 점 %d개. 시작점(노란 점)을 클릭하면 완성돼요. 오른쪽 클릭으로 점 취소",
		kindOf[kindId].Name, #points
	))
end
local function drawSketch()
	sketch:ClearAllChildren()
	if #points == 0 then
		return
	end
	local function add(at: Vector2, size: UDim2, rotation: number, color: Color3)
		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromOffset(at.X, at.Y)
		frame.Size = size
		frame.Rotation = rotation
		frame.BackgroundColor3 = color
		frame.BorderSizePixel = 0
		frame.Parent = sketch
	end
	local shape = table.clone(points)
	local isClosed = pendingErase ~= nil or isClosing(pointer)
	if not isClosed then -- 다 그렸거나 시작점에 가까이 가면 마우스 대신 시작점으로 이어짐
		table.insert(shape, pointer)
	end
	for i, point in shape do
		local from = (point - view) * zoom + canvas.AbsoluteSize / 2
		local nextPoint = shape[i + 1] or (if isClosed then shape[1] else nil)
		if nextPoint then
			local to = (nextPoint - view) * zoom + canvas.AbsoluteSize / 2
			local line = to - from
			add((from + to) / 2, UDim2.fromOffset(line.Magnitude, 2), math.deg(math.atan2(line.Y, line.X)), Color3.fromRGB(255, 230, 60))
		end
		if i == 1 and #points >= AreaShape.MinPoints and not pendingErase then -- 클릭하면 완성되는 시작점. 가까이 가면 커짐
			add(from, if isClosed then UDim2.fromOffset(20, 20) else UDim2.fromOffset(14, 14), 45, Color3.fromRGB(255, 230, 60))
		elseif i <= #points then
			add(from, UDim2.fromOffset(9, 9), 45, Color3.fromRGB(225, 45, 70))
		end
	end
end

local drawnZoom = 0
local function updateView()
	local minZoom = getMinZoom()
	zoom = math.clamp(zoom, minZoom, MAX_ZOOM)
	view = Vector2.new(math.clamp(view.X, origin.X, origin.X + mapSize), math.clamp(view.Y, origin.Y, origin.Y + mapSize))
	local corner = canvas.AbsoluteSize / 2 + (origin - view) * zoom
	content.Position = UDim2.fromOffset(corner.X, corner.Y)
	content.Size = UDim2.fromOffset(mapSize * zoom, mapSize * zoom)
	if drawnZoom ~= zoom then -- 이동만 했을 때는 표시의 크기가 그대로
		drawnZoom = zoom
		structures.Visible = zoom >= STRUCTURE_ZOOM
		for id, frame in frames do
			resize(frame, kindOf[items[id].Kind], items[id])
		end
		if ghost and placing then
			resize(ghost, kindOf[placing])
			ghost.Visible = true
		end
	end
	drawSketch()
end

local function zoomAt(screen: Vector2, scale: number)
	local before = toWorld(screen)
	zoom = math.clamp(zoom * scale, getMinZoom(), MAX_ZOOM)
	view += before - toWorld(screen) -- 마우스가 가리키는 곳은 제자리에
	updateView()
end

-- 동굴과 입구를 이은 길을 선으로 다시 그림
local function drawLinks(list: { { number } })
	links:ClearAllChildren()
	for _, link in list do
		local from, to = Vector2.new(link[1], link[2]), Vector2.new(link[3], link[4])
		local path, middle = to - from, (from + to) / 2
		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = toScale(middle.X, middle.Y)
		frame.Size = UDim2.fromScale(path.Magnitude / mapSize, 18 / mapSize) -- 길의 너비
		frame.Rotation = math.deg(math.atan2(path.Y, path.X))
		frame.BackgroundColor3 = kindOf.Cave.Color
		frame.BorderSizePixel = 0
		frame.Parent = links
	end
end

-- 서버가 보낸 시설의 모양을 그림 (형식은 MapEditService 의 getStructures). 위치와 크기를 모두 비율로 놓아서 확대해도 그대로 맞음
local function drawStructures(data: buffer)
	for at = 0, buffer.len(data) - 24, 24 do
		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = toScale(buffer.readf32(data, at), buffer.readf32(data, at + 4))
		frame.Size = UDim2.fromScale(buffer.readf32(data, at + 8) / mapSize, buffer.readf32(data, at + 12) / mapSize)
		frame.Rotation = buffer.readf32(data, at + 16)
		frame.BackgroundColor3 = Color3.fromRGB(buffer.readu8(data, at + 20), buffer.readu8(data, at + 21), buffer.readu8(data, at + 22))
		frame.BorderSizePixel = 0
		if buffer.readu8(data, at + 23) == 1 then
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.5, 0)
			corner.Parent = frame
		end
		frame.Parent = structures
		if at % (24 * 500) == 0 then
			task.wait() -- 게임이 멈추지 않게 나눠서
		end
	end
end

-- 서버가 보낸 땅의 높이와 종류를 그림으로 바꿈. 북서쪽에서 빛이 비치는 음영과 20 스터드마다의 등고선
local function paint(data: buffer, count: number)
	local pixels = buffer.create(count * count * 4)
	local step = mapSize / count
	local function getHeight(column: number, row: number): number
		column, row = math.clamp(column, 0, count - 1), math.clamp(row, 0, count - 1)
		return buffer.readu16(data, (row * count + column) * 3) / 100 - 50
	end
	for row = 0, count - 1 do
		for column = 0, count - 1 do
			local index = row * count + column
			local kind, height = buffer.readu8(data, index * 3 + 2), getHeight(column, row)
			local r, g, b = 226, 235, 244 -- 눈
			if kind == 1 then
				r, g, b = 142, 196, 226 -- 얼음
			elseif kind == 2 then
				r, g, b = 22, 44, 62 -- 바다
			elseif kind == 3 then
				r, g, b = 150, 152, 158 -- 바위
			end
			if kind ~= 2 then
				local slope = (getHeight(column + 1, row) - getHeight(column - 1, row) + getHeight(column, row + 1) - getHeight(column, row - 1)) / (2 * step)
				local shade = math.clamp(0.78 + slope * 0.55 + height / 1600, 0.4, 1.08)
				local band = math.floor(height / 20)
				if band ~= math.floor(getHeight(column + 1, row) / 20) or band ~= math.floor(getHeight(column, row + 1) / 20) then
					shade *= 0.86
				end
				r, g, b = math.min(255, r * shade), math.min(255, g * shade), math.min(255, b * shade)
			end
			buffer.writeu8(pixels, index * 4, r)
			buffer.writeu8(pixels, index * 4 + 1, g)
			buffer.writeu8(pixels, index * 4 + 2, b)
			buffer.writeu8(pixels, index * 4 + 3, 255)
		end
		if row % 40 == 0 then
			task.wait()
		end
	end
	local size = Vector2.new(count, count)
	local image = AssetService:CreateEditableImage({ Size = size })
	image:WritePixelsBuffer(Vector2.zero, size, pixels)
	picture.ImageContent = Content.fromObject(image)
end

-- 고르기와 서버에 요청하기 ---------------------------------------------------------
local actionButtons: { TextButton } = {} -- 물건을 골라야 쓸 수 있는 버튼들
local lastNotice: string? = nil -- 방금 요청은 됐지만 서버가 알려 줄 것이 있을 때 (이어지지 않은 동굴 등)
local lastSkipped = 0 -- 방금 선으로 놓을 때 물이나 건물에 걸려 비워 둔 담장의 수
local lastArea: { string }? = nil -- 방금 영역으로 심은 나무들. 지도를 클릭해 고르거나 다른 것을 고치면 잊음 (나중에 실수로 지우지 않게)
local function select(id: string?)
	selected = id
	lastArea = nil
	selection.Parent = if id then frames[id] else nil
	for _, button in actionButtons do
		button.TextTransparency = if id then 0 else 0.6
	end
	local item = id and items[id]
	if item then
		say(string.format(if item.Kind == "CaveMouth" then "%s 선택  (X %.0f, Z %.0f, %d도)  밝은 줄이 바깥쪽이에요" else "%s 선택  (X %.0f, Z %.0f, %d도)", kindOf[item.Kind].Name, item.X, item.Z, math.round(item.Turn) % 360))
	else
		say()
	end
end

-- 요청하고, 돌아온 대로 지도를 고침. 돌려주는 값: 잘 됐는지
local function request(...: any): boolean
	if isBusy then
		return false
	end
	isBusy = true
	local arguments = table.pack(...)
	local ok, result = pcall(function()
		return MapEdit:InvokeServer(table.unpack(arguments, 1, arguments.n))
	end)
	isBusy = false
	if not ok or not result then
		say("서버가 대답하지 않아요. 출력 창을 확인해 주세요.", true)
		return false
	elseif result.Error then
		say(result.Error, true)
		return false
	end
	for _, id in result.Removed or {} do
		if selected == id then
			select(nil)
		end
		if frames[id] then
			frames[id]:Destroy()
		end
		frames[id], items[id] = nil, nil
	end
	for _, item in result.Set or {} do
		items[item.Id] = item
		draw(item)
	end
	if result.Set then
		lastArea = result.Area
		lastSkipped = result.Skipped or 0
	end
	if result.Links then
		drawLinks(result.Links)
	end
	if result.Id then
		select(result.Id)
	end
	lastNotice = result.Notice
	if result.Notice then
		say(string.format("%s: %s", kindOf[items[result.Id].Kind].Name, result.Notice), true)
	end
	return true
end

local kindButtons: { [string]: TextButton } = {}
local toolButtons: { [string]: TextButton } = {} -- Outdoor, Facility, Indoor, Terrain, Select, Move
-- 켜진 탭과 도구를 표시하고, 탭에 맞는 종류만 보여 줌
local function refreshTools()
	local active = { [tab] = true, Select = not isMoveMode and not placing, Move = isMoveMode }
	for id, button in toolButtons do
		button.BackgroundColor3 = if active[id] then ACTIVE_COLOR else BUTTON_COLOR
	end
	local count = 0
	for id, button in kindButtons do
		button.Visible = kindOf[id].IsErase == true or getTab(kindOf[id]) == tab
		count += if button.Visible then 1 else 0
	end
	local height = 50 + math.max(2, math.ceil(count / 8)) * 50 -- 한 줄에 여덟 개
	bottom.Size = UDim2.fromOffset(8 * 82 + 14, height)
	warning.Position = UDim2.new(0.5, 0, 1, -height - 22)
end
local function setPlacing(id: string?)
	placing = id
	placingTurn = 0
	pendingErase = nil
	table.clear(points)
	drawSketch()
	isMoveMode = isMoveMode and id == nil -- 새로 놓기를 시작하면 옮기기는 꺼짐
	refreshTools()
	for kindId, button in kindButtons do
		button.BackgroundColor3 = if kindId == id then ACTIVE_COLOR else BUTTON_COLOR
	end
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	if id and kindOf[id].IsLine then
		select(nil)
		say(string.format("%s: 담장을 따라 꺾이는 곳마다 점을 찍으세요. 마지막 점을 다시 클릭하거나 Enter 를 누르면 놓여요. 오른쪽 클릭으로 점 취소", kindOf[id].Name))
	elseif id and kindOf[id].IsField then
		select(nil)
		say(string.format(
			if kindOf[id].IsErase then "%s: 점을 3개 이상 찍고 시작점을 다시 클릭하면 지울 것의 수를 보여 줘요. 오른쪽 클릭으로 점 취소" else "%s: 점을 3개 이상 찍고 시작점을 다시 클릭하면 그 안을 채워요. 오른쪽 클릭으로 점 취소",
			kindOf[id].Name
		))
	elseif id then
		select(nil)
		local new = newMarker(kindOf[id], markers)
		new.BackgroundTransparency = 0.4
		new.ZIndex = 9
		resize(new, kindOf[id])
		new.Visible = true
		ghost = new
		say(string.format(
			if kindOf[id].IsTree then "%s: 놓을 곳을 클릭하세요. 방향은 무작위로 정해져요. 오른쪽 클릭으로 그만두기" elseif id == "CaveMouth" then "%s: 절벽이나 비탈의 바로 앞을 클릭하세요. 절벽 면을 클릭하면 중간 높이에 생겨요. 방향은 저절로 정해져요. 오른쪽 클릭으로 그만두기" elseif id == "Pier" then "%s: 밝은 줄이 땅 쪽이에요. 누른 채 좌우로 움직이면 회전하고, 떼면 놓여요. 오른쪽 클릭으로 그만두기" else "%s: 놓을 곳을 누른 채 좌우로 움직이면 회전하고, 떼면 놓여요. 오른쪽 클릭으로 그만두기",
			kindOf[id].Name
		))
	else
		say()
	end
end

local function rotate()
	if placing and ghost then
		if kindOf[placing].IsTree then
			return -- 나무는 서버가 무작위로 돌림
		end
		placingTurn = (placingTurn + TURN_STEP) % 360
		ghost.Rotation = -placingTurn
	elseif selected and not kindOf[items[selected].Kind].IsTree then
		local item = items[selected]
		request("Move", item.Id, item.X, item.Z, (item.Turn + TURN_STEP) % 360)
	end
end

-- 영역 지우기: 그려 둔 영역과 고른 것을 잊음
local function cancelErase()
	pendingErase = nil
	table.clear(points)
	drawSketch()
end

-- 가운데가 영역 안에 있는 것을 모아 종류별 수를 보여 주고, Delete 를 기다림. 시작 지점은 빼고, 실내 탭에서는 가구만, 지형 탭에서는 지형만, 야외시설 탭에서는 야외시설만. 실외 탭에서는 지형과 야외시설을 남김
local function prepareErase(center: Vector2, offsets: { number })
	local ids, counts = {}, {}
	for id, item in items do
		local kind = kindOf[item.Kind]
		if id ~= "Start" and (getTab(kind) == tab or (tab == "Outdoor" and kind.IsSmall)) and isInField(offsets, item.X - center.X, item.Z - center.Y) then
			table.insert(ids, id)
			counts[item.Kind] = (counts[item.Kind] or 0) + 1
		end
	end
	if #ids == 0 then
		cancelErase()
		say("이 영역에는 지울 것이 없어요. 다시 점을 찍어 주세요.", true)
		return
	end
	local parts = {}
	for _, kind in KINDS do -- 목록의 순서대로
		if counts[kind.Id] then
			table.insert(parts, string.format("%s %d", kind.Name, counts[kind.Id]))
		end
	end
	pendingErase = ids
	drawSketch()
	say(string.format("모두 %d개를 지울까요? Delete: 지우기, 오른쪽 클릭: 취소  (%s)", #ids, table.concat(parts, ", ")), true)
end

local function removeSelected()
	if pendingErase then
		local ids = pendingErase
		cancelErase()
		say("지우는 중...")
		if request("RemoveAll", ids) then
			local left = 0 -- 위에 건물이 있어서 지우지 못한 절벽 등
			for _, id in ids do
				left += if items[id] then 1 else 0
			end
			say(string.format(
				"%d개를 지웠어요.%s 계속 지우려면 다시 점을 찍고, 오른쪽 클릭으로 그만두기",
				#ids - left, if left > 0 then string.format(" %d개는 건물이나 동굴 입구가 걸쳐 있어서 남겼어요.", left) else ""
			), left > 0)
		end
	elseif selected then
		request("Remove", selected)
	elseif lastArea then -- 방금 영역으로 심은 나무나 선으로 놓은 담장을 모두 지움
		local count = #lastArea
		local first = items[lastArea[1]]
		local isFence = first ~= nil and kindOf[first.Kind].IsFence == true
		if request("RemoveAll", lastArea) then
			say(string.format(if isFence then "방금 놓은 담장 %d개를 지웠어요." else "방금 심은 나무 %d그루를 지웠어요.", count))
		end
	end
end

-- 도구와 탭 바꾸기
local function setMoveMode(isOn: boolean)
	setPlacing(nil)
	isMoveMode = isOn
	refreshTools()
	say()
end

local function setTab(newTab: string)
	local isOn = newTab == "Indoor"
	local item = selected and items[selected]
	setPlacing(nil)
	select(nil)
	tab = newTab
	refreshTools()
	if isOn and item and kindOf[item.Kind].IsBuilding then -- 고른 건물의 안을 바로 보여 줌
		view, zoom = Vector2.new(item.X, item.Z), 12
		updateView()
	end
	if isOn and zoom < PROP_ZOOM then
		say("가구는 확대해야 보여요. 꾸밀 건물을 휠로 확대하세요. (실외 탭에서 건물을 고르고 실내를 누르면 바로 확대돼요)")
	elseif newTab == "Facility" then
		say("야외시설: 종류를 고르고 지도를 클릭하세요. 누른 채 좌우로 움직이면 회전해요. 밝은 줄이 앞쪽이에요. 나무 담장과 울타리는 점을 찍어 선으로 그려요.")
	elseif newTab == "Terrain" then
		say("지형: 아래에서 바닥을 고르고 둘레를 따라 점을 찍은 뒤, 시작점을 다시 클릭하세요. 겹치면 나중에 그린 것이 위에 덮이고, 지우면 원래 땅으로 돌아가요.")
	end
end

-- 지금 탭에서 마우스가 가리키는 물건. 겹치면 가구 → 건물 → 나무 → 밭 순서
local function findItem(screen: Vector2): string?
	local point = toWorld(screen)
	local found, best = nil, math.huge
	for id, item in items do
		local kind = kindOf[item.Kind]
		if isShown(kind) and getTab(kind) == tab then
			local dx, dz = point.X - item.X, point.Y - item.Z
			local turn = math.rad(item.Turn)
			local x, z = dx * math.cos(turn) - dz * math.sin(turn), dx * math.sin(turn) + dz * math.cos(turn)
			local half = getPixels(kind, item) / zoom / 2 + Vector2.one * 3 / zoom -- 3픽셀쯤 넉넉하게
			if math.abs(x) <= half.X and math.abs(z) <= half.Y and (not item.Corners or zoom < 0.4 or isInField(item.Corners, x, z)) then -- 많이 축소했을 때는 감싸는 네모로 넉넉하게
				local rank = if kind.Id == "Cave" then 3.5 elseif kind.IsField then 4 elseif kind.IsTree then 3 elseif kind.IsBuilding then 2 else 1
				local score = rank * 100000 + math.sqrt(dx * dx + dz * dz)
				if score < best then
					found, best = id, score
				end
			end
		end
	end
	return found
end

-- 열고 닫기 -------------------------------------------------------------------
local SINK = "MapEditorSink"
local isLoaded = false

local function close()
	if not isOpen then
		return
	end
	isOpen, pan = false, nil
	setPlacing(nil)
	select(nil)
	canvas.Visible, openButton.Visible = false, true
	ContextActionService:UnbindAction(SINK)
	ProximityPromptService.Enabled = true
	if player:GetAttribute("OpenWindow") == "MapEditor" then
		player:SetAttribute("OpenWindow", "")
	end
end

local you = addText("TextLabel", "📍 나", UDim2.fromOffset(50, 18), labels) -- 내 캐릭터의 위치
you.AnchorPoint = Vector2.new(0.5, 1)
you.BackgroundTransparency = 1
you.TextColor3 = Color3.fromRGB(220, 40, 60)
you.TextStrokeColor3, you.TextStrokeTransparency = WHITE, 0.2

local function open()
	if isOpen or isBusy then
		return
	end
	isOpen, isBusy = true, true
	canvas.Visible, openButton.Visible = true, false
	player:SetAttribute("OpenWindow", "MapEditor") -- 다른 창과 건축 모드가 닫히게
	ProximityPromptService.Enabled = false
	-- 지도를 보는 동안 키보드와 마우스가 게임(이동, 카메라, 단축키)에 전해지지 않게 함
	ContextActionService:BindActionAtPriority(SINK, function()
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 100, Enum.UserInputType.Keyboard, Enum.UserInputType.MouseWheel, Enum.UserInputType.MouseButton2, Enum.UserInputType.MouseButton3)
	say(if isLoaded then "불러오는 중..." else "지도를 그리는 중... 처음에는 몇 초 걸려요.")

	local ok, data = pcall(function()
		return MapEdit:InvokeServer("Open", not isLoaded) -- 지형은 처음 한 번만 받음
	end)
	isBusy = false
	if not ok or not data or not data.Items then
		close()
		warn("[MapEditor] 열지 못했습니다: " .. tostring(data))
		return
	end
	stage = data.Stage
	mapSize = data.Size
	origin = data.Center - Vector2.one * (mapSize / 2)
	kindOf.House.Size = Vector2.new(data.Footprints.House.X, data.Footprints.House.Z)
	kindOf.WholeHouse.Size = kindOf.House.Size
	kindOf.Home.Size = Vector2.new(data.Footprints.Home.X, data.Footprints.Home.Z)
	kindOf.Pier.Size = Vector2.new(data.Footprints.Pier.X, data.Footprints.Pier.Z)
	local isPainted = true
	if not isLoaded then
		isLoaded = true
		view, zoom = data.Center, 0 -- 처음에는 섬 전체
		for _, place in data.Landmarks do
			local label = addText("TextLabel", place.Name, UDim2.fromOffset(130, 18), labels)
			label.AnchorPoint = Vector2.new(0.5, 0.5)
			label.Position = toScale(place.X, place.Z)
			label.BackgroundTransparency = 1
			label.TextSize = 13
			label.TextColor3 = Color3.fromRGB(30, 34, 48)
			label.TextStrokeColor3, label.TextStrokeTransparency = WHITE, 0.3
		end
		task.spawn(drawStructures, data.Structures)
		local painted, problem = pcall(paint, data.Map, data.Cells)
		isPainted = painted
		if not painted then
			warn("[MapEditor] 지형 그림을 만들지 못했습니다 (물건은 그대로 다룰 수 있음): " .. tostring(problem))
		end
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	you.Visible = root ~= nil
	if root then
		you.Position = toScale(root.Position.X, root.Position.Z)
	end

	-- 닫은 사이에 바뀌었을 수 있으므로 표시를 새로 그림
	for _, frame in frames do
		frame:Destroy()
	end
	table.clear(frames)
	table.clear(items)
	drawnZoom = 0
	updateView()
	drawLinks(data.Links)
	for _, item in data.Items do
		items[item.Id] = item
		draw(item)
	end
	if isPainted then
		say()
	else
		say("지형 그림은 만들지 못했어요 (출력 창 참고). 물건은 그대로 다룰 수 있어요.", true)
	end
end

-- 에디터가 열려 있는 동안 저장 프로그램이 켜져 있는지 계속 확인
local WATCHER_SECONDS = 4
task.spawn(function()
	while true do
		if isOpen and isLoaded then
			local ok, result = pcall(function()
				return MapEdit:InvokeServer("Watcher")
			end)
			local text = if ok and result then WARNINGS[result.State] else nil
			if ok and result and result.State == "Unknown" then
				text = "⚠️ 저장 프로그램이 켜져 있는지 확인하지 못했어요.\n" .. tostring(result.Problem)
			end
			warning.Visible = text ~= nil
			warningText.Text = text or ""
			task.wait(WATCHER_SECONDS)
		else
			task.wait(0.3)
		end
	end
end)

local function closeAndTell()
	if isBusy then
		return
	end
	close()
	pcall(function()
		MapEdit:InvokeServer("Close")
	end)
end

local function toggle()
	if isOpen then
		closeAndTell()
	else
		open()
	end
end

-- 버튼 ----------------------------------------------------------------------
for order, kind in KINDS do
	local button = addText("TextButton", kind.Name, UDim2.fromOffset(76, 44), palette)
	button.LayoutOrder = order
	button.TextSize = 13
	button.TextYAlignment = Enum.TextYAlignment.Bottom
	addCorner(button)
	local chip = Instance.new("Frame")
	chip.Size = UDim2.fromOffset(22, 14)
	chip.AnchorPoint = Vector2.new(0.5, 0)
	chip.Position = UDim2.new(0.5, 0, 0, 6)
	chip.BackgroundColor3 = kind.Color
	chip.BorderSizePixel = 0
	chip.Parent = button
	kindButtons[kind.Id] = button
	button.Activated:Connect(function()
		if isBusy then
			return
		end
		setPlacing(if placing == kind.Id then nil else kind.Id)
		if placing and kind.IsSmall and zoom < PROP_ZOOM then
			say("가구는 확대해야 보여요. 놓을 곳을 휠로 확대한 뒤 클릭하세요.")
		end
	end)
end

local function addTool(order: number, id: string, text: string, action: () -> ())
	local button = addText("TextButton", text, UDim2.fromOffset(100, 32), tools)
	button.LayoutOrder = order
	addCorner(button)
	toolButtons[id] = button
	button.Activated:Connect(function()
		if not isBusy then
			action()
		end
	end)
end
addTool(1, "Outdoor", "🌲 실외", function()
	setTab("Outdoor")
end)
addTool(2, "Facility", "🪑 야외시설", function()
	setTab("Facility")
end)
addTool(3, "Indoor", "🛋️ 실내", function()
	setTab("Indoor")
end)
addTool(4, "Terrain", "⛰️ 지형", function()
	setTab("Terrain")
end)
local gap = Instance.new("Frame") -- 탭과 도구 사이
gap.Size = UDim2.fromOffset(24, 1)
gap.BackgroundTransparency = 1
gap.LayoutOrder = 5
gap.Parent = tools
addTool(6, "Select", "👆 선택", function()
	setMoveMode(false)
end)
addTool(7, "Move", "✋ 옮기기", function()
	setMoveMode(true)
end)
refreshTools()

local function addAction(order: number, text: string, needsItem: boolean, action: () -> ()): TextButton
	local button = addText("TextButton", text, UDim2.fromOffset(134, 38), side)
	button.LayoutOrder = order
	addCorner(button)
	if needsItem then
		button.TextTransparency = 0.6
		table.insert(actionButtons, button)
	end
	button.Activated:Connect(action)
	return button
end
local function zoomMiddle(scale: number)
	zoomAt(canvas.AbsolutePosition + canvas.AbsoluteSize / 2, scale)
end
addAction(1, "🔍 확대", false, function()
	zoomMiddle(1.6)
end)
addAction(2, "🔎 축소", false, function()
	zoomMiddle(1 / 1.6)
end)
addAction(3, "🗺️ 섬 전체", false, function()
	view, zoom = origin + Vector2.one * (mapSize / 2), 0
	updateView()
end)
addAction(4, "↻ 회전 (R)", true, rotate)
addAction(5, "🗑️ 삭제 (Del)", true, removeSelected)
addAction(6, "🚶 여기로 이동", true, function()
	local item = selected and items[selected]
	if item then
		say("이동하는 중...")
		if request("Goto", item.X, item.Z) then
			close()
		end
	end
end)
addAction(7, "💾 저장", false, function()
	if request("Save") then
		say("저장했어요. 터미널에 tools/dev.sh 가 켜져 있으면 다음 Play 에도 그대로 나와요.")
	end
end).BackgroundColor3 = ACTIVE_COLOR
addAction(8, "✕ 닫기 (M)", false, closeAndTell)
openButton.Activated:Connect(toggle)

-- 마우스와 키보드 ---------------------------------------------------------------
-- 다 그린 영역(points)을 놓거나 심거나, 지울 것을 고름
local function finishArea(kindId: string)
	if AreaShape.CrossesPath(points, points[#points], points[1]) then
		say("마지막 점과 시작점을 잇는 선이 엇갈려요. 오른쪽 클릭으로 점을 취소하고 다시 찍어 주세요.", true)
		return
	end
	local low, high = points[1], points[1]
	for _, point in points do
		low, high = low:Min(point), high:Max(point)
	end
	local center, offsets = (low + high) / 2, {}
	for _, point in points do
		table.insert(offsets, point.X - center.X)
		table.insert(offsets, point.Y - center.Y)
	end
	if kindOf[kindId].IsErase then
		prepareErase(center, offsets) -- 어디를 지울지 보이게 영역은 남아 있음
		return
	end
	say("만드는 중... 넓은 영역은 몇 초 걸려요.")
	if not request("Add", kindId, center.X, center.Y, 0, offsets) then
		return -- 까닭은 request 가 알려 줌. 점을 고쳐서 다시 완성할 수 있게 그린 것을 남겨 둠
	end
	table.clear(points)
	drawSketch()
	if lastNotice then
		return -- 서버가 알려 준 것을 계속 보여 줌
	elseif lastArea then
		say(string.format("%s에 %d그루 심음. Delete 로 모두 취소, 다시 점을 찍어 계속 심기, 오른쪽 클릭으로 그만두기", kindOf[kindId].Name, #lastArea))
	else
		say(string.format("%s 놓음. 계속 그리려면 다시 점을 찍고, 오른쪽 클릭으로 그만두기", kindOf[kindId].Name))
	end
end

-- 영역의 점을 하나 찍음. 시작점 근처를 찍으면 완성
local function addPoint(kindId: string, point: Vector2)
	if pendingErase then -- 지우지 않고 다시 클릭하면 새 영역을 그리기 시작
		cancelErase()
	end
	if isClosing(point) then
		finishArea(kindId)
		return
	end
	local last = points[#points]
	if last and (point - last).Magnitude * zoom < DRAG_START then
		return -- 같은 자리를 두 번 클릭함
	elseif #points >= AreaShape.MaxPoints then
		say(string.format("점은 %d개까지 찍을 수 있어요. 시작점을 클릭해 완성하세요.", AreaShape.MaxPoints), true)
		return
	elseif last and AreaShape.CrossesPath(points, last, point) then
		say("선이 엇갈려요. 다른 자리를 찍어 주세요.", true)
		return
	end
	table.insert(points, point)
	drawSketch()
	sayPoints(kindId)
end

-- 그린 선을 따라 담장을 놓음. isLoop: 마지막 점에서 시작점까지도 이음
local function finishLine(kindId: string, isLoop: boolean)
	local start, offsets = points[1], {}
	for _, point in points do
		table.insert(offsets, point.X - start.X)
		table.insert(offsets, point.Y - start.Y)
	end
	if isLoop then
		table.insert(offsets, 0)
		table.insert(offsets, 0)
	end
	if not request("Add", kindId, start.X, start.Y, 0, offsets) then
		return -- 까닭은 request 가 알려 줌. 고쳐서 다시 놓을 수 있게 그린 선은 남겨 둠
	end
	table.clear(points)
	drawSketch()
	say(string.format(
		"%s %d개 놓음.%s Delete 로 모두 취소, 다시 점을 찍어 계속 놓기, 오른쪽 클릭으로 그만두기",
		kindOf[kindId].Name, if lastArea then #lastArea else 0, if lastSkipped > 0 then string.format(" %d개는 물이나 건물에 걸려 비워 뒀어요.", lastSkipped) else ""
	), lastSkipped > 0)
end

-- 선의 점을 하나 찍음. 시작점을 찍으면 한 바퀴 두르고, 마지막 점을 다시 찍으면 거기서 끝남
local function addLinePoint(kindId: string, point: Vector2)
	local last = points[#points]
	if isClosing(point) then
		finishLine(kindId, true)
		return
	elseif last and (point - last).Magnitude * zoom <= CLOSE_DISTANCE then
		if #points >= 2 then
			finishLine(kindId, false)
		end
		return
	elseif #points >= AreaShape.MaxPoints then
		say(string.format("점은 %d개까지 찍을 수 있어요. 마지막 점을 다시 클릭해 놓으세요.", AreaShape.MaxPoints), true)
		return
	end
	table.insert(points, snapPoint(point))
	drawSketch()
	sayPoints(kindId)
end

type Drag = { From: Vector2, View: Vector2, Item: string?, IsMoving: boolean, IsRight: boolean, IsPlacing: boolean, CanMove: boolean, Turn: number } -- IsPlacing: 새로 놓으려고 누르고 있는 중, CanMove: 옮기기 도구로 물건을 잡았는지
local drag: Drag? = nil

local function getPoint(input: InputObject): Vector2
	return Vector2.new(input.Position.X, input.Position.Y)
end

local function isOverPanel(screen: Vector2): boolean
	for _, panel in panels do
		local offset = screen - panel.AbsolutePosition
		if panel.Visible and offset.X >= 0 and offset.Y >= 0 and offset.X <= panel.AbsoluteSize.X and offset.Y <= panel.AbsoluteSize.Y then
			return true
		end
	end
	return false
end

UserInputService.InputBegan:Connect(function(input, handled)
	if input.KeyCode == Enum.KeyCode.M and (isOpen or not handled) and not UserInputService:GetFocusedTextBox() then
		toggle()
		return
	end
	if isOpen and input.UserInputType == Enum.UserInputType.MouseButton3 then
		local point = getPoint(input)
		if not drag and not isOverPanel(point) then -- 다른 버튼으로 끄는 중에는 자리가 어긋나지 않게 무시
			pan = { From = point, View = view }
		end
		return
	end
	if not isOpen or isBusy then
		return
	end
	if input.KeyCode == Enum.KeyCode.R then
		rotate()
	elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then
		if placing and kindOf[placing].IsLine and #points >= 2 and not drag then
			finishLine(placing, false)
		end
	elseif input.KeyCode == Enum.KeyCode.Delete or input.KeyCode == Enum.KeyCode.Backspace then
		removeSelected()
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2 then
		local point = getPoint(input)
		local isRight = input.UserInputType == Enum.UserInputType.MouseButton2
		if drag and drag.IsPlacing and isRight then -- 누른 채 오른쪽 클릭: 놓지 않고 그만두기
			drag = nil
			setPlacing(nil)
			return
		end
		if drag or pan or isOverPanel(point) then
			return
		end
		drag = { From = point, View = view, Item = if isRight or placing then nil else findItem(point), IsMoving = false, IsRight = isRight, IsPlacing = placing ~= nil and not isRight, CanMove = isMoveMode, Turn = placingTurn }
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if not isOpen then
		return
	end
	local point = getPoint(input)
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		if not isOverPanel(point) and not drag and not pan then -- 끄는 중에는 자리가 어긋나지 않게 확대하지 않음
			zoomAt(point, 1.2 ^ math.clamp(input.Position.Z, -3, 3))
		end
	elseif input.UserInputType == Enum.UserInputType.MouseMovement then
		if pan and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton3) then
			pan = nil -- 창 밖에서 버튼을 뗐을 때
		elseif pan then
			view = pan.View - (point - pan.From) / zoom
			updateView()
		end
		pointer = toWorld(point) -- 옮긴 지도를 기준으로
		if placing and kindOf[placing].IsLine then
			pointer = snapPoint(pointer)
		end
		if #points > 0 then
			drawSketch()
		end
		if ghost and not (drag and drag.IsPlacing) then -- 누르고 있는 동안에는 자리가 고정됨
			local world = toWorld(point)
			ghost.Position = toScale(world.X, world.Y)
		end
		if not drag then
			return
		end
		local offset = point - drag.From
		drag.IsMoving = drag.IsMoving or offset.Magnitude >= DRAG_START
		if not drag.IsMoving then
			return
		end
		local item = drag.Item and items[drag.Item]
		if drag.IsPlacing then
			if ghost and not kindOf[placing].IsTree then
				placingTurn = math.round((drag.Turn - offset.X * DRAG_TURN) / 5) * 5 % 360 -- 오른쪽으로 끌면 시계 방향
				ghost.Rotation = -placingTurn
				say(string.format("%s: %d도. 버튼을 떼면 놓여요.", kindOf[placing].Name, placingTurn))
			end
		elseif item and drag.CanMove then -- 물건을 끄는 중: 표시만 따라오고, 놓을 때 서버에 요청
			frames[item.Id].Position = toScale(item.X + offset.X / zoom, item.Z + offset.Y / zoom)
		else
			view = drag.View - offset / zoom
			updateView()
		end
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton3 then
		pan = nil
		return
	end
	local current = drag
	if not current or input.UserInputType ~= (if current.IsRight then Enum.UserInputType.MouseButton2 else Enum.UserInputType.MouseButton1) then
		return
	end
	drag = nil
	if not isOpen or isBusy then
		return
	end
	local point = getPoint(input)
	if current.IsPlacing then
		if placing and kindOf[placing].IsLine then
			addLinePoint(placing, toWorld(current.From))
		elseif placing and kindOf[placing].IsField then
			addPoint(placing, toWorld(current.From))
		elseif placing then
			local world = toWorld(current.From) -- 처음 누른 자리에 놓음
			local kindId, turn = placing, placingTurn
			if request("Add", kindId, world.X, world.Y, turn) then
				if kindId == "Start" then -- 하나뿐이라 이어서 놓지 않음
					setPlacing(nil)
					say("시작 지점을 옮겼어요. 다음에 태어날 때부터 여기에서 시작해요.")
					return
				end
				if lastNotice then
					return -- 서버가 알려 준 것을 계속 보여 줌
				end
				say(string.format("%s 놓음. 계속 놓으려면 다시 클릭, 오른쪽 클릭으로 그만두기", kindOf[kindId].Name))
			end
		end
	elseif not current.IsMoving then -- 제자리에서 클릭
		if current.IsRight and pendingErase then
			cancelErase()
			say("지우지 않았어요. 다시 점을 찍거나, 오른쪽 클릭으로 그만두기")
		elseif current.IsRight and #points > 0 then -- 마지막에 찍은 점을 취소
			table.remove(points)
			drawSketch()
			if placing and #points > 0 then
				sayPoints(placing)
			else
				say("점을 모두 취소했어요. 다시 점을 찍거나, 오른쪽 클릭으로 그만두기")
			end
		elseif current.IsRight then
			setPlacing(nil)
		else
			select(current.Item)
		end
	elseif current.CanMove and current.Item and items[current.Item] then
		local item = items[current.Item]
		local offset = (point - current.From) / zoom
		if not request("Move", item.Id, item.X + offset.X, item.Z + offset.Y, item.Turn) and items[item.Id] then
			draw(item) -- 옮기지 못했으면 제자리로
		end
	end
end)

canvas:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	if isOpen and isLoaded then
		updateView()
	end
end)
