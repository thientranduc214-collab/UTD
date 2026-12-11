local instance = {}
getgenv().TD_INSTANCE = instance
if getgenv().TD_UNLOAD then pcall(getgenv().TD_UNLOAD) task.wait(0.3) end
if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local Http = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local lp = Players.LocalPlayer
local Net = RS:WaitForChild("GenericModules"):WaitForChild("Service"):WaitForChild("Network")

local G = getrenv()._G
while not (G.data and G.serverType and G.FireNetwork) do task.wait(0.5) G = getrenv()._G end
if getgenv().TD_INSTANCE ~= instance then return end
if getgenv().TD_UNLOAD then pcall(getgenv().TD_UNLOAD) task.wait(0.3) end

local alive = true
local connections = {}
local function bind(c) table.insert(connections, c) return c end

-- ========== Anti AFK (Roblox kick sau 20 phút không thao tác) ==========
local afk = { pulses = 0 }
do
	-- 1) tắt handler idle có sẵn (phải làm trước khi gắn handler của mình)
	if getconnections then
		pcall(function()
			for _, c in ipairs(getconnections(lp.Idled)) do
				if c.Disable then c:Disable() elseif c.Disconnect then c:Disconnect() end
			end
		end)
	end
	function afk.pulse()
		local a = pcall(function()
			local vu = game:GetService("VirtualUser")
			vu:CaptureController()
			vu:ClickButton2(Vector2.new())
		end)
		local b = pcall(function()
			local vim = game:GetService("VirtualInputManager")
			vim:SendKeyEvent(true, Enum.KeyCode.LeftControl, false, game)
			task.wait(0.05)
			vim:SendKeyEvent(false, Enum.KeyCode.LeftControl, false, game)
		end)
		if a or b then afk.pulses += 1 afk.last = os.clock() end
	end
	-- 2) phản ứng khi Roblox báo idle
	bind(lp.Idled:Connect(afk.pulse))
	-- 3) chủ động giả thao tác mỗi 60 giây, kể cả khi Idled không bắn
	task.spawn(function()
		while alive and getgenv().TD_INSTANCE == instance do
			afk.pulse()
			task.wait(120)
		end
	end)
end

local CFG_FILE = "td_macro_cfg_" .. lp.UserId .. ".json"
if not isfile(CFG_FILE) and isfile("td_macro_cfg.json") then pcall(writefile, CFG_FILE, readfile("td_macro_cfg.json")) end
local cfg = {
	enabled = true, autoStart = true, autoPlace = true,
	endAction = "replay",
	unknownMap = "auto",
	autoCards = true,
	autoDungeon = false,
	dungeonHardcore = true,
	dungeonStop = 20,
	autoAbility = true,
	autoFish = false,
	infTower = false,
	autoBounty = false,
	autoGolden = true,
	autoShenron = true,
	cardOrder = {},
	recNames = {},
	mode = "auto",
	firstUnitCost = 350,
	units = {},
	recordings = {},
	stats = { matches = 0, wins = 0 },
	webhook = "",
	webhookEnabled = false,
	uiFont = "Gotham",
	uiLang = "vi",
}
pcall(function() for k, v in pairs(Http:JSONDecode(readfile(CFG_FILE))) do cfg[k] = v end end)
cfg.mode = (cfg.mode == "recorded") and "recorded" or "auto"
if cfg.autoReplay == false and not cfg.endAction then cfg.endAction = "none" end
cfg.endAction = cfg.endAction or "replay"
cfg.unknownMap = cfg.unknownMap or "auto"
cfg.cardOrder = cfg.cardOrder or {}
cfg.cards = nil
cfg.recNames = cfg.recNames or {}
if cfg.autoCards == nil then cfg.autoCards = true end
if cfg.autoAbility == nil then cfg.autoAbility = true end
if cfg.autoPath == nil then cfg.autoPath = true end
cfg.stats.wins = cfg.stats.wins or 0
cfg.webhook = cfg.webhook or ""
if cfg.webhookEnabled == nil then cfg.webhookEnabled = false end
cfg.uiFont = cfg.uiFont or "Gotham"
cfg.uiLang = cfg.uiLang or "vi"
if cfg.autoReconnect == nil then cfg.autoReconnect = true end
if cfg.trackRewards == nil then cfg.trackRewards = true end
cfg.fpsBoost = cfg.fpsBoost == true
cfg.noRender = cfg.noRender == true
cfg.fpsCap = cfg.fpsCap or 0
cfg.rewardTotals = cfg.rewardTotals or {}
if cfg.autoHide == nil then cfg.autoHide = true end
cfg.recordKey = cfg.recordKey or "F8"
cfg.uiBold = cfg.uiBold == true
if G.serverType == "Lobby" then cfg.lobbyPlaceId = game.PlaceId pcall(writefile, CFG_FILE, Http:JSONEncode(cfg)) end
local function save() pcall(writefile, CFG_FILE, Http:JSONEncode(cfg)) end

local function fixIdentity() if setthreadidentity then pcall(setthreadidentity, 8) end end
local function gameCall(f)
	local ok, r = pcall(f)
	fixIdentity()
	if ok then return r end
end

local function press(signal, only)
	local ok, conns = pcall(function() return getconnections and getconnections(signal) end)
	if ok and type(conns) == "table" and #conns > 0 then
		for _, c in ipairs(conns) do
			local f = c.Function
			if not only or (f and only(f)) then
				gameCall(function() if f then f() else c:Fire() end end)
			end
		end
		return true
	end
	if firesignal then return gameCall(function() firesignal(signal) return true end) == true end
	return false
end

local function inMatch() return G.serverType == "Match" end
local function gameStarted() return gameCall(function() return G.root.roundStats.gameStarted end) end

local function isGameOver()
	return G.gameover == true and not gameCall(function() return G.root.matchStartActive end)
end
local function cash() return G.data.cash or 0 end
local function wave() return gameCall(function() return G.root.wave.index end) or 0 end
local function fire(name, ...)
	local args = { ... }
	local ok, e = pcall(function() G.FireNetwork(name, table.unpack(args)) end)
	fixIdentity()
	if not ok then warn("[ClaudeHUB] gửi " .. tostring(name) .. " lỗi:", e) end
end

-- ========== Map Rewards (đọc đúng item đang hiện trên màn hình) ==========
local rewardsPending = false -- true = đang chờ đọc quà, chưa vote
local runStart = nil -- lúc bấm auto start
local pendingReport = nil -- tin kết quả chờ tới lúc replay/next
local function flushReport(actionName)
	local report = pendingReport
	pendingReport = nil
	if report then
		task.spawn(function()
			local ok, e = pcall(report, actionName)
			if not ok then warn("[ClaudeHUB Webhook]", e) end
		end)
	end
end
local lastRewardSig = nil
local rewardTitle = nil

