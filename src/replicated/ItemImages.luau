-- ReplicatedStorage -> ItemImages (ModuleScript)
-- 로컬 파일: src/replicated/ItemImages.luau
--
-- 보통은 비워 둠: 모델을 그린 PNG 가 저절로 쓰임 (tools/make_item_icons.py → IconSheets). 다른 그림을 쓰고 싶은 아이템만 여기에 적음
-- 아이템 그림으로 쓸 이미지의 번호. 0 이면 Blender 로 만든 모델을 그리고, 모델을 아직 가져오지 않았으면 이모지(ItemCatalog 등의 Icon)가 나옴
--   1. Studio 의 Asset Manager 에 이미지를 올림 (정사각형, 배경이 투명한 PNG 가 알맞음)
--   2. 이미지를 오른쪽 클릭 → Copy ID 로 번호를 복사
--   3. 아래에서 그 아이템의 0 을 번호로 바꿈. 예: Wood = 1234567890,
-- 한 번에 다 넣지 않아도 됨. 넣은 것만 이미지로 바뀜
--
-- 등급과 종류가 많은 옷·도구·침대는 하나만 적으면 모두 같은 그림을 씀. 따로 정하려면 줄을 더함
--   Coat = 외투 전부, Coat3 = 외투 3등급 전부, Coat32 = 외투 3등급의 두 번째 옷
--   Axe = 도끼 전부, Axe5 = 5등급 도끼
-- 화면에 그리는 것은 클라이언트의 ItemIcon

