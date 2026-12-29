--!strict
--[[
	Types.luau
	Shared Luau type definitions for RobloxG.
	Accessible to both server and client via ReplicatedStorage.Shared.Types.
]]

export type ElementTypeId =
	"Normal"
	| "Fighting"
	| "Rock"
	| "Fire"
	| "Poison"
	| "Ghost"
	| "Water"
	| "Ground"
	| "Dragon"
	| "Electric"
	| "Flying"
	| "Dark"
	| "Grass"
	| "Psychic"
	| "Steel"
	| "Ice"
	| "Bug"
	| "Fairy"

export type ElementTypeDefinition = {
	Id: ElementTypeId,
	DisplayName: string,
	Order: number,
	Color: Color3,
	Description: string,
}

export type RarityTierId =
	"Common"
	| "Uncommon"
	| "Rare"
	| "Epic"
	| "Legendary"
	| "Mythical"
	| "Secret"
	| "Celestial"

export type RarityTierDefinition = {
	Id: RarityTierId,
	DisplayName: string,
	Rank: number,
	Color: Color3,
	ProvisionalWeight: number,
}

export type CreatureStatId =
	"HP"
	| "Attack"
	| "Defense"
	| "SpecialAttack"
	| "SpecialDefense"
	| "Speed"

export type CreatureStatDefinition = {
	Id: CreatureStatId,
	DisplayName: string,
	ShortName: string,
	Order: number,
	MinBaseValue: number,
	MaxBaseValue: number,
	Description: string,
}

export type CreatureRoleId =
	"Attacker"
	| "Defender"
	| "Speedster"
	| "Support"
	| "Balanced"

export type CreatureRoleDefinition = {
	Id: CreatureRoleId,
	DisplayName: string,
	Order: number,
	PrimaryStats: { CreatureStatId },
	Description: string,
}

export type LevelBandDefinition = {
	Id: string,
	MinLevel: number,
	MaxLevel: number,
	Label: string,
}

export type ValidationResult = {
	Success: boolean,
	Errors: { string },
}

export type ServiceDefinition = {
	Name: string,
	Init: ((self: ServiceDefinition) -> ())?,
	Start: ((self: ServiceDefinition) -> ())?,
}

return {}
