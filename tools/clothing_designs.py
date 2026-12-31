# 옷마다의 디자인: 어떤 모양(clothing_models.py)을 어떤 색으로 입힐지. 받은 디자인 시트(등급 5장 x 종 3줄)를 옮긴 것
#   make_gear_models.py 를 실행하면 src/client/ClothingLooks.luau 로 옮겨 적음. 색만 바꿨으면 모델을 다시 가져오지 않아도 됨
#   Id 는 종류 + 등급 + 종 (1 방한형, 2 방풍형, 3 튼튼형). 한 조각은 (모양, 색, 재질). 재질: 없으면 매끈함, Metal, Glass, Neon, Leather
LOOKS = {}

def look(id, *groups): LOOKS[id] = [p if len(p) == 3 else (*p, '') for g in groups for p in (g if isinstance(g, list) else [g])]
def part(region):
    def make(names, color, mat=''): return [(n + '_' + region + '_Main', color, mat) for n in names.split()]
    return make
H, T, UA, LA, UL, LL, W = (part(r) for r in ('Head', 'UpperTorso', 'UpperArm', 'LowerArm', 'UpperLeg', 'LowerLeg', 'LowerTorso'))
def raw(name, color, mat=''): return (name, color, mat)
def arms(kind, color, mat=''): return UA(kind + 'Arm', color, mat) + LA(kind + 'Arm', color, mat)
def legs(kind, color, mat=''): return UL(kind + 'Leg', color, mat) + LL(kind + 'Leg', color, mat) + W('Waist', color, mat)

INK, STEEL, GUN, SILVER = '33363F', '93A1B3', '75808F', 'A9B4BE'
CREAM, WHITE, GOLD, ORANGE = 'F0DDB0', 'F7F8FC', 'F0B83A', 'F7A524'

# ---- 모자 ----
beanie = lambda main, cuff: H('KnitBeanie', main) + [raw('Beanie_Head_Dark', cuff)]
def ushanka(main, fur, *more): return H('Ushanka FlapShell', main) + [raw('Ushanka_Head_Fur', fur)] + [p for g in more for p in g]
look('Hat11', H('Beanie', 'B8414A'), raw('Beanie_Head_Dark', 'A0343E'), H('Stitch', 'D9B48C'), H('HatPatch', '8A5A4C'))
look('Hat12', H('Earcap', '3FB09A'), H('Seam', '2F8F7E'))
look('Hat13', H('Army', '46639C'), raw('Cap_Head_Dark', '3A5488'), raw('Cap_Head_Band', '3A5488'))
look('Hat21', beanie('B83058', 'A02549'), raw('Beanie_Head_Fur', 'C23A62'))
look('Hat22', ushanka('2C9A9A', '8ED6CC'))
look('Hat23', H('Cap', '34507E'), raw('Cap_Head_Dark', '2B4470'), raw('Cap_Head_Band', '2B4470'))
look('Hat31', ushanka('8E2743', CREAM, H('EarStrap', '6B1D33'), H('Seam', '741F37')))
look('Hat32', H('Hood', '9ADCE8'), raw('Hood_Head_Dark', '7CC4D2'), H('HoodCord', '4B5A66'), T('HoodCape', '86CEDB'))
look('Hat33', H('Ushanka', '35456B', 'Leather'), H('LeatherFlap Seam EarStrap', '8A5034'), raw('EarStrap_Head_Buckle', SILVER, 'Metal'))
look('Hat41', ushanka('C22A50', CREAM, H('EarStrap', '8E1E3A'), [raw('EarStrap_Head_Buckle', GUN, 'Metal')]))
look('Hat42', H('Earcap EarPad', '27AE9E'), raw('EarPad_Head_Dark', '1F8F82'), raw('Cap_Head_Dark', '27AE9E'), H('CapPanel Seam', SILVER))
look('Hat43', H('Earcap', '3E5080'), H('HatPlate CrownStrip', STEEL, 'Metal'), H('HatRivet', 'D5DDE6', 'Metal'))
look('Hat51', ushanka('BE143C', WHITE, H('HatBadge', GOLD, 'Metal'), H('EarStrap', '8E1030'), [raw('EarStrap_Head_Buckle', GOLD, 'Metal')]))
look('Hat52', H('Hood', '1EC8E2'), raw('Hood_Head_Fur', WHITE), H('HoodStrap', '59616E'), H('HoodLight', '6BFF9A', 'Neon'), T('HoodCape', '1EC8E2'))
look('Hat53', H('Earcap Helmet', '304578'), H('HelmetTrim EarPad', GUN, 'Metal'), raw('EarPad_Head_Dark', '4A5361'), H('Lamp', '59616E', 'Metal'), raw('Lamp_Head_Glow', 'FFF3B0', 'Neon'), H('HelmetMark', ORANGE))

