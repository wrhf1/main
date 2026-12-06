local DrawingLibrary = {}

DrawingLibrary.Drawings = {}
DrawingLibrary.Instances = {}
DrawingLibrary.ESPConnections = {}

DrawingLibrary.Subjects = {}
DrawingLibrary.SubjectListeners = {}

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")
local LocalPlayer      = Players.LocalPlayer
local Camera           = workspace.CurrentCamera

local function getRoot()
    local ok, hui = pcall(gethui)
    if ok and hui then return hui end
    local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok2 and cg then return cg end
    return game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
end

local _guiRoot = getRoot()

local DARK = Color3.fromRGB(0, 0, 0)
local WHITE = Color3.new(1, 1, 1)
local MAX_DISPLAY_ORDER = 2147483647
local FADE_TIME = 0.15
local LERP_SPEED = 10

local _espGui do
    local sg = Instance.new("ScreenGui")
    sg.Name           = "\0\0ESP"
    sg.IgnoreGuiInset = true
    sg.ResetOnSpawn   = false
    sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    sg.DisplayOrder   = MAX_DISPLAY_ORDER
    sg.Parent         = _guiRoot
    _espGui           = sg
end

-- ─── GUI primitives ──────────────────────────────────────────────────────────

local function makeFrame(props)
    local f = Instance.new("Frame")
    f.BorderSizePixel = 0
    f.BackgroundColor3 = props.Color or WHITE
    f.BackgroundTransparency = props.Transparency or 0
    f.Size = props.Size or UDim2.new(0, 0, 0, 0)
    f.Position = props.Position or UDim2.new(0, 0, 0, 0)
    f.Visible = props.Visible or false
    f.ZIndex = props.ZIndex or 10
    f.Parent = props.Parent or _espGui
    return f
end

local function makeTextLabel(props)
    local t = Instance.new("TextLabel")
    t.BackgroundTransparency = 1
    t.BorderSizePixel = 0
    t.Font = Enum.Font[props.FontName or "RobotoMono"] or Enum.Font.RobotoMono
    t.TextColor3 = props.Color or WHITE
    t.TextStrokeColor3 = DARK
    t.TextStrokeTransparency = props.Outline == false and 1 or 0
    t.TextSize = props.Size or 14
    t.Text = props.Text or ""
    t.TextXAlignment = props.Center ~= false and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left
    t.TextYAlignment = Enum.TextYAlignment.Bottom
    t.Size = UDim2.new(0, 400, 0, props.Size or 14)
    t.Position = props.Position or UDim2.new(0, 0, 0, 0)
    t.AnchorPoint = props.Center ~= false and Vector2.new(0.5, 1) or Vector2.new(0, 1)
    t.Visible = props.Visible or false
    t.ZIndex = props.ZIndex or 20
    t.Parent = props.Parent or _espGui
    return t
end

-- ─── Fade helpers ────────────────────────────────────────────────────────────

local activeTweens = setmetatable({}, { __mode = "k" })

