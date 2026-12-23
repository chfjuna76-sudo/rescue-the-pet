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
-------------------------------------------------
local DARK = Color3.fromRGB(25, 25, 30)

local SPECIES = {
	Dog = {
		Scale = 1.0,
		Parts = {
			{ S = Vector3.new(1.10, 1.10, 2.20), O = Vector3.new(0, 1.00, 0),      Primary = true },
			{ S = Vector3.new(1.00, 1.00, 1.00), O = Vector3.new(0, 1.55, -1.50) },
			{ S = Vector3.new(0.45, 0.40, 0.50), O = Vector3.new(0, 1.35, -2.10) },
			{ S = Vector3.new(0.22, 0.50, 0.28), O = Vector3.new(-0.36, 2.10, -1.45) },
			{ S = Vector3.new(0.22, 0.50, 0.28), O = Vector3.new(0.36, 2.10, -1.45) },
			{ S = Vector3.new(0.18, 0.20, 0.15), O = Vector3.new(-0.25, 1.70, -1.98), Dark = true },
			{ S = Vector3.new(0.18, 0.20, 0.15), O = Vector3.new(0.25, 1.70, -1.98),  Dark = true },
			{ S = Vector3.new(0.30, 0.90, 0.30), O = Vector3.new(-0.35, 0.45, -0.75) },
			{ S = Vector3.new(0.30, 0.90, 0.30), O = Vector3.new(0.35, 0.45, -0.75) },
			{ S = Vector3.new(0.30, 0.90, 0.30), O = Vector3.new(-0.35, 0.45, 0.75) },
			{ S = Vector3.new(0.30, 0.90, 0.30), O = Vector3.new(0.35, 0.45, 0.75) },
			{ S = Vector3.new(0.25, 0.25, 0.90), O = Vector3.new(0, 1.50, 1.35), R = Vector3.new(-40, 0, 0) },
		},
	},

	Cat = {
		Scale = 0.85,
		Parts = {
			{ S = Vector3.new(1.00, 0.95, 2.00), O = Vector3.new(0, 0.90, 0),      Primary = true },
			{ S = Vector3.new(0.90, 0.90, 0.90), O = Vector3.new(0, 1.40, -1.35) },
			{ S = Vector3.new(0.35, 0.30, 0.35), O = Vector3.new(0, 1.25, -1.85) },
			{ S = Vector3.new(0.20, 0.60, 0.22), O = Vector3.new(-0.30, 2.00, -1.30) },
			{ S = Vector3.new(0.20, 0.60, 0.22), O = Vector3.new(0.30, 2.00, -1.30) },
			{ S = Vector3.new(0.16, 0.18, 0.14), O = Vector3.new(-0.22, 1.55, -1.78), Dark = true },
			{ S = Vector3.new(0.16, 0.18, 0.14), O = Vector3.new(0.22, 1.55, -1.78),  Dark = true },
			{ S = Vector3.new(0.26, 0.80, 0.26), O = Vector3.new(-0.32, 0.40, -0.65) },
			{ S = Vector3.new(0.26, 0.80, 0.26), O = Vector3.new(0.32, 0.40, -0.65) },
			{ S = Vector3.new(0.26, 0.80, 0.26), O = Vector3.new(-0.32, 0.40, 0.65) },
			{ S = Vector3.new(0.26, 0.80, 0.26), O = Vector3.new(0.32, 0.40, 0.65) },
			{ S = Vector3.new(0.20, 0.20, 1.40), O = Vector3.new(0, 1.35, 1.45), R = Vector3.new(-55, 0, 0) },
		},
	},

	Bunny = {
		Scale = 0.90,
		Parts = {
			{ S = Vector3.new(1.10, 1.05, 1.80), O = Vector3.new(0, 1.05, 0),      Primary = true },
			{ S = Vector3.new(0.85, 0.85, 0.85), O = Vector3.new(0, 1.65, -1.25) },
			{ S = Vector3.new(0.30, 0.28, 0.30), O = Vector3.new(0, 1.50, -1.70) },
			{ S = Vector3.new(0.24, 1.20, 0.20), O = Vector3.new(-0.26, 2.75, -1.20), R = Vector3.new(0, 0, 8) },
			{ S = Vector3.new(0.24, 1.20, 0.20), O = Vector3.new(0.26, 2.75, -1.20),  R = Vector3.new(0, 0, -8) },
			{ S = Vector3.new(0.15, 0.17, 0.13), O = Vector3.new(-0.20, 1.80, -1.63), Dark = true },
			{ S = Vector3.new(0.15, 0.17, 0.13), O = Vector3.new(0.20, 1.80, -1.63),  Dark = true },
			{ S = Vector3.new(0.26, 0.75, 0.26), O = Vector3.new(-0.34, 0.38, -0.55) },
			{ S = Vector3.new(0.26, 0.75, 0.26), O = Vector3.new(0.34, 0.38, -0.55) },
			{ S = Vector3.new(0.26, 0.75, 0.26), O = Vector3.new(-0.34, 0.38, 0.55) },
			{ S = Vector3.new(0.26, 0.75, 0.26), O = Vector3.new(0.34, 0.38, 0.55) },
			{ S = Vector3.new(0.55, 0.55, 0.55), O = Vector3.new(0, 1.35, 1.05), Ball = true },
		},
	},
}

