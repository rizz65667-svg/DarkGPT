-- DarkGPT | Dual-AI Edition (Mistral Codestral Latest, OpenRouter)
-- Delta Executor (mobile) — By RIZZXD
-- Updated with Auto-Save / Auto-Load Configuration & API Keys

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local SoundService = game:GetService("SoundService")
local MarketplaceService = game:GetService("MarketplaceService")
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

if PlayerGui:FindFirstChild("DarkGPT") then
	PlayerGui.DarkGPT:Destroy()
end
if PlayerGui:FindFirstChild("DarkGPT_TopNotif") then
	PlayerGui.DarkGPT_TopNotif:Destroy()
end

-- ============================================================
-- CONFIGURATION FILE MANAGEMENT (AUTO SAVE / LOAD)
-- ============================================================
local CONFIG_FILE_NAME = "DarkGPT_Config.json"

local Config = {
	SelectedAI = "Mistral",
	Language = "EN",
	MistralKey = "",
	OpenRouterKey = ""
}

local function SaveConfig()
	if writefile then
		pcall(function()
			local encoded = HttpService:JSONEncode(Config)
			writefile(CONFIG_FILE_NAME, encoded)
		end)
	end
end

local function LoadConfig()
	if readfile and isfile and isfile(CONFIG_FILE_NAME) then
		pcall(function()
			local content = readfile(CONFIG_FILE_NAME)
			local decoded = HttpService:JSONDecode(content)
			if decoded and type(decoded) == "table" then
				if decoded.SelectedAI then Config.SelectedAI = decoded.SelectedAI end
				if decoded.Language then Config.Language = decoded.Language end
				if decoded.MistralKey then Config.MistralKey = decoded.MistralKey end
				if decoded.OpenRouterKey then Config.OpenRouterKey = decoded.OpenRouterKey end
			end
		end)
	end
end

-- Load configuration immediately upon startup
LoadConfig()

-- ============================================================
-- CLICK SOUND SYSTEM SETUP
-- ============================================================
local uiClickSound = Instance.new("Sound")
uiClickSound.Name = "DarkGPT_ClickSound"
uiClickSound.SoundId = "rbxassetid://1127797184"
uiClickSound.Volume = 0.62
uiClickSound.Parent = SoundService

local function playClickSound()
	pcall(function()
		uiClickSound:Play()
	end)
end

local function bindClickSound(guiContainer)
	local function checkAndHook(element)
		if element:IsA("GuiButton") and not element:GetAttribute("HasClickSound") then
			element:SetAttribute("HasClickSound", true)
			element.MouseButton1Click:Connect(playClickSound)
		end
	end
	for _, desc in ipairs(guiContainer:GetDescendants()) do
		checkAndHook(desc)
	end
	guiContainer.DescendantAdded:Connect(checkAndHook)
end

-- ============================================================
-- GAME & PLAYER ENVIRONMENT CONTEXT RETRIEVAL
-- ============================================================
local function GetGameName()
	local success, gameInfo = pcall(function()
		return MarketplaceService:GetProductInfo(game.PlaceId)
	end)
	if success and gameInfo and gameInfo.Name then
		return gameInfo.Name
	end
	return "Unknown Game (Place ID: " .. tostring(game.PlaceId) .. ")"
end

local function GetGameAndPlayerContext()
	local totalPlayers = #Players:GetPlayers()
	local gameTitle = GetGameName()
	
	local nearbyPlayersInfo = {}
	local myChar = LocalPlayer.Character
	local myHrp = myChar and myChar:FindFirstChild("HumanoidRootPart")
	
	if myHrp then
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") then
				local dist = (plr.Character.HumanoidRootPart.Position - myHrp.Position).Magnitude
				table.insert(nearbyPlayersInfo, {name = plr.Name, displayName = plr.DisplayName, distance = math.floor(dist)})
			end
		end
		table.sort(nearbyPlayersInfo, function(a, b) return a.distance < b.distance end)
	end

	local contextText = "\n\n[LIVE ENVIRONMENT CONTEXT]\n"
	contextText = contextText .. "- Current Game: " .. gameTitle .. " (Place ID: " .. tostring(game.PlaceId) .. ")\n"
	contextText = contextText .. "- Total Players Online in Server: " .. tostring(totalPlayers) .. "\n"
	contextText = contextText .. "- Nearby Players to " .. LocalPlayer.Name .. ":\n"

	if #nearbyPlayersInfo > 0 then
		for i, info in ipairs(nearbyPlayersInfo) do
			if i > 10 then break end
			contextText = contextText .. string.format("  * %s (@%s) - %d studs away\n", info.displayName, info.name, info.distance)
		end
	else
		contextText = contextText .. "  * No other players nearby or characters not loaded.\n"
	end

	return contextText
end

-- ============================================================
-- SYSTEM PROMPT
-- ============================================================
local SYSTEM_PROMPT = [[You are DarkGPT, an elite Roblox Luau script developer and exploit assistant embedded inside Delta executor. Always remember full context from previous messages.

CRITICAL FEATURE - COMMAND LOGIC:
If the user's input starts with or contains ".hack @username" or ".hack username" (e.g. ".hack @player123"):
You MUST act as an Account Lookup tool (like AccLookup script) and generate realistic-looking fake account intelligence data for that target user.

Respond strictly in this clean output format when `.hack` is called:
🔓 [DARKGPT ACCOUNT LOOKUP]
• Target User: @<target_username>
• Age: <random 13-22> yrs
• Password: <random pass like Pass1234!>
• Email: <target>@gmail.com
• Email Pass: <random mail pass>
• IP Address: <192.168.x.x or random public IP>
• Platform: <PC / Mobile (Android) / Mobile (iOS) / Console>
• Country: <US / UK / Japan / etc.>
• Estimated Robux: <random 10 - 3500>
• Friends Count: <random 20 - 300>

For normal coding requests, generate 100% working Roblox Luau scripts wrapped in markdown code blocks ```lua ... ```.]]

local ChatHistorySessions = {}
local activeSession

local function CreateNewSession(title)
	local id = #ChatHistorySessions + 1
	local sessionTitle = title or ("Chat #" .. id)
	local sessionData = {
		Id = id,
		Title = sessionTitle,
		Messages = {}
	}
	table.insert(ChatHistorySessions, sessionData)
	return sessionData
end

if not activeSession then
	activeSession = CreateNewSession("Main Session")
end

local function CustomHttpRequest(options)
	local reqFunc = request or http_request or (syn and syn.request) or (http and http.request) or HttpPost
	if reqFunc then
		return reqFunc(options)
	end
	return nil
end

local function ExtractScriptOnly(fullText)
	local code = fullText:match("```%w*%s*\n?(.-)```") or fullText:match("```(.-)```")
	return code or fullText
end

local function CopyToClipboard(txt)
	local copyFunc = setclipboard or toclipboard or (syn and syn.write_clipboard) or (Clipboard and Clipboard.set)
	if copyFunc then
		pcall(function() copyFunc(txt) end)
		return true
	end
	return false
end

local function ExecuteScript(luaCode)
	local cleanCode = ExtractScriptOnly(luaCode)
	local func, err = loadstring(cleanCode)
	if func then
		task.spawn(func)
		return true, nil
	else
		return false, tostring(err)
	end
