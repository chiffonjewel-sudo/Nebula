--[[
    NEBULA SCRIPTS
    Made by Chiffon
    Version 2.0 (ImGui edition)

    Immediate-mode GUI: the whole interface is drawn
    every frame through a self-contained ImGui-style
    layer (part 2) that pools Roblox GuiObjects behind
    an ImGui-like API (Begin/Button/Text/...).
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiSvc = game:GetService("GuiService")
local StatsService = game:GetService("Stats")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

--========================================
-- CONFIG
--========================================

-- Palette lifted from the Nebula_ImGui_Demo reference
-- (main.cpp): near-black canvas, #8828F0 frame purple,
-- glass sidebar, two-tone breadcrumb, hero-card accents.
local Config = {
    Version = "2.0",

    -- canvas + surfaces
    Background = Color3.fromRGB(0, 0, 0),        -- pure black canvas
    Sidebar = Color3.fromRGB(12, 6, 23),         -- #0C0617 glass rail
    Panel = Color3.fromRGB(18, 7, 32),           -- #120720 buttons/chrome
    CardGlass = Color3.fromRGB(46, 18, 80),      -- #2E1250 see-through card purple

    -- brand
    Purple = Color3.fromRGB(180, 55, 255),       -- #B437FF accent
    LightPurple = Color3.fromRGB(211, 139, 255), -- #D38BFF bright

    Text = Color3.fromRGB(245, 239, 255),        -- #F5EFFF
    Muted = Color3.fromRGB(163, 137, 198),       -- #A389C6

    Red = Color3.fromRGB(255, 85, 100),

    -- demo frame / chrome
    StrokePurple = Color3.fromRGB(136, 42, 240), -- #8828F0 border
    GlowPurple = Color3.fromRGB(164, 50, 255),   -- #A432FF halo
    FrameEdge = Color3.fromRGB(118, 30, 225),    -- #761EE1 inset frame line
    FrameRim = Color3.fromRGB(90, 25, 170),      -- #5A19AA inset rim glow
    RailEdge = Color3.fromRGB(135, 45, 230),     -- glowing rail line
    RailPanel = Color3.fromRGB(115, 38, 195),    -- rail border

    -- sidebar tiles
    TileIdle = Color3.fromRGB(18, 8, 31),        -- #12081F
    TileActive = Color3.fromRGB(48, 13, 75),     -- #300D4B
    TileActiveEdge = Color3.fromRGB(140, 50, 235), -- #8C32EB
    IconIdle = Color3.fromRGB(192, 119, 245),    -- #C077F5
    IconActive = Color3.fromRGB(235, 194, 255),  -- #EBC2FF

    -- brand star button
    StarFill = Color3.fromRGB(82, 12, 150),      -- #520C96
    StarEdge = Color3.fromRGB(201, 119, 255),    -- #C977FF

    -- top bar
    Slash = Color3.fromRGB(174, 100, 255),       -- #AE64FF
    PageName = Color3.fromRGB(191, 160, 222),    -- #BFA0DE
    Clock = Color3.fromRGB(195, 169, 222),       -- #C3A9DE
    CloseFill = Color3.fromRGB(17, 7, 28),       -- #11071C
    CloseIcon = Color3.fromRGB(211, 139, 255),   -- #D38BFF

    -- hero card
    Accent = Color3.fromRGB(201, 110, 255),      -- left edge line
    HeroLabel = Color3.fromRGB(193, 93, 255),    -- NEBULA SCRIPTS
    HeroNebula = Color3.fromRGB(190, 72, 255),   -- "Nebula."
    Tagline = Color3.fromRGB(166, 145, 204),     -- #A691CC
    Credit = Color3.fromRGB(218, 194, 239),      -- #DAC2EF
    Tick = Color3.fromRGB(175, 55, 255),         -- credit tick
    Ring = Color3.fromRGB(190, 75, 255),         -- #BE4BFF ring
}

--========================================
-- EDIT UPDATES HERE
--========================================

local NebulaUpdates = {
    {
        Title = "Nebula v1.5 Released",
        Date = "December 4, 2026",
        Description = "New graphical sidebar icons."
    },

    {
        Title = "Nebula v1.4 Released",
        Date = "December 4, 2026",
        Description = "Updated icons and improved interface."
    },

    {
        Title = "Nebula v1.3 Released",
        Date = "December 4, 2026",
        Description = "Improved interface layout and spacing."
    },

    {
        Title = "Nebula v1.2 Released",
        Date = "December 4, 2026",
        Description = "Added the Danger Zone and Self Destruct."
    },
}

--========================================
-- SCREEN GUI + TOP-LEVEL STATE
--========================================

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "NebulaScripts"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 999

-- Pin the stacking mode every z value in this file was
-- written for: siblings compete inside their own window
-- and shells stack by their own ZIndex (launcher 1, menu
-- 2, modal 3). If this ever ran as Global, list widgets
-- would escape their shell and paint over dialog cards.
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = PlayerGui

-- Executing the script twice in one session stacks a second
-- full copy on top of the first (two menus, two input
-- loops, two wheel handlers): say so loudly instead of
-- glitching silently. One execution per session.
do
    local copies = 0
    for _, child in ipairs(PlayerGui:GetChildren()) do
        if child.Name == "NebulaScripts" then
            copies = copies + 1
        end
    end
    if copies > 1 then
        print("[nebula] WARNING: " .. copies .. " Nebula instances"
            .. " are running -- execute the script only ONCE"
            .. " per session (rejoin for a clean slate)")
    end
end

local Destroyed = false
local IsOpen = false
local Animating = false

-- The self-destruct confirm box is up (drawn as a modal
-- window by the frame loop; closing the menu clears it).
local ModalOpen = false

-- The server-info dialog is up (job id of the server it
-- shows; shared with part3 so drag/wheel/ESC obey it).
local ServerInfoId = nil

-- 0 = fully washed out, 1 = fully shown. The open/close
-- morph tweens this; the Im layer reads it every frame
-- to fade widget transparencies (colors never change).
local FadeValue = Instance.new("NumberValue")
FadeValue.Value = 0

-- Declared with the top-level state flags (NOT down in the
-- dragging section) so the open/close morph can see it: a
-- morph owns Window.Position and must end any active drag
-- before it runs.
local Dragging = false

-- Shell instances: created by the FIRST ImGui frame (the
-- sync frames at the bottom of the script) and aliased
-- here so the morph, the drag system and the camera code
-- can reference them. Assigned before anything can run.
local Window = nil
local Shell = nil       -- pooled window shell: owns visibility
local Main = nil
local Header = nil
local Sidebar = nil
local Content = nil
local Scale = nil
local Launcher = nil

local Connections = {}

local function Connect(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(Connections, connection)
    return connection
end

--========================================
-- HELPERS
--========================================

local function Corner(object, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius or 10)
    c.Parent = object
    return c
end

--========================================
-- DRAWN GRAPHICAL ICONS
-- No letters, Unicode or diamond placeholders.
-- The canvas is pooled per parent + key and its colors
-- are re-applied on every call, so the immediate-mode
-- sidebar can flip icons white when their page is active
-- without ever creating a second copy.
--========================================

local IconPool = {}
local IconBuilt = {}

local function IconCanvas(parent, key)
    local bag = IconPool[parent]
    if not bag then
        bag = {}
        IconPool[parent] = bag
    end

    local canvas = bag[key]
    if not canvas then
        canvas = Instance.new("Frame")
        canvas.Name = "GraphicalIcon"
        canvas.Size = UDim2.fromOffset(24, 24)
        canvas.AnchorPoint = Vector2.new(0.5, 0.5)
        canvas.Position = UDim2.fromScale(0.5, 0.5)
        canvas.BackgroundTransparency = 1
        canvas.Parent = parent
        bag[key] = canvas
    end

    return canvas
end

local function Line(parent, x, y, width, height, rotation, color, thickness)
    local line = Instance.new("Frame")
    line.AnchorPoint = Vector2.new(0.5, 0.5)
    line.Position = UDim2.fromScale(x, y)
    line.Size = UDim2.fromOffset(width, height)
    line.Rotation = rotation or 0
    line.BackgroundColor3 = color or Config.LightPurple
    line.BorderSizePixel = 0
    line.Parent = parent
    Corner(line, thickness or 2)
    return line
end

local function OutlineCircle(parent, x, y, size, color, thickness)
    local circle = Instance.new("Frame")
    circle.AnchorPoint = Vector2.new(0.5, 0.5)
    circle.Position = UDim2.fromScale(x, y)
    circle.Size = UDim2.fromOffset(size, size)
    circle.BackgroundTransparency = 1
    circle.BorderSizePixel = 0
    circle.Parent = parent

    local s = Instance.new("UIStroke")
    s.Color = color or Config.LightPurple
    s.Thickness = thickness or 1.8
    s.Parent = circle

    Corner(circle, size)
    return circle
end

local function DrawIcon(parent, iconName, color, key)
    color = color or Config.LightPurple

    local canvas = IconCanvas(parent, key or iconName)

    -- shapes are built exactly once; every later call only
    -- re-tints them (active nav items draw white)
    local built = IconBuilt[canvas]
    IconBuilt[canvas] = true

    if not built then
    if iconName == "Home" then

        -- House roof
        Line(canvas, 0.5, 0.24, 12, 2, -45, color)
        Line(canvas, 0.5, 0.24, 12, 2, 45, color)

        -- House walls
        Line(canvas, 0.30, 0.55, 2, 11, 0, color)
        Line(canvas, 0.70, 0.55, 2, 11, 0, color)
        Line(canvas, 0.5, 0.85, 11, 2, 0, color)

        -- Door
        Line(canvas, 0.5, 0.70, 4, 7, 0, color)

    elseif iconName == "Features" then

        -- Terminal prompt ">_" (drawn from the same line
        -- primitives, no text glyph): two arms meeting at a
        -- tip on the right, underscore below
        Line(canvas, 0.49, 0.38, 10, 2, 35, color, 2)
        Line(canvas, 0.49, 0.62, 10, 2, -35, color, 2)
        Line(canvas, 0.50, 0.85, 10, 2, 0, color, 2)

    elseif iconName == "Updates" then

        -- Bell outline
        Line(canvas, 0.5, 0.22, 2, 4, 0, color)
        Line(canvas, 0.5, 0.18, 5, 5, 0, color)
        Line(canvas, 0.5, 0.75, 15, 2, 0, color)

        Line(canvas, 0.29, 0.48, 2, 12, 0, color)
        Line(canvas, 0.71, 0.48, 2, 12, 0, color)

        -- Bell bottom
        Line(canvas, 0.5, 0.85, 6, 2, 0, color)
        OutlineCircle(canvas, 0.5, 0.93, 3, color, 1)

    elseif iconName == "Tools" then

        -- Wrench handle
        Line(canvas, 0.5, 0.53, 15, 3, -45, color, 2)

        -- Wrench head
        OutlineCircle(canvas, 0.75, 0.25, 8, color, 2)

        -- Wrench end
        OutlineCircle(canvas, 0.27, 0.74, 5, color, 1.8)

    elseif iconName == "Settings" then

        -- Gear outline
        OutlineCircle(canvas, 0.5, 0.5, 13, color, 2)
        OutlineCircle(canvas, 0.5, 0.5, 5, color, 1.8)

        -- Gear teeth
        for i = 0, 7 do
            local angle = math.rad(i * 45)
            local x = 0.5 + math.cos(angle) * 0.43
            local y = 0.5 + math.sin(angle) * 0.43

            Line(canvas, x, y, 5, 3, i * 45, color)
        end

    elseif iconName == "Perf" then

        -- Activity pulse: flat, peak, valley, flat (the
        -- heartbeat monitor glyph)
        Line(canvas, 0.8333, 0.5, 5, 2, 0, color, 2)
        Line(canvas, 0.6875, 0.6875, 9.5, 2, 108.43, color, 2)
        Line(canvas, 0.5, 0.5, 19, 2, -108.43, color, 2)
        Line(canvas, 0.3125, 0.3125, 9.5, 2, 108.43, color, 2)
        Line(canvas, 0.1667, 0.5, 5, 2, 0, color, 2)

    elseif iconName == "Ping" then

        -- Signal bars: connection strength, ascending
        Line(canvas, 0.26, 0.667, 3, 6, 0, color)
        Line(canvas, 0.42, 0.583, 3, 10, 0, color)
        Line(canvas, 0.58, 0.5, 3, 14, 0, color)
        Line(canvas, 0.74, 0.417, 3, 18, 0, color)

    elseif iconName == "Players" then

        -- Person: head + shoulders capsule
        OutlineCircle(canvas, 0.5, 0.34, 8, color, 1.8)
        Line(canvas, 0.5, 0.76, 14, 7, 0, color, 3.5)

    elseif iconName == "Status" then

        -- Check inside a circle
        OutlineCircle(canvas, 0.5, 0.5, 15, color, 1.8)
        Line(canvas, 0.41, 0.57, 4.5, 2, 45, color, 2)
        Line(canvas, 0.55, 0.50, 8, 2, -53, color, 2)

    elseif iconName == "Server" then

        -- Server rack: outline box, divider, two status LEDs
        Line(canvas, 0.5, 0.17, 18, 2, 0, color, 2)
        Line(canvas, 0.5, 0.83, 18, 2, 0, color, 2)
        Line(canvas, 0.167, 0.5, 2, 14, 0, color, 2)
        Line(canvas, 0.833, 0.5, 2, 14, 0, color, 2)
        Line(canvas, 0.5, 0.5, 14, 2, 0, color, 2)
        Line(canvas, 0.30, 0.335, 3, 3, 0, color, 2)
        Line(canvas, 0.30, 0.665, 3, 3, 0, color, 2)

    elseif iconName == "Nameplates" then

        -- Nameplate: a rounded outline plate with a name line
        -- and a handle line inside -- the thing the menu this
        -- button opens customises
        Line(canvas, 0.5, 0.30, 16, 2, 0, color, 2)
        Line(canvas, 0.5, 0.72, 16, 2, 0, color, 2)
        Line(canvas, 0.21, 0.51, 2, 10, 0, color, 2)
        Line(canvas, 0.79, 0.51, 2, 10, 0, color, 2)
        Line(canvas, 0.56, 0.44, 8, 2, 0, color, 2)
        Line(canvas, 0.45, 0.60, 6, 2, 0, color, 2)
    end
    end

    -- re-tint for the current state (active = white)
    for _, object in ipairs(canvas:GetDescendants()) do
        if object:IsA("UIStroke") then
            object.Color = color
        elseif object:IsA("Frame") then
            object.BackgroundColor3 = color
        end
    end

    return canvas
end

--========================================
-- LIVE STATS STATE (PING / FPS)
-- The stats loop only writes these variables; the
-- launcher is drawn from them every frame by ImGui.
--========================================

local GoodColor = Color3.fromRGB(85, 255, 140)
local WarnColor = Color3.fromRGB(255, 200, 80)
local BadColor = Color3.fromRGB(255, 85, 100)

local PingText = "- MS"
local PingColor = Config.Muted
-- 0-100 signal score derived from the same ping reading,
-- used for the quality tag on the Server page
local PingQuality = 0
local FpsText = "- FPS"
local FpsColor = Config.Muted

local FrameCount = 0

Connect(RunService.Heartbeat, function()
    FrameCount = FrameCount + 1
end)

local function ReadPing()
    local ok, value = pcall(function()
        return StatsService.Network.ServerStatsItem["Data Ping"]:GetValue()
    end)

    if ok and type(value) == "number" then
        return math.floor(value + 0.5)
    end

    return nil
end

task.spawn(function()
    local lastTick = os.clock()

    while not Destroyed do
        task.wait(0.5)

        if Destroyed then break end

        local now = os.clock()
        local fps = math.floor(
            FrameCount / math.max(now - lastTick, 0.01) + 0.5
        )
        lastTick = now
        FrameCount = 0

        local ping = ReadPing()

        if ping then
            PingText = ping .. " MS"
            PingColor =
                ping < 60 and GoodColor
                or ping < 130 and WarnColor
                or BadColor
            PingQuality = math.clamp(
                math.floor(
                    (1 - math.min(ping, 300) / 300)
                        * 100 + 0.5),
                0, 100)
        else
            PingText = "- MS"
            PingQuality = 0
        end

        FpsText = fps .. " FPS"
        FpsColor =
            fps >= 55 and GoodColor
            or fps >= 30 and WarnColor
            or BadColor
    end
end)

local ClockText = ""
task.spawn(function()
    while ScreenGui.Parent and not Destroyed do
        -- Device-local time in 12-hour AM/PM: FormatLocalTime
        -- formats the instant in the machine's own timezone
        -- (the country you're in); bare os.date can come back
        -- UTC depending on context. Fallback: manual 12-hour
        -- conversion from the local time table.
        local ok, text = pcall(function()
            return DateTime.now():FormatLocalTime("hh:mm a", "en-us")
        end)

        if ok and type(text) == "string" and text ~= "" then
            ClockText = text
        else
            local t = os.date("*t")
            local h12 = t.hour % 12
            if h12 == 0 then h12 = 12 end
            ClockText = string.format(
                "%02d:%02d %s",
                h12, t.min,
                t.hour < 12 and "AM" or "PM")
        end

        task.wait(1)
    end
end)

--========================================
-- SERVER REGION (metric cell)
-- game.ServerRegion is the official source but it is
-- server-only: Roblox's own docs confirm clients read ""
-- (and no client API exposes the server's IP), so we
-- resolve in two steps — official airport code when the
-- engine provides it, otherwise a location estimate of
-- this connection. Roblox matchmaking places players on
-- servers in their own region, so the local region matches
-- the server's region for the vast majority of sessions.
--========================================

local ServerLabel = "LOADING..."

-- IATA airport code -> region label (official path)
local AirportRegion = {
    -- North America: east / central / west
    IAD = "NA EAST", EWR = "NA EAST", JFK = "NA EAST",
    LGA = "NA EAST", BOS = "NA EAST", PHL = "NA EAST",
    DCA = "NA EAST", ATL = "NA EAST", MIA = "NA EAST",
    MCO = "NA EAST", YYZ = "NA EAST", YUL = "NA EAST",
    ORD = "NA CENTRAL", DFW = "NA CENTRAL",
    IAH = "NA CENTRAL", DEN = "NA CENTRAL",
    LAX = "NA WEST", SJC = "NA WEST", SFO = "NA WEST",
    SEA = "NA WEST", PDX = "NA WEST", LAS = "NA WEST",
    PHX = "NA WEST", YVR = "NA WEST",
    -- South America
    GRU = "SA", EZE = "SA", SCL = "SA",
    BOG = "SA", LIM = "SA",
    -- Europe
    LHR = "EU WEST", LGW = "EU WEST", CDG = "EU WEST",
    AMS = "EU WEST", BRU = "EU WEST", DUB = "EU WEST",
    MAD = "EU WEST", BCN = "EU WEST", MXP = "EU WEST",
    FCO = "EU WEST", ZRH = "EU WEST", VIE = "EU WEST",
    FRA = "EU WEST", BER = "EU WEST",
    ARN = "EU NORTH", OSL = "EU NORTH",
    HEL = "EU NORTH", CPH = "EU NORTH",
    WAW = "EU EAST", PRG = "EU EAST", BUD = "EU EAST",
    OTP = "EU EAST", SOF = "EU EAST",
    ATH = "EU SOUTH", IST = "EU SOUTH",
    -- Middle East
    DXB = "ME", DOH = "ME", TLV = "ME", RUH = "ME",
    -- Asia
    HND = "ASIA", NRT = "ASIA", SIN = "ASIA",
    HKG = "ASIA", BOM = "ASIA", DEL = "ASIA",
    ICN = "ASIA", TPE = "ASIA", BKK = "ASIA",
    KUL = "ASIA", MNL = "ASIA", CGK = "ASIA",
    -- Oceania
    SYD = "OCE", MEL = "OCE", BNE = "OCE",
    PER = "OCE", ADL = "OCE", AKL = "OCE",
    -- Africa
    CPT = "AF", JNB = "AF",
}

-- US state -> region (fallback path)
local USWest = {
    AK = true, HI = true, WA = true, OR = true, CA = true,
    NV = true, AZ = true, ID = true, MT = true,
    WY = true, UT = true,
}

local USCentral = {
    CO = true, NM = true, TX = true, OK = true, KS = true,
    NE = true, IA = true, MO = true, AR = true,
    MN = true, WI = true, IL = true, ND = true, SD = true,
}

-- Country -> region (fallback path, non US/CA)
local CountryRegion = {
    -- Europe: west / north / east / south
    GB = "EU WEST", IE = "EU WEST", FR = "EU WEST",
    NL = "EU WEST", BE = "EU WEST", LU = "EU WEST",
    DE = "EU WEST", CH = "EU WEST", AT = "EU WEST",
    ES = "EU WEST", PT = "EU WEST", IT = "EU WEST",
    AD = "EU WEST", MC = "EU WEST", LI = "EU WEST",
    NO = "EU NORTH", SE = "EU NORTH", FI = "EU NORTH",
    DK = "EU NORTH", IS = "EU NORTH",
    PL = "EU EAST", CZ = "EU EAST", SK = "EU EAST",
    HU = "EU EAST", RO = "EU EAST", BG = "EU EAST",
    RS = "EU EAST", UA = "EU EAST", LT = "EU EAST",
    LV = "EU EAST", EE = "EU EAST", HR = "EU EAST",
    SI = "EU EAST", BA = "EU EAST", MK = "EU EAST",
    AL = "EU EAST", ME = "EU EAST", MD = "EU EAST",
    GR = "EU SOUTH", TR = "EU SOUTH", CY = "EU SOUTH",
    MT = "EU SOUTH",
    -- Middle East
    IL = "ME", AE = "ME", SA = "ME", QA = "ME",
    BH = "ME", KW = "ME", OM = "ME", JO = "ME",
    LB = "ME", IQ = "ME", YE = "ME", IR = "ME",
    -- Asia
    JP = "ASIA", KR = "ASIA", CN = "ASIA", SG = "ASIA",
    HK = "ASIA", TW = "ASIA", TH = "ASIA", MY = "ASIA",
    PH = "ASIA", ID = "ASIA", IN = "ASIA", VN = "ASIA",
    BN = "ASIA", KH = "ASIA", LA = "ASIA", MM = "ASIA",
    MN = "ASIA", NP = "ASIA", LK = "ASIA", PK = "ASIA",
    BD = "ASIA",
    -- Oceania
    AU = "OCE", NZ = "OCE", PG = "OCE", FJ = "OCE",
    -- South America
    BR = "SA", AR = "SA", CL = "SA", CO = "SA",
    PE = "SA", UY = "SA", PY = "SA", BO = "SA",
    EC = "SA", VE = "SA", GY = "SA", SR = "SA",
    -- Africa
    ZA = "AF", EG = "AF", NG = "AF", KE = "AF",
    MA = "AF", TN = "AF", DZ = "AF", ET = "AF",
    GH = "AF", TZ = "AF", UG = "AF", RW = "AF",
    CM = "AF", CI = "AF", SN = "AF", ZM = "AF",
    ZW = "AF", MZ = "AF", AO = "AF", SD = "AF",
    -- Central America + Caribbean (nearest DCs are NA east)
    GT = "NA EAST", BZ = "NA EAST", HN = "NA EAST",
    SV = "NA EAST", NI = "NA EAST", CR = "NA EAST",
    PA = "NA EAST", DO = "NA EAST", HT = "NA EAST",
    BS = "NA EAST", JM = "NA EAST", PR = "NA EAST",
    CU = "NA EAST", TT = "NA EAST",
}

local function LabelFromGeo(country, region)
    if country == "US" then
        if USWest[region] then
            return "NA WEST"
        end
        if USCentral[region] then
            return "NA CENTRAL"
        end
        if region and region ~= "" then
            return "NA EAST"
        end
        return "NA"
    end

    if country == "CA" then
        if region == "BC" or region == "YT"
            or region == "NT" or region == "NU" then
            return "NA WEST"
        end
        if region == "AB" or region == "SK"
            or region == "MB" then
            return "NA CENTRAL"
        end
        return "NA EAST"
    end

    return CountryRegion[country] or country or "UNKNOWN"
end

----------------------------------------
-- EXECUTOR COMPATIBILITY (Madium / Real / Potassium)
----------------------------------------
-- Those two others (and most modern executors) ship one of
-- the standard HTTP names, but they disagree on details:
-- Real returns an ERROR STRING instead of a table when a
-- request fails, Potassium documents request/http_request/
-- http.request as aliases of one function, and some builds
-- only expose game:HttpGet. One helper for the whole
-- script: tries every known flavour, understands both
-- response shapes, and records executor + api in
-- nebula_executor_diag.txt so support questions answer
-- themselves.

local ExecName = "unknown"
pcall(function()
    local a, b = identifyexecutor()
    ExecName = tostring(a or "unknown")
    if b ~= nil and tostring(b) ~= "" then
        ExecName = ExecName .. " " .. tostring(b)
    end
end)

-- which copy of the script actually executed. Written on
-- every run so nebula_build_diag.txt proves new-build vs
-- stale-buffer questions without guesswork. BuildTag is
-- also printed by the plate telemetry, so a pasted console
-- line always identifies the build that painted the plate.
local BuildTag = "2026-12-14-locked-forever24"
pcall(writefile, "nebula_build_diag.txt",
    "build=" .. BuildTag
    .. " features=zoomfit-plate,uniform-scale,plate-shrink,close-hide,nameplate-menu,two-names,colour-wheel,outline-toggle,bg-image,circle-logo,plate-watch,vis-telemetry,size-audit,scale-audit,stroke-fix,platesweep,selfdestruct-cleanup,http-helper,relay")

local HTTPMode = nil   -- first api that ever answered
local HTTPLogged = false

local function NoteHTTP(mode)
    if HTTPLogged then return end
    HTTPLogged = true
    HTTPMode = mode
    pcall(writefile, "nebula_executor_diag.txt",
        "executor=" .. ExecName .. " http=" .. mode)
end

-- opts = { Method, Body, Headers } -> response BODY string
-- or nil. Never raises into the caller.
local function HTTP(url, opts)
    opts = opts or {}

    -- table-response apis, standard names first. A STRING
    -- result here is Real's request-error, not a body, so
    -- it falls through to the next flavour instead of
    -- poisoning JSONDecode downstream.
    local cands = {}

    if type(request) == "function" then
        cands[#cands + 1] = { "request", request }
    end
    if type(http_request) == "function" then
        cands[#cands + 1] = { "http_request", http_request }
    end
    if type(syn) == "table"
        and type(syn.request) == "function" then
        cands[#cands + 1] = { "syn.request", syn.request }
    end
    if type(http) == "table"
        and type(http.request) == "function" then
        cands[#cands + 1] = { "http.request", http.request }
    end

    for i = 1, #cands do
        local e = cands[i]
        local ok, res = pcall(e[2], {
            Url = url,
            Method = opts.Method or "GET",
            Body = opts.Body,
            Headers = opts.Headers,
        })
        if ok and type(res) == "table"
            and type(res.Body) == "string" then
            NoteHTTP(e[1])
            return res.Body
        end
    end

    -- string-response apis (GET only)
    if (opts.Method or "GET") == "GET" then
        local ok, res = pcall(function()
            return game:HttpGet(url, true)
        end)
        if ok and type(res) == "string" and res ~= "" then
            NoteHTTP("HttpGet")
            return res
        end
    end

    -- last resort: Roblox's own HttpService, which only
    -- answers in places where the developer enabled it
    local ok2, res2 = pcall(function()
        local hs = game:GetService("HttpService")
        if (opts.Method or "GET") == "GET" then
            return hs:GetAsync(url)
        end
        return hs:PostAsync(url, opts.Body or "",
            Enum.HttpContentType.ApplicationJson,
            opts.Headers)
    end)
    if ok2 and type(res2) == "string" and res2 ~= "" then
        NoteHTTP("HttpService")
        return res2
    end

    return nil
end

local function ResolveServerRegion()
    -- 1) official airport code (server-only in practice;
    --    clients read "", which just falls through)
    local ok, code = pcall(function()
        return (game :: any).ServerRegion
    end)

    if ok and type(code) == "string" and code ~= "" then
        ServerLabel = AirportRegion[code] or code
        return
    end

    -- 2) location estimate of this connection
    local ok2, body = pcall(HTTP, "https://ipapi.co/json/")

    if ok2 and type(body) == "string" and body ~= "" then
        local ok3, data = pcall(function()
            return game:GetService("HttpService")
                :JSONDecode(body)
        end)

        if ok3 and type(data) == "table"
            and type(data.country_code) == "string"
            and data.country_code ~= "" then
            ServerLabel = LabelFromGeo(
                data.country_code, data.region_code)
            return
        end
    end

    ServerLabel = "UNKNOWN"
end

task.spawn(function()
    -- a couple of retries in case the first request races
    -- game startup or hits a transient network error
    for _ = 1, 3 do
        local ok = pcall(ResolveServerRegion)
        if not ok then
            ServerLabel = "UNKNOWN"
        end

        if ServerLabel ~= "UNKNOWN"
            and ServerLabel ~= "LOADING..." then
            break
        end

        task.wait(2)
    end
end)

--========================================
-- FRIEND JOIN TOAST (launcher pill)
-- When a friend joins THIS server, the pill briefly swaps
-- its ping/logo/fps readout for "NAME JOINED" — the
-- executor-side version of Roblox's friend-joined
-- notification. Players already present when the script
-- loaded did not "join" us, so only PlayerAdded counts.
--========================================

local FriendJoinName = ""
local FriendJoinStart = 0
local FriendJoinUntil = 0
local FriendLetters = nil
local FriendLettersName = nil
local FriendTotalW = 0
local FriendHeadId = ""
local FriendHeadOwner = 0

task.spawn(function()
    local lp = Players.LocalPlayer

    local function watch(player)
        if player == lp then return end

        task.defer(function()
            local ok, isFriend = pcall(function()
                return lp:IsFriendsWith(player.UserId)
            end)

            if ok and isFriend then
                local name = player.DisplayName
                if not name or name == "" then
                    name = player.Name
                end

                FriendJoinName = name
                FriendJoinStart = os.clock()
                FriendJoinUntil = FriendJoinStart + 6

                -- headshot: cleared first so the previous
                -- friend's face never shows for a new toast,
                -- then filled in as soon as it downloads
                FriendHeadId = ""
                FriendHeadOwner = player.UserId

                task.spawn(function()
                    local ok, thumb = pcall(function()
                        return Players:GetUserThumbnailAsync(
                            player.UserId,
                            Enum.ThumbnailType.HeadShot,
                            Enum.ThumbnailSize.Size420x420)
                    end)

                    if ok and type(thumb) == "string"
                        and thumb ~= ""
                        and FriendHeadOwner
                            == player.UserId then
                        FriendHeadId = thumb
                    end
                end)
            end
        end)
    end

    Players.PlayerAdded:Connect(watch)
end)

--========================================
-- DEFAULT TOAST SUPPRESSION
-- Roblox has no SetCore switch for the built-in "friend
-- joined you" toast (devforum confirms; the only official
-- option is disabling ALL of CoreGui). So hunt it by its
-- text inside CoreGui and hide the small bubble it lives
-- in — never a screen-sized shared holder, and never our
-- own ScreenGui (which hosts the pill toast).
--========================================

local CoreGuiSvc = game:GetService("CoreGui")

local function IsOurGui(inst)
    local node = inst
    while node do
        if node == ScreenGui then return true end
        node = node.Parent
    end
    return false
end

-- CHAT GUARD: chat UI (window, input bar, message rows,
-- above-head bubbles) is GuiObject text just like the
-- toast's, and a message containing the match phrase
-- would let the climb reach and blank the whole chat.
-- Anything whose ancestry passes a node whose name or
-- class contains "chat" is never touched.
local function InChatUi(inst)
    local node = inst
    while node and node ~= CoreGuiSvc do
        local name = string.lower(node.Name or "")
        local cls = string.lower(node.ClassName or "")

        if string.find(name, "chat", 1, true)
            or string.find(cls, "chat", 1, true) then
            return true
        end

        node = node.Parent
    end
    return false
end

local function KillDefaultToast(label)
    if Destroyed or not label or not label.Parent then return end
    if IsOurGui(label) then return end

    if InChatUi(label) then
        -- log the skip so a false positive on chat is
        -- visible in nebula_toast_diag.txt
        pcall(function()
            writefile("nebula_toast_diag.txt",
                "SKIPPED (chat): " .. label:GetFullName())
        end)
        return
    end

    -- dump the ancestry once per kill so a miss can be
    -- diagnosed from nebula_toast_diag.txt later
    pcall(function()
        local lines = {}
        local node = label
        while node and node ~= CoreGuiSvc do
            table.insert(lines, string.format(
                "%s | %s | %s | visible=%s",
                node:GetFullName(), node.ClassName,
                node:IsA("GuiObject")
                    and tostring(node.AbsoluteSize) or "-",
                node:IsA("GuiObject")
                    and tostring(node.Visible) or "-"))
            node = node.Parent
        end
        writefile(
            "nebula_toast_diag.txt",
            table.concat(lines, "\n"))
    end)

    -- climb to the toast bubble: only frames that are
    -- toast-sized (0 < width <= 600 AND height <= 160)
    -- are candidates, so a full-width shared holder or a
    -- tall chat-style window is never blanked. The toast
    -- container itself is 400x60, well inside both bounds.
    local target = label
    local parent = label.Parent
    while parent and parent:IsA("GuiObject")
        and parent.AbsoluteSize.X > 0
        and parent.AbsoluteSize.X <= 600
        and parent.AbsoluteSize.Y <= 160 do
        target = parent
        parent = parent.Parent
    end

    target.Visible = false
end

local function ConsiderToastText(inst)
    if Destroyed then return end
    if not (inst:IsA("TextLabel") or inst:IsA("TextButton")) then
        return
    end

    -- never hook chat labels: no Text listeners, no hides
    if InChatUi(inst) then return end

    local function check()
        if Destroyed then return end

        local text = inst.Text
        if type(text) ~= "string" then return end

        local low = string.lower(text)
        if string.find(low, "joined you", 1, true)
            or string.find(low, "joined the experience", 1, true) then
            -- re-hide a few times over the next two seconds:
            -- the toast may animate Visible on AFTER its text
            -- is set, and a single hide would be undone
            task.spawn(function()
                for _ = 1, 4 do
                    task.wait(0.5)
                    if not inst.Parent then return end
                    KillDefaultToast(inst)
                end
            end)
        end
    end

    check()
    inst:GetPropertyChangedSignal("Text"):Connect(check)
end

-- cover what is already on screen, then everything the
-- toast system builds later (it is created when the
-- friend actually joins)
for _, inst in ipairs(CoreGuiSvc:GetDescendants()) do
    ConsiderToastText(inst)
end

CoreGuiSvc.DescendantAdded:Connect(ConsiderToastText)

--========================================================
-- PART 2 : THE IMMEDIATE-MODE LAYER ("Im")
-- A self-contained ImGui-style API drawn on pooled
-- Roblox GuiObjects. The app code (parts 3-4) submits
-- widgets every frame; Im creates/reuses instances,
-- places them with a cursor, and reports clicks.
--
--   Im:NewFrame() / Im:EndFrame()
--   Im:Begin(name, opts) / Im:End()
--   Im:Text / Button / SmallButton / Checkbox / Radio /
--       Slider / Combo / InputText / Image /
--       ButtonImage / Selectable / Toggle / Separator /
--       BeginBox / EndBox / BeginChild / EndChild /
--       PushScope / PopScope / Spacing / SameLine /
--       Dummy / SetCursorPos / GetCursorPos
--   Im:Peek(name) -> pooled shell (Main/Header/Content)
--
-- Fade: the open/close wash only touches transparencies
-- (T), never colors (FV), matching the original morph.
--========================================================

local Im = {}

local WINDOWS = {}          -- name -> pooled window shell
local CURWIN = nil          -- window inside Begin/End
local CHILD = nil           -- current scope (nil = window content)
local FOCUS = nil           -- name of the window under the mouse
local WARMUP = false        -- first frames: create layout, no interaction
local WASH = true           -- morph wash applies to the current window

local MOUSE = { X = 0, Y = 0, Down = false, Pressed = false, Released = false }
local PREV_DOWN = false
local ACTIVE = nil          -- widget id holding the press
local OPEN_COMBO = nil

-- widget placement cursor, reset per scope each frame
local CURSOR = { X = 0, Y = 0, H = 0 }
local ANCHOR = nil
local POOL = {}             -- container -> { key -> instance }
local STACK = {}            -- saved scopes (boxes / children / panels)

----------------------------------------
-- pooling
----------------------------------------

local function Get(scope, key, class, parent)
    local bag = POOL[scope]
    if not bag then
        bag = {}
        POOL[scope] = bag
    end

    local obj = bag[key]
    if not obj then
        obj = Instance.new(class)
        obj.Name = key
        obj.Parent = parent
        bag[key] = obj
    end

    return obj
end

----------------------------------------
-- style helpers
----------------------------------------

-- colors are never washed by the morph
local function FV(color)
    return color
end

-- transparency for the current fade (0 = hidden, 1 = shown).
-- The launcher pill never takes the wash: the original
-- faded only the main window's descendants, and with
-- FadeValue resting at 0 a washed pill would be drawn at
-- full transparency (invisible). Begin flips WASH off for
-- windows that opt out.
local function T(base)
    if not WASH then
        return base
    end

    local hidden = math.clamp(1 - FadeValue.Value, 0, 1)
    return base + (1 - base) * hidden
end

local function Round(obj, radius)
    local c = Get(obj, "corner", "UICorner", obj)
    c.CornerRadius = UDim.new(0, radius or 8)
    return c
end

local function Stroke(obj, color, thickness, alpha)
    local s = Get(obj, "stroke", "UIStroke", obj)
    s.Color = color or Config.Purple
    s.Thickness = thickness or 1
    -- wash the alpha too: borders have to dissolve with the
    -- rest of the menu on close (raw alphas skipped T()).
    s.Transparency = T(alpha or 0.7)
    return s
end

-- Second, fatter stroke behind the border: the demo draws
-- every frame/card with a soft #A432FF halo around it.
local function Glow(obj, color, thickness, alpha)
    local s = Get(obj, "glow", "UIStroke", obj)
    s.Color = color or Config.GlowPurple
    s.Thickness = thickness or 3
    s.Transparency = T(alpha or 0.85)
    return s
end

-- Purple multicolor wash over a surface (the hero card's
-- gradient in the demo). Four stops, 45 degrees.
local function Gradient(obj)
    local g = Get(obj, "gradient", "UIGradient", obj)
    g.Rotation = 45
    g.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0.00, Color3.fromRGB(46, 13, 76)),
        ColorSequenceKeypoint.new(0.35, Color3.fromRGB(24, 7, 42)),
        ColorSequenceKeypoint.new(0.70, Color3.fromRGB(33, 8, 59)),
        ColorSequenceKeypoint.new(1.00, Color3.fromRGB(50, 11, 86)),
    })
    g.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0.00, 0.5),
        NumberSequenceKeypoint.new(0.50, 0.75),
        NumberSequenceKeypoint.new(1.00, 0.5),
    })
    return g
end

local function FontOf(name)
    if name == "Bold" then
        return Enum.Font.GothamBold
    elseif name == "Medium" then
        return Enum.Font.GothamMedium
    end
    return Enum.Font.Gotham
end

----------------------------------------
-- scopes + cursor layout
----------------------------------------

local function Scope()
    if CHILD then
        return CHILD
    end
    if CURWIN then
        return CURWIN.Content
    end
    return nil
end

-- sx/sy/sh are the cursor the box was PLACED from and its
-- height. Place() advances CURSOR.X by the box width before
-- the push, so saving the live cursor would hand the parent
-- back a position already shifted one box to the right:
-- every following box then drifted sideways and was clipped
-- away by the content frame (the "everything under the
-- hero card is missing" bug). PopScope gives the parent its
-- own position back and steps down past the box instead.
local function PushScope(obj, cx, cy, sx, sy, sh)
    table.insert(STACK, {
        OBJ = CHILD,
        X = sx or CURSOR.X,
        Y = sy or CURSOR.Y,
        A = ANCHOR,
        H = sh or 0,
    })
    CHILD = obj
    CURSOR.X = cx or 0
    CURSOR.Y = cy or 0
    ANCHOR = nil
end

local function PopScope()
    local top = table.remove(STACK)
    if top then
        CHILD = top.OBJ
        CURSOR.X = top.X
        CURSOR.Y = top.Y + top.H
        ANCHOR = top.A
    end
end

local function Advance(w, h)
    CURSOR.X = CURSOR.X + w
    if h > CURSOR.H then
        CURSOR.H = h
    end
    ANCHOR = { X = CURSOR.X - w, Y = CURSOR.Y, W = w, H = h }
end

local function Place(w, h)
    local parent = Scope()
    local lx, ly = CURSOR.X, CURSOR.Y
    local absX, absY = lx, ly

    if parent then
        -- Coordinate ground truth, proven by the 1:1 drag
        -- (BeginDrag seeds Window.Position from AbsolutePosition
        -- + inset): AbsolutePosition measures from BELOW the
        -- topbar, GetMouseLocation from the top of the screen.
        -- Mouse space = AbsolutePosition + GuiInset, so the
        -- inset MUST be added or every hit rect sits ~58px
        -- ABOVE its widget and nothing is clickable.
        local inset = GuiSvc:GetGuiInset()
        local p = parent.AbsolutePosition
        absX = p.X + inset.X + lx
        absY = p.Y + inset.Y + ly

        -- A ScrollingFrame lays its children out in CANVAS
        -- coordinates while AbsolutePosition already reports
        -- the scrolled, on-screen spot. Without subtracting
        -- the scroll, every top-level widget's rect lags
        -- BELOW its visual by CanvasPosition.Y -- once
        -- scrolled, a press under a widget (down past the
        -- window edge, onto the game) still hit it: the
        -- "click under the gui" bug.
        if parent:IsA("ScrollingFrame") then
            local c = parent.CanvasPosition
            absX = absX - c.X
            absY = absY - c.Y
        end
    end

    Advance(w, h)
    return absX, absY, parent, lx, ly
end

-- a widget hit only counts when its window owns the mouse
local function Local(x, y, w, h)
    if WARMUP then return false end
    if not CURWIN or not CURWIN.Shell.Visible then return false end
    if not FOCUS or FOCUS ~= CURWIN.Name then return false end
    return MOUSE.X >= x and MOUSE.X <= x + w
       and MOUSE.Y >= y and MOUSE.Y <= y + h
end

----------------------------------------
-- mouse + focus (once per frame)
----------------------------------------

function Im:HitArea(x, y, w, h)
    return MOUSE.X >= x and MOUSE.X <= x + w
       and MOUSE.Y >= y and MOUSE.Y <= y + h
end

function Im:Mouse()
    return MOUSE.X, MOUSE.Y, MOUSE.Down, MOUSE.Pressed, MOUSE.Released
end

function Im:NewFrame()
    local loc = UserInputService:GetMouseLocation()
    MOUSE.X = loc.X
    MOUSE.Y = loc.Y

    local down = UserInputService:IsMouseButtonPressed(
        Enum.UserInputType.MouseButton1
    )
    MOUSE.Down = down
    MOUSE.Pressed = down and not PREV_DOWN
    MOUSE.Released = (not down) and PREV_DOWN
    PREV_DOWN = down

    -- Every pooled widget from the previous frame is hidden
    -- first; each widget re-shows itself as it is submitted.
    -- A page switch therefore clears the old page for free.
    for _, bag in pairs(POOL) do
        for _, obj in pairs(bag) do
            if obj:IsA("GuiObject") then
                obj.Visible = false
            end
        end
    end

    FOCUS = nil

    -- topmost window under the mouse owns the hits
    local bestZ = -1
    for name, win in pairs(WINDOWS) do
        local r = win.Rect
        if r and win.Shell.Visible
            and MOUSE.X >= r.X and MOUSE.X <= r.X + r.W
            and MOUSE.Y >= r.Y and MOUSE.Y <= r.Y + r.H then
            if win.Z > bestZ then
                bestZ = win.Z
                FOCUS = name
            end
        end
    end
end

function Im:EndFrame()
    -- The press state has to survive the whole submission:
    -- widgets consume MOUSE.Released while the frame draws,
    -- so ACTIVE is only cleared once the frame is finished.
    -- (Clearing it in NewFrame made every click dead.)
    if MOUSE.Released then
        ACTIVE = nil
    end
end

function Im:SetWarmup(on)
    WARMUP = on
end

function Im:IsWarmup()
    return WARMUP
end

----------------------------------------
-- windows
----------------------------------------

local function MakeWindow(name)
    local shell = Instance.new("Frame")
    shell.Name = name
    shell.BackgroundTransparency = 1
    shell.BorderSizePixel = 0
    shell.Active = false
    shell.ZIndex = 1
    shell.Size = UDim2.fromScale(1, 1)
    shell.Position = UDim2.fromScale(0, 0)

    -- Parent the shell into the ScreenGui. Without this the
    -- whole GUI lives only in memory: frames draw with no
    -- errors, but nothing renders and the unparented shell
    -- reports AbsoluteSize 0x0, so focus/hit tests fail too.
    shell.Parent = ScreenGui

    local main = Instance.new("Frame")
    main.Name = "Main"
    main.BackgroundColor3 = Config.Background
    main.BackgroundTransparency = 0
    main.BorderSizePixel = 0
    main.ClipsDescendants = true
    main.Active = true
    main.Parent = shell
    Round(main, 14)

    local header = Instance.new("Frame")
    header.Name = "Header"
    header.BackgroundColor3 = Config.Panel
    header.BorderSizePixel = 0
    header.Parent = main

    local sidebar = Instance.new("Frame")
    sidebar.Name = "Sidebar"
    sidebar.BackgroundColor3 = Config.Sidebar
    sidebar.BorderSizePixel = 0
    sidebar.Parent = main

    -- Content scrolls like the original menu: long pages
    -- move through it, the header stays put.
    local content = Instance.new("ScrollingFrame")
    content.Name = "Content"
    content.BackgroundTransparency = 1
    content.BorderSizePixel = 0
    content.ClipsDescendants = true
    content.ScrollBarThickness = 3
    content.ScrollBarImageColor3 = Config.Purple
    content.AutomaticCanvasSize = Enum.AutomaticSize.Y
    content.CanvasSize = UDim2.new()
    content.ScrollingDirection = Enum.ScrollingDirection.Y
    content.Parent = main

    local win = {
        Name = name,
        Shell = shell, Main = main, Header = header,
        Sidebar = sidebar, Content = content,
        Rect = { X = 0, Y = 0, W = 0, H = 0 },
        Z = 1,
        Next = { X = 0, Y = 0 },
    }
    WINDOWS[name] = win
    return win
end

function Im:Begin(name, opts)
    opts = opts or {}

    -- Which windows the morph wash touches (menu window:
    -- yes; launcher pill / modal: no, they render at
    -- resting transparencies).
    WASH = opts.Wash ~= false

    local win = WINDOWS[name]
    if not win then
        win = MakeWindow(name)
    end

    local z = opts.ZIndex or 1
    win.Z = z
    win.Shell.ZIndex = z
    win.Shell.Visible = not WARMUP and opts.Visible ~= false

    -- Geometry is owned by the app: the morph tweens
    -- Main.Size/Position, so Begin only writes them when
    -- the caller explicitly asks (fresh creation / at rest).
    if opts.Width then
        win.Main.Size = UDim2.fromOffset(opts.Width, opts.Height or 490)
    end
    if opts.PosX then
        win.Main.Position = UDim2.fromOffset(opts.PosX, opts.PosY or 0)
    end

    if opts.Radius then
        Round(win.Main, opts.Radius)
    end

    -- Frame chrome, drawn the way the demo does it: the
    -- border is INSET from the rim (AddRect at +5, glow at
    -- +7), not glued to the edge. Two pooled child frames
    -- carry it so the line follows the tweened window size
    -- (scale offsets) and washes with T() on close. The old
    -- edge stroke/glow pools are faded out here -- pooled
    -- UIStrokes are never removed, so leaving them alone
    -- would keep the last alpha they were drawn with.
    if opts.Stroke then
        local edge = Get(win.Main, "stroke", "UIStroke", win.Main)
        edge.Transparency = 1

        local rim = Get(win.Main, "rimstroke", "Frame", win.Main)
        rim.BackgroundTransparency = 1
        rim.BorderSizePixel = 0
        rim.ZIndex = 2
        -- NewFrame's hide pass blanks every pooled GuiObject
        -- each frame; each widget must re-show itself when it
        -- is submitted. Without this the rim never rendered.
        rim.Visible = true
        rim.Position = UDim2.fromOffset(5, 5)
        rim.Size = UDim2.new(1, -10, 1, -10)
        Round(rim, math.max(0, (opts.Radius or 16) - 5))
        Stroke(rim, opts.StrokeColor or Config.FrameEdge,
            opts.StrokeThickness, opts.StrokeAlpha)
    end

    if opts.Glow then
        local halo = Get(win.Main, "glow", "UIStroke", win.Main)
        halo.Transparency = 1

        local rim = Get(win.Main, "rimglow", "Frame", win.Main)
        rim.BackgroundTransparency = 1
        rim.BorderSizePixel = 0
        rim.ZIndex = 2
        rim.Visible = true
        rim.Position = UDim2.fromOffset(7, 7)
        rim.Size = UDim2.new(1, -14, 1, -14)
        Round(rim, math.max(0, (opts.Radius or 16) - 7))
        Glow(rim, opts.GlowColor or Config.FrameRim,
            opts.GlowThickness or 1, opts.GlowAlpha or 0.71)
    end

    if opts.Dim then
        win.Main.BackgroundColor3 = Color3.new(0, 0, 0)
        win.Main.BackgroundTransparency = T(opts.Dim)
    elseif opts.TransparentMain then
        -- Launcher: the pill button IS the surface. An opaque
        -- shell here would draw a black tray behind the pill
        -- and the safety button parked next to it.
        win.Main.BackgroundColor3 = Config.Background
        win.Main.BackgroundTransparency = 1
    else
        win.Main.BackgroundColor3 = Config.Background
        win.Main.BackgroundTransparency = 0
    end

    -- Rounded-corner clipping is right for the menu (content
    -- must not escape the frame) but wrong for the launcher:
    -- a widget flush against the edge would have its border
    -- and glow shaved off by the clip.
    win.Main.ClipsDescendants = not opts.NoClip
    win.Content.ClipsDescendants = not opts.NoClip

    -- Frame chrome. The header row is a transparent overlay
    -- on the window background (like the original); the
    -- sidebar is opaque and spans the FULL height so its
    -- top strip stays part of the drag bar.
    local headerH = opts.HeaderH or 57
    local sidebarW = opts.SidebarW or 64

    win.Header.Position = UDim2.fromOffset(sidebarW, 0)
    win.Header.Size = UDim2.new(1, -sidebarW, 0, headerH)
    win.Header.BackgroundTransparency = 1
    win.Header.Visible = headerH > 0

    win.Sidebar.Position = UDim2.new()
    win.Sidebar.Size = UDim2.new(0, sidebarW, 1, 0)
    -- Glass rail: partly see-through so it reads as a tinted
    -- panel over the black canvas instead of a solid slab.
    win.Sidebar.BackgroundTransparency = T(0.25)
    win.Sidebar.Visible = sidebarW > 0

    -- The rail is (semi)opaque and square, so it painted over
    -- Main's rounded top-left/bottom-left corners -- the right
    -- side only LOOKED rounded because the header is a
    -- transparent overlay. Round the rail to match the frame,
    -- then cap its right edge with a square strip: UICorner
    -- rounds ALL four corners, and the two right-hand ones are
    -- interior, where a curve would bite notches out of the
    -- straight rail edge. The strip is pooled before any
    -- widget ever runs, so it always draws behind them.
    if sidebarW > 0 then
        Round(win.Sidebar, opts.Radius or 24)

        local fill = Get(win.Sidebar, "railfill", "Frame", win.Sidebar)
        fill.BackgroundColor3 = win.Sidebar.BackgroundColor3
        fill.BackgroundTransparency = win.Sidebar.BackgroundTransparency
        fill.BorderSizePixel = 0
        fill.ZIndex = 0
        fill.Position = UDim2.fromOffset(sidebarW - 24, 0)
        fill.Size = UDim2.new(0, 24, 1, 0)
        fill.Visible = true
    end

    -- Content geometry, written in exactly ONE place.
    -- BottomPad extends the floor gap past the header (the
    -- original Content stopped 85px above the window floor:
    -- 57 header + 23 footer + 5 slack). This used to be
    -- overwritten by DrawFrame with a DIFFERENT height every
    -- single frame (433 <-> 405), flapping the viewport and
    -- re-running layout on the ScrollingFrame each pass --
    -- CanvasPosition could never stick, so scrolling was
    -- dead no matter what wrote it.
    local contentPos = UDim2.fromOffset(sidebarW, headerH)
    if win.Content.Position ~= contentPos then
        win.Content.Position = contentPos
    end

    local contentSize = UDim2.new(
        1, -sidebarW, 1, -(headerH + (opts.BottomPad or 0)))
    if win.Content.Size ~= contentSize then
        win.Content.Size = contentSize
    end

    -- AutomaticCanvasSize computes the extent (the wheel log
    -- showed AbsoluteCanvasSize = 560) but leaves the
    -- CanvasSize PROPERTY at {0,0} -- and the engine clamps
    -- CanvasPosition against that property, i.e. to the range
    -- [0,0]. Every wheel write read back fine (rb=60) and was
    -- then zeroed by the next layout pass, so the view snapped
    -- back to the top no matter what. Mirror the computed
    -- extent into the property every frame: the clamp range
    -- becomes real and the scroll position survives.
    local extentY = win.Content.AbsoluteCanvasSize.Y
    if extentY > 0 then
        local want = UDim2.fromOffset(0, math.ceil(extentY))
        if win.Content.CanvasSize ~= want then
            win.Content.CanvasSize = want
        end
    end

    win.Content.ScrollBarImageTransparency = T(0.3)

    -- The focus rect hugs the real window frame (Main), not
    -- the full-screen shell: with the shell rect, every
    -- press anywhere on the game focused the menu. Converted
    -- to mouse space exactly like Place() (AbsolutePosition
    -- + inset), so the rect lands precisely on the visible
    -- window: a press outside it can never focus us (FOCUS
    -- stays nil -> Local() rejects everything). The launcher
    -- opts into the shell rect (HitRectShell) because its
    -- safety button and toast float outside the pill.
    local ref = opts.HitRectShell and win.Shell or win.Main
    local rectInset = GuiSvc:GetGuiInset()
    win.Rect.X = ref.AbsolutePosition.X + rectInset.X
    win.Rect.Y = ref.AbsolutePosition.Y + rectInset.Y
    win.Rect.W = ref.AbsoluteSize.X
    win.Rect.H = ref.AbsoluteSize.Y

    CURWIN = win
    CHILD = nil
    STACK = {}
    CURSOR.X = opts.PadX or 19
    CURSOR.Y = opts.PadY or 19
    ANCHOR = nil

    return true
end

function Im:End()
    CURWIN = nil
    CHILD = nil
    STACK = {}
end

function Im:Peek(name)
    return WINDOWS[name]
end

function Im:Window()
    return CURWIN
end

----------------------------------------
-- cursor API
----------------------------------------

function Im:GetCursorPos()
    return CURSOR.X, CURSOR.Y
end

function Im:SetCursorPos(x, y)
    if x then CURSOR.X = x end
    if y then CURSOR.Y = y end
    ANCHOR = nil
end

function Im:CursorY(y)
    if y then
        CURSOR.Y = y
        ANCHOR = nil
    end
    return CURSOR.Y
end

function Im:Spacing(h)
    CURSOR.Y = CURSOR.Y + (h or 8)
    ANCHOR = nil
end

function Im:SameLine(x)
    if ANCHOR then
        CURSOR.Y = ANCHOR.Y
        CURSOR.X = x or (ANCHOR.X + ANCHOR.W + 8)
    end
end

function Im:Dummy(w, h)
    Advance(w or 0, h or 0)
    CURSOR.Y = CURSOR.Y + (h or 0)
end

-- draw into an arbitrary GuiObject (header, sidebar, ...)
-- with its own local cursor
function Im:PushScope(obj, x, y)
    if not obj then return end
    PushScope(obj, x or 0, y or 0)
end

function Im:PopScope()
    PopScope()
end

function Im:ScopeWidth()
    local s = Scope()
    if s then
        return s.AbsoluteSize.X
    end
    return 0
end

function Im:ScopeHeight()
    local s = Scope()
    if s then
        return s.AbsoluteSize.Y
    end
    return 0
end

----------------------------------------
-- group boxes
----------------------------------------

-- A plain group box: places a frame at the cursor and
-- makes it the current scope with its own local cursor.
-- Returns the box so callers can rotate or recolor it.
function Im:BeginBox(opts)
    opts = opts or {}
    local w = opts.W or 200
    local h = opts.H or 100
    -- capture the parent cursor BEFORE Place advances it
    local sx, sy = CURSOR.X, CURSOR.Y
    local x, y, parent, lx, ly = Place(w, h)
    if not parent then return nil end

    local id = opts.Key or ("box" .. math.floor(lx) .. "_" .. math.floor(ly))
    local box = Get(parent, id, "Frame", parent)

    box.BackgroundColor3 = FV(opts.Color or Config.Panel)
    box.BackgroundTransparency = T(opts.Alpha ~= nil
        and opts.Alpha
        or (opts.Transparent and 1 or 0))
    box.BorderSizePixel = 0
    box.Size = UDim2.fromOffset(w, h)
    box.Position = UDim2.fromOffset(lx, ly)
    box.Visible = true
    box.ZIndex = opts.Z or 1
    box.ClipsDescendants = opts.Clips or false
    Round(box, opts.Radius or 13)

    if opts.Stroke then
        Stroke(box, opts.Stroke[1], opts.Stroke[2] or 1,
            opts.Stroke[3] or 0.8)
    end

    if opts.Glow then
        Glow(box, opts.Glow[1], opts.Glow[2] or 3,
            opts.Glow[3] or 0.85)
    end

    if opts.Gradient then
        Gradient(box)
    end

    PushScope(box, opts.PadX or 0, opts.PadY or 0, sx, sy, h)
    return box
end

function Im:EndBox()
    PopScope()
end

----------------------------------------
-- widgets
----------------------------------------

function Im:Text(str, opts)
    opts = opts or {}
    local w = opts.W or 220
    local h = opts.H or 18
    local x, y, parent, lx, ly = Place(w, h)
    if not parent then return nil end

    local label = Get(parent, opts.Key or ("t" .. math.floor(lx) .. "_" .. math.floor(ly)), "TextLabel", parent)
    label.BackgroundTransparency = 1
    label.BorderSizePixel = 0
    label.Size = UDim2.fromOffset(w, h)
    label.Position = UDim2.fromOffset(lx, ly)
    label.Font = FontOf(opts.Font)
    label.TextSize = opts.Size or 14
    label.Text = tostring(str)
    label.TextColor3 = FV(opts.Color or Config.Text)
    label.TextTransparency = T(0)
    label.TextXAlignment = opts.Align or Enum.TextXAlignment.Left
    label.TextYAlignment = Enum.TextYAlignment.Center
    label.RichText = opts.RichText or false
    label.TextWrapped = opts.Wrap or false
    label.Visible = true
    label.ZIndex = opts.Z or 1

    CURSOR.Y = CURSOR.Y + h
    ANCHOR = nil
    return label
end

function Im:Separator(opts)
    opts = opts or {}
    local w = opts.W or 240
    local x, y, parent, lx, ly = Place(w, 9)
    if not parent then return end

    local line = Get(parent, "sep" .. math.floor(ly), "Frame", parent)
    line.BackgroundColor3 = FV(opts.Color or Color3.fromRGB(45, 40, 55))
    line.BackgroundTransparency = T(0)
    line.BorderSizePixel = 0
    line.Size = UDim2.fromOffset(w, 1)
    line.Position = UDim2.fromOffset(lx, ly + 4)
    line.Visible = true

    CURSOR.Y = CURSOR.Y + 9
    ANCHOR = nil
end

local function ButtonBase(label, opts, small)
    opts = opts or {}
    local w = opts.W or 240
    local h = opts.H or (small and 24 or 34)
    local x, y, parent, lx, ly = Place(w, h)
    if not parent then return false end

    local id = opts.Key or ("b" .. math.floor(lx) .. "_" .. math.floor(ly) .. "_" .. tostring(label))
    local btn = Get(parent, id, "TextButton", parent)

    btn.AutoButtonColor = false
    btn.BorderSizePixel = 0
    btn.Size = UDim2.fromOffset(w, h)
    btn.Position = UDim2.fromOffset(lx, ly)
    btn.Font = FontOf(opts.Font or "Medium")
    btn.TextSize = opts.Size or (small and 13 or 14)
    btn.Text = tostring(label)
    btn.TextColor3 = FV(opts.TextColor or Config.Text)
    btn.TextTransparency = T(0)
    btn.TextXAlignment = opts.Align or Enum.TextXAlignment.Center
    btn.BackgroundColor3 = FV(opts.Color or Config.Panel)
    btn.BackgroundTransparency = T(opts.BackgroundTransparency or 0)
    btn.Visible = true
    btn.ZIndex = opts.Z or 1
    btn.ClipsDescendants = true
    Round(btn, opts.Radius or 8)

    if opts.Stroke then
        Stroke(btn, opts.Stroke[1], opts.Stroke[2] or 1,
            opts.Stroke[3] or 0.7)
    end

    if opts.Glow then
        Glow(btn, opts.Glow[1], opts.Glow[2] or 3,
            opts.Glow[3] or 0.85)
    end

    local hovered = false
    if not opts.NoHit then
        hovered = Local(x, y, w, h)
        if hovered then
            btn.BackgroundColor3 = FV((opts.Color or Config.Panel):Lerp(Config.Purple, 0.16))
            btn.TextColor3 = FV(Config.LightPurple)
        end

        if hovered and MOUSE.Pressed then
            ACTIVE = id
        end
    end

    local clicked = false
    if not opts.NoHit and ACTIVE == id and MOUSE.Released and hovered then
        clicked = true
    end

    if opts.Icon then
        local ic = Get(btn, "icon", "Frame", btn)
        ic.BackgroundTransparency = 1
        ic.BorderSizePixel = 0
        ic.Size = UDim2.fromOffset(18, 18)
        ic.Position = UDim2.fromOffset((w - 18) / 2, (h - 18) / 2)
        ic.Visible = true
        opts.Icon(ic, hovered
            and (opts.IconHover or Config.LightPurple)
            or (opts.IconColor or Config.Muted))
    end

    if opts.Right then
        local r = Get(btn, "right", "TextLabel", btn)
        r.BackgroundTransparency = 1
        r.BorderSizePixel = 0
        r.Size = UDim2.fromOffset(w - 44, h)
        r.Position = UDim2.fromOffset(0, 0)
        r.Font = Enum.Font.Gotham
        r.TextSize = 12
        r.Text = tostring(opts.Right)
        r.TextColor3 = FV(Config.Muted)
        r.TextTransparency = T(0)
        r.TextXAlignment = Enum.TextXAlignment.Right
        r.Visible = true
        r.ZIndex = 2
    end

    return clicked
end

function Im:Button(label, opts)
    return ButtonBase(label, opts, false)
end

function Im:SmallButton(label, opts)
    return ButtonBase(label, opts, true)
end

function Im:Checkbox(label, opts)
    opts = opts or {}
    local w = opts.W or 240
    local h = opts.H or 24
    local x, y, parent, lx, ly = Place(w, h)
    if not parent then return false end

    local id = opts.Key or ("c" .. math.floor(ly) .. "_" .. tostring(label))
    local row = Get(parent, id, "TextButton", parent)
    row.AutoButtonColor = false
    row.BackgroundTransparency = 1
    row.BorderSizePixel = 0
    row.Size = UDim2.fromOffset(w, h)
    row.Position = UDim2.fromOffset(lx, ly)
    row.Text = ""
    row.Visible = true

    local box = Get(row, "box", "Frame", row)
    box.BackgroundColor3 = FV(opts.Value and Config.Purple or Config.Panel)
    box.BackgroundTransparency = T(0)
    box.BorderSizePixel = 0
    box.Size = UDim2.fromOffset(16, 16)
    box.Position = UDim2.fromOffset(0, (h - 16) / 2)
    box.Visible = true
    Round(box, 4)

    local tick = Get(box, "tick", "Frame", box)
    tick.BackgroundColor3 = FV(Config.Text)
    tick.BackgroundTransparency = T(0)
    tick.BorderSizePixel = 0
    tick.Size = UDim2.fromOffset(6, 6)
    tick.Position = UDim2.fromOffset(5, 5)
    tick.Rotation = 45
    tick.Visible = opts.Value and true or false
    Round(tick, 2)

    local lab = Get(row, "lab", "TextLabel", row)
    lab.BackgroundTransparency = 1
    lab.BorderSizePixel = 0
    lab.Size = UDim2.fromOffset(w - 26, h)
    lab.Position = UDim2.fromOffset(24, 0)
    lab.Font = Enum.Font.GothamMedium
    lab.TextSize = 13
    lab.Text = tostring(label)
    lab.TextColor3 = FV(Config.Text)
    lab.TextTransparency = T(0)
    lab.TextXAlignment = Enum.TextXAlignment.Left
    lab.Visible = true

    local hovered = Local(x, y, w, h)
    if hovered then
        lab.TextColor3 = FV(Config.LightPurple)
        box.BackgroundColor3 = FV(opts.Value and Config.Purple
            or Config.Panel:Lerp(Config.Purple, 0.35))
    end

    if hovered and MOUSE.Pressed then
        ACTIVE = id
    end

    local clicked = false
    if ACTIVE == id and MOUSE.Released and hovered then
        clicked = true
    end

    return clicked
end

function Im:Radio(label, opts)
    opts = opts or {}
    local w = opts.W or 240
    local h = opts.H or 24
    local x, y, parent, lx, ly = Place(w, h)
    if not parent then return false end

    local id = opts.Key or ("r" .. math.floor(ly) .. "_" .. tostring(label))
    local row = Get(parent, id, "TextButton", parent)
    row.AutoButtonColor = false
    row.BackgroundTransparency = 1
    row.BorderSizePixel = 0
    row.Size = UDim2.fromOffset(w, h)
    row.Position = UDim2.fromOffset(lx, ly)
    row.Text = ""
    row.Visible = true

    local ring = Get(row, "ring", "Frame", row)
    ring.BackgroundColor3 = FV(Config.Panel)
    ring.BackgroundTransparency = T(0)
    ring.BorderSizePixel = 0
    ring.Size = UDim2.fromOffset(16, 16)
    ring.Position = UDim2.fromOffset(0, (h - 16) / 2)
    ring.Visible = true
    Round(ring, 8)

    local dot = Get(ring, "dot", "Frame", ring)
    dot.BackgroundColor3 = FV(Config.Purple)
    dot.BackgroundTransparency = T(0)
    dot.BorderSizePixel = 0
    dot.Size = UDim2.fromOffset(8, 8)
    dot.Position = UDim2.fromOffset(4, 4)
    dot.Visible = opts.Value and true or false
    Round(dot, 4)

    local lab = Get(row, "lab", "TextLabel", row)
    lab.BackgroundTransparency = 1
    lab.BorderSizePixel = 0
    lab.Size = UDim2.fromOffset(w - 26, h)
    lab.Position = UDim2.fromOffset(24, 0)
    lab.Font = Enum.Font.GothamMedium
    lab.TextSize = 13
    lab.Text = tostring(label)
    lab.TextColor3 = FV(Config.Text)
    lab.TextTransparency = T(0)
    lab.TextXAlignment = Enum.TextXAlignment.Left
    lab.Visible = true

    local hovered = Local(x, y, w, h)
    if hovered then
        lab.TextColor3 = FV(Config.LightPurple)
        ring.BackgroundColor3 = FV(Config.Panel:Lerp(Config.Purple, 0.35))
    end

    if hovered and MOUSE.Pressed then
        ACTIVE = id
    end

    local clicked = false
    if ACTIVE == id and MOUSE.Released and hovered then
        clicked = true
    end

    return clicked
end

function Im:Slider(label, opts)
    opts = opts or {}
    local w = opts.W or 240
    local h = opts.H or 44
    local x, y, parent, lx, ly = Place(w, h)
    if not parent then return opts.Value or 0 end

    local minV = opts.Min or 0
    local maxV = opts.Max or 100
    local value = opts.Value or minV
    local step = opts.Step

    local id = opts.Key or ("s" .. math.floor(ly) .. "_" .. tostring(label))

    local head = Get(parent, id .. "_head", "TextLabel", parent)
    head.BackgroundTransparency = 1
    head.BorderSizePixel = 0
    head.Size = UDim2.fromOffset(w, 16)
    head.Position = UDim2.fromOffset(lx, ly)
    head.Font = Enum.Font.GothamMedium
    head.TextSize = 13
    head.Text = tostring(label)
    head.TextColor3 = FV(Config.Text)
    head.TextTransparency = T(0)
    head.TextXAlignment = Enum.TextXAlignment.Left
    head.Visible = true

    local track = Get(parent, id .. "_track", "Frame", parent)
    track.BackgroundColor3 = FV(Config.Panel)
    track.BackgroundTransparency = T(0)
    track.BorderSizePixel = 0
    track.Size = UDim2.fromOffset(w, 6)
    track.Position = UDim2.fromOffset(lx, ly + 26)
    track.Visible = true
    Round(track, 3)

    local frac = 0
    if maxV > minV then
        frac = (value - minV) / (maxV - minV)
    end
    if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end

    local fill = Get(track, "fill", "Frame", track)
    fill.BackgroundColor3 = FV(Config.Purple)
    fill.BackgroundTransparency = T(0)
    fill.BorderSizePixel = 0
    fill.Size = UDim2.fromScale(frac, 1)
    fill.Position = UDim2.fromScale(0, 0)
    fill.Visible = true
    Round(fill, 3)

    local knob = Get(track, "knob", "Frame", track)
    knob.BackgroundColor3 = FV(Config.LightPurple)
    knob.BackgroundTransparency = T(0)
    knob.BorderSizePixel = 0
    knob.Size = UDim2.fromOffset(12, 12)
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Position = UDim2.fromScale(frac, 0.5)
    knob.Visible = true
    Round(knob, 6)

    local sliderInset = GuiSvc:GetGuiInset()
    local tx = track.AbsolutePosition.X + sliderInset.X
    local ty = track.AbsolutePosition.Y + sliderInset.Y
    local tw = track.AbsoluteSize.X
    local th = track.AbsoluteSize.Y

    if Local(tx, ty - 8, tw, th + 16) and MOUSE.Down and ACTIVE == nil then
        ACTIVE = id
    end

    if ACTIVE == id then
        if MOUSE.Down then
            local rel = (MOUSE.X - tx) / math.max(tw, 1)
            if rel < 0 then rel = 0 elseif rel > 1 then rel = 1 end
            value = minV + (maxV - minV) * rel
            if step then
                value = math.floor(value / step + 0.5) * step
            end
        else
            ACTIVE = nil
        end
    end

    local shown = tostring(label)
    if opts.Format then
        shown = shown .. "  " .. string.format(opts.Format, value)
    else
        shown = shown .. "  " .. tostring(math.floor(value * 100 + 0.5) / 100)
    end
    head.Text = shown

    CURSOR.Y = CURSOR.Y + h
    ANCHOR = nil
    return value
end

function Im:Combo(label, opts)
    opts = opts or {}
    local items = opts.Items or {}
    local w = opts.W or 240
    local h = opts.H or 30
    local x, y, parent, lx, ly = Place(w, h)
    if not parent then return opts.Value, opts.Index end

    local idx = opts.Index or 1
    local id = opts.Key or ("k" .. math.floor(ly) .. "_" .. tostring(label))

    local head = Get(parent, id, "TextButton", parent)
    head.AutoButtonColor = false
    head.BackgroundColor3 = FV(Config.Panel)
    head.BackgroundTransparency = T(0)
    head.BorderSizePixel = 0
    head.Size = UDim2.fromOffset(w, h)
    head.Position = UDim2.fromOffset(lx, ly)
    head.Font = Enum.Font.GothamMedium
    head.TextSize = 13
    head.Text = "  " .. tostring(items[idx] or "-")
    head.TextColor3 = FV(Config.Text)
    head.TextTransparency = T(0)
    head.TextXAlignment = Enum.TextXAlignment.Left
    head.Visible = true
    Round(head, 8)

    local caret = Get(head, "caret", "TextLabel", head)
    caret.BackgroundTransparency = 1
    caret.BorderSizePixel = 0
    caret.Size = UDim2.fromOffset(24, h)
    caret.Position = UDim2.fromOffset(w - 26, 0)
    caret.Font = Enum.Font.Gotham
    caret.TextSize = 12
    caret.Text = "v"
    caret.TextColor3 = FV(Config.Muted)
    caret.TextTransparency = T(0)
    caret.TextXAlignment = Enum.TextXAlignment.Center
    caret.Visible = true
    caret.ZIndex = 2

    local hovered = Local(x, y, w, h)
    if hovered then
        head.BackgroundColor3 = FV(Config.Panel:Lerp(Config.Purple, 0.2))
    end

    if hovered and MOUSE.Pressed then
        ACTIVE = id
    end

    if ACTIVE == id and MOUSE.Released and hovered then
        if OPEN_COMBO == id then
            OPEN_COMBO = nil
        else
            OPEN_COMBO = id
        end
        ACTIVE = nil
    end

    local pop = Get(parent, id .. "_pop", "Frame", parent)

    if OPEN_COMBO == id then
        local lh = 26
        local listH = #items * lh + 8

        pop.BackgroundColor3 = FV(Config.Sidebar)
        pop.BackgroundTransparency = T(0)
        pop.BorderSizePixel = 0
        pop.Size = UDim2.fromOffset(w, listH)
        pop.Position = UDim2.fromOffset(lx, ly + h + 4)
        pop.Visible = true
        pop.ZIndex = 60
        Round(pop, 8)
        Stroke(pop, Config.Purple, 1, 0.6)

        for i, item in ipairs(items) do
            local iy = (i - 1) * lh + 4
            local opt = Get(pop, "o" .. i, "TextButton", pop)
            opt.AutoButtonColor = false
            opt.BackgroundColor3 = i == idx
                and FV(Config.Panel:Lerp(Config.Purple, 0.35))
                or FV(Config.Sidebar)
            opt.BackgroundTransparency = T(0)
            opt.BorderSizePixel = 0
            opt.Size = UDim2.fromOffset(w - 8, lh - 4)
            opt.Position = UDim2.fromOffset(4, iy)
            opt.Font = Enum.Font.GothamMedium
            opt.TextSize = 13
            opt.Text = "  " .. tostring(item)
            opt.TextColor3 = i == idx and FV(Config.LightPurple) or FV(Config.Text)
            opt.TextTransparency = T(0)
            opt.TextXAlignment = Enum.TextXAlignment.Left
            opt.Visible = true
            opt.ZIndex = 61
            Round(opt, 6)

            local ox, oy = x + 4, y + h + 4 + iy
            if Local(ox, oy, w - 8, lh - 4) then
                opt.BackgroundColor3 = FV(Config.Panel:Lerp(Config.Purple, 0.3))
            end

            if Local(ox, oy, w - 8, lh - 4) and MOUSE.Pressed then
                opts.Index = i
                opts.Value = items[i]
                OPEN_COMBO = nil
            end
        end

        if MOUSE.Pressed
            and not Local(x, y + h + 4, w, listH)
            and not hovered then
            OPEN_COMBO = nil
        end
    else
        pop.Visible = false
    end

    CURSOR.Y = CURSOR.Y + h
    ANCHOR = nil
    return opts.Value, opts.Index
end

function Im:InputText(label, opts)
    opts = opts or {}
    local w = opts.W or 240
    local h = opts.H or 30
    local x, y, parent, lx, ly = Place(w, h)
    if not parent then return opts.Value or "" end

    local id = opts.Key or ("i" .. math.floor(ly) .. "_" .. tostring(label))

    if label and label ~= "" then
        local head = Get(parent, id .. "_h", "TextLabel", parent)
        head.BackgroundTransparency = 1
        head.BorderSizePixel = 0
        head.Size = UDim2.fromOffset(w, 16)
        head.Position = UDim2.fromOffset(lx, ly)
        head.Font = Enum.Font.GothamMedium
        head.TextSize = 13
        head.Text = tostring(label)
        head.TextColor3 = FV(Config.Text)
        head.TextTransparency = T(0)
        head.TextXAlignment = Enum.TextXAlignment.Left
        head.Visible = true
        ly = ly + 20
        CURSOR.Y = CURSOR.Y + 20
    end

    local box = Get(parent, id, "TextBox", parent)
    box.BackgroundColor3 = FV(Config.Panel)
    box.BackgroundTransparency = T(0)
    box.BorderSizePixel = 0
    box.ClearTextOnFocus = false
    box.Font = Enum.Font.Gotham
    box.TextSize = 13
    box.PlaceholderText = opts.Placeholder or ""
    box.PlaceholderColor3 = FV(Config.Muted)
    -- Never write while the box holds focus: the caller's
    -- Value is one frame stale, so writing it back would
    -- delete every keystroke before the next frame could
    -- read it. On blur the next write syncs the external
    -- value (a RESET, say) back into the box.
    if not box:IsFocused() then
        box.Text = tostring(opts.Value or "")
    end
    box.TextColor3 = FV(Config.Text)
    box.TextTransparency = T(0)
    box.TextXAlignment = Enum.TextXAlignment.Left
    box.Size = UDim2.fromOffset(w, h)
    box.Position = UDim2.fromOffset(lx, ly)
    box.Visible = true
    Round(box, 8)
    Stroke(box, Config.Purple, 1, box:IsFocused() and 0.15 or 0.75)

    CURSOR.Y = CURSOR.Y + h
    ANCHOR = nil
    return box.Text
end

function Im:Image(asset, opts)
    opts = opts or {}
    local w = opts.W or 40
    local h = opts.H or 40
    local x, y, parent, lx, ly = Place(w, h)
    if not parent then return nil end

    local img = Get(parent, opts.Key or ("img" .. math.floor(lx) .. "_" .. math.floor(ly)), "ImageLabel", parent)
    img.BackgroundTransparency = 1
    img.BorderSizePixel = 0
    img.Image = asset or ""
    img.ImageColor3 = opts.Color or Color3.new(1, 1, 1)
    img.ImageTransparency = T(0)
    img.ScaleType = opts.ScaleType or Enum.ScaleType.Fit
    img.Size = UDim2.fromOffset(w, h)
    img.Position = UDim2.fromOffset(lx, ly)
    img.Visible = true
    img.ZIndex = opts.Z or 1

    if opts.Corner then
        Round(img, opts.Corner)
    end

    return img
end

function Im:ButtonImage(asset, opts)
    opts = opts or {}
    local w = opts.W or 40
    local h = opts.H or 40
    local x, y, parent, lx, ly = Place(w, h)
    if not parent then return false end

    local id = opts.Key or ("bi" .. math.floor(lx) .. "_" .. math.floor(ly))
    local btn = Get(parent, id, "ImageButton", parent)

    btn.AutoButtonColor = false
    btn.BackgroundColor3 = FV(opts.Color or Config.Panel)
    btn.BackgroundTransparency = T(opts.BackgroundTransparency or 0)
    btn.BorderSizePixel = 0
    btn.Image = asset or ""
    btn.ImageColor3 = opts.ImageColor or Color3.new(1, 1, 1)
    btn.ImageTransparency = T(0)
    btn.ScaleType = opts.ScaleType or Enum.ScaleType.Fit
    -- Sub-rect of the texture: lets one asset feed both the
    -- sidebar tile (whole image) and tight crops elsewhere.
    btn.ImageRectOffset = opts.RectOffset or Vector2.new()
    btn.ImageRectSize = opts.RectSize or Vector2.new()
    btn.Size = UDim2.fromOffset(w, h)
    btn.Position = UDim2.fromOffset(lx, ly)
    btn.Visible = true
    btn.ZIndex = opts.Z or 1
    btn.ClipsDescendants = true

    if opts.Corner then
        Round(btn, opts.Corner)
    end

    if opts.Stroke then
        Stroke(btn, opts.Stroke[1], opts.Stroke[2] or 1,
            opts.Stroke[3] or 0.7)
    end

    if opts.Glow then
        Glow(btn, opts.Glow[1], opts.Glow[2] or 3,
            opts.Glow[3] or 0.85)
    end

    -- NoHit: decorative images must not hover-tint or swallow
    -- clicks (the gate ButtonBase already had).
    local hovered = false
    if not opts.NoHit then
        hovered = Local(x, y, w, h)
        if hovered then
            btn.BackgroundColor3 = FV((opts.Color or Config.Panel):Lerp(Config.Purple, 0.25))
        end

        if hovered and MOUSE.Pressed then
            ACTIVE = id
        end
    end

    local clicked = false
    if not opts.NoHit and ACTIVE == id and MOUSE.Released and hovered then
        clicked = true
    end

    return clicked, btn
end

function Im:Selectable(label, opts)
    opts = opts or {}
    local w = opts.W or 240
    local h = opts.H or 30
    local x, y, parent, lx, ly = Place(w, h)
    if not parent then return false end

    local id = opts.Key or ("sel" .. math.floor(ly) .. "_" .. tostring(label))
    local row = Get(parent, id, "TextButton", parent)
    row.AutoButtonColor = false
    row.BorderSizePixel = 0
    row.Size = UDim2.fromOffset(w, h)
    row.Position = UDim2.fromOffset(lx, ly)
    row.Font = Enum.Font.GothamMedium
    row.TextSize = 13
    row.Text = "  " .. tostring(label)
    row.TextXAlignment = Enum.TextXAlignment.Left
    row.TextColor3 = FV(opts.Selected and Config.LightPurple or Config.Text)
    row.TextTransparency = T(0)
    row.BackgroundColor3 = opts.Selected
        and FV(Config.Panel:Lerp(Config.Purple, 0.3))
        or FV(Config.Sidebar)
    row.BackgroundTransparency = T(0)
    row.Visible = true
    row.ZIndex = opts.Z or 1
    Round(row, 8)

    local hovered = Local(x, y, w, h)
    if hovered and not opts.Selected then
        row.BackgroundColor3 = FV(Config.Panel:Lerp(Config.Purple, 0.15))
    end

    if hovered and MOUSE.Pressed then
        ACTIVE = id
    end

    local clicked = false
    if ACTIVE == id and MOUSE.Released and hovered then
        clicked = true
    end

    return clicked
end

-- iOS-style switch: returns the new value when clicked
function Im:Toggle(opts)
    opts = opts or {}
    local w = opts.W or 36
    local h = opts.H or 20
    local x, y, parent, lx, ly = Place(w, h)
    if not parent then return opts.Value and true or false end

    local id = opts.Key or ("tg" .. math.floor(ly))
    local track = Get(parent, id, "TextButton", parent)
    track.AutoButtonColor = false
    track.BorderSizePixel = 0
    track.Size = UDim2.fromOffset(w, h)
    track.Position = UDim2.fromOffset(lx, ly)
    track.Text = ""
    track.Visible = true
    track.BackgroundColor3 = FV(opts.Value
        and Config.Purple
        or Color3.fromRGB(58, 52, 64))
    -- the ON state is a purple fill: keep it see-through
    track.BackgroundTransparency = T(opts.Value and 0.35 or 0)
    Round(track, h)

    local knob = Get(track, "knob", "Frame", track)
    knob.BackgroundColor3 = FV(Color3.new(1, 1, 1))
    knob.BackgroundTransparency = T(0)
    knob.BorderSizePixel = 0
    knob.Size = UDim2.fromOffset(h - 6, h - 6)
    knob.Position = opts.Value
        and UDim2.fromOffset(w - h + 3, 3)
        or UDim2.fromOffset(3, 3)
    knob.Visible = true
    Round(knob, h)

    local hovered = Local(x, y, w, h)
    if hovered then
        track.BackgroundColor3 = FV(opts.Value
            and Config.Purple
            or Color3.fromRGB(78, 70, 88))
    end

    if hovered and MOUSE.Pressed then
        ACTIVE = id
    end

    local clicked = false
    if ACTIVE == id and MOUSE.Released and hovered then
        clicked = true
    end

    if clicked then
        return not (opts.Value and true or false)
    end

    return opts.Value and true or false
end

----------------------------------------
-- child scroll areas
----------------------------------------

function Im:BeginChild(name, opts)
    opts = opts or {}
    if not CURWIN then return false end

    local w = opts.W or 560
    local h = opts.H or 420
    -- capture the parent cursor BEFORE Place advances it
    -- (same contract as BeginBox)
    local sx, sy = CURSOR.X, CURSOR.Y
    local x, y, parent, lx, ly = Place(w, h)
    if not parent then return false end

    local child = Get(CURWIN.Content, "child_" .. name, "ScrollingFrame", CURWIN.Content)
    child.BackgroundColor3 = FV(opts.Color or Config.Background)
    child.BackgroundTransparency = T(opts.Transparent and 1 or 0)
    child.BorderSizePixel = 0
    child.Size = UDim2.fromOffset(w, h)
    child.Position = UDim2.fromOffset(lx, ly)
    child.ScrollBarThickness = 4
    child.ScrollBarImageColor3 = FV(Config.Purple)
    child.ScrollBarImageTransparency = T(0.3)
    child.CanvasSize = UDim2.fromOffset(0, 0)
    child.AutomaticCanvasSize = Enum.AutomaticSize.Y
    child.ScrollingDirection = Enum.ScrollingDirection.Y

    -- Same CanvasSize clamp trap as the page Content: the
    -- engine zeroes CanvasPosition against a {0,0} property,
    -- so mirror the computed extent in here too.
    local childExtent = child.AbsoluteCanvasSize.Y
    if childExtent > 0 then
        child.CanvasSize = UDim2.fromOffset(0, math.ceil(childExtent))
    end
    child.Visible = true
    child.ClipsDescendants = true
    child.ZIndex = opts.Z or 1
    Round(child, opts.Radius or 10)

    PushScope(child, 8, 8, sx, sy, h)

    return true
end

function Im:EndChild()
    PopScope()
end

----------------------------------------
-- cleanup (called when the GUI dies)
----------------------------------------

function Im:Destroy()
    for _, win in pairs(WINDOWS) do
        if win.Shell then
            win.Shell:Destroy()
        end
    end
    WINDOWS = {}
    POOL = {}
end

--========================================================
-- PART 3 : APP SHELL
-- The window morph (pill <-> menu), viewport scaling,
-- toasts, the logo loader, the drag subsystem and the
-- right-click camera forwarding. Everything here talks to
-- the pooled shell the Im layer draws (assigned in the
-- warm-up below).
--========================================================

local RestSize = UDim2.fromOffset(790, 490)
local RestPosition = UDim2.fromScale(0.5, 0.5)

-- The launcher pill's rect in window space, divided by
-- BaseScale so the scaled window still lands exactly on
-- the unscaled pill. 320 = pill (280) + gap + the safety
-- self-destruct button parked beside it.
local function PillSize()
    -- (BaseScale or 1): UpdateScale sets the global a
    -- moment after load; if PillSize is ever called first,
    -- divide by 1 instead of crashing on nil.
    return UDim2.fromOffset(
        math.floor(320 / (BaseScale or 1)),
        math.floor(36 / (BaseScale or 1))
    )
end

local PillPosition = UDim2.new(0.5, 0, 0, 30)

-- Driven by the morph; the launcher is drawn from it.
local LauncherVisible = true

-- LOGO STATE. The loader below resolves a url; the
-- sidebar draws the image (or the N placeholder until it
-- renders) from these every frame.
local LogoURL = ""
local LogoShowLetter = true

--========================================
-- VIEWPORT SCALE
--========================================

local function UpdateScale()
    local camera = workspace.CurrentCamera
    if not camera then return end

    local viewport = camera.ViewportSize

    BaseScale = math.clamp(
        math.min((viewport.X - 30) / 790, (viewport.Y - 30) / 490, 1),
        0.5,
        1
    )

    if not Animating and Scale then
        Scale.Scale = BaseScale
    end
end

--========================================
-- OPEN / CLOSE MORPH
-- The window starts on the launcher pill's exact rect
-- (so the pill becomes the menu), grows out of it, and
-- the content washes in as it grows.
--========================================

local ActiveTweens = {}
local AnimationId = 0

local function CancelAnimations()
    for _, tween in ipairs(ActiveTweens) do
        tween:Cancel()
    end

    ActiveTweens = {}
end

local function Track(tween, id)
    table.insert(ActiveTweens, tween)

    tween.Completed:Connect(function()
        if id ~= AnimationId or Destroyed then return end

        for i, active in ipairs(ActiveTweens) do
            if active == tween then
                table.remove(ActiveTweens, i)
                break
            end
        end
    end)

    tween:Play()

    return tween
end

local function FinishAnimation(id, opening)
    if id ~= AnimationId or Destroyed then return end

    Animating = false

    if Window then
        Window.Size = RestSize
        Window.Position = RestPosition
    end

    if opening then
        LauncherVisible = false
    else
        LauncherVisible = true
        if Window then
            Window.Visible = false
        end
    end

    -- Resting fade: an open window stays fully shown; a
    -- closed one restarts at 0 so the NEXT open washes its
    -- content in again. UpdateScale re-applies the scale.
    FadeValue.Value = opening and 1 or 0
    UpdateScale()

    -- Report where the window actually ended up: Position
    -- should read (0.5, 0.5) and AbsolutePosition should be
    -- the centered rect minus the topbar inset. If a user
    -- reports the menu as off-center, this line settles it.
    if opening and Window then
        local vp = workspace.CurrentCamera
            and workspace.CurrentCamera.ViewportSize
            or Vector2.zero

        print("[nebula] open done | pos:", tostring(Window.Position),
            "| size:", tostring(Window.Size),
            "| anchor:", tostring(Window.AnchorPoint),
            "| abs:", tostring(Window.AbsolutePosition),
            "| vp:", vp, "| inset:", GuiSvc:GetGuiInset())
    end
end

local function StartWindowAnimation(opening)
    -- A morph OWNS Window.Position: it can never coexist
    -- with an active drag, or the delta writer would fight
    -- the tween and yank the menu. Any toggle ends the
    -- drag first; the menu then animates freely.
    Dragging = false

    AnimationId = AnimationId + 1
    local id = AnimationId

    CancelAnimations()

    Animating = true

    if opening then
        -- Grow out of the launcher pill's exact rect so the
        -- pill visually becomes the menu. Only reset the rect
        -- when fully closed; an interrupted close resumes
        -- from wherever the window currently is.
        -- Reset to the pill rect whenever nothing is on
        -- screen yet (first open, reopen after a close); an
        -- interrupted close keeps its live rect instead.
        if Window and Shell and not Shell.Visible then
            Window.Size = PillSize()
            Window.Position = PillPosition
        end

        if Window then
            Window.Visible = true
        end
        LauncherVisible = false

        local morph = Track(
            TweenService:Create(
                Window,
                TweenInfo.new(
                    0.5,
                    Enum.EasingStyle.Back,
                    Enum.EasingDirection.Out
                ),
                { Size = RestSize, Position = RestPosition }
            ),
            id
        )

        morph.Completed:Connect(function()
            FinishAnimation(id, true)
        end)

        -- Content washes in a beat later, once the window
        -- has mostly grown, so nothing looks squished.
        task.delay(0.15, function()
            if id ~= AnimationId or Destroyed then return end

            Track(
                TweenService:Create(
                    FadeValue,
                    TweenInfo.new(
                        0.35,
                        Enum.EasingStyle.Quad,
                        Enum.EasingDirection.Out
                    ),
                    { Value = 1 }
                ),
                id
            )
        end)
    else
        LauncherVisible = true

        -- Content dissolves first, then the shell collapses
        -- back into the pill.
        Track(
            TweenService:Create(
                FadeValue,
                TweenInfo.new(
                    0.16,
                    Enum.EasingStyle.Quad,
                    Enum.EasingDirection.In
                ),
                { Value = 0 }
            ),
            id
        )

        local morph = Track(
            TweenService:Create(
                Window,
                TweenInfo.new(
                    0.3,
                    Enum.EasingStyle.Quad,
                    Enum.EasingDirection.In
                ),
                { Size = PillSize(), Position = PillPosition }
            ),
            id
        )

        morph.Completed:Connect(function()
            FinishAnimation(id, false)
        end)
    end
end

local function ToggleWindow()
    if Destroyed then return end

    IsOpen = not IsOpen

    -- The confirm box lives inside the menu: closing the
    -- menu always closes it too (otherwise its faded,
    -- invisible buttons would stay clickable). The server
    -- info dialog goes with it for the same reason.
    ModalOpen = false
    ServerInfoId = nil

    StartWindowAnimation(IsOpen)
end

Connect(UserInputService.InputBegan, function(input, processed)
    if processed or Destroyed then return end

    if input.KeyCode == Enum.KeyCode.Escape and IsOpen then
        -- the colour wheel closes FIRST, like a dialog --
        -- part3 cannot reach SettingsState, so it signals
        -- through the globals DrawPicker writes/reads each
        -- frame (the wheel shuts without taking the menu)
        if NebulaPickerOpen then
            NebulaPickerClosed = true
        -- a modal dialog closes first, like anywhere else
        elseif ServerInfoId then
            ServerInfoId = nil
        else
            ToggleWindow()
        end
    end
end)

--========================================
-- TOASTS
--========================================

local function Notify(message)
    if Destroyed then return end

    local toast = Instance.new("TextLabel")
    toast.Size = UDim2.fromOffset(260, 42)
    toast.Position = UDim2.new(0.5, -130, 1, 20)
    toast.BackgroundColor3 = Config.TileActive
    toast.TextColor3 = Config.Text
    toast.Text = message
    toast.TextSize = 11
    toast.Font = Enum.Font.GothamBold
    toast.BorderSizePixel = 0
    toast.ZIndex = 100
    toast.Parent = ScreenGui

    Corner(toast, 9)

    TweenService:Create(toast, TweenInfo.new(0.3), {
        Position = UDim2.new(0.5, -130, 1, -75)
    }):Play()

    task.delay(2, function()
        if toast.Parent then
            TweenService:Create(toast, TweenInfo.new(0.3), {
                Position = UDim2.new(0.5, -130, 1, 20),
                TextTransparency = 1
            }):Play()

            task.wait(0.35)
            if toast.Parent then
                toast:Destroy()
            end
        end
    end
)

end

--========================================
-- LOCAL IMAGE (logo)
-- Madium sandboxes file APIs: EVERY absolute path is
-- rejected, so all paths below are relative to Madium's
-- workspace root (C:\Users\srazm\AppData\Local\Madium\
-- Workspace). rbxasset:// stays last: the live client's
-- content folder is on D:, which rejects all writes. The
-- PNG is embedded as base64 (8.7KB) so no disk file is
-- needed: decode -> writefile -> getcustomasset. Madium
-- lacks ImageLoaded on ImageButton (diag: watch=false),
-- so a 1x1 invisible ImageLabel probe carries the load
-- event; without any load event the FIRST url wins.
--========================================

local LOGO_B64 = "iVBORw0KGgoAAAANSUhEUgAAAUAAAAFACAYAAADNkKWqAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAP+lSURBVHhefP1ndOPXle2L+kvbUiXmnJBBEAAJ5pxzjsUqpso55xxVUqlUkko55xysYEuycrYV3LLVtuUc2u3Qt9vups7pPn3Pu/fdN8Z8Y661NwCW3PfDHn8QAEEWi/xhrjTX1674u8zfXfH1rPkr/i5z/sqvZ8pVbv9dhp6v6/2Lvp45vzh6suaXfCNrfmncSbgiWw9vx52lX9dr4jey5SRdkTOf9A1zePuKvL95Eq/In0+4MnYSF+XPJy12zCctcuhVjnPBNXmxcz55iXM+iUfuW3gS5eqSk7zYNZ+62DOfusQ7n77EN5+2xDefutQ7n7bUO5+e6J9PT/DNpyfw6p/PkFMo14X3877C+ezk0HxWYnA+MyEwn5lQOJ+VGJjPTgzOZyeF5OQkhefzkkrm85NL5vOSiuMO77e3+XjxfH5S8XxBcvF8Aa9JJfOOpGJzwvMFSeG4a2jekVw870wOzzuTi+fdckrk6kmOyHFHr7y/ZN6bEpn3pZTNe1JK513JJfOupJJ5l3ker3wdPbGvo4ffS1i+t/zksPw7ePjvKkgtl8PbOfJvDcm/Sz8Oys+BP4+sRP5c9GcT+1hvZyYWmuOfzzQ/b7mdWDifkxCZr/NPzQdyWuRzMhJ85vjnM5b6zOHn6O10exK80cP/0+QlbnM88yly3PNpSz3m8PUK5zMS/fOp5j5e+bzUJW55Lv/f0xK886lyn/k8e99SHt98ylL9HeJtverh1+fX0Cvv06+fvMQ1n7TEPZ+42PWVk8TH4n5vExeZ3+9FrvnMpMB8Cm/HndjfgWs+cQlfwzmfuEQ/N8Ec+djcFzsOucr3Ev0biR39m3KZ79ct3xev8rORn5X59yV45Tl6+Jh3PjXB/Bx4TSycT030z6clBuZTEwrnk5b655OW+uYTEwrnE5b65hOW+ucTl/rnly7xzS9d4p1fIscjZ/Fi9/zixZ75xebjpXLsc/R5+hz3/OIl5ix2yVkkxzm/aJFzftFix/zixc75xYsc84sXuXj97deu+Hrmf1359Sxc+XdZWPR1PfG3489inm9kYck3suUslZODZVfkIOHKXL3GncS4q55cJF2Ri+Qr8pByZT5SrshDwjdykHxlvp4r9MrHEnkWFchJuDIfSYudSF3qRtJih9zmSeZZ4oqeFJ6lbj1ynxvJS93yWJI5+lw+7kbaUh/SlhTClVmJzIQA0pb5kb6sEBkJhXLl4f16isxVH8/g7USeImQlFiE7MaQnoQg5iUHkJoXNKUZ+UgkKkiMoSC5FQUop8pNLFp6kEjhTy+FI4XMicERPCRzJxXqSiuG0J9lew3All8jxyInAnRyRqzelFJ7kUnhTyvT+pBK5L5BaCX9KOTwpZXAnly48KaXR19PX57UEDn5//N6S+L0WoyAlgvyUCPL4faRVwpVWhbykkui/OS85jFyepDBykkLy88iWn1ERcpKCcuRjuZrbCfp4VmIAWQkBecz+HHMS9LVzkoqQlcD/k0K98v9nWSGyeMz/jfz/LPMjM8EeH9ITfEhe5kXyUg9SlvqQstSLtKVeZCzzyXMzEvj/bo8Paeak8nnLeHx6/1KvXO1zYrf9SDUnLcFvfo/8SDevK68vv1P6ceoy/R74/STxLHEj0Rze5pHf56UuJC91ye+6/G7zLI478jH/LvR20mL+jsdeQ37n+flLXUiM3jb3L3Eh0dwvj/2NE/27WupG6jL+7DxIS/TLlf8G/lzl32f+rfrzMj+bhEKkJRQilf/upCKkJhYhLakI6UlBpCbwdhBJywJISigyh7cDSFxWiGVLfVgqx4ulS/QsWerBkiVeJCzzIylRn6PHv/C58jwPFi92YckSNxYvcelZzOOUs2SxC0uXuLFksfN/EYBfCgC/nokr/+5vHwGguRKACkKFYPwRIF6h12XfyEbCFXoSv5EtACT87Em+IhepiwrgTC9G8pV5SOK5Qg8/ToiefDmJiywQCcDYUQjaEwNhDIwKyoXP5XMUgilLPEhf6lcYRv8IzC+ugSCvMRCaX2Rz5X0CwwT+8RKC/MPlH72BAQEo8Isd3sdDONrbhKAe3i5GgVzDyE8MIT8phILEMBxJYQGTXvlxSK6u5GK4k0sEcjyupGK4eJv3mft5nyepRODnIxRTSgVuPC4BJz8uRkFiSMDKr6HQJQAVwPlx/6bc5GIBYG5SyJywAEuP/hyicPt/OXzz0DcQwo3wU7jpCSDbwi7Bj6xEvcoxf3i8nc2fvwGNHAETAaeQ423+0eqbowfJSzwKMwNCXvkcgZ2BXir/yM1JW8bn29t8XD/mSTfXVAPK2PEjI5G/IzFQWnASFPw+LPQshBIWO5G42P4OW7Dx99eB1CVOgR1/h2NXhznmd3wJP19fw4JOXpNXPrbEiaSlek1c4jDXuM8ztxWA9rZ+TBBTTBDcCkDzs1sWe1OwPwOFn1/gl0phkRhUACYWISUxgJRlhUg2wNNTiMRlfiQu9SNBQOYRoBFkPISaAG6pF8uW+ZCwTIGnoNTn2+cSeksWuxcAT6EXuy5d6sYyvuYS1/zXrvg7A8C/Ab7YMarw7wz8vp4tAFQI5kTP0ityRBGqMlQIUhUKDL+Rg0Q5udHbaYudCOU3IOXKAgWggSBV4DIDP1GARgUmXKkAVAgaFRiFXxwAjQq0AIy+Wy5xyS8vlWQMgG6kLvHIIQQVfhZ2AYFfxjILuXh1qGqRf7yZiUFkRAFIEBQjh2Aj7AR4VHoRObmJBF6JXPW2fpzH24kGfsklMQCaQwBS+RF2vCqgFIQ8bgLOqD/Cz0KQV4VgMbyiCKnyInKo8EQ9ihosk9crSArBkcyvF0KBgSC/F0eiXmPKlkrPfkzgx052Ek9YT2IIWfKz+Sr8YicQVYUKQQNCAZ498apOAWiVIEFLGOr/RSD6BykKT1SKPfzjNep/Cf+ACbDYHzBPZpJCi3/MBJVCMAZEC72vHAEBv4egXFUhLlSU9n49XoFUDIIKQsJGVN0SlwCQ1zRzjVd9l0c/AjF7CEBRgwo+haCCUJSfgeWCz1kAvngAxhShvHkY5RqvgPlz5t+OqGCj+gi51MSAOUGkyAkgJcGP5AQCkDAMyu2kZT4kJxCAPoXZ4oUAjIFQ76PSU/WnUIwBMB5+CwEoinCxS8CXsMyDZVSViwlAqwDjgSdqUKEXDYcvB6A9cQBUFagQVFWYgyVfz5aj9+fKbQIx8UoqwRws+7usmAK8UtUfrwmLVPktPPEK8G+AL+4o5Fz6Tmnvk0PgmWN+ofWYX1hCjn9I/CMUBVOC7KRiAZxCUMNe3k636i8xKId/8LnJJXoINQFgKfLMfXlJCsAoBKMq0Ko/E2JK6KuH0NGj6k/CXwmBYwAU1WYgSNhZ9ScQNOGyhsmq9Bjqargbkas3pQLupFJ5XQLQwi9P1Cdfn8qQcFQoi+KTEFcBKOCLgyABmJUURH5qmfy7FX4xNRiDIcNhvhbfOOIUoQFgDH6XQzB2n4Wkqj8Nf60K1NBzYWjLUE4UHN/wRP1bBehDuvkdsICSk0DFFqcGLwdfFH4mpJY3yHjo6rHAiIFDoWqjEYWYhr0KPf5+Mk2jh7+v8b/f8ntvQmQLQFV3Vu0Z2EWPM+5+PlfvWwDAuPskXI6Gwvq3wjcCCc+pAo3ys0DnG0YK4WdCXYa5vJ2aGEJaUjHSU0qRnlyClARCUO9X+PGNgKkAr6g/gVoUaAaCJqyNByGVIM9CULqjEOT1yiudWLzIaV5P7yMAly3Rs2SRkwow4zIAxucBs03+j1d7O14B5ujVwNBCb+kVuQuUIQ8V3RIC0DxuQ90kgvDKXFF9FoDJi3jb5AHlFCBpcQGSCD+GwXEAjP5SRPN+JmcR/7F5R9Vwxf5S6S+/hDxym7/4hRraJhTpu3lCEFmJJchKKkFGYhBZSWFReTyq+hSA/GPnYzkCtcsAmEIAlgr88pPLkJdUivyk8pgilOeVwJFSKjlCyRcK8AhAmwfUMFRBRsjFroSeqj09zkTepwBkXtBlQuVomCz5wTI5BCDVX2FqDcpze+FLqxbwSchtwm9XagTOlBiI+VgMgHF5Pqo+G/5HYWjDYJ4Y5Cz8ePL4+unlyE7Q8JkAzEmmcozl9P7bk6gAtGoxCj85fIOy/5+q2Pn/K6kO+6YXDYW/Ciz54za/H/rHr78zUdUYf9uGgQvUpkLOPqZ5Rt5nYBynKhe8KUtuOv73dOERJRj3hh5/tb/v0bB1meYCFYoMhzUkVjB+VeFZANrbCj/9e+L3y/CXsIpXgQo/kwM1Ia+FH0PftKQwUhKL4Mxthye/B8lLiwSAycsKBXoWfjwCxKXM73mxdBnVnQlxDegs7Pj4VxWggR/zfqL2fMjNrkbiMlF6USgq/Hh1Y+liA0AFXly4a6AXvS6AYQyAhJlAUOAXHwrn/k0IRu83+UALwJQrc5G2qAApi/KQsigfySbkZfgrwJOTL7dTFjGXpyqQ75bRUNaGvLxPfqnMu6tJEDOciKk9vmsvfHeW/B+BZsJZOQI7Qq8YmYnFcjtTPo4/+hyqPwvAPCkQEG56zU8pEwjmJ5ejyjWB4rxeFCSVwSH3sUBC9UUARkzBRA/BxzDVQlCKEqIANe9niyICOxY5BGgMg1nwoNojuAgzBRrhpwWPCHwp5fCmlskJpjei0bsShWl1cKWUStGFoLMg1EKMDctDyDWQswowBri4ENiouxgAv3r4xqHFDgNN83zCVR43BREpdkTBFwMjH5fcoBRNQiYfa9IURqHLMblcASD/UM0fsyTtrQKMpj8UXFY9WtUYHy0sAGAc5C4HIBVk7HEDQsld2sf0ytfWVEwMsguPvqErIBeC7/KPLQTt38JXwuzFcUUP5gnlcXs7Bj57W/N+mvtU8Cn8eI2Cb5kfKfEAFOXHgkcY6UnFEgKnJZUgNTGseUAT9iYt9SGJ+cBlfiQv9SMjuRjJywJIWOpHYoJfcn3RYkccBBV6saKH5vNY+LDwc2HJIg+SE4M21JWih+QMGQbzY3nOf6MALfjsubwqHFN8cQrQXGPAI+hiIGT4aw8/TrgiV6rChGDqonykL3YgbXGBVIAFgBICm/yfDYcXFyB5ERPCWhnjO5gNIeQXKBqqeKW4kZlc9JUQRt/J+QuqyoB/EAo//aMRAMqhylPIZScxDFYlmJVUrCf6WAyG2ZL7iyCXii+lVADIk0/QpZQjL6kczUUzqHQPoSCpHM6UMj3Mvy04EVMRVuhYBWirwjYMJpwYrjIU1hygVnoJOIbE+YRJYgC5iUUCrvjQ18NiSGqFnMK0avhTKuFPrYY3tUILIqxOmwKMgtBCUENews6G8BZ6UYjxmqzKUGAn+T1TJbdHnsOfV+x5UiEWFbkwZNbQWNMPNp8oyi8xIHlIuY9V+uj/nd62ALTpivj/8xRWYm0iX1RcrKgix4TWhJTmA+PfPC00F8Lt8mMhp+CLVZxtyG6fYwsv0deKh1+0AKMKMN2E8PHwiwLQQpJiwMDLAjAedvH5xoUAjFWOpXvCHPn3M09H+Nlqerzy4xsLoScFD6v8gkhPJvBCJgdI8AWk+CFKjzk/QjDBjyQCkNXdpYQhH2NRxIfEpV69msJHVPEJ8Ex1WHKGNufnwqJFvDIMdkn4a9UfP0+KJ6r8kJTgQ1pK4L8H4EIIxhQgc4DM48VDMB6EsY8NCC0ACcMoCNk6k4vEK7UdhgCkAiQEeVIWEXSqAJfZIoj5mABk5UuSwMzv2baXaIhif6FU1aVKdTeWp9AcjAlzE+wfSbxiUOUn6s/ALju5BNnJEb3GgZCAFEgSgnL0ubnxoa+oPLa/lMOVWgVHUgXcKTXwpFYL/Fy8P+4oDFUNEoC2IkwA+tIr4Tahq0JQixix8Jgfa37Qwi8nIYC8pKDJ7YUFgP70KjiTSiX89aaWw59ahUBajUDQl1IBr3wfEXl+XmJQXkuVYBwAJQwuRl5KSQxiArIY4L5yTHWYKYKCtHJ5s+DPJzclIsDUcDrWOmNbZqRAYlpmJH8oOUaFpDOjPHo/c7aSn10AQM3Xxuds+f/NP2BVMaYlxgApm602VJ7mRHOBcfCLqca48PYy9RfNQdqPo+Bj6K4tVNI+8hWVGDvx1eYoDE0RLx529nEVAbZlxY2UZQqwRIGbVp2lIBIX6opKtO1iouxMpdx8rOqP6pYqTQFIGKYlGkUtIa9e5YjyUwCmmmtGSrEUPXjiq768ah5QIUg1yCuLIVIVNuBLoAKUwocCLzGhMBoOL16sLS/x8FusLS5YKiBUdWhzi8wzCliXeJGU4J3/2pV/IwReEP7Gg/DvvtoDeHmYy/B2gQok8IwSJPQsBHmbOT+2whB+8QBMMxBkyCvKT8Jfk/+zobANgQ38tJJrc3qmKmVaW7RCFSvR2z+MdPkj0XA3Br8gMpMuA6CB3uUqMFOOwo+3eR/DYB5bARb1R6gJ4CrgSqkU+HlSK+FKVgC6owCkGmQIqiGxU8JRhQ7bUQg/Kjc+n1Vb9vnxqlVd078XVyUuSA4hN6FIFGBBYtC0s5iwWtpbwnClRBSAqTUoTKUSrBJVyK/Jz8tNCMiRYojJD1pQaSuM7dHTiq/Cj8r4MvDFfSw/j7QqAWAUgubnRfVMQOrrhzUfaAEonx+7asEklk8kALUSzP9Pqv9YGEwo2kIWP05NsCpQ3xwlpI4Lr+0huGLAIwAtBGMVZPl6JnSOh58Nd636i+UuCVd+L/4FSpJtO5crSgtfW2yJB2I8/BbeHzvaa6jqLiXBh6yUkFF4RuXZ/LkBX/QQogJb/lu0R5bwk5+XqGibXyX4DAD5hmGKIASftL9IPpBtMEHN/RGA0gZTqKow0SpCo/wM/CwYeTthmSmOSJWYPYGxwocNe7XSyzyfrQYz7DVKMaoamfvzSuFl6SIHFl+Rr20wC/v8Lld9sZaX+N4/7fn7ao4vqvbk5MXdvgyAUvzIk7CXx6pAws8CkAUQaYIWGOrV9gMKEE0uUMMA+45oE9cKwTTT4yfvWnG5PlWA+keRm8JKJXN/Gj5Fw9+o+tOzIAS2J1mVICEoeUBbBZY8oFV/BKAepwCMSo5KsEJA6EmtUOAlMzwthTuVz9HHBY7yGPN3qtgIQS9BKo9pQ7NHPqcM7hRtcWEYzCtBZ/OAFpAFbHOxlWVpg2FvYAUCBGBqlbwelV/2skLpw+OVMOR9PLmmQZn5S4agbPmxAFQFZ0PbeBDaPCmVHgFHlVyG/NRK5CWzWlyG3BSecrlGf47y+uZ1BYZhZMuVuVer/BSC0ospb2JayeebGf+vM0XVaaU+pgA1fEs2f9Dax6mfL+H0gr5Po+yiBTM9hNPCyq9trjYAjEIwFvqqsoxrqo/mHfXz5LY0b/NzbPO1UYQLIBh3n70tCtFGP6purZrjlf/unNRi/di2g/0N8Mnnmc/X1EBA/p5so3esuBR7gxHlx593XM9frP8vFIWhhsABAz/CkVXhWFickRKRCrFVhWx8jub8lvpMZdiGv8zvmbzfEm18VuiZSnHcsaGv5ABZGV7kwJIrCxYqwK9WfOPbXeKVX/wh/AjDGOgs7P7WsW0yqgBzpeiRtkjD4NQrFYBUhSmLFXZUf1L0iBZGYsURHg2JnUhd7FzQMqDv2toaoXk+824qv2BWASoAbQ7P5pCo6vQQcCVyLACt0oupQH6eFkKiFWATBufL1IcCUKZATI6PEHQmE14KQEKO8FOAEXCV8KZSiVXL4cdW/XlTK6VtxZdaBQ8BmlIBf0YtfGm1AlIBqJnysJMgEiYnK+y08VlBaPOKth3Gn6ohMKHJsFmakJf5kW0P/4Akpxg0Dd4KwDwz8WKhp9Cy4WwcEI1i1MOfTwWcGTXIS6mQk5tK+FUYCOrPTwArh2FyiRxJM6RQkSsEqcBse1L84f8twWbDZwmL+QdpQ2Bz0gVKqiD1teyxlWVeLwOggZK27GjrDnOHhNZXehZtTpFfhzBOst+vDYUJEz6H32vYhOxUnwaqURDGATAKxVgOk/lum+6xAFQI2oKFaQg39yn0FgJQP8c2dnsNjAuRlRyUn1sG+ywtAKn44sJfC0Cr/tKSQpIHZDEkHoA2F6gtMXokJ7jUD0deM9JTSzXslSpwrAk6WhWOO9oXaHOCsabphGWFmjeUsNeDZcwDEoAKPiy9siAGQA1zTa/fVyCoRY+vTHyYhufLW18WAPDKvCjsFkIwV4ogHImTIsiVLIJQBcaODYEFdgLDWPi78Gg+0AKQajC+zSWb/3EGgDEVuPA/zBY9RPkxpKWquxyCRv39d4qQvYI2/NXCh60Ax0Pw8hOBO61CQl0BIMNao+4KmZNLrREAsjhhYehLqxI4snWFBQuCUIsXVXATgAI8bWxmLo8QjCo/E8byYxmVk6KIVoYZ9lL9EYLMDVIxMn9IAMqREFFv51FRSl+j9gUWsGosIGSPo20Et+CLKUQZCzTtP3xDEOUn4FPo5Qj4+HGlwDCPhaOUUuRQEYoqLDWHMGROlsUobUlS6PHNy6h4k9aQUUUTLts3OP7hSgjMP16BkLY2RQFo8og2Z6jN8HHhKsNC+ZmwgZtFoGJkJ/CNkM+3+b7L+xU1p8jfR4WxzTMqDPl18tIjEkno72PstWLN3PEhsIFfNOy21e/4nscYAG3RgqGrVm21oiu346rituATVb3yPRQiOzkUzaXKuJ+BoF75t8RjVCCBZ056crEc3k5NIgB1CkSvWvTg0XyfF8uWFCJBWmH8ceGrjrwt45icOQmsFkcPP+b9ASxL4JWv5UcC84aL3Uhg6CuVX4XfkkUKwMVX5BGAJgS2vX8mB6ihcEwFSkNzPPw49RGd/NDb0VA4Dnrxim8ZQ19TCU4w8GP/n4S/JhS24S8rwTzS/yc9gKr2osrPjsOZthiqQHbKR3uplrj1HTsu9LVzmjZ5y5DXhsECwAQFIG+nWxhGAWhyfCn8wzPH5AV55I/SALAguVxmZHMTtfnZ5gEJPb2WS1Ek1vdXIu0nqvD0+Dizm6ZwIwh5Aml1CKTXIZBap7fTalGUViv5O5sbpEKkKqRK5FXDZ837saDCFhYb+tqJkKiyTNXP49fX5zPk5WwzVQ7/4P3Snxdrztacos0rapuMVoYJQlHE8rPR+2ItPgpAqYwL/CoM/Ag+PXmpVXqfqMKYMoyBUBWh5F+jb1z8v1N42XYmhaOFpL7JaWhsIgBzf1ZcSG0BaEEaX7VV+Gk7Dt/oClIq5OQklhh48jEFoFaqFX5SzWZBx7T4XJ4ftYW0DJN/thC0r2fVYLTyHAc/PXEN4AsUoOY5OZmRmVQqv8uEVCbfwNJq5E08KhCMwrXgjYb15rYWe3SWWUbd5G9KlSBPhrz5sPpbjDQDPYa0mSllSEuOIDUpFA19eQSEyzj/qy0v9sRaXwg9PQkJATnLOC+cUGROECnJESQnheV2QkKRPn+JT+CXwIIJx96k9cWoP8LPqMAlVxoAXvl3WuCIAs8ouwUNznEAlPE2c2KAi43BLTNAjIeghZ+9jxVgO/srYTDhZ5SfwM+0w1gVaCEXD0A5BoB6bFuMbQvQlhid89W8ip5YRVDhZ/7jBIiqBi0AVQEqBLUXkCC0wFMlwsPkvQWgVYHSByh/JAo+gpDFEGdqBRzJbIYmGHU+mMpNIcarPQRhlahBKr6i9DqE0xvR5JxCdd4QitObEUpvQCi9Tqc5pDBCiDFMNkUWUySR/KJRmloEUZMF3vallqMwvRr+NKpMVYD6HB2NYzElhyogoVDVnwWfKaY4k9h2YwsrCjk74mcVIMNerWorAJkPJQAVbJVwptehIK0W+ak1yE2tQl5qNRyZdchLq0S+fFwZFx5TERKCOqUTVetRcMSOrdTHnxhg4pS/gaRA0KjIheG0CYMNaPg8Z2otPGlN8GU0oSC5QhWkacqOh58AMKlIUwPyu6JHG+XLJRXAK6MKAlDfhIMKlKiitRVjW1WOzzPG+gv5MX/XRdGxBYwKL0F77gKObhQ525Gy1I8cvtFld8jP1OY5VVHGcpG2jUe/jikIxR0LQKsC9ftV1cfpD0IwM60cWWlVMgliVaE2R2tRhCCkWmOezra62CZnXkXJWYVHZRhVf4VI4v9nerVcBYAm7GWVV9SfFD0Wws+Gv0uvzI8BML4IYkPeBQUPUXcLFWA8ABcAUcwQvqoCCUUeMTgw9/NKJZgoELQAVPDZaZBYmGsboE0BJP4+WxU2xgfROUmZnYz1B/JdU0MSM+drxtg03DFnwR8G35EVghaG/CXVBL2Bn1Qxy1CQWoG8pDIDvjgA2kIIAZhkCyLlcptQIADZDuM2xRBCjwUNucrERoXAj20qwfRalGa2oalgJRryJlCZ1YmyzBaE0xtiOcFkfh6vsQKL9v+VyXN8kk9khZlTJlot5seF6VUCQLbIUAmyOszHmQt0pRCWNEEIxhqzjXJd4FxjplioAjU8NvPMUnixyk9DYAfdb1IJNwWcK6MezvR65KfViPrLT6uHI7MJ+Wl18jEBmJdCZaiw0EJJDIJaieeJKSiFWjz8tGDF/9dYikPVl6p9eyWETFhsrwI3DZH5Jsr7Hak1cKc1wJFSLb8DnAPXMJrQiwGQH6v60zfO3GQN7/NTKuU1ClKqkZ9CxVsWe7O135/JoaXLpEtMmakqNDnK+KqzQM/26nE8zScgZFFC3yT4WsxFhpGfWqGdDVLFvnx+2fYmmq/Fry+wU/W3EIAmBGbvn+T9GPaWyMnOqIsCkEowI6XEhMMchdO2GFGAUXeXWOFC7yMc+bhebShMCBJ6yQmEHyGqYTOByUqymfQwx4HEpYRgvoCPh+11S6/M/yoAF6g+e8zHCryYCoyqwThLLJ740PgrADTQ06sBoBl/s7k/hSDhZ2FojlF5FoAWgnJd5EAa839UfnGOGZIflLygAaBxcLEAjE19mHDY5AWpAFUFarsL/2j4y2nhx6N5P4KOTc8M6XTiwz5uAagQLIvmAQlErYSyJaQEHoIpjTk9NiPrYU5OAViOQlGB1QLBSEYLyjLbUZHVgfLMdpSkN0koTLjZsFdCYCmumKvkBFnp1Xwiq8wCrBRtrCa0CF2OwhGCVJyEIB+TFprkEJwpmj+UarQoyQjyxbxBQ2t9PQVhzMQhZu6gEy/GEowqlJXv1CoUpFULAPNTq+FKb0ABgcf70urgyGyGI6Mhqv74HKkax6tBA0EBhwVhtIpvmtRtwYoAjLYvxWCYxS6A5IgpcJkeTwGpCY/NsZVsnWChGUQFClKrNTRPjpjnLMwl8rl8LeYrqVotuAX8KVUCQCf/ralaDJLUSoqGqnpMpwFfx4z/LVB/cSrQqjd7dLY91uTP68JiUezvwObHbWFGc3+a/9OeSrWAs/m/aBO0aX+RKRCBYAiZDHvTypFBlZ7ZiJysemSmVgoIM1LLkCYQLDZmCAsByKscKjnm8wRmvE+VYDQHyHA4mg/kIRyNS4yB35LFDlF/UvUVgxXtKrFGKwmSA/w6AWhCYGN2cHnBI6b8Lj8x5RfzAVSwRcFnih7xV1WBcedKQtB4ARr1p8fm/mIjcDHVFwdBcwi+dMLOFEX4OVSG/FjhyOSubU2wpgZxOaNokjxWEMmMFkT0j4bQswUPe5VE/QLzAxPeRI/mu+gFGA9BmQFOjiCQ0YBwdquErYE0HlaAKyVkZfiq0xqVKEqvQUV2u6i+iqw2lGY2CxSlKJLGQgjzeFolJgQJQL5OfOVYCyqq8qTZ2Yy9cd6XBRZ/Wi0K02oFhPz6rPhyIoQQtCN5LJowtyiAs2N7KVSyPKWaHzRgtSoxOvXCFABDfRZt0qrg4vxxWjUcaTUSBjvS60QFFuX3wJ/TjoL0GniyGuHPbVMA0nswCsAKaZ8hUGJ52oWN6dFCVRQoLDTYir6FXbHkxKKPm9yiKMHoOGSsxSnqdCMRAZ/P19SvzecUpBKIBsbM+fFz2Oydaoo5bPdJrkS4oBu+7FY4Umvl38+cZ7aoQP57SgWEUmyzALRVY6nG2taaWJHEwjCTIDO9jVYZyhSNGS20x74WVR2BZyvVsRYg2zgeQH56uYCcfoAKPMLPr24vUsllX18AGclhBWBqJbIz6pGfP478gjHkZjcjK6MGGakVAkaqxFRRcNoXKIeV4AQDP+kB5H0BpCSF9GPmARcUPSwANYS2vX5Lljg13F3kkNB3Gc+VBQK+ZVfkRQG49L8DoKpABWEUduLocvmJqT8Nd/VqvfxiIXBcFVhu28fiABiFXvyJqT9VdHEegFYJmjxgqvFGI/ikIrxYQRhThby69RdG3h35y2GbY60C1F7A9IQYABkCx4fC2hKjea0YCGMwjM/vaFuMhsgEoK1+SjsMQ2HTCG0boqn2vMll0oriZ0FCQmGGrhUoSqtCcXodyrNaUJXdgarsdlRmtyOUUSeQIwAFdqL6zOfaKjGbmy0A06pRlE7FWAl3Gr8HKraQhLwyEpdWJxDk81QF0qpLXWEIRFudJtR0Xpn5POY2VRUyl6nN2zbHyPyjzUEy1K/QcD+tGm6e9Fq40+vgzqiHO6MBrowGONLqUeYeRTC/Fw5+r1ktKMztEgASlhIOSyis4TABGJ3USSaUTGXeVOoJHKqsnGTm2fhcBYxARo5tdVJISZsN/z8l7xsbh9S0h81rxtp87JuiugFFUJBGOBPMfL6pYhN+BoBS4eYbQEYTHOn1KGCIn1KJbFMJZ97TkVmj31sKAVtscoP2mF7HyxSgHd+zRRibD+RVRwnt/HTseTYvHrtPK9O24dzmQ/m9E27S+iIWV8wtmvlf3meanxniZlHB8v/WM40DR97A7MZHkZnRhZzMemSlVSIztRwZyRFpk4lvkiZAZTROTqEoQJqlcqZXFaEWQAhB5gMtCFU9mjYYOVSADixdzIKHOXHKT0AYVYASAisAFX7xx6i/ePgtAGEsz2fBF71twBaDnt5nH1fDA/1YK72a81PYaU7P5gKjSpCtMjSKNCcGxBj80pYQfk5kcG5SoOcSVShnqRuZy7zwZlTKf7CV9bGGTjtBYKdErBo0IDRqwba9RNWgVQCm8mnbX6KKMGqGEAOgDQV16kO9+dTNWXv3ClMrEUxn3o/5vyqEM+pQmtmIsowmlGc2oyK7FeWZrSjNakEovR6B9BqpGks7S1qlaZfROd+iNPYSKgAD6bUCQD6XQJOwNqVEVCKLLDREYE8hVSBhx7BY55LDkpcsyW5HUUYTXKmV8r0r/FTd6TSLtuJYtajqTwGoyk/h58+ohy+jHh4WcNLr4c1ogDezCa7MerizmuHL6oEvpwferBYJjR1pdaIGNWQ2+UA5MQBqa0wMglolLkZhdgsailYiN0mry6raVO0RMgopA1EprvBNzLxO3BtdDIAKQWtlRiVvexRzqZrl/9zm+SqMYlV1l8OqtuQ9CfMaCf8FgKyGmz7IgrRKODNrkZtcgZxUgpoK1Yb4qk7ZlqJqTUGo6i3WdhNtiYlrwLaqLmYhZkfzdApGjjSWm1lu2pSZVID+DRRLiEsAMrdIALKHTwAoEyAhrfqmliIztQrB4B489+I/464Hfw23ey1yMhqQnV6tAEyJqAoUCPLoLLFtiib8tCrMnJ+aIWjerwiJyxSCOibHkNdOilinGG+0508PIcjcn4LvKwC0ii9e/dmzxMz+flUBLszzEXLxgONtQolQk/vN4zb/l8V5vCus3ZWGwDLtIRBkKGxUnVGAUuhgocQALj7XZ51xo+pviQuZyzzIYEmf0OOsp+QA3chY4pGwTeS9dXyWUSkDQWmUNRAUACoItTJnk+nWAabYGCDoH4n8YjJUiv8DYR+gqL9YK4y0gFjlZKc/xMRAIUj1R2gJ8DKbUJxRJwWQkowGlGY0oiS9ASWZDaIGGQpHMpvk8cL0GqnmEp4EHSFIpRcw6pCqjvcHWU3ObBDVx1YXd2qZfG4wvQFF6Q0oTKtHUXrs8PMUYGXwMhTPaEJRVntcWFsGVyoByMIL+xEZvutYn4zzSdGlDO40wq8KPkI9sxGBzCb4MxoEhIW8ndkCb1YzQgUTqCraiqK8Yfiy2uHJaBIFJ1XiNOYLTWWYcElmHtAURKRFySj0uGJVQWqlfD5zbnkp/HyFEhWggk+Pvc3XiuYWjRLU3K7md2UdQErM7Se+G0CmW+T/mymPCjgkz1klcCMA2fPIr62Vbf03KNB5vx6bJ7RXKYoI1FVRSsQhPZCax7PTMBLSxoHOAo6N2rFZ7dhzY8eGyKyAE342zOfvubaIZadUICul3DQ0KwA1DI6ZngoA+b2mlSMvsxGuvDG0tNyCiuoL8HtXoyCnS4oiMQBqQUSOaZTWpmgCMM4RxkyERBUfFaCEvWpsymOboAWARgEuudKBpTyEoITAmge0x+QAs6IAjJ/1tTCMgu5vADBe3cWrPnss2Fjljb+PucKsJW74syMSQku11xyFnb2tULOKMAY6U/CIhrt6tQqQai9jiRtZzG3wtoBQYShXMcL0aAgg40vMm8Ss77+iCqWnTGeD9ZdCE92EnfyiGBgKABc0/2r7hzq8sPDAYx1fFAoSFspRCNrCB5VfWVazADCS2YhgBnv+alCcUS+HY2vFBGJmC4rTG+Q2q8Hh9HqUZrIwUhetAnsFhDpZwj7C4oxGBNPro9ZXntQyFBGyGQ0IEW7pDQhmNEZvixpMrxWF50+vRySnA4Xy+TqyZwHIr0e4yXQLK8mpNIDgqRDwedNq4WUIzV5Gfg+ZLSjiyWhGUWYrQlkdCGR1oimyC1ODtyCQN45AThf8mc1wpjFPVgtnOosGNXCxbYbFk+RKFBglaMPObBo0UMUJqMoMlBQ0OUllcGc2wp3VqPPdAk0DQQNAGctjVddOnZgcLotcmru1Te6q7OVrpHKsT+HHjgDpDzRXVYGq8BR+lSaXSRjr4b+F6QA+ps3gqmwt1AlBC1kN7e3vm81VmnaZuAIH4ZfDxmsTzlLVXQ4/htIcLZRxUFPc4e+ttASZgg4FgCunGY7sBmlapvuL9hbaENiMvhkFmM0e2Mw65KbXo9AzBa93Gnk5PXDk9UhRJNPkAflchsK0zCIA7ayw2uXHQ5B9gNrgHF8pjoW81vBAzQ6kAHJlAVITmVt0iwJk1VeOhZ9GoPNfW/R1VYCxHOBCp5co/OLP3wh/9Sjw1L1ZlR7hF6/yBIJXcPLDidxkv1pixeX9xAhVxt20BYbhrYa8NDY1Ko8fm6soQjmqCGMhr3vBicKP4IsCkcpQD5PGtsPfdrzTGj9aGaZhp3E+YfOqNs3yHZWTDwunHmwYrAuObIhIUGj/n3V+sbO+FoAWfuzLY9hLxUeVV5rVhKDk+ljpNQ3SadUIptWjJKNJoMcwmGBjYYRFEqo5Fke8MiXC3B5zd9Vyf1l2m6hAabcxTdcKv+Yo+MKZzSjJakeYr5XRKOAkzKjweJsqkaEyXzsKWeYNReURvFVyFHgNAr3C9EYBKD8m+IKZ7QhltSGUxWs7wjmdCOV0I5w/glL3FAK5PQhkt8Gf0QJPWr2GyukN8BDuafVwsSE8uxVO5iRFGap6ymWuTQCoKkrgJ5DUyjGvoqQIPP7BStXVqkACk88hAA0QDTwVggpaze1qiCtKL61KDtUm23t4JQCd5n4Cj0qQR1Usr7YAVC1QZy5UlSEbwzU3qQC0Ib7JN1sIxhVstH1Hc56at9OCRq4AUFVfQXqpqkUZxzMtPslBuLIa4MlpiDr15KYQgApT2+TMIpGOtLFiHJBeQoIwaoElPYDFyOT3nVYpoW42/51ZzaL88rLbkJ/diuyMWmSJAmQhJKYCNRdoLbOMS4wAkFMisSpvzAXaTIkQfovV4Vn7/3ibawBcSFpGBxzO/sYBcBFbYBYAMOtLgi6+ABIFn2lo/lvFj/jw115tddcWN+RqoWfAqHE4j7bLWLv7r5gdsHdH3J8VggRbyiINecX8IK7AYQ9DXDkWevZE71Mw2vvlvigM9cjHpvxvlaC8q8q7rBqgRtsh4gCo3ngxm/v4ENcCkHkzAWGygZ/06Nm2Fd5mwYNtMFXS3GwBGJFqr7a6cC6Ylln8vKK0OpQwRM4ktBi+1iHMEDmjWSAW4DuwFDRqFHBUigyrsxSADHuZLyzKqEUooxFF8hqNKM3pRFluN8Jss8nqQISAymgUwEmbDXOL8vnMPWqI7GMjtYTgtXKb8CP0ggK4TgFeIKMFkdxehHM7ESAAs9rlhLO7EMruQCi7C+HsHhRmtcGf2YZAdjsCWa3wZzTDL+FyI3zseSRQMxrhTWP43AR3Wi1cacwPMqS0SlDNFVT9KZCikyQmtJR8H0EneTYFYZ4ZwSPYFIwRKUzY17BtOIQU23gY4ko/Y4oefqzPYS6vCs70WjhM7pKHoGPFtyBdc4C87UozhaD0evlYAGhUqPhKCoTVJSc6hWSOAjACR1a9fJ+8rYrQNGAvcODWkNaGujyEnUY28bPb/HztDdQWGio97f/TMUJVgVEAEn6m+puVWiaAY7GDIMzPaoIjtx15WU3IyaiV8DeTBRUTAlv1Z01Uo8YIxg5Lp0TssfPBcfAzR22uCEPa+bP/0S+VYLXTYyXY3F5s7fXEWyAGwCVm25vs7DCKLhb6xkEwPiyOnlgRREJcyswrbN+NDX/1dnwZ2iq9+Lhc7ouOvzn0tmmD4bpFzqRa8wMb/i6An8BOw1wLvxgA48Bo74tz9xCHDxMea3VNR6kWQs+2QJh8XxR+ds+HQjAGwJgBggUgc2XqCKNFAV9qLQpZEJCihTY9M5wtyWiUvr/ijJYFMJPQlt59VFfy/FoBG+FXmdeBSGYriglBTolIuMucYbPcX5bdgYqcDpRkNkpbDYsnoUyGvA0oyqhHEb9mNgHYh0h2N8pyelGVO4iK3G6BrDZqVwromB8MZ7UgnNmk8MyoR5i5PSlw1CCY1YKy/BFUOVajomACJTl9AkNCkeovmEnodaIkuxvh7E4BYWlun9wXyGxFkADMbENhRjMKM5vhz1AI8mOGzFSDDvoqsoVGYMICCcNNHZ/jbaovJwsOqVXRXGE8CBWCpVKcEPWXqiErlV7scXWtkVA1TrURugrfagWhuV8ASfVDyLHKzQJPRpM5jQI6V3o9PPx58rH0RvgI9IxGCfXle5AQ2U6+6Im20BjXHP1YAc3pGalymwkZddBRV+6YMe3CNQX2cXs75qtoVKIJl6Pjb2aeXvv/DADF/4+5v2Kt/qaWIZMgJsSpeLMakJ/ViNyMWgEi4UeVSPXHfKGYptI78L8xTLVjcjoSZ4shRgmasNfmAcX0QCY/1PFl2WIHEngW8cR7i8YBcMnXs75U2Cng4qc/bEPzkq9fDkIdbYvBL6b6NNxl343DQM5udItVX0TZmSkPVnbV+DTWqKjGB5ePvBXAkc6wJmxUYKzgwfYWOcYNJoMFkMsUYCzstbnAhQC8fEmOHXZXm/fLCh229UFcoOMAaKYcdPLDVki571enP9QHkCrKhqYMEwkzKjv9uDCVObpmFGdSxRFezP9RzTEXxzBYK7OituSPp0ZgSvVXnMF8YYvkBXnl2Fw4Q+FXmtWOiuweVOf2oy53AKVZbQI/gi/MXJ/Arwkhfl5mGyLZPSjL6UNV3jBq88ZQmdOPSBbzdfXRcJdhcrGEyA0ISd5Rc4V+now6FOd0od61B7ft+wTTTVejLG8MJdk9EvZa4BXndKM0pxeRnF55rDxvAJGcbskH8jmqHgnCVnMsPNskJGbejHDjIXziQ0wbWjp5v6g0haOAhdMYUpFVxcjHbVuNgEyUnClMmBCa6kz7FWsFYFa5eQRm/F7YysNeRio8HuYs6+ATYLdL4YiFHhZ1POlNKKISzu6EL6NFKuA+VsGlD7Ja4Klz0cYcQgoplcix90XHAhX0tjqu4XlsR7M1l41CT6zMdK8LJ3RkpUHUcNa6bS88tkgYnac3dmKcL1YDVB1/y2QzOfsYWfHm98rvieOM6TUCQ0KR8NPcXwx+4iZtACgLk5JCkgO0VeBYJVivNE2g2altnFYAahhsjQ/YAE3z14RFvFoIKggXAHDZN7K/tI3Mlxc4BH5fUXtfDYGjCu8Km//TxkMLPjnG2kq/sCYjtcnZGByYkFfMT3k7bgmS5P5MCMx+PrUMt+CzIbC1wDLGkuz5u7z4cXm4awFItSi5QJ8eKYoYt48EBSCVne31igIwvuBhNr3ZVhfb56eNvxUKQPbj0bZKYKcnWqiQIgVnfhtQJFXYOmlXYb5Nqq7pzSji1AfDP+nXq5FCAkEjebm0WgFdWXY7yrPbRTkSWARhmYFfTe4QGvMnUJc7hEhWm4y/hTKp+NpFtRVntaAkuw3hzFZU5A6gPHcAtXkTaMifRFXugMCOSo/w5ddX+DXqBIvk/5jzq5LwmOqPaq7etR3Hp17EeNUpVOaPIZLTh+LsLpTkdAvwSnN7UZbbL6c0pw+l2QpDeU52tzyPwIsU9CGU04NARjuKCMGsDlGEvixVTaL0BDjaVMz7BH68T0CokLQVVwUgFaKqQws9HqvsmFukehR1KZMqBB+hR+VGJafKjkUaKlSCTlScaeh2ZzYI8CSkz2qDl1VuPi+zFX6G9gR6Vid8Wa3yOfbkp9cY4FWJkuRkjJ6qKAgJQfZIcoQwfp7YVqpj7tpmX7NZVCVgNNeCFOaqtdoro3oGhAtbZiwItagi3n8GgLSxJ7QIMgKNBY0YANnCU6Xw48id3F9qwMd2GkKTG+O0D9DmAK19PhujmfuzJyHBGiP4xAMwJ7MOGWkVqgIt/FgE4W0uf5L1n7oESkFIpnBlaAyCMgqXeEXOlzQm5eLy2DTHQuhFw+H4+4y5AQsdusHN7OwV8JkjHdgxCFojU5WjBojmflV6GvraZdC2x8/2+WnLi0JQ3F7sekOBVyEyub93qR+ZcnzS/mIhGL0u432mLUbUocJP7mfTKPeFCAR9UQBKr5dpbflvAWjXWwoAY/s9nMnM9VXBLSqPExssHHB6g60pdHFRNcgGZIIjCjcBIHNsDQhQLaS3IJTRhnBWq3leLUJZzQIkwstWd8sZ4mZ3yqhcZU4PqnP6UJPTj+rsXjTkjaDLuRZdjg0ozewQNcfwtySrFSGqxGwqv04UZ3WgIncQVXkjqMufQEPBJKpzBxHJbpOvRQAGMxtEAVLxSeGDTdgszkhYXYdgZhPKcnvQ7J5BQ8FqNLpWodYxKVCMZPeiJKdHlF9ZXr/cJxDMGxAIVuQRvv2o4MkbQHF2L4qyWCDpkhxiKIu5wm7JDSqUWBU26oyLnTLqzWyxgYoBmChFo5RUIZrnU8mZqyu1Ro7tT6TCJBAFgBlG8TEXyZA8s0XAFshirpJ5y1Zp2mYztyuzEf5sAo6PdcCf1Q53RjM8fA7D+uwOBLI7UJTdBX92GxycmpDcYK1p96mBM7NeYBgDIJVhjSpENkubf7PtOVT1Z0cy1UxWfRp1i58t4BGE9HBUCzNrNKtrBuLBF3Xdto3RUhhRAMruX7P0XFpf2P/HnKSkDUy/Y1qlmC5kRSvZxRIq67IkC0CqQF61F5AKUKdCzNJ0AaAphlAVEoT0+UwpNw3SXnkN3R9iiiDGAssum48qQbInCkBe8+e/tvTr2V+yEksA2qvd0cvdvTLfa9pdLPhsqKutK3R0yY3u67C5viSGwEJZm++LWVsRdNrrFzfna8JhXtUV2lR2ZbG5mevlaFvcKkxCkGpPuuCXGWPKZQFk0wTTuHcQfISbhVyWAWD0yHNilWALQQtAXdeouT6CT/q/+B8q/WF61MJdwwm75U3hp8ankvdLrkCQ7SyZTVH1pyamtkpL4DVKmOtPMRAxITDbRIIZrXIYoko+kJVfhsmZBoJ8fnq9qL3KnE5U5/SiNmcAjXmjaMwfQ5UowH50O9ZjVfF1qM0f06JJZgNKc1jsaBMQRrK6UJ4zgOr8MdTkjcrz6vPHUZs/JGF0UABYLQAsFhjXIiCGrNUoZKuOzQVmt8iqzUbHcrS6plHvmEJNwQQq84dV7eX2ozxvEJV5Q6jgNX8IVQXDqMwfRHX+sITeNfmjqMkfQUk2odcpVWJVhMwRtonaKspuRzi3XUJHVwaBF5sokTCVIDQA03DYKEMpPhBmfJ4WIAg3QlBUH4FnChRylVwen8fTYADYiqLsDhTn9iCU3Y2i7E4BoiuzCe4sqtNWqWqX5PYjmN2NwqwO6WvkIQAJPypAb2artOYQfgScXAnB9Nr/Bn4W4qxOm/Yc239obmurjmnSjltHYDfxWQDqYyyKGMcbsxqAapD7mhfuZNEJFPb/cSdIBpuxJfSl+mMFOIJsmXbhNIuG6DJjbeeZZaKF8AuZY8xSjYECp0i0x9D2A2oeMCO1BBlpZdGKsChCMUiw9vmBaAU4wcBPjwIwUeBnABgfBlMBLv161pfSrmL28xKCuqtXV1byfj1sZqY6tP19ekT9GUcXMTmVnj0nEq8w29xM2GuLGaLweAgzOTETVOkBXJyvvXyLnchc6kIm83oGhLYdxh5WdaXhWdSb9vIRgNFViiaUjc1G+pBFsPEs5fEiOwpAfZ2otZB00CtU9V1TjT7teJtttF0IQOt5p+0vduMb20LYJ6cVXw0TCQxpI+G0BUNfA0Cb66MKtPcxByi9cgJChqFasSUMCUBCku0qBFhJRgvKsztRm9uPpvwRtBesRJtjBSqzu+U05I6izTGH6twBCYPLc3pQSRWW3YWynG6U5/QKlCpzh6X4UZc/JmFzbd4QypiTY/Eko06UI78O85SBDLbF1Go+kX2J/D5YSMnpQk3+MOoKJlBTMIaagnEBK1VdJXOLjgnUFSxHbYFe653LUeeYQL1D76stGEdN/pg8l2Exc4YMfYvkMKfWhkBmO/xZmkOLH6fjcZswNZqfM4UH3sfpEi1EsPigxQgLQsLOQtJ+nry2CX29GQxjW6RSXchwnEWcnD6Ec/sQyO6CN6sVvuw2FOV0opiKN3dAIBjJ7UdIqtya+yvK7hYV6Mlo1u87swHODA2BFYI1Cr2oCiQA9Ugxhq02zFma1hsBnwWgNODrvLndrWL7BdWkgQYNVvkFxahV/Qdj6o/gi93WCjJdaQg/MZuVNhqtTGuzto7Bab+jNXZQABJ0bJPRaRJ1irFGqfHuMToRwr3BLIYo3DgLnJJUbEbhFH4KQtrm0/6K7S4m/xeFn7XCWhgGfyUHuPQb2V8y5BUFaGBnl5XH4KcAVOCpialWe+39ZqKD/n62sGHmewk8u9HNGhtQ4RFeOilicnwy9cFcn+4EkWZngSBzebaYoWGsmp0yrPUakPnUvt0OeQv84g+hFwOiuhwTfDEgivKL8z6LzkWyi97suqAaVJVHn7/4EMOYgBpzAKkAy+yrbnmTTW4yDkYT0jhrKgM+Hqo6gi7MtpGMVsn76f0EoOb/eA0SeNLmwgJEu0CrNKtD4MQrCyGlma0CwJb8cXQ5p9HpnJLCR3lWhxQ/qnN7UcXCAx1lcnol3CzP7UNV7pAor8rcAVTk9qEmbwgN+RNoKphEXd4wKpif4/cnrTfNEmKXsIFZGrUb5LHKXL5eF8pze0QBVucPKcjkTKA6fxRV+VSW42hwrER9wQo5jc4pNNjjmEKjk6pxhYCwKm9UQnKqRuYNCcOy3F6U5NqWGYURocQcm4CPhYbMZik4ME/HdhlCko/zPj5OCBJozOGxzYZAVODp/fZjFicIWb5+7LRKm04h1RzVaW4/wjk8fSim4mMhh6E9FW7+MCryh0TZMq8aye1DiXz/zGt2yevJtItRr4QgQ3cBcma9fMyiioBPeh4ZipvQPE3bc6QP0eQwxWjWVIu1H5Jv1OpiEztqA2YhqMUQDYO1CqyKT/oAzZSItMaYENg6QNuxUL6WzMvL12MPZaxNR1WfKkU+HgOgHvEOlNyf7hTm7azUiOYCo5vkFH7SHM19wtGNcmx/0c13VvVpEcQV5wf4NwogGq0SgKoA491cJBSOqsFYOBwFIJuWJaw1LS4EnITDWt2VY6AXLWzYYob09OkRAMY5uljopUuF1zi5mN49Kj2GsJL3i1pbEV5+sW7PNieHxpMpoajji7i+GFUo4TH/g+Ps3bPNVeAoiV6TAOZ/LtXfsiLkJHAtZAmKcuqMvROdUBSC1vrdAtBWg2NGB+roIguKxJmZdlIKQJoKUDnpyJkqumLpuWMhgr16LHowLGZYyQot4ceqbbP05pVmdaI8uxeVhFh2lwBIKr6ZLajN7UNz/ig6HCvR5ZpBi2NCcoMlmS2ozu2RkLbMqL/KvEGjuBj2Mu83LteavGHU542jmZAitPKGRTmWMuxkWw2VnlGe/H74fdQXjKCuYBi1+cOoLRhBbf4IagpG0OBcgQbnSvk69Y5JNDqm5TQ5Z9DsmkWLe06g1+yeFfDVEboFk6jh95I/LhCszBsRdUpFWV8wjor8QQRzqKTaEczukGqqKDMqMMm1aU7OgpFFCB+LEVmtBpKay2MoLYCU6myDVGh5vwUhIav5ug4BLcNcvg7zeoVGyZXkDaI4ZwBlfKOgYmWYnzcoyrfWMYZqtgMxtGeonz8obzgsAPF7Z6jM749AJqRtgcVeJbyXHKXJU5rD4g4BKD2KLAIxqiCss5uiS6bUgkshqIDTY12wY6sKdL+Lwk8hyBBYZ4G1d1C9EGMO0AQgVaAMCKTSaVpDYvYs+vIapClbTEVsi4yEw2b6w6g/CX9lvji2S4SAdOc2aiicFJD1mgI8TnaY7XGyVS4KQIXgAvgJAI0CXLSw+KERKQFYMP+1pVeoAtRKMHN98b59sRMNe2llL/k7M7URHXHT0TU7wRE/zWEt7Qk1W9ywMGQrizwnHpA0MzA9e+LqIhXe2PYrHV+jarO7KkzDp+T+9LZN5hJ+dltYVoJpBpXHVAVmJ/h04Y/If+37k4U4xh2Yqo+vS0cUf2a1+t+JD57ZgSFVNTMNYlpieD9NAGKOzApB646iDi9aOSX8pNVFFF4TQnR5zmgVAIYzWPjQhmaGvVRa7LOj+mI+rjynG5U5fajPG0F9/iCqcnokB1ia1YravD405A8pBJ0r0cQ8YG6vVHyr8vpRk88wtx9V8kc6ilb3ajQ7CaRpuTY6V0j+raFgAi2OlWh1TKPVuRIN+aOq/KT/j9MiLaa3sAfVeYNodEyg0zWLXvd6DPq2op3FD6pI5yyaXDPyum3u1WhzrUGLaw5t7jXo8KxDh3c92jxrBIZUgzz1jpULQuRahsmOFWhxz0iYzKJJOKfb5OA6peBARcb8IMNkgkqPwlAqr8zBZSi8+Hw+j4CzfXqEZWG2UZPsP2SeM6tNQMUcH19fwdcOPwsZEuYypzmE0lzCj5DmdVCAVy/AZwpgVL5ftvkQfmw0j+R2y/dAmFplqQpV4czD2Wgp6jBfKXDWwoz2PRJ8rGRz1pk5Ts1b8iq5QTOeRyAJpOyyenMkgjGLqhx8rpg/xAofWjhhqMwQmf6Y8erPAlDH59SxhtXgsLQXOcXNhsUR5v+0V1EBqPlCgZ7sDdZcYAyEqgClJYamC6IKQwI/rTrbXSI+nfSQym98yMv+Px4DQJkKiW+FiVeABKAJgZcZK/sYABdCUNQfgWYs7GN5OzvFsXB9pUAwrvJrCxwCwyU63qYzuwRczLxUix/MAbrEi86RViJKz4a9Ar4o9IwFuag/3cylhyAMRrd1WUAqpAhADYepAnm1PX/8T1fftcsdgQ1Yl3HHbkgOgZhH4MnRj6OPsVgSt3GNS4i4fMha0dPwgEYFLCBI2GvaSTSsZQjcIvBjA7T0BPI5GdrozEovAcjQsyy7G1Ws8rK3L29Awt6qnC5UMveW2yv3EYAtjnE0ioIbRFlOp4SmzO/xVOcNCJQ6PRvQ6ppDu2ctOtzrBEa8v8U5g3b3HLoIKdccmh3LUUc1wz9ik+fjbb5OTcEw2l2rMeDZhDWBw1hRuA+D/m0YLzuARgHgtMCv07sBnZ71aBf4rUWXd4MAsNlFFTiDNs9qub/FtVoUIg/VI+FHQFJNVuWPCGQIFZkuyelCKKdTlCB77oIGVnq04kqwETjVnnGUsOKcP4RIXr9UlEXdZTGs7UQot0fyekU5ej9fK0RY8TUZ9vK1CE6qv5wulOQOoCyXCm9cTx7D/DEJ/QnAJuek5DYJRBZ72GRensfcYI8BcLt8f1ItFhBSrRoAZrNy3CDFG61O1+qRAg1VX6VctWCjEJScIMFI41tTGGHDtF0zKm/anP81i+3t4i4qQAtAigGbH9SxODVUlavMEOtOFVGAC0JgzhXrOCFnsnls4zbHDRdWgRWYsWKI2SoXNxmiZgu8UvGpBZdu89PJD6v8RP3FKUBZfyn3a+7PToTEIBgHwKirswHf/xsENfzlVW3so+YFiwwgjW29rerGQtzYdrfUpQ5kLKVJAXN7LHQYEBoPP3FwlgIHlVnhgpldVmiZ18tNLIYzvTIKQAs+uyhb1F4UggpEq9K0+53P08/TnJ8CMOoCbJyFdeIjJIBlKCy9VHY3bmIYeez/k6sBYpIFoLoiU/XFlpYb2yuuoEyvEvVH6InaY/jLCY5Mqj8CsBGhdMKuSac42KOXxRDZfswCRrc0NtfkDggEeWpzewWEdXIG0ZQ/jlbXctTnj0j4WlswJOqPxQmGkU2OFWgVyK0ROBE8nZ51aHPNocu7Hr2+Tej1bUaPd6NAsJNgYn6uYEygR9VXlz8qleJGx0q0u1ejy7UWGyLHMeLbiQ73WnQXbkIrP8+9Wr5Oj38L+gt3ocu3Gc2uabS6ZwS8BGCrew26fZvR7duETt8mtHvXy+eKQnWtQpNrVvKJVQUjqJbrmFSTpb0mCsIugRYVG8EVyu2VnBzvC2f1oqlwBmUFIwIuFilYqQ3K5/SgOHdQjubyBlDK3Su5g9KDKOATUOqhUUM4rxelDGnzRlHtmJAcJpUqVSt/tm2uKbS7ptHkmEQDlaDkQIdRmjeAYA6/r14UZnVJRTgoRyFeKCA0kyPs9WQ+kAUzaTSvk+PjfHhGLbysUEvBRvOCvG3hSOdtGrRaj0o5jFyM+lMFyGtstalWfDn7TrBpCCxb6tgmE78wihGSgNQsqDLVXipOKlANvTldow3b0gfIsNjkAqUqbACoV3Vhl8ZoWV5vvQfNsRAU9edFUhSARv1dHgJLAUShl7TELdC0IGRPYEwBxis/6e/7ahgctbOyI23RsDfWvmJhKJBcsMPD9PmZa0z9xU1rmI85ymbVnh1d0yquLWAQeFzQYyAn87g6zsOPpezPlpUEM+JjHye8TDNo1MjSdMcLJE2eQxWfSRDbKQ8BZ1wXfRSAQTETCGRUIT8hqCsi2WFvDETlJNoNbNz8FoEnlUvMy6LhLwFYktkhxgMKwDaFoACwXq4cYSvP0SqtrdZqyDkiUxq1eSOozulHVbYWNwjChvxhNOQNoamA6m9c1B+VW4tzJZqdK9FYsBytjlm0OWfR7poTwHV7N6PbuwHdvnXo9q7DgH8HBgM70O/fHgfCTaIIm5nTc0yg0TGJZudUNHTucK9Bl3sduj0b5Pkd3jXo8BFia9Dl24SBwp3o9e/AaOgwevxb0eSeRoNrBbq8m9Dt3YIe31b0+Lah178d3YVb0OXfjN7AdnT5t6LduwHN7lVodM0JCJkzFNg4lkthhe01LDAw/1aWN4hygiZ/EMV5fQKyyoJRycuV5AyiNG9YQlceVm/Dub2SwyvNH0WIFV02ZbN4UTCGsvwxhPP6ERQV2CXKjwAM5vbI50VyB2XkrzJ/XML2RvMz7nTPodezGj2eVeh0z8rPnnnW0txBlAhU+6RQIiDM7kE4h8eMBebwsNrdIlZhnPpRQwmFH0cnizIboh/7xChC1SEhyQkhgaBUio1rTRSCdjdzbGJEXY60QCJ5QQNHtfRXAOpVJ0MYKWkl2diFifOOccaR6RQzk23mrtXtutxMi2guUPedhGKtMUb9SRhsABh1mzaHYTBnfVX9xULgaMFjiao/2wJDN2idBtHxOIWfaYpe5PgqAGPmpQZ4l13jDQ4478vbhJ42KhcgnWpumUeBx9B2iVvWVfJxApB9fLa3z7az2FE2C0CpxkpDMiu9Gp5KwYP2PjbfZ4a7xY+Pe1kFcmGR87Jvw4an5l1NwGcO4WjDYbuWMDYTaXJ5Rt0x50dlp59LCFIJMhRWAMqicba+JIZ001qi2aRmdvCqCjTrJ1PLxKmZBgSc+eWMbrEULjoM+NiLx2MUIPvpaG5AAGb3aGNw7gCq8oYEfuzTo6Jgr11DgR42LLNY0VQwgTYn1d1KNDsm0eRYLjBsdU6hg0rMtRrd7k3o9W5Fj2eDwK7Huxn9hdswULhDPh4t2o+J0GG59vu2ote72ajANQLBVtcM2txzohg7vevR4Vkjik+OZy16fVvRX7gDnd6NEtYSfiNFBzASPICpsjMYCR1Ap2+jKL7x8BGsqrgGk8UnMBjYg77ADgFff3CXPI+3+4p2YbBoDwaL9gokqQpZUJECjmMS1QVjAjkJP5nDdKwQgJUXjKKGoTtDZ8eEwIpFi5J8Am8kehoDq1CcN4QgYZjXj/KCMbQENqIsfxSR/EEBpShJhsg5GhKzAEJ1WE6FzZ8/W4b4tfj/4ZhEm2sGPd7VAsMWF3shxwTGBHCEhRO2yEguk+pVAch8pppDMEdJyzCO0jWph2JGAwoz6wWAvC0f008xgxZjvK9eAEjTWZk958SI6RWMAdCGw8b52qg+Tf9o6JvP0JUV3mQTBlP9RbflqfKLryTr0vuI6U3UogxbdTiyp+YRVchKLjPgY2XYNkUTgLYvkCcOgEb5ac5PR+8IRAJQFKDkAK0CjLW9xJSgApBVYFpiWeXHhWlJ6iivo3AKN1MEiff2i873WpOD2MxvdLxNRuA0/KXyk/wdt82byQ1HJpfaVAvgonO95rH4nj4b9vJQ5THk5P5cmojaooVWem1fngJL/yNL9T4ZSYsVIxgmixGpQJHFiYhAzJNWATdNG827n4LSzk0yhLUbzRje2oXfmt+TuUppjVEAyr6MxLCAjyD0yIpI3aLmTA7rakmzl9cCUHd81EgPHcfOijM79Crwo5mBVnPp9EK7K53lZctKjxQupLJK1ccCRt6IgKjZMYUW56yMrTUWrECHaxW63GvQ6V4lAGx1rEQb4edahU7XGgwX7cFw0T6MBPZjJHAAA4W70O/fgfHgcfl4pGgPlgePYmXoFJYHj2CIj/u2otuzHn2+TaIEGQ53+zaiz7dNTo9/m+YSPauksNHr34rx0EG5dvrWYyiwB6PBA1hefAKT4ZOYCB0ToA0TtOGj2NRwE1aVX4vR0CEMBvdhMLQfw+GDGAjuQl9gJ0bDBzEROo7l4ZMCwVb3KgUg3wBs0UTOFOpdM6h1rECNcxJNnlVocE2h0T2LBtcsKgsmUcL8X/4Qyh3jKHOoyqvxTKHSuRLlBeMoE3COoNIxIXCryFf1SMUYyWNfXy8ieWxn0VPOohLDW/Y6xh32OrII0iB5wOUCab6eQpjhNV+LANRRP3ldCeU1FA7Sukz6HVsQoCuQNNOzHapJFCCvgUzai9VLczphqCGxBSB7BDUMXghBs8NGcoM64SQANJVhMbGV0JmhrSpDfVyfE60mm/0rAkCZqSb4tC2HY4jiei0GEdUoyKiRKRGpBBsAMvRlQ/VXACg5QMLPJ+NxGjaXSP6PITCXumsIzDE4q/50DjiaE7T9f6L4oqrPpOlktcb815ZdkWMAGHcWmJqaFpe46u6CGd/omJs+hyrPmhRQ+bm52jC1WpaVKxRjUxzxRgayx1cmOzyi8rKWFKKleA1qC5fLeJsd5NZj1ZzN6RmVZ67RlhSqOGNOoNvLSgRidCZ2p1VINZftLbLhzIYDpreP0JNVjubztOBhB8vVYihPABhUACaF4UmOIJRRIyCUwoeEvrp6UgDI3J+oP5oeVEuFV+2muhHJYotKOypy+lCe3S0zvGwzUQeXdqm08kjll3m+/CE0OnVKo4V5NOcsOt0b0enehDYH4bdeYNfG/B7zeZ61cu1wr0K3Zx36vJswHNiL8eARrAidxUToKFYWn8Zc5AKmis/IWRk+jcngMawIn8BE8DBGA3vR592MQf9ODPh2GLVIVbcfQ4F96A/sEkXXRgVoCh39vu2aW/QaAIYOyNeaCB/DaPAgRoKHMBo6grHQEQwVHcRY+CjGw8cxVnwEI5FjGIucQG/RLgwU7RE1Oh48itGioxgo3I0u72a0edZKOEwA1rF9xjmNmoIVqHWsFNgxf9gb2IEW+Z6YV9yCWueMhKBljnFUu6ZQ7VyJKo7psZruXYUq10oBX4VDgVZVMIFyNoIzlJa5Zba7sPCht/lYBSvA0u83qvDja8sZQ5VjBLWuCdS5JlHrnERlwbioS0IwYiBINUjAyjigAWAoh1Mm3SjO6xYAinksp0usf2J2q0wXCQCzCD9dZxAPQBdhZFQgIShLuaTia9a1iokrHWRiawQIR8KPBRTJ76Wwymsbpk3voFn6lC1VXv08NYNV9efJ0n5GKj9xquH8dXqVyQMq/GI5QAWfjMZJG0xImqGZ82MztK7RpGdgyJgwMAxeGAInLouFwklLedQL0B5RfHJsZMq1uQLA3C/Vxy8u7I1vbjbgi+b4TCEjfr7X3pZQ2Iy4aTXXjdRFBBx79xR41tjAhrzqwecW+KWKnZVHqrOElzuVJpxV0m8nak8UmgHdgqvtxYupOXuY4GXP3uUnL5Fg0349HrWp1/98TnLQyl22ssneDE0c66FC5GFvIENdDXcdiSGBnTspIgAk/AhETwr7/jQE9jL3ZyzqizjLm94oqq4ipx/l2f0oy+pGo3Nclp5zyoLA4x5gzvfqodFBJypyOlHHFhfHCk20u2fR5lqFdhcrtTxr0OFk2MWQdI2Erczpdbjn0O6eRZ93ixwCZbbkajmrItdhTdkNWFV6Easj12F16UXMRa7BdMkZrIqcx+rS85gKn8B40QGMBqgc92IsdADjwUMC0dHgYQFgt38rOjwb5DD0bWYFl9Vb54wUNghBKk8CcEXxKYyEDmMkxM8/iqHgAQwGD2I0fAwjkaMYq7gKy8uvwkTJSYyFj2EyfEoUKmE7LCr1MPoCe9DOr+NZjUb3HGod06jMZ15wCi0s5vB7MfnFbv82tHo2oNY1IyqPp841izb/ZjR7N6LRsxY1XDrvXIlq5wrJ6dUUEForUOfix6OoEBAOSK8fe/tqHeNS7WUOkiBkIYTP57XGuRwN7ik0eufQ4J5Fk3cV6l3TqKYydfA5k6IGGaIzNOfnVBWMSrN0KavEeSzKWK9E445jbpfm9yLEaROa5WZxRYGCUHatyEQLiyJcOsWxvpgK5OQIlSDB5zSVYm2VUTXI+/k8glMKKGIFRggqIOU5xnLLbk20hQ910lFjCU7T8ErTBs3/lZoWGIWdbZmxAFTw0RbfWONLy4tte/FFFyipCYMuP9cTNwUi4HMjWRqjY/DjEeAtNVe57ebVKkCj+Iz6UxdnexZuZ+OxUx3S6HyZ2YGd8dWpDqe4tkj+T+CnJgeq9swom3Vm4TFjbTmJAVVXkkPTuUWFnzEgjVN79ohyMypNw1nN26mao5mBgq8gyQCPe3wFgGpVH11QZHZZWKt6XvlcfQ1d9M3wlqouehWFxx4/HobCbHVRAHLBEcFH9aduz7rBTfZyEIDZPajMGdDpi5w+6euryKYK7BIAVuV2C/TE5CCHRgdsc+kWkwMCsNU1i06vVm1b2FhcwHB3RuDX6V6LTradePS0u2allYUh7HDhbqwoPoFVZeextuwGbKy4E+vLb8easluwtuxGrCu7CZsqb8O6sktYXXqdQHCu5BymRRUeFUU4GT6O8eAxDBcdwCDD6eBBDAb2SkFDVKBvPdp9qwSADFcJx+HgfoyHj2K27Bqsrrwey0tOCgAJwqHQIYyEj2N56VWYrrqENQ2PYFPrvdhRfy9WlV3AyuKzAsCpkqswGT6DocIDUlDpYmheuB0d/i1odK9GLYsj/Fm416DZvVqUYL1zVgwZCLw61wzqGD57VqPevQrt/i3oCuxEG6vSbMfxEpIrZYqDEGQo3eiaQb1zWsDHqrMqP/ZRDqOG8CJQZZ55HI0s1Lhn0Opbjzb/JjR6V6GZ/0f+TeiQ73MHWj2b0OxeK2CsY/jumkI9Vaxt8eHMdD7D7R6BIc0jOAdNl5zirE6UEo45hCFH8WguS3XYgkIxjWUYzMoxiyLsCzQqUKZGaO2lkGOrjJ0aYQGDio9QtADkegN3OqdL+Djze2VwpdEIlp+jjtV2V4mEvWJLxqILwapfS3sQzWY7Ai8u5ydO66b3TxUfwReQfJ+GugQgr15pmUlN4oictsBIH2BcGGynQbgQnnBLMVeBHhlk7tP7ebxIXuJRBUiLeqsAYyNvsW1sMQW48L4oBM0kiIWgBZ3s67XSU2SnkaDyuEJQxtloUsC9pMu8MpmRn1gk4OMmMoahorwkNDXqy7SdaF7usjyeBaS5xsBFABJ6CjoBYCKByGuJDNSX5LeL2pNlPnIUgLxSFcoC8CQFnba1FEu+j0dbXRR8st1NgKcb3nxidU8QcmObWlfRuEAamjM7UZ7VKyNpCsB+6c/jbVZ6KzlSxokP5gDp0mIAyKbnhvwRCXN7/ZvRxiZmB8fWJtDunJWqLosbDHm7PKvR7dF8YI93HQYLt2EksAcrwiextpyguxsH65/G/tqnsa3qAWypvBubK+7Gtuq7saH8JlGCK4tPyZkoOoKJ4BFMhpjHOyU5ueHgIYwVH8Xy4lPoL9yDDs96AV4zc5PsHXQzFF0llVyqvIniE5gtP4/psmsEfoNW+ZWcxIrKa7G69g6cX/c2Pnjy/8C5uY+wtf5BrK28CavKLmKm9DzWlF+PyfBZ9BfuQ49vO3r8O9Hu2Ygmgd0q1LvnUOeckVC3lorOMYka9hG651BD0Lhn0OLZiJ6ifegu2ouOwh3oKtyFDhZWWGn2rBelVudaiTonc4or0OBiaD0hUKxxTkhIW0IPw5xucbSpdS6XvCNh2124A92BXegPHkEvCz0s4AQPoI95zeBhDAQOYqryKoyED6LHvx0tnrUCTX4uv55VglSJVaJA9b7KPFa66ZhD70R6KfKoIpQ8oVSMW6LGsbpCQEGobjlsmLbW/WqkwF0mbKa2UJQ9JtznQmszU1H20OE7XVcdeNMZWnO9A5WkTpkQpPbrUG0SqLq/RFtj2AuYJfAzVWRek7SPkCe+0mvhZ/cOE3Z6Ox6IhKAB4VJPNNwl5OgMZUGXysPPN68R/zkpS31IWeo1AJRCRiwHaPN58RMaouKMZZUee1s9+6waXLC31/hvadztQupSexjyUu15ZBojZ5kfuTwS+lL9mfyaKEDts1OjUYattkBhG5DtJIZRe2akh8lbuR3N56lJKYFo1R5hJyowKSJVMxoTWPhxgsNuQqNzMz/mQnDCzeb37BG4xQHP3vZxiRALHmJzzwXluphI219Y3GCOjxMdfVLdrTTNyTQAkPEv+bgf1bkEYzcqsrtRncfRty5U5/SgLm8Qba5ZDAV2od09gybHOFock+h0zaHXuxEDhdskT9fn24wB9t75N2HAvwlD/m0YK9qPqfAZbCy/Ewdqn8VNXd/Fre3fx3Vtb2Nv9ePYVvkA1pfdjDVlFzBbck7ygytLCLxDUryYKr5KlNjKkrNYHj6N6fLzWFF6RlpbqAAJwBaG5lSe3rVo9a5BV+F2gd1I+Bgmik9jJHQUwwx/w8cwVnIaU5U3YlXtXdjS9DgeOvhTfP+5/8Tx8e9hTe09mCq9DitLzmM6cgGryy5hRcnVGC46iv7CA+j27RQ1RdgxjG10r0GTZw0aPAaGzBF6VknoW8Gw1z2H7sBe9BcdxgAVbPFJDAQPC7ja2Xvo24Q273o0uGaksVnyeo7lqGHBRdTajOTzyvOZs2NekCOFQ2j3bUCHfxM6CfrikxgrPY/R0qsxED6BwdAxjBafwXD4mPybJ4qPYTx8TN4Q+HXbfJvk+5bXdlJtUrWuxfLK8+gLHUCdgy0/K1HNeWrJSY6gOFtVoRZMWDFW+61CGQNkDyH9CunOrRMkaglWKTBkiKwW/3aShLfLBYZsqPZmaL8hXYeYW+T6BHH9SVffR+6HYSjMEJktNz7uiOGUiqxRVTgyV6h7jAk/VpCDyEsvN43U2litS9Ztj58FmwWgOlCLFb+Z0edVTVn9Bn6a7yP4GDnKLH8SJ1a0X1Dcq8W5Ws0VGFZbU9e0BL/JAVoFaHZ6aNFj4VSHurwsBODlSjD6sYEgAUjVR0VobeutYzPH2TITvMhJ8CMvoRB5CQE5ov7ksJ9O++gUeAo/KjGqwliVNhb22soW383kPzulSrdzcTG5XVBkQCjHqEGqPF1SpIeKTxYK8RfDjLN5uLCcxqXyHFV4PlZ1U5jX00Xmheb42eoild5K2eQWlHxfrdnrweovXZq57Khd+voY/lYzlDL2U9rbx9E1wpC9fjwDqGHjMacucrrNpAcBOIPx4H5ReIRfO3NtTPx718oUBqu5g362tWwVUI4GdmOsaC+mQqexvvxW7K9/Fmca38BdPT/E54e/xMurf4cD1c+JEtxYcRvWlF+HudLzmCu9WsLl6ZKzmC45h9nSa0SJUZXNll2LFSVXSTFjqOgA+nzb0UUYeNkEvQU9AYZ9m9BduBPLS6/GyvLzmIicxWj4BCYjV2Om/HrMVd6C9XX3Y03tfdjQ8CCO9X2AfX0fYHPTs1hTezdWll+LFZGzmCw+jfHQMYwHT6GvcJ/m/9xrpfBRkT8mRZBGwo8hLuHnXoVa9yxqXDOi/nitY140sBdDDOFLzmAFQRU+ge7CbegObEdvYCdavOukgiwFC/4fOKfQIuHxOlGIrCjXOW0PIosfg9KKw9CXSnS4+DTGSq/BaORqjESuwlDJCYyXnsNY5JSE+Zr7PIyh4CH0B/ahSyC4BS0+5iL5/c+hpmAOBycew2jlEVTkaJsNVSFD8qq8cTR451DGPkc2e7Mlhy45YrHVDm+6OtbIbLDAkP6INIhlXlBtvmQ3iYzPKfB42FjNVho1tW00vYZc2VCLokxCkQpQ4ce/N6pB5hy57IrTKfxbi/YYpjBPaPcKm211DH9losTsLeagQ5KBoQCOVvsWfD4FnrHj1wXvuvSdj6WI2vPJ7pL8ZKbKdI8JK9VcZsatcLqzmBMm2lpjvw/2/mYkFNoiiLayaBgb8++z4W0UhlHlp0egZ22uDPhk6sOEuwI/2+YShZ8Jd802e87iUv3lJwZQwM1VUlVla4ntpWOlVqu17KfjEQgaINr8oIS5vF/K95T8TfBkD8Kb0aVbw2QxkW5jo0df/K4OLieyi8NF7fE+bm+To7lA7sLwcnmR5PEIw/JoaEvYBdJY3GB4yxE3Xpnn0x28XHDEzW3c82G3rhGAHCWj6wpdQurM2BSbi2lGwNvWkIBOzg20pSpYLq4snPyozeuX+V+GtyuKj6DHs0b6/thwa5XeoG+zqL2Rot0Y9G/FYOEOASCLGVR3++qfxbm2d3Ch7Xt4fPzn+N2F/4G3N/8R51rfwLaqB7Gx8g5sqLwF6yovYX3VJaytuIjV5RewruJGbK66A1uq79XnVN2GubKLWBm5CpMlpzHEPj3/VvQUbsNg0SEMhQ+jN7gXfcH9mCq/ATMVN2B55KyowKnSa7Cq8hJWll/EdOWtWFd3P7Y1PoE9ba9gS/Oz2N78FHY1P4YNNfwa12Jl5LQUUfr8u2QsjvBhqwkVGvNvlTQfYA6QKooq1LcJzb6NqHVr3q/Bsw4tvi3oZTEnfBpjxaexInIVxkpOoKtwK9p9G9HuI+hWmdsbJa/I0Jg5xnbvZjS516LNu9k0ZlOxLUeja0q+jwZW3b2bMBg+hoHwcfSGDqGPle2y8xgvuxoDxYclHO4s3CZKsSewA0OhI+gK7EaLdwMamMOUyvRyyUPWOFehsmAFytiyQzMFx3JUFoxIKFzvmZK8I9tyinP6ZJKEACzK6kFHyTqZgqEBhIzXiTsObcLoVm1cs43jDPeRMJcYZlHF7nfJbECIBRZprWGPIZ3JWWWugjutTP7OuB+Z+cBokcXY8VuDVV6tWYKO1NGcREdP1XvQOC8lGeX2laXuFpQEID0AfMhIJPC88rEudWfforrXRM1aTRitdv1BZKVwTlkVKNvl7LRWTnLIhsCxtpeFrS3W1OCr5gaXK8CoUjRzvaL+6OBs4Mejc7x+NVmUmVyd7MheVmgWdNuGYhYWCD1tJCYACT5WZmXRNkEoBQ2qOIa5pnGZ4a38x1TAkzGAU3tfRFvFduQnUrKzqqXb2Ag7hrZa/dXlRercQvNS4+IiJqZ6H6Eoy4AMAK26EwgatWfhF0hniFuDcEa9LCzn7C6XE7HgQehxyoPNznRPIQArc/tQW6BD8w3SQDsmp940NsvEhnsSzY5pNHPKoGDcwHAYzQVj0s4yHTkpiq/bsxp97Lcr3IyRwE4MB3ZgJLALY0X7MFq0T66TwYNYE7kO2yrvweG6b+GqtjdxofN9PL7853h6+c/w2Mg/4Gzra9hW8yA2Vd+FzdX3YEvt3dheex82V9+GbTX3Y1fto9hb+zR21T6OHbUPY2ftY1hffTtmywmoc1Kx7Q/sxXDoKEZLTmA4dALDxSdE/c1V3YzpsusxHGbR46CEwbMVN2JlxUXM1dyGDbUPY1/zc9jW8Bi21D+ObQ0PYl3VzZgrO4+p0qswGjwi7S/MK0rDMXN7NFx1EXrs+1shyq/etQrNPhYdDqKz6CA6g3vQ6N2Adv8OjBSfwmjJKQwED2EodBh9RTtl5K7RM4dm7xq0+NaiK7BF1GCHfzP6ivahP7hfwvT+ooNo829Eq38jeot2ojvAvCGV7la0edegkfPO3g3oCexCX+gwBopPYKjktCjBgZKT6CzahfbC7egN7kNn0XZ0B3eju2g/OgO70eRdJ8qV/4ZKxxgqHePSilOWP4wIm7ZluoU9hEMoy1dbLY7UyXQLvQZljShnintQ4RqX8T5r3UUQ0h6MPolsTyEEZV8Jf0dzOySnWJ7fh+Icun4r/MJZdCBqjJreUv35ZPZYAUiPSycLJPGN1eKNqY3VOWKoGoY7syrqJ2i9NnkINBFCVunFXVn44GG4mprAq0+UYirTZolkiHF2MnlFnRzRfCInTdx5zRJe2zyjWndZOzsaQdARp5CW+HmxHGAcAC344sNbm/eLqT3eNkow+vhC+FH1qYNLzMSA8phqTd1bdCY3l43PEvKq+tNiA/N1GuoK+KRqyxydVYDmmFyfevFRnlPm96Kr+jBKvZO624FLbZI5hkaIWQBqXlFVo4GhvL4CUPf2xnb3EoLq4mJ6+aj60tnTp/Cj4ouus8xsQSXbVrLaTWNzmzQz08KqlFVdTg9IkaNPpjcaWD0UwHFqY4U4sEjfHhuX3avQ6pxGi3NK+vqaCwhEdV0ZKtyBubKzGPHvwDD/uAM7MFa0GxNFBzEZPIyJ4EFMho5grvhqrCq5ButKr8fmituwp+YxHKx7HkfqXsappldxU8/3cLH9PZxtfhX7Gp7F7vonBW7b6+7HwfpncKTheeyvfwpHG7+Nww16DjY8h0MNL4qS3FB9F2YqLkoucLL0HMZLTmG28kbMVN2AoRBDzXOYrbwZq6puwXDwGHoDuyUkZk5wuvxabKq5BzsaHsOOhsexre5RbKp7CNvqH8LGqtsxV3oB05GrMBE+jjaGn7bvj2YNDP0969DEfkDPagk/m71r0R7YgTbvbmzquRuzrbehzb8bXYE9Uvhgvm84fBR9RbslL0mV11m4WdQYVWCnf7MArz+4V0DW6d+OnsLd6A7sFhU4VHwEfaF96AnslkMAEnpdhVSHc9KSQ4XXz77FsouYrLweE+XXYjhyRooibfwawV3oD7NIcgS94UPoCe5He+EOgWCtewr1nlnUuqelPUaasekmQ1duVqCNGqxgA3fBiEyVsKk6lDeAwpxOFHKZPE1Xc7rErMGT2SL9uAQgr86MBrHgp98hvRC5gIqLqCrz2ZTNRVTNKMlmYz5nz9WCjfDj3w6PBZ8rjeqvPC7vbqdK1GXaHjFXkGEGo/pEBRqDYgEhw1yzeU7UnrlGjx8ZiRouZyb6UZDMFjTjVyjuNLyaMJdKk21nuY1mtE7NG6gMCUq780TVoo92WLlf6prKhScW+sbZ2F8WAqsKNIePmZDXNhqyt098+wR8RciRlZGlUi6na4W+c1j7qLCATwDI+2Qiw+T2zDgZAUj40WWFeT8xKJW5W4Uf8w+cHiHwfFkdcKe3w53OvbH1Ju+nFV61pzKVXdP3p+GzdXLm7l5VhVw9KftwU8ulisswmWsr2cpCCBJ4HFnTud0GUXxlWa0opzko93LIfo5OKWDwsNevNCuW9+NUB0fZCD2d0V0h87mdrrXoca9Hj3sDet0bZaqjVQbrtZWlk64rvs2i6tZVXsBk0SEsLzqEiaIDAr6p0DGsDB/HVPFJzJZchc3lt+NA3VPYVfMw9tU+gyONL+JAw7PY3/A8dtc8hePNr+Jo88vY1/BNHGl+BUeaXsK++mdwqO5buKvve7it90Ocb38HZ1vewNVt7+Bs69s41fIGTre+iQMNz2NTzQNYX30X1lZRCd6INVW3Y1vjI5guvyiKa7r8RmysewDT5dejv0jhwcovw+ZV5ddjTeUlrK26Geur78D2+kewq/5xbK65R8NeVp9DbLc5KLBp8a5Gm3edtL70FO5Fl3+XFBF42n1b0F24S8LM4fBpTFXfgJHIObT6tqDVv1VybB2cbQ7sQ0/hLgyG9ora6w3uxnD4CIbDh7Cy4jymK6/DbOUlzFXdismKazFXcxdmqm/DZOVFrKi4AaORcxig0g0SXrvQQggydPasQat3veT0RiJnMFV9J+Zq78WKyhswWXkJo+XXoCu0D21Uj6FDeoIH0R3aK8qwxb8F9Z41aGJ4zUKMZw5VzPnJ4UoBhvkTBozjqhKdEygrGEc4bxBBGdfrUycbjuvl9KjdlnGpFiXIvSWZjeKVyD7DYnH14ahlL0pZ1c5hwz3n01tEBeomwEpNFTGK4kljo7T2zsrQgYFfdA2neAoSPoSXhrU2xM1K1Hl+XnmfKUiYsNeEwnyO7DXW/cY8jBwLUrjNTtlA9Wfzhlpd1l5CqSwTqlJoIRyN4YndciffF8fqfPNfW3Zl7pc60mZ7AWOhcDTsjTM7UOODeADaDmtVg9FGQwl9db+ueIsllsKVxjWObfCnd6Ews1uMJ73pTQItRyp99ljV1b6/2NSHuq7Qq4yhsFpK2cmMsNnaZh1YVFkSYCzLM+8hFkGsdJnQOQZADZ+Zx9DCCkNhG/5WIWS67Fm0oD09cx+6rEgXEElYQMWXUS8ja5zYkJWUWW1iPKotK7qbgwYFvNK5Rc1Le8R9mUUPhrl0V6Hyo8EAw1wCsNu9Hv2ezRjybsOwdwf6vZulp6/Hux4DNCbwbpKpjNGivdhYfQnToZOYDZ3CXOgM1pacx+riazAdPoUNkYvYVH4TNlfcjuPNL+BC75s42vQSjra8gENN38TWugewoeZ2HGx6AUebX8HRlldwTceHON/xAU40vYKTDd/B44M/wvNjP8X55rdwvOEl3Nj1PdzY+Qlu7/0hbur5BCdbX8Xuhqewt+Fp7K57CptrH8DaqrsFgnPlN2KE4W/kHFZX3iHh72gxx9mukmru1pq7sbbiZkxHrsVkyVVYU3EjttXejx2192G69AyGg3slp8hZ4dHQQQwF92EkdFCqqNOl12B19XXoC+7FYOggugM70e7fLPDpDxzERMl5jIROYaDoMHoDe9DqW6ePFe1Db9FuUaHT5WfRH9yNnqJdGGOrT/kFrKq6HTPVt2Bl1S3Y1vhNHOp8G4e638H+zjewu/Nl7Oz4FlbX3yeKbiB0BP2hA6IkGS53FhKmzHcexEDJcUyUX4f1DY9jfcOjmKu+H9PV92Awcha94WPoDO1Da9F2NBduRXPhFrQKALehybcZLb6taPVtRpNnneQ0GRrXuaZ0MoUVaeckqnlcK2Vypcq5EqUFYzLLTBCGc2kW24ei7B5RgWrioB6JNIR10XKLKi+3S9QfW67UxZsOQ4xMuK+5BcXZqgC5QpUGHoSgnaSiWJBiRxR+sZHSmKU+fTYLo0C0XoN6YiN1MYcZY8tPY2OGqtaOzoTUOpvMXkLN+dlqMj+Hz4lvryH8uNtbHa0ZAqvhsTV1TUv0z38t+cq8L9PErkphR5t7hVkMgAvUoHFvtgBMXcKkZCGSl8SNmMjSIrdIWZqL0qzAwa1oaY0oy1uB7sAR9AZOotm3FYHMDgGg5vCCBoBUdeqoIv1+ssNUzQXUWYXzthxT08kM68En+Tv2KImKYz5PK7qSOzQ9fQK/JLazaAgcv7+D8OOCorLcIdS7ViDI/Ins7qhWy3qalsreDq2S8cp5Xo6ssVG5TEJcnna5rV59Q6iVMyjFC0KQtlTVAkAamY6p+qPpqLip6ARHt3sd+j2bxFJqxLcLQ74dGPRtx5BvO8YK90mIO+DfjuXhI9hedydWFV+FtSXXYn3kOmyMXMSakmuxsfQitlXfhC1Vt2Bn7QPYX/8Ezna8jhMtr+Bk28vY0/gYNtXfia319+FQ84s40fI6TjS/gVOtb+JCx4e4p+cHeGLoZ/jOyt/g3t7v4kTDizjZ+BIeGPwRnhz7Cb4z93O8MPlz3Nn7GW7s+i6u7XgPZ1vfxI7aJ7C26k6sqboNa6tuxVj4tLSbrK64CdtrH8a6yruwsfpuHGh8AjvqHsDayhsxET6FVWU34EDDUzjU8BT21D2EFcXHMVF8FNORs1hVfh6ry6/FmoqLWpSpvBGryy9itvwajIaOoa9ojyhCtpR0+beht3A3hoOHMRY+gZHgESnGMOQdY+U3fAqjzM0xR1e0F6PhoxgpPoqJyDlsbHgA+ztewd62l3Go/U1c3fs9nO39CPs7X8OWlmcwW3sP1jY8jK2tz2Ku9k4MlhyP5vD6QgcxWnoaw5Hj6AsfwmDkFKarb8OG+sekmr2x6SlM19yD8Yrr0VdyDN3hvegM7UVH0R50BPcIANvYkM0qtH8bWnyb0eBei3r3ajR6mB9cIxMqBKDCb4WM8hF+VS7OMa9AWcEEImLeMCphMa36gznWvKFLFjJ56Iid1Sob6uiBGBH1x1YsbuTrRVUeAdiFilymaxgKMxdI4wWaLDCfrs3QPBQQ6ioTkhWb4iwjS9iLkGeWKsVUnIJPjYfVfYnQsnuK1ZBBYRc1YzVQE+NVM4anM8haWbYQlPyeGddTr0K18Y8fXeX3JM+31ndsg0m6Mu/LVALtygKZ3MhM9Bqr+ljhIz4fGA9AsaxfyoqMP6b8bJMzvftE5gYlL8dqE5e/VOXM4dnDP8IvXv5PbOi4GYUZnbJ3QXfnckRN21/i3VTUa0/zgmxBYeXVAlBbY7RC7CWsmNyV/J5tb9E+PqnuJmnoy34+voa4NCdxVE0rwbxyMTnNQFs8M/CncQOa2g2JZX0UgA3yzsjwgFXdcCZ/QTjXq8UNevWVZbFXb0CqtnXSxjKk1VvuyOB9+WOi/tSPbxptzjm0O+dkeqPXs0EU36B3qwBv1L8bK4qOYiZ0GivEoOCEmcg4jrnSc9jb9CDWRK7FqpKrsSZyHmtLr8OGshuwpeombK2+A7trH8L++qdxoPGbONHyHZzreBvH217CgeansLf5SVF9Z9rfwcmWN3Cy6Q3c2vn3eGbkt3h56p9wc88b2Fh+AzaX34Jrml/BtS1v4+H+H+E7y3+Fl6d+ijemfo1XJn6D50Z/icdHforruj/CzvpnsLbyDmwnKOruQ2/gIIZDJ7G15j5srb4X+xqewJ76x7G/4Ulsrb4HayvYjH0nDjc9h+s7PsBdnZ/i2rY3sb/uMeyquhe7Kx+Sz9tZ+yC21zyAbTX3Ylv1PdKCM8mqMNUf82q+TeiWfB2NGbZgiIUfjtWFDstzVpacw0zpBcyUXo+5spuk/3C85ARmyq/DdMX10oazreVp7Op8EQc7X8Oloc/w4Ipf4PaJH+HswCc41PUOdrV/G5uansQa5iebH8Ns7R0Yo4FD+Xksr9B838qqm7Ci6gasqb8fW1qfxebmp+VzNrc+gzWND2N14wMYKr8a3cUHRQX2lhxBf8lJdIUPoiO0Hx3BfWgv2ov2wB600DLMtwENnrWoc61CtR3Vc61AFcfzHJOodE4KAKtd0waC42LyEMkfUS9DCYtZIOEKzg74cjoEgG5ZJtUq5gtVxqla9jXncNdMh0CQeUBWgd3GX5Cjchyf01lhHSHVvzemknTPsKzhtNvkbJXWqDqbF7Tb5mSwQULaIPI4bpdit9SpM40sYKK6k8KFMXKVljc9+lx1sLEGrgJERp1RuPLrGCcnc3hfFosg8SEwTQfcmRVI+EZ8L2CsvSUKQVPsiK6rNNCLV3+xEnUYuakRFLD/KKMNFblr8fyJH+JfPv4vrO64gMLMXl0Kk1anRQnjoWcBKMf0A/K2jpixIKIhsUxnmNBWKrypVbKjlkUMWTrOcFgWj7Oqqz19LGiwUZkgFJsqO7GRWimrImlMQIBx8beYkxrHZkKQThwh+vVlcSOb2tjTGl4XBdG0VIsddhF5HddSOsZQm0/nlkExEuWh1bwNd2ktRfBxSoPwo9obC+zDaOFuAeCIfxemgidF1RFys8VnpaDBGd415RdwuPUpbCy/CWvKrsXq0muxrvxGbKu5C5sr78LumkcFfocbX8Clnk8kZL3Y8wEu9r6NC91v4arON3F117u4oef7uNT9KZ4a/QVeWvEb3NbzHrZV345BP62ndmKgcC+2lN2Cc/Uv4ULzG/jOil/g+2v/ip/vnMfH6/+Ib479FI8NfSHqcW/z89he/wTmym/AVOm16A0cwFzZJRxuel6Ad6L1BexteAJba+7H/oYncLjxOZxq/g7u7vsM31r+C7w0/lu8tuL3eGbkF7ix4wMcaXwBe+ufFHDurH0Y22oewKbqu7G6/EaMFx/DKNVW0R7xG+xidTbA0bhN6CncItZb05FrsKbyJmyuvhcbqu7Buso7sbryVuk/XFV5K9bX3oNdzU9jX9tL2N3+IvZ0fBvHut7CrZOf4+09/4xvrv49Tvd/Fwe6v4O9HS9jR+tzWNvwEFbV34vZursxU3M35uruxUzd3ZhreABr6x/A9tbnsbfjNezteg072r+NbW0vYHv7i9jU9gym6+/FaOX1GCi7CoOl5zBUfh69JafRU3JcINgZ2o/24D60BfairWg3Gn0bUMvqMCdFPKtRyx5B9wyq3VR9k6hka4yDEFwhH4vDDW236H9orL+slRcLIz5uostuEwi6+PvNsDd/SJxo2ExdlNWMcE4rCjMbpC+Qh10UuoKTBUMWQirhYK48CkM2RXNmPgYnUXUETrLCTmDEfr0UChuN6uxsvT5GN2ktoticHvN4hCDvY6GFr8saAY2GpVZgvo61+pdw2QCO+4HsbflYbpuiqzweIAC1CiyKj8vMr1AzUws7zvSK4luQ94vaycSWldPMwBgacAyFVV8ejb0Zz5fCmVaPkrwRdBdyAuAcalxrEcoZgCetCe7UasntxYNP/PXMUdiFZQpDTQY0p8d3HQ1t2aai0xZembrgvl0uI48BkLf1edq/xxYWvo6eWE8fq7lsW2H7itjPZ9GyytjW0405u1vmMQWEbGsRvz5CU80LeK3I6kFtrqo/LhSiGSkPwcfDwgerutahpcezVlTfsH8nRvy7MR7Yj3FCMLBbXFhWhI5irvgsVkfOY1XxeWNQcAEbKi/hdMe3sLXqbmyouAUbK2+RHr1t1ffiYMPTON3yGs62vo6Lne/jyYkv8MrMr/HS3Bd4bOxzPDrxD7hn5FPcOfQZXpr5HX594Es8P/sFtlTdhxXha9Dh3o4OzxZ0+bbImFafbze2l92K16Z+hQ9X/xn3D36EB0Y+wonWFyX/t6f+SRxueBEX+z7Gvqan0e8/KM3KLISwpWZT9e1YXX4z1lXcib31T+BA/XM43/EW7uv/HC+v/DWeX/4LvDP3c7w2+Wv8YO4veH7sZ7il7yNc3/MBzrS9jlPtDN+/gzOtr+Ng49PYWH071lRcwiwbtCOnMMYQlCN19DAMHcIUCyxlNwr4dtY9is0192FzzSPY3fgCtjc8ge2Nj+Fw+4s43/8OLgx8iBsGPsXpnnewv+tbuDj6Cb5//k/4+TV/xVNrfo2LY5/ieO972N/1KvZ2fht7O17C1pZvYlPzk5hruA8z9XdjfdPj2N72Ag50voGTvR/icM/b2Nr2Ara0PY9t7S9ge8eL2NDyFGYa7sPKujswXHEN+kvPojN8GM2BXWgO7EBn6AB6io+iM3wQXcWH0R48gJbCHWgp3Cohcntgp7Tz1HkIxGkJf60KtKeCTjbOCZSLzRcdZxSA9BykAzYh6M1uFwi6sloQyOmQiRa6UZcU9CFAdSiTIpwNroQ3o0YGCjj/q+0vHIvjAnltLSP46B+onRimG0PMSRRMBWxvS9GOjqipsFV/UQVoXNQN0BgKW4NWHjE1IfRSSuA0h8/NT1HY8uuLCuQQheQOte+Q8OXX0NY7hSAVqeQnGQIv/UaeNELbxueURS45hGGsGVqrv7KfV9pbYhMeYnhgNreJoYGsrdSj0x4ai/OHx+UurEIFswcQyl2O4txRlOQOw8vNVwIno+yM2lP4qZceD1WgAJCTGGa9JOGnFVr25RF+um6SI2cxAOrjUsKXPB/bV6oFdtasgFdZVpRSjqK0aoRl0TinN2pEFRKE3NNBNcjl4aVcz5jdaULedlF8NCioE+gNoSKrWyY4GvLVdp7AY75PHZRXijkmpzjaXTPo8qwR9Tfg3ST5PVvNXV50EMuDh7E8eAArw8cwU3wKqyPXYHXkAtaVXY8NFTdja/WdON/9OnbVPYAdNfdhb/2j2F3/MI42Po/zbW/j9u6PcUvXR7i182M8PvQjvL/qt3hr3a/w0d7f4PM9v8dHO/6A3xz5K/7P6/8L/3j6r7hp+E3Mlt6J2dKb0OXfI+0ldGBmjx3Hw/r9u3FTzwt4euwLHGr8Jk61viKV46Ntz+Ng89NYX3EzZkrPic0V7a0mgmfE+IAh7IbyO7Gv/kkcbXoR57vewDOTP8dLU7/Bm9O/w0dr/wmfbfwX/Hrnv+OzzX/AW3O/xnOTP8EDI5/hXNcbONv+Bm7q+Rh39X2O+wZ/iGs738Ku+kewsfoubKm6F1sq78faspswFblaRszobMOeReYcWaBhr+K22odxofd93Dn6Qxxsewknur6Dp1f8DG+v+j1enflHPDT2BR5e/lM8MfUzvLvzj/iX+77E58f+jCfmfoG7l/8I5wc+wdn+D3G85x0cYTjc9iLWNj6I2YZ7sa75CWxufRYHO9/ExYHPcOf4j3Gi/z3s7X4dO7pexrrWZzDX/BBWNT0o8FteczOGK8+jv+wMBsvPYaD0KgFhF1tjIqcwWHYeY1WXMFJxHfpLzmAgchY94WMCQRZJGtgu4+Fs84xaenFW2TOjVl7O5ahwMgymAhwSw1WCrySvXw77BVkYYXW4KKdDDBe4T4V7l2VTXVaLmBu40hn20gzBjMkZswSGw252ckg7GYcK2EGheUDCzymFRbOPmADkzLwBoC1sRBeuRxWbVYQx9ahgozdhCdypLFKyaKktcQLdVIJXVSBzg5oL1NyjVYD07LRhuXiGspBiwuDsxMD815IXFXwpBY8rNb+Xupgg80sFN36Wl+CjewuPdXnJNJZWCwFolheZReNa7qYCjJi9pRysbkIguxv+jA6ZV2RViWAigFwpujjIFjzsHg2CMGpGIN576q5CCLKgoZMc1XL8abWyctJPCErjs0KSeT7mBglAtrHY0TY9qghjjc7a21eUXi1jbDQmtbBT01L689GphZvYOsWOnvDroOlm3pgUOwhA9vOxqEHXliZWecWR2VpU0TV5LXroz+fbKG0tw76dAsAV9OFjvi98HNPFJzFTchJzJWexsfwStlTdhm2Vd2Nr9V042Pgobh/6EEeansWplpdwqvkVHG/5Ns61vYkHBj/DPX0/wB09n+L58R/hk02/w6+P/Bn/euO/4V+u+yvmL/w7/u3qefzlzL/j2+t/gWu73sf++m9jXeXDWFd1J1aWXECrZxvq3KbRuGAlOlybsSJ0BPePfIBbOz/FLV3fw/2DP8CD4z/E1V0vYVXkEiaLWXndJ6Nx46Hj2F33EA7VPY0T9d/GDR3v4bqOt/HI6A/xyZY/4pmJH+KqtsdxW/8reHb8E3y+5U+4toNN1vfgVOeTON76KB4e+wyPDH6Bb43/Fk+N/hS39HyE6zrewzVt7+BUy+s42/oW9jc8i121T2Fdxe0YDu3D2ipOsNyMWVGAbN5+Epe6vos3V/0TvjPzKzxD0I39BF9s+Cu+N/sHPDn6BR4b/TG+tfI3eGn6l3h06mN8su93+NG+P+PJFb/A/aM/xT2jP8Ftoz/E8b63sL/rO1IUWd/0GNY1PYYtVHid38aR7ndw//Kf49GZX+Hc8HdxbOhdbO1+GavansB08wNY3fIQphruwlDFeQxXXIfB8mswWHYVRisuorv4KPrKTmCo8hosr7kV49W3YLTqRgyWXo3e4tPyeHvRbjTR9YYuM76NqPeuM2ctaqkKPbMCQW2NYTGEfoP94nBN49Zi7iPO46H7dBfK82js2o3C7FaU5HQiInPFnCWuF3MDqj/N/SkABYLGZ5ChsOT/bDuM6QUkDCWfT4DRMSnFzO6bULeAITCLGaaIoe0uCkECUiGo9nYFKcWySoK2dJJzlEEHWvCXytwyfQwpsOy+ELbcaIGDxZFChZ0Jja2ilO9BYBuc/1rK4oIv7Q5empXKZjazfpIjbDbMVci5kM6VlbLQSJca0c3FmpvGAGiWmIsC1OZn5gvELieFPzwudqbXn3GWMAYEXBak29O03UWWiBsAUv2xEKLKkLlAqkAqN3VYJujYpiK7dlM5gtYgjiuiCo26VGeXiDw/IIA0JgXyGuXS2Mzbsrs3tUwanG1zM3v8IvwlMZMcbGymkQFzheVS8OiX9ZRcG0nVx4kN7uKQ8JZ9YZ71um/DsyF6u8dHK3qaFNBkdCuG/NslBGYf30zxaUwXn8Jc5AzWlp7HurKL2FhxCVsqb8HOmvuwp/YRHGx4Ele1fhsPjn0f13a+ieu738PVbe/ibNtbuKHrAzwx9mM8MfIzPD74E3xv3W/xbzf8Ff/z7nn89Ogf8a/n/hU/3v1HfLThn3Dv+Oc41vY+jre+gy11z2Jd9UNYW3UvJsPn0es7gEY3VSA3tK1CY8Eq9Hp3Y0/l3Xhx/Dd4ZeoPeKD3B3hs6DOcan0My0Nnsb7skhz2Hu6ovh+HG57Gxba38cTgb/DI4M9wrOEpbKu4Ffsa78XWmtvQ6tiD1aU34njLE1hTej321T+KVcU3YCJ4AmNFJ/DN6R/jjek/45mRn+Phgc/x7OhP8czQz/FA309we8/neGLsC9zc+32cbHkVO+sexlzFdVhbfQnrqm/DjvpHcbj5edw7+AP8YNu/46PNf8Ln2/8Vr879Gi8s/xnemP0NXp36HZ4Y+Qnu6H8fj4z8AC/P/Apvrf8tPlj/T/jJnj/h9sGPcar9bZzsfg0HO7+Nrc2PY0vLk1jb9BB2t38bZwY+wtG+D7C7+3U5h3rexcGed3DDyr/HtbOfYKb1acy0PY7VbU9gU8ezWN/2BCZrb8VE9S0Yr76E4Yrz6C89g9bgbrSF9osaHKm6iKHya9FfejW6io+iNbgXrawUF+1Gc2Abmgq3CAgbOKpnTr1vPWq9q1HlnkKFc7kAkHtNqAA5KaIqkNMjdLGmzVYvqgtowMrCRwfK82i3RTMF+gs2SwGkKLMRflm8xJlhHXlj6Ksfc/yNfb3aDmNDVVcqW94ILA1VJVcnUFOVZ5WcKEBJj2mzNAsaqt50jM4WPghXdahW6GrrjZ06KZZ2F8KPEGTYK/PExvRA22pi1Wd+DX4PwpTksFaBrX09CxlUfeLVR5AZ41LN8+nWNt3Xa5WgHhl3EzAa8EWP7u/lF3en1aHMOWL2ndZGjUftfK+Gukp6gjCm/jj1oe8ghCCTn1INTtJqsF8qtwx7CS/dtREgANPYotIgH/tNKMzDXiZCj4akFoAEovr0cY6XTc9UoqXwp1TIWFsog+FwHYrSWA2uld28FoD07WP4K8uIcriMaEys59tc0+jgflyvLhPq920TF+UhcVPeJouGBvzbMESHlELCbwdGC/djoogmpeyRuwarSq8Wxbe18lbsqLoLO6vvwf7aR3G08Zs43Mj83su41P0OHln+mcDvpt7v4bquD3FV29u4f+AzvLHml3hz7lf4dNvv8c/X/wX/1yP/iZc3/UyU4RMTP8K1vd/F6c4PcaT1fZzoeB97m1/D/pbXcaDlTayrehAjwTMYDZ5Bs3sDmlxr0eXZhtq8aXS5t2M6dBWOND6Fl1b9I15c9VOcaXsKU6VnsTJ8DbZW3IPD9c/g7oHv4+mxX+KJ0V/j3TX/E2+t+nccaHgEPb49GCo8huniazAaPIYuzx6sKbmITVW3oMW9Ueyy1pXfgDb3NrQ5d+CGFc/hF6f/De+u+Sd8uuHP+HTNn/DduT/grek/4uXJP+G58d/g8eFf4pHhn+H2vu/j0fEf4a6hT3H38A/w8PIf4931/wf+dOz/wYXRJ7Gx+jYcangU4yWnMRm6DsuLr8a+uodxsfsN3NH/Cc63viFq+q7l7+AfdvwFf7/1X3C89TvYWP+wNEJvbH4QGxsfxlzdXVjX+CD2dbyMS+M/xtXD38fh/g+xu/tNbO58CVs6XsGx4Y+wb/C72Nj9MjZ0fwsbOp/Hps7ncXjgXWxq/SZmGx7BTMO9mKq/G6PV16Gz5DDaQ/vQHtovYfBQxQX0l55DV8kxtIX3oS20B22hvWgp2oWWou1oCmwR9VfnXYsG33rUewnANahxUwVOocrFnCCV4IjsNImBULfnEYSs/lbLnuh+RHK4ja4R/kwuXGpChGtEuRjezAPTG9DJvyWaJxhbLBqPiKO0NEOH4UyNwJ1OpUZX6VJ40xh5sVLMv+0IXCyISgHDKENplaFK07ycAFBUm4bGCkZ1enLK5AmNTdRsQbbWJYdl5pdWWmxujqk/bZy21WT2AkprjJkbZiiclRSa/1rSFXlfapMzCx1cFOKUHKDCLba3wypC3dRm93dwz4fmBAlBa3VvQ2CrCLnNLTcxIounqQDFR0zIzmqOJlWdKWxYrjF5Pf1hsbRuoSgTIISksZtXSyoDQaMACUCGvTw6nsa53FoJdwlBniAXynBsTQDIcTaGzDrORrXHj+3ejlAGiyFqZkBXF6pGfi5vsyjCMJiNzWx1aTDqr80xhU7Zx7FaLKloPEr35NHCAwK35UVHxVOPezbUXXkvRtizVrgbK4MnsKHsRqwvvRFrqWLKLmJzxS3YU/MgDjc8iaMNT+FE4ws41/KqzOte1fYaLvW8i+emf4Kb+t7DDazudn+AqzrewB0DH+Ob0z/Cd7f8Bv9+8S/4H3f/G17d8xPsbvwOznV9F+e7P8KB1jdxqO0tXOj+FJd6P8O1Xd/HkbZ3cbT9LSkSjIevQ5d3DxrdG8Sqqcu7FY2O1ajMWY5W5wb0efdiT/192Fx7Mw41P4IbB9/F6c7nsLv+PuyrfwjXtL2Au/rewc3dr+J025PYXXsf2l070e3Zg24vnWmOYaDwEJpdmzEeOIpe3z6BbbOTjd670e7eJkUYFlJuHnkZ/3Hzf+E/Lv5v/PXcf+KPR7/E9zf+Hu+s/i0+XPsXvDv7F3xr+e/w5syf8Z3pf8JDK7+LJ6c+wVsbfoXP9/8ety5/Ec0cd+Msr3cXmum84qX5wXZtOvZvwa6a+3FV5ysYYBNz6DBuG3kPtw1+hkPNz2NHw5NYX3s/5qrvwFz1nZituR3TNbdhpu42bGt9Gvu6X8Xenjexp/dNHB/+EOfGvo+rR/8ep4Y+xpGBDwR6B/rexvGB93HV8Mc42v8Btra/hHWtT2F102OYrLsdo9XXY7DyLDqLD6C75KgUSPpKT6Oz+JCAjwqwuWgHGgNb0ODfKCqQoTDDX4Kwwb/BhMab5MpqMfOBrApXsDLMmWLuUc7j9rxeVIih6wCq8wdQybA4p02KH3SVLs5uRSi7RTwFPTI2VyMKjHZXPLp0qUrCUk54cQDBl0ZnGLazadHDk1YGL4/swmE/rubrbGhs4UczBDYpx0Jh20RN1cYROlZtzTAEw18xXFCHaus2IzuKpRlaG6WlZ9BsupNVngaAtgdRNtyxCkwFKHO8cRCk2rM5P11ZyRWVHrPrQ8NhAZ3s8oj32XcilUrRhMNieyUQ1FBYRtdMOVtzASptaX3fGdiMOvcKuJJpQaWLxC34/GlqM6WFilLJ/8mRyi1zdnY2t1ogRdspqjbu3ZD76GVmRtd8VIGplQI1Ao+A5Alm6Egbix76etUIU/lJEaRGCiMB8fLjBIhaWtGxuTZ3AE35NCGdRmvBCrQ7ptHlWoNezzoM+rYJ9CaLjmNF8DimQ2exsui0WFHNFZ8X1TNXfA6zobOYCp/C+sgl7Ky6H1sr7sJW9tEZ1Xes/llc3fqKnIsdb+KOno9x78AnuEjV1/8+Xl73M9w9+hGu730f1/W+j2u638Ydgx/j2Zkf419v+Cv+193/jpfW/xCH2l7DwfY3cX3/p7i6+3u4qut93Nj7KW7q+3tc6vkMtw5+H5f6P8O+pu9gtuIujBdfQKuXqyvXozxvApUFK9V0lE4rDq55XI/1pRexpfx2dDqZuzwlrTrjtMf37cFsyVm0OjdJNXlF6AyGC4+h271TlGSHZyuGA4fQ7d0tvnctLu4z2Y4B2lQF9qHZtQm9/l3o8u9Am5vV8SO4aejb+OzI7/DR7p/hrQ0/xvPrf4DT3U/gut4XcLr1CVzT8Tyu6XoRm2tvxfqaG8RxelX5dWLKsDJ8LZYHz6HOw1zZWjSy4l56BOOlZ8Qdptm/EXU0cvVtFQB2+ndga+1teGDiJzjT/hp2NTwmkzPnOl/H0fZXsLv5m9jR+jQ2cNyv/m6sa34c61gF7ngeVw1/gNtX/hB3Tv0Id05/jvtmv8DDc7/AI6t/icfmfol7Vv4IF0d+iL1db2MjCyktT2Bl411YXn8rxmtvwljt9RgoP4Pe0pPoiZxAJ6vBxQfQHj4gSpC3m4t2CgzbgrvREtiGFs4+F+1CK5uoAzvkSjBWmtYYApDzxBU8+cOoLhiW3dDV+YMCQTZAl+a2qw8g/xay6SDTALex0eKyIzFIzaiLGqXSNJUOMHSM5ngcAUj4yeiqKEBVe1R9/Hum6rMVWFF3UTMDnfW1LjA2j6fwMyNx0utXJBZbBJ82ROteEntkh3d0W93CCRPdZ6zKUF5XJkYKdRIkiQWQqPW9bXJmSMu1lB5kMZQ1ANRwOPYcOUYpChjF9ooA5GLzGARlp69AMBAtR8taSRYykpqwquk0BiO7UJCo+TrZoJbOaQ7u0ihHIE0tp6j2WKmNP4QbZ3GLuUg8o0kXikvTcn1U5RGGcttAkYWNYlr+pKnCi83yMndYK88j+NS+nkAlKDkKVyNhMheWW1fmxvwRNDPf55pCp3sGXa7V0r83HTqG5QEC8ARmi6/CdPis2MrPhM5hdclFbCm7C9vK78SmsluwsfxWAd/uqgdxqPYJHKl7Codrn8bBuqdwTet3cHv3B7i5+z082P/3eGb0Czw+9iPcPvAR7h39FG9u/SXuGf8Etw19D3cNf4w7hz7GQ2M/wI+P/B7/+cD/xP/93P/CK5t+grMdH+FU1/s41vEujnS8jSPtb+KqnvdwuvNdHG17Cyfa3sCBxm9hqvxOrCy7BT1FR9Hs3SwNuMUcuM8dRiR3BFX5y1HBPKdrFlNF57Cy8GqMFSrUp0JnMRlktfoCVobOotG5Bh2ebVhddp1Arq5gFWryp9HgXINGxzrUOubQ4OBiow2od6xBg3Mdml3r5droou/eWrR4uFh9E1qcO7C2/BJuHXwTN/a9hptG3sR48Tm0uvdhpvhGca3pDRxBm3cnuv370VK4DV3B3VhXfglH6p/AmdYXMVtyPTr9bDDejK6iXegs3IuJshOYrDyNUjYRu8bFIr83sAv76h7BmebXsa/uKZli2V37CO7o/T7uHP4c13R/iHN8Axn+BBdGPsbetu9IS8x49a2YrL0L65qewLoWFkeewb7eV3Bp4lPcMPY93DfzOR6e+QKXxn+IY33fxc6uV7G69SkpkIzX3YHxulsxWX8bxmtuxHDVdVIl7is7jT65nkJ/+Vm5zXC5I7wf3dIqs1caqLtCh9AZPCCN1AQg84J1EhLPoIrN0k76CS5HrZP/d8vR4uay9jE5VIFB0wMYymmGL6NeFrLb3R5MW0kozAhKCiT021RfQBkhNe0wBaksflilxx0itjWGlVg2KXNuVwsUNhRVmyudA1azUp+Mz7Fnz06EcbqEbjCZyWqpL9voZDGTWc5kFKEcA0Ku77QL3GVOmOYICbpxTsNmnypAsbmXKnBc4/NiB9IX686OLAJM+vyo8FQZ2p5Agd5iJzKpFk0BRHYDL3UjaxnBpxCk3T2dH7jxTXbqJtD1uQiOJBqL0iiUc7fNUsWVYojs0dBcHD9mkSLAfJ1RgdZ8lG7LwfQaqdLSeYWLg7hGMpzehDJuzqI9uMkDSlhMsIlJqVpW8RB6PAQgD9WjqkLm++x9BGajKEU+xr4/VnoZ/jZynC1/HO2uafQwVHSulhneKYa5hfuxvOgIVhVfKxDkhMbayPUyrbGj8i4cqHvYKL37sav6IeytfhQnG17AyaYXcZSV3eaXcKH9Ldzf+ymeH/4xXl/xC7w+9Ss8vfxHuH/s+3h0+Q+lpeXp6X/As1M/wVMrfoJXN/wML0z/DD89/Wfgw/8LP7nxn3B123u4pvd7ON39AY50voerej/CxaFPcbbnPRxuew3bG17A5rqnMFt+LyZKL2EofBadRfvQ5Nksyq9YVkKyWXZImmsjuUNo4byybw86XNsxGjiB9ZGbMR26GhOBk5gLX4uRwqNocW1Q2LnWobqAKyeXo84xqw7OjhnUOLi+chVqCmZRnj+JivwVqKYZBCdggtz+th+jgaMYKzqGsdBJ9PuP4FDN0zjU8DS2V92P8dBZbK+7F3eMfBdPLv8ChxqexEzZBfQUHUKjbzP6mHoI0bX6GuysfQRzJZcUjr5tqHWuQWn+clQ5ZlHjXoVQ/hDCBcMod0ygzbcN57u/g9v6P8F+TrZU3SYV5o0V92B/yxM40vEidjc+j91t38TBzlewo+kF7G1/GWubHsN0wz2YbnwQM40PYmP7szjc9yauHv4YZwbexa7Ob2JT+5PY1fUiLoz8PY4PfISNXd/CxvYXMNvyOFa1PIY1LU9guvF+LK+7HWO1N2O89mZM1N6K0ZrrMVx9UeDIM1h+Hn0R7SPsjZzAIEPmkhPoDh2WajFnjNlE3eBdg3rjjk2rLW6rq+P6BOdytLjYojWOyrx+lObR3r8bJbKKk7b6WglWw9Q6UYcyERK3V0S2zBnXppgpgo6lyWSHycGp0jPGBcbAwM4JWxssC0Be+RjhJ25QUl3WokhsHWdI7fb59eJUoWyrMz6EBJ6Gx0Gk2r0j4kBtF637qAALvqTqs2FwPAAZ7moI7BbIMd9HAAoQZcubrRDzPreeJawM6+1sC08DQHV/pvFpEPkJRchP0L26smjI7NVgS4tWbLXPTyAouT6FHtUgn8fbakLKcLYGJZl0WaYpQbOOpmWoGlQVyJYXVYIS9jKslcXkamZACPJz2etH/7Mg3V0ytYgSyWqOnrJsTnnoljZOddTm08dvVPbuNhdMoJWLsB3TaKOVlWMKfe71GPJtw5h/L2aCp7EmfC02lNyALWW3YWvFHdjFZuW6h7Cv9gEcbngc++uewIG6J3G4/mmcaHpJKrsXut7Grb3fwzNjP8K7M7/Gu7O/wrszv8F7q3+Fl2a/wItzP8FPjv8Bb6/7Jd5Z8xu8t/Ef8cXhP+OXp/+MPz3yV/zfb/8nHpn7HOc6PsT1A5/iwtD3cbrnQ5zu/i7OD36MM93v4Ejba1hV8zBWVd+PlRW3YajknPwRdQX2iYEoh+w5U8qxKt2LOyyb1zrcW9Ht3Slwq3euRpNro4S7LHJ0+Xag3bMFTS5aVa2W3RZl+eNSlWxwrkKdcw7VBStkRy9PBR+ny7FrDdo9W8V+nzPMtN5fV3oD9tU+hLNt38KxxiexNnIjhv3H0eE9iE7ffmypvh23dr6PVyb+hBdG/gm3dn2E9VU3Y2PNLTIJszJ8EasiN2N92R0YCZ5Gu4/mo9tQUTCN8oJpRPI4ObEc5fI9TqCMxqaudTjW9Azu6Pk+Tjezz/JRrKu8DcvLzmIschpDpScwUnoaKyquwzB9Csuvxkzt7Vhdfy82Nz+BXV3fwtG+d3Bh+HPcM/FLPLzyH3Hr8s+xte1ZDNVcwoqGO7C94zns730dh/rfwcH+d3By6H2cHP4udve8ig0dz2Jzx/NY2/Y0ZpofxXTzQ1jZeLdAcWX93ZiiS3bNHZisvhlj5RcxwT0pVZcwVHoV+opPoCt4AG1cB1q4WdRuq2+TGK42e1ejnrtOHMvR7FqBFuekTCqJFZYY9HahNKcdoWzuIK6XrXJcnCTTH+IFyOkPvc3HGP7qXuFYvk2dW8xsrxllUxt86wbDKFCPBWAUgsYhJjspIBCVkFaO9vDZryVHoEfn6VJkmf0jmawKm0VLdIK2J8XsHSH81H1GJkwWAlAhqFMftjJsd/wyxJV+QAO7bAM52yJDBcgjjy3zmOOVw6VHvNL6Pp8AZFsMw1/x/tPdutEWF1Mhsm0wOsFRCm9yKQpNvx6BSNt5tq3wKi7MzO/JKBuVGpuWObpWJ/fJSWFPn3FozqCxQcytmVealVI5srhRnMFWF53+sMDjKkpdS9khtvRseWksmEAL11LSxICNzRxtE1MDmhtMoNM5gwHvZgmH2dS8pvgCtpXejp3l92Bb5V3YVnk79lQ/iCP1T+F447Oi+I42PofTLd/G1e2v49qOd3Bt1zu4b/xTvLPul/hk3T/irdlf4a25X+K12Z/jrbW/wPtbfo1/uu6f8YPtv8f3N/8BX+z5M/7lhr/gP1+cx399OI+fX/oD7h3+Bzw69RNcP/z3ONP7EQ50vIUdra9gf+urONb2JtbWP4qp6vuwsvp2jJVexEDJWXSFDqC9cBfqPetkf25x3kAUgiWyCW0WI4XHMBk8J9Cqda5GhYO5Jg7rT6HGOYtKx0pU5HNZ0JwAkCE0Q+d61yxKObCfxykFLhwfkwkhqj+Guu3erejwbUWHdzvavdvQ492NLs8utHnoMr0X45FT2FRxi6QPZkquxVDwGI7UP44Hun6MJ/t+jc2l96DRux4zpddiR8WD2F5+P4YDJ9HITWzeLejw7RJlW+tajXJ+jwXTkods93Cx+y4ZISt3rMBQ8SGcaHoaDw39GBfb3xeYbq2+T0bx2IA9UnoSI2XH0V28B70lBzFUdgrD5efQX34GkzU3YU3Dg9jW/CyO972BzQ2P41DHKzjR+z62tH1TQuQNzU9hY/OT2NH+IvZ2voyLY3+Ph+Z+jXtmforjQx/g4MC72NHzCjZ2Po/VrU9gtvkRrGp+BKubHpTJk1V192CO+1KqbsHy8otYTpuu8msVgFzGFNyNzqLdaA9sExccWv53+OlwTcNYbcZvd61Eu4eb6NgO04WafM4Fsx2G4XCDNENzG5wuRWJjNJ2b9GPOBLP6Gx1dM44sCj7r6sJKrAJLJjNM24sCUGFI6FkAEojWCkvygGaLHAGojdW6EZItMIRfVkpE9wvL3hFVfXbDnMKPqo/hLgGoO4V1L4j0DTIEJgBj4W+80YHd7mYbnakCqQatwqO6k/uXuARwztQSuNIjyFriQY4sO+Kh8vNFd3/kRyGo9veOpBDc0uCsTtC28dnO59qjITDbVQjAErlKPpCOzNxKZbzKCL2SjGZRf7KDQyCpuT8WOBR8VIFcTF4nIS7DZ/Xq65LcSFdgLSIZampQQfuqHO7ipYdfN6pyOePbjxbnCgl7teo7h27u4HXOoJPhm/j5TaPbPYd+70bp8RsL7MV0+CTWRa7DnqoHsLPqXhyofwLHG5/DmeZXcHXbazjX9hquan1Fr+2v4ZrON3B9z3u4a+QjvDL7c7y35jd4bfaXeGf1L/HJ5t/hH3b+Dj8/+gf89Y5/xa+O/Qm/Of5n/Osd/4r//dp/4D8++BI/ufbPeG3Db/Hyxp/hjpWf4XjfB9jb+RY2tXwb65uew4GON3Ci+y3M1TyE6WrOsd6O/pKr0FV8DG3BvWjxb5eiQZlTHUZotcRrOTfPeTZjRdFZzITOSyGjxbMZVa5plDmopGjguRwluZxDHUZFwXI5hdldEkJX5k8K+II5AwjnDCCY3Y9ANptzx9DAgoh7g0CVEOXrlBXw+Rzun5DpoTrPGjE87Sncg8nQGUwUnsaq8EXc3/sZ7uj8BBtK70R3gPtC9mI4cBqz4RvQ6NmMMtpGsVHdsxEN7nVo8WxHlXMOpQ5aTM1geegMpkLn0OhaKyF/V9F2TFWdwsmG5/DC8j/gtt5PcW37O7jQ/i72N30Ta6pvE/eXrvA+dIX3orf4sLg+0wWmI3wA7TQ/DR3ASPU59JZpVXdT82O4YfTHuGboM3GYOdjxJg50vooz/e/hbN/7OD/0Ae6Z/jFunvwRTgx9iH19b+NAzzs40MuCyXOYrL0To/QkrLoJk9U3YJB5wchxDEROYqzsGiyvvAHjFddhpOwa9IaPoCu4F73BAxgI7pf9xzJCx2Zp5ySaXCvQ5ZlGh2cKNfmDqBb49SCS0yaGqOGsZml/YcXXz8VHovi4R1i9MwV+shS9OFpdlXA1KQgH8+TOPtlAx6ZlPpdAIwA19KWrcxEK0krMPhDdAmfVGau6DF91qZIqQfEOlQXs7CKJmLWcFoBm3abk+/Q2DyFonaK5XzhJVmp65Zq42KUAFPiZ0Tc756uzvqr4rLrLsEpPGqAVgBoOU/lR8QUkx0cYypY3OT7kEX7L4o4Jg+0OEALQLSsli+GRLWvswWMjsu7d0Iqv2bomANRF4wo/69CsFVrO69LCh/s3CEANd02111R0ZcSNbS8mD0gHZ5qYlma2yh7eBscIyjK7xbJet7LpQiJpdM5jk/OYePfR3aWpYFycmQnBDgHfHLpcq2RJUbdnlVjUjxbukS1sK8JHsCpyFTZV3Izd1Q/L1MbZlldxTetbuKHjQ5nXvdD5Di52vYcbet/F9b3vSjX3oYm/xzenv8Cb63+D19f+Bm+v+w1+euCP+Kczf8IfL/wzvnzwS/zrzX/BX+/5F/zHO/8D/88P/098fuqPeHjip7hh+cfyh3Rk4EPs730Hu7rexMaW57GDfWktT2O27iHs6X8SqxruxHj59RiKXEBf8Wn0ho9LqwiT6OXOSZQSaNJYuxxlzklxX+nz7cdk0Wl0e/ehwbUW1c4ZlDsmUZpPWI1JzrA4lypPFV5IphCGUUqY5Y0gkN0jTiWEnz+rVwotVbLcaIWoQqpEPr8sb8K8xiiKc4cFnKGcYQRzh1GVP4tW13YM+g5jXeRmnGt9SZTaaPAsVlAdFh2Xim+Fg+Niq1DtWm2qvTukwNPk3YJa51pRgl2+XZgKXY1B7yHUOWcRyh9ER2AH1lfdggO1T2JH9YPYWHUfzrR+B+c738WepqcwVX6T+AIORU6hv/iYKLGRsvPooNVV+AC6ig9JSwuvvSWH0RU6jtma+3Cs+10c4OqBpqdwoOMl3DT6Oc71fYD97S/hZN/ruG/qp7h58nOcGfoY1y//Ia4Z/QH29LyJVU2PyRRJb9kJ9JedxGjl1RitvBZ9Eaq+QxgoOYOJihvkjJadR2/xMXGe7inagwZOi/jWoMZD6I/JSoEuzwyanBOocwyhOq8PNQX9qCzoQWk2nY0IQeYCue5Sw2BZnM4WNQEg52+LkZfKRemyY0OmNAhBWvNX+1bAlVZjKrc6+WFH4HQyQ0NgNSjV3BwXGemSdIUaix0ErG555OgbJ0F0HwkBGA8+exbex3YXgpD7hnWPsO4SdiNhsTMGQB2F48yvXV6uc76c+CDgFH6a17Pjb7xP83yxkTgJh5e6o9BTxVeI/GV+OBIDcCYWyXEnheDiREeSQo/qr4D3JRcrAEXhqWuLAI8+/2YTGyvEvjSFn4yssU2FDcpSzGgSBUhVx8quhLiyh1cBaBWgGB7I3o5GlNLKitesFlRk08/Phr8dMr/bW7hVrmptNYoWx5R4/KnfX78oPz2z6HGvw6B3C0YLd2GYzc4+LiPaivEiVirPYlvFHdhX97hUFk80v4Sr2l4XRXFT98e41P0RLnV/LDOvdwx+itsHP8GDE9/Hi3Nf4J3tv8V7236Ltzf/Dh9s/kf8/OCf8OsTf8AfL/0z/uO5f8dfHv0X/Purf8X/91f/G//14X/ilQ2/wl0rf4wbpz7H6bFPcGL4IxwZ/EB61dYw9Gp9CjP1D2Ci+jasrL4bE1U3Y7TiOoyWXYfhkqvRWXQADd5NqHTNCvBKHQaABJxjJSLM2zlXosPHheJbUedaLfkzQoqwolIL5w4hnDOEYE6/GHRWOSYRIcCyadTZJ67d3ky6FXeiMKvHwHEUodx+FOX06sntFZdjmnwSfqGcQQFmUU4fQrnDKMoZQHHeBEb8JzATuojJ4HlpeVlbdhtGQuekObjSOY2yAvrmzaGey8i5Q5h7RQg/11rJA5Zyobx7M/r9+9Dl3S25S9pJtfu3Y1vD3dhceRt21T+GqYqbcbrzFXxr5g94aPSn0op0oPE5mTOeq7xJ3KJpi0U1JlXZ0AF0hw9gsOQEVpTfhMnyG7C8/EbMVN4pPYXTVbdgpup2bGl8CCe738Dh9ldwsP1l7Ov4Ng71vIqT7K0c/ABHpG/w25iuewDLa27DSOVFTFTejHWNj2Ft06NYXn2TuMl0Bg+Kt2AzjV/Lj6On+Ajai/agPbBbGqZruB7Us0ZUPRdI9flWo8s7h2YXt9v1o9ExjFbnKOrz6Q/YIXlAcXsRGywde+NVGpK5+pLVWHZ1sFghFeASs4i9Evl0XU+tXFCkEKME6eVTE1Xr32f3BdsqL0NaWbpOwEahx69ZJiE5Ycjqb/zOD3sWqEEDQa7GVPjpGs3EJRaAnAW2M7/RvR5aAGE1V5qeoz2BqvQIO1sNZosMw9zMZVr9JQxZOc5m+Ms9v3EgdEjujwAMwikADAn8fFL84PyvGqESht4UKjyt+LIVRi2vtCWGuzmkITlDixnSm5dWI8BjHo+HTi7M7VnwafjLj/k8jrbplrZIFqvFtLBvRRXDXA6Ec96XPmlZ7eLowjwfZ3pZ9Kjh/o68cTQXrBCPP4KQtyUP6JxDn2cjhn07MBk4jKngcQHhUGCbuLlsLr9ZevrONb+Bq5pfx/m2d3Gh7T3c2Pk9XKLLcvdHuLHnE9zc9zFuH/h73Df6OR6b+BHe3vkzfHby1/j+od/hu7t/hx/u/QN+e9Uf8cfr/hl/vutf8F+f/A/Mv/tXfPnhv+P/9/v/Dz678Q94bPXPcd+an+KuNT/Fxakf4ujIBzgw8Kbkk6YbH8XyurswVH0DxipvxVVrX8Hhlc9gOHID+ovPojmwB9Xe1aj0zEnYGHFOosQxhohjEiUFK1DsmEDEuRIlXN7jnkMDJxDca9R+qYB7Kmh0QcU3hEAO1V2XuBMzfyhWTHQlzmw3t9WYk+FxUXYvCnN6xKnEm9UGf7but/DltMvrBHMHEcjtgy+7C94sett1y20/91kUzGIyeC2mwxfEK3Bn3QMCumoXd2tQ4dE0YDXquELTuRp1rjUSFlc4GA5SEU2gyjmNTh9zjTvEhTlSwDWlc1hbfgFTJWdxTfvreHjiF7iq61XcNfIpnpz4NR4a+RHu6v8MN/R8jDMdb+Ng87PihLO9/kHMVl2PibJzGOOOlLJrZE3mbMWt4jhNS/1+Aiu8D4OlpzAhtvu3Y1XNnTjUQRX4FtY3PYL1rY9hW/tz2NrxPHZ0voKNrc9gVeOjmKt/BGub2Hv4BNY2P4apurswLNA9jJainWgMbEYjx+UKt6IlsBMdwf1oLdoj43KEYGnBOIpz+tHhmUWffzWaneNodoyiyTGEpoJB1OX3iit0UVYjvBnV8GXoOkzZAyLzv3YZkobABBTVIZulPemcGqmR0VcWULh8nYUKgoxglA1yUklmDjGi5qbG9NTuEWYxQwBI9ZcSkc+3Vy5cJ9g0XLYFDR4CUBWgBSkfk0XqVvUtcQv8VAG65r+WyByg7O/lJIf29DH8Zf5PoCfVXr0SgGyNkcpwFHReUYG26EHg2eKHQJAh8DI/ChIVfvZo+EslSGMDWlyxCmx8wgjBZHV+ofIjADlTyMowHV1Y1LD5PFvE4McMeVn15SywmiKYRmiGxwaADIe170/ne1n9JQCrcjpRwyVF2R2m2EEQ8nYXGvNG0CG29VxWzpC4X1pfGAoTjk1SDFkpezr66Ofn3YqJwv1iYko7K+7tXV16FQ7WPYLTjd/G8YYXcbzxRZxpeRVXtb6B6zrfw3V0VO5+H9f1fIibBz/FzQOf4u7Rz/HU1E/x0rpf4J2dv8YH+36DH535HX5y+vf4xwt/xr/d91fMf/Mv+N9f/Cf+7e1/xz8++q/47MY/4rG1P8OTW36Jhzb+Eo9v/iXuWv0FTox/DwdG3sLq9qexof1ZrGx8EAM112OIdlprX8bRld/GaORGdIdPotq3DlWe1Sh3zyDimkREILgSxZwv9c2ilArCuwHlnjkDwRkZxK90EjK8TiHMEDeH1koEYLeAzpnZDGdWc9SNmAt6XDwZ3FjWBk9mB5yZ3FfRCl9um4CPn+vPopV7j8IuuwferE64xdmYp0OA6c/uQ5N7M4YKT0hrzFj4lICvjEUOx7TAr96zARWOGRTncyqCBZspaYGhCtTweBY1jtUSrjP3WO2YloLMdR2v41TTi3hsxY/xwab/xKOjX+Cuwe/j7uHv42zHd3C64xXsb34eR5tex4H6F7G24g6Ml5wVh2iqv57wYUyWnseKsuvRHz6JvtBxdLJNx79F+vYmuUyq5hKGy89iqPQs1tbdggv97+No13ewtflJrG98GGsbH8Km1qexvvUJbG5/Dhtbv4l1zU+KCw3daKgACcDe4qPojRxHe3CP2Gg1+Leg1rdaFGFH8BA6ggdQ512PcB7TCN1odU+jyzuLTvc0WhxjqKNvZX4/qukKndclC5JYDNH1mMwDqh0+QSjhsITGVTIt4k6vlatHFrHrMnbO/esC9kpxmCmgu0waCyvMDZYjmzk84/AcbWCWVhZWdSPIplpMLRVPUd6XydE3gRp3fsQqzLoVjrdVPUoxZBnDXj+SlmnYm7DEhWWLXQK/RH4sOcBFBV9Gq72LdQaYoa9aXVnwxQ6hyFCY8GOoS/hRAWqujzt+tfDByi8PASghcHTvb2z/ry5At60wDH/ZDqNtMbYBkh3lBJ9ti2GxQ0bXTM5Pe/TqoxMdhKDM+4qVfZXZ5RGrAPOo+uM8L9tmtNJbxWXjOX3S3Mx9HuLvxznfnB7U5w2hpWAC9VSAecOSE6zNG0Rzwbi0vtD0gHCktVWvZy36POvR590gO3knuWQnfAIbyi9hHw0MaOxZ/wT2NDyBg83P4FjLS+LQfHXXe7i29wNc7P8QlwY+wd3jP8SDkz/Gk9Nf4JWNv8Kb23+DDw/+Bl9c/Qf88e4/4Q93/Av+7aG/4l+e/iv+90//T/z40u/xq/v+greP/wEv7vkdntv9a9y/8Ze4a83P8NC6n+PcxMfY1vv/Z+u/w5u+t+Rx/P6/N41mcO+WrWLZkmVZlmTZlnvvvXcbbAwYm9577723BEKA0ElCC4QASSAQIECABEi/4datd/czv2fOW4Lsfn/7PK9HxuFmE+5lmHNmzsxJ1CTtQ1XiThTGr0Ve/FJkmxcgQz8fJcYVKItZivzIOUgI60UM1d+gSugDyxAVVI6oQOWZNCPhMM+DwzwLpoh2RAfXCEBGB5bJHo1MkHep0X5lUHtnI9wzU5icP8GP7WTMmmNNI7PoPOzwH2aTUE7+tZfPw4FAgqRnsoy4BEGCJIGRf83fI+HlJ8EvyDNRfr7KOwPmgHokBo+CLbgdpsBaGdW1PtwlFiE2qBbR/mXQcr9IcYWKdUCt7ABjA2pFGebZn5rM1TMLcQE1yGUdZsREOeGripyLzQXXMWDbgz77DsxOO4FZKScwO/UMWuM2okA/B2nhtKBMgEM1Wn4NDUG1iGFbXRgvMzqQph+ALbwTltAOpNIgH7MO5YYVqIhZgazIyYind49teZFTMCZhL7pte1EXtxZlMUvQnLADzY4daErYjdbkd1ERvw5FscuRb1yEbP1MZOunIV07gGS1Mu7GMjw1pFn+fydGMFx1NJIjxsmvi8YnAwaOu0FVSA+pRwIj9n1zYfbjXjUHBgYmeKVC5+WUqxCGInAcDpFSdRMCeQtMj6DUa8a5bvx5OWJFiBSx2xE0zIoAlqUPMcNvWBz8hprhQ+AbEiPPe4gRnhyj2RtMtiejMr9W1F1P156Po67b1ye9v66QA3fAgbI/JPhxd6iVYiQ3SCqCB9mfAoBkgG4W+MYfA3/7w6B/8X/hNjMTAN17PPeVh2JxcYsdyqdYW1xf8xHwfN/gmKuMvGJ+FjvMKzGEyq+wPzY7MZFBrC+8BmE2l1rqMSW7i8qwsEHG3LNLRMkXYwYYAVBUXYLaMPeJG+93lcw++vfcLI8/Vr5ngWooz9dcP2a2n8sjSPCj/YUAGOvN4qJMxDDYwJNMMB0xXukCdIk0xvqXyb0vWZ9y/VGARP8S+dpdVC7WlyAKIA0CgNlh9LNNRnXkLDRFL0Nn7GaMjd+LgYSDmOg4gsmJxzE16TRm0+6Sdh7z0y9iRe5VrM2/jk3FX2Bb2ZfYXXkbR1u+xpnuB7g69TFuzXqO51ue47fTP+PXM7/iL1/+Ff/107/j+6M/4vmxX/HF8h9wbsp3ODj6IfaOvo/ltV9iT8tdzC29jPrUw6hx7kNJwmbkxq1EftwKZMcuRLZxHspjlqPOtBalhiVIjuiDKUQBwOjAChiCqhHFr4NqYAqfiIljzmLRzIswqfphDKkXFqgPLIHej4f3TCQuF8WWQgUZW/DwZFjUdTCrqqHyypDdH8fgQAEyO/w9FBAkwAUOT4Kfhw2+AozJInhEeGVBHZiLMO90+HvY4eNhgZ+HFX7DrPJz/QRc7QjxTJG9YKx/nQg4BACNTx4ivHNlfHaDHi0uBr8Ksb+QAfIzjvWjEqffK7tMAjdH+Djaecj+g1pgD2hHi3GNXJYkhXCvOxWjLXskzbrXsg9FUbORFjFeTMhkXzHBDYgKqhGmrA+qgC6wHLFhzTBSiQ1pQrp6EsoMK1CoX4RywzL5sT18JOLD2mAIqkemeiJazOtQblyKMtNSlJuWyu1xvX0z6uwb0Zy8G+Xx6yRdOlM/DU5NHxLCu2AJbYKJidEEXlU3UjQTkaGbDGtYpyjekQxH8M+X8vUU2QHyAoeMtwAmv3wYfHKg98pEtHeWBKVGjEhG6AjWatoQzP+uyOw45krHsBX+wywI4L3wcJv0DhMM+fMChioF7MojAMZJJ7EbBL35BhvgTTsNR1sBPNfj10OihM0p462r+8Mdn+U6jXtpdKbtRVrhNPI1PX8sRyfwKYzv/z7uAQN/+8PgPwa8kIBT7v7E/6fcAr9KgAl4Neq6HgHvpcePIPhH1/jrGnmHyfkbL0H4c18BYMBbyu6Pj0yPOz9m9bPU6H+3wGkUH6ArPYLxOtJDSvFDenkV8HPf5boBkGktHIHpARRmJ0XkDleTW7wAJH+esEaWlXsoMfasADRKqgt3gGmy1yPY0e9n8c6GM6BMmB6TXux+yuibIAGnFEIyYPZh9l82rH4FSAxg/h/V3xbkR3SjNmY26qIXYZR5i6QYMxB0wH4QM5LPYI7zHOamXMD8tI+xPPsKVuYwnfkzbCq4ge0ltySYc2/Vbeyvu4uTnQ/xycAT3F/4DE9X/4jfzv+C//j7P/Bf//nv+O9//hP//Pt/4a93/4IHu37Ex7Of4+KsJ3iv7yGW1t3ArNIr6M46jQrnPpQn7kKRbQOyzcuRaVqMPDPPreYg3zAXZcZFsrh3hPfCGFyH6KAqRAdVy6chpAYxYfWICx+N6vQdaCk8CJt2AkyhzYjiPtC/RABGS8DxYvpwHiI8sxAywimglhzVjkRdK1SemQgZkazEsRMAZQwmI+SIm4YwrwzZ7wV4cGRmn20yVLxSCC2HzzCLgJ/PsDh53vJpga8LCIURMqnbJxcx/lXQ+xdD65uPCJaGU2ARhVoRb/jXo33LEeVTIsp2XGANEkPaFDuPf6XrP8Ou3Rz5+1A8sQe2o9IwHzPTj2FCwkGU6WeiXD8fcxhBlvgh6mJWIF09XvZsscG1rj9AqhHDXzt5tdBRCPKvkN2qNbRNkl/StVPgDFcK3FmQlK4djzj+ugZWIoNjdEQv0jRjkKOfghzdVORFzUJ57HI0JGxBpXU9iuPIAuch1zhHwhOc2j7EhzVJWEJ65GRkRE6FTdUBY2CVXLvoGY5A0SOgBAlBVbAFlsPMBGk/JSyBoakGYYG0KaVLmxzLlNwF6wxSZbsc+4YJgH7872CoWUAwYFi8CxAtwvjcAMgSdpax+w+Lhy8rcYUFmuA7lJ9GeDNUgWxwEBmhXhigxyCdy8aiKMUMTHiZHCOBpsq+b8ibagySKw+354+CR4gL/F49twIsjzaYPwaRAQYoO8D/c9/LUAN5su9TAO7laPt7QHQxQyUAIUiED08WH7vyAPm831TBj54fFwOk+MFx9xUQsuJSic9WPhXDozu3SyLvJaIqGhEecVAPJ6tTfH1yreHpkPtfBdASRMSgmGH25DibIpchrPaLGKYAIOss+TW/RwYY7eluccsQkSPeuxA232JJd2HQAUMOaHch8HHUJfjRB8iR2CLXIMqzBxTBGVyHNKY7qzqlvKjNtFzi6gds72BO8mnMSDqOWcknMdf5IVZmXcHqnKtYnnUZ6/KuYWvxDewouYk9Fbfwbs0dHG2+h9Nd9/FBzwNc6PsGn896gkdrn+HH/T/jL1/8Cf/1n/+K/8F/4X/+3z/x3/hv/O3Z3/D01M+4ueY5Pp7zBMcGHmBF4w2MLjqHttxjaMp6D7Wp+1CauAkF9tXIi1uKQvNS5BgXINs4G2n6ibBFdMMaPgqxqmaYuAsMaZBnZtwSF+sRPUjUTEKidgqsEWMQG9IkLNEYUAmjPwGlGGqvHBE+yPTkeaUgdEQ6wmh38Up1dVGwpDtJ9nihXmlQ++TJI1tTeWUhaIQT/h4OhHrz53M3mAgfxqgNs8J7qBleQ2PhRYsFx6qhZIRkjfHwZwH4CEU0UXEHSfbI38g+udD5FMg4zK/FUuObD7VPJnQ+hTD6lSPGj4VDVQKAyl8vhJaA4VcES1CdKMcMiB0Vsws95u0oYIBpRB9Gx72DBc5L6DJtQ4p6jFxhUEG3hrbCKCp6JYyyJ21GLIE0lEVHZGrtku/HkdkWNkp2cxzTY4PqRMllY1ymbgqSVF3I1U9GYfRUaaFzRvQiQztBxJMS8xKUWVahiIKWaTEKTEuRrOlDXGiDiB7sGknSjIcppA4G7nL9iyQ5mn0iBEBbMK1LhRKcqvXORpQ/f514FsforAxEUIhineZw7mO5i01x2ZeyRbjiDpeAx52e39BY+A7hc+/6GKZK8DPLX+dfIygqjz/PzQQNCgAK+EXBa0i07P+Ezcl4S5O0cj7H8VepwVQEDwFIF/DxuUUPxeqiAB3B0O3/k+f68VuvBXMH6O8CwFf9HkoajCsGS07ZQkXQILApXytj7+9ZoTsD0Idih9Rbhr8ch30GMRCVbW/hyvgrR85q+A1SAFCuP6RDQGl8UsyUrwrRpdmN6q+ktLxSfSWVhUxOLj9cic0SUpoiuzwWk1t9c5EUXCancXLmJvV+HIfjBRjpd2IDFtmfsDgfgl8J7L4lSPAtFXHD4cfLjhLx/rHBjRH2GaHNSGeic1izfM2XE96FIs1YlOr6UaOfhY6YVRgfvxdTHO9hXuppbMq7ir1Ft7Cv5BYOVtzD+zX3cbL+AT5seYgLHd/g4shv8Mnox7g27jG+nPIt7s19hkcrvsfT9T/i590/4a/Hf8Pfr7zAvz/9K/75X//2Evz+B8r7z//4N/z1wQv8ekoRRD5b+QwnZzzCwQlfY/uYL7G26zoWN1/GnPqLmFb1AcYXH8XovIMYmfU2OjJ2osG5HhUJS1Fqn4fC+NnIMU1BpmEAaVHj4YwcK0kk3GFlGacjQT0G9vAuYRm0mtBYHB9UL4ZijqxUeLn7o8WFrEyUW88UhLhUYBExPJ2I8MmDjqqxH9laEdTe+VD7ZiPMKx1+rr2fv+wGExTWR/AbYobnEOXTe6jF9eIQ5OWA73AFDAmE3Avy/6cwS3kKy+SukP88FGlU3vwewTkTEd450LPCIKgRtoBmGH0rFcboX4GEkFYkhXShWr8YsxPPoilqHezBndLWVqiajoVJlzAqdh8KtdNRHDkHhZEzJGjBxDKjoEZYglthDxkJp2osstVTkEe/XvQC5NJ4rp6AmKA6GAIqoGfnb3ANSmLmoNq8Am3MDDStQbFxPmrMK9GesBWF0TORqlEa5ajuFpkWoMq6FtW2DSg2r0BSxFgkqEYhUwzZExAb1gpTcANS1CNhC2uAJYT/TFUwB1YgLrBC1Hvua8ncpVidfk3vdGg906QnJHyEE6oRTle3cIqyTgiokv+OAocrI7Ab1IT1MTrLQxl/+WMFFPnX/jcACvi9HIHJAKMxgmdtg5XRV9n50SAdKo/g9abLxCxnbQJ6agyV/SBH33ApRBfV1wV8L0Hv9dDffZ8sMARv/TGYkfhkgO7kZ6XRjaxPyfWjvSX0ZZILk53llu/1UHi7BA+36KEAJL/vMjnz1vdNBh6oBAgVFqhWmJ80O72qvZTnOnpWMgC5/1NitcV35Or7DZEuAl59MOuP9hY+nrYlwOSXhSgqtzxb80yTInIjfXw+2XCwJtBLsbZIx6lUWfKx4CgJBu9UGXdpdmZlJT1/iYHlEmpKe0tyQBWSA6qRSDCUGkueEPGv8eytAgns/PBjRl4l0oIbJeiUlZWN+sUYGaukN/fb3sHi1LNyTUDbxI78W3in9CscrPwK+yvv4HD9XRypu4tjjfdxqvkBznU+wpXu7/DlwFM8nP4MT+b+gGfLf8Sf3v0Zf7v2J/zzH//AP//57/gf/CeAf+L/4b/wt+/+gqfv/4gri77F3jFfY1XLDcyuvILJxRcwJv802jPfR2PaAdQk70KpfSPy41cgx7wEBSY2lM2CU9ePRM1Y2UNZVO3C7mKDG+U3sCmwDqbAepgC6SVrhpFqb2ANjAFVAhA8g+PpGy87aGXhyESGoLBAxbLyEvjIJLyyEOlfCgP/HkH10PuXQ+dXCo1vEcJ9cxDimQb/4Ymy3/P1sMm4683xySMeXkPJBOPleRH8hvHFIcDTLiyQP8eXuykPu0tY4TidhABhnkkIGp4io3bwiFQEe6YiiEKKjOUpAoK8QmG0V5l2OhxBnbI3tATVy63zWMt+rM+8gwWpV1CpX4R8/STkaaZhbMx+rM+6iQH7eyjUzUKxbjbsIR0wBzUgUzMBTlUvklU9yFRPQlbEFOSop6FQPx9lxqVwhPcgKqgMJo7NARWIDihHjn4iSo2z0GjZhGbrFnQ4WK25A3Vx61FqWIDcqKlI105AQthIATuarystG1BiWoYc/SzkR82V76XoBuBQ0wfYi9QIdg63wxHWgoSQWtiCa2CgHcaHrJujbioivPmHgVMCUymCaDwJfrQtJSBseBI0PumIDChAhE8OgoTFU/ywKZ/cAcrjbpCjLkdcE/xoiZFHUFSAkSyR4Oc1KNo1DvPrKAynxcUVcqpYXHgnrFyJuMFMAbZQBQApeLyl3PrSRE2QG/zy5wW/Ynxu799rigosDFABwMAXQxh15XqMwx/yGvd4LBBWmtU9XncHCfLGTxEsxOPnuvTgJ3+s+P4UoCP4KdcebGVSgFABQB0CfxdqKkGnrhYpX0mFVtJfeAesFJyzc1QpLX9Vc6kAoCKAcA8Yr8TUy+laKmLYdD8iVWln4yjslaF8zytVxl0anfnJHxvlvC1DGWWlva1ACstTQurg5F7Inze+PG9TmtuY8qz4AskKS+XZuCPiaBxQjtSQBuSEdaFcMw0t0SsxKnardGL0x+/Huowr2JT9BdZnf4ateTewu+gmTjd8hY9aHuBYwz2cbL6Ls63f4JNRT3C95wlu9z3D/UnP8Hjuc/y84Uf8acfPePHub/jtxK/4+aOf8eLzX/CfL/6O//rnf+K//vJv+P7sn/DZqh9waOAhFjXexISKyxhd+BF68z9EV/ZxNKS+g6qknSi2rUW+ZTnyzIuRaZwlJ1pp2slw0kMWzhSRLgnVtIQQ+FjF2ID44CbYglsQH9SIpPBOpOvGQuOTL2MixQKdXy50vjlQkWUJ6JH9cXnuRKhnigsA2UebjHCOWizzpicvuEHYDxkF/YVavyLXK0S4bzZCyda80hHkyf9skoglZHiBnmSGdngNjZcRmHtAzyGxrp1gvCKSuB7ZIwUVedxfeWUg3DsLIZ6pAoL8DPUmO01FBLPx/MthD2hGhW42EoO7RCCxBjdJTmCVeiEmxL+LdRk30axbh9yIaZIqPdd5DItTLghDTFf1IVU1RnyGTtUYZKn74QzvQVJYjzDDkqh5yNZMhjWkHSnhvA4ZC6duFAzcGfpXIjdyPGpMy1BlWo5y02I0WNeh0rwSpTGLkaufjRzddGTqJiI7aoqcwjk14yQePy+Kp3BLUBjNfe5i5EfNEnFEypbUY5Gvm4jUiJFIDGuCgywwsAKRvmR/mVB5kSGniu+SfcGhIxIRPiIJocMTRPzgTi94uF1YPS1MgfzvwMMqnwRAfnIfSOBTdn3mlwDIszhaXxirRcVYEURogzGKEswdINkfxQ+Pt7j34x2vYm2RBBkXsBHI+EkWyDeI97y88ODOj8BHpvh/AVDAj/s+Zfc36HVFDVb+WvBvfxjyL0Evhr7GrD+yvhAMfS0UQ1/n0lEt4Dfsdc7eBECGGFKscHV4imDB0zeVCB1uABQVdzC7fBWRg6DHx7E4YJBifI7wYHsby4z0L1Odf6/08qaX4CeR+fxrNGDK2Zvb16cIH79Xf7kLFEFDQC9Fztr0rscggxiCHQMNWATjAkkCHwUMqx/rKgvEChDnW4BYn1yYeLngzS5fGp3Z38ug0zphgvxa2QHSOFoKR0CVlB45g+qQFdaJwog+VOvmoi9e6e0Yb92HGQnHsCf3Lvbms7/iE2zJv4EjlV/jk7ZvcL37MT5seYRPux7hXv8zfD3wHN9N+x6PpzzDo7nP8Nvun/Cvh37Bv3/0Kx6u+gk3FjzFwzXP8a9X/ow/X/wVf7n7F3z//k94fvAnXJj9DDu6HmBFy01MrrqMccVnMTLvOBrT96MyaTtKEjagyLYaBZalsjPKjZ6Hgug5YqHI0E5Ejm4SMugXU3VLJBRBL1mlpCbHBzbKqCsvpFksKmQOBDeVjJjsnFXGXmUHSH8ef1Oxj5aXH2kIZ5iCXwViBPyaEcOxOaRerCLRgdyV1cAQSAGjDHqqy/5liPQrhs63WOwrZGgyuoppmqNsOoI8nPBj2vhwu/LpQQCMh99w7gRtwgIpvHAU525Qz3Qb8Slmy4gc7BqTQz0z5HuiFPuVwxbYisSQdiQEt8qpX1rIWFRp56MhcgXmJX+AWQnHsSDtDMojF6LWtATZ6gkwB9UjThhzjXymRYyTixNTQJ1YbrLVE5EVMSBBE2nqcUjgr2twq4QWpEb0CtPsse1Ci2UDGuLWota8BsUxC5FnmCPdIIXGBSg1LpawA94e50ZPR3YU94I94gHkWV5B1Axk6SbJ/pCZgfQEZmr6UaidhCRVJwy0NvmzNpMCEH8tsuW/J/4a8Q8Y/pr5yx8e8fD3sMgjsJHxKdYlqrkEP5cKLKBnETGEn/zrMu4ySYYMkMnREqTg9gDGyIjMn8Pxd4SL+Qn7EwM0R1pXcrMAoYv9KaClCBj09r1Bjx8fb3wJgEqcFsdgGXFdP9/NAN0/5jUIv/c7ACTwucDvtTABveFvuBmf8kmDotziyXOVnIhiq1hZZOcnez+yQ+78lGY37vjk6kOYH8/e9FANU8qHyPTcyc5u4AsabFDKi1wNUO7ARY6+ov6K2dltcaGoQesL94A8Z2NlJYuLGIaQIHmAfExwcT+mOHNMJgjy9lGEDEbau5Rds28uDN6ZMPnmwuiTLWm5Um4UWCfl5dwJJgZUIYktbzRB88e8BQ7mb5Am5IZ3K1FOMWswYNuPiQnvYobjGJY7L2J5yseY7jiFNdmf4r3yO7jU8Bj3xj7FNwPPcW/cM/w690c8m/oDvp30A55O/x7PljzHb3t/xrOFP+PewI+4PfM5Phr3FJcnP8N3G37Cn957gXvrn+P5kZ9wZ+kz3F32He4uf44jYx9iUcPnmFB2Ed35pwT8ypO3o9C+FnnWFTL6FsetQL11PSrNi5Cjn4l8/VxhFunqAaRyXAvrhj2Ee6tWWIIapcOZFxRGvwoRE2hJkVFXAI+/ebjrI+C59m0EQbnkSEcEGYZnmuwGOUrHBDUiLrRNXmxwkyiesaH1MAWz36INMUxpCayW8TiKZ2x8/rzMKIWeN8m+JXL+RvEiUoAxX8BQwEyYnuIndFtr5PKEZT/sxfXJl5+v5a6RndTDndD5F0LlnSlASPWXf3+ClTWoCQlB7UgMboM9qBWOoHYUhE1Dh3E98sOnYZL1AEbFbkOuZhpSwhXGF8OrEprGaQnyLxNfJC03/OfVeDORmV2+FFTakanul7GYt8pJISOREzFJupQX82TRsU+iyqamfoiauFWoi9+CIuN85OnnIEc3DSnqXiRHdCM5YpQCftrxSAzvQqKqQ7qDE1VMie6EI6JD2F+Ouh9p4aOlNEnrXyD33WYyThcAhnqlys5UxCQPq7JGIJNmeZnYlGhij0fQCDI+u4vtuR8Z4KvvKWyQ4KkAo4CopEq7TuR4BSKfJmGAw18CoKL8UvwYMZjePzWG0fDsGoHJ7jgSCxtksIEr3ED2ggKSTHqh/SUMb4rQ4QY8BfTI/DgGK+dwLhV4yB8VAOTYO8QFfiPe4LEywY8ZX4yyUSJopMhIAhBZTBIlYytBkE/MzC5DM60tLCOWasu3eObGiHvXpyvIwF1urvTyulvZWF7EnlEF9BTmZ5QYHrepmaxPyeuzvgRAihtMaHafwUWOIBAq/r4oKrwCfoyzcjFAsbykSQKGlQqfT64AoCOgHGbfAhi9s2D0ZGpJrsQEsdM3LahZCo7Y6pYR0oYMji/BTVJzmRRULS1vOapuFGv60WRYhl76wxzvY2HqR1IdOTfxDEbHv42O+LcxMfE0Nhdcw9eTnuLrvu/wzYRv8WL+T/jr0p/x86yf8MOs7/Hnbb/gv+/+A9+t+hUXmp7iVMtD7Kr+Gh+MfYJzA9/h8uSnuDTlO5yc+A2+3vwDPpz0SN6nMx/j5PiHWNr4BfpKzqIl+xBq0/aiPHELKh2bkBO3TEkdjl2JVvsWVMetQLp2KvIiZyFLOxVpEf1ICuuWsACqnvEhzYhlnFVgLUwB1Yq/zztPhASFgVFMyHABXIbc/QpD80qX71OFpRpL5kZmR9ZHkOOFgjWsA/GhnYgNaYY5pA3mkFYBRLJD7gUNgdyJVct4HEUA9K9w3SGXiXDCUZnMUOfDPVaRiyFmCysko1NEFze748lcurLs96Y5O13U5aDhvCRRxnS1dxZiAivExM2oLMbjJ4d0ISV0pAggyUHdsPq3wOzDANdGlOrmS3OeLbjTZbouU8DZrwjhPtkI98lx7Ri588yUx38WGq3jg5qQzl9r/r1Du5EVPh41UUvQ7ziI9QWfizVqZ/kDbCj+Ct0JB9Fg3YIG61YUxSwUw3Rm5CSkaxl51S2xV8kR3AW2Iz6UzJoqbw3MPFMMbXrZeRIXVCdJMNEBJcIAebYY6ctQiQyEeSsAqICf8nxoYB7KZOhEBHukwBnZClNoGfyHWeWKJ2gEQY8Mm9c8rq8JhiNobyKLdAHn8HgZeflEIeYbZoL3YN4JGzFiiAEeg6LgQQAcrBNRQzx9roY3d4gq39CXIscr8CPYucfiN2VEdgGk/DXu/X73eA3iNkTzEmToH4NeDJOdH0ffMNn3eb7J6BqCH5MYWD3Hmz9W3ynPnyA12ADft/SS4ycJzxx55ZSN7W0EQkXZVXL9FNCToFM3AEq5OT/dvR5KujMvPQJcOz83+DGKxz3yqsT7Z3F9xiGCVx3DbWKFocBBIKQVhiCoACHz/JjenI4YPq90acHizo/7Pmb62f2LJBiSKm8sRZCAMpSb+pEUUI94P36/QsAvM6QDGSEdyA4dhbSQNiQH1yE5uFYa3vIjxqJSx0rI5Rht2Ynx1newJPUcVqddlXGpx7IH7XG7MTvlJHYUXcP9ZT/ixbpfcXf0d7jV/S2+m/A9vp30Iz4b9wif9D/Ap5Me44dDv+GTgW+xp+oO1pd9ibeb72F/2z1sa76LtzvuY0PzHaxpuYGri55jS+ddrG65g60td7G55TaWNVxHT+EZNGe9h2rnLjE/l9D/Z1qCXNNCET4YfpCnn4WcyOmoMq5AhXEZ0iIGkBjWjWTVKDjCOmEO4uhGqwTVwhKJrBIzrez+aIXg8jwdao6WTICR1JccYVlkirSQkAnFBjeIEdca1ob40A7YwqhI0vTbBUtYB+LEuNyK2KAWmIIUEOR4zBdNACT4utigO4whklcevtwXFiCSe0P+M/nmyb0wR1kCHkGO7JSsNJygLZcpyjkdQZEWHXoVCYAMXLAE1cAW1IjE4HZYA5uRGNoGB6PlA+th8C2H3rsUSZpO8fkRBO1BnTAytou+QtpnJDWnGBE+WQJ8FF78BRASxQak8ebonYNo30okBHchhYVY2omoiV6EQvVM7Cm/jQ15NzA1+TTmZZ3F5oqvMDn1PDoS9qHJug3VLFU3LUR+1AxJoEmK6IIjnJabZsSF1MISUqe0wjEGXz4pVlUjJqgSscFMviYAcqWQJ2k3EjwhbD5FzhU5/oq5nOQiMBvqgCz5NeKIHO6j7E25i5VzRtnJ0syuAJ8ChmSKCpNUgDBBWKSMxC72J7s/2f/FwGuICSMGGTF8sAEjBkcLExwmIoha6i4lJMElhggL5N5PLjz+/wGgG/wUNvjG6yF4XS5AXLe/yvXHSyYolyBkgAJ+svtjMQmd1hoEDbfA6y3meEUjJrgIhsACud1jwgPBjyxQjqFdLe+KfUUBQDI/icmWnD+muBgQNszkanvjuMuxVwE/5TH2il0fSq6fG/yCCIguAHRffDDePlTO3HjuRiuMMg5LdL0ou3x2REqKs8IAyfqMPJj3ToeJ5mZf7vyKEO9XCItfvuzxUoJq4AioEEd8WmgHxmauR46qF86gRqQGtyIrtBuZoV3IChuJrLBupIW2I42R62GdyAjrQIl2AtpMa9ETuwsT4g9iUsJhLE27gHUZ1zAj6SQ6zTuwJPU0zjXcw6MZP+FfD7zAryt/xPMpP+K7sd/jxZSf8HH7A2wpvYlDZHq1j3G4+Q6Wl32KhUWfYWP1LayuvIEFZdextulLzKv4DFNLrmBBzSc4PfUJ5lZ/jhnl1zGv4nPMLr2KgeLzaM05grq0t1GRvBVF9vXIt6xBsXUNco0LkRU9E9kSoT4F2bopKIycK+oiR2Bn+Fgkho0UL1u89EowUaUKMdzRMcU5gEnKZYghKPoWC3NilFU01XY/dk9UC2vkPowqqCW4TRb+VpXC+qyqkYhXdcKq6kJ8WCfiw0YiLrQD6dEDcET0IpZ+uWAe7ZMVtsAQ2IDowFoYecomYKgwwSjXfpCP9hGCD9mXwgRpxUmFytc1poufTbG8KNYcgh6ZIb+fKt42/nsQvMlyaeexk63KTq9Grlso+kT6FiFNOwbxoY3yzMGN0Pvxn0VhpvLP4kd2RUDOFQZKG4+fB4WYJOh9mHxdpfT5hrTAGdYNR3A7csInY7RtGzri1mNj0XXMSjuDDvsOjHUcxsK8q5iQdhr1cRtQGrNIWHuJYT4q4xYiL2oKkiI6BfximevH/x2HtyJZ3YU4/vOxJziYAMj//qpgpO3Fn/7GHPn3JfuL8OavAwUixZjuvs7RBOW6fJiKX5OniQQ9rgr476Uo54qdiUp64AieMPLflQzSgkDXTpFncDQ8k/2J4jvUBC8KH0Ni4DkkBiN4EjfEiBGDDRg+WI+hb2nF3qL4+pRGN47Bg98MU5TeN1QCeG8Q3F4and0/JiAqQgkZH3d9I4ZoXL5A9/irjMaSBzj0j8EvCH5DuAOkz495fmRzw0zwfEsPz7eiYQ2vgyW0Cj6D2PpE9mdUAPAtpQGK7I+fbksLVV2yPLeQwTveUHaKuk3NrupL7v2U3R9Tn6nyMtTUBYDcEVL1HWpCiAvsGHDgBj8BQCkoUoAxnKVFMhrbJM2ZvQZ67vyo/Ir6m4ZYZvr5MuqnAFa/YlgZfe5fLOXlOSEdyGJacHATMsI6kRnShfzwMQJ66WEdAng54WNQpJ6MvIh+5EWMRV7EOGSGdSFD1Y5CdR8aDcsxyrQF063HsDHlGnZlf4llqRcwJv4djIrdgy05V3C7/Rn+++C/4z+2/AN/nf9n/DDtJzzp+R5fdH2Liy2Psa3sJraX38JnXc+wu+pLTMn5GIuLr2Fp6eeYVnAFE/IuYFLhRfTmfIS+3LOYWXYBB/ruY3LxJQzkX8TkwksYl/MRurNOoiH9HVQkbUWxYx2KbKuQb6HHbwWyjfOlWCc7ajrStBMl+y9DMwH5ulko0S9AgW4mnOFjYA/rQiIb2lSjYA/rRHLoKLmIsAW1ihrMFOhYOSXjZUUFzFRLg1pgC2YXBc2+I2ELpaLcgYSwHtjDabIeKUZrW/goSZ3h3astvBs2VQ/SoybAoR4LS1gX4kJow2mBKbgJppAm2Q9yVKb9hvtBftJkzGcIqIYxoAbRMiK794SFMorrA4plXOdvYIJeyHC3Qk0ApFBDi44CjhzjKa5QDKFSTHBnujWN0fQDEvwYC8ZdnoyxoY3i3VP+GSolMILXFmTNDF4wB1aJCZuGbjJAKs5MpU5T9bjCY2kdqhAVnbfI4x27xTTfHbcNCzI+woSk9zEu8V1Mdp7AtPQP0RK/FRUxS1BkmInCqBmoMC0UIOSFSAKZNTuCQxtgD2uFI7wLVhX3rE0CgjyLMwRWIiqAlygEQJrDCYBpovwyfeclAAoI2uA/jECoPN5vEwCVq50UUeZDvNJcnwTDJPnPEfx8uO9jnD5DLbycilHapQj7Egx5wTM0VsBv+OBoeFABHspR2Ihhg/UY8pYWg9/UYDCj7F1pzjRED35TJbs+sryX4CdA9woMXwKg+PxcT7n6eKkEu59rBA55QeATEKTn7w1GWmvg+SazuniczPHXKM9H2F+MPN+3ouDzJuPrFc8e2Z4UmMjYq2T3ucUMqruS9OxSevk9JeCA4aYuABxKxkfQ4+PXyvhLEOT7PeuTdNrfAaAkVQyzIIwpL9JoT78f2Z8TBrI+nqr55klqC3173PUR+KjeJjG8NKQZ+WHM7+tGThjLy7uRLUyvC5mqTuSEj5NynlLNXFRHLUOZbjbKdDNQpBlAdng3ciJGo1g7Ufor6Ptb4byIMyXPsDHjGmYlH0Nz7GZMsh3BlYYneNz5Z9zp+gWftj3GvdE/4mHPT7jd8zNW5l/D4cqHeLv0LnaXfoUnc3/DF/0/Y3nRVUzOvICJ2efQn3MOo7POoCX1GEZnn0J35imMKziJHd230JtzGqMyT6E/5yxGZ5xAV9oh1CRtRWXiRhRZVyLXsgh5cYuQY1qAHOM8pOonIyOKqSF9yNJMQrZmCioMi1AWvRApEWMRH9aOJPUAsvVLkRIxIGdaqao+JIWNRErYKDgIckEtopDyJREs+f1QLuB7kaLuh0PVK6EAyWqe142BPaIXCepe2CL42HE7Bg51HxI145Go6UcCFVP1ONjDx8LKOP6wTmGGcTIityCW8VYhHPXYhUsDdhfiQ7sQSzDmyBxQCwMZIsdjYaa5LvOz24DtAkF59Cmmu9JmaPAl+BEQ05Qn5uh0yTbkbbCEu3Kk9y2Sszo+jt0KqDAMolJA2hbeg0T1ODgiRkrxkjGgQgA1xItqeJawY/YRkymrfRgXRhBixmG6AG6Ud7GUNXXEb8DqnGtYmHkBO6puYUH2x5iefg4jbXtQEbMQBVHTURg1G6WuO+FC41ykascjIaJLkl9swqzbYAlrhZl2pmCuE2g34h8Q3P3lQuOdjggRsmgxYqCEMrKSxRHMuOtzh1XI2OsSlEJpHvdWAJDgF+BmffRm0uPHUzjuCPmfk90gPYH8PsGPNiWLMESvoSYBPw8an/mGRAsADuUJ3CAdhrylwaA3wvEWbS7yFNVXGXUpfLyyxLhHYBl/XSPwoNeUixCOvi/3fu4ghNeC8ZoigoS8EKXF9Wh9YQghI6c58noJADLLSylA9ibwDYpGyHB2hMbC/02d0uImIEcwdGX3CdDx+waECLhRyVVSXV6xwN8/hfUpVx/K+Bs8xCSl6UGDuRukCKIAXoSHRYDQvQ8k81MzrYKtblSCRe1NlXGX5UUceXnaRiMzS8tTguqQGFiFZBaYBzcgPbQZ2aGdyFMRABli2oms0C4BwWxVNwo1k1ATuQKT0w+h07oTtYblqIici0LtBOSrx6NQM4BS3SRU6WdhovUgDhbfx7nKp1iWch4j4/Zikv0QThTfxaXab3Gp5lsczH6AaY5jGGt7G/OdH2I8u2Et27E1/yZOVn2L98of4u7sn/HRqG+xOPsKxqWdQl/GB+hKPYYW52E0Ow+jI+19NKccwsjsI1jdeh0tKe9Kb0Rj0j5UO7ai1rEdtfbNqLKvRXH8MuTGLUCBeTFyTAr4JenGwy4q4ljxqlGNTCJDC22HmQkiqpGode7EkvHXpOaxwLAA2dpJSAxTLDFkgQ4qmeHjkaOeiBztVKRrJgpQpmsmIE09Ec4IVjYOIJEAqCbIDcCpnQSnbjKSdZPh1E1CauQUpOmmI4WWDZ556SbLz0skMAoY9gg7lFGZwkxYDxJVrH3sRVI4Y/v5qKRyX9koIEhjNveV3EcSYAhkZHky9ro8im4myN2XivYcSaVWrCDKX1MsPfzPMrWaga4UUCSY1Vc5qaPgQfAjI40NaZRfz3T9PKTp50hLG/8QiA9ugCmwSsZh5ha6QdTkz4a8MgFWBkhIeCwTxoMapBy+1jgPS7LO49zIX7Cu4FM0x6xFf8J+TEs5iSbzepREz0FO5EQUR89DrW0tWtK2INcwT7qEU7QDEoxgjxgJS2grzDxpDGxATuwEGIPLofXNk38PjYTOKr82SkqPAoAcgZUbbY7tipJO8FNYIE8b018yP/4chfXRnG4W5TfQk/9Zm9wMy99TFGWeLCo/RzG1mzFiSAyGDY7CMILgkGgMH2JQfjwoEkPf0iksUKLsFa/fS3D73aP9xT3+8lPZDb6ywRDwXvtjIP74xyD88V/4Gaj8+F/444Df/jD0tVCFAb6u3NgplXT0/OkQwjTYoUZ4vcmdHm0pVH8JcFEI4z2uh1lMzVRzqeLS2+e2tPB2V7L7mN4yjL4/jreuv+Z6BMiX466MvG4WqABg4GCjsgscyl2gwvjCuAscFocweRRDLAJ+BD4yv2ganqnmMcbeOw9W3yJYfYth91PO2pICqpAaREsLI+vrkRXaKqktGaHtyA7rEgZI5pch+70uFKoH0GRaifbYrUrQpVVpB6vUL0RJ5AzkawZQrJuMMv00lBMA49/Fjpyb2Jx1HWvSP8b85FNYknoWu3O/wPq0K1iddh6tpo1KiojjFBrMm5ATNQ/VsesxL/08dhbdwZbCW9hdcRebi+5gTf7nmJJ5Ft3Oo2hNZjnOO2hNfg/tzsNoTNqPrvT3sKD2Y9Qn7UG1bYuEZDIgs8G+A+WW1Si1rECBeQEyjdORZVD6ZVm0XWJipWI/kiJ6EBfSIvsiY0g1jMFVsIS1IJkJ1vaNWDb+BkrjNqHKugYF0VORHDYSyWGjkBrWI8olc/eKImeiSD8b2dqpyNRMkVSTpIg+JKlZ1zgDWbxIiJwOZ+RkpEfNRFb0fOQaliLXsBg5Bl6hLERmFH/zzkZa1EykR81Aqo5H/QwMnQyneiISI/qQGD4WqbTpRExAcvhYJIWPluRqJ5mpqlfua63B7WLX4chKZVjtk4Vwn3QF4AhoIn4oIzABjz9mOKsb9MTL6AZJF3NU9oQKSHK3yMAHrW+BsECGxJqC6gWgHeoJaC8+iuq0HUiLZDrLAOKDW2DmPjSQyTQ5AqgUIAjOZHzcqbJCQIn5V5KzeVXD7hR7QCOqomYjX9OPtpjVKNfOR4d5M3pt+1BnXi6l7qWGuSKMFEbPQ55BeRn6KUjTT5LTRZsrXYZ3yLwHjvTnjpTsj/8eVMT560JDuCJoKKotAcyBIEaWSUIPwY/BFInyB4TCqAl+DmGJVHxF6JAQBCXjkSeG9H8GDLNJCgyBz2tYLDyHmuQNH0rwi8ZQAUCF/Xm4AXBwJIYOinQBoLvQyF1lqZQaKTl/igDyxh9fjcMcf4X9CQPk9xXg+5f/9QJcgBjw2x88Xg994ZaXFblZuQChAuwtOz7lQoP9vfTpKYnMUYqn7y13cVGUNLRFDGPwKK80FMOy8ghar7L5WE9JkJN8v5dg9/uxl3s/ZeyVR2sMW+n593Kpv8qn8iK4rB3BKkyHgF8MI628sxHrnQuLL60tFXKixrE3gadsrh8nS5ERs/takBnWLgbmXDJARomTBTKTLbwHZdpJ0gnRbFqHVtNmtMVtQGPMCtQal6IqeiHKo+bIq2TgpX42xlp2YWvW59iZfRPvFtzBrOT3Mcb2HhalnMXm9M+wNuUqmmPXoyJ6GVrjNqMjfiuaLVvRGLcJ87I+xoSkD9FhO4AuxyHMzjyPPucxNNr2oN5KUNuN1sT96Ex+D40J+9Bg24P2lP2YVv4BKu1bUGpZi2bbXoxN+gATnafRat+JJvsW5JsWICNqOpy6PkkhLjLMRr5+utyTxqvaEK9qgU3VAmtYkySZOFQdEtRJW0yRaQUKouYjSzsRqeE9cKpGIjWsG1nqPuSrGT46DQXaaSiInIEszVSkqScgVT1JIphStdNQaFqGvNglyIxeiCzDAuQZl6Modj2q4vegMn4X8mOWIy9mBfJjVsgnH0Exk9l6kTORruObLn8/2nX4nBH0vPUiMWwM0tQD8pzh45CkGg1HyChYg9pc3jt63AhWjMNS1E6F5SlMUAlhTZZPWj0EBIcr7FDA0mXqVn7DMwxAuR/W+RVIygzDGxi4GisA2AanbiEObPwJs8d+jmzDAmFiedFTUGqYg2zVZMko5OUFrTpUqDmC04bCHmJjYKkLeNPknzmWXkKffNlTmgIq4FR1oixqphipi3UzUBOzEC3xa1BpXIhy4yLkR89SCpkiZyI3ejYy9VOk3Mqh7hXhiWIN7S/cj2r9yGYzoA/gnpTpO66Ubq4JRNBIkoxFubyR80GCH8/eeCHC6x5FDFHGZUUwkZ2hSwX2G2qFOaIMmoAc+MqVTrywPgIgQyw8h8a62B5HXhcDdD0F/NwjMHeBBD8FAF+yQBfACftziSEyFpMRikrMNJhQAcbX/hj0f8BPYYEvAXDY62EvCHpy8cELEH7tOoGjGOLzJoUN+v2UZBYpJiLocXc3SGlmCx/GwnETNDQpS+m40rfrTmqW/Z2MsG4ApNChBBz8f/Z+L58CfgxgVNifcvLGpxqqgF84RQ8X+EV6JiPGOwOm34EfT9PI+JJ5pRHIC44qOAIqYfUvhZ2AGFCJxMAaYXuFEWNQJMLGaGSHj0Ju+FgUafpRqZ+OctpE9PNQETUXFdGLUGVcivrY1agzrkeTeSMaY9eh3rQCdcblmJ5wGHtzvsTZyid43P0LFiadRE3sdsxIOY1VaZfwbt4DTLYfQV3MGhREzUERwdO4HH1J76HfeQzNlh2oj9uKloSt6GUdomUbKuM2os66FXXWnWh1vIMm+05UxW9FcewaVNs3YWLpSRTHr0YhI5Lid2J04glMSTmHyc4P0JmwB1nRM5Cs5RjaizTdAIqiZ8MhggQtFLwPHSWgl6hql5esGimXA9maicjRTEW2ZhIyIsYjNbwX6eG9YqjN10xCsXam/GbMk58zFRnqKcjg1/qZyNDPQnbUApTErUGheQ3yYlei2LwRVfG7UWs9gGrrPpRZtqPYvAmlcdtQEb8D5fE7URy3AfmxK1EQsxI5TFCOmisjcoZuNjK00+Fk2Gh4L+w0aof2IEk1VtifUzUOqeF9EjbAkAIamaM4Yko/CU/2CIRKSo2wQB74c/nvYn8EQqbTKBcjToTL9YoiipD5KWop7TXKJ0GMDJAWH4KLVdWJBPV4VKbvRHbcQqToJiBVMxGZ2vGoM63CSMdWZGsHYA9qdxXNF8qOUgGVVBgCS2W0loSc4SkikLDQnOyRgKvxy4ONzFzNMNUGpKvHIVczHhWGeag2LpP/TrN1/P83ERmafvlktJmd+1Pu/8RMTgCkOp2PCB/Fq0lmqyRrJyPCN0sM7m4QJPi5DeUEQJ7AhTBgwhVqy5DaoBHKmKwIPUraN5VhJaLMKvtBniy6x2RP2l6o+NIA/TsQVEbgaGX8pQ1mkFZ2gBRBRABxsT9l7CXQ0eYSitfJAAUIwwQAlbO4MLz+x2DXmOsefYNcwOceg+X7HIFVLwHQbTYUK4wElCrqrmJ2VsBQKitdJmbp5x0WA+0IJixbpGBIy8gp17UGH1lgiOzzFGDjLo/g9nL3Jzl/rxRg99hM+wvr+AQARewg27PKCx9G0SMeEbS+iOhBxVcBQJ6u0d9n9WNkVaWL7VVLWjPLjGyu6w1ncI2AnyOwGqnBTcgLH40iTR/yI3qRpx6DfPU4lGgnokw3FRX6GSjSTUKBbiLKoueiwrAUPUnvYFH1BYxJPIxWyzY0xq1Fu2ULZiWdxs6sm7jc9BR/mvAnXK37DmuzPsHqzE+wOO0sFqWdRZ99P9pit6PFtBlVxpUoipqHZvNWVBmXS1lOLVmmdSua4rehOm6j9PXWWDah3kYf2CZUxq1DRdxG5MUsQKltJcYWHEKueSEyjbOlLKfRuhujEg5hpO0d1JrXIzNymsRYxfPGV9UlCi8jlcjyKHjwgsAR1o7EsE4khXVIEVBG+DhkRYxHVsQEpFMND+9DZvg45KonIE3VjXzNZORGECAnKCCpnYocMpTI2SgwLkO+camwvQrLdpTHb0elbTuaHIfQlngMHUnHUWU7gDr7IdTaDqDa9g6akw6jwXEQ5dZdKDZvQJ5xFXIMy5BrWI5M/VxkRs5BqnYyknk9EdGPBFUvbKEjkajqgSOsWwHBsLFIDO2BPaQT8UGtSiS+L+s5C6DzyneJHsrOj0xPrlXcirAAn9JVQkaofLrBkIVNuYhml7GvUvVJ8OIYTO8h94DGoDrEhbXDEjEK5rBOGFw+xmTVaOTw14prgZCR0jliD2pBhFeOgCj/mZQTvSzZzRGI2JDHcZnWlhzVBNiDmpEeOg4pVMzJ1FUNyI6cKGkz8cH1aDKvQYtlM4qiZyFXRzP7OKTI7XGn9COzCjMmgFYd+v8KxCspAEgxQ/x/LpuLy+oi4RBkgSKMEPyU5+5vcf+YYC3jsTBFWmKUW28BQLHCxCnJPCOUkArvIVR+FeATxieih8IAFRbI70cJ8A0RAHwFgsoeUAE/9/0vAY9PAFCsLy5m+BqBMdgFetwBBuO1114xQQIiv/dH+gCHvhb2gre+bvbnHoEl8OAl8LmegKG7tJyGZu7/oqVjV+9hRxRP0HiZ4RIpCGIK+HGcdTM8gh+tNK6GKZcq/Hs2SEVYAUAFBPlC6QWUq48ERAyzIYwncDQ90/JCAOTZG4MPfHjdodRW8lSNKS12ibOqkB8LKwyqQWpwnZyvOYMaZP+XF9GLAvVYFESME+ZXrJmAct00lEdytzcdRZGTUKKfjirDQjEMT8w8gcMTvsOElA/QHr8Lo2z7MDHxGNZmXsbu3Ns4Uv4QTwZ+xPPRv+Bo+UMZh0+U3sVS1iHaD6Arbhem2k5jRsIpdMRuR1PsFqlU5MF7U/wWVJAFRS9EESsOY5aihIfx5lWoMq9FTdw6lMUuQ45xForiF6Mz+21kxMxGevRUqUxkWTZZZGXMauTr50g8EndBCeE9wvwSw0chTT0WqRFjpC0sMbxTenadYaPgFJWXJdo9ko7MRzAk+GWqxiFHPYAUVTdSVT3Kz1f1IpW7Ps1UuVLIj16CYtM6lJm3otTMsXw76hMOojnxfXQ4T6M58Ti6nefQnnwG7cmnMTL1NNqST6A1+QTqEg6iLuE91Nr2oyxuO4pjN6HQtA6lpo0oiF6GzMhZSOcZmGYACarRwgIdoaPlJYR2wxZK4FOqLhNCOuSO2exfC6NvBbTSJseTvFfKr4AhPYAEIPlaGYvdC38RAFwWENWIVNnR6X3zBADJKKMCihDhkws1TcWM82IadjBDY9sRJffMlYjjeV8Q48LYRdwilpcEKtlB1QKAHImVCtE8lxBC5TpVrDu08mSrxqNCMx+N6jVo1W+U1UOCmieEVcjS9KEwcjpK9bPRY9+PKuMS5OkmISV8lLxkFQGQaT41yoVLAP8ZmbuYrZjCqeLKLbQCeDLuCoOj2kvBgyBIlqdUGfAPCAFL/hq99AamiMLtvrrh98n4fCh88AJkuFUEDzI/r8Ex4vVzj7sKAL4CP7cIooCfRpJe5IknUI1BtMTI167d4FvhGPRmuAAfgVFO4V4CYAj+KCBHAFSA0L3/U8Zg+d5vfxj2mjICu03Qsv9zsT/F16fYWwiAvq5x2G15IQiGDFEEEJYOcQQOH8K9n9LDQbbnZnxuAKSwEfASAF0gKNclLnuMK/iAe0ABUDcIUgCR+1+79BNEeNihHp4gT8tOXwYdsLTcN0fSWXi+ZuOoy/gqKr5kfEFVcLC/N6ge6SGt8rj/4/1ukbofherxyOcorOlHmW4aKvUzURM1DzWG+SiNmoaK6DmoMi5EnXktOmx70JtwHOOdJzHG8T4mO09hevIHeKfoJg4W3cfJikf4oOobHCq4jeNlX+NkyQNcq/seZyruY1TcXjSaNmNuwkdYkHARPXF7UKZfIpHqBVEzUWJYjGLDAuREzUKxcclLECyPXYHK2FVSis3PwpgFKIpbjJb0XciInob0qOmyBC/j3i6ae7TpSIscQIK6G4nqHiRGkCn1wBk+Gk5+0qIS3i0/Tg3nCDlaWEZKWI8AXJpqjIgd6fxU9SBDNRZp4b1whnfJmGwPbZNU4ySCo2428qOXCvurNO9CnfUAGhIOojHhCEalnEdv+gWMSj2HntSLmJh5FVNyrmJyzicYk34JXSnnMDrjLDpTTmN08llMTLuENvtR1FsPoNH2LmrMe1FiXCfjcEbkTGToOAoPIDm8X/5/J4WNQVJYr0RDWYPbhP0lhXYhlSGjgfWI9ikTBseUao0n+z5c0U+e6a6XJp/hLhVYMQLzvMulgsqnYuvgb37uBJWWuixJWFbxvI5jpW8h4lSNiFU1KCVS/ty3FUu8FWOuYvxr5MSOZUtUgVnMRI8hL0zYhWzwLRZfJUUKXl0wkZqq++jYPeg17sPomD1oM65FRsRY6fqwhtei2jAPFfqF6Es8hOa4zciPnIKU8JFIVnUgieeGIfWIFRN0OaL9aRovQKR/PjS+DLKgj09JwZFuFRfAsYyKxuhX1iHlllrWA2KGVpgxw23dzXxM+uH3AzwSBPyYysNrEt4UjxgaI+A2YrBRgI5Wl5e2F57A8QpkaIy8oYP0GEzWR+AbpJFRWOn54I2wzqUQ610p0Bx3aYpWrDESiCDWF+UCxD32vtz/8es/Bggb5PvjvwRRBFG9YOLC8NdV8JR0FwYbkO25GN9Lg7P7tI0GZyWzj3e9VHYJgtwFUgRhVy8VXQomYUNMUBG4xMCssEGqugEudVfKluX2180Gldy/34Mf2+hDhpEF8iIkThggWZ/BNx06TyfUsv+j4ZktVlmw+BXAFsCIKmXPlxxUi/TQFmSEtcmnM6QRzuBGpBL8aHWR2srRcspWoB6PAnU/yrRTUaWfiwbDMtQblqDasABVhvmoNixCbcwytMRtQWf8LnRa92JcwvuYnnwWc1POY3/xV7hc+wO+aHuOJ2N/xpnir3Gm/A7OlT3Cjfrv8Vv333Gu7gk6LftE/e0x78No89uoNixDhnZAxsgs3WQ5T8uj+hc1G8XGRSiJWYrquLUCekXGJSiPXYlq8zrkG+dLHHpz6g5kRE9HetQU5BrmICd6NtIiJyFRMwbJ8sbBqelFsroXiSqeuRH4CHq0wPQgLXyc7Pgkej28FxkR45DNPVJEn/xmI+PjCMzvp0eMkfGKx/ZW3vSGtstImhe1DNWmt9FpO4HxqecxJesKJmRexuSsqxjIuIaJOdcwPvtTLC+6hWWFd7Gi+B6Wl97GkpJbmJT9Gabmfoap2Z9jceEdLM6/iTFJH6E78RT6U8+iOm4niozrkB21EHk8GYteIoCbqZ2BNPVkZKgnIzV8PByhPXKX+xIAVTRu179Me472LoLeuwha9glT0XU99hRr5DNLGX1dcf1+w9z3rA4EDHMpo8MZu08QdPkJ5cqEvjje02YL6Gn8ChDBMZPiC08DfQsR6V8szXMcf5NCOqVHWTGQV8LkV4U4/1pYA5tg9q+GOaBahJuYIHoG21GqWYAptpOYbjmJ/th3MS72IKoilyFN04di/qGpnYrRCQdQG7MKubrJSGHun4pMuBHxwTyNq4IpsBwxLK4KoEm8QDIAFWGIe01aYZQoLPenxGNxB+qKyXLbiOTnyGkcLUT8a8r3lZ0g/+BQghSkrsDDZXf5XwDoFjwUEOT3h/MiRIQRKsMEQK2wQAE/V0iCnMkRNJkULWnRvBZh65sCfMo5HA3SIcr+T8COL0h5btb3L4oHkGdyrzEPcNhroS8k5JQXIG8oaS5kf3Lf6wLB/wuA3P9JqAFP2yToQGGBYRxdReFV2ttexlW5ioqoBv9fhTdwsGJ3Yes8PX8UPH7/RECh8ZklSB7x0PHCwysFkZ4piBzhhJ4BB94scc5CnF8BrAHFsAeUwSGsr86l8HYgW0WwG4lMVZdy6aEaifyIcciPoJo5FvmacSjRTUF11FzURC1Ai3Edmo3r0RCzEg0xK9AUu1aU4HbzVnTHE/gOoy/hMCYnnsaGzBu4UPMTLtX/hG2513Gp7jEuV36LL9uf4enAj7g/+nvcaf0R33e/wNpcKr2HMRB/CC3GLSiib0w7Hknq0UjTDCBDMwl5NLkaZiNHPx1ZkdNQFrMM5aZVKIlZJgXmFXHrUBqzDoUck+MWo965BZm0uERNl/w3xiY5deORpBmDNG0/0jSsZmTnhGIdIfilRPQiXd2HlPCxkkrC0TZXMwn5VHQ1U1GsmyXpxvT4ZWsmoEA7C4W6uciPnI0s9WQkhfeIusgxNE0zFRUx29FlPYexjqtYX34PW6ruYWbONawo+wqbKh9iZfldLC69jf0Nj/BB5/c40/UcB+ofy89dWXoX03I+Q1/6J+hNOY8m22E02g6iPv49dCScQIvtIMpNWwUES2LWIJ/iiG4uciPnI0MzRcSX5HDuM8fIPlDG4GCmt7QK4FgC6iXk1Mx7XZ9iZSfonesCQIIfuy+yoeYVyAjuxBRBhKOf4otT7CHuqwg20r08AXPF+it2GZqKCYQUEzKhYswUBROaplmgFcwcvg7ka6YhUz1ZCUkNGYnU4PHyh0xy8EgJXSVji2cNQQj3iDWo0C3A3IQLmGo/hiWpl7A5/QZaDFtQoluMvMgpyNNNxkj7LtTErkJe1GTpEUmN6Jbx1xJMCw4BsEKekSX3frzlZipOrijO3DfKJYwL3Aju4VTM/xcgUgHnPXU6wr1dYClVB4oqLMqwKyA1QAQQC7w9fm99cZ29ucIPKHgozwhPqsPD4uTrV5YYxSA9gvH4sjP8vUfw1W7wTRcDfMPFArkP/ONrwS7wU57bBkMAfIPqsIClCCkuAHQxQAFBegDfog+QiS6vRmBJapbzNSXDj+OvpDa7Qk3JBMn6JNJK7DIxUlTORyAkkIUMIaj9bqyVx10hH3198TLmivgh523c8ykR9orXj+OuA9oRSfL0nsz2y4CJBeVsa2NAKcWOwGokBtUhPawNuRE98vLVvciLGCOXGwQ/nrKV6aa/fBWRs1ETPR/N5uVoMqzEWMsBjIt/FyPjdqHFtBGdcdsxKn4nxlkPYCDhKPoTj2FK4mmsTr+GA/n3sCf/S+zM/hzvltzCB9X3cH/MD3g68BOezfwBfz36Ai82/YbPWp9gwHIYi5xnMNV6FIW6+cjUTEa6pl+6HtgPkaweizTNeKRpJiBJPUZSf8uMy1AYvRhFMXxLUWpah+mNH6I94wDK4zegPmkTsqNnSCEOO2EzIicgTTsglwEZ2n6JSkpnuY56nCzIyfyo6DLCyUlVN2KcKLmFmuko0rJTl6LPTBTp5qBQOwclkQtRFrkUNdG70GDejQrjSgHqFA0FCebSTUOVaSt6Ei5iSupnWJZ/G+tKvsLigs+wqfRrXOz5Ced7fsCxxu+wp+o+Npfdxt7GOzje9hgH6x7hROszzC+4ibak06iMp0L8Lqri30GD7TC6hQl+iBrzbpSa1suYnR05D5naWcjXz0e2bhZS1ROlyS6DBmpVtzBTe3C7RFmx5jI+oAFx/jWI9auSUTPapwhRPoXQiziSKwAYKeMxKzgVm4xbCAnycLfXKQAoQQHDlAQUpdvEpZJKQIBbDOBImYZQ3tjSD0cDtW+hnMjxn8se3IGk0F7ksFUu6W2sqr+IJuMKFFFV184Q5bdSPw+NhpUoj1yACZZDWJn8KWqjl6MpZgM2pd/CXMdHGGN5B0WRc5GpHYtW8ybUmdahwrRErkTIAu2hzQoDZBgChZqAUhgDea7HfSBN3GyIKxBQI5tTQI1AriTkKMKIsg/kSKwAocs8/vLnKgX3UmBPZjxCCVANkuRuApu7v0UBQOX2V2Fzw4cSCI0Ckt4eFoygP5BM0cUY3Y/+QPoFhwzSY8ggnTBE7gPffCMcb76hEvDjc6vDsu9zGZ5fo+DxL0yAcZ3JuYzSTJwRAOQITLBj0ClLiV6KH/+L9ZHluUBuEG0wiunZn2EHg1yJL1Ja7gZAxQRt9FREEeWG1yx+Prenzw1yoWJoJsglIIKx2x7sHqXJWtnxaSXG3oFo7xREe6cKA9SR/TH01CtDye6j8su9n0RT1SOZ4kZIM7LI8tRjUKIdQIl2EvLUY5EV0YMcdS8KtbS4zEJd9BLURi1Bg2E5GgxL5bPDtBEDlvewOPky+qwHhfW1m7djjO0dTHIcxbSkM1ia9hm25z7AzrxbmJV4Guszr+DTxud4t/g2VmVcxq2eZ/h5zq/4ZcOP+M9P/4q/7/grdpVeQ7NpGyZYDsheJ087Wwy9VGU5gtpC22FXdQpLYzJzsnqchJWWxiyVPWCBcSEKjItREbcds2rPot25F5WWdah3bES6fhLSmBKspxo7FdmRUyUtJEs3QcIOsjQDyNJMlGuOTPUA0iPICMcgNaIPmRqyv6nI004VBpiv5WKdHsfFqIhahoqo5Wiz7MTi2ksYlXAcNeaNyIucK21m6fx7R85EoXElOhynMDXjGo42PcWFzqc40vQIV8b/iB+W/gVnOr7F9sq7ONPxHT7ofIqdNfewtuQrvN/8DfbU3cWM7CvoT7+EbudpdCScxNjkcxhDK0/GdYx0nEFxzDrkGZYh37BMADCVnkPNdGRqZ0qadXJ4HxyqHiSEdckukCd5tpBW2bkxesoUwFGzEvGB9YhlJaZvmTIW8/zMpxAGn2Jo3ftBV6GT2yIjaif7SV7WeNoR8L/8b674fbF8uLIICYhiJ6FIkCFWFgYqMAswNqBeipGcYf2YXPAe3p9+B9XalSjSzsaM1MOo1M5HefgczLCcwoaUm1ieeAWzbKcwMnYH6k0bMMl+AivSrmJD9pdoidsof8A1mDai2bwNFZwSjHORqWM9p6ICx0nRksICmQpjCCpXHqtM/Yug9s1xMTv2pTAhRwFAd+cymfCrXaAy/itP2RW6wyYYpc/U6ECGp0pDHFVg5fZX7n/FB/iKAZIVjmAoKkdljzh4ecTBc5hiknabot1GaQG/wZHyBhG8KH64AJAsUJjdHxV2p+z3XGrvvygiCJmh2zrj9gy++VrIb3/weE31gqIHAZCmZ7f4QeBT7nkV1kf/H8HP7J+OaK9EV3KLctMroQYu8Atx9faSASol5q4gA9dIqyi7CgMk+IWKn4/gl4hwAUAbwkToSIRamF6yMD2KHNzzRXnx/38WjKw+ZHKzbz5iGW3lXyzsLzm4ESnM7QvtQHZ4r5yp0c5CNZcl17macSjSTUaFmJfnocGwAs2GtWiL2Yy22PVoMa1BV+xm9FsOYnL8+xhnfRddcbvRYdmGHutuTLQfx7KU69id+xA7cm9jacoFrM+6ioOFX+N684/YlXcD4+IOY0fWDdxo/h5/3fZn/GnNX/BD+9+wvuA8WszrMSp2O6r1y1AcuRDZ6skCfGQtCaFdEjpgD+2Eg2IEz+yi56I8dokIG2SAxbErUW/biTrzTlSa16PKsg411rVI001ARuQU5OtnIzdyBoqj56MwchZytJORR1DTTZPPHO0U5GgJhBOlw5bpL8pfn4n8yFnyGIxaGrUMVdFrUGlYgzr+2sTvwdjUw2iM3YPi6GXI1s2WIIV03WRk6mcKOxtIu4CFOTdxZczPeDbzT/hy/I+41PstjrQ9xJTsT9CR/AG2VN/C3tpHONH2FPtqH2J31dc4WPsNDtc/xozMSxiXfAbrCr/E4uyb2FBwFyvz78pIXBy7AcWxDHDdgTLjemRpFyBJPQHJPK/T8Df7OCRFjEGSK7zBEaYAIC8w+GIDq0VwoMgQ41sBk1+5iA4G3xIZi6O4G/TKhc4rB1rPbISzxW54CkLpEfRQjNLCCl0mYGGDvJWVT6WRjrsvJUrK7iqCT0SApKekicWF9QG8UY72q4Q9hCeFo5AUOhaZoVw7zEGZdiF64nZhgu0wSsMXYFHCR9iV+jU2Oj/DJPMBNESuQYZ2MgqjZqHDvB2z089govMIuq27MNq+Hw2xm1Fj5npkEYq4C9ZPglMzSgzutrBm2MKaEBdWB0NwOfTcBQYUQuPHEiolQkzlzRGXIJgm+YAikHgp1hhF/CD4uUZeN/jxppo7QYkVS5Lxl/H5ocNZkK5UZvJ58/e7L5NxWGylMELeArPfxdfDDt/hNvgMt8JTdoYchaMxbEg0hg5RQFBhf5EYPIgAqIQlCAt0j8CvEdAUcKMCTNCjECLMzw1+LnXY7RkUABz+muoFd38jXuf+j/H1CiqaPT0AAP/0SURBVPj5M8hUIqsIfnqEcs83yABbUA5ivJMRPjgGEUNMUA8zQz1MUX4pdBD8VCKGkOkpYoYIGa5UFwG/IW4GSINzPFSstGQDvVeyML8I5vh5Ma25XPo5orzSEO2dIc/ozdvectgCqmENrITFv8TF/kqRyGDS0FZk0MfGYIPwcSjUTESJdoqcqzESvEg3TR6vNyhqNBvXocu0C92WPXKb2xW3BV1xmzHGsg8T4o+g33YEo637MSp+D/ocB7Eo9RK2ZH6JxSlnpQBntv0UzpQ/wpWG5/iw5il25V3HzISj2JX3BW62/oIrDd/hdMFDnGm8jQ7bBlREL0Rd1DKU6ueLf44CBFXYRNUoyeHjb1obbRyqUUjV9qPAMBelpsUihJTErEB9/E602PeJP7DEtBQV5pUCgLlRM1FsWCRNY6XR81Gsn4uiyDkKuGlnoEQ/H4W62SjUz5YSH5bz8GwtWztN9pD0IhZHLUJ+1HzkRs1HuWEVamPoU1yPZvMudFsPosW8D+WGtUjVTEMqBRv+/aOXINuwCEWmTRiT9hHm5V3FNwt/xb1ZP+Od+js40fwYm0rvYlnhLeyofIBLvT/jvZbHWF92C3PymXJzG5sq7uLq6J+xv/ZrLM79HGeafsDRymc4Ufsc64vvoDPhGBrt74otps6yFwsKbqEv9UMURK9EkmYinOy6YKKNbioK9UuQr1+ApIjR8geLRUqd6sQTaA5gqCv7gMuEAdIeQ1Zo9C2RcZhMkPvBSLGk5AgI0i+oXIwwFNTlD2RnsUskERB0+dwkQZlnYcOZqsxPJaafbJD7QgaiSkm7T54kR/MyxOJKz0kJ60Nd9Cq0GtejJ3YvKnUr0WPagdWplzDLdhzN+tUoUM9GbEgn0jVTMDbhABbnnMXirPNYkXURB2ofY0rqCXTZ9qDGvAYVsStQYKQZfRJStUo4Q0JEB2wRbbCoWhAb1ghTaIP0PesDy8VoTSO0AoQZyvPhc6W+eDMBxolwn0yoaZimf1BU8QSEevIPhkQJPuAOkCNw2AgyQZqfeQkSp5zJjUiA91Cj3AXTI8iOZ/46+bL4argdviPs8B5O1diEYa6xV8BPPvXylBGY4EdbDIMSCGYKwLlN0EpgAgHPnRH4yjTtfgKCBEDP18JfUPl1CyAsMXKrvAESYa8Yn0MH8+rDgPDBRmjl2sOEiCGxUA+NhWZYLLQebGdT6iolnkp8exQ+zC+DDcIECP+PyMGf42GDzisFOv7J42FDxHA7YrxzYPephtm7EJFeTkSzrFlSXYqRyVvU0DbYA6pg40WHa+/HcNL0kDa54sgIG4VMVQ8KNJNQouVSfypKebPK3ySR01AVvQDtMVsxLu4AJlmPY1LCEQwkvIcxtrfRHb8DnbEbMS5+P6Y4jmOq4wT6bYewufAzHCp6iP2597E4+TymO05gb94t3Gn/G04U38c4005U6RejwbgKkx0HsSP/OlY6LuFC87c41noTFVGLkUdhQTtFxlD2vTJBhQU63MclhTFJpUsi0hNCOyWiimowz5sKDYtQGbserbZ9aLfvF3N0gWExquLWoM62DpWxK1ARs1SO4yuNi1GmX4hS/TwUR85FvnYmCiJnolg/T3L/8rVzkK+bjYLIeSiNWoIK4ypUG1eixLgUBdFLUGhYhqa4XeiwHkBdzA6Min8PE5M+QH3sbhREr0BhDJXpVciPWoXa+J3ozziKFeWfYm/jPeyrf4Cd5V9jb/V9zM2+irGpFzAn94rsAj/p/hXnRj3DuJTzGJt2Hpur7mJ3zQOsK76FU01PcK7te7xT9QCnG5/jTMP3eL/6Gdbmf4VO+3E0WQ+iLHYjigzrUGfci37Hh1iecwutlr1w0oStX4iKmE1os7yPauMOCWNIjuiVWHimWrPYycJO3qAm2AIbYJEorxpRYmmWjvYtkq+Z/kLwY9grL0BUIzIQNjxNMUXzebgAcJjCAF+WsvM3sIChO1DUzQqtLjaoCCcMEFB5Z0lYg9m/Ti5D6FtMDu2RYvVRlq1wBtPQPQoJQV1iNKcglRbeh/qYNSgzLMNE+/tYl/cpPh79DM/n/B1Hqr7E6oKLONv1C2alfYhxSe+hJm6t+DKLTYtQaOIZ4kw4I/uRop+MtOgZSNHPRYp+HhJ0YxET2gBdQAk0/vlQ+9GCQ1tPjlhxVD6ZsssM4VjslQKtPz2PtP7Q/kLgU4rSCYRKSZLyQsQ2pASr+rM6090x4kqK5idBj61/fiMIgAkCgD7DbTIKeww1YigZIEdgjszDDAoDJPi9pXgC35KkGAXs3ECnnMuRFSo/5mmcGwyp/PK9DE8lAHq/qX5B5kcBhCVHBEDu9qSxzdXhISxQ/H5RYnrWDImDmuA3xIxwdvUONkIzLE5AUC2g546qUqKrFJFDGYXdZ22i7MrXHIE59tqg8kiQMVg9IhmRnszwy4DeK00AMMo73QWADC9tQUpICxxBtbDzzjewBklBtXBKL0eLBJlm8Fg/Yixy1eNQqJ2MUt1MlEUy724GqgxL0ByzHn3mg1jkuISFSRcwyX4E46zvoNfqAkDLBoyz7Uef7aAYl1lkviXnU+zNuoWT+c/xTu5XeKfkK1xt+hWHS26jm0voqKWY5jiELstGdFq2Ym3OJRyvuoMPG7/C3b4fMMN5CAXs3YjoF6BLYCR8cIvEz9OTx5QVluRYWcIT2iqskNca6bxAiVmJLvu76Es/geaEfSgwLEEWG8ZiFqPGshoVxiWoNC5DhXExSiIpXMxHUeQsFEcuQJ6OADgHRfr5KI5aoNQxRq9ATcxGNJq3otW8A/1JB1Ft3og223vosB9ER/x7qI/bi5b4t9FueRfdtvfRZt2PAsMqtKbux6iUI+h2HEab7SDm5V/GT4v/Fc/n/BVH6x/hdMt3ON7yLRbkXEdP8ll0J5/FKMc5rCq+iQs9P2Bj2W0sKr6OCz3f46OO73Co/gE+6fkeR5oeYnvVV9hd8xWW5l3DvKyrWJR9DQOpH6I94TDGOk6hw7ofjaZ9WJh+Bevzb2Ne2nXUxGxFeuRs1MbuxqTU62gxH0a2bh7StZNFTKIyTL8i2SDNyOz4ZbET8wtjAysVK4p/BQy+9AuyY0RJSiYIEhB5RUKLDO0yHIuDhiVKVt5L1ucCQaVPQ/HAKS9eMQS7ajppCqbRmEkqNEHrfUthCWyQiw0y1PSwPnSZt6JAN1XZ34U2SzFVIc8KNZPQn3AIExIOY6bzA7xTcQtfrngGPPof3Fn6vfwBtq3iU7xTfR8Tks5gdt5HGOk8gErbZtTYt6DSvhmZNMsbZiBNvwj91R+ir+YMkiNniXE7Oph5hmXQBRRD418IjX+B7AbZlRJGNuhLIHQZngXEFQuM+4LmVSUm6zHtCPUkO1QSZURVd12VhHmnyUgt+1JJy3YIAPKTz9sjXsBPdoBDlE+KJcM4Crvvg/8XACqs7+UlyMvkGCVCyz0iMyL/ZWjq6xREuAcM+e0P/m9pXhD02OfrK+CnlJUT/FhkFDokWtgf+3wJhGSBag8zjN6piGS5OL15QxUGyDtgGqLd2X1KcIESXqAAnXLL61Z7FfYXD5WHFSr2ejC52Z87mDRoKXR4OaEd4USkZxqivNNg8MlGLIur/asluJSChyOIBuc6efT4pYa2CgMs1k5GgWYi8jQDKJAReCpKaWw2LEOHeZuouzMcp7A58yssSDqL8dZ3MZoXHZbtGGdVmN+UxBPoT3hP/oe30HkBy1IvYnfGHZwr+QnL006jK3Yt+uI2oyF6EfLUU1CmnYUyzRy0m1ZhesK7WOo8hcnWA5gefxg7Mz7H5rTrqNevkOipBDlTapHCIeU1ySdLdFhAxBDRpIhu8QcWRs1HdexG9KYcRm/aCZTHbkKGbgpSNL0y+vJP+3LDQpRFUbiYh7KoBSjWz0Fx1HyUGBagOHoRyo1MEV6CMsMKVMWsQbVpA5ridqPbegR1sdtQFrNOFN6R9mNojT+E6ZnnMDntI4y2nxDgabS8jXLzZlRadmJs6hlJKf6o/RnOd36Pz6b8jM8nPMe2si8wJ/MCVhfdwMKCz9CTfA6T0i5gTtYnmJR6GfPzPsOy4hvY03APx9of48qYH7E07yqW51/DwVqyxq8wP+cquhNPYnTiSXQ5jqLHcQIbir7GqsI7WFV4E7sq7mN78T2szL6O6alnsZxWm7xraLG8I+xvvPM0Vhbewxj7adSYtqI0ehUKdSuQpGIT2wCsIZ2whzC3kB0ZtIk0IC6gFvEB9QKEvL5gCAE/aVRmYGmkFxXjfOhZBjUiFYEervIgAp+LBfK5BRIyHCX3TgE+9+M9LEWSQPHQEWTzofEpgM6PNQOlEjJbrZuPlpg1cn5IH2NF5EJZWVRGLkWbcQdmJ53BrtKbONv5HX499jfg1//Cj9v/gT7HAZQZl2BX1W0sybyCuTmXsajkOqbmXcS4zFOodexGnnkpMk1zkWtajSkNH6G/9kM49fNhVffAGFqH6OBqRAaWQh/IRr5SRAYy2j9H/Izsag7zSZdbYQIgGSF3hPJkH8j9IEWSRKnUDBNrDBmiyzPpyV7mhJcXJ1wNCPiRAfLXhMGpIxLhOcyiML6hJhmFuQ/0HsZ9IcUT2mBeXYlwBHaDHT2BBESKInIV4maCrnRoJTnGHaTq3gOG/PYHr9dVLwh4gW9pEPSWFkGDdFJeRLCTxBfu/4Zw/I1G2GCCYRT0I2xwqksR5RGPaA8ropjCzBF4GH1/3AkqYQhajrNUeHm362FDpKei6BLwqPRSACEAhvG+d3gCNJ4p0HtnQudFk3OaovZ6UQDJgNEnR4SPWEZbBRAAG5EYWIvEIOUlhzQgJbQVaWHtyFf3oTJ6Lgq0k5GvnSR3q/m0k+jnoN64Cp1x29Br3Y+p9hNYmHQeU2zH0Wd9VxTfsdYDmOI4gXkpF7GAS/2UC1iedhE7C7/A1rybOFL8FG8XfoWM8AFJQinXzEK6akAAsFI/FxX6Ocjl17oF6DRuwSjDLsy2nMJS6wXMt51BtX6JWE+oAjJynpHxjJuP8qNNoQoxNMIG1SORqTTaAeTrpqNYvwAN1k1oTNiLIsMqpGsHkKZh12u/dL/W8jTOsAAl0bNRaViE8ugFKOGFgHE5qk2rUGVajZrY9ag1b0Gdmekz+1Bv2YG2+P0YYz8h53xN8fsF/Frs76E98T3ML76M0cmnMDXtEmZmXEFV3G402MkOT2BW+qf4oOkH3Bn/J3zQ9S2u93+PT8c+xZmux9hZdQuzMz7F1sqv0O38CFOzPsWh+ic41/MDTvc8web6u9hRew+3p/yCO9N+wbG2b3Cg/gG2VNzGuvIvMSfnKgbSLmJa+sdosr+HGuvbmJZ1EWtLbuP95qc4WPMtjtZ9h91ldzE15SwmpZ7B27WPsLviGfqTz6Audi9m8J857TKWFNzBJOdlDDjPo9qwGyXRG5GtnYvEsHFwRoxFAhOuJbm5DnGBDRJWysRn5vTxaxqSCYB6nyKlPc2Lfrk0GYVlB+gCQTcTlBMyV3yUjHmuQAARRbgfG5GCQLmYoO2EiTBZCKadhGZknxwRR9JCeqWAiVWaBerpGE0bVsxGMTmPsuxEh2kntpRfxkedj3Bv4gt8N/cFDjfeRG3sBqRp5+BU9z0cbnuISWnnMSnjEuYXXsOCks8wLvsDNCXvR4V9C8oTtqHEtgt5lk1Ii5kDh248YlUtLhCsgiGkWkBQy+6XoBJE+OUhzDUKEwD5pCeE5m8xTP/OOC0J066CLB/6KpXwWYnGd7fNya+J7eXo68cofe8U+HsSAM3woGVG4rPiJDPwpWdwME3QLE1SQJBsT0mLZmBChACi2w4j3SGuvmC3Ofo1lwFarDBKsMJvfxjxWugLnzciEEjwe0uLkMGRCJHUF0X8IBgy/YWjbsTQGIRT2R1slBHYOCIBBgYSMJV5aKxcgiiiSBzUHkpQKcML1B6Kh4+9vezr4MgbzswwDz7u/ByIGJ6EiBFJMv6qRzihGZEC7QhaX2h1yUGMTz5i/QoQxyLygCok8AVWu14NkoLrkRzSiHRVO/LU41GsnY48xrxrJyogqJ2MiugFaDCtRVvcFoy07EZ33F6MtezHyNjtGG3ZhwHb+5joOI45znNYkfEpNufcwN6CO9iRexOn6u5jTupBbCu9ihkphxAf3I56/QJMt76DxqjlKNbMFBDMVfcjO2KCgCB7Yisj56PTsElOmMoi56IycoGcnREAeSfKwnHaIqSL1p/nUlVSRpTNzlftRORyv8UdpmEhCgwLRbjgb16OdllaRi0tRrV5FUoN81BuXICqmMWojlmCBtMaNJk3o9HMoIataIvfizbr2xiXdBxd9kNoiX8XndZDmJR8EYuyP8eSos8wKf08OhKPos5yCDMzL2FiykXMTP8UszI+xfiUD7E49zMsz7uBz8f8hBMtT7Cn+j5OtX6Li6O+w+0JP+BQywNsLLmBmxN/wcMZf8Gm0lt4r/EhznQ8w6lRT/HppB/weMmfcH3qc3wx7Qccbn2I/bUPsKbgDjaWfYXtlXewOO8GlhV8jmV5X2B62mXMyr6E+TmfYE72FRysf4IjtY9xpuV7nG77DqMS3seMjIvYX/dEAHJM4kk0xR1AAdVS9Vxhf5XRm9CXcAYzUq5irO0DdFj2I0s9H5kR85Grno/U8Emu6P5WxDN2n0KJf7XsB8kMmdenBCoUimla+o/FJ6gIIQQ6YXbCADn+cRdGQ7ByT+yOiGIfCHd/ltB2xAd3QeWTixCGirri5UMFPLKh8c2XMnpbUBsqtAvlf5udlm3ozziIBXkfolA7H47QPrTGbcL7tV/jw8ZHWFd0QVrjMgwLsKLsA3w798/4oPs+tlR9gfHp5zGv5DMsKLmO6UWXMDL9OMoTdqHMsQO58auQaVqABG0f4iLaEKtqRkxovYCgPqgckQGlAoLcDYb7ch+YBTWjtNgnwkIl33zo5R7aNSqzCdA7U4zVOr9caLhDlDthjsBK37ACgC61nHs/6XN2wN8zCb4jEjBiWKw8KsLewyziE1QEkEgRQBiUSg8fqzOVT61UabJESUISXlf9Dvy4G3RH5iv7PzJBjsNkjEPeCv/tD15vhr3weTMC/hQ/WIb0lhbBg3QCgqEu9VfFysohBhl1jV5JsgeMHkHmZxXWF07113UKJ0KIePtc1xsSYGCHxsMusVUEQooc6hEOqMX64oB6hGJ5UQAwCerhydB6piqjr1cmor2zEeObB7N/MSz+pYjzo/JbCgvDDhhxTwZI+0toC3IiepGvmYDsiDESF0QRpEg3BcWRs2T31xS7Ae1x29Adv09AsCNuK5pjN2BU/G5Mc5zCyrRPsTDlElZlXMXe/Ds4WvYQl+t/wvsNX8pFRKGeBUJTkKQahUz1ODRHL0e/eQ9KtXMkKJS7PKXqsAvZEQPICOdJ2YCwubTwseK/Sw7jCNwhe5/EiA4khDO/rhxG/yrxq7GLl92uKTQpq8ciQ3x7/UinQVo7DmnqPsXOIqrnXFTHrhTwqzGtQr15DTrjt2OC/QhGxb+DsY4jmJj8IfoST2Kcg+PsMYxJOI4BxznMy7yONQV30W0/jf7UjzAr8yq6Ek5gaf5NbCm7h4VZ1zA/8zrmZV/H8oIvsCL/CxxveoSrY3/Avrr7+LjnGa6M/hHHWx/hUPM9vFP7FW5N+BnP5/4N+xvvYWHuVeyuuo01RTews/4udjXfxtLS61hV+Rm2tN7E2z138MmMb3Gy/xHe63iEC+OfYFfdXRxsfoizo5/h/bbvsDrvFlYX3sDM9I+xNPMaNhR8gU2lnwtrXFfyBXocx9CR8B5q4rejlqk8ln0oj9mAgqilyNUvRq5+EQo0S9AbfwILMr/EeMeHmJZ6GZOTL6DWsBcFkSuQHD4eqepxwro5FjNQVQDQvxYxfuzOLZGWO7Ia+gSVBBnuvRxKAKgAngJ8Sj0kv6cYpOVqRK5FnIjwKkJb/i5smn0RxqBmsaCE+bDPOFl6eQkiGp9sCS1llFda2Gg08LbasBS1sctRYWDYwUzER3SiyrQcs9POYGbKEbTZNyPPxNDbmcgwLMaVvm/xt8V/w6MZP+K9pjuYlX8Zc4s/weziK5iSfxndmSdRn/w2ci2rkGtZCkfkAKyabljVI2FWtcKkakBMaJ2AoSGkSsZiNu/JY5+If4GAoyG4BsbgaulAVnNMlpiwLMkb5K0xvYXuLEWyYwanuusyhRlTPXcBIcdfjsU0TvN8zr1LZXiC9IRw/+dKiOEYTADkbbDSI8wWOSU9muA3hLvB390H/z4ogc1yBEdXxwhH4LAXfm+p4UcQfEMtozDZYPBbOgHAMAKgMEAjIofFIXK4FToPizA/2l+UPEACnUk+IzwUBVji6rkX9LDK/a4bBJngooQYkPU5XACYBLVnsgCgxtPF/jxpek4VO4zCAPOEAZp8C+XF+hUJEJIBJgU3KN4/nrxFMLGkT8Avl+dd6gGURE5HnXElmmM3ocW8CW3mbeiy7EGbMKOtaI7bhF7bfsxxfogNWZ9jQ9Y1rM68gsNl93C66iFudv6CtflnkBVOYO1HiW466iyLkK4ei+rIeaiPWiq3s6kRDBDoRXJol9x7Mvook5cS6j5kqscLmPGWNoF7qNBWxAbUwKkbhRR9Dwx+VYgJqEZcYK3spayMWA9tFaU4SdWpgCFvcdV9EoqZq5mCHM0UUXfrTetRTYtM7DqMsu7DpMTjmJR4An0JRzEr4xwGkk6jL/EUJiZ9hCnJ57C55AEWZ93EitwbWJTzBcpMu9FqOYLJyRcxP/MLbC2+hxmZlzE97RMsy/4Cq/K/xOrC29hbfh/nOp7hev9znO15hI/HPMbBhq9xvO0RDtbfwbmRj3G08T7WFN3ElJRLmOi8iJkZn2BZ8XXsa/sa+3u/xoezv8HF+d/ixtbnuL3tBzze8gt+2PcCd5b8gksDz3G0/RscaXmIbzb8gidbfsPWyjtYW/glNpfcw8bSL3Fy1H2caHiIHSW38OWkP+NIxzfotBzBGFYMMGnGfhhdCYfRbntHdpyjbNxnfog60yZ02vdjtPUkpqZeQH/KCUxOOY/RtrPI0y5FYth4JFAsCelAfFCzRP5bAhoECAmASt1nLiLY7+vqEAlxB6lKjL5yEkcAVK5FXKqn3BDz5zBtJhtZcTMwruVdGILroPan9STbFSHF/RmvKzLkekTrlyuKtTNkFHIiJsgfgsxoLOOppmEpmmLXYCCRYtU21JrXITt6Lkbad2Ni8vvYUnYFj6b9isfTfsGNvh9xtP0++nI+wMT8i5hT9BkWlXyBzvSjyI5bivTYuUgxTkdi5ABs2m7YXEAYr+5EXHgrzOFNMLh2gzrGaQUUIpIGapaqB1cjKqgCGr9CuX2mekwQV8IVFHO0khjjClmV7MBXUfvSPcxfJ5rKqaK7MgMlVl9+7dgmx/J0g9RlKvFYWgwfpIPnoEiMGKSHJ/eC/P4b6pfBqQQ8t+HZvQ905wm6Rl/XjjCUAMgROBy+b4TD740IAT6yPxmHXSyQ7E83LE52frS/RHrEQc8xl4A3zOTa/ZEFxogfUJKg2d3h7uvgmOthE/Bjb4dceHgmvQRAmp41Mvoqj7tAAqACgvQAZsPokwejr/JiBASVcdgRxG7eJmF/6aqRyInokzE0VzOAHKa7aCeiOnoZ2syb0RG3A2285bW+jda4baiLXYtWyxa0WLZitO0AZjvPY3vuLbydfwu7827gZNlDfNH2DPsqPsNY61YZbbPDByQMtDB6CrIIhpoZyArrR1XcXDRYFiONFgbJo2uGJbBRyrX589LDGTbA+PbRovJaWPATVCejb4xfDWID62X0oTJJIcQe1iIASKbIRJAU1WhkRvQjy3WzW6ibgeLIOaiKXoqmmM0YbX8bo+3vYsBxElOSP8KExJOYmnIBExM/wvik01iY9TlWZn2F9flfY3flQyzP+xwTUz5Cu+091FnexejE01jDc76ye1hTdBsrC29gc8lt7Ci5i/drH4tN5dNRP+J43bc41nAfB+se4nDrfRxouIfT3Y9wuOMh3u98iP0dX2NZ+U2sqb6Ng6O/xqHe+/hkxk84N+UpTvY9wonRT3C04yn21z/C5rI7WFZ0E4tLbmBd3W2803kfbzd9jWOjHuHBlp/x84G/4Mnm33Bl6bc4N+8xri17ilurv8e9dX/Csfa7ONn6Db6a+mccbvkGyzK/wPysT7Aw+1NMc36MAcdZzEu/ghXZX2LAeQpFhuXI0M9Bvn4JSqLWIT9yJQojV2OM/RQaYt5BmnomEsLGSawWH3MFqRiTDUZLgGmBAoCeWZInqKJRWuo1FXsMDdO8ICEQui0y7MBQrkXsrm5iVnLmIGw4U2IYmJAjY6PEzstZncIUFSAkG8yHI6gNeSquVBhzxYmgD5VMC4qeixbzRvGoNsVuwtTUYzje9Ax7iu/j3bKvcbbjPm6M/w77G+7gncZ7GMj+EN3ZpzEp7yLmF11Df+6HKE1Yh7z4pcizLEdGzDw4o6ciST8AR2QfEnRjYNOMgiWiQ0Zj+gWjBPT4uCesQVRwFXQBpdAF0kJDEFTGel7ABNMn6KWc0yliCdOm+e/o6h0hALrGXO76+OgLZIgC74gFAIfGKX3CAoLRGDFYjxGDlKI29/Nyfd+DzJBRWS4LzMtdn+wEVQoDlDTpV55BBQBfC33h/YYKfD5vhssoLILIIAog3P9FQjUkGtqhsYgcZkaURxwMHvEwDrdA7xEH7TAzdB5m8QJyFBYRRJgfVV93bL2yC+SjABI+nDH2BD2CYKKL+bnAj/s/zxRRhOV50gaTjih6pwiE3JH4Fco4bA2ohDOkCalhbeIL5NjLkZfKb7aaTLAfZZHz5Iay2bQBPda9aI/bjg7LHjTEbURb/HYBjU7bPox3vI85KRexr/ArnCy7j9NlX+NizWPc6/wJc9OOoEw/D9kajrFjkK0eQJZ6vLA7gluGarwAY45qIpwhPXCEjBRFV9TcoGY4Q0cjTTUWqSou3jtgl6y6NpgF9Fg8zleNWC7eA6vlaD4xtAsJoe1whHVJ7h6TWahmc5/JFOZySaheiKaY9WiN3YGRlv3otR3GBMcpTEk+jxkplzAj5QomJp7DjNRPMIViDqP6Cx9jXe5tzEj/GI3Wg+hNPolZWVcwI+My+p3nsajoCtYU3MCByvvYmn8HG3Lu4P2ab3Cx4wmOVnyDo5WPcGXgOb5a8Su+2fwrnu95gVuLf8HFGT/g2qIf8Mn8H3F80mOcGniO4+OfYkvDV5iVcwFdtgPoiHsX4x0nsSr3M2wouot1xXewtugulubdxIzs65hZ8DkG2IGb8ylm5l3D+qqbONb5Dc6O/Q5XZn2Lu5t/wpV1j/HLZ3/Ht0f/jLPjv8O79Q9wZdLP+Gj8t9hYchsr8m5hZcEXWJZ1HfvLnsi/6/iEk2gw70KVeQPyDUuRETkLuZEUjVZhYso5jHecQ7F+PXL1C5CoGgdH6BgkhjFodSTiAhpEFKEqzBQZ5vWxv8PtDyTo8YUPT5UwBUZrhXg4ETAsAT6Mgx/KSwiehvGeNt0VG8XbWQoEqS+TlTkq+3On6CoWD2FmIQMafAqQGtqF3PB+SeNJYq2oqgMlMXNQaJyHutg16ErYh5UFn0uPzLKsT7E+/3McrruFB5N+wduNt7Cr4SvMLryEUVmn0Z11ChPzLmB28WU0pu5GpWM7qhw7UO7YhoL41ciMnY8M0xw4oycJCMarR8IS0a7sB8MaXWNxjQgmhpA6xIRxXG6EIaRWgJB7whAqxd6pCgByvPem+OMqXR9ulasPr2EWeA7l6ZtZwhCU3R+/Vm6HeS3iK+AXK33CXoOj4DUkCt6Do14B4GB+Rkp75XAywzc1AoISo+9Okebn6woDVOL0leY4Vmy6ADDMBYBh8H7zFRDSEiPWl0F6aIaaBPT4YoZbETvCLp+G4fGI9DBDRxDkeOxhgdaDCjBN0WR+vPJQAJAWGBUBkQDoYRcA5Jkbmd/LJ+OvUywwOvH/pbk+0xHJnlbvHJj9yxAfUAFbIEWQWtf424L0sC7kMs5KM1FAkGDBz9LI2ag2LEVn3E5hfh1xu9Bp2SMpziOt+9CfeBzjHccxOekMFqZexpa8L/FR1UNcqHyAKw2P8HD8M+yruYKxjo3ID2fhz1gpAsrm3ihsFDJUo2XUTQ3tRnJIJxKDO8Tcag1qlpcQrHzNFJBkBne6juEZ2OkI7UJ8YIvL+lInlwocgckaySJZQCTgFz4OBepJKNJORVnkTGmkq4paImM995kE9NG2w/IbfSCRC/+PMSPlMprjd6M1fh+mpF7CBOd5rMq9hXV5t7Eu/ytMS72EuTlXsTD7OlYXUrm9hslpF7G84Do+bnuKQ1WPsDTzS6xJpXfvKb6c9CPur/gJfzryAn/74O94uu9XfL7oe5yb/hR7Wu5jd9tDLC27jE7bLlTr16FKvx5V+nUo1y8XL2K5YTlKo5fLdUmjeYdYb+otuzE76wrWswSq/GssyL2OkennMTLjAjrTzmJs1iVsqrmD9xofYXPhHRxp/BbbKr/C+opr+GjuQ9zf8RPe6bqD5UXXcWXWczzd+Gec7fsWh5seYlv+V9icdwPrCr7ApMSPMDH5jFIuHr8NRcYVyNLNR37kYszK+QgLs26gPf59FEWvlmSbBGYLyplaL+KCmkScUkqWFBDUMM1ZmKBStkR/IMGPL5zANTxVrkYojJAFUiGmYPIyQksAkPWbLBZKVNgiz8XoG5QcPY6JzOVjIgtzAYskRDVPwwmgXzIcU7R9UnOQpBuQxr7+xMPYUnwbO4u+wvaSGzhR/0DOEbfXfoE5+RcxI/8iJuWex5icD9GbfQYLK66hN/c42tIOoTHlAJrT30N18l4U2dYh17IM6TEzkBTVD3vkWFg1PYiL6IA5vE2eKawJRgHCOsTKmNwBQ2g9tIEl0AUVQxtYCBWN1L6Kyk27i487Jot1mC7WJwA41CyWFyq/fLS+CABSCBEQNMFniFEYoADeYL18TSD0GqSAIVnhiLd0CghyJ8hdIYHwf5UpKSyQAgj3gi8ZoKeLAfq8oYLfG+HC/gLEC6gWMUQ7NAaRQ2NhHm6H1TMJFs9EWDwdiPNMgHlEAqI9CIJx0HtYRBTRizCi2GB0w22u8Zesz/VcCrAYnocz2EDx+gnzcz0BQIogXhlii+GnPM9MONVtyI7qgsWvTLx/HIGTgpuQHjYKeeo+lPDMTT9bVOAS3QxUGKaj3rgSo+L2oCd+H0bT+mE9iKmpJzE17TQmJ3+AeSmXMTf1EpZlXMGuots4WnEXpyru41bXE/xp4S94Pv83bCw+ixLNLAGgMv1cCQtNDu2UuHIbE38D6+UzPpBKYrUkEVsDCYItcoxvC2lGfGCTdOmyHJtpxanhrKMcKdFN9uBm2IIJmG1IClZ2iKlhoyWENJ9FOJopKNVNR03kYtRGrkBt9CoBwCbzVnRZ38aEpA8wxXlRukCmplxEd8IRlJvXotaySwBwVd4dLKSp2HkKKwu/wPrCr7Aw9zpm53yCKWmXsav+S5zs+gb7a+/j3oSfcKnrOS6N+Q53VvyCPx17gf/45K94duhX3N//E46Pv4/1ObflVndh+jX0JryHOsNalGjmoEQ/G4W66chVT5bdlTBjNZX4qXL6V0iTNn2K0YuQq5+Pyph16Ha8j1X5N3G09jssz76O8WkX0Zh8EvVJR9GX9TEWln6KTbW3sbb0HvbUPsCusjvYVn4Lh3ru4szUB7g05yk+Xv4N7m35Hs+3/xk/7PkN91b9iI+6H+CTcd9iX/FNrEi/gjlpFzAx+ZR0r3TZ9qIweiWyNAvRbtuDBfmfoSXuEHIjlyIlfBKSVH1IDBst8fqmgBoRJWhcVkbhPKi9cqBmp69nNiLkdpgVk5nCDsUuM4JR90pOnnIzrCTIEAhf9pBIE5uSoSej4NA4eA01w5ujnyjKNBnz4oJm5HzEBtaJuT+fIRTqPolRc+omSNMeme3k9JPYUfo19lffwUdt3+DJnJ/xxaTvsLrsGlaUXsWays8wrfAi1tbfwM62B5hfcQVTis6hO+sE2jKPoDHjXZQmbkOOdRlSYmYiKWoyHCyr14+HTduDOHUHzBHtiIvogknVonwd3iU/NoQ0QBdUDg2LlvzyEeFPEMxDqE8mgrycCPQkA3SFpboeTc8KECoskEDIXECKILwTVtJjDAJ4PgQ916fvUIN8erFQfbBeQI+PY7CMwlSIJTnapQq/qcLQN8Mx7E0Coas0XcZgFwBy/xf8lhaqtyIRMSRanmqwHhGDo2EYHoeoYWbEDrfCMsKBeK9EJHgnI947UUDQNNwmTJAAqKcvcIRNQFBLYJQIK7sy/g7nY3cvgw4UAOQOkF4/vlfgp4gfAn5eWYj2yZYdID85Apv8i2H2L0F8QBmSghuRHNKElJA2OX0jABZrpwn48fqjSMMLkBmojV6GrritGBv/LiYmvI95qRcwy3kOM9PPYprzQyxKu4IVmdewPvsG9hEAy+7jastjPBn/DH9d+gL/b+d/Y2/jebG6VEcuRr56ipKMHNoJW2CrMDeaaPlpZNKIfwVM/rUw+dVICrCi8PLigNaKBmX0DaiFPaQNaRE9oho7Q0cpL6RbPimm5Gj6kSe3zDTCzhaxZVTMNsxxnsBoywG0xm5HY+wmdMa/I0IHd36Lsm5gQfZ19DiOojJuE1qsb2NhzheYn/k5ZqdfwbysK7IbO1L/EDtr7mBe7qdYXfg53q1/iN1lX2Nn8Vc4VP0YH3Z/h7+f+jv+595/4PvDf8IHMx9jSd5NTLR9gmmJ17Cr7BsszbqKhqjNKI2ciwJ6LV3rhyyKNeFj5N+BSmZaWK9rXTAgqTel0bNRZliILO10pNM6pJuNmpjNWFdwHe9Vf4tFGdcxNfsSRjrPotJxCA3O4+jM/AAdqR9gftFneKfuAa52/YiTLU/wXstdvNf2EMfH3cfp/gc43HEP1+d+j1+P/xV/O/9n/OPyX/B054+40vUEJ8oeY3vWPazLvSWnfe2WAyg3bUK6dg7KTRswNfUsOiwHkaNbhHTNdEnqYWAB7UrGgBpYgpukw1dhgvnQeRcIIyQYEgQZa897YnoGyQq5K2T8PoFQ2tK41/KwSbyUMvoq6TIvW9OG8je+GV5DCAIMCbBJ5LyKwguZoG8RDAHVsoaRq6Yo3n6vRLJuEpxRk5EfuxSLSz7GysJPsbX8M3w75zf8tvIfODPyATZVf4Ed9bcwp+gidvLXrPtbLK68hvnlVzA2/wTq0w+gMeMgiuybkGVdhrTYeUg0TEFC1AAS9BOQoB+AVdsDi6Yb8epeWNSjYdeOh1XTC3N4J2LCWqAPqYYmoAgqv1yE+eRAHViEcL9cAUEGxnK0FyY43OqKzFc+BfwlCcYMLw+qwOwOUcqTvMj+Br8CQd8hBD+DjMQK+DEw1Q1+Gnkcg4e9GYGhUvAWjqFsvZT3qklOPhmI6v162Av/NyIQPkgPLa0ug7nvMyByqBH6YSZED4uFTligCebhNtg8k2DzTpIROGYEn01GYwIgxRBeg+iGk/25AZAs0ArNCLuiBLti7DUUPsgAXX4/7QjaXtIR6Ummpzzu/YxMxhXhIw8G+TpfBBCba//HcNMsVQ8yVd3i/yvSThPmR6W2WDsV5ZFz5cf1hmXosezDnNRzmOu8gLnckTnPYV7aJSzPuIZ12Z9jd8FXOFLxAGcbn+Db6c/wcOwT/H31X/CPTf+GNVXvo0Q7F40xKyUdmTu9xOAuUXLNAYpnjGwwPpA7o0rofUqg82UDFwu0i6D3LRGbC43OND7HBlL4qIU1pAXOMHZscE/Y64qi7xH2lCcViEpWYZ1+ITqMG9FveReL0s5jgu0UxlmPos92VMb3mSmXMSvtUyzI/hzTMz9GW8K7qIzfiu7E97GaXsaShzhQ/RQrc26JCPLtrL/io47vcbD+MT7t+wFHm55ga9ltfND/GHc2/4q/nPsHnu7/E65O+xbv1t3F9KTr6Ld/iv6ETzA/+wu8Xf0IraadyNfNkL0kxaesiDFID+8GazNTBNBHIimE43wHUkJ7ZHxLjRiNHPUk5KrZIjcVqeoJcEYMSINahWE1NpTfxNrSr7Gx+h4WFH2O5pRjqEw8iPLEAyhN3I/a5PcxKe9jbK2+h6sDP+LT/mfYXHJXAhd2V93HkY77eKftHt5rf4DLc77DD0d/w98+/wf+du1veL7jN3wz8884VPIES9I+x9SUj9GReBBlps3IjV6MNuseTEk9jyrTTmTpZkvGYEJYD+JD2O3bLLtaCiLRvuWIYoCCTxEiWXTOOC2WpPsUweBXIsky/H6EV5a0yhEgqRozQkua0lwVku6AVQIgz+YIemRAfJKSMswqRUOhrK7kfpFl7P6lMLPKNXwy+lIP4GD/fWTrF4iNJUk3EUXmNaiM34Ya+07MLjqFn5b9Dd8v/hv2NH2J490PcbTnPra3foHDo+9jY8MtrKr9HHMrL2Ns/hk0px9BceJWpMcvQqp5AdLM85FmnofEaALhBNj145Gg70dC5ADskROQEDkBVs0YWNTdMEd0ISasGVECgsUIY2dKaAUig8oR5pOLYHYEeybK/o+qL4HQfSqoVGYqACjXH67WOO8hRvjyEoQscHA0fAZz9CXzU8CPo6+b/Snjr/IUEIxwgSBrMhULzGARRVxXIa8AUGGAAW9EIIwKsPT9aqAaHAk17S9MgaESPCgK0R5xwgRNBL3hFhFEoj0sMHooQEibDPuBmQbDPaB+uB3RHJOZ7sIgU7cdRmLsmelH0EsVACT46T0z5Qn4ufx/BMBY2l58C2D2K4IloEzsL1b/SqSzzCh8DHLD+5CtGoMCl0Ago69+HkojGfDJXeBE6extMa3HRMdRTE/6ELOdFzAr5QIWZ1zBiqzr2JB7Ex/WPMatkT/h9rgf8XjqUzyf/AOwB/hk2j3xEZZoZ0l2IK0wdOtzt8fxiEftZv8a2AIa4AhsRYxflcISGD3uWyijE3/jCBMMqIAxsFIAMCawUkZjiaEP7xMQTA3vRkb4WGlcy3fv/XQzURW5AC2Gtegybcfo2HcwxXYKUxLOYIrjQ8xzXsLijM/EtMyrjSkZFzEu9QxqbHsw0nEUy3NvYmkO/XyfYGbqRWwtv4vTrU+wp+I+Puz4DudHP8XNmc/xw47f8I+P/xX/evbf8O2qv+D9mkd4p+ohro55jtNtz3Gg7hH21TzEvuoHmOA4gTzNbGQxiDS8B6lhHXCGtiOJQQ7ceQa1wMFg0qAWeRSDeNeaHDoSyaHdcIaNQYqKSTjjkMFYLZag00AetRCt9ncwPvUsBtLPY0rmRXQ5j6My4W0U2Laj2L4XBfZdKHe8jd7MM1hTdgNLSr7AvJIvsLz0FvZ3fo2NDbexsuIWVpfewr6Wr3Fu0kM8evdX/OXOX/HX83/B/em/4VzLUywvuIqepNOot+5BoXENig1r0Zv4PvpTPkCpYR1ytAvgDO+HI6wHccGtiOHJXCjN6w0wBZLZl4lRWonZqpK6S8ZsRXuXCDNkHSeBUOeTo5zReaYqFZGunR+VUI7BYd4pkiwjICgM0CwgyB9zFGakFoNWQ70zoef/fgJqpAOlwbIWc2tPIjNyBuzqbti1Y5AcORnOqBnIs6xAmmkl5padwp/X/gfOjX2Eg+138NnU5/hs1nf4dOZjHB79Nd7puIvtrbcxt+ITdGS/j+qUfShI2IB0yxJkWBYjI24xUmPnIDlmKhKjJyExapKwQVvkgPK12Gf6YNX2whzRAWNYE/TBFVAHFkItN8Wlsg8M8SYAJrnufnn+5gJBGYeZHk3wd2UBDjXCc6hRdn9ke3wEPtkDDtFj+ODIl4rwiEG6V2/w75mgGsPeisAQl/dP/H8vd4AhGMQCdQlDeD30hR/Fj9dDXTtAqsBqhL6lRTiN0LwHHhQJzVCDMEH9sFjEDI93AaCiChs94hHn6UCsZwL0ZH8ExuE2mDwTETsiGVbvVBjF9qIkvbDGMnJECqLE6Mx8PzI+sr9MYX3KuEsAzITRN0cxQfsVwcpWt8AaJATWwRHIVrdWZIX3SO4fo69KtNNRFbVQwK9YxxioCcjlGElgjJwpVyA91rcx0XEC05I+wJyUC3JUvzzrGjbl38DZlm/w9bgf8OcFL3C592t8P/8nnO2/i77knZKUTMU3Tz0BOaoBJAZ3whrUJD4xk3+VAoCBzeIdM/iXib1FnvSxspKwVJbpBMDYoBrEMak3uBZJqg5RlDkypjCtWpgUHysox4vgQlCnmFNrWIr22C0YbXkb463voz/hqBQyTUr6AAsyPsPczM+Fnc3K/QR9KefQnPAuOh1HMT/7KmZm8bLjLJYVXsWF3uc41vYAl/sf4/mGX3F/3Y/4ctEzfLX8B9yeybO2H7Ct/B6mpp3FSNsxzM/6GBsLP8fG4utYlHUZ3XH7UaSdJ0CdFs7yoXY4ghuRQP9iYC0SQrjzbJLeCwuFHTJkqtuB9cKQ44MaRAVnBiKLzDO1A3LelxTRi1TtBKTqpqCcfk3bMXQ6jmC08wTGp32ETudJ1CceRmnCHuTatyDLukmAsC7lEFrTTqEz8yP05V7CrIJPsaLyFuYW3MSiotvYUf8QRxu/xZWF3+H5uV/w60cv8M3cn3B13DOsKryO0ckn0WR7ByWxG1Bp2orexKNoiTuAGuN2uSNOVk2ELawLFhYuhbS4zuca5A8x/nfPcznFOK38QciQVZ1XoTDCGDbF+ZYi1r9cwJDRWO7QBBqkWa4U5p0sCjB3hIp9RhkLRRARkzDV4SSE++UgzdaNMO9c6PzLEBvcgriQkbAR/DS9sGtHI0HXB4e+Hzlxi1BgW4k862qcm/0QH4x5iI9n3MeXy5/it8O/4qfDP+DzRY/xUd8TbG+9hQWVn2Jy8Tl0Zr+PSuc+FCZuRIF9A3KtK5ATvxzZBMTYuUgSNjgRyYbpSDHOhiNyImzacbDpxsCsbkN0aK0IIpEMVwipRIRfEcK5C/TOQKDcA/P+l3fA/Pei/88mAMjH8dfTI1ZCUXn7S+bnBkCCoZdE4+tflqczHn/YYEX0UMZgmqKVKxGFAbrH3zAFCF8Pdb0w5Xuvhf72Bx8ZgVXwfSMMAQS/NyMQ8CZP49QIkasQrQCgegjZYDTUQw3Qe8RCN8z0CgCHWxUWONwO8wgHzBRKvJJh8XLC5p0Gm08aYjwZbKpUWLLEnEVGEnRKtsfUFxcDjPJi7FWusvfzViKwaIQ2+xbCHliFxOB6JAY3IF3VgTSOvxGjkavuE5ZXHb1Q9n2VUYyCmoFcTZ+Yogt0k1AUOUMKqnvt+zEp+ZQwmGnOj7Ag4zKWZ13HxvwvsbfoK3zW+RSfjbuHXuc72Fh2Dt2x29CgX4py3RxkqLqRFjYKKSGjkBjMuHWesdUgWphABeIC6kUAET9fUJ3CEvzLYZA/tfn9WimpFnsLlV7VSMUkHdEnBukMWmwi+pEjQDsg7I8pNlVRi1DLiKqYtWgzbRUjd7uFVZwHMM5xDJOSzmFuxudYknsLs7KvY0rmZYxJPYNRzmNodRzBNNn9fYb5mVdxfvQzXBn/DOfHPsEvm37F7SXf4/L0R7gy7zG+mPEEhxoeYmr6JTSYD6E0eiMqTZtRZtiA8uh1qNCvRmHEAhSEz0J6aC+SgtvhDCHraxbgi6eR278SlkAld4/sKEYaz0rlkwnMfPIHRkA9LFwZBLcgWdWNlIhxEgKbGN6LRHUvMulzSziEFvsR1Fj2oj3hCMamfoSWxKOosO1DuX0vihJ2otSxF9WO91Bm349C+x5UJr2LZucxTM35BO+Pe4r9nc+xpvRrbK76GkdbHuP91gf4bNl3eHbiZ/z6/l9waewTbCv5UsIDRiUeQbPlHYxznMZox3FMTD+DBvNeUYwZu29XjYSF99uM1gp+FV7B1GmKXWS6iUGd0kEiSdPc2UnzWxUSRSyrE4Mwd2Hu+2CyQoIid4RyISF3xa4cPQ8bNMH5Cgjy9I5mYqrHPlnSQBfN2/GQBrkMoRqczADUqElIN85EbtwyFNpWocC6Hqvar+DW2p/wy7Gf8eKDX/DP5/+K//nt3/Hi3E+4sew77Bt5F+sbb2BZ7XVMLjmH3sIP0JL9PurS9qMieSfKErehLGkbiuzrkW1ZiozYBUgzzYPTMBvJ0TNg1Y1DLP2CTJUJrUV0SC0MIY3QBVUgnGZvvwKE+VARVgzR7rJ0fgZ5MRkmUcCROYqiErNLRLx/RvgwP1BG4Rj4UCV2dYVIgZLEZSlF6rwRlssQFwMUAJQdoGv/5wI9efK1SgFAbxFBCIDK83NZYrxeD5VPWmJ4JRIklhiyQT0ihhpEHdbTFzgsDjHDbQKCBECLKMVJsHglweqdIiAY65UsAGjySoHRi1H2DDhIlYRnsj/9iDToXWOvwStbQk8JevwxgxBkF+iTp4y+gZWwB9YgJbQNGapRyAofjTxNn5y7kSHVRC9FVTSj3Jl71y9MipYY9qdWG5ag27YPA0knMD7xBCY5P8DinEtYknUVq3O+wHul9/B5y/eYmLIPzaZNmGo9hHr9MuSwAFzVj1QWWwePRGJwm2TK8Te13qdYlEGtjDoFIoDEu5RfBh2Y6ZUKrBbWkBTOvL9uyf5j1p889Xhka+kpJFgPIC9igggKpdoZqNDNRZV+Pmqjl6DO1QfRaFqPprjNaI3fifb4vRhpfw9jE89geto1LMz9EgvyPsfsrOtYW3oLswuuoCflBKZmncPc7Ct4t+GBgMC2unt4f9Q3ONv/BJ/Nf4oH63/EpwseY2XR5xiTeEE6OFqse1AStVCCGBiVzzPAjPDxcIZ0ITG4FQmB/M3egqTgFiQEKZ0bZmFC7NxQ2A8z9iRtWX5cIIDAqwo3KJgCmcBSizRNL5wa7tqUljmyLQd7iyNnocd5EhPTz2OU8zhGp36ABsd7KLfuQbl1N2ode9CbcQqj2C3MMTlxHwrtVDG3oMz+DgbyP8aquntYUXEX8wo/x/qKr7Cl4h72Vz/Ah5Mf48mZP+E/Pv0PfLflL1iXdxOz0q5iVe6XmJ9+GbVx+9Ds2I9ay040xO9GlXkjHBFj4QhnH3EXrCHtSoVBaLt4O1lSnhrGP8TGijuAij7ZbrScbdbCGdIBS2CVmKEJgrS5KHYXp8RECSty5edJviBP6ngjyxABSUxRmKACGk65K1b7FUj9piG4FvGsN9VPQX7cMuSYF6MkYQ1KbOtQnrQZtal7saj5PM7PfIBvtj3D//z2n+D//dsXf8XX657h1tLneLfnPtY33sWK+huYWPoxRuadQmvOMYwqOI3mzPdQmbIXJY4tKHNsR6F9gwBrQ+o+FFk3IiVmDuyRAzCrO4X9xajoC6xHVEgNIoPLofYrlMAHnvsxSUaYoKdD0mHE8+iZJtmD/Ov8d6cazCcsUEbhGDFDEwT54+FSo8kWOabFGJSIfTJDWmFkJ6iFx5sR8BDl9/ciiPKUsVjFCk0yQI7AvAQJcz33OKxCwFsMSHU/5VaY+8DwIdHQ8SJkmGKOlj2g7Abtwv6s3k7EeycjzitJxmDjCAdMXkmIYbApmaBXMvQjUhAXkAt7aDEiR3AU5mPwgQKAjLsnCJIFKrfA+TD7Fb+6/qABOrTtJQOk/aUmehFqDEtQGb0QFVHzUKibJGboPPoCddNQFjUPrXFb0Gs/KL6wqannMCfjEhZncQ94DccrHuJOx2+YnHQAJQwu4B5RN1v+h03/HvdYbO1KCGyGPahRMuSUisECaHxYOJ0Dg38prLS0hPC4vlV6atlTwQSYdJ7Dke0xMEE3FZmRE8TOkKOdIKIHgY9+P47y1fr5qI5cgDr9UonsbzSuRWPMejSaeM63HW30Mlr3oMt+GKMSj2JsykeYnnUdi/Jv4kDTN7g57wWOjXqCBbmfYF3FF9hTcwdvNzB04BZ2Nt7D6pKvcHP597i9+Htsrf4as7OuYWzKedTGHkC5cT2K9LPF+J2hGiNqdxJZK1vNghphD2yANaBWvrb61yKOYOZXBrNfBQzexdB7K4VDUiDOcc07D5GyD1M+Y4MqEeNaDRgDuA+thymIJ4DNsIS0KZ23oTT89iDXsAhjko9hdPJxNNjfRYllOwrMG5DFRjzLGpTatqIl+TCmFlxFR/oplCbtRJ59E4ocO1CWuB8tWScwtfQzLKS4UnMP66vuYXfN1zjW8gR7W+7hw9VP8Lcb/8AXy37Ezqp7eLfuEY42PsJAIuO09qHUuA1lxs0oNqxGinSgTEaKZgJs7B1hgK2keLfDGdaLDJUShJGt6ROrE/8wNAaUSQ+JI6RZBJJwb5qb2cZWJEnL7mJxidZnhLz45SzyYxqneTLGczEfuZ9VgJCgwWsL7gQjGGnvXwAjzfO6fjRmrYMzegbSYmYh3TQfudZVKEzYiKa0gzg07i4erf0T/nzhN/z189/w52N/wddrnuPK9Mc4NuYBltfdxKLaz9FffAEduSfRnnMc40svoCvvNMqde5FrX4dC20YU2bag0LoO1cl7kGnmiLwChY41iNeSCXbBENoIvQQqVCIysAIa/2KE+WTLvycTZYTxevLfhftNu3yfJ4C8JSYTphDi4WqS8xbmR/BTGOGrThF+xsBrmGKXYW0m94LKiRxFEY2A4O9VYOVOWLkIUYzSYWSAIS98yPQE9ELh80aoACDH4KC31DIWEwB9ZSzWKvfBQ6JkBOZTDzWKGZogaPJMQJxXooAfgTDG0wGjvEQYPBMR5emA3jMJUQw49VIqLZUdIJkeR+A06Mn4vDIl/or3v+7uD2F/NEAHVCKRIQKu9JfMcN5KjkWJdjKqouah1rgUtQwHjZon+X+5DEbgLs0FgO2W7XL2xpCACclnsCDjCtbkfY4l2ZexM+8GbrT8iC1FZ5GlpvgwF/XRi0XhJKgxvJIRSbEBVbLXMvqVIpKBmb4FkojBg/AoGrWDmyTRWaLtQ0chWTUWWbqpKDbOkQCDLO1k5ERPQ75prvyY7IrWHYodMvLq56NcPhegIWoF2oyb0GbaJq89biea43agNX4vOm3voifxKPoJftmfYHr2VSwrvoUvVv8E/PQ/+Hr9L9hVfRt7Gpi0chtbK2/jwwmP8HbnfVye8wRfrv4Wi/O+RJ/zMvpSL6HDcQQF0ctQFD1XbpspWFDUcBDQA+sF9OyMl+fS368Msb4K6Bl9SqRUiNHyOk8CXi70vvnSPauhfUO8cVnQsTfXKw963wLoOSL6lYo9iKsCPooMZM3xoQTBFljCOpHAPzBYwBQ1H6nR85BsmI30mIUosq5BrnkVMmNXoTyBlww7UZWyD3kJG5FjXYuKpH3It29BSdJutNPmkXkS44suY07pdawo+wJ7ar/GobZHWFbwBT5c8i3+48F/4qvVP+ParO9xacxTHKz6BvMzLqPLehj1pn0oMaxHTjRDVucjXTsPKeqpSAwfC3vYSGGuaap+FGvmIDVsnHgHzUGNiA4ogzmoFo7QFvF5WoLrZD/MhGquPwz+1XI7y+IhAoEULXEPKEqxXcIXWFdJpuj2zbnDAxQATIeK/7vzK5AztdjQVlgjxiBRPwHO6GnIiJmPLPNS5FrXYErpKUwv+xjHxj/Ed6t/wZfLn+DUjPu4t/YH3F74A470PsC8qk8xtug8egvPYlT+/4+t/w6vsty3heH997vXUumQ3tvsNbOk99577yEJEHoLvffeQQQBRcSKIl1EBCyAigICKoJdl2vvvc7Z55zvvO8Z3zV+9zMTXGev67qvZ2YmspKZmfH8yijnMKH4jFy7i95BY+5xVKQ9j3JaaaXukcovx70eGc4VyHNvRIFnI1Is8+AWb8E22f4aw6thDKuSrTBBmt8vidFPtsFsgVn5SXXol6EFqTsxZjSrOwVwAVINkhOoaDESk6klxhEk5XNcnDBRbqRFliTKMEHRYVgJkgcoWmDNIEHpg6P+9i/j/hLxh99TkfB/4sg88BluhpU0jhrhkGfipAUWp5gRii9ooA6YrfAYl3AB2QrHj0uRyi9eKj9ugJNgG5cyBIDjUmGW+d/QHFCAz4+BRyr3Q66B1P8WStUnji9h3LLWiw0+ATAlogUZUZ1qDhjL2MtZYnnfaFuHJq0FZvYHwa/UOE+8AGuY9+vai4mJL2BK0qvSBi/LuoTNBZ9gc+FHeL/xGzzs+Q88X/4+SnSL0WrZgFr9EuRET1XGmdKyKQt1tnEWugcHlCCWus2gIkn+MhOoI7ukMuCmLpW6UtJCdNNR416PEvty5JjmotS1EXUZB1ARv1mcm0nXqTUt184K+VlqabRg3YJu57OYQLNS9xFMSHwBPd6XMDnldbWxzHoHS/I/wOaqz7Cx6lOsKLmOQ5Pv4fMDv+C9gcc4M+1rvDnhLvZVfIaLc7/F5UWPcGbeN3i5/y6WlX6C6RlXMDOLW+NTqHVuE/NVAnI6JXvh7UiObJMKzxVaD1dwnYCenbMtUj8CKiRs3EoqCHlxfkUw+BHw8gX8uP3UCTlYHQWG6lBSJhQShgSFVA8Sjbktjw9vhZ1z1KguJOmmIZmhR+a5SDEPIME8B+m2hVLhlCVsQ4lnO4q821Ho2YaqjOdRkLgLWe6tKEnci2JZlOxGYfKzKEl+HuUpL6Iu63WMzzuNNVUfY1/tHRxqvYvVhddxbd9j/Hz2D3y+/TEe7f0d36z+G95ouYeD1V9gIOMcmt1HxDNxZtZZDBR8gCr7AaTFMX50jsSDFulJV1qHctMyMbF1kRDPGMzILhlvlBkWosAwS4xwM2Inocg6D6bAemU7H5AjZgiKK6is9AmCynEmVVOJkCrCbSk/x4WJSp0jRYZegrS0t/PmFD0BWdb54v5c6F6PAtdGVCbtxkDpGaG6bG+/hnsbfsHt9T/j9Vm38drMz3Fn48+4uux7LKn7EHMq38eM8ncxoeQM+kvOYXrp+5hReUmAsD7rGCrSDqIibS+KvDsV8Lk3Itu5BlmOFcIXdMZ1wxLZBFN4LQxhFTAzgCmiRirVqMBcAUBuhMP9OfPTjGI1IwTx/9MI0VSF0BGa5qgSkqRlhDAvmB8L8I12InCMS44CRRW4LvNAzTFGCNFSBSqnGJ8jDAFx1DPRJEJH/sGKL+CpSEgl+HS0an+1ZQg5gmHP6BA+TK8ZJRjFIUZHg4RRXIRwCeKF0y9JtsDxohJRra9DKr9kWP2SZQsc75eNeFrbyxwwAyZJfCMFRnN9ZtpbQOHgYeKbN4Qh503i/pwc3iiLkGTeVRl/GdmhnU5kRfcKDabeslpOnXWl2N/n66aj3LwQVZbl6IrfjoneA+jzHsV0OqVkvo/NeTewtfAGTtZ9g3s9v+NCw31M8eyX8GpufkviBpBOl5CIdtlecsDNhYciwBZA51+EWP8CmILLYQ6plJaOFvcUrVPqRt8/VoJZJAhblqDQvhxl3i3YufJTbF/9GeqTDqLeuQUttk1o4PduXiUAWGdeg0bLJrTYdqI7fh8meV7CBM9L6HEfRZ/3JfQnvYHJqW9gQfZ7WF30CVaVfIQFJDmXfijOyxsqP8cr4x/g1e6v8WLzbRyq+xJfH/k7Hr70Gw60fYqpaR+gO/ldzMm+ilmZ76DEsgZ5uvli30U3G+E0kuIji4tK2INY4SngswSWKMCjq7F/PkwBhXIIfqKHHZeDOCoj/HIGj08qJrIxKij8CwQkDawIpZIuh0GoQyUwMrg7pAI2tsUxffDEUY/aD5duEtyGyXAbpyHJMhvZruWoSdmDssRdKEnchYq0A8hP3oVsz2YUJu5HQ/bLKEzaiwzvRpSm7Vdb4/SXUZv+KibkX8Chpgd4reshNtV8jg2VN3Fj3/e4eeA7nJj7FT5Z+T0e7/gPXJ7zCJtLr2J22gX0p5zF3OzLWF95B9OyzyM1dj5yzQsluKrFuQ3lhhWosa9CrXsl3GGMNRiPdBoYxM4U9x5aoTEIyRHSBhPfQ8Ga43JAgcwGw8amK3qILEASRBFCVYRSRvBKl2mCBlUlihoTweDywAIYQiqk5WQVmMpMaOtCVHi3oSxhB6qTnsWc4nPY0vwx5tdcwL1tP+L0vHt4efoXGKg5h9Vtl3Fyzn0cnfwVdnd/iuWNH2J+zRWsbb6Bze2fYU3Tp1hc9xE6Ct5CXdZLqEw5iLLkvShmFe7ZgmznKqn+XLoJsMoGuB7GsGqp+gxhVVINmiOqERdcJDphMVcNzNY2wAR216APoE8TzOvoUQ6Moh0+LfIJgvJYxWkyWEnyhHnInZTqT5mmjnkiPH2YWOcriyzOA7kUGcMjj2mI+peIP/z/Ggn/v0ZIG/xk9eejxVAlQgDkIQBSIeKjxJAbSEK0i+A3LhnOccnwBGTA7Z+h5n5+qXKND8iE2z8Hbra3sgBh9cesDwIfP86FJ6QMzoBiOANLJBTJHVwu1V9qeCPSI1qQFtksIMgZIDfBnAOm0TaKn4/qEueXWvMyqQCbrGtRJu3lLMlYqLYsQ5dzJyZ6jqA/4VXMSzsnioiNudexv+RTfNr7G87V38eqjDeQGzdf2uVa42oUx81Hjsje+mTrS2oHB/hsffnGjZU/5hJYAqsRH9IiTr4ZMf3IiJsKb2QXPJxnRXZJTm+JYzWKrKvQmf86bl39T3zy7j/Ql38Sze59aHPskEVHk2UjGizrZJPdaN2MVsdudLsOYJL3OCYlvIaJCa9iEpPqkt7EvPQL2Fz8GdYUfYL5Oe9jc+1NvN53H6/2PcDx3vs4N/1bvN33AM/WfI4v9v2C747/gQNtX2BOzhXMy7+KhTlXsKv8K0xMOYZ8/WKU6BcIiTmFyXRhLWq2F0QaRwWsBD3O8PyLYApQrW2sXzbi/JQJADWwsX5ZclUGAZnKJEC+JkeeJzAKCPrni5ZWZGMETv9iWEIq5CbC+RhjGvXB5bCG18MeyYF6G9LMU5Htngd77AQ4dRMRb+hHgnkGMpxLUZK6DfkJm1GTdRQVmYeR4d2OitznMKX+FAoS9yDTvU7mVznenShNfh6tmSewuPI6vtjyK05Nf4hd9bexpfpzHBt/D3+89w98fOghlpdfwRuzHuC3I//A9YU/inPNgqxLmJx6HrPSr2JC6kkUWFej2LoKhabFaLBvQF7sgDjJuHjziOxCJmNH9QPi3p0hW+7JQqVxhrfAFtIIY2A19EGl8jNT7UEXmDA/giDnY9wE849cU4dQJjfajVC/RDEXJViSJE0QpAMLXzNTaDWc/HvQcSEygML4dShJ2IzqhL043PkZDrbewtbma3htypd4a9YDvNh/G9PKT6Ei8yVsar2Kmyt/waWF32FDy8fY1H4dby39Btef/QV7er/EorprGKj5AB35J1CT/gIqUvajKulZ8RRk9ec1TIM1uhWm8DqY6RFIm6zQcg0Aa8U6i2YJpPLEBBXIoWOMisP0ihLEXzbAHowb7cbYUfFSAY6UaEwbxpEaI20xFyMOBIxkW+xUmmG+RvyaESpwnRSZ4fQHlOQ4lR1CXbBqh1VLPFZI0k9UgGoGGI2QZ2JAWgyrQOqDfdUfW2AfAFImZxKViFtaX6twAj1w+PmWIFnwBmTC5Z8BT0A2EgJz5Or2z4aTMz+Z/WXA7J8JswZ+dv88uIKKER9YAmcgQbAIHnL/qPmNIOg1aTSYJqRGEAibpQ1OiSToNCIjhgA4G3W0vbduRKN1nThCFxsHUGlZghrrcnRqPMAZSW9hVfYHMv9bl/cRniu+hVN1D7Ah5xw6HFtQql+GbvtOdFm3ivytmrb30dNkmE0ApPKDLbAhoBSxzJENLEd8SBOSSAuh2WlUn8inPJHt8oeQFjsJ+cb5yDMtRK5pISrduzGz+QIW9X6EJvd+NMfvRb2NbftKobzUW9YJ+DU7dqDVuRt9nhcxPeltzEg+hRkppzE9+TRmpJzBipwPsabwY+H5PV/7ADfn/YY7C37HZwM/49aiH3GSYNj+AO+tfYQHL/+EfXW3sLH8BjZVfoolXJiwcsy/gub4/SjWLxIFCg0dUmjXRWdktvqBFbAFlsNCYq9/IYyif1XVnY4OwPR9G5uO6LEZ4pQsR3scwyhIPtZOzFgNFAmWUiHmiVpCZoQEvkDm0xZKVURgMIRUwhhaDUtEIxL0ffAYJ8Ea0w2nrheOuF7EG/vhtkxDumcFCjL2YtX8j7Fq4FMUZL6A0rwDaK9+GZnujUh3rUFu4haUJO9FgXcvqlJewkDJh3hx0j0823EbqyqvY2fjLTxffxsnp36LLw78jCvbvsHiostYUPQBDnXcxaH2L7Gz6gYGMt9FX9I7mJJ2EeWOXUg3zkFC3CQkUNNNmkx0JzwxHXBTrWFYgCLTUiF5Z+hmISlmssw23eRARk1Ain4SjKx+g6tgDq4QuRtBjdUd52PCjRNbeC4EWAG6ETSWBOokRIiRAr+OVloZsmVlG+yIbBIfP/ICc+3LUZ2wE01J+7G84jwOtl/Hmz138Xrvl7g05xHenPoIi2uvoDT1eUwtOY1zc7/Duwu+xb7umzg28TZuHv0Zf/vy33F4ypdYWs+q8Br6S8/JRrg0cQ/KEvYg17ValCJe/VShwBjDqwT0aIxAADSG1cAczoUIW+JK6ELLpTLkiQ7KQ5h/OkL8aI3lywX2aODHFpjZIA5piflaBI+lXlqbCY5Uy5FAAuNIAqId/iNs8BMQ5EZYtcA+adyYZ3TiFsOrLEeUdZaiwRDwQp6ORhjtsDTwEzrMU6wGOfszCADSKIHzv+iR3ATbZAZopA3+KCeMY12wjUsU6ksSuX8B2fCQBhOQBZd/Jpx+rAiz4GDGr9YCM+zcB4AObnoDChFPuktQGbwhlQJ+XHrQ9FQ5PzeK/C05vEGqPg7kU6PakB7dhZzYiWKCykwOboPZThYb5qLcvAC1dubcrkCHaxcmJ7yMWSlvY4UGgOQAHiz7AhdaH2BD3rvojN+NwrhFqNIvR41hOYrjBlAZtxC5AoBtQngl419MMgmA3OoFFMkQPyGqXdxD7GGNwgMk+LEFzjPOE6Iv/xCKbCtQ7liPGu8+tGceRWP8bsntoNEl55QEwEbrJrTZd6PLeQhdzoOY4n0Dc1h5pJzDQNolzEw9h+kpZ7Ao8zIGMt/HyoIbuNDzC051f4fDTbdwY/YjvDfxW7w5/mucW/Q1vjv7K96cck+MTffV3sae2tuSy7uy4DIaHM+hyrIJ+TGc+/UhOYJ8tna4QhpkqWENLFeBQAFsVyn8Z0ubiVityotm6A0NP2n3RAcTecwrBf8qS9eXq6s+T++8dDEVpZMKAVAqQv88qYL4etJYk7Ox2KASWCJqYGBubWg1DGENcNCNhIqDuPHwmKcg2Tkf6Z716G07jX//Dfj+/v9Ab9MpVBUdRV7KLmR61gsAZsSvQIZzDXLc21GXdgw9OUxOu4mV5Z9hffUN7Gu8jedq70mq2tGmL3Fj1/c4t/0e+jPOY17R+1hCO6mMM1hY8B62VF9Fb/Ip1LgOI8e6DBmmOUjTz0JC3ERJWEuy9MEV1YdswwKUmFchz7QIWYb5yNDPRUrsdCRzeRLTj4SYPuHysd03BVWKJT4lYwQ0hqqz3RV5nOhilUsKDUPFUGFchpCnWS36qkAak9LB2RbVhCT9JORYFqEqYTPaUg6IZvqzOb/g6syHOD3hLi5Oe4hdLZ9hX8ddjM9/ExUpz+NAx2d4acJtHOn7QqrDd5bfw/X93+NA7xdYWX8d08ouYlLJWTRlv4I89yZkOpYh27ECKeY5IoWzR7cJB5CtuGqByxQARjTCFFkLS1S9ACABMja4GBEBWQoAJRuEW3C2xDRIUOYIbHHl8SiX/NwqSJ0tr9oIkxLDys+PxghimuADQYYn0TKf1Z4GfsN0Sh3ydBxGEQCHsUIUAIz8g2BHAGT1F/iUmgP6ZoCRJELTHVpmfybEjqRFPg+J0TZxitaPdgoFxuufjtTAHCQR9PwU98/ulw7ruDRYxqXB7pcJp8wACXo82bAz88M/F67AIngpdQsug1foLuWa+oObX9pf1SFNnF+4AGlGckQjUiNbkBPXj2LjHJSbF6POugrNto3Cm2uxb5DKr9a+GrX2tah1rEOH+1lMTmIOxlmRhK3I+QBbCz7G24138XDyb3it9ivMTjmGSt0qlOpUS5gTO010rEkRnUjghnJwEUL+X5miv3DrGVwOS2g1zCEVInVzc2YY2YUM3RQUW5chSz8D2frZKDIvRallGUqY3Ru/TZxRmN/LBU29VRGeW2w70ON8Ed0O+hS+joWZZ7Ey/Sp25H6O1VkfYUH6+1iQcQmzM97FQOYlbCy8iTO932JP9Q3sqbuJkxMe4IM53+Pykm/w+/nf8dvbf8cH037AR9N+wbmJj7Gl6gZmZ72DKusuFBlXoUA3H1lc2IiVV6fG6eOmux4WCv79C6BntebH9pZVHCu6NESOSUEkbZ4o6RqTrJ0kRIzhxxzg+2zi1WFCGIGQpqFiIir/ljIXpSIiNkBRISQjIzBXBPVUEZBIS3cRfWgNrJGtsES3wRLTDruuF07jVKQ6l6A46wB2r/8S21Z/hZzUZ5GWsA1ZCar6y3SvQYpjIZKsc5BsXYqq5MNoyngdfVnnsb7yUxxp+RrraQJb+TnOdj3EOx0PcLTxC9x74xfsnnod0zPex5zC99GXcwr9WWfx7tQfsK3qM7QmvoYaz0FUefYgz7oSWZZlSNLPhoeu38YBFFjXoMi6HkXWjSi0bECWcRHS9PNks+2O6oGTJgthLbBSOhlUIRUwjVA512N1Rx4glyGcBVImRiAkGLAdpkwuaHSiWE0RLCV4nTfj4FKxqkrQ9SJZ349cx2K0puzFl0t/xRcDP+GV8Z/jTP9dXJn5GHtavsD+1q+wvOoDlCQ/i/nl57Cj8SaO993Hm9O+xgt9d8WodnPzp1hS8yFmVl5Cf8kZtGa/KoundPsCkcLRIMEZ2wlnTBfs0R0whzfAEFoNvVYFGkIrpTr0miaKU0xsSKkAYJhfhsj8VJi8StPjz0oQpEpEeQaqcCRpk6mRHukUm6wAjfrCpceYEdQEm2T765v/MS9EHUri9BKaNIJtrxagxM+NeCaWLXDEH6z0fG2wLESejkL4cPL+fG2vQcCPahDjKAaj28UQlbM/4yiX2GKlBWQjMzgfqYG5SNQAkIsPAqDNL034fza/LDgCcuEMyJfjCmTFVwR3UDE8QaXwUPPL8CMxPCDvj5VgFRJDqrXtL+MvlRIkTYxQe1FsnI1q60ppIVscW9Bs34A2xzaxDK+xrZKQ8AbnZrS4dqDbexhTkl/H/MyzWJj1HtbmXcPRqtt4t/kr3O77CUerPsVLtXewIvVtdFi2Ca8rLZpUkAnwhlPG1YyEsHYtLYwZsmUwBTFHVnEA6eBrD6uHJ6pVWmBm0eYZ5qLMtgq5xrnI1c9Fbtwc5OkHUGRcgnLzapQaFgrdhm1vq9j2b0d3/EFM9ryJyZ4TmJF0GstSr+CNxm/waPEf2JdzG2uzb2Ag4zImp53D0twrOFx/By+13MGLDbdxfuI3+Hbr77iz+yfc3v0DPl38I67P/wnHu+7h+ZYvsCDvIlpcR1Fp3YkS80oU0ZEldpYYFhD8GBjulMVHDZwh1WrRIYuNbMRI5cYKjgBGIEsWAAwfnYhwpp6NTkTY6ETEMvc2MFdE/2E8ZP2P9mVlMDCbORlMUFNaWFYztE+nKoLJYsKPk20hB+b5iGY+LalGIfSaq4UpqhHWmDY4dOORZJ2FTO9KpDiWoDh9PwrTn0dO2m6UFe1Dins9Up3LkWxbhjTnEiRa58BDMb9lOYoT9qAk4QCm517EzjplvrCl+hZOM65z0nd4q51mCo/x+es/YkXNJ5iTdxkTc86jP+s8Drd+hWfrbmNK+llUJx5FfcorqPA+i3zbFuRY16EkfifqE15AU+IrqPI8jyLnbhRZtyGfIGheinTDPCTETIEnahLiyQ8Ma4A5pBqGwAoZAfAGoOZ7KkhIWWXFSxVI8i9VEEorzEQ6yuoSZIPM1415vtbIBjEu9cb1iFPMpLz9eLT6D1zo+xovd3yKLxb9hDcn38OmxhvY03QLWxpuCE+wNu0Q+nPfEqL8worzmFN6DvNLr2BR2RXMKnoPc2vexdyqi2jJfBkliTuQ4VgCj6EfjtguuHV9cgiEpvB66CVovVyjwFAXXIHY4FJ5nnPAuJBS+X5ZvUo85hOZyurn1Wafsv1W7jCD1Z+0wHZJilOyOCWNY2bIqBFGjNCCkkiK5hzwGW0OyHmgBCcxM0QtR/72L2P/Ev7HuL9GKArMXyMVEGqEaLbDXIKQC0hAjBtpEYcY2xgXPP7JSA4k3y8ZXr90pAXmIiu4AJlB+UgNyEVKUB68Adlw+WeJAsQRkI34wDzEBxZItedmqxtYDEdgAZwBBXAFFSKeul9+TPpLUKlofxNDapAYohYhaREKAMUCK6oLubETUW5mbORSWXTUWFdK8ltH/FZ0unehxrEadY71aHJuQafnOfQkviDa2UXZFzE/8wK2Fn2Eaz3f4f3m+7g38VfsLLqIPs9hzPIcxaZM+v8tRwFDjaKnCgmabSE1nQQ/c1AZLMF0eimR+RW5gJzjkNAbH9GEhOjxIu8qNS9HOaklxoXI1c1BrlhCMfFtAcoIgvpFqDGslJa93b4NbfbtmJxwFFO9r2Nq4luYlngS85MvYlfRZ3ih9h5WZV3D8qyrGMi6gv7U81hTcFXS2XZXfS6ZGWtyP8Hnq37A13t+xtmZD/BK4wNsLvkMUzMvoSvpHbQnvI52z2G0xu9CGSM8DQuRGd2P1KhuJJLcHVQLB+ko3Miy8mO8oV8W4tjuStXHtjZJgC6MbiUa6Pmu8lhCglIQSiNQLS2N5qCSnDaaFvEERZUPwSqRIDh4/NJlOE61AyshtoSRjF8kCAYXQ8e82sgmGbjzDy/RMgNe8wwkWOYiO2EdMhLXICNhFSqL9yDZsQrJzqUoTF2PFPsSJNsWIMEyB4nWeciMX4ns+PWoSnwB04suYUHFVexs+ALH2u7hrY4HONl9H8ea7+ONeQ/w7u5vsKb6Y8zMvYTFxddwfPx9HG7+Cgvz30dV4ksoTziKurTX0ZpxAmWug6j1vojZeRcxLec9NCQeR0H8PhQ4d6LIvgP5tvXINC5BctwsJMRMQmLsBHiiumAJqYdBWwKRG+gjQbMCFFDwAQIVECPsGCNHA8IxHskVoXs0wdQQWiGjA3dUN7JMs5FjXYJtNefw2ZwfcGXqt7iz+GecnnEfSyo/wJqaD7G29mPMKj6HloxjKE3ai9kl5zE+9zXxBuzLfgfryj/GgpJ3UZm0B81ph9GQdki2y9QFew2TER/XC49+opimKkeYJgV6wWXKMj+0Ur4nukWTt8iYTVJh5PfsR69ANfMMHksA5OabFa6ad/JnlspXjuL88ZD2ws3v2JEWjBhuwDAGphPwuACRCpAzQMPgIoTnGS03+Gk5sXhaxWKG/+H3VAR4SIJmFUgwHFSDSGJcrFyjhxuhH2mTBQgNEWiLlRyYIa1vSmAO0gPzBAQzAvORGVyI1MB8WYC4A3PgDMiGMyBPqj4XA444N6PSg+oPLkEC8uEIogokH/E0PxDLK5of1AkHMD2SwKcAMIPgx9zc2CkCeszDrbQtQ411hSw76uyr0RK/GU3x21BjX4tm13ZMSDyGSUmvYV7Gu1iWfQWLMy+JseataY9xs/sb3J34I7YwDDz9FRRGL8fStHfQbduOSt0ilOsGkBTeBXtwpci7LAJ+rP5I9i1WnLegUkV8jWiBK7INKXR1McxFsWkxyiwrUGBcjOy4mQJ+pJrQJLSMpq2GpagzLkeLZRPabdvR4diFDsdujI8/jH7vK5ia8DZmJ5/DovTLGEi9hFkZ5zE57TTmZr2H2VnvYXX+Nbzd/h1WFl7BvJxL2F31KW4v/UU2mtsrP5UzK+cSpuWdQmvCcbQnvIRm13Ood2xCmWkF8nVzxHmaG243/QuDlJTNLEsPLii4wWWrmoYogt9oVfER/MIE4DSQG8WPtee1eMgIyrdGM9zGo10VCIpBKL9urFYdSkYEr0lS9VApwMqALVI4g3XYEgfki61SbEgF9JwrRTbBHtsls0C3sR8e01Sk2OYi2T4Aj3UWvJY58FjnING2ACWpW5BsX4Qk63xk2Jch2TYPqfbFSHesRG48FQ2voKvgNLY13cCrnV/jVNfXONnxAEda72F/4118eeRXfHTgBywr+AhLij/Bxek/4kTPt5hXeBkrKz/CQMUHWFL3MSbmXUaZ50UUuJ7D5Jyz2NlwD62pb6PE+zzKPIdQmXAIhc4tyDavQLphIdL185EYMwWO8FaYQ+tgCqmBMYQxk2QXqLAkVkZq/qWMUkkbIQCOHm7F6OHUxNqlHSaYeMO6UahfJC2nKaxadMKJuj4U2Bciw7IQSwvexPGmL/HBjG/xYPlv2NLwMZZXXcWKqquYXXwe7ZnHUJ16AI0ZR9CW+RKKk7ajNfUFLM+7jL70l5DjXCEUrobUgyjxbEGiaQbcBD5u5WO7RAZHErQ9qlUWHwQ+pscxZJ2BSjGBbO+VHphXSgJ9H/tkgNzoqs2uyghRbTAtwnwAyM2vkskRAJkYN3y4QY6AH92gGZOp5Qez1R0znOaoOgFABX4+AKQhKmkwT0WBVaCfVICKDC3VH23xufwQKZyixESPMMM42jFokJoamIUk/0ykBmQLALIFTg/KQ0ZwARLZ7vplwj4uQ/h/7sB8eIKK4JFtr6r2CH62gDw4CICBBXIUAJYICHol+a0e6RGtyGb2R/R4ZMf0SeYHlR5Lit/E9OwXUedci1LrAlTZlqLFuQVt8TvQ6NyMGsdatLp2Y16WCgBfkXcNS3MuY23uNZxv/xp3Z3+PH2b/hHOchxTdwG8r/g/6PQfQZNyIJsNqVOmWiA7YG9oinm/mwBKNBF0uXEBmRYjXX1gtrGFVsgChljVLPwt5VHyQjG1YiBzdHAlFou0Vsx0YckNybBUB0LQKHdatmOTZjzbbTrTZ96LL8RymeF7FlIQTmJV0DgvTL2NZ3mXMy3oPE1NPYlbGu1iQ/T7WF32MUx2PsCD3fczLv4Rn6z/Dp0t+xqaqm1he/CEmZZ5DR8pb6Ex+HS3el9DgPohq+zZUCk1oGfLi5kj7q7a+Nepn1Da+qvXl1jZDlhuc8YUz5YxV3CiCngcho7wI1Q4fh4zyIGx0EsI5H/RjgDjBjiDJyk89puDf91j54vHNT1mUysSg/lUsoBinyIAdpozRNYX5s5R+caYU3QRzlDq26A5YY7rgoSWTYZJsiJ36SXCbpsFrng2PaS5S7EuRw3mgYwXS7csEDHPdG1GRfBBlCYdRl/oa1td9jI9nfo+znd/gjdYH0hYfbLuPC7Me4afT/4Ebzz/G+upPsKfhNk5MfIgNtTfx0eLf8NnqX/DZ4l9xuOseZhVdQlXiccwqeQ+HOh+gLe0M6lJeR03icVR4X0SZa79UgQTAlLjZSIiZCmdkJ8xhdTCGMH6yQjbgzNzlppcqEPL+lFWWAkIxAhAA5AyMlRABw4NYvyJYguuhl/jKCrijOtDgXoPehD1ocG3CQNbr2Fr8EXZUfoQbM37EoaYvsL/lC6yv/QiT8k5INkht6gF0Zx9Hc8aLyHetRj5pRraVyLEsRpZtHiq8m9GcfADlnm3iB5hoHLLBovaX2SBMvGNOiCm0Vr4Pfj+SHRxIqg+lf3TDZkwmf9daGhwdYQYJ3/RDVC2/uEWz/dXafpkDsiXmdpgt8EgzRoxQVZ+vAuQhCLIVHjFMh5HDVAU47JlYPCPniQqQLTCBjwAorfBfI4UOE/5MHKKGG6TtjRluEvALH66XZQgB0DnGKyCYGkDwy0KiXwaSA7IFCHOCC5ESmAc3214/boGz4Q3Mhcs/F/EBeVIJcgZI0BMKTKACP6dYX5EEzSqwRLbBnuAKmQOyHc6Makde3CRxeKH5QYd7Jy6u+g57uj6RiqbGuRotzs3o8xzAhIRDaI7fJlXgeM/zmJP5DmZlnMJA5nkszn4fK7Lfx5nmb/DLpt/x26rfcY7pWRyCd/yIgYTjKIldhHzRdjLbd7qqkLTZn7TCoXVS+elo2R9YJqx/hzDxu5Cuny6gV2xejkLTUuRx9qebhTzdHEl2y4mdLqHpJfr5qCTNxrQM9aa1aGMFaN+LVvsudDoOYoL3GCZ638TSrPewIudjbCy6ieUSUn4R09PexdzMi9hWfh2vdT3A/LyLWFz4AV5sv4uzU77FzLx3MZV2Vumn0Zb0BqZlXsDMvPNo9hxBrX0bSs3LxJQ0O2oqkiUCsklrfUl5IcmZG1/SVdj6cu6ntb5S6XkRRrAb6R4EQALf0HEL4KmWN0nmhaHihqyqweBRHkRQCyqqBnV8IKiCsjUQHCT78o9GqwKZNRFcKq2wgeHdEfUwRTTCyKAehnvremGP6YY1phMOzqWMUwUIky2LkEPKhm0R0myLkWpbgkLvdlTRX9D7vDjIkO7ycOXvuNDzNY42foWN1bexu/UO9jbewSvjv8ZPZ/7A5b3fYW31TZyf/SNemnAfJ2Y8wuUF3+Gdid/hUMdtnJnzvczNFpS/j4PtX2FB8UdozzyPlvS35f+jJH6fZPdmmpcjxTCAxLhpQl62hjcJj8/EWWBQOeICisUkgPMxviaBo9WCgG7R1MCOHqEAkFUg3VEIFpwJ0nGFrSZnp96oDvQl7EGzcwvKbOskBnZT8QfYWXkdRxvv4Ln6z7Ct9ro4Q88sPI2GlAOoSNiFnpyX0Z7xItJt8+Ex9iHVOA151oUosC5GrmUBSu3rMSXnFbQk7YJX1w9X7HjERzNYvQuOqFYxZ7BHNMvPExdYJEe2+wG5iPKj7C1DIjJDRAnCKk/xHRX4KS9EAUAxRVDSt6Bxyj5fGaY6RApHZQhD00cMN6kqcBAE+ZgkaJ2cEcO4/NDBb5QZo4ZzIcJQdB2GMxh9nAaAfn+NUBrgp2MQPixWKDEEwchhesSKOapZrvqRVphHkwTthHtsAtICspAekCOVIMEwKygfBaGlAoAJ/jlIDcpHcmA+EgPz4ApgK5wDu38O4gPp8JKnWuAAZv/mDc7/yAF0B5fAHVwmZGhWg1yOuILKkRjSgIzILhTqpqPRtgYzMl/ERN65bKtRSedk6yZRTsxIO45uL6Mvt6Mv8QhmpzEmklvTC1iW/T42ZX6I24v/jv/52n/Dv+/6N3w/8Desyz+BSt0GdJl3o8GwHsWx85AfMxOFcbOREzNZBO1chNDSiTpg0mCMQcWwhlTCEdEMb3Q3Mo2LkGNcigLLYhSaliBXP0+WHnk6NftjPCYBsIhehczK0M9TBq6mVQKCzZat6LDvQ6fjALpcL4hF+5y0c1iQQfPWjyVvd17me9hc/iHWl1zDq233sSCfObfnsbHoE3w463vsqLmBKVnn0JP+DrrTTqI76SQWFV3Djq5P0eg8jErbehQZF8qGm5ZWCcy/Da4T2yrl5FIiW98Y4e+lq9ZX2/CquV8CwjSgk+jCkYwvVFcCYJQ/rd5Z4XmkUozim53AJ62wuoaOVZWgAj8VmKOCcxQIKgAkx41VINtgNQuM5HxMKsFixIVww1gNY3g9DCTgihddO6xR7bIptjLJTKpBtsgzkGieJ9VfsnW+AGFO/GoUJ+5GfcpRzCm6hBe7v8KNBT/h2pSHOFh3G+uqv8Scso+wsOI61pV/jnNzfsAPp/8N51d8izNzv8HlJY/w6bZHeH/pQwHPg+2f4+ysb/HmlG+xuPgqdjR+iX0N97C67CbmFF5FX/ZpFLp2Is+xAXn2tUg3LUFi3BTER3XDFtECS1gdzCHkBVYIAEb45YgPIF8PLjtYBYpZ6ginVH5DAEjum02qQ1bQkQGZiAnMhSmkEo3x69Ht3ov6+I2Ym/EC2uJ3Y0/5x3i++jY2VFzDpOw3MK/4PBaWvoeJ2a+jyrsDtUn70JB8ECmWAcTruuHVT0COZSGqHGtQaFmIbONc9KY+hxbvTqTopsMb14cE3UQVqs4WmJpn/k6Cy2Q5GBOQKyl4EgTFGe+4VETQ1UYswLjNZnuvQE+pXrRKbzAXxKHS44QOxMfxAoAjR1gwfITpT7M/3xk2jMsPnVzZBtMxWhmm0i9QJ0uSkcP0f/uXMf8a9sfYv4SDJ+ipKKHDhD4Tg+BnfO4wShkSPdyAmBFG6EdZoBczBBsco11I9k9DEn3//NNlE5yjLUJSpBXOR3pgPpIDcpEYmAtvEAnPWbIMcREAA3I1KkwenFoVyK0wCdE8zqAi0QPzSht8ZyArwmqRv5UZ5qLGvBhV1iUoNdJOfQ3a4rehzcEWcif6PM9jQsIL6PQ+hykpr2FF/hWsyr2CpbmXcKzmDt5peoS7877HN2sf4t8O/h3vTfoKLY6tKDMsw3jbLrSZt6KEKpCo6eL/lxbRA29os9hg2UMqoQ+gDIzzv1IxQOAgO8uwADPr3sHCjjMotq9CAasO/RxV+enmICdupgSki/UVKTH6uSjTLxD9spCgzWvRSgpMPPl/h9HqOIC5GacwL+MCVudfwYsVd/FawwNcmvAYn839BW+2P8DFCY+wtOA9zMu6iLOTHuFox13My7+IadlnBQB7005jUto5zMy6gt7UN8TpuNi4XIJ1aBVGzh9pL/EhdbDRul/a3wLZ+qrKL11tejnX8839ngC/EP7RydX3nAfhpDTIzE+1xUGjXAJ6ApIS+KNAcOhQ5M+jtKFSBUpEJLegiugbThG9fzaigwsQHVwoIBgdVCTVYFwo54JVMDHAO6IB5ogmWPmHyIokdjyccRPgNU1HsnkAaQwBty1AsnUeMhzLUJq4G9MKz2FG2buYWXRJLMJuzHqEl9rvY0PtbXSQG5p7HnNLr+K5xtv4fOcveHD8d7ww8Qscm/gVPtzwGD8c+Xcc6LqDQ51f4bW++3h3+vd4qes+ttZ+hnXln2FnzW2sL/8cnelvocSzFwXOTcixr0aGZRkSddPhiu4RxYs1rAnmkBoYgioQSxt5vxyE+6s2WOzjCYCkxIzQqsDhDAW3in08jQH4HLXC4X7piA7MhS6oBDmxM9DrfRa9CfuwLvcd1Fu2YF3eRewpvinmuJOzXpP53rTsNzE99wQ60w6j0rsDdUnPIsM2T3JA4nU9SDJNRaZ5NpJi+2RxkxI3Gam6GUgzThMA9NASP6pVQNwW3iCUMGYf6xmYHkB+Zy5iArJlLCJZypzxcvYrv3fy/HwbXlJctCN8PwWEPpt8/ow0SWDVSy9Atr9q9jcEgAJ8An56DJcWWJmkkheoDFN9C5J/AkBxgpF2mBVhJGiSQEqMAOEzaiMcOVyPiOHKMTophJy/DAlGYmKcd1wKEv3S4fVLhcsvRfiAKQE5SPTPQiIXIf6ZsNEbkNvhQEWF8S1GPCGcC3IbXCzbYHtAAWw0RKUXoGiD6QrDqrBK3IdzYnulCiw1zUOhYRYqrUvR5d6Jducuqfx6vIcwOfllDKTT0fiSJKItzb2I+RnncaTmK9zp/QP3pj/Gf9v/b/j/Hf0HDndeQWH0MhTrF6Kamk7DKhTFzpOEtsRQEqCVwSdnZLyKFpjuJgTA4Bp4IjuRZ16DXdNv4MD8z1Dr3IMSpscR8OjzZ5iPQv1cFOjmirM0A4Io0yuX9LqlqDQuE/1vu20nuhwH0GjfiUb7Xuwsv4F9Jbfweu3XONn4EC/V38U7rQ9xsuVbnO39Ftdm/ohVhVewq/G6MPnn5nyA6dkX0J91DtMyz2Fm+kX0Jp9Gk/sYKmzbUahfKnNI5pqkR/YI188p1R8zLUpE08vlB2d/pLtw8xvNu7VW+RH8BABHerSKTwNAVnfMwGWWhfYcW13V8vKxS55Xxy3AJ5m5bIE18b8PBNkK84/eB4LKMDMDwWPS4LK0wBRTJWAYGZiH6KAClULGuVdYlUiw2BZbIluENE17png6JpsY7jMgmtVM+1Kk2OZLNZjj2oSZZacws/QyVtd+iOvzv8eNWT/iZO9jLKz6CI15Z9CSdwq9BeextekW9jV/gccv/xuubv8WpxY8wIm59/Hz0X/Dhyt/wdWBn/DWhG9xqO0ujnbcx4m+73Cw5R7WV3yO+cUfSsBTTeLzqHDvkSowk7xBw0x4Y/sRHzUedkrkwhqhpyqEBqKaNC5kTMpgbgjJ0QTBcSMIAlaMGW4V8BOPPLGHciN8XCqiA3IEfGzBTai1rsWUhBexNP1tiYVYlPY2dhd8goGUE9hQfBX9KUdR49qCnuQjmJN3Bs3Upyc+izz7UiTq+4Xa4ohth4NzPs3w1B7ZAndMJ7yxvXDHdGvVX6tkllhCa0QXzzmmjgudAOaZ5CGO23x/0p0yEUlHGFl8uAeVHSoBzoFAzvxGUN3hkOdJeaETjDq0vWImiLqOHm7GyGEmNfMbBEG9tMFy+FiO4gP6ApS4IBkxTKdmgD4AHPfXcIz9azjGyDUC42QhEgVa5hMEeaURgjs4C9HDLEgIyRf5G40RaI4qVvmjVVaIZaxbyNEJ/hlIDs6Byz8dVr8UWMUXMFMkcUNbYXIBSxQXMLhEKkHa4ZtpkSUtsjJEjQ+ugCe0BolhjUijE0zMRBToqbecijLLQtQ51qLJsRX9ya9icsormJ72JlZlX8CFnu/wStt9LMk9L0ToI1VfYH3B21hd8DYu9H+Nd+d+hb7kfSjRcS42H/kEqdg5ogLJiZ4iEZW0v2IGBAnQKgynXIjQ5AHSASY+ogVZhgE0Je5HV8pRVNm2iAyqwDBXwoBKjYtQbl4iLTA3r3yuWD8fZYbFqDAuRZ2YOKwXEnSTfQeaaH7qOoTFGeews+ATvFl/F1sKr2Fv7cfYVX0T+yo/xcezfsCHM3/EgbbPcW3NY6ws+xDTsi5iWu4FsZCfkX4efUmnUec8iCLTChSblsgMUmgvlGPRwZqedbLUKYOZOl9SX0hMHkeJGwEwVQAwQqsAZeEhlZ0CwFC2swQ5tsEjXUNVnnYIdioc3I1ADusJgKOfAEAR+POoP27fUQCorNN9jsgRQTkIo7W6fw4iA3MFAAUE2WbJbJA0GSoNamAKb4Atuh2OmPFwUaqmn4VU8wKkWRch2TKAFOtCZDiWI8+1CXXJL2Jzz4e4tvxn/Lz533F/8d9woP0BeksuoqXoNOrz30Rr/jtYXvcJVlfdxKtTv8GvF/6Oz/f/jIvLvsepRd/i3UXf49rCX3B0/D3saP4Uu+pv4c2e73C8+ztsq72DiXnvoyb1VdQmvYQK73Moce9Etm0FUo1zkBg3E+6YCbBHqCpQF1whFvLh41S4OK2jhO83Wt0YuCzg4kMqvxE2BYLDNQAcFS9fz1kbKTXW4FrkRs/B9MSjmOI5glb7VlSb1mF17rtotm7GBO8+LMl7B/1pR1EXvwMzM99Bf+YbaEk6iFzrYnjZ2sZ1wxXXBWcslR4tMEfWwx7VCEdkM1zRHfAwLzi6E/HR7bBxFMGxRLDSysfRszAgB7G07qJskttfOtlo1V/IaN4QCYBc5liUCzQr2RFUdTD2kmBn0UDPAn8tG1g9b8U4jgCE/KwWHwS/oVZYL9XfiGd4JTdQ8QNZ/fH54QoAw/4YpwHg2L+ECQiSEuP/tKoCQ0fqhRcY8DSrwUiEDONc0AL9KJdofskDpDW+bqQdcZTHjXJAp7lFswr0+qXB5Z8mrjCWcTwpsItRQg7iA3KHeIGy9OCsj5VegVjhq1wQgl+RgJ9bC0X3hNbCG9aA1KhO5Oqmo8A4BxXWpahzbECdfaPk5M7OOI1ZmWdwuvkrfNT/LV5q/Rj9SYdRaV+HJtcOFJpWYVrCccxKfAPtzj2Y6jmM2SkvCzE5l9mrcfMFACmBy4+ahqLYmUgJbxcXaIKgPYRedtVif890N+p+E6N7kaUfQK5xnmh/C42LUGyaL04g+XRUZgscRzBcKPxF5TizBNXG5aJgIQDWWXk2o9G+B12uo1iS/h7ebf8JV7t/wcHqT3Fu4n1sqfoIG4qu4NWm+7i54gf8+NLfsLflFmZlfYCB/EtYmPuBzAl7Et9Gq/sYis1rkBc3F5nU+kYpR+eEMPr61SM+uFbmfjQ5ENqLSN0oc1ObX7a/EaMT5QwC4BMLD1UFKvAL+i8PgY/HpY4AIMFPAaN6PASCsg0WTzxVAQ4uRkgK5laZbsrCD8zRZoJcjnAuWIAYjWDLLTEJ05bIZtijuuCKIUdtChKNs5FqXYAkhvoYZ6M2ayeKE3ajyLsHFanP4cDE6/h65b/j4pRHeHP8t9hYewszyi6jr+QCmvPexvzaD7Cl+Ta21N7Cxxsf4tHp3/H6zG+xv/cutrZ+iVX1n2JL3WdYWHQNE3POYWPVTWyp+RLb629jacl1dGeeQX3yy6jwPo9y9x7kO9Yh27IcifpZ8MZNkmWIJZQAWC4/U4SfIgqHiYV+sgQnyevEECHZktoxZrgGgKwARxAAXfL6EQDJJ9QHlCI/bg6meo+gIGYApYal8IS3i4N1RuxEcSkvs87D7KzjKLQtRofnEAayzmFy+uuocGxAioEt7ni4Yjpgj2oWayv6/Nki6mGPoCU/Fx6NcixhNbBHNMAaViOOPpz/kRQf658t1xj/TAV+Y1KEKhUyWnUQwSPZ+qrqTqo9SX7zgd+f098kCGmEaRAY/UcSHM1aRadRYYapSnCYBnw8/Lyq/PRioS9A+YxOW4I8xQ1wuCxC/J/iMoRnyCGGj4OeUfxAfzFNjYZxpAtZEVVICEiDh1nAo+IRMdyEcBqm0i1mdLykx3nFFZqmqMlwCBDSIisdDv8suLgpFgBkFViIeGl12faqQCTJBKFDtNjhV4n+l/I30QHTFCGqA7m6aaiwLEdj/GY0OreKXfyExJcwK/uUzPtuTvoRz9d9gCLDWnR6dqHduw+ltlUosiwRtUi3ew8qTcsxP+kkpiccR51lvYBSg3kd2kxbUaNfifLYhWgwrpT8C3tgleiAaYrKTbAzrA6e8GbJ+vVG9wj/LzV2MrJ0M5Glm4FcesUZ5qPcuFQCw0sNi1Csmy/cxQoDD70AV6LWtAb1pnWoFyOHraixbEOf5yUcrbuLGz3/wBsND3C6+zu8O+FH7Ki4jn3ln+H+tt/wn2f+gVPT72F+9jXMzbmKhXmXMSfjPUxKOovxCW+iwXEIBdz2xkzWPP4Y3KS5OAdVw8YIR3/l42egVZUYFSipGyVukaLw8C0+fJvfJxYfg+AXL0eqPB/YPXmo5ySPbfBjtxz+QbMN5h81H5MaER2cqapAUiTE/klthqkbDRUQzBClCLfD1JMKCAbmSRUYI3PBEhjIPwtnNkUnnNHj4WSrppsMj346PPppSNDPlFCf4oQtKIjfgvz4bciyb8ec0lPY0PIJOnPewvGOb/Bq+0/Y2nAXEwrfxbTyS9jZdQfbm77AiUnf4Pszv+D0qsdYVfM5NrV8jrWNn+Jozz2cnvgjVpVfx6rqj/Fs4z0cav0a2+ruYnbBVYzPeAcVCQdQ6NqGQudG5FpWIdUwD57YyXBEdsIS1igASFkblRKkAXEZRN0vq8EIv1R53dQ2mACotcEjNIdkjh8oR2TWdlAhTGHlyIiajOmJLyAtciKSojqQEzsFmbETkRTdhdS4HmTG9aOX9laORcgyzRWvyUkpr6DetUuI1AlxE+Ci8iayGRa6vISVwRRWCStvMqy2+VqHKb4fFy/ymKqdIHpl0jDDB4DZiOHvjawA/n5lHMKuQLW/nOsx6EhMTUdyY2sUZQcVHiNHkN+nlypPpG/MBBbpm1FVgFr7O0xI0Xo5BEQFfuQFqrmfqvzYIpMmo/fRYAiAYQKA8vgv4QJ64hD9FGeBEQh6Jlpmgn5PRYk8LlpyhO2w0wVmtBumUQ4xSqBhql6kcl64/TkHzFAV4NgkscbyuUMTBFkFugIKhBfo5vJDbPDzpfWlKapTFiGUxZXDE1IjWSB0gKETTCrVIOQDGmah1LwIldYVqHdsQLfnIKalvoVZWaexKv8D3Jn6K56rfh+pukXoT3gORxtuYVLaYeSa5iMjbhrSYqagyrgO8xPOYKb7JKa5XsM013EsSTiN6baX0WbcgRbDRlTrliMxpBXOoDrZAseHMtynVhLBXGENsAbXSVZEEg0FNAv89Jh+mfmVS0wn7a02otayVkCQ1ATO/coMS1BpXCGfrzWvRb15PZpsO9BofxYL0y7gUMVt7Cz9BH0Jr+HqlMd4s+c+jjbdwrUZj/Djgd/x6ZrH2Fx2AwO5l7Eg+yOszL6OuZmX0Jf0Nlqcx1Bh3iB2Xmx5k5jdEcokMwYVVcJG63r/Ys3Hjx5+VHxkaYoPJXOTym+Q68eKj22udkaqeZ+A36ghAOTgWrW7quUVUqsAntr2CfD5AFADQfkasv+faIVV9aekXuKB55eKEPLHqBjxp1SMIUGZoiqg2zBBkNbrBEFdiM+JpBm2qA44onvErdgVN1F8BRMNs+AxTEUGpWmW5Ui1LkVm/AYkOzaiOvUF5Hn3YWLOCZzv+zsOt36LvsJ3MbX4Era03cK+jjs43HYPH6x/jNtHf8Waxk9xYuE3uL33R3y08DEu9P+A4x3f4YXOB3i25Q7W1X+KeaXXhRLTmvYm+nJPoSLhIPIdG5FNl2vDIiTETYMzuhuW8Bbogyvl52AbTPqPyMVEOcNKMFEB4CiagHIOqCpAnz08gZGvHb82jvPckFLYghoxyb0fvfZnMcV1FJPdh5HFAKroLnii2pGrn4lpKUewvOAMJqY8j/7kYxifcBi1zs3Is8xDsq4PyZylRrbAGFoOczhzSOoF+HTBJSK/M4SUw0wDBL72gUXK4CGkQubkPuDjMkQfVCBtMJVCnP3yPUKLK3L6Asa6EDA2HqOGm9WCQ5vj+egtiuys5G7i+6cBIQ1QCYA++osP+AT8hpswcpjiBPJjAqwkyrFqHG70OUJHYOxfw6QFHs3z1zCpBFkBjpPPqfkgqz+qQ6gNjhmm2WKNdMA80iEO0TEjLHJlapxznBfx4xIlLpPW+LZxSWKS6vSjR6DSBytydAHcgYVwB3H7WwK7FolpE14g4zCZB1whJqgZsZ1IIAhGtiMjuht5umkoNMxFkWkeKqzL0BS/Bd2e5zEz/SQWZF/EjpKP8Hn/L5ic9hLKHVtQbFqJiQn7Md59EEkxU+CN7UOObh6arLsww3MCk1zHMZD8NtZmXsYi7zuY5jyGHssBVMSsRo9tNypiFsIb0gI7k85CapES1Ss2+fGhzWLqychEZoAw+CiNJ3qiBAlV0eDUshGNlq1S4dVY1qLKuFKAr9KgrjREqDavRZVlDaqtG9HneRmbi66jz3sMXd4XMSf9NDYVf4TXW+7g/vzf8Gjr77i/9TEONn4mjP6B3KtYln0D+0vvYkXuh2h3vYRS/TrkxMyQIKOksDZ4uO1lNnEwZ36lWttbAB2tqbStr5CexcwgCREkND/Z9hLwtEpv8GiLDQE7AT9u7pwIGKGBn3aUjpOgpyq9wYpQQJGPPQj1S0DIOEq/FBAqAFTZsUHMyxibKEDAGVeY2MhzOeJTjLASZEtMwjQXI6VSBRrD6mCJaIYlslXmgfFxE+CO65dqkEDo1c9AgnE2kiwLkeZchoLE3chxbUOmaw1SHeswv+IstjV/icnF76Er/wyWcAbb9iUOtN/Fq1Pu4+4LP+HwzK9wdd1j4OP/jvNLH+OF7gdY1fApNtR9iufavsSMsg/QknEW8wo/xoSsC+jOPoXa5BdQ5NyJfPs6pBkXagDYA2t4s2RoxAQVSxXIRYjIxcalaSHqShonFeAItfwQACQNZnS8WiQRAMelShtMv0pTYBVabeswL+F1bEr/BIuSzqJUt1BymktNA8jXz0av6wB2Fd3CnorraI3fgWr7WumScs1zkEnDibiJApbxkc2whtXLMYVXiayNG2sDnV+o+w0qFhAk+dnkU7Xw5uSfqQFhtixCGAnKMQdT4Hzuz2J9Ndoh/L7RdH/WIjB9C46RrAYZgznSLFWiAjFFg+HX8WM5w5QpgpoJKpWI6IR9ChGJ05T/VpsB/jUCY/4ShlF/CcWYvyoADHgmSoHfU77WWLW/rARDh8VKFRgz3AjLmHgYRtsRNcIkLjFila/Z5NMxOm6kA/EBaUgMzkH8OLpCsyVmC5yO+MBsuLgICSqU5Qc3wO6QErhCqBEuUp6AIRXwhtaIA3RWTA/SIjuRzkS4uCmy+GD1V2ici0rbSrR79qI/9WXMTHsbK/Ou4lTzd7jS/QhT046hybUfNbatqDJvQmbMPHhjxkviWbVtE2otW9Eb/yImuo6i07kPs5KOosm0HjWG1SiKXQR3aDvSwnuRHj4eCSFtcIc2IyVyPFKY/RDCKMw2yXcwszIMaxYLfEY9ZsVNUYsO4zJUmFaiwbwZTdZtchosm1BjXo8qE4OXVqFCbPDXoNqyFnX2rejyvIDpaW+hwk5N83NYlHUOe6tv4lDNp3in/T6+X/cbPpz3NdYWf4y5WR9gduZlrMr7BAszrqLb/QZqGeITNRVpkT1IDmuHh1kmwTVCdibdhdtePSs/LjzGZolXX/SYNESOptxNGRuotjdhkOIiLYtUd04BO874+DnV9mrAJ8clXDSRcIltkVbd8WufqAR9xweGBD/Rg47h17MqVJtP2X6OVWAoiWmSoMYMjSdBkPph6kvVbDCGBFyqEEIrNUumBqHGOGN64IrthSt2ImwxXbDEtMIRNx6J5jlIcyxHhmMVsh0bkGAbQLJjKbryaBb6BWYUv4+O3JPoL3kP+7u+xIG222Io8MWBR/jouZ/x8uR7+LdT/44La7/D0pqbmFJ6CavrP8LlOb9hRdUXaMx8B5Ny30d/9ntoSHkN5QkHUSgAuAnpxsVIiJsOByvAiCaRskmSWmCh/DysACUhbkyy4gMyH4SbYG0JMlbjAbIK5GsnmcMMXPfPkTaUcQN5cVMxK+klrE29ikUJ5zDZ/RLy47igm4k6x2q0OrZhbvKr2Fd2CzPTjyLHMBfp+ilIiZuELMM0ZHB8EMXQqi7RG1vY/jL2knSkgDzoggthCKaRbak8R+WHIaQEcYzwpLUZnX5IZqdrDUF9HPmNiWKAKgCo2d6zEhR3Z83Xz1fpqaMAkaanlMIpMwRFhCbY8XArPGY4q0KTxgdkO6zmgz51iA8MRw4z/O1f/P9CN5jIQQDkIQD6tsHjniI9Rm2AlVGCosXEjbIqVcg4F0zj4sUuP3SYASEMVR/JOaBFbLIMY+Jh80uC0z9V2mDbWOaD0B1GWWRZ6RMYkCsVoLjCBJMDWCRKEB5a4jMAic7PGVGUwfUjM7oPRYbZao5mXYoS8wLUONagw7sP/amvSAW4pfg63mr8Bu93f4/t5R+jxfGcLBbq7TvhjZ6A1Nh+THC+iJmJJzHNcwKT3a+i23kQFaZlMrNLZfRhRBdcoa1w0BYqWMVfcltK26iCuJlIo919RAcc9AgMZeBNg+TFJkV1S8g5h8/c9hbo50t1V2taj3rLZjRbd6CRIMhlh2UzqkyrUW1eJRK+KusGlFpXodq2HTPS38ac9FOYmvQa1he/h+cbbuHUxHu4Oft7vDfpGxxu/lIWHsvyP8S64pvoT3odVaaNyI2ZjYyoSUiJ6EQiXWxobc9tb3AFbEFlCvz8aW+Vo7k2s+3l0iMNEaNJeRkCwD+1viNdCCU4jXQOVoABI5jYpapAxdtS3C3aGXFTGR2Si3B/ettpQnet9R0CPq169FWCmhheHeUMIiAoOlEfVzBRAFGFazMvN13MEyIDmTVBwvSQaiSGOS0RVIzUCUfQGcOZYCes1KtGtYiCxBLdCpdhMnLiKZVbhQz7SiRY5yLdsRo9eSdwvPtHbKq+g7ack+gtOocdXTdxpPMuXum5j7OzH+C7M7/h3Y3f4dVZ9/D5zh+wdfwtTCq8iKVVH+L9+T9hWe1N1GecRH/+RUzKuYgS72GUJj2L8oRdyLXTIWYZEnRTEB8zHpbwZhhDaxAXpLJ0o3z2WJIZorXAYo6gLLKkfSQICkWEAOiS14g6Yt8m2BSkDHsbbRvR69yPSc4j6LEfQKNtE5Ije1Bimo+uhC3octF89zlhRBTQvcg8EznGWUiJ7UVSbDe80R1wRbZK66sPYeVHqk6GlvZGa/4cieuMYqUXmAs9t/JBhUKFYe4JT3RAJmL5uwnI+zMAavkfY0Ypfz9ZhMhShIfLDvWYqhCCI0GSIMjDalG1zD4ZnHqs5oH/BILaTJARmgKA4cNi/ggTH0Dy/1Sry0NAZNUXNixOAI/KEJKjuR2mfdaTFvl0iwkaFoeAZ2LhT1NVDQTjaJ01Oh76UU6Yx3jhZFh6YDYsY5Nh8kuBhV6B/hmwB2TDzpkfN760zNe4f5z/JYoLND0AW5EZPQG5Woh4AZUUxvmotK9AlX0l6uLXo8W9Gz3JxzAz/TR2ln+GbaU38VbzAxxpuItW97Oosm5Bk30X8vWLkBM3gBmut7A59RZWpX6MHtcLqDKvRYlxMbLipiM5ukdtywx9SNX1SWCPIYhBPmWiBU4Ia0NaZB8SIzrh4lIhvA3e8C5pe9NiJiI7dhry42aiQD9XtsCl+sUoNy5HtXGNVH8ChPZtaLXtkuqv2rIGdbYNKLGsRDEDnSxbsST3El6qv4eZyW9gXsopfDjvB3y3+Q/cmvcTzk96gP31t7Gk4CPsb7qDmanHkR01A1lMoYvsQooEcTfJyICbXra9tLanrT0T2nT03/PLFufmKAE/Vn4pWvWnASBtlga3vtrMT6o/dWSArVWD0uZqYnXF4Oc2zyVh3rR3F6Y/K0bJvHDDfwR93dQ2U6IPRxP8lBD+z0CogSDJ02yPn1CMSEusgWB4QCaiSJORxYgGgrIYof8cvQRppVUtebXWKLbETTBTfRFNAGyBPbYHCaYZSLMtQbJ1AbzWOWKW0JP1FrbW3MGaii/RnvcOmnLfxrzaSzjecw/Hu7/G21Me4Lcrf+Dhu3/Hlc0/4tCkz/HKlLvYP+kLLKm7jlcn3sPauk8xPvciFpd/jIm576Iw8VkUevegyL1dEu7SzYvg1U2VZY0lvAmGEIYIlSI2qAhxQSWICSgUQFP+gNTO+lxS6Iqi5eQKANIoQAFgxLh0sRajqYL4VQZWIUvySabKe7OOCzfLJhQbFyI1qle6lXb3NtRY16LETDXTNCTF9iI1rg/eqFakxPQiKaoTnqhmmILLYImohi6U31eqgF90QLYccfPxy0BsUC6ihf/nqwCZYJeDaM4CxRUmX4H5GC/GjnYOVoBjRllV8BE5gbS/ZwehmZ+qTbHKASbwq9mhTQLSR0olqAjRrAjV/FDNDQfNEp4AwRHDjCRL/+1fAp+J/oMAx21v4F8jEPQ0t71qGcJqL1I0wDRHVVxAtsW+0HSfS0zAM8wQ1glFJlCL0AwfwSB1MyKH0zzVDuMYL8xjk+AMIB8wVSNEZyl7fL9MWP20oHQapGrbX87/vOII3YJkAmDMROTpZqDAMFvAr8SyBJW2Vah1bECLZxdavfvQl3IcMzJOY0PpR2IPdbHrW+yvvYGJyS+jz/MaOuMPo8P9PGptOzHd+Sbme97F7MR30OU6gELDYmTFzhAQS4zsRHxoo2TWstVNCO+Eg0JzKiVoOxRcA29YOxKjOmQDzCqQ17SoSciInoysmKkSel6sXyCpbwTWUuMSVBhXoMZMx+otqDNvRpV5PcrNy1FlXYMq63qUW1ejTMBwD1bnXcNrtd9gc94V7Ki4ivcmP8T1OY9wd9WPuDztIV5ovovnau9jfs4byIuZheyoKciOnIjUcEVzSQhvgpdxk5S40cWGc7+AIgkmYj5HzFhFdo70GZqOppmpkrsNGR6Q86c2vaQt/Gnup838/MnZGiStatIl7SjbIt6pFUeNnw8epza/BDqpBDW7JyWHIiVCBQGpo1xBeDgHlNbYR5gWACRFhnxBLkhooKAWIxEBbIVJlOZmmLK5Mug0xQjJ0paoRnEqtsUQBFtENsfApSTzPJHM0TIr18X4zWcxOe885pZ8iN78c+jIP4PuogvY13ELJyd9g1d7H+Dsiq/xzQe/4qer/4av3/wNRybcwsnZ3+HK/J/x3vTv8Wz7Payt/QydORcwIf9dVKQcQZ57B3Jdm5FlX4UU07whAIxgBVgrXEBWgQS/SE0RoqrAFK0apkuKUkgMVoAiJaPShgCYIWmFrLZ0AYUwB5fJ3Nob2S5u5RkxjJMdQIlxgbxn3aFtqLWuQ71jI2qdG1FoWgBvdCfcka1i8eaKaEZ8eCM8kU1wcPMrWSYFiCb4+WfJbC+WYUcy4+PMT8VcyvPCA2R6HT+foc0AlRKEv0M/prox74NAyAyQEdwCM/LSl/+hAtElEpPkb6a/8b012okxI+3y9SOH0xXGNyvU2mKtKhR3GFGMKIkc1SECjiMMf/uXUf8a9gdb3THa5pdyOD+t9fV7Klxa37DhtMQiADInRJmn+kkrTHUInWK0DBFWks/ECggGCyAaEEon6ZE26Me4oR/thmG0F6axSTCOTYJZojLTJCLTFkCr/CEApATOHVKBhLB6ZX1PA1QSnwX85qHINB/l1lWocm5ALd1fEg6gPfF59KQel4jHFUUfYmvJp7jU+Rjvdn+NBRmnMCvjEmakvYNG5z7USPW1H822Z9Fqfw4N9h1iYMAtri2kTtQdxqByeEM7UcRkuKg+eELa5G5KG3djQAnswQ3wRnTCpoV8swrM0k1HciS3wP0oNgwIAbolfoskhtF7j9Veg3WLtMD11s0y86uwrEGFdTUqrGtQKtXfRlQ7dmNa2hvYV/IlTjU9woaSS9hRcg1X5zzCR8seYXfpHTxXdx8DOe+gMG4hCuNmIStykswpkxlYHtYo0j3GWSobL/r7qbkfj8E/D9FjSEpVJge+ljdCzEtZ9SmLK0V69lFehja+gwsPVnzC2ncKq99vxJOs/aHj83Hj4SKDXm9iga5tf33zQKUHVZrQQQDUQNBXDaqKUC1G2Ar7KkGZCfopFxlVBeYiSjNUpWxOcQTLNSMFaohrxVbLRnfp2E7E6yfBa5oBL91jbAuR6VqNkoQ96Mo+iQl55zCp8D10F5zHpNJLGKj+CG/N/BoXZj/G27O/xedv/4DLW7/D3z/5T/z0zt+xv+c2Nrd8iTPTH+Hs9MfY2nQbE/Muoa/gIpoy30Kedzuy4zcgw74CqZYFSDDMRHxsLywRLbK40YdUSpQkZ5mMvlScQIJ72uCNgJpYBYAKBAmIfL2UvViyyqrWUucsISp3hLnE8eENcIbXIzt2CirNS1BqXgJXaDty4qajxrZBLOTqnFuQHNMrm19nZCNcUU1wRzXCxuTDsGpYmUJHqRtfX79MxARkQRfExwS8PE3/my3GuOooMCYAcg5IPTCt0KQ7GOuB3xhGYjIOk5WgVUwQCIB8v4giRMv7YHvMGaCAvrTOVm1rzLkfA5E4M1QmCYPLE25+ta3y8OGkwOhlmTJmlPlv/zL2r+ECgCP/EqqBXgT8nub2lyBIn0CVEywZIRoHUCRzT7MdjoK/yORi5bAS9OPXaSAY9IxeAJDcwLgxLhjGeKEf40HcaDdiR7uhH5sAs7TCabD5Z8MRyEB0aoLZ/lL5USYAmMwQdFphxU5Erm6GAkDzAqmWqp2bUe/aidbEA+hIfgET01/HzJyzWJB3CUvy3sfJpq/xaf/3mJF8AtMyTmFF8fuodmxDgWUZCk3LUG5dhzrrDtTbtqHOth2p0f2whFRKaDczahMjuqWySo/sgze0VaXB+RdCF1AMa1A1EiN64aWNfDhD01uQEt2LCucCIVMX0flZx7MA+Tpu20iJYWbJVjTZOAPchmrLelRZ1qHGtg4VttWosKxHf+Ib6PK+jDbXC9hedAMXO38RBcjW0it4sP4PfLT4B+wqvoXFOe+i3rlJ7uQFsTOQHTkJqeGdSGKIeUgTvCGK8iKtb0CJZm0/BIBRkt0xBICs/Fjxia+f1v76qj/V/qrqb7Dy89kU8ZCEK495l+ZRbZlqzXxvZh713/k831S1py1ENFH84MeUSWkgONQOawsSXyusgaC0wppiJJQGCqwC/XNUJUh7fZ9kLtRXCVaLmwyXI46YbgFAGid4TNOQYJ6NFPsCZMWvE6OEaYWXMCH/HLoLTqMj/7QoRPpK3sOKxuu4NO8nXJj7CDcPP8RbS7/FuUWP8fe3/ydOLHyI1Y2fYHH9R3h/7mOcmfEjtjTcwrQipQjJ9+5Glms90u0rkGZZiATDDMTHToA1kqHi9NKrkUVIbGAxoihNlEo2DyHj1M/KGwIBkNZYrP4UDUZV0zRSjRyXCaN/JQwBZaLJpTKDsQ3WkCrYQqvlkEPbbFsvbuokRmfFTkWhYT7KzCtQbl6FXP1sOCPr4YysQyIddsj3CymDgcBKnm4Q/z3ad+UJ3UVme/6c8eVCJ21vtgJHrQqkFpg8RnW4uOKN0CthSP5jPRg3Jl62wOIAo4GfHM3+nsDH6EuJv9S8EAmAamPMz9MeTD2WuaBvOTIIfmoBopYg3ASb/vYv/k9F/jFaAFAtPlj1UfER9DRzgqPEHkvaY61N9hkkBD7DdjgK4wiKAn5x8HsmFuO4LNFaYYJfsHYitSowbrQLcWPciBnjQvRoFwxjk2QZQgB0am4w8TQ/CCYHsBQJoQTANmTGcE4xUS0XDLNQYl6CKscm1Ll3oNGzV+RnPamvoz/zBGbknMbU9FOYm30W73Tcw5kJt9Ge8AKmZ5zBpKQ30Rj/LKrjN6PMvgol3M7aCIBbRSrGlpeZH7xjuiNbkBjdKUuQ+NAmGKltDOAvX81UPGGsSvvF3YVbXwanc9icr5+OYsM8ZMRMRmbMVGTGTBYJnBCiTUvRbNuGVvtutDp2ocm2HdWWjaixserbjK74l7A19zamJJ1AS/wL2FN2E2vzrmB68luS8vbbgX/gxfo7WJNzFbXWLSgxLEChbhZyYgjSvUgJ70RCaJNGeakTW3up/qT1zZc0Nm58Ffgpa3sBQJG6JQrZ2WdsqrS9bH09AohDPL8ngO+fQW8Q/PhYO4OVIAfX2ptam/X5ZoZDDiC+7bCqANVc0NcK+w7VEJqBglgqqWwMBYKKJyjUGJJun9AMxwSTH1imUstopSURjo2yEOFG2B47HnZdD9Kc81GdswvZzg2oTz6C9szXMaHoNNoK3kR99pvoLDiP/vKLWNP0CU5MfYjT0x/h/R3f4ItXf8ZLfQ/wyZrf8PWeP/Da9K8xpfQaTsx5iC9W/obXJn6DueWXUZ7yEvK9ezQAXCXONEnmWcJRtEd3yvdEAKQmmDNAAqCO7jfBhYr+o7XByjqKYwZ1OAPka8LKKmpMNnJNU5Fu7ZP3K9vX+LAG2EOr4AlvQVJkp8zSy3Tz0WLdJKMa0YgbZqPcuhR9SftRb94gDAfGOzjDG2HiQimY2vdS6Al4frlwhFUjPqJOYk0NYnzAFpimBzQ7TZMZIY84wMjHyQKAkWzpOR/2T0ZwUCbCQwoR7J8iS5HggCSxvWJF65sn+0BNgaAFY4ebxRSBYOkLTPdtgMeM9FFo1Nb4Sdt89bERY4RobfjbvwRoADhCKDDhGuFZOURzCcKZoACe1vqy8iMZeiwPHz8dgyBZgujg/0wcxrICHKZD4DM6hI4wInC4HkEMVRrlQNyoeMSMciJqlBORo+MRNdoNHQHQLwM22mSJK4xyf+EM0BlcikSqP6I6kRHdi2xdP3L104S4WWZbiTrPNjQk7BQQbE98ARPST2BC2glMTH8Ls/NPYXn+JVzr/x4vdnyCJu/z4qPXl/QG2l2H0Ri/C7XutcjXL5DZX5lxFTLjZkiQkS2EodWlWmvL7NZiGIPKJLiH7YSBpgFBFXCGNMIT1obUqD4JT0+K7Iab6XBh7ciMniI8weTIbvl8dgyNGxag1LAYNaa1aDQzDH0XGq07hLLS6HgWzfHPY3riaTxbdActrkNodh3Ciqz30ZX4Cmaln8KFKQ9xb+2/YUfxDSxIP4dyEwF8PgriZiAzeqIkuiUyuCmUMrcGOGjcQJ0vDTb91RtWJbn5XF7SJMCIy44In729+P35zE6fVHt4EMjFhUZ18c37CHi+Yfwg4Gnnn9vgJ49UgGyZ5Y3uW54MtcE++3duNf8EgL52mH/o/lSH0C9PqUaoFlEtsAJABYLMGFF64SitCpSFCDeZUgU2wMgktZhOxOsYvTkNKZaFKPRskxa1NGE3qpIOoi3/GBpyX0VN1mtozD+J3pILWNtwAycmP8Tb0x/jyMS7+OH8H7h77Fe8Oe8bnJn/CBcW/YCXp3yN12fdx/7eL+VrV9R+hMq0V1CYtA9Z7o1Is68UXTKrTpeuH47oLlgjm2EK43uwEjq+7wKLETkuW3JCqPCQxDhZIKg5oAJBVtn0BFQUGG6AnRF1yNBR/sgzSboSshY4u2bCYVbMZJTpFqHWuAppURNgD66VjqfINIBu1y6syriI2SmvIE+3AN6obmmhKWsz0N3FLweR41IQ558FW3AlLCHlApCc/ZGDqKhKTKzzPSY3MQmRfqmI8meFnoqwgAxEBObCaZuOhITFCA8sQJBfMgLHJWMcid40Ph3t+/mUUkQdX5urncHWVwM9VncaFUZlhajjC1AiCPIqABj8VNQfND5gBTiaeuC/hgsNZpSPD8h531MRIEiO+WskxnBb/JQCPm58WfWx2gsZbkDwcAP8n9EhYJgegcMMCHhGj8DhRoSMNCNshBXhI+0IG2lD6Eg+diB2TAL0Y5MVAEpcJq3x6QJDY1RyAiuRoGl+06K6ZXCbHTcNOfqZKDYvlhlgTfxW1Ht2oyP5RXSlvozetNcwNfsM5hefx7L893B10vd4ufsj1LueRU/SK5iY+AYaHXtRa9+CfMNiZOsGkCkuzXORLsHV7SIgZ0whk7pU6lsx9OSVaeCn2uNq2IJrBSw9EW1CJ/CGt8kbLElOlwAgyaZZMVOkAizUDaBANw/lRkZgrkW1eT0qLetRw3mgg9/fa1iRc03kb83uw6iLfx4bCplFexYz007i5bbbuDL/R2wpvYEZaSelTSk1zUceFS2UuUW0CwBS6uYKqUN8aA0sAWXi7szNrwot1wCQlkRS/REA1eZXlh8EQJn/aTpNKjVE/eFBZECKfBygzfyG2t8/g98Q0KnqkO3vPwOgqgI1vzdfBTgYfDOUfzG4ENFycX0V4CA5Wpv9qVmgNgfkrEzAj1UIuYGsAItFEWIIrxd+IEN6dGGV4iPIjBF7DAOWpiPZOhdFrk1oTj6C2gQahD6LEtJVmCuccQDlWS+gIf8tNOa/gw3t13Fswn3s77yHl6Z/jW/f/ju+OPgrPt79I86v+hbb229jQ+uXWNnwCbZ33sLbk7/DuvrrKEs7juKUA8j1bkN6/CqkOhYjgdGS+n4ha0vyXXijOETrgsrF1ooVIHNCJDxdTFITxfmFr93YEQQI5Z7M14YOOlGcqXOEE9YlGmAyDMrMq5EQ0SF2bOxWOLNOCqcpRhecIfWyrdUHFck8uyBqoQgCXm39CXXW55AeO1UiH6L9aWVFEMtU1dzYFOip8AjMlWwchtsTBJWZLa3uleuzcvv2CgiG+SUhxC8ZEYFZiA4uhs3QB6t+AqJCyhFK+y+/VAlKJwCq5Q5ZAk5pg4XATPDijE+uFowdZZM5nzqaIkQ7QoHRHg9Vg1SEkBCtVwBI04NR/xqOUcIFVMDnmwsqLqACQILiqKeoCCHVxYiQESaEjGCLa0DQMAMCh+kV+AkYGhE03CRgxxM83ILgERaEaB+HjbQjZrRXKkAzYzP9MmH2yxYlCEnQ9oBiuEIqZQucGMYYzA6kRfciM3Yy8gxzxGygyLwY1fGb0OR9Fp3JR9GTdhzjU1/BxKy3MT75dazKex9fzPgFXy7+Du3e51Hv2od21xE0WHehwbZL7mysAAl+3P5mxEyRXF+CnzmYjs8ViPMvRpw/5Tz8JRfDRhlZSJ28ufh15FjZg+vhDe9AfFijvLE8oa3SHrvDWiUsnYRT5oDwWqRbJJ6DJD2zgiszrUKVZSvqbPswPuEtrMn7HBc7H2Fr6TV0p76AySnvYHnmJWwquowD1Z/izNTvsK/uc0xPewfVtg3CM8wS1UmPjApE5xvaILGWzuAamf2pYCO19SXvT4WX0+iUvD8VZzlIfdGs7hUA+hxdlJ9fOGc2BEAJolY2RQKCTyw+/rny880F+SYefF4DRNUaq9ZNRT7+UyvMFniMAsOhOaCaAXJ2RNK05MlKrqwCQJ+dvgCgZqRKowS2lH0VuxEf2yfcQB1ngawAw2phZspcVIf4BjrjJiHRNICO5CPoSz8hXL1M90pkezeiMH03SjMPoSrnVXQXn8XRyfewsfVzbG7+HKdXPcStF3/CsakP8Mb8b3B53WO8OPU+VjV9iiW113G8/z72tN3G+PwLUkWWpR9CftJ25HjXI9WxFF7zHNlCEwDtNHSVNrha2mCxyA8uRbR/gQaAPj5ggrYJ5uum3JR5Y2ALag4qhSO4UYw7EsI60Jf0PCqdG+AO7USZaaGkHXLJZw+thy6gTPh71jAuXvKgC8pDZuQkNBq2otVyEEX6ZUiK7IIzrF7mf+EEsbGJCKfrjKT6JctNlWMWzhlZKET50c1GKVjk+NHXMUXaYInBFHOLNIQGZCA6pAjRISWIDCpAmH+WPB80LlEtebSRCUPQVRKc4vwJ2AkYWhDs7/2TK7RyhNHOkzQYzv9EKheH0SMIgvq//UvIU9F/BLOi+2uEyOAIcgQ931yQZxQfS1UYLhVgIKkxIywIH2lFyHAzgoebEDjchIDhRgSwChxmEPALGm6WE8jrCIucUKkC7QgZYUfEKDUDNIxNgW5sKgx+mbIBpgLEwblFULlUgElSYXVJBZhvnI0C0wIUmhbKKbevRr1nJ5oTDoiFT1Pi82hPeQmtiUewLOcS3mq5j/tLf8LMvFdR53gOdfbdqOLiwbwGadGTkRc3gMyYmUiL7kc68xnoyRZaB0dIG1yRnfDEdCDaj9urXOi4+aUBQii1v9UyW+Fz0g6HNsAeXCfzQodUX81SEaZE9iAregaK9ItRrF+KfN08lOiXoMSwFEUG0mNWotyyQTJ66dyyKPsmzrb+iBNN32Jyxgm0MqGu6EMsz30PL7Tewperf8O6kmuYmnoadY5tyNPPQGbMJKRGjUdiRKuK7wxvFu6fLbBCqj+l82WsZRZiSE3QWuBobuNYAUrQ0VDSm8/YVIGftvggIEkL7FN9cDM3tPj4s2fbP1V7WsX3z88PAuMT856hVlir+nzLEd+2WOMEinnC4BaYV+UYw/kYM3WHQpWyhA8o2uDwBuhCq5WJakilbIMZsMQK0BLZDms0rfS7kWiYg87klzAx7QRKPduQ4VqJTM8a5KZsQ3HmQVRkvYx1bZ/h2fH3santS2xrv41nJ9zGxU3f4bVZ3+LVmd/gxLxvsH/CPezpuYUF1R/h1MyHONRzF/2ll9CUdwKl6c+jKHUvsr2bkOJcggTzXLj1U0SpYotsE0WItMFSBbINpuIiXwCQFBf+nGz9VT6GCkzilc+RluIOaxD1kjuUBr51okkv0M9DVswMlBuWyg2brtPkt5Lvypkgl38GLstIQwuqhDuEFSK7mD55L1toMkHqi38adOT0+aUjNiBLQJCPY/yyoQvIl4CwuIAiqVgJgjRo5dKDPMGoAN6UMuV3xeUHq8DIoDyEBWQrpx+20FIFpiBgrFcWYYoaRZssvmdUFrCqBM0Y5QNEqQhV9TeoCZaNr0EzTfVxAPUYPVyHsT4ADH8m5g9SXKTNHawAVTXoA0B12AJHCAD6sQIcbkbIcAsChxkRoB0CHU+AXFnx2RA0woogVoAjbAgeYUXoKDvCRzkROtIhAGgaR/BLRtSYJMSOTRUjBAKgZIKE0AGmGWnR3cjRTUaObgbyDQPIocmoYa5ETZbZ16DatQVljvUoi9+AGvd21Hn3ot69BwuzL2Jl1vv4aM5DPNv+PspM21BmWYW0mKkCeG5GXUqV1oucuNkoNM4TWosztB0VnhXIty6AJ7odsf6FUgnSWkioBKysgqpUa0xb/MByOAiKQdWwcO4WUgu3VK09SIuaiIyoiehI3owy03LJ4M2n1ZZ+CfJ081HA+SO5gNbN0vY2eY9ic/k17Cln9u9ZdCccx/KcS1iZdxkXZ3yLz1b8jiV5VzAl9SSamC+hm6VsjaJ75S6dGMHc4kbJ9jBpm18BQL8cRGvtL4GP1Z9vBsgKkEFGqvVVAOgzPFDVn6oC6eKiANFnYqnmgU8C4BAQ/tMM8P+ix2jtswCjqgL/64XIk3QY3/ZX8eB4ldmfzzRBKkCaBjwxA3wyWlM0wiUCgL6MWkN4LYwRDbBEkQ/YCXN0J9KM89Gd+iImZb6BMs825LjXIzNhHQrT96I85wW0l76JHV2fY3PLHezquIftHfewuf1LvL3ya3y272e8M/cbnF3yEJs77mBd8xfY1PQFDvV+hcM9t7Gs9mMBwPKswyhNP4DshM1IiV+MRPNceAzT4IztEVt/KkLM4XUCgOQDcg4oKgtWVvzZnlCFkGAuYen012Oy3thUlBvmo8O2GYUxs5EY0YU601r0OQ+g2rgOSeHjZXyTSDs5Rj7EzJFsGkdwg7SxPOx4YvzY9RTAE9YEd1i9LNQIgHHMHfFLQxTHDWy5x6glGZcvbIlJE4vxy0UETXUpTZRQK5KlqQQhQTpPQJA3rYjAHIT6ZyBIeJyKxkRlDx/zd8uRhmQjy/uNsj8FeL4WmEsQGigo8vMTgUiD2mETRo9idKZmpqBZ4o+lNyD9ABmMPuYvERj5r0NgR6Dze5rzPtX6jn0qUgxSufgYRX0wFyJS5Zml2vMdgp/fMBP8CYAEvhE2hLDaG2kXwAsb5ZAKkAAYPioe4aNd0I1JQhwjFEcnIGZsKkx+2bIEcQWXK/PT8Cbh/5VZFiGXnnoGnlnI1s1GITlMtlUodaxGsWMlSpxrUOHahCLnGtR5dmNxziW8UPM5/mPnf+D13jvIjFuMLP1sJEdPEE2jkwuDyE4kRfYiO2aaGJUmkEQc0Yt59a+h2rMB9uAWGALLJPScLbAhsBQ6tsVS/RUNmqKylaBJKltkVxj5d2yD22QWmB45CQX6OSg2LERerJoDFsQtRJ1zAyptq5FPorR1LSrt21Hr2odlORexuegapqadQJv3BczNPI0tZdfx+aqf8MFiRmB+hKnpJ9Gd8DIKjPORo5smo4G0mD54wlthC66S9DoTSdsa8ZmqD7a/UWO0BQhlb2NSxZuNM0AVa6kiLYecnIfAz+fkHEJPulEJSs7GPzxfXqsPAKW95XLkn2eBQxWgTzEi/93gAkS1wb4rlyRDyxCfTG4IAIcs9LkM4BKEpFpa6PsS5VQLPLgJFk4gnWJKZP5noq0TdcKknITXwRjBVrgZVpJ/9VOQ71iNcvdWscxKd65ApncDCjL2oir/ZTSXncDkinexvP5TrG++jW2dX+HZngd4Z+m3+P3Gf+Drt37BR+t/xGtzvsWurrvY2v4FtrR9gX1dtzC57D00F76NhrxXUZL+LLISNiLVuRTJ1gEkGGfAGdcns0pWgMawWklXs0bUIUYAkNUXdc55Qjam6YFQg7i5H5MGo79qP0kyTopsFxBk+2sPrRVTjPGO/Wgwr0WxbgFcIc0ym86NmYaimLnIj54Lc0AlomW5kSU3Eraq5OzFsLoblylxsOYgziIV8HEJEkFajjxOlfdOlF+a8ABJw6EahcFOPCRIi0ROk8HR6Ya2Zpz3BVLnTeNbOVoolmi8uTVW0aB8P3ATTMKzAjtFdB7Nja8WkDTCR3yWWZ9mlqAdkqTVLFDZ448lEFIJMvJfQ/8YbHX/wraX1V+4qD0IgmPpFShZwTRHiMJoMUiIgh8VIMP0svTwf8YHgkaMG2aEH6tADQAVCDoQNtKJiNEuRNCye7QLoSPjETrKhajRXsSOpeGmV7JnTQE54gbjDCqDmxZYEc1SgqdHT0S2bjpy9LORb5yHPDEdXYAC0yKU2Fej0LYMxY4VqHZvQ6VrK+o8+7Ag512cbn+Ah8t+x6qqt+CMmICE6D64I9thD2+Ene01DUKjJyEzepo4t3ALRi5gjm4+MmJnwhnWJPM+0mIoKjcElstdOIpqCqkMldaSyxBTYIVEZCoQbIE7tEXegKwE1SZ4hswCGY5eELcALfHbUW5bjQIGu9vWoNKxCbWOPViZe0lAsMK+D82ew5iZdhqbyj7C1xt+wnuLvhaS9+LcK5iadhIl5qXINw4g1zADyVHj4aRuWbKLS2Gk2ws5WyJ7y5K7uS28TICPnmy+BYgypyT9hUHlmlmltMBP5HjwiPtzEiyRdCvJEe7fkxthaXN9lR6v8tgHhEO0GR8XcKji8wHfk58b2gSrWaDSv/p0wSpEyacPZiXIVlgpQsL8SRj2zQBVpCa1wQoAi6FjiFV0h7TD+rBKWYZwHqiS5Tola5g5w4kMUbctQIpzOTK8m1CQvg81Ba+gpeIdTKm9iIUNn2Bp002sbbuN7ePv4nDffdw5+Td8f/k3fLLhF3y86Sccm/YAL065jwN9X2F90w1MqbyICRXnUJ//KvLTdiMzcT3S41ciyTIAr3EG4nWkwnQLNYd8QAHA8CZpgXlochrtr+Ilg8ekyByQrwFnfrQ8MweVyYzQHliLVutG2fJyDk1teK1xLXoce1BnXo+MyCko0S1AUewAUsMnynuVJGZZWFByN5bRpV4BNs74GHIV558NW0gVIqlIYRj72CT5PL8uxj8Vsf50fFYbaIIfr3HB1Asz1Y82+AxrykcsiemB+UJP4giDjjAyyhiXpI0yNCoTEwH9M5UjtjAGSHkZUnkocLMICIoaRKpCs3ADfRQZfo5fO8QFZDaIMkcVABzx/xAAwzHyX0OHZn7CCSQVhhw/tscEP25/NfoLHz8dIxtgUl/8n9Fj7DM6QdVxw41SAfoNG6oCg0Zw7seqzyVtL08IlQMjHYgc5UEM7xxjEhA1Nhmx/ukw+efARpPU4CokR7QjJbILqVE9yNErg1Hm7Rabl6DEwsppqdj2lDnWoty1FrUJ21Hp2oYGz34BiDeb7+Oz6Y8xIXMXbGG9cEd1wxXVLglujA1kJZgZOxV5cbNRYliE1KgJMrcjdSApqkckbmx33bQBCqlBrH+R3CVZ4rNNiPbLlWxgfk5Vg2VimOoMaRBiNOV0XIYQWPlvZsUQaBmItBAlTI8zLEGJeQ0qbJtR7tiEaamvYm/5J+hOOILK+D0Yn/wKZmScwcayj/Dxgsf4avOv2FFzE8sLrqEv6SjK7WtR7liJzLgpwu9yhNZJZvFg9UcSrd+QKWUcVQWD9BeGHREAWfmpKpAAF8E7sQaAkumrxVlKsLmE7qg3KP9YBsNr5DyxGPEtRKQS/LNETpFbh4DvSVK1mvdo1Z8E4ih5l1KC+FxitErQB4ZP/PHQM1DcYegXKGRorQIkCEoLXCxVIBchMSElGgBWw8ycYZ6YFljjOuE2TUaCdQ4SbPOREr8Kmd5NqC06grLco2gsPYlJtRfRV/UuZtZfwbK2m1jVdgvP9tzFZ8d/wU9X/47rm3/Cq7PZBt/Fa7Mf4PUZX2Nz+y0sa/4EveVnUZ5zGHmpu5CVuF5mgIlPAKAjmpvgNpgjmmHQ+IA6cVmh9CxPAYzQYTKkAubrwgxhS1CVpK+RBmMOqEK7dRP6bHsxM/5lzHO/hQm2g+iPP4Le+OeQHzsXLZYtaDZvgTd4vLyXWXEpAOR7IlmAjgsPVnzkiVJP7oloFYt78vqCR7sQNjYBoWMSETE2UYBSOIi88RC8xqWL/I3fq48PKBQdtsFB+VKlSwU71iNLD6Xm4QJLLa+kgpdqXgEyWQMK0IYqO1GAyFFUGEWKpjTQJtxA1SqbMWaUMlvlBliFJBkwhqFIw/+fkD9G/GsoBs8TICiUl7+SBhMthGfF/1NUmLH8WKgwcRj3jA5jyAEkAA4zDLbBAbL4UFWgtMAjneqMihcAZBUooDjagyhWgQTCcSkw+FMXTDlcKbzhTUiO6kRyVDey4qYKB5AzwCLTYqmeymwrUGxdjmJeHStQ6dqMWvcuNHmew6TkE9hXcQM3p3+PGRlH4YmYIsEt9shmJMdNRErcRCREkmA9XdyaKyQzgw4uc0TLmxo5Ad7wdiV5IyE6rFHmgTEEFeZR0EPPL1cx7CUoqUQ5xgj3jpUgjVObxTOQd+G0SFaaU6UK5PIlVz8gAFjIvA7ratQ592Bp1kW8WvMdjtTcRmfSi+hLfQ2zsk/jufov8E73Q/zx7H/gwvRvsDz3A4xPOoJm717km+cjKapL3py06CcAc/5H3S8H2gRAAcFx2X9qf1kFsuKTFli0vwQ6OvWqRDdV+al22HcofKcHHEX5kQFZ2qJCAz/RaypwG6z6NIoMv0a1vz6w8yWAKfeYwUSwQQAcqgKfVIH4wHBwFjjIAVRnyB2GwKe5RUvLVSCyOMZp+rKFaZIQHVKMuNBKuPTjYYtrgym6GXZdN1zGyfCYZ8IrALgcGQmbUJixH5X5x1BXcgLjay9gauMHmN1yBYu6PsGm8Xfw6oxvcOPwz/j21O/4ePMPOLv8Oxye/ABnF3+HF6Y+wP4JdzHQcA2NRW+iPPcI8lJ3It27DknOhfDaBpBgnQGnfqJQcjiTJACyClSyuKFFCCvAiHHZCNMAUKJDx2VoCXq00E+D3r8QZfoBVEQvwTzPa9iZfgPzXK+j27IDHdZtEiHb6diNWssGMRVmFyOUFS2onu8PmmQwHoGVHwGQ1KrkyA5YhQidL1QqeV9wDkh7+9EaW4AjLQFAboiZAaxaWZ9RAqtB/m443/Pn75WKH9KbCKbkcNL4QeaAjESgOa5agPH9RJLzYFUnGl8f6CkPwUFgZFiSRovhzFDxAukeTWdoLRlOVYAhf3D+N/xfQzDsX0Mw/C9hGOFrhf8aIUdaXu2M1biAfG7cUzEY93Qsxj4di9FPxw6CoN8wVQXKMsS3BBlpQ9hIh8z/wkY5BQBDtDaYfLNwvnCjvQKCOr8MmP1yYQ0ohCe0HinR3QoAY6ei1LoAheYBaYOLTItQbF6KPNN85BjnIo/yOOdGNHsOYXzqq5iW8Tbmpp/Cm413cWPaT1iQfxCmsE6xq+c2NiVmEhKjepEU3SNtKVvgCsNKFOtUOlxe7Fyp2sjx4+KDHEBdYIncZUk1iKKbil+OVH2c/xkCtZjMIOaF1MDFGM3wDqRG9iIjcjKyo6cjJ2am/Lu5urmSGZxrWIBc42IUMRLTcwR7Sm9hd8kXWJh3TjiNfalvYCD/Ao513MOJ9m/wYO0fuDDtIdYVXMWUtDdQYV8vztYpMT3wRrRLxUnqgymgFCbOLMnYl5AjWl/R/UXlMqhsBrY3aTK4VssPn/efL+HN1wIP5flSZsU3qIR0D6o2fMBF0boCN9/Mj2/cyIC0oTZZA8ghENQstAZJ0ENLEDX3822DfXNAXwv8ZMukjnKMTpE/IgV+2uxPAz/fDNAYXiPmCKwCo0OLERtahriwSiFEm2NaRQ3iNk2BmwBonY+s5LXIz9iDkpyDaCx7A/XFb6Gz6ixmtX6AeR2fYFHnpzg+8BBnFj3C5R0/4v7bv+Di6kc4ufgR3l/+A66u+h5vDnyDbV23MKH6AuqKX0dF7gvIS92N9IR1SI1fCq9lAG7zDMTr+0WRYovmJpiLkEbJPo4LKhNdMM0RSIcRbTB/3jEpMhNkmyhLgzEKBFnRJYZ2osO+BT3xu2TR0WxZhwbjahTFzUVB3HwJ/kqK7EOxfRHs4bUKoMYq4OISTXFI82AJKBaXcHtQhbAM6IZuC6YWuEQ2wKwCCYLM91XzwBR5T7Gz4A2W/x5BUNlmsRqnUQW//zS5sZHuQiMHn5ZZSST5vuAN0/ZEV8HKTlVyvkWHzwRVtcAqJlNRXuj9p3kE+rh/Wjwmz2ALLGYIf+EGWM3+CHyj+TFpMRoAjtZAbzQPN8GMznwqGmOfihUAHMcq8GlVCfpJBWiAv9YK+2aBXIRwCcLlRyRngaPiEUbfOK0VDh/jkTkg2y1ug01+ObAFFMMbUo/EcKotepAdNxl5+plSBWbplNtKgXERMnVTkW2ciTzaYzk2osVzCD0pr2By2tuyQFib8wFuTvsFl2c8QqVlNXpch9DveRH11vVIi56CpKjxSImZiPTofhTGLkJv8n50px5ETsxspEdNRmJ4l1BbeJekvxrlcOJ4weGuX5bog3kIgGoeWA1XCM0I2gQAc6Ono5CgFzMbOdGcA86RCpBb4GyGphuXoNi0EUsyr2JR1kU0Op/H/Oxz2FDxMfY1foqNVTfwRs93uDbnV3y/53ec6LyNZQXvo9F1EHmmJcjQzZLvP0FzsKFdl5kaUP8i6CXi0geA5AASAJ9YgoxOkdmfqgDVEkTl+RIEWQUqIJQoy1FsOxVoDRmbDlVuvq3w0FzQLl9HEuzQnO/PzjGq5R0CxD/NADUZnO9K5xcC3CAADlZ+CgxFDictsMoMEat8MUMgAOap1LjgcpjCa8QUgbrgmNASxIVVQB9RDRMjHxn+oxsPl6kfXs4A7QuR6l6D3ORdKM44gNri4+ioOoW+2ouY1nwZK3o/xZ5pd/H64m9xYe1DvL/9Ozx+73e8veJbnFz6GJfX/IyP1/2M1+Z8g6UtN9BTdR6NpSdQkXsU+el7kJm0ASmuFWLA6jbNhMswBc64HtiiO2CLahWHaNJhWAWqrJDCwcAk/ozcePPn92Uqq1CpVOj86ahej2RSucKaYAmqkY3vePdOGfOYg+jWnCeJhvoARV42BZbKzZ0tLJVD5oAiWANLZAxFTTk7CFLSaIvlDKuBNbhclCGkwPAICHKuL9m/aQgb45UugzdNaZOZCse/m4A8aW/VcoO/3yE1S9BYlRFC8wN/CT/iYQocXa+pA1bVntoEKz4g21tWhj5QfHIbLEes8BUAMhRpEAAlGF1iMZkJonKAeWhywErPp/Ul4BEECYaq+osWyZs6BEBtFsilyHAuQXwgaIb/CItUgSGjuAVW7W/0GA9iSdgc5ZZ5oLTCo72I1IK3WQXqx2XA4l+AeM4dQhqQGN6O9Og+ZMdNQnYcQ10mITO2X4xL2RoXmFhNzZWKqNV7AM3ugxifdAyzM85gasobWJH1Hs51fIs99e+iwbZdXJlnJR5DvXkdEiLGIzWmVzS7BbEL0ZO8H03eLUgMp7SNy4xWYcqztWSbyzeXbwbIK2d/jrB64QDyjcXcYFcICcnNSAnvRkHMbBTGDiA3ZhayoqYhM2oG8nSzkG+YgyxuhI0rUWbegvV5NzAl4Q0MpF3A2c5f8V7/Y3y+/Acc7rqLM7Mf4ffX/oEHGx/jcP2nmJX9Luri96PMtgm5hsVIi50qCx2aMhCsCYJ0rKEDjGyBNQBU3n8+GVyqor8QAEeRA6hmPwQ+AiIrQoKe5PZqixCCo7K01wKOeMf2VW9PzvIGZ3yqElQgNwR6/9VC5M9A+MQGWCoCBaRiBMDvx7f0IB9OCNE+EOTMSM2QaIelEuMUBYZuMIoGw7a3HLGhpYgl+JFuEtEIc3SrLECcuonwmKYjwToPKc6lyE3agrzknShJfx6NJa9gQt05TKp7D7OarmHDhM9xfME3OLf2IS5ueIibR7/Hb1/+HR/sfYzrL/+Mb0//iI82P8ZzU+5jSdsNTKx9D42lb6Es70UUZOxDVvIWZHrXIpdUG/sKeI3TEa+boAwaotphpZ0/dbhikVUu22CVF5IjIKJUMEkyClDVU4K0sgQbdidUMJkCymENqkFqRB8abKvlb8cSXA5jcDESItiltMmyjKYZ1PgyvJxtLG3raaEmbW9QKcLHJsAT3oRc3RQkkjcZzK5HeUuyTeZ8mFUgRyqKbqXURtIp0SFGs8tiOyyOQFq6Hf8bAb2RNgSOssnozG+4CX6SAmcYBEDlBKM5PmuKEAKgb+MrRqhaUPqQE4yywVdxmGoB8icAZCiSLwjd/ynqfWl2EItAzvc4+3sqWiq/kaIXDpPHBMAxfP5pfi4aY+gTSBCkHlirAMc9QzDkD6FAMIgt8ChtE8y7xCgXYtge8Y0trbAbMVI6K2F+3Lg0GFkF0hmaweOhTcpUIG4qMqMmIIPBQ9S/RnYKIBabFggAFluWo8G1B7XOHWjzHMScjDPiED0/6yy2F3yMPVUX0eDYillJr2F5xnnUWVfDFd6ChKhOeCO6kBc3ExlR05AU3qf8z0TdoUCFcz0BQBGCk5OlWmAy4LNNU5Fp6ofOvxD2YLa/LaK3TAkfj4yISciKnIasqKkCgBnRNKacgRz9LGmBs/ULUWvdi61Fn2NN1lVsLfoEm8s/wfbKK/hy23f49rVf8ftn/8B/fvUPfDTwEDurb2J1xTX0pr+OSucuVDg2I9ewCOkx05EQ2S0xncwwNrMyJVdRdMAaDYYAOI42WOmDNBgfCIoHoHYNGZUo1TiPAkFVEaowG9XaWCMrVFsqs7whhxgBMs3FwweCqlLUQFCrBv9U9f1XLTCrA1/7K62wGyF+SYgKUoHhPmdoaf38FY8sMogOMMoZWoGfOhy6x4ghAk0FSIQukyUI53+6sBp4TdOQYp8BW+x4uPSc/81Akn0+0pzLkZe4BcXpe1GWdRA1+cfQVfkOpjVewoaemzg6+z7eXPgQV7c+wt3Xf8B313/Ff/7x3/Hw8u/4j+/+jm9P/4zXFzzAs9PvYNOEzzC59n00lZ5ESd4R5GXuQ0byZmQnbkSJdxfyHOuQaKQkbtIgALINNoXVwRhSA31IlQA4AVCC06makNZ3yCiWGmnFj1QgSIMCHjq58GaeFN6FMuNcJIW1Iz1yPPJi+5EVNV5s1Bwh1bDQNYba94ASocPwvWKkp6A/Sc4F8EQ0IVc/HemMFCC5PLBQTlxAltihqcxnt7TFdILhoi0usBgWktCDS2QGKLGnchP1pQjSXJdVn1VYJAJ6UkiRVWKQKExiCLOBxexAtL5qsysLES1EabAqHKFlf2i0GAFAATxfJejLBx5MhaPrCw0PYhHwFK3vaX0VIxWgqv587bBSghAUuQUe83SMACAPuYFsh/24CHlap7XD/CEIgiYEDqpA4jUApCVWAqLIYZI5YDwiacE0OgGRY5MQN47KkCyYA/LhCC4XEKTigdIvBpWnMhuE0rgYWmRNE6eVXP1cWYjUxm9Fbfw2NLuexbTUExjIPIOFWedxpPIOFqW9gXrnBqxOvYCBhNcx2fs8vGHjYQmtgiuiSRyeSQmID22BM7ge6Yy6jOwRbp9V2gW2lcVa3B8rwHy5y5qDKoQjyGqQ1Rf/jeTwbrnrpkVMQHqkEqUzopAASP0xzReydHOQrV+ASvM2LC/8EPMy38WKgitYUfg+Xmi7hftHfgT+x/8E//c/Hv47ri37Doda72JNxTVMznoLDZ6DqHHvRrF1PTJ185AY3QdXGBc3NQKA5kAaIRQiTowQVAvsA8BILkIGAVBrgUUNQiBU7TD9ABUFhm0xaREMtWZLkyRbPdUK/xkAB2d7GtD9abExOAMkKPqee2LhIQapWus7WAH6XGFU3gUBT21/uQDhYetLN5gUhAVkIpxzJs0BRrXARaI5jeUiQfwAlQokLqwKOlZ/pL/E9sgCwhrXC4dhsrSjibIAWYoM93rRAZdmH0JtwXG0l51Ef927WNb5CfZMu42XBr7C+fUP8cPHv+L//X//B/4//C/8v//7P/HHg3/H1T2PcHzhXWyd/DkWdnyISfXvoaX8JCryj6Ew8wByUrcjM3ETst0bkOFcJdtgl3EaHKTDcBZIiV5shzhYk7Oop5IlpFR+Ni54SBPhzcAnB1SHYwE1q2W0JsGfnn5kKlDnXqCbgbyYGSiKm4li3RxUW5aKL6CoicKVkS5bXaeonmqVlVpgHkxkZoTXIytuMlKje2HlckaYEFmDLbBvHMINscwHxyRLoSDONpTRkcAtizZ2ED5HcXUIgGMF8FhEKfCTkRoxhPnAmhsMwcsHcOL1p1WE4hSjRWs+aYIgLjByVfnABEBGao4abIHZ7hIEn4qW46O9+IjQJEYrLbACQoKitMHaGa05w4zhUkQcYTgPVDPBsc+oH0DJ4NQihPO/6FFsgxOFAsMtMJchrALDtGVINA0d/dKhp1s0HWKCK+AKrkFSOK3ou5AW2S0GCdTB5sRORVbsNGTFzUCeaQHK7etkFtgYvxP9ya9iTsYpzE47hWN19zAn9UU0uTZjavIh5EXPQa15Nbxh3PDWwxNB4GsW6os1qFaWGFnRSmbmCmvSvADzYQggABL8SIchtSQfcQyGoQxIckOqRBZHa6xE2lOF0xyhW5ylU5jQFtWLFDp0xExDpqhaFssmuMq+GxOT3sLKgg+xu/oWnqu7gy/3/oz/+eg/8b///X/h9wu/4a1J97Gj+hZWlX2IyVmn0Og9ghLHZuSZVyBDNwcpMVPgiaCFV5OAMgHQGEg9M8nQQzb4vkUI3aCHZHD0AdQeE/zGJGjbYPL/eHNKlJmRMbh00M5+MOBIi8P85xbYB4J/qvieaHN91vdsh2OC8mEIL/6zAcLg8oPtnXbVtsAEvIiAoaxgtr6RGuDFhZbCIGYHNTAyDySyHtYYbng7EW/sg8fajwT7dCS75iLduwiZScuRnbIaBRnrUZqzHVWFe9FQehBtVccwoektTO88jwV9l7F26nXsnXsbRxc9wMlV3+GDnT/gztFf8f37f+AfP/8HgP+J/w//G/8H/xP//ff/jh8/+x133vgN13b/hFNrHuHFBfexffotrJp4AwOdH2B6y3lMqH0bHRWvoqnkRdQU7Ed5zi4UZ25GQdo65CWvRE7iMqS55iLZMQMJ1slwmfrg0HfCEtMEY1QN9BFc4lBPm4eo4FxEBPEGkI2oIHUT4Gvhjm7VVE7N4grT6d2ASckH0B2/Fy32LaixrUYh0/GiO+CJaBYidZ5uOoqN88XQwyVKpwq4w5rgYmcU0SLW+KzyuPAg/y/CL0XaWVaBXIDEymwwQ0jR4hVIRQi31GOSRG00lCXtRKDM/Cwaj9iEgBHsHM2DuwS2yD5DBFph+cBOmaMqH8BBuyytUlQWWH8GQ2aBEEAJgKOZCTLmrwRApsIx/pLVHcFQgZ8P+HwLEh4fEAoYEiRZKRLoWBEOVoMxGCvegPQI1AtBmmYIIcNphGBHxMh4RI6iHyA5gAmIIugJ+CkHklC2xgTHcakCgkY6xQQUwRFUBldINdyh1XCH1Ir4Py16vCxIKO4mnSVbPxs5hnkoNC9Ak3MPJiYdR4fnICYmHcOeshuYlXYUxfrFaHGtk3yE3NipcIQ2Ii26DykRvKsxOY2LhFrEk8sX0gxvWLNY/tAUQdpfDfyEWycqi3z1Oc7b6Lrsz20wLegrB80REkRvSalalxCWs3RUbkxFZtwsWYQUGJeh1LIBza4jmJD0Dg403sWB+ts4PetrfHPoVzw89jdcX/kD3px0H2vKr2NW/nvozXgbrcnHUenajXzrGmQZFiFDNxdJMRPgjuiEPYSa5SoBboYgkRMorTCH0eIGo9FhfIRoXysstBgFfirAeogTyJaGXxPEhYgWaiQ5wD4g/BPYDSk9fBXh/zXn8wHhKLdIvCL8uWH+M/j5ANFnh6UqQlaDdIPxLUJ86gHSX3KgC2IsYw1sYY0wSypcrdLWkvCsyd9MkQ0wR7fAQkfouB7EGyYq/p9lBpLt85AevxzZ3nUoStuJyuwDqC84hpbS19BffxYL265hQ99nODDrLt5Y9h0ubPwBj9/7Bf/7v/03/B/8b+D//C/8+sXfcOfoT7i8/hGOzfgaO8ffwtqW65hX+yHGl55Bfd7LqM4+jPLs55CXtBUZnlVIpSzONhce83S4jf2I1/XCHqOFOEU2wBRRA304K9hyxAQXitkr81BC/dNkAaSiAWgLlqqoQAHZiAkpgjW8DqkxExAf1obm+JXYUnEGs9OOo891CF2uPWhkHrJtNYrM85Cpp+EIZ9SzUGlZhgrLUlUEhNaLysgWWg4LYzCDiuS9xPcRK8A4MTxlbolHgSIrclmqafxSeS4DEfxdyUhFcxjnYowVnlR7RgV8T57hFqkOlSu0zxn6zw7RPgDklc8JCKroy8HoTF7ZPg+mzQ0z+pYgtMFSgMejZG+R2scK9AiCUg1KVagAkBtjvxFGhPm5pfpTR80ECYLKGksZIwSSGD3MjJARdIJxIHykU0AwapQH0WO8iCLrnOzyJ+gwJEZTHRI3LgMG/xyY/HNhDSqGg6EsQaVCzEwIb4aLHnwRrciInazmavpZKDDOQ51tE3oSXkR34iH0JlJS9jZW5p7HBO9zSI+aiG7XThTo5shcpCR2Pkrj5ou7symQs75SaWkJfGrDWyoVHtnykm8qlRQBkK1lNvSStEa7fAIhw5Mq4AiugydULVEECCPakBDRiZTICcjRTxcATI+bjgxWgcYlKLVuQE38PrR5X8bigivYWP4JtlRcx7XFj/Fg/+840H4P2+tu4UDnF5hWcAHtyW+gOfEYKpx7kWdZg1zLSmToB5AaNxWJFLBHdAsBm/I4V0SjLG8UACpHGB8nUIBwLCkxbIfZ9qoW2McJFD2wzxVmcCusNsMCglr1pyrBoS3w/90GD4GjWpqwUlRtsAK6J00Qnpj/DX7uic9rbTK5YwTAIFYVPg6gX6YYiVqZ1kdNrZCJK7VNatnQEVssyuHqYApvFDt6G7fAseOFjuIxzUSSfSEy3KuRm7Qdhan7UJp1CHWFx9FRfhKzGt7Hms6b2DHhDk4u+wYP3/4Rv9z4Hf/26L/j1xv/wPfnf8bNbT/hkzU/4uSCb7Cj5zMM1F5Db/EFtOSeQFn6QeQn7UKGZx2SSYa2zYXLxPZ3AqwxnUKF4RLEFEYuYIW2xFFLENJ7hEvHmRodVkQtob0OY1U+irwWzOMIKYUzsg2ZcVORzXGRfgCT3M9iZtqLWF14EnPTXsOinFOYkf4qmuK3ooh+iKZ5KDZRfjobGbFTkBzZK16XVIJYBfwKhQtoFBNUyueoDU4Xrz92DjJC4fuHsz5KJskGGRWvva/4HooXf0lSXbgnoIBinCZRk82vNjrz7RH8GIU53Cpfr7bBmjP0oEegWoTw6kuNY2U46Aqt0WFYPUoFKGCoASDzQATgfIYHGgg+CYCq+huix/hAULW9OowRmZw6BEAaJgQ8rRNfwGBxjLEI+IWSEkNitKhDFC+QFSBb4ZixSXKiKbERMmYiIscmCwcpdlwm4ug24Z8r1A6CEYNZ7DK4rRTCNF2jM2InSXVVYByQdKtmxy5MTn4F/SkvY0rSy1iZdRE7i2+iybYefa4D6HbuRJVhGUpjBlASswAJYZ1CZ+GGl1pfxmH6aC8EPvKkomWWxqMBoF+2tMDSZmotMo0RZIPM3OCQJnGLcTGrI5ygNB5JkROQGjNZtrfZ+nkoMC+XjW6lcwdavUcwM/sidpXdwOuTvsQXu37E9Y0/YXPVZ9hW+zkOt3+F51ruYHzy26hwHUCV53lUJexFrmU10gQAZyApagISIscLjYcaZM4FxdpLy2dVvoA8GbKxU0DIpYhvGeIDP40LSAsqHwDKYw0AR6oK0DcDfFLV8c+LjyEQHLK99yk+fNWjisz0eQH+GRD/uSJU0jgloxIfPAlMp2koK8BymENrYQltUBvUILorU1FRLmDCw2qQMzVTON1gmmGLahNHZtpiUQ9Mj74U+2JkuFchJ4kt6R6U5RxGfdGrAoCTai5gXvM1PDflLt5b9x3e2/YdPt7/GN+e+Tuub/sVt/b/jA+3/IizCx7jlRlfY3vn51jX+jE6C06jIftNVKYfQWHSHmS414oaJNm+AB6TIkMzq9ge3QG7aIGpC66Rll4XUooYzjQFBFVYkoAgN6uahMwXCcBZaJh/NjId01HiWYJS/TK0O7YL4f9Y3S3sK/kEW4uvYEnWWSzIPoU5WW+iK/Eg6uK3oM27AzXO1cjSz0Cq/E1NkaREBxcyJJLT4t4vU6zx6QgTE5gpsrchgGN1p8WljiAhXrOxH27BOAE8s2x9xw0zCejJ7E+jvRAMFQCaB4FQbYIVuAnwCfip1tfXBvs+p9RH6vDrBBw1t2gfAMoiRVrgfw3/g7w/nxcgAU/Izk9Wf9occLAlFnsstsI+k9QojSbDEyUf0zOQ4EefQHoD0j0mlHQYjROo3GGUQoQLkWjRBCcjjm4S41Kho6aQaoMxSZJbETOONk4ctmoZA/65Cmgk65ahPxVwhNbAE94oa3uGEuUZZqDUtBDt8fvQm/AiuuKfw/y0k9hd/CnmJL6JbucBbM//ENO9h5ETOQPJYV2y0WXyG+ktMtvzKxSZEflWwminhnYs5xrqEAgJgFGyMcvUApNKRVjOFDlK4ugc7QxpRnwo5zAdUgWSgErNcUYceY3UNK9AqXUzahy70eF9BTMzL+Htpm/wdudX+PbYr/j9vX9gb8MX2FDxGV7r/BoHG79EZ/LbKHMcwMQi5VuXbVqOdMN8JMVNFclfgsQdzhDSqz2kWeMw+pyhVQXLozbCJEZrrjCDAMg3stoCB41U1R5B78kjVJhBEPSRmjUg/KfqTx0fsPnAz/d1vkqQn3NLC0e6Cx+r819Vh0MO0RKMpLmHEACj/ZXmVx9cJaBHRxV9SLnYYqkKkCBYBUNoLYxh9bBEtsjW1RkzHi7dJJGlUQucZJ2HNOdSZHnXIy9lJ4ozD6C64CU0l7yB/ppzWNV5Ay/P+QpHZtzHoen38PqSb3DnyO94f+X3uLDkMU4u/g5Hpt3Hof67WFR5Besar6O/7CKaM99GWeoh5CZuQ4Z7jdBtEixz4TZMhVNPX8IeAWNX9Hg4aI8V3gBTGDfBFbIJpqaZ22218aaqwjcLJRCyHSYIKh6kNboZOfYZqLWuRYtlOwYyjuJy70/4eMLv2F1+HQtyzgipfmbGCSzMP4/e5BdR7FiFEscKVDhWI8c4G8mxfXBG1MMeWiPOzzpGjkoaXJZwAaU44DJGtru8kWm2afzdUg003KoFlnMhwS2sGUFjnAJuBDy1/NCATra+vKrHfH7wSIs71Ab/1y7k2lWjYNFNmiBJEPRlAsv3IgDIClC8AP9cAQ5WhdrnBgHQR5jWaDEChE9FyBGitFSB1ApHI+AZVoDKEp8AGCa2WBYEaVZZwQRCbSnCWSDBz0AZz7g0GPwyEDc2TVQhsQI0dKXgi807jwJAgo0tuFwssxwy6yoRhnpSZAuSolqQrZuMXN1UyeeotayWHN5ZKa/hhfIvsDz9LOZ538Ky1JOo1C+GhdUBw1zouEHJmFR4uTCFknaQhcDRiQgezfU9bX9SBTQ4zxBfvXEc7qrNKmeCBv8SWAIqZY5o5wlugCOErXqrhK0nRo5HWlQ/cuLmID2WpO55QmiusG5Bn/ckepJOYmb6GZxu+xqv1t/BjZXf4t8u/R3HJnyBI/V38em0H7Gm5Aa6kt9ClWc/ytw7kGffiGzLCmQaFyEhrh+u6G54SB6PnYmcmDmwhdaLzb8+sFAE86xqY8blSksvqhCRxHFmo0jRovvVwI8bYLHCojM0aQ6D7jDqOX4uhERccYjR3vxaRSeLEjq7+NpesW1XW11pf/8ElOq/CxyZALexVW466nNDpgiD1aG2PBFfQNIvNGI0q0AqP1yGNlF9RFM9wYqejt4hpUpSRhpMMIFQtcW0nbJFtsJOgm9MD1zMwjVMQ6JpDtIc85HiWII09ypkJ7IK3IXS7IOoyH8B7eUnsL3nFrb1fI7dE25hV98t7J3+FT7Z+zMuLH2IG5u+x4uT72NP75cYqPwAvXmnsK7pBuZVX0Ft+isoStmDLO9GZLhWI925EokEQONUxQOkLRar0UieDuUQzSqQFl6hFULliQlSM0CCIHXPBEKC3uAslFVacJFUjvaoFmQapqPCshqTUp7HG523cbnnV7zSeB9rC65iRtpbGMg+g8X570qwWHPyPpQ4VyHftgQF1sVI1jEhrhGOMFbVFbCEssImmZp8WEWX8XUJfA8oGaQCpcAxTqn8xgxj1UUAohkBqSmkvAxVeQRB3xEwJODJ17Bl5dUk4ej0BVQqEZ/b0FD4luowhrimfF78A7UtMHXAsgmWhYjhb/8y7i8RwgNUgKeZoRLwNNDzgZ8PCH0qEQFArRJU1aAiSbP6GyVa4WghRzMfhK4xrARD6N46wqoZpCp5XOgo5QsYrQGgyT8dBr80GDj3G5cJk3+2bIIJgnq/XFgCOWuj35gyJGDgTzIzcEMb4QiugFPmgnVIiGhASlQb0mO6hDxdahxAV/wuTE18AbuLPsDMxGOY4TmGRstKuEKrEeGfLIlWBATK3CTBilrIoDyhEgSNStI2n2wHE4XdrlpIDoE1Xh1BcSy1k/kCqLagGmWSGtwg1ljMFvaGdSEhfLxshDNjZqPEtAIl5tUoMq1Gh+cYpiSfQ73rIGaknsTLDXfwRvuXONd9Dz+89Cs+3foY16Y+xsUJ36I/8xTqE4+hxnsIuY6NyLavQZZlGdKNC5BinA5PTC8SY3pRqF+MzNjpsIc1QR9UJnZJXNCYRClSIkFJBHDFCWQFqGaAQwDokepPjjYH9M0EFZWBLY4L+tB84XcpANSWI4MtsK8lHqr+fHO9J0FQnpeFCqtNWm55B6kwgwD4p6NVgATlQTeYFJmTZXunKelbCAm4BArmghTJhniQC8h2OLhCWkwGkpvDm2GPbhczggTjVCRb5yDZNh9J9kWKDkPCcvI2UXCU576A/qqzmN9wGSs7P8LK7k+wrPUjHB64h0/2/ooTcx7g6vIf8HzPPRzouYPZ5e+jv+gs5ldeQUPma6hKO4zCxD3Icq8TN5g0+zIkmgfgMc6Am9kgsawAu+GMYhXYDRu3rmF1ssgRp+iQcgFz6poJgvz5CHZ0veESiOAYG1yAuOAiGMOqYeHCJ6oRnrg+ZJkWYGX+KWwvuYLXWu9hd+UnWFd6BYsKzmFmzjtoST6CttRDKIlfhzzbIhTYlyDLNEv08/FRjZIU54pqhj2iDrogdkiUw9FJSEWq+uJTFbWFbs7xSsmhgR0Bboyv7fUBHZ8fzo+Vo5RctepQfc4oLTD5gpwfBkmVyfeVch0KGutCyFj+fQ51GwoAbVL1jRIXGD1GDtMNmiGMohTOB4CSBfKvmiHq4EyQoDfU+socUKsKB00TBukx/DdU5SdzQFJqOAfkIkTLCVFtsDJGFaNUWYhoy5DRTIpLgG5MCox+Cvz0fhkw+mXDQj2imCOUiE2WiclstKj3L4ArpBapEW1I4eo+vBGJoY1wBpfLIVcwJbIVqVGtYnbQZtuK8c49mJ/6OhalvolJ8c+izjhfNssCZmLjkyJMeFr3iBPFmFQEjUpE4KhEZTzJiodmAeKAkaa1v6QCaDrKsSqQmkx7kpG5CKEqhHI6BYCdMgNMiZqI1KjJKDQsQqFpOSqtO9DlPY46x0HZBM/PuIRnKz7Fq4138HLtV3h8+Bf89s4fuDL1EVaWXEWl9yiqvEdQ7z2KUvIAnVtR7tgqdJgk/XR4o/uQEzuAKtNa4RtawxpFxxzLXBMxSiiB3q8QceOUeSVbGl8L7ANABX5aGzxSA0KtDVZLEd+Vg27tSAWgtcRPAOBgaywV4BNtsA/8RmuVIf+twbZ3CPwGZ4I+KoymDlGPGbTuC0pPlm0ynVIIBHQeoZs352VUhiggLEAsh/ds5bRFCE1IvSQgR3eq1lM/UTz63CY6wgwg2bEE6VIFbhFj1N7StzC16hzaS09ibcdNHJ96F+vabuDE0q/x5fO/46VJ93Fu1iPs7fgSy+s+xDrmgjR+gQWl11CbcRQlifuR696MbNcGZMavRqptCdIYjmScJfNHBjQxJ9gV0wtHZIcAoFna4DrxCVQgyEqwDOaIJiSY+p4gSRdptl+lIvszhlfDHFkvAfDG6DrYYjuQZ1mCQsbKurai0L4ah1puY2vNh5iU9Qbqk59HZcJuFLvWIc+xDGXxG1FgW4Y043Sk6CYjRUcgbIGRIExVilBhfN6SiRKyJZEKI+MRzC0vQXCEXVFdtIXHk5Uej1SEww2DlZ4Ao8z8+PXax+ItYBPw40KFruSqDbbK+0qI2NJFOBBAR5jhmm54UAPsqwDpCk0+oI65wBHCA2TFp8BPAaCaCf558+s7g/xAjSozSqpCzg3VoUJEKsCnKZEbCkkKHmaScCQfCFIix1Y4ZASdYkiNcSOWFvnj0mFk9RdA/7ECmP0KBsHPQdlZYBns1NwGliExrAlpkZ3IiBqPTHIDuWkNVYlotNPPjOlEckQzSgxz0GTZgGnuo9iWdxmLkk6gKGoWCiKniWOKiLYlrZ4kX0X0JfhxfT/EVdPMOkUSpmRjrJ7YLvNrOR8MH8tWneoQLkIq4QyuE0kcfQFZBdJ+PDGiR0xZk2MmIIVUGN08CUVq8x5DsXU7Wl0vYnHO+2J48HzVFzhWexdfv/grHr36G462fIn+nPOoSnwRRZ69qE14Cc1Jx9DgfQGdiS+jybMfaYY5SIyeinzdYlSY1iI1bpr8sZAaQht0ptxxWePjMbLlj4+pUz+/rwUe1AErM4TBStAnhxucAxL4WLFph60yX6/BmeCQRE61wwrABitAAUVVMVJiF0wFymjSJJLE8FMB39AmWJkjKNqNkuG5EUxytKaDpUsNHYQpmwuTTAq1FVaWWCQO5yI2hG2xao1ZCXIuaI/qQIJuogQSEQCZzeGMmwiXcSq8ltlIsi1AmmuFVIG1mUcwueIMOkpOYFLFBRyf/BAfzv4eh/q+xKmFD3FxzSPs7fwcB7pv49D4u1hZ8zG2NX6GA633sbD8CqqSj6Dg/0/Wf0ZHda1bAuj91/ccRzIo51ylkiop51TKOWcJISSEJERG5CRyzhnbgMHGmWCMDTbGBhuTczQ4+9jnnnvv6349evSbb8xv7S0J9481qiSEkKjac39hhpjNcESuRrptJbIj18FhW4mU8IWIC52JaMNkRIdMQlRwp4CgVTNIZVxmqHc1TF7a8a4Wu6xwnwY4omYrordbvoA74z9jAicgPqgHBp9ymPyqERZQD3NwM6wh42AP7RD3mWT7XMSaerG27EvsrL2K7uz3UZd8EEWx21AYvQGViWyFV4nJcKZlHjLD50k1GOnfCANlhTILpD1+isjnqP9lFUgqGys1ChzcCVjUhQsAholbFKs8VQlqCg3doko+P1D96YCoNsLKW4BgKgCoLdik9R1mhZumKCH48evUdlkpR/SWm99bwFccoTUidP/cTwPC5+d9qsr76wZYB0IxSdDUIvpChNWfosGoFpghSUyHUwBohg8domUGqBYhYpYqvMBoBI6KQzBVINL+OmByzUKocyZMzlnCBbS5FcPuVgq7ewmiPCsQ51WHRJ8mpPt3wkEaTEAXHAEdiPduEDfpeO86cZTJDu5BRWgfpkQdwPqsz9EQ0odI1xrEuTfAf3SKgJ6QgMVRQxmD0v1Yb9d0Tat+QXIWSIE373qDgZPOvGS+s9WkVtJKWZwHozIbRVLHJK4Yn3ECgAm0sg+YjKyQJWiKOoT2+A+RF74Z42PfxrKsi1iR+RW2FV7BayV38On0R/j5rX9gT+0trCm/gsm5nyA/ej9yI7YhP2I7SqN2Ymwc3WM+xPjEw8gyLkaOYamYrEYHdalsCQ7/6WajOQszs4F3b9/RqfAayTt4onKE0TiAz5mh9qfDRWptjtoQq+WIvg3m4/ObYedhfJMOanW15zqQ9QOjgCltuHhjSYLHyHi4jVQt8MDWdxAQ6hQcDXj5tQoEeVQkI00BVCCPAkG6kUhVKMYICgQJgLw5GD3KYGIMqk+dZHIQEK2B1AW3I9LQg5iw6Ui0zoEjZjkKE3aiOv1tlKQdwbqmKzjR9QRH22/j9bYb+GTx9zg1/zE21V/H5rqr2Fx7DW803caumptYXnYBU4s/Rl70duRGbkSWfRXSrMsE/DJtq+GwrkRK2ALEGWYgilV88CREBLZLVCZ/JnoEhvvUy89Ik1Q+conDKtbHOUdzu8kVAGSFGB3QCZvfOFj862EJaEJYYD1sxlZEmboRYZqIiPAeJNnmIMbci2nZ7+CD8U/RmfUu6lLeRHXS66iI343yxJ3Isi1DbsQKFESuRHpYL5KNUxEfMgHh3mViqMAsYBKhqRVWAKgHarEVpspDhWi5UutLcCKdZWh4fzWog6AOUgqotHZYa4tJjKaaTK8AdRnd4LGMim3QAVD7t7gQ0TbPXLAI2Vq+L/8NDQBF9UEX6FfYrhrE568fAPspMAoEdTWI/qiOr7TK/ZWgKEMCJCyd1Z86ahvsOTQc3hKIZHueED0yWqzxg7UlCM0QeIJl9pcKA22nOFtzyYNNwK9SA79mJFMWJ+FDHcgNnolaM51wZyKFd3XPKiFNpwW0Izd4qphEzoh9DRaXQtmG0u+MA1wO8aWio5GmACHbXgZPq+pF8Y5YAdKlxCYXnAI83vVUGI8HjQQIiFzcuDhkKUOajt2jSqIy6S0YyVmg71jZACdT1xw0DfmhK1Fh24WuhBNojT2K+ug3MDPlUyzNuICtBVexq+QWPpr4CM9e+wPvdz3CptIbWFp0GY1J7yAvcgey7RtRGb0fdTEH0Bz7NjoSPkRd9F4UmdeiwL4S9sAORAa0Cx2E6WLUZpLWo9ufKwBnxGESjB7ZUgEONkDQq0C95dWtslT1p5Yg6jwPgHyDDga9wc8HZoF6NUc7JS5c+G/rFSC3wGpZore/A1WkdvoBUP19Vo0EQFaDAoJcCEgVqDJ1lUuMQ1yJFQAycrJQ0WI8yoRzF+pTiXDfenFkIQiyHY1mXrB5NjKiVyAndhOK4/diXtl5HGx7jCWlF7C88gL2t93C+eU/4JPZT7Cm5gr2N97C0dYH2FJxFWuKv0N35jFUJu5FTsR6ZFhXIMW8FCmWRUizLEWGpQ9ZlpXICF+CVNMCpIfNR4ZpPlKMvYgK6oTNv0UoMRbfRph9eDgTVBGf/swN1hyvxfPQLUcte8jX866Rtt4c0ABzUDNsxjZEh09BvG0mEuxzkBJJy/9FaErbh5MTf8bKsvNoSDuIupQDKEvYhfKEHSiN24KyuG0Cgilhs5AcOh1Jhh7Y/WoFAIVYz/9ffQYoN0qVHzM4QZBLEZKZdYAiCLJKIyfPeQRpLKrdZStMgHIePjAXpDMMQZB/Tyo9AT9tMdffjbCL4E2XxGr1bxH8RDmiKUAItvyeqgUP+ePfRr7o86csPl7wwpiXaWhgwKiX/Aa1wXor/DzwDSw/dJWIBoRy6CKjz/+0qEyhxCgA9BpmgfcwK3yGR4gjNPXAAcwEoRfgaG0BQtAbk4JQpzSZA9IYwTAmA+GueYj0rJDqju1vPK2yBARb4AiYjNLQxWi2b0KpYSEy/Dtgds1DhHsZkvxoTNCA4sC5qAiZDbNLEYKFwMmNLisOpX7wY6AOKwhuPpm0Ndwu4d8cpuoh4LxgPUfFS3ustqcqoMZtZJwAIKsOLlJkKy2LkApEcwPs3SxzQNJg4hmWFDRFcQBDl6DcshO9qWewJPM8xsYdRkPM25ia/AmWZV3AhrxreK/9IZ4e/A2fL36CNyoeYEvxDfRmnkVpzOsoiNyOkug9MgusopIk9kNMSzkljjjpoUsQHzwLefHzYfarQ4hbiWgyOQvUsxsUvYdk6CQEMKthFKvfAScYve3VJXH8M8UD1LmAg1pg+VjdmbkV1Cs8NZRWAPicfE6rqPtBTHN6ZoXNeaBU3H8BTL0S1Jct/DrZQPYftsKqHR7ICVYg2B+VKeE8WbIgCSQQuhUojiBzQkQ5UoMwZoQENCIiuAPRxklIsMxCfuRaNCYexqy8z7G29hYWl17E5NyzWFj+Dd6adg/nln6PL+Y8w9KKizjU+kAq9nk5X2Jd8WW0JB1FirkPGdY+pIYvQnI4537zkRw2H8l8DJ8LR/gSFNvWoDRiPQosy5EdtgiJwdMQGdiBqMAO2PxaZeYXypmuR4nyNHTl8iNb3G383bNF+yv6Z7d8xBg7EREyXn4PS9A4WI3jERneheTIBUiPW4aS+M3odLyHloy3saLqHHY33kZP3glUp76GwvitaEh7A+My30Zp3FY4rIuQEj4bKWG9SAmdgejAcTBQY+1CelqKOIlTAuep8QBZpfU7AInaQ6Ov6EerzEYLF5BnoD1VXECtAhR5HCVxTJ4Mky0wAVB1JRrdhgmFjGiQWAYuXLh11h1ggun9p7Xaqu3uD0Ua8aL3nwrAvCQbmOAlQCc2+QPu0P3PB1V+fO7Mb/RKgCaPU+Cnt8CSGyLh6KoF1gGQJGhPzv2GRcB7eCR8qf0VAGRAUiKCRyfLI30BWQHSFMEwJg0hY2iOkCNi7Xgf2szXIs67XrTBGQHdyAmejiLjApQYF6IsdAkqTEuR7t8mOuIEH7pfjEVxUC8mRm1Fmm8rbG4lEhPJKk6veMQOSqrBBBnmqzU67078j+XdzK4kYfTRE0t5BYAeBE2pBrUWmH5qrrTHLxVSNDmByiGmGQm+HYinPX7QLOQYFiPPtAIVlt2Ykngaq3MuoSn2KCYkfoBJyR9LK7yr+AaOtN3GhVXP8GHPIxyoeYz9pfext/QWejPPoDX1AxRG70Vz6mHURR9ET/xx7C1lrOaHSDEuRL51pQrc9qmHgWoIWYbQ2Zr5Eo7+ABuCIH8H5dZBFj+rMR6tLZb2mAsS9TnVBqtWWK/89KPoEIMNEvQLwS7UFanqnqsGFa9PYi8puxutL520NnnQ42BAVG2Pzk/UAJAzQf6cBEDOpWiS+lwlyJwQhvSorBB/Zm3oIMhK0FPJ5cL9WAU2wRbUihjDZOTY+lAdswuTHMcxNfc82jNOo93xMWblfY3FZd/ho9nf4+KiH3Ci5xHWVV3Gluob2Fp+A/NyvsCUtJMosm9FqnkxUsMXINHUi/jQGUgMnYv6rEPItK9EevhiZIUvRa55CQrMK5AX3ocs00KkGecgNrAHWfZFSA6bhXCfJhi9qhHkUSTLjgBXLj/yZMHjQ6dyHrdMBLgVwuxfj/DAevE5ZDtvM7YjInwSEqLmoSZtL+blncHe1gdY1/otxmUexpbGG5hfdh6NjsOoSz+A9pwPUJPyOvKi1yLT1od0EsO1KjAupAtm7woE0m6MLs9jEuDN+atoyJXby3OvvVaZEZxUS6o2w1KdEZRelapMs9JTGUNyBPy050OUsYr7CDXzcxnG+d9fAFU2zdr3FOsr5VjfP298lZ8LwaihEorkpQBQNsB6NactQl5Q2cD9ADlIEaLP/hToDRy2v3SKGf2y8gscvATR+YCiCR5GFUgEvIar4yOVYAz8R8YhgK3oyDj48VEiM+MRQDUIaSmjUwTQCIDUAtO9guBG04Ks4OnIC5mDKvMKlIf2oYrAEtqH9ujNyAvqluVIuk87JifsQGX4HIQ65SDJuwEhTlkCgF4jVA4CZ3vMwFV27laMIomTWyUpq5Wch356yliUfMBkAUEv5uvy82PSRA4XIhmrtMmndK8UkXTakIyTThSx6rOuklldgWkVqqx70R1/GlvybmJh1heYl3kOU1JPYUrKp9hXeQP7am/hwurvcWnlU7zb8hhHah/hcM0DvF//CPMLLqAs4TVUJxxCewJdsM9gY/EtTM85hczwlUgzLUZEwATRk4b5VCHYtQRBbAGdsyV0W4EgAZBLEEZLKgDk/4MAyUiG4iT0Lyc8RrBCViCoqsCBeaD6WMnjBi4ALfBIaBGqCuyv5rR5oACd9rmBlnnALUb/+8p5RgGhchPRZ0HadloqwEi5ien27gKAnNFqlvHeBHwBwQz4OtMzkJUgZ2dsh4tkXsr2koFEdv8WxAR1IdkwHdUxvMl8gO7s02hLO4GymENoTv4Ac/MvYmb2t/h2w8+4suQZPux4hI8nP8O26pvYUXkLy/IvYVLSp8gxr0WKaR6STXOQEDoT8cZpSA6dh2y2xGYCXx+ywhYiO2wx8sOXITdsqfBDM0LnIS5gCtoK9qIydR1M3s3iDENXGy4+ZLZLihOzTtxyBQD9aP8luScFMPiWy+bXbmxDVNgkxFhnIC12Kaoz9mJD5Xc4N/s/MaXqQzQ5XseKhm8wv/pLzKn8Egsqv0R79jFUJR1AafxO5ESshMOyGMmmWYg39ggARvi3wECJHrftsgjhe0O9L/qpUP0gqNpgvQIkqVmpQvStMCM1CIB0kgqSR1rsOYmzlALGMRzRMYaX0jg5ul5Y4xJqba4AHOMvBfxYAQapKlA7/PORrACZCqcAznMQzUUtQiQQfRAAqqpvkBlC/zJEOUazddZVIMouS5PEDd4Ea4oQtsEEQW6AxRF6RCT8CCwjo+XRnyqQkXSKUWHd/qMTJDYzgGRppwzYPcqkDY6hM4VnNSK9KpHo1yTmBoWGuSg3LUW5aRlqw9ZibeYZTLRvgXFMFmI9qpAb0IViw1SEO+WgOGAqrC6lMvfykUUA/QhZ/SkO0+ihZoySwxeMdzCrXFxc+ystLY9ShbBqpGqEFZVyickROR0jNZkWR6cZWYL4jpdQpMKwpcgw0NZ/Ncotu9AWcxxb8m9iYcaX2Fx4GcdbHmJd8QUcqLyJExMf4sLyZ7i+6QkuLnqC95rvY2fFNRwb+xhLCi+iLuUddDhOYHrq59hadBMLs7/C9NzPkB+1HulhCxEV1K0G6r7NooAg/43g1x9TSDCQeaDKnFWVMN/MXAopc0xuuvWjwJARmoMWItKSKHsspQ8mxYWLo8FO0ArQFPj9ZUusA2M/+Nm1zbv6e/8P6Gntj8ybJL6TQKjAUCp6CXFiRaIqQQlNF85akoSLM69WHIppbuGSIwDCTbkAoGclrL51QidKNUwXn8kS+zaURe9BdewBVMUfRk38EfRknEGn41OsrriKK6t/xoM1v+PkxEfYUvcdOlOOoSn2CGaknkVv6nnkmNcjOXQukkJnISF0OhIMrABnIME4G5lhS1FuXY+C8BUSkZBhnIOcsEXIMS2S90iqgRLH6bD7tUlWCNUrQVxseRCwucQpQZhXOcK8yhDM4CceD9r95yPUrwyWwCZYQloQYepCrHUWEqIWID91M9Y0fYU3uu5hbdtX6Ks5g13tN7Ct6zpe77mBeWVfoSv3E7RkfIDa5DdRErsFORGrkGaZi2RTL2JDuhAf0g2LTw1CCL7UJzPXl5pk3TS3f1HF11a1p+oMrtb6Z3IqXI3V2quM2AiQo4xVAqWjFLcpPuqAOOjw434AlCpPAz79UQPCEf3PAxUA9gei9/P/FCl6YAaosoIVyDEXWLnF6Alx6vPq0B6LSxSpArVHboOpCOFxHxoqgepyNDUIU+Pch9mUIQKXC1QWSE5ItAAepXE8/lIJJog6xOicAbtniQJA73JEepUhWmRwjUjxG49iw0I0WDag3rwWTWHrMd6yBQUBU9FgWo4JkZuRGzwJ4WNyUeA7CRk+7TA65QvXTXdJ5oWkAJASHuoYtRkgAZvJaKMS4DtKSch0i3lWULyw9LyQQGeGSDNoOh9hdNHwqILdq140uvF+E5EcNA0ZhrnIDl2GMss+9CR9hi2FVzEz+TOsyr2IU23PcH/Bb9hcehlbKq/ik2mPcW7xE3wy4yGOTXyE3ZW3sLfiJvoKL6Eh7UO0pB/H9ppb2Fx0Cz3pJ1CXdBBZ3DCayQ2cBrt/h1AmTJ7VymCT+lhSQbTDllgiDGWeo4CCvxPBb/DRQZDg6K65RvfPAmUBosdl8ijgG5wMNwCEAx/rFeHAnylgVIoCrfrTz7ABANRBT/9YBbprixsJ6lFBTwoESWCnUShfI3I++buyFc6QwCGOBgzuxQj1KIPZuxaRDEkP6kFG6GzkWZajJGIrSqJ2ojB6Bwqj9qAj/ST6Cq9gXuHX2FR/GydnfI+r83/E4cY76HGcQHP8Wyi070Rr/DtY7LiEntQTSA6djyTjDCQZZyLV1IsEyswM05AbthwVls0oCl+NpJCZiA+agviAyUgNmQmHcS7SKXEM7JH2l/M/g0c5ginlI1hrhyBolGVOIULoFuNBW7A8GHxKYQqoRVhgI8JD2mA2dcFum47avP1or3of9aXv4o15t/Dwzd/ww6n/wo39v2BPx01ML/4KPQVn0JP/GXpyT6Em8Q3kRq1GNpUrYbMRZ5yMJNr4swpktcmRgtj0cyTEGaxeCWoKH424rLfBqgrUjBBkMcHAcub1BqrD0dqrARjBRzk0YQ6QM3qIyiBiFpH6M36skilHvqJaXgV+2qP2nF/nNJx2WAZ+P2aCKACUo7u+aIdW+UKL0SzzZVs8SBfcT5cZVAkSAEmGJggyNlOcol8hAFIWp8wR6A7jNiRUmSSIIkQRJdkScw5Ia3yP4RHwFqcYtRkOpJWO1h6LWapzGmweCgAjvcth9ygVuyy7RzFS/ccjO7BH0u5LQhaiILgXlYalmGjejTWpZ7E64zSy/ToQPNKBXL+JiHGrQchoh/jikf/GC4YXMGU8BMCRQ6gbpMeYqgLZ8onRo2Yv3++srFFimBTH5DgCIHXFdJKhzZbNsxZR3koHHO/fIRvgIvMq5JnWoMp6EFOTz2Bl7kVMTf8UPUmf4njrI3y/6A/sbbyGWTlfYnvFddxc8wce7v1V5kw7yq9jd8VNrCu5htb0U2jNOIk5+V9hRsZZdKecREnMLqSHL0WikXfryYgImAiLyKpqFQh6VsJIOZhbkVKJUCnhwnaYtuWpGvixZeQjQZEtcpJUf3KkSlRVoL4U4R1fgZ4OcEqiNBgA++3wNXDr/1iATgfEAdv8fpAUQq0NbsNIrtUrQQWKylYpQm0gteccyNPhhj+fovYoWyZeoCq1jFUgteWUQObC4FYAk9g9VUl2dHxAOxzGXuSbl6HYtg5lEZtREbML5TF70ZT4DmbnXBBO5srSq9jacBcnpz7FmSlPsbHkCpblf4ue1I9RaN2B2ennMDv1IjoSjyPVNF9AL8EwDQnB0xATOAnZ1oUotKxGpX0Lym2bkRQ8DdEBHYjym4Aomv/SPdw4B6kh02HxJSWmHiavKqG6mChN86qAiaYOXtQ2F8PIgCfvEhh8ihHmXwlbcAMiQ8ch1tKJ5KjpyE5ajLqCnVjQdhaz2j9F39QvcXrH98B//l8A/xc/f/kbTi15gF3td7Cy/jIWVlzA7NKzGJf5FqqSdiI/ag3SrPOQFEa6zgTYA5ql+gymyoaLRWqSOXsdnSJxnpwJ6iRlfSNMEOQNigsNLjjESFlrWUe8qoPaAPANf9lfHvkxQU8HPvUYiNFDg/uB0HWkWVV6+tfK9+OjAkABxSFBGP6qBoCj/p/qT4GeeARqSXCyINHaY9UGa/NCrR3W1SBij0/weyUArkPZv6u8EDdSYagNfpVVoBGujM4cYuzPDuZ/CK3xyQMMHBUvAUl+I1U2CLfBXIrQHMFPTFTjBRDJD7S7l8HCNy6tnhim5JwJGxUYDHPxqkVu4GRUhi1EYdBMTLDsxLTINzE2dB26rDuR7TsJuX5TEDw6Hb4jk8QRWXHXVKVHsCPojSAAipCbJTtTqmxyMekAKAsRaRsTtQuK1AD67+XCSFcSicisQoRXo9juixFCQLeYIBSErUCJdSMqbPswIe5jbCu6jS1FVzAv+xyONN3Dzfm/4VDLHczJO49NZVdwevZT/O/L/4lzSx5jV9k17K28gddrHmBu4deYmvMFZmSex9zsc5ie+SlyI7cgzbwccYbpctFFBk6EzW88LDILrIOZVkuelTC4l/UDYbBrobSEnJGxQiJI6Eeqv9FJap7GikoWP3obrGaBXBypgbc6nKPqoKZXcwPARmDUBez6USlgg4FTLZ8IgKz+dLBjtacDoFYN9h+CoKLuDMj5VK6xUJykpaf9V4oK73bOkhuVCrSqhN27HgkBtCybjpzQeSiyrEKhdS3yrKtREbkLrUnvoyvtY0xzfInJmZ9hS801vN7yACcnP8Un3d/j9Yb72Fx+E/Wxb6I5/hAWOy6jNfoEqm2HkGFagkTDTCSEkEs3ScCOi478sBUolJthH1JCZiIusBuRNCL1HYco/3YkBU1FUuBUWH2aYPUjBYa64FIYPcnvpKyPh61vjtBg/N1zEejBBLxSqQBD/auEBB1p6kKczACXwJG8GiWZu9Fc/A6Or7wP/An8n1/+J65uf4IjE29iSfV5TC89i9ac91GTfgjNmYdRGr8D6baliDNRsdIBO11r/Brl5wni5pkxpNy4S5g6M6ZJMSNDQmuDNQDkI12jSWuR+Z3ewva3qYMBUIGgAKH2qD8nMPLrWdUNVIIEuoGvG/x95O/on9MBkDI4VekNSOBE0SEA6C+zveEvkvqiskF0AJQg9b8sRvSjB6dzBqhAMFgONcGsAgl+arWtXB/oF0YA5DbYX1yiFQAGjEpAIA+VGgzrGU7ZnHKSpnbY7JIvxGiLcz5MTpmwuxUjjFZZ1A07Z4kyJCtgIpK8xiLbtwuNpuXI9Z2KCdaNmBK9Dw6fdpiccuFFre8wu2x99cpvFFfpIqfRjBUp5mY7TFkPCcGsAsVKSquUxCkmWcsKURkKjMtkIpfNs17MEKK9CYATxA06I3gWMkMWoCBsI0osuzE29n2sz7uBTxufYnPJJawsuoDjEx9gbfkVzM0/j4V5F/FG6138cPQ33N77DG823sLusms4VHUPO+ruYG7BV+jL/xYbi6+i2/EZKhMPIjl8MWIM05Fk7BVirT2gDXZ/LXDHu16UBKGe5bB41QkZWFWCajaoArgJhJwLEvyY8KUBoJYhq2gy+hZYKUAGA+Bz4Nff/mrg1x+cruRMCvx0KyPV9qqv4wVD8FMVoMwOCYQkxMrnFQgOzAUHgJAteT8AamFPQnSXSFDmo9DRRFWAfK3CPcqEp5nOfGjDbOSHLZbM5uzwPpREbkJF5A7UxryGsYlvY04Wq/VzWFN5De9P+h6bKq7hRMdT7Kq4hc60DzAh6V0szv0SfZlX0B1/FpUR+5FrWY4UwywkhcxAQnAP0g2zkGNchGzjAgm3SgmmK/NERPmPFzMLu89YxAS2IzlkCmL9O8QZRuWDsNVV/obKHisLPq50gnbARw7doHMk+4Tpdwx/N/pVS+i7zdiN+IheJMT0IT1uI2bXncDJVXfxxd5nuLDvGT5Z9Aj7xt/CnMpz6Cj6BGNz30e94220Zr2HkvhdyBDp3kxEhnTCHjRB0usotyO5nKFHfowlIP1IlmkkqCuakpoHajxObcSk+HpKHSIbW1lQyHxOQFBaXq0lHgxgBL7Bz4fRg0Brj0ewWpSK0Q/DX+Hn1eFzHs4VR8rx/+Pfhr/o9SfBbNiLDEX3fC4PWLa8Gr9PkPTVAAwXI1SNBygAyKNxADUzhH4AlKMWIpIXoilD6B/IoaVCfqXxo1SGiXGyDOGSgRm0pKWMoFs0/QJZ/cUIABIc6RvIStHskoNoBjZ71iHRsxlZtLCn4oLcO49KOVaXAiR61yEnqAu5zOPwakGa93hJneOixeScC58R8TI34sXjNJSVHyU05BJpKVRDaKVDAKT3GIO+I2QJQO4clRRcHqgZmdIRswqUqkIAsAx2TypBaIXViljfCWKGmsFEuNBFkglcaN6G2si30Zt2DhtLLuOd+rvYWXEVq0su4sspP+KzGY/wRvtt7Gq6hfdnPMTjwz/jxOR72Ft+A4dq7mBb5U1sr7uBL2c/xZria2hI/hC1ye/CYVuDxLA5SAydhVjDNHEaifDnGS9bTpNXjdBjwrxqYXArh8GdNJkiBLrkKrUIlyMChKmyQNCBj78ngVCRj0lY5ht6gPYgld9gENRa2udaY93CqN/OaJCXm1SOao7o7RyvFiSsBLXDKp0UCDX/GwBR/9soAAD/9ElEQVRAvS1WQKi20crMQVWoqhVWbbCqAslho51TBoyu+ZLsR46mI3gO8kNXodC0TmhEmealMgOsiNyJyug9qI15A72OrzE55RyOtD/B4bYHWF10HVtKL2N1/hUsyjuP+sQDGBv9LtbQfi3tLPLM60WrnRQyHQlBkxEf1I3koCnyb7EbSAuZgcTAbrExi/Ibh2i/8VIBxgV0KJNb/3bYfJuk9eXyQwwRuMiS7BNliEADVDrDeLmkycckRBvYGnuXI9yvDmFBjbAY2hAZNhkJkQtQmb0DS5pOo73sQ3RXn8KmSd/h3bkPsK7xKnrLv0RX8SeYUXEO68ZeRVv2B6hOeEMULEnmXpHr2blYY5C7b61Uob4u5FmSb6mNTmhPNiYR3tzEy1ZemaQKU4DjEukSSFam1ZUJToy9FCDUFyHqUZ/9DVRyzz9XQKiATsLatKOD3wi6VGkV4eihQQKQw1/xVQA49CUvDHnRE6++4ImhBLaX/aTao7ffyJfU4FH+Mf6ll3wx7EVWgiomU2gw/MaaHf4olqASlakWIARARmfK5+WXGbTBEd4PNX9K4+fDqMwx8UKJGcgMVqAYzC0wWy6J0IxCEI1TR7IKTBR+oMU1Dwmetcjy7UQijUhdSxHuXCAzRNJsgkYlIcK1CCbnHFlYuAylNtEC75ExGr0mXSg2VudChDvnyMUzakgYRg4hM13LGNBaYbUM4fCdyxBaypMKQ1sptorMPk2TjZjM/tiOc0vt3SwOzdE+4xHtOx6JAZOQFjQTWVooekH4JpRFvIZx8e9jSsYn2F91B5+M/Qlby67g6Lg7eKfrDh7u+hXn5/6CnU23cWXnj7iw9CneqLqNY+MfYnfFbbzecBdP1v+GN1seYFz6cdSnfoD8yO1ICV+MlPB5iDfORKxxChLDporIPiakQ1QFYawEPagSKdUWI6Q1aCHcJEszg1bMIagYUTmvAh7ONMHMFgCkkmNA7aEAUC0v9JnPQAusV3Z/9XITQ0sdBOUmo2gzHKbrVAppobSWmBWgkljxDFqSDAJEvRJklapadbUQYStMErwY28rGPhsm5s6QVhXQjWxjH+qi30R33gmUR+5FQcRmVEbtRpPorl/D2Pi3MNdxHsuKv8Xx7u+xMPciFud8IzPcnqRPsL/sEWakf4rJKR9jRfYNtES9i3RjH9IYYRo8DfF0WQ7sQjKXLMGzkB48C6mB05EY0INo/1ZES/s7Fjbm8AZMRHxAJ2L822CRqp1B6SRuFwh9hzxGJuBJCLxrJkK4BJFtNv0Qi8VBJty3RnECA5ph1nKPHTHLUJ+1FzkpW5CVtAXl2YfRW/cZTi14hr3tD9BXfRmTi77A/q4HuLH+X1hQdgY18QeQHbEayea5iAqha02reCiyozB5VwkYc44c4JKJELdsBDOjRTiXXDixS6JiKkbb2j/fFqsbIReOis7ST40R0rLCDra40h5LhRiogd/zAEiwoyPV4DNcO/wzeWQ1+JIGgHR2GcrqT9Qd/ELtm0kZqUpQ/mMKhRUI6mWmKkU1RH5ZHUFuvRTtH1Tyh1eHK2p99S2eYKLzM8vWl5w/Vn6eFFEPt0pbTADTidLuw23iNEHZnB83fKwQRkbJ/M/qmiPgFzAyGV4czMtiJRrew2PgOtQmwmxWDXq2AMGPsz8uP3xGknOYjDCnHCS61yHMKVdZaouHGdtfssr5nHkC/Pt84XRTBMX9k8rPVbmP0JWD1ACmcNEINZIyOO8WsaqP95+I5MApSA6cDodxHrJCFyLLtBIVEW+gMuYwKqIOYn7WORypv4cVhd9gZ+VN7K+7g/VVl3Gw7Ra21VzHx2sf4acP/4EjtXdwpOEetpbdwJ7yOzjW+gzrq65hQuZnWFz/LRrT30GadSWSzPORaJqDuNAZiDVORnRQD6ICO2H1a4HFtwlW3wY1D/QoVf555Am6ZCvdMNthcgXJnWM1KBVvsswMU8w9WiWom5YOAip51De7BD9yKxU4PmdiqT/XWt+BalC1vgrwBrhkuryKW0U1G9QB8PmliA6CysNQLWmkDdbmgGqGS0szRhoUqEB7r3ok+nchJ3Q12tKPY9vkx+hIO4dJ+cdQF/kGGuMOoSnuTUzNOIn5mefwYc9D7Km7g1kZX6A34yzWFFzFuvzL6E44hvqoQ+hK/hDTU86iKHwHMkOXId0wD0nBU6WiSwzsEqceAmBa0DTE+XUi1k+BXaz/RET4tsDq3SCVYHzgRMTQGcanQcjaysShQHS/CgBJ6nYgxD0fFk8GfDUj1nc8In1aYPdtgt2/SVyvbQQ/QzvizNOQH78KjthVSI9bidT4dajMP4yeshO4svB3nJj6A2aXfoPe8guyCNnZchUdme+iLuE1FEauR4aFxg3UKrchOqhdJHr0LOTPx4RFg3shQum8LfSYTAFFAiHZBewgeMNUR1FldAaAzhOUm6Fmha+4giyU1IxQtcgatUWWG6o6fA4IBfDU2E6es3Plx3LoYSrjvD/+bdgLnn8K8MkX8w+JkAHqyDcMxHC2vjI01KMw1SPBbujL/hj6SgCGseQcEgTnYUap9kiBGUBn7fuwCuxfS/MXIQgqU0SKlglYnsNUULrHMFaACvwUSZopcgocaa/DTTGrQFaHDF1nyxzqnAbD6DT5c7bNnjIfssBpCANXOGvkwHWAic7KgWDqMyIB/uKITAfqBFhdimFyyoMnpVjDLVL1DaenmLTADFWxYrTMoki1INeMM7EkIdnSbYS6THrNhXtWSwiNOg2I8hmHGNkAdyKJWSBBM+AwEPwWIztsGYrtu1AV8yaKol5HQ9z7OFz7EGdaf8fXXb9hb+MtLCn5GktKzwvH76OFj/Dft/4bx7ru4bWKu9hXcw+7Su7g7Phn2Fh9A9PyvsKiykvoyD6J4ujdojml9CqFKoTQXsRx0xg0ScTyZu8G0ZaGe9ch1IMB3LSOJ7lWU4wIAGbCz4kgyLt5usjo/Eanw2tkCjxHKgDUDQ4ElDR/v8GKD1ZzBDJVHaozAIJ8ri899D8fPEtUQKiDq5oDKhAUwOunw/y1+hsAQGqY9XQ7peJJkvmfwY1Rp7mS5kf37ljfdmQZl6Aq8gDakk5ibOxHaI1/Hy1xb6E+5iBakw5jUvIxbKy5gotLfpEUv5mpZzA19RPsKLuBg9UP0R77EUqsO+AIXYp04yKkG+ch3TgfKYaZSA2ZAUdILxzBs5EaOA0pAZOR4j8FSf6TRSEU798lVWhiEBchqhVOCOpCNKMovWuVq7UGggRA5WxDSV+OAE6oewls7IK8mySGIU7+foeoW8wBdYg2diHNPg9ZMUuQHrUAWbGrkRqzBoVpezEu7wA+6LyPg623MangLBZXXcKMwi/Q5fgYHenvoSn+dRRGrhNJXLxxEuJCuhEVSACslwgCOxVaAW0SwxkqM8pcBLvzZ8uSw66BN0yV46LC3PXge46VRHuv8Ub1zI/+I0vIASst1SoHa92lwhfikGqDtUqvvwJ8HgAV3nkRAL3+HP6SnwwRh2kVHR/181yJOajSG/WyWkUrgFRlKcHNaWiI5ISw7WX1xx9I/p4A6qBVtLC7DXDRfL5UG8zoTNXyCrAxQ3h4BAK59BgRgyDOAUlREUG0VSpAfo5VIGM1jU6pMDmnw3UoM0dUC80gFYKs0xBKZbjcUEDoNzIJ4S55svzwogKFF8PoNASMSkPw6EwYnXLgzXZpeKRY+HAWqHzFVPCKn3uqRDJy8C8AyDmHay4cyYtgM7TCGtiIrIgZsHk2wubdiAhGY/qz/W1DnH8n4gK6kBwyHemMxAxfhnzzWlRG7UNjwnsojTmEitgjWJh9HnsrbmNf3TXMLTqHg6038HbHLczMPoe1lVdw88SvuHP4V3w67THerLsvGuGvO3/Ajrqb2Fh1A/MLL2KC4xQKo7Yi1donIJhhWYo082I1EwyeArv/eGmBrWy3/JthpEW8ZzlMEsZdqkCQHnOUzbmQMKycZAgcauapJIGcrSkvQDW343MuFkzuhVIlE/ykVaa+Wge4/i2v+pikaX3+p1d+Ip96Tgo3UGEOVH4D1Z/iBioxvu5czUcBPz2sh9tJLtVGJasIAxKgtSgDiwdngO1ID56NovCNqLa/hpqI11ETuQe1UftQE7EXjTFvoifjGL5Y/BjvdT3A/NQvMS35FMqjXkdL3FHMTT+HyYmfIS98LVJCZyLJMFOUJOTzMf40P7QPuaGLJMeaQEhn8NyQ+cgKniedAW+Q8QETVbofkwQDJiApaJIsRmhuSmdrapZp3sCblVTsHFlQzUJZH1Ug7EDcC2H1qhUXcotPLUK8y2D0rUJc6BSk2+bLSbXNkzySxIjFiI9cinFZb+DczB/wesstTCv4CpPzv0BH9sdoS/8ATckHURGzBUURq5Fmno14uuQEdiLSv0XrIMolfS4ucAJiAsbD7F0tEaq0zSIwU3/Om6fwBEfHKwBklvDIyH7jWwLgGM3JWVnZD2R/KGdn3dpKaXoH5oXawkTrUv/aAtOxfgD8lIu9VIBDCYAa0LHNZUWnwE8DRB30tLW0Xs0NDCY1QqL+sVYdkv9HBnc/cLI91gFTa4MpaaE7NKkw1PGxDWbVxipPliCc3Y2OQyjdYUaRB8i2lnd9i1RvBEjOBgmKJE6THmNxzZbqkcAnwMqWVfzH6CbBsjpcZkI2l2LRBvuNSoHfqGQhQQePzkCUWzlMznkIHZML7+Gx8BF5XqJcbMpKW0XruY5WulUepZ9NRXjwOHz47gNMbDqIRNMsxAV3IZKaY++xsLEK9GmS2Q7bm4TAyUgzzBXtZ455NQosG1ARtR/dqZ+jM/0MqhLexdSMz/Ba5S0szb+I5UUX8OnkH/DdvN9wZu5TXN35DIcW3ca9D37GnT0/4JuFT3B6/FO83fAQa0tvYEXxZUzJ/BwTM06hI+cYHPaVSLUsQYZ1GdLMC5FmWYQk02zEhUyF1W8sooI6EBnYDqNnlZgB0DmGd3STRwWMzNVwpYsM54JZ8KH/oeiGSS7mQiG+n/CqqzU46A51LYfVoxqeI5M0E4QobVGit8T6RnhgUSLW5lrLqy8x6Djt754u/1Z/RagvRLSNsAI/jRIzyB5JJ0arDbA6CgATZYPPGSBdgVgBUrtNB29SYBL8u2VGmxu6FMXm9Si1rke1bQfKLdvQnngU55Y9xYXFz7C/5hrmp51DZ+JJ1MYcQmfiMbTGfoDWmA+RH74eycEzkRQyDYnBU5Fm6EU+Se9hG1Aevl6AMM+4CLkh8+SwGuQGONavQxYeXITwJAR2ybyQLTFpL9wA0+E5xKMCgW7FCHEvEz0wAZBuPwQ/zgN52BKT12j2Zu5JjQStRwS3Is0yW4AwhaoO+wIk2hciIWIxVlWexSeTf8DmukuYkncWLY6PMD7jGJpTj6IsdgeKItfAYV6A9PBeJHAJ4t8Iu18zLGLYWopw7yrEBbZLFWinfRdvqFzYCFGazIIM0WMLAI6O0TKeldO6OHyPioTzSLvkefC9MPovIKiS3wZ7/KkqUBQkIsFVhswCeq/8pQKUTlczcXnZB8NYAQ7hEkQDO2lnXw7AkJf8MORlP+if16s42QJrQKmvqEcRzGS2p1bVA0uQINn8EgRVS0wJC39Q/sAhivyoOTwID1C8wiwCapINLBWgan/JDQzhG5YVhGz+lPyJb3oqR4I5mB8ZJRvdkNFJAqScGUi7y4rtVa7YtRaYbfZwbpVTEDAqWWaAIWOy5AIJGZ2BOI96GMfkwms454vKIEFa4WFWLVSFbTDvRHSr5UXLvNpoiSL0dStEQ/0OJFi6YfUdB5uPAj+r91hE+LQoaoPveMQxDjN4JtJC5iGbms/wdSiwbkJp5F70pJ7DzOxv0JByAnNzv8b+uttoSz+FWVmf47OuH3B1/j9wc9mvuL/9F9w5+Du+3vsY57c8xL3Xf8aZSY/wbvNjbCi9ibVlNzA//wLakz/DmonfoCh5PeJNC5AQPhdpliVwWFch3dKHtLCFiA+ZgYiADvGcYzSksoivETUE6TFhHtUiEWOVQVqMNwGQKWSj48VJZoAOoxmiCgePm1d+LlaWRcrYQF+K6IuSQe1t/4xvUNWnkZ2dh9oR5OmAt3MCnIcObJf7Z34aAA5uf0lp6idG9wMgqz96OMZJAh5DthgOFezEjX0OQl0ZtVoOmzvb4FYk+HNb343UkGnIMy1BqXUjJiQfwqGuq7i99h/YXn0FR8bexrTUT7E462u0xb2HKakfY1L8p2iJPIaK6B0oj1uPhIDJiA2ciFzTYoyN2Yty0zrUh+9ET/wR1JvXo8SwFEWGRUj2nyT80FgSoH3GIdJ3rCzMmByYwHmtN6usCpnTBrqWIN7Wg7SoWQh0LVUzQVl8FIm22VszfJBZtEeRVGbUgYf71omELTKkHebgFkSauhFnmY0k+2Lkx23AB133sa/5OuaVfIGpBZ+gPvVt1KW8hZLYXXDYl6sbJ12ygzoQFdCCSP8mAUAbjWR9a6TSjAloRVxgByJ8m2DxrkE4rfw9SxDMeaXILkm05/tHk8yNIhBGKyMMugFJVahA0GmEyvtgNThKS3iTKEyyNGRBqTJGxOCAWCQAOAj4BjlX6TEeEuVBAHyRAPiC95/94PeSv4Dfqy/64lWCoBxfAcLBLfBgZrWwt7XBpL6p4SHgCQiS8jJIzMyqT5/9EQBdRA3ClscsrHAvaVe0+Y12F/cYzqUHXWISpTVm9SeeYMNsQovRfQMZohREqgY1pFRtaF5gbF9lmzuE4mkFgCGjMhA0Og2eI2LhOzJBliAExSjXatEGuw+Pka/V2eucU+mcQFaBQorm7Ers3KO1XNpkBHKJ4J6HEPcimDyqxGTT7FUnABjn34VYtr/+3UgJ7kWGcREcpiXIDVuNYutOFEe8hu7Us1iU8x0mOs5gadG3eKf5CWbmnsfSvAs41f4Yh1rvYFf9LRwefxf3X2ML/AtOr76PCxu+x4V1j3G65zH2197G+rKbWFF2TcCzIvENpNqWI82+FInmuUgOW4RM60pk29agKmabWDBRKmfxa5GISCuXIiTc+jTC6t2EcM86GNx50eXCz0lVgPpGWDnIKNMB3UJswBtQtcS6vlefD+pg1y+Xo0GCgJr++Pysj18zZojlOfATHqAAnQaAnC/KowK//xcAoyTvhMDnSw7g6CQhsRMAg5wyJGcmzLUQZnJK3cpg86hEhGcNomleEdCO7NDF6E59B7vrbuHMjF/w2fSnWJrzNeZnfinnUO0j9KZ/ijLbmxgfdxxVlgMosq9DeexaxPtPFufv5ICpyA/pQ4lhOWpDN6M34SjabLtRHboK5cY+5AT3Ii1wClIDe0QpFOXT0j8zjvGbAKtXozajLYKfcz7SYnuRm7QY/i7Kz1CNK3LE8ktZgKmgJHoeEgClspdKULlDhwfSHboNGfbFKE3YjiPtN/DZpJ+wqeJbzCn8AhMyj6E6+ZC4Q2fY+uAQY9RVSKN1f1A7YgLHIzqgBRF+zVLtRQY0IyKgEdEB42RpE+XXIjNBC12sWbnSsl9biASQt+jENDs1C+SjpAD2u4Vri5F+RZDWEvfPBbVwc4m31EFQzQOfA0B9tzEIAAd2Ht4EQK8/h73kq4GdH159yVcDwIHPESDVylnb+mrtrE5p0S1nlHvrgKBZFy3rR8jPg/p3ujfQ34t6YLasUgHSRvuvmk7hA0ZremDmDXDBwQqNVSJt9BMROiYN4UyJc85BmFMWvJhPwQtlqBVjKGOTuwVb4TCpLMKccxDjXi5LDyoKeHEQABM9x8LhO0laY0XfICdQLT8Gk6JVziirQG4uOd+KkWQyD/ICXTJFoG5wK4HRvUwtQ7yb5E1MEEwI6EFqyGzZCuZZ1iLPvA75lq0oitiPutj3sK38Ad5p+h5dWZ/hQMNdvN/yCBvKLmNT1RUhO/fmfokTPY/x1ZJfcHPfTzg66w5OLXiA70/8hgvLHuPd1sdYXnwF07IvoM1xAoXR+1CZvhf58euRbluBBPM8pIQvQo51HYrsm5BrWQeHqQ82/3YYvKtEamXxaZC5oK5GMHlQ8F6EIJcC2XjLHZy+gbrllJgNkPGvZXr0m6LqYKgDoEZk1m2ttKpt8McDZxDnT1t66ED5PNg9/1xoL7oaRHuP8D1DUw2fUfECgMrMIgXBTg4YOP/j+4b2Za5FsHqUwuJeCqt7BWK8G5Dg34Hx8QfwduMzHGp4iBtLfscH7Q+xIu8b9Do+x9SkT7Gn9C5mpJ5EX84XmJ7yGQrDtiM1eB4SA6YiLqATCf5diPebIFZoeYHzUW1cjbKQVSgL6UO9aa0AYC5vigTAgB7JjInybUUU82NIgfFrR7hnvQI6yTYuQoBLAfxdqADJFy03N/UEPndyNUfTB1EdcgS5kOB7MsSzGBb/OkSGjEN4QBMigjtRHL0Sb4+7iaez/zc+GH8f8wo+x4TMk5iYeRwNqUdQHr8TadaFyLItRUn0OjjM85DI1LzADsQFTUBMYCsi/BsQE8iKsAHR/uQutomc0OZTLwAo+SGiFKH7jpolcztM5gTjNAPdM4Tu5MFuSubJGqtg0PZfCPNyBpYjqhI0YtSrNEDQbK+ECsOkSm3299cQN20eOOIlH84APf/kHwx50UcB34u+/e2vOn9diqhKkNWf8u4iqJHTFyKeXU4iamY5GgjXESQ6K40f/1x8vnTba8rhhtMWO0zlBYjJIZ1hbJqltsqj8JANnrJZEpCS7OAkCUxS/C6aJsQg2CkVYU7ZsLkWCAAaSHEguXlYhLZKV4egxf9ItkQBouONgx9NUTljHMUQpgLEejcgcLRDvjfbNLbj1J6OkBaYc0BFjFbSOI2uwRkYZ0zkyAkROhshroUwupUgzKMSNq8mRPmMF6qDiNyDZyErdClyw9cg37IRBbbtKI18Hc2Jx7Ck8Dscrn+MbQ3fYX3Vdzje9ghbqq5gY8UVTMn5AstLLuHU1Kd4uv93/HH6T3y29AneGH8XD976Db+e/wc+mfIYG4pvYnHBZSwsuoC65LeRF70bmZHrkBW5HlmRa5FhW4GCiC0ojdiDQtsW5JnXItYwGRb/FkQGj9eoMQoAo2ilRQE+q0AXVoEZ8HFiG5Omtt9chIg8TkuT09Uhmieg7giiV4G6W4wOfPJcc4but9LSALB/EaKBXj8FRv/7gwBPB0Fl5qqBX//2lx6OsQoAR5P/x+ovDUFjMsQOzeSSj3DJmmGeM4nrlYilzVpAJwrDlmFbxU1sLrmBfdW38N2MX/F67W2szvkGs2him3ceu8puojHmCLYVXcO63O9QErZDFlxcajCknuof2cb6TUCG/yQUBPWiOGQhioPnIz94JlL9upDs24n0wB7E+bQpzihlcOwcRBM8Dkap/sjxo/WVToFRVl4krDMUnql4CgAT5BAQ6YLNiosAxEqQI45wvxpEBLWJ03VXxn6cnvA9Pu/4AUdabmNS9sdod3yITscxNCQfQkUcrbCWI8e+FAX2Zcgyz0e6aRaSDJORGNyNhOBOxAaOl9Y3yq8ZsQEtiPUfByvbX89yGAnY4rRDyzHSqpjUl6XoMc6Z8Gak5qhouYnSYVo3JJbt/ShlqaVTnvqBUPiCmpvMq8QfFl2KfifRvMLzG5j76a3v4BZYo8F4/Dn0RS+88qI3Xn7RB6+86CNtLys/fQaolhiDFiIaABJxOcNzFT8uZVgoej4BQL0d5hxQtcqDW2CCIMGPh1kB5PwpAFQzQLlrcxEiGQPUcZJ0HAd/aXNTpeX15fZRcyERQBuVBDMt893yYXXNg4/I23gBMUtUbQz7qwr+W9psiPy/YKd0mV1ZfIpRnbgMAaMy5M9YeRrHOOA7Ml4NYPU2WOMEikWWFuzN8l3NxSiHc0gAkcFVAaDVqwER3i1qC+zXhZTgWXCI19ti5Jk3oCRiN0ojX0NDwnuYmX0eqwtv4WT7M3zQ+giXen7GW+Pu4tiEh5hd8DXearuDY1Pv4fbOX3F3x8/4dsOPeKubfoFP8Y9L/4Hzyx9hZ9F1LMi6hNVlVzE99wsUxOxDZvQGZEdtRHbkJuRFbUZ1/EFURR9EvnUzssyrhB4TY5iCyKBJsPIN7NustcLNiAxoRah7hVSBMsgelYLIwFahOZAHSWK0RAPIm1dLlBPGv26JpB8d8DSw63eSHjA25Rtfp7SotnjgKPDTQHBQq/vcGcYzoAVWr2OMAKDc6Oh8PYZ502kIccqE0TlXKj9WfREeVYj2qke8z1ikMFkvoAdTkz/AhuJrmJf6OT6YeA8fTLiPtXnfYXPBVazMuogd5dcwy3EKRbZt2FZ4DUvSvkGt9U3khC5TW12/DnEAEjK891jEeo+Tk+w7EYm+bRKWFeHZgAgJz6JZRguivJokO4aHdBaLV01/ChxtuwJd8+Sw+gt0y5WZn7vQSxIkVJ5AKOavkhesnLDDvUpg962H0atUKDGJxmkojliHiSmv47Oup9hUehmL877E3PwzmJz5MZqT30J1wn6UxW5BUdQ6ZFuXItO8EFnhC5BpmgsHnaENU5AYPBEJwRMRF9iKpOCJSAnuFsaD3bcOYZ5lYjLBIC5GaAqjQICPjtzq8HrhgkvNklUXQUNVXvveo1kI8TXWb4iqWxTsoISOTjLavkEHv+fnf+o8D34aD/BFtsB/9/zzVQ0A9TOUZOhXOBdU8z+dHqNzA/X2l0DnMdyCILrA8gekwYG0mfpqetDhEoQVo54Cz62sFo7iKptZFZJOAFSOHlyEREnOgK8ktiUg0IlGo5zXOCQbJJSZtqy4ONwWPz86SqfAwo3laG52VXWgLhqbLEo8SYzWoh+pDFBVAa2tVCau14gkqQIDRjvgPypNOIFG50xtnkXpDnmBVIioKpBzQK7tJSeELxbdpDWJVYBTDkJcihBKW3zP2v4qMDloKtJCZkuFQADMohTOugUlkfvQGP8eZmV9hd7Mb/Ba1QOcHvcDjo69h3UV3+KDCQ/xdut9bK+9hQ2V1/Bayw3c2PozLq3/CTvrb+BQy308PvEf+Pnsb3i/6SbWF17B7MwLmJn7JepT3kNV0hEUxu9BTvRmCVMqj3kNxVG7URq1FxXR+6QtTgrrRVLYPMSETEZU4ATJEonwbYPdj0DIN3Q1AqimGZMuhg/SDrPt101htTApJXmiTE7zCRwEcgr8VFXPN7qSRmlfM9hZWm+ZNSduji7UxldVezIjHgR8XHAo2Zt6D/G1luXHCO39obW/avbH9jcDRqdshJH+4laECI9KxHk2Is6LMatjkR7QjbygheiJ/xAL0s9hddlFfL//dxxovI2NBZexIudrdMR+hMlxp1Bp34/aiN04XPkYC1Mvotp2ELmhK5EWNEN4fvG+HeIERDlkpGejACFDsugRydxoyiXFjMG9AhGetbB71gopmxkytFCj2wuVHzQ+5SxWUV+yYfVvEFMEhqF7OCWoR631ZWXFE+pdAIMnHYnoGViGUO8yhHlXI8+6Am0pb6LYsgpHW29gd+1dzMo6g9m5X6Al+W2URe9AcdQWlMduRXHUBmSYF4p/YWroTOSEk741H+n82DgZKSGTkWLoQZphKjIM0wUEY5lj4lWFMGataFUg54Cs/gh8fgxud2EnoTwEWQV6jNKq9VG8YUXDayTHF3x9+R5QaW+SLEc6G9kdFFWwyNL8RxUAsv0dAL/BS5Dn+ICyBPm7x5+Uwb3yghdeZRtMtNSWHgTCIS/6ah9rlR9XzTLfY0VnhP+oaJhcMhDolCRAxpke/b2Ujk9tgdUMkDM/tfXlEW9/7Zchb09Vf1ahucgWmGAlM5s4+EnLkoJgztZccxHuVow4ryaY3YqkMmP7S7NU3UHa6OSQVpgaYP9R5Oqx6rMM8MFGRAvo6U4h9P8TVYg2HA8alQGzMw0WymBxKZVAdtJkPEZGwHN0dH/7q2aAisArw3wx5qTSgAFDSh4X6EQ/wBKEuVfC5tmAOPoABkxBKknQoQvgMC1Geugi5FvWozRiL5rj38XszHOYm3UR28tv4EDdXRyou423m+7haPN9vNN6F2+33ZVkuN211/F60w1cWvMUe8dex6qCa9haewu3P/wVl1c/xommh3h77H1sq7+KttRTaEk7iTbHKZQnHEKmbSMybRvgsG9ERfQBtKcfR7plGTIjliHHvhJpYUsRFzIF0YFdiAyYgAi/VtnwEQBjg9oR6l424Kc3Jl3oJCQWK1sw5QTC168fBPurQXU8R8fAzzlpIHKzHwAVOPZTYLTtrg58+tjjuTmf7kat3ThVB8HXmfNiBX7eIwl+qvpj5Rc8hjkz2QjXwM/mXooYz1okercgybdVHMazg2ciN2ghuiI/wLKs7/Dx4of4/335/8V3s3/FzuIbmJd2FmOj3pYAq4Lwjaiybsf2optY6vgWxdbdKDCtRGbwHGQETUOKfzfifFoR7a3iURMDWmH3qpW8mHDXMoS6Fop7OLmT4e7lwke0eFTA5lkjTkKc4XGxJr6N5PpRq00na9mqZsJbKr1k2c7rsz8xfyXVxzlDcmDoGcgkN6tPLaIDWpEXvhBZ5rnCAujNPorXGm9jauYnmJp9GjXxb6A8ZieKo7egNHY7cuwrkGSahRjDJIkPTTfNRGYYIzJnIS10OtKMM5BOj0PDVKQbpiHDOB3poT2weTfA5tMAux9NHIpFYcSWnD+brzPtyJQBr1qk8bWKkWxhHzFEUfQ2PeqSnZyq+hRvWGzvqQjRwU8I0Prcj4A3MPt7vvrTAVIDQLbAr77orQBQWmAfmQkSAIUCo0naeAhq+maXxOVglrRj0hVg8Q7P7av2g/GRcz41J9TBTwM8blg5O2P1J8aoqgUWc1QNAL3kThArsZUMIA9xzYHRrUC4ZTHe42D1qBBrejo5B45hG5sq7TEtsSJcixHrVo0Er1qEOmdrZbRdwr/55re45CFoTJpUGaw0A/iCsDoYlYzQMTmyDY5yq4HdtQxBozLhwXD04ZwJKuWCbpbAGaCeZ6GHdJMXKBkbnDORi+VWgFAaIngxx6RdBuJJgT1ICeabZj6ywlYgO2wlyuy70BhzFHMzzmNr0R2sL7yJpQXfYU/1LXw98Ud8NelH7Kq7gV3117Gs6LLkhBwefxufzXmILZWXsSDnIpbkXcX66it4dPxXfDn/ET7tuI8bC3/A4ZYbQquZmXcelQlvI8u+BVnSCu9Ea/oHmJT7MUpjtiPdugxZttXIsa5FahiH3b2IDupENAOmvOtkoRMT0IFQj0qNEJ2l9J5UiYhlFjfD1AqrtDxphylZlJyOAd9Axo/6OjGMSg29dUfpgepQW5wMprZoSxUBOs19Wp/zDSzM1E1ucOXHDoLgF8D3kSw+0mGUhMECWBmx6lGGSBpqeDUi2bcVGQGdyAqaioLQ+ai37kZP7HEcbL+FZ0f+wO8H/sC33T9gc/5VTIo7hsbI11FgWQNHyHK0RR/GxsIbaIt5H/lha5EZPBepAVOR4t+DeL7uXGp41yPKuwF2D4JfFcLdysUwgyRsmmcEOmeKk7gCwQqYPSq0CqoEBnfalanKz59+k+LfSG6dUujo4KcqP77/mE7IWXQ+TJ5FCPeqgMWbrIQKxPiPQ2JgJwoti1ASsRYL845jb+1NTMn8BBMy3kdN/GuoTXxDwK84dguy7MuRQPpLyETRkCcYupFmmoWMsDlIM81AUkgPUgzTkGqcjozQXvEuJBWGWuYI/3GI8G+VSpULQm+XFLiPiYOXGCUowwS1SIuTgke6MhY/Mkrhe4AFhoq4dCaeCL9XcXudhoVipNDwNPOD5xYfA63voM3v81vgoX/3/HOIDn4EPu0I+GmVn94Ck/Qs87yhIRJZ5z7KDntwIxKtPZoVNt+URGr+gAZ5dB9JNQZnhOqwxQ1yTZM7tQ6CPCo5XnP4kDkgK0DVAvs7pSHEtRhmjwmI8GkVdnskKRoeVTC65qp8DvL5SGh1SkeYSy5iPCoQ51GNNO82JHm2SKSmP2dUIyiZy0GaV7tsfEUCN4K5I6RFUBuaiKDRGYhwoYtMmRCig0dlSlnOykPfSgk5U7fJp4OM6GB5oWuRjBKtqTTCBAkDA909a8UOi1Ir6j0TA7kN7kWOaSXyzWtQFbEfzbHvoi/3IrYX3cbqwmuY7vgKm0tv4HTrDzjf8QPeH/cQhxvviRHq5UU/4OmW33B+0WNc2P8EeyYzT+RbLM6+gt3dt/D0s19wZsYDfDz+Ab6Z8gyXJn+P7RXX0FtwDk0pJ1Gf8iGa04+jI/s02jNOoiHlCLIksnEZCiI2ypaYPEGCYExgN8ze9bIMoUJExPhuavtI0wQufQiA1HqyHSa4STUo5qla2LpmU6+MCZQ/H9tlKjT0llgXyfeDoN7q9ld9Cvh49AWHAsGByE69ytfbXlZ9nPPyhsf3iME5U0YoZtci2NzKEelRhVivOqQI+E2EI7AH+SFzUG/fibbId7E474wYT9xd9iu+m/YE71Tfw7L0L9ER+w6KzRuRYVqAqsitWOr4ChNiPkBe6AakBM9EchCrvjYBv1jOf72aYCMjwKMGFrdKCcsKcysRv0i+P4JdchAoY4V0aYctHpVipsHn/PMQ1wIBwCDJdqbJQCb8xmQiKngcLL7VMpvl+41mHDzcsIa45kkwV5RvPWz0fxQfwUIhLJOmUhi+CEuyzuBA9X3sqryBjrSP0JB4ADXx+1EVvwdlsdtRGLMB2fZVAoAJNNMInYIEQ5dsgtNMM+WR2+C4oA4kBk9Ccshk0S1H+I1FhF+LgB+J0gbPIvhSQeScolWpjJAgACYp15jRXFANACDlrJz96RGXAoD9gedaipxY4CsyNEUYYs4iZi4aCArheRAIapWhBpJ//NurGgC+MqgKFAActAnWN8BiiMC2lrO8YaFiXWP0zkN+ykL4umSIiHngh1T+XuTmKOsrk1SH7tpWVXm7DQCg9PiaUQF/aZ22wJaUAJIRuQyrZlyGw7xM+FAWr2pYPSqFuEoaQxAJrcLpSkWIUwasDFB3L0WCVwOSfcbB5krH6BJp1cn/S/GYgIkRe5Ds04qQMZnSFrEtltnQmAwkeDRKaLrfqFR4SgiQ2iwSAHVTT8VLou6VmuFImHxrEOCeKS2eWulrKXGa3xyDkWwetTIM52ZP1AbBM5FtXIrC8PWosO9BVdRrmJB0DPMdX2NO9tfozvgCs7O+xaaSOzg57jHOtj/Fjoqb2FZ+HW+23MePu/7E050/45dTv+O3W/+JfdOuY0XRdSzMvIT9M27h9ts/4p3mu/io5QG+7n6Kz9ue4nTbM5zueoZtDTewtPhbTM87j+a0j1CT+A4qEg+jIGYHymP2oTRqF7KsqyVUiQae9KKjXlhAkGac7mXSlukpc2IIwZuI/F8SAJVTtn643VNAqAKXpELU7PRVhgfngQQ+BXT6LFABoF7xaeCpgZxacqi5kag8ZB4cI0sPznVZ1fuPIkeUqYKc+WUhzDkfCf7NiPCokMqPwVpJPi1ID5iIzMDJyA2ehkrzajRHHMT0jI9xfNpDPN34L9zv+x3H6+/hcOVDzEj9GI1R+1FgXocpyUexpvAi2mLfR6llO9JC5kqVTwJ1rE8r4rzbZOnBXGgmA9rcaxHuWgqTa7Hoj0NdiyVAizkyHCcQyELdCgUA+Z6hqxD/j8Wyn5ZdHlXyOYJgCD0MqbZwKxBHG0r7pIoksdutQDKp6XHIE+rJsKcyWYJQtka6isM0G4vzToqb0OLcz9EQTxnmbhRHb0RV3C6Ux+0Q7l+6eRFSwmYjy7IA+falSDHNRLxhEmKDyQdsR3TAeET5tygnGznkCLYjUsCvQTNMzZMgKhVIlaqWNDoAipdmvKoAaYcndDd2BFx86O2vOgNZIoqCp/sIuo2wwHOUVVysBvh/A23w4LZYLUm0JcgQLkFkBuitKsD+5YdWAfZvf5UrjG5ayB+EFje+3DoJd0eVq+zXOe9TvBz1A7IFdmO7K3y/cC25neCnZn96C6w+zzlglLS/BED/MQ6haHSUHUFc8GSEsS0gY9+rGnbPapjdixBK81GXbGmBedjiGF2yEM6NsHsxwl1yYSPHi1GBLgWwO5cjzbMTaT5tYqjKr/XnCyGW+2lI9WxFvGejVJdqlsWttNKSsk0T+RZfHLbVzuQwxcHLKRVuDFQXE0hutVSgECsjscd3zpOEOLM7s0GapBJMD6YedIEEI5XZdqEiYh9qo99Ea+IxdKWfwdTMLzHZ8SUWFFzCpsrb+G7ybzjT/iPeHHsLi3K/xe01v+Fm38841nIP/7r233hy7g/sGXcL+5vvYEbyBRxb+wCfLLqH18pv4p2mh/i44xHeaX6I8z0/4vqMX3F5xo842fUEU7LOoSX1BBpTP0R53JuojHkTnY4PURK1Bw7zcqSEkvzaLW9om2+z2DKZvWsQRgcZWmi55KmLV7OXYtXOOagOgvRN5KOy06efoPoclyCyCBnUxgogDqoC9Tmhii7VQe/5o9pdzo+0GRIdfqT6S0bAaLIGMmBwypLq3+JaCLtbOaI4SvGsQ5LvOGQEsvKbhLzgmSg1rkSNZT9mZ57GpfU/4+nOf+LnLf+Fg3U3sT7nEpY7vsKS7C8xNekDjIt+E2tzvsPM5LMosW2Dw7hALK6o6kgitSWgCxnB08WZJZ4bX88miUhl9ce2l+oTzv4IXhwjEPwCnBwwcobNG7xHOULdigXwjAKKZcJNJGgaXYoR7s4WvhpWtwoYXXLFhZxGvAbJw65BolcrojzrpMqUit09D8EeeaInDvetFYOF6qgN2Fd1G/OyPkNZ9HYURW1EWcx2VMfvRUnMFuTYl8sCJC1sPvJsy1EZtxlp4bORYJiC+JBORPBmQomdX5MQn1lpRvq1iJEDq0ALQ5w8S2VbrStBRFEkEaWcA3Jezg4sQasAubXn667whIWVDn6UzA5UgFqKnFjqG4RP7DnSrln4qWXIYPB7/rFfCeL55ysvcAniCW6DpQqUCnDQ8qPfe0tXf5Dzp7S1zF0Q3heHz3L3ZskaJt7+dIZhJUjaC6tAqj7cCH5SDSrt73NVoAaGSgpHAIwRjp4/Z3uSsEbr9iIYpCVg3GS+tBBh/JhtpjMpDQ4EURUyJlmeW9253SuF3b0YNrdi2RCbXQrFBJUD8Ej3GglJZ9IcLxTG+gWOSUeiZxNSfcZJBcFWSmZV2oXGi1IZgGpaVJn/RQkhmo+sCIUXyMAg3tEExLkoypRK0OhShDB3DrgbJRwpJWi6uI8Uhm9EoWUbSiL2oi7+HUxMO42OlDOYlvUllhdfxcqSmzg36Rf81PcvnJ3yFHNyLuDohLv4fOojfDj2Pn488h949OavuLX3J5xZ8j3Wl13D7s7r+P3Kv3Bs1gPsrb6Fg2PvYEflbWwpu4N3W+7jg/EP8MvKf+C1lusYn3AWXY6zYq0/Of00ejJPoiRqHwqi2A6vRlroXAnpjgnkUkQHQRqpliCQ8yuSW50zxCiBICgt8eBQJW1LLF58kp2SptGcVI4sK0AFiGpeKOAmlZ16j8n/P1tmLjekyotTm3vtxiTLDt40pfLjQowLD4JfukZ25sY3T7qBCPdyxHjWINF7LFJpfxU8C0WhS1EZvh2zUz7FW223cXfrf+BS38840nQdN+f9A9tLrmBW0il0xZ7Evoo7WFt0EYuzP0NfxreYmfSFLEJSQmYgKYhk93Yk+rYjxa8DCb5tSPBpR75hHqI9m6UFJgAaXPJEgxzkxDm6Q1smqTRBE7fS3jWwuJfJc5NbsVR+vOHLx+402i0RkIz0rEGEezWiPetkjsmuiG1vivcEpPhOQLzXeAFUf9cM4eHRJIHzOJNPtWTEZIcvwNbiS5iadgxVsXtRHb8HlXF7hP9XELUGORErBASzbRyNbEBexBpk2hcgOWw6ooMmykIlKmAsovybYfOuRZhHKcxelYjwbRSFSJjI94pVAL3kL9Nsl2l8TFBMQYBzKoKdUxHANphSRb4HZPGlOkIBPm1hKg7yWpCSuML0d5hGjHmFRiyKD/hXAOw/L/4FAF99wePPV1/wwssCgqwEVRs8GAAHH6n8NADkDyZvUOHbkXKiiMxEZ3F7GUYPL1aCLFE16yuhyphkC0wAJQi6DNWAUOypVBgSffz4n8H5jZ8eM+mSJTZMkrnhTDBRsZNG1zyEuGRpw+1MGJzVLDDEOR3hrnmwu5dIOxzNXA73cphdCxE0OlXaIotriQAhLw5WCbw4DWOykO41XqoE/n6cQ6qLMEYRbgcpF3R/O9USq8Pnyt4nEm4y40qAH6tAyQnJgcGZ4E16TCksHjWI8G5CctB0ZIdyGbJKiMnk57UkHkdzwklMTDmLyRlfYXHBDbw77gd80fMjLi38Edvrr2Bh4RfYV3sV9zf8gf/85H/h2Pg7uLTiB/zXp/8LX6/9ASdm0zDhR3y+6Qn2NN7A3vrbWF9yA1vKb2BrxU1sqbiJK3Oe4eGKZ3hr+m2sbfoGuyffweHpT9CadAK1sUdQGfMGiiK2Is+6Cgkh0xFFrzq/8cIPtHg3SBoZW2GVKZKLIA7puR2WDTHf5MkChOqoKpuLM271JVpUUubYFtOoQM3uBo4iqrM1omxRNvY0MxipZnskNfuMZIvNzTurSrIGEhT4SeWXDoNTplR+nA1bXUtgdytDpFsFEn3GwhHUjqzAqWiw7kST7U2syDuHD9oe4s7a33Fm5vdYn/sdthR9h8szfseBmuuYmvgRWiLextyUs5ifehbLss6jN/FLjLUfRpZhqXg7JtPt2a8dMd7NiPVqQaznWMR4NCLGc6wsP8LcisV4weiSjxBnzv3YfTgE/Hj4HmF7THdqzgBVomA5bB5VsHlUI8Q5H3at+yHYxXg1iHSPAJjlNxmJPm3CZ0z17kSCz3j5O4ESmJ6GAPcsGDzzERvYjvSwuQj1qUW5bSXeqr+FZdlfYELyB2hMPIzi6M0oilovUZiFUevkFESuQ0nsDskIzo1YiXjjZCQY6QbD6q8BkX6NiKAtFuk2HiWqGvSul9aboMt5MSM7hRAtRGi2wwynojEF3Xn4+hJPWP2R96cAcGCsxupvIEtYqkCZATJDmJQYHoPmTUBzVM0I9S+zwL8AoMYD1ACQYPjcEmSQM8ywlzUCtPTdpLWEqaBsuqUM5bKD3v5cgGjraa0FVjIVJX/TQVByQLSjAyHVIJTC0YKKQ1BfocCo7SwvGF5YARI5maplOWTJrMNA2yWSLUlqdc2W9pfVIIGQd3yCGykPNrcSueuz9aHjC12gg8c4YHLOl/lgmEu+0G1YNXD+F+ZSpPiCWuvFyo+tueIWDgAgFyFcitAcQdFiaOnE6pAzDA72Y6QC8hudhiCnLHXX5xvfOUcG2ya3UsT6dSI1ZA4coUtQaN2Eyqj9qIk5itrY99CZdhYzMi9iTdV1LMu/hdmOC1hfeQkriq9ife017G+/hR8O/Avfv/EnLq/8EdvKruLT6c/w48E/cXPbr3h36h18+8YP+O7gM+yuY1j3HexruI0d1TewrfwmDtXex/2lz/C/rv8L//Hjf+O3W//Erxf+C29Ou4HayA9REXME2fZNyLduUNkigd2w+bZK9WDx4VywVon0JWu4ECbGNZKsy6Aq50wESkVIXmS6aG/Va0lKU56oMTh/FSDTDAqozeXmX2hJ4rjNNpr+fdzmqs9xWx/ELTQduGlqIRQXpfDgwoMqH76+8p5wyobJNRcWWXqUIsq9Cok+TUjybUFGYBfygmejxrwXB2tv4POOH3Gs4wkONd/B6ryLWJH9FdbnX8SijNPYUXEJPfHvoyp8P9qi38X0hM+wIPU8uqJOo8C4FhnBc5FjWIjkwKkSfsWFV7RnE6I8GhHhXgubexUiPWpFb2xwZvWXJzd1vpf9xmTAdzTHBw5ph1mxcflhJBB61AiIqaqxUNpcfg8uVEijiRQuYaVUg1y08JEVI49ZwJPtZzrMXuUwearYTIt3BeK50Q3sQXfKAVzt+Qc2Fn6LaY5PURd/ECXRW5FrX4HciBXItS9DfuQq5NpXojh2G8rid8NhWYp4A4112xHh3wSbX618f8X7K5cq0OpVLbN6AiLdYEiGDnLNRqBG3+GSRsw0tOwQVeVzqcUiQ9sJiD2aniWsYjTFPp8VoGajT0zhZpzXGRevshUWua7yBBzM/Ru8EFEA+HdWgFoLPAgASYMZpvkEDtX0wGoWqNpg4QIOMSDErwFWQ4tYFunhxGNeJTtbc29lWdo/C+TnCJwMQVJgyaNXg0KJEZurCPiy/RUAVCRlISsz0Fq7IFQWR4q0WpyZEAAVCGYJr8vCWZ9rgbS9BEEuSdjiWt2KEOtViyiqM1xLYHUtQoxHtcwBKYcKdclBuEs+Yj1rEO5SKBceWyzVfnG+xCxcPdNAcysZbtMse5RhQr9GWBQnVD0QONme8U6nwFvPEiGAMzmOzr1JwdO1rfAKlNq2ocy+X1yim+LeR1P8R+hM+xjVke+h1HYEJdYjqI/9EDPzv8aqmis4POUGjky4i7fG38Waom9xoPY23qy7jTNzvse5RU9wpP0Orh/9GdeO/ID9tdext/YO9tffxa7KO9hSehMXep/g5qpn+O8H/xP/+OZ/4uO5T7C/9Q6WlnyDxvgPUB77OvLtm5BsmIPIwE5Y/FpVwhwdP1gJ0g6JAUseFQj3rJIYAFI5WMlw7sm5FCt2iQllABHpTN7lCJEbVY748QU7Z0p7p0Ya2TKKIBCqAHoN4EYnyw2Kiw0bN5r0mBudJNU/ZW1BzGPmcyfO/NSNj0sPi6taivF1j+NizLcFaf4dKDDORlnoOuwp/Q6ftD7Dh+Me48SEp1hX8h0mJRzHjKTjmBx3DBNijmJa8oeot+5Ha9RhtEe/h87oY+iKPY0a8wHkhPTBETRbaC/xvhMlAdDuUYcIDy49amTuZ3argN2d87pyGJ0L5Gaoh9EzdpSH5HLOBGUz7FYoKgoCn8m1RP0/MmfahaOfYmmP2epSuhdBkHSv0rbKhXKDCXRNgck9D1avUpjdi+EI6kYC6SgeuYj1a0KmYRYyghfgYM2XuND5MxZmfYFJjuNoTjyMsujdyLOvhsOyENm2pQKG5Ifm2lfLSCQ9bL4sQqKDJsDm1wCbby1sbKm9KuVYvSphpj+gZ5lUgwYN/DgioTO0xGdqGcKeY+KfA0Dh/gn9iQCoZoD9TtFa9cfRmqoClaEyGRfuI2KluCIAqnAkDQAlzG1gISJLED4fAEAPvPKCh2SC8AwhCL7gJVXggCWWAj96+ekAyIrOGNiAqPCJIlNi5UfgIztbPRow+hX13OlVSuUYhalaYOnlWQkOUX6A+lFzQBu8tCpQzQSUjInzHZ0oKbNBYfSzPU6HwSUHVk++IYq0N3uZtLoR7qVS+bEK9B+dKhccQS7Cs1xAjyfBqx4JnvUClPx7MR41ctEY2crJxZco6hH932crxjkUB/WiEOHvPlRxA2mXRfseLkhG04SVEi4NBAdCeVQyGQnDvpxRcS7l3YCUoGlIpy9cyBwBwYLwLRKWVECjBOt2IddmGJfBEdaHPMt65JjXozbuHdTHvY3qyENYwmol9xrmZ32OjaWXsbXkBjbkXsN7Ex7hk2lPRLJ18fXvcePNZ9hRfgVbSu9gXfFd7K28h0+7HuLitO/x3aqf8dH8B1hb8R3m5nyNo62PsKPuBuri30ZexEakm5Yg3jAVUUGdYqmfauhFUshkRAdMFPcYVoI0wmQFRBAgoZdcNjXIL9Raf8ZPViAhpBXh9LZz5xyXFy5noyUy+GdrxyqHNzSCoNLucoyQIiBHgAscnS4gGTg6TRZhIS4cMThgdM5H+JgSmF059y2H3ZWvdRliSXT2aUKqXzvSAiai2LgANeatmJL0Fj5ue4RPJjzGB2238NmkZ1iS/yXGxRxFE2NUIw9hSsJ7GB95CHXWvUJ/qbbuQ13EQUyMPoFC40Y4QuYhLXCaKD7snvWwuFcLwZk8PwIfgSrMtQQ292pY3CqkAuSNm+FSkrU8ioHzSSqbxJUtMqs/zroLZN7NtpjgyKpa3/aSf2l0y0OC91ik+3TIssPqUQ6TWx7CPQpg8y6D2bMINs9S1IUvR0ZgJ6J9mmH1rkK+cRbGWjeiwLgIu8rP4u3qm5iaSvA7iNrY/SiJ2ops6wrx/iuPpWySm+EtKIvlfHAfMsMXID1sptBfovzHigmCnXZY3pXy/S3MIfEo09phGoPkIpDqD26Ax6hges4AuSSU9DjhiRL8uOlnYTFAftazYiRMXQyNOX5TjyycuP1Xfy9as7/TgtH1WA7dIv85VYi+BPm7x5/DGIb0ggeGEvReYDqcF0a96o+hogIZrAFWi5ARmg6Y3n5jhtBx2aKBX4gA3uhXaE5IiYo6OjDqhGh1VCKcPhNk+8xK0G2oGe5ic2XvT4Xj8REdJ/l6nO8kSovDi4EtK1shVgK8aKIYPelVLxwvgh6rOLa3ZrdCaYekZWKQkrNDaBBm13xEupchy68DafTtcy1HFN+krsXCBxSQHZUuMyi2WUyPk5kTs0BEYRAL16H0rFOtr7LeokMFHWjIFdSs3sXIVVNCkMdGFYoM+OMR5JwLuzfVAT1IkaCkRTIPrLZtQUHYauSGrhK+WbZxEeICupEcPAOJIdOQFroQpdYdKLZvQ030G5iefBors7/B/Kwv0Zt+DjtLrmNbyTVsLLyK1+ru4o36u9jfehP33vsV11//ETuqbmJd4S1ZiLxedxsfT3gg2uMD4+5hTu45dKefxqaSa9hTexvNie+hMHI7sq1rkBm+HJlhS5EiNu8LkGNajgxuP4OnI9q/XXzsIn3GIcJnrGhYrV6cczbC7t0gRGq2SHafRnE7JqmdObyUexEsaeVOI4BYn/GI8W6B2a1MQC2A+b1ODpGvqUMQ5MIrU2hM/JhjjxCnbKQGtqM1aT0iSWZ3r0SMl9r0pvi0IDOgB9lB05EXNA81lq1ojTyEHRUX8X7zQ5mDzcs4jY8m3cXW6q8xJ+MU2mLeRkf8W2iPPYhC00pUmTejJHQzCo2bMC7qbdRa9yMzeAnSg3uR5N8lUjfK2Qhy5PqZCYCuZbKltYjZbrGAH01YZT7KQC43BzxoyUaeoox0ePPlsqxAKj5+LcGP7THnyIFiLJouxgFh7kVI8WtFUchs2FkButPUtRSRpIn5cRlRgNzAqViQ+S6KTQvRErEFdfZ1qLetxaKkY9hKdkHRV9hXcg3T046jJHKrLDp4Mi2LkGVeiJq4HahP2IfquF1oTX0PrWkfId+6GqmGaUgM6kA0Z4A0W/UshcWzHDbvajFB4I1ODm9OVK9IwiAXjUky++P2l0sxUsYG9OB67jMD0RQIqtZXWdtJTojmIk8QJO+Y2SOR/rXytWo7rHefmj2WphIRBxhxgVEVoADg8Be8/mT05bAXvDDsBW8MfcEHQ19UVjJsgUUDrKXDjeYMUCNEq6xOAqEBI/kP9buyasCoVYE6GBL0XIjaQ0wicHYewmGmAsCBmSBVImFKGUJFCOkwEnoUrQCQA3EC4CgOuFMEnEheloE6mf3cnHnVItZnLKK96xBGjpRrMUJd8hDuXihzoBDKgtgmjUmTCs/mUSgVIqM0i4OnIoXhRW6VsgiRKtDJIUsSzgoJfl4cxGvCetIsOIynNRcrQYLgaC1Bjh5lajZIUAzvT0yT2aA4nyhaBwFQAnnca5Vtvm8XskOWwBGyEDX2jSgJW4M8w3JkBM2WwBwbB+v+HXAY5yDbtFBJ6YyLBAjbYt9DV8IJTEr6FMvzvsG+ytvYV3kDS/K/wqy0L7E07yKWF3yLTVVXcWHXE1zd+TMO1z/Azsp72FJ5AycmPMTJjsfYVn0DXY5P0Zr8MZblXsI8x1eoiT2EXPs25EdsQ5F9G3LMa5FtWY2ssJXINq1CiZVV6hZkGOchKWiaEL3pfs2qMNyrFhE+TYjw4ZawEVaCnN94xAZ1iE0Y6UDRWlwo3ZBlMx44XSSDMT7jBVBCSCNyIpUoS+gsas6boz7WNrx8ncNcCxDnMxY5psmI9WxELI0NvJuR4jceGQHdyAmcgVJjH7oTD2F+xgnsKr+Gr2f9hk8nP8SuyivYX30Tl2f+gU8nPMPcjE/QwDGEZQdyjStRbFqDYtNa5BpXoNi0ERXm7SgJ24wMWtkH9CDed4JkihD0CICcyxH02PJaXFkBFiGE+nAnLj6YIkg3omSphLxGJQq4sZMJdlY0Fs4BeWSpxBGOqERIfibNiGYbDphcCxDpUY0k33bZLrP9VYYOdTLfjPStQ2bQdPTEHsS67IuYk/ox6u3rUWtdhyWZpzEr5SO0xr6BuY4TaEs8grKoLSiO3IR8+zpkW5Yh27wQldFbURe3F9XRu9CccBhN8UeQbVoilv1Rvs2webHKZ7VZijCPIlGakJvIFp5EbJnTswUWN3ElfevPlhYLNfpIqrm6HnugjEtYWBHw/toCs/0lZrACDFOOUKMTtbyf0H553IA9vpYUpyVZPt8C/83zzyEv+ODVvzMa01vAj/6AKlBEKUBkBviiFpEpyW8qhFiZIujlplKJ6M7PCgC19pcyODE/MMkjjQ8U8D2/ECE4ij3WMBKmNXMEEqe1apDB6HR9JhD6i6idDH8CIdsijTvlWYEIrzok+I1HjE+TtB6hQpdh3gN5U/kwMLLPJQMGFwcsHkWI8CyR7XBx8AwUBE5Bhm+bKAbMzvmIZzvjUoTgMVkyg1TOIoqtLqYKEtZOGhBpMSrbgiCox2myNVbUmIh+9QjNHemQTH0s2wECoMm1DGY3vnFbEefTIQE56YFzkB20EI6AuYj2bpWKikCR4NuJXMMcZBvnieIg1diLnLDlaIh+HeNi30Nz5HuYmfYZNpVewabSS5ic+jH68r/EJz0/4lTPj/ik9wk2lV/C1+u/x4/H/hPnF/6IXcXX8X7HfQnE2VxJSdRXmJh+BotyLmJp9jdoSngbBRG7URi1GyXRu5FlWYMM80oU27egxLYVBeYNyDatRJZpGRzGxUgL6UVS0FTEBXFhMg5hHDGQBOzDamEs4oK6kBQ6VX6nSN9x4nmXHNgjAMhAoOSgmUgN7pXkvDjfTiGQm9km8//KpQDhrvlyYwqjzItWVi6Fwu+jpjfSowZRnrWI82lEok8LUn3bkebfifzg+Wi27MHKzK/wdu1DHK1/hOvrfsM/3/pvXJjxDLvLr2JjwSXcmfVfeL36OroTjqIpYh+Kw9YhK2QRsg0LkROyFAXGNSgyrUNx+DrkGVcgI3CO8P5IdtZbXKtUf6WySDM5F4jrdMCYDO2kw9+JMz/yIumgww1okgJy4fJlqUrQVc37CIhkQfBzXCiRQM4taogbbwB0silRmmLOu92LEOlRj2rzErxWegNL005gc/7XOFx+Hysyz6Mj+iBq7OtRbl6GGts65IUtQnXUJpRGbERN9A7Uxu5EkX0t8qwrkWtdKdZXxfY1qIndg4pIjmHWIjdssQQ22bxrEOlTBzsrPhllFCBE0hBzlQOMa54AH2e/Rvd8OWyDqf/lDFxlTKvWV0K1RFLKkZEWmDU0HP6utMqKEjd3fqyqQAWAqoAihiihhcwFB+mDn8sHHpQNMpI55nxON5ihL/r8+crf1RKEhGjO/giA+vJDN0UVeyxtKcKKkFsWESHr80DN8UXZYA2qCKUNJghqP6ysqfWFiBpmDmyEw6QyFMWI7g6jVYF0iiY9hmlwBEG2wYHkEGn6Tg7Ayavi5ksoAV6N4udm9+QGjQPoUlg9SmDzLIPZg7OmfIS75cHqXogE3wYJVk/z7UCm30QUUbzuM1ZkcFbnIpjG5GrVXqKAn4CeplTp3woLZ0kZdxL0VJQmf0+W7/xYBawTHPnnpMqwAuQcyCA6UIJgKSI9m0TnHOfdjjjvDkR5qVkaXUHoJpIZOBXZwTOQ6j8JqUwSC5yCLMMC5Bj7UGzeICE+5ZY9aI59C90pJ7C27BKWZn+JRRmf4kDTdeH9nZ38PT6b+gRvd93B6ZX38PtX/8TFbc/w3rh7ON79EG+1PERf/neYnX0RC/K+wZaKq1hb9B2aE94Vc9WS6H0ojtyNHOtG5Fo3YlziETTFHoLDtAwZoX0oCF+LIvNmZIf2wWFYgJSQXqHN2Mgd9G1EXGAncsOXiKqAZFmSZpl9S8PYGP8JkpeSGERR/XxkylZ1JuJ9OxHpWS8mpRahNRFk2FpS4cM5L4GvQpYcXHIl+49Dsj8dXdqRHTgV42x7sTzzG2zIv4YVjsuip76/91f8vvefONv5A7bn3sTSjHPYW34THzQ/wqS4d7G64Gu0xxxAauBMCSZKC5qN3JDlKDQq4MsPXY6skHnICJyBFL9uxHg1yZaXiw4eVn2yhXUrEXqLzotUtCDO/BgmpebB3IDrs03OtLk9N7iq5RCrPtmgi1KEiwNSR9TCRFn4V4qZK6vGzKAeTIzchTXZH+PD+ic42fQIx2sf4ZO6R+hL/wKtUQdRYVuN/LBe5BhnwmGYjIqIDSixrUFF5EYU21ch17IUmeHzkW1eguLI9WKZVWJfh7zwJXAYZyIpcCIifGpg8SqDxZO511SacL5L0FazSXoEcOurAyCXYKwA1RKEc0DyQwmA5MoqANSjMaWQ0MyI/Z2TRd+tKj/OAMMlE4hYopgouscAgVCN3HQbvgHwG5wTPNACSwU4/GXfP1/5uxte+Zs7hvzdHUM0IJQFiCxB9DyQIAWAUh2qklLPDu7PBtGAULXGCghlIyPW+AS8gbmgvhVWoKhmgs7aVlhAkJI4rQqUpLiRTIrjLDBa0WNEtkYXGA0AufVzyZbtWGxAkzhtRDOiz2csYn1bEOlVBxtj+zwrYffkrLAKkRSFe1Uhw68dDv8OxLjXIMdvEhK9mhFDO3vnHJkJWpyLEOqUK6lxrPo4cJVtlUizqGlWon2VOWJV1vsj7fAYE40Rr4YoE1XNkVqsvGmgIMYMBHHOr/IQ7JwnrV6kR4Nc6OSLyXzMow5RXs2w0R7JswGp/hOljUvzm4xkv25kBs1Co30LCk3LVcSmoQ85oStRFbELlXSXiX1blh97yq9jnO0d7Cy7hA/HPcCZSd/j8pxfcHbqY5yd8wiPP/oN3+x7grfaruOLKQ+xs+IGejMuYEraOWmbt5bewK6Km5iacQql0W/IKY7eixzOKe07UB93CJXR+1Fo24rSiB2ojzmAhpiDyLesQ5ppLlJNvUgyThV7rcSgHhRYV6I4eg1imIHByMfAdiTQDDRoEhKCJyM1ZC4yDAuQHboEmYb5SAuaJUoKvo6kfXDgH0XLeqaecexBErBPAxLZ7vqOl7kYt55ZAZPQbN+N1fnXsSj1ayzP/gYnpj/As22/487SP/Be/UPsKriJLbnfoY9jgvQvsCzrC4yPOohlOefRHLEHUb4E5W7kGZejNHwjamx7BQCzgucj2W8SEnwnINGvDXFeYxHt2Sjkersb218u4oplNMMFHEFOrMOEHK7UU6RW6QBIrijngiT+EzB5c1TAly6bYpmbCYgqcxAeiyzxmqXVDnUpQJVxAWYkHMR7tVdxtvVHfDPzMT5ve4KDJdcwKe5tNEe9hrqoHcgLm4NM41RkGaajKnIjiqwrUWJbhQLzUuRb+mT2lx42ByURGwUAc8IXIyVoEqJJbvauE+Aze5bI4XiJBQUpaOyugpyZs5wpcz+27wRwzjEVN5QOQvwdEkUOyeWH7hWpdPYK+NjySlEhUbYDAWdsg91GWQfhh8Y86bfgU+FsTIkTf8DnAFBcoJ9fgrz8N9c/CXyv/t1NDp8zJH2o+AKSDkNvwCCMGW4Uaoxqk9VR62VVDeq5v2o2qCIz1Tpa8wLUq0FtRjg4HJ0gKBWgDoDC+FbcQA8t/Y0VINtgAUHqPLUgc7UhTBEw5LCcnmdCGvWqFj81LkUEBH3Gwu5VIyAY69OIBL+xSPQdK84fOQE9qAvrQ3FQL4qC5iDeowEWlxKlFnEqlJB0q0uJzJ74b4paQUsZUyCoRPt84Ri+pPhJFskLUeDHzAIjRpK0Kdb6BMAImf8EjHEgYDTnWHQk5gWjhudhbuXiEWd3r0Wi13jEeo0Vm6YUnwlI9O5Aml83MvymIC1gKspMy1Bk7ENm8Hw4ghcg17gMeaY1KDRvQmXEboyNfgebi65gZc5XWJ7zJT5oeoA3a29hedZ57Ky4jHcaHuCt+nu4/MZTPDr5E67vfIIPOu5hU/FtLMu/jLX5N7Cl+JY4Iq8vvoqe9M/QlvwR6pPeRV3iu8iJ2Cb2WvkR21EWtQfFETtlYVIatRvFkdtkVkhThSSJ4uxBbNAkZJoXoC5pNzLCF4vCJNkwC5mmJXKh5YUvR7ZpKTJNC5Fr6hNH5hy21UHTEe87HrHMyvCuR5xXs2h4SWgmp4/Al+ZHSVs3soOmoNi4EE3WrZif/iUmxZzGspILuLXlF/y67Xecn/ADdmZex9zET7Ep7yo6Y99BrmEDqsK3YZz9IMrCNqIodA1KTZuQ4N8jTt7ZIfNRad4mc7+ckGVICZiOGO/xcmOK9mpGHCt3r7ECgOH0kaQVmtB5MmRWLcDHba8mB2T1o1pAekgmSFWkB7WrNllxJvke4YyQutlAKm14s3fmkiQHQU5pSPefgHTfCQKGvIHWhC3GiWqaN/yBPw9Tv/wQuyu+QXfy2xgX9y5qIncjL2w+so2zkGWYhbywhShjBShANx/ZYfOkCsyxLkWhfa1UgllhC5Ec3C0zxQjvati8KxUISutbiFC2u6Q6UYnlzJk8hQpKl8xH/swEPjmsgGnXRdMQsaTTqz9FeyH3r1/9ofP/hPRMA2ITRmqcYjlat6m6z4GqT3YV2s6ifwY42A1GeICenAFqAPg3NzlD/u6mbYS1lliONzgnFADkooQVokhKuCxRQeokSYthwstqLii6Ye30A6BsZdTRW2Oxs+63ytK2wbpPoGaTxa2wAkHOAaPgKxZZ8QKC3Ojq3EDeQdk2cA5CIXmMbxMSgpqlDSZrnuz5aN86xPu1ItGvFan+HcgLmoHCoF6UBs9Dnv9kpHm3I9u/BwmeXIZUwXdkMrwlNImW+Zw5pgkRV63eWQXyDMwA2eKyjOf8b7hW/Y2QUHUFfsrGm0uRCHjxe45OleFxqEshjM5UBxSo40w+HAfnZUjxaUWqTxuSfFoR5dGAWM8WOHwnI9NvJlL8epDqPw0Z/jOR7DcFGYG9yA5eKIP6ovD1KLfvRE3Ea5gc/wmWZJzHvBRWOefRl3cW4+PfRUfcCfRlf4V9lXdwtOYJPp7yAD9/9ge+/+xXvN9+HzsL72BD0Q3sKruL9UXXsDz/O+yquo3dVXexoeQqpmSeU8FLcW+iMGofciN3oCCKPnJ7URi5E2XR+1EUsQdFkVuRZV2OZNM8xBumI9u+CA1pryHbshwF9jUosK1BtnkVqqN3YlzsARSEr0Zu2HLkmZYhhzm6pj7khS5FWvA0JAV0IjWoE47gSUjz7xLj0qzAycgOmomCkHkoM69AcehqtEYoatCW2qs4tfQBfn7nX/jn7v/Eha5fcLDsNjZkX8D6vEuYn3kG1bZdyA5bLrGXNbZdaGIesHkPcoL7EOPbLbPLWL92ZAcvQWHoemmFU/ynItp7HOyDuH4WV259SxHqTE5qjoCfuBVpfEbyStn2iqZZ88BjJUg7eFaFwm0lGZytrzY39BmdqgBSu9lznsgFkJEjH9d8RHPe6dmoXF/cG7Ey4yPsL76GPTXXcHzaHWwvvoQT7fcwL/sUGqIPo9TOOR4rwBlICepBiWUZutIOIt+8VMwR0kNnIdeyDLmW5Si0ces/H5mh88XoNIYBSN5V2iHXr1QBINvdfgBMQ6BzuiKqs6Vn2+ukaC9sf/2dU+DnTA5vMoLd0qSgIKd2MPipqk/FWPQHomtzv1FDVR4whRYjNMEFpbcqEGkw4Gk7C1nmDrLIf44I/e+uf776N3e88jdXvPw3Vw0E3TGU5wUPDJFDbqDGD9TmhAoAWVbqahEFghKYpIUmDQbAgaODn84VVC0wQVC5vHKYqSpACUDvX4bQt09VgVyGcCtMojTdXQJEZUHJnFqGhLkXw+JZiQhvdbdiRcgXiZuqaG9Wf+ORGsj8hUnIDZqJWtNyZAd2C6/M7FyAHP9u5AVMRpZ/t1Bi/EelCghShsV/ly23vgDRmetyF9P5gEPIBzRiBDfkGvDxY1aAY4arLbETfx8R7Ktw7mCnbLXVdMqR5yFSPXB4zjc6syponEluWzmSvNqQ7N0plWCC9wQkeHcg0acTcT7t0pIl+/cgI3g2MkPmC42m2rYXzZFH0Bb1IeanfIWtxbfRHvs+yqx7MS7mHTTY38LUxNPYVnYd+4vv4f3Ge/j103/g54u/48Tse9hSfBXbC29hX81taYfXll7CmoKr2Ft2FysLLmFe7iUsyPsO07M+R0vKMTSnvIfO9I8wM/MT7K+6jE3VFzDR8THGpb+HuuQ3RFJVkbgR7bnvIMu2QoT3LSlvoynpTYxNOCLB41URO1BsXYfG+F2osm5DqWUjCk1rkBO6EA7DLBSY+lASthT5hvnID1yIOut2jIvZj0lJ72FB7hfYUH0ZH0x7iEurf8a1tb/g+33/wM0lv+BkywMcLr+L3QU3MTvpFKYmnkR73DtojHodbbEHUBG+Gc0Rb6A79jgqwrYKwTneb7KAHzf0ib5T4AhcgPTA2Yj3oblBAyIob3MtEXqL0TkPBr52Y3JhcMqRGyYXHD4jFYnfd4zySFSZKZR80fadrkGU8ikAVERujkb4vuDyjWYBqRLgxOpKV8vw/cLNMjXxVeHzhNid6NOKeQnvYn7yCUxP/Ai9yZ9gvuME5iWdRF3EbhRbVyInbDayTTNRalmOXNNcFIYvQbltHTLD5yLD1AuHaS7yrH3ItfSh0L4GudIWL0NW6DxxeSbNxUaysyedztkKF8PoxuUNqz22u1T9pAoI9mvD5VGRoP2dKQDIgJ+4wXAJRJWVDoCa6qNf9hamZfpw5qfHaTCELQQjhygAHMGiagjHbcSbAe6fqgYDpEtVh8yWv/AAX/53lz9f+ZsbXvp3V7ykgSA/lkpQjpoN/rUq1GeB6uiW+Zp5qgaA6gdSj8+DILfFA0AolaBmky9b4UEgqJunsgrU+YGiFR5JpQidWzQjVCcGXKucVyHako/kVQubZ5Vwk6gXpusuTVRpS5Qc0In0oB5kh8xCiXE+Gi0rYKalkFM6UnzGw+EzQU5RwAwkejZIO0ztMCtBbqC5BSYdhh6DBEWv4TFi2T6alvkEQILfq6HyKGdQJThCFiLMKWHoEyVeJHWnyRaQdA8CIFUC0h7Tqks0xATEXOGTpfpMRBIvPo9GRHrQXr0J0V5jpRXj0iTWp03smJJZ0QbOgiN4sbTE9bY30BF9AsvSr2Kx4xvUR76B+og30Bx5FOOi3kdH/AnMzTiHTVlXcXHmD/jjo//E//n+f+PWkZ9wbP4DHJn4EFtKr2Nl/nfY0XgZ+xpvYkf5XeypojHAdawsvoa+nMvYXkb6zS1sLb2ON2se4quen/B+51305J1FR/YJNKW+g87cY1hU9zVqUw+iOvkgurJPYEHhV5iQfBxVsQdlnlgbexB1MW+gLuo1tMUdRGvMGyizbkeZZQsqzdtRS7++uDextOBL7Gy4jQ+nPMXpOT/i7JyfcGPVP3Fh/g/4oOUujtbew4e1j7Gv4Cbmp5zGMsc57C65LVb3ddbX0R7zDpoiXkNx2AbkG1ZiUtyHmJF8AoWGdSg2rlX8TL4PfBlYNEEqbS5lxNbeo142vqHU9crNKwdBY7IQNNoh1Z+yBdPswPp9EZWjEKMaqH6gykW543CkQ2mgInjLYo9qFqn2uBDhMoTKESUN5ayQ1CC6vnTYNqHatFToMHOTj2JK3FG0xx7C+JhDmJ5wHF1xb6HEvAJ5pnnIoqW9qReFpkUoNi9FkbkP2WGLBQAdYXORbpqNzPCFUgHSNj8rbBFyuLQKW4iEYFJrGmAVonOxHJM7ydpU+WQhmJGXrPKcUmTeR8UHwU/aeYKgq0N0yQb3QgQSBGmHLzcE9f/hMoIVoJ73oRmf6tI3LQidwMeqT39UIBj0nGu9qv5IfdHlcIoITY6znJekk/3j317SAPBlnn93wyv/TgB0leesDF/VAHDY3z0w9O8eoH0+Z4OyJdYts17yxwgeDQCHvTQQnanmgFobrPXpijZDxNYkclobrNNidBAc7B6tqDD6HFDjBUpIUgKCmRUi5gcOuXOG0DbfnRvfGqHFEPS4jSMdRtmMVyPGtxmpgd0oMi1ClXkVxto3oTNyC+I9akQ4n+HXhoKAacj3n4pEz0ZEuZXDRlnXmEyZQTKZjmFJ4RSuO2UhcCRT6lRwC5chbHMF9F5lJai3wjoY6hQZzgLphUdeIUGQQO4Q2gMJvvImH61cZNgKGZzyhOOVyFmTZyOsbtVyAcZ5tYjNEhcmdlYk3EbKFrwVSf49SA6YJtUg2+JKy250RB3H3KSvMTvlC9kY11oPoDPuQ7TGvIupyZ9gd/EtHCy6gXMTfsTTDf+Fn9/6E79//g/8efGfuP/Ozzg++wEOd9zGjsYb2Fh+A0eaHolH4eLsb7G16JZERG4rvokdZbewouAKVhfexMmJT3Fs+iP0Vn6NyYWfYXbFOWzpvo32nI8xqeBTLKn8BnOKvsKa4muYmfk56hPfRUPCO2hMeBcN8W9hcvrHmJl5Fm2Jx9CRdByzc89gefG3eGfi9/hkyq/4cOIzvNtxD7vqr+CNxhvYU3UD63K+wfvN93C240ccrrqLtXkXsCznAnZV3UNf9tcYF/UWpqZ8jAU5X6PKuhfphoUoMK1BT8J7mJpwXAAwOXAG0oPmIj1oHjICSEuag0TfLkRR5+tDZ5dqmCQ3RrW8vGn5jybHL0XmdpKPIm41sZoxLBVA1L6q1DxWgLrMU5zPRRtNoncmgsYQRJWJq92rQigmrATZDrNdZsfDdpkgWBk6TxQhWf49WJn+KSbHvIOOuDcxNmo/JsW9j0bbHhSHLkN+6CxkG+lBOQtpQZORY5yLPNMi5IYvRY55ERxmLqxmItO8GNmWPmSGL0KaaQ6S6JEYvwOlcZulsLB40qlatb5GN/oUUtdOEKTWl2CnTFlVxadI28qaPwsm90qkhfYi3KtezE0I/spRig4wyvZeTr/zs44NmgOM1v5yucrlrAI/BYBypAhTc0BWgsN08NPdYAQECYCcAf67y5+yABHQ04+qCPlcWuK/aQDIKpDIqW+IdVrMoI0wHyVUaVAVKEenzbzM7YwOjEor/DwAatxAUYgoZQhB0GOYRoUhd07aX87/OENLEBPUUHr/uReq9lHmgMWy9OAJd9PkVZ4VykNQ+EsNYltUHLYEjRE70Ry5GysyPseilLcQ7pSPeO8mpHq1Isu3Czn+PaIosIiFehGMYzLgMSwCwaOTYXHORQTttEZnSkXIw62w0xCzLESUMkQFNw9UgQZtGaJS5VQrRDsnqlyoWaYCJU3ME9QjgZGOJvlC/4jihti1AmEupQh3KYPJpQRhIvuqQpLXeNkUkzfHJRDJuSkBU5AeNBvpwXORG7oGhaZtmJT0EeZlfI2ehBMYH3cErTGHUWndi3r7IfSmfIpVueexKvsLHK64i5ONj/DNzB9xZ/OveHLoN3x/8Hf8cPhPPHv9Hzg66T521t/Bp/Oe4vSCJ3h/2gPsbriB5XnfYXnONSzNuYq5WVewvOAmjvU8xdlVT7G58xo2TryBI0seY+W4a9jZcQezS77FtILzONLyAEdbnmJhwUXMyTmPxXnfYHHBt1hS9C3m5X+F3WOv4+Tsx9g/4SYOtT/A62NvYU725+hJ+BiTkz7DqsLLeLP+HlZkX8LrdTdwuPo2jtbdxdG6+3it5ibmZHyO9oR3UGPbh1rb65iV/gV6kk4hx7AaBeGbUG7ZgZKwDWJuUBS6DvnGlSgzbUZx6BpkBs1Hgu9EkbqZ3SslNJ1VN///6e7CCp0dCF8v4blpCXkKANWjAN4YZqbE9Bu+crzCSFYuSvj3A0az+lMVpDppMMm8r0ARqMVBOV4BIDfEY1IQ40OZXwsiPBrQHfcalmScwYSYg6izb0Nr5OuoDF+HotAlKAtfiGzDVGSGUHbZA0fIdOSEzkOpbS2yw7n57YWDixDmw5iXICN8voQgJQRNkaVUuqlX+H8cMfEaoxSPum6CIJ/zkQUIqzx/AqFLmlSB1AHTBYbW/rTM//rAb5hUeQj+TgVSKdINSPz/dACkZd4wpQ4TqtxzKjICYQhGDQ0ZBIBcwhJzyDphRTiwAWb1x33FYABkGzz0BU+1BWYFqM8AX/x3F7z473xUQDjkb2yDPRQAvuj5nGU+4zMlOU7jDerDRzUT1NvhATTu38wIbYZVoWaW8Ipyi1FLEVXq6pth0QeLPM6i8QEjBQADJOOBTjEqKtNA4rJroZBiRQHizm2wCrimSQKfU6BP2VUcCbf+E5Ec3IMc4xyUhi9HU8QuTIt7FxvyvkRByCSEjskU7ajZKR9RrpVI92tHglcjrC6FiHZXFBnGblKmFyQ5ItkiyfLlrFCT74k8TsJbCISM0WQFyGpQ2woPIS2GMw8r3BgByEyHfgt5kmOVUoBVASsC3ulD6QRCwJOqI0/bMjqEEGtxLUOUe520ROHky3lUCoWGmbR0n04NnCHUEkfoMrTEHcLklM/Qm/oFZqWfRDVT6cxbUGPfhxrrfgHFCYnvYlbqKWwp+A77iq/i3dp7eLfpHk62P8L5ac/wYPWveLrtH/hqyVN8s+oJbu/+Gb+f+U/8+uV/4NKeH3F84QNsrL2KWY5vMCfrMpaV3MTJJc/w+LN/4srxf+LZ1f/CN6//iu2dd7C46jvMKryAyTmfY0/DLRxofozD457go4k/4KOu73G4/SFOz/wBX/f9gI9nPMTHUx5hU+UVzM76Ep1Jp7Cr8ipOd/yEo22PsbX0KjYVX8aHzU/wzcTfcWbsrzjb+gt2lV5HQ9QBlJi3ooFzvoQT6Ew8gQrLToxPPIgJ8e9Ka11i2oBy02aUh21CjWWHorv4T0GCX7ckupGuZBZbtQqRtoU6F8p7jioOVvFcenDZoQx0lYmG2ngqEBQX7OGcGatYT9rJKZcbpWyiuw2PzAxHKaYDZ2rsTKheUqRq0mW4bMgQYIzxbURZ2BxUhS3FgrRjWJB2AnXWDagwr0ZZ+HIUhc5HkXEBysOXID2oE0n+45ERNBlpQVORETIVZZY1KLSslPlfWugcOMIWyWNq6BykGGYKdzPKrxVRlDnSAMOTji9sf+lNWCyGB3SA4VEJcAxuyoA/A9OkLVaHLkjR3u1YWv8hKpNWwXt0usoB1mRwevCRLo3VPQP0MDU9h1xmftoCRLXB2r6Bf647wmitsFqAaCAo7BV1BADZAr8kFZ8LXv4bwW8AAFkFEhg5BxzG6o/zv0G5IepoQCj/wEA1qFeEg88ACPoLR2cABAda4X4Q1BYjpMZIbKYmjWMrTDK0/6h4SYIT80tNGRI8Ol0pAuiSIQL7IhGH0yCBShAuQayezRiX8wba8o4g3m8SUgO5MJiG8rA+tEfvRqttG8ZHbUSSb5PEbnL2x0c6xjj8SUGpR4JHPXL8WBWWwX2EFQGjUuA9Ila0xiRo+49MkA21+zC+yRWXyYmE6CFUiKjlCFtjHQRHvmqEn0c6bKE1cBrKNppicLog8+Ih31HNg9Qj9a8OUaZwQM5BOwGQlS8rRM6i6DPHTTIlWZRmcT7IyiU1YIpY8KeHLECmYSXKw19DZ+wpzEg+ic7EN1FuXocq8zYUmzajwX5IFgOdCUexNPsLzE//DCszLmBN9tdYmf0VDlbexp7SG/iw9T5uLv4Jlxf/iK9n/YiLS37ChVVP8NPx/8CT93/D/Y9+xZWDP+D8ru/x6eZH+OrgM/zH038B+D9y/njyT1x+7wd8tecJTq16hLd67+K1Sdfw7vQ7ONn7UCpMOt3s776OQxPvYlfLdVyY+zO+mPETFuV8jWnpZ6QFvzTlnzg98UfMcHyMrsTj2FNxDe/U38fhytt4v/YB9pZeR2/GKRRbN6HCugtTkk6KbHBc9Nuoi9iDXsdJ9MR9iOrwXSgOXYti4zqUhK5GoXEZkqjy8KU2eazcUCzsBtwrhbbEtpc3Id6cyHUjYHGmS8MM2e5qSWcy+9NSCOmdqXJMFBjyUQc7Je1MkY9VxUi7f/IE6SmZpC0/soWSxWrQ6l6CJK9xSPZsQYJHM/pSPsDG7G/RFXMATbbNKAtbieKwRcg1zEJuyHQUhc6DI7gbaYETkRc6G6lB3UgP7kGFbS3KbBuQZ+5DmqkXqaELkBI6DynGWYgP6haLezo+23xqpQI0s5vyoQVWRb8NloUOQKIBZng73Z+V44vY1wkHkIDNOWE+glzK4DdGucPQYUkEBQKCDErTgK/fMGVwBah4f7L17bfcozELFyGsClWbrAOg2kuoGSD3FkNf0maAbIEJgC/+D+c/X/qbmwK+/+EioPfi/yD4sSpU1BhWgPoCROWGaNb5Gvj1+wdqR4JJqB/WdMREXw4j9aN6c01T/FeeoNYOq8dQOL2qCNL9eSLaEsSPVBhpgwmAlMfFw28kA43SEeZKUnGxtL7KeDJXHjn/i/ZtRaF9BbItS5BC2VvwVKRzFhIyDdXmPtSZV6HRvBb1tuXIDJ4gmSJ2ttAu+bC5FCDFpxk5lG15NSHBvQ4hcoeOl6UMwc53eDx8hsdKdeg9PBYew6LgRrPYETY4DSFPMEybC2rgp7XHoyj1oaGqCLpZOVL7aJFtIVukAZ87tkhpspnmoxxuBVkFaltDOoeQViOece41sq1M8etCPDmE/t1ICaTMbI6E9zTbjmJSzCdYmfkNZqd8jLlpJ9DMkHbTdtRa9qE77kNsyLuMNTnfoDf1BHoSPpTN6dSEjzEhls8/xXLHt9iUex0HK+5jY9ZVLMo4h9eb7orn4JGuh/hs8Y94d9ojHO/9HhfX/IKfPv8ngP8r5/cH/8Jna37EJ33PcKbvKU7NeYRzi37AF4uf4f2pD/D+tMf4ePoPuLTkV1xf9gcu9/2CWyt/xzsT72Fi4kksybuIE21PcaDuFiYlnsTqwm9xuOE+Pu/8CQer72JPyQ3JQVmadR5THKdQaFmDtph3MSf9azRGvola2z7R+zbbX0OteReyg/qQG7wUucGLkR28QDbqJDrz/zCGhHRN6saNPB1b9M0v//8JYLrlv8o/oWGGMs2QGZfGFJAMY9GUxwmFSo9mJeiRI6jnqfAGqPTiygmb31MHQm6E+XqHuuQizqMWMW61iHVvREHQTMxPPYb2qN2os7KNX4jC0AXIDp4KR9AkpAfyRtghAJhtmIY0LgINs2QRUmRZheywhUg3LMD4gv0oS1yHGH+CXysifBuUw7NPLaw+VWJ8yo+tbIe9a9SjV5W4v9C6n8a4nPn5Oqf352TT+cjHKVVadrbEBETONIUaJIoq3vhpjKzn/yqFmBqLKbJzv8S2PwtE7RiUP4HeDnMWqOWY/wUAReRB8xdhs3j88W8v/LvLn3rFp1d/Mv/7m6u0vzolhjQYHfxefUkHQB71XBYj+qP02WrVrMjSvhj2onquRMmqTZZtsbTEOhASBAfUIaoKVHcAPTjdY5gVXpybaCBI30AVocdWOFlygOkETI0oQZDtAWcUrIzoLBLl0yRKArYyKYEEgwlIC+hBgWG+8Miqw1ag3LgAucFTUBG2AA2WZSKLi3QrR9AYttqpyOPsxHciEtzqUGvog82tSHJMGBJFEGQ1GDAyGb4j4uFN+3ZWcxKqblXuOZpWWFFl1ExQfawrRnTZnGasOixC3iTKHFY5KJNTptotEmzV/IgDcZ04K47CblWIou2+dytivKiGaUKi30Qk+DGWcxocIUuQH7oe1ZYDaI86hhXZ5zAz6QTqI3Yhx7gK9dZ9mJZwDPOTzmJOyqeYlPgeZqacQm/qJ2Kd1JN8DLNSTmNG8qdYkPoV5iefR0/iKbTHvY/utBOYnPYZFuV9i3k5l7C04Dp2Vt3HR50/4s4bv+HZN//EL/f+E98e+hH7x9/D6+Pu44Mp9/F2Nx8f48TUH3B9yW/4dubv+LT7J3zR8wMOtd7G3uarONX9GDtqLqMh9l2sK2H4+5eYnv4JVuZ9hb3Vt7Gp+CoOVd/B2zUP8XHzTzhSexfjYt9EumEZKuzbMS3tFCbGfYS26PfQbDssM75C4wrkBvUh1W86kn2Z59GJBF+6Orcg1ns84n1IeK7TbK3Y9vI9VSAVOKsx3oio0aUnnWSe0MBVXIOUWzVBjuR3zvwk30TeE3qWsSLW6/nI+rKEJgH6DJFcOcUTJKcwSbvhZQr7gcs/bopJ3s8PnIsFGSfRaNuIUtNCFBjnIjdkBlIDJiDVvx2J/s2I96UwoAFpfP8HdSHbMAd5poXID18KR2ivuFqXxa5CpoW0lw7E+I9HpIBfnbg8R/o1yWH2BzOGLd4ERYZlVanICs38lKanNC22BFQoMNRUIF5jEsQJRjmEq8gJyt0kFleuc8Zj0CmenqFcgmjg1w+AzCTnx6z+2EXqAKiiO/QIX6kABQiVgo0+B6TvcZGr6HwEwP/hrAGgi9BgBgMgK0CdCiOmqVIB6lWgosMoxciAOkSqRN1YVVOLqH+YwEgQHNweD/AGdXqM7izTb6MvgEixM2cCqgrkMoSEaCWLU9pgboUZZkRvON3pmZWghfMJGkvShNMlX5wzIj2rEOvdjCS/8UgL6BDqADW2ecG9qAlfiSLDHDiCOpEfMgON4avRbF6D3IBuWYBQOlcQMgOxbnXI8OxAT+Q+ZPl3wVm8/5RjBYHPMNqBoFGp4iBDswQSptn6EADHDNG4globrDbD+qLEKC3xAHlaEaedhlqlIhAqhVxkukkrKwyattKvkOax5EJSWZKHcJdSWF0pyaIWmo7B/N2bEOs3DtG+4xHn34mUwBnIM65BlXk/JrEdjv8Us5I+QV74Osm2rbfvRUvEIYyNPICisLXoyz2PfVUPhDy8JPMLqRoXZXyByYnHMT72bYyLPYr2xPfQSAuppI8ww3EGG2qu4GDbbRyd8BgnZz7G4cl38Oa0ezi95Xu80XUHH05+itea7mFjzXV0p3+BqVmfY2v9VZyd+hSftf+E3TW3sK7sEhbmn0Nv9pc4OeEpTnc8weT0T9Cdehrzsr/CdMdZzM85h2lpZzEl+Qw+aHyCz9p+xc6yO5iTdRq5ocuRFDAHOcblKOecL3Qbas37UGnajnzDcqQFzEKSXw9ifMYhyqtJsjvY7kZ6NcjNI867RWV5yNKpEEYnxfdjJcYKnFWbbHy1ZRY3u3QKknkgwYwzP9GM2+W15HHh7HeYAkDxlZQZ2EDVL9pz3XZNgqUUAMrNj/SvMVyM5SGcnoFOWUjybkVvwjtYmnYWDbaNyA2eKe/pjMBupPpPQLLveCQI+NUjxqseqYFdsgTJMsyRRUiGcSbSjNORaZqHlJBp4vYS7TcOMX5MeRsnsz8exmlG+o2Vw2wYm289wr2rEepRJtnFzMFmfKc4P9Olx6tYo8LwBk1DYBWCxNZXFxSoQCy7zPk9CYJcDlIwIAoxvfUNgZOWSS7GK7oPgYzSyC7RQHAQADIvWACQy1lRsjH7XOtmX3D/CwBqXEABQZ0PqFWBL7/goc7faZ46GAzV4cevMF5TAz8dKAl6ChwVCEpF+Bf+oFSBL+u8QY0i8ypX3UoypxxllFKEJgSs9HSvQAIfW9CA0QkIlOovBf4jmRMcL8/p98cgJG7RZIHgWiDOwJGUxHnVSCpYFGkx3rWiDMkPnoWS0AWI9qyEI7AdlcY5mBv3HqbHHEaCVx1SfVpQEjQdaT7jURLci3GWjcj0nwjPYRHiZM0hLi39A0akIFCrAr2GRwtPkIfegQRBffanV4DDdb6gTplhBTxM8QkJlgKCkrannDJEKzmCoEguoWqR2EIpGgXnhLSIIjWD1uv54ijMuRU1xlHejYhga+/djCifcUjwn4Ss4MWoCNuB5sg3sTjjglhBMfax3LwZSYHzkRw8G/mhy0Qi1mDZj9LwLRgfxY3xafQkfYSqyB2oityLMtt21EbsR1fyMXQnH8ea4u+wNO9bcZ8+2fUUC8suYHXzRRyccgOHptzDoqJL+KD7e5yd+guWFV3FksJvsbroKk5N/AGfTfwFbzfcx/riK+hI/wStSSexpfw7yUg+1fIMy3MuYl3+FewsuYWZ6efQmXoaC7O+wuvV93Fs7Pd4veom6iIPIDVkCRICpsPuOw4RBH7fqUgNoLHBMlSGbUR+yFKkBLDqm4g4n/FiK08zDba8cd6UITJZrVGMGOhEw+qPpqtGJrDR1290ygDFRcBPs/HXblas8mgYLB2ARpHio0TADrMrABymZr+6HZT3yHhlcEAnGBl10PhXk3w6OeS9LFb/IqEskKVJmXEeNmd/i+mxXOb0IS+EqqDpyAmehozASUj0JZA3Ida7ATHkwvpPQF7oQmQZZ8MRMgspwZORFNSNpKBJSAmZgriAdkRpoMec3/igTsQHTURsID0AWwUA7bTD8q2H2acaYV4VMHoUIdgtT7O/z0Egj0jhVD6MynHh/xHJ33zfqnhTafM572S4GqMxeCOQrCBKYukaTxBU1d8Y8RZQZzSBr59Zoi099PaXW2B5/pdFiDBZqG7zHADAF/7HwAxQrwB1aZwQpf/O4yHnZc09Rk+SU+CnnX4A9JZHAuAIGqu+oKQo6gdgSfo8AJLNrZ/BAMi5oAw/uQUaYpIZSKhnPtyGUkqm2l9phUmNGaktRjhPGRGDwNHJMJAYLRQSyocyBRRpqW5wzpAYTX7O5JoHm3s5or2rEeddj/yQXpQYFyEvaCrGm7ehL/kU+tI+RmnwTJQFz8bMqDfQFLoa5UELUeA/Hdm+kwTc6GTLzS/fzL4j4hAwgr6FyTIPJBD6jEiQrxMAfFUHQAOGvxIC5xF0wDALAFIxMkCd4apfgaPLSJvMCCkNoisGqwpxph6uBuXMMOaMkNQZPlJNwnkg9ZicCbJ1o0cdL2aaK1g8axDp3YIonzYkaqTpjJBFqLLsxuzEzzEr6SSWZZ9DZ8IhJAbOREbgIiT79SLRvxdpQfORHdKHfMMaFIasQVfc22iKeQ1VEXtRGbET42OPCjWlN+0MluVewOGGh9hbd0us+A8038dr4+/ivZ6nWF52GTvrbuLdcd9jb+1dMVzYUHQdB2sfYGPJd+hN/wxLci+gK/1zrCi6jFPjfsK+ilvYWHgFWwpv4v2GJ1js+BqLs7/EUqbk1T3GR+OeYm/5FTRGHEEKJWvBvYgJ6EKEX6sYsUb7EAQ5C5uJrKB5oqemnZU+5+NhmFGc1zgZH1Dnq6RudF2hJVehdBO8qZKoTKUGhf2c27ESlDZVSxPka0TwE5u0IZR1Kf4nD29i3HzSXEPNv/SsGZtUfgz0srhQVpcr8z5yQxntEMats3OBEOdDWYnSIHVUGqpNizA/4SS6ow+gxb4ThcY5KDDMRU7wdKQHsKUfK+awsfS89KxGSkAHisOWIjd0LtJFYtiFOP9WxPiNRZz/eMT4tSDKrxkx/i2IC5yAJMMUpIZOR0JwD2KCJiDSXwGgnVthSQishsmzBAZazgkI5golhnxBcbQR3uLgyo/tvh5iz46GoWM0Q2UFSPBj18f5vwkurAC19ncwAI56xR/Ow9gpBmodpcowEmwh+GkASFL0yJd8MYrnZR7NDWZwBaiqQBcBPm5/yQ1Uz93ARckA8Kn2liCn5wkzTe7lF1W6nJLMqT9n9ef8cjCsXhkYxR+OVaBeCWrkaeqH+8Fv0GqbQKgkcwNaYbYNqhXkYDVV5b+y7RhOX74IZaVPedHwGAEhbocDRiUjeHSqgJFw9QiWtNManSzpcRwkm92KpDKM9a5BkncL8gJnoDp8NcpDlqCWF7htP+bEHMW2zC+wJv1TlAcvQoJrI9I82hHrXietubLsIXWH2uVI+I6IFYI055J+rAi49RseLXNC4QcSBDnzkwpPzf3oJENwowRId5ceLmt+A0YybU/7WlYQbKc8RybC5F4umkuqVKTtYgUsumVNWC8OyvSaowUYFyNVcjGL/6BPKyK8xiLGtx0JoniYhYzAPlSbd6PctAON1oPoc5zDjMRj6E39WMi1WcY+oYo0WV9Do3UfZieexvrc65iafAw5YeswNvowOuOPody2F41Rh3Gg+j62lFxFW9JRbC67giP132N77W0cbn2KTVXXsLDwKyzMv4CtZdexq/wuVuR/h63lV9CRclziQWekf4aDjffxQesP2Fl9Gy2pp9GZ+jm2FF5DX9a3WEZNb8EVrC+4infqHmJ/xXUszPkcmWG7kWZYjhj/TkT6tkruCp2phShOIrN3m/gvMsMjwWeizIU5N2WAEdteBhrFiMKmFpGeyuaKyw+GmfNmQrkbt79icCDLCV7gqcr5RRvss+rTPSLV6zwAgmQH6A7IXI7wa1UQPIEhWr6PZBk75QoXkHPtVO8WVIXMRmXwPBTSts1zvCy7uIiZEXcAa9K+Rmf0YdRZ16PctBTFoQuRLRVgJxL96IxUB7sHDTeKkeDbilzDbJEUkg4T4zsWUT51iPVrkUMpKWljbIOj/Rh6Pg6xgRMkBF1aYP8WAUDmwZhpQMwliGeZ0GAY1E75KdkXVLEwioLdCStARksQ+DgDZQxtv63ciAgEuLOajlAAqIEfj7TBggUK+JyYTinzvwAFiiKFU7w/3alqgI7HxasfRmkgSD/A0a/w0fsvFaBQYRT1RT8CgiRKa5khenjSYCrMqy/5SpawtMBa5UfTBHGOecEbo170h88IC0a9pITJcgh8YrA64Boz4uUgjHyZj0RztdEZaIE1xxhZkVuFVGnyKFJcQG7ThkUKAHrzP3V4FLzkRMJvZBwCmLUglZ8GgHSToank6JT+2ESKym1uZYj2qESK7zgk+4xDduAUyY9I9e1AbfgqdFp3YXvmOcxPfhsJni0wO+chbHQO7CRC07FjeKSAF9/YXHyQDhM8Kg1+I5NkMeLFQbdunMoLgQl6vBjEHVvxAflnfPOLrnhIuPAHWRXSWEGZK1AOpEwVeGF5DktDUVQfrH4VAq5i1S+GrVqQlFArKBNU9AlWLuoiZiXDqIBK2BjeIzMvtkidSPKly8wC5BpWIidkNYqMm1EZthuzks5gXc51LE35Bn0plzEn6St0Rx1HX+o1LE2/hIWOiyi1bhW1ydSkk5iUeALdiSfQm3IKix2fY17+WXSlfogJyUfRlXIcc/O+RVPCe5iQdhLTss6iI4nLlbNYXXQF60tviO54Xdl3+KD1Cb5f9P/BmYm/oK/gCtrSzmJW9tfYW3Ybp8b+gDNtP0kA1PbiWzhUcx9v1N3HjIwLGBv/EYrDtyLev0u5UYslWgOsJIl7UkI4VsjiNDOgi4oEF7kyZ7dBwI/EcotrJSI86sRlmttf6m5DXYrECTktnPpxh4RbKQsrBX5sV3lR8zWkHySBT7/J6UAor7vIIW1wlSxtBX6KHkPwo8Zdzcy47CAdi7zUSI9KlIfMxDjTWpQHz0WyT4twEevMi7G/+AaWpJ5Fk3UHGqwbUW1eI/QuzgJT/emiU4dIr0rJCLF7lQmw54TMRJFpMZICOhDtU49I7zoZkcSyvaWWnp/zadSIz7S/qpBtr0Qa+LXA5tsEu8wBm2DyqoSR5GgCIB3YCYIyf1e+hgRAFWxG0GPlx981UkZHnP/x2vAazY7GJksQt2H/f8b+M9qu8zoWBf0skggkEQ5wcs4555xzBA7CQc45EIkgSBDMmRSzSIoSJYqSqGhJtoJtOUhykO1rW3LU9b1+N/bt2/2eh/X69egx+mf1qJrfXGvtA8ivf3xjh7NP3rt2zTlrVgX2l9D/5aSxIgzlb7C8YglMQMyi+HlDeTgGgr6oYZjjoBgs/e4vTzLAWPendThtgQQGuL4QG733FxhfJIPZYJcEQOYJb1ST0e2yXHltVvu+lOwAaCtytQI90+3UYOsGnmodAeBGIr0FLPl2SF5au6ZJXK+hLyBLTPbdirZ0CgAJRNzU4MocN0aqMimPoWkq9VVmYkAwqswgC+T9k7Iuai/cge7iFblDD5YexjC3RcqOyidwuJQ6qyM40/wmrnR+JL+35vw51GSOoTFrDk1Zc2jNXkReWpsYHgG5QsOQSX0fc41hqdMeHsPL4Hmmhm+HtgP4hKBoln0jc8IgQ2yIATD0CAmC7AcWSEvGRCybNLKMsJKCIGhOwwRBagjJAk1MzfJpUSUy17i4UkfbLa7SdRedkCGrdIOVj2C85kmMVt/CtqY3sbPxfRxu/TJuDP0+zvR8F6d6v4OV1i9goeFtLDW9h70dn8ehbt5+Hce6P8aj4z/G6ws/x9Xe38GDI9/DyeFvYq7lDcy2vI6jfV/Hjbmf4mDf17Gv+8vY2/Ml7Oz8DPZ2fogzfb+Lx6f+HK9s+xle2v5XeG3nz/G5/b/Ay0t/g08t/z0+3vu/4u0d/6C1uw93/TPe2/ELfHrfz3F9+o/wye1/izd2/i0emvpzXB79fcw1vI7+ikuy3m8r2q/cEQrE2ws5EDqsuEkCnzFiBhjRYJS392nThm48XHejgoCGo3wjYY5vc9Fu9NedVo9VPVeKk7XBMSkmTjBjr4+M3U7M9PV/FQhS9MvnAAcirg1kP6xbudW9+fvQnket4ZwE0J18XtLkt2AvxkrOavg2T21n+QO4OPg2vr3vH/HK+I/xyNB3cLHnSzjU9hZ2NT+nEnio4jh6SumItIKu4j3oLt2P/vLjWGy4JXfxkaqz6Ge/r5SWcbvRU34YvQS30gNoobiZSopCmp4u2ZYVZTFkgOoDnkJ7+XE0FK+grogSmEWVvjRIYHXFHWE6w9TRKFVZ0Hxe9qGUTFc9P8v/YOmreFy+HnSdSZHmIi/wiybAtcihA70GH1XI2lip6pIMTyxPp1w5IBmbadJiwW5c3eUx3TJd7ssMAK3vl4cNa/OwcR2Psz/TAXJPmCWwgZ8BXawBJAgGAAxASPdom/jaEMQlMJF/oAOghh92TBJD4Av3RSYK1WHqw7G3u0fTKaYjlJqdAjwOIXii61t5LFmOWyNkguwRVjDkXO863CgZEDDW5UyhIWdGRqmD1UfRmrdd7sL9xfsFgDzcAlmqeRCHGp/HufZ3MFx8TCLsFmoMs+bRlrUNkyWnxAQJcALgUIaT/bHBq7xTPdlNHE19IIGxeEs3CreYsariAMNjeMgo6X8mANxYG4Eg+4fsKXHvmGt3YhD6fD6h+O7KUj+AYMaI+oNcq2IfSWYLChPior1Ni6lvIwhyp7i3mIYKZzBQ9gDGqh7CZM1jYoOLNAdoehP72z+H7U1vYJmeeU1vYbT2MfTTzLTqBkarH8VYzS1M1T+NueaXcbT7Yzw+/hMc6foYh3u/hBlmiDS/in3dn8dDsz/Cro7PCRCX2l/DfOvLmGh6HjvbPouHxn+kAcpz2/4CJ4d/iAcn/givLf4tvrj3n/HVA/8rPtzzH/EVAeEv8Mzcz3F84Ic4PvRDPDz9Zzg38gc43PNdnOj/LpZb3kN/xRW0lxzSdgwzmJsVJ7nb/BfpKq3sDj8MyloRO2bflKDHnA1a01NmRD0bXZnJ+vi1Wgt36u9p6XRTiuskkNHWic4/2vYJ7Q1eZ7gPe39qdSj31lzECZgsA/nmxyTE6swxjBQdw4XmT2O5+qYsr7oL9+Fg09M41PQkdtQ9hHPdb+GzS3+K12d+Gx8s/wg/Pfbf8JMj/w3vLvwUD/R+jFM9X8D+ttcwV/cQhlnClh1ATynPfvSVHcF49UXM1j0kZ6TRam4LsezlG8ROLRB0FO/VBhV/f6275dP0lH+PbbYFUrQbfXVnMd52E42Fe9BAa6ySPSqBGwvpcE4DEjNJrcul2QfzeNgm4OoftbK9UnOUbOX0lwBI8DMNIMkBk+EEhqEfqDYYFSHUAEaTX1aJZIIGgBH4BQfoiAVuqsKWjTEImlawIgihBYC5AkCBoIYgBnwySghTYJvsGtCtBkA7hq5mnx8GHsoYCZcJILSAknACRbUtEdbp4fr9/KWqLOEpIZK2PGHzDFOWMFfl0qgR5B+yS5cEP9JsskAJpYNekPpBfoz9ODq51HFIwijCvHmVGc3UUzFYpnAXugoZpL4H4xUnMVl+Fvvqn8KBhuewp+4J9OTtRfnWHgzQoTh/LwbzD2Ki5Azqs2ckiSGjy6d0RT8Lv6d5Bzqo5cj12oCyIK1T4McBCoGRjzG5jG2PkO05AG4hCG60wYiVwvYYuVGHAYxJK9hH6lOkp8S1AkHbNaXtl6/WOSNkchm97NoLGSFwAJ1FnBSexmT1DcxUP46pKg4LnsJkFU0BnsJ41WMYq3oEI5U3ZBjK1cKuMjIBpr1xa+AseisvYaL2GSw0voptjW/iaPcXMd/yitnmt76NQ30fKf1uuukljDc8jfGGpzDZ8CyWWz+Da9QbTv0xzg3/EBfG/gBPzPwFXlr4GZ6f/2s8NfvXeHL253hs5i9wbfxPcWH4x7g6xhL6D3Cg57s42Psd7Gz5GHs7PsZS0+voK38AzQV7UJfHpX2GY3EgZPvT/L0JeExR6yQzZNkbwJDXlVHMXA4NOxjoQwmKJdTx76YVOCa3BQcXrrVxkGGTepv252y1LBj9v1gSb6G7Cfu8ZP82ydcwINOcYdj368hbwe6KW7jR/mXsrXkBfcUHZDrKN6rrHR/j5dHfw6dm/xS/sesX+OmR/w2/s/8/4S+O/Q/88+Vf4p2Fn+J875e0377S8irm629ihMON8sMCvoEKamDPY7r2KiZqLmGg4gSGKs9goOIkOpnrW7hbpSsXCFqDwTDzSehGoyQ+uhMp0H0MreV7Mdh4EfUMfMpn1g5T7biyt4BGWuQT/HIm0UBDBNp6cXOL4CfpWi9K00lUOqTv1bprOkGP/T9uf8V2eGKHGoY0IJeD0TABzmI5nMbrVcgUuQrrbm7YTGyRoz1fN9Uh3rcS6ZsSAEjTg/vXkPlZuRtbY4VtkPUB/NjXC6VvxAIJfKsBURkiJoqOgFAnDinmD5o8dp+Dol+vsF9S0x4TScfGCcExZrPtDOazHCQLIgiQXREQ9c4SmGAEhJwWD2ha7L1BgiCZG1fe2oJsppWbHwXb0cv82hLmhZzBrrpHsVL/JHoL9mtXuDl7HturrmBb5TWMlZxAUVqPxNsqbVnmqhdIzWIfireYezR7fwQ4/pxFDILh9gfLocTww8CM014rlbRLvCkug00yYywwcxNfVFZOOQg6Oyb7q8m3F2UJRdkZsYDapBXmPEw9GcthGrLW5S6K+ZAdtRccRFcRZRPnMVb+ECarHsNwxQ0MlT+I4YrrGKm4joGyi5bmVn4uRF+ybGIsJqfL59Bddg6DVdcxUf2EwoQWm14RyM02vog52fg/i5mGFzHbwNsvY7H5TRzs+hjnh36AEwPfk9j56viP8PDkn+LJ2b/C1fE/wZmRH+Hi+I9wfPCHONr/29jX8y3s6foqdnV+BcutH2G55UNM17+KqboXMVJ1E92lZ9CYv0MA2Ji/HFjeLgGfdJJ5exWk1BHCjKj3I9B0FTIrehnV2cyHtjwOlr+N+QS+cMgSBYDm+sxtDZ/6ciBG0wvb+Al9QP6f+WJO7zDZTDo3QOgGMywLKe77dhXsQ3/hYcyUXMFK7VMYKD2CqvxxpcINFp3Bs+PfxxeX/wGfmf1bfG7xr/HRtp/jxcnfw5+f+e/40Yn/huvD38aFoa/hxMDnsKv5ZczXP4rxmosYrjwdwO6USl4KovvK6Bp0XCbB/RqCHJSDEs1NmbinQUYh/3a0up8yzz8dGrby+WOhZCxz6/LoZDQlYXZ9rkWYUqhNtya+zkhCSjII9mS77PkxA5w7/lxuoP6Pm14kMjQ/aUFRWjMK05pQEI7AT1rAmnBYBocSWC7QAQA9BD34FESl732xgYtKYiuBc8QAkzvAfgiMZobATZAEA7xTGXyHw2YjS11e2pocfyh3ZTVHBh336BJyGyC6lxdprtlo/aotEbPS1/4gszgEiHz3YHnJaRL1gv1ifB6qRCNVsr8KunBkhGEIJ27ZU2jKYZbwAlry5tGRvxMDxQfRX7Ifw6XHcKDpWeypfwqDhUflGN1buBvtOdtQnT2kxm3eZttjFI3Xz9Okn4MsVKtyYmj8Z3M7pFs/p4GfXbppAoEvbyvdZDggsfsdBE06EzSSPhAJAJoEwYgJbqG+iiU4Q91p6Go7pxqOBAcSyWbEYPiENXt+Wm810W0mn/vE/BucxkDJBQyUntdmBHuFPcUnZLvFXWOyxd5SbptwuEDwO42eUou6HK28gZmap7Gzgbu1L2O+4XksNr2Ebc2vYLHhRSzUv4jtTa9iufVNLDR9EsvNn8JK+0fY3fFF7On4Eg73fANnB38Hx/t/gH2938Hxod/G6eHfxeH+72J/7zexq/OL2Nb2AeZa3sRM0yuYqH8Cw1U3MFz9EPrKLypuVA4uocTtLjwkIXBnAYOLGFm5G615PCvoKuAEmLIXisd3a9uDuS08BDoOkBS1ygGYpDBLegPhGwsP32iYbGZZtnT7MQZvOdG0eSKb6dbwpDt/H7rl6rOEVvZi83ehLX8ZA0XHMV9+DbPlV5VVQ03icu3DeKj/I5xsfQfbq5/DqY7P4sG+r+HVyT/CC5N0+/59fHL+z/HI2A9xvPcLONL9AQ52fhq7Wl7Wzu9U7VWMVLHMJdM7gYGKUwI7Dj6GK88JAHs08DiMzuJ9srmSu7Ps2Qh47H0Gq3v283ToVUl93wiqcmjsa1ndAjzl9dht9t5pW8e+HwFQICjRMwHQ2F+xvD7bUSjjExKYZuRtbkQ+oy831+skwS9b9nokRzYJjmyvEl4EtplGLCqVfrm6dAj5ma2mUDFz59tlMDz3huN2WGaXxcvCeBCiKe8dyuFwCJDs4WVvqQtRm25HQzPCEmy9r1gg6KHsvJRNTQBBqbrV2DQAjA1U3TAhYaHlrtJRuBKjNWmg2q3F68aCFU1FjQ12qQdI+k0gLEvvl0avlo4rWXTcIAAuSjBNAOwvOqBA7emKCzje8ir2NTyH/oLDGCo8gh2VN9Gcs6ivSymDkuw4ydWk2oBYQS4siZl2lUaRdC8a2EfKGIwMEsj8yArZByzZ2h+cpQlmbJK3qVxOAqSAbxPzT9kHNAC0S5dXGAvksCjqC2qpnhNwH46408iE+oNkhdbMp96MjiMUUvMFziEJGdFBAWFn4SF0FjKdbT+6ig9LOtJdYpfUy3F7gkMUmrLSLp7GodywmKl5Akt1z2Gu5glMM12t/hksNT6PuTra9z+P+foXMF33DCZqn8BU3bOYbXgFC22vYKHlNSy1vIO9HR9ipeMj7Or6CDs7voBdXV/Ezs4vYEf7B1hseQczja9isv4ZRWkOVl1GX8VZdJdxyntCaXpDpWfRR9AuOoyegkPo4eS74KBAkD1QOuh0ERBDgLlNypclJq/Osr4pS2cmvBEA5ddH8wtugQgAxvUmQjZXkNEpXSf/FwI+hXVzoMXnQZc2lSaKz2Ku9AF05+1DX/5hjBefwxTZNAXYRUexu/ZJ3Bz8GOfb3ldcw3Mjv40Pl/4BHy39HO/N/QWenfw+nh37HTw7+vt4fPh38cH2v8GLCz/G2YGv42DXp7G/813sbX8Ly81cd3wKsw0PY6T6PAYqT2Kw8gyGq85jkEyw8gxGq85jtPqCSmDmanNnnrESZHRydebvRtNhlrFidQaGFGVTTcG+JQ/lLZSXVWlvndWGWdZVc3c5l2+4fAM2IsJFBuvTdwoAKXxmCcxIXGaD2/TXBiDW9yMIGgBS/kJMIL6wOvSeoLu/iOGJ+RkAciDL2N/MNLaQKkI1SzVLQggt4FuTm3KSoCjHGJbFEQjabnCqKYL7BNo3TaN1/r2lwRRBwsPA9Ah2xXKYcbdp3nbw0+SYLDCUwEL7DcYCLX2OFlo8sU6Q4esERZonEATVRN3UiR0DT+DI3OvI3dQZIjb5zkNDBZPIEAA5RWbEZi1V9lylyxxFXfa4WGBXwQqGS06oEX227U2s1D6JocJj2FF1E6eb38TO6kcxWHgIHXQEzhwL5bhlmpCdmt1/GNwEdkbNIkGX4GbBz816J6RmkDGc9VmzKNk6KAYnMFOviFsgNEqwjAQKpS18yUTVBoj2QtNgRJsGXg4TnBnexEGMuY/wDYFP1vKMMSV7qcQh+OVQLM5hiU2MOS2uz+He604bFuTbkKCjYD+6CCZMsSs6og0T7spyhcwA8LSBYvEJTNVcx3jldbmqjHAPueIypmsexUztLUxUP4LpmscxU0fT0ccUPUnfwqm6pzHf9HwojV8UM2T28FLrpzDf/DoWm9/CfNNrmGt8DdP1z8vcYaTmpvp93aUn0FF8CG1cXSu0FUD+XL1FJzBYcgZdeQexu+Um5muuGOjl01dxB5pzl+WiQ+dw7lJzwsvVwtKMERnS0nKMjI+H1+lswpQ3LvubdZnZ3svxJZ2tDROtR7o/lnfp3WjPW8Fy+U0cqXsOi+XXsavyMexli6D6IXTmH5Q7+W/s+yd8Zumvcb77QxxtfhMn297B8dZP4cPln+F39/1PfGHxH/HcyB/iat838Ojw7+CFiT/Bw2wb9HxZ4Lev4y3s63gTO1texkLDkwo/Gqt5AMNV5zBa8wD6K1gOn8IoV0Erz2FIJbABIEtero6S7dFui+40PNV0dvH4CcpZ6GYeHG8o3aL0hyDI+6l7pVUdBzrlWQH4MmhkzDfhnuDw7qBnPT9tfUTMjyUv2V8MgLmcAIsBUvJCyVy1tkPyGY2pmF2zxY92f8kAw6ouyRcJ3Ib1YbZBVcv6on/9tfX35Pxy/T25sJOjsxoIzSrLN0SoCYyNERSYpHI4NkdQaJJYnbnIqC7XVgjZXrEYoF0P4BcdMkIDP3eR4SDE111UCgetoOeLRBkjbqwaNIMEIjKqeq7BFe6QxsgttTh2l8GqJDNsxHJa24/qrBFpBekyw9OQO43m3DmdvsKD2F7zMI40vYzJ0gvYXvUw9tU+iYmScxgpPorZinNoz10MUp0Wlb/GUAl+rcjdzGYup8CMz+TH2fDtRXFWnxgce4KVGaOozZhCQ9YsWnK2oSNvp6y2KNxmCSvDBYKgUrICGww9JmOGAQTDpkjUD9Rk2SaN0fI9V/M0oeY7NDVak3qxszdoq3Q87A3Oy3qrLpu90ZXghLILnYx+lHTmgDIxKKXpKiQYmk0/wc96aYyrPIcuhkyVMM3tjEpoAiEt+wcqLoglDlVcwUjVdQwz77j6Jmbqn8JU3ZOYrHsCYzWPYrqBKWbPK2t4tvE5bayQMU7VPYXJ2ifk2DxSeR09packdeGEti5/G2okwl1Ec/4K+opPo7/4BDrz90tQ3Fd0CE0523T4O1obgBNLsxiTyUQ2mQ/7YQshqpINfU43ufO6HeVZXIWbVbg5g+7JsvM5BAkrbwQ/lr10CqfAmcYIzTnbsFhzDTurb+JC86dwruVT2F79KPY3vIxbw7+Nb+/7z3hj5o9xvufLONnxAQ63vYND7W/jkZFv4cXpH+Kx0e/hwf7fwPXeb+FK7zdxbeCbON3xRTww8G2cGvoSDnR8GgfaP4X9HW9jR/PLmK2/hbl6bu9cw1TdQxitviRD4IHKU9oHJgD2lTJ3+jC6Sg+ajVzpHrSVrljiYs64rO7JCCVk5m6yAM0ubVeZu+i8PaBBjoWVcUedj6M0i2Vvl4Y90gBmsBIL018BXyx5oeiZ2j+eXJGaWrE8HpoheLgaAY+gaNIYi92lj4C0fmEQaz4F9CwIrE/AF2R96wr/9dfWJQBQrC+ciAUmANCE0kEUHXZ9LSrTtH9agVtvJW3kIahTGADPQpb8ujE/f4yVwQRIIng26ar6gRxpm84nK9r5IyDGABgB4UZ3i7CkePuj2h9X/QYBYGyuavSbU2OX0DBy0/qE7FnQ9r6WSXNaP5qTHdZC1RUs1z2MvoIVTJedw1jRKckVJkpPCgDzN5N98R/JSS/ZKEPejX3lb6EbCE0wqf6n/bdtCXj+STFlM1k0T+gTGDKQvYWMI2dBtylt4bSYGinbFHEnGV+dY0+QZXE8VPGpMsthN+Dkz1EgNmiJdkW078rg7iq3SIZNz5Y1FYBvDrVZdtmQsyQjVvbMOjgsKNwfpqiU0exVGekA2ZbPaaoJiblGRnbICbPlHh9Tn7C//KwAi73C3lKup5GJXDK3msqrGKl8EKPVDwrYxmoo16CX4U0FPo3X3MJcwxOYqX8Mo5pGX8dA+QV0FB1GS+E+NOTtUK5upYLnKf7epZKXPzdXyyhX4boaS/86/n7KXZnRWhsHElzY522CAUtfsmOCIb9mQz6D7Cn4PYRtg8+hqXQPimh4EJb6bQps1mY0PSDzI/hxQMLSkVPe3pL96C7Yi52Vj+FG+9fwYM/X8OHi3+MHO/8Hbgx8DYdb3sG5zi/jRMcH0vRd6f0YZ7oocH4He1vexJG29/Bg37dwffDbONz+aexreRunO7+Ic31fw7HOz2N388vY2/o6Vto+ienahzFX9yimuRFSewODFefRXXZMPcGx6ksYrjiDwQr2cRmnYC7qPZVH0VlxwIZkHGow6JyZNXmcAHMYwjKYulpudZjpK0HQwI8CfLJDE/+T+RH0VH2lsx1DGRrVETwdKNbrkRNfA0Hr+3HaG7M+2wAxbwBThBgASiLnURtao60Jq7bx3IEkbaNvsfHS2J8B4Pp7sn/JHeD192Tj3ntyNA2+j4C4htdZBgdQDG4xm9bnaz/YsoQpjg5fTOWsAZ85yDBek3kicdTm5nstf5iXDn5JALy9F2iWWgaCQRqjaY+ZJ4gFEgh1vBz2/eGwPaJ3E1+pYXlqNvtkgmKDlM6wRNShINOyR8okoelRmVybOYoGlsS5s+jIX8Jo6XGMl57CtuoHsaP6EcyUXkRbziJa6c6RNaV/LCfRVvK2CriaqEErOaAcWK3zZRgro4ZPe84CKoqhe5GXxp+DQm6GPk3K6JUWX1ypK6XoO71HoMmBCDWCdmIA5A6xgSBB2MpuOxRfW19QILiFwmyCsw1KCIAqjZlUx5KPJTH7XxwA5CxI9iGJBPeK88gIDfxoxGqJdRQOEzDMMKCZmyaBNVJYzIEKe4dcweMuMgcmlNt0kjGWkDXShMA0iH3a12XT/iL6y85pEs39XYLiWOUNDVZGKq8p78TA7wH0l5/WVguBljIXTmxrcubUt2NAeYt6esztMEE8mQuPuTEPy3GliPczbCt3Go3sBRewF7hdvT7aUVXmTKEufxGdNUcx2nITuydeQ3OZAyDBj5sd1nf1I7cThR+NanI8wN+5cA868g+gK38vXpv5Af742L/gt1f+Mz5a+BluDH4LRzs+gxPdn8fN4e/jSv9Xcbr7s7ja9xWc6foQhzrexsW+j3Gl/xt4bOqH2Nf2JhZqH8O2OhpavI6V5k9iW+MzWG54Dkv1T2Gy5iFMVjMWgW8ol9GrCT3X4miEcQZj1Rcxxp5gOXum+9FbcUy2V/w962VjvxQGIgw8n0cDsz9yp0MIGQccfCNx4LOyl0fhZdEx0OPk17R9rIh424YgBZKzNSOf1ndpdih3ydtUh9zQ94ujNBL2VzI9jXNAZH4QSe1s8YIskOyPK7okaTJ0IRCuox0WAfCeXD2IJe69oRQm+9tAbeCaHLsMQxEKpbkhwumw7wzzRNPi9b5BEh8CoAeve/h6nDR3BwAkC1RPkEBYkiKLiWz1uUJHENQxENQ7AkthMcFQDuvw3aQBeSo1CYAWup4nvZ5ljqhnKPcJK5M9hL1c5XEvqli65E6jI38bejgcKdyP+YrL2N/4FHbU3EBt+gTqM8bRnr2AMjIrgkywPCrZMo5DM+/hyYvfR3H6nCy/OaRhb0+MThNb2v33hRLZtgN4n+/3Evxqs6ZlhJqXZppB6y+F6bAbq0osbsxP0YIRCMYSGX5PgqyBYFi/CiUxJ+a09SdDol6Q6WbGBGdRm2V5tByQyI8u2zSEFgVJZ2RLrmPvkOUzJ8kcpNAyvjF3WYebFhysaOOimIMV7qYSBA+jjQxRwxSWyqdkTdXH/V2Wz8XH0FNyAr0ldGY+K0MDMshhls6MrSw7q8cRYMk8m/J3qYw1oTcjBJbF8miEQUMN+fPxfxBcWOS+rUk5c1ksmtICh2guu01ZLQw5KldJOCsDgP76syjOmJE4mvkfirrk1+Keq7ZybCNHJ7C/4SL2Ig8qumBn3Q08NvER/vjsf8VPDv13vDr9EzwzRkuy7+PqwLfx4OC3cKaXpe3HeGLwd/DC2B/gXO8Xca77I5zptNJ4R+MLmKy6iokq9lWvY4lelnWPY7H+CV3O1T6CieorGK+6jLGqBzBcyeHHWQxWcUh0XPu/HIBMVF+QRpDW+vwYjRBauf4mq/tlMUBucbBH3FK8S0lwZMjyIsznpgqNGsa1mcUeH5meOTZx2GGkgiWwNH0BAHn0xh/6ftFhTy+QGJW3YeJr2x4WqUHAo6TFj6dUGj4k1uEoyVN1atG+vJSu2RngvWuyf0nmxw+S6ZEJ8kgYTRBMnI00SghiaV+T42VsnBAf2yix46FL0efcBoQhgziRR2wM0UDQATA18Z07gA6ABoLRpFjlMOlx2CMOIEgmSBDUpV8PR1KaIKchEJr7NFkYBdT92uuty2I5PKEBSX3WONrztmGq7AKWax5GG12BM8ZQkzEewM1AVTKYjHH0Nl7HTN/TKM2YtJW4LV328bQO6w9u6ZKjNU9R0AySnXBiWJ3J9Srb5mDZSiCz0plbBHxHbbcpo6/HCdSs1JDNktburAxWLzAMRjQhVjnM7RF+T8pz2LMZEAiyHCYQVmYyDJ6syTJKGPpDTRwlNLLn1yYELfunbH9VshorofkxRkVSZ8ihgrSGvJRjte0h87RIdLwHrQX70VHAviKDh3jfii7bdPbr2C7vEZXRg2UmzRlkOV1yHK0FezTAqOX3o8CdtlU55tjMNxMOgOTLJ9upToEWjwZDEumyD8xUt1GBFvdXVQLnMr1sVC7GvKQJBdcPizOHUaCYy+5QAruxKbdxGN7lZrVjMgVYqr6O/Y0vYHf103hl+nv4xfX/N/7x8v+Bb+7+BV6f+XM8Nv67uDLwG7g5/D1cH/otXOj7GNf6v4WPV/4RX9r57/Ho8A+wv+V1bGugy/MNjFVdxCjzgMvP6JJrbQv1j2Ku7hHM1z6KBZa+NXS7uYBhAp/K3VPa9SUA9leexnjtRekE+8toFHFAAxLL/diLpsJdMjZoYCtAIUhLJijPW4w2Qyh6pkUXy2IGlHHQQbCzcpd9PwM/tZzI+LQO2oqCdO6+t4RBofXwrIKzYadd2sob21+a/uq1zx6fDTl8/mB64xB/6VsgwYjZmF+cb77xXg5yoxI465f3rcnB+rutBPbD++4PZbCfjQEEo42RhGlCvEUSX/pxkPTrDoReHntJbQwyXE8AoKM5/xAp4Kd3hVQQ9PhNgeAGA0ECoPqCcpQIE6VQHmvJOoCk3cd3odtBkCttXJ2zRDqGow+iJmvYQLD8rFaThooPoGQLJ1zc7iDg0MCVzI5ONUPI38IwHDPBtC0QGjeYJpCfU5jGjZFeVKYb26Opa0febpmvFqcPi7FpGLLVnDPooluUwVQxY44EMuv1WQlNQOP2ia/ZEfCM+dnRdd1mKeJMMKzRybzBtINmuMr8Ytst5guaQMHjMY4GfJTTmGcdS+go2YymocrJnQ2aOoIm90SXFTDUzmFJ8UE05VN3ZxGT9C8kSNaRYcp+almHK2wEOWn6CveJOZIxdhcdEzhyOEGWqk0Esc8FyX0KtvYGTz4LsRc4ZYXsDe1Tm50Vm/zm5mLBRpILKZKAQDaO8uxRuRDRZYcuMGXhsSYjmpLEyI1q+TehS3MXy92CPRgqPY6FqodwuuVdnG9+H7937D/gT8/+D/zJyf+KHx3/T3h3O+Utf4jHR3+Im6O/i+vD38K5ni/h1emf4kv7/w43R7+L4+3vYaWRNmSPYrHuFmZqHpTFPS2uBsqOYbzyAa23Tddci7wAJ6sua8rL3V4CX3/FcfSWH1GsZ0/ZcQ1DKIzuo6VV4W65wNAAoaP0iDI+Wkt2RwDYXLgL9fncqFlUOcweoZlAUPoygkr9Lfh34749/87cb+Zzi8Bnk18yQAKgybs4uKuPe/kB/OwErz8OQKNjK29sjclsJbFwYceAURrASIkS5g+hbWdgWMSpcCiBE8wvngQbAG4MTNAAMYAh7xOzy8dGngCA/JiXy2J/CbBM2TMmELJUTgFAZ4QxGFopbAww6gEm9ocNCO1k3H87I4xYYXQooLTGqc7q++nLx55h2C7heN6GJZwWm7sMexlUtFdmUUxNhjaCzoIdmK+6iIWqi8oOKdvSpxKY1v2FaexxEOB8z9dKX19700bIFuoSBwU4FFOzz0d9YUPWnBr0Hbm7UZU5JdNTrbFlTaMqc1yAXJfNPeZZ1GSSKfI+ymcM2JwJ+vTZjvUBnRE6K5QPm/qg/FnZF7TBDZkhAVGZFCyRAxh6zi1BkSxRTEe6QurhJlCVGfJKAhskg6yQV6HFftZok2AODVxH47CkkOHiOzSxrcoiSNrHq6S345DCQsdVUrOcpVg7lwmAu1T28rDvx8exf8dNBfYu+X0ZQE+jUR72PM1VeUzlOgGSbjm0s+fv5Wls7rhta2oGltT+cbuB2bf8XtyYYXnMnmh7/m60cGski+7QxpLZJx0qOYzZ6vPoLFrBYs0N7Kl5Dqea38X5lnfxtW3/jLem/wy/ueef8I9X/gXfOfIP+OTMn+G5yR/jqYnfw8muD3Gk/V08PfFDnOr6AvY0v4rl+qfl8rxQ8wimq65goor72hfQRxeXkgMYLD+OaQYdVV+UByA/Tieb3rKj6NE5os2P/jJufYRMj+KDEkJzK4T6Pzq+tJccRHvpQbSV7Ed72X7FWRoT3K7eYG3+nHwmlf+bzTcO9gGHw6ob30AN9OTsQsYXdnzd0YntGYGfNK1MhbQBBo85PZvAma95DT+1GktViB0yvEjqEgYeSSA0AKQrVTxw5YxCIKhZRBFzz20IQsBbd0924sQAqEFIxAgNAAl+BoAMUye4GfClAGCCDSbZofcQ7wyAt/cHo4HI/WXB+dXEjvHhxohbaxEIqwWGcX8wZooCOr7DuLg65TEGlmKD6kMYC6RcxiZWNDcIE2Iuq2cPoy5nHHXZY2jMmURX/g4sVl/B/sansa32Olpy5lCY1omK9AFUpA8ZKImBsDdnK2+c1GZtakb2JtPukeEpM2Rzk9kgkT1lUqA9ox3jRk5hc7ajMXtJIFiTMYGmrCWZYhIAyRzNemvA+nzsZ2bwa7L/R1F1mAqzhHatYNALWn/Q2CN/ToImAdRcbMysslCX1ivzwG8vHbXSxRKeL/4MbgBQJDuOigyCctg6YTktV2ATX0t2IlBZkPia7NBCxcdRnmWGA7wkgJI1kkXycbxk7om7XrOnyF6kmTyQaU5KPmSuLGZIGvX5FD7ETRiW7/PS/9EijGyOpqYWOWApbZ7MRmZIuzQakRJUW/Otl8nJckf+HnQXHJBxKcttftzMaGcFrj1F+9FfwsHMCnbXPY3jDW/jSP2beKzvO3hr+i/xythP8PG2X+C39/4XfGnH3+KlqT/F81N/iBsj35H0ZUfDs9jX8jp2NT+rWMtt9bewWHsT01VXMVp5FkMVJ+X0TADsYtRD2VGMVpyW/dVw+QmMcMMjyFvI+Jhl3FvKbZ3Duk67++W+59BZdkyuL+ztmeXVQbSXEBz3o7mQBge75PJMo9Nahp8r5nJKIFiTR0E43+BYIVCyRet/2rsFoKOd1ZYm5G7lc94Cz2ypIU52o/cnYy0VbckliGBnHyVKykCFlSDJkK3MusOzWd1Tk5w4kr6w5I2BT+Fuus8wZtP6gn/9tbV3Z/2SoLf27gQArjHAI/CRFfI+lcBrc7FxHY+xPTLB6CTAL1kKry6LV/cKU3uCiXLYtYEBAF0O475esr6+3470P/wDesiSAJCXFr9JsWQKIN7h8OPeN4xtt1gGm1RGRqshjpOC6abcWa3MteYtoKtgJzrzdys4abr8Ag40PY9TbW9gouQUmrOW0JA1bRkHHH6wZ0cHkACEvs6mPFNq/DabKzRBkADkfThKUOqy5tCeT5um3bLv4oCCgxPaX3Giqx4ewWkrnXVpw04X4rBKp73iYMOk0sNv8wkaJDMSTgcQDHIdZ4KUzRSwvFeAT3DvVZJXmCSHslKT5HTutrIUJlBN2u2MMRm1cl2sLMNFw7aSx34bAYiCY4INhw0cRliJmeg9coChx9kWi8TJ2RRrz1sqm4CWyXkULw/qZ1bORgA/9vRopFuTN4emol0oz5pRf5MMjj1NZm6Q7TGkXpGjuQuakLOs5TS4o3CPpuFknizRuTdMWQ1BsC1vtwCSAyAyRT6OIEiPyb5i7hRvx0LlQ7jS8TVcaPkQTw/9Dq50fxWvjP8EHy/9E96b+Tmemfgxrg5+G+d6P8bxzs/iQOubmuKyj3eo9RUsNxIAH8UiBxtV583ivuyoSl/GOnQV7cNg+REMlh6RTyCjXXuo0yw+IKPTwfKTGKk4h0EywtJD6C05rEHS/rFX0F1+QgDYWrzL4mNL9svyq6lgWbIflsByec6fR23+PGpkc09dJHN/Z/U/LMsyE1jpIKVVpekDT0N8yY0lSVk8zyNhhSejAtpX2ZDDqrxElG5wepF3QIjaICiq36fbllPEnh9LX/X8BH6J44DoJfDauzN/ue5uAmAW1vEEwGMfMCqL12RHPUFOhe9fy7Ma+OKT2id0NhgAjwB3GwjGQGiSGSt/vQeoE37pZKymHKXvZ3O0wQCQLDCK3+QfyhxlVCqrfxj3EO0PGsrnwBydGWpqHADQd4o52eKInwas3BZp1M4wDRN2oocB5EV70EOPuOKDGC87i731z+Fi5wdab6pMtw2TDjbns23LhKtwdIghUzPW1xiBjwMWQcycnSdQlTOHzrIzaC8+Il0bxbq83/JmjZ3R9ICaPoESt0ioM5TMhsBq7jIOeg589r1cN2iTYt8iKUiPdYN8UptdlwEejwmr49vaNFHOLUGYpRB7haPaauGObEn6kH7GYl5X4I+FwLP8tPuZD8vD38kOp6vOND1Hl9/HXL0JdlZme0Ke6RkHwrCIfwOzmOfXUVJb5jBainajp+o4KjgY0bR7SmyTPw/Bj78DBxbthbsEtoqvZA+YTDSXJry7UclpOAcBzF3JntfhsEU5wSzteZk9h7b8HQIm9tZGys7ietfX8PTA7+GF0T/E6fbP4fGB7+PrO/4T3pr9C1wf/gGuDH4bZ3o+xpmej3Ck/VM41PI69je/hOWGJ7FYfxPb629htpql71kxvcHSY8qzYcYNtYX0sRwpPYbJitMCQJbePaWHMFx+WuFIU1WXBYBki+0MMi/cifpc+v3tkM1VWxFDxLYJDLkRQlsr9vokfylYkAsM2xfOAP0w+9eiAQYk+aEUiGJ9bivlbOWbMKVZ8Rqrx1l634/Mz5xaCIAmZCbRiU0OghSOA9HIY9Q2y1wyl67rxdgaWmfe97NDwDMRNC81EXYAJMCtvScGP5bABEW/vboveGcATAW85O3o/lUT49W+g0nm55IYY3/2C8oJdjOZnjHAvC0sIQ34IqdpUmPlkCSkMw6CgRUaSHo/gR+Pe4oGgByIxABIvZK7unDMT4v9mqwJ9d5a8+kduFsgOFB8GAMlZp4wVfEADjW+igc6v4DTbe/gWONbuND+HgYLD6A+cwpVZHYZw2jImtHgg7vCkr6w35g5EBgY5QP2wq3KWsDZvR9hvP0hlGdya4OsiVGg5uzCBjyvk/1Zr8+3PphFa3vIrgmUKUPo//l6nQOgrLr0WNtPtsfbJJmAqEGLA2L4GQmE0VTZGaP6iBzAcMhDQLRtFiuj/TKU1VvJujggslU9DizEOAmsmq5afKR9T4uW5Mck3GapmmHlKkGWAMnP5bCDpS8fz1UtCymiTs3W2rjVISdnltr6W1oPkF+XX6OWi/85s8r55YZHoVa+JjHSdgNHt72P2oJlVNPcUxNjsxmjZpICcjq6kPGxVB4qPq60ttGys5isvICV+qfx+bl/wIeLv8Dxtk/jfOdH+PbO/4r3Fv4Gl/u/gzPdX8GDg7+Ja4O/gROdn8GB1tdwpI0+jE9iqf4mFus42LiKycpzGC0/pQybruIVdPLNt/Qg+ooOYqCYsQ5HMVR6RMFfAyVHMFZ+FjPVlAydQW8pN3hW0EKfP/n7cbJL66pZNBcsyMKqIX9BgEgApDGC22FpB5jpbu6ATS1g3rQOYy6plUyCoJigqhALLOfxxEc/NPZwsFS2Lxkgq7vwOvfyN3KKIuDda+yPuBBrh8OabbLvlwBB9f3C2bw+AkArgdfdkyUWuDYqh0Nf8O4YAAWCoR+YwvgEcsnrt5+ICUZT4wQAhhLYJ7/2w7se0IYgBDWCn4WfmMsMqTRZXQyAwW4rAkBjiwVbm218HlltsZ/IqXIlMlkmk0VqEFKD3I11QQ5jWkEHQOsDUtdEWy0CktnpN+ctoKOQq2Er6C3epyfdaOkJjJWdxZ6m5+Te8UDHl/BQ59fw8tiPsLf+aZSlsS84LBBsz1lCS86iXrxWbvZKp8bykt5x5hfH+0bRVXFEOaxV2bOBRQ0ErR4zP6gRpBlnT5j0UnVPFmUZJMmhByU2PJwO233WI3TdoIGl+xHGgOhsUvKbwFYpwzGL/8AcXXAt+Q37kLZ1ki/RtV92q99mzJIAbQCa3JiJP5+HAG7fg38P9fTCih8fz00ETsR5Wz9LeLzeOOSEzd6i9QQrKFWSRMd6dZy0U1tJEwO+2ZhhhOWqyD08Y0DidWZ+lGVNYKz9Gk7v+gDNhXvRwOzbHPYq6RFok29OnjvyV9BbSCA6ivGS0zjd9DaWqx9DV8khLNXewNvjf4b3Jv8SZzo/h0+O/zG+ufxf8Zn5v8HjI7+Lwx0f4NrAd3Bj6LdwsusDHOh8Awc73sR83cOYr72OmZrLmKm5hInKcxihmLmUJrbcwlnBEN3Liw+gt3CvfCrJBodKaeh7QmA5XH5Kk96Ool2Ki20iyOUzJ2YJDXmz0vMR/ChnIRgSBOUBSBE0hc+UueSx7GVFYgYJ2glmJkomJUED+r+SsVMLaW9e9sZl/UBm/HqguYMgCU01ctNblavN2776SkJiPUC+3s1FiuDnAMjtEJEj4oTjRbiMmV9SXRK0yiJchSRdSQC0Mpjg5/1AAz0vgx0Es9UbvL3kvb38XX2Sspn42GaIftgAgMnyl7+g+wVGnoF6Z7ASV3+goPiOXKfdUot2WhuqUJLZpoGHgSLvZzpUhUbq2Vyo3liL3I1cu+GxAYgBYJvpmeQgQzW77T+KBWZxW2JC7/a0Meoo3C0gHCw5gvHyMxgpO43pqsvY1fAMjrS8hYvtX8BTg9/H+Y7PYVvVo2jJXpSgeq78jKbI5ekjKNpipqkECC7Pc82Nl9KUke3lMMlumwYBZHt8YRMAOUFm/jB7bWRbAkHqDzMZzG0DEU6FbbARAng0/aV/Ii2JWN5SjxgGNOoTet8w7BwH30GdTeZr58c+xh1kM2OgA4pKbAJoBIoOkibG5g509qYYUPnz+OaE/Xz2WC/b3UsvKt8FzK0mBdKLzFbOJAFiuyJ7Fo15+9BZelCSGPXmsulTx8HJggm7KceRhMdYtJLcuM6lPqINb4xVkgHyf9CPMg5iclbkmNJWuEtbLyx7LSeYLZEVjJaewXjpBcyWX8Gemmdxs/tbONrwNoZLLuCB9s/jU5M/xfPDP8Rn5v8KX1n+BV6c/CM8N/ZjPDb8Ozja+QGOd3wODw78Bs73fBGHO+i6/ZTkLeNVjCk4h/HK05ioOIuxilMGdJzslhxEbxEDnRjpsAe9zIAu2qM3ZT5muOyYAHKAQUdFlBLR85FTbEqGZgV4tt42oXU3uy/J+DjAGhXo2X6waRu572sRl2xVmAYyn/8PBp3rWH/Y3ij5Jso+YF2QtnDP3ya8alepJA42V7rOQYi91j1eIwJAMj55B4RZwXq7jMBwfRG28j6xPYv3TYtyzkPW+bp8B0CfAmclwI59wGzcu4YnLoG5Gmfu0avP7YCXclYBX3IzxEXRXvbqF1HfzwHQQJDvAkaDrfEZ0+IAfp44pz9SvEJnoGfA52UvGSEV5gQ/1wlmbXQzBabPcTWn3Vws6N4SHC44XeRWBtPmyCpaCpfQU7pHq00DpXyCHVHu6mjFGYyUn8FS3S0cbnkblwc+xumOD/BQ79fx8OB3cLrtPfTmHUT11ilNduerL8mUlRNcsg8CgQ1HGH7EF7pZ3JOt8MXKF69FJU5bCSdWyuQ7mxzzhcuflUMUsitZcokVWjlJlmiTXxNhmzib97FfaNsl7j+YPAQ6/lyr75c5awh1T9lN3tRoYlcBWcwqOf323mTUowwMVC7YwfFG0aAsk3Tdvq//XQiuBCfbqQ45uyp5hzFQexnXjnxNfoBybdbQiMzPTB7UNwx/S7I/rh2SAZKFcpDClgJLdtlbsdRn+a8MZmOFZRI2L2Kg+BhmSh7EaPE5pckRAIdLT2Gm8gpWap7Hzb5v44n+38anpv4aD3f9Fp4b/SG+tuOf8K19/wFf3P03eGX2T/Dk5I/w4NB3can/Gzjc/i72Nb+OY+2fxsGWN7C9/glMV1/DaPk5DT1GK04JAKcpcak4i1FOesuPybS3v5gGFXTq2S0gZMZNe+FOMUTGYRL82KrpLt6L3hLuZdP8lat+7F0S7LjjS8Y8GRmactWNYGcT3kENOkgCHPjMBCFmfgUZnLqbUN/aJwQ9czzSmypfZ+y1JzI8GFUpwxQ5QRnB8bVXU3mYibJ5h9pxNykBn455DzgL5Mm4lyAZfAnWF+hs1WW+gaAA8J4wBVYPMEsDDwKdwI9sL1wX8xMAev8vlQWuBkEaKNzO9sKJ/AXNY5DML5a9OPszv8AUAEy6Rid6Aknm53bYSbbnJ/qDk/kJ/LhnWI88vki5RUErreApSNMEKtfLKEyms3ImM4an0ZK/JFCh+JigyES5tsKdihlsL9iJ7uJ96Cs7LIkCS47ZmqvYUf8cLvV+GZd6voIzbZ/Hg11fx+PDv4mTra9jqvw8xspOoy57Bm3cOGB/MAAXn0jmJswpmnnJ8QVPxkcZDKMSqTvjtggdRlh60TihgfKOnO1ozdmhss/Kyk5pDOU5qHhOGrIaCJo20MDQjFVtq8QA0Ps0iZ3jjQ3YuiFklASLfrPqZzM7BLwH235+zMDU3WqCiesmxoIG4FRGcgC64HZt+Se1AkCBIL+eTr2+f+Ymi0jlz09W6uFCZBsEwK7yEziz9Hn0lZ3THjCHEv5mwfYBhxoGcBzGDFh5nsZWBxm+yYmUqZLJvqCxGfYs6XsnHWH2mLZD2gtWsFTxKLbXPorR0nMYKj2B/uLDWKp5GItVN3Gu8zO42v1VfDD1d7jQ+mU80vcxfnriX/AHp/5veGvhz/Hts/8RP3jkv+Ji/zdxvPvz2NX8ErY3PIV9Ta9gT+ML2MGNj5rrGFK5S7ZHmcspTFacx2QlD1MLT2KcZS4lLhxuMKsk3xge4147Cncq74ZlL8tdPl/5PKU8Z0jskSFR7AcuKHyJWdk8BEICIE0P6O1nxgccdNmWES+N4dnmi5W9Xco54RuSuR41yc3FzAzs0phfcHHmazi8Vs0Gj8d0fdrnFfszd+f4dc7XeAx0sZuUgSHlLrw/nURqfaFAz4CvAFvvDQC4TscYIEteMT6CndheVgDBGAjF/lwQnZS/aBBigOfBSnasvCXY6dKPIjbZkHRBYtD8uUegl8BR/y8MQXRiEIz+GInyONVq3wBS4BdyRhz8tFYjACT4NaBwczOK6NrCzY2QMUL9X0V6L6q1AjeOBrpFq7nNtapJCT9lpbW111yl6RqTO4W2wm3oKtor5T1zGMaqz2Kp/hYOtbwtC6MLHV/GmbbP4lLnl3Cy9U0MF5xET8E+scqmHDq/MIBnVqUre1p0FKHllUw1g/8fhxF81yUAstFOFtKZu4L2nN0qx1nutWQvY7T4DJpyFwWmBD0yPE6eyTIp79HeMT3rCEAbCXTs0dDAlT6GMQv0RrWDn+z5N9YibUONnfursWVDNdJ0qrA5XN9CZw7FmybBkhnHBDK7zo/rcco7oRSC99eELOQAeiEISoDojtgbG1GaTfdlWk1ZP5CXfEGyJ1eTy4wXulnTnWanmB+1h9I0kqmQOaolwKGHTc7Za5X9Vfa0gNB6qH1hlW0UdXmmR6RukMDXV3IMXUUH5DXI/dztdU9ivOyMBg6zlQ9r8nq69328NvkTvDvx1zhQ9zqu9X4FX13+j/jqnn/A67N/iY/2/Ad87sDf4crQd3Cs+zPY1fw8luofE/DtbnwGuxqfwkLtQxgqY2TpUQEgZS4jZcflUj5ecVbXKbgeLD4oNUJ7wQ6xOga3M+umOX8BbYypJMDlzwsIGXrEHJSeEtMPciJMYKQQmoMRRVnmMOWOfw/apA2jPIsyJ24KcbjG4ReHaLT78t6s2X4p6ElRn2T23Ov1FDezrxcAuqwlOdgIel9LkvQMoUBqwuvf5C4J8Aulb2oJzOsEvkKk31uI9AQIOhCyHN7sDNDLWy91HQzjMtjALwl6dJBxlxhej1Pl4iyRCADlv3X7kU6HQ48gWEyyv9QeYPzHiYHP3yFWA6D9Qe0Pm5z0OvjVIJsrcix9N9Yjf1MTirnxoWClFhSntaN0SycqMvrMGFVW+QxOYooatzCmxPo4AGHaHCfDSp7LGtYTTtIChtcUrWCY79TVlxRLuI8JaW3vYmc9U71exaWOL2Cm8rL6dmQbLXnb0VawW3IKZc1mjOud1bIlgtW9dHo2dS3K6FEw92jJacyUXcV0yTXsrHkK/SXH9YLtLTiCufKrchtheLxyk8keuc1BqcyWTmRtJOA1C9SM6ZFphv4fGRvZVmCAWUHDlSFGV4+tGwIA3k8DSgO6zQK/yugQDA0UCZSUNzjAEfgIkAZ6Yo8EvM0JgIzS7wLrDJfJHGVe9zxdG8jYRgtZGyUyBCuTx9C801be9PcLe7scwFgUJfumNOsc0SZKS8EO01NyBZJSG1q8axhgLtm0AesvPYGRsnMYKD2F4ZJzONH+IRbrHsNY+UX0FZ3E9oab+OyOn+L3Dv1PfHfPf8Y7k3+B92f/El/f8c94e+4v8dDAb+ORod/FI4O/jwf7v4crA9/ClcGvYX/rK9je8AT2Nr+Evc0vYkfD45ivfVBxmCNkepWnMUj9XslBTYDJ4ih/6Sneo7K3s9Bs9SnCJpvTcCN3TgDYWbRL/b+ekn36nM6ifeguOaAMkBaB3040SvfHXV8C4LTiIqpl988JOtkx/05mbcVhGae7fF5I4KxKha0JK3lZSVFXK2MDbXhYX8+8PX2tzaszq9B43UDPdH7GCFNf42aqXCTZSwx88VE5HIGeXXr5G5fA+di0Nvdff23dmmz1AF3wHIFe0AI6MMYntseK3aKTPT53XGWaXAL8FKwemxG6FsccGuy2Jr8OfrLND7khSfBLidg0kPPLFNbHqfB9Afw8Lk8gSIdpM0ygQ0wRQU/OMLTf4Rpco/IJajJHVPIyJ6SeHnBcx1ITfUZPrsacebEvMkJlH2j1aVE9l9ZCgtkODFYcQ18J5QinMVP9IOZqbmCi4oJKo8WqG5iquqg+HvVxtBpqZ3JZNpnLDjTlLqMmazZax+IqHEFR62hbCZg70FvEd/3jONX5Js61v6++4oGWVzBadg6TZZcxWHhCIl2uyGmlbSv3M/uRu7kdjaXb0Nt0GBkbzDqLJa/JFUyU7UCn4QbbAgEY0zdQtW8lqbO1rC0N2Hx/FTbfXxkOQ2gIfgaCdh9jCQl2ZIsGmAaIdsgII+CLUu+8r0jws/6flexdQb7DbYPWcCxeUhIc7UmbMNvyT0w8Tc0kN0IMMPkYaha5HWK2WNQhcqLJyXFFpjm80BdQsZAElfxlWW1pk6KE/9vjcsJmJABzNXqLTuFw+yfxud1/hN8/+V/w7479K76x7R/x0cLf47Pzf4fPLP6N9nwfYLnb8xGOd3+E091fwcW+b+Jiz1dxtvtD7G56AcsNT+Bwyxs40PwqttU/ppU2sj6C3UDJYfQU79OAg709XrLv18l8GlmSMfSJbG9RmR0MMuJztrt4NwZLD6K/9IBkWgOldN6hPpEaQNvzbWKgecG2sOdr/n9kgQRAZehk0TeS6gFO4c1tyADPhmCa6sqRyMyJGWNpDi/ct6eCIx5wGBuMV9wM/BIyNgc7ZQvx+WRbHzEbLEa6mOCdwW/Luhjwtq7Pj8FPzlV2BIA+BPFpbzTw8JI4AkEapLIHGINekvVpJ1iHzI92M8F1NSwf+4kA0IEvOnbb+4AmgE6Wvxak5LfF8rwPqMukADpEawbW5yeK2SQL3FiLws1NKKL+TfZZtQZ+W9tV+jIfpC6LzWBOXmfRnLuItvydajB3KkR7GS352wR4zXkMGp9FE7dCivaGs8eWy/N3orfoCOarr2Ky4iImWCKVndaTlRNITpFZUnGAwa9De/bmXNqzb0ddNhv33CpgycUNkJ1ozN2hFS6uXw0Vn8JS5U081P9VTJedR13WDKaLH8DB+pexv/4FDBQeRVPOooY3nC4zn5gnf3MXKvIn0Vi5rF4aS2uXvvCJbIATSxUEdgqsp9su1fvMXzGWyPvI/AhsFosaGGAAQyuJeWlMkMyP01pOuKOyeAN7hwaAVmob24uGKjo2ieamTM5mW22z0rcT5XwDyZwMAxHXJVqvk38TDj80HafrSxBVm3OLHcpoypgXTbOLzDElopEBcdWOtvctBbvQU3JEh355DFQfqzynlLWeksMCwp7C49jf+ix+dOkX+Lsr/wd+/+B/x+dn/wafnv13+HDnP+Dl6T/DgwPfxfm+r+Jo1+dxkK7Nbe9gf9tbONX9ORxrfx+7m17CUv3jAr0DzZ/EgZbXsK3+cUxWncNAGd22CXw0oqXsijkmu6UgIONj/5jPR152FvI+xhjMaorL5+VACSVaDHzapzK5t2QfOop2K+/XfP8IfEuopyaQu74h3lKh5pwCywI/uLy4j5+S3QwMLQfHHJ3N3cXIhLktmbOzm5faMRCMwsz5upV8zae8fuKYDbJB+3gJMu7jkIOgF4Yf6vslADCwPrI9nq3r8gWKKn3D4HUjS+B1LIG99L2N7d2Z+UXgF4mcbaobl7tukhqyQ+TEaqapIYwk5TgTtMXlYJufAEADvcAIfQSekMck2V/MAleDnwmiqfmT3GVzA4q4bqaEOQar1KNsaycqt/aiJnNYtlcEQSZc0euMmcFtGnJw8d6MQHUKdsnhl9NEbgBQAMuyo7NoD4bLTmOg/AQ6C/ZgtvKSNFnKGCk9psV5vmApvVDGRDY3S7bJNYQW7Uwpo7SigcOMvBW05rG3sw8teXvMECBnG1pyd2K27CqudX0R3fkHpG2bLr+Ck03vYLH8Jrry9mtIQjcTggHBj9dpeSWw0ySWpYqJvnnpww+WMwKlwPIIXMbWbOjB/WX7nCYrodNYEhvrMwAkGMaAqBJYu551yN7SFgYkcV/Qs4592JLK/mwwwhzdqoI5dFQfRBEFyrRYyuxDcy49Gg+oPeGrWCyFKzJH0JG3Ax15yxoGSX8o+3bzA5ROLTTuKYKmiw0nny0UAEvesiAGT7+8TurrSo9jQOLjUxIU8zr3ZTvyD+NM51v4f774/8Hf3/qv+Hj57/HuzF/j1am/wJuzf4Xnpv8EVwe/h6uDv4VzfV/Fvva35dbMgcdK0ws41Poajra/hZUmJuTdEgDubXpBZfB8zQ0M07yg9IjC0XuL96O7cAXdRSvoKqIzN8GOb5DciWZqHaU4BMRtaMmn/IeDu23o09BjP3rC5/GNuzF/CbW0smKpXMg1t0WtCXLNTSdkgpjej+uHFJ7T9dmyfS1j2/qBWvEM3n4afGifnsYHTaqs+Hpz4xG7rEa2lhMcAPk6Dq93f91L6pKY6hL0wuGAQwDIEpf9vnAEegK6fKQp1ZInD5vX2qGdn5YwOKNQCZwEwF8JgrFVflTyrp7yiv0Fn60oNCnYUMuEML4/CYyrQdABkGsu8buAGyLEjNDAb1VfMIzQeV1SF+4JU/CsUbtfVorx0XabmaN6Z9pYg+K0ZlRw6rulE3XZo/L7q8ua0KlnGcBGMKUPypegZdOiSmEyPLok02mYmjyCYFPunCZxgyXHNbGjXfxI2UkMlR7Tu3Vr3rJKUb7w2HdqymVQt7kp89DcgCUuS+F6Gh9ksx9DcN1pdlJyaZ5DZ95+jJU8gONNb2CimJZIR7FS9xQuNn8BI4VkhNPyEiQocOprJbBNr2nDZRshZk1kGSZW7tpUNjm4IPurUbg0QYqlKx/rbtpkgzaksHI2bWMoewV8qQDIXp+YZILxRRPexCTYe5I2BTYgZJnbUrEH20aeQgENH0Kpy/jKdpb60vIZuPFwkERGNFR0VP1SMcOwFxyJrFk2Z3QbAyeLKrBAoJr8aaXDTVVek5kojQQGyk5hpuphTFdd007tYt1NHGl8A9trH8ePL/x7/Msz/198YeUv8ebMX+ON2X+HJ8d/jMdHfoxrAz/A+b5v4kLf13Gi+3M40MHNjqe13kaw29nwOI61vS7QW6x7VNKX3Q3PYUf941p7GxIAHgpyln3oLtwtACQLbA9gZ4BHd5xFAV+DylfL6OV2Rycnv2KNOw0AiwiAzEyxcCe6u9Tkz6KSIUg5U6jMndSp4qXE3px82y43xc/8O1MOY4mI5vpizyUPBLNwMktppLKCMjO3uqLQOUlOSFpc6ZEgPT7hlabPhxpF0dmyrlCMLqXPF4BQgCfjlbCZFuz8BIDhbFyTcwcATOn7eTrcnXp+XvrGw447gVwMgInrujR76tVno8JLmDfC+EyfBnkfMHHCbT7GWaANRWyH0ADQNEYOgnYIiiZ+Lk/vRPGmZuRvrENJWjOKuT2wtQsVWzkAGZYBagND03OoHePklxsDw6hVg5m2TJyucQWJzOAk2umakccm+T4006opb1F7oHznZgwjw7e5X8qler14laVAb8EpOZrQEZnhPbZIvyhLKDqqsEnPwQaDeTzOkmajnQUHsFh5A4frX8VM2TWUp49ioPAYDte/hu1Vj6I2cwoNtJXKnogkIwQ92W9p26FfWSg0ZVVJG+Qp7OP4lDaawG7wgUW1bvPdnhPwGllwsa/YHE1q+RiCoDFCO84ek4MQsb5Vh/1FB0AvxQ0UmYLHoUcH8jdzPY2rVjQ25dDDYj75pmL7xLTv6kN15hS6C/ZjuPi4ymD1/tQDJPDZjjOHH/zbysqf1lb5y+rr9ZecxWjZZUxUXMN4xYMYrryI8aqrWKx+Akea3sbxlvdwgqtszV/Aq3Pfx39/8v+FPz7zX/D5HX+PV6b+HM9N/gkeHv49PDjwfZzpZU7Hhzja/lnsI/Nreg7ztTQsvYHtDbewWPMQdtU/gZ0NT2JH/dPY3fgclusfx2LNI5hiJEAJ9XtWunLYwRKXwEf2117AfrMBIBlgowYftBAzPZ8cmxlwro2lHQJCXlIaw9DzhsIl1BTMolrrbNzpnUA593p5tOpGICQoho0XCqG190sQHJTfXwEHUTptcln3REQDQPPclM42ODHZlkeyMjOtrg07Q6XnE96kzk+9vWCVF8AvBsAAgpK3mAGz5HhrgjwvYejsTlWrADBsfqSUww5+qQAYDTwSZe+Ge4vCuR38Uk9JdAR4IWPYQc/BUWaHiV6ANT+d9cX3pQSqu3OE9/+08bEaAK35yqlU/qZ6FG1qRMnmRpSmmRSG8hcOQejlRzt8sr9Gectxojgh7RPdVyhBoVMwM2JbCnYKBEcqz2Og7KQU+z0l+yUuZY+PzIRGkSw/CaTsy/huKl1PaBNlGbzL8rzj5JJmAbaY34fynBFU5IzqOntX8q3LGhUDHS85j711z2Ou/LoyOjg4oTXURPl51GXMojZzHG1528X8OCllmctDSUw9ffkyxjQRNnNKc4WxPqD34gyEDIhMCuNfo3RLD+oybVBEcwcySQ5UaG9EtqjSOQw5vNfnh0OWiOWFoYpYnlv8Rw11K3/JAn2LhEc7uxlmvGD7w2YW67GfnPrSS7E7fy8ashfEFE3+0m16teBgw/+DzFPpckxWn0fzgv0YKb+EycqHMFdzC/M1t7C9/lks1j2JbbVPY1/jG5irualku96i83hj+/fx84v/gm/v/yc8Ov4HeHj0d/HY6I9wbeD7ONv9FZzo+RwOd3xa4LfS+AoWah/WUGyh9gb2ND+F2eprmK+5ju11j2Kl6TnsaXoeK83PYlvto5iuuIih0sMqYftU/rLsXVZudWs+c1nYLllCK9fZAusj+JlR7YQmuSyDORDhGzI/R59XsB3NBTQ2XUBd/lwwNEgFP96mSw5B0Jig7f4KDLNtF11ORNz8CABYnNmpN0ObAAfwk7W9Oz0HAIxMTeLhBwHQJXCxri+4xOtQulIowkUdsW92EPjSE6Wvg9yGNQZ8AkGdYOkXPAzujwAwue52R/Z3BwB08LuvCPevt+MgmAJ4KoMD6N0Xg5+YHtOa7i3FxhCxabeDnU0YgcdAlwC7AIKeMRwPTKz0zeHOsPZ8PUzJMgJcByiTxY1VyNtcg6LNDShLa0GpNIDsX5h1PocCfGfjAMHBi+96FMeaG0mPnlxcq2KzmKVTX9kxDJafVn9opu66ls5plCBVfsEumWZSZMuvxUV7+dflzKK9yByOa+XwMq4XKtlKYWY3irP6UZI1iJKsfuRHTfweMyLlJkreMkaKT2O+7AZ2Vj2F2cobGqbU5U5hruIq2rOW0Z67TWJuY4E2vSMTpBFDe842lDGMnatnkr/4tke4DIMQC1438ONaXfGWbtRlTKAuYwot8ilcUoAU96XZ9yFwOYhGIOai6iCOtpLbjtbpNFgxQHTg9V4gBzV8kblZK7WMlpdCoTcnviztrUTj/4jA2JK7jN6C/fIkZM/Q3F68R2hAaJb3O8x9Om+bJCDdnLjSYr7iClYaX8Ku5hewUP8EFuufxlLd09hW/7TZzFdcwfGut/Dd4/+In537F3xz37/HzdE/wLXB7+Lhwd/B5b5v40TXRzjS8S72t72Jg61vq7Rdqn0ESzU3sKuBQUaPYKb6MhZqrmNH3S3sb3keuxuesfurLmGUej+uu7GHxw0Olr4FO+RERFbXopLX9H62uWGu3Mw+EQNkKl4O401ntPbGx+lSe8ALmvbW5DE9b9IAz8GPkQc5k8o7oTaS4FeVyx1gM0LgdLw0a8j2sL0HyK0i2txTSM//dZTbbUFlVgJ7+WtDS055YxBkfG4MgA58yT1el9fpdgC8rWSBvM6en8d2rCHDs7JXBi6rKlsLf0sAoCQwawwEHfwMAE3nF5W/Qecnicu9xvwEfqsAkEzO2dyGX3EMDA0EU3OGjf0lwc57gQZ63AGMrwsk7w0M8b4yFKZz6kS9n/UA3UiRf/TsjVXI5wR4Uz3KaTm1qR6laU0oZmCSW+bzxZbWIldbbnx4/4wL4eU5dBhulyKe76rcBWXpRN+0NjpylJ3AcMU5TFZfxUT1A+gv4Q7mcUxWXNB6HPV+FCZT+8fF+baivRiruSh/OToMV6pUM3FvKdeOMvmi5buse+7RkouuytzJHJFKf7jkJHZWP4HjDW/hUN0nsb/hJeyuewYP934NN7q+hLGiI6jYMoCqsG+stTg6Rqe1iwU2ZE4jfzODvAMA0pUjwdAMrPgGwT4PPRIpE5pA6ZZeVKUPY5nuxGWX0J67A2VbuXvMYCcDTNsltq9he8TWZyTYST+mLRxOoK15LlF2GHqwDFfOiX5eRifaZFeh22LO5kJs4Ecz1pHgjDMhdsJtmMGiQwIBSmG4r+q7qvx7cs2NtmLMt6DLdGfxQfnjMTO3v/w8pqtvYlv9c5ivfxKLDU9jseFZbG94DvtbX8JC46PY2fgC/uzk/44fHfmf+Hj7P+LtmZ/hoaEf4Er/b+Ja33dxufc3cLHn6zjZ+XmB4KHWN7FcewuL1Tewq+ZJnOx8Hfvbn5Sz81z1NWyrvYFd9beUGzJVfhHDpcfRX7wfAzxF+9HHN1OWvtzwoMiZCoLcObVoBH7Magmh5Va5UL5FpQEdta0UpiZQ+R0502gtIuDPo5oGB3J2psHBhFbiBHq5U2gu2YMqPu9DD1AOMALIMXN+YRtHtvfcKorLXoKdfP64gx92fFf3/wh8Jm1xuRr7+CVmXBpMTOXi4m5RiUs7wVmKVns68aBDLvY0brmHl7kKe4tOZPScHZfArgFM9gCVD7yKAQoA1/MQBAtxv07MAu8PZfD9BMBQ0tox0NP9DoBkhGR9CQYYAWAQQ5ruz/Z7jQ2a2WESAONTamyPzjEbKpFDAFQpXIHs+ytRuKkONVva0JHVjxYyuK3tKNnchIq0FpRz31ZjfKPsXIUrVzIc7ZzMpIA9Ju5FVmXTCMF0f62cwhXuQovyEnagi7KI0uMYrrgoIJTYtOgQJisvK5uhv+SoppZuaMpFeiaWUffXmMstjvlgy245FFxOZ0nDIYucObIn1F+UHKdgRSasI8WnMFfxIFaqn8WBmldwsP6TeKD1Q7nPvDL2R7jU/XnMVZ7D9YH3pWckwHAtjuVm8ZYeC3JKaw8DEAtzN1bGvk0Id9/crMcWpnWZH2L2AorSulCVPo65ius4Uv8aBguOoCtvF+op5E4fMbG1vk4AwFA+S8unNTxzocnbbJs3BFcCIh/Lvp+85MQ428Q42bfkGiCHGwzc5gRdNvxaXbNoS7pB24t9Dq05y2jJ3aYpPdfC+CLmwIOHbyx88yATZyATIzunqx7GXM1jGK68hJnqm1iufxk7Gl/CjoaXsbPpFSw1PIulhuews+ElzNY8gS/u/hF+8eC/4iu7/h7vzP8Fnh79Ca4OfhcP9X8Pl3u/hdNd7Pu9iyPt7+FI2zua6nJlblvNI1iquoGddSytH8JkxTlMM8uj8hIWqRetfAAT5Wcll6LgWUMP9u7yt6ONzzkyPzI5tWY4oDODAuvL8U2BPWIO7xhtan+POl3nsX42AZPuL4y75KTXpr1032YO8ExYgZvH3plX0FS6K/RZB1Cm70GjWprXsoXDviv7gKwggtuzR01o4BVMigMAKsM3WNxrYHlfvNHlGyGyswoRuwJBlr0B5NzUwCe57O/ZXMKiNpIAaOVuXgA9B0B3tOJ1B8AI/JwBJqa/KeCXCoB3Ar/o0kEwnPt/JQMMAesh5CTJAO2Pk1CBB1aooBMBIamygaGnv5MtZt1fjuyNLHet9GVpzJF7/ZZ2DOSMYzB3HJ1Zg6hP70TN1nY0pHehnvomxfNZ36JwS4sGIgI/jftDvyifgLWALmmxKCfYhY6ivdoM6OO0rvy0gqcZ5zhWeQkjFRfRo1jHoxgtP4+pqgcxVH4Gg2Un1TtkH7FXGrPjaArbIB0F+yxXV/2aZQvV4T4nJ3n8XsVHJKieq7qGHbWPY1ftM9hT9zwONL2Kk23v4XTb+zje8A4eaPs8jja+ipX6pzBVdB5dOXtRqi0Qmq6y38a1vzaVwLTvlxHCJr6LW48vm5sywRWb7K90Sz+K03rRksPS8gCasrajZCuZ1jL2VD+HQ/Uvor/gsABwtPg4ugv3KNDdLLgYFdorBlrCdbQtPZpElzNZjeto2lXmNNoMEQicVqozWIr5KpTxsMTu1RK+vcintActg4NgEMEsla78PejM34OOvBVd8g2HJhEsDwkSsrlPHxD7I3Pn/6av5BQWap7Ecu0r2NP0Fo62fIjjrR/jUMtnsVD/HJYan8dKC6e3r2Cq5ik80P0efn7p/47PLP8C72z7OV6e/qlS3K72fwePjnzPnFzaP4U9LS/p7Gh4GvPVD0oAv6P2JrazD1hJXehpTJadwSQBr/Q4psrPYab8PCbKePuUDA4kdWGfj8DHdUza7bO0VfCUlbxmDsuVNZa/tPziCtvEbYdgyTcJ9QlDWh3/LmwFWFyBxRbYmy8jL5cVD+rGB7xk+LkMJOSwzZ5rd3jzStjdBwAUA9TQIxliZm2oVO2uH77O+Zo2ECT4OfPjeq0fAltUnXITjf0+uVEZUCrLSLet56e4X4FeHPwWASDBLmUKvJYntf9H4OO5j9/cr68r0ImA0AFQpzjcZ0Cosz4GRAdADj8UbReBX3w9BkHG28XsL0568hK4JOiIbGJM4MveUI6cjRXI2ViJ3A1VKNpYh4atHejNHkZ/zii6s4fEAuu2dqB6Sxvq6PeX1oSCNBNwmiECX7gsg/vFPuQSQm1gEDBTv9dcsF2W41MUOldfw1jVZQVQ83K84homqhjkfVmxjUNlFzBRdUXiVuY7zNQ+iOmaqxK4UmM4RI1ZyUlpAVvzdqKn4DC6Cvdrn1cONHxS50yplzhe/gBmqq5gvOwiRkvPYrriMrZV38Ke+hdwqu0zuNb1FVzr+BpOtnxKTONIy4uYKjuN1uztaM+j/VZ/YHcNYn8CoNAHtKCmLk2ImYNC70KyRE58uUpXmT6I3rx96Msj2M2jO/8g9lQ/jaN1r6EjfzeKNndhsGQ/xstPoY0BRtmzaM5ZQGvuIrrydqMtd7vK5bac7WjLWgiDGPaQrLwm4IkZKuKzQwBNJu4DKLIcsroOBp3nzIZDW7Jl9BXx+54xE9LSU5irvITO/JVEPOUo6nPngh3WnN5w+AY1XHYRK42v4VznV3G97wd4bPgPcLbrG9jR+BZ2Nr6BEx1fxMnOL2J/8/sYK38KH+75If635/9P/NbJf8arC3+NR0d+D5f7voMrfd/Gg0Nfw8l2MzNdaX4euxqexva6m1isvoa5isvYWfMwdtXdwnQFge4kJkpPYayUji4Utx/CaMlxzFacw0T5aQyXHLHBB2UutPLPmdJpYDyr3LCZtTKilgpBj2ubZH9cYTPLNrtkH5uXBpIBNJXwZ6yROj+WuBYYxVKXzzdP/7PAc3OBMScYY+HG/kwKQ/dxtjfCwCOwQAsncyd2W0Qwi3sHv3CSzk4JFkjfPrG+tQaApkEOlwK/fGxYY+zPXKoofymw+A4NQ0y+t47H13pDWXyfD0EEgGR8SdBbR4QN1JEoGkDPgC95CIKFuC+A4H3hOBD6bX5c9yeAkL1CaQD5C28oT4CfJTv5TmByCGLMz47K4ntLRJtzN1Qgf2MlsqX3C7uF95cjf1MNSjc3CvyatnaiJb0b7Vm9qE8n8LWidHMTyrc0o5Zyii3sc4XVHbLArYy07NGEk/ZXtMO32L8R9VDY/+MOJUWynP6OVl3AKD3bqg34JqsYT/gIZtn3qXsKCw1P6PZS3ZPSkDHda0f9U3Ls5Qu6v/gEpiqvYqLiSpg+3tQaHT0AOQVmn4arTbRhIkhSpEsZTkvBsuy4+orp7nEC05VXcbjpTVzr/Cau9nwNexqfxUTpCeyqfRj7G25hR/V1TW+9PLUS18pPvovLBmxrv4CpIXMSTVlzcrGu3DqMEvb9MkfRmrsdU6UXNXg50vBJPNjxIc41vYep0gsYo3NJwSHUZkxohYuAS01iX+FetFBHmbdd4NWas4TajMkQGmVB8GKb4fA+pvFxgMMXH2UXfOHJOIKON9kLGsB0Fe5TqcsSrzN3D9pydissarb6MvY2PaXAIrMOoxP0MBo57VXrgdo5CzgaLr+MnQ2vYHfjG1isex77Wt/Fic4v42T3V3Ch+zs41foNHGn+Cm6NfAfvLf8p/t35/x1/eOx/4MsrP8et0T/E1f7fxKXeb+Jy99dwqv2zONr2Fg62vop9TS9ipeEZ7K5/CttrHsJ8xQNYqX0EK2SB1VcwXX4Wk2UnMFJKA9U96C/ag/7CAxijzRXNTIuPoLtgJ9ryFtCcS9ZHfeoYajNHtK5ZJVkUWwE2rKumREr+hsxHsfvNyo09Uw7OmC9toGdavgGZ/OoI4Azo+LeW+DlrGFU5Jnkh22NPnB/nXjmrBoKfbYZw+MHWieXzOPD51ocnvDnImc2V+Xg6CNrHQ6WXLIO93ydmF19uXGvMcOMal7cExuemLZF2OVemK/wZxByj3mCO5QIbA8xO7fetyzPKmGCAvLw3mgbn494EAN4bXRYaIIbrAsFwO8kMqQvkcf1fsvyNhyAJALw33BeBn7E+uyxFzoYK5KnvZ3IX8/8rEyBWpjWjPaMX9Wzeb21H1ZYWSV94ijc3oGpLGxpoo6RyiyUgByFNUrlzslmVMYJqvlNyi0C9Jw4fprUj2lywU6VsM/cp89kP3Cvn3/4yJnNdwXT1w5ivfxxLDU9qkjhXdwvLDc9ipfkl7Gl+CftbX8ahtrcxVXkZI2WXMFh6CqNl5zFVcRU76p7CYu1jWr0i82Meg6zJ82ZDNOMurWnR2pwmDF1slpcfxWT1BczXPIzluiewr+EF7CCQFh9Ed+5OjBQcx0TRKVSnD4nd5W9us7IlDCSsR2dyoLrMSbRlL6AjdwdachbQk78Hw8XHVGYSDNuzt2Os6CR2Vz2Gy62fx/mm97BUfh2H6p/DzqpHUJE2irqMGTG+iZKTaM6a15sJX0gENgVOyWmba3q9KFOWCKe8vN+iRKsyRlGjrI8BVInpDOp7z5ddwu7ap3Cs9U1c6/4YZ5rfwZmWt/FQ95dxtuttOSbvq3sal1s/wJGGFzBYfAz1jNakG7SMZSkW5vR+GW2FK5irvaWhx2Ttw5itewLHuj/CuZ5v4WT7N3G+4zfxme0/wVf3/Rzf3Pcf8Zfn/yd+c+U/4fmxP8OtoT/EFfX7vohzXR/hga6PcKLtHZxofRNHm1/D2Y53cbT1NezmIKXqGqZKz2C56ir21NzEntqHsa3yEmbLz2Kc7s2UuhTtUb+PQVu83sepr3p/8wEAxxTFWp3J9b8hZVMT4IylMaJ0WKyPl3Qp0seUZ03T3H79/XSdQKe8alM0aMVNudPsdfMwBIy7v/2oyOYbD9tA/F/xUIvZgp6qXajLH0ehoiOoLmgS+KnfF/R+ceaOlb0yLlZV5ybGFRqCuA+gawEjKcwqEIz3eIPbFNduE0OQTQEElXWueYaB4NZ7y1FTPGQtPIFgBICMxVxth8WhCFmhAeB6MsEAfiknACDBLzprU28b8wvsb30x7nMATDBA3wNWopMAMAZERt4p4JjM7377w9hqjGcAGBNk30+bHhH7KxMYFm6qQf3WVrSmd6FmaxvK0ppQubUVJZsadZtDkZaMXrRnD6GMsZEKTedOMPN5u1HJd8+wOSFXaO2LjliznaVUdGYlVKa6npIYgiCHISx9RysvYrqGbPAGdjS9gD0tr2Kl5WXsaXlZyV8nuj6No11vY7HucQyWnEZP8RF0Fu9TD3G5/iks1T2BsaoH5NZRQ7lD/rwW2NuL96NDVkb7VIZTv0YmShnOcAWn0UflGbet9hGdw82v4oH2D9CQMYuizW2o4Dv51q4AfCx9WQqz79klYCzZ0id2VpcxifacZYwXn5Skpj5rBs3Z8xJCMy2Ppdh40QWMFpxBX95RDJWcwGzlVcxWXMWhpudwuOVlXGh9H9uqH1QpzRcXI0WL02MGUccGPNm1HHYGFERPptmZt0OuPDboGETlljGca/8UvrLz3+Pl8Z/gevfXcbTxdRxsfAWnW97HmdZ3safhacxWXsOl7s/gK7v+Pd6f/gvcGvoI7bk7ta3DKTGHJJSHkMXzf9ZZeFBl8DJlKg3PYF/7u7jU/1v47I5/h+8e+Cf82dn/ge8d+Ge8t/AzfGH73+Dm0O/JzeVq37dxsuMLONz2Lg42v4kTrW/jaPOrONv6KZxofhUnm1/DQX5NVgTlZ/RGNFlyEruqbmCl5gaWKi5ivuIcZstPY6L0CAYK96CzYAld+dvRU7ALnVxty1uMALAhZ1ygRwCspuU//yYZ/Uor5KFDEVkh/1b6ewn8+JylbMgAzQ+Bjv9rW2cj+2bLhznWtE3jlg+v8//DYDBKkHhaUUD1xOZWNBXQEWkAtI/jzi+Hh3GweRxA5uFkZH8OdiI2IdbSnV+SQeae3kYWKFfntQU6m3RMhxz1BMNAJJ4EGwh6nrmcrNYU6kR+pfYxBqNn/dLQMh6EyB2ak2FNhw0I1wfQW78mT9ft5Kece8UKk0AY2KBK4LgPeFsJHAEgy2HXCMbxdjb0MNss+QYGwwSCoia/95chN0heCHw6G8qRt7EKpZvrUJnWhGqxvnoUbqxF0aY6VG1pRmN6B1ozetCTM4yWrD6U0LJ7Uy0KNjdpL5i2WKUcfjB3QkLbXjWA5Qytftx0cNHlwjjDvC1/gmtyBEEOR+gSwp7gZPV1zNQ+gtm6m1YG0++t5SVpyhbrnsCeppfUL5qquiqfOQbRMMuV4tuVxpcVkM0X5kDlGfSVn0BP6VED2Ipz6C87JeCbrbuC0Spb0ucKHlfvRstOyKNurvIKDtW/hIe6PtaAIn9TG0q4DaEpLPttJnNpyppSjy9/c6vMYMmAK9OHUZ42jPItQyp7KrcOoS59GmVbhyTKna+6KmZIpnm+/X0cb31dXocHG1/EE0O/gbenfox3Rv8IH87/HI/0fx6tnGhnjllwvF5otB8jI+nXi5elM283cd0vZxsq0sn6RsXEt1c/hDcn/gQvDP0urnR+hG01N+WKTNZLmdFE1UkMlhzCdPllnGh/Gzd6v4TLbR/g/ek/xpHGl9FesFtluNhSFvuBs+hwnWbBbkxUXZXY+YWZH+KPzvw/8LcX/gW/uf8/4oOlv8M7c3+JW0N/gLOd38LJro9wqv0jAd+h1jdwsOWT2NvwIvY1PI/DjS/iTPMbONn0ivp9MypzT2OElQGNCPJ3YbLkKHZVX8e2iouYKTuBRXoIlp3CMJ1e8rehp2AbOukulLuADibUkfFTDcAs6iyWvwaABL+K9D4DQbHkIb1pV4WPVfI5S3bN6oX74PSw9JJX8i4bQHEYxkFGQfDENHs4Hpro8tjHCH75Gk41yUqOrxPeb3naLH9t6MFYSya7ubmpJC8hujICO1d0hIGmJbWZYYo5xIetDxdBry3EprWxFjBKmuSQJLHiRha4KWgAN8i4mWmWViInN0EkhL73nuwIAONUuEQ6nAOgTgx+AsM7AV8YjEQn9AY1Cfb+YIpg2nWD7hwTg6OcomWT5cftsuLhR9b9ZSp9C+guEezv/XAAwvvzN9agcBO1fzUoUPBRNYo21aJ0cz3q0jvQlNmDKvb7tA7XjBL2BrURwmFAmxxi7F3QHFVYjqlRTHt82tBz7UiJWVThGyByVY5GCSaO5uL8GbHBnlKGU5/CUNUFjHFwUnMd47I3v4y5mkewveFpLDU8ivHq82KEe5pfwb6WVxWSfaTjfRxofwf72t7E3rbXsKvpBeXGzlQ/jJmqR7Dc8iQmay5jrPICRjhQKTuMAVogFe/DRMUZzFdewb76Z3Gx47PKKi7YYuHvvrzOJ3ttxjCquCbH35MlU/qQprrH2l7AsdYXpUnbXnUV++qfxO66Wzje+gpOtr6FZ4a/jxdH/hCvjPwEr47+Cd6d/XO8Nv7HeGnwD/Hu5J/hczN/hc/P/AwfzP4VrnS+g/KtxlAquFwv49kRdJI9585pyb4svQfVWXwxD2l1L39jJ7bVX8XjI1/HxZYPcbL509jT/DSGyw+ht5g28NvRkjcrl5Op8rM40PgKjre8iZ21j2Nf8zP4aOlnuN7xMfbVPYuhomMCwLLMPpWLtJiiizPtxSY5DGl6Ed868E/42Zn/E+8t/g1envoxbgx8D5f7voXLvd/AiU5zb9nf8hpWmp7B7oansSPIW/bWP45zLa/gbMsnsaf2ESxWXMQkt4RKD2GEbQi6COXOoq9wF5arrmC58iJmy05ivvwkpkuPYrhoL3rzd6BXDHARHXlzaM+ZRVvuDFpyptBKcwM+38gCuUYpZ3IDOTJ6A8I+AV8l/458I9fpFuCxqhHwhSEXDwHQ3gjNuSVfw8AmGQWbQTAPdbKsEuzSnF4akc9LypsoeA4mB7aNRXeXxCaXZ/RGQeVuh8fXtYGd6f5CPEYAPd/2kImpblMXGG+DeMKkmx4ky+CNa3KwcW3yGCjySC6TwgCDFvD2w4/FoMfBBwEvAr5V4Oe9QJsMJ2yxBHRBMB0Jp80kIZ4c2/285LuAr8NYvmfSMt/KXuvxlWsAQrCLQpNDI5UfpxYwTyBYLfDj9RyKoTfVoCStUeVwBTV/W1tVAlMPWMx/uPRn/Ic3CwRJ/1kyVAYGGDeXfUGckzU2nwmI9GCjSn+3xLXtRfvRWrjHThEDdfYqrKe/4rQxOS7al59QcPVYxQNYqL2FPc0vYm/zy9jR8KwW58kcF+qfwe7m1/HQ5Ldxtu/LONj2Dva1vIHlhhcwU/soxiqvYLic1kknZYxABxGmhvWXWlrdTPkDONX4Bi60fhrdebtRuLVNTE8lfxqnrT0o3tKJ4i3tKGeMZVqvBNQnml7Ec/3fx8W2T+NS+6fxWM838Gjv1/BI19fwRN9v4lbPb+GJ/h/god7fwINdX8PNnm/j6cEf4LG+7+Gp/h/g+aEf4sm+7+PTM3+JT43/FK8O/xgHmp7UZJ09vtasebRlLmFn9cPozF1G1oYGNGbP4mDDU+gr2CPGRq3clZ4PcLz5TRxpeAM7a5/BQt2DGKAbS8EO9GpL4iBGS05Yz7OEQ4TTONH8Bt6a/CO8MvIHON38Hg7UPY++on0mMeIebNa4TAR6Cw4psvK5ie/gjdkf4zu7/xM+OflneHjw+7jQ+w0c7XxfLPxY27s4wv5e6+vY3fiYNjrmqq5IxjJVcQbbq67gbNMLOMoc3/ILYnoD7OUV7sZo6UH00q05ZxpdectiftsqL2CJxgrlZzATAHCgcBe6uZGSv4g+WtjnUN4zrssO7vVyxY2aR5XA/QK/cg7reMmKZUsnyrnKKXOPdpTo2Iqn/X+9vG3Xmx4Bzn37aF5KgxACW3Q2BaATONrjeNtCxOqUpMjV0tzNvKxF5n3BeOS+MmTQ1Fj29BxquK4vWFIFINOUN+rzJcKL1sXAZy4v5vbiqW4mkbFeoAmkvQ8Yr8H5YMRX4RwA7XHOAEkH1+f/CvCz8lf9wNDzM/BjmRuDXySJSR4PIRbam/W953MK6NbdGfz4eQTAeBUmMMDgHE0mSLGz9/2yufa2iv35ahzvJ+MjAJIBsizmbd8EoQi6cmsbyqn7I/XXu1t9yAbmRJQC4HaU0rlF77KcQoaJsM5Y2OmlPsqCuhmow5UqG5DsRmvhCloKdwdjze3yYGvkwKRoHzqLD6Gj6IAE0wTCwbLTmKi8gh31HJQ8j6nqaxjiVgCF1LU3MF17E8tNz2NHy4uYa3hMA5aZ2luYqH4IUzU3VG73Mixb7iX8eidUGjIUe0fNLZxoeB2H6p7DZPE5jBWfwlDhETRmT6MpYwbt2dvQkDGlfhVLzYWKB3C18/N4vv97GjLMlF3CXDmb9pexVPUoVmqfw4nWd3G64zM43voujra8g+Mtb+NQ4xvYXfs89tS+gHMtn8Ot3u/i2cHfVxLahdYPcLDmFVxq/wCHG59Db9EBbKt4CIeqXsH7Uz+TdnG55iaONr6Gi62fxqnmT+FM87s41/opHORAp+pRLFc/jonyByQUZqZFW8ESRsvPYL76IVzt+xgvjP0hrvV9BU8Ofw/vzPwFPjf3Mzw18D2c73gfJ1rewkLVDYxTYsId26IDGC07iYs9n8fzU7+DV6d+jFcmf4S3Zv5UkpazPV/B0Y7P6I1mpel57Gt6DisNT2Kl/lEsVF3CTOUFhZCPlR3DeNlxLFScw76aR7Cj8hLGVfJSrL6M9jzKhbZhmEOO/CU0ZU+hN38nJkqOYLLkMGYYpFW4F0OFezBE1+aCJXTyc/IW0Zk3i5acCbTlToXrk2jIGkUdhyCMRg1MsGJrt8T7FZk9AfTaUbqVb2wdKE7jG7s5nxfJAb1dPVixOnn3MR4icVbfpqWVAM9u85KuSjk0GKa5iAxGLOyIr00Dv9IUAFRAkXvyBRA0MItCiqL1tgj0gsEB93y16+t29o4NoRS2cjg4wARJjE+CLa+I4GcsUOWx2GC2hyL54OMOABiGIKnlb4L9CQgNDMkOkwCYNEUloHEULbS+1+6/Xz1CTokd/GLWqLCkkBdCAExGZZLZWa/PpC7s94luR24x7hNIg4Ry5IZS2ACQJgg16gdWbGlG5ZYWDUNohkBzBL6j8QnBrRDrhdAhpkNPLL7L8t2WzWa65FZnUnQ6IRbILF+JUWmVr0kj+4LWG1R/kAp8WunnMm5wUeDIQ3CkvVZ74YpJaSouYpq9obonsMJgnJZPYlvjUwI+rmQRBEc5Ma68pI2FoUpKb9j7ow7xQUzXPiwNYk/ZcQ1IRqtOYaLqAuZqryuo/ULrZzBeehKLFQ/ieONrONL4SRxqeBE3er6IlyZ/G+c7Po3j9W/hwY6P8ETfd3Ch9bMCzd21T2CYrJKWTEUrSiGbLDuP7bW3sLfheaxQLFx9U/3A+eor2mjYXv0oDtS9JH9CsrZ99S8JQFhmzpQ+gP0NT+JA85O40PYunu37Pj45+iM8N/QDvDLxYzxK+6i2z+AITUKrH8S+hqdwvOU1ge9oKa3FDmO66iImqs6hs3BZyWh7m1/Atd7v4NbA7+GlsT/Hq5N/iavd38TLYz/Gl7b9B9zo+zoe6PgCHur8Jk40vYX9NS/hdOObGqRc6PwC9ja+jMvdX8KLEz/BzYHv42L3xzja/h4Ot76LXQ3PYbH2If1es5UPYKr8FMap3Svmni6DyA9jsvwYpktPYKXyGnZVXRGbYwnLQQZ7eG25sxgu3INJ2tDnzKEjdwH9DE8v3I3Jkv3oy9+ufl9nPsFyQWDXkTuDnvx5XbbmTKAjdxqdZITU/GUNoz5rCDXp/ajJ7EclAXArLda6A9Ax4qE1RD7wuRyO5F5W8gr8Aqjx+Z8nBkhz4Dpdz5NzOq/bx8T0FCfBEwKO5LNJ9yUbPgr4KE8LwOfgR8eWyNHFwUwnCin6lUdbH1G5G0db8ljAWrwW5/ZXZngQBNFrcsj4sHkd2R+vpwDgauBbxQATPUDr/Vn/j6C3jsAY7je5zCoWqJNaEuu2wM8GJXyMvAQ50g6j7Rj87LpNf+kEy4lvPOhw7zAXQqdYZnErZEO5gR9LYAFgtU5pWgMq0ppRtaUVlVtakb+R72iMyOQQpNGCkrSC1R5ssthH6dLggCDIDBCKorlWZCp6V9BTTW+H7sI8VNJThMvDHiGnxq108y3ZL40fT0ehTXJHKriD+hBmax7GQt1j2N7wLHY1vywN4Wz9LbG9oYqLMufsKz+FwYqzGKo4h9HKBzRtHqLguuI0hipZCp/AZN1F9QUX62/iQPObeHnqj/DEyHclHznR9gaONb+M0y1v41rnR7jZ/1UBzkLlDZylgLrqMSxUXMVC5YMYLT2GgeJ96OU2SsE2DBTtxWjpUUyWndJ0c7LsrMrAiXI6XjMY/himy09jsfoKtlU9iPnKq1isvIYddY9gufYmDjW/hkPNr2K09Ajmqi9pYHKy9VM43PAKjjW8gl01j2K+6iIWqq5huPQIxsqOYnvNDYyUHFHOLTVyYxXHZfNOFrij8XEcaHkVBzl97fwAF3u/hqPt7+NA66fw0MBv4qmRH+Ll6T/Ai9O/h5dnfx+P9/8WTjW+j8udX8Djw9/F/qZXsbfpZZxo/xTOtn+AK91fVqj98ba39bMu1/HnuYzpirMyJxgtPYTxiiPoLdyNnsKdKnMpZRku3I/p4mNYpsi55AB6NMWdR0sue3dTGCvei6WyUxgp3I2u3HkMFGzDZOl+jBfvUbnbnjsj4Osi+OXNoCNvGj35cxgoIBOcRmvuBFpzxtGUxWHRAGoz+1HN1kwoeUvYtw5Ap/4dTX/TGu05rTf1cNjiUf+uXiWswE7XLcCIu/S5Cg7zY4DH9hG3qixPm5e+blquSx6+Rs2iPgY+PxZIlGR8ibPeJS6xbVXK9RS2Z0Bou8JGrOJNEdsKCY4vVv7eY31ADUgiAJQQmpkgq4EvBsDbjk+HAyjyvuTKnImlA+iFy/vW+zDEzBNMFxiXzNFUx4EwYoDMCilQg5QMTyAXLh0EGYpEowPLAQnaP2oCaXm1oTJmf4EBlqTVaQrMU7qlEeVbmlDEtLUNJtgkAPJdkU+Ygs0tKOG+MEsJWmQxbJx9FbJB+fhxM4RqfPb/yP5CZm8urbOoXRtGGeUbYVXJeoQmn6HvXEfRPpkg0Auwnc3vkiMYKjuHcTG6ixiruoSp6huYrLoudjdRcx0jVZfQVXpIfURmUXACPFL5gFbuRssvYqziooCP5e9QxQmMVZ7HVM01zNXexOnOD/DJ2Z8qi/Zo2+vYVvMwdtc/oZKXwDVV+gAWKq9ggl+TP0uxbSZQj9bL3AnKRfK3obtwu174nGqOlBzGKMPgCUilxzDMF30hH7eAgaIVjJUexagec1iPWaq6KonIS9M/xs3RH6jc5YSUA5qlqmsCSX69kWIbGnD5v6tgG8ZKGf14EgNF/Pq7MVB8AH3FKxgoPoT52usyF13mMKLpeVnNH2r/NPa0vYajnZ/G5cGv40TH+7jY80Vc7fs6HhsjIP42TjZ9Bg/2fQMP9H4Jh1tex+GWV7GnkXZXT+NYy+s40vwqDje9iIMNz2N37WNY4tCKk9qSA+gq2C5m18t+XcEO9BfuxljxIQwU7BarGy3cg/Hi/ejP346uvLkAXNMqdXdVXMQy3yi4y507j6GC7ZgRCK5gsGC7QHGgYAl9+YvozZvHYMESBjUVnkZj1gias0fRkjWChsxB1GUOoCajR70+Mr0SvmkT/DY7yLFfZ+wuXyAXg13KxwiCoZcnYGOraBOvE+gMAM1gmIDnIGhLB5EEjQyQej75+XkwuVvUk/UZ0BHkLMyIxqWpJgYCO5/gBg8/3+pwc9Po+AQ4MRV2mYuzQGOCLIUJhHZUCut+MkBmgtxtgMd4zLUJ8ON1Hd2fuM3rQSJjdbYbJ8SDEgO323WCLpwmMIoNrk0FQMVlhkmP2B9H4+tM/sLy1wCQzM7AzgHRGSD/KYWbDOw4/fXDqW/ZZrK+RpSnUQTdoDKYTDBPRo3BJ5Cfp94fAZATYWOBBD/rqTAruFvSg6oMaq44DWZPkIzQymItnyuAm5ozY4i2q8n+IKMGLZy7kaUwc0bo80ZQK1hBT8lBhe6wxB2ruipAZF+QNlsD5afRV3YCnbTlV6g18ymOYKSaUptrmKqif92jmK+9hfnam0opW258Btvrn8Ghzndxpu/LuND7MU60fxrLtU9gmoBZehLDJUcFetNlZwVoFOL2Fu0UyHWQweQvmRg3d16yDL7wCYQ9FOsWEAiPYLjkcGj271KvqlVsZVLTy4GifQK1ybKTWK5+CCeb3sbFzs9hb8NL2FbxKIaLDupzh0sOYpSC4FICH9flOARYkYSHa2EjJcfQU8hhB/ehD2iDhuHge1poUnALc3U0GH0GK82va1K+v/0tHO95H4c6PoVzPR/h+sA3FDx0vusjW1Vreg2HWz6FfU2fxE4aktKOnmBaewMr9Y9biV7/JFZqb2FX9UNY1irbOdPrFRH4thtA52/T4GKkaB8GCnaiJ38Rnblz6MpdxEDBdvTkLaCbhqS5Mxgr2oud5Q9gZ9kFLJaewiAnvnkLmCs5hKXSo9hWdgJzpYcxVbyCscKdGC7YLgDszZ8V82vOGUVL9hhaskbFAgmCtcw00XO0VYd9bANADjAaBGx8jrOc1fHrfLNny0fgVyvGR2CTb6b313UM8JzhkfVp4yrlGBBaCVwi8EsCoPXrDPy8D2glq5uT+oT29usxEMZs0EFOjDBoAiMADAMQ/zzT/VmOOW2xyAbNG5AAeFemAFAgFwGggVsSACPTVAWnMyTdjqOrgWAwVA2DE1unu8OUeK0xww285I6fJ8kJ+EJj1EPT15ehtXoB2ZurNfxwAEwCn/UEy5HDnd/NdZK8cNCRt4lW940oSjP9H9keQbAkrUGPEQBy4BFZ9IS8YD5BuBIWlcKhl5JGcTCbyjRL7UGlZCKmw6IglYBoAerc1+TeptnjK0aT8hj1AycDOzQxNY1QuzjJLNorQ1Re534q08dY2tI4ob/spAYbDOXpLjki2y2FMDGUqYBaw/MYr76s/uFk5TXMVT8m0Ftpehm7m1/AzoaX8creP8Yb+36O450falhAw9RJhbKf0vRyuPiIhLftLMfzt6nUJfBRfNtOB5IcTh+n0Z7LHhUfw9KOgt1l9BVyhWtF4NeZv4jG7DE0sWmfNyf2RiZJAKQebr7yktjebMVljJfy+x7U5/Fx7fkMdJ/VzzFcTNZ4DHNcC6y4hPGKMxhl6HjRQQ1OuosYBblfwfOMkZyve1hMd6H+cWxvfEp5G3tb38DO5udwqOsNPDT8TZzt+hyOcEWt5TX19HY1PIvdjc/KoYWuzHNVl7BQfRnzVQ9goeoy9tQ9ir3c3KE2sPIy5svPYq78FObIlhlCTvfofO43LwoAhxiDQPEy98SzyNLG0ZO3hO68eQzkb8Ng3nb05C5hovgQtlP3V3wI45K9LGG6eC8OVV/FydqbOMgVvkoC5BEMFSyhnz3BPPYAx9CYNYTm7BEBYKu+xwjqqf+jxEUM0AZ5hZzcJvp6Bn5sAfHS2kA8fJ3wdaOjnA6yvNBbV6VFYLOKy04MdsYAvfdnj89kO4pkJcH8eMj0KGExxkffvrhf55NaDic0wBBA8Xq82iZAjErhGDgN7JJ55OEEAIx7gQ56gQnKICHrX3/tnrsyf3nP3dlYc3cW1t6dZZf3ZCWE0fF1JsXdL9CzQyA0QIxBkEYKxhDDDnFYr5Nm0AXSawmCZqwgc4UAghqc+AlO05z6FqQ3a5rr2j8fePBS/ySZH5D51aKc/Q01a6uRt4F9P4KZXbLsLd5Up+v8x7MnmOsrO0yoUlSfJcYZCNYneifURJltPrVVZVu4Jtej6Ru1VwxQr9Z+Jm30p9GQPaNYzUaB37RYIEtklszmEM1ldPYEZyxjJG9JAxLuFrcVrahMbivag6GKs0HWclw7x2SNHLyw7GYAOm+3c3pYdgbjFVdk4c4p8mzNQ5gha2l8FruaXsKJns/j0shXsLvpWYyVn8NgCQcahxXQNEQ3moI9aM+jJRfZ25wmlgS/uuwR1GeNoSl7Ukv4rTkzaGcUQO6iQLA9dwk9hbsEmF0ETK6ZMUgqewytOXMYLjMzT/YMB4v2SQjcU7ADPfk7NQ3tUrOfU9Fx1OrFPSPpy2z5BdlCDTB2knvOdGkuOY7eQm68UPe3CwOlRzBZeRFzNdcxVX0FE1WXMEvtXYMx4KWGx6WzXG56BnvaXlHk5L7mVwR827SLfR1L7LVy6FR7PZrocpo7XXEG26quSNYyX34Oc+VnMV16HNNlxzHLAUjJEXRyPzd7Eh18U8hdFNMjmLXTqSVzEPUZg2jL5n7yDDpzZtBGK7OsMT12lJGWefPoyZvFSOEubK84hdP1j+PB5hdxtfE5nKu9hePV17DMEHS2HviGIvbHM4L27DG0Z4/qspXlMAXRatWw/HXwM+bHvh7ZnYNgrpQQ1iIywKtEfhonusbyOMHV8VaTFBfJE8reVSfu/a0ufQtQlN6oj4v5Efi0vxsGFkkADHIVA8FYtmJM0IAxCZqa8CZcn2P359STJGr+dQSAd9+d8cu7787CPSngF591AQDjrOBs3B+AkNe9l3yxXwAAXhhJREFUZPZSmGCo8ljrc+wThpW6EKlpU+RUAORxAHQQZPlrCe8mgTFdnwem+AAkZoD8R/IdjayuQP9we4ezd7dKlcG8n5f+bsfHeC6BGKBA0Be4yQRNE8VUKzaM2VBWeDrL4iQb3MqVOUoRCILcXaUrx5T2Tqs4BJETh7v0mlcd91Dp0ktXXvYDac1EgCSz41CELtPcUZXDdOV5DFWcQnfJIYVY1+ZykDIbHsusB/YPj2GQAmuWsWUPaKOBYDBdfUMl8ULNE9he/zS21T2pveOZqssYLTuNvmL21PaiI38n6ugwkj2BxpxJLd07oDdm0/V5Di05bObPihF2cnKdu4hWBkBRU8efhb+f8pTpVDKOppxplc2cfmqdK3cOLZxmMls5awJN2RO63cBAouwpgSnZ5HjZMYyVnsBYyQk5obSz3C5kGNAKxrnZUkrWeg6L1VexUHMN09Us/69gvuG6Xa++imlOxGuuYrT8Ao6NvI3jQ+9hR8Mz2EPxeN0jmKt5EHPVVzGrwcZFzFScx3jpcQyVHNYZKzuOqTL6LLI3elyAN158BKNFBzFStBcjxfvRwxBxMv5MSlKGUZ85hNacSen0OJ3lcKIhc0ig18Qd3kwKlDv12KbsUU10+/MWMV98BGfqb+Fsw+M4W/c4Hm56Gc+3vounWt7GI00v4WjFA1gq2Y+xgu3oy5tFU9agQK+dLDBzGC2Zg2jM6EMNB3Tc2FB/z8BPrE6vAz7f+dyPXxO8VDm7oUrVUnRbbK4UmSQYkrLw0pUXDo6B8SXAUgC4KsPDZSv8+vxa/LjndVhp6i4uQbic7P+tOr7dYczPwdCYorPFGPTs4wRSAZ9wiyYI2TqGVdkEwMwIAO+5y1jg+rszBXwEQwHg3QZ2nhdsAKgvgHXhmIGqDUjWrs01ECT4+S5x6BO6kYK7TJu1DUHQSmP2CAmA7BlwipS23lLiyPz0R15V9pL5CeDU96tVqau4PYGaCaT5MeoACXiaUoVsED4ZpFuSbb6VwFridhDkE4hsUu+kLImdCYZ1Ie8PBpmMymHuXdIySq7PQ+EMyotN1uRkh7IkZ6jSoqyZGGfJ/iBX66QVJMvLmhQAsvTl4Z4vGSDt85sKlmRYyR4jLbna8lcUyMTQJTrEMKeWe60z1Y9goZYpY89gb9MnNeVcrL0lc9aZyssYKjmKzoKdspHitkdTPqfTi/odyjJ6UZk1YAl3eTsEeMwWoSmnedJxNWtGjI9sr1otgLB+ldGvhf0muhKzzM8miE6inuUaffwiEe8AWjkh5aZDzgI6chhvuRtDJfsxSGebosPoINAy+CdvuwTMCwStigc0keVUeDu1kdVXMFJ+TgOfcYYXVV7ARCUHQueV3raz5Vnsb3sdOxufxc6Gp5TFMSvwu4TJijMYowC99CRGyIr5NyzaJ1nLWBjucCAzXHQAQ9RqssdXsF2bGmTJHGzw92BfmG+GtRmDqOfvR83oVhrGdmtQUZ3BNkk3qjK6BILNWSMYzF3CTNF+7Cl/ABfrn8T5+idwuvYWztU8hst1T+LRxpfxaOMncbLyKg6Un8EuDpoKltDN3mrWCNqyhtFBRpg5gIb0HtSmd6GCz0m+WbuEJYAeK52o3A3TW+vtxZcGimYokgTA1OMM0IYepvVzzV9pkLzY9JfJbcYIPajcLo25BeCTaWkMeNafS7C+AGDRfQlRs93nk13/WJj6JkvetQEAvXoNGHafMUCWwJm45674rLmbJ4DhPVm4NwDgvaSt95Zh0/rSEJMZg6CHKfmU2AHRA0hSMoWDU2sEgMFn0EDQ2KCGIZoC28qMgaD1/eT3F5qvmvJqxc0ZX7UYHfcPqQUkQNIPUMAXzBcdADnKt4CWODRdFj6RjY9lmFIU7ep3giDFo1oVknsM9Vbcq+3Q+pbWuBIL58pSlZ0WLbQsppDGnSxxpRXkQCSs0NGuiYeZDcwJZjIc1+koj+ksOiDDVA+6oQibgdU0BKWVFoGwm+lzxUdky89p8DTtuKoexkT5VcxUPoSp8itiff3Fh8So6NHXnLuAuuxJATbdheuYDEZxLfdkWfLmL2pPlvZblnQ3h0ZuugjIRgRmXIi3vVO2AjiZHEYDWU8OtWp83BBqNa2kbIOPJxgMoDpzAB15C+gvXkF3/k4MFh0UEBHgpisuYIRlfyGtvpiBsYCx8lMCramKC5iuZGjReZXwfSX0TdwXGPBJ5ehOVJ3HaKVls+xoeg4761/HSrOtD5L9TVac1XYJBdHcl6bMZ6iYwmjqHDmQOYBBDlsKefZoSEMW25hFNjyDtpxZdDIrmhpPZqGEzQqKjqv4HND1dpSmUWRPM1mWp9ywoblrqya3o/nbsFh8ALvLz+Fw9TWcrn1U50ztTRytuobDlZexo+QY5gv3Yr5oP2YLVzBRsB3DeXPoyBpBS8YAulgCcxDCTOsg6bKIhwadIrVxCIYma2Hpa2BnQCjWx6nu/QRCH3rwtUVmF9ifCIeJmg0AzWWdAKh21L0kJyydfQIc9H/K7w0B5qEUdplLNPhIrKclQc8Bz0riJLDFxwHPvoaXtvHKm9+OwDCA4AYdgqN6gOm/XKfyNxN335WR0gvk/evvzjL3VILaPXmoLZ1BUU6/wM7K3jBBXpODNdHusH1M6B4BpYHe6uMWWxJSeznMBqlvkVALGLZA3A+QpS9BzXsZ/Ifp3cjzgRMu0haUFILS5RVook3mAxPszKkiML+Ea62BYK3MHal4t3WfUBJzZUjqea4GkRGSCdqake1b2rI5l89jF44BgRfBigaevFTSXCa1hMxoYEjStMpkgh+BjzZbrfk70FN8SBIZJtDVc+c4m2Hng2aFLmeacWVD0FSVMZw9HBIU7kdf8WH0FB5BVyHjOPeiiYHqIUeiTrkidFjhZsuQWCvdogmsDbns4zGofUGDHIq0ubpXQx+6rBEBHBmcluzD+hyBv4alWOYYmshmCfq8L6MXVTRV3dqFSnr7bSEz6kFVep+W+skgCSy9hXs19Jgpv6BByVTF2ZB/uxNdIQaSAUEUQQ8Ws395VH1A5uAyIa2dv3vhHvQU7cdw+XH1BmfrHsT2pidxoO1dPLf3x7g6813slOHEJYyU0QSVzjVW8lLM3FfIQc5uAd9g8V71KbmyxsNtDpb5MiLNHFPvzwZDkwJ3yqQKGLG6iWuFLShhbKh2yjmY4Jolp7TU59l0ln3lruwJLJTsxUjBdozl78RiyREcrLqC49U3BICLJYcwVrANw3lLYn6jhYtifrVklendaMsaRDv7ppl9qEvvQnlai9yO6G/JNc8itoM05a2NSl+yQGN9BoK67QAYQNAHHzbQoPbWDsFNTM9fU2R+fJ3Jk7Mc6feGMpgWd2tZwdk0WBm+IbRcq2ua7sZT3ai0dQAMpXDEChNrbc4GBWpkh6FXmDy+8eEM0CtWu20AyMcIANfelfFLsrs1Ar8MrLsnE2vuIhhmgsyQwLju7kwzS+AXvrccG9YVB2dV++L8fNcO2kDEGJ8rsQl+Zq3FHqD1BmNB9erNEqbOOQMMRyBoLFCDENJzDzoPvUB3g/YcEfcSVFymRvruFlOJwq0NKNraHCx6UtkfDyfBWuxmAHhQvfMyOqEv6Ivj1hcMe5bBXqg0oxc1eSMCQ16nj2Bj4SJaCrehPnsGDTnsA5LlzagMJpNj2cvbKpFZ2tIen6tTlMmwBC5cQUfRbjE/givBz/aSR620ZkmqvIhlHfr2teZtR302Q3EIvtNhhY/2SHQHMY+3MlnE92jDhayvMW8GjbJdn5HVFaM1mQNCB5eajGEBHfueMomgkSkn5On07utXr4slIMGvIr1bJSDBj+yHGjXKigiEtdKwDQtUqDHsLtiNoaIj2uUdLT4mNsjIRyagkQEygmCQhgWF+5SF0pLLSNJtCv0mCLbrcbvQV3IAY5WnMVbBlcKLChrf1/wWvvfMP+OZvb+LhbontDY3WMJSdy96inajl6tnzMzN407wzugQ+DjpZs+TvUyur7GUJwByMGQOLRMC83JFKrQgb2O9JCgGgi0K26LTOCezVVndqMrpRcGmBhRvaURHzghGC5bQkTOOztxx9BfMYr70EJZLT2FH2WmM0hAhbxItWQM6jQwgkjKhHkWbG5VmWLalWYa/Nent2mmnwS9BkOyPwJe3wWRgZIAuYo5L4NAHlK4vDESk5ePry46tshHEuH5KALRLW3UzGZqxwFK1q+jXSVf1mvwepK2zz7OA89UAGIeUu2bPAdAAMZbYGQA6i4uZoPp7DoI6xuySjC8JggQ+vxSYsgRee1fQAQagW8ty+O4M3KWTqUveRya45p5s9QrJDM1VNXU4EvUHgzjaBx+b7i824fTaXA1HZE+tk2ebJDJXiFlgKgDGZXByCpyud5/A+kJwkpW39B/jxDiO0+RjCID8B2fcV4Hy7C5UZHdjy3pzp40B0EBQAEjwEwDyiWNL3g6Asv5JDEd4bPWIZZB53BH4qnKGZPxppfCAHHnJulhqkgWy1CXYMZeW7I9AyP6fDUkWVPLSxJMOxmQ43cV70VW8R+Upv76V1sOh38jScgR1WWbXTwdmGpryko4uFG5X0DmEq3xZtJ6iK0iX3Fi440xzVDoJN5CF0tCB1ukqV4dN76gBDx1IyPyY6xGW6WUUYdZaXMbXbmp6L+ozB7SpUKUFfVvOL+PQaEuHdlcJojUZ/RqGdHIiXLBbvbdeSWr2SetH1+iuol3KwiAY9hftR1fBCrqKdmOk6phCwJuY0ZK/IBbI+3vJAMuOYZT+ehUXsFD9ELbVPY7jnZ/G9oYnMVZ+HiMskctPop9ick2vmbTGifaCNH3dBJ78ZV22afjD/VtOdg34dDJHxf7qqQOV6wq3hNqkuePUlf23wk2UWzWgkKUoD6sFAVgDqra2o55vkundaGSCXRYNZsfQl7cgYXQ/NZfsnWb2oya9E9UsrSnKF5g2IJ/96TC8YAuoTOFezVJBlKU1oliZ15SEUfVghyDoQLf6WDnstzngsFW2DJWzpulzIDQwdEDkKUM6Uxn12ixDQVo96gv7sWW9fQ2bCtv6WuzsnND7pegAnfUl5C+JctYGJXZ+5X0BhyK9X4RLfrICGGb966+tuTvzlwQ4gp/KYALfXQ6ABoLOAu8WOBIkWSYTNG0KzHI5KZ9hyexeguvuIdDlY20IJSEIUiLDIxDUkCSs1tFpZp3lDsstIrC/uA9oNlhGxUPjNRgf0DiVQ4uC9BaxOovUNAaoOMzQ6LWpb6UcYo0dGgAaCMZAyBKYPUIdMULrCRoDtMGILYaTCVI4TSZI/zSCgnnc8RAAxQLVG2SkI/eITSzNcpaTXAJfA3trEkaT1XA9jlGNNihpzt8e/Op2oSl3QWWqGGDGsGkOc2c1sSVYMRyIYuzO4l2aSJcw14PlkUCLq1K20lcmcwfuN9MjrgflGbSeH0Y9U8KYSpdOhmgWS3wMS3uCJ22VKAbn16IzsNjf1g6VtQSDxqxRNfjbcibQqGFAH6oyyQZZBnNlq1eHwMjeGRklp8w0PiX4ccuDp13RjwS2BTQx1JvCYorG83ZoMDJQfkh/C7K/BlpF5S1EImlOtodKjmOKukhqHem4TEOJMnoFHtWAZazkqFbaqDnsyCX40XtvXuU4ffjox0d9HwGQE+pGlb6c9vJNhm2A0Arg/4F/S1YAaS2SnqjXFvbOOZGl8QZBT9NZgtHmBtRs7UJ9Rh+as4cDEHaiLr0HzRnDElK3k4nTEzGzDy1Z/ajlQIV9xfA9/PnMvjdL3Yq0JpRsYs+vTlpY33YiAFILSwC0gQi1riZ9iQBQqYne/wtMkIsGAeQEYkHY7BseSTBMVwkcExPepuZPt9ULtMdKDxgJoO8kgvayNymNCcAWWJ6zPQc7Z3l+38bEkONXnyyVwvfdk8lNkMxfEuAIbBH4pQAgS+MAjiyNxQozcfc9BoQEPpfQrLk7G/cIEGMx9T135wr8fJOE/UH2C10qQ0D0PuB62vD70rPYX2IYknCP9iQ4zwmRc7R2fyllqcHW+zxvNAZAUnv9QxS+XIa0e61ctiwCG5A4EBJAoyNQZE/Qbb5tQOIMMAmC+ZubZSzJTA0eBvyQZakvSAAhAKbbgMFTujgYMeZHi3aKpgP7o8SkcKdiN5klrCDs3CWVz3RMJqsk4JGx0c2FU9eabJbE/bKyGqo6LNNMAk9lBhPYCH5c5evSxLJ0i/1MPBp6EEBZ3jI4iCt8GYwDZTlv9km85O+ifl8AUA5/2AKgCwkX9btyZ6V3a6cUJIui3RE0ZLFk5nCkDzUZfajjRJwMMKNfwxECCRkWcy+65YC8LOBj+c3fjbm2zWwJ5MzIK5CxkG25FGLb9JplP7NAWsTe6KLCLZFDGCo+ooHKUNFRdBey1CW73K8YUQq9yTi5odLDHisnunlcWduGDuobue2SuyDDAkp32NOsz7bpdQ1D7eXCMohqBUT1oJwZzpJGNUVAY5sTFshFtsaSlQBIZli0qUkAWJfeh0aGuTNnegt7d22o3dqNmvQeVG0h6+tCJe9je2GrgV8Rn3PBdcXNQAhe1LeW6Ouzp2f9PDG6eyvQmDeAiow2/Tz2pl5lP5cDYih9KX/5VT1A9fGCkYHZUnG3t0iDjmjn153ayQY5GKFDk4DRBiIedu6RlvEJPUHf4Ij0fc7oYvBj5alYy9tALfX8Kubnl/z89XcLADN+yd7fXXel63winCQAEhhZFuvcY2BpTNCOA2Q0PQ4skIMSls08Frdp4mkPYRJLjOz23XXaVlvkE8Y/2v3MDCEA2vEAdgNDc47mocMs3aTjLJEQrB5dN8CMojXD45Q858OTyK7bhynMLGCZnQRGk8yQCRZndppMJgxHzFON0ZoWN8ljjNAsxmkFz34gy1FbnzMpCwOrlTKXu2C9QQqcFR5E0FtEWz7tlCxIiD2+svQ+laO1LKdpGuo+cAI0sj0OHvpRpS0VAz96vrFkNV84JuDR1IGl6CjqQ5+P4McymuyP3oe0qufnOBCy1KXsxyUfbrlUm9EvkW83WZpcTsytpCmb+6qmj+PKFoXBtsA/oPu4McKJapf6d8tooyaSgwb2QrPG0JAzibaCBTTQXkxyGuoGZ8XWOvSmsIBaag+zJxVy1JnP9bQV9BUdtMFG0QENV1rJ8PK2KVqS8h2CKV2p2fNrzZ6z0lfgx6kuJTn8Hryfj2WZy7/1kBgrgVysNhiOCvxCv48g51Ir34slmJAJckDB/lwhHcq3tKMpcwR9TMzLGEBhGt9Ia9W3oy2blawGljlqxVDhUBvA1eQs1s6xPpxysBkARnCj0iHcx5+DAGf6VyuZKYfJ21CFQpoE82vy66kPSBbIn9e1f5zsxnZWKmPl4hKLmw0IDRhNsxt7eMqseCNJh4Gfi6PN5Tm2wYpAMFqB8/U3G1gQsNhas3mDg2B2UKaYLO++u1nuxv2/FCC8DQQlf9HnCwDvuTv9l9bzM9AT+N2VLoZntwMQ3mVAaGBIAMyKSuLkcQD0oYgzPhNL2w/tKC6WGPqCselqSJ9bm48tZGabqmxNLtETNEPVYmzkcWZ4H48BoIOegWJpInjJbPb9Y5ZB4L1CzyYIA5RoopzMLOU/NPQeVSaEkjjqDXJgUieHZVrM68hYtVURj8zdzVfuQrcciRljqABr+vFRZJy3FJgeU8vIgubQynUzGn4W7tbiPQOxKTfhhgZZCHtrHDLwsAxzlldCvzdNp83O3Nx+eQjQXJKn0UO3JDAsoeuZmyvws3LXSvgO9QqVGRFkHgTTck11e9Trq03vF7g1ZVKTNoV2luRZYzLwbMgiwzOwoyCYl3UafhD8JtCSTaH0ggE7fwblgnCdkHpB7r1Oo7uYiXJjFgYk5jUSNIX8u1FsTuBm73JWGyMsgXvCpXp8BTtVYvNzGvk4HQa7T2q7pTGLwmUC9pRuU77D06jfgR9nz8/+1hx2EAA5xOHfW6ajfINgaLzArcHaLHyO3OsbFOXaSKpMa1X4VvXWdjSn96MndwEnR59HY86owI49ONtWojGBlc/OJJ21xSJmZ20mBeP38UGE7OJCRo5rZF30rOUA9g2pnogWBAwAo6/l8hcNQcpiYXMIKCJwOQC6rMXW3Oy6mZgaIDpwEvQs3CiYnfrnhpU4evhFZgiJIYiXvlKRJEDQy9wIAFcxP014E2B3n2YWBE0CH1UtBoDrCIB33bX1lwQ/Z34pDPAuA0CBYPIICDNxV5gUkxUmwXDNPRyYBCCkRjCs1Gl1zneNnQGG65waJ7NHqAm0jZHYISbyFAwg6A7TZq1vmQJJcIsDlgJTDI/xLAKCoXJHnEFG+SPx19BwRaV06G94rF+Q1ijyz/uGshEiG+Q7eqOAUGAYktYYRE4gZKyg5CvMGOZKG1/QXJtjfi77Wjw582IptnVB4wFKMbZpEsndYzI+srvyLXwRdqI0jZozA73CzS0oTSfzjH3fcvgzSb7TiJyNLN+bBHBkgSx/aT1fssUkLWR67O1R3lOS3hWYrA06xDC39qCGMpaMAe2h1nGYkTmEDu4KZ0+hPmMYdVmDqMlkn69XQKlLlb4DAjJOUhuz6HQ8h2am3EkDOSYtJfMs+Htyk4SDBwJSHXNr09lC6BPzJShqcyVnSj1V5uFyY4QDFbI+lsmMkuTfkGBqwDaqI0YX9IpcwdPmBvuf0jW6ySj7k/YY3q4M02xOtt1p2Yc6BEAvccmkfELqpr0CwC0tqE5rRcPWLrRmDKIraxK9eTu0LVLGkCGZdjCqoU7MzE08bKvJXFkMBF3+RTC0/p1PY638DFKV+4yBuk2VS8CSBsK+QcVlgWjHNzi8yGlJrSb27nyzwxPaYleX2MXF+nq83wDSLtn/8/JYZXBiPc4A0EKM9PXW5iHNnWEEhLFxgTE7Y38bQ7/PAC7e7BDoORsMgw6yQ5Py8dh1Lnrwct1dmf/6a58gAKYAnx0HQQfACAij6TAB0Nggwc9PEgBjILRjt60ktj4gByFxdF1SGhOzQQJg7BTjeQIOgu4izUuXyXi4koCP7E/xmwH8HPA8eSrcb8FMvHSgjEOZNH1O9B2dFdoKHbdOYimNTY19UkzAWQ2ArRqMyD2GQevhcOWMkpNG9vS4EaLJ45z2admY55SS5R/LwBpOlMnAuF3AAcaWTjTkDsmwgeYNdLExLziyvcZoaq0j30P2LTm9ppCbjNTYHst1JXxtsjKeH2dfk8e0jix5Oe0l++P37hX4sWdFQGQ/q4krcAKc0dDrs94fS0YKhCl+rskcRl0mV+Xm0Jg9JyZnvUfqEfkYY4gCvowhNIiBWcAPJ9ncODEQ5BvIqFgjd5g7C7mZsYh27lVrYk3WORaGF8OS3hD4WILrb5feKzbqX5/3e2nLvil7m1VsWYj1ctDDS7vuAmexbioANsUA6MM5d0ZmP44gWEo3os3NKN/cjKq0dtSkdaFscysK+T8JjIzhXnysMzVeOutLHpr6csPJBhbU4NlzNHn4fLU3brZ1rP+tN+3g+OI/Y/yzJh1dTN6imEq+FiJfziQIptrQOxAaq7OP+9Aktscyhui+gAaAyZNYeYtYYNgIEavLiRiilcR2XxIAvfRV+UvSFUDQgJDM0bbbVAITAGPmtzUqgb0kNhbIjyWYYABBBz2771cDYOoxAKRo2ochqWtzlMbY5f30/1ofnGKigUgwTk04R9NhmmBmWaKmF7QTwC+s0/EdzDRJ/jibMPuU2SfO/jkGgmH6HIGhldg+XJGgOmyZMAWLaVgcxLAcjvuCxgQZPMSymMMETlZtdSxITDJGUKOtCet9maPMrJr73rsiUzPnGWNUNer1cf2pA/XZA8HSn2yEl+wlWWCN7zPnCvwS/UqBIAc3rQHsWsQM/XjZbABoKWHUOxIES9hD5A60RM1WEhIwyJYoEZFeTullzFXuk3GEAUufSlyCPcXYtZkTqJaMx7ItCHCVZHkBmFg201iAvy/Zl0TUktFwuMIAJw8B4n0jaCKTZnmcRZC1aW0t/8YCNrLm7uiS4mX+zNWZfajY0iU2Rt0iQY5g54cbHQS56DZbAzTFCCywhG8kfFPh/z0wQAchAlNcksZlK7V35k7O1U0baCSNBcjKtMVEeUpge7654cf3d23AlwQ+c02SOiL53OXPQk+/4OTsmxw8ZmXvt2NQ5G0FGkXHQ42sH+juTdEwg8dtr9YTAH2CbIao7glIm/skABI8o+uhDI7KYbFAK2+TJXKy30emF5fCcclrw47gbRCBoLPBFAAk+PmJmSB7fmvWZgcAjIHQwDAxGQ7gyOsEuntuA75UANS0OAxJDACD9f5qAAwGq3KNWR8bJrjN/sZ7496gZYcYsMlNWv+sUBqHf4RofJRAxa9hNlxWXseAGIFgYJIZGy1zhAHtSrryy0iPaAMT9S3DkMT2iC0/IXtjvQTUBBtNhPliDyUdX7xup8XoR7IhGirwNGTPiikRGC0G0XZMdQhEArtmTRZ5XWyEL0gyEunFuBgfbJEEgO7u68MbAiSn2ARpZ4tM+WpAzsa4lBcTJKvU5NekLw6EjA+lQw57YgRAgo6ZKQyGIYxLcQg8vaHPx5hLlrVkXdykMJmOSXO6xdDIzgSanIY6MAnADCT5OI8v5XUyRH5v9vlox0UAJfPzr+N9UrG5dAcy3u7SJb9PVTAXjQ/jEto05OCUlvdx4ivvPf69BX4NYm0EP18jE3DohU8pCS3ifVeWImLettaK36dp673WdzMhsrFHDkd8hY0gmKXAIZexGBB6AJF9jm1ouCzFQZCH1zPvtw0ngqApH+znUJsn9BANKE1jK6IQNrC8cmLfnJduRMrXknnyxT59Doz8G2Tcz42QQqQLBC3jI035HQkADEDHnd74tpXGmzQYIfjlYBPL33BsTc7Az5ifA6IBnG+yqf0Wlb8xE0wAYBL8YhDUpSa/WQkmuIoNhrN2bU54XGCCAQQFhJwW3wkAw/qcS2JcE+gAyENPQQY28dAiK3KMCXZZxgQ9fyRen2Ocphqx/Kd5olyg8Sqlg+FqxDBDiR1nmBgI2rte6AvqXTQ8oRJCa5PTxJNjirGlI2QTm+/wigwkGBrQqJxMMwDhRJVssHwrk71MJkMZioEgV8/GUZVOvRllFyYnsRcy+32x9RG3Cyi65aWBHc0ug/llwgyTIl3TNfLnSw5wTNvIn9O2X1YBZFQysx9IALT0uChxLI17rl0SONdlW1lKgbXJgLoMBPW79lgZK3Dk+h2ZGEN8TFajveot7QIjMlz12bhnrXLTANDcd5jjzMEMWSktyrp0H/eT2R/0Xh7zMljaUqsnBkcgpnmFDsEzuH2nGZuz+9rCGhsvCX62zkYQLA0rblpr49+bZqIbgpyE7E2lZAA7GYOaTi6WkxSH6aqVlgKqCAB91Syxg3tfqb6uO5yznGZJa/vslsdhWj47cm0OfUGLo0ytXPy5yaPdeH6fDVRAsMy11MWtmtraz8VLB1Avqfl11EMPGT9mSsrXkIGgVBwJRhgbIeQLALdGDNDAj6VysuSNrwcr+3vsNsGPx+4zQOT9SfZnlwEAEyBok99UALyXOsBPfGKLAPDXP7FF585AmByMsESOJ8M+EHEAjHuBCQBMHAJf8hAEkwCYAoQRCIbJMIEwAYAOfA6GXg6rJA79Ch7vX0hX6GAXWWmb7lDp8oFZmu4w0R+M3v2sLxiXx1zLK0fGxspo5Y4ASO2gP8ncVMHE01aKFrGkUg5xuxiPprYULFNeQsa0hS9wC7cmMEp2sqUbJWkEGr4g+cJs13qVszy5/rrjb2R+aRkoxiDcCoklV62YgAGeibwjsTejAaIVwITEJ7jhsK/IrRdlpQisbNJMACQTY0nK3hunyb5tQvbnAxQBvrSHtkfM39t2ibusbxnsxghW1QI7vlHY7+xgy7+P7SC3B7Nay2yxLFzKfwh4wY1Fh6Vzh3p21scjmJo5gbKfQ2JalJqmr8lD/0czGGWPj4MOZke75IXgR3mJT1SjNbLA6gh+xgBj8DMRMUvUVFBMERUnAoX4cYIqvzYZGSMn1dMLIn/vRXNSTKt6tmS8x2froavbNyxz2efzpYDA9AIAkizYxNf0fRI1i+3x9VSmN05+vgFgUezmTk/PhCV9xAQ5HFlDEDTQ20J1h1+PhiiB9SWMTM27L9XHTwwwbHrYtNd2en0QImmMO1dpY82WNZIAaCCYGSbBmf/6a7/+ibRffiICPwNAG4KsAsJPhNI4ZVocy2PWrsuNSuFoIvx/BYA0Yk30Agl8yesOgPFQxDNHHAitLPYeYUqeSFQaB+BTqRtALiHC1FpOyBbgxzzJzvuCEQMMZzUA+qTYV/GcBSZ3i2OTVfbe6CTDF1kIXNKLmJdBpBwAkUDB8pIgSYZSuJl9OhtwqMeX1qrtEwPAVPBL+r5pWhh6RyqFNzeioXAevRUHkH2flcPKQ4l+zhpk3W/sMBUAWUYbCHroDjMozBfRgIk/s7tkG/AFcI82UFiq8rZlqxiDYzYtfxcbuFjYdlMwEyCwWk6zMTACIXWIlPlQy2jgxdwWJvfx78SpOPuENh1vD2Ury1h+DYIXYw4M4Ng6UPi3epy8JKPm5Nzuo7EBGTbBTju43OFVhnIT8jfEWr2oPBVjMybnYPZvAaBdBjB0Fki/SzEvt5QyVphstwiAkhWIhhvW28vZXB+ALcEAozYQn8OlkmLlpTVGvWx+Lb3hy6uPUhfGV7qw2cCvKKtZ7RMC7dZ7y6y1pNeJ9QH12gnmJgZ++drhFQiusemug95WMkJngT4F1uDEmSD3dHMj2YubH0RDkaTWTy5UsXGLmzfztgGgfcwAL4Cfzh0AUCCYvC5maEcAKBDcmgDB1bKYwBDD7SQQxuWvg2DYIPEeYGB+tiZnPUFflfO9YYqlPXzJnGMMEA34DARjMPTBiVPz5LtTar/C36mMDQZr/ogJ2nTYyl4HwWRTONYWOvila8LmGyQBWOQtSAZoYmm6yLCnJl2eXvzGfAiGLjDmi5vAxxdl3iYCJ9egzI5Lllw68YaBmF7IaLWVJiuTGHDDskj+hRm9qM2bRHvpTmTdZz+f2IOm2cER534v4YOuUQBbZ6V2sAQj+Fq+bEsIjSIDs56m9ou5fbKFzNY3UOxSbNGBP/yOBnw2cFHJHVYLuTvLQ5djBywCYqRx5HWCG/eS9bdqEQiyVC7eHNvDU6NXEkwJdMJ9/Hr8fWJ2G/9NlaVBJxXJUupRvIkZMo2h7KVWz1oMerNR+clNCnNMJpg5+4sAL4Cd9aFNJ+ebFM70+HnWH3TxsUdKmi8mQcdaMLHY34GQ0iwO37gOKpYXduRNuWAszgZ/JcjlsGtzQwSg9qYe3vA9xzsheyHAZW+uMkDlzyA9oOX28OM+1fWcX4mcw3aHmxy4xMUZIMtf3k5bm4stBEE9xk4MckkZTCiHo13fLKW88WNkf5Gb/R2OQPCuGACdAYYeoJXAZH+/zpMAwOg4AwwA6KVxBHxeGidKZAfHuBcYpsNrkiWwfSw5DU49SVB0i33PGokjOM1Gn0CYAD8HQrG+1JNC09WvCI4UwZo/mUrHksDlMtE6XpDVSC4T2KA/KaM+YFSKGMhkbqwNpw45mxs0Ec7aVI8sDUcakL2pUffx0ocO7BlGH9/Ix4Zeoo6XpcZMbGvAfd2CUDZkNmgtS1M/spRqGUJk3MvH1RjYaZJt5ZMdXo/7mGSJFqyTdMi2cphlq4VFkbWyv9dv5S9L9tAbtEApAz8rNwl+dt3MZcm2CH4cwoTd6hDsQ40dAVAlpx9JTux7l4bUPsVAKsSKt2kKGowHaAogM4JGA1IBn91Ofk2yPR5+bQc//s76fAL/xjoBIA+vm82UtRjcRNQ2KQwAHdTcVMCPAZ+tkZk8xEBRj40cmGO2qN5ZNHk1FufPuS33h7504s03Otxmcm2gD+3CihpNCpJA6m/m1ucz82EjAAZwkr2EyEoHOM/mZX+Pw4309bxkr89yfj3zw4DQQDB53cGMgwyBXzi8bYsSJnw2gxWTwrgBS9L5xcDSdMZ3BD5evyuTmj+s51nNAO+6e8sv77rbADAJgiyD79wTjA/7fl762kn2BrkvnKWNkmQpnByOrGaBdz7GAFMzRvJkzhr1Bh38BF5e0trx6wZ+8ZjeAC+m6xFLjHqEYVCiYYmxwXhSHEDQTRqiKRmfUOzPhDI4ASISTAenaQJhRgBDHgM5PwTDeoFk5iY+rkaHn8PpXabiOzm4YIarDT94xPpCA9zNKX1XNPXYxyWUFdARrK2PJNYaThK8CZTOBOMd6ACCAjCTx9BUoXRrr5gfM1Pc/kq9NpWrVjZHgBVAyxilCbb5dQsEiAZEZi3FHdu412l5Fwyvb1b5S5Zs4BqHV3ErQ+tjm2M3lCKFYZk5ARkd2ZyVtGGQRCsrfR8rby0xzdbIOOiQscBmC9jyNTKun0UTYP597zUDALqoeOmr64njRgIGhoEBhhLYAZBGBL6B4YoFP6mylFCFENQCK/Sylh+LADChXBAjlDTMQFDAqlVRA8BIQeFrbRomsiz2NTYXPLOUNeBLAmCyv+e9vdjsINXh2QcaYn9hEqx+XtgWi31HDQx1+55c3H93jk1+77b9XoIgWZ0AT6DnIBjs/IL4mY+J+4EBAB384vMr+oDh3BXK4LvuzkL6lnrkZbdizdqcXwGAAejW3A5+ZIORLtCv81LT4Th+0w+B0Jyl7fjKXAxyMZilZIiG66sbtLw/ZoI+zUqUwiGyU5F7UT/RnhheIkeawwCA0QaJmtCmEzT3aeq5LGRaxgoCM2eFBDcDFw5LeD1zU10C/GJfQuoLeZ3gZ3muBgq+fG/gZwDo08T4xNouv/S90cjkMgUM4xKZO6kmn4nX/shAHQS1M8xJrsDH/fAsplHla+irOQha781YnsBOgmsyX7YIGsNGDQHMnFT8CJR0TNbD6TTZoA8vdMmSeoOxM9uosHLVwIwlbR1K0xolTCa7421uYDBPhpe+Oytg8/1ZDZJsbUz28kGszO0NgiAFzBpWUMqiUrYE6Sxxye7WFyFzlbVUZCagEwAwHB+E8ONkXzZosJKToMiPOQiydxf1rKOyNX5eukpBRyYgZHyxPpbgZ+WxAaUGHkE1IbCN2KptcdiqGw/7dz7VNeCLjvp8BMHEZocPOPjaDSWusT4bbHgJLGlLYH6+Nuurs1E20d02+TUANCAkI0wCoPcEHfzuvSeT7i9ifwRAgqZNgVkC3307AH5iFQAmATHaFrk7E6XFw2huWBTQ3XWPi6TjvqCDYJIJpoBg4jIWSaceW6kzAOTWiLnD0jYrF5vvC1q+AGgGfMFqOwQqp4Jfwm0icb/SpJwNBpbI3geBkGX3hvW8bSJs6zkaI3TBdSoLDCWJQMhAyXVbd7LYkiaLZwNPNdIpUVDZHHJJEqHVyYQvD7PO1WQ3rDmpl+daMJdj+HHLIjexNP82OwkwjACRfUwbkFh/0QYmeUwQC6l5KhvF4sLWCHuV8rwz3ztbEeMxNnenQwZIDaIH0udKf2jfg+afdvgxAl4s5+GJYgr0fQ1gCYK1eX0W/bjBQJB7ts4ExQZDaWt+ecbomCkjRhcBnZsEuMQkzsHV//T+iggEeekyGElh9D8wENy6rhAZArliAaHfR+CzkwqCNgQxINN0NdHmYUViJakdlahh4Mfnpq2tGVszBml9QzJEMb6o52dAZ2AXT4oFqvoeBr5memDGBwJul7Tw+ycmugK9BAimskDq+ey1aT0739yIDwEsmvKS7UnaErvA+ITXJ75kgdF9Og54CbFzuIz6fonyNxUABXppqQC4mvXdAQAFamvzsGZdvhheBH6Rm0wojbkrTIBMbI9YLzAYKgRwNBZ4OxgqmzhigZYz4gAW9fmc1enE4OexeQ567lRtmSbJbBI+PjG5Cv0OvvvKvt/lMmKFhdGwRGVJsoeSeMclCPqmiItXk0AYAVpgdQQ8OwaABoIGltLvORvTC9RjDt0xxPp8ZJuu70oFP5suJsHPzqrHOFPUZJEvYusJ2lQ5MMIwDSQAygosbJn47ZiZxsHbLCmtrPRSlo8xwON9tp9sU2r7mlZyiwF6xGOwb/KfhaBsk2l+jg1oLBO3GZXZPbYtIfCzUlbXg6uKGKLckuMS1/R8Yb0seOTZgCM4r0S5uB4IZPu2elzQ4tlGhakATFwc9l9VKsZskCfqA0Yn7hWaYJ9T2ULFxnqrxyVbvM7nqMAp6Fq9X2dMLWxp6L7AFr13nQA/Pof1Jh4YpJXZ1t9zEJQVloAv+ACG3qRMDTTIMDboGx5JAPQprw1BrMwVwIVprfuHEpB8ymvbGwlwS+z8GthZGczHpEx71eOL5S5xr2/19QCANgRJ+6XA7xNJALwzCKYCYmCJ3BcmIK5if5LDBJMEB0HfIY5Bz4GPLDBeoeN9a6OSOLbUcskMs4edzYmdhetJ5ucL1NYwDaAXqLTcqvkOor6iGTEQ2PgkcSaofuAalthxch2PPQFZFnPCHGQA3gtM6K1sYyQGkqj/pk0BYxAOgpIXqDT2qbFNYyla5TGD1sRQIrxQ7TKc4Byi8tdXnNSPSoCfN8Ej8AtnNVBGu6z2Ivf90WR/0DdKCDx+nb07sjHXIcZMNalNJCiyf0lA8zKWmye2q8yS1qfOPGJsuu5iYxv0KPdZLNSn0wkhODde7g9JaKF8tXxcm5JHcqHwd+SlH2sleAvBjARkPRVWwwwA7U2NAMf/M/9eHhWZZIj82+nvGwDQ5B9kgwRBL4UD+AXG5mWxJq1qtdgbsOQloU+t9g+BJbiqGAAWWL8wGlAYADoI+pu0Kpd1XjIbAPo010DUbK+SLFKA7C4v4fC2r7X5hNeEzZS0mOQlBj87BECJl0NZS/AzQEvu71p5m9T0+cf9fv8csj5/XMT83PzAtX+h5+fXHQBNN+gymLvS8Ouf8LMFVhIT6JKXNiBJvT9mg7cf0wc6E4yP9we9JI7BcA3PmqRu0FfmDPzEBkMCnQslZaJAoPOIvVXU2hwkrJlqsZ7x4RPJw5o4VKEbjYYslNzo64Zhi0Aw9cTCaSs9fO3OwMWbz7GFvwFhaq/NQZAnsuRPGCswrMm9CP0+A0nrKWZTzJwAQRPChhdvEgB1YgC0SSBZRlgRDMzwdjYY3G/uK496csYIAwiGvmAE5BssfMc860x7GDmXKHfC+2kGXAaCnC4b++ORJpDmEcFa3jWO5oYSbz3Y1zZmHEl0xDzJ9kym4gAo4AzM2fZqE+Lw++1nErPU0Mq2KJK9U5vummEomZ6zP39z8TcUafbuLUVWAESTw7hMxEDDp6YEwIz1BENeLxYo3gaAof+nkLAwUeVlsl3j5gMEwk3BOUmGwgH4YsF/LO2yyIkAfpHawVPb4v1eu83LwCoTdlaRmUHY5vBS16e6xgATa25h4qtpcNDx2daGXbeprt2OmZ4BFXt8Ar+w4ZECcgLAeNvDBxzW5+Pjk1PfVBDcvD7/dgBMZX8B+BIiaV5qCCKQ24p71hDMKHtZDYi3l8NRb1AlccJGKwGCSWYYnxgILYIzCB5DFCevE/gihpdsnt4dT5OSXoS6nhiqWHCTgaLeccPU2Z1qrFxOJtvFTFBPqETfxPswLiQ1K6DU/puDok+KBXghotPstnhiE1az7jcGSaGrx3rG7M83AXy/898GwAgE+bOFZK+YCcb7oc4CtX6lE36OyFXEt0cCKEcg5Uv/oTRUqRjiGD2kW8BmP78LsuvyJtBQMIus++0+F3WLmcmtxL+umX1aGRwGQkGwLUBUa8DBLwyhwtchizQ7qdg92X5eY+rRGlsoRznQIKhl31eGnPvCtJd/n7Dnm8KuffXN+3kJ4BML9HJSPbUAgCqNw+MC0MQZGgQ2a834lkQ0QVUerpWgLDsVOB56hb7lZIYfdt3A0BUSNuRz1pd0duFjUyyvEvIXmRZEmxwsgeNtjqSBgff9nAXK0CBo+nzVzc1KberrRgZ2W73CAIJWrgaAE/gZ44uHHfZxmwjHQHj/Gu8BOjuMe4JilgxGtxKYIBdAMNELNB2gsUKXxzgQEvzWrM3Cho2FWH9vrkAwAr8UN5kEGAZWqOPlcQII/fqdQdAYoRmtZmF9FMpuY3IegWL4AyWnR37dew4+TfJmrByqQ2nsfUErO3Jj5hg8C/3jXo54g9reSa0U8V6MrRUFuUPQVzn4iHHxxaNSyoXTZHoOfm7GauYKfp+AKEyX/YUt8Il0fO4PZ0E1Efh5T1AvVANkX3XitDj5MxkQJgYj4fva5gCv28/LjxWmt6M4q9v6XhFT8mFBbK9ktlBeUhoYRSV/JLchQ2N5zEGIl9YB/Pi7BQD0SwfASKPok3KWs6ElYIAX/63i++x+mQvwZxWwhd5e2MG1/l3YxgjHhxx0TraprguZ7e/s4mfv52mSG2nnrDfnVlEEuHQCYWCFBmKmRnDAJAipl52QkTiAuJyEYJShxwdlgwYOAfQCMFoOh4GXl61kjCqDxSSd3fExLGdjGYsMCXTdWaiBnJW6VvrGLi3hSNoSl8UucHYvPwNEevsZ2KkPqJwOY3jx4CNmeQLMBAD60MPC3Nz0IPT7NPW12zYJDh9LAGBKCZwcgjgTjMviVSWyWOAWsb/7NxRg3fqclCFJtDK3mg3eCQijYwzx3vsK5D7jvcMIAKUXzDLQEwCay7RHcXpTlQ1RA7f4nUWB7eEyFQD5LhAD6P1MkI+2Tay0TgJgSth7AMlIf6iSI/FEFyCG8iG46dpULrbtYulEYOMmiKa/EdMj4MWeg1x8T7pTOwCKgUUL8EECExiMHwfBlBhDL9NTWGoqAMYgmHALCSCoDNgAyOxXStsYvrftw9pGRBSsHR3baY3ARycw4EguFKbkwQreIhtDaR+O7bKGAB+xOYJera3w+eclbKPuNMH1Sbn0ksnjE/Tg3hIJlVexQYKglbhByhLeTIz5u2eevRmKOUUMyoDFtiFsumpCYgNCsb0ANg6AbhxKgCEwOAD6G7u+Hh8vgAu+fIG58ZLC5HS5MltfLilNIUBav9vu48/lAGff047AkJeUrIReXlzuhvI36eUXgM7BL/5YvNJm8hdngnafs73UYUYYXAQgjNbbElIXv88nvjyuAdRjI+BLssKMeAhyO9Dd6aSuyRHcOP119hcDYGJYElxl7OPBVCEwxNUA6KwwBsjABBPrdO4yrTD2hERGgUsB2JJgaI+zj6dY9SeBTeUwy18HOtMqGatM7R/eqReoHk0oE7y00BM9lDR+vJfi/R1O39jnqy4YkwTGQ5wILr7O5EzQP+bOMwYAxv6S4OAvYHsRm8zFeoJ+7H414EOGA90/kiV6bPV1Owh6KUwWmH4fWaCBsR0DPzG+VaHaKUDoQBSALOpdCgTDap42VBzgbaBg+sT4+5nEKBZs8/HWFgilbbIcd7PP8PP7wML7eToK9g5/o6i0dZlK0PQF0TKBkHo/n+C6pMUHG7Jk80rAwS8wKZ+Wmh1UvrHAIB/h7WR/L3JalqmA9bidCaqCCYDI3VleJ9AIgBKDCX5PPf8CiEXgFkpoApypH3IFoAKnFIMCBzsDQBtmxGf1sMN+hpjp+XXf3LDjAxEbfHgf0BheQs6SPHdZubt60yMGvwBugfVxA8Qjfc0PMFyP7tMUePMvOQGOQW7zbcAXs8H4Mu75cRocAC9c1+pcYIKpgJg6KHHwS2GHif1iA8LVNvurTwyEToG1FsOeYYjtTB4HQEutC2FNAQgjdigQ9HI5FQDjvmEok9cEJhgE1N4flEDby4/QpLYTl8em6idrsKmxS2ic6ZmWMBn0Hj9Ok9lVzC8u35IvYGOAAkVehpLY2J8dV/tHZXoEfr8KBA0IjREmy3Jjn77PKh1csHvyMjLpdWcMMdYexiAeBi0BGL0Mj0EwtApCKZ4Excz7YksoK229bxi/MWTcy40Nc1bxYYb8+fwEBmiDjQBqSkMzKUgGBxiSsrDHZwApnR9zcCkslsA4MYUNZa29KcaDC4n3Qw/P+moGgK5FJSjd7+CUCAsy5hdYUwAP64O5dVSefSyAkRQSib1cY18GcHbi0tWBL8kSo49FwuUEAAZbqhQAXAV+sdbPdX13Ciuy/p0EzaHENeDzMth+Z1Z/FsYWX8YgmGR9cWibPsZ1uAQ7DIyQJfDmX8bA5+fOQBizv+RJgN8dGGBkpLBqYkwwNPBbVSJHAGjDFT7m/xoAE6VxuD/SEFJOE4KaVp8YDJ0VWkmcBMMUAAwfc8B0IOSx7RGfGBsQSkQdeoSb2W9Rn8XLY9dfhU2SVTpCAZ87eqSo+YPQWuaZpi9MBREHP4JXPIn23qO/SE3Zb4AnVhqV5i6NSQVCBzH7Oj4xTky1BU7MlOD1xP6rA2BggvG+a/IEgBRw8vcwpucsMS7L46l0dPRmEf/+doIsRWUte3Z2yfu3rCtCY+EQStPbsHWd+UVaLzQAfXjDiFoDYnRxCJBJQQoMBMmcnQGGv49WyeSqwv+v7erKaCMAmmtVBYoBDAUyoWz1EjgW6DsQGvi5UDiaoHLIF/piDjJRrzAwNVNH+AlGAy4Tc0WFhMjGCOPe3Sp3ZlrTBwBMSlr848lS14+XtTEAxnb1kbwlBBdpiBFAzwHQBM42xeVrk/fLXzTs+MZA6GBnzI+P033humkEw0SYk2HrFToAJsDvrs1idasZoFhgyiAkAYAJFngbI0yUwkkAjM/t/UFnfs4QKY8xULNLvQvwdiKQ3YHQ74t3jB3wEqAZLUynAqCXwkngI1O8DQRXA2BicGLDk5gFumEDmUDMAAk8ZjUeu3T49QBwAQAjUXV0HAhiJ2q+6E1uk8q4YuCzF7MmvuFjfFwsnLUXufUog4Qn5fPjr7G6ZyjASQAQzTWtjPYBgYGhl8K29xqGLwnwi38ustu4DPU+pq1qBXbmDNndTpzhRo8vCSHf5pScBEB+f8VKss8afkYfWsSgZ+LlGPw8xCcxzXU9nB4T3shoIxXcUviz5W5p0M9rAOiTXAM23093VqjesYOeA6KzsNCS4fPOAc563JyU2tF6mA/2gvaVjzUgMkYYfSzBIg0sCX4OgMb24p6fAZ+BXl7E6laDn534Yw5+XvomwU/3BeZnQBjAjq+xaMBhTNAYoTG8+HUbyttQ4kYsL1ne8j5/TIL9xdsgOncAQGd+KZshyYGIA6GXwqEvyMfdbQB4x37gbZskt4OeMUBzk0n2ANesYdymBbSvFQjaifSCYUASBbSvuj+pK4xAMwLPBANcxf68VI7K4rWWZxz3DROlcEpv0EvhcN2HJEFqQIZTsLUpZWfTgdDzi9Pp0htML2PgM5YSlaWRnbmzmFTGZfbmPnBxzV+QwhAAAxtN9intxesTaweFeIiTBMEY2FIZXSoABhBMMf8MGwUOQClfMwxjwud4T9KF5cZMw98jgLOYaABa/372cwV7ef/ZxPIIcGEP1wN7ghCZjNDL3bS1cQh4FPsYth04rHDJivp9AkBrafh1e0Mqs6lv6An7Sqaqg8AIHQzTBK7xRpMDkIYQYQqs56iAzsHOQEIyr2D+qedsYITqWQsIrT/oqgdnfVRSGEjaMCJtrQ84rOwVqwvAptLYWWBCYxv39AI4h6/nYGjSl9Q+3+oT/R5hgBlJYyIGmNrrU18v9PmSx4EvddCR/HjMAA0oM/4NABTzu9M0OFUekwKSq0Hv/w8ATCmDE87Tzv7uuceORNIJAIwALmQRx9nEdwDAxGUMfFlYQ8cIPmHCRNl0hfHUOFkae/krJpiQzWhgkgBBPxEAapUuTPaScgiVvgm7rSBIFRAkSr54qyT1JPtxSYYWA03M3pJMMwI/F786CwyRAdYPTIJSYoLtIBj1D2NwswFKfKnPDb+P/SwOTjHwRK4ovO4/c9DR2ffmffb7pq2jF50zviDi5mP1ecmBRQKYI5YZe+z5z+AMLgZAX/FyAKTGzY6msAGI2K+zCW6Y0voWkBuEylDUJVHx8X6fl8IOfipxxfZcmhJK0HApJhdNfUObZtVmBNlf7H7sMhHviSeAJchmjJWRVToIObM0dsk+oia/MjKNy11ndq7n888T2wtfx8HQAdCAMv6Y3W/f1xPcTLzsfUzP8U1OeVedsPJ2RwD0YQdBLrEHHAGgyl/vAf4bAHj3PZzwZqwCvnA9AYrOAFf3BFfrBpOT4+RJDkHiCXEMjgI+TYK9FPbbq08W7qb/4F0OjgaMKWCYBMSUMtjYnYOdsz+/rkD3VaVxBH6JMjgejMTXnQ1638enxbZvaW7Vks+E26nMKGY5BnzJ6/GQIoWtBQCJgCXcbwwwHnQ4mMUMMJbp6PGrQC/5cWOC4aSwwuTPYR53bgIanwA8CSBMAmry94i+3rpStJVOo3BLkwF5KDOTx39f/1ox2KX+PfQ38Z/DBclkeony1gW+JvJNtXVycHIAZK/PNyzi1UhbL5N5xlobhpgcJu7xeU/OBc4+sPB+oAmeA1sLJa2zPuv9xWDn4OEgGB8DEMm6+Pylc0qCqRloxZ/PSy+rbXqdj033ZEeDjdi5JT4OjPyaNtW2Mjm+Py51rfy1cttv+xBEyo3E76KfJTEBTgU8u76a4SU/FvUFoxI4/vyYIQoAN90RAK2U3Yr/5ddjRninYw7SqeLpJBD6fRRNJzdGVjPB1BI4ZoFJAPQ+IK+ngF8AueTEeP263BgE/42jKVJgf0nQi1lfEgAD+4ukMiaWjrZHgtlCfGImaEMSD40xp+qkWJUAKCAKUhkHBGNtPp11RufebQaGNkkOABIs2B2EItBaBTDGovjxuPwVcKSUvjFwrgac6Gs7eEW3468ngHNm6d8jAYCpwBgfe5z/vCXYuq4MNTn90vvF0hJ+vdBTjVxQkt8jXtyP3lT8e0h7VxSJkG1vNeRV+GJ/YEDJctAunRn5pkQAuoRTkDuzOBCav6RPhGNhswFg6naH+nvJNkvo60XyrmADZYOCoHuNbvNFbpfR85pAIvaYi/V3hdt3ex/O2Jl/XZ3QC7fyNvQR78lBWiiHxfAiAE1lfD5RjtliDIIRAEYgGD43TIANzKyUd/kLw821zhYAUCAoKUzMAiMADH0+B8GoRxiOFieIB3dlRI9be1eSAf76pvh8YrOA73/59U0BAFNP6n1eChvLu50Nms3+mnXZ0vnpvtumwqkA6EyQgHYntiemF4YkKfcnrkcsMKUHeDsA8j4DwFTws8PJkwFgdJ8/OSMQjCfBKWwwAX7W80k1VHDxtHkQ2gvDhLG2BqUGe4j3TIqnrcdk01o/7vYRMaeIURkoWUxoYUj7CsC2CqxiELwTSN75sToBgHxQEAH4bY9LXaaPy8/kZdx3iwGRwFWCzWv49/FprO+/xodfnxPkzA1l0d8v6jUGobGJjYMzC00JAgAmNx2c7dkAwPdY7SRByocLJn+KLasMCBNJg4n/s092vRT2qSxLTi91vbeWXO10UNLtUDbyUtULz112aZNRB0FngNlYr/scREIJnfDTU2nNMtqHgQF84/I121xcIlfm5BQ5HoBIBrOKGfp1AV84qwHSSuUY1KPKK4Cjgb9dOuitBj93fXZwS5a+MeAZAMYn/XYANNBLPasB8NcJgP8GM0z2BVPZIE9iQELwSxFHJxhgYhgSs0A/BL4MAWF0dDvxmACSMeg5G7ydFfp0OO77BVAMwGjC6iyVydwPTpHEJBlfkgUm+4C6PwY/6wkGIEzovlz9L8PJcOmaQR+YGAja9bjpHq5rzzTJpGKA8QHEHcFPgmhjZTHjvL1UTgKdgYWvVfl1AxOTi6wqKRNAlXISQOrXHbjt9/DHJErTxHZE/HUNIPn7G4Am2LQDYCh3jQHytjm0mG9dfqyVC5NXvuAd8JLHp56u04v+n0pGsyMLq9WSllAp8Ps4s/RemgMfv6dPUHm/FAeBpTkAONsjADoIrr2LJ/S1xZASAJgAQ2eLAhdOWQmAd8XLA3c63j+MwE89QIJ16O2x/HUQ/JXHwDEJgM4A/UTDD29BRY4u4fcOTDFifA54q6a9LnlJ9v7E/gID/DcBkMDmzC8CQGd8EfAFFvgrQdCdY1IBcPV02MHvTr0/1wPefVd6ouSNdYHOBP9/lZ1Jk9zKkYTJrqWrN5K9N7dHzpPsmWQjk0w2srE5zm3+/x/QT6jLzL3GItw9wjOBJp8OYQCyUAAKBXzwWDIxAtAUoc9LFQ7g4wlhu5fJOAhdDVYiZFCBngxRF7qOD1ZyhDfKaH3zIDbErksXfINWusYEINVgwbCGL/IMJN3Hye3UgJtYntWcXOcGj3+meYwP15lsQU9lGlqWkhKYClIEmY8dV7V1pnwdig/ZfavbfZtL821yPettkZDkA0bgU7ewaM/YlcaOlJXS6Xhc1tcRhKng+L81BHt+AGAOBgq4QimpaNiSCgRFwEFZWwAwVKCBgCqpi4ABvwSgsqR0FR2A4T56bBAAbJe6HvaTEhN8A06CtcPQY36zAkyYx/B1LH/JtoSgYoL4vrvJNaDBlAwBvBkXVM3v5OpemIt7EWEzLsd0hN8MQAdcwm+0hQvsNgOQbm/AD8PnS/G5EuxucgVAhyELpQU2gRCQi2QHbIBgQY/rDPBr2I3wW0IQCrAts0m8GDwznBfHAoroQxw2uMeE3agMvVymXeW6YdVJXoF6Zh0zcUFXMaGSIKRSU0xMiiohomW+yIbDGkHlRf1at/3YCDxLCCQ4Sh0xSTBDylzV/NyUm9bX6CIFQqo+rQdwztCbrcGsshMdZ6o8vp6xejlYbwi5uO2Wdr1cJSJqir6uqdr4n5VpAN36PzW1QXoZX0sjQADWBofifrjOUADcSQIH22jR+yngd5XxPgBy7C3R6/a4eqYM5RbbcidfpNLkjmO4qoYbXGUoOv6WQ7u4UoxRFqMEjICnz6MQGsNiybAPALBHepFSHGoChzggYKjiaEHvEB4l5/fbh3gxerwWcwTgAn4TANtm5Rfu7wg5gE7xPk4TcFNx9OD6whJi1RvEjPArM3d4+NwguARet/fn7RILfvk0PXcgujr0Ybm8VAYXLgAoszIZjjE4wzCWpQbjJg6VEqN8dN2Zu5YA4lBWU6UtBFwOtxRgNIAVTL6WwirIlAl2tAlocgHTCoB07QbwcX1mOKV4oi2HSnKFmMdlbRMkw9KtjePRNgxmaiugMdEgd1b9YOV2xhRdtzrOp3q7AJuUWbp/LPdI5WNZ1FKIFuPFFPE9xflGVWlxNG5HsTb1841pubxZ10d3l0mMEWbL+YQf436yQQnacl6rGnbK4oPK0KrkRu4pIIa+xxF/LnVcSQ6cFyU8AoJ4cGg7iDkCdj3WH/bDc8whsARE9NqACpQyjHo+ubaV5TW3GJ+F+oMKTOhtnk77zWMoPwLw0QdDmOC2ovxW4XdG8C2yv5Hs6LaCHoGX6rBKYXoaSg/qT65vxAARB9Rygm6yoU0QdABaDHGGIKxdY7nB+fSwbnYNQMUILVZIEAYAb6JD+fUvhKJiglOskEmSjhd+zTYFyQM6+ZYtwi/7EycAASj1HsjsYkIv3gzGEWjYdSu+V8rR3EKHnburgFBDSS6uRhgBzMwcgOxv6nGy6hpVACT4HJJmahfYOt6HfX3+8OfT89UfU1F0p/5pPw5nOx65rA0jZjkJul6v1V7MB6jif8RNHSOJC1x0XeuVCw3ALmOJHhjYV8XOBLs1IBCoCcj0ILpnEvq2y8VVsmOEn1SSACi3MaAhNejxwIJhXMdyraX4OIXL2SqwlOH+0+nL/d8yyx3bl+ITOAHKmMa4fJ1UyW3S1cY2+f6PGvbKYpQ0d4MB6ufTTQ50Gm1wb6EAn3K5a/2oAgm8UoHuAudb4RJmr8DPIIg2X7frAJUJfh2AUoLsLhev3tSyfR4A3G0fTvsEICAYvUAafvE5XWKD3+sAbBB6PHEE4EvWDwKC7Q4DhmMXu7oAvUudu8YR24hXcxYAx2TJImmS81SF7PMZN1AAAG/XAshSyRBSKp/BzYYsZJVZmNoT+KAYIwbG5MUMQQOjqz1XcwVAqjxBLrtO1WsILFEgGHGEES1je1RenKZxXDmH4QhLwBZ9Z0e4acim2t8EQgcgXFoca557gUlKhgXHag+L/zFuxNgGSko+nd7vALMcHk3brqLmL/nKhXBdc10qOt3UcYNLUeY1YjBwq3hcJDRiRPR0ceNGdwgi/gf3uEERD1coO7QnAKuEpBVgfBbwi+0Jknj4d4IFLvdkcb1rv4R3xBOlGBN+AhvdeKyH3yrvSb9d4HPgAoDt9ur3pZucbjPe9LZW6Kz5y1CBA/TaDYYCTBfYoFZusBIiDb8eNqsBuN3H+4Pl/k5JD4v/OeS0nMqv2jtemJArAApaUIduAt04P6lDd4mnWKED8PLiy+niEBdZQ7BspXxmhqK62WHE6q4XzMDylDARACtOqBuL86GkGoCIj6l0YnjdZ2WQNdpvK8NSdko6sMYtYCK3N0EzQ4+qrsDEtpqf4FMqygzxoIYPttdQjPkeKHPclxQdjm1sl8rLDGlul8mjjDUZ9Gw+jy+HicLDJRU6VV736aZCk+tpoQyACFCUuxrz5SIOALTRxFkwL6jKpVURrtQWwOOJhl43VM3tu99OX17+cTrfAoBZ6K+Y10INdmIkY9EFQIsbCoIV45MyxHElDAuArjJbQeb2cp/hIQFuAmruW/E9AY0ekpfWSBzE74UHJbj2dwBBwA4ApOrbokvbdb7i0ru2EYZUfZkQySQIljMhouWEYAJw6gkyZIHHhAdeoD4CsKczBNsG8FUc0AC4uaf722BsAAp+AUYpRIMgAeiKsGFniZOCX8OyXeKX0831twSglsPaLV6H4PwZkigcnYaWN5IlSeTW6Cab4RfzceMiYxkZSgbwp3cbzxCsHiaEn7pWyVDsi/k1F1TQa2DZZ4SJPneVly7jlCmFOyxrGDqc1rYv9bYEII5J281sdBSSUxF2AgH76/nOsEK9sYQpbqw855gq0xoWN3QpMAMX3F6qvro5CURCMM5BlLrkC7ekKk3J6aZOBVQKrBVQJi+4HpTfy+l9jHhz+9fTRdbpfaoyF4FP81Bq5tZGaUvF1yxzalMptACK1F9tO03xR2WQ+f3BRvDh2AEsPSRiPX9oAIh9L6jaIr9fSlDxSALQav9S3cm2T4gHVgkMIefGOCCMIBQAIws8K8CGH0tgVtzh1eUNVKLeMDfHBpXsAPgwqnRausP3CbhDDHyQA6O2AhxdYtg5FeG+IDcC0aeDEqy4YCybC1xu8Lzc/YwBPMxrSC2HYIJPw2+loQK9AEjFAABOyrBuOBuMUsOOEwIBgPG9JA1EAPAbXoyT6wOAAhVAMkIx9yFVx6nW17JvA6ACYKCqpMZGu413KPugmPzeAEHto+BopRMDCPF5Kku62aGC47uxr4YvAZRJjK7hE5ijDQDqWJzc3Yrh0soNpULJm1fFuryJsdyKRplLPdykKAVIxb2gdKCwYjnr8MwVbaUFwCSANgBcXFN5rbHkZXSFO1kAd3BUawBrQ0sAi89G6K1YdSXjfmxfUnNSh4B7r1dxQK4Ll5iqeof/q/osx71SAGQZDGGav6dKe6D+0gUmCKX8YFSBm3Z/D5sGX8z/jjIY1QD+6xAE+ABVZJihDu8efjv9/T/+h+UuhN7OIfhwOhwCJgEvKD4A7yGBd74H+DAfsUGD4qQMC36EY00NhqkICTSoRAFwNLnEOV9DcY2Z41ElWkY5TBX2+pPtZlNJgvokx8UBVYVsYMKAiinm3dVyAOIl7L/ZOx4AF70LOYEh9TglNcIFFvxa3c0JhO765LBLwFkcsKEX7TZP0Ol3AIRTRpkARPZ4XD9BVq87RZwUQOzEQQLHrKBYcTWVXnQyIv8DU2T5PwWwGOhvBUilVttQrAvbwXwrvFaJoTIFP8aK+Z9L5WDf/dBMsPDmT+gE4BJU4f52sfOoANsyTpjzDZScblsNZg2dxbH1Hbe4fvN8HD4P+wCEGqaCXlzDUHafC4DvFQfUb4qESYZQvp6+P/799OnDX5gAjP8HXd9wPvmCIwLPu74BjoBfxPjSJgXYiq8SHlR/j6dzwvB3AXBR80erUaQdjisWANS6N+++nz59+RuG0E8A3hF+d7RWg4LibnOfAAxLIG4Jw93j6RADNqzEBtuWylDtubzSm0TQ68TKDEQAbYTjbA5BTONiQzzQ4KebwZIouMGoTuJGFgiogOQuJyBVZpEA/EO+VCmycgk5U0TxHQCkS0MG2KV77TE8wAkxxFhXbt5kAcQA9GW7oa8DkBDk74nlBuC4ntrkChcAB/gygcGHRR4fl6Wya9kAKCi5K1oArP8EigTrwUWDepQrzAA/p3Dd4mbHIAUCYgFQy5ObGvCI/789BnNNLWERhuHgEf9zEwQLTvF6CHsoA1RUZYrx2cNZ12Y+4GObEwRz2zwnMwBleS7NXVbdokpqBD+dh4BfPKT//dt/n359+S+GD1RKA5dX/YCzn/DwwvN2fzMDTJUn6JX603LGKZ8JPcGPANw8TIMhmMqT+luowIXh8wDdm7cfTm/evKMbjG1J5WHQhPvTm7fhJkv5AXwByJgG7ByCm7O70/bsruAnKwCaK/wzGxImazCcpqO7vG5L8M3WF6JKa3CT6aKS8psAWJDBja8C3rzp48VNUoGMOamngUYPduUDCDTcHHKj0gOgfD5LYqj+CoCEikCk+QX8ZpU4tUeBdqpbqj2ATwAkBMstR7lJ3jyhXi8j0QCgDcCj6cGR6rfgB7crlVDBiNlMU2Gx/O78a46IIojVd0wBqo+qgFbgmiDrMGylBPWW7qe7sqlqADsovhk4cEUTXJ4IyfXbTcVIKPRYCrQ/iWNzm2sArELjxfEIsK0GdXxxThXDU4lLPxzYWSBrIuP6UnsUQaMQOqc1GAJUn8CXiQ+qQtUBuuIbTesAegVGKcC1JMjcJ9j7Cbvag7oLyMV33p+env90+rc//APrMR642yPDm3FBM8FPVu0xDfDpM85LCc4qsNzgFei9brMybCv4/QSAATifIjuHQVtH+PEilbvB5EipDWbc8iaUm5zWSi9gAAA2GN2yt8EENoddPWH5fYedVFjWccWoH4q9BXhZwxZvy5MqXTd2aeJTPLs+6TPW2Pn3E3KhMKPO8eb7BOARllKLeRy1DYLN4AcA4oEAZaiERIMrlTdh53E3tcd83MR53jI+B1OvBZVjZLmHCuENCtrmoDIJz1RGBAVUHQL3cukAk87K5vtsCLNx5BNCboJS934QGHDtZYUDLVVeqsgV+E02ArD35wDs4/ZlPkjsfMBlxfLawyGsYoWmAF0FKtZXrq/U3QJ4s5W7u4Dg+SZd4Gk4rEWf4BGEY6+RD6dtAvDu9DYA+PLn069//M8C4AjKCXLW7iAsIEbWeWobVSAg6PDLhMgCdmvWgGv4CYwOP7exfzEg1/FEmINxHYCt9ny+40INQZTMhKUa4/Dkr0GwXFIDIIDBDvvKMldWlDE9xvUEQHRaxyCYMQRSuaum3jQV/ByCuJD9c4FQ67Uh/qiYoIGPZSsOQu0D8by4gXxKcyBa/C4ByJszz2sBcKkCpVr8xtTNGdtR31kv2xCUYh/qVyvF18DCNL+b10Q/LAUPdUGL60TXT+wnQK46twJfwk8KEAXAwwABphZ1bL7dH5nWGyBYMJQaa0OSBedD+0qFlt/BMcbvSFf4FeiN7REn5DlnsgPnn7G/UoU6J4TaxsC3QRlMuLwV8+N8mrvAABGhZWqvFJ+pwNnie4JZrP/mzfvBBW7QwR1uELI94okrsEMb21MFwjUO9RdqcLeBEoTNgFu3coEJLgeeg3BQgYLh1AbQvdbebrDiK34R6cLUPOBnpQAadNXKKQJG9wk23FhQdgr+M9Cf47y56vucg3Tm6CSKmRnwVo2QjQ7tqQalwOLi5L7zIi2XuJ/o/VQ3V1kwXECx1Z6yvlhuFZvwzcQPs6l5DJgm2Ojq5r4Nfl3W0scld7XOb6kWQard23emZhSYV5bXASi4jQCUouweFmHhXgKAUGvtKQBachEBEUIwYBMPpOtveQO3u9cWxfTvr35hLKwhWO4y9xvhgHA7C3R8WM/eSsUXtY7ijDYN5QoYtZWraploKVRd5w1Ag54pxFEBxmfPp/vr6On0hSAkAA2CWehsZS5QhI/WDW5IeqwD8Czht4Tb27cC4OsQdAAm9KgSF3Z2e9plDxBXf2sAvD1tY1mm9jO4xlkraDBsAC5rBNM2ZlwWCLfZNrrAq+7wCujK/V0D4OrFNT1J6Rb5BSI1ksokXTaAUG6r3solhSXQxLxUkGJyCbooobn5NbvKOQALQg5EW3YlGdDrEo9WN4q35dOex5wX8gDDEVw6NlkBUArTMtFZZkM4xnELXmsAdDe3ASjYSf31+ZUbnFb9a6H+VHSL9aEyXJ3gJvQHl2wGaisiwQw9NgiVghnXZdeuBAeVk6+3Br+wmyh/uv6+AGBYvqXw/HNuB9fTxyGBMl6rPEaBsJYFMrrbhOsMP73RTecP61ME8Fzkw2SCYG3H3N10fQm65/fxkrBfTle7p4ZfJUKQAda8phfbx7EHyAxA9QX+GQBfN0t+/MhmCK5Ar+cFuxUAMhkC60RJqEDEBB14AOE2pgtzAP7IRtX4r5nBz5+ma6YnrAOwLG5M3fitagQxgIVA8/kCJGOAGTsMF1iQ9Ju5oenbhPu4AhKzharKaRfDOggLgLX/EYLuXjvYoTjdlcX33Xxfa8eHY7NzyoeKw0txK7huBBizsHmD03VV6Qt6HsRNrvjt+P9pWQpMiQ5AkMt6+GU8rt1WXy+mOJZY9rgWoajtFfxGCObDIepS7Tva7nB9muLTcRX8LO6o7crFvUrlqpgc2qXo8J3eHh6ODbkFAA2gAOozt4Vi54ZfgG6E4dj+lOsfNg+o9ysXmFlgGsDoAFxA7vfZAnpShQLgDEMCb5gfICjwOQjdPe5kiMpkKnO8ibZWiKkKBT9XhDk/Q0/gawAi3jcDDpBbto02KMAZgrzIC4C80HUDITYVN1orHz3Bo00Aww2OmFa7fCMkHXwjiAi6VHS9vAY/gMNMx2SuIhSggOPw4X7rWHreVWDDz5UjjsH3KaVZNoFuaLPjyDhf9Ky4/CVV0djXVb8FMIMqw3xsr+KAcvWYxBLA5oeXwFcQ4H+MzwUuXQfyAAQnXBtaluIaYnxW7pGf09IlnFRgJwm4TVN0/QDu63CAYqqmJ77y4TNdTPwO7VcAwm/q/eb5zEx3/zdSi5XgIESR3GB7THfPgwp0AxhlgF7a9pG9QmChAoeYX7m+EwA3mw//NyY/1mz5eQDrdQBOam9a9vKXAYICYKnB0bLmj6pPU0GwQYcYYajC+KEx/E1D70fwmyEIG+oAfZlPUc3PtgDeQv3NN4BUH11gQY2Aynm6d3KJ1S5Vg7hhw0sgibeGOSAbmDD0XWX/ZC2z21jG2KbuYn6cpb7W4DcczwjYhDRdXQFwAWdbt+JqgtW8j93H0+0VusgNx8Vjiu9lnI+/y9VfrUPQDp9Vd6xOiLS6/JRw6AeXAGiqSZBkogBxKynC/kzr6ZoQVFtxsR7Ossc1LQW2BkCDqSlNQboTKa3WAMJWjXHdxXVQgNcxW59c9SOuusXdS76W9PPdn+Ay6wGcYOtRoBVukHs8ZICpCgG/jv+92z+f3kdihOqwFSIV4NoACCt2vn343zdnZ7f/PDv7cFy1tyttK7ZZs0iunN3SOB/d7s5uj1sMwACrddq2ss2d2f1xv33I6fYMy2G7s/vjbnt/3OXnWCemubx5SKt1c/7huNs+Hnebx+N22xZt2+0TlmOdzeNxv33K9sP+4/Gwf6nv7TZPx/Pdc1qss+e6P7PzbawvG9sP2+fj5fb5eBHT3fPxYhfTl7Qrmpav9y/Hmz2m0X5hn13uP+Zytu3ZtrXPabnO9uV4ffh8vD58Ol7tP452/im3VduIKefj2OI4Y9/Xu+e0K1oce+9Hyx97n9kexwi7yt/x0ewl2+IYlscc5yWOezw/stvLb8fby695HNpOnkue1/7+S57vWNb+dezafv4f8fn2+Xgdtns+3uzivNvvPX85Xp1/PF5sn/K/wzZ0nLGNp7JYB4Ztx3+u/x2G9c5p+k5ML820nbHtEe0bTidbHMeu27W/pT3WceT3dH7yXM6/CZ+j/fl42D0db/afj7eHb8e7y+84V3mt9nVyE7bvcxbnD+c47Ol4vX06Xm2fjtcxnxb/Rfzex5zCMH+9fcR3dmiLdQ55/LTNQ06jDfYA2zz88/8Bm2D9piM0/SUAAAAASUVORK5CYII="

local B64Alphabet =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function Base64Decode(data)
    local index = {}
    for i = 1, #B64Alphabet do
        index[B64Alphabet:sub(i, i)] = i - 1
    end

    local out, buf, bits = {}, 0, 0

    for i = 1, #data do
        local v = index[data:sub(i, i)]
        if v ~= nil then
            buf = buf * 64 + v
            bits = bits + 6
            if bits >= 8 then
                bits = bits - 8
                out[#out + 1] =
                    string.char(math.floor(buf / 2 ^ bits) % 256)
                buf = buf % 2 ^ bits
            end
        end
    end

    return table.concat(out)
end

task.spawn(function()
    local DiagPath = "logo_diag.txt"

    local function Diag(msg)
        if Destroyed then return end

        print("[nebula] " .. msg)
        pcall(appendfile, DiagPath, msg .. "\n")
    end

    local stamp = "no-date"
    pcall(function() stamp = tostring(os.date()) end)
    pcall(writefile, DiagPath,
        "=== nebula logo diag " .. stamp .. " ===\n")

    Diag("apis: readfile=" .. type(readfile)
        .. " writefile=" .. type(writefile)
        .. " getcustomasset=" .. type(getcustomasset)
        .. " writecustomasset=" .. type(writecustomasset))

    local Want = nil
    local Done = false
    local Set = false

    -- 1x1, fully transparent probe: it carries the load
    -- event the sidebar's ImageButton does not expose here.
    -- Parented to the ScreenGui (it exists before the first
    -- ImGui frame pools the logo button).
    local Probe = Instance.new("ImageLabel")
    Probe.Name = "LogoProbe"
    Probe.Size = UDim2.fromOffset(1, 1)
    Probe.BackgroundTransparency = 1
    Probe.ImageTransparency = 1
    Probe.Parent = ScreenGui

    local Watch = pcall(function()
        Probe.ImageLoaded:Connect(function()
            if Done or Probe.Image ~= Want then return end
            Done = true
            LogoShowLetter = false
            Diag("RENDERED: " .. tostring(Want))
        end)
    end)
    Diag("ImageLoaded watch=" .. tostring(Watch))

    local function TryGetCustom(path)
        local fn = getcustomasset
        if type(fn) ~= "function" then fn = get_custom_asset end
        if type(fn) ~= "function" then fn = getsynasset end
        if type(fn) ~= "function" then
            Diag("getcustomasset missing")
            return nil
        end
        local ok, res = pcall(fn, path)
        if ok and type(res) == "string" and res ~= "" then
            return res
        end
        Diag("getcustomasset(" .. path .. ") -> " .. tostring(res))
        return nil
    end

    local function DecodeLogo()
        local ok, bytes = pcall(Base64Decode, LOGO_B64)
        if ok and type(bytes) == "string" and #bytes > 1000 then
            return bytes
        end
        Diag("base64 decode -> " .. tostring(bytes))
        return nil
    end

    -- Write the bytes into the workspace (the only
    -- writable root) and resolve them from there.
    local function WriteAndResolve(bytes)
        local okw, err = pcall(writefile, "nebula_logo.png", bytes)
        if not okw then
            Diag("writefile -> " .. tostring(err))
            return nil
        end

        local url = TryGetCustom("nebula_logo.png")
        if url then return url end

        local fn = writecustomasset
        if type(fn) ~= "function" then fn = write_custom_asset end
        if type(fn) == "function" then
            local okc, res = pcall(fn, "nebula_logo.png", bytes)
            if okc and type(res) == "string" and res ~= "" then
                return res
            end
            Diag("writecustomasset -> " .. tostring(res))
        end
        return nil
    end

    local Sources = {
        { "getcustomasset workspace png", function()
            return TryGetCustom("nebula_logo.png")
        end },
        { "readfile workspace png", function()
            local ok, bytes = pcall(readfile, "nebula_logo.png")
            if ok and type(bytes) == "string" and #bytes > 1000 then
                return WriteAndResolve(bytes)
            end
            Diag("readfile -> " .. tostring(bytes))
            return nil
        end },
        { "embedded base64 -> writefile -> getcustomasset", function()
            local bytes = DecodeLogo()
            if not bytes then return nil end
            return WriteAndResolve(bytes)
        end },
        { "embedded base64 -> writecustomasset", function()
            local bytes = DecodeLogo()
            if not bytes then return nil end
            local fn = writecustomasset
            if type(fn) ~= "function" then fn = write_custom_asset end
            if type(fn) ~= "function" then return nil end
            local okc, res = pcall(fn, "nebula_logo.png", bytes)
            if okc and type(res) == "string" and res ~= "" then
                return res
            end
            Diag("writecustomasset -> " .. tostring(res))
            return nil
        end },
        { "rbxasset png", function()
            return "rbxasset://nebula_logo.png"
        end },
        { "rbxasset jpg", function()
            return "rbxasset://nebula_logo.jpg"
        end },
    }

    for _, src in ipairs(Sources) do
        if Done then break end
        Diag("try " .. src[1])
        local url = src[2]()
        if url then
            Diag("  url " .. url)
            Want = url
            LogoURL = url
            Probe.Image = url
            LogoShowLetter = false
            Set = true

            -- Without a load event nothing can confirm or
            -- supersede this url: trust it and stop, or a
            -- later source would clobber a working one.
            if not Watch then
                Diag("no load event -> first url wins")
                break
            end

            local waited = 0
            while not Done and waited < 1.5 do
                task.wait(0.1)
                waited = waited + 0.1
            end
        end
    end

    if not Set then
        Diag("RESULT no url at all -> N stays")
        LogoShowLetter = true
    elseif Watch and not Done then
        LogoShowLetter = true
        Diag("RESULT url set but never rendered -> N restored")
    else
        LogoShowLetter = false
        Diag("RESULT N hidden (watch=" .. tostring(Watch) .. ")")
    end
end)

--========================================
-- DRAGGING
-- Press and drag the TOP BAR of the menu to move it: the
-- header row plus the sidebar's top strip. Presses
-- anywhere below start no drag; buttons, text fields, the
-- scrollbar and touch scrolling keep their own behavior.
--========================================

-- Our tracked window CENTER in Position/offset space
-- (Window.AnchorPoint is 0.5, 0.5, so Position IS the
-- center). Seeded at press by resolving Window.Position
-- itself -- NEVER from AbsolutePosition: AbsolutePosition
-- is reported with the topbar inset removed (58px above
-- where Position renders the window in this game), so
-- seeding there and writing back through Position shifted
-- the menu up by exactly the inset on the first move of
-- every drag -- the "jump".
local DragCenter = Vector2.zero

-- The last cursor position consumed. Every cursor change
-- is consumed exactly once, by whoever sees it first.
local DragSeenMouse = Vector2.zero

-- Where the press landed (for the 8px engage threshold).
local DragPressMouse = Vector2.zero

local DragEngaged = false      -- first 8px passed: it's a drag
local DragAbsorbUntil = 0      -- grace after a game mouse lock

-- Per-drag print budget: enough lines to catch a jump at
-- drag start, never enough to spam the console.
local DragWritePrints = 0
local DragAbsorbPrints = 0

-- Prints drag decisions to the executor console. Set to
-- false when dragging feels perfect.
local DragDebug = true

-- Only MouseBehavior.LockCenter can land the cursor on the
-- exact middle of the screen -- real hand movement never
-- does. This recognizes a game warp even when the lock
-- opened and closed too fast for the frame witness to see.
local function AtScreenCenter(point)
    local vp = workspace.CurrentCamera
        and workspace.CurrentCamera.ViewportSize
        or Vector2.new(1920, 1080)

    local c = vp * 0.5
    local inset = GuiSvc:GetGuiInset()

    local function near(p)
        return math.abs(point.X - p.X) <= 10
            and math.abs(point.Y - p.Y) <= 10
    end

    return near(c)
        or near(c + inset)
        or near(c - inset)
        or near(c + inset * 0.5)
end

-- Roblox has no "is the mouse over this GuiObject" call, so
-- hit-test against AbsolutePosition ourselves. Both
-- coordinate conventions are checked (with and without the
-- topbar inset) so a press can never slip through because
-- of an inset offset.
local function MouseOver(object)
    if not object then return false end

    -- Anything hidden along the ancestor chain is never over.
    local node = object
    while node and node ~= game do
        if node:IsA("GuiObject") and not node.Visible then
            return false
        end

        node = node.Parent
    end

    local pos = object.AbsolutePosition
    local size = object.AbsoluteSize
    local mouse = UserInputService:GetMouseLocation()
    local inset = GuiSvc:GetGuiInset()

    local function inside(point)
        return point.X >= pos.X
            and point.X <= pos.X + size.X
            and point.Y >= pos.Y
            and point.Y <= pos.Y + size.Y
    end

    return inside(mouse) or inside(mouse - inset)
end

-- Buttons and text fields keep their own behavior even
-- inside the drag handle: the close button closes, it does
-- not drag. The scrollbar and touch branches are defense
-- in depth for content that sits below the handle.
local function DragBlocked(input)
    if not Window then return false end

    local touch = input.UserInputType == Enum.UserInputType.Touch

    for _, object in ipairs(Window:GetDescendants()) do
        if object:IsA("GuiButton") or object:IsA("TextBox") then
            if MouseOver(object) then
                return true
            end
        elseif object:IsA("ScrollingFrame") then
            local pos = object.AbsolutePosition
            local size = object.AbsoluteSize
            local mouse = UserInputService:GetMouseLocation()
            local inset = GuiSvc:GetGuiInset()

            local function overBar(point)
                return point.X >= pos.X + size.X - 10
                    and point.Y >= pos.Y
                    and point.Y <= pos.Y + size.Y
            end

            if touch or overBar(mouse) or overBar(mouse - inset) then
                return true
            end
        end
    end

    return false
end

-- THE DRAG HANDLE: the menu moves only when the press
-- lands in its TOP BAR -- the window's top band, exactly
-- as tall as the header row: title, clock, close button,
-- the sidebar's logo strip and the seam between them.
-- Presses anywhere below (nav, content, footer) never
-- start a drag; they keep their own behavior because
-- BeginDrag simply refuses them.
local function OverDragBar()
    if not Window or not Header then return false end

    local mouse = UserInputService:GetMouseLocation()
    local inset = GuiSvc:GetGuiInset()
    local pos = Window.AbsolutePosition
    local size = Window.AbsoluteSize
    local limit = pos.Y + Header.AbsoluteSize.Y

    local function inBand(point)
        return point.X >= pos.X
            and point.X <= pos.X + size.X
            and point.Y >= pos.Y
            and point.Y <= limit
    end

    return inBand(mouse) or inBand(mouse - inset)
end

-- EVERY cursor observation flows through this one function.
--
-- FREE observation: the menu moves by EXACTLY the cursor's
-- movement -- never more, never less, never in another
-- direction (modulo the on-screen clamp).
--
-- FROZEN observation: lastCursor is updated, the menu does
-- not move. The change is recorded so the moment the freeze
-- lifts, only NEW movement is applied -- no debt.
local function ConsumeCursor(mouse, free)
    local delta = mouse - DragSeenMouse
    DragSeenMouse = mouse

    if delta.X == 0 and delta.Y == 0 then
        return 0
    end

    if not free then
        return 0
    end

    local viewport = workspace.CurrentCamera
        and workspace.CurrentCamera.ViewportSize
        or Vector2.new(1920, 1080)

    local half = Window.AbsoluteSize * 0.5

    -- The center always stays on screen horizontally, and
    -- the top edge stays on screen vertically -- so the
    -- menu can never be lost off-screen.
    local center = Vector2.new(
        math.clamp(DragCenter.X + delta.X, 0, viewport.X),
        math.clamp(DragCenter.Y + delta.Y, half.Y, viewport.Y)
    )

    local old = DragCenter
    DragCenter = center
    Window.Position = UDim2.fromOffset(center.X, center.Y)

    if DragDebug and DragWritePrints < 6 then
        DragWritePrints = DragWritePrints + 1
        print("[nebula-drag] move", DragWritePrints,
            "| delta:", delta, "| from:", old,
            "| to:", center, "| cursor:", mouse)
    end

    return delta.Magnitude
end

local function BeginDrag(input)
    if Destroyed or Animating or not IsOpen then return end

    -- A modal owns the pointer while it is up: the menu
    -- behind it must not move either.
    if ModalOpen or ServerInfoId then return end

    if input.UserInputType ~= Enum.UserInputType.MouseButton1
        and input.UserInputType ~= Enum.UserInputType.Touch then
        return
    end

    -- ONLY THE TOP BAR DRAGS. Checked before DragBlocked
    -- so a body press costs a single geometric test.
    if not OverDragBar() then return end

    if DragBlocked(input) then return end

    -- One press = one drag.
    if Dragging then return end

    Dragging = true
    DragEngaged = false

    -- Keep the cursor free: some games snap it to the center
    -- of the screen the moment you press.
    UserInputService.MouseBehavior = Enum.MouseBehavior.Default

    -- Seed BOTH references from live reads -- but the menu
    -- center in the space we WRITE in. Window.Position
    -- (IgnoreGuiInset = true) measures from the top of the
    -- screen; AbsolutePosition measures from below the
    -- topbar, so add the inset so seed and writer share ONE
    -- space. Pressing writes NOTHING to Window.Position:
    -- the menu cannot move at press time, by construction.
    local topLeftInset = GuiSvc:GetGuiInset()
    DragCenter = Window.AbsolutePosition
        + Window.AbsoluteSize * 0.5
        + Vector2.new(topLeftInset.X, topLeftInset.Y)
    DragSeenMouse = UserInputService:GetMouseLocation()
    DragPressMouse = DragSeenMouse

    -- NO press-settle freeze: the menu follows from the very
    -- first pixel of hand movement.
    DragAbsorbUntil = 0
    DragWritePrints = 0
    DragAbsorbPrints = 0

    if DragDebug then
        local vp = workspace.CurrentCamera
            and workspace.CurrentCamera.ViewportSize
            or Vector2.zero

        print("[nebula-drag] press | at:", DragPressMouse,
            "| center:", DragCenter, "| viewport:", vp,
            "| vp center:", vp * 0.5,
            "| abs:", Window.AbsolutePosition
                + Window.AbsoluteSize * 0.5,
            "| inset:", GuiSvc:GetGuiInset())
    end
end

-- Global fallback: hit-test the window directly on any
-- press, independent of how GUI input propagates. Presses
-- outside the window (or on the launcher) are ignored.
-- (The per-object InputBegan hooks are attached in the
-- warm-up, once the pooled shell exists.)
local function GlobalBeginDrag(input)
    if input.UserInputType ~= Enum.UserInputType.MouseButton1
        and input.UserInputType ~= Enum.UserInputType.Touch then
        return
    end

    if not MouseOver(Window) then return end

    -- The global path bypasses GUI propagation, but it must
    -- obey the same rule: BeginDrag's OverDragBar check
    -- only lets presses on the top bar through.
    BeginDrag(input)
end

--========================================
-- RIGHT-CLICK CAMERA
-- The window is Active, so a right press landing ON the
-- menu is swallowed by the GUI and the game's camera never
-- sees it -- pointer over the menu meant no rotation at
-- all. Re-inject that press through VirtualInputManager
-- (engine level: it arrives as ordinary, unprocessed game
-- input), pairing every forwarded press with its release.
-- The mirror case is covered too: a native right-press
-- started off the menu whose release lands on the menu
-- gets its release injected.
--========================================

local RMBForwarded = false
local RMBNative = false
local RMBWarned = false

local function InjectRMB(down)
    local ok = pcall(function()
        local vim = game:GetService("VirtualInputManager")
        local loc = UserInputService:GetMouseLocation()
        vim:SendMouseButtonEvent(
            math.floor(loc.X), math.floor(loc.Y), 1, down, game, 1)
    end)

    if not ok and not RMBWarned then
        RMBWarned = true
        print("[nebula] VirtualInputManager unavailable -- "
            .. "right-click over the menu cannot rotate the camera")
    end
end

Connect(UserInputService.InputBegan, function(input, processed)
    if Destroyed or not IsOpen then return end
    if input.UserInputType ~= Enum.UserInputType.MouseButton2 then
        return
    end

    if processed then
        -- The GUI ate it. Only re-inject presses that
        -- landed on OUR window: other GUIs (chat, other
        -- menus) keep their own handling.
        if not RMBForwarded and MouseOver(Window) then
            RMBForwarded = true
            InjectRMB(true)
        end
    else
        -- The game saw this press natively. Our own
        -- re-injected presses arrive here too (they are
        -- unprocessed) -- harmless, because RMBForwarded
        -- is checked first when the release comes.
        RMBNative = true
    end
end)

Connect(UserInputService.InputEnded, function(input, processed)
    if input.UserInputType ~= Enum.UserInputType.MouseButton2 then
        return
    end

    if RMBForwarded then
        RMBForwarded = false
        RMBNative = false
        InjectRMB(false)
    elseif RMBNative then
        RMBNative = false
        -- Native press, but the release was swallowed (it
        -- landed on the menu or another GUI): hand it over
        -- so the camera's right-drag ends cleanly instead
        -- of being stuck panning forever.
        if processed or MouseOver(Window) then
            InjectRMB(false)
        end
    end
end)

--========================================
-- WHEEL SCROLL
-- The engine dispatches the mouse wheel by GUI hit-test:
-- the topmost GuiObject under the cursor receives it, and
-- it only reaches a ScrollingFrame when that object (or an
-- ancestor) is one -- overlays (including anything the
-- game draws above our ScreenGui) sink it silently. Scroll
-- from the GLOBAL MouseWheel event instead: it has no
-- hit-test to lose, and the scroll area is chosen right
-- here (innermost ScrollingFrame under the cursor that
-- overflows). `processed` is deliberately ignored: wheel
-- input landing on our own GUI is reported as processed,
-- so requiring unprocessed would disable this handler
-- exactly where it is needed.
--
-- Every decision the handler makes is traced to
-- nebula_wheel_diag.txt (and the console): if scrolling
-- still misbehaves, that file says whether the event
-- arrived, what delta it carried, which area was picked
-- and where the canvas ended up.
--========================================

local WheelDiag = {}
local WheelDiagAt = 0

local function WheelLog(msg)
    print("[nebula] " .. msg)

    WheelDiag[#WheelDiag + 1] = tostring(msg)
    if #WheelDiag > 30 then
        table.remove(WheelDiag, 1)
    end

    -- Throttled file write: one flush per 250ms at most.
    local now = os.clock()
    if now - WheelDiagAt < 0.25 then return end
    WheelDiagAt = now

    pcall(function()
        writefile("nebula_wheel_diag.txt",
            table.concat(WheelDiag, "\n"))
    end)
end

local function WheelScroll(input)
    if input.UserInputType ~= Enum.UserInputType.MouseWheel then
        return
    end

    if Destroyed or not IsOpen then return end

    if Animating or ModalOpen or ServerInfoId then
        WheelLog("wheel ignored | anim=" .. tostring(Animating)
            .. " modal=" .. tostring(ModalOpen))
        return
    end

    if not Window then
        WheelLog("wheel ignored | no Window")
        return
    end

    -- Raw wheels report about +/-120 per notch, normalized
    -- ones about +/-1 (less on trackpads): scale the big
    -- ones down so one notch is one notch either way.
    local raw = input.Position.Z
    local delta = raw
    if math.abs(delta) >= 10 then
        delta = delta / 120
    end

    if delta == 0 then
        WheelLog("wheel delta 0 | raw=" .. tostring(raw))
        return
    end

    -- Innermost hit wins: page Content plus any child scroll
    -- boxes are candidates; the smaller rectangle is the
    -- deeper area, so nested boxes scroll before the page.
    local best = nil
    local bestArea = math.huge
    local stuck = nil

    for _, object in ipairs(Window:GetDescendants()) do
        if object:IsA("ScrollingFrame") and object.ScrollingEnabled then
            local size = object.AbsoluteSize
            local canvas = object.AbsoluteCanvasSize

            if MouseOver(object) then
                if canvas.Y > size.Y then
                    local area = size.X * size.Y
                    if area < bestArea then
                        best = object
                        bestArea = area
                    end
                else
                    -- Under the cursor but with nothing to
                    -- scroll: the canvas never grew (layout
                    -- bug), which no wheel fix can mask.
                    stuck = object
                end
            end
        end
    end

    if not best then
        if stuck then
            WheelLog("wheel no room | canvas="
                .. tostring(stuck.AbsoluteCanvasSize.Y)
                .. " view=" .. tostring(stuck.AbsoluteSize.Y))
        else
            WheelLog("wheel no target under cursor")
        end
        return
    end

    -- Wheel up (positive Z) shows earlier content: canvas
    -- position moves back. The engine clamps CanvasPosition
    -- against the CanvasSize PROPERTY -- if that still reads
    -- {0,0} (AutomaticCanvasSize computed the extent but
    -- never wrote it through), the clamp range is [0,0] and
    -- this write is dead on the next layout pass. Make the
    -- property real right here so the write always has a
    -- range to live in.
    local propH = best.CanvasSize.Y.Offset
        + best.CanvasSize.Y.Scale * best.AbsoluteSize.Y
    local need = math.ceil(best.AbsoluteCanvasSize.Y)
    if propH < need then
        best.CanvasSize = UDim2.fromOffset(0, need)
    end

    local maxY = math.max(0,
        best.AbsoluteCanvasSize.Y - best.AbsoluteSize.Y)
    local y = math.clamp(
        best.CanvasPosition.Y - delta * 60, 0, maxY)

    best.CanvasPosition = Vector2.new(0, y)

    -- rb: does the write stick at write time? canvassize:
    -- the CanvasSize PROPERTY -- the engine clamps
    -- CanvasPosition against it. If it reads {0,0},{0,0}
    -- while AbsoluteCanvasSize shows the real extent, the
    -- clamp range is [0,0] and every scroll write dies on
    -- the next layout pass.
    WheelLog(string.format(
        "wheel ok | raw=%.1f d=%.2f y=%.0f rb=%0.f canvassize=%s canvas=%.0f view=%.0f",
        raw, delta, y, best.CanvasPosition.Y,
        tostring(best.CanvasSize),
        best.AbsoluteCanvasSize.Y, best.AbsoluteSize.Y))
end

Connect(UserInputService.InputChanged, WheelScroll)
WheelLog("wheel listener attached")

-- THE CLASSIFIER. Every input event asks one question: was
-- the cursor just moved by YOUR HAND, or by something else?
-- Hand movement -> the menu follows 1:1. Anything else ->
-- the menu stays put (lastCursor still advances, so nothing
-- is owed later).
Connect(UserInputService.InputChanged, function(input)
    if Destroyed or not Dragging or not IsOpen then return end

    if input.UserInputType ~= Enum.UserInputType.MouseMovement
        and input.UserInputType ~= Enum.UserInputType.Touch then
        return
    end

    local mouse = UserInputService:GetMouseLocation()
    local now = os.clock()
    local delta = mouse - DragSeenMouse

    -- WHY is the menu frozen right now?
    --   grace : a game mouse lock was seen very recently
    --   lock  : the game holds a lock THIS INSTANT
    local grace = now < DragAbsorbUntil
    local state = UserInputService.MouseBehavior
    local lock = state ~= Enum.MouseBehavior.Default

    if lock then
        DragAbsorbUntil = now + 0.08
    end

    local frozen = grace or lock

    -- ONE-FRAME LOCKS: a game can lock the mouse, warp it to
    -- the exact middle of the screen and unlock again before
    -- our render callback ever sees the lock. The warp itself
    -- is the fingerprint: only LockCenter lands the cursor on
    -- the exact center.
    local warp = delta.Magnitude > 10 and AtScreenCenter(mouse)

    if warp then
        frozen = true
        DragAbsorbUntil = now + 0.08
    end

    -- Clicks stay reliable: the first few pixels from the
    -- press point belong to the click, not the drag.
    if not DragEngaged then
        if (mouse - DragPressMouse).Magnitude < 8 then
            frozen = true
        else
            DragEngaged = true

            if DragDebug then
                print("[nebula-drag] engaged | hand:",
                    mouse - DragPressMouse, "| delta:", delta,
                    "| mouse:", mouse, "| center:", DragCenter)
            end
        end
    end

    -- Safety net: no human hand moves the cursor this far
    -- between two input samples. Frozen, never followed.
    if delta.Magnitude > 500 then
        frozen = true

        if DragDebug then
            print("[nebula-drag] swallowed teleport:", delta,
                "| lock:", lock, "| state:", state)
        end
    end

    local moved = ConsumeCursor(mouse, not frozen)

    if DragDebug then
        if frozen and delta.Magnitude > 15
            and DragAbsorbPrints < 8 then
            DragAbsorbPrints = DragAbsorbPrints + 1
            print("[nebula-drag] absorbed | delta:", delta,
                "| grace:", grace,
                "| lock:", lock, "| warp:", warp)
        elseif moved > 100 then
            print("[nebula-drag] applied big move:", delta,
                "| mouse:", mouse, "| center:", DragCenter,
                "| state:", state)
        end
    end
end)

-- Keep the cursor completely free while the menu is open or
-- being dragged. Games and camera scripts re-lock the mouse
-- during the frame, so we run at a priority past even the
-- final built-in stage (Last): our unlock is the last writer
-- of the frame and wins the race every time.
local FreeCursorName = "NebulaFreeCursor"

pcall(function()
    RunService:UnbindFromRenderStep(FreeCursorName)
end)

RunService:BindToRenderStep(
    FreeCursorName,
    Enum.RenderPriority.Last.Value + 1000,
    function()
        if Destroyed then
            RunService:UnbindFromRenderStep(FreeCursorName)
            return
        end

        -- WITNESS: read the state BEFORE overwriting it. If it
        -- is not Default, a game engaged a mouse lock this
        -- frame -- the only way a Roblox game can move your
        -- cursor. Open a grace window so the cursor change
        -- that arrives is absorbed instead of dragging the
        -- menu along. Printed once per lock episode.
        if UserInputService.MouseBehavior
            ~= Enum.MouseBehavior.Default and Dragging then
            local first = os.clock() > DragAbsorbUntil
            DragAbsorbUntil = os.clock() + 0.08

            if DragDebug and first then
                print("[nebula-drag] game lock witnessed | mouse:",
                    UserInputService:GetMouseLocation())
            end
        end

        -- FREE THE CURSOR for menu use, but never fight a
        -- right-button camera drag: the default camera holds
        -- MouseBehavior.LockCenter while right-click rotates
        -- your view, and stomping that lock back to Default
        -- every frame is exactly why right-click could not
        -- move the camera with the menu open.
        local rightHeld = UserInputService:IsMouseButtonPressed(
            Enum.UserInputType.MouseButton2)
        local camDrag = rightHeld
            and UserInputService.MouseBehavior
                ~= Enum.MouseBehavior.Default

        if Dragging or (IsOpen and not camDrag) then
            UserInputService.MouseBehavior = Enum.MouseBehavior.Default
        end

        if Dragging then
            local now2 = os.clock()

            -- While frozen (lock grace), record cursor changes
            -- at the frame boundary too: each change must be
            -- recorded exactly once -- here or in the handler,
            -- whichever sees it first.
            if now2 < DragAbsorbUntil then
                ConsumeCursor(UserInputService:GetMouseLocation(), false)
            else
                -- WARP BEFORE ITS EVENT: a lock that opened and
                -- closed inside one frame leaves its warp sitting
                -- unconsumed on the cursor right here.
                local cur = UserInputService:GetMouseLocation()
                local pending = cur - DragSeenMouse

                if pending.Magnitude > 10 and AtScreenCenter(cur) then
                    DragAbsorbUntil = now2 + 0.08
                    ConsumeCursor(cur, false)

                    if DragDebug and DragAbsorbPrints < 8 then
                        DragAbsorbPrints = DragAbsorbPrints + 1
                        print("[nebula-drag] render warp absorbed:",
                            pending, "| cursor:", cur)
                    end
                end
            end
        end
    end
)

Connect(UserInputService.InputEnded, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        Dragging = false
        -- No cleanup needed: the next press re-seeds
        -- everything from live reads.
    end
end)

--========================================================
-- PART 4 : PAGES, NAVIGATION, FRAME LOOP
-- The whole interface is redrawn every frame from state:
-- the page functions submit widgets through Im, the
-- chrome reads CurrentPage / PageNameText / ClockText,
-- and the launcher reads the live ping/fps.
--========================================================

----------------------------------------
-- RENDER DIAGNOSTICS
-- An error raised inside a render callback can be
-- swallowed by the executor ("ran fine, nothing shows"),
-- so every milestone and the first real errors are also
-- written to nebula_render_diag.txt in the workspace.
-- Delete once everything is verified.
----------------------------------------

local DiagLines = {}

local function RenderDiag(msg)
    -- After a self destruct the trace files are deleted;
    -- nothing may write them again.
    if Destroyed then return end

    DiagLines[#DiagLines + 1] = tostring(msg)

    pcall(function()
        writefile("nebula_render_diag.txt", table.concat(DiagLines, "\n"))
    end)
end

RenderDiag("part4 reached")

local CurrentPage = "Home"
local PageNameText = "Nebula / Home"

-- Two-tone breadcrumb for the header: "Nebula" bright, "/"
-- accent purple, page name muted (demo top bar).
local PageNameRich =
    '<font color="#F5EFFF">Nebula</font> '
    .. '<font color="#AE64FF">/</font> '
    .. '<font color="#BFA0DE">Home</font>'

-- "Home" is not in the list: the nebula-circle logo at the
-- top of the rail IS the home button (logohit ->
-- Navigate("Home")). Updates and Tools were dropped from
-- the rail at the user's request (their pages still exist;
-- Home carries the updates grid). Server is a rail entry --
-- and Nameplates is NOT one: its button was removed from
-- the rail too, so the nameplate menu is reachable only
-- through the OPEN door on the Settings page.
local NavPages = { "Features", "Server" }

-- Toggle state outlives the frame that draws it.
local SettingsState = {
    Glow = true,
    Animations = true,
    Notifications = true,
    Compact = false,
}

-- NAMEPLATE SETTINGS: what the plate over a head shows --
-- which name, its colour, and both outline colours. The
-- state lives ON SettingsState (the top-level local budget
-- is full, so no new locals up here) and ApplyPlate pushes
-- it onto ONE plate; the Heartbeat calls ApplyPlate for
-- every live plate each frame, so a change in the menu
-- lands on all of them instantly -- no repaint, no rejoin.
SettingsState.NP = {
    NameColor = Color3.fromRGB(250, 247, 255),
    HandleColor = Color3.fromRGB(163, 137, 198),
    OutlineColor = Color3.fromRGB(4, 3, 8),
    RimColor = Color3.fromRGB(180, 55, 255),
    OutlineOn = true,   -- the dark glyph outline, on/off
    -- TWO CUSTOM NAMES: the display line and the main
    -- (@handle) line, each typed in the menu, each sent to
    -- the relay with every register beat so they are what
    -- OTHER copies paint on our plate. Empty = the real
    -- Roblox name for that line. NameDirty = either text
    -- just changed: the relay loop pushes /reg immediately
    -- instead of waiting 20s.
    CustomD = "",
    CustomU = "",
    NameDirty = false,
}

-- uid -> { d = display name, u = main name }, refreshed
-- from the relay's /names endpoint every roster beat. OUR
-- names live in NP.CustomD/U; this map is only what OTHER
-- copies sent, and ApplyPlate reads it over their plate.
-- (A plain string value is tolerated too: that is the
-- single-name shape an older copy sends.)
SettingsState.NPRoster = {}

----------------------------------------
-- COLOUR WHEEL
----------------------------------------
-- One shared popup for EVERY colour in the menu (the four
-- nameplate colours and the window background). It is its
-- OWN fullscreen window at ZIndex 12 -- a popup inside a
-- card would be clipped by the card -- drawn the way the
-- server info dialog is: a soft dim, a transparent
-- backdrop that swallows outside presses (they close it),
-- a blocker over the card body, then the card itself.
--
-- The square is a hue fill under two gradient veils (white
-- left->right = desaturate, black top->down = darken); the
-- bar is a seven-stop rainbow. Both sample the raw mouse
-- while held; the hex box takes an exact #RRGGBB value.

SettingsState.PickerHex = function(c)
    return string.format("#%02X%02X%02X",
        math.floor(c.R * 255 + 0.5),
        math.floor(c.G * 255 + 0.5),
        math.floor(c.B * 255 + 0.5))
end

SettingsState.Picker = {
    Open = false,
    Target = "",        -- an NP colour key, or "Bg"
    Label = "",         -- caption in the card's tag
    H = 0, S = 0, V = 0,-- the live colour as HSV (0..1)
    Hex = "#000000",
    Drag = nil,         -- "sv" | "hue" | nil
    JustOpen = false,   -- eat the opening press's frame
}

SettingsState.OpenPicker = function(target, color, label)
    local P = SettingsState.Picker
    local h, s, v = color:ToHSV()
    P.Open = true
    P.Target = target
    P.Label = label or target
    P.H, P.S, P.V = h, s, v
    P.Hex = SettingsState.PickerHex(color)
    P.Drag = nil
    P.JustOpen = true
end

SettingsState.PickerApply = function()
    local P = SettingsState.Picker
    local c = Color3.fromHSV(P.H, P.S, P.V)
    P.Hex = SettingsState.PickerHex(c)
    if P.Target == "Bg" then
        Config.Background = c
    else
        SettingsState.NP[P.Target] = c
    end
end

SettingsState.DrawPicker = function()
    local P = SettingsState.Picker

    -- ESCAPE-FIRST-CLOSE: part3's Escape handler cannot
    -- reach this table, so it drops a flag here (and reads
    -- NebulaPickerOpen back). Consume it before computing
    -- state so one Escape shuts only the wheel and a
    -- second one shuts the menu. Consumed unconditionally:
    -- a stale flag from a frame where the wheel was
    -- already shut must not linger.
    if NebulaPickerClosed then
        NebulaPickerClosed = false
        P.Open = false
        P.Drag = nil
    end

    -- shut whenever the menu is shut or a modal takes over,
    -- so a stale fullscreen shell can never outlive the
    -- menu: Visible = false re-hides the shell on every
    -- frame it stays closed
    local open = P.Open and IsOpen and not ModalOpen
    if not open then
        P.Open = false
        P.Drag = nil
    end

    -- publish for the Escape handler: true only while the
    -- wheel is actually on screen this frame
    NebulaPickerOpen = open

    local vp = workspace.CurrentCamera
        and workspace.CurrentCamera.ViewportSize
        or Vector2.new(1920, 1080)

    Im:Begin("ColorWheel", {
        Width = vp.X, Height = vp.Y, PosX = 0, PosY = 0,
        ZIndex = 12, HeaderH = 0, SidebarW = 0, Wash = false,
        TransparentMain = true, Radius = 0, PadX = 0, PadY = 0,
        Visible = open,
    })

    if open then
        local bw, bh = 340, 352
        local bx = math.floor((vp.X - bw) / 2)
        local by = math.floor((vp.Y - bh) / 2)

        -- dim so the menu recedes behind the wheel
        Im:SetCursorPos(0, 0)
        Im:BeginBox({
            Key = "pkdim", W = vp.X, H = vp.Y,
            Color = Color3.new(0, 0, 0), Alpha = 0.45,
            Radius = 0, NoHit = true,
        })
        Im:EndBox()

        -- clicking outside closes...
        Im:SetCursorPos(0, 0)
        if Im:Button("", {
            W = vp.X, H = vp.Y, Key = "pkbd",
            Color = Color3.new(0, 0, 0),
            BackgroundTransparency = 1,
        }) then
            P.Open = false
        end

        -- ...but a press on the card body is swallowed,
        -- never treated as an outside click
        Im:SetCursorPos(bx, by)
        Im:Button("", {
            W = bw, H = bh, Key = "pkblk",
            Color = Color3.new(0, 0, 0),
            BackgroundTransparency = 1,
        })

        Im:SetCursorPos(bx, by)
        Im:BeginBox({
            Key = "pkcard", W = bw, H = bh,
            Color = Color3.fromRGB(20, 13, 23), Radius = 14,
            Stroke = { Config.StrokePurple, 1, 0.5 },
        })

        Im:SetCursorPos(15, 12)
        Im:Text("COLOUR WHEEL", {
            W = bw - 130, H = 22, Size = 13, Font = "Bold",
            Key = "pktitle",
        })

        Im:SetCursorPos(bw - 128, 13)
        Im:SmallButton(P.Label, {
            W = 113, H = 20, Size = 8, Font = "Bold",
            Color = Config.TileActive,
            BackgroundTransparency = 0.3,
            TextColor = Config.LightPurple, Radius = 10,
            NoHit = true, Key = "pktag",
        })

        -- one veil = one UIGradient on a pooled child frame;
        -- two on the SAME frame would fight, so the square
        -- gets a white frame and a black frame stacked on
        -- the hue fill
        local function Veil(box, name, rot, color, trans)
            local g = box:FindFirstChild(name)
            if not g then
                g = Instance.new("UIGradient")
                g.Name = name
                g.Parent = box
            end
            g.Rotation = rot
            g.Color = color
            g.Transparency = trans
        end

        -- SATURATION / VALUE square
        local svx, svy, svw, svh = 16, 44, bw - 32, 168
        Im:SetCursorPos(svx, svy)
        Im:BeginBox({
            Key = "pksv", W = svw, H = svh,
            Color = Color3.fromHSV(P.H, 1, 1),
            Radius = 8, Clips = true,
        })

        Im:SetCursorPos(0, 0)
        local wv = Im:BeginBox({
            Key = "pksvw", W = svw, H = svh,
            Color = Color3.new(1, 1, 1), Alpha = 0,
            Radius = 8, Clips = true, NoHit = true,
        })
        Veil(wv, "veilw", 0,
            ColorSequence.new(Color3.new(1, 1, 1)),
            NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0),
                NumberSequenceKeypoint.new(1, 1),
            }))
        Im:EndBox()

        Im:SetCursorPos(0, 0)
        local bv = Im:BeginBox({
            Key = "pksvb", W = svw, H = svh,
            Color = Color3.new(0, 0, 0), Alpha = 0,
            Radius = 8, Clips = true, NoHit = true,
        })
        Veil(bv, "veilb", 90,
            ColorSequence.new(Color3.new(0, 0, 0)),
            NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1),
                NumberSequenceKeypoint.new(1, 0),
            }))
        Im:EndBox()
        Im:EndBox() -- square

        -- marker dot on the square
        Im:SetCursorPos(svx + P.S * svw - 5,
            svy + (1 - P.V) * svh - 5)
        Im:SmallButton("", {
            W = 10, H = 10, Key = "pksvm",
            Color = Color3.new(1, 1, 1), Radius = 5,
            NoHit = true,
            Stroke = { Color3.new(0, 0, 0), 1.5, 0.2 },
        })

        -- HUE bar
        local hx, hy, hw, hh = 16, 224, bw - 32, 24
        Im:SetCursorPos(hx, hy)
        local hbar = Im:BeginBox({
            Key = "pkhue", W = hw, H = hh,
            Color = Color3.new(1, 1, 1), Radius = 6,
            Clips = true, NoHit = true,
        })
        Veil(hbar, "hueg", 0, ColorSequence.new({
            ColorSequenceKeypoint.new(0.00,
                Color3.fromRGB(255, 0, 0)),
            ColorSequenceKeypoint.new(0.17,
                Color3.fromRGB(255, 255, 0)),
            ColorSequenceKeypoint.new(0.33,
                Color3.fromRGB(0, 255, 0)),
            ColorSequenceKeypoint.new(0.50,
                Color3.fromRGB(0, 255, 255)),
            ColorSequenceKeypoint.new(0.67,
                Color3.fromRGB(0, 0, 255)),
            ColorSequenceKeypoint.new(0.83,
                Color3.fromRGB(255, 0, 255)),
            ColorSequenceKeypoint.new(1.00,
                Color3.fromRGB(255, 0, 0)),
        }), NumberSequence.new(0))
        Im:EndBox()

        -- marker pill on the bar
        Im:SetCursorPos(hx + P.H * hw - 4, hy - 3)
        Im:SmallButton("", {
            W = 8, H = hh + 6, Key = "pkhued",
            Color = Color3.new(1, 1, 1), Radius = 4,
            NoHit = true,
            Stroke = { Color3.new(0, 0, 0), 1.5, 0.25 },
        })

        -- HEX box: type an exact value
        Im:SetCursorPos(16, 262)
        Im:Text("HEX", {
            W = 44, H = 30, Size = 10, Font = "Bold",
            Color = Config.Muted, Key = "pkhexl",
        })

        Im:SetCursorPos(64, 262)
        local typed = Im:InputText("", {
            W = 150, H = 30, Key = "pkhex",
            Value = P.Hex, Placeholder = "#RRGGBB",
        })

        local r, g, b = string.match(typed or "",
            "^#?(%x%x)(%x%x)(%x%x)$")
        if r then
            local c = Color3.fromRGB(
                tonumber(r, 16), tonumber(g, 16),
                tonumber(b, 16))
            if SettingsState.PickerHex(c) ~= P.Hex then
                local h2, s2, v2 = c:ToHSV()
                P.H, P.S, P.V = h2, s2, v2
                SettingsState.PickerApply()
            end
        end

        Im:SetCursorPos(bw - 130, 306)
        if Im:Button("CLOSE", {
            W = 114, H = 30, Key = "pkclose",
            Color = Config.Panel, TextColor = Config.LightPurple,
            Stroke = { Config.StrokePurple, 1, 0.6 },
        }) then
            P.Open = false
        end

        Im:EndBox() -- card

        -- RAW MOUSE sampling: the square and the bar track
        -- the pointer while held. JustOpen eats the opening
        -- frame so the press that opened the wheel can never
        -- sample it, and a drag only starts on a press that
        -- BEGINS inside the target.
        local mx, my, down, pressed = Im:Mouse()
        local svax, svay = bx + svx, by + svy
        local hxb, hyb = bx + hx, by + hy

        if P.JustOpen then
            P.JustOpen = false
            P.Drag = nil
        elseif down then
            if P.Drag == "sv"
                or (pressed
                    and mx >= svax and mx <= svax + svw
                    and my >= svay and my <= svay + svh) then
                P.Drag = "sv"
                P.S = math.clamp((mx - svax) / svw, 0, 1)
                P.V = math.clamp(1 - (my - svay) / svh, 0, 1)
                SettingsState.PickerApply()
            elseif P.Drag == "hue"
                or (pressed
                    and mx >= hxb and mx <= hxb + hw
                    and my >= hyb and my <= hyb + hh) then
                P.Drag = "hue"
                P.H = math.clamp((mx - hxb) / hw, 0, 0.9999)
                SettingsState.PickerApply()
            end
        else
            P.Drag = nil
        end
    end

    Im:End()
end

----------------------------------------
-- BACKGROUND IMAGE
----------------------------------------
-- The menu can wear any picture the executor can reach:
-- a file in the workspace, an http(s) link (downloaded into
-- the workspace first) or a plain asset id. The label
-- itself lives in DrawWindowFX -- this is only the state
-- and the loader. Session-only: nothing is written to disk
-- but the downloaded link file.

SettingsState.BG = {
    Src = "",       -- whatever the picture box is showing
    Asset = "",     -- resolved rbxasset url, "" = no picture
    Status = "",    -- one-line result under the buttons
}

SettingsState.BG.Load = function(src)
    local BG = SettingsState.BG

    src = string.gsub(src or "", "^%s+", "")
    src = string.gsub(src, "%s+$", "")
    if src == "" then
        BG.Status = "type a path, link or asset id"
        return
    end

    local url, why = nil, ""

    local function Resolve(path)
        local fn = getcustomasset
        if type(fn) ~= "function" then fn = get_custom_asset end
        if type(fn) ~= "function" then fn = getsynasset end
        if type(fn) ~= "function" then return nil end
        local ok, res = pcall(fn, path)
        if ok and type(res) == "string" and res ~= "" then
            return res
        end
        return nil
    end

    if string.match(src, "^https?://") then
        local body = HTTP(src)
        if body then
            local okw = pcall(writefile, "nebula_bg.png", body)
            if okw then
                url = Resolve("nebula_bg.png")
            end
            if not url then why = "could not save the link" end
        else
            why = "download failed"
        end
    elseif string.match(src, "^%d+$") then
        url = "rbxassetid://" .. src
    elseif string.match(src, "^rbxasset") then
        url = src
    else
        url = Resolve(src)
        if not url then why = "file not found" end
    end

    if url then
        BG.Asset = url
        BG.Status = "showing: " .. src
    else
        BG.Status = "failed: " .. why
    end
end


-- ONE COLOUR ROW, shared by every card that offers a
-- colour: the label on the left, a chip showing the live
-- hex on the right. Pressing the chip opens the wheel
-- pointed at the target -- an NP colour key, or "Bg" for
-- the window fill. Replaces the old nine-swatch rows: one
-- button, one wheel, any colour by hex code.
SettingsState.ColourRow = function(y, label, target, key, w)
    w = w or Im:ScopeWidth()
    local cur = target == "Bg"
        and Config.Background
        or SettingsState.NP[target]

    Im:SetCursorPos(15, y + 5)
    Im:Text(label, {
        W = 300, H = 22, Size = 11, Font = "Bold",
        Key = key .. "t",
    })

    -- the chip wears the colour itself; its text/border
    -- flip dark or light with the chip's luminance
    local lum = cur.R + cur.G + cur.B
    local fg = lum > 1.5
        and Color3.fromRGB(10, 8, 16)
        or Color3.new(1, 1, 1)

    Im:SetCursorPos(w - 165, y)
    if Im:SmallButton(SettingsState.PickerHex(cur), {
        W = 150, H = 30, Size = 10, Font = "Bold",
        Key = key, Color = cur, Radius = 8,
        TextColor = fg,
        Stroke = { fg, 1, 0.55 },
    }) then
        SettingsState.OpenPicker(target, cur, label)
    end
end

SettingsState.ApplyPlate = function(fx, plr)
    local cfg = SettingsState.NP
    local title = fx.title
    if not title then return end

    -- WHICH NAME: the display line and the main (@handle)
    -- line BOTH always show -- there is no mode switch
    -- anymore, the two inputs in the menu say it all. A
    -- custom name typed in the menu wins on its own line;
    -- for other players it arrives through the relay
    -- (NPRoster, refreshed every roster beat), so what they
    -- typed is what we paint. Empty = that line falls back
    -- to the real Roblox name. Text is re-asserted every
    -- frame so nothing that repaints the plate can stick to
    -- a stale name either.
    local rec = SettingsState.NPRoster[plr.UserId]
    local cd, cu = "", ""
    if type(rec) == "table" then
        cd = tostring(rec.d or "")
        cu = tostring(rec.u or "")
    elseif type(rec) == "string" then
        cd = rec
    end

    title.Text = string.upper(
        cd ~= "" and cd or plr.DisplayName)
    if fx.sub then
        fx.sub.Text = "@" .. (cu ~= "" and cu or plr.Name)
        fx.sub.Visible = true
    end

    -- COLOURS: name, handle, the dark outline that keeps the
    -- name readable over any background (with a real
    -- on/off now -- OFF hides the stroke instead of just
    -- recolouring it), and the rim around the plate itself.
    -- Nothing here touches geometry, so the zoom fit never
    -- fights these writes.
    title.TextColor3 = cfg.NameColor
    if fx.sub then fx.sub.TextColor3 = cfg.HandleColor end
    if fx.tStroke then
        fx.tStroke.Color = cfg.OutlineColor
        fx.tStroke.Enabled = cfg.OutlineOn
    end
    if fx.rim then fx.rim.Color = cfg.RimColor end
end

local FeatureState = { false, false, false, false }

-- Forward: the Settings page calls it when CONFIRM is
-- pressed (assigned below, well before any click).
local DoSelfDestruct

----------------------------------------
-- CONTENT HELPERS
-- Ports of the original's card builders, expressed as
-- cursor moves inside pooled boxes.
----------------------------------------

local function Card(key, h, opts)
    opts = opts or {}

    return Im:BeginBox({
        Key = key,
        W = opts.W or Im:ScopeWidth(),
        H = h,
        -- Cards are glass: a dark purple that stays partly
        -- see-through so the black canvas shows under them.
        Color = opts.Color or Config.CardGlass,
        Alpha = opts.Alpha ~= nil and opts.Alpha or 0.45,
        Radius = opts.Radius or 13,
        Stroke = opts.Stroke,
        Glow = opts.Glow,
        Gradient = opts.Gradient,
        Clips = opts.Clips,
        PadX = 0,
        PadY = 0,
    })
end

local function CardTitle(title, tag)
    local w = Im:ScopeWidth()

    Im:SetCursorPos(15, 10)
    Im:Text(title, {
        W = w * 0.7, H = 20, Size = 12, Font = "Bold",
        Key = "cardtitle",
    })

    if tag then
        Im:SetCursorPos(w - 70, 9)
        Im:SmallButton(tag, {
            W = 55, H = 22, Size = 9, Font = "Bold",
            Color = Config.TileActive,
            BackgroundTransparency = 0.3,
            TextColor = Config.LightPurple,
            Radius = 15, NoHit = true, Key = "cardtag",
        })
    end
end

local function Description(text, y)
    local w = Im:ScopeWidth()

    Im:SetCursorPos(15, y)
    Im:Text(text, {
        W = w - 30, H = 22, Size = 10, Color = Config.Muted,
        Key = "carddesc",
    })
end

local function PageHeader(w, title, description)
    -- Keep the content pad the window pushed (19, 19). Hard
    -- zeros here dropped both pads, so every page title sat
    -- flush against the sidebar AND the drag bar while the
    -- hero card on Home started 19px in -- the two never
    -- lined up.
    local px, py = Im:GetCursorPos()

    Im:SetCursorPos(px, py)
    Im:Text(title, {
        W = w, H = 32, Size = 22, Font = "Bold", Key = "pagetitle",
    })

    Im:SetCursorPos(px, py + 45)
    Im:Text(description, {
        W = w, H = 25, Size = 10, Color = Config.Muted, Key = "pagedesc",
    })

    Im:SetCursorPos(px, py + 70)
end

local function UpdateItem(update, y, key, x, boxW)
    -- optional x/boxW let Home lay items out in a two-column
    -- grid; the Updates page still uses the default full-width
    -- stack (x=15, width=ScopeWidth-25)
    if not boxW then
        boxW = Im:ScopeWidth() - 25
    end

    Im:SetCursorPos(x or 15, y)
    Im:BeginBox({
        Key = key, W = boxW, H = 55,
        Transparent = true, Radius = 0,
    })

    Im:SetCursorPos(0, 6)
    Im:SmallButton("", {
        W = 7, H = 7, Color = Config.Purple, Radius = 4,
        BackgroundTransparency = 0.3,
        NoHit = true, Key = "dot",
    })

    Im:SetCursorPos(17, 0)
    Im:Text(update.Title, {
        W = boxW - 20, H = 17, Size = 10, Font = "Bold", Key = "ut",
    })

    Im:SetCursorPos(17, 17)
    Im:Text(update.Description, {
        W = boxW - 20, H = 18, Size = 9, Color = Config.Muted, Key = "ud",
    })

    Im:SetCursorPos(17, 34)
    Im:Text(update.Date, {
        W = boxW - 20, H = 15, Size = 8,
        Color = Config.Muted, Key = "udate",
    })

    Im:EndBox()
end

local function SettingRow(key, title, desc, value, cw)
    Card(key, 58, { W = cw })
    local w = Im:ScopeWidth()

    Im:SetCursorPos(14, 8)
    Im:Text(title, {
        W = w * 0.7, H = 19, Size = 11, Font = "Bold", Key = "st",
    })

    Im:SetCursorPos(14, 29)
    Im:Text(desc, {
        W = w * 0.7, H = 17, Size = 9, Color = Config.Muted, Key = "sd",
    })

    Im:SetCursorPos(w - 50, 19)
    local nv = Im:Toggle({ W = 36, H = 20, Value = value, Key = "tg" })

    Im:EndBox()
    Im:Spacing(13)

    return nv
end

----------------------------------------
-- HOME PAGE
----------------------------------------

local function HomePage()
    local w = Im:ScopeWidth() - 38

    -- WELCOME (hero card, styled after the demo's gradient
    -- card: #120720 + purple wash, #8828F0 edge with a soft
    -- halo, accent line down the left side)

    Card("home_welcome", 155, {
        W = w, Color = Config.CardGlass, Alpha = 0.45, Radius = 18,
        Gradient = true,
    })
    local cw = Im:ScopeWidth()

    Im:SetCursorPos(23, 24)
    Im:Text("NEBULA SCRIPTS", {
        W = 220, H = 18, Size = 9, Font = "Bold",
        Color = Config.HeroLabel, Key = "we1",
    })

    Im:SetCursorPos(23, 49)
    Im:Text(
        '<font color="#FAF7FF">Welcome to</font> '
        .. '<font color="#BE48FF">Nebula.</font>',
        {
            W = cw * 0.8, H = 32, Size = 23, Font = "Bold",
            RichText = true, Key = "we2",
        }
    )

    Im:SetCursorPos(23, 85)
    Im:Text("Your universe. Your experience.", {
        W = cw * 0.8, H = 18, Size = 10, Color = Config.Tagline,
        Key = "we3",
    })

    -- purple tick + credit line
    Im:SetCursorPos(23, 112)
    Im:BeginBox({
        Key = "herotick", W = 4, H = 16,
        Color = Config.Tick, Radius = 2,
    })
    Im:EndBox()

    Im:SetCursorPos(34, 111)
    Im:Text("MADE WITH PRECISION BY CHIFFON.", {
        W = cw * 0.8, H = 18, Size = 9, Font = "Bold",
        Color = Config.Credit, Key = "we4",
    })

    -- MAIN ICON: the nebula circle logo (the same asset as
    -- the sidebar tile) inside a glass badge. The photo is
    -- square and centered, so the image is anchored on its
    -- own center and sized 150px inside the 104px badge:
    -- the extra size keeps the SQUARE corners outside the
    -- clip at EVERY rotation angle (104 x sqrt(2) = 147),
    -- so the spin can never expose a bare corner. NoHit
    -- keeps it decorative.
    local iconBox = 104

    Im:SetCursorPos(cw - 154, 26)
    Im:BeginBox({
        Key = "heroclip", W = iconBox, H = iconBox,
        Color = Config.CardGlass, Alpha = 0.45, Radius = 18,
        Gradient = true, Clips = true,
    })

    Im:SetCursorPos(iconBox / 2, iconBox / 2)
    local _, heroImg = Im:ButtonImage(LogoURL, {
        W = 150, H = 150, Key = "heroicon",
        BackgroundTransparency = 1,
        NoHit = true,
    })

    -- Slow spin: Rotation pivots on the ANCHOR point, so the
    -- anchor is the image center -- otherwise it would
    -- orbit the top-left corner. 8 deg/s = one lap/45s.
    if heroImg then
        heroImg.AnchorPoint = Vector2.new(0.5, 0.5)
        heroImg.Rotation = (os.clock() * 8) % 360
    end
    Im:EndBox()

    -- "N" placeholder until the logo image renders
    if LogoShowLetter or LogoURL == "" then
        Im:SetCursorPos(cw - 154, 26)
        Im:Text("N", {
            W = iconBox, H = iconBox, Size = 30, Font = "Bold",
            Color = Color3.new(1, 1, 1),
            Align = Enum.TextXAlignment.Center, Key = "heroicon_n",
        })
    end

    Im:EndBox()
    Im:Spacing(13)

    -- METRICS

    Im:BeginBox({
        Key = "metrics", W = w, H = 70,
        Transparent = true, Radius = 0,
    })

    local cellW = math.floor(w * 0.24)
    local gap = math.floor(w * 0.013)

    -- Center the row inside the box: 4 cells + 3 gaps are
    -- usually a few pixels narrower than the card.
    local rowW = cellW * 4 + gap * 3
    local cellPad = math.floor((w - rowW) / 2)

    -- LIVE: ping/fps come from the stats loop in part1
    -- (the same values the launcher pill shows), players
    -- from the service. Each cell gets a corner icon, a
    -- bigger value, and an accent underline — for PLAYERS
    -- the underline doubles as an occupancy meter.
    local playerCount = #Players:GetPlayers()
    local playerMax = math.max(Players.MaxPlayers, 1)

    local metricData = {
        { label = "PERFORMANCE", value = FpsText,
            color = FpsColor, icon = "Perf", fill = 1 },
        { label = "PING", value = PingText,
            color = PingColor, icon = "Ping", fill = 1 },
        { label = "PLAYERS",
            value = tostring(playerCount)
                .. "/" .. tostring(Players.MaxPlayers),
            color = Config.Text, icon = "Players",
            iconColor = Config.Purple,
            fill = playerCount / playerMax },
        { label = "SERVER", value = ServerLabel,
            color = Config.Purple, icon = "Server", fill = 1 },
    }

    for i, data in ipairs(metricData) do
        Im:SetCursorPos(cellPad + (i - 1) * (cellW + gap), 0)

        local cell = Im:BeginBox({
            Key = "metric" .. i, W = cellW, H = 70,
            Color = Config.CardGlass, Alpha = 0.45, Radius = 13,
        })

        -- corner icon, re-tinted every frame (green/red for
        -- fps+ping as conditions change)
        local accent = data.iconColor or data.color or Config.Purple
        local icon = DrawIcon(cell, data.icon, accent, "micon" .. i)
        if icon then
            icon.AnchorPoint = Vector2.new(0.5, 0.5)
            icon.Position = UDim2.fromOffset(cellW - 17, 18)
        end

        Im:SetCursorPos(12, 11)
        Im:Text(data.label, {
            W = cellW - 44, H = 15, Size = 9, Color = Config.Muted,
            Key = "ml",
        })

        Im:SetCursorPos(12, 31)
        Im:Text(data.value, {
            W = cellW - 24, H = 25, Size = 15, Font = "Bold",
            Color = data.color,
            Key = "mv",
        })

        -- accent underline: full stripe, or proportional fill
        -- for the players occupancy meter
        local barW = math.max(
            10, math.floor((cellW - 24) * math.min(data.fill or 1, 1))
        )

        Im:SetCursorPos(12, 60)
        Im:SmallButton("", {
            W = barW, H = 3, Color = accent, Radius = 2,
            BackgroundTransparency = 0.5, NoHit = true,
            Key = "mbar",
        })

        Im:EndBox()
    end

    Im:EndBox()
    Im:Spacing(13)

    -- DASHBOARD

    Im:BeginBox({
        Key = "dashboard", W = w, H = 290,
        Transparent = true, Radius = 0,
    })

    -- UPDATES, full width across the row (Quick Launch used
    -- to sit here; UpdateItem sizes itself from ScopeWidth)
    Im:SetCursorPos(0, 0)
    Card("updates", 290, { W = w, Clips = true })
    CardTitle("Nebula Updates", "LATEST")
    Description("Latest changes and announcements.", 33)

    if #NebulaUpdates == 0 then
        Im:SetCursorPos(15, 65)
        Im:Text("No updates available yet.", {
            W = w - 30, H = 25, Size = 10, Color = Config.Muted,
            Key = "noupdates",
        })
    else
        -- two per row: left cell, right cell, then wrap down
        local padX = 15
        local colGap = 20
        local itemW = math.floor((w - padX * 2 - colGap) / 2)

        for index, update in ipairs(NebulaUpdates) do
            local col = (index - 1) % 2
            local row = math.floor((index - 1) / 2)

            UpdateItem(
                update,
                58 + row * 55,
                "upd" .. index,
                padX + col * (itemW + colGap),
                itemW)
        end
    end

    Im:EndBox()

    Im:EndBox()
end

----------------------------------------
-- FEATURES PAGE
----------------------------------------

local FeatureNames = { "One", "Two", "Three", "Four" }

local function FeaturesPage()
    local w = Im:ScopeWidth() - 38

    PageHeader(w, "Features", "Customize your available features.")
    Im:Spacing(13)

    for i = 1, 4 do
        FeatureState[i] = SettingRow(
            "feat" .. i,
            "Feature " .. FeatureNames[i],
            "Example feature toggle",
            FeatureState[i],
            w
        )
    end
end

----------------------------------------
-- UPDATES PAGE
----------------------------------------

local function UpdatesPage()
    local w = Im:ScopeWidth() - 38

    PageHeader(w, "Nebula Updates",
        "All the latest news, changes and announcements.")
    Im:Spacing(13)

    local height = math.max(100, 60 + #NebulaUpdates * 65)
    Card("updates_page", height, { W = w })
    CardTitle("Update History", "LATEST")

    if #NebulaUpdates == 0 then
        Im:SetCursorPos(15, 60)
        Im:Text("No updates available yet.", {
            W = w - 30, H = 30, Size = 10, Color = Config.Muted,
            Key = "noupdates",
        })
    else
        for index, update in ipairs(NebulaUpdates) do
            UpdateItem(update, 48 + (index - 1) * 65, "upd" .. index)
        end
    end

    Im:EndBox()
end

----------------------------------------
-- TOOLS PAGE
----------------------------------------

local function ToolsPage()
    local w = Im:ScopeWidth() - 38

    PageHeader(w, "Tools", "Your Nebula workspace.")
    Im:Spacing(13)

    Card("tools_card", 100, { W = w })
    CardTitle("Tools Workspace")

    Im:SetCursorPos(15, 40)
    Im:Text("This section is ready for your own tools.", {
        W = w - 30, H = 25, Size = 10, Color = Config.Muted,
        Key = "toolstext",
    })

    Im:EndBox()
end

----------------------------------------
-- SERVER ACTIONS (rejoin + hop)
----------------------------------------

-- The Server page's two teleport actions. Rejoin uses
-- TeleportToPlaceInstance with the CURRENT job id, which
-- puts us back on this exact server. Hopping is the
-- standard client-side pattern: fetch a page of public
-- servers from Roblox's games API, skip our own instance
-- and any full server, pick one, then teleport. If the
-- list is empty/blocked, plain Teleport still lands us
-- in a fresh server.
local function ServerHop()
    task.spawn(function()
        local ok, body = pcall(HTTP,
            "https://games.roblox.com/v1/games/"
            .. tostring(game.PlaceId)
            .. "/servers/Public"
            .. "?sortOrder=Asc&limit=100")

        if not ok or type(body) ~= "string"
            or body == "" then
            Notify("Server list unavailable.")
            return
        end

        local ok2, data = pcall(function()
            return game:GetService("HttpService")
                :JSONDecode(body)
        end)

        if not ok2 or type(data) ~= "table"
            or type(data.data) ~= "table" then
            Notify("Server list unavailable.")
            return
        end

        local candidates = {}

        for _, srv in ipairs(data.data) do
            if type(srv) == "table"
                and type(srv.id) == "string"
                and srv.id ~= ""
                and srv.id ~= game.JobId
                and (tonumber(srv.playing) or 0)
                    < (tonumber(srv.maxPlayers)
                        or math.huge) then
                table.insert(candidates, srv.id)
            end
        end

        local tp = game:GetService("TeleportService")

        if #candidates == 0 then
            pcall(function()
                tp:Teleport(game.PlaceId,
                    Players.LocalPlayer)
            end)
            Notify("Teleporting to a new server...")
            return
        end

        local pick = candidates[math.random(#candidates)]

        local ok3 = pcall(function()
            tp:TeleportToPlaceInstance(
                game.PlaceId, pick, Players.LocalPlayer)
        end)

        Notify(ok3 and "Switching servers..."
            or "Teleport failed.")
    end)
end

----------------------------------------
-- OTHER SERVERS (page list + friend badges)
----------------------------------------

-- Live list of joinable servers for the Server page,
-- refreshed every 10s while the page is open. Friend
-- detection is two HTTP calls: my friends, then their
-- presence — presence carries the jobId of the server
-- each friend is in, which we match against the public
-- server list. Everything is pcall-wrapped: if HTTP is
-- blocked the page shows an empty state instead of
-- erroring, and never re-fires every frame.
local ServerListData = nil -- nil = never fetched
local ServerListAt = 0
local ServerListBusy = false
local ServerListPlace = 0
local ServerFriendThumbs = {} -- userId -> thumb content
local ServerListTab = "all" -- Other Servers: "all" | "friends"

local function RefreshServerList()
    if ServerListBusy then return end
    ServerListBusy = true

    task.spawn(function()
        local myPlace = game.PlaceId
        local myJob = game.JobId
        local http = game:GetService("HttpService")

        -- friends: id -> display name (fallback for when
        -- the presence payload has no name of its own)
        local friendNames = {}
        local friendIds = {}

        -- in-game first: Players:GetFriendsAsync needs no
        -- HTTP and no auth -- the raw friends endpoint 403s
        -- unauthenticated clients, which silently killed the
        -- whole friend match before
        pcall(function()
            local pages = Players:GetFriendsAsync(
                Players.LocalPlayer.UserId)

            if not pages then
                error("no FriendPages")
            end

            repeat
                for _, f in ipairs(pages:GetCurrentPage()) do
                    local fid = f.id or f.userId or f.Id
                    if fid then
                        friendNames[fid] = f.displayName
                            or f.DisplayName
                            or f.name or f.Username or "?"
                        table.insert(friendIds, fid)
                    end
                end

                -- IsFinished is a PROPERTY, not a method
                if pages.IsFinished then
                    break
                end
                pages:AdvanceToNextPageAsync()
            until false
        end)

        -- HTTP fallback for environments where FriendPages
        -- is unavailable
        if #friendIds == 0 then
            pcall(function()
                local resBody = HTTP(
                    "https://friends.roblox.com/v1/users/"
                    .. tostring(Players.LocalPlayer.UserId)
                    .. "/friends?limit=100")

                local data = http:JSONDecode(resBody)

                for _, f in ipairs(data.data or {}) do
                    local fid = f.id or f.userId
                    if fid then
                        friendNames[fid] =
                            f.displayName or f.name or "?"
                        table.insert(friendIds, fid)
                    end
                end
            end)
        end

        -- presence: which friends are in THIS place, and
        -- in which server (gameId IS the server's JobId)
        local friendJobs = {}

        if #friendIds > 0 then
            pcall(function()
                -- chunked: big single batches get truncated
                -- silently, dropping friends past the cut
                for i = 1, #friendIds, 50 do
                    local batch = {}
                    for j = i, math.min(i + 49, #friendIds) do
                        table.insert(batch, friendIds[j])
                    end

                    local resBody = HTTP(
                        "https://presence.roblox.com/v1/presence/users", {
                            Method = "POST",
                            Body = http:JSONEncode({
                                userIds = batch,
                            }),
                            Headers = {
                                ["Content-Type"] =
                                    "application/json",
                            },
                        })

                    local data = http:JSONDecode(resBody)

                    -- live-checked against the real API: the
                    -- payload key is userPresences (NOT
                    -- presences) and the server id is gameId
                    -- (NOT jobId) -- reading the wrong names
                    -- matched zero friends ever
                    for _, p in ipairs(data.userPresences
                        or data.presences or {}) do
                        local jid = p.gameId or p.jobId
                        if (p.placeId == myPlace
                            or p.rootPlaceId == myPlace)
                            and type(jid) == "string"
                            and jid ~= "" then
                            local arr = friendJobs[jid]
                            if not arr then
                                arr = {}
                                friendJobs[jid] = arr
                            end
                            table.insert(arr, {
                                id = p.userId,
                                name = friendNames[p.userId]
                                    or p.displayName
                                    or p.name or "?",
                            })
                        end
                    end
                end
            end)
        end

        -- the public server list itself. DESCending puts
        -- the busiest servers in the only page we fetch,
        -- and friends are by definition IN populated
        -- servers -- with Asc the page filled up with empty
        -- ones and a friend's server never made the cut
        local servers = {}

        pcall(function()
            local resBody = HTTP(
                "https://games.roblox.com/v1/games/"
                .. tostring(myPlace)
                .. "/servers/Public"
                .. "?sortOrder=Desc&limit=100")

            local data = http:JSONDecode(resBody)

            for _, s in ipairs(data.data or {}) do
                if type(s.id) == "string"
                    and s.id ~= ""
                    and s.id ~= myJob then
                    table.insert(servers, {
                        id = s.id,
                        playing = tonumber(s.playing) or 0,
                        max = tonumber(s.maxPlayers) or 0,
                        ping = tonumber(s.ping),
                        friends = friendJobs[s.id],
                    })
                end
            end
        end)

        -- friend servers ALWAYS first (most friends on
        -- top), then the busiest servers
        table.sort(servers, function(a, b)
            local af = a.friends and #a.friends or 0
            local bf = b.friends and #b.friends or 0
            if (af > 0) ~= (bf > 0) then return af > 0 end
            if af ~= bf then return af > bf end
            return a.playing > b.playing
        end)

        -- friend headshots for the rows we will actually
        -- show (only friends who landed in a listed server)
        local seen = {}

        for _, srv in ipairs(servers) do
            if srv.friends then
                for _, fr in ipairs(srv.friends) do
                    if not seen[fr.id] then
                        seen[fr.id] = true

                        local okT, thumb = pcall(function()
                            return Players:GetUserThumbnailAsync(
                                fr.id,
                                Enum.ThumbnailType.HeadShot,
                                Enum.ThumbnailSize.Size100x100)
                        end)

                        if okT and type(thumb) == "string"
                            and thumb ~= "" then
                            ServerFriendThumbs[fr.id] = thumb
                        end
                    end
                end
            end
        end

        -- one-line trace so a still-broken friend match can
        -- be read straight out of the workspace
        local matched = 0
        for _ in pairs(friendJobs) do
            matched = matched + 1
        end

        local fSrv = 0
        for _, s in ipairs(servers) do
            if s.friends then
                fSrv = fSrv + 1
            end
        end

        pcall(function()
            writefile("nebula_server_diag.txt",
                "friends=" .. tostring(#friendIds)
                .. " presence_jobs=" .. tostring(matched)
                .. " servers=" .. tostring(#servers)
                .. " friend_servers=" .. tostring(fSrv)
                .. " place=" .. tostring(myPlace)
                .. "\n")
        end)

        -- always commit (even an empty result) so a
        -- blocked HTTP doesn't re-fire every single frame
        ServerListData = servers
        ServerListAt = os.clock()
        ServerListPlace = myPlace
        ServerListBusy = false
    end)
end

----------------------------------------
-- SERVER PAGE
----------------------------------------

local function ServerPage()
    local w = Im:ScopeWidth() - 38
    local px = Im:GetCursorPos()

    PageHeader(w, "Server",
        "Rejoin, switch servers, or see who's here.")
    Im:Spacing(13)

    -- REGION HERO: gradient card with a glass icon badge,
    -- oversized label and a LIVE pill — the page headline
    local regBox = Card("srvregion", 96, {
        W = w, Gradient = true,
    })

    Im:SetCursorPos(15, 24)
    Im:BeginBox({
        Key = "srvregbadge", W = 48, H = 48,
        Color = Config.CardGlass, Alpha = 0.6, Radius = 14,
    })
    Im:EndBox()

    local regIcon = DrawIcon(regBox, "Server",
        Config.LightPurple, "srvregicon")
    if regIcon then
        regIcon.AnchorPoint = Vector2.new(0.5, 0.5)
        regIcon.Position = UDim2.fromOffset(39, 48)
    end

    Im:SetCursorPos(80, 26)
    Im:Text("SERVER REGION", {
        W = 220, H = 14, Size = 9, Font = "Bold",
        Color = Config.Muted, Key = "srvreglabel",
    })

    Im:SetCursorPos(78, 44)
    Im:Text(ServerLabel, {
        W = w - 260, H = 34, Size = 24, Font = "Bold",
        Color = Config.Purple, Key = "srvregval",
    })

    local regionLive = ServerLabel ~= "UNKNOWN"
        and ServerLabel ~= "LOADING..."

    Im:SetCursorPos(w - 92, 24)
    Im:SmallButton(regionLive and "LIVE" or "OFFLINE", {
        W = 77, H = 24, Size = 9, Font = "Bold",
        Color = Config.TileActive,
        BackgroundTransparency = 0.3,
        TextColor = regionLive and GoodColor or Config.Muted,
        Radius = 12, NoHit = true, Key = "srvlive",
    })

    Im:EndBox()
    Im:Spacing(13)

    -- ACTIONS: the reason this page exists — two big
    -- half-width buttons, the switch one is the primary
    -- purple CTA
    Card("srvactions", 84, { W = w })
    CardTitle("Server Actions")

    local bw = math.floor((w - 40) / 2)

    Im:SetCursorPos(15, 42)
    if Im:Button("REJOIN THIS SERVER", {
        W = bw, H = 32, Key = "srvrejoin",
        Color = Config.TileIdle,
        BackgroundTransparency = 0.3,
        TextColor = Config.Text,
        Font = "Bold", Size = 12,
        Radius = 11,
    }) then
        if game.JobId == "" then
            Notify("Rejoin unavailable here.")
        else
            local ok = pcall(function()
                game:GetService("TeleportService")
                    :TeleportToPlaceInstance(
                        game.PlaceId, game.JobId,
                        Players.LocalPlayer)
            end)
            Notify(ok and "Rejoining this server..."
                or "Rejoin failed.")
        end
    end

    Im:SetCursorPos(15 + bw + 10, 42)
    if Im:Button("SWITCH TO NEW SERVER", {
        W = bw, H = 32, Key = "srvhop",
        Color = Config.Purple,
        TextColor = Color3.fromRGB(250, 247, 255),
        Font = "Bold", Size = 12,
        Radius = 11,
    }) then
        ServerHop()
    end

    Im:EndBox()
    Im:Spacing(13)

    -- HALF ROW: players + ping as glass stat cards — big
    -- numbers, live occupancy bar, quality tag on ping
    local halfW = math.floor((w - 13) / 2)
    local _, ry = Im:GetCursorPos()

    Im:SetCursorPos(px, ry)
    Card("srvplayers", 70, { W = halfW })
    CardTitle("Players")

    -- Vertical rhythm in the 70px card: title 10-30, number
    -- 31-55, bar 59-63. The bar used to sit at y46 -- straight
    -- through the number text box (36-60), slicing the digits.
    Im:SetCursorPos(15, 31)
    Im:Text(tostring(#Players:GetPlayers()), {
        W = 52, H = 24, Size = 18, Font = "Bold",
        Color = Config.Text, Key = "srvplval",
    })

    Im:SetCursorPos(58, 35)
    Im:Text("/ " .. tostring(Players.MaxPlayers), {
        W = 60, H = 20, Size = 11, Font = "Medium",
        Color = Config.Muted, Key = "srvplmax",
    })

    local plCount = #Players:GetPlayers()
    local plMax = Players.MaxPlayers
    local occ = plMax > 0 and plCount / plMax or 0

    Im:SetCursorPos(15, 59)
    local bar = Im:BeginBox({
        Key = "srvplbar", W = halfW - 30, H = 4,
        Color = Config.TileIdle, Alpha = 0.6, Radius = 2,
    })

    Im:SetCursorPos(0, 0)
    Im:BeginBox({
        Key = "srvplfill",
        W = math.max(6, math.floor((halfW - 30) * occ)),
        H = 4, Color = Config.Purple, Alpha = 0.75,
        Radius = 2, Parent = bar,
    })
    Im:EndBox()
    Im:EndBox()

    Im:EndBox()

    Im:SetCursorPos(px + halfW + 13, ry)
    Card("srvping", 70, { W = halfW })
    CardTitle("Ping")

    -- Same rows as the players card so the twin cards align:
    -- number 31-55, quality tag centered on it (32-54).
    Im:SetCursorPos(15, 31)
    Im:Text(PingText, {
        W = 70, H = 24, Size = 18, Font = "Bold",
        Color = PingColor, Key = "srvpingval",
    })

    Im:SetCursorPos(halfW - 78, 32)
    Im:SmallButton(
        PingQuality >= 85 and "EXCELLENT"
            or PingQuality >= 65 and "GOOD"
            or PingQuality >= 40 and "FAIR" or "POOR", {
        W = 63, H = 22, Size = 8, Font = "Bold",
        Color = Config.TileActive,
        BackgroundTransparency = 0.3,
        TextColor = PingQuality >= 85 and GoodColor
            or PingQuality >= 40 and WarnColor
            or BadColor,
        Radius = 10, NoHit = true, Key = "srvpingtag",
    })

    Im:EndBox()

    -- OTHER SERVERS: joinable servers from Roblox's
    -- public list. Only the JOIN pill teleports; the row
    -- itself is hover feedback. Friend rows sort to the
    -- top, get the active tint, a FRIENDS PLAYING badge,
    -- overlapping headshot bubbles and their names in
    -- purple. Refreshes every 10s while the page is open.
    if not ServerListBusy
        and (ServerListData == nil
            or ServerListPlace ~= game.PlaceId
            or os.clock() - ServerListAt > 10) then
        RefreshServerList()
    end

    local allRows = ServerListData or {}

    -- the FRIENDS tab shows only servers your friends are
    -- sitting in; ALL is the full list (friends already
    -- sorted to the top by RefreshServerList)
    local rows = allRows
    if ServerListTab == "friends" then
        rows = {}
        for _, s in ipairs(allRows) do
            if s.friends and #s.friends > 0 then
                table.insert(rows, s)
            end
        end
    end

    local shown = math.min(#rows, 15)
    local extra = #rows - shown
    local listH = math.max(
        92, 46 + shown * 34 + (extra > 0 and 22 or 0))
    local listY = ry + 70 + 13

    Im:SetCursorPos(px, listY)
    Card("srvservers", listH, { W = w })
    CardTitle("Other Servers", nil)

    local cw = Im:ScopeWidth()

    -- header right side: [count] [ ALL | FRIENDS ]. The
    -- segmented pair filters the rows below; the badge
    -- counts what the CURRENT tab is showing.
    if ServerListData ~= nil then
        Im:SetCursorPos(cw - 193, 10)
        Im:SmallButton(tostring(#rows), {
            W = 40, H = 20, Size = 9, Font = "Bold",
            Color = Config.TileIdle,
            BackgroundTransparency = 0.3,
            TextColor = Config.Muted,
            Radius = 10, NoHit = true, Key = "srvcount",
        })
    end

    Im:SetCursorPos(cw - 63, 9)
    if Im:SmallButton("ALL", {
        W = 48, H = 22, Size = 9, Font = "Bold",
        Color = ServerListTab == "all" and Config.Purple
            or Config.TileIdle,
        BackgroundTransparency = ServerListTab == "all"
            and 0 or 0.3,
        TextColor = ServerListTab == "all"
            and Color3.fromRGB(250, 247, 255)
            or Config.Muted,
        Radius = 11, Z = 3, Key = "srvtaball",
    }) then
        ServerListTab = "all"
    end

    Im:SetCursorPos(cw - 145, 9)
    if Im:SmallButton("FRIENDS", {
        W = 76, H = 22, Size = 9, Font = "Bold",
        Color = ServerListTab == "friends" and Config.Purple
            or Config.TileIdle,
        BackgroundTransparency = ServerListTab == "friends"
            and 0 or 0.3,
        TextColor = ServerListTab == "friends"
            and Color3.fromRGB(250, 247, 255)
            or Config.Muted,
        Radius = 11, Z = 3, Key = "srvtabfr",
    }) then
        ServerListTab = "friends"
    end

    if #rows == 0 then
        Im:SetCursorPos(15, 50)
        local msg
        if ServerListBusy and #allRows == 0 then
            msg = "Loading servers..."
        elseif ServerListTab == "friends" then
            msg = "No friends are playing on other servers."
        else
            msg = "No servers found - HTTP may be blocked."
        end
        Im:Text(msg, {
            W = w - 30, H = 22, Size = 10,
            Color = Config.Muted, Key = "srvempty",
        })
    else
        for i = 1, shown do
            local srv = rows[i]
            local y = 44 + (i - 1) * 34
            local hasFr = srv.friends and #srv.friends > 0
            local full = srv.max > 0
                and srv.playing >= srv.max

            -- hover/press feedback only: joining takes an
            -- explicit press on the JOIN pill, so a stray
            -- click anywhere on the row can never teleport
            -- you by mistake; friend rows keep the active
            -- tint and a purple accent bar
            Im:SetCursorPos(12, y)
            Im:Button("", {
                W = w - 24, H = 30, Key = "srvrow" .. i,
                Color = hasFr and Config.TileActive
                    or Config.TileIdle,
                BackgroundTransparency = hasFr
                    and 0.5 or 0.28,
                Radius = 10, Z = 1,
            })

            if hasFr then
                Im:SetCursorPos(16, y + 6)
                Im:BeginBox({
                    Key = "srvacc" .. i, W = 4, H = 18,
                    Color = Config.Purple, Alpha = 0.3,
                    Radius = 2, NoHit = true,
                })
                Im:EndBox()
            end

            -- left: occupancy, bold
            Im:SetCursorPos(28, y)
            Im:Text(srv.playing .. "/" .. srv.max, {
                W = 62, H = 30, Size = 11, Font = "Bold",
                Color = hasFr and Config.LightPurple
                    or Config.Text,
                Key = "srvrowp" .. i,
            })

            -- friend rows wear a FRIENDS PLAYING badge so
            -- they are unmistakable even before expansion
            if hasFr then
                Im:SetCursorPos(104, y + 7)
                Im:SmallButton("FRIENDS PLAYING", {
                    W = 88, H = 16, Size = 8, Font = "Bold",
                    Color = Config.Purple,
                    TextColor = Color3.fromRGB(250, 247, 255),
                    Radius = 8, NoHit = true, Z = 3,
                    Key = "srvfrp" .. i,
                })
            end

            -- middle: overlapping friend headshots + names
            if hasFr then
                local n = math.min(#srv.friends, 3)

                for j = 1, n do
                    local fr = srv.friends[j]
                    local thumb = ServerFriendThumbs[fr.id]
                    local ax = 200 + (j - 1) * 16

                    Im:SetCursorPos(ax, y + 4)
                    Im:BeginBox({
                        Key = "srvfr" .. i .. "_" .. j,
                        W = 22, H = 22, Radius = 11,
                        Color = Config.TileIdle,
                        Alpha = 0.85, Clips = true,
                        Z = 2, NoHit = true,
                    })

                    if thumb then
                        Im:SetCursorPos(0, 0)
                        local _, fimg = Im:ButtonImage(thumb, {
                            W = 22, H = 22,
                            Key = "srvfri" .. i .. "_" .. j,
                            BackgroundTransparency = 1,
                            NoHit = true,
                        })

                        if fimg then
                            fimg.AnchorPoint =
                                Vector2.new(0.5, 0.5)
                            fimg.Position =
                                UDim2.fromOffset(11, 11)
                        end
                    else
                        Im:SetCursorPos(0, 0)
                        Im:Text(fr.name:sub(1, 1), {
                            W = 22, H = 22, Size = 11,
                            Font = "Bold",
                            Color = Config.LightPurple,
                            Align = Enum.TextXAlignment.Center,
                            Key = "srvfrl" .. i .. "_" .. j,
                        })
                    end

                    Im:EndBox()
                end

                local names = {}
                for j = 1, math.min(#srv.friends, 3) do
                    table.insert(names, srv.friends[j].name)
                end

                Im:SetCursorPos(200 + n * 16 + 8, y)
                Im:Text(table.concat(names, ", "), {
                    W = math.max(60,
                        (w - 245) - (208 + n * 16) - 8),
                    H = 30, Size = 10,
                    Font = "Bold",
                    Color = Config.LightPurple,
                    Key = "srvrowf" .. i,
                })
            end

            -- right: ping, INFO, then the JOIN pill
            Im:SetCursorPos(w - 245, y)
            Im:Text(srv.ping and (srv.ping .. " ms")
                or "-- ms", {
                W = 60, H = 30, Size = 10,
                Color = Config.Muted,
                Align = Enum.TextXAlignment.Right,
                Key = "srvrowg" .. i,
            })

            -- INFO: opens the server info menu (a modal
            -- dialog -- much more room to read)
            Im:SetCursorPos(w - 179, y + 4)
            if Im:SmallButton("INFO", {
                W = 66, H = 22, Size = 9, Font = "Bold",
                Color = Config.TileIdle,
                BackgroundTransparency = 0.3,
                TextColor = Config.LightPurple,
                Radius = 11, Z = 3,
                Key = "srvrowi" .. i,
            }) then
                ServerInfoId = srv.id
            end

            -- the ONLY thing on the row that joins: an
            -- explicit press on this pill (a full server
            -- still joins -- Roblox queues you for it
            -- natively, like the normal join flow)
            Im:SetCursorPos(w - 105, y + 4)
            if Im:SmallButton(full and "QUEUE" or "JOIN", {
                W = 78, H = 22, Size = 9, Font = "Bold",
                Color = Config.Purple,
                TextColor = Color3.fromRGB(250, 247, 255),
                Radius = 11, Z = 3,
                Key = "srvrowj" .. i,
            }) then
                local ok = pcall(function()
                    game:GetService("TeleportService")
                        :TeleportToPlaceInstance(
                            game.PlaceId, srv.id,
                            Players.LocalPlayer)
                end)
                Notify(ok and (full
                    and "Server is full - entering queue..."
                    or "Joining server...")
                    or "Join failed.")
            end

        end

        if extra > 0 then
            Im:SetCursorPos(15, 44 + shown * 34)
            Im:Text("...and " .. extra
                .. " more servers", {
                W = w - 30, H = 20, Size = 9,
                Color = Config.Muted, Key = "srvmore",
            })
        end
    end

    Im:EndBox()
end

----------------------------------------
-- SETTINGS PAGE
----------------------------------------

local function SettingsPage()
    local w = Im:ScopeWidth() - 38

    PageHeader(w, "Settings", "Make Nebula your own.")
    Im:Spacing(13)

    SettingsState.Glow = SettingRow(
        "set_glow", "Purple Glow", "Enable visual glow",
        SettingsState.Glow, w)
    SettingsState.Animations = SettingRow(
        "set_anim", "Animations", "Smooth interface animations",
        SettingsState.Animations, w)
    SettingsState.Notifications = SettingRow(
        "set_notif", "Notifications", "Show interface notifications",
        SettingsState.Notifications, w)
    SettingsState.Compact = SettingRow(
        "set_compact", "Compact Mode", "Compact interface layout",
        SettingsState.Compact, w)

    -- NAMEPLATE SETTINGS: the rail has NO Nameplates button
    -- anymore (removed at the user's request), so this row
    -- is the only door -- OPEN jumps to the dedicated
    -- nameplate menu, which keeps its own "< SETTINGS" back
    -- button. Settings stays a short list again.
    Card("np_open", 58, { W = w })
    local ow = Im:ScopeWidth()

    Im:SetCursorPos(14, 8)
    Im:Text("Nameplate Settings", {
        W = ow * 0.6, H = 19, Size = 11, Font = "Bold", Key = "npt",
    })

    Im:SetCursorPos(14, 29)
    Im:Text("Name, colours and outlines of the plate", {
        W = ow * 0.6, H = 17, Size = 9, Color = Config.Muted,
        Key = "npd",
    })

    -- Navigate lives further down the file, so the click
    -- goes through the handle stashed on SettingsState.
    Im:SetCursorPos(ow - 96, 16)
    if Im:SmallButton("OPEN", {
        W = 82, H = 26, Size = 10, Font = "Bold",
        Color = Config.Purple,
        TextColor = Color3.fromRGB(250, 247, 255),
        Radius = 8, Key = "npopen",
        Stroke = { Config.LightPurple, 1, 0.4 },
    }) and SettingsState.GoNameplates then
        SettingsState.GoNameplates("Nameplates")
    end

    Im:EndBox()
    Im:Spacing(13)

    -- MAIN BACKGROUND: colour AND picture, both live.
    -- Im:Begin re-applies Config.Background every frame and
    -- DrawWindowFX paints the picture over it, so a wheel
    -- pick or a loaded image lands with no repaint -- and
    -- the launcher pill + the window FX read the same
    -- value, so the rest of the chrome follows along.
    Card("bgset", 100, { W = w })
    CardTitle("Main Background")
    Description("Window colour -- the launcher follows.", 33)
    SettingsState.ColourRow(
        58, "WINDOW COLOUR", "Bg", "bgc", Im:ScopeWidth())

    Im:EndBox()
    Im:Spacing(13)

    -- BACKGROUND IMAGE: any picture the executor can reach
    -- -- a workspace file, a link (downloaded on the spot)
    -- or an asset id. REMOVE goes back to the flat colour.
    Card("bgimg", 158, { W = w })
    CardTitle("Background Image")
    Description("Any picture: file, link or asset id.", 33)

    local BG = SettingsState.BG
    local iw = Im:ScopeWidth()

    Im:SetCursorPos(15, 56)
    local bgtyped = Im:InputText("PICTURE", {
        W = iw - 175, H = 30, Key = "bgsrc",
        Value = BG.Src,
        Placeholder = "nebula_bg.png or https://...",
    })
    bgtyped = string.gsub(bgtyped or "", "^%s+", "")
    bgtyped = string.gsub(bgtyped, "%s+$", "")
    if bgtyped ~= BG.Src then
        BG.Src = bgtyped
    end

    Im:SetCursorPos(15, 114)
    if Im:Button("LOAD", {
        W = 130, H = 30, Size = 10, Font = "Bold",
        Color = Config.Purple,
        TextColor = Color3.fromRGB(250, 247, 255),
        Radius = 8, Key = "bgload",
        Stroke = { Config.LightPurple, 1, 0.4 },
    }) then
        SettingsState.BG.Load(BG.Src)
    end

    Im:SetCursorPos(155, 114)
    if Im:Button("REMOVE", {
        W = 130, H = 30, Size = 10, Font = "Bold",
        Color = Config.Panel, TextColor = Config.Muted,
        Radius = 8, Key = "bgremove",
        Stroke = { Config.StrokePurple, 1, 0.6 },
    }) then
        BG.Asset = ""
        BG.Status = "picture removed"
    end

    Im:SetCursorPos(300, 120)
    Im:Text(BG.Status, {
        W = iw - 315, H = 20, Size = 9, Color = Config.Muted,
        Key = "bgstat",
    })

    Im:EndBox()
    Im:Spacing(13)

    -- ABOUT

    Card("about", 90, { W = w })
    CardTitle("About Nebula")

    Im:SetCursorPos(15, 36)
    Im:Text("Nebula Scripts | Version " .. Config.Version, {
        W = w - 30, H = 20, Size = 10, Color = Config.Muted, Key = "about1",
    })

    Im:SetCursorPos(15, 57)
    Im:Text("Created by Chiffon", {
        W = w - 30, H = 20, Size = 11, Font = "Bold",
        Color = Config.LightPurple, Key = "about2",
    })

    Im:EndBox()
    Im:Spacing(13)

    -- DANGER ZONE

    Card("danger", 105, { W = w })

    Im:SetCursorPos(15, 10)
    Im:Text("Danger Zone", {
        W = w * 0.6, H = 20, Size = 12, Font = "Bold",
        Color = Config.Red, Key = "dzt",
    })

    Im:SetCursorPos(15, 34)
    Im:Text("Remove the Nebula interface.", {
        W = w - 30, H = 18, Size = 9, Color = Config.Muted, Key = "dzd",
    })

    Im:SetCursorPos(w - 165, 62)
    if Im:Button("SELF DESTRUCT", {
        W = 150, H = 32, Key = "destruct",
        Color = Color3.fromRGB(100, 30, 42),
        TextColor = Color3.fromRGB(255, 115, 125),
        Stroke = { Config.Red, 1, 0.35 },
    }) then
        ModalOpen = true
    end

    Im:EndBox()
end

----------------------------------------
-- PAGES + NAVIGATION
----------------------------------------

local Pages = {
    Home = HomePage,
    Features = FeaturesPage,
    Updates = UpdatesPage,
    Tools = ToolsPage,
    Server = ServerPage,
    Settings = SettingsPage,
}

local function Navigate(page)
    if Destroyed or not Pages[page] then return end

    CurrentPage = page
    PageNameText = "Nebula / " .. page
    PageNameRich =
        '<font color="#F5EFFF">Nebula</font> '
        .. '<font color="#AE64FF">/</font> '
        .. '<font color="#BFA0DE">' .. page .. '</font>'

    -- Fresh page starts at the top, like the original's
    -- ClearContent.
    if Content then
        Content.CanvasPosition = Vector2.zero
    end
end

-- the Settings page is declared ABOVE Navigate, so its OPEN
-- button reaches the navigation through this handle instead
-- of a new top-level local (the budget is full).
SettingsState.GoNameplates = Navigate

----------------------------------------
-- NAMEPLATE SETTINGS MENU
----------------------------------------

-- Its own menu, opened from the OPEN row on Settings (the
-- rail has NO Nameplates button anymore -- removed at the
-- user's request, so the page is reachable only through
-- that door). Anonymous on purpose: same local budget rule
-- -- the page rides on the Pages table.
Pages.Nameplates = function()
    local w = Im:ScopeWidth() - 38
    local cfg = SettingsState.NP

    PageHeader(w, "Nameplate Settings",
        "Change the plate shown over players' heads.")
    local hx, hy = Im:GetCursorPos()

    -- door back to Settings, parked top-right of the header
    Im:SetCursorPos(hx + w - 96, hy - 64)
    if Im:SmallButton("< SETTINGS", {
        W = 88, H = 26, Size = 9, Font = "Bold",
        Color = Config.Panel, TextColor = Config.LightPurple,
        Stroke = { Config.StrokePurple, 1, 0.6 }, Key = "npback",
    }) then
        Navigate("Settings")
    end
    Im:SetCursorPos(hx, hy)
    Im:Spacing(13)

    -- LIVE PREVIEW: a static mock of the plate, painted with
    -- the CURRENT settings on every frame -- so a click shows
    -- its effect here first, before it shows over a head.
    Card("npprev", 118, {
        W = w, Color = Color3.fromRGB(9, 7, 15), Alpha = 0.05,
        Radius = 14, Stroke = { cfg.RimColor, 2, 0.06 },
    })
    local pw = Im:ScopeWidth()

    Im:SetCursorPos(18, 14)
    Im:Text("PREVIEW", {
        W = 140, H = 14, Size = 8, Font = "Bold",
        Color = Config.Muted, Key = "nppv",
    })

    -- icon tile, same slot the real plate gives the badge
    Im:SetCursorPos(22, 48)
    Im:SmallButton("", {
        W = 46, H = 46, Key = "nppicon",
        Color = Config.Purple, Radius = 13, NoHit = true,
    })

    -- name line, with the same dark glyph outline the real
    -- plate uses (Contextual = stroke on the text). The two
    -- custom names win here exactly like they do on the
    -- plate: display name fills the title, main name fills
    -- the @handle line.
    local base = cfg.CustomD ~= "" and cfg.CustomD
        or Player.DisplayName
    local nameLine = string.upper(base)

    Im:SetCursorPos(84, 42)
    local nm = Im:Text(nameLine, {
        W = pw - 110, H = 26, Size = 19, Font = "Bold",
        Color = cfg.NameColor, Key = "nppname",
    })
    if nm then
        local st = nm:FindFirstChild("npline")
        if not st then
            st = Instance.new("UIStroke")
            st.Name = "npline"
            st.Thickness = 1.2
            st.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
            st.Parent = nm
        end
        st.Color = cfg.OutlineColor
        st.Transparency = 0.3
        -- same on/off as the real plate, so the preview
        -- never shows a stroke the plate won't draw
        st.Enabled = cfg.OutlineOn
    end

    -- handle line: always shown, exactly like the plate
    -- itself (Im:Text forces Visible = true each frame, so
    -- there is nothing to gate here)
    Im:SetCursorPos(84, 72)
    Im:Text("@" .. (cfg.CustomU ~= ""
        and cfg.CustomU or Player.Name), {
        W = 240, H = 16, Size = 11, Color = cfg.HandleColor,
        Key = "npphandle",
    })

    Im:EndBox()
    Im:Spacing(13)

    -- YOUR NAME: TWO boxes -- the display name that fills
    -- the title line and the main name that fills the
    -- @handle line. Both go out with the next register beat
    -- (NameDirty skips the 20s wait), so both are what
    -- other copies paint on our plate. Empty = that line
    -- falls back to the real Roblox name.
    Card("npnames", 120, { W = w })
    CardTitle("Your Name")
    Description("Shown on your plate to everyone else.", 33)

    -- trim the edges and cap the length so a pasted wall of
    -- text cannot outgrow the plate
    local function tidy(s)
        s = string.gsub(s or "", "^%s+", "")
        s = string.gsub(s, "%s+$", "")
        if #s > 20 then
            s = string.sub(s, 1, 20)
        end
        return s
    end

    Im:SetCursorPos(15, 56)
    local dn = tidy(Im:InputText("DISPLAY NAME", {
        W = 255, H = 30, Key = "npdn",
        Value = cfg.CustomD, Placeholder = "Display name...",
    }))

    Im:SetCursorPos(286, 56)
    local un = tidy(Im:InputText("MAIN NAME", {
        W = 255, H = 30, Key = "npun",
        Value = cfg.CustomU, Placeholder = "@username",
    }))

    if dn ~= cfg.CustomD then
        cfg.CustomD = dn
        cfg.NameDirty = true -- push /reg on the next beat
    end
    if un ~= cfg.CustomU then
        cfg.CustomU = un
        cfg.NameDirty = true
    end

    Im:SetCursorPos(557, 76)
    if Im:SmallButton("CLEAR", {
        W = 114, H = 30, Size = 10, Font = "Bold",
        Color = Config.Panel, TextColor = Config.Muted,
        Stroke = { Config.StrokePurple, 1, 0.7 },
        Key = "npclear",
    }) then
        if cfg.CustomD ~= "" or cfg.CustomU ~= "" then
            cfg.CustomD = ""
            cfg.CustomU = ""
            cfg.NameDirty = true
        end
    end

    Im:EndBox()
    Im:Spacing(13)

    -- COLOURS: every row is a label plus a hex chip that
    -- opens the shared colour wheel. The outline row also
    -- carries the real on/off switch: OFF hides the stroke
    -- on every plate and in the preview above.
    Card("npcol", 234, { W = w })
    CardTitle("Colours")
    Description("Pick any colour -- the wheel takes a hex code too.", 33)

    local colw = Im:ScopeWidth()

    SettingsState.ColourRow(
        58, "Name Colour", "NameColor", "npcn", colw)
    SettingsState.ColourRow(
        102, "Handle Colour", "HandleColor", "npch", colw)
    SettingsState.ColourRow(
        146, "Text Outline", "OutlineColor", "npco", colw)
    SettingsState.ColourRow(
        190, "Plate Rim", "RimColor", "npcr", colw)

    -- outline switch, parked between the label and the chip
    Im:SetCursorPos(330, 148)
    if Im:SmallButton(cfg.OutlineOn and "ON" or "OFF", {
        W = 64, H = 26, Size = 9, Font = "Bold",
        Key = "nptog",
        Color = cfg.OutlineOn and Config.Purple
            or Config.Panel,
        TextColor = cfg.OutlineOn
            and Color3.fromRGB(250, 247, 255)
            or Config.Muted,
        Radius = 7,
        Stroke = { cfg.OutlineOn and Config.LightPurple
            or Config.StrokePurple, 1,
            cfg.OutlineOn and 0.4 or 0.7 },
    }) then
        cfg.OutlineOn = not cfg.OutlineOn
    end

    Im:EndBox()
    Im:Spacing(13)

    -- NOTES + RESET
    Card("npnote", 62, { W = w })

    Im:SetCursorPos(15, 12)
    Im:Text("Changes apply to every plate instantly.", {
        W = w - 175, H = 18, Size = 9, Color = Config.Muted,
        Key = "npn1",
    })

    Im:SetCursorPos(15, 32)
    Im:Text("Plate size is locked -- it always fits the head.", {
        W = w - 175, H = 16, Size = 9, Color = Config.Muted,
        Key = "npn2",
    })

    Im:SetCursorPos(w - 152, 16)
    if Im:Button("RESET DEFAULTS", {
        W = 137, H = 30, Size = 10, Font = "Bold",
        Color = Config.Panel, TextColor = Config.LightPurple,
        Stroke = { Config.StrokePurple, 1, 0.6 }, Key = "npreset",
    }) then
        cfg.CustomD = ""
        cfg.CustomU = ""
        cfg.NameDirty = true
        cfg.OutlineOn = true
        cfg.NameColor = Color3.fromRGB(250, 247, 255)
        cfg.HandleColor = Color3.fromRGB(163, 137, 198)
        cfg.OutlineColor = Color3.fromRGB(4, 3, 8)
        cfg.RimColor = Color3.fromRGB(180, 55, 255)
    end

    Im:EndBox()
end

----------------------------------------
-- SELF DESTRUCT
----------------------------------------

-- filled in by the nameplate section further down: it owns
-- the plate tables, which are declared after this point.
-- Self destruct calls it so no plate survives on anyone.
local PlateTeardown = nil

DoSelfDestruct = function()
    if Destroyed then return end

    -- Flip the flag FIRST: every loop, pump and render-step
    -- callback checks it and stops touching the GUI.
    Destroyed = true
    IsOpen = false
    ModalOpen = false

    -- Release every connection the script owns.
    for _, connection in ipairs(Connections) do
        pcall(connection.Disconnect, connection)
    end

    table.clear(Connections)

    -- nameplates live on player characters, not in the
    -- ScreenGui: drop every plate and forget the script
    -- ever knew these players.
    if PlateTeardown then
        pcall(PlateTeardown)
    end

    -- Unbind both render-step hooks right now instead of
    -- waiting for their lazy self-unbind on the next frame
    -- (the names are literals: the locals live further down
    -- the file, after this function is built).
    for _, name in ipairs({ "NebulaImGuiFrame", "NebulaFreeCursor" }) do
        pcall(function()
            RunService:UnbindFromRenderStep(name)
        end)
    end

    -- Drop the pooled shells, the fade value and the GUI.
    pcall(function()
        Im:Destroy()
    end)

    pcall(function()
        FadeValue:Destroy()
    end)

    pcall(function()
        ScreenGui:Destroy()
    end)

    -- Erase every file this session wrote, so the workspace
    -- shows no trace of the script ever running.
    if type(delfile) == "function" then
        for _, path in ipairs({
            "nebula_render_diag.txt",
            "nebula_wheel_diag.txt",
            "nebula_server_diag.txt",
            "nebula_toast_diag.txt",
            "nebula_relay_diag.txt",
            "nebula_plate_diag.txt",
            "nebula_executor_diag.txt",
            "nebula_build_diag.txt",
            "logo_diag.txt",
            "nebula_logo.png",
            "nebula_star.png",
            "nebula_glow.png",
        }) do
            pcall(delfile, path)
        end
    end

    print("[Nebula] self destruct: interface, hooks and files removed.")
end

----------------------------------------
-- DRAWN X
-- The demo's close button and the safety button beside the
-- pill both draw their X as two bright strokes instead of a
-- letter. Built once per pooled button, re-tinted on hover.
----------------------------------------

local function XStrokes(ic, color)
    if not ic:GetAttribute("Built") then
        ic:SetAttribute("Built", true)

        for _, rot in ipairs({ 45, -45 }) do
            local bar = Instance.new("Frame")
            bar.AnchorPoint = Vector2.new(0.5, 0.5)
            bar.Position = UDim2.fromScale(0.5, 0.5)
            bar.Size = UDim2.fromOffset(16, 2.5)
            bar.Rotation = rot
            bar.BorderSizePixel = 0
            bar.BackgroundColor3 = color
            Corner(bar, 2)
            bar.Parent = ic
        end
    else
        for _, child in ipairs(ic:GetChildren()) do
            if child:IsA("Frame") then
                child.BackgroundColor3 = color
            end
        end
    end
end

----------------------------------------
-- LAUNCHER PILL
----------------------------------------

-- filled by the sprite loader near the FX code below; the
-- launcher pill needs it before DrawLauncher is defined
local GlowURL = ""

local function DrawLauncher()
    if not LauncherVisible then
        -- The pill must vanish with the menu. Its background
        -- frame is NOT pooled, so without hiding the shell
        -- here the black pill would linger on screen while
        -- the per-frame hide pass blanks its children (the
        -- "black box left at the top" symptom).
        local win = Im:Peek("Launcher")
        if win then
            win.Shell.Visible = false
        end

        return
    end

    Im:Begin("Launcher", {
        ZIndex = 1,
        Wash = false,
        HeaderH = 0,
        SidebarW = 0,
        Radius = 18,
        PadX = 0,
        PadY = 0,
        -- no shell surface and no edge clip: the pill and the
        -- safety button are two separate floating widgets
        TransparentMain = true,
        NoClip = true,
        -- the safety button and the toast live OUTSIDE the
        -- pill, so the launcher needs the full-screen shell
        -- as its focus rect (widget rects still gate what
        -- actually fires).
        HitRectShell = true,
    })

    -- The pill itself is the button; everything else on it
    -- is drawn NoHit so a press anywhere fires the toggle.
    Im:SetCursorPos(0, 0)
    local hit = Im:Button("", {
        W = 280, H = 36, Key = "pill",
        Color = Config.Background,
        Radius = 18,
    })

    -- AURORA: the same soft glow sweep as the window, in
    -- miniature. Clipped to the pill's rounded rect so it
    -- never spills, drawn under the readout text (later
    -- widgets paint on top).
    if GlowURL ~= "" then
        Im:SetCursorPos(0, 0)
        Im:BeginBox({
            Key = "pillfxclip", W = 280, H = 36,
            Alpha = 1, Radius = 18, Clips = true,
        })

        local t = os.clock()

        local function MiniWash(key, w, h, speed, phase,
            col, alpha)

            local span = 280 + w
            local bx = ((t * speed + phase) % span) - w / 2

            Im:SetCursorPos(bx, 18)
            local img = Im:Image(GlowURL, {
                W = w, H = h, Key = key,
                ScaleType = Enum.ScaleType.Stretch,
            })

            if img then
                img.AnchorPoint = Vector2.new(0.5, 0.5)
                img.Position = UDim2.fromOffset(bx, 18)
                img.Rotation = -18
                img.ImageColor3 = col
                img.ImageTransparency = T(alpha)
            end
        end

        -- main sweep: magenta, slow-ish for the small pill
        MiniWash("pillwash1", 190, 90, 130, 0,
            Color3.fromRGB(235, 60, 255), 0.66)

        -- secondary: violet, faster, staggered so the pill
        -- always has something moving through it
        MiniWash("pillwash2", 150, 70, 190, 340,
            Color3.fromRGB(175, 95, 255), 0.74)

        Im:EndBox()
    end

    -- FRIEND JOIN TOAST: for six seconds after a friend
    -- joins this server the pill becomes the message —
    -- their headshot pops in from the left with a
    -- back-eased scale bounce, the letters flip in one
    -- by one (90° -> 0°, cascading left to right), idle
    -- with a gentle phase-shifted wave, then flip out
    -- again while the head slides away. The normal
    -- readout is skipped (the hide pass clears whatever
    -- was not drawn this frame).
    if os.clock() < FriendJoinUntil then
        local elapsed = os.clock() - FriendJoinStart
        local total = FriendJoinUntil - FriendJoinStart
        local outStart = total - 0.5

        -- (re)build the per-letter layout when the name
        -- changes: advance widths are measured once, with
        -- the same font the labels draw in
        if FriendLettersName ~= FriendJoinName then
            FriendLetters = {}
            FriendLettersName = FriendJoinName

            local textSvc = game:GetService("TextService")
            local font = FontOf("Bold")
            local raw = FriendJoinName

            local function measure(s)
                local total = 0

                for i = 1, string.len(s) do
                    local ch = string.sub(s, i, i)
                    local w = 11

                    pcall(function()
                        w = textSvc:GetTextSize(
                            ch, 11, font,
                            Vector2.new(1000, 40)).X
                    end)

                    total = total + math.ceil(w) + 3
                end

                return total
            end

            -- the headshot eats 36px of the 280px pill, so
            -- trim the name with an ellipsis until the whole
            -- message fits — overflow would spill past the
            -- black pill and become unreadable over the game
            local trimmed = 0

            local function namePart()
                if trimmed == 0 then return raw end
                return string.sub(
                    raw, 1, string.len(raw) - trimmed)
                    .. "…"
            end

            local full = namePart() .. " JOINED"

            while string.len(raw) - trimmed > 4
                and measure(full) > 236 do
                trimmed = trimmed + 1
                full = namePart() .. " JOINED"
            end

            local nameLen = string.len(namePart())
            local cursor = 0

            for i = 1, string.len(full) do
                local ch = string.sub(full, i, i)
                local w = 11

                pcall(function()
                    w = textSvc:GetTextSize(
                        ch, 11, font, Vector2.new(1000, 40)).X
                end)

                local advance = math.ceil(w) + 3

                table.insert(FriendLetters, {
                    ch = ch,
                    x = cursor,
                    w = advance,
                    color = i <= nameLen
                        and Color3.fromRGB(250, 247, 255)
                        or Color3.fromRGB(190, 72, 255),
                })

                cursor = cursor + advance
            end

            FriendTotalW = cursor
        end

        -- layout: [headshot][gap][letters], whole block
        -- centered in the 280px pill
        local HEAD = 26
        local blockW = HEAD + 10 + FriendTotalW
        local originX = math.max(
            4, math.floor((280 - blockW) / 2))
        local headCx = originX + HEAD / 2
        local textX0 = originX + HEAD + 10

        -- HEADSHOT animation: slides in from off-pill
        -- left with an ease-out-back scale pop (overshoot
        -- past full size, then settle) — fast, the face
        -- is readable almost immediately
        local ht = math.clamp(elapsed / 0.28, 0, 1)
        local hu = ht - 1
        local he = 1 + 2.70158 * hu * hu * hu
            + 1.70158 * hu * hu
        local headS = 0.3 + 0.7 * he
        local headDx = -30 * (1 - he)
        local headA = math.clamp(elapsed / 0.14, 0, 1)

        if elapsed > outStart then
            -- ease-in: shrink, slide further left, fade
            local ho = math.clamp(
                (elapsed - outStart) / 0.3, 0, 1)
            local hei = ho * ho
            headS = headS * (1 - 0.75 * hei)
            headDx = headDx - 34 * hei
            headA = headA * (1 - ho)
        end

        Im:SetCursorPos(originX, 5)
        local _, headBtn = Im:ButtonImage(FriendHeadId, {
            W = HEAD, H = HEAD, Key = "fhead",
            NoHit = true,
            Color = Config.CardGlass,
            BackgroundTransparency =
                FriendHeadId ~= "" and 1 or 0.35,
            Corner = HEAD / 2,
        })

        if headBtn then
            headBtn.AnchorPoint = Vector2.new(0.5, 0.5)
            local s = math.max(1, math.floor(HEAD * headS))
            headBtn.Size = UDim2.fromOffset(s, s)
            headBtn.Position = UDim2.fromOffset(
                math.floor(headCx + headDx), 18)
            headBtn.ImageTransparency = 1 - headA
        end

        -- fallback while the thumbnail downloads: the
        -- friend's first letter on a glass disc, riding
        -- the same in/out animation as the head does
        if FriendHeadId == "" then
            Im:SetCursorPos(originX, 5)
            local flab = Im:Text(
                string.upper(
                    string.sub(FriendJoinName, 1, 1)), {
                W = HEAD, H = HEAD, Size = 12, Font = "Bold",
                Color = Config.LightPurple,
                Align = Enum.TextXAlignment.Center,
                Key = "fheadltr",
            })

            if flab then
                flab.AnchorPoint = Vector2.new(0.5, 0.5)
                flab.Position = UDim2.fromOffset(
                    math.floor(headCx + headDx), 18)
                flab.TextTransparency = 1 - headA
            end
        end

        -- the exit cascade must finish inside the 0.5s
        -- window or the tail letters hard-cut at the end
        local outStagger = math.min(
            0.015, 0.2 / math.max(1, #FriendLetters - 1))

        for i, letter in ipairs(FriendLetters) do
            local cx = textX0 + letter.x + letter.w / 2
            local rot, dx, dy, alpha = 0, 0, 0, 1

            -- the whole message lands in well under half a
            -- second: tiny stagger, short flip, no long fade
            local delay = 0.04 + (i - 1) * 0.012
            local tin = math.clamp(
                (elapsed - delay) / 0.16, 0, 1)

            if tin < 1 then
                -- ease-out-cubic flip-in: the letter
                -- starts vertical, rotates flat while
                -- sliding into place — opaque right away
                -- so the message is readable from the
                -- moment it appears
                local e = 1 - (1 - tin) ^ 3
                rot = 90 * (1 - e)
                dx = 6 * (1 - e)
                dy = -3 * (1 - e)
                alpha = math.min(tin * 3, 1)
            else
                -- idle wave: phase-shifted per letter
                dy = math.sin(elapsed * 2.5 + i * 0.55)
            end

            if elapsed > outStart then
                -- flip-out: each letter rotates away and
                -- lifts, first letter leading the cascade
                local oDelay = (i - 1) * outStagger
                local o = math.clamp(
                    (elapsed - outStart - oDelay) / 0.22,
                    0, 1)
                local eo = o * o
                rot = rot + 90 * eo
                dy = dy - 10 * eo
                alpha = alpha * (1 - o)
            end

            Im:SetCursorPos(textX0 + letter.x, 10)
            local lab = Im:Text(letter.ch, {
                W = letter.w, H = 16, Size = 11, Font = "Bold",
                Color = letter.color,
                Align = Enum.TextXAlignment.Center,
                Key = "flt" .. i,
            })

            -- Im:Text rewrites position/transparency every
            -- frame, so the animation is applied after it.
            -- alpha is OPACITY (1 = solid) but
            -- TextTransparency is its inverse — hence the
            -- 1 - alpha; forgetting this makes the text
            -- invisible while resting and reappear during
            -- the exit
            if lab then
                lab.AnchorPoint = Vector2.new(0.5, 0.5)
                lab.Position = UDim2.fromOffset(
                    math.floor(cx + dx),
                    math.floor(18 + dy))
                lab.Rotation = rot
                lab.TextTransparency = 1 - alpha
            end
        end
    else
        Im:SetCursorPos(14, 15)
        Im:SmallButton("", {
            W = 7, H = 7, Key = "pingdot", Color = PingColor,
            Radius = 4, NoHit = true,
        })

        Im:SetCursorPos(27, 0)
        Im:Text(PingText, {
            W = 60, H = 36, Size = 10, Color = PingColor, Key = "pingtext",
        })

        Im:SetCursorPos(100, 0)
        Im:Text("N E B U L A", {
            W = 80, H = 36, Size = 10, Font = "Bold",
            Color = Config.LightPurple,
            Align = Enum.TextXAlignment.Center, Key = "title",
        })

        Im:SetCursorPos(193, 0)
        Im:Text(FpsText, {
            W = 60, H = 36, Size = 10, Color = FpsColor,
            Align = Enum.TextXAlignment.Right, Key = "fpstext",
        })

        Im:SetCursorPos(259, 15)
        Im:SmallButton("", {
            W = 7, H = 7, Key = "fpsdot", Color = FpsColor,
            Radius = 4, NoHit = true,
        })
    end

    -- SAFETY SWITCH: a second self-destruct parked beside the
    -- pill, so the whole thing can be nuked even when the
    -- menu itself will not open. Same confirm modal as the
    -- Danger Zone button -- one mis-press must not wipe the
    -- interface by accident.
    Im:SetCursorPos(284, 1)
    if Im:Button("", {
        W = 34, H = 34, Key = "kill",
        Color = Color3.fromRGB(58, 14, 24),
        Stroke = { Config.Red, 1, 0.35 },
        Glow = { Config.Red, 3, 0.87 },
        Radius = 17,
        Icon = XStrokes,
        IconColor = Color3.fromRGB(255, 115, 125),
        IconHover = Color3.fromRGB(255, 170, 180),
    }) then
        ModalOpen = true
    end

    Im:End()

    if hit then
        ToggleWindow()
    end
end

----------------------------------------
-- WINDOW CHROME (header + sidebar)
----------------------------------------

local function DrawChrome(win)
    -- HEADER

    Im:PushScope(win.Header, 0, 0)
    local hw = win.Header.AbsoluteSize.X

    Im:SetCursorPos(22, 0)
    Im:Text(PageNameRich, {
        W = hw * 0.6, H = 57, Size = 15, RichText = true,
        Key = "pagename",
    })

    Im:SetCursorPos(hw - 115, 0)
    Im:Text(ClockText, {
        W = 75, H = 57, Size = 10, Color = Config.Clock, Key = "clock",
    })

    Im:SetCursorPos(hw - 46, 12)
    if Im:Button("", {
        W = 33, H = 33, Key = "close",
        Color = Config.CloseFill, BackgroundTransparency = 0.14,
        Radius = 10, Icon = XStrokes, IconColor = Config.CloseIcon,
    }) then
        ToggleWindow()
    end

    Im:PopScope()

    -- SIDEBAR

    Im:PushScope(win.Sidebar, 0, 0)
    local sh = win.Sidebar.AbsoluteSize.Y

    -- LOGO = HOME: the nebula circle logo is the brand/home
    -- control. It sits in the SAME bright low-purple tile
    -- the active nav item uses (TileActive @ 0.45), so the
    -- sidebar reads as one set. The photo is square and
    -- centered, so the image is anchored dead center and
    -- sized 44px to fill the 40px tile edge to edge -- the
    -- rounded clip rounds its corners like an app icon.
    -- The click lives on an invisible 40x40 button drawn
    -- last so the image can never eat clicks meant for the
    -- nav. This logo is permanent: no setting hides or
    -- replaces it.
    Im:SetCursorPos(13, 16)
    Im:BeginBox({
        Key = "logotile", W = 40, H = 40,
        Color = Config.TileActive, Alpha = 0.45,
        Radius = 12, Clips = true,
    })

    Im:SetCursorPos(20, 20)
    local _, logoImg = Im:ButtonImage(LogoURL, {
        W = 44, H = 44, Key = "logo",
        BackgroundTransparency = 1,
        NoHit = true,
    })

    -- anchor on the image center so it lands dead center
    -- in the tile (no spin here -- only the hero rotates)
    if logoImg then
        logoImg.AnchorPoint = Vector2.new(0.5, 0.5)
        logoImg.Rotation = 0
    end

    -- N placeholder until the logo image renders
    if LogoShowLetter or LogoURL == "" then
        Im:SetCursorPos(0, 0)
        Im:Text("N", {
            W = 40, H = 40, Size = 20, Font = "Bold",
            Color = Color3.new(1, 1, 1),
            Align = Enum.TextXAlignment.Center, Key = "logon",
        })
    end

    -- click target: exactly the tile, on top of the art
    Im:SetCursorPos(0, 0)
    if Im:Button("", {
        W = 40, H = 40, Key = "logohit",
        Color = Config.Purple, BackgroundTransparency = 1,
        Radius = 12,
    }) then
        Navigate("Home")
    end

    Im:EndBox()

    -- NAV ITEMS

    for index, page in ipairs(NavPages) do
        local active = page == CurrentPage
        local bx = 13
        local by = 72 + (index - 1) * 50

        Im:SetCursorPos(bx, by)

        if Im:Button("", {
            W = 40, H = 40, Key = "nav_" .. page,
            Color = active and Config.TileActive or Config.TileIdle,
            BackgroundTransparency = active and 0.45 or 0.25,
            Radius = 12,
        }) then
            Navigate(page)
        end

        local icon = DrawIcon(
            win.Sidebar,
            page,
            active and Config.IconActive or Config.IconIdle,
            "nav_" .. page
        )

        if icon then
            icon.AnchorPoint = Vector2.new(0.5, 0.5)
            icon.Position = UDim2.fromOffset(bx + 20, by + 20)
        end
    end

    -- SETTINGS pinned to the bottom of the strip

    local settingsActive = CurrentPage == "Settings"

    Im:SetCursorPos(13, sh - 56)

    if Im:Button("", {
        W = 40, H = 40, Key = "nav_Settings",
        Color = settingsActive and Config.TileActive or Config.TileIdle,
        BackgroundTransparency = settingsActive and 0.45 or 0.25,
        Radius = 12,
    }) then
        Navigate("Settings")
    end

    local settingsIcon = DrawIcon(
        win.Sidebar,
        "Settings",
        settingsActive and Config.IconActive or Config.IconIdle,
        "nav_Settings"
    )

    if settingsIcon then
        settingsIcon.AnchorPoint = Vector2.new(0.5, 0.5)
        settingsIcon.Position = UDim2.fromOffset(33, sh - 36)
    end

    Im:PopScope()

    -- FOOTER: the centered credit line pinned to the window
    -- floor, exactly like the original (Main child, bottom 23).
    Im:PushScope(win.Main, 0, 0)

    local mh = win.Main.AbsoluteSize.Y
    Im:SetCursorPos(0, mh - 23)
    Im:Text("NEBULA SCRIPTS  |  MADE BY CHIFFON", {
        W = win.Main.AbsoluteSize.X, H = 23, Size = 9,
        Color = Color3.fromRGB(95, 84, 112),
        Align = Enum.TextXAlignment.Center, Key = "footer",
    })

    Im:PopScope()
end

----------------------------------------
-- SELF-DESTRUCT CONFIRM (modal window)
----------------------------------------

local function DrawModal()
    if not ModalOpen then return end

    local vp = workspace.CurrentCamera
        and workspace.CurrentCamera.ViewportSize
        or Vector2.new(1920, 1080)

    Im:Begin("Modal", {
        Width = vp.X, Height = vp.Y, PosX = 0, PosY = 0,
        ZIndex = 3, HeaderH = 0, SidebarW = 0, Wash = false,
        Dim = 0.55, Radius = 0, PadX = 0, PadY = 0,
    })

    local bw, bh = 300, 155
    local bx = math.floor((vp.X - bw) / 2)
    local by = math.floor((vp.Y - bh) / 2)

    Im:SetCursorPos(bx, by)
    Im:BeginBox({
        Key = "confirm", W = bw, H = bh,
        Color = Color3.fromRGB(20, 13, 23), Radius = 12,
        Stroke = { Config.Red, 1, 0.2 },
    })

    Im:SetCursorPos(10, 12)
    Im:Text("SELF DESTRUCT", {
        W = bw - 20, H = 30, Size = 15, Font = "Bold",
        Color = Config.Red, Align = Enum.TextXAlignment.Center,
        Key = "sd_title",
    })

    Im:SetCursorPos(15, 47)
    Im:Text("Are you sure you want to remove Nebula completely?", {
        W = bw - 30, H = 40, Size = 10, Color = Config.Muted,
        Wrap = true, Key = "sd_desc",
    })

    Im:SetCursorPos(18, 105)
    if Im:Button("CONFIRM", {
        W = 120, H = 30, Key = "sd_yes",
        Color = Color3.fromRGB(130, 35, 50),
        TextColor = Color3.new(1, 1, 1),
    }) then
        -- Everything is gone at this point: stop drawing
        -- this frame immediately so no widget is created
        -- under the destroyed ScreenGui (which would log a
        -- frame error and rewrite the diag file we just
        -- deleted).
        DoSelfDestruct()
        return
    end

    Im:SetCursorPos(160, 105)
    if Im:Button("CANCEL", {
        W = 120, H = 30, Key = "sd_no",
    }) then
        ModalOpen = false
    end

    Im:EndBox()
    Im:End()
end

----------------------------------------
-- SERVER INFO (modal menu)
----------------------------------------

-- A proper dialog for one server: big friend headshots
-- with names, the numbers, the FULL job id (copyable) and
-- a join button. Replaces the old inline row panel, which
-- was too cramped to read.
local function DrawServerInfo()
    if not ServerInfoId or not IsOpen then return end

    -- the server may have dropped off the refreshed list
    local srv = nil
    for _, s in ipairs(ServerListData or {}) do
        if s.id == ServerInfoId then
            srv = s
            break
        end
    end

    if not srv then
        ServerInfoId = nil
        return
    end

    local full = srv.max > 0 and srv.playing >= srv.max

    local vp = workspace.CurrentCamera
        and workspace.CurrentCamera.ViewportSize
        or Vector2.new(1920, 1080)

    Im:Begin("InfoModal", {
        Width = vp.X, Height = vp.Y, PosX = 0, PosY = 0,
        ZIndex = 10, HeaderH = 0, SidebarW = 0, Wash = false,
        TransparentMain = true, Radius = 0, PadX = 0, PadY = 0,
    })

    -- shorter now: the SERVER ID row and COPY ID went
    -- away, so the buttons move up under PING
    local bw, bh = 470, 270
    local bx = math.floor((vp.X - bw) / 2)
    local by = math.floor((vp.Y - bh) / 2)

    -- The dim is a WIDGET, not the window background: a
    -- fullscreen box drawn as the very first child of the
    -- content, so the card and its buttons always paint on
    -- top of it and the darkening can never be missing.
    Im:SetCursorPos(0, 0)
    Im:BeginBox({
        Key = "infodim", W = vp.X, H = vp.Y,
        Color = Color3.new(0, 0, 0), Alpha = 0.45,
        Radius = 0, NoHit = true,
    })
    Im:EndBox()

    -- clicking the dim backdrop dismisses...
    Im:SetCursorPos(0, 0)
    if Im:Button("", {
        W = vp.X, H = vp.Y, Key = "infobd",
        Color = Color3.new(0, 0, 0),
        BackgroundTransparency = 1,
    }) then
        ServerInfoId = nil
    end

    -- ...but a press that lands on the card body is
    -- swallowed, never treated as a backdrop click: drawn
    -- after the backdrop, before the card's own buttons,
    -- so it wins the press and its release does nothing.
    Im:SetCursorPos(bx, by)
    Im:Button("", {
        W = bw, H = bh, Key = "infoblk",
        Color = Color3.new(0, 0, 0),
        BackgroundTransparency = 1,
    })

    Im:SetCursorPos(bx, by)
    Im:BeginBox({
        Key = "infocard", W = bw, H = bh,
        Color = Color3.fromRGB(20, 13, 23), Radius = 14,
        Z = 5, Stroke = { Config.Purple, 1, 0.35 },
    })

    Im:SetCursorPos(18, 14)
    Im:Text("SERVER INFO", {
        W = 300, H = 26, Size = 15, Font = "Bold",
        Color = Config.Text, Key = "infotitle",
    })

    Im:SetCursorPos(bw - 48, 14)
    if Im:SmallButton("X", {
        W = 30, H = 24, Size = 11, Font = "Bold",
        Color = Config.TileIdle,
        BackgroundTransparency = 0.3,
        TextColor = Config.Muted, Radius = 8,
        Key = "infox",
    }) then
        ServerInfoId = nil
    end

    Im:SetCursorPos(18, 52)
    Im:Text("FRIENDS IN THIS SERVER", {
        W = 300, H = 16, Size = 9, Font = "Bold",
        Color = Config.Muted, Key = "infolabel",
    })

    local fr = srv.friends

    if fr and #fr > 0 then
        local n = math.min(#fr, 4)

        for j = 1, n do
            local f = fr[j]
            local thumb = ServerFriendThumbs[f.id]
            local ax = 18 + (j - 1) * 112

            Im:SetCursorPos(ax, 74)
            Im:BeginBox({
                Key = "infoav" .. j, W = 44, H = 44,
                Radius = 22, Color = Config.TileIdle,
                Alpha = 0.85, Clips = true, NoHit = true,
            })

            if thumb then
                Im:SetCursorPos(0, 0)
                local _, img = Im:ButtonImage(thumb, {
                    W = 44, H = 44, Key = "infoai" .. j,
                    BackgroundTransparency = 1,
                    NoHit = true,
                })

                if img then
                    img.AnchorPoint = Vector2.new(0.5, 0.5)
                    img.Position = UDim2.fromOffset(22, 22)
                end
            else
                Im:SetCursorPos(0, 0)
                Im:Text(f.name:sub(1, 1), {
                    W = 44, H = 44, Size = 18, Font = "Bold",
                    Color = Config.LightPurple,
                    Align = Enum.TextXAlignment.Center,
                    Key = "infoal" .. j,
                })
            end

            Im:EndBox()

            Im:SetCursorPos(ax - 6, 122)
            Im:Text(f.name, {
                W = 104, H = 16, Size = 10, Font = "Bold",
                Color = Config.LightPurple,
                Align = Enum.TextXAlignment.Center,
                Key = "infonm" .. j,
            })
        end
    else
        Im:SetCursorPos(18, 80)
        Im:Text("No friends are playing in this server.", {
            W = 400, H = 22, Size = 11,
            Color = Config.Muted, Key = "infnofr",
        })
    end

    Im:SetCursorPos(18, 154)
    Im:BeginBox({
        Key = "infodiv", W = bw - 36, H = 1,
        Color = Config.Muted, Alpha = 0.3, NoHit = true,
    })
    Im:EndBox()

    local function infoRow(y, label, value, warn)
        Im:SetCursorPos(18, y)
        Im:Text(label, {
            W = 150, H = 18, Size = 10,
            Color = Config.Muted, Key = "iol_" .. label,
        })

        Im:SetCursorPos(bw - 18 - 290, y)
        Im:Text(value, {
            W = 290, H = 18, Size = 10, Font = "Bold",
            Color = warn and WarnColor or Config.Text,
            Align = Enum.TextXAlignment.Right,
            Key = "iov_" .. label,
        })
    end

    infoRow(166, "PLAYERS",
        srv.playing .. " / " .. srv.max
            .. (full and "   (full - you will queue)" or ""),
        full)

    infoRow(190, "PING",
        srv.ping and (srv.ping .. " ms") or "unknown",
        false)

    -- CLOSE sits on the left now; JOIN stays right as
    -- the primary action (COPY ID went away with the
    -- server id displays)
    Im:SetCursorPos(18, bh - 52)
    if Im:Button("CLOSE", {
        W = 110, H = 34, Key = "infoclose",
        Color = Config.TileIdle,
        BackgroundTransparency = 0.3,
        TextColor = Config.Muted,
        Font = "Bold", Size = 11, Radius = 10,
    }) then
        ServerInfoId = nil
    end

    Im:SetCursorPos(bw - 18 - 150, bh - 52)
    if Im:Button(full and "JOIN QUEUE" or "JOIN SERVER", {
        W = 150, H = 34, Key = "infojoin",
        Color = Config.Purple,
        TextColor = Color3.fromRGB(250, 247, 255),
        Font = "Bold", Size = 11, Radius = 10,
    }) then
        ServerInfoId = nil

        local ok = pcall(function()
            game:GetService("TeleportService")
                :TeleportToPlaceInstance(
                    game.PlaceId, srv.id,
                    Players.LocalPlayer)
        end)

        Notify(ok and (full
            and "Server is full - entering queue..."
            or "Joining server...")
            or "Join failed.")
    end

    Im:EndBox()
    Im:End()
end

----------------------------------------
-- WINDOW FX (falling stars)
----------------------------------------

-- A slow starfield inside the window chrome: classic
-- 5-point stars (the white star_sprite.png embedded as
-- base64 below, decoded -> writefile -> getcustomasset at
-- startup, same pipeline as the logo) drifting down and
-- twinkling, drawn into a single Z0 frame parented to Main.
-- Z0 puts it under the header, the rail and every card on
-- every tab, and parenting to Main (not Content) means it
-- never scrolls with the page. If the sprite isn't ready
-- yet the star falls back to a small dot so the layer is
-- never blank.
local FXStars = nil
local FXTime = 0
local FXPrev = nil

local StarURL = ""

-- classic 5-point star, 96x96 white-on-transparent (771B)
-- + soft radial halo: only the loader below reads them, so
-- they are scoped here to keep the main chunk under
-- Luau's 200-locals-per-function register cap
do
local STAR_B64 = "iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAACyklEQVR42u1cW5GEMBBcCZGABCSsBCQgAQk4QEIkIAEJkYAEJOSKO6p2t47U8kgmM5Puqnwf153JdGdy93gAACAU3vt6XWAinwB2XWAinwDLusBEHvJb/0ILRugFGN8EGMEILfmV/48KzNAJ0O0I0IEZOgHmHQFmMEPn/UNAJiDy/iEgExB5/xCQCQi9fwjIBETePwRkgkTkG38cBozReP8QkAkSCOBOCODAGJ33RyYgEGC4IMAA5mi8PzJBYvIbfx0NGKTx/sgEDLw/MkFm749MkNn7IxMw8P7IBJm9PzJBZu+PTMDA+yMTZPb+yAQMvD8ywRuh6yOq585aPX6/s1xCAVzgZ3aBb6xy2b9vJE07KyVx3OACHHwTtz56BJREJqVo5kwlWHAWDfbqcdSCu9toY/SEBTyeD3/RrkDQFxKf9+gLDM579AUG5/3JvjCD79ffJpBfeW99YQL3vxyYnFcNQ8HkD1zue9rCrOriuT2DL6gv0J/36AtMzvvC+4KsubKivsDvvC+oL/A970/2hVEg+aPXNML0f9MhKeg1PzdZmJ/3up+vbH2B49W286U8YWRqU8t5vsi1Akp6J8QVVQkCcB7otCUIwHmsaUsQgLUNLcGCcketWQAJabjXLICEWcGklXzj5cBoFKARJECjUQArSACrUQBJg5lZG/mprh/GhMOeSpMAXWRyPu7tE80ZOk0CjJF3vSEYfY6aBCCbVsWsBi3kP6kH5BGr4Vn69OvWjDZCNQwaBHAUuz5RNTjp5FfUuz5BNVSSBTg7/bIp72G2ajibyFvJAhz9ZWfKhrcZg6PJ3EoW4EjJDzluH7dqOGIQFqnk15x2/c1qqCUK0HPb9TeqoZcowMR111+ohkka+Yb7rr9QDUaSAI2UXX+iGhpJH28l7fqD1WAlffik4iLrsxomUTvnoQwe/4UdAAAAAAAAAAAAACLgB9+gqBEFSZokAAAAAElFTkSuQmCC"

-- soft radial halo (96x96 white falloff, tinted purple via
-- ImageColor3 at draw time)
local GLOW_B64 = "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"

task.spawn(function()
    pcall(function()
        local function Load(b64, fname)
            local bytes = Base64Decode(b64)
            if type(bytes) ~= "string" or #bytes < 100 then
                return ""
            end

            pcall(writefile, fname, bytes)

            local fn = getcustomasset
            if type(fn) ~= "function" then fn = get_custom_asset end
            if type(fn) ~= "function" then fn = getsynasset end
            if type(fn) ~= "function" then return "" end

            local ok, url = pcall(fn, fname)
            if ok and type(url) == "string" and url ~= "" then
                return url
            end
            return ""
        end

        StarURL = Load(STAR_B64, "nebula_star.png")
        GlowURL = Load(GLOW_B64, "nebula_glow.png")
    end)
end)
end

local function DrawWindowFX(win)
    if not (IsOpen or Animating) then
        return
    end

    local now = os.clock()
    local dt = FXPrev and math.min(now - FXPrev, 0.05)
        or 0.016
    FXPrev = now
    FXTime = FXTime + dt

    Im:PushScope(win.Main, 0, 0)

    -- CUSTOM BACKGROUND IMAGE: the user's picture sits
    -- between the window fill and the aurora -- same Z as
    -- the fx layer but created FIRST, so the glow drifts
    -- over the photo while the cards (Z 1) still sit on
    -- top. Both layers are drawn every frame even with no
    -- picture, so their creation order (and therefore the
    -- z-order) never depends on WHEN a picture was loaded.
    -- The scrim is a fixed dark veil so menu text keeps its
    -- contrast over any photo. Crop fills 790x490 without
    -- stretching a square picture.
    local BG = SettingsState.BG
    local hasBg = BG.Asset ~= ""

    Im:SetCursorPos(0, 0)
    local bgi = Im:Image(hasBg and BG.Asset or "", {
        W = 790, H = 490, Key = "bgimg", Z = 0,
        ScaleType = Enum.ScaleType.Crop,
    })
    if bgi then
        bgi.ImageColor3 = Color3.new(1, 1, 1)
    end

    Im:SetCursorPos(0, 0)
    Im:BeginBox({
        Key = "bgscrim", W = 790, H = 490,
        Color = Color3.new(0, 0, 0),
        Alpha = hasBg and 0.55 or 1,
        Radius = 0, NoHit = true, Z = 0,
    })
    Im:EndBox()

    Im:BeginBox({
        Key = "fxlayer", W = 790, H = 490,
        Color = Config.Background, Alpha = 1,
        Radius = 24, Clips = true, Z = 0, NoHit = true,
    })

    -- AURORA BAND: a wide, soft-edged diagonal light wash.
    -- Built from the radial glow sprite stretched into a
    -- long ellipse -- soft in EVERY direction. (A single
    -- UIGradient only fades along one axis, which left
    -- hard diagonal edges cut across the menu.) Two bands
    -- at different speed/angle/width cross each other as
    -- they slide left -> right and out.
    local function DrawBand(i, speed, w, h, rot, bob,
        color, alpha, phase)

        if GlowURL == "" then return end

        -- span = just enough travel to fully clear both
        -- edges; phase staggers the bands so while one is
        -- in its faint-tip stretch the other is crossing
        -- the middle (no empty-screen lull)
        local span = 790 + w
        local bx = ((FXTime * speed + phase) % span)
            - w / 2
        local by = 245 + math.sin(FXTime * 0.5 + i * 2)
            * bob

        Im:SetCursorPos(bx, by)
        local band = Im:Image(GlowURL, {
            W = w, H = h, Key = "fxband" .. i,
            ScaleType = Enum.ScaleType.Stretch,
            NoHit = true,
        })

        if band then
            -- pivot on center so it spins in place
            band.AnchorPoint = Vector2.new(0.5, 0.5)
            band.Position = UDim2.fromOffset(bx, by)
            band.Rotation = rot
            band.ImageColor3 = color
            band.ImageTransparency = T(alpha)
        end
    end

    -- main wash: fat, slow, magenta. Fast enough that the
    -- off-screen stretch between passes is only ~2s, and
    -- the second band is phased to be mid-screen during it
    DrawBand(1, 150, 1500, 520, -30, 30,
        Color3.fromRGB(235, 60, 255), 0.58, 0)

    -- secondary: thinner, faster, cooler purple, crossing
    -- the main one at a slightly different angle
    DrawBand(2, 215, 1250, 340, -22, 44,
        Color3.fromRGB(175, 95, 255), 0.66, 1150)

    -- the starfield builds once, then only falls
    if not FXStars then
        FXStars = {}
        for i = 1, 14 do
            FXStars[i] = {
                x = math.random() * 770,
                y = math.random() * 490,
                vy = 8 + math.random() * 16,
                size = 9 + math.random() * 8,
                phase = math.random() * 6.283,
                tw = 1.0 + math.random() * 1.6,
                spin = (math.random() < 0.5 and -1 or 1)
                    * (6 + math.random() * 14),
            }
        end
    end

    for i = 1, #FXStars do
        local s = FXStars[i]
        s.y = s.y + s.vy * dt

        -- wrap: drift back in through the top at a fresh x
        if s.y > 498 then
            s.y = -14
            s.x = math.random() * 770
        end

        -- twinkle between 30% and 85% visible
        local glow = 0.30 + 0.55 * (0.5 + 0.5 * math.sin(
            FXTime * s.tw + s.phase))

        local S = math.floor(s.size)

        -- halo first (behind): a soft radial sprite ~2.6x
        -- the star, tinted purple, breathing with the same
        -- twinkle but one step dimmer so the star stays crisp
        if GlowURL ~= "" then
            local G = math.floor(S * 2.6)

            Im:SetCursorPos(s.x - (G - S) / 2,
                s.y - (G - S) / 2)
            local halo = Im:Image(GlowURL, {
                W = G, H = G, Key = "fxglow" .. i,
                Color = Config.GlowPurple, NoHit = true,
            })

            if halo then
                halo.ImageTransparency =
                    T(math.min(0.92, 1 - glow * 0.6))
            end
        end

        if StarURL ~= "" then
            -- the sprite IS the star: plain image, twinkle
            -- via ImageTransparency
            Im:SetCursorPos(s.x, s.y)
            local img = Im:Image(StarURL, {
                W = S, H = S, Key = "fxstar" .. i,
                NoHit = true,
            })

            if img then
                img.ImageTransparency = T(1 - glow)
                img.Rotation = FXTime * s.spin
            end
        else
            -- sprite not ready: a small dot so stars still
            -- fall (fades with the same twinkle)
            Im:SetCursorPos(s.x, s.y)
            Im:BeginBox({
                Key = "fxstardot" .. i, W = S, H = S,
                Radius = S, Color = Config.LightPurple,
                Alpha = 1 - glow, NoHit = true,
            })
            Im:EndBox()
        end
    end

    Im:EndBox()
    Im:PopScope()
end

do
----------------------------------------
-- SAME-SCRIPT NAMEPLATES (HTTP relay)
----------------------------------------
-- Roblox lets NOTHING leave this client (attributes,
-- instances, properties all stop at this machine), so
-- copies of this script find each other through a tiny
-- Cloudflare Worker instead of chat: every copy GETs
-- /reg with its server id + user id + its two custom
-- names on a loop, then polls /roster for everyone else
-- registered in this server and /names for the names
-- those copies chose. Everyone on the roster gets a
-- Nebula plate.
--
-- This costs ZERO chat messages of any kind, sees a new
-- copy within ~5s of it loading, and drops its plate
-- ~60-80s after its script stops (heartbeat expires).
--
-- The URL is injected by assemble.ps1 from relay_url.txt;
-- empty/unreplaced = the relay stays dormant and nothing
-- is ever sent anywhere.

local SameScript = {}   -- userId -> true
local NamePlates = {}   -- Player -> BillboardGui
local PlateWired = {}   -- Player -> true
local PlateFX = {}      -- Player -> {bb, born, fade[], w1, w2}

local RELAY_URL = "https://nebula-relay.chiffonjewel.workers.dev"
local RelaySid = ""      -- game.JobId: the server we're on
local RosterMiss = {}    -- userId -> quiet beats seen

-- ROBLOX'S OWN OVERHEAD LABEL: the default white name +
-- health bar above every head is studs-based, so it is the
-- ONLY thing next to our plate that grows and slides when
-- the camera zooms (the plate itself is locked pixels and
-- never moves). Hide it for EVERY character -- plated or
-- not -- so nothing but the plate remains above a head.
-- The original DisplayDistanceType is recorded per-Humanoid
-- the first time we change it, so self-destruct restores
-- the game's own display settings exactly.
-- GLOBAL on purpose: part1's top-level local budget is full.
if not NebulaNameHide then
    NebulaNameHide = { orig = {} }
end

-- self destruct hook: DoSelfDestruct (defined earlier, so it
-- cannot see these tables directly) calls this. Destroys
-- every plate on every character and forgets all script-user
-- state, so the script leaves no trace on anyone.
PlateTeardown = function()
    for _, bb in pairs(NamePlates) do
        pcall(function() bb:Destroy() end)
    end
    table.clear(NamePlates)
    table.clear(PlateFX)
    table.clear(PlateWired)
    table.clear(SameScript)
    table.clear(RosterMiss)
    table.clear(SettingsState.NPRoster)

    -- sweep EVERY character for stray NebulaTag billboards:
    -- leftovers from earlier executions live outside our
    -- tables and would otherwise survive the destruct.
    for _, plr in ipairs(Players:GetPlayers()) do
        local char = plr.Character
        if char then
            for _, d in ipairs(char:GetDescendants()) do
                if d.Name == "NebulaTag" then
                    pcall(function() d:Destroy() end)
                end
            end
        end
    end

    -- put every overhead name/health label we hid back to
    -- the value the game had before we touched it, so the
    -- destruct leaves the client looking untouched. The
    -- table is cleared afterwards: a later run records
    -- fresh originals instead of trusting stale ones.
    local state = NebulaNameHide
    if state then
        for hum, dist in pairs(state.orig) do
            pcall(function() hum.DisplayDistanceType = dist end)
        end
        table.clear(state.orig)
    end
end

local function RelayLog(line)
    if Destroyed then return end
    pcall(writefile, "nebula_relay_diag.txt",
        "relay: " .. tostring(line))
end

-- one GET through the shared executor-compat HTTP helper
-- from part1: it tries request / http_request / syn.request
-- / HttpGet / HttpService, so Madium, Real and Potassium
-- each hit their native api on the first try. Never raises.
local function RelayGet(path)
    if RELAY_URL == "" then return nil end
    return HTTP(RELAY_URL .. path)
end

local function RelayRoster()
    local body = RelayGet("/roster?s=" .. RelaySid)
    if not body then return nil end

    -- a Cloudflare error page or a 404 body simply fails
    -- to decode and reads as "no data this beat"
    local ok, ids = pcall(function()
        return game:GetService("HttpService")
            :JSONDecode(body)
    end)
    if not ok or type(ids) ~= "table" then return nil end
    return ids
end

-- percent-encode the custom name for the query string; the
-- worker reads it back with URLSearchParams, which decodes
-- it again. Never raises: a failed encode sends an empty
-- name instead of killing the register beat.
local function RelayEncode(s)
    local ok, enc = pcall(function()
        return game:GetService("HttpService"):UrlEncode(s)
    end)
    if ok and type(enc) == "string" then return enc end
    return ""
end

-- custom names ride a SECOND, additive endpoint: an old
-- worker answers 404, the JSON decode fails, and we read
-- "no names this beat" -- the plates keep their real
-- display names. Old clients never call /names at all, so
-- the roster shape never changes either way. The values
-- are { d = display, u = main } objects; a plain string
-- is tolerated as the single-name shape older copies send.
local function RelayNames()
    local body = RelayGet("/names?s=" .. RelaySid)
    if not body then return nil end

    local ok, map = pcall(function()
        return game:GetService("HttpService")
            :JSONDecode(body)
    end)
    if not ok or type(map) ~= "table" then return nil end
    return map
end

-- their heartbeat expired (script closed or reloaded) or
-- they left: take the plate down and forget them. The
-- respawn wiring stays, so if their script comes back the
-- next roster beat repaints immediately.
local function DropScriptUser(uid)
    SameScript[uid] = nil
    RosterMiss[uid] = nil
    SettingsState.NPRoster[uid] = nil

    local plr = Players:GetPlayerByUserId(uid)
    if plr then
        local old = NamePlates[plr]
        if old then
            pcall(function() old:Destroy() end)
        end
        NamePlates[plr] = nil
        PlateFX[plr] = nil
    end
end

-- every plate lifecycle step lands in nebula_plate_diag.txt
-- so a silently-swallowed pcall can never hide the truth:
-- "bail:*" = gave up early, "PaintPlate ERROR" = threw,
-- "painted" = built (the heartbeat then overwrites it with
-- the actual rendered pixel size).
local function PlateLog(msg)
    if Destroyed then return end
    pcall(writefile, "nebula_plate_diag.txt", msg)
end

local function PaintPlate(plr, char)
    if Destroyed then return end
    if not SameScript[plr.UserId] or not char then
        PlateLog("bail: not same-script or no char")
        return
    end

    local old = NamePlates[plr]
    if old then
        pcall(function() old:Destroy() end)
        NamePlates[plr] = nil
    end
    PlateFX[plr] = nil

    local head = char:WaitForChild("Head", 8)
    if not head or not char.Parent then
        PlateLog("bail: no head within 8s (char="
            .. tostring(char and char.Name) .. ")")
        return
    end
    if not SameScript[plr.UserId] then
        PlateLog("bail: same-script flag cleared during head wait")
        return
    end

    -- take down ANY Nebula plate already on this head --
    -- including leftovers from an earlier execution of
    -- this script. Each run has its own tables and cannot
    -- see another run's plates; that is exactly how a
    -- plate could survive a self-destruct and stack.
    for _, kid in ipairs(head:GetChildren()) do
        if kid.Name == "NebulaTag" then
            pcall(function() kid:Destroy() end)
        end
    end

    local fx = { born = os.clock(), fade = {} }

    -- every transparency that starts fully hidden and eases
    -- to its resting value when the plate spawns; base can be
    -- a number or function(t) for breathing values
    local function Fade(obj, prop, base)
        fx.fade[#fx.fade + 1] = { obj, prop, base }
    end

    -- SIZING RULE: everything below is authored in OFFSET
    -- (pixels) at the base size -- a 256x58 plate inside a
    -- 256x336 box. On a BillboardGui the scale components of
    -- Size mean STUDS (world size, which changes on screen
    -- with zoom), so scale is never used for layout here.
    -- The Heartbeat multiplies EVERY recorded value by one
    -- zoom factor k each frame (ZOOM FIT below), so the plate
    -- shrinks and grows with the camera instead of ballooning
    -- against a character that is getting smaller.
    --
    -- GAP RULE: a BillboardGui canvas is CENTERED on its
    -- adornee, so the visible plate lives in the TOP of a
    -- taller box and the gap above the head is plain pixels
    -- inside that box. StudsOffset (world studs) is what
    -- made the plate slide up/down when zooming -- 1.5 studs
    -- renders as ~145px close up and ~26px far away. It is
    -- now permanently zero: the WHOLE box scales with
    -- PS * k (256 * PS * k x 336 * PS * k, PS = 6/7), so
    -- the gap above the head is 110 * PS * k pixels -- a
    -- constant world height -- and the plate scales WITH
    -- the head instead of sliding around on the screen
    -- (ZOOM FIT below).
    local bb = Instance.new("BillboardGui")
    bb.Name = "NebulaTag"
    bb.Size = UDim2.fromOffset(256, 336) -- canvas box
    bb.StudsOffset = Vector3.new(0, 0, 0)  -- locked: zero studs
    bb.AlwaysOnTop = true          -- never hidden behind walls
    bb.LightInfluence = 0          -- colors stay vivid anywhere
    bb.ClipsDescendants = false    -- let the halo bloom outward
    bb.ResetOnSpawn = false
    bb.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    bb.Adornee = head
    bb.Parent = head

    -- everything renders inside this wrapper as ONE tree.
    -- LOCKED: no UIScale is ever created or driven here and
    -- there is no setting for plate size -- the whole plate
    -- moves by the single per-frame factor k, so it always
    -- looks the same size NEXT TO THE HEAD: zoom out and it
    -- shrinks with the world, zoom in and it grows.
    -- The wrapper sits at the TOP of the box: the box
    -- center IS the head center and the box scales with
    -- PS * k (336 * PS * k), so the plate's bottom edge
    -- stays a fixed 110 * PS * k pixels -- a constant
    -- world height -- above the head at every zoom. It
    -- scales WITH the head and looks welded in place over
    -- it: same distance over your head whether you zoom
    -- in or out, never bouncing or floating away.
    local wrap = Instance.new("Frame")
    wrap.Size = UDim2.fromOffset(256, 58)
    wrap.AnchorPoint = Vector2.new(0, 0)
    wrap.Position = UDim2.fromOffset(0, 0)
    wrap.BackgroundTransparency = 1
    wrap.BorderSizePixel = 0
    wrap.ClipsDescendants = false
    wrap.ZIndex = 0
    wrap.Parent = bb

    -- 1) dark glass fill
    local bg = Instance.new("Frame")
    bg.Size = UDim2.fromScale(1, 1)
    bg.BackgroundColor3 = Color3.fromRGB(9, 7, 15)
    bg.BackgroundTransparency = 0.05
    bg.BorderSizePixel = 0
    bg.ZIndex = 1
    bg.Parent = wrap
    Fade(bg, "BackgroundTransparency", 0.05)

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 12)
    corner.Parent = bg

    -- 2) AURORA: two soft glow sprites sweeping across,
    --    clipped to the rounded rect, behind the text
    local washClip = Instance.new("Frame")
    washClip.Size = UDim2.fromScale(1, 1)
    washClip.BackgroundTransparency = 1
    washClip.BorderSizePixel = 0
    washClip.ClipsDescendants = true
    washClip.ZIndex = 2
    washClip.Parent = wrap

    local wc = Instance.new("UICorner")
    wc.CornerRadius = UDim.new(0, 12)
    wc.Parent = washClip

    local w1, w2
    if GlowURL ~= "" then
        w1 = Instance.new("ImageLabel")
        w1.Size = UDim2.fromOffset(240, 150)
        w1.AnchorPoint = Vector2.new(0.5, 0.5)
        w1.BackgroundTransparency = 1
        w1.Image = GlowURL
        w1.ImageColor3 = Color3.fromRGB(235, 60, 255)
        w1.ImageTransparency = 0.55
        w1.ScaleType = Enum.ScaleType.Stretch
        w1.Rotation = -20
        w1.ZIndex = 1
        w1.Parent = washClip
        Fade(w1, "ImageTransparency", 0.55)

        w2 = Instance.new("ImageLabel")
        w2.Size = UDim2.fromOffset(190, 120)
        w2.AnchorPoint = Vector2.new(0.5, 0.5)
        w2.BackgroundTransparency = 1
        w2.Image = GlowURL
        w2.ImageColor3 = Color3.fromRGB(165, 95, 255)
        w2.ImageTransparency = 0.62
        w2.ScaleType = Enum.ScaleType.Stretch
        w2.Rotation = -14
        w2.ZIndex = 1
        w2.Parent = washClip
        Fade(w2, "ImageTransparency", 0.62)
    end
    fx.w1, fx.w2 = w1, w2

    -- 3) content layer (above the aurora so text stays crisp)
    local content = Instance.new("Frame")
    content.Size = UDim2.fromScale(1, 1)
    content.BackgroundTransparency = 1
    content.BorderSizePixel = 0
    content.ZIndex = 3
    content.Parent = wrap

    -- badge: gradient tile + white star, same family as the
    -- sidebar logo tile but richer
    local badge = Instance.new("Frame")
    badge.Size = UDim2.fromOffset(44, 44)
    badge.Position = UDim2.fromOffset(10, 7)
    badge.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    badge.BackgroundTransparency = 0.04
    badge.BorderSizePixel = 0
    badge.ZIndex = 1
    badge.Parent = content
    Fade(badge, "BackgroundTransparency", 0.04)

    local bc = Instance.new("UICorner")
    bc.CornerRadius = UDim.new(0, 13)
    bc.Parent = badge

    local grad = Instance.new("UIGradient")
    grad.Rotation = 45
    grad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(216, 142, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(142, 52, 255)),
    })
    grad.Parent = badge

    local bEdge = Instance.new("UIStroke")
    bEdge.Color = Color3.fromRGB(255, 255, 255)
    bEdge.Thickness = 1.5
    bEdge.Transparency = 0.72
    bEdge.Parent = badge
    Fade(bEdge, "Transparency", 0.72)

    local bGlow = Instance.new("UIStroke")
    bGlow.Color = Config.GlowPurple
    bGlow.Thickness = 3
    bGlow.Transparency = 0.7
    bGlow.Parent = badge
    Fade(bGlow, "Transparency", function(t)
        return 0.70 + math.sin(t * 2.1 + 1.3) * 0.12
    end)

    if StarURL ~= "" then
        local star = Instance.new("ImageLabel")
        star.Size = UDim2.fromOffset(30, 30)
        star.Position = UDim2.new(0.5, -15, 0.5, -15)
        star.BackgroundTransparency = 1
        star.Image = StarURL
        star.ImageColor3 = Color3.fromRGB(250, 247, 255)
        star.ZIndex = 1
        star.Parent = badge
        Fade(star, "ImageTransparency", 0)
    else
        local letter = Instance.new("TextLabel")
        letter.Size = UDim2.fromScale(1, 1)
        letter.BackgroundTransparency = 1
        letter.Font = FontOf("Bold")
        letter.Text = "N"
        letter.TextSize = 20
        letter.TextColor3 = Color3.fromRGB(250, 247, 255)
        letter.ZIndex = 1
        letter.Parent = badge
        Fade(letter, "TextTransparency", 0)
    end

    -- name: bold with a dark outline so it reads over any
    -- background the game throws at it
    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -74, 0, 21)
    title.Position = UDim2.fromOffset(64, 11)
    title.BackgroundTransparency = 1
    title.Font = FontOf("Bold")
    title.Text = string.upper(plr.DisplayName)
    title.TextSize = 16
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.TextTruncate = Enum.TextTruncate.AtEnd
    title.TextColor3 = Color3.fromRGB(250, 247, 255)
    title.ZIndex = 1
    title.Parent = content
    Fade(title, "TextTransparency", 0)

    local tStroke = Instance.new("UIStroke")
    tStroke.Color = Color3.fromRGB(4, 3, 8)
    tStroke.Thickness = 1.2
    tStroke.Transparency = 0.3
    -- Contextual = stroke on the TEXT (the dark outline
    -- that keeps the name readable). NOTE: the enum has
    -- only Contextual and Border -- there is no "Outline"
    -- member (a wrong name here threw and killed the whole
    -- PaintPlate mid-build once).
    tStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
    tStroke.Parent = title
    Fade(tStroke, "Transparency", 0.3)

    -- handle: fixed width so it can never collide with the
    -- tag on the right; truncates if too long
    local sub = Instance.new("TextLabel")
    sub.Size = UDim2.fromOffset(118, 14)
    sub.Position = UDim2.fromOffset(64, 35)
    sub.BackgroundTransparency = 1
    sub.Font = FontOf("Medium")
    sub.Text = "@" .. plr.Name
    sub.TextSize = 11
    sub.TextXAlignment = Enum.TextXAlignment.Left
    sub.TextTruncate = Enum.TextTruncate.AtEnd
    sub.TextColor3 = Config.Muted
    sub.ZIndex = 1
    sub.Parent = content
    Fade(sub, "TextTransparency", 0)

    -- (removed at the user's request: the NEBULA badge and
    -- the build stamp used to live here. The plate now ends
    -- at the handle -- no corner tag, no version text. The
    -- build is still printed to the console telemetry on
    -- every beat, and the menu's About card carries the
    -- version, so the stamp is no longer needed to prove
    -- which copy painted a plate.)

    -- 4) rim + halo on TOP so the aurora can never wash the
    --    border out; halo blooms outside the canvas
    local edge = Instance.new("Frame")
    edge.Size = UDim2.fromScale(1, 1)
    edge.BackgroundTransparency = 1
    edge.BorderSizePixel = 0
    edge.ZIndex = 4
    edge.Parent = wrap

    local ec = Instance.new("UICorner")
    ec.CornerRadius = UDim.new(0, 12)
    ec.Parent = edge

    local rim = Instance.new("UIStroke")
    rim.Color = Config.Purple
    rim.Thickness = 2
    rim.Transparency = 0.06
    rim.Parent = edge
    Fade(rim, "Transparency", 0.06)

    local halo = Instance.new("UIStroke")
    halo.Color = Config.GlowPurple
    halo.Thickness = 6
    halo.Transparency = 0.72
    halo.Parent = edge
    Fade(halo, "Transparency", function(t)
        return 0.72 + math.sin(t * 2.1) * 0.10
    end)

    -- NAMEPLATE SETTINGS: hand the live handles to the
    -- applier and push the current settings once now (the
    -- Heartbeat repeats it for this plate every frame
    -- afterwards, so menu changes land mid-session too).
    fx.title, fx.sub = title, sub
    fx.tStroke, fx.rim = tStroke, rim
    SettingsState.ApplyPlate(fx, plr)

    -- ZOOM FIT BASE: snapshot every piece of plate geometry
    -- at its authored size. The Heartbeat rewrites each one
    -- as base * k on EVERY frame -- absolute values, never
    -- accumulated -- which doubles as the hard geometry
    -- lock: nothing that writes a Size, Position, TextSize,
    -- corner radius or stroke thickness can leave the plate
    -- wrong for more than one frame, and box, gap, text,
    -- badge, glow and rim all scale together as ONE unit.
    local geo = { { o = wrap, sz = wrap.Size, px = wrap.Position } }
    for _, d in ipairs(wrap:GetDescendants()) do
        local e = { o = d }
        if d:IsA("GuiObject") then
            e.sz = d.Size
            e.px = d.Position
            if d:IsA("TextLabel") then
                e.ts = d.TextSize
            end
            geo[#geo + 1] = e
        elseif d:IsA("UICorner") then
            e.rd = d.CornerRadius
            geo[#geo + 1] = e
        elseif d:IsA("UIStroke") then
            e.th = d.Thickness
            geo[#geo + 1] = e
        end
    end
    fx.geo = geo

    fx.bb = bb
    fx.wrap = wrap
    fx.head = head
    fx.k = 1
    PlateFX[plr] = fx
    NamePlates[plr] = bb
    PlateLog("painted " .. plr.Name
        .. " head=" .. tostring(head.Name))
end

-- per-frame life for every plate: aurora sweep, breathing
-- halo/badge glow, and the spawn fade-in
Connect(RunService.Heartbeat, function()
    local t = os.clock()
    -- PLATE BASE SCALE: the authored 280x70 plate renders
    -- at 6/7 (240x60) -- a bit smaller -- by multiplying
    -- PS into every rewrite below (box, gap, text, badge,
    -- glow, sweep). The recorded geometry stays authored.
    local PS = 6 / 7

    -- HIDE ROBLOX'S OWN OVERHEAD LABEL (the white "name"
    -- text + health tag the engine draws above every head):
    -- it is studs-based, so it is the ONLY thing near the
    -- plate that grows and slides when the camera zooms --
    -- our plate is locked pixels and never moves. Re-assert
    -- EVERY frame: respawns and game scripts flip it back.
    -- First touch records the game's original value so the
    -- self-destruct can restore it exactly. Skipped once
    -- Destroyed, so the restore in PlateTeardown sticks.
    if not Destroyed and NebulaNameHide then
        local none = Enum.HumanoidDisplayDistanceType.None
        for _, plr in ipairs(Players:GetPlayers()) do
            local char = plr.Character
            local hum = char
                and char:FindFirstChildOfClass("Humanoid")
            if hum and hum.DisplayDistanceType ~= none then
                if NebulaNameHide.orig[hum] == nil then
                    NebulaNameHide.orig[hum] =
                        hum.DisplayDistanceType
                end
                hum.DisplayDistanceType = none
            end
        end
    end

    -- ZOOM FIT + UNIFORM SCALE + HARD GEOMETRY LOCK: one
    -- factor k per plate, k = 12 studs (reference zoom) /
    -- camera distance, clamped to [0.25, 2]. At the
    -- reference distance the plate renders at its base
    -- size times PS (6/7): 219x50 out of the authored
    -- 256x58 -- snug, still pixel-exact. Zoom OUT
    -- and every pixel value -- plate, text, corners,
    -- strokes, glow -- multiplies down by the same
    -- PS * k, so the plate keeps looking the same size
    -- NEXT TO THE HEAD instead of ballooning while the
    -- character shrinks.
    --
    -- UNIFORM SCALE (the whole box): bb is 256 * PS * k x
    -- 336 * PS * k, so the gap above the head scales too
    -- -- 110 * PS * k pixels, a constant WORLD height
    -- over the head, as if the plate were welded on.
    -- Nothing is ever
    -- shifted in screen space: zoom out and the plate
    -- shrinks down onto the head along with the character,
    -- zoom in and it grows up with it. At every zoom its
    -- position relative to your head is IDENTICAL, so it
    -- always stays over your head -- it can never float
    -- away, bounce, or detach in either direction.
    --
    -- Every size value is rewritten from its recorded base
    -- each frame (absolute, never accumulated), so game code
    -- or another execution can never leave a plate at the
    -- wrong geometry for more than one frame.
    local ZREF, KMIN, KMAX = 12, 0.25, 2
    for _, fx in pairs(PlateFX) do
        local bb = fx.bb
        if bb.Parent then
            local k = 1
            local cam = workspace.CurrentCamera
            local h = fx.head
            if cam and h and h.Parent then
                local d = cam.CFrame.Position - h.Position
                d = d.Magnitude
                if d < 0.5 then d = 0.5 end
                k = ZREF / d
                if k < KMIN then k = KMIN end
                if k > KMAX then k = KMAX end
            end
            fx.k = k
            -- UNIFORM: plate 58 * PS * k tall, gap
            -- 110 * PS * k above the head -- both track k,
            -- so the plate's position relative to the head
            -- never changes; PS is the base-size shrink.
            bb.Size = UDim2.fromOffset(
                256 * PS * k, 336 * PS * k)
            if bb.StudsOffset ~= Vector3.zero then
                bb.StudsOffset = Vector3.zero
            end
            local geo = fx.geo
            if geo then
                for i = 1, #geo do
                    local e = geo[i]
                    local o = e.o
                    if o.Parent then
                        if e.sz then
                            o.Size = UDim2.new(
                                e.sz.X.Scale,
                                e.sz.X.Offset * PS * k,
                                e.sz.Y.Scale,
                                e.sz.Y.Offset * PS * k)
                            o.Position = UDim2.new(
                                e.px.X.Scale,
                                e.px.X.Offset * PS * k,
                                e.px.Y.Scale,
                                e.px.Y.Offset * PS * k)
                        end
                        if e.ts then
                            o.TextSize =
                                math.max(1, e.ts * PS * k)
                        end
                        if e.rd then
                            o.CornerRadius = UDim.new(
                                e.rd.Scale,
                                e.rd.Offset * PS * k)
                        end
                        if e.th then
                            o.Thickness =
                                math.max(1, e.th * PS * k)
                        end
                    end
                end
            end
        end
    end

    -- STACK GUARD: an older execution still alive in this
    -- server paints its own plates, and the oldest builds
    -- literally scale with camera zoom. Sweep every head for
    -- NebulaTag billboards that are NOT ours and destroy
    -- them, so the only plate that can ever render is the
    -- locked one. Throttled to once a second (a global holds
    -- the next-due time: the top-level local budget is full).
    NebulaSweepAt = NebulaSweepAt or 0
    if t >= NebulaSweepAt then
        NebulaSweepAt = t + 1
        for _, plr in ipairs(Players:GetPlayers()) do
            local char = plr.Character
            if char then
                for _, d in ipairs(char:GetDescendants()) do
                    if d:IsA("BillboardGui")
                        and d.Name == "NebulaTag"
                        and NamePlates[plr] ~= d then
                        pcall(function() d:Destroy() end)
                    end
                end
            end
        end
    end

    for plr, fx in pairs(PlateFX) do
        if not fx.bb.Parent then
            local dline = "dropped build=" .. BuildTag
                .. " age=" .. math.floor(t - fx.born)
                .. "s name=" .. plr.Name
                .. " (painted over or respawn)"
            PlateLog(dline)
            print("[nebula-plate] " .. dline)
            PlateFX[plr] = nil
        else
            local k = math.clamp((t - fx.born) / 0.32, 0, 1)
            k = 1 - (1 - k) ^ 3

            for i = 1, #fx.fade do
                local e = fx.fade[i]
                local base = e[3]
                if type(base) == "function" then
                    base = base(t)
                end
                e[1][e[2]] = base + (1 - base) * (1 - k)
            end

            -- NAMEPLATE SETTINGS: push the current name mode
            -- and the four colours onto the plate every frame,
            -- so picking something in Nameplate Settings shows
            -- up on every live plate at once -- no repaint,
            -- no rejoin.
            SettingsState.ApplyPlate(fx, plr)

            -- ONE-SHOT GROUND TRUTH: printed BEFORE the
            -- close-hide toggle below so box= always shows
            -- the real rendered size. A disabled BillboardGui
            -- reports AbsoluteSize 0, 0 -- that is exactly
            -- what box=0, 0 meant on forever6 (born already
            -- hidden, camera < 1.5 studs). plate= and box=
            -- scale with PS * k now: 219, 50 and 219, 288
            -- at the reference zoom, smaller when zoomed
            -- out, larger when zoomed in -- that IS the
            -- zoom fit working.
            if not fx.logged then
                fx.logged = true
                -- scale-node audit: count UIScale instances
                -- inside THIS plate. Must print 0 -- any
                -- other number means something is scaling it.
                local sc = 0
                for _, d in ipairs(fx.bb:GetDescendants()) do
                    if d:IsA("UIScale") then
                        sc = sc + 1
                    end
                end
                local line = "plate="
                    .. tostring(fx.wrap.AbsoluteSize)
                    .. " box=" .. tostring(fx.bb.AbsoluteSize)
                    .. " scales=" .. sc
                    .. " mode=zoomfit build=" .. BuildTag
                    .. " name=" .. plr.Name
                PlateLog(line)
                print("[nebula-plate] " .. line)
            end

            -- CLOSE HIDE: the plate switches off ONLY at
            -- the closest zoom -- camera inside 1.5 studs
            -- of the head, which is exactly what the
            -- console prints as dist=1 (or dist=0). At
            -- every other distance it stays on: zoom out
            -- to 2, 4, 8 studs and the plate never hides,
            -- so walking up to someone keeps their plate.
            -- The 1.5 cutoff matches the telemetry
            -- rounding (floor(mag + 0.5)), so vis=off and
            -- the eye agree -- off only while dist reads 1.
            local cam = workspace.CurrentCamera
            local h = fx.head
            local near = false
            if cam and h and h.Parent then
                local d = cam.CFrame.Position - h.Position
                near = d.Magnitude < 1.5
            end
            local vis = not near
            if fx.bb.Enabled ~= vis then
                fx.bb.Enabled = vis
            end

            -- plate watch: re-state which build's plate is
            -- alive every 15s, with its visible state, so a
            -- pasted console block shows both the build AND
            -- whether close-hide had it off at the time.
            -- If a stale copy paints over ours, the console
            -- shows both builds plus the age reset that
            -- proves the takeover.
            if not fx.wnext then
                fx.wnext = t + 15
            elseif t >= fx.wnext then
                fx.wnext = t + 15
                -- MEASURED size + camera distance on every
                -- beat: if the console says size=219, 50
                -- (or a clean PS * k variant of it) while
                -- the eye sees something else, the plate
                -- being watched is NOT ours -- an old copy
                -- is painting over it.
                local c = workspace.CurrentCamera
                local hd = fx.head
                local dist = -1
                if c and hd and hd.Parent then
                    dist = math.floor(
                        (c.CFrame.Position - hd.Position).Magnitude
                        + 0.5)
                end
                local line = "alive build=" .. BuildTag
                    .. " age=" .. math.floor(t - fx.born)
                    .. "s vis=" .. (fx.bb.Enabled and "on" or "off")
                    .. " size=" .. tostring(fx.wrap.AbsoluteSize)
                    .. " dist=" .. dist
                    .. " k=" .. string.format("%.2f", fx.k or 1)
                    .. " lvl=" .. string.format("%.0f", fx.dy or 0)
                    .. " name=" .. plr.Name
                PlateLog(line)
                print("[nebula-plate] " .. line)
            end

            if fx.w1 then
                local x = ((t * 95) % 520) - 120
                local zk = (fx.k or 1) * PS
                fx.w1.Position = UDim2.fromOffset(x * zk,
                    (29 + math.sin(t * 0.8) * 5) * zk)
            end

            if fx.w2 then
                local x = ((t * 140 + 300) % 470) - 95
                local zk = (fx.k or 1) * PS
                fx.w2.Position = UDim2.fromOffset(x * zk,
                    (29 + math.cos(t * 1.1) * 6) * zk)
            end
        end
    end
end)

local function EnsurePlate(plr)
    if Destroyed then return end
    if not SameScript[plr.UserId] then return end

    if not PlateWired[plr] then
        PlateWired[plr] = true

        plr.CharacterAdded:Connect(function(char)
            task.wait(0.6) -- let the head spawn
            local ok, err = pcall(PaintPlate, plr, char)
            if not ok then
                PlateLog("PaintPlate ERROR: " .. tostring(err))
            end
        end)

        plr.CharacterRemoving:Connect(function()
            local old = NamePlates[plr]
            if old then
                pcall(function() old:Destroy() end)
                NamePlates[plr] = nil
            end
        end)
    end

    if plr.Character then
        task.spawn(function()
            local ok, err = pcall(PaintPlate, plr,
                plr.Character)
            if not ok then
                PlateLog("PaintPlate ERROR: " .. tostring(err))
            end
        end)
    end
end

local function NoteSameScript(userId)
    if type(userId) ~= "number" or userId <= 0 then return end
    if userId == Players.LocalPlayer.UserId then return end

    SameScript[userId] = true

    local plr = Players:GetPlayerByUserId(userId)
    if plr then
        EnsurePlate(plr)
    end
end

Players.PlayerRemoving:Connect(function(plr)
    local old = NamePlates[plr]
    if old then
        pcall(function() old:Destroy() end)
    end
    NamePlates[plr] = nil
    PlateFX[plr] = nil
    PlateWired[plr] = nil
    SameScript[plr.UserId] = nil
end)

task.spawn(function()
    -- we obviously run the same script as ourselves
    SameScript[Players.LocalPlayer.UserId] = true
    EnsurePlate(Players.LocalPlayer)

    Players.PlayerAdded:Connect(function(plr)
        task.wait(2)
        if SameScript[plr.UserId] then
            EnsurePlate(plr)
        end
    end)

    -- let the game settle before the first register
    task.wait(2.5)

    if RELAY_URL == ""
        or RELAY_URL:find("@@", 1, true) then
        RelayLog("dormant: relay_url.txt is empty")
        return
    end

    RelaySid = tostring(game.JobId or "")
    if #RelaySid < 8 then
        RelayLog("off: no JobId in this place")
        return
    end

    RelayLog("start sid=" .. RelaySid)

    local me = Players.LocalPlayer.UserId
    local n = 0
    local seen = false
    local fails = 0

    while true do
        -- self destruct: stop registering and stop roster
        -- beats so nothing can ever repaint a plate again
        if Destroyed then break end
        n = n + 1

        -- register every 20s; the worker keeps entries for
        -- 50s, so a closed copy falls out of every roster
        -- on its own within ~60-80s. A name change sets
        -- NameDirty and skips the wait, so other clients
        -- see the new names within one beat.
        local dirty = SettingsState.NP.NameDirty
        if n == 1 or n % 4 == 0 or dirty then
            SettingsState.NP.NameDirty = false

            local path = "/reg?s=" .. RelaySid .. "&u=" .. me
            local cfgN = SettingsState.NP
            if cfgN.CustomD ~= "" then
                path = path .. "&dn="
                    .. RelayEncode(cfgN.CustomD)
            end
            if cfgN.CustomU ~= "" then
                path = path .. "&un="
                    .. RelayEncode(cfgN.CustomU)
            end

            task.spawn(function()
                RelayGet(path)
            end)
        end

        local ids = RelayRoster()

        if type(ids) == "table" then
            if not seen then
                seen = true
                RelayLog("roster ok: " .. #ids .. " users")
            end

            -- TWO CUSTOM NAMES: wholesale replace from the
            -- last successful /names beat -- a name gone
            -- from the map means their script stopped
            -- sending one and that line reverts to the
            -- real Roblox name. A plain string value is the
            -- single-name shape an older copy sends, so
            -- mixed builds still show each other's names.
            local names = RelayNames()
            if names then
                local nr = SettingsState.NPRoster
                for uid in pairs(nr) do
                    nr[uid] = nil
                end
                for k, v in pairs(names) do
                    local id = tonumber(k)
                    if id then
                        local d, u = "", ""
                        if type(v) == "string" then
                            d = v
                        elseif type(v) == "table" then
                            d = type(v.d) == "string"
                                and v.d or ""
                            u = type(v.u) == "string"
                                and v.u or ""
                        end
                        d = string.sub(d, 1, 20)
                        u = string.sub(u, 1, 20)
                        if d ~= "" or u ~= "" then
                            nr[id] = { d = d, u = u }
                        end
                    end
                end
            end

            local present = {}

            for i = 1, #ids do
                local id = tonumber(ids[i])
                if id and id ~= me then
                    present[id] = true
                    RosterMiss[id] = 0

                    local plr = Players:GetPlayerByUserId(id)
                    if plr then
                        if not SameScript[id] then
                            NoteSameScript(id)
                        elseif not NamePlates[plr]
                            and plr.Character then
                            -- plate vanished (the head wait
                            -- timed out); repaint next beat
                            EnsurePlate(plr)
                        end
                    end
                end
            end

            -- two quiet beats and the plate comes down:
            -- their script stopped, or they left the game
            for uid in pairs(SameScript) do
                if uid ~= me and not present[uid] then
                    local m = (RosterMiss[uid] or 0) + 1
                    if m >= 2 then
                        DropScriptUser(uid)
                    else
                        RosterMiss[uid] = m
                    end
                end
            end
        else
            -- a minute of silence means the HTTP layer is
            -- broken here, not that the server is empty
            fails = fails + 1
            if fails == 12 then
                RelayLog("no roster after 60s via "
                    .. tostring(HTTPMode))
            end
        end

        task.wait(5)
    end
end)
end

----------------------------------------
-- ONE FRAME OF THE WHOLE INTERFACE
----------------------------------------

local function DrawFrame()
    Im:NewFrame()

    DrawLauncher()

    Im:Begin("Nebula", {
        Visible = IsOpen or Animating,
        ZIndex = 2,
        Radius = 24,
        HeaderH = 57,
        SidebarW = 66,
        -- 57 header + 23 footer + 5 slack = the original's
        -- 85px floor gap. Im:Begin derives the single Content
        -- size from this; do NOT write Content.Size here --
        -- a second, different height every frame flapped the
        -- viewport and killed canvas scrolling.
        BottomPad = 28,
        PadX = 19,
        PadY = 19,
    })

    local win = Im:Window()

    DrawWindowFX(win)

    DrawChrome(win)

    Im:PushScope(win.Content, 19, 19)
    local page = Pages[CurrentPage]
    if page then
        page()
    end
    Im:PopScope()

    Im:End()

    DrawModal()
    DrawServerInfo()

    -- the colour wheel is its own fullscreen window, drawn
    -- last so it sits above every page; it hides its own
    -- shell on every frame it stays closed
    SettingsState.DrawPicker()

    -- The confirm box is pooled (its widgets blank each
    -- frame), but the modal WINDOW shell is not: once
    -- ModalOpen flips false, DrawModal returns early and
    -- nothing ever hides the full-screen dim -- it stays up
    -- over the game forever, sinking input at ZIndex 3.
    -- Hide it here, every frame it is closed.
    if not ModalOpen then
        local modal = Im:Peek("Modal")
        if modal then
            modal.Shell.Visible = false
        end
    end

    -- Same rule for the server info dialog: its shell is a
    -- full-screen dim at ZIndex 3, so a stale one would
    -- swallow every press over the game after closing.
    if not ServerInfoId then
        local info = Im:Peek("InfoModal")
        if info then
            info.Shell.Visible = false
        end
    end

    Im:EndFrame()
end

----------------------------------------
-- SAFE DRAW
-- Every frame goes through here: errors are caught and
-- logged to the diag file instead of killing the render
-- loop, and the first frame drawn while visible is
-- recorded so "nothing shows" is diagnosable.
----------------------------------------

local FrameCount = 0
local ErrorCount = 0

local function SafeDraw(tag)
    -- Post-destruct frames never touch instances and never
    -- log: a stray write here would recreate the diag file.
    if Destroyed then return true end

    local ok, err = pcall(DrawFrame)

    if ok then
        if not Im:IsWarmup() then
            FrameCount = FrameCount + 1

            if FrameCount == 1 then
                local win = Im:Peek("Nebula")
                local shell = win and win.Shell

                RenderDiag("first visible frame OK; nebula shell parent="
                    .. (shell and shell.Parent
                        and shell.Parent.Name or "NONE"))
            elseif FrameCount == 600 then
                RenderDiag("frames running: 600")
            end
        end
    else
        if ErrorCount < 3 then
            ErrorCount = ErrorCount + 1
            RenderDiag((tag or "frame") .. " ERROR: " .. tostring(err))
            print("[Nebula] " .. (tag or "frame") .. " error: " .. tostring(err))
        end
    end

    return ok
end

----------------------------------------
-- WARM-UP
-- Two hidden frames create every pooled instance, then
-- the resting geometry + scale are applied and one more
-- hidden frame lays them out at their final sizes, so no
-- widget is ever keyed against a half-built layout.
----------------------------------------

Im:SetWarmup(true)
SafeDraw("warmup1")
SafeDraw("warmup2")

local mainWin = Im:Peek("Nebula")
local launcherWin = Im:Peek("Launcher")

Window = mainWin.Main
Shell = mainWin.Shell
Header = mainWin.Header
Sidebar = mainWin.Sidebar
Content = mainWin.Content
Main = mainWin.Main
Launcher = launcherWin and launcherWin.Main or nil

-- Resting geometry: the morph owns it from here on.
Window.AnchorPoint = Vector2.new(0.5, 0.5)
Window.Position = RestPosition
Window.Size = RestSize
Window.Active = true

Header.Active = true
Sidebar.Active = true
Content.Active = true

if launcherWin then
    local pill = launcherWin.Main
    pill.AnchorPoint = Vector2.new(0, 0)
    pill.Position = UDim2.new(0.5, -160, 0, 12)
    pill.Size = UDim2.fromOffset(320, 36)
end

Scale = Instance.new("UIScale")
Scale.Parent = Window
UpdateScale()

if workspace.CurrentCamera then
    Connect(
        workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"),
        UpdateScale
    )
end

SafeDraw("warmup3")
Im:SetWarmup(false)

----------------------------------------
-- INPUT WIRING
-- The pooled shell exists now, so the drag hooks can
-- attach to the real objects (the original wired these
-- at build time).
----------------------------------------

Connect(Window.InputBegan, BeginDrag)
Connect(Header.InputBegan, BeginDrag)
Connect(Sidebar.InputBegan, BeginDrag)
Connect(Content.InputBegan, BeginDrag)
Connect(UserInputService.InputBegan, GlobalBeginDrag)

----------------------------------------
-- START
----------------------------------------

Navigate("Home")

RenderDiag("nav done, starting renderer")

-- The warm-up frames are hidden BY DESIGN: the shells only
-- become visible in a frame drawn AFTER SetWarmup(false).
-- If the render pump below never fires, the UI would stay
-- invisible forever with no error anywhere -- so draw the
-- first visible frame right here, synchronously, then keep
-- pumping from BOTH Heartbeat (the signal the original
-- stats loop used, known to fire under this executor) and
-- a pcall-guarded BindToRenderStep. Drawing twice per
-- frame is safe: mouse edges are consumed by whichever
-- pass sees them first, so clicks never double-fire.

local function Pump()
    if Destroyed then return end
    SafeDraw("pump")
end

SafeDraw("sync")
RenderDiag("sync frame drawn, frames=" .. FrameCount)

Connect(RunService.Heartbeat, Pump)

local RenderName = "NebulaImGuiFrame"

pcall(function()
    RunService:UnbindFromRenderStep(RenderName)
end)

local stepBound = pcall(function()
    RunService:BindToRenderStep(
        RenderName,
        Enum.RenderPriority.Last.Value + 900,
        function()
            if Destroyed then
                pcall(function()
                    RunService:UnbindFromRenderStep(RenderName)
                end)
                return
            end

            SafeDraw("renderstep")
        end
    )
end)

RenderDiag("renderer bound: heartbeat=true renderstep="
    .. tostring(stepBound))

print("================================")
print("       NEBULA SCRIPTS")
print("       MADE BY CHIFFON")
print("       VERSION " .. Config.Version .. " (ImGui)")
print("================================")
print("Nebula loaded successfully!")
