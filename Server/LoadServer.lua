-- Training Evolution | LoadServer v4 (manual GUI template, no automatic duplicate)
-- ServerScriptService > LoadServer (Script)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterGui = game:GetService("StarterGui")
local StarterPlayer = game:GetService("StarterPlayer")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

-- Keep editing RaceGui in StarterGui in Studio. Move the runtime template out
-- BEFORE waiting for any remotes or data, so character spawning cannot copy it
-- a second time. This move is runtime-only and is reverted when Play stops.
local RaceGuiTemplate = StarterGui:FindFirstChild("RaceGui")
	or ServerStorage:FindFirstChild("RaceGui")
assert(RaceGuiTemplate and RaceGuiTemplate:IsA("ScreenGui"), "StarterGui.RaceGui must be a ScreenGui")
RaceGuiTemplate.ResetOnSpawn = false
Players.CharacterAutoLoads = false
RaceGuiTemplate.Parent = ServerStorage

local Settings = {
	SkinTestMode = false, -- matches the latest screenshot; true enables Studio-only skin testing
	RequestCooldown = 0.75,
	DefaultSpawn = CFrame.new(0, 10, 0),
}
local IsSkinTestMode = Settings.SkinTestMode and RunService:IsStudio()
local SkinNames = {Boy = "StoneAgeBoy", Girl = "StoneAgeGirl"}
local Sessions = {}

local SelectSkin = ReplicatedStorage:WaitForChild("LoadingEvent"):WaitForChild("SelectSkin")
assert(SelectSkin:IsA("RemoteEvent"), "LoadingEvent.SelectSkin must be a RemoteEvent")
local SkinFolder = ReplicatedStorage:WaitForChild("SkinPreviewModels"):WaitForChild("StoneAge1")
local SaveSkinChoiceFunction
if not IsSkinTestMode then
	SaveSkinChoiceFunction = ServerScriptService:WaitForChild("SaveSkinChoiceFunction", 15)
	assert(SaveSkinChoiceFunction and SaveSkinChoiceFunction:IsA("BindableFunction"),
		"Create ServerScriptService.SaveSkinChoiceFunction (BindableFunction) and install its DataSaveServer handler")
end

local function IsValidChoice(choice)
	return choice == "Boy" or choice == "Girl"
end

local function GetSkinTemplate(choice)
	local name = SkinNames[choice]
	local model = name and SkinFolder:FindFirstChild(name)
	assert(model and model:IsA("Model"), "Skin model missing: " .. tostring(name))
	assert(model.Archivable, "Skin model must be Archivable: " .. name)
	assert(model:FindFirstChildOfClass("Humanoid"), "Humanoid missing: " .. name)
	local root = model:FindFirstChild("HumanoidRootPart")
	assert(root and root:IsA("BasePart"), "HumanoidRootPart missing: " .. name)
	local head = model:FindFirstChild("Head")
	assert(head and head:IsA("BasePart"), "Head missing: " .. name)
	return model
end

-- Fail before disabling normal spawning if the character templates are invalid.
GetSkinTemplate("Boy")
GetSkinTemplate("Girl")

local function InitializePlayerGui(player)
	local playerGui = player:WaitForChild("PlayerGui", 20)
	if not playerGui or player.Parent ~= Players then return false end
	-- RaceGui is now cloned only here. It is not in StarterGui at runtime.
	local raceGui = playerGui:FindFirstChild("RaceGui")
	if not raceGui then
		raceGui = RaceGuiTemplate:Clone()
		raceGui.ResetOnSpawn = false
		raceGui.Parent = playerGui
	else
		assert(raceGui:IsA("ScreenGui"), "PlayerGui.RaceGui must be a ScreenGui")
		raceGui.ResetOnSpawn = false
	end
	-- Keep initialization of other StarterGui objects unchanged.
	for _, object in ipairs(StarterGui:GetChildren()) do
		if object.Name ~= "RaceGui" and object.Archivable and not playerGui:FindFirstChild(object.Name) then
			object:Clone().Parent = playerGui
		end
	end
	print("[LoadServer] RaceGui initialized once:", player.Name)
	return playerGui:FindFirstChild("RaceGui") ~= nil
end

