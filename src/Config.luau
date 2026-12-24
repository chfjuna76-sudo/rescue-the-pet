--!nonstrict
--[[
	Config.luau
	Letak di Studio: ReplicatedStorage -> ModuleScript bernama "Config"

	Semua angka "tuning" ada di sini. Ubah-ubah sesuka hati lalu tekan Play.
	Tidak ada logika rumit di file ini, aman dimodifikasi pemula.
]]

local Config = {}

-------------------------------------------------
-- PETA
-------------------------------------------------
Config.MapSize         = 400   -- ukuran tanah, stud
Config.PlotCount       = 4     -- jumlah klinik di map
Config.SpawnPointCount = 16    -- titik munculnya hewan
Config.WallHeight      = 12    -- tinggi pagar keliling

-------------------------------------------------
-- BIOME (zona peta)
-- Peta dibagi jadi beberapa cincin. Tiap biome punya warna tanah,
-- dekorasi, dan nama yang tampil di HUD saat pemain masuk.
-- MinRadius/MaxRadius dihitung dari pusat map.
-- Deco = "Tree" (pohon), "Rock" (batu), "DryTree" (pohon kering)
-- Risk = benar kalau zona ini berbahaya (peringatan di HUD)
-------------------------------------------------
Config.Biomes = {
	{
		Key       = "Taman",
		Name      = "TAMAN PUSAT",
		MinRadius = 0,
		MaxRadius = 45,
		Top       = 0.08,
		Color     = Color3.fromRGB(120, 240, 170),
		Ground    = Color3.fromRGB(96, 168, 92),
		Material  = Enum.Material.Grass,
		Leaf      = Color3.fromRGB(70, 170, 80),
		Deco      = "Tree",
		DecoCount = 6,
		Risk      = false,
		Subtitle  = "Area aman untuk pemula",
	},
	{
		Key       = "Padang",
		Name      = "PADANG RUMPUT",
		MinRadius = 45,
		MaxRadius = 78,
		Top       = 0.06,
		Color     = Color3.fromRGB(150, 240, 120),
		Ground    = Color3.fromRGB(120, 190, 95),
		Material  = Enum.Material.Grass,
		Leaf      = Color3.fromRGB(110, 190, 70),
		Deco      = "Tree",
		DecoCount = 10,
		Risk      = false,
		Subtitle  = "Zona aman • Common & Uncommon",
	},
	{
		Key       = "Hutan",
		Name      = "HUTAN LEBAT",
		MinRadius = 78,
		MaxRadius = 106,
		Top       = 0.04,
		Color     = Color3.fromRGB(255, 205, 100),
		Ground    = Color3.fromRGB(62, 128, 74),
		Material  = Enum.Material.Grass,
		Leaf      = Color3.fromRGB(38, 104, 58),
		Deco      = "Tree",
		DecoCount = 20,
		TreeScale = 1.15,
		Trunk     = Color3.fromRGB(88, 64, 48),
		Risk      = true,
		Subtitle  = "Rare & Epic • Rawan dirampas",
	},
	{
		Key       = "Tebing",
		Name      = "TEBING BAHAYA",
		MinRadius = 106,
		MaxRadius = 130,
		Top       = 0.02,
		Color     = Color3.fromRGB(255, 110, 95),
		Ground    = Color3.fromRGB(150, 96, 76),
		Material  = Enum.Material.Ground,
		Leaf      = Color3.fromRGB(150, 105, 70),
		Trunk     = Color3.fromRGB(96, 68, 52),
		Rock      = Color3.fromRGB(146, 108, 96),
		Deco      = "Rock",
		DecoAlt   = "Tree",
		DecoAltChance = 0.35,
		DecoCount = 16,
		TreeScale = 0.85,
		Risk      = true,
		Subtitle  = "Legendary & Mythic • Sangat rawan",
	},
	{
		Key       = "Lembah",
		Name      = "LEMBAH KLINIK",
		MinRadius = 130,
		MaxRadius = 200,
		Top       = 0,
		Color     = Color3.fromRGB(130, 200, 255),
		Ground    = Color3.fromRGB(88, 150, 96),
		Material  = Enum.Material.Grass,
		Leaf      = Color3.fromRGB(86, 150, 96),
		Deco      = "Tree",
		DecoCount = 14,
		Risk      = false,
		Subtitle  = "Lokasi klinik pemain",
	},
}

-- Kios toko fisik di map. Pemain mendekat, tekan prompt, UI toko terbuka.
Config.KioskPosition = Vector3.new(16, 0, -14)
Config.KioskDistance = 11      -- jarak prompt

