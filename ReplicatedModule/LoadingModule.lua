-- Training Evolution | LoadingModule v4 (single session + retained UI image cache)
-- ReplicatedStorage > Modules > LoadingModule (ModuleScript)
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local SoundService = game:GetService("SoundService")

local LoadingModule = {}
local sessionState -- assigned before any yield; never start two loading jobs
LoadingModule.Settings = {
	TestMode = true, -- true = skip explicit preload in Studio; false = real loading
	Workers = 4,
	Timeout = 120,
	Retries = 1,
	KeepUIImages = true, -- retain nearly transparent UI images for this session
	ImageReadyTimeout = 8, -- seconds to wait for IsLoaded after PreloadAsync
	CacheTransparency = 0.99,
	CacheDisplayOrder = 10000,
	MaxDetailedWarnings = 15,
	Include = {
		Interface = true,
		ModuleAssets = true,
		ExtraCodeAssets = true,
		PreviewModels = true,
		InterfaceSounds = true,
		WorldDecorations = false,
	},
}

-- Only modules whose published code was reviewed; never require every ModuleScript blindly.
LoadingModule.ModuleNames = {
	"EggModule", "PetModule", "RaceModule", "RebirthModule", "ShopModule",
	"TrailModule", "TrainerModule", "TransportModule", "UpgradeModule", "UpdateConfig",
}
-- IDs in local tables / functions or directly in LocalScripts and server configs.
-- The module snapshot below also covers IDs not exposed by returned module tables.
-- When moving an ID into an exported table, remove its old entry here if obsolete.
LoadingModule.CodeAssets = {
	AutoModesUI = {"136301470935154", "131850748669787", "98911228909481", "112787116198848", "111832755634593", "74278827181555"},
	DailyRewardUI = {"96634192024275", "131185548649789", "137678262683000", "114886882688620", "80474345501469", "70748168572506", "109460695683413"},
	EggUI = {"130954197767732", "120585005049586"},
	EnergyPopup = {"74509086636062"},
	RacePopup = {"123691959584167", "137014409758293", "84764867479981"},
	RebirthUI = {"91177636175681", "127648911912349", "108923555840576", "115091081917961", "74509086636062"},
	TapAnimation = {"74290770677014", "133148611212110", "132192949377893"},
	TrailUI = {"913376220"},
	TrainerUI = {"117035434388256", "105741165654536", "97563972013859", "106068703860201", "84934349596853", "84748246477718", "74509086636062", "123691959584167", "91670074635222", "73197884503844", "139561962294465", "104625083427194", "100104272754861", "96359633366140", "133756841733950", "106902968675278", "101363862301835", "125946369743403"},
	TreadmillUI = {"99507594373860", "99208116534485"},
	TransportViewportCarousel = {"507766666"},
	TrainerServer = {"507766388", "913376220"},
	RewardModule = {"123691959584167", "74509086636062", "137014409758293", "72201487270864", "106593575059620", "128046081280070", "112904883059437", "129654646355724", "85897444660228", "71954756599104", "82214780063112"},
	TreadmillModule = {"127918052787935", "85346007051576", "79005943884110", "96537683340864", "108017334410514"},
}
LoadingModule.ModuleSnapshot = {
	EggModule = {"108923555840576", "130949872633346", "119449745620088", "87304437246720", "114008009982153"},
	PetModule = {"110068474531651", "138685071877398", "119861133374536", "101924363440589", "135224810906388", "75167886958630", "102697177794915", "134126753275306", "74861826058535", "133072498300441", "106629708963597"},
	RaceModule = {"119690455649481", "108958723705716", "98155477704457", "85408735880315", "84127122511497", "80634958548140", "132992843832066", "122433413012673", "100510262721575", "99609767140625"},
	ShopModule = {"72931645765112", "111988324538451", "90642449616683", "101224774099593", "96014338468295", "130206347035457", "123451228200379", "100026343618067", "112235652483676", "86690693258798", "79885813969656", "124027859865924", "99219517475671", "73622299266956", "81605234487811", "94993803080554", "88821350180635", "98055215682398", "139954531126914", "139236025897762"},
	TrailModule = {"83651888385417", "90815160752499", "130606674129045", "91644446213802", "105234933061667", "129346516632269", "130513411629121", "107984855399889", "73158660699565", "84764867479981"},
	TrainerModule = {"84748246477718", "91670074635222", "84934349596853", "73197884503844", "97563972013859", "74509086636062", "106068703860201", "123691959584167", "117035434388256", "105741165654536", "139561962294465", "104625083427194", "100104272754861", "96359633366140"},
	TransportModule = {"87139458757578", "110310920691251", "88623548542839", "109917341068577", "78682759728641", "124941711393996", "70809158914076", "79799819605066", "132708099839732", "98481251877943", "113086680080388", "82741222960655"},
	UpgradeModule = {"135816242619104", "72491574027703", "101008238777302", "86011246645061", "81342077488409", "130498996568585", "74509086636062", "83147992622387", "92484530085697", "123691959584167", "120220589129413", "135052778438167", "84300616126953", "91670074635222", "75143354585621"},
}
LoadingModule.IncludeModuleSnapshot = true
LoadingModule.PreviewFolders = {"PetPreviewModels", "TrainerModels", "TransportModels", "SkinPreviewModels"}
LoadingModule.SoundFolders = {"RaceSound"}
-- Future explicit additions. Paths are relative to the indicated service.
LoadingModule.DecorationPaths = {
	-- {Root = "Workspace", Path = {"StoneAge1", "Decorations"}},
	-- {Root = "ReplicatedStorage", Path = {"DecorationModels"}},
}
LoadingModule.DecorationAssets = {
	-- "rbxassetid://123456789",
}

