local SR = require(game:GetService("ReplicatedStorage"):WaitForChild("Modules"):WaitForChild("SuperRebirthModule"))
-- StatsModule v1.0
-- Shared read-only statistics + server-authoritative record/playtime tracking.
-- Require from ReplicatedStorage.Modules. Only DataSaveServer calls StartTracking/StopTracking.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Modules = ReplicatedStorage:WaitForChild("Modules")

local ShopModule = require(Modules:WaitForChild("ShopModule"))
local UpgradeModule = require(Modules:WaitForChild("UpgradeModule"))
local RebirthModule = require(Modules:WaitForChild("RebirthModule"))
local TrainerModule = require(Modules:WaitForChild("TrainerModule"))
local TrailModule = require(Modules:WaitForChild("TrailModule"))
local TransportModule = require(Modules:WaitForChild("TransportModule"))
local EggModule = require(Modules:WaitForChild("EggModule"))
local SkinsModule = require(Modules:WaitForChild("SkinsModule"))

local StatsModule = {}

local RECONNECT_GRACE_SECONDS = 10 * 60

-- Fill in the five image IDs when they are ready.
StatsModule.SkinRarityIcons = {
	Common = "rbxassetid://108136359401754",
	Uncommon = "rbxassetid://107571407949760",
	Rare = "rbxassetid://137180138258013",
	Epic = "rbxassetid://137109281653558",
	Legendary = "rbxassetid://121400003852243",
}

--==================================================
-- STATS SKIN SELECTION ICONS
--==================================================
StatsModule.SkinSelectionIcons = {
	StoneAgeBoy = "rbxassetid://84098284732129",
	StoneAgeGirl = "rbxassetid://75582115000320",
	
	StoneAgeHunter = "rbxassetid://112662146251242",
	StoneAgeHunterss = "rbxassetid://84385686929872",
}

-- Temporary PREVIEW-ONLY entries. Not a source of skin ownership or boost data.
-- Real skin unlocks, equipment and boosts belong to SkinsModule / SkinsServer.
local resourceLocations = {
	Distance = { "Resources", "Distance" },
	EggHatched = { "PlayerData", "EggHatched" },
	Energy = { "leaderstats", "Energy" },
	Gems = { "PlayerData", "Gems" },
	Money = { "PlayerData", "Money" },
	Rebirth = { "leaderstats", "Rebirth" },
	SrPoint = { "PlayerData", "SrRobux" },
	XP = { "Resources", "XPModule" },
}

local maxNames = {
	Distance = "MaxDistance",
	EggHatched = "MaxEggHatched",
	Energy = "MaxEnergy",
	Gems = "MaxGems",
	Money = "MaxMoney",
	Rebirth = "MaxRebirth",
	SrPoint = "MaxSrPoint",
	XP = "MaxXP",
}

-- Separate location records are maintained by the same Stats tracker.
-- They are reset by TagModule.OnSuperRebirth; the lifetime maxima stay intact.
local tagLocationNames = { Energy = "TagMaxEnergy", Money = "TagMaxMoney", Distance = "TagMaxDistance" }
local activeSessions = {}

local function getValueObject(parent, path)
	if not parent then return nil end
	local current = parent
	for _, segment in ipairs(path) do
		current = current:FindFirstChild(segment)
		if not current then return nil end
	end
	if current:IsA("ValueBase") then return current end
	return nil
end

local function readNumber(parent, path)
	local value = getValueObject(parent, path)
	return value and tonumber(value.Value) or 0
end

local function getHistory(player)
	local data = player and player:FindFirstChild("PlayerData")
	return data and data:FindFirstChild("StatsHistory")
end

local function ensureNumber(parent, name)
	local value = parent:FindFirstChild(name)
	if value then
		assert(value:IsA("NumberValue"), "StatsHistory." .. name .. " must be a NumberValue")
		return value
	end
	value = Instance.new("NumberValue")
	value.Name = name
	value.Value = 0
	value.Parent = parent
	return value
end

local function ensureHistory(player)
	local data = player:WaitForChild("PlayerData")
	local history = data:FindFirstChild("StatsHistory")
	if not history then
		history = Instance.new("Folder")
		history.Name = "StatsHistory"
		history.Parent = data
	end
	for _, maxName in pairs(maxNames) do
		ensureNumber(history, maxName)
	end
	for _, name in pairs(tagLocationNames) do
		ensureNumber(history, name)
	end
	ensureNumber(history, "SessionPlaytime")
	ensureNumber(history, "LastSessionLeave")
	return history
end

function StatsModule.GetCurrentStats(player)
	local result = {}
	for key, path in pairs(resourceLocations) do
		result[key] = readNumber(player, path)
	end
	result.TimeInGame = readNumber(getHistory(player), { "SessionPlaytime" })
	return result
