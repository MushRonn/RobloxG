--!strict
--[[
	RollNetworkService.luau
	Server-side networking bridge for creature rolling.
	Creates ReplicatedStorage.Remotes.{RollRequest, RollResult, RollStateSync} once.
	Validates all client payloads and delegates exclusively to RollService.
	Never broadcasts one player's roll result to other players.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Utilities = Shared:WaitForChild("Utilities")
local Network = Shared:WaitForChild("Network")

local Types = require(Shared:WaitForChild("Types"))
local RemoteNames = require(Network:WaitForChild("RemoteNames"))
local Logger = require(Utilities:WaitForChild("Logger"))

local ServicesFolder = ServerScriptService:WaitForChild("Services")
local PlayerSessionService = require(ServicesFolder:WaitForChild("PlayerSessionService"))
local RollService = require(ServicesFolder:WaitForChild("RollService"))

local RollNetworkService = {
	Name = "RollNetworkService",
}

local SCOPE = "RollNetworkService"

local rollRequestRemote: RemoteEvent? = nil
local rollResultRemote: RemoteEvent? = nil
local rollStateSyncRemote: RemoteEvent? = nil

local function getOrCreateRemoteEvent(parent: Instance, name: string): RemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing then
		if existing:IsA("RemoteEvent") then
			return existing
		end
		existing:Destroy()
	end

	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function sanitizeResult(result: Types.RollResult): { [string]: any }
	return {
		Success = result.Success,
		RollMode = result.RollMode,
		ErrorCode = result.ErrorCode,
		ErrorMessage = result.ErrorMessage,
		DefinitionId = result.DefinitionId,
		DisplayName = result.DisplayName,
		Rarity = result.Rarity,
		PrimaryType = result.PrimaryType,
		SecondaryType = result.SecondaryType,
		UniqueId = result.UniqueId,
		Level = result.Level,
		RemainingBonusRolls = result.RemainingBonusRolls,
		NextFreeRollAt = result.NextFreeRollAt,
		RemainingCooldownSeconds = result.RemainingCooldownSeconds,
		ServerTime = os.time(),
	}
end

function RollNetworkService.HandleRollRequest(player: Player, payload: any): { [string]: any }
	if type(payload) ~= "table" then
		return sanitizeResult({
			Success = false,
			ErrorCode = "INVALID_REQUEST",
			ErrorMessage = "Malformed roll request.",
		})
	end

	local rollMode = payload.RollMode
	if rollMode ~= "Free" and rollMode ~= "Bonus" then
		return sanitizeResult({
			Success = false,
			ErrorCode = "INVALID_ROLL_MODE",
			ErrorMessage = "Invalid roll mode.",
		})
	end

	local requestId = payload.RequestId
	if type(requestId) ~= "string" or #requestId == 0 or #requestId > 64 then
		return sanitizeResult({
			Success = false,
			RollMode = rollMode,
			ErrorCode = "INVALID_REQUEST",
			ErrorMessage = "Invalid request identifier.",
		})
	end

	local result = RollService.Roll(player, rollMode, {
		RequestId = requestId,
	})

	return sanitizeResult(result)
end

function RollNetworkService.BuildStateSnapshot(player: Player): { [string]: any }?
	if not PlayerSessionService.IsSessionActive(player) then
		return nil
	end

	return {
		BonusRolls = RollService.GetBonusRolls(player),
		NextFreeRollAt = RollService.GetNextFreeRollAt(player),
		RemainingCooldownSeconds = RollService.GetRemainingCooldown(player),
		ServerTime = os.time(),
	}
end

function RollNetworkService:Init()
	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotesFolder then
		local folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
		remotesFolder = folder
	end

	rollRequestRemote = getOrCreateRemoteEvent(remotesFolder :: Instance, RemoteNames.RollRequest)
	rollResultRemote = getOrCreateRemoteEvent(remotesFolder :: Instance, RemoteNames.RollResult)
	rollStateSyncRemote = getOrCreateRemoteEvent(remotesFolder :: Instance, RemoteNames.RollStateSync)

	Logger.Info(SCOPE, "RollNetworkService remotes initialized.")
end

function RollNetworkService:Start()
	if rollRequestRemote and rollResultRemote then
		local resultRemote = rollResultRemote
		rollRequestRemote.OnServerEvent:Connect(function(player: Player, payload: any)
			if player.Parent == nil then
				return
			end
			local response = RollNetworkService.HandleRollRequest(player, payload)
			if player.Parent ~= nil then
				resultRemote:FireClient(player, response)
			end
		end)
	end

	if rollStateSyncRemote then
		local syncRemote = rollStateSyncRemote
		syncRemote.OnServerEvent:Connect(function(player: Player)
			if player.Parent == nil then
				return
			end
			local snapshot = RollNetworkService.BuildStateSnapshot(player)
			if snapshot and player.Parent ~= nil then
				syncRemote:FireClient(player, snapshot)
			end
		end)
	end

	Logger.Info(SCOPE, "RollNetworkService listening for roll requests.")
end

return RollNetworkService
