-- TrainingDummies.server.luau
-- Creates and audits three visible R15 training targets.

local Players = game:GetService("Players")
local CoinService = require(script.Parent:WaitForChild("CoinService"))

local DUMMY_COUNT = 3
local DUMMY_HEALTH = 100
local RESPAWN_DELAY = 5
local DUMMY_FOLDER_NAME = "TrainingDummies"

local R15_BODY_PARTS = {
	"Head",
	"UpperTorso",
	"LowerTorso",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}

local arena = workspace:WaitForChild("ArenaMap")
local floor = arena:FindFirstChild("ArenaFloor") or arena:FindFirstChild("Floor")
if not arena:IsA("Model") or not floor or not floor:IsA("BasePart") then
	warn("[TrainingDummies] Combat arena floor is unavailable.")
	return
end
if arena:FindFirstChild(DUMMY_FOLDER_NAME) then
	return
end

local oldFolder = workspace:FindFirstChild(DUMMY_FOLDER_NAME)
if oldFolder and oldFolder:IsA("Folder") then
	oldFolder:Destroy()
end

local dummyFolder = Instance.new("Folder")
dummyFolder.Name = DUMMY_FOLDER_NAME
dummyFolder.Parent = arena

local function arenaIsReady(): boolean
	return arena.Parent == workspace and floor.Parent == arena and dummyFolder.Parent == arena
end

local function applyDummyColors(description: HumanoidDescription)
	-- Keep the valid R15 body asset IDs, but make the target easy to see.
	local ok, errorMessage = pcall(function()
		description.HeadColor = BrickColor.new("Bright yellow")
		description.TorsoColor = BrickColor.new("Bright blue")
		description.LeftArmColor = BrickColor.new("Bright blue")
		description.RightArmColor = BrickColor.new("Bright blue")
		description.LeftLegColor = BrickColor.new("Dark green")
		description.RightLegColor = BrickColor.new("Dark green")
	end)
	if not ok then
		warn("[TrainingDummies] Could not apply diagnostic body colors: " .. tostring(errorMessage))
	end
end

local function getDummyDescription(): HumanoidDescription
	local player = Players:GetPlayers()[1]
	if not player then
		player = Players.PlayerAdded:Wait()
	end

	local character = player.Character or player.CharacterAdded:Wait()
	local playerHumanoid = character:FindFirstChildOfClass("Humanoid")
	if playerHumanoid then
		local ok, description = pcall(function()
			return playerHumanoid:GetAppliedDescription()
		end)
		if ok and description then
			applyDummyColors(description)
			print("[TrainingDummies] Using the player's applied HumanoidDescription for R15 body assets.")
			return description
		end
	end

	local ok, description = pcall(function()
		return Players:GetHumanoidDescriptionFromUserIdAsync(1)
	end)
	if ok and description then
		applyDummyColors(description)
		print("[TrainingDummies] Using Roblox user 1 HumanoidDescription as fallback.")
		return description
	end

	warn("[TrainingDummies] Could not load an avatar description; using an empty description. R15 body assets may be unavailable.")
	local emptyDescription = Instance.new("HumanoidDescription")
	applyDummyColors(emptyDescription)
	return emptyDescription
end

local practiceOffsets = { -8, 0, 8 }

local function getPracticeCFrame(index: number): CFrame
	local surface = floor.CFrame * CFrame.new(0, floor.Size.Y / 2, 0)
	local location = surface:PointToWorldSpace(Vector3.new(practiceOffsets[index], 0, -18))
	return CFrame.lookAt(location, surface.Position)
end

