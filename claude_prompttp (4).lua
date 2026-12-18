-- Claude Prompt TP (Obsidian UI)
-- Thay ProximityPrompt nao khop 3 muc tieu duoi day thi tu dich chuyen den ben canh:
--   1) Time Machine  - Escape
--   2) Zero Button   - Activate
--   3) Ultimate Fused Warrior - Pay 10000 Yen
-- Toi noi thi tu bam prompt (bat/tat tung cai). Thay bang "Mission Results" thi tu bam Next; khong co Next thi bam Replay.
-- Dem Won/Lost, thoi gian chay script, anti-afk.

local genv = (getgenv and getgenv()) or _G
if genv.ClaudePromptTP and genv.ClaudePromptTP.stop then pcall(genv.ClaudePromptTP.stop) end

local Players = game:GetService("Players")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")
local START = os.time()
local FILE = "claude_prompttp.json"

local OBSIDIAN = "https://raw.githubusercontent.com/deividcomsono/Obsidian/main/Library.lua"

local TARGETS = {
	{ id = "time",  label = "Time Machine (Escape)",          match = function(o, a) return o:find("time machine", 1, true) end },
	{ id = "zero",  label = "Zero Button (Activate)",         match = function(o, a) return o:find("zero button", 1, true) end },
	{ id = "fused", label = "Ultimate Fused Warrior (Pay)",   match = function(o, a) return o:find("fused warrior", 1, true) end },
}

local CFG = {
	auto = true,
	enabled = { time = true, zero = true, fused = true },
	every = 1,       -- giay giua cac lan quet
	again = 10,      -- giay truoc khi dich chuyen lai den cung 1 prompt
	near = 8,        -- da o gan hon (stud) thi khong dich chuyen
	height = 3,
	press = { time = true, zero = true, fused = true },  -- tu bam sau khi toi
	pressDelay = 0.05,
	fusedTries = 5,   -- toi da bao nhieu lan thu cho Fused Warrior (tranh tra tien lap lai)
	retries = 20,     -- Time Machine / Zero Button: so lan thu lai toi da neu chua bam duoc
	maxTime = 30,     -- ...va toi da bao nhieu giay
	fusedWait = 1.5,  -- giay cho xem prompt da xong chua
	autoNext = true,
	autoReplay = true, -- khong co nut Next thi bam Replay
	nextDelay = 1.5,  -- giay cho sau khi bang hien truoc khi bam Next
	vimFallback = false,
	afk = true,
	afkMin = 10,
}

local count = { total = 0, won = 0, lost = 0, nexts = 0 }
pcall(function()
	if isfile and isfile(FILE) then
		local t = HttpService:JSONDecode(readfile(FILE))
		count.total, count.won, count.lost, count.nexts = t.total or 0, t.won or 0, t.lost or 0, t.nexts or 0
	end
end)
local function saveCount()
	pcall(function() if writefile then writefile(FILE, HttpService:JSONEncode(count)) end end)
end

local running = true
local conns = {}
local function on(sig, fn)
	local c = sig:Connect(fn)
	table.insert(conns, c)
	return c
end

local Library
local function notify(t, d)
	if Library and not Library.Unloaded then
		pcall(function() Library:Notify({ Title = t, Description = d, Time = 3 }) end)
	end
end

-- ===================== quet ProximityPrompt =====================
local prompts = {}   -- prompt -> target id
local function classify(p)
	local o = string.lower(p.ObjectText or "")
	local a = string.lower(p.ActionText or "")
	for _, t in ipairs(TARGETS) do
		if t.match(o, a) then return t.id end
	end
end
local function watch(d)
	if d:IsA("ProximityPrompt") then
		local id = classify(d)
		if id then prompts[d] = id end
	end
end
on(workspace.DescendantAdded, watch)
on(workspace.DescendantRemoving, function(d) if prompts[d] then prompts[d] = nil end end)
task.spawn(function()
	local n = 0
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("ProximityPrompt") then watch(d) end
		n += 1
		if n % 400 == 0 then task.wait() end   -- nhuong frame, khong giat
		if not running then return end
	end
end)

