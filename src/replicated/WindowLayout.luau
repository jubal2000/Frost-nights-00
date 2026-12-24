-- ReplicatedStorage -> WindowLayout (ModuleScript)
-- 로컬 파일: src/replicated/WindowLayout.luau
--
-- 장비 창(EquipmentUI)과 가방 창(InventoryUI)을 나란히 놓는 계산 (클라이언트에서만 사용)
-- 어떤 창이 열려 있는지는 내 플레이어 속성 "OpenWindow" 에 저장:
--   "Equipment" = 장비 + 가방, "Inventory" = 가방(또는 가구 + 가방), "" = 모두 닫힘

local WindowLayout = {}

local GAP = 12
local MARGIN = 12 -- 화면 가장자리와의 간격

-- 두 창의 크기로 배율과 각 창의 가운데 위치(화면 가운데 기준 x)를 정함. 화면이 작으면 함께 줄어듦
function WindowLayout.SideBySide(screen: Vector2, left: Vector2, right: Vector2): (number, number, number)
	local width = left.X + GAP + right.X
	local height = math.max(left.Y, right.Y)
	local scale = math.clamp(math.min(screen.X / (width + MARGIN * 2), screen.Y / (height + MARGIN * 2)), 0.3, 1)
	return scale, (left.X - width) / 2 * scale, (width - right.X) / 2 * scale
end

WindowLayout.EquipmentSize = Vector2.new(800, 372)
WindowLayout.BagSize = Vector2.new(438, 398)

return WindowLayout
