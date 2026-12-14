--// EggUI v1.4

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local MarketplaceService = game:GetService("MarketplaceService")

local player = Players.LocalPlayer

--// Modules
local EggModule = require(ReplicatedStorage.Modules.EggModule)
local PetModule = require(ReplicatedStorage.Modules.PetModule)
local FormatModule = require(ReplicatedStorage.Modules.FormatModule)
local MenuManager = require(ReplicatedStorage.Modules.MenuManager)
local ShopModule = require(ReplicatedStorage.Modules.ShopModule)
local DonateEggEffects = require(ReplicatedStorage.Modules.DonateEggEffects)

--// Root
local raceGui = script.Parent
local guiFolder = raceGui:WaitForChild("GuiFolder")

local eggFolder = guiFolder:WaitForChild("EggFolder")
local eggHost = eggFolder:WaitForChild("EggHost")
local eggAutoDelMenu = eggHost:WaitForChild("EggAutoDelMenu")
local tapTutorial = eggFolder:WaitForChild("TapTutorial")

--// Auto Stop OpenButton
local autoStopOpenButton = eggFolder:WaitForChild("AutoStopOpenButton")
local eggAutoStopLabel = autoStopOpenButton:WaitForChild("EggAutoStopLabel")

local AUTO_STOP_BUTTON_IMAGES = {
	Select = "rbxassetid://130954197767732",
	Default = "rbxassetid://120585005049586",
}

local raceGui = eggFolder.Parent.Parent
MenuManager.init(raceGui)
MenuManager.register("Egg", eggHost)

--// Egg zone
local petStoneAgeEggFolder = workspace:WaitForChild("PetStoneAgeEggFolder")
local egg1World = petStoneAgeEggFolder:WaitForChild("Egg1")
local egg1Zone = egg1World:WaitForChild("Egg1Zone")

local donateEggWorld = petStoneAgeEggFolder:WaitForChild("DonatEgg")

local donateEggZone = donateEggWorld:WaitForChild("DonateEggZone")

local insideEggZone = false

local hatchHostSingle = eggFolder:WaitForChild("EggHatchHost")
local hatchHostDuo = eggFolder:WaitForChild("EggHatchHostDuo")
local hatchHostTrio = eggFolder:WaitForChild("EggHatchHostTrio")

--// Donate hatch hosts
local donatHatchSingle = eggFolder:WaitForChild("DonatEggHatchHost")
local donatHatchDuo = eggFolder:WaitForChild("DonatEggHatchHostDuo")
local donatHatchTrio = eggFolder:WaitForChild("DonatEggHatchHostTrio")

local allHatchHosts = {
	hatchHostSingle,
	hatchHostDuo,
	hatchHostTrio,

	donatHatchSingle,
	donatHatchDuo,
	donatHatchTrio,
}

local function hideAllHatchHosts()
	for _, host in ipairs(allHatchHosts) do
		host.Visible = false
	end
end

local eggWarning = eggFolder:WaitForChild("EggWarning")

--// Remotes
local eggEvent = ReplicatedStorage:WaitForChild("EggEvent")

local hatchRequestFunction = eggEvent:WaitForChild("HatchRequestFunction")
local eggStateFunction = eggEvent:WaitForChild("EggStateFunction")
local specificAutoDeleteEvent = eggEvent:WaitForChild("SpecificAutoDeleteEvent")
local globalAutoDeleteEvent = eggEvent:WaitForChild("GlobalAutoDeleteEvent")
local eggDataChangedEvent = eggEvent:WaitForChild("EggDataChangedEvent")
local eggWarningEvent = eggEvent:WaitForChild("EggWarningEvent")
local donateEggPurchaseFunction = eggEvent:WaitForChild("DonateEggPurchaseFunction")
local donateEggReceiptEvent = eggEvent:WaitForChild("DonateEggReceiptEvent")

local automaticModeFunction = ReplicatedStorage:WaitForChild("ShopEvent"):WaitForChild("AutomaticModeFunction")

--// Current egg
local currentEggName = "Egg1"
local currentState = nil

local uiBusy = false
local autoHatching = false
local autoStopRequested = false

local donatePurchaseBusy = false
local donatePrices = {}

local donatePromptOpen = false
local pendingDonateResponse = nil

local currentHatchHost = nil
local currentResults = nil

local hatchState = "Idle"
local currentTapStage = 0

local warningToken = 0

--// Animation settings
local SHAKE_TIME = 0.10
local STAGE_PAUSE = 0.05

local FRAGMENT_TIME = 0.65
local FRAGMENT2_GROW_TIME = 0.50

local FLASH_IN_TIME = 0.12
local FLASH_OUT_TIME = 0.35

local AUTO_STAGE_PAUSE = 0.45

local AUTO_RESULT_TIME = (EggModule.AutoHatch and EggModule.AutoHatch.ResultDisplayTime) or 2

local function hatchDuration(duration)
	return ShopModule.GetEggHatchDuration(player, duration)
end

--// Helpers
local function showWarning(message, duration)
	if not message or message == "" then return end 

	warningToken += 1

	local token = warningToken

	eggWarning.Text = tostring(message)
	eggWarning.Visible = true

	task.delay(duration or 2.5, function()
		if warningToken ~= token then return end 

		eggWarning.Visible = false
	end)
end

local function getErrorMessage(errorCode)
	local messages = {
		DataNotReady = "Player data is still loading.",
		HatchBusy = "Please wait for the current egg opening.",
		UnknownEgg = "Egg not found.",
		InvalidEgg = "Egg not found.",
		StorageFull = "Pet inventory is full!",
		NotEnoughMoney = "Not enough Money!",
		MoneyNotFound = "Money data not found.",
		EggOpenedNotFound = "Egg data not found.",
		EggDataMissing = "Egg data is not ready.",
		PetRollFailed = "Could not open egg.",
		PetCreateFailed = "Could not create pet.",
		ServerError = "Egg server error.",
		HatchCooldown = "Please wait defore opening another egg.",
	}

	return messages[errorCode] or tostring(errorCode or "Unknown error.")
end

