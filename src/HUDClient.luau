--!nonstrict
--[[
	HUDClient.luau
	Letak di Studio: StarterPlayer > StarterPlayerScripts -> LocalScript bernama "HUDClient"

	Seluruh tampilan layar dibangun dari kode. Tidak perlu mendesain GUI di Studio.
	Tata letak menyesuaikan ukuran layar supaya aman di HP.
]]

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService      = game:GetService("TweenService")
local RunService        = game:GetService("RunService")

local player    = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Config      = require(ReplicatedStorage:WaitForChild("Config"))
local remotes     = ReplicatedStorage:WaitForChild("Remotes")
local notifyEvent = remotes:WaitForChild("Notify")
local buyFunction = remotes:WaitForChild("BuyUpgrade")
local snatchEvent = remotes:WaitForChild("Snatch")
local snatchFx    = remotes:WaitForChild("SnatchFx")
local shopOpenEvent = remotes:WaitForChild("ShopOpen")

-------------------------------------------------
-- WARNA
-------------------------------------------------
local C = {
	Panel      = Color3.fromRGB(22, 24, 32),
	PanelLight = Color3.fromRGB(34, 37, 48),
	Accent     = Color3.fromRGB(90, 230, 150),
	Gold       = Color3.fromRGB(255, 210, 80),
	Text       = Color3.fromRGB(245, 245, 248),
	Muted      = Color3.fromRGB(170, 175, 190),
	Danger     = Color3.fromRGB(255, 120, 90),
	Dark       = Color3.fromRGB(40, 30, 5),
}

local TOAST_COLORS = {
	info   = Color3.fromRGB(110, 175, 255),
	ok     = Color3.fromRGB(90, 230, 150),
	warn   = Color3.fromRGB(255, 130, 95),
	cash   = Color3.fromRGB(255, 210, 80),
	legend = Color3.fromRGB(255, 105, 180),
}

-------------------------------------------------
-- BANTUAN
-------------------------------------------------
local function round(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 12)
	corner.Parent = instance
end