-------------------------------------------------
-- HEWAN
-------------------------------------------------
Config.PetCount       = 12  -- hewan hidup bersamaan di map
Config.RespawnDelay   = 2   -- detik sebelum hewan baru muncul
Config.PickupDistance = 12  -- jarak maksimal boleh mengambil (validasi server)

-------------------------------------------------
-- BAWA
-------------------------------------------------
Config.BaseCarrySlots = 1   -- slot bawa saat awal main

-------------------------------------------------
-- KLINIK
-------------------------------------------------
Config.BaseHealTime = 3     -- detik untuk menyembuhkan 1 klinik penuh

-------------------------------------------------
-- RARITY
-- Weight = peluang relatif (bukan persen murni).
-- Payout = Cash dasar sebelum bonus upgrade.
-------------------------------------------------
Config.Rarities = {
	{ Name = "Common",    Weight = 50,   Payout = 10,   Mass = 5,  Color = Color3.fromRGB(210, 210, 210) },
	{ Name = "Uncommon",  Weight = 25,   Payout = 25,   Mass = 10, Color = Color3.fromRGB(85, 220, 120) },
	{ Name = "Rare",      Weight = 13,   Payout = 60,   Mass = 16, Color = Color3.fromRGB(80, 150, 255) },
	{ Name = "Epic",      Weight = 7,    Payout = 150,  Mass = 24, Color = Color3.fromRGB(175, 90, 255) },
	{ Name = "Legendary", Weight = 3.5,  Payout = 400,  Mass = 34, Color = Color3.fromRGB(255, 170, 60) },
	{ Name = "Mythic",    Weight = 1.5,  Payout = 1000, Mass = 48, Color = Color3.fromRGB(255, 75, 130) },
}

-- Dari index ini ke atas, seluruh server dapat pengumuman.
Config.AnnounceFromIndex = 5

-------------------------------------------------
-- BOBOT HEWAN (mekanik unik)
-- Semakin jarang hewan, semakin berat -> semakin lambat bergerak
-- saat membawanya. Common = lari kencang, Mythic = jalan tegang
-- sambil dikejar pemain lain.
-- Mass = bobot dalam kg.
-------------------------------------------------
Config.CarrySpeed = {
	Base  = 16,  -- WalkSpeed normal pemain tanpa beban
	PerKg = 0.2, -- pengurangan kecepatan tiap 1 kg
	Min   = 8,   -- kecepatan terlambat (tidak bisa lebih lambat dari ini)
}

Config.Species = { "Dog", "Cat", "Bunny" }

-------------------------------------------------
-- ZONA SPAWN (perbaikan ekonomi)
-- Radius dihitung dari pusat map. Zona jauh = risiko lebih tinggi,
-- hadiah lebih besar. Ini sumber Cash bertingkat yang menandingi
-- harga upgrade eksponensial.
-- Pool = bobot untuk tiap index di Config.Rarities (1 = Common).
-------------------------------------------------
Config.Tiers = {
	{
		Name       = "Zona Aman",
		Color      = Color3.fromRGB(90, 230, 150),
		MinRadius  = 45,
		MaxRadius  = 78,
		Pool       = { 70, 30 },                 -- Common, Uncommon
	},
	{
		Name       = "Zona Menengah",
		Color      = Color3.fromRGB(255, 205, 100),
		MinRadius  = 78,
		MaxRadius  = 106,
		Pool       = { 45, 30, 17, 8 },          -- + Rare, Epic
	},
	{
		Name       = "Zona Berbahaya",
		Color      = Color3.fromRGB(255, 110, 95),
		MinRadius  = 106,
		MaxRadius  = 130,
		Pool       = { 25, 24, 18, 14, 11, 8 },  -- + Legendary, Mythic
	},
}

-------------------------------------------------
-- PENJAGA ZONA (NPC)
-- Penjaga melayang di zona berbahaya. Kalau pemain masuk zonanya
-- sambil membawa hewan, dia mengejar. Kalau ketangkap, hewan
-- dikembalikan ke sarangnya dan pemain kena stun.
-- Kecepatan penjaga berada di antara hewan Uncommon dan Rare,
-- jadi hewan berat (Rare ke atas) hampir pasti bikin ketangkap.
-------------------------------------------------
Config.Guardians = {
	Enabled       = true,
	ZoneKeys      = { "Hutan", "Tebing" }, -- biome yang dijaga
	HomeRadius    = 26,    -- jarak maksimal penjaga dari titik jagaannya
	PatrolSpeed   = 6,     -- kecepatan saat patroli
	ChaseSpeed    = 13.5,  -- kecepatan saat mengejar
	ChaseRange    = 42,    -- jarak mulai mengejar
	CatchDistance = 4.5,   -- jarak dianggap menangkap
	SearchTime    = 7,     -- detik mengejar sebelum menyerah
	StunDuration  = 1.5,   -- stun korban saat hewannya direbut
	CatchCooldown = 6,     -- jeda sebelum penjaga bisa menangkap lagi
	HoverHeight   = 4.2,   -- tinggi melayang di atas tanah
}

