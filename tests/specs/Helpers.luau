--!nonstrict
--[[
	Helpers (ModuleScript)
	Studio location: ServerStorage > Tests > Helpers

	Shortcuts for setting up duel situations in tests.
]]

local Helpers = {}

function Helpers.new(M: any)
	local Engine = M.Engine
	local Board = M.Board
	local Decks = M.StarterDecks
	local H = {}

	-- A fresh duel between the two starter decks, both hands kept, Clasher 1 first.
	-- The state is in Clasher 1's Charge Up phase of turn 1.
	function H.duel(seed: number?)
		local state = Engine.newMatch({
			decks = { Decks.EmberWildsStarter, Decks.IronCitadelStarter },
			seed = seed or 1234,
			firstPlayer = 1,
		})
		assert(Engine.apply(state, 1, { type = "Mulligan", redraw = false }))
		assert(Engine.apply(state, 2, { type = "Mulligan", redraw = false }))
		return state
	end

	-- Applies an action and errors with the engine's reason if it was refused.
	function H.must(state, index: number, action)
		local ok, err = Engine.apply(state, index, action)
		if not ok then
			error(`{action.type} refused: {err}`, 2)
		end
	end

	-- Applies an action that must be refused. Returns the reason.
	function H.refused(state, index: number, action): string
		local ok, err = Engine.apply(state, index, action)
		if ok then
			error(`{action.type} should have been refused`, 2)
		end
		return err
	end

	-- Puts a new copy of a card into a Clasher's hand and returns its uid.
	function H.give(state, index: number, cardId: string): string
		local card = Board.newInstance(state, index, cardId)
		table.insert(state.players[index].hand, card)
		return card.uid
	end

	-- Puts a new copy of a card straight onto the field (no cost, no triggers).
	function H.place(state, index: number, slot: string, cardId: string)
		local card = Board.newInstance(state, index, cardId)
		if slot == "Gear" then
			state.players[index].gear = card
		else
			state.players[index].field[slot] = card
		end
		return card
	end

	-- Gives a Clasher extra Charge.
	function H.charge(state, index: number, amount: number)
		for _ = 1, amount do
			table.insert(state.players[index].charge, Board.newInstance(state, index, "GN001"))
		end
	end

	-- Moves the active Clasher forward with NextPhase until the phase is reached.
	function H.toPhase(state, phase: string)
		for _ = 1, 10 do
			if state.phase == phase then
				return
			end
			H.must(state, state.activePlayer, { type = "NextPhase" })
		end
		error("could not reach phase " .. phase)
	end

	-- Passes every open Reaction window.
	function H.passAll(state)
		while state.window do
			H.must(state, state.window.responder, { type = "Pass" })
		end
	end

	-- Ends the current turn (passing the end-of-turn window) so the other Clasher is active.
	function H.endTurn(state)
		H.toPhase(state, "Finale")
		H.must(state, state.activePlayer, { type = "NextPhase" })
		H.passAll(state)
	end

	-- Attacks and passes every Reaction window.
	function H.attack(state, attackers: { string }, target: string)
		H.must(state, state.activePlayer, { type = "DeclareAttack", attackers = attackers, target = target })
		H.passAll(state)
	end

	return H
end

return Helpers