local function setImage(object, image)
	if not object then return end 
	if not image or image == "" then return end 

	if object:IsA("ImageLabel") or object:IsA("ImageButton") then
		object.Image = image
	end
end

--// Auto Stop Button State
local function updateAutoStopButtonState(isEnabled)
	local state = isEnabled and "Select" or "Default"

	eggAutoStopLabel.Text = isEnabled and "On Auto" or "Off Auto"

	setImage(autoStopOpenButton, AUTO_STOP_BUTTON_IMAGES[state])
end

autoStopOpenButton.Visible = false
updateAutoStopButtonState(false)

local function isInsideZone(rootPart, zone)
	if not rootPart or not zone then
		return false
	end

	local cf
	local size

	if zone:IsA("BasePart") then

		cf = zone.CFrame
		size = zone.Size

	elseif zone:IsA("Model") then

		cf, size = zone:GetBoundingBox()

	else
		return false
	end

	local position =
		cf:PointToObjectSpace(rootPart.Position)

	local half = size * 0.5

	return math.abs(position.X) <= half.X
		and math.abs(position.Y) <= half.Y
		and math.abs(position.Z) <= half.Z
end

local function getEggAtPosition(rootPart)
	if isInsideZone(rootPart, egg1Zone) then
		return "Egg1"
	end

	if isInsideZone(rootPart, donateEggZone) then
		return "EggDonate"
	end

	return nil
end

--// Viewport helpers
local function clearViewport(viewport)
	if not viewport then return end 

	for _, child in ipairs(viewport:GetChildren()) do
		if child:IsA("Camera") or child:IsA("WorldModel") or child:IsA("Model") or child:IsA("BasePart") then
			child:Destroy()
		end
	end
end

local function findPetModel(petName)
	local config = PetModule.GetPetConfig(petName)
	if not config then return nil end

	local modelName = config.ModelName or petName
	local modelFolder = config.ModelFolder or "Egg1"

	local previewRoot = ReplicatedStorage:FindFirstChild("PetPreviewModels")
	local eraFolder = previewRoot and previewRoot:FindFirstChild("StoneAge1")
	local categoryFolder = eraFolder and eraFolder:FindFirstChild(modelFolder)

	if not categoryFolder then
		warn("EGG UI: Model folder not found:", modelFolder)
		return nil
	end

	local model = categoryFolder:FindFirstChild(modelName)
	if not model then
		warn("EGG UI: Model not found:", modelFolder, modelName)
	end

	return model
end

local function setupViewport(viewport, petName)
	if not viewport or not viewport:IsA("ViewportFrame") then return end 

	clearViewport(viewport)

	local template = findPetModel(petName)
	if not template then 
		warn("EGG VIEWPORT: Pet model not found:", currentEggName, petName)
		return
	end

	local worldModel = Instance.new("WorldModel")
	worldModel.Name = "PetWorld"
	worldModel.Parent = viewport

	local clone = template:Clone()
	clone.Parent = worldModel

	for _, object in ipairs(clone:GetDescendants()) do
		if object:IsA("BasePart") then
			object.Anchored = true
			object.CanCollide = false
			object.CanTouch = false
			object.CanQuery = false
		end
	end

	local camera = Instance.new("Camera")
	camera.Name = "PetCamera"
	camera.Parent = viewport 

	local zoomMultiplier = 3
	camera.FieldOfView = math.deg(2 * math.atan(math.tan(math.rad(camera.FieldOfView / 2)) / zoomMultiplier))

	viewport.CurrentCamera = camera

	local boundingCFrame
	local boundingSize

	if clone:IsA("Model") then
		boundingCFrame, boundingSize = clone:GetBoundingBox()

		local pivot = clone:GetPivot()
		local relativePivot = boundingCFrame:ToObjectSpace(pivot)

		clone:PivotTo(CFrame.Angles(0, 0, 0) * relativePivot)

	elseif clone:IsA("BasePart") then
		boundingCFrame = clone.CFrame
		boundingSize = clone.Size

		clone.CFrame = CFrame.Angles(0, 0, 0)
	else 
		warn("EGG VARNING: Unsupported pet object:", clone.ClassName, petName)

		worldModel:Destroy()
		camera:Destroy()
		return
	end

	-- Recalculate after centering
	if clone:IsA("Model") then 
		boundingCFrame, boundingSize = clone:GetBoundingBox()
	end

	local maxSize = math.max(boundingSize.X, boundingSize.Y, boundingSize.Z)

	if maxSize <= 0 then maxSize = 5 end 

	local center = boundingCFrame.Position
	local distance = maxSize * 2.1

	camera.CFrame = CFrame.lookAt(center + Vector3.new(0, boundingSize.Y * 0.05, -distance), center)
end

--// EggHost object
local buy1Button = eggHost:WaitForChild("EggBuy1")
local buy3Button = eggHost:WaitForChild("EggBuy3")
local buyAutoButton = eggHost:WaitForChild("EggBuyAuto")
local buy1Price = buy1Button:WaitForChild("EggBuyPrice")
local buy3Price = buy3Button:WaitForChild("EggBuyPrice")
local buyAutoPrice = buyAutoButton:WaitForChild("EggBuyPrice")
local buy1Kay = eggHost:WaitForChild("EggBuy1Kay")
local buy3Kay = eggHost:WaitForChild("EggBuy3Kay")
local buyAutoKay = eggHost:WaitForChild("EggBuyAutoKay")
local luckBarWindow = eggHost:WaitForChild("EggLuckBarWindow")
local luckBar = luckBarWindow:WaitForChild("EggLuckBar")
local luckLabel = eggHost:WaitForChild("EggLuckBarLabel")
local luckInfoButton = eggHost:WaitForChild("EggLuckInfoButton")
local hatch3Label = eggHost:WaitForChild("EggHatch3Label")
local hatch3Number = eggHost:WaitForChild("EggHatch3Number")
local autoNumberLabel = eggHost:WaitForChild("EggAutoNumberLabel")
local autoNumber = eggHost:WaitForChild("EggAutoNumber")

