-- GunServer.server.luau
-- Builds the weapon Tools and validates every shot on the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

-- Order controls the default Backpack hotbar order.
type WeaponConfig = {
	name: string, weight: number, damage: number, interval: number, range: number, grip: CFrame,
	melee: boolean?, scoped: boolean?, headDamage: number?, muzzle: Vector3?,
	pellets: number?, spread: number?, automatic: boolean?, adsFov: number?, recoil: number?,
	magazine: number?, reloadTime: number?,
}
local WEAPONS: { WeaponConfig } = {
	{
		name = "BasicPistol", weight = 35, damage = 25, pellets = 1, spread = 0, interval = 0.3, range = 300,
		automatic = false, adsFov = 55, recoil = 2.2, magazine = 12, reloadTime = 1.5,
		grip = CFrame.new(0, -0.25, -0.6),
		muzzle = Vector3.new(0, 0.2, -1.95),
	},
	{
		name = "BasicRifle", weight = 18, damage = 15, pellets = 1, spread = 0, interval = 0.1, range = 350,
		automatic = true, adsFov = 50, recoil = 1, magazine = 30, reloadTime = 2.3,
		grip = CFrame.new(0, -0.30, -0.18),
		muzzle = Vector3.new(0, 0.13, -3.03),
	},
	{
		name = "BasicSMG", weight = 25, damage = 9, pellets = 1, spread = 0, interval = 0.12, range = 160,
		automatic = true, adsFov = 53, recoil = 1.7, magazine = 24, reloadTime = 2.0,
		grip = CFrame.new(0, -0.22, -0.22),
		muzzle = Vector3.new(0, 0.11, -1.78),
	},
	{
		name = "BasicShotgun", weight = 7, damage = 12, pellets = 8, spread = math.rad(4), interval = 0.8, range = 90,
		automatic = false, adsFov = 57, recoil = 3.2, magazine = 6, reloadTime = 2.8,
		grip = CFrame.new(0, -0.24, -0.18),
		muzzle = Vector3.new(0, 0.13, -3.56),
	},
	{
		name = "BasicKnife", weight = 10, damage = 40, interval = 0.6, range = 6,
		melee = true, grip = CFrame.new(0, -0.12, 0),
	},
	{
		name = "BasicSniper", weight = 5, damage = 80, headDamage = 120, pellets = 1, spread = 0,
		interval = 1.5, range = 450, automatic = false, adsFov = 20, recoil = 3.6,
		magazine = 5, reloadTime = 3, scoped = true,
		grip = CFrame.new(0, -0.25, -0.18),
		muzzle = Vector3.new(0, 0.13, -3.87),
	},
}
type MagazineState = {
	rounds: number,
	reloadVersion: number,
	reloading: boolean,
	deathConnection: RBXScriptConnection?,
}

local DEBUG_GUN = false
local DEBUG_DAMAGE = false
local KNIFE_IMPACT_TIME = 0.17
local MAX_CAMERA_DISTANCE = 140
local CAMERA_POSITION_SLACK = 8
local MAX_MUZZLE_DISTANCE = 9
local WORLD_UP = Vector3.yAxis
local MIN_FORWARD_DOT = math.cos(math.rad(55))
local SURFACE_EPSILON = 0.015

local SPIN_COST = 10
local DUPLICATE_REFUND = 5
local SPIN_DURATION = 2.8
local SPIN_COMPLETION_GRACE = 8
local ENABLE_TEST_COINS = true
local TEST_COIN_AMOUNT = 100
local TEST_COIN_COOLDOWN = 0.75

type PendingSpin = {
	id: number,
	config: WeaponConfig,
	duplicate: boolean,
	readyAt: number,
}
local spinRandom = Random.new()
local ownedWeapons: { [Player]: { [string]: boolean } } = {}
local pendingSpins: { [Player]: PendingSpin } = {}
local lastCompletedSpin: { [Player]: number } = {}
local nextSpinId = 0
local nextTestGrantAt: { [Player]: number } = {}

local clientTemplate = script.Parent:WaitForChild("GunClient")
local rouletteTemplate = script.Parent:WaitForChild("WeaponRouletteClient")
local roulette = Instance.new("RemoteFunction")
roulette.Name = "WeaponRoulette"
roulette:SetAttribute("Cost", SPIN_COST)
roulette:SetAttribute("DuplicateRefund", DUPLICATE_REFUND)
roulette:SetAttribute("Duration", SPIN_DURATION)
local totalWeight = 0
for _, config in WEAPONS do
	totalWeight += config.weight
	roulette:SetAttribute(config.name, config.weight)
end
assert(totalWeight == 100, "Weapon roulette weights must total 100")

local nextShotAt: { [Player]: number } = {}
local lastRequestAt: { [Player]: number } = {}
local lastAimAt: { [Player]: number } = {}
local lastDebugAt: { [Player]: { [string]: number } } = {}

print("[GunServer] GunServer.server.luau started.")

