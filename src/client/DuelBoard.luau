--!strict
--[[
	DuelBoard (ModuleScript)
	Studio location: StarterPlayer > StarterPlayerScripts > Client > DuelBoard

	Draws the duel on screen and turns your clicks into requests to the server.
	It never decides a rule: the server sends a list of the actions you may take
	right now ("legal"), and every button here just sends one of them back.

	How to play with it:
	  - Click a card in your hand or on your side of the field. A menu lists
	    what you can do with it (Call to Left, Cast, Attack...). Click one.
	  - "Next phase" moves your turn on. "Pass" skips a Reaction window.
	  - Gold outline = something you can use right now.

	  - The duel plays out in the 3D arena behind the board: click a monster
	    or Gear there to act with it, just like clicking its card.
	  - "Show cards" brings back the flat field rows; "Hide board" (or the H
	    key) hides the board so you can look at the arena.
	  - The camera plays short cinematic shots (duel start, summons, attacks,
	    new turns). Click or press Space to skip one; "Cinematic camera" turns
	    them off. See ArenaView.

	The whole screen is built by code, so there is nothing to set up in
	StarterGui. Everything is rebuilt from each update the server sends.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CardDatabase = require(Shared:WaitForChild("Data"):WaitForChild("CardDatabase")) :: any
local StarterDecks = require(Shared:WaitForChild("Data"):WaitForChild("StarterDecks")) :: any

local ArenaView = require(script.Parent:WaitForChild("ArenaView")) :: any

local DuelBoard = {}

-- Colours --------------------------------------------------------------------

local COLORS = {
	background = Color3.fromRGB(18, 20, 30),
	panel = Color3.fromRGB(32, 36, 52),
	panelLight = Color3.fromRGB(48, 54, 76),
	slot = Color3.fromRGB(40, 44, 62),
	text = Color3.fromRGB(235, 238, 245),
	muted = Color3.fromRGB(150, 156, 175),
	gold = Color3.fromRGB(255, 205, 60),
	white = Color3.fromRGB(255, 255, 255),
	good = Color3.fromRGB(90, 200, 120),
	bad = Color3.fromRGB(235, 90, 90),
	button = Color3.fromRGB(70, 110, 220),
	buttonOff = Color3.fromRGB(60, 62, 75),
	cardBack = Color3.fromRGB(70, 50, 120),
}

local REALM_COLORS: { [string]: Color3 } = {
	EmberWilds = Color3.fromRGB(170, 70, 40),
	IronCitadel = Color3.fromRGB(60, 95, 140),
	Generic = Color3.fromRGB(105, 75, 150),
}

local PHASES = { "Stand", "Draw", "ChargeUp", "Main", "Attack", "Finale", "End" }
local PHASE_NAMES: { [string]: string } = {
	Setup = "Opening hand",
	Stand = "Stand",
	Draw = "Draw",
	ChargeUp = "Charge Up",
	Main = "Main",
	Attack = "Attack",
	Finale = "Finale",
	End = "End",
	GameOver = "Game over",
}
local PHASE_HINTS: { [string]: string } = {
	ChargeUp = "Click a hand card to put it into your Charge (you then draw 1), or press Next phase.",
	Main = "Click a hand card to call a monster, cast a spell or equip Gear. Press Next phase to attack.",
	Attack = "Click one of your standing monsters (or Gear) to attack. Press Next phase when done.",
	Finale = "If you hold a Finisher you can cast now, click it. Otherwise press Next phase to end your turn.",
}
local WINDOW_NAMES: { [string]: string } = {
	AttackDeclared = "an attack was declared",
	BeforeDamage = "damage is about to happen",
	EndOfTurn = "the turn is ending",
}
local KEYWORD_NAMES: { [string]: string } = {
	TwinStrike = "Twin Strike",
	TrinityStrike = "Trinity Strike",
	Pierce = "Pierce",
	EssenceWard = "Essence Ward",
	Shift = "Shift",
}

-- State ------------------------------------------------------------------------

local remotes: Folder
local gui: ScreenGui
local ui: { [string]: any } = {}
local latest: any = nil -- the last MatchUpdate from the server
local windowEndsAt: number? = nil
local messageClearAt = 0
local myName = "You"
local closeMenu: () -> () -- defined further down

-- Small helpers to build UI ------------------------------------------------------

local function corner(parent: Instance, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	c.Parent = parent
end

local function stroke(parent: Instance, color: Color3, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function frame(parent: Instance, name: string, pos: UDim2, size: UDim2, color: Color3?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = pos
	f.Size = size
	f.BackgroundColor3 = color or COLORS.panel
	f.BackgroundTransparency = if color then 0 else 0
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function label(parent: Instance, name: string, text: string, pos: UDim2, size: UDim2, maxSize: number?): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.Position = pos
	l.Size = size
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextColor3 = COLORS.text
	l.Font = Enum.Font.GothamMedium
	l.TextScaled = true
	l.TextWrapped = true
	l.Parent = parent
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = maxSize or 18
	limit.MinTextSize = 6
	limit.Parent = l
	return l
end

local function button(parent: Instance, name: string, text: string, pos: UDim2, size: UDim2, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Position = pos
	b.Size = size
	b.BackgroundColor3 = COLORS.button
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Text = text
	b.TextColor3 = COLORS.white
	b.Font = Enum.Font.GothamBold
	b.TextScaled = true
	b.Parent = parent
	corner(b, 6)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 6)
	pad.PaddingRight = UDim.new(0, 6)
	pad.PaddingTop = UDim.new(0, 3)
	pad.PaddingBottom = UDim.new(0, 3)
	pad.Parent = b
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 18
	limit.Parent = b
	b.Activated:Connect(onClick)
	return b
end

local function setEnabled(b: TextButton, enabled: boolean)
	b.Active = enabled
	b.AutoButtonColor = enabled
	b.BackgroundColor3 = if enabled then COLORS.button else COLORS.buttonOff
	b.TextColor3 = if enabled then COLORS.white else COLORS.muted
end

local function clear(container: Instance)
	for _, child in container:GetChildren() do
		if not child:IsA("UIBase") then -- keep layouts and padding
			child:Destroy()
		end
	end
end

-- Text helpers -------------------------------------------------------------------

local function cardDef(cardId: string?): any
	return if cardId then CardDatabase.get(cardId) else nil
end

local function opponentName(): string
	return if latest then latest.opponentName else "Rival"
end

local function costText(def: any): string
	local parts = {}
	if def.cost.charge and def.cost.charge > 0 then
		table.insert(parts, `{def.cost.charge} Charge`)
	end
	if def.cost.life and def.cost.life > 0 then
		table.insert(parts, `{def.cost.life} Life`)
	end
	return if #parts > 0 then table.concat(parts, " + ") else "Free"
end

local function keywordText(def: any): string
	local parts = {}
	for key, value in def.keywords or {} do
		if key == "Bloodbond" then
			table.insert(parts, `Bloodbond {value}`)
		elseif value then
			table.insert(parts, KEYWORD_NAMES[key] or key)
		end
	end
	table.sort(parts)
	return table.concat(parts, ", ")
end

-- Which side each chosen target of a card is on, in order.
local function chosenSides(def: any): { string }
	local sides = {}
	for _, effect in def.effects or {} do
		if effect.target == "ChosenOpponentMonster" or effect.target == "ChosenOwnMonster" then
			table.insert(sides, effect.target)
		end
	end
	return sides
end

-- The card in a ref ("Left", "Center", "Right", "Gear") on one Clasher's side.
local function cardAt(playerView: any, ref: string): any
	if ref == "Gear" then
		return playerView.gear
	end
	return playerView.field[ref]
end

local function nameAt(playerView: any, ref: string): string
	local card = cardAt(playerView, ref)
	local def = card and cardDef(card.cardId)
	return if def then def.name else ref
end

-- Replaces "Clasher 1" / "Clasher 2" in log lines with real names.
local function friendlyLog(line: string): string
	local you = latest and latest.view.you or 1
	local other = if you == 1 then 2 else 1
	line = string.gsub(line, `Clasher {you}'s`, "Your")
	line = string.gsub(line, `Clasher {other}'s`, opponentName() .. "'s")
	line = string.gsub(line, `Clasher {you}`, myName)
	line = string.gsub(line, `Clasher {other}`, opponentName())
	return line
end

-- A readable label for one legal action.
local function describe(action: any): string
	local view = latest.view
	local me = view.players[view.you]
	local them = view.players[if view.you == 1 then 2 else 1]
	local kind = action.type

	local function targetsText(def: any): string
		if not action.targets or #action.targets == 0 then
			return ""
		end
		local sides = chosenSides(def)
		local parts = {}
		for i, slot in action.targets do
			local side = sides[i]
			if side == "ChosenOwnMonster" then
				table.insert(parts, `your {nameAt(me, slot)} ({slot})`)
			else
				table.insert(parts, `{opponentName()}'s {nameAt(them, slot)} ({slot})`)
			end
		end
		return " on " .. table.concat(parts, " and ")
	end

	local handDef = nil
	if action.uid and me.hand then
		for _, card in me.hand do
			if card.uid == action.uid then
				handDef = cardDef(card.cardId)
			end
		end
	end

	if kind == "CallMonster" then
		return `Call to {action.slot}` .. (if handDef then targetsText(handDef) else "")
	elseif kind == "CastSpell" then
		return "Cast it" .. (if handDef then targetsText(handDef) else "")
	elseif kind == "EquipGear" then
		return "Equip it" .. (if handDef then targetsText(handDef) else "")
	elseif kind == "ChargeUp" then
		return "Charge Up with it (goes to your Charge, you draw 1)"
	elseif kind == "CastFinisher" then
		return "Cast this Finisher!"
	elseif kind == "Dismiss" then
		return "Dismiss (send it to your drop zone)"
	elseif kind == "Shift" then
		return `Shift to {action.toSlot}`
	elseif kind == "DeclareAttack" then
		local target = if action.target == "Player"
			then `{opponentName()} directly`
			else `{opponentName()}'s {nameAt(them, action.target)} ({action.target})`
		if #action.attackers > 1 then
			local names = {}
			for _, ref in action.attackers do
				table.insert(names, nameAt(me, ref))
			end
			return `Combo Strike ({table.concat(names, " + ")}) on {target}`
		end
		return `Attack {target}`
	end
	return kind
end

-- Networking -------------------------------------------------------------------------

local function sendAction(action: any)
	closeMenu()
	local remote = remotes:FindFirstChild("MatchAction") :: RemoteEvent?
	if remote then
		remote:FireServer(action)
	end
end

local function requestDuel(deckId: string)
	local remote = remotes:FindFirstChild("DuelRequest") :: RemoteEvent?
	if remote then
		remote:FireServer({ deckId = deckId })
	end
end

local function legalOfType(kind: string): any
	if not latest then
		return nil
	end
	for _, action in latest.legal do
		if action.type == kind then
			return action
		end
	end
	return nil
end

-- Action menu ----------------------------------------------------------------------------

closeMenu = function()
	if ui.menu then
		ui.menu.Visible = false
	end
end

local function openMenu(title: string, actions: { any })
	local menu = ui.menu
	clear(ui.menuList)
	ui.menuTitle.Text = title
	for i, action in actions do
		local b = button(ui.menuList, "Option" .. i, describe(action), UDim2.new(), UDim2.new(1, 0, 0, 34), function()
			sendAction(action)
		end)
		b.LayoutOrder = i
	end
	local cancel = button(ui.menuList, "Cancel", "Cancel", UDim2.new(), UDim2.new(1, 0, 0, 30), closeMenu)
	cancel.BackgroundColor3 = COLORS.buttonOff
	cancel.LayoutOrder = #actions + 1
	menu.Visible = true
end

-- Detail panel -----------------------------------------------------------------------------

local function showDetail(cardId: string?, live: any?)
	local def = cardDef(cardId)
	if not def then
		ui.detailName.Text = "Click a card to read it"
		ui.detailBody.Text = ""
		return
	end
	ui.detailName.Text = def.name
	local lines = {}
	local typeLine = def.type
	if def.reaction then
		typeLine ..= " (Reaction)"
	end
	table.insert(lines, `{typeLine}  |  {def.realm}  |  {def.rarity}`)
	table.insert(lines, `Cost: {costText(def)}`)
	if def.type == "Monster" then
		table.insert(lines, `Weight {def.weight or 0}`)
	end
	if def.power or def.defense or def.critical then
		local p = if live then live.power else def.power
		local d = if live then live.defense else def.defense
		local c = if live then live.critical else def.critical
		local stats = {}
		if p then
			table.insert(stats, `Power {p}`)
		end
		if d and def.type == "Monster" then
			table.insert(stats, `Defense {d}`)
		end
		if c then
			table.insert(stats, `Critical {c}`)
		end
		table.insert(lines, table.concat(stats, "   "))
	end
	if live and live.essenceCount and live.essenceCount > 0 then
		table.insert(lines, `Essence under it: {live.essenceCount}`)
	end
	local keywords = keywordText(def)
	if keywords ~= "" then
		table.insert(lines, `Keywords: {keywords}`)
	end
	if def.text then
		table.insert(lines, "")
		table.insert(lines, def.text)
	end
	if def.flavor then
		table.insert(lines, "")
		table.insert(lines, `"{def.flavor}"`)
	end
	ui.detailBody.Text = table.concat(lines, "\n")
end

-- Cards ------------------------------------------------------------------------------------------

-- Draws one card. `info` has cardId and (on the field) power/defense/critical/rested.
local function makeCard(parent: Instance, info: any, highlighted: boolean, onClick: (() -> ())?): TextButton
	local def = cardDef(info.cardId)
	local card = Instance.new("TextButton")
	card.Name = "Card"
	card.Text = ""
	card.AutoButtonColor = true
	card.BorderSizePixel = 0
	card.BackgroundColor3 = if def then (REALM_COLORS[def.realm] or COLORS.panelLight) else COLORS.cardBack
	card.Parent = parent
	corner(card, 6)
	stroke(card, if highlighted then COLORS.gold else Color3.fromRGB(0, 0, 0), if highlighted then 3 else 1)

	if def then
		label(card, "Name", def.name, UDim2.fromScale(0.05, 0.03), UDim2.fromScale(0.9, 0.3), 16)
		local typeText = def.type
		if def.type == "Monster" then
			typeText ..= ` W{def.weight or 0}`
		elseif def.reaction then
			typeText = "Reaction"
		end
		local t = label(card, "Type", typeText, UDim2.fromScale(0.05, 0.34), UDim2.fromScale(0.9, 0.16), 12)
		t.TextColor3 = Color3.fromRGB(230, 230, 230)
		local cost = label(card, "Cost", "Cost: " .. costText(def), UDim2.fromScale(0.05, 0.5), UDim2.fromScale(0.9, 0.16), 12)
		cost.TextColor3 = COLORS.gold
		local stats = {}
		local p = info.power or def.power
		local d = info.defense or def.defense
		local c = info.critical or def.critical
		if p then
			table.insert(stats, `P{p}`)
		end
		if d and def.type == "Monster" then
			table.insert(stats, `D{d}`)
		end
		if c then
			table.insert(stats, `C{c}`)
		end
		if #stats > 0 then
			local s = label(card, "Stats", table.concat(stats, " "), UDim2.fromScale(0.05, 0.7), UDim2.fromScale(0.9, 0.26), 18)
			s.Font = Enum.Font.GothamBold
		end
		if info.essenceCount and info.essenceCount > 0 then
			local e = label(card, "Essence", `+{info.essenceCount} Ess`, UDim2.fromScale(0.55, 0.5), UDim2.fromScale(0.42, 0.16), 11)
			e.TextColor3 = COLORS.good
		end
	else
		label(card, "Back", "BuddyCard\nBrawl", UDim2.fromScale(0.05, 0.3), UDim2.fromScale(0.9, 0.4), 12)
	end

	if info.rested then
		local shade = frame(card, "Rested", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.new(0, 0, 0))
		shade.BackgroundTransparency = 0.45
		corner(shade, 6)
		local r = label(shade, "RestedText", "RESTED", UDim2.fromScale(0, 0.35), UDim2.fromScale(1, 0.3), 16)
		r.TextColor3 = COLORS.muted
		r.Font = Enum.Font.GothamBold
	end

	card.Activated:Connect(function()
		showDetail(info.cardId, info)
		if onClick then
			onClick()
		end
	end)
	return card
end

-- Building the screen once -------------------------------------------------------------------------

local function buildFieldRow(parent: Instance, name: string, y: number, height: number): { [string]: Frame }
	local row = frame(parent, name, UDim2.fromScale(0, y), UDim2.fromScale(1, height), COLORS.background)
	row.BackgroundTransparency = 1
	local slots = {}
	local refs = { "Left", "Center", "Right", "Gear" }
	for i, ref in refs do
		local width = if ref == "Gear" then 0.17 else 0.2
		local x = 0.04 + (i - 1) * 0.235
		local slot = frame(row, ref, UDim2.fromScale(x, 0.02), UDim2.fromScale(width, 0.96), COLORS.slot)
		slot.BackgroundTransparency = 0.35
		corner(slot, 8)
		stroke(slot, COLORS.panelLight, 1)
		local tag = label(slot, "SlotName", ref, UDim2.fromScale(0, 0.4), UDim2.fromScale(1, 0.2), 16)
		tag.TextColor3 = COLORS.muted
		slots[ref] = slot
	end
	return slots
end

local function infoBar(parent: Instance, name: string, y: number, height: number): TextLabel
	local bar = frame(parent, name, UDim2.fromScale(0.02, y), UDim2.fromScale(0.96, height), COLORS.panel)
	bar.BackgroundTransparency = 0.25
	corner(bar, 8)
	local text = label(bar, "Text", "", UDim2.fromScale(0.01, 0.1), UDim2.fromScale(0.98, 0.8), 18)
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.RichText = true
	return text
end

local function buildStartScreen(root: Frame)
	local screen = frame(root, "StartScreen", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), COLORS.background)
	screen.ZIndex = 20
	local title = label(screen, "Title", "BuddyCardBrawl", UDim2.fromScale(0.1, 0.12), UDim2.fromScale(0.8, 0.12), 60)
	title.Font = Enum.Font.GothamBlack
	title.TextColor3 = COLORS.gold
	label(screen, "Subtitle", "Practice duel against the Rival Bot. Pick your starter deck:", UDim2.fromScale(0.1, 0.26), UDim2.fromScale(0.8, 0.06), 24)

	local decks = {
		{ id = "EmberWildsStarter", blurb = "Aggro: cheap attackers, Twin Strike and Pierce. Hit fast and hard." },
		{ id = "IronCitadelStarter", blurb = "Control: sturdy monsters, Essence Ward and strong Gear." },
	}
	for i, entry in decks do
		local deck = StarterDecks[entry.id]
		local x = if i == 1 then 0.12 else 0.53
		local b = button(screen, entry.id, "", UDim2.fromScale(x, 0.38), UDim2.fromScale(0.35, 0.3), function()
			screen.Visible = false
			requestDuel(entry.id)
		end)
		b.BackgroundColor3 = if i == 1 then REALM_COLORS.EmberWilds else REALM_COLORS.IronCitadel
		label(b, "DeckName", deck.name, UDim2.fromScale(0.05, 0.1), UDim2.fromScale(0.9, 0.3), 32).Font = Enum.Font.GothamBold
		local partner = cardDef(deck.partner)
		label(b, "Partner", `Partner: {if partner then partner.name else "?"}`, UDim2.fromScale(0.05, 0.42), UDim2.fromScale(0.9, 0.14), 20)
		label(b, "Blurb", entry.blurb, UDim2.fromScale(0.05, 0.6), UDim2.fromScale(0.9, 0.3), 18)
	end
	local help = label(
		screen,
		"Help",
		"How to play: click a card to see what you can do with it. Gold outline = usable now. Use Next phase to move through your turn.",
		UDim2.fromScale(0.1, 0.74),
		UDim2.fromScale(0.8, 0.08),
		18
	)
	help.TextColor3 = COLORS.muted
	ui.startScreen = screen
end

local function buildOverlays(root: Frame)
	-- Opening hand choice
	local mull = frame(root, "MulliganBox", UDim2.fromScale(0.25, 0.36), UDim2.fromScale(0.3, 0.16), COLORS.panelLight)
	mull.ZIndex = 10
	corner(mull, 10)
	stroke(mull, COLORS.gold, 2)
	label(mull, "Question", "Keep this opening hand?", UDim2.fromScale(0.05, 0.05), UDim2.fromScale(0.9, 0.35), 22)
	button(mull, "Keep", "Keep hand", UDim2.fromScale(0.05, 0.5), UDim2.fromScale(0.42, 0.4), function()
		sendAction({ type = "Mulligan", redraw = false })
	end)
	local redraw = button(mull, "Redraw", "Redraw (once)", UDim2.fromScale(0.53, 0.5), UDim2.fromScale(0.42, 0.4), function()
		sendAction({ type = "Mulligan", redraw = true })
	end)
	redraw.BackgroundColor3 = COLORS.buttonOff
	mull.Visible = false
	ui.mulligan = mull

	-- Game over
	local over = frame(root, "GameOver", UDim2.fromScale(0.15, 0.25), UDim2.fromScale(0.5, 0.4), COLORS.panelLight)
	over.ZIndex = 15
	corner(over, 12)
	stroke(over, COLORS.gold, 3)
	local headline = label(over, "Headline", "", UDim2.fromScale(0.05, 0.06), UDim2.fromScale(0.9, 0.3), 48)
	headline.Font = Enum.Font.GothamBlack
	local reason = label(over, "Reason", "", UDim2.fromScale(0.05, 0.38), UDim2.fromScale(0.9, 0.16), 20)
	reason.TextColor3 = COLORS.muted
	button(over, "Again", "Play again", UDim2.fromScale(0.2, 0.62), UDim2.fromScale(0.6, 0.24), function()
		over.Visible = false
		ui.startScreen.Visible = true
	end)
	over.Visible = false
	ui.gameOver = over
	ui.gameOverHeadline = headline
	ui.gameOverReason = reason

	-- Action menu
	local menu = frame(root, "ActionMenu", UDim2.fromScale(0.26, 0.28), UDim2.fromScale(0.26, 0.44), COLORS.panelLight)
	menu.ZIndex = 12
	corner(menu, 10)
	stroke(menu, COLORS.gold, 2)
	ui.menuTitle = label(menu, "Title", "", UDim2.fromScale(0.05, 0.02), UDim2.fromScale(0.9, 0.1), 18)
	local list = Instance.new("ScrollingFrame")
	list.Name = "Options"
	list.Position = UDim2.fromScale(0.04, 0.14)
	list.Size = UDim2.fromScale(0.92, 0.84)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = menu
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	menu.Visible = false
	ui.menu = menu
	ui.menuList = list
end

local function build()
	local player = Players.LocalPlayer
	myName = player.DisplayName

	gui = Instance.new("ScreenGui")
	gui.Name = "DuelBoardGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Hide Roblox's player list and backpack so they do not cover the board.
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)

	-- See-through, so the 3D arena shows behind the board.
	local root = frame(gui, "Root", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), COLORS.background)
	root.BackgroundTransparency = 1
	-- Keep the board below Roblox's top bar buttons (menu, chat).
	local topInset = GuiService:GetGuiInset()
	local rootPad = Instance.new("UIPadding")
	rootPad.PaddingTop = UDim.new(0, math.max(topInset.Y, 36) + 4)
	rootPad.Parent = root

	-- Left: the board (78% of the width)
	local board = frame(root, "Board", UDim2.fromScale(0, 0), UDim2.fromScale(0.78, 1), COLORS.background)
	board.BackgroundTransparency = 1
	ui.board = board
	ui.oppInfo = infoBar(board, "OpponentInfo", 0.01, 0.05)

	-- The flat field rows. Hidden by default because the 3D arena shows the
	-- field; "Show cards" brings them back on top of the arena.
	local cardView = frame(board, "CardView", UDim2.fromScale(0, 0.07), UDim2.fromScale(1, 0.56), COLORS.background)
	cardView.BackgroundTransparency = 1
	cardView.Visible = false
	ui.cardView = cardView
	ui.oppSlots = buildFieldRow(cardView, "OpponentField", 0, 0.47)
	ui.mySlots = buildFieldRow(cardView, "MyField", 0.52, 0.47)

	-- Two small switches at the top right of the board.
	ui.cardsButton = button(board, "ShowCards", "Show cards", UDim2.fromScale(0.83, 0.07), UDim2.fromScale(0.15, 0.045), function()
		cardView.Visible = not cardView.Visible
		ui.cardsButton.Text = if cardView.Visible then "Hide cards" else "Show cards"
	end)
	ui.cardsButton.BackgroundColor3 = COLORS.panelLight
	ui.hideButton = button(board, "HideBoard", "Hide board (H)", UDim2.fromScale(0.83, 0.122), UDim2.fromScale(0.15, 0.045), function()
		DuelBoard.setBoardHidden(true)
	end)
	ui.hideButton.BackgroundColor3 = COLORS.panelLight
	ui.cinematicButton = button(board, "Cinematic", "Cinematic camera: On", UDim2.fromScale(0.83, 0.174), UDim2.fromScale(0.15, 0.045), function()
		local on = not ArenaView.cinematicsEnabled()
		ArenaView.setCinematics(on)
		ui.cinematicButton.Text = if on then "Cinematic camera: On" else "Cinematic camera: Off"
	end)
	ui.cinematicButton.BackgroundColor3 = COLORS.panelLight

	-- Middle strip: phases, status, buttons
	local middle = frame(board, "Middle", UDim2.fromScale(0.02, 0.635), UDim2.fromScale(0.96, 0.1), COLORS.panel)
	middle.BackgroundTransparency = 0.15
	corner(middle, 8)
	local track = frame(middle, "PhaseTrack", UDim2.fromScale(0.01, 0.06), UDim2.fromScale(0.6, 0.36), COLORS.panel)
	local trackLayout = Instance.new("UIListLayout")
	trackLayout.FillDirection = Enum.FillDirection.Horizontal
	trackLayout.Padding = UDim.new(0.01, 0)
	trackLayout.SortOrder = Enum.SortOrder.LayoutOrder
	trackLayout.Parent = track
	ui.phaseLabels = {}
	for i, phase in PHASES do
		local p = frame(track, phase, UDim2.new(), UDim2.fromScale(0.133, 1), COLORS.slot)
		p.LayoutOrder = i
		corner(p, 4)
		label(p, "Text", PHASE_NAMES[phase], UDim2.fromScale(0.05, 0.1), UDim2.fromScale(0.9, 0.8), 14)
		ui.phaseLabels[phase] = p
	end
	ui.status = label(middle, "Status", "", UDim2.fromScale(0.01, 0.46), UDim2.fromScale(0.6, 0.5), 17)
	ui.status.TextXAlignment = Enum.TextXAlignment.Left
	ui.status.RichText = true
	ui.nextButton = button(middle, "NextPhase", "Next phase", UDim2.fromScale(0.63, 0.12), UDim2.fromScale(0.17, 0.76), function()
		local action = legalOfType("NextPhase")
		if action then
			sendAction(action)
		end
	end)
	ui.passButton = button(middle, "Pass", "Pass", UDim2.fromScale(0.815, 0.12), UDim2.fromScale(0.09, 0.76), function()
		if legalOfType("Pass") then
			sendAction({ type = "Pass" })
		end
	end)
	-- Give up needs two clicks, so a stray click does not end the duel.
	local confirmUntil = 0
	ui.concedeButton = button(middle, "Concede", "Give up", UDim2.fromScale(0.915, 0.12), UDim2.fromScale(0.075, 0.76), function()
		if os.clock() < confirmUntil then
			confirmUntil = 0
			ui.concedeButton.Text = "Give up"
			sendAction({ type = "Concede" })
		else
			confirmUntil = os.clock() + 3
			ui.concedeButton.Text = "Sure?"
			task.delay(3, function()
				if os.clock() >= confirmUntil then
					ui.concedeButton.Text = "Give up"
				end
			end)
		end
	end)
	ui.concedeButton.BackgroundColor3 = COLORS.bad

	ui.myInfo = infoBar(board, "MyInfo", 0.74, 0.045)

	local hand = Instance.new("ScrollingFrame")
	hand.Name = "Hand"
	hand.Position = UDim2.fromScale(0.02, 0.79)
	hand.Size = UDim2.fromScale(0.96, 0.2)
	hand.BackgroundColor3 = COLORS.panel
	hand.BackgroundTransparency = 0.3
	hand.BorderSizePixel = 0
	hand.ScrollingDirection = Enum.ScrollingDirection.X
	hand.ScrollBarThickness = 6
	hand.AutomaticCanvasSize = Enum.AutomaticSize.X
	hand.CanvasSize = UDim2.new()
	hand.Parent = board
	corner(hand, 8)
	local handLayout = Instance.new("UIListLayout")
	handLayout.FillDirection = Enum.FillDirection.Horizontal
	handLayout.Padding = UDim.new(0, 8)
	handLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	handLayout.SortOrder = Enum.SortOrder.LayoutOrder
	handLayout.Parent = hand
	local handPad = Instance.new("UIPadding")
	handPad.PaddingLeft = UDim.new(0, 8)
	handPad.PaddingRight = UDim.new(0, 8)
	handPad.Parent = hand
	ui.hand = hand

	-- Right: card details and the duel log
	local side = frame(root, "Side", UDim2.fromScale(0.785, 0.01), UDim2.fromScale(0.205, 0.98), COLORS.panel)
	side.BackgroundTransparency = 0.2
	ui.side = side
	corner(side, 8)
	ui.detailName = label(side, "DetailName", "", UDim2.fromScale(0.05, 0.01), UDim2.fromScale(0.9, 0.05), 22)
	ui.detailName.Font = Enum.Font.GothamBold
	ui.detailName.TextColor3 = COLORS.gold
	ui.detailBody = label(side, "DetailBody", "", UDim2.fromScale(0.05, 0.065), UDim2.fromScale(0.9, 0.27), 15)
	ui.detailBody.TextXAlignment = Enum.TextXAlignment.Left
	ui.detailBody.TextYAlignment = Enum.TextYAlignment.Top
	local logTitle = label(side, "LogTitle", "Duel log", UDim2.fromScale(0.05, 0.345), UDim2.fromScale(0.9, 0.03), 16)
	logTitle.TextColor3 = COLORS.muted
	ui.log = label(side, "Log", "", UDim2.fromScale(0.05, 0.38), UDim2.fromScale(0.9, 0.61), 14)
	ui.log.TextXAlignment = Enum.TextXAlignment.Left
	ui.log.TextYAlignment = Enum.TextYAlignment.Bottom
	ui.log.TextScaled = false
	ui.log.TextSize = 14
	ui.log.ClipsDescendants = true

	-- Shown only while the board is hidden.
	ui.showButton = button(root, "ShowBoard", "Show board (H)", UDim2.fromScale(0.83, 0.02), UDim2.fromScale(0.15, 0.05), function()
		DuelBoard.setBoardHidden(false)
	end)
	ui.showButton.Visible = false

	buildOverlays(root)
	buildStartScreen(root)
	showDetail(nil)
end

-- The board is hidden when you hide it (H) or while a cinematic camera shot plays.
local hiddenByYou = false
local hiddenByCamera = false

local function applyBoardVisibility()
	local hidden = hiddenByYou or hiddenByCamera
	ui.board.Visible = not hidden
	ui.side.Visible = not hidden
	ui.showButton.Visible = hiddenByYou and not hiddenByCamera
	if hidden then
		closeMenu()
	end
end

-- Hides everything but the arena (and any open pop-up), or brings the board back.
function DuelBoard.setBoardHidden(hidden: boolean)
	hiddenByYou = hidden
	applyBoardVisibility()
end

local function setHiddenByCamera(hidden: boolean)
	hiddenByCamera = hidden
	applyBoardVisibility()
end

-- Drawing an update --------------------------------------------------------------------------------

local function actionsFor(predicate: (any) -> boolean): { any }
	local list = {}
	for _, action in latest.legal do
		if predicate(action) then
			table.insert(list, action)
		end
	end
	-- Single attacks before Combo Strikes, so the list reads well.
	table.sort(list, function(a, b)
		local na = if a.attackers then #a.attackers else 0
		local nb = if b.attackers then #b.attackers else 0
		return na < nb
	end)
	return list
end

-- What you can do with your own card at a field spot ("Left", "Center", "Right", "Gear").
local function fieldOptions(ref: string): { any }
	return actionsFor(function(action)
		if action.slot == ref and (action.type == "Dismiss" or action.type == "Shift") then
			return true
		end
		return action.type == "DeclareAttack" and table.find(action.attackers, ref) ~= nil
	end)
end

-- Gold outline only for attacks; Dismiss/Shift are always there in Main.
local function canAttackWith(ref: string): boolean
	for _, action in fieldOptions(ref) do
		if action.type == "DeclareAttack" then
			return true
		end
	end
	return false
end

local function drawField(slots: { [string]: Frame }, playerView: any, mine: boolean)
	for ref, slot in slots do
		for _, child in slot:GetChildren() do
			if child.Name == "Card" then
				child:Destroy()
			end
		end
		local info = cardAt(playerView, ref)
		if info then
			local onClick = nil
			local usable = false
			if mine then
				local options = fieldOptions(ref)
				usable = canAttackWith(ref)
				if #options > 0 then
					onClick = function()
						local def = cardDef(info.cardId)
						openMenu(if def then def.name else ref, options)
					end
				end
			end
			local card = makeCard(slot, info, usable, onClick)
			card.Size = UDim2.fromScale(1, 1)
		end
	end
end

local function infoText(playerView: any, name: string, isMe: boolean): string
	local partner = cardDef(playerView.partnerCardId)
	local parts = {
		`<b>{name}</b>`,
		`<font color="#5AC878"><b>Life {playerView.life}</b></font>`,
		`<font color="#FFCD3C">Charge {playerView.chargeCount}</font>`,
		`Hand {playerView.handCount}`,
		`Deck {playerView.deckCount}`,
		`Drop {#playerView.drop}`,
		`Partner: {if partner then partner.name else "?"}`,
	}
	if isMe and not playerView.bondGiftUsed then
		table.insert(parts, "(Bond Gift ready)")
	end
	return table.concat(parts, "     ")
end

local function render()
	if not latest then
		return
	end
	local view = latest.view
	local you = view.you
	local oppIndex = if you == 1 then 2 else 1
	local me = view.players[you]
	local them = view.players[oppIndex]
	closeMenu()

	ui.oppInfo.Text = infoText(them, opponentName(), false)
	ui.myInfo.Text = infoText(me, myName .. " (you)", true)

	drawField(ui.oppSlots, them, false)
	drawField(ui.mySlots, me, true)

	-- Hand
	clear(ui.hand)
	for i, card in me.hand or {} do
		local options = actionsFor(function(action)
			return action.uid == card.uid
		end)
		local onClick = nil
		if #options > 0 then
			onClick = function()
				local def = cardDef(card.cardId)
				openMenu(if def then def.name else "Card", options)
			end
		end
		local c = makeCard(ui.hand, card, #options > 0, onClick)
		local height = math.max(60, ui.hand.AbsoluteSize.Y * 0.86)
		c.Size = UDim2.fromOffset(math.floor(height * 0.72), math.floor(height))
		c.LayoutOrder = i
	end

	-- Phase track
	for phase, p in ui.phaseLabels do
		local current = view.phase == phase
		p.BackgroundColor3 = if current then COLORS.gold else COLORS.slot
		local text = p:FindFirstChild("Text") :: TextLabel
		text.TextColor3 = if current then Color3.new(0, 0, 0) else COLORS.muted
	end

	-- Buttons
	setEnabled(ui.nextButton, legalOfType("NextPhase") ~= nil)
	setEnabled(ui.passButton, legalOfType("Pass") ~= nil)
	setEnabled(ui.concedeButton, view.result == nil)
	ui.concedeButton.BackgroundColor3 = if view.result == nil then COLORS.bad else COLORS.buttonOff
	ui.mulligan.Visible = view.phase == "Setup" and legalOfType("Mulligan") ~= nil

	-- Log
	local lines = {}
	for _, line in latest.log do
		table.insert(lines, "- " .. friendlyLog(line))
	end
	ui.log.Text = table.concat(lines, "\n")

	-- Reaction window timer
	windowEndsAt = if latest.windowSecondsLeft then os.clock() + latest.windowSecondsLeft else nil
	if latest.message then
		messageClearAt = os.clock() + 4
	end

	-- The 3D arena: outline the models that can attack right now.
	local usableRefs = {}
	for _, ref in { "Left", "Center", "Right", "Gear" } do
		if cardAt(me, ref) and canAttackWith(ref) then
			table.insert(usableRefs, ref)
		end
	end
	ArenaView.show(latest, usableRefs)

	-- Game over
	if view.result then
		local won = view.result.winner == you
		local draw = view.result.winner == nil
		ui.gameOverHeadline.Text = if draw then "Draw" elseif won then "You win!" else "You lost"
		ui.gameOverHeadline.TextColor3 = if won then COLORS.gold elseif draw then COLORS.text else COLORS.bad
		ui.gameOverReason.Text = friendlyLog(view.result.reason)
		ui.gameOver.Visible = true
	else
		ui.gameOver.Visible = false
	end
end

-- The status line is refreshed often so the Reaction countdown ticks down.
local function statusText(): string
	if not latest then
		return ""
	end
	local view = latest.view
	local now = os.clock()
	local lines = {}

	if latest.message and now < messageClearAt then
		table.insert(lines, `<font color="#FFCD3C">{latest.message}</font>`)
	end

	local turnOwner = if view.activePlayer == view.you then "Your turn" else `{opponentName()}'s turn`
	local header = `Turn {view.turn} | {turnOwner} | {PHASE_NAMES[view.phase] or view.phase}`

	if view.result then
		table.insert(lines, header)
	elseif view.window and latest.waitingOn == view.you then
		local left = if windowEndsAt then math.max(0, math.ceil(windowEndsAt - now)) else 0
		local why = WINDOW_NAMES[view.window.kind] or view.window.kind
		local attackText = ""
		if view.attack then
			local attacker = view.players[view.attack.attacker]
			local names = {}
			for _, ref in view.attack.attackerRefs do
				table.insert(names, nameAt(attacker, ref))
			end
			local defender = view.players[if view.attack.attacker == 1 then 2 else 1]
			local target = if view.attack.target == "Player" then "you" else `your {nameAt(defender, view.attack.target)}`
			attackText = ` ({table.concat(names, " + ")} attacks {target})`
		end
		table.insert(lines, `<b>Reaction window ({left}s):</b> {why}{attackText}. Cast a gold Reaction or press Pass.`)
	elseif latest.waitingOn == view.you then
		if view.phase == "Setup" then
			table.insert(lines, "Look at your hand, then keep it or redraw it.")
		else
			table.insert(lines, `<b>{header}.</b> {PHASE_HINTS[view.phase] or ""}`)
		end
	else
		table.insert(lines, `{header}. <i>{opponentName()} is thinking...</i>`)
	end
	return table.concat(lines, "\n")
end

-- A monster or Gear was clicked in the 3D arena: same as clicking its card.
local function pickFromArena(side: number, ref: string, _cardId: string?)
	if not latest or hiddenByCamera then
		return
	end
	local view = latest.view
	local playerView = view.players[side]
	local info = playerView and cardAt(playerView, ref)
	if not info then
		return
	end
	showDetail(info.cardId, info)
	if side == view.you then
		local options = fieldOptions(ref)
		if #options > 0 then
			local def = cardDef(info.cardId)
			openMenu(if def then def.name else ref, options)
		end
	end
end

function DuelBoard.start(remoteFolder: Folder)
	remotes = remoteFolder
	build()
	ArenaView.start(pickFromArena, setHiddenByCamera)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.H and latest and not ui.startScreen.Visible then
			DuelBoard.setBoardHidden(not hiddenByYou)
		end
	end)
	local update = remotes:WaitForChild("MatchUpdate") :: RemoteEvent
	update.OnClientEvent:Connect(function(payload)
		latest = payload
		ui.startScreen.Visible = false
		render()
		ui.status.Text = statusText()
	end)
	task.spawn(function()
		while gui.Parent do
			ui.status.Text = statusText()
			task.wait(0.25)
		end
	end)
end

return DuelBoard
