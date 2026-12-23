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
Config.TreeCount       = 18    -- jumlah pohon
Config.WallHeight      = 12    -- tinggi pagar keliling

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
	{ Name = "Common",    Weight = 50,   Payout = 10,   Color = Color3.fromRGB(210, 210, 210) },
	{ Name = "Uncommon",  Weight = 25,   Payout = 25,   Color = Color3.fromRGB(85, 220, 120) },
	{ Name = "Rare",      Weight = 13,   Payout = 60,   Color = Color3.fromRGB(80, 150, 255) },
	{ Name = "Epic",      Weight = 7,    Payout = 150,  Color = Color3.fromRGB(175, 90, 255) },
	{ Name = "Legendary", Weight = 3.5,  Payout = 400,  Color = Color3.fromRGB(255, 170, 60) },
	{ Name = "Mythic",    Weight = 1.5,  Payout = 1000, Color = Color3.fromRGB(255, 75, 130) },
}

-- Dari index ini ke atas, seluruh server dapat pengumuman.
Config.AnnounceFromIndex = 5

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