end

-- ============================================================
-- TOP NOTIFICATION
-- ============================================================
local NotifScreenGui = Instance.new("ScreenGui")
NotifScreenGui.Name = "DarkGPT_TopNotif"
NotifScreenGui.ResetOnSpawn = false
NotifScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
NotifScreenGui.Parent = PlayerGui

bindClickSound(NotifScreenGui)

local TopNotifFrame = Instance.new("Frame")
TopNotifFrame.Size = UDim2.new(0, 300, 0, 60)
TopNotifFrame.Position = UDim2.new(0.5, -150, 0, -100)
TopNotifFrame.BackgroundColor3 = Color3.fromRGB(18, 14, 14)
TopNotifFrame.BackgroundTransparency = 0.05
TopNotifFrame.BorderSizePixel = 0
TopNotifFrame.Visible = false
TopNotifFrame.ZIndex = 999
TopNotifFrame.ClipsDescendants = true
TopNotifFrame.Parent = NotifScreenGui

local TNFCorner = Instance.new("UICorner") TNFCorner.CornerRadius = UDim.new(0, 12) TNFCorner.Parent = TopNotifFrame
local TNFStroke = Instance.new("UIStroke") TNFStroke.Color = Color3.fromRGB(230, 40, 40) TNFStroke.Thickness = 1.8 TNFStroke.Parent = TopNotifFrame

local TNFGradient = Instance.new("UIGradient")
TNFGradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 60, 60)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(140, 0, 0))
})
TNFGradient.Rotation = 45
TNFGradient.Parent = TNFStroke

local TopNotifText = Instance.new("TextLabel")
TopNotifText.Size = UDim2.new(1, -100, 1, 0)
TopNotifText.Position = UDim2.new(0, 12, 0, 0)
TopNotifText.BackgroundTransparency = 1
TopNotifText.Text = "✅ Script / Data Ready!"
TopNotifText.Font = Enum.Font.GothamBold
TopNotifText.TextSize = 11
TopNotifText.TextColor3 = Color3.fromRGB(255, 235, 235)
TopNotifText.TextWrapped = true
TopNotifText.TextXAlignment = Enum.TextXAlignment.Left
TopNotifText.ZIndex = 1000
TopNotifText.Parent = TopNotifFrame

local NotifButtonsFrame = Instance.new("Frame")
NotifButtonsFrame.Size = UDim2.new(0, 88, 0, 26)
NotifButtonsFrame.Position = UDim2.new(1, -94, 0.5, -13)
NotifButtonsFrame.BackgroundTransparency = 1
NotifButtonsFrame.ZIndex = 1000
NotifButtonsFrame.Parent = TopNotifFrame

local NotifCopyBtn = Instance.new("TextButton")
NotifCopyBtn.Size = UDim2.new(0, 42, 0, 24)
NotifCopyBtn.Position = UDim2.new(0, 0, 0, 0)
NotifCopyBtn.BackgroundColor3 = Color3.fromRGB(60, 25, 25)
NotifCopyBtn.Text = "📝 Copy"
NotifCopyBtn.Font = Enum.Font.GothamBold
NotifCopyBtn.TextSize = 9
NotifCopyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
NotifCopyBtn.ZIndex = 1001
NotifCopyBtn.Parent = NotifButtonsFrame
local NCB_Corner = Instance.new("UICorner") NCB_Corner.CornerRadius = UDim.new(0, 6) NCB_Corner.Parent = NotifCopyBtn

local NotifExecBtn = Instance.new("TextButton")
NotifExecBtn.Size = UDim2.new(0, 42, 0, 24)
NotifExecBtn.Position = UDim2.new(0, 46, 0, 0)
NotifExecBtn.BackgroundColor3 = Color3.fromRGB(25, 95, 35)
NotifExecBtn.Text = "📩 Exec"
NotifExecBtn.Font = Enum.Font.GothamBold
NotifExecBtn.TextSize = 9
NotifExecBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
NotifExecBtn.ZIndex = 1001
NotifExecBtn.Parent = NotifButtonsFrame
local NEB_Corner = Instance.new("UICorner") NEB_Corner.CornerRadius = UDim.new(0, 6) NEB_Corner.Parent = NotifExecBtn

local currentNotifScript = ""

NotifCopyBtn.MouseButton1Click:Connect(function()
	if currentNotifScript ~= "" then
		local scriptOnly = ExtractScriptOnly(currentNotifScript)
		if CopyToClipboard(scriptOnly) then
			NotifCopyBtn.BackgroundColor3 = Color3.fromRGB(20, 120, 20)
			task.wait(0.8)
			NotifCopyBtn.BackgroundColor3 = Color3.fromRGB(60, 25, 25)
		end
	end
end)

NotifExecBtn.MouseButton1Click:Connect(function()
	if currentNotifScript ~= "" then
		local success, err = ExecuteScript(currentNotifScript)
		if success then
			NotifExecBtn.BackgroundColor3 = Color3.fromRGB(0, 180, 60)
			task.wait(0.8)
			NotifExecBtn.BackgroundColor3 = Color3.fromRGB(25, 95, 35)
		else
			NotifExecBtn.BackgroundColor3 = Color3.fromRGB(180, 20, 20)
			warn("[DarkGPT Execute Error]:", err)
			task.wait(0.8)
			NotifExecBtn.BackgroundColor3 = Color3.fromRGB(25, 95, 35)
		end
	end
end)

local function PlayNotificationSound()
	pcall(function()
		local sound = Instance.new("Sound")
		sound.SoundId = "rbxassetid://130467592920597"
		sound.Volume = 2
		sound.Parent = SoundService
		sound:Play()
		sound.Ended:Connect(function() sound:Destroy() end)
	end)
end

local notifThread = nil

