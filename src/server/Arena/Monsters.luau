--!strict
--[[
	Monsters (ModuleScript)
	Studio location: ServerScriptService > Server > Arena > Monsters

	A 3D design for every Monster card, built from parts. Which design a card
	uses is set in ReplicatedStorage > Shared > Data > CardModels (its `shape`,
	plus a `variant` and `colors` that make each card look different).

	Every design is our own. They are grouped by body type:
	  Ember Wilds: Drake, Hatchling, Wyvern, Beast, Pup, Fox, Rhino, Raptor,
	    Reptile, Basilisk, Chimera, Golem (lava)
	  Iron Citadel: Knight, Lancer, Golem (fortress, titan), Mech, Scrapper, Drone
	  Generic: Cat, Drone (patrol)

	Each builder adds parts to a model whose feet are at (0, 0, 0) and whose
	front faces -Z. ModelFactory scales the finished model by the card's Weight.
]]

local ModelParts = require(script.Parent:WaitForChild("ModelParts"))

type Palette = ModelParts.Palette
export type Spec = {
	shape: string,
	horn: boolean?,
	heads: number?,
	variant: string?,
	colors: { [string]: Color3 }?,
}

local V = ModelParts.V
local CF = ModelParts.CF
local ang = ModelParts.ang
local P = ModelParts.P
local ball = ModelParts.ball
local W = ModelParts.W
local limb = ModelParts.limb
local chain = ModelParts.chain
local diamond = ModelParts.diamond
local glow = ModelParts.glow
local aura = ModelParts.aura
local flame = ModelParts.flame
local eyes = ModelParts.eyes
local claws = ModelParts.claws
local cyl = ModelParts.cyl
local smoke = ModelParts.smoke
local cracks = ModelParts.cracks
local METAL = ModelParts.METAL
local NEON = ModelParts.NEON

local FABRIC = Enum.Material.Fabric
local ROCK = Enum.Material.Basalt
local STEEL = Color3.fromRGB(214, 220, 230)
local SHELL = Color3.fromRGB(250, 236, 210)
local BLACK = Color3.fromRGB(24, 22, 26)

local Monsters = {}

-- Fire for Ember Wilds, a light for everything else.
local function burn(part: BasePart, c: Palette, size: number)
	flame(part, c, size)
end

-- A ring of `count` wedges around a centre, pointing outwards (manes, crowns, frills).
local function fan(m: Model, name: string, center: CFrame, count: number, radius: number, from: number, to: number, size: Vector3, color: Color3, material: Enum.Material?)
	for i = 0, count - 1 do
		local t = if count > 1 then i / (count - 1) else 0.5
		local a = from + (to - from) * t
		local at = center * ang(0, 0, a) * CF(0, radius, 0)
		W(m, name, size, at * ang(0, 180, 0), color, material)
	end
end

-- Glowing spots scattered over a part (salamander spots, neon stripes).
local function spots(m: Model, part: BasePart, count: number, d: number, color: Color3, seed: number)
	local rng = Random.new(seed)
	local s = part.Size
	for _ = 1, count do
		local x = rng:NextNumber(-0.4, 0.4) * s.X
		local z = rng:NextNumber(-0.4, 0.4) * s.Z
		local at = (part.CFrame * CF(x, s.Y / 2, z)).Position
		ball(m, "Spot", d * rng:NextNumber(0.7, 1.2), at, color, NEON)
	end
end

-- Dragons ------------------------------------------------------------------------------------------

