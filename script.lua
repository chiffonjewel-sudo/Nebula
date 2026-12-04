
--[[
    NEBULA SCRIPTS
    Made by Chiffon
    Version 1.5

    Roblox Studio LocalScript
    Place inside StarterPlayerScripts
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

--========================================
-- CONFIG
--========================================

local Config = {
    Version = "1.5",

    Background = Color3.fromRGB(9, 8, 13),
    Sidebar = Color3.fromRGB(15, 12, 21),
    Panel = Color3.fromRGB(20, 17, 26),

    Purple = Color3.fromRGB(181, 115, 255),
    LightPurple = Color3.fromRGB(210, 170, 255),

    Text = Color3.fromRGB(238, 232, 248),
    Muted = Color3.fromRGB(130, 120, 145),

    Red = Color3.fromRGB(255, 85, 100),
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
-- GUI
--========================================

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "NebulaScripts"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 100
ScreenGui.Parent = PlayerGui

local Destroyed = false
local IsOpen = false
local Animating = false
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

local function Stroke(object, color, transparency)
    local s = Instance.new("UIStroke")
    s.Color = color or Config.Purple
    s.Transparency = transparency or 0.75
    s.Thickness = 1
    s.Parent = object
    return s
end

local function Text(parent, content, size, color, position, dimensions, bold)
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Text = content
    label.TextSize = size or 12
    label.TextColor3 = color or Config.Text
    label.Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.TextYAlignment = Enum.TextYAlignment.Center
    label.Position = position
    label.Size = dimensions
    label.Parent = parent
    return label
end

local function NewFrame(parent, size, position, color)
    local f = Instance.new("Frame")
    f.Size = size
    f.Position = position
    f.BackgroundColor3 = color or Config.Panel
    f.BorderSizePixel = 0
    f.Parent = parent
    return f
end

--========================================
-- DRAWN GRAPHICAL ICONS
-- No letters, Unicode or diamond placeholders.
--========================================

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

local function DrawIcon(parent, iconName, color)
    color = color or Config.LightPurple

    local canvas = Instance.new("Frame")
    canvas.Name = "GraphicalIcon"
    canvas.Size = UDim2.fromOffset(24, 24)
    canvas.AnchorPoint = Vector2.new(0.5, 0.5)
    canvas.Position = UDim2.fromScale(0.5, 0.5)
    canvas.BackgroundTransparency = 1
    canvas.Parent = parent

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

        -- Slider tracks
        Line(canvas, 0.5, 0.25, 17, 2, 0, color)
        Line(canvas, 0.5, 0.50, 17, 2, 0, color)
        Line(canvas, 0.5, 0.75, 17, 2, 0, color)

        -- Slider knobs
        OutlineCircle(canvas, 0.35, 0.25, 6, color, 1.7)
        OutlineCircle(canvas, 0.65, 0.50, 6, color, 1.7)
        OutlineCircle(canvas, 0.42, 0.75, 6, color, 1.7)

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

            local tooth = Line(
                canvas,
                x,
                y,
                5,
                3,
                i * 45,
                color
            )
        end
    end

    return canvas
end

--========================================
-- BUTTONS
--========================================

local function CreateButton(parent, title, position, size, callback, baseColor, hoverColor)
    local button = Instance.new("TextButton")
    button.Size = size
    button.Position = position
    button.BackgroundColor3 = baseColor or Color3.fromRGB(32, 25, 42)
    button.BorderSizePixel = 0
    button.Text = title
    button.TextColor3 = Config.Text
    button.TextSize = 11
    button.Font = Enum.Font.GothamBold
    button.AutoButtonColor = false
    button.Parent = parent

    Corner(button, 8)
    Stroke(button, Config.Purple, 0.85)

    button.MouseEnter:Connect(function()
        if Destroyed then return end
        TweenService:Create(button, TweenInfo.new(0.2), {
            BackgroundColor3 = hoverColor or Color3.fromRGB(70, 38, 95)
        }):Play()
    end)

    button.MouseLeave:Connect(function()
        if Destroyed then return end
        TweenService:Create(button, TweenInfo.new(0.2), {
            BackgroundColor3 = baseColor or Color3.fromRGB(32, 25, 42)
        }):Play()
    end)

    button.MouseButton1Click:Connect(function()
        if callback and not Destroyed then
            callback()
        end
    end)

    return button
end

local function Notify(message)
    if Destroyed then return end

    local toast = Instance.new("TextLabel")
    toast.Size = UDim2.fromOffset(260, 42)
    toast.Position = UDim2.new(0.5, -130, 1, 20)
    toast.BackgroundColor3 = Color3.fromRGB(52, 32, 68)
    toast.TextColor3 = Config.Text
    toast.Text = message
    toast.TextSize = 11
    toast.Font = Enum.Font.GothamBold
    toast.BorderSizePixel = 0
    toast.ZIndex = 100
    toast.Parent = ScreenGui

    Corner(toast, 9)
    Stroke(toast, Config.Purple, 0.2)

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
    end)
end

--========================================
-- FLOATING LAUNCHER
-- Fully rounded pill: ping on the left,
-- FPS on the right, name in the middle.
--========================================

local Launcher = CreateButton(
    ScreenGui,
    "N E B U L A",
    UDim2.new(0.5, -140, 0, 12),
    UDim2.fromOffset(280, 36),
    nil,
    Color3.fromRGB(0, 0, 0),
    Color3.fromRGB(22, 19, 30)
)

Launcher.TextColor3 = Config.LightPurple
Launcher.TextSize = 10

local LauncherCorner = Launcher:FindFirstChildOfClass("UICorner")
if LauncherCorner then
    LauncherCorner.CornerRadius = UDim.new(1, 0)
end

local LauncherStroke = Stroke(Launcher, Config.Purple, 0.35)
LauncherStroke.Thickness = 1.5

local function StatDot(side)
    local dot = Instance.new("Frame")
    dot.Size = UDim2.fromOffset(7, 7)
    dot.Position = side == "left"
        and UDim2.new(0, 14, 0.5, -3)
        or UDim2.new(1, -21, 0.5, -3)
    dot.BackgroundColor3 = Config.Muted
    dot.BorderSizePixel = 0
    dot.Parent = Launcher
    Corner(dot, 4)
    return dot
end

local PingDot = StatDot("left")
local FpsDot = StatDot("right")

local PingLabel = Text(
    Launcher,
    "- MS",
    10,
    Config.Muted,
    UDim2.new(0, 27, 0, 0),
    UDim2.new(0, 60, 1, 0)
)

local FpsLabel = Text(
    Launcher,
    "- FPS",
    10,
    Config.Muted,
    UDim2.new(1, -87, 0, 0),
    UDim2.new(0, 60, 1, 0)
)

FpsLabel.TextXAlignment = Enum.TextXAlignment.Right

--========================================
-- LIVE STATS (PING / FPS)
--========================================

local StatsService = game:GetService("Stats")
local RunService = game:GetService("RunService")

local GoodColor = Color3.fromRGB(85, 255, 140)
local WarnColor = Color3.fromRGB(255, 200, 80)
local BadColor = Color3.fromRGB(255, 85, 100)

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
            PingLabel.Text = ping .. " MS"
            PingLabel.TextColor3 =
                ping < 60 and GoodColor
                or ping < 130 and WarnColor
                or BadColor
            PingDot.BackgroundColor3 = PingLabel.TextColor3
        else
            PingLabel.Text = "- MS"
        end

        FpsLabel.Text = fps .. " FPS"
        FpsLabel.TextColor3 =
            fps >= 55 and GoodColor
            or fps >= 30 and WarnColor
            or BadColor
        FpsDot.BackgroundColor3 = FpsLabel.TextColor3
    end
end)

--========================================
-- MAIN WINDOW
--========================================

local Window = NewFrame(
    ScreenGui,
    UDim2.fromOffset(790, 490),
    UDim2.fromScale(0.5, 0.5),
    Config.Background
)

Window.Name = "MainWindow"
Window.AnchorPoint = Vector2.new(0.5, 0.5)
Window.Visible = false
Window.ClipsDescendants = true
Corner(Window, 16)
Stroke(Window, Color3.fromRGB(90, 65, 110), 0.65)

local Scale = Instance.new("UIScale")
Scale.Parent = Window

local BaseScale = 1

local function UpdateScale()
    local camera = workspace.CurrentCamera
    if not camera then return end

    local viewport = camera.ViewportSize

    BaseScale = math.clamp(
        math.min((viewport.X - 30) / 790, (viewport.Y - 30) / 490, 1),
        0.5,
        1
    )

    if not Animating then
        Scale.Scale = BaseScale
    end
end

UpdateScale()

if workspace.CurrentCamera then
    Connect(
        workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"),
        UpdateScale
    )
end

--========================================
-- OPEN / CLOSE
-- Morph: the window starts on the launcher
-- pill's exact rect (so the pill becomes
-- the menu), grows out of it, and the
-- content washes in as it grows.
--========================================

