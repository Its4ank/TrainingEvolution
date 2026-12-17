-- StatsMenuUI v1.0
-- Install as a LocalScript under StarterGui > RaceGui (alongside the other UI scripts).
-- StatsHost must exist at RaceGui.GuiFolder.StatsFolder.StatsHost.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local raceGui = script.Parent
local modules = ReplicatedStorage:WaitForChild("Modules")

local ClientDataModule = require(modules:WaitForChild("ClientDataModule"))
local FormatModule = require(modules:WaitForChild("FormatModule"))
local MenuManager = require(modules:WaitForChild("MenuManager"))
local StatsModule = require(modules:WaitForChild("StatsModule"))
local SkinsModule = require(modules:WaitForChild("SkinsModule"))

--==================================================
-- STATS SKIN VIEWPORT SETTINGS
--==================================================

local SkinViewportSettings = {

	-- Zoom: меньше = ближе, больше = дальше
	Zoom = 0.75,

	-- Horizontal: положительное = вправо
	-- отрицательное = влево
	Horizontal = 0,

	-- Vertical: положительное = вверх
	-- отрицательное = вниз
	Vertical = 0.1,

	-- Camera Field Of View
	FOV = 35,

}

ClientDataModule.WaitUntilReady(player)
MenuManager.init(raceGui)

local guiFolder = raceGui:WaitForChild("GuiFolder")
local statsFolder = guiFolder:WaitForChild("StatsFolder")
local host = statsFolder:WaitForChild("StatsHost")
local menu = host:WaitForChild("StatsMenu")
local blur = host:WaitForChild("StatBlur")
local UIBalance = guiFolder:WaitForChild("UIBalance")
local statsOpen = UIBalance:WaitForChild("StatsOpen")

MenuManager.register("Stats", menu)

local skinViewport = menu:WaitForChild("StatSkinViewport")
local skinButtons = {
	menu:WaitForChild("SkinDetailButton1"),
	menu:WaitForChild("SkinDetailButton2"),
}
local skinRarityIcon = menu:WaitForChild("StatSkinRareIcon")
local skinRarityLabel = skinRarityIcon:WaitForChild("SkinRareLabel")
local skinNameLabel = menu:WaitForChild("StatSkinCurName")
local skinAccLabel = menu:WaitForChild("StatSkinAccLabel")
local skinEnergyLabel = menu:WaitForChild("StatSkinEnergyLabel")
local skinPowerLabel = menu:WaitForChild("StatSkinRacePowerLabel")
local skinRebirthLabel = menu:WaitForChild("StatSkinRebirthLabel")

local currentScroll = menu:WaitForChild("CurStatScroll")
local totalsScroll = menu:WaitForChild("TotStatScroll")
local boostsScroll = menu:WaitForChild("TotBoostScroll")

local statMenuClose = menu:WaitForChild("StatsMenuClose")

local currentLabels = {
	Distance = currentScroll:WaitForChild("ResDistanceLabel"),
	EggHatched = currentScroll:WaitForChild("ResEggHatchLabel"),
	Energy = currentScroll:WaitForChild("ResEnergyLabel"),
	Gems = currentScroll:WaitForChild("ResGemLabel"),
	Money = currentScroll:WaitForChild("ResMoneyLabel"),
	Rebirth = currentScroll:WaitForChild("ResRebirthLabel"),
	SrPoint = currentScroll:WaitForChild("ResSrPointLabel"),
	TimeInGame = currentScroll:WaitForChild("ResTimeInGameLabel"),
	XP = currentScroll:WaitForChild("ResXPLabel"),
}

local totalLabels = {
	Distance = totalsScroll:WaitForChild("TotDistanceLabel"),
	EggHatched = totalsScroll:WaitForChild("TotEggHatchLabel"),
	Energy = totalsScroll:WaitForChild("TotEnergyLabel"),
	Gems = totalsScroll:WaitForChild("TotGemLabel"),
	Money = totalsScroll:WaitForChild("TotMoneyLabel"),
	Rebirth = totalsScroll:WaitForChild("TotRebirthLabel"),
	SrPoint = totalsScroll:WaitForChild("TotSrPointLabel"),
	TimeInGame = totalsScroll:WaitForChild("TotTimeInGameLabel"),
	XP = totalsScroll:WaitForChild("TotXPLabel"),
	PotionEnergy = totalsScroll:WaitForChild("TotPotionEnergyLabel"),
	PotionLuck = totalsScroll:WaitForChild("TotPotionLuckLabel"),
	PotionMoney = totalsScroll:WaitForChild("TotPotionMoneyLabel"),
}

