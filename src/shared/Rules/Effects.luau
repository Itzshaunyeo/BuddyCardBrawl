--!strict
--[[
	Effects (ModuleScript)
	Studio location: ReplicatedStorage > Shared > Rules > Effects

	The reusable effect operations. A card's `effects` list in the card data
	names an operation (`op`), a trigger, a target and an amount; this module
	does the work. New cards only need data. Add a new operation here only when
	no existing one fits, then any number of cards can use it.

	Operations:
	  Draw, GainCharge, GainLife, DealDamage, Destroy, DestroyGear, Buff,
	  ReturnToHand, AddEssence, NegateAttack, Stand
]]

local Types = require("../Types")
local Board = require("./Board")

type Ctx = Board.Ctx
type QueuedEffect = Board.QueuedEffect
type CardInstance = Types.CardInstance

local Effects = {}

-- Which targets need the Clasher to pick a slot when playing the card.
local CHOSEN_TARGETS: { [string]: boolean } = {
	ChosenOpponentMonster = true,
	ChosenOwnMonster = true,
}
Effects.CHOSEN_TARGETS = CHOSEN_TARGETS

-- Works out which chosen-target slot belongs to this effect: the Nth chosen
-- effect on a card uses the Nth entry of the action's `targets` list.
local function chosenIndex(entry: QueuedEffect): number
	local effects: { Types.EffectSpec } = Board.def(entry.source).effects or {}
	local n = 0
	for _, effect in effects do
		if effect.target and Effects.CHOSEN_TARGETS[effect.target] then
			n += 1
		end
		if effect == entry.effect then
			return n
		end
	end
	return 1 -- the effect is not printed on the card (tests); use the first target
end

-- Returns the cards an effect works on (monsters or Gear on the field).
function Effects.cardTargets(ctx: Ctx, entry: QueuedEffect): { CardInstance }
	local state = ctx.state
	local me = state.players[entry.controller]
	local them = state.players[Board.other(entry.controller)]
	local kind = entry.effect.target or "Self"
	local found: { CardInstance } = {}

	if kind == "Self" then
		if Board.findOnField(state, entry.source.uid) then
			table.insert(found, entry.source)
		end
	elseif kind == "ChosenOpponentMonster" or kind == "ChosenOwnMonster" then
		local slot = entry.targets[chosenIndex(entry)]
		local side = if kind == "ChosenOpponentMonster" then them else me
		if slot and Board.isSlot(slot) then
			local card = side.field[slot]
			if card then
				table.insert(found, card)
			end
		end
	elseif kind == "AllOpponentMonsters" or kind == "AllOwnMonsters" then
		local side = if kind == "AllOpponentMonsters" then them else me
		for _, slot in Board.SLOTS do
			local card = side.field[slot]
			if card then
				table.insert(found, card)
			end
		end
	elseif kind == "OpponentGear" then
		if them.gear then
			table.insert(found, them.gear)
		end
	elseif kind == "Attackers" then
		local attack = state.attack
		if attack then
			for _, uid in attack.attackerUids do
				local owner, ref = Board.findOnField(state, uid)
				if owner and ref then
					table.insert(found, Board.atRef(state.players[owner], ref) :: CardInstance)
				end
			end
		end
	elseif kind == "AttackTarget" then
		local attack = state.attack
		if attack and attack.targetUid then
			local owner, ref = Board.findOnField(state, attack.targetUid)
			if owner and ref then
				table.insert(found, Board.atRef(state.players[owner], ref) :: CardInstance)
			end
		end
	end
	return found
end

-- Returns the Clasher an effect works on ("Controller" or "Opponent").
local function playerTarget(entry: QueuedEffect, default: string): number
	local kind = entry.effect.target or default
	if kind == "Opponent" then
		return Board.other(entry.controller)
	end
	return entry.controller
end

local function name(card: CardInstance): string
	return Board.def(card).name
end

