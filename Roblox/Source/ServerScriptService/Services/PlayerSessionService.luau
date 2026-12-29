--!strict
--[[
	PlayerSessionService.luau
	Server-authoritative player session & DataStore persistence lifecycle manager.
	- Loads & locks profiles atomically via ProfileStore.
	- Prevents players from entering gameplay with unsaved default profiles if loading fails.
	- Runs periodic autosave (refreshing session locks), departure saves, and BindToClose shutdown saves.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Utilities = Shared:WaitForChild("Utilities")

local Types = require(Shared:WaitForChild("Types"))
local ProfileConfig = require(Config:WaitForChild("ProfileConfig"))
local Logger = require(Utilities:WaitForChild("Logger"))

local DataFolder = ServerScriptService:WaitForChild("Data")
local ProfileStore = require(DataFolder:WaitForChild("ProfileStore"))

export type SessionState = "LOADING" | "ACTIVE" | "SAVING" | "CLOSED"

export type PlayerSession = {
	UserId: number,
	Username: string,
	SessionId: string,
	State: SessionState,
	JoinedAt: number,
	Dirty: boolean,
	IsSaving: boolean,
	Profile: Types.PlayerProfile?,
}

local PlayerSessionService = {
	Name = "PlayerSessionService",
}

local SCOPE = "PlayerSessionService"
local SERVER_ID = if game.JobId ~= "" then game.JobId else HttpService:GenerateGUID(false)

local activeSessions: { [number]: PlayerSession } = {}
local connections: { RBXScriptConnection } = {}
local isShuttingDown = false

local function saveSessionInternal(session: PlayerSession, releaseLock: boolean): boolean
	if (session.State ~= "ACTIVE" and session.State ~= "SAVING") or not session.Profile then
		return false
	end

	if session.IsSaving then
		if not releaseLock then
			Logger.Debug(SCOPE, "Save already in progress for %s (%d); skipping duplicate autosave.", session.Username, session.UserId)
			return false
		end

		-- Wait for in-flight autosave to finish before performing the final releaseLock save
		local waitDeadline = os.clock() + 10
		while session.IsSaving and os.clock() < waitDeadline do
			task.wait(0.05)
		end

		if session.IsSaving then
			Logger.Warn(SCOPE, "In-flight save did not finish in time for %s (%d); proceeding with final save.", session.Username, session.UserId)
		end
	end

	if session.State == "CLOSED" then
		return true
	end

	session.IsSaving = true
	if releaseLock then
		session.State = "SAVING"
	end

	local result = ProfileStore.SaveProfile(
		session.UserId,
		session.SessionId,
		SERVER_ID,
		session.Profile,
		releaseLock
	)

	session.IsSaving = false

	if result.Success then
		session.Dirty = false
		if releaseLock then
			session.State = "CLOSED"
		end
		Logger.Info(SCOPE, "Saved profile for %s (%d) [releaseLock=%s].", session.Username, session.UserId, tostring(releaseLock))
		return true
	else
		if result.Status == "LOCK_LOST" then
			session.State = "CLOSED"
			if activeSessions[session.UserId] == session then
				activeSessions[session.UserId] = nil
			end
			local player = Players:GetPlayerByUserId(session.UserId)
			if player then
				player:Kick("Your session lock was lost to another server. Please rejoin.")
			end
		elseif releaseLock and session.State == "SAVING" then
			session.State = "ACTIVE"
		end
		Logger.Error(
			SCOPE,
			"Failed to save profile for %s (%d): [%s] %s",
			session.Username,
			session.UserId,
			result.Status,
			tostring(result.ErrorMessage)
		)
		return false
	end
end

local function onPlayerAdded(player: Player)
	if isShuttingDown then
		player:Kick("Server is shutting down. Please rejoin.")
		return
	end

	if activeSessions[player.UserId] then
		Logger.Warn(SCOPE, "Duplicate PlayerAdded for %s (%d); ignoring.", player.Name, player.UserId)
		return
	end

	local sessionId = HttpService:GenerateGUID(false)
	local session: PlayerSession = {
		UserId = player.UserId,
		Username = player.Name,
		SessionId = sessionId,
		State = "LOADING",
		JoinedAt = os.time(),
		Dirty = false,
		IsSaving = false,
		Profile = nil,
	}
	activeSessions[player.UserId] = session

	local loadResult = ProfileStore.LoadAndLock(player.UserId, player.Name, sessionId, SERVER_ID)

	-- Check if player left or server is shutting down while loading
	if player.Parent == nil or isShuttingDown then
		if loadResult.Success and loadResult.Profile then
			ProfileStore.SaveProfile(player.UserId, sessionId, SERVER_ID, loadResult.Profile, true)
		end
		if activeSessions[player.UserId] == session then
			activeSessions[player.UserId] = nil
		end
		return
	end

	if not loadResult.Success or not loadResult.Profile then
		if activeSessions[player.UserId] == session then
			activeSessions[player.UserId] = nil
		end
		Logger.Error(
			SCOPE,
			"Profile load failed for %s (%d): [%s] %s. Kicking player to protect data integrity.",
			player.Name,
			player.UserId,
			loadResult.Status,
			tostring(loadResult.ErrorMessage)
		)
		player:Kick("Your player data could not be loaded safely right now. Please rejoin in a moment.")
		return
	end

	session.Profile = loadResult.Profile
	session.State = "ACTIVE"
	Logger.Info(
		SCOPE,
		"Session ACTIVE for %s (%d) [SchemaVersion=%d].",
		player.Name,
		player.UserId,
		loadResult.Profile.SchemaVersion
	)
end

local function onPlayerRemoving(player: Player)
	local session = activeSessions[player.UserId]
	if not session then
		return
	end

	if session.State == "ACTIVE" then
		saveSessionInternal(session, true)
	end

	activeSessions[player.UserId] = nil
	Logger.Info(SCOPE, "Session cleared for %s (%d).", player.Name, player.UserId)
end

local function onBindToClose()
	isShuttingDown = true
	Logger.Info(SCOPE, "Server shutting down; saving all active player profiles...")

	local pendingCount = 0
	for _, session in pairs(activeSessions) do
		if session.State == "ACTIVE" then
			pendingCount += 1
			task.spawn(function()
				saveSessionInternal(session, true)
				pendingCount -= 1
			end)
		end
	end

	local function hasInFlightSaves(): boolean
		if pendingCount > 0 then
			return true
		end
		for _, session in pairs(activeSessions) do
			if session.IsSaving then
				return true
			end
		end
		return false
	end

	local deadline = os.clock() + ProfileConfig.ShutdownSaveTimeoutSeconds
	while hasInFlightSaves() and os.clock() < deadline do
		task.wait(0.1)
	end

	if hasInFlightSaves() then
		Logger.Warn(SCOPE, "Shutdown save timeout reached with %d pending profile(s).", pendingCount)
	else
		Logger.Info(SCOPE, "All active profiles saved cleanly before shutdown.")
	end
end

function PlayerSessionService.GetSession(player: Player): PlayerSession?
	return activeSessions[player.UserId]
end

function PlayerSessionService.IsSessionActive(player: Player): boolean
	local session = activeSessions[player.UserId]
	return session ~= nil and session.State == "ACTIVE" and session.Profile ~= nil
end

function PlayerSessionService.GetProfile(player: Player): Types.PlayerProfile?
	local session = activeSessions[player.UserId]
	if session and session.State == "ACTIVE" then
		return session.Profile
	end
	return nil
end

function PlayerSessionService.MarkDirty(player: Player)
	local session = activeSessions[player.UserId]
	if session and session.State == "ACTIVE" then
		session.Dirty = true
	end
end

function PlayerSessionService.GetActiveSessionCount(): number
	local count = 0
	for _, session in pairs(activeSessions) do
		if session.State == "ACTIVE" then
			count += 1
		end
	end
	return count
end

function PlayerSessionService:Start()
	table.insert(connections, Players.PlayerAdded:Connect(function(player)
		task.spawn(onPlayerAdded, player)
	end))
	table.insert(connections, Players.PlayerRemoving:Connect(onPlayerRemoving))

	game:BindToClose(onBindToClose)

	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end

	-- Periodic autosave loop (also refreshes session lock leases)
	task.spawn(function()
		while not isShuttingDown do
			task.wait(ProfileConfig.AutosaveIntervalSeconds)
			if isShuttingDown then
				break
			end
			for _, session in pairs(activeSessions) do
				if session.State == "ACTIVE" then
					task.spawn(saveSessionInternal, session, false)
				end
			end
		end
	end)

	Logger.Info(SCOPE, "PlayerSessionService started (autosave=%ds, lockLease=%ds).", ProfileConfig.AutosaveIntervalSeconds, ProfileConfig.LockLeaseSeconds)
end

return PlayerSessionService
