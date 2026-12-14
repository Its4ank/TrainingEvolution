-- ServerScriptService > LoadServer (Script)
-- Loading owns GUI initialization; SkinServiceModule owns skin lifecycle.
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterGui = game:GetService("StarterGui")
local ServerStorage = game:GetService("ServerStorage")

-- Keep this before any require/wait: prevents the second automatic GUI clone.
local RaceGuiTemplate = StarterGui:FindFirstChild("RaceGui")
	or ServerStorage:FindFirstChild("RaceGui")
assert(RaceGuiTemplate and RaceGuiTemplate:IsA("ScreenGui"), "StarterGui.RaceGui must be a ScreenGui")
RaceGuiTemplate.ResetOnSpawn = false
Players.CharacterAutoLoads = false
RaceGuiTemplate.Parent = ServerStorage

local function InitializePlayerGui(player)
	local playerGui = player:WaitForChild("PlayerGui", 20)
	if not playerGui or player.Parent ~= Players then return false end
	local raceGui = playerGui:FindFirstChild("RaceGui")
	if not raceGui then
		raceGui = RaceGuiTemplate:Clone()
		raceGui.ResetOnSpawn = false
		raceGui.Parent = playerGui
	else
		assert(raceGui:IsA("ScreenGui"), "PlayerGui.RaceGui must be a ScreenGui")
		raceGui.ResetOnSpawn = false
	end
	for _, object in ipairs(StarterGui:GetChildren()) do
		if object.Name ~= "RaceGui" and object.Archivable and not playerGui:FindFirstChild(object.Name) then
			object:Clone().Parent = playerGui
		end
	end
	print("[LoadServer] RaceGui initialized once:", player.Name)
	return playerGui:FindFirstChild("RaceGui") ~= nil
end

local SkinServiceModule = require(ServerScriptService:WaitForChild("Modules"):WaitForChild("SkinServiceModule"))
SkinServiceModule.Start(InitializePlayerGui)