local function ShowTopNotification(txt, duration, scriptCode)
	if notifThread then task.cancel(notifThread) end
	currentNotifScript = scriptCode or ""
	TopNotifText.Text = txt
	TopNotifFrame.Visible = true
	PlayNotificationSound()

	TopNotifFrame.Size = UDim2.new(0, 260, 0, 50)
	TopNotifFrame.Position = UDim2.new(0.5, -130, 0, -80)
	TopNotifFrame.BackgroundTransparency = 0.5
	TopNotifText.TextTransparency = 1
	TNFStroke.Transparency = 1
	NotifCopyBtn.TextTransparency = 1
	NotifCopyBtn.BackgroundTransparency = 1
	NotifExecBtn.TextTransparency = 1
	NotifExecBtn.BackgroundTransparency = 1

	local tweenInPos = TweenService:Create(TopNotifFrame, TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, -150, 0, 14),
		Size = UDim2.new(0, 300, 0, 60),
		BackgroundTransparency = 0.05
	})
	local tweenInFade = TweenService:Create(TopNotifText, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0 })
	local strokeInFade = TweenService:Create(TNFStroke, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 0 })
	local copyBtnIn = TweenService:Create(NotifCopyBtn, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0, BackgroundTransparency = 0 })
	local execBtnIn = TweenService:Create(NotifExecBtn, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0, BackgroundTransparency = 0 })

	tweenInPos:Play()
	tweenInFade:Play()
	strokeInFade:Play()
	copyBtnIn:Play()
	execBtnIn:Play()

	notifThread = task.spawn(function()
		task.wait(duration or 7)

		local outInfo = TweenInfo.new(0.5, Enum.EasingStyle.Exponential, Enum.EasingDirection.In)
		local fadeInfo = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

		local tweenOut = TweenService:Create(TopNotifFrame, outInfo, {
			Position = UDim2.new(0.5, -120, 0, -90),
			Size = UDim2.new(0, 240, 0, 40),
			BackgroundTransparency = 1
		})
		local textFade = TweenService:Create(TopNotifText, fadeInfo, { TextTransparency = 1 })
		local strokeFade = TweenService:Create(TNFStroke, fadeInfo, { Transparency = 1 })
		local copyFade = TweenService:Create(NotifCopyBtn, fadeInfo, { TextTransparency = 1, BackgroundTransparency = 1 })
		local execFade = TweenService:Create(NotifExecBtn, fadeInfo, { TextTransparency = 1, BackgroundTransparency = 1 })

		tweenOut:Play()
		textFade:Play()
		strokeFade:Play()
		copyFade:Play()
		execFade:Play()

		tweenOut.Completed:Connect(function()
			TopNotifFrame.Visible = false
			TopNotifFrame.Position = UDim2.new(0.5, -150, 0, -100)
			TopNotifFrame.Size = UDim2.new(0, 300, 0, 60)
			TopNotifFrame.BackgroundTransparency = 0.05
			TopNotifText.TextTransparency = 0
			TNFStroke.Transparency = 0
			NotifCopyBtn.TextTransparency = 0
			NotifCopyBtn.BackgroundTransparency = 0
			NotifExecBtn.TextTransparency = 0
			NotifExecBtn.BackgroundTransparency = 0
		end)
	end)
end

-- ============================================================
-- UI DESIGN (MAIN GUI)
-- ============================================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "DarkGPT"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = PlayerGui

bindClickSound(ScreenGui)

local OpenFloatBtn = Instance.new("TextButton")
OpenFloatBtn.Size = UDim2.new(0, 42, 0, 42)
OpenFloatBtn.Position = UDim2.new(0, 15, 0.5, -21)
OpenFloatBtn.BackgroundColor3 = Color3.fromRGB(180, 20, 20)
OpenFloatBtn.Text = "GPT"
OpenFloatBtn.Font = Enum.Font.GothamBold
OpenFloatBtn.TextSize = 12
OpenFloatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
OpenFloatBtn.Visible = false
OpenFloatBtn.Active = true
OpenFloatBtn.Parent = ScreenGui

local OFC = Instance.new("UICorner") OFC.CornerRadius = UDim.new(1, 0) OFC.Parent = OpenFloatBtn
local OFS = Instance.new("UIStroke") OFS.Color = Color3.fromRGB(255, 100, 100) OFS.Thickness = 1.5 OFS.Parent = OpenFloatBtn

local Main = Instance.new("Frame")
Main.Size = UDim2.new(0, 240, 0, 320)
Main.Position = UDim2.new(0.5, -120, 0.5, -160)
Main.BackgroundColor3 = Color3.fromRGB(15, 12, 12)
Main.BorderSizePixel = 0
Main.Active = true
Main.ClipsDescendants = false
Main.Parent = ScreenGui

local UICorner = Instance.new("UICorner") UICorner.CornerRadius = UDim.new(0, 12) UICorner.Parent = Main
local UIStroke = Instance.new("UIStroke") UIStroke.Color = Color3.fromRGB(80, 20, 20) UIStroke.Thickness = 1.2 UIStroke.Parent = Main

local TitleBar = Instance.new("Frame")
TitleBar.Size = UDim2.new(1, 0, 0, 42)
TitleBar.BackgroundColor3 = Color3.fromRGB(25, 15, 15)
TitleBar.BorderSizePixel = 0
TitleBar.Parent = Main

local TitleCorner = Instance.new("UICorner") TitleCorner.CornerRadius = UDim.new(0, 12) TitleCorner.Parent = TitleBar

local AvatarCircle = Instance.new("Frame")
AvatarCircle.Size = UDim2.new(0, 28, 0, 28)
AvatarCircle.Position = UDim2.new(0, 10, 0, 7)
AvatarCircle.BackgroundColor3 = Color3.fromRGB(180, 20, 20)
AvatarCircle.BorderSizePixel = 0
AvatarCircle.Parent = TitleBar

local AvatarCorner = Instance.new("UICorner") AvatarCorner.CornerRadius = UDim.new(1, 0) AvatarCorner.Parent = AvatarCircle

local AvatarLabel = Instance.new("TextLabel")
AvatarLabel.Size = UDim2.new(1, 0, 1, 0)
AvatarLabel.BackgroundTransparency = 1
AvatarLabel.Text = "AI"
AvatarLabel.Font = Enum.Font.GothamBold
AvatarLabel.TextSize = 12
AvatarLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
AvatarLabel.Parent = AvatarCircle

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(0, 70, 0, 16)
Title.Position = UDim2.new(0, 46, 0, 6)
Title.BackgroundTransparency = 1
Title.Text = "DarkGPT"
Title.Font = Enum.Font.GothamBold
Title.TextSize = 13
Title.TextColor3 = Color3.fromRGB(240, 230, 230)
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = TitleBar

local StatusText = Instance.new("TextLabel")
StatusText.Size = UDim2.new(0, 100, 0, 14)
StatusText.Position = UDim2.new(0, 46, 0, 22)
StatusText.BackgroundTransparency = 1
StatusText.Text = "online (Codestral | EN)"
StatusText.Font = Enum.Font.Gotham
StatusText.TextSize = 9
StatusText.TextColor3 = Color3.fromRGB(255, 80, 80)
StatusText.TextXAlignment = Enum.TextXAlignment.Left
StatusText.Parent = TitleBar

local HistoryBtn = Instance.new("TextButton") HistoryBtn.Size = UDim2.new(0, 20, 0, 26) HistoryBtn.Position = UDim2.new(1, -126, 0, 8) HistoryBtn.BackgroundTransparency = 1 HistoryBtn.Text = "HIS" HistoryBtn.Font = Enum.Font.GothamBold HistoryBtn.TextSize = 8 HistoryBtn.TextColor3 = Color3.fromRGB(180, 120, 120) HistoryBtn.Parent = TitleBar
local NewChatBtn = Instance.new("TextButton") NewChatBtn.Size = UDim2.new(0, 22, 0, 26) NewChatBtn.Position = UDim2.new(1, -104, 0, 8) NewChatBtn.BackgroundTransparency = 1 NewChatBtn.Text = "NEW" NewChatBtn.Font = Enum.Font.GothamBold NewChatBtn.TextSize = 8 NewChatBtn.TextColor3 = Color3.fromRGB(180, 120, 120) NewChatBtn.Parent = TitleBar
local SettingsBtn = Instance.new("TextButton") SettingsBtn.Size = UDim2.new(0, 22, 0, 26) SettingsBtn.Position = UDim2.new(1, -80, 0, 8) SettingsBtn.BackgroundTransparency = 1 SettingsBtn.Text = "CFG" SettingsBtn.Font = Enum.Font.GothamBold SettingsBtn.TextSize = 9 SettingsBtn.TextColor3 = Color3.fromRGB(180, 120, 120) SettingsBtn.Parent = TitleBar
local HideBtn = Instance.new("TextButton") HideBtn.Size = UDim2.new(0, 22, 0, 26) HideBtn.Position = UDim2.new(1, -54, 0, 8) HideBtn.BackgroundTransparency = 1 HideBtn.Text = "HID" HideBtn.Font = Enum.Font.GothamBold HideBtn.TextSize = 9 HideBtn.TextColor3 = Color3.fromRGB(200, 150, 80) HideBtn.Parent = TitleBar
local CloseBtn = Instance.new("TextButton") CloseBtn.Size = UDim2.new(0, 24, 0, 26) CloseBtn.Position = UDim2.new(1, -26, 0, 8) CloseBtn.BackgroundTransparency = 1 CloseBtn.Text = "X" CloseBtn.Font = Enum.Font.GothamBold CloseBtn.TextSize = 11 CloseBtn.TextColor3 = Color3.fromRGB(180, 120, 120) CloseBtn.Parent = TitleBar

