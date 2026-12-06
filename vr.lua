--===========================================
-- service for idk
-- ==========================================
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera

-- ==========================================
-- notify if ts is FE or not
-- ==========================================
local function notify(title, text, duration)
    task.spawn(function()
        pcall(function()
            StarterGui:SetCore("SendNotification", {
                Title = title,
                Text = text,
                Duration = duration or 4
            })
        end)
    end)
end

-- ==========================================
-- notify if ts is FE or not
-- ==========================================
local function notify(title, text, duration)
    task.spawn(function()
        pcall(function()
            StarterGui:SetCore("SendNotification", {
                Title = title,
                Text = text,
                Duration = duration or 4
            })
        end)
    end)
end

-- ==========================================
-- nexus finder
-- ==========================================
local function scanNexusEnvironment()
    local nexus = ReplicatedStorage:FindFirstChild("NexusVRCharacterModel")
    if not nexus then
        notify("NexusVR Status", "WARNING: 'NexusVRCharacterModel' missing in ReplicatedStorage!", 6)
        return false, nil, nil
    end
    
    local updateRemote = nexus:FindFirstChild("UpdateInputs")
    local replicationRemote = nexus:FindFirstChild("ReplicationReady")
    if not updateRemote or not replicationRemote then
        notify("NexusVR Status", "WARNING: Missing RemoteEvents inside NexusVR!", 6)
        return false, nil, nil
    end
    
    -- FIX: Acknowledge that object existence does not prove server replication compatibility
    notify("NexusVR Scanner", "Nexus objects detected; replication not verified.", 4)
    return true, updateRemote, replicationRemote
end

local isFE, updateInputsRemote, replicationReadyRemote = scanNexusEnvironment()

-- NOTE: Firing this does not guarantee the server will acknowledge or process it.
if replicationReadyRemote then replicationReadyRemote:FireServer() end

-- ==========================================
-- arms
-- ==========================================
local leftJoyMove = Vector2.new(0, 0)
local rightJoyMove = Vector2.new(0, 0)
local leftZMove = 0
local rightZMove = 0

local leftTiltPitch = 0
local rightTiltPitch = 0

local leftDragging = false
local rightDragging = false

-- Config States
local showLocalPOV = false
local reachMultiplier = 1.0
local mouseEmulationMode = true
local isCrouched = false
local uiGhostMode = false

-- Simultaneous Multi-Key Control Tracking
local activeKeys = {
    LeftArm = false,   -- Held 'Q'
    RightArm = false   -- Held 'E'
}
local leftMouseStartPos = Vector2.new(0, 0)
local rightMouseStartPos = Vector2.new(0, 0)

-- Controller Input States
local controllerInputs = {
    LeftTrigger = false, LeftGrip = false,
    RightTrigger = false, RightGrip = false,
    ButtonA = false, ButtonB = false, ButtonX = false, ButtonY = false,
}

local lastSendTime = 0
local SEND_INTERVAL = 1 / 30 
local headCF = CFrame.new()
local leftHandCF = CFrame.new()
local rightHandCF = CFrame.new()

-- UI Parent Security Setup
local parentGui
local success, coreGui = pcall(function() return game:GetService("CoreGui") end)
if gethui then
    parentGui = gethui()
elseif success and coreGui and coreGui:FindFirstChild("RobloxGui") then
    parentGui = coreGui:FindFirstChild("RobloxGui")
else
    parentGui = player:WaitForChild("PlayerGui")
end

if parentGui:FindFirstChild("NexusVR_Suite") then
    parentGui["NexusVR_Suite"]:Destroy()
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "NexusVR_Suite"
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 99999
screenGui.IgnoreGuiInset = true
screenGui.Parent = parentGui

local joystickFrames = {}

-- ==========================================
-- 2. gui
-- ==========================================

local function addCorner(parent, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius or 8)
    corner.Parent = parent
    return corner
end

