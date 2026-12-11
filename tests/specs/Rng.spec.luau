--!nonstrict
-- Tests for the seeded random generator and the shuffle.
return function(t: any, M: any)
	local Rng = M.Rng

	t.test("same seed gives the same numbers", function()
		local a, b = Rng.seed(99), Rng.seed(99)
		for _ = 1, 50 do
			local x, y
			a, x = Rng.int(a, 1, 1000)
			b, y = Rng.int(b, 1, 1000)
			t.eq(x, y)
		end
	end)

	t.test("int stays inside its range, both ends included", function()
		local s = Rng.seed(5)
		local seenLo, seenHi = false, false
		for _ = 1, 2000 do
			local v
			s, v = Rng.int(s, 1, 4)
			t.ok(v >= 1 and v <= 4, "out of range: " .. v)
			seenLo = seenLo or v == 1
			seenHi = seenHi or v == 4
		end
		t.ok(seenLo and seenHi, "both ends should appear")
	end)

	t.test("shuffle is uniform (chi-square over 24 orders of 4 cards)", function()
		local s = Rng.seed(2024)
		local counts: { [string]: number } = {}
		local runs = 24000
		for _ = 1, runs do
			local deck = { "a", "b", "c", "d" }
			s = Rng.shuffle(s, deck)
			local key = table.concat(deck)
			counts[key] = (counts[key] or 0) + 1
		end
		local orders, chi = 0, 0
		for _, n in counts do
			orders += 1
			chi += (n - 1000) ^ 2 / 1000
		end
		t.eq(orders, 24, "every order should appear")
		t.ok(chi < 41.6, "chi-square too high: " .. chi)
	end)
end
