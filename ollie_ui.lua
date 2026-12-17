--[[
	olliE UI — self-naming interface shell
	PC      : RightControl toggles the window
	Mobile  : floating button (can be turned off in Settings)
	Light   : no RenderStepped loops, tweens only, one ScreenGui, no external assets
	Usage   : local UI = loadstring(game:HttpGet("URL"))()
]]

local Players          = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")
local GuiService       = game:GetService("GuiService")

local ENV = (typeof(getgenv) == "function" and getgenv()) or _G
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local CONFIG = {
	Title        = ENV.OLLIE_UI_TITLE or "olliE",
	Subtitle     = ENV.OLLIE_UI_SUBTITLE or "self-named build",
	ToggleKey    = Enum.KeyCode.RightControl,
	Accent       = Color3.fromRGB(88, 166, 255),
	Scale        = 1,
	MobileButton = nil, -- resolved after IS_MOBILE
}

local IS_MOBILE = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

local Theme = {
	bg       = Color3.fromRGB(17, 18, 22),
	panel    = Color3.fromRGB(23, 25, 30),
	panelAlt = Color3.fromRGB(29, 32, 38),
	hover    = Color3.fromRGB(37, 41, 49),
	stroke   = Color3.fromRGB(255, 255, 255),
	text     = Color3.fromRGB(237, 240, 246),
	sub      = Color3.fromRGB(139, 146, 160),
	accent   = CONFIG.Accent,
	danger   = Color3.fromRGB(255, 96, 96),
	good     = Color3.fromRGB(74, 202, 133),
}

local F  = Enum.Font.Gotham
local FM = Enum.Font.GothamMedium
local FB = Enum.Font.GothamBold

--// ---------------------------------------------------------------- utilities

local function inst(class, props, children)
	local o = Instance.new(class)
	if props then
		for k, v in next, props do
			if k ~= "Parent" then o[k] = v end
		end
	end
	if children then
		for _, c in next, children do
			c.Parent = o
		end
	end
	if props and props.Parent then
		o.Parent = props.Parent
	end
	return o
end

local function corner(r, parent)
	return inst("UICorner", { CornerRadius = UDim.new(0, r), Parent = parent })
end

local function stroke(color, transparency, thickness, parent)
	return inst("UIStroke", {
		Color = color or Theme.stroke,
		Transparency = transparency or 0.9,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})
end

local function pad(all, parent)
	return inst("UIPadding", {
		PaddingTop = UDim.new(0, all),
		PaddingBottom = UDim.new(0, all),
		PaddingLeft = UDim.new(0, all),
		PaddingRight = UDim.new(0, all),
		Parent = parent,
	})
end

local function tween(obj, props, time, style, dir)
	local t = TweenService:Create(
		obj,
		TweenInfo.new(time or 0.16, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

local function label(props)
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.BorderSizePixel = 0
	props.Font = props.Font or F
	props.TextColor3 = props.TextColor3 or Theme.text
	props.TextSize = props.TextSize or 13
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	props.RichText = true
	return inst("TextLabel", props)
end

local function viewport()
	local cam = workspace.CurrentCamera
	return cam and cam.ViewportSize or Vector2.new(1280, 720)
end

local function autoScale()
	local v = viewport()
	if IS_MOBILE then
		return math.clamp(math.min(v.X / 620, v.Y / 460), 0.62, 1)
	end
	return math.clamp(math.min(v.X / 1000, v.Y / 720), 0.88, 1)
end

local function makeDraggable(frame, handle)
	handle = handle or frame
	local dragging, dragStart, startPos = false, nil, nil

	handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = frame.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if not dragging then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch then
			local d = input.Position - dragStart
			frame.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + d.X,
				startPos.Y.Scale,
				startPos.Y.Offset + d.Y
			)
		end
	end)
end

local function hover(btn, base, on)
	btn.MouseEnter:Connect(function()
		tween(btn, { BackgroundColor3 = on or Theme.hover }, 0.12)
	end)
	btn.MouseLeave:Connect(function()
		tween(btn, { BackgroundColor3 = base }, 0.12)
	end)
end

--// ---------------------------------------------------------------- root