local function addStroke(parent, color, thickness)
    local stroke = Instance.new("UIStroke")
    stroke.Color = color or Color3.fromRGB(60, 60, 75)
    stroke.Thickness = thickness or 1
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = parent
    return stroke
end

local function makeDraggable(frame, handle)
    local dragging, dragStart, startPos
    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = frame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end)
end

-- Draggable Settings Main Window
local settingsWindow = Instance.new("Frame")
settingsWindow.Name = "SettingsWindow"
settingsWindow.Size = UDim2.new(0, 310, 0, 350)
settingsWindow.Position = UDim2.new(0.5, -155, 0.5, -175)
settingsWindow.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
settingsWindow.BackgroundTransparency = 0.05
settingsWindow.Visible = false
settingsWindow.Parent = screenGui
addCorner(settingsWindow, 12)
addStroke(settingsWindow, Color3.fromRGB(0, 170, 255), 1.5)

local winHeader = Instance.new("TextButton")
winHeader.Name = "Header"
winHeader.Size = UDim2.new(1, 0, 0, 42)
winHeader.BackgroundColor3 = Color3.fromRGB(26, 26, 36)
winHeader.TextColor3 = Color3.fromRGB(255, 255, 255)
winHeader.Text = "NEXUS VR PANEL"
winHeader.Font = Enum.Font.GothamBold
winHeader.TextSize = 12
winHeader.Parent = settingsWindow
addCorner(winHeader, 12)
makeDraggable(settingsWindow, winHeader)

local containerScroll = Instance.new("ScrollingFrame")
containerScroll.Size = UDim2.new(1, -16, 1, -52)
containerScroll.Position = UDim2.new(0, 8, 0, 46)
containerScroll.BackgroundTransparency = 1
containerScroll.BorderSizePixel = 0
containerScroll.ScrollBarThickness = 4
containerScroll.ScrollBarImageColor3 = Color3.fromRGB(0, 170, 255)
containerScroll.Parent = settingsWindow

local listLayout = Instance.new("UIListLayout")
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Padding = UDim.new(0, 8)
listLayout.Parent = containerScroll

containerScroll.CanvasSize = UDim2.new(0, 0, 0, 310)

local function createSettingToggle(text, layoutOrder, defaultActive, callback)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -6, 0, 38)
    btn.BackgroundColor3 = defaultActive and Color3.fromRGB(0, 140, 220) or Color3.fromRGB(28, 28, 38)
    btn.TextColor3 = defaultActive and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(220, 220, 230)
    btn.Text = text
    btn.Font = Enum.Font.GothamSemibold
    btn.TextSize = 12
    btn.LayoutOrder = layoutOrder
    btn.Parent = containerScroll
    addCorner(btn, 8)
    local btnStroke = addStroke(btn, defaultActive and Color3.fromRGB(0, 200, 255) or Color3.fromRGB(45, 45, 60), 1)

    btn.MouseButton1Click:Connect(function()
        local active = callback(btn)
        btn.BackgroundColor3 = active and Color3.fromRGB(0, 140, 220) or Color3.fromRGB(28, 28, 38)
        btnStroke.Color = active and Color3.fromRGB(0, 200, 255) or Color3.fromRGB(45, 45, 60)
        btn.TextColor3 = active and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(220, 220, 230)
    end)
    return btn
end

-- Open Settings Button
local openSettingsBtn = Instance.new("TextButton")
openSettingsBtn.Size = UDim2.new(0, 110, 0, 34)
openSettingsBtn.Position = UDim2.new(0.5, -55, 0, 12)
openSettingsBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 30)
openSettingsBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
openSettingsBtn.Text = "Menu"
openSettingsBtn.Font = Enum.Font.GothamBold
openSettingsBtn.TextSize = 12
openSettingsBtn.Parent = screenGui
addCorner(openSettingsBtn, 8)
addStroke(openSettingsBtn, Color3.fromRGB(0, 170, 255), 1)

