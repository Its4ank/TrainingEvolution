-- ReplicatedStorage > Modules > SkinsModule (ModuleScript)
-- Shared catalog + read-only boost API + reusable client preview.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SkinsModule = {}

SkinsModule.RarityIcons = table.freeze({
	Common = "rbxassetid://112854480991684",
	Uncommon = "rbxassetid://73311186030115",
	Rare = "rbxassetid://126078843802009",
	Epic = "rbxassetid://122769452744485",
	Legendary = "rbxassetid://120782025251828",
})

local function define(id, name, choice, tier, boosts)
	return table.freeze({
		Id = id,
		Name = name,
		ModelName = id,
		Location = "StoneAge1",
		Choice = choice,
		Tier = tier,
		Rarity = tier == 1 and "Common" or "Uncommon",
		RequiredSuperRebirths = tier - 1,
		Boosts = table.freeze(boosts),
	})
end

SkinsModule.Skins = table.freeze({
	StoneAgeBoy = define("StoneAgeBoy", "Boy", "Boy", 1, {
		Energy = 1, Rebirth = 1, Acceleration = 1, RacePower = 1,
	}),
	StoneAgeGirl = define("StoneAgeGirl", "Girl", "Girl", 1, {
		Energy = 1, Rebirth = 1, Acceleration = 1, RacePower = 1,
	}),
	StoneAgeHunter = define("StoneAgeHunter", "Hunter", "Boy", 2, {
		Energy = 1.25, Rebirth = 1.25, Acceleration = 1.25, RacePower = 1.25,
	}),
	StoneAgeHunterss = define("StoneAgeHunterss", "Huntress", "Girl", 2, {
		Energy = 1.25, Rebirth = 1.25, Acceleration = 1.25, RacePower = 1.25,
	}),
})
local ByChoice = table.freeze({
	Boy = table.freeze({"StoneAgeBoy", "StoneAgeHunter"}),
	Girl = table.freeze({"StoneAgeGirl", "StoneAgeHunterss"}),
})

local NeutralBoosts = table.freeze({
	Energy = 1,
	Rebirth = 1,
	Acceleration = 1,
	RacePower = 1
})

function SkinsModule.IsValidChoice(choice)
	return type(choice) == "string" and ByChoice[choice] ~= nil
end

function SkinsModule.GetSkin(skinId)
	if type(skinId) ~= "string" then return nil end
	return SkinsModule.Skins[skinId]
end

function SkinsModule.GetSkinForChoice(choice, tier)
	if not SkinsModule.IsValidChoice(choice) then return nil end
	return SkinsModule.GetSkin(ByChoice[choice][tier or 1])
end

-- Pure rule for future server-side unlocking; does NOT equip a skin.
function SkinsModule.IsUnlocked(skinId, choice, superRebirthCount)
	local skin = SkinsModule.GetSkin(skinId)
	return skin ~= nil and skin.Choice == choice
		and type(superRebirthCount) == "number"
		and superRebirthCount >= skin.RequiredSuperRebirths
end

function SkinsModule.GetCurrentSkin(player)
	if not player then return nil end
	-- Character is marked before CharacterAdded, so it is usable during spawning.
	local character = player.Character
	if character and character:GetAttribute("TrainingEvolutionCharacter") == true then
		return SkinsModule.GetSkin(character:GetAttribute("SkinModel"))
	end
	-- Keep the equipped boosts during the respawn gap.
	if player:GetAttribute("SkinSelected") == true then
		return SkinsModule.GetSkin(player:GetAttribute("SkinModel"))
	end
	return nil
end

function SkinsModule.GetBoosts(player)
	local skin = SkinsModule.GetCurrentSkin(player)
	return skin and skin.Boosts or NeutralBoosts
end

function SkinsModule.GetBoost(player, boostName)
	local value = SkinsModule.GetBoosts(player)[boostName]
	assert(value ~= nil, "Unknown skin boost: " .. tostring(boostName))
	return value
end

function SkinsModule.GetTemplate(skinId)
	local skin = assert(SkinsModule.GetSkin(skinId), "Unknown skin: " .. tostring(skinId))
	local root = ReplicatedStorage:WaitForChild("SkinPreviewModels")
	local folder = root:FindFirstChild(skin.Location)
	local model = folder and folder:FindFirstChild(skin.ModelName)
	assert(model and model:IsA("Model"), "Skin model missing: " .. skin.ModelName)
	assert(model.Archivable, "Skin model must be Archivable: " .. skin.ModelName)
	return model
end

