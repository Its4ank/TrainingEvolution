-- SuperRebirthEffectsClient v1.6.1 - Awakening / Camera Fix
-- LocalScript: StarterGui > RaceGui > SuperRebirthEffectsClient
-- Compatible with v1.4.1 server: (userId, groundCenter, started, testMode, skinName).
-- Server owns movement, skin replacement, rewards and test mode.
local RS = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Tween = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")
local Http = game:GetService("HttpService")
local SR = require(RS.Modules.SuperRebirthModule)
local event = RS:WaitForChild("SuperRebirthEvent"):WaitForChild("PlaySuperRebirthEffect")
local me = Players.LocalPlayer
local WHITE = Color3.new(1,1,1)
local DEFAULT = {
	Radius = 3, HeadOffset = 1,
	RainEmitters = 20, RainStartRate = 8, RainPeakRate = 72,
	RainSpeed = 14, RainMinSize = 0.18, RainMaxSize = 0.78,
	RiseEmitters = 8, RisePeakRate = 26,
	Zoom = 9, Darkness = 0.17, FlashOpacity = 0.76, Shake = 0.10,
	MaxViewDistance = 150,
	Colors = {WHITE, Color3.fromRGB(102,255,140), Color3.fromRGB(80,175,255),
		Color3.fromRGB(190,100,255), Color3.fromRGB(255,209,75)},
	Sounds = {Circle="", Charge="", Burst="", Land=""},
}
-- All optional overrides live in SuperRebirthModule, not SkinsModule.
local configured = SR.Config.Effects or {}
local function setting(key)
	if configured[key] ~= nil then return configured[key] end
	return DEFAULT[key]
end
local radius = math.clamp(setting("Radius"),1.5,6)
local active = {}
local serial = Http:GenerateGUID(false)

-- SR swaps the entire Character, not just its appearance. The old Humanoid
-- is destroyed; the player's camera must follow the replacement Humanoid.
local cameraRecoverySerial = 0
local function attachPlayerCamera(character)
	if not character or me.Character ~= character or not character.Parent then return false end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local current = workspace.CurrentCamera
	if not humanoid or not current or humanoid.Health <= 0 then return false end
	if current.CameraSubject ~= humanoid then current.CameraSubject = humanoid end
	if current.CameraType ~= Enum.CameraType.Custom then
		current.CameraType = Enum.CameraType.Custom
	end
	return true
end
local function recoverPlayerCamera(character)
	cameraRecoverySerial += 1
	local ticket = cameraRecoverySerial
	-- Restore immediately and again briefly: Roblox's character/camera scripts
	-- may run after CharacterAdded, or the CurrentCamera may be replaced.
	attachPlayerCamera(character)
	task.spawn(function()
		for _, delaySeconds in ipairs({0.05, 0.10, 0.20, 0.35, 0.50}) do
			task.wait(delaySeconds)
			if ticket ~= cameraRecoverySerial or me.Character ~= character then return end
			attachPlayerCamera(character)
		end
	end)
end
local wasSRBusy = me:GetAttribute("SuperRebirthBusy") == true
local characterConnection = me.CharacterAdded:Connect(function(character)
	if wasSRBusy or me:GetAttribute("SuperRebirthBusy") == true or active[me.UserId] then
		recoverPlayerCamera(character)
	end
end)
local busyConnection = me:GetAttributeChangedSignal("SuperRebirthBusy"):Connect(function()
	local busyNow = me:GetAttribute("SuperRebirthBusy") == true
	if wasSRBusy and not busyNow then recoverPlayerCamera(me.Character) end
	wasSRBusy = busyNow
end)
local function clamp01(x) return math.clamp(x,0,1) end
local function mix(a,b,t) return a+(b-a)*t end
local function ease(t) t=clamp01(t); return t*t*(3-2*t) end
local function headOf(char)
	local h=char and char:FindFirstChild("Head")
	return h and h:IsA("BasePart") and h or nil
end
local function rootOf(char)
	local r=char and char:FindFirstChild("HumanoidRootPart")
	return r and r:IsA("BasePart") and r or nil
end
local function stageFor(player,testMode)
	if testMode then return math.max(1,tonumber(SR.Config.TestLocation) or 1) end
	return math.max(1,SR.GetCount(player))
end
local function newPart(parent,color)
	local p=Instance.new("Part")
	p.Name="EnergySegment"; p.Anchored=true; p.CanCollide=false; p.CanTouch=false
	p.CanQuery=false; p.CastShadow=false; p.Material=Enum.Material.Neon
	p.Color=color; p.Transparency=1; p.Size=Vector3.new(.1,.1,.1); p.Parent=parent
	return p