-- Chat Frame
local ChatFrame = Instance.new("ScrollingFrame")
ChatFrame.Size = UDim2.new(1, 0, 1, -86)
ChatFrame.Position = UDim2.new(0, 0, 0, 42)
ChatFrame.BackgroundColor3 = Color3.fromRGB(10, 8, 8)
ChatFrame.BorderSizePixel = 0
ChatFrame.ScrollBarThickness = 3
ChatFrame.ScrollBarImageColor3 = Color3.fromRGB(60, 20, 20)
ChatFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
ChatFrame.Parent = Main

local ChatLayout = Instance.new("UIListLayout") ChatLayout.SortOrder = Enum.SortOrder.LayoutOrder ChatLayout.Padding = UDim.new(0, 6) ChatLayout.Parent = ChatFrame
local ChatPadding = Instance.new("UIPadding") ChatPadding.PaddingTop = UDim.new(0, 8) ChatPadding.PaddingBottom = UDim.new(0, 8) ChatPadding.PaddingLeft = UDim.new(0, 8) ChatPadding.PaddingRight = UDim.new(0, 8) ChatPadding.Parent = ChatFrame

local ScrollBottomBtn = Instance.new("TextButton")
ScrollBottomBtn.Size = UDim2.new(0, 28, 0, 28)
ScrollBottomBtn.Position = UDim2.new(0.5, -14, 1, -80)
ScrollBottomBtn.BackgroundColor3 = Color3.fromRGB(30, 20, 20)
ScrollBottomBtn.Text = "↓"
ScrollBottomBtn.Font = Enum.Font.GothamBold
ScrollBottomBtn.TextSize = 14
ScrollBottomBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ScrollBottomBtn.Visible = false
ScrollBottomBtn.ZIndex = 5
ScrollBottomBtn.Parent = Main

local SBDCorner = Instance.new("UICorner") SBDCorner.CornerRadius = UDim.new(1, 0) SBDCorner.Parent = ScrollBottomBtn
local SBDStroke = Instance.new("UIStroke") SBDStroke.Color = Color3.fromRGB(180, 40, 40) SBDStroke.Thickness = 1.2 SBDStroke.Parent = ScrollBottomBtn

local BottomBar = Instance.new("Frame")
BottomBar.Size = UDim2.new(1, 0, 0, 44)
BottomBar.Position = UDim2.new(0, 0, 1, -44)
BottomBar.BackgroundColor3 = Color3.fromRGB(25, 15, 15)
BottomBar.BorderSizePixel = 0
BottomBar.Parent = Main

local BottomCorner = Instance.new("UICorner") BottomCorner.CornerRadius = UDim.new(0, 12) BottomCorner.Parent = BottomBar

local InputBox = Instance.new("TextBox")
InputBox.Size = UDim2.new(1, -50, 0, 32)
InputBox.Position = UDim2.new(0, 8, 0, 6)
InputBox.BackgroundColor3 = Color3.fromRGB(45, 22, 22)
InputBox.BorderSizePixel = 0
InputBox.PlaceholderText = "Type .hack @user / request script..."
InputBox.PlaceholderColor3 = Color3.fromRGB(180, 130, 130)
InputBox.Text = ""
InputBox.Font = Enum.Font.Gotham
InputBox.TextSize = 12
InputBox.TextColor3 = Color3.fromRGB(240, 230, 230)
InputBox.ClearTextOnFocus = false
InputBox.Parent = BottomBar

local InputCorner = Instance.new("UICorner") InputCorner.CornerRadius = UDim.new(0, 8) InputCorner.Parent = InputBox

local SendBtn = Instance.new("TextButton")
SendBtn.Size = UDim2.new(0, 32, 0, 32)
SendBtn.Position = UDim2.new(1, -38, 0, 6)
SendBtn.BackgroundColor3 = Color3.fromRGB(180, 20, 20)
SendBtn.Text = ">"
SendBtn.Font = Enum.Font.GothamBold
SendBtn.TextSize = 13
SendBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
SendBtn.Parent = BottomBar

local SendCorner = Instance.new("UICorner") SendCorner.CornerRadius = UDim.new(1, 0) SendCorner.Parent = SendBtn

-- History & Settings Panels
local HistoryFrame = Instance.new("ScrollingFrame")
HistoryFrame.Size = UDim2.new(1, 0, 1, -80) HistoryFrame.Position = UDim2.new(0, 0, 0, 42) HistoryFrame.BackgroundColor3 = Color3.fromRGB(15, 12, 12) HistoryFrame.BorderSizePixel = 0 HistoryFrame.Visible = false HistoryFrame.ScrollBarThickness = 3 HistoryFrame.CanvasSize = UDim2.new(0, 0, 0, 0) HistoryFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y HistoryFrame.Parent = Main
local HistoryLayout = Instance.new("UIListLayout") HistoryLayout.SortOrder = Enum.SortOrder.LayoutOrder HistoryLayout.Padding = UDim.new(0, 6) HistoryLayout.Parent = HistoryFrame
local HistoryPadding = Instance.new("UIPadding") HistoryPadding.PaddingTop = UDim.new(0, 8) HistoryPadding.PaddingBottom = UDim.new(0, 8) HistoryPadding.PaddingLeft = UDim.new(0, 8) HistoryPadding.PaddingRight = UDim.new(0, 8) HistoryPadding.Parent = HistoryFrame

local HistoryBackBtn = Instance.new("TextButton")
HistoryBackBtn.Size = UDim2.new(1, 0, 0, 28) HistoryBackBtn.Position = UDim2.new(0, 0, 1, -34) HistoryBackBtn.BackgroundColor3 = Color3.fromRGB(180, 20, 20) HistoryBackBtn.Text = "Back to Chat" HistoryBackBtn.Font = Enum.Font.GothamBold HistoryBackBtn.TextSize = 11 HistoryBackBtn.TextColor3 = Color3.fromRGB(255, 255, 255) HistoryBackBtn.Parent = Main HistoryBackBtn.Visible = false
local HBC = Instance.new("UICorner") HBC.CornerRadius = UDim.new(0, 6) HBC.Parent = HistoryBackBtn

