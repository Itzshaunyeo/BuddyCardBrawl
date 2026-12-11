--!nonstrict
-- Deck legality: 50 cards, max 4 copies, Banner Realm rules, Partner chosen.
return function(t: any, M: any)
	local DeckRules = M.DeckRules
	local base = M.StarterDecks.EmberWildsStarter

	local function copyDeck()
		return { name = base.name, banner = base.banner, partner = base.partner, cards = table.clone(base.cards) }
	end

	t.test("starter deck passes", function()
		local ok = DeckRules.validate(copyDeck())
		t.ok(ok)
	end)

	t.test("49 cards fails", function()
		local deck = copyDeck()
		deck.cards.EW003 -= 1
		local ok, problems = DeckRules.validate(deck)
		t.ok(not ok)
		t.ok(string.find(problems[1], "exactly 50", 1, true), problems[1])
	end)

	t.test("5 copies fails", function()
		local deck = copyDeck()
		deck.cards.EW003 = 5
		deck.cards.EW004 = nil
		local ok = DeckRules.validate(deck)
		t.ok(not ok)
	end)

	t.test("another Realm's card fails", function()
		local deck = copyDeck()
		deck.cards.EW003 -= 1
		deck.cards.IC003 = 1
		local ok, problems = DeckRules.validate(deck)
		t.ok(not ok)
		t.ok(string.find(table.concat(problems), "not allowed", 1, true))
	end)

	t.test("Partner must be a monster in the deck", function()
		local deck = copyDeck()
		deck.partner = "EW015" -- a spell
		t.ok(not (DeckRules.validate(deck)))
		deck.partner = "EW013" -- a monster that is not in the deck
		deck.cards.EW013 = nil
		deck.cards.EW003 += 0
		local ok, problems = DeckRules.validate(deck)
		t.ok(not ok)
		t.ok(string.find(table.concat(problems, " "), "must be in the deck", 1, true))
	end)

	t.test("unknown card ids and bad counts fail", function()
		local deck = copyDeck()
		deck.cards.NOPE = 1
		t.ok(not (DeckRules.validate(deck)))
		deck = copyDeck()
		deck.cards.EW003 = 1.5 :: any
		t.ok(not (DeckRules.validate(deck)))
	end)

	t.test("ownership check limits copies", function()
		local owned = table.clone(base.cards)
		t.ok((DeckRules.validate(copyDeck(), owned)))
		owned.EW001 = 1
		t.ok(not (DeckRules.validate(copyDeck(), owned)))
	end)
end
