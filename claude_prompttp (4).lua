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
local function promptSession(id, maxTries)
	if busy then return end
	busy = true
	local origin = myPos()
	local done = false
	local tries = 0
	local t0 = os.clock()
	while running and not done and tries < maxTries and os.clock() - t0 < CFG.maxTime do
		tries += 1
		local p, pos = nearestOf(id)
		if not p then
			-- prompt bien mat: coi nhu da xong (hoac chua tai)
			done = tries > 1
			break
		end
		msg = string.format("%s: lan %d/%d - dich chuyen + bam", id, tries, maxTries)
		teleport(pos)
		task.wait(CFG.pressDelay)
		pressPrompt(p)
		-- cho xem xong chua: prompt het, bi tat, hoac khong con khop "Fused Warrior"
		local t0 = os.clock()
		while os.clock() - t0 < CFG.fusedWait do
			task.wait(0.1)
			if not p.Parent or p.Enabled == false or classify(p) ~= id then done = true break end
		end
	end
	if origin then teleport(origin, true) end
	msg = done and (id .. ": xong, da ve cho cu") or (id .. ": het so lan thu, da ve cho cu")
	lastFusedAt = os.clock()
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
	if CFG.press[id] then
		lastAt[p] = os.clock()
		task.spawn(promptSession, id, id == "fused" and CFG.fusedTries or CFG.retries)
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

-- ===================== webhook Mission Results =====================
-- URL webhook nhap trong UI va luu o may (claude_prompttp_wh.json). KHONG ghi cung trong script.
local WH = { url = "", on = false, tooltip = true }
local WHFILE, ITEMFILE = "claude_prompttp_wh.json", "claude_prompttp_items.json"
local ITEMS = {}   -- asset id anh -> ten mon (tu hoc)
pcall(function()
	if isfile and isfile(WHFILE) then
		local t = HttpService:JSONDecode(readfile(WHFILE))
		WH.url, WH.on = tostring(t.url or ""), t.on and true or false
		if t.tooltip ~= nil then WH.tooltip = t.tooltip and true or false end
	end
	if isfile and isfile(ITEMFILE) then ITEMS = HttpService:JSONDecode(readfile(ITEMFILE)) end
end)
local function saveWH() pcall(function() if writefile then writefile(WHFILE, HttpService:JSONEncode(WH)) end end) end
local function saveItems() pcall(function() if writefile then writefile(ITEMFILE, HttpService:JSONEncode(ITEMS)) end end) end

local whBusy = false
local whStatus = "chua gui"
local sendWebhook, dumpRewards

