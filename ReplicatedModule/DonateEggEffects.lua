--// DonateEggEffects v1.0

local TweenService = game:GetService("TweenService")

local DonateEggEffects = {}

--// Colors
local PINK = Color3.fromRGB(255, 65, 205)
local LIGHT_PINK = Color3.fromRGB(255, 190, 245)
local WHITE_PINK = Color3.fromRGB(255, 235, 252)

--// Runtime effects
local activeEffects = setmetatable({}, {
	__mode = "k",
})

--// Crack ray positions
-- Coordinates are relative to the egg image.
-- X, Y, Length, Rotation

local CRACK_RAYS = {
	{0.24, 0.37, 0.20, -35},
	{0.71, 0.32, 0.18, 35},
	{0.35, 0.54, 0.22, 145},
	{0.67, 0.55, 0.23, -35},
	{0.20, 0.70, 0.22, 25},
	{0.78, 0.70, 0.22, 155},
	{0.46, 0.76, 0.25, 115},
	{0.56, 0.39, 0.19, 65},
	{0.31, 0.23, 0.20, -60},
	{0.73, 0.83, 0.19, 55},
}

local function makeTween(object, info, properties)
	local tween = TweenService:Create(
		object,
		info,
		properties
	)

	tween:Play()

	return tween
end

--// Remove all running crack effects
function DonateEggEffects.Clear(egg)

	if not egg then
		return
	end

	local state = activeEffects[egg]

	if state then

		for _, tween in ipairs(state.Tweens) do
			tween:Cancel()
		end

		if state.Layer then
			state.Layer:Destroy()
		end

		activeEffects[egg] = nil
	end

	local oldLayer = egg:FindFirstChild("DonateCrackFX")

	if oldLayer then
		oldLayer:Destroy()
	end
end

--// Create glowing ray
local function createRay(layer, data, index, intensity, state)

	local x = data[1]
	local y = data[2]
	local length = data[3]
	local rotation = data[4]

	local function createLine(color, thickness, transparency)

		local line = Instance.new("Frame")

		line.Name = "PinkCrackRay"
		line.BorderSizePixel = 0

		line.BackgroundColor3 = color
		line.BackgroundTransparency = transparency

		line.AnchorPoint = Vector2.new(0, 0.5)

		line.Position = UDim2.fromScale(x, y)

		line.Size = UDim2.fromScale(
			length,
			thickness
		)

		line.Rotation = rotation

		line.ZIndex = layer.ZIndex + 1

		line.Parent = layer

		-- Fade ray toward its ends
		local gradient = Instance.new("UIGradient")

		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.75),
			NumberSequenceKeypoint.new(0.25, 0.12),
			NumberSequenceKeypoint.new(0.6, 0),
			NumberSequenceKeypoint.new(1, 1),
		})

		gradient.Parent = line

		return line
	end

	-- Outer pink glow
	local outer = createLine(
		PINK,
		0.037,
		0.80
	)

	-- Bright central ray
	local inner = createLine(
		LIGHT_PINK,
		0.009,
		0.55
	)

	local duration = 0.30 + (index % 3) * 0.08

	local pulseInfo = TweenInfo.new(
		duration,
		Enum.EasingStyle.Sine,
		Enum.EasingDirection.InOut,
		-1,
		true,
		index * 0.035
	)

	local outerTween = makeTween(
		outer,
		pulseInfo,
		{
			BackgroundTransparency =
				math.clamp(0.77 - intensity * 0.35, 0.20, 1),
		}
	)

	local innerTween = makeTween(
		inner,
		pulseInfo,
		{
			BackgroundTransparency =
				math.clamp(0.52 - intensity * 0.40, 0.05, 1),
		}
	)

	table.insert(state.Tweens, outerTween)
	table.insert(state.Tweens, innerTween)
end

--// Show light coming from cracks
function DonateEggEffects.ShowCrackGlow(objects, stage)

	local egg = objects.Egg

	DonateEggEffects.Clear(egg)

	if stage < 2 then
		return
	end

	local layer = Instance.new("Frame")

	layer.Name = "DonateCrackFX"

	layer.BackgroundTransparency = 1
	layer.BorderSizePixel = 0

	layer.Size = UDim2.fromScale(1, 1)

	layer.ClipsDescendants = false

	layer.ZIndex = egg.ZIndex + 5

	layer.Parent = egg

	local state = {
		Layer = layer,
		Tweens = {},
	}

	activeEffects[egg] = state

	local rayCount
	local intensity

	if stage == 2 then
		rayCount = 3
		intensity = 0.35

	elseif stage == 3 then
		rayCount = 7
		intensity = 0.65

	else
		rayCount = #CRACK_RAYS
		intensity = 1
	end

	for index = 1, rayCount do
		createRay(
			layer,
			CRACK_RAYS[index],
			index,
			intensity,
			state
		)
	end
end

