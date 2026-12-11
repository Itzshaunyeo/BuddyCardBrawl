--!strict
--[[
	ArenaBuilder (ModuleScript)
	Studio location: ServerScriptService > Server > Arena > ArenaBuilder

	Builds one duel arena out of parts: a closed stone colosseum with a
	duel stage in the middle.

	  - The stage: a raised stone platform with tile lines and a glowing
	    emblem in the middle, surrounded by a moat of water. A bridge runs
	    from each gate to each end of the stage.
	  - Each end of the stage has a Clasher's podium (stepped, with glowing
	    pillars), three monster pads (Left, Center, Right) in front of it and
	    a Gear stand to the Clasher's right.
	  - Around it all: an inner wall, seven tiers of seats full of cheering
	    spectators, a tall outer wall with arches and banners, sun shades
	    along the top, braziers with real fire, and a big gatehouse behind
	    each Clasher.

	Layout seen from above (Clasher 1 at the bottom, looking up the arena):

	                 [ Gate 2 ]
	          [ Clasher 2 podium ] [Gear 2]
	       Right 2     Center 2     Left 2
	      ------------- middle line -------------
	        Left 1     Center 1     Right 1
	          [ Clasher 1 podium ] [Gear 1]
	                 [ Gate 1 ]

	Each Clasher's Left and Right are from their own point of view, so the two
	sides mirror each other.

	Markers (inside the arena's "Markers" folder, all invisible):
	  Clasher1, Clasher2          where each Clasher stands (feet), facing the other
	  Pad1_Left ... Pad2_Right    the monster spots (feet), facing the opponent
	  Gear1, Gear2                where the Gear floats
	  Nameplate1, Nameplate2      Life and name signs above each Clasher
	  Camera1, Camera2            the normal camera view for each Clasher
	  Center                      the middle of the stage (for wide camera shots)
]]

local ArenaBuilder = {}

-- Distances in studs. Change these to resize the arena.
local LAYOUT = table.freeze({
	podiumDistance = 58, -- centre of the arena to each podium
	podiumHeight = 10, -- the Clashers stand this high above the floor
	padForward = 28, -- podium to the row of monster pads
	padSpacing = 28, -- gap between Left, Center and Right pads (monsters are shrunk to fit inside this)
	padSize = 15,
	gearSide = 13, -- the Gear stand is this far to the Clasher's right
	gearHeight = 11,
	stageWidth = 116,
	stageLength = 156,
	cameraBack = 18, -- the normal camera sits this far behind the Clasher...
	cameraUp = 30, -- ...and this high above the floor

	-- The colosseum around the stage
	wallRadius = 108, -- inner wall (edge of the moat)
	segments = 60, -- pieces around the circle
	tiers = 9, -- rows of seats
	tierDepth = 4,
	tierRise = 3.4,
	gateHalfAngle = 9, -- degrees either side of each gate left open for the gatehouse
	outerHeight = 60,
})
ArenaBuilder.LAYOUT = LAYOUT

local STONE = Color3.fromRGB(196, 184, 160)
local STONE_DARK = Color3.fromRGB(122, 112, 100)
local WATER = Color3.fromRGB(40, 120, 160)
local GOLD = Color3.fromRGB(255, 196, 80)
local IRON = Color3.fromRGB(58, 58, 64)
local WOOD = Color3.fromRGB(110, 74, 46)

-- Clasher 1 glows blue, Clasher 2 glows red, so you can always tell sides apart.
local SIDE_COLORS = { Color3.fromRGB(70, 160, 255), Color3.fromRGB(255, 90, 80) }
ArenaBuilder.SIDE_COLORS = SIDE_COLORS

local SHIRTS = {
	Color3.fromRGB(200, 60, 60),
	Color3.fromRGB(60, 110, 200),
	Color3.fromRGB(240, 200, 70),
	Color3.fromRGB(80, 170, 90),
	Color3.fromRGB(230, 230, 230),
	Color3.fromRGB(150, 80, 180),
	Color3.fromRGB(240, 140, 50),
	Color3.fromRGB(40, 40, 50),
}
local SKINS = {
	Color3.fromRGB(255, 220, 180),
	Color3.fromRGB(230, 180, 130),
	Color3.fromRGB(180, 125, 85),
	Color3.fromRGB(120, 80, 55),
}

