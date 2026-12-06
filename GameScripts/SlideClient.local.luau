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

print("[Slide] LocalScript started (client)")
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
	local target = character:GetAttribute("Sliding") and Vector3.new(0, -1.15, 0) or Vector3.zero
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

-- SLIDE_VISUAL_POSE_V2
-- Stable crouched slide pose with smooth blending.

local slidePoseOffsets = {
    Root = CFrame.new(0, -0.25, 0)
        * CFrame.Angles(math.rad(5), 0, 0),

    Waist = CFrame.Angles(math.rad(8), 0, 0),

    RightHip = CFrame.Angles(math.rad(48), 0, 0),
    LeftHip = CFrame.Angles(math.rad(55), 0, 0),

    RightKnee = CFrame.Angles(math.rad(-65), 0, 0),
    LeftKnee = CFrame.Angles(math.rad(-70), 0, 0),

    RightAnkle = CFrame.Angles(math.rad(15), 0, 0),
    LeftAnkle = CFrame.Angles(math.rad(15), 0, 0),

    RightShoulder = CFrame.Angles(math.rad(10), 0, 0),
    LeftShoulder = CFrame.Angles(math.rad(10), 0, 0),

    -- Legacy R6 fallback
    RootJoint = CFrame.Angles(math.rad(5), 0, 0),
    ["Right Hip"] = CFrame.Angles(math.rad(35), 0, 0),
    ["Left Hip"] = CFrame.Angles(math.rad(35), 0, 0),
}

local slidePoseStates = {}

local function collectSlideJoints(character, humanoid)
    local joints = {}

    for _, joint in character:GetDescendants() do
        local usable =
            joint:IsA("AnimationConstraint")
            or (
                humanoid.RigType == Enum.HumanoidRigType.R6
                and joint:IsA("Motor6D")
            )

        local offset = slidePoseOffsets[joint.Name]

        if usable and offset then
            joints[joint] = {
                original = joint.Transform,
                offset = offset,
            }
        end
    end

    return joints
end

local poseConnection = RunService.PreSimulation:Connect(function(dt)
    for _, targetPlayer in Players:GetPlayers() do
        local character = targetPlayer.Character

        if character and character:GetAttribute("Sliding") then
            if not slidePoseStates[character] then
                local humanoid =
                    character:FindFirstChildOfClass("Humanoid")

                if humanoid and humanoid.Health > 0 then
                    local joints = collectSlideJoints(
                        character, humanoid
                    )

                    slidePoseStates[character] = {
                        joints = joints,
                        alpha = 0,
                    }

                    local count = 0
                    for _ in joints do
                        count += 1
                    end

                    print(
                        "[SlidePoseV2] joints=" .. count
                    )
                end
            end
        end
    end

    for character, state in slidePoseStates do
        local humanoid =
            character:FindFirstChildOfClass("Humanoid")

        local sliding =
            character.Parent ~= nil
            and humanoid ~= nil
            and humanoid.Health > 0
            and character:GetAttribute("Sliding") == true

        local target = sliding and 1 or 0

        local blendSpeed = sliding and 14 or 18
        local amount = math.clamp(dt * blendSpeed, 0, 1)

        state.alpha += (target - state.alpha) * amount

        if math.abs(state.alpha - target) < 0.005 then
            state.alpha = target
        end

        for joint, pose in state.joints do
            if joint.Parent then
                local offset = CFrame.identity:Lerp(
                    pose.offset,
                    state.alpha
                )

                -- Always use the original pose.
                -- Never multiply the previous frame's
                -- transformed pose into itself.
                joint.Transform = pose.original * offset
            end
        end

        if not sliding and state.alpha <= 0 then
            for joint, pose in state.joints do
                if joint.Parent then
                    joint.Transform = pose.original
                end
            end

            slidePoseStates[character] = nil
        end
    end
end)

script.Destroying:Connect(function()
    poseConnection:Disconnect()

    for _, state in slidePoseStates do
        for joint, pose in state.joints do
            if joint.Parent then
                joint.Transform = pose.original
            end
        end
    end
end)

-- END SLIDE_VISUAL_POSE_V2