local FadeValue = Instance.new("NumberValue")
FadeValue.Value = 0

local FadeTargets = {}
local ActiveTweens = {}
local AnimationId = 0

local RestSize = UDim2.fromOffset(790, 490)
local RestPosition = UDim2.fromScale(0.5, 0.5)

-- The launcher pill's rect in window space.
-- Divided by BaseScale so the scaled window
-- still lands exactly on the unscaled pill.
local function PillSize()
    return UDim2.fromOffset(
        math.floor(280 / BaseScale),
        math.floor(36 / BaseScale)
    )
end

local PillPosition = UDim2.new(0.5, 0, 0, 30)

local function CollectFadeTargets()
    local targets = {}

    local function AddTarget(object)
        if object:IsA("GuiObject") then
            local target = {
                Object = object,
                Background = object.BackgroundTransparency
            }

            if object:IsA("TextLabel")
                or object:IsA("TextButton")
                or object:IsA("TextBox") then
                target.Text = object.TextTransparency
            end

            if object:IsA("ImageLabel")
                or object:IsA("ImageButton") then
                target.Image = object.ImageTransparency
            end

            if object:IsA("ScrollingFrame") then
                target.ScrollBar = object.ScrollBarImageTransparency
            end

            table.insert(targets, target)
        elseif object:IsA("UIStroke") then
            table.insert(targets, {
                Object = object,
                Stroke = object.Transparency
            })
        end
    end

    -- The window's own background and border stay opaque so
    -- the pill rect hands off seamlessly to the launcher;
    -- only its children take part in the fade.
    for _, object in ipairs(Window:GetDescendants()) do
        if not (object:IsA("UIStroke") and object.Parent == Window) then
            AddTarget(object)
        end
    end

    return targets
