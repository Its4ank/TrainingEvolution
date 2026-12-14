--ShopServer 1.3v

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local MarketplaceService = game:GetService("MarketplaceService")
local PolicyService = game:GetService("PolicyService")

--// Modules
local ShopModule = require(ReplicatedStorage.Modules.ShopModule)
local EggModule = require(ReplicatedStorage.Modules.EggModule)

local BoostModule = require(ServerScriptService.Modules.BoostModule)
local BetaPurchaseTracker = require(ServerScriptService.Modules.BetaPurchaseTracker)

--// Remotes
local shopEvent = ReplicatedStorage:WaitForChild("ShopEvent")
local buyPassEvent = shopEvent:WaitForChild("BuyPassEvent")
local shopUpdateEvent = shopEvent:WaitForChild("ShopUpdateEvent")
local buyPotionEvent = shopEvent:WaitForChild("BuyPotionEvent")
local usePotionEvent = shopEvent:WaitForChild("UsePotionEvent")
local equipPassEvent = shopEvent:WaitForChild("EquipPassEvent")
local automaticModeFunction = shopEvent:WaitForChild("AutomaticModeFunction")

local eggEvent = ReplicatedStorage:WaitForChild("EggEvent")
local donateEggPurchaseFunction = eggEvent:WaitForChild("DonateEggPurchaseFunction")
local donateEggReceiptEvent = eggEvent:WaitForChild("DonateEggReceiptEvent")

local dataLoadedEvent = ReplicatedStorage:WaitForChild("TrainerEvent"):WaitForChild("PlayerDataLoadedEvent")
local grantPotionPurchase = ServerScriptService:WaitForChild("GrantPotionPurchaseFunction")
local grantPassPurchase = ServerScriptService:WaitForChild("GrantPassPurchaseFunction")
local grantSRPotionPurchase = ServerScriptService:WaitForChild("GrantSRPotionPurchaseFunction")
local grantDonateEggPurchase = ServerScriptService:WaitForChild("GrantDonateEggPurchaseFunction")

local busy = {}

--// Paid random items policy
local function checkDonateEggPolicy(player)
	local cached =
		player:GetAttribute("DonateEggPolicyAllowed")

	if cached ~= nil then
		return cached == true
	end

	local success, policy = pcall(function()

		return PolicyService:GetPolicyInfoForPlayerAsync(player)
	end)

	if not success or type(policy) ~= "table" then

		warn(
			"Donate Egg policy request failed:",
			player.Name,
			policy
		)

		return false
	end

	local allowed =
		policy.ArePaidRandomItemsRestricted == false

	if player.Parent == Players then

		player:SetAttribute(
			"DonateEggPolicyAllowed",
			allowed
		)
	end

	return allowed
end

Players.PlayerAdded:Connect(function(player)

	task.spawn(checkDonateEggPolicy, player)
end)

for _, player in ipairs(Players:GetPlayers()) do

	task.spawn(checkDonateEggPolicy, player)
end

local function report(player, itemId, success, code)
	if player.Parent == Players then
		shopUpdateEvent:FireClient(player, itemId, success, code)
	end
end

local function getPlayerData(player)
	if player:GetAttribute("DataReady") ~= true then return nil end
	local data = player:FindFirstChild("PlayerData")
	if not data or not data:IsA("Folder") then return nil end
	return data 
end

local function getPassValues(player, passId)
	local data = getPlayerData(player)
	local ownedFolder = data and data:FindFirstChild("Gamepasses")
	local equippedFolder = data and data:FindFirstChild("EquippedGamepasses")
	local owned = ownedFolder and ownedFolder:FindFirstChild(passId)
	local equipped = equippedFolder and equippedFolder:FindFirstChild(passId)
	
	if not owned or not owned:IsA("BoolValue") then return nil, nil end
	if not equipped or not equipped:IsA("BoolValue") then return nil, nil end
	
	return owned, equipped
end

local function getPotionValue(player, potionId)
	local folder = player:FindFirstChild("Potions")
	local value = folder and folder:FindFirstChild(potionId)
	
	return value and value:IsA("IntValue") and value or nil
end

local function getCurrency(player)
	local data = getPlayerData(player)
	local value = data and data:FindFirstChild("SrRobux")
	
	return value and value:IsA("IntValue") and value or nil
end