local function buildPet(species, rarity, rootCFrame)
	local def = SPECIES[species] or SPECIES.Dog
	local scale = def.Scale

	local model = Instance.new("Model")
	model.Name = rarity.Name .. "_" .. species

	for _, spec in ipairs(def.Parts) do
		local part = Instance.new("Part")
		part.Name = spec.Primary and "Body" or "P"
		part.Size = spec.S * scale
		part.CFrame = rootCFrame * CFrame.new(spec.O * scale)

		if spec.R then
			part.CFrame = part.CFrame * CFrame.Angles(math.rad(spec.R.X), math.rad(spec.R.Y), math.rad(spec.R.Z))
		end

		part.Anchored = true
		part.CanCollide = false
		part.Material = Enum.Material.SmoothPlastic
		part.Color = spec.Dark and DARK or rarity.Color

		if spec.Ball then
			part.Shape = Enum.PartType.Ball
		end

		part.Parent = model

		if spec.Primary then
			model.PrimaryPart = part
		end
	end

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
	model:SetAttribute("CarriedBy", 0)

	return model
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

	notify(player, "Berhasil diselamatkan. Bawa ke klinikmu!", "ok")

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

	for _, model in ipairs(list) do
		if model.Parent then
			model:SetAttribute("CarriedBy", 0)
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
	local rootCFrame = spawnPoint.CFrame * CFrame.Angles(0, math.rad(math.random(0, 359)), 0)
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

local function buildTree(position)
	local trunk = Instance.new("Part")
	trunk.Name = "Trunk"
	trunk.Shape = Enum.PartType.Cylinder
	trunk.Size = Vector3.new(10, 2.5, 2.5)
	trunk.CFrame = CFrame.new(position + Vector3.new(0, 5, 0)) * CFrame.Angles(0, 0, math.rad(90))
	trunk.Anchored = true
	trunk.Color = Color3.fromRGB(110, 78, 55)
	trunk.Material = Enum.Material.Wood
	trunk.Parent = workspace

	local top = position + Vector3.new(0, 10, 0)
	for i = 1, 3 do
		local leaf = Instance.new("Part")
		leaf.Name = "Leaf"
		leaf.Shape = Enum.PartType.Ball
		local size = 12 - i * 1.8
		leaf.Size = Vector3.new(size, size, size)
		leaf.CFrame = CFrame.new(top + Vector3.new(math.cos(i * 2.1) * 2.2, i * 2.0, math.sin(i * 2.1) * 2.2))
		leaf.Anchored = true
		leaf.Color = Color3.fromRGB(60 + i * 12, 140 + i * 14, 70 + i * 8)
		leaf.Material = Enum.Material.Grass
		leaf.Parent = workspace
	end
end

local function buildMap()
	setupLighting()

	-- tanah
	local ground = Instance.new("Part")
	ground.Name = "Ground"
	ground.Size = Vector3.new(Config.MapSize, 1, Config.MapSize)
	ground.Position = Vector3.new(0, -0.5, 0)
	ground.Anchored = true
	ground.Color = Color3.fromRGB(96, 168, 92)
	ground.Material = Enum.Material.Grass
	ground.Parent = workspace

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

	-- pohon
	for i = 1, Config.TreeCount do
		local angle = math.rad((i / Config.TreeCount) * 360 + math.random(-8, 8))
		local radius = math.random(60, 155)
		local x = math.cos(angle) * radius
		local z = math.sin(angle) * radius
		if math.abs(x) > 40 or math.abs(z) > 40 then
			buildTree(Vector3.new(x, 0, z))
		end
	end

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

	local originalSpeed = humanoid.WalkSpeed
	local originalJump = humanoid.JumpHeight
	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 0

	task.delay(duration, function()
		local char = target.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			hum.WalkSpeed = originalSpeed
			hum.JumpHeight = originalJump
		end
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
	snatchCooldown[player] = nil
	snatchHistory[player] = nil
end

-------------------------------------------------
-- 13. INIT
-------------------------------------------------
buildMap()
buildPlots()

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