openSettingsBtn.MouseButton1Click:Connect(function()
    settingsWindow.Visible = not settingsWindow.Visible
end)

-- ==========================================
-- broken pov
-- ==========================================
-- F.
local povFrame = Instance.new("ViewportFrame")
povFrame.Name = "Local_POV_Window"
povFrame.Size = UDim2.new(0, 240, 0, 240)
povFrame.Position = UDim2.new(0.5, -120, 0, 52)
povFrame.BackgroundColor3 = Color3.fromRGB(12, 12, 16)
povFrame.BackgroundTransparency = 0.1
povFrame.Visible = false
povFrame.Parent = screenGui
addCorner(povFrame, 12)
addStroke(povFrame, Color3.fromRGB(0, 170, 255), 1.5)

povFrame.Ambient = Color3.fromRGB(180, 180, 190)
povFrame.LightColor = Color3.fromRGB(255, 255, 255)
povFrame.LightDirection = Vector3.new(-1, -2, -1)

local povCamera = Instance.new("Camera")
povFrame.CurrentCamera = povCamera
povCamera.Parent = povFrame

local povWorld = Instance.new("WorldModel")
povWorld.Parent = povFrame

local povLight = Instance.new("PointLight")
povLight.Brightness = 2.5
povLight.Range = 30
povLight.Parent = povCamera

local trackedClone = nil

local function rebuildPOVClone()
    if trackedClone then trackedClone:Destroy() end
    local char = player.Character
    if char then
        char.Archivable = true
        trackedClone = char:Clone()
        char.Archivable = false
        
        for _, obj in ipairs(trackedClone:GetDescendants()) do
            if obj:IsA("LocalScript") or obj:IsA("Script") then
                obj:Destroy()
            end
        end
        trackedClone.Parent = povWorld
    end
end

-- q
local function updateLocalPOV()
    if not showLocalPOV or not trackedClone then return end
    local char = player.Character
    if not char or not char:FindFirstChild("HumanoidRootPart") then return end
    local root = char.HumanoidRootPart

    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            local clonePart = trackedClone:FindFirstChild(part.Name, true)
            if clonePart and clonePart:IsA("BasePart") then
                clonePart.CFrame = root.CFrame:ToObjectSpace(part.CFrame)
            end
        end
    end

    povCamera.CFrame = CFrame.lookAt(Vector3.new(0, 1, -6.5), Vector3.new(0, 0.2, 0))
end

-- ==========================================
-- gui again
-- ==========================================
-- (Joystick logic remains the same, removed for brevity in analysis but kept intact for script functionality)

local function createJoystick(name, anchor, pos, color, isRight)
    local pad = Instance.new("Frame")
    pad.Name = name .. "_Pad"
    pad.Size = UDim2.new(0, 170, 0, 170)
    pad.AnchorPoint = anchor
    pad.Position = pos
    pad.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
    pad.BackgroundTransparency = 0.35
    pad.BorderSizePixel = 0
    pad.Active = true
    pad.Parent = screenGui
    addCorner(pad, 85)
    addStroke(pad, color, 1.5)

    local thumb = Instance.new("ImageButton")
    thumb.Name = "Thumb"
    thumb.Size = UDim2.new(0, 58, 0, 58)
    thumb.Position = UDim2.new(0.5, -29, 0.5, -29)
    thumb.BackgroundColor3 = color
    thumb.BackgroundTransparency = 0.15
    thumb.BorderSizePixel = 0
    thumb.Parent = pad
    addCorner(thumb, 29)

    table.insert(joystickFrames, {Frame = pad, BaseSize = Vector2.new(170, 170), Thumb = thumb, BaseThumbSize = Vector2.new(58, 58)})

    local dragging = false
    local activeInput = nil

    local function updateInput(input)
        local center = pad.AbsolutePosition + (pad.AbsoluteSize / 2)
        local delta = Vector2.new(input.Position.X, input.Position.Y) - center
        local maxDist = (pad.AbsoluteSize.X / 2) - 15
        local dist = math.clamp(delta.Magnitude, 0, maxDist)
        local dir = delta.Magnitude > 0 and delta.Unit or Vector2.new(0, 0)

        thumb.Position = UDim2.new(0.5, (-thumb.AbsoluteSize.X / 2) + (dir.X * dist), 0.5, (-thumb.AbsoluteSize.Y / 2) + (dir.Y * dist))

        local intensity = dist / maxDist
        local moveVec = Vector2.new(dir.X * intensity, -dir.Y * intensity)

        if isRight then rightJoyMove = moveVec else leftJoyMove = moveVec end
    end

    thumb.InputBegan:Connect(function(input)
        if (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) and not dragging then
            dragging = true
            activeInput = input
            if isRight then rightDragging = true else leftDragging = true end
            updateInput(input)
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input == activeInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
            updateInput(input)
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if dragging and (input == activeInput or input.UserInputType == Enum.UserInputType.MouseButton1) then
            dragging = false
            activeInput = nil
            if isRight then rightDragging = false else leftDragging = false end
        end
    end)
