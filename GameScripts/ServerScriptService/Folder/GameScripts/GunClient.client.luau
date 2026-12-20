-- GunClient.client.luau
-- Handles camera aim, ADS, first-person presentation, recoil, and HUD.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local tool = script.Parent
local playerGui = player:WaitForChild("PlayerGui")
local fireEvent = tool:WaitForChild("FireEvent")
local IS_MELEE = tool:GetAttribute("Melee") == true
local HAS_SCOPE = tool:GetAttribute("Scoped") == true
local reloadEvent = not IS_MELEE and tool:WaitForChild("ReloadEvent")
local aimEvent = not IS_MELEE and tool:WaitForChild("AimEvent")
local shotFeedback = tool:WaitForChild("ShotFeedback")
local roulette = ReplicatedStorage:WaitForChild("WeaponRoulette")
local WeaponSkins = require(roulette:WaitForChild("WeaponSkins"))

local MAGAZINE_CAPACITY = tool:GetAttribute("MagazineCapacity") or 0
local RELOAD_TIME = tool:GetAttribute("ReloadTime") or 0
local RELOADING_TEXT = "장전 중..."
local RELOAD_BUTTON_TEXT = "장전"
local LOW_AMMO_COLOR = Color3.fromRGB(255, 80, 80)
local WHITE = Color3.new(1, 1, 1)

local HIP_FOV = 70
local ADS_FOV = tool:GetAttribute("AdsFov") or 70
local AUTOMATIC = tool:GetAttribute("Automatic")
local FIRE_INTERVAL = tool:GetAttribute("FireInterval")
local SHOT_RECOIL = tool:GetAttribute("Recoil") or 0
local ADS_TRANSITION_TIME = 0.2
local MOUSE_SENSITIVITY_MULTIPLIER = 0.55
local AIM_RAY_LENGTH = tool:GetAttribute("AimRayLength") or 0
local GRIP_ALIGNMENT_DOT = math.cos(math.rad(55))
local FIRE_ALIGNMENT_DOT = math.cos(math.rad(12))
local TURN_SETTLE_TIME = 0.08
local QUEUED_SHOT_TIMEOUT = 0.6
local RENDER_STEP = "GunPresentation_" .. tool.Name

-- Viewmodel coordinates are camera-local, with the bore and sight line facing -Z.
local VIEWMODEL_POSES = {
	BasicPistol = {
		hip = CFrame.new(0.46, -0.30, -1.55),
		notch = Vector3.new(0, 0.20, 0.13),
		frontSightZ = -0.64,
		muzzle = Vector3.new(0, 0.045, -0.80),
	},
	BasicRifle = {
		hip = CFrame.new(0.47, -0.32, -1.85),
		notch = Vector3.new(0, 0.23, 0.13),
		frontSightZ = -1.19,
		muzzle = Vector3.new(0, 0.055, -1.62),
	},
	BasicSMG = {
		hip = CFrame.new(0.46, -0.29, -1.72),
		notch = Vector3.new(0, 0.22, 0.13),
		frontSightZ = -0.78,
		muzzle = Vector3.new(0, 0.055, -1.02),
	},
	BasicShotgun = {
		hip = CFrame.new(0.48, -0.31, -1.92),
		notch = Vector3.new(0, 0.22, 0.13),
		frontSightZ = -1.47,
		muzzle = Vector3.new(0, 0.06, -1.70),
	},
	BasicKnife = {
		hip = CFrame.new(0.70, -0.56, -1.87)
			* CFrame.Angles(math.rad(-69), 0, math.rad(-17)),
	},
	BasicSniper = {
		hip = CFrame.new(0.47, -0.34, -2.05),
		muzzle = Vector3.new(0, 0.07, -2.04),
	},
	MachinePistol = {
		hip = CFrame.new(0.46, -0.31, -1.56),
		notch = Vector3.new(0, 0.17, 0.19),
		frontSightZ = -0.58,
		worldScale = 0.55,
	},
	Revolver = {
		hip = CFrame.new(0.46, -0.31, -1.62),
		notch = Vector3.new(0, 0.25, 0.20),
		frontSightZ = -0.98,
		worldScale = 0.55,
	},
	LMG = {
		hip = CFrame.new(0.52, -0.36, -1.98),
		notch = Vector3.new(0, 0.24, 0.22),
		frontSightZ = -1.81,
		worldScale = 0.50,
	},
	PulseRifle = {
		hip = CFrame.new(0.48, -0.32, -1.88),
		notch = Vector3.new(0, 0.23, 0.20),
		frontSightZ = -1.48,
		worldScale = 0.52,
	},
}
local pose = VIEWMODEL_POSES[tool.Name]
local ADS_OFFSET = pose.notch and CFrame.new(Vector3.new(0, 0, -1.12) - pose.notch) or pose.hip
local FLASH_COLOR = tool:GetAttribute("FlashColor") or Color3.fromRGB(255, 180, 35)
local TRACER_COLOR = tool:GetAttribute("TracerColor") or Color3.fromRGB(255, 240, 120)

local function isCombatPhase(): boolean
	local phase = player:GetAttribute("MatchState")
	return phase == "Playing" or phase == "DuelPlaying"
end

local equipped = false
local combatConnections: { RBXScriptConnection } = {}
local connectCombatInput
local aiming = false
local aimAlpha = 0
local recoil = 0
local knifeMode: string? = nil
local knifeAim: Vector3? = nil
local knifeStartedAt = -math.huge
local nextKnifeAttackAt = 0
local reloadPose = 0
local nextReloadRequestAt = 0
local originalFov = HIP_FOV
local originalMouseSensitivity = 1
local viewmodel: Model? = nil
local viewmodelMuzzle: Attachment? = nil
local hiddenScopeParts: { [BasePart]: number } = {}
local hiddenKnifeLimbParts: { [BasePart]: number } = {}

