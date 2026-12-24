--!nonstrict
--[[
	GameServer.luau
	Letak di Studio: ServerScriptService -> Script bernama "GameServer"

	Membangun peta, hewan, sistem bawa, klinik, uang, dan simpan data.
	Semua otoritas ada di server: klien hanya mengirim niat, tidak pernah angka.
]]

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService  = game:GetService("DataStoreService")
local Lighting          = game:GetService("Lighting")
local RunService        = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

-------------------------------------------------
-- 1. REMOTES
-------------------------------------------------
local remotesFolder = Instance.new("Folder")
remotesFolder.Name = "Remotes"
remotesFolder.Parent = ReplicatedStorage

local notifyEvent = Instance.new("RemoteEvent")
notifyEvent.Name = "Notify"
notifyEvent.Parent = remotesFolder

local buyFunction = Instance.new("RemoteFunction")
buyFunction.Name = "BuyUpgrade"
buyFunction.Parent = remotesFolder

local snatchEvent = Instance.new("RemoteEvent")
snatchEvent.Name = "Snatch"
snatchEvent.Parent = remotesFolder

local snatchFx = Instance.new("RemoteEvent")
snatchFx.Name = "SnatchFx"
snatchFx.Parent = remotesFolder

-- kios di map memberi tahu klien supaya panel toko terbuka
local shopOpenEvent = Instance.new("RemoteEvent")
shopOpenEvent.Name = "ShopOpen"
shopOpenEvent.Parent = remotesFolder

-------------------------------------------------
-- 2. STATE
-------------------------------------------------
local playerData    = {}  -- [Player] = { Cash, Rescued, Upgrades }
local carriedBy     = {}  -- [Player] = { Model, ... }
local healing       = {}  -- [Player] = true
local healingPets   = {}  -- [Player] = { Model, ... }
local playerPlot    = {}  -- [Player] = index plot
local nextPlotIndex = 0

local snatchCooldown = {} -- [Player] = os.clock() saat terakhir merampas
local snatchHistory  = {} -- [Player] = { os.time(), ... } untuk batas per menit

local activePets  = {}  -- [Model] = spawnPointPart
local spawnPoints = {}
local plots       = {}  -- [index] = { Base, DropZone, OwnerLabel, StatusLabel, Color }

local petRig    = {} -- [Model] = data animasi idle (bernafas, angguk, ekor)
local stunUntil = {} -- [Player] = os.clock() sampai kapan stun rampasan

-- diisi fungsi lengkapnya di bagian helper
local applyCarrySpeed

-- dideklarasi di sini karena dipakai loop Heartbeat yang ada di atasnya
local startHeal

-------------------------------------------------
-- 3. HELPER
-------------------------------------------------
local function notify(player, message, kind)
	if player and player.Parent then
		notifyEvent:FireClient(player, message, kind or "info")
	end
end

local function getLevel(player, key)
	local d = playerData[player]
	if not d then return 0 end
	return d.Upgrades[key] or 0
end

local function getCarrySlots(player)
	return Config.BaseCarrySlots + getLevel(player, "CarrySlots")
end

local function getHealTime(player)
	local level = getLevel(player, "HealSpeed")
	return math.max(1, Config.BaseHealTime / (1 + 0.20 * level))
end

