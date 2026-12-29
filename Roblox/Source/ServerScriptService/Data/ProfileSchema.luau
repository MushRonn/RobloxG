--!strict
--[[
	ProfileSchema.luau
	Server-side player profile factory, validator, and schema migration handler.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")

local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Config:WaitForChild("GameConfig"))
local ProfileConfig = require(Config:WaitForChild("ProfileConfig"))
local ProgressionConfig = require(Config:WaitForChild("ProgressionConfig"))
local RollConfig = require(Config:WaitForChild("RollConfig"))
local CreatureRegistry = require(Shared:WaitForChild("CreatureData"):WaitForChild("CreatureRegistry"))

local ProfileSchema = {}

local function isFiniteNonNegativeInteger(value: any, maxLimit: number?): boolean
	if type(value) ~= "number" then
		return false
	end
	if value ~= value or value == math.huge or value == -math.huge then
		return false
	end
	if value < 0 or value ~= math.floor(value) then
		return false
	end
	if maxLimit and value > maxLimit then
		return false
	end
	return true
end

function ProfileSchema.CreateDefault(userId: number, username: string, now: number?): Types.PlayerProfile
	local timestamp = now or os.time()

	return {
		SchemaVersion = ProfileConfig.CurrentSchemaVersion,
		PlayerId = userId,
		Username = username,
		Coins = 0,
		EventTokens = 0,
		NextFreeRollAt = 0,
		BonusRolls = 0,
		OwnedCreatures = {},
		ActiveCompanionSlots = {},
		Inventory = {},
		Progression = {
			PlayerLevel = 1,
			TotalExperience = 0,
		},
		Settings = {
			MusicEnabled = true,
			SfxEnabled = true,
		},
		CreatedAt = timestamp,
		UpdatedAt = timestamp,
	}
end

function ProfileSchema.ValidateProfile(data: any): Types.ValidationResult
	local errors: { string } = {}

	if type(data) ~= "table" then
		return {
			Success = false,
			Errors = { "Profile root must be a table." },
		}
	end

	if not isFiniteNonNegativeInteger(data.SchemaVersion) or data.SchemaVersion < 1 then
		table.insert(errors, "Invalid SchemaVersion.")
	elseif data.SchemaVersion > ProfileConfig.CurrentSchemaVersion then
		table.insert(
			errors,
			string.format(
				"Incompatible future SchemaVersion %d (current %d).",
				data.SchemaVersion,
				ProfileConfig.CurrentSchemaVersion
			)
		)
	end

	if not isFiniteNonNegativeInteger(data.PlayerId) or data.PlayerId < 1 then
		table.insert(errors, "Invalid PlayerId.")
	end

	if type(data.Username) ~= "string" then
		table.insert(errors, "Invalid Username.")
	end

	if not isFiniteNonNegativeInteger(data.Coins, ProfileConfig.MaxCurrencyBalance) then
		table.insert(errors, "Invalid Coins balance.")
	end

	if not isFiniteNonNegativeInteger(data.EventTokens, ProfileConfig.MaxCurrencyBalance) then
		table.insert(errors, "Invalid EventTokens balance.")
	end

	if not isFiniteNonNegativeInteger(data.NextFreeRollAt) then
		table.insert(errors, "Invalid NextFreeRollAt timestamp.")
	end

	if not isFiniteNonNegativeInteger(data.BonusRolls, RollConfig.MaxBonusRolls) then
		table.insert(errors, "Invalid BonusRolls balance.")
	end

	if type(data.OwnedCreatures) ~= "table" then
		table.insert(errors, "OwnedCreatures must be a table.")
	else
		for key, creature in pairs(data.OwnedCreatures) do
			if type(key) ~= "string" or key == "" then
				table.insert(errors, "OwnedCreatures contains invalid key.")
			elseif type(creature) ~= "table" then
				table.insert(errors, string.format("Creature '%s' must be a table.", key))
			else
				if creature.UniqueId ~= key then
					table.insert(errors, string.format("Creature '%s' UniqueId mismatch.", key))
				end
				if type(creature.DefinitionId) ~= "string" or creature.DefinitionId == "" then
					table.insert(errors, string.format("Creature '%s' has invalid DefinitionId.", key))
				elseif not CreatureRegistry.Exists(creature.DefinitionId) then
					table.insert(
						errors,
						string.format("Creature '%s' references unknown DefinitionId '%s'.", key, creature.DefinitionId)
					)
				end
				if not ProgressionConfig.IsValidLevel(creature.Level) then
					table.insert(errors, string.format("Creature '%s' has invalid Level.", key))
				end
				if not isFiniteNonNegativeInteger(creature.Experience) then
					table.insert(errors, string.format("Creature '%s' has invalid Experience.", key))
				end
				if not isFiniteNonNegativeInteger(creature.CreatedAt) then
					table.insert(errors, string.format("Creature '%s' has invalid CreatedAt.", key))
				end
			end
		end
	end

	if type(data.ActiveCompanionSlots) ~= "table" then
		table.insert(errors, "ActiveCompanionSlots must be a table.")
	else
		local seenCompanions: { [string]: boolean } = {}
		for slotIndex, uniqueId in pairs(data.ActiveCompanionSlots) do
			if type(slotIndex) ~= "number"
				or slotIndex < 1
				or slotIndex > GameConfig.DefaultActiveCompanionSlots
				or slotIndex ~= math.floor(slotIndex)
			then
				table.insert(errors, string.format("Invalid ActiveCompanionSlots index '%s'.", tostring(slotIndex)))
			elseif uniqueId ~= nil then
				if type(uniqueId) ~= "string" or uniqueId == "" then
					table.insert(errors, string.format("ActiveCompanionSlots[%d] must be a non-empty string.", slotIndex))
				elseif seenCompanions[uniqueId] then
					table.insert(errors, string.format("Duplicate companion '%s' in ActiveCompanionSlots.", uniqueId))
				else
					seenCompanions[uniqueId] = true
					if type(data.OwnedCreatures) == "table" and data.OwnedCreatures[uniqueId] == nil then
						table.insert(
							errors,
							string.format("ActiveCompanionSlots[%d] references unowned creature '%s'.", slotIndex, uniqueId)
						)
					end
				end
			end
		end
	end

	if type(data.Inventory) ~= "table" then
		table.insert(errors, "Inventory must be a table.")
	else
		for itemId, entry in pairs(data.Inventory) do
			if type(itemId) ~= "string" or itemId == "" then
				table.insert(errors, "Inventory contains invalid ItemId key.")
			elseif type(entry) ~= "table" then
				table.insert(errors, string.format("Inventory['%s'] must be a table.", itemId))
			else
				if entry.ItemId ~= itemId then
					table.insert(errors, string.format("Inventory['%s'] ItemId mismatch.", itemId))
				end
				if not isFiniteNonNegativeInteger(entry.Quantity, ProfileConfig.MaxInventoryItemQuantity) then
					table.insert(errors, string.format("Inventory['%s'] has invalid Quantity.", itemId))
				end
			end
		end
	end

	if type(data.Progression) ~= "table" then
		table.insert(errors, "Progression must be a table.")
	else
		if not isFiniteNonNegativeInteger(data.Progression.PlayerLevel) or data.Progression.PlayerLevel < 1 then
			table.insert(errors, "Progression.PlayerLevel must be >= 1.")
		end
		if not isFiniteNonNegativeInteger(data.Progression.TotalExperience) then
			table.insert(errors, "Progression.TotalExperience must be >= 0.")
		end
	end

	if type(data.Settings) ~= "table" then
		table.insert(errors, "Settings must be a table.")
	else
		if type(data.Settings.MusicEnabled) ~= "boolean" then
			table.insert(errors, "Settings.MusicEnabled must be a boolean.")
		end
		if type(data.Settings.SfxEnabled) ~= "boolean" then
			table.insert(errors, "Settings.SfxEnabled must be a boolean.")
		end
	end

	if not isFiniteNonNegativeInteger(data.CreatedAt) then
		table.insert(errors, "Invalid CreatedAt timestamp.")
	end

	if not isFiniteNonNegativeInteger(data.UpdatedAt) then
		table.insert(errors, "Invalid UpdatedAt timestamp.")
	end

	return {
		Success = #errors == 0,
		Errors = errors,
	}
end

function ProfileSchema.MigrateIfNeeded(rawProfile: any): (boolean, Types.PlayerProfile?, string?)
	if type(rawProfile) ~= "table" then
		return false, nil, "Profile data is not a table."
	end

	local version = rawProfile.SchemaVersion
	if not isFiniteNonNegativeInteger(version) or version < 1 then
		return false, nil, "Missing or invalid SchemaVersion."
	end

	if version > ProfileConfig.CurrentSchemaVersion then
		return false, nil, string.format("Profile SchemaVersion %d is newer than supported %d.", version, ProfileConfig.CurrentSchemaVersion)
	end

	-- Backfill roll fields for backward compatibility with pre-Task 005 profiles
	if rawProfile.NextFreeRollAt == nil then
		rawProfile.NextFreeRollAt = 0
	end
	if rawProfile.BonusRolls == nil then
		rawProfile.BonusRolls = 0
	end

	-- Future migrations (e.g. v1 -> v2) will run sequentially here.
	local validation = ProfileSchema.ValidateProfile(rawProfile)
	if not validation.Success then
		return false, nil, table.concat(validation.Errors, "; ")
	end

	return true, rawProfile :: Types.PlayerProfile, nil
end

return table.freeze(ProfileSchema)
