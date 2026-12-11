--!strict
--[[
	ArenaView (ModuleScript)
	Studio location: StarterPlayer > StarterPlayerScripts > Client > ArenaView

	The client side of the 3D arena. The server builds the arena and the
	models (ServerScriptService > Server > Systems > ArenaService); this module:
	  - points the camera from behind your podium across the arena
	  - lets you click a monster or Gear in 3D (same as clicking its card)
	  - outlines models you can use right now in gold, and the one under the
	    mouse in white

	DuelBoard calls ArenaView.start once and ArenaView.show after every update.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ArenaView = {}

local player = Players.LocalPlayer
local onPick: (side: number, ref: string, cardId: string?) -> () = function() end
local arena: Model? = nil
local cameraGoal: CFrame? = nil
local active = false
local usable: { [string]: boolean } = {} -- "1:Left" -> true when that model can act now
local hovered: Model? = nil

local GOLD = Color3.fromRGB(255, 205, 60)

local function myArena(): Model?
	local folder = Workspace:FindFirstChild("Arenas")
	if not folder then
		return nil
	end
	return folder:FindFirstChild(tostring(player.UserId)) :: Model?
end

-- Camera -------------------------------------------------------------------------------------------

local function applyCamera(swoop: boolean)
	local camera = Workspace.CurrentCamera
	if not camera or not cameraGoal then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = 70
	if swoop then
		-- Start high above the arena and glide down into place.
		camera.CFrame = cameraGoal * CFrame.new(0, 40, 40) * CFrame.Angles(math.rad(-25), 0, 0)
		TweenService:Create(camera, TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { CFrame = cameraGoal }):Play()
	else
		camera.CFrame = cameraGoal
	end
end

local function findCameraGoal(found: Model, side: number): CFrame?
	local markers = found:FindFirstChild("Markers")
	local mark = markers and markers:FindFirstChild(`Camera{side}`) :: BasePart?
	return if mark then mark.CFrame else nil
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

-- Public -----------------------------------------------------------------------------------------

-- pick(side, ref, cardId) is called when a 3D model is clicked.
function ArenaView.start(pick: (number, string, string?) -> ())
	onPick = pick

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not active then
			return -- the click was on the board UI, or no duel is shown
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local model = modelAt(Vector2.new(input.Position.X, input.Position.Y), false)
			if model then
				onPick(model:GetAttribute("Clasher") :: number, model:GetAttribute("FieldRef") :: string, model:GetAttribute("CardId") :: string?)
			end
		end
	end)

	-- Hover outline, checked a few times a second rather than every frame.
	local nextCheck = 0
	RunService.RenderStepped:Connect(function()
		if not active then
			return
		end
		local now = os.clock()
		if now < nextCheck then
			return
		end
		nextCheck = now + 0.1
		setHovered(modelAt(UserInputService:GetMouseLocation(), true))
	end)

	-- Roblox resets the camera when your character respawns; put it back.
	player.CharacterAdded:Connect(function()
		if active then
			task.wait(0.2)
			applyCamera(false)
		end
	end)
end

-- Called after every duel update. side = which Clasher you are; usableRefs = {"Left", "Gear", ...}.
function ArenaView.show(side: number, usableRefs: { string }, attempt: number?)
	usable = {}
	for _, ref in usableRefs do
		usable[`{side}:{ref}`] = true
	end

	local found = myArena()
	if found ~= arena then
		arena = found
		cameraGoal = if found then findCameraGoal(found, side) else nil
		active = found ~= nil
		if found then
			applyCamera(true)
		else
			-- The arena has not arrived from the server yet: try again shortly.
			local tries = (attempt or 0) + 1
			if tries <= 20 then
				task.delay(0.5, function()
					if not arena then
						ArenaView.show(side, usableRefs, tries)
					end
				end)
			end
			return
		end
	end
	-- New models may still be arriving, so outline them again a moment later too.
	refreshOutlines()
	task.delay(0.8, refreshOutlines)
end

return ArenaView
