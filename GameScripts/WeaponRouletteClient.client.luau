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
local stats = player:WaitForChild("leaderstats")
local score = stats:WaitForChild("WeaponCoins")
local skinCoins = stats:WaitForChild("SkinCoins")
local matchRemote = remote:WaitForChild("Match")
local duelRemote = remote:WaitForChild("Duel")
local duelUpdate = remote:WaitForChild("DuelUpdate")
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
	{ name = "MachinePistol", rarity = "??", color = Color3.fromRGB(177, 186, 200), length = 34, grip = 18 },
	{ name = "Revolver", rarity = "??", color = Color3.fromRGB(112, 177, 255), length = 40, grip = 13 },
	{ name = "LMG", rarity = "??", color = Color3.fromRGB(224, 154, 255), length = 63, grip = 15 },
	{ name = "PulseRifle", rarity = "??", color = Color3.fromRGB(255, 220, 119), length = 56, grip = 13 },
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
local violet = Color3.fromRGB(167, 111, 255)
local lobbyPanel = make("Frame", gui, {
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 16),
	Size = UDim2.new(0.92, 0, 0, 188), BackgroundColor3 = panelColor, BorderSizePixel = 0, Visible = false,
})
make("UISizeConstraint", lobbyPanel, { MaxSize = Vector2.new(480, 188) })
make("UIStroke", lobbyPanel, { Color = accent, Transparency = 0.45 })
round(lobbyPanel, 12)
label(lobbyPanel, "ARSENAL RUSH", UDim2.new(1, 0, 0, 38), UDim2.new(), 24)
local lobbyInfo = label(lobbyPanel, "", UDim2.new(1, -20, 0, 26), UDim2.fromOffset(10, 38), 14)
lobbyInfo.TextScaled = true
make("UITextSizeConstraint", lobbyInfo, { MinTextSize = 10, MaxTextSize = 14 })
local buttons = make("Frame", lobbyPanel, {
	Size = UDim2.new(1, -20, 0, 84), Position = UDim2.fromOffset(10, 67), BackgroundTransparency = 1,
})
make("UIGridLayout", buttons, {
	CellSize = UDim2.new(0.5, -4, 0, 38), CellPadding = UDim2.fromOffset(8, 8),
	FillDirectionMaxCells = 2, SortOrder = Enum.SortOrder.LayoutOrder,
})
local play = button(buttons, "PLAY", UDim2.new(), UDim2.new())
local openDuel = button(buttons, "1V1 DUEL", UDim2.new(), UDim2.new())
local openSkins = button(buttons, "SKIN ROULETTE", UDim2.new(), UDim2.new())
local openInventory = button(buttons, "INVENTORY", UDim2.new(), UDim2.new())
openDuel.TextColor3 = violet
for index, control in { play, openDuel, openSkins, openInventory } do
	control.LayoutOrder = index
end
local lobbyStatus = label(lobbyPanel, "", UDim2.new(1, -16, 0, 30), UDim2.fromOffset(8, 154), 13)
lobbyStatus.TextWrapped = true
local returnButton = button(gui, UserInputService.KeyboardEnabled and "RETURN TO LOBBY [L]" or "RETURN TO LOBBY",
	UDim2.fromOffset(172, 42), UDim2.new(1, -12, 0, 93))
returnButton.AnchorPoint = Vector2.new(1, 0)
local combatBalance = label(gui, "", UDim2.fromOffset(166, 29), UDim2.new(1, -12, 0, 57), 14)
combatBalance.AnchorPoint = Vector2.new(1, 0)
open.Visible = false
returnButton.Visible = false
combatBalance.Visible = false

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
local body = make("ScrollingFrame", panel, {
	Position = UDim2.fromOffset(10, 49), Size = UDim2.new(1, -20, 1, -59),
	BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
	CanvasSize = UDim2.fromOffset(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y,
})
make("UIPadding", body, { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 8) })
make("UIListLayout", body, { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })

local skinBody = body:Clone()
skinBody.Visible = false
skinBody.Parent = panel