local function guiText(d)
	if not (d:IsA("TextLabel") or d:IsA("TextButton")) then return "" end
	local t = d.ContentText
	if t == nil or t == "" then t = d.Text or "" end
	t = t:gsub("<[^>]->", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
	return t
end

local function onScreen(o)
	while o do
		if o:IsA("GuiObject") and not o.Visible then return false end
		if o:IsA("LayerCollector") then return o.Enabled end
		o = o.Parent
	end
	return false
end

local function isAmount(t) return t:match("^[xX]%s?%d[%d%.,]*[kKmMbB]?$") ~= nil end

local lastFullScan = -10
local function isRewardTitle(d) return guiText(d):lower() == "map rewards" end

local function findRewardTitle(gui)
	if rewardTitle then
		if not (rewardTitle:IsDescendantOf(gui) and isRewardTitle(rewardTitle)) then rewardTitle = nil
		elseif onScreen(rewardTitle) then return rewardTitle end
	end
	-- quét toàn bộ tối đa 6 giây một lần, chia nhỏ để không khựng khung hình
	if os.clock() - lastFullScan < 15 then return nil end
	lastFullScan = os.clock()
	for i, d in ipairs(gui:GetDescendants()) do
		if i % 300 == 0 then task.wait() end
		if d:IsA("TextLabel") and isRewardTitle(d) then
			rewardTitle = d
			if onScreen(d) then return d end
		end
	end
end

-- bảng mới tạo thì bắt ngay, khỏi phải quét
task.spawn(function()
	local gui = lp:WaitForChild("PlayerGui")
	bind(gui.DescendantAdded:Connect(function(d)
		if inMatch() and G.gameover ~= true then return end -- đang đánh: bỏ qua số sát thương, v.v.
		if d:IsA("TextLabel") then
			task.delay(0.2, function() if isRewardTitle(d) then rewardTitle = d end end)
		end
	end))
end)

-- trả về { "Rubies x30", "Marine Hat x10" } hoặc nil nếu bảng không mở
local function readMapRewards()
	local ok, result = pcall(function()
		local gui = lp:FindFirstChildOfClass("PlayerGui")
		local title = gui and findRewardTitle(gui)
		if not title then return nil end

		-- khung gần tiêu đề nhất có chứa số lượng "xN"
		local box, amounts = title.Parent, {}
		while box and box ~= gui do
			for _, d in ipairs(box:GetDescendants()) do
				if isAmount(guiText(d)) and onScreen(d) then table.insert(amounts, d) end
			end
			if #amounts > 0 then break end
			box = box.Parent
		end

		local items, usedCards = {}, {}
		for _, amount in ipairs(amounts) do
			-- đi lên từ số lượng tới ô item có chứa tên
			local card, name = amount.Parent, nil
			while card and card ~= box do
				for _, d in ipairs(card:GetDescendants()) do
					local t = guiText(d)
					if t ~= "" and not isAmount(t) and t:find("%D") and onScreen(d) then name = t break end
				end
				if name then break end
				card = card.Parent
			end
			local key = name and card or amount.Parent
			if not usedCards[key] then
				usedCards[key] = true
				table.insert(items, (name or "(không rõ tên)") .. " " .. guiText(amount))
			end
		end
		return #items > 0 and items or nil
	end)
	fixIdentity()
	if ok then return result end
	warn("[ClaudeHUB Rewards]", result)
end

local function roundOverGui()
	local ok, r = pcall(function() return G.mainGui.MainFrames.RoundOver end)
	fixIdentity()
	if ok then return r end
end

-- nút Next / Replay thật trên màn hình hết trận (nằm sâu bao nhiêu cũng tìm được)
local function findEndButton(label)
	local roundOver = roundOverGui()
	if not roundOver then return end
	local ok, found = pcall(function()
		for _, d in ipairs(roundOver:GetDescendants()) do
			if guiText(d):lower() == label and onScreen(d) then
				local b = d
				while b and b ~= roundOver and not b:IsA("GuiButton") do b = b.Parent end
				return (b and b:IsA("GuiButton")) and b or d
			end
		end
	end)
	fixIdentity()
	if ok then return found end
end

-- "154 Enemies Defeated", "9,675 Exp", "lasted for 02:45" và khung REWARDS
local function readEndScreen()
	local info = {}
	local ok, e = pcall(function()
		local roundOver = roundOverGui()
		if not roundOver then return end
		local root = roundOver.Parent or roundOver
		local rewardsTitle
		for _, d in ipairs(root:GetDescendants()) do
			local t = guiText(d):lower()
			if t ~= "" and onScreen(d) then
				info.enemies = info.enemies or t:match("([%d%.,]+) enemies")
				info.exp = info.exp or t:match("^%+?([%d%.,]+) e?xp$")
				info.gameTime = info.gameTime or t:match("lasted for ([%d:]+)")
				if t == "rewards" then rewardsTitle = d end
			end
		end
		local box = rewardsTitle and rewardsTitle.Parent
		while box and box ~= root do
			local items = {}
			for _, d in ipairs(box:GetDescendants()) do
				local amount = guiText(d)
				if isAmount(amount) and onScreen(d) then
					local card, name = d.Parent, nil
					for _, x in ipairs(card:GetDescendants()) do
						local t = guiText(x)
						if t ~= "" and not isAmount(t) and t:find("%D") then name = t break end
					end
					table.insert(items, (name or card.Name) .. " " .. amount)
				end
			end
			if #items > 0 then info.items = items break end
			box = box.Parent
		end
	end)
	fixIdentity()
	if not ok then warn("[ClaudeHUB] đọc màn hình hết trận:", e) end
	return info
end

-- chờ bảng hiện ra và danh sách ngừng thay đổi (item hiện lần lượt)
local function waitMapRewards(timeout)
	local deadline = os.clock() + timeout
	local items, sig, same = nil, nil, 0
	while alive and os.clock() < deadline do
		local now = readMapRewards()
		if now then
			local nowSig = table.concat(now, "|")
			same = (nowSig == sig) and same + 1 or 0
			items, sig = now, nowSig
			if same >= 3 then break end
		end
		task.wait(0.35)
	end
	return items, sig
end

-- ========== Discord Webhook ==========
local matchStartedAt = nil
local lastPlayState = nil -- "playing" | "lobby" | "disconnected"
local lastWebhookAt = 0

local function httpRequest(opts)
	local candidates = {}
	if syn and syn.request then table.insert(candidates, syn.request) end
	if http and http.request then table.insert(candidates, http.request) end
	if http_request then table.insert(candidates, http_request) end
	if request then table.insert(candidates, request) end
	if fluxus and fluxus.request then table.insert(candidates, fluxus.request) end

	local variants = {
		opts,
		{ Url = opts.Url, Method = opts.Method, Headers = opts.Headers, Body = opts.Body },
		{ url = opts.Url, method = opts.Method, headers = opts.Headers, body = opts.Body },
		{ Url = opts.Url, Method = opts.Method, Headers = opts.Headers, Body = opts.Body, Cookies = {} },
	}

	local lastErr = "no http request function"
	for _, req in ipairs(candidates) do
		for _, v in ipairs(variants) do
			local ok, res = pcall(req, v)
			if ok and res then
				local code = res.StatusCode or res.Status or res.status_code or res.statusCode
				if code == nil or (tonumber(code) and tonumber(code) >= 200 and tonumber(code) < 300) then
					return true, res
				end
				lastErr = "HTTP " .. tostring(code) .. " " .. tostring(res.Body or res.body or "")
			elseif not ok then
				lastErr = tostring(res)
			end
		end
	end

	-- Fallback: HttpService (rarely works in exploits without allowlist)
	local ok2, err2 = pcall(function()
		Http:PostAsync(opts.Url, opts.Body, Enum.HttpContentType.ApplicationJson, false)
	end)
	if ok2 then return true, { StatusCode = 204 } end
	if err2 then lastErr = tostring(err2) end

	return false, lastErr
end

local function matchTitle()
	-- Chỉ dùng G + stats script (không gọi wave/mapKey — tránh nil khi load)
	local gm = "Lobby"
	pcall(function() gm = tostring(G.gamemode or G.serverType or "Lobby") end)
	local mapId = nil
	pcall(function()
		if G.root and G.root.matchData then mapId = G.root.matchData.mapId end
	end)
	local waveN = 0
	pcall(function()
		if G.root and G.root.wave then waveN = G.root.wave.index or 0 end
	end)
	local floorN = nil
	pcall(function()
		if G.root then floorN = G.root.currentFloor end
	end)
	local isDungeon = false
	pcall(function() isDungeon = G.isDungeon == true end)

	local stats = string.format("%dW/%d", (cfg.stats and cfg.stats.wins) or 0, (cfg.stats and cfg.stats.matches) or 0)

	if isDungeon then
		local floorText = floorN and (" · Tầng " .. tostring(floorN)) or ""
		return string.format("Dungeon%s · %s · %s", floorText, tostring(mapId or "?"), stats)
	end
	if gm == "InfiniteTower" then
		return string.format("Infinite Tower · Wave %s · %s", tostring(waveN), stats)
	end
	if gm == "Lobby" or gm == "lobby" then
		return string.format("Sảnh · %s", stats)
	end
	return string.format("%s · %s · %s", gm, tostring(mapId or "—"), stats)
end

local function sessionMinutes()
	return math.floor((os.clock() - startTimeRef) / 60)
end

-- startTimeRef set after UI startTime; temporary until then
startTimeRef = os.clock()

local function matchMinutes()
	if not matchStartedAt then return 0 end
	return math.max(0, math.floor((os.clock() - matchStartedAt) / 60))
end

local function isDiscordWebhook(url)
	url = string.lower(tostring(url or ""))
	return url:find("discord.com/api/webhooks") ~= nil
		or url:find("discordapp.com/api/webhooks") ~= nil
		or url:find("discord.com/api/v%d+/webhooks") ~= nil
end

local function sendWebhook(title, description, color, force)
	if not force and not cfg.webhookEnabled then
		return false, "webhook disabled"
	end
	local url = tostring(cfg.webhook or ""):gsub("%s+", "")
	if url == "" then return false, "empty webhook url" end
	if not isDiscordWebhook(url) then
		return false, "URL không phải Discord webhook"
	end
	if not force and os.clock() - lastWebhookAt < 1.0 then
		return false, "rate limit"
	end
	lastWebhookAt = os.clock()

	local payload = {
		username = "Claude HUB",
		embeds = {{
			title = tostring(title or "Claude HUB"),
			description = tostring(description or ""):sub(1, 3500),
			color = color or 3447003,
			footer = { text = string.format("%s · %s", lp.Name, os.date("%Y-%m-%d %H:%M:%S")) },
		}}
	}

	local body
	local okEnc, enc = pcall(function() return Http:JSONEncode(payload) end)
	if okEnc then body = enc else
		body = string.format(
			'{"username":"Claude HUB","embeds":[{"title":%q,"description":%q,"color":%d}]}',
			tostring(title), tostring(description):sub(1, 1000), color or 3447003
		)
	end

	local ok, res = httpRequest({
		Url = url,
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = body,
	})
	if ok then
		print("[ClaudeHUB Webhook] OK", title)
		return true, res
	end
	print("[ClaudeHUB Webhook] FAIL", title, res)
	return false, res
end

-- cộng dồn quà; trả về true nếu là bảng mới (tránh đếm hai lần)
local function noteRewards(items, sig)
	if not sig or sig == lastRewardSig then return false end
	lastRewardSig = sig
	if cfg.trackRewards then
		for _, item in ipairs(items) do
			local name, num, suffix = item:match("^(.-) [xX]%s?([%d%.,]+)([kKmMbB]?)$")
			if name then
				local mult = ({ k = 1e3, m = 1e6, b = 1e9 })[suffix:lower()] or 1
				local clean = num:gsub(",", "")
				cfg.rewardTotals[name] = (cfg.rewardTotals[name] or 0) + (tonumber(clean) or 0) * mult
			end
		end
		save()
	end
	return true
end

local function webhookMatchEnd(info)
	-- tối đa 3 giây: màn hình hết trận tự teleport sau khoảng 10 giây
	local t0, screenInfo, items = os.clock(), {}, nil
	repeat
		screenInfo = readEndScreen()
		items = readMapRewards() or items
		task.wait(0.4)
	until os.clock() - t0 > (info.dungeon and 0.7 or 3) or (items and screenInfo.enemies and os.clock() - t0 > 1.2)
	items = items or screenInfo.items
	if items then noteRewards(items, table.concat(items, "|")) end
	pendingReport = function(actionName)
		local seconds = info.started and math.floor(os.clock() - info.started)
		local duration = seconds and string.format("%d phút %02d giây", seconds // 60, seconds % 60) or "không rõ"
		task.wait(math.max(0, 1.05 - (os.clock() - lastWebhookAt))) -- tránh bị chặn rate limit
		local lines = {
			"**Trận:** " .. info.title,
			"**Kết quả:** " .. (info.won and "WIN" or "LOSE"),
			"**Thời gian trận:** " .. duration,
		}
		if screenInfo.gameTime then table.insert(lines, "**Thời gian game báo:** " .. screenInfo.gameTime) end
		if screenInfo.enemies then table.insert(lines, "**Enemies kill:** " .. screenInfo.enemies) end
		if screenInfo.exp then table.insert(lines, "**Exp:** " .. screenInfo.exp) end
		if info.dungeonToken then table.insert(lines, "**DungeonToken pool:** " .. tostring(info.dungeonToken)) end
		table.insert(lines, "**Session:** " .. tostring(math.floor((os.clock() - startTimeRef) / 60)) .. " phút")
		table.insert(lines, "**Thống kê:** " .. string.format("%dW / %d trận", cfg.stats.wins, cfg.stats.matches))
		table.insert(lines, "**Vote tiếp:** " .. tostring(actionName or "tự bấm"))
		table.insert(lines, "")
		table.insert(lines, "**🎁 Phần thưởng:**")
		table.insert(lines, items and ("• " .. table.concat(items, "\n• ")) or "Không đọc được.")
		sendWebhook(info.won and "✅ Match kết thúc — WIN" or "❌ Match kết thúc — LOSE", table.concat(lines, "\n"), info.won and 5763719 or 15158332)
	end
	rewardsPending = false
end

local function webhookState(state, extra)
	local desc = table.concat({
		"**Trạng thái:** " .. state,
		"**Trận/Map:** " .. (inMatch() and matchTitle() or "Lobby"),
		"**Wave:** " .. tostring(wave()),
		"**Session:** " .. tostring(math.floor((os.clock() - startTimeRef) / 60)) .. " phút",
		"**Thống kê:** " .. string.format("%dW / %d trận", cfg.stats.wins or 0, cfg.stats.matches or 0),
		extra and ("**Chi tiết:** " .. extra) or nil,
	}, "\n")
	local color = state == "playing" and 3447003 or (state == "disconnected" and 15158332 or 9807270)
	sendWebhook("UTD · " .. state:upper(), desc, color)
end

local function equipped() return gameCall(function() return G.data:GetEquippedTowers() end) or {} end

local function slotOf(id)
	for i, t in pairs(equipped()) do if t and t.id == id then return i end end
end
local function stepTower(s) return s.slot and equipped()[s.slot] end

local OLD_IDS = { ["6076429612:1234"] = 2 }
do
	local changed = false
	for _, steps in pairs(cfg.recordings) do
		for _, s in ipairs(steps) do
			if s.t == "place" and not s.slot and s.id then
				s.slot = OLD_IDS[s.id] or slotOf(s.id)
				changed = true
			end
		end
	end
	if changed then save() end
end

for _, old in ipairs({ "Dungeon_-212_-278_-328", "DungeonHardcore_-212_-278_-328" }) do
	if cfg.recordings[old] then
		cfg.recordings.DungeonMap1 = cfg.recordings.DungeonMap1 or cfg.recordings[old]
		cfg.recNames.DungeonMap1 = cfg.recNames.DungeonMap1 or cfg.recNames[old]
		cfg.recordings[old], cfg.recNames[old] = nil, nil
		save()
	end
end
local function costs(t) return gameCall(function() return t:GetCashCosts() end) or {} end
local function limitOf(t) return gameCall(function() return t:GetPlacementLimit() end) or 1 end
local function unitName(t) return tostring(gameCall(function() return t.Name end) or t.id) end
local function isDragon(t)
	return gameCall(function() return t.Class:Is(G.Tower.BaseDrago) end) or tostring(t.id):find("Shenron") ~= nil
end

local function unitCfg(t)
	local u = cfg.units[t.id]
	if not u then
		u = { on = not isDragon(t), cap = limitOf(t) }
		cfg.units[t.id] = u
	end
	return u
end

local entities, lastScan = nil, 0
local function findEntities()
	if entities then return entities end

	local models = workspace:FindFirstChild("EntityModels")
	local towers = models and models:FindFirstChild("Towers")
	if towers and #towers:GetChildren() == 0 then return {} end
	if os.clock() - lastScan < 1 then return nil end
	lastScan = os.clock()
	local seen = {}
	local function scan(f, depth)
		if type(f) ~= "function" or depth > 3 or seen[f] then return end
		seen[f] = true
		local ok, ups = pcall(debug.getupvalues, f)
		if not ok then return end
		for _, u in pairs(ups) do
			if entities then return end
			if type(u) == "table" then
				local _, v = next(u)
				if type(v) == "table" and rawget(v, "classId") ~= nil and rawget(v, "model") ~= nil then entities = u end
			elseif type(u) == "function" then
				scan(u, depth + 1)
			end
		end
	end
	local ctm = G.ClientTowerManager
	if ctm then
		scan(ctm.updateHotbarSlots, 0)
		scan(ctm.DeselectTower, 0)
	end
	fixIdentity()
	return entities
end

local function myTowers()
	local set = {}
	local ents = findEntities()
	if ents then
		for eid, e in pairs(ents) do
			if type(e) == "table" and e.ownerId == lp.UserId and typeof(e.model) == "Instance" and e.model.Parent then
				set[tostring(eid)] = e
			end
		end
	end
	return set
end

local MAX_PHANTOMS = 3
local function myPhantoms()
	local list = {}
	local folder = workspace:FindFirstChild("PhantomTowers")
	if folder then
		for _, m in ipairs(folder:GetChildren()) do
			if m:GetAttribute("OwnerId") == lp.UserId then table.insert(list, m) end
		end
	end
	return list
end

local function countPlaced(towerId)
	local n = 0
	for _, e in pairs(myTowers()) do if e.id == towerId then n += 1 end end
	for _, m in ipairs(myPhantoms()) do if m:GetAttribute("TowerId") == towerId then n += 1 end end
	return n
end

local function waitCountUp(towerId, before, timeout)
	local t0 = os.clock()
	repeat
		if countPlaced(towerId) > before then return true end
		task.wait(0.1)
	until os.clock() - t0 > timeout
	return false
end

local function waitNewTower(towerId, before, timeout)
	local t0 = os.clock()
	repeat
		for eid, e in pairs(myTowers()) do
			if not before[eid] and e.id == towerId then return eid end
		end
		task.wait(0.1)
	until os.clock() - t0 > timeout
end

local function occupied(pos)
	local function near(p) return ((p - pos) * Vector3.new(1, 0, 1)).Magnitude < 3.2 end
	local ents = findEntities()
	if ents then
		for _, e in pairs(ents) do
			if type(e) == "table" and typeof(e.placementPoint) == "CFrame" and typeof(e.model) == "Instance" and e.model.Parent
				and near(e.placementPoint.Position) then
				return true
			end
		end
	end
	local folder = workspace:FindFirstChild("PhantomTowers")
	if folder then
		for _, m in ipairs(folder:GetChildren()) do
			if m:IsA("Model") and near(m:GetPivot().Position) then return true end
		end
	end
	return false
end

local function canPlace(cost) return cash() >= cost or #myPhantoms() < MAX_PHANTOMS end

local rayParams = RaycastParams.new()
rayParams.CollisionGroup = "TowerPlacement"
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function floorAt(pos)
	rayParams.FilterDescendantsInstances = { workspace:FindFirstChild("EntityColliders"), workspace:FindFirstChild("EntityModels") }
	local hit = workspace:Raycast(pos + Vector3.new(0, 40, 0), Vector3.new(0, -120, 0), rayParams)
	if hit and hit.Instance.CollisionGroup == "Floor" then return hit.Position end
end

local function itStart()
	local folder = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("StartPositions")
	if not folder then return end
	for _, p in ipairs(folder:GetChildren()) do
		if p:FindFirstChild("StartTag") then return p end
	end
end

local function mapKey()

	if G.isDungeon then
		local i = gameCall(function() return G.Item.DungeonFloor[G.root.matchData.mapId].Index end)
		if i then return "DungeonMap" .. math.ceil(i / 10) end
	end
	if G.gamemode == "InfiniteTower" then
		local s = itStart()
		return "InfiniteTower_" .. (s and string.format("%d_%d", math.floor(s.Position.X), math.floor(s.Position.Z)) or "?")
	end
	local map = workspace:FindFirstChild("Map")
	local tag = map and (map:FindFirstChild("StartTag") or map:FindFirstChild("DefendTag"))
	if not (tag and tag:IsA("BasePart")) then return "none" end
	local p = tag.Position
	local key = string.format("%d_%d_%d", math.floor(p.X), math.floor(p.Y), math.floor(p.Z))
	return tag.Name == "StartTag" and key or (tostring(G.gamemode) .. "_" .. key)
end

local bad, noSpot = {}, {}
local cachedSpots, cachedKey
local function pathSpots()
	local map = workspace:FindFirstChild("Map")

	local folder = map and (map:FindFirstChild("Path") or map:FindFirstChild("PathParts"))
	if not folder then return {} end
	local parts = {}
	for _, p in ipairs(folder:GetChildren()) do
		if p:IsA("Model") then p = p.PrimaryPart or p:FindFirstChild("Primary") end
		if p and p:IsA("BasePart") then table.insert(parts, p) end
	end

	local key = mapKey() .. (parts[1] and tostring(parts[1].Position) or "")
	if cachedKey == key then return cachedSpots end

	local tag = G.gamemode == "InfiniteTower" and itStart() or map:FindFirstChild("StartTag")
	local base = map:FindFirstChild("DefendTag")
	if not tag and base and #parts > 0 then
		tag = parts[1]
		for _, p in ipairs(parts) do
			if (p.Position - base.Position).Magnitude > (tag.Position - base.Position).Magnitude then tag = p end
		end
	end
	if not tag then return {} end

	local ordered, from = {}, tag.Position
	while #parts > 0 do
		local bi, bd = 1, math.huge
		for i, p in ipairs(parts) do
			local d = (p.Position - from).Magnitude
			if d < bd then bi, bd = i, d end
		end
		table.insert(ordered, table.remove(parts, bi))
		from = ordered[#ordered].Position
	end

	local close, far, zig = {}, {}, 1
	for _, p in ipairs(ordered) do
		local cf, size = p.CFrame, p.Size
		local alongX = size.X >= size.Z
		local len = alongX and size.X or size.Z
		local half = (alongX and size.Z or size.X) / 2
		local axis = alongX and cf.RightVector or cf.LookVector
		local side = alongX and cf.LookVector or cf.RightVector
		local nearEnd = ((cf.Position + axis * len / 2) - tag.Position).Magnitude < ((cf.Position - axis * len / 2) - tag.Position).Magnitude
		local sign = nearEnd and 1 or -1
		for d = len / 2, -len / 2, -2 do
			table.insert(close, cf.Position + axis * d * sign + side * zig * (half + 2))
			zig = -zig
		end
		for d = len / 2, -len / 2, -4 do
			for _, s in ipairs({ 1, -1 }) do
				for _, off in ipairs({ half + 5, half + 8 }) do
					table.insert(far, cf.Position + axis * d * sign + side * s * off)
				end
			end
		end
	end
	local spots = table.move(far, 1, #far, #close + 1, close)
	cachedSpots, cachedKey = spots, key
	return spots
end

local status = "Starting"
local notify = function() end
local setOverlay = function() end -- gán trong phần giao diện

local function isBad(pos)
	for _, b in ipairs(bad) do if (b - pos).Magnitude < 2 then return true end end
	return false
end

local function tryPlace(t)
	for _, raw in ipairs(pathSpots()) do
		if not alive or not cfg.enabled then return false end
		local pos = floorAt(raw)
		if pos and not isBad(pos) and not occupied(pos) then
			local before = countPlaced(t.id)
			Net.PlayerPlaceTower:FireServer(t.id, pos, 0)
			if waitCountUp(t.id, before, 1) then return true end
			table.insert(bad, pos)
		end
	end
	return false
end

local function placementQueue()
	local first, rest = {}, {}
	for _, t in ipairs(equipped()) do
		if t and unitCfg(t).on and not isDragon(t) then
			if costs(t)[1] == cfg.firstUnitCost then table.insert(first, t) else table.insert(rest, t) end
		end
	end
	table.sort(rest, function(a, b) return (costs(a)[1] or 0) < (costs(b)[1] or 0) end)
	for _, t in ipairs(rest) do table.insert(first, t) end
	return first
end

local function placeTick()

	if not findEntities() then status = "Reading game towers…" return true end
	for _, t in ipairs(placementQueue()) do
		local cap = math.min(unitCfg(t).cap, limitOf(t))
		local placed = countPlaced(t.id)
		if placed < cap and not noSpot[t.id] then
			local cost = costs(t)[1] or math.huge
			if not canPlace(cost) then
				status = string.format("3 ghosts pending; next: %s (%d/%d)", unitName(t), placed, cap)
			else
				status = string.format("%s %s (%d/%d)", cash() >= cost and "Placing" or "Ghost of", unitName(t), placed + 1, cap)
				if not tryPlace(t) then noSpot[t.id] = true end
			end
			return true
		end
	end
	return false
end

local recording, recSteps, entToStep, recKey = false, {}, {}, nil

local inserting, onInsertPlace

local function saveRecording()
	if not recKey then return 0 end
	local clean, remap = {}, {}
	for i, s in ipairs(recSteps) do
		if not s.failed then
			local copy = table.clone(s)
			if copy.ref then copy.ref = remap[copy.ref] end
			if copy.t == "place" or copy.ref then
				table.insert(clean, copy)
				remap[i] = #clean
			end
		end
	end
	if #clean > 0 then
		cfg.recordings[recKey] = clean
		save()
	end
	return #clean
end

local function stopRecording()
	if not recording then return end
	recording = false
	local n = saveRecording()
	notify("Recording saved", n .. " steps for this map")
end

local function startRecording()
	recSteps, entToStep, recording, recKey = {}, {}, true, mapKey()
	notify("Recording", "Place your units; every step is saved")
end

local function recordCall(remote, args)
	fixIdentity()
	if remote == Net.PlayerPlaceTower then
		local id, pos, rot = args[1], args[2], args[3]
		if typeof(pos) ~= "Vector3" then return end
		local beforeCount, beforeTowers = countPlaced(id), myTowers()
		table.insert(recSteps, { t = "place", slot = slotOf(id), id = id, pos = { pos.X, pos.Y, pos.Z }, rot = rot or 0 })
		local idx = #recSteps
		if not waitCountUp(id, beforeCount, 2) then recSteps[idx].failed = true return end
		saveRecording()

		local eid = waitNewTower(id, beforeTowers, 300)
		if eid then entToStep[eid] = idx end
	elseif remote == Net.PlayerSellTower then
		local idx = entToStep[tostring(args[1])]
		if idx then
			table.insert(recSteps, { t = "sell", ref = idx })
			saveRecording()
		end
	end
end

local oldNamecall
oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
	if alive and not checkcaller() and getnamecallmethod() == "FireServer"
		and ((recording and (self == Net.PlayerPlaceTower or self == Net.PlayerSellTower)) or (inserting and self == Net.PlayerPlaceTower)) then
		local args = { ... }
		local isRec = recording
		task.spawn(function()
			local ok, e = pcall(isRec and recordCall or onInsertPlace, isRec and self or args, args)
			if not ok then getgenv().TD_LASTERR = "recording: " .. tostring(e) end
		end)
	end
	return oldNamecall(self, ...)
end)

local replay = { i = 1, ents = {}, tries = 0 }

local function replayTick()
	local steps = cfg.recordings[mapKey()]
	if not steps or #steps == 0 then status = "No recording for this map" return end
	local s = steps[replay.i]
	if not s then status = string.format("Recording finished (%d steps) ✔", #steps) return end
	local function nextStep() replay.i += 1 replay.tries = 0 end
	local function failed() replay.tries += 1 if replay.tries >= 3 then nextStep() end end
	local prefix = string.format("Step %d/%d: ", replay.i, #steps)

	if not findEntities() then status = "Reading game towers…" return end
	if s.t == "place" then
		if replay.ents[replay.i] and myTowers()[replay.ents[replay.i]] then nextStep() return end
		local t = stepTower(s)
		if not t then nextStep() return end
		local id = t.id
		local cost = costs(t)[1] or 0
		if not canPlace(cost) then status = prefix .. "3 ghosts pending, waiting" return end
		status = prefix .. "placing " .. unitName(t)
		local beforeCount, beforeTowers, i = countPlaced(id), myTowers(), replay.i
		local pos = Vector3.new(s.pos[1], s.pos[2], s.pos[3])
		if occupied(pos) then

			local free
			for r = 4, 12, 4 do
				for a = 0, 315, 45 do
					local p = floorAt(pos + Vector3.new(math.cos(math.rad(a)) * r, 0, math.sin(math.rad(a)) * r))
					if p and not isBad(p) and not occupied(p) then free = p break end
				end
				if free then break end
			end
			if not free then failed() return end
			pos = free
		end
		Net.PlayerPlaceTower:FireServer(id, pos, s.rot or 0)
		if waitCountUp(id, beforeCount, 1.5) then
			task.spawn(function()
				local eid = waitNewTower(id, beforeTowers, 300)
				if eid then replay.ents[i] = eid end
			end)
			nextStep()
		else
			failed()
		end
	elseif s.t == "sell" then
		local eid = replay.ents[s.ref]
		if eid and myTowers()[eid] then Net.PlayerSellTower:FireServer(eid) end
		nextStep()
	else
		nextStep()
	end
end

local CARD_WORST = { "UselessArtifacts", "UselessTraits", "ElementalShield", "ShieldHealth", "Shielded", "TowerDegrading" }
local CARD_DEFAULT_ORDER = {
	"BleedingImmunity", "PoisonImmunity", "BurningImmunity", "SlowImmunity", "TimestopImmunity",
	"NoRefunds", "NoSelling", "UselessFarms",
	"Healer", "Tank", "EnemySpawnCount", "Explosive",
	"Stealth", "EnemySpeed", "EnemyHealth", "DoubleBosses",
	"TowerRange", "TowerDamage", "DoubleTowerCosts", "SinglePlacement",
	table.unpack(CARD_WORST),
}
local CARD_TOKENS = { Immunity = 15, Gameplay = 10, Special = 10, Enemy = 7, Repeatable = 4 }

local function cardInfo(id)
	return gameCall(function()
		local d = G.Item.Challenges[id]
		return { title = d.title, category = d.category, text = d.subText }
	end) or { title = id, category = "?", text = "" }
end

local function cardOrder()
	local order, seen = {}, {}
	local source = #cfg.cardOrder > 0 and cfg.cardOrder or CARD_DEFAULT_ORDER
	for _, id in ipairs(source) do
		if not seen[id] and RS.Modules.Item.Challenges:FindFirstChild(id) then table.insert(order, id) seen[id] = true end
	end

	for _, c in ipairs(RS.Modules.Item.Challenges:GetChildren()) do
		if not seen[c.Name] then table.insert(order, math.max(1, #order - #CARD_WORST + 1), c.Name) seen[c.Name] = true end
	end
	return order
end

local function pickCard(set)
	local rank = {}
	for i, id in ipairs(cardOrder()) do rank[id] = i end
	local bestI
	for i, id in ipairs(set) do
		if not bestI or (rank[id] or 999) < (rank[set[bestI]] or 999) then bestI = i end
	end
	return bestI
end

local function onCardVote(set)
	fixIdentity()
	if not alive or not cfg.enabled or not cfg.autoCards or type(set) ~= "table" or #set == 0 then return end
	local i = pickCard(set)
	local info = cardInfo(set[i])
	setOverlay("card", true)
	task.wait(1.5)
	fire("PlayerVoteForChallenge", i)
	notify("Card picked", tostring(info.title))
	task.wait(1)
	setOverlay("card", false)
end

gameCall(function()
	G.OnNetworkEvent("ServerStartChallengeVote", function(set)
		task.spawn(onCardVote, set)
	end)
end)

local SHENRON_RANGE = 50

local function placeAt(t, spots)
	for _, pos in ipairs(spots) do
		if not occupied(pos) then
			local before = countPlaced(t.id)
			Net.PlayerPlaceTower:FireServer(t.id, pos, 0)
			if waitCountUp(t.id, before, 1.5) then return true end
		end
	end
	return false
end

local function validSpots()
	local out = {}
	for _, raw in ipairs(pathSpots()) do
		local pos = floorAt(raw)
		if pos and not isBad(pos) then table.insert(out, pos) end
	end
	return out
end

local function dragonTick()
	local golden, shenron
	for _, t in pairs(equipped()) do
		local name = t and tostring(gameCall(function() return t.Name end))
		if not t then
		elseif name == "GoldenDrago" then golden = t elseif tostring(t.id):find("Shenron") then shenron = t end
	end
	if cfg.autoShenron and shenron and countPlaced(shenron.id) == 0 and cash() >= (costs(shenron)[1] or 250000) then
		local mine = {}
		for _, e in pairs(myTowers()) do
			if typeof(e.placementPoint) == "CFrame" then table.insert(mine, e.placementPoint.Position) end
		end
		local spots, score = validSpots(), {}
		for _, pos in ipairs(spots) do
			local n = 0
			for _, p in ipairs(mine) do if ((p - pos) * Vector3.new(1, 0, 1)).Magnitude <= SHENRON_RANGE then n += 1 end end
			score[pos] = n
		end
		table.sort(spots, function(a, b) return score[a] > score[b] end)
		if placeAt(shenron, { spots[1], spots[2], spots[3], spots[4], spots[5] }) then
			notify("Shen Long", string.format("+200%% damage to %d towers", score[spots[1]] or 0))
		end
	end
end

local abilityTries, lastAbilityCheck = {}, 0
local function abilityTick()
	if not cfg.autoAbility or os.clock() - lastAbilityCheck < 2 then return end
	lastAbilityCheck = os.clock()
	for eid, e in pairs(myTowers()) do
		local tries = abilityTries[eid]
		if not tries or tries.level ~= e.level then
			tries = { n = 0, level = e.level }
			abilityTries[eid] = tries
		end
		if e.autoAbility == false and tries.n < 3 then
			tries.n += 1
			fire("PlayerToggleAutoAbility", e.entityId or tonumber(eid) or eid)
		end
	end
end

local function pathsOf(cls) return gameCall(function() return type(cls.UpgradePaths) == "table" and #cls.UpgradePaths > 0 and cls.UpgradePaths or nil end) end
local function classOf(classId) return classId and gameCall(function() return G.Item:FromId(classId) end) end

local function pathSubject(ents)
	for _, m in ipairs(myPhantoms()) do
		local cls = not m:GetAttribute("SelectedPath") and classOf(m:GetAttribute("ClassId"))
		if cls and pathsOf(cls) then return m:GetAttribute("ClassId"), cls end
	end
	for _, e in pairs(ents) do
		if type(e) == "table" and e.ownerId == lp.UserId and not e.SelectedPath then
			local cls = classOf(e.classId)
			if cls and pathsOf(cls) then return e.classId, cls end
		end
	end
end

local lastPathPress, lastPathNote = 0, nil
local function pathTick()
	if not cfg.autoPath then return end
	local sel = gameCall(function() return G.mainGui:FindFirstChild("UpgradePathSelection", true) end)
	if not (sel and sel.Visible) then lastPathNote = nil return end
	if os.clock() - lastPathPress < 1 then return end
	lastPathPress = os.clock()
	local ents = findEntities() or {}
	local classId, cls = pathSubject(ents)
	local paths = cls and pathsOf(cls)
	local name = cls and unitName(cls)
	local want = name and cfg["path_" .. name] or 1
	local function taken(i)
		if not (paths and paths[i] and paths[i].IsUnique) then return false end
		for _, o in pairs(ents) do
			if type(o) == "table" and o.classId == classId and o.SelectedPath == i then return true end
		end
		local folder = workspace:FindFirstChild("PhantomTowers")
		for _, o in ipairs(folder and folder:GetChildren() or {}) do
			if o:GetAttribute("ClassId") == classId and o:GetAttribute("SelectedPath") == i then return true end
		end
		return false
	end
	local pick = want
	if taken(want) then pick = want == 1 and 2 or 1 end
	local frame = sel:FindFirstChild("Frame")
	local b = frame and frame:FindFirstChild(tostring(pick))
	if b and b.Visible then
		press(b.Activated)
		local note = tostring(name) .. pick
		if note ~= lastPathNote then
			lastPathNote = note
			notify("Path", string.format("%s → Path %d%s", name or "Unit", pick, pick ~= want and " (Path " .. want .. " is unique and taken)" or ""))
		end
	end
end

local BOUNTY_NAMES = { "Easy", "Hard", "Extreme" }
local lastBountyTry = 0
local function selectedBounty() return gameCall(function() return G.data.selectedBounty end) or 0 end
local function bountyInfo(i) return gameCall(function() return G.data.bountiesFinished[tostring(i)] end) end
local function bountyActive() return cfg.autoBounty and selectedBounty() > 0 end

local function onBountyMap()
	local sel = selectedBounty()
	if sel == 0 then return false end
	return gameCall(function() return G.BountyManager:GetBounty(sel).mapId == G.data.selectedMapId end) == true
end

local function claimBounty()
	local sel = selectedBounty()
	local info = sel > 0 and bountyInfo(sel)
	if info and info.canClaim then
		fire("ClaimBountyQuestReward")
		notify("Bounty", BOUNTY_NAMES[sel] .. " reward claimed")
		task.wait(3)
		return true
	end
end

local function freeTeleporter()
	local folder = workspace.Lobby:FindFirstChild("ClassicPartyTeleporters")
	if not folder then return end
	for _, t in ipairs(folder:GetChildren()) do
		local players = 0
		gameCall(function()
			for uid in G.root.teleporters[t.Name].playerList:Pairs() do
				if tostring(uid) ~= tostring(lp.UserId) then players += 1 end
			end
		end)
		if t:GetAttribute("originalName") == "Teleporter" and players == 0 then return t:FindFirstChild("hitbox", true) end
	end
end

local function bountyLobbyTick()
	if claimBounty() then return end
	local sel = selectedBounty()
	if sel == 0 then
		for i = 3, 1, -1 do
			local info = bountyInfo(i)
			if info and not info.hasFinished then
				status = "Bounty: taking " .. BOUNTY_NAMES[i]
				fire("PlayerRequestSelectBounty", i)
				task.wait(3)
				return
			end
		end
		status = "Today's bounties done ✔"
		return
	end
	local b = gameCall(function() return G.BountyManager:GetBounty(sel) end)
	if not b then return end
	status = string.format("Bounty %s: %s (Hard, 30 waves)", BOUNTY_NAMES[sel], tostring(b.mapId))
	if os.clock() - lastBountyTry < 30 then return end
	lastBountyTry = os.clock()
	local hrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	local pad = freeTeleporter()
	if not (hrp and pad) then status = "Bounty: no free teleporter" return end
	hrp.CFrame = pad.CFrame + Vector3.new(0, 3, 0)
	task.wait(2)
	fire("PlayerSelectedStage", "Casual")
	task.wait(0.4)
	fire("PlayerSelectedMap", b.mapId)
	task.wait(0.4)
	fire("PlayerSelectedDifficulty", "HardDifficulty")
	task.wait(0.4)
	fire("PlayerSelectedWaveCount", 30)
	task.wait(0.6)

	if hrp.Parent then hrp.CFrame = pad.CFrame + Vector3.new(0, 3, 0) end
	fire("PlayerQuickstartTeleport")
	notify("Bounty " .. BOUNTY_NAMES[sel], tostring(b.mapId) .. " · Hard · 30 waves")
end

local function dragoAutoTick()
	if not cfg.autoGolden then return end
	local hotbar = gameCall(function() return G.mainGui.HUD.Toolbox.Hotbar end)
	for _, slot in ipairs(hotbar and hotbar:GetChildren() or {}) do
		local b = slot:FindFirstChild("Button") and slot.Button:FindFirstChild("ToggleAuto")
		local bg = b and b.Visible and b:FindFirstChild("Background")
		if bg and bg.BackgroundColor3.G < 0.5 then
			press(b.Activated, function(f) return tostring(debug.getinfo(f).source):find("ClientTowerManager") ~= nil end)
		end
	end
end

local function floorIndex(id) return id and gameCall(function() return G.Item.DungeonFloor[id].Index end) end
local function dungeonFloor()
	return floorIndex(gameCall(function() return G.root.matchData.mapId end)) or gameCall(function() return G.matchMap.Index end)
end
local lastDungeonTry, lastDungeonClaim = 0, 0
local function dungeonLobbyTick()
	if (gameCall(function() return G.data.level end) or 0) < 70 then status = "Dungeon: needs level 70" return end
	local sel = gameCall(function() return G.data.selectedFloorId end) or "Floor1"

	if (floorIndex(sel) or 1) > cfg.dungeonStop or gameCall(function() return G.data.hasClearedFloor40 end) then
		status = "Dungeon: claiming rewards → Floor 1"
		if os.clock() - lastDungeonClaim > 8 then
			lastDungeonClaim = os.clock()
			fire("PlayerClaimDungeonReward")
			notify("Dungeon", "Rewards claimed, run reset to Floor 1")
		end
		return
	end
	status = string.format("Dungeon: entering %s (reset after %d)", sel, cfg.dungeonStop)
	if os.clock() - lastDungeonTry < 30 then return end
	local hrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	local folder = workspace.Lobby:FindFirstChild("DungeonLobby") and workspace.Lobby.DungeonLobby:FindFirstChild("DungeonTeleporters")
	local pad
	for _, t in ipairs(folder and folder:GetChildren() or {}) do
		local c, st = t:FindFirstChild("DungeonCollider"), t:FindFirstChild("Status", true)
		if c and (not pad or (st and st.Text:match("^0/"))) then pad = c end
	end
	if not (hrp and pad) then status = "Dungeon: no teleporter found" return end
	lastDungeonTry = os.clock()
	local mode = cfg.dungeonHardcore and "DungeonHardcore" or "Dungeon"
	hrp.CFrame = CFrame.new(pad.Position + Vector3.new(0, 3, 0))
	task.wait(1)

	fire("PlayerSelectedMap", sel)
	task.wait(0.5)
	fire("PlayerSelectedGamemode", mode)
	task.wait(1)
	if gameCall(function() return G.data.selectedMapGamemode end) ~= mode then
		fire("PlayerSelectedGamemode", mode)
		task.wait(1)
	end
	status = "Dungeon: server mode " .. tostring(gameCall(function() return G.data.selectedMapGamemode end))
	if hrp.Parent then hrp.CFrame = CFrame.new(pad.Position + Vector3.new(0, 3, 0)) end
	fire("PlayerQuickstartTeleport")
	notify("Dungeon", "Entering " .. sel)
end

local lastSpeedTry = 0
local function speedTick()
	if os.clock() - lastSpeedTry < 5 then return end
	local want = gameCall(function() return G.Item.Gamepass.GameSpeed3x:IsOwnedBy(G.player) end) and 2 or 1.5
	if gameCall(function() return G.root.gameSpeedMultiplier end) ~= want then
		lastSpeedTry = os.clock()
		fire("ClientRequestGameSpeed", tostring(want))
	end
end

local ended = false
local lastFloor
local END_VOTES = { replay = "PlayerVoteReplay", next = "PlayerVoteNext", lobby = "PlayerVoteReturn" }
local END_NAMES = { replay = "Replay", next = "Next", none = "nothing", lobby = "return to lobby" }
local endVoteAt, endStart, gameoverVotes = 0, 0, nil
local endTries = 0

gameCall(function() G.OnNetworkEvent("GameoverVote", function(votes) gameoverVotes = votes end) end)
local function myEndVote()
	if type(gameoverVotes) ~= "table" then return false end
	for _, voters in pairs(gameoverVotes) do
		if type(voters) == "table" then
			for k, v in pairs(voters) do
				if v == lp or k == lp or v == lp.UserId or k == lp.UserId or tostring(v) == tostring(lp.UserId) or tostring(k) == tostring(lp.UserId) then return true end
			end
		end
	end
	return false
end

local function replaysExhausted()
	return gameCall(function()
		if G.gamemode == "InfiniteTower" or G.isDungeon or G.Item.Gamemode.Classic:HasUnlimitedReplays() then return false end
		return (G.root.serverData.replayTimes or 0) >= 4
	end) == true
end

local function step()
	if not cfg.enabled then status = "Tạm dừng" return end
	if not inMatch() then
		flushReport()
		setOverlay("end", false)
		runStart = nil
		if lastPlayState == "playing" then
			lastPlayState = "lobby"
			matchStartedAt = nil
			webhookState("lobby", "Left match / in lobby")
		elseif lastPlayState ~= "lobby" then
			lastPlayState = "lobby"
		end
		if cfg.autoBounty then bountyLobbyTick()
		elseif claimBounty() then return
		elseif cfg.autoDungeon then dungeonLobbyTick()
		else status = "Trong sảnh: hãy vào trận" end
		return
	end
	if G.gamemode == "InfiniteTower" and not cfg.infTower then status = "Infinite Tower: enable it in Main" return end
	if G.gamemode ~= "Battlemode" then speedTick() end
	dragoAutoTick()

	local floor = gameCall(function() return G.root.currentFloor end)
	if floor ~= lastFloor then
		if lastFloor then
			bad, noSpot, abilityTries = {}, {}, {}
			replay = { i = 1, ents = {}, tries = 0 }
		end
		lastFloor = floor
	end

	if recording and mapKey() ~= recKey then stopRecording() end
	if pendingReport and not isGameOver() then flushReport() end
	if isGameOver() then
		stopRecording()

		local action = (bountyActive() or onBountyMap()) and "lobby" or cfg.endAction

		if cfg.autoDungeon and G.isDungeon then
			local won = gameCall(function() return G.root.roundStats.health > 0 end)
			action = (won and (dungeonFloor() or 0) < cfg.dungeonStop) and "replay" or "lobby"
		end

		setOverlay("end", true)
		local roundOver = roundOverGui()
		local hold = false
		if action == "next" and roundOver and roundOver.Visible and not findEndButton("next") then
			-- chờ nút Next hiện ra tối đa 4 giây rồi mới đổi sang Replay
			if not ended or os.clock() - endStart < 4 then hold = true else action = "replay" end
		end
		if action == "replay" and replaysExhausted() then action = "lobby" end
		if not ended then
			ended, endVoteAt, endStart, gameoverVotes = true, os.clock() + 1, os.clock(), nil
			endTries = 0
			cfg.stats.matches += 1
			if gameCall(function() return G.root.roundStats.health > 0 end) then cfg.stats.wins += 1 end
			save()
			local info = {
				won = gameCall(function() return G.root.roundStats.health > 0 end) == true,
				title = matchTitle(),
				started = runStart,
				dungeon = G.isDungeon == true,
			}
			if info.dungeon then info.dungeonToken = gameCall(function() return G.data.dungeonRewardPool.DungeonToken end) end
			runStart, matchStartedAt = nil, nil
			if cfg.trackRewards or (cfg.webhookEnabled and cfg.webhook ~= "") then
				rewardsPending = true
				task.spawn(function()
					local ok, e = pcall(webhookMatchEnd, info)
					rewardsPending = false
					if not ok then warn("[ClaudeHUB Webhook]", e) end
				end)
			end
		end

		if END_VOTES[action] and not hold and not rewardsPending and os.clock() >= endVoteAt and not myEndVote()
			and (roundOver == nil or roundOver.Visible or os.clock() - endStart > 10) then
			if pendingReport then
				flushReport(END_NAMES[action]) -- gửi trước khi bấm để không mất tin khi chuyển map
				if not (cfg.autoDungeon and G.isDungeon) then task.wait(0.8) end
			end
			endTries += 1
			local dungeonUp = cfg.autoDungeon and G.isDungeon and action == "replay"
			-- dự phòng: Replay chưa ăn mà màn hình chỉ có nút Next thì dùng Next
			local vote = (dungeonUp and endTries > 1 and findEndButton("next")) and "next" or action
			fire(END_VOTES[vote])
			-- lệnh chưa ăn thì bấm luôn nút thật trên màn hình
			if endTries > 1 then
				local b = findEndButton(vote)
				if b and b:IsA("GuiButton") then press(b.Activated) end
			end
			notify("Match over", dungeonUp and "Sang tầng tiếp theo" or ("Voted: " .. END_NAMES[vote]))
			endVoteAt = os.clock() + 5
		end
		-- không bấm tự động (Nothing / bạn tự bấm) thì vẫn gửi
		if not rewardsPending and (not END_VOTES[action] or myEndVote() or os.clock() - endStart > 8) then flushReport(END_NAMES[action]) end
		status = "Match over → " .. END_NAMES[action]
		return
	end
	setOverlay("end", false)
	if ended then

		ended = false
		bad, noSpot, abilityTries = {}, {}, {}
		replay = { i = 1, ents = {}, tries = 0 }
	end

	local recordUnknown = cfg.unknownMap == "record" and not bountyActive()
	if cfg.mode == "recorded" and recordUnknown and not recording and not cfg.recordings[mapKey()]
		and (not gameStarted() or wave() <= 1) then
		startRecording()
	end
	if not gameStarted() then
		status = recording and string.format("⏺ Recording (before start)… %d steps", #recSteps) or "Waiting for start"
		matchStartedAt = matchStartedAt -- keep if already set
		if cfg.autoStart then runStart = runStart or os.clock() fire("PlayerVoteToStartMatch", gameCall(function() return G.root.matchStartVoteId end)) task.wait(2) end
		return
	end
	runStart = runStart or os.clock()
	if not matchStartedAt then
		matchStartedAt = os.clock()
		if lastPlayState ~= "playing" then
			lastPlayState = "playing"
			webhookState("playing", "Match started")
		end
	end
	abilityTick()
	pathTick()
	if recording then
		status = string.format("⏺ Recording… %d steps", #recSteps)
	elseif cfg.mode == "recorded" and cfg.recordings[mapKey()] then
		local rec = cfg.recordings[mapKey()]
		replayTick()
		if replay.i > #rec then dragonTick() end
	elseif cfg.mode == "recorded" and recordUnknown then
		status = "Map not recorded: will record next match"
	elseif not (cfg.autoPlace and placeTick()) then
		status = "Everything placed ✔"
		dragonTick()
	end
end

local queue = queue_on_teleport or (syn and syn.queue_on_teleport)

if queue and not getgenv().TD_QUEUED then
	getgenv().TD_QUEUED = true

	pcall(queue, 'getgenv().ClaudeHubShown = true if isfile("td_macro.lua") then loadstring(readfile("td_macro.lua"))() else loadstring(game:HttpGet("https://raw.githubusercontent.com/thientranduc214-collab/utd/main/td_macro.lua"))() end')
end

-- Luau chỉ cho 200 biến local mỗi hàm, nên phần giao diện nằm trong hàm riêng
local function startUI()
local C = {
	panel = Color3.fromRGB(6, 10, 20), bg = Color3.fromRGB(19, 29, 54), side = Color3.fromRGB(10, 16, 32), card = Color3.fromRGB(13, 21, 40),
	hover = Color3.fromRGB(30, 45, 80), line = Color3.fromRGB(42, 58, 96),
	text = Color3.fromRGB(238, 244, 255), sub = Color3.fromRGB(139, 157, 189), mute = Color3.fromRGB(100, 115, 145),
	accent = Color3.fromRGB(47, 123, 255), accent2 = Color3.fromRGB(79, 209, 255),
	on = Color3.fromRGB(74, 222, 128), off = Color3.fromRGB(8, 13, 26), red = Color3.fromRGB(239, 68, 90), gold = Color3.fromRGB(245, 190, 80),
}
local FONT_OPTIONS = {
	Gotham = { Enum.Font.Gotham, Enum.Font.GothamBold, Enum.Font.GothamBlack },
	SourceSans = { Enum.Font.SourceSans, Enum.Font.SourceSansBold, Enum.Font.SourceSansBold },
	SourceSansPro = { Enum.Font.SourceSans, Enum.Font.SourceSansBold, Enum.Font.SourceSansBold },
	Ubuntu = { Enum.Font.Ubuntu, Enum.Font.Ubuntu, Enum.Font.Ubuntu },
	Arial = { Enum.Font.Arial, Enum.Font.ArialBold, Enum.Font.ArialBold },
	Roboto = { Enum.Font.Gotham, Enum.Font.GothamBold, Enum.Font.GothamBlack }, -- fallback
	FredokaOne = { Enum.Font.FredokaOne, Enum.Font.FredokaOne, Enum.Font.FredokaOne },
	BuilderSans = { Enum.Font.BuilderSans, Enum.Font.BuilderSansBold, Enum.Font.BuilderSansExtraBold },
}
local function resolveFonts(name)
	local t = FONT_OPTIONS[name] or FONT_OPTIONS.Gotham
	return t[1], t[2], t[3]
end
local FONT, BOLD, BLACK = resolveFonts(cfg.uiFont or "Gotham")

local function applyFont(o)
	if not (o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox")) then return end
	-- nhớ độ đậm ban đầu để tắt "Chữ đậm" thì trở lại như cũ
	local heavy = o:GetAttribute("Heavy")
	if heavy == nil then
		local ok, value = pcall(function() return o.FontFace.Weight.Value end)
		heavy = ok and value >= 600
		o:SetAttribute("Heavy", heavy)
	end
	o.Font = (cfg.uiBold or heavy) and BOLD or FONT
end

local function applyFontsTo(root)
	if not root then return end
	for _, o in ipairs(root:GetDescendants()) do applyFont(o) end
end

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end
local function round(o, r) new("UICorner", { CornerRadius = UDim.new(0, r or 6) }, o) end
local gradients = setmetatable({}, { __mode = "k" })
local function outline(o, color)
	local stroke = new("UIStroke", { Color = color or Color3.new(1, 1, 1), Transparency = color and 0 or 0.45, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
	if not color then
		gradients[new("UIGradient", { Rotation = 20, Color = ColorSequence.new(C.accent, C.accent2) }, stroke)] = true
	end
	return stroke
end
local function list(o, gap) return new("UIListLayout", { Padding = UDim.new(0, gap or 6), SortOrder = Enum.SortOrder.LayoutOrder }, o) end
local function tween(o, p, t) TweenService:Create(o, TweenInfo.new(t or 0.16, Enum.EasingStyle.Quad), p):Play() end
local function text(parent, props)
	local base = { BackgroundTransparency = 1, TextColor3 = C.text, Font = FONT, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center }
	for k, v in pairs(props) do base[k] = v end
	return new("TextLabel", base, parent)
end
local function hoverable(btn, normal)
	bind(btn.MouseEnter:Connect(function() tween(btn, { BackgroundColor3 = C.hover }) end))
	bind(btn.MouseLeave:Connect(function() tween(btn, { BackgroundColor3 = normal }) end))
end

local guiParent = (gethui and gethui()) or game:GetService("CoreGui")
for _, o in ipairs(guiParent:GetChildren()) do if o.Name == "TDMacro" then o:Destroy() end end
local uiSource = isfile("claude_ui.lua") and readfile("claude_ui.lua")
if not (uiSource and uiSource:find("controlsSection", 1, true)) then
	uiSource = game:HttpGet("https://raw.githubusercontent.com/thientranduc214-collab/utd/main/claude_ui.lua")
end
local Library = loadstring(uiSource)()
local window = Library:window({ name = "Claude HUB", badge = "C", discord = false })
do
	local reasons, hidByUs = {}, false
	setOverlay = function(why, busy)
		reasons[why] = busy or nil
		local main = window.screen and window.screen:FindFirstChild("Window")
		if not main then return end
		if next(reasons) then
			if cfg.autoHide and not hidByUs and main.Visible then
				hidByUs = true
				window.toggle_menu(false)
			end
		elseif hidByUs then
			hidByUs = false
			window.toggle_menu(true)
		end
	end
end
Library.on_theme(function()
	C.accent, C.accent2 = Library.Theme.Accent, Library.Theme.Accent2
	for g in pairs(gradients) do g.Color = ColorSequence.new(C.accent, C.accent2) end
end)
local screen = guiParent:FindFirstChild("MonolithUI")

local function addTab(name, _, order)
	local icons = { Main = "lucide:home", Units = "lucide:users", Recording = "lucide:circle-dot", Cards = "lucide:layers", Dungeon = "lucide:swords", Settings = "lucide:settings" }
	return { tab = window:Tab({ name = name, icon = icons[name] or "lucide:folder", wide = true }), wrappers = {} }
end
local function clearPage(page)
	for _, w in ipairs(page.wrappers) do w:Destroy() end
	table.clear(page.wrappers)
end

local function section(page, title, order)
	local card = page.tab:Section({ name = title or "Status", side = "left" }).elements
	card.LayoutOrder = order or 0
	table.insert(page.wrappers, card)
	return card
end

local function hint(parent, str)
	return text(parent, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = str, TextSize = 11, TextColor3 = C.sub, TextWrapped = true })
end

local function toggle(parent, title, desc, key, onChange)
	local row = new("TextButton", { Size = UDim2.new(1, 0, 0, desc and 44 or 32), BackgroundColor3 = C.bg, Text = "", AutoButtonColor = false }, parent)
	round(row, 6) outline(row) hoverable(row, C.bg)
	text(row, { Size = UDim2.new(1, -52, 0, 16), Position = UDim2.fromOffset(10, desc and 6 or 8), Text = title, TextSize = 13 })
	if desc then text(row, { Size = UDim2.new(1, -52, 0, 14), Position = UDim2.fromOffset(10, 23), Text = desc, TextSize = 11, TextColor3 = C.sub, TextTruncate = Enum.TextTruncate.AtEnd }) end
	local box = new("Frame", { Size = UDim2.fromOffset(16, 16), Position = UDim2.new(1, -26, 0.5, -8), BackgroundColor3 = C.off }, row)
	round(box, 4) outline(box)
	local function render() tween(box, { BackgroundColor3 = cfg[key] and C.accent or C.off }) end
	bind(row.Activated:Connect(function() cfg[key] = not cfg[key] save() render() if onChange then onChange() end end))
	render()
end

local function segmented(parent, title, desc, key, options, onChange)
	local holder = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, parent)
	list(holder, 6)
	text(holder, { Size = UDim2.new(1, 0, 0, 16), Text = title, TextSize = 13 })
	if desc then hint(holder, desc) end
	local bar = new("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C.bg }, holder)
	round(bar, 6) outline(bar)
	local btns = {}
	local function render()
		for k, b in pairs(btns) do
			local active = cfg[key] == k
			tween(b, { BackgroundTransparency = active and 0 or 1, TextColor3 = active and C.panel or C.sub })
		end
	end
	for i, opt in ipairs(options) do
		local b = new("TextButton", { Size = UDim2.new(1 / #options, -4, 1, -4), Position = UDim2.new((i - 1) / #options, 2, 0, 2), Text = opt[2], Font = BOLD, TextSize = 12, BackgroundColor3 = C.accent, BackgroundTransparency = 1, TextColor3 = C.sub, AutoButtonColor = false }, bar)
		round(b, 5)
		btns[opt[1]] = b
		bind(b.Activated:Connect(function() cfg[key] = opt[1] save() render() if onChange then onChange() end end))
	end
	render()
end

local function button(parent, label, style, cb)
	local colors = { primary = C.accent, danger = C.red, normal = C.bg }
	local color = colors[style or "normal"]
	local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = color, Text = label, Font = BOLD, TextSize = 13, TextColor3 = Color3.new(1, 1, 1), AutoButtonColor = false }, parent)
	round(b, 6) outline(b)
	bind(b.MouseEnter:Connect(function() tween(b, { BackgroundColor3 = color:Lerp(Color3.new(1, 1, 1), 0.1) }) end))
	bind(b.MouseLeave:Connect(function() tween(b, { BackgroundColor3 = color }) end))
	bind(b.Activated:Connect(cb))
	return b, function(newColor)
		if newColor ~= color then color = newColor b.BackgroundColor3 = newColor end
	end
end

local function infoRow(parent, label)
	local row = new("Frame", { Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, parent)
	text(row, { Size = UDim2.new(0.5, 0, 1, 0), Text = label, TextSize = 12, TextColor3 = C.sub })
	return text(row, { Size = UDim2.new(0.5, 0, 1, 0), Position = UDim2.fromScale(0.5, 0), Text = "—", Font = BOLD, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right })
end

notify = function(title, body)
	Library:create_notification({ name = (body and body ~= "") and (title .. " - " .. body) or title, duration = 3.5 })
end

local panel = addTab("Main", "◉", 1)
local statusDot, statusLabel, subtitle
do
	local card = section(panel, nil, 1)
	subtitle = text(card, { Size = UDim2.new(1, 0, 0, 14), Text = "", TextSize = 11, TextColor3 = C.mute })
	local line = new("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = C.bg }, card)
	round(line, 6) outline(line)
	statusDot = new("Frame", { Size = UDim2.fromOffset(8, 8), Position = UDim2.fromOffset(12, 13), BackgroundColor3 = C.on }, line)
	round(statusDot, 4)
	statusLabel = text(line, { Size = UDim2.new(1, -38, 1, 0), Position = UDim2.fromOffset(28, 0), Text = "", Font = BOLD, TextTruncate = Enum.TextTruncate.AtEnd })
end
local tiles = {}
do
	local grid = new("Frame", { Size = UDim2.new(1, 0, 0, 58), BackgroundTransparency = 1 }, section(panel, "Match", 2))
	new("UIGridLayout", { CellSize = UDim2.new(0.25, -6, 1, 0), CellPadding = UDim2.fromOffset(8, 0), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	for i, def in ipairs({ { "wave", "WAVE", C.text }, { "cash", "CASH", C.on }, { "towers", "TOWERS", C.accent2 }, { "wins", "WINS", C.gold } }) do
		local tile = new("Frame", { BackgroundColor3 = C.card, LayoutOrder = i }, grid)
		round(tile, 10) outline(tile)
		text(tile, { Size = UDim2.new(1, -16, 0, 14), Position = UDim2.fromOffset(8, 8), Text = def[2], Font = BOLD, TextSize = 10, TextColor3 = C.mute })
		tiles[def[1]] = text(tile, { Size = UDim2.new(1, -16, 0, 22), Position = UDim2.fromOffset(8, 26), Text = "0", Font = BLACK, TextSize = 18, TextColor3 = def[3], TextTruncate = Enum.TextTruncate.AtEnd })
	end
end
do
	local card = section(panel, "Macro", 3)
	toggle(card, "Macro enabled", "Pause or resume everything the macro does", "enabled", function()
		notify(cfg.enabled and "Macro resumed" or "Macro paused", "")
	end)
	segmented(card, "Mode", "Auto: the macro picks spots. Recorded: replays what you recorded on this map.", "mode",
		{ { "auto", "🤖  Auto" }, { "recorded", "🎬  Recorded" } }, function() notify("Mode", cfg.mode == "auto" and "Auto" or "Recorded") end)
	segmented(card, "Unrecorded map", "In Recorded mode, what to do if this map has no recording yet.", "unknownMap",
		{ { "auto", "🤖  Auto" }, { "record", "⏺  Record it myself" } })
	segmented(card, "When the match ends", nil, "endAction", { { "replay", "🔁  Replay" }, { "next", "⏭  Next" }, { "none", "✋  Nothing" } })
	toggle(card, "Auto Start Match", "Votes to start the match automatically", "autoStart")
	toggle(card, "Auto Bounty", "Takes the hardest bounty, plays its map on Hard 30 waves, returns and claims it", "autoBounty")
	toggle(card, "Infinite Tower", "Also play Infinite Tower: reads each floor's spawn and places from the start", "infTower")
	toggle(card, "Auto fish (lobby)", "Perfect catch every 5 s until the daily limit", "autoFish")
end

local unitsPage = addTab("Units", "▦", 2)
local unitRows = {}
local function buildUnits()
	clearPage(unitsPage)
	unitRows = {}
	local autoCard = section(unitsPage, "Auto mode", 1)
	toggle(autoCard, "Auto place", "Places next to the path; uses ghosts when short on cash", "autoPlace")
	toggle(autoCard, "Auto dragons", "Turns on the game's auto button (⟳) on every dragon: they re-summon when the effect ends", "autoGolden")
	toggle(autoCard, "Auto Shen Long", "At 250k, places it where it covers most of your towers (+200% dmg)", "autoShenron")
	toggle(autoCard, "Auto ability", "Turns on auto ability for every tower that has one", "autoAbility")
	local card = section(unitsPage, "Equipped units", 2)
	hint(card, "The $" .. cfg.firstUnitCost .. " unit goes first, then cheapest to most expensive.")
	for _, t in ipairs(equipped()) do if t then
		local u, limit = unitCfg(t), limitOf(t)
		local row = new("Frame", { Size = UDim2.new(1, 0, 0, 38), BackgroundColor3 = C.bg }, card)
		round(row, 8) outline(row)
		local check = new("TextButton", { Size = UDim2.fromOffset(20, 20), Position = UDim2.fromOffset(9, 9), Text = "", Font = BOLD, TextSize = 12, TextColor3 = Color3.new(1, 1, 1), AutoButtonColor = false }, row)
		round(check, 6)
		text(row, { Size = UDim2.new(1, -150, 0, 16), Position = UDim2.fromOffset(38, 4), Text = unitName(t) .. (isDragon(t) and "  🐉" or ""), Font = BOLD, TextSize = 12, TextTruncate = Enum.TextTruncate.AtEnd })
		text(row, { Size = UDim2.new(1, -150, 0, 14), Position = UDim2.fromOffset(38, 20), Text = "$" .. tostring(costs(t)[1] or "?") .. "  ·  limit " .. limit, TextSize = 11, TextColor3 = C.sub })
		local stepper = new("Frame", { Size = UDim2.fromOffset(98, 24), Position = UDim2.new(1, -106, 0.5, -12), BackgroundColor3 = C.card }, row)
		round(stepper, 6) outline(stepper)
		local minus = new("TextButton", { Size = UDim2.fromOffset(24, 24), BackgroundTransparency = 1, Text = "−", Font = BOLD, TextSize = 14, TextColor3 = C.sub }, stepper)
		local capL = text(stepper, { Size = UDim2.new(1, -48, 1, 0), Position = UDim2.fromOffset(24, 0), Text = "", Font = BOLD, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center })
		local plus = new("TextButton", { Size = UDim2.fromOffset(24, 24), Position = UDim2.new(1, -24, 0, 0), BackgroundTransparency = 1, Text = "+", Font = BOLD, TextSize = 14, TextColor3 = C.sub }, stepper)
		local function renderCheck()
			tween(check, { BackgroundColor3 = u.on and C.accent or C.off })
			check.Text = u.on and "✓" or ""
		end
		renderCheck()
		bind(check.Activated:Connect(function() u.on = not u.on save() renderCheck() end))
		bind(minus.Activated:Connect(function() u.cap = math.max(0, math.min(u.cap, limit) - 1) save() end))
		bind(plus.Activated:Connect(function() u.cap = math.min(limit, u.cap + 1) save() end))
		unitRows[t.id] = { capL = capL, u = u, limit = limit }
	end end
	button(card, "↻  Reload units", "normal", buildUnits)

	local pathCard = section(unitsPage, "Unit paths", 3)
	toggle(pathCard, "Auto pick path", "For units with paths (Bomb Girl, Krumi, Claudius…), placed or ghost", "autoPath")
	local any = false
	for _, t in ipairs(equipped()) do
		if t and pathsOf(t.Class) then
			any = true
			local key = "path_" .. unitName(t)
			cfg[key] = cfg[key] or cfg.pathPick or 1
			segmented(pathCard, unitName(t), nil, key, { { 1, "①  Path 1" }, { 2, "②  Path 2" } })
		end
	end
	hint(pathCard, any and "Each unit uses its own path. A unique path can only be on one unit per match: if another one already has it, the other path is used."
		or "None of your equipped units has paths. Equip one and press Reload units.")
end
buildUnits()

local recPage = addTab("Recording", "⏺", 3)
local recState, recMap, recCount, recBtn, setRecColor, savedList, editTitle, stepsList
local editKey
local editVersion = 0

local function recName(key, index)
	if cfg.recNames[key] and cfg.recNames[key] ~= "" then return cfg.recNames[key] end
	if key:match("^DungeonMap%d+$") then return "Dungeon map " .. key:match("%d+") end
	return (key:match("^(%a+)_") or "Classic") .. " #" .. tostring(index or "")
end

do
	local card = section(recPage, "Record macro", 1)
	hint(card, "Press Record and play: your placements and sells are saved with their exact position (the game handles upgrades). Saved to disk on every step, so it survives leaving the game.")
	recState = infoRow(card, "Status")
	recMap = infoRow(card, "Gamemode")
	recCount = infoRow(card, "Steps on this map")
	recBtn, setRecColor = button(card, "⏺  Record", "primary", function()
		if recording then stopRecording() else startRecording() end
	end)

	local savedCard = section(recPage, "Saved recordings", 2)
	hint(savedCard, "Click a name to rename it. Each map uses its own recording automatically.")
	savedList = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, savedCard)
	list(savedList, 4)

	local stepsCard = section(recPage, nil, 3)
	editTitle = text(stepsCard, { Size = UDim2.new(1, 0, 0, 16), Text = "STEPS", Font = BOLD, TextSize = 11, TextColor3 = C.sub })
	stepsList = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, stepsCard)
	list(stepsList, 2)
end

local function smallButton(parent, label, color, x, cb)
	local b = new("TextButton", { Size = UDim2.fromOffset(22, 20), Position = UDim2.new(1, x, 0.5, -10), BackgroundColor3 = color or C.card, Text = label, Font = BOLD, TextSize = 11, TextColor3 = C.text, AutoButtonColor = false }, parent)
	round(b, 5)
	hoverable(b, color or C.card)
	bind(b.Activated:Connect(cb))
	return b
end

local function deleteStep(steps, i)
	table.remove(steps, i)
	for j = #steps, 1, -1 do
		local s = steps[j]
		if s.ref == i then table.remove(steps, j) end
	end
	for _, s in ipairs(steps) do if s.ref and s.ref > i then s.ref -= 1 end end
end
local function swapSteps(steps, a, b)
	if a < 1 or b < 1 or a > #steps or b > #steps then return end
	steps[a], steps[b] = steps[b], steps[a]
	for _, s in ipairs(steps) do
		if s.ref == a then s.ref = b elseif s.ref == b then s.ref = a end
	end
end
local function edited()
	editVersion += 1
	save()
end

local savedSig
local function renderSaved()
	local keys = {}
	for k, v in pairs(cfg.recordings) do table.insert(keys, k) end
	table.sort(keys)
	local here = mapKey()
	local sig = here .. "|" .. tostring(editKey) .. "|" .. editVersion
	for _, k in ipairs(keys) do sig ..= k .. #cfg.recordings[k] .. tostring(cfg.recNames[k]) end
	if sig == savedSig then return end
	savedSig = sig
	for _, c in ipairs(savedList:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
	if #keys == 0 then
		text(savedList, { Size = UDim2.new(1, 0, 0, 16), Text = "No recordings yet", TextSize = 11, TextColor3 = C.mute })
		return
	end
	for i, key in ipairs(keys) do
		local isHere, isEditing = key == here, key == (editKey or here)
		local row = new("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = isEditing and C.hover or C.bg }, savedList)
		round(row, 8)
		local st = outline(row, isEditing and C.accent or C.line)
		st.Transparency = isEditing and 0.3 or 0
		local nameBox = new("TextBox", { Size = UDim2.new(1, -110, 0, 18), Position = UDim2.fromOffset(10, 3), BackgroundTransparency = 1, Text = recName(key, i), PlaceholderText = "Name", ClearTextOnFocus = false, Font = BOLD, TextSize = 12, TextColor3 = C.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd }, row)
		bind(nameBox.FocusLost:Connect(function()
			cfg.recNames[key] = nameBox.Text
			edited()
			notify("Recording renamed", nameBox.Text)
		end))
		text(row, { Size = UDim2.new(1, -110, 0, 14), Position = UDim2.fromOffset(10, 21), RichText = true, TextSize = 11, TextColor3 = C.sub,
			Text = string.format("%d steps%s", #cfg.recordings[key], isHere and "  ·  <font color='#FFFFFF'><b>this map</b></font>" or "") })
		local del = smallButton(row, "🗑", C.card, -30, function() end)
		local armed = false
		bind(del.Activated:Connect(function()
			if not armed then
				armed = true
				del.Text, del.BackgroundColor3 = "?", C.red
				task.delay(2, function() if del.Parent then armed = false del.Text, del.BackgroundColor3 = "🗑", C.card end end)
				return
			end
			cfg.recordings[key], cfg.recNames[key] = nil, nil
			if editKey == key then editKey = nil end
			edited()
			notify("Recording deleted", recName(key, i))
		end))
		local editBtn = new("TextButton", { Size = UDim2.fromOffset(60, 20), Position = UDim2.new(1, -96, 0.5, -10), BackgroundColor3 = isEditing and C.accent or C.card, Text = isEditing and "Editing" or "Edit", Font = BOLD, TextSize = 11, TextColor3 = C.text, AutoButtonColor = false }, row)
		round(editBtn, 5)
		bind(editBtn.Activated:Connect(function() editKey = key edited() end))
	end
end

local moving
local function setMoving(s)
	moving = s
	editVersion += 1
	if s then notify("Move placement", "Click on the map · right click cancels") end
end
bind(UIS.InputBegan:Connect(function(input, processed)
	if not moving or processed then return end
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		setMoving(nil)
		notify("Move placement", "Cancelled")
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		local m = UIS:GetMouseLocation()
		local ray = workspace.CurrentCamera:ViewportPointToRay(m.X, m.Y)
		rayParams.FilterDescendantsInstances = { workspace:FindFirstChild("EntityColliders"), workspace:FindFirstChild("EntityModels") }
		local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, rayParams)
		local pos = hit and floorAt(hit.Position)
		if not pos then notify("Move placement", "No ground there, try again") return end
		moving.pos = { pos.X, pos.Y, pos.Z }
		setMoving(nil)
		edited()
		notify("Move placement", "Position saved")
	end
end))

local function armInsert(key, at)
	if inserting and inserting.key == key and inserting.at == at then
		inserting = nil
		notify("Add step", "Cancelled")
	else
		inserting = { key = key, at = at }
		notify("Add step", "Place the unit in-game now: it becomes step " .. at)
	end
	editVersion += 1
end

onInsertPlace = function(args)
	fixIdentity()
	local ins = inserting
	local id, pos, rot = args[1], args[2], args[3]
	if not ins or typeof(pos) ~= "Vector3" then return end
	local steps = cfg.recordings[ins.key]
	if not steps then inserting = nil return end
	local beforeCount, beforeTowers = countPlaced(id), myTowers()
	if not waitCountUp(id, beforeCount, 2) then notify("Add step", "That placement failed, place it again") return end
	if inserting ~= ins then return end
	inserting = nil
	local at = math.clamp(ins.at, 1, #steps + 1)
	table.insert(steps, at, { t = "place", slot = slotOf(id), id = id, pos = { pos.X, pos.Y, pos.Z }, rot = rot or 0 })
	for j, st in ipairs(steps) do if j ~= at and st.ref and st.ref >= at then st.ref += 1 end end
	if ins.key == mapKey() then

		local ents = {}
		for k, v in pairs(replay.ents) do ents[k >= at and k + 1 or k] = v end
		replay.ents = ents
		if at < replay.i then replay.i += 1 end
		task.spawn(function()
			local eid = waitNewTower(id, beforeTowers, 300)
			if eid then replay.ents[at] = eid end
		end)
	end
	edited()
	local t = slotOf(id) and equipped()[slotOf(id)]
	notify("Step added", string.format("%d. %s", at, t and unitName(t) or tostring(id)))
end

local stepsSig
local function renderSteps()
	local key = editKey or mapKey()
	local live = recording and key == recKey
	local steps = live and recSteps or cfg.recordings[key]
	local sig = key .. ":" .. tostring(steps and #steps) .. ":" .. replay.i .. ":" .. tostring(live) .. cfg.mode .. editVersion .. tostring(inMatch())
	if sig == stepsSig then return end
	stepsSig = sig
	editTitle.Text = "STEPS · " .. string.upper(recName(key, "")) .. (live and "  (recording)" or "")
	for _, c in ipairs(stepsList:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
	if not steps or #steps == 0 then
		text(stepsList, { Size = UDim2.new(1, 0, 0, 16), Text = "No steps", TextSize = 11, TextColor3 = C.mute })
		return
	end
	local canInsert = not live and inMatch() and key == mapKey()
	for i, s in ipairs(steps) do
		if i > 60 then
			text(stepsList, { Size = UDim2.new(1, 0, 0, 16), Text = "… and " .. (#steps - 60) .. " more", TextSize = 11, TextColor3 = C.mute })
			break
		end
		local place = s.t == "place"
		local t = place and stepTower(s)
		local what = place and string.format("Slot %s · %s", tostring(s.slot or "?"), t and unitName(t) or "empty")
			or s.t == "sell" and ("Sell the one from step " .. tostring(s.ref)) or s.t
		local active = cfg.mode == "recorded" and not live and key == mapKey() and i == replay.i
		local row = new("Frame", { Size = UDim2.new(1, 0, 0, 22), BackgroundColor3 = active and C.hover or C.bg, BackgroundTransparency = active and 0 or 1 }, stepsList)
		round(row, 5)
		text(row, { Size = UDim2.new(1, live and -10 or -172, 1, 0), Position = UDim2.fromOffset(6, 0), Text = string.format("%s%d.  %s", active and "▶  " or "", i, what), TextSize = 11, TextColor3 = active and C.accent2 or C.sub, Font = active and BOLD or FONT, TextTruncate = Enum.TextTruncate.AtEnd })
		if not live and place then
			local slotBtn = smallButton(row, "S" .. tostring(s.slot or "?"), nil, -164, function()
				local slots = 0
				for k in pairs(equipped()) do slots = math.max(slots, k) end
				s.slot = (s.slot or 0) % math.max(slots, 7) + 1
				edited()
			end)
			slotBtn.Size = UDim2.fromOffset(30, 20)
			smallButton(row, "📍", moving == s and C.accent or nil, -130, function() setMoving(moving ~= s and s or nil) end)
		end
		if not live then
			if canInsert then
				smallButton(row, "+", (inserting and inserting.at == i + 1) and C.accent or nil, -104, function() armInsert(key, i + 1) end)
			end
			smallButton(row, "↑", nil, -78, function() swapSteps(steps, i, i - 1) edited() end)
			smallButton(row, "↓", nil, -52, function() swapSteps(steps, i, i + 1) edited() end)
			smallButton(row, "✕", nil, -26, function() deleteStep(steps, i) edited() end)
		end
	end
	if canInsert then
		local atEnd = #steps + 1
		local armed = inserting and inserting.at == atEnd
		button(stepsList, armed and "Place the unit in-game now · click to cancel" or "+  Add a step at the end", armed and "primary" or "normal", function() armInsert(key, atEnd) end)
	end
end

local dungeonPage = addTab("Dungeon", "⚔", 4)
local dungeonFloorL, dungeonPoolL
do
	local farm = dungeonPage.tab:Section({ name = "Auto Farm Dungeon", side = "left" })
	farm.elements.LayoutOrder = 1
	table.insert(dungeonPage.wrappers, farm.elements)
	toggle(farm.elements, "Auto Farm Dungeon", "Enters the dungeon from the lobby and climbs floors", "autoDungeon")
	toggle(farm.elements, "Hardcore", "On: Hardcore runs. Off: Normal runs", "dungeonHardcore")
	farm:Slider({ name = "Reset after floor", min = 1, max = 40, default = cfg.dungeonStop, decimals = 0, NoSave = true, Callback = function(v)
		cfg.dungeonStop = math.floor(v) save()
	end })
	toggle(farm.elements, "Auto pick cards", "Votes for the highest-priority card (order in the Cards tab)", "autoCards")
	hint(farm.elements, "After clearing the reset floor it returns to the lobby, claims the reward pool (back to Floor 1) and starts again. Losing goes back to the lobby: in Hardcore the run restarts at Floor 1 with an empty pool, in Normal it retries from your checkpoint.")

	local info = section(dungeonPage, "Run", 2)
	dungeonFloorL = infoRow(info, "Floor")
	dungeonPoolL = infoRow(info, "Rubies in pool")
end

local cardsPage = addTab("Cards", "🃏", 5)
do
	local card = section(cardsPage, "Dungeon cards", 1)
	hint(card, "Of the 3 cards offered, votes for the one highest in the list. Use ↑ ↓ to reorder.")

	local tableCard = section(cardsPage, "Priority list", 2)
	local rows = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, tableCard)
	list(rows, 3)
	local infos = {}

	local function renderTable()
		for _, c in ipairs(rows:GetChildren()) do if c:IsA("GuiObject") then c:Destroy() end end
		local order = cardOrder()
		for i, id in ipairs(order) do
			infos[id] = infos[id] or cardInfo(id)
			local info = infos[id]
			local tier = i <= 5 and C.on or i > #order - #CARD_WORST and C.red or C.mute
			local row = new("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = C.bg }, rows)
			round(row, 7)
			local badge = new("Frame", { Size = UDim2.fromOffset(24, 20), Position = UDim2.fromOffset(6, 7), BackgroundColor3 = tier }, row)
			round(badge, 5)
			text(badge, { Size = UDim2.fromScale(1, 1), Text = tostring(i), Font = BOLD, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = Color3.new(1, 1, 1) })
			text(row, { Size = UDim2.new(1, -96, 0, 15), Position = UDim2.fromOffset(38, 2), Text = tostring(info.title), Font = BOLD, TextSize = 12, TextTruncate = Enum.TextTruncate.AtEnd })
			text(row, { Size = UDim2.new(1, -96, 0, 13), Position = UDim2.fromOffset(38, 18), Text = string.format("%s · %d tokens", tostring(info.category), CARD_TOKENS[info.category] or 0), TextSize = 10, TextColor3 = C.sub })
			local function move(delta)
				local j = i + delta
				if j < 1 or j > #order then return end
				order[i], order[j] = order[j], order[i]
				cfg.cardOrder = order
				save()
				renderTable()
			end
			smallButton(row, "↑", nil, -54, function() move(-1) end)
			smallButton(row, "↓", nil, -28, function() move(1) end)
		end
	end
	renderTable()
	button(tableCard, "Restore default order", "normal", function()
		cfg.cardOrder = {}
		save()
		renderTable()
		notify("Cards", "Default order restored")
	end)
end

local settingsPage = addTab("Settings", "⚙", 7)
local runtimeL, matchesL
do
	local card = section(settingsPage, "Session", 1)
	runtimeL = infoRow(card, "Uptime")
	matchesL = infoRow(card, "Wins / matches")
	button(card, "Xóa thống kê", "normal", function()
		cfg.stats = { matches = 0, wins = 0 }
		save()
		notify("Stats reset", "")
	end)
	window.lookSection:Dropdown({ name = "Font chữ", items = { "Gotham", "SourceSans", "BuilderSans", "Arial" }, default = cfg.uiFont, NoSave = true, Callback = function(n)
		cfg.uiFont = n
		save()
		FONT, BOLD, BLACK = resolveFonts(n)
		applyFontsTo(guiParent:FindFirstChild("MonolithUI"))
		notify("Font", "Đã đổi sang " .. n)
	end })
	window.lookSection:Toggle({ name = "Chữ đậm (Bold)", default = cfg.uiBold, NoSave = true, Callback = function(on)
		cfg.uiBold = on
		save()
		applyFontsTo(guiParent:FindFirstChild("MonolithUI"))
	end })
	local card2 = section(settingsPage, "Script", 3)
	hint(card2, "RightControl ẩn/hiện cửa sổ (đổi trong UI Settings). Replay/Next teleport sẽ tự reload macro.")
	button(card2, "Tắt macro", "danger", function() getgenv().TD_UNLOAD() end)

	local wh = section(settingsPage, "Discord Webhook", 4)
	hint(wh, "Gửi thông báo: tên trận, số trận, phút, reward khi xong trận, playing / disconnect.")
	toggle(wh, "Bật webhook", "Gửi embed tới Discord khi match start/end và disconnect", "webhookEnabled")
	local box = new("TextBox", {
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundColor3 = C.bg,
		Text = cfg.webhook or "",
		PlaceholderText = "https://discord.com/api/webhooks/...",
		Font = FONT,
		TextSize = 12,
		TextColor3 = C.text,
		PlaceholderColor3 = C.mute,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, wh)
	round(box, 6) outline(box)
	new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, box)
	bind(box.FocusLost:Connect(function()
		cfg.webhook = box.Text:gsub("^%s+", ""):gsub("%s+$", "")
		save()
		notify("Webhook", cfg.webhook ~= "" and "Đã lưu URL" or "Đã xóa URL")
	end))
	bind(box:GetPropertyChangedSignal("Text"):Connect(function()
		cfg.webhook = box.Text
	end))
	button(wh, "Test đọc Map Rewards (mở bảng trước)", "primary", function()
		lastFullScan = -10
		local items = readMapRewards()
		notify("Map Rewards", items and table.concat(items, ", ") or "Không thấy bảng trên màn hình")
		print("[ClaudeHUB Rewards]", items and table.concat(items, " | ") or "none")
	end)
	button(wh, "Test webhook", "primary", function()
		cfg.webhook = box.Text:gsub("^%s+", ""):gsub("%s+$", "")
		cfg.webhookEnabled = true
		save()
		local desc = table.concat({
			"**Player:** " .. lp.Name,
			"**State:** " .. tostring(lastPlayState or G.serverType or "?"),
			"**Map:** " .. (inMatch() and matchTitle() or "Lobby"),
			"**Stats:** " .. string.format("%dW / %d matches", cfg.stats.wins, cfg.stats.matches),
			"",
			"Nếu thấy tin này = webhook hoạt động.",
		}, "\n")
		local ok, err = sendWebhook("Claude HUB · TEST", desc, 15844367, true)
		if ok then
			notify("Webhook", "Gửi thành công ✓")
		else
			notify("Webhook LỖI", tostring(err):sub(1, 80))
			warn("[ClaudeHUB Webhook]", err)
		end
	end)
end

-- áp font đã lưu cho toàn bộ menu, kể cả dòng tạo thêm sau này
applyFontsTo(screen)
if screen then bind(screen.DescendantAdded:Connect(applyFont)) end

-- ========== Phím Record + chỉ báo REC ==========
local recGui
do
	for _, o in ipairs(guiParent:GetChildren()) do if o.Name == "ClaudeRec" then o:Destroy() end end
	recGui = new("ScreenGui", { Name = "ClaudeRec", ResetOnSpawn = false, DisplayOrder = 1002, Enabled = false }, guiParent)
	local tag = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8), Size = UDim2.fromOffset(230, 26),
		BackgroundColor3 = C.red, BackgroundTransparency = 0.15, TextColor3 = Color3.new(1, 1, 1), Font = BOLD, TextSize = 13, Text = "" }, recGui)
	round(tag, 8)

	window.controlsSection:Keybind({ name = "Phím Record", default = Enum.KeyCode[cfg.recordKey] or Enum.KeyCode.F8, NoSave = true, Callback = function(k)
		cfg.recordKey = k.Name
		save()
	end })

	bind(UIS.InputBegan:Connect(function(input, processed)
		if processed or window._pickingKey or input.KeyCode.Name ~= cfg.recordKey then return end
		if recording then stopRecording()
		elseif inMatch() then startRecording()
		else notify("Record", "Vào trận rồi mới record được") end
	end))

	task.spawn(function()
		while alive do
			recGui.Enabled = recording
			if recording then tag.Text = string.format("● REC · %d bước · %s để dừng", #recSteps, cfg.recordKey) end
			task.wait(0.5)
		end
	end)
end

-- ========== Giảm lag ==========
local Perf = {}
do
	local Lighting = game:GetService("Lighting")
	local RunService = game:GetService("RunService")
	local function strip(o)
		if o.Name == "ClaudeBlur" then return end
		if o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Beam") or o:IsA("Smoke")
			or o:IsA("Fire") or o:IsA("Sparkles") or o:IsA("PostEffect") then
			o.Enabled = false
		end
	end
	function Perf.boost()
		if not cfg.fpsBoost then return end
		pcall(function() Lighting.GlobalShadows = false end)
		for _, root in ipairs({ workspace, Lighting }) do
			for i, o in ipairs(root:GetDescendants()) do
				if i % 500 == 0 then task.wait() end
				pcall(strip, o)
			end
		end
	end
	function Perf.render() pcall(function() RunService:Set3dRenderingEnabled(not cfg.noRender) end) end
	function Perf.cap()
		if setfpscap then pcall(setfpscap, cfg.fpsCap > 0 and cfg.fpsCap or 999) end
	end
	bind(workspace.DescendantAdded:Connect(function(o) if cfg.fpsBoost then pcall(strip, o) end end))
	task.spawn(Perf.boost)
	if cfg.noRender then Perf.render() end
	if cfg.fpsCap > 0 then Perf.cap() end
end

local afkL, rewardsL
do
	local tools = section(settingsPage, "Treo máy", 5)
	afkL = infoRow(tools, "Anti AFK")
	toggle(tools, "Tự ẩn menu khi chọn card / hết trận", "Menu tự hiện lại sau đó", "autoHide")
	toggle(tools, "Tự vào lại khi mất kết nối", "Teleport về sảnh sau khi bị ngắt", "autoReconnect")
	toggle(tools, "FPS Boost", "Tắt hiệu ứng và bóng; tắt đi thì cần vào lại game", "fpsBoost", Perf.boost)
	toggle(tools, "Tắt hình 3D", "Màn hình không vẽ map, đỡ tốn máy khi treo", "noRender", Perf.render)
	segmented(tools, "Giới hạn FPS", nil, "fpsCap", { { 0, "Không" }, { 60, "60" }, { 30, "30" }, { 15, "15" } }, Perf.cap)

	local stats = section(settingsPage, "Phần thưởng đã nhặt", 6)
	toggle(stats, "Thống kê phần thưởng", "Đọc bảng Map Rewards và cộng dồn", "trackRewards")
	rewardsL = hint(stats, "Chưa có")
	button(stats, "Xóa thống kê phần thưởng", "normal", function() cfg.rewardTotals = {} save() end)
end

if screen then
	bind(screen.AncestryChanged:Connect(function(_, parent)
		if parent == nil and getgenv().TD_UNLOAD then getgenv().TD_UNLOAD() end
	end))
end

local startTime = os.clock()
startTimeRef = startTime
local function refresh()
	subtitle.Text = string.format("%s  ·  %s", tostring(G.gamemode or "Lobby"), cfg.mode == "auto" and "Auto" or "Recorded")
	statusLabel.Text = status
	statusDot.BackgroundColor3 = (not cfg.enabled or recording) and C.red or status:find("Error") and C.gold or C.on

	local n = 0
	for _ in pairs(myTowers()) do n += 1 end
	local phantoms = #myPhantoms()
	tiles.wave.Text = tostring(math.floor(wave()))
	tiles.cash.Text = "$" .. tostring(math.floor(cash()))
	tiles.towers.Text = tostring(n) .. (phantoms > 0 and (" +" .. phantoms .. "👻") or "")
	tiles.wins.Text = string.format("%d/%d", cfg.stats.wins, cfg.stats.matches)

	for id, r in pairs(unitRows) do
		r.capL.Text = string.format("%d / %d", countPlaced(id), math.min(r.u.cap, r.limit))
	end

	local rec = cfg.recordings[mapKey()]
	recState.Text = recording and "● Recording" or (cfg.mode == "recorded" and "Replaying" or "Stopped")
	recState.TextColor3 = recording and C.red or C.text
	recMap.Text = tostring(G.gamemode or "—")
	recCount.Text = recording and (#recSteps .. " (recording)") or tostring(rec and #rec or 0)
	recBtn.Text = recording and "⏹  Stop and save" or "⏺  Record"
	setRecColor(recording and C.red or C.accent)
	renderSaved()
	renderSteps()

	afkL.Text = afk.last and string.format("OK · %d lần · %ds trước", afk.pulses, math.floor(os.clock() - afk.last)) or "Chưa gửi được"
	local totals = {}
	for name, n in pairs(cfg.rewardTotals) do table.insert(totals, string.format("%s: %d", name, n)) end
	table.sort(totals)
	rewardsL.Text = #totals > 0 and table.concat(totals, "\n") or "Chưa có"
	-- dọn các connection của nút đã bị hủy
	for i = #connections, 1, -1 do
		if not connections[i].Connected then table.remove(connections, i) end
	end

	local t = math.floor(os.clock() - startTime)
	runtimeL.Text = string.format("%d:%02d:%02d", t // 3600, t // 60 % 60, t % 60)
	matchesL.Text = string.format("%d / %d", cfg.stats.wins, cfg.stats.matches)
	dungeonFloorL.Text = string.format("%s / reset after %d", tostring(G.isDungeon and dungeonFloor() or floorIndex(gameCall(function() return G.data.selectedFloorId end)) or "—"), cfg.dungeonStop)
	dungeonPoolL.Text = tostring(gameCall(function() return G.data.dungeonRewardPool.DungeonToken end) or 0)
end

getgenv().TD_UNLOAD = function()
	alive = false
	pcall(function() game:GetService("RunService"):Set3dRenderingEnabled(true) end)
	for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
	pcall(function() Library:Unload() end)
	if recGui then recGui:Destroy() end
	getgenv().TD_UNLOAD = nil
end

task.spawn(function()
	while alive do
		-- menu đang ẩn thì khỏi vẽ lại
		local main = screen and screen:FindFirstChild("Window")
		if not main or main.Visible then
			local ok, e = pcall(refresh)
			if not ok then getgenv().TD_LASTERR = "panel: " .. tostring(e) end
		end
		task.wait(1)
	end
end)

task.spawn(function()
	while alive do
		local ok, e = pcall(step)
		fixIdentity()
		if not ok then
			getgenv().TD_LASTERR = "loop: " .. tostring(e)
			status = "Error: " .. tostring(e)
			task.wait(1)
		end
		task.wait(0.3)
	end
end)

task.spawn(function()
	-- Bảng Map Rewards hiện trễ / ngoài lúc kết thúc trận thì gửi riêng
	while alive do
		if (cfg.trackRewards or cfg.webhookEnabled) and not rewardsPending and (not inMatch() or G.gameover == true) then
			local items = readMapRewards()
			if not items then
				lastRewardSig = nil
			elseif table.concat(items, "|") ~= lastRewardSig then
				local final, sig = waitMapRewards(3)
				if final and not rewardsPending and noteRewards(final, sig) then
					sendWebhook("🎁 Map Rewards", "• " .. table.concat(final, "\n• "), 15844367)
				end
			end
		end
		task.wait(1.5)
	end
end)

local teleporting = false
bind(lp.OnTeleport:Connect(function(state) teleporting = state ~= Enum.TeleportState.Failed end))

local function reallyDisconnected()
	if teleporting then return false end
	local ok, msg = pcall(function() return game:GetService("GuiService"):GetErrorMessage() end)
	return ok and msg ~= nil and msg ~= ""
end

task.spawn(function()
	-- Disconnect / lost connection watcher
	while alive do
		local okPlayer = lp and lp.Parent
		local okNet = true
		pcall(function()
			local nc = game:GetService("NetworkClient")
			if nc and #nc:GetChildren() == 0 then okNet = false end
		end)
		if (not okPlayer or not okNet) and lastPlayState ~= "disconnected" then
			lastPlayState = "disconnected"
			sendWebhook("⚠️ DISCONNECTED", table.concat({
				"**Player:** " .. tostring(lp and lp.Name),
				"**Trận gần nhất:** " .. (matchStartedAt and matchTitle() or "—"),
				"**Phút trận:** " .. tostring(matchMinutes()),
				"**Session phút:** " .. tostring(math.floor((os.clock() - startTimeRef) / 60)),
				"**Stats:** " .. string.format("%dW / %d", cfg.stats.wins or 0, cfg.stats.matches or 0),
			}, "\n"), 15158332)
		end
		if (not okNet) and cfg.autoReconnect and reallyDisconnected() then
			task.wait(8)
			if alive and reallyDisconnected() then
				pcall(function()
					game:GetService("TeleportService"):Teleport(cfg.lobbyPlaceId or game.PlaceId, lp)
				end)
			end
			task.wait(10)
		end
		task.wait(2)
	end
end)

task.spawn(function()
	local warnedFull = false
	while alive do
		if cfg.autoFish and G.serverType == "Lobby" then
			local caught = gameCall(function() return G.data.recentFishCaught end) or 0
			local limit = gameCall(function() return G.Item.Gamepass.MoreFishing:IsOwnedBy(G.player) end) and 200 or 100
			if caught < limit then
				warnedFull = false
				fire("PlayerCatchFish")
			elseif not warnedFull then
				warnedFull = true
				notify("Fishing", string.format("Daily limit reached (%d/%d)", caught, limit))
			end
		end
		task.wait(5.5)
	end
end)

notify("Claude HUB đã load", "RightControl để ẩn/hiện cửa sổ")
end
startUI()
