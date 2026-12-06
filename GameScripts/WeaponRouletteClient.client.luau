-- Builds the roulette UI and animates the server-confirmed reward.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local gui = script.Parent
local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("WeaponRoulette")
local skinRemote = remote:WaitForChild("SkinRoulette")
local WeaponSkins = require(remote:WaitForChild("WeaponSkins"))
local skinCost = skinRemote:GetAttribute("Cost")
local skinRefund = skinRemote:GetAttribute("DuplicateRefund")
local testAllSkinsEnabled = RunService:IsStudio() and skinRemote:GetAttribute("TestAllSkinsEnabled") == true
local score = player:WaitForChild("leaderstats"):WaitForChild("Score")
local cost = remote:GetAttribute("Cost")
local refund = remote:GetAttribute("DuplicateRefund")
local duration = remote:GetAttribute("Duration")
local visualRandom = Random.new()
local testCoinsEnabled = RunService:IsStudio() and remote:GetAttribute("TestCoinsEnabled") == true
local testAllWeaponsEnabled = RunService:IsStudio() and remote:GetAttribute("TestAllWeaponsEnabled") == true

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
local openSkins = button(gui, "스킨 룰렛", UDim2.fromOffset(132, 44), UDim2.new(1, -12, 0, 62))
openSkins.AnchorPoint = Vector2.new(1, 0)
local overlay = make("Frame", gui, {
	Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.35, BorderSizePixel = 0, Visible = false, Active = true,
})
local panel = make("Frame", overlay, {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.94, 0.90), BackgroundColor3 = panelColor, BorderSizePixel = 0,
})
local testButtonHeight = (testCoinsEnabled and 48 or 0) + (testAllWeaponsEnabled and 48 or 0)
local panelLimit = make("UISizeConstraint", panel, { MaxSize = Vector2.new(550, 457 + testButtonHeight) })
round(panel, 14)

local title = label(panel, "총기 룰렛", UDim2.new(1, -102, 0, 44), UDim2.fromOffset(16, 3), 20)
title.TextXAlignment = Enum.TextXAlignment.Left
local close = button(panel, "닫기  ×", UDim2.fromOffset(68, 40), UDim2.new(1, -78, 0, 6))
local weaponTab = button(panel, "무기 룰렛", UDim2.new(0.5, -14, 0, 34), UDim2.fromOffset(10, 48))
local skinTab = button(panel, "스킨 룰렛", UDim2.new(0.5, -14, 0, 34), UDim2.new(0.5, 4, 0, 48))
local body = make("ScrollingFrame", panel, {
	Position = UDim2.fromOffset(10, 90), Size = UDim2.new(1, -20, 1, -100),
	BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
	CanvasSize = UDim2.fromOffset(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y,
})
make("UIPadding", body, { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 8) })
make("UIListLayout", body, { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })

local skinBody = body:Clone()
skinBody.Visible = false
skinBody.Parent = panel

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
local grantingAllWeapons = false
local testAllWeaponsButton: TextButton? = nil
if testAllWeaponsEnabled then
	testAllWeaponsButton = button(body, "테스트용: 모든 무기 지급", UDim2.new(1, 0, 0, 40), UDim2.new())
	testAllWeaponsButton.LayoutOrder = 7
end
local function updateBalance()
	balance.Text = ("보유 코인: %d\n뽑기 비용: %d코인"):format(score.Value, cost)
	if not busy and not hasResult then
		message.Text = score.Value < cost and "코인이 부족합니다!" or ""
	end
	if testAllWeaponsButton then
		testAllWeaponsButton.Interactable = not busy and not grantingAllWeapons
	end
	local enabled = not busy and not grantingAllWeapons and score.Value >= cost
	spin.Active = enabled
	spin.AutoButtonColor = enabled
	spin.BackgroundColor3 = enabled and accent or cardColor
	spin.TextColor3 = enabled and panelColor or muted
	spin.Text = busy and "룰렛 진행 중..." or ("%d코인으로 뽑기"):format(cost)
end

local function skinLabel(text, height, order)
	local control = label(skinBody, text, UDim2.new(1, 0, 0, height), UDim2.new(), 15)
	control.LayoutOrder = order
	control.TextXAlignment = Enum.TextXAlignment.Left
	control.TextWrapped = true
	return control
end

local function skinButton(text, order)
	local control = button(skinBody, text, UDim2.new(1, 0, 0, 40), UDim2.new())
	control.LayoutOrder = order
	control.TextWrapped = true
	return control
end