local function promptPos(p)
	local par = p.Parent
	if not par then return nil end
	if par:IsA("Attachment") then return par.WorldPosition end
	if par:IsA("BasePart") then return par.Position end
	if par:IsA("Model") then return par:GetPivot().Position end
	local bp = par:FindFirstChildWhichIsA("BasePart", true)
	return bp and bp.Position
end

-- ===================== dich chuyen =====================
local function teleport(pos, noHeight)
	local char = lp.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (hum and root) then return false end
	local target = pos + Vector3.new(0, noHeight and 0 or CFG.height, 0)
	local seat = hum.SeatPart
	if seat then
		-- dang ngoi xe: dich ca xe
		local base = seat.AssemblyRootPart or seat
		local delta = target - seat.Position
		base.AssemblyLinearVelocity = Vector3.zero
		base.AssemblyAngularVelocity = Vector3.zero
		base.CFrame = base.CFrame + delta
	else
		root.AssemblyLinearVelocity = Vector3.zero
		char:PivotTo(CFrame.new(target) * (char:GetPivot() - char:GetPivot().Position))
	end
	return true
end

local function pressPrompt(p)
	if fireproximityprompt then
		local ok = pcall(fireproximityprompt, p)
		if ok then return true end
	end
	local ok = pcall(function()
		p:InputHoldBegin()
		task.wait((p.HoldDuration or 0) + 0.1)
		p:InputHoldEnd()
	end)
	return ok
end

local msg = "dang quet..."
local function nearestOf(id)
	local root = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	local me = root and root.Position
	local best, bd, bpos
	for p, pid in pairs(prompts) do
		if pid == id and p.Parent and p.Enabled ~= false then
			local pos = promptPos(p)
			if pos then
				local d = me and (pos - me).Magnitude or 0
				if not bd or d < bd then best, bd, bpos = p, d, pos end
			end
		end
	end
	return best, bpos, bd
end

local function myPos()
	local char = lp.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (hum and root) then return nil end
	return (hum.SeatPart and hum.SeatPart.Position) or root.Position
end

local lastFusedAt = 0
local busy = false   -- dang chay phien Fused Warrior
-- Fused Warrior: luu cho cu -> toi -> bam -> xong thi ve cho cu; chua xong thi toi lai bam tiep
local function fusedSession(p0)
	if busy then return end
	busy = true
	local origin = myPos()
	local done = false
	local tries = 0
	while running and not done and tries < CFG.fusedTries do
		tries += 1
		local p, pos = nearestOf("fused")
		if not p then
			-- prompt bien mat: coi nhu da xong (hoac chua tai)
			done = tries > 1
			break
		end
		msg = string.format("Fused: lan %d/%d - dich chuyen + bam", tries, CFG.fusedTries)
		teleport(pos)
		task.wait(CFG.pressDelay)
		pressPrompt(p)
		-- cho xem xong chua: prompt het, bi tat, hoac khong con khop "Fused Warrior"
		local t0 = os.clock()
		while os.clock() - t0 < CFG.fusedWait do
			task.wait(0.1)
			if not p.Parent or p.Enabled == false or classify(p) ~= "fused" then done = true break end
		end
	end
	if origin then teleport(origin, true) end
	msg = done and "Fused: xong, da ve cho cu" or "Fused: het so lan thu, da ve cho cu"
	lastFusedAt = os.clock()
	busy = false
end