local function updateCarryAttrs(player)
	local list = carriedBy[player]
	player:SetAttribute("Carrying", list and #list or 0)
	player:SetAttribute("CarryMax", getCarrySlots(player))

	if applyCarrySpeed then
		applyCarrySpeed(player)
	end
end

--- Kecepatan jalan mengikuti bobot total hewan yang sedang dibawa.
-- Rarity lebih langka = lebih berat = lebih lambat. Mekanik khas game ini.
applyCarrySpeed = function(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then return end

	-- pemain yang sedang stun tidak boleh kecepatannya diubah
	if (stunUntil[player] or 0) > os.clock() then return end

	local list = carriedBy[player]
	local mass = 0
	if list then
		for _, model in ipairs(list) do
			if model.Parent then
				mass += model:GetAttribute("Mass") or 0
			end
		end
	end

	local speed = Config.CarrySpeed.Base
	if mass > 0 then
		speed = math.max(
			Config.CarrySpeed.Min,
			Config.CarrySpeed.Base - mass * Config.CarrySpeed.PerKg
		)
	end

	humanoid.WalkSpeed = speed
	player:SetAttribute("CarryMass", mass)
	player:SetAttribute("CarrySpeed", speed)
end

--- Apakah posisi berada di atas zona klinik.
-- Hanya diuji pada sumbu X/Z supaya tidak bergantung pada tinggi karakter.
local function isInsideFootprint(plot, position)
	local rel = plot.Base:PointToObjectSpace(position)
	return math.abs(rel.X) <= 7 and math.abs(rel.Z) <= 7
end

local function addCash(player, amount)
	local d = playerData[player]
	if not d then return end
	d.Cash += amount
	player:SetAttribute("Cash", d.Cash)
	if d.Leaderstats then
		d.Leaderstats.Cash.Value = math.floor(d.Cash)
	end
end

-------------------------------------------------
-- 4. DATASTORE
-------------------------------------------------
local store = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		warn("[PetRescue] DataStore tidak tersedia: " .. tostring(result))
	end
end

local function dataKey(player)
	return "P_" .. player.UserId
end

local function defaultData()
	return {
		Cash = 0,
		Rescued = 0,
		LastDaily = 0,
		Upgrades = { HealSpeed = 0, Payout = 0, CarrySlots = 0 },
	}
end

local function loadData(player)
	local data = defaultData()

	if store then
		local ok, saved = pcall(function()
			return store:GetAsync(dataKey(player))
		end)

		if ok and type(saved) == "table" then
			data.Cash = tonumber(saved.Cash) or 0
			data.Rescued = tonumber(saved.Rescued) or 0
			data.LastDaily = tonumber(saved.LastDaily) or 0
			if type(saved.Upgrades) == "table" then
				for key, value in pairs(saved.Upgrades) do
					if data.Upgrades[key] ~= nil then
						data.Upgrades[key] = math.max(0, math.floor(tonumber(value) or 0))
					end
				end
			end
		elseif not ok then
			warn("[PetRescue] Gagal load data " .. player.Name .. ": " .. tostring(saved))
			warn("[PetRescue] Cek Game Settings > Security > Enable Studio Access to API Services.")
		end
	end

	playerData[player] = data
	player:SetAttribute("Cash", data.Cash)
	player:SetAttribute("Rescued", data.Rescued)
	for key, value in pairs(data.Upgrades) do
		player:SetAttribute("Upg_" .. key, value)
	end
end

local function saveData(player)
	local data = playerData[player]
	if not data or not store then return end

	local payload = {
		Cash = data.Cash,
		Rescued = data.Rescued,
		LastDaily = data.LastDaily or 0,
		Upgrades = data.Upgrades,
	}

	local ok, err = pcall(function()
		store:UpdateAsync(dataKey(player), function()
			return payload
		end)
	end)

	if not ok then
		warn("[PetRescue] Gagal simpan " .. player.Name .. ": " .. tostring(err))
	end
end

-------------------------------------------------
-- 5. PABRIK HEWAN
-- Dibangun seluruhnya dari Part, tidak perlu aset unduhan.
-- Bentuk mendukung: "Ball" (bulat), "Cyl" (silinder), "Wedge" (segitiga).
-- Warna mendukung: "Accent" (versi lebih terang dari warna rarity),
-- "Dark" (mata/hidung), "White" (putih), "Pink" (hidung).
-- Anim mendukung: "Body" (bernapas), "Head" (mengangguk), "Tail" (ekor menyapu).
-------------------------------------------------
local DARK  = Color3.fromRGB(28, 26, 32)
local WHITE = Color3.fromRGB(245, 245, 245)
local PINK  = Color3.fromRGB(245, 135, 150)

local SPECIES = {
	Dog = {
		Scale = 1.0,
		Parts = {
			-- badan: silinder memanjang ke depan-belakang
			{ S = Vector3.new(1.95, 1.12, 1.00), O = Vector3.new(0, 1.00, 0.05), R = Vector3.new(0, -90, 0), Primary = true, Anim = "Body" },
			-- dada bulat supaya silindernya tidak terlihat pipih
			{ S = Vector3.new(1.12, 1.12, 1.12), O = Vector3.new(0, 1.02, -0.88), Shape = "Ball" },
			-- kepala + telinga (ikut bergerak saat mengangguk)
			{ S = Vector3.new(0.98, 0.90, 0.95), O = Vector3.new(0, 1.74, -1.46), Anim = "Head", Anchor = Vector3.new(0, 1.45, -1.15) },
			{ S = Vector3.new(0.52, 0.42, 0.55), O = Vector3.new(0, 1.55, -1.92), Anim = "Head", Anchor = Vector3.new(0, 1.45, -1.15), Color = "Accent" },
			{ S = Vector3.new(0.24, 0.24, 0.24), O = Vector3.new(0, 1.63, -2.16), Anim = "Head", Anchor = Vector3.new(0, 1.45, -1.15), Color = "Dark", Shape = "Ball" },
			{ S = Vector3.new(0.20, 0.20, 0.20), O = Vector3.new(-0.26, 1.90, -1.92), Anim = "Head", Anchor = Vector3.new(0, 1.45, -1.15), Color = "Dark", Shape = "Ball" },
			{ S = Vector3.new(0.20, 0.20, 0.20), O = Vector3.new(0.26, 1.90, -1.92),  Anim = "Head", Anchor = Vector3.new(0, 1.45, -1.15), Color = "Dark", Shape = "Ball" },
			{ S = Vector3.new(0.18, 0.62, 0.34), O = Vector3.new(-0.36, 2.30, -1.32), Anim = "Head", Anchor = Vector3.new(0, 1.45, -1.15), Shape = "Wedge", R = Vector3.new(0, 0, 16) },
			{ S = Vector3.new(0.18, 0.62, 0.34), O = Vector3.new(0.36, 2.30, -1.32),  Anim = "Head", Anchor = Vector3.new(0, 1.45, -1.15), Shape = "Wedge", R = Vector3.new(0, 0, -16) },
			-- kaki + telapak kaki bulat
			{ S = Vector3.new(0.78, 0.30, 0.30), O = Vector3.new(-0.38, 0.39, -0.66), Shape = "Cyl", R = Vector3.new(0, 0, 90) },
			{ S = Vector3.new(0.78, 0.30, 0.30), O = Vector3.new(0.38, 0.39, -0.66),  Shape = "Cyl", R = Vector3.new(0, 0, 90) },
			{ S = Vector3.new(0.78, 0.30, 0.30), O = Vector3.new(-0.38, 0.39, 0.66),  Shape = "Cyl", R = Vector3.new(0, 0, 90) },
			{ S = Vector3.new(0.78, 0.30, 0.30), O = Vector3.new(0.38, 0.39, 0.66),   Shape = "Cyl", R = Vector3.new(0, 0, 90) },
			{ S = Vector3.new(0.36, 0.36, 0.36), O = Vector3.new(-0.38, 0.17, -0.66), Shape = "Ball", Color = "Accent" },
			{ S = Vector3.new(0.36, 0.36, 0.36), O = Vector3.new(0.38, 0.17, -0.66),  Shape = "Ball", Color = "Accent" },
			{ S = Vector3.new(0.36, 0.36, 0.36), O = Vector3.new(-0.38, 0.17, 0.66),  Shape = "Ball", Color = "Accent" },
			{ S = Vector3.new(0.36, 0.36, 0.36), O = Vector3.new(0.38, 0.17, 0.66),   Shape = "Ball", Color = "Accent" },
			-- ekor
			{ S = Vector3.new(0.80, 0.20, 0.20), O = Vector3.new(0, 1.50, 1.22), R = Vector3.new(0, -90, 0), Shape = "Cyl", Anim = "Tail", Anchor = Vector3.new(0, 1.48, 0.98) },
		},
	},

	Cat = {
		Scale = 0.85,
		Parts = {
			{ S = Vector3.new(1.75, 0.98, 0.92), O = Vector3.new(0, 0.98, 0.05), R = Vector3.new(0, -90, 0), Primary = true, Anim = "Body" },
			{ S = Vector3.new(0.90, 0.90, 0.90), O = Vector3.new(0, 1.60, -1.16), Shape = "Ball", Anim = "Head", Anchor = Vector3.new(0, 1.32, -0.95) },
			{ S = Vector3.new(0.32, 0.48, 0.18), O = Vector3.new(-0.30, 2.06, -1.12), Anim = "Head", Anchor = Vector3.new(0, 1.32, -0.95), Shape = "Wedge", R = Vector3.new(0, 0, 20) },
			{ S = Vector3.new(0.32, 0.48, 0.18), O = Vector3.new(0.30, 2.06, -1.12),  Anim = "Head", Anchor = Vector3.new(0, 1.32, -0.95), Shape = "Wedge", R = Vector3.new(0, 0, -20) },
			{ S = Vector3.new(0.42, 0.32, 0.36), O = Vector3.new(0, 1.46, -1.58), Anim = "Head", Anchor = Vector3.new(0, 1.32, -0.95), Color = "White" },
			{ S = Vector3.new(0.16, 0.16, 0.16), O = Vector3.new(0, 1.53, -1.74), Anim = "Head", Anchor = Vector3.new(0, 1.32, -0.95), Color = "Dark", Shape = "Ball" },
			{ S = Vector3.new(0.17, 0.17, 0.17), O = Vector3.new(-0.24, 1.70, -1.55), Anim = "Head", Anchor = Vector3.new(0, 1.32, -0.95), Color = "Dark", Shape = "Ball" },
			{ S = Vector3.new(0.17, 0.17, 0.17), O = Vector3.new(0.24, 1.70, -1.55),  Anim = "Head", Anchor = Vector3.new(0, 1.32, -0.95), Color = "Dark", Shape = "Ball" },
			-- kumis
			{ S = Vector3.new(0.50, 0.06, 0.06), O = Vector3.new(0, 1.46, -1.76), Anim = "Head", Anchor = Vector3.new(0, 1.32, -0.95), Color = "White" },
			-- kaki
			{ S = Vector3.new(0.64, 0.26, 0.26), O = Vector3.new(-0.30, 0.33, -0.55), Shape = "Cyl", R = Vector3.new(0, 0, 90) },
			{ S = Vector3.new(0.64, 0.26, 0.26), O = Vector3.new(0.30, 0.33, -0.55),  Shape = "Cyl", R = Vector3.new(0, 0, 90) },
			{ S = Vector3.new(0.64, 0.26, 0.26), O = Vector3.new(-0.30, 0.33, 0.55),  Shape = "Cyl", R = Vector3.new(0, 0, 90) },
			{ S = Vector3.new(0.64, 0.26, 0.26), O = Vector3.new(0.30, 0.33, 0.55),   Shape = "Cyl", R = Vector3.new(0, 0, 90) },
			{ S = Vector3.new(0.30, 0.30, 0.30), O = Vector3.new(-0.30, 0.14, -0.55), Shape = "Ball", Color = "Accent" },
			{ S = Vector3.new(0.30, 0.30, 0.30), O = Vector3.new(0.30, 0.14, -0.55),  Shape = "Ball", Color = "Accent" },
			{ S = Vector3.new(0.30, 0.30, 0.30), O = Vector3.new(-0.30, 0.14, 0.55),  Shape = "Ball", Color = "Accent" },
			{ S = Vector3.new(0.30, 0.30, 0.30), O = Vector3.new(0.30, 0.14, 0.55),   Shape = "Ball", Color = "Accent" },
			-- ekor panjang + ujung ekor
			{ S = Vector3.new(0.95, 0.16, 0.16), O = Vector3.new(0, 1.18, 1.18), R = Vector3.new(0, -90, 0), Shape = "Cyl", Anim = "Tail", Anchor = Vector3.new(0, 1.10, 0.95) },
			{ S = Vector3.new(0.28, 0.28, 0.28), O = Vector3.new(0, 1.24, 1.62), Anim = "Tail", Anchor = Vector3.new(0, 1.10, 0.95), Shape = "Ball", Color = "Accent" },
		},
	},

	Bunny = {
		Scale = 0.90,
		Parts = {
			-- badan bulat seperti bola
			{ S = Vector3.new(1.25, 1.25, 1.25), O = Vector3.new(0, 0.98, 0.15), Shape = "Ball", Primary = true, Anim = "Body" },
			{ S = Vector3.new(0.95, 0.95, 0.95), O = Vector3.new(0, 1.88, -0.62), Shape = "Ball", Anim = "Head", Anchor = Vector3.new(0, 1.55, -0.35) },
			-- telinga panjang (ikut bergerak sedikit)
			{ S = Vector3.new(0.98, 0.24, 0.24), O = Vector3.new(-0.24, 2.78, -0.62), Shape = "Cyl", R = Vector3.new(0, 0, 100), Anim = "Head", Anchor = Vector3.new(0, 2.25, -0.55) },
			{ S = Vector3.new(0.98, 0.24, 0.24), O = Vector3.new(0.24, 2.78, -0.62),  Shape = "Cyl", R = Vector3.new(0, 0, 80),  Anim = "Head", Anchor = Vector3.new(0, 2.25, -0.55) },
			{ S = Vector3.new(0.72, 0.11, 0.11), O = Vector3.new(-0.24, 2.78, -0.72), Shape = "Cyl", R = Vector3.new(0, 0, 100), Anim = "Head", Anchor = Vector3.new(0, 2.25, -0.55), Color = "White" },
			{ S = Vector3.new(0.72, 0.11, 0.11), O = Vector3.new(0.24, 2.78, -0.72),  Shape = "Cyl", R = Vector3.new(0, 0, 80),  Anim = "Head", Anchor = Vector3.new(0, 2.25, -0.55), Color = "White" },
			-- mata + hidung + pipi
			{ S = Vector3.new(0.17, 0.17, 0.17), O = Vector3.new(-0.26, 1.98, -1.30), Anim = "Head", Anchor = Vector3.new(0, 1.55, -0.35), Color = "Dark", Shape = "Ball" },
			{ S = Vector3.new(0.17, 0.17, 0.17), O = Vector3.new(0.26, 1.98, -1.30),  Anim = "Head", Anchor = Vector3.new(0, 1.55, -0.35), Color = "Dark", Shape = "Ball" },
			{ S = Vector3.new(0.15, 0.15, 0.15), O = Vector3.new(0, 1.76, -1.45), Anim = "Head", Anchor = Vector3.new(0, 1.55, -0.35), Color = "Pink", Shape = "Ball" },
			{ S = Vector3.new(0.34, 0.34, 0.34), O = Vector3.new(-0.34, 1.70, -1.30), Anim = "Head", Anchor = Vector3.new(0, 1.55, -0.35), Color = "White", Shape = "Ball" },
			{ S = Vector3.new(0.34, 0.34, 0.34), O = Vector3.new(0.34, 1.70, -1.30),  Anim = "Head", Anchor = Vector3.new(0, 1.55, -0.35), Color = "White", Shape = "Ball" },
			-- kaki depan dan kaki belakang besar
			{ S = Vector3.new(0.30, 0.30, 0.30), O = Vector3.new(-0.32, 0.26, -0.72), Shape = "Ball", Color = "Accent" },
			{ S = Vector3.new(0.30, 0.30, 0.30), O = Vector3.new(0.32, 0.26, -0.72),  Shape = "Ball", Color = "Accent" },
			{ S = Vector3.new(0.52, 0.52, 0.52), O = Vector3.new(-0.34, 0.48, 0.62), Shape = "Ball", Color = "Accent" },
			{ S = Vector3.new(0.52, 0.52, 0.52), O = Vector3.new(0.34, 0.48, 0.62),  Shape = "Ball", Color = "Accent" },
			-- buntut kapas
			{ S = Vector3.new(0.46, 0.46, 0.46), O = Vector3.new(0, 0.92, 1.12), Shape = "Ball", Color = "White" },
		},
	},
}

local function petColor(spec, rarity)
	local key = spec.Color
	if key == "Dark" then return DARK end
	if key == "White" then return WHITE end
	if key == "Pink" then return PINK end
	if key == "Accent" then return rarity.Color:Lerp(WHITE, 0.4) end
	return rarity.Color
end

local function buildPet(species, rarity, rootCFrame)
	local def = SPECIES[species] or SPECIES.Dog
	local scale = def.Scale

	local model = Instance.new("Model")
	model.Name = rarity.Name .. "_" .. species

	local entries = {}

	for _, spec in ipairs(def.Parts) do
		local size = spec.S * scale

		local className = (spec.Shape == "Wedge") and "WedgePart" or "Part"
		local part = Instance.new(className)
		part.Name = spec.Primary and "Body" or "P"
		part.Size = size

		local offset = CFrame.new(spec.O * scale)
		if spec.R then
			offset = offset * CFrame.Angles(math.rad(spec.R.X), math.rad(spec.R.Y), math.rad(spec.R.Z))
		end
		part.CFrame = rootCFrame * offset

		part.Anchored = true
		part.CanCollide = false
		part.Material = Enum.Material.SmoothPlastic
		part.Color = petColor(spec, rarity)

		if className == "Part" then
			if spec.Shape == "Ball" then
				part.Shape = Enum.PartType.Ball
			elseif spec.Shape == "Cyl" then
				part.Shape = Enum.PartType.Cylinder
			end
		end

		part.Parent = model

		if spec.Primary then
			model.PrimaryPart = part
		end

		local kind = spec.Anim or (spec.Primary and "Body" or nil)
		if kind then
			table.insert(entries, {
				Part = part,
				Kind = kind,
				Offset = offset,
				Anchor = (spec.Anchor or spec.O) * scale,
				Size = part.Size,
			})
		end
	end

	-- data animasi idle dipakai loop Heartbeat di bawah
	petRig[model] = {
		Base = rootCFrame,
		Entries = entries,
		Phase = math.random() * 100,
		Resting = false,
	}

	-- label di atas hewan
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Info"
	billboard.Size = UDim2.new(0, 130, 0, 42)
	billboard.StudsOffset = Vector3.new(0, 3.4 * scale, 0)
	billboard.MaxDistance = 110
	billboard.AlwaysOnTop = false
	billboard.Parent = model.PrimaryPart

	local rarityLabel = Instance.new("TextLabel")
	rarityLabel.Name = "Rarity"
	rarityLabel.Size = UDim2.new(1, 0, 0.55, 0)
	rarityLabel.BackgroundTransparency = 1
	rarityLabel.Font = Enum.Font.GothamBold
	rarityLabel.TextScaled = true
	rarityLabel.Text = rarity.Name
	rarityLabel.TextColor3 = rarity.Color
	rarityLabel.TextStrokeTransparency = 0.35
	rarityLabel.Parent = billboard

	local speciesLabel = Instance.new("TextLabel")
	speciesLabel.Name = "Species"
	speciesLabel.Size = UDim2.new(1, 0, 0.45, 0)
	speciesLabel.Position = UDim2.new(0, 0, 0.55, 0)
	speciesLabel.BackgroundTransparency = 1
	speciesLabel.Font = Enum.Font.Gotham
	speciesLabel.TextScaled = true
	speciesLabel.Text = species
	speciesLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	speciesLabel.TextStrokeTransparency = 0.6
	speciesLabel.Parent = billboard

	-- prompt interaksi
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RescuePrompt"
	prompt.ActionText = "Rescue"
	prompt.ObjectText = rarity.Name .. " " .. species
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Config.PickupDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = model.PrimaryPart

	model:SetAttribute("Rarity", rarity.Name)
	model:SetAttribute("Species", species)
	model:SetAttribute("Payout", rarity.Payout)
	model:SetAttribute("Mass", rarity.Mass or 5)
	model:SetAttribute("CarriedBy", 0)

	return model
end

-------------------------------------------------
-- 5b. ANIMASI IDLE
-- Hewan yang tidak sedang dibawa bernapas, mengangguk, dan ekornya
-- menyapu. Semua hanya CFrame, tanpa rig, tanpa animasi unduhan.
-------------------------------------------------
local animClock = 0

RunService.Heartbeat:Connect(function(dt)
	animClock += dt

	for model, rig in pairs(petRig) do
		if not model.Parent then
			petRig[model] = nil
			continue
		end

		-- saat disembuhkan di klinik, posisinya dikunci
		if rig.Resting then continue end
		-- saat sedang dibawa, Heartbeat bawa yang mengatur posisinya
		if model:GetAttribute("CarriedBy") ~= 0 then continue end

		local t = animClock + rig.Phase
		local root = rig.Base * CFrame.new(0, math.sin(t * 2.4) * 0.03, 0)

		for _, entry in ipairs(rig.Entries) do
			local offset = entry.Offset

			if entry.Kind == "Body" then
				-- napas: badan sedikit membesar-turun
				entry.Part.Size = entry.Size + Vector3.new(0, math.sin(t * 2.4) * 0.04, 0)
			elseif entry.Kind == "Head" then
				-- mengangguk pelan di sekitar leher
				local anchor = CFrame.new(entry.Anchor)
				local nod = CFrame.Angles(math.rad(math.sin(t * 2.4 + 0.6) * 3.5), 0, 0)
				offset = anchor * nod * anchor:Inverse() * entry.Offset
			elseif entry.Kind == "Tail" then
				-- ekor menyapu kiri-kanan di sekitar pangkal ekor
				local anchor = CFrame.new(entry.Anchor)
				local wag = CFrame.Angles(0, math.rad(math.sin(t * 7.5) * 20), 0)
				offset = anchor * wag * anchor:Inverse() * entry.Offset
			end

			entry.Part.CFrame = root * offset
		end
	end
end)

--- Set ulang titik acuan idle setelah hewan dipindah.
local function setPetBase(model, cf)
	local rig = petRig[model]
	if rig then
		rig.Base = cf
		rig.Resting = false
	end
end

--- Kunci posisi idle (dipakai saat hewan disembuhkan di klinik).
local function petRest(model)
	local rig = petRig[model]
	if rig then
		rig.Resting = true
	end
end

-------------------------------------------------
-- 6. AMBIL / BAWA / JATUH
-------------------------------------------------
local function tryPickup(player, model)
	if not activePets[model] then return end
	if model:GetAttribute("CarriedBy") ~= 0 then return end

	local character = player.Character
	if not character then return end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not hrp or not humanoid or humanoid.Health <= 0 then return end

	-- validasi jarak di sisi server. Klien tidak pernah dipercaya.
	local primary = model.PrimaryPart
	if not primary then return end
	if (hrp.Position - primary.Position).Magnitude > Config.PickupDistance then
		return
	end

	local list = carriedBy[player]
	if not list then
		list = {}
		carriedBy[player] = list
	end

	if #list >= getCarrySlots(player) then
		notify(player, "Slot bawa penuh! Selesaikan yang dulu.", "warn")
		return
	end

	model:SetAttribute("CarriedBy", player.UserId)
	table.insert(list, model)
	updateCarryAttrs(player)

	local mass = model:GetAttribute("Mass") or 0
	if mass >= 16 then
		notify(player, "Hewan berat! " .. mass .. " kg bikin kamu lambat — "
			.. "buru-buru ke klinik sebelum penjaga mengejar.", "warn")
	else
		notify(player, "Berhasil diselamatkan • " .. mass
			.. " kg. Bawa ke klinikmu!", "ok")
	end

	-- pengumuman server untuk rarity tinggi
	local rarityIndex = model:GetAttribute("RarityIndex") or 1
	if rarityIndex >= Config.AnnounceFromIndex then
		local text = player.DisplayName .. " menemukan "
			.. tostring(model:GetAttribute("Rarity")) .. " "
			.. tostring(model:GetAttribute("Species")) .. "!"
		for _, other in ipairs(Players:GetPlayers()) do
			notifyEvent:FireClient(other, text, "legend")
		end
	end
end

local function dropAll(player, announce)
	local list = carriedBy[player]
	if not list or #list == 0 then return end

	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")

	for _, model in ipairs(list) do
		if model.Parent then
			model:SetAttribute("CarriedBy", 0)

			-- jatuhkan ke tanah di depan pemain supaya tidak melayang
			if hrp then
				local look = hrp.CFrame.LookVector
				local dropX = hrp.Position.X + look.X * 3
				local dropZ = hrp.Position.Z + look.Z * 3
				local radius = math.sqrt(dropX * dropX + dropZ * dropZ)

				model:PivotTo(CFrame.new(
					dropX,
					Config.GetGroundHeight(radius) + 0.05,
					dropZ
				) * CFrame.Angles(0, math.random() * math.pi * 2, 0))
			end

			-- hentikan animasi mengikuti posisi terakhir saat jatuh
			setPetBase(model, model:GetPivot())
		end
	end

	carriedBy[player] = {}
	updateCarryAttrs(player)

	if announce then
		notify(player, "Kamu jatuh! Hewan terlepas.", "warn")
	end
end

-- Hewan selalu berada di workspace. Membawa = memindahkan CFrame-nya tiap frame.
RunService.Heartbeat:Connect(function()
	for player, list in pairs(carriedBy) do
		if #list == 0 then continue end

		local character = player.Character
		local hrp = character and character:FindFirstChild("HumanoidRootPart")
		if not hrp then
			dropAll(player, false)
			continue
		end

		-- buang referensi yang model-nya sudah hancur
		local kept = {}
		for _, model in ipairs(list) do
			if model.Parent then
				table.insert(kept, model)
			end
		end
		if #kept ~= #list then
			carriedBy[player] = kept
			list = kept
			updateCarryAttrs(player)
		end

		local count = #list
		if count == 0 then continue end

		-- cek klinik dulu, sebelum hewan dipindah ke bahu.
		-- kalau setelahnya, hewan akan ditarik balik keluar klinik.
		local plotIndex = playerPlot[player]
		local ownedPlot = plotIndex and plots[plotIndex]
		if ownedPlot and isInsideFootprint(ownedPlot, hrp.Position) then
			startHeal(player, plotIndex)
			continue
		end

		local shoulder = hrp.CFrame * CFrame.new(0, 3.0, -0.3)
		for index, model in ipairs(list) do
			local offset = (index - (count + 1) / 2) * 2.4
			model:PivotTo(shoulder * CFrame.new(offset, (index - 1) * 0.15, 0))
		end
	end
end)

-------------------------------------------------
-- 7. SPAWN & HAPUS HEWAN
-------------------------------------------------
local function removePet(model)
	petRig[model] = nil

	local spawnPoint = activePets[model]
	if spawnPoint then
		spawnPoint:SetAttribute("Occupied", false)
		activePets[model] = nil
	end
	if model.Parent then
		model:Destroy()
	end
end

local function spawnPet()
	local count = 0
	for _ in pairs(activePets) do
		count += 1
	end
	if count >= Config.PetCount then return end

	local free = {}
	for _, sp in ipairs(spawnPoints) do
		if not sp:GetAttribute("Occupied") then
			table.insert(free, sp)
		end
	end
	if #free == 0 then return end

	local spawnPoint = free[math.random(1, #free)]
	local tierIndex = spawnPoint:GetAttribute("Tier") or 1
	local tierDef = Config.Tiers[tierIndex]
	local rarity, rarityIndex = Config.GetRarity(tierDef and tierDef.Pool)
	local species = Config.Species[math.random(1, #Config.Species)]

	-- arah acak supaya tidak seragam
	local rootCFrame = spawnPoint.CFrame * CFrame.new(0, 0.2, 0)
		* CFrame.Angles(0, math.rad(math.random(0, 359)), 0)
	local model = buildPet(species, rarity, rootCFrame)
	model:SetAttribute("RarityIndex", rarityIndex)
	model.Parent = workspace

	spawnPoint:SetAttribute("Occupied", true)
	activePets[model] = spawnPoint

	local prompt = model.PrimaryPart:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Triggered:Connect(function(triggeringPlayer)
			tryPickup(triggeringPlayer, model)
		end)
	end
end

-------------------------------------------------
-- 8. KLINIK: SEMBUH & BAYAR
-------------------------------------------------
startHeal = function(player, plotIndex)
	if healing[player] then return end

	local list = carriedBy[player]
	if not list or #list == 0 then return end

	local plot = plots[plotIndex]
	if not plot then return end

	local pets = {}
	for _, model in ipairs(list) do
		if model.Parent then
			table.insert(pets, model)
		end
	end
	if #pets == 0 then return end

	carriedBy[player] = {}
	updateCarryAttrs(player)

	healing[player] = true
	healingPets[player] = pets

	-- taruh hewan di dalam klinik, matikan prompt-nya
	local count = #pets
	for index, model in ipairs(pets) do
		model:SetAttribute("CarriedBy", 0)
		local prompt = model.PrimaryPart and model.PrimaryPart:FindFirstChildOfClass("ProximityPrompt")
		if prompt then
			prompt.Enabled = false
		end
		local offset = (index - (count + 1) / 2) * 2.6
		model:PivotTo(plot.Base * CFrame.new(offset, 1, -4))
		petRest(model)
	end

	local duration = getHealTime(player)
	player:SetAttribute("Healing", true)
	player:SetAttribute("HealStart", workspace:GetServerTimeNow())
	player:SetAttribute("HealDuration", duration)
	notify(player, "Menyembuhkan " .. count .. " hewan...", "info")

	task.delay(duration, function()
		-- pemain keluar atau proses diganti -> batal
		if healingPets[player] ~= pets then return end
		healingPets[player] = nil
		healing[player] = nil
		if not player.Parent then return end

		local total = 0
		for _, model in ipairs(pets) do
			total += (model:GetAttribute("Payout") or 0)
		end

		local multiplier = 1 + 0.15 * getLevel(player, "Payout")
		local gain = math.floor(total * multiplier)

		for _, model in ipairs(pets) do
			removePet(model)
		end

		local data = playerData[player]
		if data then
			data.Rescued += #pets
			player:SetAttribute("Rescued", data.Rescued)
			if data.Leaderstats then
				data.Leaderstats.Hewan.Value = math.floor(data.Rescued)
			end
		end

		addCash(player, gain)
		player:SetAttribute("Healing", false)
		notify(player, "+" .. gain .. " Cash", "cash")

		for _ = 1, #pets do
			task.delay(Config.RespawnDelay, function()
				spawnPet()
			end)
		end
	end)
end

-------------------------------------------------
-- 9. BANGUN PETA
-------------------------------------------------
local function setupLighting()
	Lighting.ClockTime = 14.5
	Lighting.Brightness = 2.5
	Lighting.EnvironmentDiffuseScale = 0.4
	Lighting.EnvironmentSpecularScale = 0.5
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.3
	Lighting.Ambient = Color3.fromRGB(110, 110, 120)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 160)

	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atmosphere.Density = 0.35
	atmosphere.Offset = 0.25
	atmosphere.Color = Color3.fromRGB(206, 216, 232)
	atmosphere.Decay = Color3.fromRGB(110, 120, 140)
	atmosphere.Glare = 0.15
	atmosphere.Haze = 1.2
	atmosphere.Parent = Lighting
end

--- Warna lebih gelap/terang untuk menumpuk daun.
local function shade(color, factor)
	return Color3.new(
		math.clamp(color.R * factor, 0, 1),
		math.clamp(color.G * factor, 0, 1),
		math.clamp(color.B * factor, 0, 1)
	)
end

--- Pohon. Warna daun mengikuti biome agar tiap zona punya ciri khas.
local function buildTree(position, biome)
	local leafBase = (biome and biome.Leaf) or Color3.fromRGB(60, 140, 70)
	local scale = (biome and biome.TreeScale) or 1

	local trunk = Instance.new("Part")
	trunk.Name = "Trunk"
	trunk.Shape = Enum.PartType.Cylinder
	trunk.Size = Vector3.new(10 * scale, 2.5 * scale, 2.5 * scale)
	trunk.CFrame = CFrame.new(position + Vector3.new(0, 5 * scale, 0)) * CFrame.Angles(0, 0, math.rad(90))
	trunk.Anchored = true
	trunk.Color = (biome and biome.Trunk) or Color3.fromRGB(110, 78, 55)
	trunk.Material = Enum.Material.Wood
	trunk.Parent = workspace

	local top = position + Vector3.new(0, 10 * scale, 0)
	for i = 1, 3 do
		local leaf = Instance.new("Part")
		leaf.Name = "Leaf"
		leaf.Shape = Enum.PartType.Ball
		local size = (12 - i * 1.8) * scale
		leaf.Size = Vector3.new(size, size, size)
		leaf.CFrame = CFrame.new(top + Vector3.new(
			math.cos(i * 2.1) * 2.2 * scale,
			i * 2.0 * scale,
			math.sin(i * 2.1) * 2.2 * scale
		))
		leaf.Anchored = true
		leaf.Color = shade(leafBase, 0.78 + i * 0.11)
		leaf.Material = Enum.Material.Grass
		leaf.Parent = workspace
	end
end

--- Batu berkerumun, dipakai di biome tebing.
local function buildRock(position, biome)
	local base = (biome and biome.Rock) or Color3.fromRGB(138, 126, 118)
	local total = math.random(2, 4)

	for i = 1, total do
		local size = math.random(35, 95) / 10
		local rock = Instance.new("Part")
		rock.Name = "Rock"
		rock.Shape = Enum.PartType.Ball
		rock.Size = Vector3.new(size, size * math.random(55, 88) / 100, size)
		rock.CFrame = CFrame.new(position + Vector3.new(
			math.random(-45, 45) / 10,
			size * 0.3,
			math.random(-45, 45) / 10
		)) * CFrame.Angles(math.random() * 0.5, math.random() * math.pi * 2, math.random() * 0.5)
		rock.Anchored = true
		rock.Color = shade(base, 0.75 + math.random() * 0.45)
		rock.Material = Enum.Material.Slate
		rock.Parent = workspace
	end
end

--- Titik yang harus dijauhi dekorasi: spawn, kios, klinik, dan papan zona.
local keepOut = {}

local function addKeepOut(position, radius)
	table.insert(keepOut, { X = position.X, Z = position.Z, R = radius })
end

local function isFreeSpot(position)
	local x, z = position.X, position.Z

	for _, spot in ipairs(keepOut) do
		local dx, dz = x - spot.X, z - spot.Z
		if math.sqrt(dx * dx + dz * dz) < spot.R then
			return false
		end
	end

	-- jangan timpa lantai klinik (radius 150, persis seperti buildPlots)
	local plotRadius = 150
	for i = 1, Config.PlotCount do
		local angle = math.rad((i - 1) / Config.PlotCount * 360)
		local dx = x - math.cos(angle) * plotRadius
		local dz = z - math.sin(angle) * plotRadius
		if math.sqrt(dx * dx + dz * dz) < 22 then
			return false
		end
	end

	-- jangan timpa titik spawn hewan
	for _, spawnPoint in ipairs(spawnPoints) do
		if (spawnPoint.Position - position).Magnitude < 7 then
			return false
		end
	end

	return true
end

--- Tanam dekorasi mengikuti biome.
local function buildDecor()
	addKeepOut(Vector3.new(0, 0, 0), 28) -- pusat: spawn + kios

	for _, biome in ipairs(Config.Biomes) do
		for _ = 1, biome.DecoCount do
			local angle = math.random() * math.pi * 2
			local radius = math.random() * (biome.MaxRadius - biome.MinRadius) + biome.MinRadius
			local position = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)

			if not isFreeSpot(position) then continue end

			if biome.DecoAlt and math.random() < (biome.DecoAltChance or 0.3) then
				buildTree(position, biome)
			elseif biome.Deco == "Rock" then
				buildRock(position, biome)
			else
				buildTree(position, biome)
			end
		end
	end
end

local function buildKiosk()
	local base = CFrame.lookAt(Config.KioskPosition, Vector3.new(0, 0, 0))

	local function part(name, size, offset, color, material)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = base * CFrame.new(offset)
		p.Anchored = true
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = workspace
		return p
	end

	local wood     = Color3.fromRGB(150, 100, 60)
	local woodDark = Color3.fromRGB(110, 70, 40)
	local gold     = Color3.fromRGB(255, 205, 80)
	local cream    = Color3.fromRGB(245, 235, 210)

	-- alas, meja, dan bagian belakang
	part("KiosFloor",   Vector3.new(13, 1, 9),    Vector3.new(0, 0.5, 0),    woodDark)
	part("KiosWall",    Vector3.new(11, 8, 0.6),  Vector3.new(0, 4.0, 3),    wood)
	local counter = part("KiosCounter", Vector3.new(11, 4, 3), Vector3.new(0, 2.5, 0), wood)
	part("KiosTop",     Vector3.new(12, 0.4, 3.6),Vector3.new(0, 4.7, 0),    cream)
	-- atap + tiang depan
	part("KiosRoof",    Vector3.new(13, 0.8, 8),  Vector3.new(0, 8.6, 0.5),  woodDark)
	part("KiosPostL",   Vector3.new(0.6, 8, 0.6), Vector3.new(-5.6, 4.4, -3.2), wood)
	part("KiosPostR",   Vector3.new(0.6, 8, 0.6), Vector3.new(5.6, 4.4, -3.2),  wood)

	-- papan nama dengan tulisan TOKO
	local sign = part("KiosSign", Vector3.new(9, 2.2, 0.4), Vector3.new(0, 7.0, -3.4), gold, Enum.Material.Neon)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Face = Enum.NormalId.Front
	gui.AlwaysOnTop = true
	gui.Parent = sign

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = "TOKO"
	label.TextColor3 = Color3.fromRGB(40, 30, 5)
	label.Parent = gui

	-- barang dagangan di atas meja (hanya hiasan)
	for i = -2, 2 do
		local item = part("KiosItem", Vector3.new(0.7, 0.7, 0.7), Vector3.new(i * 1.8, 5.2, 0.2), gold, Enum.Material.Neon)
		item.Shape = Enum.PartType.Ball
	end

	-- prompt interaksi
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TokoPrompt"
	prompt.ActionText = "Buka Toko"
	prompt.ObjectText = "Kios Upgrade"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Config.KioskDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter

	prompt.Triggered:Connect(function(player)
		shopOpenEvent:FireClient(player)
	end)

	-- dekorasi tidak boleh menutupi kios
	addKeepOut(Config.KioskPosition, 16)
end

--- Papan nama di tiap batas biome. Dibaca dari dua sisi.
local function buildZoneSigns()
	-- sudut sengaja bukan kelipatan 22.5 derajat agar tidak menabrak
	-- titik spawn hewan yang tersusun rapi pada kelipatan 22.5 derajat
	local angles = { 11.25, 101.25, 191.25, 281.25 }

	local function addSignText(board, biome)
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.MaxDistance = 160
			gui.Parent = board

			local title = Instance.new("TextLabel")
			title.Size = UDim2.new(1, -16, 0.54, 0)
			title.Position = UDim2.new(0, 8, 0, 6)
			title.BackgroundTransparency = 1
			title.Font = Enum.Font.GothamBlack
			title.TextScaled = true
			title.Text = biome.Name
			title.TextColor3 = biome.Risk
				and Color3.fromRGB(196, 58, 46)
				or Color3.fromRGB(42, 42, 50)
			title.Parent = gui

			local subtitle = Instance.new("TextLabel")
			subtitle.Size = UDim2.new(1, -16, 0.34, 0)
			subtitle.Position = UDim2.new(0, 8, 0.58, 0)
			subtitle.BackgroundTransparency = 1
			subtitle.Font = Enum.Font.Gotham
			subtitle.TextScaled = true
			subtitle.Text = biome.Subtitle
			subtitle.TextColor3 = Color3.fromRGB(95, 95, 105)
			subtitle.Parent = gui
		end
	end

	for index = 2, #Config.Biomes do
		local biome = Config.Biomes[index]
		local radius = biome.MinRadius + 7

		for _, degrees in ipairs(angles) do
			local angle = math.rad(degrees)
			local position = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)

			-- lewati kalau menabrak titik spawn hewan
			local blocked = false
			for _, spawnPoint in ipairs(spawnPoints) do
				if (spawnPoint.Position - position).Magnitude < 11 then
					blocked = true
					break
				end
			end
			if blocked then continue end

			local face = CFrame.lookAt(position, Vector3.new(0, 0, 0))

			local post = Instance.new("Part")
			post.Name = "SignPost"
			post.Size = Vector3.new(0.6, 5, 0.6)
			post.CFrame = face * CFrame.new(0, 2.5, 0)
			post.Anchored = true
			post.Color = Color3.fromRGB(92, 66, 50)
			post.Material = Enum.Material.Wood
			post.Parent = workspace

			local board = Instance.new("Part")
			board.Name = "SignBoard"
			board.Size = Vector3.new(9, 3, 0.5)
			board.CFrame = face * CFrame.new(0, 6, 0)
			board.Anchored = true
			board.Color = Color3.fromRGB(244, 236, 216)
			board.Material = Enum.Material.WoodPlanks
			board.Parent = workspace

			addSignText(board, biome)
			addKeepOut(position, 10)
		end
	end
end

local function buildMap()
	setupLighting()

	-- Bersihkan sisa template Studio.
	-- Baseplate abu-abu ada di posisi yang sama dengan rumput -> z-fighting
	-- (rumput tampak abu-abu saat kamera digeser). SpawnLocation lama juga
	-- dihapus supaya pemain muncul di titik spawn milik kita.
	for _, obj in ipairs(workspace:GetChildren()) do
		if obj.Name == "Baseplate" or obj.Name == "SpawnLocation" then
			obj:Destroy()
		end
	end

	-- tanah dasar: biome terluar
	local outer = Config.Biomes[#Config.Biomes]
	local ground = Instance.new("Part")
	ground.Name = "Ground"
	ground.Size = Vector3.new(Config.MapSize, 1, Config.MapSize)
	ground.Position = Vector3.new(0, -0.5, 0)
	ground.Anchored = true
	ground.Color = outer.Ground
	ground.Material = outer.Material
	ground.TopSurface = Enum.SurfaceType.Smooth
	ground.Parent = workspace

	-- cincin biome: tiap cincin sedikit lebih tinggi supaya tidak terjadi
	-- z-fighting (tanah tampak abu-abu saat kamera digeser)
	for index = #Config.Biomes - 1, 1, -1 do
		local biome = Config.Biomes[index]
		local thickness = 0.5

		local ring = Instance.new("Part")
		ring.Name = "Biome_" .. biome.Key
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(thickness, biome.MaxRadius * 2, biome.MaxRadius * 2)
		ring.CFrame = CFrame.new(0, biome.Top - thickness / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
		ring.Anchored = true
		ring.Color = biome.Ground
		ring.Material = biome.Material
		ring.TopSurface = Enum.SurfaceType.Smooth
		ring.Parent = workspace
	end

	-- pagar keliling
	local half = Config.MapSize / 2
	local wallThickness = 4
	local wallColor = Color3.fromRGB(140, 110, 80)
	local wallSpecs = {
		{ Vector3.new(Config.MapSize + wallThickness, Config.WallHeight, wallThickness), Vector3.new(0, Config.WallHeight / 2, -half) },
		{ Vector3.new(Config.MapSize + wallThickness, Config.WallHeight, wallThickness), Vector3.new(0, Config.WallHeight / 2, half) },
		{ Vector3.new(wallThickness, Config.WallHeight, Config.MapSize + wallThickness), Vector3.new(-half, Config.WallHeight / 2, 0) },
		{ Vector3.new(wallThickness, Config.WallHeight, Config.MapSize + wallThickness), Vector3.new(half, Config.WallHeight / 2, 0) },
	}
	for _, spec in ipairs(wallSpecs) do
		local wall = Instance.new("Part")
		wall.Size = spec[1]
		wall.Position = spec[2]
		wall.Anchored = true
		wall.Color = wallColor
		wall.Material = Enum.Material.WoodPlanks
		wall.Parent = workspace
	end

	-- titik spawn pemain
	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = "PlayerSpawn"
	spawnLocation.Size = Vector3.new(16, 1, 16)
	spawnLocation.Position = Vector3.new(0, 0.5, 0)
	spawnLocation.Anchored = true
	spawnLocation.Color = Color3.fromRGB(235, 235, 235)
	spawnLocation.Material = Enum.Material.SmoothPlastic
	spawnLocation.Neutral = true
	spawnLocation.Duration = 0
	spawnLocation.Parent = workspace

	-- titik spawn hewan, warnanya mengikuti zona supaya pemain bisa membaca risiko
	for i = 1, Config.SpawnPointCount do
		local angle = math.rad((i - 1) / Config.SpawnPointCount * 360)
		local radius = math.random(Config.Tiers[1].MinRadius, Config.Tiers[#Config.Tiers].MaxRadius)

		local tierIndex = 1
		for index, tierDef in ipairs(Config.Tiers) do
			if radius >= tierDef.MinRadius and radius <= tierDef.MaxRadius then
				tierIndex = index
			end
		end

		local sp = Instance.new("Part")
		sp.Name = "PetSpawn" .. i
		sp.Size = Vector3.new(7, 0.4, 7)
		sp.CFrame = CFrame.new(math.cos(angle) * radius, 0.2, math.sin(angle) * radius)
		sp.Anchored = true
		sp.CanCollide = false
		sp.Color = Config.Tiers[tierIndex].Color
		sp.Material = Enum.Material.Neon
		sp.Transparency = 0.35
		sp:SetAttribute("Occupied", false)
		sp:SetAttribute("Tier", tierIndex)
		sp.Parent = workspace
		table.insert(spawnPoints, sp)
	end

	-- kios toko fisik: mendekat lalu tekan prompt -> panel toko terbuka
	buildKiosk()

	-- papan nama zona + dekorasi khas tiap biome
	buildZoneSigns()
	buildDecor()
end

local PLOT_COLORS = {
	Color3.fromRGB(255, 120, 120),
	Color3.fromRGB(120, 170, 255),
	Color3.fromRGB(255, 205, 100),
	Color3.fromRGB(150, 240, 160),
	Color3.fromRGB(200, 140, 255),
	Color3.fromRGB(120, 230, 230),
	Color3.fromRGB(255, 160, 200),
	Color3.fromRGB(200, 220, 120),
}

local function buildPlots()
	local count = Config.PlotCount
	local radius = 150

	for i = 1, count do
		local plotIndex = i -- salinan lokal, aman untuk closure
		local color = PLOT_COLORS[((i - 1) % #PLOT_COLORS) + 1]
		local angle = math.rad((i - 1) / count * 360)
		local center = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		-- sumbu -Z menghadap pusat map
		local base = CFrame.lookAt(center, Vector3.new(0, 0, 0))

		local floor = Instance.new("Part")
		floor.Name = "PlotFloor" .. plotIndex
		floor.Size = Vector3.new(30, 1, 30)
		floor.CFrame = base * CFrame.new(0, 0.5, 0)
		floor.Anchored = true
		floor.Color = Color3.fromRGB(125, 125, 135)
		floor.Material = Enum.Material.SmoothPlastic
		floor.Parent = workspace

		local zone = Instance.new("Part")
		zone.Name = "DropZone" .. plotIndex
		zone.Size = Vector3.new(14, 0.5, 14)
		zone.CFrame = base * CFrame.new(0, 1.3, 0)
		zone.Anchored = true
		zone.CanCollide = false
		zone.Color = Color3.fromRGB(90, 230, 150)
		zone.Material = Enum.Material.Neon
		zone.Transparency = 0.35
		zone.Parent = workspace

		local backWall = Instance.new("Part")
		backWall.Name = "BackWall" .. plotIndex
		backWall.Size = Vector3.new(30, 12, 1)
		backWall.CFrame = base * CFrame.new(0, 6, 14.5)
		backWall.Anchored = true
		backWall.Color = color
		backWall.Material = Enum.Material.SmoothPlastic
		backWall.Parent = workspace

		for _, side in ipairs({ -14.5, 14.5 }) do
			local sideWall = Instance.new("Part")
			sideWall.Name = "SideWall" .. plotIndex
			sideWall.Size = Vector3.new(1, 12, 20)
			sideWall.CFrame = base * CFrame.new(side, 6, 5)
			sideWall.Anchored = true
			sideWall.Color = color
			sideWall.Material = Enum.Material.SmoothPlastic
			sideWall.Parent = workspace
		end

		local roof = Instance.new("Part")
		roof.Name = "Roof" .. plotIndex
		roof.Size = Vector3.new(31, 1, 22)
		roof.CFrame = base * CFrame.new(0, 12.4, 5)
		roof.Anchored = true
		roof.Color = Color3.fromRGB(90, 90, 100)
		roof.Material = Enum.Material.SmoothPlastic
		roof.Parent = workspace

		local sign = Instance.new("Part")
		sign.Name = "Sign" .. plotIndex
		sign.Size = Vector3.new(18, 4, 0.5)
		sign.CFrame = base * CFrame.new(0, 15.5, -13)
		sign.Anchored = true
		sign.Color = Color3.fromRGB(40, 40, 48)
		sign.Material = Enum.Material.SmoothPlastic
		sign.Parent = workspace

		local billboard = Instance.new("BillboardGui")
		billboard.Name = "SignGui"
		billboard.Size = UDim2.new(0, 240, 0, 66)
		billboard.StudsOffset = Vector3.new(0, 3.5, 0)
		billboard.MaxDistance = 300
		billboard.AlwaysOnTop = false
		billboard.Parent = sign

		local ownerLabel = Instance.new("TextLabel")
		ownerLabel.Name = "Owner"
		ownerLabel.Size = UDim2.new(1, 0, 0.55, 0)
		ownerLabel.BackgroundTransparency = 1
		ownerLabel.Font = Enum.Font.GothamBold
		ownerLabel.TextScaled = true
		ownerLabel.Text = "Klinik"
		ownerLabel.TextColor3 = color
		ownerLabel.TextStrokeTransparency = 0.35
		ownerLabel.Parent = billboard

		local statusLabel = Instance.new("TextLabel")
		statusLabel.Name = "Status"
		statusLabel.Size = UDim2.new(1, 0, 0.45, 0)
		statusLabel.Position = UDim2.new(0, 0, 0.55, 0)
		statusLabel.BackgroundTransparency = 1
		statusLabel.Font = Enum.Font.Gotham
		statusLabel.TextScaled = true
		statusLabel.Text = "Belum ada pemilik"
		statusLabel.TextColor3 = Color3.fromRGB(225, 225, 225)
		statusLabel.TextStrokeTransparency = 0.6
		statusLabel.Parent = billboard

		plots[plotIndex] = {
			Base = base,
			DropZone = zone,
			OwnerLabel = ownerLabel,
			StatusLabel = statusLabel,
			Color = color,
		}

		zone.Touched:Connect(function(hit)
			local character = hit.Parent
			if not character then return end
			local touchingPlayer = Players:GetPlayerFromCharacter(character)
			if not touchingPlayer then return end
			if playerPlot[touchingPlayer] ~= plotIndex then return end
			startHeal(touchingPlayer, plotIndex)
		end)
	end
end

-------------------------------------------------
-- 10. TOKO UPGRADE
-------------------------------------------------
buyFunction.OnServerInvoke = function(player, key)
	if type(key) ~= "string" then
		return false, "Permintaan tidak valid"
	end

	local def = Config.FindUpgrade(key)
	if not def then
		return false, "Upgrade tidak ditemukan"
	end

	local data = playerData[player]
	if not data then
		return false, "Data belum siap, coba lagi"
	end

	local level = data.Upgrades[key] or 0
	if level >= def.MaxLevel then
		return false, def.Name .. " sudah level maksimal"
	end

	local cost = Config.GetUpgradeCost(def, level)
	if data.Cash < cost then
		return false, "Cash tidak cukup (butuh " .. cost .. ")"
	end

	data.Cash -= cost
	data.Upgrades[key] = level + 1

	player:SetAttribute("Cash", data.Cash)
	player:SetAttribute("Upg_" .. key, level + 1)
	updateCarryAttrs(player)

	notify(player, def.Name .. " naik ke Lv " .. (level + 1), "ok")
	return true, data.Cash
end

-------------------------------------------------
-- 11. MEKANIK RAMPAS
-------------------------------------------------
local function stunPlayer(target, duration)
	local character = target.Character
	if not character then return end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then return end

	stunUntil[target] = os.clock() + duration
	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 0

	task.delay(duration, function()
		-- kecepatan dihitung ulang dari bobot hewan yang masih dibawa
		if (stunUntil[target] or 0) <= os.clock() then
			stunUntil[target] = nil
		end

		local char = target.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			hum.JumpHeight = 7.2
		end

		applyCarrySpeed(target)
	end)
end

--- Cek apakah sebuah rampasan boleh terjadi. Semua di sisi server.
local function isSnatchAllowed(actor, target)
	if not actor or not target or actor == target then return false end
	if not playerData[actor] or not playerData[target] then return false end

	-- akun baru kebal dari dirampas
	if target:GetAttribute("Protected") then return false end

	-- hewan yang sedang disembuhkan di klinik tidak bisa diambil
	if healing[target] then return false end

	local victimList = carriedBy[target]
	if not victimList or #victimList == 0 then return false end

	-- jarak harus dihitung dari sisi server, bukan percaya klien
	local actorChar = actor.Character
	local targetChar = target.Character
	local actorHrp = actorChar and actorChar:FindFirstChild("HumanoidRootPart")
	local targetHrp = targetChar and targetChar:FindFirstChild("HumanoidRootPart")
	if not actorHrp or not targetHrp then return false end
	if (actorHrp.Position - targetHrp.Position).Magnitude > Config.SnatchDistance then
		return false
	end

	return true
end

snatchEvent.OnServerEvent:Connect(function(actor, target)
	if not isSnatchAllowed(actor, target) then return end

	-- cooldown per pelaku
	local now = os.clock()
	if (now - (snatchCooldown[actor] or 0)) < Config.SnatchCooldown then
		return
	end
	snatchCooldown[actor] = now

	-- batas per menit: mencegah satu pemain menggrief terus-menerus
	local cutoff = os.time() - 60
	local recent = {}
	for _, stamp in ipairs(snatchHistory[actor] or {}) do
		if stamp > cutoff then
			table.insert(recent, stamp)
		end
	end
	snatchHistory[actor] = recent
	if #recent >= Config.SnatchMaxPerMinute then
		notify(actor, "Terlalu sering merampas. Tunggu sebentar.", "warn")
		return
	end
	table.insert(snatchHistory[actor], os.time())

	-- pelaku harus punya slot kosong
	local actorList = carriedBy[actor]
	if not actorList then
		actorList = {}
		carriedBy[actor] = actorList
	end
	if #actorList >= getCarrySlots(actor) then
		notify(actor, "Slot bawamu penuh, tidak bisa merampas.", "warn")
		return
	end

	-- ambil hewan pertama milik korban
	local victimList = carriedBy[target]
	local stolen = nil
	for _, model in ipairs(victimList) do
		if model.Parent then
			stolen = model
			break
		end
	end
	if not stolen then return end

	for index, model in ipairs(victimList) do
		if model == stolen then
			table.remove(victimList, index)
			break
		end
	end

	stolen:SetAttribute("CarriedBy", actor.UserId)
	table.insert(actorList, stolen)
	updateCarryAttrs(target)
	updateCarryAttrs(actor)

	-- langsung pindah ke bahu pelaku; Heartbeat akan merapikan sisanya
	local actorHrp = actor.Character and actor.Character:FindFirstChild("HumanoidRootPart")
	if actorHrp then
		stolen:PivotTo(actorHrp.CFrame * CFrame.new(0, 3.0, -0.3))
	end

	stunPlayer(target, Config.SnatchStunDuration)

	notify(target, actor.DisplayName .. " MERAMPAS hewanmu!", "warn")
	notify(actor, "Berhasil merampas " .. tostring(stolen:GetAttribute("Rarity"))
		.. " dari " .. target.DisplayName .. "!", "ok")
	snatchFx:FireClient(target, false)
	snatchFx:FireClient(actor, true)
end)

-------------------------------------------------
-- 11b. PENJAGA ZONA
-- NPC penjaga biome berbahaya. Tidak memakai Humanoid: seluruh model
-- digerakkan lewat PivotTo dari sisi server, jadi tidak ada antrian
-- fisika dan klien tidak bisa memanipulasinya.
--
-- Patroli -> mengejar pemain yang membawa hewan -> merebut satu hewan
-- -> kembali ke posisi jagaannya. Penjaga tidak pernah keluar jauh
-- dari zonanya, jadi begitu pemain lolos batas, dia aman.
-------------------------------------------------
local guardians = {}

local GUARDIAN_STONE = Color3.fromRGB(74, 76, 86)
local GUARDIAN_DARK  = Color3.fromRGB(46, 48, 56)
local GUARDIAN_EYE   = Color3.fromRGB(255, 64, 48)

--- Putar sudut perlahan supaya penjaga tidak berputar mendadak.
local function approachAngle(current, target, maxStep)
	local diff = (target - current + math.pi) % (math.pi * 2) - math.pi
	return current + math.clamp(diff, -maxStep, maxStep)
end

--- Membangun model penjaga sepenuhnya dari Part.
local function buildGuardianModel(biome, position)
	local accent = biome.Risk
		and Color3.fromRGB(255, 110, 90)
		or Color3.fromRGB(120, 220, 150)

	local model = Instance.new("Model")
	model.Name = "Penjaga_" .. biome.Key

	--- Tambah satu bagian tubuh.
	-- rot = rotasi dalam derajat (X, Y, Z)
	local function add(name, size, offset, color, material, shape, rot)
		local className = (shape == "Wedge") and "WedgePart" or "Part"
		local part = Instance.new(className)
		part.Name = name
		part.Size = size

		local cf = CFrame.new(position) * CFrame.new(offset)
		if rot then
			cf = cf * CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
		end
		part.CFrame = cf

		part.Anchored = true
		part.CanCollide = false
		part.Color = color
		part.Material = material or Enum.Material.Slate
		if className == "Part" and shape == "Ball" then
			part.Shape = Enum.PartType.Ball
		elseif className == "Part" and shape == "Cyl" then
			part.Shape = Enum.PartType.Cylinder
		end
		part.Parent = model
		return part
	end

	-- badan jadi poros seluruh model
	local torso = add("Torso", Vector3.new(2.2, 2.6, 1.3), Vector3.new(0, 3.0, 0),
		GUARDIAN_STONE, Enum.Material.Rock)
	model.PrimaryPart = torso

	-- kepala, mata menyala, tanduk
	add("Head", Vector3.new(1.5, 1.5, 1.5), Vector3.new(0, 4.9, -0.15),
		GUARDIAN_DARK, Enum.Material.Rock, "Ball")
	add("EyeL", Vector3.new(0.36, 0.36, 0.36), Vector3.new(-0.4, 5.0, -0.78),
		GUARDIAN_EYE, Enum.Material.Neon, "Ball")
	add("EyeR", Vector3.new(0.36, 0.36, 0.36), Vector3.new(0.4, 5.0, -0.78),
		GUARDIAN_EYE, Enum.Material.Neon, "Ball")
	add("HornL", Vector3.new(0.3, 0.9, 0.4), Vector3.new(-0.55, 5.75, 0.1),
		accent, Enum.Material.Slate, "Wedge")
	add("HornR", Vector3.new(0.3, 0.9, 0.4), Vector3.new(0.55, 5.75, 0.1),
		accent, Enum.Material.Slate, "Wedge")

	-- emblem dada
	add("Emblem", Vector3.new(0.6, 0.6, 0.6), Vector3.new(0, 3.3, -0.72),
		accent, Enum.Material.Neon, "Ball")

	-- bahu, lengan, dan tangan
	add("ShoulderL", Vector3.new(1.0, 1.0, 1.0), Vector3.new(-1.45, 3.9, 0),
		GUARDIAN_STONE, nil, "Ball")
	add("ShoulderR", Vector3.new(1.0, 1.0, 1.0), Vector3.new(1.45, 3.9, 0),
		GUARDIAN_STONE, nil, "Ball")
	add("ArmL", Vector3.new(2.6, 0.7, 0.7), Vector3.new(-1.6, 2.5, 0),
		GUARDIAN_DARK, nil, "Cyl", Vector3.new(0, 0, 90))
	add("ArmR", Vector3.new(2.6, 0.7, 0.7), Vector3.new(1.6, 2.5, 0),
		GUARDIAN_DARK, nil, "Cyl", Vector3.new(0, 0, 90))
	add("HandL", Vector3.new(0.75, 0.75, 0.75), Vector3.new(-1.6, 1.1, 0),
		GUARDIAN_STONE, nil, "Ball")
	add("HandR", Vector3.new(0.75, 0.75, 0.75), Vector3.new(1.6, 1.1, 0),
		GUARDIAN_STONE, nil, "Ball")

	-- pangkal tubuh yang meruncing ke bawah
	add("Waist", Vector3.new(1.7, 1.7, 1.7), Vector3.new(0, 1.4, 0),
		GUARDIAN_DARK, Enum.Material.Rock, "Cyl", Vector3.new(0, 0, 90))

	-- batu kecil yang melayang di sekitarnya
	add("ShardA", Vector3.new(0.5, 0.5, 0.5), Vector3.new(-2.3, 3.5, 0.4),
		accent, Enum.Material.Neon, "Ball")
	add("ShardB", Vector3.new(0.42, 0.42, 0.42), Vector3.new(2.3, 3.0, -0.5),
		accent, Enum.Material.Neon, "Ball")
	add("ShardC", Vector3.new(0.38, 0.38, 0.38), Vector3.new(0.4, 4.3, 1.9),
		accent, Enum.Material.Neon, "Ball")

	-- label di atas kepala
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Info"
	billboard.Size = UDim2.new(0, 170, 0, 46)
	billboard.StudsOffset = Vector3.new(0, 3.4, 0)
	billboard.MaxDistance = 150
	billboard.Parent = torso

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "Name"
	nameLabel.Size = UDim2.new(1, 0, 0.55, 0)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextScaled = true
	nameLabel.Text = "PENJAGA"
	nameLabel.TextColor3 = GUARDIAN_EYE
	nameLabel.TextStrokeTransparency = 0.35
	nameLabel.Parent = billboard

	local zoneLabel = Instance.new("TextLabel")
	zoneLabel.Name = "Zone"
	zoneLabel.Size = UDim2.new(1, 0, 0.45, 0)
	zoneLabel.Position = UDim2.new(0, 0, 0.55, 0)
	zoneLabel.BackgroundTransparency = 1
	zoneLabel.Font = Enum.Font.Gotham
	zoneLabel.TextScaled = true
	zoneLabel.Text = biome.Name
	zoneLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	zoneLabel.TextStrokeTransparency = 0.6
	zoneLabel.Parent = billboard

	return model
end

--- Pilih titik patroli acak, tetap di dalam biome miliknya.
local function guardianPickWaypoint(guardian)
	local cfg = Config.Guardians
	local biome = guardian.Biome

	local angle = math.random() * math.pi * 2
	local radius = math.random() * cfg.HomeRadius
	local x = guardian.Home.X + math.cos(angle) * radius
	local z = guardian.Home.Z + math.sin(angle) * radius

	-- batasi supaya tidak keluar dari cincin biome-nya sendiri
	local dist = math.sqrt(x * x + z * z)
	local minRadius = biome.MinRadius + 3
	local maxRadius = biome.MaxRadius - 3

	if dist > 0 and (dist < minRadius or dist > maxRadius) then
		local safeRadius = math.clamp(dist, minRadius, maxRadius)
		x = (x / dist) * safeRadius
		z = (z / dist) * safeRadius
	end

	guardian.Waypoint = Vector3.new(x, 0, z)
	guardian.WaitUntil = os.clock() + math.random(8, 22) / 10
end

--- Penjaga merebut satu hewan dari pemain yang ketangkap.
local function guardianCatch(guardian, victim)
	local cfg = Config.Guardians
	if os.clock() - (guardian.LastCatch or 0) < cfg.CatchCooldown then
		return
	end
	guardian.LastCatch = os.clock()

	local list = carriedBy[victim]
	if not list or #list == 0 then return end

	local stolen = nil
	for _, model in ipairs(list) do
		if model.Parent then
			stolen = model
			break
		end
	end
	if not stolen then return end

	for index, model in ipairs(list) do
		if model == stolen then
			table.remove(list, index)
			break
		end
	end

	stolen:SetAttribute("CarriedBy", 0)

	-- kembalikan ke titik spawn aslinya supaya bisa diselamatkan lagi
	local spawnPoint = activePets[stolen]
	if spawnPoint then
		stolen:PivotTo(spawnPoint.CFrame * CFrame.new(0, 0.2, 0)
			* CFrame.Angles(0, math.random() * math.pi * 2, 0))
		setPetBase(stolen, stolen:GetPivot())
	else
		removePet(stolen)
	end

	updateCarryAttrs(victim)
	stunPlayer(victim, cfg.StunDuration)

	snatchFx:FireClient(victim, false)
	notify(victim, "Penjaga " .. guardian.Biome.Name
		.. " merebut hewanmu dan mengembalikannya ke sarang!", "warn")
end

--- Gerakkan satu penjaga selama satu frame.
local function guardianUpdate(guardian, dt)
	local cfg = Config.Guardians
	guardian.Step += dt * (guardian.State == "Chase" and 2.6 or 1.1)

	local flat = Vector3.new(guardian.Pos.X, 0, guardian.Pos.Z)

	-- mulai mengejar kalau ada pemain pembawa hewan masuk jangkauan
	if guardian.State ~= "Chase" then
		for _, other in ipairs(Players:GetPlayers()) do
			if (other:GetAttribute("Carrying") or 0) < 1 then continue end

			local character = other.Character
			local hrp = character and character:FindFirstChild("HumanoidRootPart")
			if not hrp then continue end

			local target = Vector3.new(hrp.Position.X, 0, hrp.Position.Z)
			if (target - flat).Magnitude <= cfg.CatchRange then
				guardian.State = "Chase"
				guardian.Target = other
				guardian.Deadline = os.clock() + cfg.SearchTime
				break
			end
		end
	end

	if guardian.State == "Chase" then
		local target = guardian.Target
		local character = target and target.Character
		local hrp = character and character:FindFirstChild("HumanoidRootPart")
		local targetPos = hrp and Vector3.new(hrp.Position.X, 0, hrp.Position.Z)

		local targetRadius = 0
		if targetPos then
			targetRadius = math.sqrt(targetPos.X * targetPos.X + targetPos.Z * targetPos.Z)
		end

		-- berhenti mengejar kalau target lepas, tidak lagi membawa,
		-- waktu habis, atau sudah keluar dari biome-nya (lolos = aman)
		local stillChasing = targetPos
			and (target:GetAttribute("Carrying") or 0) >= 1
			and os.clock() <= guardian.Deadline
			and targetRadius >= guardian.Biome.MinRadius - 5
			and targetRadius <= guardian.Biome.MaxRadius + 5

		if not stillChasing then
			guardian.State = "Return"
			guardian.Target = nil
		else
			local toTarget = targetPos - flat
			local distance = toTarget.Magnitude

			if distance <= cfg.CatchDistance then
				guardianCatch(guardian, target)
				guardian.State = "Return"
				guardian.Target = nil
			else
				local direction = toTarget.Unit
				guardian.Pos = guardian.Pos + direction * cfg.ChaseSpeed * dt
				guardian.Yaw = approachAngle(
					guardian.Yaw,
					math.atan2(-direction.X, -direction.Z),
					4 * dt
				)
			end
		end
	end

	-- gerakan patroli / kembali; dijalankan terpisah supaya perpindahan
	-- status dari Chase ke Return tetap bergerak di frame yang sama
	if guardian.State ~= "Chase" then
		local goal = (guardian.State == "Return") and guardian.Home or guardian.Waypoint
		local toGoal = goal - flat
		local speed = (guardian.State == "Return")
			and (cfg.PatrolSpeed * 1.5)
			or cfg.PatrolSpeed

		if toGoal.Magnitude <= 2 then
			if guardian.State == "Return" then
				guardian.State = "Patrol"
				guardianPickWaypoint(guardian)
			elseif os.clock() >= guardian.WaitUntil then
				guardianPickWaypoint(guardian)
			end
		else
			local direction = toGoal.Unit
			guardian.Pos = guardian.Pos + direction * speed * dt
			guardian.Yaw = approachAngle(
				guardian.Yaw,
				math.atan2(-direction.X, -direction.Z),
				3 * dt
			)
		end
	end

	-- terapkan: melayang, sedikit mengayun, dan condong ke depan saat mengejar
	local hover = cfg.HoverHeight + math.sin(guardian.Step * 2.2) * 0.3
	local lean = (guardian.State == "Chase") and 0.18 or 0

	guardian.Model:PivotTo(
		CFrame.new(guardian.Pos.X, hover, guardian.Pos.Z)
			* CFrame.Angles(0, guardian.Yaw, 0)
			* CFrame.Angles(lean, 0, 0)
	)
end

--- Pasang penjaga untuk setiap biome yang ditandai di Config.
local function buildGuardians()
	if not Config.Guardians.Enabled then return end

	for _, biome in ipairs(Config.Biomes) do
		if not table.find(Config.Guardians.ZoneKeys, biome.Key) then continue end

		local angle = math.random() * math.pi * 2
		local radius = (biome.MinRadius + biome.MaxRadius) / 2
		local home = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)

		local model = buildGuardianModel(biome, home)
		model.Parent = workspace

		local guardian = {
			Model = model,
			Biome = biome,
			Home = home,
			Pos = home,
			Yaw = math.random() * math.pi * 2,
			State = "Patrol",
			Target = nil,
			Deadline = 0,
			WaitUntil = 0,
			Waypoint = home,
			LastCatch = 0,
			Step = math.random() * 10,
		}
		guardianPickWaypoint(guardian)
		table.insert(guardians, guardian)
	end
end

if Config.Guardians.Enabled then
	RunService.Heartbeat:Connect(function(dt)
		-- batasi waktu langkah supaya penjaga tidak melompat saat server lag
		if dt > 0.25 then
			dt = 0.25
		end

		for _, guardian in ipairs(guardians) do
			if guardian.Model.Parent then
				guardianUpdate(guardian, dt)
			end
		end
	end)
end

-------------------------------------------------
-- 12. SIKLUS PEMAIN
-------------------------------------------------
local function onPlayerAdded(player)
	loadData(player)

	carriedBy[player] = {}

	nextPlotIndex += 1
	local plotIndex = ((nextPlotIndex - 1) % Config.PlotCount) + 1
	playerPlot[player] = plotIndex

	local plot = plots[plotIndex]
	if plot then
		plot.OwnerLabel.Text = "Klinik " .. player.DisplayName
		plot.StatusLabel.Text = "@" .. player.Name
		plot.OwnerLabel.TextColor3 = plot.Color
	end

	player:SetAttribute("PlotIndex", plotIndex)
	updateCarryAttrs(player)

	-- dipasang lebih dulu supaya tetap aktif walau data gagal dimuat
	player.CharacterAdded:Connect(function(character)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid then
			humanoid.Died:Connect(function()
				dropAll(player, true)
			end)
			-- kecepatan awal mengikuti bobot hewan yang masih dibawa
			applyCarrySpeed(player)
		end
	end)

	local data = playerData[player]
	if not data then return end

	-- papan peringkat bawaan Roblox (tampil otomatis di menu pemain)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	leaderstats.Parent = player

	local lsCash = Instance.new("IntValue")
	lsCash.Name = "Cash"
	lsCash.Value = math.floor(data.Cash)
	lsCash.Parent = leaderstats

	local lsPets = Instance.new("IntValue")
	lsPets.Name = "Hewan"
	lsPets.Value = math.floor(data.Rescued)
	lsPets.Parent = leaderstats

	data.Leaderstats = leaderstats

	-- perlindungan akun baru: tidak bisa dirampas selama beberapa hari
	local isProtected = player.AccountAge < Config.NewbieProtectDays
	player:SetAttribute("Protected", isProtected)
	if isProtected then
		notify(player, "Akun baru: kamu aman dari rampasan sampai hari ke-"
			.. Config.NewbieProtectDays .. ".", "info")
	end

	-- reward harian, sekali per hari per akun
	local today = math.floor(os.time() / 86400)
	if (data.LastDaily or 0) ~= today then
		data.LastDaily = today
		data.Cash += Config.DailyReward
		player:SetAttribute("Cash", data.Cash)
		lsCash.Value = math.floor(data.Cash)
		notify(player, "Reward harian +" .. Config.DailyReward .. " Cash!", "cash")
		saveData(player)
	end
end

local function onPlayerRemoving(player)
	dropAll(player, false)

	-- hancurkan hewan yang sedang disembuhkan; callback task.delay akan batal
	local pending = healingPets[player]
	if pending then
		healingPets[player] = nil
		healing[player] = nil
		for _, model in ipairs(pending) do
			removePet(model)
		end
		task.delay(Config.RespawnDelay, function()
			spawnPet()
		end)
	end

	saveData(player)

	playerData[player] = nil
	carriedBy[player] = nil
	healing[player] = nil
	healingPets[player] = nil
	playerPlot[player] = nil
	stunUntil[player] = nil
	snatchCooldown[player] = nil
	snatchHistory[player] = nil
end

-------------------------------------------------
-- 13. INIT
-------------------------------------------------
buildMap()
buildPlots()
buildGuardians()

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

-- pemain yang sudah ada sebelum script jalan (kasus main solo di Studio)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(function()
		onPlayerAdded(player)
	end)
end

-- isi map dengan hewan
for _ = 1, Config.PetCount do
	spawnPet()
end

-- autosave berkala
task.spawn(function()
	while true do
		task.wait(Config.AutoSaveEvery)
		for _, player in ipairs(Players:GetPlayers()) do
			saveData(player)
		end
	end
end)

-- simpan semua saat server ditutup
game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		saveData(player)
	end
	task.wait(1)
end)

print("[PetRescue] Server siap. " .. Config.PetCount .. " hewan di map.")