local function setKnifeArmHidden(hidden: boolean)
	if not IS_MELEE then
		return
	end
	local character = player.Character
	if hidden and character then
		for _, name in { "RightHand", "RightLowerArm", "RightUpperArm", "Right Arm" } do
			local limb = character:FindFirstChild(name)
			if limb and limb:IsA("BasePart") then
				if hiddenKnifeLimbParts[limb] == nil then
					hiddenKnifeLimbParts[limb] = limb.LocalTransparencyModifier
					limb:SetAttribute("ArsenalHiddenBodyTransparency", limb.LocalTransparencyModifier)
				end
				limb.LocalTransparencyModifier = 1
			end
		end
	else
		for limb, oldTransparency in hiddenKnifeLimbParts do
			if limb.Parent then
				limb.LocalTransparencyModifier = oldTransparency
				limb:SetAttribute("ArsenalHiddenBodyTransparency", nil)
			end
			hiddenKnifeLimbParts[limb] = nil
		end
	end
end
local hud: ScreenGui? = nil
local activeHumanoid: Humanoid? = nil
local originalAutoRotate = true
local deathConnection: RBXScriptConnection? = nil
local queuedShotAt: number? = nil
local triggerHeld = false
local nextAutoShotAt = 0
local alignedAt: number? = nil
local lastAimSentAt = -math.huge
local lastDebugAt = -math.huge
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude
aimParams.IgnoreWater = true

local function makeScope(gui: ScreenGui)
	local scope = Instance.new("Frame")
	scope.Name = "Scope"
	scope.Size = UDim2.fromScale(1, 1)
	scope.BackgroundTransparency = 1
	scope.Visible = false
	scope.Parent = gui

	local function makeFrame(color: Color3): Frame
		local frame = Instance.new("Frame")
		frame.BorderSizePixel = 0
		frame.BackgroundColor3 = color
		frame.Parent = scope
		return frame
	end

	local dark = Color3.fromRGB(11, 14, 20)
	local rows = {}
	local rowCount = 36
	for index = 1, rowCount do
		rows[index] = { makeFrame(dark), makeFrame(dark) }
	end
	local horizontal = makeFrame(Color3.new(0, 0, 0))
	horizontal.AnchorPoint = Vector2.new(0.5, 0.5)
	horizontal.Position = UDim2.fromScale(0.5, 0.5)
	local vertical = makeFrame(Color3.new(0, 0, 0))
	vertical.AnchorPoint = horizontal.AnchorPoint
	vertical.Position = horizontal.Position
	local dot = makeFrame(Color3.fromRGB(255, 224, 139))
	dot.AnchorPoint = horizontal.AnchorPoint
	dot.Position = horizontal.Position
	dot.Size = UDim2.fromOffset(3, 3)

	local function layout()
		local size = scope.AbsoluteSize
		local radius = math.min(size.X, size.Y) * 0.43
		for index, sides in rows do
			local top = math.floor((index - 1) * size.Y / rowCount)
			local bottom = math.floor(index * size.Y / rowCount)
			local height = (top + bottom - size.Y) / 2
			local hole = math.sqrt(math.max(0, radius * radius - height * height))
			local width = math.ceil(size.X / 2 - hole)
			sides[1].Position = UDim2.fromOffset(0, top)
			sides[2].Position = UDim2.fromOffset(size.X - width, top)
			for _, side in sides do
				side.Size = UDim2.fromOffset(width, bottom - top)
			end
		end
		horizontal.Size = UDim2.fromOffset(radius * 1.85, 2)
		vertical.Size = UDim2.fromOffset(2, radius * 1.85)
	end
	scope:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()
end

local function makeHud(requestReload: () -> ())
	local newHud = Instance.new("ScreenGui")
	newHud.Name = "GunHUD"
	newHud.IgnoreGuiInset = true
	newHud.ResetOnSpawn = true
	newHud:SetAttribute("OriginalFov", originalFov)
	newHud:SetAttribute("OriginalMouseSensitivity", originalMouseSensitivity)
	newHud:SetAttribute("OriginalAutoRotate", originalAutoRotate)
	local source = Instance.new("ObjectValue")
	source.Name = "SourceTool"
	source.Value = tool
	source.Parent = newHud
	local body = Instance.new("ObjectValue")
	body.Name = "SourceHumanoid"
	body.Value = activeHumanoid
	body.Parent = newHud
	newHud.Parent = playerGui
	if HAS_SCOPE then
		makeScope(newHud)
	end

	local touchEnabled = UserInputService.TouchEnabled
	local mobileClearance = touchEnabled and 54 or 0
	local weaponName = Instance.new("TextLabel")
	weaponName.Name = "WeaponName"
	weaponName.AnchorPoint = Vector2.new(1, 1)
	weaponName.Position = UDim2.new(1, -18, 1, -98 - mobileClearance)
	weaponName.Size = UDim2.fromOffset(140, 24)
	weaponName.BackgroundTransparency = 1
	weaponName.Font = Enum.Font.GothamMedium
	weaponName.TextSize = 14
	weaponName.TextColor3 = Color3.new(1, 1, 1)
	weaponName.TextStrokeTransparency = 0.45
	weaponName.TextXAlignment = Enum.TextXAlignment.Right
	weaponName.Text = tool.Name
	weaponName.Parent = newHud

	if not IS_MELEE then
		local ammo = weaponName:Clone()
		ammo.Name = "Ammo"
		ammo.Position = UDim2.new(1, -18, 1, -68 - mobileClearance)
		ammo.Font = Enum.Font.GothamBold
		ammo.TextSize = 24
		ammo.Text = ""
		ammo.Parent = newHud

		local reloadStatus = weaponName:Clone()
		reloadStatus.Name = "ReloadStatus"
		reloadStatus.Position = UDim2.new(1, -18, 1, -42 - mobileClearance)
		reloadStatus.Font = Enum.Font.GothamBold
		reloadStatus.Text = RELOADING_TEXT
		reloadStatus.Visible = false
		reloadStatus.Parent = newHud

		local progress = Instance.new("Frame")
		progress.Name = "ReloadProgress"
		progress.AnchorPoint = Vector2.new(1, 1)
		progress.Position = UDim2.new(1, -18, 1, -36 - mobileClearance)
		progress.Size = UDim2.fromOffset(130, 4)
		progress.BackgroundColor3 = Color3.fromRGB(47, 53, 66)
		progress.BorderSizePixel = 0
		progress.Visible = false
		progress.Parent = newHud

		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Size = UDim2.fromScale(0, 1)
		fill.BackgroundColor3 = Color3.fromRGB(255, 216, 122)
		fill.BorderSizePixel = 0
		fill.Parent = progress

		if touchEnabled then
			local reloadButton = Instance.new("TextButton")
			reloadButton.Name = "ReloadButton"
			reloadButton.AnchorPoint = Vector2.new(1, 1)
			reloadButton.Position = UDim2.new(1, -24, 1, -147 - mobileClearance)
			reloadButton.Size = UDim2.fromOffset(78, 48)
			reloadButton.BackgroundColor3 = Color3.fromRGB(30, 38, 52)
			reloadButton.BorderSizePixel = 0
			reloadButton.Font = Enum.Font.GothamBold
			reloadButton.TextColor3 = WHITE
			reloadButton.TextSize = 16
			reloadButton.Text = RELOAD_BUTTON_TEXT
			reloadButton.Activated:Connect(requestReload)
			reloadButton.Parent = newHud
		end
	end

	local crosshair = Instance.new("Frame")
	crosshair.Name = "Crosshair"
	crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshair.Position = UDim2.fromScale(0.5, 0.5)
	crosshair.Size = UDim2.fromOffset(4, 4)
	crosshair.BackgroundColor3 = Color3.new(1, 1, 1)
	crosshair.BorderSizePixel = 0
	crosshair.Parent = newHud

	local hitmarker = Instance.new("TextLabel")
	hitmarker.Name = "Hitmarker"
	hitmarker.AnchorPoint = Vector2.new(0.5, 0.5)
	hitmarker.Position = UDim2.fromScale(0.5, 0.5)
	hitmarker.Size = UDim2.fromOffset(42, 42)
	hitmarker.BackgroundTransparency = 1
	hitmarker.Font = Enum.Font.GothamBold
	hitmarker.Text = "X"
	hitmarker.TextColor3 = Color3.new(1, 1, 1)
	hitmarker.TextScaled = true
	hitmarker.TextTransparency = 1
	hitmarker.Parent = newHud

	hud = newHud
	return newHud