-- Time Machine / Zero Button: dich chuyen + bam; chua bam duoc (khong thay prompt, dich chuyen hut,
-- con xa prompt, hoac bam loi) thi dich chuyen lai thu tiep, toi da CFG.retries lan. Xong thi ve cho cu.
local function simpleSession(id)
	if busy then return end
	busy = true
	local origin = myPos()
	local ok = false
	local tries = 0
	local t0 = os.clock()
	while running and not ok and tries < CFG.retries and os.clock() - t0 < CFG.maxTime do
		tries += 1
		local p, pos = nearestOf(id)
		if p and teleport(pos) then
			task.wait(CFG.pressDelay)
			local me = myPos()
			local maxd = (p.MaxActivationDistance or 10) + 3
			local near = me and p.Parent and promptPos(p) and (promptPos(p) - me).Magnitude <= maxd + CFG.height
			if near and pressPrompt(p) then ok = true end
		end
		msg = string.format("%s: lan %d/%d %s", id, tries, CFG.retries, ok and "da bam" or "chua bam duoc")
		if not ok then task.wait(0.2) end
	end
	if origin then teleport(origin, true) end
	msg = ok and ("da bam " .. id .. ", da ve cho cu") or ("het so lan thu: " .. id .. ", da ve cho cu")
	busy = false
end

local lastAt = {}   -- prompt -> thoi diem dich chuyen

local function goTarget(id, force)
	local p, pos, dist = nearestOf(id)
	if not p then return false end
	if not force then
		if dist <= CFG.near then return false end
		if lastAt[p] and os.clock() - lastAt[p] < CFG.again then return false end
	end
	if busy then return false end
	if id == "fused" and CFG.press.fused then
		lastAt[p] = os.clock()
		task.spawn(fusedSession, p)
		return true
	end
	if CFG.press[id] then
		lastAt[p] = os.clock()
		task.spawn(simpleSession, id)
		return true
	end
	if teleport(pos) then
		lastAt[p] = os.clock()
		msg = "da toi: " .. id
		return true
	end
	return false
end

task.spawn(function()
	while running do
		task.wait(CFG.every)
		if CFG.auto then
			for _, t in ipairs(TARGETS) do
				if not running or not CFG.auto then break end
				if CFG.enabled[t.id] then pcall(goTarget, t.id, false) end
			end
		end
	end
end)

-- ===================== bang Mission Results =====================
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

local titles, nextLabels, replayLabels = {}, {}, {}
local function watchGui(o)
	if o:IsA("TextLabel") or o:IsA("TextButton") then
		local function chk()
			local t = string.lower(clean(o))
			titles[o] = (t == "mission results") or nil
			nextLabels[o] = (t == "next") or nil
			replayLabels[o] = (t:find("^replay") ~= nil) or nil
		end
		chk()
		on(o:GetPropertyChangedSignal("Text"), chk)
	end
end
task.spawn(function()
	local n = 0
	for _, d in ipairs(pg:GetDescendants()) do
		watchGui(d)
		n += 1
		if n % 400 == 0 then task.wait() end
		if not running then return end
	end
end)
on(pg.DescendantAdded, watchGui)
on(pg.DescendantRemoving, function(o) titles[o] = nil nextLabels[o] = nil replayLabels[o] = nil end)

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

local SIGNALS = { "Activated", "MouseButton1Click", "MouseButton1Down", "MouseButton1Up" }
local function clickButton(btn)
	local fired = false
	for _, sig in ipairs(SIGNALS) do
		if getconnections then
			local ok, list = pcall(getconnections, btn[sig])
			if ok and list then
				for _, c in ipairs(list) do
					pcall(function() c:Fire() end)
					fired = true
				end
			end
		end
		if not fired and firesignal then
			if pcall(firesignal, btn[sig]) then fired = true end
		end
	end
	return fired
end

local function findButtonIn(board, labels)
	local gui = board:FindFirstAncestorOfClass("ScreenGui")
	for lab in pairs(labels) do
		if lab.Parent and visible(lab) and (not gui or lab:IsDescendantOf(gui)) then
			local o = lab
			for _ = 1, 4 do
				if not o then break end
				if o:IsA("GuiButton") then return o end
				o = o.Parent
			end
			-- nut la Frame: tim GuiButton con
			local par = lab.Parent
			for _ = 1, 3 do
				if not par then break end
				local b = par:FindFirstChildWhichIsA("GuiButton", true)
				if b then return b end
				par = par.Parent
			end
			return lab
		end
	end
