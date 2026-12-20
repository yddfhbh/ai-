-- Shared skin catalog and cosmetic application for Tools and first-person models.

local skins = {
	{ id = "Default", rarity = "Common", weight = 20, color = Color3.fromRGB(173, 184, 202) },
	{ id = "Red", rarity = "Common", weight = 20, color = Color3.fromRGB(204, 54, 66), material = Enum.Material.SmoothPlastic },
	{ id = "Blue", rarity = "Common", weight = 20, color = Color3.fromRGB(51, 108, 222), material = Enum.Material.SmoothPlastic },
	{ id = "Gold", rarity = "Rare", weight = 25, color = Color3.fromRGB(224, 174, 61), material = Enum.Material.Metal },
	{ id = "Neon", rarity = "Epic", weight = 10, color = Color3.fromRGB(63, 255, 188), material = Enum.Material.Neon },
	{ id = "Galaxy", rarity = "Legendary", weight = 5, color = Color3.fromRGB(111, 65, 199),
		accent = Color3.fromRGB(40, 42, 111), material = Enum.Material.Metal },
}
local byId = {}
for _, skin in skins do
	byId[skin.id] = skin
end

local bodyParts = {
	Handle = true, Frame = true, Slide = true, Receiver = true,
	Handguard = true, Foregrip = true, Stock = true, Barrel = true,
	Blade = true, Guard = true, Tip = true,
}
local accentParts = { Frame = true, Handguard = true, Foregrip = true, Stock = true, Barrel = true, Guard = true, Tip = true }

local function apply(model: Instance, skinId: string)
	local skin = byId[skinId]
	if not skin then
		return
	end
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") and bodyParts[part.Name] then
			local baseColor = part:GetAttribute("SkinBaseColor")
			local baseMaterial = part:GetAttribute("SkinBaseMaterial")
			if baseColor == nil then
				baseColor = part.Color
				baseMaterial = part.Material.Name
				part:SetAttribute("SkinBaseColor", baseColor)
				part:SetAttribute("SkinBaseMaterial", baseMaterial)
			end
			if skin.material then
				part.Color = (accentParts[part.Name] and skin.accent) or skin.color
				part.Material = skin.material
			else
				part.Color = baseColor
				part.Material = Enum.Material[baseMaterial]
			end
		end
	end
end

return { catalog = skins, byId = byId, apply = apply }
