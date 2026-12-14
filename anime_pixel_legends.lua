-- outdoor suite :: ANIME PIXEL LEGENDS
-- Version 1.0.0
-- Menu: RightShift  |  UI-driven autofarm, gacha automation, ESP, utilities
-- Pure ScreenGui. Works with or without executor hooks.

local VERSION = "1.0.0"

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local VirtualUser = game:GetService("VirtualUser")
local TeleportService = game:GetService("TeleportService")

local LocalPlayer = Players.LocalPlayer

----------------------------------------------------------------------
-- theme
----------------------------------------------------------------------
local THEME = {
	bg = Color3.fromRGB(10, 8, 22),
	sidebar = Color3.fromRGB(13, 10, 28),
	panel = Color3.fromRGB(19, 15, 38),
	panel2 = Color3.fromRGB(29, 23, 56),
	stroke = Color3.fromRGB(56, 48, 104),
	accent = Color3.fromRGB(139, 92, 246),
	accent2 = Color3.fromRGB(34, 211, 238),
	accentDim = Color3.fromRGB(86, 62, 168),
	text = Color3.fromRGB(241, 239, 252),
	muted = Color3.fromRGB(152, 146, 184),
	green = Color3.fromRGB(96, 224, 145),
	seen = Color3.fromRGB(96, 224, 145),
	unseen = Color3.fromRGB(255, 72, 88),
	amber = Color3.fromRGB(246, 186, 84),
	red = Color3.fromRGB(255, 86, 98),
	ally = Color3.fromRGB(34, 211, 238),
	white = Color3.fromRGB(255, 255, 255),
}

----------------------------------------------------------------------
-- config + state
----------------------------------------------------------------------
local cfg = {
	auto_battle = true,
	auto_retry = true,
	auto_ultimate = true,
	auto_claim = true,
	auto_hatch = false,
	farm_delay = 0.5,
	custom_enabled = false,
	custom_label = "",
	custom_delay = 0.5,

	summon_enabled = false,
	summon_stop = true,
	summon_stop_rarity = "Divine",
	summon_delay = 0.35,
	crest_enabled = false,
	crest_delay = 0.5,
	sell_enabled = false,
	sell_delay = 1.0,

	esp_players = true,
	esp_boxes = true,
	esp_lines = true,
	esp_line_origin = "Top",
	esp_names = true,
	esp_distance = true,
	esp_health = true,
	esp_seen = true,
	esp_team_check = true,
	esp_max_dist = 600,
	esp_objects = false,
	esp_obj_filter = "egg,chest,shiny,beast,portal,orb",
	esp_obj_max = 32,
	esp_obj_lines = true,
	esp_obj_max_dist = 400,

	anti_afk = true,
	pause_in_menu = true,
}

local KEYCODES = {
	E = Enum.KeyCode.E,
	Q = Enum.KeyCode.Q,
	F = Enum.KeyCode.F,
	R = Enum.KeyCode.R,
	G = Enum.KeyCode.G,
	LeftAlt = Enum.KeyCode.LeftAlt,
}

local menuOpen = false
local frameErrors = 0
local lastFrameErrorLog = 0
local status = { targets = 0, objects = 0, aim = "idle", locked = nil }
local markerCount = 0
local objectCount = 0
local syncers = {}
local api = { _buttons = {} }
local showToast = nil

local function clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

local function roundStep(v, step)
	if step <= 0 then return v end
	return tonumber(string.format("%.4f", math.floor(v / step + 0.5) * step)) or v
end

----------------------------------------------------------------------
-- log
----------------------------------------------------------------------
local LOG_MAX = 160
local logLines = {}
local logListeners = {}

local function timestamp()
	local ok, stamp = pcall(os.date, "%H:%M:%S")
	if ok and type(stamp) == "string" then return stamp end
	return string.format("%05.1f", os.clock())
end

local function log(kind, message)
	kind = kind or "info"
	local line = { kind = kind, text = tostring(message), stamp = timestamp() }
	logLines[#logLines + 1] = line
	while #logLines > LOG_MAX do
		table.remove(logLines, 1)
	end
	print(string.format("[aplane] %s", line.text))
	for _, listener in ipairs(logListeners) do
		pcall(listener, line)
	end
end

local function setConfig(key, value, quiet)
	if cfg[key] == nil then return false end
	cfg[key] = value
	local sync = syncers[key]
	if sync then pcall(sync, value) end
	if not quiet then
		log("info", string.format("%s = %s", tostring(key), tostring(value)))
	end
	return true
end

local function registerSync(key, fn)
	syncers[key] = fn
	pcall(fn, cfg[key])
end

----------------------------------------------------------------------
-- gui utilities
----------------------------------------------------------------------
local function getPlayerGui()
	if LocalPlayer == nil then return nil end
	local ok, gui = pcall(function()
		return LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 5)
	end)
	if ok then return gui end
	return nil
end

local function new(class, props, parent)
	local inst = Instance.new(class)
	if props then
		for k, v in pairs(props) do
			if k ~= "Parent" then
				inst[k] = v
			end
		end
	end
	if parent ~= nil then
		inst.Parent = parent
	end
	return inst
end

local function roundCorner(inst, px)
	new("UICorner", { CornerRadius = UDim.new(0, px) }, inst)
	return inst
end

local function addStroke(inst, color, thickness, transparency)
	return new("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
	}, inst)
end

local function gradient(inst, c1, c2, rotation)
	new("UIGradient", {
		Color = ColorSequence.new(c1, c2),
		Rotation = rotation or 0,
	}, inst)
	return inst
end

local menuGui = nil
local menuWindow = nil
local fadeIn = nil
local sframe = nil
local statusLabel = nil
local tabButtons = {}
local pages = {}
local currentTab = "farm"
local termFrame = nil
local termScroll = nil
local termNodes = {}
local silentMethodLabel = nil