end

local function createDepthJoystick(name, anchor, pos, color, isRight)
    local pad = Instance.new("Frame")
    pad.Name = name .. "_Z_Pad"
    pad.Size = UDim2.new(0, 65, 0, 170)
    pad.AnchorPoint = anchor
    pad.Position = pos
    pad.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
    pad.BackgroundTransparency = 0.35
    pad.BorderSizePixel = 0
    pad.Active = true
    pad.Parent = screenGui
    addCorner(pad, 12)
    addStroke(pad, color, 1.5)

    local thumb = Instance.new("ImageButton")
    thumb.Name = "Thumb"
    thumb.Size = UDim2.new(0, 50, 0, 36)
    thumb.Position = UDim2.new(0.5, -25, 0.5, -18)
    thumb.BackgroundColor3 = color
    thumb.BackgroundTransparency = 0.15
    thumb.BorderSizePixel = 0
    thumb.Parent = pad
    addCorner(thumb, 8)

    table.insert(joystickFrames, {Frame = pad, BaseSize = Vector2.new(65, 170), Thumb = thumb, BaseThumbSize = Vector2.new(50, 36)})

    local dragging = false
    local activeInput = nil

    local function updateDepth(input)
        local centerY = pad.AbsolutePosition.Y + (pad.AbsoluteSize.Y / 2)
        local relativeY = input.Position.Y - centerY
        local maxDist = (pad.AbsoluteSize.Y / 2) - 24
        local clampedY = math.clamp(relativeY, -maxDist, maxDist)

        thumb.Position = UDim2.new(0.5, -thumb.AbsoluteSize.X / 2, 0.5, (-thumb.AbsoluteSize.Y / 2) + clampedY)

        local intensity = -clampedY / maxDist
        if isRight then rightZMove = intensity else leftZMove = intensity end
    end

    thumb.InputBegan:Connect(function(input)
        if (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) and not dragging then
            dragging = true
            activeInput = input
            updateDepth(input)
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input == activeInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
            updateDepth(input)
        end
    end)

    UserInputService.InputEnded:Connect(function(input)
        if dragging and (input == activeInput or input.UserInputType == Enum.UserInputType.MouseButton1) then
            dragging = false
            activeInput = nil
        end
    end)
end

createJoystick("Left", Vector2.new(0, 1), UDim2.new(0, 20, 1, -60), Color3.fromRGB(255, 75, 75), false)
createDepthJoystick("Left", Vector2.new(0, 1), UDim2.new(0, 200, 1, -60), Color3.fromRGB(255, 120, 120), false)
createJoystick("Right", Vector2.new(1, 1), UDim2.new(1, -20, 1, -60), Color3.fromRGB(60, 140, 255), true)
createDepthJoystick("Right", Vector2.new(1, 1), UDim2.new(1, -200, 1, -60), Color3.fromRGB(120, 180, 255), true)

