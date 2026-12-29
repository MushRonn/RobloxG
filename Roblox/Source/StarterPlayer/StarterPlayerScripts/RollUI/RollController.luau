--!strict
--[[
	RollController.luau
	Coordinates RollUIView, RollRevealAnimator, and RollNetworkClient.
	Synchronizes display state from server timestamps and enforces safe loading/error recovery.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CreatureData = Shared:WaitForChild("CreatureData")
local CreatureRegistry = require(CreatureData:WaitForChild("CreatureRegistry"))
local Types = require(Shared:WaitForChild("Types"))

local RollUIView = require(script.Parent:WaitForChild("RollUIView"))
local RollRevealAnimator = require(script.Parent:WaitForChild("RollRevealAnimator"))
local RollNetworkClient = require(script.Parent:WaitForChild("RollNetworkClient"))

local RollController = {}

local FRIENDLY_ERRORS: { [string]: string } = {
	COOLDOWN_ACTIVE = "Free roll is still on cooldown.",
	NO_BONUS_ROLLS = "You have no bonus rolls remaining.",
	SESSION_NOT_ACTIVE = "Your session is still loading. Please wait a moment.",
	RATE_LIMITED = "You are rolling too fast. Please wait a second.",
	DUPLICATE_REQUEST = "A roll is already being processed.",
	INVALID_REQUEST = "Unable to process roll request.",
	INVALID_ROLL_MODE = "Invalid roll mode selected.",
	CREATURE_CREATION_FAILED = "Could not store rolled creature. Please try again.",
	UNEXPECTED_RESPONSE = "Received an unexpected server response.",
	REQUEST_TIMEOUT = "Server did not respond in time. Please try again.",
}

local ui: RollUIView.RollUIHandles? = nil
local connections: { RBXScriptConnection } = {}
local isRunning = false
local isRolling = false
local activeRequestId: string? = nil
local requestCounter = 0
local onRollSuccessCallback: ((any) -> ())? = nil
local onOpenCallback: (() -> ())? = nil

local bonusRolls = 0
local nextFreeRollAt = 0
local serverTimeOffset = 0
local hasSyncedState = false

local function getEstimatedServerTime(): number
	return os.time() + serverTimeOffset
end

local function getRemainingCooldown(): number
	return math.max(0, nextFreeRollAt - getEstimatedServerTime())
end

local function formatCooldown(seconds: number): string
	local rounded = math.ceil(seconds)
	if rounded >= 60 then
		local mins = math.floor(rounded / 60)
		local secs = rounded % 60
		return string.format("%dm %02ds", mins, secs)
	end
	return string.format("%ds", rounded)
end

local function setStatusMessage(text: string, isError: boolean)
	if not ui then
		return
	end
	ui.StatusLabel.Text = text
	ui.StatusLabel.TextColor3 = if isError then RollUIView.Colors.ErrorText else RollUIView.Colors.InfoText
end

local function refreshControls()
	if not ui then
		return
	end

	local remaining = getRemainingCooldown()
	ui.BonusBalanceLabel.Text = string.format("Bonus: %d", bonusRolls)

	if isRolling then
		ui.FreeRollButton.Text = "Rolling..."
		ui.FreeRollButton.BackgroundColor3 = RollUIView.Colors.DisabledButton
		ui.FreeRollButton.AutoButtonColor = false

		ui.BonusRollButton.Text = string.format("Bonus Roll (%d)", bonusRolls)
		ui.BonusRollButton.BackgroundColor3 = RollUIView.Colors.DisabledButton
		ui.BonusRollButton.AutoButtonColor = false
		return
	end

	if remaining > 0 then
		local cdStr = formatCooldown(remaining)
		ui.FreeRollButton.Text = string.format("Wait %s", cdStr)
		ui.FreeRollButton.BackgroundColor3 = RollUIView.Colors.DisabledButton
		ui.FreeRollButton.AutoButtonColor = false
		ui.CooldownInfoLabel.Text = string.format("Next free roll in %s", cdStr)
	else
		ui.FreeRollButton.Text = "Free Roll"
		ui.FreeRollButton.BackgroundColor3 = RollUIView.Colors.FreeButton
		ui.FreeRollButton.AutoButtonColor = true
		ui.CooldownInfoLabel.Text = "Free roll is ready!"
	end

	ui.BonusRollButton.Text = string.format("Bonus Roll (%d)", bonusRolls)
	if bonusRolls > 0 then
		ui.BonusRollButton.BackgroundColor3 = RollUIView.Colors.BonusButton
		ui.BonusRollButton.AutoButtonColor = true
	else
		ui.BonusRollButton.BackgroundColor3 = RollUIView.Colors.DisabledButton
		ui.BonusRollButton.AutoButtonColor = false
	end
end

local function presentRevealedCreature(result: any)
	if not ui then
		return
	end

	local def = CreatureRegistry.GetById(result.DefinitionId)
	local displayName = if def then def.DisplayName else tostring(result.DisplayName)
	local roleText = if def then def.Role else "Creature"
	local descText = if def then def.Description else "Discovered via server roll."

	ui.CreatureNameLabel.Text = displayName
	ui.EmblemLetterLabel.Text = string.sub(displayName, 1, 1)
	ui.EmblemLetterLabel.TextColor3 = RollUIView.Colors.TextPrimary

	RollUIView.ApplyRarityBadge(ui.RarityBadge, result.Rarity)
	RollUIView.ApplyElementBadge(ui.PrimaryTypeBadge, result.PrimaryType)
	RollUIView.ApplyElementBadge(ui.SecondaryTypeBadge, result.SecondaryType)

	ui.RoleDescLabel.Text = string.format("[%s] %s", roleText, descText)

	RollRevealAnimator.PlayReveal(
		ui.StageCard,
		ui.StageStroke,
		ui.EmblemFrame,
		ui.EmblemScale,
		result.Rarity
	)
end

local function onRollResult(result: any)
	isRolling = false
	activeRequestId = nil
	requestCounter += 1

	if type(result.ServerTime) == "number" then
		serverTimeOffset = result.ServerTime - os.time()
	end
	if type(result.RemainingBonusRolls) == "number" then
		bonusRolls = result.RemainingBonusRolls
	end
	if type(result.NextFreeRollAt) == "number" then
		nextFreeRollAt = result.NextFreeRollAt
	end
	hasSyncedState = true

	if result.Success then
		presentRevealedCreature(result)
		setStatusMessage(string.format("Obtained %s (%s)!", tostring(result.DisplayName), tostring(result.Rarity)), false)
		if onRollSuccessCallback then
			onRollSuccessCallback(result)
		end
	else
		local code = tostring(result.ErrorCode or "INVALID_REQUEST")
		local friendly = FRIENDLY_ERRORS[code] or "Roll could not be completed."
		setStatusMessage(friendly, true)
	end

	refreshControls()
end

local function onStateSync(snapshot: RollNetworkClient.StateSyncPayload)
	serverTimeOffset = snapshot.ServerTime - os.time()
	bonusRolls = snapshot.BonusRolls
	nextFreeRollAt = snapshot.NextFreeRollAt
	hasSyncedState = true
	refreshControls()
end

local function triggerRoll(rollMode: Types.RollMode)
	if isRolling then
		return
	end

	if rollMode == "Free" and getRemainingCooldown() > 0 then
		setStatusMessage(FRIENDLY_ERRORS.COOLDOWN_ACTIVE, true)
		return
	end

	if rollMode == "Bonus" and bonusRolls <= 0 then
		setStatusMessage(FRIENDLY_ERRORS.NO_BONUS_ROLLS, true)
		return
	end

	isRolling = true
	requestCounter += 1
	local myCounter = requestCounter
	activeRequestId = RollNetworkClient.SendRollRequest(rollMode)
	setStatusMessage("Contacting server...", false)
	refreshControls()

	-- Safety timeout so UI never stays stuck in loading state
	task.delay(10, function()
		if isRunning and isRolling and requestCounter == myCounter then
			isRolling = false
			activeRequestId = nil
			setStatusMessage(FRIENDLY_ERRORS.REQUEST_TIMEOUT, true)
			refreshControls()
		end
	end)
end

function RollController.Start()
	if isRunning then
		return
	end
	isRunning = true

	local handles = RollUIView.Create()
	ui = handles

	RollNetworkClient.Connect(onRollResult, onStateSync)

	table.insert(
		connections,
		handles.FreeRollButton.Activated:Connect(function()
			triggerRoll("Free")
		end)
	)

	table.insert(
		connections,
		handles.BonusRollButton.Activated:Connect(function()
			triggerRoll("Bonus")
		end)
	)

	table.insert(
		connections,
		handles.CloseButton.Activated:Connect(function()
			RollController.SetVisible(false)
		end)
	)

	table.insert(
		connections,
		handles.ToggleOpenButton.Activated:Connect(function()
			RollController.SetVisible(true)
		end)
	)

	table.insert(
		connections,
		handles.EffectsToggleButton.Activated:Connect(function()
			local nextReduced = not RollRevealAnimator.IsReducedEffects()
			RollRevealAnimator.SetReducedEffects(nextReduced)
			handles.EffectsToggleButton.Text = if nextReduced then "FX: Off" else "FX: On"
		end)
	)

	refreshControls()

	-- Initial state sync (retries briefly until PlayerSessionService finishes loading)
	task.spawn(function()
		for _ = 1, 5 do
			if not isRunning or hasSyncedState then
				break
			end
			RollNetworkClient.RequestStateSync()
			task.wait(1)
		end
	end)

	-- Visual cooldown ticker (1s)
	task.spawn(function()
		while isRunning do
			task.wait(1)
			if isRunning then
				refreshControls()
			end
		end
	end)
end

function RollController.SetOnRollSuccess(callback: ((any) -> ())?)
	onRollSuccessCallback = callback
end

function RollController.SetOnOpenCallback(callback: (() -> ())?)
	onOpenCallback = callback
end

function RollController.SetVisible(visible: boolean)
	if not ui then
		return
	end
	if visible and onOpenCallback then
		onOpenCallback()
	end
	ui.MainPanel.Visible = visible
	ui.ToggleOpenButton.Visible = not visible
end

function RollController.Stop()
	isRunning = false
	RollRevealAnimator.CancelAll()
	RollNetworkClient.Disconnect()
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
	if ui then
		ui.Destroy()
		ui = nil
	end
end

return RollController
