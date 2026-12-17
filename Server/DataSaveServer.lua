--// DataSaveServer
-- Сохраняет прогресс игрока

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local DataStoreService = game:GetService("DataStoreService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local XPModule = require(game.ServerScriptService.Modules.XPModule)
local PlayerDataSetupModule = require(game.ServerScriptService.Modules.PlayerDataSetupModule)
local BoostModule = require(game.ServerScriptService.Modules.BoostModule)
local PetServiceModule = require(game.ServerScriptService.Modules.PetServiceModule)

local PetModule = require(game.ReplicatedStorage.Modules.PetModule)
local ShopModule = require(game.ReplicatedStorage.Modules.ShopModule)
local EggModule = require(game.ReplicatedStorage.Modules.EggModule)
local StatsModule = require(game.ReplicatedStorage.Modules.StatsModule)

local trainerEvent = ReplicatedStorage:WaitForChild("TrainerEvent")
local playerDataLoadedEvent = trainerEvent:WaitForChild("PlayerDataLoadedEvent")

local grantPotionPurchaseFunction = ServerScriptService:FindFirstChild("GrantPotionPurchaseFunction")
if not grantPotionPurchaseFunction then
	grantPotionPurchaseFunction = Instance.new("BindableFunction")
	grantPotionPurchaseFunction.Name = "GrantPotionPurchaseFunction"
	grantPotionPurchaseFunction.Parent = ServerScriptService
end

local grantPassPurchaseFunction = ServerScriptService:FindFirstChild("GrantPassPurchaseFunction")
if not grantPassPurchaseFunction then
	grantPassPurchaseFunction = Instance.new("BindableFunction")
	grantPassPurchaseFunction.Name = "GrantPassPurchaseFunction"
	grantPassPurchaseFunction.Parent = ServerScriptService
end

--// Donate Egg Purchase Grant
local grantDonateEggPurchaseFunction = ServerScriptService:FindFirstChild("GrantDonateEggPurchaseFunction")

if not grantDonateEggPurchaseFunction then
	grantDonateEggPurchaseFunction = Instance.new("BindableFunction")
	grantDonateEggPurchaseFunction.Name =
		"GrantDonateEggPurchaseFunction"

	grantDonateEggPurchaseFunction.Parent =
		ServerScriptService
end

local grantSRPotionPurchaseFunction = ServerScriptService:FindFirstChild("GrantSRPotionPurchaseFunction")
if not grantSRPotionPurchaseFunction then
	grantSRPotionPurchaseFunction = Instance.new("BindableFunction")
	grantSRPotionPurchaseFunction.Name = "GrantSRPotionPurchaseFunction"
	grantSRPotionPurchaseFunction.Parent = ServerScriptService
end

local SRResetConfig = require(
	ReplicatedStorage.Modules.SuperRebirthModule
)

local srStudioSuffix = SRResetConfig.GetStudioSaveSuffix()

local sessionLockMap = MemoryStoreService:GetSortedMap(
	"TrainingEvolution_SessionLocks_v1" .. srStudioSuffix
)

local SERVER_ID = game.JobId

local DATA_STORE_NAME = "TrainingEvolution_Data_v2" .. srStudioSuffix

local dataStore = DataStoreService:GetDataStore(DATA_STORE_NAME)

local totalPlaytimeTicks = {}

local function updateTotalPlaytime(player)
	local previous = totalPlaytimeTicks[player]
	if not previous then return end

	local now = os.clock()
	totalPlaytimeTicks[player] = now

	local playerData = player:FindFirstChild("PlayerData")
	local totalPlaytime = playerData
		and playerData:FindFirstChild("TotalPlaytime")

	if totalPlaytime then
		totalPlaytime.Value += math.max(0, now - previous)
	end
end

local AUTOSAVE_TIME = 60
local SESSION_LOCK_TTL = 300
local SESSION_LOCK_REFRESH_TIME = 60

local foldersToSave = {
	"leaderstats",
	"PlayerData",
	"Upgrades",
	"Treadmills",
	"Transports",
	"Pets",
	"Trails",
	"Trainer",
	"Resources",
	"Rewards",
	"Potions",
	"PotionTimers",
	"BoostData",
	"PurchaseReceipts",
	"EggData",
}

local function isSavableValue(obj)
	return obj:IsA("IntValue")
		or obj:IsA("NumberValue")
		or obj:IsA("BoolValue")
		or obj:IsA("StringValue")
end

local function serializeFolder(folder)
	local data = {}

	for _, child in ipairs(folder:GetChildren()) do
		if isSavableValue(child) then
			data[child.Name] = {
				ClassName = child.ClassName,
				Value = child.Value,
			}
		elseif child:IsA("Folder") then
			data[child.Name] = {
				ClassName = "Folder",
				Children = serializeFolder(child),
			}
		end
	end

	return data
end

local function createValue(className)
	if className == "IntValue" then
		return Instance.new("IntValue")
	elseif className == "NumberValue" then
		return Instance.new("NumberValue")
	elseif className == "BoolValue" then
		return Instance.new("BoolValue")
	elseif className == "StringValue" then
		return Instance.new("StringValue")
	end
	
	return nil
end

local function applyDataToFolder(folder, data)
	if type(data) ~= "table" then return end
	
	for name, savedObj in pairs(data) do
		local currentObj = folder:FindFirstChild(name)
		
		if savedObj.ClassName == "Folder" then
			if not currentObj then
				currentObj = Instance.new("Folder")
				currentObj.Name = name
				currentObj.Parent = folder
			end
			
			if currentObj:IsA('Folder') then
				applyDataToFolder(currentObj, savedObj.Children)
			end
		else
			if not currentObj then
				currentObj = createValue(savedObj.ClassName)
				
				if currentObj then
					currentObj.Name = name
					currentObj.Parent = folder
				end
			end
			
			if currentObj and isSavableValue(currentObj) then
				currentObj.Value = savedObj.Value
			end
		end
	end
end

local function collectPlayerData(player)
	local data = {}

	for _, folderName in ipairs(foldersToSave) do
		local folder = player:FindFirstChild(folderName)

		if folder and folder:IsA("Folder") then
			data[folderName] = serializeFolder(folder)
		end
	end

	return data
end

local function applyPlayerData(player, data)
	if type(data) ~= "table" then return end
	
	for _, folderName in ipairs(foldersToSave) do
		local folderData = data[folderName]
		
		if folderData then
			local folder = player:FindFirstChild(folderName)
			
			if not folder then
				folder = Instance.new("Folder")
				folder.Name = folderName
				folder.Parent = player
			end
			applyDataToFolder(folder, folderData)
		end
	end	
end

local function loadPlayer(player)
	local key = "Player_" .. player.UserId

	local success, data = pcall(function()
		return dataStore:GetAsync(key)
	end)

	if not success then
		warn("DATA LOAD FAILED:", player.Name, data)
		return false
	end

	if data then
		task.wait(1)
		applyPlayerData(player, data)
		print("DATA LOADED:", player.Name)
	else
		print("NEW PLAYER DATA:", player.Name)
	end
	return true
end

local playerSaveLocks = {}

local function lockPlayerSave(player)
	local userId = player.UserId
	while playerSaveLocks[userId] do
		task.wait()
	end
	playerSaveLocks[userId] = true
	
	player:SetAttribute("ProfileSaveInProgress", true)
end

local function unlockPlayerSave(player)
	playerSaveLocks[player.UserId] = nil
	
	player:SetAttribute("ProfileSaveInProgress", false)
end

local function savePlayerUnlocked(player)
	local key = "Player_" .. player.UserId
	local data = collectPlayerData(player)
	
	local success, err = pcall(function()
		dataStore:SetAsync(key, data)
	end)
	
	if success then
		print("DATA SAVED:", player.Name)
	else 
		warn("DATA SAVE FAILED:", player.Name, err)
	end
	return success, err
end

local function savePlayer(player)
	lockPlayerSave(player)
	
	local success, err = savePlayerUnlocked(player)
	
	unlockPlayerSave(player)
	
	return success, err
end

-- Super Rebirth Save System

local srCommit = ServerScriptService:FindFirstChild(
	"CommitSuperRebirthFunction"
)

if not srCommit then
	srCommit = Instance.new("BindableFunction")
	srCommit.Name = "CommitSuperRebirthFunction"
end

assert(
	srCommit:IsA("BindableFunction"),
	"CommitSuperRebirthFunction has wrong class"
)

srCommit.OnInvoke = function(player, expectedCount)
	if SRResetConfig.GetTestMode() == 2
		and srStudioSuffix == "" then

		return false, "TEST_SAVE_SLOT_REQUIRED"
	end

	lockPlayerSave(player)

	local ok, accepted, reason = pcall(
		SRResetConfig.CommitReset,
		player,
		expectedCount,
		savePlayerUnlocked
	)

	unlockPlayerSave(player)

	if not ok then
		warn("[SuperRebirth] Commit error:", accepted)
		return false, "SERVER_ERROR"
	end

	return accepted, reason
end

srCommit.Parent = ServerScriptService

--==================================================
-- PERMANENT SKIN SELECTION
--==================================================

local saveSkinChoiceFunction =
	ServerScriptService:WaitForChild("SaveSkinChoiceFunction")


local SkinsModule = require(game.ReplicatedStorage.Modules.SkinsModule)
local function isValidSkinChoice(choice)
	return SkinsModule.IsValidChoice(choice)
end

saveSkinChoiceFunction.OnInvoke = function(player, choice)
	if typeof(player) ~= "Instance"
		or not player:IsA("Player") then

		return false, "INVALID_PLAYER"

	end

	if not isValidSkinChoice(choice) then
		return false, "INVALID_SKIN"
	end

	if player:GetAttribute("DataReady") ~= true then
		return false, "DATA_NOT_READY"
	end

	lockPlayerSave(player)

	local skinChoice
	local changed = false

	local ok, success, result = pcall(function()

		if player.Parent ~= Players
			or player:GetAttribute("DataReady") ~= true then

			return false, "DATA_NOT_READY"

		end

		local playerData = player:FindFirstChild("PlayerData")

		skinChoice = playerData
			and playerData:FindFirstChild("SkinChoice")

		if not skinChoice
			or not skinChoice:IsA("StringValue") then

			return false, "SKIN_DATA_NOT_FOUND"

		end

		-- Existing choice cannot be changed

		if isValidSkinChoice(skinChoice.Value) then

			return true, skinChoice.Value

		end

		if skinChoice.Value ~= "" then
			return false, "INVALID_SAVED_SKIN"
		end

		-- Save first selection

		skinChoice.Value = choice
		changed = true

		local saved, saveError = savePlayerUnlocked(player)

		if not saved then

			warn(
				"[DataSaveServer] Skin save failed:",
				player.Name,
				saveError
			)

			return false, "SAVE_FAILED"

		end

		return true, skinChoice.Value

	end)

	-- Restore previous value if saving failed

	if (not ok or not success)
		and changed
		and skinChoice then

		skinChoice.Value = ""

	end

	unlockPlayerSave(player)

	if not ok then

		warn("[DataSaveServer] Skin error:", success)

		return false, "INTERNAL_ERROR"

	end

	if success then

		print(
			"[DataSaveServer] Skin saved:",
			player.Name,
			result
		)

	end

	return success, result

end

local function setupPotions(player)
	local potions = player:FindFirstChild("Potions")
	if not potions then
		potions = Instance.new("Folder")
		potions.Name = "Potions"
		potions.Parent = player
	end
	
	local potionNames = { 
		"EnergyPotion",
		"MoneyPotion",
		"LuckPotion",
	}
	
	for _, potionName in ipairs(potionNames) do 
		local potion = potions:FindFirstChild(potionName)
		if not potion then
			potion = Instance.new("IntValue")
			potion.Name = potionName
			potion.Value = 0
			potion.Parent = potions
		end
	end
end

local function setupPotionTimers(player)
	local potionTimers = player:FindFirstChild("PotionTimers")
	if not potionTimers then
		potionTimers = Instance.new("Folder")
		potionTimers.Name = "PotionTimers"
		potionTimers.Parent = player
	end
	
	local timerNames = { 
		"EnergyPotionTimeLeft",
		"MoneyPotionTimeLeft",
		"LuckPotionTimeLeft",
	}
	
	for _, timerName in ipairs(timerNames) do 
		local timer = potionTimers:FindFirstChild(timerName)
		if not timer then
			timer = Instance.new("NumberValue")
			timer.Name = timerName
			timer.Value = 0
			timer.Parent = potionTimers
		end
	end
end

local function setupBoostData(player)
	local boostData = player:FindFirstChild("BoostData")
	if not boostData then
		boostData = Instance.new("Folder")
		boostData.Name = "BoostData"
		boostData.Parent = player
	end
	
	local seconds = boostData:FindFirstChild("TimeBoostSeconds")
	if not seconds then
		seconds = Instance.new("IntValue")
		seconds.Name = "TimeBoostSeconds"
		seconds.Value = 0
		seconds.Parent = boostData
	end
	
	local percent = boostData:FindFirstChild("TimeBoostPercent")
	if percent and not percent:IsA("NumberValue") then
		local oldValue = tonumber(percent.Value) or 0
		
		percent:Destroy()
		percent = Instance.new("NumberValue")
		percent.Name = "TimeBoostPercent"
		percent.Value = oldValue
		percent.Parent = boostData
	end
	
	if not percent then
		percent = Instance.new("NumberValue")
		percent.Name = "TimeBoostPercent"
		percent.Value = 0
		percent.Parent = boostData
	end
	
	local bonus = boostData:FindFirstChild("TimeBoostBonus")
	if not bonus then
		bonus = Instance.new("NumberValue")
		bonus.Name = "TimeBoostBonus"
		bonus.Value = 0
		bonus.Parent = boostData
	end
	
	local lastLeave = boostData:FindFirstChild("LastLeaveTime")
	if not lastLeave then
		lastLeave = Instance.new("NumberValue")
		lastLeave.Name = "LastLeaveTime"
		lastLeave.Value = 0
		lastLeave.Parent = boostData
	end
end

local function setupPurchaseReceipts(player)
	local receipts = player:FindFirstChild("PurchaseReceipts")
	
	if not receipts then
		receipts = Instance.new("Folder")
		receipts.Name = "PurchaseReceipts"
		receipts.Parent = player
	end
	return receipts
end

local function acquireSessionLock(player)
	local key = "Player_" .. player.UserId
	
	local success, result = pcall(function()
		return sessionLockMap:UpdateAsync(key, function(oldValue)
			if oldValue and oldValue.ServerId and oldValue.ServerId ~= SERVER_ID then
				return oldValue
			end
			
			return { 
				ServerId = SERVER_ID,
				Time = os.time(),
			}
		end, SESSION_LOCK_TTL)
	end)
	
	if not success then 
		warn("SESSION LOCK FAILED:", player.Name, result)
		return false
	end
	
	return result and result.ServerId == SERVER_ID
end

local function refreshSessionLock(player)
	local key = "Player_" .. player.UserId
	
	local success, result = pcall(function()
		return sessionLockMap:UpdateAsync(key, function(oldValue)
			if oldValue and oldValue.ServerId and oldValue.ServerId ~= SERVER_ID then
				return oldValue
			end
			
			return {
				ServerId = SERVER_ID,
				Time = os.time(),
			}
		end, SESSION_LOCK_TTL)
	end)
	
	if not success then
		warn("SESSION LOCK REFRESH FAILED:", player.Name, result)
		return false, "REQUEST_FAILED"
	end
	
	if not result or result.ServerId ~= SERVER_ID then
		warn("SESSION LOCK LOST:", player.Name)
		return false, "LOCK_LOST"
	end
	return true
end

local function releaseSessionLock(player)
	local key = "Player_" .. player.UserId

	local success, currentLock = pcall(function()
		return sessionLockMap:GetAsync(key)
	end)

	if not success then
		warn(
			"SESSION LOCK CHECK FAILED:",
			player.Name,
			currentLock
		)
		return
	end

	-- Ключ уже отсутствует
	if not currentLock then
		return
	end

	-- Этот Lock уже принадлежит другому серверу.
	-- Удалять его запрещено.
	if currentLock.ServerId ~= SERVER_ID then
		warn(
			"SESSION LOCK NOT OWNED:",
			player.Name,
			tostring(currentLock.ServerId)
		)
		return
	end

	local removeSuccess, removeError = pcall(function()
		sessionLockMap:RemoveAsync(key)
	end)

	if not removeSuccess then
		warn(
			"SESSION LOCK RELEASE FAILED:",
			player.Name,
			removeError
		)
	end
end

local ALLOWED_POTION_PRODUCTS = {
	EnergyPotion = true,
	MoneyPotion = true,
	LuckPotion = true,
}

grantPotionPurchaseFunction.OnInvoke = function(player, purchaseId, potionId, amount)
	if not player or not player:IsA("Player") then
		return false, "INVALID_PLAYER"
	end
	
	if player:GetAttribute("DataReady") ~= true then
		return false, "DATA_NOT_READY"
	end
	
	if typeof(purchaseId) ~= "string" or purchaseId == "" then
		return false, "INVALID_PURCHASE_ID"
	end
	
	if typeof(potionId) ~= "string" or not ALLOWED_POTION_PRODUCTS[potionId] then
		return false, "INVALID_POTION"
	end
	
	amount = math.floor(tonumber(amount) or 0)
	
	if amount <= 0 or amount > 10 then
		return false, "INVALID_AMOUNT"
	end
	
	lockPlayerSave(player)
	
	if player:GetAttribute("DataReady") ~= true then
		unlockPlayerSave(player)
		return false, "DATA_NOT_READY"
	end
	
	local receipts = setupPurchaseReceipts(player)
	local receiptName = "Receipt_" .. purchaseId
	
	if receipts:FindFirstChild(receiptName) then
		unlockPlayerSave(player)
		return true, "ALREADY_PROCESSED"
	end
	
	local potions = player:FindFirstChild("Potions")
	local potionValue = potions and potions:FindFirstChild(potionId)
	
	if not potionValue or not potionValue:IsA("IntValue") then
		unlockPlayerSave(player)
		return false, "POTION_VALUE_NOT_FOUND"
	end
	
	potionValue.Value += amount
	
	local receiptValue = Instance.new("NumberValue")
	receiptValue.Name = receiptName
	receiptValue.Value = os.time()
	receiptValue.Parent = receipts
	
	local saved, saveError = savePlayerUnlocked(player)
	
	if not saved then
		potionValue.Value -= amount
		receiptValue:Destroy()
		
		unlockPlayerSave(player)
		
		warn("PURCHASE PROFILE SAVE FAILED:", player.Name, purchaseId, saveError)
		return false, "SAVE_FAILED"
	end
	unlockPlayerSave(player)
	return true, "PURCHASE_GRANTED"
end

--// DONATE EGG PURCHASE GRANT

local function rollDonatePet()

	local config = EggModule.GetEggConfig("EggDonate")

	if not config then
		return nil
	end

	local totalChance = 0

	for _, pet in ipairs(config.Pets) do
		totalChance += pet.Chance
	end

	if totalChance <= 0 then
		return nil
	end

	local roll = math.random() * totalChance
	local accumulated = 0

	for _, pet in ipairs(config.Pets) do

		accumulated += pet.Chance

		if roll <= accumulated then
			return pet.PetName
		end
	end

	return config.Pets[#config.Pets].PetName
end


grantDonateEggPurchaseFunction.OnInvoke = function(
	player,
	purchaseId,
	amount
)

	if not player or not player:IsA("Player") then
		return false, "INVALID_PLAYER"
	end

	if player:GetAttribute("DataReady") ~= true then
		return false, "DATA_NOT_READY"
	end

	if typeof(purchaseId) ~= "string" or purchaseId == "" then
		return false, "INVALID_PURCHASE_ID"
	end

	if amount ~= 1 and amount ~= 2 and amount ~= 3 then
		return false, "INVALID_AMOUNT"
	end

	local eggConfig = EggModule.GetEggConfig("EggDonate")

	if not eggConfig then
		return false, "EGG_NOT_FOUND"
	end

	if not eggConfig.Products[amount]
		or eggConfig.Products[amount] <= 0 then

		return false, "PRODUCT_NOT_CONFIGURED"
	end

	--// Lock profile

	lockPlayerSave(player)

	local createdPets = {}
	local createdReceipt = nil

	local countersUpdated = false
	local eggHatched = nil
	local eggOpened = nil

	local ok, granted, reason, results = pcall(function()

		if player:GetAttribute("DataReady") ~= true then
			return false, "DATA_NOT_READY"
		end

		local receipts = setupPurchaseReceipts(player)

		local receiptName = "Receipt_" .. purchaseId

		--// Prevent duplicate grants

		if receipts:FindFirstChild(receiptName) then
			return true, "ALREADY_PROCESSED", nil
		end

		local playerData = player:FindFirstChild("PlayerData")
		local eggData = player:FindFirstChild("EggData")

		local eggOpenedFolder =
			eggData and eggData:FindFirstChild("EggOpened")

		eggHatched =
			playerData and playerData:FindFirstChild("EggHatched")

		eggOpened =
			eggOpenedFolder and eggOpenedFolder:FindFirstChild("EggDonate")

		if not eggHatched or not eggOpened then
			return false, "EGG_DATA_MISSING"
		end

		local results = {}

		--// Roll and create each paid pet

		for index = 1, amount do

			local petName = rollDonatePet()
			local pattern = PetModule.RollPattern()
			local tier = PetModule.RollTier()

			if not petName then
				return false, "PET_ROLL_FAILED"
			end

			local petConfig = PetModule.GetPetConfig(petName)

			if not petConfig then
				return false, "PET_CONFIG_MISSING"
			end

			local petFolder, createError =
				PetServiceModule.CreatePet(
					player,
					petName,
					pattern,
					tier,
					true
				)

			if not petFolder then
				return false, createError or "PET_CREATE_FAILED"
			end

			table.insert(createdPets, petFolder)

			--// Purchased marker

			local marker = Instance.new("BoolValue")
			marker.Name = "PurchasedWithRobux"
			marker.Value = true
			marker.Parent = petFolder

			table.insert(results, {
				PetId = petFolder.Name,

				PetName = petName,

				DisplayName =
					PetModule.GetDisplayName(petName),

				Rarity = petConfig.Rarity,

				Pattern = pattern,
				Tier = tier,

				AutoDeleted = false,
			})
		end
		
		--// Verify purchased pets
		print(
			"[DONATE EGG CHECK]",
			"Requested:", amount,
			"Created:", #createdPets,
			"Results:", #results
		)

		if #createdPets ~= amount or #results ~= amount then

			warn(
				"[DONATE EGG ERROR]",
				"Incomplete pet batch!",
				"Expected:", amount,
				"Created:", #createdPets,
				"Results:", #results
			)

			return false, "INCOMPLETE_BATCH"
		end

		--// Update hatch counters

		eggHatched.Value += amount
		eggOpened.Value += amount

		countersUpdated = true

		--// Save receipt marker

		createdReceipt = Instance.new("NumberValue")

		createdReceipt.Name = receiptName
		createdReceipt.Value = os.time()
		createdReceipt.Parent = receipts

		--// Save pets + receipt together

		local saved, saveError = savePlayerUnlocked(player)

		if not saved then

			warn(
				"DONATE EGG SAVE FAILED:",
				player.Name,
				purchaseId,
				saveError
			)

			return false, "SAVE_FAILED"
		end

		return true, "PURCHASE_GRANTED", results
	end)

	--// Rollback on failure

	if not ok or not granted then

		for _, petFolder in ipairs(createdPets) do

			if petFolder.Parent then
				petFolder:Destroy()
			end
		end

		if createdReceipt and createdReceipt.Parent then
			createdReceipt:Destroy()
		end

		if countersUpdated then
			eggHatched.Value -= amount
			eggOpened.Value -= amount
		end
	end

	unlockPlayerSave(player)

	if not ok then

		warn(
			"DONATE EGG GRANT ERROR:",
			player.Name,
			granted
		)

		return false, "PURCHASE_FAILED"
	end

	return granted, reason, results
end

local function runSavedShopPurchase(player, applyChange)
	lockPlayerSave(player)
	
	local rollback = nil
	local ok, granted, reason = pcall(function()
		if player:GetAttribute("DataReady") ~= true then
			return false, "DATA_NOT_READY"
		end
		
		local accepted, result = applyChange(function(undo)
			rollback = undo
		end)
		
		if not accepted then
			return false, result
		end
		
		local saved, saveError = savePlayerUnlocked(player)
		if not saved then
			warn("SHOP PURCHASE SAVE FAILED:", player.Name, saveError)
			return false, "SAVE_FAILED"
		end
		
		return true, "PURCHASE_GRANTED"
	end)
	
	if not ok or not granted then
		if rollback then
			local restored, restoreError = pcall(rollback)
			if not restored then
				warn("SHOP PURCHASE ROLLBACK FAILED:", player.Name, restoreError)
			end
		end
	end
	
	unlockPlayerSave(player)
	
	if not ok then
		warn("SHOP PURCHASE ERROR:", player.Name, granted)
		return false, "PURCHASE_FAILED"
	end
	
	return granted, reason 
end

grantPassPurchaseFunction.OnInvoke = function(player, passId)
	if not player or not player:IsA("Player") then
		return false, "INVALID_PLAYER"
	end
	
	if player:GetAttribute("DataReady") ~= true then
		return false, "DATA_NOT_READY"
	end
	
	if typeof(passId) ~= "string" or not ShopModule.IsPassConfigured(passId) then
		return false, "NOT_CONFIGURED"
	end
	
	return runSavedShopPurchase(player, function(registerUndo)
		local data = player:FindFirstChild("PlayerData")
		local ownedFolder = data and data:FindFirstChild("Gamepasses")
		local equippedFolder = data and data:FindFirstChild("EquippedGamepasses")
		
		local owned = ownedFolder and ownedFolder:FindFirstChild(passId)
		local equipped = equippedFolder and equippedFolder:FindFirstChild(passId)
		local balance = data and data:FindFirstChild("SrRobux")
		
		if not owned or not owned:IsA("BoolValue")
			or not equipped or not equipped:IsA("BoolValue")
			or not balance or not balance:IsA("IntValue") then
			return false, "PASS_DATA_MISSING"
		end
		
		if owned.Value then
			return false, "ALREADY_OWNED"
		end
		
		local price = ShopModule.GetPassPrice(passId, "SRRobux")
		if not price then
			return false, "NOT_CONFIGURED"
		end
		
		if balance.Value < price then
			return false, "NOT_ENOUGH_SRROBUX"
		end
		
		local oldBalance = balance.Value
		local oldOwned = owned.Value
		local oldEquipped = equipped.Value
		
		registerUndo(function()
			balance.Value += price
			owned.Value = oldOwned
			equipped.Value = oldEquipped
		end)
		
		balance.Value = oldBalance - price
		owned.Value = true 
		equipped.Value = true
		
		return true 
	end)
end

grantSRPotionPurchaseFunction.OnInvoke = function(player, potionId, amount)
	if not player or not player:IsA("Player") then
		return false, "INVALID_PLAYER"
	end
	
	if player:GetAttribute("DataReady") ~= true then
		return false, "DATA_NOT_READY"
	end
	
	if typeof(potionId) ~= "string" or (amount ~= 1 and amount ~= 5 and amount ~= 10) then
		return false, "INVALID_REQUEST"
	end
	
	local price = ShopModule.GetPotionPrice(potionId, amount, "SRRobux")
	if not price then
		return false, "NOT_CONFIGURED"
	end
	
	return runSavedShopPurchase(player, function(registerUndo)
		local data = player:FindFirstChild("PlayerData")
		local balance = data and data:FindFirstChild("SrRobux")
		local potions = player:FindFirstChild("Potions")
		local potion = potions and potions:FindFirstChild(potionId)
		
		if not balance or not balance:IsA("IntValue") or not potion or not potion:IsA("IntValue") then
			return false, "POTION_DATA_MISSING"
		end
		
		if balance.Value < price then
			return false, "NOT_ENOUGH_SRROBUX"
		end
		
		local oldBalance = balance.Value
		local oldAmount = potion.Value
		
		registerUndo(function()
			balance.Value += price
			potion.Value -= amount
		end)
		
		balance.Value = oldBalance - price
		potion.Value = oldAmount + amount 
		
		return true
	end)
end

-- TODO: REMOVE AFTER 2.0 WIPE
-- Temporaly mogration from old pet names to StoneAge1 names.
local function migrateLegacyPetNames(player)
	local petsFolder = player:FindFirstChild("Pets")
	if not petsFolder then return end

	local migratedCount = 0

	for _, petFolder in ipairs(petsFolder:GetChildren()) do
		if petFolder:IsA("Folder") then
			local petNameValue = petFolder:FindFirstChild("PetName")

			if petNameValue and petNameValue:IsA("StringValue") then
				local oldName = petNameValue.Value
				local newName = PetModule.ResolvePetName(petNameValue.Value)

				if newName and newName ~= oldName then
					petNameValue.Value = newName
					migratedCount += 1
				end
			end
		end
	end

	if migratedCount > 0 then
		print("[PET MIGRATION 2.0]", player.Name, "Nigrated pets:", migratedCount)
	end
end

Players.PlayerAdded:Connect(function(player)
	local lockOk = acquireSessionLock(player)
	
	if not lockOk then
		player:Kick("This account is already playing on another device. Please close the other session and rejoin.")
		return
	end
	
	player:SetAttribute("DataReady", false)
	
	PlayerDataSetupModule.setup(player)
	XPModule.setupPlayer(player)
	
	setupPotions(player)
	setupPotionTimers(player)
	setupBoostData(player)
	setupPurchaseReceipts(player)
	
	local loadSuccess = loadPlayer(player)
	
	if not loadSuccess then
		warn("PLAYER DATA WAS NOT LOADED:", player.Name)
		
		releaseSessionLock(player)
		player:Kick("Не удалось загрузить ваши данные. " .. "Пожалуйста, зайдите в игру еще раз.")
		return
	end
	
	local petsFolder = player:FindFirstChild("Pets")

	if petsFolder then
		for _, petFolder in ipairs(petsFolder:GetChildren()) do
			if petFolder:IsA("Folder") then
				local isOldPet = petFolder:FindFirstChild("FuseTier") 
					or petFolder:FindFirstChild("EnergyMultiplier") 
					or petFolder:FindFirstChild("MoneyMultiplier") 
					or petFolder:FindFirstChild("XPMultiplier") 
					or petFolder:FindFirstChild("Owned")
				if isOldPet then
					petFolder:Destroy()
				end
			end
		end
	end
	
	migrateLegacyPetNames(player)
	PlayerDataSetupModule.setup(player)
	XPModule.setupPlayer(player)
	
	setupPotions(player)
	setupPotionTimers(player)
	setupBoostData(player)
	setupPurchaseReceipts(player)
	
	--// Start Stats Tracking
	StatsModule.StartTracking(player)
	
	local tag = require(ReplicatedStorage.Modules.TagModule)

	tag.SetupPlayer(player)
	SRResetConfig.MigratePlayer(player)

	--// Start Total Playtime
	totalPlaytimeTicks[player] = os.clock()

	player:SetAttribute("DataReady", true)
	
	print("DATA READY:", player.Name)
	playerDataLoadedEvent:Fire(player)
end)

Players.PlayerRemoving:Connect(function(player)
	if player:GetAttribute("DataReady") == true then
		
		StatsModule.StopTracking(player)
		BoostModule.RemovePlayer(player)
		
		local eggData = player:FindFirstChild("EggData")
		local lastLeaveTime = eggData and eggData:FindFirstChild("LastLeaveTime")
		
		if lastLeaveTime then
			lastLeaveTime.Value = os.time()
		end
		
		updateTotalPlaytime(player)
		totalPlaytimeTicks[player] = nil
		
		savePlayer(player)
	end
	
	releaseSessionLock(player)
end)

task.spawn(function()
	while true do
		task.wait(SESSION_LOCK_REFRESH_TIME)
		
		for _, player in ipairs(Players:GetPlayers()) do
			local refreshed, reason = refreshSessionLock(player)
			
			if not refreshed and reason == "LOCK_LOST" then
				player:SetAttribute("DataReady", false)
				player:Kick("Ваша игровая сессия была открыта " .. "на другом сервере. Пожалуйста зайдите снова.")
			end
		end
	end
end)

--// Total Playtime Update
task.spawn(function()
	while true do
		task.wait(1)

		for _, player in ipairs(Players:GetPlayers()) do
			if player:GetAttribute("DataReady") == true then
				updateTotalPlaytime(player)
			end
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(AUTOSAVE_TIME)

		for _, player in ipairs(Players:GetPlayers()) do
			if player:GetAttribute("DataReady") == true then
				savePlayer(player)
			end
		end
	end
end)

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute("DataReady") == true then
			
			StatsModule.StopTracking(player)
			BoostModule.RemovePlayer(player)
			
			local eggData = player:FindFirstChild("EggData")
			local lastLeaveTime = eggData and eggData:FindFirstChild("LastLeaveTime")

			if lastLeaveTime then
				lastLeaveTime.Value = os.time()
			end

			--// Final Total Playtime Update
			updateTotalPlaytime(player)
			totalPlaytimeTicks[player] = nil

			savePlayer(player)
		end
		releaseSessionLock(player)
	end
end)

print("DataSaveServer loaded")