local function ensurePassValues(player)
	local data = getPlayerData(player)
	if not data then return false end
	
	local ownedFolder = data:FindFirstChild("Gamepasses")
	if not ownedFolder then
		ownedFolder = Instance.new("Folder")
		ownedFolder.Name = "Gamepasses"
		ownedFolder.Parent = data
	end
	
	local equippedFolder = data:FindFirstChild("EquippedGamepasses")
	if not equippedFolder then
		equippedFolder = Instance.new("Folder")
		equippedFolder.Name = "EquippedGamepasses"
		equippedFolder.Parent = data
	end
	
	for _, passId in ipairs(ShopModule.PassOrder) do
		if not ownedFolder:FindFirstChild(passId) then
			local value = Instance.new("BoolValue")
			value.Name = passId
			value.Value = false
			value.Parent = ownedFolder
		end
		
		if not equippedFolder:FindFirstChild(passId) then
			local value = Instance.new("BoolValue")
			value.Name = passId
			value.Value = true
			value.Parent = equippedFolder 
		end
	end
	return true
end

local function syncRobloxPasses(player)
	if not ensurePassValues(player) then return end
	
	for _, passId in ipairs(ShopModule.PassOrder) do
		local data = ShopModule.GetPass(passId)
		if type(data.GamePassId) == "number" and data.GamePassId > 0 then
			local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, data.GamePassId)
			if ok and owns and player.Parent == Players then
				local owned, equipped = getPassValues(player, passId)
				if owned then
					if not owned.Value then
						owned.Value = true
						
						if equipped then
							equipped.Value = true
						end
					end
					report(player, passId, true, "SYNC")
				end
			elseif not ok then
				warn("Shop pass sync failed:", player.Name, passId, owns)
			end
		end
	end
end

dataLoadedEvent.Event:Connect(function(player)
	task.spawn(syncRobloxPasses, player)
end)

for _, player in ipairs(Players:GetPlayers()) do
	if player:GetAttribute("DataReady") == true then
		task.spawn(syncRobloxPasses, player)
	end
end

local function lockPlayer(player, itemId)
	if busy[player] then
		report(player, itemId, false, "BUSY")
		return false
	end
	
	busy[player] = true
	return true
end

local function unlockPlayer(player)
	busy[player] = nil
end

Players.PlayerRemoving:Connect(unlockPlayer)

automaticModeFunction.OnServerInvoke = function(player, mode, enabled)
	if player:GetAttribute("DataReady") ~= true then
		return false, "DATA_NOT_READY"
	end
	
	if typeof(mode) ~= "string" or ShopModule.AutomaticModes[mode] == nil or typeof(enabled) ~= "boolean" then
		return false, "INVALID_REQUEST"
	end
	
	if enabled and not ShopModule.CanUseAutomaticMode(player, mode) then
		return false, "NOT_OWNED"
	end
	
	local currentMode = player:GetAttribute("AutomaticMode")
	
	if enabled then
		player:SetAttribute("AutomaticMode", mode)
	elseif currentMode == mode then
		player:SetAttribute("AutomaticMode", "None")
	end
	
	return true, player:GetAttribute("AutomaticMode") or "None"
end

local function processPassPurchase(player, passId, currency)
	if typeof(passId) ~= "string" or not ShopModule.GetPass(passId) then
		report(player, passId, false, "UNKNOWN_PASS")
		return
	end
	
	if currency ~= "Robux" and currency ~= "SRRobux" then
		report(player, passId, false, "INVALID_CURRENCY")
		return 
	end
	
	if ShopModule.IsPassTestActive() then
		report(player, passId, false, "NOT_CONFIGURED")
		return
	end
	
	if not ensurePassValues(player) then
		report(player, passId, false, "DATA_NOT_READY")
		return
	end
	
	if not ShopModule.IsPassConfigured(passId) then
		report(player, passId, false, "NOT_CONFIGURED")
		return
	end
	
	local owned, equipped = getPassValues(player, passId)
	if not owned then
		report(player, passId, false, "PASS_DATA_MISSING")
		return
	end
	
	if owned.Value then
		report(player, passId, false, "ALREADY_OWNED")
		return
	end
	
	local passData = ShopModule.GetPass(passId)
	local ok, robloxOwns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, passData.GamePassId)
	if not ok then
		report(player, passId, false, "OWNERSHIP_CHECK_FAILED")
		return
	end
	
	if robloxOwns then
		owned.Value = true
		equipped.Value = true
		report(player, passId, true, "ALREADY_OWNED")
		return
	end
	
	if currency == "Robux" then
		local prompted, promptError = pcall(MarketplaceService.PromptGamePassPurchase, MarketplaceService, player, passData.GamePassId)
		if not prompted then
			warn("Pass prompt failed:", player.Name, passId, promptError)
			report(player, passId, false, "PROMPT_FAILED")
		else 
			report(player, passId, true, "PROMPT_OPENED")
		end
		return
	end
	
	local balance = getCurrency(player)
	if not balance then
		report(player, passId, false, "BALANCE_MISSING")
		return
	end
	
	local price = ShopModule.GetPassPrice(passId, "SRRobux")
	if balance.Value < price then
		report(player, passId, false, "NOT_ENOUGH_SRROBUX")
		return
	end
	
	local invoked, granted, reason = pcall(grantPassPurchase.Invoke, grantPassPurchase, player, passId)
	if not invoked then
		warn("Pass grant failed:", player.Name, passId, granted)
		report(player, passId, false, "PURCHASE_FAILED")
	elseif not granted then
		report(player, passId, false, reason or "PURCHASE_FAILED")
	else 
		report(player, passId, true, "PURCHASE_GRANTED")
	end
