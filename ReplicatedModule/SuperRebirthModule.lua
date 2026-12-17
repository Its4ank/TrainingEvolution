-- Shared, read-only SR configuration. No server dependencies or eager require cycles.
local SR = {}
SR.Config = {
	BonusPerRebirth = 0.25,
	TestMode = 2, -- Studio only: 0 normal, 1 animation, 2 full test.
	StudioSaveSlot = "SR_Test_01",
	TestLocation = 1,
	TestSkinHoldSeconds = 2,
	Stages = {[0]="Noob", "Awakened", "Ascended", "Transcendent", "Enlightened", "Exalted", "Immortal"},
	Locations = {
		[1] = {
			Id = "StoneAge1", Enabled = false, -- Set true ONLY after balancing the five costs.
			Requirements = {Energy=0, Money=0, Gems=0, Rebirth=0, Distance=0},
			Era=1, TrailLocation=1, TransportLocation="StoneAge",
			Treadmills=3, TreadmillMaxLevel=25, TreadmillMaxStage=5,
			RewardSkinTier=2,
			-- Full reset follows the policy in CommitReset below.
			-- Optional named BasePart in Workspace for the next location.
			NextSpawnName=nil,
		},
	},
}
function SR.GetTestLocation()
	return SR.Config.Locations[SR.Config.TestLocation]
end
SR.Order = {"Distance","Energy","Gems","Money","Race","Rebirth","Trail","Trainer","Transport","Treadmill","Upgrade"}
SR.ResourcePaths = {
	Energy={"leaderstats","Energy"}, Rebirth={"leaderstats","Rebirth"},
	Money={"PlayerData","Money"}, Gems={"PlayerData","Gems"}, Distance={"Resources","Distance"},
}
function SR.Find(root, path)
	for _, name in ipairs(path) do root=root and root:FindFirstChild(name) end
	return root
end
function SR.GetCount(player)
	local v=SR.Find(player,{"PlayerData","SuperRebirthCount"})
	return v and math.max(0,math.floor(v.Value)) or 0
