-- Neon Arena: generated arena for the existing CoinGame.
-- Script Sync: ServerScriptService/GameScripts/ArenaMap.server.luau
-- Generates Workspace.ArenaMap and removes the template Baseplate during play.
-- The existing SpawnLocation, coins, training dummies, and player tools are preserved.

local Workspace = game:GetService("Workspace")

local MAP_NAME = "ArenaMap"
local GENERATOR_ID = "ChatGPT-NeonArena-1"
local WALL_HEIGHT = 15
local FLOOR_SIZE_X = 140
local FLOOR_SIZE_Z = 120

local COLORS = {
    floor = Color3.fromRGB(31, 39, 53),
    border = Color3.fromRGB(17, 25, 37),
    wall = Color3.fromRGB(47, 60, 77),
    metal = Color3.fromRGB(77, 92, 111),
    crates = Color3.fromRGB(86, 99, 112),
    glass = Color3.fromRGB(38, 73, 88),
    cyan = Color3.fromRGB(31, 213, 233),
    orange = Color3.fromRGB(255, 151, 56),
    white = Color3.fromRGB(215, 235, 246),
}

local previous = Workspace:FindFirstChild(MAP_NAME)
if previous then
    if previous:GetAttribute("GeneratedBy") ~= GENERATOR_ID then
        warn("[ArenaMap] Existing ArenaMap is not ours; leaving it untouched.")
        return
    end
    previous:Destroy()
end

local baseplate = Workspace:FindFirstChild("Baseplate")
if baseplate and baseplate:IsA("BasePart") and baseplate.Anchored then
    baseplate:Destroy()
end

local arena = Instance.new("Model")
arena.Name = MAP_NAME
arena:SetAttribute("GeneratedBy", GENERATOR_ID)
arena.Parent = Workspace

-- Align the arena with the existing spawn and dummy-shooting direction.
local spawnLocation = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
local origin = Vector3.zero
local facing = Vector3.new(0, 0, -1)
if spawnLocation then
    origin = Vector3.new(
        spawnLocation.Position.X,
        spawnLocation.Position.Y - spawnLocation.Size.Y / 2,
        spawnLocation.Position.Z
    )
    local look = spawnLocation.CFrame.LookVector
    local horizontal = Vector3.new(look.X, 0, look.Z)
    if horizontal.Magnitude > 0.01 then
        facing = horizontal.Unit
    end
end
local basis = CFrame.lookAt(origin, origin + facing)

local partCount = 0
local function block(name, size, x, y, z, color, material, options)
    options = options or {}
    local p = Instance.new("Part")
    p.Name = name
    p.Size = size
    p.Anchored = true
    p.CanCollide = options.collide ~= false
    p.CanTouch = false
    p.CanQuery = options.query ~= false
    p.Material = material or Enum.Material.SmoothPlastic
    p.Color = color
    p.CastShadow = options.shadow ~= false
    p.TopSurface = Enum.SurfaceType.Smooth
    p.BottomSurface = Enum.SurfaceType.Smooth
    p.CFrame = basis * CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(options.yaw or 0), 0)
    p.Parent = arena
    partCount += 1
    return p
end

local function decoration(name, size, x, y, z, color, material, options)
    options = options or {}
    options.collide = false
    options.query = false
    options.shadow = false
    return block(name, size, x, y, z, color, material, options)
end

local function addLamp(x, z, accent)
    block("LightPillar", Vector3.new(1.4, 12, 1.4), x, 6, z, COLORS.border, Enum.Material.Metal)
    local cap = decoration("LightCap", Vector3.new(1.9, 1.2, 1.9), x, 12.3, z, accent, Enum.Material.Neon)
    local light = Instance.new("PointLight")
    light.Color = accent
    light.Range = 20
    light.Brightness = 0.7
    light.Shadows = false
    light.Parent = cap
end

