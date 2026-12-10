--!strict
--[[
	CardDatabase (ModuleScript)
	Studio location: ReplicatedStorage > Shared > Data > CardDatabase

	Collects every card from the realm files into one lookup table and checks
	the data when it loads. To add a new realm, make a new ModuleScript in
	Data > Cards and add one line to SOURCES below.
]]

local Types = require("../Types")

local SOURCES: { { Types.CardDef } } = {
	require("./Cards/EmberWilds"),
	require("./Cards/IronCitadel"),
	require("./Cards/Generic"),
}

local CardDatabase = {}

local byId: { [string]: Types.CardDef } = {}
local ordered: { Types.CardDef } = {}

for _, list in SOURCES do
	for _, card: Types.CardDef in list do
		assert(byId[card.id] == nil, "Duplicate card id: " .. card.id)
		table.freeze(card :: any)
		byId[card.id] = card
		table.insert(ordered, card)
	end
end

-- Returns the card definition for an id, or nil if it does not exist.
function CardDatabase.get(id: string): Types.CardDef?
	return byId[id]
end

-- Same as get, but errors on a bad id. Use inside the rules engine.
function CardDatabase.expect(id: string): Types.CardDef
	local card = byId[id]
	assert(card, "Unknown card id: " .. tostring(id))
	return card
end

-- Every card, in file order.
function CardDatabase.all(): { Types.CardDef }
	return ordered
end

return table.freeze(CardDatabase)