local old = PlayerGui:FindFirstChild("olliE_UI")
if old then old:Destroy() end

local gui = inst("ScreenGui", {
	Name = "olliE_UI",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 999,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = PlayerGui,
})

local W, H = 560, 368
local HEADER_H, SIDEBAR_W, FOOTER_H = 46, 138, 30

local main = inst("Frame", {
	Name = "Main",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0.5, 0),
	Size = UDim2.fromOffset(W, H),
	BackgroundColor3 = Theme.bg,
	BorderSizePixel = 0,
	Parent = gui,
})
corner(14, main)
stroke(Theme.stroke, 0.88, 1, main)

local uiScale = inst("UIScale", { Scale = autoScale() * CONFIG.Scale, Parent = main })

-- accent hairline across the top
local topLine = inst("Frame", {
	Size = UDim2.new(1, -28, 0, 2),
	Position = UDim2.new(0, 14, 0, 0),
	BackgroundColor3 = Theme.accent,
	BorderSizePixel = 0,
	Parent = main,
})
corner(2, topLine)
inst("UIGradient", {
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	}),
	Parent = topLine,
})

--// header

local header = inst("Frame", {
	Size = UDim2.new(1, 0, 0, HEADER_H),
	BackgroundTransparency = 1,
	Parent = main,
})
makeDraggable(main, header)

local titleLbl = label({
	Text = CONFIG.Title,
	Font = FB,
	TextSize = 15,
	Position = UDim2.fromOffset(18, 8),
	Size = UDim2.new(0.55, 0, 0, 18),
	Parent = header,
})

local subLbl = label({
	Text = CONFIG.Subtitle,
	TextColor3 = Theme.sub,
	TextSize = 11,
	Position = UDim2.fromOffset(18, 25),
	Size = UDim2.new(0.55, 0, 0, 14),
	Parent = header,
})

local function hoverB(b, tint)
	b.MouseEnter:Connect(function()
		tween(b, { BackgroundTransparency = 0, BackgroundColor3 = tint or Theme.hover }, 0.12)
	end)
	b.MouseLeave:Connect(function()
		tween(b, { BackgroundTransparency = 1 }, 0.12)
	end)
end

local function iconBtn(glyph, xoff, tint)
	local b = inst("TextButton", {
		Text = glyph,
		Font = FB,
		TextSize = 15,
		TextColor3 = Theme.sub,
		BackgroundColor3 = tint or Theme.hover,
		BackgroundTransparency = 1,
		Position = UDim2.new(1, xoff, 0, 11),
		Size = UDim2.fromOffset(24, 24),
		AutoButtonColor = false,
		Parent = header,
	})
	corner(7, b)
	hoverB(b, tint)
	return b
end

local closeBtn = iconBtn("×", -34, Theme.danger)
local minBtn = iconBtn("–", -62, Theme.hover)

--// sidebar

local sidebar = inst("Frame", {
	Size = UDim2.new(0, SIDEBAR_W, 1, -(HEADER_H + FOOTER_H + 6)),
	Position = UDim2.fromOffset(0, HEADER_H),
	BackgroundTransparency = 1,
	Parent = main,
})
inst("UIListLayout", {
	Padding = UDim.new(0, 4),
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = sidebar,
})
inst("UIPadding", {
	PaddingLeft = UDim.new(0, 10),
	PaddingRight = UDim.new(0, 10),
	PaddingTop = UDim.new(0, 4),
	Parent = sidebar,
})

--// content

local content = inst("Frame", {
	Size = UDim2.new(1, -SIDEBAR_W, 1, -(HEADER_H + FOOTER_H + 6)),
	Position = UDim2.fromOffset(SIDEBAR_W, HEADER_H),
	BackgroundTransparency = 1,
	Parent = main,
})

--// footer

local footer = inst("Frame", {
	Size = UDim2.new(1, 0, 0, FOOTER_H),
	Position = UDim2.new(0, 0, 1, -FOOTER_H),
	BackgroundColor3 = Theme.panel,
	BackgroundTransparency = 0.4,
	BorderSizePixel = 0,
	Parent = main,
})
corner(10, footer)

