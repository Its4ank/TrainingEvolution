-- TagUI v1.4 | StarterGui > RaceGui > TagUI (LocalScript)
local TweenService=game:GetService("TweenService")
local Players=game:GetService("Players")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local player=Players.LocalPlayer
local TagModule=require(ReplicatedStorage.Modules:WaitForChild("TagModule"))
assert(TagModule.Version=="1.4" and type(TagModule.IsProgressReady)=="function", "[TagUI] Install TagModule v1.4 (not TagModule1)")
local eventFolder=ReplicatedStorage:WaitForChild("TagEvent",20)
assert(eventFolder,"[TagUI] TagServer did not create TagEvent")
local remote=eventFolder:WaitForChild("ToggleEquip",20)
assert(remote,"[TagUI] ToggleEquip missing")
local host=script.Parent:WaitForChild("GuiFolder"):WaitForChild("StatsFolder"):WaitForChild("StatsHost")
local menu=host:WaitForChild("TagMenu")
local blur=host:WaitForChild("StatBlur")
local open=host:WaitForChild("StatsMenu"):WaitForChild("TagOpenButton")
local close=menu:WaitForChild("TagCloseButton")
local equip=menu:WaitForChild("TagEquipButton")
local rarityIcon=menu:WaitForChild("DetSelRareIcon")
local tagIcon=menu:WaitForChild("DetTagIcon")
local boostIcon=menu:WaitForChild("TagBoostIcon")
local boostLabel=menu:WaitForChild("DetBoostLabel")
local boostPercent=menu:WaitForChild("DetBoostPercent")
local rarityLabel=menu:WaitForChild("DetSelRareLabel")
local tagName=tagIcon:FindFirstChild("TagIconName") or tagIcon:WaitForChild("TagIconName",5)
local warningRoot=host:FindFirstChild("StatWarning") or host:WaitForChild("StatWarning",5)
local warningLabel
if warningRoot then
    if warningRoot:IsA("TextLabel") or warningRoot:IsA("TextButton") or warningRoot:IsA("TextBox") then
        warningLabel=warningRoot
    else
        warningLabel=warningRoot:FindFirstChildWhichIsA("TextLabel",true)
    end
end
if not warningLabel or not warningRoot:IsA("GuiObject") then
    warn("[TagUI] StatWarning must be a text GuiObject or contain a TextLabel")
    warningLabel=nil
else
    warningRoot.Visible=false
end
if not tagName then warn("[TagUI] Missing DetTagIcon.TagIconName") end

-- Cancel previous fades/timers: a new warning always gets the full hold time.
local warningGeneration=0
local warningTweens={}
local warningOriginals={}
local function stopWarning()
    warningGeneration+=1
    for _,tween in ipairs(warningTweens) do tween:Cancel() end
    table.clear(warningTweens)
    for obj,props in pairs(warningOriginals) do
        if obj.Parent then
            for prop,value in pairs(props) do obj[prop]=value end
        end
    end
    table.clear(warningOriginals)
end
local function showWarning(message)
    if type(message)~="string" or message=="" then return end
    if not warningLabel then warn("[TagUI] "..message); return end
    stopWarning()
    local generation=warningGeneration
    local objects={warningRoot}
    for _,obj in ipairs(warningRoot:GetDescendants()) do table.insert(objects,obj) end
    for _,obj in ipairs(objects) do
        local props={}
        local function remember(prop) props[prop]=obj[prop] end
        if obj:IsA("GuiObject") then remember("BackgroundTransparency") end
        if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
            remember("TextTransparency")
            remember("TextStrokeTransparency")
        end
        if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then remember("ImageTransparency") end
        if obj:IsA("UIStroke") then remember("Transparency") end
        if obj:IsA("CanvasGroup") then remember("GroupTransparency") end
        if next(props) then warningOriginals[obj]=props end
    end
    warningLabel.Text=message
    warningLabel.TextTransparency=0
    warningLabel.Visible=true
    warningRoot.Visible=true
    if warningRoot:IsA("CanvasGroup") then warningRoot.GroupTransparency=0 end
    task.delay(TagModule.Warning.HoldTime,function()
        if generation~=warningGeneration then return end
        local info=TweenInfo.new(TagModule.Warning.FadeTime,Enum.EasingStyle.Quad,Enum.EasingDirection.Out)
        for obj,props in pairs(warningOriginals) do
            if obj.Parent then
                local goal={}
                for prop in pairs(props) do goal[prop]=1 end
                local tween=TweenService:Create(obj,info,goal)
                table.insert(warningTweens,tween)
                tween:Play()
            end
        end
        task.delay(TagModule.Warning.FadeTime,function()
            if generation~=warningGeneration then return end
            warningRoot.Visible=false
            stopWarning()
        end)
    end)