end

local function ApplyFade(alpha)
    -- Clamped so an overshooting easing can never push
    -- transparencies past their resting values.
    local hidden = math.clamp(1 - alpha, 0, 1)

    for _, target in ipairs(FadeTargets) do
        local object = target.Object

        if object.Parent then
            if target.Background then
                object.BackgroundTransparency =
                    target.Background + (1 - target.Background) * hidden
            end

            if target.Text then
                object.TextTransparency =
                    target.Text + (1 - target.Text) * hidden
            end

            if target.Image then
                object.ImageTransparency =
                    target.Image + (1 - target.Image) * hidden
            end

            if target.Stroke then
                object.Transparency =
                    target.Stroke + (1 - target.Stroke) * hidden
            end

            if target.ScrollBar then
                object.ScrollBarImageTransparency =
                    target.ScrollBar + (1 - target.ScrollBar) * hidden
            end
        end
    end

    -- Scale and position belong to the morph tween below,
    -- so this only ever touches transparencies.
end

Connect(FadeValue.Changed, function(alpha)
    if Destroyed then return end
    ApplyFade(alpha)
end)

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

    Window.Size = RestSize
    Window.Position = RestPosition

    if opening then
        Launcher.Visible = false
    else
        Window.Visible = false
        Launcher.Visible = true
    end

    -- Restore resting transparencies while hidden so the
    -- next open collects correct base values, then let
    -- UpdateScale re-apply the viewport scale.
    ApplyFade(1)
    UpdateScale()
end

local function StartWindowAnimation(opening)
    AnimationId = AnimationId + 1
    local id = AnimationId

    CancelAnimations()

    -- Capture resting transparencies only while at rest (never
    -- mid-animation, when values are partially faded). Reusing
    -- the old targets mid-animation keeps interrupted toggles
    -- smooth, and staleness self-heals on the next at-rest start.
    if #FadeTargets == 0 or not Animating then
        FadeTargets = CollectFadeTargets()
    end

    Animating = true

    if opening then
        -- Grow out of the launcher pill's exact rect so the
        -- pill visually becomes the menu. Only reset the rect
        -- when fully closed; an interrupted close resumes
        -- from wherever the window currently is.
        if not Window.Visible then
            Window.Size = PillSize()
            Window.Position = PillPosition
        end

        Window.Visible = true
        Launcher.Visible = false

        -- Children start hidden; the window background stays
        -- opaque, so the pill hands off seamlessly.
        ApplyFade(FadeValue.Value)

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

        -- Content washes in a beat later, once the window has
        -- mostly grown, so nothing looks squished.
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
        Launcher.Visible = true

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

    StartWindowAnimation(IsOpen)
end

Launcher.MouseButton1Click:Connect(ToggleWindow)

Connect(UserInputService.InputBegan, function(input, processed)
    if processed or Destroyed then return end

    if input.KeyCode == Enum.KeyCode.Escape and IsOpen then
        ToggleWindow()
    end
end)

