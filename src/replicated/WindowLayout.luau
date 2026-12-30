-- ReplicatedStorage -> WindowLayout (ModuleScript)
-- 로컬 파일: src/replicated/WindowLayout.luau
--
-- 창을 놓는 자리: 장비 창(EquipmentUI)은 화면 왼쪽, 가방 창(InventoryUI)은 오른쪽 (클라이언트에서만 사용)
-- 어떤 창이 열려 있는지는 내 플레이어 속성 "OpenWindow" 에 저장:
--   "Equipment" = 장비 + 가방, "Style" = 장비 창의 꾸미기 탭 + 꾸미기 상점, "Inventory" = 가방(또는 가구 + 가방), "" = 모두 닫힘

local UserInputService = game:GetService("UserInputService")

local WindowLayout = {}

local GAP = 12
local MARGIN = 12 -- 화면 가장자리와의 간격

-- 두 창을 함께 열 때의 배율. 화면이 작으면 겹치지 않게 함께 줄어듦
function WindowLayout.GetSharedScale(screen: Vector2): number
	local left, right = WindowLayout.EquipmentSize, WindowLayout.BagSize
	local width, height = left.X + GAP + right.X, math.max(left.Y, right.Y)
	return math.clamp(math.min(screen.X / (width + MARGIN * 2), screen.Y / (height + MARGIN * 2)), 0.3, 1)
end

-- 창을 화면의 왼쪽 끝(isLeft)이나 오른쪽 끝에 붙이고, 높이는 가운데로
function WindowLayout.Dock(panel: GuiObject, isLeft: boolean)
	panel.AnchorPoint = Vector2.new(if isLeft then 0 else 1, 0.5)
	panel.Position = if isLeft then UDim2.new(0, MARGIN, 0.5, 0) else UDim2.new(1, -MARGIN, 0.5, 0)
end

-- 가방, 가구, 장비 창이 함께 쓰는 칸의 크기와 간격
WindowLayout.Cell = 60
WindowLayout.Gap = 6
WindowLayout.BagColumns = 6
-- 가방에서 스크롤 없이 보이는 줄 수. 화면이 작은 터치 기기는 창이 너무 작게 줄어들지 않게 4줄만 보이고 스크롤
WindowLayout.BagRows = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then 4 else 5
function WindowLayout.GetLength(cells: number): number -- 칸을 이만큼 늘어놓은 길이
	return cells * WindowLayout.Cell + (cells - 1) * WindowLayout.Gap
end
WindowLayout.TabHeight = 38 -- 가방 위쪽의 종류별 필터 탭
WindowLayout.PaidHeight = 32 + WindowLayout.Cell -- 가방 맨 아래의 구매 아이템 줄 (제목 + 한 칸 높이)
WindowLayout.BagSize = Vector2.new(46 + WindowLayout.GetLength(WindowLayout.BagColumns), 86 + WindowLayout.TabHeight + WindowLayout.GetLength(WindowLayout.BagRows) + WindowLayout.PaidHeight)
-- 장비 창: 양쪽에 3칸씩, 가운데에 캐릭터. 높이는 4줄 (권총집이 캐릭터 아래에 나옴)
WindowLayout.EquipmentGap = WindowLayout.Gap * 2 -- 장비 창의 칸 간격은 가방의 두 배
WindowLayout.PreviewWidth = 176 -- 가운데 캐릭터 부분
WindowLayout.EquipmentSize = Vector2.new(64 + (WindowLayout.Cell * 3 + WindowLayout.EquipmentGap * 2) * 2 + WindowLayout.PreviewWidth, 104 + WindowLayout.GetLength(4))

return WindowLayout
