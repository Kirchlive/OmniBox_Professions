local D = OmniBoxProfessions.DB
D.specBranches = {
    BLACKSMITHING={{A={5283,"Grumnus Steelshaper",1455,50.2,42.6},H={5301,"Okothos Ironrager",1454,79.8,23.8},id=9788,items={7937,4,7936,2,7935,1},level=40,name="Armorsmith",quest="The Art of the Armorsmith",skill=225},{A={5284,"Ironus Coldsteel",1455,49.8,45},H={5302,"Borgosh Corebender",1454,79.6,23.6},id=9787,items={3853,4,3855,4,7941,2,7945,2},level=40,name="Weaponsmith",quest="The Way of the Weaponsmith",skill=225},{both={5307,"Seril Scourgebane",1452,61.2,37.2},dungeon=true,id=17039,items={13350,1},level=50,name="Master Swordsmith",parent=9787,quest="Corruption",skill=250},{both={5305,"Lilith the Lithe",1452,61.2,37.2},dungeon=true,id=17040,items={13351,1},level=50,name="Master Hammersmith",parent=9787,quest="Sweet Serenity",skill=250},{both={5306,"Kilram",1452,61.2,37},dungeon=true,id=17041,items={13352,1},level=50,name="Master Axesmith",parent=9787,quest="Snakestone of the Shadow Huntress",skill=250}},
    ENGINEERING={{A={3641,"Tinkmaster Overspark",1455,69.8,50.2,3640},H={3643,"Oglethorpe Obnoticus",1434,28.2,76.2,3642},id=20219,items={10559,6,4407,1,4392,2},level=30,name="Gnomish Engineering",quest="Show Your Work",skill=200},{both={3639,"Nixx Sprocketspring",1446,54.4,27.2,3638},id=20222,items={4394,20,10507,20,4384,5},level=30,name="Goblin Engineering",quest="Show Your Work",skill=200}},
    LEATHERWORKING={{A={5141,"Peter Galen",1447,37.4,65.4},H={5145,"Thorkaf Dragoneye",1418,62.6,57.4},id=10656,items={8203,2,8204,2,8165,10},level=40,name="Dragonscale Leatherworking",skill=225},{A={5144,"Sarah Tanner",1427,63.6,76},H={5146,"Brumn Winterhoof",1417,28.2,45},id=10658,items={7077,2,7079,2,7075,2,7081,2},level=40,name="Elemental Leatherworking",skill=225},{A={5143,"Caryssia Moonhunter",1444,89.4,46.5,2853},H={5148,"Se'Jib",1434,36.6,34.2,2860},id=10660,items={8211,1,8214,1},level=40,name="Tribal Leatherworking",skill=225}},
}

function D:GetSpecialization(spell)
    local entry = self.recipes[spell]
    if not entry then return nil end
    return entry.sp or (not (self.patterns and self.patterns[spell]) and self.specializations and self.specializations[spell] or nil)
end
