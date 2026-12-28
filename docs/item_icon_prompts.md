# 아이템 아이콘 프롬프트

아이템 그림 94개를 이미지 생성 도구로 그리기 위한 프롬프트. 게임의 옷·도구 모델처럼 둥글고 단순한 3D 모양에 맞췄다.
프롬프트는 도구가 더 잘 알아듣는 영어로 적었고, 칸의 순서와 이름은 표에 한국어로 있다.

## 쓰는 법

1. **시트 1부터** 코드 블록을 통째로 복사해 붙여 넣는다. 한 장에 9개(마지막은 4개)가 나온다. 비율은 1:1, 크기는 고를 수 있는 가장 큰 것으로.
2. 마음에 드는 첫 장이 나오면 다음 시트부터 그 그림을 함께 첨부하고 맨 앞에 이렇게 적는다. 그림체가 덜 흔들린다.
   `Match the art style, lighting and proportions of the attached image exactly.`
3. 칸대로 잘라 표의 이름으로 저장한다(예: `Wood.png`). 정사각형, 배경이 투명한 PNG.
4. Studio 의 Asset Manager 에 올리고 Copy ID 로 번호를 복사해 `src/replicated/ItemImages.luau` 의 같은 이름에 적는다.

하나만 다시 그리려면 [공통 스타일](#공통-스타일-하나씩-그릴-때) 뒤에 표의 영어 설명을 붙인다.

## 고를 때 볼 것

- 가방 칸에서는 약 30~40픽셀로 작게 나온다. **작게 줄여 보고** 무엇인지 알 수 있는 것을 고른다.
- 칸의 바탕이 어두운 남색이라, 어두운 부분이 묻히지 않는지 본다.
- 옷과 도구 그림은 장비 창의 빈칸에 **검은 그림자 모양**으로도 나온다. 윤곽만으로 구별되어야 한다.
- 배경이 투명하게 나오지 않으면 `Background:` 줄을 `Background: one flat solid magenta color (#FF00FF).` 로 바꿔 그린 뒤 배경을 지운다.
- 옷·도구·침대는 한 장을 모든 등급이 함께 쓴다. 등급별로 나누려면 `Coat3`, `Axe5` 처럼 줄을 더하면 된다.

## 공통 스타일 (하나씩 그릴 때)

```text
Create one game item icon, square 1:1.
Style: stylized 3D game icon for a cozy winter survival game. Chunky, simplified toy-like shapes with rounded bevels, smooth matte materials, flat clean colors, very little surface texture. Soft studio light from the upper left, gentle shading, and a thin pale icy-blue rim light so dark parts stay readable on a dark navy background.
Composition: a single object seen from a slightly raised three-quarter front view, centered, filling about 85% of its square, with a bold silhouette that is still recognizable at 32 pixels.
Background: fully transparent (PNG with alpha).
Do not include: text, letters, numbers, logos, brand marks, people, hands, frames, borders, ground, cast shadows, snow, scenery or extra objects.
Object: (표의 영어 설명을 여기에)
```

## 시트 1. 재료

```text
Create one square 1:1 image: a sheet of 9 separate game item icons in an exact 3x3 grid of equal square cells. One object per cell, centered, with clear empty space between cells. No grid lines. No object crosses into another cell. All 9 share the same style, lighting and scale of detail.
Style: stylized 3D game icon for a cozy winter survival game. Chunky, simplified toy-like shapes with rounded bevels, smooth matte materials, flat clean colors, very little surface texture. Soft studio light from the upper left, gentle shading, and a thin pale icy-blue rim light so dark parts stay readable on a dark navy background.
Composition: each cell shows a single object seen from a slightly raised three-quarter front view, centered, filling about 85% of its cell, with a bold silhouette that is still recognizable at 32 pixels.
Background: fully transparent (PNG with alpha).
Do not include: text, letters, numbers, logos, brand marks, people, hands, frames, borders, ground, cast shadows, snow, scenery or extra objects.
Cells, left to right, top to bottom:
1. (top row, left) two chunky split firewood logs and one round log stacked in a small pile, warm brown bark, pale cream cut ends with simple rings
2. (top row, center) one bare dry forked twig, gray-brown, placed diagonally, with three short thick side branches, no leaves
3. (top row, right) one large rounded gray fieldstone with a few broad facets and a smaller stone leaning on it, cool gray
4. (middle row, left) one tanned animal hide laid flat, simple stretched pelt outline with four short leg flaps, warm tan center and darker brown edge
5. (middle row, center) one large pheasant feather placed diagonally, chestnut brown with three dark bands and a cream quill
6. (middle row, right) a neatly folded stack of cream linen fabric with one corner hanging loose
7. (bottom row, left) a small heap of scrap metal: one bent steel plate, one thick gear and one bolt, blue-gray steel with small rust-orange patches
8. (bottom row, center) a half-open small cardboard matchbox, plain muted red, with four thick red-tipped wooden matches sticking out
9. (bottom row, right) one hunting arrow placed diagonally, thick wooden shaft, gray steel arrowhead at the upper right, two cream feather vanes at the lower left
```

| 칸 | 이름 | 아이템 | 설명 |
|---|---|---|---|
| 1 | `Wood` | 나무토막 | two chunky split firewood logs and one round log stacked in a small pile, warm brown bark, pale cream cut ends with simple rings |
| 2 | `Branch` | 나뭇가지 | one bare dry forked twig, gray-brown, placed diagonally, with three short thick side branches, no leaves |
| 3 | `Stone` | 돌 | one large rounded gray fieldstone with a few broad facets and a smaller stone leaning on it, cool gray |
| 추가 | `Granite` | 화강암 | one chunky angular block of freshly quarried pinkish-gray granite with dark speckles and flat broken facets, clearly blockier than the round fieldstone |
| 4 | `Hide` | 가죽 | one tanned animal hide laid flat, simple stretched pelt outline with four short leg flaps, warm tan center and darker brown edge |
| 5 | `Feather` | 깃털 | one large pheasant feather placed diagonally, chestnut brown with three dark bands and a cream quill |
| 6 | `Cloth` | 천 | a neatly folded stack of cream linen fabric with one corner hanging loose |
| 7 | `Scrap` | 고철 | a small heap of scrap metal: one bent steel plate, one thick gear and one bolt, blue-gray steel with small rust-orange patches |
| 8 | `Match` | 성냥 | a half-open small cardboard matchbox, plain muted red, with four thick red-tipped wooden matches sticking out |
| 9 | `Arrow` | 화살 | one hunting arrow placed diagonally, thick wooden shaft, gray steel arrowhead at the upper right, two cream feather vanes at the lower left |
| 추가 | `BrokenArrow` | 부러진 화살 | one hunting arrow snapped in two at the middle, the halves lying at an angle, thick wooden shaft with pale splintered break, blunt gray steel arrowhead on one half, two cream feather vanes on the other |
| 추가 | `SewingKit` | 바느질도구 | one wooden spool wound with red thread, a thick blunt-tipped steel sewing needle resting against it with the thread through its eye |
| 추가 | `Mugwort` | 쑥 | one small bunch of mugwort, pale silvery-green lobed leaves on three upright stems, tiny cream buds at the tips |
| 추가 | `Fishwort` | 어성초 | one low fishwort plant, dark green heart-shaped leaves, two small white four-petal flowers with yellow cone centers |
| 추가 | `Comfrey` | 접골초 | one comfrey plant, long broad green leaves at the base, two arching stems with drooping purple bell flowers |

## 시트 2. 음식

```text
Create one square 1:1 image: a sheet of 9 separate game item icons in an exact 3x3 grid of equal square cells. One object per cell, centered, with clear empty space between cells. No grid lines. No object crosses into another cell. All 9 share the same style, lighting and scale of detail.
Style: stylized 3D game icon for a cozy winter survival game. Chunky, simplified toy-like shapes with rounded bevels, smooth matte materials, flat clean colors, very little surface texture. Soft studio light from the upper left, gentle shading, and a thin pale icy-blue rim light so dark parts stay readable on a dark navy background.
Composition: each cell shows a single object seen from a slightly raised three-quarter front view, centered, filling about 85% of its cell, with a bold silhouette that is still recognizable at 32 pixels.
Background: fully transparent (PNG with alpha).
Do not include: text, letters, numbers, logos, brand marks, people, hands, frames, borders, ground, cast shadows, snow, scenery or extra objects.
Cells, left to right, top to bottom:
1. (top row, left) one soda can, plain teal with a single white wave stripe, silver top
2. (top row, center) one puffed snack bag, plain orange with a yellow band, crimped top edge, torn open with two round cookies showing
3. (top row, right) three square golden crackers fanned out, simple dimple holes, slightly browned edges
4. (middle row, left) one chunky oat and nut bar with its plain green wrapper peeled halfway down
5. (middle row, center) one thick wedge of yellow cheese with a few large round holes
6. (middle row, right) one short wide tin can, plain red paper band, ridged silver metal, lid half peeled back showing brown beans
7. (bottom row, left) one thick raw red steak with a cream fat edge and a round white bone in the middle
8. (bottom row, center) one roasted piece of meat on a thick bone, glossy golden-brown with two dark grill marks
9. (bottom row, right) a cluster of five plump dark-blue winter berries with two small green leaves
```

| 칸 | 이름 | 아이템 | 설명 |
|---|---|---|---|
| 1 | `Soda` | 탄산음료 | one soda can, plain teal with a single white wave stripe, silver top |
| 2 | `Snack` | 과자 | one puffed snack bag, plain orange with a yellow band, crimped top edge, torn open with two round cookies showing |
| 3 | `Cracker` | 크래커 | three square golden crackers fanned out, simple dimple holes, slightly browned edges |
| 4 | `EnergyBar` | 에너지바 | one chunky oat and nut bar with its plain green wrapper peeled halfway down |
| 5 | `Cheese` | 치즈 | one thick wedge of yellow cheese with a few large round holes |
| 6 | `CannedFood` | 통조림 | one short wide tin can, plain red paper band, ridged silver metal, lid half peeled back showing brown beans |
| 7 | `Meat` | 날고기 | one thick raw red steak with a cream fat edge and a round white bone in the middle |
| 8 | `CookedMeat` | 구운 고기 | one roasted piece of meat on a thick bone, glossy golden-brown with two dark grill marks |
| 9 | `Berry` | 베리 | a cluster of five plump dark-blue winter berries with two small green leaves |
| 추가 | `TunaCan` | 참치캔 | one flat round tin can with a pull ring, plain blue band with a simple white fish shape |
| 추가 | `BeanCan`, `HotBeans` | 콩 통조림 | one tin can, plain green band with a cream stripe and three brown beans |
| 추가 | `FruitCan` | 과일 통조림 | one tin can, plain yellow band with one round orange peach and a green leaf |
| 추가 | `HamCan`, `HotHam` | 햄 통조림 | one rounded rectangular tin with an opening key on top, navy band with a pink ham slice |
| 추가 | `Jerky` | 진공포장 육포 | one flat clear vacuum pouch with three dark red-brown jerky strips and a red header |
| 추가 | `Hardtack` | 건빵 | one tan paper pack with an olive band, opened at one end showing square biscuits |
| 추가 | `JamJar` | 딸기잼 병 | one small jar of dark red jam, white label with one strawberry, red lid |
| 추가 | `PeanutButter` | 땅콩버터 병 | one round jar of light brown peanut butter, yellow label with one peanut, blue lid |
| 추가 | `RetortStew`, `HotStew` | 레토르트 스튜 | one orange stand-up foil pouch with a silver sealed top and a simple bowl of stew on the front |
| 추가 | `FieldRation` | 전투식량 | one olive-green ration box tied with two tan straps and a small blank cream label |

## 시트 3. 작물과 미끼

```text
Create one square 1:1 image: a sheet of 9 separate game item icons in an exact 3x3 grid of equal square cells. One object per cell, centered, with clear empty space between cells. No grid lines. No object crosses into another cell. All 9 share the same style, lighting and scale of detail.
Style: stylized 3D game icon for a cozy winter survival game. Chunky, simplified toy-like shapes with rounded bevels, smooth matte materials, flat clean colors, very little surface texture. Soft studio light from the upper left, gentle shading, and a thin pale icy-blue rim light so dark parts stay readable on a dark navy background.
Composition: each cell shows a single object seen from a slightly raised three-quarter front view, centered, filling about 85% of its cell, with a bold silhouette that is still recognizable at 32 pixels.
Background: fully transparent (PNG with alpha).
Do not include: text, letters, numbers, logos, brand marks, people, hands, frames, borders, ground, cast shadows, snow, scenery or extra objects.
Cells, left to right, top to bottom:
1. (top row, left) one fresh ear of corn placed diagonally, bright yellow kernels, green husk peeled back at the bottom
2. (top row, center) two raw potatoes, light brown skin with a few shallow eyes
3. (top row, right) one thick orange carrot placed diagonally with a short tuft of green leaves
4. (middle row, left) one husked ear of corn on a wooden stick, deep golden kernels with clear dark charred patches, no green husk
5. (middle row, center) one baked potato split open on top, browned skin, fluffy pale-yellow inside, one small wisp of steam
6. (middle row, right) one plump pink earthworm curled in an S shape on a simple steel fishing hook
7. (bottom row, left) one small raw freshwater shrimp, curled, translucent gray-green body with long antennae
8. (bottom row, center) one luxurious fishing lure, shiny gold fish-shaped body with magenta and turquoise feathers, a steel hook and two small sparkles
9. (bottom row, right) a bunch of three broad wavy dark-green kelp blades tied at the base
```

| 칸 | 이름 | 아이템 | 설명 |
|---|---|---|---|
| 1 | `Corn` | 옥수수 | one fresh ear of corn placed diagonally, bright yellow kernels, green husk peeled back at the bottom |
| 2 | `Potato` | 감자 | two raw potatoes, light brown skin with a few shallow eyes |
| 3 | `Carrot` | 당근 | one thick orange carrot placed diagonally with a short tuft of green leaves |
| 4 | `RoastedCorn` | 구운 옥수수 | one husked ear of corn on a wooden stick, deep golden kernels with clear dark charred patches, no green husk |
| 5 | `BakedPotato` | 구운 감자 | one baked potato split open on top, browned skin, fluffy pale-yellow inside, one small wisp of steam |
| 6 | `Bait` | 고기 미끼 | one wavy strip of dark reddish-brown beef jerky with thin pale fat streaks and rounded ends |
| 7 | `Shrimp` | 민물새우 | one small raw freshwater shrimp, curled, translucent gray-green body with long antennae |
| 8 | `FancyBait` | 화려한 미끼 | one luxurious fishing lure, shiny gold fish-shaped body with magenta and turquoise feathers, a steel hook and two small sparkles |
| 9 | `Seaweed` | 해초 | a bunch of three broad wavy dark-green kelp blades tied at the base |

## 시트 4. 물고기 (모두 왼쪽을 보는 옆모습)

```text
Create one square 1:1 image: a sheet of 9 separate game item icons in an exact 3x3 grid of equal square cells. One object per cell, centered, with clear empty space between cells. No grid lines. No object crosses into another cell. All 9 share the same style, lighting and scale of detail.
Style: stylized 3D game icon for a cozy winter survival game. Chunky, simplified toy-like shapes with rounded bevels, smooth matte materials, flat clean colors, very little surface texture. Soft studio light from the upper left, gentle shading, and a thin pale icy-blue rim light so dark parts stay readable on a dark navy background.
Composition: each cell shows a single object seen from a slightly raised three-quarter front view, centered, filling about 85% of its cell, with a bold silhouette that is still recognizable at 32 pixels.
Background: fully transparent (PNG with alpha).
Do not include: text, letters, numbers, logos, brand marks, people, hands, frames, borders, ground, cast shadows, snow, scenery or extra objects.
Cells, left to right, top to bottom:
1. (top row, left) one tiny very slender smelt, side view facing left, pale translucent silver with a light olive back
2. (top row, center) one herring, side view facing left, slim body, steel-blue back, bright silver belly, forked tail
3. (top row, right) one trout, side view facing left, olive back with dark spots and a wide pink stripe along the side
4. (middle row, left) one cod, side view facing left, large head and wide mouth, chin whisker, three back fins, mottled yellow-brown with a pale belly
5. (middle row, center) one crucian carp, side view facing left, short deep rounded body, bronze-gold scales, no whiskers
6. (middle row, right) one large carp, side view facing left, long heavy body, big dark-gold scales, two whiskers at the mouth, reddish tail
7. (bottom row, left) one yellowtail amberjack, side view facing left, torpedo body, blue-green back, silver belly, a bright yellow side stripe and yellow tail
8. (bottom row, center) one massive bluefin tuna, side view facing left, very thick round body, dark navy back, silver belly, small yellow finlets, crescent tail
9. (bottom row, right) one blue marlin, side view facing left, long spear-like bill, tall sail-shaped back fin, cobalt-blue back, silver belly
```

| 칸 | 이름 | 아이템 | 설명 |
|---|---|---|---|
| 1 | `Smelt` | 빙어 | one tiny very slender smelt, side view facing left, pale translucent silver with a light olive back |
| 2 | `Herring` | 청어 | one herring, side view facing left, slim body, steel-blue back, bright silver belly, forked tail |
| 3 | `Trout` | 송어 | one trout, side view facing left, olive back with dark spots and a wide pink stripe along the side |
| 4 | `Cod` | 대구 | one cod, side view facing left, large head and wide mouth, chin whisker, three back fins, mottled yellow-brown with a pale belly |
| 5 | `Crucian` | 붕어 | one crucian carp, side view facing left, short deep rounded body, bronze-gold scales, no whiskers |
| 6 | `Carp` | 잉어 | one large carp, side view facing left, long heavy body, big dark-gold scales, two whiskers at the mouth, reddish tail |
| 7 | `Yellowtail` | 방어 | one yellowtail amberjack, side view facing left, torpedo body, blue-green back, silver belly, a bright yellow side stripe and yellow tail |
| 8 | `Tuna` | 다랑어 | one massive bluefin tuna, side view facing left, very thick round body, dark navy back, silver belly, small yellow finlets, crescent tail |
| 9 | `Marlin` | 청새치 | one blue marlin, side view facing left, long spear-like bill, tall sail-shaped back fin, cobalt-blue back, silver belly |

## 시트 5. 해산물과 구이

```text
Create one square 1:1 image: a sheet of 9 separate game item icons in an exact 3x3 grid of equal square cells. One object per cell, centered, with clear empty space between cells. No grid lines. No object crosses into another cell. All 9 share the same style, lighting and scale of detail.
Style: stylized 3D game icon for a cozy winter survival game. Chunky, simplified toy-like shapes with rounded bevels, smooth matte materials, flat clean colors, very little surface texture. Soft studio light from the upper left, gentle shading, and a thin pale icy-blue rim light so dark parts stay readable on a dark navy background.
Composition: each cell shows a single object seen from a slightly raised three-quarter front view, centered, filling about 85% of its cell, with a bold silhouette that is still recognizable at 32 pixels.
Background: fully transparent (PNG with alpha).
Do not include: text, letters, numbers, logos, brand marks, people, hands, frames, borders, ground, cast shadows, snow, scenery or extra objects.
Cells, left to right, top to bottom:
1. (top row, left) one freshwater eel bent in a smooth S curve, dark olive back, pale yellow belly, small fins, a clear fish face
2. (top row, center) one octopus with a big round head and thick curled arms, reddish-orange with pale suckers
3. (top row, right) one raw lobster seen from above, dark blue-brown shell, two big claws, fanned tail
4. (middle row, left) two grilled eel fillets side by side on two wooden skewers, glossy dark-brown glaze with grill marks
5. (middle row, center) three thick grilled octopus arm pieces on one wooden skewer, charred purple-red with visible suckers
6. (middle row, right) one cooked lobster tail split open, bright red-orange shell, white meat with golden browning
7. (bottom row, left) one small whole fish grilled on a wooden stick, golden-brown crispy skin with dark grill marks
8. (bottom row, center) one thick grilled fish fillet slab on a plain wooden board, golden-brown crust, flaky white side
9. (bottom row, right) one thick round tuna steak, seared brown edge, deep pink-red center, two grill marks
```

| 칸 | 이름 | 아이템 | 설명 |
|---|---|---|---|
| 1 | `Eel` | 민물장어 | one freshwater eel bent in a smooth S curve, dark olive back, pale yellow belly, small fins, a clear fish face |
| 2 | `Octopus` | 문어 | one octopus with a big round head and thick curled arms, reddish-orange with pale suckers |
| 3 | `Lobster` | 바닷가재 | one raw lobster seen from above, dark blue-brown shell, two big claws, fanned tail |
| 4 | `GrilledEel` | 장어구이 | two grilled eel fillets side by side on two wooden skewers, glossy dark-brown glaze with grill marks |
| 5 | `GrilledOctopus` | 문어구이 | three thick grilled octopus arm pieces on one wooden skewer, charred purple-red with visible suckers |
| 6 | `GrilledLobster` | 바닷가재구이 | one cooked lobster tail split open, bright red-orange shell, white meat with golden browning |
| 7 | `GrilledFish` | 생선구이 | one small whole fish grilled on a wooden stick, golden-brown crispy skin with dark grill marks |
| 8 | `GrilledBigFish` | 큰 생선구이 | one thick grilled fish fillet slab on a plain wooden board, golden-brown crust, flaky white side |
| 9 | `TunaSteak` | 다랑어 스테이크 | one thick round tuna steak, seared brown edge, deep pink-red center, two grill marks |

## 시트 6. 요리 1

```text
Create one square 1:1 image: a sheet of 9 separate game item icons in an exact 3x3 grid of equal square cells. One object per cell, centered, with clear empty space between cells. No grid lines. No object crosses into another cell. All 9 share the same style, lighting and scale of detail.
Style: stylized 3D game icon for a cozy winter survival game. Chunky, simplified toy-like shapes with rounded bevels, smooth matte materials, flat clean colors, very little surface texture. Soft studio light from the upper left, gentle shading, and a thin pale icy-blue rim light so dark parts stay readable on a dark navy background.
Composition: each cell shows a single object seen from a slightly raised three-quarter front view, centered, filling about 85% of its cell, with a bold silhouette that is still recognizable at 32 pixels.
Background: fully transparent (PNG with alpha).
Do not include: text, letters, numbers, logos, brand marks, people, hands, frames, borders, ground, cast shadows, snow, scenery or extra objects.
Cells, left to right, top to bottom:
1. (top row, left) one very large pale marlin steak with a bone in the center, golden-brown crosshatched grill marks, a small green herb on top
2. (top row, center) a wooden bowl of orange carrot slices, blue berries and a few green leaves, no steam
3. (top row, right) a wooden bowl of thick smooth pale-yellow porridge topped with a few corn kernels, a wooden spoon in it
4. (middle row, left) a light-gray enamel bowl of clear golden broth with large carrot slices, potato cubes and corn kernels
5. (middle row, center) a black cast-iron pot of thick dark-brown stew with big meat chunks, potato and carrot
6. (middle row, right) a blue enamel bowl of creamy white soup with pink trout pieces and potato cubes
7. (bottom row, left) a brown clay pot of spicy red broth with a big white cod piece, potato and carrot
8. (bottom row, center) a shallow oval dish with a whole small carp braised in glossy dark-brown sauce, carrot slices beside it
9. (bottom row, right) a dark stone bowl of thick orange-brown soup with round eel slices, potato and carrot
```

| 칸 | 이름 | 아이템 | 설명 |
|---|---|---|---|
| 1 | `MarlinSteak` | 청새치 스테이크 | one very large pale marlin steak with a bone in the center, golden-brown crosshatched grill marks, a small green herb on top |
| 2 | `Salad` | 베리 당근 샐러드 | a wooden bowl of orange carrot slices, blue berries and a few green leaves, no steam |
| 3 | `CornPorridge` | 옥수수죽 | a wooden bowl of thick smooth pale-yellow porridge topped with a few corn kernels, a wooden spoon in it |
| 4 | `VegetableSoup` | 채소 수프 | a light-gray enamel bowl of clear golden broth with large carrot slices, potato cubes and corn kernels |
| 5 | `MeatStew` | 고기 스튜 | a black cast-iron pot of thick dark-brown stew with big meat chunks, potato and carrot |
| 6 | `TroutSoup` | 송어 수프 | a blue enamel bowl of creamy white soup with pink trout pieces and potato cubes |
| 7 | `CodStew` | 대구탕 | a brown clay pot of spicy red broth with a big white cod piece, potato and carrot |
| 8 | `CarpStew` | 잉어 조림 | a shallow oval dish with a whole small carp braised in glossy dark-brown sauce, carrot slices beside it |
| 9 | `EelStew` | 장어탕 | a dark stone bowl of thick orange-brown soup with round eel slices, potato and carrot |

## 시트 7. 요리 2와 치료

```text
Create one square 1:1 image: a sheet of 9 separate game item icons in an exact 3x3 grid of equal square cells. One object per cell, centered, with clear empty space between cells. No grid lines. No object crosses into another cell. All 9 share the same style, lighting and scale of detail.
Style: stylized 3D game icon for a cozy winter survival game. Chunky, simplified toy-like shapes with rounded bevels, smooth matte materials, flat clean colors, very little surface texture. Soft studio light from the upper left, gentle shading, and a thin pale icy-blue rim light so dark parts stay readable on a dark navy background.
Composition: each cell shows a single object seen from a slightly raised three-quarter front view, centered, filling about 85% of its cell, with a bold silhouette that is still recognizable at 32 pixels.
Background: fully transparent (PNG with alpha).
Do not include: text, letters, numbers, logos, brand marks, people, hands, frames, borders, ground, cast shadows, snow, scenery or extra objects.
Cells, left to right, top to bottom:
1. (top row, left) a white bowl of clear green broth with dark-green seaweed strips and potato cubes
2. (top row, center) a flat wooden plate with sliced purple-red octopus arms tossed with dark-green seaweed
3. (top row, right) a copper pot of creamy orange stew with a red lobster claw sticking out, corn kernels and potato
4. (middle row, left) one thick roll of clean white gauze bandage with a loose end and a small metal clip, no cross symbol
5. (middle row, center) two straight flat wooden sticks held side by side, tied with cream cloth strips at both ends and in the middle
6. (middle row, right) one small brown glass medicine bottle with a white cap and a plain blank light-blue label with a simple droplet shape, no cross symbol
7. (bottom row, left) one soft rounded clump of bright blue-green cave moss on a small gray stone chip, a few tiny pale glowing tips
8. (bottom row, center) one small blister pack of six two-tone capsules, half red and half white, with one loose capsule in front
9. (bottom row, right) two forest mushrooms, one tall and one short, teal-blue caps with cream undersides and thick cream stems
```

| 칸 | 이름 | 아이템 | 설명 |
|---|---|---|---|
| 1 | `SeaweedSoup` | 해초국 | a white bowl of clear green broth with dark-green seaweed strips and potato cubes |
| 2 | `OctopusSalad` | 문어 해초무침 | a flat wooden plate with sliced purple-red octopus arms tossed with dark-green seaweed |
| 3 | `LobsterStew` | 바닷가재 스튜 | a copper pot of creamy orange stew with a red lobster claw sticking out, corn kernels and potato |
| 4 | `Bandage` | 붕대 | one thick roll of clean white gauze bandage with a loose end and a small metal clip, no cross symbol |
| 5 | `Splint` | 부목 | two straight flat wooden sticks held side by side, tied with cream cloth strips at both ends and in the middle |
| 6 | `Disinfectant` | 소독약 | one small brown glass medicine bottle with a white cap and a plain blank light-blue label with a simple droplet shape, no cross symbol |
| 7 | `Moss` | 소독이끼 | one soft rounded clump of bright blue-green cave moss on a small gray stone chip, a few tiny pale glowing tips |
| 8 | `Antibiotic` | 항생제 | one small blister pack of six two-tone capsules, half red and half white, with one loose capsule in front |
| 9 | `Mushroom` | 항생버섯 | two forest mushrooms, one tall and one short, teal-blue caps with cream undersides and thick cream stems |

## 시트 8. 창문·가구와 그 밖의 물건

```text
Create one square 1:1 image: a sheet of 9 separate game item icons in an exact 3x3 grid of equal square cells. One object per cell, centered, with clear empty space between cells. No grid lines. No object crosses into another cell. All 9 share the same style, lighting and scale of detail.
Style: stylized 3D game icon for a cozy winter survival game. Chunky, simplified toy-like shapes with rounded bevels, smooth matte materials, flat clean colors, very little surface texture. Soft studio light from the upper left, gentle shading, and a thin pale icy-blue rim light so dark parts stay readable on a dark navy background.
Composition: each cell shows a single object seen from a slightly raised three-quarter front view, centered, filling about 85% of its cell, with a bold silhouette that is still recognizable at 32 pixels.
Background: fully transparent (PNG with alpha).
Do not include: text, letters, numbers, logos, brand marks, people, hands, frames, borders, ground, cast shadows, snow, scenery or extra objects.
Cells, left to right, top to bottom:
1. (top row, left) one square wooden house window, thick brown frame with a cross bar, four pale-blue glass panes with a diagonal shine
2. (top row, center) one sturdy rectangular wooden table with four thick legs, empty top
3. (top row, right) one simple wooden chair with a slatted back, four thick legs
4. (middle row, left) one simple wooden single bed with a cream pillow and a muted red blanket
5. (middle row, center) one tall two-door wooden cabinet, closed, small round metal knobs, short feet
6. (middle row, right) one low wide wooden dresser with three stacked drawers and metal handles, the top drawer slightly open
7. (bottom row, left) one wooden storage chest with a slightly curved lid, dark iron corner bands and a front latch, closed
8. (bottom row, center) three upright rifle cartridges in a tight group, shiny brass cases with copper tips
9. (bottom row, right) one low wooden cargo sled with two curved runners, a flat slatted top and a short tan pull rope at the front
```

| 칸 | 이름 | 아이템 | 설명 |
|---|---|---|---|
| 1 | `Window` | 창문 | one square wooden house window, thick brown frame with a cross bar, four pale-blue glass panes with a diagonal shine |
| 2 | `Table` | 테이블 | one sturdy rectangular wooden table with four thick legs, empty top |
| 3 | `Chair` | 의자 | one simple wooden chair with a slatted back, four thick legs |
| 4 | `Bed` | 침대 | one simple wooden single bed with a cream pillow and a muted red blanket |
| 5 | `Cabinet` | 캐비닛 | one tall two-door wooden cabinet, closed, small round metal knobs, short feet |
| 6 | `Drawers` | 서랍장 | one low wide wooden dresser with three stacked drawers and metal handles, the top drawer slightly open |
| 7 | `Chest` | 상자 | one wooden storage chest with a slightly curved lid, dark iron corner bands and a front latch, closed |
| 8 | `Bullet` | 총알 | three upright rifle cartridges in a tight group, shiny brass cases with copper tips |
| 9 | `Sled` | 썰매 | one low wooden cargo sled with two curved runners, a flat slatted top and a short tan pull rope at the front |

## 시트 9. 손에 드는 도구

```text
Create one square 1:1 image: a sheet of 9 separate game item icons in an exact 3x3 grid of equal square cells. One object per cell, centered, with clear empty space between cells. No grid lines. No object crosses into another cell. All 9 share the same style, lighting and scale of detail.
Style: stylized 3D game icon for a cozy winter survival game. Chunky, simplified toy-like shapes with rounded bevels, smooth matte materials, flat clean colors, very little surface texture. Soft studio light from the upper left, gentle shading, and a thin pale icy-blue rim light so dark parts stay readable on a dark navy background.
Composition: each cell shows a single object seen from a slightly raised three-quarter front view, centered, filling about 85% of its cell, with a bold silhouette that is still recognizable at 32 pixels.
Background: fully transparent (PNG with alpha).
Do not include: text, letters, numbers, logos, brand marks, people, hands, frames, borders, ground, cast shadows, snow, scenery or extra objects.
Cells, left to right, top to bottom:
1. (top row, left) one bolt-action hunting rifle, side view, muzzle at the upper left, brown wooden stock, blue-gray receiver, dark barrel, brown leather sling, slightly shortened and thickened toy proportions
2. (top row, center) one pistol, side view, muzzle pointing left, blue-gray slide, dark frame, brown wooden grip, chunky toy proportions
3. (top row, right) one wooden recurve bow placed diagonally, brown limbs, dark leather-wrapped grip with two gold rings, thick pale string
4. (middle row, left) one felling axe placed diagonally, wide blue-gray steel head with a bright edge at the upper left, curved brown handle with a dark leather-wrapped grip
5. (middle row, center) one broad survival knife placed diagonally, blue-gray blade pointing up, small gold guard, dark leather-wrapped grip
6. (middle row, right) one claw hammer placed diagonally, silver face and curved claw, dark metal collar, brown handle with a dark wrapped grip
7. (bottom row, left) one lit wooden torch, thick brown handle, cloth-wrapped head, bold orange and yellow flame
8. (bottom row, center) one short thick fishing rod placed diagonally, brown rod with metal line guides, a large round dark-brown reel near the grip, a short line with a small red and white float
9. (bottom row, right) a crossed axe and hammer, simple and bold, blue-gray steel heads and brown handles
```

| 칸 | 이름 | 아이템 | 설명 |
|---|---|---|---|
| 1 | `Rifle` | 소총 | one bolt-action hunting rifle, side view, muzzle at the upper left, brown wooden stock, blue-gray receiver, dark barrel, brown leather sling, slightly shortened and thickened toy proportions |
| 2 | `Pistol` | 권총 | one pistol, side view, muzzle pointing left, blue-gray slide, dark frame, brown wooden grip, chunky toy proportions |
| 3 | `Bow` | 활 | one wooden recurve bow placed diagonally, brown limbs, dark leather-wrapped grip with two gold rings, thick pale string |
| 4 | `Axe` | 도끼 | one felling axe placed diagonally, wide blue-gray steel head with a bright edge at the upper left, curved brown handle with a dark leather-wrapped grip |
| 5 | `Knife` | 서바이벌 나이프 | one broad survival knife placed diagonally, blue-gray blade pointing up, small gold guard, dark leather-wrapped grip |
| 6 | `Hammer` | 망치 | one claw hammer placed diagonally, silver face and curved claw, dark metal collar, brown handle with a dark wrapped grip |
| 추가 | `Pickaxe` | 곡괭이 | one pickaxe placed diagonally, curved double-ended blue-gray steel head with a sharp point and a flat chisel end, brown handle with a dark leather-wrapped grip |
| 7 | `Torch` | 횃불 | one lit wooden torch, thick brown handle, cloth-wrapped head, bold orange and yellow flame |
| 8 | `FishingRod` | 낚싯대 | one short thick fishing rod placed diagonally, brown rod with metal line guides, a large round dark-brown reel near the grip, a short line with a small red and white float |
| 9 | `Gear` | 장비 1·2·3 빈칸 | a crossed axe and hammer, simple and bold, blue-gray steel heads and brown handles |

## 시트 10. 옷 1

```text
Create one square 1:1 image: a sheet of 9 separate game item icons in an exact 3x3 grid of equal square cells. One object per cell, centered, with clear empty space between cells. No grid lines. No object crosses into another cell. All 9 share the same style, lighting and scale of detail.
Style: stylized 3D game icon for a cozy winter survival game. Chunky, simplified toy-like shapes with rounded bevels, smooth matte materials, flat clean colors, very little surface texture. Soft studio light from the upper left, gentle shading, and a thin pale icy-blue rim light so dark parts stay readable on a dark navy background.
Composition: each cell shows a single object seen from a slightly raised three-quarter front view, centered, filling about 85% of its cell, with a bold silhouette that is still recognizable at 32 pixels.
Background: fully transparent (PNG with alpha).
Do not include: text, letters, numbers, logos, brand marks, people, hands, frames, borders, ground, cast shadows, snow, scenery or extra objects.
Cells, left to right, top to bottom:
1. (top row, left) one winter trapper hat with ear flaps, burgundy fabric with cream fur trim, empty
2. (top row, center) one pair of ski goggles, thick teal frame, blue reflective lens, dark elastic strap, empty
3. (top row, right) one thick knitted scarf looped once with two hanging fringed ends, rust orange
4. (middle row, left) one long hooded winter parka, closed front, teal with a thick cream fur hood trim, big pockets, arms hanging down, empty
5. (middle row, center) one short waist-length zip-up fleece jacket without a hood, burnt orange with cream fleece collar and cuffs, empty
6. (middle row, right) one long-sleeved plaid flannel shirt with a collar and buttons, muted red and navy, empty
7. (bottom row, left) one pair of thick winter gloves side by side, navy with brown leather palms and cream cuffs, empty
8. (bottom row, center) one pair of thick padded quilted snow overalls with shoulder straps and a bib, burgundy, empty
9. (bottom row, right) one pair of slim plain blue jeans with a brown belt, no straps, straight legs, empty
```

| 칸 | 이름 | 아이템 | 설명 |
|---|---|---|---|
| 1 | `Hat` | 모자 | one winter trapper hat with ear flaps, burgundy fabric with cream fur trim, empty |
| 2 | `Face` | 얼굴 | one pair of ski goggles, thick teal frame, blue reflective lens, dark elastic strap, empty |
| 3 | `Neck` | 목 | one thick knitted scarf looped once with two hanging fringed ends, rust orange |
| 4 | `Coat` | 외투 | one long hooded winter parka, closed front, teal with a thick cream fur hood trim, big pockets, arms hanging down, empty |
| 5 | `Jumper` | 점퍼 | one short waist-length zip-up fleece jacket without a hood, burnt orange with cream fleece collar and cuffs, empty |
| 6 | `Shirt` | 셔츠 | one long-sleeved plaid flannel shirt with a collar and buttons, muted red and navy, empty |
| 7 | `Gloves` | 장갑 | one pair of thick winter gloves side by side, navy with brown leather palms and cream cuffs, empty |
| 8 | `OuterPants` | 겉 바지 | one pair of thick padded quilted snow overalls with shoulder straps and a bib, burgundy, empty |
| 9 | `Pants` | 바지 | one pair of slim plain blue jeans with a brown belt, no straps, straight legs, empty |

## 시트 11. 옷 2와 빈칸

```text
Create one square 1:1 image: a sheet of 4 separate game item icons in an exact 2x2 grid of equal square cells. One object per cell, centered, with clear empty space between cells. No grid lines. No object crosses into another cell. All 4 share the same style, lighting and scale of detail.
Style: stylized 3D game icon for a cozy winter survival game. Chunky, simplified toy-like shapes with rounded bevels, smooth matte materials, flat clean colors, very little surface texture. Soft studio light from the upper left, gentle shading, and a thin pale icy-blue rim light so dark parts stay readable on a dark navy background.
Composition: each cell shows a single object seen from a slightly raised three-quarter front view, centered, filling about 85% of its cell, with a bold silhouette that is still recognizable at 32 pixels.
Background: fully transparent (PNG with alpha).
Do not include: text, letters, numbers, logos, brand marks, people, hands, frames, borders, ground, cast shadows, snow, scenery or extra objects.
Cells, left to right, top to bottom:
1. (top row, left) one pair of thick knitted wool socks, cream with two red stripes, empty
2. (top row, right) one pair of chunky brown leather winter boots with cream fleece lining, dark soles and thick laces, empty
3. (bottom row, left) one sturdy olive-green hiking backpack with a rolled gray blanket on top, two front pockets and brown straps
4. (bottom row, right) one brown leather belt with a silver buckle and one square pouch attached
```

| 칸 | 이름 | 아이템 | 설명 |
|---|---|---|---|
| 1 | `Socks` | 양말 | one pair of thick knitted wool socks, cream with two red stripes, empty |
| 2 | `Shoes` | 신발 | one pair of chunky brown leather winter boots with cream fleece lining, dark soles and thick laces, empty |
| 3 | `Back` | 등 빈칸 | one sturdy olive-green hiking backpack with a rolled gray blanket on top, two front pockets and brown straps |
| 4 | `Waist` | 허리 빈칸 | one brown leather belt with a silver buckle and one square pouch attached |