local function makePart(parent: Instance, name: string, size: Vector3, color: Color3, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CastShadow = false
	part.Parent = parent
	return part
end

local function weldToHandle(handle: BasePart, part: BasePart, offset: CFrame)
	part.CFrame = handle.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = handle
end

local function configureToolPhysics(tool: Tool)
	for _, object in tool:GetDescendants() do
		if object:IsA("BasePart") then
			object.Anchored = false
			object.CanCollide = false
			object.CanTouch = false
			object.CanQuery = false
			object.Massless = true
		end
	end
end

local function buildPistol(tool: Tool): BasePart
	local handle = makePart(tool, "Handle", Vector3.new(0.45, 0.8, 1.5), Color3.fromRGB(35, 35, 40), Enum.Material.Metal)

	local barrel = makePart(tool, "Barrel", Vector3.new(0.28, 0.28, 1.5), Color3.fromRGB(15, 15, 18), Enum.Material.Metal)
	weldToHandle(handle, barrel, CFrame.new(0, 0.2, -1.2))

	local grip = makePart(tool, "Grip", Vector3.new(0.4, 1.1, 0.5), Color3.fromRGB(20, 20, 25), Enum.Material.SmoothPlastic)
	weldToHandle(handle, grip, CFrame.new(0, -0.75, 0.2) * CFrame.Angles(math.rad(-12), 0, 0))

	local rearSight = makePart(tool, "RearSight", Vector3.new(0.5, 0.15, 0.15), Color3.fromRGB(220, 220, 220), Enum.Material.Metal)
	weldToHandle(handle, rearSight, CFrame.new(0, 0.42, -0.35))

	local frontSight = makePart(tool, "FrontSight", Vector3.new(0.12, 0.22, 0.12), Color3.fromRGB(255, 240, 120), Enum.Material.Metal)
	weldToHandle(handle, frontSight, CFrame.new(0, 0.42, -1.85))

	return handle
end

local function buildRifle(tool: Tool): BasePart
	local body = Color3.fromRGB(42, 45, 49)
	local dark = Color3.fromRGB(24, 26, 29)
	local handle = makePart(tool, "Handle", Vector3.new(0.46, 0.56, 1.28), body, Enum.Material.Metal)
	weldToHandle(handle, makePart(tool, "Handguard", Vector3.new(0.40, 0.36, 1.5), body, Enum.Material.Metal),
		CFrame.new(0, 0.07, -1.28))
	weldToHandle(handle, makePart(tool, "Barrel", Vector3.new(0.18, 0.18, 1.18), dark, Enum.Material.Metal),
		CFrame.new(0, 0.13, -2.44))
	weldToHandle(handle, makePart(tool, "Stock", Vector3.new(0.32, 0.38, 0.78), dark, Enum.Material.SmoothPlastic),
		CFrame.new(0, 0.05, 0.95))
	weldToHandle(handle, makePart(tool, "Grip", Vector3.new(0.30, 0.65, 0.32), dark, Enum.Material.SmoothPlastic),
		CFrame.new(0, -0.45, 0.25) * CFrame.Angles(math.rad(-12), 0, 0))
	weldToHandle(handle, makePart(tool, "Magazine", Vector3.new(0.33, 0.72, 0.41), dark, Enum.Material.Metal),
		CFrame.new(0, -0.48, -0.43) * CFrame.Angles(math.rad(10), 0, 0))
	return handle
end

local function buildSMG(tool: Tool): BasePart
	local metal = Color3.fromRGB(49, 55, 60)
	local dark = Color3.fromRGB(27, 31, 35)
	local handle = makePart(tool, "Handle", Vector3.new(0.40, 0.43, 1.22), metal, Enum.Material.Metal)
	weldToHandle(handle, makePart(tool, "Barrel", Vector3.new(0.18, 0.18, 1.14), dark, Enum.Material.Metal),
		CFrame.new(0, 0.11, -1.21))
	weldToHandle(handle, makePart(tool, "Magazine", Vector3.new(0.26, 0.79, 0.29), dark, Enum.Material.Metal),
		CFrame.new(0, -0.51, -0.39) * CFrame.Angles(math.rad(13), 0, 0))
	weldToHandle(handle, makePart(tool, "Grip", Vector3.new(0.25, 0.50, 0.31), dark, Enum.Material.SmoothPlastic),
		CFrame.new(0, -0.35, 0.30))
	return handle
end

local function buildShotgun(tool: Tool): BasePart
	local metal = Color3.fromRGB(52, 50, 47)
	local wood = Color3.fromRGB(109, 70, 47)
	local handle = makePart(tool, "Handle", Vector3.new(0.47, 0.49, 1.25), metal, Enum.Material.Metal)
	weldToHandle(handle, makePart(tool, "Barrel", Vector3.new(0.24, 0.23, 2.96), metal, Enum.Material.Metal),
		CFrame.new(0, 0.13, -2.08))
	weldToHandle(handle, makePart(tool, "Foregrip", Vector3.new(0.38, 0.32, 0.91), wood, Enum.Material.Wood),
		CFrame.new(0, -0.03, -1.55))
	weldToHandle(handle, makePart(tool, "Stock", Vector3.new(0.32, 0.43, 1.05), wood, Enum.Material.Wood),
		CFrame.new(0, -0.04, 1.08))
	weldToHandle(handle, makePart(tool, "Grip", Vector3.new(0.27, 0.43, 0.34), wood, Enum.Material.Wood),
		CFrame.new(0, -0.31, 0.38))
	return handle
end

local function buildKnife(tool: Tool): BasePart
	local handle = makePart(tool, "Handle", Vector3.new(0.24, 0.66, 0.23), Color3.fromRGB(27, 29, 34), Enum.Material.SmoothPlastic)
	local steel = Color3.fromRGB(174, 182, 190)
	weldToHandle(handle, makePart(tool, "Guard", Vector3.new(0.50, 0.11, 0.23), steel, Enum.Material.Metal),
		CFrame.new(0, 0.36, 0))
	weldToHandle(handle, makePart(tool, "Blade", Vector3.new(0.31, 1.05, 0.10), steel, Enum.Material.Metal),
		CFrame.new(0, 0.91, 0))
	weldToHandle(handle, makePart(tool, "Tip", Vector3.new(0.22, 0.22, 0.08), steel, Enum.Material.Metal),
		CFrame.new(0, 1.41, 0) * CFrame.Angles(0, 0, math.rad(45)))
	return handle
end

local function buildSniper(tool: Tool): BasePart
	local metal = Color3.fromRGB(42, 46, 51)
	local dark = Color3.fromRGB(24, 27, 31)
	local handle = makePart(tool, "Handle", Vector3.new(0.46, 0.48, 1.52), metal, Enum.Material.Metal)
	weldToHandle(handle, makePart(tool, "Barrel", Vector3.new(0.18, 0.18, 3.20), dark, Enum.Material.Metal),
		CFrame.new(0, 0.13, -2.27))
	weldToHandle(handle, makePart(tool, "Stock", Vector3.new(0.34, 0.38, 1.26), dark, Enum.Material.SmoothPlastic),
		CFrame.new(0, -0.03, 1.27))
	weldToHandle(handle, makePart(tool, "Grip", Vector3.new(0.28, 0.53, 0.32), dark, Enum.Material.SmoothPlastic),
		CFrame.new(0, -0.34, 0.28))
	local scope = makePart(tool, "Scope", Vector3.new(1.12, 0.32, 0.32), dark, Enum.Material.Metal)
	scope.Shape = Enum.PartType.Cylinder
	weldToHandle(handle, scope, CFrame.new(0, 0.42, -0.07) * CFrame.Angles(0, math.pi / 2, 0))
	weldToHandle(handle, makePart(tool, "ScopeMount", Vector3.new(0.24, 0.15, 0.42), metal, Enum.Material.Metal),
		CFrame.new(0, 0.28, -0.07))
	return handle
end

local WORLD_MODELS = {
	BasicPistol = buildPistol,
	BasicRifle = buildRifle,
	BasicSMG = buildSMG,
	BasicShotgun = buildShotgun,
	BasicKnife = buildKnife,
	BasicSniper = buildSniper,
}

local function createWeapon(config: WeaponConfig): Tool
	local tool = Instance.new("Tool")
	tool.Name = config.name
	tool.ToolTip = config.name
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.Grip = config.grip

	local handle = WORLD_MODELS[config.name](tool)
	tool:SetAttribute("Melee", config.melee == true)
	tool:SetAttribute("Scoped", config.scoped == true)
	tool:SetAttribute("FireInterval", config.interval)

	local fireEvent = Instance.new("RemoteEvent")
	fireEvent.Name = "FireEvent"
	fireEvent.Parent = tool

	if not config.melee then
		-- Attributes are replicated for presentation. The server uses config and magazine state.
		tool:SetAttribute("Automatic", config.automatic)
		tool:SetAttribute("AimRayLength", config.range + MAX_CAMERA_DISTANCE + MAX_MUZZLE_DISTANCE)
		tool:SetAttribute("AdsFov", config.adsFov)
		tool:SetAttribute("Recoil", config.recoil)
		tool:SetAttribute("MagazineCapacity", config.magazine)
		tool:SetAttribute("Rounds", config.magazine)
		tool:SetAttribute("ReloadTime", config.reloadTime)
		tool:SetAttribute("ReloadEndsAt", 0)

		local muzzle = Instance.new("Attachment")
		muzzle.Name = "Muzzle"
		muzzle.Position = assert(config.muzzle)
		muzzle.Parent = handle

		local reloadEvent = Instance.new("RemoteEvent")
		reloadEvent.Name = "ReloadEvent"
		reloadEvent.Parent = tool

		local aimEvent = Instance.new("UnreliableRemoteEvent")
		aimEvent.Name = "AimEvent"
		aimEvent.Parent = tool
	end

	tool:SetAttribute("DebugGun", DEBUG_GUN)
	local shotFeedback = Instance.new("RemoteEvent")
	shotFeedback.Name = "ShotFeedback"
	shotFeedback.Parent = tool

	local client = clientTemplate:Clone()
	client.Name = "GunClient"
	client.Parent = tool
	configureToolPhysics(tool)
	return tool
end

local function createTracer(startPosition: Vector3, endPosition: Vector3, color: Color3, lifetime: number, owner: Player?)
	local distance = (endPosition - startPosition).Magnitude
	if distance <= 0 then
		return
	end

	local tracer = Instance.new("Part")
	tracer.Name = "BulletTracer"
	tracer.Anchored = true
	tracer.CanCollide = false
	tracer.CanTouch = false
	tracer.CanQuery = false
	tracer.Material = Enum.Material.Neon
	tracer.Color = color
	tracer.Size = Vector3.new(0.08, 0.08, distance)
	tracer.CFrame = CFrame.lookAt((startPosition + endPosition) / 2, endPosition)
	if owner then
		tracer:SetAttribute("GunEffectOwner", owner.UserId)
	end
	tracer.Parent = workspace
	Debris:AddItem(tracer, lifetime)
end

local function createMuzzleFlash(position: Vector3, owner: Player)
	local flash = Instance.new("Part")
	flash.Name = "MuzzleFlash"
	flash.Shape = Enum.PartType.Ball
	flash.Size = Vector3.new(0.45, 0.45, 0.45)
	flash.Position = position
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanTouch = false
	flash.CanQuery = false
	flash.Material = Enum.Material.Neon
	flash.Color = Color3.fromRGB(255, 180, 35)
	flash:SetAttribute("GunEffectOwner", owner.UserId)

	local light = Instance.new("PointLight")
	light.Color = flash.Color
	light.Brightness = 4
	light.Range = 8
	light.Parent = flash
	flash.Parent = workspace
	Debris:AddItem(flash, 0.06)
end

local function debugShot(player: Player, reason: string, detail: string?)
	if not DEBUG_GUN then
		return
	end
	local times = lastDebugAt[player] or {}
	lastDebugAt[player] = times
	local now = os.clock()
	if now - (times[reason] or -math.huge) >= 0.33 then
		times[reason] = now
		print(("[GunServer][%s] %s %s"):format(player.Name, reason, detail or ""))
	end
end

local function getHumanoidFromHit(instance: Instance): Humanoid?
	local ancestor: Instance? = instance
	while ancestor and ancestor ~= workspace do
		if ancestor:IsA("Model") then
			local humanoid = ancestor:FindFirstChildOfClass("Humanoid")
			if humanoid then
				return humanoid
			end
		end
		ancestor = ancestor.Parent
	end
	return nil
end

local function finiteVector(value): boolean
	return typeof(value) == "Vector3" and value.Magnitude < math.huge
end

local function isForward(root: BasePart, direction: Vector3): boolean
	local flat = direction - WORLD_UP * direction.Y
	local forward = root.CFrame.LookVector
	local flatForward = forward - WORLD_UP * forward.Y
	return flat.Magnitude < 0.01
		or (flatForward.Magnitude > 0.01 and flatForward.Unit:Dot(flat.Unit) >= MIN_FORWARD_DOT)
end

local function getGrip(character: Model, handle: BasePart): JointInstance?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	local grip = hand and hand:FindFirstChild("RightGrip")
	if grip and grip:IsA("JointInstance") and grip.Part0 == hand and grip.Part1 == handle then
		return grip
	end
	return nil
end

local function poseGrip(grip: JointInstance, direction: Vector3): CFrame
	local pivot = grip.Part0.CFrame * grip.C0
	local up = math.abs(direction.Y) > 0.98 and Vector3.zAxis or Vector3.yAxis
	local rotation = CFrame.lookAlong(Vector3.zero, direction, up)
	grip.C1 = rotation:ToObjectSpace(pivot.Rotation) + grip.C1.Position
	return pivot * grip.C1:Inverse()
end

local function getShotParams(character: Model): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local coins = workspace:FindFirstChild("Coins")
	params.FilterDescendantsInstances = coins and { character, coins } or { character }
	params.IgnoreWater = true
	return params
end

-- Sniper shots ignore avatar cosmetics and still require a real body-part impact.
local function raycastShot(origin: Vector3, direction: Vector3, params: RaycastParams, ignoreAccessories: boolean): RaycastResult?
	local hit = workspace:Raycast(origin, direction, params)
	if not ignoreAccessories then
		return hit
	end
	for _ = 1, 24 do
		local accessory = hit and hit.Instance:FindFirstAncestorOfClass("Accessory")
		if not accessory or not getHumanoidFromHit(accessory) then
			return hit
		end
		params:AddToFilter(accessory)
		hit = workspace:Raycast(origin, direction, params)
	end
	return hit
end

local function hasForceField(target: Humanoid): boolean
	local root = target.RootPart
	if root and root:FindFirstChildOfClass("ForceField") then
		return true
	end
	local ancestor = target.Parent
	while ancestor and ancestor ~= workspace do
		if ancestor:FindFirstChildOfClass("ForceField") then
			return true
		end
		ancestor = ancestor.Parent
	end
	return false
end

local function logDamage(config: WeaponConfig, partName: string, targetName: string, headshot: boolean,
	damage: number, before: number, after: number, called: boolean, protected: boolean, reason: string)
	if DEBUG_DAMAGE then
		print(("[DamageDebug] Weapon=%s HitPart=%s HumanoidModel=%s Headshot=%s Damage=%g HealthBefore=%g TakeDamageCalled=%s HealthAfter=%g ActualDamage=%g ForceField=%s Reason=%s")
			:format(config.name, partName, targetName, tostring(headshot), damage, before, tostring(called),
				after, math.max(0, before - after), tostring(protected), reason))
	end
end

local function cancelReload(tool: Tool, state: MagazineState)
	if not state.reloading then
		return
	end
	state.reloadVersion += 1
	state.reloading = false
	if state.deathConnection then
		state.deathConnection:Disconnect()
		state.deathConnection = nil
	end
	if tool.Parent then
		tool:SetAttribute("ReloadEndsAt", 0)
	end
end

local function beginReload(player: Player, tool: Tool, config: WeaponConfig, state: MagazineState)
	local capacity = assert(config.magazine)
	local reloadTime = assert(config.reloadTime)
	if state.reloading or state.rounds >= capacity then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if player.Parent ~= Players or tool.Parent ~= character or not humanoid or humanoid.Health <= 0 then
		return
	end

	state.reloading = true
	state.reloadVersion += 1
	local version = state.reloadVersion
	state.deathConnection = humanoid.Died:Connect(function()
		cancelReload(tool, state)
	end)
	tool:SetAttribute("ReloadEndsAt", workspace:GetServerTimeNow() + reloadTime)

	task.delay(reloadTime, function()
		if state.reloadVersion ~= version then
			return
		end
		if player.Parent == Players and player.Character == character and tool.Parent == character
			and humanoid.Health > 0 then
			state.rounds = capacity
			tool:SetAttribute("Rounds", state.rounds)
		end
		cancelReload(tool, state)
	end)
end

local function handleShot(player: Player, tool: Tool, config: WeaponConfig, state: MagazineState, cameraOrigin: Vector3, cameraDirection: Vector3)
	debugShot(player, "request_received")
	local function reject(reason: string, part: string?)
		debugShot(player, reason, part)
		logDamage(config, part or "-", "-", false, 0, 0, 0, false, false, reason)
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local head = character and character:FindFirstChild("Head")
	if not character or tool.Parent ~= character or not humanoid or humanoid.Health <= 0
		or not root or not root:IsA("BasePart") or not head or not head:IsA("BasePart") then
		reject("invalid_equipped_character")
		return
	end

	if state.reloading then
		reject("reloading")
		return
	end
	if state.rounds <= 0 then
		reject("empty_magazine")
		beginReload(player, tool, config, state)
		return
	end

	local now = os.clock()
	if now < (nextShotAt[player] or -math.huge)
		or now - (lastRequestAt[player] or -math.huge) < 1 / 30 then
		reject("fire_interval")
		return
	end
	lastRequestAt[player] = now

	if not finiteVector(cameraOrigin) or not finiteVector(cameraDirection)
		or math.abs(cameraDirection.Magnitude - 1) > 0.02
		or (cameraOrigin - head.Position).Magnitude > math.min(player.CameraMaxZoomDistance + CAMERA_POSITION_SLACK, MAX_CAMERA_DISTANCE) then
		reject("invalid_camera")
		return
	end
	cameraDirection = cameraDirection.Unit

	local handle = tool:FindFirstChild("Handle")
	local muzzle = handle and handle:FindFirstChild("Muzzle")
	local grip = handle and handle:IsA("BasePart") and getGrip(character, handle)
	if not grip or not muzzle or not muzzle:IsA("Attachment")
		or (muzzle.WorldPosition - root.Position).Magnitude > MAX_MUZZLE_DISTANCE then
		reject("invalid_muzzle", "missing joint/attachment or muzzle outside character reach")
		return
	end

	local params = getShotParams(character)
	local ignoreAccessories = config.headDamage ~= nil
	local headBlock = raycastShot(root.Position, head.Position - root.Position, params, ignoreAccessories)
	local cameraBlock = headBlock or raycastShot(head.Position, cameraOrigin - head.Position, params, ignoreAccessories)
	if cameraBlock then
		reject("camera_obstructed", cameraBlock.Instance:GetFullName())
		if DEBUG_GUN then
			createTracer(headBlock and root.Position or head.Position, cameraBlock.Position, Color3.fromRGB(70, 210, 255), 0.6)
		end
		return
	end

	-- The camera can sit behind the shooter. Only the barrel ray is limited to the weapon range.
	local cameraDistance = config.range + MAX_CAMERA_DISTANCE + MAX_MUZZLE_DISTANCE
	local cameraRay = raycastShot(cameraOrigin, cameraDirection * cameraDistance, params, ignoreAccessories)
	local aimPoint = cameraRay and cameraRay.Position or (cameraOrigin + cameraDirection * cameraDistance)
	if DEBUG_GUN then
		createTracer(cameraOrigin, aimPoint, Color3.fromRGB(70, 210, 255), 0.6)
	end
	local pivot = (grip.Part0.CFrame * grip.C0).Position
	if not isForward(root, aimPoint - root.Position) then
		reject("invalid_aim_direction", "target outside character's forward cone")
		return
	end

	local toAim = aimPoint - pivot
	-- Use the eye line for point-blank targets inside the grip's turning radius.
	local origin = head.Position
	if toAim.Magnitude > 0.001 and isForward(root, toAim) then
		local gripDirection = toAim.Unit
		local muzzlePosition = poseGrip(grip, gripDirection):PointToWorldSpace(muzzle.Position)
		if (muzzlePosition - root.Position).Magnitude > MAX_MUZZLE_DISTANCE then
			reject("invalid_muzzle", "posed muzzle outside character reach")
			return
		end
		origin = pivot
		local fromMuzzle = aimPoint - muzzlePosition
		if fromMuzzle.Magnitude > 0.001 and fromMuzzle.Unit:Dot(gripDirection) >= 0.7
			and isForward(root, fromMuzzle) then
			origin = muzzlePosition
		end
	end

	local direction = aimPoint - origin
	if direction.Magnitude < 0.001 or not isForward(root, direction) then
		reject("invalid_aim_direction", "barrel convergence outside forward cone")
		return
	end

	nextShotAt[player] = now + config.interval
	state.rounds -= 1
	tool:SetAttribute("Rounds", state.rounds)
	if state.rounds == 0 then
		beginReload(player, tool, config, state)
	end

	local clearance
	if origin ~= head.Position then
		-- A clipped barrel must hit the obstruction before it can hit the aimed target.
		clearance = raycastShot(root.Position, pivot - root.Position, params, ignoreAccessories)
		if clearance then
			origin = root.Position
		elseif origin ~= pivot then
			clearance = raycastShot(pivot, origin - pivot, params, ignoreAccessories)
			if clearance then
				origin = pivot
			end
		end
	end

	-- Extend by a tiny epsilon to include the surface that supplied the camera hit point.
	local ray = direction.Unit * math.min(direction.Magnitude + SURFACE_EPSILON, config.range)
	local result = clearance or raycastShot(origin, ray, params, ignoreAccessories)
	local hitPosition = result and result.Position or (origin + ray)
	local impactPositions = { hitPosition }
	createMuzzleFlash(origin, player)

	local damageByHumanoid: { [Humanoid]: { damage: number, part: string, headshot: boolean } } = {}
	local aimedHumanoid = clearance and cameraRay and getHumanoidFromHit(cameraRay.Instance)
	local function recordImpact(impact: RaycastResult?)
		if not impact then
			debugShot(player, "miss")
			logDamage(config, "-", "-", false, 0, 0, 0, false, false, "miss")
			return
		end
		local target = getHumanoidFromHit(impact.Instance)
		local hitPart = impact.Instance.Name
		if not target then
			debugShot(player, "obstacle_hit", impact.Instance:GetFullName())
			logDamage(config, hitPart, "-", false, 0, 0, 0, false, false, "obstacle")
			return
		end
		debugShot(player, "body_hit", impact.Instance:GetFullName())
		local model = target.Parent
		local headshot = model ~= nil and impact.Instance == model:FindFirstChild("Head")
		local damage = headshot and config.headDamage or config.damage
		if target.Health <= 0 or (clearance and target ~= aimedHumanoid) then
			logDamage(config, hitPart, model and model.Name or "-", headshot, damage, target.Health,
				target.Health, false, DEBUG_DAMAGE and hasForceField(target), target.Health <= 0 and "dead_target" or "muzzle_obstructed")
			return
		end
		local entry = damageByHumanoid[target]
		if entry then
			entry.damage += damage
			if entry.part ~= hitPart then
				entry.part = "multiple"
			end
			entry.headshot = entry.headshot or headshot
		else
			damageByHumanoid[target] = { damage = damage, part = hitPart, headshot = headshot }
		end
	end

	recordImpact(result)
	local pelletCount = config.pellets or 1
	if pelletCount > 1 then
		if clearance then
			for _ = 2, pelletCount do
				recordImpact(clearance)
			end
		else
			local forward = direction.Unit
			local up = math.abs(forward.Y) > 0.98 and Vector3.zAxis or Vector3.yAxis
			local basis = CFrame.lookAlong(Vector3.zero, forward, up)
			local radius = math.tan(config.spread or 0)
			for pellet = 2, pelletCount do
				local angle = (pellet - 2) * 2 * math.pi / (pelletCount - 1)
				local offset = Vector3.new(math.cos(angle) * radius, math.sin(angle) * radius, -1)
				local pelletDirection = basis:VectorToWorldSpace(offset.Unit)
				local travel = pelletDirection * config.range
				local impact = workspace:Raycast(origin, travel, params)
				table.insert(impactPositions, impact and impact.Position or (origin + travel))
				recordImpact(impact)
			end
		end
	end

	local didDamage = false
	for target, entry in damageByHumanoid do
		local before = target.Health
		local modelName = target.Parent and target.Parent.Name or "-"
		local protected = DEBUG_DAMAGE and hasForceField(target)
		target:TakeDamage(entry.damage)
		local after = target.Health
		local reason = after < before and "applied" or (protected and "force_field" or "health_unchanged")
		logDamage(config, entry.part, modelName, entry.headshot, entry.damage, before, after, true, protected, reason)
		if target.Health < before then
			didDamage = true
			debugShot(player, "damage_applied", tostring(before - target.Health))
		else
			debugShot(player, "damage_not_applied")
		end
	end

	for _, position in impactPositions do
		createTracer(origin, position, Color3.fromRGB(255, 240, 120), DEBUG_GUN and 0.6 or 0.08, not DEBUG_GUN and player or nil)
	end
	tool.ShotFeedback:FireClient(player, didDamage, impactPositions)
end

local function handleKnifeAttack(player: Player, tool: Tool, config: WeaponConfig)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not character or tool.Parent ~= character or not humanoid or humanoid.Health <= 0 or not root then
		return
	end
	local now = os.clock()
	if now < (nextShotAt[player] or 0) then
		return
	end
	nextShotAt[player] = now + config.interval


	local shoulder = character:FindFirstChild("RightShoulder", true) or character:FindFirstChild("Right Shoulder", true)
	local grip = getGrip(character, tool.Handle)
	local function animateJoint(joint: JointInstance, property: string, windup: CFrame, cut: CFrame)
		local rest = joint[property]
		TweenService:Create(joint, TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ [property] = rest * windup }):Play()
		task.delay(0.07, function()
			if joint.Parent and tool.Parent == character then
				TweenService:Create(joint, TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
					{ [property] = rest * cut }):Play()
			end
		end)
		task.delay(KNIFE_IMPACT_TIME, function()
			if joint.Parent then
				TweenService:Create(joint, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ [property] = rest }):Play()
			end
		end)
	end
	if shoulder and shoulder:IsA("Motor6D") then
		animateJoint(shoulder, "C0", CFrame.Angles(math.rad(-32), 0, math.rad(17)),
			CFrame.Angles(math.rad(-66), math.rad(-29), math.rad(-24)))
	end
	if grip then
		animateJoint(grip, "C1", CFrame.Angles(0, math.rad(-17), math.rad(23)),
			CFrame.Angles(math.rad(16), math.rad(27), math.rad(-46)))
	end
	task.delay(KNIFE_IMPACT_TIME, function()
		if player.Character ~= character or tool.Parent ~= character or humanoid.Health <= 0 or root.Parent ~= character
			or (grip and getGrip(character, tool.Handle) ~= grip) then
			return
		end
		-- Cast a fixed cone from the character. Every ray stops at its first obstruction.
		local params = getShotParams(character)
		local forward = root.CFrame.LookVector
		local flat = Vector3.new(forward.X, 0, forward.Z)
		local target
		local targetPart = "-"
		local closest = math.huge
		if flat.Magnitude > 0.01 then
			local basis = CFrame.lookAlong(root.Position, flat.Unit)
			for yaw = -40, 40, 8 do
				for pitch = -18, 18, 9 do
					local direction = (basis * CFrame.Angles(0, math.rad(yaw), 0)
						* CFrame.Angles(math.rad(pitch), 0, 0)).LookVector
					local hit = workspace:Raycast(root.Position, direction * config.range, params)
					if hit and hit.Distance < closest then
						local candidate = getHumanoidFromHit(hit.Instance)
						if candidate and candidate.Health > 0 then
							target = candidate
							targetPart = hit.Instance.Name
							closest = hit.Distance
						end
					end
				end
			end
		end

		local didDamage = false
		if target then
			local before = target.Health
			local protected = DEBUG_DAMAGE and hasForceField(target)
			local modelName = target.Parent and target.Parent.Name or "-"
			target:TakeDamage(config.damage)
			didDamage = target.Health < before
			logDamage(config, targetPart, modelName, false, config.damage, before, target.Health, true, protected,
				didDamage and "applied" or (protected and "force_field" or "health_unchanged"))
		else
			logDamage(config, "-", "-", false, 0, 0, 0, false, false, "no_visible_target")
		end
		tool.ShotFeedback:FireClient(player, didDamage, {})
	end)
