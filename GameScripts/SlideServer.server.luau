-- Server-authoritative slide movement. Animation offsets use the existing R15 joints.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DURATION = 0.7
local COOLDOWN = 2
local START_SPEED = 25
local MIN_MOVING_SPEED = 0.8
local MOVEMENT_SAMPLE_TIME = 0.25
local GROUND_CONTACT_GRACE = 0.12
local DEBUG_SLIDE = true -- Temporary: disable after the Studio test succeeds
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

local function grounded(root: BasePart, humanoid: Humanoid, params: RaycastParams): boolean
	-- The prior Spherecast could miss the floor on uneven spawn positions.
	-- A downward ray from above the root is less sensitive to starting overlaps.
	local stance = humanoid.HipHeight + root.Size.Y / 2
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		local leg = humanoid.Parent and humanoid.Parent:FindFirstChild("Left Leg")
		if leg and leg:IsA("BasePart") then
			stance += leg.Size.Y
		end
	end
	local origin = root.Position + Vector3.new(0, 0.35, 0)
	local hit = workspace:Raycast(origin, Vector3.new(0, -(stance + 1.15), 0), params)
	return hit ~= nil and hit.Normal.Y >= 0.55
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
		if root:CanSetNetworkOwnership() then
			root:SetNetworkOwnershipAuto()
		end
	end
	slide.character:SetAttribute("Sliding", false)
	log(player, "Finished: " .. reason)
end

remote.OnServerEvent:Connect(function(player, requestedDirection)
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

	local direction: Vector3? = nil
	local currentVelocity = root.AssemblyLinearVelocity
	local deadline = now + MOVEMENT_SAMPLE_TIME
	local lastGrounded = false
	local lastSpeed = 0
	local lastMatch = false
	repeat
		if player.Character ~= character or not root:IsDescendantOf(workspace) then
			log(player, "Rejected: InvalidCharacter")
			return
		end
		local reason = blockedState(humanoid)
		if reason then
			log(player, "Rejected: " .. reason)
			return
		end
		currentVelocity = root.AssemblyLinearVelocity
		lastGrounded = math.abs(currentVelocity.Y) < 7 and grounded(root, humanoid, params)
		local movement = flat(currentVelocity)
		lastSpeed = movement.Magnitude
		local serverInput = flat(humanoid.MoveDirection)
		if lastGrounded and hint then
			local velocityAligned = lastSpeed >= MIN_MOVING_SPEED
				and movement.Unit:Dot(hint) >= 0.25
			local inputAligned = serverInput.Magnitude >= 0.25
				and serverInput.Unit:Dot(hint) >= 0.45
			lastMatch = velocityAligned or inputAligned
			if lastMatch then
				direction = hint
				break
			end
		end
		if os.clock() >= deadline then
			break
		end
		RunService.Heartbeat:Wait()
	until false

	log(player, ("Sample Grounded=%s Speed=%.2f DirectionAligned=%s Hint=%s"):format(
		tostring(lastGrounded), lastSpeed, tostring(lastMatch), tostring(hint ~= nil)))
	if not direction then
		log(player, "Rejected: " .. (not hint and "InvalidDirection"
			or not lastGrounded and "InAir" or "NotMovingOrWrongDirection"))
		return
	end

	if not root:CanSetNetworkOwnership() then
		log(player, "Rejected: NetworkOwnership")
		return
	end
	if wallAhead(root, direction, 1.1, params) then
		log(player, "Rejected: WallAhead")
		return
	end
	now = os.clock()
	if active[player] or now < (nextSlideAt[player] or 0) then
		log(player, "Rejected: Cooldown")
		return
	end

	root:SetNetworkOwner(nil)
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
	velocity.MaxForce = root.AssemblyMass * 240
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
	character:SetAttribute("Sliding", true)
	log(player, "Started")
end)
remote.Parent = ReplicatedStorage

RunService.Heartbeat:Connect(function(deltaTime)
	local now = os.clock()
	for player, slide in active do
		local elapsed = now - slide.startedAt
		local speed = START_SPEED + (math.clamp(slide.humanoid.WalkSpeed, 0, START_SPEED) - START_SPEED)
			* math.clamp(elapsed / DURATION, 0, 1)
		local reason = blockedState(slide.humanoid)
		if not reason then
			if player.Character ~= slide.character or not slide.root:IsDescendantOf(workspace) then
				reason = "InvalidCharacter"
			elseif elapsed >= DURATION then
				reason = "Duration"
			elseif slide.root.AssemblyLinearVelocity.Y > 8 then
				reason = "Jump"
			elseif wallAhead(slide.root, slide.direction, math.clamp(speed * deltaTime + 0.35, 0.55, 2), slide.params) then
				reason = "Wall"
			elseif grounded(slide.root, slide.humanoid, slide.params) then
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