end
-- Preallocate geometry once. No part creation in the render loop.
local function line(parent,color,a,b,width,index)
	return {p=newPart(parent,color),a=a,b=b,width=width,index=index or 0}
end
local function drawLine(item,cf,scale,opacity)
	local a,b=cf:PointToWorldSpace(item.a*scale),cf:PointToWorldSpace(item.b*scale)
	local delta=b-a
	item.p.Size=Vector3.new(item.width,.035,math.max(.02,delta.Magnitude+.012))
	item.p.CFrame=CFrame.lookAt((a+b)*.5,b)
	item.p.Transparency=1-clamp01(opacity)
end
local function ring(parent,color,r,n,width,arc)
	local lines={}
	for i=0,n-1 do
		local a,b=2*math.pi*i/n,2*math.pi*(i+1)/n
		if not arc or i%12<9 then
			lines[#lines+1]=line(parent,color,Vector3.new(math.cos(a)*r,0,math.sin(a)*r),
				Vector3.new(math.cos(b)*r,0,math.sin(b)*r),width,i)
		end
	end
	return lines
end
local function runes(parent,color)
	local outer=ring(parent,color,radius*.98,40,.055)
	local inner=ring(parent,color,radius*.82,40,.035)
	local glyphs={}
	for i=0,11 do
		local a=i*math.pi/6
		local cf=CFrame.Angles(0,-a,0)*CFrame.new(radius*.90,0,0)
		local function pt(x,z) return cf:PointToWorldSpace(Vector3.new(x,0,z)*radius/3) end
		local function add(x,z,x2,z2) glyphs[#glyphs+1]=line(parent,color,pt(x,z),pt(x2,z2),.052,i) end
		if i%3==0 then add(-.12,-.16,.12,0); add(.12,0,-.12,.16); add(-.12,-.16,-.12,.16)
		elseif i%3==1 then add(-.12,-.16,.12,.16); add(-.12,.16,.12,-.16); add(0,-.18,0,.18)
		else add(-.12,-.15,.12,-.15); add(.12,-.15,0,.16); add(0,.16,-.12,-.15) end
	end
	return outer,inner,glyphs
end
local function emitter(parent,color,down)
	local e=Instance.new("ParticleEmitter")
	e.Name=down and "WhiteRain" or "RisingSparks"
	e.Texture="rbxasset://textures/particles/sparkles_main.dds"
	e.Color=ColorSequence.new(color); e.LightEmission=1; e.LightInfluence=0
	e.EmissionDirection=down and Enum.NormalId.Bottom or Enum.NormalId.Top
	e.SpreadAngle=Vector2.new(0,0); e.LockedToPart=false; e.VelocityInheritance=0
	e.Speed=down and NumberRange.new(setting("RainSpeed")) or NumberRange.new(4,7)
	e.Lifetime=down and NumberRange.new(.45) or NumberRange.new(.5,.8)
	e.Rotation=NumberRange.new(0,360); e.RotSpeed=NumberRange.new(-35,35)
	e.Size=NumberSequence.new(down and .2 or .12)
	e.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.15),NumberSequenceKeypoint.new(.75,.05),NumberSequenceKeypoint.new(1,1)})
	e.Rate=0; e.Enabled=false; e.Parent=parent
	return e
end
local function makeSources(carrier,count,r,down,color)
	local list={}
	local golden=math.pi*(3-math.sqrt(5))
	for i=1,count do
		local a=Instance.new("Attachment"); a.Parent=carrier
		local d=r*math.sqrt((i-.5)/count)
		a.Position=Vector3.new(math.cos(i*golden)*d,0,math.sin(i*golden)*d)
		list[i]=emitter(a,color,down)
	end
	return list
end
local function clearSources(list)
	for _,e in ipairs(list) do e.Enabled=false; e:Clear() end
end
local function playSound(parent,key,volume,looped)
	local id=(setting("Sounds") or {})[key]
	if type(id)=="number" and id>0 then id="rbxassetid://"..id end
	if type(id)~="string" or id=="" then return nil end
	if id:match("^%d+$") then id="rbxassetid://"..id end
	local s=Instance.new("Sound"); s.Name="SR_"..key; s.SoundId=id
	s.Volume=volume; s.Looped=looped==true; s.RollOffMaxDistance=70; s.Parent=parent
	s:Play(); return s
