-- ReplicatedStorage > Modules > TagModule
local RunService = game:GetService("RunService")
local Format = require(script.Parent:WaitForChild("FormatModule"))
local TagModule = {}
TagModule.Version = "1.4"

TagModule.Settings = {
	TestMode = false,
	TestStudioOnly = true,
	DefaultCategory = "Energy",
	BillboardSize = UDim2.fromOffset(220, 40),
	BillboardOffset = Vector3.new(0, 2.5, 0),
	MaxDistance = 100,
	TextSize = 20,
}
-- Temporarily unavailable tiers. Remove the entry when the tier is released.
TagModule.UnavailableTags = {SrRebirth_2 = true, SrRebirth_3 = true}
-- Set false to test the temporary-unavailable warning even in TestMode.
TagModule.TestUnlockUnavailable = true
TagModule.Warning = {
	HoldTime = 3,
	FadeTime = 0.8,
	Unavailable = "This tag is temporarily unavailable.",
	NotReady = "Tag data is not ready yet.",
	InvalidTag = "This tag does not exist.",
	Missing = "You need %s more %s to unlock this tag.",
	MissingTime = "You need %s more playtime to unlock this tag.",
}
TagModule.EquipButton = {
	Default = {Image = "rbxassetid://136033313308195", Text = "EQUIP"},
	Select = {Image = "rbxassetid://106603036056040", Text = "UNEQUIP"},
	LockedText = "LOCKED",
}
TagModule.Rarities = {
	Common = {Icon = "rbxassetid://112854480991684", Color = Color3.fromRGB(255,255,255), Glow = Color3.fromRGB(190,190,190)},
	Uncommon = {Icon = "rbxassetid://73311186030115", Color = Color3.fromRGB(115,255,100), Glow = Color3.fromRGB(40,210,65)},
	Rare = {Icon = "rbxassetid://126078843802009", Color = Color3.fromRGB(90,180,255), Glow = Color3.fromRGB(40,100,255)},
	Epic = {Icon = "rbxassetid://122769452744485", Color = Color3.fromRGB(205,125,255), Glow = Color3.fromRGB(150,55,255)},
	Legendary = {Icon = "rbxassetid://120782025251828", Color = Color3.fromRGB(255,220,75), Glow = Color3.fromRGB(255,155,30)},
}
TagModule.BoostIcons = {Energy = "", Money = "", PetLuck = "", RacePower = "", Time = "", SrRebirth = ""}
TagModule.TagNames = {
	Energy = {"Rookie","Trainee","Fighter","Strongman","Warrior","Berserker","Titan","Colossus"},
	Money = {"Gatherer","Collector","Trader","Merchant","Prospector","Treasure Hunter","Wealth Master","Tycoon"},
	EggHatch = {"Egg Finder","Nest Seeker","Egg Keeper","Breeder","Beast Tamer","Beast Keeper","Beast Master","Beast Lord"},
	Race = {"Beginner","Runner","Sprinter","Challenger","Speedster","Racer","Champion","Wind Chaser"},
	Time = {"Visitor","Newcomer","Settler","Resident","Veteran","Survivor","Ancient","Immortal"},
	SrRebirth = {"Awakened","Ascended","Transcendent"},
}
TagModule.TagIcons = {
	Energy = {"rbxassetid://109267441874602","rbxassetid://79450714294887","rbxassetid://89540923822367","rbxassetid://113627105858784","rbxassetid://130357739470905","rbxassetid://126287928353175","rbxassetid://106619861872559","rbxassetid://86891378305992"},
	Money = {"rbxassetid://124709343976523","rbxassetid://100247426366132","rbxassetid://81571308477409","rbxassetid://98488134591278","rbxassetid://86762170314666","rbxassetid://128135211438899","rbxassetid://94841168235035","rbxassetid://71963850728797"},
	EggHatch = {"rbxassetid://126203151771315","rbxassetid://96438211230578","rbxassetid://105073999888801","rbxassetid://115120417310267","rbxassetid://135888586303657","rbxassetid://93275455534405","rbxassetid://94328462065690","rbxassetid://80875124100959"},
	Race = {"rbxassetid://77730636839222","rbxassetid://71846806132265","rbxassetid://76684141973899","rbxassetid://107614156896233","rbxassetid://79959844720174","rbxassetid://101144606758070","rbxassetid://122359300537425","rbxassetid://115375811643966"},
	Time = {"rbxassetid://108433785697921","rbxassetid://70397228223160","rbxassetid://82344622292634","rbxassetid://71905622764287","rbxassetid://106622770891632","rbxassetid://108391472507487","rbxassetid://108596939919761","rbxassetid://72955283050556"},
	SrRebirth = {"rbxassetid://112760531551234","rbxassetid://107010535269246","rbxassetid://96869414479033"},
}
-- Percent values: 5 means +5%, not x5. Linear by default.
TagModule.TagTips = {
	Energy = {{From=1,To=4,Start=1,End=4},{From=5,To=8,Start=5,End=8}},
	Money = {{From=1,To=4,Start=1,End=4},{From=5,To=8,Start=5,End=8}},
	EggHatch = {{From=1,To=4,Start=1,End=4},{From=5,To=8,Start=5,End=8}},
	Race = {{From=1,To=4,Start=0.5,End=2},{From=5,To=8,Start=2.5,End=4}},
	Time = {{From=1,To=8,Start=0,End=0}},
	SrRebirth = {{From=1,To=3,Start=0,End=0}},
}
-- Requirements are provisional, not balanced. Time is seconds; Race is Distance.
TagModule.TagUnlock = {
	Energy = {{From=1,To=4,Start=100,End=10000,Curve="Geometric"},{From=5,To=8,Start=20000,End=200000,Curve="Geometric"}},
	Money = {{From=1,To=4,Start=100,End=5000,Curve="Geometric"},{From=5,To=8,Start=10000,End=100000,Curve="Geometric"}},
	EggHatch = {{From=1,To=4,Start=5,End=50,Curve="Geometric"},{From=5,To=8,Start=100,End=1000,Curve="Geometric"}},
	Race = {{From=1,To=4,Start=100,End=10000,Curve="Geometric"},{From=5,To=8,Start=20000,End=200000,Curve="Geometric"}},
	Time = {{From=1,To=4,Start=300,End=3600,Curve="Geometric"},{From=5,To=8,Start=7200,End=86400,Curve="Geometric"}},
	SrRebirth = {{From=1,To=3,Start=1,End=3,Curve="Linear"}},
}
-- Optional exact per-tier overrides.
TagModule.BoostOverrides = {}
TagModule.UnlockOverrides = {}
TagModule.CategoryOrder = {"EggHatch","Energy","Money","Race","SrRebirth","Time"}
TagModule.Categories = {
	EggHatch = {Count=8, Boost="PetLuck", Resource="EggHatched", Path={"PlayerData","StatsHistory","MaxEggHatched"}, Button="TagSelEggHatch", Frame="TagEggHatchFrame", Prefix="TagEggSelect", Highlight="TagEggSelectIcon", Label="TagIconEggLabel"},
	Energy = {Count=8, Boost="Energy", Resource="Energy", Path={"PlayerData","StatsHistory","MaxEnergy"}, LocationPath={"PlayerData","StatsHistory","TagMaxEnergy"}, Reset=true, Button="TagSelEnergy", Frame="TagEnergyFrame", Prefix="TagEnergySelect", Highlight="TagEnergySelectIcon", Label="TagIconEnergyLabel"},
	Money = {Count=8, Boost="Money", Resource="Money", Path={"PlayerData","StatsHistory","MaxMoney"}, LocationPath={"PlayerData","StatsHistory","TagMaxMoney"}, Reset=true, Button="TagSelMoney", Frame="TagMoneyFrame", Prefix="TagMoneySelect", Highlight="TagMoneySelectIcon", Label="TagIconMoneyLabel"},
	Race = {Count=8, Boost="RacePower", Resource="Distance", Path={"PlayerData","StatsHistory","MaxDistance"}, LocationPath={"PlayerData","StatsHistory","TagMaxDistance"}, Reset=true, Button="TagSelRace", Frame="TagRaceFrame", Prefix="TagRaceSelect", Highlight="TagRaceSelectIcon", Label="TagIconRaceLabel"},
	SrRebirth = {Count=3, Boost="SrRebirth", Resource="Super Rebirth", Path={"PlayerData","TagData","SuperRebirthCount"}, PendingBoost=true, Button="TagSelSrRebirth", Frame="TagSrRebirthFrame", Prefix="TagSrRebirthSelect", FirstNumbered=true, Rarities={"Rare","Epic","Legendary"}},
	Time = {Count=8, Boost="Time", Resource="Playtime", Path={"PlayerData","TotalPlaytime"}, PendingBoost=true, Button="TagSelTime", Frame="TagTimeFrame", Prefix="TagTimeSelect", Highlight="TagTimeSelectIcon", Label="TagIconTimeLabel"},
}

