-- Builds the roulette UI and animates the server-confirmed reward.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local gui = script.Parent
local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("WeaponRoulette")
local score = player:WaitForChild("leaderstats"):WaitForChild("Score")
local cost = remote:GetAttribute("Cost")
local refund = remote:GetAttribute("DuplicateRefund")
local duration = remote:GetAttribute("Duration")
local visualRandom = Random.new()
local testCoinsEnabled = RunService:IsStudio() and remote:GetAttribute("TestCoinsEnabled") == true

local catalog = {
	{ name = "BasicPistol", rarity = "일반", color = Color3.fromRGB(177, 186, 200), length = 30, grip = 13 },
	{ name = "BasicSMG", rarity = "고급", color = Color3.fromRGB(100, 224, 164), length = 45, grip = 19 },
	{ name = "BasicRifle", rarity = "희귀", color = Color3.fromRGB(112, 177, 255), length = 58, grip = 16 },
	{ name = "BasicKnife", rarity = "특수", color = Color3.fromRGB(255, 189, 116), length = 0, grip = 0 },
	{ name = "BasicShotgun", rarity = "영웅", color = Color3.fromRGB(224, 154, 255), length = 65, grip = 8 },
	{ name = "BasicSniper", rarity = "전설", color = Color3.fromRGB(255, 220, 119), length = 66, grip = 10 },
}
local byName = {}
for _, item in catalog do
	byName[item.name] = item
end

local panelColor = Color3.fromRGB(24, 30, 44)
local cardColor = Color3.fromRGB(34, 43, 61)
local ink = Color3.fromRGB(245, 247, 252)
local muted = Color3.fromRGB(173, 184, 202)
local accent = Color3.fromRGB(255, 216, 122)
local pitch = 116
local cardWidth = 108
local winningIndex = 24

local function make(className, parent, properties)
	local object = Instance.new(className)
	for name, value in properties do
		object[name] = value
	end
	object.Parent = parent
	return object
end

local function round(parent, radius)
	make("UICorner", parent, { CornerRadius = UDim.new(0, radius) })
end

local function label(parent, text, size, position, fontSize)
	return make("TextLabel", parent, {
		Size = size, Position = position, BackgroundTransparency = 1,
		Text = text, TextColor3 = ink, TextSize = fontSize, Font = Enum.Font.GothamBold,
	})
end

local function button(parent, text, size, position)
	local control = make("TextButton", parent, {
		Size = size, Position = position, BackgroundColor3 = cardColor, BorderSizePixel = 0,
		Text = text, TextColor3 = ink, TextSize = 15, Font = Enum.Font.GothamBold,
	})
	round(control, 9)
	return control
end

local openText = UserInputService.KeyboardEnabled and "총기 룰렛 [G]" or "총기 룰렛"
local open = button(gui, openText, UDim2.fromOffset(132, 44), UDim2.new(1, -12, 0, 12))
open.AnchorPoint = Vector2.new(1, 0)
local overlay = make("Frame", gui, {
	Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.35, BorderSizePixel = 0, Visible = false, Active = true,
})
local panel = make("Frame", overlay, {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.94, 0.90), BackgroundColor3 = panelColor, BorderSizePixel = 0,
})
make("UISizeConstraint", panel, { MaxSize = Vector2.new(550, testCoinsEnabled and 466 or 418) })
round(panel, 14)

local title = label(panel, "총기 룰렛", UDim2.new(1, -102, 0, 44), UDim2.fromOffset(16, 3), 20)
title.TextXAlignment = Enum.TextXAlignment.Left
local close = button(panel, "닫기  ×", UDim2.fromOffset(68, 40), UDim2.new(1, -78, 0, 6))
local body = make("ScrollingFrame", panel, {
	Position = UDim2.fromOffset(10, 52), Size = UDim2.new(1, -20, 1, -62),
	BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
	CanvasSize = UDim2.fromOffset(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y,
})
make("UIPadding", body, { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 8) })
make("UIListLayout", body, { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })

local balance = label(body, "", UDim2.new(1, 0, 0, 42), UDim2.new(), 15)
balance.LayoutOrder = 1
balance.TextXAlignment = Enum.TextXAlignment.Left
balance.TextWrapped = true

local odds = make("Frame", body, {
	Size = UDim2.new(1, 0, 0, 80), BackgroundTransparency = 1, LayoutOrder = 2,
})
make("UIGridLayout", odds, {
	CellSize = UDim2.new(0.5, -4, 0, 24), CellPadding = UDim2.fromOffset(8, 4), FillDirectionMaxCells = 2,
	SortOrder = Enum.SortOrder.LayoutOrder,
})
for index, item in catalog do
	local chance = remote:GetAttribute(item.name)
	local name = label(odds, ("%s  %d%%"):format(item.name, chance), UDim2.new(), UDim2.new(), 13)
	name.LayoutOrder = index
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextColor3 = item.color
	name.TextScaled = true
	make("UITextSizeConstraint", name, { MinTextSize = 8, MaxTextSize = 13 })