----------------------------------------------------------------------
-- menu widgets
----------------------------------------------------------------------
local function createBuilder(page)
	local b = { page = page, y = 0, cursor = 0, panel = nil, panelTop = 0 }

	function b:close()
		if self.panel == nil then return end
		self.panel.Size = UDim2.new(1, -10, 0, self.cursor + 8)
		local bottom = self.panelTop + self.cursor + 8
		self.y = bottom + 10
		self.panel = nil
	end

	function b:section(title)
		self:close()
		local header = new("TextLabel", {
			Text = string.upper(title),
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -10, 0, 16),
			Position = UDim2.new(0, 4, 0, self.y),
			Font = Enum.Font.GothamBold,
			TextSize = 11,
			TextColor3 = THEME.accent,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, self.page)
		header.Name = "section_" .. title
		self.y = self.y + 20
		self.panelTop = self.y
		self.cursor = 4
		self.panel = roundCorner(new("Frame", {
			BackgroundColor3 = THEME.panel,
			BackgroundTransparency = 0.04,
			Size = UDim2.new(1, -10, 0, 0),
			Position = UDim2.new(0, 0, 0, self.y),
			BorderSizePixel = 0,
		}, self.page), 10)
		addStroke(self.panel, THEME.stroke, 1, 0.35)
	end

	function b:toggle(key, label, desc)
		local y = self.cursor
		local row = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 50),
			Position = UDim2.new(0, 0, 0, y),
		}, self.panel)

		new("TextLabel", {
			Text = label,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -80, 0, 18),
			Position = UDim2.new(0, 14, 0, 7),
			Font = Enum.Font.GothamMedium,
			TextSize = 13,
			TextColor3 = THEME.text,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, row)
		new("TextLabel", {
			Text = desc or "",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -80, 0, 14),
			Position = UDim2.new(0, 14, 0, 26),
			Font = Enum.Font.Gotham,
			TextSize = 10,
			TextColor3 = THEME.muted,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, row)
		local switch = roundCorner(new("Frame", {
			BackgroundColor3 = THEME.panel2,
			Size = UDim2.new(0, 40, 0, 22),
			Position = UDim2.new(1, -54, 0, 14),
			BorderSizePixel = 0,
		}, row), 11)
		addStroke(switch, THEME.stroke, 1, 0.2)
		local knob = roundCorner(new("Frame", {
			BackgroundColor3 = THEME.muted,
			Size = UDim2.new(0, 16, 0, 16),
			Position = UDim2.new(0, 3, 0, 3),
			BorderSizePixel = 0,
		}, switch), 8)

		local function sync(value)
			local on = value and true or false
			switch.BackgroundColor3 = on and THEME.accent or THEME.panel2
			knob.BackgroundColor3 = on and THEME.bg or THEME.muted
			knob.Position = UDim2.new(0, on and 21 or 3, 0, 3)
		end

		local button = new("TextButton", {
			Text = "",
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Size = UDim2.new(1, 0, 1, 0),
			Position = UDim2.new(0, 0, 0, 0),
			BorderSizePixel = 0,
		}, row)
		button.Name = "toggle_" .. key
		button.MouseButton1Click:Connect(function()
			setConfig(key, not cfg[key])
		end)

		registerSync(key, sync)
		api._buttons[key] = button
		self.cursor = y + 50
	end

	function b:slider(key, label, minValue, maxValue, step, desc)
		local y = self.cursor
		local row = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 58),
			Position = UDim2.new(0, 0, 0, y),
		}, self.panel)

		new("TextLabel", {
			Text = label,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -110, 0, 18),
			Position = UDim2.new(0, 14, 0, 6),
			Font = Enum.Font.GothamMedium,
			TextSize = 13,
			TextColor3 = THEME.text,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, row)
		if desc then
			new("TextLabel", {
				Text = desc,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -110, 0, 14),
				Position = UDim2.new(0, 14, 0, 23),
				Font = Enum.Font.Gotham,
				TextSize = 10,
				TextColor3 = THEME.muted,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, row)
		end
		local valueLabel = new("TextLabel", {
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.new(0, 70, 0, 18),
			Position = UDim2.new(1, -84, 0, 6),
			Font = Enum.Font.GothamBold,
			TextSize = 12,
			TextColor3 = THEME.accent,
			TextXAlignment = Enum.TextXAlignment.Right,
		}, row)

		local trackY = desc and 46 or 38
		local track = roundCorner(new("Frame", {
			BackgroundColor3 = THEME.panel2,
			Size = UDim2.new(1, -28, 0, 6),
			Position = UDim2.new(0, 14, 0, trackY),
			BorderSizePixel = 0,
			Active = true,
		}, row), 3)
		local fill = roundCorner(new("Frame", {
			BackgroundColor3 = THEME.accentDim,
			Size = UDim2.new(0, 0, 1, 0),
			Position = UDim2.new(0, 0, 0, 0),
			BorderSizePixel = 0,
		}, track), 3)
		local knob = roundCorner(new("Frame", {
			BackgroundColor3 = THEME.accent,
			Size = UDim2.new(0, 14, 0, 14),
			Position = UDim2.new(0, 0, 0, -4),
			AnchorPoint = Vector2.new(0.5, 0),
			BorderSizePixel = 0,
		}, track), 7)

		local function fmt(value)
			if step < 1 then return string.format("%.2f", value) end
			return tostring(math.floor(value + 0.5))
		end

		local function sync(value)
			local span = maxValue - minValue
			local frac = 0
			if span > 0 then frac = clamp((value - minValue) / span, 0, 1) end
			fill.Size = UDim2.new(frac, 0, 1, 0)
			knob.Position = UDim2.new(frac, 0, 0, -4)
			valueLabel.Text = fmt(value)
		end

		local dragging = false
		local function setFromX(x)
			local absX = 0
			local absW = 0
			pcall(function()
				absX = track.AbsolutePosition.X
				absW = track.AbsoluteSize.X
			end)
			if absW <= 1 then return end
			local frac = clamp((x - absX) / absW, 0, 1)
			local value = roundStep(minValue + (maxValue - minValue) * frac, step)
			setConfig(key, value, true)
		end

		track.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				setFromX(input.Position.X)
			end
		end)
		UserInputService.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				setFromX(input.Position.X)
			end
		end)
		UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end)

		registerSync(key, sync)
		self.cursor = y + 58
	end

	function b:dropdown(key, label, options, desc)
		local y = self.cursor
		local row = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 50),
			Position = UDim2.new(0, 0, 0, y),
		}, self.panel)

		new("TextLabel", {
			Text = label,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -150, 0, 18),
			Position = UDim2.new(0, 14, 0, 7),
			Font = Enum.Font.GothamMedium,
			TextSize = 13,
			TextColor3 = THEME.text,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, row)
		if desc then
			new("TextLabel", {
				Text = desc,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -150, 0, 14),
				Position = UDim2.new(0, 14, 0, 26),
				Font = Enum.Font.Gotham,
				TextSize = 10,
				TextColor3 = THEME.muted,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, row)
		end

		local button = roundCorner(new("TextButton", {
			Text = "",
			BackgroundColor3 = THEME.panel2,
			AutoButtonColor = false,
			Size = UDim2.new(0, 122, 0, 26),
			Position = UDim2.new(1, -136, 0, 12),
			BorderSizePixel = 0,
			Font = Enum.Font.GothamMedium,
			TextSize = 12,
			TextColor3 = THEME.text,
		}, row), 7)
		addStroke(button, THEME.stroke, 1, 0.2)
		local valueText = new("TextLabel", {
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -18, 1, 0),
			Position = UDim2.new(0, 9, 0, 0),
			Font = Enum.Font.GothamMedium,
			TextSize = 12,
			TextColor3 = THEME.text,
			TextXAlignment = Enum.TextXAlignment.Center,
		}, button)
		new("TextLabel", {
			Text = ">",
			BackgroundTransparency = 1,
			Size = UDim2.new(0, 12, 1, 0),
			Position = UDim2.new(1, -16, 0, 0),
			Font = Enum.Font.GothamBold,
			TextSize = 11,
			TextColor3 = THEME.muted,
			TextXAlignment = Enum.TextXAlignment.Center,
		}, button)

		local function sync(value)
			valueText.Text = tostring(value)
		end
		registerSync(key, sync)

		api._buttons[key] = button
		button.MouseButton1Click:Connect(function()
			local index = 1
			for i, option in ipairs(options) do
				if option == cfg[key] then index = i break end
			end
			index = index % #options + 1
			setConfig(key, options[index])
		end)
		self.cursor = y + 50
	end

	function b:textbox(key, label, placeholder, desc)
		local y = self.cursor
		local row = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 56),
			Position = UDim2.new(0, 0, 0, y),
		}, self.panel)

		new("TextLabel", {
			Text = label,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -20, 0, 18),
			Position = UDim2.new(0, 14, 0, 6),
			Font = Enum.Font.GothamMedium,
			TextSize = 13,
			TextColor3 = THEME.text,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, row)
		if desc then
			new("TextLabel", {
				Text = desc,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -20, 0, 14),
				Position = UDim2.new(0, 14, 0, 22),
				Font = Enum.Font.Gotham,
				TextSize = 10,
				TextColor3 = THEME.muted,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, row)
		end

		local box = roundCorner(new("TextBox", {
			Text = "",
			PlaceholderText = placeholder or "",
			BackgroundColor3 = THEME.panel2,
			ClearTextOnFocus = false,
			Size = UDim2.new(1, -28, 0, 22),
			Position = UDim2.new(0, 14, 0, 34),
			BorderSizePixel = 0,
			Font = Enum.Font.Gotham,
			TextSize = 11,
			TextColor3 = THEME.text,
			PlaceholderColor3 = THEME.muted,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, row), 7)
		addStroke(box, THEME.stroke, 1, 0.2)

		local function sync(value)
			if box:IsFocused() then return end
			box.Text = tostring(value or "")
		end
		registerSync(key, sync)

		box.FocusLost:Connect(function()
			setConfig(key, box.Text)
		end)
		self.cursor = y + 56
	end

	function b:button(label, desc, callback)
		local y = self.cursor
		local row = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 46),
			Position = UDim2.new(0, 0, 0, y),
		}, self.panel)

		new("TextLabel", {
			Text = desc or "",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -150, 1, 0),
			Position = UDim2.new(0, 14, 0, 0),
			Font = Enum.Font.Gotham,
			TextSize = 11,
			TextColor3 = THEME.muted,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
		}, row)

		local button = roundCorner(new("TextButton", {
			Text = label,
			BackgroundColor3 = THEME.accentDim,
			AutoButtonColor = false,
			Size = UDim2.new(0, 118, 0, 26),
			Position = UDim2.new(1, -132, 0, 10),
			BorderSizePixel = 0,
			Font = Enum.Font.GothamBold,
			TextSize = 11,
			TextColor3 = THEME.text,
		}, row), 7)
		button.MouseButton1Click:Connect(function()
			local ok, err = pcall(callback)
			if not ok then log("warn", "button error: " .. tostring(err)) end
		end)
		self.cursor = y + 46
	end

	function b:finish()
		self:close()
		self.page.Size = UDim2.new(1, -10, 0, self.y)
		return self.y
	end

	return b
