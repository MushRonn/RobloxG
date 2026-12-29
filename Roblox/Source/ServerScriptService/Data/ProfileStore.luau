--!strict
--[[
	ProfileStore.luau
	Atomic DataStore persistence with session locking, lock expiration recovery,
	bounded retries with exponential backoff, and corrupt-data protection.
]]

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Utilities = Shared:WaitForChild("Utilities")

local Types = require(Shared:WaitForChild("Types"))
local ProfileConfig = require(Config:WaitForChild("ProfileConfig"))
local Logger = require(Utilities:WaitForChild("Logger"))
local ProfileSchema = require(script.Parent:WaitForChild("ProfileSchema"))

export type DataStoreAdapter = {
	UpdateAsync: (self: DataStoreAdapter, key: string, transform: (any) -> any) -> (any, any),
}

export type LoadStatus =
	"SUCCESS"
	| "SESSION_LOCKED"
	| "CORRUPT_DATA"
	| "INCOMPATIBLE_SCHEMA"
	| "DATASTORE_UNAVAILABLE"
	| "RETRIES_EXHAUSTED"

export type LoadResult = {
	Success: boolean,
	Status: LoadStatus,
	Profile: Types.PlayerProfile?,
	ErrorMessage: string?,
}

export type SaveStatus =
	"SUCCESS"
	| "LOCK_LOST"
	| "INVALID_PROFILE"
	| "DATASTORE_UNAVAILABLE"
	| "RETRIES_EXHAUSTED"

export type SaveResult = {
	Success: boolean,
	Status: SaveStatus,
	ErrorMessage: string?,
}

local ProfileStore = {}

local SCOPE = "ProfileStore"
local customAdapter: DataStoreAdapter? = nil
local cachedStore: DataStore? = nil

local function getStore(): DataStoreAdapter?
	if customAdapter then
		return customAdapter
	end
	if not cachedStore then
		local ok, storeOrErr = pcall(function()
			return DataStoreService:GetDataStore(ProfileConfig.DataStoreName)
		end)
		if ok then
			cachedStore = storeOrErr :: DataStore
		else
			Logger.Error(SCOPE, "Failed to acquire DataStore '%s': %s", ProfileConfig.DataStoreName, tostring(storeOrErr))
			return nil
		end
	end
	return (cachedStore :: any) :: DataStoreAdapter
end

function ProfileStore.SetTestAdapter(adapter: DataStoreAdapter?)
	customAdapter = adapter
end

local function makeKey(userId: number): string
	return ProfileConfig.KeyPrefix .. tostring(userId)
end

local function isApiUnavailableError(errText: string): boolean
	return string.find(errText, "502", 1, true) ~= nil
		or string.find(errText, "API Services", 1, true) ~= nil
		or string.find(errText, "StudioAccessToApis", 1, true) ~= nil
end

local function retryUpdateAsync(
	store: DataStoreAdapter,
	key: string,
	transform: (any) -> any
): (boolean, any, string?)
	local lastErr = ""
	for attempt = 1, ProfileConfig.MaxRetries do
		local ok, result = pcall(function()
			return store:UpdateAsync(key, transform)
		end)

		if ok then
			return true, result, nil
		end

		lastErr = tostring(result)
		if isApiUnavailableError(lastErr) then
			return false, nil, lastErr
		end

		if attempt < ProfileConfig.MaxRetries then
			local delaySeconds = ProfileConfig.BaseRetryDelaySeconds * (2 ^ (attempt - 1))
			Logger.Warn(SCOPE, "UpdateAsync failed for '%s' (attempt %d/%d): %s. Retrying in %.2fs...", key, attempt, ProfileConfig.MaxRetries, lastErr, delaySeconds)
			task.wait(delaySeconds)
		end
	end

	return false, nil, lastErr
end