local function fadeIn(instance, propName, targetVal, duration)
    if activeTweens[instance] then activeTweens[instance]:Cancel() end
    instance.Visible = true
    local ti = TweenInfo.new(duration or FADE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local tw = TweenService:Create(instance, ti, { [propName] = targetVal })
    activeTweens[instance] = tw
    tw:Play()
end

local function fadeOut(instance, propName, duration, callback)
    if activeTweens[instance] then activeTweens[instance]:Cancel() end
    local ti = TweenInfo.new(duration or FADE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    local tw = TweenService:Create(instance, ti, { [propName] = 1 })
    activeTweens[instance] = tw
    tw:Play()
    tw.Completed:Once(function()
        instance.Visible = false
        if callback then callback() end
    end)
end

-- ─── Colour helpers ──────────────────────────────────────────────────────────

local function buildSequence(colors)
    local n = #colors
    if n == 0 then return ColorSequence.new(WHITE) end
    if n == 1 then return ColorSequence.new(colors[1]) end
    local kps = {}
    for i = 1, n do
        kps[i] = ColorSequenceKeypoint.new((i - 1) / (n - 1), colors[i])
    end
    return ColorSequence.new(kps)
end

local function patchColor(colors, index, newColor)
    local copy = {}
    for i, c in ipairs(colors) do copy[i] = c end
    local idx = math.clamp(index, 1, #copy)
    copy[idx] = newColor
    return copy, buildSequence(copy)
end

local function lerpColor(a, b, t)
    return Color3.new(
        a.R + (b.R - a.R) * t,
        a.G + (b.G - a.G) * t,
        a.B + (b.B - a.B) * t
    )
end

local function sampleGradient(colors, t)
    if #colors == 0 then return WHITE end
    if #colors == 1 then return colors[1] end
    t = math.clamp(t, 0, 1)
    local seg = t * (#colors - 1)
    local idx = math.floor(seg)
    local frac = seg - idx
    local c1 = colors[math.clamp(idx + 1, 1, #colors)]
    local c2 = colors[math.clamp(idx + 2, 1, #colors)]
    return lerpColor(c1, c2, frac)
end

-- Corner gradient color sampling: 3 colors = left, top/bottom, right
-- t goes 0..1 around the perimeter: top(0..0.25), right(0.25..0.5), bottom(0.5..0.75), left(0.75..1)
local function sampleCornerGradient(colors, t)
    if #colors < 3 then return sampleGradient(colors, t) end
    local left, mid, right = colors[1], colors[2], colors[3]
    -- Map perimeter position to the 3-color scheme
    -- left side (0.75..1.0) = left color
    -- top side (0..0.25) = mid color
    -- right side (0.25..0.5) = right color
    -- bottom side (0.5..0.75) = mid color
    t = t % 1
    if t < 0.125 then
        return lerpColor(left, mid, t / 0.125)
    elseif t < 0.375 then
        return mid
    elseif t < 0.5 then
        return lerpColor(mid, right, (t - 0.375) / 0.125)
    elseif t < 0.625 then
        return lerpColor(right, mid, (t - 0.5) / 0.125)
    elseif t < 0.875 then
        return mid
    else
        return lerpColor(mid, left, (t - 0.875) / 0.125)
    end
end

-- ─── Registry helpers ────────────────────────────────────────────────────────

local function AddDrawing(drawing)
    table.insert(DrawingLibrary.Drawings, drawing)
    return drawing
end

local function AddInstance(instance)
    table.insert(DrawingLibrary.Instances, instance)
    return instance
end

-- ─── Subject (preview) helpers ───────────────────────────────────────────────

local function isSubject(player)
    return type(player) == "table" and player.IsPreview == true
end

function DrawingLibrary:AddSubject(subject)
    if not subject or table.find(self.Subjects, subject) then return subject end
    table.insert(self.Subjects, subject)
    for _, listener in ipairs(self.SubjectListeners) do
        task.spawn(listener, subject)
    end
    return subject
end
DrawingLibrary.AttachPreview = DrawingLibrary.AddSubject

local function TrackSubjects(library, target, properties, setup)
    local lower = string.lower(target)
    if lower ~= "preview" and (lower ~= "all" or properties.Preview == false) then return end
    for _, subject in ipairs(library.Subjects) do setup(subject) end
    table.insert(library.SubjectListeners, setup)
end

-- ─── Projection ──────────────────────────────────────────────────────────────

local function Project(player, position)
    if isSubject(player) then
        local point, onScreen = player:Project(position)
        return Vector3.new(point.X, point.Y, 0), onScreen
    end
    return Camera:WorldToViewportPoint(position)
end

local function SubjectHidden(player)
    return isSubject(player) and not player:IsVisible()
end

-- ─── Per-frame guards ────────────────────────────────────────────────────────

local function shouldSkipPlayer(player, properties)
    if properties.TeammatesOnly
        and not (player.Team ~= nil and player.Team == LocalPlayer.Team)
    then return true end
    if properties.IgnoreTeammates
        and player.Team == LocalPlayer.Team
        and player.Team ~= nil
    then return true end
    if not player or not player.Parent or not player.Character then return true end
    local humanoid = player.Character:FindFirstChild("Humanoid")
    if not humanoid or humanoid.Health <= 0 then return true end
    return false
end

local function evalVisibility(player, properties)
    if not properties.VisibilityFn then return false, true end
    local vis = properties.VisibilityFn(player)
    if properties.VisibleOnly and not vis then return true, vis end
    if properties.HiddenOnly  and vis     then return true, vis end
    return false, vis
end

-- ─── Dynamic bounding box ────────────────────────────────────────────────────

local BODY_PARTS = {
    "Head", "UpperTorso", "LowerTorso", "HumanoidRootPart",
    "LeftUpperArm", "LeftLowerArm", "LeftHand",
    "RightUpperArm", "RightLowerArm", "RightHand",
    "LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
    "RightUpperLeg", "RightLowerLeg", "RightFoot",
    "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg",
}

local function GetDynamicBox(character, player)
    local minX, minY = math.huge, math.huge
    local maxX, maxY = -math.huge, -math.huge
    local anyOnScreen = false
    local partCount = 0

    for _, name in ipairs(BODY_PARTS) do
        local part = character:FindFirstChild(name)
        if not part or not part:IsA("BasePart") then continue end
        local cf = part.CFrame
        local sz = part.Size * 0.5
        for _, ox in ipairs({sz.X, -sz.X}) do
            for _, oy in ipairs({sz.Y, -sz.Y}) do
                for _, oz in ipairs({sz.Z, -sz.Z}) do
                    local sp, onScreen = Project(player, cf * Vector3.new(ox, oy, oz))
                    if onScreen then
                        anyOnScreen = true
                        if sp.X < minX then minX = sp.X end
                        if sp.X > maxX then maxX = sp.X end
                        if sp.Y < minY then minY = sp.Y end
                        if sp.Y > maxY then maxY = sp.Y end
                    end
                end
            end
        end
        partCount += 1
    end

    if not anyOnScreen or partCount == 0 then return nil, nil, false end
    local pad = 2
    return Vector2.new(minX - pad, minY - pad), Vector2.new(maxX - minX + pad * 2, maxY - minY + pad * 2), true
end

local GetCharacterBox = GetDynamicBox

-- ─── Weapon name helper ──────────────────────────────────────────────────────

local function GetWeaponName(player, character, customPath)
    if customPath then
        if typeof(customPath) == "Instance" then return customPath.Name
        elseif type(customPath) == "string" then
            local root = game
            for segment in string.gmatch(customPath, "[^/]+") do
                root = root:FindFirstChild(segment)
                if not root then break end
            end
            if root then return root.Name end
        end
    end
    if character then
        for _, obj in ipairs(character:GetChildren()) do
            if obj:IsA("Tool") then return obj.Name end
        end
    end
    if player then
        local backpack = player:FindFirstChild("Backpack")
        if backpack then
            for _, obj in ipairs(backpack:GetChildren()) do
                if obj:IsA("Tool") then return obj.Name end
            end
        end
    end
    return "None"
end

-- ─── ClearAll ────────────────────────────────────────────────────────────────

function DrawingLibrary:ClearAll()
    for _, conn in pairs(self.ESPConnections) do
        if conn.Disconnect then conn:Disconnect() end
    end
    self.ESPConnections = {}
    for _, drawing in pairs(self.Drawings) do
        if drawing.Remove then drawing:Remove() end
    end
    self.Drawings = {}
    for _, instance in pairs(self.Instances) do
        if instance.Destroy then instance:Destroy() end
    end
    self.Instances = {}
end

-- ─── Box rendering ──────────────────────────────────────────────────────────

local DEFAULT_GRADIENT = {
    Color3.fromRGB(255, 0,   0),
    Color3.fromRGB(0,   255, 0),
    Color3.fromRGB(0,   0, 255),
}

local BOX_OUTLINE_THICKNESS = 1
local GRAD_SEGMENTS_PER_SIDE = 8
local GRAD_TOTAL_SEGMENTS = GRAD_SEGMENTS_PER_SIDE * 4

local function CreateBoxObjects(properties)
    local defaultColors = properties.GradientColors or DEFAULT_GRADIENT
    local outlineColor = properties.OutlineColor or DARK

    local outlineTop    = makeFrame({ Color = outlineColor, ZIndex = 8 })
    local outlineBottom = makeFrame({ Color = outlineColor, ZIndex = 8 })
    local outlineLeft   = makeFrame({ Color = outlineColor, ZIndex = 8 })
    local outlineRight  = makeFrame({ Color = outlineColor, ZIndex = 8 })

    local segments = {}
    for i = 1, GRAD_TOTAL_SEGMENTS do
        segments[i] = makeFrame({ Color = WHITE, ZIndex = 9 })
    end

    local fillFrame = Instance.new("Frame")
    fillFrame.BorderSizePixel        = 0
    fillFrame.BackgroundColor3       = WHITE
    fillFrame.BackgroundTransparency = properties.FillTransparency or 0.5
    fillFrame.Visible  = false
    fillFrame.ZIndex   = 7
    fillFrame.Parent   = _espGui

    local fillGradient = Instance.new("UIGradient")
    fillGradient.Color    = buildSequence(defaultColors)
    fillGradient.Rotation = properties.FillGradientRotation or 0
    fillGradient.Parent   = fillFrame

    return {
        outlineTop = outlineTop, outlineBottom = outlineBottom,
        outlineLeft = outlineLeft, outlineRight = outlineRight,
        segments = segments,
        fillFrame = fillFrame, fillGradient = fillGradient,
        gradPhase = 0, fillPhase = 0,
        fadeAlpha = 0,
        hidden = true,
    }
end

local function setOutlineColors(obj, color)
    obj.outlineTop.BackgroundColor3 = color
    obj.outlineBottom.BackgroundColor3 = color
    obj.outlineLeft.BackgroundColor3 = color
    obj.outlineRight.BackgroundColor3 = color
end

local function hideBoxObj(obj)
    if obj.hidden then return end
    obj.hidden = true
    obj.outlineTop.Visible = false
    obj.outlineBottom.Visible = false
    obj.outlineLeft.Visible = false
    obj.outlineRight.Visible = false
    for _, seg in ipairs(obj.segments) do seg.Visible = false end
    obj.fillFrame.Visible = false
end

local function fadeOutBox(obj, dt)
    if obj.hidden then return end
    obj.fadeAlpha = math.max(0, (obj.fadeAlpha or 1) - dt / FADE_TIME)
    if obj.fadeAlpha <= 0 then
        hideBoxObj(obj)
        return
    end
    for _, seg in ipairs(obj.segments) do seg.BackgroundTransparency = 1 - obj.fadeAlpha end
    obj.outlineTop.BackgroundTransparency = 1 - obj.fadeAlpha
    obj.outlineBottom.BackgroundTransparency = 1 - obj.fadeAlpha
    obj.outlineLeft.BackgroundTransparency = 1 - obj.fadeAlpha
    obj.outlineRight.BackgroundTransparency = 1 - obj.fadeAlpha
    obj.fillFrame.BackgroundTransparency = 1 - obj.fadeAlpha * (1 - (obj._ft or 0.5))
end

local function layoutSegments(obj, x1, y1, x2, y2, thick, colors, phase)
    local w = x2 - x1
    local h = y2 - y1
    local n = GRAD_SEGMENTS_PER_SIDE
    local segW = w / n
    local segH = h / n

    for i = 1, GRAD_TOTAL_SEGMENTS do
        local seg = obj.segments[i]
        local side = math.ceil(i / n)
        local idx = (i - 1) % n
        local t = ((i - 1) / GRAD_TOTAL_SEGMENTS + phase) % 1
        local c = sampleCornerGradient(colors, t)

        seg.BackgroundColor3 = c
        seg.BackgroundTransparency = 1 - (obj.fadeAlpha or 1)

        if side == 1 then
            seg.Position = UDim2.fromOffset(x1 + idx * segW, y1)
            seg.Size = UDim2.fromOffset(math.ceil(segW) + 1, thick)
        elseif side == 2 then
            seg.Position = UDim2.fromOffset(x2 - thick, y1 + idx * segH)
            seg.Size = UDim2.fromOffset(thick, math.ceil(segH) + 1)
        elseif side == 3 then
            seg.Position = UDim2.fromOffset(x2 - (idx + 1) * segW, y2 - thick)
            seg.Size = UDim2.fromOffset(math.ceil(segW) + 1, thick)
        else
            seg.Position = UDim2.fromOffset(x1, y2 - (idx + 1) * segH)
            seg.Size = UDim2.fromOffset(thick, math.ceil(segH) + 1)
        end
        seg.Visible = true
    end
end

local function layoutOutlines(obj, x1, y1, x2, y2, thick)
    local w = x2 - x1
    local h = y2 - y1
    local ot = BOX_OUTLINE_THICKNESS
    local alpha = 1 - (obj.fadeAlpha or 1)

    obj.outlineTop.Position = UDim2.fromOffset(x1 - ot, y1 - ot)
    obj.outlineTop.Size = UDim2.fromOffset(w + ot * 2, thick + ot * 2)
    obj.outlineTop.BackgroundTransparency = alpha
    obj.outlineTop.Visible = true

    obj.outlineBottom.Position = UDim2.fromOffset(x1 - ot, y2 - thick - ot)
    obj.outlineBottom.Size = UDim2.fromOffset(w + ot * 2, thick + ot * 2)
    obj.outlineBottom.BackgroundTransparency = alpha
    obj.outlineBottom.Visible = true

    obj.outlineLeft.Position = UDim2.fromOffset(x1 - ot, y1 - ot)
    obj.outlineLeft.Size = UDim2.fromOffset(thick + ot * 2, h + ot * 2)
    obj.outlineLeft.BackgroundTransparency = alpha
    obj.outlineLeft.Visible = true

    obj.outlineRight.Position = UDim2.fromOffset(x2 - thick - ot, y1 - ot)
    obj.outlineRight.Size = UDim2.fromOffset(thick + ot * 2, h + ot * 2)
    obj.outlineRight.BackgroundTransparency = alpha
    obj.outlineRight.Visible = true
end

local function destroyBoxObj(obj)
    obj.outlineTop:Destroy()
    obj.outlineBottom:Destroy()
    obj.outlineLeft:Destroy()
    obj.outlineRight:Destroy()
    for _, seg in ipairs(obj.segments) do seg:Destroy() end
    obj.fillFrame:Destroy()
end

-- ─── MakeBox ─────────────────────────────────────────────────────────────────

function DrawingLibrary:MakeBox(targetOrProperties, properties)
    if type(targetOrProperties) == "table" then
        properties = targetOrProperties
        local box = makeFrame({
            Visible = properties.Visible or false,
            Color = properties.Color or WHITE,
            Transparency = properties.Transparency or 0,
            Position = properties.Position or UDim2.new(0, 0, 0, 0),
            Size = properties.Size or UDim2.fromOffset(100, 100),
            ZIndex = 10,
        })
        return AddDrawing({
            Object = box,
            UpdateVisible      = function(self, state) self.Object.Visible = state end,
            UpdateColor        = function(self, color) self.Object.BackgroundColor3 = color end,
            UpdateOutlineColor = function(self, c) end,
            Remove             = function(self) self.Object:Destroy() end,
        })
    end

    if type(targetOrProperties) ~= "string" then return end
    properties = properties or {}

    local isAll          = (string.lower(targetOrProperties) == "all")
    local specificPlayer = not isAll and Players:FindFirstChild(targetOrProperties) or nil

    local espObjects  = {}
    local connections = {}

    local function SetupPlayer(player)
        if player == LocalPlayer and not properties.ShowLocal then return end
        if not espObjects[player] then
            espObjects[player] = CreateBoxObjects(properties)
        end
    end

    local function RemovePlayer(player)
        local obj = espObjects[player]
        if not obj then return end
        destroyBoxObj(obj)
        espObjects[player] = nil
    end

    if isAll then
        for _, p in ipairs(Players:GetPlayers()) do SetupPlayer(p) end
        local jc = Players.PlayerAdded:Connect(SetupPlayer)
        local lc = Players.PlayerRemoving:Connect(RemovePlayer)
        table.insert(connections, jc); table.insert(self.ESPConnections, jc)
        table.insert(connections, lc); table.insert(self.ESPConnections, lc)
    elseif specificPlayer then
        SetupPlayer(specificPlayer)
    end
    TrackSubjects(self, targetOrProperties, properties, SetupPlayer)

    local allHidden = false
    local renderConn = RunService.RenderStepped:Connect(function(dt)
        if not properties.Visible then
            if not allHidden then
                for _, obj in pairs(espObjects) do fadeOutBox(obj, dt) end
                local anyAlive = false
                for _, obj in pairs(espObjects) do if not obj.hidden then anyAlive = true break end end
                if not anyAlive then allHidden = true end
            end
            return
        end
        allHidden = false

        local camPos       = Camera.CFrame.Position
        local maxDist      = properties.MaxDistance
        local thick        = properties.Thickness   or 1
        local baseColor    = properties.Color or WHITE
        local gradEnabled  = properties.Gradient == true
        local fillEnabled  = gradEnabled and (properties.Fill == true)
        local cornerGrad   = properties.CornerGradient == true
        local cornerSpeed  = properties.CornerGradientMovingSpeed or properties.MovingSpeed or 1
        local fillGradSpeed = properties.FillGradientMovingSpeed or 0
        local outlineColor = properties.OutlineColor or DARK

        for player, obj in pairs(espObjects) do
            if SubjectHidden(player) or shouldSkipPlayer(player, properties) then
                fadeOutBox(obj, dt); continue
            end

            local character = player.Character
            if maxDist then
                local root = character:FindFirstChild("HumanoidRootPart")
                if root and (camPos - root.Position).Magnitude > maxDist then
                    fadeOutBox(obj, dt); continue
                end
            end

            local pos, size, onScreen = GetDynamicBox(character, player)
            if not onScreen then fadeOutBox(obj, dt); continue end

            local skipVis, vis = evalVisibility(player, properties)
            if skipVis then fadeOutBox(obj, dt); continue end

            local color = baseColor
            if properties.VisibilityFn and properties.UseHiddenColor and not vis then
                color = properties.HiddenColor or Color3.fromRGB(255, 60, 60)
            end

            -- Fade in
            obj.fadeAlpha = math.min(1, (obj.fadeAlpha or 0) + dt / FADE_TIME)
            obj.hidden = false

            local x1 = math.floor(pos.X)
            local y1 = math.floor(pos.Y)
            local x2 = math.floor(pos.X + size.X)
            local y2 = math.floor(pos.Y + size.Y)

            setOutlineColors(obj, outlineColor)
            layoutOutlines(obj, x1, y1, x2, y2, thick)

            if cornerGrad and properties.GradientColors then
                obj.gradPhase = (obj.gradPhase or 0) + dt * cornerSpeed
                local phase = obj.gradPhase % 1
                layoutSegments(obj, x1, y1, x2, y2, thick, properties.GradientColors, phase)
            else
                layoutSegments(obj, x1, y1, x2, y2, thick, { color, color, color }, 0)
            end

            if fillEnabled then
                local ft = properties.FillTransparency or 0.5
                obj._ft = ft
                obj.fillFrame.Position = UDim2.fromOffset(x1, y1)
                obj.fillFrame.Size = UDim2.fromOffset(size.X, size.Y)
                obj.fillFrame.BackgroundTransparency = 1 - obj.fadeAlpha * (1 - ft)
                obj.fillFrame.Visible = true

                if fillGradSpeed > 0 then
                    obj.fillPhase = ((obj.fillPhase or 0) + dt * fillGradSpeed * 90) % 360
                    obj.fillGradient.Rotation = obj.fillPhase
                end

                local fgc = properties.FillGradientColors or properties.GradientColors
                if fgc then obj.fillGradient.Color = buildSequence(fgc) end
                obj.fillGradient.Enabled = true
            else
                obj.fillFrame.Visible = false
            end
        end
    end)
    table.insert(connections, renderConn)
    table.insert(self.ESPConnections, renderConn)

    local wrapper = {
        Objects = espObjects,

        UpdateVisible = function(self, state)
            properties.Visible = state
        end,

        UpdateColor             = function(self, c) properties.Color = c end,
        UpdateThickness         = function(self, t) properties.Thickness = t end,
        UpdateBoxStyle          = function(self, s) properties.BoxStyle = s end,
        UpdateTeammatesOnly     = function(self, s) properties.TeammatesOnly = s end,
        UpdateTeamCheck         = function(self, s) properties.IgnoreTeammates = s end,
        UpdateGradientSpeed     = function(self, s) properties.FillGradientMovingSpeed = s end,
        UpdateMovingSpeed       = function(self, s) properties.CornerGradientMovingSpeed = s end,
        UpdateGradientSpin      = function(self, s) properties.GradientSpin = s end,
        UpdateMaxDistance       = function(self, d) properties.MaxDistance = d end,
        UpdateVisibilityFn      = function(self, fn) properties.VisibilityFn   = fn end,
        UpdateVisibleOnly       = function(self, s)  properties.VisibleOnly    = s  end,
        UpdateHiddenOnly        = function(self, s)  properties.HiddenOnly     = s  end,
        UpdateHiddenColor       = function(self, c)  properties.HiddenColor    = c  end,
        UpdateUseHiddenColor    = function(self, s)  properties.UseHiddenColor = s  end,

        UpdateOutlineColor = function(self, c)
            properties.OutlineColor = c
            for _, obj in pairs(self.Objects) do setOutlineColors(obj, c) end
        end,

        UpdateFillTransparency = function(self, alpha)
            properties.FillTransparency = alpha
            for _, obj in pairs(self.Objects) do
                obj._ft = alpha
                obj.fillFrame.BackgroundTransparency = alpha
            end
        end,

        UpdateGradientColors = function(self, colors)
            properties.GradientColors = colors
            local seq = buildSequence(colors)
            for _, obj in pairs(self.Objects) do obj.fillGradient.Color = seq end
        end,

        UpdateGradientColor = function(self, index, newColor)
            local base = properties.GradientColors or DEFAULT_GRADIENT
            local newColors, seq = patchColor(base, index, newColor)
            properties.GradientColors = newColors
            for _, obj in pairs(self.Objects) do obj.fillGradient.Color = seq end
        end,

        UpdateGradient = function(self, state)
            properties.Gradient = state
            for _, obj in pairs(self.Objects) do
                obj.fillGradient.Enabled = state
                if not state then obj.fillFrame.Visible = false end
            end
        end,

        UpdateFill = function(self, state)
            properties.Fill = state
            if not state then
                for _, obj in pairs(self.Objects) do obj.fillFrame.Visible = false end
            end
        end,

        UpdateCornerGradient = function(self, state) properties.CornerGradient = state end,

        Remove = function(self)
            for _, conn in pairs(connections) do
                if conn.Disconnect then conn:Disconnect() end
            end
            for player, _ in pairs(self.Objects) do RemovePlayer(player) end
            self.Objects = {}
        end,
    }
    return AddDrawing(wrapper)
end

-- ─── MakeText ────────────────────────────────────────────────────────────────

function DrawingLibrary:MakeText(targetOrProperties, properties)
    if type(targetOrProperties) == "table" then
        properties = targetOrProperties
        local textObj = makeTextLabel({
            Visible = properties.Visible or false,
            Color = properties.Color or WHITE,
            Text = properties.Text or "Text",
            Size = properties.Size or 14,
            Center = properties.Center,
            Outline = properties.Outline,
            Position = properties.Position or UDim2.new(0, 0, 0, 0),
        })
        return AddDrawing({
            Object             = textObj,
            UpdateText         = function(self, v) self.Object.Text = tostring(v) end,
            UpdateSize         = function(self, v) self.Object.TextSize = v end,
            UpdateFont         = function(self, v)
                local fonts = { [0] = Enum.Font.Gotham, [1] = Enum.Font.GothamBold, [2] = Enum.Font.RobotoMono, [3] = Enum.Font.Code }
                self.Object.Font = fonts[v] or Enum.Font.RobotoMono
            end,
            UpdatePosition     = function(self, v)
                if typeof(v) == "Vector2" then
                    self.Object.Position = UDim2.fromOffset(v.X, v.Y)
                else
                    self.Object.Position = v
                end
            end,
            UpdateColor        = function(self, v) self.Object.TextColor3 = v end,
            UpdateOutlineColor = function(self, v) self.Object.TextStrokeColor3 = v end,
            UpdateVisible      = function(self, v) self.Object.Visible = v end,
            Remove             = function(self) self.Object:Destroy() end,
        })
    elseif type(targetOrProperties) == "string" then
        return self:_CreateDynamicESP(targetOrProperties, "Text", properties or {})
    end
end

-- ─── MakeName ────────────────────────────────────────────────────────────────

function DrawingLibrary:MakeName(targetOrProperties, properties)
    properties = properties or {}
    if type(targetOrProperties) == "string" then
        properties.Text = function(player) return player.Name end
    end
    return self:MakeText(targetOrProperties, properties)
end

-- ─── MakeLine ────────────────────────────────────────────────────────────────

function DrawingLibrary:MakeLine(targetOrProperties, properties)
    if type(targetOrProperties) == "table" then
        properties = targetOrProperties
        local lineFrame = makeFrame({
            Visible = properties.Visible or false,
            Color = properties.Color or WHITE,
            ZIndex = 10,
        })
        return AddDrawing({
            Object = lineFrame,
            UpdateVisible = function(self, state) self.Object.Visible = state end,
            UpdateColor   = function(self, color) self.Object.BackgroundColor3 = color end,
            Remove        = function(self) self.Object:Destroy() end,
        })
    elseif type(targetOrProperties) == "string" then
        return self:_CreateDynamicESP(targetOrProperties, "Line", properties or {})
    end
end

-- ─── Dynamic ESP (Text/Line per-player) ──────────────────────────────────────

function DrawingLibrary:_CreateDynamicESP(target, drawingType, properties)
    local isAll          = (string.lower(target) == "all")
    local specificPlayer = not isAll and Players:FindFirstChild(target) or nil
    local espObjects  = {}
    local connections = {}

    local function CreateDrawing()
        if drawingType == "Text" then
            return { obj = makeTextLabel({ Color = properties.Color or WHITE, Size = properties.Size or 14, Center = properties.Center, Outline = properties.Outline }), fadeAlpha = 0 }
        elseif drawingType == "Line" then
            return { obj = makeFrame({ Color = properties.Color or WHITE, ZIndex = 10 }), fadeAlpha = 0 }
        end
    end

    local function SetupPlayer(player)
        if player == LocalPlayer and not properties.ShowLocal then return end
        if not espObjects[player] then espObjects[player] = CreateDrawing() end
    end

    local function RemovePlayer(player)
        if espObjects[player] then espObjects[player].obj:Destroy(); espObjects[player] = nil end
    end

    if isAll then
        for _, p in ipairs(Players:GetPlayers()) do SetupPlayer(p) end
        local jc = Players.PlayerAdded:Connect(SetupPlayer)
        local lc = Players.PlayerRemoving:Connect(RemovePlayer)
        table.insert(connections, jc); table.insert(self.ESPConnections, jc)
        table.insert(connections, lc); table.insert(self.ESPConnections, lc)
    elseif specificPlayer then
        SetupPlayer(specificPlayer)
    end
    TrackSubjects(self, target, properties, SetupPlayer)

    local renderConn = RunService.RenderStepped:Connect(function(dt)
        for player, data in pairs(espObjects) do
            local obj = data.obj
            local shouldHide = false
            if not properties.Visible then shouldHide = true end
            if not shouldHide and SubjectHidden(player) then shouldHide = true end
            if not shouldHide and shouldSkipPlayer(player, properties) then shouldHide = true end

            local skipVis, vis = false, true
            if not shouldHide then
                skipVis, vis = evalVisibility(player, properties)
                if skipVis then shouldHide = true end
            end

            local character = not shouldHide and player.Character
            local pos, size, onScreen
            if character then
                pos, size, onScreen = GetDynamicBox(character, player)
                if not onScreen then shouldHide = true end
            else
                shouldHide = true
            end

            if shouldHide then
                data.fadeAlpha = math.max(0, data.fadeAlpha - dt / FADE_TIME)
                if data.fadeAlpha <= 0 then obj.Visible = false end
                if drawingType == "Text" then obj.TextTransparency = 1 - data.fadeAlpha; obj.TextStrokeTransparency = 1 - data.fadeAlpha * (properties.Outline ~= false and 1 or 0)
                elseif drawingType == "Line" then obj.BackgroundTransparency = 1 - data.fadeAlpha end
                continue
            end

            data.fadeAlpha = math.min(1, data.fadeAlpha + dt / FADE_TIME)

            local color = properties.Color or WHITE
            if properties.VisibilityFn and properties.UseHiddenColor and not vis then
                color = properties.HiddenColor or Color3.fromRGB(255, 60, 60)
            end

            local humanoid = character:FindFirstChild("Humanoid")

            if drawingType == "Text" then
                obj.Position = UDim2.fromOffset(pos.X + size.X / 2, pos.Y - 2)
                obj.AnchorPoint = Vector2.new(0.5, 1)

                local textContent = properties.Text or "Name"
                local finalStr, pathVal = "", nil

                if properties.Path then
                    if typeof(properties.Path) == "Instance" then
                        pathVal = properties.Path:IsA("ValueBase") and properties.Path.Value or properties.Path.Name
                    elseif type(properties.Path) == "string" then
                        pathVal = player:GetAttribute(properties.Path)
                        if pathVal == nil and character then pathVal = character:GetAttribute(properties.Path) end
                        if pathVal == nil then
                            local child = player:FindFirstChild(properties.Path) or (character and character:FindFirstChild(properties.Path))
                            if child and child:IsA("ValueBase") then pathVal = child.Value end
                        end
                    end
                end

                if type(textContent) == "function" then
                    finalStr = textContent(player, pathVal) or ""
                elseif type(textContent) == "string" then
                    if string.find(textContent, "[health]", 1, true) then
                        finalStr = string.gsub(textContent, "%[health%]", tostring(math.floor(humanoid.Health)))
                    elseif string.lower(textContent) == "health" then
                        finalStr = "HP: " .. tostring(math.floor(humanoid.Health))
                    else
                        finalStr = textContent
                    end
                    if pathVal ~= nil then
                        if string.find(finalStr, "{value}", 1, true) then
                            finalStr = string.gsub(finalStr, "{value}", tostring(pathVal))
                        else
                            finalStr = finalStr .. tostring(pathVal)
                        end
                    end
                else
                    finalStr = tostring(textContent)
                end

                obj.Text = finalStr
                obj.TextColor3 = color
                obj.TextTransparency = 1 - data.fadeAlpha
                obj.TextStrokeTransparency = 1 - data.fadeAlpha * (properties.Outline ~= false and 1 or 0)
                obj.Visible = true

            elseif drawingType == "Line" then
                local viewport = Camera.ViewportSize
                local fromPos = isSubject(player) and player:Origin() or properties.From or Vector2.new(viewport.X / 2, viewport.Y)
                local toPos = Vector2.new(pos.X + size.X / 2, pos.Y + size.Y)
                local dx = toPos.X - fromPos.X
                local dy = toPos.Y - fromPos.Y
                local len = math.sqrt(dx * dx + dy * dy)
                local angle = math.deg(math.atan2(dy, dx))

                obj.Size = UDim2.fromOffset(len, properties.Thickness or 1)
                obj.Position = UDim2.fromOffset(fromPos.X, fromPos.Y)
                obj.Rotation = angle
                obj.AnchorPoint = Vector2.new(0, 0.5)
                obj.BackgroundColor3 = color
                obj.BackgroundTransparency = 1 - data.fadeAlpha
                obj.Visible = true
            end
        end
    end)
    table.insert(connections, renderConn)
    table.insert(self.ESPConnections, renderConn)

    local wrapperData = {
        Objects = espObjects,
        UpdateVisible       = function(self, state) properties.Visible = state end,
        UpdateTeamCheck     = function(self, state) properties.IgnoreTeammates = state end,
        UpdateColor         = function(self, c) properties.Color = c end,
        UpdateText          = function(self, t) properties.Text  = t end,
        UpdateFont          = function(self, f) properties.Font  = f end,
        UpdateTeammatesOnly = function(self, s) properties.TeammatesOnly = s end,
        UpdateSize          = function(self, s) properties.Size  = s end,
        UpdateVisibilityFn  = function(self, fn) properties.VisibilityFn    = fn end,
        UpdateVisibleOnly   = function(self, s)  properties.VisibleOnly     = s  end,
        UpdateHiddenOnly    = function(self, s)  properties.HiddenOnly      = s  end,
        UpdateHiddenColor   = function(self, c)  properties.HiddenColor     = c  end,
        UpdateUseHiddenColor = function(self, s) properties.UseHiddenColor  = s  end,
        UpdateOutlineColor  = function(self, c) properties.OutlineColor = c end,
        Remove = function(self)
            for _, conn in pairs(connections) do if conn.Disconnect then conn:Disconnect() end end
            for _, data in pairs(self.Objects) do data.obj:Destroy() end
            self.Objects = {}
        end,
    }
    local wrapper = setmetatable(wrapperData, {
        __index = function(_, k)
            if k == "From" then return properties.From
            elseif k == "To" then return properties.To
            end
        end,
        __newindex = function(_, k, v)
            if k == "From" then properties.From = v
            elseif k == "To" then properties.To = v
            else rawset(wrapperData, k, v)
            end
        end,
    })
    return AddDrawing(wrapper)
end

-- ─── MakeSkeleton ────────────────────────────────────────────────────────────

local SKELETON_LIMBS = {
    { "LeftUpperArm",  "LeftLowerArm" },
    { "LeftLowerArm",  "LeftHand" },
    { "RightUpperArm", "RightLowerArm" },
    { "RightLowerArm", "RightHand" },
    { "LeftUpperLeg",  "LeftLowerLeg" },
    { "LeftLowerLeg",  "LeftFoot" },
    { "RightUpperLeg", "RightLowerLeg" },
    { "RightLowerLeg", "RightFoot" },
    { "UpperTorso",    "LeftUpperArm" },
    { "UpperTorso",    "RightUpperArm" },
    { "UpperTorso",    "Head" },
    { "LowerTorso",    "LeftUpperLeg" },
    { "LowerTorso",    "RightUpperLeg" },
    { "UpperTorso",    "LowerTorso" },
    { "Torso",    "Left Arm" },
    { "Torso",    "Right Arm" },
    { "Torso",    "Left Leg" },
    { "Torso",    "Right Leg" },
    { "Torso",    "Head" },
}

function DrawingLibrary:MakeSkeleton(target, properties)
    properties = properties or {}
    if type(target) ~= "string" then return end

    local isAll          = (string.lower(target) == "all")
    local specificPlayer = not isAll and Players:FindFirstChild(target) or nil
    local espObjects  = {}
    local connections = {}

    local function CreateSkeletonLines()
        local lines = {}
        local outlines = {}
        for i = 1, #SKELETON_LIMBS do
            local outline = makeFrame({ Color = properties.OutlineColor or DARK, ZIndex = 11 })
            outline.Visible = false
            outlines[i] = outline
            local line = makeFrame({ Color = properties.Color or WHITE, ZIndex = 12 })
            line.Visible = false
            lines[i] = line
        end
        return { lines = lines, outlines = outlines, hidden = true, fadeAlpha = 0 }
    end

    local function SetupPlayer(player)
        if player == LocalPlayer and not properties.ShowLocal then return end
        if not espObjects[player] then espObjects[player] = CreateSkeletonLines() end
    end

    local function RemovePlayer(player)
        local obj = espObjects[player]
        if not obj then return end
        for _, l in ipairs(obj.lines) do l:Destroy() end
        for _, o in ipairs(obj.outlines) do o:Destroy() end
        espObjects[player] = nil
    end

    if isAll then
        for _, p in ipairs(Players:GetPlayers()) do SetupPlayer(p) end
        local jc = Players.PlayerAdded:Connect(SetupPlayer)
        local lc = Players.PlayerRemoving:Connect(RemovePlayer)
        table.insert(connections, jc); table.insert(self.ESPConnections, jc)
        table.insert(connections, lc); table.insert(self.ESPConnections, lc)
    elseif specificPlayer then
        SetupPlayer(specificPlayer)
    end
    TrackSubjects(self, target, properties, SetupPlayer)

    local allHidden = false
    local renderConn = RunService.RenderStepped:Connect(function(dt)
        if not properties.Visible then
            if not allHidden then
                for _, obj in pairs(espObjects) do
                    obj.fadeAlpha = math.max(0, obj.fadeAlpha - dt / FADE_TIME)
                    if obj.fadeAlpha <= 0 then
                        for _, l in ipairs(obj.lines) do l.Visible = false end
                        for _, o in ipairs(obj.outlines) do o.Visible = false end
                        obj.hidden = true
                    else
                        for _, l in ipairs(obj.lines) do l.BackgroundTransparency = 1 - obj.fadeAlpha end
                        for _, o in ipairs(obj.outlines) do o.BackgroundTransparency = 1 - obj.fadeAlpha end
                    end
                end
                local anyAlive = false
                for _, obj in pairs(espObjects) do if not obj.hidden then anyAlive = true break end end
                if not anyAlive then allHidden = true end
            end
            return
        end
        allHidden = false

        local thick = properties.Thickness or 1
        local outlineThick = thick + 2
        local color = properties.Color or WHITE
        local outlineColor = properties.OutlineColor or DARK
        local camPos = Camera.CFrame.Position
        local maxDist = properties.MaxDistance

        for player, obj in pairs(espObjects) do
            local shouldHide = false
            if SubjectHidden(player) or shouldSkipPlayer(player, properties) then shouldHide = true end

            local character = not shouldHide and player.Character
            if not character then shouldHide = true end

            if not shouldHide and maxDist then
                local root = character:FindFirstChild("HumanoidRootPart")
                if root and (camPos - root.Position).Magnitude > maxDist then shouldHide = true end
            end

            local skipVis, vis = false, true
            if not shouldHide then
                skipVis, vis = evalVisibility(player, properties)
                if skipVis then shouldHide = true end
            end

            if shouldHide then
                obj.fadeAlpha = math.max(0, obj.fadeAlpha - dt / FADE_TIME)
                if obj.fadeAlpha <= 0 then
                    if not obj.hidden then
                        for _, l in ipairs(obj.lines) do l.Visible = false end
                        for _, o in ipairs(obj.outlines) do o.Visible = false end
                        obj.hidden = true
                    end
                else
                    for _, l in ipairs(obj.lines) do l.BackgroundTransparency = 1 - obj.fadeAlpha end
                    for _, o in ipairs(obj.outlines) do o.BackgroundTransparency = 1 - obj.fadeAlpha end
                end
                continue
            end

            local drawColor = color
            if properties.VisibilityFn and properties.UseHiddenColor and not vis then
                drawColor = properties.HiddenColor or Color3.fromRGB(255, 60, 60)
            end

            obj.fadeAlpha = math.min(1, obj.fadeAlpha + dt / FADE_TIME)
            obj.hidden = false

            for i, pair in ipairs(SKELETON_LIMBS) do
                local line = obj.lines[i]
                local outline = obj.outlines[i]
                local partA = character:FindFirstChild(pair[1])
                local partB = character:FindFirstChild(pair[2])

                if not partA or not partB then
                    line.Visible = false
                    outline.Visible = false
                    continue
                end

                local spA, onA = Project(player, partA.Position)
                local spB, onB = Project(player, partB.Position)

                if not onA or not onB then
                    line.Visible = false
                    outline.Visible = false
                    continue
                end

                local dx = spB.X - spA.X
                local dy = spB.Y - spA.Y
                local len = math.sqrt(dx * dx + dy * dy)
                local angle = math.deg(math.atan2(dy, dx))
                local alpha = 1 - obj.fadeAlpha

                outline.Size = UDim2.fromOffset(len + 2, outlineThick)
                outline.Position = UDim2.fromOffset(spA.X - 1, spA.Y)
                outline.Rotation = angle
                outline.AnchorPoint = Vector2.new(0, 0.5)
                outline.BackgroundColor3 = outlineColor
                outline.BackgroundTransparency = alpha
                outline.Visible = true

                line.Size = UDim2.fromOffset(len, thick)
                line.Position = UDim2.fromOffset(spA.X, spA.Y)
                line.Rotation = angle
                line.AnchorPoint = Vector2.new(0, 0.5)
                line.BackgroundColor3 = drawColor
                line.BackgroundTransparency = alpha
                line.Visible = true
            end
        end
    end)
    table.insert(connections, renderConn)
    table.insert(self.ESPConnections, renderConn)

    local wrapper = {
        Objects = espObjects,
        UpdateVisible       = function(self, state) properties.Visible = state end,
        UpdateColor         = function(self, c) properties.Color = c end,
        UpdateThickness     = function(self, t) properties.Thickness = t end,
        UpdateOutlineColor  = function(self, c) properties.OutlineColor = c end,
        UpdateTeamCheck     = function(self, s) properties.IgnoreTeammates = s end,
        UpdateTeammatesOnly = function(self, s) properties.TeammatesOnly = s end,
        UpdateMaxDistance    = function(self, d) properties.MaxDistance = d end,
        UpdateVisibilityFn  = function(self, fn) properties.VisibilityFn = fn end,
        UpdateVisibleOnly   = function(self, s) properties.VisibleOnly = s end,
        UpdateHiddenOnly    = function(self, s) properties.HiddenOnly = s end,
        UpdateHiddenColor   = function(self, c) properties.HiddenColor = c end,
        UpdateUseHiddenColor = function(self, s) properties.UseHiddenColor = s end,
        Remove = function(self)
            for _, conn in pairs(connections) do if conn.Disconnect then conn:Disconnect() end end
            for player, _ in pairs(self.Objects) do RemovePlayer(player) end
            self.Objects = {}
        end,
    }
    return AddDrawing(wrapper)
end

-- ─── MakeHighlight ───────────────────────────────────────────────────────────

function DrawingLibrary:MakeHighlight(targetOrProperties, properties)
    if type(targetOrProperties) == "table" then
        properties = targetOrProperties
        local hl = Instance.new("Highlight")
        hl.Adornee             = properties.Adornee or nil
        hl.Parent              = properties.Parent or _guiRoot
        hl.FillColor           = properties.FillColor or WHITE
        hl.OutlineColor        = properties.OutlineColor or WHITE
        hl.FillTransparency    = properties.FillTransparency or 0.5
        hl.OutlineTransparency = properties.OutlineTransparency or 0
        hl.DepthMode           = properties.DepthMode or Enum.HighlightDepthMode.AlwaysOnTop
        hl.Enabled             = properties.Enabled == nil and true or properties.Enabled
        return AddInstance({ Object = hl, Remove = function(self) self.Object:Destroy() end })
    elseif type(targetOrProperties) == "string" then
        local target      = targetOrProperties
        properties        = properties or {}
        local isAll       = (string.lower(target) == "all")
        local highlights  = {}
        local connections = {}
        local hs = setmetatable({}, { __mode = "k" })

        local function SetupHighlight(player)
            if player == LocalPlayer and not properties.ShowLocal then return end
            local function onCharAdded(char)
                local old = highlights[player]
                if old then old:Destroy() end
                local hl = Instance.new("Highlight")
                hl.Adornee             = char
                hl.Parent              = properties.Parent or _guiRoot
                hl.FillColor           = properties.FillColor or WHITE
                hl.OutlineColor        = properties.OutlineColor or WHITE
                hl.FillTransparency    = properties.FillTransparency or 0.5
                hl.OutlineTransparency = properties.OutlineTransparency or 0
                hl.DepthMode           = properties.DepthMode or Enum.HighlightDepthMode.AlwaysOnTop
                hl.Enabled             = properties.Enabled == nil and true or properties.Enabled
                highlights[player]     = hl
            end
            if player.Character then onCharAdded(player.Character) end
            local conn = player.CharacterAdded:Connect(onCharAdded)
            table.insert(connections, conn)
            table.insert(self.ESPConnections, conn)
        end

        if isAll then
            for _, p in ipairs(Players:GetPlayers()) do SetupHighlight(p) end
            local jc = Players.PlayerAdded:Connect(SetupHighlight)
            table.insert(connections, jc); table.insert(self.ESPConnections, jc)
            local lc = Players.PlayerRemoving:Connect(function(p) local hl = highlights[p]; if hl then hl:Destroy(); highlights[p] = nil end end)
            table.insert(connections, lc); table.insert(self.ESPConnections, lc)
        else
            local sp = Players:FindFirstChild(target)
            if sp then SetupHighlight(sp) end
        end

        local allOff = false
        local renderConn = RunService.RenderStepped:Connect(function()
            local globalOn = properties.Enabled == nil and true or properties.Enabled
            if not globalOn then
                if not allOff then
                    for _, hl in pairs(highlights) do if hl and hl.Parent then hl.Enabled = false end end
                    allOff = true
                end
                return
            end
            allOff = false

            local camPos  = Camera.CFrame.Position
            local maxDist = properties.MaxDistance
            local myTeam  = LocalPlayer.Team

            for player, hl in pairs(highlights) do
                if not (hl and hl.Parent) then continue end
                local sh = hs[hl]; if not sh then sh = {}; hs[hl] = sh end

                local enabled = true
                local team = player.Team
                if properties.IgnoreTeammates and team == myTeam and team ~= nil then enabled = false end
                if enabled and maxDist then
                    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
                    if root and (camPos - root.Position).Magnitude > maxDist then enabled = false end
                end

                local vis = true
                if enabled and properties.VisibilityFn then
                    vis = properties.VisibilityFn(player)
                    if properties.VisibleOnly and not vis then enabled = false end
                    if properties.HiddenOnly  and vis     then enabled = false end
                end

                if enabled then
                    local fc, oc
                    if properties.TeamColors then
                        fc = (team and properties.TeamColors[team.Name]) or properties.TeamColors.Default or WHITE; oc = fc
                    elseif properties.VisibilityFn and properties.UseHiddenColor and not vis then
                        fc = properties.HiddenColor or Color3.fromRGB(255, 60, 60); oc = properties.HiddenOutlineColor or sh.oc or hl.OutlineColor
                    else
                        fc = properties.FillColor or sh.fc or hl.FillColor; oc = properties.OutlineColor or sh.oc or hl.OutlineColor
                    end
                    if sh.fc ~= fc then sh.fc = fc; hl.FillColor = fc end
                    if sh.oc ~= oc then sh.oc = oc; hl.OutlineColor = oc end
                    local ft = properties.FillTransparency
                    if ft ~= nil and sh.ft ~= ft then sh.ft = ft; hl.FillTransparency = ft end
                    local ot = properties.OutlineTransparency
                    if ot ~= nil and sh.ot ~= ot then sh.ot = ot; hl.OutlineTransparency = ot end
                end
                if sh.en ~= enabled then sh.en = enabled; hl.Enabled = enabled end
            end
        end)
        table.insert(connections, renderConn); table.insert(self.ESPConnections, renderConn)

        local wrapper = {
            UpdateVisible = function(self, state) properties.Enabled = state; table.clear(hs); for _, hl in pairs(highlights) do hl.Enabled = state end end,
            UpdateColor = function(self, c) properties.FillColor = c; table.clear(hs); for _, hl in pairs(highlights) do hl.FillColor = c end end,
            UpdateOutlineColor = function(self, c) properties.OutlineColor = c; table.clear(hs); for _, hl in pairs(highlights) do hl.OutlineColor = c end end,
            UpdateTeamCheck   = function(self, s) properties.IgnoreTeammates = s end,
            UpdateMaxDistance = function(self, d) properties.MaxDistance = d end,
            UpdateTeamColors  = function(self, colors)
                properties.TeamColors = colors; table.clear(hs)
                for player, hl in pairs(highlights) do
                    local t = player.Team; local c = (t and colors[t.Name]) or colors.Default or WHITE
                    hl.FillColor = c; hl.OutlineColor = c
                end
            end,
            UpdateVisibilityFn = function(self, fn) properties.VisibilityFn = fn end,
            UpdateVisibleOnly  = function(self, s) properties.VisibleOnly = s end,
            UpdateHiddenOnly   = function(self, s) properties.HiddenOnly = s end,
            UpdateFillTransparency = function(self, a) properties.FillTransparency = a; table.clear(hs); for _, hl in pairs(highlights) do if hl and hl.Parent then hl.FillTransparency = a end end end,
            UpdateOutlineTransparency = function(self, a) properties.OutlineTransparency = a; table.clear(hs); for _, hl in pairs(highlights) do if hl and hl.Parent then hl.OutlineTransparency = a end end end,
            UpdateUseHiddenColor    = function(self, s) properties.UseHiddenColor    = s end,
            UpdateHiddenColor       = function(self, c) properties.HiddenColor       = c end,
            UpdateHiddenOutlineColor = function(self, c) properties.HiddenOutlineColor = c end,
            UpdateDepthMode = function(self, mode) properties.DepthMode = mode; for _, hl in pairs(highlights) do if hl and hl.Parent then hl.DepthMode = mode end end end,
            Remove = function() for _, conn in pairs(connections) do if conn.Disconnect then conn:Disconnect() end end; for _, hl in pairs(highlights) do if hl and hl.Parent then hl:Destroy() end end; highlights = {} end,
        }
        return AddInstance(wrapper)
    end
end

-- ─── MakeCircle ──────────────────────────────────────────────────────────────

function DrawingLibrary:MakeCircle(properties)
    properties = properties or {}
    local radius = properties.Radius or 50

    local frame = Instance.new("Frame")
    frame.BorderSizePixel = 0
    frame.BackgroundColor3 = WHITE
    frame.BackgroundTransparency = 1
    frame.Size = UDim2.fromOffset(radius * 2, radius * 2)
    frame.Position = properties.Position and UDim2.fromOffset(properties.Position.X - radius, properties.Position.Y - radius) or UDim2.new(0, 0, 0, 0)
    frame.Visible = properties.Visible or false
    frame.ZIndex = 10
    frame.Parent = _espGui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(1, 0)
    corner.Parent = frame

    local stroke = Instance.new("UIStroke")
    stroke.Color = properties.Color or WHITE
    stroke.Thickness = properties.Thickness or 1
    stroke.Parent = frame

    -- Corner gradient on stroke via UIGradient
    local gradColors = properties.GradientColors or DEFAULT_GRADIENT
    local strokeGrad = Instance.new("UIGradient")
    strokeGrad.Color = buildSequence(gradColors)
    strokeGrad.Parent = stroke

    if properties.Filled then
        frame.BackgroundTransparency = 0
    end

    local gradPhase = 0

    local circObj = {
        Object = frame, Stroke = stroke, StrokeGrad = strokeGrad,
        Connection = nil,
        UpdateVisible = function(self, v) self.Object.Visible = v end,
        UpdateColor = function(self, c) self.Stroke.Color = c end,
        UpdateGradientColors = function(self, colors) properties.GradientColors = colors; self.StrokeGrad.Color = buildSequence(colors) end,
        UpdateMovingSpeed = function(self, s) properties.MovingSpeed = s end,
        UpdateCornerGradient = function(self, state) properties.CornerGradient = state; self.StrokeGrad.Enabled = state end,
        Remove = function(self)
            if self.Connection then self.Connection:Disconnect() end
            self.Object:Destroy()
        end,
    }

    if properties.CornerGradient == true then
        circObj.Connection = RunService.RenderStepped:Connect(function(dt)
            local speed = properties.MovingSpeed or 1
            gradPhase = (gradPhase + dt * speed) % 1
            strokeGrad.Offset = Vector2.new(gradPhase * 2 - 1, 0)
        end)
    end

    return AddDrawing(circObj)
end

-- ─── MakeFov ─────────────────────────────────────────────────────────────────

function DrawingLibrary:MakeFov(properties)
    properties = properties or {}
    local radius = properties.Radius or 100
    local defaultColors = properties.GradientColors or DEFAULT_GRADIENT

    local fovFrame = Instance.new("Frame")
    fovFrame.BorderSizePixel = 0
    fovFrame.BackgroundColor3 = WHITE
    fovFrame.BackgroundTransparency = 1
    fovFrame.Size = UDim2.fromOffset(radius * 2, radius * 2)
    fovFrame.Visible = properties.Visible or false
    fovFrame.ZIndex = 5
    fovFrame.Parent = _espGui

    local fovCorner = Instance.new("UICorner"); fovCorner.CornerRadius = UDim.new(1, 0); fovCorner.Parent = fovFrame

    local fovStroke = Instance.new("UIStroke")
    fovStroke.Color = properties.Color or WHITE
    fovStroke.Thickness = properties.Thickness or 1
    fovStroke.Parent = fovFrame

    -- Corner gradient on stroke
    local strokeGrad = Instance.new("UIGradient")
    strokeGrad.Color = buildSequence(defaultColors)
    strokeGrad.Enabled = properties.CornerGradient == true
    strokeGrad.Parent = fovStroke

    local outlineFrame = Instance.new("Frame")
    outlineFrame.BorderSizePixel = 0
    outlineFrame.BackgroundTransparency = 1
    outlineFrame.Size = UDim2.fromOffset(radius * 2 + 4, radius * 2 + 4)
    outlineFrame.Visible = properties.Visible or false
    outlineFrame.ZIndex = 4
    outlineFrame.Parent = _espGui

    local outlineCorner = Instance.new("UICorner"); outlineCorner.CornerRadius = UDim.new(1, 0); outlineCorner.Parent = outlineFrame
    local outlineStroke = Instance.new("UIStroke")
    outlineStroke.Color = properties.OutlineColor or DARK
    outlineStroke.Thickness = (properties.Thickness or 1) + 2
    outlineStroke.Parent = outlineFrame

    local fillFrame = Instance.new("Frame")
    fillFrame.BorderSizePixel = 0
    fillFrame.BackgroundColor3 = WHITE
    fillFrame.BackgroundTransparency = properties.FillTransparency or 0.7
    fillFrame.Size = UDim2.fromOffset(radius * 2, radius * 2)
    fillFrame.Visible = properties.Visible and (properties.Fill == true) or false
    fillFrame.ZIndex = 3
    fillFrame.Parent = _espGui

    local fillCorner = Instance.new("UICorner"); fillCorner.CornerRadius = UDim.new(1, 0); fillCorner.Parent = fillFrame
    local fovUIG = Instance.new("UIGradient"); fovUIG.Color = buildSequence(defaultColors); fovUIG.Parent = fillFrame

    local gradSpin = 0
    local cornerPhase = 0
    local last = {}

    local function findClosestOnScreenPos(refCenter)
        local best, bestDist = nil, math.huge
        for _, player in ipairs(Players:GetPlayers()) do
            if player == LocalPlayer then continue end
            if not (player.Character and player.Character:FindFirstChild("HumanoidRootPart")) then continue end
            if properties.IgnoreTeammates and player.Team == LocalPlayer.Team and player.Team ~= nil then continue end
            local humanoid = player.Character:FindFirstChild("Humanoid")
            if not (humanoid and humanoid.Health > 0) then continue end
            local targetPart = player.Character:FindFirstChild("Head") or player.Character:FindFirstChild("HumanoidRootPart")
            if not targetPart then continue end
            local pos, onScreen = Camera:WorldToViewportPoint(targetPart.Position)
            if onScreen then
                local dist = (Vector2.new(pos.X, pos.Y) - refCenter).Magnitude
                if dist < bestDist then bestDist = dist; best = Vector2.new(pos.X, pos.Y) end
            end
        end
        return best
    end

    local function findBarrelScreenPos()
        local char = LocalPlayer.Character; if not char then return nil end
        local tool = char:FindFirstChildOfClass("Tool"); local part
        if tool then part = tool:FindFirstChild("Muzzle", true) or tool:FindFirstChild("Barrel", true) or tool:FindFirstChildWhichIsA("BasePart", true) end
        part = part or char:FindFirstChild("HumanoidRootPart"); if not part then return nil end
        local pos, onScreen = Camera:WorldToViewportPoint(part.Position); if not onScreen then return nil end
        return Vector2.new(pos.X, pos.Y)
    end

    local fovObject = {
        Frame = fovFrame, Outline = outlineFrame, Fill = fillFrame,
        Gradient = fovUIG, Stroke = fovStroke, StrokeGrad = strokeGrad,
        Connection = nil,

        UpdateRadius = function(self, r)
            table.clear(last); properties.Radius = r
            fovFrame.Size = UDim2.fromOffset(r * 2, r * 2)
            outlineFrame.Size = UDim2.fromOffset(r * 2 + 4, r * 2 + 4)
            fillFrame.Size = UDim2.fromOffset(r * 2, r * 2)
        end,
        UpdateVisible = function(self, state)
            table.clear(last); properties.Visible = state
            fovFrame.Visible = state; outlineFrame.Visible = state
            fillFrame.Visible = state and (properties.Fill == true)
        end,
        UpdateColor = function(self, c) properties.Color = c; fovStroke.Color = c end,
        UpdateOutlineColor = function(self, c) properties.OutlineColor = c; outlineStroke.Color = c end,
        UpdateStickMode        = function(self, m) properties.StickMode        = m end,
        UpdateGradientSpeed    = function(self, s) properties.GradientSpeed    = s end,
        UpdateWallCheck        = function(self, s) properties.CheckWalls       = s end,
        UpdateTeamCheck        = function(self, s) properties.IgnoreTeammates  = s end,
        UpdateFillTransparency = function(self, a) properties.FillTransparency = a; fillFrame.BackgroundTransparency = a end,
        UpdateGradientColors   = function(self, c) properties.GradientColors = c; fovUIG.Color = buildSequence(c); strokeGrad.Color = buildSequence(c) end,
        UpdateGradientColor    = function(self, i, c)
            local base = properties.GradientColors or DEFAULT_GRADIENT
            local nc, seq = patchColor(base, i, c); properties.GradientColors = nc
            fovUIG.Color = seq; strokeGrad.Color = seq
        end,
        UpdateGradient = function(self, s) table.clear(last); properties.Gradient = s; fovUIG.Enabled = s; fillFrame.Visible = s and (properties.Fill == true) and (properties.Visible or false) end,
        UpdateFill = function(self, s) table.clear(last); properties.Fill = s; fillFrame.Visible = s and (properties.Gradient == true) and (properties.Visible or false) end,
        UpdateCornerGradient = function(self, s) properties.CornerGradient = s; strokeGrad.Enabled = s end,
        UpdateMovingSpeed = function(self, s) properties.MovingSpeed = s end,

        GetClosestPlayer = function(self)
            local closestPlayer, shortestDistance = nil, properties.Radius or 100
            local raycastParams
            if properties.CheckWalls and LocalPlayer.Character then
                raycastParams = RaycastParams.new(); raycastParams.FilterType = Enum.RaycastFilterType.Exclude
                raycastParams.FilterDescendantsInstances = {LocalPlayer.Character}
            end
            local vp = Camera.ViewportSize; local center = Vector2.new(vp.X / 2, vp.Y / 2)
            for _, player in ipairs(Players:GetPlayers()) do
                if player == LocalPlayer then continue end
                if not (player.Character and player.Character:FindFirstChild("HumanoidRootPart")) then continue end
                if properties.IgnoreTeammates and player.Team == LocalPlayer.Team and player.Team ~= nil then continue end
                local humanoid = player.Character:FindFirstChild("Humanoid")
                if not (humanoid and humanoid.Health > 0) then continue end
                local targetPart = player.Character:FindFirstChild("Head") or player.Character.HumanoidRootPart
                local pos, onScreen = Camera:WorldToViewportPoint(targetPart.Position)
                if onScreen then
                    local dist = (Vector2.new(pos.X, pos.Y) - center).Magnitude
                    if dist < shortestDistance then
                        if properties.CheckWalls and raycastParams and LocalPlayer.Character:FindFirstChild("Head") then
                            local headPos = LocalPlayer.Character.Head.Position
                            local result = workspace:Raycast(headPos, targetPart.Position - headPos, raycastParams)
                            if result and not result.Instance:IsDescendantOf(player.Character) then continue end
                        end
                        shortestDistance = dist; closestPlayer = player
                    end
                end
            end
            return closestPlayer
        end,

        Remove = function(self)
            if self.Connection then self.Connection:Disconnect(); self.Connection = nil end
            fovFrame:Destroy(); outlineFrame:Destroy(); fillFrame:Destroy()
        end,
    }

    fovObject.Connection = RunService.RenderStepped:Connect(function(dt)
        if not properties.Visible then
            if last.fv ~= false then last.fv = false; fillFrame.Visible = false end
            return
        end

        local vp = Camera.ViewportSize; local center = Vector2.new(vp.X / 2, vp.Y / 2)
        local stickMode = properties.StickMode
        if stickMode == "Target" then center = findClosestOnScreenPos(center) or center
        elseif stickMode == "Barrel" then center = findBarrelScreenPos() or center end

        local r = properties.Radius or 100
        local cx, cy = math.floor(center.X + 0.5), math.floor(center.Y + 0.5)
        if cx ~= last.cx or cy ~= last.cy or r ~= last.r then
            last.cx, last.cy, last.r = cx, cy, r
            fovFrame.Position = UDim2.fromOffset(cx - r, cy - r)
            outlineFrame.Position = UDim2.fromOffset(cx - r - 2, cy - r - 2)
            fillFrame.Position = UDim2.fromOffset(cx - r, cy - r)
        end

        local gradEnabled = properties.Gradient == true
        local fv = gradEnabled and (properties.Fill == true)
        if last.fv ~= fv then last.fv = fv; fillFrame.Visible = fv end
        if last.ge ~= gradEnabled then last.ge = gradEnabled; fovUIG.Enabled = gradEnabled end

        if gradEnabled and properties.GradientSpin == true then
            gradSpin = (gradSpin + dt * (properties.GradientSpeed or 90)) % 360
            fovUIG.Rotation = gradSpin
        end

        -- Corner gradient animation on stroke
        if properties.CornerGradient == true then
            local speed = properties.MovingSpeed or 1
            cornerPhase = (cornerPhase + dt * speed) % 1
            strokeGrad.Offset = Vector2.new(cornerPhase * 2 - 1, 0)
        end
    end)

    return AddDrawing(fovObject)
end

-- ─── MakeHealthBar ───────────────────────────────────────────────────────────

local DEFAULT_HP_GRADIENT = {
    Color3.fromRGB(255, 0,   0),
    Color3.fromRGB(255, 200, 0),
    Color3.fromRGB(0,   255, 0),
}

function DrawingLibrary:MakeHealthBar(target, properties)
    properties = properties or {}
    if type(target) ~= "string" then return end

    local isAll          = (string.lower(target) == "all")
    local specificPlayer = not isAll and Players:FindFirstChild(target) or nil

    local cachedSeq = buildSequence(properties.GradientColors or DEFAULT_HP_GRADIENT)
    local function refreshSeq() cachedSeq = buildSequence(properties.GradientColors or DEFAULT_HP_GRADIENT) end

    local barObjects  = {}
    local connections = {}

    -- BarType: "Gradient" (default) or "Solid"
    local function getBarType() return properties.BarType or "Gradient" end

    local function CreateBarForPlayer(player)
        if player == LocalPlayer and not properties.ShowLocal then return end
        if barObjects[player] then return end

        local bgFrame = makeFrame({ Color = properties.BackgroundColor or DARK, Transparency = properties.BackgroundAlpha or 0.5, ZIndex = 6 })
        local fillFrame = Instance.new("Frame")
        fillFrame.BorderSizePixel = 0
        fillFrame.BackgroundColor3 = properties.SolidColor or WHITE
        fillFrame.BackgroundTransparency = properties.BarTransparency or 0
        fillFrame.Visible = false; fillFrame.ZIndex = 7; fillFrame.Parent = _espGui

        local uig = Instance.new("UIGradient"); uig.Color = cachedSeq; uig.Rotation = 270; uig.Parent = fillFrame

        local distText = makeTextLabel({ Color = properties.DistanceColor or WHITE, Size = properties.DistanceSize or 13, ZIndex = 20 })
        local weapText = makeTextLabel({ Color = properties.WeaponColor or WHITE, Size = properties.WeaponSize or 13, ZIndex = 20 })

        barObjects[player] = {
            bgFrame = bgFrame, fillFrame = fillFrame, uig = uig,
            distText = distText, weapText = weapText,
            hidden = true, fadeAlpha = 0,
            displayFrac = 0,
        }
    end

    local function RemoveBarForPlayer(player)
        local obj = barObjects[player]; if not obj then return end
        obj.bgFrame:Destroy(); obj.fillFrame:Destroy(); obj.distText:Destroy(); obj.weapText:Destroy()
        barObjects[player] = nil
    end

    local function hideBarObj(obj, dt)
        obj.fadeAlpha = math.max(0, (obj.fadeAlpha or 1) - (dt or 0.016) / FADE_TIME)
        if obj.fadeAlpha <= 0 then
            if obj.hidden then return end
            obj.hidden = true
            obj.bgFrame.Visible = false; obj.fillFrame.Visible = false
            obj.distText.Visible = false; obj.weapText.Visible = false
        else
            obj.bgFrame.BackgroundTransparency = 1 - obj.fadeAlpha * (1 - (properties.BackgroundAlpha or 0.5))
            obj.fillFrame.BackgroundTransparency = 1 - obj.fadeAlpha * (1 - (properties.BarTransparency or 0))
        end
    end

    if isAll then
        for _, p in ipairs(Players:GetPlayers()) do CreateBarForPlayer(p) end
        local jc = Players.PlayerAdded:Connect(CreateBarForPlayer)
        local lc = Players.PlayerRemoving:Connect(RemoveBarForPlayer)
        table.insert(connections, jc); table.insert(self.ESPConnections, jc)
        table.insert(connections, lc); table.insert(self.ESPConnections, lc)
    elseif specificPlayer then
        CreateBarForPlayer(specificPlayer)
    end
    TrackSubjects(self, target, properties, CreateBarForPlayer)

    local allHidden = false
    local renderConn = RunService.RenderStepped:Connect(function(dt)
        if not properties.Visible then
            if not allHidden then
                for _, obj in pairs(barObjects) do hideBarObj(obj, dt) end
                local anyAlive = false
                for _, obj in pairs(barObjects) do if not obj.hidden then anyAlive = true break end end
                if not anyAlive then allHidden = true end
            end
            return
        end
        allHidden = false

        local worldCamPos = Camera.CFrame.Position
        local maxDist     = properties.MaxDistance
        local barW        = properties.BarWidth or 4
        local offset      = properties.Offset   or 6
        local barType     = getBarType()
        local gradEnabled = barType == "Gradient"

        for player, obj in pairs(barObjects) do
            if SubjectHidden(player) or shouldSkipPlayer(player, properties) then hideBarObj(obj, dt); continue end

            local character = player.Character
            if maxDist then
                local root = character:FindFirstChild("HumanoidRootPart")
                if root and (worldCamPos - root.Position).Magnitude > maxDist then hideBarObj(obj, dt); continue end
            end

            local pos, size, onScreen = GetDynamicBox(character, player)
            if not onScreen then hideBarObj(obj, dt); continue end

            local skipVis = evalVisibility(player, properties)
            if skipVis then hideBarObj(obj, dt); continue end

            -- Fade in
            obj.fadeAlpha = math.min(1, (obj.fadeAlpha or 0) + dt / FADE_TIME)
            obj.hidden = false

            local camPos = isSubject(player) and player:CameraPosition() or worldCamPos
            local humanoid = character:FindFirstChild("Humanoid")
            local bx = pos.X - offset - barW
            local by = pos.Y
            local bh = size.Y

            local maxHp = humanoid.MaxHealth > 0 and humanoid.MaxHealth or 100
            local targetFrac = math.clamp(humanoid.Health / maxHp, 0, 1)

            -- Smooth health bar animation
            obj.displayFrac = obj.displayFrac + (targetFrac - obj.displayFrac) * math.min(1, dt * LERP_SPEED)
            local barH = bh * obj.displayFrac

            local bgAlpha = 1 - obj.fadeAlpha * (1 - (properties.BackgroundAlpha or 0.5))
            local fillAlpha = 1 - obj.fadeAlpha * (1 - (properties.BarTransparency or 0))

            obj.bgFrame.Position = UDim2.fromOffset(bx - 1, by - 1)
            obj.bgFrame.Size     = UDim2.fromOffset(barW + 2, bh + 2)
            obj.bgFrame.BackgroundTransparency = bgAlpha
            obj.bgFrame.Visible  = true

            obj.fillFrame.Position = UDim2.fromOffset(bx, by + (bh - barH))
            obj.fillFrame.Size     = UDim2.fromOffset(barW, math.max(barH, 0))
            obj.fillFrame.BackgroundTransparency = fillAlpha
            obj.fillFrame.Visible  = true

            if barType == "Solid" then
                obj.uig.Enabled = false
                obj.fillFrame.BackgroundColor3 = properties.SolidColor or properties.Color or WHITE
            else
                obj.uig.Enabled = true
                if obj.seq ~= cachedSeq then obj.seq = cachedSeq; obj.uig.Color = cachedSeq end
            end

            if properties.ShowDistance then
                local root = character.PrimaryPart or character:FindFirstChild("HumanoidRootPart")
                local txt = (root and math.floor((camPos - root.Position).Magnitude) or 0) .. "m"
                obj.distText.Text = txt
                obj.distText.TextColor3 = properties.DistanceColor or WHITE
                obj.distText.TextSize = properties.DistanceSize or 13
                obj.distText.Position = UDim2.fromOffset(pos.X + size.X / 2, pos.Y + size.Y + 2)
                obj.distText.TextTransparency = 1 - obj.fadeAlpha
                obj.distText.Visible = true
            else
                obj.distText.Visible = false
            end

            if properties.ShowWeapon then
                local txt = "[" .. GetWeaponName(player, character, properties.WeaponPath) .. "]"
                obj.weapText.Text = txt
                obj.weapText.TextColor3 = properties.WeaponColor or WHITE
                obj.weapText.TextSize = properties.WeaponSize or 13
                local yOff = properties.ShowDistance and 16 or 2
                obj.weapText.Position = UDim2.fromOffset(pos.X + size.X / 2, pos.Y + size.Y + yOff)
                obj.weapText.TextTransparency = 1 - obj.fadeAlpha
                obj.weapText.Visible = true
            else
                obj.weapText.Visible = false
            end
        end
    end)
    table.insert(connections, renderConn); table.insert(self.ESPConnections, renderConn)

    local wrapper = {
        Objects = barObjects,
        UpdateVisible      = function(self, state) properties.Visible = state end,
        UpdateGradientColors = function(self, colors) properties.GradientColors = colors; refreshSeq(); for _, obj in pairs(self.Objects) do obj.uig.Color = cachedSeq end end,
        UpdateGradient     = function(self, state) properties.Gradient = state; for _, obj in pairs(self.Objects) do obj.uig.Enabled = state end end,
        UpdateGradientColor = function(self, i, c)
            local base = properties.GradientColors or DEFAULT_HP_GRADIENT
            local nc, seq = patchColor(base, i, c); properties.GradientColors = nc; cachedSeq = seq
            for _, obj in pairs(self.Objects) do obj.uig.Color = seq end
        end,
        UpdateBarTransparency = function(self, a) properties.BarTransparency = a end,
        UpdateBackgroundAlpha = function(self, a) properties.BackgroundAlpha = a end,
        UpdateBackgroundColor = function(self, c) properties.BackgroundColor = c; for _, obj in pairs(self.Objects) do obj.bgFrame.BackgroundColor3 = c end end,
        UpdateBarWidth      = function(self, w) properties.BarWidth = w end,
        UpdateOffset        = function(self, o) properties.Offset = o end,
        UpdateTeammatesOnly = function(self, s) properties.TeammatesOnly = s end,
        UpdateTeamCheck     = function(self, s) properties.IgnoreTeammates = s end,
        UpdateMaxDistance   = function(self, d) properties.MaxDistance = d end,
        UpdateVisibilityFn  = function(self, fn) properties.VisibilityFn = fn end,
        UpdateVisibleOnly   = function(self, s) properties.VisibleOnly = s end,
        UpdateHiddenOnly    = function(self, s) properties.HiddenOnly = s end,
        UpdateShowDistance  = function(self, s) properties.ShowDistance = s end,
        UpdateShowWeapon    = function(self, s) properties.ShowWeapon = s end,
        UpdateBarType       = function(self, t) properties.BarType = t end,
        UpdateSolidColor    = function(self, c) properties.SolidColor = c end,
        Remove = function(self)
            for _, conn in pairs(connections) do if conn.Disconnect then conn:Disconnect() end end
            for player, _ in pairs(self.Objects) do RemoveBarForPlayer(player) end
        end,
    }
    return AddDrawing(wrapper)
end

return DrawingLibrary
