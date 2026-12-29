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

export type CurrencyId = "Coins" | "EventTokens"

export type CreatureInstance = {
	UniqueId: string,
	DefinitionId: string,
	Level: number,
	Experience: number,
	CreatedAt: number,
}

export type InventoryEntry = {
	ItemId: string,
	Quantity: number,
}

export type PlayerProgression = {
	PlayerLevel: number,
	TotalExperience: number,
}

export type PlayerSettings = {
	MusicEnabled: boolean,
	SfxEnabled: boolean,
}

export type PlayerProfile = {
	SchemaVersion: number,
	PlayerId: number,
	Username: string,
	Coins: number,
	EventTokens: number,
	NextFreeRollAt: number,
	BonusRolls: number,
	OwnedCreatures: { [string]: CreatureInstance },
	ActiveCompanionSlots: { string? },
	Inventory: { [string]: InventoryEntry },
	Progression: PlayerProgression,
	Settings: PlayerSettings,
	CreatedAt: number,
	UpdatedAt: number,
}

export type SessionLockInfo = {
	SessionId: string,
	ServerId: string,
	AcquiredAt: number,
	LastHeartbeatAt: number,
	ExpiresAt: number,
}

export type StoredProfileEnvelope = {
	SchemaVersion: number,
	Lock: SessionLockInfo?,
	Profile: PlayerProfile,
}

export type CreatureBaseStats = {
	HP: number,
	Attack: number,
	Defense: number,
	SpecialAttack: number,
	SpecialDefense: number,
	Speed: number,
}

export type CreatureDefinition = {
	Id: string,
	DisplayName: string,
	Description: string,
	PrimaryType: ElementTypeId,
	SecondaryType: ElementTypeId?,
	Rarity: RarityTierId,
	Role: CreatureRoleId,
	BaseStats: CreatureBaseStats,
	ModelId: string,
	IsStarter: boolean,
	Tags: { string }?,
}

export type RollMode = "Free" | "Bonus"

export type RollResult = {
	Success: boolean,
	RollMode: RollMode?,
	ErrorCode: string?,
	ErrorMessage: string?,
	DefinitionId: string?,
	DisplayName: string?,
	Rarity: RarityTierId?,
	PrimaryType: ElementTypeId?,
	SecondaryType: ElementTypeId?,
	UniqueId: string?,
	Level: number?,
	RemainingBonusRolls: number?,
	NextFreeRollAt: number?,
	RemainingCooldownSeconds: number?,
}

return {}
