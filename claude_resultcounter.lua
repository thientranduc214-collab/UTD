-- Claude Result Counter (ban rut gon)
-- Moi lan bang "Mission Results" hien ra = +1. Dem Won / Lost.

local genv = (getgenv and getgenv()) or _G
if genv.ClaudeCounterStop then pcall(genv.ClaudeCounterStop) end

local Players = game:GetService("Players")
local VirtualUser = game:GetService("VirtualUser")
local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")

local count = { total = 0, won = 0, lost = 0 }

-- anti AFK
local afk = lp.Idled:Connect(function()
	VirtualUser:CaptureController()
	VirtualUser:ClickButton2(Vector2.new())
end)

-- UI
local gui = Instance.new("ScreenGui")
gui.Name = "ClaudeCounter"
gui.ResetOnSpawn = false
gui.Parent = (gethui and gethui()) or pg

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(170, 100)
frame.Position = UDim2.fromOffset(10, 120)
frame.BackgroundColor3 = Color3.fromRGB(24, 26, 34)
frame.BorderSizePixel = 0
frame.ClipsDescendants = true
frame.Active = true
frame.Draggable = true
frame.Parent = gui
Instance.new("UICorner", frame)

local bar = Instance.new("TextLabel")
bar.Size = UDim2.new(1, -56, 0, 24)
bar.BackgroundTransparency = 1
bar.Text = "  Mission counter"
bar.TextXAlignment = Enum.TextXAlignment.Left
bar.TextColor3 = Color3.new(1, 1, 1)
bar.Font = Enum.Font.GothamBold
bar.TextSize = 12
bar.Parent = frame

local play = Instance.new("TextButton")
play.Size = UDim2.fromOffset(24, 24)
play.Position = UDim2.new(1, -52, 0, 0)
play.BackgroundTransparency = 1
play.Text = "||"
play.TextColor3 = Color3.fromRGB(120, 230, 150)
play.Font = Enum.Font.GothamBold
play.TextSize = 14
play.Parent = frame

local mini = Instance.new("TextButton")
mini.Size = UDim2.fromOffset(24, 24)
mini.Position = UDim2.new(1, -26, 0, 0)
mini.BackgroundTransparency = 1
mini.Text = "-"
mini.TextColor3 = Color3.new(1, 1, 1)
mini.Font = Enum.Font.GothamBold
mini.TextSize = 18
mini.Parent = frame

local label = Instance.new("TextLabel")
label.Size = UDim2.new(1, -16, 1, -30)
label.Position = UDim2.fromOffset(8, 26)
label.BackgroundTransparency = 1
label.TextColor3 = Color3.new(1, 1, 1)
label.TextXAlignment = Enum.TextXAlignment.Left
label.TextYAlignment = Enum.TextYAlignment.Top
label.Font = Enum.Font.GothamMedium
label.TextSize = 14
label.Parent = frame

local minimized = false
mini.Activated:Connect(function()
	minimized = not minimized
	frame.Size = minimized and UDim2.fromOffset(170, 24) or UDim2.fromOffset(170, 100)
	mini.Text = minimized and "+" or "-"
end)

local enabled = true -- true = dang chay, false = tam dung
local elapsed, lastTick = 0, os.clock() -- thoi gian chi tinh luc dang chay

local function refresh()
	local t = math.floor(elapsed)
	label.Text = ("Tong: %d\nWon: %d  Lost: %d\nThoi gian: %02d:%02d:%02d"):format(
		count.total, count.won, count.lost, t // 3600, t % 3600 // 60, t % 60)
end
refresh()

play.Activated:Connect(function()
	enabled = not enabled
	play.Text = enabled and "||" or "\226\150\182" -- "||" = dang chay, tam giac = dang dung
	play.TextColor3 = enabled and Color3.fromRGB(120, 230, 150) or Color3.fromRGB(240, 200, 90)
	bar.Text = enabled and "  Mission counter" or "  Tam dung"
end)

-- doc man hinh
local function text(d)
	return d.Text:gsub("<[^>]->", ""):lower():match("^%s*(.-)%s*$")
end

local function visible(o)
	while o and not o:IsA("LayerCollector") do
		if o:IsA("GuiObject") and not o.Visible then return false end
		o = o.Parent
	end
	return o ~= nil and o.Enabled
end

local function findTitle()
	for _, d in ipairs(pg:GetDescendants()) do
		if d:IsA("TextLabel") and text(d) == "mission results" and visible(d) then
			return d
		end
	end
end

local function readResult(title)
	local root = title:FindFirstAncestorOfClass("ScreenGui") or pg
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("TextLabel") and visible(d) then
			local t = text(d)
			if t == "won" or t == "victory" then return "won" end
			if t == "lost" or t == "defeat" or t == "failed" then return "lost" end
		end
	end
end

-- bam nut
local function findButton(title, name)
	local root = title:FindFirstAncestorOfClass("ScreenGui") or pg
	for _, d in ipairs(root:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and visible(d) and text(d):find("^" .. name) then
			return d
		end
	end
end

local function click(obj)
	local btn = obj
	while btn and not btn:IsA("GuiButton") do btn = btn.Parent end
	if btn and firesignal then
		firesignal(btn.MouseButton1Click)
		firesignal(btn.Activated)
		return
	end
	-- du phong: click chuot that vao giua nut
	local p, s = obj.AbsolutePosition, obj.AbsoluteSize
	local inset = game:GetService("GuiService"):GetGuiInset()
	local x, y = p.X + s.X / 2, p.Y + s.Y / 2 + inset.Y
	local vim = game:GetService("VirtualInputManager")
	vim:SendMouseButtonEvent(x, y, 0, true, game, 0)
	vim:SendMouseButtonEvent(x, y, 0, false, game, 0)
end

-- dong ho
local running = true
task.spawn(function()
	while running do
		local now = os.clock()
		if enabled then elapsed += now - lastTick end
		lastTick = now
		refresh()
		task.wait(1)
	end
end)

local CLICK_DELAY = 0.3 -- giay giua 2 lan bam Replay (tang len neu muon cham hon)

-- vong lap chinh: bang hien ra -> dem +1 va bam Replay lien tuc moi CLICK_DELAY giay
local title, replay, pending
task.spawn(function()
	while running do
		if not enabled then
			task.wait(0.2)
			continue
		end
		if title and title.Parent and visible(title) then
			if pending then
				local r = readResult(title)
				if r then count[r] += 1 pending = false refresh() end
			end
			if not (replay and replay.Parent and visible(replay)) then
				replay = findButton(title, "replay")
			end
			if replay then click(replay) end
			task.wait(CLICK_DELAY)
		else
			title, replay = nil, nil
			pending = false
			task.wait(0.1)
			title = findTitle()
			if title then
				count.total += 1
				pending = true
				refresh()
			end
		end
	end
end)

genv.ClaudeCounterStop = function()
	running = false
	afk:Disconnect()
	gui:Destroy()
end
