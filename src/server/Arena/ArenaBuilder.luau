--!strict
--[[
	ArenaBuilder (ModuleScript)
	Studio location: ServerScriptService > Server > Arena > ArenaBuilder

	Builds one duel arena out of parts: a stone floor over water, a raised
	podium for each Clasher at each end, three monster pads (Left, Center,
	Right) in front of each podium, a Gear stand beside each podium, pillars
	with torches, and invisible marker parts that say where everything goes.

	Layout seen from above (Clasher 1 at the bottom, looking up the arena):

	          [ Clasher 2 podium ] [Gear 2]
	       Right 2     Center 2     Left 2
	      ------------- middle line -------------
	        Left 1     Center 1     Right 1
	          [ Clasher 1 podium ] [Gear 1]

	Each Clasher's Left and Right are from their own point of view, so the two
	sides mirror each other.

	Markers (inside the arena's "Markers" folder, all invisible):
	  Clasher1, Clasher2          where each Clasher stands (feet), facing the other
	  Pad1_Left ... Pad2_Right    the monster spots (feet), facing the opponent
	  Gear1, Gear2                where the Gear floats
	  Nameplate1, Nameplate2      Life and name signs above each Clasher
	  Camera1, Camera2            the camera view for each Clasher (read by the client)
]]

local ArenaBuilder = {}

-- Distances in studs. Change these to resize the arena.
local LAYOUT = table.freeze({
	podiumDistance = 36, -- centre of the arena to each podium
	podiumHeight = 10, -- the Clashers stand this high above the floor
	padForward = 20, -- podium to the row of monster pads
	padSpacing = 16, -- gap between Left, Center and Right pads
	padSize = 11,
	gearSide = 10, -- the Gear stand is this far to the Clasher's right
	gearHeight = 11,
	floorWidth = 76,
	floorLength = 100,
	cameraBack = 14, -- the camera sits this far behind the Clasher...
	cameraUp = 24, -- ...and this high above the floor
})
ArenaBuilder.LAYOUT = LAYOUT

local STONE = Color3.fromRGB(120, 118, 128)
local STONE_DARK = Color3.fromRGB(84, 82, 92)
local WATER = Color3.fromRGB(44, 118, 168)
-- Clasher 1 glows blue, Clasher 2 glows red, so you can always tell sides apart.
local SIDE_COLORS = { Color3.fromRGB(70, 160, 255), Color3.fromRGB(255, 90, 80) }
ArenaBuilder.SIDE_COLORS = SIDE_COLORS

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

local function marker(parent: Instance, name: string, cf: CFrame)
	local p = part(parent, name, Vector3.new(1, 1, 1), cf, Color3.new(1, 1, 1))
	p.Transparency = 1
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
end

-- A flat disc (Roblox cylinders lie along X, so turn it upright).
local function disc(parent: Instance, name: string, diameter: number, thickness: number, center: Vector3, color: Color3, material: Enum.Material): Part
	local p = part(parent, name, Vector3.new(thickness, diameter, diameter), CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90)), color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- The frame for one Clasher's side: at their podium (floor level), looking at the opponent.
function ArenaBuilder.sideFrame(origin: CFrame, side: number): CFrame
	local z = if side == 1 then -LAYOUT.podiumDistance else LAYOUT.podiumDistance
	return origin * CFrame.lookAt(Vector3.new(0, 0, z), Vector3.new(0, 0, 0))
end

local PAD_X: { [string]: number } = { Left = -1, Center = 0, Right = 1 }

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
	pad2.PaddingTop = UDim.new(0.36, 0)
	pad2.PaddingBottom = UDim.new(0.36, 0)
	pad2.Parent = l
end

local function nameplate(parent: Instance, name: string, cf: CFrame, color: Color3)
	local anchor = part(parent, name, Vector3.new(1, 1, 1), cf, Color3.new(1, 1, 1))
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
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

local function torch(parent: Instance, at: Vector3)
	part(parent, "Pillar", Vector3.new(4, 26, 4), CFrame.new(at + Vector3.new(0, 7, 0)), STONE_DARK)
	part(parent, "PillarCap", Vector3.new(5.5, 1.5, 5.5), CFrame.new(at + Vector3.new(0, 20.5, 0)), STONE)
	local flame = part(parent, "Flame", Vector3.new(2, 2, 2), CFrame.new(at + Vector3.new(0, 22.2, 0)), Color3.fromRGB(255, 170, 70), Enum.Material.Neon)
	flame.CanCollide = false
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 180, 110)
	light.Range = 40
	light.Brightness = 2
	light.Parent = flame
	local fire = Instance.new("Fire")
	fire.Size = 4
	fire.Heat = 6
	fire.Parent = flame