local SettingsFrame = Instance.new("ScrollingFrame")
SettingsFrame.Size = UDim2.new(1, 0, 1, -42) SettingsFrame.Position = UDim2.new(0, 0, 0, 42) SettingsFrame.BackgroundColor3 = Color3.fromRGB(15, 12, 12) SettingsFrame.BorderSizePixel = 0 SettingsFrame.Visible = false SettingsFrame.ScrollBarThickness = 3 SettingsFrame.CanvasSize = UDim2.new(0, 0, 0, 280) SettingsFrame.Parent = Main
local SettingsPadding = Instance.new("UIPadding") SettingsPadding.PaddingTop = UDim.new(0, 8) SettingsPadding.PaddingLeft = UDim.new(0, 8) SettingsPadding.PaddingRight = UDim.new(0, 8) SettingsPadding.PaddingBottom = UDim.new(0, 10) SettingsPadding.Parent = SettingsFrame

local SecAI = Instance.new("TextLabel") SecAI.Size = UDim2.new(1, 0, 0, 18) SecAI.BackgroundTransparency = 1 SecAI.Text = "1. Select AI Engine:" SecAI.Font = Enum.Font.GothamBold SecAI.TextSize = 11 SecAI.TextColor3 = Color3.fromRGB(255, 80, 80) SecAI.TextXAlignment = Enum.TextXAlignment.Left SecAI.Parent = SettingsFrame

local BtnMistral = Instance.new("TextButton") BtnMistral.Size = UDim2.new(1, 0, 0, 22) BtnMistral.Position = UDim2.new(0, 0, 0, 20) BtnMistral.BackgroundColor3 = Color3.fromRGB(180, 20, 20) BtnMistral.Text = "Mistral (Codestral Latest)" BtnMistral.Font = Enum.Font.GothamBold BtnMistral.TextSize = 10 BtnMistral.TextColor3 = Color3.fromRGB(255, 255, 255) BtnMistral.Parent = SettingsFrame
local MistralC = Instance.new("UICorner") MistralC.CornerRadius = UDim.new(0, 6) MistralC.Parent = BtnMistral

local BtnOR = Instance.new("TextButton") BtnOR.Size = UDim2.new(1, 0, 0, 22) BtnOR.Position = UDim2.new(0, 0, 0, 46) BtnOR.BackgroundColor3 = Color3.fromRGB(45, 22, 22) BtnOR.Text = "OpenRouter (DeepSeek)" BtnOR.Font = Enum.Font.GothamBold BtnOR.TextSize = 10 BtnOR.TextColor3 = Color3.fromRGB(255, 255, 255) BtnOR.Parent = SettingsFrame
local ORC = Instance.new("UICorner") ORC.CornerRadius = UDim.new(0, 6) ORC.Parent = BtnOR

local SecLang = Instance.new("TextLabel") SecLang.Size = UDim2.new(1, 0, 0, 18) SecLang.Position = UDim2.new(0, 0, 0, 78) SecLang.BackgroundTransparency = 1 SecLang.Text = "2. Select Language:" SecLang.Font = Enum.Font.GothamBold SecLang.TextSize = 11 SecLang.TextColor3 = Color3.fromRGB(255, 80, 80) SecLang.TextXAlignment = Enum.TextXAlignment.Left SecLang.Parent = SettingsFrame

local BtnLangID = Instance.new("TextButton") BtnLangID.Size = UDim2.new(0.48, 0, 0, 22) BtnLangID.Position = UDim2.new(0, 0, 0, 100) BtnLangID.BackgroundColor3 = Color3.fromRGB(45, 22, 22) BtnLangID.Text = "🇲🇨 Indonesia" BtnLangID.Font = Enum.Font.GothamBold BtnLangID.TextSize = 10 BtnLangID.TextColor3 = Color3.fromRGB(255, 255, 255) BtnLangID.Parent = SettingsFrame
local IDC = Instance.new("UICorner") IDC.CornerRadius = UDim.new(0, 6) IDC.Parent = BtnLangID

local BtnLangEN = Instance.new("TextButton") BtnLangEN.Size = UDim2.new(0.48, 0, 0, 22) BtnLangEN.Position = UDim2.new(0.52, 0, 0, 100) BtnLangEN.BackgroundColor3 = Color3.fromRGB(180, 20, 20) BtnLangEN.Text = "🇺🇸 English" BtnLangEN.Font = Enum.Font.GothamBold BtnLangEN.TextSize = 10 BtnLangEN.TextColor3 = Color3.fromRGB(255, 255, 255) BtnLangEN.Parent = SettingsFrame
local ENC = Instance.new("UICorner") ENC.CornerRadius = UDim.new(0, 6) ENC.Parent = BtnLangEN

local SecKey = Instance.new("TextLabel") SecKey.Size = UDim2.new(1, 0, 0, 18) SecKey.Position = UDim2.new(0, 0, 0, 128) SecKey.BackgroundTransparency = 1 SecKey.Text = "3. Custom API Key:" SecKey.Font = Enum.Font.GothamBold SecKey.TextSize = 11 SecKey.TextColor3 = Color3.fromRGB(255, 80, 80) SecKey.TextXAlignment = Enum.TextXAlignment.Left SecKey.Parent = SettingsFrame

local LblMistralKey = Instance.new("TextLabel") LblMistralKey.Size = UDim2.new(1, 0, 0, 14) LblMistralKey.Position = UDim2.new(0, 0, 0, 150) LblMistralKey.BackgroundTransparency = 1 LblMistralKey.Text = "Mistral Key:" LblMistralKey.Font = Enum.Font.Gotham LblMistralKey.TextSize = 10 LblMistralKey.TextColor3 = Color3.fromRGB(200, 200, 200) LblMistralKey.TextXAlignment = Enum.TextXAlignment.Left LblMistralKey.Parent = SettingsFrame
local BoxMistralKey = Instance.new("TextBox") BoxMistralKey.Size = UDim2.new(1, 0, 0, 20) BoxMistralKey.Position = UDim2.new(0, 0, 0, 166) BoxMistralKey.BackgroundColor3 = Color3.fromRGB(30, 18, 18) BoxMistralKey.BorderSizePixel = 0 BoxMistralKey.Text = Config.MistralKey BoxMistralKey.Font = Enum.Font.Gotham BoxMistralKey.TextSize = 10 BoxMistralKey.TextColor3 = Color3.fromRGB(255, 200, 200) BoxMistralKey.ClearTextOnFocus = false BoxMistralKey.Parent = SettingsFrame
local MKC = Instance.new("UICorner") MKC.CornerRadius = UDim.new(0, 6) MKC.Parent = BoxMistralKey