return {
	-- 재료
	Wood = 0, -- 나무토막
	Coal = 0, -- 석탄
	Branch = 0, -- 나뭇가지
	Stone = 0, -- 돌
	Granite = 0, -- 화강암
	CrystalShard = 0, -- 수정 조각
	WallLamp = 0, -- 벽 조명
	Hide = 0, -- 가죽
	YetiHide = 0, -- 예티 가죽
	PolarBearHide = 0, -- 백곰 가죽
	RainbowWolfHide = 0, -- 무지개 늑대 가죽
	RedNoseHide = 0, -- 루돌프 가죽
	Feather = 0, -- 깃털
	Sinew = 0, -- 힘줄
	DriedSinew = 0, -- 건조한 힘줄끈
	DriedHide = 0, -- 말린 가죽
	DriedMeat = 0, -- 말린 고기
	DriedFish = 0, -- 말린 생선
	DryingRack = 0, -- 건조대
	Cloth = 0, -- 천
	Scrap = 0, -- 고철
	Match = 0, -- 성냥
	Arrow = 0, -- 화살
	BrokenArrow = 0, -- 부러진 화살
	Bullet = 0, -- 탄약

	-- 음식
	Soda = 0, -- 탄산음료
	Snack = 0, -- 과자
	Cracker = 0, -- 크래커
	EnergyBar = 0, -- 에너지바
	Cheese = 0, -- 치즈
	CannedFood = 0, -- 통조림
	TunaCan = 0, -- 참치캔
	BeanCan = 0, -- 콩 통조림
	FruitCan = 0, -- 과일 통조림
	HamCan = 0, -- 햄 통조림
	Jerky = 0, -- 진공포장 육포
	Hardtack = 0, -- 건빵
	JamJar = 0, -- 딸기잼 병
	PeanutButter = 0, -- 땅콩버터 병
	RetortStew = 0, -- 레토르트 스튜
	FieldRation = 0, -- 전투식량
	HotBeans = 0, -- 데운 콩 통조림
	HotHam = 0, -- 데운 햄 통조림
	HotStew = 0, -- 데운 레토르트 스튜
	Meat = 0, -- 날고기
	CookedMeat = 0, -- 구운 고기
	Berry = 0, -- 베리

	-- 작물
	Corn = 0, -- 옥수수
	Potato = 0, -- 감자
	Carrot = 0, -- 당근
	RoastedCorn = 0, -- 구운 옥수수
	BakedPotato = 0, -- 구운 감자

	-- 물고기와 해산물
	Smelt = 0, -- 빙어
	Herring = 0, -- 청어
	Trout = 0, -- 송어
	Cod = 0, -- 대구
	Crucian = 0, -- 붕어
	Carp = 0, -- 잉어
	Eel = 0, -- 민물장어
	Octopus = 0, -- 문어
	Lobster = 0, -- 바닷가재
	Yellowtail = 0, -- 방어
	Tuna = 0, -- 다랑어
	Marlin = 0, -- 청새치
	ClamMeat = 0, -- 조갯살
	Seaweed = 0, -- 해초
	GrilledFish = 0, -- 생선구이
	GrilledBigFish = 0, -- 큰 생선구이
	GrilledEel = 0, -- 장어구이
	GrilledOctopus = 0, -- 문어구이
	GrilledClam = 0, -- 조개구이
	GrilledLobster = 0, -- 바닷가재구이
	TunaSteak = 0, -- 다랑어 스테이크
	MarlinSteak = 0, -- 청새치 스테이크

	-- 요리
	Salad = 0, -- 베리 당근 샐러드
	CornPorridge = 0, -- 옥수수죽
	VegetableSoup = 0, -- 채소 수프
	MeatStew = 0, -- 고기 스튜
	TroutSoup = 0, -- 송어 수프
	CodStew = 0, -- 대구탕
	CarpStew = 0, -- 잉어 조림
	EelStew = 0, -- 장어탕
	SeaweedSoup = 0, -- 해초국
	OctopusSalad = 0, -- 문어 해초무침
	LobsterStew = 0, -- 바닷가재 스튜
	EdibleMushroom = 0, -- 식용버섯
	MushroomStirFry = 0, -- 버섯볶음
	FryingPan = 0, -- 후라이팬
	SewingKit = 0, -- 바느질도구
	Pot = 0, -- 냄비
	HunterStew = 0, -- 사냥꾼 전골
	MushroomCream = 0, -- 버섯 크림수프
	CheesePotato = 0, -- 치즈 감자볶음
	BerrySteak = 0, -- 베리 소스 스테이크
	GinsengSoup = 0, -- 산삼 고기탕
	CornChowder = 0, -- 옥수수 차우더
	SeafoodHotpot = 0, -- 해물탕
	ShrimpStirFry = 0, -- 새우 볶음
	TunaStew = 0, -- 다랑어 조림
	YellowtailStirFry = 0, -- 방어 버섯볶음
	SpicyEel = 0, -- 장어 양념볶음
	MarlinFeast = 0, -- 청새치 만찬

	-- 고급요리의 조리법
	RecipeHunterStew = 0, -- 사냥꾼 전골
	RecipeMushroomCream = 0, -- 버섯 크림수프
	RecipeCheesePotato = 0, -- 치즈 감자볶음
	RecipeBerrySteak = 0, -- 베리 소스 스테이크
	RecipeGinsengSoup = 0, -- 산삼 고기탕
	RecipeCornChowder = 0, -- 옥수수 차우더
	RecipeSeafoodHotpot = 0, -- 해물탕
	RecipeShrimpStirFry = 0, -- 새우 볶음
	RecipeTunaStew = 0, -- 다랑어 조림
	RecipeYellowtailStirFry = 0, -- 방어 버섯볶음
	RecipeSpicyEel = 0, -- 장어 양념볶음
	RecipeMarlinFeast = 0, -- 청새치 만찬

	-- 미끼
	Bait = 0, -- 고기 미끼
	Shrimp = 0, -- 민물새우
	FancyBait = 0, -- 화려한 미끼

	-- 치료
	Bandage = 0, -- 붕대
	Splint = 0, -- 부목
	Disinfectant = 0, -- 소독약
	FirstAidKit = 0, -- 구급상자
	Tonic = 0, -- 피로회복제
	Moss = 0, -- 소독이끼
	Antibiotic = 0, -- 항생제
	Mushroom = 0, -- 항생버섯
	Yarrow = 0, -- 지혈초
	Vine = 0, -- 질긴 덩굴
	Resin = 0, -- 송진
	Ginseng = 0, -- 산삼
	Mugwort = 0, -- 쑥
	Fishwort = 0, -- 어성초
	Comfrey = 0, -- 접골초
	ScurvyGrass = 0, -- 괴혈초
	VitaminCapsule = 0, -- 비타민캡슐

	-- 창문과 가구
	Window = 0, -- 창문
	Table = 0, -- 테이블
	Chair = 0, -- 의자
	Bed = 0, -- 침대 (모든 등급)
	Cabinet = 0, -- 캐비닛
	Drawers = 0, -- 서랍장
	Chest = 0, -- 상자

	-- 손에 드는 도구 (모든 등급)
	Rifle = 0, -- 소총
	Pistol = 0, -- 권총
	Bow = 0, -- 활
	Axe = 0, -- 도끼
	Pickaxe = 0, -- 곡괭이
	Knife = 0, -- 서바이벌 나이프
	Hammer = 0, -- 망치
	Torch = 0, -- 횃불
	FishingRod = 0, -- 낚싯대

	-- 옷 (모든 등급). 장비 창의 빈칸에도 그림자 모양으로 나옴
	Hat = 0, -- 모자
	Face = 0, -- 얼굴
	Neck = 0, -- 목
	Coat = 0, -- 외투
	Jumper = 0, -- 점퍼
	Shirt = 0, -- 셔츠
	Gloves = 0, -- 장갑
	OuterPants = 0, -- 겉 바지
	Pants = 0, -- 바지
	Socks = 0, -- 양말
	Shoes = 0, -- 신발

	-- 허리에 차는 것
	WaistBag = 0, -- 작은 가방
	LeatherPack = 0, -- 가죽 가방
	Holster = 0, -- 권총 홀스터

	-- 장비 창의 다른 빈칸
	Gear = 0, -- 장비 1·2·3
	Back = 0, -- 등
	Waist = 0, -- 허리

	-- 제작 목록에만 나오는 것
	Sled = 0, -- 썰매
} :: { [string]: number }
