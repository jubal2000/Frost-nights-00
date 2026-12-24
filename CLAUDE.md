# Frost Nights

## 기획
눈 덮인 섬의 해변 근처, 등대가 보이는 곳에 추락해 두 동강 난 비행기. 생존자들이 함께 모닥불을 지키며 **최대한 많은 밤을 버티는** 협동 생존 게임.
- **독자적인 게임이다.** 겨울 생존 장르의 일반적인 요소(추위, 허기, 채집)만 쓰고, 특정 게임의 이름·캐릭터·지도·아트·음악·스토리는 가져오지 않는다.
- 낮: 설원에서 땔감·식량 수집 → 밤: 모닥불 열기에 의지. 하루가 지날 때마다 5도씩 추워짐. 체감온도(기온 + 집의 온기 - 방풍으로 못 막은 바람)가 옷의 방한 온도(방한 5 = 1도)보다 낮으면 체온이 줄고 높으면 오름. 체온 게이지의 체감(속성 `FeelsLike`)은 방한까지 더한 값이라 0도가 기준. 집·동굴 안에는 바람이 없음. 날씨(맑음·흐림·눈·강풍·눈보라·완전 눈보라·극한 눈보라)와 바람 방향이 계속 바뀜. 센 바람이 불어오는 쪽이 가려지지 않은 모닥불은 꺼지고, 성냥(1갑 8회)으로 다시 붙임.
- 협동 핵심
  - 모닥불은 공용. 연료가 많을수록 열기 범위가 넓어짐.
  - 비행기 동체는 부서져서 보온이 안 됨. 동굴은 체온 손실 절반, 섬의 집은 모두 부서진 집이고 불이 없어도 +5도, 해변의 주거용 컨테이너는 +7도.
  - 집의 난로는 처음에 모두 꺼져 있고, 땔감을 넣어야 탐.
  - 코드에서 모닥불의 이름은 `Boiler` (예: `GameConfig.Boiler`, 속성 `BoilerFuel`).
  - 가까이 모이면 체온을 나눠 덜 추움.
  - 피로도: 걷고 일할수록 쌓이고(속성 `Fatigue`), 침대에 눕거나 타고 있는 불 앞(침대의 절반 속도)이나 의자(4분의 1)에 앉으면 줄어듦. 80을 넘으면 가득 찰 때까지 이동 속도가 점점 느려짐(최대 -40%). 설정은 `GameConfig.Fatigue`
  - HP: 체온 30 이하 또는 허기 10 이하면 계속 감소, 둘 다 괜찮으면 천천히 회복.
  - 부상: 늑대·곰에게 맞으면 확률로 골절(느려짐, 부목)·출혈(HP 감소, 천·붕대)·감염(소독약·소독이끼(동굴에서만 남), 내버려 두면 심각한 상처로 바뀌어 HP 크게 감소). 가방 메뉴의 사용하기로 치료. 설정은 `GameConfig.Injuries`
  - 날고기(`Meat`)를 먹으면 확률로 기생충 감염(허기가 빨리 줄어듦). 항생제·항생버섯으로 치료. 설정은 `GameConfig.Parasite`. 타고 있는 모닥불·난로 옆에서 구우면(가방 메뉴) 안전한 구운 고기가 됨
  - HP 0 → 기절(속성 `Downed`, `DownUntil`). 60초(게임 속 한 시간) 안에 동료가 심폐소생술(E 꾹)을 하면 HP 20으로 깨어남. 늦으면 그 판에는 못 깨어남. 전원이 기절하면 판이 끝나고 새로 시작. 체온이 0이어도 바로 쓰러지지 않고 HP만 줄어듦. 설정은 `GameConfig.Knockout`
- 기록: 버틴 밤 수 (지금은 서버가 살아 있는 동안의 최고 기록만, 저장 안 함)

