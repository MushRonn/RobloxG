--!strict
--[[
	CompanionConfig.luau
	Configurable parameters for server-authoritative companion spawning,
	formation spacing, follow smoothing, and ground-snapping.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local TableUtil = require(Shared:WaitForChild("Utilities"):WaitForChild("TableUtil"))
local GameConfig = require(script.Parent:WaitForChild("GameConfig"))

local CompanionConfig = {
	-- Slot & asset hierarchy
	MaxActiveCompanions = GameConfig.DefaultActiveCompanionSlots,
	AssetFolderPath = { "Assets", "Creatures" },
	RuntimeWorkspaceFolderName = "ActiveCompanions",

	-- Formation & follow geometry (in studs, relative to player HumanoidRootPart)
	FollowDistance = 3.6,
	FormationSpacing = 3.0,
	SlotOffsets = {
		[1] = Vector3.new(0, 0, 3.6),
		[2] = Vector3.new(-3.0, 0, 2.8),
		[3] = Vector3.new(3.0, 0, 2.8),
	},

	-- Movement smoothing & responsiveness
	FollowResponsiveness = 12.0,
	TurnResponsiveness = 10.0,
	MovementSpeed = 28.0,
	TeleportThreshold = 45.0,
	IdleStopThreshold = 0.15,

	-- Server update & grounding
	UpdateIntervalSeconds = 0.05,
	GroundRaycastHeightOffset = 6.0,
	GroundRaycastDistance = 24.0,
	FallbackVerticalFollowRate = 8.0,

	-- Session restore polling
	SessionReadyPollInterval = 0.25,
	SessionReadyMaxWaitSeconds = 15.0,
}

function CompanionConfig.GetSlotOffset(slot: number): Vector3
	local offset = CompanionConfig.SlotOffsets[slot]
	if offset then
		return offset
	end
	return Vector3.new(0, 0, CompanionConfig.FollowDistance)
end

function CompanionConfig.Validate(): Types.ValidationResult
	local errors: { string } = {}

	if CompanionConfig.MaxActiveCompanions ~= GameConfig.DefaultActiveCompanionSlots then
		table.insert(errors, "CompanionConfig.MaxActiveCompanions must match GameConfig.DefaultActiveCompanionSlots.")
	end

	if CompanionConfig.FollowDistance <= 0 then
		table.insert(errors, "CompanionConfig.FollowDistance must be > 0.")
	end

	if CompanionConfig.FormationSpacing <= 0 then
		table.insert(errors, "CompanionConfig.FormationSpacing must be > 0.")
	end

	if CompanionConfig.MovementSpeed <= 0 then
		table.insert(errors, "CompanionConfig.MovementSpeed must be > 0.")
	end

	if CompanionConfig.UpdateIntervalSeconds <= 0 then
		table.insert(errors, "CompanionConfig.UpdateIntervalSeconds must be > 0.")
	end

	if CompanionConfig.GroundRaycastDistance <= 0 then
		table.insert(errors, "CompanionConfig.GroundRaycastDistance must be > 0.")
	end

	if CompanionConfig.FallbackVerticalFollowRate <= 0 then
		table.insert(errors, "CompanionConfig.FallbackVerticalFollowRate must be > 0.")
	end

	for slot = 1, CompanionConfig.MaxActiveCompanions do
		if typeof(CompanionConfig.SlotOffsets[slot]) ~= "Vector3" then
			table.insert(errors, string.format("CompanionConfig.SlotOffsets[%d] must be a Vector3.", slot))
		end
	end

	return {
		Success = #errors == 0,
		Errors = errors,
	}
end

return TableUtil.DeepFreeze(CompanionConfig)