end

local reel = make("Frame", body, {
	Size = UDim2.new(1, 0, 0, 104), BackgroundColor3 = Color3.fromRGB(17, 22, 32),
	BorderSizePixel = 0, ClipsDescendants = true, LayoutOrder = 3,
})
round(reel, 9)
local strip = make("Frame", reel, {
	Size = UDim2.new(0, (winningIndex + 4) * pitch, 1, 0), BackgroundTransparency = 1,
})
make("Frame", reel, {
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0),
	Size = UDim2.fromOffset(3, 8), BackgroundColor3 = accent, BorderSizePixel = 0, ZIndex = 5,
})
make("Frame", reel, {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1),
	Size = UDim2.fromOffset(3, 8), BackgroundColor3 = accent, BorderSizePixel = 0, ZIndex = 5,
})

local message = label(body, "", UDim2.new(1, 0, 0, 52), UDim2.new(), 15)
message.LayoutOrder = 4
message.TextWrapped = true
local spin = button(body, ("%d코인으로 뽑기"):format(cost), UDim2.new(1, 0, 0, 44), UDim2.new())
spin.LayoutOrder = 5
spin.TextWrapped = true

if testCoinsEnabled then
	local testCoins = remote:WaitForChild("WeaponRouletteTestCoins")
	local testButton = button(body, "테스트용 +100코인", UDim2.new(1, 0, 0, 40), UDim2.new())
	testButton.LayoutOrder = 6
	local cooldown = testCoins:GetAttribute("Cooldown")
	local nextClickAt = 0
	testButton.Activated:Connect(function()
		local now = os.clock()
		if now < nextClickAt then
			return
		end
		nextClickAt = now + cooldown
		testButton.Interactable = false
		testCoins:FireServer()
		task.delay(cooldown, function()
			if testButton.Parent then
				testButton.Interactable = true
			end
		end)
	end)
end

local function icon(parent, item)
	local function shape(x, y, w, h, rotation)
		local piece = make("Frame", parent, {
			Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
			Rotation = rotation, BackgroundColor3 = item.color, BorderSizePixel = 0,
		})
		round(piece, 2)
	end
	if item.name == "BasicKnife" then
		shape(32, 13, 38, 7, -20)
		shape(62, 7, 8, 8, 45)
		shape(28, 13, 5, 16, -20)
		shape(12, 22, 19, 6, -20)
		return
	end
	shape(10, 8, item.length, 8, 0)
	shape(15, 13, 8, item.grip, 12)
	if item.name ~= "BasicPistol" then
		shape(10 + item.length, 10, 10, 4, 0)
	end
	if item.name == "BasicSniper" then
		shape(30, 2, 26, 5, 0)
		shape(37, 6, 4, 4, 0)
	elseif item.name == "BasicRifle" or item.name == "BasicSMG" then
		shape(32, 13, 8, 14, -12)
	end
end

local function card(item, index)
	local frame = make("Frame", strip, {
		Position = UDim2.fromOffset((index - 1) * pitch, 9),
		Size = UDim2.fromOffset(cardWidth, 86), BackgroundColor3 = cardColor, BorderSizePixel = 0,
	})
	round(frame, 8)
	local art = make("Frame", frame, {
		Size = UDim2.fromOffset(86, 35), Position = UDim2.fromOffset(11, 6),
		BackgroundTransparency = 1,
	})
	icon(art, item)
	label(frame, item.name, UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 44), 12)
	local rarity = label(frame, item.rarity, UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 62), 11)
	rarity.TextColor3 = item.color
	return frame
end

local function reelPosition(index)
	return UDim2.new(0.5, -(index - 1) * pitch - cardWidth / 2, 0, 0)
end