## 구조 (로컬 파일 → Studio 경로)
- `src/server/` → ServerScriptService 바로 아래
  - `GameConfig` (ModuleScript): 모든 설정값
  - `WorldBuilder` (ModuleScript): 설원·비행기·자원을 코드로 생성 (`Workspace.FrostWorld`). 나무 아래의 나뭇가지는 새 판에 나무마다 0~1개(`GameConfig.Branches`), 주워 간 것은 센 바람(`WeatherService.IsStrong`)이 지나간 뒤 다시 생김
  - `ShapeKit` (ModuleScript): 물건을 꾸미는 장식 파트(막대·타원·통나무). 부딪히지 않고 판정에도 걸리지 않음
  - `LandscapeBuilder` (ModuleScript): 바다로 둘러싸인 섬(가운데 `GameConfig.World.Center`, 해안부터 완만하게 올라가 가운데가 높고 그 안에 얼어붙은 호수가 있는 분지 `GameConfig.Landscape.Slope`, 해안선 `GameConfig.World.Coast`, 바닷가의 보이지 않는 벽 `SeaWall`)과 낮은 산·언덕·해변과 분지 사이의 높은 언덕(`Landscape.TallHills`, 사이의 골짜기에는 베리·버섯이 나는 숲 `World.Forests.Valley`)·강·호수·동굴을 Terrain 으로 생성. 비행기는 항상 (0, 0)이고 등대 옆 해변 근처. **임시로** 캐릭터는 분지에서 시작함(`GameConfig.World.TemporarySpawn`, nil 이면 비행기 옆). 등대는 바다 쪽이 바위 절벽인 언덕 위에 있음(`Coast.Sites` 의 `Height`). 해안에서 `World.TreelessShore` 안쪽까지는 나무가 없음. 마을과 동굴 바닥은 y = 0 이 아니라 그 자리의 땅 높이 (게임 시작 후 여러 프레임에 나눠서)
  - `HouseBuilder` (ModuleScript): 걸어서 들어가는 부서진 집(난로, 창문 구멍) 생성. 지붕 모양 5가지(`STYLES`: 뾰족한 지붕 3종·외쪽지붕·평지붕)를 돌아가며 사용. 집은 `GameConfig.Villages` 의 마을 단위로 모여 있고, 마을은 해안을 따라 6곳, 해변과 분지 사이의 중간지대에 6곳 흩어져 있음.
  - `SpringService` (ModuleScript): 분지 서쪽의 온천(물·김, 체온 회복). 머무는 동안 옷이 젖어(속성 `Damp`) 방한이 최대 절반까지 줄고, 1분 넘게 있으면 어지러워(`SpringDizzy`) 허기가 3배로 줄어듦. 떠나면 마름(불 곁에서 3배 빨리). 웅덩이 지형은 `LandscapeBuilder.SpringPools`, 설정은 `GameConfig.Springs`
  - `RiverBuilder` (ModuleScript): 강의 얼어붙은 폭포 두 곳, 댐과 부서진 수력 발전소(안은 +5도), 나무다리 세 곳. 강은 두 줄기(분지에서 갈라져 하나는 비행기 동쪽 190 스터드를 지남, `Landscape.Branch`)이고, 물길의 단차는 `Landscape.RiverSteps`, 다리는 `Landscape.Bridges`. 모양 도구는 `CoastBuilder.Kit`
  - `CoastBuilder` (ModuleScript): 해변의 부서진 시설 세 곳(고래공장·통조림 공장·계단으로 오르는 등대)과 공장 주위의 녹슨 주거용 컨테이너(3채씩). 등대 언덕에는 사무실(안은 +5도, 바깥 계단으로 옥상에 오름) 위에 선 등대만 있고, 등대지기 집과 컨테이너 3채는 따로 떨어진 자리(`Homes`). 분지 테두리의 높은 곳(`GameConfig.Tower`, `LandscapeBuilder.TowerFrame`)에는 전파 송신탑과 관제건물(1층 기계실, 바깥 계단으로 오르는 옥상 관제실, 안은 +5도). 해변 시설의 자리는 `GameConfig.Coast.Sites` 의 방향, 땅은 `LandscapeBuilder.CoastSites` 가 평평하게 고름
  - `PropService` (ModuleScript): 집에서 떼어 두 손으로 옮기는 창문·테이블·의자·침대·수납 가구. 집에 붙은 창문은 망치를 들고 G 를 꾹 눌러 두 번 두드려야 떼어지고, 가구와 이미 뗀 창문은 망치 없이 G 로 바로 듦. 드는 동안 플레이어 속성 `Carrying`. G 를 다시 누르거나 다른 장비를 들면 바닥에 내려놓고, 공용상자를 열면 넣음(가방에는 못 넣음, 아이템의 `IsProp`). 창문 달린 벽은 가까운 공용상자의 창문을 하나 씀. 새 판이면 제자리로. 설정은 `GameConfig.Props`
  - `SledService` (ModuleScript): 제작으로 만드는 썰매(4칸, 아이템과 떼어 온 가구를 실음). V 로 열고 Q 로 끌고 놓음, 실린 것이 썰매 위에 보임. `Workspace.Sleds` 안의 모델, 속성 `Puller`, 플레이어 속성 `Pulling`. 따라오는 모습은 클라이언트 `SledView` 가 그림. 설정은 `GameConfig.Sled`
  - `FatigueService` (ModuleScript): 피로도 쌓기와 휴식(속성 `Resting`). 침대는 `AddBed`, 의자는 `AddChair`, 불은 `SitByFire`
  - `GearBuilder` (ModuleScript): 손에 드는 장비 모양(Tool). 손에 든 칸은 플레이어 속성 `HeldSlot`
  - `SkillService` (ModuleScript): 스킬 레벨·사용 횟수. 나갈 때까지 유지, 저장은 아직 없음
  - `AnimalService` (ModuleScript): 동물 6종의 행동(꿩·토끼·사슴·순록은 도망, 늑대는 무리를 불러 위협 후 공격, 곰은 위협 후 돌진, 늑대·곰은 배고프면 초식동물을 사냥), 발자국, 피해. 잡으면 상자처럼 루팅
  - `WeatherService` (ModuleScript): 날씨와 바람, 불이 바람에 가려졌는지 판정 (사람이 막아 설 수도 있음)
  - `CampBuilder` (ModuleScript): 스킬로 만드는 임시 모닥불
  - `BuildService` (ModuleScript): 건축기술. 플레이어가 재료로 짓는 집의 짓기·철거·모양, 망치를 손에 들어야 지을 수 있고 부품마다 1씩 닳음. 지붕은 이웃 지붕에 맞춰 경사가 자동으로 바뀌고(`BuildCatalog.GetBoxes`), 벽난로는 굴뚝을 층마다 지붕 밖까지 이어야 탐(`GetVent`). 짓는 동안에는 움직일 수 없음(`IsBuilding`). 공용상자(`SharedChest` 태그)에는 건축 재료와 떼어 온 창문·가구만 들어가고, `BuildCatalog.ChestReach` 안이면 가방 다음으로 상자의 재료를 씀. 방의 온도(사방이 막힌 방 +5도, 모두 돌벽이면 +10도), 벽난로. 부품은 `Workspace.Buildings` 안의 모델. 설정은 `GameConfig.Building`
  - `CraftService` (ModuleScript): 제작·재봉·수선 판정. 시간이 걸리고(`GameConfig.Crafting`) 실패하면 도중에 끝남. 재료는 끝날 때 씀. 플레이어 속성 `CraftName`·`CraftStartedAt`·`CraftSeconds`
  - `ContainerBuilder` (ModuleScript): 집의 수납 가구(캐비닛·서랍장·상자)와 비행기 옆 여행가방 모양. 내용물은 `Inventory` 모듈로 저장, 꺼내기·넣기는 `MainGameServer` 가 처리
  - `MainGameServer` (Script): 낮밤, 체온·허기, 모닥불, 기절·심폐소생술, 판 시작/종료
