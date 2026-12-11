--!strict
--[[
	Bot (ModuleScript)
	Studio location: ReplicatedStorage > Shared > Rules > Bot

	A simple practice opponent. It only ever picks from Legal.actions, so it
	can never break a rule, and it follows a few plain habits:
	  - keeps its opening hand
	  - Charges Up with its most expensive card
	  - calls the strongest monster it can, then equips Gear and casts spells
	  - attacks the opposing Clasher when it can, otherwise a monster
	  - casts its Finisher whenever it is allowed to
	  - casts a Reaction about half the time when it has one
	It never Dismisses or Shifts. All randomness comes from the rng number you
	pass in, so the same seed always plays the same way.
]]

local Types = require("../Types")
local Board = require("./Board")
local Legal = require("./Legal")
local Rng = require("./Rng")

type MatchState = Types.MatchState
type Action = Types.Action

local Bot = {}

local function costOf(def: Types.CardDef): number
	return (def.cost.charge or 0) + (def.cost.life or 0)
end

local function findCard(state: MatchState, index: number, uid: string?): Types.CardInstance?
	for _, card in state.players[index].hand do
		if card.uid == uid then
			return card
		end
	end
	return nil
end

-- Picks the action with the highest score (ties go to the first one).
local function best(actions: { Action }, score: (Action) -> number): Action?
	local chosen, top = nil, -math.huge
	for _, action in actions do
		local value = score(action)
		if value > top then
			chosen, top = action, value
		end
	end
	return chosen
end

local function ofType(actions: { Action }, kind: string): { Action }
	local list = {}
	for _, action in actions do
		if action.type == kind then
			table.insert(list, action)
		end
	end
	return list
end

-- Returns the bot's chosen action (nil if it has nothing it may do) and the new rng state.
function Bot.choose(state: MatchState, index: number, rng: number): (Action?, number)
	local actions = Legal.actions(state, index)
	if #actions == 0 then
		return nil, rng
	end
	local player = state.players[index]
	local nextPhase = ofType(actions, "NextPhase")[1]

	if state.phase == "Setup" then
		return { type = "Mulligan", redraw = false }, rng
	end

	if state.window then
		local spells = ofType(actions, "CastSpell")
		if #spells > 0 then
			local roll
			rng, roll = Rng.int(rng, 1, 2)
			if roll == 1 then
				local pick
				rng, pick = Rng.int(rng, 1, #spells)
				return spells[pick], rng
			end
		end
		return { type = "Pass" }, rng
	end

	if state.phase == "ChargeUp" then
		local options = ofType(actions, "ChargeUp")
		if player.chargeUpsThisTurn == 0 and #options > 0 then
			local choice = best(options, function(action)
				local card = findCard(state, index, action.uid)
				return if card then costOf(Board.def(card)) else 0
			end)
			return choice, rng
		end
		return nextPhase, rng
	end

	if state.phase == "Main" then
		local call = best(ofType(actions, "CallMonster"), function(action)
			local card = findCard(state, index, action.uid)
			local def = if card then Board.def(card) else nil
			local slotBonus = if action.slot == "Center" then 0.5 else 0
			return (if def then (def.power or 0) + (def.defense or 0) else 0) + slotBonus
		end)
		if call then
			return call, rng
		end
		local gear = ofType(actions, "EquipGear")[1]
		if gear then
			return gear, rng
		end
		local spells = {}
		for _, action in ofType(actions, "CastSpell") do
			local card = findCard(state, index, action.uid)
			-- Keep Reactions for the opponent's turn.
			if card and not Board.def(card).reaction then
				table.insert(spells, action)
			end
		end
		if #spells > 0 then
			local pick
			rng, pick = Rng.int(rng, 1, #spells)
			return spells[pick], rng
		end
		return nextPhase, rng
	end

	if state.phase == "Attack" then
		local attacks = ofType(actions, "DeclareAttack")
		local choice = best(attacks, function(action)
			local attackers = action.attackers or {}
			local value = #attackers
			if action.target == "Player" then
				value += 10
			end
			return value
		end)
		return choice or nextPhase, rng
	end

	if state.phase == "Finale" then
		local finisher = ofType(actions, "CastFinisher")[1]
		return finisher or nextPhase, rng
	end

	return nextPhase or actions[1], rng
end

return table.freeze(Bot)
