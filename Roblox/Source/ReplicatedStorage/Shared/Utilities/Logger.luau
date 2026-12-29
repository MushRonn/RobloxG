--!strict
--[[
	Logger.luau
	Lightweight structured diagnostic logger for server and client modules.
]]

export type LogLevel = "DEBUG" | "INFO" | "WARN" | "ERROR"

local Logger = {}

local DEBUG_ENABLED = true

local function formatMessage(level: LogLevel, scope: string, message: string): string
	return string.format("[%s][%s] %s", level, scope, message)
end

function Logger.SetDebugEnabled(enabled: boolean)
	DEBUG_ENABLED = enabled
end

function Logger.Debug(scope: string, message: string, ...: any)
	if not DEBUG_ENABLED then
		return
	end
	local formatted = if select("#", ...) > 0 then string.format(message, ...) else message
	print(formatMessage("DEBUG", scope, formatted))
end

function Logger.Info(scope: string, message: string, ...: any)
	local formatted = if select("#", ...) > 0 then string.format(message, ...) else message
	print(formatMessage("INFO", scope, formatted))
end

function Logger.Warn(scope: string, message: string, ...: any)
	local formatted = if select("#", ...) > 0 then string.format(message, ...) else message
	warn(formatMessage("WARN", scope, formatted))
end

function Logger.Error(scope: string, message: string, ...: any)
	local formatted = if select("#", ...) > 0 then string.format(message, ...) else message
	warn(formatMessage("ERROR", scope, formatted))
end

return table.freeze(Logger)
