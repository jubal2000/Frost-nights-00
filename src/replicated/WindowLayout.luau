-- ReplicatedStorage -> WindowLayout (ModuleScript)
-- 로컬 파일: src/replicated/WindowLayout.luau
--
-- 창을 놓는 자리: 장비 창(EquipmentUI)은 화면 왼쪽, 가방 창(InventoryUI)은 오른쪽 (클라이언트에서만 사용)
-- 어떤 창이 열려 있는지는 내 플레이어 속성 "OpenWindow" 에 저장:
--   "Equipment" = 장비 + 가방, "Inventory" = 가방(또는 가구 + 가방), "" = 모두 닫힘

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

WindowLayout.EquipmentSize = Vector2.new(800, 372)
WindowLayout.BagSize = Vector2.new(438, 398)

return WindowLayout
