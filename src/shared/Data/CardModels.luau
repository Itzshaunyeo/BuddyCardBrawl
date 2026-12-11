--!strict
--[[
	CardModels (ModuleScript)
	Studio location: ReplicatedStorage > Shared > Data > CardModels

	Which placeholder 3D model each Monster and Gear card uses in the arena.
	The models themselves are built from parts by
	ServerScriptService > Server > Arena > ModelFactory.

	Monster shapes: Drake (winged), Beast (four legs), Reptile (long and low with
	a tail), Knight (armoured figure), Golem (big and blocky), Drone (floats).
	Gear shapes: Blade, Spear, Claws, Shield, Cannon, Bat.

	`horn` adds a horn, `heads` adds extra heads. Size comes from the card's
	Weight, colour from its realm. When real models are made later, give each
	card a model here instead.
]]

export type ModelSpec = {
	shape: string,
	horn: boolean?,
	heads: number?,
}

local MONSTER_SHAPES = table.freeze({
	Drake = true,
	Beast = true,
	Reptile = true,
	Knight = true,
	Golem = true,
	Drone = true,
})

local GEAR_SHAPES = table.freeze({
	Blade = true,
	Spear = true,
	Claws = true,
	Shield = true,
	Cannon = true,
	Bat = true,
})

local byCard: { [string]: ModelSpec } = {
	-- Ember Wilds monsters
	EW001 = { shape = "Drake" }, -- Cinderfang
	EW002 = { shape = "Drake" }, -- Pyreclaw Wyvern
	EW003 = { shape = "Beast" }, -- Ember Pup
	EW004 = { shape = "Reptile" }, -- Spark Salamander
	EW005 = { shape = "Beast" }, -- Ashtail Fox
	EW006 = { shape = "Drake" }, -- Flamewing Hatchling
	EW007 = { shape = "Beast" }, -- Magma Hound
	EW008 = { shape = "Reptile" }, -- Kindle Raptor
	EW009 = { shape = "Beast", horn = true }, -- Scorchhorn Rhino
	EW010 = { shape = "Reptile" }, -- Blaze Lizard Scout
	EW011 = { shape = "Reptile", horn = true }, -- Searing Basilisk
	EW012 = { shape = "Beast", heads = 3 }, -- Triflame Chimera
	EW013 = { shape = "Drake", horn = true }, -- Volcanic Tyrant Wyrm
	EW014 = { shape = "Golem" }, -- Inferno Colossus
	-- Ember Wilds Gear
	EW021 = { shape = "Claws" }, -- Flamebrand Claws
	EW022 = { shape = "Spear" }, -- Dragonbone Spear
	EW023 = { shape = "Blade" }, -- Blazing Talon Blade

	-- Iron Citadel monsters
	IC001 = { shape = "Golem" }, -- Bulwark Prime
	IC002 = { shape = "Knight" }, -- Rivet Squire
	IC003 = { shape = "Drone" }, -- Cog Sentry
	IC004 = { shape = "Drone" }, -- Gearling Drone
	IC005 = { shape = "Knight" }, -- Shieldbearer Knight
	IC006 = { shape = "Knight" }, -- Steamhelm Guard
	IC007 = { shape = "Knight", horn = true }, -- Lancer Unit Mk-I
	IC008 = { shape = "Golem" }, -- Scrapper Bot
	IC009 = { shape = "Knight" }, -- Aegis Warden
	IC010 = { shape = "Knight" }, -- Bastion Engineer
	IC011 = { shape = "Knight", horn = true }, -- Ironclad Paladin
	IC012 = { shape = "Golem", horn = true }, -- Siegebreaker Mech
	IC013 = { shape = "Golem" }, -- Citadel Titan Mk-IX
	IC014 = { shape = "Knight", horn = true }, -- Grand Marshal Valora
	-- Iron Citadel Gear
	IC021 = { shape = "Spear" }, -- Rampart Halberd
	IC022 = { shape = "Shield" }, -- Tower Shield Lance
	IC023 = { shape = "Blade" }, -- Arc Reactor Greatsword
	IC024 = { shape = "Cannon" }, -- Judgment Cannon

	-- Generic
	GN008 = { shape = "Beast" }, -- Neon Alley Cat
	GN009 = { shape = "Drone" }, -- Arcadia Patrol Bot
	GN010 = { shape = "Bat" }, -- Practice Bat
}

local CardModels = {}

CardModels.MONSTER_SHAPES = MONSTER_SHAPES
CardModels.GEAR_SHAPES = GEAR_SHAPES

-- The model for a card, with a safe default so a new card never breaks the arena.
function CardModels.get(cardId: string, cardType: string?): ModelSpec
	local spec = byCard[cardId]
	if spec then
		return spec
	end
	return { shape = if cardType == "Gear" then "Blade" else "Beast" }
end

-- True when the card has its own entry (the tests use this).
function CardModels.has(cardId: string): boolean
	return byCard[cardId] ~= nil
end

return table.freeze(CardModels)