--========================================
-- SIDEBAR
--========================================

local Sidebar = NewFrame(
    Window,
    UDim2.new(0, 66, 1, 0),
    UDim2.new(),
    Config.Sidebar
)

-- LOGO

local Logo = NewFrame(
    Sidebar,
    UDim2.fromOffset(35, 35),
    UDim2.new(0.5, -17, 0, 17),
    Color3.fromRGB(145, 75, 210)
)

Corner(Logo, 11)

Text(
    Logo,
    "N",
    18,
    Color3.new(1, 1, 1),
    UDim2.new(),
    UDim2.fromScale(1, 1),
    true
).TextXAlignment = Enum.TextXAlignment.Center

-- NAV HOLDER

local NavHolder = NewFrame(
    Sidebar,
    UDim2.new(1, 0, 1, -125),
    UDim2.fromOffset(0, 68),
    Config.Sidebar
)

NavHolder.BackgroundTransparency = 1

local NavLayout = Instance.new("UIListLayout")
NavLayout.Padding = UDim.new(0, 12)
NavLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
NavLayout.SortOrder = Enum.SortOrder.LayoutOrder
NavLayout.Parent = NavHolder

--========================================
-- MAIN CONTENT AREA
--========================================

local Main = NewFrame(
    Window,
    UDim2.new(1, -66, 1, 0),
    UDim2.fromOffset(66, 0),
    Config.Background
)

Main.BackgroundTransparency = 1

local Header = NewFrame(
    Main,
    UDim2.new(1, 0, 0, 57),
    UDim2.new(),
    Config.Background
)

Header.BackgroundTransparency = 1

local PageName = Text(
    Header,
    "Nebula / Home",
    13,
    Config.Text,
    UDim2.fromOffset(22, 0),
    UDim2.new(0.6, 0, 1, 0),
    true
)

local Clock = Text(
    Header,
    "",
    10,
    Config.Muted,
    UDim2.new(1, -115, 0, 0),
    UDim2.fromOffset(75, 57),
    false
)

local CloseButton = CreateButton(
    Header,
    "X",
    UDim2.new(1, -38, 0, 10),
    UDim2.fromOffset(28, 35),
    ToggleWindow
)

CloseButton.BackgroundTransparency = 1
CloseButton.TextSize = 15

task.spawn(function()
    while ScreenGui.Parent and not Destroyed do
        Clock.Text = os.date("%X")
        task.wait(1)
    end
end)

--========================================
-- CONTENT
--========================================

local Content = Instance.new("ScrollingFrame")
Content.Name = "Content"
Content.Position = UDim2.fromOffset(0, 57)
Content.Size = UDim2.new(1, 0, 1, -85)
Content.BackgroundTransparency = 1
Content.BorderSizePixel = 0
Content.ScrollBarThickness = 3
Content.ScrollBarImageColor3 = Config.Purple
Content.AutomaticCanvasSize = Enum.AutomaticSize.Y
Content.CanvasSize = UDim2.new()
Content.Parent = Main

local Padding = Instance.new("UIPadding")
Padding.PaddingTop = UDim.new(0, 19)
Padding.PaddingLeft = UDim.new(0, 19)
Padding.PaddingRight = UDim.new(0, 19)
Padding.PaddingBottom = UDim.new(0, 20)
Padding.Parent = Content

local ContentLayout = Instance.new("UIListLayout")
ContentLayout.Padding = UDim.new(0, 13)
ContentLayout.SortOrder = Enum.SortOrder.LayoutOrder
ContentLayout.Parent = Content

local Footer = Text(
    Main,
    "NEBULA SCRIPTS  |  MADE BY CHIFFON",
    9,
    Color3.fromRGB(102, 87, 115),
    UDim2.new(0, 0, 1, -23),
    UDim2.new(1, 0, 0, 23),
    false
)

Footer.TextXAlignment = Enum.TextXAlignment.Center

--========================================
-- CONTENT HELPERS
--========================================

local function ClearContent()
    for _, child in ipairs(Content:GetChildren()) do
        if child ~= Padding and child ~= ContentLayout then
            child:Destroy()
        end
    end

    Content.CanvasPosition = Vector2.zero
end

local function CreateCard(parent, height)
    local card = NewFrame(
        parent,
        UDim2.new(1, 0, 0, height),
        UDim2.new(),
        Config.Panel
    )

    Corner(card, 13)
    Stroke(card, Color3.fromRGB(80, 65, 95), 0.8)

    return card
end

