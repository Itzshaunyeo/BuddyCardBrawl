--!nonstrict
-- Reaction windows: attack declared, before damage, end of turn.
return function(t: any, M: any)
	local H = require("./Helpers").new(M)

	local function attackPhase()
		local state = H.duel()
		H.endTurn(state)
		H.endTurn(state)
		H.toPhase(state, "Attack")
		state.players[2].field = {}
		state.players[2].life = 10
		H.charge(state, 2, 5)
		return state
	end

	t.test("declaring an attack opens a window for the defender only", function()
		local state = attackPhase()
		H.place(state, 1, "Left", "EW006")
		H.must(state, 1, { type = "DeclareAttack", attackers = { "Left" }, target = "Player" })
		t.eq(state.window.kind, "AttackDeclared")
		t.eq(state.window.responder, 2)
		H.refused(state, 1, { type = "NextPhase" })
		H.must(state, 2, { type = "Pass" })
		t.eq(state.window.kind, "BeforeDamage")
		t.eq(state.players[2].life, 10, "no damage before the last window")
		H.must(state, 2, { type = "Pass" })
		t.eq(state.window, nil)
		t.eq(state.players[2].life, 9)
	end)

	t.test("a Reaction can cancel the attack", function()
		local state = attackPhase()
		H.place(state, 1, "Left", "EW007")
		local shield = H.give(state, 2, "GN004")
		H.must(state, 1, { type = "DeclareAttack", attackers = { "Left" }, target = "Player" })
		H.must(state, 2, { type = "CastSpell", uid = shield })
		H.must(state, 2, { type = "Pass" })
		t.eq(state.window, nil, "a cancelled attack skips the before-damage window")
		t.eq(state.players[2].life, 10)
		t.eq(state.attack, nil)
	end)

	t.test("a Defense Reaction before damage saves the monster", function()
		local state = attackPhase()
		H.place(state, 1, "Left", "EW006") -- Power 5
		H.place(state, 2, "Center", "IC007") -- Defense 3
		local barrier = H.give(state, 2, "IC018") -- Defense +4
		H.must(state, 1, { type = "DeclareAttack", attackers = { "Left" }, target = "Center" })
		H.must(state, 2, { type = "Pass" })
		H.must(state, 2, { type = "CastSpell", uid = barrier })
		H.must(state, 2, { type = "Pass" })
		t.ok(state.players[2].field.Center ~= nil, "3 + 4 > 5 survives")
	end)

	t.test("normal spells can not be cast in a window", function()
		local state = attackPhase()
		H.place(state, 1, "Left", "EW006")
		local snack = H.give(state, 2, "GN003")
		H.must(state, 1, { type = "DeclareAttack", attackers = { "Left" }, target = "Player" })
		local err = H.refused(state, 2, { type = "CastSpell", uid = snack })
		t.ok(string.find(err, "Reactions", 1, true), err)
	end)

	t.test("Reactions at end of turn, and buffs wear off", function()
		local state = attackPhase()
		local m = H.place(state, 1, "Left", "EW006")
		m.buffs.Power = 3
		local recovery = H.give(state, 2, "GN005") -- gain 2 Life
		H.toPhase(state, "Finale")
		H.must(state, 1, { type = "NextPhase" })
		t.eq(state.window.kind, "EndOfTurn")
		t.eq(m.buffs.Power, 0)
		H.must(state, 2, { type = "CastSpell", uid = recovery })
		t.eq(state.players[2].life, 12)
		H.must(state, 2, { type = "Pass" })
		t.eq(state.activePlayer, 2)
	end)

	t.test("Overload Spike destroys weak attackers", function()
		local state = attackPhase()
		H.place(state, 1, "Left", "EW006") -- Defense 3
		H.place(state, 1, "Right", "EW011") -- Defense 5
		local spike = H.give(state, 2, "IC019")
		H.must(state, 1, { type = "DeclareAttack", attackers = { "Left", "Right" }, target = "Player" })
		H.must(state, 2, { type = "CastSpell", uid = spike })
		H.passAll(state)
		t.eq(state.players[1].field.Left, nil)
		t.ok(state.players[1].field.Right ~= nil)
		t.eq(state.players[2].life, 8, "only the survivor's Critical 2 lands")
	end)
end