do
	local KEYS = {
		{ "total damage", "Total Damage" }, { "waves cleared", "Waves Cleared" }, { "units placed", "Units Placed" },
		{ "difficulty", "Difficulty" }, { "play time", "Play Time" }, { "act", "Act" },
	}
	local RESULT_WORDS = { won = "Won", win = "Won", victory = "Won", lost = "Lost", lose = "Lost", defeat = "Lost", defeated = "Lost", failed = "Lost" }
	local GENERIC = { frame = true, template = true, item = true, itemframe = true, reward = true, holder = true, button = true, icon = true, image = true, container = true, slot = true, card = true }
	local function isAmount(t) return t:match("^[xX]%s?%d[%d%.,]*[kKmMbB]?$") ~= nil end

	-- ---- HTTP ----
	local function httpRequest(opts)
		local fns = {}
		local function push(f) if type(f) == "function" then table.insert(fns, f) end end
		pcall(function() push(syn and syn.request) end)
		pcall(function() push(http and http.request) end)
		pcall(function() push(fluxus and fluxus.request) end)
		pcall(function() push(Fluxus and Fluxus.request) end)
		for _, n in ipairs({ "request", "http_request", "httprequest", "HttpRequest" }) do
			pcall(function() push((getgenv and getgenv()[n]) or _G[n]) end)
		end
		local lastErr
		for _, fn in ipairs(fns) do
			local ok, res = pcall(fn, opts)
			if ok and res then return true, res end
			lastErr = tostring(res)
		end
		local ok, res = pcall(function()
			return HttpService:RequestAsync({ Url = opts.Url, Method = opts.Method, Headers = opts.Headers, Body = opts.Body })
		end)
		if ok and res then return true, res end
		if #fns == 0 then return false, "executor khong co ham request" end
		return false, lastErr or tostring(res)
	end
	local function isDiscordUrl(u)
		u = string.lower(u or "")
		return u:find("discord.com/api/webhooks", 1, true) ~= nil or u:find("discordapp.com/api/webhooks", 1, true) ~= nil
			or u:find("discord.com/api/v%d+/webhooks") ~= nil
	end
	local function post(payload)
		local url = string.gsub(WH.url or "", "%s+", "")
		if url == "" then return false, "chua nhap URL webhook" end
		if not isDiscordUrl(url) then return false, "URL khong phai Discord webhook" end
		local body = HttpService:JSONEncode(payload)
		for attempt = 1, 2 do
			local ok, res = httpRequest({ Url = url, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = body })
			if not ok then return false, res end
			local code = res and (res.StatusCode or res.status_code)
			if code and code >= 200 and code < 300 then return true, code end
			if code == 429 and attempt == 1 then task.wait(2) else return false, "HTTP " .. tostring(code) end
		end
		return false, "429"
	end

	-- ---- tim khung bang ----
	local function rootOf(lab)
		local box = lab.Parent
		while box and box ~= pg do
			for _, d in ipairs(box:GetDescendants()) do
				if string.lower(clean(d)) == "total damage" then return box end
			end
			box = box.Parent
		end
		return lab.Parent
	end

	local function textsOf(root)
		local texts = {}
		for _, d in ipairs(root:GetDescendants()) do
			if (d:IsA("TextLabel") or d:IsA("TextButton")) and visible(d) then
				local t = clean(d)
				if t ~= "" then table.insert(texts, { o = d, t = t, l = string.lower(t) }) end
			end
		end
		return texts
	end

	local function scrapeFields(texts)
		local R = { fields = {}, stage = nil, result = nil }
		local used, keyset = {}, {}
		for _, k in ipairs(KEYS) do keyset[k[1]] = true end
		for _, k in ipairs(KEYS) do
			for _, e in ipairs(texts) do
				if (e.l == k[1] or e.l == k[1] .. ":") and not used[e.o] then
					used[e.o] = true
					local L = e.o
					local cy = L.AbsolutePosition.Y + L.AbsoluteSize.Y / 2
					local tol = math.max(L.AbsoluteSize.Y, 14) * 0.75
					local best, bx
					for _, v in ipairs(texts) do
						if not used[v.o] and not keyset[v.l] and not isAmount(v.t) then
							local vy = v.o.AbsolutePosition.Y + v.o.AbsoluteSize.Y / 2
							local dx = v.o.AbsolutePosition.X - (L.AbsolutePosition.X + L.AbsoluteSize.X * 0.3)
							if math.abs(vy - cy) <= tol and dx > 0 and (not bx or dx < bx) then best, bx = v, dx end
						end
					end
					if best then used[best.o] = true R.fields[k[1]] = best.t end
					break
				end
			end
		end
		for _, e in ipairs(texts) do
			if RESULT_WORDS[e.l] then R.result = RESULT_WORDS[e.l] used[e.o] = true break end
		end
		local skip = { ["mission results"] = true, ["rewards collected :"] = true, ["rewards collected"] = true, lobby = true, replay = true, next = true }
		local bestSize
		for _, e in ipairs(texts) do
			if not used[e.o] and not skip[e.l] and not isAmount(e.t) and not e.l:match("^votes") and not e.l:match("^you can") and #e.t > 2 then
				local sz = e.o.TextSize or 0
				if not bestSize or sz > bestSize then R.stage, bestSize = e.t, sz end
			end
		end
		return R
	end

	-- ---- ten phan thuong: nhieu cach, tu cach re den cach dat ----
	local function imageOf(card)
		local list = { card }
		for _, x in ipairs(card:GetDescendants()) do table.insert(list, x) end
		for _, x in ipairs(list) do
			if (x:IsA("ImageLabel") or x:IsA("ImageButton")) and x.Image ~= "" then return x.Image end
		end
	end

	-- 1) Instance: attribute, StringValue, ten khung, text khong phai so luong
	local function nameFromInstances(card)
		local scan = { card }
		for _, x in ipairs(card:GetDescendants()) do table.insert(scan, x) end
		for _, x in ipairs(scan) do
			local ok, attrs = pcall(function() return x:GetAttributes() end)
			if ok then
				for k, v in pairs(attrs) do
					if type(v) == "string" and v ~= "" and string.lower(k):find("name") then return v, "attribute" end
				end
			end
			if x:IsA("StringValue") and string.lower(x.Name):find("name") and x.Value ~= "" then return x.Value, "StringValue" end
		end
		for _, x in ipairs(scan) do
			local t = clean(x)
			if t ~= "" and not isAmount(t) and t:find("%a") then return t, "text" end
		end
		local n = card.Name
		if n ~= "" and not GENERIC[string.lower(n)] and not n:match("^%d+$") and not n:match("^%x+%-%x+") then return n, "ten khung" end
	end

	-- 2) tooltip: gia lap re chuot bang tin hieu (khong dung chuot that), doc chu moi hien ra
	local function snapshot()
		local set = {}
		for _, d in ipairs(pg:GetDescendants()) do
			if (d:IsA("TextLabel") or d:IsA("TextButton")) and visible(d) then set[d] = clean(d) end
		end
		return set
	end
	local function fireSig(obj, sig, ...)
		if getconnections then
			local ok, list = pcall(getconnections, obj[sig])
			if ok and list then
				for _, c in ipairs(list) do pcall(function(...) c:Fire(...) end, ...) end
				return #list > 0
			end
		end
		return false
	end
	local function nameFromTooltip(card, base, rootGui)
		if not getconnections then return nil end
		local targets = { card }
		for _, x in ipairs(card:GetDescendants()) do
			if x:IsA("GuiObject") and #targets < 6 then table.insert(targets, x) end
		end
		local got
		for _, o in ipairs(targets) do
			local cx = o.AbsolutePosition.X + o.AbsoluteSize.X / 2
			local cy = o.AbsolutePosition.Y + o.AbsoluteSize.Y / 2
			local f1 = fireSig(o, "MouseEnter", cx, cy)
			local f2 = fireSig(o, "MouseMoved", cx, cy)
			if f1 or f2 then
				task.wait(0.2)
				for d, old in pairs(snapshot()) do
					if base[d] == nil and old ~= "" and not isAmount(old) and old:find("%a") and not d:IsDescendantOf(card) then
						got = old
						break
					end
				end
				fireSig(o, "MouseLeave", cx, cy)
				if got then return got, "tooltip" end
			end
		end
	end

	local function readRewards(root, texts)
		local rewards, seen = {}, {}
		local base
		for _, e in ipairs(texts) do
			if isAmount(e.t) then
				local card = e.o.Parent
				if card and not seen[card] then
					seen[card] = true
					local img = imageOf(card)
					local name, how = nameFromInstances(card)
					if not name and img and ITEMS[img] then name, how = ITEMS[img], "da hoc" end
					if not name and WH.tooltip then
						base = base or snapshot()
						name, how = nameFromTooltip(card, base, root)
					end
					if name and img and ITEMS[img] ~= name then ITEMS[img] = name saveItems() end
					if not name then name = img and ("? " .. tostring(img):gsub("rbxassetid://", "id ")) or "? (khong ro)" end
					table.insert(rewards, { name = name, amount = e.t, how = how })
				end
			end
		end
		return rewards
	end

	local function boardOpen()
		for lab in pairs(titles) do
			if lab.Parent and visible(lab) then return lab end
		end
	end

	function sendWebhook(force, lab)
		if whBusy then return false, "dang gui" end
		if not force and not WH.on then return false, "webhook tat" end
		whBusy = true
		local ok, a, b = pcall(function()
			lab = lab or boardOpen()
			if not lab then
				return post({ username = "Claude Hub", content = "Test webhook OK - " .. lp.Name })
			end
			local root = rootOf(lab)
			local texts = textsOf(root)
			local R = scrapeFields(texts)
			R.rewards = readRewards(root, texts)
			local fields = {}
			local function add(n, v, inline)
				if v and v ~= "" then table.insert(fields, { name = n, value = tostring(v):sub(1, 1000), inline = inline ~= false }) end
			end
			add("Stage", R.stage, false)
			for _, k in ipairs(KEYS) do add(k[2], R.fields[k[1]], true) end
			local lines = {}
			for _, r in ipairs(R.rewards) do table.insert(lines, r.name .. " " .. r.amount) end
			add("Rewards", #lines > 0 and table.concat(lines, "\n") or "Khong doc duoc phan thuong", false)
			local up = os.time() - START
			add("Thong ke", string.format("Tong %d | Won %d | Lost %d | Next %d\nScript chay %02d:%02d:%02d",
				count.total, count.won, count.lost, count.nexts, up // 3600, up % 3600 // 60, up % 60), false)
			return post({ username = "Claude Hub", embeds = { {
				title = "Mission Results - " .. (R.result or "?"),
				color = (R.result == "Lost") and 15158332 or 5763719,
				fields = fields,
				footer = { text = lp.Name .. " | " .. os.date("%Y-%m-%d %H:%M:%S") },
			} } })
		end)
		whBusy = false
		if not ok then whStatus = "loi: " .. tostring(a) return false, a end
		whStatus = a and "da gui" or ("loi: " .. tostring(b))
		return a, b
	end

	-- in cau truc the phan thuong ra console (F9) de biet ten nam o dau
	function dumpRewards()
		local lab = boardOpen()
		if not lab then warn("[PromptTP] chua thay bang Mission Results") return end
		local root = rootOf(lab)
		local seen = {}
		for _, e in ipairs(textsOf(root)) do
			if isAmount(e.t) and e.o.Parent and not seen[e.o.Parent] then
				local card = e.o.Parent
				seen[card] = true
				print("[PromptTP] ===== " .. card:GetFullName() .. "  (" .. e.t .. ")")
				local scan = { card }
				for _, x in ipairs(card:GetDescendants()) do table.insert(scan, x) end
				for _, x in ipairs(scan) do
					local extra = ""
					if x:IsA("TextLabel") or x:IsA("TextButton") then extra = ' text="' .. clean(x) .. '"' end
					if x:IsA("ImageLabel") or x:IsA("ImageButton") then extra = " image=" .. tostring(x.Image) end
					local ok, attrs = pcall(function() return x:GetAttributes() end)
					if ok then for k, v in pairs(attrs) do extra = extra .. " @" .. k .. "=" .. tostring(v) end end
					print(string.format("[PromptTP]   %s %s%s", x.ClassName, x.Name, extra))
				end
			end
		end
	end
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
			if WH.on then task.spawn(sendWebhook, false, lab) end
		elseif lab then
			-- bang van con: bam Next sau nextDelay, thu lai moi 1.5s toi da 8 lan
			if (CFG.autoNext or CFG.autoReplay) and not whBusy and os.clock() - boardSince >= CFG.nextDelay and nextTries < 8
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

-- ===================== xoa hieu ung (giu map) =====================
-- Tat lua/aura/anh sang/suong/may/mua/bloom... Khong dung toi Part, mesh, texture cua map.
local FX = { on = false }
local fxOff = {}     -- instance -> gia tri cu (de khoi phuc)
local fxCount = 0
local fxGen = 0
local fxApply, fxRestore
do
	local LIGHTING = game:GetService("Lighting")
	local TOGGLE = {  -- class co thuoc tinh Enabled
		ParticleEmitter = true, Trail = true, Beam = true, Fire = true, Smoke = true, Sparkles = true,
		PointLight = true, SpotLight = true, SurfaceLight = true, Highlight = true,
		BloomEffect = true, BlurEffect = true, ColorCorrectionEffect = true, SunRaysEffect = true, DepthOfFieldEffect = true,
	}
	local function kill(o)
		if TOGGLE[o.ClassName] then
			local ok, cur = pcall(function() return o.Enabled end)
			if ok and cur ~= false then
				fxOff[o] = true
				pcall(function() o.Enabled = false end)
				fxCount += 1
			end
		elseif o:IsA("Explosion") then
			pcall(function() o.Visible = false end)
		elseif o:IsA("Atmosphere") then
			if not fxOff[o] then
				fxOff[o] = { o.Density, o.Haze, o.Glare }
				pcall(function() o.Density, o.Haze, o.Glare = 0, 0, 0 end)
				fxCount += 1
			end
		elseif o:IsA("Clouds") then
			if not fxOff[o] then
				fxOff[o] = { o.Enabled }
				pcall(function() o.Enabled = false end)
				fxCount += 1
			end
		end
	end
	local fogSaved
	function fxApply()
		fxGen += 1
		local my = fxGen
		-- suong / bong do
		if not fogSaved then fogSaved = { LIGHTING.FogEnd, LIGHTING.FogStart, LIGHTING.GlobalShadows } end
		pcall(function() LIGHTING.FogEnd, LIGHTING.FogStart, LIGHTING.GlobalShadows = 9e9, 9e9, false end)
		task.spawn(function()
			local n = 0
			local function sweep(root)
				for _, d in ipairs(root:GetDescendants()) do
					if fxGen ~= my or not FX.on or not running then return end
					kill(d)
					n += 1
					if n % 300 == 0 then task.wait() end   -- chia nho, khong giat
				end
			end
			sweep(LIGHTING)
			sweep(workspace)
		end)
	end
	function fxRestore()
		fxGen += 1
		for o, v in pairs(fxOff) do
			pcall(function()
				if o:IsA("Atmosphere") then o.Density, o.Haze, o.Glare = v[1], v[2], v[3]
				elseif o:IsA("Clouds") then o.Enabled = v[1]
				elseif TOGGLE[o.ClassName] then o.Enabled = true end
			end)
		end
		fxOff = {}
		fxCount = 0
		if fogSaved then
			pcall(function() LIGHTING.FogEnd, LIGHTING.FogStart, LIGHTING.GlobalShadows = fogSaved[1], fogSaved[2], fogSaved[3] end)
			fogSaved = nil
		end
	end
	-- vat moi sinh ra (skill, aura, mua...) cung bi tat ngay
	on(workspace.DescendantAdded, function(d) if FX.on then kill(d) end end)
	on(LIGHTING.DescendantAdded, function(d) if FX.on then kill(d) end end)
end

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

-- tab Hieu ung
local tabFx = Window:AddTab("Hieu ung")
local f1 = tabFx:AddLeftGroupbox("Xoa hieu ung")
f1:AddToggle("fx_on", {
	Text = "Xoa het hieu ung (giu map)", Default = FX.on,
	Callback = function(v)
		FX.on = v
		if v then fxApply() else fxRestore() end
	end,
})
f1:AddLabel("Tat: lua, aura, hat, trail, beam, anh sang, highlight, bloom/blur/sunrays, atmosphere, may, suong, bong do. Map (Part, mesh, texture) giu nguyen. Tat cong tac se khoi phuc.", true)
f1:AddButton({ Text = "Quet lai ngay", Func = function() if FX.on then fxApply() end end })
local fxLbl = f1:AddLabel("...", true)
task.spawn(function()
	while running and not Library.Unloaded do
		pcall(function() fxLbl:SetText("Da tat: " .. fxCount .. " hieu ung") end)
		task.wait(1)
	end
end)

-- tab Webhook
local tabWh = Window:AddTab("Webhook")
local w1 = tabWh:AddLeftGroupbox("Discord webhook")
w1:AddInput("wh_url", {
	Text = "URL webhook", Default = WH.url, Placeholder = "https://discord.com/api/webhooks/...",
	Callback = function(v) WH.url = tostring(v or "") saveWH() end,
})
w1:AddToggle("wh_on", { Text = "Tu gui khi bang hien", Default = WH.on, Callback = function(v) WH.on = v saveWH() end })
w1:AddToggle("wh_tip", {
	Text = "Doc ten mon bang tooltip (gia lap re chuot)", Default = WH.tooltip,
	Callback = function(v) WH.tooltip = v saveWH() end,
})
w1:AddButton({ Text = "Gui thu ngay", Func = function()
	task.spawn(function()
		local ok, err = sendWebhook(true)
		notify("Webhook", ok and "Da gui" or ("Loi: " .. tostring(err)))
	end)
end })
w1:AddLabel("URL chi luu tren may ban (claude_prompttp_wh.json). Neu lo URL thi tao lai webhook.", true)
local w2 = tabWh:AddRightGroupbox("Ten phan thuong")
w2:AddLabel("Thu tu doc ten: attribute/ten khung/chu -> ten da hoc theo anh -> tooltip. Mon chua biet hien '? id ...' va se tu hoc khi doc duoc ten.", true)
w2:AddButton({ Text = "In cau truc the ra console (F9)", Func = function() pcall(dumpRewards) end })
local whLbl = w2:AddLabel("...", true)
task.spawn(function()
	while running and not Library.Unloaded do
		pcall(function() whLbl:SetText("Trang thai: " .. whStatus) end)
		task.wait(1)
	end
end)

pcall(function() Library:OnUnload(function() running = false CFG.auto = false end) end)
