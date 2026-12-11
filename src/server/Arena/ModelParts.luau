--!strict
--[[
	ModelParts (ModuleScript)
	Studio location: ServerScriptService > Server > Arena > ModelParts

	The building blocks every 3D model is made from: colour palettes for each
	realm, and small helpers that add one part (a block, a ball, a wedge, a
	limb between two points, a glowing eye, a claw, a flame...).

	Coordinates are relative to the model's feet. The model's front faces -Z.
	Used by Monsters (the monster designs) and ModelFactory (Gear and the
	Rival Bot).
]]

local ModelParts = {}

export type Palette = {
	realm: string,
	main: Color3,
	dark: Color3,
	trim: Color3,
	belly: Color3,
	glow: Color3,
	bone: Color3,
}

local PALETTES: { [string]: Palette } = {
	EmberWilds = {
		realm = "EmberWilds",
		main = Color3.fromRGB(190, 64, 36),
		dark = Color3.fromRGB(92, 30, 24),
		trim = Color3.fromRGB(255, 150, 50),
		belly = Color3.fromRGB(255, 196, 120),
		glow = Color3.fromRGB(255, 226, 110),
		bone = Color3.fromRGB(245, 232, 205),
	},
	IronCitadel = {
		realm = "IronCitadel",
		main = Color3.fromRGB(120, 132, 154),
		dark = Color3.fromRGB(52, 58, 72),
		trim = Color3.fromRGB(60, 100, 176),
		belly = Color3.fromRGB(200, 170, 90),
		glow = Color3.fromRGB(100, 232, 255),
		bone = Color3.fromRGB(220, 224, 232),
	},
	Generic = {
		realm = "Generic",
		main = Color3.fromRGB(126, 92, 178),
		dark = Color3.fromRGB(50, 38, 74),
		trim = Color3.fromRGB(236, 236, 250),
		belly = Color3.fromRGB(255, 200, 236),
		glow = Color3.fromRGB(255, 110, 200),
		bone = Color3.fromRGB(250, 246, 255),
	},
}

-- Model size by Weight: even small monsters are bigger than a Clasher, and
-- Weight 3 towers over the arena.
local SCALE_BY_WEIGHT = { [0] = 1.1, [1] = 1.5, [2] = 2, [3] = 2.6 }

local SMOOTH = Enum.Material.SmoothPlastic
local METAL = Enum.Material.Metal
local NEON = Enum.Material.Neon


-- Helpers ------------------------------------------------------------------------------------------