function ProfileStore.LoadAndLock(
	userId: number,
	username: string,
	sessionId: string,
	serverId: string,
	nowOverride: number?
): LoadResult
	local store = getStore()
	if not store then
		return {
			Success = false,
			Status = "DATASTORE_UNAVAILABLE",
			ErrorMessage = "DataStore is unavailable.",
		}
	end

	local now = nowOverride or os.time()
	local key = makeKey(userId)
	local abortStatus: LoadStatus? = nil
	local abortMessage: string? = nil

	local ok, updatedEnvelope, err = retryUpdateAsync(store, key, function(existing: any)
		abortStatus = nil
		abortMessage = nil

		if existing == nil then
			local freshProfile = ProfileSchema.CreateDefault(userId, username, now)
			local newEnvelope: Types.StoredProfileEnvelope = {
				SchemaVersion = ProfileConfig.CurrentSchemaVersion,
				Lock = {
					SessionId = sessionId,
					ServerId = serverId,
					AcquiredAt = now,
					LastHeartbeatAt = now,
					ExpiresAt = now + ProfileConfig.LockLeaseSeconds,
				},
				Profile = freshProfile,
			}
			return newEnvelope
		end

		if type(existing) ~= "table" or type(existing.Profile) ~= "table" then
			abortStatus = "CORRUPT_DATA"
			abortMessage = "Stored envelope is malformed; refusing to overwrite."
			return nil
		end

		local lock = existing.Lock
		if type(lock) == "table" then
			local lockSessionId = lock.SessionId
			local lockExpiresAt = lock.ExpiresAt
			if type(lockSessionId) == "string"
				and lockSessionId ~= sessionId
				and type(lockExpiresAt) == "number"
				and lockExpiresAt > now
			then
				abortStatus = "SESSION_LOCKED"
				abortMessage = string.format("Profile locked by session '%s' until %d.", lockSessionId, lockExpiresAt)
				return nil
			end
		end

		local migratedOk, validProfile, migrateErr = ProfileSchema.MigrateIfNeeded(existing.Profile)
		if not migratedOk or not validProfile then
			local isFuture = type(existing.Profile.SchemaVersion) == "number"
				and existing.Profile.SchemaVersion > ProfileConfig.CurrentSchemaVersion
			abortStatus = if isFuture then "INCOMPATIBLE_SCHEMA" else "CORRUPT_DATA"
			abortMessage = migrateErr or "Profile failed validation."
			return nil
		end

		-- Refresh username and lock lease atomically
		validProfile.Username = username
		validProfile.UpdatedAt = now

		local nextEnvelope: Types.StoredProfileEnvelope = {
			SchemaVersion = ProfileConfig.CurrentSchemaVersion,
			Lock = {
				SessionId = sessionId,
				ServerId = serverId,
				AcquiredAt = now,
				LastHeartbeatAt = now,
				ExpiresAt = now + ProfileConfig.LockLeaseSeconds,
			},
			Profile = validProfile,
		}
		return nextEnvelope
	end)

	if not ok then
		local errText = tostring(err)
		local status: LoadStatus = if isApiUnavailableError(errText) then "DATASTORE_UNAVAILABLE" else "RETRIES_EXHAUSTED"
		return {
			Success = false,
			Status = status,
			ErrorMessage = errText,
		}
	end

	if abortStatus ~= nil then
		return {
			Success = false,
			Status = abortStatus,
			ErrorMessage = abortMessage,
		}
	end

	if type(updatedEnvelope) ~= "table" or type(updatedEnvelope.Profile) ~= "table" then
		return {
			Success = false,
			Status = "CORRUPT_DATA",
			ErrorMessage = "UpdateAsync returned invalid envelope.",
		}
	end

	return {
		Success = true,
		Status = "SUCCESS",
		Profile = updatedEnvelope.Profile :: Types.PlayerProfile,
	}
end

function ProfileStore.SaveProfile(
	userId: number,
	sessionId: string,
	serverId: string,
	profile: Types.PlayerProfile,
	releaseLock: boolean,
	nowOverride: number?
): SaveResult
	local validation = ProfileSchema.ValidateProfile(profile)
	if not validation.Success then
		return {
			Success = false,
			Status = "INVALID_PROFILE",
			ErrorMessage = table.concat(validation.Errors, "; "),
		}
	end

	local store = getStore()
	if not store then
		return {
			Success = false,
			Status = "DATASTORE_UNAVAILABLE",
			ErrorMessage = "DataStore is unavailable.",
		}
	end

	local now = nowOverride or os.time()
	local key = makeKey(userId)
	local abortStatus: SaveStatus? = nil
	local abortMessage: string? = nil

	local ok, _, err = retryUpdateAsync(store, key, function(existing: any)
		abortStatus = nil
		abortMessage = nil

		if type(existing) == "table" then
			if type(existing.Lock) ~= "table" then
				abortStatus = "LOCK_LOST"
				abortMessage = string.format("Session lock missing for '%s'; refusing to overwrite.", sessionId)
				return nil
			end
			local lockSession = existing.Lock.SessionId
			if type(lockSession) ~= "string" or lockSession ~= sessionId then
				abortStatus = "LOCK_LOST"
				abortMessage = string.format("Session lock owned by '%s', cannot save for '%s'.", tostring(lockSession), sessionId)
				return nil
			end
		end

		profile.UpdatedAt = now
		local nextLock: Types.SessionLockInfo? = nil
		if not releaseLock then
			local acquiredAt = now
			if type(existing) == "table" and type(existing.Lock) == "table" and type(existing.Lock.AcquiredAt) == "number" then
				acquiredAt = existing.Lock.AcquiredAt
			end
			nextLock = {
				SessionId = sessionId,
				ServerId = serverId,
				AcquiredAt = acquiredAt,
				LastHeartbeatAt = now,
				ExpiresAt = now + ProfileConfig.LockLeaseSeconds,
			}
		end

		local nextEnvelope: Types.StoredProfileEnvelope = {
			SchemaVersion = ProfileConfig.CurrentSchemaVersion,
			Lock = nextLock,
			Profile = profile,
		}
		return nextEnvelope
	end)

	if not ok then
		local errText = tostring(err)
		local status: SaveStatus = if isApiUnavailableError(errText) then "DATASTORE_UNAVAILABLE" else "RETRIES_EXHAUSTED"
		return {
			Success = false,
			Status = status,
			ErrorMessage = errText,
		}
	end

	if abortStatus ~= nil then
		return {
			Success = false,
			Status = abortStatus,
			ErrorMessage = abortMessage,
		}
	end

	return {
		Success = true,
		Status = "SUCCESS",
	}
end

return ProfileStore
