-- Server-authoritative slide movement. Animation offsets use the existing R15 joints.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DURATION = 0.7
local COOLDOWN = 2
local START_SPEED = 25
local GROUND_CONTACT_GRACE = 0.12
local DEBUG_SLIDE = true -- temporary diagnostics
local POSE = {
	Root = CFrame.new(0, -0.35, 0),
	Waist = CFrame.Angles(math.rad(-16), 0, 0),
	RightHip = CFrame.Angles(math.rad(-34), 0, 0),
	LeftHip = CFrame.Angles(math.rad(-42), 0, 0),
	RightKnee = CFrame.Angles(math.rad(55), 0, 0),
	LeftKnee = CFrame.Angles(math.rad(62), 0, 0),
}

local remote = Instance.new("RemoteEvent")
remote.Name = "RequestSlide"
remote:SetAttribute("DebugSlide", DEBUG_SLIDE)
local active = {}
local nextSlideAt = {}
local nextRequestAt = {}

local function log(player: Player, message: string)
	if DEBUG_SLIDE then
		print(("[Slide] %s (%s)"):format(message, player.Name))
	end
end

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

local function blockedState(humanoid: Humanoid): string?
	if humanoid.Health <= 0 then
		return "Dead"
	end
	if humanoid.Sit then
		return "Seated"
	end
	local state = humanoid:GetState()
	if humanoid.PlatformStand or state == Enum.HumanoidStateType.Swimming or state == Enum.HumanoidStateType.Climbing
		or state == Enum.HumanoidStateType.Ragdoll or state == Enum.HumanoidStateType.FallingDown then
		return "InvalidState"
	end
	return nil
end

local function grounded(root: BasePart, params: RaycastParams): boolean
	local hit = workspace:Raycast(
		root.Position + Vector3.new(0, 0.5, 0),
		Vector3.new(0, -6, 0),
		params
	)
	return hit ~= nil and hit.Normal.Y >= 0.5
end

local function wallAhead(root: BasePart, direction: Vector3, distance: number, params: RaycastParams): boolean
	local hit = workspace:Blockcast(CFrame.new(root.Position + Vector3.new(0, 0.25, 0)),
		Vector3.new(root.Size.X * 0.85, 1.85, root.Size.Z * 0.85), direction * distance, params)
	return hit ~= nil and hit.Normal.Y < 0.55
end

local function finish(player: Player, reason: string)
	local slide = active[player]
	if not slide then
		return
	end
	active[player] = nil
	slide.velocity:Destroy()
	slide.attachment:Destroy()
	for joint, pose in slide.joints do
		if joint.Parent then
			joint.C0 = pose.base
		end
	end
	local root = slide.root
	if root:IsDescendantOf(workspace) then
		local velocity = root.AssemblyLinearVelocity
		local planar = flat(velocity)
		local limit = math.clamp(slide.humanoid.WalkSpeed, 0, START_SPEED)
		if planar.Magnitude > limit then
			root.AssemblyLinearVelocity = planar.Unit * limit + Vector3.new(0, velocity.Y, 0)
		end
	end
	slide.character:SetAttribute("Sliding", false)
	if slide.startPosition then
        local delta = root.Position - slide.startPosition
        local moved = flat(delta).Magnitude
        log(player, ("SlideDiagnostic: moved=%.2f studs, joints=%d"):format(
            moved, slide.jointCount or -1
        ))
    end
    log(player, "Finished: " .. reason)
end

local function canSlide(player)
	local phase = player:GetAttribute("MatchState")
	return phase == "Playing" or phase == "DuelPlaying"
end