--// Save original Egg1 UI visibility
local normalEggVisibility = {
	Buy1Kay = buy1Kay.Visible,
	Buy3Kay = buy3Kay.Visible,
	BuyAutoKay = buyAutoKay.Visible,

	LuckBarWindow = luckBarWindow.Visible,
	LuckLabel = luckLabel.Visible,
	LuckInfoButton = luckInfoButton.Visible,

	AutoDeleteMenu = eggAutoDelMenu.Visible,

	BuyAutoButton = buyAutoButton.Visible,
}

--// Pet buttons
local petButtonConnections = {}

local function clearPetButtonConnections()
	for _, connection in ipairs(petButtonConnections) do
		connection:Disconnect()
	end

	table.clear(petButtonConnections)
end

local function updateEggPetButtons(state)
	clearPetButtonConnections()

	for _, petData in ipairs(state.Pets or {}) do
		local button = eggHost:FindFirstChild(petData.ButtonName)

		if button then
			local viewport = button:FindFirstChild("EggPetViewModel")
			local nameLabel = button:FindFirstChild("EggPetName")
			local percentLabel = button:FindFirstChild("EggPetPercent")

			local autoDeleteIcon = button:FindFirstChild("EggAutoDelIcon")

			if nameLabel then
				nameLabel.Text = petData.DisplayName or petData.PetName 
			end

			if percentLabel then
				percentLabel.Text = FormatModule.FormatPercent(petData.Chance)
			end

			setupViewport(viewport, petData.PetName)

			if autoDeleteIcon then 
				autoDeleteIcon.Visible = currentEggName ~= "EggDonate" and petData.SpecificAutoDelete == true
			end

			if button:IsA("GuiButton") then
				local connection = button.Activated:Connect(function()
					if currentEggName == "EggDonate" then
						return
					end

					if uiBusy then return end 

					specificAutoDeleteEvent:FireServer(currentEggName, petData.PetName)
				end)

				table.insert(petButtonConnections, connection)
			end
		end
	end
end

--// Global Auto Delete
local rarityButtons = {
	Common = eggAutoDelMenu:WaitForChild("EggAutoDelCommonOP"),
	Uncommon = eggAutoDelMenu:WaitForChild("EggAutoDelUncommonOP"),
	Rare = eggAutoDelMenu:WaitForChild("EggAutoDelRareOP"),
	Epic = eggAutoDelMenu:WaitForChild("EggAutoDelEpicOP"),
	Legendary = eggAutoDelMenu:WaitForChild("EggAutoDelLegendaryOP"),
}

local function updateGlobalAutoDelete(state)
	for rarityName, button in pairs(rarityButtons) do
		local enabled = state.GlobalAutoDelete and state.GlobalAutoDelete[rarityName] == true
		local icon = button:FindFirstChild("AutoDelIcon")

		if icon then icon.Visible = enabled end
	end
end

local function toggleGlobalAutoDelete(rarityName)
	if currentEggName == "EggDonate" then
		return
	end

	if uiBusy then return end 

	globalAutoDeleteEvent:FireServer(rarityName)
end

rarityButtons.Common.MouseButton1Click:Connect(function()
	toggleGlobalAutoDelete("Common")
end)

rarityButtons.Uncommon.Activated:Connect(function()
	toggleGlobalAutoDelete("Uncommon")
end)

rarityButtons.Rare.Activated:Connect(function()
	toggleGlobalAutoDelete("Rare")
end)

rarityButtons.Epic.Activated:Connect(function()
	toggleGlobalAutoDelete("Epic")
end)

rarityButtons.Legendary.Activated:Connect(function()
	toggleGlobalAutoDelete("Legendary")
end)

--// State refresh
local function refreshEggUI()
	if not eggHost.Visible then
		return
	end

	local requestedEgg = currentEggName

	local success, state = pcall(function()

		return eggStateFunction:InvokeServer(requestedEgg)
	end)

	if not success or not state then
		return
	end

	if requestedEgg ~= currentEggName
		or not eggHost.Visible then

		return
	end

	currentState = state

	local isDonate = state.IsDonateEgg == true

	if isDonate then
		local prices = state.Prices or {}

		buy1Price.Text =
			tostring(donatePrices[1] or prices[1] or 30) .. " R$"

		buy3Price.Text =
			tostring(donatePrices[2] or prices[2] or 60) .. " R$"

		buyAutoPrice.Text =
			tostring(donatePrices[3] or prices[3] or 90) .. " R$"

		hatch3Number.Text = "x2"
		hatch3Label.Text = "OPEN 2"

		autoNumber.Text = "x3"
		autoNumberLabel.Text = "OPEN 3"

		buyAutoButton.Visible = true

		buy1Kay.Visible = normalEggVisibility.Buy1Kay
		buy3Kay.Visible = normalEggVisibility.Buy3Kay
		buyAutoKay.Visible = normalEggVisibility.BuyAutoKay

		luckBarWindow.Visible = false
		luckLabel.Visible = false
		luckInfoButton.Visible = false

		eggAutoDelMenu.Visible = false
	else
		--// Restore normal Egg1 UI
		buy1Kay.Visible = normalEggVisibility.Buy1Kay
		buy3Kay.Visible = normalEggVisibility.Buy3Kay
		buyAutoKay.Visible = normalEggVisibility.BuyAutoKay

		luckBarWindow.Visible =
			normalEggVisibility.LuckBarWindow

		luckLabel.Visible =
			normalEggVisibility.LuckLabel

		luckInfoButton.Visible =
			normalEggVisibility.LuckInfoButton

		eggAutoDelMenu.Visible =
			normalEggVisibility.AutoDeleteMenu

		buyAutoButton.Visible =
			normalEggVisibility.BuyAutoButton

		buy1Price.Text =
			FormatModule.FormatNumber(state.CurrentPrice or 0)

		local availableAmount = state.AvailableAmount or 0

		hatch3Number.Text = "x" .. tostring(availableAmount)
		autoNumber.Text = "x" .. tostring(availableAmount)

		hatch3Label.Text =
			availableAmount > 0
			and "OPEN " .. tostring(availableAmount)
			or "OPEN"

		autoNumberLabel.Text =
			availableAmount > 0
			and "OPEN " .. tostring(availableAmount)
			or "OPEN"

		if availableAmount > 0 then

			buy3Price.Text =
				FormatModule.FormatNumber(state.BatchPrice or 0)

			buyAutoPrice.Text =
				FormatModule.FormatNumber(state.BatchPrice or 0)

		else

			buy3Price.Text =
				FormatModule.FormatNumber(state.CurrentPrice or 0)

			buyAutoPrice.Text =
				FormatModule.FormatNumber(state.CurrentPrice or 0)
		end

		luckBar.Position =
			EggModule.GetLuckBarPosition(state.LuckOpenings or 0)

		luckLabel.Text = string.format(
			"%d/%.2fx",
			state.LuckOpenings or 0,
			state.LuckMultiplier or 1
		)
	end

	updateEggPetButtons(state)
	updateGlobalAutoDelete(state)