# ---- 얼굴 ----
def goggles(frame, lens, strap, clip): return H('Goggles', frame) + [raw('Goggles_Head_Lens', lens, 'Glass')] + H('GoggleStrap', strap) + H('GoggleClip', clip)
look('Face11', H('Mask', '9A7468'), H('MaskStrap MaskTrim', 'B08C80'))
look('Face12', goggles('46A294', 'B4C2CC', '7C7F83', '46A294'))
look('Face13', H('Mask Nose', 'C09A50'), H('MaskStrap', '9A7436'), H('Cans', 'B08A40'), raw('Cans_Head_Dark', '7A5C26'))
look('Face21', H('Balaclava', '8A4A38'), H('EyeTrim', '703A2B'), raw('EyeTrim_Head_Mouth', '703A2B'), H('Mouth', '3A2019'))
look('Face22', goggles('2CB6BA', '3C6CFF', '2A9FA4', '43D0D2'))
look('Face23', H('Mask', '3E4658', 'Leather'), H('MaskStrap MaskTrim', '5C3B2E'), H('MaskStitch', 'C07848'), H('MaskStud', 'B98A5A', 'Metal'))
look('Face31', H('Balaclava', '7C1F3E'), H('EyeTrim', '641732'))
look('Face32', H('Mask', '8AD6E2'), H('MaskTrim MaskStrap', '6E7C88'), H('MaskVent', '4B5A66'))
look('Face33', goggles('B4BDC8', '4C5668', '5C3B2E', SILVER))
look('Face41', H('Balaclava', 'BE2C52'), H('EyeFur', CREAM))
look('Face42', goggles('AAB6C2', 'C4D2DE', '22A08F', SILVER))
look('Face43', H('FacePlate', '42547F'), H('Snout', STEEL, 'Metal'), raw('Snout_Head_Dark', INK), H('FaceRivet', 'D5DDE6', 'Metal'), H('MaskStrap', '35446A'))
look('Face51', H('Balaclava', 'BE143C'), H('EyeTrim', WHITE), H('Breather', 'C9D2DC', 'Metal'), raw('Breather_Head_Dark', '59616E'))
look('Face52', goggles(WHITE, '7C6CF0', '444A55', '22C6DE'))
look('Face53', H('FacePlate Snout', GUN, 'Metal'), raw('Snout_Head_Dark', INK), H('Visor', 'A6C4D6', 'Glass'), H('FaceRivet', ORANGE), H('MaskStrap', '304578'))

# ---- 목 ----
look('Neck11', T('Scarf ScarfFringe', 'BE3A48'), T('ScarfBand', 'A52F3D'))
look('Neck12', T('Scarf', 'A9B0B8'))
look('Neck13', T('GaiterBib GaiterKnot', '34487A'), T('GaiterDot', 'E2C16A'))
look('Neck21', T('KnitScarf', 'CC4A50'))
look('Neck22', T('Gaiter', '7ACBE0'))
look('Neck23', T('GaiterBib', '38507A'), T('GaiterTab', '9A6A48'))
look('Neck31', T('KnitScarf', 'C8502E'))
look('Neck32', T('Gaiter', '20A098'))
look('Neck33', T('GaiterGuard', '7A4C38', 'Leather'), T('GaiterBelt', '3A4866'), T('GaiterBuckle', SILVER, 'Metal'))
look('Neck41', T('Scarf', 'BE2C52'), T('ScarfBand', 'F29AAC'), T('ScarfFringe', CREAM))
look('Neck42', T('Gaiter', '27AE9E'), T('GaiterRim', SILVER))
look('Neck43', T('GaiterGuard', '3E5080'), T('GaiterPlate', STEEL, 'Metal'))
look('Neck51', T('Scarf', 'BE143C'), T('ScarfFur', WHITE))
look('Neck52', T('Gaiter', '1EC8E2'), T('GaiterFur', WHITE))
look('Neck53', T('GaiterGuard', '304578'), T('GaiterPlate', GUN, 'Metal'), T('GaiterMark', ORANGE))