type Op = (ctx: Ctx, entry: QueuedEffect) -> ()

local OPS: { [string]: Op } = {}

OPS.Draw = function(ctx: Ctx, entry: QueuedEffect)
	Board.draw(ctx.state, entry.controller, entry.effect.amount or 1)
end

OPS.GainCharge = function(ctx: Ctx, entry: QueuedEffect)
	Board.deckToCharge(ctx.state, entry.controller, entry.effect.amount or 1)
end

OPS.GainLife = function(ctx: Ctx, entry: QueuedEffect)
	local who = playerTarget(entry, "Controller")
	Board.gainLife(ctx.state, who, entry.effect.amount or 1, name(entry.source))
end

OPS.DealDamage = function(ctx: Ctx, entry: QueuedEffect)
	local who = playerTarget(entry, "Opponent")
	Board.damage(ctx.state, who, entry.effect.amount or 1, name(entry.source))
end

-- Destroy monsters. With `amount`, only monsters whose Defense is that or lower.
OPS.Destroy = function(ctx: Ctx, entry: QueuedEffect)
	for _, card in Effects.cardTargets(ctx, entry) do
		local _, ref = Board.findOnField(ctx.state, card.uid)
		local limit = entry.effect.amount
		if ref and ref ~= "Gear" and (limit == nil or Board.stat(card, "Defense") <= limit) then
			Board.destroyMonster(ctx, card, name(entry.source))
		end
	end
end

OPS.DestroyGear = function(ctx: Ctx, entry: QueuedEffect)
	local state = ctx.state
	local them = state.players[Board.other(entry.controller)]
	local gear = them.gear
	if gear then
		Board.takeFromField(state, gear.uid)
		Board.toDrop(state, gear)
		Board.log(state, `{name(gear)} is destroyed ({name(entry.source)})`)
		Board.queueTrigger(ctx, gear, "OnDestroy", gear.owner)
	end
end

OPS.Buff = function(ctx: Ctx, entry: QueuedEffect)
	local stat = entry.effect.stat or "Power"
	local amount = entry.effect.amount or 0
	for _, card in Effects.cardTargets(ctx, entry) do
		card.buffs[stat] += amount
		Board.log(ctx.state, `{name(card)} gets {stat} {if amount >= 0 then "+" else ""}{amount} this turn`)
	end
end

OPS.ReturnToHand = function(ctx: Ctx, entry: QueuedEffect)
	local state = ctx.state
	for _, card in Effects.cardTargets(ctx, entry) do
		local taken = Board.takeFromField(state, card.uid)
		if taken then
			table.insert(state.players[taken.owner].hand, taken)
			Board.log(state, `{name(taken)} returns to its owner's hand`)
		end
	end
end

OPS.AddEssence = function(ctx: Ctx, entry: QueuedEffect)
	for _, card in Effects.cardTargets(ctx, entry) do
		Board.deckToEssence(ctx.state, entry.controller, card, entry.effect.amount or 1)
	end
end

OPS.NegateAttack = function(ctx: Ctx, _entry: QueuedEffect)
	local attack = ctx.state.attack
	if attack then
		attack.negated = true
		Board.log(ctx.state, "The attack is cancelled")
	end
end

OPS.Stand = function(ctx: Ctx, entry: QueuedEffect)
	for _, card in Effects.cardTargets(ctx, entry) do
		card.rested = false
	end
end

Effects.OPS = OPS

-- Resolves one queued effect (checks its condition first).
function Effects.resolve(ctx: Ctx, entry: QueuedEffect)
	if ctx.state.result then
		return
	end
	local op = OPS[entry.effect.op]
	if not op then
		Board.log(ctx.state, `Unknown effect op "{entry.effect.op}" on {name(entry.source)}, skipped`)
		return
	end
	if not Board.checkCondition(ctx.state, entry.controller, entry.effect.condition) then
		return
	end
	op(ctx, entry)
end

return table.freeze(Effects)