end

local switchTab = nil

local function makeTab(key, label, y, parent)
	local button = roundCorner(new("TextButton", {
		Text = "",
		BackgroundColor3 = THEME.panel,
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Size = UDim2.new(0, 118, 0, 34),
		Position = UDim2.new(0, 15, 0, y),
		BorderSizePixel = 0,
	}, parent), 8)
	local bar = roundCorner(new("Frame", {
		BackgroundColor3 = THEME.accent,
		Size = UDim2.new(0, 3, 0, 16),
		Position = UDim2.new(0, 8, 0.5, -8),
		BorderSizePixel = 0,
		Visible = false,
	}, button), 2)
	local text = new("TextLabel", {
		Text = label,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -24, 1, 0),
		Position = UDim2.new(0, 20, 0, 0),
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = THEME.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, button)
	tabButtons[key] = { button = button, bar = bar, text = text }
	button.MouseButton1Click:Connect(function()
		switchTab(key)
	end)
	return button
end

local function appendTerminal(line)
	if termFrame == nil then return end
	local color = THEME.muted
	if line.kind == "ok" then
		color = THEME.green
	elseif line.kind == "warn" then
		color = THEME.amber
	elseif line.kind == "danger" then
		color = THEME.red
	end
	local item = new("TextLabel", {
		Text = string.format("[%s] %s", line.stamp, line.text),
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -20, 0, 17),
		Position = UDim2.new(0, 10, 0, 0),
		Font = Enum.Font.Code,
		TextSize = 12,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
	}, termFrame)
	termNodes[#termNodes + 1] = item
	while #termNodes > 80 do
		local oldest = table.remove(termNodes, 1)
		if oldest then oldest:Destroy() end
	end
	for index, node in ipairs(termNodes) do
		node.Position = UDim2.new(0, 10, 0, (index - 1) * 18 + 6)
	end
	termFrame.Size = UDim2.new(1, -4, 0, #termNodes * 18 + 12)
	pcall(function()
		termScroll.CanvasSize = UDim2.new(0, 0, 0, #termNodes * 18 + 12)
		termScroll.CanvasPosition = Vector2.new(0, math.max(0, #termNodes * 18 - 180))
	end)
end


----------------------------------------------------------------------
-- menu
----------------------------------------------------------------------
local function buildMenu()
	local playerGui = getPlayerGui()
	if playerGui == nil then
		return false
	end

	menuGui = new("ScreenGui", {
		Name = "AnimePixelSuite",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 10000,
		Enabled = false,
	}, playerGui)

	menuWindow = roundCorner(new("Frame", {
		BackgroundColor3 = THEME.bg,
		Size = UDim2.new(0, 640, 0, 452),
		Position = UDim2.new(0.5, -320, 0.5, -226),
		BorderSizePixel = 0,
	}, menuGui), 14)
	menuWindow.Name = "window"
	addStroke(menuWindow, THEME.stroke, 1, 0.1)

	local topLine = new("Frame", {
		BackgroundColor3 = THEME.accent,
		BackgroundTransparency = 0.15,
		Size = UDim2.new(1, -28, 0, 2),
		Position = UDim2.new(0, 14, 0, 0),
		BorderSizePixel = 0,
	}, menuWindow)
	roundCorner(topLine, 1)
	new("UIGradient", {
		Color = ColorSequence.new(THEME.accent2, THEME.accent),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, topLine)

	local header = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 64),
		Position = UDim2.new(0, 0, 0, 0),
		Active = true,
	}, menuWindow)
	header.Name = "header"

	new("TextLabel", {
		Text = "ANIME PIXEL LEGENDS",
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 320, 0, 22),
		Position = UDim2.new(0, 22, 0, 17),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextColor3 = THEME.text,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, header)
	new("TextLabel", {
		Text = "OUTDOOR SUITE  /  v" .. VERSION,
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 320, 0, 15),
		Position = UDim2.new(0, 22, 0, 38),
		Font = Enum.Font.Gotham,
		TextSize = 10,
		TextColor3 = THEME.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, header)

	statusLabel = new("TextLabel", {
		Text = "TARGETS 0  |  OBJECTS 0  |  IDLE",
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 250, 0, 16),
		Position = UDim2.new(1, -292, 0, 22),
		Font = Enum.Font.Code,
		TextSize = 11,
		TextColor3 = THEME.muted,
		TextXAlignment = Enum.TextXAlignment.Right,
	}, header)

	local close = roundCorner(new("TextButton", {
		Text = "x",
		BackgroundColor3 = THEME.panel2,
		AutoButtonColor = false,
		Size = UDim2.new(0, 26, 0, 26),
		Position = UDim2.new(1, -40, 0, 19),
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = THEME.muted,
	}, header), 8)
	addStroke(close, THEME.stroke, 1, 0.2)
	close.MouseButton1Click:Connect(function()
		if setMenu then setMenu(false) end
	end)

	new("Frame", {
		BackgroundColor3 = THEME.stroke,
		BackgroundTransparency = 0.5,
		Size = UDim2.new(1, -28, 0, 1),
		Position = UDim2.new(0, 14, 0, 64),
		BorderSizePixel = 0,
	}, menuWindow)

	local sidebar = new("Frame", {
		BackgroundColor3 = THEME.sidebar,
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 150, 1, -108),
		Position = UDim2.new(0, 14, 0, 78),
		BorderSizePixel = 0,
	}, menuWindow)

	makeTab("farm", "FARM", 0, sidebar)
	makeTab("gacha", "GACHA", 42, sidebar)
	makeTab("visuals", "VISUALS", 84, sidebar)
	makeTab("utility", "UTILITY", 126, sidebar)
	makeTab("log", "ACTIVITY", 168, sidebar)

	new("TextLabel", {
		Text = "RBX RIGHT SHIFT  MENU\nEND  CLOSE",
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 124, 0, 40),
		Position = UDim2.new(0, 22, 1, -50),
		Font = Enum.Font.Gotham,
		TextSize = 10,
		TextColor3 = THEME.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextWrapped = true,
	}, sidebar)

	sframe = new("ScrollingFrame", {
		BackgroundColor3 = THEME.bg,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -178, 1, -124),
		Position = UDim2.new(0, 164, 0, 78),
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = THEME.stroke,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.new(0, 0, 1, 0),
	}, menuWindow)

	local function page(name, index)
		local frame = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -10, 0, 0),
			Position = UDim2.new(0, 0, 0, 0),
			Visible = index == 1,
		}, sframe)
		frame.Name = name .. "Page"
		return frame
	end

	local farmPage = page("farm", 1)
	local gachaPage = page("gacha", 2)
	local visualsPage = page("visuals", 3)
	local utilityPage = page("utility", 4)
	local logPage = page("log", 5)

	pages.farm = farmPage
	pages.gacha = gachaPage
	pages.visuals = visualsPage
	pages.utility = utilityPage
	pages.log = logPage

	local farmBuilder = createBuilder(farmPage)
	farmBuilder:section("battle loop")
	farmBuilder:toggle("auto_battle", "Auto battle", "Presses battle / fight / start when the screen is idle")
	farmBuilder:toggle("auto_retry", "Auto retry", "Presses retry / next / continue after a fight")
	farmBuilder:toggle("auto_ultimate", "Auto ultimate", "Fires the ultimate button the moment it is ready")
	farmBuilder:toggle("auto_claim", "Auto claim", "Claims rewards, chests and daily popups")
	farmBuilder:slider("farm_delay", "Scan delay", 0.2, 5, 0.1, "Seconds between automation clicks")
	farmBuilder:section("raising")
	farmBuilder:toggle("auto_hatch", "Auto hatch", "Opens beast eggs on loop")
	farmBuilder:section("custom clicker")
	farmBuilder:textbox("custom_label", "Button text", "contains this text", "Clicks any visible button whose text contains this")
	farmBuilder:slider("custom_delay", "Custom delay", 0.1, 10, 0.1, "Seconds between custom clicks")
	farmBuilder:toggle("custom_enabled", "Enable custom clicker", "Use your own keyword when a page is not mapped")
	farmBuilder:finish()

	local gachaBuilder = createBuilder(gachaPage)
	gachaBuilder:section("summon")
	gachaBuilder:toggle("summon_enabled", "Auto summon", "Spams the summon button")
	gachaBuilder:toggle("summon_stop", "Rarity stop", "Stops when the chosen rarity appears on screen")
	gachaBuilder:dropdown("summon_stop_rarity", "Stop rarity", { "Secret", "Divine", "Mythic", "Legendary" }, "Rarity text to watch for")
	gachaBuilder:slider("summon_delay", "Summon delay", 0.1, 3, 0.05, "Seconds between summons")
	gachaBuilder:section("crests")
	gachaBuilder:toggle("crest_enabled", "Auto crest roll", "Rolls crests on loop")
	gachaBuilder:slider("crest_delay", "Roll delay", 0.1, 3, 0.1, "Seconds between rolls")
	gachaBuilder:section("cleanup")
	gachaBuilder:toggle("sell_enabled", "Auto sell junk", "Presses sell junk / sell all when the bag fills")
	gachaBuilder:slider("sell_delay", "Sell delay", 0.25, 10, 0.25, "Seconds between sell passes")
	gachaBuilder:finish()

	local visualsBuilder = createBuilder(visualsPage)
	visualsBuilder:section("players")
	visualsBuilder:toggle("esp_players", "Player ESP", "Markers for every other player")
	visualsBuilder:toggle("esp_boxes", "Boxes", "2D box around the character")
	visualsBuilder:toggle("esp_lines", "Snaplines", "Line from the screen edge to the target")
	visualsBuilder:dropdown("esp_line_origin", "Line origin", { "Top", "Bottom", "Center" }, "Where snaplines start")
	visualsBuilder:toggle("esp_names", "Names", "Show player names")
	visualsBuilder:toggle("esp_distance", "Distance", "Show studs to target")
	visualsBuilder:toggle("esp_health", "Health bars", "Show current health")
	visualsBuilder:toggle("esp_seen", "Visibility colors", "Green when seen, red behind cover")
	visualsBuilder:slider("esp_max_dist", "Player range", 50, 3000, 25, "Studs from the camera")
	visualsBuilder:section("world objects")
	visualsBuilder:toggle("esp_objects", "Object ESP", "Marks matching parts and models in the world")
	visualsBuilder:textbox("esp_obj_filter", "Name filter", "egg, chest, shiny", "Comma separated name parts")
	visualsBuilder:slider("esp_obj_max", "Object limit", 4, 80, 4, "Most markers drawn at once")
	visualsBuilder:toggle("esp_obj_lines", "Object snaplines", "Line from the screen edge to the object")
	visualsBuilder:slider("esp_obj_max_dist", "Object range", 50, 2000, 25, "Studs from the camera")
	visualsBuilder:finish()

	local utilityBuilder = createBuilder(utilityPage)
	utilityBuilder:section("session")
	utilityBuilder:toggle("anti_afk", "Anti AFK", "Keeps the session from idling out")
	utilityBuilder:toggle("pause_in_menu", "Pause in menu", "Automation waits while the menu is open")
	utilityBuilder:section("actions")
	utilityBuilder:button("REJOIN", "Drop into a fresh server", function()
		if api.rejoin then api.rejoin() else log("warn", "rejoin not ready") end
	end)
	utilityBuilder:button("COPY DEBUG", "Copy diagnostics to clipboard", function()
		if api.copyDebug then api.copyDebug() else log("warn", "debug not ready") end
	end)
	utilityBuilder:button("UNLOAD", "Remove the menu and stop everything", function()
		if api.unload then api.unload() else log("warn", "unload not ready") end
	end)
	utilityBuilder:finish()

	termScroll = new("ScrollingFrame", {
		BackgroundColor3 = THEME.panel,
		BackgroundTransparency = 0.04,
		Size = UDim2.new(1, -10, 0, 408),
		Position = UDim2.new(0, 0, 0, 0),
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = THEME.stroke,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.new(0, 0, 1, 0),
	}, logPage)
	roundCorner(termScroll, 10)
	addStroke(termScroll, THEME.stroke, 1, 0.35)

	termFrame = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -4, 0, 12),
		Position = UDim2.new(0, 0, 0, 0),
	}, termScroll)

	for _, line in ipairs(logLines) do
		appendTerminal(line)
	end
	logListeners[#logListeners + 1] = appendTerminal

	logPage.Size = UDim2.new(1, -10, 0, 408)

	switchTab = function(key)
		currentTab = key
		for tabKey, entry in pairs(tabButtons) do
			local active = tabKey == key
			entry.bar.Visible = active
			entry.text.TextColor3 = active and THEME.text or THEME.muted
			entry.button.BackgroundTransparency = active and 0.4 or 1
			entry.button.BackgroundColor3 = active and THEME.panel or THEME.bg
		end
		for pageKey, frame in pairs(pages) do
			frame.Visible = pageKey == key
		end
		if sframe ~= nil then
			local page = pages[key]
			local height = 300
			if page ~= nil then
				local ok, size = pcall(function() return page.Size end)
				if ok and size ~= nil and size.Y ~= nil then height = size.Y.Offset end
			end
			sframe.CanvasSize = UDim2.new(0, 0, 0, height + 8)
			pcall(function() sframe.CanvasPosition = Vector2.new(0, 0) end)
		end
	end

	switchTab(currentTab)
	return true
end


----------------------------------------------------------------------
-- screen overlay + esp
----------------------------------------------------------------------
local overlayGui = nil
local markerFolder = nil
local objectFolder = nil
local espPool = {}
local objPool = {}
local toastFrame = nil
local toastText = nil
local toastUntil = 0
local ensureOverlay = nil

local function overlayAlive()
	return overlayGui ~= nil and overlayGui.Parent ~= nil
end

ensureOverlay = function()
	if overlayAlive() then return end
	local playerGui = getPlayerGui()
	if playerGui == nil then return end

	overlayGui = new("ScreenGui", {
		Name = "AnimePixelOverlay",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 9998,
	}, playerGui)

	markerFolder = new("Folder", { Name = "markers" }, overlayGui)
	objectFolder = new("Folder", { Name = "objects" }, overlayGui)

	toastFrame = roundCorner(new("Frame", {
		BackgroundColor3 = THEME.bg,
		BackgroundTransparency = 0.05,
		Size = UDim2.new(0, 330, 0, 34),
		Position = UDim2.new(0.5, -165, 0, 74),
		BorderSizePixel = 0,
		Visible = false,
	}, overlayGui), 8)
	toastFrame.Name = "toast"
	addStroke(toastFrame, THEME.accentDim, 1, 0.15)
	toastText = new("TextLabel", {
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -20, 1, 0),
		Position = UDim2.new(0, 10, 0, 0),
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		TextColor3 = THEME.amber,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, toastFrame)

	local pill = roundCorner(new("TextButton", {
		Text = "APL",
		BackgroundColor3 = THEME.panel,
		BackgroundTransparency = 0.1,
		AutoButtonColor = false,
		Size = UDim2.new(0, 58, 0, 30),
		Position = UDim2.new(0, 16, 1, -50),
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = THEME.accent2,
	}, overlayGui), 9)
	pill.Name = "pill"
	addStroke(pill, THEME.accentDim, 1, 0.2)
	pill.MouseButton1Click:Connect(function()
		if pill.Visible and setMenu then
			ensureOverlay()
			setMenu(true)
		end
	end)
end

showToast = function(text, color)
	ensureOverlay()
	if toastFrame == nil then return end
	toastText.Text = tostring(text)
	toastText.TextColor3 = color or THEME.amber
	toastFrame.Visible = true
	toastUntil = os.clock() + 2.2
end

local function makeMarker(player)
	local root = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, 0),
		Position = UDim2.new(0, 0, 0, 0),
		BorderSizePixel = 0,
		Active = false,
		Visible = false,
	}, markerFolder)
	root.Name = "m_" .. tostring(player.Name)

	local line = new("Frame", {
		BackgroundColor3 = THEME.ally,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 0, 0, 2),
		Position = UDim2.new(0, 0, 0, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Visible = true,
	}, root)
	line.Name = "snapline"
	new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.85),
			NumberSequenceKeypoint.new(1, 0.05),
		}),
	}, line)

	local box = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 40, 0, 70),
		Position = UDim2.new(0, 0, 0, 0),
		BorderSizePixel = 0,
	}, root)
	box.Name = "box"

	local outline = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, 0),
		Position = UDim2.new(0, 0, 0, 0),
		BorderSizePixel = 0,
	}, box)
	outline.Name = "outline"
	local outlineStroke = addStroke(outline, THEME.ally, 1.4, 0.15)

	local healthBg = new("Frame", {
		BackgroundColor3 = Color3.fromRGB(20, 22, 28),
		BackgroundTransparency = 0.15,
		Size = UDim2.new(0, 3, 1, 0),
		Position = UDim2.new(0, -6, 0, 0),
		BorderSizePixel = 0,
	}, box)
	healthBg.Name = "healthBg"
	local healthFill = new("Frame", {
		BackgroundColor3 = THEME.green,
		Size = UDim2.new(1, 0, 1, 0),
		Position = UDim2.new(0, 0, 1, 0),
		AnchorPoint = Vector2.new(0, 1),
		BorderSizePixel = 0,
	}, healthBg)
	healthFill.Name = "healthFill"

	local name = new("TextLabel", {
		Text = player.Name,
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 220, 0, 16),
		Position = UDim2.new(0.5, 0, 0, -8),
		AnchorPoint = Vector2.new(0.5, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = THEME.text,
		TextStrokeColor3 = Color3.fromRGB(0, 0, 0),
		TextStrokeTransparency = 0.4,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, box)
	name.Name = "name"

	local distance = new("TextLabel", {
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 120, 0, 14),
		Position = UDim2.new(0.5, 0, 1, 6),
		AnchorPoint = Vector2.new(0.5, 0),
		Font = Enum.Font.Code,
		TextSize = 11,
		TextColor3 = THEME.muted,
		TextStrokeColor3 = Color3.fromRGB(0, 0, 0),
		TextStrokeTransparency = 0.5,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, box)
	distance.Name = "distance"

	local headDot = roundCorner(new("Frame", {
		BackgroundColor3 = THEME.ally,
		Size = UDim2.new(0, 6, 0, 6),
		Position = UDim2.new(0, 0, 0, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BorderSizePixel = 0,
	}, root), 4)
	headDot.Name = "headdot"

	return {
		root = root,
		line = line,
		box = box,
		outline = outline,
		outlineStroke = outlineStroke,
		healthBg = healthBg,
		healthFill = healthFill,
		name = name,
		distance = distance,
		headDot = headDot,
	}
end

local function destroyMarker(marker)
	if marker.root ~= nil then
		marker.root:Destroy()
	end
end

local function lineEnds(origin, viewport, centerX, boxTop, boxBottom, height)
	if origin == "Top" then
		return viewport.X * 0.5, 0, centerX, boxTop
	elseif origin == "Center" then
		return viewport.X * 0.5, viewport.Y * 0.5, centerX, boxTop + height * 0.5
	end
	return viewport.X * 0.5, viewport.Y, centerX, boxBottom
end

local function applyLine(line, startX, startY, endX, endY, color)
	local dx = endX - startX
	local dy = endY - startY
	local length = math.sqrt(dx * dx + dy * dy)
	if length <= 1 then
		line.Visible = false
		return
	end
	line.Visible = true
	line.BackgroundColor3 = color
	line.Size = UDim2.new(0, length, 0, 2)
	line.Position = UDim2.fromOffset((startX + endX) * 0.5, (startY + endY) * 0.5)
	line.Rotation = math.deg(math.atan2(dy, dx))
end

local function updateMarkers(entries, viewport)
	ensureOverlay()
	if markerFolder == nil then return end

	local seen = {}
	local visibleCount = 0
	for _, entry in ipairs(entries) do
		seen[entry.player] = true
		local marker = espPool[entry.player]
		if marker == nil then
			marker = makeMarker(entry.player)
			espPool[entry.player] = marker
		end
		visibleCount = visibleCount + 1

		local color
		if cfg.esp_seen then
			color = entry.visible and THEME.seen or THEME.unseen
		else
			color = THEME.ally
		end
		local topX, topY = entry.top.X, entry.top.Y
		local botX, botY = entry.bottom.X, entry.bottom.Y
		local left = math.min(topX, botX)
		local right = math.max(topX, botX)
		local boxTop = math.min(topY, botY)
		local boxBottom = math.max(topY, botY)
		local height = math.max(14, boxBottom - boxTop)
		local width = math.max(8, height * 0.52)
		local centerX = (left + right) * 0.5
		local boxX = centerX - width * 0.5

		marker.root.Visible = true
		marker.box.Position = UDim2.fromOffset(boxX, boxTop)
		marker.box.Size = UDim2.fromOffset(width, height)
		marker.box.Visible = cfg.esp_boxes == true

		marker.outline.Visible = cfg.esp_boxes == true
		marker.outlineStroke.Color = color

		marker.healthBg.Visible = cfg.esp_boxes == true and cfg.esp_health == true
		local healthFraction = 1
		if entry.hum ~= nil then
			local hp = tonumber(entry.hum.Health) or 100
			local maxHp = tonumber(entry.hum.MaxHealth) or 100
			if maxHp > 0 then healthFraction = clamp(hp / maxHp, 0.02, 1) end
		end
		marker.healthFill.Size = UDim2.new(1, 0, healthFraction, 0)
		if healthFraction > 0.5 then
			marker.healthFill.BackgroundColor3 = THEME.green
		elseif healthFraction > 0.25 then
			marker.healthFill.BackgroundColor3 = THEME.amber
		else
			marker.healthFill.BackgroundColor3 = THEME.red
		end

		marker.name.Visible = cfg.esp_boxes == true and cfg.esp_names == true
		marker.name.Text = entry.player.Name
		marker.name.TextColor3 = color
		marker.distance.Visible = cfg.esp_boxes == true and cfg.esp_distance == true
		marker.distance.Text = string.format("%dm", math.floor(entry.dist + 0.5))

		marker.headDot.Visible = cfg.esp_boxes == true
		marker.headDot.BackgroundColor3 = color
		marker.headDot.Position = UDim2.fromOffset(entry.head.X, entry.head.Y)

		if cfg.esp_lines == true then
			local sx, sy, ex, ey = lineEnds(cfg.esp_line_origin, viewport, centerX, boxTop, boxBottom, height)
			applyLine(marker.line, sx, sy, ex, ey, color)
		else
			marker.line.Visible = false
		end
	end

	for player, marker in pairs(espPool) do
		if not seen[player] then
			destroyMarker(marker)
			espPool[player] = nil
		end
	end
	markerCount = visibleCount
end

----------------------------------------------------------------------
-- object esp
----------------------------------------------------------------------
local function makeObjMarker(inst)
	local root = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 1, 0, 1),
		Position = UDim2.new(0, 0, 0, 0),
		BorderSizePixel = 0,
		Active = false,
		Visible = false,
	}, objectFolder)
	root.Name = "o_" .. tostring(inst.Name)

	local line = new("Frame", {
		BackgroundColor3 = THEME.accent2,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 0, 0, 2),
		Position = UDim2.new(0, 0, 0, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Visible = false,
	}, root)
	line.Name = "snapline"

	local label = new("TextLabel", {
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 220, 0, 16),
		Position = UDim2.new(0, 0, 0, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		TextColor3 = THEME.accent2,
		TextStrokeColor3 = Color3.fromRGB(0, 0, 0),
		TextStrokeTransparency = 0.3,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, root)
	label.Name = "label"

	return { root = root, line = line, label = label }
end

local function updateObjectMarkers(entries, viewport)
	ensureOverlay()
	if objectFolder == nil then return end

	local seen = {}
	local visibleCount = 0
	for _, entry in ipairs(entries) do
		seen[entry.inst] = true
		local marker = objPool[entry.inst]
		if marker == nil then
			marker = makeObjMarker(entry.inst)
			objPool[entry.inst] = marker
		end
		visibleCount = visibleCount + 1

		marker.root.Visible = true
		marker.label.Position = UDim2.fromOffset(entry.screen.X, entry.screen.Y)
		marker.label.Text = string.format("%s  %dm", tostring(entry.inst.Name), math.floor(entry.dist + 0.5))
		if cfg.esp_obj_lines == true then
			local sx, sy, ex, ey = lineEnds(cfg.esp_line_origin, viewport, entry.screen.X, entry.screen.Y, entry.screen.Y, 0)
			applyLine(marker.line, sx, sy, ex, ey, THEME.accent2)
		else
			marker.line.Visible = false
		end
	end

	for inst, marker in pairs(objPool) do
		if not seen[inst] then
			destroyMarker(marker)
			objPool[inst] = nil
		end
	end
	objectCount = visibleCount
end


----------------------------------------------------------------------
-- world queries
----------------------------------------------------------------------
local function getCamera()
	local ok, cam = pcall(function() return Workspace.CurrentCamera end)
	if ok and cam ~= nil then return cam end
	return nil
end

local function getCharacter(player)
	if player == nil or player == LocalPlayer then return nil end
	local ok, char = pcall(function() return player.Character end)
	if not ok or char == nil then return nil end
	local okParent, parent = pcall(function() return char.Parent end)
	if not okParent or parent == nil then return nil end
	local okHum, hum = pcall(function() return char:FindFirstChildOfClass("Humanoid") end)
	if not okHum or hum == nil then return nil end
	local okHp, hp = pcall(function() return hum.Health end)
	if not okHp or type(hp) ~= "number" or hp <= 0 then return nil end
	return char, hum
end

local function findPart(char, name)
	local ok, part = pcall(function() return char:FindFirstChild(name) end)
	if ok and part ~= nil then
		local isPart = false
		pcall(function() isPart = part:IsA("BasePart") end)
		if isPart then return part end
	end
	return nil
end

local function partPosition(part)
	local ok, pos = pcall(function() return part.Position end)
	if ok and pos ~= nil then return pos end
	return nil
end

local function isVisible(camPos, aimPos, targetChar)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { targetChar }
	local localChar = LocalPlayer and LocalPlayer.Character
	if localChar ~= nil then
		table.insert(ignore, localChar)
	end
	params.FilterDescendantsInstances = ignore
	local ok, hit = pcall(function()
		return Workspace:Raycast(camPos, aimPos - camPos, params)
	end)
	if not ok then return true end
	return hit == nil
end

local visCache = {}

local function cachedVisible(player, camPos, targetPos, char)
	local now = os.clock()
	local cached = visCache[player]
	if cached ~= nil and now - cached.time < 0.12 then
		return cached.value
	end
	local value = isVisible(camPos, targetPos, char)
	visCache[player] = { time = now, value = value }
	return value
end

local function project(cam, position)
	local ok, screen, onScreen = pcall(function()
		return cam:WorldToViewportPoint(position)
	end)
	if not ok or screen == nil then return nil end
	if screen.Z == nil or screen.Z <= 0 then return nil end
	return screen, onScreen
end

local function collectESP(cam, camPos, viewport)
	local entries = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= LocalPlayer then
			local char, hum = getCharacter(player)
			if char ~= nil then
				local root = findPart(char, "HumanoidRootPart") or findPart(char, "Torso") or findPart(char, "Head")
				local head = findPart(char, "Head") or root
				if root ~= nil and head ~= nil then
					local rootPos = partPosition(root)
					local headPos = partPosition(head)
					if rootPos ~= nil and headPos ~= nil then
						local distance = (rootPos - camPos).Magnitude
						if distance <= cfg.esp_max_dist then
							local topPos = headPos + Vector3.new(0, 0.6, 0)
							local bottomPos = rootPos - Vector3.new(0, 3.1, 0)
							local topScreen = project(cam, topPos)
							local bottomScreen = project(cam, bottomPos)
							local headScreen = project(cam, headPos)
							if topScreen ~= nil and bottomScreen ~= nil and headScreen ~= nil then
								entries[#entries + 1] = {
									player = player,
									char = char,
									hum = hum,
									top = topScreen,
									bottom = bottomScreen,
									head = headScreen,
									dist = distance,
									visible = cachedVisible(player, camPos, headPos, char),
								}
							end
						end
					end
				end
			end
		end
	end
	return entries
end

local function parseFilter(filter)
	local tokens = {}
	for piece in string.gmatch(tostring(filter or ""), "[^,]+") do
		local token = string.lower(string.match(piece, "^%s*(.-)%s*$") or "")
		if #token > 0 then tokens[#tokens + 1] = token end
	end
	return tokens
end

local function nameMatches(name, tokens)
	local lower = string.lower(tostring(name or ""))
	for _, token in ipairs(tokens) do
		if string.find(lower, token, 1, true) ~= nil then return true end
	end
	return false
end

local function isBasePart(inst)
	local ok, result = pcall(function() return inst:IsA("BasePart") end)
	return ok and result == true
end

local function partOfContainer(inst)
	if isBasePart(inst) then
		return inst, partPosition(inst)
	end
	local ok, kids = pcall(function() return inst:GetChildren() end)
	if ok and kids ~= nil then
		for _, kid in ipairs(kids) do
			if isBasePart(kid) then
				local pos = partPosition(kid)
				if pos ~= nil then return kid, pos end
			end
		end
	end
	return nil, nil
end

local function collectObjects(cam, camPos)
	local tokens = parseFilter(cfg.esp_obj_filter)
	if #tokens == 0 then return {} end

	local excluded = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local ok, char = pcall(function() return player.Character end)
		if ok and char ~= nil then excluded[char] = true end
	end

	local function insideExcluded(inst)
		local node = inst
		for _ = 1, 7 do
			if node == nil or node == Workspace then return false end
			if excluded[node] then return true end
			local ok, parent = pcall(function() return node.Parent end)
			if not ok then return false end
			node = parent
		end
		return false
	end

	local okRoot, roots = pcall(function() return Workspace:GetChildren() end)
	if not okRoot or roots == nil then return {} end

	local stack = {}
	for _, child in ipairs(roots) do
		stack[#stack + 1] = { inst = child, depth = 1 }
	end

	local candidates = {}
	local checked = 0
	while #stack > 0 and checked < 600 do
		local node = table.remove(stack)
		local inst, depth = node.inst, node.depth
		checked = checked + 1
		if not insideExcluded(inst) then
			local okName, nm = pcall(function() return inst.Name end)
			if okName and nm ~= nil and nameMatches(nm, tokens) then
				local _, pos = partOfContainer(inst)
				if pos ~= nil then
					local dist = (pos - camPos).Magnitude
					if dist <= cfg.esp_obj_max_dist then
						local screen = project(cam, pos)
						if screen ~= nil then
							candidates[#candidates + 1] = { inst = inst, pos = pos, dist = dist, screen = screen }
						end
					end
				end
			elseif depth < 2 then
				local okKids, kids = pcall(function() return inst:GetChildren() end)
				if okKids and kids ~= nil then
					for _, kid in ipairs(kids) do
						if not isBasePart(kid) then
							stack[#stack + 1] = { inst = kid, depth = depth + 1 }
						end
					end
				end
			end
		end
	end

	table.sort(candidates, function(a, b) return a.dist < b.dist end)
	local limit = math.max(1, math.floor(tonumber(cfg.esp_obj_max) or 32))
	while #candidates > limit do
		table.remove(candidates)
	end
	return candidates
end


----------------------------------------------------------------------
-- game ui scan + click engine
----------------------------------------------------------------------
local OWN_GUIS = { AnimePixelSuite = true, AnimePixelOverlay = true }
local uiCache = { time = -1, buttons = {}, labels = {} }

local function visibleInTree(inst, playerGui)
	local node = inst
	local guard = 0
	while node ~= nil and node ~= playerGui and guard < 10 do
		guard = guard + 1
		local okV, visible = pcall(function() return node.Visible end)
		if okV and visible == false then return false end
		local okE, enabled = pcall(function() return node.Enabled end)
		if okE and enabled == false then return false end
		local okP, parent = pcall(function() return node.Parent end)
		if not okP then return true end
		node = parent
	end
	return true
end

local function scanGameUi()
	local now = os.clock()
	if now - uiCache.time < 0.15 then return uiCache end
	uiCache.time = now
	uiCache.buttons = {}
	uiCache.labels = {}

	local playerGui = getPlayerGui()
	if playerGui == nil then return uiCache end
	local ok, descendants = pcall(function() return playerGui:GetDescendants() end)
	if not ok or descendants == nil then return uiCache end

	local inspected = 0
	for _, inst in ipairs(descendants) do
		if inspected >= 900 then break end
		inspected = inspected + 1
		local okClass, className = pcall(function() return inst.ClassName end)
		if okClass and (className == "TextButton" or className == "ImageButton" or className == "TextLabel" or className == "ImageLabel") then
			local own = false
			local node = inst
			local guard = 0
			while node ~= nil and node ~= playerGui and guard < 10 do
				guard = guard + 1
				local okName, nm = pcall(function() return node.Name end)
				if okName and OWN_GUIS[nm] then own = true break end
				local okParent, parent = pcall(function() return node.Parent end)
				if not okParent then break end
				node = parent
			end

			if not own and visibleInTree(inst, playerGui) then
				local okText, text = pcall(function() return inst.Text end)
				local label = (okText and type(text) == "string") and text or ""
				label = string.match(label, "^%s*(.-)%s*$") or ""

				if className == "TextButton" or className == "ImageButton" then
					if #label == 0 then
						local okName, nm = pcall(function() return inst.Name end)
						if okName and nm ~= nil then label = tostring(nm) end
					end
					if #label > 0 then
						local okPos, absPos = pcall(function() return inst.AbsolutePosition end)
						local okSize, absSize = pcall(function() return inst.AbsoluteSize end)
						local pos = (okPos and absPos) or Vector2.new(0, 0)
						local size = (okSize and absSize) or Vector2.new(0, 0)
						if not (size.X < 1 and size.Y < 1) then
							uiCache.buttons[#uiCache.buttons + 1] = {
								inst = inst,
								text = label,
								lower = string.lower(label),
								center = Vector2.new(pos.X + size.X * 0.5, pos.Y + size.Y * 0.5),
							}
						end
					end
				elseif #label > 0 then
					uiCache.labels[#uiCache.labels + 1] = string.lower(label)
				end
			end
		end
	end
	return uiCache
end

local function clickScanButton(entry)
	local inst = entry.inst
	if type(firesignal) == "function" then
		local ok = pcall(firesignal, inst.MouseButton1Click)
		if ok then
			uiCache.time = -1
			return true, "firesignal"
		end
	end
	local pos = entry.center or Vector2.new(0, 0)
	local ok, err = pcall(function()
		VirtualUser:ClickButton1(pos)
	end)
	if ok then
		uiCache.time = -1
		return true, "virtualuser"
	end
	return false, tostring(err)
end

local function hasWord(lower, word)
	if word == nil or #word == 0 then return false end
	if string.find(word, " ", 1, true) ~= nil then
		return string.find(lower, word, 1, true) ~= nil
	end
	return string.find(lower, "%f[%a]" .. word .. "%f[%A]") ~= nil
end

local function matchesAny(lower, words)
	for _, word in ipairs(words) do
		if hasWord(lower, word) then return word end
	end
	return nil
end

local function findButton(words, substring)
	local buttons = scanGameUi().buttons
	local needle = nil
	if substring ~= nil then
		needle = string.lower(tostring(substring))
		if #needle == 0 then needle = nil end
	end
	for _, entry in ipairs(buttons) do
		if needle ~= nil then
			if string.find(entry.lower, needle, 1, true) ~= nil then
				return entry, needle
			end
		else
			local hit = matchesAny(entry.lower, words or {})
			if hit ~= nil then return entry, hit end
		end
	end
	return nil, nil
end

----------------------------------------------------------------------
-- automation
----------------------------------------------------------------------
local ACTIONS = {
	{ key = "auto_claim", id = "claim", delayKey = "farm_delay", label = "claim", words = { "claim", "collect", "receive" } },
	{ key = "auto_retry", id = "retry", delayKey = "farm_delay", label = "retry", words = { "retry", "next", "continue", "rematch" } },
	{ key = "auto_ultimate", id = "ultimate", delayKey = "farm_delay", label = "ultimate", words = { "ultimate", "ult" } },
	{ key = "auto_hatch", id = "hatch", delayKey = "farm_delay", label = "hatch", words = { "hatch", "open egg" } },
	{ key = "summon_enabled", id = "summon", delayKey = "summon_delay", label = "summon", words = { "summon" } },
	{ key = "crest_enabled", id = "crest", delayKey = "crest_delay", label = "crest", words = { "roll crest", "reroll", "roll" } },
	{ key = "sell_enabled", id = "sell", delayKey = "sell_delay", label = "sell", words = { "sell junk", "sell all", "sell" } },
	{ key = "auto_battle", id = "battle", delayKey = "farm_delay", label = "battle", words = { "battle", "fight", "start", "begin" } },
}

local RARITY_WORDS = {
	Secret = "secret",
	Divine = "divine",
	Mythic = "mythic",
	Legendary = "legendary",
}

local actionState = {}
local summonStats = { clicks = 0, stopped = false, lastStop = nil }
local summonBaseline = nil
local summonWasOn = false
local lastAction = "idle"
local lastClickAt = 0
local automationClicks = 0

local function actionDelay(key)
	return math.max(0.05, tonumber(cfg[key]) or 0.5)
end

local function raritySeen()
	if not cfg.summon_stop then return nil end
	local word = RARITY_WORDS[cfg.summon_stop_rarity] or string.lower(tostring(cfg.summon_stop_rarity))
	if word == nil or #word == 0 then return nil end
	local labels = scanGameUi().labels
	for _, lower in ipairs(labels) do
		if hasWord(lower, word) and (summonBaseline == nil or summonBaseline[lower] == nil) then
			return lower
		end
	end
	return nil
end

local function snapshotSummon()
	summonBaseline = {}
	if not cfg.summon_stop then return end
	local word = RARITY_WORDS[cfg.summon_stop_rarity] or string.lower(tostring(cfg.summon_stop_rarity))
	if word == nil or #word == 0 then return end
	for _, lower in ipairs(scanGameUi().labels) do
		if hasWord(lower, word) then summonBaseline[lower] = true end
	end
end

local function runAction(action, now)
	local entry, word = findButton(action.words, nil)
	if entry == nil then return false end
	local ok = clickScanButton(entry)
	if not ok then
		log("warn", "click failed on " .. action.label)
		return false
	end
	automationClicks = automationClicks + 1
	lastClickAt = now
	if lastAction ~= action.label then
		lastAction = action.label
		log("info", action.label .. ": \"" .. entry.text .. "\"")
	else
		lastAction = action.label
	end
	actionState[action.id] = now + actionDelay(action.delayKey)
	if action.id == "summon" then
		summonStats.clicks = summonStats.clicks + 1
	end
	return true
end

local function stepAutomation(now)
	local summonOn = cfg.summon_enabled == true
	if summonOn and not summonWasOn then
		summonStats.stopped = false
		snapshotSummon()
	elseif not summonOn and summonWasOn then
		summonBaseline = nil
	end
	summonWasOn = summonOn

	if menuOpen and cfg.pause_in_menu then return end

	if cfg.summon_enabled and cfg.summon_stop then
		local rarity = raritySeen()
		if rarity ~= nil then
			setConfig("summon_enabled", false)
			summonStats.stopped = true
			summonStats.lastStop = rarity
			showToast("RARITY STOP  /  " .. string.upper(rarity), THEME.amber)
			log("ok", "summon stopped, saw " .. rarity .. " after " .. tostring(summonStats.clicks) .. " summons")
			return
		end
	end

	for _, action in ipairs(ACTIONS) do
		if cfg[action.key] then
			local nextAt = actionState[action.id] or 0
			if now >= nextAt then
				if runAction(action, now) then
					return
				end
			end
		end
	end

	if cfg.custom_enabled and type(cfg.custom_label) == "string" and #cfg.custom_label > 0 then
		local nextAt = actionState.custom or 0
		if now >= nextAt then
			local entry = findButton(nil, cfg.custom_label)
			if entry ~= nil then
				local ok = clickScanButton(entry)
				if ok then
					automationClicks = automationClicks + 1
					lastClickAt = now
					if lastAction ~= "custom" then
						lastAction = "custom"
						log("info", "custom: \"" .. entry.text .. "\"")
					end
					actionState.custom = now + math.max(0.05, tonumber(cfg.custom_delay) or 0.5)
				end
			end
		end
	end
end


----------------------------------------------------------------------
-- menu switch + input + boot
----------------------------------------------------------------------
local connections = {}
local renderConn = nil
local antiAfkConn = nil
local dragActive = false
local dragOffset = Vector2.new(0, 0)
local statusAccum = 0
local lastFrameErrorLog = lastFrameErrorLog or 0

local function bind(sig, fn)
	if sig == nil then return nil end
	local ok, conn = pcall(function() return sig:Connect(fn) end)
	if ok and conn ~= nil then
		connections[#connections + 1] = conn
		return conn
	end
	return nil
end

local function isTyping()
	local ok, box = pcall(function() return UserInputService:GetFocusedTextBox() end)
	return ok and box ~= nil
end

local function anyAutoOn()
	for _, action in ipairs(ACTIONS) do
		if cfg[action.key] then return true end
	end
	return cfg.custom_enabled and type(cfg.custom_label) == "string" and #cfg.custom_label > 0
end

local function updateStatusLabel()
	if statusLabel == nil then return end
	local tag = "IDLE"
	if menuOpen and cfg.pause_in_menu then
		tag = "PAUSED"
	elseif lastAction ~= "idle" then
		tag = string.upper(lastAction)
	elseif anyAutoOn() then
		tag = "ARMED"
	end
	statusLabel.Text = string.format("PLAYERS %d  |  OBJECTS %d  |  %s", markerCount, objectCount, tag)
end

function setMenu(open)
	menuOpen = open and true or false
	if menuGui ~= nil then
		menuGui.Enabled = menuOpen
	end
	ensureOverlay()
	if overlayGui ~= nil then
		local pill = overlayGui:FindFirstChild("pill")
		if pill ~= nil then pill.Visible = not menuOpen end
	end
	updateStatusLabel()
end

local function installDrag()
	if menuWindow == nil then return end
	local header = menuWindow:FindFirstChild("header")
	if header == nil then header = menuWindow end
	bind(header.InputBegan, function(input)
		if input == nil then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local ok, abs = pcall(function() return menuWindow.AbsolutePosition end)
			local base = (ok and abs) or Vector2.new(0, 0)
			dragActive = true
			dragOffset = Vector2.new(input.Position.X - base.X, input.Position.Y - base.Y)
		end
	end)
	bind(UserInputService.InputChanged, function(input)
		if not dragActive or input == nil then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			menuWindow.Position = UDim2.new(0, input.Position.X - dragOffset.X, 0, input.Position.Y - dragOffset.Y)
		end
	end)
	bind(UserInputService.InputEnded, function(input)
		if input == nil then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragActive = false
		end
	end)
end

local function installAntiAfk()
	if antiAfkConn ~= nil or LocalPlayer == nil then return end
	local ok, sig = pcall(function() return LocalPlayer.Idled end)
	if not ok or sig == nil then return end
	antiAfkConn = bind(sig, function()
		if not cfg.anti_afk then return end
		pcall(function() VirtualUser:CaptureController() end)
		pcall(function() VirtualUser:SendKeyEvent(Enum.KeyCode.Space, true) end)
		pcall(function() VirtualUser:SendKeyEvent(Enum.KeyCode.Space, false) end)
	end)
end

api.rejoin = function()
	local ok, err = pcall(function()
		TeleportService:Teleport(game.PlaceId, LocalPlayer)
	end)
	if ok then
		log("info", "rejoining server")
		return true
	end
	log("warn", "rejoin failed: " .. tostring(err))
	return false
end

api.set = function(key, value)
	return setConfig(key, value)
end

api.get = function(key)
	return cfg[key]
end

api.tab = function(key)
	switchTab(key)
	return currentTab
end

api.press = function(key)
	local button = api._buttons[key]
	if button == nil then return false end
	local ok = pcall(function() button.MouseButton1Click:Fire() end)
	return ok
end

api.toast = function(text, color)
	showToast(text, color)
end

api.rescan = function()
	uiCache.time = -1
end

api.stats = function()
	return {
		menuOpen = menuOpen,
		tab = currentTab,
		targets = markerCount,
		objects = objectCount,
		automationClicks = automationClicks,
		lastAction = lastAction,
		summonClicks = summonStats.clicks,
		summonStopped = summonStats.stopped,
		summonStop = summonStats.lastStop,
		frameErrors = frameErrors,
	}
end

local function gatherDebug()
	local names = {}
	for _, entry in ipairs(uiCache.buttons) do
		if #names < 40 then names[#names + 1] = entry.text end
	end
	local lines = {
		"version=" .. tostring(VERSION),
		"tab=" .. tostring(currentTab),
		"menuOpen=" .. tostring(menuOpen),
		"frameErrors=" .. tostring(frameErrors),
		"uiButtons=" .. tostring(#uiCache.buttons),
		"uiLabels=" .. tostring(#uiCache.labels),
		"buttonNames=" .. table.concat(names, " | "),
		"targets=" .. tostring(markerCount),
		"objects=" .. tostring(objectCount),
		"automationClicks=" .. tostring(automationClicks),
		"lastAction=" .. tostring(lastAction),
		"summonClicks=" .. tostring(summonStats.clicks),
		"summonStopped=" .. tostring(summonStats.stopped),
		"summonStop=" .. tostring(summonStats.lastStop),
		"farmDelay=" .. tostring(cfg.farm_delay),
	}
	return table.concat(lines, "\n")
end

api.debug = function()
	return {
		version = VERSION,
		tab = currentTab,
		menuOpen = menuOpen,
		frameErrors = frameErrors,
		uiButtons = #uiCache.buttons,
		uiLabels = #uiCache.labels,
		targets = markerCount,
		objects = objectCount,
		automationClicks = automationClicks,
		lastAction = lastAction,
		summonClicks = summonStats.clicks,
		summonStopped = summonStats.stopped,
		summonStop = summonStats.lastStop,
		delay = cfg.farm_delay,
		text = gatherDebug(),
	}
end

api.copyDebug = function()
	local text = gatherDebug()
	if type(setclipboard) == "function" then
		local ok = pcall(setclipboard, text)
		if ok then
			log("ok", "debug copied to clipboard")
			return true
		end
	end
	log("info", text)
	return false
end

api.unload = function()
	for _, conn in ipairs(connections) do
		pcall(function() conn:Disconnect() end)
	end
	connections = {}
	if antiAfkConn ~= nil then
		pcall(function() antiAfkConn:Disconnect() end)
		antiAfkConn = nil
	end
	if renderConn ~= nil then
		pcall(function() renderConn:Disconnect() end)
		renderConn = nil
	end
	if menuGui ~= nil then
		pcall(function() menuGui:Destroy() end)
		menuGui = nil
	end
	if overlayGui ~= nil then
		pcall(function() overlayGui:Destroy() end)
		overlayGui = nil
	end
	local env = (getgenv and getgenv()) or _G
	if env ~= nil then
		pcall(function() env.OutdoorAPL = nil end)
	end
	pcall(function() _G.OutdoorAPL = nil end)
	print("[aplane] unloaded")
	return true
end

local function step(dt)
	local now = os.clock()
	local cam = getCamera()
	if cam ~= nil then
		local okCamPos, camPos = pcall(function() return cam.CFrame.Position end)
		local okVp, viewport = pcall(function() return cam.ViewportSize end)
		if okCamPos and camPos ~= nil and okVp and viewport ~= nil then
			if cfg.esp_players then
				updateMarkers(collectESP(cam, camPos, viewport), viewport)
			elseif markerCount > 0 or next(espPool) ~= nil then
				updateMarkers({}, viewport)
			end
			if cfg.esp_objects then
				updateObjectMarkers(collectObjects(cam, camPos), viewport)
			elseif objectCount > 0 or next(objPool) ~= nil then
				updateObjectMarkers({}, viewport)
			end
		end
	end

	local okAuto, autoErr = pcall(stepAutomation, now)
	if not okAuto then
		if now - lastFrameErrorLog > 5 then
			lastFrameErrorLog = now
			log("warn", "automation: " .. tostring(autoErr))
		end
	end

	if toastFrame ~= nil and toastFrame.Visible and now >= toastUntil then
		toastFrame.Visible = false
	end

	statusAccum = statusAccum + (dt or 0)
	if statusAccum >= 0.2 then
		statusAccum = 0
		updateStatusLabel()
	end
end

local API_NAME = "OutdoorAPL"

local function boot()
	local okMenu, menuOk = pcall(buildMenu)
	if not okMenu then
		print("[aplane] menu build error: " .. tostring(menuOk))
	end
	pcall(ensureOverlay)
	if menuGui ~= nil then
		menuGui.Enabled = false
	end
	if overlayGui ~= nil then
		local pill = overlayGui:FindFirstChild("pill")
		if pill ~= nil then pill.Visible = true end
	end

	installDrag()
	installAntiAfk()

	bind(UserInputService.InputBegan, function(input)
		if input == nil or input.KeyCode == nil then return end
		if input.KeyCode == Enum.KeyCode.RightShift then
			if isTyping() then return end
			setMenu(not menuOpen)
		elseif input.KeyCode == Enum.KeyCode.Escape and menuOpen then
			setMenu(false)
		end
	end)

	local okRender, renderResult = pcall(function()
		return RunService.RenderStepped:Connect(function(dt)
			local ok, err = pcall(step, dt)
			if not ok then
				frameErrors = frameErrors + 1
				local now = os.clock()
				if now - lastFrameErrorLog > 5 then
					lastFrameErrorLog = now
					print("[aplane] frame error: " .. tostring(err))
				end
			end
		end)
	end)
	if okRender then
		renderConn = renderResult
	else
		print("[aplane] could not bind render step: " .. tostring(renderResult))
	end

	local env = (getgenv and getgenv()) or _G
	if env ~= nil then
		pcall(function() env[API_NAME] = api end)
	end
	pcall(function() _G[API_NAME] = api end)

	log("ok", "loaded v" .. VERSION .. " - RightShift for menu")
	if cfg.anti_afk then
		log("info", "anti afk armed")
	end
end

api.version = VERSION
api.booted = true
boot()