local duelPanel = make("Frame", overlay, {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.94, 0.78), BackgroundColor3 = panelColor, BorderSizePixel = 0, Visible = false,
})
make("UISizeConstraint", duelPanel, { MaxSize = Vector2.new(570, 410) })
make("UIStroke", duelPanel, { Color = violet, Thickness = 2, Transparency = 0.25 })
round(duelPanel, 14)
local duelTitle = label(duelPanel, "ARSENAL RUSH / 1V1 DUEL", UDim2.fromScale(0.94, 0.17),
	UDim2.fromScale(0.03, 0.04), 23)
duelTitle.TextScaled = true
make("UITextSizeConstraint", duelTitle, { MinTextSize = 13, MaxTextSize = 23 })
local function duelName(x, color)
	local slot = label(duelPanel, "", UDim2.fromScale(0.38, 0.16), UDim2.fromScale(x, 0.34), 18)
	slot.BackgroundTransparency = 0
	slot.BackgroundColor3 = cardColor
	slot.TextColor3 = color
	slot.TextScaled = true
	slot.TextTruncate = Enum.TextTruncate.AtEnd
	make("UITextSizeConstraint", slot, { MinTextSize = 10, MaxTextSize = 18 })
	round(slot, 9)
	return slot
end
local duelSelf = duelName(0.05, accent)
duelSelf.Text = player.DisplayName
local duelOpponent = duelName(0.57, violet)
label(duelPanel, "VS", UDim2.fromScale(0.12, 0.16), UDim2.fromScale(0.44, 0.34), 16)
local duelStatus = label(duelPanel, "", UDim2.fromScale(0.90, 0.16), UDim2.fromScale(0.05, 0.63), 17)
duelStatus.TextWrapped = true
duelStatus.TextScaled = true
make("UITextSizeConstraint", duelStatus, { MinTextSize = 11, MaxTextSize = 19 })
local findMatch = button(duelPanel, "FIND MATCH", UDim2.fromScale(0.43, 0.14), UDim2.fromScale(0.05, 0.80))
local duelBack = button(duelPanel, "CLOSE", UDim2.fromScale(0.43, 0.14), UDim2.fromScale(0.52, 0.80))
local playerMode = button(duelPanel, "VS PLAYER", UDim2.fromScale(0.43, 0.12), UDim2.fromScale(0.05, 0.19))
local aiMode = button(duelPanel, "VS AI", UDim2.fromScale(0.43, 0.12), UDim2.fromScale(0.52, 0.19))
local selectedMode = "player"
local selectedDifficulty = "Normal"
local difficultyButtons = {}
for index, difficulty in { "Easy", "Normal", "Hard", "Expert" } do
	local control = button(duelPanel, difficulty, UDim2.fromScale(0.21, 0.10),
		UDim2.fromScale(0.05 + (index - 1) * 0.23, 0.52))
	control.TextScaled = true
	make("UITextSizeConstraint", control, { MinTextSize = 9, MaxTextSize = 15 })
	difficultyButtons[difficulty] = control
end
local duelHud = make("Frame", gui, {
	AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10),
	Size = UDim2.new(0.88, 0, 0, 88), BackgroundColor3 = panelColor, BorderSizePixel = 0, Visible = false,
})
make("UISizeConstraint", duelHud, { MaxSize = Vector2.new(510, 88) })
make("UIStroke", duelHud, { Color = violet, Transparency = 0.30 })
round(duelHud, 10)
local duelScore = label(duelHud, "", UDim2.fromScale(0.96, 0.34), UDim2.fromScale(0.02, 0.03), 17)
duelScore.TextScaled = true
make("UITextSizeConstraint", duelScore, { MinTextSize = 10, MaxTextSize = 17 })
local duelClock = label(duelHud, "", UDim2.fromScale(0.96, 0.53), UDim2.fromScale(0.02, 0.37), 18)
duelClock.TextWrapped = true
local leaveAI = button(duelHud, UserInputService.KeyboardEnabled and "RETURN TO LOBBY [L]" or "RETURN TO LOBBY",
	UDim2.fromOffset(168, 36), UDim2.new(0.5, -84, 1, 5))
leaveAI.Visible = false
local duelData = { state = "idle" }

local balance = label(body, "", UDim2.new(1, 0, 0, 42), UDim2.new(), 15)
balance.LayoutOrder = 1
balance.TextXAlignment = Enum.TextXAlignment.Left
balance.TextWrapped = true

