-- Instanced once per player by SlideServer. The server owns movement and slide state.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remote = ReplicatedStorage:WaitForChild("RequestSlide", 10)
if not remote or not remote:IsA("RemoteEvent") then
	warn("[Slide] RequestSlide RemoteEvent is missing")
	return
end

local function log(message: string)
	if remote:GetAttribute("DebugSlide") == true then
		print("[Slide] " .. message)
	end
end

log("LocalScript started")
local STEP = "SlideCameraOffset"
local currentHumanoid
local appliedOffset = Vector3.zero

local function clearOffset()
	if currentHumanoid and currentHumanoid.Parent then
		currentHumanoid.CameraOffset -= appliedOffset
	end
	currentHumanoid = nil
	appliedOffset = Vector3.zero
end

-- Use an explicit C binding instead of depending on gameProcessedEvent, which
-- can consume input while Roblox handles first-person controls.
local ACTION = "RobloxAISlide"
local function onSlideAction(_actionName: string, inputState: Enum.UserInputState, _inputObject: InputObject)
	if inputState ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Pass
	end
	log("C key detected")
	local roulette = playerGui:FindFirstChild("WeaponRouletteGui")
	if UserInputService:GetFocusedTextBox() or (roulette and roulette:GetAttribute("InputBlocked")) then
		log("Rejected: InputBlocked")
		return Enum.ContextActionResult.Pass
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		log("Rejected: InvalidCharacter")
		return Enum.ContextActionResult.Sink
	end
	if humanoid.Health <= 0 then
		log("Rejected: Dead")
		return Enum.ContextActionResult.Sink
	end
	if character:GetAttribute("Sliding") then
		log("Rejected: AlreadySliding")
		return Enum.ContextActionResult.Sink
	end
	local direction = humanoid.MoveDirection
	if direction.Magnitude < 0.25 then
		log("Rejected: NotMoving (keep W/A/S/D pressed before C)")
		return Enum.ContextActionResult.Sink
	end
	local state = humanoid:GetState()
	if humanoid.FloorMaterial == Enum.Material.Air
		and (state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall) then
		log("Rejected: InAir")
		return Enum.ContextActionResult.Sink
	end
	remote:FireServer(direction.Unit)
	log("Request sent")
	return Enum.ContextActionResult.Sink
end

ContextActionService:BindActionAtPriority(ACTION, onSlideAction, false,
	Enum.ContextActionPriority.High.Value + 1, Enum.KeyCode.C)

player.CharacterRemoving:Connect(clearOffset)
RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value - 2, function(deltaTime)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		clearOffset()
		return
	end
	if humanoid ~= currentHumanoid then
		clearOffset()
		currentHumanoid = humanoid
	end
	local target = character:GetAttribute("Sliding") and Vector3.new(0, -0.85, 0) or Vector3.zero
	local offset = appliedOffset:Lerp(target, 1 - math.exp(-18 * deltaTime))
	if (offset - target).Magnitude < 0.005 then
		offset = target
	end
	if offset ~= appliedOffset then
		humanoid.CameraOffset += offset - appliedOffset
		appliedOffset = offset
	end
end)

script.Destroying:Connect(function()
	ContextActionService:UnbindAction(ACTION)
	RunService:UnbindFromRenderStep(STEP)
	clearOffset()
end)
