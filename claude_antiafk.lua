--[[
	Claude Anti-AFK
	- Chống kick idle: giả thao tác mỗi N phút (mặc định 10)
	- Tự rejoin khi disconnect (có nút bật/tắt)
	- Webhook Discord: báo cáo định kỳ khi còn trong server, ping khi disconnect
	- Fix lag (nhẹ) và SIÊU fix lag (xóa hết map, chỉ giữ nhân vật)
	Chạy: loadstring(game:HttpGet("https://raw.githubusercontent.com/thientranduc214-collab/utd/main/claude_antiafk.lua"))()
	LƯU SCRIPT NÀY THÀNH:  workspace/claude_antiafk.lua
	(để sau khi rejoin script tự chạy lại; hoặc điền SCRIPT_URL bên dưới)
]]

local SCRIPT_FILE = "claude_antiafk.lua"
local SCRIPT_URL = "https://raw.githubusercontent.com/thientranduc214-collab/utd/main/claude_antiafk.lua" -- dùng khi workspace không có file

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
local cfg = { afk = true, rejoin = true, webhookOn = true, webhook = "", pingId = "", pulseMin = 10, reportMin = 10,
	lag = false, lagSuper = false, noRender = false, fpsCap = 0 }
pcall(function()
	if isfile and isfile(CFG_FILE) then
		for k, v in pairs(Http:JSONDecode(readfile(CFG_FILE))) do
			if cfg[k] ~= nil and type(v) == type(cfg[k]) then cfg[k] = v end
		end
	end
end)
local function save() pcall(function() writefile(CFG_FILE, Http:JSONEncode(cfg)) end) end
local function clamp(n, lo, hi) return math.max(lo, math.min(hi, n)) end
cfg.pulseMin = clamp(cfg.pulseMin, 1, 15) -- Roblox kick sau 20 phút idle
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

-- xóa mọi thứ trừ camera, terrain và nhân vật của mình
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
		-- neo nhân vật trước, không thì rơi xuống void và chết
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
			-- giữ Folder/Model rỗng (nhân vật có thể được thêm vào đó sau); xóa mọi thứ còn lại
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

-- Ping: "@all", "@here", ID người dùng, "&IDrole". Nhiều mục cách nhau bằng dấu cách hoặc phẩy.
-- Webhook không tìm được người theo tên, bắt buộc dùng ID.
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
		footer = { text = "Claude Anti-AFK" },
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

-- ================= UI =================
local BG, PANEL = Color3.fromRGB(24, 24, 28), Color3.fromRGB(38, 38, 44)
local TEXT, MUTED = Color3.fromRGB(236, 236, 240), Color3.fromRGB(150, 150, 160)
local ACCENT, OFF = Color3.fromRGB(217, 119, 87), Color3.fromRGB(72, 72, 80)
local GREEN, RED = Color3.fromRGB(87, 242, 135), Color3.fromRGB(237, 66, 69)