-- One wing: two bones, fingers fanning out, skin stretched between.
-- `s` is the side (-1 left, 1 right), `span` scales the whole wing.
local function wing(m: Model, c: Palette, s: number, shoulder: Vector3, span: number, lift: number, edge: boolean)
	local elbow = shoulder + V(s * 4 * span, 2.8 * span + lift, 0.8 * span)
	local tip = elbow + V(s * 4.6 * span, -1.4 * span + lift * 0.5, 1.2 * span)
	limb(m, "WingArm", shoulder, elbow, 0.65 * span, 0.65 * span, c.dark)
	limb(m, "WingHand", elbow, tip, 0.45 * span, 0.45 * span, c.dark)
	W(m, "WingClaw", V(0.3, 0.8, 0.6) * span, CF(elbow + V(0, 0.6 * span, 0)), c.bone)
	local fingers = {
		tip,
		elbow + V(s * 3.2 * span, -5.2 * span, 3.4 * span),
		elbow + V(s * 0.2 * span, -5.6 * span, 4 * span),
		shoulder + V(s * 1 * span, -1.6 * span, 3.4 * span),
	}
	for i, f in fingers do
		local from = if i == 4 then shoulder else elbow
		local skin = limb(m, "WingSkin", from, f, 2.6 * span, 0.15, c.trim, FABRIC)
		skin.Transparency = 0.05
		if i < 4 then
			limb(m, "WingFinger", elbow, f, 0.25 * span, 0.25 * span, c.dark)
			if edge then
				ball(m, "WingTipGlow", 0.45 * span, f, c.glow, NEON)
			end
		end
	end
end