local function stroke(instance, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1.5
	s.Transparency = 0.3
	s.Parent = instance
	return s
end

local function makeLabel(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.Gotham
	l.TextColor3 = C.Text
	l.TextScaled = false
	l.TextWrapped = true
	for key, value in pairs(props) do
		l[key] = value
	end
	l.Parent = parent
	return l
end

local function formatNumber(value)
	local n = math.floor(tonumber(value) or 0)
	local text = tostring(math.abs(n))
	local grouped = (text:reverse():gsub("(%d%d%d)", "%1,")):reverse():gsub("^,", "")
	if n < 0 then
		return "-" .. grouped
	end
	return grouped
end

local function getViewport()
	local camera = workspace.CurrentCamera
	if camera then
		return camera.ViewportSize
	end
	return Vector2.new(1024, 768)
end

-------------------------------------------------
-- SCREEN GUI
-------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "PetRescueHUD"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

-- ===== CASH (kanan atas) =====
local cashFrame = Instance.new("Frame")
cashFrame.Name = "CashFrame"
cashFrame.AnchorPoint = Vector2.new(1, 0)
cashFrame.Position = UDim2.new(1, -12, 0, 12)
cashFrame.Size = UDim2.new(0, 190, 0, 54)
cashFrame.BackgroundColor3 = C.Panel
cashFrame.BackgroundTransparency = 0.12
cashFrame.Parent = gui
round(cashFrame, 14)
stroke(cashFrame, C.Gold, 2)

makeLabel(cashFrame, {
	Name = "Icon",
	Size = UDim2.new(0, 40, 0, 40),
	Position = UDim2.new(0, 7, 0, 7),
	Font = Enum.Font.GothamBold,
	Text = "$",
	TextColor3 = C.Gold,
	TextSize = 26,
})

local cashValue = makeLabel(cashFrame, {
	Name = "Value",
	Size = UDim2.new(1, -58, 0, 24),
	Position = UDim2.new(0, 50, 0, 6),
	Font = Enum.Font.GothamBold,
	Text = "0",
	TextSize = 22,
	TextXAlignment = Enum.TextXAlignment.Left,
})

makeLabel(cashFrame, {
	Name = "Caption",
	Size = UDim2.new(1, -58, 0, 16),
	Position = UDim2.new(0, 50, 0, 31),
	Text = "Cash",
	TextColor3 = C.Muted,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
})

-- ===== NOTIFIKASI (tengah, di bawah cash) =====
local toastContainer = Instance.new("Frame")
toastContainer.Name = "Toasts"
toastContainer.AnchorPoint = Vector2.new(0.5, 0)
toastContainer.Position = UDim2.new(0.5, 0, 0, 76)
toastContainer.Size = UDim2.new(0, 420, 0, 320)
toastContainer.BackgroundTransparency = 1
toastContainer.Parent = gui

local toastLayout = Instance.new("UIListLayout")
toastLayout.SortOrder = Enum.SortOrder.LayoutOrder
toastLayout.Padding = UDim.new(0, 8)
toastLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
toastLayout.Parent = toastContainer

local toastCounter = 0

local function toast(message, kind)
	toastCounter += 1
	local color = TOAST_COLORS[kind] or TOAST_COLORS.info

	local frame = Instance.new("Frame")
	frame.Name = "Toast" .. toastCounter
	frame.LayoutOrder = toastCounter
	frame.Size = UDim2.new(1, 0, 0, 46)
	frame.BackgroundColor3 = C.Panel
	frame.BackgroundTransparency = 1
	frame.Parent = toastContainer
	round(frame, 12)

	local s = stroke(frame, color, 2)
	s.Transparency = 1

	local text = makeLabel(frame, {
		Name = "Text",
		Size = UDim2.new(1, -24, 1, 0),
		Position = UDim2.new(0, 12, 0, 0),
		Font = Enum.Font.GothamBold,
		Text = message,
		TextColor3 = color,
		TextSize = 17,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Center,
	})

	local inInfo = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(frame, inInfo, { BackgroundTransparency = 0.12 }):Play()
	TweenService:Create(s, inInfo, { Transparency = 0.3 }):Play()
	TweenService:Create(text, inInfo, { TextTransparency = 0, TextStrokeTransparency = 0.6 }):Play()

	task.delay(3.2, function()
		local outInfo = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local t1 = TweenService:Create(frame, outInfo, { BackgroundTransparency = 1 })
		local t2 = TweenService:Create(s, outInfo, { Transparency = 1 })
		local t3 = TweenService:Create(text, outInfo, { TextTransparency = 1 })
		t1:Play()
		t2:Play()
		t3:Play()
		t1.Completed:Wait()
		if frame.Parent then
			frame:Destroy()
		end
	end)
end

--- Kilat layar penuh sebagai umpan balik instan saat dirampas / merampas.
local function flash(color)
	local frame = Instance.new("Frame")
	frame.Name = "Flash"
	frame.Size = UDim2.new(1, 0, 1, 0)
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = 0.88
	frame.ZIndex = 9
	frame.Parent = gui

	TweenService:Create(
		frame,
		TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	):Play()

	task.delay(0.45, function()
		if frame.Parent then
			frame:Destroy()
		end
	end)
end

-- ===== STATUS: BAWA + BIL SEMBUH (bawah) =====
local statusFrame = Instance.new("Frame")
statusFrame.Name = "Status"
statusFrame.AnchorPoint = Vector2.new(0.5, 1)
statusFrame.Position = UDim2.new(0.5, 0, 1, -18)
statusFrame.Size = UDim2.new(0, 320, 0, 96)
statusFrame.BackgroundColor3 = C.Panel
statusFrame.BackgroundTransparency = 0.12
statusFrame.Parent = gui
round(statusFrame, 14)
stroke(statusFrame, C.Accent, 2)

local carryText = makeLabel(statusFrame, {
	Name = "Carry",
	Size = UDim2.new(1, -24, 0, 26),
	Position = UDim2.new(0, 12, 0, 10),
	Font = Enum.Font.GothamBold,
	Text = "Membawa 0/1",
	TextSize = 18,
	TextXAlignment = Enum.TextXAlignment.Left,
})

local carryHint = makeLabel(statusFrame, {
	Name = "CarryHint",
	Size = UDim2.new(1, -24, 0, 18),
	Position = UDim2.new(0, 12, 0, 36),
	Text = "Cari hewan, lalu tekan Rescue",
	TextColor3 = C.Muted,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
})

-- kecepatan jalan saat membawa: hewan berat = lebih lambat
local speedLabel = makeLabel(statusFrame, {
	Name = "Speed",
	Size = UDim2.new(0, 160, 0, 26),
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -12, 0, 10),
	Font = Enum.Font.GothamBold,
	Text = "",
	TextColor3 = C.Accent,
	TextSize = 14,
	TextXAlignment = Enum.TextXAlignment.Right,
	Visible = false,
})

local healTrack = Instance.new("Frame")
healTrack.Name = "HealTrack"
healTrack.AnchorPoint = Vector2.new(0, 0)
healTrack.Size = UDim2.new(1, -24, 0, 22)
healTrack.Position = UDim2.new(0, 12, 1, -34)
healTrack.BackgroundColor3 = C.PanelLight
healTrack.ClipsDescendants = true
healTrack.Visible = false
healTrack.Parent = statusFrame
round(healTrack, 8)

local healFill = Instance.new("Frame")
healFill.Name = "Fill"
healFill.Size = UDim2.new(0, 0, 1, 0)
healFill.BackgroundColor3 = C.Accent
healFill.Parent = healTrack
round(healFill, 8)

-- teks di luar track supaya tetap terbaca saat bar masih kosong
local healText = makeLabel(statusFrame, {
	Name = "HealText",
	Size = UDim2.new(1, -36, 0, 22),
	Position = UDim2.new(0, 18, 1, -34),
	Font = Enum.Font.GothamBold,
	Text = "Menyembuhkan...",
	TextColor3 = C.Text,
	TextSize = 13,
	TextStrokeTransparency = 0.4,
	TextXAlignment = Enum.TextXAlignment.Center,
	Visible = false,
})

-- ===== TOMBOL TOKO (kanan bawah) =====
local shopButton = Instance.new("TextButton")
shopButton.Name = "ShopButton"
shopButton.AnchorPoint = Vector2.new(1, 1)
shopButton.Position = UDim2.new(1, -14, 1, -18)
shopButton.Size = UDim2.new(0, 132, 0, 54)
shopButton.BackgroundColor3 = C.Gold
shopButton.Font = Enum.Font.GothamBold
shopButton.Text = "TOKO"
shopButton.TextColor3 = C.Dark
shopButton.TextSize = 20
shopButton.AutoButtonColor = true
shopButton.Parent = gui
round(shopButton, 14)

-- ===== CHIP ZONA (tengah atas) =====
local zoneChip = Instance.new("Frame")
zoneChip.Name = "ZoneChip"
zoneChip.AnchorPoint = Vector2.new(0.5, 0)
zoneChip.Position = UDim2.new(0.5, -90, 0, 12)
zoneChip.Size = UDim2.new(0, 280, 0, 54)
zoneChip.BackgroundColor3 = C.Panel
zoneChip.BackgroundTransparency = 0.12
zoneChip.Visible = false
zoneChip.Parent = gui
round(zoneChip, 14)
local zoneStroke = stroke(zoneChip, C.Accent, 2)

local zoneTitle = makeLabel(zoneChip, {
	Name = "Title",
	Size = UDim2.new(1, -24, 0, 24),
	Position = UDim2.new(0, 12, 0, 6),
	Font = Enum.Font.GothamBold,
	Text = "",
	TextColor3 = C.Text,
	TextSize = 17,
	TextXAlignment = Enum.TextXAlignment.Left,
})

local zoneSub = makeLabel(zoneChip, {
	Name = "Sub",
	Size = UDim2.new(1, -24, 0, 18),
	Position = UDim2.new(0, 12, 0, 30),
	Text = "",
	TextColor3 = C.Muted,
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
})

-- ===== TOMBOL RAMPAS (muncul saat ada pemain membawa di dekatmu) =====
local snatchButton = Instance.new("TextButton")
snatchButton.Name = "SnatchButton"
snatchButton.AnchorPoint = Vector2.new(0.5, 1)
snatchButton.Position = UDim2.new(0.5, 0, 1, -130)
snatchButton.Size = UDim2.new(0, 260, 0, 52)
snatchButton.BackgroundColor3 = C.Danger
snatchButton.Font = Enum.Font.GothamBold
snatchButton.Text = "RAMPAS"
snatchButton.TextColor3 = Color3.fromRGB(255, 255, 255)
snatchButton.TextSize = 20
snatchButton.Visible = false
snatchButton.Parent = gui
round(snatchButton, 14)
stroke(snatchButton, Color3.fromRGB(255, 255, 255), 2)

-- ===== PANDUAN (hilang sendiri, bisa diklik untuk tutup) =====
local hintFrame = Instance.new("TextButton")
hintFrame.Name = "Hint"
hintFrame.AnchorPoint = Vector2.new(0.5, 0.5)
hintFrame.Position = UDim2.new(0.5, 0, 0.45, 0)
hintFrame.Size = UDim2.new(0, 400, 0, 180)
hintFrame.BackgroundColor3 = C.Panel
hintFrame.BackgroundTransparency = 0.08
hintFrame.Text = ""
hintFrame.AutoButtonColor = false
hintFrame.Parent = gui
round(hintFrame, 16)
local hintStroke = stroke(hintFrame, C.Accent, 2)

local hintTitle = makeLabel(hintFrame, {
	Name = "Title",
	Size = UDim2.new(1, -32, 0, 34),
	Position = UDim2.new(0, 16, 0, 14),
	Font = Enum.Font.GothamBold,
	Text = "Cara Main",
	TextColor3 = C.Accent,
	TextSize = 24,
	TextXAlignment = Enum.TextXAlignment.Left,
})

local hintBody = makeLabel(hintFrame, {
	Name = "Body",
	Size = UDim2.new(1, -32, 0, 104),
	Position = UDim2.new(0, 16, 0, 54),
	Text = "1. Cari hewan yang terluka di map\n2. Dekat, lalu tekan Rescue\n3. Bawa ke klinik berwarna milikmu\n4. Dapat Cash, beli upgrade di TOKO",
	TextSize = 16,
	TextYAlignment = Enum.TextYAlignment.Top,
	TextXAlignment = Enum.TextXAlignment.Left,
	LineHeight = 1.35,
})

local hintDismissed = false

local function hideHint()
	if hintDismissed then return end
	hintDismissed = true

	local outInfo = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local t = TweenService:Create(hintFrame, outInfo, { BackgroundTransparency = 1 })
	TweenService:Create(hintTitle, outInfo, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	TweenService:Create(hintBody, outInfo, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	TweenService:Create(hintStroke, outInfo, { Transparency = 1 }):Play()
	t:Play()
	t.Completed:Wait()
	hintFrame.Visible = false
end

hintFrame.MouseButton1Click:Connect(hideHint)
task.delay(25, hideHint)

-- ===== PANEL TOKO =====
local shopBackdrop = Instance.new("TextButton")
shopBackdrop.Name = "ShopBackdrop"
shopBackdrop.Size = UDim2.new(1, 0, 1, 0)
shopBackdrop.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
shopBackdrop.BackgroundTransparency = 1
shopBackdrop.Text = ""
shopBackdrop.AutoButtonColor = false
shopBackdrop.Visible = false
shopBackdrop.Parent = gui

local shopPanel = Instance.new("Frame")
shopPanel.Name = "ShopPanel"
shopPanel.AnchorPoint = Vector2.new(0.5, 0.5)
shopPanel.Position = UDim2.new(0.5, 0, 0.5, 0)
shopPanel.Size = UDim2.new(0, 460, 0, 400)
shopPanel.BackgroundColor3 = C.Panel
shopPanel.BackgroundTransparency = 0.05
shopPanel.Visible = false
shopPanel.Parent = gui
round(shopPanel, 18)
stroke(shopPanel, C.Gold, 2.5)

makeLabel(shopPanel, {
	Name = "Title",
	Size = UDim2.new(1, -80, 0, 44),
	Position = UDim2.new(0, 20, 0, 14),
	Font = Enum.Font.GothamBold,
	Text = "TOKO UPGRADE",
	TextColor3 = C.Gold,
	TextSize = 26,
	TextXAlignment = Enum.TextXAlignment.Left,
})

local closeButton = Instance.new("TextButton")
closeButton.Name = "Close"
closeButton.AnchorPoint = Vector2.new(1, 0)
closeButton.Position = UDim2.new(1, -14, 0, 12)
closeButton.Size = UDim2.new(0, 44, 0, 44)
closeButton.BackgroundColor3 = C.PanelLight
closeButton.Font = Enum.Font.GothamBold
closeButton.Text = "X"
closeButton.TextColor3 = C.Danger
closeButton.TextSize = 22
closeButton.Parent = shopPanel
round(closeButton, 12)

local shopCash = makeLabel(shopPanel, {
	Name = "Cash",
	Size = UDim2.new(1, -40, 0, 22),
	Position = UDim2.new(0, 20, 0, 58),
	Font = Enum.Font.GothamBold,
	Text = "Cash: 0",
	TextColor3 = C.Gold,
	TextSize = 17,
	TextXAlignment = Enum.TextXAlignment.Left,
})

local rowsContainer = Instance.new("ScrollingFrame")
rowsContainer.Name = "Rows"
rowsContainer.Size = UDim2.new(1, -32, 1, -104)
rowsContainer.Position = UDim2.new(0, 16, 0, 88)
rowsContainer.BackgroundTransparency = 1
rowsContainer.BorderSizePixel = 0
rowsContainer.ScrollBarThickness = 6
rowsContainer.ScrollBarImageColor3 = C.Gold
rowsContainer.CanvasSize = UDim2.new(0, 0, 0, 0)
rowsContainer.AutomaticCanvasSize = Enum.AutomaticSize.Y
rowsContainer.ScrollingDirection = Enum.ScrollingDirection.Y
rowsContainer.Parent = shopPanel

local rowsLayout = Instance.new("UIListLayout")
rowsLayout.SortOrder = Enum.SortOrder.LayoutOrder
rowsLayout.Padding = UDim.new(0, 10)
rowsLayout.Parent = rowsContainer

local rowRefs = {}

-- dideklarasi dulu supaya bisa dipanggil dari dalam buildRow
local refreshShop

local function buildRow(def, order)
	local row = Instance.new("Frame")
	row.Name = def.Key
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 92)
	row.BackgroundColor3 = C.PanelLight
	row.Parent = rowsContainer
	round(row, 12)

	makeLabel(row, {
		Name = "Title",
		Size = UDim2.new(1, -150, 0, 24),
		Position = UDim2.new(0, 14, 0, 10),
		Font = Enum.Font.GothamBold,
		Text = def.Name,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	local level = makeLabel(row, {
		Name = "Level",
		Size = UDim2.new(0, 120, 0, 24),
		Position = UDim2.new(1, -134, 0, 10),
		Font = Enum.Font.GothamBold,
		Text = "Lv 0/" .. def.MaxLevel,
		TextColor3 = C.Accent,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	makeLabel(row, {
		Name = "Desc",
		Size = UDim2.new(1, -150, 0, 44),
		Position = UDim2.new(0, 14, 0, 38),
		Text = def.Desc,
		TextColor3 = C.Muted,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	})

	local buy = Instance.new("TextButton")
	buy.Name = "Buy"
	buy.AnchorPoint = Vector2.new(1, 1)
	buy.Position = UDim2.new(1, -12, 1, -12)
	buy.Size = UDim2.new(0, 126, 0, 42)
	buy.BackgroundColor3 = C.Gold
	buy.Font = Enum.Font.GothamBold
	buy.Text = "BELI"
	buy.TextColor3 = C.Dark
	buy.TextSize = 15
	buy.Parent = row
	round(buy, 10)

	buy.MouseButton1Click:Connect(function()
		-- pcall mengembalikan (ok, nilai1, nilai2)
		local ok, success, message = pcall(function()
			return buyFunction:InvokeServer(def.Key)
		end)

		if not ok then
			toast("Gagal membeli. Coba lagi.", "warn")
			return
		end

		if success then
			toast(def.Name .. " naik level!", "ok")
		else
			toast(tostring(message or "Gagal membeli"), "warn")
		end

		if refreshShop then
			refreshShop()
		end
	end)

	rowRefs[def.Key] = { Level = level, Buy = buy, Def = def }
end

refreshShop = function()
	shopCash.Text = "Cash: " .. formatNumber(player:GetAttribute("Cash") or 0)

	for _, ref in pairs(rowRefs) do
		local def = ref.Def
		local level = player:GetAttribute("Upg_" .. def.Key) or 0
		ref.Level.Text = "Lv " .. level .. "/" .. def.MaxLevel

		if level >= def.MaxLevel then
			ref.Buy.Text = "MAKSIMAL"
			ref.Buy.BackgroundColor3 = C.PanelLight
			ref.Buy.TextColor3 = C.Muted
			ref.Buy.Active = false
			ref.Buy.AutoButtonColor = false
		else
			local cost = Config.GetUpgradeCost(def, level)
			ref.Buy.Text = "BELI  " .. formatNumber(cost)
			ref.Buy.BackgroundColor3 = C.Gold
			ref.Buy.TextColor3 = C.Dark
			ref.Buy.Active = true
			ref.Buy.AutoButtonColor = true
		end
	end
end

for order, def in ipairs(Config.Upgrades) do
	buildRow(def, order)
end

local function setShopOpen(open)
	shopPanel.Visible = open
	shopBackdrop.Visible = open
	if open then
		hideHint()
		refreshShop()
	end
end

shopButton.MouseButton1Click:Connect(function()
	setShopOpen(not shopPanel.Visible)
end)
closeButton.MouseButton1Click:Connect(function()
	setShopOpen(false)
end)
shopBackdrop.MouseButton1Click:Connect(function()
	setShopOpen(false)
end)

-- kios di map meminta klien membuka panel toko
shopOpenEvent.OnClientEvent:Connect(function()
	setShopOpen(true)
end)

-------------------------------------------------
-- TATA LAYOUT RESPONSIF
-------------------------------------------------
local shopButtonWidth = 132

local function applyLayout()
	local vp = getViewport()
	local narrow = vp.X < 700

	shopButtonWidth = narrow and 110 or 132
	shopButton.Size = UDim2.new(0, shopButtonWidth, 0, 54)
	snatchButton.Size = UDim2.new(0, math.min(260, vp.X - 32), 0, 52)

	cashFrame.Size = UDim2.new(0, math.clamp(vp.X * 0.32, 150, 200), 0, 54)
	toastContainer.Size = UDim2.new(0, math.min(420, vp.X - 24), 0, 320)

	-- panel bawah: sisakan ruang untuk tombol toko di kanan
	local statusWidth = math.clamp(vp.X - (shopButtonWidth + 40), 200, 320)
	statusFrame.Size = UDim2.new(0, statusWidth, 0, 96)

	local naturalRight = (vp.X / 2) + (statusWidth / 2)
	local allowedRight = vp.X - shopButtonWidth - 26
	local shift = math.max(0, naturalRight - allowedRight)
	statusFrame.Position = UDim2.new(0.5, -shift, 1, -18)

	shopPanel.Size = UDim2.new(
		0, math.min(460, vp.X - 32),
		0, math.min(400, vp.Y - 70)
	)

	-- chip zona disesuaikan supaya tidak tertimpa frame cash di kanan atas
	local cashWidth = math.clamp(vp.X * 0.32, 150, 200)
	local zoneWidth = math.clamp(vp.X - cashWidth - 40, 140, 300)
	zoneChip.Size = UDim2.new(0, zoneWidth, 0, 54)
	zoneChip.Position = UDim2.new(0.5, -(cashWidth / 2) - 6, 0, 12)

	hintFrame.Size = UDim2.new(0, math.min(400, vp.X - 32), 0, 180)
end

local function hookCamera()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(applyLayout)
	end
	applyLayout()
end

hookCamera()
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookCamera)

-------------------------------------------------
-- UPDATE HIDUP
-------------------------------------------------
local function refreshCash()
	local amount = formatNumber(player:GetAttribute("Cash") or 0)
	cashValue.Text = amount
	if shopPanel.Visible then
		shopCash.Text = "Cash: " .. amount
	end
end

local function refreshCarry()
	local current = player:GetAttribute("Carrying") or 0
	local maximum = player:GetAttribute("CarryMax") or 1
	carryText.Text = "Membawa " .. current .. "/" .. maximum

	-- bobot dan kecepatan hanya relevan saat sedang membawa hewan
	local mass = player:GetAttribute("CarryMass") or 0
	local speed = player:GetAttribute("CarrySpeed") or Config.CarrySpeed.Base

	if current < 1 then
		speedLabel.Visible = false
		return
	end

	speedLabel.Visible = true
	speedLabel.Text = mass .. " kg • " .. math.floor(speed)
	speedLabel.TextColor3 = (speed < Config.CarrySpeed.Base) and C.Gold or C.Accent
end

local function refreshHeal()
	local active = player:GetAttribute("Healing") == true
	healTrack.Visible = active
	healText.Visible = active
end

-------------------------------------------------
-- KONTEKS PER FRAME: target rampas + peringatan bahaya
-------------------------------------------------
local snatchTarget = nil
local currentBiome = nil
local currentBiomeRisk = false

local function updateContext()
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")

	-- cari pemain terdekat yang sedang membawa hewan
	local nearest = nil
	if hrp then
		local bestDistance = Config.SnatchDistance + 1
		for _, other in ipairs(Players:GetPlayers()) do
			if other == player then continue end
			if (other:GetAttribute("Carrying") or 0) < 1 then continue end

			local otherChar = other.Character
			local otherHrp = otherChar and otherChar:FindFirstChild("HumanoidRootPart")
			if not otherHrp then continue end

			local distance = (otherHrp.Position - hrp.Position).Magnitude
			if distance <= Config.SnatchDistance and distance < bestDistance then
				nearest = other
				bestDistance = distance
			end
		end
	end

	snatchTarget = nearest
	if nearest then
		local displayName = nearest.DisplayName
		if #displayName > 12 then
			displayName = string.sub(displayName, 1, 11) .. ".."
		end
		snatchButton.Text = "RAMPAS " .. string.upper(displayName)
		snatchButton.Visible = true
		-- task.spawn supaya RenderStepped tidak pernah menahan thread
		task.spawn(hideHint)
	else
		snatchButton.Visible = false
	end

	-- chip zona: tampilkan nama biome yang sedang dimasuki
	if hrp then
		local x, z = hrp.Position.X, hrp.Position.Z
		local biome = Config.GetZone(math.sqrt(x * x + z * z))

		if currentBiome ~= biome.Key then
			currentBiome = biome.Key
			currentBiomeRisk = biome.Risk == true

			zoneTitle.Text = biome.Name
			zoneTitle.TextColor3 = biome.Color or C.Text
			zoneStroke.Color = biome.Color or C.Accent

			if biome.Risk then
				zoneSub.Text = "AWAS • " .. biome.Subtitle
				zoneSub.TextColor3 = C.Danger
			else
				zoneSub.Text = biome.Subtitle
				zoneSub.TextColor3 = C.Muted
			end

			zoneChip.Visible = true

			-- kilau singkat supaya perpindahan zona terasa
			TweenService:Create(zoneChip,
				TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ BackgroundTransparency = 0.5 }
			):Play()
			task.delay(0.3, function()
				TweenService:Create(zoneChip,
					TweenInfo.new(0.45),
					{ BackgroundTransparency = 0.12 }
				):Play()
			end)
		end
	else
		zoneChip.Visible = false
		currentBiome = nil
	end

	-- peringatan kalau sedang membawa dan ada pemain lain di dekatmu
	local carrying = player:GetAttribute("Carrying") or 0
	if carrying < 1 then
		carryHint.Text = "Cari hewan, lalu tekan Rescue"
		carryHint.TextColor3 = C.Muted
		return
	end

	local danger = false
	if hrp then
		for _, other in ipairs(Players:GetPlayers()) do
			if other == player then continue end
			local otherChar = other.Character
			local otherHrp = otherChar and otherChar:FindFirstChild("HumanoidRootPart")
			if otherHrp and (otherHrp.Position - hrp.Position).Magnitude <= 9 then
				danger = true
				break
			end
		end
	end

	if danger then
		carryHint.Text = "AWAS! Pemain lain di dekatmu"
		carryHint.TextColor3 = C.Danger
	elseif currentBiomeRisk then
		carryHint.Text = "Penjaga zona bisa mengejar — ke klinik!"
		carryHint.TextColor3 = C.Danger
	else
		carryHint.Text = "Menuju klinik berwarna milikmu"
		carryHint.TextColor3 = C.Accent
	end
end

snatchButton.MouseButton1Click:Connect(function()
	local target = snatchTarget
	if not target then return end
	snatchTarget = nil
	snatchButton.Visible = false
	snatchEvent:FireServer(target)
end)

snatchFx.OnClientEvent:Connect(function(isThief)
	if isThief then
		flash(C.Accent)
		toast("Berhasil merampas!", "ok")
	else
		flash(C.Danger)
		toast("KAMU DIRAMPAS! Hewanmu diambil.", "warn")
	end
end)

player:GetAttributeChangedSignal("Cash"):Connect(refreshCash)
player:GetAttributeChangedSignal("Carrying"):Connect(refreshCarry)
player:GetAttributeChangedSignal("CarryMax"):Connect(refreshCarry)
player:GetAttributeChangedSignal("CarryMass"):Connect(refreshCarry)
player:GetAttributeChangedSignal("CarrySpeed"):Connect(refreshCarry)
player:GetAttributeChangedSignal("Healing"):Connect(refreshHeal)

notifyEvent.OnClientEvent:Connect(function(message, kind)
	toast(message, kind)
end)

RunService.RenderStepped:Connect(function()
	updateContext()

	if not healTrack.Visible then return end

	local startedAt = player:GetAttribute("HealStart") or 0
	local duration = player:GetAttribute("HealDuration") or 1
	if duration <= 0 then
		duration = 1
	end

	local alpha = math.clamp((workspace:GetServerTimeNow() - startedAt) / duration, 0, 1)
	healFill.Size = UDim2.new(alpha, 0, 1, 0)
	healText.Text = "Menyembuhkan... " .. math.floor(alpha * 100) .. "%"
end)

refreshCash()
refreshCarry()
refreshHeal()