end

local function giveWeapon(player: Player, backpack: Backpack, config: WeaponConfig)
	if backpack:FindFirstChild(config.name) or (player.Character and player.Character:FindFirstChild(config.name)) then
		return
	end

	local tool = createWeapon(config)
	if config.melee then
		tool.FireEvent.OnServerEvent:Connect(function(shooter)
			if shooter == player then
				handleKnifeAttack(shooter, tool, config)
			end
		end)
		tool.Parent = backpack
		return
	end

	local state: MagazineState = {
		rounds = assert(config.magazine),
		reloadVersion = 0,
		reloading = false,
	}
	tool.Unequipped:Connect(function()
		cancelReload(tool, state)
	end)
	tool:GetPropertyChangedSignal("Parent"):Connect(function()
		if tool.Parent ~= player.Character then
			cancelReload(tool, state)
		end
	end)
	tool.Equipped:Connect(function()
		task.defer(function()
			if state.rounds == 0 then
				beginReload(player, tool, config, state)
			end
		end)
	end)
	tool.ReloadEvent.OnServerEvent:Connect(function(requester)
		if requester == player then
			beginReload(player, tool, config, state)
		end
	end)
	tool.FireEvent.OnServerEvent:Connect(function(shooter, cameraOrigin, cameraDirection)
		handleShot(shooter, tool, config, state, cameraOrigin, cameraDirection)
	end)
	tool.AimEvent.OnServerEvent:Connect(function(shooter, aimDirection)
		local character = shooter.Character
		if not character or tool.Parent ~= character or not finiteVector(aimDirection)
			or math.abs(aimDirection.Magnitude - 1) > 0.02 then
			return
		end
		local now = os.clock()
		if now - (lastAimAt[shooter] or -math.huge) < 1 / 24 then
			return
		end
		lastAimAt[shooter] = now
		local root = character:FindFirstChild("HumanoidRootPart")
		local grip = getGrip(character, tool.Handle)
		if root and root:IsA("BasePart") and character:GetAttribute("Sliding") == true then
			local flat = Vector3.new(aimDirection.X, 0, aimDirection.Z)
			if flat.Magnitude > 0.01 then
				local angle = math.atan2(root.CFrame.LookVector:Cross(flat.Unit).Y, root.CFrame.LookVector:Dot(flat.Unit))
				local turn = math.clamp(angle, -math.rad(12), math.rad(12))
				root.CFrame = CFrame.Angles(0, turn, 0) * root.CFrame.Rotation + root.Position
			end
		end
		if root and root:IsA("BasePart") and grip and isForward(root, aimDirection) then
			poseGrip(grip, aimDirection.Unit)
		end
	end)
	tool.Parent = backpack
