local DataStoreService = game:GetService("DataStoreService")
-- GunServer.server.luau
-- Builds the weapon Tools and validates every shot on the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local PathfindingService = game:GetService("PathfindingService")

local KNIFE_ATTACKS = {
	Slash = {
		damage = 40, interval = 0.6, range = 6,
		windup = 0.09, impact = 0.19, duration = 0.48,
		yaw = 60, pitch = 24, yawStep = 6, pitchStep = 6,
	},
	Stab = {
		damage = 120, interval = 1.5, range = 5,
		windup = 0.20, impact = 0.27, duration = 0.49,
		yaw = 6, pitch = 6, yawStep = 3, pitchStep = 3,
	},
}
type KnifeAttack = typeof(KNIFE_ATTACKS.Slash)

-- Order controls the default Backpack hotbar order.
type WeaponConfig = {
	name: string, weight: number, damage: number, interval: number, range: number, grip: CFrame,
	melee: boolean?, scoped: boolean?, headDamage: number?, muzzle: Vector3?,
	pellets: number?, spread: number?, automatic: boolean?, adsFov: number?, recoil: number?,
	magazine: number?, reloadTime: number?, flashColor: Color3?, tracerColor: Color3?,
}
local WEAPONS: { WeaponConfig } = {
	{
		name = "BasicPistol", weight = 25, damage = 25, pellets = 1, spread = 0, interval = 0.3, range = 300,
		automatic = false, adsFov = 55, recoil = 2.2, magazine = 12, reloadTime = 1.5,
		grip = CFrame.new(0, -0.25, -0.6),
		muzzle = Vector3.new(0, 0.2, -1.95),
	},
	{
		name = "BasicRifle", weight = 14, damage = 15, pellets = 1, spread = 0, interval = 0.1, range = 350,
		automatic = true, adsFov = 50, recoil = 1, magazine = 30, reloadTime = 2.3,
		grip = CFrame.new(0, -0.30, -0.18),
		muzzle = Vector3.new(0, 0.13, -3.03),
	},
	{
		name = "BasicSMG", weight = 18, damage = 9, pellets = 1, spread = 0, interval = 0.12, range = 160,
		automatic = true, adsFov = 53, recoil = 1.7, magazine = 24, reloadTime = 2.0,
		grip = CFrame.new(0, -0.22, -0.22),
		muzzle = Vector3.new(0, 0.11, -1.78),
	},
	{
		name = "BasicShotgun", weight = 6, damage = 12, pellets = 8, spread = math.rad(4), interval = 0.8, range = 90,
		automatic = false, adsFov = 57, recoil = 3.2, magazine = 6, reloadTime = 2.8,
		grip = CFrame.new(0, -0.24, -0.18),
		muzzle = Vector3.new(0, 0.13, -3.56),
	},
	{
		name = "BasicKnife", weight = 8, damage = KNIFE_ATTACKS.Slash.damage,
		interval = KNIFE_ATTACKS.Slash.interval, range = KNIFE_ATTACKS.Slash.range,
		melee = true, grip = CFrame.new(0, -0.12, 0),
	},
	{
		name = "BasicSniper", weight = 4, damage = 80, headDamage = 120, pellets = 1, spread = 0,
		interval = 1.5, range = 450, automatic = false, adsFov = 20, recoil = 3.6,
		magazine = 5, reloadTime = 3, scoped = true,
		grip = CFrame.new(0, -0.25, -0.18),
		muzzle = Vector3.new(0, 0.13, -3.87),
	},
	{
		name = "MachinePistol", weight = 13, damage = 13, pellets = 1, spread = 0, interval = 0.09, range = 150,
		automatic = true, adsFov = 55, recoil = 1.9, magazine = 24, reloadTime = 1.8,
		grip = CFrame.new(0, -0.25, -0.52),
		muzzle = Vector3.new(0, 0.10, -1.32),
	},
	{
		name = "Revolver", weight = 7, damage = 55, pellets = 1, spread = 0, interval = 0.65, range = 275,
		automatic = false, adsFov = 53, recoil = 3.4, magazine = 6, reloadTime = 3.2,
		grip = CFrame.new(0, -0.25, -0.53),
		muzzle = Vector3.new(0, 0.13, -1.97),
	},
	{
		name = "LMG", weight = 4, damage = 17, pellets = 1, spread = 0, interval = 0.11, range = 350,
		automatic = true, adsFov = 52, recoil = 1.4, magazine = 80, reloadTime = 4.2,
		grip = CFrame.new(0, -0.30, -0.18),
		muzzle = Vector3.new(0, 0.15, -3.85),
	},
	{
		name = "PulseRifle", weight = 1, damage = 28, pellets = 1, spread = 0, interval = 0.22, range = 350,
		automatic = true, adsFov = 50, recoil = 1.3, magazine = 30, reloadTime = 2.4,
		grip = CFrame.new(0, -0.27, -0.18),
		muzzle = Vector3.new(0, 0.12, -3.18),
		flashColor = Color3.fromRGB(63, 255, 225),
		tracerColor = Color3.fromRGB(27, 226, 215),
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
local SKIN_COST = 15
local SKIN_DUPLICATE_REFUND = 7
local SKIN_DRAW_COOLDOWN = 0.8
local ENABLE_TEST_ALL_SKINS = true
local ENABLE_TEST_ALL_WEAPONS = true
local ENABLE_TEST_COINS = true
local TEST_COIN_AMOUNT = 100
local TEST_COIN_COOLDOWN = 0.75

type PendingSpin = {
	id: number,
	playId: number,
	config: WeaponConfig,
	duplicate: boolean,
	readyAt: number,
}
local spinRandom = Random.new()
local ownedWeapons: { [Player]: { [string]: boolean } } = {}
type SkinState = {
	owned: { [string]: boolean },
	equipped: { [string]: string },
	nextDrawAt: number,
}
local playerSkins: { [Player]: SkinState } = {}
local profiles = {}
local sessions = {}
local SKIN_KILL_REWARD = 5
local DAILY_BOT_COIN_LIMIT = 40
local MAX_SKIN_COINS = 1_000_000_000
local SKIN_SCHEMA = 1
local skinStoreName = RunService:IsStudio() and "ArsenalRushSkinsStudio" or "ArsenalRushSkins"
local skinStore
local closing = false

local function isPlaying(player: Player): boolean
	local session = sessions[player]
	return not closing and player.Parent == Players and session ~= nil and session.phase == "Playing"
end
local function canFight(player: Player): boolean
	if isPlaying(player) then return true end
	local session = sessions[player]
	local duel = session and session.duel
	return not closing and player.Parent == Players and duel ~= nil and session.phase == "DuelPlaying"
		and duel.state == "playing" and workspace:GetServerTimeNow() < duel.deadline
end

local function creditSkinCoins(player, amount)
	local profile = profiles[player]
	if not profile or not profile.loaded then return 0 end
	local granted = math.min(amount, MAX_SKIN_COINS - profile.balance.Value)
	if granted > 0 then
		profile.balance.Value += granted
		profile.dirty += 1
	end
	return granted
end

local function creditBotWin(player, amount)
	local profile = profiles[player]
	if not profile or not profile.loaded then return 0 end
	local day = math.floor(os.time() / 86400)
	if profile.botRewardDay ~= day then
		profile.botRewardDay = day
		profile.botRewardCoins = 0
	end
	local granted = creditSkinCoins(player, math.min(amount, DAILY_BOT_COIN_LIMIT - profile.botRewardCoins))
	profile.botRewardCoins += granted
	return granted
end

local skinRandom = Random.new()
local pendingSpins: { [Player]: PendingSpin } = {}
local lastCompletedSpin: { [Player]: number } = {}
local nextSpinId = 0
local nextTestGrantAt: { [Player]: number } = {}

local skinTemplate = script.Parent:WaitForChild("WeaponSkins")
local WeaponSkins = require(skinTemplate)
local clientTemplate = script.Parent:WaitForChild("GunClient")
local rouletteTemplate = script.Parent:WaitForChild("WeaponRouletteClient")
local roulette = Instance.new("RemoteFunction")
roulette.Name = "WeaponRoulette"
roulette:SetAttribute("Cost", SPIN_COST)
roulette:SetAttribute("DuplicateRefund", DUPLICATE_REFUND)
roulette:SetAttribute("Duration", SPIN_DURATION)
skinTemplate:Clone().Parent = roulette
local skinRemote = Instance.new("RemoteFunction")
skinRemote.Name = "SkinRoulette"
skinRemote:SetAttribute("Cost", SKIN_COST)
skinRemote:SetAttribute("DuplicateRefund", SKIN_DUPLICATE_REFUND)
skinRemote:SetAttribute("TestAllSkinsEnabled", ENABLE_TEST_ALL_SKINS and RunService:IsStudio())
skinRemote.Parent = roulette

local weaponNames: { [string]: boolean } = {}
local totalWeight = 0
for _, config in WEAPONS do
	weaponNames[config.name] = true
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

local function addWeaponPart(handle: BasePart, name: string, size: Vector3, offset: CFrame,
	color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local part = makePart(handle.Parent, name, size, color, material)
	if shape then
		part.Shape = shape
	end
	weldToHandle(handle, part, offset)
	return part
end

local function buildMachinePistol(tool: Tool): BasePart
	local steel = Color3.fromRGB(65, 72, 82)
	local dark = Color3.fromRGB(24, 28, 33)
	local handle = makePart(tool, "Handle", Vector3.new(0.42, 0.32, 1.35), steel, Enum.Material.Metal)
	addWeaponPart(handle, "Barrel", Vector3.new(0.20, 0.20, 0.72), CFrame.new(0, 0.10, -0.96), dark, Enum.Material.Metal)
	addWeaponPart(handle, "Grip", Vector3.new(0.32, 0.64, 0.39),
		CFrame.new(0, -0.40, 0.28) * CFrame.Angles(math.rad(-14), 0, 0), dark, Enum.Material.SmoothPlastic)
	addWeaponPart(handle, "Magazine", Vector3.new(0.26, 0.40, 0.30), CFrame.new(0, -0.76, 0.36), dark, Enum.Material.Metal)
	return handle
end

local function buildRevolver(tool: Tool): BasePart
	local steel = Color3.fromRGB(134, 140, 152)
	local dark = Color3.fromRGB(66, 70, 82)
	local handle = makePart(tool, "Handle", Vector3.new(0.43, 0.24, 1.18), steel, Enum.Material.Metal)
	local barrelAxis = CFrame.Angles(0, math.pi / 2, 0)
	addWeaponPart(handle, "Barrel", Vector3.new(1.35, 0.24, 0.24),
		CFrame.new(0, 0.13, -1.295) * barrelAxis, steel, Enum.Material.Metal, Enum.PartType.Cylinder)
	addWeaponPart(handle, "Cylinder", Vector3.new(0.61, 0.65, 0.65),
		CFrame.new(0, 0.03, -0.23) * barrelAxis, dark, Enum.Material.Metal, Enum.PartType.Cylinder)
	for chamber = 0, 5 do
		local angle = chamber * math.pi / 3
		addWeaponPart(handle, "Chamber", Vector3.new(0.03, 0.12, 0.12),
			CFrame.new(0.23 * math.sin(angle), 0.03 + 0.23 * math.cos(angle), -0.543) * barrelAxis,
			Color3.fromRGB(31, 34, 41), Enum.Material.Metal, Enum.PartType.Cylinder)
	end
	addWeaponPart(handle, "Grip", Vector3.new(0.35, 0.71, 0.49),
		CFrame.new(0, -0.43, 0.29) * CFrame.Angles(math.rad(-24), 0, 0),
		Color3.fromRGB(91, 55, 40), Enum.Material.Wood)
	return handle
end

local function buildLMG(tool: Tool): BasePart
	local receiver = Color3.fromRGB(77, 83, 68)
	local dark = Color3.fromRGB(32, 37, 41)
	local handle = makePart(tool, "Handle", Vector3.new(0.68, 0.56, 1.55), receiver, Enum.Material.Metal)
	addWeaponPart(handle, "Handguard", Vector3.new(0.53, 0.41, 1.52), CFrame.new(0, 0.10, -1.45), receiver, Enum.Material.Metal)
	addWeaponPart(handle, "Barrel", Vector3.new(0.22, 0.22, 1.70), CFrame.new(0, 0.15, -3.00), dark, Enum.Material.Metal)
	addWeaponPart(handle, "BoxMagazine", Vector3.new(0.88, 0.71, 0.70), CFrame.new(0.03, -0.51, -0.35), dark, Enum.Material.Metal)
	addWeaponPart(handle, "Stock", Vector3.new(0.43, 0.44, 0.90), CFrame.new(0, 0.03, 1.14), dark, Enum.Material.SmoothPlastic)
	addWeaponPart(handle, "Grip", Vector3.new(0.33, 0.63, 0.36), CFrame.new(0, -0.44, 0.35), dark, Enum.Material.SmoothPlastic)
	return handle
end

local function buildPulseRifle(tool: Tool): BasePart
	local shell = Color3.fromRGB(137, 153, 166)
	local dark = Color3.fromRGB(28, 41, 54)
	local glow = Color3.fromRGB(38, 237, 215)
	local handle = makePart(tool, "Handle", Vector3.new(0.53, 0.55, 1.42), shell, Enum.Material.Metal)
	addWeaponPart(handle, "Handguard", Vector3.new(0.61, 0.46, 1.57), CFrame.new(0, 0.09, -1.43), dark, Enum.Material.Metal)
	addWeaponPart(handle, "Barrel", Vector3.new(0.34, 0.28, 1.10), CFrame.new(0, 0.12, -2.63), shell, Enum.Material.Metal)
	addWeaponPart(handle, "Stock", Vector3.new(0.41, 0.42, 0.81), CFrame.new(0, 0.04, 1.07), shell, Enum.Material.Metal)
	addWeaponPart(handle, "Grip", Vector3.new(0.34, 0.59, 0.38), CFrame.new(0, -0.42, 0.27), dark, Enum.Material.SmoothPlastic)
	addWeaponPart(handle, "EnergyCell", Vector3.new(0.39, 0.48, 0.47), CFrame.new(0, -0.44, -0.40), glow, Enum.Material.Neon)
	for _, side in { -1, 1 } do
		addWeaponPart(handle, "EnergyRail", Vector3.new(0.06, 0.09, 1.26),
			CFrame.new(side * 0.31, 0.16, -1.49), glow, Enum.Material.Neon)
	end
	return handle
end

local WORLD_MODELS = {
	BasicPistol = buildPistol,
	BasicRifle = buildRifle,
	BasicSMG = buildSMG,
	BasicShotgun = buildShotgun,
	BasicKnife = buildKnife,
	BasicSniper = buildSniper,
	MachinePistol = buildMachinePistol,
	Revolver = buildRevolver,
	LMG = buildLMG,
	PulseRifle = buildPulseRifle,
}

local function createWeapon(config: WeaponConfig): Tool
	local tool = Instance.new("Tool")
	tool.Name = config.name
	tool.ToolTip = config.name
	tool:SetAttribute("ArsenalCombatWeapon", true)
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

	if config.melee then
		for name, attack in KNIFE_ATTACKS do
			tool:SetAttribute(name .. "Interval", attack.interval)
			tool:SetAttribute(name .. "Windup", attack.windup)
			tool:SetAttribute(name .. "Impact", attack.impact)
			tool:SetAttribute(name .. "Duration", attack.duration)
		end
	else
		-- Attributes are replicated for presentation. The server uses config and magazine state.
		tool:SetAttribute("FlashColor", config.flashColor)
		tool:SetAttribute("TracerColor", config.tracerColor)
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

local function createMuzzleFlash(position: Vector3, owner: Player?, color: Color3)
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
	flash.Color = color
	if owner then flash:SetAttribute("GunEffectOwner", owner.UserId) end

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
	if not canFight(player) then return end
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

local function duelContains(duel, character)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then return false end
	local localPos = duel.origin:PointToObjectSpace(root.Position)
	return math.abs(localPos.X) <= 45 and math.abs(localPos.Z) <= 45 and localPos.Y >= -5 and localPos.Y <= 36
end

local function weaponHitDamage(config, target, part)
	local model = target.Parent
	local headshot = model ~= nil and part == model:FindFirstChild("Head")
	return (headshot and config.headDamage) or config.damage, headshot
end

local function applyCombatDamage(attacker: Player, target: Humanoid, damage: number)
	if not canFight(attacker) or target.Health <= 0 then
		return
	end
	local model = target.Parent
	local victim = model and model:IsA("Model") and Players:GetPlayerFromCharacter(model)
	if victim and (victim == attacker or victim.Character ~= model) then return end
	local duel = sessions[attacker].duel
	if duel then
		if duel.difficulty then
			if model == duel.characters[2] and attacker.Character == duel.characters[1]
				and duelContains(duel, model) and duelContains(duel, attacker.Character) then
				target:TakeDamage(damage)
				if target.Health <= 0 then duel.botDefeatedRoundId = duel.roundId end
			end
		else
			local opponent = duel.players[1] == attacker and duel.players[2] or duel.players[1]
			if victim == opponent and canFight(opponent) and duelContains(duel, model)
				and duelContains(duel, attacker.Character) then target:TakeDamage(damage) end
		end
		return
	end
	if (model and model:GetAttribute("ArsenalDuelBot")) or (victim and not isPlaying(victim)) then return end
	target:TakeDamage(damage)
	if victim and target.Health <= 0 and not target:GetAttribute("SkinKillRewarded") then
		target:SetAttribute("SkinKillRewarded", true)
		creditSkinCoins(attacker, SKIN_KILL_REWARD)
	end
end

local function handleShot(player: Player, tool: Tool, config: WeaponConfig, state: MagazineState, cameraOrigin: Vector3, cameraDirection: Vector3)
	if not canFight(player) then return end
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
	createMuzzleFlash(origin, player, config.flashColor or Color3.fromRGB(255, 180, 35))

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
		local damage, headshot = weaponHitDamage(config, target, impact.Instance)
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
		applyCombatDamage(player, target, entry.damage)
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
		createTracer(origin, position, config.tracerColor or Color3.fromRGB(255, 240, 120), DEBUG_GUN and 0.6 or 0.08, not DEBUG_GUN and player or nil)
	end
	tool.ShotFeedback:FireClient(player, didDamage, impactPositions)
end

local function applyKnifeHit(player: Player, tool: Tool, config: WeaponConfig, attack: KnifeAttack,
	character: Model, root: BasePart, aimDirection: Vector3?)
	local forward = root.CFrame.LookVector
	local flat = Vector3.new(forward.X, 0, forward.Z)
	local target: Humanoid? = nil
	local targetPart = "-"
	local closest = math.huge
	if flat.Magnitude > 0.01 and (not aimDirection or isForward(root, aimDirection)) then
		local direction = aimDirection or flat.Unit
		local up = math.abs(direction.Y) > 0.98 and Vector3.zAxis or WORLD_UP
		local basis = CFrame.lookAlong(root.Position, direction, up)
		local params = getShotParams(character)
		for yaw = -attack.yaw, attack.yaw, attack.yawStep do
			for pitch = -attack.pitch, attack.pitch, attack.pitchStep do
				local ray = (basis * CFrame.Angles(0, math.rad(yaw), 0)
					* CFrame.Angles(math.rad(pitch), 0, 0)).LookVector
				local hit = workspace:Raycast(root.Position, ray * attack.range, params)
				if hit and hit.Distance < closest then
					local candidate = getHumanoidFromHit(hit.Instance)
					local candidateRoot = candidate and candidate.RootPart
					-- A stab requires both the impact and the target's root to be in reach.
					local inRange = not aimDirection
						or (candidateRoot and (candidateRoot.Position - root.Position).Magnitude <= attack.range)
					if candidate and candidate.Health > 0 and inRange then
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
		applyCombatDamage(player, target, attack.damage)
		didDamage = target.Health < before
		logDamage(config, targetPart, modelName, false, attack.damage, before, target.Health, true, protected,
			didDamage and "applied" or (protected and "force_field" or "health_unchanged"))
	else
		logDamage(config, "-", "-", false, 0, 0, 0, false, false, "no_visible_target")
	end
	tool.ShotFeedback:FireClient(player, didDamage, {})
end

local function handleKnifeAttack(player: Player, tool: Tool, config: WeaponConfig, mode, direction)
	if not canFight(player) then return end
	local playId = sessions[player].playId
	if mode ~= "Slash" and mode ~= "Stab" then
		return
	end
	local stabbing = mode == "Stab"
	local aimDirection: Vector3? = nil
	if stabbing then
		if not finiteVector(direction) or math.abs(direction.Magnitude - 1) > 0.02 then
			return
		end
		aimDirection = direction.Unit
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if not character or tool.Parent ~= character or not humanoid or humanoid.Health <= 0 or not root then
		return
	end
	local attack = KNIFE_ATTACKS[mode]
	local now = os.clock()
	if now < (nextShotAt[player] or 0) then
		return
	end
	nextShotAt[player] = now + attack.interval

	local shoulder = character:FindFirstChild("RightShoulder", true) or character:FindFirstChild("Right Shoulder", true)
	local elbow = character:FindFirstChild("RightElbow", true)
	local grip = getGrip(character, tool.Handle)
	local shoulderRest = shoulder and shoulder:IsA("Motor6D") and shoulder.C0 or nil
	local elbowRest = elbow and elbow:IsA("Motor6D") and elbow.C0 or nil
	local gripRest = grip and grip.C1
	-- Apply the shoulder rotation in torso space. The Animator still drives Transform.
	local windup = stabbing and CFrame.Angles(math.rad(-27), 0, math.rad(19))
		or CFrame.Angles(math.rad(104), math.rad(28), math.rad(51))
	local strike = stabbing and CFrame.Angles(math.rad(92), math.rad(-12), math.rad(-9))
		or CFrame.Angles(math.rad(53), math.rad(-26), math.rad(-67))
	local elbowWindup = CFrame.Angles(math.rad(-65), 0, 0)
	local elbowStrike = CFrame.Angles(math.rad(stabbing and -6 or -20), 0, 0)
	local impactApplied = false
	local frameConnection: RBXScriptConnection
	local parentConnection: RBXScriptConnection
	local finished = false
	local function finish()
		if finished then
			return
		end
		finished = true
		frameConnection:Disconnect()
		parentConnection:Disconnect()
		if shoulderRest and shoulder.Parent then
			shoulder.C0 = shoulderRest
		end
		if elbowRest and elbow.Parent then
			elbow.C0 = elbowRest
		end
		if gripRest and grip.Parent then
			grip.C1 = gripRest
		end
	end

	frameConnection = RunService.Heartbeat:Connect(function()
		if player.Character ~= character or tool.Parent ~= character or humanoid.Health <= 0 or root.Parent ~= character then
			finish()
			return
		end
		local elapsed = os.clock() - now
		local from, to, elbowFrom, elbowTo, progress, gripBlend
		if elapsed < attack.windup then
			from, to = CFrame.identity, windup
			elbowFrom, elbowTo = CFrame.identity, elbowWindup
			progress = TweenService:GetValue(elapsed / attack.windup, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			gripBlend = 0
		elseif elapsed < attack.impact then
			from, to = windup, strike
			elbowFrom, elbowTo = elbowWindup, elbowStrike
			progress = (elapsed - attack.windup) / (attack.impact - attack.windup)
			progress = progress * progress
			gripBlend = progress
		else
			from, to = strike, CFrame.identity
			elbowFrom, elbowTo = elbowStrike, CFrame.identity
			progress = TweenService:GetValue(math.clamp((elapsed - attack.impact) / (attack.duration - attack.impact), 0, 1),
				Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			gripBlend = 1 - progress
		end
		if shoulderRest and shoulder.Parent then
			shoulder.C0 = CFrame.new(shoulderRest.Position) * from:Lerp(to, progress) * shoulderRest.Rotation
		end
		if elbowRest and elbow.Parent then
			elbow.C0 = elbowRest * elbowFrom:Lerp(elbowTo, progress)
		end
		if aimDirection and gripRest and grip.Parent and grip.Part0 and isForward(root, aimDirection) then
			local up = math.abs(aimDirection.Y) > 0.98 and Vector3.zAxis or WORLD_UP
			local blade = CFrame.lookAlong(Vector3.zero, aimDirection, up) * CFrame.Angles(-math.pi / 2, 0, 0)
			local pivot = grip.Part0.CFrame * grip.C0
			grip.C1 = gripRest:Lerp(blade:ToObjectSpace(pivot.Rotation) + gripRest.Position, gripBlend)
		end
		if not impactApplied and elapsed >= attack.impact and canFight(player)
			and sessions[player].playId == playId and tool.Parent == character then
			impactApplied = true
			applyKnifeHit(player, tool, config, attack, character, root, aimDirection)
		end
		if elapsed >= attack.duration then
			finish()
		end
	end)
	parentConnection = tool:GetPropertyChangedSignal("Parent"):Connect(finish)
end

local function giveWeapon(player: Player, backpack: Backpack, config: WeaponConfig)
	if backpack:FindFirstChild(config.name) or (player.Character and player.Character:FindFirstChild(config.name)) then
		return
	end

	local tool = createWeapon(config)
	local skins = playerSkins[player]
	local skinId = skins and skins.equipped[config.name] or "Default"
	WeaponSkins.apply(tool, skinId)
	tool:SetAttribute("SkinId", skinId)
	if config.melee then
		tool.FireEvent.OnServerEvent:Connect(function(shooter, mode, direction)
			if shooter == player then
				handleKnifeAttack(shooter, tool, config, mode, direction)
			end
		end)
		tool.Parent = backpack
		return tool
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
		if not canFight(shooter) or not character or tool.Parent ~= character or not finiteVector(aimDirection)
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
	return tool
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

local function getWeaponCoins(player: Player): IntValue?
	local stats = player:FindFirstChild("leaderstats")
	local score = stats and stats:FindFirstChild("WeaponCoins")
	if score and score:IsA("IntValue") then
		return score
	end
	return nil
end

local function drawSkin(): string
	local ticket = skinRandom:NextInteger(1, 100)
	for _, skin in WeaponSkins.catalog do
		ticket -= skin.weight
		if ticket <= 0 then
			return skin.id
		end
	end
	error("Invalid skin roulette weights")
end

skinRemote.OnServerInvoke = function(player: Player, action, weaponName, skinId)
	local session = sessions[player]
	local skins = playerSkins[player]
	local profile = profiles[player]
	if not session or session.phase ~= "Lobby" or not skins or not profile or not profile.loaded or closing then
		return "unavailable"
	end

	local status, winner = "ready", nil
	if action == "draw" then
		local now = os.clock()
		if now < skins.nextDrawAt then
			return "busy"
		elseif profile.balance.Value < SKIN_COST then
			return "insufficient"
		end
		winner = drawSkin()
		local duplicate = skins.owned[winner] == true
		skins.nextDrawAt = now + SKIN_DRAW_COOLDOWN
		skins.owned[winner] = true
		profile.balance.Value -= SKIN_COST - (duplicate and SKIN_DUPLICATE_REFUND or 0)
		profile.dirty += 1
		status = duplicate and "duplicate" or "granted"
	elseif action == "equip" then
		if typeof(weaponName) ~= "string" or not weaponNames[weaponName]
			or typeof(skinId) ~= "string" or not skins.owned[skinId] or not WeaponSkins.byId[skinId] then
			return "invalid_selection"
		end
		skins.equipped[weaponName] = if skinId == "Default" then nil else skinId
		profile.dirty += 1
		status = "equipped"
	elseif action == "test_all" and ENABLE_TEST_ALL_SKINS and RunService:IsStudio() then
		for _, skin in WeaponSkins.catalog do
			skins.owned[skin.id] = true
		end
		profile.dirty += 1
		status = "all_granted"
	elseif action ~= "state" then
		return "unavailable"
	end
	return status, {
		owned = table.clone(skins.owned),
		equipped = table.clone(skins.equipped),
		weapons = table.clone(weaponNames),
	}, winner
end

local function settleSpin(player: Player, spin: PendingSpin): boolean
	local ownership = ownedWeapons[player]
	if not isPlaying(player) or spin.playId ~= sessions[player].playId
		or not ownership or pendingSpins[player] ~= spin or os.clock() < spin.readyAt then
		return false
	end

	if spin.duplicate then
		local score = getWeaponCoins(player)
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
	if not isPlaying(player) or closing then return "unavailable" end
	if action == "complete" then
		if typeof(spinId) ~= "number" then
			return "unavailable"
		end
		if lastCompletedSpin[player] == spinId then
			return "settled"
		end
		local spin = pendingSpins[player]
		if not spin or spin.id ~= spinId or spin.playId ~= sessions[player].playId then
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
	local score = getWeaponCoins(player)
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
		playId = sessions[player].playId,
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
		if not ENABLE_TEST_COINS or not RunService:IsStudio() or not isPlaying(player) then
			return
		end
		local score = getWeaponCoins(player)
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
if ENABLE_TEST_ALL_WEAPONS and RunService:IsStudio() then
	local testAllWeapons = Instance.new("RemoteFunction")
	testAllWeapons.Name = "WeaponRouletteTestAllWeapons"
	testAllWeapons.OnServerInvoke = function(player: Player)
		if not ENABLE_TEST_ALL_WEAPONS or not RunService:IsStudio() or not isPlaying(player) then
			return "unavailable"
		end
		if pendingSpins[player] then
			return "busy"
		end

		local ownership = ownedWeapons[player]
		local backpack = player:FindFirstChildOfClass("Backpack")
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not ownership or not backpack or not character or not humanoid or humanoid.Health <= 0 then
			return "unavailable"
		end

		-- This loop does not yield. A second request sees the Tools and ownership from the first.
		local changed = false
		for _, config in WEAPONS do
			local name = config.name
			if not backpack:FindFirstChild(name) and not character:FindFirstChild(name) then
				giveWeapon(player, backpack, config)
				changed = true
			end
			if not ownership[name] then
				ownership[name] = true
				changed = true
			end
		end
		return changed and "granted" or "already_owned"
	end
	testAllWeapons.Parent = roulette
	roulette:SetAttribute("TestAllWeaponsEnabled", true)
end
local matchRemote = Instance.new("RemoteFunction")
matchRemote.Name = "Match"
matchRemote.Parent = roulette

Players.CharacterAutoLoads = false

local lobby = Instance.new("Model")
lobby.Name = "ArsenalRushLobby"
local originalSpawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
local lobbyOrigin = CFrame.new((originalSpawn and originalSpawn.Position or Vector3.zero) + Vector3.new(0, 512, 0))

local function staticPart(parent, name, size, frame, color, material, collide, transparency)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = frame
	part.Color = color
	part.Material = material
	part.Transparency = transparency or 0
	part.Anchored = true
	part.CanCollide = collide
	part.CanTouch = false
	part.CanQuery = collide
	part.CastShadow = collide and part.Transparency == 0
	part.Parent = parent
	return part
end

local navy = Color3.fromRGB(22, 32, 49)
local teal = Color3.fromRGB(55, 231, 206)
local violet = Color3.fromRGB(165, 100, 255)
local steel = Color3.fromRGB(42, 52, 71)
local function lobbyPart(name, size, x, y, z, color, material, collide, yaw)
	local frame = lobbyOrigin * CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(yaw or 0), 0)
	return staticPart(lobby, name, size, frame, color, material, collide)
end

local function lobbySign(text, width, height, x, y, z, color, yaw)
	local panel = lobbyPart("Sign", Vector3.new(width, height, 0.35), x, y, z, navy, Enum.Material.Metal, false, yaw)
	local gui = Instance.new("SurfaceGui")
	gui.LightInfluence = 0
	gui.Parent = panel
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.Font = Enum.Font.GothamBlack
	label.TextColor3 = color
	label.TextScaled = true
	label.Parent = gui
	return panel, label
end

lobbyPart("MetalFloor", Vector3.new(180, 2, 160), 0, -1, 0, navy, Enum.Material.DiamondPlate, true)
lobbyPart("Ceiling", Vector3.new(184, 2, 164), 0, 35, 0, navy, Enum.Material.Metal, true)
for _, side in { -1, 1 } do
	local color = side < 0 and teal or violet
	lobbyPart("SideBulkhead", Vector3.new(2, 36, 162), side * 90, 17, 0, navy, Enum.Material.Metal, true)
	lobbyPart("EndBulkhead", Vector3.new(182, 36, 2), 0, 17, side * 80, navy, Enum.Material.Metal, true)
	lobbyPart("CeilingLight", Vector3.new(0.8, 0.4, 148), side * 46, 33.7, 0, color, Enum.Material.Neon, false)
	lobbyPart("PortalGuide", Vector3.new(0.35, 0.08, 106), side * 35, 0.07, -6, color, Enum.Material.Neon, false)
	for _, z in { -54, -18, 18, 54 } do
		lobbyPart("BulkheadRib", Vector3.new(3.5, 34, 4), side * 87, 17, z, steel, Enum.Material.Metal, true)
	end
end
for _, x in { -60, 0, 60 } do
	for _, z in { -45, 0, 45 } do
		local fixture = lobbyPart("LightFixture", Vector3.new(11, 0.3, 1), x, 33.8, z,
			x < 0 and teal or violet, Enum.Material.Neon, false)
		local light = Instance.new("SurfaceLight")
		light.Face = Enum.NormalId.Bottom
		light.Angle = 115
		light.Range = 54
		light.Brightness = 1.6
		light.Shadows = false
		light.Color = fixture.Color
		light.Parent = fixture
	end
end
lobbySign("ARSENAL RUSH", 70, 12, 0, 25, -78, teal, 180)
lobbySign("CONTROLS  |  WASD / MOVE  -  R / RELOAD  -  G / WEAPONS", 74, 6, 0, 13, 78, teal, 0)
local _, mapLabel = lobbySign("", 48, 7, 0, 15, -78, violet, 180)
local function updateMapSign()
	mapLabel.Text = "ACTIVE ARENA  |  " .. (workspace:GetAttribute("CombatMapName") or "LOADING")
end
workspace:GetAttributeChangedSignal("CombatMapName"):Connect(updateMapSign)
updateMapSign()

for _, y in { 9, 13, 17 } do
	local ring = lobbyPart("HologramRing", Vector3.new(0.35, 10 + y / 2, 10 + y / 2),
		0, y, 0, y == 13 and violet or teal, Enum.Material.Neon, false)
	ring.Shape = Enum.PartType.Cylinder
	ring.CFrame *= CFrame.Angles(0, 0, math.pi / 2)
	ring.Transparency = 0.48
end
lobbyPart("HologramBase", Vector3.new(14, 1, 14), 0, 0.5, 0, steel, Enum.Material.Metal, true)

local function portal(title, x, color)
	for _, side in { -1, 1 } do
		lobbyPart("PortalColumn", Vector3.new(2.5, 14, 3), x + side * 10, 7, -59,
			steel, Enum.Material.Metal, true)
		lobbyPart("PortalLight", Vector3.new(0.45, 13, 0.45), x + side * 8.5, 7, -58,
			color, Enum.Material.Neon, false)
	end
	local panel = lobbySign(title, 19, 4, x, 12.5, -58, color, 180)
	local trigger = Instance.new("Attachment")
	trigger.Position = Vector3.new(0, -9, 0)
	trigger.Parent = panel
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = title
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = trigger
	return prompt
end
local playPortal = portal("PLAY", -35, teal)
local duelPortal = portal("1V1 DUEL", 35, violet)
lobbySign("SKIN ROULETTE", 24, 5, 75, 10, 14, violet, 90)
local skinCounter = lobbyPart("SkinCounter", Vector3.new(6, 4, 24), 74, 2, 14, steel, Enum.Material.Metal, true)
local skinPrompt = Instance.new("ProximityPrompt")
skinPrompt.ActionText = "SKIN ROULETTE"
skinPrompt.MaxActivationDistance = 12
skinPrompt.Parent = skinCounter
lobbySign("WEAPONS DISPLAY", 26, 5, -75, 10, 14, teal, -90)
for index, config in { WEAPONS[1], WEAPONS[2], WEAPONS[#WEAPONS] } do
	local z = (index - 2) * 12 + 14
	lobbyPart("DisplayStand", Vector3.new(6, 3, 8), -74, 1.5, z, steel, Enum.Material.Metal, true)
	local display = Instance.new("Model")
	display.Name = config.name
	WORLD_MODELS[config.name](display)
	for _, item in display:GetDescendants() do
		if item:IsA("BasePart") then item.Anchored = true end
	end
	display:PivotTo(lobbyOrigin * CFrame.new(-74, 4.6, z))
	display.Parent = lobby
end
-- The metal floor supports the character. The invisible SpawnLocation only routes respawns.
local lobbySpawnSurface = lobbyOrigin * CFrame.new(0, 0, 10)
local lobbySpawn = Instance.new("SpawnLocation")
lobbySpawn.Name = "LobbySpawn"
lobbySpawn:SetAttribute("ArsenalLobbySpawn", true)
lobbySpawn.Size = Vector3.new(8, 0.1, 8)
lobbySpawn.CFrame = lobbySpawnSurface * CFrame.new(0, -lobbySpawn.Size.Y / 2, 0)
lobbySpawn.CanCollide = false
lobbySpawn.CanTouch = false
lobbySpawn.CanQuery = false
lobbySpawn.CastShadow = false
lobbySpawn.Transparency = 1
lobbySpawn.Anchored = true
lobbySpawn.Neutral = true
lobbySpawn.Duration = 0
lobbySpawn.Parent = lobby

local function spawnMark(name, size, x, z)
	staticPart(lobby, name, size, lobbySpawnSurface * CFrame.new(x, size.Y / 2, z),
		teal, Enum.Material.Neon, false)
end
for _, side in { -1, 1 } do
	spawnMark("SpawnBorder", Vector3.new(8, 0.04, 0.18), 0, side * 3.91)
	spawnMark("SpawnBorder", Vector3.new(0.18, 0.04, 7.64), side * 3.91, 0)
end
spawnMark("SpawnCross", Vector3.new(2.4, 0.04, 0.18), 0, 0)
spawnMark("SpawnCross", Vector3.new(0.18, 0.04, 2.4), 0, 0)
lobby.Parent = workspace

local function setPhase(player, session, phase)
	session.phase = phase
	player:SetAttribute("MatchState", phase)
end

local function profileKey(player)
	return "player_" .. player.UserId
end

local function decodeProfile(raw)
	if raw ~= nil and (type(raw) ~= "table" or raw.schema ~= SKIN_SCHEMA
		or type(raw.revision) ~= "number" or raw.revision < 0 or raw.revision % 1 ~= 0) then
		return nil
	end
	local owned, equipped = { Default = true }, {}
	local coins = raw and raw.coins
	coins = if type(coins) == "number" and coins == coins
		then math.floor(math.clamp(coins, 0, MAX_SKIN_COINS)) else 0
	if raw and type(raw.owned) == "table" then
		for id, value in raw.owned do
			if value == true and WeaponSkins.byId[id] then owned[id] = true end
		end
	end
	if raw and type(raw.equipped) == "table" then
		for weapon, id in raw.equipped do
			if weaponNames[weapon] and type(id) == "string" and owned[id] and id ~= "Default" then
				equipped[weapon] = id
			end
		end
	end
	local botDay = raw and raw.botRewardDay
	local botCoins = raw and raw.botRewardCoins
	botDay = if type(botDay) == "number" and botDay >= 0 and botDay % 1 == 0 then botDay else 0
	botCoins = if type(botCoins) == "number" and botCoins == botCoins
		then math.floor(math.clamp(botCoins, 0, DAILY_BOT_COIN_LIMIT)) else 0
	return { owned = owned, equipped = equipped, nextDrawAt = 0 }, coins, raw and raw.revision or 0, botDay, botCoins
end

local function loadProfile(player, profile)
	for attempt = 1, 3 do
		local ok, raw = pcall(function()
			skinStore = skinStore or DataStoreService:GetDataStore(skinStoreName)
			return skinStore:GetAsync(profileKey(player))
		end)
		if profiles[player] ~= profile or player.Parent ~= Players or closing then return end
		if ok then
			local skins, coins, revision, botDay, botCoins = decodeProfile(raw)
			if skins then
				playerSkins[player] = skins
				profile.balance.Value = coins
				profile.revision = revision
				profile.botRewardDay, profile.botRewardCoins = botDay, botCoins
				profile.loaded = true
				player:SetAttribute("SkinDataStatus", "Ready")
				return
			end
			break
		end
		warn("[ARSENAL RUSH] Skin data load failed", player.UserId, raw)
		if attempt < 3 then task.wait(attempt) end
	end
	player:SetAttribute("SkinDataStatus", "Unavailable")
end

local function saveProfile(player, profile, final)
	if not profile.loaded or profile.conflict then return end
	if final then
		while profile.saving do task.wait(0.1) end
	end
	if profile.saving or profile.saved == profile.dirty or profile.conflict then return end
	profile.saving = true
	local attempts = if final then 3 else 1
	for attempt = 1, attempts do
		local skins = playerSkins[player]
		local version = profile.dirty
		local revision = profile.revision
		local payload = {
			schema = SKIN_SCHEMA, revision = revision + 1, coins = profile.balance.Value,
			owned = table.clone(skins.owned), equipped = table.clone(skins.equipped),
			botRewardDay = profile.botRewardDay, botRewardCoins = profile.botRewardCoins,
		}
		local ok, saved = pcall(function()
			return skinStore:UpdateAsync(profileKey(player), function(current)
				if current == nil and revision == 0
					or type(current) == "table" and current.schema == SKIN_SCHEMA and current.revision == revision then
					return payload
				end
				return nil
			end)
		end)
		if ok then
			if saved then
				profile.revision = payload.revision
				profile.saved = version
			else
				profile.conflict = true
				profile.loaded = false
				player:SetAttribute("SkinDataStatus", "Unavailable")
				warn("[ARSENAL RUSH] Skin save revision conflict", player.UserId)
			end
			break
		end
		warn("[ARSENAL RUSH] Skin data save failed", player.UserId, saved)
		if attempt < attempts then task.wait(attempt) end
	end
	profile.saving = false
end

local function getCombatSpawnSurface()
	local map = workspace:FindFirstChild("ArenaMap")
	if not map then return nil end
	local surface = map:GetAttribute("CombatSpawnSurface")
	if typeof(surface) == "CFrame" then return surface end

	-- A place still running the prior ArenaMap revision publishes a raised marker.
	local raisedSpawn = map:GetAttribute("CombatSpawn")
	if typeof(raisedSpawn) == "CFrame" then return raisedSpawn * CFrame.new(0, -5, 0) end
	return nil
end

local function clearCombatWeapons(player)
	local character = player.Character
	local function isCombatTool(child)
		return child:IsA("Tool") and weaponNames[child.Name]
			and (child:GetAttribute("ArsenalCombatWeapon") == true or child:FindFirstChild("FireEvent") ~= nil)
	end
	if character then
		local equipped = character:FindFirstChildOfClass("Tool")
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if equipped and isCombatTool(equipped) and humanoid then humanoid:UnequipTools() end
	end
	local function clear(container)
		if not container then return end
		for _, child in container:GetChildren() do
			if isCombatTool(child) then
				child:Destroy()
			end
		end
	end
	clear(character)
	clear(player:FindFirstChildOfClass("Backpack"))
	clear(player:FindFirstChild("StarterGear"))
end

local function resetRun(player, session)
	session.playId += 1
	ownedWeapons[player] = {}
	pendingSpins[player] = nil
	lastCompletedSpin[player] = nil
	nextShotAt[player] = nil
	lastRequestAt[player] = nil
	lastAimAt[player] = nil
	local coins = getWeaponCoins(player)
	if coins then coins.Value = 0 end
	clearCombatWeapons(player)
end

local function placeCharacterAtSpawn(character, surface)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	assert(humanoid and root and root:IsA("BasePart"), "Spawn requires a humanoid and root part")

	local rootHeight = humanoid.HipHeight + root.Size.Y / 2
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		local leg = character:FindFirstChild("Left Leg") or character:FindFirstChild("Right Leg")
		if leg and leg:IsA("BasePart") then rootHeight += leg.Size.Y end
	end
	-- PivotTo moves the model pivot, which may be offset from HumanoidRootPart.
	local rootToPivot = root.CFrame:ToObjectSpace(character:GetPivot())
	local targetRoot = surface * CFrame.new(0, rootHeight + 0.05, 0)
	character:PivotTo(targetRoot * rootToPivot)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
end

local spawnPlayer

local function completeLobbyReturn(player, session): boolean
	if sessions[player] ~= session or session.phase ~= "Returning" then return false end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not character.Parent or not root or not root:IsA("BasePart")
		or not humanoid or humanoid.Health <= 0 then return false end
	placeCharacterAtSpawn(character, lobbySpawnSurface)
	root.Anchored = false
	if not session.loading then setPhase(player, session, "Lobby") end
	return true
end

local function sendToLobby(player, session)
	setPhase(player, session, "Returning")
	resetRun(player, session)
	if not completeLobbyReturn(player, session) and not session.loading then
		task.defer(spawnPlayer, player, session)
	end
end

-- One isolated arena per server. Additional pairs stay in the FIFO queue.
local duelRemote = Instance.new("RemoteFunction")
duelRemote.Name = "Duel"
duelRemote.Parent = roulette
local duelUpdate = Instance.new("RemoteEvent")
duelUpdate.Name = "DuelUpdate"
duelUpdate.Parent = roulette

local duelOrigin = lobbyOrigin * CFrame.new(0, 0, 240)
local function buildDuelArena(name, origin)
	local arena = Instance.new("Model")
	arena.Name = name
	local function duelPart(name, size, x, y, z, color, material)
		staticPart(arena, name, size, origin * CFrame.new(x, y, z), color, material, true)
	end
	duelPart("Floor", Vector3.new(90, 2, 90), 0, -1, 0, navy, Enum.Material.DiamondPlate)
	for _, side in { -1, 1 } do
		duelPart("SideWall", Vector3.new(2, 36, 94), side * 46, 17, 0, steel, Enum.Material.Metal)
		duelPart("EndWall", Vector3.new(94, 36, 2), 0, 17, side * 46, steel, Enum.Material.Metal)
		for _, x in { -23, 23 } do
			duelPart("Cover", Vector3.new(9, 6, 4), x, 3, side * 16, steel, Enum.Material.Metal)
		end
		duelPart("CenterCover", Vector3.new(5, 5, 10), side * 12, 2.5, 0, steel, Enum.Material.Metal)
		staticPart(arena, "SpawnStripe", Vector3.new(14, 0.06, 2),
			origin * CFrame.new(0, 0.05, side * 34), side < 0 and teal or violet, Enum.Material.Neon, false)
	end
	duelPart("Ceiling", Vector3.new(94, 2, 94), 0, 35, 0, navy, Enum.Material.Metal)
	for _, z in { -24, 24 } do
		local fixture = staticPart(arena, "ArenaLight", Vector3.new(35, 0.3, 1),
			origin * CFrame.new(0, 33.8, z), Color3.fromRGB(181, 205, 245), Enum.Material.Neon, false)
		local light = Instance.new("SurfaceLight")
		light.Face = Enum.NormalId.Bottom
		light.Angle = 135
		light.Range = 58
		light.Brightness = 2
		light.Shadows = false
		light.Parent = fixture
	end
	arena.Parent = workspace
	return arena
end

buildDuelArena("DuelArena", duelOrigin)

local DUEL_WINS = 3
local COUNTDOWN = 3
local ROUND_LIMIT = 90
local RESULT_TIME = 7
local queue = {}
local activeDuel
local duels = {}
local botSlots = {}
local nextMatchId = 0
local BOT_DIFFICULTIES = {
	Easy = { minReaction = 0.8, maxReaction = 1.2, error = 8, pace = 12, strafe = false, cover = false, slide = false, reward = 2 },
	Normal = { minReaction = 0.4, maxReaction = 0.7, error = 5, pace = 14, strafe = true, cover = false, slide = false, reward = 4 },
	Hard = { minReaction = 0.2, maxReaction = 0.4, error = 3, pace = 16, strafe = true, cover = true, slide = true, reward = 6 },
	Expert = { minReaction = 0.12, maxReaction = 0.25, error = 1.7, pace = 16, strafe = true, cover = true, slide = true, reward = 8 },
}
local duelRandom = Random.new()
local pumpQueue

local function publishDuel(duel, player)
	local slot = duel.players[1] == player and 1 or 2
	local opponentSlot = 3 - slot
	local packet = {
		state = duel.state, opponent = duel.botName or duel.players[opponentSlot].DisplayName,
		difficulty = duel.difficulty, matchId = duel.id, roundId = duel.roundId,
		wins = duel.score[slot], losses = duel.score[opponentSlot],
		round = duel.round, deadline = duel.deadline, weapon = duel.weapon and duel.weapon.name,
		message = duel.message, reward = duel.rewards and duel.rewards[player],
		result = duel.state == "result" and (duel.winner == slot and "VICTORY"
			or duel.winner and "DEFEAT" or "MATCH CANCELLED") or nil,
	}
	duelUpdate:FireClient(player, packet)
end

local function broadcastDuel(duel, phase)
	for _, player in duel.players do
		local session = sessions[player]
		if player.Parent == Players and session and session.duel == duel then
			if phase then setPhase(player, session, phase) end
			publishDuel(duel, player)
		end
	end
end

local function roundRoot(duel, slot)
	local character = duel.characters[slot]
	local player = duel.players[slot]
	if character and (player and player.Character == character or not player and character.Parent == duel.arena) then
		return character:FindFirstChild("HumanoidRootPart"), character:FindFirstChildOfClass("Humanoid")
	end
	return nil, nil
end

local function lockRound(duel, locked)
	for slot = 1, 2 do
		local root = roundRoot(duel, slot)
		if root then
			root.Anchored = locked
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

local function clearDuelWeapon(duel, player, character)
	local record = duel.roundTools[player]
	if not record or (character and record.character ~= character) then return end
	duel.roundTools[player] = nil
	record.parentChanged:Disconnect()
	record.tool:Destroy()
end

local function clearRoundWeapons(duel)
	for _, player in duel.players do clearDuelWeapon(duel, player) end
end

local function trackDuelWeapon(duel, roundId, player, character, backpack, tool)
	local record = { tool = tool, character = character, roundId = roundId }
	duel.roundTools[player] = record
	record.parentChanged = tool:GetPropertyChangedSignal("Parent"):Connect(function()
		if duel.roundTools[player] ~= record then return end
		if duel.roundId ~= roundId or (tool.Parent ~= backpack and tool.Parent ~= character) then
			clearDuelWeapon(duel, player, character)
		end
	end)
end

local function leaveResult(duel, player)
	local session = sessions[player]
	if not session or session.duel ~= duel or duel.state ~= "result" then return end
	session.duel = nil
	session.playId += 1
	setPhase(player, session, "Returning")
	clearDuelWeapon(duel, player)
	local character = player.Character
	local healthScript = duel.healthScripts[player]
	if healthScript and healthScript.Parent == character then healthScript.Enabled = true end
	if not completeLobbyReturn(player, session) then
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health <= 0 then character:Destroy() end
		if not session.loading then task.defer(spawnPlayer, player, session) end
	end
	duelUpdate:FireClient(player, { state = "idle" })
end

local function releaseArena(duel)
	if duels[duel.id] ~= duel then return end
	for _, player in duel.players do
		if sessions[player] and sessions[player].duel == duel and player.Parent == Players then return end
	end
	clearRoundWeapons(duel)
	duels[duel.id] = nil
	if duel.arena then
		duel.arena:Destroy()
		botSlots[duel.arenaSlot] = nil
	elseif activeDuel == duel then
		activeDuel = nil
		task.defer(pumpQueue)
	end
end

local function removeBot(duel)
	local bot = duel.characters[2]
	if duel.difficulty and bot then
		duel.characters[2] = nil
		bot:Destroy()
	end
	duel.bot = nil
end

local function finishMatch(duel, winner, message, leavingPlayer)
	if duels[duel.id] ~= duel or duel.state == "result" then return end
	duel.state = "result"
	duel.winner = winner
	duel.message = message
	duel.deadline = workspace:GetServerTimeNow() + RESULT_TIME
	duel.rewards = {}
	clearRoundWeapons(duel)
	lockRound(duel, true)
	removeBot(duel)
	for slot, player in duel.players do
		if player ~= leavingPlayer and player.Parent == Players and sessions[player]
			and sessions[player].duel == duel then
			if duel.difficulty then
				duel.rewards[player] = winner == slot and creditBotWin(player, BOT_DIFFICULTIES[duel.difficulty].reward) or 0
			else
				duel.rewards[player] = winner and creditSkinCoins(player, winner == slot and 15 or 5) or 0
			end
		end
	end
	broadcastDuel(duel, "DuelResult")
	task.delay(RESULT_TIME, function()
		for _, player in duel.players do
			if player.Parent == Players then leaveResult(duel, player) end
		end
		releaseArena(duel)
	end)
end

local function roundHealth(duel, slot)
	local root, humanoid = roundRoot(duel, slot)
	if not root or not humanoid or humanoid.Health <= 0 then return 0 end
	return duelContains(duel, duel.characters[slot]) and humanoid.Health or 0
end

local function finishRound(duel, roundId, winner, message)
	if duels[duel.id] ~= duel or duel.roundId ~= roundId or duel.state ~= "playing" then return end
	duel.state = "intermission"
	clearRoundWeapons(duel)
	if winner then
		duel.score[winner] += 1
		if duel.score[winner] == DUEL_WINS then
			finishMatch(duel, winner, message)
			return
		end
		duel.round += 1
	end
	duel.message = message
	duel.deadline = workspace:GetServerTimeNow() + 2
	lockRound(duel, true)
	removeBot(duel)
	broadcastDuel(duel, "DuelIntermission")
end

local function buildDuelBot(duel, roundId, config)
	local settings = BOT_DIFFICULTIES[duel.difficulty]
	local description = Instance.new("HumanoidDescription")
	local trim = duel.difficulty == "Expert" and Color3.fromRGB(172, 95, 245) or Color3.fromRGB(52, 213, 193)
	description.HeadColor, description.TorsoColor = trim, Color3.fromRGB(37, 45, 59)
	description.LeftArmColor, description.RightArmColor = trim, trim
	description.LeftLegColor, description.RightLegColor = description.TorsoColor, description.TorsoColor
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	end)
	description:Destroy()
	if not ok then error(model) end
	if duels[duel.id] ~= duel or duel.roundId ~= roundId or duel.state ~= "preparing" or closing then
		model:Destroy()
		return
	end
	-- Parent before further setup so an incomplete rig is still cleaned up by the match.
	duel.characters[2] = model
	model.Name = duel.botName
	model:SetAttribute("ArsenalDuelBot", true)
	model:SetAttribute("Difficulty", duel.difficulty)
	model.Parent = duel.arena
	local root = assert(model:FindFirstChild("HumanoidRootPart"))
	local head = assert(model:FindFirstChild("Head"))
	local hand = assert(model:FindFirstChild("RightHand"))
	local humanoid = assert(model:FindFirstChildOfClass("Humanoid"))
	root.Anchored = true
	humanoid.MaxHealth, humanoid.Health = 100, 100
	humanoid.WalkSpeed = settings.pace
	humanoid.DisplayName = duel.botName .. " | " .. duel.difficulty
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Subject
	humanoid.NameDisplayDistance = 85
	humanoid.HealthDisplayDistance = 85
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.BreakJointsOnDeath = false
	placeCharacterAtSpawn(model, duel.origin * CFrame.new(0, 0, -34) * CFrame.Angles(0, math.pi, 0))

	local display = Instance.new("Model")
	display.Name = config.name
	local handle = WORLD_MODELS[config.name](display)
	display.Parent = model
	local grip = hand:FindFirstChild("RightGripAttachment")
	local gripFrame = grip and grip.CFrame or CFrame.identity
	handle.CFrame = hand.CFrame * gripFrame * config.grip:Inverse()
	local mount = Instance.new("Motor6D")
	mount.Name = "BotWeaponGrip"
	mount.Part0, mount.Part1 = hand, handle
	mount.C0, mount.C1 = gripFrame, config.grip
	mount.Parent = hand
	local muzzle
	if config.muzzle then
		muzzle = Instance.new("Attachment")
		muzzle.Position = config.muzzle
		muzzle.Parent = handle
	end
	local hitFlash = Instance.new("Highlight")
	hitFlash.FillColor = Color3.fromRGB(255, 97, 110)
	hitFlash.OutlineTransparency = 1
	hitFlash.DepthMode = Enum.HighlightDepthMode.Occluded
	hitFlash.Enabled = false
	hitFlash.Parent = model
	local previousHealth, hitVersion = 100, 0
	humanoid.HealthChanged:Connect(function(health)
		if health < previousHealth then
			hitVersion += 1
			local version = hitVersion
			hitFlash.Enabled = true
			task.delay(0.12, function()
				if hitFlash.Parent and version == hitVersion then hitFlash.Enabled = false end
			end)
		end
		previousHealth = health
	end)
	duel.bot = {
		model = model, root = root, head = head, humanoid = humanoid, muzzle = muzzle, mount = mount,
		config = config, settings = settings, rounds = config.magazine, nextShot = 0, gripFrame = gripFrame,
		nextMove = 0, nextPath = 0, nextCover = 0, nextSlide = 0, side = 1,
		hipHeight = humanoid.HipHeight, state = "Search", random = Random.new(),
		params = getShotParams(model), waypoints = {}, waypoint = 1,
	}
end

local function flat(vector)
	return Vector3.new(vector.X, 0, vector.Z)
end

local function botGoal(duel, position)
	local point = duel.origin:PointToObjectSpace(position)
	return duel.origin:PointToWorldSpace(Vector3.new(math.clamp(point.X, -39, 39), 3, math.clamp(point.Z, -39, 39)))
end

local function botNavigate(duel, roundId, bot, desired, now, navParams)
	local position = bot.root.Position
	local goal = botGoal(duel, desired)
	local progress = bot.lastProgress
	if not progress or flat(position - progress).Magnitude >= 2 then
		bot.lastProgress, bot.progressAt = position, now
	end
	local stuck = now - bot.progressAt > 0.9 and flat(goal - position).Magnitude > 3
	local travel = flat(goal - position)
	if travel.Magnitude <= 1 then
		bot.humanoid:MoveTo(position)
		return
	end
	local obstacle = workspace:Spherecast(position, 1.65, travel, navParams)
	if not obstacle and not stuck then
		bot.waypoints = {}
		bot.humanoid:MoveTo(goal)
		return
	end

	if stuck then bot.waypoints = {} end
	if not bot.pathPending and now >= bot.nextPath then
		bot.pathPending = true
		bot.nextPath = now + 0.85
		bot.progressAt = now
		task.spawn(function()
			local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = false })
			local ok = pcall(function() path:ComputeAsync(position, goal) end)
			local waypoints = ok and path.Status == Enum.PathStatus.Success and path:GetWaypoints() or {}
			path:Destroy()
			if duels[duel.id] == duel and duel.roundId == roundId and duel.bot == bot and duel.state == "playing" then
				bot.pathPending = false
				bot.waypoints, bot.waypoint = waypoints, 2
			end
		end)
	end

	local point = bot.waypoints[bot.waypoint]
	while point and flat(point.Position - position).Magnitude < 2.5 do
		bot.waypoint += 1
		point = bot.waypoints[bot.waypoint]
	end
	if point then
		bot.humanoid:MoveTo(point.Position)
	elseif not bot.pathPending then
		local side = Vector3.new(travel.Z, 0, -travel.X).Unit
		for _, sign in { bot.side, -bot.side } do
			local detour = botGoal(duel, position + side * sign * 8)
			local step = flat(detour - position)
			if step.Magnitude > 2 and not workspace:Spherecast(position, 1.65, step, navParams) then
				bot.humanoid:MoveTo(detour)
				return
			end
		end
	else
		bot.humanoid:MoveTo(position)
	end
end

local function botCoverPoint(duel, bot, threat, navParams)
	local best, bestCost
	for _, x in { -12, 0, 12 } do
		for _, z in { -12, 0, 12 } do
			if x ~= 0 or z ~= 0 then
				local candidate = botGoal(duel, bot.root.Position + Vector3.new(x, 0, z))
				local step = candidate - bot.root.Position
				local distance = step.Magnitude
				-- Ground routes and real cover are both required. The spherecast rejects placements inside solid cover.
				if distance >= 5 and (candidate - threat).Magnitude >= 9
					and not workspace:Spherecast(bot.root.Position, 1.65, step, navParams)
					and workspace:Raycast(candidate + Vector3.new(0, 1.6, 0), threat - candidate - Vector3.new(0, 1.6, 0), navParams) then
					local cost = distance - (candidate - threat).Magnitude * 0.18
					if not bestCost or cost < bestCost then best, bestCost = candidate, cost end
				end
			end
		end
	end
	return best
end

local function botFire(duel, bot, player, target, aim, now)
	local config, opponent = bot.config, player.Character
	if not canFight(player) or target.Health <= 0 or not duelContains(duel, opponent)
		or not duelContains(duel, bot.model) then return end
	if config.melee then
		local attack = KNIFE_ATTACKS.Slash
		local travel = aim - bot.head.Position
		if travel.Magnitude > attack.range then bot.strikeAt = nil; return end
		if bot.strikeAt and now >= bot.strikeAt then
			bot.strikeAt = nil
			local hit = raycastShot(bot.head.Position, travel, bot.params, true)
			if hit and getHumanoidFromHit(hit.Instance) == target then target:TakeDamage(attack.damage) end
		elseif not bot.strikeAt and now >= bot.nextShot then
			bot.nextShot = now + attack.interval
			bot.strikeAt = now + attack.impact
			bot.mount.C0 = bot.gripFrame * CFrame.Angles(math.rad(-65), 0, 0)
		end
		return
	end
	if now < bot.nextShot or bot.rounds <= 0 or bot.reloadAt then return end
	local aimDirection = aim - bot.head.Position
	if aimDirection.Magnitude < 0.1 then return end
	local gripPose = poseGrip(bot.mount, aimDirection.Unit)
	local origin = gripPose:PointToWorldSpace(bot.muzzle.Position)
	local direction = aim - origin
	if direction.Magnitude <= 0.1 or direction.Magnitude > config.range then return end
	local headToMuzzle = origin - bot.head.Position
	if headToMuzzle.Magnitude > 0.05 and workspace:Raycast(bot.head.Position, headToMuzzle, bot.params) then return end
	local sight = raycastShot(origin, direction, bot.params, true)
	if not sight or getHumanoidFromHit(sight.Instance) ~= target then return end

	bot.nextShot = now + config.interval
	bot.rounds -= 1
	local errorAngle = math.rad(bot.settings.error)
	local basis = CFrame.lookAt(origin, aim)
		* CFrame.Angles(bot.random:NextNumber(-errorAngle, errorAngle), bot.random:NextNumber(-errorAngle, errorAngle), 0)
	local damage = 0
	local endpoint
	for pellet = 1, config.pellets or 1 do
		local spread = config.spread or 0
		local cone = CFrame.Angles(bot.random:NextNumber(-spread, spread), bot.random:NextNumber(-spread, spread), 0)
		local ray = (basis * cone).LookVector * config.range
		local hit = raycastShot(origin, ray, bot.params, config.scoped == true)
		if pellet == 1 then endpoint = hit and hit.Position or origin + ray end
		if hit and getHumanoidFromHit(hit.Instance) == target then
			damage += weaponHitDamage(config, target, hit.Instance)
		end
	end
	createMuzzleFlash(origin, nil, config.flashColor or Color3.fromRGB(255, 180, 35))
	if endpoint then createTracer(origin, endpoint, config.tracerColor or Color3.fromRGB(255, 240, 120), 0.08) end
	if damage > 0 then target:TakeDamage(damage) end
end

local function tickDuelBot(duel, roundId)
	local bot = duel.bot
	local player = duel.players[1]
	local targetRoot, target = roundRoot(duel, 1)
	if not targetRoot or not target or not canFight(player) or bot.humanoid.Health <= 0 then return end
	local now = os.clock()
	if bot.reloadAt and now >= bot.reloadAt then
		bot.rounds = bot.config.magazine
		bot.reloadAt = nil
	elseif bot.rounds == 0 and not bot.reloadAt then
		bot.reloadAt = now + bot.config.reloadTime
	end

	local torso = target.Parent:FindFirstChild("UpperTorso") or targetRoot
	local delta = torso.Position - bot.head.Position
	local sight = raycastShot(bot.head.Position, delta, bot.params, true)
	local visible = sight ~= nil and getHumanoidFromHit(sight.Instance) == target
	if visible then
		bot.lastSeen = torso.Position
		if not bot.reactAt then
			bot.reactAt = now + bot.random:NextNumber(bot.settings.minReaction, bot.settings.maxReaction)
		end
		if now >= bot.reactAt then botFire(duel, bot, player, target, torso.Position, now) end
	else
		bot.reactAt, bot.strikeAt = nil, nil
	end
	if bot.config.melee and not bot.strikeAt then bot.mount.C0 = bot.gripFrame end

	if bot.slideEnds and now >= bot.slideEnds then
		bot.slideEnds = nil
		bot.humanoid.HipHeight = bot.hipHeight
		bot.humanoid.WalkSpeed = bot.settings.pace
	end
	if now < bot.nextMove or bot.slideEnds then return end
	bot.nextMove = now + 0.18
	local position = bot.root.Position
	local toward = flat((bot.lastSeen or position) - position)
	local distance = toward.Magnitude
	local direction = distance > 0.05 and toward.Unit or bot.root.CFrame.LookVector
	local side = Vector3.new(direction.Z, 0, -direction.X)
	if now >= (bot.nextStrafe or 0) then
		bot.side = -bot.side
		bot.nextStrafe = now + bot.random:NextNumber(1.0, 2.2)
	end
	bot.humanoid.AutoRotate = not visible
	if visible and distance > 0.05 then bot.root.CFrame = CFrame.lookAlong(position, direction) end

	local navParams = getShotParams(bot.model)
	navParams:AddToFilter(player.Character)
	if bot.settings.cover and not bot.config.melee and bot.lastSeen and now >= bot.nextCover
		and (bot.reloadAt or bot.humanoid.Health <= 35 or visible and distance < 30) then
		bot.coverGoal = botCoverPoint(duel, bot, bot.lastSeen, navParams)
		bot.coverUntil = now + 1.6
		bot.nextCover = now + (duel.difficulty == "Expert" and 3.5 or 5)
	end

	local goal
	if bot.coverGoal and now < bot.coverUntil then
		bot.state, goal = "TakeCover", bot.coverGoal
	elseif bot.coverGoal then
		bot.coverGoal = nil
		bot.state, goal = "Peek", position + side * bot.side * 8 + direction * 3
	elseif not bot.lastSeen then
		bot.state = "Search"
		local patrolSide = math.floor(now / 4) % 2 == 0 and -1 or 1
		goal = duel.origin:PointToWorldSpace(Vector3.new(patrolSide * 21, 3, 0))
	elseif bot.reloadAt then
		bot.state = visible and "Retreat" or "Reload"
		goal = visible and position - direction * 10 + side * bot.side * 5 or position
	elseif not visible or (bot.config.melee and distance > 3.5) or distance > math.min(29, bot.config.range * 0.65) then
		bot.state, goal = "Approach", bot.lastSeen
	elseif distance < 9 and not bot.config.melee and bot.settings.strafe then
		bot.state, goal = "Retreat", position - direction * 9 + side * bot.side * 5
	elseif bot.settings.strafe then
		bot.state, goal = "Strafe", position + side * bot.side * 9
	else
		bot.state, goal = "Aim", position
	end

	if bot.settings.slide and (bot.state == "TakeCover" or bot.state == "Retreat") and now >= bot.nextSlide
		and bot.humanoid.FloorMaterial ~= Enum.Material.Air then
		local step = flat(botGoal(duel, goal) - position)
		if step.Magnitude > 7 and not workspace:Spherecast(position, 1.7, step.Unit * 7, navParams) then
			bot.nextSlide, bot.slideEnds = now + 4, now + 0.32
			bot.humanoid.HipHeight = math.max(0.5, bot.hipHeight - 0.65)
			bot.humanoid.WalkSpeed = 21
			bot.humanoid:MoveTo(position + step.Unit * 7)
			bot.root.AssemblyLinearVelocity = step.Unit * 21
			return
		end
	end
	botNavigate(duel, roundId, bot, goal, now, navParams)
end

local function runDuel(duel)
	while duels[duel.id] == duel and duel.state ~= "result" and not closing do
		duel.state = "preparing"
		duel.deadline = nil
		duel.message = nil
		duel.characters = {}
		duel.roundId += 1
		local roundId = duel.roundId
		local config = WEAPONS[duelRandom:NextInteger(1, #WEAPONS)]
		duel.weapon = config
		broadcastDuel(duel, "DuelCountdown")
		local remaining = 2
		local failed = false
		if duel.difficulty then
			task.spawn(function()
				local ok, reason = pcall(buildDuelBot, duel, roundId, config)
				if not ok then
					failed = true
					warn("[ARSENAL RUSH] Bot setup failed", reason)
				end
				remaining -= 1
			end)
		end
		for slot, player in duel.players do
			local session = sessions[player]
			if not session or session.duel ~= duel or duel.state == "result" then return end
			session.playId += 1
			session.loading = true
			clearDuelWeapon(duel, player)
			clearCombatWeapons(player)
			nextShotAt[player], lastRequestAt[player], lastAimAt[player] = nil, nil, nil
			task.spawn(function()
				local ok, reason = pcall(function()
					player:LoadCharacterAsync()
					if sessions[player] ~= session or session.duel ~= duel or duel.roundId ~= roundId or duel.state ~= "preparing" then
						return
					end
					local character = assert(player.Character)
					local root = assert(character:FindFirstChild("HumanoidRootPart"))
					local humanoid = assert(character:FindFirstChildOfClass("Humanoid"))
					local backpack = assert(player:FindFirstChildOfClass("Backpack"))
					assert(humanoid.Health > 0)
					local healthScript = character:FindFirstChild("Health")
					duel.healthScripts[player] = nil
					if duel.difficulty and healthScript and healthScript:IsA("Script") and healthScript.Enabled then
						healthScript.Enabled = false
						duel.healthScripts[player] = healthScript
					end
					humanoid.Health = humanoid.MaxHealth
					root.Anchored = true
					local side = slot == 1 and 1 or -1
					placeCharacterAtSpawn(character, duel.origin * CFrame.new(0, 0, side * 34)
						* CFrame.Angles(0, side == 1 and 0 or math.pi, 0))
					duel.characters[slot] = character
					local tool = assert(giveWeapon(player, backpack, config))
					trackDuelWeapon(duel, roundId, player, character, backpack, tool)
					humanoid:EquipTool(tool)
				end)
				session.loading = false
				if sessions[player] == session and session.phase == "Returning"
					and not completeLobbyReturn(player, session) then
					task.defer(spawnPlayer, player, session)
				end
				if not ok then
					failed = true
					warn("[ARSENAL RUSH] Duel round setup failed", player.UserId, reason)
				end
				remaining -= 1
			end)
		end
		local setupTimeout = os.clock() + 20
		while remaining > 0 and not failed and duel.state == "preparing" and os.clock() < setupTimeout do
			task.wait(0.1)
		end
		if duel.state == "result" or closing then return end
		if failed or remaining ~= 0 then
			finishMatch(duel, nil, "Round setup failed.")
			return
		end
		duel.state = "countdown"
		duel.deadline = workspace:GetServerTimeNow() + COUNTDOWN
		broadcastDuel(duel, "DuelCountdown")
		task.wait(COUNTDOWN)
		if duel.state ~= "countdown" or closing then return end
		duel.state = "playing"
		duel.deadline = workspace:GetServerTimeNow() + ROUND_LIMIT
		lockRound(duel, false)
		if duel.bot and duel.bot.root:CanSetNetworkOwnership() then duel.bot.root:SetNetworkOwner(nil) end
		broadcastDuel(duel, "DuelPlaying")
		while duel.state == "playing" and not closing do
			local left, right = roundHealth(duel, 1), roundHealth(duel, 2)
			local timedOut = workspace:GetServerTimeNow() >= duel.deadline
			if duel.difficulty and right == 0 and duel.botDefeatedRoundId ~= roundId then
				finishMatch(duel, nil, "Bot unavailable. Match cancelled.")
				break
			end
			if left == 0 or right == 0 or timedOut then
				local winner = if left == right then nil elseif left > right then 1 else 2
				local message = if not winner then "DRAW  /  REPLAY" elseif timedOut then "TIME LIMIT" else "ROUND COMPLETE"
				finishRound(duel, roundId, winner, message)
				break
			end
			if duel.bot then tickDuelBot(duel, roundId) end
			task.wait(duel.bot and 0.05 or 0.1)
		end
		if duel.state == "intermission" then task.wait(2) end
	end
end

local function removeQueue(player)
	local index = table.find(queue, player)
	if index then table.remove(queue, index) end
end

local function queueEligible(player)
	local session = sessions[player]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return player.Parent == Players and session and not session.loading and not session.duel
		and humanoid and humanoid.Health > 0
end

local function startDuel(players, difficulty)
	nextMatchId += 1
	local duel = {
		id = nextMatchId, players = players, score = { 0, 0 }, round = 1, roundId = 0,
		state = "reserved", origin = duelOrigin, characters = {}, healthScripts = {}, roundTools = {}, difficulty = difficulty,
	}
	if difficulty then
		local slot = 1
		while botSlots[slot] do slot += 1 end
		duel.origin = duelOrigin * CFrame.new(220 + (slot - 1) * 130, 0, 0)
		local arena = buildDuelArena("BotDuel_" .. duel.id, duel.origin)
		duel.arena, duel.arenaSlot = arena, slot
		duel.botName = difficulty == "Expert" and "ARSENAL ELITE BOT" or "ARSENAL BOT"
		botSlots[slot] = true
	else
		activeDuel = duel
	end
	duels[duel.id] = duel
	for _, player in players do sessions[player].duel = duel end
	broadcastDuel(duel, "DuelCountdown")
	task.spawn(function()
		local ok, failure = pcall(runDuel, duel)
		if not ok then
			warn("[ARSENAL RUSH] Duel stopped", duel.id, failure)
			finishMatch(duel, nil, "Arena error. Match cancelled.")
		end
	end)
end

pumpQueue = function()
	if activeDuel or closing then return end
	for index = #queue, 1, -1 do
		local player = queue[index]
		local session = sessions[player]
		if not queueEligible(player) or session.phase ~= "Queueing" then
			table.remove(queue, index)
			if player.Parent == Players and session and session.phase == "Queueing" then
				setPhase(player, session, "Lobby")
				duelUpdate:FireClient(player, { state = "idle" })
			end
		end
	end
	if #queue < 2 then return end
	local first, second = table.remove(queue, 1), table.remove(queue, 1)
	startDuel({ first, second })
end

duelRemote.OnServerInvoke = function(player, action, difficulty)
	local session = sessions[player]
	if closing or not session or player.Parent ~= Players then return "unavailable" end
	if action == "cancel" and session.phase == "Queueing" then
		removeQueue(player)
		setPhase(player, session, "Lobby")
		return "idle"
	elseif action == "return" and session.phase == "DuelResult" then
		local duel = session.duel
		leaveResult(duel, player)
		releaseArena(duel)
		return "idle"
	elseif action == "forfeit_ai" and session.duel and session.duel.difficulty then
		local duel = session.duel
		if duel.state == "result" then return "unavailable" end
		finishMatch(duel, nil, "Practice ended.")
		leaveResult(duel, player)
		releaseArena(duel)
		return "idle"
	elseif action == "start_ai" and session.phase == "Lobby" and queueEligible(player) then
		if type(difficulty) ~= "string" or not BOT_DIFFICULTIES[difficulty] then return "unavailable" end
		local now = os.clock()
		if now < (session.nextBotAt or 0) then return "busy" end
		session.nextBotAt = now + 2
		startDuel({ player }, difficulty)
		return "accepted"
	elseif action == "find" and session.phase == "Lobby" and queueEligible(player) then
		setPhase(player, session, "Queueing")
		table.insert(queue, player)
		duelUpdate:FireClient(player, { state = "queue", busy = activeDuel ~= nil })
		pumpQueue()
		return "accepted"
	end
	return "unavailable"
end

duelPortal.Triggered:Connect(function(player)
	if sessions[player] and sessions[player].phase == "Lobby" then
		duelUpdate:FireClient(player, { state = "open" })
	end
end)

skinPrompt.Triggered:Connect(function(player)
	if sessions[player] and sessions[player].phase == "Lobby" and player:GetAttribute("SkinDataStatus") == "Ready" then
		duelUpdate:FireClient(player, { state = "openSkin" })
	end
end)

local function requestMatch(player, action)
	local session = sessions[player]
	if closing or not session or player.Parent ~= Players then return "unavailable" end
	local now = os.clock()
	if now < (session.nextTransitionAt or 0) then return "busy" end
	if action == "return" and session.phase == "Playing" then
		session.nextTransitionAt = now + 0.75
		sendToLobby(player, session)
		return "lobby"
	end
	if action ~= "play" or session.phase ~= "Lobby" then return "unavailable" end
	local destination = getCombatSpawnSurface()
	if typeof(destination) ~= "CFrame" then return "map_loading" end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local backpack = player:FindFirstChildOfClass("Backpack")
	if session.loading or player:GetAttribute("SkinDataStatus") == "Loading"
		or not character or not humanoid or humanoid.Health <= 0 or not backpack then
		return "character_loading"
	end
	session.nextTransitionAt = now + 0.75
	setPhase(player, session, "Entering")
	local ok, failure = pcall(function()
		resetRun(player, session)
		ownedWeapons[player].BasicPistol = true
		giveWeapon(player, backpack, WEAPONS[1])
		assert(backpack:FindFirstChild("BasicPistol"), "BasicPistol was not delivered")
		placeCharacterAtSpawn(character, destination)
	end)
	if not ok then
		warn("[ARSENAL RUSH] Entry failed", player.UserId, failure)
		sendToLobby(player, session)
		return "unavailable"
	end
	setPhase(player, session, "Playing")
	return "playing"
end

matchRemote.OnServerInvoke = requestMatch
playPortal.Triggered:Connect(function(player) requestMatch(player, "play") end)

local function positionLoadout(player, session, character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local backpack = player:FindFirstChildOfClass("Backpack")
	if sessions[player] ~= session or player.Character ~= character or not humanoid or humanoid.Health <= 0 then return end
	if session.phase == "Playing" then
		local destination = getCombatSpawnSurface()
		if backpack and typeof(destination) == "CFrame" then
			placeCharacterAtSpawn(character, destination)
			for _, config in WEAPONS do
				if ownedWeapons[player][config.name] then giveWeapon(player, backpack, config) end
			end
		else
			sendToLobby(player, session)
		end
	else
		clearCombatWeapons(player)
		if session.phase ~= "Returning" then placeCharacterAtSpawn(character, lobbySpawnSurface) end
	end
end

spawnPlayer = function(player, session)
	if closing or session.loading or sessions[player] ~= session or player.Parent ~= Players then return end
	session.loading = true
	local ok, failure = pcall(function()
		player:LoadCharacterAsync()
		if player.Character then positionLoadout(player, session, player.Character) end
	end)
	session.loading = false
	if sessions[player] == session and session.phase == "Returning" then
		ok = completeLobbyReturn(player, session)
		if not ok then failure = failure or "Lobby character not ready" end
	end
	if not ok and sessions[player] == session and not closing then
		warn("[ARSENAL RUSH] Character load failed", player.UserId, failure)
		task.delay(2, spawnPlayer, player, session)
	end
end

local function bindPlayer(player: Player)
	if sessions[player] then return end
	local session = { phase = "Lobby", playId = 0, loading = false }
	sessions[player] = session
	ownedWeapons[player] = {}
	setPhase(player, session, "Lobby")
	player:SetAttribute("SkinDataStatus", "Loading")
	player.RespawnLocation = lobbySpawn
	local stats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
	stats.Name = "leaderstats"
	stats.Parent = player
	local weaponCoins = Instance.new("IntValue")
	weaponCoins.Name = "WeaponCoins"
	weaponCoins.Parent = stats
	local balance = Instance.new("IntValue")
	balance.Name = "SkinCoins"
	balance.Parent = stats
	local profile = { balance = balance, dirty = 0, saved = 0 }
	profiles[player] = profile
	task.spawn(loadProfile, player, profile)

	task.spawn(function()
		local playerGui = player:WaitForChild("PlayerGui")
		if player.Parent ~= Players or playerGui:FindFirstChild("WeaponRouletteGui") then return end
		local ui = Instance.new("ScreenGui")
		ui.Name = "WeaponRouletteGui"
		ui.ResetOnSpawn = false
		ui.DisplayOrder = 10
		rouletteTemplate:Clone().Parent = ui
		ui.Parent = playerGui
	end)

	local function onCharacter(character)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if sessions[player] ~= session or player.Character ~= character or not humanoid then return end
		humanoid.Died:Once(function()
			if session.duel then
				clearDuelWeapon(session.duel, player, character)
				return
			end
			if session.phase == "Queueing" then
				removeQueue(player)
				setPhase(player, session, "Lobby")
				duelUpdate:FireClient(player, { state = "idle" })
			end
			local playId = session.playId
			task.delay(Players.RespawnTime, function()
				if player.Character == character and not session.duel and session.playId == playId then
					spawnPlayer(player, session)
				end
			end)
		end)
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
		positionLoadout(player, session, player.Character)
	else
		task.spawn(spawnPlayer, player, session)
	end
end

roulette.Parent = ReplicatedStorage
Players.PlayerAdded:Connect(bindPlayer)
for _, player in Players:GetPlayers() do bindPlayer(player) end

local function finalizeProfile(player, profile)
	if profile.finalizing then
		while not profile.finalized do task.wait(0.1) end
		return
	end
	profile.finalizing = true
	saveProfile(player, profile, true)
	profile.finalized = true
end

Players.PlayerRemoving:Connect(function(player)
	removeQueue(player)
	local duel = sessions[player] and sessions[player].duel
	if duel then clearDuelWeapon(duel, player) end
	if duel and duel.state ~= "result" then
		if duel.difficulty then
			duel.state = "result"
			removeBot(duel)
		else
			local winner = duel.players[1] == player and 2 or 1
			local opponent = duel.players[winner]
			finishMatch(duel, opponent.Parent == Players and winner or nil, "Opponent disconnected.", player)
		end
	end
	sessions[player] = nil
	if duel then releaseArena(duel) else task.defer(pumpQueue) end
	ownedWeapons[player] = nil
	pendingSpins[player] = nil
	lastCompletedSpin[player] = nil
	nextTestGrantAt[player] = nil
	nextShotAt[player] = nil
	lastRequestAt[player] = nil
	lastAimAt[player] = nil
	lastDebugAt[player] = nil
	local profile = profiles[player]
	if profile then finalizeProfile(player, profile) end
	profiles[player] = nil
	playerSkins[player] = nil
end)

task.spawn(function()
	while not closing do
		task.wait(60)
		if closing then break end
		for player, profile in profiles do
			if not profile.finalizing and profile.dirty ~= profile.saved then
				task.spawn(saveProfile, player, profile, false)
			end
		end
	end
end)

game:BindToClose(function()
	closing = true
	for _, duel in duels do
		if duel.arena then duel.arena:Destroy() end
	end
	local remaining = 0
	for player, profile in profiles do
		remaining += 1
		task.spawn(function()
			finalizeProfile(player, profile)
			remaining -= 1
		end)
	end
	while remaining > 0 do task.wait(0.1) end
end)
