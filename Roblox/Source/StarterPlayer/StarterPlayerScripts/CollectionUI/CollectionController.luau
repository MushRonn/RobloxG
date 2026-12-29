--!strict
--[[
	CollectionController.luau
	Coordinates CollectionUIView, CollectionNetworkClient, and CollectionQueryUtil.
	Displays server-owned creatures, handles sorting/filtering/searching,
	manages 3-slot companion assignments, and refreshes on roll completion.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local CreatureData = Shared:WaitForChild("CreatureData")
local Utilities = Shared:WaitForChild("Utilities")

local Types = require(Shared:WaitForChild("Types"))
local RarityTiers = require(Config:WaitForChild("RarityTiers"))
local RarityVisualConfig = require(Config:WaitForChild("RarityVisualConfig"))
local ElementTypes = require(Config:WaitForChild("ElementTypes"))
local CreatureRoles = require(Config:WaitForChild("CreatureRoles"))
local CreatureStats = require(Config:WaitForChild("CreatureStats"))
local CreatureRegistry = require(CreatureData:WaitForChild("CreatureRegistry"))
local CollectionQueryUtil = require(Utilities:WaitForChild("CollectionQueryUtil"))

local RollRevealAnimator = require(script.Parent.Parent:WaitForChild("RollUI"):WaitForChild("RollRevealAnimator"))
local CollectionUIView = require(script.Parent:WaitForChild("CollectionUIView"))
local CollectionNetworkClient = require(script.Parent:WaitForChild("CollectionNetworkClient"))

local CollectionController = {}

local SORT_FIELDS: { CollectionQueryUtil.SortField } = { "Rarity", "Level", "Name", "Type", "Role" }
local COMPANION_FILTERS: { CollectionQueryUtil.CompanionFilter } = { "All", "Companions", "Unassigned" }
local MAX_BASE_STAT = 255

local ui: CollectionUIView.CollectionUIHandles? = nil
local connections: { RBXScriptConnection } = {}
local cardConnections: { RBXScriptConnection } = {}
local cardHandles: { CollectionUIView.CreatureCardHandles } = {}

local isRunning = false
local isVisible = false
local isActionPending = false
local hasSynced = false

local ownedCreatures: { Types.CreatureInstance } = {}
local activeSlots: { [number]: string? } = {}
local allEntries: { CollectionQueryUtil.CollectionEntry } = {}
local entryByUniqueId: { [string]: CollectionQueryUtil.CollectionEntry } = {}

local selectedUniqueId: string? = nil
local pendingSelectUniqueId: string? = nil
local onOpenCallback: (() -> ())? = nil
local openTween: Tween? = nil

local sortIndex = 1
local sortAscending = false
local searchText = ""
local rarityFilterIndex = 0 -- 0 = All
local typeFilterIndex = 0 -- 0 = All
local roleFilterIndex = 0 -- 0 = All
local companionFilterIndex = 1 -- 1 = All

local function setStatus(text: string, isError: boolean)
	if not ui then
		return
	end
	ui.StatusLabel.Text = text
	ui.StatusLabel.TextColor3 = if isError then CollectionUIView.Colors.ErrorText else CollectionUIView.Colors.InfoText
end

local function getCurrentRarityFilter(): string
	if rarityFilterIndex == 0 then
		return "All"
	end
	local list = RarityTiers.GetOrdered()
	local def = list[rarityFilterIndex]
	return if def then def.Id else "All"
end

local function getCurrentTypeFilter(): string
	if typeFilterIndex == 0 then
		return "All"
	end
	local list = ElementTypes.GetOrdered()
	local def = list[typeFilterIndex]
	return if def then def.Id else "All"
end

local function getCurrentRoleFilter(): string
	if roleFilterIndex == 0 then
		return "All"
	end
	local list = CreatureRoles.GetOrdered()
	local def = list[roleFilterIndex]
	return if def then def.Id else "All"
end

local function getCurrentCompanionFilter(): CollectionQueryUtil.CompanionFilter
	return COMPANION_FILTERS[companionFilterIndex] or "All"
end

local function getCurrentSortField(): CollectionQueryUtil.SortField
	return SORT_FIELDS[sortIndex] or "Rarity"
end

local function clearCards()
	for _, conn in ipairs(cardConnections) do
		conn:Disconnect()
	end
	table.clear(cardConnections)

	for _, card in ipairs(cardHandles) do
		card.Button:Destroy()
	end
	table.clear(cardHandles)
end

local function updateToolbarLabels()
	if not ui then
		return
	end
	ui.SortFieldButton.Text = "Sort: " .. getCurrentSortField()
	ui.SortDirButton.Text = if sortAscending then "Asc" else "Desc"
	ui.RarityFilterButton.Text = "Rarity: " .. getCurrentRarityFilter()
	ui.TypeFilterButton.Text = "Type: " .. getCurrentTypeFilter()
	ui.RoleFilterButton.Text = "Role: " .. getCurrentRoleFilter()
	ui.CompanionFilterButton.Text = "Party: " .. getCurrentCompanionFilter()
end

local function renderCompanionBar()
	if not ui then
		return
	end

	for _, slotHandle in ipairs(ui.CompanionSlots) do
		local uid = activeSlots[slotHandle.SlotIndex]
		local entry = if uid then entryByUniqueId[uid] else nil

		if entry then
			local visual = RarityVisualConfig.Get(entry.Definition.Rarity)
			slotHandle.Stroke.Color = visual.AccentColor
			slotHandle.EmblemStroke.Color = visual.AccentColor
			slotHandle.EmblemLetter.Text = string.sub(entry.Definition.DisplayName, 1, 1)
			slotHandle.EmblemLetter.TextColor3 = CollectionUIView.Colors.TextPrimary
			slotHandle.NameLabel.Text = entry.Definition.DisplayName
			slotHandle.MetaLabel.Text = string.format("Lv. %d - %s", entry.Instance.Level, entry.Definition.Role)
			slotHandle.UnassignButton.Visible = true
		else
			slotHandle.Stroke.Color = CollectionUIView.Colors.Border
			slotHandle.EmblemStroke.Color = CollectionUIView.Colors.Border
			slotHandle.EmblemLetter.Text = tostring(slotHandle.SlotIndex)
			slotHandle.EmblemLetter.TextColor3 = CollectionUIView.Colors.TextMuted
			slotHandle.NameLabel.Text = string.format("Slot %d: Empty", slotHandle.SlotIndex)
			slotHandle.MetaLabel.Text = "Click to assign selected"
			slotHandle.UnassignButton.Visible = false
		end
	end
end

local function renderDetailPanel()
	if not ui then
		return
	end

	local entry = if selectedUniqueId then entryByUniqueId[selectedUniqueId] else nil
	if not entry then
		ui.DetailEmptyLabel.Visible = true
		ui.DetailContent.Visible = false
		return
	end

	ui.DetailEmptyLabel.Visible = false
	ui.DetailContent.Visible = true

	local def = entry.Definition
	local inst = entry.Instance
	local visual = RarityVisualConfig.Get(def.Rarity)

	ui.DetailEmblemStroke.Color = visual.AccentColor
	ui.DetailEmblemLetter.Text = string.sub(def.DisplayName, 1, 1)
	ui.DetailNameLabel.Text = def.DisplayName
	ui.DetailLevelExpLabel.Text = string.format("Level %d  |  EXP %d", inst.Level, inst.Experience)

	CollectionUIView.ApplyRarityBadge(ui.DetailRarityBadge, def.Rarity)
	CollectionUIView.ApplyElementBadge(ui.DetailPrimaryTypeBadge, def.PrimaryType)
	CollectionUIView.ApplyElementBadge(ui.DetailSecondaryTypeBadge, def.SecondaryType)
	ui.DetailRoleBadge.Text = def.Role
	ui.DetailDescriptionLabel.Text = def.Description

	local statsMap = def.BaseStats :: { [string]: number }
	for _, statDef in ipairs(CreatureStats.GetOrdered()) do
		local row = ui.StatRows[statDef.Id]
		if row then
			local value = statsMap[statDef.Id] or 0
			row.ValueLabel.Text = tostring(value)
			row.FillBar.Size = UDim2.fromScale(math.clamp(value / MAX_BASE_STAT, 0.04, 1), 1)
		end
	end

	if entry.IsCompanion and entry.AssignedSlot then
		ui.DetailCompanionStatusLabel.Text = string.format("Active Companion in Slot %d", entry.AssignedSlot)
		ui.DetailCompanionStatusLabel.TextColor3 = CollectionUIView.Colors.InfoText
	else
		ui.DetailCompanionStatusLabel.Text = "Not in active party"
		ui.DetailCompanionStatusLabel.TextColor3 = CollectionUIView.Colors.TextMuted
	end

	for slotIndex = 1, 3 do
		local btn = ui.AssignSlotButtons[slotIndex]
		local occupantId = activeSlots[slotIndex]
		if occupantId == inst.UniqueId then
			btn.Text = string.format("Unassign S%d", slotIndex)
			btn.BackgroundColor3 = CollectionUIView.Colors.DangerButton
		elseif occupantId ~= nil then
			btn.Text = string.format("Replace S%d", slotIndex)
			btn.BackgroundColor3 = CollectionUIView.Colors.SecondaryButton
		else
			btn.Text = string.format("Assign S%d", slotIndex)
			btn.BackgroundColor3 = CollectionUIView.Colors.PrimaryButton
		end
	end
end

local function updateCardSelectionHighlights()
	for _, card in ipairs(cardHandles) do
		local entry = entryByUniqueId[card.UniqueId]
		if card.UniqueId == selectedUniqueId then
			card.Stroke.Color = CollectionUIView.Colors.SelectedBorder
			card.Stroke.Thickness = 2
		elseif entry then
			local visual = RarityVisualConfig.Get(entry.Definition.Rarity)
			card.Stroke.Color = CollectionUIView.Colors.Border
			card.Stroke.Thickness = 1.2
			card.AccentBar.BackgroundColor3 = visual.AccentColor
		end
	end
end

local function renderGrid()
	if not ui then
		return
	end

	clearCards()

	local filtered = CollectionQueryUtil.FilterEntries(allEntries, {
		SearchText = searchText,
		Rarity = getCurrentRarityFilter(),
		ElementType = getCurrentTypeFilter(),
		Role = getCurrentRoleFilter(),
		CompanionFilter = getCurrentCompanionFilter(),
	})

	local sorted = CollectionQueryUtil.SortEntries(filtered, getCurrentSortField(), sortAscending)

	ui.OwnedCountLabel.Text = string.format("%d Owned", #allEntries)

	if #allEntries == 0 then
		ui.EmptyStateLabel.Text = "No creatures yet. Roll to discover your first companion!"
		ui.EmptyStateLabel.Visible = true
	elseif #sorted == 0 then
		ui.EmptyStateLabel.Text = "No creatures match your current search or filters."
		ui.EmptyStateLabel.Visible = true
	else
		ui.EmptyStateLabel.Visible = false
	end

	for index, entry in ipairs(sorted) do
		local def = entry.Definition
		local inst = entry.Instance
		local visual = RarityVisualConfig.Get(def.Rarity)

		local card = CollectionUIView.CreateCreatureCard(ui.CreatureGridScroll, index)
		card.UniqueId = inst.UniqueId
		card.AccentBar.BackgroundColor3 = visual.AccentColor
		card.EmblemLetter.Text = string.sub(def.DisplayName, 1, 1)
		card.NameLabel.Text = def.DisplayName
		card.LevelLabel.Text = string.format("Lv. %d", inst.Level)
		card.RoleLabel.Text = def.Role

		CollectionUIView.ApplyRarityBadge(card.RarityBadge, def.Rarity)
		CollectionUIView.ApplyElementBadge(card.PrimaryTypeBadge, def.PrimaryType)
		CollectionUIView.ApplyElementBadge(card.SecondaryTypeBadge, def.SecondaryType)

		if entry.IsCompanion and entry.AssignedSlot then
			card.CompanionTag.Text = string.format("Slot %d", entry.AssignedSlot)
			card.CompanionTag.Visible = true
		else
			card.CompanionTag.Visible = false
		end

		table.insert(cardHandles, card)
		table.insert(
			cardConnections,
			card.Button.Activated:Connect(function()
				selectedUniqueId = inst.UniqueId
				updateCardSelectionHighlights()
				renderDetailPanel()
			end)
		)
	end

	updateCardSelectionHighlights()
end

local function rebuildEntriesAndRender()
	allEntries = CollectionQueryUtil.BuildEntries(ownedCreatures, activeSlots)
	table.clear(entryByUniqueId)
	for _, entry in ipairs(allEntries) do
		entryByUniqueId[entry.Instance.UniqueId] = entry
	end

	if pendingSelectUniqueId and entryByUniqueId[pendingSelectUniqueId] then
		selectedUniqueId = pendingSelectUniqueId
		pendingSelectUniqueId = nil
	elseif selectedUniqueId and not entryByUniqueId[selectedUniqueId] then
		selectedUniqueId = nil
	end

	if not selectedUniqueId and #allEntries > 0 then
		local sortedDefault = CollectionQueryUtil.SortEntries(allEntries, getCurrentSortField(), sortAscending)
		if sortedDefault[1] then
			selectedUniqueId = sortedDefault[1].Instance.UniqueId
		end
	end

	updateToolbarLabels()
	renderCompanionBar()
	renderGrid()
	renderDetailPanel()
end

local function requestAssign(uniqueId: string, slotIndex: number, replaceOccupied: boolean)
	if isActionPending then
		setStatus("Please wait for the previous companion update to finish.", true)
		return
	end
	isActionPending = true
	setStatus(string.format("Updating companion slot %d...", slotIndex), false)
	CollectionNetworkClient.SendAssignCompanion(uniqueId, slotIndex, replaceOccupied)
end

local function requestUnassign(slotIndex: number)
	if isActionPending then
		setStatus("Please wait for the previous companion update to finish.", true)
		return
	end
	isActionPending = true
	setStatus(string.format("Removing companion from slot %d...", slotIndex), false)
	CollectionNetworkClient.SendUnassignCompanion(slotIndex)
end

local function onCollectionSync(payload: CollectionNetworkClient.CollectionSyncPayload)
	hasSynced = true
	if not payload.Success then
		setStatus(payload.ErrorMessage or "Unable to load creature collection.", true)
		return
	end

	ownedCreatures = payload.Creatures
	activeSlots = payload.ActiveCompanionSlots
	rebuildEntriesAndRender()

	if pendingSelectUniqueId == nil then
		setStatus(string.format("Collection synced (%d creatures).", #ownedCreatures), false)
	end
end

local function onCompanionResult(payload: CollectionNetworkClient.CompanionActionPayload)
	isActionPending = false
	activeSlots = payload.ActiveCompanionSlots

	if payload.Success then
		rebuildEntriesAndRender()
		if payload.Action == "Assign" then
			setStatus(string.format("Assigned companion to Slot %d.", tonumber(payload.Slot) or 0), false)
		else
			setStatus(string.format("Unassigned companion from Slot %d.", tonumber(payload.Slot) or 0), false)
		end
	else
		rebuildEntriesAndRender()
		setStatus(payload.ErrorMessage or "Could not update companion slot.", true)
	end
end

function CollectionController.SetVisible(visible: boolean)
	isVisible = visible
	if not ui then
		return
	end

	if openTween then
		openTween:Cancel()
		openTween:Destroy()
		openTween = nil
	end

	if visible then
		if onOpenCallback then
			onOpenCallback()
		end
		ui.MainPanel.Visible = true
		ui.ToggleOpenButton.Visible = false
		if not RollRevealAnimator.IsReducedEffects() then
			ui.PanelScale.Scale = 0.94
			openTween = TweenService:Create(
				ui.PanelScale,
				TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Scale = 1 }
			)
			openTween:Play()
		else
			ui.PanelScale.Scale = 1
		end
		CollectionController.Refresh()
	else
		ui.MainPanel.Visible = false
		ui.ToggleOpenButton.Visible = true
	end
end

function CollectionController.IsVisible(): boolean
	return isVisible
end

function CollectionController.SetOnOpenCallback(callback: (() -> ())?)
	onOpenCallback = callback
end

function CollectionController.Refresh()
	if not isRunning then
		return
	end
	CollectionNetworkClient.RequestCollection()
end

function CollectionController.OnCreatureRolled(result: any)
	if not isRunning or type(result) ~= "table" or not result.Success then
		return
	end

	if type(result.UniqueId) == "string" then
		pendingSelectUniqueId = result.UniqueId
	end

	local def = if type(result.DefinitionId) == "string" then CreatureRegistry.GetById(result.DefinitionId) else nil
	local displayName = if def then def.DisplayName else tostring(result.DisplayName or "Creature")
	setStatus(string.format("Acquired %s! Collection updated.", displayName), false)
	CollectionNetworkClient.RequestCollection()
end

function CollectionController.Start()
	if isRunning then
		return
	end
	isRunning = true

	local handles = CollectionUIView.Create()
	ui = handles

	CollectionNetworkClient.Connect(onCollectionSync, onCompanionResult)

	table.insert(
		connections,
		handles.ToggleOpenButton.Activated:Connect(function()
			CollectionController.SetVisible(true)
		end)
	)

	table.insert(
		connections,
		handles.CloseButton.Activated:Connect(function()
			CollectionController.SetVisible(false)
		end)
	)

	table.insert(
		connections,
		handles.RefreshButton.Activated:Connect(function()
			setStatus("Refreshing collection...", false)
			CollectionController.Refresh()
		end)
	)

	table.insert(
		connections,
		handles.SearchBox:GetPropertyChangedSignal("Text"):Connect(function()
			searchText = handles.SearchBox.Text
			renderGrid()
		end)
	)

	table.insert(
		connections,
		handles.ClearSearchButton.Activated:Connect(function()
			handles.SearchBox.Text = ""
			searchText = ""
			renderGrid()
		end)
	)

	table.insert(
		connections,
		handles.SortFieldButton.Activated:Connect(function()
			sortIndex = (sortIndex % #SORT_FIELDS) + 1
			updateToolbarLabels()
			renderGrid()
		end)
	)

	table.insert(
		connections,
		handles.SortDirButton.Activated:Connect(function()
			sortAscending = not sortAscending
			updateToolbarLabels()
			renderGrid()
		end)
	)

	table.insert(
		connections,
		handles.RarityFilterButton.Activated:Connect(function()
			local total = #RarityTiers.GetOrdered()
			rarityFilterIndex = (rarityFilterIndex + 1) % (total + 1)
			updateToolbarLabels()
			renderGrid()
		end)
	)

	table.insert(
		connections,
		handles.TypeFilterButton.Activated:Connect(function()
			local total = #ElementTypes.GetOrdered()
			typeFilterIndex = (typeFilterIndex + 1) % (total + 1)
			updateToolbarLabels()
			renderGrid()
		end)
	)

	table.insert(
		connections,
		handles.RoleFilterButton.Activated:Connect(function()
			local total = #CreatureRoles.GetOrdered()
			roleFilterIndex = (roleFilterIndex + 1) % (total + 1)
			updateToolbarLabels()
			renderGrid()
		end)
	)

	table.insert(
		connections,
		handles.CompanionFilterButton.Activated:Connect(function()
			companionFilterIndex = (companionFilterIndex % #COMPANION_FILTERS) + 1
			updateToolbarLabels()
			renderGrid()
		end)
	)

	table.insert(
		connections,
		handles.ResetFiltersButton.Activated:Connect(function()
			searchText = ""
			handles.SearchBox.Text = ""
			sortIndex = 1
			sortAscending = false
			rarityFilterIndex = 0
			typeFilterIndex = 0
			roleFilterIndex = 0
			companionFilterIndex = 1
			updateToolbarLabels()
			renderGrid()
		end)
	)

	-- Companion party bar slot actions
	for _, slotHandle in ipairs(handles.CompanionSlots) do
		table.insert(
			connections,
			slotHandle.UnassignButton.Activated:Connect(function()
				requestUnassign(slotHandle.SlotIndex)
			end)
		)
		table.insert(
			connections,
			slotHandle.SelectButton.Activated:Connect(function()
				local uid = activeSlots[slotHandle.SlotIndex]
				if uid and entryByUniqueId[uid] then
					selectedUniqueId = uid
					updateCardSelectionHighlights()
					renderDetailPanel()
				elseif selectedUniqueId and entryByUniqueId[selectedUniqueId] then
					requestAssign(selectedUniqueId, slotHandle.SlotIndex, false)
				else
					setStatus("Select a creature first to assign it to a companion slot.", true)
				end
			end)
		)
	end

	-- Detail panel assign/unassign slot buttons
	for slotIndex, btn in ipairs(handles.AssignSlotButtons) do
		table.insert(
			connections,
			btn.Activated:Connect(function()
				if not selectedUniqueId then
					setStatus("Select a creature first.", true)
					return
				end
				local occupantId = activeSlots[slotIndex]
				if occupantId == selectedUniqueId then
					requestUnassign(slotIndex)
				elseif occupantId ~= nil then
					requestAssign(selectedUniqueId, slotIndex, true)
				else
					requestAssign(selectedUniqueId, slotIndex, false)
				end
			end)
		)
	end

	updateToolbarLabels()
	renderCompanionBar()
	renderDetailPanel()

	-- Initial collection sync (retries briefly while PlayerSessionService loads)
	task.spawn(function()
		for _ = 1, 5 do
			if not isRunning or hasSynced then
				break
			end
			CollectionNetworkClient.RequestCollection()
			task.wait(1)
		end
	end)
end

function CollectionController.Stop()
	isRunning = false
	isVisible = false
	if openTween then
		openTween:Cancel()
		openTween:Destroy()
		openTween = nil
	end
	CollectionNetworkClient.Disconnect()
	clearCards()
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
	if ui then
		ui.Destroy()
		ui = nil
	end
end

return CollectionController