end
local function makeOverlay()
	local gui=Instance.new("ScreenGui"); gui.Name="SuperRebirthCinematic"
	gui.ResetOnSpawn=false; gui.IgnoreGuiInset=true; gui.DisplayOrder=1000
	gui.Parent=me:WaitForChild("PlayerGui")
	local flash=Instance.new("Frame"); flash.Name="Flash"; flash.Size=UDim2.fromScale(1,1)
	flash.BackgroundColor3=WHITE; flash.BackgroundTransparency=1; flash.BorderSizePixel=0
	flash.Active=false; flash.Parent=gui
	return gui,flash
end
local function notice(gui,color,stage,testMode,skinName)
	local box=Instance.new("Frame"); box.Name="RewardNotice"; box.AnchorPoint=Vector2.new(.5,.5)
	box.Position=UDim2.fromScale(.5,.23); box.Size=UDim2.fromScale(.82,.14)
	box.BackgroundTransparency=1; box.Parent=gui
	local function label(text,y,h,c,font)
		local l=Instance.new("TextLabel"); l.BackgroundTransparency=1; l.Size=UDim2.fromScale(1,h)
		l.Position=UDim2.fromScale(0,y); l.Text=text; l.TextColor3=c; l.TextStrokeTransparency=.4
		l.Font=font; l.TextScaled=true; l.TextTransparency=1; l.Parent=box
		Tween:Create(l,TweenInfo.new(.3),{TextTransparency=0}):Play()
		task.delay(2.2,function() if l.Parent then Tween:Create(l,TweenInfo.new(.5),{TextTransparency=1,TextStrokeTransparency=1}):Play() end end)
		return l
	end
	label(string.upper(SR.GetStageName(stage)),0,.62,color,Enum.Font.GothamBlack)
	local percent=math.floor((SR.Config.BonusPerRebirth or .25)*100+.5)
	label(testMode and (string.upper(skinName or "PREVIEW").."  |  TEST - NOT SAVED") or ("+"..percent.."% GLOBAL BOOST"),.66,.34,WHITE,Enum.Font.GothamBold)
	Debris:AddItem(gui,3)
end