-------------------------------------------------
-- MEKANIK RAMPAS
-------------------------------------------------
Config.SnatchDistance      = 11  -- jarak maksimal untuk merampas
Config.SnatchCooldown      = 5   -- detik antar rampasan per pelaku
Config.SnatchMaxPerMinute  = 3   -- batas rampasan per menit (anti-grief)
Config.NewbieProtectDays   = 7   -- akun baru tidak bisa dirampas
Config.SnatchStunDuration  = 1.2 -- detik korban terdiam setelah dirampas

-------------------------------------------------
-- REWARD HARIAN
-------------------------------------------------
Config.DailyReward = 200 -- Cash yang diberikan setiap hari (per akun)

-------------------------------------------------
-- UPGRADE
-- Harga = floor( BaseCost * Step ^ levelSaatIni )
-------------------------------------------------
Config.Upgrades = {
	{
		Key       = "HealSpeed",
		Name      = "Kecepatan Sembuh",
		Desc      = "Hewan disembuhkan lebih cepat",
		BaseCost  = 50,
		Step      = 1.6,
		MaxLevel  = 10,
	},
	{
		Key       = "Payout",
		Name      = "Bonus Uang",
		Desc      = "Dapat lebih banyak Cash per hewan",
		BaseCost  = 75,
		Step      = 1.7,
		MaxLevel  = 10,
	},
	{
		Key       = "CarrySlots",
		Name      = "Slot Bawa",
		Desc      = "Bawa lebih banyak hewan sekaligus",
		BaseCost  = 250,
		Step      = 3.0,
		MaxLevel  = 3,
	},
}

-------------------------------------------------
-- DATA
-------------------------------------------------
Config.DataStoreName = "PetRescue_v1"
Config.AutoSaveEvery = 120 -- detik

-------------------------------------------------
-- FUNGSI BANTUAN
-------------------------------------------------

--- Gulung rarity acak sesuai bobot pool.
-- @param pool table|nil bobot per index rarity; kalau nil, pakai bobot dasar
-- @return table rarity, number index
function Config.GetRarity(pool)
	if type(pool) ~= "table" or #pool == 0 then
		pool = {}
		for _, r in ipairs(Config.Rarities) do
			table.insert(pool, r.Weight)
		end
	end

	local total = 0
	for _, weight in ipairs(pool) do
		total += weight
	end

	local roll = math.random() * total
	local acc = 0
	for index, weight in ipairs(pool) do
		acc += weight
		if roll <= acc then
			return Config.Rarities[index], index
		end
	end

	-- fallback kalau floating point nyangkut di ujung
	return Config.Rarities[#pool], #pool
end

--- Biome untuk sebuah jarak (dari pusat map).
-- Dipakai saat membangun peta dan saat menentukan zona pemain di HUD.
function Config.GetZone(radius)
	for _, biome in ipairs(Config.Biomes) do
		if radius >= biome.MinRadius and radius < biome.MaxRadius then
			return biome
		end
	end
	-- fallback: biome terluar
	return Config.Biomes[#Config.Biomes]
end

--- Tinggi permukaan tanah pada jarak tertentu (menangani biome bertingkat).
function Config.GetGroundHeight(radius)
	local biome = Config.GetZone(radius)
	return biome and biome.Top or 0
end

--- Index zona spawn (tier) untuk jarak tertentu. Sama logikanya dengan buildMap.
function Config.GetTierIndex(radius)
	local tierIndex = 1
	for index, tierDef in ipairs(Config.Tiers) do
		if radius >= tierDef.MinRadius and radius <= tierDef.MaxRadius then
			tierIndex = index
		end
	end
	return tierIndex
end

--- Harga upgrade untuk level berikutnya.
function Config.GetUpgradeCost(def, currentLevel)
	return math.floor(def.BaseCost * (def.Step ^ currentLevel))
end

--- Cari definisi upgrade lewat Key-nya.
function Config.FindUpgrade(key)
	for _, def in ipairs(Config.Upgrades) do
		if def.Key == key then
			return def
		end
	end
	return nil
end

return Config
