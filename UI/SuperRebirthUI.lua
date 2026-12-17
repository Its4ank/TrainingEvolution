-- StarterGui > RaceGui > SuperRebirthUI (LocalScript)
-- SuperRebirth UI: larger preview, click-only warnings in SrHost.WarningSR.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local p = Players.LocalPlayer
local gui = script.Parent
local modules = RS:WaitForChild("Modules")
local SR = require(modules:WaitForChild("SuperRebirthModule"))
local Skins = require(modules:WaitForChild("SkinsModule"))
local Format = require(modules:WaitForChild("FormatModule"))
local Menu = require(modules:WaitForChild("MenuManager"))
require(modules:WaitForChild("ClientDataModule")).WaitUntilReady(p)

-- UI structure
local guiFolder = gui:WaitForChild("GuiFolder")
local folder = guiFolder:WaitForChild("SrRebirthFolder")
local host = folder:WaitForChild("SrHost")
local menu = host:WaitForChild("SrMenu")
local skinContainer = menu:WaitForChild("SrSkinViewport") -- Frame
local preview = skinContainer:WaitForChild("SkinModelViewport", 10)
assert(preview and preview:IsA("ViewportFrame"),
	"[SuperRebirthUI] SrSkinViewport.SkinModelViewport must be a ViewportFrame")

local openButton = guiFolder:WaitForChild("UIBalance"):WaitForChild("SrOpen")
assert(openButton:IsA("GuiButton"), "[SuperRebirthUI] SrOpen must be a GuiButton")

-- Select the Folder, not an old RemoteEvent with the same name.
local events
local deadline = os.clock() + 15
repeat
	for _, child in ipairs(RS:GetChildren()) do
		if child.Name == "SuperRebirthEvent" and child:IsA("Folder") then
			events = child
			break
		end
	end
	if not events then task.wait(0.1) end
until events or os.clock() >= deadline
assert(events, "[SuperRebirthUI] SuperRebirthEvent Folder missing")
local request = events:WaitForChild("RequestSuperRebirth", 15)
local result = events:WaitForChild("SuperRebirthResult", 15)
assert(request and request:IsA("RemoteEvent"), "[SuperRebirthUI] RequestSuperRebirth RemoteEvent missing")
assert(result and result:IsA("RemoteEvent"), "[SuperRebirthUI] SuperRebirthResult RemoteEvent missing")

-- Requirement windows are nested inside SrSkinViewport (Frame).
-- Other labels/buttons may be direct children or nested in the menu.
local function findUI(objectName)
	local object = menu:FindFirstChild(objectName)
		or skinContainer:FindFirstChild(objectName, true)
		or menu:FindFirstChild(objectName, true)
	assert(object, "[SuperRebirthUI] Missing UI object: " .. objectName)
	return object
end

local btn = findUI("SuperRebirthButton")
local closeButton = findUI("SrMenuClose")
local bars = {}
for _, k in ipairs(SR.Order) do
	local w = findUI("Requir" .. k .. "Window")
	w.ClipsDescendants = true
	bars[k] = {
		Strip = w:WaitForChild("Req" .. k .. "Strip"),
		Label = w:WaitForChild("Req" .. k .. "Label"),
	}
end

local counts = {}
for k in pairs(SR.ResourcePaths) do
	counts[k] = findUI("Req" .. k .. "Percent")
end

local name = findUI("SrSkinNameLabel")
local rarity = findUI("SrSkinRareIcon")
local energy = findUI("SrSkinBoostEnergy")
local rebirth = findUI("SrSkinBoostRebirth")
local power = findUI("SrSkinBoostAccPower")
local total = findUI("SrRequirAllLabel")

local previewId, cleanup = nil, nil
local ready, pending = false, false
local requestSerial = 0
local failedPreviewId = nil

Menu.init(gui)
Menu.register("SuperRebirth", menu)
host.Visible = false

-- Use the authored warning UI. Never overlay the rebirth button.
local oldStatus = menu:FindFirstChild("SrStatusLabel", true)
if oldStatus and oldStatus:IsA("GuiObject") then
	oldStatus.Visible = false
