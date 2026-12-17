local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local SSS=game:GetService("ServerScriptService")
local TweenService=game:GetService("TweenService")
local SR=require(RS.Modules.SuperRebirthModule)
local SkinService=require(SSS.Modules.SkinServiceModule)
local function ensure(parent,class,name)
	local x=parent:FindFirstChild(name)
	if not x then x=Instance.new(class); x.Name=name; x.Parent=parent end
	assert(x:IsA(class),name.." has wrong class")
	return x
end
local folder=ensure(RS,"Folder","SuperRebirthEvent")
local request=ensure(folder,"RemoteEvent","RequestSuperRebirth")
local result=ensure(folder,"RemoteEvent","SuperRebirthResult")
local effect=ensure(folder,"RemoteEvent","PlaySuperRebirthEffect")
local busy,last={},{}
local function reply(p,ok,code) if p.Parent==Players then result:FireClient(p,ok,code) end end
local function canStart(p)
	if p:GetAttribute("DataReady")~=true or p:GetAttribute("SkinState")~="Ready" then return false,"NOT_READY" end
	if p:GetAttribute("ProfileSaveInProgress") then return false,"PLEASE_WAIT" end
	if p:GetAttribute("StoneTreadmillRunning") or p:GetAttribute("StoneTreadmillHeld") and p:GetAttribute("StoneTreadmillHeld")~=0 then return false,"LEAVE_TREADMILL" end
	local current=p:FindFirstChild("CurrentTreadmill")
	if current and current.Value~=0 then return false,"LEAVE_TREADMILL" end
	local race=p:FindFirstChild("InRace")
	if race and race.Value then return false,"LEAVE_RACE" end
	local root=p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	local h=p.Character and p.Character:FindFirstChildOfClass("Humanoid")
	if not root or root.Anchored or not h or h.Health<=0 then return false,"NO_CHARACTER" end
	return true
