-- ReplicatedStorage -> AreaShape (ModuleScript)
-- 로컬 파일: src/replicated/AreaShape.luau
--
-- 맵 에디터로 그리는 다각형 영역의 규칙. 클라이언트(점을 찍을 때)와 서버(놓기 전 확인)가 같은 규칙을 씀
--   점은 둘레를 도는 순서로 이어짐. 움푹 들어간 모양도 되지만, 선이 서로 엇갈리면 안 됨

local AreaShape = {}

AreaShape.MinPoints = 3
AreaShape.MaxPoints = 40 -- 많을수록 땅을 칠하고 채우는 계산이 느려짐

-- 점 p 가 선 a → b 의 어느 쪽인지 (양수, 음수, 0 이면 선 위)
local function getSide(a: Vector2, b: Vector2, p: Vector2): number
	return (b.X - a.X) * (p.Y - a.Y) - (b.Y - a.Y) * (p.X - a.X)
end

-- 선 a-b 와 선 c-d 가 엇갈리는지
function AreaShape.Crosses(a: Vector2, b: Vector2, c: Vector2, d: Vector2): boolean
	return getSide(a, b, c) * getSide(a, b, d) < 0 and getSide(c, d, a) * getSide(c, d, b) < 0
end

-- 점을 차례로 이은 선들 가운데 선 a-b 와 엇갈리는 것이 있는지. 끝점이 같은 이웃한 선은 엇갈리지 않은 것으로 침
function AreaShape.CrossesPath(points: { Vector2 }, a: Vector2, b: Vector2): boolean
	for i = 1, #points - 1 do
		if AreaShape.Crosses(points[i], points[i + 1], a, b) then
			return true
		end
	end
	return false
end

-- 처음과 끝까지 이은 둘레가 스스로 엇갈리는지
function AreaShape.IsCrossed(points: { Vector2 }): boolean
	for i, from in points do
		if AreaShape.CrossesPath(points, from, points[i % #points + 1]) then
			return true
		end
	end
	return false
end

return AreaShape