# ---- 외투 ----
look('Coat11', T('Coat', '6E5344'), T('Lapel', '9A7B66'), T('HipPockets', '644A3C'), T('HipFlaps', '574034'), T('Patches', '8E6E54'), T('CoatButtons', '3E2E26'), arms('Plain', '6E5344'), LA('Cuff', '5C4538'))
look('Coat12', T('Blouson Collar', '38BC9E'), T('Zip HandPockets', '247C6A'), T('Hem', '2FA68B'), arms('Plain', '38BC9E'), LA('Cuff', '2FA68B'))
look('Coat13', T('Blouson Collar', 'D8AC60'), T('Yoke Hem', '3A5084'), T('ChestPockets', 'CB9E52'), T('ChestFlaps', 'BC8F45'), T('Zip HandPockets', '3A5084'), arms('Plain', 'D8AC60'), LA('Cuff', '3A5084'))
look('Coat21', T('PuffShort PuffMid PuffYoke PuffCollar', '8C4440'), T('Hem', '723430'), T('PuffZip PuffSlits', '4E2422'), UA('PuffArm PuffShoulder', '8C4440'), LA('PuffArm', '8C4440'), LA('Cuff', '723430'))
look('Coat22', T('Blouson HoodBack', '25B49E'), T('Yoke', '2E84DA'), T('Collar', '2E84DA'), T('Zip HandPockets ChestZip', '2C4FA8'), T('ZipPull', WHITE), T('Hem', '1E8FA0'), arms('Plain', '25B49E'), UA('ArmBand', '2E84DA'), LA('Cuff', '2E84DA'))
look('Coat23', T('Coat', '38527F'), T('CoatPlacket', '324A74'), T('FurLapel', CREAM), T('HipPockets', '324A74'), T('HipFlaps', '2B4168'), T('CoatButtons', GOLD, 'Metal'), arms('Plain', '38527F'), LA('Cuff', '2B4168'))
look('Coat31', T('PuffLow', 'F2652A'), T('PuffMid', 'FFB02A'), T('PuffYoke', 'A82244'), T('PuffCollar', 'FF9A28'), T('PuffPlacket', 'C23A2A'), UA('PuffShoulder', 'FFB02A'), UA('PuffArm', 'FF9A28'), LA('PuffArm', 'F2652A'), LA('Cuff', 'D94A24'))
look('Coat32', T('Coat HoodBack', '1D8A90'), T('FurHood', 'E4F2F6'), T('ChestBand HipFlaps', '4FDCD8'), T('CoatPlacket HipPockets', '18767C'), T('CoatHem', '18767C'), arms('Plain', '1D8A90'), UA('SideArmTag', '4FDCD8'), LA('Cuff', '18767C'))
look('Coat33', T('Blouson', '36466C', 'Leather'), T('FurLapel FurHem', CREAM), T('Belt HandPockets', '7A4630'), T('Zip', '7A4630'), T('BeltBuckle ZipPull', SILVER, 'Metal'), arms('Plain', '36466C', 'Leather'), LA('ArmStrap', '7A4630'), LA('FurCuff', CREAM))
look('Coat41', T('PuffLow PuffMid PuffYoke HoodBack', 'C42E54'), T('FurHood', CREAM), T('PuffPlacket PuffFlaps', 'A02244'), T('PuffPockets', 'B0274B'), UA('PuffArm PuffShoulder', 'C42E54'), LA('PuffArm', 'C42E54'), LA('Cuff', 'A02244'))
look('Coat42', T('Blouson Collar', '27B4A3'), T('Yoke Hem Zip', SILVER), T('ZipPull', WHITE), T('ShortPockets', '20998A'), T('ShortFlaps', SILVER), T('ChestZip', 'DDE5EA'), arms('Plain', '27B4A3'), UA('SideArmPocket', '20998A'), UA('SideArmFlap', SILVER), LA('ArmTip', '62D0C0'), LA('Cuff', SILVER))
look('Coat43', T('Coat Collar', '3E5080'), T('ChestPlate', STEEL, 'Metal'), T('PlateRivets', 'D5DDE6', 'Metal'), T('Harness', '6B5A48'), T('HarnessBuckle', SILVER, 'Metal'), T('HipPockets', '374875'), T('HipFlaps', '2F3E66'), arms('Plain', '3E5080'), UA('SidePad', STEEL, 'Metal'), UA('SidePadRivet', 'D5DDE6', 'Metal'), UA('ArmStrap', '6B5A48'), LA('SideArmPlate', STEEL, 'Metal'), LA('Cuff', '2F3E66'))
look('Coat51', T('Coat', 'C2163E'), T('FurHood FurCoatHem', WHITE), T('CoatPlacket HipPockets ChestPockets', 'AA1234'), T('HipFlaps ChestFlaps', '960F2D'), T('ChestSnaps HipSnaps', GOLD, 'Metal'), T('Clasps', '3A3E48'), T('ClaspBuckles', SILVER, 'Metal'), arms('Plain', 'C2163E'), UA('SideArmTag', GOLD), LA('FurCuff', WHITE))
look('Coat52', T('Coat Collar', '1EC8E2'), T('HoodBack Yoke', WHITE), T('CoatZip', '444A55'), T('HipPockets ChestPockets', '19B0C8'), T('HipFlaps', WHITE), T('ChestFlaps', '19B0C8'), T('CoatHem', '19B0C8'), arms('Plain', '1EC8E2'), UA('SideArmPocket', '19B0C8'), UA('SideArmFlap', WHITE), LA('ArmTip', WHITE), LA('Cuff', '444A55'))
look('Coat53', T('Coat Collar', '304578'), T('ChestPlate', GUN, 'Metal'), T('PlateRivets', 'BCC6D2', 'Metal'), T('Harness BackRoll', '59616E'), T('HarnessBuckle', SILVER, 'Metal'), T('HarnessPouch', '444D5C'), T('HarnessMark', ORANGE), T('CoatHem', '263862'), arms('Plain', '304578'), UA('SidePad', GUN, 'Metal'), UA('SidePadMark', ORANGE), LA('SideArmPlate', GUN, 'Metal'), LA('ArmStrap', '59616E'), LA('Cuff', '263862'))