local function alignFeetToGround(model: Model, groundY: number): boolean
	local left = model:FindFirstChild("LeftFoot")
	local right = model:FindFirstChild("RightFoot")
	if not left or not left:IsA("BasePart") or not right or not right:IsA("BasePart") then
		return false
	end
	local function footBottom(foot: BasePart): number
		local frame, size = foot.CFrame, foot.Size
		local halfHeight = (math.abs(frame.RightVector.Y) * size.X
			+ math.abs(frame.UpVector.Y) * size.Y + math.abs(frame.LookVector.Y) * size.Z) / 2
		return frame.Position.Y - halfHeight
	end
	local lowestPoint = math.min(footBottom(left), footBottom(right))
	model:PivotTo(model:GetPivot() + Vector3.new(0, groundY - lowestPoint + 0.02, 0))
	return true
end

local function auditAndPrepareModel(model: Model, index: number, humanoid: Humanoid, root: BasePart)
	local partCount = 0
	local motorCount = 0
	local missingParts = {}

	for _, object in model:GetDescendants() do
		if object:IsA("BasePart") then
			partCount += 1
			if object.Transparency > 0 or object.LocalTransparencyModifier > 0 then
				warn(("[TrainingDummies][%d] Transparency before fix: %s T=%.2f LTM=%.2f"):format(
					index,
					object:GetFullName(),
					object.Transparency,
					object.LocalTransparencyModifier
				))
			end
			object.Transparency = if object == root then 1 else 0
			object.LocalTransparencyModifier = 0
			object.CanQuery = true
			object.CanCollide = false
		elseif object:IsA("Motor6D") then
			motorCount += 1
		end
	end

	for _, partName in R15_BODY_PARTS do
		local part = model:FindFirstChild(partName, true)
		if not part or not part:IsA("BasePart") then
			table.insert(missingParts, partName)
			warn(("[TrainingDummies][%d] MISSING R15 body part: %s"):format(index, partName))
		else
			if partName == "Head" then
				part.Color = Color3.fromRGB(255, 221, 80)
			elseif string.find(partName, "Torso") or string.find(partName, "Arm") or string.find(partName, "Hand") then
				part.Color = Color3.fromRGB(60, 145, 255)
			else
				part.Color = Color3.fromRGB(70, 190, 90)
			end
			if part.Size.Magnitude < 0.1 then
				warn(("[TrainingDummies][%d] Suspicious zero-size body part: %s Size=%s"):format(index, partName, tostring(part.Size)))
			end
			print(("[TrainingDummies][%d] %s present Pos=%s T=%.2f LTM=%.2f"):format(
				index,
				partName,
				tostring(part.Position),
				part.Transparency,
				part.LocalTransparencyModifier
			))
		end
	end

	print(("[TrainingDummies][%d] parts=%d bodyParts=%d motors=%d rig=%s root=%s"):format(
		index,
		partCount,
		#R15_BODY_PARTS - #missingParts,
		motorCount,
		tostring(humanoid.RigType),
		tostring(root.Position)
	))

	if #missingParts > 0 then
		warn(("[TrainingDummies][%d] R15 validation failed; missing: %s"):format(index, table.concat(missingParts, ", ")))
	end
	if motorCount < 15 then
		warn(("[TrainingDummies][%d] Expected at least 15 Motor6D joints, found %d."):format(index, motorCount))
	end
	if partCount < 16 then
		warn(("[TrainingDummies][%d] Expected body parts plus HumanoidRootPart, found only %d BaseParts."):format(index, partCount))
	end

	-- Keep the complete Motor6D rig intact. Anchoring only the root keeps the model still.
	root.Anchored = true
	root.CanCollide = false
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.AutoRotate = false
	humanoid.BreakJointsOnDeath = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
end