- `src/replicated/` → ReplicatedStorage 바로 아래
  - `GameEvent` (RemoteEvent): 서버 → 클라이언트. `("Notify", {Message, Color})`, `("RunOver", {Nights, Best, IsRecord})`, `("OpenContainer", {Container})`, `("Track", {Position, Name, Seconds})`, `("Effect", {Kind, ...})`, `("Hurt", {Damage})`, `("Dealt", {Damage, Position, IsKill})`, `("Face", {Position})`, `("CraftEnd", {IsSuccess})`
  - `PlayerAction` (RemoteEvent): 클라이언트 → 서버 요청. `("Eat")`, `("TakeItem", 가구, 칸 번호)`, `("TakeAll", 가구)`, `("PutItem", 가구, 가방 칸 번호)`, `("Equip", 가방 칸 번호)`, `("EatSlot"/"UseSlot"/"Cook"/"Salvage"/"Drop", 가방 칸 번호, 아이템 Id)`(가방 오른쪽 클릭 메뉴), `("Unequip", 장착 칸 Id)`, `("Hold", "Gear1"~"Gear3")`, `("PutDown")`(든 창문·가구 내려놓기), `("ReleaseSled")`, `("Aim", 조준 중인지)`, `("Shoot", 겨눈 위치)`, `("Fire", 불, "Rest"/"Cook"/"Wood"/"Torch"/"PutOut"/"Light")`, `("StopRest")`, `("UseSkill", 스킬 Id)`, `("Craft", 제작법 Id)`, `("Repair", "Bag"/"Equip", 칸)`, `("Build", 부품 Id, 칸 X, 칸 Z, 층, 방향)`, `("CancelBuild")`, `("Demolish", 부품 모델)`, `("NextWeather")`(테스트용, Studio 에서만). 판단은 서버
  - `ItemCatalog` (ModuleScript): 모든 아이템 목록(이름·그림·한 칸에 겹치는 개수·먹으면 채워지는 허기). 식량은 음식 6종(탄산음료·과자·크래커·에너지바·치즈·통조림)
  - `ClothingCatalog` (ModuleScript): 옷 165종 생성(11종류 x 5등급 x 3종, 방한·방풍·방어력·내구도). 등·허리 칸은 아직 아이템이 없음. 시작할 때 모든 옷 칸에 1등급 옷을 입음(`GameConfig.Clothing.StartTier`). 방어력은 동물에게 받는 피해를 줄임
  - `GearCatalog` (ModuleScript): 손에 드는 장비 8종(소총·상급 소총·권총·활·도끼·나이프·망치·횃불). 쓸 때마다 닳고 내구도가 0이 되면 부서져 없어짐(수선 불가). 공격은 동물에게만 통함. 도끼는 들고 나무 앞에서 클릭하면 베어 땔감과 나뭇가지(`Branch`, 부목·화살·활 재료)를 얻음(`WorldBuilder.ChopTree`, 설정 `GameConfig.Chopping`). 횃불은 들고 있으면 밝고 따뜻하며 타서 줄어듦
  - `AnimalShapes` (ModuleScript): 동물의 복셀 모양(칸 단위 좌표). 서버는 보이지 않는 Root 만 움직이고 클라이언트 `AnimalView` 가 그림
  - `SwingMotions` (ModuleScript): 근접 도구별 휘두르기 자세와 맞는 순간(Strike). 클라이언트 `SwingMotion` 이 그리고, 서버는 Strike 에 맞춰 판정
  - `SkillCatalog` (ModuleScript): 스킬 10종과 레벨별 효과 식. 1~10레벨, 다음 레벨까지 `레벨 x 10`번 사용
  - `BuildCatalog` (ModuleScript): 건축 부품 13종의 재료·시간과 놓는 규칙(12 스터드 칸, 2층까지). 서버 판정과 클라이언트 미리보기가 함께 사용
  - `RecipeCatalog` (ModuleScript): 제작법(도구 6종, 썰매, 붕대, 부목 + 옷 종류마다 5등급)
  - `Inventory` (ModuleScript): 칸으로 나뉜 보관 공간. 가방(플레이어)과 가구가 같은 속성 `Capacity`, `Slot1`~`SlotN`("Wood:5", 옷은 "Coat32:1:180" 형식)을 사용
  - `WindowLayout` (ModuleScript): 장비 창과 가방 창을 나란히 놓는 계산. 열린 창은 클라이언트 속성 `OpenWindow` 로 맞춤
  - `EquipmentSlots` (ModuleScript): 장착 칸 18개 목록. 서버·클라이언트 공용