end

local function showHitmarker()
	if not hud then
		return
	end
	local hitmarker = hud:FindFirstChild("Hitmarker")
	if not hitmarker or not hitmarker:IsA("TextLabel") then
		return
	end

	hitmarker.TextTransparency = 0
	TweenService:Create(hitmarker, TweenInfo.new(0.16), { TextTransparency = 1 }):Play()
end

local function setCrosshairVisible(visible: boolean)
	if not hud then
		return
	end
	local crosshair = hud:FindFirstChild("Crosshair")
	if crosshair and crosshair:IsA("Frame") then
		crosshair.Visible = visible
	end
end

local function isFirstPerson(camera: Camera): boolean
	return player.CameraMode == Enum.CameraMode.LockFirstPerson
		or (camera.CFrame.Position - camera.Focus.Position).Magnitude <= 1
end

local function getAimPosition(camera: Camera, firstPerson: boolean): Vector2
	return firstPerson and camera.ViewportSize / 2 or UserInputService:GetMouseLocation()
end

local function getAimRay(camera: Camera, position: Vector2): Ray
	-- Mouse location and viewport pixels both include the top bar.
	return camera:ViewportPointToRay(position.X, position.Y)
end

local function makeVisualPart(name: string, size: Vector3, frame: CFrame, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = frame
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	return part
end

local function buildPistolViewmodel(model: Model): BasePart
	local slideColor = Color3.fromRGB(65, 68, 75)
	local frameColor = Color3.fromRGB(38, 40, 45)
	local slide = makeVisualPart("Slide", Vector3.new(0.28, 0.18, 0.91),
		CFrame.new(0, 0.025, -0.265), slideColor, Enum.Material.Metal)
	slide.Parent = model

	local barrel = makeVisualPart("Barrel", Vector3.new(0.19, 0.12, 0.16),
		CFrame.new(0, 0.045, -0.72), frameColor, Enum.Material.Metal)
	barrel.Parent = model
	makeVisualPart("Frame", Vector3.new(0.25, 0.12, 0.77),
		CFrame.new(0, -0.12, -0.21), frameColor, Enum.Material.SmoothPlastic).Parent = model
	makeVisualPart("Grip", Vector3.new(0.24, 0.46, 0.23),
		CFrame.new(0, -0.30, 0.03) * CFrame.Angles(math.rad(-15), 0, 0),
		frameColor, Enum.Material.SmoothPlastic).Parent = model

	return barrel
end

local function buildRifleViewmodel(model: Model): BasePart
	local body = Color3.fromRGB(49, 52, 57)
	local dark = Color3.fromRGB(29, 31, 36)
	makeVisualPart("Receiver", Vector3.new(0.29, 0.24, 0.56),
		CFrame.new(0, 0.025, -0.11), body, Enum.Material.Metal).Parent = model
	makeVisualPart("Handguard", Vector3.new(0.25, 0.19, 0.80),
		CFrame.new(0, 0.045, -0.76), body, Enum.Material.Metal).Parent = model
	makeVisualPart("Stock", Vector3.new(0.20, 0.17, 0.33),
		CFrame.new(0, 0.015, 0.26), dark, Enum.Material.SmoothPlastic).Parent = model
	makeVisualPart("Grip", Vector3.new(0.17, 0.32, 0.17),
		CFrame.new(0, -0.24, 0.06) * CFrame.Angles(math.rad(-15), 0, 0),
		dark, Enum.Material.SmoothPlastic).Parent = model
	makeVisualPart("Magazine", Vector3.new(0.20, 0.35, 0.23),
		CFrame.new(0, -0.24, -0.26) * CFrame.Angles(math.rad(10), 0, 0),
		dark, Enum.Material.Metal).Parent = model
	local barrel = makeVisualPart("Barrel", Vector3.new(0.11, 0.11, 0.54),
		CFrame.new(0, 0.055, -1.35), dark, Enum.Material.Metal)
	barrel.Parent = model
	makeVisualPart("FrontSightBase", Vector3.new(0.12, 0.055, 0.08),
		CFrame.new(0, 0.12, pose.frontSightZ), dark, Enum.Material.Metal).Parent = model
	return barrel
end

local function buildSMGViewmodel(model: Model): BasePart
	local metal = Color3.fromRGB(55, 65, 70)
	local dark = Color3.fromRGB(29, 34, 38)
	makeVisualPart("Receiver", Vector3.new(0.27, 0.23, 0.81),
		CFrame.new(0, 0.025, -0.22), metal, Enum.Material.Metal).Parent = model
	makeVisualPart("Magazine", Vector3.new(0.17, 0.41, 0.20),
		CFrame.new(0, -0.25, -0.33) * CFrame.Angles(math.rad(13), 0, 0),
		dark, Enum.Material.Metal).Parent = model
	makeVisualPart("Grip", Vector3.new(0.17, 0.31, 0.20),
		CFrame.new(0, -0.21, 0.06), dark, Enum.Material.SmoothPlastic).Parent = model
	local barrel = makeVisualPart("Barrel", Vector3.new(0.12, 0.11, 0.43),
		CFrame.new(0, 0.055, -0.805), dark, Enum.Material.Metal)
	barrel.Parent = model
	makeVisualPart("FrontSightBase", Vector3.new(0.12, 0.035, 0.08),
		CFrame.new(0, 0.125, pose.frontSightZ), dark, Enum.Material.Metal).Parent = model
	return barrel
end

local function buildShotgunViewmodel(model: Model): BasePart
	local metal = Color3.fromRGB(53, 49, 44)
	local wood = Color3.fromRGB(119, 78, 53)
	makeVisualPart("Receiver", Vector3.new(0.29, 0.23, 0.65),
		CFrame.new(0, 0.025, -0.13), metal, Enum.Material.Metal).Parent = model
	makeVisualPart("Stock", Vector3.new(0.25, 0.23, 0.45),
		CFrame.new(0, -0.04, 0.36), wood, Enum.Material.Wood).Parent = model
	makeVisualPart("Foregrip", Vector3.new(0.25, 0.16, 0.54),
		CFrame.new(0, -0.045, -0.94), wood, Enum.Material.Wood).Parent = model
	local barrel = makeVisualPart("Barrel", Vector3.new(0.15, 0.13, 1.30),
		CFrame.new(0, 0.06, -1.05), metal, Enum.Material.Metal)
	barrel.Parent = model
	makeVisualPart("FrontSightBase", Vector3.new(0.12, 0.03, 0.08),
		CFrame.new(0, 0.13, pose.frontSightZ), metal, Enum.Material.Metal).Parent = model
	return barrel
end

local function buildKnifeViewmodel(model: Model): BasePart
	local dark = Color3.fromRGB(27, 29, 34)
	local steel = Color3.fromRGB(174, 182, 190)
	local handle = makeVisualPart("Handle", Vector3.new(0.16, 0.37, 0.16),
		CFrame.identity, dark, Enum.Material.SmoothPlastic)
	handle.Parent = model
	makeVisualPart("Guard", Vector3.new(0.29, 0.06, 0.14),
		CFrame.new(0, 0.20, 0), steel, Enum.Material.Metal).Parent = model
	makeVisualPart("Blade", Vector3.new(0.19, 0.59, 0.05),
		CFrame.new(0, 0.52, 0), steel, Enum.Material.Metal).Parent = model
	makeVisualPart("Tip", Vector3.new(0.135, 0.135, 0.05),
		CFrame.new(0, 0.80, 0) * CFrame.Angles(0, 0, math.rad(45)), steel, Enum.Material.Metal).Parent = model
	return handle
end

local function buildSniperViewmodel(model: Model): BasePart
	local body = Color3.fromRGB(46, 50, 55)
	local dark = Color3.fromRGB(24, 27, 31)
	makeVisualPart("Receiver", Vector3.new(0.30, 0.24, 0.91),
		CFrame.new(0, 0.025, -0.34), body, Enum.Material.Metal).Parent = model
	makeVisualPart("Stock", Vector3.new(0.24, 0.21, 0.48),
		CFrame.new(0, -0.02, 0.28), dark, Enum.Material.SmoothPlastic).Parent = model
	makeVisualPart("Grip", Vector3.new(0.2, 0.38, 0.22),
		CFrame.new(0, -0.26, -0.02) * CFrame.Angles(math.rad(-12), 0, 0), dark, Enum.Material.SmoothPlastic).Parent = model
	local scope = makeVisualPart("Optic", Vector3.new(0.63, 0.21, 0.21),
		CFrame.new(0, 0.25, -0.30) * CFrame.Angles(0, math.pi / 2, 0), dark, Enum.Material.Metal)
	scope.Shape = Enum.PartType.Cylinder
	scope.Parent = model
	makeVisualPart("OpticMount", Vector3.new(0.16, 0.07, 0.30),
		CFrame.new(0, 0.15, -0.30), body, Enum.Material.Metal).Parent = model
	local barrel = makeVisualPart("Barrel", Vector3.new(0.13, 0.13, 1.36),
		CFrame.new(0, 0.07, -1.36), dark, Enum.Material.Metal)
	barrel.Parent = model
	return barrel
end

local VIEWMODEL_BUILDERS = {
	BasicPistol = buildPistolViewmodel,
	BasicRifle = buildRifleViewmodel,
	BasicSMG = buildSMGViewmodel,
	BasicShotgun = buildShotgunViewmodel,
	BasicKnife = buildKnifeViewmodel,
	BasicSniper = buildSniperViewmodel,
}

-- Use the Tool geometry for both perspectives and apply the current skin after creation.
local function buildToolViewmodel(model: Model, scale: number): (BasePart, Vector3)
	local handle = tool:WaitForChild("Handle") :: BasePart
	local worldMuzzle = handle:WaitForChild("Muzzle") :: Attachment
	local visualHandle = nil
	for _, part in tool:GetChildren() do
		if part:IsA("Part") then
			local offset = handle.CFrame:ToObjectSpace(part.CFrame)
			local baseMaterial = part:GetAttribute("SkinBaseMaterial")
			local visual = makeVisualPart(part.Name, part.Size * scale,
				CFrame.new(offset.Position * scale) * offset.Rotation,
				part:GetAttribute("SkinBaseColor") or part.Color,
				if baseMaterial then Enum.Material[baseMaterial] else part.Material)
			visual.Shape = part.Shape
			visual.Parent = model
			if part == handle then
				visualHandle = visual
			end
		end
	end
	return assert(visualHandle), worldMuzzle.Position * scale
end

local function createViewmodel(): Model
	local model = Instance.new("Model")
	model.Name = tool.Name .. "Viewmodel"
	model:SetAttribute("ArsenalViewmodelOwner", player.UserId)
	model.WorldPivot = CFrame.identity
	local barrel, muzzlePosition
	if pose.worldScale then
		barrel, muzzlePosition = buildToolViewmodel(model, pose.worldScale)
	else
		barrel = VIEWMODEL_BUILDERS[tool.Name](model)
		muzzlePosition = pose.muzzle
	end
	if IS_MELEE then
		return model
	end
	local muzzle = Instance.new("Attachment")
	muzzle.Name = "VisualMuzzle"
	muzzle.Position = barrel.CFrame:PointToObjectSpace(muzzlePosition)
	muzzle.Parent = barrel
	viewmodelMuzzle = muzzle
	if HAS_SCOPE then
		return model
	end

	local sightColor = Color3.fromRGB(30, 32, 36)
	-- The notch is the gap between the two rear wings. The front post's top sits on its aim line.
	makeVisualPart("RearSightBase", Vector3.new(0.24, 0.04, 0.07),
		CFrame.new(0, pose.notch.Y - 0.065, pose.notch.Z), sightColor, Enum.Material.Metal).Parent = model
	for _, side in { -1, 1 } do
		makeVisualPart("RearSightWing", Vector3.new(0.06, 0.10, 0.07),
			CFrame.new(0.09 * side, pose.notch.Y - 0.01, pose.notch.Z), sightColor, Enum.Material.Metal).Parent = model
	end
	makeVisualPart("FrontSight", Vector3.new(0.055, 0.085, 0.05),
		CFrame.new(0, pose.notch.Y - 0.085 / 2, pose.frontSightZ),
		Color3.fromRGB(245, 208, 103), Enum.Material.Metal).Parent = model

	return model
end

local function setRealToolVisibility(visible: boolean)
	for _, object in tool:GetDescendants() do
		if object:IsA("BasePart") then
			object.LocalTransparencyModifier = visible and 0 or 1
		end
	end
end

local function restoreScopeBody()
	for part, original in hiddenScopeParts do
		if part.Parent then
			part.LocalTransparencyModifier = original
			part:SetAttribute("ArsenalHiddenBodyTransparency", nil)
		end
	end
	table.clear(hiddenScopeParts)
end

local function hideScopeBody(character: Model)
	for _, object in character:GetDescendants() do
		if object:IsA("BasePart") and not object:FindFirstAncestorOfClass("Tool") then
			if hiddenScopeParts[object] == nil then
				hiddenScopeParts[object] = object.LocalTransparencyModifier
				object:SetAttribute("ArsenalHiddenBodyTransparency", object.LocalTransparencyModifier)
			end
			object.LocalTransparencyModifier = 1
		end
	end
end

local function isRouletteBlockingInput(): boolean
	local rouletteGui = playerGui:FindFirstChild("WeaponRouletteGui")
	return rouletteGui ~= nil and rouletteGui:GetAttribute("InputBlocked") == true
end

local function isSliding(): boolean
	local character = player.Character
	return character ~= nil and character:GetAttribute("Sliding") == true
end

local KNIFE_POSES = {
	Slash = {
		ready = CFrame.new(1.10, 0.34, -2.02) * CFrame.Angles(math.rad(-62), 0, math.rad(-65)),
		hit = CFrame.new(-0.21, -0.26, -2.39) * CFrame.Angles(math.rad(-76), 0, math.rad(72)),
		follow = CFrame.new(-1.05, -0.72, -2.02) * CFrame.Angles(math.rad(-66), 0, math.rad(102)),
	},
	Stab = {
		ready = CFrame.new(0.43, -0.49, -1.53) * CFrame.Angles(math.rad(-79), 0, math.rad(-12)),
		hit = CFrame.new(0.045, -0.07, -2.81) * CFrame.Angles(math.rad(-95), 0, math.rad(3)),
	},
}

local function getKnifePose(elapsed: number): CFrame
	local mode = knifeMode
	if not mode then
		return pose.hip
	end
	local duration = tool:GetAttribute(mode .. "Duration")
	if elapsed >= duration then
		return pose.hip
	end
	local motion = KNIFE_POSES[mode]
	local windup = tool:GetAttribute(mode .. "Windup")
	local impact = tool:GetAttribute(mode .. "Impact")
	if elapsed < windup then
		local progress = TweenService:GetValue(elapsed / windup, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		return pose.hip:Lerp(motion.ready, progress)
	elseif elapsed < impact then
		local progress = (elapsed - windup) / (impact - windup)
		return motion.ready:Lerp(motion.hit, progress * progress)
	end

	local progress = (elapsed - impact) / (duration - impact)
	local from = motion.hit
	if motion.follow then
		local followFraction = 0.23
		if progress < followFraction then
			local follow = TweenService:GetValue(progress / followFraction, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			return from:Lerp(motion.follow, follow)
		end
		from = motion.follow
		progress = (progress - followFraction) / (1 - followFraction)
	end
	return from:Lerp(pose.hip, TweenService:GetValue(progress, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
end

local function startKnifeAttack(mode: string)
	local character = player.Character
	local rouletteGui = playerGui:FindFirstChild("WeaponRouletteGui")
	local root = activeHumanoid and activeHumanoid.RootPart
	local camera = workspace.CurrentCamera
	if not equipped or not root or not camera or not character or tool.Parent ~= character
		or isRouletteBlockingInput() or (rouletteGui and rouletteGui:GetAttribute("PointerOverLauncher") == true) then
		return
	end
	local now = os.clock()
	if now < nextKnifeAttackAt then
		return
	end

	local direction: Vector3? = nil
	if mode == "Stab" then
		local ray = getAimRay(camera, camera.ViewportSize / 2)
		local coins = workspace:FindFirstChild("Coins")
		aimParams.FilterDescendantsInstances = coins and { character, coins } or { character }
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 128, aimParams)
		local offset = (hit and hit.Position or ray.Origin + ray.Direction * 128) - root.Position
		direction = offset.Magnitude > 0.01 and offset.Unit or ray.Direction
	end
	nextKnifeAttackAt = now + tool:GetAttribute(mode .. "Interval")
	knifeStartedAt = now
	knifeMode = mode
	knifeAim = direction or camera.CFrame.LookVector
	fireEvent:FireServer(mode, direction)
end

local function updateAim(camera: Camera, screenPosition: Vector2, deltaTime: number, canFire: boolean, sliding: boolean)
	local character = player.Character
	local root = activeHumanoid and activeHumanoid.RootPart
	if not character or not root or tool.Parent ~= character or activeHumanoid.Health <= 0 then
		return
	end

	local ray = getAimRay(camera, screenPosition)
	local coins = workspace:FindFirstChild("Coins")
	aimParams.FilterDescendantsInstances = coins and { character, coins } or { character }
	local result = workspace:Raycast(ray.Origin, ray.Direction * AIM_RAY_LENGTH, aimParams)
	if HAS_SCOPE then
		for _ = 1, 24 do
			local accessory = result and result.Instance:FindFirstAncestorOfClass("Accessory")
			local model = accessory and accessory:FindFirstAncestorOfClass("Model")
			if not accessory or not model or not model:FindFirstChildOfClass("Humanoid") then
				break
			end
			aimParams:AddToFilter(accessory)
			result = workspace:Raycast(ray.Origin, ray.Direction * AIM_RAY_LENGTH, aimParams)
		end
	end
	local target = result and result.Position or (ray.Origin + ray.Direction * AIM_RAY_LENGTH)
	local offset = target - root.Position
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local now = os.clock()
	if flat.Magnitude > 0.01 then
		local rootFrame = root.CFrame
		local look = rootFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		if flatLook.Magnitude < 0.01 then
			alignedAt = nil
			return
		end
		local forward = flatLook.Unit
		local dot = forward:Dot(flat.Unit)
		if dot < FIRE_ALIGNMENT_DOT then
			alignedAt = nil
		end
		-- Apply only world-space yaw and keep the humanoid's current position.
		local angle = math.atan2(forward:Cross(flat.Unit).Y, dot)
		if not sliding and math.abs(angle) > 0.001 then
			local turn = CFrame.Angles(0, angle * (1 - math.exp(-20 * deltaTime)), 0)
			root.CFrame = turn * rootFrame.Rotation + rootFrame.Position
		end
		if dot >= FIRE_ALIGNMENT_DOT then
			alignedAt = alignedAt or now
		end
	else
		alignedAt = alignedAt or now
	end

	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	local grip = hand and hand:FindFirstChild("RightGrip")
	if grip and grip:IsA("JointInstance") and grip.Part0 == hand and grip.Part1 == tool:FindFirstChild("Handle") then
		local pivot = grip.Part0.CFrame * grip.C0
		local aimOffset = target - pivot.Position
		local flatAim = Vector3.new(aimOffset.X, 0, aimOffset.Z)
		if flatAim.Magnitude > 0.01 and root.CFrame.LookVector:Dot(flatAim.Unit) < GRIP_ALIGNMENT_DOT then
			aimOffset = offset
		end
		if aimOffset.Magnitude > 0.001 and (alignedAt or sliding) then
			local direction = aimOffset.Unit
			local up = math.abs(direction.Y) > 0.98 and Vector3.zAxis or Vector3.yAxis
			local rotation = CFrame.lookAlong(Vector3.zero, direction, up)
			if not sliding then
				grip.C1 = rotation:ToObjectSpace(pivot.Rotation) + grip.C1.Position
			end
			if now - lastAimSentAt >= 1 / 20 then
				lastAimSentAt = now
				aimEvent:FireServer(direction)
			end
		end
	end

	if not canFire then
		queuedShotAt = nil
		return
	end

	if queuedShotAt and now - queuedShotAt > QUEUED_SHOT_TIMEOUT then
		queuedShotAt = nil
		if tool:GetAttribute("DebugGun") then
			print("[GunClient] shot_expired_waiting_for_alignment")
		end
	end

	local wantsShot = AUTOMATIC and triggerHeld and now >= nextAutoShotAt
		or not AUTOMATIC and queuedShotAt ~= nil
	if wantsShot and alignedAt and now - alignedAt >= TURN_SETTLE_TIME then
		queuedShotAt = nil
		nextAutoShotAt = now + FIRE_INTERVAL
		if tool:GetAttribute("DebugGun") and now - lastDebugAt >= 0.33 then
			lastDebugAt = now
			print("[GunClient] request_sent", ray.Origin, ray.Direction)
		end
		fireEvent:FireServer(ray.Origin, ray.Direction.Unit)
	end
end

local function setAiming(value: boolean)
	if value and (not equipped or IS_MELEE or isSliding()) then
		return
	end
	aiming = value
	if value then
		pcall(function()
			UserInputService.MouseDeltaSensitivity = originalMouseSensitivity * MOUSE_SENSITIVITY_MULTIPLIER
		end)
	else
		pcall(function()
			UserInputService.MouseDeltaSensitivity = originalMouseSensitivity
		end)
	end
end

local function requestReload()
	if IS_MELEE or not equipped or isRouletteBlockingInput() or tool:GetAttribute("ReloadEndsAt") > 0
		or tool:GetAttribute("Rounds") >= MAGAZINE_CAPACITY then
		return
	end
	local now = os.clock()
	if now < nextReloadRequestAt then
		return
	end
	nextReloadRequestAt = now + 0.2
	queuedShotAt = nil
	setAiming(false)
	reloadEvent:FireServer()
end

local function updatePresentation(deltaTime: number)
	local blocked = isRouletteBlockingInput()
	local sliding = isSliding()
	local rounds = tool:GetAttribute("Rounds") or 0
	local reloadEndsAt = tool:GetAttribute("ReloadEndsAt") or 0
	local reloading = reloadEndsAt > 0
	local progress = reloading and math.clamp(1 - (reloadEndsAt - workspace:GetServerTimeNow()) / RELOAD_TIME, 0, 1) or 0
	if (reloading or sliding) and aiming then
		setAiming(false)
	end
	local targetReloadPose = reloading and 1 or 0
	reloadPose += (targetReloadPose - reloadPose) * math.min(1, deltaTime * 11)
	if blocked then
		triggerHeld = false
		queuedShotAt = nil
		alignedAt = nil
		aimAlpha = 0
		if aiming then
			setAiming(false)
		end
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end

	local step = deltaTime / ADS_TRANSITION_TIME
	aimAlpha = math.clamp(aimAlpha + (aiming and step or -step), 0, 1)
	local blend = aimAlpha * aimAlpha * (3 - 2 * aimAlpha)
	recoil = math.max(0, recoil - deltaTime * 10)
	camera.FieldOfView = originalFov + (ADS_FOV - originalFov) * blend

	local firstPerson = isFirstPerson(camera)
	local scoped = HAS_SCOPE and aiming and not reloading and not blocked
	if HAS_SCOPE then
		local character = player.Character
		if scoped and not firstPerson and character then
			hideScopeBody(character)
		elseif next(hiddenScopeParts) then
			restoreScopeBody()
		end
	end
	local screenPosition = getAimPosition(camera, firstPerson or scoped or IS_MELEE)
	if not blocked and not IS_MELEE then
		updateAim(camera, screenPosition, deltaTime, not reloading and rounds > 0, sliding)
	elseif knifeMode and knifeAim and not blocked
		and os.clock() - knifeStartedAt < tool:GetAttribute(knifeMode .. "Impact") then
		local root = activeHumanoid and activeHumanoid.RootPart
		local flat = Vector3.new(knifeAim.X, 0, knifeAim.Z)
		if root and not sliding and flat.Magnitude > 0.01 then
			local frame = root.CFrame
			local forward = frame.LookVector
			local yaw = math.atan2(forward:Cross(flat.Unit).Y, forward:Dot(flat.Unit))
			local turn = CFrame.Angles(0, yaw * (1 - math.exp(-20 * deltaTime)), 0)
			root.CFrame = turn * frame.Rotation + frame.Position
		end
	end
	if hud then
		hud.Enabled = not blocked
		if HAS_SCOPE then
			hud.Scope.Visible = scoped
		end
		if not IS_MELEE then
			hud.Ammo.Text = ("%d / %d"):format(rounds, MAGAZINE_CAPACITY)
			hud.Ammo.TextColor3 = rounds <= 5 and LOW_AMMO_COLOR or WHITE
			hud.ReloadStatus.Visible = reloading
			hud.ReloadProgress.Visible = reloading
			hud.ReloadProgress.Fill.Size = UDim2.fromScale(progress, 1)
			local reloadButton = hud:FindFirstChild("ReloadButton")
			if reloadButton then
				reloadButton.Interactable = not reloading and rounds < MAGAZINE_CAPACITY
				reloadButton.TextTransparency = reloadButton.Interactable and 0 or 0.4
			end
		end
		local position = UDim2.fromOffset(screenPosition.X, screenPosition.Y)
		hud.Crosshair.Position = position
		hud.Hitmarker.Position = position
	end

	local model = viewmodel
	if model then
		if scoped then
			setRealToolVisibility(false)
			model.Parent = nil
		elseif firstPerson then
			setKnifeArmHidden(true)
			-- Keep recoil on the sight axis as the gun reaches ADS.
			local offset = pose.hip:Lerp(ADS_OFFSET, blend)
			local recoilOffset = CFrame.new(0, 0, recoil * 0.025)
				* CFrame.Angles(math.rad(recoil * (1 - blend)), 0, 0)
			local reloadOffset = CFrame.new(0, -0.44 * reloadPose, -0.08 * reloadPose)
				* CFrame.Angles(math.rad((-18 + math.sin(progress * math.pi * 2) * 2) * reloadPose), 0, 0)
			local visualOffset = reloadOffset * recoilOffset
			if IS_MELEE then
				offset = getKnifePose(os.clock() - knifeStartedAt)
				visualOffset = CFrame.identity
			end
			model:PivotTo(camera.CFrame * offset * visualOffset)
			setRealToolVisibility(false)
			model.Parent = workspace
		else
			setKnifeArmHidden(false)
			model.Parent = nil
			setRealToolVisibility(true)
		end
	end

	setCrosshairVisible(not blocked and not reloading and not scoped and firstPerson and aimAlpha < 0.98)
end

local function resetEquipment()
	if not equipped then
		return
	end
	equipped = false
	for _, connection in combatConnections do connection:Disconnect() end
	table.clear(combatConnections)
	triggerHeld = false
	queuedShotAt = nil
	alignedAt = nil
	aimAlpha = 0
	reloadPose = 0
	knifeMode = nil
	knifeAim = nil
	recoil = 0
	RunService:UnbindFromRenderStep(RENDER_STEP)
	setKnifeArmHidden(false)
	restoreScopeBody()
	setAiming(false)
	if activeHumanoid then
		activeHumanoid.AutoRotate = originalAutoRotate
		activeHumanoid = nil
	end
	if deathConnection then
		deathConnection:Disconnect()
		deathConnection = nil
	end
	if viewmodel then
		viewmodel:Destroy()
		viewmodel = nil
		viewmodelMuzzle = nil
	end
	setRealToolVisibility(true)
	if hud then
		local oldHud = hud
		hud = nil
		oldHud.Parent = nil
		-- The next Tool may be calling this cleanup through a BindableFunction under the HUD.
		task.defer(function()
			oldHud:Destroy()
		end)
	end
	local camera = workspace.CurrentCamera
	if camera then
		camera.FieldOfView = originalFov
	end
end

local function refreshViewmodelSkin()
	if viewmodel then
		WeaponSkins.apply(viewmodel, tool:GetAttribute("SkinId") or "Default")
	end
end

tool:GetAttributeChangedSignal("SkinId"):Connect(refreshViewmodelSkin)

local function tryEquip()
	if equipped or not isCombatPhase() then return end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or tool.Parent ~= character then return end
	if pose.worldScale then
		local handle = tool:FindFirstChild("Handle")
		if not handle or not handle:FindFirstChild("Muzzle") then return end
	end

	local previousHud = playerGui:FindFirstChild("GunHUD")
	if previousHud then
		local source = previousHud:FindFirstChild("SourceTool")
		local release = previousHud:FindFirstChild("Release")
		if source and source.Value and source.Value.Parent == character and release and release:IsA("BindableFunction") then
			release:Invoke()
		else
			local oldModel = previousHud:FindFirstChild("LocalViewmodel")
			if oldModel and oldModel.Value then oldModel.Value:Destroy() end
			previousHud:Destroy()
		end
	end
	if equipped or not isCombatPhase() or tool.Parent ~= character or humanoid.Health <= 0 then return end

	equipped = true
	activeHumanoid = humanoid
	originalAutoRotate = humanoid.AutoRotate
	if not IS_MELEE then humanoid.AutoRotate = false end
	deathConnection = humanoid.Died:Connect(resetEquipment)
	local camera = workspace.CurrentCamera
	if camera then originalFov = camera.FieldOfView end
	originalMouseSensitivity = UserInputService.MouseDeltaSensitivity

	local newHud = makeHud(requestReload)
	local releasePresentation = Instance.new("BindableFunction")
	releasePresentation.Name = "Release"
	releasePresentation.OnInvoke = resetEquipment
	releasePresentation.Parent = newHud
	viewmodel = createViewmodel()
	local modelReference = Instance.new("ObjectValue")
	modelReference.Name = "LocalViewmodel"
	modelReference.Value = viewmodel
	modelReference.Parent = newHud
	refreshViewmodelSkin()
	connectCombatInput()
	RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 1, function(deltaTime)
		if not isCombatPhase() or tool.Parent ~= player.Character or humanoid.Health <= 0 then
			resetEquipment()
			return
		end
		updatePresentation(deltaTime)
	end)
end

connectCombatInput = function()
	local function listen(signal, callback)
		table.insert(combatConnections, signal:Connect(callback))
	end
	listen(tool.Activated, function()
		local rouletteGui = playerGui:FindFirstChild("WeaponRouletteGui")
		if not equipped or isRouletteBlockingInput()
			or (rouletteGui and rouletteGui:GetAttribute("PointerOverLauncher") == true) then
			return
		end
		if IS_MELEE then
			startKnifeAttack("Slash")
			return
		end
		if tool:GetAttribute("ReloadEndsAt") > 0 then
			return
		end
		if tool:GetAttribute("Rounds") <= 0 then
			requestReload()
			return
		end
		if AUTOMATIC then
			triggerHeld = true
		else
			queuedShotAt = os.clock()
		end
	end)

	listen(tool.Deactivated, function()
		triggerHeld = false
	end)

	listen(UserInputService.WindowFocusReleased, function()
		triggerHeld = false
		queuedShotAt = nil
		if equipped then
			setAiming(false)
		end
	end)

	listen(UserInputService.InputBegan, function(input, processed)
		if input.KeyCode == Enum.KeyCode.R and not processed then
			requestReload()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 and equipped and not isRouletteBlockingInput() then
			if IS_MELEE then
				startKnifeAttack("Stab")
			elseif tool:GetAttribute("ReloadEndsAt") == 0 then
				setAiming(true)
			end
		end
	end)

	listen(UserInputService.InputEnded, function(input)
		if not equipped then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			setAiming(false)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			triggerHeld = false
		end
	end)

	listen(workspace.ChildAdded, function(effect)
		if not equipped or not effect:IsA("BasePart") or effect:GetAttribute("GunEffectOwner") ~= player.UserId then
			return
		end
		local camera = workspace.CurrentCamera
		if camera and isFirstPerson(camera) and not (HAS_SCOPE and aiming) then
			effect.LocalTransparencyModifier = 1
			local light = effect:FindFirstChildOfClass("PointLight")
			if light then
				light.Enabled = false
			end
		end
	end)

	listen(shotFeedback.OnClientEvent, function(didDamage: boolean, impactPositions: { Vector3 })
		if not equipped then
			return
		end
		recoil = SHOT_RECOIL
		if didDamage then
			showHitmarker()
		end
		local camera = workspace.CurrentCamera
		local muzzle = viewmodelMuzzle
		if not camera or not muzzle or not viewmodel or viewmodel.Parent ~= workspace or not isFirstPerson(camera) then
			return
		end

		local origin = muzzle.WorldPosition
		local flash = makeVisualPart("ViewmodelMuzzleFlash", Vector3.one * 0.13,
			CFrame.new(origin), FLASH_COLOR, Enum.Material.Neon)
		flash.Shape = Enum.PartType.Ball
		flash.Parent = viewmodel
		Debris:AddItem(flash, 0.045)

		-- A point-blank impact can be closer than the cosmetic muzzle.
		for _, hitPosition in impactPositions do
			local travel = hitPosition - origin
			if travel:Dot(camera.CFrame.LookVector) > 0.02 then
				local tracer = makeVisualPart("ViewmodelTracer", Vector3.new(0.023, 0.023, travel.Magnitude),
					CFrame.lookAlong(origin + travel / 2, travel), TRACER_COLOR, Enum.Material.Neon)
				tracer.Parent = workspace
				Debris:AddItem(tracer, 0.06)
			end
		end
	end)
end

local phaseChanged = player:GetAttributeChangedSignal("MatchState"):Connect(function()
	if isCombatPhase() then tryEquip() else resetEquipment() end
end)
tool.Equipped:Connect(tryEquip)
tool.Unequipped:Connect(resetEquipment)
tool:GetPropertyChangedSignal("Parent"):Connect(function()
	if tool.Parent ~= player.Character then resetEquipment() else tryEquip() end
end)
tool.Destroying:Connect(function()
	phaseChanged:Disconnect()
	resetEquipment()
end)
tryEquip()