local footLbl = label({
	Text = IS_MOBILE and "tap the floating button" or ("<font color=\"#8B92A0\">" .. CONFIG.ToggleKey.Name .. "</font> to toggle"),
	TextColor3 = Theme.sub,
	TextSize = 11,
	Position = UDim2.fromOffset(14, 0),
	Size = UDim2.new(1, -28, 1, 0),
	TextYAlignment = Enum.TextYAlignment.Center,
	Parent = footer,
})

--// notifications

local notifHolder = inst("Frame", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -14, 0, 14),
	Size = UDim2.fromOffset(250, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1,
	Parent = gui,
})
inst("UIListLayout", {
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
	HorizontalAlignment = Enum.HorizontalAlignment.Right,
	Parent = notifHolder,
})

--// mobile toggle button

local mobileBtn = inst("TextButton", {
	Name = "MobileToggle",
	Size = UDim2.fromOffset(54, 54),
	Position = UDim2.new(1, -66, 0.55, 0),
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundColor3 = Theme.panel,
	Text = "",
	AutoButtonColor = false,
	ClipsDescendants = true,
	Parent = gui,
	Visible = false,
})
corner(27, mobileBtn)
local mStroke = stroke(Theme.accent, 0.45, 1.5, mobileBtn)
inst("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.panelAlt),
		ColorSequenceKeypoint.new(1, Theme.bg),
	}),
	Parent = mobileBtn,
})
inst("UIGradient", {
	Rotation = 90,
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(1, 0.2),
	}),
	Parent = mStroke,
})

local mobileGlyph = label({
	Text = "o",
	Font = FB,
	TextSize = 22,
	TextColor3 = Theme.accent,
	Size = UDim2.fromScale(1, 1),
	TextXAlignment = Enum.TextXAlignment.Center,
	TextYAlignment = Enum.TextYAlignment.Center,
	Parent = mobileBtn,
})

--// ---------------------------------------------------------------- api

local UI = {}
UI.Theme = Theme
UI.Config = CONFIG
UI.IsMobile = IS_MOBILE
UI.Open = not IS_MOBILE
UI._tabs = {}

local activeTab = nil
local tabCount = 0

--// ---------------------------------------------------------------- tabs

local function createTab(name)
	tabCount = tabCount + 1
	local orderIdx = tabCount
	local elementOrder = 0
	local nextOrder = function()
		elementOrder = elementOrder + 1
		return elementOrder
	end

	local btn = inst("TextButton", {
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundColor3 = Theme.panelAlt,
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = orderIdx,
		Parent = sidebar,
	})
	corner(8, btn)

	local bar = inst("Frame", {
		Size = UDim2.new(0, 3, 0, 14),
		Position = UDim2.new(0, 0, 0.5, -7),
		BackgroundColor3 = Theme.accent,
		BorderSizePixel = 0,
		Visible = false,
		Parent = btn,
	})
	corner(2, bar)

	local txt = label({
		Text = name,
		TextSize = 12,
		TextColor3 = Theme.sub,
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -18, 1, 0),
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = btn,
	})

	local page = inst("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.stroke,
		ScrollBarImageTransparency = 0.82,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
		Visible = false,
		Parent = content,
	})
	inst("UIPadding", {
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 12),
		PaddingTop = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 10),
		Parent = page,
	})
	inst("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = page,
	})

	local tab = { Name = name, Button = btn, Page = page, Index = orderIdx }

	tab.Activate = function()
		tween(btn, { BackgroundTransparency = 0, BackgroundColor3 = Theme.panelAlt }, 0.14)
		tween(txt, { TextColor3 = Theme.text }, 0.14)
		bar.Visible = true
		page.Visible = true
		page.CanvasPosition = Vector2.new(0, 0)
	end

	tab.Deactivate = function()
		tween(btn, { BackgroundTransparency = 1 }, 0.14)
		tween(txt, { TextColor3 = Theme.sub }, 0.14)
		bar.Visible = false
		page.Visible = false
	end

	btn.MouseEnter:Connect(function()
		if activeTab ~= tab then
			tween(txt, { TextColor3 = Theme.text }, 0.1)
		end
	end)
	btn.MouseLeave:Connect(function()
		if activeTab ~= tab then
			tween(txt, { TextColor3 = Theme.sub }, 0.1)
		end
	end)

	btn.MouseButton1Click:Connect(function()
		if activeTab ~= tab then
			if activeTab then activeTab.Deactivate() end
			activeTab = tab
			activeTab.Activate()
		end
	end)

	table.insert(UI._tabs, tab)
	return tab