# ---- 점퍼 ----
knit = lambda c, hem: T('Knit', c) + arms('Knit', c) + T('Hem', hem) + LA('Cuff', hem)
look('Jumper11', knit('C93A44', 'AE2F39'), T('CrewCollar', 'AE2F39'), T('Patches', 'DB5A5E'))
look('Jumper12', T('Blouson Collar', '9AA1AA'), T('Zip HandPockets', '5C6168'), T('ZipPull', 'DDE1E6'), T('Hem', '858C95'), arms('Plain', '9AA1AA'), LA('Cuff', '858C95'))
look('Jumper13', T('Blouson ShirtCollar', '3A548E'), T('Placket ChestPockets', '334B80'), T('ChestFlaps', '2B4070'), T('Buttons', '8FA2C8'), T('Hem', '334B80'), UA('ShortArm', '3A548E'), UA('RolledCuff', '2B4070'))
look('Jumper21', T('Pile PileCollar', 'C4583A'), T('QuarterZip', 'E8C9A8'), T('Hem', 'A54529'), arms('Pile', 'C4583A'), LA('Cuff', 'A54529'))
look('Jumper22', T('Blouson Collar', '76C4E8'), T('SidePanels ShoulderPanels', '5AAAD4'), T('Zip HandPockets', '33608A'), T('ZipPull', WHITE), T('Hem', '5AAAD4'), arms('Plain', '76C4E8'), LA('Cuff', '5AAAD4'))
look('Jumper23', T('Blouson ShirtCollar', '34528A'), T('Placket Yoke', '2E4A7E'), T('ChestPockets', '3E60A0'), T('ChestFlaps', '27406E'), T('Buttons ChestSnaps', 'D8A050', 'Metal'), T('Hem', '27406E'), arms('Plain', '34528A'), LA('Cuff', '27406E'))
look('Jumper31', T('Blouson', 'D2682E'), T('FurCollar FurHem', CREAM), arms('Plain', 'D2682E'), LA('FurCuff', CREAM))
look('Jumper32', T('Blouson Collar', '4CCADA'), T('SidePanels ShoulderPanels', '6C7C8A'), T('Zip HandPockets ChestZip', '4B5A66'), T('ZipPull', WHITE), T('Hem', '3AB0C0'), arms('Plain', '4CCADA'), LA('Cuff', '6C7C8A'))
look('Jumper33', T('Blouson ShirtCollar', '74493A', 'Leather'), T('ChestPockets ShortPockets', '68402F'), T('ChestFlaps ShortFlaps', '583425'), T('Zip', 'B0A090', 'Metal'), T('Hem', '583425'), arms('Plain', '74493A', 'Leather'), UA('SideArmPocket', '68402F'), UA('SideArmFlap', '583425'), LA('ArmStrap', '583425'), LA('Cuff', '583425'))
look('Jumper41', T('PuffShort PuffMid PuffYoke', 'C42E54'), T('PuffCollar Hem PuffZip', CREAM), UA('PuffArm PuffShoulder', 'C42E54'), LA('PuffArm', 'C42E54'), LA('Cuff', CREAM))
look('Jumper42', knit('27AE9E', '1F9486'), T('Turtle', '1F9486'), T('NordicLine NordicZig', 'D5DEE2'), UA('ArmLine', 'D5DEE2'))
look('Jumper43', T('Blouson Collar', '3E5080'), T('Zip', SILVER, 'Metal'), T('HandPockets', '2B395E'), T('ChestFlaps', '35466F'), T('Hem', '2F3E66'), arms('Plain', '3E5080'), UA('SidePad', STEEL, 'Metal'), UA('SidePadRivet', 'D5DDE6', 'Metal'), LA('Cuff', '2F3E66'))
look('Jumper51', T('PuffShort PuffMid PuffYoke', 'CC1A44'), T('FurCollar Hem PuffZip PuffSlits', WHITE), UA('PuffArm PuffShoulder', 'CC1A44'), LA('PuffArm', 'CC1A44'), LA('Cuff', WHITE))
look('Jumper52', knit('1EC8E2', '19B0C8'), T('Turtle', '19B0C8'), T('NordicLine NordicZig', WHITE), UA('ArmLine', WHITE))
look('Jumper53', T('Blouson', '304578'), T('Collar Hem Zip HandPockets', ORANGE), T('Straps', '59616E'), T('HarnessBuckle', SILVER, 'Metal'), arms('Plain', '304578'), UA('SideSleeve', 'A9B4C4'), LA('SideSleeve', 'A9B4C4'), LA('Cuff', ORANGE))

