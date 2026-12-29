--!strict
--[[
	CollectionQueryUtil.luau
	Pure, deterministic helpers for enriching, filtering, searching, and sorting
	server-owned CreatureInstance records against CreatureRegistry.
	Shared between client UI controllers and automated unit tests.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local CreatureData = Shared:WaitForChild("CreatureData")

local Types = require(Shared:WaitForChild("Types"))
local RarityTiers = require(Config:WaitForChild("RarityTiers"))
local ElementTypes = require(Config:WaitForChild("ElementTypes"))
local CreatureRoles = require(Config:WaitForChild("CreatureRoles"))
local CreatureRegistry = require(CreatureData:WaitForChild("CreatureRegistry"))

export type SortField = "Rarity" | "Level" | "Name" | "Type" | "Role"
export type CompanionFilter = "All" | "Companions" | "Unassigned"

export type CollectionFilterOptions = {
	SearchText: string?,
	Rarity: string?,
	ElementType: string?,
	Role: string?,
	CompanionFilter: CompanionFilter?,
}

export type CollectionEntry = {
	Instance: Types.CreatureInstance,
	Definition: Types.CreatureDefinition,
	AssignedSlot: number?,
	IsCompanion: boolean,
}

local CollectionQueryUtil = {}

function CollectionQueryUtil.BuildEntries(
	creatures: { Types.CreatureInstance },
	activeSlots: { [number]: string? }
): { CollectionEntry }
	local slotByUniqueId: { [string]: number } = {}
	for slotIndex, uniqueId in pairs(activeSlots) do
		if type(uniqueId) == "string" then
			slotByUniqueId[uniqueId] = slotIndex
		end
	end

	local entries: { CollectionEntry } = {}
	for _, instance in ipairs(creatures) do
		local def = CreatureRegistry.GetById(instance.DefinitionId)
		if def then
			local slot = slotByUniqueId[instance.UniqueId]
			table.insert(entries, {
				Instance = instance,
				Definition = def,
				AssignedSlot = slot,
				IsCompanion = slot ~= nil,
			})
		end
	end

	return entries
end

function CollectionQueryUtil.FilterEntries(
	entries: { CollectionEntry },
	options: CollectionFilterOptions?
): { CollectionEntry }
	local opts = options or {}
	local rawSearch = if type(opts.SearchText) == "string" then string.lower(string.match(opts.SearchText, "^%s*(.-)%s*$") or "") else ""
	local rarityFilter = if type(opts.Rarity) == "string" and opts.Rarity ~= "" and opts.Rarity ~= "All" then opts.Rarity else nil
	local typeFilter = if type(opts.ElementType) == "string" and opts.ElementType ~= "" and opts.ElementType ~= "All" then opts.ElementType else nil
	local roleFilter = if type(opts.Role) == "string" and opts.Role ~= "" and opts.Role ~= "All" then opts.Role else nil
	local companionFilter = opts.CompanionFilter or "All"

	local filtered: { CollectionEntry } = {}
	for _, entry in ipairs(entries) do
		local def = entry.Definition
		local matches = true

		if rawSearch ~= "" then
			local lowerName = string.lower(def.DisplayName)
			if string.find(lowerName, rawSearch, 1, true) == nil then
				matches = false
			end
		end

		if matches and rarityFilter and def.Rarity ~= rarityFilter then
			matches = false
		end

		if matches and typeFilter then
			if def.PrimaryType ~= typeFilter and def.SecondaryType ~= typeFilter then
				matches = false
			end
		end

		if matches and roleFilter and def.Role ~= roleFilter then
			matches = false
		end

		if matches then
			if companionFilter == "Companions" and not entry.IsCompanion then
				matches = false
			elseif companionFilter == "Unassigned" and entry.IsCompanion then
				matches = false
			end
		end

		if matches then
			table.insert(filtered, entry)
		end
	end

	return filtered
end

local function compareBaseTieBreaker(a: CollectionEntry, b: CollectionEntry): boolean
	if a.Definition.DisplayName ~= b.Definition.DisplayName then
		return a.Definition.DisplayName < b.Definition.DisplayName
	end
	if a.Instance.Level ~= b.Instance.Level then
		return a.Instance.Level > b.Instance.Level
	end
	return a.Instance.UniqueId < b.Instance.UniqueId
end

function CollectionQueryUtil.SortEntries(
	entries: { CollectionEntry },
	sortField: SortField?,
	ascending: boolean?
): { CollectionEntry }
	local field: SortField = sortField or "Rarity"
	local isAsc = if ascending == nil then false else ascending

	local sorted = table.clone(entries)
	table.sort(sorted, function(a: CollectionEntry, b: CollectionEntry): boolean
		if field == "Rarity" then
			local rA = RarityTiers.Get(a.Definition.Rarity)
			local rB = RarityTiers.Get(b.Definition.Rarity)
			local rankA = if rA then rA.Rank else 0
			local rankB = if rB then rB.Rank else 0
			if rankA ~= rankB then
				if isAsc then
					return rankA < rankB
				end
				return rankA > rankB
			end
		elseif field == "Level" then
			if a.Instance.Level ~= b.Instance.Level then
				if isAsc then
					return a.Instance.Level < b.Instance.Level
				end
				return a.Instance.Level > b.Instance.Level
			end
		elseif field == "Name" then
			local nameA = string.lower(a.Definition.DisplayName)
			local nameB = string.lower(b.Definition.DisplayName)
			if nameA ~= nameB then
				if isAsc then
					return nameA < nameB
				end
				return nameA > nameB
			end
		elseif field == "Type" then
			local tA = ElementTypes.Get(a.Definition.PrimaryType)
			local tB = ElementTypes.Get(b.Definition.PrimaryType)
			local orderA = if tA then tA.Order else 999
			local orderB = if tB then tB.Order else 999
			if orderA ~= orderB then
				if isAsc then
					return orderA < orderB
				end
				return orderA > orderB
			end
		elseif field == "Role" then
			local roleA = CreatureRoles.Get(a.Definition.Role)
			local roleB = CreatureRoles.Get(b.Definition.Role)
			local orderA = if roleA then roleA.Order else 999
			local orderB = if roleB then roleB.Order else 999
			if orderA ~= orderB then
				if isAsc then
					return orderA < orderB
				end
				return orderA > orderB
			end
		end

		return compareBaseTieBreaker(a, b)
	end)

	return sorted
end

return CollectionQueryUtil
