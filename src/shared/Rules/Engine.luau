--!strict
--[[
	Engine (ModuleScript)
	Studio location: ReplicatedStorage > Shared > Rules > Engine

	The BuddyCardBrawl rules engine. Pure Luau: no Roblox services, no UI, no
	timers. The server keeps one match state table per duel and calls

	    local ok, err = Engine.apply(state, playerIndex, action)

	for every request. A refused action returns (false, reason) and leaves the
	state exactly as it was. Timers and Reaction-window countdowns live in the
	server match service (a later step); when a countdown runs out the server
	simply applies { type = "Pass" } for the responder.

	Actions (field `type`):
	  Mulligan     { redraw = true/false }               setup only
	  ChargeUp     { uid }                               Charge Up phase
	  NextPhase    {}                                    move to the next phase
	  CallMonster  { uid, slot, targets? }               Main phase
	  Dismiss      { slot }                              Main phase: send your monster to the drop zone
	  EquipGear    { uid, targets? }                     Main phase
	  CastSpell    { uid, targets? }                     Main phase, or a Reaction in a Reaction window
	  Shift        { slot, toSlot }                      Main phase, monsters with Shift
	  DeclareAttack{ attackers = {"Left","Gear",...}, target = "Center" | "Player" | ... }
	  Pass         {}                                    close the Reaction window you are responding in
	  CastFinisher { uid }                               Finale phase
	  Concede      {}
]]

local Config = require("../Config")
local Types = require("../Types")
local CardDatabase = require("../Data/CardDatabase")
local Banners = require("../Data/Banners")
local Rng = require("./Rng")
local Board = require("./Board")
local Effects = require("./Effects")
local DeckRules = require("./DeckRules")

type MatchState = Types.MatchState
type PlayerState = Types.PlayerState
type CardInstance = Types.CardInstance
type Action = Types.Action
type Ctx = Board.Ctx

local Engine = {}