# ---- 셔츠 ---- (시트에 있는 것은 플란넬 셔츠, 데님 셔츠, 극지 발열 셔츠. 나머지는 같은 등급의 색으로)
def shirt(c, dark, button): return T('Blouson ShirtCollar', c) + T('Placket', dark) + T('Buttons', button) + T('Hem', c) + arms('Plain', c) + LA('Cuff', dark)
def turtle(c, dark): return T('Blouson', c) + T('Turtle Hem', dark) + arms('Plain', c) + LA('Cuff', dark)
def pocket(c, dark): return T('ChestPockets', c) + T('ChestFlaps', dark)
look('Shirt11', shirt('C98078', 'B56C66', 'F0E0D0'), T('Patches', 'A85C58'))
look('Shirt12', T('Blouson', '8CC8BA'), T('CrewCollar Hem', '6FB0A0'), arms('Plain', '8CC8BA'), LA('Cuff', '6FB0A0'))
look('Shirt13', shirt('5A76AE', '4A659A', 'DCE4F2'), pocket('5270A6', '43608F'))
look('Shirt21', shirt('E07A58', 'C85F44', 'F6D8B0'), T('Plaid', '7E3030'), UA('PlaidArm', '7E3030'), LA('PlaidArm', '7E3030'))
look('Shirt22', T('Blouson', '5CB8D0'), T('CrewCollar Hem', '459EB8'), arms('Plain', '5CB8D0'), LA('Cuff', '459EB8'))
look('Shirt23', shirt('3E609E', '34528A', 'D8A050'), pocket('4468A8', '2C4677'))
look('Shirt31', shirt('B8502E', '9A3F22', CREAM), pocket('AC4828', '8A361C'))
look('Shirt32', turtle('4CB6C2', '3798A4'))
look('Shirt33', shirt('8A5C46', '744A36', 'D8C0A0'), pocket('805440', '643E2C'))
look('Shirt41', shirt('C84A68', 'A8385A', CREAM))
look('Shirt42', turtle('27AE9E', SILVER))
look('Shirt43', shirt('4C609A', '3E5080', STEEL), pocket('455892', '35466F'))
look('Shirt51', knit('BE143C', 'A01032'), T('CrewCollar', WHITE), T('NordicLine NordicZig', WHITE), UA('ArmLine', WHITE))
look('Shirt52', turtle('54D8EC', WHITE))
look('Shirt53', shirt('3C5590', '304578', ORANGE), pocket('365088', '283C6A'))