function LoadingModule.IsTestMode()
	return LoadingModule.Settings.TestMode and RunService:IsStudio()
end

local function normalize(value, allowBare)
	if type(value) ~= "string" then return nil end
	local id = value:match("^rbxassetid://(%d+)$")
	if not id and allowBare then id = value:match("^(%d+)$") end
	if not id and (value:match("^https?://www%.roblox%.com/asset/") or value:match("^https?://assetdelivery%.roblox%.com/v1/asset/")) then
		id = value:match("[?&]id=(%d+)")
	end
	if id then
		id = id:gsub("^0+", "")
		if id ~= "" then return "rbxassetid://" .. id end
		return nil
	end
	if value:match("^rbxasset://.+") or value:match("^rbxthumb://.+") or value:match("^https?://.+") then return value end
	return nil
end

-- Content types must survive collection: an ID alone does not tell Roblox
-- whether to fetch an image, a mesh, an animation, or a sound.
local ContentProperties = {
	{"ImageLabel", {Image = "Image"}},
	{"ImageButton", {Image = "Image", HoverImage = "Image", PressedImage = "Image"}},
	{"Decal", {Texture = "Image"}}, {"Texture", {Texture = "Image"}},
	{"MeshPart", {MeshId = "Mesh", TextureID = "Image"}},
	{"SpecialMesh", {MeshId = "Mesh", TextureId = "Image"}},
	{"ParticleEmitter", {Texture = "Image"}}, {"Beam", {Texture = "Image"}},
	{"Trail", {Texture = "Image"}}, {"Sound", {SoundId = "Sound"}},
	{"Animation", {AnimationId = "Animation"}}, {"VideoFrame", {Video = "Video"}},
	{"Shirt", {ShirtTemplate = "Shirt"}}, {"Pants", {PantsTemplate = "Pants"}},
	{"ShirtGraphic", {Graphic = "ShirtGraphic"}},
	{"Sky", {SkyboxBk = "Image", SkyboxDn = "Image", SkyboxFt = "Image", SkyboxLf = "Image", SkyboxRt = "Image", SkyboxUp = "Image", SunTextureId = "Image", MoonTextureId = "Image"}},
	{"AudioPlayer", {AssetId = "AudioPlayer"}},
}

-- The reviewed CodeAssets/ModuleSnapshot lists are images except these animations.
LoadingModule.AssetKinds = {
	["913376220"] = "Animation",
	["507766666"] = "Animation",
	["507766388"] = "Animation",
}

