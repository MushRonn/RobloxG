--!strict
--[[
	RollNetworkClient.luau
	Client-side network wrapper for creature rolling.
	Validates incoming server responses before passing them to RollController.
]]

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = Shared:WaitForChild("Network")

local Types = require(Shared:WaitForChild("Types"))
local RemoteNames = require(Network:WaitForChild("RemoteNames"))

export type StateSyncPayload = {
	BonusRolls: number,
	NextFreeRollAt: number,
	RemainingCooldownSeconds: number,
	ServerTime: number,
}

local RollNetworkClient = {}

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local rollRequestRemote = remotesFolder:WaitForChild(RemoteNames.RollRequest) :: RemoteEvent
local rollResultRemote = remotesFolder:WaitForChild(RemoteNames.RollResult) :: RemoteEvent
local rollStateSyncRemote = remotesFolder:WaitForChild(RemoteNames.RollStateSync) :: RemoteEvent

local connections: { RBXScriptConnection } = {}

local function isValidResultPayload(data: any): boolean
	if type(data) ~= "table" then
		return false
	end
	if type(data.Success) ~= "boolean" then
		return false
	end
	if data.Success then
		return type(data.DefinitionId) == "string"
			and type(data.DisplayName) == "string"
			and type(data.Rarity) == "string"
			and type(data.PrimaryType) == "string"
	end
	return true
end

local function isValidStatePayload(data: any): boolean
	return type(data) == "table"
		and type(data.BonusRolls) == "number"
		and type(data.NextFreeRollAt) == "number"
		and type(data.ServerTime) == "number"
end

function RollNetworkClient.SendRollRequest(rollMode: Types.RollMode): string
	local requestId = HttpService:GenerateGUID(false)
	rollRequestRemote:FireServer({
		RollMode = rollMode,
		RequestId = requestId,
	})
	return requestId
end

function RollNetworkClient.RequestStateSync()
	rollStateSyncRemote:FireServer()
end

function RollNetworkClient.Connect(
	onRollResult: (any) -> (),
	onStateSync: (StateSyncPayload) -> ()
)
	RollNetworkClient.Disconnect()

	table.insert(
		connections,
		rollResultRemote.OnClientEvent:Connect(function(payload: any)
			if isValidResultPayload(payload) then
				onRollResult(payload)
			else
				onRollResult({
					Success = false,
					ErrorCode = "UNEXPECTED_RESPONSE",
					ErrorMessage = "Received an unexpected response from the server.",
				})
			end
		end)
	)

	table.insert(
		connections,
		rollStateSyncRemote.OnClientEvent:Connect(function(payload: any)
			if isValidStatePayload(payload) then
				onStateSync(payload :: StateSyncPayload)
			end
		end)
	)
end

function RollNetworkClient.Disconnect()
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
end

return RollNetworkClient