local function GetSpawnPosition(player, character)
	local spawn = player.RespawnLocation
	if not spawn or not spawn:IsDescendantOf(workspace) or not spawn.Enabled then
		local candidates = {}
		for _, item in ipairs(workspace:GetDescendants()) do
			if item:IsA("SpawnLocation") and item.Enabled
				and (item.Neutral or (not player.Neutral and item.TeamColor == player.TeamColor)) then
				table.insert(candidates, item)
			end
		end
		spawn = #candidates > 0 and candidates[math.random(1, #candidates)] or nil
	end
	if not spawn then return Settings.DefaultSpawn end
	local boxCF, boxSize = character:GetBoundingBox()
	local pivotOffset = boxCF:ToObjectSpace(character:GetPivot())
	return spawn.CFrame * CFrame.new(0, spawn.Size.Y / 2 + boxSize.Y / 2 + 0.1, 0) * pivotOffset
end

local function SpawnCharacter(player, session)
	if Sessions[player] ~= session or player.Parent ~= Players or not IsValidChoice(session.Choice) then
		return false, "SESSION_NOT_READY"
	end
	local oldCharacter = player.Character
	local character
	local ok, err = pcall(function()
		local template = GetSkinTemplate(session.Choice)
		character = template:Clone()
		character.Name = player.Name
		character:SetAttribute("TrainingEvolutionCharacter", true)
		character:SetAttribute("SkinChoice", session.Choice)
		character:SetAttribute("SkinModel", template.Name)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local root = character:FindFirstChild("HumanoidRootPart")
		character.PrimaryPart = root
		for _, item in ipairs(character:GetDescendants()) do
			if item:IsA("BasePart") then item.Anchored = false end
		end
		root.CanCollide = false
		humanoid.DisplayName = player.DisplayName
		if not humanoid:FindFirstChildOfClass("Animator") then
			local animator = Instance.new("Animator")
			animator.Parent = humanoid
		end
		humanoid.Health = humanoid.MaxHealth
		for _, item in ipairs(StarterPlayer.StarterCharacterScripts:GetChildren()) do
			if item.Archivable and not character:FindFirstChild(item.Name) then
				item:Clone().Parent = character
			end
		end
		if not character:FindFirstChild("Animate") then
			warn("[LoadServer] Animate missing in " .. template.Name .. " / StarterCharacterScripts")
		end
		character:PivotTo(GetSpawnPosition(player, character))
		session.SpawnSerial = session.SpawnSerial + 1
		local serial = session.SpawnSerial
		humanoid.Died:Connect(function()
			task.delay(Players.RespawnTime, function()
				if player.Parent ~= Players or Sessions[player] ~= session
					or session.SpawnSerial ~= serial then return end
				if player.Character and player.Character ~= character then return end
				local spawned, reason = SpawnCharacter(player, session)
				if not spawned and player.Parent == Players then
					warn("[LoadServer] Respawn failed:", player.Name, reason)
					player:SetAttribute("SkinState", "Error")
					player:Kick("Character respawn failed. Please reconnect.")
				end
			end)
		end)
		character.Parent = workspace
		player.Character = character
		if oldCharacter and oldCharacter ~= character then oldCharacter:Destroy() end
		player:SetAttribute("SkinModel", template.Name)
		print("[LoadServer] Character spawned:", player.Name, template.Name)
	end)
	if not ok then
		warn("[LoadServer] Spawn error:", player.Name, err)
		if character then
			if player.Character == character then player.Character = nil end
			character:Destroy()
		end
		return false, "CHARACTER_SPAWN_FAILED"
	end
	return true
end

local function ApplySkinChoice(player, session, choice)
	session.Choice = choice
	player:SetAttribute("SkinChoice", choice)
	player:SetAttribute("SkinSelected", false)
	local ok, reason = SpawnCharacter(player, session)
	if not ok then
		session.Choice = nil
		player:SetAttribute("SkinChoice", nil)
		player:SetAttribute("SkinModel", nil)
		return false, reason
	end
	player:SetAttribute("SkinSelected", true)
	player:SetAttribute("SkinState", "Ready")
	return true, choice
end