local function CardTitle(parent, title, tag)
    Text(
        parent,
        title,
        12,
        Config.Text,
        UDim2.fromOffset(15, 10),
        UDim2.new(0.7, 0, 0, 20),
        true
    )

    if tag then
        local badge = Instance.new("TextLabel")
        badge.Size = UDim2.fromOffset(55, 22)
        badge.Position = UDim2.new(1, -70, 0, 9)
        badge.BackgroundColor3 = Color3.fromRGB(53, 32, 68)
        badge.Text = tag
        badge.TextSize = 9
        badge.TextColor3 = Config.LightPurple
        badge.Font = Enum.Font.GothamBold
        badge.Parent = parent
        Corner(badge, 15)
    end
end

local function Description(parent, content, y)
    Text(
        parent,
        content,
        10,
        Config.Muted,
        UDim2.fromOffset(15, y),
        UDim2.new(1, -30, 0, 22),
        false
    )
end

local function PageHeader(title, description)
    Text(
        Content,
        title,
        22,
        Config.Text,
        UDim2.new(),
        UDim2.new(1, 0, 0, 32),
        true
    )

    Text(
        Content,
        description,
        10,
        Config.Muted,
        UDim2.new(),
        UDim2.new(1, 0, 0, 25),
        false
    )
end

--========================================
-- UPDATE ITEMS
--========================================

local function CreateUpdateItem(parent, update, position)
    local item = NewFrame(
        parent,
        UDim2.new(1, -25, 0, 55),
        UDim2.fromOffset(15, position),
        Config.Panel
    )

    item.BackgroundTransparency = 1

    local dot = NewFrame(
        item,
        UDim2.fromOffset(7, 7),
        UDim2.fromOffset(0, 6),
        Config.Purple
    )

    Corner(dot, 10)

    Text(
        item,
        update.Title,
        10,
        Config.Text,
        UDim2.fromOffset(17, 0),
        UDim2.new(1, -20, 0, 17),
        true
    )

    Text(
        item,
        update.Description,
        9,
        Config.Muted,
        UDim2.fromOffset(17, 17),
        UDim2.new(1, -20, 0, 18),
        false
    )

    Text(
        item,
        update.Date,
        8,
        Color3.fromRGB(118, 107, 130),
        UDim2.fromOffset(17, 34),
        UDim2.new(1, -20, 0, 15),
        false
    )
end

--========================================
-- SETTINGS COMPONENT
--========================================

local function CreateSetting(parent, title, description, enabled)
    local setting = CreateCard(parent, 58)

    Text(
        setting,
        title,
        11,
        Config.Text,
        UDim2.fromOffset(14, 8),
        UDim2.new(0.7, 0, 0, 19),
        true
    )

    Text(
        setting,
        description,
        9,
        Config.Muted,
        UDim2.fromOffset(14, 29),
        UDim2.new(0.7, 0, 0, 17),
        false
    )

    local toggle = Instance.new("TextButton")
    toggle.Size = UDim2.fromOffset(36, 20)
    toggle.Position = UDim2.new(1, -50, 0.5, -10)
    toggle.BackgroundColor3 = enabled and Config.Purple
        or Color3.fromRGB(58, 52, 64)
    toggle.Text = ""
    toggle.Parent = setting
    Corner(toggle, 20)

    local knob = NewFrame(
        toggle,
        UDim2.fromOffset(14, 14),
        enabled and UDim2.fromOffset(19, 3)
            or UDim2.fromOffset(3, 3),
        Color3.new(1, 1, 1)
    )

    Corner(knob, 20)

    local state = enabled

    toggle.MouseButton1Click:Connect(function()
        if Destroyed then return end

        state = not state

        TweenService:Create(toggle, TweenInfo.new(0.2), {
            BackgroundColor3 = state and Config.Purple
                or Color3.fromRGB(58, 52, 64)
        }):Play()

        TweenService:Create(knob, TweenInfo.new(0.2), {
            Position = state and UDim2.fromOffset(19, 3)
                or UDim2.fromOffset(3, 3)
        }):Play()
    end)

    return setting
end

--========================================
-- HOME PAGE
--========================================

