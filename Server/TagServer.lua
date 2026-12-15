-- TagServer v1.4 | ServerScriptService > TagServer (Script)
local Players=game:GetService("Players")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local TagModule=require(ReplicatedStorage.Modules:WaitForChild("TagModule"))
assert(TagModule.Version=="1.4" and type(TagModule.IsProgressReady)=="function", "[TagServer] Install TagModule v1.4 (not TagModule1)")
local folder=ReplicatedStorage:FindFirstChild("TagEvent") or Instance.new("Folder")
folder.Name="TagEvent"
folder.Parent=ReplicatedStorage
local remote=folder:FindFirstChild("ToggleEquip") or Instance.new("RemoteEvent")
remote.Name="ToggleEquip"
remote.Parent=folder
local sessions={}
local waitingForStats={}
local lastRequest={}
local BILLBOARD="EquippedTagBillboard"

local function render(player)
    local char=player.Character
    if not char then return end
    local head=char:FindFirstChild("Head")
    if not head or not head:IsA("BasePart") then return end
    local old=head:FindFirstChild(BILLBOARD)
    local tag=TagModule.GetEquippedTag(player)
    if old then old:Destroy() end
    if not tag then return end
    local b=Instance.new("BillboardGui")
    b.Name=BILLBOARD
    b.Adornee=head
    b.Size=TagModule.Settings.BillboardSize
    b.StudsOffsetWorldSpace=TagModule.Settings.BillboardOffset
    b.MaxDistance=TagModule.Settings.MaxDistance
    b.AlwaysOnTop=true
    b.LightInfluence=0
    local glow=Instance.new("TextLabel")
    glow.Name="Glow"
    glow.BackgroundTransparency=1
    glow.Size=UDim2.fromScale(1,1)
    glow.Font=Enum.Font.GothamBold
    glow.Text=tag.Name
    glow.TextSize=TagModule.Settings.TextSize
    glow.TextColor3=tag.RarityData.Glow
    glow.TextTransparency=0.25
    glow.TextStrokeTransparency=1
    glow.Parent=b
    local stroke=Instance.new("UIStroke")
    stroke.Color=tag.RarityData.Glow
    stroke.Thickness=3
    stroke.Transparency=0.5
    stroke.Parent=glow
    local label=glow:Clone()
    label.Name="Title"
    label:FindFirstChildOfClass("UIStroke"):Destroy()
    label.TextColor3=tag.RarityData.Color
    label.TextTransparency=0
    label.TextStrokeColor3=Color3.fromRGB(20,20,20)
    label.TextStrokeTransparency=0.35
    label.ZIndex=2
    label.Parent=b
    b.Parent=head
end
local function attach(player)
    if sessions[player] or player:GetAttribute("DataReady")~=true then return end
    -- DataReady means the profile has finished loading. Setup is idempotent:
    -- existing saved values stay intact, missing values are created on the server.
    if not TagModule.SetupPlayer(player) then
        warn("[TagServer] PlayerData missing after DataReady",player.Name)
        return
    end
    local equipped=TagModule.GetEquippedValue(player)
    if not equipped then warn("[TagServer] TagData setup failed for",player.Name); return end
    -- DataSaveServer starts StatsModule tracking before publishing DataReady.
    if not TagModule.IsProgressReady(player) then
        if waitingForStats[player] then return end
        waitingForStats[player]=true
        task.spawn(function()
            local started=os.clock()
            local warned=false
            while player.Parent==Players and player:GetAttribute("DataReady")==true and not TagModule.IsProgressReady(player) do
                if not warned and os.clock()-started>10 then
                    warned=true
                    warn("[TagServer] StatsHistory is not ready; check StatsModule.StartTracking in DataSaveServer",player.Name)
                end
                task.wait(0.25)
            end
            waitingForStats[player]=nil
            if player.Parent==Players and player:GetAttribute("DataReady")==true then attach(player) end
        end)
        return
    end
    print("[TagServer] TagData ready for",player.Name,"Energy:",TagModule.GetProgress(player,"Energy"),"Money:",TagModule.GetProgress(player,"Money"),"Distance:",TagModule.GetProgress(player,"Race"))
    local conns={}
    sessions[player]=conns
    local function connect(signal,fn) table.insert(conns,signal:Connect(fn)) end
    local function validate()
        if equipped.Value~="" and not TagModule.IsUnlocked(player,equipped.Value,true) then equipped.Value="" end
        render(player)
    end
    connect(equipped:GetPropertyChangedSignal("Value"),validate)
    connect(player:GetAttributeChangedSignal("TagTestEquipped"),function() render(player) end)
    -- Refresh on downward progress changes only when the equipped tag becomes invalid.
    for _,v in ipairs(TagModule.GetProgressWatchValues(player)) do
        connect(v:GetPropertyChangedSignal("Value"),function()
            if equipped.Value~="" and not TagModule.IsUnlocked(player,equipped.Value,true) then validate() end
        end)
    end
    local function characterAdded(char)
        task.spawn(function()
            local head=char:WaitForChild("Head",10)
            if head and player.Character==char then render(player) end
        end)
        connect(char.ChildAdded,function(child)
            if child.Name=="Head" and player.Character==char then render(player) end
        end)
    end
    connect(player.CharacterAdded,characterAdded)
    if player.Character then characterAdded(player.Character) end
    validate()
end
local pending={}
local function watch(player)
    if pending[player] or sessions[player] then return end
    if player:GetAttribute("DataReady")==true then attach(player); return end
    pending[player]=player:GetAttributeChangedSignal("DataReady"):Connect(function()
        if player:GetAttribute("DataReady")==true then
            pending[player]:Disconnect(); pending[player]=nil
            attach(player)
        end
    end)
    if player:GetAttribute("DataReady")==true and pending[player] then
        pending[player]:Disconnect(); pending[player]=nil; attach(player)
    end
end
Players.PlayerAdded:Connect(watch)
for _,player in ipairs(Players:GetPlayers()) do watch(player) end
Players.PlayerRemoving:Connect(function(player)
    if pending[player] then pending[player]:Disconnect(); pending[player]=nil end
    for _,c in ipairs(sessions[player] or {}) do c:Disconnect() end
    sessions[player]=nil
    lastRequest[player]=nil
end)
remote.OnServerEvent:Connect(function(player,id)
    if type(id)~="string" or #id>40 then return end
    local now=os.clock()
    if now-(lastRequest[player] or -math.huge)<0.15 then return end
    lastRequest[player]=now
    if not sessions[player] then
        remote:FireClient(player,TagModule.Warning.NotReady)
        return
    end
    local success,message=TagModule.ToggleEquip(player,id)
    if not success then remote:FireClient(player,message or TagModule.Warning.NotReady) end
end)
print("[TagServer] v1.4 initialized (Total Statistics)")
