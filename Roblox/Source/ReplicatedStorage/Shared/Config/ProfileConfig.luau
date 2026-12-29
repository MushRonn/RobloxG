--!strict
--[[
	ProfileConfig.luau
	Configuration for player profile schema versioning, DataStore persistence,
	session locking, and bounds for currency and inventory quantities.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local TableUtil = require(Shared:WaitForChild("Utilities"):WaitForChild("TableUtil"))

local ProfileConfig = {
	CurrentSchemaVersion = 1,
	DataStoreName = "RobloxG_TEST_PlayerProfiles_v1",
	KeyPrefix = "Player_",

	-- Session locking & autosave
	LockLeaseSeconds = 300,
	AutosaveIntervalSeconds = 120,
	ShutdownSaveTimeoutSeconds = 25,

	-- Bounded retry with exponential backoff
	MaxRetries = 4,
	BaseRetryDelaySeconds = 0.5,

	-- Safe numeric bounds
	MaxCurrencyBalance = 999_999_999_999,
	MaxInventoryItemQuantity = 999_999_999,
}

function ProfileConfig.Validate(): Types.ValidationResult
	local errors: { string } = {}

	if type(ProfileConfig.CurrentSchemaVersion) ~= "number"
		or ProfileConfig.CurrentSchemaVersion < 1
		or ProfileConfig.CurrentSchemaVersion ~= math.floor(ProfileConfig.CurrentSchemaVersion)
	then
		table.insert(errors, "ProfileConfig.CurrentSchemaVersion must be a positive integer.")
	end

	if type(ProfileConfig.DataStoreName) ~= "string" or ProfileConfig.DataStoreName == "" then
		table.insert(errors, "ProfileConfig.DataStoreName must be a non-empty string.")
	end

	if ProfileConfig.LockLeaseSeconds <= ProfileConfig.AutosaveIntervalSeconds then
		table.insert(errors, "ProfileConfig.LockLeaseSeconds must be > AutosaveIntervalSeconds to prevent premature lock expiry.")
	end

	if ProfileConfig.MaxRetries < 1 then
		table.insert(errors, "ProfileConfig.MaxRetries must be >= 1.")
	end

	if ProfileConfig.BaseRetryDelaySeconds <= 0 then
		table.insert(errors, "ProfileConfig.BaseRetryDelaySeconds must be > 0.")
	end

	if ProfileConfig.MaxCurrencyBalance < 1 or ProfileConfig.MaxInventoryItemQuantity < 1 then
		table.insert(errors, "ProfileConfig max balance/quantity limits must be >= 1.")
	end

	return {
		Success = #errors == 0,
		Errors = errors,
	}
end

return TableUtil.DeepFreeze(ProfileConfig)
