-- Set ForceMap to "Neon", "Desert", or "Snow" to test a specific map.
local MapConfig = {
    Active = "Random",
    ForceMap = nil,
}

local Workspace = game:GetService("Workspace")
local MAP_NAME = "ArenaMap"
local GENERATOR_ID = "ChatGPT-ArenaMap-3"
local FLOOR_SIZE_X = 280
local FLOOR_SIZE_Z = 240
local HALF_X = FLOOR_SIZE_X / 2
local HALF_Z = FLOOR_SIZE_Z / 2
local WALL_BOTTOM = -15
local CEILING_Y = 125
local WALL_THICKNESS = 4

local previous = Workspace:FindFirstChild(MAP_NAME)
if previous then
    local owner = previous:GetAttribute("GeneratedBy")
    if owner == GENERATOR_ID then
        return
    end
    if owner ~= "ChatGPT-ArenaMap-2" and owner ~= "ChatGPT-NeonArena-1"
        and owner ~= "ChatGPT-MapVariants-1" then
        warn("[ArenaMap] Existing ArenaMap belongs to another generator.")
        return
    end
end

local maps = { "Neon", "Desert", "Snow" }
local active = MapConfig.ForceMap
if active == nil then
    active = MapConfig.Active
end

if not table.find(maps, active) then
    if MapConfig.ForceMap ~= nil then
        warn("[ArenaMap] Invalid ForceMap; choosing a random map.")
    elseif active ~= "Random" then
        warn("[ArenaMap] Invalid Active; choosing a random map.")
    end
    active = maps[Random.new():NextInteger(1, #maps)]
end

local arena = Instance.new("Model")
arena.Name = MAP_NAME
arena:SetAttribute("GeneratedBy", GENERATOR_ID)
arena:SetAttribute("MapType", active)

-- Align the arena with the existing spawn and dummy-shooting direction.
local spawnLocation
for _, object in Workspace:GetDescendants() do
    if object:IsA("SpawnLocation") and not object:GetAttribute("ArsenalLobbySpawn") then
        spawnLocation = object
        break
    end
end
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
    p.CFrame = basis * CFrame.new(x, y, z) * CFrame.Angles(options.pitch or 0, math.rad(options.yaw or 0), 0)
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

-- The collider's top connects the two specified walking surfaces.
-- Endpoints run along Z with the smaller coordinate first.
local function ramp(name, x, width, z1, y1, z2, y2, color, material)
    local run, rise = z2 - z1, y2 - y1
    local pitch = math.atan2(-rise, run)
    local halfThickness = 0.6
    return block(name, Vector3.new(width, 2 * halfThickness, math.sqrt(run * run + rise * rise)),
        x, (y1 + y2) / 2 - math.cos(pitch) * halfThickness,
        (z1 + z2) / 2 - math.sin(pitch) * halfThickness, color, material, { pitch = pitch })
end

local function deck(name, x, z, width, depth, height, color, material)
    return block(name, Vector3.new(width, 1.2, depth), x, height - 0.6, z, color, material)
end

-- Keep the deck ends open for ramps and provide waist-high cover along both edges.
local function rails(x, z, width, depth, height, color, material)
    for _, side in ipairs({ -1, 1 }) do
        block("DeckRail", Vector3.new(0.6, 2, depth), x + side * (width / 2 - 0.3),
            height + 1, z, color, material)
    end
end

-- Opposite entrances align with a clear indoor lane.
local function hall(name, x, z, width, depth, height, color, material)
    local doorWidth = 12
    local wing = (width - doorWidth) / 2
    for _, side in ipairs({ -1, 1 }) do
        block(name .. "Side", Vector3.new(1.5, height, depth),
            x + side * (width / 2 - 0.75), height / 2, z, color, material)
        for _, endSide in ipairs({ -1, 1 }) do
            block(name .. "Facade", Vector3.new(wing, height, 1.5),
                x + side * (doorWidth + wing) / 2, height / 2, z + endSide * (depth / 2 - 0.75),
                color, material)
        end
    end
    deck(name .. "Roof", x, z, width, depth, height, color, material)
end

local function perimeter(height, color)
    for _, side in ipairs({ -1, 1 }) do
        block("SideWall", Vector3.new(2, height, FLOOR_SIZE_Z), side * (HALF_X - 1), height / 2, 0,
            color, Enum.Material.Concrete)
        block("EndWall", Vector3.new(FLOOR_SIZE_X, height, 2), 0, height / 2, side * (HALF_Z - 1),
            color, Enum.Material.Concrete)
    end
end

if active == "Neon" then
    local WALL_HEIGHT = 15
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

    perimeter(WALL_HEIGHT, COLORS.wall)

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
    sign("NEON ARENA", 0, 10, -HALF_Z + 2.1, 180, COLORS.cyan)
    sign("NEON ARENA", 0, 10, HALF_Z - 2.1, 0, COLORS.orange)

    -- West control hall: ground floor, roof and upper firing deck.
    hall("ControlHall", -101, -40, 38, 34, 11, COLORS.wall, Enum.Material.Metal)
    addCrate(-89, -40, 5, COLORS.cyan)
    addCrate(-113, -46, 5, COLORS.cyan)
    ramp("ControlHallRamp", -101, 9, -23, 11, 9, 0, COLORS.metal, Enum.Material.DiamondPlate)
    rails(-101, -40, 38, 34, 11, COLORS.border, Enum.Material.Metal)
    ramp("UpperDeckRamp", -101, 9, -78, 22, -57, 11, COLORS.metal, Enum.Material.DiamondPlate)
    deck("UpperDeck", -101, -89, 26, 22, 22, COLORS.metal, Enum.Material.DiamondPlate)
    rails(-101, -89, 26, 22, 22, COLORS.border, Enum.Material.Metal)
    sign("CONTROL HALL", -101, 8, -22.8, 180, COLORS.cyan)

    -- East container yard and a through-route over the watch platform.
    for _, x in ipairs({ 87, 115 }) do
        for _, z in ipairs({ -84, -54, -24 }) do
            addContainer(x, z, 0, COLORS.orange)
        end
    end
    deck("YardWatchDeck", 101, 65, 24, 26, 16, COLORS.metal, Enum.Material.DiamondPlate)
    rails(101, 65, 24, 26, 16, COLORS.border, Enum.Material.Metal)
    for step = 1, 20 do
        local stepTop = step * 0.8
        block("YardWatchStair", Vector3.new(8, 1, 1.65), 101, stepTop - 0.5,
            20 + (step - 0.5) * 1.6, COLORS.metal, Enum.Material.DiamondPlate)
    end
    ramp("YardWatchSouthRamp", 101, 8, 78, 16, 110, 0, COLORS.metal, Enum.Material.DiamondPlate)
    for _, x in ipairs({ 91, 111 }) do
        block("YardWatchSupport", Vector3.new(1.8, 15, 1.8), x, 7.5, 65, COLORS.border, Enum.Material.Metal)
    end
    sign("CARGO YARD", 101, 8, -82, 0, COLORS.orange)

    for _, z in ipairs({ -87, 87 }) do
        for _, x in ipairs({ -40, 40 }) do
            addContainer(x, z, 90, x < 0 and COLORS.cyan or COLORS.orange)
        end
        addBarrier(-12, z - 10, 15, COLORS.cyan)
        addBarrier(12, z + 10, -15, COLORS.orange)
    end
    addContainer(-105, 57, 90, COLORS.cyan)
    addContainer(-99, 89, 0, COLORS.cyan)
    for _, x in ipairs({ -124, 124 }) do
        local accent = x < 0 and COLORS.cyan or COLORS.orange
        decoration("OuterLane", Vector3.new(0.25, 0.08, 186), x, 0.06, 0, accent, Enum.Material.Neon)
        for _, z in ipairs({ -100, 100 }) do
            block("OuterLightMast", Vector3.new(1.2, 8, 1.2), x, 4, z, COLORS.border, Enum.Material.Metal)
            decoration("OuterLightCap", Vector3.new(1.8, 0.55, 1.8), x, 8.2, z, accent, Enum.Material.Neon)
        end
    end
else
    local function detail(name, size, x, y, z, color, material, yaw)
        return block(name,size,x,y,z,color,material,{collide=false,query=false,shadow=false,yaw=yaw})
    end
    local function lamp(x,z,main,glow)
        block("LightMast",Vector3.new(1.2,10,1.2),x,5,z,main,Enum.Material.Metal)
        local p = detail("LightFixture",Vector3.new(2,0.8,2),x,10.4,z,glow,Enum.Material.Neon)
        local l=Instance.new("PointLight")
        l.Brightness=0.8;l.Range=24;l.Color=glow;l.Shadows=false;l.Parent=p
    end
    local function sign(label,x,y,z,color,yaw)
        local p=block("Sign_"..label,Vector3.new(18,4,0.4),x,y,z,color,Enum.Material.Metal,{collide=false,query=false,yaw=yaw})
        local g=Instance.new("SurfaceGui")
        g.Face=Enum.NormalId.Front;g.CanvasSize=Vector2.new(700,170);g.Parent=p
        local t=Instance.new("TextLabel")
        t.Size=UDim2.fromScale(1,1);t.BackgroundTransparency=1;t.Text=label
        t.TextScaled=true;t.Font=Enum.Font.GothamBlack;t.TextColor3=Color3.fromRGB(245,245,245)
        t.TextStrokeTransparency=0.3;t.Parent=g
    end

    local desert = active == "Desert"
    local C = if desert then {
        ground=Color3.fromRGB(202,156,94),
        side=Color3.fromRGB(139,87,59),
        dark=Color3.fromRGB(93,58,51),
        trim=Color3.fromRGB(239,188,99),
        accent=Color3.fromRGB(50,198,199),
        metal=Color3.fromRGB(92,89,86),
    } else {
        ground=Color3.fromRGB(193,216,229),
        side=Color3.fromRGB(69,94,123),
        dark=Color3.fromRGB(29,47,75),
        trim=Color3.fromRGB(236,247,254),
        accent=Color3.fromRGB(93,217,248),
        metal=Color3.fromRGB(98,124,145),
    }

    block("Floor",Vector3.new(FLOOR_SIZE_X,2,FLOOR_SIZE_Z),0,-1,0,C.ground,if desert then Enum.Material.Sand else Enum.Material.Ice)
    perimeter(18, C.side)

    -- Keep central spawn, ten coins and all three training dummies unobstructed.
    -- Existing reserved gameplay space: x=-28..28, z=-25..23.
    if desert then
        -- Dust Canyon: sandstone outcrops and staggered close-range cover.
        -- Distinct flanking lanes at either side with center kept open.
        for _, x in ipairs({-55,55}) do
            for _, z in ipairs({-38,-12,14,40}) do
                local h = (math.abs(z)==38) and 11 or 7
                block("CanyonRock",Vector3.new(11,h,12),x,h/2,z,C.side,Enum.Material.Slate,{yaw=22})
                detail("RockTop",Vector3.new(11.5,0.4,12.5),x,h+0.3,z,C.trim,Enum.Material.Sandstone,22)
            end
        end
        for _, x in ipairs({-37,37}) do
            for _, z in ipairs({-16,16}) do
                block("SandbagCover",Vector3.new(8,4,3),x,2,z,C.dark,Enum.Material.Sandstone,{yaw=(x*z>0) and 30 or -30})
                detail("SandbagHighlight",Vector3.new(8.2,0.4,3.2),x,4.1,z,C.trim,Enum.Material.Sandstone)
            end
        end
        -- Two side ruins: accessible stairs and raised platforms.
        for _, x in ipairs({-43,43}) do
            local z = x < 0 and -39 or 39
            block("TempleDeck",Vector3.new(18,1.5,15),x,7.25,z,C.dark,Enum.Material.Sandstone)
            for _, dx in ipairs({-7,7}) do
                for _, dz in ipairs({-5,5}) do
                    block("TempleColumn",Vector3.new(2,7,2),x+dx,3.5,z+dz,C.side,Enum.Material.Sandstone)
                end
            end
            local dir = z<0 and 1 or -1
            for i=1,7 do
                block("TempleStep",Vector3.new(6,1,i==7 and 5 or 3.35),x,i-0.5,z+dir*(7+(7-i)*3.2),C.trim,Enum.Material.Sandstone)
            end
            block("TempleParapet",Vector3.new(18,2.5,1),x,9.25,z-dir*7,C.side,Enum.Material.Sandstone)
        end
        for _, x in ipairs({-20,20}) do
            for _, z in ipairs({-43,43}) do
                block("CollapsedBlock",Vector3.new(10,3,4),x,1.5,z,C.side,Enum.Material.Sandstone,{yaw=35})
            end
        end
        for _, x in ipairs({-62,62}) do for _, z in ipairs({-48,48}) do lamp(x,z,C.dark,C.trim) end end
        detail("CenterMarker",Vector3.new(16,0.12,0.35),0,0.08,10,C.accent,Enum.Material.Neon)
        sign("DUST CANYON",0,11,-HALF_Z + 2.1,C.dark,180)
        sign("DUST CANYON",0,11,HALF_Z - 2.1,C.dark,0)

        -- Two canyon crossings. The ground lanes continue below the bridges.
        for _, x in ipairs({ -102, 102 }) do
            for _, z in ipairs({ -43, 43 }) do
                block("MesaBase", Vector3.new(31, 7, 32), x, 3.5, z, C.side, Enum.Material.Sandstone)
                block("MesaShelf", Vector3.new(24, 7, 28), x, 10.5, z, C.dark, Enum.Material.Sandstone)
                rails(x, z, 24, 28, 14, C.side, Enum.Material.Sandstone)
                for _, side in ipairs({ -1, 1 }) do
                    block("MesaCover", Vector3.new(4, 4, 6), x + side * 7, 16, z,
                        C.side, Enum.Material.Slate, { yaw = 14 * side })
                end
            end
            deck("CanyonBridge", x, 0, 10, 58, 14, C.metal, Enum.Material.WoodPlanks)
            rails(x, 0, 10, 58, 14, C.dark, Enum.Material.Wood)
            ramp("NorthMesaRamp", x, 9, -90, 0, -57, 14, C.trim, Enum.Material.Sandstone)
            ramp("SouthMesaRamp", x, 9, 57, 14, 90, 0, C.trim, Enum.Material.Sandstone)
            for _, z in ipairs({ -94, 0, 94 }) do
                block("FlankBoulder", Vector3.new(8, 6, 11), x + (x < 0 and -24 or 24), 3, z,
                    C.side, Enum.Material.Slate, { yaw = 18 })
            end
        end

        -- Roofless ruins form village rooms with two open approaches.
        for _, z in ipairs({ -88, 88 }) do
            for _, x in ipairs({ -43, 43 }) do
                for _, side in ipairs({ -1, 1 }) do
                    block("VillageSide", Vector3.new(2, 7, 19), x + side * 10, 3.5, z,
                        C.side, Enum.Material.Sandstone)
                    block("BrokenFacade", Vector3.new(5, 6, 2), x + side * 8, 3, z + side * 9,
                        C.trim, Enum.Material.Sandstone)
                end
                block("VillageCover", Vector3.new(6, 4.5, 4), x + 4, 2.25, z + 2, C.dark, Enum.Material.Sandstone)
            end
            block("DryWashCover", Vector3.new(10, 5, 6), z > 0 and -12 or 12, 2.5, z + 10,
                C.side, Enum.Material.Slate, { yaw = 25 })
        end
    else
        -- Frost Depot: industrial cover, icy perimeter and elevated catwalks.
        for _, x in ipairs({-44,44}) do
            for _, z in ipairs({-36,36}) do
                block("ResearchBunker",Vector3.new(17,8,14),x,4,z,C.dark,Enum.Material.Metal)
                detail("BunkerRoofTrim",Vector3.new(17.3,0.28,14.3),x,8.18,z,C.accent,Enum.Material.Neon)
                detail("BunkerDoor",Vector3.new(5,5,0.2),x,2.7,z+(z<0 and 7.15 or -7.15),C.metal,Enum.Material.Metal)
            end
        end
        for _, x in ipairs({-36,36}) do
            for _, z in ipairs({-10,14}) do
                block("ColdStorage",Vector3.new(7,5,7),x,2.5,z,C.metal,Enum.Material.Metal)
                detail("ColdStorageBand",Vector3.new(7.25,0.3,7.25),x,4.2,z,C.accent,Enum.Material.Neon)
            end
        end
        -- Two continuous catwalk lanes, outside the coin/dummy center.
        for _, x in ipairs({-57,57}) do
            block("Catwalk",Vector3.new(8,1.2,52),x,7.2,0,C.metal,Enum.Material.DiamondPlate)
            block("OuterRail",Vector3.new(0.7,2,52),x+(x<0 and -3.8 or 3.8),8.7,0,C.dark,Enum.Material.Metal)
            for _, z in ipairs({-23,23}) do
                block("CatwalkSupport",Vector3.new(1.5,7,1.5),x,3.5,z,C.dark,Enum.Material.Metal)
            end
            for _, zDir in ipairs({-1,1}) do
                for i=1,7 do
                    local z=zDir*(26+(7-i)*3)
                    block("CatwalkStair",Vector3.new(7,1,3.5),x,i-0.5,z,C.metal,Enum.Material.DiamondPlate)
                end
            end
            for _, z in ipairs({ -25, 25 }) do
                deck("BunkerRoofLink", x * 50.5 / 57, z, 14, 8.3, 7.8, C.metal, Enum.Material.DiamondPlate)
            end
            detail("CatwalkLight",Vector3.new(0.25,0.16,48),x,7.88,0,C.accent,Enum.Material.Neon)
        end
        for _, x in ipairs({-18,18}) do
            for _, z in ipairs({-42,42}) do
                block("IceCover",Vector3.new(10,3,4),x,1.5,z,C.trim,Enum.Material.Glacier,{yaw=(x*z>0) and 25 or -25})
            end
        end
        for _, x in ipairs({-64,64}) do for _, z in ipairs({-47,47}) do lamp(x,z,C.dark,C.accent) end end
        detail("HelipadLineX",Vector3.new(17,0.12,0.4),0,0.08,10,C.accent,Enum.Material.Neon)
        sign("FROST DEPOT",0,11,-HALF_Z + 2.1,C.dark,180)
        sign("FROST DEPOT",0,11,HALF_Z - 2.1,C.dark,0)

        -- Hangar and research hall each have two ground-level entrances.
        hall("Hangar", -101, -45, 46, 38, 14, C.metal, Enum.Material.Metal)
        hall("ResearchLab", 101, 45, 40, 42, 11, C.dark, Enum.Material.Metal)
        rails(-101, -45, 46, 38, 14, C.dark, Enum.Material.Metal)
        rails(101, 45, 40, 42, 11, C.metal, Enum.Material.Metal)
        ramp("HangarRoofRamp", -101, 9, -26, 14, 8, 0, C.metal, Enum.Material.DiamondPlate)
        ramp("LabRoofRamp", 101, 9, 66, 11, 94, 0, C.metal, Enum.Material.DiamondPlate)
        sign("HANGAR", -101, 10, -25.8, C.dark, 180)
        sign("RESEARCH LAB", 101, 8, 23.8, C.dark, 0)
        for _, side in ipairs({ -1, 1 }) do
            block("HangarEquipment", Vector3.new(7, 6, 11),
                -101 + side * 13, 3, -45 + side * 8, C.dark, Enum.Material.Metal)
            block("LabPartition", Vector3.new(7, 7, 2),
                101 + side * 12, 3.5, 45 + side * 5, C.metal, Enum.Material.Metal)
        end

        -- An elevated connector reaches the tower, with a second way down to the north.
        deck("WatchTower", 101, -51, 22, 22, 22, C.metal, Enum.Material.DiamondPlate)
        rails(101, -51, 22, 22, 22, C.dark, Enum.Material.Metal)
        ramp("ResearchSkywalk", 101, 9, -40, 22, 24, 11, C.metal, Enum.Material.DiamondPlate)
        ramp("WatchTowerRamp", 101, 9, -113, 0, -62, 22, C.metal, Enum.Material.DiamondPlate)
        for _, x in ipairs({ 93, 109 }) do
            block("WatchTowerSupport", Vector3.new(2, 21, 2), x, 10.5, -51, C.dark, Enum.Material.Metal)
        end

        for _, z in ipairs({ 41, 72, 100 }) do
            for _, x in ipairs({ -113, -87 }) do
                block("SupplyContainer", Vector3.new(10, 7, 17), x, 3.5, z, C.side, Enum.Material.Metal)
                detail("SupplyMarker", Vector3.new(10, 0.1, 1), x, 7.08, z, C.accent, Enum.Material.Neon)
            end
        end
        for _, z in ipairs({ -89, 89 }) do
            for _, x in ipairs({ -46, -22, 22, 46 }) do
                block("IceBank", Vector3.new(13, 4, 8), x, 2, z + x / 7, C.trim,
                    Enum.Material.Glacier, { yaw = x > 0 and 24 or -24 })
                detail("SnowDrift", Vector3.new(16, 0.18, 11), x, 0.12, z + x / 7,
                    Color3.fromRGB(236, 247, 254), Enum.Material.Snow)
            end
        end
    end
end

-- Walls overlap at the corners and reach the top of the ceiling.
local function containment(name, size, x, y, z)
    local p = block(name, size, x, y, z, Color3.new(), Enum.Material.SmoothPlastic, { shadow = false })
    p.Transparency = 1
end

local wallTop = CEILING_Y + WALL_THICKNESS
local wallHeight = wallTop - WALL_BOTTOM
local wallY = (wallTop + WALL_BOTTOM) / 2
local shellX = FLOOR_SIZE_X + 2 * WALL_THICKNESS
local shellZ = FLOOR_SIZE_Z + 2 * WALL_THICKNESS
for _, side in ipairs({ -1, 1 }) do
    containment(side < 0 and "InvisibleWest" or "InvisibleEast",
        Vector3.new(WALL_THICKNESS, wallHeight, shellZ), side * (HALF_X + WALL_THICKNESS / 2), wallY, 0)
    containment(side < 0 and "InvisibleNorth" or "InvisibleSouth",
        Vector3.new(shellX, wallHeight, WALL_THICKNESS), 0, wallY, side * (HALF_Z + WALL_THICKNESS / 2))
end
containment("InvisibleCeiling", Vector3.new(shellX, WALL_THICKNESS, shellZ),
    0, CEILING_Y + WALL_THICKNESS / 2, 0)

-- Publish only after the selected geometry and containment are complete.
local baseplate = Workspace:FindFirstChild("Baseplate")
if previous then
    previous:Destroy()
end
if baseplate and baseplate:IsA("BasePart") and baseplate.Anchored then
    baseplate:Destroy()
end
-- The existing SpawnLocation can still be solid above the generated floor.
local combatSurface = basis
if spawnLocation and spawnLocation.CanCollide then
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = { spawnLocation }
    local offset = Vector3.yAxis * (spawnLocation.Size.Magnitude + 1)
    local hit = Workspace:Raycast(spawnLocation.Position + offset, -offset * 2, params)
    if hit and hit.Position.Y > origin.Y then
        combatSurface += Vector3.yAxis * (hit.Position.Y - origin.Y)
    end
end
arena:SetAttribute("CombatSpawnSurface", combatSurface)
arena:SetAttribute("CombatSpawn", basis * CFrame.new(0, 5, 0))
arena.Parent = Workspace
Workspace:SetAttribute("CombatMapName", ({ Neon = "Neon Arena", Desert = "Dust Canyon", Snow = "Frost Depot" })[active])

-- Safety recovery for players who somehow leave the arena.
local Players = game:GetService("Players")

task.spawn(function()
    while arena.Parent == Workspace do
        task.wait(0.5)
        if arena.Parent ~= Workspace then
            break
        end

        for _, player in Players:GetPlayers() do
            local character = player.Character
            local humanoid = character
                and character:FindFirstChildOfClass("Humanoid")
            local root = character
                and character:FindFirstChild("HumanoidRootPart")

            if player:GetAttribute("MatchState") == "Playing" and humanoid and humanoid.Health > 0
                and root and root:IsA("BasePart") then

                local pos = basis:PointToObjectSpace(root.Position)

                local outside =
                    math.abs(pos.X) > HALF_X + WALL_THICKNESS
                    or math.abs(pos.Z) > HALF_Z + WALL_THICKNESS
                    or pos.Y < WALL_BOTTOM - 10
                    or pos.Y > wallTop + 1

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

print(("[ArenaMap] Ready: %s (%d parts)"):format(active, partCount))