end

local function buildSide(arena: Model, markers: Folder, origin: CFrame, side: number)
	local frame = ArenaBuilder.sideFrame(origin, side)
	local color = SIDE_COLORS[side]
	local h = LAYOUT.podiumHeight

	-- Podium the Clasher stands on, with steps down to the floor in front.
	part(arena, `Podium{side}`, Vector3.new(14, h, 14), frame * CFrame.new(0, h / 2, 0), STONE)
	-- A glowing band around the podium's top edge (just below the top, so only the sides glow).
	part(arena, `PodiumTrim{side}`, Vector3.new(14.6, 0.6, 14.6), frame * CFrame.new(0, h - 0.7, 0), color, Enum.Material.Neon)
	for step = 1, 4 do
		local height = h * (4 - step) / 4
		if height > 0 then
			part(arena, `Step{side}_{step}`, Vector3.new(8, height, 1.8), frame * CFrame.new(0, height / 2, -7 - (step - 1) * 1.8 - 0.9), STONE_DARK)
		end
	end
	-- Nothing tall goes behind the podium: the camera sits there.

	-- Gear stand to the Clasher's right.
	local gearX = LAYOUT.gearSide
	part(arena, `GearStand{side}`, Vector3.new(3, 7, 3), frame * CFrame.new(gearX, 3.5, 0), STONE)
	disc(arena, `GearGlow{side}`, 3.6, 0.4, (frame * CFrame.new(gearX, 7.1, 0)).Position, color, Enum.Material.Neon)

	-- Monster pads.
	for ref, sign in PAD_X do
		local cf = frame * CFrame.new(sign * LAYOUT.padSpacing, 0, -LAYOUT.padForward)
		disc(arena, `PadRing{side}_{ref}`, LAYOUT.padSize + 1.4, 0.8, (cf * CFrame.new(0, 0.3, 0)).Position, color, Enum.Material.Neon)
		local pad = disc(arena, `Pad{side}_{ref}`, LAYOUT.padSize, 1, (cf * CFrame.new(0, 0.6, 0)).Position, STONE, Enum.Material.Marble)
		slotLabel(pad, string.upper(ref), color)
		marker(markers, `Pad{side}_{ref}`, cf * CFrame.new(0, 1.1, 0))
	end

	marker(markers, `Clasher{side}`, frame * CFrame.new(0, h, 0))
	marker(markers, `Gear{side}`, frame * CFrame.new(gearX, LAYOUT.gearHeight, 0))
	nameplate(markers, `Nameplate{side}`, frame * CFrame.new(0, h + 8, 0), color)

	-- Camera: behind and above the podium, looking past the Clasher at the far side.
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

	-- Water all around, and a floor under the water so it looks deep but is not a void.
	local water = part(arena, "Water", Vector3.new(360, 1, 360), origin * CFrame.new(0, -5, 0), WATER, Enum.Material.Glass)
	water.Transparency = 0.25
	water.Reflectance = 0.15
	water.CanCollide = false
	part(arena, "Seabed", Vector3.new(360, 2, 360), origin * CFrame.new(0, -16, 0), Color3.fromRGB(28, 60, 80), Enum.Material.Sand)

	-- The stone floor.
	part(arena, "Floor", Vector3.new(LAYOUT.floorWidth, 14, LAYOUT.floorLength), origin * CFrame.new(0, -7, 0), STONE)
	part(arena, "FloorEdge", Vector3.new(LAYOUT.floorWidth + 4, 12, LAYOUT.floorLength + 4), origin * CFrame.new(0, -8.2, 0), STONE_DARK)
	part(arena, "MiddleLine", Vector3.new(LAYOUT.floorWidth - 6, 0.2, 0.8), origin * CFrame.new(0, 0.05, 0), Color3.fromRGB(255, 220, 120), Enum.Material.Neon)

	-- Pillars with torches at the corners.
	local hx, hz = LAYOUT.floorWidth / 2 - 4, LAYOUT.floorLength / 2 - 4
	for _, x in { -hx, hx } do
		for _, z in { -hz, 0, hz } do
			torch(arena, (origin * CFrame.new(x, 0, z)).Position)
		end
	end

	for side = 1, 2 do
		buildSide(arena, markers, origin, side)
	end

	local field = Instance.new("Folder")
	field.Name = "Field" -- monster and Gear models go here
	field.Parent = arena

	return arena
end

return ArenaBuilder
