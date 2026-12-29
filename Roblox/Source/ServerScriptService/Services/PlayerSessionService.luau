--!strict
--[[
	PlayerSessionService.luau
	Minimal server-authoritative player session registry.
	Prepares player lifecycle hooks for future DataStore persistence, plots, currency, and inventory.
	Does NOT implement DataStore persistence or gameplay state yet.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logger = require(Shared:WaitForChild("Utilities"):WaitForChild("Logger"))

export type PlayerSession = {
	UserId: number,
	Username: string,
	JoinedAt: number,
}

local PlayerSessionService = {
	Name = "PlayerSessionService",
}

local SCOPE = "PlayerSessionService"
local activeSessions: { [number]: PlayerSession } = {}
local connections: { RBXScriptConnection } = {}

local function onPlayerAdded(player: Player)
	if activeSessions[player.UserId] then
		Logger.Warn(SCOPE, "Session already exists for %s (%d); refreshing.", player.Name, player.UserId)
	end

	activeSessions[player.UserId] = {
		UserId = player.UserId,
		Username = player.Name,
		JoinedAt = os.time(),
	}

	Logger.Info(SCOPE, "Session registered for player %s (%d).", player.Name, player.UserId)
end

local function onPlayerRemoving(player: Player)
	if activeSessions[player.UserId] then
		activeSessions[player.UserId] = nil
		Logger.Info(SCOPE, "Session cleared for player %s (%d).", player.Name, player.UserId)
	end
end

function PlayerSessionService.GetSession(player: Player): PlayerSession?
	return activeSessions[player.UserId]
end

function PlayerSessionService.GetActiveSessionCount(): number
	local count = 0
	for _ in pairs(activeSessions) do
		count += 1
	end
	return count
end

function PlayerSessionService:Start()
	table.insert(connections, Players.PlayerAdded:Connect(onPlayerAdded))
	table.insert(connections, Players.PlayerRemoving:Connect(onPlayerRemoving))

	for _, player in ipairs(Players:GetPlayers()) do
		onPlayerAdded(player)
	end

	Logger.Info(SCOPE, "PlayerSessionService listening for player connections.")
end

return PlayerSessionService
