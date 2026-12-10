--!strict
--[[
	Board (ModuleScript)
	Studio location: ReplicatedStorage > Shared > Rules > Board

	Small building blocks the rules engine and the card effects share: finding
	cards, moving them between zones, drawing, dealing damage and destroying
	monsters. Pure Luau with no Roblox services, so it runs in tests too.

	Every card instance lives in exactly one place at a time: a deck, hand,
	Charge, drop zone, a field slot, the Gear slot, or under another card as
	Essence.
]]

local Types = require("../Types")
local CardDatabase = require("../Data/CardDatabase")

type MatchState = Types.MatchState
type PlayerState = Types.PlayerState
type CardInstance = Types.CardInstance
type EffectSpec = Types.EffectSpec

-- One queued effect waiting to resolve.
export type QueuedEffect = {
	effect: EffectSpec,
	source: CardInstance,
	controller: number,
	targets: { string },
}

-- Context for one action: the match plus the effect queue it fills.
export type Ctx = {
	state: MatchState,
	queue: { QueuedEffect },
	resolved: number,
}

local Board = {}

local SLOTS: { string } = { "Left", "Center", "Right" }
Board.SLOTS = SLOTS

local SLOT_SET: { [string]: boolean } = { Left = true, Center = true, Right = true }

function Board.isSlot(value: unknown): boolean
	return type(value) == "string" and SLOT_SET[value :: string] == true
end

function Board.other(index: number): number
	return 3 - index
end

function Board.def(card: CardInstance): Types.CardDef
	return CardDatabase.expect(card.cardId)
end

function Board.log(state: MatchState, message: string)
	table.insert(state.log, `[T{state.turn}] {message}`)
end

function Board.newInstance(state: MatchState, owner: number, cardId: string): CardInstance
	state.nextUid += 1
	return {
		uid = string.format("P%d-%03d", owner, state.nextUid),
		cardId = cardId,
		owner = owner,
		rested = false,
		attacksThisTurn = 0,
		shiftsThisTurn = 0,
		essence = {},
		buffs = { Power = 0, Defense = 0, Critical = 0 },
	}
end

-- Current Power / Defense / Critical including this turn's buffs. Never below 0.
function Board.stat(card: CardInstance, stat: "Power" | "Defense" | "Critical"): number
	local def = Board.def(card)
	local base = 0
	if stat == "Power" then
		base = def.power or 0
	elseif stat == "Defense" then
		base = def.defense or 0
	else
		base = def.critical or 0
	end
	return math.max(0, base + card.buffs[stat])
end

function Board.keyword(card: CardInstance, name: string): any
	local keywords = Board.def(card).keywords
	return keywords and (keywords :: any)[name]
end

-- How many attacks this card may make each turn.
function Board.maxAttacks(card: CardInstance): number
	if Board.keyword(card, "TrinityStrike") then
		return 3
	elseif Board.keyword(card, "TwinStrike") then
		return 2
	end
	return 1
end

function Board.fieldWeight(player: PlayerState): number
	local total = 0
	for _, slot in Board.SLOTS do
		local card = player.field[slot]
		if card then
			total += Board.def(card).weight or 0
		end
	end
	return total
end

function Board.indexOf(list: { CardInstance }, uid: string): number?
	for i, card in list do
		if card.uid == uid then
			return i
		end
	end
	return nil
end

-- Returns the card at a field reference ("Left", "Center", "Right" or "Gear").
function Board.atRef(player: PlayerState, ref: string): CardInstance?
	if ref == "Gear" then
		return player.gear
	elseif Board.isSlot(ref) then
		return player.field[ref]
	end
	return nil
end

-- Finds a card on either field by uid. Returns (owner index, ref) or nil.
function Board.findOnField(state: MatchState, uid: string): (number?, string?)
	for index, player in state.players do
		for _, slot in Board.SLOTS do
			local card = player.field[slot]
			if card and card.uid == uid then
				return index, slot
			end
		end
		if player.gear and player.gear.uid == uid then
			return index, "Gear"
		end
	end
	return nil, nil
