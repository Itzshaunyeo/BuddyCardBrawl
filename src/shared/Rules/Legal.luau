--!strict
--[[
	Legal (ModuleScript)
	Studio location: ReplicatedStorage > Shared > Rules > Legal

	Lists every legal action for a Clasher. Later steps use it for the AI
	opponent and for highlighting valid slots and targets in the duel UI; the
	tests use it to play thousands of random duels.

	It builds candidate actions and keeps the ones Engine.isLegal accepts, so it
	can never disagree with the engine.
]]

local Config = require("../Config")
local Types = require("../Types")
local Board = require("./Board")
local Effects = require("./Effects")
local Engine = require("./Engine")

type MatchState = Types.MatchState
type Action = Types.Action

local Legal = {}

-- How many chosen targets a card asks for, and which side each is on.
local function chosenSides(def: Types.CardDef): { string }
	local sides = {}
	for _, effect in (def.effects or {}) :: { Types.EffectSpec } do
		if effect.target and Effects.CHOSEN_TARGETS[effect.target] then
			table.insert(sides, effect.target)
		end
	end
	return sides
end

-- Every combination of target slots for a card (empty list when it needs none).
local function targetOptions(state: MatchState, index: number, def: Types.CardDef): { { string } }
	local sides = chosenSides(def)
	local options: { { string } } = { {} }
	for _, side in sides do
		local owner = if side == "ChosenOpponentMonster" then Board.other(index) else index
		local slots = {}
		for _, slot in Board.SLOTS do
			if state.players[owner].field[slot] then
				table.insert(slots, slot)
			end
		end
		if #slots == 0 then
			break -- no target: the card can still be played, that effect does nothing
		end
		local nextOptions = {}
		for _, option in options do
			for _, slot in slots do
				local extended = table.clone(option)
				table.insert(extended, slot)
				table.insert(nextOptions, extended)
			end
		end
		options = nextOptions
	end
	return options
end

local function candidates(state: MatchState, index: number): { Action }
	local list: { Action } = {}
	local player = state.players[index]
	local function add(action: Action)
		table.insert(list, action)
	end

	if state.phase == "Setup" then
		add({ type = "Mulligan", redraw = false })
		add({ type = "Mulligan", redraw = true })
		return list
	end

	if state.window then
		add({ type = "Pass" })
		for _, card in player.hand do
			for _, targets in targetOptions(state, index, Board.def(card)) do
				add({ type = "CastSpell", uid = card.uid, targets = targets })
			end
		end
		return list
	end

	add({ type = "NextPhase" })
	if state.phase == "ChargeUp" then
		for _, card in player.hand do
			add({ type = "ChargeUp", uid = card.uid })
		end
	elseif state.phase == "Main" then
		for _, card in player.hand do
			local def = Board.def(card)
			-- Cheap checks first so fewer candidates need a full engine check.
			if not Board.canPay(player, def.cost) or def.type == "Finisher" then
				continue
			end
			if def.type == "Monster" and Board.fieldWeight(player) + (def.weight or 0) > Config.MaxFieldWeight then
				continue
			end
			for _, targets in targetOptions(state, index, def) do
				if def.type == "Monster" then
					for _, slot in Board.SLOTS do
						if not player.field[slot] then
							add({ type = "CallMonster", uid = card.uid, slot = slot, targets = targets })
						end
					end
				elseif def.type == "Gear" then
					add({ type = "EquipGear", uid = card.uid, targets = targets })
				elseif def.type == "Spell" then
					add({ type = "CastSpell", uid = card.uid, targets = targets })
				end
			end
		end
		for _, slot in Board.SLOTS do
			local card = player.field[slot]
			if card then
				add({ type = "Dismiss", slot = slot })
				if Board.keyword(card, "Shift") then
					for _, toSlot in Board.SLOTS do
						if not player.field[toSlot] then
							add({ type = "Shift", slot = slot, toSlot = toSlot })
						end
					end
				end
			end
		end
	elseif state.phase == "Attack" then
		local ready = {}
		for _, ref in { "Left", "Center", "Right", "Gear" } do
			local card = Board.atRef(player, ref)
			if card and not card.rested then
				table.insert(ready, ref)
			end
		end
		local targets = { "Player", "Left", "Center", "Right" }
		for _, target in targets do
			for _, ref in ready do
				add({ type = "DeclareAttack", attackers = { ref }, target = target })
			end
			if #ready > 1 then
				add({ type = "DeclareAttack", attackers = table.clone(ready), target = target })
			end
		end
	elseif state.phase == "Finale" then
		for _, card in player.hand do
			if Board.def(card).type == "Finisher" then
				add({ type = "CastFinisher", uid = card.uid })
			end
		end
	end
	return list
end

-- Every legal action for Clasher `index` right now (Concede is always legal and left out).
function Legal.actions(state: MatchState, index: number): { Action }
	local legal = {}
	for _, action in candidates(state, index) do
		if Engine.isLegal(state, index, action) then
			table.insert(legal, action)
		end
	end
	return legal
end

return table.freeze(Legal)
