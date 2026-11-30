-- Project RPG Expanded v0.9.3, original 216-node circular coordinates; Vanguard real effects.
-- Uses original Project RPG skill points; 12 Vanguard nodes, 12 Survivalist nodes, 12 Shadow nodes, 180 TEST nodes.
local R={ NODES={}, ORDER={}, CLASSES={}, HYBRIDS={}, RINGS={} }
R.CLASSES['VG']='VANGUARD'
R.CLASSES['MK']='MARKSMAN'
R.CLASSES['SH']='SHADOW'
R.CLASSES['TC']='TACTICIAN'
R.CLASSES['MD']='MEDIC'
R.CLASSES['SV']='SURVIVALIST'
R.CLASSES['EN']='ENGINEER'
R.CLASSES['SC']='SCAVENGER'
R.HYBRIDS['ST']={name='SHOCK TROOPER',a='VG',b='MK'}
R.HYBRIDS['GS']={name='GHOSTSHOT',a='MK',b='SH'}
R.HYBRIDS['RC']={name='RECON COMMANDER',a='SH',b='TC'}
R.HYBRIDS['CM']={name='COMBAT MEDIC',a='TC',b='MD'}
R.HYBRIDS['WM']={name='WILDERNESS MEDIC',a='MD',b='SV'}
R.HYBRIDS['FE']={name='FRONTIER ENGINEER',a='SV',b='EN'}
R.HYBRIDS['SW']={name='SCRAPWRIGHT',a='EN',b='SC'}
R.HYBRIDS['MR']={name='MARAUDER',a='SC',b='VG'}
R.NODES['PRPGE_VG_01']={id='PRPGE_VG_01',parents={'Start'},x=0,y=110,kind='class',stage=1,label='Vanguard I',image='PRPGE_VG_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_VG_01'
R.NODES['PRPGE_VG_02']={id='PRPGE_VG_02',parents={'PRPGE_VG_01'},x=0,y=220,kind='class',stage=2,label='Vanguard II',image='PRPGE_VG_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_VG_02'
R.NODES['PRPGE_VG_03']={id='PRPGE_VG_03',parents={'PRPGE_VG_02'},x=0,y=330,kind='class',stage=3,label='Vanguard III',image='PRPGE_VG_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_VG_03'
R.NODES['PRPGE_VG_04']={id='PRPGE_VG_04',parents={'PRPGE_VG_03'},x=0,y=440,kind='class',stage=4,label='Vanguard IV',image='PRPGE_VG_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_VG_04'
R.NODES['PRPGE_VG_05']={id='PRPGE_VG_05',parents={'PRPGE_VG_04'},x=0,y=550,kind='class',stage=5,label='Vanguard V',image='PRPGE_VG_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_VG_05'
R.NODES['PRPGE_VG_06']={id='PRPGE_VG_06',parents={'PRPGE_VG_05'},x=0,y=660,kind='class',stage=6,label='VANGUARD',image='PRPGE_VG_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_VG_06'
R.NODES['PRPGE_VG_07']={id='PRPGE_VG_07',parents={'PRPGE_VG_06'},x=0,y=770,kind='class',stage=7,label='Vanguard VII',image='PRPGE_VG_07.png'}
R.ORDER[#R.ORDER+1]='PRPGE_VG_07'
R.NODES['PRPGE_VG_08']={id='PRPGE_VG_08',parents={'PRPGE_VG_07'},x=0,y=880,kind='class',stage=8,label='Vanguard VIII',image='PRPGE_VG_08.png'}
R.ORDER[#R.ORDER+1]='PRPGE_VG_08'
R.NODES['PRPGE_VG_09']={id='PRPGE_VG_09',parents={'PRPGE_VG_08'},x=0,y=990,kind='class',stage=9,label='Vanguard IX',image='PRPGE_VG_09.png'}
R.ORDER[#R.ORDER+1]='PRPGE_VG_09'
R.NODES['PRPGE_VG_10']={id='PRPGE_VG_10',parents={'PRPGE_VG_09'},x=0,y=1100,kind='class',stage=10,label='Vanguard X',image='PRPGE_VG_10.png'}
R.ORDER[#R.ORDER+1]='PRPGE_VG_10'
R.NODES['PRPGE_VG_11']={id='PRPGE_VG_11',parents={'PRPGE_VG_10'},x=0,y=1210,kind='class',stage=11,label='Vanguard XI',image='PRPGE_VG_11.png'}
R.ORDER[#R.ORDER+1]='PRPGE_VG_11'
R.NODES['PRPGE_VG_12']={id='PRPGE_VG_12',parents={'PRPGE_VG_11'},x=0,y=1320,kind='class',stage=12,label='VANGUARD',image='PRPGE_VG_12.png'}
R.ORDER[#R.ORDER+1]='PRPGE_VG_12'
R.NODES['PRPGE_MK_01']={id='PRPGE_MK_01',parents={'Start'},x=78,y=78,kind='class',stage=1,label='MARKSMAN',image='PRPGE_MK_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MK_01'
R.NODES['PRPGE_MK_02']={id='PRPGE_MK_02',parents={'PRPGE_MK_01'},x=156,y=156,kind='class',stage=2,label='MARKSMAN',image='PRPGE_MK_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MK_02'
R.NODES['PRPGE_MK_03']={id='PRPGE_MK_03',parents={'PRPGE_MK_02'},x=233,y=233,kind='class',stage=3,label='MARKSMAN',image='PRPGE_MK_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MK_03'
R.NODES['PRPGE_MK_04']={id='PRPGE_MK_04',parents={'PRPGE_MK_03'},x=311,y=311,kind='class',stage=4,label='MARKSMAN',image='PRPGE_MK_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MK_04'
R.NODES['PRPGE_MK_05']={id='PRPGE_MK_05',parents={'PRPGE_MK_04'},x=389,y=389,kind='class',stage=5,label='MARKSMAN',image='PRPGE_MK_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MK_05'
R.NODES['PRPGE_MK_06']={id='PRPGE_MK_06',parents={'PRPGE_MK_05'},x=467,y=467,kind='class',stage=6,label='MARKSMAN',image='PRPGE_MK_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MK_06'
R.NODES['PRPGE_MK_07']={id='PRPGE_MK_07',parents={'PRPGE_MK_06'},x=544,y=544,kind='class',stage=7,label='MARKSMAN',image='PRPGE_MK_07.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MK_07'
R.NODES['PRPGE_MK_08']={id='PRPGE_MK_08',parents={'PRPGE_MK_07'},x=622,y=622,kind='class',stage=8,label='MARKSMAN',image='PRPGE_MK_08.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MK_08'
R.NODES['PRPGE_MK_09']={id='PRPGE_MK_09',parents={'PRPGE_MK_08'},x=700,y=700,kind='class',stage=9,label='MARKSMAN',image='PRPGE_MK_09.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MK_09'
R.NODES['PRPGE_MK_10']={id='PRPGE_MK_10',parents={'PRPGE_MK_09'},x=778,y=778,kind='class',stage=10,label='MARKSMAN',image='PRPGE_MK_10.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MK_10'
R.NODES['PRPGE_MK_11']={id='PRPGE_MK_11',parents={'PRPGE_MK_10'},x=856,y=856,kind='class',stage=11,label='MARKSMAN',image='PRPGE_MK_11.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MK_11'
R.NODES['PRPGE_MK_12']={id='PRPGE_MK_12',parents={'PRPGE_MK_11'},x=933,y=933,kind='class',stage=12,label='MARKSMAN',image='PRPGE_MK_12.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MK_12'
R.NODES['PRPGE_SH_01']={id='PRPGE_SH_01',parents={'Start'},x=110,y=0,kind='class',stage=1,label='SHADOW',image='PRPGE_SH_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SH_01'
R.NODES['PRPGE_SH_02']={id='PRPGE_SH_02',parents={'PRPGE_SH_01'},x=220,y=0,kind='class',stage=2,label='SHADOW',image='PRPGE_SH_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SH_02'
R.NODES['PRPGE_SH_03']={id='PRPGE_SH_03',parents={'PRPGE_SH_02'},x=330,y=0,kind='class',stage=3,label='SHADOW',image='PRPGE_SH_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SH_03'
R.NODES['PRPGE_SH_04']={id='PRPGE_SH_04',parents={'PRPGE_SH_03'},x=440,y=0,kind='class',stage=4,label='SHADOW',image='PRPGE_SH_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SH_04'
R.NODES['PRPGE_SH_05']={id='PRPGE_SH_05',parents={'PRPGE_SH_04'},x=550,y=0,kind='class',stage=5,label='SHADOW',image='PRPGE_SH_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SH_05'
R.NODES['PRPGE_SH_06']={id='PRPGE_SH_06',parents={'PRPGE_SH_05'},x=660,y=0,kind='class',stage=6,label='SHADOW',image='PRPGE_SH_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SH_06'
R.NODES['PRPGE_SH_07']={id='PRPGE_SH_07',parents={'PRPGE_SH_06'},x=770,y=0,kind='class',stage=7,label='SHADOW',image='PRPGE_SH_07.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SH_07'
R.NODES['PRPGE_SH_08']={id='PRPGE_SH_08',parents={'PRPGE_SH_07'},x=880,y=0,kind='class',stage=8,label='SHADOW',image='PRPGE_SH_08.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SH_08'
R.NODES['PRPGE_SH_09']={id='PRPGE_SH_09',parents={'PRPGE_SH_08'},x=990,y=0,kind='class',stage=9,label='SHADOW',image='PRPGE_SH_09.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SH_09'
R.NODES['PRPGE_SH_10']={id='PRPGE_SH_10',parents={'PRPGE_SH_09'},x=1100,y=0,kind='class',stage=10,label='SHADOW',image='PRPGE_SH_10.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SH_10'
R.NODES['PRPGE_SH_11']={id='PRPGE_SH_11',parents={'PRPGE_SH_10'},x=1210,y=0,kind='class',stage=11,label='SHADOW',image='PRPGE_SH_11.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SH_11'
R.NODES['PRPGE_SH_12']={id='PRPGE_SH_12',parents={'PRPGE_SH_11'},x=1320,y=0,kind='class',stage=12,label='SHADOW',image='PRPGE_SH_12.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SH_12'
R.NODES['PRPGE_TC_01']={id='PRPGE_TC_01',parents={'Start'},x=78,y=-78,kind='class',stage=1,label='Tactician I',image='PRPGE_TC_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_TC_01'
R.NODES['PRPGE_TC_02']={id='PRPGE_TC_02',parents={'PRPGE_TC_01'},x=156,y=-156,kind='class',stage=2,label='Tactician II',image='PRPGE_TC_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_TC_02'
R.NODES['PRPGE_TC_03']={id='PRPGE_TC_03',parents={'PRPGE_TC_02'},x=233,y=-233,kind='class',stage=3,label='Tactician III',image='PRPGE_TC_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_TC_03'
R.NODES['PRPGE_TC_04']={id='PRPGE_TC_04',parents={'PRPGE_TC_03'},x=311,y=-311,kind='class',stage=4,label='Tactician IV',image='PRPGE_TC_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_TC_04'
R.NODES['PRPGE_TC_05']={id='PRPGE_TC_05',parents={'PRPGE_TC_04'},x=389,y=-389,kind='class',stage=5,label='Tactician V',image='PRPGE_TC_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_TC_05'
R.NODES['PRPGE_TC_06']={id='PRPGE_TC_06',parents={'PRPGE_TC_05'},x=467,y=-467,kind='class',stage=6,label='Tactician VI',image='PRPGE_TC_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_TC_06'
R.NODES['PRPGE_TC_07']={id='PRPGE_TC_07',parents={'PRPGE_TC_06'},x=544,y=-544,kind='class',stage=7,label='Tactician VII',image='PRPGE_TC_07.png'}
R.ORDER[#R.ORDER+1]='PRPGE_TC_07'
R.NODES['PRPGE_TC_08']={id='PRPGE_TC_08',parents={'PRPGE_TC_07'},x=622,y=-622,kind='class',stage=8,label='Tactician VIII',image='PRPGE_TC_08.png'}
R.ORDER[#R.ORDER+1]='PRPGE_TC_08'
R.NODES['PRPGE_TC_09']={id='PRPGE_TC_09',parents={'PRPGE_TC_08'},x=700,y=-700,kind='class',stage=9,label='Tactician IX',image='PRPGE_TC_09.png'}
R.ORDER[#R.ORDER+1]='PRPGE_TC_09'
R.NODES['PRPGE_TC_10']={id='PRPGE_TC_10',parents={'PRPGE_TC_09'},x=778,y=-778,kind='class',stage=10,label='Tactician X',image='PRPGE_TC_10.png'}
R.ORDER[#R.ORDER+1]='PRPGE_TC_10'
R.NODES['PRPGE_TC_11']={id='PRPGE_TC_11',parents={'PRPGE_TC_10'},x=856,y=-856,kind='class',stage=11,label='Tactician XI',image='PRPGE_TC_11.png'}
R.ORDER[#R.ORDER+1]='PRPGE_TC_11'
R.NODES['PRPGE_TC_12']={id='PRPGE_TC_12',parents={'PRPGE_TC_11'},x=933,y=-933,kind='class',stage=12,label='Tactician XII',image='PRPGE_TC_12.png'}
R.ORDER[#R.ORDER+1]='PRPGE_TC_12'
R.NODES['PRPGE_MD_01']={id='PRPGE_MD_01',parents={'Start'},x=0,y=-110,kind='class',stage=1,label='MEDIC',image='PRPGE_MD_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MD_01'
R.NODES['PRPGE_MD_02']={id='PRPGE_MD_02',parents={'PRPGE_MD_01'},x=0,y=-220,kind='class',stage=2,label='MEDIC',image='PRPGE_MD_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MD_02'
R.NODES['PRPGE_MD_03']={id='PRPGE_MD_03',parents={'PRPGE_MD_02'},x=0,y=-330,kind='class',stage=3,label='MEDIC',image='PRPGE_MD_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MD_03'
R.NODES['PRPGE_MD_04']={id='PRPGE_MD_04',parents={'PRPGE_MD_03'},x=0,y=-440,kind='class',stage=4,label='MEDIC',image='PRPGE_MD_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MD_04'
R.NODES['PRPGE_MD_05']={id='PRPGE_MD_05',parents={'PRPGE_MD_04'},x=0,y=-550,kind='class',stage=5,label='MEDIC',image='PRPGE_MD_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MD_05'
R.NODES['PRPGE_MD_06']={id='PRPGE_MD_06',parents={'PRPGE_MD_05'},x=0,y=-660,kind='class',stage=6,label='MEDIC',image='PRPGE_MD_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MD_06'
R.NODES['PRPGE_MD_07']={id='PRPGE_MD_07',parents={'PRPGE_MD_06'},x=0,y=-770,kind='class',stage=7,label='MEDIC',image='PRPGE_MD_07.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MD_07'
R.NODES['PRPGE_MD_08']={id='PRPGE_MD_08',parents={'PRPGE_MD_07'},x=0,y=-880,kind='class',stage=8,label='MEDIC',image='PRPGE_MD_08.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MD_08'
R.NODES['PRPGE_MD_09']={id='PRPGE_MD_09',parents={'PRPGE_MD_08'},x=0,y=-990,kind='class',stage=9,label='MEDIC',image='PRPGE_MD_09.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MD_09'
R.NODES['PRPGE_MD_10']={id='PRPGE_MD_10',parents={'PRPGE_MD_09'},x=0,y=-1100,kind='class',stage=10,label='MEDIC',image='PRPGE_MD_10.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MD_10'
R.NODES['PRPGE_MD_11']={id='PRPGE_MD_11',parents={'PRPGE_MD_10'},x=0,y=-1210,kind='class',stage=11,label='MEDIC',image='PRPGE_MD_11.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MD_11'
R.NODES['PRPGE_MD_12']={id='PRPGE_MD_12',parents={'PRPGE_MD_11'},x=0,y=-1320,kind='class',stage=12,label='MEDIC',image='PRPGE_MD_12.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MD_12'
R.NODES['PRPGE_SV_01']={id='PRPGE_SV_01',parents={'Start'},x=-78,y=-78,kind='class',stage=1,label='SURVIVALIST',image='PRPGE_SV_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SV_01'
R.NODES['PRPGE_SV_02']={id='PRPGE_SV_02',parents={'PRPGE_SV_01'},x=-156,y=-156,kind='class',stage=2,label='SURVIVALIST',image='PRPGE_SV_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SV_02'
R.NODES['PRPGE_SV_03']={id='PRPGE_SV_03',parents={'PRPGE_SV_02'},x=-233,y=-233,kind='class',stage=3,label='SURVIVALIST',image='PRPGE_SV_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SV_03'
R.NODES['PRPGE_SV_04']={id='PRPGE_SV_04',parents={'PRPGE_SV_03'},x=-311,y=-311,kind='class',stage=4,label='SURVIVALIST',image='PRPGE_SV_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SV_04'
R.NODES['PRPGE_SV_05']={id='PRPGE_SV_05',parents={'PRPGE_SV_04'},x=-389,y=-389,kind='class',stage=5,label='SURVIVALIST',image='PRPGE_SV_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SV_05'
R.NODES['PRPGE_SV_06']={id='PRPGE_SV_06',parents={'PRPGE_SV_05'},x=-467,y=-467,kind='class',stage=6,label='SURVIVALIST',image='PRPGE_SV_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SV_06'
R.NODES['PRPGE_SV_07']={id='PRPGE_SV_07',parents={'PRPGE_SV_06'},x=-544,y=-544,kind='class',stage=7,label='SURVIVALIST',image='PRPGE_SV_07.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SV_07'
R.NODES['PRPGE_SV_08']={id='PRPGE_SV_08',parents={'PRPGE_SV_07'},x=-622,y=-622,kind='class',stage=8,label='SURVIVALIST',image='PRPGE_SV_08.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SV_08'
R.NODES['PRPGE_SV_09']={id='PRPGE_SV_09',parents={'PRPGE_SV_08'},x=-700,y=-700,kind='class',stage=9,label='SURVIVALIST',image='PRPGE_SV_09.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SV_09'
R.NODES['PRPGE_SV_10']={id='PRPGE_SV_10',parents={'PRPGE_SV_09'},x=-778,y=-778,kind='class',stage=10,label='SURVIVALIST',image='PRPGE_SV_10.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SV_10'
R.NODES['PRPGE_SV_11']={id='PRPGE_SV_11',parents={'PRPGE_SV_10'},x=-856,y=-856,kind='class',stage=11,label='SURVIVALIST',image='PRPGE_SV_11.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SV_11'
R.NODES['PRPGE_SV_12']={id='PRPGE_SV_12',parents={'PRPGE_SV_11'},x=-933,y=-933,kind='class',stage=12,label='SURVIVALIST',image='PRPGE_SV_12.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SV_12'
R.NODES['PRPGE_EN_01']={id='PRPGE_EN_01',parents={'Start'},x=-110,y=0,kind='class',stage=1,label='ENGINEER',image='PRPGE_EN_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_EN_01'
R.NODES['PRPGE_EN_02']={id='PRPGE_EN_02',parents={'PRPGE_EN_01'},x=-220,y=0,kind='class',stage=2,label='ENGINEER',image='PRPGE_EN_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_EN_02'
R.NODES['PRPGE_EN_03']={id='PRPGE_EN_03',parents={'PRPGE_EN_02'},x=-330,y=0,kind='class',stage=3,label='ENGINEER',image='PRPGE_EN_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_EN_03'
R.NODES['PRPGE_EN_04']={id='PRPGE_EN_04',parents={'PRPGE_EN_03'},x=-440,y=0,kind='class',stage=4,label='ENGINEER',image='PRPGE_EN_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_EN_04'
R.NODES['PRPGE_EN_05']={id='PRPGE_EN_05',parents={'PRPGE_EN_04'},x=-550,y=0,kind='class',stage=5,label='ENGINEER',image='PRPGE_EN_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_EN_05'
R.NODES['PRPGE_EN_06']={id='PRPGE_EN_06',parents={'PRPGE_EN_05'},x=-660,y=0,kind='class',stage=6,label='ENGINEER',image='PRPGE_EN_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_EN_06'
R.NODES['PRPGE_EN_07']={id='PRPGE_EN_07',parents={'PRPGE_EN_06'},x=-770,y=0,kind='class',stage=7,label='ENGINEER',image='PRPGE_EN_07.png'}
R.ORDER[#R.ORDER+1]='PRPGE_EN_07'
R.NODES['PRPGE_EN_08']={id='PRPGE_EN_08',parents={'PRPGE_EN_07'},x=-880,y=0,kind='class',stage=8,label='ENGINEER',image='PRPGE_EN_08.png'}
R.ORDER[#R.ORDER+1]='PRPGE_EN_08'
R.NODES['PRPGE_EN_09']={id='PRPGE_EN_09',parents={'PRPGE_EN_08'},x=-990,y=0,kind='class',stage=9,label='ENGINEER',image='PRPGE_EN_09.png'}
R.ORDER[#R.ORDER+1]='PRPGE_EN_09'
R.NODES['PRPGE_EN_10']={id='PRPGE_EN_10',parents={'PRPGE_EN_09'},x=-1100,y=0,kind='class',stage=10,label='ENGINEER',image='PRPGE_EN_10.png'}
R.ORDER[#R.ORDER+1]='PRPGE_EN_10'
R.NODES['PRPGE_EN_11']={id='PRPGE_EN_11',parents={'PRPGE_EN_10'},x=-1210,y=0,kind='class',stage=11,label='ENGINEER',image='PRPGE_EN_11.png'}
R.ORDER[#R.ORDER+1]='PRPGE_EN_11'
R.NODES['PRPGE_EN_12']={id='PRPGE_EN_12',parents={'PRPGE_EN_11'},x=-1320,y=0,kind='class',stage=12,label='ENGINEER',image='PRPGE_EN_12.png'}
R.ORDER[#R.ORDER+1]='PRPGE_EN_12'
R.NODES['PRPGE_SC_01']={id='PRPGE_SC_01',parents={'Start'},x=-78,y=78,kind='class',stage=1,label='SCAVENGER',image='PRPGE_SC_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SC_01'
R.NODES['PRPGE_SC_02']={id='PRPGE_SC_02',parents={'PRPGE_SC_01'},x=-156,y=156,kind='class',stage=2,label='SCAVENGER',image='PRPGE_SC_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SC_02'
R.NODES['PRPGE_SC_03']={id='PRPGE_SC_03',parents={'PRPGE_SC_02'},x=-233,y=233,kind='class',stage=3,label='SCAVENGER',image='PRPGE_SC_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SC_03'
R.NODES['PRPGE_SC_04']={id='PRPGE_SC_04',parents={'PRPGE_SC_03'},x=-311,y=311,kind='class',stage=4,label='SCAVENGER',image='PRPGE_SC_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SC_04'
R.NODES['PRPGE_SC_05']={id='PRPGE_SC_05',parents={'PRPGE_SC_04'},x=-389,y=389,kind='class',stage=5,label='SCAVENGER',image='PRPGE_SC_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SC_05'
R.NODES['PRPGE_SC_06']={id='PRPGE_SC_06',parents={'PRPGE_SC_05'},x=-467,y=467,kind='class',stage=6,label='SCAVENGER',image='PRPGE_SC_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SC_06'
R.NODES['PRPGE_SC_07']={id='PRPGE_SC_07',parents={'PRPGE_SC_06'},x=-544,y=544,kind='class',stage=7,label='SCAVENGER',image='PRPGE_SC_07.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SC_07'
R.NODES['PRPGE_SC_08']={id='PRPGE_SC_08',parents={'PRPGE_SC_07'},x=-622,y=622,kind='class',stage=8,label='SCAVENGER',image='PRPGE_SC_08.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SC_08'
R.NODES['PRPGE_SC_09']={id='PRPGE_SC_09',parents={'PRPGE_SC_08'},x=-700,y=700,kind='class',stage=9,label='SCAVENGER',image='PRPGE_SC_09.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SC_09'
R.NODES['PRPGE_SC_10']={id='PRPGE_SC_10',parents={'PRPGE_SC_09'},x=-778,y=778,kind='class',stage=10,label='SCAVENGER',image='PRPGE_SC_10.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SC_10'
R.NODES['PRPGE_SC_11']={id='PRPGE_SC_11',parents={'PRPGE_SC_10'},x=-856,y=856,kind='class',stage=11,label='SCAVENGER',image='PRPGE_SC_11.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SC_11'
R.NODES['PRPGE_SC_12']={id='PRPGE_SC_12',parents={'PRPGE_SC_11'},x=-933,y=933,kind='class',stage=12,label='SCAVENGER',image='PRPGE_SC_12.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SC_12'
R.RINGS[1]={stage=3,between=1}
R.NODES['PRPGE_R1_VG_MK_01']={id='PRPGE_R1_VG_MK_01',parents={'PRPGE_VG_03','PRPGE_MK_03'},x=126,y=305,kind='ring',ring=1,stage=3,label='VANGUARD + MARKSMAN',image='PRPGE_R1_VG_MK_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R1_VG_MK_01'
R.NODES['PRPGE_R1_MK_SH_01']={id='PRPGE_R1_MK_SH_01',parents={'PRPGE_MK_03','PRPGE_SH_03'},x=305,y=126,kind='ring',ring=1,stage=3,label='MARKSMAN + SHADOW',image='PRPGE_R1_MK_SH_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R1_MK_SH_01'
R.NODES['PRPGE_R1_SH_TC_01']={id='PRPGE_R1_SH_TC_01',parents={'PRPGE_SH_03','PRPGE_TC_03'},x=305,y=-126,kind='ring',ring=1,stage=3,label='SHADOW + TACTICIAN',image='PRPGE_R1_SH_TC_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R1_SH_TC_01'
R.NODES['PRPGE_R1_TC_MD_01']={id='PRPGE_R1_TC_MD_01',parents={'PRPGE_TC_03','PRPGE_MD_03'},x=126,y=-305,kind='ring',ring=1,stage=3,label='TACTICIAN + MEDIC',image='PRPGE_R1_TC_MD_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R1_TC_MD_01'
R.NODES['PRPGE_R1_MD_SV_01']={id='PRPGE_R1_MD_SV_01',parents={'PRPGE_MD_03','PRPGE_SV_03'},x=-126,y=-305,kind='ring',ring=1,stage=3,label='MEDIC + SURVIVALIST',image='PRPGE_R1_MD_SV_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R1_MD_SV_01'
R.NODES['PRPGE_R1_SV_EN_01']={id='PRPGE_R1_SV_EN_01',parents={'PRPGE_SV_03','PRPGE_EN_03'},x=-305,y=-126,kind='ring',ring=1,stage=3,label='SURVIVALIST + ENGINEER',image='PRPGE_R1_SV_EN_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R1_SV_EN_01'
R.NODES['PRPGE_R1_EN_SC_01']={id='PRPGE_R1_EN_SC_01',parents={'PRPGE_EN_03','PRPGE_SC_03'},x=-305,y=126,kind='ring',ring=1,stage=3,label='ENGINEER + SCAVENGER',image='PRPGE_R1_EN_SC_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R1_EN_SC_01'
R.NODES['PRPGE_R1_SC_VG_01']={id='PRPGE_R1_SC_VG_01',parents={'PRPGE_SC_03','PRPGE_VG_03'},x=-126,y=305,kind='ring',ring=1,stage=3,label='SCAVENGER + VANGUARD',image='PRPGE_R1_SC_VG_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R1_SC_VG_01'
R.RINGS[2]={stage=6,between=3}
R.NODES['PRPGE_R2_VG_MK_01']={id='PRPGE_R2_VG_MK_01',parents={'PRPGE_VG_06','PRPGE_MK_06'},x=129,y=647,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_VG_MK_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_VG_MK_01'
R.NODES['PRPGE_R2_VG_MK_02']={id='PRPGE_R2_VG_MK_02',parents={'PRPGE_R2_VG_MK_01'},x=253,y=610,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_VG_MK_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_VG_MK_02'
R.NODES['PRPGE_R2_VG_MK_03']={id='PRPGE_R2_VG_MK_03',parents={'PRPGE_R2_VG_MK_02'},x=367,y=549,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_VG_MK_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_VG_MK_03'
R.NODES['PRPGE_R2_MK_SH_01']={id='PRPGE_R2_MK_SH_01',parents={'PRPGE_MK_06','PRPGE_SH_06'},x=549,y=367,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_MK_SH_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_MK_SH_01'
R.NODES['PRPGE_R2_MK_SH_02']={id='PRPGE_R2_MK_SH_02',parents={'PRPGE_R2_MK_SH_01'},x=610,y=253,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_MK_SH_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_MK_SH_02'
R.NODES['PRPGE_R2_MK_SH_03']={id='PRPGE_R2_MK_SH_03',parents={'PRPGE_R2_MK_SH_02'},x=647,y=129,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_MK_SH_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_MK_SH_03'
R.NODES['PRPGE_R2_SH_TC_01']={id='PRPGE_R2_SH_TC_01',parents={'PRPGE_SH_06','PRPGE_TC_06'},x=647,y=-129,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_SH_TC_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_SH_TC_01'
R.NODES['PRPGE_R2_SH_TC_02']={id='PRPGE_R2_SH_TC_02',parents={'PRPGE_R2_SH_TC_01'},x=610,y=-253,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_SH_TC_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_SH_TC_02'
R.NODES['PRPGE_R2_SH_TC_03']={id='PRPGE_R2_SH_TC_03',parents={'PRPGE_R2_SH_TC_02'},x=549,y=-367,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_SH_TC_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_SH_TC_03'
R.NODES['PRPGE_R2_TC_MD_01']={id='PRPGE_R2_TC_MD_01',parents={'PRPGE_TC_06','PRPGE_MD_06'},x=367,y=-549,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_TC_MD_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_TC_MD_01'
R.NODES['PRPGE_R2_TC_MD_02']={id='PRPGE_R2_TC_MD_02',parents={'PRPGE_R2_TC_MD_01'},x=253,y=-610,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_TC_MD_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_TC_MD_02'
R.NODES['PRPGE_R2_TC_MD_03']={id='PRPGE_R2_TC_MD_03',parents={'PRPGE_R2_TC_MD_02'},x=129,y=-647,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_TC_MD_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_TC_MD_03'
R.NODES['PRPGE_R2_MD_SV_01']={id='PRPGE_R2_MD_SV_01',parents={'PRPGE_MD_06','PRPGE_SV_06'},x=-129,y=-647,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_MD_SV_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_MD_SV_01'
R.NODES['PRPGE_R2_MD_SV_02']={id='PRPGE_R2_MD_SV_02',parents={'PRPGE_R2_MD_SV_01'},x=-253,y=-610,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_MD_SV_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_MD_SV_02'
R.NODES['PRPGE_R2_MD_SV_03']={id='PRPGE_R2_MD_SV_03',parents={'PRPGE_R2_MD_SV_02'},x=-367,y=-549,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_MD_SV_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_MD_SV_03'
R.NODES['PRPGE_R2_SV_EN_01']={id='PRPGE_R2_SV_EN_01',parents={'PRPGE_SV_06','PRPGE_EN_06'},x=-549,y=-367,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_SV_EN_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_SV_EN_01'
R.NODES['PRPGE_R2_SV_EN_02']={id='PRPGE_R2_SV_EN_02',parents={'PRPGE_R2_SV_EN_01'},x=-610,y=-253,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_SV_EN_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_SV_EN_02'
R.NODES['PRPGE_R2_SV_EN_03']={id='PRPGE_R2_SV_EN_03',parents={'PRPGE_R2_SV_EN_02'},x=-647,y=-129,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_SV_EN_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_SV_EN_03'
R.NODES['PRPGE_R2_EN_SC_01']={id='PRPGE_R2_EN_SC_01',parents={'PRPGE_EN_06','PRPGE_SC_06'},x=-647,y=129,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_EN_SC_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_EN_SC_01'
R.NODES['PRPGE_R2_EN_SC_02']={id='PRPGE_R2_EN_SC_02',parents={'PRPGE_R2_EN_SC_01'},x=-610,y=253,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_EN_SC_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_EN_SC_02'
R.NODES['PRPGE_R2_EN_SC_03']={id='PRPGE_R2_EN_SC_03',parents={'PRPGE_R2_EN_SC_02'},x=-549,y=367,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_EN_SC_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_EN_SC_03'
R.NODES['PRPGE_R2_SC_VG_01']={id='PRPGE_R2_SC_VG_01',parents={'PRPGE_SC_06','PRPGE_VG_06'},x=-367,y=549,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_SC_VG_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_SC_VG_01'
R.NODES['PRPGE_R2_SC_VG_02']={id='PRPGE_R2_SC_VG_02',parents={'PRPGE_R2_SC_VG_01'},x=-253,y=610,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_SC_VG_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_SC_VG_02'
R.NODES['PRPGE_R2_SC_VG_03']={id='PRPGE_R2_SC_VG_03',parents={'PRPGE_R2_SC_VG_02'},x=-129,y=647,kind='ring',ring=2,stage=6,label='TEST',image='PRPGE_R2_SC_VG_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R2_SC_VG_03'
R.RINGS[3]={stage=9,between=5}
R.NODES['PRPGE_R3_VG_MK_01']={id='PRPGE_R3_VG_MK_01',parents={'PRPGE_VG_09','PRPGE_MK_09'},x=129,y=982,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_VG_MK_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_VG_MK_01'
R.NODES['PRPGE_R3_VG_MK_02']={id='PRPGE_R3_VG_MK_02',parents={'PRPGE_R3_VG_MK_01'},x=256,y=956,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_VG_MK_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_VG_MK_02'
R.NODES['PRPGE_R3_VG_MK_03']={id='PRPGE_R3_VG_MK_03',parents={'PRPGE_R3_VG_MK_02'},x=379,y=915,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_VG_MK_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_VG_MK_03'
R.NODES['PRPGE_R3_VG_MK_04']={id='PRPGE_R3_VG_MK_04',parents={'PRPGE_R3_VG_MK_03'},x=495,y=857,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_VG_MK_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_VG_MK_04'
R.NODES['PRPGE_R3_VG_MK_05']={id='PRPGE_R3_VG_MK_05',parents={'PRPGE_R3_VG_MK_04'},x=603,y=785,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_VG_MK_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_VG_MK_05'
R.NODES['PRPGE_R3_MK_SH_01']={id='PRPGE_R3_MK_SH_01',parents={'PRPGE_MK_09','PRPGE_SH_09'},x=785,y=603,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_MK_SH_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_MK_SH_01'
R.NODES['PRPGE_R3_MK_SH_02']={id='PRPGE_R3_MK_SH_02',parents={'PRPGE_R3_MK_SH_01'},x=857,y=495,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_MK_SH_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_MK_SH_02'
R.NODES['PRPGE_R3_MK_SH_03']={id='PRPGE_R3_MK_SH_03',parents={'PRPGE_R3_MK_SH_02'},x=915,y=379,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_MK_SH_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_MK_SH_03'
R.NODES['PRPGE_R3_MK_SH_04']={id='PRPGE_R3_MK_SH_04',parents={'PRPGE_R3_MK_SH_03'},x=956,y=256,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_MK_SH_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_MK_SH_04'
R.NODES['PRPGE_R3_MK_SH_05']={id='PRPGE_R3_MK_SH_05',parents={'PRPGE_R3_MK_SH_04'},x=982,y=129,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_MK_SH_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_MK_SH_05'
R.NODES['PRPGE_R3_SH_TC_01']={id='PRPGE_R3_SH_TC_01',parents={'PRPGE_SH_09','PRPGE_TC_09'},x=982,y=-129,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_SH_TC_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_SH_TC_01'
R.NODES['PRPGE_R3_SH_TC_02']={id='PRPGE_R3_SH_TC_02',parents={'PRPGE_R3_SH_TC_01'},x=956,y=-256,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_SH_TC_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_SH_TC_02'
R.NODES['PRPGE_R3_SH_TC_03']={id='PRPGE_R3_SH_TC_03',parents={'PRPGE_R3_SH_TC_02'},x=915,y=-379,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_SH_TC_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_SH_TC_03'
R.NODES['PRPGE_R3_SH_TC_04']={id='PRPGE_R3_SH_TC_04',parents={'PRPGE_R3_SH_TC_03'},x=857,y=-495,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_SH_TC_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_SH_TC_04'
R.NODES['PRPGE_R3_SH_TC_05']={id='PRPGE_R3_SH_TC_05',parents={'PRPGE_R3_SH_TC_04'},x=785,y=-603,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_SH_TC_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_SH_TC_05'
R.NODES['PRPGE_R3_TC_MD_01']={id='PRPGE_R3_TC_MD_01',parents={'PRPGE_TC_09','PRPGE_MD_09'},x=603,y=-785,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_TC_MD_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_TC_MD_01'
R.NODES['PRPGE_R3_TC_MD_02']={id='PRPGE_R3_TC_MD_02',parents={'PRPGE_R3_TC_MD_01'},x=495,y=-857,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_TC_MD_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_TC_MD_02'
R.NODES['PRPGE_R3_TC_MD_03']={id='PRPGE_R3_TC_MD_03',parents={'PRPGE_R3_TC_MD_02'},x=379,y=-915,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_TC_MD_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_TC_MD_03'
R.NODES['PRPGE_R3_TC_MD_04']={id='PRPGE_R3_TC_MD_04',parents={'PRPGE_R3_TC_MD_03'},x=256,y=-956,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_TC_MD_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_TC_MD_04'
R.NODES['PRPGE_R3_TC_MD_05']={id='PRPGE_R3_TC_MD_05',parents={'PRPGE_R3_TC_MD_04'},x=129,y=-982,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_TC_MD_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_TC_MD_05'
R.NODES['PRPGE_R3_MD_SV_01']={id='PRPGE_R3_MD_SV_01',parents={'PRPGE_MD_09','PRPGE_SV_09'},x=-129,y=-982,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_MD_SV_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_MD_SV_01'
R.NODES['PRPGE_R3_MD_SV_02']={id='PRPGE_R3_MD_SV_02',parents={'PRPGE_R3_MD_SV_01'},x=-256,y=-956,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_MD_SV_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_MD_SV_02'
R.NODES['PRPGE_R3_MD_SV_03']={id='PRPGE_R3_MD_SV_03',parents={'PRPGE_R3_MD_SV_02'},x=-379,y=-915,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_MD_SV_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_MD_SV_03'
R.NODES['PRPGE_R3_MD_SV_04']={id='PRPGE_R3_MD_SV_04',parents={'PRPGE_R3_MD_SV_03'},x=-495,y=-857,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_MD_SV_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_MD_SV_04'
R.NODES['PRPGE_R3_MD_SV_05']={id='PRPGE_R3_MD_SV_05',parents={'PRPGE_R3_MD_SV_04'},x=-603,y=-785,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_MD_SV_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_MD_SV_05'
R.NODES['PRPGE_R3_SV_EN_01']={id='PRPGE_R3_SV_EN_01',parents={'PRPGE_SV_09','PRPGE_EN_09'},x=-785,y=-603,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_SV_EN_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_SV_EN_01'
R.NODES['PRPGE_R3_SV_EN_02']={id='PRPGE_R3_SV_EN_02',parents={'PRPGE_R3_SV_EN_01'},x=-857,y=-495,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_SV_EN_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_SV_EN_02'
R.NODES['PRPGE_R3_SV_EN_03']={id='PRPGE_R3_SV_EN_03',parents={'PRPGE_R3_SV_EN_02'},x=-915,y=-379,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_SV_EN_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_SV_EN_03'
R.NODES['PRPGE_R3_SV_EN_04']={id='PRPGE_R3_SV_EN_04',parents={'PRPGE_R3_SV_EN_03'},x=-956,y=-256,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_SV_EN_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_SV_EN_04'
R.NODES['PRPGE_R3_SV_EN_05']={id='PRPGE_R3_SV_EN_05',parents={'PRPGE_R3_SV_EN_04'},x=-982,y=-129,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_SV_EN_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_SV_EN_05'
R.NODES['PRPGE_R3_EN_SC_01']={id='PRPGE_R3_EN_SC_01',parents={'PRPGE_EN_09','PRPGE_SC_09'},x=-982,y=129,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_EN_SC_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_EN_SC_01'
R.NODES['PRPGE_R3_EN_SC_02']={id='PRPGE_R3_EN_SC_02',parents={'PRPGE_R3_EN_SC_01'},x=-956,y=256,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_EN_SC_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_EN_SC_02'
R.NODES['PRPGE_R3_EN_SC_03']={id='PRPGE_R3_EN_SC_03',parents={'PRPGE_R3_EN_SC_02'},x=-915,y=379,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_EN_SC_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_EN_SC_03'
R.NODES['PRPGE_R3_EN_SC_04']={id='PRPGE_R3_EN_SC_04',parents={'PRPGE_R3_EN_SC_03'},x=-857,y=495,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_EN_SC_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_EN_SC_04'
R.NODES['PRPGE_R3_EN_SC_05']={id='PRPGE_R3_EN_SC_05',parents={'PRPGE_R3_EN_SC_04'},x=-785,y=603,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_EN_SC_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_EN_SC_05'
R.NODES['PRPGE_R3_SC_VG_01']={id='PRPGE_R3_SC_VG_01',parents={'PRPGE_SC_09','PRPGE_VG_09'},x=-603,y=785,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_SC_VG_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_SC_VG_01'
R.NODES['PRPGE_R3_SC_VG_02']={id='PRPGE_R3_SC_VG_02',parents={'PRPGE_R3_SC_VG_01'},x=-495,y=857,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_SC_VG_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_SC_VG_02'
R.NODES['PRPGE_R3_SC_VG_03']={id='PRPGE_R3_SC_VG_03',parents={'PRPGE_R3_SC_VG_02'},x=-379,y=915,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_SC_VG_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_SC_VG_03'
R.NODES['PRPGE_R3_SC_VG_04']={id='PRPGE_R3_SC_VG_04',parents={'PRPGE_R3_SC_VG_03'},x=-256,y=956,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_SC_VG_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_SC_VG_04'
R.NODES['PRPGE_R3_SC_VG_05']={id='PRPGE_R3_SC_VG_05',parents={'PRPGE_R3_SC_VG_04'},x=-129,y=982,kind='ring',ring=3,stage=9,label='TEST',image='PRPGE_R3_SC_VG_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_R3_SC_VG_05'
R.NODES['PRPGE_ST_HY_01']={id='PRPGE_ST_HY_01',parents={'PRPGE_VG_12','PRPGE_MK_12'},x=540,y=1303,kind='hybrid',stage=1,label='SHOCK TROOPER',image='PRPGE_ST_HY_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_ST_HY_01'
R.NODES['PRPGE_ST_HY_02']={id='PRPGE_ST_HY_02',parents={'PRPGE_ST_HY_01'},x=576,y=1390,kind='hybrid',stage=2,label='SHOCK TROOPER',image='PRPGE_ST_HY_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_ST_HY_02'
R.NODES['PRPGE_ST_HY_03']={id='PRPGE_ST_HY_03',parents={'PRPGE_ST_HY_02'},x=612,y=1478,kind='hybrid',stage=3,label='SHOCK TROOPER',image='PRPGE_ST_HY_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_ST_HY_03'
R.NODES['PRPGE_ST_HY_04']={id='PRPGE_ST_HY_04',parents={'PRPGE_ST_HY_03'},x=649,y=1566,kind='hybrid',stage=4,label='SHOCK TROOPER',image='PRPGE_ST_HY_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_ST_HY_04'
R.NODES['PRPGE_ST_HY_05']={id='PRPGE_ST_HY_05',parents={'PRPGE_ST_HY_04'},x=685,y=1654,kind='hybrid',stage=5,label='SHOCK TROOPER',image='PRPGE_ST_HY_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_ST_HY_05'
R.NODES['PRPGE_ST_HY_06']={id='PRPGE_ST_HY_06',parents={'PRPGE_ST_HY_05'},x=721,y=1742,kind='hybrid',stage=6,label='SHOCK TROOPER',image='PRPGE_ST_HY_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_ST_HY_06'
R.NODES['PRPGE_GS_HY_01']={id='PRPGE_GS_HY_01',parents={'PRPGE_MK_12','PRPGE_SH_12'},x=1303,y=540,kind='hybrid',stage=1,label='GHOSTSHOT',image='PRPGE_GS_HY_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_GS_HY_01'
R.NODES['PRPGE_GS_HY_02']={id='PRPGE_GS_HY_02',parents={'PRPGE_GS_HY_01'},x=1390,y=576,kind='hybrid',stage=2,label='GHOSTSHOT',image='PRPGE_GS_HY_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_GS_HY_02'
R.NODES['PRPGE_GS_HY_03']={id='PRPGE_GS_HY_03',parents={'PRPGE_GS_HY_02'},x=1478,y=612,kind='hybrid',stage=3,label='GHOSTSHOT',image='PRPGE_GS_HY_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_GS_HY_03'
R.NODES['PRPGE_GS_HY_04']={id='PRPGE_GS_HY_04',parents={'PRPGE_GS_HY_03'},x=1566,y=649,kind='hybrid',stage=4,label='GHOSTSHOT',image='PRPGE_GS_HY_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_GS_HY_04'
R.NODES['PRPGE_GS_HY_05']={id='PRPGE_GS_HY_05',parents={'PRPGE_GS_HY_04'},x=1654,y=685,kind='hybrid',stage=5,label='GHOSTSHOT',image='PRPGE_GS_HY_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_GS_HY_05'
R.NODES['PRPGE_GS_HY_06']={id='PRPGE_GS_HY_06',parents={'PRPGE_GS_HY_05'},x=1742,y=721,kind='hybrid',stage=6,label='GHOSTSHOT',image='PRPGE_GS_HY_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_GS_HY_06'
R.NODES['PRPGE_RC_HY_01']={id='PRPGE_RC_HY_01',parents={'PRPGE_SH_12','PRPGE_TC_12'},x=1303,y=-540,kind='hybrid',stage=1,label='RECON COMMANDER',image='PRPGE_RC_HY_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_RC_HY_01'
R.NODES['PRPGE_RC_HY_02']={id='PRPGE_RC_HY_02',parents={'PRPGE_RC_HY_01'},x=1390,y=-576,kind='hybrid',stage=2,label='RECON COMMANDER',image='PRPGE_RC_HY_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_RC_HY_02'
R.NODES['PRPGE_RC_HY_03']={id='PRPGE_RC_HY_03',parents={'PRPGE_RC_HY_02'},x=1478,y=-612,kind='hybrid',stage=3,label='RECON COMMANDER',image='PRPGE_RC_HY_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_RC_HY_03'
R.NODES['PRPGE_RC_HY_04']={id='PRPGE_RC_HY_04',parents={'PRPGE_RC_HY_03'},x=1566,y=-649,kind='hybrid',stage=4,label='RECON COMMANDER',image='PRPGE_RC_HY_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_RC_HY_04'
R.NODES['PRPGE_RC_HY_05']={id='PRPGE_RC_HY_05',parents={'PRPGE_RC_HY_04'},x=1654,y=-685,kind='hybrid',stage=5,label='RECON COMMANDER',image='PRPGE_RC_HY_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_RC_HY_05'
R.NODES['PRPGE_RC_HY_06']={id='PRPGE_RC_HY_06',parents={'PRPGE_RC_HY_05'},x=1742,y=-721,kind='hybrid',stage=6,label='RECON COMMANDER',image='PRPGE_RC_HY_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_RC_HY_06'
R.NODES['PRPGE_CM_HY_01']={id='PRPGE_CM_HY_01',parents={'PRPGE_TC_12','PRPGE_MD_12'},x=540,y=-1303,kind='hybrid',stage=1,label='COMBAT MEDIC',image='PRPGE_CM_HY_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_CM_HY_01'
R.NODES['PRPGE_CM_HY_02']={id='PRPGE_CM_HY_02',parents={'PRPGE_CM_HY_01'},x=576,y=-1390,kind='hybrid',stage=2,label='COMBAT MEDIC',image='PRPGE_CM_HY_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_CM_HY_02'
R.NODES['PRPGE_CM_HY_03']={id='PRPGE_CM_HY_03',parents={'PRPGE_CM_HY_02'},x=612,y=-1478,kind='hybrid',stage=3,label='COMBAT MEDIC',image='PRPGE_CM_HY_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_CM_HY_03'
R.NODES['PRPGE_CM_HY_04']={id='PRPGE_CM_HY_04',parents={'PRPGE_CM_HY_03'},x=649,y=-1566,kind='hybrid',stage=4,label='COMBAT MEDIC',image='PRPGE_CM_HY_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_CM_HY_04'
R.NODES['PRPGE_CM_HY_05']={id='PRPGE_CM_HY_05',parents={'PRPGE_CM_HY_04'},x=685,y=-1654,kind='hybrid',stage=5,label='COMBAT MEDIC',image='PRPGE_CM_HY_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_CM_HY_05'
R.NODES['PRPGE_CM_HY_06']={id='PRPGE_CM_HY_06',parents={'PRPGE_CM_HY_05'},x=721,y=-1742,kind='hybrid',stage=6,label='COMBAT MEDIC',image='PRPGE_CM_HY_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_CM_HY_06'
R.NODES['PRPGE_WM_HY_01']={id='PRPGE_WM_HY_01',parents={'PRPGE_MD_12','PRPGE_SV_12'},x=-540,y=-1303,kind='hybrid',stage=1,label='WILDERNESS MEDIC',image='PRPGE_WM_HY_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_WM_HY_01'
R.NODES['PRPGE_WM_HY_02']={id='PRPGE_WM_HY_02',parents={'PRPGE_WM_HY_01'},x=-576,y=-1390,kind='hybrid',stage=2,label='WILDERNESS MEDIC',image='PRPGE_WM_HY_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_WM_HY_02'
R.NODES['PRPGE_WM_HY_03']={id='PRPGE_WM_HY_03',parents={'PRPGE_WM_HY_02'},x=-612,y=-1478,kind='hybrid',stage=3,label='WILDERNESS MEDIC',image='PRPGE_WM_HY_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_WM_HY_03'
R.NODES['PRPGE_WM_HY_04']={id='PRPGE_WM_HY_04',parents={'PRPGE_WM_HY_03'},x=-649,y=-1566,kind='hybrid',stage=4,label='WILDERNESS MEDIC',image='PRPGE_WM_HY_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_WM_HY_04'
R.NODES['PRPGE_WM_HY_05']={id='PRPGE_WM_HY_05',parents={'PRPGE_WM_HY_04'},x=-685,y=-1654,kind='hybrid',stage=5,label='WILDERNESS MEDIC',image='PRPGE_WM_HY_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_WM_HY_05'
R.NODES['PRPGE_WM_HY_06']={id='PRPGE_WM_HY_06',parents={'PRPGE_WM_HY_05'},x=-721,y=-1742,kind='hybrid',stage=6,label='WILDERNESS MEDIC',image='PRPGE_WM_HY_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_WM_HY_06'
R.NODES['PRPGE_FE_HY_01']={id='PRPGE_FE_HY_01',parents={'PRPGE_SV_12','PRPGE_EN_12'},x=-1303,y=-540,kind='hybrid',stage=1,label='FRONTIER ENGINEER',image='PRPGE_FE_HY_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_FE_HY_01'
R.NODES['PRPGE_FE_HY_02']={id='PRPGE_FE_HY_02',parents={'PRPGE_FE_HY_01'},x=-1390,y=-576,kind='hybrid',stage=2,label='FRONTIER ENGINEER',image='PRPGE_FE_HY_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_FE_HY_02'
R.NODES['PRPGE_FE_HY_03']={id='PRPGE_FE_HY_03',parents={'PRPGE_FE_HY_02'},x=-1478,y=-612,kind='hybrid',stage=3,label='FRONTIER ENGINEER',image='PRPGE_FE_HY_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_FE_HY_03'
R.NODES['PRPGE_FE_HY_04']={id='PRPGE_FE_HY_04',parents={'PRPGE_FE_HY_03'},x=-1566,y=-649,kind='hybrid',stage=4,label='FRONTIER ENGINEER',image='PRPGE_FE_HY_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_FE_HY_04'
R.NODES['PRPGE_FE_HY_05']={id='PRPGE_FE_HY_05',parents={'PRPGE_FE_HY_04'},x=-1654,y=-685,kind='hybrid',stage=5,label='FRONTIER ENGINEER',image='PRPGE_FE_HY_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_FE_HY_05'
R.NODES['PRPGE_FE_HY_06']={id='PRPGE_FE_HY_06',parents={'PRPGE_FE_HY_05'},x=-1742,y=-721,kind='hybrid',stage=6,label='FRONTIER ENGINEER',image='PRPGE_FE_HY_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_FE_HY_06'
R.NODES['PRPGE_SW_HY_01']={id='PRPGE_SW_HY_01',parents={'PRPGE_EN_12','PRPGE_SC_12'},x=-1303,y=540,kind='hybrid',stage=1,label='SCRAPWRIGHT',image='PRPGE_SW_HY_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SW_HY_01'
R.NODES['PRPGE_SW_HY_02']={id='PRPGE_SW_HY_02',parents={'PRPGE_SW_HY_01'},x=-1390,y=576,kind='hybrid',stage=2,label='SCRAPWRIGHT',image='PRPGE_SW_HY_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SW_HY_02'
R.NODES['PRPGE_SW_HY_03']={id='PRPGE_SW_HY_03',parents={'PRPGE_SW_HY_02'},x=-1478,y=612,kind='hybrid',stage=3,label='SCRAPWRIGHT',image='PRPGE_SW_HY_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SW_HY_03'
R.NODES['PRPGE_SW_HY_04']={id='PRPGE_SW_HY_04',parents={'PRPGE_SW_HY_03'},x=-1566,y=649,kind='hybrid',stage=4,label='SCRAPWRIGHT',image='PRPGE_SW_HY_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SW_HY_04'
R.NODES['PRPGE_SW_HY_05']={id='PRPGE_SW_HY_05',parents={'PRPGE_SW_HY_04'},x=-1654,y=685,kind='hybrid',stage=5,label='SCRAPWRIGHT',image='PRPGE_SW_HY_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SW_HY_05'
R.NODES['PRPGE_SW_HY_06']={id='PRPGE_SW_HY_06',parents={'PRPGE_SW_HY_05'},x=-1742,y=721,kind='hybrid',stage=6,label='SCRAPWRIGHT',image='PRPGE_SW_HY_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_SW_HY_06'
R.NODES['PRPGE_MR_HY_01']={id='PRPGE_MR_HY_01',parents={'PRPGE_SC_12','PRPGE_VG_12'},x=-540,y=1303,kind='hybrid',stage=1,label='MARAUDER',image='PRPGE_MR_HY_01.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MR_HY_01'
R.NODES['PRPGE_MR_HY_02']={id='PRPGE_MR_HY_02',parents={'PRPGE_MR_HY_01'},x=-576,y=1390,kind='hybrid',stage=2,label='MARAUDER',image='PRPGE_MR_HY_02.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MR_HY_02'
R.NODES['PRPGE_MR_HY_03']={id='PRPGE_MR_HY_03',parents={'PRPGE_MR_HY_02'},x=-612,y=1478,kind='hybrid',stage=3,label='MARAUDER',image='PRPGE_MR_HY_03.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MR_HY_03'
R.NODES['PRPGE_MR_HY_04']={id='PRPGE_MR_HY_04',parents={'PRPGE_MR_HY_03'},x=-649,y=1566,kind='hybrid',stage=4,label='MARAUDER',image='PRPGE_MR_HY_04.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MR_HY_04'
R.NODES['PRPGE_MR_HY_05']={id='PRPGE_MR_HY_05',parents={'PRPGE_MR_HY_04'},x=-685,y=1654,kind='hybrid',stage=5,label='MARAUDER',image='PRPGE_MR_HY_05.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MR_HY_05'
R.NODES['PRPGE_MR_HY_06']={id='PRPGE_MR_HY_06',parents={'PRPGE_MR_HY_05'},x=-721,y=1742,kind='hybrid',stage=6,label='MARAUDER',image='PRPGE_MR_HY_06.png'}
R.ORDER[#R.ORDER+1]='PRPGE_MR_HY_06'

-- v0.9.3: Circular connector gates are bidirectional OR paths (Kahlua wraparound fixed).
-- An ordinary ring node opens from EITHER adjacent purchased neighbor.
-- At the two ends of a sector, those neighbors are the matching class nodes.
-- Class nodes at the ring junctions likewise open from the original class
-- progression OR from the immediately adjacent ring connector node.
-- Hybrid entry requirements are intentionally unchanged: BOTH class finals.
local classOrder={'VG','MK','SH','TC','MD','SV','EN','SC'}
local rings={{number=1,stage=3,count=1},{number=2,stage=6,count=3},{number=3,stage=9,count=5}}
local function classId(class,stage)
    return string.format('PRPGE_%s_%02d',class,stage)
end
local function ringId(ring,a,b,index)
    return string.format('PRPGE_R%d_%s_%s_%02d',ring,a,b,index)
end
for _,layer in ipairs(rings) do
    for i=1,#classOrder do
        local a=classOrder[i]
        local b=classOrder[i % #classOrder + 1]
        for k=1,layer.count do
            local id=ringId(layer.number,a,b,k)
            local node=assert(R.NODES[id], 'Missing ring node: '..id)
            local options={}
            if k==1 then
                options[#options+1]=classId(a,layer.stage)
            else
                options[#options+1]=ringId(layer.number,a,b,k-1)
            end
            if k==layer.count then
                options[#options+1]=classId(b,layer.stage)
            else
                options[#options+1]=ringId(layer.number,a,b,k+1)
            end
            node.parents=nil
            node.anyParents=options
        end
    end
    -- Enable entry into the other class after crossing the circle.
    for i=1,#classOrder do
        local curr=classOrder[i]
        -- Kahlua's negative % is Java-like: (-1) % 8 evaluates to -1.
        -- Never use (i-2) % #classOrder here; it produces index 0 at i=1.
        local prev=classOrder[i == 1 and #classOrder or (i-1)]
        local nextClass=classOrder[i % #classOrder + 1]
        assert(prev and curr and nextClass,
            '[PRPGE] Invalid ring class neighbor at '..tostring(i))
        local id=classId(curr,layer.stage)
        local node=assert(R.NODES[id], 'Missing class junction: '..id)
        node.parents=nil
        node.anyParents={
            classId(curr,layer.stage-1),
            ringId(layer.number,prev,curr,layer.count),
            ringId(layer.number,curr,nextClass,1),
        }
    end
end

function R.IsOurs(id)
    return type(id)=='string' and R.NODES[id]~=nil
end
function R.AvailableSP(state)
    state=state or {}
    return (tonumber(state.skillPoints) or 0)-(tonumber(state.spentPoints) or 0)-(tonumber(state.geneSpentPoints) or 0)
end
function R.CanUnlock(id,unlocked,availableSP,level)
    if not require('PRPGE_Settings').PurchaseAllowed(id) then return false end
    local node=R.NODES[id]
    if not node or node.kind=='prestige' or type(unlocked)~='table' then return false end
    if unlocked[id] or (tonumber(availableSP) or 0)<1 then return false end
    if node.kind=='feature' and not unlocked['PRPGE_'..node.track..'_HY_06'] then return false end
    -- AND: all required nodes must already be purchased (hybrids).
    for _,parent in ipairs(node.parents or {}) do
        if parent~='Start' and not unlocked[parent] then return false end
    end
    -- OR: at least one adjacent purchased node is enough (circular rings).
    if node.anyParents then
        local reached=false
        for _,parent in ipairs(node.anyParents) do
            if parent=='Start' or unlocked[parent] then
                reached=true
                break
            end
        end
        if not reached then return false end
    end
    return true
end
return R