local function kindForId(id, defaultKind)
	local bare = id:match("^rbxassetid://(%d+)$")
	return LoadingModule.AssetKinds[id] or (bare and LoadingModule.AssetKinds[bare]) or defaultKind or "Image"
end

local function kindForKey(key, inherited)
	if type(key) ~= "string" then return inherited end
	local k = string.lower(key)
	if k:find("animation", 1, true) and (k:find("id", 1, true) or k == "animation") then return "Animation" end
	if k == "soundid" or k == "sound" or k == "soundids" then return "Sound" end
	if k == "meshid" or k == "meshids" then return "Mesh" end
	if k == "video" or k == "videoid" then return "Video" end
	return inherited
end

function LoadingModule.BuildList(raceGui, animationIds, state)
	local settings = LoadingModule.Settings
	local entries, byId = {}, {}
	local function add(value, source, allowBare, kind, typed)
		local id = normalize(value, allowBare)
		if not id then return end
		kind = typed and kind or kindForId(id, kind)
		local key = kind .. "|" .. id
		if not byId[key] then
			local entry = {Id = id, Kind = kind, Key = key, Sources = {}}
			byId[key] = entry
			table.insert(entries, entry)
		end
		byId[key].Sources[source] = true
	end
	local function sourceWarning(message)
		table.insert(state.SourceWarnings, message)
		warn("[LoadingModule] " .. message)
	end
	local scanned = {}
	local function scan(root, source)
		if not root or scanned[root] then return end
		scanned[root] = true
		local function read(item)
			if item:GetAttribute("TE_RuntimeLoading") then return end
			local parent = item.Parent
			while parent and parent ~= root do
				if parent:GetAttribute("TE_RuntimeLoading") then return end
				parent = parent.Parent
			end
			for _, rule in ipairs(ContentProperties) do
				if item:IsA(rule[1]) then
					for property, kind in pairs(rule[2]) do
						local ok, value = pcall(function() return item[property] end)
						if ok then add(value, source, false, kind, true) end
					end
				end
			end
			-- FontFace and SurfaceAppearance are managed by the engine; do not
			-- submit font family URLs or PBR texture packs as generic images.
		end
		read(root)
		for _, item in ipairs(root:GetDescendants()) do read(item) end
	end
	local function scanTable(value, source, seen, inheritedKind)
		if type(value) == "string" then
			if value:match("^rbxassetid://") or value:match("^rbxasset://") or value:match("^rbxthumb://") or value:match("^https?://www%.roblox%.com/asset/") then
				add(value, source, false, inheritedKind)
			end
		elseif type(value) == "table" and not seen[value] then
			seen[value] = true
			for key, child in pairs(value) do scanTable(child, source, seen, kindForKey(key, inheritedKind)) end
		end
	end
	-- Loading screen's own assets are always part of the list in real mode.
	for _, id in pairs(animationIds or {}) do add(id, "LoadingAnimation", false) end
	if settings.Include.Interface then
		scan(StarterGui, "StarterGui")
		scan(raceGui:FindFirstAncestorOfClass("PlayerGui") or raceGui, "PlayerGui")
	else
		local guiFolder = raceGui:FindFirstChild("GuiFolder")
		scan(guiFolder and guiFolder:FindFirstChild("LoadingFolder"), "LoadingFolder")
	end
	if settings.Include.ModuleAssets then
		local modules = ReplicatedStorage:FindFirstChild("Modules")
		for _, name in ipairs(LoadingModule.ModuleNames) do
			local module = modules and modules:FindFirstChild(name)
			if module and module:IsA("ModuleScript") then
				local ok, result = pcall(require, module)
				if ok then scanTable(result, name, {}) else sourceWarning("Module error: " .. name .. ": " .. tostring(result)) end
			else sourceWarning("Module missing: " .. name) end
			if LoadingModule.IncludeModuleSnapshot then
				for _, id in ipairs(LoadingModule.ModuleSnapshot[name] or {}) do add(id, name .. " (snapshot)", true) end
			end
		end
	end
	if settings.Include.ExtraCodeAssets then
		for name, ids in pairs(LoadingModule.CodeAssets) do
			for _, id in ipairs(ids) do add(id, name, true) end
		end
	end
	if settings.Include.PreviewModels then
		for _, name in ipairs(LoadingModule.PreviewFolders) do
			local root = ReplicatedStorage:FindFirstChild(name)
			if root then scan(root, name) else sourceWarning("Preview folder missing: " .. name) end
		end
	end
	if settings.Include.InterfaceSounds then
		for _, name in ipairs(LoadingModule.SoundFolders) do
			scan(SoundService:FindFirstChild(name), "SoundService." .. name)
		end
	end
	if settings.Include.WorldDecorations then
		for _, entry in ipairs(LoadingModule.DecorationPaths) do
			local root = game:GetService(entry.Root)
			for _, name in ipairs(entry.Path) do root = root and root:FindFirstChild(name) end
			if root then scan(root, entry.Root .. "." .. table.concat(entry.Path, ".")) else sourceWarning("Decoration path missing: " .. table.concat(entry.Path, ".")) end
		end
		for _, id in ipairs(LoadingModule.DecorationAssets) do add(id, "DecorationAssets", true) end
	end
	table.sort(entries, function(a, b)
		local function priority(e)
			if e.Sources.EggModule or e.Sources.EggUI or e.Sources.TapAnimation then return 0 end
			return 1
		end
		local pa, pb = priority(a), priority(b)
		if pa ~= pb then return pa < pb end
		return a.Key < b.Key
	end)
	return entries