local function path(root, parts)
    local node = root
    for _, name in ipairs(parts) do
        node = node and node:FindFirstChild(name)
    end
    return node
end
local function rangeValue(ranges, index, round)
    for _, range in ipairs(ranges or {}) do
        if index >= range.From and index <= range.To then
            local t = range.To == range.From and 0 or (index-range.From)/(range.To-range.From)
            local n
            if range.Curve == "Geometric" and range.Start > 0 and range.End > 0 then
                n = range.Start * (range.End/range.Start)^t
            else
                n = range.Start + (range.End-range.Start)*t
            end
            return round and math.floor(n+0.5) or math.floor(n*100+0.5)/100
        end
    end
    error("Missing tag range: "..tostring(index))
end
local function override(values, category, index, fallback)
    local group = values[category]
    if group and group[index] ~= nil then return group[index] end
    return fallback
end
function TagModule.IsTestMode()
    return TagModule.Settings.TestMode and (not TagModule.Settings.TestStudioOnly or RunService:IsStudio())
end
function TagModule.GetId(category, index)
    return category.."_"..index
end
function TagModule.GetTag(id)
    if type(id) ~= "string" then return nil end
    local category, raw = id:match("^(%a+)_(%d+)$")
    local index = tonumber(raw)
    local config = category and TagModule.Categories[category]
    if not config or not index or index < 1 or index > config.Count or id ~= TagModule.GetId(category,index) then return nil end
    local rarity = config.Rarities and config.Rarities[index] or (index<=4 and "Common" or "Uncommon")
    local percent = override(TagModule.BoostOverrides,category,index,rangeValue(TagModule.TagTips[category],index,false))
    local requirement = override(TagModule.UnlockOverrides,category,index,rangeValue(TagModule.TagUnlock[category],index,true))
    return {Id=id,Category=category,Index=index,Name=TagModule.TagNames[category][index],Icon=TagModule.TagIcons[category][index],Rarity=rarity,RarityData=TagModule.Rarities[rarity],Boost=config.Boost,BoostIcon=TagModule.BoostIcons[config.Boost],Percent=percent,Requirement=requirement,Resource=config.Resource,PendingBoost=config.PendingBoost==true}
