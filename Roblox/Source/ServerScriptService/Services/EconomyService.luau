--!strict
--[[
	EconomyService.luau
	Server-authoritative currency management for Coins and EventTokens.
	Never trusts client values, enforces positive integer amounts, and prevents negative balances.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Utilities = Shared:WaitForChild("Utilities")

local Types = require(Shared:WaitForChild("Types"))
local ProfileConfig = require(Config:WaitForChild("ProfileConfig"))
local Logger = require(Utilities:WaitForChild("Logger"))

local ServicesFolder = ServerScriptService:WaitForChild("Services")
local PlayerSessionService = require(ServicesFolder:WaitForChild("PlayerSessionService"))

local EconomyService = {
	Name = "EconomyService",
}

local SCOPE = "EconomyService"
local VALID_CURRENCIES: { [string]: boolean } = {
	Coins = true,
	EventTokens = true,
}

local function isValidCurrencyId(currencyId: any): boolean
	return type(currencyId) == "string" and VALID_CURRENCIES[currencyId] == true
end

local function isValidPositiveAmount(amount: any): boolean
	return type(amount) == "number"
		and amount == amount
		and amount ~= math.huge
		and amount ~= -math.huge
		and amount > 0
		and amount == math.floor(amount)
end

function EconomyService.GetBalance(player: Player, currencyId: Types.CurrencyId): number?
	if not isValidCurrencyId(currencyId) then
		return nil
	end

	local profile = PlayerSessionService.GetProfile(player)
	if not profile then
		return nil
	end

	return (profile :: any)[currencyId] :: number
end

function EconomyService.CanAfford(player: Player, currencyId: Types.CurrencyId, amount: number): boolean
	if not isValidPositiveAmount(amount) then
		return false
	end

	local balance = EconomyService.GetBalance(player, currencyId)
	if balance == nil then
		return false
	end

	return balance >= amount
end

function EconomyService.AddCurrency(
	player: Player,
	currencyId: Types.CurrencyId,
	amount: number,
	reason: string?
): (boolean, number?, string?)
	if not isValidCurrencyId(currencyId) then
		return false, nil, string.format("Invalid currency '%s'.", tostring(currencyId))
	end

	if not isValidPositiveAmount(amount) then
		return false, nil, "Amount must be a positive integer."
	end

	local profile = PlayerSessionService.GetProfile(player)
	if not profile then
		return false, nil, "Player session is not active."
	end

	local current = (profile :: any)[currencyId] :: number
	local nextBalance = current + amount
	if nextBalance > ProfileConfig.MaxCurrencyBalance then
		return false, current, "Currency balance would exceed MaxCurrencyBalance."
	end

	;(profile :: any)[currencyId] = nextBalance
	PlayerSessionService.MarkDirty(player)

	Logger.Debug(
		SCOPE,
		"+%d %s for %s (%d) -> %d [%s]",
		amount,
		currencyId,
		player.Name,
		player.UserId,
		nextBalance,
		reason or "unspecified"
	)

	return true, nextBalance, nil
end

function EconomyService.SpendCurrency(
	player: Player,
	currencyId: Types.CurrencyId,
	amount: number,
	reason: string?
): (boolean, number?, string?)
	if not isValidCurrencyId(currencyId) then
		return false, nil, string.format("Invalid currency '%s'.", tostring(currencyId))
	end

	if not isValidPositiveAmount(amount) then
		return false, nil, "Amount must be a positive integer."
	end

	local profile = PlayerSessionService.GetProfile(player)
	if not profile then
		return false, nil, "Player session is not active."
	end

	local current = (profile :: any)[currencyId] :: number
	if current < amount then
		return false, current, "Insufficient balance."
	end

	local nextBalance = current - amount
	;(profile :: any)[currencyId] = nextBalance
	PlayerSessionService.MarkDirty(player)

	Logger.Debug(
		SCOPE,
		"-%d %s for %s (%d) -> %d [%s]",
		amount,
		currencyId,
		player.Name,
		player.UserId,
		nextBalance,
		reason or "unspecified"
	)

	return true, nextBalance, nil
end

function EconomyService:Init()
	Logger.Info(SCOPE, "EconomyService initialized (Currencies: Coins, EventTokens).")
end

return EconomyService