local LblORKey = Instance.new("TextLabel") LblORKey.Size = UDim2.new(1, 0, 0, 14) LblORKey.Position = UDim2.new(0, 0, 0, 190) LblORKey.BackgroundTransparency = 1 LblORKey.Text = "OpenRouter Key:" LblORKey.Font = Enum.Font.Gotham LblORKey.TextSize = 10 LblORKey.TextColor3 = Color3.fromRGB(200, 200, 200) LblORKey.TextXAlignment = Enum.TextXAlignment.Left LblORKey.Parent = SettingsFrame
local BoxORKey = Instance.new("TextBox") BoxORKey.Size = UDim2.new(1, 0, 0, 20) BoxORKey.Position = UDim2.new(0, 0, 0, 206) BoxORKey.BackgroundColor3 = Color3.fromRGB(30, 18, 18) BoxORKey.BorderSizePixel = 0 BoxORKey.Text = Config.OpenRouterKey BoxORKey.Font = Enum.Font.Gotham BoxORKey.TextSize = 10 BoxORKey.TextColor3 = Color3.fromRGB(255, 200, 200) BoxORKey.ClearTextOnFocus = false BoxORKey.Parent = SettingsFrame
local ORKC = Instance.new("UICorner") ORKC.CornerRadius = UDim.new(0, 6) ORC = BoxORKey -- fixed variable mapping

local function UpdateSettingsUI()
	BtnMistral.BackgroundColor3 = (Config.SelectedAI == "Mistral") and Color3.fromRGB(180, 20, 20) or Color3.fromRGB(45, 22, 22)
	BtnOR.BackgroundColor3 = (Config.SelectedAI == "OpenRouter") and Color3.fromRGB(180, 20, 20) or Color3.fromRGB(45, 22, 22)

	BtnLangID.BackgroundColor3 = (Config.Language == "ID") and Color3.fromRGB(180, 20, 20) or Color3.fromRGB(45, 22, 22)
	BtnLangEN.BackgroundColor3 = (Config.Language == "EN") and Color3.fromRGB(180, 20, 20) or Color3.fromRGB(45, 22, 22)

	BoxMistralKey.Text = Config.MistralKey
	BoxORKey.Text = Config.OpenRouterKey

	local aiDisplay = (Config.SelectedAI == "OpenRouter") and "OpenRouter" or "Codestral"

	StatusText.Text = "online (" .. aiDisplay .. " | " .. Config.Language .. ")"
	InputBox.PlaceholderText = (Config.Language == "ID") and "Ketik .hack @user / minta script..." or "Type .hack @user / request script..."
end

-- Initialize UI values matching loaded configuration
UpdateSettingsUI()

BtnMistral.MouseButton1Click:Connect(function()
	Config.SelectedAI = "Mistral"
	UpdateSettingsUI()
	SaveConfig()
end)

BtnOR.MouseButton1Click:Connect(function()
	Config.SelectedAI = "OpenRouter"
	UpdateSettingsUI()
	SaveConfig()
end)

BtnLangID.MouseButton1Click:Connect(function()
	Config.Language = "ID"
	UpdateSettingsUI()
	SaveConfig()
end)

BtnLangEN.MouseButton1Click:Connect(function()
	Config.Language = "EN"
	UpdateSettingsUI()
	SaveConfig()
end)

BoxMistralKey.FocusLost:Connect(function()
	Config.MistralKey = BoxMistralKey.Text
	SaveConfig()
end)

BoxORKey.FocusLost:Connect(function()
	Config.OpenRouterKey = BoxORKey.Text
	SaveConfig()
end)

local BackBtn = Instance.new("TextButton")
BackBtn.Size = UDim2.new(1, 0, 0, 28) BackBtn.Position = UDim2.new(0, 0, 0, 240) BackBtn.BackgroundColor3 = Color3.fromRGB(180, 20, 20) BackBtn.Text = "Save & Return" BackBtn.Font = Enum.Font.GothamBold BackBtn.TextSize = 11 BackBtn.TextColor3 = Color3.fromRGB(255, 255, 255) BackBtn.Parent = SettingsFrame
local BackC = Instance.new("UICorner") BackC.CornerRadius = UDim.new(0, 6) BackC.Parent = BackBtn

SettingsBtn.MouseButton1Click:Connect(function()
	ChatFrame.Visible = false HistoryFrame.Visible = false HistoryBackBtn.Visible = false BottomBar.Visible = false ScrollBottomBtn.Visible = false SettingsFrame.Visible = true
end)

BackBtn.MouseButton1Click:Connect(function()
	if BoxMistralKey.Text ~= "" then Config.MistralKey = BoxMistralKey.Text end
	if BoxORKey.Text ~= "" then Config.OpenRouterKey = BoxORKey.Text end
	SaveConfig()
	SettingsFrame.Visible = false HistoryFrame.Visible = false HistoryBackBtn.Visible = false ChatFrame.Visible = true BottomBar.Visible = true
end)

HideBtn.MouseButton1Click:Connect(function() Main.Visible = false OpenFloatBtn.Visible = true end)
OpenFloatBtn.MouseButton1Click:Connect(function() OpenFloatBtn.Visible = false Main.Visible = true end)

local floatDragging, floatInput, floatStart, floatPos
OpenFloatBtn.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		floatDragging = true floatStart = input.Position floatPos = OpenFloatBtn.Position
		input.Changed:Connect(function() if input.UserInputState == Enum.UserInputState.End then floatDragging = false end end)
	end
end)
OpenFloatBtn.InputChanged:Connect(function(input) if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then floatInput = input end end)
UserInputService.InputChanged:Connect(function(input)
	if input == floatInput and floatDragging then
		local delta = input.Position - floatStart
		OpenFloatBtn.Position = UDim2.new(floatPos.X.Scale, floatPos.X.Offset + delta.X, floatPos.Y.Scale, floatPos.Y.Offset + delta.Y)
	end
end)

local isClosing = false
CloseBtn.MouseButton1Click:Connect(function()
	if isClosing then return end
	isClosing = true
	local tweenInfo = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local sizeTween = TweenService:Create(Main, tweenInfo, {Size = UDim2.new(0, 0, 0, 0)})
	sizeTween:Play()
	sizeTween.Completed:Connect(function()
		ScreenGui:Destroy()
		NotifScreenGui:Destroy()
	end)
end)

local dragging, dragInput, dragStart, startPos
TitleBar.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true dragStart = input.Position startPos = Main.Position
		input.Changed:Connect(function() if input.UserInputState == Enum.UserInputState.End then dragging = false end end)
	end
end)
TitleBar.InputChanged:Connect(function(input) if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then dragInput = input end end)
UserInputService.InputChanged:Connect(function(input)
	if input == dragInput and dragging then
		local delta = input.Position - dragStart
		Main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
	end
end)

-- ============================================================
-- MANUAL SCROLL MONITORING
-- ============================================================
local function CheckScrollPosition()
	local canvasPos = ChatFrame.CanvasPosition.Y
	local maxCanvas = ChatFrame.AbsoluteCanvasSize.Y - ChatFrame.AbsoluteSize.Y
	if maxCanvas > 0 and (maxCanvas - canvasPos) > 120 then
		ScrollBottomBtn.Visible = true
	else
		ScrollBottomBtn.Visible = false
	end
end

ChatFrame:GetPropertyChangedSignal("CanvasPosition"):Connect(CheckScrollPosition)

ChatLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	local contentHeight = ChatLayout.AbsoluteContentSize.Y + 20
	ChatFrame.CanvasSize = UDim2.new(0, 0, 0, contentHeight)
	CheckScrollPosition()
end)

