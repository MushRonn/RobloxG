--!strict
--[[
	RollRevealAnimator.luau
	Smooth TweenService reveal animation driven by RarityVisualConfig.
	Supports ReducedEffects mode and cleans up all active tweens between rolls.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RarityVisualConfig = require(Shared:WaitForChild("Config"):WaitForChild("RarityVisualConfig"))

local RollRevealAnimator = {}

local activeTweens: { Tween } = {}
local reducedEffects = false

function RollRevealAnimator.SetReducedEffects(enabled: boolean)
	reducedEffects = enabled
end

function RollRevealAnimator.IsReducedEffects(): boolean
	return reducedEffects
end

function RollRevealAnimator.CancelAll()
	for _, tween in ipairs(activeTweens) do
		tween:Cancel()
		tween:Destroy()
	end
	table.clear(activeTweens)
end

local function trackTween(tween: Tween)
	table.insert(activeTweens, tween)
	tween:Play()
end

function RollRevealAnimator.PlayReveal(
	stageCard: Frame,
	stageStroke: UIStroke,
	emblemFrame: Frame,
	emblemScale: UIScale,
	rarityId: string
)
	RollRevealAnimator.CancelAll()

	local visual = RarityVisualConfig.Get(rarityId)
	stageStroke.Color = visual.AccentColor

	if reducedEffects then
		emblemScale.Scale = 1
		emblemFrame.BackgroundTransparency = 0.15
		stageStroke.Thickness = if visual.ShowAccentRing then 2.5 else 1.5
		return
	end

	local duration = visual.RevealDuration
	local peakScale = 1 + visual.PulseIntensity

	emblemScale.Scale = 0.72
	emblemFrame.BackgroundTransparency = 0.45
	stageStroke.Thickness = 1.5

	local scaleIn = TweenService:Create(
		emblemScale,
		TweenInfo.new(duration * 0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = peakScale }
	)
	local settle = TweenService:Create(
		emblemScale,
		TweenInfo.new(duration * 0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Scale = 1 }
	)
	local glowIn = TweenService:Create(
		stageStroke,
		TweenInfo.new(duration * 0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Thickness = if visual.ShowAccentRing then 3.5 else 2 }
	)
	local emblemFade = TweenService:Create(
		emblemFrame,
		TweenInfo.new(duration * 0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 0.12 }
	)

	scaleIn.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed then
			settle:Play()
		end
	end)

	table.insert(activeTweens, settle)
	trackTween(scaleIn)
	trackTween(glowIn)
	trackTween(emblemFade)
end

return RollRevealAnimator