end

--// ---------------------------------------------------------------- elements

local function makeRow(page, nextOrder, height)
	return inst("Frame", {
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 1,
		LayoutOrder = nextOrder(),
		Parent = page,
	})
end

local function createToggle(page, nextOrder, opts)
	local state = opts.Default and true or false
	local row = makeRow(page, nextOrder, 38)

	label({
		Text = opts.Text or "Toggle",
		TextSize = 13,
		Position = UDim2.fromOffset(2, 0),
		Size = UDim2.new(1, -60, 1, 0),
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = row,
	})

	local pill = inst("Frame", {
		Size = UDim2.fromOffset(38, 20),
		Position = UDim2.new(1, -40, 0.5, -10),
		BackgroundColor3 = state and Theme.accent or Theme.panelAlt,
		BorderSizePixel = 0,
		Parent = row,
	})
	corner(10, pill)

	local knob = inst("Frame", {
		Size = UDim2.fromOffset(16, 16),
		Position = UDim2.fromOffset(state and 20 or 2, 2),
		BackgroundColor3 = Color3.fromRGB(245, 247, 250),
		BorderSizePixel = 0,
		Parent = pill,
	})
	corner(8, knob)

	local function paint(anim)
		local x = state and 20 or 2
		local color = state and Theme.accent or Theme.panelAlt
		if anim then
			tween(knob, { Position = UDim2.fromOffset(x, 2) }, 0.14)
			tween(pill, { BackgroundColor3 = color }, 0.14)
		else
			knob.Position = UDim2.fromOffset(x, 2)
			pill.BackgroundColor3 = color
		end
	end

	local handle = {}
	handle.Set = function(v, silent)
		state = v and true or false
		paint(true)
		if not silent and opts.Callback then task.spawn(opts.Callback, state) end
	end
	handle.Get = function()
		return state
	end

	row.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			state = not state
			paint(true)
			if opts.Callback then task.spawn(opts.Callback, state) end
		end
	end)

	return handle
end

local function createSlider(page, nextOrder, opts)
	local min = opts.Min or 0
	local max = opts.Max or 100
	local step = opts.Step
	local value = math.clamp(opts.Default or min, min, max)
	local fmt = opts.Format or (step and step < 1 and "%.2f" or "%.0f")

	local row = makeRow(page, nextOrder, 46)

	label({
		Text = opts.Text or "Slider",
		TextSize = 13,
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -84, 0, 16),
		Parent = row,
	})

	local valLbl = label({
		Text = string.format(fmt, value),
		TextSize = 12,
		TextColor3 = Theme.sub,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(1, -84, 0, 2),
		Size = UDim2.fromOffset(80, 16),
		Parent = row,
	})

	local track = inst("Frame", {
		Size = UDim2.new(1, -4, 0, 6),
		Position = UDim2.new(0, 2, 0, 29),
		BackgroundColor3 = Theme.panelAlt,
		BorderSizePixel = 0,
		Parent = row,
	})
	corner(3, track)

	local fill = inst("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = Theme.accent,
		BorderSizePixel = 0,
		Parent = track,
	})
	corner(3, fill)

	local knob = inst("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = Color3.fromRGB(245, 247, 250),
		BorderSizePixel = 0,
		Parent = track,
	})
	corner(7, knob)

	local function paint()
		local span = max - min
		local a = span > 0 and ((value - min) / span) or 0
		a = math.clamp(a, 0, 1)
		fill.Size = UDim2.new(a, 0, 1, 0)
		knob.Position = UDim2.new(a, 0, 0.5, 0)
		valLbl.Text = string.format(fmt, value)
	end
	paint()

	local dragging = false
	local function apply(x)
		local absX = track.AbsolutePosition.X
		local absW = track.AbsoluteSize.X
		if absW <= 0 then return end
		local a = math.clamp((x - absX) / absW, 0, 1)
		local raw = min + (max - min) * a
		if step then
			raw = math.floor(raw / step + 0.5) * step
		end
		raw = math.clamp(raw, min, max)
		if raw ~= value then
			value = raw
			paint()
			if opts.Callback then task.spawn(opts.Callback, value) end
		end
	end

	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			apply(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not dragging then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch then
			apply(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)

	local handle = {}
	handle.Set = function(v, silent)
		value = math.clamp(v, min, max)
		paint()
		if not silent and opts.Callback then task.spawn(opts.Callback, value) end
	end
	handle.Get = function()
		return value
	end
	return handle
end

local function createButton(page, nextOrder, opts)
	local b = inst("TextButton", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = Theme.panelAlt,
		Text = opts.Text or "Button",
		Font = FM,
		TextSize = 13,
		TextColor3 = Theme.text,
		AutoButtonColor = false,
		LayoutOrder = nextOrder(),
		Parent = page,
	})
	corner(8, b)
	stroke(Theme.stroke, 0.92, 1, b)
	hover(b, Theme.panelAlt, Theme.hover)
	b.MouseButton1Click:Connect(function()
		if opts.Callback then task.spawn(opts.Callback) end
	end)
	return b