end

--// Load actual Roblox prices
local function loadDonateEggPrices()

	local config = EggModule.GetEggConfig("EggDonate")

	if not config then
		return
	end

	for amount = 1, 3 do

		task.spawn(function()

			local productId = config.Products[amount]

			if not productId or productId <= 0 then
				return
			end

			local price = ShopModule.GetRegionalRobuxPrice(
				productId,
				Enum.InfoType.Product
			)

			if price then

				donatePrices[amount] = price

				if currentEggName == "EggDonate"
					and eggHost.Visible then

					refreshEggUI()
				end
			end
		end)
	end
end

--// Hatch host helpers
local function getHostForAmount(amount)
	if currentEggName == "EggDonate" then

		if amount >= 3 then
			return donatHatchTrio

		elseif amount == 2 then
			return donatHatchDuo
		end

		return donatHatchSingle
	end

	if amount >= 3 then
		return hatchHostTrio

	elseif amount == 2 then
		return hatchHostDuo
	end

	return hatchHostSingle
end

local function getEggObjects(host, index)
	local eggObject = host:FindFirstChild("Egg" .. tostring(index))
	if not eggObject then return nil end 

	local dub = eggObject:FindFirstChild("EggDub" .. tostring(index))
	if not dub then return nil end 

	local fragments = {}

	for fragmentIndex = 1, 6 do
		fragments[fragmentIndex] = dub:FindFirstChild("Fragment" .. tostring(fragmentIndex))
	end

	return {
		Egg = eggObject,
		Dub = dub,
		Fragments = fragments,

		Viewport = host:FindFirstChild("EggHatchModel" .. tostring(index)),
		RarityIcon = host:FindFirstChild("PetRarityIcon" .. tostring(index)),
		RarityLabel = host:FindFirstChild("PetRarityLabel" .. tostring(index)),
		PetName = host:FindFirstChild("EggPetName" .. tostring(index)),
		AutoDeleteIcon = host:FindFirstChild(
			"HatchAutoDelIcon" .. tostring(index),
			true
		),

		AutoDeleteLabel = host:FindFirstChild(
			"HatchAutoDelLabel" .. tostring(index),
			true
		),
	}
end

local function getHostEggs(host, amount)
	local result = {}

	for index = 1, amount do 
		local objects = getEggObjects(host, index)
		if objects then
			table.insert(result, objects)
		end
	end

	return result
end

--// Original fragment values
local fragmentOriginals = {}

local function saveFragmentOriginals(objects)
	if fragmentOriginals[objects.Dub] then return end 

	local data = {}

	for index, fragment in ipairs(objects.Fragments) do

		if fragment then
			data[index] = {
				Position = fragment.Position,
				Size = fragment.Size,
				Rotation = fragment.Rotation,

				ImageTransparency =
					(fragment:IsA("ImageLabel")
						or fragment:IsA("ImageButton"))
					and fragment.ImageTransparency
					or nil,
			}
		end
	end

	fragmentOriginals[objects.Dub] = data
end 

local function resetFragments(objects)
	saveFragmentOriginals(objects)
	local originals = fragmentOriginals[objects.Dub]

	for index, fragment in ipairs(objects.Fragments) do
		local original = originals[index]

		if fragment and original then
			fragment.Position = original.Position
			fragment.Size = original.Size 
			fragment.Rotation = original.Rotation 
			fragment.Visible = true

			if fragment:IsA("ImageLabel")
				or fragment:IsA("ImageButton") then

				fragment.ImageTransparency =
					original.ImageTransparency or 0
			end
		end
	end
end

--// Hide all auto-delete UI for Donate Eggs
local function hideDonateAutoDeleteUI(host)

	if host ~= donatHatchSingle
		and host ~= donatHatchDuo
		and host ~= donatHatchTrio then

		return
	end

	for _, object in ipairs(host:GetDescendants()) do

		if object:IsA("GuiObject") then

			local objectName = string.lower(object.Name)

			local isDeleteObject =
				string.find(objectName, "autodel", 1, true)
				or string.find(objectName, "autodelete", 1, true)

			local isDeleteText = false

			if object:IsA("TextLabel")
				or object:IsA("TextButton") then

				isDeleteText =
					string.find(
						string.lower(object.Text),
						"auto delete",
						1,
						true
					) ~= nil
			end

			if isDeleteObject or isDeleteText then
				object.Visible = false
			end
		end
	end
end

