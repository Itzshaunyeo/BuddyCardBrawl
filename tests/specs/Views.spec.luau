--!nonstrict
-- What each viewer is allowed to see.
return function(t: any, M: any)
	local Views = M.Views
	local H = require("./Helpers").new(M)

	t.test("a Clasher sees their own hand, only counts for the opponent", function()
		local state = H.duel()
		local view = Views.forViewer(state, 1)
		t.eq(#view.players[1].hand, #state.players[1].hand)
		t.eq(view.players[2].hand, nil)
		t.eq(view.players[2].handCount, #state.players[2].hand)
		t.eq(view.players[1].deckCount, #state.players[1].deck)
	end)

	t.test("spectators see no hands", function()
		local state = H.duel()
		local view = Views.forViewer(state, nil)
		t.eq(view.players[1].hand, nil)
		t.eq(view.players[2].hand, nil)
	end)

	t.test("no deck order, Charge cards or seed leak", function()
		local state = H.duel()
		local view = Views.forViewer(state, 1)
		local function scan(value: any, path: string)
			if type(value) ~= "table" then
				return
			end
			for k, v in value do
				t.ok(k ~= "deck" and k ~= "charge" and k ~= "rngState" and k ~= "log", "leaked " .. path .. "." .. tostring(k))
				scan(v, path .. "." .. tostring(k))
			end
		end
		scan(view, "view")
		-- No uid from any deck appears anywhere in the view.
		local deckUids = {}
		for _, player in state.players do
			for _, card in player.deck do
				deckUids[card.uid] = true
			end
		end
		local function noDeckUids(value: any)
			if type(value) == "table" then
				for _, v in value do
					noDeckUids(v)
				end
			elseif type(value) == "string" then
				t.ok(not deckUids[value], "a deck card's uid leaked")
			end
		end
		noDeckUids(view)
	end)
end
