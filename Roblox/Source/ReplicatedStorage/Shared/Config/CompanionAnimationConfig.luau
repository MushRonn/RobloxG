--!strict
--[[
	CompanionAnimationConfig.luau
	Data-driven procedural animation configuration for companion creatures.
	Supports Idle, Walk, and Run states with smooth blending and per-creature profiles.
	Future creatures can be added by registering a new entry in CreatureProfiles.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local TableUtil = require(Shared:WaitForChild("Utilities"):WaitForChild("TableUtil"))

export type StateMotionParams = {
	Frequency: number,
	BobAmplitude: number,
	SwayAngleDeg: number,
	LeanAngleDeg: number,
	LimbSwingDeg: number,
	DecorSwingDeg: number,
	SquashAmount: number,
}

export type CreatureAnimationProfile = {
	Style: string,
	BlinkIntervalMin: number,
	BlinkIntervalMax: number,
	BlinkDuration: number,
	Idle: StateMotionParams,
	Walk: StateMotionParams,
	Run: StateMotionParams,
}

local DEFAULT_PROFILE: CreatureAnimationProfile = {
	Style = "Balanced",
	BlinkIntervalMin = 2.8,
	BlinkIntervalMax = 5.2,
	BlinkDuration = 0.14,
	Idle = {
		Frequency = 2.2,
		BobAmplitude = 0.045,
		SwayAngleDeg = 2.0,
		LeanAngleDeg = 0.0,
		LimbSwingDeg = 3.0,
		DecorSwingDeg = 6.0,
		SquashAmount = 0.015,
	},
	Walk = {
		Frequency = 6.5,
		BobAmplitude = 0.10,
		SwayAngleDeg = 5.0,
		LeanAngleDeg = 6.0,
		LimbSwingDeg = 22.0,
		DecorSwingDeg = 12.0,
		SquashAmount = 0.03,
	},
	Run = {
		Frequency = 10.5,
		BobAmplitude = 0.16,
		SwayAngleDeg = 7.5,
		LeanAngleDeg = 12.0,
		LimbSwingDeg = 36.0,
		DecorSwingDeg = 20.0,
		SquashAmount = 0.05,
	},
}

local CREATURE_PROFILES: { [string]: CreatureAnimationProfile } = {
	Mossling = {
		Style = "Organic",
		BlinkIntervalMin = 3.0,
		BlinkIntervalMax = 5.8,
		BlinkDuration = 0.15,
		Idle = {
			Frequency = 2.0,
			BobAmplitude = 0.04,
			SwayAngleDeg = 2.5,
			LeanAngleDeg = 0.0,
			LimbSwingDeg = 4.0,
			DecorSwingDeg = 9.0,
			SquashAmount = 0.018,
		},
		Walk = {
			Frequency = 6.0,
			BobAmplitude = 0.09,
			SwayAngleDeg = 6.0,
			LeanAngleDeg = 5.0,
			LimbSwingDeg = 24.0,
			DecorSwingDeg = 15.0,
			SquashAmount = 0.03,
		},
		Run = {
			Frequency = 9.8,
			BobAmplitude = 0.15,
			SwayAngleDeg = 8.5,
			LeanAngleDeg = 11.0,
			LimbSwingDeg = 38.0,
			DecorSwingDeg = 24.0,
			SquashAmount = 0.045,
		},
	},
	Dewdrop = {
		Style = "Bouncy",
		BlinkIntervalMin = 2.5,
		BlinkIntervalMax = 4.8,
		BlinkDuration = 0.13,
		Idle = {
			Frequency = 2.6,
			BobAmplitude = 0.06,
			SwayAngleDeg = 2.0,
			LeanAngleDeg = 0.0,
			LimbSwingDeg = 6.0,
			DecorSwingDeg = 8.0,
			SquashAmount = 0.04,
		},
		Walk = {
			Frequency = 7.2,
			BobAmplitude = 0.16,
			SwayAngleDeg = 4.5,
			LeanAngleDeg = 7.0,
			LimbSwingDeg = 20.0,
			DecorSwingDeg = 16.0,
			SquashAmount = 0.08,
		},
		Run = {
			Frequency = 11.0,
			BobAmplitude = 0.24,
			SwayAngleDeg = 6.5,
			LeanAngleDeg = 13.0,
			LimbSwingDeg = 32.0,
			DecorSwingDeg = 26.0,
			SquashAmount = 0.12,
		},
	},
	Cindervix = {
		Style = "Agile",
		BlinkIntervalMin = 2.2,
		BlinkIntervalMax = 4.5,
		BlinkDuration = 0.12,
		Idle = {
			Frequency = 2.8,
			BobAmplitude = 0.035,
			SwayAngleDeg = 2.0,
			LeanAngleDeg = 1.5,
			LimbSwingDeg = 3.0,
			DecorSwingDeg = 12.0,
			SquashAmount = 0.015,
		},
		Walk = {
			Frequency = 7.8,
			BobAmplitude = 0.09,
			SwayAngleDeg = 4.0,
			LeanAngleDeg = 9.0,
			LimbSwingDeg = 28.0,
			DecorSwingDeg = 18.0,
			SquashAmount = 0.025,
		},
		Run = {
			Frequency = 12.5,
			BobAmplitude = 0.15,
			SwayAngleDeg = 5.5,
			LeanAngleDeg = 16.0,
			LimbSwingDeg = 44.0,
			DecorSwingDeg = 28.0,
			SquashAmount = 0.04,
		},
	},
}

local CompanionAnimationConfig = {
	-- Speed thresholds (studs/sec) for state transitions
	WalkSpeedThreshold = 1.2,
	RunSpeedThreshold = 13.5,
	MaxTrackedSpeed = 30.0,

	-- Smoothing & culling
	SpeedSmoothingRate = 10.0,
	StateBlendRate = 8.0,
	MaxAnimationDistance = 140.0,

	-- Profiles
	DefaultProfile = DEFAULT_PROFILE,
	CreatureProfiles = CREATURE_PROFILES,
}

function CompanionAnimationConfig.GetProfile(definitionId: string?): CreatureAnimationProfile
	if type(definitionId) == "string" and CREATURE_PROFILES[definitionId] then
		return CREATURE_PROFILES[definitionId]
	end
	return DEFAULT_PROFILE
end

local function validateStateParams(params: StateMotionParams, label: string, errors: { string })
	if type(params) ~= "table" then
		table.insert(errors, string.format("%s must be a table.", label))
		return
	end
	if type(params.Frequency) ~= "number" or params.Frequency <= 0 then
		table.insert(errors, string.format("%s.Frequency must be > 0.", label))
	end
	if type(params.BobAmplitude) ~= "number" or params.BobAmplitude < 0 then
		table.insert(errors, string.format("%s.BobAmplitude must be >= 0.", label))
	end
end

function CompanionAnimationConfig.Validate(): Types.ValidationResult
	local errors: { string } = {}

	if CompanionAnimationConfig.WalkSpeedThreshold <= 0 then
		table.insert(errors, "WalkSpeedThreshold must be > 0.")
	end
	if CompanionAnimationConfig.RunSpeedThreshold <= CompanionAnimationConfig.WalkSpeedThreshold then
		table.insert(errors, "RunSpeedThreshold must be > WalkSpeedThreshold.")
	end
	if CompanionAnimationConfig.StateBlendRate <= 0 or CompanionAnimationConfig.SpeedSmoothingRate <= 0 then
		table.insert(errors, "Smoothing and blend rates must be > 0.")
	end
	if CompanionAnimationConfig.MaxAnimationDistance <= 0 then
		table.insert(errors, "MaxAnimationDistance must be > 0.")
	end

	validateStateParams(DEFAULT_PROFILE.Idle, "DefaultProfile.Idle", errors)
	validateStateParams(DEFAULT_PROFILE.Walk, "DefaultProfile.Walk", errors)
	validateStateParams(DEFAULT_PROFILE.Run, "DefaultProfile.Run", errors)

	for id, profile in pairs(CREATURE_PROFILES) do
		validateStateParams(profile.Idle, id .. ".Idle", errors)
		validateStateParams(profile.Walk, id .. ".Walk", errors)
		validateStateParams(profile.Run, id .. ".Run", errors)
	end

	return {
		Success = #errors == 0,
		Errors = errors,
	}
end

return TableUtil.DeepFreeze(CompanionAnimationConfig)