local function addHealthDisplay(head: BasePart, humanoid: Humanoid)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "DummyHealthDisplay"
	billboard.Adornee = head
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 80
	billboard.Size = UDim2.fromOffset(180, 55)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, head.Size.Y / 2 + 0.9, 0)
	billboard.Parent = head

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "NameLabel"
	nameLabel.BackgroundTransparency = 1
	nameLabel.Size = UDim2.new(1, 0, 0, 25)
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.Text = utf8.char(0xC5F0, 0xC2B5, 0xC6A9, 0xB354, 0xBBF8)
	nameLabel.TextColor3 = Color3.new(1, 1, 1)
	nameLabel.TextScaled = true
	nameLabel.TextStrokeTransparency = 0.25
	nameLabel.Parent = billboard

	local barBackground = Instance.new("Frame")
	barBackground.Name = "HealthBarBackground"
	barBackground.Position = UDim2.fromOffset(10, 30)
	barBackground.Size = UDim2.new(1, -20, 0, 16)
	barBackground.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
	barBackground.BorderSizePixel = 0
	barBackground.Parent = billboard

	local barFill = Instance.new("Frame")
	barFill.Name = "HealthBarFill"
	barFill.Size = UDim2.fromScale(1, 1)
	barFill.BackgroundColor3 = Color3.fromRGB(60, 220, 75)
	barFill.BorderSizePixel = 0
	barFill.Parent = barBackground

	local function updateHealthBar(health: number)
		local ratio = math.clamp(health / DUMMY_HEALTH, 0, 1)
		barFill.Size = UDim2.fromScale(ratio, 1)
		if ratio <= 0.3 then
			barFill.BackgroundColor3 = Color3.fromRGB(220, 60, 60)
		elseif ratio <= 0.6 then
			barFill.BackgroundColor3 = Color3.fromRGB(240, 190, 45)
		else
			barFill.BackgroundColor3 = Color3.fromRGB(60, 220, 75)
		end
	end

	humanoid.HealthChanged:Connect(updateHealthBar)
	updateHealthBar(humanoid.Health)
end

local function createDummy(index: number, description: HumanoidDescription): boolean
	local name = "TrainingDummy" .. index
	if not arenaIsReady() or dummyFolder:FindFirstChild(name) then
		return false
	end
	local ok, result = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	end)

	if not ok then
		warn(("[TrainingDummies][%d] CreateHumanoidModelFromDescriptionAsync failed: %s"):format(index, tostring(result)))
		return false
	end
	if not result or not result:IsA("Model") then
		warn(("[TrainingDummies][%d] API returned an invalid model: %s"):format(index, tostring(result)))
		return false
	end

	local model = result
	if not arenaIsReady() or dummyFolder:FindFirstChild(name) then
		model:Destroy()
		return false
	end
	model.Name = name
	model:SetAttribute("IsTrainingDummy", true)
	model:SetAttribute("DummyIndex", index)

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	local head = model:FindFirstChild("Head")
	if not humanoid or not root or not root:IsA("BasePart") or not head or not head:IsA("BasePart") then
		warn(("[TrainingDummies][%d] Model is missing Humanoid, HumanoidRootPart, or Head."):format(index))
		model:Destroy()
		return false
	end

	local spawnFrame = getPracticeCFrame(index)
	model:PivotTo(spawnFrame)
	if not alignFeetToGround(model, spawnFrame.Position.Y) then
		warn(("[TrainingDummies][%d] Model is missing R15 feet."):format(index))
		model:Destroy()
		return false
	end

	humanoid.MaxHealth = DUMMY_HEALTH
	humanoid.Health = DUMMY_HEALTH
	auditAndPrepareModel(model, index, humanoid, root)
	addHealthDisplay(head, humanoid)
	humanoid.Died:Once(function()
		if not arenaIsReady() or model.Parent ~= dummyFolder then return end
		CoinService.DropCoins(root.Position, 3)
		model:Destroy()
		task.delay(RESPAWN_DELAY, createDummy, index, description)
	end)
	model.Parent = dummyFolder
	return true
end

local descriptions = getDummyDescription()
local createdCount = 0

for index = 1, DUMMY_COUNT do
	if createDummy(index, descriptions) then
		createdCount += 1
	end
end

print(("[TrainingDummies] Created %d/%d R15 training dummies."):format(createdCount, DUMMY_COUNT))