end
-- Total Statistics is the source of truth for tag unlocks in the first location.
-- After a Super Rebirth, use resettable records tracked by StatsModule, not lifetime records.
function TagModule.GetLocationModeValue(player)
    return path(player,{"PlayerData","TagData","UseLocationRecords"})
end
function TagModule.GetProgressValue(player,category)
    local config=TagModule.Categories[category]
    if not config then return nil end
    local mode=TagModule.GetLocationModeValue(player)
    if config.LocationPath and mode and mode.Value then
        return path(player,config.LocationPath)
    end
    return path(player,config.Path)
end
function TagModule.GetProgressWatchValues(player)
    local values,seen={},{}
    local function add(value)
        if value and not seen[value] then
            seen[value]=true
            table.insert(values,value)
        end
    end
    add(TagModule.GetLocationModeValue(player))
    for _,config in pairs(TagModule.Categories) do
        add(path(player,config.Path))
        if config.LocationPath then add(path(player,config.LocationPath)) end
    end
    return values
end
function TagModule.IsProgressReady(player)
    if not TagModule.GetLocationModeValue(player) then return false end
    for category,config in pairs(TagModule.Categories) do
        if not TagModule.GetProgressValue(player,category) then return false end
        if config.LocationPath and not path(player,config.LocationPath) then return false end
    end
    return true