local function addCrate(x, z, height, accent, yaw)
    local y = height / 2
    local body = block("SupplyCrate", Vector3.new(6, height, 6), x, y, z, COLORS.crates, Enum.Material.Metal, { yaw = yaw or 0 })
    decoration("CrateTop", Vector3.new(6.15, 0.18, 6.15), x, height + 0.10, z, COLORS.border, Enum.Material.Metal, { yaw = yaw or 0 })
    decoration("CrateBand", Vector3.new(6.18, 0.20, 6.18), x, math.max(1.1, height * 0.55), z, accent, Enum.Material.Neon, { yaw = yaw or 0 })
    return body
end

local function addBarrier(x, z, yaw, accent)
    block("ConcreteCover", Vector3.new(10, 3.5, 2.0), x, 1.75, z, COLORS.metal, Enum.Material.Concrete, { yaw = yaw })
    decoration("CoverAccent", Vector3.new(10.2, 0.20, 2.1), x, 3.58, z, accent, Enum.Material.Neon, { yaw = yaw })
end

local function addContainer(x, z, yaw, accent)
    block("CargoContainer", Vector3.new(11, 7, 18), x, 3.5, z, COLORS.wall, Enum.Material.Metal, { yaw = yaw })
    decoration("ContainerRoof", Vector3.new(11.2, 0.25, 18.2), x, 7.12, z, COLORS.border, Enum.Material.Metal, { yaw = yaw })
    -- Bright cap helps identify side cover from far away.
    decoration("ContainerStripe", Vector3.new(11.3, 0.24, 18.3), x, 5.5, z, accent, Enum.Material.Neon, { yaw = yaw })
end

local function sign(text, x, y, z, yaw, accent)
    local panel = block("Sign_" .. text, Vector3.new(12, 3.2, 0.35), x, y, z, COLORS.border, Enum.Material.Metal,
        { yaw = yaw, collide = false, query = false })
    local gui = Instance.new("SurfaceGui")
    gui.Face = Enum.NormalId.Front
    gui.AlwaysOnTop = false
    gui.LightInfluence = 0
    gui.CanvasSize = Vector2.new(600, 160)
    gui.Parent = panel
    local label = Instance.new("TextLabel")
    label.Size = UDim2.fromScale(1, 1)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextScaled = true
    label.Font = Enum.Font.GothamBold
    label.TextColor3 = accent
    label.TextStrokeColor3 = COLORS.border
    label.TextStrokeTransparency = 0.20
    label.Parent = gui
end

local function addTower(x, z, accent, approachSign)
    -- A walkable deck with stairs. The approach is from the map center.
    local towardCenter = (z < 0) and 1 or -1
    for _, dx in ipairs({ -6.5, 6.5 }) do
        for _, dz in ipairs({ -6.5, 6.5 }) do
            block("TowerSupport", Vector3.new(1.5, 8.5, 1.5), x + dx, 4.25, z + dz,
                COLORS.border, Enum.Material.Metal)
        end
    end

    block("TowerDeck", Vector3.new(17, 1.0, 17), x, 8.5, z, COLORS.metal, Enum.Material.DiamondPlate)
    decoration("TowerDeckRim", Vector3.new(17.2, 0.16, 17.2), x, 9.09, z, accent, Enum.Material.Neon)
    block("TowerLeftRail", Vector3.new(0.6, 2.1, 16), x - 8, 10.1, z, COLORS.border, Enum.Material.Metal)
    block("TowerRightRail", Vector3.new(0.6, 2.1, 16), x + 8, 10.1, z, COLORS.border, Enum.Material.Metal)
    block("TowerBackRail", Vector3.new(16, 2.1, 0.6), x, 10.1, z - towardCenter * 8,
        COLORS.border, Enum.Material.Metal)
    for step = 1, 8 do
        local stepZ = z + towardCenter * (8 + (8 - step) * 3.0)
        local stepTop = step * 1.02
        block("TowerStair_" .. step, Vector3.new(6.4, 0.8, 3.4), x, stepTop - 0.4, stepZ,
            COLORS.metal, Enum.Material.DiamondPlate)
        decoration("StepGlow", Vector3.new(6.4, 0.08, 0.2), x, stepTop + 0.04,
            stepZ + towardCenter * 1.5, accent, Enum.Material.Neon)
    end
    -- Corner lights mark the entrances and do not block the stairs.
    decoration("TowerBadge", Vector3.new(5, 0.15, 2.5), x, 9.15, z, accent, Enum.Material.Neon)
    sign(approachSign, x, 11.7, z - towardCenter * 8.3, (z < 0) and 180 or 0, accent)