--// Stage animation
function DonateEggEffects.PlayStage(
	eggObjects,
	stage,
	image,
	durationFunction
)

	local shakeAngles = {
		[1] = 5,
		[2] = 10,
		[3] = 17,
		[4] = 26,
	}

	local shakeCounts = {
		[1] = 1,
		[2] = 2,
		[3] = 3,
		[4] = 4,
	}

	local completed = 0

	for _, objects in ipairs(eggObjects) do

		task.spawn(function()

			local egg = objects.Egg

			if image and image ~= "" then
				egg.Image = image
			end

			DonateEggEffects.ShowCrackGlow(
				objects,
				stage
			)

			local angle = shakeAngles[stage] or 10
			local count = shakeCounts[stage] or 1

			for index = 1, count do

				local direction = index % 2 == 0 and -1 or 1

				local first = makeTween(
					egg,
					TweenInfo.new(
						durationFunction(0.065),
						Enum.EasingStyle.Quad,
						Enum.EasingDirection.Out
					),
					{
						Rotation = angle * direction,
					}
				)

				first.Completed:Wait()

				local second = makeTween(
					egg,
					TweenInfo.new(
						durationFunction(0.065),
						Enum.EasingStyle.Quad,
						Enum.EasingDirection.Out
					),
					{
						Rotation = 0,
					}
				)

				second.Completed:Wait()
			end

			completed += 1
		end)
	end

	while completed < #eggObjects do
		task.wait()
	end

	if stage == 4 then
		-- Brief dramatic pause before explosion
		task.wait(durationFunction(0.12))
	end
end

--// Expanding shockwave
local function createShockwave(egg, durationFunction)

	local shock = Instance.new("Frame")

	shock.Name = "DonateShockwave"

	shock.BackgroundTransparency = 1
	shock.BorderSizePixel = 0

	shock.AnchorPoint = Vector2.new(0.5, 0.5)

	shock.Position = UDim2.fromScale(0.5, 0.5)
	shock.Size = UDim2.fromScale(0.2, 0.2)

	shock.ZIndex = egg.ZIndex + 10

	shock.Parent = egg

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = shock

	local stroke = Instance.new("UIStroke")

	stroke.Color = PINK
	stroke.Thickness = 7
	stroke.Transparency = 0.05

	stroke.Parent = shock

	local info = TweenInfo.new(
		durationFunction(0.65),
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.Out
	)

	makeTween(
		shock,
		info,
		{
			Size = UDim2.fromScale(2.2, 2.2),
		}
	)

	makeTween(
		stroke,
		info,
		{
			Transparency = 1,
			Thickness = 1,
		}
	)

	task.delay(durationFunction(0.7), function()
		if shock.Parent then
			shock:Destroy()
		end
	end)
end

--// Pink flash
local function createPinkFlash(egg, durationFunction)

	local flash = Instance.new("Frame")

	flash.Name = "DonatePinkFlash"

	flash.BackgroundColor3 = WHITE_PINK
	flash.BackgroundTransparency = 1

	flash.BorderSizePixel = 0

	flash.AnchorPoint = Vector2.new(0.5, 0.5)
	flash.Position = UDim2.fromScale(0.5, 0.5)

	flash.Size = UDim2.fromScale(1.3, 1.3)

	flash.ZIndex = egg.ZIndex + 11

	flash.Parent = egg

	local flashIn = makeTween(
		flash,
		TweenInfo.new(durationFunction(0.10)),
		{
			BackgroundTransparency = 0.12,
		}
	)

	flashIn.Completed:Wait()

	local flashOut = makeTween(
		flash,
		TweenInfo.new(
			durationFunction(0.35),
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.Out
		),
		{
			BackgroundTransparency = 1,
		}
	)

	flashOut.Completed:Wait()

	flash:Destroy()
end

--// Fragment flight directions
local FRAGMENT_DIRECTIONS = {
	[1] = {0, 1.7, -130},
	[2] = {0, -0.85, 270},
	[3] = {2.0, 0.15, 165},
	[4] = {-2.0, 0.15, -165},
	[5] = {1.5, -1.35, 210},
	[6] = {-1.5, -1.35, -210},
}

--// Final donate egg explosion
function DonateEggEffects.BreakOne(
	objects,
	result,
	revealPet,
	resetFragments,
	durationFunction
)

	local egg = objects.Egg
	local dub = objects.Dub

	DonateEggEffects.Clear(egg)

	-- Hide Stage4 image
	egg.ImageTransparency = 1

	-- Show yellow egg and fragments
	dub.Visible = true
	dub.ImageTransparency = 0

	resetFragments(objects)

	-- Flash + shockwave
	createShockwave(egg, durationFunction)

	task.spawn(function()
		createPinkFlash(egg, durationFunction)
	end)

	-- All six fragments fly away
	for index, fragment in ipairs(objects.Fragments) do

		if fragment then

			local direction = FRAGMENT_DIRECTIONS[index]

			if direction then

				local targetPosition =
					fragment.Position
					+ UDim2.fromScale(
						direction[1],
						direction[2]
					)

				local properties = {
					Position = targetPosition,
					Rotation =
						fragment.Rotation + direction[3],
				}

				if fragment:IsA("ImageLabel")
					or fragment:IsA("ImageButton") then

					properties.ImageTransparency = 1
				end

				makeTween(
					fragment,
					TweenInfo.new(
						durationFunction(0.62),
						Enum.EasingStyle.Quart,
						Enum.EasingDirection.Out
					),
					properties
				)
			end
		end
	end

	-- Reveal pet during explosion
	task.wait(durationFunction(0.32))

	revealPet(objects, result)

	-- Finish shell animation
	task.wait(durationFunction(0.34))

	local fade = makeTween(
		dub,
		TweenInfo.new(durationFunction(0.18)),
		{
			ImageTransparency = 1,
		}
	)

	fade.Completed:Wait()

	dub.Visible = false
end

return DonateEggEffects