end

function StatsModule.GetTotalStats(player)
	local history = getHistory(player)
	local result = {}
	for key, name in pairs(maxNames) do
		result[key] = readNumber(history, { name })
	end
	result.TimeInGame = readNumber(player, {"PlayerData", "TotalPlaytime"})
	result.PotionEnergy = readNumber(player, { "Potions", "EnergyPotion" })
	result.PotionLuck = readNumber(player, { "Potions", "LuckPotion" })
	result.PotionMoney = readNumber(player, { "Potions", "MoneyPotion" })
	return result
end

local function getEquippedTrailMultipliers(player)
	local trails = player:FindFirstChild("Trails")
	local equipped = trails and trails:FindFirstChild("EquippedTrail")
	local id = equipped and equipped:IsA("StringValue") and equipped.Value or nil
	if not id or id == "" or not TrailModule.GetTrailConfig(id) then return 1, 1 end
	local data = trails:FindFirstChild(id)
	if not data then return 1, 1 end
	local owned = data:FindFirstChild("Owned")
	local level = data:FindFirstChild("Level")
	local stage = data:FindFirstChild("Stage")
	if not (owned and owned.Value and level and stage) then return 1, 1 end
	local boost = TrailModule.GetBoostData(id, level.Value, stage.Value)
	return boost.PowerMultiplier or 1, boost.AccelerationMultiplier or 1
end

local function getEquippedTransportMultipliers(player)
	local transports = player:FindFirstChild("Transports")
	if not transports then return 1, 1 end
	for locationId, config in pairs(TransportModule.Locations) do
		local location = transports:FindFirstChild(locationId)
		if location then
			for _, transportId in ipairs(config.TransportOrder or {}) do
				local data = location:FindFirstChild(transportId)
				if data then
					local equipped = data:FindFirstChild("Equipped")
					local owned = data:FindFirstChild("Owned")
					local unlocked = data:FindFirstChild("Unlocked")
					local level = data:FindFirstChild("Level")
					local stage = data:FindFirstChild("Stage")
					if equipped and equipped.Value and owned and owned.Value
						and unlocked and unlocked.Value and level and stage then
						local boost = TransportModule.GetBoost(locationId, transportId, level.Value, stage.Value)
						if boost then
							return 1 + (boost.RacePower or 0) / 100,
								1 + (boost.Acceleration or 0) / 100
						end
					end
				end
			end
		end
	end
	return 1, 1
end

-- boosterSnapshot comes from BoostServer's existing BoostUIEvent.
-- Server-only Time/Top/Personal/Server potion state is never reimplemented on the client.
function StatsModule.GetBoostStats(player, boosterSnapshot)
	local snapshot = (type(boosterSnapshot) == "table" and boosterSnapshot.FinalMultipliers) or {}
	local serverEnergy = tonumber(snapshot.Energy) or 1
	local serverMoney = tonumber(snapshot.Money) or 1
	local serverLuck = tonumber(snapshot.Luck) or 1

	local energy = RebirthModule.GetEnergyMultiplier(player)
		* UpgradeModule.GetEnergyMultiplier(player)
		* TrainerModule.getEnergyMultiplier(player)
		* serverEnergy
	energy = ShopModule.ApplyResourcePass(player, "Energy", 1, energy)

	local money = UpgradeModule.GetMoneyMultiplier(player)
		* TrainerModule.getMoneyMultiplier(player)
		* RebirthModule.GetMoneyMultiplier(player)
		* serverMoney
	money = ShopModule.ApplyResourcePass(player, "Money", 1, money)

	-- Gems label intentionally shows ONLY the Gems reward multiplier.
	-- GemChance and GemMore are different mechanics and must not be mixed into it.
	local gems = ShopModule.ApplyResourcePass(player, "Gems", 1, 1)

	local luckOpenings = readNumber(player, { "EggData", "LuckOpenings" })
	local luck = EggModule.GetLuckMultiplier(luckOpenings)
		* serverLuck
		* TrainerModule.getPetLuckMultiplier(player)
		* (1 + math.max(0, UpgradeModule.GetPetLuckBonus(player)))
	luck = ShopModule.ApplyPetLuck(player, 1, luck)

	local trailPower, trailAcceleration = getEquippedTrailMultipliers(player)
	local transportPower, transportAcceleration = getEquippedTransportMultipliers(player)
	local acceleration = UpgradeModule.GetAccelerationMultiplier(player)
		* TrainerModule.getAccelerationMultiplier(player)
		* trailAcceleration
		* transportAcceleration
	acceleration = ShopModule.ApplyAcceleration(player, 1, acceleration)

	-- RaceServer applies the race energy upgrade BEFORE the nonlinear speed curve.
	-- Thus it cannot be folded into the final speed multiplier.
	local powerAfterSpeed = TrainerModule.getRacePowerMultiplier(player)
		* trailPower * transportPower
	powerAfterSpeed = ShopModule.ApplyRacePower(player, 1, powerAfterSpeed)
	local powerEnergy = UpgradeModule.GetRacePowerMultiplier(player)

	local pets = ShopModule.GetEquippedPetBonuses(player)
	local xp = RebirthModule.GetXpMultiplier(player) * TrainerModule.getRaceXPMultiplier(player)
	local rebirth = ShopModule.GetRebirthMultiplier(player)

	return {
		Acc = acceleration * SR.GetStatMultiplier(player,"Acceleration"),
		Energy = energy * SR.GetStatMultiplier(player,"Energy"),
		Gem = gems * SR.GetMultiplier(player),
		Luck = luck * SR.GetMultiplier(player),
		Money = money * SR.GetMultiplier(player),
		Pet = pets,
		Power = powerAfterSpeed * SR.GetStatMultiplier(player,"RacePower"),
		PowerEnergy = powerEnergy,
		Rebirth = rebirth,
		XP = xp * SR.GetMultiplier(player),
	}