-- Part helpers -------------------------------------------------------------------------------------

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Slate
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A part you can see but never bump into or click.
local function deco(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = part(parent, name, size, cf, color, material)
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	return p
end

local function wedge(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Size = size
	w.CFrame = cf
	w.Color = color
	w.Material = material or Enum.Material.Slate
	w.Anchored = true
	w.CanCollide = false
	w.CanTouch = false
	w.CanQuery = false
	w.Parent = parent
	return w
end

local function marker(parent: Instance, name: string, cf: CFrame)
	local p = deco(parent, name, Vector3.new(1, 1, 1), cf, Color3.new(1, 1, 1))
	p.Transparency = 1
end

-- A flat disc lying on the ground (Roblox cylinders lie along X, so turn it upright).
local function disc(parent: Instance, name: string, diameter: number, thickness: number, center: Vector3, color: Color3, material: Enum.Material): Part
	local p = part(parent, name, Vector3.new(thickness, diameter, diameter), CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90)), color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function light(parent: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
end

local function embers(parent: BasePart, rate: number)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Embers"
	e.Color = ColorSequence.new(Color3.fromRGB(255, 200, 90), Color3.fromRGB(255, 90, 30))
	e.LightEmission = 1
	e.Size = NumberSequence.new(0.25, 0)
	e.Lifetime = NumberRange.new(1, 2)
	e.Rate = rate
	e.Speed = NumberRange.new(3, 6)
	e.SpreadAngle = Vector2.new(25, 25)
	e.Acceleration = Vector3.new(0, 2, 0)
	e.Parent = parent
end

-- A stone bowl on a stand, full of fire. `at` is the floor under it.
local function brazier(parent: Instance, at: CFrame, height: number, withLight: boolean)
	deco(parent, "BrazierBase", Vector3.new(3, 1, 3), at * CFrame.new(0, 0.5, 0), STONE_DARK)
	deco(parent, "BrazierStem", Vector3.new(1.2, height, 1.2), at * CFrame.new(0, height / 2 + 1, 0), IRON, Enum.Material.Metal)
	local bowl = deco(parent, "BrazierBowl", Vector3.new(1.6, 4, 4), at * CFrame.new(0, height + 1.6, 0) * CFrame.Angles(0, 0, math.rad(90)), IRON, Enum.Material.Metal)
	bowl.Shape = Enum.PartType.Cylinder
	local coals = deco(parent, "Coals", Vector3.new(0.4, 3.4, 3.4), at * CFrame.new(0, height + 2.4, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 120, 40), Enum.Material.Neon)
	coals.Shape = Enum.PartType.Cylinder
	local fire = Instance.new("Fire")
	fire.Size = 6
	fire.Heat = 9
	fire.Color = Color3.fromRGB(255, 150, 60)
	fire.SecondaryColor = Color3.fromRGB(255, 60, 20)
	fire.Parent = coals
	embers(coals, 6)
	if withLight then
		light(coals, Color3.fromRGB(255, 170, 100), 34, 2.2)
	end
end

-- A frame on the circle: `angle` 0 points at +Z (gate 2), facing the centre.
local function onCircle(origin: CFrame, angle: number, radius: number, y: number): CFrame
	local pos = Vector3.new(math.sin(angle) * radius, y, math.cos(angle) * radius)
	return origin * CFrame.lookAt(pos, Vector3.new(0, y, 0))
end

local function nearGate(angle: number, extraDegrees: number): boolean
	local d = math.deg(angle) % 360
	local limit = LAYOUT.gateHalfAngle + extraDegrees
	return d < limit or d > 360 - limit or math.abs(d - 180) < limit
end

local function slotLabel(pad: BasePart, text: string, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Right -- the top of an upright cylinder
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.LightInfluence = 0
	gui.Parent = pad
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.Text = text
	l.TextColor3 = color
	l.TextTransparency = 0.35
	l.Font = Enum.Font.GothamBlack
	l.TextScaled = true
	l.Parent = gui
	local pad2 = Instance.new("UIPadding")
	pad2.PaddingTop = UDim.new(0.38, 0)
	pad2.PaddingBottom = UDim.new(0.38, 0)
	pad2.Parent = l
end

local function nameplate(parent: Instance, name: string, cf: CFrame, color: Color3)
	local anchor = deco(parent, name, Vector3.new(1, 1, 1), cf, Color3.new(1, 1, 1))
	anchor.Transparency = 1
	local gui = Instance.new("BillboardGui")
	gui.Name = "Sign"
	gui.Size = UDim2.fromOffset(170, 48) -- fixed size on screen, so the near one is not huge
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 400
	gui.Parent = anchor
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.fromScale(1, 0.45)
	title.Font = Enum.Font.GothamBold
	title.TextScaled = true
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextStrokeTransparency = 0.4
	title.Text = ""
	title.Parent = gui
	local life = Instance.new("TextLabel")
	life.Name = "Life"
	life.BackgroundTransparency = 1
	life.Position = UDim2.fromScale(0, 0.45)
	life.Size = UDim2.fromScale(1, 0.55)
	life.Font = Enum.Font.GothamBlack
	life.TextScaled = true
	life.TextColor3 = color
	life.TextStrokeTransparency = 0.3
	life.Text = ""
	life.Parent = gui
end

-- The stage ----------------------------------------------------------------------------------------

local function buildStage(arena: Model, origin: CFrame)
	local w, l = LAYOUT.stageWidth, LAYOUT.stageLength
	local stage = Instance.new("Model")
	stage.Name = "Stage"
	stage.Parent = arena

	part(stage, "StageTop", Vector3.new(w, 4, l), origin * CFrame.new(0, -2, 0), STONE, Enum.Material.Slate)
	part(stage, "StageBase", Vector3.new(w + 4, 10, l + 4), origin * CFrame.new(0, -8, 0), STONE_DARK, Enum.Material.Slate)
	-- A carved lip around the top edge.
	for _, x in { -1, 1 } do
		deco(stage, "EdgeLip", Vector3.new(1.4, 1, l + 1.4), origin * CFrame.new(x * (w / 2 + 0.2), -0.3, 0), STONE_DARK, Enum.Material.Slate)
	end
	for _, z in { -1, 1 } do
		deco(stage, "EdgeLip", Vector3.new(w + 1.4, 1, 1.4), origin * CFrame.new(0, -0.3, z * (l / 2 + 0.2)), STONE_DARK, Enum.Material.Slate)
	end
	-- Tile lines.
	for x = -w / 2 + 9.5, w / 2 - 9.5, 9.5 do
		deco(stage, "TileLine", Vector3.new(0.25, 0.1, l - 2), origin * CFrame.new(x, 0.02, 0), STONE_DARK, Enum.Material.Slate)
	end
	for z = -l / 2 + 10, l / 2 - 10, 10 do
		deco(stage, "TileLine", Vector3.new(w - 2, 0.1, 0.25), origin * CFrame.new(0, 0.02, z), STONE_DARK, Enum.Material.Slate)
	end
	-- Middle line, in gold.
	deco(stage, "MiddleLine", Vector3.new(w - 4, 0.12, 0.8), origin * CFrame.new(0, 0.05, 0), GOLD, Enum.Material.Neon)

	-- The emblem in the middle: rings, a four-point star and eight rays.
	local center = origin.Position
	local function flat(name: string, d: number, y: number, color: Color3, material: Enum.Material)
		local p = disc(stage, name, d, 0.16, center + Vector3.new(0, y, 0), color, material)
		p.CanCollide = false
		p.CanQuery = false
	end
	flat("EmblemOuter", 22, 0.04, GOLD, Enum.Material.Neon)
	flat("EmblemOuterFill", 20.6, 0.06, STONE_DARK, Enum.Material.Slate)
	flat("EmblemInner", 12, 0.08, GOLD, Enum.Material.Neon)
	flat("EmblemInnerFill", 10.8, 0.1, STONE, Enum.Material.Marble)
	for i = 0, 7 do
		local a = math.rad(i * 45 + 22.5)
		local len = if i % 2 == 0 then 4 else 2.6
		deco(stage, "EmblemRay", Vector3.new(0.35, 0.2, len), origin * CFrame.Angles(0, a, 0) * CFrame.new(0, 0.1, 6 + len / 2 + 0.4), GOLD, Enum.Material.Neon)
	end
	for i = 0, 3 do
		deco(stage, "EmblemStar", Vector3.new(1.6, 0.24, 7), origin * CFrame.Angles(0, math.rad(i * 90), 0) * CFrame.new(0, 0.12, 2.4) * CFrame.Angles(0, math.rad(45), 0), SIDE_COLORS[(i % 2) + 1], Enum.Material.Neon)
	end
	local gem = deco(stage, "EmblemGem", Vector3.new(1.6, 1.6, 1.6), origin * CFrame.new(0, 1.2, 0) * CFrame.Angles(math.rad(45), math.rad(45), 0), GOLD, Enum.Material.Neon)
	light(gem, GOLD, 18, 1)

	-- Braziers at the four corners and the middle of each long side.
	local hx, hz = w / 2 - 3, l / 2 - 3
	for _, x in { -hx, hx } do
		for _, z in { -hz, 0, hz } do
			brazier(stage, origin * CFrame.new(x, 0, z), 7, z == 0)
		end
	end
end

local function buildMoatAndBridges(arena: Model, origin: CFrame)
	local r = LAYOUT.wallRadius
	disc(arena, "MoatFloor", r * 2 + 4, 2, (origin * CFrame.new(0, -16, 0)).Position, Color3.fromRGB(30, 60, 70), Enum.Material.Sand)
	local water = disc(arena, "Water", r * 2 + 2, 1, (origin * CFrame.new(0, -5, 0)).Position, WATER, Enum.Material.Glass)
	water.Transparency = 0.3
	water.Reflectance = 0.2
	water.CanCollide = false
	water.CanQuery = false

	-- A bridge from each gate to each end of the stage.
	local from = LAYOUT.stageLength / 2
	local to = r + 4
	local length = to - from
	for _, sign in { -1, 1 } do
		local mid = sign * (from + length / 2)
		part(arena, "Bridge", Vector3.new(14, 2, length), origin * CFrame.new(0, -1, mid), STONE, Enum.Material.Slate)
		deco(arena, "BridgeUnder", Vector3.new(12, 10, length), origin * CFrame.new(0, -7, mid), STONE_DARK, Enum.Material.Slate)
		for _, x in { -6.6, 6.6 } do
			deco(arena, "BridgeRail", Vector3.new(0.8, 1.6, length), origin * CFrame.new(x, 0.8, mid), STONE_DARK, Enum.Material.Slate)
			for i = 0, 2 do
				local z = sign * (from + 3 + i * (length - 6) / 2)
				deco(arena, "RailPost", Vector3.new(1.4, 3, 1.4), origin * CFrame.new(x, 1.5, z), STONE_DARK, Enum.Material.Slate)
				local lamp = deco(arena, "RailLamp", Vector3.new(0.9, 0.9, 0.9), origin * CFrame.new(x, 3.4, z), GOLD, Enum.Material.Neon)
				lamp.Shape = Enum.PartType.Ball
			end
		end
	end
end

-- The colosseum ------------------------------------------------------------------------------------

local function buildCrowd(seats: Model, frame: CFrame, width: number, rng: Random, side: number?)
	local count = rng:NextInteger(1, 3)
	for i = 1, count do
		if rng:NextNumber() < 0.75 then
			local x = (i - (count + 1) / 2) * (width / count) + rng:NextNumber(-0.4, 0.4)
			local at = frame * CFrame.new(x, 0, 0) * CFrame.Angles(0, math.rad(rng:NextNumber(-15, 15)), 0)
			local shirt = if side and rng:NextNumber() < 0.5 then SIDE_COLORS[side] else SHIRTS[rng:NextInteger(1, #SHIRTS)]
			deco(seats, "Fan", Vector3.new(1.6, 2, 1), at * CFrame.new(0, 1, 0), shirt, Enum.Material.SmoothPlastic)
			local head = deco(seats, "FanHead", Vector3.new(1.1, 1.1, 1.1), at * CFrame.new(0, 2.6, 0), SKINS[rng:NextInteger(1, #SKINS)], Enum.Material.SmoothPlastic)
			head.Shape = Enum.PartType.Ball
			if rng:NextNumber() < 0.12 then
				-- A little flag being waved.
				deco(seats, "FanFlag", Vector3.new(0.15, 3, 0.15), at * CFrame.new(0.9, 3, 0), WOOD, Enum.Material.Wood)
				deco(seats, "FanFlagCloth", Vector3.new(1.4, 0.9, 0.08), at * CFrame.new(1.6, 4, 0), if side then SIDE_COLORS[side] else GOLD, Enum.Material.Fabric)
			end
		end
	end
end

local function buildGatehouse(arena: Model, origin: CFrame, angle: number, side: number)
	local gate = Instance.new("Model")
	gate.Name = `Gate{side}`
	gate.Parent = arena
	local r = LAYOUT.wallRadius
	local base = onCircle(origin, angle, r + 9, -6) -- floor of the gatehouse, facing the centre
	local color = SIDE_COLORS[side]
	local depth = 20
	local height = LAYOUT.outerHeight + 4

	-- Towers either side of the opening.
	for _, x in { -1, 1 } do
		part(gate, "Tower", Vector3.new(9, height, depth), base * CFrame.new(x * 12.5, height / 2, 0), STONE, Enum.Material.Slate)
		deco(gate, "TowerTrim", Vector3.new(10, 1.2, depth + 1), base * CFrame.new(x * 12.5, height - 0.6, 0), STONE_DARK, Enum.Material.Slate)
		for k = 0, 3 do
			deco(gate, "Merlon", Vector3.new(2, 2.4, 2), base * CFrame.new(x * 12.5 + (k - 1.5) * 2.4, height + 1.2, -depth / 2 + 1), STONE, Enum.Material.Slate)
		end
		deco(gate, "TowerBanner", Vector3.new(5, 16, 0.3), base * CFrame.new(x * 12.5, height - 14, -depth / 2 - 0.3), color, Enum.Material.Fabric)
		deco(gate, "TowerBannerTrim", Vector3.new(5.4, 0.6, 0.4), base * CFrame.new(x * 12.5, height - 5.8, -depth / 2 - 0.35), GOLD, Enum.Material.Metal)
		brazier(gate, base * CFrame.new(x * 9.6, 6, -depth / 2 - 2.5), 3, false)
	end
	-- The arch over the opening, and the wall above it with a box for important guests.
	part(gate, "Lintel", Vector3.new(16, 6, depth), base * CFrame.new(0, 25, 0), STONE, Enum.Material.Slate)
	for _, x in { -1, 1 } do
		wedge(gate, "ArchCorner", Vector3.new(depth, 4, 4), base * CFrame.new(x * 6, 20, 0) * CFrame.Angles(0, math.rad(x * 90), math.rad(180)), STONE, Enum.Material.Slate)
	end
	part(gate, "UpperWall", Vector3.new(16, height - 28, depth), base * CFrame.new(0, 28 + (height - 28) / 2, 0), STONE_DARK, Enum.Material.Slate)
	deco(gate, "Balcony", Vector3.new(14, 1, 5), base * CFrame.new(0, 30, -depth / 2 - 2), STONE, Enum.Material.Slate)
	deco(gate, "BalconyRail", Vector3.new(14, 2, 0.6), base * CFrame.new(0, 31.5, -depth / 2 - 4.3), GOLD, Enum.Material.Metal)
	wedge(gate, "Canopy", Vector3.new(16, 3, 6), base * CFrame.new(0, 37, -depth / 2 - 2) * CFrame.Angles(0, math.rad(180), 0), color, Enum.Material.Fabric)
	-- A diamond crest over the arch.
	deco(gate, "Crest", Vector3.new(6, 6, 0.6), base * CFrame.new(0, 25, -depth / 2 - 0.4) * CFrame.Angles(0, 0, math.rad(45)), color, Enum.Material.Metal)
	deco(gate, "CrestGem", Vector3.new(2, 2, 0.8), base * CFrame.new(0, 25, -depth / 2 - 0.6) * CFrame.Angles(0, 0, math.rad(45)), GOLD, Enum.Material.Neon)
	-- The dark tunnel behind the opening, so you never see outside.
	deco(gate, "Tunnel", Vector3.new(16, 22, 2), base * CFrame.new(0, 11, depth / 2), Color3.fromRGB(20, 18, 20), Enum.Material.Slate)
	part(gate, "TunnelFloor", Vector3.new(16, 2, depth), base * CFrame.new(0, 5, 0), STONE_DARK, Enum.Material.Slate)
	-- A raised iron gate.
	for x = -6, 6, 2 do
		deco(gate, "GateBar", Vector3.new(0.4, 8, 0.4), base * CFrame.new(x, 18, -depth / 2 + 2), IRON, Enum.Material.Metal)
	end
	for y = 15, 21, 3 do
		deco(gate, "GateBeam", Vector3.new(14, 0.5, 0.5), base * CFrame.new(0, y, -depth / 2 + 2), IRON, Enum.Material.Metal)
	end
end

local function buildColosseum(arena: Model, origin: CFrame)
	local rng = Random.new(20261211)
	local n = LAYOUT.segments
	local step = 2 * math.pi / n
	local r0 = LAYOUT.wallRadius
	local seats = Instance.new("Model")
	seats.Name = "Seats"
	seats.Parent = arena
	local walls = Instance.new("Model")
	walls.Name = "Walls"
	walls.Parent = arena

	local lastTierRadius = r0 + 3 + LAYOUT.tiers * LAYOUT.tierDepth
	local outerRadius = lastTierRadius + 3

	for k = 0, n - 1 do
		local angle = (k + 0.5) * step
		local gate = nearGate(angle, 0)
		-- The half of the crowd behind each Clasher cheers in that Clasher's colour.
		local half = if math.cos(angle) < 0 then 1 else 2

		if not gate then
			-- Inner wall, rising out of the moat.
			local width = 2 * math.pi * r0 / n + 0.6
			local inner = onCircle(origin, angle, r0 + 1.5, 0)
			part(walls, "InnerWall", Vector3.new(width, 22, 3), inner * CFrame.new(0, -6, 0), STONE, Enum.Material.Slate)
			deco(walls, "InnerWallCap", Vector3.new(width, 1, 4), inner * CFrame.new(0, 5.5, 0), STONE_DARK, Enum.Material.Slate)
			deco(walls, "InnerWallBand", Vector3.new(width, 1.2, 0.3), inner * CFrame.new(0, 2, -1.6), SIDE_COLORS[half], Enum.Material.Fabric)
			if k % 5 == 2 then
				local torch = deco(walls, "WallTorch", Vector3.new(0.8, 1.6, 0.8), inner * CFrame.new(0, 7, -1), Color3.fromRGB(255, 160, 70), Enum.Material.Neon)
				local fire = Instance.new("Fire")
				fire.Size = 3
				fire.Heat = 6
				fire.Parent = torch
			end

			-- Seats, stepping up and back. Every eighth piece is a stairway.
			local stairs = k % 8 == 0
			for t = 0, LAYOUT.tiers - 1 do
				local r = r0 + 3 + t * LAYOUT.tierDepth + LAYOUT.tierDepth / 2
				local top = 6 + (t + 1) * LAYOUT.tierRise
				local w = 2 * math.pi * r / n + 0.6
				local cf = onCircle(origin, angle, r, top)
				local color = if t % 2 == 0 then STONE else Color3.fromRGB(184, 170, 146)
				part(seats, "Tier", Vector3.new(w, LAYOUT.tierRise + 6, LAYOUT.tierDepth), cf * CFrame.new(0, -(LAYOUT.tierRise + 6) / 2, 0), if stairs then STONE_DARK else color, Enum.Material.Slate)
				if stairs then
					deco(seats, "Step", Vector3.new(w * 0.5, LAYOUT.tierRise / 2, LAYOUT.tierDepth / 2), cf * CFrame.new(0, LAYOUT.tierRise / 4, -LAYOUT.tierDepth / 4), STONE, Enum.Material.Slate)
				else
					deco(seats, "SeatEdge", Vector3.new(w, 0.3, 0.6), cf * CFrame.new(0, 0.15, -LAYOUT.tierDepth / 2 + 0.3), WOOD, Enum.Material.Wood)
					buildCrowd(seats, cf * CFrame.new(0, 0, 0.4), w - 1, rng, if t < 4 then half else nil)
				end
			end
		end

		if not nearGate(angle, -2) then
			-- Outer wall with an arch window and a pillar.
			local width = 2 * math.pi * outerRadius / n + 0.6
			local outer = onCircle(origin, angle, outerRadius, 0)
			local h = LAYOUT.outerHeight
			local base = 6 + LAYOUT.tiers * LAYOUT.tierRise
			part(walls, "OuterWallLow", Vector3.new(width, base + 6, 3), outer * CFrame.new(0, (base + 6) / 2 - 6, 0), STONE, Enum.Material.Slate)
			deco(walls, "OuterWallTop", Vector3.new(width, h - base - 8, 3), outer * CFrame.new(0, h - (h - base - 8) / 2, 0), STONE, Enum.Material.Slate)
			deco(walls, "ArchSill", Vector3.new(width, 1, 3.6), outer * CFrame.new(0, base + 0.5, 0), STONE_DARK, Enum.Material.Slate)
			deco(walls, "ArchDark", Vector3.new(width * 0.55, 8, 1), outer * CFrame.new(0, base + 4, 1.2), Color3.fromRGB(40, 36, 40), Enum.Material.Slate)
			deco(walls, "Pillar", Vector3.new(2.2, h + 4, 2.2), outer * CFrame.new(width / 2, h / 2 - 2, -0.6), STONE_DARK, Enum.Material.Slate)
			deco(walls, "Cornice", Vector3.new(width, 1.6, 4.4), outer * CFrame.new(0, h + 0.8, -0.4), STONE_DARK, Enum.Material.Slate)
			-- Sun shades stretched out over the top seats, in the two Clashers' colours.
			if k % 2 == 0 then
				local shade = wedge(walls, "SunShade", Vector3.new(width - 1, 2.5, 12), outer * CFrame.new(0, h - 1.5, -7), if k % 4 == 0 then SIDE_COLORS[half] else Color3.fromRGB(240, 230, 210), Enum.Material.Fabric)
				shade.Transparency = 0.05
				deco(walls, "ShadeRope", Vector3.new(0.2, 0.2, 12.5), outer * CFrame.new(width / 2 - 0.5, h - 0.5, -7) * CFrame.Angles(math.rad(-12), 0, 0), WOOD, Enum.Material.Fabric)
			else
				deco(walls, "WallBanner", Vector3.new(4, 12, 0.25), outer * CFrame.new(0, h - 9, -1.7), if k % 4 == 1 then GOLD else SIDE_COLORS[half], Enum.Material.Fabric)
			end
		end
	end

	buildGatehouse(arena, origin, math.pi, 1) -- behind Clasher 1
	buildGatehouse(arena, origin, 0, 2) -- behind Clasher 2
end

-- Extra detail ------------------------------------------------------------------------------------

-- A giant stone guardian rising out of the moat: a warrior resting both hands on a sword,
-- with glowing eyes in its side's colour.
local function buildStatue(arena: Model, origin: CFrame, angle: number, color: Color3)
	local statue = Instance.new("Model")
	statue.Name = "GuardianStatue"
	statue.Parent = arena
	local base = onCircle(origin, angle, LAYOUT.wallRadius - 7, -6) -- facing the centre
	local marble = Color3.fromRGB(214, 206, 190)
	part(statue, "Plinth", Vector3.new(12, 10, 12), base * CFrame.new(0, 5, 0), STONE_DARK, Enum.Material.Slate)
	deco(statue, "PlinthTrim", Vector3.new(13, 1.2, 13), base * CFrame.new(0, 10.2, 0), GOLD, Enum.Material.Metal)
	deco(statue, "PlinthRune", Vector3.new(6, 0.6, 0.3), base * CFrame.new(0, 6, -6.1), color, Enum.Material.Neon)
	local feet = base * CFrame.new(0, 10.8, 0)
	for _, x in { -1, 1 } do
		deco(statue, "Leg", Vector3.new(2.6, 9, 3), feet * CFrame.new(x * 1.8, 4.5, 0), marble, Enum.Material.Marble)
		deco(statue, "Greave", Vector3.new(2.9, 3, 3.3), feet * CFrame.new(x * 1.8, 1.5, -0.1), STONE, Enum.Material.Slate)
	end
	deco(statue, "Skirt", Vector3.new(6.6, 3, 4), feet * CFrame.new(0, 9.5, 0), STONE, Enum.Material.Slate)
	deco(statue, "Torso", Vector3.new(7, 7, 4.2), feet * CFrame.new(0, 14.5, 0), marble, Enum.Material.Marble)
	deco(statue, "Breastplate", Vector3.new(6, 5, 0.6), feet * CFrame.new(0, 15, -2.2), STONE, Enum.Material.Slate)
	local gem = deco(statue, "ChestGem", Vector3.new(1.4, 1.4, 0.6), feet * CFrame.new(0, 15.5, -2.6) * CFrame.Angles(0, 0, math.rad(45)), color, Enum.Material.Neon)
	light(gem, color, 16, 1)
	for _, x in { -1, 1 } do
		deco(statue, "Pauldron", Vector3.new(3.6, 2.4, 4.6), feet * CFrame.new(x * 4.6, 17.6, 0) * CFrame.Angles(0, 0, math.rad(x * -15)), STONE, Enum.Material.Slate)
		deco(statue, "Arm", Vector3.new(2.2, 6, 2.4), feet * CFrame.new(x * 4.4, 14, -1.2) * CFrame.Angles(math.rad(25), 0, math.rad(x * 12)), marble, Enum.Material.Marble)
	end
	-- The sword, point down, hands on the pommel.
	deco(statue, "Hands", Vector3.new(3.6, 1.8, 2), feet * CFrame.new(0, 11.6, -3.4), marble, Enum.Material.Marble)
	deco(statue, "Guard", Vector3.new(6, 0.8, 1), feet * CFrame.new(0, 10.4, -3.4), GOLD, Enum.Material.Metal)
	deco(statue, "Blade", Vector3.new(1.4, 10, 0.5), feet * CFrame.new(0, 5, -3.4), Color3.fromRGB(190, 196, 206), Enum.Material.Metal)
	deco(statue, "BladeRune", Vector3.new(0.4, 8, 0.55), feet * CFrame.new(0, 5, -3.45), color, Enum.Material.Neon)
	deco(statue, "Pommel", Vector3.new(1.2, 1.2, 1.2), feet * CFrame.new(0, 12.9, -3.4), GOLD, Enum.Material.Metal)
	-- Head with a crested helm and glowing eyes.
	deco(statue, "Head", Vector3.new(3.4, 3.6, 3.4), feet * CFrame.new(0, 20, 0), marble, Enum.Material.Marble)
	deco(statue, "Helm", Vector3.new(3.8, 2, 3.8), feet * CFrame.new(0, 21.4, 0), STONE, Enum.Material.Slate)
	deco(statue, "Crest", Vector3.new(0.8, 2.6, 4.6), feet * CFrame.new(0, 23.4, 0.4), color, Enum.Material.Fabric)
	for _, x in { -1, 1 } do
		deco(statue, "Eye", Vector3.new(0.9, 0.35, 0.2), feet * CFrame.new(x * 0.75, 20.3, -1.75), color, Enum.Material.Neon)
		deco(statue, "Wing", Vector3.new(0.4, 3, 2.4), feet * CFrame.new(x * 2.1, 22, 0.4) * CFrame.Angles(0, 0, math.rad(x * -25)), GOLD, Enum.Material.Metal)
	end
	brazier(statue, base * CFrame.new(-7.5, 10, -2), 2, true)
	brazier(statue, base * CFrame.new(7.5, 10, -2), 2, false)
end

-- Flags on poles along the top of the outer wall.
local function buildFlags(arena: Model, origin: CFrame)
	local flags = Instance.new("Model")
	flags.Name = "Flags"
	flags.Parent = arena
	local n = LAYOUT.segments
	local tiers = LAYOUT.tiers * LAYOUT.tierDepth
	local radius = LAYOUT.wallRadius + 6 + tiers
	for k = 0, n - 1, 3 do
		local angle = k * 2 * math.pi / n
		if not nearGate(angle, 3) then
			local at = onCircle(origin, angle, radius, LAYOUT.outerHeight + 1.6)
			local half = if math.cos(angle) < 0 then 1 else 2
			deco(flags, "Pole", Vector3.new(0.5, 12, 0.5), at * CFrame.new(0, 6, 0), IRON, Enum.Material.Metal)
			local tip = deco(flags, "PoleTip", Vector3.new(0.9, 0.9, 0.9), at * CFrame.new(0, 12.3, 0), GOLD, Enum.Material.Neon)
			tip.Shape = Enum.PartType.Ball
			deco(flags, "Flag", Vector3.new(5, 3, 0.15), at * CFrame.new(2.7, 10, 0) * CFrame.Angles(0, math.rad(8), 0), if k % 2 == 0 then SIDE_COLORS[half] else GOLD, Enum.Material.Fabric)
			deco(flags, "FlagTail", Vector3.new(1.6, 1.6, 0.15), at * CFrame.new(5.6, 10, 0.4) * CFrame.Angles(0, math.rad(14), math.rad(45)), if k % 2 == 0 then SIDE_COLORS[half] else GOLD, Enum.Material.Fabric)
		end
	end
end

-- Rune obelisks along both long sides of the stage, and wide steps up to it at the corners.
local function buildStageDetail(arena: Model, origin: CFrame)
	local detail = Instance.new("Model")
	detail.Name = "StageDetail"
	detail.Parent = arena
	local w, l = LAYOUT.stageWidth, LAYOUT.stageLength
	for _, x in { -1, 1 } do
		for _, z in { -0.3, 0.3 } do
			local at = origin * CFrame.new(x * (w / 2 - 4), 0, z * l)
			local half = if z < 0 then 1 else 2
			part(detail, "ObeliskBase", Vector3.new(5, 2, 5), at * CFrame.new(0, 1, 0), STONE_DARK, Enum.Material.Slate)
			part(detail, "Obelisk", Vector3.new(3, 14, 3), at * CFrame.new(0, 9, 0), STONE, Enum.Material.Marble)
			wedge(detail, "ObeliskTipA", Vector3.new(3, 3, 1.5), at * CFrame.new(0, 17.5, -0.75), STONE, Enum.Material.Marble)
			wedge(detail, "ObeliskTipB", Vector3.new(3, 3, 1.5), at * CFrame.new(0, 17.5, 0.75) * CFrame.Angles(0, math.rad(180), 0), STONE, Enum.Material.Marble)
			for i = 0, 3 do
				deco(detail, "ObeliskRune", Vector3.new(3.1, 0.4, 3.1), at * CFrame.new(0, 4 + i * 3, 0), SIDE_COLORS[half], Enum.Material.Neon)
			end
			local gem = deco(detail, "ObeliskGem", Vector3.new(1.4, 1.4, 1.4), at * CFrame.new(0, 20, 0) * CFrame.Angles(math.rad(45), math.rad(45), 0), SIDE_COLORS[half], Enum.Material.Neon)
			light(gem, SIDE_COLORS[half], 20, 1.2)
		end
	end
	-- A low carved border with a gold inlay running all the way around the stage top.
	for _, x in { -1, 1 } do
		deco(detail, "Inlay", Vector3.new(0.6, 0.12, l - 6), origin * CFrame.new(x * (w / 2 - 2.5), 0.06, 0), GOLD, Enum.Material.Neon)
	end
	for _, z in { -1, 1 } do
		deco(detail, "Inlay", Vector3.new(w - 6, 0.12, 0.6), origin * CFrame.new(0, 0.06, z * (l / 2 - 2.5)), GOLD, Enum.Material.Neon)
	end
	-- Ring of rune stones around the centre emblem.
	for i = 0, 11 do
		local a = math.rad(i * 30)
		local at = origin * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, 17)
		deco(detail, "RuneStone", Vector3.new(2.4, 0.3, 1.2), at * CFrame.new(0, 0.15, 0), if i % 2 == 0 then STONE_DARK else GOLD, if i % 2 == 0 then Enum.Material.Slate else Enum.Material.Neon)
	end
end

-- Each Clasher's end of the stage -----------------------------------------------------------------

-- The frame for one Clasher's side: at their podium (floor level), looking at the opponent.
function ArenaBuilder.sideFrame(origin: CFrame, side: number): CFrame
	local z = if side == 1 then -LAYOUT.podiumDistance else LAYOUT.podiumDistance
	return origin * CFrame.lookAt(Vector3.new(0, 0, z), Vector3.new(0, 0, 0))
end

local PAD_X: { [string]: number } = { Left = -1, Center = 0, Right = 1 }

local function buildSide(arena: Model, markers: Folder, origin: CFrame, side: number)
	local frame = ArenaBuilder.sideFrame(origin, side)
	local color = SIDE_COLORS[side]
	local h = LAYOUT.podiumHeight
	local group = Instance.new("Model")
	group.Name = `Side{side}`
	group.Parent = arena

	local function flat(name: string, d: number, at: CFrame, c: Color3, material: Enum.Material)
		local p = disc(group, name, d, 0.12, at.Position, c, material)
		p.CanCollide = false
		p.CanQuery = false
	end

	-- Podium: stacked blocks, glowing bands, a pillar at each corner.
	part(group, "PodiumBase", Vector3.new(16, 3, 16), frame * CFrame.new(0, 1.5, 0), STONE_DARK, Enum.Material.Slate)
	part(group, "Podium", Vector3.new(13, h - 3, 13), frame * CFrame.new(0, 3 + (h - 3) / 2, 0), STONE, Enum.Material.Slate)
	deco(group, "PodiumBand", Vector3.new(13.4, 0.5, 13.4), frame * CFrame.new(0, 3.6, 0), color, Enum.Material.Neon)
	deco(group, "PodiumTrim", Vector3.new(14, 0.8, 14), frame * CFrame.new(0, h - 0.6, 0), STONE_DARK, Enum.Material.Slate)
	deco(group, "PodiumRim", Vector3.new(14.2, 0.3, 14.2), frame * CFrame.new(0, h - 1.15, 0), color, Enum.Material.Neon)
	flat("PodiumSeal", 7, frame * CFrame.new(0, h + 0.02, 0), color, Enum.Material.Neon)
	flat("PodiumSealFill", 6.2, frame * CFrame.new(0, h + 0.04, 0), STONE_DARK, Enum.Material.Marble)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local at = frame * CFrame.new(x * 6.6, 0, z * 6.6)
			deco(group, "CornerPillar", Vector3.new(1.6, h + 3, 1.6), at * CFrame.new(0, (h + 3) / 2, 0), STONE, Enum.Material.Marble)
			local cap = deco(group, "PillarGem", Vector3.new(1.2, 1.2, 1.2), at * CFrame.new(0, h + 3.8, 0) * CFrame.Angles(math.rad(45), math.rad(45), 0), color, Enum.Material.Neon)
			if z == -1 then
				light(cap, color, 12, 1.2)
			end
		end
	end
	-- Steps down to the stage in front.
	for step = 1, 4 do
		local height = h * (4 - step) / 4
		if height > 0 then
			part(group, `Step{step}`, Vector3.new(7, height, 1.8), frame * CFrame.new(0, height / 2, -6.5 - (step - 1) * 1.8 - 0.9), STONE_DARK, Enum.Material.Slate)
		end
	end

	-- Gear stand to the Clasher's right: a pillar with a glowing cup.
	local gearX = LAYOUT.gearSide
	part(group, "GearStand", Vector3.new(2.6, 7, 2.6), frame * CFrame.new(gearX, 3.5, 0), STONE, Enum.Material.Marble)
	deco(group, "GearStandBase", Vector3.new(3.6, 1, 3.6), frame * CFrame.new(gearX, 0.5, 0), STONE_DARK, Enum.Material.Slate)
	local cup = disc(group, "GearGlow", 3.6, 0.5, (frame * CFrame.new(gearX, 7.2, 0)).Position, color, Enum.Material.Neon)
	cup.CanCollide = false
	light(cup, color, 10, 1)

	-- Monster pads: a glowing ring, a stone disc, an inner rune ring and four crystals.
	for ref, sign in PAD_X do
		local cf = frame * CFrame.new(sign * LAYOUT.padSpacing, 0, -LAYOUT.padForward)
		local size = LAYOUT.padSize
		disc(group, `PadRing_{ref}`, size + 1.4, 0.8, (cf * CFrame.new(0, 0.3, 0)).Position, color, Enum.Material.Neon)
		local pad = disc(group, `Pad_{ref}`, size, 1, (cf * CFrame.new(0, 0.6, 0)).Position, STONE, Enum.Material.Marble)
		flat(`PadRune_{ref}`, size - 2, cf * CFrame.new(0, 1.12, 0), color, Enum.Material.Neon)
		flat(`PadRuneFill_{ref}`, size - 2.6, cf * CFrame.new(0, 1.14, 0), STONE_DARK, Enum.Material.Marble)
		slotLabel(pad, string.upper(ref), color)
		for i = 0, 3 do
			local a = math.rad(i * 90 + 45)
			local at = cf * CFrame.new(math.sin(a) * (size / 2 + 1.3), 1.4, math.cos(a) * (size / 2 + 1.3))
			deco(group, "Crystal", Vector3.new(0.8, 2.2, 0.8), at * CFrame.Angles(math.rad(12), a, 0), color, Enum.Material.Glass).Transparency = 0.2
		end
		marker(markers, `Pad{side}_{ref}`, cf * CFrame.new(0, 1.1, 0))
	end

	marker(markers, `Clasher{side}`, frame * CFrame.new(0, h, 0))
	marker(markers, `Gear{side}`, frame * CFrame.new(gearX, LAYOUT.gearHeight, 0))
	nameplate(markers, `Nameplate{side}`, frame * CFrame.new(0, h + 8, 0), color)

	-- Normal camera: behind and above the podium, looking past the Clasher at the far side.
	local camPos = (frame * CFrame.new(0, LAYOUT.cameraUp, LAYOUT.cameraBack)).Position
	local focus = (frame * CFrame.new(0, -1, -(LAYOUT.podiumDistance + 6))).Position
	marker(markers, `Camera{side}`, CFrame.lookAt(camPos, focus))
end

-- Builds a new arena centred on `origin` and returns it (not yet parented).
function ArenaBuilder.build(origin: CFrame, name: string): Model
	local arena = Instance.new("Model")
	arena.Name = name

	local markers = Instance.new("Folder")
	markers.Name = "Markers"
	markers.Parent = arena
	marker(markers, "Center", origin)

	buildStage(arena, origin)
	buildMoatAndBridges(arena, origin)
	buildColosseum(arena, origin)
	buildStageDetail(arena, origin)
	buildFlags(arena, origin)
	for i = 0, 3 do
		local angle = math.rad(45 + i * 90)
		buildStatue(arena, origin, angle, SIDE_COLORS[if math.cos(angle) < 0 then 1 else 2])
	end
	for side = 1, 2 do
		buildSide(arena, markers, origin, side)
	end

	local field = Instance.new("Folder")
	field.Name = "Field" -- monster and Gear models go here
	field.Parent = arena

	return arena
end

-- Sets up the sky and light for a dramatic late-afternoon duel. Call once.
function ArenaBuilder.setupLighting(lighting: Lighting)
	lighting.ClockTime = 17.4
	lighting.GeographicLatitude = 35
	lighting.Brightness = 2.4
	lighting.Ambient = Color3.fromRGB(70, 62, 78)
	lighting.OutdoorAmbient = Color3.fromRGB(128, 116, 130)
	lighting.EnvironmentDiffuseScale = 1
	lighting.EnvironmentSpecularScale = 1
	lighting.GlobalShadows = true

	local function ensure(className: string, name: string): Instance
		local existing = lighting:FindFirstChild(name)
		if existing then
			return existing
		end
		local made = Instance.new(className)
		made.Name = name
		made.Parent = lighting
		return made
	end
	local atmosphere = ensure("Atmosphere", "ArenaAtmosphere") :: Atmosphere
	atmosphere.Density = 0.3
	atmosphere.Offset = 0.15
	atmosphere.Color = Color3.fromRGB(214, 180, 150)
	atmosphere.Decay = Color3.fromRGB(110, 96, 120)
	atmosphere.Glare = 0.5
	atmosphere.Haze = 1.4
	local bloom = ensure("BloomEffect", "ArenaBloom") :: BloomEffect
	bloom.Intensity = 0.8
	bloom.Size = 28
	bloom.Threshold = 1.4
	local rays = ensure("SunRaysEffect", "ArenaSunRays") :: SunRaysEffect
	rays.Intensity = 0.08
	rays.Spread = 0.8
	local grade = ensure("ColorCorrectionEffect", "ArenaColor") :: ColorCorrectionEffect
	grade.Contrast = 0.12
	grade.Saturation = 0.15
	grade.TintColor = Color3.fromRGB(255, 244, 232)
end

return ArenaBuilder