export type NewMatchOptions = {
	decks: { Types.DeckList }, -- exactly two decks, Clasher 1 then Clasher 2
	seed: number, -- the server picks this (for example from Random.new():NextInteger)
	firstPlayer: number?, -- 1 or 2; random when nil
	userIds: { number }?,
	skipDeckCheck: boolean?, -- tests only
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function newCtx(state: MatchState): Ctx
	return { state = state, queue = {}, resolved = 0 }
end

-- Resolves queued effects first-in first-out. Effects may queue more effects.
local function drain(ctx: Ctx)
	local state = ctx.state
	while #ctx.queue > 0 and not state.result do
		local entry = table.remove(ctx.queue, 1) :: Board.QueuedEffect
		ctx.resolved += 1
		if ctx.resolved > Config.MaxEffectsPerAction then
			ctx.queue = {}
			Board.log(state, "Effect limit reached; remaining effects were skipped")
			return
		end
		Effects.resolve(ctx, entry)
	end
end

-- Queues a trigger for every card a Clasher has on the field, Left to Right, then Gear.
local function queueFieldTrigger(ctx: Ctx, index: number, trigger: Types.Trigger)
	local player = ctx.state.players[index]
	for _, slot in Board.SLOTS do
		local card = player.field[slot]
		if card then
			Board.queueTrigger(ctx, card, trigger, index)
		end
	end
	if player.gear then
		Board.queueTrigger(ctx, player.gear, trigger, index)
	end
end

local function deepCopy<T>(value: T): T
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value :: any do
		copy[k] = deepCopy(v)
	end
	return copy :: any
end

-- Checks the chosen targets a Clasher sent for a card. Returns an error or nil.
-- Missing targets are allowed (that effect simply does nothing).
local function checkTargets(state: MatchState, index: number, def: Types.CardDef, targets: { string }?): string?
	if targets == nil then
		return nil
	end
	if type(targets) ~= "table" then
		return "Targets must be a list."
	end
	local chosen: { string } = {}
	for _, effect in (def.effects or {}) :: { Types.EffectSpec } do
		if effect.target and Effects.CHOSEN_TARGETS[effect.target] then
			table.insert(chosen, effect.target)
		end
	end
	if #targets > #chosen then
		return "Too many targets."
	end
	for i, slot in targets do
		if not Board.isSlot(slot) then
			return "Pick a Left, Center or Right monster."
		end
		local side = if chosen[i] == "ChosenOpponentMonster"
			then state.players[Board.other(index)]
			else state.players[index]
		if not side.field[slot] then
			return "There is no monster there."
		end
	end
	return nil
end

-- Does this Clasher hold a Reaction they could cast right now?
local function hasCastableReaction(state: MatchState, index: number): boolean
	local player = state.players[index]
	for _, card in player.hand do
		local def = Board.def(card)
		if def.type == "Spell" and def.reaction and Board.canPay(player, def.cost) then
			return true
		end
	end
	return false
end

---------------------------------------------------------------------------
-- Turn flow
---------------------------------------------------------------------------

local continueFlow: (ctx: Ctx) -> ()

-- Queues the next step and, if that moment has Reaction windows turned on,
-- opens a window for `responder`. Otherwise the step runs straight away.
local function openWindow(ctx: Ctx, kind: "AttackDeclared" | "BeforeDamage" | "EndOfTurn", responder: number)
	local state = ctx.state
	state.pendingStep = kind
	local enabled = (Config.ReactionWindows :: any)[kind] == true
	if enabled and (not Config.AutoPassWhenNoReaction or hasCastableReaction(state, responder)) then
		state.window = { kind = kind, responder = responder }
	end
	continueFlow(ctx)
end

local function startTurn(ctx: Ctx, index: number)
	local state = ctx.state
	if state.result then
		return
	end
	state.turn += 1
	state.activePlayer = index
	local player = state.players[index]
	player.chargeUpsThisTurn = 0
	player.attacksThisTurn = 0
	Board.log(state, `Clasher {index}'s turn begins`)

	-- Stand phase
	state.phase = "Stand"
	for _, slot in Board.SLOTS do
		local card = player.field[slot]
		if card then
			card.rested = false
			card.attacksThisTurn = 0
			card.shiftsThisTurn = 0
		end
	end
	if player.gear then
		player.gear.rested = false
		player.gear.attacksThisTurn = 0
	end
	queueFieldTrigger(ctx, index, "StartOfTurn")
	drain(ctx)
	if state.result then
		return
	end

	-- Draw phase
	state.phase = "Draw"
	local skip = state.turn == 1 and Config.FirstPlayerSkipsFirstDraw
	if not skip then
		if not Board.draw(state, index, Config.DrawPerTurn) then
			return
		end
	end

	state.phase = if Config.ChargeUpsPerTurn > 0 then "ChargeUp" else "Main"
end

local function runEndPhase(ctx: Ctx)
	local state = ctx.state
	state.phase = "End"
	queueFieldTrigger(ctx, state.activePlayer, "EndOfTurn")
	drain(ctx)
	if state.result then
		return
	end
	-- Buffs last until the end of the turn.
	for _, player in state.players do
		for _, slot in Board.SLOTS do
			local card = player.field[slot]
			if card then
				card.buffs.Power, card.buffs.Defense, card.buffs.Critical = 0, 0, 0
			end
		end
		if player.gear then
			player.gear.buffs.Power, player.gear.buffs.Defense, player.gear.buffs.Critical = 0, 0, 0
		end
	end
	openWindow(ctx, "EndOfTurn", Board.other(state.activePlayer))
end

-- Collects the attack's cards that are still on the field where they attacked from.
local function liveAttackers(state: MatchState): { CardInstance }
	local attack = state.attack :: Types.Attack
	local cards = {}
	local player = state.players[attack.attacker]
	for i, ref in attack.attackerRefs do
		local card = Board.atRef(player, ref)
		if card and card.uid == attack.attackerUids[i] then
			table.insert(cards, card)
		end
	end
	return cards
end

local function resolveDamage(ctx: Ctx)
	local state = ctx.state
	local attack = state.attack :: Types.Attack
	if attack.negated then
		return
	end
	local attackers = liveAttackers(state)
	if #attackers == 0 then
		Board.log(state, "No attackers are left, so the attack does nothing")
		return
	end
	local defender = Board.other(attack.attacker)
	local power, critical = 0, 0
	for _, card in attackers do
		power += Board.stat(card, "Power")
		critical += Board.stat(card, "Critical")
	end

	if attack.target == "Player" then
		Board.damage(state, defender, critical, "attack")
		return
	end

	local target = Board.atRef(state.players[defender], attack.target)
	if not target or target.uid ~= attack.targetUid then
		Board.log(state, "The attack target is gone, so the attack does nothing")
		return
	end
	local defense = Board.stat(target, "Defense")
	if power >= defense then
		local destroyed = Board.destroyMonster(ctx, target, `attacked with Power {power}`)
		if destroyed then
			local pierce = 0
			for _, card in attackers do
				if Board.keyword(card, "Pierce") then
					pierce += Board.stat(card, "Critical")
				end
			end
			if pierce > 0 then
				Board.damage(state, defender, pierce, "Pierce")
			end
		end
	else
		Board.log(state, `The attack (Power {power}) does not beat Defense {defense}`)
	end
	drain(ctx)
end

local function finishAttack(ctx: Ctx)
	local state = ctx.state
	if state.attack and not state.result then
		-- Twin Strike / Trinity Strike: stand again if attacks are left this turn.
		for _, card in liveAttackers(state) do
			if card.attacksThisTurn < Board.maxAttacks(card) then
				card.rested = false
			end
		end
	end
	state.attack = nil
end

continueFlow = function(ctx: Ctx)
	local state = ctx.state
	while not state.result and not state.window and state.pendingStep do
		local step = state.pendingStep
		state.pendingStep = nil
		if step == "AttackDeclared" then
			local attack = state.attack
			if not attack or attack.negated then
				finishAttack(ctx)
			else
				openWindow(ctx, "BeforeDamage", Board.other(attack.attacker))
				return
			end
		elseif step == "BeforeDamage" then
			resolveDamage(ctx)
			finishAttack(ctx)
		elseif step == "EndOfTurn" then
			startTurn(ctx, Board.other(state.activePlayer))
		end
	end
end

---------------------------------------------------------------------------
-- Creating a match
---------------------------------------------------------------------------

function Engine.newMatch(options: NewMatchOptions): MatchState
	assert(#options.decks == 2, "newMatch needs exactly two decks")
	if not options.skipDeckCheck then
		for i, deck in options.decks do
			local ok, problems = DeckRules.validate(deck)
			assert(ok, `Deck {i} is not legal: {table.concat(problems, " ")}`)
		end
	end

	local state: MatchState = {
		players = {},
		activePlayer = 1,
		firstPlayer = 1,
		turn = 0,
		phase = "Setup",
		attack = nil,
		window = nil,
		pendingStep = nil,
		result = nil,
		rngState = Rng.seed(options.seed),
		nextUid = 0,
		actionCount = 0,
		log = {},
	}

	for index, deck in options.decks do
		local banner = Banners[deck.banner]
		local player: PlayerState = {
			index = index,
			userId = options.userIds and options.userIds[index],
			life = if banner and banner.startingLife then banner.startingLife else Config.StartingLife,
			deck = {},
			hand = {},
			charge = {},
			drop = {},
			field = {},
			gear = nil,
			bannerId = deck.banner,
			partnerCardId = deck.partner,
			bondGiftUsed = false,
			mulligansLeft = Config.MulligansAllowed,
			setupDone = Config.MulligansAllowed <= 0,
			chargeUpsThisTurn = 0,
			attacksThisTurn = 0,
		}
		for _, cardId in DeckRules.expand(deck) do
			table.insert(player.deck, Board.newInstance(state, index, cardId))
		end
		state.rngState = Rng.shuffle(state.rngState, player.deck)
		state.players[index] = player
	end

	for index, deck in options.decks do
		local banner = Banners[deck.banner]
		local startingCharge = if banner and banner.startingCharge then banner.startingCharge else Config.StartingCharge
		Board.deckToCharge(state, index, startingCharge)
		Board.draw(state, index, Config.OpeningHandSize)
	end

	local chosenFirst = options.firstPlayer
	if chosenFirst == 1 or chosenFirst == 2 then
		state.firstPlayer = chosenFirst :: number
	else
		local pick
		state.rngState, pick = Rng.int(state.rngState, 1, 2)
		state.firstPlayer = pick
	end
	state.activePlayer = state.firstPlayer
	Board.log(state, `Clasher {state.firstPlayer} goes first`)

	if state.players[1].setupDone and state.players[2].setupDone then
		startTurn(newCtx(state), state.firstPlayer)
	end
	return state
end

---------------------------------------------------------------------------
-- Action handlers. Each one checks everything first and only then changes
-- the state, so a refused action never leaves the match half-changed.
---------------------------------------------------------------------------

type Handler = (ctx: Ctx, index: number, action: Action) -> string?

local handlers: { [string]: Handler } = {}

handlers.Mulligan = function(ctx: Ctx, index: number, action: Action): string?
	local state = ctx.state
	local player = state.players[index]
	if state.phase ~= "Setup" then
		return "You can only mulligan before the duel starts."
	end
	if player.setupDone then
		return "You already kept your hand."
	end
	if action.redraw then
		if player.mulligansLeft <= 0 then
			return "No mulligans left."
		end
		local count = #player.hand
		for _, card in player.hand do
			table.insert(player.deck, card)
		end
		player.hand = {}
		state.rngState = Rng.shuffle(state.rngState, player.deck)
		Board.draw(state, index, count)
		player.mulligansLeft -= 1
		Board.log(state, `Clasher {index} redraws their hand`)
	end
	if not action.redraw or player.mulligansLeft <= 0 then
		player.setupDone = true
	end
	if state.players[1].setupDone and state.players[2].setupDone then
		startTurn(ctx, state.firstPlayer)
	end
	return nil
end

handlers.ChargeUp = function(ctx: Ctx, index: number, action: Action): string?
	local state = ctx.state
	local player = state.players[index]
	if state.phase ~= "ChargeUp" then
		return "You can only Charge Up in the Charge Up phase."
	end
	if player.chargeUpsThisTurn >= Config.ChargeUpsPerTurn then
		return "You already Charged Up this turn."
	end
	local at = Board.indexOf(player.hand, action.uid or "")
	if not at then
		return "That card is not in your hand."
	end
	local card = table.remove(player.hand, at) :: CardInstance
	table.insert(player.charge, card)
	player.chargeUpsThisTurn += 1
	Board.log(state, `Clasher {index} Charges Up`)
	if Board.draw(state, index, Config.ChargeUpDraws) and player.chargeUpsThisTurn >= Config.ChargeUpsPerTurn then
		state.phase = "Main"
	end
	return nil
end

handlers.NextPhase = function(ctx: Ctx, _index: number, _action: Action): string?
	local state = ctx.state
	if state.phase == "ChargeUp" then
		state.phase = "Main"
	elseif state.phase == "Main" then
		state.phase = "Attack"
	elseif state.phase == "Attack" then
		if state.attack then
			return "Finish the current attack first."
		end
		state.phase = "Finale"
	elseif state.phase == "Finale" then
		runEndPhase(ctx)
	else
		return "You cannot move on from this phase."
	end
	return nil
end

handlers.CallMonster = function(ctx: Ctx, index: number, action: Action): string?
	local state = ctx.state
	local player = state.players[index]
	if state.phase ~= "Main" then
		return "You can only call monsters in your Main phase."
	end
	local at = Board.indexOf(player.hand, action.uid or "")
	if not at then
		return "That card is not in your hand."
	end
	local card = player.hand[at]
	local def = Board.def(card)
	if def.type ~= "Monster" then
		return "That card is not a monster."
	end
	local slot = action.slot
	if not Board.isSlot(slot) then
		return "Pick the Left, Center or Right slot."
	end
	if player.field[slot :: string] then
		return "That slot is taken. Dismiss the monster there first."
	end
	if Board.fieldWeight(player) + (def.weight or 0) > Config.MaxFieldWeight then
		return `Your field can hold a total Weight of {Config.MaxFieldWeight}.`
	end
	if not Board.canPay(player, def.cost) then
		return "You cannot pay this card's cost."
	end
	local targetError = checkTargets(state, index, def, action.targets)
	if targetError then
		return targetError
	end

	-- All checks passed: commit.
	Board.pay(state, index, def.cost)
	table.remove(player.hand, at)
	card.rested = false
	card.attacksThisTurn = 0
	card.shiftsThisTurn = 0
	player.field[slot :: string] = card
	Board.log(state, `Clasher {index} calls {def.name} to {slot}`)
	if def.essenceOnCall and def.essenceOnCall > 0 then
		Board.deckToEssence(state, index, card, def.essenceOnCall)
	end
	if card.cardId == player.partnerCardId and not player.bondGiftUsed then
		player.bondGiftUsed = true
		Board.gainLife(state, index, Config.BondGiftLife, "Bond Gift")
	end
	Board.queueTrigger(ctx, card, "OnCall", index, action.targets)
	drain(ctx)
	return nil
end

handlers.Dismiss = function(ctx: Ctx, index: number, action: Action): string?
	local state = ctx.state
	local player = state.players[index]
	if state.phase ~= "Main" then
		return "You can only dismiss monsters in your Main phase."
	end
	if not Board.isSlot(action.slot) or not player.field[action.slot :: string] then
		return "There is no monster of yours there."
	end
	local card = Board.takeFromField(state, (player.field[action.slot :: string] :: CardInstance).uid) :: CardInstance
	Board.toDrop(state, card)
	Board.log(state, `Clasher {index} sends {Board.def(card).name} to the drop zone`)
	return nil
end

handlers.EquipGear = function(ctx: Ctx, index: number, action: Action): string?
	local state = ctx.state
	local player = state.players[index]
	if state.phase ~= "Main" then
		return "You can only equip Gear in your Main phase."
	end
	local at = Board.indexOf(player.hand, action.uid or "")
	if not at then
		return "That card is not in your hand."
	end
	local card = player.hand[at]
	local def = Board.def(card)
	if def.type ~= "Gear" then
		return "That card is not Gear."
	end
	if not Board.canPay(player, def.cost) then
		return "You cannot pay this card's cost."
	end
	local targetError = checkTargets(state, index, def, action.targets)
	if targetError then
		return targetError
	end

	Board.pay(state, index, def.cost)
	table.remove(player.hand, at)
	if player.gear then
		local old = Board.takeFromField(state, player.gear.uid) :: CardInstance
		Board.toDrop(state, old)
	end
	card.rested = false
	card.attacksThisTurn = 0
	player.gear = card
	Board.log(state, `Clasher {index} equips {def.name}`)
	Board.queueTrigger(ctx, card, "OnCall", index, action.targets)
	drain(ctx)
	return nil
end

-- Spells, including Reactions. Spells sit in no zone while they resolve, then go to the drop zone.
local function castFromHand(ctx: Ctx, index: number, at: number, targets: { string }?)
	local state = ctx.state
	local player = state.players[index]
	local card = player.hand[at]
	local def = Board.def(card)
	Board.pay(state, index, def.cost)
	table.remove(player.hand, at)
	Board.log(state, `Clasher {index} casts {def.name}`)
	Board.queueTrigger(ctx, card, "OnCast", index, targets)
	drain(ctx)
	Board.toDrop(state, card)
	Board.checkLife(state)
end

handlers.CastSpell = function(ctx: Ctx, index: number, action: Action): string?
	local state = ctx.state
	local player = state.players[index]
	local at = Board.indexOf(player.hand, action.uid or "")
	if not at then
		return "That card is not in your hand."
	end
	local def = Board.def(player.hand[at])
	if def.type ~= "Spell" then
		return "That card is not a spell."
	end
	if state.window then
		if not def.reaction then
			return "Only Reactions can be cast now."
		end
	elseif state.phase ~= "Main" then
		return "You can only cast spells in your Main phase."
	end
	if not Board.canPay(player, def.cost) then
		return "You cannot pay this card's cost."
	end
	local targetError = checkTargets(state, index, def, action.targets)
	if targetError then
		return targetError
	end
	castFromHand(ctx, index, at, action.targets)
	return nil
end

handlers.CastFinisher = function(ctx: Ctx, index: number, action: Action): string?
	local state = ctx.state
	local player = state.players[index]
	if state.phase ~= "Finale" then
		return "Finishers can only be cast in your Finale phase."
	end
	local at = Board.indexOf(player.hand, action.uid or "")
	if not at then
		return "That card is not in your hand."
	end
	local def = Board.def(player.hand[at])
	if def.type ~= "Finisher" then
		return "That card is not a Finisher."
	end
	if not Board.checkCondition(state, index, def.finisherCondition) then
		return "This Finisher's condition is not met."
	end
	if not Board.canPay(player, def.cost) then
		return "You cannot pay this card's cost."
	end
	local targetError = checkTargets(state, index, def, action.targets)
	if targetError then
		return targetError
	end
	castFromHand(ctx, index, at, action.targets)
	if Config.FinisherEndsTurn and not state.result then
		runEndPhase(ctx)
	end
	return nil
end

handlers.Shift = function(ctx: Ctx, index: number, action: Action): string?
	local state = ctx.state
	local player = state.players[index]
	if state.phase ~= "Main" then
		return "You can only Shift in your Main phase."
	end
	if not Board.isSlot(action.slot) or not Board.isSlot(action.toSlot) then
		return "Pick a slot to Shift from and an empty slot to Shift to."
	end
	local field = player.field
	local card: CardInstance? = field[action.slot :: string]
	if not card then
		return "There is no monster there."
	end
	if not Board.keyword(card, "Shift") then
		return "That monster does not have Shift."
	end
	if field[action.toSlot :: string] then
		return "You can only Shift to an empty slot."
	end
	if card.shiftsThisTurn >= Config.ShiftsPerMonsterPerTurn then
		return "That monster already Shifted this turn."
	end
	field[action.slot :: string] = nil
	field[action.toSlot :: string] = card
	card.shiftsThisTurn += 1
	Board.log(state, `{Board.def(card).name} Shifts from {action.slot} to {action.toSlot}`)
	return nil
end

handlers.DeclareAttack = function(ctx: Ctx, index: number, action: Action): string?
	local state = ctx.state
	local player = state.players[index]
	local defender = state.players[Board.other(index)]
	if state.phase ~= "Attack" then
		return "You can only attack in your Attack phase."
	end
	if state.attack then
		return "An attack is already happening."
	end
	local limit = Config.FirstPlayerTurnOneAttackLimit
	if state.turn == 1 and limit > 0 and player.attacksThisTurn >= limit then
		return `The first Clasher can only attack {limit} time(s) on turn 1.`
	end
	local refs = action.attackers
	if type(refs) ~= "table" or #refs == 0 then
		return "Choose at least one attacker."
	end
	local seen: { [string]: boolean } = {}
	local cards: { CardInstance } = {}
	for _, ref in refs do
		if type(ref) ~= "string" or seen[ref] then
			return "Each attacker can only be listed once."
		end
		seen[ref] = true
		if ref ~= "Gear" and not Board.isSlot(ref) then
			return "Attackers must be Left, Center, Right or Gear."
		end
		local card = Board.atRef(player, ref)
		if not card then
			return if ref == "Gear" then "You need Gear equipped to attack yourself." else "There is no monster there."
		end
		if card.rested then
			return `{Board.def(card).name} is rested and cannot attack.`
		end
		table.insert(cards, card)
	end
	local target = action.target
	local targetUid: string? = nil
	if target == "Player" then
		if defender.field.Center then
			return "You cannot attack the Clasher while they have a monster in the Center."
		end
	elseif Board.isSlot(target) then
		local card = defender.field[target :: string]
		if not card then
			return "There is no monster to attack there."
		end
		targetUid = card.uid
	else
		return "Choose a monster or the Clasher to attack."
	end

	-- Commit: every attacker rests (Combo Strike when there is more than one).
	local uids = {}
	for _, card in cards do
		card.rested = true
		card.attacksThisTurn += 1
		table.insert(uids, card.uid)
	end
	player.attacksThisTurn += 1
	state.attack = {
		attacker = index,
		attackerRefs = table.clone(refs),
		attackerUids = uids,
		target = target :: string,
		targetUid = targetUid,
		negated = false,
	}
	local names: { string } = {}
	for _, card in cards do
		table.insert(names, Board.def(card).name)
	end
	local label = if #cards > 1 then "Combo Strike" else "attack"
	Board.log(state, `Clasher {index} declares {label} with {table.concat(names, " + ")} on {target}`)
	for _, card in cards do
		Board.queueTrigger(ctx, card, "OnAttack", index)
	end
	drain(ctx)
	if not state.result then
		openWindow(ctx, "AttackDeclared", Board.other(index))
	end
	return nil
end

handlers.Pass = function(ctx: Ctx, index: number, _action: Action): string?
	local state = ctx.state
	if not state.window or state.window.responder ~= index then
		return "There is nothing to pass."
	end
	state.window = nil
	continueFlow(ctx)
	return nil
end

handlers.Concede = function(ctx: Ctx, index: number, _action: Action): string?
	Board.setResult(ctx.state, Board.other(index), `Clasher {index} conceded`)
	return nil
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

-- Applies one action for Clasher `index` (1 or 2). Returns (true, nil) or (false, reason).
function Engine.apply(state: MatchState, index: number, action: Action): (boolean, string?)
	if index ~= 1 and index ~= 2 then
		return false, "Unknown Clasher."
	end
	if type(action) ~= "table" or type(action.type) ~= "string" then
		return false, "Bad action."
	end
	local handler = handlers[action.type]
	if not handler then
		return false, "Unknown action."
	end
	if state.result then
		return false, "The duel is over."
	end

	if action.type ~= "Concede" then
		if state.phase == "Setup" then
			if action.type ~= "Mulligan" then
				return false, "Decide on your opening hand first."
			end
		elseif state.window then
			if state.window.responder ~= index then
				return false, "Waiting for the other Clasher to respond."
			end
			if action.type ~= "Pass" and action.type ~= "CastSpell" then
				return false, "You can only cast a Reaction or pass right now."
			end
		elseif index ~= state.activePlayer then
			return false, "It is not your turn."
		end
	end

	local ctx = newCtx(state)
	local err = handler(ctx, index, action)
	if err then
		return false, err
	end
	state.actionCount += 1
	if not state.result and state.actionCount >= Config.MaxActionsPerMatch then
		Board.setResult(state, nil, "action limit reached")
	end
	return true, nil
end

-- Returns true if the action would be accepted, without changing `state`.
function Engine.isLegal(state: MatchState, index: number, action: Action): boolean
	-- Copy everything except the log, which can be long and is not needed here.
	local log = state.log
	state.log = {}
	local copy = deepCopy(state)
	state.log = log
	local ok = Engine.apply(copy, index, action)
	return ok
end

-- Who must act next: the responder of an open window, otherwise the active Clasher.
-- During setup, the first Clasher who has not kept their hand.
function Engine.waitingOn(state: MatchState): number?
	if state.result then
		return nil
	end
	if state.phase == "Setup" then
		for index, player in state.players do
			if not player.setupDone then
				return index
			end
		end
		return nil
	end
	if state.window then
		return state.window.responder
	end
	return state.activePlayer
end

Engine.copy = deepCopy
Engine.cards = CardDatabase

return table.freeze(Engine)
