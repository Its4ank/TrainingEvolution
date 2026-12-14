-- Training Evolution | LoadUI v4 (one controller per client session)
-- StarterGui > RaceGui > LoadUI (LocalScript)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local RaceGui = script.Parent
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
-- Acquire ownership before any GUI waits or changes. A second clone must not
-- reset progress, remove the animation cache, or connect another remote handler.
local owner = LocalPlayer:FindFirstChild("TE_LoadUIOwner")
if owner and owner:IsA("ObjectValue") then
	local activeScript = owner.Value
	if activeScript and activeScript:IsDescendantOf(PlayerGui) then
		warn("[LoadUI] Duplicate controller blocked:", script:GetFullName())
		if activeScript.Parent ~= RaceGui and RaceGui:IsA("ScreenGui") then
			RaceGui:Destroy()
		end
		return
	end
elseif owner then
	error("TE_LoadUIOwner must be an ObjectValue")
end
if not owner then
	owner = Instance.new("ObjectValue")
	owner.Name = "TE_LoadUIOwner"
	owner.Value = script
	owner.Parent = LocalPlayer
else
	owner.Value = script
end
print("[LoadUI] Controller started:", script:GetFullName())
local LoadingFolder = RaceGui:WaitForChild("GuiFolder"):WaitForChild("LoadingFolder")
local HostLoadGame = LoadingFolder:WaitForChild("HostLoadGame")
local SkinSelectMenu = LoadingFolder:WaitForChild("SkinSelectMenu")
local LoadPercentLabel = HostLoadGame:WaitForChild("LoadPercentLabel")
local LoadTextLabel = HostLoadGame:WaitForChild("LoadTextLabel")
local PhaseAttribute = "TE_LoadUIPhase" -- client-local session marker, not saved
local previousPhase = LocalPlayer:GetAttribute(PhaseAttribute)
RaceGui.ResetOnSpawn = false
RaceGui.Enabled = true
HostLoadGame.ZIndex = math.max(50, HostLoadGame.ZIndex)
SkinSelectMenu.ZIndex = math.max(50, SkinSelectMenu.ZIndex)
if previousPhase == "Finished" then
	HostLoadGame.Visible = false
	SkinSelectMenu.Visible = false
	HostLoadGame:SetAttribute("LoadAnimationFinished", true)
	return
end
local ResumeSelection = previousPhase == "Choosing" or previousPhase == "Entering"
HostLoadGame.Visible = not ResumeSelection
SkinSelectMenu.Visible = ResumeSelection
if not ResumeSelection then LocalPlayer:SetAttribute(PhaseAttribute, "Loading") end
HostLoadGame:SetAttribute("LoadAnimationFinished", false)
HostLoadGame:SetAttribute("LoadProgress", 0)
HostLoadGame:SetAttribute("AnimationAssetsReady", false)
LoadPercentLabel.Text = "0%"
LoadTextLabel.Text = "Loading."

local BoyViewport = SkinSelectMenu:WaitForChild("BoyViewport")
local GirlViewport = SkinSelectMenu:WaitForChild("GirlViewport")
local BoySelectButton = SkinSelectMenu:WaitForChild("BoySelectButton")
local GirlSelectButton = SkinSelectMenu:WaitForChild("GirlSelectButton")
assert(BoyViewport:IsA("ViewportFrame") and GirlViewport:IsA("ViewportFrame"), "Skin previews must be ViewportFrames")
assert(BoySelectButton:IsA("GuiButton") and GirlSelectButton:IsA("GuiButton"), "Skin selection controls must be GuiButtons")
local SelectSkin = ReplicatedStorage:WaitForChild("LoadingEvent"):WaitForChild("SelectSkin")
assert(SelectSkin:IsA("RemoteEvent"), "LoadingEvent.SelectSkin must be a RemoteEvent")
local SkinFolder = ReplicatedStorage:WaitForChild("SkinPreviewModels"):WaitForChild("StoneAge1")
local LoadingModule = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("LoadingModule"))

