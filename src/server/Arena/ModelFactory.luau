--!strict
--[[
	ModelFactory (ModuleScript)
	Studio location: ServerScriptService > Server > Arena > ModelFactory

	Builds the 3D models out of plain parts, with glowing details, lights and
	particle effects:
	  - a monster for each Monster card (shape from Shared > Data > CardModels)
	  - a weapon or shield for each Gear card
	  - the robot body of the Rival Bot

	Monster shapes: Drake (winged dragon), Beast (four-legged hunter, can have
	three heads), Reptile (long, low, frilled), Knight (armoured warrior with
	sword, shield and cape), Golem (huge stone-and-metal giant), Drone (floating
	machine with an eye). Every one is our own design.

	Every model:
	  - has an invisible PrimaryPart called "Root" at its feet, so PivotTo puts
	    the model's feet on the spot you give it
	  - faces its front along the Root's LookVector (towards the opponent)
	  - is anchored and does not collide, so nothing can knock it over
	  - glows in its realm's colours: Ember Wilds monsters shed embers and
	    burn, Iron Citadel machines throw sparks, Generic cards sparkle

	To swap in a real model later, return it from `monster` or `gear` instead,
	with the same Root part at its feet.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CardModels = require(Shared:WaitForChild("Data"):WaitForChild("CardModels")) :: any

local ModelFactory = {}

type Palette = {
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

function ModelFactory.palette(realm: string?): Palette
	return PALETTES[realm or "Generic"] or PALETTES.Generic
end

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

-- Monster shapes ---------------------------------------------------------------------------------

local function drake(m: Model, c: Palette, horn: boolean)
	-- Legs: thick thigh, shin, a long foot with three claws.
	for _, s in { -1, 1 } do
		limb(m, "Thigh", V(s * 1.6, 6, 1), V(s * 1.7, 3.4, 0.2), 2, 2.4, c.main)
		limb(m, "Shin", V(s * 1.7, 3.4, 0.2), V(s * 1.7, 0.9, 1.2), 1.2, 1.2, c.dark)
		P(m, "Foot", V(1.6, 0.7, 2.6), CF(s * 1.7, 0.35, 0.4), c.dark)
		claws(m, CF(s * 1.7, 0.3, -0.9), 3, 0.5, 1, c)
		ball(m, "Knee", 1.3, V(s * 1.75, 3.4, 0.1), c.trim)
	end
	-- Body, chest and belly plates.
	P(m, "Body", V(3.6, 3.4, 5.2), CF(0, 6, 0.6), c.main)
	ball(m, "Chest", 4.2, V(0, 6.3, -1.4), c.main)
	for i = 0, 4 do
		P(m, "BellyPlate", V(2.6 - i * 0.25, 0.55, 0.35), CF(0, 4.6 + i * 0.75, -3.25 + i * 0.12) * ang(-12, 0, 0), c.belly)
	end
	local core = ball(m, "Core", 1, V(0, 6.6, -3.45), c.glow, NEON)
	glow(core, c.glow, 12, 1.5)
	aura(core, c, 8)
	-- Spines down the back.
	for i = 0, 6 do
		local h = 1.6 - i * 0.15
		W(m, "Spine", V(0.35, h, 1.3), CF(0, 8.1 + h / 2 - i * 0.12, -2 + i * 0.95), c.trim)
	end
	-- Small front arms.
	for _, s in { -1, 1 } do
		limb(m, "Arm", V(s * 1.7, 5.6, -2.6), V(s * 2, 4.2, -3.4), 0.8, 0.8, c.main)
		claws(m, CF(s * 2, 4.1, -3.5), 2, 0.35, 0.6, c)
	end
	-- Neck and head.
	chain(m, "Neck", { V(0, 7.4, -2.4), V(0, 8.9, -3.2), V(0, 10.2, -3.6) }, 2, 1.6, c.main)
	P(m, "Skull", V(2.4, 2, 2.6), CF(0, 10.7, -4.3), c.main)
	P(m, "Snout", V(1.8, 1.1, 2.6), CF(0, 10.3, -6.8), c.main)
	P(m, "SnoutRidge", V(0.5, 0.4, 2.4), CF(0, 10.95, -6.6), c.trim)
	P(m, "Jaw", V(1.6, 0.5, 2.7), CF(0, 9.4, -6.3) * ang(12, 0, 0), c.dark)
	for _, s in { -1, 1 } do
		for i = 0, 2 do
			W(m, "Tooth", V(0.18, 0.45, 0.25), CF(s * 0.65, 9.6, -5.9 - i * 0.6) * ang(180, 0, 0), c.bone)
		end
		P(m, "Nostril", V(0.25, 0.2, 0.1), CF(s * 0.45, 10.6, -8.12), c.glow, NEON)
		W(m, "Frill", V(0.25, 1.4, 1.6), CF(s * 1.35, 10.6, -3.6) * ang(0, 0, s * -25), c.trim)
		-- Swept-back horns, longer for horned drakes.
		local len = if horn then 1.6 else 1
		chain(m, "Horn", { V(s * 0.8, 11.5, -3.6), V(s * 1.2, 12.3 + len * 0.3, -2.3), V(s * 1.3, 12.9 + len, -0.9) }, 0.55, 0.25, c.bone)
	end
	if horn then
		chain(m, "NoseHorn", { V(0, 11, -7.4), V(0, 12, -7.9) }, 0.5, 0.5, c.bone)
	end
	eyes(m, CF(0, 11.1, -5.62), 1.5, 0.6, c)
	-- Wings: two bones, then fingers fanning out with skin stretched between.
	for _, s in { -1, 1 } do
		local shoulder = V(s * 1.8, 8, 0)
		local elbow = V(s * 5.8, 10.8, 0.8)
		local tip = V(s * 10.4, 9.4, 2)
		limb(m, "WingArm", shoulder, elbow, 0.65, 0.65, c.dark)
		limb(m, "WingHand", elbow, tip, 0.45, 0.45, c.dark)
		W(m, "WingClaw", V(0.3, 0.8, 0.6), CF(elbow + V(0, 0.6, 0)), c.bone)
		local fingers = { tip, V(s * 9, 5.6, 4.2), V(s * 6, 5.2, 4.8), V(s * 2.8, 6.4, 3.4) }
		for i, f in fingers do
			local from = if i == 4 then shoulder else elbow
			local skin = limb(m, "WingSkin", from, f, 2.6, 0.15, c.trim, Enum.Material.Fabric)
			skin.Transparency = 0.05
			if i < 4 then
				limb(m, "WingFinger", elbow, f, 0.25, 0.25, c.dark)
			end
		end
	end
	-- Tail, curling up, with a burning tip.
	local tail = { V(0, 5.6, 3), V(0, 4.6, 5.4), V(0, 4.2, 7.8), V(0, 4.6, 10), V(0, 5.8, 11.8) }
	chain(m, "Tail", tail, 1.6, 0.6, c.main)
	for i = 2, #tail - 1 do
		W(m, "TailSpine", V(0.3, 0.9, 1), CF(tail[i] + V(0, 0.9, 0)), c.trim)
	end
	local tailTip = ball(m, "TailTip", 1, tail[#tail], c.glow, NEON)
	flame(tailTip, c, 3)
end

-- One head for the Beast shape (the chimera has three).
local function beastHead(m: Model, c: Palette, at: Vector3, horn: boolean)
	local o = CF(at)
	P(m, "Skull", V(2.6, 2.2, 2.4), o, c.main)
	P(m, "Snout", V(1.5, 1.1, 1.8), o * CF(0, -0.5, -1.8), c.main)
	P(m, "Muzzle", V(1.6, 0.6, 1.4), o * CF(0, -1, -1.6), c.belly)
	ball(m, "Nose", 0.6, (o * CF(0, -0.05, -2.7)).Position, c.dark)
	P(m, "Jaw", V(1.3, 0.45, 1.6), o * CF(0, -1.35, -1.6) * ang(10, 0, 0), c.dark)
	for _, s in { -1, 1 } do
		W(m, "Fang", V(0.2, 0.6, 0.3), o * CF(s * 0.45, -1.1, -2.4) * ang(180, 0, 0), c.bone)
		W(m, "Ear", V(0.4, 1.8, 1.2), o * CF(s * 0.9, 1.7, 0.3) * ang(0, 0, s * -18), c.main)
		W(m, "EarInner", V(0.45, 1.2, 0.6), o * CF(s * 0.9, 1.5, 0.15) * ang(0, 0, s * -18), c.trim)
	end
	eyes(m, o * CF(0, 0.3, -1.22), 1.3, 0.55, c)
	if horn then
		chain(m, "Horn", { (o * CF(0, -0.1, -2.4)).Position, (o * CF(0, 1, -3.1)).Position, (o * CF(0, 2, -3.2)).Position }, 0.7, 0.3, c.bone)
	end
end

local function beast(m: Model, c: Palette, horn: boolean, heads: number)
	-- Legs.
	for _, s in { -1, 1 } do
		chain(m, "FrontLeg", { V(s * 1.4, 4.6, -2.4), V(s * 1.5, 2.6, -2.7), V(s * 1.5, 0.7, -2.8) }, 1.3, 1, c.main)
		P(m, "FrontPaw", V(1.4, 0.7, 1.8), CF(s * 1.5, 0.35, -3.1), c.dark)
		claws(m, CF(s * 1.5, 0.3, -3.9), 3, 0.42, 0.7, c)
		chain(m, "BackLeg", { V(s * 1.4, 4.8, 2.2), V(s * 1.5, 3, 3), V(s * 1.5, 1.6, 2.4), V(s * 1.5, 0.6, 2.7) }, 1.6, 0.9, c.main)
		P(m, "BackPaw", V(1.4, 0.7, 1.8), CF(s * 1.5, 0.35, 2.4), c.dark)
		claws(m, CF(s * 1.5, 0.3, 1.6), 3, 0.42, 0.7, c)
	end
	-- Body.
	ball(m, "Chest", 4, V(0, 5, -1.7), c.main)
	P(m, "Ribs", V(3.4, 3.2, 3.6), CF(0, 5, 0.2), c.main)
	ball(m, "Haunch", 3.4, V(0, 5.1, 2.1), c.main)
	P(m, "Belly", V(2.4, 0.6, 4), CF(0, 3.45, 0), c.belly)
	for i = -1, 1 do
		P(m, "Stripe", V(3.5, 0.12, 0.35), CF(0, 6.62, i * 1.1 + 0.2), c.glow, NEON)
	end
	P(m, "BackPlate", V(2.4, 0.4, 2.6), CF(0, 6.75, 0.2), c.trim, METAL)
	local core = ball(m, "Core", 0.9, V(0, 5.4, -3.65), c.glow, NEON)
	glow(core, c.glow, 10, 1.4)
	aura(core, c, 7)
	-- Mane around the neck.
	for i = 0, 9 do
		local a = math.rad(-90 + i * 20)
		local pos = V(math.sin(a) * 1.9, 6.4 + math.cos(a) * 1.7, -3)
		W(m, "Mane", V(0.6, 1.8, 1.5), CF(pos) * ang(0, 0, -math.deg(a)) * ang(0, 180, 0), c.trim)
	end
	-- Head(s).
	local count = math.clamp(heads, 1, 3)
	for i = 1, count do
		local x = if count == 1 then 0 else (i - (count + 1) / 2) * 2.6
		local neckTop = V(x, 7, -4)
		limb(m, "Neck", V(x * 0.4, 5.8, -2.8), neckTop, 1.8, 1.8, c.main)
		beastHead(m, c, neckTop + V(0, 0.2, -0.7), horn)
	end
	-- Tail with a glowing tuft.
	local tail = { V(0, 5.4, 3.6), V(0, 6.2, 5.2), V(0, 7.6, 6.2), V(0, 9, 6.6) }
	chain(m, "Tail", tail, 0.8, 0.5, c.main)
	local tuft = ball(m, "TailTuft", 1.2, tail[#tail], c.trim)
	flame(tuft, c, 2.5)
end

local function reptile(m: Model, c: Palette, horn: boolean)
	-- Body in three pieces.
	ball(m, "Shoulders", 3, V(0, 2.7, -1.8), c.main)
	P(m, "Body", V(2.8, 2.2, 3.6), CF(0, 2.6, 0.4), c.main)
	ball(m, "Hips", 2.7, V(0, 2.6, 2.5), c.main)
	P(m, "Belly", V(2, 0.4, 5), CF(0, 1.45, 0.3), c.belly)
	-- Splayed legs.
	for _, s in { -1, 1 } do
		for _, z in { -1.8, 2.4 } do
			chain(m, "Leg", { V(s * 1.2, 2.6, z), V(s * 2.6, 2.4, z - 0.2), V(s * 2.9, 0.6, z - 0.4) }, 0.95, 0.7, c.main)
			P(m, "Foot", V(1.2, 0.5, 1.4), CF(s * 2.9, 0.25, z - 0.6), c.dark)
			claws(m, CF(s * 2.9, 0.2, z - 1.2), 3, 0.38, 0.6, c)
		end
	end
	-- Head with a long snout, teeth and a big frill.
	limb(m, "Neck", V(0, 2.9, -3), V(0, 3.3, -4.2), 1.7, 1.5, c.main)
	P(m, "Skull", V(2, 1.6, 2.2), CF(0, 3.5, -4.8), c.main)
	P(m, "Snout", V(1.5, 1, 2.8), CF(0, 3.2, -7.1), c.main)
	P(m, "Jaw", V(1.4, 0.4, 2.9), CF(0, 2.45, -6.7) * ang(10, 0, 0), c.dark)
	for _, s in { -1, 1 } do
		for i = 0, 3 do
			W(m, "Tooth", V(0.15, 0.35, 0.2), CF(s * 0.6, 2.62, -6 - i * 0.55) * ang(180, 0, 0), c.bone)
		end
		local frill = W(m, "Frill", V(0.2, 2.6, 2.2), CF(s * 1.5, 4.2, -4.1) * ang(0, 0, s * -40), c.trim)
		frill.Transparency = 0.05
		P(m, "FrillEdge", V(0.22, 0.2, 2.2), CF(s * 2.2, 5.15, -4.1) * ang(0, 0, s * -40), c.glow, NEON)
	end
	eyes(m, CF(0, 4, -5.92), 1.2, 0.5, c)
	P(m, "Tongue", V(0.2, 0.08, 1.2), CF(0, 2.75, -8.9), c.glow, NEON)
	if horn then
		chain(m, "Horn", { V(0, 3.7, -8), V(0, 4.8, -8.4) }, 0.5, 0.5, c.bone)
		chain(m, "Horn", { V(0, 4.3, -5.4), V(0, 5.2, -5.2) }, 0.35, 0.35, c.bone)
	end
	-- Ridge of spikes with glowing tips.
	for i = 0, 5 do
		local z = -2.6 + i * 1.1
		W(m, "Spike", V(0.3, 1.2, 1), CF(0, 4.2, z), c.trim)
		P(m, "SpikeTip", V(0.32, 0.25, 0.3), CF(0, 4.85, z + 0.35), c.glow, NEON)
	end
	local core = ball(m, "Core", 0.8, V(0, 2.8, -3.25), c.glow, NEON)
	glow(core, c.glow, 9, 1.3)
	aura(core, c, 6)
	-- Long tapering tail.
	local tail = { V(0, 2.6, 3.6), V(0, 2.2, 6), V(0, 1.8, 8.4), V(0, 1.6, 10.6), V(0, 1.9, 12.4) }
	chain(m, "Tail", tail, 1.9, 0.5, c.main)
	for i = 2, #tail - 1 do
		W(m, "TailSpike", V(0.25, 0.8, 0.8), CF(tail[i] + V(0, 0.8, 0)), c.trim)
	end
	flame(ball(m, "TailTip", 0.6, tail[#tail], c.glow, NEON), c, 1.5)
end

local function knight(m: Model, c: Palette, horn: boolean)
	-- Legs in plate armour.
	for _, s in { -0.85, 0.85 } do
		P(m, "Sabaton", V(1.3, 0.7, 2), CF(s, 0.35, -0.3), c.dark, METAL)
		P(m, "Greave", V(1.2, 2.4, 1.3), CF(s, 1.9, 0), c.main, METAL)
		ball(m, "Knee", 0.95, V(s, 3.2, -0.45), c.trim, METAL)
		P(m, "Cuisse", V(1.35, 2, 1.45), CF(s, 4.2, 0), c.main, METAL)
		P(m, "Tasset", V(1.4, 1.4, 0.3), CF(s, 4.9, -0.85) * ang(-10, 0, 0), c.trim, METAL)
	end
	-- Waist and belt.
	P(m, "Waist", V(3, 1, 1.8), CF(0, 5.4, 0), c.dark, METAL)
	P(m, "Belt", V(3.2, 0.5, 1.9), CF(0, 5.9, 0), c.trim, METAL)
	P(m, "Buckle", V(0.8, 0.6, 0.2), CF(0, 5.9, -1), c.glow, NEON)
	-- Chest.
	P(m, "Abdomen", V(2.8, 1.3, 1.8), CF(0, 6.8, 0), c.dark, METAL)
	P(m, "Breastplate", V(3.6, 2.2, 2.1), CF(0, 8.3, 0), c.main, METAL)
	P(m, "ChestRidge", V(0.3, 2, 0.3), CF(0, 8.3, -1.1), c.trim, METAL)
	local core = ball(m, "Core", 0.9, V(0, 8.4, -1.15), c.glow, NEON)
	glow(core, c.glow, 10, 1.3)
	aura(core, c, 5)
	P(m, "Gorget", V(2.2, 0.6, 1.6), CF(0, 9.6, 0), c.dark, METAL)
	-- Shoulders and arms.
	for _, s in { -1, 1 } do
		for i = 0, 2 do
			P(m, "Pauldron", V(1.8 - i * 0.2, 0.5, 2.2 - i * 0.2), CF(s * (2.3 + i * 0.25), 9.5 - i * 0.45, 0) * ang(0, 0, -s * 20), if i == 0 then c.trim else c.main, METAL)
		end
		if horn then
			W(m, "ShoulderSpike", V(0.3, 1, 0.8), CF(s * 2.4, 10.2, 0) * ang(0, 0, -s * 20), c.glow, NEON)
		end
		P(m, "UpperArm", V(0.95, 1.8, 0.95), CF(s * 2.4, 7.9, 0), c.dark, METAL)
		ball(m, "Elbow", 0.9, V(s * 2.4, 6.9, -0.1), c.trim, METAL)
		P(m, "Forearm", V(1, 1.7, 1), CF(s * 2.4, 6, -0.4) * ang(-20, 0, 0), c.main, METAL)
		P(m, "Gauntlet", V(1.1, 0.9, 1.1), CF(s * 2.4, 5, -0.8), c.dark, METAL)
	end
	-- Helmet with a visor and crest.
	P(m, "Helm", V(1.9, 2, 2), CF(0, 10.9, 0), c.main, METAL)
	P(m, "FacePlate", V(1.6, 1.2, 0.2), CF(0, 10.7, -1.05), c.dark, METAL)
	P(m, "VisorSlit", V(1.2, 0.14, 0.1), CF(0, 11.1, -1.16), c.glow, NEON)
	P(m, "VisorSlit", V(0.9, 0.12, 0.1), CF(0, 10.8, -1.16), c.glow, NEON)
	if horn then
		P(m, "Crest", V(0.3, 1.6, 2.6), CF(0, 12.4, 0.1), c.glow, NEON)
		for _, s in { -1, 1 } do
			chain(m, "HelmHorn", { V(s * 0.9, 11.4, 0), V(s * 1.8, 12.2, 0.3), V(s * 2, 13.2, 0.6) }, 0.4, 0.2, c.bone)
		end
	else
		P(m, "Crest", V(0.3, 0.6, 2.2), CF(0, 12.1, 0), c.trim, METAL)
	end
	-- Cape.
	local cape = P(m, "Cape", V(3.2, 5.6, 0.2), CF(0, 7.4, 1.3) * ang(8, 0, 0), c.trim, Enum.Material.Fabric)
	cape.Transparency = 0.02
	for _, s in { -1, 1 } do
		ball(m, "CapeClasp", 0.5, V(s * 1.4, 9.7, 1.05), c.glow, NEON)
	end
	-- Kite shield on the left arm.
	P(m, "Shield", V(0.4, 3.4, 2.8), CF(-3.3, 6.4, -0.6), c.main, METAL)
	P(m, "ShieldPoint", V(0.4, 2, 2), CF(-3.3, 4.75, -0.6) * ang(45, 0, 0), c.main, METAL)
	P(m, "ShieldRim", V(0.3, 3.7, 3.1), CF(-3.15, 6.4, -0.6), c.trim, METAL)
	diamond(m, "ShieldEmblem", 1.1, 0.2, CF(-3.56, 6.6, -0.6) * ang(0, 90, 0), c.glow, NEON)
	-- Sword in the right hand.
	ball(m, "Pommel", 0.5, V(3.2, 4.3, -1.2), c.trim, METAL)
	P(m, "Grip", V(0.35, 1.2, 0.35), CF(3.2, 5, -1.2), c.dark)
	P(m, "Guard", V(0.4, 0.35, 2), CF(3.2, 5.7, -1.2), c.trim, METAL)
	P(m, "Blade", V(0.22, 5, 0.8), CF(3.2, 8.4, -1.2), Color3.fromRGB(220, 226, 235), METAL)
	P(m, "BladeEdge", V(0.25, 4.8, 0.15), CF(3.2, 8.4, -1.65), c.glow, NEON)
	diamond(m, "BladeTip", 0.56, 0.2, CF(3.2, 10.9, -1.2) * ang(0, 90, 0), Color3.fromRGB(220, 226, 235), METAL)
end

local function golem(m: Model, c: Palette, horn: boolean)
	local stone = Enum.Material.Slate
	for _, s in { -1.8, 1.8 } do
		P(m, "Foot", V(2.8, 1, 3.2), CF(s, 0.5, -0.3), c.dark, stone)
		P(m, "Shin", V(2.4, 3.4, 2.6), CF(s, 2.7, 0), c.main, stone)
		ball(m, "Knee", 1.9, V(s, 4.4, -0.5), c.trim, METAL)
		P(m, "Thigh", V(2.6, 2.6, 2.8), CF(s, 5.6, 0), c.main, stone)
	end
	P(m, "Pelvis", V(4.8, 1.6, 3), CF(0, 6.8, 0), c.dark, METAL)
	P(m, "Belly", V(5.4, 2.4, 3.6), CF(0, 8.6, 0), c.main, stone)
	P(m, "Chest", V(7, 3.4, 4.4), CF(0, 11.2, 0), c.main, stone)
	for _, s in { -1, 1 } do
		P(m, "ChestPlate", V(2.8, 2.4, 0.5), CF(s * 1.7, 11.4, -2.3) * ang(0, s * 10, 0), c.trim, METAL)
	end
	local core = ball(m, "Core", 2, V(0, 10.4, -2.05), c.glow, NEON)
	glow(core, c.glow, 16, 2)
	aura(core, c, 10)
	for i = 0, 5 do
		local a = math.rad(i * 60)
		ball(m, "Rivet", 0.4, V(math.cos(a) * 1.4, 10.4 + math.sin(a) * 1.4, -2), c.dark, METAL)
	end
	-- Huge arms.
	for _, s in { -1, 1 } do
		ball(m, "Shoulder", 3.2, V(s * 4.4, 12, 0), c.trim, METAL)
		P(m, "UpperArm", V(2.2, 3.2, 2.2), CF(s * 4.8, 9.6, 0), c.main, stone)
		ball(m, "Elbow", 2, V(s * 4.9, 7.9, 0), c.dark, METAL)
		P(m, "Forearm", V(2.6, 3.4, 2.6), CF(s * 5, 6, -0.3), c.main, stone)
		P(m, "ForearmBand", V(2.8, 0.5, 2.8), CF(s * 5, 6.8, -0.3), c.glow, NEON)
		P(m, "Fist", V(2.8, 2.2, 2.8), CF(s * 5.1, 3.7, -0.5), c.dark, stone)
		for k = -1, 1 do
			P(m, "Knuckle", V(0.7, 0.7, 0.6), CF(s * 5.1 + k * 0.85, 4.2, -2), c.trim, METAL)
		end
	end
	-- Small sunken head.
	P(m, "Head", V(2.8, 2.2, 2.6), CF(0, 13.6, -0.6), c.dark, stone)
	P(m, "BrowPlate", V(3.2, 0.6, 0.8), CF(0, 14.5, -1.8), c.trim, METAL)
	for _, s in { -1, 1 } do
		P(m, "Eye", V(0.8, 0.3, 0.2), CF(s * 0.6, 13.8, -1.92), c.glow, NEON)
	end
	if horn then
		for _, s in { -1, 1 } do
			chain(m, "Horn", { V(s * 1.2, 14.4, -0.8), V(s * 2.4, 15.6, -0.6), V(s * 2.6, 17, 0) }, 0.8, 0.35, c.bone)
		end
	end
	-- Smoking vents on the back.
	for _, s in { -1, 1 } do
		local vent = P(m, "Vent", V(2.6, 1, 1), CF(s * 1.6, 13.4, 1.8) * ang(0, 0, 90), c.dark, METAL, Enum.PartType.Cylinder)
		local smoke = Instance.new("Smoke")
		smoke.Color = Color3.fromRGB(150, 140, 140)
		smoke.Opacity = 0.15
		smoke.RiseVelocity = 3
		smoke.Size = 1
		smoke.Parent = vent
	end
end

local function drone(m: Model, c: Palette, horn: boolean)
	-- Hovering body.
	ball(m, "Hull", 4.4, V(0, 7, 0), c.main, METAL)
	P(m, "Band", V(0.5, 5, 5), CF(0, 7, 0) * ang(0, 0, 90), c.trim, METAL, Enum.PartType.Cylinder)
	P(m, "TopCap", V(1, 3, 3), CF(0, 9.05, 0) * ang(0, 0, 90), c.dark, METAL, Enum.PartType.Cylinder)
	P(m, "BottomCap", V(1, 3, 3), CF(0, 4.95, 0) * ang(0, 0, 90), c.dark, METAL, Enum.PartType.Cylinder)
	-- The big eye.
	ball(m, "Lens", 2.2, V(0, 7.2, -1.6), Color3.fromRGB(20, 22, 30), Enum.Material.Glass)
	local iris = ball(m, "Iris", 1.1, V(0, 7.2, -2.55), c.glow, NEON)
	glow(iris, c.glow, 14, 1.8)
	P(m, "EyeLid", V(2.8, 0.4, 0.9), CF(0, 8.3, -1.9) * ang(-15, 0, 0), c.trim, METAL)
	-- Side engines.
	for _, s in { -1, 1 } do
		P(m, "Strut", V(1.8, 0.5, 0.5), CF(s * 2.9, 7, 0), c.dark, METAL)
		P(m, "Engine", V(2.6, 1.4, 1.4), CF(s * 3.9, 7, 0) * ang(0, 90, 0), c.main, METAL, Enum.PartType.Cylinder)
		local exhaust = P(m, "Exhaust", V(0.3, 1.1, 1.1), CF(s * 3.9, 7, 1.35) * ang(0, 90, 0), c.glow, NEON, Enum.PartType.Cylinder)
		aura(exhaust, c, 6)
		W(m, "Fin", V(0.2, 1.2, 1.4), CF(s * 3.9, 8.1, 0.6), c.trim, METAL)
		W(m, "Fin", V(0.2, 1.2, 1.4), CF(s * 3.9, 5.9, 0.6) * ang(0, 0, 180), c.trim, METAL)
		limb(m, "Antenna", V(s * 0.6, 9.4, 0.6), V(s * 1.1, 11.2, 1.2), 0.2, 0.2, c.dark, METAL)
		ball(m, "AntennaTip", 0.45, V(s * 1.1, 11.3, 1.2), c.glow, NEON)
	end
	if horn then
		W(m, "Ram", V(0.6, 1.4, 1.8), CF(0, 9.5, -1) * ang(0, 180, 0), c.trim, METAL)
	end
	-- Hover ring and a soft beam down to the pad.
	local ring = P(m, "HoverRing", V(0.2, 4, 4), CF(0, 0.15, 0) * ang(0, 0, 90), c.glow, NEON, Enum.PartType.Cylinder)
	ring.Transparency = 0.4
	local beam = P(m, "HoverBeam", V(4.4, 2.4, 2.4), CF(0, 2.5, 0) * ang(0, 0, 90), c.glow, NEON, Enum.PartType.Cylinder)
	beam.Transparency = 0.85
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

-- Gear shapes (built standing up, about 7 studs tall) --------------------------------------------

local STEEL = Color3.fromRGB(214, 220, 230)

local function blade(m: Model, c: Palette)
	ball(m, "Pommel", 0.7, V(0, 0.35, 0), c.trim, METAL)
	P(m, "Grip", V(0.45, 1.6, 0.45), CF(0, 1.4, 0), c.dark)
	for i = 0, 2 do
		P(m, "GripWrap", V(0.55, 0.14, 0.55), CF(0, 0.9 + i * 0.5, 0), c.trim)
	end
	P(m, "Guard", V(2.6, 0.45, 0.7), CF(0, 2.4, 0), c.trim, METAL)
	for _, s in { -1, 1 } do
		W(m, "GuardWing", V(0.6, 0.8, 0.7), CF(s * 1.5, 2.75, 0) * ang(0, s * 90, 0), c.trim, METAL)
	end
	local gem = diamond(m, "Gem", 0.6, 0.3, CF(0, 2.4, -0.4), c.glow, NEON)
	glow(gem, c.glow, 8, 1)
	P(m, "Blade", V(0.95, 5.2, 0.2), CF(0, 5.2, 0), STEEL, METAL)
	P(m, "Fuller", V(0.2, 4.4, 0.22), CF(0, 5, 0), c.dark, METAL)
	for _, s in { -1, 1 } do
		P(m, "Edge", V(0.1, 5, 0.24), CF(s * 0.47, 5.2, 0), c.glow, NEON)
	end
	diamond(m, "Tip", 0.67, 0.2, CF(0, 7.8, 0), STEEL, METAL)
	aura(gem, c, 4)
end

local function spear(m: Model, c: Palette)
	P(m, "Shaft", V(0.4, 8, 0.4), CF(0, 4, 0), Color3.fromRGB(110, 74, 46), Enum.Material.Wood)
	for i = 0, 3 do
		P(m, "Band", V(0.5, 0.2, 0.5), CF(0, 1 + i * 2, 0), c.trim, METAL)
	end
	P(m, "Socket", V(0.6, 0.8, 0.6), CF(0, 8.2, 0), c.trim, METAL)
	P(m, "Head", V(0.9, 2.2, 0.15), CF(0, 9.6, 0), STEEL, METAL)
	diamond(m, "HeadTip", 0.64, 0.15, CF(0, 10.7, 0), STEEL, METAL)
	P(m, "HeadGlow", V(0.2, 2, 0.17), CF(0, 9.6, 0), c.glow, NEON)
	for _, s in { -1, 1 } do
		W(m, "Prong", V(0.15, 1, 0.8), CF(s * 0.7, 8.7, 0) * ang(0, s * 90, 0), c.trim, METAL)
	end
	local tassel = P(m, "Tassel", V(0.5, 1.2, 0.3), CF(0.35, 7.6, 0), c.main, Enum.Material.Fabric)
	aura(tassel, c, 3)
end

local function clawsGear(m: Model, c: Palette)
	P(m, "Cuff", V(2, 0.4, 1.6), CF(0, 0.2, 0), c.trim, METAL)
	P(m, "Gauntlet", V(1.8, 2, 1.4), CF(0, 1.4, 0), c.main, METAL)
	for i = -1, 1 do
		local x = i * 0.6
		P(m, "Knuckle", V(0.5, 0.4, 0.6), CF(x, 2.5, -0.4), c.trim, METAL)
		chain(m, "Claw", { V(x, 2.5, -0.4), V(x, 4, -0.9), V(x, 5.2, -0.4) }, 0.3, 0.18, c.glow, NEON)
	end
	local gem = ball(m, "Gem", 0.6, V(0, 1.4, -0.75), c.glow, NEON)
	glow(gem, c.glow, 8, 1)
	aura(gem, c, 4)
end

local function shield(m: Model, c: Palette)
	P(m, "Face", V(3.6, 5, 0.5), CF(0, 3.2, 0), c.main, METAL)
	P(m, "FacePoint", V(2.5, 2.5, 0.5), CF(0, 0.9, 0) * ang(0, 0, 45), c.main, METAL)
	P(m, "Rim", V(4, 5.4, 0.3), CF(0, 3.2, 0.2), c.trim, METAL)
	ball(m, "Boss", 1.2, V(0, 3.4, -0.3), c.trim, METAL)
	local emblem = diamond(m, "Emblem", 1.6, 0.2, CF(0, 3.4, -0.4), c.glow, NEON)
	glow(emblem, c.glow, 8, 1)
	for _, s in { -1, 1 } do
		P(m, "Stud", V(0.4, 0.4, 0.2), CF(s * 1.4, 5.2, -0.3), c.trim, METAL)
	end
	P(m, "Lance", V(0.4, 8, 0.4), CF(1.9, 4.4, -0.6), STEEL, METAL)
	diamond(m, "LanceTip", 0.6, 0.3, CF(1.9, 8.5, -0.6), c.glow, NEON)
	aura(emblem, c, 3)
end

local function cannon(m: Model, c: Palette)
	P(m, "Stand", V(2.4, 1, 2.4), CF(0, 0.5, 0), c.dark, METAL)
	P(m, "Body", V(2.2, 2.2, 3), CF(0, 2.1, 0), c.main, METAL)
	P(m, "Barrel", V(4.5, 1.4, 1.4), CF(0, 5, 0) * ang(0, 0, 90), c.trim, METAL, Enum.PartType.Cylinder)
	for i = 0, 2 do
		P(m, "BarrelBand", V(0.3, 1.7, 1.7), CF(0, 3.4 + i * 1.3, 0) * ang(0, 0, 90), c.dark, METAL, Enum.PartType.Cylinder)
	end
	local muzzle = P(m, "Muzzle", V(0.3, 1.5, 1.5), CF(0, 7.3, 0) * ang(0, 0, 90), c.glow, NEON, Enum.PartType.Cylinder)
	glow(muzzle, c.glow, 10, 1.5)
	aura(muzzle, c, 5)
	P(m, "Scope", V(0.4, 1.6, 0.4), CF(0.9, 5.2, 0), c.dark, METAL)
	for i = -1, 1 do
		ball(m, "Coil", 0.45, V(i * 0.6, 2.4, -1.55), c.glow, NEON)
	end
end

local function bat(m: Model, c: Palette)
	P(m, "Knob", V(0.3, 0.8, 0.8), CF(0, 0.15, 0) * ang(0, 0, 90), c.dark, Enum.Material.Wood, Enum.PartType.Cylinder)
	P(m, "Handle", V(2.6, 0.5, 0.5), CF(0, 1.5, 0) * ang(0, 0, 90), Color3.fromRGB(160, 116, 70), Enum.Material.Wood, Enum.PartType.Cylinder)
	P(m, "Taper", V(1.4, 0.75, 0.75), CF(0, 3.4, 0) * ang(0, 0, 90), Color3.fromRGB(170, 124, 76), Enum.Material.Wood, Enum.PartType.Cylinder)
	P(m, "Barrel", V(3.6, 1.05, 1.05), CF(0, 5.8, 0) * ang(0, 0, 90), Color3.fromRGB(180, 132, 82), Enum.Material.Wood, Enum.PartType.Cylinder)
	for i = 0, 2 do
		P(m, "Tape", V(0.25, 0.55, 0.55), CF(0, 0.9 + i * 0.45, 0) * ang(0, 0, 90), c.trim, Enum.Material.Fabric, Enum.PartType.Cylinder)
	end
	local star = diamond(m, "Sticker", 0.6, 0.1, CF(0, 5.8, -0.53), c.glow, NEON)
	aura(star, c, 3)
end

local GEAR_BUILDERS: { [string]: (Model, Palette) -> () } = {
	Blade = blade,
	Spear = spear,
	Claws = clawsGear,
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

-- The Rival Bot's body: a robot Clasher about as tall as a player avatar,
-- with a ring of three glowing cards floating around its waist.
function ModelFactory.robotClasher(realm: string?): Model
	local c = ModelFactory.palette(realm)
	local m = newModel("RivalBot")
	local gunmetal = Color3.fromRGB(64, 68, 82)
	for _, s in { -0.55, 0.55 } do
		P(m, "Boot", V(0.9, 0.5, 1.3), CF(s, 0.25, -0.15), c.dark, METAL)
		P(m, "Shin", V(0.75, 1.1, 0.8), CF(s, 1.05, 0), gunmetal, METAL)
		ball(m, "Knee", 0.6, V(s, 1.65, -0.15), c.trim, METAL)
		P(m, "Thigh", V(0.85, 1, 0.9), CF(s, 2.2, 0), gunmetal, METAL)
	end
	P(m, "Hips", V(2, 0.6, 1.1), CF(0, 2.85, 0), c.dark, METAL)
	P(m, "Torso", V(2.2, 1.9, 1.2), CF(0, 4.05, 0), c.main, METAL)
	P(m, "ChestPlate", V(1.6, 1, 0.2), CF(0, 4.3, -0.65), c.trim, METAL)
	local core = ball(m, "Core", 0.55, V(0, 4.25, -0.78), c.glow, NEON)
	glow(core, c.glow, 8, 1.2)
	for _, s in { -1, 1 } do
		P(m, "ShoulderPad", V(0.9, 0.45, 1.2), CF(s * 1.35, 5.05, 0) * ang(0, 0, -s * 15), c.trim, METAL)
		P(m, "Arm", V(0.6, 1.8, 0.6), CF(s * 1.4, 3.9, 0), gunmetal, METAL)
		ball(m, "Hand", 0.65, V(s * 1.4, 2.9, -0.1), c.dark, METAL)
	end
	P(m, "Neck", V(0.6, 0.4, 0.6), CF(0, 5.2, 0), c.dark, METAL)
	P(m, "Head", V(1.4, 1.2, 1.2), CF(0, 5.95, 0), c.main, METAL)
	P(m, "Visor", V(1.15, 0.32, 0.12), CF(0, 6.05, -0.62), c.glow, NEON)
	for _, s in { -1, 1 } do
		P(m, "EarPod", V(0.3, 0.7, 0.7), CF(s * 0.8, 5.95, 0) * ang(0, 0, 90), c.trim, METAL, Enum.PartType.Cylinder)
	end
	limb(m, "Antenna", V(0.4, 6.5, 0.2), V(0.6, 7.4, 0.4), 0.1, 0.1, c.dark, METAL)
	ball(m, "AntennaTip", 0.25, V(0.6, 7.45, 0.4), c.glow, NEON)
	local cape = P(m, "Cape", V(2.2, 3.2, 0.12), CF(0, 3.6, 0.72) * ang(8, 0, 0), c.trim, Enum.Material.Fabric)
	cape.Transparency = 0.02
	for i = 0, 2 do
		local a = math.rad(i * 120 + 30)
		local card = P(m, "HoloCard", V(0.9, 1.3, 0.06), CF(math.sin(a) * 2, 3.2, math.cos(a) * 2) * ang(0, math.deg(a), 10), c.glow, NEON)
		card.Transparency = 0.35
	end
	aura(core, c, 4)
	return m
end

return ModelFactory