end
request.OnServerEvent:Connect(function(p)
	if busy[p] or os.clock()-(last[p] or -math.huge)<2 then reply(p,false,"PLEASE_WAIT"); return end
	last[p]=os.clock(); busy[p]=true
	local lockedRoot,oldAnchor, committed, startCF
	local mode=SR.GetTestMode()
	local testMode=mode==1 -- Only animation preview is temporary.
	local previewSwapped=false
	local ok,err=xpcall(function()
		local allowed,why=canStart(p); if not allowed then reply(p,false,why); return end
		local progress=SR.GetProgress(p)
		if mode==0 and not progress.Ready then reply(p,false,progress.Configured and "REQUIREMENTS" or "NOT_CONFIGURED"); return end
		local location=SR.GetTargetLocation(p)
		if not location then reply(p,false,"NOT_CONFIGURED"); return end
		local skin=SR.GetRewardSkin(p,location)
		if not skin then reply(p,false,"SKIN_MISSING"); return end
		if not testMode and location.NextSpawnName then
			local spawn=workspace:FindFirstChild(location.NextSpawnName,true)
			if not spawn or not spawn:IsA("BasePart") then reply(p,false,"NEXT_SPAWN_MISSING"); return end
		end
		if type(SkinService.RespawnEquipped)~="function" or (testMode and type(SkinService.PreviewSuperRebirthSkin)~="function") then
			reply(p,false,"SKIN_SERVICE_MISSING"); return
		end
		if not testMode and not require(RS.Modules.SkinsModule).IsUnlocked(skin.Id,skin.Choice,SR.GetCount(p)+1) then
			reply(p,false,"SKIN_MISSING"); return
		end
		-- Validate reward template before any permanent mutation.
		local template=require(RS.Modules.SkinsModule).GetTemplate(skin.Id)
		assert(template:FindFirstChildOfClass("Humanoid") and template:FindFirstChild("HumanoidRootPart") and template:FindFirstChild("Head"),"Invalid reward skin")
		lockedRoot=p.Character.HumanoidRootPart; oldAnchor=lockedRoot.Anchored
		startCF=lockedRoot.CFrame
		local params=RaycastParams.new(); params.FilterType=Enum.RaycastFilterType.Exclude; params.FilterDescendantsInstances={p.Character}
		local ground=workspace:Raycast(startCF.Position,Vector3.new(0,-20,0),params)
		if not ground then reply(p,false,"STAND_ON_GROUND"); return end
		p:SetAttribute("SuperRebirthBusy",true)
		-- No automatic movement may enter race/training while the ritual is running.
		p:SetAttribute("AutomaticMode", "None")
		lockedRoot.Anchored=true; lockedRoot.AssemblyLinearVelocity=Vector3.zero
		-- The server transaction re-checks progress, applies and saves before any FX.
		if not testMode then
			local commit=SSS:FindFirstChild("CommitSuperRebirthFunction")
			if not commit or not commit:IsA("BindableFunction") then reply(p,false,"SAVE_HOOK_MISSING"); return end
			local accepted,reason=commit:Invoke(p,SR.GetCount(p))
			if not accepted then reply(p,false,reason); return end
			committed=true
			p:SetAttribute("SuperRebirthResetSerial", SR.GetCount(p))
		end
		if p.Parent~=Players then return end
		if not lockedRoot.Parent then error("Character changed after commit") end
		reply(p,true,testMode and "TEST_SUCCESS" or (mode==2 and "FULL_TEST_SUCCESS" or "SUCCESS"))
		effect:FireAllClients(p.UserId,ground.Position+Vector3.new(0,0.06,0),workspace:GetServerTimeNow(),testMode,skin.Name)
		task.wait(0.8)
		if not lockedRoot.Parent then error("Character changed during ritual") end
		local up=TweenService:Create(lockedRoot,TweenInfo.new(1.45,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut),{CFrame=startCF+Vector3.new(0,3,0)})
		up:Play(); task.wait(2.6)
		if p.Parent~=Players then return end
		local changed,reason2
		if testMode then
			changed,reason2=SkinService.PreviewSuperRebirthSkin(p,skin.Id,startCF+Vector3.new(0,3,0),true)
			previewSwapped=changed==true
		else
			changed,reason2=SkinService.RespawnEquipped(p,startCF+Vector3.new(0,3,0),true)
		end
		if not changed then error(reason2 or "Skin swap failed") end
		lockedRoot=p.Character:FindFirstChild("HumanoidRootPart"); oldAnchor=false
		local down=TweenService:Create(lockedRoot,TweenInfo.new(1.4,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut),{CFrame=startCF})
		down:Play(); task.wait(1.5)
		if testMode then
			-- Keep the reward appearance visible briefly; never change persistent equipment.
			task.wait(math.clamp(tonumber(SR.Config.TestSkinHoldSeconds) or 2,0,10))
			if p.Parent~=Players then return end
			local restored,restoreReason=SkinService.RespawnEquipped(p,startCF,true)
			if not restored then error(restoreReason or "Preview restore failed") end
			previewSwapped=false
			lockedRoot=p.Character:FindFirstChild("HumanoidRootPart"); oldAnchor=false
			return
		end
		local name=location.NextSpawnName
		if name then
			local spawn=workspace:FindFirstChild(name,true)
			if spawn and spawn:IsA("BasePart") then lockedRoot.CFrame=spawn.CFrame+Vector3.new(0,4,0) end
		end
	end,debug.traceback)
	if previewSwapped and p.Parent==Players then
		local called,restored=pcall(SkinService.RespawnEquipped,p,startCF,false)
		if not called or not restored then
			warn("[SuperRebirth] Preview restore failed; rejoin to restore saved appearance")
			local root=p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			if root then root.Anchored=false end
		end
	end
	if lockedRoot and lockedRoot.Parent then lockedRoot.Anchored=oldAnchor==true end
	if p.Parent==Players then
		p:SetAttribute("SuperRebirthBusy",false)
		if not ok then
			warn("[SuperRebirth]",p.Name,err)
			if committed then
				-- Data is already durable: never grant a second reward on FX error.
				pcall(SkinService.RespawnEquipped,p,startCF,false)
				reply(p,true,"SAVED_FX_ERROR")
			else reply(p,false,"SERVER_ERROR") end
		end
	end
	busy[p]=nil
end)
Players.PlayerRemoving:Connect(function(p) busy[p]=nil; last[p]=nil end)