local RunAnimation = {
	HumRun1 = "rbxassetid://117666965540208",
	HumRun2 = "rbxassetid://117418855203266",
	HumRun3 = "rbxassetid://76107943034773",
	HumRun4 = "rbxassetid://120049255559750",
	HumRun5 = "rbxassetid://135788099059232",
	HumRun6 = "rbxassetid://110880530310791",
	HumRun7 = "rbxassetid://109454549479554",
	HumRun8 = "rbxassetid://121706625028095",
	LogRun1 = "rbxassetid://88344638065123",
	LogRun2 = "rbxassetid://123837736380747",
	LogRun3 = "rbxassetid://117508645722323",
	LogRun4 = "rbxassetid://138522533518585",
	LogRun5 = "rbxassetid://106195603649420",
	LogRun6 = "rbxassetid://139615672776475",
	LogRun7 = "rbxassetid://120390796111451",
	LogRun8 = "rbxassetid://109479362559022",
}
local Settings = {
	StartX = 0.005, EndX = 0.975, PositionY = 0.683,
	LogSize = UDim2.fromScale(0.17, 0.18),
	HumSize = UDim2.fromScale(0.85, 1.65),
	HumPosition = UDim2.fromScale(0.5, 0.08),
	HumFrames = 8, LogFrames = 8,
	MinHumFPS = 8, MaxHumFPS = 24, LogRotations = 24,
	SmoothSpeed = 8, DotsInterval = 0.4, PreloadTimeout = 30,
	FadeInDuration = 0.7, BlackScreenDuration = 0.2, FadeOutDuration = 1,
	SkinRotationSpeed = 0.6, SkinCameraFOV = 35, SkinCameraDistance = 1.10,
	SelectionTimeout = 30, CharacterTimeout = 20,
}
local SelectionBusy = false
local Finishing = false
local SelectionMenuOpened = false
local RequestSerial = 0
local AnimationCache, Log, Hum
local PreviewCleanups = {}

local SkinStatusLabel = SkinSelectMenu:FindFirstChild("SkinStatusLabel")
if not SkinStatusLabel then
	SkinStatusLabel = Instance.new("TextLabel")
	SkinStatusLabel.Name = "SkinStatusLabel"
	SkinStatusLabel.Size = UDim2.fromScale(0.8, 0.05)
	SkinStatusLabel.Position = UDim2.fromScale(0.1, 0.94)
	SkinStatusLabel.BackgroundTransparency = 1
	SkinStatusLabel.TextColor3 = Color3.new(1, 1, 1)
	SkinStatusLabel.TextStrokeTransparency = 0.3
	SkinStatusLabel.TextScaled = true
	SkinStatusLabel.Font = Enum.Font.GothamBold
	SkinStatusLabel.ZIndex = SkinSelectMenu.ZIndex + 5
	SkinStatusLabel.Parent = SkinSelectMenu
end
SkinStatusLabel.Text = ""

local function SetButtons(enabled)
	BoySelectButton.Interactable = enabled
	GirlSelectButton.Interactable = enabled
end
SetButtons(false)

-- Remove only runtime objects belonging to this controller.
for _, name in ipairs({"Log", "AnimationCache"}) do
	local old = HostLoadGame:FindFirstChild(name)
	if old and old:GetAttribute("TE_RuntimeLoading") then old:Destroy() end
end
local oldTransition = RaceGui:FindFirstChild("LoadingTransition")
if oldTransition and oldTransition:GetAttribute("TE_RuntimeLoading") then oldTransition:Destroy() end

local function CleanupAnimation()
	if AnimationCache then AnimationCache:Destroy(); AnimationCache = nil end
	if Log then Log:Destroy(); Log = nil; Hum = nil end
end

local function MakeRunner()
	Log = Instance.new("ImageLabel")
	Log.Name = "Log"
	Log:SetAttribute("TE_RuntimeLoading", true)
	Log.BackgroundTransparency = 1
	Log.BorderSizePixel = 0
	Log.AnchorPoint = Vector2.new(0, 0)
	Log.Position = UDim2.fromScale(Settings.StartX, Settings.PositionY)
	Log.Size = Settings.LogSize
	Log.ScaleType = Enum.ScaleType.Fit
	Log.Image = RunAnimation.LogRun1
	Log.ZIndex = HostLoadGame.ZIndex + 1
	Log.ClipsDescendants = false
	Log.Visible = false
	Log.Parent = HostLoadGame
	Hum = Instance.new("ImageLabel")
	Hum.Name = "Hum"
	Hum.BackgroundTransparency = 1
	Hum.BorderSizePixel = 0
	Hum.AnchorPoint = Vector2.new(0.5, 1)
	Hum.Position = Settings.HumPosition
	Hum.Size = Settings.HumSize
	Hum.Image = RunAnimation.HumRun1
	Hum.ScaleType = Enum.ScaleType.Fit
	Hum.ZIndex = Log.ZIndex + 1
	Hum.Parent = Log