for index = 1, 9 do
	card(catalog[(index - 1) % #catalog + 1], index)
end
strip.Position = reelPosition(4)

local busy = false
local hasResult = false
local function updateBalance()
	balance.Text = ("보유 코인: %d\n뽑기 비용: %d코인"):format(score.Value, cost)
	if not busy and not hasResult then
		message.Text = score.Value < cost and "코인이 부족합니다!" or ""
	end
	local enabled = not busy and score.Value >= cost
	spin.Active = enabled
	spin.AutoButtonColor = enabled
	spin.BackgroundColor3 = enabled and accent or cardColor
	spin.TextColor3 = enabled and panelColor or muted
	spin.Text = busy and "룰렛 진행 중..." or ("%d코인으로 뽑기"):format(cost)
end

local INPUT_STEP = "WeaponRoulettePointer"
local menuOpen = false
local menuRevision = 0
local savedMouseBehavior
local savedMouseIcon
local frozenCamera
local savedCameraType

local function restoreCamera()
	if frozenCamera and frozenCamera.CameraType == Enum.CameraType.Scriptable then
		frozenCamera.CameraType = savedCameraType
	end
	frozenCamera = nil
	savedCameraType = nil
end

local function freezeCurrentCamera()
	local camera = workspace.CurrentCamera
	if camera == frozenCamera then
		return
	end
	restoreCamera()
	if camera then
		frozenCamera = camera
		savedCameraType = camera.CameraType
		camera.CameraType = Enum.CameraType.Scriptable
	end
end

local function unlockPointer()
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = true
end

local function setOpen(value)
	if menuOpen == value then
		return
	end
	menuOpen = value
	menuRevision += 1
	overlay.Visible = value
	close.Modal = value
	open.Visible = not value

	if value then
		gui:SetAttribute("InputBlocked", true)
		gui:SetAttribute("PointerOverLauncher", false)
		savedMouseBehavior = UserInputService.MouseBehavior
		savedMouseIcon = UserInputService.MouseIconEnabled
		freezeCurrentCamera()
		unlockPointer()
		RunService:BindToRenderStep(INPUT_STEP, Enum.RenderPriority.Camera.Value - 1, function()
			if script.Parent ~= gui or gui.Parent == nil then
				setOpen(false)
				return
			end
			freezeCurrentCamera()
		end)
		RunService:BindToRenderStep(INPUT_STEP .. "Cursor", Enum.RenderPriority.Last.Value, unlockPointer)
	else
		RunService:UnbindFromRenderStep(INPUT_STEP)
		RunService:UnbindFromRenderStep(INPUT_STEP .. "Cursor")
		restoreCamera()
		UserInputService.MouseBehavior = savedMouseBehavior
		UserInputService.MouseIconEnabled = savedMouseIcon
		-- Keep the click that closed the window from reaching the equipped tool.
		local closingRevision = menuRevision
		RunService.RenderStepped:Once(function()
			if menuRevision == closingRevision and gui.Parent then
				gui:SetAttribute("InputBlocked", false)
			end
		end)
	end
end

player.CharacterRemoving:Connect(function()
	setOpen(false)
end)
gui.Destroying:Connect(function()
	setOpen(false)
end)

open.MouseEnter:Connect(function()
	if not menuOpen then
		gui:SetAttribute("PointerOverLauncher", true)
	end
end)
open.MouseLeave:Connect(function()
	gui:SetAttribute("PointerOverLauncher", false)
end)
open.Activated:Connect(function()
	setOpen(true)
end)
close.Activated:Connect(function()
	setOpen(false)
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.G then
		setOpen(not menuOpen)
	end
end)
score:GetPropertyChangedSignal("Value"):Connect(updateBalance)
updateBalance()

spin.Activated:Connect(function()
	if busy or score.Value < cost then
		return
	end
	busy = true
	hasResult = true
	updateBalance()
	message.Text = "룰렛 진행 중..."
	message.TextColor3 = muted

	local ok, status, weaponName, spinId = pcall(function()
		return remote:InvokeServer("start")
	end)
	local winner = ok and byName[weaponName]
	if not winner or typeof(spinId) ~= "number" or (status ~= "weapon" and status ~= "duplicate") then
		if ok and status == "insufficient" then
			message.Text = "코인이 부족합니다!"
		elseif ok and status == "busy" then
			message.Text = "잠시 후 다시 시도해 주세요."
		else
			message.Text = "지금은 뽑을 수 없습니다."
		end
		busy = false
		updateBalance()
		return
	end

	strip:ClearAllChildren()
	local winningCard
	for index = 1, winningIndex + 4 do
		local item = index == winningIndex and winner or catalog[visualRandom:NextInteger(1, #catalog)]
		local frame = card(item, index)
		if index == winningIndex then
			winningCard = frame
		end
	end
	strip.Position = reelPosition(4)
	local motion = TweenService:Create(strip, TweenInfo.new(duration, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Position = reelPosition(winningIndex),
	})
	motion:Play()
	motion.Completed:Wait()
	strip.Position = reelPosition(winningIndex)
	local glow = make("UIStroke", winningCard, { Color = winner.color, Thickness = 2, Transparency = 1 })
	TweenService:Create(glow, TweenInfo.new(0.24), { Transparency = 0 }):Play()
	message.TextColor3 = winner.color
	message.Text = status == "duplicate" and ("이미 보유한 무기입니다!\n%d코인을 반환했습니다."):format(refund)
		or ("축하합니다!\n새로운 무기 획득!  %s"):format(winner.name)
	-- Give the stopped card and result text a render frame before requesting delivery.
	RunService.RenderStepped:Wait()
	for _ = 1, 3 do
		local completed, settlement, remaining = pcall(function()
			return remote:InvokeServer("complete", spinId)
		end)
		if completed and settlement == "settled" then
			break
		end
		if completed and settlement == "early" then
			task.wait(remaining)
		else
			break -- The server's timeout still settles this spin.
		end
	end
	busy = false
	updateBalance()
end)