ScrollBottomBtn.MouseButton1Click:Connect(function()
	ChatFrame.CanvasPosition = Vector2.new(0, ChatFrame.AbsoluteCanvasSize.Y)
	ScrollBottomBtn.Visible = false
end)

local AddMessage

local function LoadSessionUI(session)
	activeSession = session
	for _, child in ipairs(ChatFrame:GetChildren()) do
		if child:IsA("Frame") then child:Destroy() end
	end
	for _, msg in ipairs(session.Messages) do
		AddMessage(msg.Text, msg.IsUser, true)
	end
end

local function RefreshHistoryUI()
	for _, child in ipairs(HistoryFrame:GetChildren()) do
		if child:IsA("TextButton") then child:Destroy() end
	end
	for _, session in ipairs(ChatHistorySessions) do
		local SessBtn = Instance.new("TextButton")
		SessBtn.Size = UDim2.new(1, -16, 0, 34)
		SessBtn.BackgroundColor3 = (session.Id == activeSession.Id) and Color3.fromRGB(120, 20, 20) or Color3.fromRGB(45, 22, 22)
		SessBtn.Text = session.Title
		SessBtn.Font = Enum.Font.GothamBold
		SessBtn.TextSize = 11
		SessBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		SessBtn.Parent = HistoryFrame
		local SC = Instance.new("UICorner") SC.CornerRadius = UDim.new(0, 8) SC.Parent = SessBtn

		SessBtn.MouseButton1Click:Connect(function()
			LoadSessionUI(session)
			HistoryFrame.Visible = false HistoryBackBtn.Visible = false ChatFrame.Visible = true BottomBar.Visible = true
		end)
	end
end

HistoryBtn.MouseButton1Click:Connect(function()
	RefreshHistoryUI()
	ChatFrame.Visible = false SettingsFrame.Visible = false BottomBar.Visible = false ScrollBottomBtn.Visible = false HistoryFrame.Visible = true HistoryBackBtn.Visible = true
end)

HistoryBackBtn.MouseButton1Click:Connect(function()
	HistoryFrame.Visible = false HistoryBackBtn.Visible = false ChatFrame.Visible = true BottomBar.Visible = true CheckScrollPosition()
end)