end

buyPassEvent.OnServerEvent:Connect(function(player, passId, currency)
	if not lockPlayer(player, passId) then return end
	local ok, err = pcall(processPassPurchase, player, passId, currency)
	
	unlockPlayer(player)
	
	if not ok then
		warn("Pass request crached:", player.Name, err)
		report(player, passId, false, "PURCHASE_FAILED")
	end
end)

equipPassEvent.OnServerEvent:Connect(function(player, passId, shouldEquip)
	if typeof(passId) ~= "string" or typeof(shouldEquip) ~= "boolean" then
		report(player, passId, false, "INVALID_REQUEST")
		return
	end
	
	if not lockPlayer(player, passId) then return end
	local ok, err = pcall(function()
		if not ShopModule.GetPass(passId) then
			report(player, passId, false, "UNKNOWN_PASS")
			return
		end
		
		local owned, equipped = getPassValues(player, passId)
		if not owned or not equipped then
			report(player, passId, false, "DATA_NOT_READY")
			return
		end
		
		if not owned.Value then
			report(player, passId, false, "NOT_OWNED")
			return
		end
		
		equipped.Value = shouldEquip
		report(player, passId, true, shouldEquip and "EQUIPPED" or "UNEQUIPPED")
	end)
	
	unlockPlayer(player)
	if not ok then
		warn("Pass equip failed:", player.Name, passId, err)
		report(player, passId, false, "EQUIP_FAILED")
	end
end)

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, wasPurchased)
	if not wasPurchased then return end
	for _, passId in ipairs(ShopModule.PassOrder) do
		local data = ShopModule.GetPass(passId)
		if data.GamePassId == gamePassId then
			if not ensurePassValues(player) then
				report(player, passId, false, "DATA_NOT_READY")
				return
			end
			
			local owned, equipped = getPassValues(player, passId)
			if not owned then
				report(player, passId, false, "PASS_DATA_MISSING")
				return
			end
			
			if not owned.Value then
				owned.Value = true
				equipped.Value = true
			end
			
			report(player, passId, true, "PURCHASE_GRANTED")
			return
		end
	end
end)

local function processPotionPurchase(player, potionId, amount, currency)
	if typeof(potionId) ~= "string" or not ShopModule.Potions[potionId] then
		report(player, potionId, false, "UNKNOWN_POTION")
		return
	end
	
	if amount ~= 1 and amount ~= 5 and amount ~= 10 then
		report(player, potionId, false, "INVALID_AMOUNT")
		return
	end
	
	if currency ~= "Robux" and currency ~= "SRRobux" then
		report(player, potionId, false, "INVALID_CURRENCY")
		return
	end
	
	if not getPlayerData(player) then
		report(player, potionId, false, "DATA_NOT_READY")
		return
	end
	
	local potion = getPotionValue(player, potionId)
	if not potion then
		report(player, potionId, false, "POTION_DATA_MISSING")
		return
	end
	
	local price = ShopModule.GetPotionPrice(potionId, amount, currency)
	if not price then
		report(player, potionId, false, "NOT_CONFIGURED")
		return
	end
	
	if currency == "Robux" then
		local productId = ShopModule.Potions[potionId].Products[amount]
		if not productId then
			report(player, potionId, false, "NOT_CONFIGURED")
			return
		end
		
		local ok, err = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, productId)
		if not ok then
			warn("Potion prompt failed:", player.Name, potionId, err)
			report(player, potionId, false, "PROMPT_FAILED")
		else 
			report(player, potionId, true, "PROMPT_OPENED")
		end
		
		return
	end
	
	local balance = getCurrency(player)
	if not balance then
		report(player, potionId, false, "BALANCE_MISSING")
		return
	end

	if balance.Value < price then
		report(player, potionId, false, "NOT_ENOUGH_SRROBUX")
		return
	end

	local invoked, granted, reason = pcall(grantSRPotionPurchase.Invoke, grantSRPotionPurchase, player, potionId, amount)
	if not invoked then
		warn("Potion grant failed:", player.Name, potionId, granted)
		report(player, potionId, false, "PURCHASE_FAILED")
		return
	end

	if not granted then
		report(player, potionId, false, reason or "PURCHASE_FAILED")
		return
	end

	local tracked, trackingResult = pcall(BetaPurchaseTracker.addPurchase, player, "Potions", potionId, amount)
	if not tracked or trackingResult ~= true then
		warn("Potion tracker failed:", player.Name, potionId)
	end
	
	report(player, potionId, true, "PURCHASE_GRANTED")
