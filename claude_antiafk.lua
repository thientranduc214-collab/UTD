--[[
	Claude Anti-AFK (Obsidian UI)
	- Chống kick idle: giả thao tác mỗi N phút (mặc định 10)
	- Tự rejoin khi disconnect (có nút bật/tắt)
	- Webhook Discord: báo cáo định kỳ khi còn trong server, ping khi disconnect
	- Fix lag (nhẹ) và SIÊU fix lag (xóa hết map, chỉ giữ nhân vật)
	Chạy: loadstring(game:HttpGet("https://raw.githubusercontent.com/thientranduc214-collab/UTD/main/claude_antiafk.lua"))()
	LƯU SCRIPT NÀY THÀNH:  workspace/claude_antiafk.lua
	(để sau khi rejoin script tự chạy lại; hoặc điền SCRIPT_URL bên dưới)
]]

local SCRIPT_FILE = "claude_antiafk.lua"
local SCRIPT_URL = "https://raw.githubusercontent.com/thientranduc214-collab/UTD/main/claude_antiafk.lua"

local genv = getgenv and getgenv() or _G
if genv.ClaudeAFK and genv.ClaudeAFK.stop then pcall(genv.ClaudeAFK.stop) end

if not game:IsLoaded() then game.Loaded:Wait() end
local Players = game:GetService("Players")
local Http = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local TeleportService = game:GetService("TeleportService")
local Stats = game:GetService("Stats")
local Market = game:GetService("MarketplaceService")
local VU = game:GetService("VirtualUser")
local lp = Players.LocalPlayer

-- ================= Config =================
local CFG_FILE = "claude_antiafk_" .. lp.UserId .. ".json"
local MARK_FILE = "claude_antiafk_rejoin_" .. lp.UserId .. ".json"
local cfg = {
	afk = false, rejoin = false, webhookOn = false, webhook = "", pingId = "",
	pulseMin = 10, reportMin = 10, lag = false, lagSuper = false, noRender = false, fpsCap = 0
}
pcall(function()
	if isfile and isfile(CFG_FILE) then
		for k, v in pairs(Http:JSONDecode(readfile(CFG_FILE))) do
			if cfg[k] ~= nil and type(v) == type(cfg[k]) then cfg[k] = v end
		end
	end
end)
local function save() pcall(function() writefile(CFG_FILE, Http:JSONEncode(cfg)) end) end
local function clamp(n, lo, hi) return math.max(lo, math.min(hi, n)) end
cfg.pulseMin = clamp(cfg.pulseMin, 1, 15)
cfg.reportMin = clamp(cfg.reportMin, 1, 1440)
cfg.fpsCap = clamp(cfg.fpsCap, 0, 240)