end

local function drawWeapon(): WeaponConfig
	local ticket = spinRandom:NextInteger(1, totalWeight)
	for _, config in WEAPONS do
		ticket -= config.weight
		if ticket <= 0 then
			return config
		end
	end
	error("Invalid weapon roulette weights")
end

local function getScore(player: Player): IntValue?
	local stats = player:FindFirstChild("leaderstats")
	local score = stats and stats:FindFirstChild("Score")
	if score and score:IsA("IntValue") then
		return score
	end
	return nil
end

local function settleSpin(player: Player, spin: PendingSpin): boolean
	local ownership = ownedWeapons[player]
	if player.Parent ~= Players or not ownership or pendingSpins[player] ~= spin or os.clock() < spin.readyAt then
		return false
	end

	if spin.duplicate then
		local score = getScore(player)
		if not score then
			return false
		end
		score.Value += DUPLICATE_REFUND
	else
		local backpack = player:FindFirstChildOfClass("Backpack")
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if backpack and humanoid and humanoid.Health > 0 then
			local ok, failure = pcall(giveWeapon, player, backpack, spin.config)
			if not ok then
				warn("[WeaponRoulette] Could not deliver weapon:", failure)
				return false
			end
		end
	end

	-- Record settled ownership even if the character is between spawns.
	ownership[spin.config.name] = true
	lastCompletedSpin[player] = spin.id
	pendingSpins[player] = nil
	return true