end
function TagModule.GetProgress(player,category)
    local value=TagModule.GetProgressValue(player,category)
    return value and math.max(0,value.Value) or 0
end
function TagModule.IsAvailable(id, ignoreTest)
    if not TagModule.GetTag(id) then return false end
    if not ignoreTest and TagModule.IsTestMode() and TagModule.TestUnlockUnavailable then return true end
    return TagModule.UnavailableTags[id] ~= true
end
function TagModule.IsUnlocked(player,id,ignoreTest)
    local tag=TagModule.GetTag(id)
    if not tag or not TagModule.IsAvailable(id,ignoreTest) then return false end
    if not ignoreTest and TagModule.IsTestMode() then return true end
    return TagModule.GetProgress(player,tag.Category)>=tag.Requirement
end
-- All requirement calculations and warning wording are centralized here.
function TagModule.GetEquipWarning(player,id)
    local tag=TagModule.GetTag(id)
    local warning=TagModule.Warning
    if not tag then return warning.InvalidTag end
    if not TagModule.IsAvailable(id) then return warning.Unavailable end
    if player:GetAttribute("DataReady")~=true or not TagModule.GetEquippedValue(player) or not TagModule.IsProgressReady(player) then
        return warning.NotReady
    end
    if TagModule.IsUnlocked(player,id) then return nil end
    local missing=math.ceil(math.max(0,tag.Requirement-TagModule.GetProgress(player,tag.Category)))
    if tag.Category=="Time" then
        return string.format(warning.MissingTime,Format.FormatDuration(missing))
    end
    return string.format(warning.Missing,Format.FormatNumber(missing),tag.Resource)
end
function TagModule.GetEquippedValue(player)
    return path(player,{"PlayerData","TagData","EquippedTag"})
end
function TagModule.GetEquippedTagId(player)
    local value=TagModule.GetEquippedValue(player)
    local id=value and value.Value or ""
    if TagModule.IsTestMode() then
        local test=player:GetAttribute("TagTestEquipped")
        if type(test)=="string" then id=test end
    end
    return TagModule.IsUnlocked(player,id) and id or ""
end
function TagModule.GetEquippedTag(player)
    return TagModule.GetTag(TagModule.GetEquippedTagId(player))
end
function TagModule.GetBoost(player,boostType)
    local tag=TagModule.GetEquippedTag(player)
    if tag and tag.Boost==boostType and not tag.PendingBoost then return 1+tag.Percent/100 end
    return 1
end
function TagModule.GetButtonName(category,index)
    local c=TagModule.Categories[category]
    return c.Prefix..((index==1 and not c.FirstNumbered) and "" or tostring(index))
end
function TagModule.GetInitialSelection(player)
    local tag=TagModule.GetEquippedTag(player)
    if tag then return tag.Category,tag.Id end
    local category=TagModule.Settings.DefaultCategory
    return category,TagModule.GetId(category,1)
