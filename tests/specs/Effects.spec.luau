--!nonstrict
-- Each reusable effect op, through real cards.
return function(t: any, M: any)
	local H = require("./Helpers").new(M)

	local function main()
		local state = H.duel()
		H.toPhase(state, "Main")
		H.charge(state, 1, 10)
		return state
	end

	t.test("Draw and GainCharge (Kindling Ritual)", function()
		local state = main()
		local p = state.players[1]
		local hand, charge, life = #p.hand, #p.charge, p.life
		H.must(state, 1, { type = "CastSpell", uid = H.give(state, 1, "EW017") })
		t.eq(#p.hand, hand + 1) -- +1 given, -1 cast, +1 drawn
		t.eq(#p.charge, charge + 1)
		t.eq(p.life, life - 1)
	end)

	t.test("Destroy a chosen monster, with a Defense limit (Flare Burst)", function()
		local state = main()
		H.place(state, 2, "Left", "IC005") -- Defense 4
		H.place(state, 2, "Right", "IC007") -- Defense 3
		H.must(state, 1, { type = "CastSpell", uid = H.give(state, 1, "EW015"), targets = { "Left" } })
		t.ok(state.players[2].field.Left ~= nil, "Defense 4 is above the limit of 3")
		H.must(state, 1, { type = "CastSpell", uid = H.give(state, 1, "EW015"), targets = { "Right" } })
		t.eq(state.players[2].field.Right, nil)
		H.refused(state, 1, { type = "CastSpell", uid = H.give(state, 1, "EW015"), targets = { "Center" } })
	end)

	t.test("OnCall destroy with a chosen target (Inferno Colossus)", function()
		local state = main()
		H.place(state, 2, "Center", "IC007")
		H.must(state, 1, { type = "CallMonster", uid = H.give(state, 1, "EW014"), slot = "Center", targets = { "Center" } })
		t.eq(state.players[2].field.Center, nil)
	end)

	t.test("DestroyGear (Disarm Protocol) and its Draw", function()
		local state = H.duel()
		H.endTurn(state)
		H.toPhase(state, "Main")
		H.charge(state, 2, 5)
		H.place(state, 1, "Gear", "EW021")
		H.must(state, 2, { type = "CastSpell", uid = H.give(state, 2, "IC017") })
		t.eq(state.players[1].gear, nil)
	end)

	t.test("Buff all own monsters (Roaring Rally)", function()
		local state = main()
		local a = H.place(state, 1, "Left", "EW006")
		local b = H.place(state, 1, "Right", "EW008")
		H.must(state, 1, { type = "CastSpell", uid = H.give(state, 1, "EW016") })
		t.eq(M.Board.stat(a, "Power"), 7)
		t.eq(M.Board.stat(b, "Power"), 6)
	end)

	t.test("Stand and AddEssence on a chosen own monster", function()
		local state = main()
		local m = H.place(state, 1, "Left", "EW006")
		m.rested = true
		H.must(state, 1, { type = "CastSpell", uid = H.give(state, 1, "GN006"), targets = { "Left" } })
		t.ok(not m.rested)
		H.must(state, 1, { type = "CastSpell", uid = H.give(state, 1, "IC016"), targets = { "Left", "Left" } })
		t.eq(#m.essence, 2)
		t.eq(M.Board.stat(m, "Defense"), 5)
	end)

	t.test("GainLife, DealDamage and conditions (Steamhelm Guard, Rivet Squire)", function()
		local state = H.duel()
		H.endTurn(state)
		H.toPhase(state, "Main")
		H.charge(state, 2, 5)
		local p = state.players[2]
		local life, hand = p.life, #p.hand
		H.must(state, 2, { type = "CallMonster", uid = H.give(state, 2, "IC006"), slot = "Left" })
		t.eq(p.life, life + 1)
		H.must(state, 2, { type = "CallMonster", uid = H.give(state, 2, "IC002"), slot = "Right" })
		t.eq(#p.hand, hand, "no Gear, so Rivet Squire draws nothing")
	end)

	t.test("ReturnToHand", function()
		local state = main()
		local ok = M.Effects.OPS.ReturnToHand ~= nil
		t.ok(ok)
		local m = H.place(state, 2, "Left", "IC005")
		local ctx = { state = state, queue = {}, resolved = 0 }
		M.Effects.resolve(ctx, {
			effect = { trigger = "OnCast", op = "ReturnToHand", target = "ChosenOpponentMonster" },
			source = m,
			controller = 1,
			targets = { "Left" },
		})
		t.eq(state.players[2].field.Left, nil)
		t.eq(state.players[2].hand[#state.players[2].hand].uid, m.uid)
	end)

	t.test("StartOfTurn trigger (Tower Shield Lance)", function()
		local state = H.duel()
		H.place(state, 2, "Gear", "IC022")
		local life = state.players[2].life
		H.endTurn(state)
		t.eq(state.players[2].life, life + 1)
	end)
end