end
local warning = host:WaitForChild("WarningSR")
assert(warning:IsA("GuiObject"), "[SuperRebirthUI] WarningSR must be a GuiObject")
local warningText = (warning:IsA("TextLabel") or warning:IsA("TextButton")) and warning
	or warning:FindFirstChildWhichIsA("TextLabel", true)
assert(warningText, "[SuperRebirthUI] WarningSR must be a text label or contain one")
local baseTextTransparency = warningText.TextTransparency
local baseStrokeTransparency = warningText.TextStrokeTransparency
local warningVersion = 0
local warningTween

local warningMessages = {
	REQUIREMENTS = "Requirements not completed!",
	NOT_CONFIGURED = "Requirements not configured yet!",
	NOT_READY = "Player data is not ready yet!",
	LEAVE_TREADMILL = "Leave the treadmill first!",
	LEAVE_RACE = "Leave the race first!",
	NO_CHARACTER = "Your character is not ready!",
	SKIN_MISSING = "Reward skin is unavailable!",
	NEXT_SPAWN_MISSING = "Next location is unavailable!",
	STAND_ON_GROUND = "Stand on the ground first!",
	SERVER_ERROR = "Super Rebirth failed. Try again!",
	PLEASE_WAIT = "Please wait!",
	SAVE_FAILED = "Save failed. Progress was not reset!",
	SAVE_HOOK_MISSING = "Super Rebirth save system is missing!",
	RESET_DATA_MISSING = "Reset data is missing! See server Output.",
	SKIN_SERVICE_MISSING = "Skin service is not configured!",
	TEST_SAVE_SLOT_REQUIRED = "Configure a separate Studio save slot!",
}

local function hideWarning()
	warningVersion += 1
	if warningTween then
		warningTween:Cancel()
		warningTween = nil
	end
	warning.Visible = false
	warningText.Text = ""
	warningText.TextTransparency = baseTextTransparency
	warningText.TextStrokeTransparency = baseStrokeTransparency
end

local function showWarning(message)
	hideWarning()
	local version = warningVersion
	warningText.Text = message
	warning.Visible = true
	task.delay(3, function()
		if version ~= warningVersion or not warning.Parent then return end
		warningTween = TweenService:Create(warningText, TweenInfo.new(0.35), {
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		})
		local tween = warningTween
		tween:Play()
		tween.Completed:Wait()
		if version == warningVersion then hideWarning() end
	end)
end

hideWarning()

local function percent(v)
	if type(v) ~= "number" then return "--" end
	return tostring(math.floor((v - 1) * 100 + 0.5)) .. "%"
end

local function fmt(n)
	local s = Format.FormatNumber(n)
	local x, suffix = s:match("^([%d%.]+)(%a+)$")
	return x and string.format("%.2f", tonumber(x)) .. suffix or s
end

local function clearPreview()
	if cleanup then
		cleanup()
		cleanup = nil
	end
	previewId = nil
end