end

local function createTextbox(page, nextOrder, opts)
	local row = makeRow(page, nextOrder, 38)

	label({
		Text = opts.Text or "Text",
		TextSize = 13,
		Position = UDim2.fromOffset(2, 0),
		Size = UDim2.new(1, -150, 1, 0),
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = row,
	})

	local box = inst("TextBox", {
		Size = UDim2.fromOffset(140, 28),
		Position = UDim2.new(1, -140, 0.5, -14),
		BackgroundColor3 = Theme.panelAlt,
		Text = opts.Default or "",
		PlaceholderText = opts.Placeholder or "type here",
		PlaceholderColor3 = Theme.sub,
		TextColor3 = Theme.text,
		Font = F,
		TextSize = 12,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		BorderSizePixel = 0,
		Parent = row,
	})
	corner(8, box)
	stroke(Theme.stroke, 0.92, 1, box)
	inst("UIPadding", {
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
		Parent = box,
	})

	box.FocusLost:Connect(function(enterPressed)
		if opts.Callback then task.spawn(opts.Callback, box.Text, enterPressed) end
	end)
	return box
end

local function createKeybind(page, nextOrder, opts)
	local row = makeRow(page, nextOrder, 38)
	local current = opts.Default or Enum.KeyCode.Unknown

	label({
		Text = opts.Text or "Keybind",
		TextSize = 13,
		Position = UDim2.fromOffset(2, 0),
		Size = UDim2.new(1, -132, 1, 0),
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = row,
	})

	local btn = inst("TextButton", {
		Size = UDim2.fromOffset(120, 26),
		Position = UDim2.new(1, -120, 0.5, -13),
		BackgroundColor3 = Theme.panelAlt,
		Text = current.Name,
		Font = FM,
		TextSize = 12,
		TextColor3 = Theme.text,
		AutoButtonColor = false,
		Parent = row,
	})
	corner(8, btn)
	stroke(Theme.stroke, 0.92, 1, btn)
	hover(btn, Theme.panelAlt, Theme.hover)

	local listening = false
	local conn = nil

	btn.MouseButton1Click:Connect(function()
		if listening then return end
		listening = true
		btn.Text = "..."
		btn.TextColor3 = Theme.accent
		conn = UserInputService.InputBegan:Connect(function(input, gp)
			if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
			if not listening then return end
			if gp and input.KeyCode == Enum.KeyCode.Escape then
				-- escape cancels capture
			else
				current = input.KeyCode
			end
			listening = false
			if conn then conn:Disconnect() conn = nil end
			btn.Text = current.Name
			btn.TextColor3 = Theme.text
			if opts.Callback then task.spawn(opts.Callback, current) end
		end)
	end)

	local handle = {}
	handle.Get = function()
		return current
	end
	handle.Set = function(code)
		current = code
		btn.Text = code.Name
	end
	return handle