end

local function vimClick(obj)
	local ok, vim = pcall(function() return game:GetService("VirtualInputManager") end)
	if not ok or not vim then return end
	local p, sz = obj.AbsolutePosition, obj.AbsoluteSize
	local gx = p.X + sz.X / 2
	local gy = p.Y + sz.Y / 2 + 58 -- bu thanh tren cua Roblox
	pcall(function()
		vim:SendMouseButtonEvent(gx, gy, 0, true, game, 1)
		task.wait(0.05)
		vim:SendMouseButtonEvent(gx, gy, 0, false, game, 1)
	end)
end

local boardShown, boardSince, nextTries = false, 0, 0
local nextCounted = false
local lastResult = "-"
task.spawn(function()
	while running do
		task.wait(0.5)
		local lab = shownTitle()
		if lab and not boardShown then
			boardShown, boardSince, nextTries, nextCounted = true, os.clock(), 0, false
			count.total += 1
			task.wait(1)  -- cho chu Won/Lost hien
			local r = readResult(lab)
			if r == "won" then count.won += 1 elseif r == "lost" then count.lost += 1 end
			lastResult = r or "?"
			saveCount()
		elseif lab then
			-- bang van con: bam Next sau nextDelay, thu lai moi 1.5s toi da 8 lan
			if (CFG.autoNext or CFG.autoReplay) and os.clock() - boardSince >= CFG.nextDelay and nextTries < 8
				and os.clock() - boardSince >= CFG.nextDelay + nextTries * 1.5 then
				nextTries += 1
				-- uu tien Next, khong co Next thi moi bam Replay
				local btn, which
				if CFG.autoNext then btn, which = findButtonIn(lab, nextLabels), "Next" end
				if not btn and CFG.autoReplay then
					btn, which = findButtonIn(lab, replayLabels), "Replay"
				end
				if btn then
					local ok = clickButton(btn)
					if ok and which == "Next" and not nextCounted then
						nextCounted = true
						count.nexts += 1
						saveCount()
					end
					if not ok and CFG.vimFallback then vimClick(btn) end
					msg = "bam " .. which .. " (lan " .. nextTries .. ")"
				end
			end
		else
			boardShown = false
		end
	end
end)

-- ===================== anti afk =====================
local function afkPulse()
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new())
	end)
end
on(lp.Idled, function() if CFG.afk then afkPulse() end end)
task.spawn(function()
	local nextAt = os.clock() + CFG.afkMin * 60
	while running do
		task.wait(5)
		if CFG.afk and os.clock() >= nextAt then
			afkPulse()
			nextAt = os.clock() + CFG.afkMin * 60
		end
	end
end)

-- ===================== stop =====================
local function stop()
	running = false
	CFG.auto = false
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	conns = {}
	if Library and not Library.Unloaded then pcall(function() Library:Unload() end) end
end
genv.ClaudePromptTP = { stop = stop, cfg = CFG }

-- ===================== UI Obsidian =====================
local okLib, lib = pcall(function() return loadstring(game:HttpGet(OBSIDIAN))() end)
if not okLib or type(lib) ~= "table" then
	warn("[ClaudePromptTP] Khong tai duoc Obsidian UI: " .. tostring(lib) .. " - script van chay, khong co UI.")
	return
end
Library = lib
pcall(function() Library.ToggleKeybind = Enum.KeyCode.RightControl end)  -- Right Ctrl bat/tat UI

local Window = Library:CreateWindow({
	Title = "Claude Prompt TP",
	Footer = "Tu dich chuyen toi 3 prompt",
	Center = true,
	AutoShow = true,
	ShowMobileButtons = true,
	Size = UDim2.fromOffset(560, 420),
})
local tab = Window:AddTab("Chinh")