local function drake(m: Model, c: Palette, spec: Spec)
	local variant = spec.variant
	local horn = spec.horn == true
	-- Legs: thick thigh, shin, a long foot with three claws.
	for _, s in { -1, 1 } do
		limb(m, "Thigh", V(s * 1.6, 6, 1), V(s * 1.7, 3.4, 0.2), 2, 2.4, c.main)
		limb(m, "Shin", V(s * 1.7, 3.4, 0.2), V(s * 1.7, 0.9, 1.2), 1.2, 1.2, c.dark)
		P(m, "Foot", V(1.6, 0.7, 2.6), CF(s * 1.7, 0.35, 0.4), c.dark)
		claws(m, CF(s * 1.7, 0.3, -0.9), 3, 0.5, 1, c)
		ball(m, "Knee", 1.3, V(s * 1.75, 3.4, 0.1), c.trim)
		W(m, "HeelSpur", V(0.3, 0.8, 0.9), CF(s * 1.7, 0.9, 1.8), c.bone)
	end
	-- Body, chest and belly plates.
	local body = P(m, "Body", V(3.6, 3.4, 5.2), CF(0, 6, 0.6), c.main)
	ball(m, "Chest", 4.2, V(0, 6.3, -1.4), c.main)
	for i = 0, 4 do
		P(m, "BellyPlate", V(2.6 - i * 0.25, 0.55, 0.35), CF(0, 4.6 + i * 0.75, -3.25 + i * 0.12) * ang(-12, 0, 0), c.belly)
	end
	local core = ball(m, "Core", 1, V(0, 6.6, -3.45), c.glow, NEON)
	glow(core, c.glow, 12, 1.5)
	aura(core, c, 8)
	-- Scales on the flanks.
	for _, s in { -1, 1 } do
		for i = 0, 3 do
			W(m, "Scale", V(0.25, 0.9, 1.1), CF(s * 1.85, 6.6 - (i % 2) * 0.9, -1 + i * 1.1) * ang(0, 0, s * -15), c.dark)
		end
	end
	-- Back: spines, or smoking volcano cones for the tyrant.
	for i = 0, 6 do
		local z = -2 + i * 0.95
		if variant == "tyrant" then
			local h = 2.6 - math.abs(i - 3) * 0.35
			local cone = W(m, "VolcanoSpine", V(1.3, h, 1.3), CF(0, 8.1 + h / 2, z), c.dark, ROCK)
			local mouth = P(m, "VolcanoMouth", V(0.6, 0.25, 0.6), CF(0, 8.1 + h, z + 0.5), c.glow, NEON)
			if i % 2 == 1 then
				smoke(mouth, Color3.fromRGB(70, 60, 60), 1.5, 0.25)
			end
			cracks(m, cone, 1, c.glow, 30 + i)
		else
			local h = 1.6 - i * 0.15
			W(m, "Spine", V(0.35, h, 1.3), CF(0, 8.1 + h / 2 - i * 0.12, z), c.trim)
		end
	end
	if variant == "tyrant" then
		cracks(m, body, 6, c.glow, 7)
	end
	-- Small front arms.
	for _, s in { -1, 1 } do
		limb(m, "Arm", V(s * 1.7, 5.6, -2.6), V(s * 2, 4.2, -3.4), 0.8, 0.8, c.main)
		claws(m, CF(s * 2, 4.1, -3.5), 2, 0.35, 0.6, c)
	end
	-- Armour for the partner dragon: chest plate, shoulder guards and a gem.
	if variant == "partner" then
		P(m, "ChestArmor", V(3.4, 2.2, 0.4), CF(0, 7.2, -3.4) * ang(-15, 0, 0), c.trim, METAL)
		local gem = diamond(m, "ChestGem", 1, 0.3, CF(0, 7.3, -3.7) * ang(-15, 0, 0), c.glow, NEON)
		glow(gem, c.glow, 10, 1)
		for _, s in { -1, 1 } do
			P(m, "ShoulderGuard", V(1.6, 0.5, 2.2), CF(s * 2, 7.8, -1.8) * ang(0, 0, s * -30), c.trim, METAL)
			W(m, "GuardSpike", V(0.3, 0.9, 0.7), CF(s * 2.4, 8.4, -1.8) * ang(0, 0, s * -30), c.bone)
		end
	end
	-- Neck and head.
	chain(m, "Neck", { V(0, 7.4, -2.4), V(0, 8.9, -3.2), V(0, 10.2, -3.6) }, 2, 1.6, c.main)
	P(m, "Skull", V(2.4, 2, 2.6), CF(0, 10.7, -4.3), c.main)
	P(m, "Snout", V(1.8, 1.1, 2.6), CF(0, 10.3, -6.8), c.main)
	P(m, "SnoutRidge", V(0.5, 0.4, 2.4), CF(0, 10.95, -6.6), c.trim)
	P(m, "Jaw", V(1.6, 0.5, 2.7), CF(0, 9.4, -6.3) * ang(12, 0, 0), c.dark)
	local mouthGlow = P(m, "MouthGlow", V(1.3, 0.3, 2.2), CF(0, 9.75, -6.3) * ang(6, 0, 0), c.glow, NEON)
	if c.realm == "EmberWilds" then
		aura(mouthGlow, c, 4)
	end
	for _, s in { -1, 1 } do
		for i = 0, 2 do
			W(m, "Tooth", V(0.18, 0.45, 0.25), CF(s * 0.65, 9.6, -5.9 - i * 0.6) * ang(180, 0, 0), c.bone)
		end
		P(m, "Nostril", V(0.25, 0.2, 0.1), CF(s * 0.45, 10.6, -8.12), c.glow, NEON)
		W(m, "Frill", V(0.25, 1.4, 1.6), CF(s * 1.35, 10.6, -3.6) * ang(0, 0, s * -25), c.trim)
		W(m, "CheekSpike", V(0.25, 0.7, 1.2), CF(s * 1.2, 9.9, -4.4) * ang(0, 0, s * 70), c.bone)
		-- Swept-back horns, longer for horned dragons.
		local len = if horn then 1.8 else 1
		if variant == "tyrant" then
			len = 2.6
		end
		chain(m, "Horn", { V(s * 0.8, 11.5, -3.6), V(s * 1.2, 12.3 + len * 0.3, -2.3), V(s * 1.3, 12.9 + len, -0.9) }, 0.55, 0.25, c.bone)
		if variant == "tyrant" then
			chain(m, "LowerHorn", { V(s * 1.1, 10.6, -3.4), V(s * 2.1, 10.9, -2.2), V(s * 2.5, 11.8, -1.2) }, 0.45, 0.2, c.bone)
		end
	end
	if horn then
		chain(m, "NoseHorn", { V(0, 11, -7.4), V(0, 12, -7.9) }, 0.5, 0.5, c.bone)
	end
	-- A crown of flames for the partner dragon.
	if variant == "partner" then
		for i = -2, 2 do
			local spike = W(m, "CrownFlame", V(0.3, 1.2 - math.abs(i) * 0.2, 0.6), CF(i * 0.45, 12.1 - math.abs(i) * 0.12, -4.3 + math.abs(i) * 0.2) * ang(0, 180, i * -12), c.glow, NEON)
			if i == 0 then
				burn(spike, c, 2)
			end
		end
	end
	eyes(m, CF(0, 11.1, -5.62), 1.5, 0.6, c)
	-- Wings (the tyrant has a second, smaller pair).
	for _, s in { -1, 1 } do
		wing(m, c, s, V(s * 1.8, 8, 0), 1, 0, variant ~= nil)
		if variant == "tyrant" then
			wing(m, c, s, V(s * 1.8, 6.6, 1.8), 0.6, -0.4, true)
		end
	end
	-- Tail, curling up, with a burning tip (a spiked club for the tyrant).
	local tail = { V(0, 5.6, 3), V(0, 4.6, 5.4), V(0, 4.2, 7.8), V(0, 4.6, 10), V(0, 5.8, 11.8) }
	chain(m, "Tail", tail, 1.6, 0.6, c.main)
	for i = 2, #tail - 1 do
		W(m, "TailSpine", V(0.3, 0.9, 1), CF(tail[i] + V(0, 0.9, 0)), c.trim)
	end
	if variant == "tyrant" then
		local club = ball(m, "TailClub", 1.8, tail[#tail], c.dark, ROCK)
		for k = 0, 5 do
			local a = math.rad(k * 60)
			W(m, "ClubSpike", V(0.4, 1, 0.5), CF(tail[#tail]) * ang(math.deg(a), 0, 0) * CF(0, 1, 0), c.bone)
		end
		cracks(m, club, 3, c.glow, 3)
		burn(club, c, 3)
	else
		local tailTip = ball(m, "TailTip", 1, tail[#tail], c.glow, NEON)
		burn(tailTip, c, 3)
	end
end

-- A baby dragon, half out of its egg: big head, round belly, stubby wings.
local function hatchling(m: Model, c: Palette, _spec: Spec)
	-- Egg shell around the hips, with jagged broken edges.
	local shell = ball(m, "EggShell", 4.4, V(0, 1.9, 0.4), SHELL)
	shell.Material = Enum.Material.SmoothPlastic
	for i = 0, 9 do
		local a = math.rad(i * 36)
		W(m, "ShellEdge", V(0.9, 1 + (i % 2) * 0.5, 0.25), CF(math.sin(a) * 2, 3.7 + (i % 2) * 0.25, 0.4 + math.cos(a) * 2) * ang(0, math.deg(a), 0), SHELL)
	end
	for _, s in { -1, 1 } do
		P(m, "ShellSpot", V(0.9, 0.7, 0.1), CF(s * 1.3, 2, -1.5) * ang(0, s * 30, 15), c.trim)
	end
	-- A loose piece of shell on the ground.
	W(m, "ShellPiece", V(1.4, 0.4, 1.2), CF(2.8, 0.2, -1.4) * ang(0, 35, 0), SHELL)
	-- Round body and belly.
	ball(m, "Body", 3.4, V(0, 4.3, 0.3), c.main)
	ball(m, "Belly", 2.6, V(0, 4.1, -0.7), c.belly)
	local core = ball(m, "Core", 0.6, V(0, 4.4, -1.95), c.glow, NEON)
	glow(core, c.glow, 8, 1.2)
	aura(core, c, 5)
	-- Little arms reaching forward.
	for _, s in { -1, 1 } do
		limb(m, "Arm", V(s * 1.3, 4.8, -0.8), V(s * 1.6, 4, -2), 0.6, 0.6, c.main)
		claws(m, CF(s * 1.6, 3.9, -2.1), 2, 0.25, 0.4, c)
	end
	-- Big head.
	local head = ball(m, "Head", 3, V(0, 7, -0.6), c.main)
	P(m, "Snout", V(1.6, 1, 1.6), CF(0, 6.6, -2.3), c.main)
	P(m, "Jaw", V(1.4, 0.4, 1.4), CF(0, 5.95, -2.1) * ang(8, 0, 0), c.belly)
	P(m, "Mouth", V(1.2, 0.15, 1.2), CF(0, 6.15, -2.3), c.glow, NEON)
	for _, s in { -1, 1 } do
		-- Big shiny eyes.
		ball(m, "EyeWhite", 1, V(s * 0.65, 7.4, -1.85), Color3.new(1, 1, 1))
		ball(m, "Pupil", 0.6, V(s * 0.65, 7.4, -2.25), BLACK)
		ball(m, "Shine", 0.22, V(s * 0.55, 7.55, -2.55), Color3.new(1, 1, 1), NEON)
		P(m, "Nostril", V(0.18, 0.14, 0.1), CF(s * 0.35, 6.85, -3.12), c.dark)
		chain(m, "HornNub", { V(s * 0.7, 8.2, -0.4), V(s * 0.95, 8.9, 0.1) }, 0.4, 0.4, c.bone)
		-- Stubby wings.
		local shoulder = V(s * 1.4, 5.6, 1.1)
		local tip = V(s * 3.6, 7, 1.8)
		limb(m, "WingBone", shoulder, tip, 0.35, 0.35, c.dark)
		local skin = limb(m, "WingSkin", shoulder + V(0, -0.5, 0.3), tip + V(-s * 0.4, -1.4, 0.3), 1.6, 0.12, c.trim, FABRIC)
		skin.Transparency = 0.05
	end
	-- A tuft of flame on top of the head.
	local tuft = W(m, "HeadFlame", V(0.4, 1, 0.8), CF(0, 8.6, -0.5) * ang(0, 180, 0), c.glow, NEON)
	burn(tuft, c, 1.5)
	-- Short tail curling out of the shell.
	chain(m, "Tail", { V(0, 3.4, 2), V(0, 3.2, 3.4), V(0.6, 3.6, 4.4) }, 0.8, 0.4, c.main)
	ball(m, "TailTip", 0.5, V(0.6, 3.7, 4.6), c.glow, NEON)
	local _ = head
end

-- A wyvern: no front legs, big wings with grasping claws, long whip tail.
local function wyvern(m: Model, c: Palette, _spec: Spec)
	-- Powerful hind legs, crouched.
	for _, s in { -1, 1 } do
		limb(m, "Thigh", V(s * 1.5, 6.2, 1.4), V(s * 1.9, 4, -0.4), 2.2, 2.4, c.main)
		limb(m, "Shin", V(s * 1.9, 4, -0.4), V(s * 1.8, 1.4, 1.6), 1.2, 1.2, c.dark)
		limb(m, "Ankle", V(s * 1.8, 1.4, 1.6), V(s * 1.8, 0.5, 0.4), 0.9, 0.9, c.dark)
		P(m, "Foot", V(1.8, 0.6, 2.4), CF(s * 1.8, 0.3, -0.4), c.dark)
		claws(m, CF(s * 1.8, 0.3, -1.6), 3, 0.55, 1.2, c)
	end
	-- Leaning body.
	P(m, "Body", V(3.2, 3, 5.4), CF(0, 6.6, 0.8) * ang(-15, 0, 0), c.main)
	ball(m, "Chest", 3.6, V(0, 7.6, -1.4), c.main)
	for i = 0, 4 do
		P(m, "BellyPlate", V(2.2 - i * 0.2, 0.5, 0.35), CF(0, 5.6 + i * 0.75, -2.6 + i * 0.05) * ang(-20, 0, 0), c.belly)
	end
	local core = ball(m, "Core", 0.9, V(0, 7.9, -3.1), c.glow, NEON)
	glow(core, c.glow, 11, 1.4)
	aura(core, c, 7)
	for i = 0, 5 do
		W(m, "Spine", V(0.35, 1.3 - i * 0.12, 1.1), CF(0, 9.1 - i * 0.35, -1.4 + i * 1), c.trim)
	end
	-- Long S-shaped neck and a narrow head with a blade-like crest.
	chain(m, "Neck", { V(0, 8.4, -2.4), V(0, 10, -3.6), V(0, 11.6, -3.4), V(0, 12.6, -4.4) }, 1.6, 1.1, c.main)
	P(m, "Skull", V(1.8, 1.6, 2.4), CF(0, 12.9, -5.2), c.main)
	P(m, "Snout", V(1.3, 0.9, 2.6), CF(0, 12.6, -7.4) * ang(-5, 0, 0), c.main)
	P(m, "Jaw", V(1.2, 0.4, 2.8), CF(0, 11.9, -7) * ang(15, 0, 0), c.dark)
	P(m, "MouthGlow", V(1, 0.25, 2.2), CF(0, 12.2, -7) * ang(8, 0, 0), c.glow, NEON)
	for _, s in { -1, 1 } do
		for i = 0, 3 do
			W(m, "Tooth", V(0.15, 0.4, 0.2), CF(s * 0.5, 12.05, -6.2 - i * 0.55) * ang(180, 0, 0), c.bone)
		end
		chain(m, "Horn", { V(s * 0.6, 13.6, -4.6), V(s * 0.8, 14.2, -3.4), V(s * 0.9, 14.4, -2.2) }, 0.4, 0.2, c.bone)
	end
	W(m, "Crest", V(0.3, 1.6, 2.6), CF(0, 14.1, -4.6) * ang(0, 0, 0), c.trim)
	eyes(m, CF(0, 13.2, -6.42), 1.1, 0.5, c)
	-- Wings held high and wide; the wrist claws ("pyre claws") burn.
	for _, s in { -1, 1 } do
		local shoulder = V(s * 1.5, 9, -0.6)
		local wrist = V(s * 5.4, 13.4, -0.2)
		local tip = V(s * 11.2, 12.6, 1.6)
		limb(m, "WingArm", shoulder, wrist, 0.8, 0.8, c.dark)
		limb(m, "WingHand", wrist, tip, 0.5, 0.5, c.dark)
		for k = 0, 2 do
			local claw = W(m, "PyreClaw", V(0.35, 1.3, 0.6), CF(wrist + V(s * (k - 1) * 0.35, 0.3, -0.6)) * ang(-40, 0, 0), c.glow, NEON)
			if k == 1 then
				burn(claw, c, 2)
			end
		end
		local fingers = { tip, V(s * 10.4, 6.8, 3.4), V(s * 7.4, 5.4, 3.8), V(s * 3.6, 6, 2.8) }
		for i, f in fingers do
			local from = if i == 4 then shoulder else wrist
			local skin = limb(m, "WingSkin", from, f, 3, 0.15, c.trim, FABRIC)
			skin.Transparency = 0.05
			if i < 4 then
				limb(m, "WingFinger", wrist, f, 0.28, 0.28, c.dark)
			end
		end
	end
	-- Whip tail with a flat, burning blade at the end.
	local tail = { V(0, 6, 3.2), V(0, 5, 5.6), V(0, 4.6, 8), V(0, 5, 10.4), V(0, 6.2, 12.4), V(0, 7.8, 13.4) }
	chain(m, "Tail", tail, 1.3, 0.4, c.main)
	local blade = diamond(m, "TailBlade", 1.6, 0.25, CF(tail[#tail]) * ang(0, 90, 0), c.glow, NEON)
	burn(blade, c, 2.5)
end

-- Public -----------------------------------------------------------------------------------------

local BUILDERS: { [string]: (Model, Palette, Spec) -> () } = {
	Drake = drake,
	Hatchling = hatchling,
	Wyvern = wyvern,
}

-- True when `shape` has a builder (the tests use this).
function Monsters.has(shape: string): boolean
	return BUILDERS[shape] ~= nil
end

-- Builds a monster into a new model (feet at the origin, facing -Z), unscaled.
function Monsters.build(spec: Spec, realm: string?, name: string?): Model
	local model = ModelParts.newModel(name or spec.shape)
	local palette = ModelParts.tinted(ModelParts.palette(realm), spec.colors)
	local builder = BUILDERS[spec.shape] or BUILDERS.Drake
	builder(model, palette, spec)
	return model
end

return Monsters