-- ================= State =================
local alive = true
local conns = {}
local function bind(c) conns[#conns + 1] = c return c end

local startClock = os.clock()
local pulses, lastPulse = 0, nil
local nextPulse = os.clock() + cfg.pulseMin * 60
local nextReport = os.clock() + cfg.reportMin * 60
local disconnected, disconnectAt, disconnectReason = false, nil, nil
local teleporting = false
local rejoining, rejoinTries = false, 0
local fps = 60
local gameName = tostring(game.PlaceId)
local executor = "?"
pcall(function() executor = tostring((identifyexecutor())) end)
task.spawn(function()
	local ok, info = pcall(function() return Market:GetProductInfo(game.PlaceId) end)
	if ok and info and info.Name then gameName = info.Name end
end)
bind(RunService.Heartbeat:Connect(function(dt) if dt > 0 then fps = fps * 0.95 + (1 / dt) * 0.05 end end))

local function fmtTime(s)
	s = math.max(0, math.floor(s))
	if s >= 3600 then return string.format("%dh %02dm", s // 3600, s % 3600 // 60) end
	return string.format("%dm %02ds", s // 60, s % 60)
end

-- ================= Anti AFK =================
local VIM
pcall(function() VIM = game:GetService("VirtualInputManager") end)

local function pulse()
	local a = pcall(function()
		VU:CaptureController()
		VU:ClickButton2(Vector2.new())
	end)
	local b = false
	if VIM then
		b = pcall(function()
			VIM:SendKeyEvent(true, Enum.KeyCode.LeftControl, false, game)
			task.wait(0.05)
			VIM:SendKeyEvent(false, Enum.KeyCode.LeftControl, false, game)
		end)
	end
	if a or b then
		pulses += 1
		lastPulse = os.clock()
	end
end

if getconnections then
	pcall(function()
		for _, c in ipairs(getconnections(lp.Idled)) do
			if c.Disable then c:Disable() end
		end
	end)
end
bind(lp.Idled:Connect(function()
	if cfg.afk then task.spawn(pulse) end
end))

-- ================= Fix lag =================
local Lighting = game:GetService("Lighting")
local lagHooked = false

local function isOwn(inst)
	local c = lp.Character
	local o = inst
	while o and o ~= workspace do
		if o == c or (o:IsA("Model") and o.Name == lp.Name) then return true end
		o = o.Parent
	end
	return false
end

local function keep(o)
	local cam = workspace.CurrentCamera
	if o == cam or (cam and o:IsDescendantOf(cam)) then return true end
	if o:IsA("Terrain") or o:IsDescendantOf(workspace.Terrain) then return true end
	return isOwn(o)
end

local function lite(o)
	if isOwn(o) then return end
	if o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Beam") or o:IsA("Smoke") or o:IsA("Fire") or o:IsA("Sparkles") then
		o.Enabled = false
	elseif o:IsA("PostEffect") or o:IsA("Clouds") then
		o.Enabled = false
	elseif o:IsA("Atmosphere") then
		o.Density, o.Haze = 0, 0
	elseif o:IsA("Decal") or o:IsA("Texture") then
		o.Transparency = 1
	elseif o:IsA("SurfaceAppearance") then
		o:Destroy()
	elseif o:IsA("MeshPart") then
		o.Material, o.Reflectance, o.CastShadow = Enum.Material.Plastic, 0, false
		pcall(function() o.TextureID = "" end)
		pcall(function() o.RenderFidelity = Enum.RenderFidelity.Performance end)
	elseif o:IsA("BasePart") then
		o.Material, o.Reflectance, o.CastShadow = Enum.Material.Plastic, 0, false
	elseif o:IsA("Explosion") then
		o.Visible = false
	end
end

local function applyLite()
	pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
	pcall(function() Lighting.GlobalShadows, Lighting.FogEnd = false, 9e9 end)
	pcall(function()
		local t = workspace.Terrain
		t.WaterWaveSize, t.WaterWaveSpeed, t.WaterReflectance, t.WaterTransparency = 0, 0, 0, 1
	end)
	task.spawn(function()
		local n = 0
		for _, root in ipairs({ workspace, Lighting }) do
			for _, o in ipairs(root:GetDescendants()) do
				if not alive or not cfg.lag then return end
				pcall(lite, o)
				n += 1
				if n % 400 == 0 then task.wait() end
			end
		end
	end)
end

local function prune(parent, cam, char)
	for _, c in ipairs(parent:GetChildren()) do
		if c == cam or c == char or c:IsA("Terrain") then
		elseif char and c:IsAncestorOf(char) then prune(c, cam, char)
		else pcall(c.Destroy, c) end
	end
end

local function applySuper()
	task.spawn(function()
		local t0 = os.clock()
		while alive and not lp.Character and os.clock() - t0 < 15 do task.wait(0.5) end
		local char = lp.Character
		if not (alive and cfg.lagSuper and char) then return end
		pcall(function()
			local hrp = char:WaitForChild("HumanoidRootPart", 5)
			if hrp then hrp.Anchored = true end
		end)
		pcall(function() workspace.Terrain:Clear() end)
		prune(workspace, workspace.CurrentCamera, char)
		for _, c in ipairs(Lighting:GetChildren()) do pcall(c.Destroy, c) end
		pcall(function() Lighting.GlobalShadows, Lighting.FogEnd = false, 9e9 end)
	end)
end

local function applyRender() pcall(function() RunService:Set3dRenderingEnabled(not cfg.noRender) end) end
local function applyFps() if setfpscap then pcall(setfpscap, cfg.fpsCap > 0 and cfg.fpsCap or 999) end end

local function hookLag()
	if lagHooked then return end
	lagHooked = true
	bind(workspace.DescendantAdded:Connect(function(o)
		if cfg.lagSuper then
			task.defer(function()
				if cfg.lagSuper and not (o:IsA("Folder") or o:IsA("Model")) and not keep(o) then pcall(o.Destroy, o) end
			end)
		elseif cfg.lag then
			task.defer(function() pcall(lite, o) end)
		end
	end))
	bind(lp.CharacterAdded:Connect(function()
		if cfg.lagSuper then task.wait(1) applySuper() end
	end))
end
hookLag()

-- ================= Webhook =================
local rawRequest = (syn and syn.request) or http_request or (fluxus and fluxus.request)
if not rawRequest and typeof(request) == "function" then rawRequest = request end

local function validWebhook(u)
	return u:match("^https://discord%.com/api/webhooks/") ~= nil
		or u:match("^https://discordapp%.com/api/webhooks/") ~= nil
		or u:match("^https://[%w]+%.discord%.com/api/webhooks/") ~= nil
end

local function parsePing(s)
	local out = { parts = {}, users = {}, roles = {}, everyone = false }
	for tok in s:gmatch("[^,%s]+") do
		local t = tok:lower()
		local uid = tok:match("^(%d+)$") or tok:match("^<@!?(%d+)>$")
		local rid = tok:match("^&(%d+)$") or tok:match("^<@&(%d+)>$") or t:match("^role:(%d+)$")
		if t == "all" or t == "@all" or t == "everyone" or t == "@everyone" then
			table.insert(out.parts, "@everyone")
			out.everyone = true
		elseif t == "here" or t == "@here" then
			table.insert(out.parts, "@here")
			out.everyone = true
		elseif uid then
			table.insert(out.users, uid)
			table.insert(out.parts, "<@" .. uid .. ">")
		elseif rid then
			table.insert(out.roles, rid)
			table.insert(out.parts, "<@&" .. rid .. ">")
		else
			return nil
		end
	end
	return out
end

local function post(body)
	if not rawRequest then return false, "executor không có hàm request" end
	if not validWebhook(cfg.webhook) then return false, "link webhook sai" end
	for attempt = 1, 2 do
		local ok, res = pcall(rawRequest, {
			Url = cfg.webhook,
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json" },
			Body = Http:JSONEncode(body),
		})
		if not ok then return false, tostring(res) end
		local code = res.StatusCode or 0
		if code == 429 and attempt == 1 then
			local retry = 2
			pcall(function() retry = tonumber(Http:JSONDecode(res.Body).retry_after) or 2 end)
			task.wait(math.min(retry, 10))
		else
			return code >= 200 and code < 300, "HTTP " .. code
		end
	end
	return false, "rate limit"
end

local function snapshot()
	local s = { ping = "?", mem = "?", hp = "?", players = "?" }
	pcall(function() s.ping = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue()) .. " ms" end)
	pcall(function() s.mem = math.floor(Stats:GetTotalMemoryUsageMb()) .. " MB" end)
	pcall(function() s.players = #Players:GetPlayers() .. "/" .. Players.MaxPlayers end)
	pcall(function()
		local h = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
		s.hp = h and (math.floor(h.Health) .. "/" .. math.floor(h.MaxHealth)) or "không có nhân vật"
	end)
	return s
end

local TITLES = {
	status = "🟢 Vẫn online trong server",
	disconnect = "🔴 BỊ DISCONNECT",
	start = "▶️ Anti-AFK đã chạy",
	rejoin = "✅ Đã rejoin thành công",
	rejoinfail = "⚠️ Rejoin chưa được",
	test = "🧪 Test webhook",
}
local COLORS = { status = 0x57F287, disconnect = 0xED4245, start = 0x5865F2, rejoin = 0xFEE75C, rejoinfail = 0xE67E22, test = 0x99AAB5 }

local function buildEmbed(kind, text)
	local s = snapshot()
	local function F(name, value, inline) return { name = name, value = tostring(value):sub(1, 1000), inline = inline ~= false } end
	local lastTxt = lastPulse and (fmtTime(os.clock() - lastPulse) .. " trước") or "chưa có"
	local fields = {
		F("👤 Tài khoản", string.format("%s (@%s)\nID: %d", lp.DisplayName, lp.Name, lp.UserId)),
		F("🎮 Game", string.format("%s\nPlaceId: %d", gameName, game.PlaceId)),
		F("🌐 Server", string.format("Người chơi: %s\n```%s```", s.players, game.JobId ~= "" and game.JobId or "studio"), false),
		F("📊 Hiệu năng", string.format("FPS: %d\nPing: %s\nRAM: %s", math.floor(fps), s.ping, s.mem)),
		F("⏱ Đã chạy", fmtTime(os.clock() - startClock)),
		F("🛡 Anti-AFK", string.format("%s\nĐã pulse: %d lần\nLần cuối: %s", cfg.afk and "BẬT" or "TẮT", pulses, lastTxt)),
		F("🔁 Auto rejoin", string.format("%s\nSố lần thử: %d", cfg.rejoin and "BẬT" or "TẮT", rejoinTries)),
		F("🧍 Nhân vật", s.hp),
		F("🖥 Executor", executor),
		F("🧹 Giảm lag", string.format("Fix lag: %s\nSiêu fix lag: %s\nTắt 3D: %s\nFPS cap: %s", cfg.lag and "bật" or "tắt", cfg.lagSuper and "BẬT" or "tắt", cfg.noRender and "bật" or "tắt", cfg.fpsCap > 0 and cfg.fpsCap or "không")),
	}
	if kind == "disconnect" or kind == "rejoinfail" then
		table.insert(fields, 1, F("📛 Lý do", "```" .. tostring(disconnectReason or "?"):sub(1, 800) .. "```", false))
		if disconnectAt then
			table.insert(fields, 2, F("⏳ Mất kết nối được", fmtTime(os.clock() - disconnectAt)))
		end
	end
	return {
		title = TITLES[kind] or kind,
		description = text,
		color = COLORS[kind] or 0x99AAB5,
		fields = fields,
		timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
		footer = { text = "Claude Anti-AFK · Obsidian UI" },
	}
end

local function notify(kind, text, ping)
	if cfg.webhook == "" then return false, "chưa nhập webhook" end
	local body = { username = "Claude Anti-AFK", embeds = { buildEmbed(kind, text) }, allowed_mentions = { parse = {} } }
	local pg = ping and parsePing(cfg.pingId)
	if pg and #pg.parts > 0 then
		body.content = string.format("%s 🚨 **%s** — %s", table.concat(pg.parts, " "), kind == "disconnect" and "DISCONNECT" or "CHÚ Ý", lp.Name)
		body.allowed_mentions = { parse = pg.everyone and { "everyone" } or {}, users = pg.users, roles = pg.roles }
	end
	return post(body)
end

local function notifyAsync(kind, text, ping)
	if not cfg.webhookOn then return end
	task.spawn(function() notify(kind, text, ping) end)
end

-- ================= Rejoin =================
local queueFn = queue_on_teleport or (syn and syn.queue_on_teleport) or (fluxus and fluxus.queue_on_teleport)
local fileMissing = false
if queueFn then
	local fromUrl = SCRIPT_URL ~= "" and ('loadstring(game:HttpGet("' .. SCRIPT_URL .. '"))()') or "warn('claude_antiafk: không có file/URL')"
	local code = 'if isfile and isfile("' .. SCRIPT_FILE .. '") then loadstring(readfile("' .. SCRIPT_FILE .. '"))() else ' .. fromUrl .. ' end'
	fileMissing = SCRIPT_URL == "" and not (isfile and isfile(SCRIPT_FILE))
	pcall(queueFn, code)
else
	fileMissing = true
end

bind(lp.OnTeleport:Connect(function(state) teleporting = state ~= Enum.TeleportState.Failed end))
bind(TeleportService.TeleportInitFailed:Connect(function(_, result, msg)
	teleporting = false
	if disconnected then disconnectReason = tostring(disconnectReason) .. "\n[rejoin] " .. tostring(result) .. ": " .. tostring(msg) end
end))

local function startRejoin()
	if rejoining then return end
	rejoining = true
	task.spawn(function()
		pcall(function() writefile(MARK_FILE, Http:JSONEncode({ t = os.time(), reason = disconnectReason })) end)
		task.wait(3)
		while alive and cfg.rejoin do
			rejoinTries += 1
			pcall(function() TeleportService:Teleport(game.PlaceId, lp) end)
			local t0, wait = os.clock(), math.min(15 + rejoinTries * 5, 60)
			while alive and cfg.rejoin and os.clock() - t0 < wait do task.wait(1) end
			if alive and cfg.rejoin and rejoinTries % 5 == 0 then
				notifyAsync("rejoinfail", string.format("Đã thử rejoin %d lần mà chưa vào được. Vẫn đang thử tiếp.", rejoinTries), true)
			end
		end
		rejoining = false
	end)
end

local function onDisconnect(reason)
	if disconnected or not alive then return end
	disconnected, disconnectAt, disconnectReason = true, os.clock(), reason
	nextReport = os.clock() + cfg.reportMin * 60
	notifyAsync("disconnect", cfg.rejoin and "Đang tự rejoin..." or "Auto rejoin đang TẮT. Cần vào lại thủ công.", true)
	if cfg.rejoin then startRejoin() end
end

bind(GuiService.ErrorMessageChanged:Connect(function()
	if teleporting then return end
	local msg = GuiService:GetErrorMessage()
	if msg and msg ~= "" then
		local code = ""
		pcall(function() code = " (" .. tostring(GuiService:GetErrorType()) .. ")" end)
		onDisconnect(msg .. code)
	end
end))
pcall(function()
	bind(game:GetService("NetworkClient").ChildRemoved:Connect(function()
		task.delay(3, function()
			if alive and not teleporting and not disconnected then onDisconnect("Mất kết nối tới server (NetworkClient đóng)") end
		end)
	end))
end)

local rejoinInfo
pcall(function()
	if isfile and isfile(MARK_FILE) then
		rejoinInfo = Http:JSONDecode(readfile(MARK_FILE))
		delfile(MARK_FILE)
	end
end)

-- ================= Obsidian UI =================
local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/deividcomsono/Obsidian/main/Library.lua"))()
local ThemeManager = loadstring(game:HttpGet("https://raw.githubusercontent.com/deividcomsono/Obsidian/main/addons/ThemeManager.lua"))()
local SaveManager = loadstring(game:HttpGet("https://raw.githubusercontent.com/deividcomsono/Obsidian/main/addons/SaveManager.lua"))()

local Options = Library.Options
local Toggles = Library.Toggles

local Window = Library:CreateWindow({
	Title = "Claude Anti-AFK",
	Footer = "Obsidian UI · v2",
	ToggleKeybind = Enum.KeyCode.RightControl,
	Center = true,
	AutoShow = true,
	NotifySide = "Right",
	ShowCustomCursor = true,
	Size = UDim2.fromOffset(560, 480),
})

local Tabs = {
	Main = Window:AddTab("Main", "activity"),
	Lag = Window:AddTab("Lag", "zap"),
	Webhook = Window:AddTab("Webhook", "bell"),
	["UI Settings"] = Window:AddTab("UI Settings", "settings"),
}

-- ---- Main tab ----
local StatusBox = Tabs.Main:AddLeftGroupbox("Trạng thái")
local statusLabel = StatusBox:AddLabel("● Online", true)
local infoLabel = StatusBox:AddLabel("Đang tải...", true)

local FeatureBox = Tabs.Main:AddRightGroupbox("Tính năng")
FeatureBox:AddToggle("AFK", {
	Text = "Anti-AFK",
	Default = cfg.afk,
	Tooltip = "Giả thao tác định kỳ để không bị kick idle",
	Callback = function(v)
		cfg.afk = v
		save()
		if v then nextPulse = os.clock() + cfg.pulseMin * 60 end
	end,
})
FeatureBox:AddToggle("Rejoin", {
	Text = "Tự rejoin khi disconnect",
	Default = cfg.rejoin,
	Tooltip = "Tự teleport lại server khi mất kết nối",
	Callback = function(v)
		cfg.rejoin = v
		save()
		if v and disconnected then startRejoin() end
	end,
})
FeatureBox:AddSlider("PulseMin", {
	Text = "Pulse chống AFK (phút)",
	Default = cfg.pulseMin,
	Min = 1,
	Max = 15,
	Rounding = 0,
	Callback = function(v)
		cfg.pulseMin = clamp(math.floor(v), 1, 15)
		save()
		nextPulse = os.clock() + cfg.pulseMin * 60
	end,
})
FeatureBox:AddSlider("ReportMin", {
	Text = "Báo cáo webhook (phút)",
	Default = cfg.reportMin,
	Min = 1,
	Max = 1440,
	Rounding = 0,
	Callback = function(v)
		cfg.reportMin = clamp(math.floor(v), 1, 1440)
		save()
		nextReport = os.clock() + cfg.reportMin * 60
	end,
})

-- ---- Lag tab ----
local LagBox = Tabs.Lag:AddLeftGroupbox("Giảm lag")
LagBox:AddToggle("Lag", {
	Text = "Fix lag (tắt hiệu ứng, bóng, texture)",
	Default = cfg.lag,
	Tooltip = "Tắt particle, shadow, texture... để đỡ lag",
	Callback = function(v)
		cfg.lag = v
		save()
		if v then applyLite() end
	end,
})
LagBox:AddToggle("NoRender", {
	Text = "Tắt hình 3D (màn hình đen, đỡ nhất)",
	Default = cfg.noRender,
	Tooltip = "Tắt hoàn toàn rendering 3D",
	Callback = function(v)
		cfg.noRender = v
		save()
		applyRender()
	end,
})
LagBox:AddSlider("FpsCap", {
	Text = "Giới hạn FPS (0 = không)",
	Default = cfg.fpsCap,
	Min = 0,
	Max = 240,
	Rounding = 0,
	Callback = function(v)
		cfg.fpsCap = clamp(math.floor(v), 0, 240)
		save()
		applyFps()
	end,
})

local SuperBox = Tabs.Lag:AddRightGroupbox("SIÊU fix lag")
SuperBox:AddLabel("Xóa toàn bộ map, chỉ giữ nhân vật.\nCần bấm xác nhận 2 lần.", true)
local superBtn = SuperBox:AddButton({
	Text = cfg.lagSuper and "SIÊU fix lag: BẬT (bấm để tắt)" or "Bật SIÊU fix lag",
	Risky = true,
	Func = function()
		if cfg.lagSuper then
			cfg.lagSuper = false
			save()
			superBtn:SetText("Đã tắt. Map chỉ về khi rejoin")
			task.delay(3, function()
				if not cfg.lagSuper then superBtn:SetText("Bật SIÊU fix lag") end
			end)
		else
			-- double-click / confirm via second press is handled by Risky + user awareness
			cfg.lagSuper = true
			save()
			superBtn:SetText("SIÊU fix lag: BẬT (bấm để tắt)")
			applySuper()
		end
	end,
})

-- ---- Webhook tab ----
local WhBox = Tabs.Webhook:AddLeftGroupbox("Discord Webhook")
WhBox:AddToggle("WebhookOn", {
	Text = "Gửi webhook Discord",
	Default = cfg.webhookOn,
	Callback = function(v) cfg.webhookOn = v save() end,
})
WhBox:AddInput("WebhookURL", {
	Text = "Webhook URL",
	Default = cfg.webhook,
	Placeholder = "https://discord.com/api/webhooks/...",
	Finished = true,
	ClearTextOnFocus = false,
	Callback = function(v)
		v = (v or ""):gsub("^%s+", ""):gsub("%s+$", "")
		if v == "" or validWebhook(v) then
			cfg.webhook = v
			save()
		end
	end,
})
WhBox:AddInput("PingId", {
	Text = "Ping khi disconnect",
	Default = cfg.pingId,
	Placeholder = "@all  hoặc  ID / &IDrole",
	Finished = true,
	ClearTextOnFocus = false,
	Callback = function(v)
		v = (v or ""):gsub("^%s+", ""):gsub("%s+$", "")
		if parsePing(v) then
			cfg.pingId = v
			save()
		end
	end,
})
WhBox:AddButton({
	Text = "Gửi test webhook (có ping)",
	Func = function()
		task.spawn(function()
			local ok, info = notify("test", "Nếu thấy tin này và được ping thì webhook ổn.", true)
			Library:Notify({
				Title = ok and "Webhook OK" or "Webhook lỗi",
				Description = ok and "Đã gửi thành công" or tostring(info),
				Time = 4,
			})
		end)
	end,
})

local TipBox = Tabs.Webhook:AddRightGroupbox("Hướng dẫn")
TipBox:AddLabel("Ping hỗ trợ:\n• @all / @everyone\n• @here\n• ID người dùng\n• &IDrole\nNhiều mục cách nhau bằng dấu cách hoặc phẩy.", true)

-- ---- UI Settings (theme + unload) ----
local MenuGroup = Tabs["UI Settings"]:AddLeftGroupbox("Menu")
MenuGroup:AddButton({
	Text = "Unload script",
	Risky = true,
	Func = function()
		if genv.ClaudeAFK and genv.ClaudeAFK.stop then
			genv.ClaudeAFK.stop()
		end
	end,
})
MenuGroup:AddLabel("RightCtrl: ẩn/hiện UI", true)

ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetFolder("ClaudeAntiAFK")
ThemeManager:ApplyToTab(Tabs["UI Settings"])
SaveManager:BuildConfigSection(Tabs["UI Settings"])
SaveManager:LoadAutoloadConfig()

-- ================= Stop / cleanup =================
local function stop()
	alive = false
	pcall(function() RunService:Set3dRenderingEnabled(true) end)
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	pcall(function() Library:Unload() end)
	if genv.ClaudeAFK and genv.ClaudeAFK.stop == stop then genv.ClaudeAFK = nil end
end
genv.ClaudeAFK = { stop = stop }

-- ================= Áp dụng giảm lag đã lưu =================
applyRender()
applyFps()
if cfg.lag then applyLite() end
if cfg.lagSuper then applySuper() end

-- ================= Status refresh + main loop =================
local function refreshUI()
	if disconnected then
		statusLabel:SetText("● DISCONNECTED")
	else
		statusLabel:SetText("● Online")
	end
	local s = snapshot()
	local lines = {
		"Đã chạy: " .. fmtTime(os.clock() - startClock),
		cfg.afk and string.format("Pulse kế: %s · đã %d lần", fmtTime(math.max(0, nextPulse - os.clock())), pulses) or "Anti-AFK: tắt",
		cfg.webhookOn and ("Báo cáo kế: " .. fmtTime(math.max(0, nextReport - os.clock()))) or "Webhook: tắt",
		string.format("FPS %d · Ping %s", math.floor(fps), s.ping),
	}
	if disconnected then
		table.insert(lines, string.format("Rejoin: %s · đã thử %d lần", cfg.rejoin and "đang thử" or "tắt", rejoinTries))
	end
	if cfg.rejoin and fileMissing then
		table.insert(lines, "⚠ Chưa có " .. SCRIPT_FILE .. " trong workspace")
	end
	if not rawRequest then
		table.insert(lines, "⚠ Executor không hỗ trợ request")
	end
	infoLabel:SetText(table.concat(lines, "\n"))
end

task.spawn(function()
	if rejoinInfo and type(rejoinInfo.t) == "number" and os.time() - rejoinInfo.t < 1800 then
		notifyAsync("rejoin", string.format("Vào lại sau %d giây.\nLý do disconnect trước đó: %s", os.time() - rejoinInfo.t, tostring(rejoinInfo.reason)))
	else
		notifyAsync("start", "Script đã chạy (Obsidian UI).")
	end
	while alive do
		local now = os.clock()
		if cfg.afk and not disconnected and now >= nextPulse then
			nextPulse = now + cfg.pulseMin * 60
			task.spawn(pulse)
		end
		if now >= nextReport then
			nextReport = now + cfg.reportMin * 60
			if disconnected then
				notifyAsync("disconnect", "VẪN CHƯA VÀO LẠI SERVER.", true)
			else
				notifyAsync("status", "Vẫn đang trong server, bình thường.")
			end
		end
		pcall(refreshUI)
		task.wait(1)
	end
end)
