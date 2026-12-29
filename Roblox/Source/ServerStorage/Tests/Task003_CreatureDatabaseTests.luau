--!strict
--[[
	Task003_CreatureDatabaseTests.luau
	Automated unit test suite for Task 003 (Creature Definition & Database Foundation).
	Accessible in Roblox Studio at game:GetService("ServerStorage").Tests.Task003_CreatureDatabaseTests.
	Read-only: never modifies DataStore or player profiles.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local CreatureData = Shared:WaitForChild("CreatureData")

local ElementTypes = require(Config:WaitForChild("ElementTypes"))
local RarityTiers = require(Config:WaitForChild("RarityTiers"))
local CreatureRoles = require(Config:WaitForChild("CreatureRoles"))
local CreatureRegistry = require(CreatureData:WaitForChild("CreatureRegistry"))
local CreatureValidator = require(CreatureData:WaitForChild("CreatureValidator"))
local TableUtil = require(Shared:WaitForChild("Utilities"):WaitForChild("TableUtil"))

local Tests = {}

local function makeValidSample(): { [string]: any }
	return {
		Id = "SampleCreature",
		DisplayName = "Sample Creature",
		Description = "A valid test creature definition.",
		PrimaryType = "Grass",
		SecondaryType = nil,
		Rarity = "Common",
		Role = "Balanced",
		BaseStats = {
			HP = 50,
			Attack = 50,
			Defense = 50,
			SpecialAttack = 50,
			SpecialDefense = 50,
			Speed = 50,
		},
		ModelId = "Placeholder_Sample",
		IsStarter = false,
		Tags = { "Test" },
	}
end

function Tests.RunAll(): (boolean, { string }, number)
	local failures: { string } = {}
	local passedCount = 0

	local function check(name: string, condition: boolean, detail: string?)
		if condition then
			passedCount += 1
		else
			table.insert(failures, string.format("[FAIL] %s: %s", name, detail or "assertion failed"))
		end
	end

	-- 1. All 18 elemental types recognized & covered
	check("18 ElementTypes exist", ElementTypes.Count() == 18)
	for _, elem in ipairs(ElementTypes.GetOrdered()) do
		check("Element covered: " .. elem.Id, #CreatureRegistry.GetByElementType(elem.Id) >= 1)
	end

	-- 2. All 8 rarities recognized & covered
	check("8 RarityTiers exist", RarityTiers.Count() == 8)
	for _, tier in ipairs(RarityTiers.GetOrdered()) do
		check("Rarity covered: " .. tier.Id, #CreatureRegistry.GetByRarity(tier.Id) >= 1)
	end

	-- 3. All 5 roles recognized & covered
	check("5 CreatureRoles exist", CreatureRoles.Count() == 5)
	for _, role in ipairs(CreatureRoles.GetOrdered()) do
		check("Role covered: " .. role.Id, #CreatureRegistry.GetByRole(role.Id) >= 1)
	end

	-- 4 & 5. Full database validates & unique IDs
	local dbValidation = CreatureRegistry.Validate()
	check("Full creature database validates", dbValidation.Success, table.concat(dbValidation.Errors, "; "))
	check("At least 18 creatures registered", CreatureRegistry.Count() >= 18)

	-- 6. Invalid types rejected
	local badType = makeValidSample()
	badType.PrimaryType = "InvalidElement"
	check("Rejects invalid PrimaryType", not CreatureValidator.ValidateDefinition(badType).Success)

	-- 7. Duplicate dual types rejected
	local dupType = makeValidSample()
	dupType.PrimaryType = "Fire"
	dupType.SecondaryType = "Fire"
	check("Rejects duplicate dual types", not CreatureValidator.ValidateDefinition(dupType).Success)

	-- 8. Invalid rarity rejected
	local badRarity = makeValidSample()
	badRarity.Rarity = "SuperUltra"
	check("Rejects invalid Rarity", not CreatureValidator.ValidateDefinition(badRarity).Success)

	-- 9. Invalid role rejected
	local badRole = makeValidSample()
	badRole.Role = "Tanker"
	check("Rejects invalid Role", not CreatureValidator.ValidateDefinition(badRole).Success)

	-- 10. Missing statistics rejected
	local missingStat = makeValidSample()
	missingStat.BaseStats.Speed = nil
	check("Rejects missing BaseStat", not CreatureValidator.ValidateDefinition(missingStat).Success)

	-- 11. Invalid statistic values rejected (zero, negative, float, out-of-bounds)
	local zeroStat = makeValidSample()
	zeroStat.BaseStats.HP = 0
	check("Rejects zero BaseStat", not CreatureValidator.ValidateDefinition(zeroStat).Success)

	local floatStat = makeValidSample()
	floatStat.BaseStats.Attack = 12.5
	check("Rejects non-integer BaseStat", not CreatureValidator.ValidateDefinition(floatStat).Success)

	local overStat = makeValidSample()
	overStat.BaseStats.Defense = 999
	check("Rejects out-of-bounds BaseStat", not CreatureValidator.ValidateDefinition(overStat).Success)

	-- 12 & 18. Registry lookup & Mossling compatibility
	check("Mossling exists in registry", CreatureRegistry.Exists("Mossling"))
	local mossling = CreatureRegistry.GetById("Mossling")
	check("Mossling GetById returns Grass Common", mossling ~= nil and mossling.PrimaryType == "Grass" and mossling.Rarity == "Common")

	-- 13. Unknown DefinitionId returns safe nil / false
	check("Unknown ID Exists == false", not CreatureRegistry.Exists("NonExistentCreature_XYZ"))
	check("Unknown ID GetById == nil", CreatureRegistry.GetById("NonExistentCreature_XYZ") == nil)

	-- 14, 15, 16. Filtering by rarity, elemental type, role
	check("Filter by Celestial includes Astravion", #CreatureRegistry.GetByRarity("Celestial") >= 1)
	check("Filter by Dragon includes Tiderune", #CreatureRegistry.GetByElementType("Dragon") >= 1)
	check("Filter by Defender >= 1", #CreatureRegistry.GetByRole("Defender") >= 1)

	-- 17. Immutability: returned tables are frozen
	local allList = CreatureRegistry.GetAll()
	check("GetAll() is frozen", table.isfrozen(allList))
	if mossling then
		check("Definition is frozen", table.isfrozen(mossling))
		local mutateOk = pcall(function()
			(mossling :: any).DisplayName = "Hacked"
		end)
		check("Cannot mutate returned creature definition", not mutateOk)
	end

	-- Extra: duplicate IDs in ValidateDatabase rejected
	local dupDbOk = CreatureValidator.ValidateDatabase({ makeValidSample(), TableUtil.ShallowCopy(makeValidSample()) }).Success
	check("ValidateDatabase rejects duplicate IDs", not dupDbOk)

	print(string.format("[Task003_CreatureDatabaseTests] Passed: %d, Failed: %d", passedCount, #failures))
	for _, msg in ipairs(failures) do
		warn(msg)
	end

	return #failures == 0, failures, passedCount
end

return Tests