end

-- Create one temporary object per in-flight request, not one per manifest entry.
-- Unparented proxies do not draw, play audio, or change the player's GUI.
local ProxyProperties = {
	Image = {"ImageLabel", "Image"},
	Mesh = {"SpecialMesh", "MeshId"},
	Sound = {"Sound", "SoundId"},
	Animation = {"Animation", "AnimationId"},
	Video = {"VideoFrame", "Video"},
	Shirt = {"Shirt", "ShirtTemplate"},
	Pants = {"Pants", "PantsTemplate"},
	ShirtGraphic = {"ShirtGraphic", "Graphic"},
	AudioPlayer = {"AudioPlayer", "AssetId"},
}

-- Keep actual UI images in an enabled, on-screen ScreenGui. Do not parent
-- this cache to HostLoadGame or RaceGui: they can be hidden or recreated.
local function isUIEntry(entry)
	if entry.Kind ~= "Image" then return false end
	for source in pairs(entry.Sources) do
		if source == "PlayerGui" or source == "StarterGui" or source == "LoadingFolder"
			or LoadingModule.CodeAssets[source] or source:match(" %(snapshot%)$") then
			return true
		end
		for _, name in ipairs(LoadingModule.ModuleNames) do
			if source == name then return true end
		end
	end
	return false
end

local function createImageCache(raceGui, pending)
	if not LoadingModule.Settings.KeepUIImages then return nil end
	local count = 0
	for _, entry in ipairs(pending) do
		if isUIEntry(entry) then
			count = count + 1
			entry.CacheSlot = count
		end
	end
	if count == 0 then return nil end
	local playerGui = assert(raceGui:FindFirstAncestorOfClass("PlayerGui"), "PlayerGui not found")
	local old = playerGui:FindFirstChild("TE_PreloadedImages")
	assert(not old, "TE_PreloadedImages already exists; refusing to replace a live image cache")
	local gui = Instance.new("ScreenGui")
	gui.Name = "TE_PreloadedImages"
	gui:SetAttribute("TE_RuntimeLoading", true)
	gui.ResetOnSpawn = false
	gui.Enabled = true
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = LoadingModule.Settings.CacheDisplayOrder
	gui.Parent = playerGui
	local columns = math.max(1, math.ceil(math.sqrt(count * 1.5)))
	local rows = math.ceil(count / columns)
	return {Gui = gui, PlayerGui = playerGui, Columns = columns, Rows = rows, Count = count}
end