end

-- Use the visible, 99%-transparent cache that worked in Studio.
local function PreloadFrames()
	local started = os.clock()
	local images = {}
	local cache = Instance.new("Frame")
	cache.Name = "AnimationCache"
	cache:SetAttribute("TE_RuntimeLoading", true)
	cache.Size = UDim2.fromOffset(128, 128)
	cache.Position = UDim2.fromOffset(0, 0)
	cache.BackgroundTransparency = 1
	cache.BorderSizePixel = 0
	cache.ZIndex = HostLoadGame.ZIndex + 1
	cache.Visible = true
	cache.Parent = HostLoadGame
	AnimationCache = cache
	for _, prefix in ipairs({"HumRun", "LogRun"}) do
		for i = 1, 8 do
			local name = prefix .. i
			local index = #images
			local image = Instance.new("ImageLabel")
			image.Name = name
			image.Size = UDim2.fromOffset(32, 32)
			image.Position = UDim2.fromOffset((index % 4) * 32, math.floor(index / 4) * 32)
			image.BackgroundTransparency = 1
			image.BorderSizePixel = 0
			image.ImageTransparency = 0.99
			image.Visible = true
			image.ScaleType = Enum.ScaleType.Fit
			image.ZIndex = cache.ZIndex
			image.Image = RunAnimation[name]
			image.Parent = cache
			table.insert(images, image)
		end
	end
	task.spawn(function()
		local ok, err = pcall(function()
			ContentProvider:PreloadAsync(images, function(assetId, status)
				if status ~= Enum.AssetFetchStatus.Success then warn("[LoadUI] Preload:", assetId, status) end
			end)
		end)
		if not ok then warn("[LoadUI] Preload error:", err) end
	end)
	local previous = -1
	repeat
		local ready = 0
		for _, image in ipairs(images) do if image.IsLoaded then ready = ready + 1 end end
		if ready ~= previous then
			print("[LoadUI] Animation frames:", ready .. "/" .. #images)
			previous = ready
		end
		local elapsed = os.clock() - started
		LoadTextLabel.Text = "Loading" .. string.rep(".", math.floor(elapsed / Settings.DotsInterval) % 3 + 1)
		if ready == #images then
			-- Also ensure the two display labels' first images are ready where possible.
			Log.Visible = true
			Hum.Visible = true
			HostLoadGame:SetAttribute("AnimationAssetsReady", true)
			print(string.format("[LoadUI] Animation ready: %d/%d in %.2f seconds", ready, #images, elapsed))
			return true
		end
		if elapsed >= Settings.PreloadTimeout then break end
		task.wait(0.05)
	until false
	for _, image in ipairs(images) do
		if not image.IsLoaded then warn("[LoadUI] Frame not loaded:", image.Name, image.Image) end
	end
	warn("[LoadUI] Continuing without visible animation")
	return false
end

local function ServerReadyForNextScreen()
	local state = LocalPlayer:GetAttribute("SkinState")
	return LocalPlayer:GetAttribute("DataReady") == true and (state == "Choosing" or state == "Ready")
end

local function PlayLoadingAnimation(animate, loadingState)
	local start = os.clock()
	local displayed, humTime = 0, 0
	local humFrame, logFrame = 1, 1
	while true do
		local dt = RunService.RenderStepped:Wait()
		local elapsed = os.clock() - start
		local gameReady = game:IsLoaded()
		local serverReady = ServerReadyForNextScreen()
		local target = 0
		if loadingState.Skipped then
			target = 100
		elseif loadingState.Total > 0 then
			target = 100 * loadingState.Loaded / loadingState.Total
		elseif loadingState.Done and loadingState.Listed and not loadingState.Error then
			target = 100 -- empty manifest
		end
		local last = displayed
		displayed = displayed + (target - displayed) * (1 - math.exp(-Settings.SmoothSpeed * dt))
		if math.abs(target - displayed) < 0.05 then displayed = target end
		local alpha = math.clamp(displayed / 100, 0, 1)
		-- Label is the confirmed percentage, runner smoothly follows it.
		HostLoadGame:SetAttribute("LoadProgress", target)
		HostLoadGame:SetAttribute("LoadedAssets", loadingState.Loaded)
		HostLoadGame:SetAttribute("TotalAssets", loadingState.Total)
		HostLoadGame:SetAttribute("FailedAssets", loadingState.Failed)
		LoadPercentLabel.Text = tostring(math.floor(target + 1e-8)) .. "%"
		if loadingState.Done and (loadingState.Error or loadingState.Failed > 0 or #loadingState.SourceWarnings > 0) then
			LoadTextLabel.Text = "Some assets unavailable"
		else
			LoadTextLabel.Text = "Loading" .. string.rep(".", math.floor(elapsed / Settings.DotsInterval) % 3 + 1)
		end
		if animate then
			Log.AnchorPoint = Vector2.new(alpha, 0)
			Log.Position = UDim2.fromScale(Settings.StartX + (Settings.EndX - Settings.StartX) * alpha, Settings.PositionY)
			local movementSpeed = math.max(0, (displayed - last) / math.max(dt, 0.001))
			if displayed < 100 and movementSpeed > 0.01 then
				local fps = math.clamp(Settings.MinHumFPS + movementSpeed * 0.8, Settings.MinHumFPS, Settings.MaxHumFPS)
				humTime = humTime + dt * fps
				local frame = math.floor(humTime) % Settings.HumFrames + 1
				if frame ~= humFrame then
					humFrame = frame
					Hum.Image = RunAnimation["HumRun" .. frame]
				end
			end
			local frame = math.floor(alpha * Settings.LogRotations * Settings.LogFrames) % Settings.LogFrames + 1
			if frame ~= logFrame then
				logFrame = frame
				Log.Image = RunAnimation["LogRun" .. frame]
			end
		end
		if loadingState.Done and math.abs(target - displayed) < 0.05 and gameReady and serverReady then
			if loadingState.Error or loadingState.Failed > 0 or #loadingState.SourceWarnings > 0 then
				task.wait(0.8)
			end
			break
		end
		if LocalPlayer:GetAttribute("SkinState") == "Error" then
			LoadTextLabel.Text = "Character loading failed"
			warn("[LoadUI] Server reported SkinState Error")
			return false
		end
	end
	return true
end

local function CreateSkinPreview(viewport, modelName)
	viewport.Active = true
	for _, name in ipairs({"PreviewWorld", "PreviewCamera"}) do
		local old = viewport:FindFirstChild(name)
		if old and old:GetAttribute("TE_RuntimeLoading") then old:Destroy() end
	end
	local template = SkinFolder:FindFirstChild(modelName)
	assert(template and template:IsA("Model"), "Preview missing: " .. modelName)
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
	camera.FieldOfView = Settings.SkinCameraFOV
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
	local function UpdateCamera()
		local pixels = viewport.AbsoluteSize
		local aspect = math.max(pixels.X, 1) / math.max(pixels.Y, 1)
		local vertical = math.rad(camera.FieldOfView / 2)
		local horizontal = math.atan(math.tan(vertical) * aspect)
		local distance = radius / math.sin(math.min(vertical, horizontal)) * Settings.SkinCameraDistance
		camera.CFrame = CFrame.lookAt(center + Vector3.new(math.sin(rotation) * distance, 0, math.cos(rotation) * distance), center)
	end
	table.insert(connections, viewport.InputBegan:Connect(function(input)
		if dragInput or not SkinSelectMenu.Visible then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragInput, lastX = input, input.Position.X
		end
	end))
	table.insert(connections, UserInputService.InputChanged:Connect(function(input)
		if not dragInput or not SkinSelectMenu.Visible then return end
		local mouse = dragInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement
		local touch = dragInput.UserInputType == Enum.UserInputType.Touch and input == dragInput
		if not mouse and not touch then return end
		local x = input.Position.X
		rotation = (rotation - math.rad((x - lastX) * Settings.SkinRotationSpeed)) % (2 * math.pi)
		lastX = x
		UpdateCamera()
	end))
	table.insert(connections, UserInputService.InputEnded:Connect(function(input)
		if dragInput and (input == dragInput or (dragInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseButton1)) then
			dragInput = nil
		end
	end))
	table.insert(connections, viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(UpdateCamera))
	table.insert(PreviewCleanups, function()
		for _, connection in ipairs(connections) do connection:Disconnect() end
		if viewport.CurrentCamera == camera then viewport.CurrentCamera = nil end
		world:Destroy()
		camera:Destroy()
	end)
	UpdateCamera()
end

local function ClearSkinPreviews()
	for _, cleanup in ipairs(PreviewCleanups) do cleanup() end
	table.clear(PreviewCleanups)
end

local function ScreenTransition(onBlack)
	local overlay = Instance.new("Frame")
	overlay.Name = "LoadingTransition"
	overlay:SetAttribute("TE_RuntimeLoading", true)
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.Position = UDim2.fromScale(0, 0)
	overlay.BackgroundColor3 = Color3.new(0, 0, 0)
	overlay.BackgroundTransparency = 1
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 1000
	overlay.Active = true
	overlay.Parent = RaceGui
	local function Fade(transparency, duration)
		local tween = TweenService:Create(overlay, TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {BackgroundTransparency = transparency})
		tween:Play()
		tween.Completed:Wait()
	end
	Fade(0, Settings.FadeInDuration)
	local ok, err = pcall(onBlack)
	task.wait(Settings.BlackScreenDuration)
	Fade(1, Settings.FadeOutDuration)
	overlay:Destroy()
	if not ok then warn("[LoadUI] Transition error:", err) end
	return ok
end

local function WaitForSkinCharacter()
	local deadline = os.clock() + Settings.CharacterTimeout
	repeat
		local character = LocalPlayer.Character
		local choice = LocalPlayer:GetAttribute("SkinChoice")
		if character and character:IsDescendantOf(workspace)
			and character:GetAttribute("TrainingEvolutionCharacter") == true
			and (choice == "Boy" or choice == "Girl")
			and character:GetAttribute("SkinChoice") == choice
			and LocalPlayer:GetAttribute("SkinState") == "Ready" then
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 and character:FindFirstChild("HumanoidRootPart") then return humanoid end
		end
		task.wait(0.1)
	until os.clock() >= deadline
	return nil
end

local function FinishToGame()
	if Finishing or LocalPlayer:GetAttribute(PhaseAttribute) == "Finished" then return end
	Finishing = true
	SelectionBusy = true
	SetButtons(false)
	LocalPlayer:SetAttribute(PhaseAttribute, "Entering")
	SkinStatusLabel.Text = "Loading character..."
	local humanoid = WaitForSkinCharacter()
	if not humanoid then
		Finishing, SelectionBusy = false, false
		LocalPlayer:SetAttribute(PhaseAttribute, "Choosing")
		SkinStatusLabel.Text = "Character not ready. Please try again."
		SetButtons(true)
		warn("[LoadUI] Character replication timed out")
		-- For returning players there is no selection screen to retry from.
		if not SkinSelectMenu.Visible then LoadTextLabel.Text = "Character not ready. Rejoin." end
		return
	end
	ScreenTransition(function()
		-- Mark session completed before hiding the menus, including on respawn.
		LocalPlayer:SetAttribute(PhaseAttribute, "Finished")
		HostLoadGame.Visible = false
		SkinSelectMenu.Visible = false
		CleanupAnimation()
		ClearSkinPreviews()
		local camera = workspace.CurrentCamera
		if camera then
			camera.CameraSubject = humanoid
			camera.CameraType = Enum.CameraType.Custom
		end
	end)
	HostLoadGame:SetAttribute("LoadAnimationFinished", true)
	SkinStatusLabel.Text = ""
	SelectionBusy = false
	print("[LoadUI] Entered game. Skin:", LocalPlayer:GetAttribute("SkinChoice"))
end

local function SelectionFailed(reason)
	if Finishing then return end
	SelectionBusy = false
	LocalPlayer:SetAttribute(PhaseAttribute, "Choosing")
	SetButtons(true)
	SkinStatusLabel.Text = "Failed: " .. tostring(reason or "EMPTY_SERVER_RESPONSE")
	warn("[LoadUI] Skin selection failed:", reason or "EMPTY_SERVER_RESPONSE")
end

local function ChooseSkin(choice)
	if SelectionBusy or Finishing or not SelectionMenuOpened or not SkinSelectMenu.Visible then return end
	if LocalPlayer:GetAttribute("SkinState") == "Ready" then
		task.spawn(FinishToGame)
		return
	end
	SelectionBusy = true
	SetButtons(false)
	SkinStatusLabel.Text = "Loading character..."
	LocalPlayer:SetAttribute(PhaseAttribute, "Entering")
	RequestSerial = RequestSerial + 1
	local serial = RequestSerial
	print("[LoadUI] Sending choice:", choice)
	SelectSkin:FireServer(choice) -- RemoteEvent has no synchronous return value.
	task.delay(Settings.SelectionTimeout, function()
		if RequestSerial ~= serial or not SelectionBusy or Finishing then return end
		if LocalPlayer:GetAttribute("SkinState") == "Ready" then
			task.spawn(FinishToGame)
		else
			SelectionFailed("SERVER_RESPONSE_TIMEOUT")
		end
	end)
end

-- Connect before displaying the menu, and exactly once.
SelectSkin.OnClientEvent:Connect(function(success, result)
	print("[LoadUI] Server response:", success, result)
	if not SelectionMenuOpened or not SkinSelectMenu.Visible or Finishing or not SelectionBusy then return end
	if success == true and (result == "Boy" or result == "Girl") then
		task.spawn(FinishToGame)
	else
		SelectionFailed(result or "INVALID_SERVER_RESPONSE")
	end
end)
BoySelectButton.Activated:Connect(function() ChooseSkin("Boy") end)
GirlSelectButton.Activated:Connect(function() ChooseSkin("Girl") end)
-- A replicated Ready state also covers a delayed response or an interrupted UI script.
LocalPlayer:GetAttributeChangedSignal("SkinState"):Connect(function()
	if SelectionMenuOpened and SkinSelectMenu.Visible and not Finishing and LocalPlayer:GetAttribute("SkinState") == "Ready" then
		task.spawn(FinishToGame)
	end
end)

local function OpenSkinSelection()
	LocalPlayer:SetAttribute(PhaseAttribute, "Choosing")
	HostLoadGame.Visible = false
	CleanupAnimation()
	SkinSelectMenu.Visible = true
	SkinStatusLabel.Text = ""
	ClearSkinPreviews()
	local ok, err = pcall(function()
		CreateSkinPreview(BoyViewport, "StoneAgeBoy")
		CreateSkinPreview(GirlViewport, "StoneAgeGirl")
	end)
	if not ok then warn("[LoadUI] Preview error:", err); SkinStatusLabel.Text = "Preview unavailable" end
end

-- The only entry point to HostLoadGame. Selecting a skin never calls this again.
if ResumeSelection then
	while not ServerReadyForNextScreen() do task.wait(0.1) end
else
	local animate = false
	local preloadedIds = {}
	if not LoadingModule.IsTestMode() then
		MakeRunner()
		animate = PreloadFrames()
		if animate then
			for _, id in pairs(RunAnimation) do preloadedIds[id] = true end
		end
	end
	-- Wait for initial replication so the asset list includes existing GUI and model instances.
	while not game:IsLoaded() do
		if LocalPlayer:GetAttribute("SkinState") == "Error" then
			LoadTextLabel.Text = "Character loading failed"
			return
		end
		task.wait(0.05)
	end
	local loadingState = LoadingModule.Start(RaceGui, RunAnimation, preloadedIds)
	if not PlayLoadingAnimation(animate, loadingState) then return end
end

if LocalPlayer:GetAttribute("SkinState") == "Ready" then
	FinishToGame()
else
	if ResumeSelection then OpenSkinSelection() else ScreenTransition(OpenSkinSelection) end
	SelectionMenuOpened = true
	SetButtons(true)
	if LocalPlayer:GetAttribute("SkinState") == "Ready" then task.spawn(FinishToGame) end
end

print("[LoadUI] 1.4 loaded")