local boostLabels = {
	Acc = boostsScroll:WaitForChild("BoostAccLabel"),
	Energy = boostsScroll:WaitForChild("BoostEnergyLabel"),
	Gem = boostsScroll:WaitForChild("BoostGemLabel"),
	Luck = boostsScroll:WaitForChild("BoostLuckLabel"),
	Money = boostsScroll:WaitForChild("BoostMoneyLabel"),
	Pet = boostsScroll:WaitForChild("BoostPetLabel"),
	Power = boostsScroll:WaitForChild("BoostPowerLabel"),
	Rebirth = boostsScroll:WaitForChild("BoostRebirthLabel"),
	XP = boostsScroll:WaitForChild("BoostXPLabel"),
}

MenuManager.register("Stats", host)

local serverBoostSnapshot = nil
local selectedSkin = 1

local function fmt(value)
	return FormatModule.FormatNumber(value or 0)
end

local function fmtMultiplier(value)
	return "x" .. fmt(value or 1)
end

--// Skin Preview
local previewViewport = skinViewport

if not previewViewport:IsA("ViewportFrame") then
	previewViewport =
		skinViewport:FindFirstChildWhichIsA("ViewportFrame", true)
end

local previewCleanup = nil
local previewSkinId = nil

local function clearSkinPreview()

	if previewCleanup then
		previewCleanup()
		previewCleanup = nil
	end

	previewSkinId = nil
end


--// Selected Skin Information
local function updateSelectedSkin()

	local data = StatsModule.GetSkinView(player, selectedSkin)

	if not data then

		skinNameLabel.Text = "Select Skin"
		skinRarityLabel.Text = "--"
		skinRarityIcon.Image = ""

		skinAccLabel.Text = "--"
		skinEnergyLabel.Text = "--"
		skinPowerLabel.Text = "--"
		skinRebirthLabel.Text = "--"

		clearSkinPreview()

		return
	end

	--// Skin Information
	skinNameLabel.Text = data.Name
	skinRarityLabel.Text = data.Rarity

	--// Stats-specific rarity icon
	skinRarityIcon.Image = data.RarityIcon

	--// Skin Boosts
	local boosts = data.Boosts

	skinAccLabel.Text =
		fmtMultiplier(boosts.Acceleration)

	skinEnergyLabel.Text =
		fmtMultiplier(boosts.Energy)

	skinPowerLabel.Text =
		fmtMultiplier(boosts.RacePower)

	skinRebirthLabel.Text =
		fmtMultiplier(boosts.Rebirth)

	--// Model Preview
	if not previewViewport then
		warn("[StatsUI] Skin ViewportFrame missing")
		return
	end

	if not host.Visible then return end

	if previewSkinId == data.Id then return end

	clearSkinPreview()

	local success, cleanup = pcall(function()

		return SkinsModule.CreatePreview(
			previewViewport,
			data.Id,
			{
				CameraDistance = SkinViewportSettings.Zoom,

				CameraFOV = SkinViewportSettings.FOV,

				ScreenOffsetX = SkinViewportSettings.Horizontal,

				ScreenOffsetY = SkinViewportSettings.Vertical,

				IsVisible = function()
					return host.Visible
						and menu.Visible
						and previewViewport.Visible
				end,
			}
		)

	end)

	if success then

		previewCleanup = cleanup
		previewSkinId = data.Id

	else

		warn(
			"[StatsUI] Failed to load skin:",
			data.Id,
			cleanup
		)

	end
end

--==================================================
-- SKIN SELECTION BUTTONS
--==================================================

local function updateSkinButtons()

	for tier, button in ipairs(skinButtons) do

		--// Get Skin Information
		local skin = StatsModule.GetSkinView(player, tier)

		--// Button Objects
		local skinIcon = button:WaitForChild("SkinCurIcon")
		local skinName = button:WaitForChild("SkinCurName")

		if skin then

			--// Skin Icon
			skinIcon.Image =
				StatsModule.SkinSelectionIcons[skin.Id] or ""

			--// Skin Name
			skinName.Text = skin.Name

		else

			skinIcon.Image = ""
			skinName.Text = "???"

		end
	end
end


--// Refresh Skin Interface
local function refreshSkinUI()

	updateSkinButtons()
	updateSelectedSkin()

end

for index, button in ipairs(skinButtons) do
	button.Activated:Connect(function()
		selectedSkin = index
		updateSelectedSkin()
	end)
end

--==================================================
-- SKIN DATA UPDATES
--==================================================

local playerData = player:WaitForChild("PlayerData")

for _, valueName in ipairs({
	"SkinChoice",
	"SuperRebirthCount",
	"EquippedSkin",
	}) do

	local value = playerData:FindFirstChild(valueName)

	if value and value:IsA("ValueBase") then

		value:GetPropertyChangedSignal("Value"):Connect(
			refreshSkinUI
		)

	end
end

player:GetAttributeChangedSignal("SkinModel"):Connect(
	refreshSkinUI
)

player:GetAttributeChangedSignal("SkinModel"):Connect(updateSelectedSkin)