end
local currentCategory,selectedId
local tabs={}
local buttons={}
local originalImages={}
local function rememberImage(obj)
    if obj:IsA("ImageButton") or obj:IsA("ImageLabel") then originalImages[obj]=obj.Image end
end
local function image(obj,id,fallback)
    if obj:IsA("ImageButton") or obj:IsA("ImageLabel") then
        if id and id~="" then obj.Image=id else obj.Image=fallback or originalImages[obj] or "" end
    end
end
local function text(obj,value)
    if obj:IsA("TextButton") or obj:IsA("TextLabel") or obj:IsA("TextBox") then obj.Text=value end
end
for _,obj in ipairs({equip,rarityIcon,tagIcon,boostIcon}) do rememberImage(obj) end
local equipText=equip:FindFirstChildWhichIsA("TextLabel",true)
local function refresh()
    if not menu.Visible or not selectedId then return end
    for category,tab in pairs(tabs) do
        tab.Frame.Visible=category==currentCategory
        if category==currentCategory then
            for _,entry in ipairs(tab.Entries) do
                local view=TagModule.GetView(player,entry.Id)
                image(entry.Button,view.Icon)
                if entry.Highlight then entry.Highlight.Visible=selectedId==entry.Id end
                if entry.Label then text(entry.Label,view.ListText) end
            end
        end
    end
    local view=TagModule.GetView(player,selectedId)
    if not view then return end
    local chosen=buttons[selectedId]
    local fallback=chosen and originalImages[chosen.Button]
    image(tagIcon,view.Icon,fallback)
    if tagName then text(tagName,view.Name) end
    image(rarityIcon,view.RarityData.Icon)
    image(boostIcon,view.BoostIcon)
    text(boostLabel,view.BoostText)
    text(boostPercent,view.PercentText)
    text(rarityLabel,view.Rarity)
    image(equip,view.EquipImage)
    text(equip,view.EquipText)
    if equipText then text(equipText,view.EquipText) end
    -- Locked buttons must remain clickable to explain the requirement.
    equip.Active=true
    equip.Interactable=true
    equip.AutoButtonColor=true
end
local function selectCategory(category,id)
    if not tabs[category] then return end
    currentCategory=category
    selectedId=id or (tabs[category].Entries[1] and tabs[category].Entries[1].Id) or TagModule.GetId(category,1)
    refresh()
end
-- UI objects may be nested inside layout containers. Never block all tabs
-- indefinitely when a single button is absent or named differently.
local function normalized(name)
    return (name:lower():gsub("[%s_%-]", ""))
end
local function findUI(root, names, className)
    for _, name in ipairs(names) do
        local direct = root:FindFirstChild(name)
        if direct and direct:IsA(className) then return direct end
    end
    local descendants = root:GetDescendants()
    for _, name in ipairs(names) do
        local found
        for _, obj in ipairs(descendants) do
            if obj:IsA(className) and normalized(obj.Name) == normalized(name) then
                if found then
                    warn("[TagUI] Ambiguous name " .. name .. " under " .. root:GetFullName())
                    return nil
                end
                found = obj
            end
        end
        if found then return found end
    end
    return nil
end
local function availableButtons(frame)
    local names = {}
    for _, obj in ipairs(frame:GetDescendants()) do
        if obj:IsA("GuiButton") then table.insert(names, obj.Name) end
    end
    table.sort(names)
    return table.concat(names, ", ")
