--!nonstrict
-- Every Monster and Gear card has its own 3D model shape (Shared > Data > CardModels).
return function(t: any, M: any)
	local CardDatabase = M.CardDatabase
	local CardModels = M.CardModels

	t.test("every Monster and Gear card has a model with a known shape", function()
		for _, card in CardDatabase.all() do
			if card.type == "Monster" or card.type == "Gear" then
				local where = card.id .. " " .. card.name
				t.ok(CardModels.has(card.id), where .. ": missing from CardModels")
				local spec = CardModels.get(card.id, card.type)
				local shapes = if card.type == "Monster" then CardModels.MONSTER_SHAPES else CardModels.GEAR_SHAPES
				t.ok(shapes[spec.shape], where .. ": unknown shape " .. tostring(spec.shape))
			end
		end
	end)

	t.test("unknown cards fall back to a default model", function()
		t.eq(CardModels.get("NOPE", "Monster").shape, "Beast")
		t.eq(CardModels.get("NOPE", "Gear").shape, "Blade")
	end)
end
