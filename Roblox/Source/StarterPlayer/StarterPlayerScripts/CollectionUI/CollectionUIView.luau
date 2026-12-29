--!strict
--[[
	CollectionUIView.luau
	Responsive dark-navy creature collection & 3-slot companion management UI.
	Separates layout construction from controller logic. Zero emoji icons.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local ElementTypes = require(Config:WaitForChild("ElementTypes"))
local RarityVisualConfig = require(Config:WaitForChild("RarityVisualConfig"))
local CreatureStats = require(Config:WaitForChild("CreatureStats"))

export type CompanionSlotHandles = {
	SlotIndex: number,
	Frame: Frame,
	Stroke: UIStroke,
	EmblemFrame: Frame,
	EmblemStroke: UIStroke,
	EmblemLetter: TextLabel,
	NameLabel: TextLabel,
	MetaLabel: TextLabel,
	SelectButton: TextButton,
	UnassignButton: TextButton,
}

export type StatRowHandles = {
	StatId: string,
	ValueLabel: TextLabel,
	FillBar: Frame,
}

export type CreatureCardHandles = {
	UniqueId: string,
	Button: TextButton,
	Stroke: UIStroke,
	AccentBar: Frame,
	EmblemFrame: Frame,
	EmblemLetter: TextLabel,
	NameLabel: TextLabel,
	LevelLabel: TextLabel,
	RarityBadge: TextLabel,
	PrimaryTypeBadge: TextLabel,
	SecondaryTypeBadge: TextLabel,
	RoleLabel: TextLabel,
	CompanionTag: TextLabel,
}

export type CollectionUIHandles = {
	ScreenGui: ScreenGui,
	MainPanel: Frame,
	PanelScale: UIScale,
	ToggleOpenButton: TextButton,
	CloseButton: TextButton,
	RefreshButton: TextButton,
	OwnedCountLabel: TextLabel,
	CompanionSlots: { CompanionSlotHandles },
	SearchBox: TextBox,
	ClearSearchButton: TextButton,
	SortFieldButton: TextButton,
	SortDirButton: TextButton,
	RarityFilterButton: TextButton,
	TypeFilterButton: TextButton,
	RoleFilterButton: TextButton,
	CompanionFilterButton: TextButton,
	ResetFiltersButton: TextButton,
	CreatureGridScroll: ScrollingFrame,
	EmptyStateLabel: TextLabel,
	DetailPanel: Frame,
	DetailEmptyLabel: TextLabel,
	DetailContent: Frame,
	DetailEmblem: Frame,
	DetailEmblemStroke: UIStroke,
	DetailEmblemLetter: TextLabel,
	DetailNameLabel: TextLabel,
	DetailLevelExpLabel: TextLabel,
	DetailRarityBadge: TextLabel,
	DetailPrimaryTypeBadge: TextLabel,
	DetailSecondaryTypeBadge: TextLabel,
	DetailRoleBadge: TextLabel,
	DetailDescriptionLabel: TextLabel,
	StatRows: { [string]: StatRowHandles },
	DetailCompanionStatusLabel: TextLabel,
	AssignSlotButtons: { TextButton },
	StatusLabel: TextLabel,
	Destroy: () -> (),
}

local CollectionUIView = {}

local COLORS = {
	Backdrop = Color3.fromRGB(13, 17, 28),
	Panel = Color3.fromRGB(20, 26, 42),
	Card = Color3.fromRGB(28, 36, 58),
	CardHover = Color3.fromRGB(36, 46, 74),
	InputBg = Color3.fromRGB(16, 21, 35),
	Border = Color3.fromRGB(54, 68, 102),
	SelectedBorder = Color3.fromRGB(108, 178, 255),
	TextPrimary = Color3.fromRGB(240, 244, 252),
	TextMuted = Color3.fromRGB(160, 174, 202),
	PrimaryButton = Color3.fromRGB(45, 128, 218),
	SecondaryButton = Color3.fromRGB(52, 64, 96),
	DangerButton = Color3.fromRGB(172, 64, 78),
	CompanionBadge = Color3.fromRGB(46, 152, 114),
	StatFill = Color3.fromRGB(78, 156, 240),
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

local function makeToolbarButton(parent: Instance, name: string, text: string, width: number): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.fromOffset(width, 28)
	btn.BackgroundColor3 = COLORS.Card
	btn.Text = text
	btn.TextColor3 = COLORS.TextPrimary
	btn.Font = Enum.Font.GothamSemibold
	btn.TextSize = 11
	btn.AutoButtonColor = true
	btn.Parent = parent
	addCorner(btn, 6)
	addStroke(btn, COLORS.Border, 1)
	return btn
end

function CollectionUIView.Create(): CollectionUIHandles
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

	local existing = playerGui:FindFirstChild("CollectionScreenGui")
	if existing then
		existing:Destroy()
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "CollectionScreenGui"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	-- Floating toggle button (bottom-right, never overlaps Roll button)
	local toggleOpenButton = Instance.new("TextButton")
	toggleOpenButton.Name = "OpenCollectionButton"
	toggleOpenButton.Size = UDim2.fromOffset(132, 42)
	toggleOpenButton.Position = UDim2.new(1, -20, 1, -20)
	toggleOpenButton.AnchorPoint = Vector2.new(1, 1)
	toggleOpenButton.BackgroundColor3 = COLORS.Panel
	toggleOpenButton.TextColor3 = COLORS.TextPrimary
	toggleOpenButton.Font = Enum.Font.GothamBold
	toggleOpenButton.TextSize = 15
	toggleOpenButton.Text = "Collection"
	toggleOpenButton.Visible = true
	toggleOpenButton.Parent = screenGui
	addCorner(toggleOpenButton, 8)
	addStroke(toggleOpenButton, COLORS.Border, 1.5)

	-- Main responsive container
	local mainPanel = Instance.new("Frame")
	mainPanel.Name = "MainCollectionPanel"
	mainPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	mainPanel.Position = UDim2.fromScale(0.5, 0.5)
	mainPanel.Size = UDim2.fromScale(0.92, 0.86)
	mainPanel.BackgroundColor3 = COLORS.Panel
	mainPanel.Visible = false
	mainPanel.Parent = screenGui
	addCorner(mainPanel, 12)
	addStroke(mainPanel, COLORS.Border, 1.5)

	local panelScale = Instance.new("UIScale")
	panelScale.Scale = 1
	panelScale.Parent = mainPanel

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(340, 440)
	sizeConstraint.MaxSize = Vector2.new(980, 660)
	sizeConstraint.Parent = mainPanel

	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(Color3.fromRGB(24, 31, 50), COLORS.Backdrop)
	gradient.Rotation = 90
	gradient.Parent = mainPanel

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 12)
	padding.PaddingBottom = UDim.new(0, 12)
	padding.PaddingLeft = UDim.new(0, 14)
	padding.PaddingRight = UDim.new(0, 14)
	padding.Parent = mainPanel

	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 34)
	header.BackgroundTransparency = 1
	header.Parent = mainPanel

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "TitleLabel"
	titleLabel.Size = UDim2.new(0.45, 0, 1, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Text = "Creature Collection"
	titleLabel.TextColor3 = COLORS.TextPrimary
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextSize = 19
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Parent = header

	local ownedCountLabel = Instance.new("TextLabel")
	ownedCountLabel.Name = "OwnedCountLabel"
	ownedCountLabel.AnchorPoint = Vector2.new(1, 0.5)
	ownedCountLabel.Position = UDim2.new(1, -142, 0.5, 0)
	ownedCountLabel.Size = UDim2.fromOffset(100, 28)
	ownedCountLabel.BackgroundColor3 = COLORS.Card
	ownedCountLabel.Text = "0 Owned"
	ownedCountLabel.TextColor3 = COLORS.TextPrimary
	ownedCountLabel.Font = Enum.Font.GothamSemibold
	ownedCountLabel.TextSize = 12
	ownedCountLabel.Parent = header
	addCorner(ownedCountLabel, 6)
	addStroke(ownedCountLabel, COLORS.Border, 1)

	local refreshButton = Instance.new("TextButton")
	refreshButton.Name = "RefreshButton"
	refreshButton.AnchorPoint = Vector2.new(1, 0.5)
	refreshButton.Position = UDim2.new(1, -68, 0.5, 0)
	refreshButton.Size = UDim2.fromOffset(66, 28)
	refreshButton.BackgroundColor3 = COLORS.Card
	refreshButton.Text = "Refresh"
	refreshButton.TextColor3 = COLORS.TextMuted
	refreshButton.Font = Enum.Font.GothamSemibold
	refreshButton.TextSize = 12
	refreshButton.Parent = header
	addCorner(refreshButton, 6)
	addStroke(refreshButton, COLORS.Border, 1)

	local closeButton = Instance.new("TextButton")
	closeButton.Name = "CloseButton"
	closeButton.AnchorPoint = Vector2.new(1, 0.5)
	closeButton.Position = UDim2.new(1, 0, 0.5, 0)
	closeButton.Size = UDim2.fromOffset(60, 28)
	closeButton.BackgroundColor3 = COLORS.Card
	closeButton.Text = "Hide"
	closeButton.TextColor3 = COLORS.TextPrimary
	closeButton.Font = Enum.Font.GothamSemibold
	closeButton.TextSize = 12
	closeButton.Parent = header
	addCorner(closeButton, 6)
	addStroke(closeButton, COLORS.Border, 1)

	-- Companion Party Bar (3 Slots)
	local companionBar = Instance.new("Frame")
	companionBar.Name = "CompanionPartyBar"
	companionBar.Position = UDim2.new(0, 0, 0, 42)
	companionBar.Size = UDim2.new(1, 0, 0, 68)
	companionBar.BackgroundTransparency = 1
	companionBar.Parent = mainPanel

	local companionLayout = Instance.new("UIListLayout")
	companionLayout.FillDirection = Enum.FillDirection.Horizontal
	companionLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	companionLayout.SortOrder = Enum.SortOrder.LayoutOrder
	companionLayout.Padding = UDim.new(0, 8)
	companionLayout.Parent = companionBar

	local companionSlots: { CompanionSlotHandles } = {}
	for slotIndex = 1, 3 do
		local slotFrame = Instance.new("Frame")
		slotFrame.Name = string.format("CompanionSlot%d", slotIndex)
		slotFrame.LayoutOrder = slotIndex
		slotFrame.Size = UDim2.new(0.333, -6, 1, 0)
		slotFrame.BackgroundColor3 = COLORS.Card
		slotFrame.Parent = companionBar
		addCorner(slotFrame, 8)
		local slotStroke = addStroke(slotFrame, COLORS.Border, 1.2)

		local emblemFrame = Instance.new("Frame")
		emblemFrame.Name = "Emblem"
		emblemFrame.AnchorPoint = Vector2.new(0, 0.5)
		emblemFrame.Position = UDim2.new(0, 10, 0.5, 0)
		emblemFrame.Size = UDim2.fromOffset(42, 42)
		emblemFrame.BackgroundColor3 = COLORS.Backdrop
		emblemFrame.Parent = slotFrame
		addCorner(emblemFrame, 21)
		local emblemStroke = addStroke(emblemFrame, COLORS.Border, 1.5)

		local emblemLetter = Instance.new("TextLabel")
		emblemLetter.Size = UDim2.fromScale(1, 1)
		emblemLetter.BackgroundTransparency = 1
		emblemLetter.Text = "-"
		emblemLetter.TextColor3 = COLORS.TextMuted
		emblemLetter.Font = Enum.Font.GothamBold
		emblemLetter.TextSize = 18
		emblemLetter.Parent = emblemFrame

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Name = "NameLabel"
		nameLabel.Position = UDim2.new(0, 60, 0, 10)
		nameLabel.Size = UDim2.new(1, -132, 0, 22)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Text = string.format("Slot %d: Empty", slotIndex)
		nameLabel.TextColor3 = COLORS.TextPrimary
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.TextSize = 13
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		nameLabel.Parent = slotFrame

		local metaLabel = Instance.new("TextLabel")
		metaLabel.Name = "MetaLabel"
		metaLabel.Position = UDim2.new(0, 60, 0, 34)
		metaLabel.Size = UDim2.new(1, -132, 0, 18)
		metaLabel.BackgroundTransparency = 1
		metaLabel.Text = "Click to assign selected"
		metaLabel.TextColor3 = COLORS.TextMuted
		metaLabel.Font = Enum.Font.Gotham
		metaLabel.TextSize = 11
		metaLabel.TextXAlignment = Enum.TextXAlignment.Left
		metaLabel.TextTruncate = Enum.TextTruncate.AtEnd
		metaLabel.Parent = slotFrame

		local selectButton = Instance.new("TextButton")
		selectButton.Name = "SelectArea"
		selectButton.Size = UDim2.new(1, -72, 1, 0)
		selectButton.BackgroundTransparency = 1
		selectButton.Text = ""
		selectButton.Parent = slotFrame

		local unassignButton = Instance.new("TextButton")
		unassignButton.Name = "UnassignButton"
		unassignButton.AnchorPoint = Vector2.new(1, 0.5)
		unassignButton.Position = UDim2.new(1, -8, 0.5, 0)
		unassignButton.Size = UDim2.fromOffset(62, 26)
		unassignButton.BackgroundColor3 = COLORS.DangerButton
		unassignButton.Text = "Remove"
		unassignButton.TextColor3 = COLORS.TextPrimary
		unassignButton.Font = Enum.Font.GothamBold
		unassignButton.TextSize = 11
		unassignButton.Visible = false
		unassignButton.Parent = slotFrame
		addCorner(unassignButton, 6)

		table.insert(companionSlots, {
			SlotIndex = slotIndex,
			Frame = slotFrame,
			Stroke = slotStroke,
			EmblemFrame = emblemFrame,
			EmblemStroke = emblemStroke,
			EmblemLetter = emblemLetter,
			NameLabel = nameLabel,
			MetaLabel = metaLabel,
			SelectButton = selectButton,
			UnassignButton = unassignButton,
		})
	end

	-- Search, Sort & Filter Toolbar
	local toolbar = Instance.new("Frame")
	toolbar.Name = "Toolbar"
	toolbar.Position = UDim2.new(0, 0, 0, 118)
	toolbar.Size = UDim2.new(1, 0, 0, 64)
	toolbar.BackgroundTransparency = 1
	toolbar.Parent = mainPanel

	local searchRow = Instance.new("Frame")
	searchRow.Name = "SearchRow"
	searchRow.Size = UDim2.new(1, 0, 0, 28)
	searchRow.BackgroundTransparency = 1
	searchRow.Parent = toolbar

	local searchBox = Instance.new("TextBox")
	searchBox.Name = "SearchBox"
	searchBox.Size = UDim2.new(1, -242, 1, 0)
	searchBox.BackgroundColor3 = COLORS.InputBg
	searchBox.PlaceholderText = "Search creature by name..."
	searchBox.PlaceholderColor3 = COLORS.TextMuted
	searchBox.Text = ""
	searchBox.TextColor3 = COLORS.TextPrimary
	searchBox.Font = Enum.Font.Gotham
	searchBox.TextSize = 12
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.ClearTextOnFocus = false
	searchBox.Parent = searchRow
	addCorner(searchBox, 6)
	addStroke(searchBox, COLORS.Border, 1)

	local searchPad = Instance.new("UIPadding")
	searchPad.PaddingLeft = UDim.new(0, 10)
	searchPad.PaddingRight = UDim.new(0, 10)
	searchPad.Parent = searchBox

	local clearSearchButton = makeToolbarButton(searchRow, "ClearSearchButton", "Clear", 54)
	clearSearchButton.AnchorPoint = Vector2.new(1, 0)
	clearSearchButton.Position = UDim2.new(1, -180, 0, 0)

	local sortFieldButton = makeToolbarButton(searchRow, "SortFieldButton", "Sort: Rarity", 112)
	sortFieldButton.AnchorPoint = Vector2.new(1, 0)
	sortFieldButton.Position = UDim2.new(1, -62, 0, 0)

	local sortDirButton = makeToolbarButton(searchRow, "SortDirButton", "Desc", 56)
	sortDirButton.AnchorPoint = Vector2.new(1, 0)
	sortDirButton.Position = UDim2.new(1, 0, 0, 0)

	local filterRow = Instance.new("Frame")
	filterRow.Name = "FilterRow"
	filterRow.Position = UDim2.new(0, 0, 0, 34)
	filterRow.Size = UDim2.new(1, 0, 0, 28)
	filterRow.BackgroundTransparency = 1
	filterRow.Parent = toolbar

	local filterLayout = Instance.new("UIListLayout")
	filterLayout.FillDirection = Enum.FillDirection.Horizontal
	filterLayout.SortOrder = Enum.SortOrder.LayoutOrder
	filterLayout.Padding = UDim.new(0, 6)
	filterLayout.Parent = filterRow

	local rarityFilterButton = makeToolbarButton(filterRow, "RarityFilterButton", "Rarity: All", 118)
	rarityFilterButton.LayoutOrder = 1

	local typeFilterButton = makeToolbarButton(filterRow, "TypeFilterButton", "Type: All", 112)
	typeFilterButton.LayoutOrder = 2

	local roleFilterButton = makeToolbarButton(filterRow, "RoleFilterButton", "Role: All", 112)
	roleFilterButton.LayoutOrder = 3

	local companionFilterButton = makeToolbarButton(filterRow, "CompanionFilterButton", "Party: All", 116)
	companionFilterButton.LayoutOrder = 4

	local resetFiltersButton = makeToolbarButton(filterRow, "ResetFiltersButton", "Reset", 66)
	resetFiltersButton.LayoutOrder = 5
	resetFiltersButton.BackgroundColor3 = COLORS.SecondaryButton

	-- Main Split Body (Grid on Left, Detail Panel on Right)
	local bodySplit = Instance.new("Frame")
	bodySplit.Name = "BodySplit"
	bodySplit.Position = UDim2.new(0, 0, 0, 190)
	bodySplit.Size = UDim2.new(1, 0, 1, -220)
	bodySplit.BackgroundTransparency = 1
	bodySplit.Parent = mainPanel

	local gridContainer = Instance.new("Frame")
	gridContainer.Name = "GridContainer"
	gridContainer.Size = UDim2.new(0.58, -6, 1, 0)
	gridContainer.BackgroundColor3 = COLORS.Backdrop
	gridContainer.Parent = bodySplit
	addCorner(gridContainer, 10)
	addStroke(gridContainer, COLORS.Border, 1)

	local gridScroll = Instance.new("ScrollingFrame")
	gridScroll.Name = "CreatureGridScroll"
	gridScroll.Size = UDim2.fromScale(1, 1)
	gridScroll.BackgroundTransparency = 1
	gridScroll.BorderSizePixel = 0
	gridScroll.ScrollBarThickness = 6
	gridScroll.ScrollBarImageColor3 = COLORS.Border
	gridScroll.CanvasSize = UDim2.fromScale(0, 0)
	gridScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	gridScroll.Parent = gridContainer

	local gridPad = Instance.new("UIPadding")
	gridPad.PaddingTop = UDim.new(0, 10)
	gridPad.PaddingBottom = UDim.new(0, 10)
	gridPad.PaddingLeft = UDim.new(0, 10)
	gridPad.PaddingRight = UDim.new(0, 10)
	gridPad.Parent = gridScroll

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(156, 114)
	gridLayout.CellPadding = UDim2.fromOffset(8, 8)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = gridScroll

	local emptyStateLabel = Instance.new("TextLabel")
	emptyStateLabel.Name = "EmptyStateLabel"
	emptyStateLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	emptyStateLabel.Position = UDim2.fromScale(0.5, 0.5)
	emptyStateLabel.Size = UDim2.new(0.84, 0, 0, 80)
	emptyStateLabel.BackgroundTransparency = 1
	emptyStateLabel.Text = "No creatures yet. Roll to discover your first companion!"
	emptyStateLabel.TextColor3 = COLORS.TextMuted
	emptyStateLabel.Font = Enum.Font.GothamSemibold
	emptyStateLabel.TextSize = 14
	emptyStateLabel.TextWrapped = true
	emptyStateLabel.Visible = false
	emptyStateLabel.Parent = gridContainer

	-- Right Detail Panel
	local detailPanel = Instance.new("Frame")
	detailPanel.Name = "DetailPanel"
	detailPanel.Position = UDim2.new(0.58, 6, 0, 0)
	detailPanel.Size = UDim2.new(0.42, -6, 1, 0)
	detailPanel.BackgroundColor3 = COLORS.Card
	detailPanel.Parent = bodySplit
	addCorner(detailPanel, 10)
	addStroke(detailPanel, COLORS.Border, 1.2)

	local detailPad = Instance.new("UIPadding")
	detailPad.PaddingTop = UDim.new(0, 12)
	detailPad.PaddingBottom = UDim.new(0, 12)
	detailPad.PaddingLeft = UDim.new(0, 12)
	detailPad.PaddingRight = UDim.new(0, 12)
	detailPad.Parent = detailPanel

	local detailEmptyLabel = Instance.new("TextLabel")
	detailEmptyLabel.Name = "DetailEmptyLabel"
	detailEmptyLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	detailEmptyLabel.Position = UDim2.fromScale(0.5, 0.5)
	detailEmptyLabel.Size = UDim2.new(0.85, 0, 0, 90)
	detailEmptyLabel.BackgroundTransparency = 1
	detailEmptyLabel.Text = "Select a creature to view its stats, description, and companion assignment."
	detailEmptyLabel.TextColor3 = COLORS.TextMuted
	detailEmptyLabel.Font = Enum.Font.GothamSemibold
	detailEmptyLabel.TextSize = 13
	detailEmptyLabel.TextWrapped = true
	detailEmptyLabel.Parent = detailPanel

	local detailContent = Instance.new("Frame")
	detailContent.Name = "DetailContent"
	detailContent.Size = UDim2.fromScale(1, 1)
	detailContent.BackgroundTransparency = 1
	detailContent.Visible = false
	detailContent.Parent = detailPanel

	local detailEmblem = Instance.new("Frame")
	detailEmblem.Name = "DetailEmblem"
	detailEmblem.Size = UDim2.fromOffset(52, 52)
	detailEmblem.BackgroundColor3 = COLORS.Backdrop
	detailEmblem.Parent = detailContent
	addCorner(detailEmblem, 26)
	local detailEmblemStroke = addStroke(detailEmblem, COLORS.Border, 2)

	local detailEmblemLetter = Instance.new("TextLabel")
	detailEmblemLetter.Size = UDim2.fromScale(1, 1)
	detailEmblemLetter.BackgroundTransparency = 1
	detailEmblemLetter.Text = "?"
	detailEmblemLetter.TextColor3 = COLORS.TextPrimary
	detailEmblemLetter.Font = Enum.Font.GothamBold
	detailEmblemLetter.TextSize = 22
	detailEmblemLetter.Parent = detailEmblem

	local detailNameLabel = Instance.new("TextLabel")
	detailNameLabel.Name = "DetailNameLabel"
	detailNameLabel.Position = UDim2.new(0, 62, 0, 0)
	detailNameLabel.Size = UDim2.new(1, -62, 0, 24)
	detailNameLabel.BackgroundTransparency = 1
	detailNameLabel.Text = "Creature"
	detailNameLabel.TextColor3 = COLORS.TextPrimary
	detailNameLabel.Font = Enum.Font.GothamBold
	detailNameLabel.TextSize = 18
	detailNameLabel.TextXAlignment = Enum.TextXAlignment.Left
	detailNameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	detailNameLabel.Parent = detailContent

	local detailLevelExpLabel = Instance.new("TextLabel")
	detailLevelExpLabel.Name = "DetailLevelExpLabel"
	detailLevelExpLabel.Position = UDim2.new(0, 62, 0, 26)
	detailLevelExpLabel.Size = UDim2.new(1, -62, 0, 18)
	detailLevelExpLabel.BackgroundTransparency = 1
	detailLevelExpLabel.Text = "Level 1  |  EXP 0"
	detailLevelExpLabel.TextColor3 = COLORS.TextMuted
	detailLevelExpLabel.Font = Enum.Font.GothamSemibold
	detailLevelExpLabel.TextSize = 12
	detailLevelExpLabel.TextXAlignment = Enum.TextXAlignment.Left
	detailLevelExpLabel.Parent = detailContent

	local detailBadgeRow = Instance.new("Frame")
	detailBadgeRow.Name = "DetailBadgeRow"
	detailBadgeRow.Position = UDim2.new(0, 0, 0, 60)
	detailBadgeRow.Size = UDim2.new(1, 0, 0, 22)
	detailBadgeRow.BackgroundTransparency = 1
	detailBadgeRow.Parent = detailContent

	local detailBadgeLayout = Instance.new("UIListLayout")
	detailBadgeLayout.FillDirection = Enum.FillDirection.Horizontal
	detailBadgeLayout.SortOrder = Enum.SortOrder.LayoutOrder
	detailBadgeLayout.Padding = UDim.new(0, 6)
	detailBadgeLayout.Parent = detailBadgeRow

	local function makeDetailBadge(name: string, order: number): TextLabel
		local lbl = Instance.new("TextLabel")
		lbl.Name = name
		lbl.LayoutOrder = order
		lbl.Size = UDim2.fromOffset(74, 20)
		lbl.BackgroundColor3 = COLORS.Panel
		lbl.Text = "--"
		lbl.TextColor3 = COLORS.TextPrimary
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 10
		lbl.Parent = detailBadgeRow
		addCorner(lbl, 4)
		return lbl
	end

	local detailRarityBadge = makeDetailBadge("RarityBadge", 1)
	local detailPrimaryTypeBadge = makeDetailBadge("PrimaryTypeBadge", 2)
	local detailSecondaryTypeBadge = makeDetailBadge("SecondaryTypeBadge", 3)
	local detailRoleBadge = makeDetailBadge("RoleBadge", 4)

	local detailDescriptionLabel = Instance.new("TextLabel")
	detailDescriptionLabel.Name = "DetailDescriptionLabel"
	detailDescriptionLabel.Position = UDim2.new(0, 0, 0, 88)
	detailDescriptionLabel.Size = UDim2.new(1, 0, 0, 44)
	detailDescriptionLabel.BackgroundTransparency = 1
	detailDescriptionLabel.Text = ""
	detailDescriptionLabel.TextColor3 = COLORS.TextMuted
	detailDescriptionLabel.Font = Enum.Font.Gotham
	detailDescriptionLabel.TextSize = 11
	detailDescriptionLabel.TextWrapped = true
	detailDescriptionLabel.TextXAlignment = Enum.TextXAlignment.Left
	detailDescriptionLabel.TextYAlignment = Enum.TextYAlignment.Top
	detailDescriptionLabel.Parent = detailContent

	-- Base Stats Section
	local statsContainer = Instance.new("Frame")
	statsContainer.Name = "StatsContainer"
	statsContainer.Position = UDim2.new(0, 0, 0, 136)
	statsContainer.Size = UDim2.new(1, 0, 1, -214)
	statsContainer.BackgroundTransparency = 1
	statsContainer.Parent = detailContent

	local statsLayout = Instance.new("UIListLayout")
	statsLayout.FillDirection = Enum.FillDirection.Vertical
	statsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	statsLayout.Padding = UDim.new(0, 5)
	statsLayout.Parent = statsContainer

	local statRows: { [string]: StatRowHandles } = {}
	for _, statDef in ipairs(CreatureStats.GetOrdered()) do
		local row = Instance.new("Frame")
		row.Name = "StatRow_" .. statDef.Id
		row.LayoutOrder = statDef.Order
		row.Size = UDim2.new(1, 0, 0, 18)
		row.BackgroundTransparency = 1
		row.Parent = statsContainer

		local statName = Instance.new("TextLabel")
		statName.Size = UDim2.fromOffset(92, 18)
		statName.BackgroundTransparency = 1
		statName.Text = statDef.DisplayName
		statName.TextColor3 = COLORS.TextMuted
		statName.Font = Enum.Font.GothamSemibold
		statName.TextSize = 11
		statName.TextXAlignment = Enum.TextXAlignment.Left
		statName.Parent = row

		local barTrack = Instance.new("Frame")
		barTrack.Position = UDim2.new(0, 96, 0.5, -4)
		barTrack.Size = UDim2.new(1, -134, 0, 8)
		barTrack.BackgroundColor3 = COLORS.Backdrop
		barTrack.Parent = row
		addCorner(barTrack, 4)

		local fillBar = Instance.new("Frame")
		fillBar.Name = "FillBar"
		fillBar.Size = UDim2.fromScale(0, 1)
		fillBar.BackgroundColor3 = COLORS.StatFill
		fillBar.Parent = barTrack
		addCorner(fillBar, 4)

		local valueLabel = Instance.new("TextLabel")
		valueLabel.AnchorPoint = Vector2.new(1, 0)
		valueLabel.Position = UDim2.new(1, 0, 0, 0)
		valueLabel.Size = UDim2.fromOffset(34, 18)
		valueLabel.BackgroundTransparency = 1
		valueLabel.Text = "0"
		valueLabel.TextColor3 = COLORS.TextPrimary
		valueLabel.Font = Enum.Font.GothamBold
		valueLabel.TextSize = 11
		valueLabel.TextXAlignment = Enum.TextXAlignment.Right
		valueLabel.Parent = row

		statRows[statDef.Id] = {
			StatId = statDef.Id,
			ValueLabel = valueLabel,
			FillBar = fillBar,
		}
	end

	-- Detail Companion Assignment Controls
	local detailCompanionStatusLabel = Instance.new("TextLabel")
	detailCompanionStatusLabel.Name = "DetailCompanionStatusLabel"
	detailCompanionStatusLabel.AnchorPoint = Vector2.new(0, 1)
	detailCompanionStatusLabel.Position = UDim2.new(0, 0, 1, -38)
	detailCompanionStatusLabel.Size = UDim2.new(1, 0, 0, 18)
	detailCompanionStatusLabel.BackgroundTransparency = 1
	detailCompanionStatusLabel.Text = "Not in active party"
	detailCompanionStatusLabel.TextColor3 = COLORS.TextMuted
	detailCompanionStatusLabel.Font = Enum.Font.GothamSemibold
	detailCompanionStatusLabel.TextSize = 11
	detailCompanionStatusLabel.TextXAlignment = Enum.TextXAlignment.Left
	detailCompanionStatusLabel.Parent = detailContent

	local assignButtonsRow = Instance.new("Frame")
	assignButtonsRow.Name = "AssignButtonsRow"
	assignButtonsRow.AnchorPoint = Vector2.new(0, 1)
	assignButtonsRow.Position = UDim2.new(0, 0, 1, 0)
	assignButtonsRow.Size = UDim2.new(1, 0, 0, 32)
	assignButtonsRow.BackgroundTransparency = 1
	assignButtonsRow.Parent = detailContent

	local assignSlotButtons: { TextButton } = {}
	for slotIndex = 1, 3 do
		local btn = Instance.new("TextButton")
		btn.Name = string.format("AssignSlot%dButton", slotIndex)
		btn.Position = UDim2.new((slotIndex - 1) * 0.333, (slotIndex - 1) * 2, 0, 0)
		btn.Size = UDim2.new(0.333, -4, 1, 0)
		btn.BackgroundColor3 = COLORS.PrimaryButton
		btn.Text = string.format("Slot %d", slotIndex)
		btn.TextColor3 = COLORS.TextPrimary
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 11
		btn.Parent = assignButtonsRow
		addCorner(btn, 6)
		table.insert(assignSlotButtons, btn)
	end

	-- Footer Status
	local statusLabel = Instance.new("TextLabel")
	statusLabel.Name = "StatusLabel"
	statusLabel.AnchorPoint = Vector2.new(0, 1)
	statusLabel.Position = UDim2.new(0, 0, 1, 0)
	statusLabel.Size = UDim2.new(1, 0, 0, 22)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Text = "Syncing collection..."
	statusLabel.TextColor3 = COLORS.TextMuted
	statusLabel.Font = Enum.Font.GothamSemibold
	statusLabel.TextSize = 12
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.Parent = mainPanel

	return {
		ScreenGui = screenGui,
		MainPanel = mainPanel,
		PanelScale = panelScale,
		ToggleOpenButton = toggleOpenButton,
		CloseButton = closeButton,
		RefreshButton = refreshButton,
		OwnedCountLabel = ownedCountLabel,
		CompanionSlots = companionSlots,
		SearchBox = searchBox,
		ClearSearchButton = clearSearchButton,
		SortFieldButton = sortFieldButton,
		SortDirButton = sortDirButton,
		RarityFilterButton = rarityFilterButton,
		TypeFilterButton = typeFilterButton,
		RoleFilterButton = roleFilterButton,
		CompanionFilterButton = companionFilterButton,
		ResetFiltersButton = resetFiltersButton,
		CreatureGridScroll = gridScroll,
		EmptyStateLabel = emptyStateLabel,
		DetailPanel = detailPanel,
		DetailEmptyLabel = detailEmptyLabel,
		DetailContent = detailContent,
		DetailEmblem = detailEmblem,
		DetailEmblemStroke = detailEmblemStroke,
		DetailEmblemLetter = detailEmblemLetter,
		DetailNameLabel = detailNameLabel,
		DetailLevelExpLabel = detailLevelExpLabel,
		DetailRarityBadge = detailRarityBadge,
		DetailPrimaryTypeBadge = detailPrimaryTypeBadge,
		DetailSecondaryTypeBadge = detailSecondaryTypeBadge,
		DetailRoleBadge = detailRoleBadge,
		DetailDescriptionLabel = detailDescriptionLabel,
		StatRows = statRows,
		DetailCompanionStatusLabel = detailCompanionStatusLabel,
		AssignSlotButtons = assignSlotButtons,
		StatusLabel = statusLabel,
		Destroy = function()
			screenGui:Destroy()
		end,
	}
end

function CollectionUIView.CreateCreatureCard(parent: Instance, layoutOrder: number): CreatureCardHandles
	local button = Instance.new("TextButton")
	button.Name = "CreatureCard"
	button.LayoutOrder = layoutOrder
	button.BackgroundColor3 = COLORS.Card
	button.Text = ""
	button.AutoButtonColor = true
	button.Parent = parent
	addCorner(button, 8)
	local stroke = addStroke(button, COLORS.Border, 1.2)

	local accentBar = Instance.new("Frame")
	accentBar.Name = "RarityAccentBar"
	accentBar.Size = UDim2.new(1, 0, 0, 4)
	accentBar.BackgroundColor3 = COLORS.Border
	accentBar.BorderSizePixel = 0
	accentBar.Parent = button
	addCorner(accentBar, 4)

	local emblemFrame = Instance.new("Frame")
	emblemFrame.Name = "Emblem"
	emblemFrame.Position = UDim2.new(0, 8, 0, 12)
	emblemFrame.Size = UDim2.fromOffset(32, 32)
	emblemFrame.BackgroundColor3 = COLORS.Backdrop
	emblemFrame.Parent = button
	addCorner(emblemFrame, 16)
	addStroke(emblemFrame, COLORS.Border, 1.2)

	local emblemLetter = Instance.new("TextLabel")
	emblemLetter.Size = UDim2.fromScale(1, 1)
	emblemLetter.BackgroundTransparency = 1
	emblemLetter.Text = "?"
	emblemLetter.TextColor3 = COLORS.TextPrimary
	emblemLetter.Font = Enum.Font.GothamBold
	emblemLetter.TextSize = 15
	emblemLetter.Parent = emblemFrame

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "NameLabel"
	nameLabel.Position = UDim2.new(0, 46, 0, 11)
	nameLabel.Size = UDim2.new(1, -54, 0, 18)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Text = "Creature"
	nameLabel.TextColor3 = COLORS.TextPrimary
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 12
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	nameLabel.Parent = button

	local levelLabel = Instance.new("TextLabel")
	levelLabel.Name = "LevelLabel"
	levelLabel.Position = UDim2.new(0, 46, 0, 29)
	levelLabel.Size = UDim2.new(1, -54, 0, 14)
	levelLabel.BackgroundTransparency = 1
	levelLabel.Text = "Lv. 1"
	levelLabel.TextColor3 = COLORS.TextMuted
	levelLabel.Font = Enum.Font.GothamSemibold
	levelLabel.TextSize = 10
	levelLabel.TextXAlignment = Enum.TextXAlignment.Left
	levelLabel.Parent = button

	local rarityBadge = Instance.new("TextLabel")
	rarityBadge.Name = "RarityBadge"
	rarityBadge.Position = UDim2.new(0, 8, 0, 50)
	rarityBadge.Size = UDim2.fromOffset(66, 16)
	rarityBadge.BackgroundColor3 = COLORS.Panel
	rarityBadge.Text = "COMMON"
	rarityBadge.TextColor3 = COLORS.TextPrimary
	rarityBadge.Font = Enum.Font.GothamBold
	rarityBadge.TextSize = 9
	rarityBadge.Parent = button
	addCorner(rarityBadge, 4)

	local primaryTypeBadge = Instance.new("TextLabel")
	primaryTypeBadge.Name = "PrimaryTypeBadge"
	primaryTypeBadge.Position = UDim2.new(0, 8, 0, 70)
	primaryTypeBadge.Size = UDim2.fromOffset(66, 16)
	primaryTypeBadge.BackgroundColor3 = COLORS.Panel
	primaryTypeBadge.Text = "Type"
	primaryTypeBadge.TextColor3 = COLORS.TextPrimary
	primaryTypeBadge.Font = Enum.Font.GothamBold
	primaryTypeBadge.TextSize = 9
	primaryTypeBadge.Parent = button
	addCorner(primaryTypeBadge, 4)

	local secondaryTypeBadge = Instance.new("TextLabel")
	secondaryTypeBadge.Name = "SecondaryTypeBadge"
	secondaryTypeBadge.Position = UDim2.new(0, 78, 0, 70)
	secondaryTypeBadge.Size = UDim2.fromOffset(68, 16)
	secondaryTypeBadge.BackgroundColor3 = COLORS.Panel
	secondaryTypeBadge.Text = ""
	secondaryTypeBadge.TextColor3 = COLORS.TextPrimary
	secondaryTypeBadge.Font = Enum.Font.GothamBold
	secondaryTypeBadge.TextSize = 9
	secondaryTypeBadge.Visible = false
	secondaryTypeBadge.Parent = button
	addCorner(secondaryTypeBadge, 4)

	local roleLabel = Instance.new("TextLabel")
	roleLabel.Name = "RoleLabel"
	roleLabel.Position = UDim2.new(0, 8, 0, 92)
	roleLabel.Size = UDim2.new(0.55, 0, 0, 14)
	roleLabel.BackgroundTransparency = 1
	roleLabel.Text = "Role"
	roleLabel.TextColor3 = COLORS.TextMuted
	roleLabel.Font = Enum.Font.GothamSemibold
	roleLabel.TextSize = 10
	roleLabel.TextXAlignment = Enum.TextXAlignment.Left
	roleLabel.Parent = button

	local companionTag = Instance.new("TextLabel")
	companionTag.Name = "CompanionTag"
	companionTag.AnchorPoint = Vector2.new(1, 0)
	companionTag.Position = UDim2.new(1, -8, 0, 90)
	companionTag.Size = UDim2.fromOffset(54, 16)
	companionTag.BackgroundColor3 = COLORS.CompanionBadge
	companionTag.Text = "Slot 1"
	companionTag.TextColor3 = COLORS.TextPrimary
	companionTag.Font = Enum.Font.GothamBold
	companionTag.TextSize = 9
	companionTag.Visible = false
	companionTag.Parent = button
	addCorner(companionTag, 4)

	return {
		UniqueId = "",
		Button = button,
		Stroke = stroke,
		AccentBar = accentBar,
		EmblemFrame = emblemFrame,
		EmblemLetter = emblemLetter,
		NameLabel = nameLabel,
		LevelLabel = levelLabel,
		RarityBadge = rarityBadge,
		PrimaryTypeBadge = primaryTypeBadge,
		SecondaryTypeBadge = secondaryTypeBadge,
		RoleLabel = roleLabel,
		CompanionTag = companionTag,
	}
end

function CollectionUIView.ApplyElementBadge(badge: TextLabel, elementId: string?)
	if not elementId then
		badge.Visible = false
		return
	end
	local def = ElementTypes.Get(elementId)
	badge.Visible = true
	badge.Text = if def then def.DisplayName else elementId
	badge.BackgroundColor3 = if def then def.Color else COLORS.Panel
end

function CollectionUIView.ApplyRarityBadge(badge: TextLabel, rarityId: string)
	local visual = RarityVisualConfig.Get(rarityId)
	badge.Text = string.upper(rarityId)
	badge.BackgroundColor3 = visual.AccentColor
	badge.TextColor3 = visual.BadgeTextColor
end

CollectionUIView.Colors = COLORS

return CollectionUIView
