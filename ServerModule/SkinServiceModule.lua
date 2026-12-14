-- ServerScriptService > Modules > SkinServiceModule (ModuleScript)
-- Server-authoritative initial selection, character construction, respawn.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local RunService = game:GetService("RunService")
local SkinsModule = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("SkinsModule"))

local SkinServiceModule = {}
SkinServiceModule.Settings = {
	SkinTestMode = false,
	RequestCooldown = 0.75,
	DefaultSpawn = CFrame.new(0, 10, 0),
}
local Settings = SkinServiceModule.Settings
local Sessions = {}
local started = false
local IsSkinTestMode
local SaveSkinChoiceFunction
local InitializePlayerGui

local function GetSkinTemplate(choice)
	local skin = assert(SkinsModule.GetSkinForChoice(choice, 1), "Invalid base skin choice")
	local model = SkinsModule.GetTemplate(skin.Id)
	local name = model.Name
	assert(model:FindFirstChildOfClass("Humanoid"), "Humanoid missing: " .. name)
	local root = model:FindFirstChild("HumanoidRootPart")
	assert(root and root:IsA("BasePart"), "HumanoidRootPart missing: " .. name)
	local head = model:FindFirstChild("Head")
	assert(head and head:IsA("BasePart"), "Head missing: " .. name)
	return model, skin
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
	if Sessions[player] ~= session or player.Parent ~= Players or not SkinsModule.IsValidChoice(session.Choice) then
		return false, "SESSION_NOT_READY"
	end
	local oldCharacter = player.Character
	local character
	local ok, err = pcall(function()
		local template, skin = GetSkinTemplate(session.Choice)
		character = template:Clone()
		character.Name = player.Name
		character:SetAttribute("TrainingEvolutionCharacter", true)
		character:SetAttribute("SkinChoice", session.Choice)
		character:SetAttribute("SkinModel", skin.Id)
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
			warn("[SkinServiceModule] Animate missing in " .. template.Name .. " / StarterCharacterScripts")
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
					warn("[SkinServiceModule] Respawn failed:", player.Name, reason)
					player:SetAttribute("SkinState", "Error")
					player:Kick("Character respawn failed. Please reconnect.")
				end
			end)
		end)
		character.Parent = workspace
		player.Character = character
		if oldCharacter and oldCharacter ~= character then oldCharacter:Destroy() end
		player:SetAttribute("SkinModel", skin.Id)
		print("[SkinServiceModule] Character spawned:", player.Name, skin.Id)
	end)
	if not ok then
		warn("[SkinServiceModule] Spawn error:", player.Name, err)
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
	if Sessions[player] or player.Parent ~= Players then return end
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
		print("[SkinServiceModule] Test skin selection:", player.Name)
		return
	end
	local data = player:FindFirstChild("PlayerData")
	local skin = data and data:FindFirstChild("SkinChoice")
	if not skin or not skin:IsA("StringValue") then
		warn("[SkinServiceModule] PlayerData.SkinChoice missing:", player.Name)
		player:SetAttribute("SkinState", "Error")
		player:Kick("Character data missing. Please reconnect.")
		return
	end
	if skin.Value == "" then
		player:SetAttribute("SkinState", "Choosing")
	elseif SkinsModule.IsValidChoice(skin.Value) then
		local ok, reason = ApplySkinChoice(player, session, skin.Value)
		if not ok then
			warn("[SkinServiceModule] Saved skin spawn failed:", reason)
			player:SetAttribute("SkinState", "Error")
			player:Kick("Character loading failed. Please reconnect.")
		end
	else
		warn("[SkinServiceModule] Invalid saved skin:", skin.Value)
		player:SetAttribute("SkinState", "Error")
		player:Kick("Invalid character data. Please reconnect.")
	end
end

function SkinServiceModule.HandleSkinSelection(player, choice)
	if not SkinsModule.IsValidChoice(choice) then return false, "INVALID_SKIN" end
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
			print("[SkinServiceModule] Temporary skin:", player.Name, selected)
		else
			local saved, savedChoice = SaveSkinChoiceFunction:Invoke(player, choice)
			if saved ~= true then return false, savedChoice or "SAVE_FAILED" end
			if not SkinsModule.IsValidChoice(savedChoice) then return false, "INVALID_SAVE_RESPONSE" end
			selected = savedChoice
		end
		if player.Parent ~= Players or Sessions[player] ~= session then return false, "PLAYER_DISCONNECTED" end
		return ApplySkinChoice(player, session, selected)
	end)
	session.Busy = false
	if not ok then
		warn("[SkinServiceModule] Selection error:", success)
		return false, "INTERNAL_ERROR"
	end
	return success == true, result or "EMPTY_SERVER_RESULT"
end

function SkinServiceModule.Start(initializePlayerGui)
	if started then return end
	assert(type(initializePlayerGui) == "function", "GUI initializer required")
	IsSkinTestMode = Settings.SkinTestMode and RunService:IsStudio()
	local selectSkin = ReplicatedStorage:WaitForChild("LoadingEvent"):WaitForChild("SelectSkin")
	assert(selectSkin:IsA("RemoteEvent"), "LoadingEvent.SelectSkin must be a RemoteEvent")
	if not IsSkinTestMode then
		SaveSkinChoiceFunction = ServerScriptService:WaitForChild("SaveSkinChoiceFunction", 15)
		assert(SaveSkinChoiceFunction and SaveSkinChoiceFunction:IsA("BindableFunction"),
			"SaveSkinChoiceFunction missing")
	end
	GetSkinTemplate("Boy")
	GetSkinTemplate("Girl")
	InitializePlayerGui = initializePlayerGui
	started = true
	selectSkin.OnServerEvent:Connect(function(player, choice)
		local ok, success, result = pcall(SkinServiceModule.HandleSkinSelection, player, choice)
		if not ok then
			warn("[SkinServiceModule] Remote handler error:", success)
			success, result = false, "INTERNAL_ERROR"
		end
		result = result or "EMPTY_SERVER_RESULT"
		if player.Parent == Players then selectSkin:FireClient(player, success == true, result) end
	end)
	Players.PlayerAdded:Connect(OnPlayerAdded)
	Players.PlayerRemoving:Connect(function(player) Sessions[player] = nil end)
	for _, player in ipairs(Players:GetPlayers()) do task.spawn(OnPlayerAdded, player) end
	print("[SkinServiceModule] Loaded. SkinTestMode:", IsSkinTestMode)
end

return SkinServiceModule