--// Reset hatch host
local function resetHatchHost(host, amount)
	local eggFrame = host:FindFirstChild("EggFrame")

	if eggFrame then
		eggFrame.Visible = true

		if eggFrame:IsA("ImageLabel") or eggFrame:IsA("ImageButton") then
			eggFrame.ImageTransparency = 1
		elseif eggFrame:IsA("Frame") then 
			eggFrame.BackgroundTransparency = 1 
		end
	end
	
	if currentEggName == "EggDonate" then
		hideDonateAutoDeleteUI(host)
	end

	local eggs = getHostEggs(host, amount)

	for index, objects in ipairs(eggs) do

		DonateEggEffects.Clear(objects.Egg)

		resetFragments(objects)

		if objects.Dub:IsA("ImageLabel")
			or objects.Dub:IsA("ImageButton") then

			objects.Dub.ImageTransparency = 0
		end

		objects.Egg.Visible = true 
		objects.Dub.Visible = false

		objects.Egg.Rotation = 0

		if objects.Egg:IsA("ImageLabel") or objects.Egg:IsA("ImageButton") then
			objects.Egg.ImageTransparency = 0
		end


		setImage(objects.Egg, EggModule.GetAnimationImage(currentEggName, "Stage1"))

		if objects.Viewport then 
			clearViewport(objects.Viewport)
			objects.Viewport.Visible = false 
		end

		if objects.RarityIcon then
			objects.RarityIcon.Visible = false 
		end 

		if objects.RarityLabel then 
			objects.RarityLabel.Visible = false 
			objects.RarityLabel.Text = ""
		end

		if objects.PetName then
			objects.PetName.Visible = false 
			objects.PetName.Text = ""
		end 

		if objects.AutoDeleteIcon then
			objects.AutoDeleteIcon.Visible = false 
		end 

		if objects.AutoDeleteLabel then
			objects.AutoDeleteLabel.Visible = false 
			objects.AutoDeleteLabel.Text = ""
		end 
	end 
end

--// Egg shake
local function tweenRotation(object, rotation, duration)
	local tween = TweenService:Create(object, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Rotation = rotation,})

	tween:Play()

	return tween
end

local function shakeEgg(object, rotation)
	if not object then return end 

	local first = tweenRotation(object, rotation, hatchDuration(SHAKE_TIME))
	first.Completed:Wait()

	local second = tweenRotation(object, 0, hatchDuration(SHAKE_TIME))
	second.Completed:Wait()
end

local function playStage(eggObjects, stage)
	local stageName = "Stage" .. tostring(stage)
	local image = EggModule.GetAnimationImage(currentEggName, stageName)

	--// Donate egg special animation
	if currentEggName == "EggDonate" then

		DonateEggEffects.PlayStage(
			eggObjects,
			stage,
			image,
			hatchDuration
		)

		return
	end

	for _, objects in ipairs(eggObjects) do
		setImage(objects.Egg, image)
	end

	local rotation

	if stage == 1 then
		rotation = 15
	elseif stage == 2 then
		rotation = -15
	elseif stage == 3 then 
		rotation = 15
	else 
		rotation = -20
	end 

	local finished = 0

	for _, objects in ipairs(eggObjects) do
		task.spawn(function()
			shakeEgg(objects.Egg, rotation)
			finished += 1
		end)
	end

	while finished < #eggObjects do
		task.wait()
	end 

	task.wait(hatchDuration(STAGE_PAUSE))
end

--// Fragment animation
local fragmentTargets = {
	[1] = UDim2.new(0.478, 0, 1.5, 0),
	[3] = UDim2.new(3, 0, 0.816, 0),
	[4] = UDim2.new(-2, 0, 0.599, 0),
	[5] = UDim2.new(1.6, 0, -0.3, 0),
	[6] = UDim2.new(-0.3, 0, -0.4, 0),
}

local function shakeFragment2(fragment, tokenTable)
	if not fragment then return end 

	local baseRotation = fragment.Rotation

	task.spawn(function()
		local direction = 1 

		while tokenTable.Running do 
			fragment.Rotation = baseRotation + (direction * 5)
			direction *= -1

			task.wait(0.035)
		end

		fragment.Rotation = baseRotation
	end)
end

--// Reveal hatched pet
local function revealPet(objects, result)
	if not objects or not result then
		return
	end

	--// Check egg type
	local isDonateEgg = currentEggName == "EggDonate"

	--// Pet model
	if objects.Viewport then
		setupViewport(objects.Viewport, result.PetName)
		objects.Viewport.Visible = true
	end

	--// Pet name
	if objects.PetName then
		objects.PetName.Text =
			result.DisplayName or result.PetName

		objects.PetName.Visible = true
	end

	--// Rarity label
	if objects.RarityLabel then
		objects.RarityLabel.Text = result.Rarity or ""
		objects.RarityLabel.Visible = true
	end

	--// Rarity icon
	if objects.RarityIcon then
		local rarityIcon = PetModule.GetRarityIcon(result.Rarity)

		setImage(objects.RarityIcon, rarityIcon)
		objects.RarityIcon.Visible = true
	end

	--// Auto Delete UI
	--// Donate pets must NEVER show auto-delete indicators

	if isDonateEgg then

		if objects.AutoDeleteIcon then
			objects.AutoDeleteIcon.Visible = false
		end

		if objects.AutoDeleteLabel then
			objects.AutoDeleteLabel.Visible = false
			objects.AutoDeleteLabel.Text = ""
		end

		return
	end

	--// Normal Egg1 auto-delete behavior

	if result.AutoDeleted == true then

		if objects.AutoDeleteIcon then
			objects.AutoDeleteIcon.Visible = true
		end

		if objects.AutoDeleteLabel then
			objects.AutoDeleteLabel.Text =
				"Auto Delete " .. (result.DisplayName or result.PetName)

			objects.AutoDeleteLabel.Visible = true
		end

	else

		if objects.AutoDeleteIcon then
			objects.AutoDeleteIcon.Visible = false
		end

		if objects.AutoDeleteLabel then
			objects.AutoDeleteLabel.Visible = false
			objects.AutoDeleteLabel.Text = ""
		end
	end
end