end

local function createDropdown(page, nextOrder, opts)
	local options = opts.Options or {}
	local current = opts.Default or options[1] or ""

	local holder = inst("Frame", {
		Size = UDim2.new(1, 0, 0, 34),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = nextOrder(),
		Parent = page,
	})

	local head = inst("TextButton", {
		Size = UDim2.new(1, 0, 0, 34),
		Position = UDim2.fromOffset(0, 0),
		BackgroundColor3 = Theme.panelAlt,
		Text = "",
		AutoButtonColor = false,
		Parent = holder,
	})
	corner(8, head)
	stroke(Theme.stroke, 0.92, 1, head)
	hover(head, Theme.panelAlt, Theme.hover)

	label({
		Text = opts.Text or "Select",
		TextSize = 13,
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(0.5, -12, 1, 0),
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = head,
	})
	local curLbl = label({
		Text = "▾  " .. tostring(current),
		TextSize = 12,
		TextColor3 = Theme.sub,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.new(0.5, -12, 1, 0),
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = head,
	})

	local list = inst("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		Position = UDim2.fromOffset(0, 38),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = holder,
	})
	inst("UIListLayout", {
		Padding = UDim.new(0, 2),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = list,
	})

	local open = false
	local function toggleList()
		open = not open
		local target = open and (#options * 28 + 4) or 0
		tween(list, { Size = UDim2.new(1, 0, 0, target) }, 0.16)
		tween(head, { BackgroundTransparency = open and 0 or 1 }, 0.1)
		curLbl.Text = (open and "▴  " or "▾  ") .. tostring(current)
	end

	for i, option in next, options do
		local item = inst("TextButton", {
			Size = UDim2.new(1, 0, 0, 26),
			BackgroundColor3 = Theme.panelAlt,
			Text = tostring(option),
			Font = F,
			TextSize = 12,
			TextColor3 = Theme.text,
			TextXAlignment = Enum.TextXAlignment.Left,
			AutoButtonColor = false,
			LayoutOrder = i,
			Parent = list,
		})
		corner(6, item)
		inst("UIPadding", { PaddingLeft = UDim.new(0, 12), Parent = item })
		hover(item, Theme.panelAlt, Theme.hover)
		item.MouseButton1Click:Connect(function()
			current = option
			curLbl.Text = "▾  " .. tostring(current)
			open = false
			tween(list, { Size = UDim2.new(1, 0, 0, 0) }, 0.14)
			if opts.Callback then task.spawn(opts.Callback, current) end
		end)
	end

	head.MouseButton1Click:Connect(toggleList)

	local handle = {}
	handle.Get = function()
		return current
	end
	handle.Set = function(option)
		if table.find(options, option) then
			current = option
			curLbl.Text = "▾  " .. tostring(current)
		end
	end
	return handle
end

local function createLabel(page, nextOrder, opts)
	return label({
		Text = opts.Text or "",
		TextSize = opts.TextSize or 12,
		TextColor3 = opts.Color or Theme.sub,
		TextWrapped = true,
		Size = UDim2.new(1, -4, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = nextOrder(),
		Parent = page,
	})
end

local function createSection(page, nextOrder, opts)
	local holder = inst("Frame", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
		LayoutOrder = nextOrder(),
		Parent = page,
	})
	label({
		Text = string.upper(opts.Text or "SECTION"),
		Font = FB,
		TextSize = 10,
		TextColor3 = Theme.sub,
		Position = UDim2.fromOffset(2, 8),
		Size = UDim2.new(1, -4, 0, 14),
		Parent = holder,
	})
	local line = inst("Frame", {
		Size = UDim2.new(1, -4, 0, 1),
		Position = UDim2.new(0, 2, 0, 25),
		BackgroundColor3 = Theme.stroke,
		BackgroundTransparency = 0.92,
		BorderSizePixel = 0,
		Parent = holder,
	})
	return holder
end

--// ---------------------------------------------------------------- tab bindings

UI.Tab = function(name)
	local tab = createTab(name)
	tab._next = nextOrder
	tab.Toggle   = function(opts) return createToggle(tab.Page, nextOrder, opts) end
	tab.Slider   = function(opts) return createSlider(tab.Page, nextOrder, opts) end
	tab.Button   = function(opts) return createButton(tab.Page, nextOrder, opts) end
	tab.Textbox  = function(opts) return createTextbox(tab.Page, nextOrder, opts) end
	tab.Keybind  = function(opts) return createKeybind(tab.Page, nextOrder, opts) end
	tab.Dropdown = function(opts) return createDropdown(tab.Page, nextOrder, opts) end
	tab.Label    = function(opts) return createLabel(tab.Page, nextOrder, opts) end
	tab.Section  = function(opts) return createSection(tab.Page, nextOrder, opts) end
	return tab
end

--// ---------------------------------------------------------------- behaviour

local mobileToggle = IS_MOBILE
local minimized = false

local function refreshScale()
	uiScale.Scale = autoScale() * CONFIG.Scale
end

local function setOpen(open)
	UI.Open = open
	if open then
		minimized = false
		sidebar.Visible = true
		content.Visible = true
		footer.Visible = true
		main.Size = UDim2.fromOffset(W, H)
		main.Visible = true
		main.GroupTransparency = 1
		tween(main, { GroupTransparency = 0 }, 0.18)
	else
		local t = tween(main, { GroupTransparency = 1 }, 0.14)
		t.Completed:Connect(function()
			if not UI.Open then
				main.Visible = false
			end
		end)
	end
end

UI.SetOpen = setOpen
UI.Toggle = function()
	setOpen(not UI.Open)
end
UI.SetTitle = function(name)
	CONFIG.Title = name
	titleLbl.Text = name
end
UI.SetSubtitle = function(text)
	CONFIG.Subtitle = text
	subLbl.Text = text
end

--// notifications

local notifCount = 0
UI.Notify = function(text, kind, duration)
	notifCount = notifCount + 1
	local tint = Theme.accent
	if kind == "ok" then
		tint = Theme.good
	elseif kind == "err" then
		tint = Theme.danger
	end

	local toast = inst("Frame", {
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = Theme.panel,
		BorderSizePixel = 0,
		LayoutOrder = notifCount,
		GroupTransparency = 1,
		Parent = notifHolder,
	})
	corner(10, toast)
	stroke(tint, 0.55, 1, toast)

	local pip = inst("Frame", {
		Size = UDim2.new(0, 3, 0, 16),
		Position = UDim2.new(0, 0, 0.5, -8),
		BackgroundColor3 = tint,
		BorderSizePixel = 0,
		Parent = toast,
	})
	corner(2, pip)

	label({
		Text = text,
		TextSize = 12,
		TextWrapped = true,
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -22, 1, 0),
		TextYAlignment = Enum.TextYAlignment.Center,
		Parent = toast,
	})

	tween(toast, { GroupTransparency = 0 }, 0.16)
	task.delay(duration or 2.8, function()
		if toast.Parent then
			local t = tween(toast, { GroupTransparency = 1 }, 0.2)
			t.Completed:Connect(function()
				toast:Destroy()
			end)
		end
	end)
	return toast
