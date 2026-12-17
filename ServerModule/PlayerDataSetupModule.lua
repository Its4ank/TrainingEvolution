--// PlayerDataSetupModule

local PlayerDataSetupModule = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EggModule = require(ReplicatedStorage.Modules.EggModule)
local ShopModule = require(ReplicatedStorage.Modules.ShopModule)

local function getOrCreateFolder(parent, name)
	local folder = parent:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = parent
	end
	return folder
end

local function getOrCreateValue(parent, className, name, defaultValue)
	local value = parent:FindFirstChild(name)
	if not value then
		value = Instance.new(className)
		value.Name = name
		value.Value = defaultValue
		value.Parent = parent
	end
	return value
end

function PlayerDataSetupModule.setup(player)
	--// leaderstats
	local leaderstats = getOrCreateFolder(player, "leaderstats")
	
	local top = getOrCreateValue(leaderstats, "StringValue", "Top", "-")
	local superRebirth = getOrCreateValue(leaderstats, "StringValue", "Super\nRebirth", "Noob")
	local rebirth = getOrCreateValue(leaderstats, "IntValue", "Rebirth", 0)
	local energy = getOrCreateValue(leaderstats, "IntValue", "Energy", 0)

	for index, stat in ipairs({top, superRebirth, rebirth, energy}) do
		getOrCreateValue(stat, "NumberValue", "Priority", 5 - index).Value = 5 - index
		getOrCreateValue(stat, "BoolValue", "IsPrimary", index == 1).Value = (index == 1)
	end
	
	--// PlayerData
	local playerData = getOrCreateFolder(player, "PlayerData")
	
	local raceRecord = getOrCreateValue(playerData, "IntValue", "RaceRecord", 0)
	local oldRaceRecord = leaderstats:FindFirstChild("RaceRecord")

	if oldRaceRecord then
		raceRecord.Value = math.max(raceRecord.Value, oldRaceRecord.Value)
		oldRaceRecord:Destroy()
	end

	getOrCreateValue(playerData, "IntValue", "SuperRebirthCount", 0)
	
	getOrCreateValue(playerData, "StringValue", "SkinChoice", "")
	
	getOrCreateValue(playerData, "NumberValue", "Money", 0)
	getOrCreateValue(playerData, "IntValue", "Gems", 0)
	getOrCreateValue(playerData, "NumberValue", "RaceTouch", 0)
	getOrCreateValue(playerData, "IntValue", "SrRobux", 0)
	getOrCreateValue(playerData, "IntValue", "MaxEquippedPets", 3)
	getOrCreateValue(playerData, "IntValue", "EggHatched", 0)
	getOrCreateValue(playerData, "NumberValue", "TotalPlaytime", 0)
	getOrCreateValue(playerData, "IntValue", "MaxPetStorage", 50)
	
	getOrCreateValue(playerData, "StringValue", "LastSeenUpdate", "")
	
	getOrCreateValue(playerData, "BoolValue", "BetaTester", false)
	getOrCreateValue(playerData, "BoolValue", "BetaRewardClaimed", false)
	
	--// Gamepasses
	local gamepasses = getOrCreateFolder(playerData, "Gamepasses")
	
	--// EggData
	local eggData = getOrCreateFolder(player, "EggData")
	
	getOrCreateValue(eggData, "IntValue", "LuckOpenings", 0)
	getOrCreateValue(eggData, "NumberValue", "LastLeaveTime", 0)
	
	--// Egg opened counts
	local eggOpened = getOrCreateFolder(eggData, "EggOpened")
	
	for eggName in pairs(EggModule.Eggs) do
		getOrCreateValue(eggOpened, "IntValue", eggName, 0)
	end
	
	--// Global Auto Delete
	local globalAutoDelete = getOrCreateFolder(eggData, "GlobalAutoDelete")
	
	local rarities = {
		"Common",
		"Uncommon",
		"Rare",
		"Epic",
		"Legendary",
	}
	
	for _, rarityName in ipairs(rarities) do
		getOrCreateValue(globalAutoDelete, "BoolValue", rarityName, false)
	end
	
	--// Individual Egg Auto Delete
	local eggAutoDelete = getOrCreateFolder(eggData, "EggAutoDelete")
	
	for eggName, eggConfig in pairs(EggModule.Eggs) do
		local eggFolder = getOrCreateFolder(eggAutoDelete, eggName)
		
		for _, petConfig in ipairs(eggConfig.Pets) do
			getOrCreateValue(eggFolder, "BoolValue", petConfig.PetName, false)
		end
	end
	
	--// Gamepass
	local equippedGamepasses = getOrCreateFolder(playerData, "EquippedGamepasses")
	for _, passId in ipairs(ShopModule.PassOrder) do
		getOrCreateValue(gamepasses, "BoolValue", passId, false)
		getOrCreateValue(equippedGamepasses, "BoolValue", passId, true)
	end
	
	--// Boosts
	
	--// Main folder
	getOrCreateFolder(player, "Upgrades")
	getOrCreateFolder(player, "Pets")
	getOrCreateFolder(player, "Trails")
	getOrCreateFolder(player, "Trainer")
	
	local resources = getOrCreateFolder(player, "Resources")
	getOrCreateValue(resources, "NumberValue", "Distance", 0)
	
	getOrCreateFolder(player, "Rewards")
	getOrCreateFolder(player, "Potions")
	getOrCreateFolder(player, "PotionTimers")
	getOrCreateFolder(player, "BoostData")
	
	local treadmills = getOrCreateFolder(player, "Treadmills")
	
	for i = 1, 3 do 
		local treadmillFolder = getOrCreateFolder(treadmills, "Treadmill" .. i)
		
		getOrCreateValue(treadmillFolder, "IntValue", "Level", 0)
		getOrCreateValue(treadmillFolder, "IntValue", "Stage", 1)
		getOrCreateValue(treadmillFolder, "NumberValue", "TrainingTime", 0)
	end
	
	getOrCreateValue(player, "IntValue", "CurrentTreadmill", 0)
end

return PlayerDataSetupModule
