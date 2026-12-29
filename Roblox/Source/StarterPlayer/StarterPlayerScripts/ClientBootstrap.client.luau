--!strict
--[[
	ClientBootstrap.client.luau
	Minimal client entry point.
	Client has presentation/input responsibilities only and zero authority over gameplay state.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Utilities = Shared:WaitForChild("Utilities")

local GameConfig = require(Config:WaitForChild("GameConfig"))
local Logger = require(Utilities:WaitForChild("Logger"))
local RollController = require(script.Parent:WaitForChild("RollUI"):WaitForChild("RollController"))

local SCOPE = "ClientBootstrap"

Logger.Info(SCOPE, "Client initialized for %s (%s). Starting RollController...", GameConfig.ProjectName, GameConfig.MilestoneVersion)

local ok, err = xpcall(function()
	RollController.Start()
end, debug.traceback)

if not ok then
	Logger.Error(SCOPE, "RollController.Start() failed:\n%s", tostring(err))
else
	Logger.Info(SCOPE, "RollController started successfully.")
end
