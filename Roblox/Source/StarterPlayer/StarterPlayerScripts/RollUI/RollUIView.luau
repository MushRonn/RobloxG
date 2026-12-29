--!strict
--[[
	RollUIView.luau
	Responsive dark-navy creature rolling interface built with native Roblox UI constraints.
	Separates layout construction from controller logic.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local ElementTypes = require(Config:WaitForChild("ElementTypes"))
local RarityVisualConfig = require(Config:WaitForChild("RarityVisualConfig"))

export type RollUIHandles = {
	ScreenGui: ScreenGui,
	MainPanel: Frame,
	ToggleOpenButton: TextButton,
	CloseButton: TextButton,
	EffectsToggleButton: TextButton,
	BonusBalanceLabel: TextLabel,
	StageCard: Frame,
	StageStroke: UIStroke,
	EmblemFrame: Frame,
	EmblemScale: UIScale,
	EmblemLetterLabel: TextLabel,
	CreatureNameLabel: TextLabel,
	RarityBadge: TextLabel,
	PrimaryTypeBadge: TextLabel,
	SecondaryTypeBadge: TextLabel,
	RoleDescLabel: TextLabel,
	FreeRollButton: TextButton,
	BonusRollButton: TextButton,
	CooldownInfoLabel: TextLabel,
	StatusLabel: TextLabel,
	Destroy: () -> (),
}

local RollUIView = {}

local COLORS = {
	Backdrop = Color3.fromRGB(13, 17, 28),
	Panel = Color3.fromRGB(20, 26, 42),
	Card = Color3.fromRGB(28, 36, 58),
	Border = Color3.fromRGB(54, 68, 102),
	TextPrimary = Color3.fromRGB(240, 244, 252),
	TextMuted = Color3.fromRGB(160, 174, 202),
	FreeButton = Color3.fromRGB(45, 128, 218),
	BonusButton = Color3.fromRGB(128, 86, 214),
	DisabledButton = Color3.fromRGB(52, 60, 82),
	ErrorText = Color3.fromRGB(255, 126, 126),
	InfoText = Color3.fromRGB(138, 216, 168),
}

local function addCorner(parent: GuiObject, radiusPx: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

function RollUIView.Create(): RollUIHandles
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

	local existing = playerGui:FindFirstChild("RollScreenGui")
	if existing then
		existing:Destroy()
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "RollScreenGui"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	-- Floating toggle pill when panel is hidden
	local toggleOpenButton = Instance.new("TextButton")
	toggleOpenButton.Name = "OpenRollButton"
	toggleOpenButton.Size = UDim2.fromOffset(124, 42)
	toggleOpenButton.Position = UDim2.new(0.5, 0, 1, -20)
	toggleOpenButton.AnchorPoint = Vector2.new(0.5, 1)
	toggleOpenButton.BackgroundColor3 = COLORS.Panel
	toggleOpenButton.TextColor3 = COLORS.TextPrimary
	toggleOpenButton.Font = Enum.Font.GothamBold
	toggleOpenButton.TextSize = 15
	toggleOpenButton.Text = "Roll Creatures"
	toggleOpenButton.Visible = false
	toggleOpenButton.Parent = screenGui
	addCorner(toggleOpenButton, 8)
	addStroke(toggleOpenButton, COLORS.Border, 1.5)

	-- Main responsive container
	local mainPanel = Instance.new("Frame")
	mainPanel.Name = "MainRollPanel"
	mainPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	mainPanel.Position = UDim2.fromScale(0.5, 0.5)
	mainPanel.Size = UDim2.fromScale(0.86, 0.82)
	mainPanel.BackgroundColor3 = COLORS.Panel
	mainPanel.Parent = screenGui
	addCorner(mainPanel, 12)
	addStroke(mainPanel, COLORS.Border, 1.5)

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(300, 380)
	sizeConstraint.MaxSize = Vector2.new(620, 560)
	sizeConstraint.Parent = mainPanel

	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(Color3.fromRGB(24, 31, 50), COLORS.Backdrop)
	gradient.Rotation = 90
	gradient.Parent = mainPanel

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 14)
	padding.PaddingBottom = UDim.new(0, 14)
	padding.PaddingLeft = UDim.new(0, 16)
	padding.PaddingRight = UDim.new(0, 16)
	padding.Parent = mainPanel

	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 38)
	header.BackgroundTransparency = 1
	header.Parent = mainPanel

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "TitleLabel"
	titleLabel.Size = UDim2.new(0.45, 0, 1, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Text = "RobloxG"
	titleLabel.TextColor3 = COLORS.TextPrimary
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextSize = 20
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Parent = header

	local bonusBalanceLabel = Instance.new("TextLabel")
	bonusBalanceLabel.Name = "BonusBalanceLabel"
	bonusBalanceLabel.AnchorPoint = Vector2.new(1, 0.5)
	bonusBalanceLabel.Position = UDim2.new(1, -138, 0.5, 0)
	bonusBalanceLabel.Size = UDim2.fromOffset(120, 30)
	bonusBalanceLabel.BackgroundColor3 = COLORS.Card
	bonusBalanceLabel.Text = "Bonus: 0"
	bonusBalanceLabel.TextColor3 = COLORS.TextPrimary
	bonusBalanceLabel.Font = Enum.Font.GothamSemibold
	bonusBalanceLabel.TextSize = 13
	bonusBalanceLabel.Parent = header
	addCorner(bonusBalanceLabel, 6)
	addStroke(bonusBalanceLabel, COLORS.Border, 1)

	local effectsToggleButton = Instance.new("TextButton")
	effectsToggleButton.Name = "EffectsToggleButton"
	effectsToggleButton.AnchorPoint = Vector2.new(1, 0.5)
	effectsToggleButton.Position = UDim2.new(1, -68, 0.5, 0)
	effectsToggleButton.Size = UDim2.fromOffset(64, 30)
	effectsToggleButton.BackgroundColor3 = COLORS.Card
	effectsToggleButton.Text = "FX: On"
	effectsToggleButton.TextColor3 = COLORS.TextMuted
	effectsToggleButton.Font = Enum.Font.GothamSemibold
	effectsToggleButton.TextSize = 12
	effectsToggleButton.Parent = header
	addCorner(effectsToggleButton, 6)
	addStroke(effectsToggleButton, COLORS.Border, 1)

	local closeButton = Instance.new("TextButton")
	closeButton.Name = "CloseButton"
	closeButton.AnchorPoint = Vector2.new(1, 0.5)
	closeButton.Position = UDim2.new(1, 0, 0.5, 0)
	closeButton.Size = UDim2.fromOffset(60, 30)
	closeButton.BackgroundColor3 = COLORS.Card
	closeButton.Text = "Hide"
	closeButton.TextColor3 = COLORS.TextPrimary
	closeButton.Font = Enum.Font.GothamSemibold
	closeButton.TextSize = 12
	closeButton.Parent = header
	addCorner(closeButton, 6)
	addStroke(closeButton, COLORS.Border, 1)

	-- Reveal Stage Card
	local stageCard = Instance.new("Frame")
	stageCard.Name = "RevealStage"
	stageCard.Position = UDim2.new(0, 0, 0, 48)
	stageCard.Size = UDim2.new(1, 0, 1, -172)
	stageCard.BackgroundColor3 = COLORS.Card
	stageCard.Parent = mainPanel
	addCorner(stageCard, 10)
	local stageStroke = addStroke(stageCard, COLORS.Border, 1.5)

	local emblemFrame = Instance.new("Frame")
	emblemFrame.Name = "CreatureEmblem"
	emblemFrame.AnchorPoint = Vector2.new(0.5, 0)
	emblemFrame.Position = UDim2.new(0.5, 0, 0, 18)
	emblemFrame.Size = UDim2.fromOffset(92, 92)
	emblemFrame.BackgroundColor3 = COLORS.Backdrop
	emblemFrame.BackgroundTransparency = 0.15
	emblemFrame.Parent = stageCard
	addCorner(emblemFrame, 46)
	addStroke(emblemFrame, COLORS.Border, 2)

	local emblemScale = Instance.new("UIScale")
	emblemScale.Scale = 1
	emblemScale.Parent = emblemFrame

	local emblemLetterLabel = Instance.new("TextLabel")
	emblemLetterLabel.Name = "EmblemLetter"
	emblemLetterLabel.Size = UDim2.fromScale(1, 1)
	emblemLetterLabel.BackgroundTransparency = 1
	emblemLetterLabel.Text = "?"
	emblemLetterLabel.TextColor3 = COLORS.TextMuted
	emblemLetterLabel.Font = Enum.Font.GothamBold
	emblemLetterLabel.TextSize = 36
	emblemLetterLabel.Parent = emblemFrame

	local creatureNameLabel = Instance.new("TextLabel")
	creatureNameLabel.Name = "CreatureNameLabel"
	creatureNameLabel.Position = UDim2.new(0.05, 0, 0, 120)
	creatureNameLabel.Size = UDim2.new(0.9, 0, 0, 30)
	creatureNameLabel.BackgroundTransparency = 1
	creatureNameLabel.Text = "Ready to Roll"
	creatureNameLabel.TextColor3 = COLORS.TextPrimary
	creatureNameLabel.Font = Enum.Font.GothamBold
	creatureNameLabel.TextScaled = true
	creatureNameLabel.Parent = stageCard

	local nameConstraint = Instance.new("UITextSizeConstraint")
	nameConstraint.MaxTextSize = 24
	nameConstraint.MinTextSize = 14
	nameConstraint.Parent = creatureNameLabel

	local badgeRow = Instance.new("Frame")
	badgeRow.Name = "BadgeRow"
	badgeRow.Position = UDim2.new(0.05, 0, 0, 154)
	badgeRow.Size = UDim2.new(0.9, 0, 0, 26)
	badgeRow.BackgroundTransparency = 1
	badgeRow.Parent = stageCard

	local badgeLayout = Instance.new("UIListLayout")
	badgeLayout.FillDirection = Enum.FillDirection.Horizontal
	badgeLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	badgeLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	badgeLayout.Padding = UDim.new(0, 8)
	badgeLayout.Parent = badgeRow

	local function makeBadge(name: string, text: string, bg: Color3): TextLabel
		local lbl = Instance.new("TextLabel")
		lbl.Name = name
		lbl.Size = UDim2.fromOffset(96, 24)
		lbl.BackgroundColor3 = bg
		lbl.Text = text
		lbl.TextColor3 = COLORS.TextPrimary
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 12
		lbl.Parent = badgeRow
		addCorner(lbl, 5)
		return lbl
	end

	local rarityBadge = makeBadge("RarityBadge", "UNROLLED", COLORS.Panel)
	local primaryTypeBadge = makeBadge("PrimaryTypeBadge", "--", COLORS.Panel)
	local secondaryTypeBadge = makeBadge("SecondaryTypeBadge", "--", COLORS.Panel)
	secondaryTypeBadge.Visible = false

	local roleDescLabel = Instance.new("TextLabel")
	roleDescLabel.Name = "RoleDescriptionLabel"
	roleDescLabel.Position = UDim2.new(0.06, 0, 0, 188)
	roleDescLabel.Size = UDim2.new(0.88, 0, 1, -196)
	roleDescLabel.BackgroundTransparency = 1
	roleDescLabel.Text = "Use your free cooldown roll or saved bonus rolls to discover an original creature."
	roleDescLabel.TextColor3 = COLORS.TextMuted
	roleDescLabel.Font = Enum.Font.Gotham
	roleDescLabel.TextSize = 13
	roleDescLabel.TextWrapped = true
	roleDescLabel.TextYAlignment = Enum.TextYAlignment.Top
	roleDescLabel.Parent = stageCard

	-- Controls & Info Footer
	local controlsArea = Instance.new("Frame")
	controlsArea.Name = "ControlsArea"
	controlsArea.AnchorPoint = Vector2.new(0, 1)
	controlsArea.Position = UDim2.new(0, 0, 1, 0)
	controlsArea.Size = UDim2.new(1, 0, 0, 114)
	controlsArea.BackgroundTransparency = 1
	controlsArea.Parent = mainPanel

	local buttonRow = Instance.new("Frame")
	buttonRow.Name = "ButtonRow"
	buttonRow.Size = UDim2.new(1, 0, 0, 46)
	buttonRow.BackgroundTransparency = 1
	buttonRow.Parent = controlsArea

	local freeRollButton = Instance.new("TextButton")
	freeRollButton.Name = "FreeRollButton"
	freeRollButton.Size = UDim2.new(0.485, 0, 1, 0)
	freeRollButton.BackgroundColor3 = COLORS.FreeButton
	freeRollButton.Text = "Free Roll"
	freeRollButton.TextColor3 = COLORS.TextPrimary
	freeRollButton.Font = Enum.Font.GothamBold
	freeRollButton.TextSize = 15
	freeRollButton.Parent = buttonRow
	addCorner(freeRollButton, 8)

	local bonusRollButton = Instance.new("TextButton")
	bonusRollButton.Name = "BonusRollButton"
	bonusRollButton.Position = UDim2.new(0.515, 0, 0, 0)
	bonusRollButton.Size = UDim2.new(0.485, 0, 1, 0)
	bonusRollButton.BackgroundColor3 = COLORS.BonusButton
	bonusRollButton.Text = "Bonus Roll (0)"
	bonusRollButton.TextColor3 = COLORS.TextPrimary
	bonusRollButton.Font = Enum.Font.GothamBold
	bonusRollButton.TextSize = 15
	bonusRollButton.Parent = buttonRow
	addCorner(bonusRollButton, 8)

	local cooldownInfoLabel = Instance.new("TextLabel")
	cooldownInfoLabel.Name = "CooldownInfoLabel"
	cooldownInfoLabel.Position = UDim2.new(0, 0, 0, 54)
	cooldownInfoLabel.Size = UDim2.new(1, 0, 0, 22)
	cooldownInfoLabel.BackgroundTransparency = 1
	cooldownInfoLabel.Text = "Syncing roll status..."
	cooldownInfoLabel.TextColor3 = COLORS.TextMuted
	cooldownInfoLabel.Font = Enum.Font.GothamSemibold
	cooldownInfoLabel.TextSize = 13
	cooldownInfoLabel.Parent = controlsArea

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Name = "StatusLabel"
	statusLabel.Position = UDim2.new(0, 0, 0, 78)
	statusLabel.Size = UDim2.new(1, 0, 0, 32)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Text = "Server-authoritative rolls: free cooldown or earned bonus rolls."
	statusLabel.TextColor3 = COLORS.TextMuted
	statusLabel.Font = Enum.Font.Gotham
	statusLabel.TextSize = 12
	statusLabel.TextWrapped = true
	statusLabel.Parent = controlsArea

	local handles: RollUIHandles = {
		ScreenGui = screenGui,
		MainPanel = mainPanel,
		ToggleOpenButton = toggleOpenButton,
		CloseButton = closeButton,
		EffectsToggleButton = effectsToggleButton,
		BonusBalanceLabel = bonusBalanceLabel,
		StageCard = stageCard,
		StageStroke = stageStroke,
		EmblemFrame = emblemFrame,
		EmblemScale = emblemScale,
		EmblemLetterLabel = emblemLetterLabel,
		CreatureNameLabel = creatureNameLabel,
		RarityBadge = rarityBadge,
		PrimaryTypeBadge = primaryTypeBadge,
		SecondaryTypeBadge = secondaryTypeBadge,
		RoleDescLabel = roleDescLabel,
		FreeRollButton = freeRollButton,
		BonusRollButton = bonusRollButton,
		CooldownInfoLabel = cooldownInfoLabel,
		StatusLabel = statusLabel,
		Destroy = function()
			screenGui:Destroy()
		end,
	}

	return handles
end

function RollUIView.ApplyElementBadge(badge: TextLabel, elementId: string?)
	if not elementId then
		badge.Visible = false
		return
	end
	local def = ElementTypes.Get(elementId)
	badge.Visible = true
	badge.Text = if def then def.DisplayName else elementId
	badge.BackgroundColor3 = if def then def.Color else COLORS.Panel
end

function RollUIView.ApplyRarityBadge(badge: TextLabel, rarityId: string)
	local visual = RarityVisualConfig.Get(rarityId)
	badge.Text = string.upper(rarityId)
	badge.BackgroundColor3 = visual.AccentColor
	badge.TextColor3 = visual.BadgeTextColor
end

RollUIView.Colors = COLORS

return RollUIView
