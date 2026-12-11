--!strict
--[[
	ArenaService (ModuleScript)
	Studio location: ServerScriptService > Server > Systems > ArenaService

	Shows each duel in 3D. MatchService calls it; it never changes the duel.
	  - When a duel starts it builds an arena (Workspace > Arenas > <UserId>),
	    stands the player's own avatar on the near podium and the Rival Bot's
	    robot on the far podium, facing each other.
	  - After every change it makes the 3D field match the duel: a monster
	    rises onto its pad when called, Gear appears on the stand by its
	    Clasher, rested cards turn sideways, attackers lunge at their target,
	    and destroyed or dismissed cards vanish in a puff.
	  - It also builds a small lobby platform at the world centre, so players
	    have somewhere to stand before their first duel.

	It only looks at the public view of the duel (Rules > Views with no
	viewer), so the 3D scene can never leak a hidden card.

	Every call from MatchService is wrapped in pcall there, so a problem in the
	3D scene can never break a duel.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CardDatabase = require(Shared:WaitForChild("Data"):WaitForChild("CardDatabase")) :: any
local Views = require(Shared:WaitForChild("Rules"):WaitForChild("Views")) :: any

local ArenaFolder = script.Parent.Parent:WaitForChild("Arena")
local ArenaBuilder = require(ArenaFolder:WaitForChild("ArenaBuilder")) :: any
local ModelFactory = require(ArenaFolder:WaitForChild("ModelFactory")) :: any

local ArenaService = {}

local REFS = { "Left", "Center", "Right", "Gear" }
local ARENA_SPACING = 600 -- studs between arenas, so duels never see each other
local FIRST_ARENA_X = 1000

type Shown = {
	uid: string,
	side: number,
	ref: string,
	model: Model,
	rested: boolean,
	home: CFrame, -- where it stands when not rested
}

type Record = {
	player: Player,
	index: number,
	arena: Model,
	markers: Folder,
	field: Folder,
	shown: { [string]: Shown },
	lastAttack: any,
	life: { number },
	names: { string },
	bot: Model?,
}

local records: { [Player]: Record } = {}
local arenasFolder: Folder

-- Small animation helpers ----------------------------------------------------------------------------

-- The tween moving each model right now, so a new move can stop the old one.
local moving: { [Model]: Tween } = setmetatable({}, { __mode = "k" }) :: any

-- Moves a whole model smoothly from one CFrame to another. Starting a new move
-- on the same model stops the old one, so two moves never fight.
local function tweenPivot(model: Model, from: CFrame, to: CFrame, seconds: number, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): Tween
	local previous = moving[model]
	if previous then
		previous:Cancel()
	end
	local alpha = Instance.new("NumberValue")
	alpha.Value = 0
	model:PivotTo(from)
	local conn = alpha.Changed:Connect(function(v)
		if model.Parent then
			model:PivotTo(from:Lerp(to, v))
		end
	end)
	local tween = TweenService:Create(alpha, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), { Value = 1 })
	moving[model] = tween
	tween.Completed:Once(function(playbackState)
		conn:Disconnect()
		alpha:Destroy()
		if moving[model] == tween then
			moving[model] = nil
		end
		if playbackState == Enum.PlaybackState.Completed and model.Parent then
			model:PivotTo(to)
		end
	end)
	tween:Play()
	return tween
end

local function markerCFrame(record: Record, name: string): CFrame
	local m = record.markers:FindFirstChild(name) :: BasePart?
	return if m then m.CFrame else record.arena:GetPivot()
end

local function spotFor(record: Record, side: number, ref: string): CFrame
	if ref == "Gear" then
		return markerCFrame(record, `Gear{side}`)
	end
	return markerCFrame(record, `Pad{side}_{ref}`)
end

-- A column of light that fades out, used when something is called.
local function beam(record: Record, at: CFrame, color: Color3, width: number)
	local p = Instance.new("Part")
	p.Name = "SummonBeam"
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(30, width, width)
	p.CFrame = at * CFrame.new(0, 15, 0) * CFrame.Angles(0, 0, math.rad(90))
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Transparency = 0.3
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = record.field
	local tween = TweenService:Create(p, TweenInfo.new(0.9), { Transparency = 1, Size = Vector3.new(30, 0.5, 0.5) })
	tween.Completed:Once(function()
		p:Destroy()
	end)
	tween:Play()
end

local function puff(record: Record, at: Vector3, color: Color3)
	local p = Instance.new("Part")
	p.Name = "Puff"
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(2, 2, 2)
	p.Position = at
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Transparency = 0.2
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = record.field
	local tween = TweenService:Create(p, TweenInfo.new(0.5), { Transparency = 1, Size = Vector3.new(14, 14, 14) })
	tween.Completed:Once(function()
		p:Destroy()
	end)
	tween:Play()
end

-- Name and stats floating above a monster or Gear.
local function statsTag(model: Model, def: any)
	local root = model.PrimaryPart
	if not root then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "StatsTag"
	gui.Size = UDim2.fromScale(9, 2.4)
	gui.StudsOffsetWorldSpace = Vector3.new(0, ModelFactory.height(model) + 2, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 300
	gui.Parent = root
	local name = Instance.new("TextLabel")
	name.Name = "CardName"
	name.BackgroundTransparency = 1
	name.Size = UDim2.fromScale(1, 0.45)
	name.Font = Enum.Font.GothamBold
	name.TextScaled = true
	name.TextColor3 = Color3.new(1, 1, 1)
	name.TextStrokeTransparency = 0.3
	name.Text = def.name
	name.Parent = gui
	local stats = Instance.new("TextLabel")
	stats.Name = "Stats"
	stats.BackgroundTransparency = 1
	stats.Position = UDim2.fromScale(0, 0.45)
	stats.Size = UDim2.fromScale(1, 0.55)
	stats.Font = Enum.Font.GothamBlack
	stats.TextScaled = true
	stats.TextColor3 = Color3.fromRGB(255, 215, 90)
	stats.TextStrokeTransparency = 0.3
	stats.Text = ""
	stats.Parent = gui
end

local function setStats(model: Model, card: any, def: any)
	local root = model.PrimaryPart
	local gui = root and root:FindFirstChild("StatsTag")
	local stats = gui and gui:FindFirstChild("Stats") :: TextLabel?
	if not stats then
		return
	end
	local parts = {}
	if card.power then
		table.insert(parts, `P{card.power}`)
	end
	if card.defense and def.type == "Monster" then
		table.insert(parts, `D{card.defense}`)
	end
	if card.critical then
		table.insert(parts, `C{card.critical}`)
	end
	if card.rested then
		table.insert(parts, "(rested)")
	end
	stats.Text = table.concat(parts, "  ")
end

-- Clashers --------------------------------------------------------------------------------------------

-- Stands a character on its podium, facing the opponent, and stops it walking off.
local function placeCharacter(character: Model, feet: CFrame)
	local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		return
	end
	local lift = if humanoid.RigType == Enum.HumanoidRigType.R6 then 3 else humanoid.HipHeight + root.Size.Y / 2
	root.Anchored = true
	character:PivotTo(feet * CFrame.new(0, lift, 0))
	humanoid.WalkSpeed = 0
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 0
end

local function placePlayer(record: Record)
	local character = record.player.Character
	if character then
		placeCharacter(character, markerCFrame(record, "Clasher1"))
	end
end

local function flashDamage(record: Record, side: number, amount: number)
	local target: Instance? = if side == 1 then record.player.Character else record.bot
	if target then
		local h = Instance.new("Highlight")
		h.FillColor = Color3.fromRGB(255, 40, 40)
		h.OutlineColor = Color3.fromRGB(255, 255, 255)
		h.FillTransparency = 0.3
		h.Parent = target
		local tween = TweenService:Create(h, TweenInfo.new(0.8), { FillTransparency = 1, OutlineTransparency = 1 })
		tween.Completed:Once(function()
			h:Destroy()
		end)
		tween:Play()
	end
	-- A big "-2" that floats up from the Clasher.
	local at = markerCFrame(record, `Clasher{side}`) * CFrame.new(0, 7, 0)
	local anchor = Instance.new("Part")
	anchor.Name = "DamageNumber"
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CFrame = at
	anchor.Parent = record.field
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(6, 3)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Parent = anchor
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = Enum.Font.GothamBlack
	text.TextScaled = true
	text.TextColor3 = if amount > 0 then Color3.fromRGB(255, 70, 70) else Color3.fromRGB(110, 255, 140)
	text.TextStrokeTransparency = 0
	text.Text = if amount > 0 then `-{amount}` else `+{-amount}`
	text.Parent = gui
	local tween = TweenService:Create(anchor, TweenInfo.new(1.4), { CFrame = at * CFrame.new(0, 6, 0) })
	TweenService:Create(text, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	tween.Completed:Once(function()
		anchor:Destroy()
	end)
	tween:Play()
end

local function updateNameplates(record: Record, view: any)
	for side = 1, 2 do
		local plate = record.markers:FindFirstChild(`Nameplate{side}`)
		local sign = plate and plate:FindFirstChild("Sign")
		if sign then
			local title = sign:FindFirstChild("Title") :: TextLabel?
			local lifeLabel = sign:FindFirstChild("Life") :: TextLabel?
			local life = view.players[side].life
			if title then
				title.Text = record.names[side]
			end
			if lifeLabel then
				lifeLabel.Text = `Life {life}`
			end
			local before = record.life[side]
			if before and life ~= before then
				flashDamage(record, side, before - life)
			end
			record.life[side] = life
		end
	end
end

-- The field -------------------------------------------------------------------------------------------

local function homeFor(record: Record, side: number, ref: string, rested: boolean): CFrame
	local spot = spotFor(record, side, ref)
	if ref == "Gear" then
		-- Gear floats tilted on its stand; rested Gear tips over.
		return spot * CFrame.Angles(0, 0, math.rad(if rested then 70 else 15))
	end
	-- A rested monster turns sideways, like a rested card.
	return if rested then spot * CFrame.Angles(0, math.rad(90), 0) else spot
end

local function spawnShown(record: Record, card: any, side: number, ref: string): Shown?
	local def = CardDatabase.get(card.cardId)
	if not def then
		return nil
	end
	local model = if ref == "Gear" then ModelFactory.gear(def) else ModelFactory.monster(def)
	if ref ~= "Gear" then
		-- Keep every monster inside its own slot so neighbours never overlap.
		local _, size = model:GetBoundingBox()
		local widest = math.max(size.X, size.Z)
		local room = ArenaBuilder.LAYOUT.padSpacing - 2
		if widest > room then
			model:ScaleTo(model:GetScale() * room / widest)
		end
	end
	model:SetAttribute("Clasher", side)
	model:SetAttribute("FieldRef", ref)
	model:SetAttribute("CardId", card.cardId)
	model:SetAttribute("Uid", card.uid)
	statsTag(model, def)
	setStats(model, card, def)

	local home = homeFor(record, side, ref, card.rested == true)
	-- Rise up out of the pad.
	model:PivotTo(home * CFrame.new(0, -6, 0))
	model.Parent = record.field
	beam(record, spotFor(record, side, ref), ArenaBuilder.SIDE_COLORS[side], if ref == "Gear" then 4 else 12)
	tweenPivot(model, home * CFrame.new(0, -6, 0), home, 0.7, Enum.EasingStyle.Back)

	return { uid = card.uid, side = side, ref = ref, model = model, rested = card.rested == true, home = home }
end

local function removeShown(record: Record, shown: Shown)
	local model = shown.model
	model:SetAttribute("FieldRef", nil) -- no longer clickable
	local cf, size = model:GetBoundingBox()
	puff(record, cf.Position, ArenaBuilder.SIDE_COLORS[shown.side])
	local start = model:GetPivot()
	local tween = tweenPivot(model, start, start * CFrame.new(0, -size.Y, 0), 0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	tween.Completed:Once(function()
		model:Destroy() -- also runs if cancelled, so nothing is left behind
	end)
end

-- An attacker jumps most of the way to its target and back.
local function lunge(record: Record, shown: Shown, targetSide: number, target: string)
	local goal = if target == "Player" then markerCFrame(record, `Clasher{targetSide}`) else spotFor(record, targetSide, target)
	local start = shown.home
	local toward = goal.Position - start.Position
	local hit = start + toward * 0.75
	local out = tweenPivot(shown.model, shown.model:GetPivot(), hit, 0.3, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	out.Completed:Once(function(playbackState)
		if playbackState == Enum.PlaybackState.Completed and shown.model.Parent then
			puff(record, goal.Position + Vector3.new(0, 4, 0), Color3.fromRGB(255, 240, 200))
			tweenPivot(shown.model, hit, shown.home, 0.45)
		end
	end)
end

local function syncField(record: Record, view: any)
	-- What should be on the field right now, by card uid.
	local wanted: { [string]: { card: any, side: number, ref: string } } = {}
	for side = 1, 2 do
		local player = view.players[side]
		for _, ref in REFS do
			local card = if ref == "Gear" then player.gear else player.field[ref]
			if card then
				wanted[card.uid] = { card = card, side = side, ref = ref }
			end
		end
	end

	-- Remove what left the field.
	for uid, shown in record.shown do
		if not wanted[uid] then
			removeShown(record, shown)
			record.shown[uid] = nil
		end
	end

	-- Add new cards, move shifted ones, turn rested ones.
	for uid, want in wanted do
		local shown = record.shown[uid]
		local rested = want.card.rested == true
		if not shown then
			local spawned = spawnShown(record, want.card, want.side, want.ref)
			if spawned then
				record.shown[uid] = spawned
			end
		else
			local def = CardDatabase.get(want.card.cardId)
			if def then
				setStats(shown.model, want.card, def)
			end
			if shown.ref ~= want.ref or shown.side ~= want.side or shown.rested ~= rested then
				local home = homeFor(record, want.side, want.ref, rested)
				tweenPivot(shown.model, shown.model:GetPivot(), home, 0.4)
				shown.home = home
				shown.ref = want.ref
				shown.side = want.side
				shown.rested = rested
				shown.model:SetAttribute("FieldRef", want.ref)
				shown.model:SetAttribute("Clasher", want.side)
			end
		end
	end
end

local function playAttack(record: Record, state: any)
	local attack = state.attack
	if attack == record.lastAttack then
		return
	end
	record.lastAttack = attack
	if not attack then
		return
	end
	local defender = if attack.attacker == 1 then 2 else 1
	for _, ref in attack.attackerRefs do
		for _, shown in record.shown do
			if shown.side == attack.attacker and shown.ref == ref then
				-- The attacker is rested by now; lunge from where it stands.
				lunge(record, shown, defender, attack.target)
			end
		end
	end
end

-- Public ----------------------------------------------------------------------------------------------

local function freeIndex(): number
	local used = {}
	for _, record in records do
		used[record.index] = true
	end
	local i = 1
	while used[i] do
		i += 1
	end
	return i
end

function ArenaService.endDuel(player: Player)
	local record = records[player]
	if record then
		records[player] = nil
		record.arena:Destroy()
	end
end

-- Builds a fresh arena and puts both Clashers in it. Call when a duel starts.
function ArenaService.startDuel(player: Player, state: any, opponentName: string)
	ArenaService.endDuel(player)
	local index = freeIndex()
	local origin = CFrame.new(FIRST_ARENA_X + (index - 1) * ARENA_SPACING, 0, 0)
	local arena = ArenaBuilder.build(origin, tostring(player.UserId))
	arena:SetAttribute("OwnerUserId", player.UserId)
	arena:SetAttribute("ClasherIndex", 1) -- the player is always Clasher 1 in practice duels
	arena.Parent = arenasFolder

	local record: Record = {
		player = player,
		index = index,
		arena = arena,
		markers = arena:WaitForChild("Markers") :: Folder,
		field = arena:WaitForChild("Field") :: Folder,
		shown = {},
		lastAttack = nil,
		life = {},
		names = { player.DisplayName, opponentName },
		bot = nil,
	}
	records[player] = record

	-- The Rival Bot's robot on the far podium, in the colours of its deck's realm.
	local botBanner = state.players[2].bannerId or ""
	local botRealm = if string.find(botBanner, "Iron") then "IronCitadel" elseif string.find(botBanner, "Ember") then "EmberWilds" else nil
	local bot = ModelFactory.robotClasher(botRealm)
	bot:PivotTo(markerCFrame(record, "Clasher2"))
	bot.Parent = arena
	record.bot = bot

	placePlayer(record)
	ArenaService.update(player, state)
end

-- Makes the 3D scene match the duel. Call after every change.
function ArenaService.update(player: Player, state: any)
	local record = records[player]
	if not record then
		return
	end
	local view = Views.forViewer(state, nil)
	updateNameplates(record, view)
	syncField(record, view)
	playAttack(record, state)
end

local function buildLobby()
	if Workspace:FindFirstChildWhichIsA("SpawnLocation", true) then
		return -- the place already has somewhere to spawn
	end
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Size = Vector3.new(40, 1, 40)
	spawn.Position = Vector3.new(0, 0, 0)
	spawn.Anchored = true
	spawn.Color = Color3.fromRGB(120, 118, 128)
	spawn.Material = Enum.Material.Slate
	spawn.Duration = 0 -- no force field bubble
	spawn.Parent = Workspace
end

function ArenaService.init()
	ArenaBuilder.setupLighting(game:GetService("Lighting"))
	arenasFolder = Instance.new("Folder")
	arenasFolder.Name = "Arenas"
	arenasFolder.Parent = Workspace
	buildLobby()

	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			local record = records[player]
			if record then
				task.defer(placePlayer, record) -- respawned mid-duel: back onto the podium
			end
		end)
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(ArenaService.endDuel)
end

return ArenaService