# ---- 바지 ---- 겉 바지(OuterPants)는 시트의 모양, 안에 입는 바지(Pants)는 같은 색의 더 단순한 모양
belt = lambda c, b: W('WaistBelt', c) + W('WaistBuckle', b, 'Metal')
look('OuterPants11', legs('Diamond', '6A4C40'), LL('LegHem', '553B31'), LL('Knee', '8A6654'), W('WaistCord', 'D0B490'))
look('OuterPants12', legs('Plain', '666C76'), UL('SideStripe', '3A3E46'), LL('SideStripe', '3A3E46'), LL('LegHem', '565B64'))
look('OuterPants13', legs('Plain', '5078A8'), LL('Knee', '9AB4CC'), LL('LegHem', '6E92BC'), belt('3E6290', 'B0B8C0'))
look('OuterPants21', legs('Diamond', '7C5A46'), LL('KneePad', '68493A'), LL('LegHem', '5C4032'), W('WaistBelt', '5C4032'))
look('OuterPants22', legs('Puff', '27A29C'), LL('KneePad', '1D7E7E'), LL('LegHem', '1D7E7E'), UL('SidePocket', '23948E'), UL('SideFlap', '1D7E7E'), belt('1D7E7E', SILVER))
look('OuterPants23', legs('Plain', '34528A'), LL('LegHem', '4668A4'), belt('27406E', 'D8A050'))
look('OuterPants31', legs('Puff', '8A2044'), LL('LegHem', '6E1836'))
look('OuterPants32', legs('Plain', '1E8C90'), LL('Knee', '5C6E7A'), LL('LegHem', '5C6E7A'), belt('17747A', SILVER))
look('OuterPants33', legs('Plain', '35415F', 'Leather'), LL('KneePad', '55608A'), UL('SidePocket', '2D3853'), UL('SideFlap', '263048'), LL('LegHem', '263048'), belt('263048', SILVER))
look('OuterPants41', legs('Puff', 'C42E54'), LL('KneePad KneeStrap LegHem', CREAM), W('WaistBelt', 'A02244'), W('WaistBuckle', CREAM))
look('OuterPants42', legs('Plain', '27AE9E'), LL('KneePad KneeStrap LegHem', SILVER), belt('59616E', SILVER))
look('OuterPants43', legs('Plain', '3E5080'), LL('KneePad', STEEL, 'Metal'), LL('KneeRivet', 'D5DDE6', 'Metal'), LL('KneeStrap', '6B5A48'), UL('SidePocket', '374875'), UL('SideFlap', '2F3E66'), LL('LegHem', '2F3E66'), belt('6B5A48', SILVER))
look('OuterPants51', legs('Plain', 'BE143C'), LL('FurLegHem', WHITE), UL('SidePocket', 'A61234'), UL('SideFlap', '920F2C'), UL('SideMark', GOLD), W('WaistBelt', '920F2C'))
look('OuterPants52', legs('Plain', '1EC8E2'), LL('KneePad LegHem', WHITE), LL('KneeStrap', '444A55'), UL('SideStripe', WHITE), belt('444A55', SILVER))
look('OuterPants53', legs('Plain', '304578'), LL('KneePad', GUN, 'Metal'), LL('KneeRivet', 'BCC6D2', 'Metal'), LL('KneeStrap', '59616E'), UL('SidePocket', '59616E'), UL('SideFlap', '4A5361'), UL('SideMark', ORANGE), LL('LegHem', '263862'), belt('59616E', SILVER))
for tier, (warm, warm2, wind, wind2, tough, tough2) in enumerate((
        ('8A6A58', '735646', '7E858F', '5C626B', '6288B8', '8FB0D4'), ('9A6A4C', '80553B', '3EA8A6', '2A8A8A', '3C5C98', '5478B4'),
        ('9A3A54', '7E2A42', '2A9CA4', '5C6E7A', '4A5678', '38425E'), ('B03A5A', '8E2A46', '34B6A6', SILVER, '4A5E92', '38497A'),
        ('CC2A50', 'A01032', '3AD0E6', WHITE, '3C5590', '283C6A')), 1):
    look('Pants%d1' % tier, legs('Plain', warm), LL('LegHem', warm2))
    look('Pants%d2' % tier, legs('Plain', wind), UL('SideStripe', wind2), LL('SideStripe', wind2), LL('LegHem', wind2))
    look('Pants%d3' % tier, legs('Plain', tough), LL('LegHem', tough2), *([UL('SidePocket', tough), UL('SideFlap', tough2)] if tier >= 3 else []))

