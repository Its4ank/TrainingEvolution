-- Training Evolution | DonateEggEffects v1.1
-- Client-only visual animation. Purchases, pet rewards and saving are NOT handled here.

local TweenService = game:GetService("TweenService")

local DonateEggEffects = {}

local PINK = Color3.fromRGB(255, 65, 205)
local LIGHT_PINK = Color3.fromRGB(255, 190, 245)
local WHITE_PINK = Color3.fromRGB(255, 240, 253)

local activeGlow = setmetatable({}, {__mode = "k"})

local CRACK_RAYS = {
	{0.24, 0.37, 0.18, -35},
	{0.71, 0.32, 0.17, 35},
	{0.35, 0.54, 0.19, 145},
	{0.67, 0.55, 0.19, -35},
	{0.20, 0.70, 0.18, 25},
	{0.78, 0.70, 0.18, 155},
	{0.46, 0.76, 0.20, 115},
	{0.56, 0.39, 0.16, 65},
	{0.31, 0.23, 0.17, -60},
	{0.73, 0.83, 0.16, 55},
}

-- X/Y are offsets in parent-relative scale; rotation is in degrees.
local FRAGMENT_DIRECTIONS = {
	[1] = { 0.00,  1.65, -130},
	[2] = { 0.00, -1.10,  235},
	[3] = { 1.85,  0.12,  165},
	[4] = {-1.85,  0.12, -165},
	[5] = { 1.40, -1.30,  205},
	[6] = {-1.40, -1.30, -205},
}

local function timing(durationFunction, seconds, minimum)
	local value = seconds
	if type(durationFunction) == "function" then
		local ok, scaled = pcall(durationFunction, seconds)
		if ok and type(scaled) == "number" then
			value = scaled
		end
	end
	return math.max(minimum or 0.065, value)
end

local function tween(object, duration, target, easing, direction)
	local animation = TweenService:Create(
		object,
		TweenInfo.new(
			duration,
			easing or Enum.EasingStyle.Quad,
			direction or Enum.EasingDirection.Out
		),
		target
	)
	animation:Play()
	return animation
end

local function waitTween(object, duration, target, easing, direction)
	local animation = tween(object, duration, target, easing, direction)
	animation.Completed:Wait()
end

local function scaleUDim2(size, multiplier)
	return UDim2.new(
		size.X.Scale * multiplier, size.X.Offset * multiplier,
		size.Y.Scale * multiplier, size.Y.Offset * multiplier
	)
end

local function removeFX(egg, name)
	local item = egg:FindFirstChild(name)
	if item then
		item:Destroy()
	end
end

function DonateEggEffects.Clear(egg)
	if not egg then return end

	local glow = activeGlow[egg]
	if glow then
		for _, animation in ipairs(glow.Tweens) do
			animation:Cancel()
		end
		if glow.Layer then
			glow.Layer:Destroy()
		end
		activeGlow[egg] = nil
	end

	removeFX(egg, "DonateCrackFX")
	removeFX(egg, "DonateShockwave")
	removeFX(egg, "DonatePinkFlash")
end