local function refresh()
	if not host.Visible then return end

	local current = StatsModule.GetCurrentStats(player)
	local totals = StatsModule.GetTotalStats(player)
	for key, label in pairs(currentLabels) do
		label.Text = key == "TimeInGame"
			and FormatModule.FormatDuration(current[key])
			or fmt(current[key])
	end
	for key, label in pairs(totalLabels) do
		label.Text = key == "TimeInGame"
			and FormatModule.FormatDuration(totals[key])
			or fmt(totals[key])
	end

	local boosts = StatsModule.GetBoostStats(player, serverBoostSnapshot)
	boostLabels.Acc.Text = fmtMultiplier(boosts.Acc)
	boostLabels.Energy.Text = fmtMultiplier(boosts.Energy)
	boostLabels.Gem.Text = fmtMultiplier(boosts.Gem) -- GemChance deliberately excluded.
	boostLabels.Luck.Text = fmtMultiplier(boosts.Luck)
	boostLabels.Money.Text = fmtMultiplier(boosts.Money)
	boostLabels.Rebirth.Text = fmtMultiplier(boosts.Rebirth)
	boostLabels.XP.Text = fmtMultiplier(boosts.XP)

	local pets = boosts.Pet or {}
	boostLabels.Pet.Text = "Energy +" .. fmt(pets.Energy)
		.. " | Money +" .. fmt(pets.Money)
		.. " | Power +" .. fmt(pets.RacePower)

	boostLabels.Power.Text = fmtMultiplier(boosts.Power)
end

local scheduled = false
local function queueRefresh()
	if scheduled or not host.Visible then return end
	scheduled = true
	task.delay(0.15, function()
		scheduled = false
		if host.Visible then refresh() end
	end)
end

-- Watch value changes, not RenderStepped. An unequipped Trainer immediately
-- loses its contribution to Energy, Money, Luck, Acc, Power and XP.
local observed = {}
local watchedRoots = {
	leaderstats = true,
	PlayerData = true,
	Resources = true,
	Potions = true,
	EggData = true,
	Pets = true,
	Trainer = true,
	Trails = true,
	Transports = true,
	Upgrades = true,
}

local function watchValue(value)
	if not value:IsA("ValueBase") or observed[value] then return end
	observed[value] = value:GetPropertyChangedSignal("Value"):Connect(queueRefresh)
end

local function watchTree(root)
	watchValue(root)
	for _, descendant in ipairs(root:GetDescendants()) do
		watchValue(descendant)
	end
	root.DescendantAdded:Connect(function(descendant)
		watchValue(descendant)
		queueRefresh()
	end)
	root.DescendantRemoving:Connect(function(descendant)
		if observed[descendant] then
			observed[descendant]:Disconnect()
			observed[descendant] = nil
		end
		queueRefresh()
	end)
end

for _, root in ipairs(player:GetChildren()) do
	if watchedRoots[root.Name] then watchTree(root) end
end
player.ChildAdded:Connect(function(root)
	if watchedRoots[root.Name] then
		watchTree(root)
		queueRefresh()
	end
end)

-- Reuse the server's one-second boost snapshot; no separate Stats remote/server.
local boostEvent = ReplicatedStorage:WaitForChild("BoostEvent"):WaitForChild("BoostUIEvent")
boostEvent.OnClientEvent:Connect(function(snapshot)
	serverBoostSnapshot = snapshot
	queueRefresh()
end)

host:GetPropertyChangedSignal("Visible"):Connect(function()

	if host.Visible then

		refreshSkinUI()
		refresh()

	else

		clearSkinPreview()

	end
end)

statsOpen.Activated:Connect(function()
	host.Visible = true
	menu.Visible = true
	MenuManager.openFull("Stats")
end)

statMenuClose.Activated:Connect(function()
	MenuManager.close("Stats")
end)

-- The user has not yet supplied the actual Open/Close button names.
-- If one of these optional names exists, wire it; otherwise the existing
-- LocalScript(All) can use MenuManager.toggleBlur("Stats") / close("Stats").
local function connectOptionalButton(searchRoot, names, onClick)
	for _, name in ipairs(names) do
		local button = searchRoot:FindFirstChild(name, true)
		if button and button:IsA("GuiButton") then
			button.Activated:Connect(onClick)
			return true
		end
	end
	return false
end

connectOptionalButton(guiFolder, { "StatsOpenButton", "StatOpenButton" }, function()
	MenuManager.toggleBlur("Stats")
end)

connectOptionalButton(host, { "StatsCloseButton", "StatCloseButton", "CloseStatsButton" }, function()
	MenuManager.close("Stats")
end)

-- StatBlur is reserved for modal overlays inside Stats, like TagMenu.
if blur:IsA("GuiObject") then blur.Visible = false end

refreshSkinUI()

print("[StatsMenuUI] 1.4 initialized")