end

--// Skin Statistics
function StatsModule.GetSkinView(player, tier)

	local playerData = player:FindFirstChild("PlayerData")
	if not playerData then return nil end

	local choiceValue = playerData:FindFirstChild("SkinChoice")
	if not choiceValue then return nil end

	local choice = choiceValue.Value

	local skin = SkinsModule.GetSkinForChoice(choice, tier)
	if not skin then return nil end

	local srValue = playerData:FindFirstChild("SuperRebirthCount")
	local srCount = srValue and srValue.Value or 0

	return {
		Id = skin.Id,
		Name = skin.Name,
		Rarity = skin.Rarity,

		--// Stats uses its OWN rarity icons
		RarityIcon = StatsModule.SkinRarityIcons[skin.Rarity] or "",

		Boosts = {
			Energy = skin.Boosts.Energy,
			Rebirth = skin.Boosts.Rebirth,
			Acceleration = skin.Boosts.Acceleration,
			RacePower = skin.Boosts.RacePower,
		},

		Unlocked = SkinsModule.IsUnlocked(
			skin.Id,
			choice,
			srCount
		),
	}
end

-- Only call these methods from an existing SERVER script (DataSaveServer).
-- Clients can require this ModuleScript for reading but cannot persist custom records.
function StatsModule.StartTracking(player)
	assert(game:GetService("RunService"):IsServer(), "StartTracking must run on the server")
	if activeSessions[player] then return end

	local history = ensureHistory(player)
	local leaveTime = history.LastSessionLeave.Value
	if leaveTime > 0 and os.time() - leaveTime >= RECONNECT_GRACE_SECONDS then
		history.SessionPlaytime.Value = 0
	end

	local connections = {}
	for key, path in pairs(resourceLocations) do
		local source = getValueObject(player, path)
		local highest = history:FindFirstChild(maxNames[key])
		local locationHighest = tagLocationNames[key] and history:FindFirstChild(tagLocationNames[key])
		if source and highest then
			local function updateMax()
				local value = tonumber(source.Value) or 0
				if value > highest.Value then highest.Value = value end
				if locationHighest and value > locationHighest.Value then locationHighest.Value = value end
			end
			updateMax()
			table.insert(connections, source:GetPropertyChangedSignal("Value"):Connect(updateMax))
		else
			warn("[StatsModule] Missing record source:", key, player.Name)
		end
	end

	local state = { lastTick = os.clock(), connections = connections }
	activeSessions[player] = state

	task.spawn(function()
		while activeSessions[player] == state and player.Parent == Players do
			task.wait(1)
			if activeSessions[player] ~= state then break end
			local now = os.clock()
			local elapsed = math.max(0, now - state.lastTick)
			state.lastTick = now
			history.SessionPlaytime.Value = history.SessionPlaytime.Value + elapsed
		end
	end)
end

function StatsModule.StopTracking(player)
	assert(game:GetService("RunService"):IsServer(), "StopTracking must run on the server")
	local state = activeSessions[player]
	if not state then return end
	activeSessions[player] = nil

	local history = getHistory(player)
	if history then
		local elapsed = math.max(0, os.clock() - state.lastTick)
		history.SessionPlaytime.Value = history.SessionPlaytime.Value + elapsed
		history.LastSessionLeave.Value = os.time()
	end
	for _, connection in ipairs(state.connections) do
		connection:Disconnect()
	end
end

return StatsModule