local function skinGrid(order)
	local grid = make("Frame", skinBody, {
		Size = UDim2.new(1, 0, 0, 78), BackgroundTransparency = 1, LayoutOrder = order,
	})
	make("UIGridLayout", grid, {
		CellSize = UDim2.new(1 / 3, -6, 0, 36), CellPadding = UDim2.fromOffset(8, 6),
		FillDirectionMaxCells = 3, SortOrder = Enum.SortOrder.LayoutOrder,
	})
	return grid
end

local skinBalance = skinLabel("", 34, 1)
local skinOdds = skinLabel("", 56, 2)
local oddsText = {}
for _, skin in WeaponSkins.catalog do
	table.insert(oddsText, ("%s · %s %d%%"):format(skin.id, skin.rarity, skin.weight))
end
skinOdds.Text = table.concat(oddsText, "  /  ")
skinOdds.TextColor3 = muted
skinOdds.TextSize = 13
local drawSkinButton = skinButton(("%d코인으로 스킨 뽑기"):format(skinCost), 3)
local skinResult = skinLabel("", 44, 4)
local testSkinsButton
if testAllSkinsEnabled then
	testSkinsButton = skinButton("테스트용: 모든 스킨 지급", 5)
end

skinLabel("보유 스킨 선택", 25, 6)
local ownedGrid = skinGrid(7)
skinLabel("적용할 무기 선택", 25, 8)
local weaponGrid = skinGrid(9)
local equippedSkinLabel = skinLabel("", 34, 10)
local applySkinButton = skinButton("선택한 무기에 스킨 적용", 11)

local function gridButton(parent, text, order)
	local control = button(parent, text, UDim2.new(), UDim2.new())
	control.LayoutOrder = order
	control.TextScaled = true
	make("UITextSizeConstraint", control, { MinTextSize = 9, MaxTextSize = 13 })
	return control
end

local skinState
local skinBusy = false
local showingSkins = false
local selectedSkin = "Default"
local selectedWeapon = "BasicPistol"
local ownedButtons = {}
local weaponButtons = {}

local function updateSkinControls()
	skinBalance.Text = ("보유 코인: %d"):format(score.Value)
	local weaponOwned = skinState and skinState.weapons[selectedWeapon] == true
	local equippedSkin = skinState and skinState.equipped[selectedWeapon] or "Default"
	equippedSkinLabel.Text = weaponOwned and ("%s · 장착 스킨: %s"):format(selectedWeapon, equippedSkin)
		or ("%s · 미보유"):format(selectedWeapon)
	drawSkinButton.Interactable = not skinBusy and skinState ~= nil and score.Value >= skinCost
	drawSkinButton.BackgroundColor3 = drawSkinButton.Interactable and accent or cardColor
	drawSkinButton.TextColor3 = drawSkinButton.Interactable and panelColor or muted
	applySkinButton.Interactable = not skinBusy and weaponOwned == true and skinState.owned[selectedSkin] == true
	if testSkinsButton then
		testSkinsButton.Interactable = not skinBusy
	end
	for _, skin in WeaponSkins.catalog do
		local control = ownedButtons[skin.id]
		local owned = skinState and skinState.owned[skin.id] == true
		control.Text = owned and skin.id or (skin.id .. " · 미보유")
		control.Interactable = not skinBusy and owned == true
		control.BackgroundColor3 = selectedSkin == skin.id and accent or cardColor
		control.TextColor3 = selectedSkin == skin.id and panelColor or (owned and skin.color or muted)
	end
	for _, weapon in catalog do
		local control = weaponButtons[weapon.name]
		local owned = skinState and skinState.weapons[weapon.name] == true
		control.Interactable = not skinBusy and owned == true
		control.BackgroundColor3 = selectedWeapon == weapon.name and accent or cardColor
		control.TextColor3 = selectedWeapon == weapon.name and panelColor or (owned and ink or muted)
	end
end

for index, skin in WeaponSkins.catalog do
	local control = gridButton(ownedGrid, skin.id, index)
	ownedButtons[skin.id] = control
	control.Activated:Connect(function()
		selectedSkin = skin.id
		updateSkinControls()
	end)
end
for index, weapon in catalog do
	local control = gridButton(weaponGrid, weapon.name, index)
	weaponButtons[weapon.name] = control
	control.Activated:Connect(function()
		selectedWeapon = weapon.name
		updateSkinControls()
	end)
end