local function attachImage(proxy, entry, cache)
	local slot = entry.CacheSlot - 1
	proxy.Name = "CachedImage_" .. tostring(entry.CacheSlot)
	proxy:SetAttribute("TE_RuntimeLoading", true)
	proxy.Size = UDim2.fromScale(1 / cache.Columns, 1 / cache.Rows)
	proxy.Position = UDim2.fromScale((slot % cache.Columns) / cache.Columns,
		math.floor(slot / cache.Columns) / cache.Rows)
	proxy.BackgroundTransparency = 1
	proxy.BorderSizePixel = 0
	proxy.ImageTransparency = math.clamp(LoadingModule.Settings.CacheTransparency, 0, 0.999)
	proxy.ScaleType = Enum.ScaleType.Fit
	proxy.Visible = true
	proxy.Active = false
	proxy.Interactable = false
	proxy.Selectable = false
	proxy.Parent = cache.Gui
end

local function preloadOne(entry, cache, state)
	local proxy
	local retained = cache ~= nil and entry.CacheSlot ~= nil
	local found, allSucceeded, lastFailure = false, true, nil
	local ok, err = pcall(function()
		local spec = assert(ProxyProperties[entry.Kind], "Unknown content kind: " .. tostring(entry.Kind))
		proxy = Instance.new(spec[1])
		if entry.Kind == "Mesh" then proxy.MeshType = Enum.MeshType.FileMesh end
		proxy[spec[2]] = entry.Id
		if retained then attachImage(proxy, entry, cache) end
		ContentProvider:PreloadAsync({proxy}, function(_, status)
			found = true
			if status ~= Enum.AssetFetchStatus.Success then
				allSucceeded = false
				lastFailure = tostring(status)
			end
		end)
		if retained and not state.Done then
			-- Success means fetched, not necessarily ready to display.
			local deadline = os.clock() + math.max(0, LoadingModule.Settings.ImageReadyTimeout)
			if found and not allSucceeded then deadline = math.min(deadline, os.clock() + 0.5) end
			while not proxy.IsLoaded and not state.Done and os.clock() < deadline do
				task.wait(0.05)
			end
		end
	end)
	local success, reason
	if not ok then
		success, reason = false, tostring(err)
	elseif retained then
		success = proxy.IsLoaded == true and not state.Done
		if not success then reason = lastFailure or "Image IsLoaded not confirmed" end
	elseif (found and allSucceeded) or (not found and entry.Kind == "Image" and proxy.IsLoaded) then
		success = true
	else
		success, reason = false, lastFailure or "No confirmed fetch callback"
	end
	if retained and success then
		state.ImagesReady = state.ImagesReady + 1
		-- Deliberately keep this image alive through menu changes and respawns.
	elseif proxy then
		proxy:Destroy()
	end
	return success, reason
end

-- Verify the actual live cache, not only the number of successful requests.
local function countLiveImages(cache)
	if not cache or cache.Gui.Parent ~= cache.PlayerGui then return 0 end
	local count = 0
	for _, image in ipairs(cache.Gui:GetChildren()) do
		if image:IsA("ImageLabel") and image.IsLoaded and image.Visible then
			count = count + 1
		end
	end
	return count
end