end

-- The 2-stud slab has its top at the spawn's original ground level (local y = 0).
block("ArenaFloor", Vector3.new(FLOOR_SIZE_X, 2, FLOOR_SIZE_Z), 0, -1, 0, COLORS.floor, Enum.Material.Slate)

-- Outer walls prevent leaving the combat zone.
block("WallWest", Vector3.new(2, WALL_HEIGHT, FLOOR_SIZE_Z), -69.5, WALL_HEIGHT / 2, 0,
    COLORS.wall, Enum.Material.Concrete)
block("WallEast", Vector3.new(2, WALL_HEIGHT, FLOOR_SIZE_Z), 69.5, WALL_HEIGHT / 2, 0,
    COLORS.wall, Enum.Material.Concrete)
block("WallNorth", Vector3.new(FLOOR_SIZE_X, WALL_HEIGHT, 2), 0, WALL_HEIGHT / 2, -59.5,
    COLORS.wall, Enum.Material.Concrete)
block("WallSouth", Vector3.new(FLOOR_SIZE_X, WALL_HEIGHT, 2), 0, WALL_HEIGHT / 2, 59.5,
    COLORS.wall, Enum.Material.Concrete)

-- ARENA_CONTAINMENT_V1
-- Invisible solid perimeter. Existing visible walls stay unchanged.

local function containment(name, size, x, y, z)
    local p = block(
        name, size, x, y, z,
        COLORS.wall,
        Enum.Material.SmoothPlastic,
        { collide = true, query = true, shadow = false }
    )
    p.Transparency = 1
    p.CanCollide = true
    p.CanQuery = true
    p.CanTouch = false
    return p
end

local HEIGHT = 140
local CENTER_Y = 55

-- Walls extend below the floor and above the sniper towers.
containment(
    "InvisibleWest",
    Vector3.new(4, HEIGHT, FLOOR_SIZE_Z + 10),
    -70.5, CENTER_Y, 0
)

containment(
    "InvisibleEast",
    Vector3.new(4, HEIGHT, FLOOR_SIZE_Z + 10),
    70.5, CENTER_Y, 0
)

containment(
    "InvisibleNorth",
    Vector3.new(FLOOR_SIZE_X + 10, HEIGHT, 4),
    0, CENTER_Y, -60.5
)

containment(
    "InvisibleSouth",
    Vector3.new(FLOOR_SIZE_X + 10, HEIGHT, 4),
    0, CENTER_Y, 60.5
)

-- Prevent jumping or flying over the outer boundary.
containment(
    "InvisibleCeiling",
    Vector3.new(FLOOR_SIZE_X + 10, 4, FLOOR_SIZE_Z + 10),
    0, 123, 0
)

-- Safety recovery for players who somehow leave the arena.
local Players = game:GetService("Players")