local function flashEggFrame(host)
	local eggFrame = host:FindFirstChild("EggFrame")
	if not eggFrame then return end 

	eggFrame.Visible = true 

	local transparencyProperty

	if eggFrame:IsA("ImageLabel") or eggFrame:IsA("ImageButton") then 
		transparencyProperty = "ImageTransparency"
	else 
		transparencyProperty = "BackgroundTransparency"
	end 

	eggFrame[transparencyProperty] = 1

	local flashIn = TweenService:Create(eggFrame, TweenInfo.new(hatchDuration(FLASH_IN_TIME), Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {[transparencyProperty] = 0,})

	flashIn:Play()
	flashIn.Completed:Wait()

	local flashOut = TweenService:Create(eggFrame, TweenInfo.new(hatchDuration(FLASH_OUT_TIME), Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {[transparencyProperty] = 1,})

	flashOut:Play()
	flashOut.Completed:Wait()
end 

local function breakOneEgg(host, objects, result)
	--// Special Donate Egg explosion
	if currentEggName == "EggDonate" then
		DonateEggEffects.BreakOne(
			objects,
			result,
			revealPet,
			resetFragments,
			hatchDuration
		)
		return
	end

	objects.Egg.Visible = true

	if objects.Egg:IsA("ImageLabel") or objects.Egg:IsA("ImageButton") then
		objects.Egg.ImageTransparency = 1
	end

	objects.Dub.Visible = true

	resetFragments(objects)

	local fragment2 = objects.Fragments[2]
	local shakeToken = {Running = true,}

	shakeFragment2(fragment2, shakeToken)

	-- Other fragments fly away
	for index, target in pairs(fragmentTargets) do
		local fragment = objects.Fragments[index]

		if fragment then 
			local tween = TweenService:Create(fragment, TweenInfo.new(hatchDuration(FRAGMENT_TIME), Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Position = target,})
			tween:Play()
		end 
	end 

	-- Start Fragment2 at ~70%
	task.wait(hatchDuration(FRAGMENT_TIME * 0.70))

	if fragment2 then 
		local growTween = TweenService:Create(fragment2, TweenInfo.new(hatchDuration(FRAGMENT2_GROW_TIME), Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Size = UDim2.new(6.409, 0, 5.492, 0),})
		growTween:Play()

		-- At ~70% growth:
		task.wait(hatchDuration(FRAGMENT2_GROW_TIME * 0.70))
		revealPet(objects, result)
		task.spawn(function()
			flashEggFrame(host)
		end)

		task.wait(hatchDuration(FRAGMENT2_GROW_TIME * 0.30))
	end 

	shakeToken.Running = false 

	objects.Dub.Visible = false 
end

--// Final egg break
local function playFinalBreak(host, eggObjects, results)

	hatchState = "FinalBreak"

	local completed = 0
	local expected = #results

	if #eggObjects ~= expected then
		warn(
			"[EggUI] Hatch object count mismatch!",
			"Expected:", expected,
			"Found:", #eggObjects,
			"Host:", host.Name
		)
	end

	for index = 1, expected do

		local objects = eggObjects[index]
		local result = results[index]

		task.spawn(function()

			local success, err = pcall(function()

				if not objects then
					error("Egg objects missing at index " .. index)
				end

				if not result then
					error("Pet result missing at index " .. index)
				end

				breakOneEgg(host, objects, result)
			end)

			if not success then

				warn(
					"[EggUI] Final break failed!",
					"Egg:", index,
					"Error:", err
				)

				--// Visual fallback
				--// Pet was already granted by the server.

				if objects and result then

					local fallbackSuccess, fallbackError = pcall(function()

						DonateEggEffects.Clear(objects.Egg)

						objects.Dub.Visible = false
						objects.Egg.Visible = false

						revealPet(objects, result)
					end)

					if not fallbackSuccess then
						warn(
							"[EggUI] Fallback failed!",
							"Egg:", index,
							fallbackError
						)
					end
				end
			end

			completed += 1
		end)
	end

	while completed < expected do
		task.wait()
	end

	hatchState = "ShowingResult"
end

--// Close hatch
local function closeHatch()
	tapTutorial:SetAttribute("TapTutorialActive", false)

	if currentHatchHost then
		local amount =
			currentResults and #currentResults or 1

		local eggs = getHostEggs(currentHatchHost, amount)

		for _, objects in ipairs(eggs) do

			DonateEggEffects.Clear(objects.Egg)
		end

		currentHatchHost.Visible = false
	end

	currentHatchHost = nil
	currentResults = nil 

	currentTapStage = 0

	hatchState = "Idle"
	uiBusy = false 

	if insideEggZone then
		MenuManager.openFree("Egg")
		refreshEggUI()
	else 
		MenuManager.close("Egg")
	end
end

--// Manual hatch
local function beginManualHatch(response)
	uiBusy = true

	local amount = response.Amount or 1
	local host = getHostForAmount(amount)

	currentHatchHost = host 
	currentResults = response.Results 

	currentTapStage = 0
	hatchState = "WaitingForTap"
	tapTutorial:SetAttribute("TapTutorialActive", true)

	autoHatching = false 
	autoStopRequested = false 

	eggHost.Visible = false 

	hideAllHatchHosts()

	resetHatchHost(host, amount)

	host.Visible = true 
end

local function handleConfirmedDonateReceipt(response)

	donatePurchaseBusy = false

	local character = player.Character

	local rootPart =
		character and character:FindFirstChild("HumanoidRootPart")

	local insideDonate =
		rootPart
		and getEggAtPosition(rootPart) == "EggDonate"

	if currentEggName == "EggDonate"
		and insideDonate
		and not uiBusy
		and not autoHatching
		and hatchState == "Idle" then

		beginManualHatch(response)

	else

		showWarning(
			"Purchased pets added to your inventory!",
			4
		)
	end
end

local function handleManualTap()
	if not currentHatchHost or not currentResults then return end 

	if hatchState == "ShowingResult" then 
		closeHatch()
		return 
	end 

	if hatchState ~= "WaitingForTap" then return end 

	tapTutorial:SetAttribute("TapTutorialActive", false)
	hatchState = "AnimatingStages"
	currentTapStage += 1

	local stage = math.clamp(currentTapStage, 1, 4)
	local eggObjects = getHostEggs(currentHatchHost, #currentResults)

	task.spawn(function()
		playStage(eggObjects, stage)

		if currentTapStage >= 4 then
			playFinalBreak(currentHatchHost, eggObjects, currentResults)
		else 
			if currentEggName ~= "EggDonate" then
				local nextStage = currentTapStage + 1

				local nextImage = EggModule.GetAnimationImage(
					currentEggName,
					"Stage" .. tostring(nextStage)
				)

				for _, objects in ipairs(eggObjects) do
					setImage(objects.Egg, nextImage)
				end
			end

			hatchState = "WaitingForTap"
			tapTutorial:SetAttribute("TapTutorialActive", true)
		end
	end)
end

local function playAutoBatch(response)
	local amount = response.Amount or 1
	local host = getHostForAmount(amount)

	currentHatchHost = host 
	currentResults = response.Results 

	hatchHostSingle.Visible = false 
	hatchHostDuo.Visible = false 
	hatchHostTrio.Visible = false 

	resetHatchHost(host, amount)

	host.Visible = true 

	local eggObjects = getHostEggs(host, amount)
	hatchState = "AnimatingStages"

	for stage = 1, 4 do
		playStage(eggObjects, stage)

		if stage < 4 then 
			task.wait(hatchDuration(AUTO_STAGE_PAUSE))
		end
	end

	playFinalBreak(host, eggObjects, response.Results)

	task.wait(hatchDuration(AUTO_RESULT_TIME))
end

local function requestAutoStop()
	if not autoHatching or autoStopRequested then return end 

	autoStopRequested = true 
	updateAutoStopButtonState(false)
end

autoStopOpenButton.Activated:Connect(requestAutoStop)

local function runAutoHatch()
	if currentEggName == "EggDonate" then
		return
	end

	if autoHatching then return end

	autoHatching = true
	autoStopRequested = false
	uiBusy = true

	--// Show Auto Stop button
	updateAutoStopButtonState(true)
	autoStopOpenButton.Visible = true

	eggHost.Visible = false

	task.spawn(function()
		while autoHatching and not autoStopRequested and player:GetAttribute("AutomaticMode") == "AutoOpenEgg" and ShopModule.CanUseAutomaticMode(player, "AutoOpenEgg") do
			local success, response = pcall(function()
				return hatchRequestFunction:InvokeServer(currentEggName, EggModule.MAX_MULTI_HATCH)
			end)

			if not success then
				showWarning("Egg server error.")
				break
			end

			if not response or response.Success ~= true then
				local errorCode = response and response.Error or "ServerError"
				showWarning(getErrorMessage(errorCode))
				break
			end

			-- Current paid batch always finishes
			playAutoBatch(response)

			-- Stop was clicked during animation
			if autoStopRequested then
				break
			end

		end

		pcall(function()
			automaticModeFunction:InvokeServer("AutoOpenEgg", false)
		end)

		autoHatching = false
		autoStopRequested = false

		--// Show Auto Stop button
		updateAutoStopButtonState(false)
		autoStopOpenButton.Visible = false

		closeHatch()
	end)
end

--// Request hatch
local function requestManualHatch(requestedAmount)
	if uiBusy or autoHatching then return end 

	uiBusy = true 

	local success, response = pcall(function()
		return hatchRequestFunction:InvokeServer(currentEggName, requestedAmount)
	end)

	if not success then 
		uiBusy = false 
		showWarning("Egg server error.")
		return
	end

	if not response or response.Success ~= true then 
		uiBusy = false 

		showWarning(getErrorMessage(response and response.Error or "ServerError"))

		refreshEggUI()
		return
	end 

	beginManualHatch(response)

end

--// Paid Egg receipt result
donateEggReceiptEvent.OnClientEvent:Connect(function(response)

	if typeof(response) ~= "table" then
		return
	end

	if response.EggName ~= "EggDonate" then
		return
	end

	if typeof(response.Results) ~= "table" then
		return
	end

	-- Wait until Roblox purchase window closes
	if donatePromptOpen then
		pendingDonateResponse = response
		return
	end

	handleConfirmedDonateReceipt(response)
end)

--// Purchase window closed
MarketplaceService.PromptProductPurchaseFinished:Connect(
	function(userId, productId, isPurchased)
		if userId ~= player.UserId then
			return
		end

		local config = EggModule.GetEggConfig("EggDonate")

		if not config then
			return
		end

		local isDonateProduct = false

		for _, id in pairs(config.Products) do

			if id == productId then
				isDonateProduct = true
				break
			end
		end

		if not isDonateProduct then
			return
		end
		
		donatePromptOpen = false

		if pendingDonateResponse then

			local response = pendingDonateResponse
			pendingDonateResponse = nil

			handleConfirmedDonateReceipt(response)
		end

		-- Do not allow another purchase while a confirmed one is processing.
		-- Only the receipt event confirms that the grant was saved.
		if not isPurchased then
			donatePurchaseBusy = false
		elseif donatePurchaseBusy then
			task.delay(45, function()
				if donatePurchaseBusy and not uiBusy then
					donatePurchaseBusy = false
					if currentEggName == "EggDonate" then
						showWarning("Purchase processing delayed. Check inventory before buying again.", 5)
					end
				end
			end)
		end

		-- Do not grant pets here.
		-- ProcessReceipt handles the actual purchase.
	end
)
--// Donate Egg purchase
local function requestDonateHatch(amount)

	if uiBusy or autoHatching or donatePurchaseBusy then
		return
	end

	if currentEggName ~= "EggDonate" then
		return
	end

	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if not rootPart or getEggAtPosition(rootPart) ~= "EggDonate" then
		return
	end

	if not currentState
		or currentState.PaidRandomAllowed ~= true then

		showWarning(
			"Paid random eggs are unavailable for this account."
		)

		return
	end

	local eggConfig = EggModule.GetEggConfig("EggDonate")

	local productId =
		eggConfig
		and eggConfig.Products
		and eggConfig.Products[amount]

	if not productId or productId <= 0 then

		showWarning("Developer Product not configured.")
		return
	end

	donatePurchaseBusy = true
	donatePromptOpen = true

	local success, accepted, reason = pcall(function()

		return donateEggPurchaseFunction:InvokeServer(amount)
	end)

	if not success or not accepted then

		donatePurchaseBusy = false

		warn(
			"Donate Egg purchase failed:",
			reason
		)

		showWarning(
			"Could not open purchase. "
				.. tostring(reason or "")
		)
	end
end

local function requestBuy1()
	if currentEggName == "EggDonate" then
		requestDonateHatch(1)
		return
	end

	requestManualHatch(1)
end

local function requestBuy3()
	if currentEggName == "EggDonate" then
		requestDonateHatch(2)
		return
	end

	if uiBusy then
		return
	end

	if currentState
		and currentState.HasTripleHatch ~= true then

		showWarning("Triple hatch gamepass required!")
		return
	end

	requestManualHatch(EggModule.MAX_MULTI_HATCH)
end

local function requestAuto()
	if currentEggName == "EggDonate" then
		requestDonateHatch(3)
		return
	end

	if uiBusy or autoHatching then return end 

	if currentState and currentState.HasAutoHatch ~= true then 
		showWarning("Auto Hatch gamepass required!")
		return 
	end

	local success, accepted, reason = pcall(function()
		return automaticModeFunction:InvokeServer("AutoOpenEgg", true)
	end)

	if not success or not accepted then
		showWarning("Could not start Auto Hatch.")
		warn("Auto Hatch mode failed.", reason)
		return
	end

	runAutoHatch()
end

--// Buy buttons
buy1Button.Activated:Connect(requestBuy1)
buy3Button.Activated:Connect(requestBuy3)
buyAutoButton.Activated:Connect(requestAuto)

--// HatchHost clicks
hatchHostSingle.Activated:Connect(function()
	if not autoHatching then handleManualTap() end
end)

hatchHostDuo.Activated:Connect(function()
	if not autoHatching then handleManualTap() end
end)

hatchHostTrio.Activated:Connect(function()
	if not autoHatching then handleManualTap() end
end)

--// Donate HatchHost clicks
donatHatchSingle.Activated:Connect(function()
	if not autoHatching then
		handleManualTap()
	end
end)

donatHatchDuo.Activated:Connect(function()
	if not autoHatching then
		handleManualTap()
	end
end)

donatHatchTrio.Activated:Connect(function()
	if not autoHatching then
		handleManualTap()
	end
end)

--// Luck info
luckInfoButton.Activated:Connect(function()
	showWarning("Each egg opening increases Luck by 1%, up to a maximum of x2. Luck resets if you stay offline for more than 10 minutes.", 5)
end)

--// Keyboard
UserInputService.InputBegan:Connect(function(Input, gameProcessed)
	if gameProcessed then return end 

	if UserInputService:GetFocusedTextBox() then return end 

	-- Hatch animation tasked tap/click,
	-- not E/R/T
	if not eggHost.Visible then return end 

	if 	Input.KeyCode == Enum.KeyCode.E then 
		requestBuy1()
	elseif Input.KeyCode == Enum.KeyCode.R then
		requestBuy3()
	elseif Input.KeyCode == Enum.KeyCode.T then 
		requestAuto()
	end
end)

--// Server updates
eggDataChangedEvent.OnClientEvent:Connect(function(eggName)
	if eggName and eggName ~= currentEggName then return end 
	task.defer(refreshEggUI)
end)

eggWarningEvent.OnClientEvent:Connect(function(message)
	showWarning(message)
end)

--// Live resource updates
local moneyConnection = nil 
local storageConnections = {}

local function disconnectDataConnections()
	if moneyConnection then
		moneyConnection:Disconnect()
		moneyConnection = nil 
	end

	for _, connection in ipairs(storageConnections) do
		connection:Disconnect()
	end

	table.clear(storageConnections)
end

local function connectDataSignals()
	disconnectDataConnections()

	local playerData = player:FindFirstChild("PlayerData")
	if playerData then 
		local money = playerData:FindFirstChild("Money")

		if money then
			moneyConnection = money.Changed:Connect(function()
				if eggHost.Visible and not uiBusy then
					refreshEggUI()
				end
			end)
		end

		local maxStorage = playerData:FindFirstChild("MaxPetStorage")
		if maxStorage then
			table.insert(storageConnections, maxStorage.Changed:Connect(function()
				if eggHost.Visible and not uiBusy then
					refreshEggUI()
				end
			end))
		end
	end 

	local petsFolder = player:FindFirstChild("Pets")

	if petsFolder then
		table.insert(storageConnections, petsFolder.ChildAdded:Connect(function()
			if eggHost.Visible and not uiBusy then 
				refreshEggUI()
			end
		end))

		table.insert(storageConnections, petsFolder.ChildRemoved:Connect(function()
			if eggHost.Visible and not uiBusy then 
				refreshEggUI()
			end
		end))
	end
end

--// EggHost visibility 
eggHost:GetPropertyChangedSignal("Visible"):Connect(function()
	if eggHost.Visible and hatchState == "Idle" then
		task.defer(refreshEggUI)
	end
end)

--// Egg zone detection
RunService.RenderStepped:Connect(function()
	local character = player.Character

	local rootPart =
		character and character:FindFirstChild("HumanoidRootPart")

	local zoneEggName =
		rootPart and getEggAtPosition(rootPart) or nil

	local wasInside = insideEggZone

	insideEggZone = zoneEggName ~= nil

	--// Player left all egg zones

	if not zoneEggName then

		if autoHatching then
			requestAutoStop()
		end

		if wasInside
			and hatchState == "Idle"
			and not uiBusy then

			MenuManager.close("Egg")
		end

		return
	end

	--// Player entered another egg zone

	if zoneEggName ~= currentEggName then

		-- Finish existing auto hatch first
		if autoHatching then

			requestAutoStop()
			return
		end

		-- Do not switch egg during animation
		if uiBusy or hatchState ~= "Idle" then
			return
		end

		currentEggName = zoneEggName
		currentState = nil

		MenuManager.openFree("Egg")

		task.defer(refreshEggUI)

		return
	end

	--// Player re-entered the same egg zone

	if not wasInside
		and hatchState == "Idle"
		and not uiBusy then

		MenuManager.openFree("Egg")
		task.defer(refreshEggUI)
	end
end)

--// Initial setup
hideAllHatchHosts()

eggWarning.Visible = false 

connectDataSignals()

task.spawn(function()
	while player:GetAttribute("DataReady") ~= true do 
		task.wait(0.1)
	end

	connectDataSignals()

	if eggHost.Visible then
		refreshEggUI()
	end
end)

task.spawn(loadDonateEggPrices)

player:GetAttributeChangedSignal(
	"DonateEggPolicyAllowed"
):Connect(function()

	if currentEggName == "EggDonate"
		and eggHost.Visible then

		task.defer(refreshEggUI)
	end
end)

print("EggUI 1.4 loaded")