- `src/client/` → StarterPlayer.StarterPlayerScripts 바로 아래
  - `SurvivalHUD`(상태 표시·디버프 아이콘·서리·알림·먹기 F 키), `SnowFX`(눈), `StormFX`(플레이어마다 따로 그리는 안개: 평소에는 Atmosphere 를 속성 `Fog` 짙기에 맞춤, 극한 눈보라의 짙은 안개와 눈보라 때의 바람 소리, 줄어드는 카메라 거리, 속성 `Sight`·`WindSound`·`MaxZoom`), `CureMenu`(ModuleScript, 디버프 아이콘을 오른쪽 클릭하면 뜨는 치료 아이템 목록), `EquipmentUI`(장비 창 C, 가방도 함께 열림), `InventoryUI`(가방 B, 수납 가구 창), `GearBar`(중앙 아래 장비 1·2·3 칸과 남은 탄약), `SkillUI`(스킬·제작·재봉 창 K, 오른쪽 아래의 스킬·건설·제작 버튼), `BuildUI`(건축 모드 X: 재료 고르기 → 부품 목록, 미리보기, 속성 `BuildMode`), `Hunting`(총·활 겨누기, 왼쪽 버튼을 길게 눌러 조준, 추적 표시), `TreeView`(가까운 나무에만 둥근 줄기·가지·눈을 붙임), `AnimalView`(동물 그리기, 걷는 동작, 맞았을 때 번쩍임), `FireMenu`(모닥불·난로를 클릭하거나 E 로 여는 메뉴: 요리·땔감·횃불 빼기·끄기·불 붙이기. 불은 `FireSource` 태그), `FireTarget`(ModuleScript, 마우스가 가리키는 불 찾기), `FaceTarget`(상호작용할 때 대상 쪽으로 몸 돌리기), `SwingMotion`(근접 도구 휘두르기 동작), `ToolEffects`(도구 효과, 명중 표시와 피해 숫자, 다쳤을 때 붉은 화면), `SledView`(끌려오는 썰매 그리기, Q 로 놓기), `PromptBar`(상호작용 안내를 장비 칸 위에 가로로 표시. 새 `ProximityPrompt` 는 서버에서 `Style = Custom` 으로 만들어야 여기에 나옴), `PromptFacing`(캐릭터 정면에 있는 사물 가운데 가장 가깝고 정면인 하나만 안내가 나오게 함. 내 화면의 `MaxActivationDistance` 를 바꿈), `PromptDot`(안내가 나오는 사물 가운데의 노란 점), `CraftBar`(제작 진행 게이지), `PryPrompts`(집에 붙은 창문의 떼기 안내를 망치를 들었을 때만 표시), `CarryPose`(창문·가구를 들 때 두 팔 뻗기, 불 앞이나 의자에 앉을 때 다리 모양), `RestControl`(쉬는 중에 움직이면 일어나기. `PlayerModule` 은 이 Studio 에 없으므로 어디서도 쓰지 않음), `NoClimb`(매달리기 끄기), `ItemTooltip`(ModuleScript, 마우스를 올린 아이템 정보 패널)
