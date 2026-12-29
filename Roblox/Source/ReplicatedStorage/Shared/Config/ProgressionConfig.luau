--!strict
--[[
	ProgressionConfig.luau
	Level limits, companion slot limits, and provisional progression bands.
	XP curves and balancing numbers remain configurable for future milestones.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local TableUtil = require(Shared:WaitForChild("Utilities"):WaitForChild("TableUtil"))
local GameConfig = require(script.Parent:WaitForChild("GameConfig"))

local LEVEL_BANDS: { Types.LevelBandDefinition } = {
	{ Id = "EarlyGrowth", MinLevel = 1, MaxLevel = 10, Label = "Early Growth" },
	{ Id = "SkillExpansion", MinLevel = 11, MaxLevel = 25, Label = "Skill Expansion" },
	{ Id = "AdvancedSkills", MinLevel = 26, MaxLevel = 50, Label = "Advanced Skills" },
	{ Id = "HighLevel", MinLevel = 51, MaxLevel = 75, Label = "High-Level Growth" },
	{ Id = "Mastery", MinLevel = 76, MaxLevel = 100, Label = "Mastery" },
}

local ProgressionConfig = {
	MinCreatureLevel = 1,
	MaxCreatureLevel = GameConfig.MaxCreatureLevel,

	InitialActiveCompanions = GameConfig.DefaultActiveCompanionSlots,
	MaxActiveCompanions = GameConfig.DefaultActiveCompanionSlots,

	-- Provisional farming assignment limits (configurable)
	ProvisionalInitialFarmingSlots = 2,
	ProvisionalMaxFarmingSlots = 6,

	LevelBands = LEVEL_BANDS,
}

function ProgressionConfig.IsValidLevel(level: number): boolean
	return type(level) == "number"
		and level == math.floor(level)
		and level >= ProgressionConfig.MinCreatureLevel
		and level <= ProgressionConfig.MaxCreatureLevel
end

function ProgressionConfig.ClampLevel(level: number): number
	local floored = math.floor(level)
	return math.clamp(floored, ProgressionConfig.MinCreatureLevel, ProgressionConfig.MaxCreatureLevel)
end

function ProgressionConfig.GetLevelBand(level: number): Types.LevelBandDefinition?
	if not ProgressionConfig.IsValidLevel(level) then
		return nil
	end

	for _, band in ipairs(LEVEL_BANDS) do
		if level >= band.MinLevel and level <= band.MaxLevel then
			return band
		end
	end

	return nil
end

function ProgressionConfig.Validate(): Types.ValidationResult
	local errors: { string } = {}

	if ProgressionConfig.MinCreatureLevel < 1 then
		table.insert(errors, "ProgressionConfig.MinCreatureLevel must be >= 1.")
	end

	if ProgressionConfig.MaxCreatureLevel ~= 100 then
		table.insert(errors, "ProgressionConfig.MaxCreatureLevel must be 100.")
	end

	if ProgressionConfig.InitialActiveCompanions ~= 3 then
		table.insert(errors, "ProgressionConfig.InitialActiveCompanions must be 3.")
	end

	if ProgressionConfig.MaxActiveCompanions < ProgressionConfig.InitialActiveCompanions then
		table.insert(errors, "ProgressionConfig.MaxActiveCompanions must be >= InitialActiveCompanions.")
	end

	if ProgressionConfig.ProvisionalInitialFarmingSlots < 1
		or ProgressionConfig.ProvisionalMaxFarmingSlots < ProgressionConfig.ProvisionalInitialFarmingSlots
	then
		table.insert(errors, "ProgressionConfig farming slot bounds are invalid.")
	end

	local expectedNextMin = ProgressionConfig.MinCreatureLevel
	for _, band in ipairs(LEVEL_BANDS) do
		if band.MinLevel ~= expectedNextMin then
			table.insert(
				errors,
				string.format("LevelBand '%s' MinLevel (%d) expected %d.", band.Id, band.MinLevel, expectedNextMin)
			)
		end
		if band.MaxLevel < band.MinLevel then
			table.insert(errors, string.format("LevelBand '%s' MaxLevel < MinLevel.", band.Id))
		end
		expectedNextMin = band.MaxLevel + 1
	end

	if expectedNextMin - 1 ~= ProgressionConfig.MaxCreatureLevel then
		table.insert(
			errors,
			string.format(
				"LevelBands must cover up to MaxCreatureLevel (%d), ended at %d.",
				ProgressionConfig.MaxCreatureLevel,
				expectedNextMin - 1
			)
		)
	end

	return {
		Success = #errors == 0,
		Errors = errors,
	}
end

return TableUtil.DeepFreeze(ProgressionConfig)