end

local function settleAfterTimeout(player: Player, spin: PendingSpin)
	if player.Parent ~= Players or pendingSpins[player] ~= spin then
		return
	end
	if not settleSpin(player, spin) then
		task.delay(1, settleAfterTimeout, player, spin)
	end
end

roulette.OnServerInvoke = function(player: Player, action, spinId)
	if action == "complete" then
		if typeof(spinId) ~= "number" then
			return "unavailable"
		end
		if lastCompletedSpin[player] == spinId then
			return "settled"
		end
		local spin = pendingSpins[player]
		if not spin or spin.id ~= spinId then
			return "unavailable"
		end
		local remaining = spin.readyAt - os.clock()
		if remaining > 0 then
			return "early", remaining
		end
		return settleSpin(player, spin) and "settled" or "pending"
	end
	if action ~= "start" then
		return "unavailable"
	end

	local ownership = ownedWeapons[player]
	local score = getScore(player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if player.Parent ~= Players or not ownership or not score
		or not backpack or not humanoid or humanoid.Health <= 0 then
		return "unavailable"
	end
	if pendingSpins[player] then
		return "busy"
	end
	if score.Value < SPIN_COST then
		return "insufficient"
	end

	score.Value -= SPIN_COST
	local ok, config = pcall(drawWeapon)
	if not ok then
		score.Value += SPIN_COST
		warn("[WeaponRoulette] Could not draw weapon:", config)
		return "unavailable"
	end

	nextSpinId += 1
	local duplicate = ownership[config.name] == true
		or backpack:FindFirstChild(config.name) ~= nil
		or character:FindFirstChild(config.name) ~= nil
	local spin = {
		id = nextSpinId,
		config = config,
		duplicate = duplicate,
		readyAt = os.clock() + SPIN_DURATION,
	}
	pendingSpins[player] = spin
	task.delay(SPIN_DURATION + SPIN_COMPLETION_GRACE, settleAfterTimeout, player, spin)
	return duplicate and "duplicate" or "weapon", config.name, spin.id
end

if ENABLE_TEST_COINS and RunService:IsStudio() then
	local testCoins = Instance.new("RemoteEvent")
	testCoins.Name = "WeaponRouletteTestCoins"
	testCoins:SetAttribute("Cooldown", TEST_COIN_COOLDOWN)
	testCoins.OnServerEvent:Connect(function(player)
		if not ENABLE_TEST_COINS or not RunService:IsStudio() or player.Parent ~= Players then
			return
		end
		local score = getScore(player)
		local now = os.clock()
		if not score or now < (nextTestGrantAt[player] or 0) then
			return
		end
		nextTestGrantAt[player] = now + TEST_COIN_COOLDOWN
		score.Value += TEST_COIN_AMOUNT
	end)
	testCoins.Parent = roulette
	roulette:SetAttribute("TestCoinsEnabled", true)
end
roulette.Parent = ReplicatedStorage

local function bindPlayer(player: Player)
	if ownedWeapons[player] then
		return
	end
	local ownership = { BasicPistol = true }
	ownedWeapons[player] = ownership
	task.spawn(function()
		local playerGui = player:WaitForChild("PlayerGui")
		if player.Parent ~= Players then
			return
		end
		local ui = Instance.new("ScreenGui")
		ui.Name = "WeaponRouletteGui"
		ui.ResetOnSpawn = false
		ui.DisplayOrder = 10
		rouletteTemplate:Clone().Parent = ui
		ui.Parent = playerGui
	end)

	local function giveLoadout()
		local character = player.Character
		local backpack = player:FindFirstChildOfClass("Backpack")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if player.Parent ~= Players or not backpack or not humanoid or humanoid.Health <= 0 then
			return
		end
		for _, config in WEAPONS do
			if ownership[config.name] then
				giveWeapon(player, backpack, config)
			end
		end
	end

	player.CharacterAdded:Connect(function()
		task.defer(giveLoadout)
	end)
	player.ChildAdded:Connect(function(child)
		if child:IsA("Backpack") then
			task.defer(giveLoadout)
		end
	end)
	task.defer(giveLoadout)
end

Players.PlayerAdded:Connect(bindPlayer)
for _, player in Players:GetPlayers() do
	bindPlayer(player)
end

Players.PlayerRemoving:Connect(function(player)
	ownedWeapons[player] = nil
	pendingSpins[player] = nil
	lastCompletedSpin[player] = nil
	nextTestGrantAt[player] = nil
	nextShotAt[player] = nil
	lastRequestAt[player] = nil
	lastAimAt[player] = nil
	lastDebugAt[player] = nil
end)