local function refresh()
	local data = SR.GetProgress(p)
	local testMode = SR.IsTestMode()
	local location = SR.GetTargetLocation(p)
	ready = location ~= nil and (data.Ready or (testMode and p:GetAttribute("DataReady") == true))
		and not p:GetAttribute("SuperRebirthBusy")

	for k, bar in pairs(bars) do
		local v = math.clamp(data.Progress[k] or 0, 0, 1)
		if bar.Last ~= v then
			if bar.Tween then bar.Tween:Cancel() end
			bar.Tween = TweenService:Create(bar.Strip, TweenInfo.new(0.18), {
				Position = UDim2.new(v - 1, 0, 0, 0),
			})
			bar.Tween:Play()
			bar.Last = v
		end
		bar.Label.Text = math.floor(v * 100 + 1e-8) .. "%"
	end

	for k, label in pairs(counts) do
		local r = data.Resources[k]
		label.Text = r and (fmt(r.Current) .. "/" .. (r.Required > 0 and fmt(r.Required) or "TBD")) or "--"
	end

	total.Text = math.min(data.Ready and 100 or 99,
		math.floor(math.clamp(data.Overall, 0, 1) * 100 + 1e-8)) .. "%"
	-- Keep the button interactive even when requirements are incomplete.
	btn.Active = true
	btn.AutoButtonColor = not pending

	local skin = SR.GetRewardSkin(p, location)
	if skin then
		name.Text = skin.Name
		rarity.Image = (SR.RarityIcons and skin.Rarity and SR.RarityIcons[skin.Rarity]) or ""
		energy.Text = percent(skin.Boosts.Energy)
		rebirth.Text = percent(skin.Boosts.Rebirth)
		power.Text = percent(skin.Boosts.Acceleration)

		-- IMPORTANT: pass the actual ViewportFrame, never the outer Frame.
		if previewId ~= skin.Id and failedPreviewId ~= skin.Id then
			clearPreview()
			local ok, newCleanup = pcall(Skins.CreatePreview, preview, skin.Id, {
				CameraDistance = 0.55,
				CameraYOffset = 1.5,
				IsVisible = function()
					return host.Visible and menu.Visible and preview.Visible
				end,
			})
			if ok then
				cleanup = newCleanup
				previewId = skin.Id
			else
				failedPreviewId = skin.Id
				warn("[SuperRebirthUI] Skin preview failed:", newCleanup)
			end
		end
	else
		clearPreview()
		failedPreviewId = nil
		name.Text = "Coming Soon"
		rarity.Image = ""
		energy.Text = "--"
		rebirth.Text = "--"
		power.Text = "--"
	end
end

local function closeMenu()
	Menu.close("SuperRebirth")
	host.Visible = false
	hideWarning()
end

-- Keep the custom background in sync even when another menu opens.
menu:GetPropertyChangedSignal("Visible"):Connect(function()
	host.Visible = menu.Visible
	if not menu.Visible then hideWarning() end
end)

openButton.Activated:Connect(function()
	if p:GetAttribute("SuperRebirthBusy") then return end
	failedPreviewId = nil
	hideWarning()
	host.Visible = true
	Menu.openFull("SuperRebirth")
	refresh()
end)

closeButton.Activated:Connect(closeMenu)

btn.Activated:Connect(function()
	if pending or p:GetAttribute("SuperRebirthBusy") then
		showWarning("Please wait!")
		return
	end
	-- Read current values instead of relying on the last periodic refresh.
	refresh()
	if not ready then
		local data = SR.GetProgress(p)
		if p:GetAttribute("DataReady") ~= true then
			showWarning(warningMessages.NOT_READY)
		elseif SR.IsTestMode() and not SR.GetTargetLocation(p) then
			showWarning("Next location coming soon!")
		elseif not data.Location then
			showWarning("Next location coming soon!")
		elseif not data.Configured then
			showWarning(warningMessages.NOT_CONFIGURED)
		else
			showWarning(warningMessages.REQUIREMENTS)
		end
		return
	end
	hideWarning()
	pending = true
	requestSerial = requestSerial + 1
	local serial = requestSerial
	btn.AutoButtonColor = false
	request:FireServer()
	task.delay(12, function()
		if pending and requestSerial == serial then
			pending = false
			if menu.Visible then
				showWarning("Request timeout. Try again!")
				refresh()
			end
		end
	end)
end)

result.OnClientEvent:Connect(function(ok, code)
	pending = false
	requestSerial = requestSerial + 1
	if ok then
		closeMenu()
	else
		warn("[SuperRebirth]", code)
		if menu.Visible then
			showWarning(warningMessages[code] or tostring(code or "Super Rebirth failed!"):gsub("_", " "))
			refresh()
		end
	end
end)

script.Destroying:Connect(function()
	hideWarning()
	clearPreview()
end)
print("[SuperRebirthUI] Loaded. Preview:", preview:GetFullName(), preview.ClassName)
while gui.Parent do
	if menu.Visible then refresh() end
	task.wait(0.25)
end
