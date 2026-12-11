--!strict
--[[
	Banners (ModuleScript)
	Studio location: ReplicatedStorage > Shared > Data > Banners

	Every Banner a Clasher can fly, keyed by banner id. A Banner sets which
	realm's cards a deck may use (plus Generic cards) and can change the
	starting Life and Charge.
]]

local Types = require("../Types")

local Banners: { [string]: Types.BannerDef } = {
	EmberWildsBanner = {
		id = "EmberWildsBanner",
		name = "Ember Wilds Banner",
		realm = "EmberWilds",
		startingLife = 10,
		startingCharge = 2,
	},
	IronCitadelBanner = {
		id = "IronCitadelBanner",
		name = "Iron Citadel Banner",
		realm = "IronCitadel",
		startingLife = 10,
		startingCharge = 2,
	},
}

return Banners