-- Creates a draggable preview and returns an idempotent cleanup function.
-- IsVisible is supplied by the owning UI; no dependency on Loading/Stats.
local PreviewCleanups = setmetatable({}, {__mode = "k"})
function SkinsModule.CreatePreview(viewport, skinId, options)
	assert(RunService:IsClient(), "CreatePreview is client-only")
	assert(viewport:IsA("ViewportFrame"), "Expected ViewportFrame")
	options = options or {}
	local UserInputService = game:GetService("UserInputService")
	local template = SkinsModule.GetTemplate(skinId)
	if PreviewCleanups[viewport] then PreviewCleanups[viewport]() end
	viewport.Active = true
	for _, name in ipairs({"PreviewWorld", "PreviewCamera"}) do
		local old = viewport:FindFirstChild(name)
		if old and old:GetAttribute("TE_RuntimeLoading") then old:Destroy() end
	end
	local world = Instance.new("WorldModel")
	world.Name = "PreviewWorld"
	world:SetAttribute("TE_RuntimeLoading", true)
	world.Parent = viewport
	local model = template:Clone()
	for _, item in ipairs(model:GetDescendants()) do
		if item:IsA("Script") or item:IsA("LocalScript") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
		end
	end
	model.Parent = world
	model:PivotTo(CFrame.new())
	local camera = Instance.new("Camera")
	camera.Name = "PreviewCamera"
	camera:SetAttribute("TE_RuntimeLoading", true)
	camera.FieldOfView = options.CameraFOV or 35
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	local bounds, size = model:GetBoundingBox()
	local center = bounds.Position
	local radius = math.max(size.Magnitude / 2, 0.1)
	local root = model:FindFirstChild("HumanoidRootPart")
	local rotation = math.pi
	if root then
		local front = root.CFrame.LookVector
		rotation = math.atan2(front.X, front.Z)
	end
	local dragInput, lastX
	local connections = {}
	local function IsVisible()
		return viewport.Visible and (not options.IsVisible or options.IsVisible())
	end
	local function UpdateCamera()
		local pixels = viewport.AbsoluteSize
		local aspect = math.max(pixels.X, 1) / math.max(pixels.Y, 1)
		local vertical = math.rad(camera.FieldOfView / 2)
		local horizontal = math.atan(math.tan(vertical) * aspect)
		local distance = radius / math.sin(math.min(vertical, horizontal)) * (options.CameraDistance or 1.10)
		local target = center + Vector3.new(0, options.CameraYOffset or 0, 0)

		--// Base Camera Position
		local baseCamera = CFrame.lookAt(
			target + Vector3.new(
				math.sin(rotation) * distance,
				0,
				math.cos(rotation) * distance
			),
			target
		)

		--// Screen Position Offsets
		local offsetX = options.ScreenOffsetX or 0
		local offsetY = options.ScreenOffsetY or 0

		local screenOffset =
			-baseCamera.RightVector * offsetX
		-baseCamera.UpVector * offsetY

		--// Final Camera Position
		camera.CFrame = baseCamera + screenOffset
	end
	table.insert(connections, viewport.InputBegan:Connect(function(input)
		if dragInput or not IsVisible() then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragInput, lastX = input, input.Position.X
		end
	end))
	table.insert(connections, UserInputService.InputChanged:Connect(function(input)
		if not dragInput or not IsVisible() then return end
		local mouse = dragInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement
		local touch = dragInput.UserInputType == Enum.UserInputType.Touch and input == dragInput
		if not mouse and not touch then return end
		local x = input.Position.X
		rotation = (rotation - math.rad((x - lastX) * (options.RotationSpeed or 0.6))) % (2 * math.pi)
		lastX = x
		UpdateCamera()
	end))
	table.insert(connections, UserInputService.InputEnded:Connect(function(input)
		if dragInput and (input == dragInput or (dragInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseButton1)) then
			dragInput = nil
		end
	end))
	table.insert(connections, viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(UpdateCamera))
	local cleaned = false
	local function cleanup()
		if cleaned then return end
		cleaned = true
		for _, connection in ipairs(connections) do connection:Disconnect() end
		if viewport.CurrentCamera == camera then viewport.CurrentCamera = nil end
		world:Destroy()
		camera:Destroy()
		PreviewCleanups[viewport] = nil
	end
	PreviewCleanups[viewport] = cleanup
	table.insert(connections, viewport.Destroying:Connect(cleanup))
	UpdateCamera()
	return cleanup
end

return table.freeze(SkinsModule)
