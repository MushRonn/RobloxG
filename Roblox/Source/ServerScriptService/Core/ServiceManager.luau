--!strict
--[[
	ServiceManager.luau
	Server-side service lifecycle manager.
	Enforces predictable registration, Init -> Start ordering, and structured error handling.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Logger = require(Shared:WaitForChild("Utilities"):WaitForChild("Logger"))

export type LifecycleState = "IDLE" | "INITIALIZING" | "INITIALIZED" | "STARTING" | "STARTED"

local ServiceManager = {}

local SCOPE = "ServiceManager"
local registeredOrder: { Types.ServiceDefinition } = {}
local registeredByName: { [string]: Types.ServiceDefinition } = {}
local currentState: LifecycleState = "IDLE"

function ServiceManager.GetState(): LifecycleState
	return currentState
end

function ServiceManager.Register(service: Types.ServiceDefinition)
	if currentState ~= "IDLE" then
		error(string.format("[%s] Cannot register service '%s' while state is '%s'.", SCOPE, tostring(service.Name), currentState))
	end

	if type(service) ~= "table" or type(service.Name) ~= "string" or service.Name == "" then
		error(string.format("[%s] Service must be a table with a non-empty Name.", SCOPE))
	end

	if registeredByName[service.Name] then
		error(string.format("[%s] Duplicate service registration for '%s'.", SCOPE, service.Name))
	end

	registeredByName[service.Name] = service
	table.insert(registeredOrder, service)
	Logger.Debug(SCOPE, "Registered service '%s' (order #%d).", service.Name, #registeredOrder)
end

function ServiceManager.GetService(name: string): Types.ServiceDefinition?
	return registeredByName[name]
end

function ServiceManager.GetRegisteredNames(): { string }
	local names: { string } = {}
	for _, service in ipairs(registeredOrder) do
		table.insert(names, service.Name)
	end
	return names
end

local function invokePhase(phaseName: "Init" | "Start")
	for _, service in ipairs(registeredOrder) do
		local fn = (service :: any)[phaseName]
		if type(fn) == "function" then
			local startClock = os.clock()
			local ok, err = xpcall(function()
				fn(service)
			end, debug.traceback)

			if not ok then
				Logger.Error(SCOPE, "Service '%s' failed during %s:\n%s", service.Name, phaseName, tostring(err))
				error(string.format("Service '%s' failed during %s: %s", service.Name, phaseName, tostring(err)))
			end

			local elapsedMs = (os.clock() - startClock) * 1000
			Logger.Debug(SCOPE, "%s.%s() completed in %.2f ms.", service.Name, phaseName, elapsedMs)
		end
	end
end

function ServiceManager.InitAll()
	if currentState ~= "IDLE" then
		error(string.format("[%s] InitAll() called in invalid state '%s'.", SCOPE, currentState))
	end

	currentState = "INITIALIZING"
	Logger.Info(SCOPE, "Initializing %d server service(s)...", #registeredOrder)
	invokePhase("Init")
	currentState = "INITIALIZED"
	Logger.Info(SCOPE, "All server services initialized.")
end

function ServiceManager.StartAll()
	if currentState ~= "INITIALIZED" then
		error(string.format("[%s] StartAll() called in invalid state '%s' (expected INITIALIZED).", SCOPE, currentState))
	end

	currentState = "STARTING"
	Logger.Info(SCOPE, "Starting %d server service(s)...", #registeredOrder)
	invokePhase("Start")
	currentState = "STARTED"
	Logger.Info(SCOPE, "All server services started.")
end

return ServiceManager