local function HomePage()
    ClearContent()

    local welcome = CreateCard(Content, 155)
    welcome.BackgroundColor3 = Color3.fromRGB(32, 20, 44)

    Text(
        welcome,
        "NEBULA SCRIPTS",
        9,
        Config.Purple,
        UDim2.fromOffset(23, 24),
        UDim2.fromOffset(220, 18),
        true
    )

    Text(
        welcome,
        "Welcome to Nebula.",
        23,
        Config.Text,
        UDim2.fromOffset(23, 49),
        UDim2.new(0.8, 0, 0, 32),
        true
    )

    Text(
        welcome,
        "Your universe. Your experience.",
        10,
        Config.Muted,
        UDim2.fromOffset(23, 85),
        UDim2.new(0.8, 0, 0, 18),
        false
    )

    Text(
        welcome,
        "MADE WITH PRECISION BY CHIFFON.",
        9,
        Config.LightPurple,
        UDim2.fromOffset(23, 111),
        UDim2.new(0.8, 0, 0, 18),
        true
    )

    local orbit = NewFrame(
        welcome,
        UDim2.fromOffset(27, 27),
        UDim2.new(1, -100, 0.5, -13),
        welcome.BackgroundColor3
    )

    orbit.BackgroundTransparency = 1

    local orbitStroke = Instance.new("UIStroke")
    orbitStroke.Color = Config.LightPurple
    orbitStroke.Thickness = 3
    orbitStroke.Parent = orbit

    task.spawn(function()
        while orbit.Parent and not Destroyed do
            local tween = TweenService:Create(
                orbit,
                TweenInfo.new(6, Enum.EasingStyle.Linear),
                {Rotation = orbit.Rotation + 360}
            )
            tween:Play()
            tween.Completed:Wait()
        end
    end)

    -- METRICS

    local metrics = NewFrame(
        Content,
        UDim2.new(1, 0, 0, 70),
        UDim2.new(),
        Config.Background
    )

    metrics.BackgroundTransparency = 1

    local grid = Instance.new("UIGridLayout")
    grid.CellSize = UDim2.new(0.24, 0, 1, 0)
    grid.CellPadding = UDim2.new(0.013, 0, 0, 0)
    grid.Parent = metrics

    local metricData = {
        {"PERFORMANCE", "--"},
        {"PING", "--"},
        {"PLAYERS", "--"},
        {"STATUS", "READY"}
    }

    for _, data in ipairs(metricData) do
        local card = CreateCard(metrics, 70)

        Text(
            card,
            data[1],
            9,
            Config.Muted,
            UDim2.fromOffset(12, 9),
            UDim2.new(1, -20, 0, 15),
            false
        )

        Text(
            card,
            data[2],
            13,
            data[2] == "READY" and Config.Purple or Config.Text,
            UDim2.fromOffset(12, 30),
            UDim2.new(1, -20, 0, 25),
            true
        )
    end

    -- DASHBOARD

    local dashboard = NewFrame(
        Content,
        UDim2.new(1, 0, 0, 290),
        UDim2.new(),
        Config.Background
    )

    dashboard.BackgroundTransparency = 1

    local left = NewFrame(
        dashboard,
        UDim2.new(0.53, -6, 1, 0),
        UDim2.new(),
        Config.Background
    )
    left.BackgroundTransparency = 1

    local right = NewFrame(
        dashboard,
        UDim2.new(0.47, -6, 1, 0),
        UDim2.new(0.53, 6, 0, 0),
        Config.Background
    )
    right.BackgroundTransparency = 1

    -- QUICK LAUNCH

    local quick = CreateCard(left, 155)
    CardTitle(quick, "Quick Launch", "ACTIONS")
    Description(quick, "Your frequently used shortcuts.", 33)

    local actions = {
        {"Action One", "Action One selected"},
        {"Action Two", "Action Two selected"},
        {"Action Three", "Action Three selected"},
        {"Action Four", "Action Four selected"}
    }

    for index, data in ipairs(actions) do
        local col = (index - 1) % 2
        local row = math.floor((index - 1) / 2)

        CreateButton(
            quick,
            data[1],
            UDim2.new(0, 12 + col * 145, 0, 65 + row * 39),
            UDim2.new(0.5, -18, 0, 32),
            function()
                Notify(data[2])
            end
        )
    end

    -- UPDATES

    local updates = CreateCard(right, 290)
    updates.ClipsDescendants = true

    CardTitle(updates, "Nebula Updates", "LATEST")
    Description(updates, "Latest changes and announcements.", 33)

    if #NebulaUpdates == 0 then
        Text(
            updates,
            "No updates available yet.",
            10,
            Config.Muted,
            UDim2.fromOffset(15, 65),
            UDim2.new(1, -30, 0, 25),
            false
        )
    else
        for index, update in ipairs(NebulaUpdates) do
            CreateUpdateItem(
                updates,
                update,
                58 + (index - 1) * 55
            )
        end
    end
end

--========================================
-- FEATURES PAGE
--========================================

