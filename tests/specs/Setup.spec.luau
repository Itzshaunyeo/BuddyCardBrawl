--!nonstrict
-- Match setup, mulligans, phases and Charge Up.
return function(t: any, M: any)
	local Engine = M.Engine
	local Config = M.Config
	local H = require("./Helpers").new(M)
	local Decks = M.StarterDecks

	local function rawMatch(seed: number)
		return Engine.newMatch({
			decks = { Decks.EmberWildsStarter, Decks.IronCitadelStarter },
			seed = seed,
			firstPlayer = 1,
		})
	end

	t.test("new match deals Life, Charge and opening hands from config", function()
		local state = rawMatch(1)
		for _, player in state.players do
			t.eq(player.life, Config.StartingLife)
			t.eq(#player.charge, Config.StartingCharge)
			t.eq(#player.hand, Config.OpeningHandSize)
			t.eq(#player.deck, Config.DeckSize - Config.StartingCharge - Config.OpeningHandSize)
		end
		t.eq(state.phase, "Setup")
	end)

	t.test("illegal decks are rejected", function()
		local bad = { name = "x", banner = "EmberWildsBanner", partner = "EW001", cards = { EW001 = 4 } }
		local ok = pcall(Engine.newMatch, { decks = { bad, Decks.IronCitadelStarter }, seed = 1 })
		t.ok(not ok)
	end)

	t.test("one mulligan each, then the duel starts", function()
		local state = rawMatch(2)
		H.refused(state, 1, { type = "NextPhase" })
		local before = state.players[1].hand[1].uid
		H.must(state, 1, { type = "Mulligan", redraw = true })
		t.eq(#state.players[1].hand, Config.OpeningHandSize)
		t.ok(state.players[1].setupDone, "out of mulligans means setup is done")
		H.refused(state, 1, { type = "Mulligan", redraw = true })
		t.eq(state.phase, "Setup")
		H.must(state, 2, { type = "Mulligan", redraw = false })
		t.eq(state.turn, 1)
		t.eq(state.activePlayer, 1)
		t.eq(state.phase, "ChargeUp")
		t.ok(before ~= nil)
	end)

	t.test("first Clasher skips the turn-1 draw, second Clasher draws", function()
		local state = H.duel()
		t.eq(#state.players[1].hand, Config.OpeningHandSize)
		H.endTurn(state)
		t.eq(state.activePlayer, 2)
		t.eq(#state.players[2].hand, Config.OpeningHandSize + 1)
	end)

	t.test("Charge Up: hand card to Charge, draw 1, once per turn", function()
		local state = H.duel()
		local p = state.players[1]
		local uid = p.hand[1].uid
		H.must(state, 1, { type = "ChargeUp", uid = uid })
		t.eq(#p.charge, Config.StartingCharge + 1)
		t.eq(p.charge[#p.charge].uid, uid)
		t.eq(#p.hand, Config.OpeningHandSize) -- one out, one drawn
		t.eq(state.phase, "Main")
		H.refused(state, 1, { type = "ChargeUp", uid = p.hand[1].uid })
	end)

	t.test("phases run Charge Up > Main > Attack > Finale > End", function()
		local state = H.duel()
		local seen = { state.phase }
		for _ = 1, 3 do
			H.must(state, 1, { type = "NextPhase" })
			table.insert(seen, state.phase)
		end
		t.eq(table.concat(seen, ","), "ChargeUp,Main,Attack,Finale")
		H.must(state, 1, { type = "NextPhase" })
		t.eq(state.phase, "End")
		t.ok(state.window and state.window.kind == "EndOfTurn" and state.window.responder == 2, "end-of-turn window")
		H.must(state, 2, { type = "Pass" })
		t.eq(state.activePlayer, 2)
		t.eq(state.phase, "ChargeUp")
	end)

	t.test("only the active Clasher can act", function()
		local state = H.duel()
		local err = H.refused(state, 2, { type = "NextPhase" })
		t.ok(string.find(err, "not your turn", 1, true), err)
	end)

	t.test("cards are played only in the right phase", function()
		local state = H.duel()
		local uid = H.give(state, 1, "EW004")
		H.refused(state, 1, { type = "CallMonster", uid = uid, slot = "Left" }) -- still Charge Up
		H.toPhase(state, "Main")
		H.must(state, 1, { type = "CallMonster", uid = uid, slot = "Left" })
	end)

	t.test("bad action shapes are refused without errors", function()
		local state = H.duel()
		t.ok(not (Engine.apply(state, 1, nil :: any)))
		t.ok(not (Engine.apply(state, 3, { type = "NextPhase" })))
		t.ok(not (Engine.apply(state, 1, { type = "Explode" })))
		t.ok(not (Engine.apply(state, 1, { type = "ChargeUp", uid = 42 :: any })))
		H.toPhase(state, "Main")
		t.ok(not (Engine.apply(state, 1, { type = "CallMonster", uid = state.players[1].hand[1].uid, slot = "Middle" })))
		t.ok(not (Engine.apply(state, 1, { type = "CastSpell", uid = "P2-001" })))
	end)
end