local function play(userId,center,started,testMode,skinName)
	if active[userId] or typeof(center)~="Vector3" or type(started)~="number" then return end
	local target=Players:GetPlayerByUserId(userId)
	local own=userId==me.UserId
	local camera=workspace.CurrentCamera
	if not target or not camera or (not own and (camera.CFrame.Position-center).Magnitude>setting("MaxViewDistance")) then return end
	local original=target.Character
	if not original or workspace:GetServerTimeNow()-started>2.6 then return end
	local stage=stageFor(target,testMode)
	local colors=setting("Colors")
	local color=colors[stage] or colors[#colors] or WHITE
	local fx=Instance.new("Folder"); fx.Name="LocalSuperRebirth_Awakening"; fx.Parent=workspace
	local ritual=Instance.new("Folder"); ritual.Name="Ritual"; ritual.Parent=fx
	local carrier=newPart(ritual,WHITE); carrier.Name="RainCarrier"
	local groundCarrier=newPart(ritual,WHITE); groundCarrier.CFrame=CFrame.new(center)
	local soundCarrier=newPart(fx,WHITE); soundCarrier.CFrame=CFrame.new(center)
	local outer,inner,glyphs=runes(ritual,color)
	local orbitA=ring(ritual,color,1,36,.075,true)
	local orbitB=ring(ritual,WHITE,1,36,.055,true)
	local rain=makeSources(carrier,math.clamp(math.floor(setting("RainEmitters")),4,28),radius*.84,true,WHITE)
	local rising=makeSources(groundCarrier,math.clamp(math.floor(setting("RiseEmitters")),2,12),radius*.83,false,color)
	local light=Instance.new("PointLight"); light.Color=color; light.Range=radius*3; light.Brightness=0; light.Parent=groundCarrier
	local gui,flash,grade
	if own then
		gui,flash=makeOverlay()
		grade=Instance.new("ColorCorrectionEffect"); grade.Name="LocalSuperRebirthGrade"; grade.Parent=Lighting
	end
	local circleSound=playSound(soundCarrier,"Circle",.65,false)
	local chargeSound
	local boundName="SR_"..serial.."_"..userId
	local baseFov=camera.FieldOfView
	local phase="ritual"; local revealAt; local waveA,waveB,burst,burstLight
	local lastRate,lastSize,lastLife,lastRise=-1,-1,-1,-1
	local cleaned=false
	local lastShakeBase,lastShakeApplied
	local startedCharge=false
	local landed=false
	local function restoreCamera()
		if own and camera and camera.Parent then
			if lastShakeApplied and camera.CFrame==lastShakeApplied then camera.CFrame=lastShakeBase end
			camera.FieldOfView=baseFov
		end
		lastShakeBase,lastShakeApplied=nil,nil
	end
	local function cleanup(show)
		if cleaned then return end; cleaned=true
		Run:UnbindFromRenderStep(boundName)
		restoreCamera()
		if own then recoverPlayerCamera(me.Character) end
		if grade then grade:Destroy() end
		if fx.Parent then fx:Destroy() end
		if active[userId]==cleanup then active[userId]=nil end
		if gui then if show then notice(gui,color,stage,testMode,skinName) else gui:Destroy() end end
	end
	active[userId]=cleanup
	local function reveal(now,root)
		phase="reveal"; revealAt=now
		clearSources(rain); clearSources(rising); ritual:Destroy()
		if chargeSound then chargeSound:Stop() end
		soundCarrier.Position=root.Position
		playSound(soundCarrier,"Burst",.85,false)
		waveA=ring(fx,color,1,40,.085); waveB=ring(fx,WHITE,1,32,.045)
		local point=newPart(fx,WHITE); point.CFrame=CFrame.new(root.Position)
		burst=emitter(point,color,false); burst.SpreadAngle=Vector2.new(180,180)
		burst.Speed=NumberRange.new(9,17); burst.Lifetime=NumberRange.new(.25,.55)
		burst.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,.25),NumberSequenceKeypoint.new(1,0)})
		burst:Emit(85)
		burstLight=Instance.new("PointLight"); burstLight.Color=WHITE; burstLight.Range=18; burstLight.Brightness=4; burstLight.Parent=point
		if flash then
			flash.BackgroundTransparency=1-math.clamp(setting("FlashOpacity"),0,.9)
			Tween:Create(flash,TweenInfo.new(.22,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),{BackgroundTransparency=1}):Play()
		end
	end
	local function render()
		local now=workspace:GetServerTimeNow(); local t=now-started
		if target.Parent~=Players or not fx.Parent then cleanup(false); return end
		local char=target.Character; local head=headOf(char); local root=rootOf(char)
		if own and workspace.CurrentCamera~=camera then
			restoreCamera(); camera=workspace.CurrentCamera
			if camera then baseFov=camera.FieldOfView end
		end
		if phase=="ritual" and t>=2.8 and char and char~=original and root and head then
			if own then recoverPlayerCamera(char) end
			reveal(now,root)
		end
		if phase=="ritual" then
			if t>6.5 or (t>1 and target:GetAttribute("SuperRebirthBusy")==false) then cleanup(false); return end
			local intro=ease(t/.65); local power=ease((t-.8)/2.05); local squeeze=ease((t-2.65)/.65)
			local cf=CFrame.new(center)*CFrame.Angles(0,t*(.32+.38*power),0)
			for _,l in ipairs(outer) do drawLine(l,cf,mix(.68,1,intro),intro*.96) end
			for _,l in ipairs(inner) do drawLine(l,cf,mix(.68,1,intro),intro*.8) end
			for _,l in ipairs(glyphs) do drawLine(l,cf,1,ease((t-.10-l.index*.045)/.22)) end
			light.Brightness=mix(.25,2.1,power)*intro
			if t>=.8 then
				if not startedCharge then startedCharge=true; chargeSound=playSound(soundCarrier,"Charge",.35,true) end
				if chargeSound then chargeSound.Volume=mix(.25,.7,power); chargeSound.PlaybackSpeed=mix(.85,1.3,power) end
				local top=head and (head.Position.Y+head.Size.Y*.5) or center.Y+5+3*ease((t-.8)/1.45)
				local y=math.max(center.Y+1,top+setting("HeadOffset"))
				carrier.Position=Vector3.new(center.X,y,center.Z)
				local life=math.max(1,math.floor((y-center.Y)/setting("RainSpeed")*30))
				local rate=math.floor(mix(setting("RainStartRate"),setting("RainPeakRate"),power)+.5)
				local step=math.floor(power*16)
				local size=mix(setting("RainMinSize"),setting("RainMaxSize"),step/16)
				for _,e in ipairs(rain) do
					if life~=lastLife then e.Lifetime=NumberRange.new(life/30*.86,life/30) end
					if rate~=lastRate then e.Rate=rate end
					if step~=lastSize then e.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,size*.75),NumberSequenceKeypoint.new(.16,size),NumberSequenceKeypoint.new(.8,size*.9),NumberSequenceKeypoint.new(1,size*.25)}) end
					if not e.Enabled then e.Enabled=true end
				end
				local rrate=math.floor(mix(4,setting("RisePeakRate"),power)*(1-.7*squeeze))
				for _,e in ipairs(rising) do if rrate~=lastRise then e.Rate=rrate end; if not e.Enabled then e.Enabled=true end end
				lastRate,lastSize,lastLife,lastRise=rate,step,life,rrate
				local pos=root and root.Position or Vector3.new(center.X,top-2,center.Z)
				local rr=mix(radius*.76,radius*.26,squeeze)
				local spin=t*1.1+power*3.1
				local aCF=CFrame.new(pos+Vector3.new(0,.35,0))*CFrame.Angles(0,spin,0)*CFrame.Angles(.38,0,0)
				local bCF=CFrame.new(pos-Vector3.new(0,.35,0))*CFrame.Angles(0,-spin*1.2,0)*CFrame.Angles(-.5,0,0)
				local opacity=ease((t-.8)/.45)*(1-.15*squeeze)
				for _,l in ipairs(orbitA) do drawLine(l,aCF,rr,opacity) end
				for _,l in ipairs(orbitB) do drawLine(l,bCF,rr*.91,opacity*.85) end
			end
			if own then
				if camera then camera.FieldOfView=math.clamp(baseFov-setting("Zoom")*ease(t/2.5),35,110) end
				grade.Brightness=-setting("Darkness")*intro; grade.Contrast=.09*power; grade.Saturation=-.25*intro
			end
		else
			local elapsed=now-revealAt
			local a=clamp01(elapsed/.55)
			local b=clamp01((elapsed-.08)/.65)
			local waveCF=CFrame.new(center+Vector3.new(0,.12,0))
			for _,l in ipairs(waveA) do drawLine(l,waveCF,mix(radius*.8,radius*3.4,1-(1-a)^2),(.95*(1-a))) end
			for _,l in ipairs(waveB) do drawLine(l,waveCF,mix(radius*.6,radius*2.7,1-(1-b)^2),elapsed<.08 and 0 or .8*(1-b)) end
			burstLight.Brightness=4*(1-a)
			if own then
				grade.Brightness=-setting("Darkness")*(1-ease(elapsed/.7)); grade.Contrast=.09*(1-a); grade.Saturation=-.25*(1-a)
				if camera then
					camera.FieldOfView=math.clamp(baseFov-setting("Zoom")*(1-ease(elapsed/1.35)),35,110)
					-- Apply a small non-accumulating shake after the standard camera update.
					if camera.CameraType~=Enum.CameraType.Scriptable then
						if lastShakeApplied and camera.CFrame==lastShakeApplied then camera.CFrame=lastShakeBase end
						local hit=math.max(0,1-elapsed/.24)
						local landing=elapsed>=1.32 and math.max(0,1-(elapsed-1.32)/.22) or 0
						local strength=setting("Shake")*math.max(hit,landing*.65)
						lastShakeBase=camera.CFrame
						camera.CFrame=lastShakeBase*CFrame.new(math.sin(elapsed*93)*strength,math.cos(elapsed*79)*strength,0)
						lastShakeApplied=camera.CFrame
					end
				end
			end
			if elapsed>=1.4 and not landed then
				landed=true
				if root then soundCarrier.Position=root.Position end
				playSound(soundCarrier,"Land",.65,false)
			end
			if elapsed>=1.65 then
				-- Let an optional landing sound finish independently of visual cleanup.
				local land=soundCarrier:FindFirstChild("SR_Land")
				if land then soundCarrier.Parent=workspace; Debris:AddItem(soundCarrier,4) end
				cleanup(true)
			end
		end
	end
	Run:BindToRenderStep(boundName,Enum.RenderPriority.Camera.Value+2,function()
		local ok,err=xpcall(render,debug.traceback)
		if not ok then warn("[SuperRebirthEffectsClient]",err); cleanup(false) end
	end)
end

event.OnClientEvent:Connect(play)
script.Destroying:Connect(function()
	local callbacks={}; for _,stop in pairs(active) do callbacks[#callbacks+1]=stop end
	for _,stop in ipairs(callbacks) do stop(false) end
	characterConnection:Disconnect()
	busyConnection:Disconnect()
	cameraRecoverySerial += 1
end)
print("[SuperRebirthEffectsClient] v1.4 Awakening - Camera Fix loaded")