local V = Vector3.new
local CF = CFrame.new
local function ang(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local function newModel(name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = V(1, 1, 1)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.CFrame = CFrame.new()
	root.Parent = model
	model.PrimaryPart = root
	return model
end

-- One part. `at` is relative to the model's feet (the Root); the front is -Z.
local function P(m: Model, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = at
	p.Color = color
	p.Material = material or SMOOTH
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = m
	return p
end

local function ball(m: Model, name: string, d: number, at: Vector3, color: Color3, material: Enum.Material?): Part
	return P(m, name, V(d, d, d), CF(at), color, material, Enum.PartType.Ball)
end

-- A wedge: the sloped face runs from the top back edge to the bottom front edge.
local function W(m: Model, name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Size = size
	w.CFrame = at
	w.Color = color
	w.Material = material or SMOOTH
	w.Anchored = true
	w.CanCollide = false
	w.CanTouch = false
	w.Parent = m
	return w
end

-- A block stretched from point a to point b (a bone, a neck piece, a horn).
local function limb(m: Model, name: string, a: Vector3, b: Vector3, width: number, height: number, color: Color3, material: Enum.Material?): Part
	local mid = (a + b) / 2
	local dir = b - a
	local up = if math.abs(dir.Unit.Y) > 0.98 then V(0, 0, 1) else V(0, 1, 0)
	return P(m, name, V(width, height, dir.Magnitude), CFrame.lookAt(mid, b, up), color, material)
end

-- A chain of limbs through a list of points, getting thinner towards the end.
local function chain(m: Model, name: string, points: { Vector3 }, startWidth: number, endWidth: number, color: Color3, material: Enum.Material?): { Part }
	local parts = {}
	local count = #points - 1
	for i = 1, count do
		local t = if count > 1 then (i - 1) / (count - 1) else 0
		local w = startWidth + (endWidth - startWidth) * t
		table.insert(parts, limb(m, name, points[i], points[i + 1], w, w, color, material))
	end
	return parts
end

-- A flat diamond (a square turned 45 degrees), for gems, crests and blade tips.
local function diamond(m: Model, name: string, size: number, thickness: number, at: CFrame, color: Color3, material: Enum.Material?): Part
	return P(m, name, V(size, size, thickness), at * ang(0, 0, 45), color, material)
end

local function glow(part: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = part
end

-- The realm's particle effect on a part (embers, sparks or sparkles).
local function aura(part: BasePart, c: Palette, rate: number)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Aura"
	e.LightEmission = 1
	if c.realm == "EmberWilds" then
		e.Color = ColorSequence.new(Color3.fromRGB(255, 220, 110), Color3.fromRGB(255, 80, 30))
		e.Size = NumberSequence.new(0.35, 0)
		e.Lifetime = NumberRange.new(1, 1.8)
		e.Speed = NumberRange.new(2, 4)
		e.SpreadAngle = Vector2.new(40, 40)
		e.Acceleration = V(0, 3, 0)
		e.Rate = rate
	elseif c.realm == "IronCitadel" then
		e.Color = ColorSequence.new(Color3.fromRGB(200, 250, 255), c.glow)
		e.Size = NumberSequence.new(0.18, 0)
		e.Lifetime = NumberRange.new(0.25, 0.5)
		e.Speed = NumberRange.new(6, 10)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Acceleration = V(0, -20, 0)
		e.Rate = rate * 0.6
	else
		e.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), c.glow)
		e.Size = NumberSequence.new(0.3, 0)
		e.Lifetime = NumberRange.new(0.8, 1.4)
		e.Speed = NumberRange.new(1, 2)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Rate = rate
	end
	e.Parent = part
end

local function flame(part: BasePart, c: Palette, size: number)
	if c.realm == "EmberWilds" then
		local f = Instance.new("Fire")
		f.Size = size
		f.Heat = 8
		f.Color = Color3.fromRGB(255, 160, 60)
		f.SecondaryColor = Color3.fromRGB(255, 70, 20)
		f.Parent = part
	else
		glow(part, c.glow, 8, 1)
	end
end

-- Two glowing eyes with a brow ridge above each. `center` is between the eyes,
-- on the front face of the head; `gap` is the distance between them.
local function eyes(m: Model, center: CFrame, gap: number, size: number, c: Palette)
	for _, s in { -1, 1 } do
		local at = center * CF(s * gap / 2, 0, 0)
		P(m, "Eye", V(size, size * 0.55, 0.2), at * ang(0, 0, -s * 12), c.glow, NEON)
		P(m, "Brow", V(size * 1.3, size * 0.35, size * 0.7), at * CF(0, size * 0.45, size * 0.15) * ang(0, 0, s * 18), c.dark)
	end
end

-- Claws: `count` small wedges pointing forward from `at`.
local function claws(m: Model, at: CFrame, count: number, spread: number, length: number, c: Palette)
	for i = 1, count do
		local x = (i - (count + 1) / 2) * spread
		W(m, "Claw", V(length * 0.35, length * 0.5, length), at * CF(x, 0, -length / 2) * ang(0, 180, 0), c.bone)
	end
end


-- A cylinder whose length runs along `at`'s X axis (turn it with ang(0, 0, 90)
-- to stand it up).
local function cyl(m: Model, name: string, length: number, diameter: number, at: CFrame, color: Color3, material: Enum.Material?): Part
	return P(m, name, V(length, diameter, diameter), at, color, material, Enum.PartType.Cylinder)
end

-- Soft smoke rising from a part.
local function smoke(part: BasePart, color: Color3, size: number, opacity: number)
	local s = Instance.new("Smoke")
	s.Color = color
	s.Opacity = opacity
	s.RiseVelocity = 3
	s.Size = size
	s.Parent = part
end

-- Thin glowing lines across a part's front, top and sides, like lava showing
-- through cracked rock or energy through armour seams. `seed` keeps the
-- pattern the same every time.
local function cracks(m: Model, part: BasePart, count: number, color: Color3, seed: number)
	local rng = Random.new(seed)
	local size = part.Size
	for i = 1, count do
		local face = rng:NextInteger(1, 4)
		local len = rng:NextNumber(0.35, 0.8)
		local a = rng:NextNumber(-50, 50)
		local u = rng:NextNumber(-0.35, 0.35)
		local v = rng:NextNumber(-0.35, 0.35)
		local at: CFrame
		local crack: Vector3
		if face == 1 then -- front
			at = part.CFrame * CF(u * size.X, v * size.Y, -size.Z / 2) * ang(0, 0, a)
			crack = V(len * size.X, 0.12, 0.1)
		elseif face == 2 then -- top
			at = part.CFrame * CF(u * size.X, size.Y / 2, v * size.Z) * ang(0, a, 0)
			crack = V(len * size.X, 0.1, 0.12)
		else -- sides
			local s = if face == 3 then -1 else 1
			at = part.CFrame * CF(s * size.X / 2, u * size.Y, v * size.Z) * ang(a, 0, 0)
			crack = V(0.1, 0.12, len * size.Z)
		end
		P(m, "Crack", crack, at, color, Enum.Material.Neon)
	end
end

-- A palette with some colours swapped, so each card can have its own look.
function ModelParts.tinted(c: Palette, colors: { [string]: Color3 }?): Palette
	if not colors then
		return c
	end
	local copy = table.clone(c)
	for key, value in colors do
		(copy :: any)[key] = value
	end
	return copy
end

function ModelParts.palette(realm: string?): Palette
	return PALETTES[realm or "Generic"] or PALETTES.Generic
end

ModelParts.V = V
ModelParts.CF = CF
ModelParts.SMOOTH = SMOOTH
ModelParts.METAL = METAL
ModelParts.NEON = NEON
ModelParts.SCALE_BY_WEIGHT = SCALE_BY_WEIGHT
ModelParts.ang = ang
ModelParts.newModel = newModel
ModelParts.P = P
ModelParts.ball = ball
ModelParts.W = W
ModelParts.limb = limb
ModelParts.chain = chain
ModelParts.diamond = diamond
ModelParts.glow = glow
ModelParts.aura = aura
ModelParts.flame = flame
ModelParts.eyes = eyes
ModelParts.claws = claws
ModelParts.cyl = cyl
ModelParts.smoke = smoke
ModelParts.cracks = cracks


return ModelParts
