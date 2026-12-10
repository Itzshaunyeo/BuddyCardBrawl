--!nonstrict
-- Checks every card, Banner and starter deck so bad data is caught before a duel.
return function(t: any, M: any)
	local CardDatabase = M.CardDatabase
	local Effects = M.Effects
	local DeckRules = M.DeckRules

	local TRIGGERS = { OnCall = true, OnCast = true, OnAttack = true, OnDestroy = true, StartOfTurn = true, EndOfTurn = true }
	local TARGETS = {
		Self = true, Controller = true, Opponent = true, ChosenOpponentMonster = true, ChosenOwnMonster = true,
		AllOpponentMonsters = true, AllOwnMonsters = true, OpponentGear = true, Attackers = true, AttackTarget = true,
	}
	local RARITIES = { Common = true, Uncommon = true, Rare = true, UltraRare = true, SecretRare = true }
	local CHOICE_TRIGGERS = { OnCall = true, OnCast = true }

	t.test("realm sizes match the design (25 + 25 + 10)", function()
		local byRealm: { [string]: number } = {}
		for _, card in CardDatabase.all() do
			byRealm[card.realm] = (byRealm[card.realm] or 0) + 1
		end
		t.eq(byRealm.EmberWilds, 25)
		t.eq(byRealm.IronCitadel, 25)
		t.eq(byRealm.Generic, 10)
	end)

	t.test("every card has valid fields, ops, triggers and targets", function()
		for _, card in CardDatabase.all() do
			local where = card.id .. " " .. card.name
			t.ok(type(card.name) == "string" and #card.name > 0, where .. ": name")
			t.ok(RARITIES[card.rarity], where .. ": rarity")
			t.ok(type(card.cost) == "table", where .. ": cost")
			t.ok(type(card.series) == "string" and type(card.artId) == "string", where .. ": series/art")
			if card.type == "Monster" then
				t.ok(card.weight and card.weight >= 0 and card.weight <= 3, where .. ": weight")
				t.ok(card.power and card.defense and card.critical, where .. ": stats")
			elseif card.type == "Gear" then
				t.ok(card.power and card.critical, where .. ": Gear stats")
			elseif card.type == "Finisher" then
				t.ok(card.finisherCondition ~= nil, where .. ": Finisher condition")
			else
				t.eq(card.type, "Spell", where .. ": type")
			end
			for _, effect in card.effects or {} do
				t.ok(Effects.OPS[effect.op], where .. ": unknown op " .. tostring(effect.op))
				t.ok(TRIGGERS[effect.trigger], where .. ": unknown trigger " .. tostring(effect.trigger))
				t.ok(effect.target == nil or TARGETS[effect.target], where .. ": unknown target")
				if effect.target and Effects.CHOSEN_TARGETS[effect.target] then
					t.ok(CHOICE_TRIGGERS[effect.trigger], where .. ": chosen targets only work when played")
				end
				if card.type == "Spell" or card.type == "Finisher" then
					t.eq(effect.trigger, "OnCast", where .. ": spells use OnCast")
				end
			end
		end
	end)

	t.test("both starter decks are legal", function()
		for name, deck in M.StarterDecks do
			local ok, problems = DeckRules.validate(deck)
			t.ok(ok, name .. ": " .. table.concat(problems, " "))
		end
	end)
end