end
function TagModule.GetView(player,id)
    local tag=TagModule.GetTag(id)
    if not tag then return nil end
    local unlocked=TagModule.IsUnlocked(player,id)
    local equipped=TagModule.GetEquippedTagId(player)==id
    local percent=string.format("%g%%",tag.Percent)
    local requirement=tag.Category=="Time" and Format.FormatDuration(tag.Requirement) or Format.FormatNumber(tag.Requirement)
    local state=equipped and TagModule.EquipButton.Select or TagModule.EquipButton.Default
    tag.Available=TagModule.IsAvailable(id)
    tag.Unlocked=unlocked
    tag.Equipped=equipped
    tag.BoostText=tag.PendingBoost and "Coming Soon" or tag.Boost
    tag.PercentText=percent
    tag.ListText=not tag.Available and "COMING SOON" or (unlocked and (tag.PendingBoost and "UNLOCKED" or percent) or requirement)
    tag.EquipImage=state.Image
    tag.EquipText=unlocked and state.Text or TagModule.EquipButton.LockedText
    return tag
end

local function serverOnly() assert(RunService:IsServer(),"Tag data mutation is server-only") end
local function getOrCreate(parent,class,name,default)
    local v=parent:FindFirstChild(name)
    if v then return v end
    v=Instance.new(class)
    v.Name=name
    if default~=nil then v.Value=default end
    v.Parent=parent
    return v
end
-- Called by PlayerDataSetupModule before profile load. DataSaveServer already saves PlayerData recursively.
function TagModule.SetupPlayer(player)
    serverOnly()
    local data=player:FindFirstChild("PlayerData")
    if not data then return false end
    local folder=getOrCreate(data,"Folder","TagData")
    for _, name in ipairs({"TotalEnergy","TotalMoney","TotalDistance","SuperRebirthCount"}) do
        getOrCreate(folder,"NumberValue",name,0)
    end
    getOrCreate(folder,"StringValue","EquippedTag","")
    local mode=getOrCreate(folder,"BoolValue","UseLocationRecords",false)
    if folder.SuperRebirthCount.Value>0 then mode.Value=true end
    return true
end
-- Backward compatibility with v1.3 integrations. Unlock progress is now tracked
-- in StatsModule from the real resource Values. Never add to StatsHistory here.
function TagModule.AddProgress(player,category,amount)
    serverOnly()
    return false
end
function TagModule.ToggleEquip(player,id)
    serverOnly()
    local warning=TagModule.GetEquipWarning(player,id)
    if warning then return false,warning end
    local value=TagModule.GetEquippedValue(player)
    if not value then return false,TagModule.Warning.NotReady end
    local newId=TagModule.GetEquippedTagId(player)==id and "" or id
    if TagModule.IsTestMode() then
        -- Test equipment remains session-only. No fake achievements saved.
        player:SetAttribute("TagTestEquipped",newId)
    else
        value.Value=newId
    end
    return true
end
-- Future SuperRebirthServer: call ONCE after successful Super Rebirth, before saving.
-- Never call during ordinary Rebirth or after failed Super Rebirth.
function TagModule.OnSuperRebirth(player)
    serverOnly()
    local value=TagModule.GetEquippedValue(player)
    local sr=TagModule.GetProgressValue(player,"SrRebirth")
    local mode=TagModule.GetLocationModeValue(player)
    if not value or not sr or not mode or not TagModule.IsProgressReady(player) then return false end
    local saved=TagModule.GetTag(value.Value)
    if saved and TagModule.Categories[saved.Category].Reset then value.Value="" end
    local test=TagModule.GetTag(player:GetAttribute("TagTestEquipped"))
    if test and TagModule.Categories[test.Category].Reset then player:SetAttribute("TagTestEquipped","") end
    for category,config in pairs(TagModule.Categories) do
        if config.Reset then
            local progress=config.LocationPath and path(player,config.LocationPath)
            if progress then progress.Value=0 end
            -- Keep legacy saved counters reset too; they are no longer read.
            local legacyName=category=="Race" and "TotalDistance" or "Total"..category
            local legacy=path(player,{"PlayerData","TagData",legacyName})
            if legacy then legacy.Value=0 end
        end
    end
    mode.Value=true
    sr.Value+=1
    return true
end
return TagModule
