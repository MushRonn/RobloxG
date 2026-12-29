--!strict
--[[
	Task002_DataFoundationTests.luau
	Unit & Mock DataStore tests for Task 002 (runnable inside Roblox Studio).
	Uses an in-memory mock DataStore adapter via ProfileStore.SetTestAdapter().
	Does NOT test live Roblox DataStoreService network persistence.
]]

local ServerScriptService = game:GetService("ServerScriptService")

local DataFolder = ServerScriptService:WaitForChild("Data")
local ProfileSchema = require(DataFolder:WaitForChild("ProfileSchema"))
local ProfileStore = require(DataFolder:WaitForChild("ProfileStore"))

local Tests = {}

local function createMockAdapter()
	local storage: { [string]: any } = {}
	local adapter = {}

	function adapter:UpdateAsync(key: string, transform: (any) -> any)
		local nextValue = transform(storage[key])
		if nextValue ~= nil then
			storage[key] = nextValue
		end
		return storage[key], nil
	end

	return adapter, storage
end

function Tests.RunAll(): (boolean, { string })
	local failures: { string } = {}

	local function check(name: string, condition: boolean, detail: string?)
		if not condition then
			table.insert(failures, string.format("[FAIL] %s: %s", name, detail or "assertion failed"))
		end
	end

	-- 1. ProfileSchema default & validation
	local defaultProfile = ProfileSchema.CreateDefault(12345, "TestPlayer", 1000)
	local valResult = ProfileSchema.ValidateProfile(defaultProfile)
	check("CreateDefault validates", valResult.Success, table.concat(valResult.Errors, "; "))
	check("Default Coins == 0", defaultProfile.Coins == 0)
	check("Default EventTokens == 0", defaultProfile.EventTokens == 0)

	-- 2. Corrupt & future schema rejection
	local badProfile = ProfileSchema.CreateDefault(12345, "TestPlayer", 1000)
	badProfile.Coins = -10
	check("Rejects negative Coins", not ProfileSchema.ValidateProfile(badProfile).Success)

	local futureProfile = ProfileSchema.CreateDefault(12345, "TestPlayer", 1000)
	futureProfile.SchemaVersion = 999
	local migOk = ProfileSchema.MigrateIfNeeded(futureProfile)
	check("Rejects future SchemaVersion", not migOk)

	-- 3. Mock DataStore LoadAndLock, Session Lock conflict, Expiry recovery, & SaveProfile
	local mockAdapter, rawStorage = createMockAdapter()
	ProfileStore.SetTestAdapter(mockAdapter)

	local load1 = ProfileStore.LoadAndLock(101, "Alice", "sess-A", "srv-1", 1000)
	check("Mock LoadAndLock fresh profile succeeds", load1.Success and load1.Profile ~= nil)

	-- Concurrent session before expiry must be blocked
	local loadConflict = ProfileStore.LoadAndLock(101, "Alice", "sess-B", "srv-2", 1050)
	check("Blocks concurrent session while lock active", not loadConflict.Success and loadConflict.Status == "SESSION_LOCKED")

	-- Expired lock recovery must succeed
	local loadRecovered = ProfileStore.LoadAndLock(101, "Alice", "sess-B", "srv-2", 2000)
	check("Recovers expired session lock", loadRecovered.Success and loadRecovered.Status == "SUCCESS")

	-- Old session saving after lock lost must fail with LOCK_LOST
	if load1.Profile then
		local staleSave = ProfileStore.SaveProfile(101, "sess-A", "srv-1", load1.Profile, true, 2005)
		check("Rejects save when lock lost", not staleSave.Success and staleSave.Status == "LOCK_LOST")
	end

	-- Corrupt DataStore entry must NOT be overwritten
	rawStorage["Player_202"] = "corrupted_string"
	local corruptLoad = ProfileStore.LoadAndLock(202, "Bob", "sess-C", "srv-1", 1000)
	check("Rejects corrupt data without overwriting", not corruptLoad.Success and corruptLoad.Status == "CORRUPT_DATA")
	check("Preserves corrupt raw entry", rawStorage["Player_202"] == "corrupted_string")

	ProfileStore.SetTestAdapter(nil)

	return #failures == 0, failures
end

return Tests