local function createButton(text, pos, size, parent, callback)
    local btn = Instance.new("TextButton")
    btn.Size = size
    btn.Position = pos
    btn.BackgroundColor3 = Color3.fromRGB(24, 24, 32)
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.Text = text
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 11
    btn.Parent = parent
    addCorner(btn, 6)
    addStroke(btn, Color3.fromRGB(55, 55, 70), 1)

    btn.MouseButton1Click:Connect(function() callback(btn) end)
    return btn
end

local function toggleState(btn, stateKey, onAction, offAction)
    controllerInputs[stateKey] = not controllerInputs[stateKey]
    local isActive = controllerInputs[stateKey]
    btn.BackgroundColor3 = isActive and Color3.fromRGB(0, 170, 100) or Color3.fromRGB(24, 24, 32)
    if isActive and onAction then onAction() elseif not isActive and offAction then offAction() end
end

local function createVRControlButtons()
    local btnContainer = Instance.new("Frame")
    btnContainer.Size = UDim2.new(1, 0, 0, 50)
    btnContainer.Position = UDim2.new(0, 0, 1, -50)
    btnContainer.BackgroundTransparency = 1
    btnContainer.Parent = screenGui

    createButton("L-Trig", UDim2.new(0, 20, 0, 5), UDim2.new(0, 52, 0, 38), btnContainer, function(btn)
        toggleState(btn, "LeftTrigger", function()
            local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
            if tool then tool:Activate() end
        end, function()
            local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
            if tool then tool:Deactivate() end
        end)
    end)

    createButton("L-Grip", UDim2.new(0, 78, 0, 5), UDim2.new(0, 52, 0, 38), btnContainer, function(btn)
        toggleState(btn, "LeftGrip", function()
            local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
            if tool then tool.Parent = Workspace end
        end)
    end)

    createButton("R-Trig", UDim2.new(1, -72, 0, 5), UDim2.new(0, 52, 0, 38), btnContainer, function(btn)
        toggleState(btn, "RightTrigger", function()
            local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
            if tool then tool:Activate() end
        end, function()
            local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
            if tool then tool:Deactivate() end
        end)
    end)

    createButton("R-Grip", UDim2.new(1, -130, 0, 5), UDim2.new(0, 52, 0, 38), btnContainer, function(btn) toggleState(btn, "RightGrip") end)
    createButton("A", UDim2.new(1, -164, 0, 5), UDim2.new(0, 28, 0, 38), btnContainer, function(btn)
        toggleState(btn, "ButtonA", function()
            local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
            if hum then hum.Jump = true end
        end)
    end)
    createButton("B", UDim2.new(1, -198, 0, 5), UDim2.new(0, 28, 0, 38), btnContainer, function(btn)
        toggleState(btn, "ButtonB", function()
            local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
            if hum then hum:UnequipTools() end
        end)
    end)
end
createVRControlButtons()

-- ==========================================
-- settings
-- ==========================================

-- FIX: Updated button text to avoid claiming FE status
createSettingToggle("Toggle Local POV Preview", 1, false, function(btn)
    showLocalPOV = not showLocalPOV
    povFrame.Visible = showLocalPOV
    if showLocalPOV then rebuildPOVClone() elseif trackedClone then trackedClone:Destroy() trackedClone = nil end
    return showLocalPOV
end)

createSettingToggle("Toggle Floor Crouch Level", 2, false, function(btn)
    isCrouched = not isCrouched
    local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if hum then hum.HipHeight = isCrouched and -0.8 or 2.0 end
    return isCrouched
end)

createSettingToggle("PC Mouse Arm Control (Q/E)", 3, true, function(btn)
    mouseEmulationMode = not mouseEmulationMode
    return mouseEmulationMode
end)