remote.OnServerEvent:Connect(function(player, requestedDirection)
	if not canSlide(player) then
		return
	end
	local now = os.clock()
	if now < (nextRequestAt[player] or 0) then
		log(player, "Rejected: RateLimited")
		return
	end
	nextRequestAt[player] = now + 0.25
	log(player, "Server received")
	if active[player] or now < (nextSlideAt[player] or 0) then
		log(player, "Rejected: Cooldown")
		return
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not character or not humanoid or not root or not root:IsDescendantOf(workspace) then
		log(player, "Rejected: InvalidCharacter")
		return
	end
	local stateReason = blockedState(humanoid)
	if stateReason then
		log(player, "Rejected: " .. stateReason)
		return
	end

	local hint
	if typeof(requestedDirection) == "Vector3" and requestedDirection.Magnitude <= 1.05 then
		local horizontal = flat(requestedDirection)
		if horizontal.Magnitude >= 0.25 then
			hint = horizontal.Unit
		end
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.CollisionGroup = root.CollisionGroup
	params.RespectCanCollide = true
	params.IgnoreWater = true

	-- The client checks movement input. The server checks direction, ground, and velocity.
	if not hint then
		log(player, "Rejected: InvalidDirection")
		return
	end

	local direction = hint
	local currentVelocity = root.AssemblyLinearVelocity

	if not grounded(root, params) then
		log(player, "Rejected: InAir")
		return
	end

	if math.abs(currentVelocity.Y) > 12 then
		log(player, "Rejected: VerticalMovement")
		return
	end

	log(player, "Movement validation passed")

	if wallAhead(root, direction, 1.1, params) then
		log(player, "Rejected: WallAhead")
		return
	end
	now = os.clock()
	if active[player] or now < (nextSlideAt[player] or 0) then
		log(player, "Rejected: Cooldown")
		return
	end

	-- Keep the player's normal network ownership.
	local attachment = Instance.new("Attachment")
	attachment.Name = "SlideAttachment"
	attachment.Parent = root
	local velocity = Instance.new("LinearVelocity")
	velocity.Name = "SlideVelocity"
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	velocity.PrimaryTangentAxis = Vector3.xAxis
	velocity.SecondaryTangentAxis = Vector3.zAxis
	velocity.PlaneVelocity = Vector2.new(direction.X, direction.Z) * START_SPEED
	velocity.ForceLimitsEnabled = true
	velocity.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	velocity.MaxForce = root.AssemblyMass * 800
	velocity.Parent = root
	root.AssemblyLinearVelocity = direction * START_SPEED + Vector3.new(0, currentVelocity.Y, 0)

	local joints = {}
	if humanoid.RigType == Enum.HumanoidRigType.R15 then
		for _, joint in character:GetDescendants() do
			if joint:IsA("Motor6D") and POSE[joint.Name] then
				joints[joint] = { base = joint.C0, offset = POSE[joint.Name] }
			end
		end
	end
	active[player] = {
		character = character, humanoid = humanoid, root = root, attachment = attachment,
		velocity = velocity, direction = direction, startedAt = now, lastGroundedAt = now, params = params, joints = joints,
	}
	nextSlideAt[player] = now + COOLDOWN
	local trackedSlide = active[player]
    if trackedSlide then
        trackedSlide.startPosition = root.Position
        local jointCount = 0
        for _ in joints do
            jointCount += 1
        end
        trackedSlide.jointCount = jointCount
        log(player, ("SlideDiagnostic: startSpeed=%.2f joints=%d"):format(
            flat(root.AssemblyLinearVelocity).Magnitude, jointCount
        ))
    end
    character:SetAttribute("Sliding", true)
	log(player, "Started")
end)
remote.Parent = ReplicatedStorage
print("[Slide] SlideServer v4 ready")

RunService.Heartbeat:Connect(function(deltaTime)
	local now = os.clock()
	for player, slide in active do
		local elapsed = now - slide.startedAt
		local speed = START_SPEED + (math.clamp(slide.humanoid.WalkSpeed, 0, START_SPEED) - START_SPEED)
			* math.clamp(elapsed / DURATION, 0, 1)
		local reason = not canSlide(player) and "LeftCombat" or blockedState(slide.humanoid)
		if not reason then
			if player.Character ~= slide.character or not slide.root:IsDescendantOf(workspace) then
				reason = "InvalidCharacter"
			elseif elapsed >= DURATION then
				reason = "Duration"
			elseif slide.root.AssemblyLinearVelocity.Y > 8 then
				reason = "Jump"
			elseif wallAhead(slide.root, slide.direction, math.clamp(speed * deltaTime + 0.35, 0.55, 2), slide.params) then
				reason = "Wall"
			elseif grounded(slide.root, slide.params) then
				slide.lastGroundedAt = now
			elseif now - slide.lastGroundedAt >= GROUND_CONTACT_GRACE then
				reason = "InAir"
			end
		end
		if reason then
			finish(player, reason)
		else
			slide.velocity.PlaneVelocity = Vector2.new(slide.direction.X, slide.direction.Z) * speed
			local blend = math.min(elapsed / 0.12, (DURATION - elapsed) / 0.16, 1)
			for joint, pose in slide.joints do
				if joint.Parent then
					joint.C0 = pose.base * CFrame.identity:Lerp(pose.offset, blend)
				end
			end
		end
	end
end)

local function installClient(player: Player)
	local playerGui = player:WaitForChild("PlayerGui")
	if player.Parent ~= Players or playerGui:FindFirstChild("SlideController") then
		return
	end
	local template = script.Parent:WaitForChild("SlideClient", 8)
	if not template or not template:IsA("LocalScript") then
		warn("[Slide] Missing LocalScript template: " .. script.Parent:GetFullName() .. ".SlideClient")
		return
	end
	if player.Parent ~= Players or playerGui:FindFirstChild("SlideController") then
		return
	end
	local container = Instance.new("ScreenGui")
	container.Name = "SlideController"
	container.ResetOnSpawn = false
	local client = template:Clone()
	client.Enabled = true
	client.Parent = container
	container.Parent = playerGui
	log(player, "Client installed in PlayerGui")
end

script.Parent.ChildAdded:Connect(function(child)
	if child.Name == "SlideClient" and child:IsA("LocalScript") then
		for _, player in Players:GetPlayers() do
			task.spawn(installClient, player)
		end
	end
end)
Players.PlayerAdded:Connect(installClient)
for _, player in Players:GetPlayers() do
	task.spawn(installClient, player)
end
Players.PlayerRemoving:Connect(function(player)
	finish(player, "PlayerRemoving")
	nextSlideAt[player] = nil
	nextRequestAt[player] = nil
end)
