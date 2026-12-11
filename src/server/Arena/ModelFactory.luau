--!strict
--[[
	ModelFactory (ModuleScript)
	Studio location: ServerScriptService > Server > Arena > ModelFactory

	Builds the placeholder 3D models out of plain parts:
	  - a monster for each Monster card (shape from Shared > Data > CardModels)
	  - a weapon or shield for each Gear card
	  - the robot body of the Rival Bot

	Every model:
	  - has an invisible PrimaryPart called "Root" at its feet, so PivotTo puts
	    the model's feet on the spot you give it
	  - faces its front along the Root's LookVector (towards the opponent)
	  - is anchored and does not collide, so nothing can knock it over

	To swap in a real model later, return it from `monster` or `gear` instead,
	with the same Root part at its feet.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CardModels = require(Shared:WaitForChild("Data"):WaitForChild("CardModels")) :: any

local ModelFactory = {}

type Palette = { main: Color3, trim: Color3, glow: Color3 }

local PALETTES: { [string]: Palette } = {
	EmberWilds = { main = Color3.fromRGB(196, 78, 42), trim = Color3.fromRGB(255, 172, 64), glow = Color3.fromRGB(255, 236, 120) },
	IronCitadel = { main = Color3.fromRGB(112, 126, 150), trim = Color3.fromRGB(58, 96, 164), glow = Color3.fromRGB(90, 230, 255) },
	Generic = { main = Color3.fromRGB(122, 92, 172), trim = Color3.fromRGB(235, 235, 250), glow = Color3.fromRGB(255, 110, 200) },
}

-- Model size by Weight: even small monsters are bigger than a Clasher, and
-- Weight 3 towers over the arena.
local SCALE_BY_WEIGHT = { [0] = 1.1, [1] = 1.5, [2] = 2, [3] = 2.6 }

function ModelFactory.palette(realm: string?): Palette
	return PALETTES[realm or "Generic"] or PALETTES.Generic
end

-- Helpers ------------------------------------------------------------------------------------

local function newModel(name: string): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(1, 1, 1)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.CFrame = CFrame.new()
	root.Parent = model
	model.PrimaryPart = root
	return model, root
end

-- Adds one part. `at` is relative to the model's feet (the Root), front is -Z.
local function block(
	model: Model,
	name: string,
	size: Vector3,
	at: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local function glowEyes(model: Model, headAt: CFrame, headSize: Vector3, color: Color3)
	local eye = Vector3.new(headSize.X * 0.18, headSize.Y * 0.18, 0.2)
	local front = -headSize.Z / 2 - 0.05
	for _, side in { -1, 1 } do
		block(model, "Eye", eye, headAt * CFrame.new(side * headSize.X * 0.25, headSize.Y * 0.12, front), color, Enum.Material.Neon)
	end
end

local function addHorn(model: Model, at: CFrame, length: number, color: Color3)
	local horn = Instance.new("WedgePart")
	horn.Name = "Horn"
	horn.Size = Vector3.new(0.6, length, length * 0.6)
	horn.CFrame = at
	horn.Color = color
	horn.Material = Enum.Material.SmoothPlastic
	horn.Anchored = true
	horn.CanCollide = false
	horn.CanTouch = false
	horn.Parent = model
end

-- Monster shapes ---------------------------------------------------------------------------------

local function beast(model: Model, c: Palette, horn: boolean, heads: number)
	block(model, "Body", Vector3.new(3.2, 3, 6), CFrame.new(0, 3.6, 0), c.main)
	for _, x in { -1.1, 1.1 } do
		for _, z in { -2.1, 2.1 } do
			block(model, "Leg", Vector3.new(1, 2.4, 1), CFrame.new(x, 1.2, z), c.main)
			block(model, "Paw", Vector3.new(1.2, 0.5, 1.4), CFrame.new(x, 0.25, z - 0.15), c.trim)
		end
	end
	local headSize = Vector3.new(2.4, 2.3, 2.4)
	local count = math.clamp(heads, 1, 3)
	for i = 1, count do
		local x = if count == 1 then 0 else (i - (count + 1) / 2) * 2.2
		local headAt = CFrame.new(x, 5.2, -3.6)
		block(model, "Head", headSize, headAt, c.main)
		block(model, "Snout", Vector3.new(1.4, 1, 1.2), headAt * CFrame.new(0, -0.5, -1.6), c.trim)
		glowEyes(model, headAt, headSize, c.glow)
		for _, side in { -1, 1 } do
			addHorn(model, headAt * CFrame.new(side * 0.8, 1.6, 0.3), 1.2, c.main)
		end
		if horn then
			addHorn(model, headAt * CFrame.new(0, 0.2, -2.6) * CFrame.Angles(math.rad(-60), 0, 0), 2, c.trim)
		end
	end
	block(model, "Tail", Vector3.new(0.7, 0.7, 3.4), CFrame.new(0, 4.6, 3.8) * CFrame.Angles(math.rad(30), 0, 0), c.trim)
	block(model, "TailTip", Vector3.new(0.9, 0.9, 0.9), CFrame.new(0, 5.6, 5.3), c.glow, Enum.Material.Neon)
end

local function reptile(model: Model, c: Palette, horn: boolean)
	block(model, "Body", Vector3.new(2.6, 2, 6.5), CFrame.new(0, 2.2, 0), c.main)
	for _, x in { -1.6, 1.6 } do
		for _, z in { -2, 2 } do
			block(model, "Leg", Vector3.new(0.9, 1.4, 0.9), CFrame.new(x, 0.9, z) * CFrame.Angles(0, 0, math.rad(x > 0 and -20 or 20)), c.main)
		end
	end
	local headSize = Vector3.new(2, 1.6, 3)
	local headAt = CFrame.new(0, 2.9, -4.6)
	block(model, "Head", headSize, headAt, c.main)
	block(model, "Jaw", Vector3.new(1.8, 0.5, 2.4), headAt * CFrame.new(0, -0.9, -0.2), c.trim)
	glowEyes(model, headAt * CFrame.new(0, 0.3, 0), headSize, c.glow)
	if horn then
		addHorn(model, headAt * CFrame.new(0, 1.2, 0.6), 1.6, c.trim)
	end
	block(model, "Tail1", Vector3.new(1.6, 1.4, 3.5), CFrame.new(0, 2, 4.8), c.main)
	block(model, "Tail2", Vector3.new(0.9, 0.8, 3), CFrame.new(0, 1.7, 7.8), c.trim)
	for i = 1, 4 do
		addHorn(model, CFrame.new(0, 3.5, -2.4 + i * 1.3), 0.9, c.trim)
	end
end

local function drake(model: Model, c: Palette, horn: boolean)
	block(model, "Body", Vector3.new(3.4, 3.6, 4.6), CFrame.new(0, 5, 0.4), c.main)
	block(model, "Belly", Vector3.new(2.6, 2.8, 0.4), CFrame.new(0, 4.8, -1.9), c.trim)
	for _, x in { -1.2, 1.2 } do
		block(model, "Leg", Vector3.new(1.2, 3.4, 1.4), CFrame.new(x, 1.7, 0.8), c.main)
		block(model, "Foot", Vector3.new(1.4, 0.6, 2), CFrame.new(x, 0.3, 0.3), c.trim)
	end
	block(model, "Neck", Vector3.new(1.5, 3, 1.5), CFrame.new(0, 7.6, -1.6) * CFrame.Angles(math.rad(-25), 0, 0), c.main)
	local headSize = Vector3.new(2.3, 2, 3)
	local headAt = CFrame.new(0, 9.3, -2.8)
	block(model, "Head", headSize, headAt, c.main)
	block(model, "Snout", Vector3.new(1.6, 1.1, 1.6), headAt * CFrame.new(0, -0.4, -2), c.trim)
	glowEyes(model, headAt * CFrame.new(0, 0.2, 0), headSize, c.glow)
	for _, side in { -1, 1 } do
		addHorn(model, headAt * CFrame.new(side * 0.7, 1.5, 1) * CFrame.Angles(math.rad(35), 0, 0), if horn then 2.6 else 1.4, c.trim)
		local wing = CFrame.new(side * 4.2, 7.2, 1) * CFrame.Angles(0, 0, math.rad(side * 22))
		block(model, "WingBone", Vector3.new(6, 0.5, 0.5), wing * CFrame.new(0, 0.4, -1.6), c.main)
		block(model, "Wing", Vector3.new(6, 0.25, 3.6), wing, c.trim)
	end
	block(model, "Tail", Vector3.new(1, 1, 4.5), CFrame.new(0, 3.4, 4.6) * CFrame.Angles(math.rad(25), 0, 0), c.main)
	block(model, "TailFlame", Vector3.new(1.2, 1.2, 1.2), CFrame.new(0, 2.4, 6.8), c.glow, Enum.Material.Neon)
end

local function knight(model: Model, c: Palette, horn: boolean)
	for _, x in { -0.8, 0.8 } do
		block(model, "Leg", Vector3.new(1.2, 3.4, 1.3), CFrame.new(x, 1.7, 0), c.main, Enum.Material.Metal)
	end
	block(model, "Torso", Vector3.new(3.4, 3.4, 1.9), CFrame.new(0, 5.1, 0), c.main, Enum.Material.Metal)
	block(model, "Chest", Vector3.new(1.2, 1.2, 0.3), CFrame.new(0, 5.6, -1), c.glow, Enum.Material.Neon)
	block(model, "Belt", Vector3.new(3.5, 0.5, 2), CFrame.new(0, 3.6, 0), c.trim)
	local headSize = Vector3.new(1.9, 1.9, 1.9)
	local headAt = CFrame.new(0, 7.8, 0)
	block(model, "Helmet", headSize, headAt, c.main, Enum.Material.Metal)
	block(model, "Visor", Vector3.new(1.5, 0.35, 0.2), headAt * CFrame.new(0, 0.15, -1), c.glow, Enum.Material.Neon)
	if horn then
		block(model, "Crest", Vector3.new(0.3, 1.2, 2.4), headAt * CFrame.new(0, 1.4, 0.2), c.trim)
	end
	for _, side in { -1, 1 } do
		block(model, "Shoulder", Vector3.new(1.6, 0.8, 2), CFrame.new(side * 2.3, 6.7, 0), c.trim, Enum.Material.Metal)
		block(model, "Arm", Vector3.new(1, 3.2, 1), CFrame.new(side * 2.3, 5, 0), c.main, Enum.Material.Metal)
	end
	block(model, "Shield", Vector3.new(0.4, 3.6, 2.8), CFrame.new(-3, 5, -0.6), c.trim, Enum.Material.Metal)
	block(model, "Weapon", Vector3.new(0.4, 5.5, 0.7), CFrame.new(3, 5.6, -0.9) * CFrame.Angles(math.rad(-15), 0, 0), c.glow, Enum.Material.Neon)
end

local function golem(model: Model, c: Palette, horn: boolean)
	for _, x in { -1.5, 1.5 } do
		block(model, "Leg", Vector3.new(2.2, 4, 2.4), CFrame.new(x, 2, 0), c.main, Enum.Material.Slate)
	end
	block(model, "Torso", Vector3.new(6, 5, 4), CFrame.new(0, 6.5, 0), c.main, Enum.Material.Slate)
	block(model, "Core", Vector3.new(1.8, 1.8, 0.4), CFrame.new(0, 7, -2.05), c.glow, Enum.Material.Neon)
	local headSize = Vector3.new(2.6, 2.2, 2.4)
	local headAt = CFrame.new(0, 10, -0.4)
	block(model, "Head", headSize, headAt, c.trim, Enum.Material.Slate)
	glowEyes(model, headAt, headSize, c.glow)
	if horn then
		for _, side in { -1, 1 } do
			addHorn(model, headAt * CFrame.new(side * 1.2, 1.6, 0), 1.8, c.trim)
		end
	end
	for _, side in { -1, 1 } do
		block(model, "Shoulder", Vector3.new(2.6, 1.6, 3), CFrame.new(side * 4, 8.6, 0), c.trim, Enum.Material.Slate)
		block(model, "Arm", Vector3.new(2, 5, 2), CFrame.new(side * 4.1, 5.8, 0), c.main, Enum.Material.Slate)
		block(model, "Fist", Vector3.new(2.6, 2, 2.6), CFrame.new(side * 4.1, 2.6, -0.3), c.trim, Enum.Material.Slate)
	end
end

local function drone(model: Model, c: Palette, horn: boolean)
	block(model, "Hull", Vector3.new(4, 4, 4), CFrame.new(0, 6, 0), c.main, Enum.Material.Metal, Enum.PartType.Ball)
	block(model, "Eye", Vector3.new(1.6, 1.6, 1.6), CFrame.new(0, 6.2, -1.6), c.glow, Enum.Material.Neon, Enum.PartType.Ball)
	block(model, "Ring", Vector3.new(0.4, 6.5, 6.5), CFrame.new(0, 6, 0) * CFrame.Angles(0, 0, math.rad(90)), c.trim, Enum.Material.Metal, Enum.PartType.Cylinder)
	block(model, "Antenna", Vector3.new(0.2, 2, 0.2), CFrame.new(0, 8.8, 0.4), c.trim)
	block(model, "AntennaTip", Vector3.new(0.6, 0.6, 0.6), CFrame.new(0, 9.9, 0.4), c.glow, Enum.Material.Neon, Enum.PartType.Ball)
	block(model, "Thruster", Vector3.new(0.8, 1.2, 1.2), CFrame.new(0, 3.7, 0) * CFrame.Angles(0, 0, math.rad(90)), c.glow, Enum.Material.Neon, Enum.PartType.Cylinder)
	if horn then
		addHorn(model, CFrame.new(0, 7, -2.2) * CFrame.Angles(math.rad(-90), 0, 0), 1.6, c.trim)
	end
	-- A soft shadow pad under the floating body, so it reads as "hovering here".
	local pad = block(model, "HoverGlow", Vector3.new(0.2, 3, 3), CFrame.new(0, 0.15, 0) * CFrame.Angles(0, 0, math.rad(90)), c.glow, Enum.Material.Neon, Enum.PartType.Cylinder)
	pad.Transparency = 0.5
end

local MONSTER_BUILDERS: { [string]: (Model, Palette, boolean, number) -> () } = {
	Beast = beast,
	Reptile = function(m, c, horn, _)
		reptile(m, c, horn)
	end,
	Drake = function(m, c, horn, _)
		drake(m, c, horn)
	end,
	Knight = function(m, c, horn, _)
		knight(m, c, horn)
	end,
	Golem = function(m, c, horn, _)
		golem(m, c, horn)
	end,
	Drone = function(m, c, horn, _)
		drone(m, c, horn)
	end,
}

-- Gear shapes (built standing up, about 6 studs tall) --------------------------------------------

local function blade(model: Model, c: Palette)
	block(model, "Grip", Vector3.new(0.5, 1.6, 0.5), CFrame.new(0, 0.8, 0), c.main)
	block(model, "Guard", Vector3.new(2.4, 0.4, 0.7), CFrame.new(0, 1.8, 0), c.trim, Enum.Material.Metal)
	block(model, "Blade", Vector3.new(0.9, 5, 0.25), CFrame.new(0, 4.5, 0), c.glow, Enum.Material.Neon)
end

local function spear(model: Model, c: Palette)
	block(model, "Shaft", Vector3.new(0.4, 7.5, 0.4), CFrame.new(0, 3.75, 0), c.main, Enum.Material.Wood)
	block(model, "Collar", Vector3.new(0.7, 0.5, 0.7), CFrame.new(0, 7.4, 0), c.trim, Enum.Material.Metal)
	addHorn(model, CFrame.new(0, 8.6, 0), 2, c.glow)
end

local function claws(model: Model, c: Palette)
	block(model, "Gauntlet", Vector3.new(1.8, 2, 1.4), CFrame.new(0, 1, 0), c.main, Enum.Material.Metal)
	for i = -1, 1 do
		block(model, "Claw", Vector3.new(0.3, 3, 0.3), CFrame.new(i * 0.6, 3.2, -0.2) * CFrame.Angles(math.rad(-15), 0, math.rad(-i * 10)), c.glow, Enum.Material.Neon)
	end
end

local function shield(model: Model, c: Palette)
	block(model, "Face", Vector3.new(3.6, 5, 0.5), CFrame.new(0, 3, 0), c.main, Enum.Material.Metal)
	block(model, "Rim", Vector3.new(4, 5.4, 0.3), CFrame.new(0, 3, 0.2), c.trim, Enum.Material.Metal)
	block(model, "Emblem", Vector3.new(1.4, 1.4, 0.2), CFrame.new(0, 3.3, -0.3) * CFrame.Angles(0, 0, math.rad(45)), c.glow, Enum.Material.Neon)
	block(model, "Lance", Vector3.new(0.4, 7, 0.4), CFrame.new(1.6, 4, -0.6), c.trim, Enum.Material.Metal)
end

local function cannon(model: Model, c: Palette)
	block(model, "Breech", Vector3.new(2.2, 2.2, 2.2), CFrame.new(0, 1.1, 0), c.main, Enum.Material.Metal)
	block(model, "Barrel", Vector3.new(4.5, 1.4, 1.4), CFrame.new(0, 3.8, 0) * CFrame.Angles(0, 0, math.rad(90)), c.trim, Enum.Material.Metal, Enum.PartType.Cylinder)
	block(model, "Muzzle", Vector3.new(0.4, 1.7, 1.7), CFrame.new(0, 6.1, 0) * CFrame.Angles(0, 0, math.rad(90)), c.glow, Enum.Material.Neon, Enum.PartType.Cylinder)
end

local function bat(model: Model, c: Palette)
	block(model, "Handle", Vector3.new(2.4, 0.5, 0.5), CFrame.new(0, 1.2, 0) * CFrame.Angles(0, 0, math.rad(90)), c.trim, Enum.Material.Wood, Enum.PartType.Cylinder)
	block(model, "Barrel", Vector3.new(3.8, 1, 1), CFrame.new(0, 4.2, 0) * CFrame.Angles(0, 0, math.rad(90)), c.main, Enum.Material.Wood, Enum.PartType.Cylinder)
	block(model, "Tape", Vector3.new(0.3, 1.05, 1.05), CFrame.new(0, 3, 0) * CFrame.Angles(0, 0, math.rad(90)), c.glow, Enum.Material.Neon, Enum.PartType.Cylinder)
end

local GEAR_BUILDERS: { [string]: (Model, Palette) -> () } = {
	Blade = blade,
	Spear = spear,
	Claws = claws,
	Shield = shield,
	Cannon = cannon,
	Bat = bat,
}

-- Public -----------------------------------------------------------------------------------------

-- Height of the model's top above its feet, used to place name tags.
function ModelFactory.height(model: Model): number
	local cf, size = model:GetBoundingBox()
	local root = model.PrimaryPart
	local base = if root then root.Position.Y else cf.Position.Y - size.Y / 2
	return (cf.Position.Y + size.Y / 2) - base
end

function ModelFactory.monster(def: any): Model
	local spec = CardModels.get(def.id, "Monster")
	local model = newModel(def.name)
	local build: (Model, Palette, boolean, number) -> () = MONSTER_BUILDERS[spec.shape] or beast
	build(model, ModelFactory.palette(def.realm), spec.horn == true, spec.heads or 1)
	local scale = SCALE_BY_WEIGHT[def.weight or 1] or 1
	if scale ~= 1 then
		model:ScaleTo(scale)
	end
	return model
end

function ModelFactory.gear(def: any): Model
	local spec = CardModels.get(def.id, "Gear")
	local model = newModel(def.name)
	local build: (Model, Palette) -> () = GEAR_BUILDERS[spec.shape] or blade
	build(model, ModelFactory.palette(def.realm))
	return model
end

-- The Rival Bot's body: a robot Clasher about as tall as a player avatar.
function ModelFactory.robotClasher(realm: string?): Model
	local c = ModelFactory.palette(realm)
	local model = newModel("RivalBot")
	local metal = Color3.fromRGB(70, 74, 88)
	for _, x in { -0.55, 0.55 } do
		block(model, "Leg", Vector3.new(0.9, 2.2, 0.9), CFrame.new(x, 1.1, 0), metal, Enum.Material.Metal)
	end
	block(model, "Torso", Vector3.new(2.2, 2.2, 1.2), CFrame.new(0, 3.3, 0), c.main, Enum.Material.Metal)
	block(model, "Core", Vector3.new(0.7, 0.7, 0.2), CFrame.new(0, 3.5, -0.65), c.glow, Enum.Material.Neon)
	for _, side in { -1, 1 } do
		block(model, "Arm", Vector3.new(0.7, 2.1, 0.7), CFrame.new(side * 1.5, 3.2, 0), metal, Enum.Material.Metal)
	end
	local headSize = Vector3.new(1.5, 1.3, 1.3)
	local headAt = CFrame.new(0, 5.1, 0)
	block(model, "Head", headSize, headAt, c.trim, Enum.Material.Metal)
	block(model, "Visor", Vector3.new(1.2, 0.35, 0.15), headAt * CFrame.new(0, 0.1, -0.7), c.glow, Enum.Material.Neon)
	block(model, "Antenna", Vector3.new(0.15, 0.9, 0.15), headAt * CFrame.new(0.45, 1.05, 0), metal)
	block(model, "Cape", Vector3.new(2.2, 3.2, 0.15), CFrame.new(0, 3, 0.75) * CFrame.Angles(math.rad(8), 0, 0), c.trim, Enum.Material.Fabric)
	return model
end

return ModelFactory
