--!nonstrict
-- Calling monsters, Weight, slots, Gear, Shift, Bond Gift.
return function(t: any, M: any)
	local Config = M.Config
	local H = require("./Helpers").new(M)

	local function mainPhase()
		local state = H.duel()
		H.toPhase(state, "Main")
		H.charge(state, 1, 10)
		return state
	end

	t.test("calling pays Charge and fills the slot", function()
		local state = mainPhase()
		local p = state.players[1]
		local before = #p.charge
		local uid = H.give(state, 1, "EW006") -- Weight 1, cost 1
		H.must(state, 1, { type = "CallMonster", uid = uid, slot = "Center" })
		t.eq(p.field.Center.uid, uid)
		t.eq(#p.charge, before - 1)
	end)

	t.test("total Weight can not go over the limit; Weight 0 is free", function()
		local state = mainPhase()
		H.must(state, 1, { type = "CallMonster", uid = H.give(state, 1, "EW011"), slot = "Left" }) -- W2
		H.must(state, 1, { type = "CallMonster", uid = H.give(state, 1, "EW006"), slot = "Center" }) -- W1
		local err = H.refused(state, 1, { type = "CallMonster", uid = H.give(state, 1, "EW007"), slot = "Right" })
		t.ok(string.find(err, "Weight", 1, true), err)
		H.must(state, 1, { type = "CallMonster", uid = H.give(state, 1, "EW004"), slot = "Right" }) -- W0
		t.eq(M.Board.fieldWeight(state.players[1]), Config.MaxFieldWeight)
	end)

	t.test("a taken slot must be emptied first (Dismiss)", function()
		local state = mainPhase()
		H.must(state, 1, { type = "CallMonster", uid = H.give(state, 1, "EW006"), slot = "Left" })
		local uid = H.give(state, 1, "EW008")
		H.refused(state, 1, { type = "CallMonster", uid = uid, slot = "Left" })
		local drop = #state.players[1].drop
		H.must(state, 1, { type = "Dismiss", slot = "Left" })
		t.eq(#state.players[1].drop, drop + 1)
		H.must(state, 1, { type = "CallMonster", uid = uid, slot = "Left" })
	end)

	t.test("cannot call without enough Charge, or pay Life down to 0", function()
		local state = H.duel()
		H.toPhase(state, "Main")
		state.players[1].charge = {}
		H.refused(state, 1, { type = "CallMonster", uid = H.give(state, 1, "EW006"), slot = "Left" })
		H.charge(state, 1, 3)
		state.players[1].life = 1
		H.refused(state, 1, { type = "CallMonster", uid = H.give(state, 1, "EW013"), slot = "Left" }) -- costs 1 Life
	end)

	t.test("Bond Gift: +1 Life the first time the Partner is called, only once", function()
		local state = mainPhase()
		local p = state.players[1]
		local life = p.life
		H.must(state, 1, { type = "CallMonster", uid = H.give(state, 1, p.partnerCardId), slot = "Left" })
		t.eq(p.life, life + Config.BondGiftLife)
		H.must(state, 1, { type = "Dismiss", slot = "Left" })
		H.must(state, 1, { type = "CallMonster", uid = H.give(state, 1, p.partnerCardId), slot = "Left" })
		t.eq(p.life, life + Config.BondGiftLife)
	end)

	t.test("Gear: equipping replaces the old Gear", function()
		local state = mainPhase()
		local p = state.players[1]
		H.must(state, 1, { type = "EquipGear", uid = H.give(state, 1, "EW021") })
		local second = H.give(state, 1, "EW022")
		H.must(state, 1, { type = "EquipGear", uid = second })
		t.eq(p.gear.uid, second)
		t.eq(p.drop[#p.drop].cardId, "EW021")
	end)

	t.test("Shift moves a monster with Shift to an empty slot, once per turn", function()
		local state = mainPhase()
		H.must(state, 1, { type = "CallMonster", uid = H.give(state, 1, "EW004"), slot = "Left" }) -- has Shift
		H.must(state, 1, { type = "Shift", slot = "Left", toSlot = "Center" })
		t.ok(state.players[1].field.Center and not state.players[1].field.Left)
		H.refused(state, 1, { type = "Shift", slot = "Center", toSlot = "Right" })
		H.must(state, 1, { type = "CallMonster", uid = H.give(state, 1, "EW006"), slot = "Left" }) -- no Shift
		H.refused(state, 1, { type = "Shift", slot = "Left", toSlot = "Right" })
	end)

	t.test("Essence: cards from the deck go under a monster when called", function()
		local state = H.duel()
		H.endTurn(state) -- Clasher 2 (Iron Citadel) is active
		H.toPhase(state, "Main")
		H.charge(state, 2, 5)
		local deck = #state.players[2].deck
		H.must(state, 2, { type = "CallMonster", uid = H.give(state, 2, "IC009"), slot = "Left" }) -- essenceOnCall 1
		t.eq(#state.players[2].field.Left.essence, 1)
		t.eq(#state.players[2].deck, deck - 1)
	end)
end
