-- Claude Result Counter (don gian)
-- Dem so lan bang "Mission Results" xuat hien (tong / Won / Lost). Co anti AFK don gian.
-- Luu so dem vao file claude_resultcounter.json de con khi vao lai.

local genv = (getgenv and getgenv()) or _G
if genv.ClaudeCounter and genv.ClaudeCounter.stop then pcall(genv.ClaudeCounter.stop) end

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local UIS = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")

local FILE = "claude_resultcounter.json"
local count = { total = 0, won = 0, lost = 0 }

pcall(function()
	if isfile and isfile(FILE) then
		local t = HttpService:JSONDecode(readfile(FILE))
		count.total, count.won, count.lost = t.total or 0, t.won or 0, t.lost or 0
	end
end)
local function save()
	pcall(function()
		if writefile then writefile(FILE, HttpService:JSONEncode(count)) end
	end)
end

local running = true
local conns = {}
local function on(sig, fn)
	local c = sig:Connect(fn)
	table.insert(conns, c)
	return c
end

-- ===== anti AFK don gian =====
on(lp.Idled, function()
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new())
	end)
end)

-- ===== doc man hinh =====
local function clean(d)
	if not (d:IsA("TextLabel") or d:IsA("TextButton")) then return "" end
	local t = d.ContentText
	if t == nil or t == "" then t = d.Text or "" end
	return (t:gsub("<[^>]->", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

local function visible(o)
	while o do
		if o:IsA("GuiObject") and not o.Visible then return false end
		if o:IsA("LayerCollector") then return o.Enabled end
		o = o.Parent
	end
	return false
end

local titles = {}
local function watch(o)
	if o:IsA("TextLabel") or o:IsA("TextButton") then
		local function chk()
			if string.lower(clean(o)) == "mission results" then titles[o] = true end
		end
		chk()
		on(o:GetPropertyChangedSignal("Text"), chk)
	end
end
for _, d in ipairs(pg:GetDescendants()) do watch(d) end
on(pg.DescendantAdded, watch)

local function shownTitle()
	for lab in pairs(titles) do
		if not lab.Parent then titles[lab] = nil
		elseif visible(lab) then return lab end
	end
end

local WON = { won = true, win = true, victory = true }
local LOST = { lost = true, lose = true, defeat = true, defeated = true, failed = true }
local function readResult(lab)
	local gui = lab:FindFirstAncestorOfClass("ScreenGui") or pg
	for _, d in ipairs(gui:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and visible(d) then
			local t = string.lower(clean(d))
			if WON[t] then return "won" end
			if LOST[t] then return "lost" end
		end
	end
end

-- ===== UI don gian =====
local ok, parent = pcall(function() return gethui and gethui() end)
local gui = Instance.new("ScreenGui")
gui.Name = "ClaudeCounter"
gui.ResetOnSpawn = false
gui.Parent = (ok and parent) or pg

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(170, 118)
frame.Position = UDim2.fromOffset(10, 120)
frame.BackgroundColor3 = Color3.fromRGB(24, 26, 34)
frame.BorderSizePixel = 0
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

local bar = Instance.new("TextLabel")
bar.Size = UDim2.new(1, 0, 0, 24)
bar.BackgroundColor3 = Color3.fromRGB(36, 39, 52)
bar.BorderSizePixel = 0
bar.Text = "  Mission counter"
bar.Font = Enum.Font.GothamBold
bar.TextSize = 12
bar.TextColor3 = Color3.new(1, 1, 1)
bar.TextXAlignment = Enum.TextXAlignment.Left
bar.Parent = frame
Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 8)

local info = Instance.new("TextLabel")
info.Size = UDim2.new(1, -16, 0, 50)
info.Position = UDim2.fromOffset(8, 28)
info.BackgroundTransparency = 1
info.Font = Enum.Font.Gotham
info.TextSize = 13
info.TextColor3 = Color3.new(1, 1, 1)
info.TextXAlignment = Enum.TextXAlignment.Left
info.TextYAlignment = Enum.TextYAlignment.Top
info.Parent = frame

local reset = Instance.new("TextButton")
reset.Size = UDim2.new(1, -16, 0, 26)
reset.Position = UDim2.new(0, 8, 1, -34)
reset.BackgroundColor3 = Color3.fromRGB(150, 55, 55)
reset.BorderSizePixel = 0
reset.Text = "Reset"
reset.Font = Enum.Font.GothamMedium
reset.TextSize = 13
reset.TextColor3 = Color3.new(1, 1, 1)
reset.Parent = frame
Instance.new("UICorner", reset).CornerRadius = UDim.new(0, 6)

local function refresh()
	info.Text = string.format("Tong: %d\nWon: %d   Lost: %d", count.total, count.won, count.lost)
end
reset.Activated:Connect(function()
	count.total, count.won, count.lost = 0, 0, 0
	save()
	refresh()
end)
refresh()

-- keo thanh tieu de
local dragging, ds, sp
bar.InputBegan:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
		dragging, ds, sp = true, i.Position, frame.Position
		i.Changed:Connect(function()
			if i.UserInputState == Enum.UserInputState.End then dragging = false end
		end)
	end
end)
on(UIS.InputChanged, function(i)
	if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
		local d = i.Position - ds
		frame.Position = UDim2.new(sp.X.Scale, sp.X.Offset + d.X, sp.Y.Scale, sp.Y.Offset + d.Y)
	end
end)

-- ===== dem: moi lan bang hien ra = +1 =====
local wasShown = false
task.spawn(function()
	while running do
		task.wait(0.5)
		local lab = shownTitle()
		if lab and not wasShown then
			wasShown = true
			count.total += 1
			task.wait(1) -- cho chu Won/Lost hien
			local r = readResult(lab)
			if r == "won" then count.won += 1 elseif r == "lost" then count.lost += 1 end
			save()
			refresh()
		elseif not lab then
			wasShown = false
		end
	end
end)

genv.ClaudeCounter = {
	count = count,
	stop = function()
		running = false
		for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
		gui:Destroy()
	end,
}