- 지속 상태는 이벤트 대신 Attribute 로 공개 (목록은 `MainGameServer` 맨 위 주석)
- 스트리밍: Studio 의 Workspace 속성에서 직접 켬(`StreamingEnabled` 켬, `StreamingTargetRadius` 800, `StreamOutBehavior` Opportunistic). 클라이언트에서는 멀리 있는 파트가 없을 수 있으므로 항상 nil 을 확인하고, 다시 나타나는 것은 `ChildAdded`/`DescendantAdded` 로 처리. 여러 파트로 된 모델은 서버에서 `ModelStreamingMode = Atomic`. 먼 곳이 나타나고 사라지는 모습은 안개(`GameConfig.Weather.Kinds` 의 `Fog`)로 숨김
- Rojo 포트는 **34873** (다른 프로젝트 steal-together 의 34872 와 겹치지 않게)

## 코딩 규칙
- 최신 Luau 문법(`task.wait`, `task.spawn`, `task.delay`)을 사용한다.
- 보상·상태·구매 검증은 반드시 서버에서 처리한다. 클라이언트는 표시만 한다.
- 초보자도 이해할 수 있게 한국어 주석을 단다.
- 설정값은 `GameConfig`에 모은다.
- 요청한 기능만 작성하고, 정상 동작하는 기존 기능은 깨뜨리지 않는다.
- Studio 사용법은 맥의 새 Studio UI 기준으로 안내한다.