end
function SR.GetStageName(count)
	return SR.Config.Stages[count] or SR.Config.Stages[#SR.Config.Stages] or "Noob"
end
-- Once at profile load: old Tag count may exist in saves made before SR.
function SR.MigratePlayer(player)
	local data=player:FindFirstChild("PlayerData")
	if not data then return end
	local function ensure(parent, class, key, initial)
		local v=parent:FindFirstChild(key)
		if not v then
			v=Instance.new(class); v.Name=key; v.Value=initial; v.Parent=parent
		end
		assert(v:IsA(class), "Invalid saved value: "..key)
		return v
	end
	assert(game:GetService("RunService"):IsServer(),"Migration is server-only")
	local count=ensure(data,"IntValue","SuperRebirthCount",0)
	ensure(data,"StringValue","EquippedSkin","")
	ensure(data,"IntValue","RebirthRemainder",0)
	local history=data:FindFirstChild("StatsHistory")
	if history then
		for _,k in ipairs({"Energy","Money","Distance"}) do
			local record=ensure(history,"NumberValue","TagMax"..k,0)
			if count.Value>0 then
				local current=SR.Find(player,SR.ResourcePaths[k])
				if current then record.Value=math.max(record.Value,current.Value) end
			end
		end
	end
	local legacy=SR.Find(player,{"PlayerData","TagData","SuperRebirthCount"})
	if legacy then
		count.Value=math.max(count.Value,math.floor(legacy.Value),0)
		legacy.Value=count.Value
	end
	local mode=SR.Find(player,{"PlayerData","TagData","UseLocationRecords"})
	if mode and count.Value>0 then mode.Value=true end
	local label=SR.Find(player,{"leaderstats","SuperRebirth"}) or SR.Find(player,{"leaderstats","Super\nRebirth"})
	if label and label:IsA("StringValue") then label.Value=SR.GetStageName(count.Value) end
	local equipped=data:FindFirstChild("EquippedSkin")
	local choice=data:FindFirstChild("SkinChoice")
	local skins=require(script.Parent.SkinsModule)
	if equipped and choice and count.Value>0 and not skins.IsUnlocked(equipped.Value,choice.Value,count.Value) then
		local reward=skins.GetSkinForChoice(choice.Value,2)
		if reward then equipped.Value=reward.Id end
	end
end
function SR.GetRankData(player)
	local r=SR.Find(player,{"leaderstats","Rebirth"})
	local e=SR.Find(player,{"leaderstats","Energy"})
	if not r or not e or player:GetAttribute("DataReady")~=true then return nil end
	return {Player=player,SR=SR.GetCount(player),R=r.Value,E=e.Value}
end
function SR.CompareRank(a,b)
	if a.SR~=b.SR then return a.SR>b.SR end
	if a.R~=b.R then return a.R>b.R end
	return a.E>b.E
end
function SR.GetTopRank(player,players)
	local own=SR.GetRankData(player); if not own then return nil end
	local ahead,rank={},1
	for _,p in ipairs(players) do
		local v=SR.GetRankData(p)
		if v and SR.CompareRank(v,own) then
			-- Exact ties share a rank, as in the original TopTabServer.
			local bySR=ahead[v.SR] or {}; ahead[v.SR]=bySR
			local byR=bySR[v.R] or {}; bySR[v.R]=byR
			if not byR[v.E] then byR[v.E]=true; rank+=1 end
		end
	end
	return rank
end
function SR.GetMultiplier(player) return 1+SR.GetCount(player)*SR.Config.BonusPerRebirth end
-- Permanent sources are additive, existing gamepass/other formula is preserved separately.
function SR.GetStatMultiplier(player, stat)
	local m=SR.GetMultiplier(player)
	local skins=require(script.Parent.SkinsModule)
	local boost=skins.GetBoosts(player)[stat]
	return m+(boost and boost-1 or 0)
end
function SR.GetRewardSkin(player, config)
	local skins=require(script.Parent.SkinsModule)
	local choice=SR.Find(player,{"PlayerData","SkinChoice"})
	local choiceName=choice and choice.Value
	if not choiceName or choiceName=="" then choiceName=player:GetAttribute("SkinChoice") end
	return config and skins.GetSkinForChoice(choiceName,config.RewardSkinTier) or nil
end
local function val(root,name,default)
	local v=root and root:FindFirstChild(name)
	return v and v.Value or default
end
local function ratio(n,d) return d>0 and math.clamp(n/d,0,1) or 0 end
local function item(folder, maxLevel,maxStage,owned,baseLevel)
	if not folder or (owned and val(folder,"Owned",false)~=true) then return 0 end
	local l=val(folder,"Level",baseLevel or 0)
	local s=val(folder,"Stage",1)
	if not folder:FindFirstChild("Level") or not folder:FindFirstChild("Stage") then return 0 end
	return (ratio(l-(baseLevel or 0),maxLevel-(baseLevel or 0)) + ratio(s-1,maxStage-1))/2
end
local function average(sum,n) return n>0 and sum/n or 0 end
function SR.GetProgress(player)
	local c=SR.Config.Locations[SR.GetCount(player)+1]
	local out={Progress={},Resources={},Overall=0,Ready=false,Configured=false,Location=c}
	for _,k in ipairs(SR.Order) do out.Progress[k]=0 end
	if not c then return out end
	local configured=c.Enabled==true
	for k,path in pairs(SR.ResourcePaths) do
		local v=SR.Find(player,path); local need=c.Requirements[k] or 0
		local valid=type(need)=="number" and need>0 and need<math.huge and need==need
		if (k=="Energy" or k=="Gems" or k=="Rebirth") and valid and need%1~=0 then valid=false end
		if not valid or not v then configured=false end
		local current=v and v.Value or 0
		out.Resources[k]={Current=current,Required=valid and need or 0}
		out.Progress[k]=valid and ratio(current,need) or 0
	end
	local race=require(script.Parent.RaceModule).Settings
	local rd=SR.Find(player,{"PlayerData","RaceData"})
	if rd then
		local stage,road,reward=val(rd,"Stage",1),val(rd,"RoadLevel",1),val(rd,"RewardLevel",0)
		out.Progress.Race=(ratio(stage-1,race.MaxStage-1)+ratio((stage-1)*(race.MaxRoadLevel-1)+road-1,race.MaxStage*(race.MaxRoadLevel-1))+ratio(reward,race.MaxRewardLevel))/3
	end
	local trails=require(script.Parent.TrailModule)
	local sum,n=0,0
	for id,t in pairs(trails.Trails) do
		if t.Enabled and t.Era==c.Era and t.Location==c.TrailLocation then
			n+=1; sum+=item(SR.Find(player,{"Trails",id}),trails.GetStageMaxLevel(trails.GetMaxStage()),trails.GetMaxStage(),true)
		end
	end
	out.Progress.Trail=average(sum,n)
	local trainers=require(script.Parent.TrainerModule); sum,n=0,0
	for id,t in pairs(trainers.Data) do
		if t.Enabled then n+=1; sum+=item(trainers.getTrainerPlayerFolder(player,id),t.MaxLevel,#trainers.Stage,true,1) end
	end
	out.Progress.Trainer=average(sum,n)
	local transports=require(script.Parent.TransportModule); sum,n=0,0
	local tc=transports.Locations[c.TransportLocation]
	for _,id in ipairs(tc and tc.TransportOrder or {}) do
		n+=1; sum+=item(SR.Find(player,{"Transports",c.TransportLocation,id}),transports.MAX_LEVEL,transports.MAX_STAGE,true)
	end
	out.Progress.Transport=average(sum,n)
	sum=0
	for i=1,c.Treadmills do sum+=item(SR.Find(player,{"Treadmills","Treadmill"..i}),c.TreadmillMaxLevel,c.TreadmillMaxStage,false) end
	out.Progress.Treadmill=average(sum,c.Treadmills)
	local upgrades=require(script.Parent.UpgradeModule); sum,n=0,0
	for _,id in ipairs(upgrades.UpgradeOrder) do
		n+=1; sum+=ratio(upgrades.GetUpgradeLevel(player,id),upgrades.GetMaxLevel(id))
	end
	out.Progress.Upgrade=average(sum,n)
	local complete=configured
	for _,k in ipairs(SR.Order) do
		local p=out.Progress[k]; out.Overall+=p/#SR.Order
		if p<1 then complete=false end
	end
	out.Configured=configured; out.Ready=complete and player:GetAttribute("DataReady")==true
	return out
end
-- UI artwork belongs only to SuperRebirth. Replace empty asset IDs with your own.
SR.RarityIcons = {Common="", Uncommon="", Rare="", Epic="", Legendary=""}
SR.Config.Effects = {
	Radius=3, HeadOffset=1,
	RainEmitters=0, RainStartRate=0, RainPeakRate=0,
	RainSpeed=14, RainMinSize=0.18, RainMaxSize=0.78,
	RiseEmitters=8, RisePeakRate=26,
	Zoom=9, Darkness=0.17, FlashOpacity=0.76, Shake=0.10, MaxViewDistance=150,
	Colors={Color3.fromRGB(255,255,255),Color3.fromRGB(102,255,140),Color3.fromRGB(80,175,255),Color3.fromRGB(190,100,255),Color3.fromRGB(255,209,75)},
	Sounds={Circle="",Charge="",Burst="",Land=""},
}

function SR.GetTestMode()
	if not game:GetService("RunService"):IsStudio() then return 0 end
	local mode=SR.Config.TestMode
	if mode==true then return 1 end -- legacy animation test
	if mode==1 or mode==2 then return mode end
	return 0
end

function SR.IsTestMode()
	return SR.GetTestMode() ~= 0
end

function SR.GetTargetLocation(player)
	if SR.GetTestMode()==1 then return SR.GetTestLocation() end
	-- Full test bypasses requirements, not the location sequence.
	return SR.Config.Locations[SR.GetCount(player)+1]
end

function SR.GetStudioSaveSuffix()
	if not game:GetService("RunService"):IsStudio() then return "" end
	local slot=SR.Config.StudioSaveSlot
	if type(slot)~="string" or slot=="" then return "" end
	assert(#slot<=16 and slot:match("^[%w_]+$"),"Invalid StudioSaveSlot")
	return "_"..slot
end

-- Server-only reset implementation in the SAME ModuleScript.
if game:GetService("RunService"):IsServer() then
	local RS = game:GetService("ReplicatedStorage")
	local Players = game:GetService("Players")
	local M = RS:WaitForChild("Modules")

	local function path(p, ...)
		return SR.Find(p, {...})
	end

	-- All required values are validated before the first write. Optional legacy
	-- values are reset if present. Unknown pets are preserved, not guessed at.
	local function plan(p, location)
		local Pet = require(M.PetModule)
		local Egg = require(M.EggModule)
		local Transport = require(M.TransportModule)
		local Trainer = require(M.TrainerModule)
		local Trail = require(M.TrailModule)
		local Upgrade = require(M.UpgradeModule)
		local Tag = require(M.TagModule)
		local Skins = require(M.SkinsModule)
		local changes, old, removed = {}, {}, {}
		local function remember(v)
			if old[v] == nil then old[v] = v.Value end
		end
		local function set(v, value, label, optional)
			if not v and optional then return end
			assert(v and v:IsA("ValueBase") and typeof(v.Value) == typeof(value),
				"Missing or invalid reset value: " .. label)
			remember(v)
			changes[#changes+1] = {Object=v, Value=value}
		end
		local function at(value, optional, ...)
			local parts={...}
			set(SR.Find(p, parts), value, table.concat(parts,"."), optional)
		end
		local function fields(f, defaults, label)
			assert(f and f:IsA("Folder"), "Missing reset folder: " .. label)
			for k,v in pairs(defaults) do set(f:FindFirstChild(k), v, label.."."..k) end
		end
		local function clearProgress(f)
			if not f then return end
			for _,v in ipairs(f:GetDescendants()) do
				if v:IsA("IntValue") or v:IsA("NumberValue") then set(v,0,v:GetFullName()) end
			end
		end
		-- Keep XP and premium SrRobux per approved policy. Keep lifetime EggHatched.
		for _,k in ipairs({"Energy","Money","Gems","Rebirth","Distance"}) do
			local parts = assert(SR.ResourcePaths[k], "Missing resource path: "..k)
			set(SR.Find(p,parts),0,k)
		end
		at(0,false,"PlayerData","RaceTouch")
		at(0,true,"PlayerData","RaceRecord")
		at(0,true,"leaderstats","RaceRecord")
		at(0,true,"PlayerData","RebirthRemainder")
		at(0,true,"EggData","LuckOpenings")
		-- Upgrade levels (not pass ownership).
		for _,id in ipairs(Upgrade.GetUpgradeNames()) do at(0,false,"Upgrades",id) end
		-- Trainers: first level is 1, not 0. No purchased trainer at start.
		for id,c in pairs(Trainer.Data) do
			if c.Enabled then
				local f=Trainer.getTrainerPlayerFolder(p,id)
				fields(f,{Owned=false,Equipped=false,Level=1,Stage=1,Evolution=0},"Trainer."..id)
				clearProgress(f:FindFirstChild("RequirementProgress"))
			end
		end
		at("",false,"Trails","EquippedTrail")
		for id,c in pairs(Trail.Trails) do
			if c.Enabled then fields(path(p,"Trails",id),{Owned=false,Level=0,Stage=1},"Trails."..id) end
		end
		-- Preserve the legitimate starter transport, Feet, according to config.
		for loc,c in pairs(Transport.Locations) do
			for id,t in pairs(c.Transports or {}) do
				fields(path(p,"Transports",loc,id),{
					Owned=t.DefaultOwned==true, Unlocked=t.DefaultUnlocked==true,
					Equipped=t.DefaultEquipped==true, Level=0, Stage=1,
				},"Transports."..loc.."."..id)
			end
		end
		local mills=assert(path(p,"Treadmills"),"Missing Treadmills")
		for _,f in ipairs(mills:GetChildren()) do
			if f:IsA("Folder") and f.Name:match("^Treadmill%d+$") then
				fields(f,{Level=0,Stage=1,TrainingTime=0},f.Name)
			end
		end
		for i=1,location.Treadmills do assert(mills:FindFirstChild("Treadmill"..i),"Missing treadmill "..i) end
		at(0,true,"CurrentTreadmill")
		fields(path(p,"PlayerData","RaceData"),{Stage=1,RoadLevel=1,RewardLevel=0},"RaceData")
		for _,k in ipairs({"RaceProgress","RaceLapDistance","RaceRoundDistance"}) do at(0,true,k) end
		local speed=require(M.RaceModule).Settings.BaseSpeed
		at(speed,true,"RaceSpeed")
		at(speed,true,"RaceTargetSpeed")
		-- Classify from the server's egg catalog, never from rarity or user input.
		local normal, protected={},{ }
		for _,egg in pairs(Egg.Eggs) do
			for _,entry in ipairs(egg.Pets or {}) do
				local n=Pet.ResolvePetName(entry.PetName)
				if egg.IsDonateEgg==true or egg.Currency=="Robux" then protected[n]=true
				elseif egg.IsDonateEgg==false then normal[n]=true end
			end
		end
		local pets=assert(path(p,"Pets"),"Missing Pets")
		for _,f in ipairs(pets:GetChildren()) do
			if f:IsA("Folder") then
				local n=f:FindFirstChild("PetName")
				local id=n and n:IsA("StringValue") and Pet.ResolvePetName(n.Value)
				local c=id and Pet.GetPetConfig(id)
				if c and normal[id] and not protected[id] and not c.IsDonatePet
					and c.ModelFolder~="PetRewardDaily" and c.ModelFolder~="PetRewardHourly"
					and type(c.ModelFolder)=="string" and c.ModelFolder:match("^Egg%d+$") then
					removed[#removed+1]={Object=f,Parent=pets}
				end
			end
		end
		-- Tag owns its reset policy. Snapshot it for rollback; do not touch global records.
		assert(Tag.IsProgressReady(p),"TAG_NOT_READY")
		local tagData=assert(path(p,"PlayerData","TagData"),"Missing TagData")
		for _,v in ipairs(tagData:GetDescendants()) do if v:IsA("ValueBase") then remember(v) end end
		for _,name in ipairs({"TagMaxEnergy","TagMaxMoney","TagMaxDistance"}) do
			local v=assert(path(p,"PlayerData","StatsHistory",name),"Missing "..name)
			remember(v)
		end
		local count=assert(path(p,"PlayerData","SuperRebirthCount"),"Missing SuperRebirthCount")
		assert(count:IsA("IntValue") or count:IsA("NumberValue"),"Invalid SuperRebirthCount")
		local skin=assert(SR.GetRewardSkin(p,location),"SKIN_MISSING")
		local choice=assert(path(p,"PlayerData","SkinChoice"),"Missing SkinChoice")
		assert(Skins.IsUnlocked(skin.Id,choice.Value,count.Value+1),"SKIN_MISSING")
		set(count,count.Value+1,"SuperRebirthCount")
		at(skin.Id,false,"PlayerData","EquippedSkin")
		local board=path(p,"leaderstats","SuperRebirth") or path(p,"leaderstats","Super\nRebirth")
		set(board,SR.GetStageName(count.Value+1),"leaderstats.SuperRebirth")
		return changes,old,removed,count
	end

	-- Called only by DataSaveServer, under its existing per-player profile lock.
	function SR.CommitReset(player, expectedCount, saveUnlocked)
		if player.Parent~=Players or player:GetAttribute("DataReady")~=true
			or player:GetAttribute("SuperRebirthBusy")~=true then return false,"NOT_READY" end
		local mode=SR.GetTestMode()
		if mode==1 then return false,"TEST_MODE" end
		if mode==2 and SR.GetStudioSaveSuffix()=="" then return false,"TEST_SAVE_SLOT_REQUIRED" end
		if expectedCount~=SR.GetCount(player) then return false,"REQUIREMENTS" end
		local progress=SR.GetProgress(player)
		if not progress.Location then return false,"NOT_CONFIGURED" end
		if mode==0 and not progress.Ready then return false,progress.Configured and "REQUIREMENTS" or "NOT_CONFIGURED" end
		local changes,old,removed,count
		local prepared,problem=pcall(function()
			changes,old,removed,count=plan(player,progress.Location)
		end)
		if not prepared then warn("[SuperRebirth] Reset preflight:",problem); return false,"RESET_DATA_MISSING" end
		local Tag = require(M.TagModule)
		local tagTest=player:GetAttribute("TagTestEquipped")
		local function rollback()
			for _,item in ipairs(removed) do if not item.Object.Parent then item.Object.Parent=item.Parent end end
			-- Restore resource values first, then tag records/equipment to prevent stale unlocks.
			for _,change in ipairs(changes) do change.Object.Value=old[change.Object] end
			for v,value in pairs(old) do if v.Parent then v.Value=value end end
			player:SetAttribute("TagTestEquipped",tagTest)
		end
		local ok,accepted,reason=pcall(function()
			for _,change in ipairs(changes) do
				if change.Object~=count then change.Object.Value=change.Value end
			end
			for _,item in ipairs(removed) do item.Object.Parent=nil end
			assert(Tag.OnSuperRebirth(player)==true,"TAG_FAILED")
			count.Value = expectedCount + 1
			local legacy=path(player,"PlayerData","TagData","SuperRebirthCount")
			if legacy then legacy.Value=count.Value end
			local saved,err=saveUnlocked(player)
			if not saved then warn("[SuperRebirth] Save failed:",err); return false,"SAVE_FAILED" end
			return true,"SUCCESS"
		end)
		if not ok or not accepted then
			local restored,err=pcall(rollback)
			if not restored then warn("[SuperRebirth] Rollback failed:",err) end
			if not ok then warn("[SuperRebirth] Commit failed:",accepted); return false,"SERVER_ERROR" end
			return false,reason
		end
		for _,item in ipairs(removed) do item.Object:Destroy() end
		print("[SuperRebirth] Saved",player.Name,"count",count.Value,"removed normal pets",#removed)
		return true,"SUCCESS"
	end
end

return SR