local function FeaturesPage()
    ClearContent()

    PageHeader(
        "Features",
        "Customize your available features."
    )

    CreateSetting(Content, "Feature One", "Example feature toggle", false)
    CreateSetting(Content, "Feature Two", "Example feature toggle", false)
    CreateSetting(Content, "Feature Three", "Example feature toggle", false)
    CreateSetting(Content, "Feature Four", "Example feature toggle", false)
end

--========================================
-- UPDATES PAGE
--========================================

local function UpdatesPage()
    ClearContent()

    PageHeader(
        "Nebula Updates",
        "All the latest news, changes and announcements."
    )

    local height = math.max(100, 60 + #NebulaUpdates * 65)
    local card = CreateCard(Content, height)

    CardTitle(card, "Update History", "LATEST")

    if #NebulaUpdates == 0 then
        Text(
            card,
            "No updates available yet.",
            10,
            Config.Muted,
            UDim2.fromOffset(15, 60),
            UDim2.new(1, -30, 0, 30),
            false
        )
    else
        for index, update in ipairs(NebulaUpdates) do
            CreateUpdateItem(
                card,
                update,
                48 + (index - 1) * 65
            )
        end
    end
end

--========================================
-- TOOLS PAGE
--========================================

local function ToolsPage()
    ClearContent()

    PageHeader(
        "Tools",
        "Your Nebula workspace."
    )

    local card = CreateCard(Content, 100)

    CardTitle(card, "Tools Workspace")

    Text(
        card,
        "This section is ready for your own tools.",
        10,
        Config.Muted,
        UDim2.fromOffset(15, 40),
        UDim2.new(1, -30, 0, 25),
        false
    )
end

--========================================
-- SELF DESTRUCT
--========================================

local function SelfDestruct()
    if Destroyed then return end

    local confirm = NewFrame(
        Window,
        UDim2.fromOffset(300, 150),
        UDim2.new(0.5, -150, 0.5, -75),
        Color3.fromRGB(20, 13, 23)
    )

    confirm.ZIndex = 50
    Corner(confirm, 12)
    Stroke(confirm, Config.Red, 0.2)

    local title = Text(
        confirm,
        "SELF DESTRUCT",
        15,
        Config.Red,
        UDim2.fromOffset(10, 12),
        UDim2.new(1, -20, 0, 30),
        true
    )
    title.TextXAlignment = Enum.TextXAlignment.Center
    title.ZIndex = 51

    local description = Text(
        confirm,
        "Are you sure you want to remove Nebula completely?",
        10,
        Config.Muted,
        UDim2.fromOffset(15, 47),
        UDim2.new(1, -30, 0, 40),
        false
    )
    description.TextWrapped = true
    description.ZIndex = 51

    local yes = CreateButton(
        confirm,
        "CONFIRM",
        UDim2.fromOffset(18, 105),
        UDim2.fromOffset(120, 30),
        function()
            if Destroyed then return end

            Destroyed = true
            IsOpen = false

            for _, connection in ipairs(Connections) do
                pcall(function()
                    connection:Disconnect()
                end)
            end

            table.clear(Connections)
            ScreenGui:Destroy()
        end
    )

    yes.BackgroundColor3 = Color3.fromRGB(130, 35, 50)
    yes.TextColor3 = Color3.new(1, 1, 1)
    yes.ZIndex = 51

    local no = CreateButton(
        confirm,
        "CANCEL",
        UDim2.fromOffset(160, 105),
        UDim2.fromOffset(120, 30),
        function()
            confirm:Destroy()
        end
    )

    no.ZIndex = 51
end

--========================================
-- SETTINGS PAGE
--========================================

local function SettingsPage()
    ClearContent()

    PageHeader(
        "Settings",
        "Make Nebula your own."
    )

    CreateSetting(
        Content,
        "Purple Glow",
        "Enable visual glow",
        true
    )

    CreateSetting(
        Content,
        "Animations",
        "Smooth interface animations",
        true
    )

    CreateSetting(
        Content,
        "Notifications",
        "Show interface notifications",
        true
    )

    CreateSetting(
        Content,
        "Compact Mode",
        "Compact interface layout",
        false
    )

    -- ABOUT

    local about = CreateCard(Content, 90)
    CardTitle(about, "About Nebula")

    Text(
        about,
        "Nebula Scripts | Version " .. Config.Version,
        10,
        Config.Muted,
        UDim2.fromOffset(15, 36),
        UDim2.new(1, -30, 0, 20),
        false
    )

    Text(
        about,
        "Created by Chiffon",
        11,
        Config.LightPurple,
        UDim2.fromOffset(15, 57),
        UDim2.new(1, -30, 0, 20),
        true
    )

    -- DANGER ZONE

    local danger = CreateCard(Content, 105)

    Text(
        danger,
        "Danger Zone",
        12,
        Config.Red,
        UDim2.fromOffset(15, 10),
        UDim2.new(0.6, 0, 0, 20),
        true
    )

    Text(
        danger,
        "Remove the Nebula interface.",
        9,
        Config.Muted,
        UDim2.fromOffset(15, 34),
        UDim2.new(1, -30, 0, 18),
        false
    )

    local destruct = CreateButton(
        danger,
        "SELF DESTRUCT",
        UDim2.new(1, -165, 1, -43),
        UDim2.fromOffset(150, 32),
        SelfDestruct
    )

    destruct.BackgroundColor3 = Color3.fromRGB(100, 30, 42)
    destruct.TextColor3 = Color3.fromRGB(255, 115, 125)
    Stroke(destruct, Config.Red, 0.35)
end

--========================================
-- NAVIGATION
--========================================

local Pages = {
    Home = HomePage,
    Features = FeaturesPage,
    Updates = UpdatesPage,
    Tools = ToolsPage,
    Settings = SettingsPage
}

local Navigation = {
    "Home",
    "Features",
    "Updates",
    "Tools"
}

local NavButtons = {}
local CurrentPage = nil

local function CreateIconButton(parent, page, order)
    local button = Instance.new("ImageButton")

    button.Name = page .. "Button"
    button.Size = UDim2.fromOffset(38, 38)
    button.BackgroundColor3 = Color3.fromRGB(16, 13, 22)
    button.BorderSizePixel = 0
    button.Image = ""
    button.LayoutOrder = order
    button.AutoButtonColor = false
    button.Parent = parent

    Corner(button, 10)

    DrawIcon(button, page, Config.LightPurple)

    button.MouseEnter:Connect(function()
        if Destroyed then return end

        if CurrentPage ~= page then
            TweenService:Create(button, TweenInfo.new(0.2), {
                BackgroundColor3 = Color3.fromRGB(42, 27, 53)
            }):Play()
        end
    end)

    button.MouseLeave:Connect(function()
        if Destroyed then return end

        TweenService:Create(button, TweenInfo.new(0.2), {
            BackgroundColor3 = CurrentPage == page
                and Color3.fromRGB(55, 32, 68)
                or Color3.fromRGB(16, 13, 22)
        }):Play()
    end)

    button.MouseButton1Click:Connect(function()
        if Pages[page] then
            Pages[page]()
        end
    end)

    return button
end

local function Navigate(page)
    if Destroyed or not Pages[page] then return end

    CurrentPage = page
    PageName.Text = "Nebula / " .. page

    Pages[page]()

    for name, button in pairs(NavButtons) do
        local active = name == page

        button.BackgroundColor3 = active
            and Color3.fromRGB(55, 32, 68)
            or Color3.fromRGB(16, 13, 22)

        local icon = button:FindFirstChild("GraphicalIcon")

        if icon then
            for _, object in ipairs(icon:GetDescendants()) do
                if object:IsA("UIStroke") then
                    object.Color = active
                        and Color3.new(1, 1, 1)
                        or Config.LightPurple
                elseif object:IsA("Frame") then
                    object.BackgroundColor3 = active
                        and Color3.new(1, 1, 1)
                        or Config.LightPurple
                end
            end
        end
    end

    SettingsButton.BackgroundColor3 = page == "Settings"
        and Color3.fromRGB(55, 32, 68)
        or Color3.fromRGB(16, 13, 22)
end

-- CREATE TABS

for index, page in ipairs(Navigation) do
    NavButtons[page] = CreateIconButton(
        NavHolder,
        page,
        index
    )

    NavButtons[page].MouseButton1Click:Connect(function()
        Navigate(page)
    end)
end

-- SETTINGS BUTTON

SettingsButton = CreateIconButton(
    Sidebar,
    "Settings",
    5
)

SettingsButton.AnchorPoint = Vector2.new(0.5, 1)
SettingsButton.Position = UDim2.new(0.5, 0, 1, -18)

SettingsButton.MouseButton1Click:Connect(function()
    Navigate("Settings")
end)

--========================================
-- START
--========================================

Navigate("Home")

print("================================")
print("       NEBULA SCRIPTS")
print("       MADE BY CHIFFON")
print("       VERSION " .. Config.Version)
print("================================")
print("Nebula loaded successfully!")