end

--// mobile floating button

local mDrag, mMoved, mTouch, mCenter = false, 0, nil, nil

mobileBtn.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		mDrag = true
		mMoved = 0
		mTouch = input.Position
		local abs = mobileBtn.AbsolutePosition
		local size = mobileBtn.AbsoluteSize
		mCenter = Vector2.new(abs.X + size.X / 2, abs.Y + size.Y / 2)
		tween(mobileBtn, { Size = UDim2.fromOffset(50, 50) }, 0.1)
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if not mDrag then return end
	if input.UserInputType == Enum.UserInputType.Touch
		or input.UserInputType == Enum.UserInputType.MouseMovement then
		local d = input.Position - mTouch
		if d.Magnitude > mMoved then
			mMoved = d.Magnitude
		end
		local v = viewport()
		local half = mobileBtn.AbsoluteSize / 2
		local x = math.clamp(mCenter.X + d.X, half.X, math.max(half.X, v.X - half.X))
		local y = math.clamp(mCenter.Y + d.Y, half.Y, math.max(half.Y, v.Y - half.Y))
		mobileBtn.Position = UDim2.fromOffset(x, y)
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		if mDrag then
			tween(mobileBtn, { Size = UDim2.fromOffset(54, 54) }, 0.12)
			if mMoved < 10 then
				setOpen(not UI.Open)
			end
		end
		mDrag = false
	end