local function OnPlayerAdded(player)
	if Sessions[player] then return end
	local session = {Choice = nil, Busy = false, LastRequest = -math.huge, SpawnSerial = 0}
	Sessions[player] = session
	player:SetAttribute("SkinState", "Reading")
	player:SetAttribute("SkinSelected", false)
	player:SetAttribute("SkinChoice", nil)
	player:SetAttribute("SkinModel", nil)
	if not InitializePlayerGui(player) then
		if player.Parent == Players then player:Kick("Unable to initialize the game interface.") end
		return
	end
	-- A default character can exist if another startup script spawned it early.
	if player.Character then
		local old = player.Character
		player.Character = nil
		old:Destroy()
	end
	while player.Parent == Players and player:GetAttribute("DataReady") ~= true do
		task.wait(0.1)
	end
	if player.Parent ~= Players or Sessions[player] ~= session then return end
	if IsSkinTestMode then
		player:SetAttribute("SkinState", "Choosing")
		print("[LoadServer] Test skin selection:", player.Name)
		return
	end
	local data = player:FindFirstChild("PlayerData")
	local skin = data and data:FindFirstChild("SkinChoice")
	if not skin or not skin:IsA("StringValue") then
		warn("[LoadServer] PlayerData.SkinChoice missing:", player.Name)
		player:SetAttribute("SkinState", "Error")
		player:Kick("Character data missing. Please reconnect.")
		return
	end
	if skin.Value == "" then
		player:SetAttribute("SkinState", "Choosing")
	elseif IsValidChoice(skin.Value) then
		local ok, reason = ApplySkinChoice(player, session, skin.Value)
		if not ok then
			warn("[LoadServer] Saved skin spawn failed:", reason)
			player:SetAttribute("SkinState", "Error")
			player:Kick("Character loading failed. Please reconnect.")
		end
	else
		warn("[LoadServer] Invalid saved skin:", skin.Value)
		player:SetAttribute("SkinState", "Error")
		player:Kick("Invalid character data. Please reconnect.")
	end
end

local function HandleSkinSelection(player, choice)
	if not IsValidChoice(choice) then return false, "INVALID_SKIN" end
	local session = Sessions[player]
	if not session then return false, "SESSION_NOT_FOUND" end
	if player:GetAttribute("DataReady") ~= true then return false, "DATA_NOT_READY" end
	if session.Busy then return false, "SELECTION_IN_PROGRESS" end
	if session.Choice then
		if player:GetAttribute("SkinState") == "Ready" then return true, session.Choice end
		return false, "CHARACTER_NOT_READY"
	end
	if player:GetAttribute("SkinState") ~= "Choosing" then return false, "SELECTION_UNAVAILABLE" end
	if os.clock() - session.LastRequest < Settings.RequestCooldown then return false, "PLEASE_WAIT" end
	session.LastRequest = os.clock()
	session.Busy = true
	local ok, success, result = pcall(function()
		local selected = choice
		if IsSkinTestMode then
			-- Never assign PlayerData.SkinChoice in the temporary session.
			print("[LoadServer] Temporary skin:", player.Name, selected)
		else
			local saved, savedChoice = SaveSkinChoiceFunction:Invoke(player, choice)
			if saved ~= true then return false, savedChoice or "SAVE_FAILED" end
			if not IsValidChoice(savedChoice) then return false, "INVALID_SAVE_RESPONSE" end
			selected = savedChoice
		end
		if player.Parent ~= Players or Sessions[player] ~= session then return false, "PLAYER_DISCONNECTED" end
		return ApplySkinChoice(player, session, selected)
	end)
	session.Busy = false
	if not ok then
		warn("[LoadServer] Selection error:", success)
		return false, "INTERNAL_ERROR"
	end
	return success == true, result or "EMPTY_SERVER_RESULT"
end

SelectSkin.OnServerEvent:Connect(function(player, choice)
	print("[LoadServer] Selection received:", player.Name, choice, "Test mode:", IsSkinTestMode)
	local ok, success, result = pcall(HandleSkinSelection, player, choice)
	if not ok then
		warn("[LoadServer] Remote handler error:", success)
		success, result = false, "INTERNAL_ERROR"
	end
	result = result or "EMPTY_SERVER_RESULT"
	print("[LoadServer] Selection response:", success, result)
	if player.Parent == Players then SelectSkin:FireClient(player, success == true, result) end
end)

Players.PlayerAdded:Connect(OnPlayerAdded)
Players.PlayerRemoving:Connect(function(player) Sessions[player] = nil end)
for _, player in ipairs(Players:GetPlayers()) do task.spawn(OnPlayerAdded, player) end
print("[LoadServer] Loaded. SkinTestMode:", IsSkinTestMode)