end
for _,category in ipairs(TagModule.CategoryOrder) do
    local config=TagModule.Categories[category]
    local frame=menu:FindFirstChild(config.Frame)
    local tabButton=menu:FindFirstChild(config.Button)
    if not frame or not frame:IsA("GuiObject") or not tabButton or not tabButton:IsA("GuiButton") then
        warn("[TagUI] Missing or invalid category UI: "..category)
        continue
    end
    local tab={Frame=frame,Entries={}}
    tabs[category]=tab
    tabButton.Activated:Connect(function() selectCategory(category) end)
    local missing={}
    for index=1,config.Count do
        local id=TagModule.GetId(category,index)
        local expected=TagModule.GetButtonName(category,index)
        local names={expected}
        if index==1 then
            table.insert(names,config.Prefix)
            table.insert(names,config.Prefix.."1")
        end
        local button=findUI(frame,names,"GuiButton")
        if not button then
            table.insert(missing,expected)
            continue
        end
        rememberImage(button)
        local entry={Id=id,Button=button,
            Highlight=config.Highlight and findUI(button,{config.Highlight},"GuiObject"),
            Label=config.Label and findUI(button,{config.Label},"GuiObject")}
        if config.Highlight and not entry.Highlight then
            warn("[TagUI] Missing "..config.Highlight.." in "..button:GetFullName())
        end
        if config.Label and not entry.Label then
            warn("[TagUI] Missing "..config.Label.." in "..button:GetFullName())
        end
        table.insert(tab.Entries,entry)
        buttons[id]=entry
        button.Activated:Connect(function() selectCategory(category,id) end)
    end
    if #missing>0 then
        warn("[TagUI] "..category..": missing buttons: "..table.concat(missing,", ")
            .." | Found GuiButtons: "..availableButtons(frame))
    end
end
local function openMenu()
    local category,id=TagModule.GetInitialSelection(player)
    menu.Visible=true
    blur.Visible=true
    selectCategory(category,id)
end
open.Activated:Connect(openMenu)
close.Activated:Connect(function()
    menu.Visible=false
    blur.Visible=false
    if warningRoot and warningRoot:IsA("GuiObject") then warningRoot.Visible=false; stopWarning() end
end)
equip.Activated:Connect(function()
    if not selectedId then return end
    -- The server is the authority on unlock state and warning messages.
    remote:FireServer(selectedId)
end)
remote.OnClientEvent:Connect(function(message)
    if menu.Visible then showWarning(message) end
end)
menu.Visible=false
-- Do not touch StatsMenu or initial StatBlur; Stats UI owns it outside this modal.
local refreshQueued=false
local function queueRefresh()
    if refreshQueued or not menu.Visible then return end
    refreshQueued=true
    task.delay(0.1,function()
        refreshQueued=false
        refresh()
    end)
end
local function bindData()
    -- Wait for replication without an unbounded WaitForChild warning.
    local start=os.clock()
    local warned=false
    local equipValue
    while player.Parent do
        equipValue=TagModule.GetEquippedValue(player)
        local ready=equipValue~=nil and player:GetAttribute("DataReady")==true
            and TagModule.IsProgressReady(player)
        if ready then break end
        if not warned and os.clock()-start>20 then
            warned=true
            warn("[TagUI] Total Statistics is not ready. Check StatsModule and DataSaveServer.")
        end
        task.wait(0.25)
    end
    if not player.Parent or not equipValue then return end
    print("[TagUI] TagData connected")
    equipValue:GetPropertyChangedSignal("Value"):Connect(refresh)
    player:GetAttributeChangedSignal("TagTestEquipped"):Connect(refresh)
    for _,value in ipairs(TagModule.GetProgressWatchValues(player)) do
        value:GetPropertyChangedSignal("Value"):Connect(queueRefresh)
    end
    if menu.Visible then
        local category,id=TagModule.GetInitialSelection(player)
        selectCategory(category,id)
    end
end
task.spawn(bindData)
print("[TagUI] v1.4 initialized (Total Statistics)")
