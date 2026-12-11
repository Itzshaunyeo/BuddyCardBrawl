--!nonstrict
-- Finishers and the ways a duel ends.
return function(t: any, M: any)
	local Engine = M.Engine
	local H = require("./Helpers").new(M)

	local function finale()
		local state = H.duel()
		H.toPhase(state, "Finale")
		H.charge(state, 1, 5)
		return state
	end

	t.test("Finishers only in the Finale phase", function()
		local state = H.duel()
		H.toPhase(state, "Main")
		H.charge(state, 1, 5)
		state.players[2].life = 3
		local uid = H.give(state, 1, "EW024")
		local err = H.refused(state, 1, { type = "CastFinisher", uid = uid })
		t.ok(string.find(err, "Finale", 1, true), err)
	end)

	t.test("Finisher needs its condition", function()
		local state = finale()
		state.players[2].life = 6 -- Meteor Roar needs 5 or less
		local uid = H.give(state, 1, "EW024")
		local err = H.refused(state, 1, { type = "CastFinisher", uid = uid })
		t.ok(string.find(err, "condition", 1, true), err)
		state.players[2].life = 5
		H.must(state, 1, { type = "CastFinisher", uid = uid })
		t.eq(state.players[2].life, 1)
		t.eq(state.phase, "End", "a Finisher ends the turn")
		t.eq(state.players[1].drop[#state.players[1].drop].uid, uid)
	end)

	t.test("reaching 0 Life ends the duel", function()
		local state = finale()
		state.players[2].life = 4
		H.must(state, 1, { type = "CastFinisher", uid = H.give(state, 1, "EW024") })
		t.ok(state.result ~= nil)
		t.eq(state.result.winner, 1)
		t.eq(state.phase, "GameOver")
		t.ok(not (Engine.apply(state, 2, { type = "Pass" })), "nothing is allowed after the duel")
	end)

	t.test("a Clasher who cannot draw loses", function()
		local state = H.duel()
		state.players[2].deck = {}
		H.endTurn(state)
		t.eq(state.result.winner, 1)
		t.ok(string.find(state.result.reason, "cannot draw", 1, true))
	end)

	t.test("conceding is always allowed", function()
		local state = H.duel()
		H.must(state, 2, { type = "Concede" })
		t.eq(state.result.winner, 1)
	end)
end