local function mk(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end
local function corner(o, r) mk("UICorner", { CornerRadius = UDim.new(0, r) }, o) end
local function label(parent, text, size, color, bold)
	return mk("TextLabel", {
		BackgroundTransparency = 1, Text = text, TextSize = size, TextColor3 = color,
		Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham, TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
end

for _, p in ipairs({ lp:FindFirstChildOfClass("PlayerGui"), game:GetService("CoreGui") }) do
	pcall(function() local old = p:FindFirstChild("ClaudeAFK") if old then old:Destroy() end end)
end
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "ClaudeAFK", false, 999
if not pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end) then
	gui.Parent = lp:WaitForChild("PlayerGui")
end

local function stop()
	alive = false
	pcall(function() RunService:Set3dRenderingEnabled(true) end)
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	pcall(function() gui:Destroy() end)
	if genv.ClaudeAFK and genv.ClaudeAFK.stop == stop then genv.ClaudeAFK = nil end
end
genv.ClaudeAFK = { stop = stop }

local main = mk("Frame", { Position = UDim2.fromOffset(20, 60), Size = UDim2.fromOffset(270, 300), BackgroundColor3 = BG, BorderSizePixel = 0 }, gui)
corner(main, 10)
mk("UIStroke", { Color = ACCENT, Transparency = 0.5, Thickness = 1 }, main)
mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, main)

local bar = mk("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = PANEL, BorderSizePixel = 0, LayoutOrder = 1 }, main)
corner(bar, 10)
local title = label(bar, "Claude Anti-AFK", 13, TEXT, true)
title.Position, title.Size = UDim2.fromOffset(10, 0), UDim2.new(1, -70, 1, 0)

local function barButton(text, x, cb)
	local b = mk("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, x, 0.5, 0), Size = UDim2.fromOffset(24, 22), BackgroundTransparency = 1, Text = text, TextSize = 14, TextColor3 = MUTED, Font = Enum.Font.GothamBold }, bar)
	bind(b.Activated:Connect(cb))
	return b
end

local body = mk("ScrollingFrame", {
	Size = UDim2.new(1, 0, 0, 200), BackgroundTransparency = 1, BorderSizePixel = 0, LayoutOrder = 2,
	CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
	ScrollBarThickness = 4, ScrollBarImageColor3 = ACCENT, ElasticBehavior = Enum.ElasticBehavior.Never,
}, main)
mk("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, body)
local bodyLayout = mk("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, body)

barButton("✕", -4, stop)
-- vừa màn hình: điện thoại thì cuộn được, không tràn ra ngoài
local touch = UIS.TouchEnabled and not UIS.KeyboardEnabled
local ROW = touch and 36 or 26
local function fit()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(800, 600)
	local w = math.min(touch and 300 or 270, vp.X - 16)
	local h = 30
	if body.Visible then
		local content = bodyLayout.AbsoluteContentSize.Y + 18
		local bodyH = math.min(content, math.max(110, vp.Y * 0.85 - 40))
		body.Size = UDim2.new(1, 0, 0, bodyH)
		h = 30 + bodyH
	end
	main.Size = UDim2.fromOffset(w, h)
	local p = main.Position
	main.Position = UDim2.fromOffset(clamp(p.X.Offset, 4, math.max(4, vp.X - w - 4)), clamp(p.Y.Offset, 4, math.max(4, vp.Y - h - 4)))
end
bind(bodyLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit))
pcall(function() bind(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)) end)
barButton("—", -28, function()
	body.Visible = not body.Visible
	fit()
end)

-- kéo thả
do
	local dragging, startPos, startFrame
	bind(bar.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging, startPos, startFrame = true, i.Position, main.Position
		end
	end))
	bind(UIS.InputChanged:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - startPos
			main.Position = UDim2.new(startFrame.X.Scale, startFrame.X.Offset + d.X, startFrame.Y.Scale, startFrame.Y.Offset + d.Y)
		end
	end))
	bind(UIS.InputEnded:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
	end))
	bind(UIS.InputBegan:Connect(function(i, gpe)
		if not gpe and i.KeyCode == Enum.KeyCode.RightControl then main.Visible = not main.Visible end
	end))
end

local stateLbl = label(body, "", 13, GREEN, true)
stateLbl.Size, stateLbl.LayoutOrder = UDim2.new(1, 0, 0, 18), 1
local infoLbl = label(body, "", 12, MUTED, false)
infoLbl.Size, infoLbl.AutomaticSize, infoLbl.TextWrapped, infoLbl.LayoutOrder = UDim2.new(1, 0, 0, 0), Enum.AutomaticSize.Y, true, 2

local order = 2
local function nextOrder() order += 1 return order end