local g1 = tab:AddLeftGroupbox("Tu dich chuyen")
g1:AddToggle("pt_auto", { Text = "Tu dich chuyen", Default = CFG.auto, Callback = function(v) CFG.auto = v end })
for _, t in ipairs(TARGETS) do
	g1:AddToggle("pt_" .. t.id, {
		Text = t.label, Default = CFG.enabled[t.id],
		Callback = function(v) CFG.enabled[t.id] = v end,
	})
end
g1:AddSlider("pt_again", {
	Text = "Dich chuyen lai sau", Default = CFG.again, Min = 2, Max = 60, Rounding = 0, Suffix = "s",
	Callback = function(v) CFG.again = v end,
})

local g2 = tab:AddRightGroupbox("Dich chuyen ngay")
for _, t in ipairs(TARGETS) do
	g2:AddButton({ Text = t.label, Func = function()
		if not goTarget(t.id, true) then notify("Prompt TP", "Chua thay: " .. t.label) end
	end })
end
local statusLbl = g2:AddLabel("...", true)

local g4 = tab:AddLeftGroupbox("Tu bam sau khi toi")
for _, t in ipairs(TARGETS) do
	g4:AddToggle("pp_" .. t.id, {
		Text = t.label, Default = CFG.press[t.id],
		Callback = function(v) CFG.press[t.id] = v end,
	})
end
g4:AddSlider("pp_retries", {
	Text = "Time/Zero: so lan thu lai", Default = CFG.retries, Min = 1, Max = 50, Rounding = 0,
	Callback = function(v) CFG.retries = v end,
})
g4:AddSlider("pp_tries", {
	Text = "Fused: so lan thu toi da", Default = CFG.fusedTries, Min = 1, Max = 20, Rounding = 0,
	Callback = function(v) CFG.fusedTries = v end,
})
g4:AddLabel("Fused Warrior: Pay 10000 Yen - bam xong ve cho cu, chua xong thi thu lai. Tat neu khong muon tra tien", true)

local g5 = tab:AddLeftGroupbox("Mission Results")
g5:AddToggle("mr_next", { Text = "Tu bam Next", Default = CFG.autoNext, Callback = function(v) CFG.autoNext = v end })
g5:AddToggle("mr_replay", { Text = "Khong co Next thi bam Replay", Default = CFG.autoReplay, Callback = function(v) CFG.autoReplay = v end })
g5:AddSlider("mr_delay", {
	Text = "Cho truoc khi bam Next", Default = CFG.nextDelay, Min = 0, Max = 10, Rounding = 1, Suffix = "s",
	Callback = function(v) CFG.nextDelay = v end,
})
g5:AddToggle("mr_vim", {
	Text = "Dung chuot gia lap neu khong bam duoc", Default = CFG.vimFallback,
	Callback = function(v) CFG.vimFallback = v end,
})

local g6 = tab:AddRightGroupbox("Thong so")
local statLbl = g6:AddLabel("...", true)
g6:AddButton({ Text = "Reset dem", Func = function()
	count.total, count.won, count.lost, count.nexts = 0, 0, 0, 0
	saveCount()
end })

local g3 = tab:AddRightGroupbox("Anti-AFK")
g3:AddToggle("pt_afk", { Text = "Anti-AFK", Default = CFG.afk, Callback = function(v) CFG.afk = v end })

task.spawn(function()
	while running and not Library.Unloaded do
		local parts = {}
		for _, t in ipairs(TARGETS) do
			local p = nearestOf(t.id)
			table.insert(parts, (p and "[x] " or "[ ] ") .. t.label)
		end
		local up = os.time() - START
		pcall(function()
			statusLbl:SetText(table.concat(parts, "\n") .. "\n" .. msg)
			statLbl:SetText(string.format("Chay script: %02d:%02d:%02d\nTong bang: %d\nWON: %d   LOST: %d\nDa Next: %d lan\nLan cuoi: %s",
				up // 3600, up % 3600 // 60, up % 60, count.total, count.won, count.lost, count.nexts, lastResult))
		end)
		task.wait(1)
	end
end)

pcall(function() Library:OnUnload(function() running = false CFG.auto = false end) end)