end

buyPotionEvent.OnServerEvent:Connect(function(player, potionId, amount, currency)
	if not lockPlayer(player, potionId) then return end
	local ok, err = pcall(processPotionPurchase, player, potionId, amount, currency)
	
	unlockPlayer(player)
	
	if not ok then
		warn("Potion request crashed:", player.Name, err)
		report(player, potionId, false, "PURCHASE_FAILED")
	end
end)

usePotionEvent.OnServerEvent:Connect(function(player, potionId, amountMode)
	if typeof(potionId) ~= "string" or not ShopModule.Potions[potionId] then
		report(player, potionId, false, "UNKNOWN_POTION")
		return
	end
	
	if not lockPlayer(player, potionId) then return end
	local ok, err = pcall(function()
		if not ensurePassValues(player) then
			report(player, potionId, false, "DATA_NOT_READY")
			return
		end
		
		local potion = getPotionValue(player, potionId)
		if not potion then
			report(player, potionId, false, "POTION_DATA_MISSING")
			return
		end
		
		if player:GetAttribute("ProfileSaveInProgress") == true then
			report(player, potionId, false, "BUSY")
			return
		end
		
		local amount = amountMode == "Max" and potion.Value or amountMode
		if amountMode ~= "Max" and amountMode ~= 1 and amountMode ~= 5 then
			report(player, potionId, false, "INVALID_AMOUNT")
			return
		end
		
		if amount <= 0 or potion.Value < amount then
			report(player, potionId, false, "NOT_ENOUGH_POTIONS")
			return
		end
		
		local activated = BoostModule.ActivatePersonalPotion(player, ShopModule.Potions[potionId].BoostType, amount)
		if not activated then
			report(player, potionId, false, "POTION_USE_FAILED")
			return
		end
		
		potion.Value -= amount 
		report(player, potionId, true, "POTION_USED")
	end)
	
	unlockPlayer(player)
	
	if not ok then
		warn("Potion use crashed:", player.Name, potionId, err)
		report(player, potionId, false, "POTION_USE_FAILED")
	end
end)

local productToPotion = {}

for potionId, potionData in pairs(ShopModule.Potions) do
	for amount, productId in pairs(potionData.Products) do
		productToPotion[productId] = {PotionId = potionId, Amount = amount}
	end
end

--// Donate Egg products
local productToDonateAmount = {}

local donateEggConfig = EggModule.GetEggConfig("EggDonate")

for amount, productId in pairs(donateEggConfig.Products) do
	if typeof(productId) == "number" and productId > 0 then

		assert(
			productToPotion[productId] == nil,
			"Donate Egg Product ID conflicts with potion"
		)

		assert(
			productToDonateAmount[productId] == nil,
			"Duplicate Donate Egg Product ID"
		)

		productToDonateAmount[productId] = amount
	end
end

--// Donate Egg zone

local donateEggZone = workspace
	:WaitForChild("PetStoneAgeEggFolder")
	:WaitForChild("DonatEgg")
	:WaitForChild("DonatEggZone")

local lastDonatePrompt = {}

local function isInDonateEggZone(player)

	local character = player.Character

	local root =
		character and character:FindFirstChild("HumanoidRootPart")

	if not root then
		return false
	end

	local cf
	local size

	if donateEggZone:IsA("BasePart") then

		cf = donateEggZone.CFrame
		size = donateEggZone.Size

	elseif donateEggZone:IsA("Model") then

		cf, size = donateEggZone:GetBoundingBox()

	else
		return false
	end

	local position =
		cf:PointToObjectSpace(root.Position)

	local half = size * 0.5

	return math.abs(position.X) <= half.X
		and math.abs(position.Y) <= half.Y
		and math.abs(position.Z) <= half.Z
