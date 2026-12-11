--!nonstrict
-- Attacks, Combo Strike, Critical damage, Center rule, keywords in combat.
return function(t: any, M: any)
	local Config = M.Config
	local H = require("./Helpers").new(M)

	-- Clasher 1's third turn (no first-turn limits), in the Attack phase.
	local function attackPhase()
		local state = H.duel()
		H.endTurn(state)
		H.endTurn(state)
		t.eq(state.turn, 3)
		H.toPhase(state, "Attack")
		state.players[2].field = {}
		state.players[2].life = 10
		return state
	end

	t.test("Power >= Defense destroys the target; attacker rests", function()
		local state = attackPhase()
		local a = H.place(state, 1, "Left", "EW006") -- Power 5
		H.place(state, 2, "Center", "IC007") -- Defense 3
		H.attack(state, { "Left" }, "Center")
		t.eq(state.players[2].field.Center, nil)
		t.ok(a.rested, "attacker rests")
		H.refused(state, 1, { type = "DeclareAttack", attackers = { "Left" }, target = "Player" })
	end)

	t.test("Power below Defense does nothing", function()
		local state = attackPhase()
		H.place(state, 1, "Left", "EW005") -- Power 3
		H.place(state, 2, "Center", "IC005") -- Defense 4
		H.attack(state, { "Left" }, "Center")
		t.ok(state.players[2].field.Center ~= nil)
	end)

	t.test("equal Power and Defense destroys", function()
		local state = attackPhase()
		H.place(state, 1, "Left", "EW009") -- Power 4, +1 on attack = 5
		H.place(state, 2, "Left", "IC011") -- Defense 6
		H.attack(state, { "Left" }, "Left")
		t.ok(state.players[2].field.Left ~= nil, "5 < 6 survives")
		H.place(state, 1, "Right", "EW011") -- Power 6
		H.attack(state, { "Right" }, "Left")
		t.eq(state.players[2].field.Left, nil)
	end)

	t.test("a Center monster blocks direct attacks", function()
		local state = attackPhase()
		H.place(state, 1, "Left", "EW006")
		H.place(state, 2, "Center", "IC005")
		local err = H.refused(state, 1, { type = "DeclareAttack", attackers = { "Left" }, target = "Player" })
		t.ok(string.find(err, "Center", 1, true), err)
	end)

	t.test("attacks on the Clasher deal Critical damage", function()
		local state = attackPhase()
		H.place(state, 1, "Left", "EW007") -- Critical 2
		H.attack(state, { "Left" }, "Player")
		t.eq(state.players[2].life, 8)
	end)

	t.test("the Clasher attacks only with Gear equipped", function()
		local state = attackPhase()
		H.refused(state, 1, { type = "DeclareAttack", attackers = { "Gear" }, target = "Player" })
		H.place(state, 1, "Gear", "EW023") -- Critical 2
		H.attack(state, { "Gear" }, "Player")
		t.eq(state.players[2].life, 8)
	end)

	t.test("Combo Strike adds Power; all attackers rest; Criticals add up", function()
		local state = attackPhase()
		local a = H.place(state, 1, "Left", "EW010") -- Power 3
		local b = H.place(state, 1, "Right", "EW008") -- Power 4, Pierce, Critical 1
		H.place(state, 2, "Center", "IC011") -- Defense 6
		H.attack(state, { "Left", "Right" }, "Center")
		t.eq(state.players[2].field.Center, nil, "3 + 4 >= 6")
		t.ok(a.rested and b.rested, "both attackers rest")
		t.eq(state.players[2].life, 9, "Pierce from the Pierce attacker only")
		local state2 = attackPhase()
		H.place(state2, 1, "Left", "EW007") -- Critical 2
		H.place(state2, 1, "Right", "EW011") -- Critical 2
		H.attack(state2, { "Left", "Right" }, "Player")
		t.eq(state2.players[2].life, 6, "Combo Strike on the Clasher adds Criticals")
	end)

	t.test("Twin Strike attacks twice, Trinity Strike three times", function()
		local state = attackPhase()
		H.place(state, 1, "Left", "EW005") -- Twin Strike, Critical 1
		H.attack(state, { "Left" }, "Player")
		H.attack(state, { "Left" }, "Player")
		H.refused(state, 1, { type = "DeclareAttack", attackers = { "Left" }, target = "Player" })
		t.eq(state.players[2].life, 8)
		H.place(state, 1, "Right", "EW012") -- Trinity Strike, Critical 1
		for _ = 1, 3 do
			H.attack(state, { "Right" }, "Player")
		end
		H.refused(state, 1, { type = "DeclareAttack", attackers = { "Right" }, target = "Player" })
		t.eq(state.players[2].life, 5)
	end)

	t.test("first Clasher makes only one attack on turn 1", function()
		local state = H.duel()
		H.toPhase(state, "Attack")
		state.players[2].field = {}
		H.place(state, 1, "Left", "EW006")
		H.place(state, 1, "Right", "EW008")
		H.attack(state, { "Left" }, "Player")
		local err = H.refused(state, 1, { type = "DeclareAttack", attackers = { "Right" }, target = "Player" })
		t.ok(string.find(err, "turn 1", 1, true), err)
		t.eq(Config.FirstPlayerTurnOneAttackLimit, 1)
	end)

	t.test("Pierce deals Critical to the Clasher when it destroys a monster", function()
		local state = attackPhase()
		H.place(state, 1, "Left", "EW008") -- Pierce, Power 4, Critical 1
		H.place(state, 2, "Center", "IC007") -- Defense 3
		H.attack(state, { "Left" }, "Center")
		t.eq(state.players[2].life, 9)
	end)

	t.test("Essence Ward discards an Essence instead of being destroyed", function()
		local state = attackPhase()
		H.place(state, 1, "Left", "EW011") -- Power 6
		local ward = H.place(state, 2, "Center", "IC009") -- Essence Ward, Defense 4
		M.Board.deckToEssence(state, 2, ward, 1)
		H.attack(state, { "Left" }, "Center")
		t.ok(state.players[2].field.Center == ward, "saved")
		t.eq(#ward.essence, 0)
		H.place(state, 1, "Right", "EW006")
		H.attack(state, { "Right" }, "Center")
		t.eq(state.players[2].field.Center, nil, "no Essence left")
	end)

	t.test("Bloodbond N: owner takes N damage when it is destroyed", function()
		local state = attackPhase()
		H.place(state, 2, "Left", "EW007") -- Bloodbond 1 (owned by Clasher 2 here)
		H.place(state, 1, "Left", "EW011")
		H.attack(state, { "Left" }, "Left")
		t.eq(state.players[2].life, 9)
	end)

	t.test("OnDestroy and OnAttack triggers resolve", function()
		local state = attackPhase()
		H.place(state, 2, "Left", "EW003") -- OnDestroy: 1 damage to its controller's opponent
		H.place(state, 1, "Left", "EW009") -- OnAttack: Power +1
		local life = state.players[1].life
		H.attack(state, { "Left" }, "Left")
		t.eq(state.players[1].life, life - 1)
	end)
end