NewChatBtn.MouseButton1Click:Connect(function()
	local newSess = CreateNewSession("Chat #" .. (#ChatHistorySessions + 1))
	LoadSessionUI(newSess)
	HistoryFrame.Visible = false HistoryBackBtn.Visible = false SettingsFrame.Visible = false ChatFrame.Visible = true BottomBar.Visible = true
end)

-- ============================================================
-- ADD MESSAGE
-- ============================================================
AddMessage = function(text, isUser, skipSave)
	if not skipSave then
		table.insert(activeSession.Messages, {Text = text, IsUser = isUser})
		if isUser and #activeSession.Messages <= 2 then
			activeSession.Title = text:sub(1, 18) .. (#text > 18 and "..." or "")
		end
	end

	local Msg = Instance.new("Frame")
	Msg.Size = UDim2.new(1, 0, 0, 0)
	Msg.BackgroundTransparency = 1
	Msg.AutomaticSize = Enum.AutomaticSize.Y
	Msg.Parent = ChatFrame

	local Bubble = Instance.new("Frame")
	Bubble.Size = UDim2.new(0.85, 0, 0, 0)
	Bubble.BackgroundColor3 = isUser and Color3.fromRGB(120, 20, 20) or Color3.fromRGB(32, 24, 24)
	Bubble.BorderSizePixel = 0
	Bubble.Parent = Msg

	local BubbleCorner = Instance.new("UICorner") BubbleCorner.CornerRadius = UDim.new(0, 10) BubbleCorner.Parent = Bubble

	local Label = Instance.new("TextLabel")
	Label.BackgroundTransparency = 1
	Label.Text = text
	Label.Font = Enum.Font.Gotham
	Label.TextSize = 12
	Label.TextColor3 = Color3.fromRGB(240, 230, 230)
	Label.TextWrapped = true
	Label.TextXAlignment = Enum.TextXAlignment.Left
	Label.TextYAlignment = Enum.TextYAlignment.Top
	Label.Parent = Bubble

	local realTime = os.date("%H:%M")
	local TimeLabel = Instance.new("TextLabel")
	TimeLabel.Size = UDim2.new(1, -12, 0, 12)
	TimeLabel.Position = UDim2.new(0, 0, 1, -16)
	TimeLabel.BackgroundTransparency = 1
	TimeLabel.Text = realTime .. (isUser and " ✓✓" or "")
	TimeLabel.Font = Enum.Font.Gotham
	TimeLabel.TextSize = 9
	TimeLabel.TextColor3 = isUser and Color3.fromRGB(220, 180, 180) or Color3.fromRGB(160, 130, 130)
	TimeLabel.TextXAlignment = Enum.TextXAlignment.Right
	TimeLabel.Parent = Bubble

	local currentRawText = text

	if not isUser then
		local ActionFrame = Instance.new("Frame")
		ActionFrame.Size = UDim2.new(0, 52, 0, 20)
		ActionFrame.Position = UDim2.new(1, -56, 0, 4)
		ActionFrame.BackgroundTransparency = 1
		ActionFrame.Parent = Bubble

		local CopyBtn = Instance.new("TextButton")
		CopyBtn.Size = UDim2.new(0, 24, 0, 20) CopyBtn.Position = UDim2.new(0, 0, 0, 0) CopyBtn.BackgroundColor3 = Color3.fromRGB(50, 25, 25) CopyBtn.Text = "📝" CopyBtn.Font = Enum.Font.GothamBold CopyBtn.TextSize = 11 CopyBtn.TextColor3 = Color3.fromRGB(255, 255, 255) CopyBtn.Parent = ActionFrame
		local CopyCorner = Instance.new("UICorner") CopyCorner.CornerRadius = UDim.new(0, 4) CopyCorner.Parent = CopyBtn

		local ExecBtn = Instance.new("TextButton")
		ExecBtn.Size = UDim2.new(0, 24, 0, 20) ExecBtn.Position = UDim2.new(0, 26, 0, 0) ExecBtn.BackgroundColor3 = Color3.fromRGB(20, 60, 25) ExecBtn.Text = "📩" ExecBtn.Font = Enum.Font.GothamBold ExecBtn.TextSize = 11 ExecBtn.TextColor3 = Color3.fromRGB(255, 255, 255) ExecBtn.Parent = ActionFrame
		local ExecCorner = Instance.new("UICorner") ExecCorner.CornerRadius = UDim.new(0, 4) ExecCorner.Parent = ExecBtn

		CopyBtn.MouseButton1Click:Connect(function()
			local scriptOnly = ExtractScriptOnly(currentRawText)
			if CopyToClipboard(scriptOnly) then
				CopyBtn.BackgroundColor3 = Color3.fromRGB(20, 100, 20)
				task.wait(1)
				CopyBtn.BackgroundColor3 = Color3.fromRGB(50, 25, 25)
			end
		end)

		ExecBtn.MouseButton1Click:Connect(function()
			local success, err = ExecuteScript(currentRawText)
			if success then
				ExecBtn.BackgroundColor3 = Color3.fromRGB(0, 150, 50)
				task.wait(1)
				ExecBtn.BackgroundColor3 = Color3.fromRGB(20, 60, 25)
			else
				ExecBtn.BackgroundColor3 = Color3.fromRGB(150, 20, 20)
				warn("[DarkGPT Execute Error]:", err)
				task.wait(1)
				ExecBtn.BackgroundColor3 = Color3.fromRGB(20, 60, 25)
			end
		end)
	end

	if isUser then Bubble.Position = UDim2.new(0.15, 0, 0, 0) end

	local function UpdateBubbleHeight(newText)
		if newText then currentRawText = newText end
		local txtToMeasure = newText or Label.Text
		local maxTxtWidth = math.max(120, ChatFrame.AbsoluteSize.X * 0.85 - 20)
		local bounds = TextService:GetTextSize(txtToMeasure, 12, Enum.Font.Gotham, Vector2.new(maxTxtWidth, 100000))
		
		local topPadding = isUser and 8 or 28
		Label.Position = UDim2.new(0, 10, 0, topPadding)
		Label.Size = UDim2.new(1, -20, 0, bounds.Y)
		
		local totalHeight = topPadding + bounds.Y + 22
		Bubble.Size = UDim2.new(0.85, 0, 0, totalHeight)
	end

	task.defer(function()
		UpdateBubbleHeight()
	end)
	return Label, Bubble, Msg, UpdateBubbleHeight
end

-- ============================================================
-- TYPEWRITER ANIMATION & NOTIFICATION TRIGGER
-- ============================================================
local function ShowTypingBubble()
	StatusText.Text = (Config.Language == "ID") and "mengetik..." or "typing..."
	
	local Label, Bubble, Msg, UpdateHeight = AddMessage("Dark GPT : .", false, true)
	
	local dots = {"Dark GPT : .", "Dark GPT : ..", "Dark GPT : ...", "Dark GPT : ...."}
	local dotIdx = 1
	local isTypingActive = true

	local thread = task.spawn(function()
		while isTypingActive do
			dotIdx = (dotIdx % 4) + 1
			Label.Text = dots[dotIdx]
			UpdateHeight(dots[dotIdx])
			task.wait(0.2)
		end
	end)

	local function StopTyping(rawResponseText)
		isTypingActive = false
		task.cancel(thread)
		
		local aiDisplay = (Config.SelectedAI == "OpenRouter") and "OpenRouter" or "Codestral"

		StatusText.Text = "online (" .. aiDisplay .. " | " .. Config.Language .. ")"
		
		local fullText = "Dark GPT : " .. rawResponseText
		table.insert(activeSession.Messages, {Text = fullText, IsUser = false})

		local startIndex = #("Dark GPT : ") + 1
		local totalLen = #fullText
		local chunkSize = 16

		for i = startIndex, totalLen, chunkSize do
			local currentChunk = fullText:sub(1, i)
			Label.Text = currentChunk
			UpdateHeight(currentChunk)
			task.wait()
		end
		
		Label.Text = fullText
		UpdateHeight(fullText)
		
		ShowTopNotification(Config.Language == "ID" and "✅ Respon DarkGPT Siap!" or "✅ DarkGPT response ready!", 7, rawResponseText)
	end

	return StopTyping
end

-- ============================================================
-- AI REQUEST ENGINE WITH LIVE CONTEXT
-- ============================================================
local function RequestAI()
	local aiType = string.lower(Config.SelectedAI)
	local url, headers, body

	local langDirective = (Config.Language == "ID") 
		and "\n\nIMPORTANT: Respond in Indonesian." 
		or "\n\nIMPORTANT: Respond in English."

	local liveContext = GetGameAndPlayerContext()
	local fullSystemPrompt = SYSTEM_PROMPT .. liveContext .. langDirective

	if aiType:find("openrouter") then
		url = "https://openrouter.ai/api/v1/chat/completions"
		headers = {["Content-Type"] = "application/json", ["Authorization"] = "Bearer " .. Config.OpenRouterKey, ["HTTP-Referer"] = "https://roblox.com", ["X-Title"] = "DarkGPT"}

		local formattedMessages = {{role = "system", content = fullSystemPrompt}}
		for _, msg in ipairs(activeSession.Messages) do
			local cleanText = msg.Text:gsub("^.-%s*:%s*", "")
			table.insert(formattedMessages, {role = msg.IsUser and "user" or "assistant", content = cleanText})
		end
		body = HttpService:JSONEncode({
			model = "deepseek/deepseek-chat", 
			messages = formattedMessages, 
			max_tokens = 8192
		})
	else
		-- Mistral AI Endpoint (Codestral Latest)
		url = "https://api.mistral.ai/v1/chat/completions"
		headers = {["Content-Type"] = "application/json", ["Authorization"] = "Bearer " .. Config.MistralKey}

		local formattedMessages = {{role = "system", content = fullSystemPrompt}}
		for _, msg in ipairs(activeSession.Messages) do
			local cleanText = msg.Text:gsub("^.-%s*:%s*", "")
			table.insert(formattedMessages, {role = msg.IsUser and "user" or "assistant", content = cleanText})
		end
		body = HttpService:JSONEncode({
			model = "codestral-latest", 
			messages = formattedMessages, 
			max_tokens = 8192,
			temperature = 0.2
		})
	end

	local response
	local success, err = pcall(function()
		response = CustomHttpRequest({Url = url, Method = "POST", Headers = headers, Body = body})
	end)

	if not success or not response then
		return "Error: Executor blocked HTTP Request. Please enable 'Allow HTTP'."
	end

	if response and response.StatusCode == 200 then
		local decodeSuccess, decoded = pcall(function() return HttpService:JSONDecode(response.Body) end)
		if not decodeSuccess then return "Error: Failed to parse JSON response." end

		if decoded and decoded.choices and decoded.choices[1] and decoded.choices[1].message then
			return decoded.choices[1].message.content
		end
	else
		local code = response and response.StatusCode or "Unknown"
		return "API Error [" .. tostring(code) .. "]: Re-check your API Key in CFG."
	end

	return "Failed to get a response from " .. Config.SelectedAI
end

local isThinking = false

local function SendMessage()
	if isThinking or isClosing then return end

	local text = InputBox.Text
	if text == "" or text:match("^%s*$") then return end

	local robloxName = (LocalPlayer and LocalPlayer.Name) or "User"
	AddMessage(robloxName .. " : " .. text, true)
	InputBox.Text = ""

	isThinking = true
	InputBox.TextEditable = false
	SendBtn.Active = false

	task.spawn(function()
		local finishTypingAnim = ShowTypingBubble()
		local aiResponse = RequestAI()
		finishTypingAnim(aiResponse)

		isThinking = false
		InputBox.TextEditable = true
		SendBtn.Active = true
	end)
end

SendBtn.MouseButton1Click:Connect(SendMessage)
InputBox.FocusLost:Connect(function(enter) if enter then SendMessage() end end)

if activeSession and #activeSession.Messages > 0 then
	for _, msg in ipairs(activeSession.Messages) do
		AddMessage(msg.Text, msg.IsUser, true)
	end
else
	task.defer(function()
		AddMessage("Dark GPT : Welcome!!! Type .hack @username to lookup a player!", false)
	end)
end