# 수제 가죽 옷 (성능이 달라도 모양은 하나. 이미 있는 모양만 써서 모델을 다시 가져오지 않아도 됨)
HIDE, HIDE_DARK, HIDE_LIGHT = '9A6238', '6E4226', 'C08A58'
look('Hat90', ushanka(HIDE, CREAM, H('EarStrap', HIDE_DARK), H('Seam', HIDE_DARK), [raw('EarStrap_Head_Buckle', 'C8A060', 'Metal')]))
look('Coat90', T('Blouson', HIDE, 'Leather'), T('FurLapel FurHem', CREAM), T('Belt HandPockets Zip', HIDE_DARK), T('BeltBuckle ZipPull', 'C8A060', 'Metal'), arms('Plain', HIDE, 'Leather'), LA('ArmStrap', HIDE_DARK), LA('FurCuff', CREAM))
look('OuterPants90', legs('Plain', HIDE, 'Leather'), LL('KneePad', HIDE_LIGHT), UL('SidePocket', '845230'), UL('SideFlap', HIDE_DARK), LL('LegHem', HIDE_DARK), belt(HIDE_DARK, 'C8A060'))
HANDMADE = {'Gloves': 'A06A3E', 'Shoes': '7E4E2C'}  # 손발에 칠할 색

# 전설의 동물의 특수 가죽 옷 (Id 의 끝 숫자는 ClothingCatalog 의 LEGENDS 순서. 이미 있는 모양만 써서 모델을 다시 가져오지 않아도 됨)
#   바탕, 바탕의 그늘, 털, 가죽끈, 쇠붙이, 안에 입는 옷, 그 옷의 그늘, 장갑, 신발, 양말
LEGENDS = {
    'YetiHide': ('9CC0DC', '7BA3C4', 'F4FAFF', '3F5F80', 'D6E4EE', '7FA9CB', '5C86AA', '88B2D2', '5A83A8', 'D4E8F6'),
    'PolarBearHide': ('E6DDC8', 'CDC1A6', 'FFFDF6', '6B5442', 'C8A060', 'CFC3A8', 'A99A7C', 'DCD1B8', '8A7058', 'F3EDDD'),
    'RainbowWolfHide': ('A65AD0', '7E3FB0', '62DCD6', '3C3A8C', 'FFD24A', 'E0569A', 'B03A7C', '4E8CF0', '3C3A8C', 'FFB13C'),
    'RedNoseHide': ('8E4A34', '6E3626', 'EBD2A4', '4A2A20', 'F0B83A', 'B02A2E', '861C24', 'A8583C', '4A2A20', 'D8383A'),
}
for i, (main, shade, fur, strap, metal, inner, inner2, *_) in enumerate(LEGENDS.values(), 1):
    look('Hat6%d' % i, ushanka(main, fur, H('EarStrap', strap), H('Seam', shade), [raw('EarStrap_Head_Buckle', metal, 'Metal')]))
    look('Face6%d' % i, H('Mask', main), H('MaskTrim MaskStrap', strap), H('MaskVent', shade))
    look('Neck6%d' % i, T('KnitScarf', fur))
    look('Coat6%d' % i, T('Blouson', main, 'Leather'), T('FurLapel FurHem', fur), T('Belt HandPockets Zip', strap), T('BeltBuckle ZipPull', metal, 'Metal'), arms('Plain', main, 'Leather'), LA('ArmStrap', strap), LA('FurCuff', fur))
    look('Jumper6%d' % i, T('Blouson', shade), T('FurCollar FurHem', fur), arms('Plain', shade), LA('FurCuff', fur))
    look('Shirt6%d' % i, shirt(inner, inner2, metal), pocket(inner, inner2))
    look('OuterPants6%d' % i, legs('Plain', main, 'Leather'), LL('KneePad', fur), UL('SidePocket', shade), UL('SideFlap', strap), LL('LegHem', strap), belt(strap, metal))
    look('Pants6%d' % i, legs('Plain', inner), LL('LegHem', inner2), UL('SidePocket', inner), UL('SideFlap', inner2))