end

-- Clears per-play data when a card leaves the field.
local function resetCard(card: CardInstance)
	card.rested = false
	card.attacksThisTurn = 0
	card.shiftsThisTurn = 0
	card.buffs.Power = 0
	card.buffs.Defense = 0
	card.buffs.Critical = 0
end

-- Takes a card off the field (slot or Gear) without putting it anywhere yet.
-- Its Essence goes to its owner's drop zone.
function Board.takeFromField(state: MatchState, uid: string): CardInstance?
	local owner, ref = Board.findOnField(state, uid)
	if not owner or not ref then
		return nil
	end
	local player = state.players[owner]
	local card: CardInstance
	if ref == "Gear" then
		card = player.gear :: CardInstance
		player.gear = nil
	else
		card = player.field[ref]
		player.field[ref] = nil
	end
	for _, under in card.essence do
		table.insert(state.players[under.owner].drop, under)
	end
	card.essence = {}
	resetCard(card)
	return card
end

function Board.toDrop(state: MatchState, card: CardInstance)
	resetCard(card)
	table.insert(state.players[card.owner].drop, card)
end

function Board.setResult(state: MatchState, winner: number?, reason: string)
	if state.result then
		return
	end
	state.result = { winner = winner, reason = reason }
	state.phase = "GameOver"
	state.window = nil
	state.pendingStep = nil
	state.attack = nil
	if winner then
		Board.log(state, `Clasher {winner} wins: {reason}`)
	else
		Board.log(state, `The duel is a draw: {reason}`)
	end
end

-- Checks both Clashers' Life. Call after anything that changes Life.
function Board.checkLife(state: MatchState)
	if state.result then
		return
	end
	local dead1 = state.players[1].life <= 0
	local dead2 = state.players[2].life <= 0
	if dead1 and dead2 then
		Board.setResult(state, nil, "both Clashers reached 0 Life")
	elseif dead1 then
		Board.setResult(state, 2, "Clasher 1 reached 0 Life")
	elseif dead2 then
		Board.setResult(state, 1, "Clasher 2 reached 0 Life")
	end
end

function Board.damage(state: MatchState, index: number, amount: number, why: string)
	if amount <= 0 or state.result then
		return
	end
	state.players[index].life -= amount
	Board.log(state, `Clasher {index} takes {amount} damage ({why}), Life {state.players[index].life}`)
	Board.checkLife(state)
end

function Board.gainLife(state: MatchState, index: number, amount: number, why: string)
	if amount <= 0 or state.result then
		return
	end
	state.players[index].life += amount
	Board.log(state, `Clasher {index} gains {amount} Life ({why}), Life {state.players[index].life}`)
end

-- Draws cards. A Clasher who must draw from an empty deck loses. Returns false then.
function Board.draw(state: MatchState, index: number, count: number): boolean
	local player = state.players[index]
	for _ = 1, count do
		if state.result then
			return false
		end
		local card = table.remove(player.deck, 1)
		if not card then
			Board.setResult(state, Board.other(index), `Clasher {index} cannot draw`)
			return false
		end
		table.insert(player.hand, card)
	end
	return true
end

-- Moves up to `count` cards from the top of the deck into Charge (no loss if the deck runs out).
function Board.deckToCharge(state: MatchState, index: number, count: number)
	local player = state.players[index]
	for _ = 1, count do
		local card = table.remove(player.deck, 1)
		if not card then
			return
		end
		table.insert(player.charge, card)
	end
end

-- Puts up to `count` cards from the top of the deck under a card as Essence.
function Board.deckToEssence(state: MatchState, index: number, target: CardInstance, count: number)
	local player = state.players[index]
	for _ = 1, count do
		local card = table.remove(player.deck, 1)
		if not card then
			return
		end
		table.insert(target.essence, card)
	end
end