local function toggle(text, key, onChange)
	local row = mk("Frame", { Size = UDim2.new(1, 0, 0, ROW), BackgroundTransparency = 1, LayoutOrder = nextOrder() }, body)
	local l = label(row, text, 13, TEXT, false)
	l.Size = UDim2.new(1, -50, 1, 0)
	local sw = mk("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(38, 20), Text = "", AutoButtonColor = false }, row)
	corner(sw, 10)
	local knob = mk("Frame", { Size = UDim2.fromOffset(16, 16), BackgroundColor3 = Color3.new(1, 1, 1) }, sw)
	corner(knob, 8)
	local function render()
		sw.BackgroundColor3 = cfg[key] and ACCENT or OFF
		knob.Position = cfg[key] and UDim2.new(1, -18, 0.5, -8) or UDim2.new(0, 2, 0.5, -8)
	end
	render()
	bind(sw.Activated:Connect(function()
		cfg[key] = not cfg[key]
		render()
		save()
		if onChange then onChange(cfg[key]) end
	end))
end

local function numeric(text, key, lo, hi, onChange)
	local row = mk("Frame", { Size = UDim2.new(1, 0, 0, ROW), BackgroundTransparency = 1, LayoutOrder = nextOrder() }, body)
	local l = label(row, text, 13, TEXT, false)
	l.Size = UDim2.new(1, -70, 1, 0)
	local tb = mk("TextBox", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(64, ROW - 2), BackgroundColor3 = PANEL, Text = tostring(cfg[key]), TextColor3 = TEXT, TextSize = 13, Font = Enum.Font.Gotham, ClearTextOnFocus = false }, row)
	corner(tb, 6)
	bind(tb.FocusLost:Connect(function()
		local n = tonumber(tb.Text)
		if n then cfg[key] = clamp(math.floor(n), lo, hi) end
		tb.Text = tostring(cfg[key])
		save()
		onChange()
	end))
end