local function requestSkin(action, weaponName, skinId)
	if skinBusy then
		return
	end
	skinBusy = true
	updateSkinControls()
	local ok, status, state, winner = pcall(function()
		return skinRemote:InvokeServer(action, weaponName, skinId)
	end)
	if ok and action == "draw" and winner then
		for index = 1, 8 do
			local preview = WeaponSkins.catalog[visualRandom:NextInteger(1, #WeaponSkins.catalog)]
			skinResult.Text = "뽑는 중 · " .. preview.id
			skinResult.TextColor3 = preview.color
			task.wait(0.045 + index * 0.012)
		end
	end
	if ok and state then
		skinState = state
	end
	if action ~= "state" or not ok or not state then
		skinResult.TextColor3 = muted
		if ok and (status == "granted" or status == "duplicate") then
			local skin = WeaponSkins.byId[winner]
			skinResult.TextColor3 = skin.color
			skinResult.Text = status == "granted" and ("새 스킨 획득! %s · %s"):format(skin.id, skin.rarity)
				or ("%s 중복 당첨 · %d코인 환급"):format(skin.id, skinRefund)
		elseif ok and status == "equipped" then
			skinResult.Text = ("%s에 %s 장착 완료!"):format(weaponName, skinId)
		elseif ok and status == "all_granted" then
			skinResult.Text = "모든 스킨 지급 완료!"
		elseif ok and status == "insufficient" then
			skinResult.Text = "코인이 부족합니다."
		elseif ok and status == "busy" then
			skinResult.Text = "잠시 후 다시 시도해 주세요."
		else
			skinResult.Text = "스킨을 처리할 수 없습니다. 다시 시도해 주세요."
		end
	end
	skinBusy = false
	updateSkinControls()
end

drawSkinButton.Activated:Connect(function()
	requestSkin("draw")
end)
applySkinButton.Activated:Connect(function()
	requestSkin("equip", selectedWeapon, selectedSkin)
end)
if testSkinsButton then
	testSkinsButton.Activated:Connect(function()
		requestSkin("test_all")
	end)
end
score:GetPropertyChangedSignal("Value"):Connect(updateSkinControls)
updateSkinControls()

local function showTab(skins)
	showingSkins = skins
	title.Text = skins and "스킨 룰렛" or "총기 룰렛"
	body.Visible = not skins
	skinBody.Visible = skins
	panelLimit.MaxSize = Vector2.new(550, skins and 650 or (457 + testButtonHeight))
	weaponTab.BackgroundColor3 = skins and cardColor or accent
	weaponTab.TextColor3 = skins and ink or panelColor
	skinTab.BackgroundColor3 = skins and accent or cardColor
	skinTab.TextColor3 = skins and panelColor or ink
	if skins then
		local character = player.Character
		local equippedTool = character and character:FindFirstChildOfClass("Tool")
		if equippedTool and byName[equippedTool.Name] then
			selectedWeapon = equippedTool.Name
		end
		requestSkin("state")
	end
end
weaponTab.Activated:Connect(function()
	showTab(false)
end)
skinTab.Activated:Connect(function()
	showTab(true)
end)
showTab(false)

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
	openSkins.Visible = not value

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

for _, launcher in { open, openSkins } do
	launcher.MouseEnter:Connect(function()
		if not menuOpen then
			gui:SetAttribute("PointerOverLauncher", true)
		end
	end)
	launcher.MouseLeave:Connect(function()
		gui:SetAttribute("PointerOverLauncher", false)
	end)
	launcher.Activated:Connect(function()
		setOpen(true)
		showTab(launcher == openSkins)
	end)
end
close.Activated:Connect(function()
	setOpen(false)
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.G then
		setOpen(not menuOpen)
		if menuOpen then
			showTab(false)
		end
	end
end)
score:GetPropertyChangedSignal("Value"):Connect(updateBalance)
updateBalance()

if testAllWeaponsButton then
	local testAllWeapons = remote:WaitForChild("WeaponRouletteTestAllWeapons")
	testAllWeaponsButton.Activated:Connect(function()
		if busy or grantingAllWeapons then
			return
		end
		grantingAllWeapons = true
		updateBalance()
		local ok, status = pcall(function()
			return testAllWeapons:InvokeServer()
		end)
		grantingAllWeapons = false
		hasResult = true
		message.TextColor3 = muted
		if ok and status == "granted" then
			message.Text = "모든 무기 지급 완료!"
			message.TextColor3 = accent
		elseif ok and status == "already_owned" then
			message.Text = "이미 모든 무기를 보유하고 있습니다."
		elseif ok and status == "busy" then
			message.Text = "룰렛이 끝난 뒤 다시 시도해 주세요."
		else
			message.Text = "지금은 무기를 지급할 수 없습니다."
		end
		updateBalance()
	end)
end

spin.Activated:Connect(function()
	if busy or grantingAllWeapons or score.Value < cost then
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
	if showingSkins then
		requestSkin("state")
	end
end)