-- Collects the effects with a given trigger from one card.
function Board.effectsOf(card: CardInstance, trigger: Types.Trigger): { EffectSpec }
	local found = {}
	local effects = Board.def(card).effects
	if effects then
		for _, effect in effects do
			if effect.trigger == trigger then
				table.insert(found, effect)
			end
		end
	end
	return found
end

-- Queues a card's effects for a trigger. `targets` are the Clasher's chosen targets.
function Board.queueTrigger(ctx: Ctx, card: CardInstance, trigger: Types.Trigger, controller: number, targets: { string }?)
	for _, effect in Board.effectsOf(card, trigger) do
		local entry: QueuedEffect = {
			effect = effect,
			source = card,
			controller = controller,
			targets = targets or {},
		}
		table.insert(ctx.queue, entry)
	end
end

-- Destroys a monster. Essence Ward saves it by discarding one Essence instead.
-- Bloodbond N makes its owner take N damage. Returns true if it was destroyed.
function Board.destroyMonster(ctx: Ctx, card: CardInstance, why: string): boolean
	local state = ctx.state
	local owner, ref = Board.findOnField(state, card.uid)
	if not owner or not ref or ref == "Gear" then
		return false
	end
	local def = Board.def(card)
	if Board.keyword(card, "EssenceWard") and #card.essence > 0 then
		local under = table.remove(card.essence) :: CardInstance
		table.insert(state.players[under.owner].drop, under)
		Board.log(state, `{def.name} is saved by Essence Ward ({#card.essence} Essence left)`)
		return false
	end
	Board.takeFromField(state, card.uid)
	Board.toDrop(state, card)
	Board.log(state, `{def.name} is destroyed ({why})`)
	local bloodbond = Board.keyword(card, "Bloodbond")
	if type(bloodbond) == "number" and bloodbond > 0 then
		Board.damage(state, owner, bloodbond, `Bloodbond {bloodbond} of {def.name}`)
	end
	Board.queueTrigger(ctx, card, "OnDestroy", owner)
	return true
end

-- Pays a card's cost. Call only after checking canPay.
function Board.canPay(player: PlayerState, cost: Types.CardCost): boolean
	local charge = cost.charge or 0
	local life = cost.life or 0
	return #player.charge >= charge and player.life > life
end

function Board.pay(state: MatchState, index: number, cost: Types.CardCost)
	local player = state.players[index]
	for _ = 1, cost.charge or 0 do
		local card = table.remove(player.charge) :: CardInstance
		table.insert(player.drop, card)
	end
	if (cost.life or 0) > 0 then
		player.life -= cost.life :: number
	end
end

function Board.checkCondition(state: MatchState, controller: number, condition: Types.Condition?): boolean
	if not condition then
		return true
	end
	local me = state.players[controller]
	local them = state.players[Board.other(controller)]
	local kind = condition.kind
	if kind == "OpponentLifeAtMost" then
		return them.life <= (condition.value or 0)
	elseif kind == "ControllerLifeAtMost" then
		return me.life <= (condition.value or 0)
	elseif kind == "ControllerHasMonsterInCenter" then
		return me.field.Center ~= nil
	elseif kind == "OpponentHasNoCenter" then
		return them.field.Center == nil
	elseif kind == "ControllerHasGear" then
		return me.gear ~= nil
	end
	return false
end

-- Counts every card instance a Clasher owns, wherever it is. Used by tests.
function Board.countOwned(state: MatchState, index: number): number
	local total = 0
	local function count(card: CardInstance)
		if card.owner == index then
			total += 1
		end
		for _, under in card.essence do
			count(under)
		end
	end
	for _, player in state.players do
		for _, zone in { player.deck, player.hand, player.charge, player.drop } do
			for _, card in zone do
				count(card)
			end
		end
		for _, slot in Board.SLOTS do
			local card = player.field[slot]
			if card then
				count(card)
			end
		end
		if player.gear then
			count(player.gear)
		end
	end
	return total
end

return table.freeze(Board)