local function mask(s) return s == "" and "" or ("••••" .. s:sub(-6)) end
local function stacked(text, key, placeholder, secret, normalize)
	local holder = mk("Frame", { Size = UDim2.new(1, 0, 0, ROW + 18), BackgroundTransparency = 1, LayoutOrder = nextOrder() }, body)
	local l = label(holder, text, 11, MUTED, false)
	l.Size = UDim2.new(1, 0, 0, 14)
	local tb = mk("TextBox", { Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, 0, 0, ROW), BackgroundColor3 = PANEL, Text = "", PlaceholderText = placeholder, PlaceholderColor3 = MUTED, TextColor3 = TEXT, TextSize = 12, Font = Enum.Font.Gotham, ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd }, holder)
	corner(tb, 6)
	mk("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, tb)
	local function show() tb.Text = secret and mask(cfg[key]) or cfg[key] end
	show()
	bind(tb.Focused:Connect(function() tb.Text = cfg[key] end))
	bind(tb.FocusLost:Connect(function()
		local v = (tb.Text:gsub("^%s+", ""):gsub("%s+$", ""))
		local fixed = normalize(v)
		if fixed ~= nil then cfg[key] = fixed save() end
		show()
	end))
end

toggle("Anti-AFK", "afk", function(on) if on then nextPulse = os.clock() + cfg.pulseMin * 60 end end)
toggle("Tự rejoin khi disconnect", "rejoin", function(on) if on and disconnected then startRejoin() end end)
toggle("Gửi webhook Discord", "webhookOn")
toggle("Fix lag (tắt hiệu ứng, bóng, texture)", "lag", function(on) if on then applyLite() end end)
toggle("Tắt hình 3D (màn hình đen, đỡ nhất)", "noRender", applyRender)
numeric("Giới hạn FPS (0 = không)", "fpsCap", 0, 240, applyFps)

local superBtn = mk("TextButton", { Size = UDim2.new(1, 0, 0, ROW + 4), Text = "", TextColor3 = Color3.new(1, 1, 1), TextSize = 12, Font = Enum.Font.GothamBold, LayoutOrder = nextOrder() }, body)
corner(superBtn, 6)
local superConfirm = 0
local function renderSuper()
	superBtn.BackgroundColor3 = cfg.lagSuper and RED or PANEL
	superBtn.Text = cfg.lagSuper and "SIÊU fix lag: BẬT (bấm để tắt)" or "SIÊU fix lag: xóa hết, chỉ giữ nhân vật"
end
renderSuper()
bind(superBtn.Activated:Connect(function()
	if cfg.lagSuper then
		cfg.lagSuper = false
		save()
		renderSuper()
		superBtn.Text = "Đã tắt. Map đã xóa chỉ về lại khi rejoin"
		task.delay(4, renderSuper)
	elseif os.clock() - superConfirm < 4 then
		cfg.lagSuper = true
		save()
		renderSuper()
		applySuper()
	else
		superConfirm = os.clock()
		superBtn.BackgroundColor3 = ACCENT
		superBtn.Text = "BẤM LẠI ĐỂ XÁC NHẬN (xóa cả map!)"
		task.delay(4, function() if not cfg.lagSuper and os.clock() - superConfirm >= 4 then renderSuper() end end)
	end
end))
numeric("Pulse chống AFK (phút)", "pulseMin", 1, 15, function() nextPulse = os.clock() + cfg.pulseMin * 60 end)
numeric("Báo cáo webhook (phút)", "reportMin", 1, 1440, function() nextReport = os.clock() + cfg.reportMin * 60 end)
stacked("Webhook URL", "webhook", "https://discord.com/api/webhooks/...", true, function(v)
	if v == "" or validWebhook(v) then return v end
end)
stacked("Ping khi disconnect: @all, @here, ID, &IDrole", "pingId", "@all  hoặc  123456789012345678 ...", false, function(v)
	if parsePing(v) then return v end
end)

local testBtn = mk("TextButton", { Size = UDim2.new(1, 0, 0, ROW + 4), BackgroundColor3 = ACCENT, Text = "Gửi test webhook (có ping)", TextColor3 = Color3.new(1, 1, 1), TextSize = 13, Font = Enum.Font.GothamBold, AutoButtonColor = true, LayoutOrder = nextOrder() }, body)
corner(testBtn, 6)
local testing = false
bind(testBtn.Activated:Connect(function()
	if testing then return end
	testing = true
	testBtn.Text = "Đang gửi..."
	task.spawn(function()
		local ok, info = notify("test", "Nếu thấy tin này và được ping thì webhook ổn.", true)
		testBtn.Text = ok and "✓ Đã gửi" or ("✗ " .. tostring(info):sub(1, 30))
		task.wait(2.5)
		testBtn.Text = "Gửi test webhook (có ping)"
		testing = false
	end)
end))

local hint = label(body, touch and "Kéo thanh trên để di chuyển · bấm — để thu gọn · vuốt để cuộn" or "RightCtrl: ẩn/hiện · kéo thanh trên để di chuyển", 10, MUTED, false)
hint.Size, hint.LayoutOrder, hint.TextWrapped = UDim2.new(1, 0, 0, touch and 26 or 12), nextOrder(), true

local function refreshUI()
	if disconnected then
		stateLbl.Text, stateLbl.TextColor3 = "● DISCONNECTED", RED
	else
		stateLbl.Text, stateLbl.TextColor3 = "● Online", GREEN
	end
	local s = snapshot()
	local lines = {
		"Đã chạy: " .. fmtTime(os.clock() - startClock),
		cfg.afk and string.format("Pulse kế: %s · đã %d lần", fmtTime(nextPulse - os.clock()), pulses) or "Anti-AFK: tắt",
		cfg.webhookOn and ("Báo cáo kế: " .. fmtTime(nextReport - os.clock())) or "Webhook: tắt",
		string.format("FPS %d · Ping %s", math.floor(fps), s.ping),
	}
	if disconnected then
		table.insert(lines, string.format("Rejoin: %s · đã thử %d lần", cfg.rejoin and "đang thử" or "tắt", rejoinTries))
	end
	if cfg.rejoin and fileMissing then
		table.insert(lines, "⚠ Chưa có " .. SCRIPT_FILE .. " trong workspace: rejoin xong script sẽ không tự chạy lại")
	end
	if not rawRequest then table.insert(lines, "⚠ Executor không hỗ trợ request: webhook không gửi được") end
	infoLbl.Text = table.concat(lines, "\n")
end

fit()

-- ================= Áp dụng giảm lag đã lưu =================
applyRender()
applyFps()
if cfg.lag then applyLite() end
if cfg.lagSuper then applySuper() end

-- ================= Main loop =================
task.spawn(function()
	if rejoinInfo and type(rejoinInfo.t) == "number" and os.time() - rejoinInfo.t < 1800 then
		notifyAsync("rejoin", string.format("Vào lại sau %d giây.\nLý do disconnect trước đó: %s", os.time() - rejoinInfo.t, tostring(rejoinInfo.reason)))
	else
		notifyAsync("start", "Script đã chạy.")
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