createSettingToggle("Reach Multiplier (1.0x -> 2.5x)", 4, false, function(btn)
    if reachMultiplier == 1.0 then reachMultiplier = 1.8 btn.Text = "Reach: 1.8x"
    elseif reachMultiplier == 1.8 then reachMultiplier = 2.5 btn.Text = "Reach: 2.5x (MAX)"
    else reachMultiplier = 1.0 btn.Text = "Reach: 1.0x" end

    local scale = math.clamp(reachMultiplier * 0.85, 1, 1.4)
    for _, joy in ipairs(joystickFrames) do
        joy.Frame.Size = UDim2.new(0, joy.BaseSize.X * scale, 0, joy.BaseSize.Y * scale)
        joy.Thumb.Size = UDim2.new(0, joy.BaseThumbSize.X * scale, 0, joy.BaseThumbSize.Y * scale)
        joy.Thumb.Position = UDim2.new(0.5, -(joy.BaseThumbSize.X * scale)/2, 0.5, -(joy.BaseThumbSize.Y * scale)/2)
    end
    return reachMultiplier > 1.0
end)

createSettingToggle("Ghost UI Transparency", 5, false, function(btn)
    uiGhostMode = not uiGhostMode
    local transparencyVal = uiGhostMode and 0.75 or 0.35
    for _, joy in ipairs(joystickFrames) do
        joy.Frame.BackgroundTransparency = transparencyVal
    end
    return uiGhostMode
end)

createSettingToggle("Reset Hand Positions", 6, false, function(btn)
    leftJoyMove = Vector2.new(0, 0)
    rightJoyMove = Vector2.new(0, 0)
    leftTiltPitch = 0
    rightTiltPitch = 0
    notify("Recenter", "Hand positions reset.", 3)
    return false
end)

-- ==========================================
-- mouse and keyboard support
-- ==========================================

UserInputService.InputBegan:Connect(function(input, processed)
    if not mouseEmulationMode or processed then return end
    if input.KeyCode == Enum.KeyCode.Q then
        activeKeys.LeftArm = true
        leftMouseStartPos = UserInputService:GetMouseLocation()
    elseif input.KeyCode == Enum.KeyCode.E then
        activeKeys.RightArm = true
        rightMouseStartPos = UserInputService:GetMouseLocation()
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.KeyCode == Enum.KeyCode.Q then
        activeKeys.LeftArm = false
        leftJoyMove = Vector2.new(0, 0)
    elseif input.KeyCode == Enum.KeyCode.E then
        activeKeys.RightArm = false
        rightJoyMove = Vector2.new(0, 0)
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if not mouseEmulationMode then return end
    if input.UserInputType == Enum.UserInputType.MouseWheel then
        local scrollDelta = input.Position.Z
        if activeKeys.LeftArm then leftTiltPitch = math.clamp(leftTiltPitch + (scrollDelta * 12), -80, 80) end
        if activeKeys.RightArm then rightTiltPitch = math.clamp(rightTiltPitch + (scrollDelta * 12), -80, 80) end
    end
end)

-- ==========================================
-- loops and core things
-- ==========================================