-- Returns live progress; only the loader writes to it. Never starts an asset request in test mode.
function LoadingModule.Start(raceGui, animationIds, preloadedIds)
	local state = {Total = 0, Loaded = 0, Failed = 0, Done = false, Listed = false, Skipped = false, Failures = {}, SourceWarnings = {}, Entries = {}, Error = nil, ImagesReady = 0, ImagesExpected = 0}
	if not RunService:IsClient() then
		state.Error, state.Done = "CLIENT_ONLY", true
		warn("[LoadingModule] Start must run on the client")
		return state
	end
	if sessionState then
		warn("[LoadingModule] Duplicate Start blocked; using existing session")
		return sessionState
	end
	sessionState = state
	local liveCache
	if LoadingModule.IsTestMode() then
		state.Skipped, state.Listed, state.Done = true, true, true
		print("[LoadingModule] TEST MODE: explicit preloading skipped")
		return state
	end
	task.spawn(function()
		local started = os.clock()
		local ok, entries = pcall(LoadingModule.BuildList, raceGui, animationIds, state)
		if state.Done then return end
		if not ok then
			state.Error = tostring(entries)
			state.Done = true
			warn("[LoadingModule] Manifest error:", entries)
			return
		end
		state.Entries = entries
		state.Total = #entries
		state.Listed = true
		local pending = {}
		for _, entry in ipairs(entries) do
			if entry.Kind == "Image" and preloadedIds and preloadedIds[entry.Id] then
				state.Loaded = state.Loaded + 1
				entry.Status = "Success"
			else table.insert(pending, entry) end
		end
		local cacheOk, cache = pcall(createImageCache, raceGui, pending)
		if not cacheOk then
			state.Error = "IMAGE_CACHE_ERROR"
			state.Done = true
			warn("[LoadingModule] Cache creation failed:", cache)
			return
		end
		liveCache = cache
		state.ImagesExpected = cache and cache.Count or 0
		print("[LoadingModule] UI images to retain:", state.ImagesExpected)
		print(string.format("[LoadingModule] Manifest: %d unique typed assets, %d already prepared", state.Total, state.Loaded))
		local function complete()
			if not state.Done and state.Loaded + state.Failed == state.Total then
				state.Done = true
				state.ImagesReady = countLiveImages(liveCache)
				print(string.format("[LoadingModule] Render-ready UI images retained: %d/%d", state.ImagesReady, state.ImagesExpected))
				if state.Failed > LoadingModule.Settings.MaxDetailedWarnings then
					warn("[LoadingModule] Additional failures not printed:", state.Failed - LoadingModule.Settings.MaxDetailedWarnings)
				end
				print(string.format("[LoadingModule] Finished: %d/%d loaded, %d failed, %.2fs", state.Loaded, state.Total, state.Failed, os.clock() - started))
			end
		end
		complete()
		local nextIndex = 0
		local function worker()
			while not state.Done do
				nextIndex = nextIndex + 1
				local entry = pending[nextIndex]
				if not entry then return end
				local success, reason
				for attempt = 1, 1 + math.max(0, math.floor(LoadingModule.Settings.Retries)) do
					if state.Done then return end
					success, reason = preloadOne(entry, cache, state)
					if success then break end
					if attempt <= LoadingModule.Settings.Retries then task.wait(0.25) end
				end
				if state.Done then return end
				if success then
					entry.Status = "Success"
					state.Loaded = state.Loaded + 1
				else
					entry.Status = "Failed"
					state.Failed = state.Failed + 1
					state.Failures[entry.Key] = reason or "Unknown failure"
					if state.Failed <= LoadingModule.Settings.MaxDetailedWarnings then
						local sources = {}
						for n in pairs(entry.Sources) do table.insert(sources, n) end
						table.sort(sources)
						warn("[LoadingModule] Failed:", entry.Kind, entry.Id, reason, table.concat(sources, ", "))
					end
				end
				complete()
			end
		end
		for _ = 1, math.min(#pending, math.max(1, math.floor(LoadingModule.Settings.Workers))) do task.spawn(worker) end
	end)
	task.delay(math.max(1, LoadingModule.Settings.Timeout), function()
		if state.Done then return end
		state.Done = true
		state.Error = "PRELOAD_TIMEOUT"
		for _, entry in ipairs(state.Entries) do
			if not entry.Status then
				entry.Status = "Failed"
				state.Failed = state.Failed + 1
				state.Failures[entry.Key] = "PRELOAD_TIMEOUT"
				if state.Failed <= LoadingModule.Settings.MaxDetailedWarnings then
					warn("[LoadingModule] Timeout:", entry.Kind, entry.Id)
				end
			end
		end
		state.ImagesReady = countLiveImages(liveCache)
		warn("[LoadingModule] Render-ready UI images retained:", state.ImagesReady, "/", state.ImagesExpected)
		warn("[LoadingModule] Timeout; continuing with", state.Loaded, "/", state.Total, "confirmed assets")
	end)
	return state
end

return LoadingModule