end)

--// ---------------------------------------------------------------- built-in tabs

local mainTab = UI.Tab("Main")
mainTab.Section({ Text = "BẢNG ĐIỀU KHIỂN" })
mainTab.Label({
	Text = "Khung UI dùng lại được. Đổi tên ở ô dưới, mọi phần tử đã nối sẵn.",
})
mainTab.Textbox({
	Text = "Tên script",
	Default = CONFIG.Title,
	Placeholder = "tên của bạn",
	Callback = function(value)
		if value ~= "" then
			UI.SetTitle(value)
		end
	end,
})
mainTab.Toggle({
	Text = "Chức năng mẫu",
	Default = true,
	Callback = function(on)
		UI.Notify(on and "đã bật chức năng mẫu" or "đã tắt chức năng mẫu", on and "ok" or "info")
	end,
})
mainTab.Slider({
	Text = "Cường độ",
	Min = 0,
	Max = 100,
	Default = 50,
	Step = 1,
	Callback = function() end,
})
mainTab.Dropdown({
	Text = "Chế độ",
	Options = { "Tự động", "Thủ công", "Im lặng" },
	Default = "Tự động",
	Callback = function(value)
		UI.Notify("chế độ: " .. value)
	end,
})
mainTab.Keybind({
	Text = "Phím kích hoạt",
	Default = Enum.KeyCode.E,
	Callback = function(key)
		UI.Notify("gán phím " .. key.Name)
	end,
})
mainTab.Button({
	Text = "Chạy thử",
	Callback = function()
		UI.Notify("build chạy ổn", "ok")
	end,
})

local setTab = UI.Tab("Settings")
setTab.Section({ Text = "GIAO DIỆN" })
setTab.Toggle({
	Text = "Nút nổi mobile",
	Default = IS_MOBILE,
	Callback = function(on)
		mobileToggle = on
		mobileBtn.Visible = on
	end,
})
setTab.Slider({
	Text = "Tỉ lệ UI",
	Min = 0.75,
	Max = 1.35,
	Default = 1,
	Step = 0.05,
	Format = "%.2f",
	Callback = function(value)
		CONFIG.Scale = value
		refreshScale()
	end,
})
setTab.Section({ Text = "ĐIỀU KHIỂN" })
setTab.Keybind({
	Text = "Phím bật/tắt",
	Default = CONFIG.ToggleKey,
	Callback = function(key)
		CONFIG.ToggleKey = key
		footLbl.Text = '<font color="#8B92A0">' .. key.Name .. "</font> to toggle"
	end,
})
setTab.Button({
	Text = "Về giữa màn hình",
	Callback = function()
		tween(main, { Position = UDim2.new(0.5, 0, 0.5, 0) }, 0.18)
	end,
})
setTab.Section({ Text = "HỆ THỐNG" })
setTab.Button({
	Text = "Đóng UI",
	Callback = function()
		setOpen(false)
	end,
})

--// ---------------------------------------------------------------- wiring

closeBtn.MouseButton1Click:Connect(function()
	setOpen(false)
end)

minBtn.MouseButton1Click:Connect(function()
	minimized = not minimized
	sidebar.Visible = not minimized
	content.Visible = not minimized
	footer.Visible = not minimized
	tween(main, { Size = UDim2.fromOffset(W, minimized and HEADER_H or H) }, 0.18)
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == CONFIG.ToggleKey then
		setOpen(not UI.Open)
	end
end)

if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)
	end
	refreshScale()
end)

mobileBtn.Visible = mobileToggle
refreshScale()

local first = UI._tabs[1]
if first then
	activeTab = first
	first.Activate()
end

if IS_MOBILE then
	main.Visible = false
	main.GroupTransparency = 1
	UI.Open = false
else
	setOpen(true)
end

ENV.OLLIE_UI = UI
return UI