end


donateEggPurchaseFunction.OnServerInvoke = function(player, amount)
	if amount ~= 1 and amount ~= 2 and amount ~= 3 then
		return false, "INVALID_AMOUNT"
	end

	if player:GetAttribute("DataReady") ~= true then
		return false, "DATA_NOT_READY"
	end

	if not checkDonateEggPolicy(player) then
		return false, "POLICY_RESTRICTED"
	end

	if not isInDonateEggZone(player) then
		return false, "NOT_IN_EGG_ZONE"
	end

	local eggConfig = EggModule.GetEggConfig("EggDonate")

	if not eggConfig then
		return false, "EGG_NOT_FOUND"
	end

	local productId = eggConfig.Products[amount]

	if typeof(productId) ~= "number" or productId <= 0 then
		return false, "PRODUCT_NOT_CONFIGURED"
	end

	--// Anti-spam

	local now = os.clock()

	if now - (lastDonatePrompt[player] or -math.huge) < 1.5 then
		return false, "PLEASE_WAIT"
	end

	lastDonatePrompt[player] = now

	--// Open official Roblox purchase prompt

	local success, err = pcall(function()

		MarketplaceService:PromptProductPurchase(
			player,
			productId
		)
	end)

	if not success then

		warn(
			"Donate Egg purchase prompt failed:",
			player.Name,
			err
		)

		return false, "PROMPT_FAILED"
	end

	return true, "PROMPT_OPENED"
end

Players.PlayerRemoving:Connect(function(player)
	lastDonatePrompt[player] = nil
end)

--// Developer Products Receipt Handler
MarketplaceService.ProcessReceipt = function(receipt)
	local player =
		Players:GetPlayerByUserId(receipt.PlayerId)

	if not player
		or player:GetAttribute("DataReady") ~= true then

		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	--// DONATE EGG PURCHASES

	local donateAmount =
		productToDonateAmount[receipt.ProductId]

	if donateAmount then

		if not checkDonateEggPolicy(player) then

			warn(
				"Donate Egg receipt blocked by policy:",
				player.Name,
				receipt.PurchaseId
			)

			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		local ok, granted, reason, results = pcall(
			grantDonateEggPurchase.Invoke,
			grantDonateEggPurchase,
			player,
			tostring(receipt.PurchaseId),
			donateAmount
		)

		if not ok or not granted then

			warn(
				"DONATE EGG RECEIPT FAILED:",
				player.Name,
				receipt.PurchaseId,
				ok and reason or granted
			)

			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		--// Notify client only after a new successful grant

		if reason == "PURCHASE_GRANTED" then

			donateEggReceiptEvent:FireClient(player, {
				EggName = "EggDonate",
				Amount = donateAmount,
				Results = results,
				PurchaseId = tostring(receipt.PurchaseId),
			})

			print(
				"[DONATE EGG PURCHASE]",
				player.Name,
				"received",
				donateAmount,
				"pets"
			)
		end

		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	--// EXISTING POTION PURCHASES

	local product = productToPotion[receipt.ProductId]

	if product then

		local ok, granted, reason = pcall(
			grantPotionPurchase.Invoke,
			grantPotionPurchase,
			player,
			tostring(receipt.PurchaseId),
			product.PotionId,
			product.Amount
		)

		if not ok or not granted then

			warn(
				"Potion receipt grant failed:",
				player.Name,
				receipt.PurchaseId,
				ok and reason or granted
			)

			return Enum.ProductPurchaseDecision.NotProcessedYet
		end

		if reason == "PURCHASE_GRANTED" then

			local tracked, trackingResult = pcall(
				BetaPurchaseTracker.addPurchase,
				player,
				"Potions",
				product.PotionId,
				product.Amount
			)

			if not tracked or trackingResult ~= true then

				warn(
					"Potion tracker failed:",
					player.Name,
					receipt.PurchaseId
				)
			end
		end

		report(
			player,
			product.PotionId,
			true,
			"PURCHASE_GRANTED"
		)

		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	--// UNKNOWN PRODUCT

	warn(
		"Unknown developer product:",
		receipt.ProductId,
		receipt.PurchaseId
	)

	return Enum.ProductPurchaseDecision.NotProcessedYet
end