local function createRay(layer, data, index, intensity, state)
	local function line(color, thickness, initialTransparency)
		local part = Instance.new("Frame")
		part.Name = "PinkCrackRay"
		part.BorderSizePixel = 0
		part.BackgroundColor3 = color
		part.BackgroundTransparency = initialTransparency
		part.AnchorPoint = Vector2.new(0, 0.5)
		part.Position = UDim2.fromScale(data[1], data[2])
		part.Size = UDim2.fromScale(data[3], thickness)
		part.Rotation = data[4]
		part.ZIndex = layer.ZIndex + 1
		part.Parent = layer

		local gradient = Instance.new("UIGradient")
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.85),
			NumberSequenceKeypoint.new(0.3, 0.35),
			NumberSequenceKeypoint.new(0.65, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		gradient.Parent = part
		return part
	end

	local outer = line(PINK, 0.024, 0.84)
	local inner = line(LIGHT_PINK, 0.006, 0.70)
	local duration = 0.33 + (index % 3) * 0.065
	local pulseInfo = TweenInfo.new(
		duration,
		Enum.EasingStyle.Sine,
		Enum.EasingDirection.InOut,
		-1,
		true,
		index * 0.03
	)

	local outerTween = TweenService:Create(outer, pulseInfo, {
		BackgroundTransparency = math.clamp(0.82 - 0.38 * intensity, 0.25, 1)
	})
	local innerTween = TweenService:Create(inner, pulseInfo, {
		BackgroundTransparency = math.clamp(0.65 - 0.48 * intensity, 0.12, 1)
	})
	outerTween:Play()
	innerTween:Play()
	table.insert(state.Tweens, outerTween)
	table.insert(state.Tweens, innerTween)
end

function DonateEggEffects.ShowCrackGlow(objects, stage)
	local egg = objects.Egg
	DonateEggEffects.Clear(egg)
	if stage < 2 then return end

	local layer = Instance.new("Frame")
	layer.Name = "DonateCrackFX"
	layer.BackgroundTransparency = 1
	layer.BorderSizePixel = 0
	layer.Size = UDim2.fromScale(1, 1)
	layer.ClipsDescendants = false
	layer.ZIndex = egg.ZIndex + 2
	layer.Parent = egg

	local state = {Layer = layer, Tweens = {}}
	activeGlow[egg] = state

	local amount = (stage == 2 and 3) or (stage == 3 and 7) or #CRACK_RAYS
	local intensity = (stage == 2 and 0.35) or (stage == 3 and 0.7) or 1
	for index = 1, amount do
		createRay(layer, CRACK_RAYS[index], index, intensity, state)
	end
end

function DonateEggEffects.PlayStage(eggObjects, stage, image, durationFunction)
	local swings = ({2, 3, 4, 5})[stage] or 2
	local angle = ({8, 12, 18, 25})[stage] or 8
	local sideways = ({8, 13, 19, 27})[stage] or 8
	local step = timing(durationFunction, ({0.17, 0.16, 0.145, 0.13})[stage] or 0.16, 0.105)

	local finished = 0
	for _, objects in ipairs(eggObjects) do
		task.spawn(function()
			local ok, err = pcall(function()
				local egg = objects.Egg
				local startPosition = egg.Position
				egg.Rotation = 0
				egg.Visible = true
				egg.ImageTransparency = 0
				if image and image ~= "" then
					egg.Image = image
				end

				DonateEggEffects.ShowCrackGlow(objects, stage)

				for swing = 1, swings do
					local direction = (swing % 2 == 1) and 1 or -1
					local jump = (stage >= 3) and -math.floor(sideways * 0.35) or -2

					waitTween(egg, step, {
						Position = startPosition + UDim2.fromOffset(direction * sideways, jump),
						Rotation = direction * angle,
					}, Enum.EasingStyle.Quad)

					waitTween(egg, step, {
						Position = startPosition,
						Rotation = 0,
					}, Enum.EasingStyle.Back)
				end
			end)

			if not ok then
				warn("[DonateEggEffects] Stage failed:", stage, err)
			end
			finished += 1
		end)
	end

	while finished < #eggObjects do
		task.wait()
	end

	if stage == 4 then
		task.wait(timing(durationFunction, 0.17, 0.10))
	end
end

local function shockwave(egg, durationFunction)
	local circle = Instance.new("Frame")
	circle.Name = "DonateShockwave"
	circle.BackgroundTransparency = 1
	circle.BorderSizePixel = 0
	circle.AnchorPoint = Vector2.new(0.5, 0.5)
	circle.Position = UDim2.fromScale(0.5, 0.5)
	circle.Size = UDim2.fromScale(0.15, 0.15)
	circle.ZIndex = egg.ZIndex + 9
	circle.Parent = egg

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = circle

	local outline = Instance.new("UIStroke")
	outline.Color = PINK
	outline.Thickness = 7
	outline.Transparency = 0.08
	outline.Parent = circle

	local duration = timing(durationFunction, 0.72, 0.38)
	tween(circle, duration, {Size = UDim2.fromScale(2.4, 2.4)})
	tween(outline, duration, {Thickness = 1, Transparency = 1})
	task.delay(duration + 0.1, function()
		if circle.Parent then circle:Destroy() end
	end)
end

local function flash(egg, durationFunction)
	local light = Instance.new("Frame")
	light.Name = "DonatePinkFlash"
	light.BackgroundColor3 = WHITE_PINK
	light.BackgroundTransparency = 1
	light.BorderSizePixel = 0
	light.AnchorPoint = Vector2.new(0.5, 0.5)
	light.Position = UDim2.fromScale(0.5, 0.5)
	light.Size = UDim2.fromScale(1.3, 1.3)
	light.ZIndex = egg.ZIndex + 10
	light.Parent = egg

	waitTween(light, timing(durationFunction, 0.10, 0.075), {
		BackgroundTransparency = 0.12,
	})
	waitTween(light, timing(durationFunction, 0.42, 0.24), {
		BackgroundTransparency = 1,
	})
	light:Destroy()
end

-- The pet ViewportFrame is a sibling of Egg1/Egg2/Egg3.
-- Animate the viewport from the center of the egg toward its original slot.
local function revealFromEgg(objects, result, revealPet, durationFunction)
	local viewport = objects.Viewport
	if not viewport or not viewport:IsA("ViewportFrame") then
		revealPet(objects, result)
		warn("[DonateEggEffects] Viewport missing or wrong type for", result.PetName)
		return
	end

	local originalPosition = viewport.Position
	local originalSize = viewport.Size
	local originalAnchor = viewport.AnchorPoint
	local originalZ = viewport.ZIndex
	local originalBg = viewport.BackgroundTransparency
	local originalImageTransparency = viewport.ImageTransparency

	local targetCenterAbs = viewport.AbsolutePosition + viewport.AbsoluteSize / 2
	local eggCenterAbs = objects.Egg.AbsolutePosition + objects.Egg.AbsoluteSize / 2
	local viewportParent = viewport.Parent
	local parentPosition = viewportParent:IsA("GuiObject") and viewportParent.AbsolutePosition or Vector2.zero
	local destinationCenter = targetCenterAbs - parentPosition
	local startCenter = eggCenterAbs - parentPosition

	-- Keep it invisible while the model/camera are constructed.
	viewport.ImageTransparency = 1
	viewport.BackgroundTransparency = 1
	revealPet(objects, result)

	viewport.AnchorPoint = Vector2.new(0.5, 0.5)
	viewport.Position = UDim2.fromOffset(startCenter.X, startCenter.Y)
	viewport.Size = scaleUDim2(originalSize, 0.18)
	viewport.ZIndex = math.max(originalZ, objects.Egg.ZIndex + 12)
	viewport.Visible = true

	waitTween(viewport, timing(durationFunction, 0.56, 0.36), {
		Position = UDim2.fromOffset(destinationCenter.X, destinationCenter.Y),
		Size = originalSize,
		ImageTransparency = 0,
	}, Enum.EasingStyle.Back)

	viewport.AnchorPoint = originalAnchor
	viewport.Position = originalPosition
	viewport.Size = originalSize
	viewport.ImageTransparency = originalImageTransparency
	viewport.BackgroundTransparency = originalBg
	viewport.ZIndex = originalZ
end

function DonateEggEffects.BreakOne(objects, result, revealPet, resetFragments, durationFunction)
	local egg = objects.Egg
	local dub = objects.Dub
	if not egg or not dub then
		error("Egg / EggDub missing in hatch host")
	end

	DonateEggEffects.Clear(egg)
	egg.ClipsDescendants = false
	dub.ClipsDescendants = false

	-- A short final impact before the shell gives way.
	local originalSize = egg.Size
	waitTween(egg, timing(durationFunction, 0.15, 0.09), {
		Size = scaleUDim2(originalSize, 1.10),
		Rotation = -6,
	}, Enum.EasingStyle.Back)
	egg.Size = originalSize
	egg.Rotation = 0

	resetFragments(objects)
	egg.ImageTransparency = 1
	dub.Visible = true
	if dub:IsA("ImageLabel") or dub:IsA("ImageButton") then
		dub.ImageTransparency = 0
	end

	shockwave(egg, durationFunction)
	task.spawn(function()
		local ok, err = pcall(flash, egg, durationFunction)
		if not ok then warn("[DonateEggEffects] Flash failed:", err) end
	end)

	local totalFragments = 0
	for index = 1, 6 do
		local fragment = objects.Fragments[index]
		local direction = FRAGMENT_DIRECTIONS[index]
		if fragment then
			totalFragments += 1
			fragment.Visible = true
			local goal = {
				Position = fragment.Position + UDim2.fromScale(direction[1], direction[2]),
				Rotation = fragment.Rotation + direction[3],
			}
			if fragment:IsA("ImageLabel") or fragment:IsA("ImageButton") then
				goal.ImageTransparency = 1
			end
			tween(fragment, timing(durationFunction, 0.85, 0.54), goal, Enum.EasingStyle.Quart)
		else
			warn("[DonateEggEffects] Missing Fragment" .. index, egg:GetFullName())
		end
	end
	if totalFragments == 0 then
		warn("[DonateEggEffects] No fragments found in", dub:GetFullName())
	end

	task.wait(timing(durationFunction, 0.22, 0.17))

	-- The yellow inner egg flashes away while the actual pet flies out.
	if dub:IsA("ImageLabel") or dub:IsA("ImageButton") then
		tween(dub, timing(durationFunction, 0.32, 0.21), {ImageTransparency = 1})
	end

	revealFromEgg(objects, result, revealPet, durationFunction)

	task.wait(timing(durationFunction, 0.14, 0.09))
	dub.Visible = false
	egg.Visible = false
	DonateEggEffects.Clear(egg)
end

return DonateEggEffects