RunService.RenderStepped:Connect(function()
    if mouseEmulationMode then
        local currentMouse = UserInputService:GetMouseLocation()

        if activeKeys.LeftArm then
            local deltaLeft = (currentMouse - leftMouseStartPos) / 65
            leftJoyMove = Vector2.new(math.clamp(deltaLeft.X, -1, 1), math.clamp(-deltaLeft.Y, -1, 1))
        end
        if activeKeys.RightArm then
            local deltaRight = (currentMouse - rightMouseStartPos) / 65
            rightJoyMove = Vector2.new(math.clamp(deltaRight.X, -1, 1), math.clamp(-deltaRight.Y, -1, 1))
        end
    end

    if not leftDragging and not activeKeys.LeftArm then
        leftJoyMove = leftJoyMove:Lerp(Vector2.new(0, 0), 0.12)
    end
    if not rightDragging and not activeKeys.RightArm then
        rightJoyMove = rightJoyMove:Lerp(Vector2.new(0, 0), 0.12)
    end

    local char = player.Character
    if char and char:FindFirstChild("HumanoidRootPart") and char:FindFirstChild("Head") then
        local rootCF = char.HumanoidRootPart.CFrame
        local lookX, lookY, lookZ = camera.CFrame:ToEulerAnglesXYZ()
        local headYOffset = isCrouched and -0.8 or 1.5
        
        headCF = CFrame.new(rootCF.Position + Vector3.new(0, headYOffset, 0)) * CFrame.Angles(lookX, lookY, lookZ)

        local maxReach = 1.5 * reachMultiplier
        local crouchArmDrop = isCrouched and -1.8 or 0.2

        local leftYPos = math.clamp(crouchArmDrop + (leftJoyMove.Y * maxReach), -3.6, 2.5 * reachMultiplier)
        local rightYPos = math.clamp(crouchArmDrop + (rightJoyMove.Y * maxReach), -3.6, 2.5 * reachMultiplier)

        local currentZ_Left = math.clamp(-1.2 - (leftZMove * 1.2 * reachMultiplier), -2.6 * reachMultiplier, -0.3)
        local currentZ_Right = math.clamp(-1.2 - (rightZMove * 1.2 * reachMultiplier), -2.6 * reachMultiplier, -0.3)

        leftHandCF = rootCF
            * CFrame.new(-1.2 + (leftJoyMove.X * maxReach), leftYPos, currentZ_Left)
            * CFrame.Angles(math.rad((leftJoyMove.Y * 65) + leftTiltPitch), math.rad(-leftJoyMove.X * 50), math.rad(-leftJoyMove.X * 35))

        rightHandCF = rootCF
            * CFrame.new(1.2 + (rightJoyMove.X * maxReach), rightYPos, currentZ_Right)
            * CFrame.Angles(math.rad((rightJoyMove.Y * 65) + rightTiltPitch), math.rad(-rightJoyMove.X * 50), math.rad(rightJoyMove.X * 35))

        -- FIX: Call the appropriately named local POV function
        updateLocalPOV()

        local currentTime = os.clock()
        if currentTime - lastSendTime >= SEND_INTERVAL and updateInputsRemote then
            lastSendTime = currentTime
            
            -- NOTE: We fire this remote blindly. If the server expects different data, 
            -- or ignores it due to an unexpected implementation, this will do nothing globally.
            updateInputsRemote:FireServer(headCF, leftHandCF, rightHandCF)
        end
    end
end)

-- FIX/NOTE: This Motor6D transform block is purely LOCAL PREDICTION.
-- It applies the poses locally so your character looks correct to you.
-- It does NOT replicate to the server automatically. True replication relies 
-- completely on the Nexus server script properly interpreting our RemoteEvent.
RunService.Stepped:Connect(function()
    local char = player.Character
    if not char then return end

    local neck = char:FindFirstChild("Neck", true)
    local leftShoulder = char:FindFirstChild("Left Shoulder", true) or char:FindFirstChild("LeftShoulder", true)
    local rightShoulder = char:FindFirstChild("Right Shoulder", true) or char:FindFirstChild("RightShoulder", true)

    if neck and neck.Part0 then
        local targetLocal = neck.Part0.CFrame:ToObjectSpace(headCF)
        neck.Transform = neck.C0:Inverse() * targetLocal * neck.C1
    end
    if leftShoulder and leftShoulder.Part0 then
        local targetLocal = leftShoulder.Part0.CFrame:ToObjectSpace(leftHandCF)
        leftShoulder.Transform = leftShoulder.C0:Inverse() * targetLocal * leftShoulder.C1
    end
    if rightShoulder and rightShoulder.Part0 then
        local targetLocal = rightShoulder.Part0.CFrame:ToObjectSpace(rightHandCF)
        rightShoulder.Transform = rightShoulder.C0:Inverse() * targetLocal * rightShoulder.C1
    end
end)