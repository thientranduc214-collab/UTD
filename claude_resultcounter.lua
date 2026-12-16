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

local label = Instance.new("TextLabel")
label.Size = UDim2.fromOffset(160, 70)
label.Position = UDim2.fromOffset(10, 120)
label.BackgroundColor3 = Color3.fromRGB(24, 26, 34)
label.TextColor3 = Color3.new(1, 1, 1)
label.Font = Enum.Font.GothamMedium
label.TextSize = 14
label.Parent = gui
Instance.new("UICorner", label)

local function refresh()
	label.Text = ("Tong: %d\nWon: %d  Lost: %d"):format(count.total, count.won, count.lost)
end
refresh()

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

-- bam nut Lobby
local LOBBY_EVERY = 5 -- cu moi 5 tran thi ve Lobby

local function findButton(title, name)
	local root = title:FindFirstAncestorOfClass("ScreenGui") or pg
	for _, d in ipairs(root:GetDescendants()) do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and visible(d) and text(d) == name then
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

-- vong lap dem
local running, shown = true, false
task.spawn(function()
	while running do
		task.wait(0.5)
		local title = findTitle()
		if title and not shown then
			shown = true
			count.total += 1
			task.wait(1) -- cho chu Won/Lost hien
			local r = readResult(title)
			if r then count[r] += 1 end
			refresh()
			if count.total % LOBBY_EVERY == 0 then
				task.wait(1)
				local lobby = findButton(title, "lobby")
				if lobby then click(lobby) end
			end
		elseif not title then
			shown = false
		end
	end
end)

genv.ClaudeCounterStop = function()
	running = false
	afk:Disconnect()
	gui:Destroy()
end
