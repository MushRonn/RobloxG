--!strict
--[[
	ServerBootstrap.server.luau
	Primary server entry point.
	Registers core services in deterministic order and executes Init -> Start lifecycle.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local Logger = require(Shared:WaitForChild("Utilities"):WaitForChild("Logger"))

local Core = ServerScriptService:WaitForChild("Core")
local ServicesFolder = ServerScriptService:WaitForChild("Services")
local ServiceManager = require(Core:WaitForChild("ServiceManager"))

local SCOPE = "ServerBootstrap"
local bootStart = os.clock()

Logger.Info(SCOPE, "Booting %s (%s)...", GameConfig.ProjectName, GameConfig.MilestoneVersion)

-- Register services in explicit dependency order (no circular dependencies).
ServiceManager.Register(require(ServicesFolder:WaitForChild("ConfigValidationService")))
ServiceManager.Register(require(ServicesFolder:WaitForChild("WorldService")))
ServiceManager.Register(require(ServicesFolder:WaitForChild("PlayerSessionService")))
ServiceManager.Register(require(ServicesFolder:WaitForChild("EconomyService")))
ServiceManager.Register(require(ServicesFolder:WaitForChild("CreatureCollectionService")))
ServiceManager.Register(require(ServicesFolder:WaitForChild("InventoryService")))
ServiceManager.Register(require(ServicesFolder:WaitForChild("RollService")))
ServiceManager.Register(require(ServicesFolder:WaitForChild("RollNetworkService")))
ServiceManager.Register(require(ServicesFolder:WaitForChild("CollectionNetworkService")))
ServiceManager.Register(require(ServicesFolder:WaitForChild("CompanionService")))

ServiceManager.InitAll()
ServiceManager.StartAll()

local bootElapsedMs = (os.clock() - bootStart) * 1000
Logger.Info(SCOPE, "Server bootstrap complete in %.2f ms.", bootElapsedMs)