# 장갑·신발·양말은 모델 없이 손발의 색만 바꿈: [등급][종] 의 색
PAINT = {
    'Gloves': (('8A5A50', '35B8A0', 'D8AC60'), ('C03A5C', '2AA0A2', '3C5486'), ('8E2743', '2C98A0', '8A5438'), ('C42E54', '27AE9E', '44568A'), ('C2163E', '1EC8E2', '3A4E82')),
    'Shoes': (('6E4250', '7E9A9C', 'CE9040'), ('B03358', '2FA8D4', '3A5284'), ('962A40', '2FA0AA', '90583A'), ('B82A4A', '27AE9E', '53658F'), ('B01438', '1AB4CE', '46546E')),
    'Socks': (('A86A5C', '9AC4BC', 'B8A684'), ('D0606A', '6CC0D4', '5C76AC'), ('D8945C', '4CB4BC', '7C6250'), ('E8C8A0', '7CD2C6', '6C7EAE'), ('F0D8DC', 'C8F0F6', 'F0B45C')),
}
# 모델을 가져오기 전에 쓰는 네모 모양의 [종][등급] 바탕색과 포인트색
BLOCKS = {'Main': (('B8414A', 'B83058', '8E2743', 'C42E54', 'C2163E'), ('38BC9E', '27A29C', '4CCADA', '27B4A3', '1EC8E2'), ('46639C', '34528A', '36466C', '3E5080', '304578')),
    'Accent': (('6E5344', '8C4440', CREAM, CREAM, WHITE), ('7C7F83', '2E84DA', '6C7C8A', SILVER, WHITE), ('D8AC60', '9A6A48', '7A4630', STEEL, ORANGE))}

def write(path):
    out = ['-- StarterPlayer -> StarterPlayerScripts -> ClothingLooks (ModuleScript)', '-- 로컬 파일: src/client/ClothingLooks.luau', '--',
        '-- tools/make_gear_models.py 가 tools/clothing_designs.py 를 옮겨 적음. 직접 고치지 않음', '-- Looks[옷 Id]: 입힐 모양들 { 모델 이름, 색, 재질(없으면 매끈함) } / Paint[종류][등급][종]: 손발에 칠할 색 / Blocks[종][등급]: 모델이 없을 때의 네모 모양 색 / Legend[특수 가죽]: 특수 가죽 옷이 손발에 칠할 색과, 모델이 없을 때의 바탕색(Main)과 포인트색(Accent) / Handmade[종류]: 수제 가죽 옷이 손발에 칠할 색', '',
        'local ClothingLooks = {}', '', 'ClothingLooks.Looks = {']
    for id in sorted(LOOKS): out.append('\t%s = { %s },' % (id, ', '.join('{ "%s", "%s"%s }' % (n, c, ', "%s"' % m if m else '') for n, c, m in LOOKS[id])))
    grid = lambda rows: '{ %s }' % ', '.join('{ %s }' % ', '.join('"%s"' % c for c in row) for row in rows)
    out += ['} :: { [string]: { { string } } }', '', 'ClothingLooks.Paint = {'] + ['\t%s = %s,' % (k, grid(v)) for k, v in PAINT.items()] + ['} :: { [string]: { { string } } }', '',
        'ClothingLooks.Blocks = {'] + ['\t%s = %s,' % (k, grid(v)) for k, v in BLOCKS.items()] + ['}', '', 'ClothingLooks.Legend = {'] + ['\t%s = { Main = "%s", Accent = "%s", Gloves = "%s", Shoes = "%s", Socks = "%s" },' % (k, v[0], v[2], *v[7:]) for k, v in LEGENDS.items()] + ['} :: { [string]: { [string]: string } }', '', 'ClothingLooks.Handmade = { %s } :: { [string]: string }' % ', '.join('%s = "%s"' % kv for kv in HANDMADE.items()), '', 'return ClothingLooks', '']
    open(path, 'w', encoding='utf-8').write('\n'.join(out))
