-- ServerScriptService -> MapLayout (ModuleScript)
-- 로컬 파일: src/server/MapLayout.luau
--
-- 지금 스테이지(GameConfig.Stage)의 맵 배치. 맵 에디터(M 키)에서 저장한 것으로, 스테이지마다 MapLayouts 폴더에 파일이 하나씩 있음
--   비어 있으면({}) 집·나무·가구를 GameConfig 에 따라 자동으로 만듦
--   직접 고치지 않음. 터미널에 python3 tools/save_map.py --watch 를 켜 두면 에디터에서 저장할 때마다 파일이 바뀜
--
--   Houses, Homes(주거용 컨테이너): { x, y, z, 각도, 모양 번호, 땅을 따로 골랐는지(1/0), 안의 구조 번호(집만. 음수면 좌우를 뒤집은 것) }
--   Props: { 아이템 Id, x, y, z, 각도, 속한 건물("H3", "C1", 없으면 "Free"), 꼭 들어가는 아이템 Id 또는 "" }
--   Start(시작 지점): { x, z, 각도 } / Fields: { 종류(Corn, Potato, Carrot, Grass, Reed), x, z, 각도, { 꼭짓점들의 x, z (3개부터 AreaShape.MaxPoints 개까지) } }
--   Terrains(바닥 재질·물·절벽): { 종류(GameConfig.Terrain 의 Floors 의 이름, Water, Cliff, RockMountain), x, z, 각도, { 꼭짓점들의 x, z (3개부터 AreaShape.MaxPoints 개까지) }, 수면 높이(물만) }. 겹치면 뒤의 것이 위
--   CaveMouths(동굴 입구): { x, y, z, 각도 } / Caves(동굴): { x, z, 각도, { 꼭짓점들의 x, z } }. 가까운 것끼리는 불러올 때 다시 이음
--   Piers(부두): { x, z, 각도 }
--   Granites(맵 에디터로 놓은 화강암 덩어리): { x, z, 각도 }. 저절로 놓이는 것은 저장하지 않음
--   Facilities(야외시설): { 종류(FacilityShapes 의 Build 의 이름), x, z, 각도, 길이(담장만) }
--   Suitcases: { x, z, 각도 } / Forests: { 비행기까지 거리, 골짜기 숲인지(1/0) } / Trees: "x,z,숲 번호;..." (숲 밖이면 0, 침엽수는 뒤에 ",C" 가 더 붙음)

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))

local file = script.Parent:WaitForChild("MapLayouts"):FindFirstChild(GameConfig.Stage)
return if file then require(file) :: any else {}
