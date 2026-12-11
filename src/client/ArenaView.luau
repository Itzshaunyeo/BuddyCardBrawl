--!strict
--[[
	ArenaView (ModuleScript)
	Studio location: StarterPlayer > StarterPlayerScripts > Client > ArenaView

	The client side of the 3D arena. The server builds the colosseum and the
	models (ServerScriptService > Server > Systems > ArenaService); this module
	runs the camera and lets you click models.

	Camera:
	  - Normal view: behind your podium, looking across the arena, gently
	    drifting so the scene feels alive.
	  - Cinematic shots, with black film bars and a soft background blur:
	      duel start   a sweep around the whole colosseum, then a slow turn
	                   around the opponent, then around you
	      summon       the camera circles the new monster or Gear as it rises
	      attack       a side-on shot that follows the attacker to its target
	      new turn     a short turn around whoever's turn it is
	      game over    a long turn around the winner
	    The board hides during a shot and comes back after. Click or press
	    Space to skip. The "Cinematic camera" button on the board turns the
	    shots off (the normal view stays).

	Clicking: click a monster or Gear in 3D to act with it (same as clicking
	its card). Gold outline = it can attack now, white = under the mouse.

	DuelBoard calls ArenaView.start once and ArenaView.show after every update.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ArenaView = {}

local player = Players.LocalPlayer

-- How long each kind of shot lasts, in seconds. Make them shorter for a faster game.
local SHOT_SECONDS = {
	introSweep = 4,
	introClasher = 2.6,
	summon = 2.6,
	attack = 1.7,
	turn = 1.6,
	gameOver = 5,
}
local MAX_QUEUED_SHOTS = 3
local BLEND_IN = 0.45 -- seconds to glide from the old view into a shot
local BLEND_OUT = 0.6 -- seconds to glide back to the normal view after the last shot

type Shot = {
	kind: string,
	duration: number,
	-- Returns the camera CFrame at time t (seconds), and the distance to keep in focus.
	frame: (t: number) -> (CFrame, number),
}

local onPick: (side: number, ref: string, cardId: string?) -> () = function() end
local setHudHidden: (boolean) -> () = function() end
local arena: Model? = nil
local mySide = 1
local cameraGoal: CFrame? = nil
local active = false
local cinematicsOn = true
local usable: { [string]: boolean } = {} -- "1:Left" -> true when that model can act now
local hovered: Model? = nil

local queue: { Shot } = {}
local current: Shot? = nil
local shotStart = 0
local shotFrom: CFrame? = nil -- camera when the current shot began (for blending in)
local returning: { from: CFrame, start: number }? = nil
local lastView: any = nil
local fieldConn: RBXScriptConnection? = nil
local responding = false -- true while a reaction window waits on you: no shots then

local GOLD = Color3.fromRGB(255, 205, 60)

-- Film bars and blur ----------------------------------------------------------------------------------

local bars: { Frame } = {}
local skipHint: TextLabel
local blur: DepthOfFieldEffect

local function buildEffects()
	local gui = Instance.new("ScreenGui")
	gui.Name = "CinematicBars"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")
	for i, y in { 0, 1 } do
		local bar = Instance.new("Frame")
		bar.Name = if i == 1 then "Top" else "Bottom"
		bar.AnchorPoint = Vector2.new(0, y)
		bar.Position = UDim2.fromScale(0, y)
		bar.Size = UDim2.fromScale(1, 0)
		bar.BackgroundColor3 = Color3.new(0, 0, 0)
		bar.BorderSizePixel = 0
		bar.Parent = gui
		bars[i] = bar
	end
	skipHint = Instance.new("TextLabel")
	skipHint.Name = "SkipHint"
	skipHint.AnchorPoint = Vector2.new(1, 1)
	skipHint.Position = UDim2.new(1, -16, 1, -10)
	skipHint.Size = UDim2.fromOffset(260, 22)
	skipHint.BackgroundTransparency = 1
	skipHint.TextColor3 = Color3.fromRGB(200, 200, 200)
	skipHint.TextXAlignment = Enum.TextXAlignment.Right
	skipHint.Font = Enum.Font.GothamMedium
	skipHint.TextSize = 14
	skipHint.Text = "Click or press Space to skip"
	skipHint.Visible = false
	skipHint.Parent = gui

	blur = Instance.new("DepthOfFieldEffect")
	blur.Name = "CinematicFocus"
	blur.Enabled = false
	blur.FarIntensity = 0.35
	blur.NearIntensity = 0
	blur.InFocusRadius = 14
	blur.Parent = Lighting
end

local filmOn = false

local function setFilmMode(on: boolean)
	if on == filmOn then
		return
	end
	filmOn = on
	for _, bar in bars do
		TweenService:Create(bar, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(1, if on then 0.09 else 0) }):Play()
	end
	skipHint.Visible = on
	blur.Enabled = on
	setHudHidden(on)
end

-- Where things are ------------------------------------------------------------------------------------

local function myArena(): Model?
	local folder = Workspace:FindFirstChild("Arenas")
	return if folder then folder:FindFirstChild(tostring(player.UserId)) :: Model? else nil
end

local function markerCFrame(name: string): CFrame?
	local markers = arena and arena:FindFirstChild("Markers")
	local mark = markers and markers:FindFirstChild(name) :: BasePart?
	return if mark then mark.CFrame else nil
end

local function fieldModel(side: number, ref: string): Model?
	local field = arena and arena:FindFirstChild("Field")
	if not field then
		return nil
	end
	for _, child in field:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("Clasher") == side and child:GetAttribute("FieldRef") == ref then
			return child
		end
	end
	return nil
end

-- Shots -----------------------------------------------------------------------------------------------

local function ease(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Moves a camera position in front of anything solid between it and `focus`,
-- so shots never end up inside a wall, a pillar or another monster. `subject`
-- (the thing being filmed) is ignored, along with every player's character.
local function unblocked(focus: Vector3, camPos: Vector3, subject: Instance?): Vector3
	local ignore: { Instance } = {}
	if subject then
		table.insert(ignore, subject)
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local offset = camPos - focus
	for _ = 1, 6 do
		params.FilterDescendantsInstances = ignore
		local hit = Workspace:Raycast(focus, offset, params)
		if not hit then
			return camPos
		end
		local part = hit.Instance
		if part:IsA("BasePart") and part.Transparency < 0.9 then
			-- Stop a little in front of it, but never closer than 3 studs.
			local distance = math.max(hit.Distance - 1.5, 3)
			return focus + offset.Unit * distance
		end
		table.insert(ignore, part) -- see-through markers and effects do not block the view
	end
	return camPos
end

-- A camera circling `center` at `radius`, from angle a0 to a1 (degrees, 0 = in
-- front of `facing`), `height` above the centre, slowly pushing in.
local function orbit(kind: string, duration: number, center: () -> Vector3, facing: CFrame, radius: number, height: number, a0: number, a1: number, subject: Instance?): Shot
	return {
		kind = kind,
		duration = duration,
		frame = function(t: number)
			local k = ease(t / duration)
			local a = math.rad(a0 + (a1 - a0) * k)
			local r = radius * (1 - 0.12 * k)
			local c = center()
			local offset = facing:VectorToWorldSpace(Vector3.new(math.sin(a) * r, height, -math.cos(a) * r))
			local camPos = unblocked(c, c + offset, subject)
			return CFrame.lookAt(camPos, c), (camPos - c).Magnitude
		end,
	}
end

-- The character standing on a Clasher's podium (yours, or the robot).
local function clasherCharacter(side: number): Instance?
	local found = arena
	if not found then
		return nil
	end
	local feet = markerCFrame(`Clasher{side}`)
	if not feet then
		return nil
	end
	if side == mySide then
		return player.Character
	end
	local robot = found:FindFirstChild("RivalBot")
	return robot
end

local function clasherShot(side: number, duration: number, kind: string): Shot?
	local feet = markerCFrame(`Clasher{side}`)
	if not feet then
		return nil
	end
	return orbit(kind, duration, function()
		return feet.Position + Vector3.new(0, 3.5, 0)
	end, feet, 13, 2.5, -55, 55, clasherCharacter(side))
end

local function introShots(): { Shot }
	local shots = {}
	local center = markerCFrame("Center")
	local mine = markerCFrame(`Clasher{mySide}`)
	if center and mine then
		-- Sweep high over the crowd, starting behind the opponent.
		local centerPos = center.Position
		table.insert(
			shots,
			orbit("intro", SHOT_SECONDS.introSweep, function()
				return centerPos + Vector3.new(0, 6, 0)
			end, CFrame.lookAt(centerPos, mine.Position), 92, 48, -150, -30)
		)
	end
	local theirs = clasherShot(if mySide == 1 then 2 else 1, SHOT_SECONDS.introClasher, "intro")
	if theirs then
		table.insert(shots, theirs)
	end
	local yours = clasherShot(mySide, SHOT_SECONDS.introClasher, "intro")
	if yours then
		table.insert(shots, yours)
	end
	return shots
end

local function summonShot(model: Model): Shot
	local _, size = model:GetBoundingBox()
	local biggest = math.max(size.X, size.Y, size.Z)
	local facing = model:GetPivot()
	return orbit("summon", SHOT_SECONDS.summon, function()
		if model.Parent then
			local cf = model:GetBoundingBox()
			return cf.Position
		end
		return facing.Position
	end, facing, biggest * 1.15 + 8, size.Y * 0.35 + 2, -70, 10, model)
end

local function attackShot(attacker: Model, target: Vector3): Shot
	local start = attacker:GetPivot().Position
	local mid = (start + target) / 2
	local along = target - start
	local side = along:Cross(Vector3.new(0, 1, 0))
	side = if side.Magnitude > 0.01 then side.Unit else Vector3.new(1, 0, 0)
	local camPos = mid + side * (along.Magnitude * 0.55 + 10) + Vector3.new(0, 9, 0)
	return {
		kind = "attack",
		duration = SHOT_SECONDS.attack,
		frame = function(_t: number)
			local look = if attacker.Parent then (attacker:GetBoundingBox()).Position else start
			local focus = look:Lerp(target, 0.35)
			local at = unblocked(focus, camPos, attacker)
			return CFrame.lookAt(at, focus), (at - focus).Magnitude
		end,
	}
end

local function enqueue(shot: Shot?)
	if not shot or not cinematicsOn or not active or responding then
		return
	end
	table.insert(queue, shot)
	while #queue > MAX_QUEUED_SHOTS do
		table.remove(queue, 1) -- drop the oldest so the camera never falls far behind
	end
end

local function skipAll()
	table.clear(queue)
	-- Glide back even when skipped between two shots (no current shot, but the
	-- film bars are still up), so the board always comes back.
	if current or (filmOn and not returning) then
		current = nil
		returning = { from = Workspace.CurrentCamera.CFrame, start = os.clock() }
	end
end

-- The normal view, with a slow drift.
local function idleFrame(now: number): CFrame?
	if not cameraGoal then
		return nil
	end
	local sway = CFrame.Angles(math.sin(now * 0.35) * 0.006, math.sin(now * 0.23) * 0.012, 0)
	local bob = Vector3.new(math.sin(now * 0.3) * 0.4, math.sin(now * 0.41) * 0.25, 0)
	return cameraGoal * CFrame.new(bob) * sway
end

local function stepCamera()
	if not active then
		return
	end
	local camera = Workspace.CurrentCamera
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	local now = os.clock()

	if not current and #queue > 0 then
		current = table.remove(queue, 1)
		shotStart = now
		shotFrom = camera.CFrame
		returning = nil
		setFilmMode(true)
	end

	local shot = current
	if shot then
		local t = now - shotStart
		if t >= shot.duration then
			current = nil
			if #queue == 0 then
				returning = { from = camera.CFrame, start = now }
			end
			return
		end
		local cf, focus = shot.frame(t)
		if shotFrom and t < BLEND_IN then
			cf = shotFrom:Lerp(cf, ease(t / BLEND_IN))
		end
		camera.CFrame = cf
		blur.FocusDistance = focus
		return
	end

	local idle = idleFrame(now)
	if not idle then
		return
	end
	local back = returning
	if back then
		local k = (now - back.start) / BLEND_OUT
		if k >= 1 then
			returning = nil
			setFilmMode(false)
			camera.CFrame = idle
		else
			camera.CFrame = back.from:Lerp(idle, ease(k))
		end
		return
	end
	if filmOn then
		setFilmMode(false) -- safety net: never leave the board hidden with no shot playing
	end
	camera.CFrame = idle
end

-- Picking models with the mouse ----------------------------------------------------------------------

-- viewport = true for GetMouseLocation() positions, false for input.Position (which
-- leaves out the Roblox top bar).
local function modelAt(pos: Vector2, viewport: boolean): Model?
	local camera = Workspace.CurrentCamera
	local field = arena and arena:FindFirstChild("Field")
	if not camera or not field then
		return nil
	end
	local ray = if viewport then camera:ViewportPointToRay(pos.X, pos.Y) else camera:ScreenPointToRay(pos.X, pos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { field }
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 500, params)
	local node: Instance? = hit and hit.Instance
	while node and node ~= field do
		if node:IsA("Model") and node:GetAttribute("FieldRef") then
			return node
		end
		node = node.Parent
	end
	return nil
end

local function setOutline(model: Model, name: string, color: Color3?)
	local existing = model:FindFirstChild(name)
	if color == nil then
		if existing then
			existing:Destroy()
		end
		return
	end
	local h = (existing or Instance.new("Highlight")) :: Highlight
	h.Name = name
	h.FillTransparency = 1
	h.OutlineColor = color
	h.OutlineTransparency = 0
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Parent = model
end

local function refreshOutlines()
	local field = arena and arena:FindFirstChild("Field")
	if not field then
		return
	end
	for _, child in field:GetChildren() do
		if child:IsA("Model") then
			local key = `{child:GetAttribute("Clasher")}:{child:GetAttribute("FieldRef")}`
			setOutline(child, "UsableOutline", if usable[key] then GOLD else nil)
		end
	end
end

local function setHovered(model: Model?)
	if hovered == model then
		return
	end
	if hovered then
		setOutline(hovered, "HoverOutline", nil)
	end
	hovered = model
	if model then
		setOutline(model, "HoverOutline", Color3.new(1, 1, 1))
	end
end

-- Watching the duel -----------------------------------------------------------------------------------

local function watchField(found: Model)
	if fieldConn then
		fieldConn:Disconnect()
	end
	local field = found:WaitForChild("Field", 5)
	if not field then
		return
	end
	fieldConn = field.ChildAdded:Connect(function(child)
		if child:IsA("Model") then
			task.wait() -- let the attributes arrive
			if child:GetAttribute("FieldRef") then
				enqueue(summonShot(child))
			end
		end
	end)
end

-- Turns differences between two duel updates into camera shots.
local function reactTo(view: any)
	local before = lastView
	lastView = view
	if not before then
		return
	end
	local attack = view.attack
	if attack and not before.attack then
		local attacker = fieldModel(attack.attacker, attack.attackerRefs[1])
		local defender = if attack.attacker == 1 then 2 else 1
		local targetPos: Vector3? = nil
		if attack.target == "Player" then
			local feet = markerCFrame(`Clasher{defender}`)
			targetPos = if feet then feet.Position + Vector3.new(0, 3, 0) else nil
		else
			local target = fieldModel(defender, attack.target)
			targetPos = if target then (target:GetBoundingBox()).Position else nil
		end
		if attacker and targetPos then
			enqueue(attackShot(attacker, targetPos))
		end
	end
	if view.activePlayer ~= before.activePlayer and view.phase ~= "Setup" and not view.result then
		enqueue(clasherShot(view.activePlayer, SHOT_SECONDS.turn, "turn"))
	end
	if view.result and not before.result then
		table.clear(queue)
		local winner = view.result.winner or mySide
		enqueue(clasherShot(winner, SHOT_SECONDS.gameOver, "gameOver"))
	end
end

-- Public -----------------------------------------------------------------------------------------

-- pick(side, ref, cardId) is called when a 3D model is clicked.
-- hideHud(true/false) is called when a cinematic shot starts and ends.
function ArenaView.start(pick: (number, string, string?) -> (), hideHud: (boolean) -> ())
	onPick = pick
	setHudHidden = hideHud
	buildEffects()

	UserInputService.InputBegan:Connect(function(input, processed)
		if not active then
			return
		end
		local isClick = input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
		if current or #queue > 0 or filmOn then
			-- Any click or Space skips the cinematic.
			if isClick or input.KeyCode == Enum.KeyCode.Space then
				skipAll()
			end
			return
		end
		if processed or not isClick then
			return -- the click was on the board UI
		end
		local model = modelAt(Vector2.new(input.Position.X, input.Position.Y), false)
		if model then
			onPick(model:GetAttribute("Clasher") :: number, model:GetAttribute("FieldRef") :: string, model:GetAttribute("CardId") :: string?)
		end
	end)

	RunService:BindToRenderStep("BuddyCardBrawlCamera", Enum.RenderPriority.Camera.Value + 1, stepCamera)

	-- Hover outline, checked a few times a second rather than every frame.
	local nextCheck = 0
	RunService.RenderStepped:Connect(function()
		if not active or current then
			return
		end
		local now = os.clock()
		if now < nextCheck then
			return
		end
		nextCheck = now + 0.1
		setHovered(modelAt(UserInputService:GetMouseLocation(), true))
	end)
end

function ArenaView.setCinematics(on: boolean)
	cinematicsOn = on
	if not on then
		skipAll()
	end
end

function ArenaView.cinematicsEnabled(): boolean
	return cinematicsOn
end

-- Called after every duel update with the server's update and the refs of
-- your models that can attack right now.
function ArenaView.show(update: any, usableRefs: { string }, attempt: number?)
	local view = update.view
	mySide = view.you or 1
	usable = {}
	for _, ref in usableRefs do
		usable[`{mySide}:{ref}`] = true
	end

	local found = myArena()
	if found ~= arena then
		arena = found
		lastView = nil
		table.clear(queue)
		current = nil
		if not found then
			active = false
			-- The arena has not arrived from the server yet: try again shortly.
			local tries = (attempt or 0) + 1
			if tries <= 20 then
				task.delay(0.5, function()
					if not arena then
						ArenaView.show(update, usableRefs, tries)
					end
				end)
			end
			return
		end
		active = true
		cameraGoal = markerCFrame(`Camera{mySide}`)
		task.spawn(watchField, found)
		for _, shot in introShots() do
			enqueue(shot)
		end
	end

	-- A window for you to respond to has a timer, so cut straight back to the
	-- normal view with the board showing, and hold any new shots until it closes.
	responding = update.waitingOn == mySide and view.window ~= nil
	if responding then
		skipAll()
	end
	reactTo(view)
	refreshOutlines()
	task.delay(0.8, refreshOutlines) -- new models may still be arriving
end

return ArenaView
