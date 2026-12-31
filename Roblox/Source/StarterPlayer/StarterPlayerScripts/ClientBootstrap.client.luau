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
local CollectionController = require(script.Parent:WaitForChild("CollectionUI"):WaitForChild("CollectionController"))
local CompanionAnimationController = require(script.Parent:WaitForChild("CompanionAnimation"):WaitForChild("CompanionAnimationController"))

local SCOPE = "ClientBootstrap"

Logger.Info(SCOPE, "Client initialized for %s (%s). Starting UI controllers...", GameConfig.ProjectName, GameConfig.MilestoneVersion)

local ok, err = xpcall(function()
	RollController.Start()
	CollectionController.Start()
	CompanionAnimationController.Start()

	RollController.SetOnRollSuccess(function(result)
		CollectionController.OnCreatureRolled(result)
	end)

	RollController.SetOnOpenCallback(function()
		CollectionController.SetVisible(false)
	end)

	CollectionController.SetOnOpenCallback(function()
		RollController.SetVisible(false)
	end)
end, debug.traceback)

if not ok then
	Logger.Error(SCOPE, "Client UI startup failed:\n%s", tostring(err))
else
	Logger.Info(SCOPE, "RollController, CollectionController, and CompanionAnimationController started successfully.")
end