local odds = make("Frame", body, {
	Size = UDim2.new(1, 0, 0, math.ceil(#catalog / 2) * 28 - 4), BackgroundTransparency = 1, LayoutOrder = 2,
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

local function skinGrid(order, itemCount)
	local grid = make("Frame", skinBody, {
		Size = UDim2.new(1, 0, 0, math.ceil(itemCount / 3) * 42 - 6), BackgroundTransparency = 1, LayoutOrder = order,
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

local ownedTitle = skinLabel("보유 스킨 선택", 25, 6)
local ownedGrid = skinGrid(7, #WeaponSkins.catalog)
local weaponsTitle = skinLabel("적용할 무기 선택", 25, 8)
local weaponGrid = skinGrid(9, #catalog)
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
	skinBalance.Text = ("Skin Coins: %d"):format(skinCoins.Value)
	local weaponOwned = skinState and skinState.weapons[selectedWeapon] == true
	local equippedSkin = skinState and skinState.equipped[selectedWeapon] or "Default"
	equippedSkinLabel.Text = weaponOwned and ("%s · 장착 스킨: %s"):format(selectedWeapon, equippedSkin)
		or ("%s · 미보유"):format(selectedWeapon)
	drawSkinButton.Interactable = not skinBusy and skinState ~= nil and skinCoins.Value >= skinCost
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
local removeSkinButton = skinButton("REMOVE SKIN", 12)
removeSkinButton.Activated:Connect(function()
	requestSkin("equip", selectedWeapon, "Default")
end)
applySkinButton.Activated:Connect(function()
	requestSkin("equip", selectedWeapon, selectedSkin)
end)
if testSkinsButton then
	testSkinsButton.Activated:Connect(function()
		requestSkin("test_all")
	end)
end
skinCoins:GetPropertyChangedSignal("Value"):Connect(updateSkinControls)
updateSkinControls()

local function showTab(view)
	showingSkins = view ~= "weapon"
	local inventory = view == "inventory"
	title.Text = inventory and "INVENTORY" or showingSkins and "SKIN ROULETTE" or "WEAPON ROULETTE"
	body.Visible = not showingSkins
	skinBody.Visible = showingSkins
	skinOdds.Visible = not inventory
	drawSkinButton.Visible = not inventory
	if testSkinsButton then testSkinsButton.Visible = inventory end
	for _, control in { ownedTitle, ownedGrid, weaponsTitle, weaponGrid, equippedSkinLabel, applySkinButton, removeSkinButton } do
		control.Visible = inventory
	end
	panelLimit.MaxSize = Vector2.new(550, inventory and 650 or (457 + testButtonHeight))
	if showingSkins then requestSkin("state") end
end
local INPUT_STEP = "WeaponRoulettePointer"
local LOBBY_CAMERA_STEP = "ArsenalLobbyCamera"
local menuOpen = false
local menuKind = "roulette"
local menuRevision = 0
local savedMouseBehavior
local savedMouseIcon
local frozenCamera
local savedCameraType
local combatCameraSettings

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

local function isCombatPhase()
	local phase = player:GetAttribute("MatchState")
	return phase == "Playing" or phase == "DuelPlaying"
end

local function wantsLobbyCamera()
	local phase = player:GetAttribute("MatchState")
	return phase == "Lobby" or phase == "Queueing" or phase == "Returning" or phase == "Entering"
end

local function cleanCombatPresentation()
	for _, child in playerGui:GetChildren() do
		if child:IsA("ScreenGui") and child.Name == "GunHUD" then
			local model = child:FindFirstChild("LocalViewmodel")
			if model and model.Value then model.Value:Destroy() end
			local body = child:FindFirstChild("SourceHumanoid")
			local autoRotate = child:GetAttribute("OriginalAutoRotate")
			if body and body.Value and body.Value.Parent and autoRotate ~= nil then
				body.Value.AutoRotate = autoRotate
			end
			local camera = workspace.CurrentCamera
			local fov = child:GetAttribute("OriginalFov")
			local sensitivity = child:GetAttribute("OriginalMouseSensitivity")
			if camera and fov then camera.FieldOfView = fov end
			if sensitivity then UserInputService.MouseDeltaSensitivity = sensitivity end
			child:Destroy()
		end
	end
	-- A destroyed Tool LocalScript may no longer run its cleanup callback.
	for _, model in workspace:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("ArsenalViewmodelOwner") == player.UserId then
			model:Destroy()
		end
	end
	local character = player.Character
	if character then
		for _, part in character:GetDescendants() do
			local transparency = part:GetAttribute("ArsenalHiddenBodyTransparency")
			if transparency ~= nil and part:IsA("BasePart") then
				part.LocalTransparencyModifier = transparency
				part:SetAttribute("ArsenalHiddenBodyTransparency", nil)
			end
		end
	end
end

local function updateLobbyCamera()
	if not wantsLobbyCamera() then
		if combatCameraSettings then
			player.CameraMinZoomDistance = combatCameraSettings.min
			player.CameraMaxZoomDistance = combatCameraSettings.max
			player.CameraMode = combatCameraSettings.mode
			combatCameraSettings = nil
		end
		return
	end
	if not combatCameraSettings then
		combatCameraSettings = {
			mode = player.CameraMode,
			min = player.CameraMinZoomDistance,
			max = player.CameraMaxZoomDistance,
		}
	end
	player.CameraMode = Enum.CameraMode.Classic
	if player.CameraMaxZoomDistance < 8 then player.CameraMaxZoomDistance = 8 end
	if player.CameraMinZoomDistance < 8 then player.CameraMinZoomDistance = 8 end
	if not menuOpen then
		local camera = workspace.CurrentCamera
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if camera then
			if camera.CameraType ~= Enum.CameraType.Custom then camera.CameraType = Enum.CameraType.Custom end
			if humanoid and camera.CameraSubject ~= humanoid then camera.CameraSubject = humanoid end
		end
	end
	unlockPointer()
end

local requestPending = false
local function refreshLaunchers()
	local phase = player:GetAttribute("MatchState")
	local inLobby = phase == "Lobby"
	local playing = phase == "Playing"
	local dataStatus = player:GetAttribute("SkinDataStatus")
	local mapName = workspace:GetAttribute("CombatMapName")
	lobbyPanel.Visible = not menuOpen and (inLobby or phase == "Entering")
	open.Visible = not menuOpen and playing
	returnButton.Visible = not menuOpen and playing
	combatBalance.Visible = not menuOpen and playing
	play.Interactable = inLobby and not requestPending and mapName ~= nil and dataStatus ~= "Loading"
	openSkins.Interactable = inLobby and not requestPending and dataStatus == "Ready"
	openInventory.Interactable = openSkins.Interactable
	openDuel.Interactable = inLobby and not requestPending
	returnButton.Interactable = not requestPending
	lobbyInfo.Text = ("Skin Coins: %d  |  %s"):format(skinCoins.Value, mapName or "Loading arena...")
	combatBalance.Text = ("Weapon Coins: %d"):format(score.Value)
	if phase == "Entering" then
		lobbyStatus.Text = "Entering combat?"
	elseif phase == "Returning" then
		lobbyStatus.Text = "Returning to lobby?"
	elseif dataStatus == "Loading" then
		lobbyStatus.Text = "Loading skin data?"
	elseif dataStatus == "Unavailable" then
		lobbyStatus.Text = "Skin data unavailable. Combat is available."
	end
end

local function setOpen(value, kind)
	if kind then menuKind = kind end
	panel.Visible = menuKind == "roulette"
	duelPanel.Visible = menuKind == "duel"
	close.Modal = value and menuKind == "roulette"
	duelBack.Modal = value and menuKind == "duel"
	if menuOpen == value then
		refreshLaunchers()
		return
	end
	menuOpen = value
	menuRevision += 1
	overlay.Visible = value
	refreshLaunchers()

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
		if isCombatPhase() then
			UserInputService.MouseBehavior = savedMouseBehavior
			UserInputService.MouseIconEnabled = savedMouseIcon
		else
			unlockPointer()
		end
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
	cleanCombatPresentation()
end)
script.Destroying:Connect(function()
	RunService:UnbindFromRenderStep(LOBBY_CAMERA_STEP)
	setOpen(false)
end)
gui.Destroying:Connect(function()
	RunService:UnbindFromRenderStep(LOBBY_CAMERA_STEP)
	setOpen(false)
end)

local duelRequestPending = false
local function drawDuel()
	local state = duelData.state
	local choosing = state == "idle"
	local ai = selectedMode == "ai"
	local botName = selectedDifficulty == "Expert" and "ARSENAL ELITE BOT" or "ARSENAL BOT"
	duelOpponent.Text = duelData.opponent or (ai and botName or "Awaiting opponent")
	playerMode.Visible, aiMode.Visible = choosing, choosing
	playerMode.Interactable, aiMode.Interactable = not duelRequestPending, not duelRequestPending
	playerMode.BackgroundColor3 = ai and cardColor or accent
	playerMode.TextColor3 = ai and ink or panelColor
	aiMode.BackgroundColor3 = ai and violet or cardColor
	aiMode.TextColor3 = ai and panelColor or ink
	for difficulty, control in difficultyButtons do
		control.Visible = choosing and ai
		control.Interactable = not duelRequestPending
		control.BackgroundColor3 = difficulty == selectedDifficulty and violet or cardColor
		control.TextColor3 = difficulty == selectedDifficulty and panelColor or ink
	end
	findMatch.Text = ai and "START MATCH" or "FIND MATCH"
	leaveAI.Visible = duelData.difficulty ~= nil and state ~= "result"
	leaveAI.Interactable = not duelRequestPending
	findMatch.Visible = state == "idle" or state == "queue"
	findMatch.Interactable = state == "idle" and not duelRequestPending
	duelBack.Interactable = not duelRequestPending
	duelBack.Text = state == "result" and "RETURN TO LOBBY" or state == "queue" and "CANCEL" or "CLOSE"
	if state == "result" then
		duelStatus.Text = ("%s  %d:%d\n%s  |  +%d Skin Coins"):format(duelData.result,
			duelData.wins, duelData.losses, duelData.message or "", duelData.reward or 0)
		duelStatus.TextColor3 = duelData.result == "VICTORY" and accent or violet
	elseif state == "queue" then
		duelStatus.TextColor3 = ink
		duelStatus.Text = duelData.busy and "Queued for the next arena slot." or "Searching this server..."
	else
		duelStatus.TextColor3 = ink
		duelStatus.Text = ai and (selectedDifficulty .. "  |  Best of 5  |  Shared weapon")
			or "Best of 5  |  First to 3  |  Shared weapon each round"
	end
	duelHud.Visible = state == "reserved" or state == "preparing" or state == "countdown"
		or state == "playing" or state == "intermission"
end

local function requestDuel(action)
	if duelRequestPending then return end
	duelRequestPending = true
	drawDuel()
	local ok, response = pcall(function() return duelRemote:InvokeServer(action, action == "start_ai" and selectedDifficulty or nil) end)
	duelRequestPending = false
	if ok and response == "idle" then
		duelData = { state = "idle" }
		if action == "return" or action == "forfeit_ai" then setOpen(false) end
	end
	drawDuel()
	if not ok or response == "unavailable" or response == "busy" then
		duelStatus.Text = "Duel is unavailable. Try again shortly."
	end
end

duelUpdate.OnClientEvent:Connect(function(packet)
	local previous = duelData.state
	if packet.state == "openSkin" then
		if player:GetAttribute("MatchState") == "Lobby" then
			setOpen(true, "roulette")
			showTab("skin")
		end
		return
	elseif packet.state == "open" then
		duelData = { state = "idle" }
		setOpen(true, "duel")
	elseif packet.state == "queue" or packet.state == "result" then
		duelData = packet
		setOpen(true, "duel")
	else
		duelData = packet
		if packet.state ~= "idle" or previous == "result" then setOpen(false) end
	end
	drawDuel()
end)
RunService.RenderStepped:Connect(function()
	if not duelHud.Visible then return end
	local state = duelData.state
	local seconds = math.max(0, math.ceil((duelData.deadline or 0) - workspace:GetServerTimeNow()))
	duelScore.Text = ("%s  %d : %d  %s"):format(player.DisplayName, duelData.wins or 0,
		duelData.losses or 0, duelData.opponent or "")
	if duelData.difficulty then duelScore.Text ..= "  |  " .. duelData.difficulty end
	if state == "playing" then
		duelClock.Text = ("ROUND %d  |  %d:%02d  |  %s"):format(duelData.round, math.floor(seconds / 60),
			seconds % 60, duelData.weapon or "")
	elseif state == "countdown" then
		duelClock.Text = ("ROUND %d STARTS IN %d  |  %s"):format(duelData.round, seconds, duelData.weapon or "")
	elseif state == "intermission" then
		duelClock.Text = duelData.message or "NEXT ROUND"
	else
		duelClock.Text = "VS  /  PREPARING ARENA"
	end
end)
playerMode.Activated:Connect(function()
	selectedMode = "player"
	drawDuel()
end)
aiMode.Activated:Connect(function()
	selectedMode = "ai"
	drawDuel()
end)
for difficulty, control in difficultyButtons do
	control.Activated:Connect(function()
		selectedDifficulty = difficulty
		drawDuel()
	end)
end
findMatch.Activated:Connect(function() requestDuel(selectedMode == "ai" and "start_ai" or "find") end)
leaveAI.Activated:Connect(function() requestDuel("forfeit_ai") end)
duelBack.Activated:Connect(function()
	if duelData.state == "queue" then
		requestDuel("cancel")
	elseif duelData.state == "result" then
		requestDuel("return")
	else
		setOpen(false)
	end
end)
openDuel.Activated:Connect(function()
	if player:GetAttribute("MatchState") ~= "Lobby" then return end
	duelData = { state = "idle" }
	drawDuel()
	setOpen(true, "duel")
end)

for _, launcher in { open, openSkins, openInventory, returnButton } do
	launcher.MouseEnter:Connect(function()
		if not menuOpen then gui:SetAttribute("PointerOverLauncher", true) end
	end)
	launcher.MouseLeave:Connect(function()
		gui:SetAttribute("PointerOverLauncher", false)
	end)
	launcher.Activated:Connect(function()
		if launcher == returnButton then return end
		local phase = player:GetAttribute("MatchState")
		if launcher == open and phase == "Playing" then
			setOpen(true, "roulette")
			showTab("weapon")
		elseif launcher ~= open and phase == "Lobby" then
			setOpen(true, "roulette")
			showTab(launcher == openInventory and "inventory" or "skin")
		end
	end)
end
close.Activated:Connect(function() setOpen(false) end)
local function requestMatch(action)
	if requestPending then return end
	requestPending = true
	lobbyStatus.Text = action == "play" and "Entering ARSENAL RUSH?" or "Returning to lobby?"
	refreshLaunchers()
	local ok, status = pcall(function() return matchRemote:InvokeServer(action) end)
	requestPending = false
	if ok and (status == "playing" or status == "lobby") then
		lobbyStatus.Text = ""
	elseif status == "map_loading" or status == "character_loading" then
		lobbyStatus.Text = "Still loading. Try PLAY again shortly."
	else
		lobbyStatus.Text = "Could not change areas. Try again shortly."
	end
	refreshLaunchers()
end

play.Activated:Connect(function() requestMatch("play") end)
returnButton.Activated:Connect(function() requestMatch("return") end)
player:GetAttributeChangedSignal("MatchState"):Connect(function()
	local phase = player:GetAttribute("MatchState")
	if phase ~= "Queueing" and phase ~= "DuelResult" and not (phase == "Lobby" and duelData.state == "queue") then
		setOpen(false)
	end
	gui:SetAttribute("PointerOverLauncher", false)
	if not isCombatPhase() then cleanCombatPresentation() end
	updateLobbyCamera()
	refreshLaunchers()
end)
player:GetAttributeChangedSignal("SkinDataStatus"):Connect(function()
	lobbyStatus.Text = ""
	refreshLaunchers()
end)
workspace:GetAttributeChangedSignal("CombatMapName"):Connect(refreshLaunchers)
skinCoins:GetPropertyChangedSignal("Value"):Connect(refreshLaunchers)
score:GetPropertyChangedSignal("Value"):Connect(refreshLaunchers)
if not isCombatPhase() then cleanCombatPresentation() end
updateLobbyCamera()
RunService:BindToRenderStep(LOBBY_CAMERA_STEP, Enum.RenderPriority.Last.Value + 1, updateLobbyCamera)
refreshLaunchers()

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Enum.KeyCode.L and duelHud.Visible and duelData.difficulty then
		requestDuel("forfeit_ai")
		return
	end
	if player:GetAttribute("MatchState") ~= "Playing" then return end
	if input.KeyCode == Enum.KeyCode.L then
		setOpen(false)
		requestMatch("return")
	elseif input.KeyCode == Enum.KeyCode.G then
		setOpen(not menuOpen, "roulette")
		if menuOpen then showTab("weapon") end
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