task.spawn(function()
    while arena.Parent == Workspace do
        task.wait(0.5)

        for _, player in Players:GetPlayers() do
            local character = player.Character
            local humanoid = character
                and character:FindFirstChildOfClass("Humanoid")
            local root = character
                and character:FindFirstChild("HumanoidRootPart")

            if humanoid and humanoid.Health > 0
                and root and root:IsA("BasePart") then

                local pos = basis:PointToObjectSpace(root.Position)

                local outside =
                    math.abs(pos.X) > FLOOR_SIZE_X / 2 + 4
                    or math.abs(pos.Z) > FLOOR_SIZE_Z / 2 + 4
                    or pos.Y < -25
                    or pos.Y > 130

                if outside then
                    character:PivotTo(basis * CFrame.new(0, 6, 0))
                    root.AssemblyLinearVelocity = Vector3.zero

                    warn("[ArenaMap] Player returned inside: "
                        .. player.Name)
                end
            end
        end
    end
end)

print("[ArenaMap] Containment ready: 4 walls + ceiling")
-- END ARENA_CONTAINMENT_V1

-- Arena trim and player orientation lines. All floor decorations are non-collidable.
for _, x in ipairs({ -62, 62 }) do
    decoration("SideLane", Vector3.new(0.25, 0.12, 108), x, 0.07, 0, COLORS.cyan, Enum.Material.Neon)
end
for _, z in ipairs({ -51, 51 }) do
    decoration("EndZone", Vector3.new(122, 0.12, 0.25), 0, 0.07, z, COLORS.orange, Enum.Material.Neon)
end
for _, x in ipairs({ -55, 55 }) do
    for _, z in ipairs({ -45, 45 }) do
        decoration("FloorWaypoint", Vector3.new(8, 0.12, 0.35), x, 0.07, z,
            ((x < 0) == (z < 0)) and COLORS.cyan or COLORS.orange, Enum.Material.Neon)
    end
end

-- Keep the existing center SpawnLocation, coin positions and dummies open:
-- reserved center approximately x=-28..28, z=-25..23.
decoration("SpawnRingNorth", Vector3.new(16, 0.1, 0.3), 0, 0.08, 10, COLORS.cyan, Enum.Material.Neon)
decoration("SpawnRingSouth", Vector3.new(16, 0.1, 0.3), 0, 0.08, -10, COLORS.cyan, Enum.Material.Neon)
decoration("SpawnRingWest", Vector3.new(0.3, 0.1, 20), -10, 0.08, 0, COLORS.cyan, Enum.Material.Neon)
decoration("SpawnRingEast", Vector3.new(0.3, 0.1, 20), 10, 0.08, 0, COLORS.cyan, Enum.Material.Neon)

-- Symmetrical cover pieces, set outside the existing coin/dummy lanes.
for _, x in ipairs({ -37, 37 }) do
    for _, z in ipairs({ -16, 16 }) do
        addCrate(x, z, 4.5, x < 0 and COLORS.cyan or COLORS.orange)
    end
end
for _, x in ipairs({ -34, 34 }) do
    for _, z in ipairs({ -34, 34 }) do
        addBarrier(x, z, (x * z > 0) and 28 or -28, x < 0 and COLORS.cyan or COLORS.orange)
    end
end
addContainer(-48, 9, 0, COLORS.cyan)
addContainer(48, -9, 0, COLORS.orange)
addCrate(-56, -3, 5.5, COLORS.cyan)
addCrate(56, 3, 5.5, COLORS.orange)
addCrate(-20, -39, 5, COLORS.orange)
addCrate(20, 39, 5, COLORS.cyan)

-- Two elevated sniper positions, reached by 8 low stairs each.
addTower(-48, -34, COLORS.cyan, "CYAN TOWER")
addTower(48, 34, COLORS.orange, "ORANGE TOWER")

for _, x in ipairs({ -65, 65 }) do
    for _, z in ipairs({ -48, 48 }) do
        addLamp(x, z, x < 0 and COLORS.cyan or COLORS.orange)
    end
end

-- Arena entrance signs (away from the original shooting range).
sign("NEON ARENA", 0, 10, -58.1, 180, COLORS.cyan)
sign("NEON ARENA", 0, 10, 58.1, 0, COLORS.orange)

print(("[ArenaMap] Ready: %d static parts, original SpawnLocation preserved."):format(partCount))
