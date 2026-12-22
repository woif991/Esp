-- LocalScript: đặt trong StarterPlayer > StarterPlayerScripts
-- Phím tắt: RightShift mở/đóng | F bật/tắt bay (Space lên, Q xuống)
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local StarterPlayer = game:GetService("StarterPlayer")
local me = Players.LocalPlayer

-- Thêm UserId của admin vào đây
local ADMIN_IDS = { [11207338440] = true }
local isOwner = game.CreatorType == Enum.CreatorType.User and me.UserId == game.CreatorId
if not (ADMIN_IDS[me.UserId] or isOwner) then return end

local rgb = Color3.fromRGB
local BG, SURFACE, ACCENT = rgb(20, 24, 36), rgb(33, 39, 56), rgb(255, 176, 46)
local TEXT, MUTED, DANGER = rgb(236, 240, 248), rgb(132, 142, 166), rgb(232, 84, 84)
local COLORS = {
	rgb(255, 70, 70), rgb(70, 220, 110), rgb(70, 160, 255),
	rgb(255, 215, 50), rgb(190, 100, 255), rgb(255, 255, 255),
}
local state = {
	npc = false, player = false, names = true, health = false, distance = false, walls = true,
	npcColor = COLORS[1], playerColor = COLORS[2], modelColor = nil,
	fly = false, noclip = false, infJump = false, clickTp = false, bright = false,
	flySpeed = 60, volume = 0.5, teamColor = false,
}

local function character()
	local char = me.Character
	if not char then return end
	return char, char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("HumanoidRootPart")
end

---------------- ESP ----------------
local humanoids = {}
local function track(obj)
	if obj:IsA("Humanoid") then humanoids[obj] = true end
end
for _, obj in ipairs(workspace:GetDescendants()) do track(obj) end
workspace.DescendantAdded:Connect(track)

local function apply(hum, myRoot)
	local model = hum.Parent
	if not model or not model:IsA("Model") then return end
	local plr = Players:GetPlayerFromCharacter(model)
	if plr == me then return end

	local on, color = state.npc, state.npcColor
	if plr then
		on, color = state.player, state.playerColor
		if state.teamColor and not plr.Neutral then color = plr.TeamColor.Color end
	end

	local hl = model:FindFirstChild("AdminHL_v2")
	if on then
		if not hl then
			hl = Instance.new("Highlight")
			hl.Name = "AdminHL_v2"
			hl.FillTransparency = 0.6
			hl.Parent = model
		end
		hl.FillColor, hl.OutlineColor = color, color
		hl.DepthMode = state.walls and Enum.HighlightDepthMode.AlwaysOnTop
			or Enum.HighlightDepthMode.Occluded
	elseif hl then
		hl:Destroy()
	end

	local head = model:FindFirstChild("Head")
	if not head then return end
	local lines = {}
	if state.names then table.insert(lines, plr and plr.DisplayName or model.Name) end
	local info = {}
	if state.health then table.insert(info, math.floor(hum.Health) .. " HP") end
	if state.distance and myRoot then
		table.insert(info, math.floor((head.Position - myRoot.Position).Magnitude) .. " studs")
	end
	if #info > 0 then table.insert(lines, table.concat(info, "  |  ")) end

	local tag = head:FindFirstChild("AdminTag_v2")
	if on and #lines > 0 then
		if not tag then
			tag = Instance.new("BillboardGui")
			tag.Name = "AdminTag_v2"
			tag.Size = UDim2.fromOffset(180, 34)
			tag.StudsOffset = Vector3.new(0, 2.5, 0)
			tag.AlwaysOnTop = true
			local t = Instance.new("TextLabel")
			t.Name = "Text"
			t.Size = UDim2.fromScale(1, 1)
			t.BackgroundTransparency = 1
			t.Font = Enum.Font.GothamBold
			t.TextSize = 13
			t.TextStrokeTransparency = 0.2
			t.Parent = tag
			tag.Parent = head
		end
		tag.Text.Text = table.concat(lines, "\n")
		tag.Text.TextColor3 = color
	elseif tag then
		tag:Destroy()
	end
end

local refreshModels -- gán ở phần TAB MODEL
local function refresh()
	local _, _, myRoot = character()
	for hum in pairs(humanoids) do
		if hum:IsDescendantOf(workspace) then apply(hum, myRoot)
		else humanoids[hum] = nil end
	end
	if refreshModels then refreshModels() end
end

---------------- KHUNG GIAO DIỆN ----------------
local function make(class, parent, props)
	local o = Instance.new(class)
	if o:IsA("GuiObject") then o.BorderSizePixel = 0 end
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end
local function round(o, r)
	make("UICorner", o, { CornerRadius = UDim.new(0, r or 8) })
	return o
end
local function tween(o, time, props, style)
	TweenService:Create(o, TweenInfo.new(time, style or Enum.EasingStyle.Quint), props):Play()
end

-- Âm thanh có sẵn của Roblox, có thể thay bằng rbxassetid:// của bạn
local sounds = {}
for name, info in pairs({
	click = { "rbxasset://sounds/clickfast.wav", 1 },
	open = { "rbxasset://sounds/electronicpingshort.wav", 1.3 },
	close = { "rbxasset://sounds/electronicpingshort.wav", 0.8 },
	toast = { "rbxasset://sounds/electronicpingshort.wav", 1.7 },
}) do
	sounds[name] = make("Sound", nil, { SoundId = info[1], PlaybackSpeed = info[2] })
end
local function play(name)
	if state.volume <= 0 then return end
	sounds[name].Volume = state.volume * (name == "click" and 1 or 0.4)
	game:GetService("SoundService"):PlayLocalSound(sounds[name])
end
local function label(parent, text, props)
	local l = make("TextLabel", parent, {
		Text = text, BackgroundTransparency = 1, TextColor3 = TEXT, Font = Enum.Font.GothamMedium,
		TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left,
	})
	for k, v in pairs(props or {}) do l[k] = v end
	return l
end
local function button(parent, text, props)
	local b = make("TextButton", parent, {
		Text = text, BackgroundColor3 = SURFACE, TextColor3 = TEXT,
		Font = Enum.Font.GothamBold, TextSize = 13,
	})
	for k, v in pairs(props or {}) do b[k] = v end
	return round(b)
end

local gui = make("ScreenGui", me:WaitForChild("PlayerGui"), { Name = "AdminGui", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
local frame = round(make("Frame", gui, {
	Size = UDim2.fromOffset(340, 390), Position = UDim2.fromScale(0.5, 0.5),
	AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = BG, Active = true,
}), 14)
make("UIStroke", frame, { Color = ACCENT, Transparency = 0.6, Thickness = 1.5 })
local scale = make("UIScale", frame, {})
local view = workspace.CurrentCamera.ViewportSize
local targetScale
scale.Scale = math.clamp(math.min(view.X / 380, view.Y / 440), 0.6, 1)
targetScale = scale.Scale

local title = label(frame, "Bảng quản trị", {
	Position = UDim2.fromOffset(52, 0), Size = UDim2.new(1, -126, 0, 46),
	Font = Enum.Font.GothamBlack, TextSize = 18, Active = true,
})
local close = button(frame, "X", { Position = UDim2.new(1, -38, 0, 10), Size = UDim2.fromOffset(28, 26) })
local open = button(gui, "Admin", {
	Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(72, 32),
	BackgroundColor3 = ACCENT, TextColor3 = BG, Visible = false,
})
local toastLabel = round(label(gui, "", {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -90),
	Size = UDim2.fromOffset(280, 34), BackgroundColor3 = SURFACE, BackgroundTransparency = 0,
	TextXAlignment = Enum.TextXAlignment.Center, Visible = false,
}))
local toastId = 0
local function toast(msg)
	toastId += 1
	local id = toastId
	toastLabel.Text, toastLabel.Visible = msg, true
	toastLabel.Position = UDim2.new(0.5, 0, 1, -40)
	tween(toastLabel, 0.35, { Position = UDim2.new(0.5, 0, 1, -90) }, Enum.EasingStyle.Back)
	play("toast")
	task.delay(2, function()
		if id == toastId then toastLabel.Visible = false end
	end)
end

local openId = 0
local function setOpen(v)
	openId += 1
	local id = openId
	play(v and "open" or "close")
	if v then
		frame.Visible, open.Visible = true, false
		scale.Scale = targetScale * 0.6
		tween(scale, 0.4, { Scale = targetScale }, Enum.EasingStyle.Back)
	else
		tween(scale, 0.18, { Scale = targetScale * 0.6 })
		task.delay(0.15, function()
			if id == openId then frame.Visible, open.Visible = false, true end
		end)
	end
end
close.Activated:Connect(function() setOpen(false) end)
open.Activated:Connect(function() setOpen(true) end)
frame.Visible, open.Visible = false, true -- đóng sẵn, chỉ hiện nút Admin

---------------- TAB ----------------
local pages, tabs = {}, {}
local function selectTab(name)
	for n, page in pairs(pages) do
		page.Visible = n == name
		if n == name then
			page.Position = UDim2.fromOffset(40, 88)
			tween(page, 0.3, { Position = UDim2.fromOffset(12, 88) })
		end
		if not tabs[n] then continue end
		tabs[n].BackgroundColor3 = n == name and ACCENT or SURFACE
		tabs[n].TextColor3 = n == name and BG or MUTED
	end
end
for i, name in ipairs({ "Định vị", "Nhân vật", "Người chơi", "Model" }) do
	tabs[name] = button(frame, name, {
		Position = UDim2.fromOffset(12 + (i - 1) * 80, 48), Size = UDim2.fromOffset(76, 30),
	})
	pages[name] = make("ScrollingFrame", frame, {
		Position = UDim2.fromOffset(12, 88), Size = UDim2.new(1, -24, 1, -100),
		BackgroundTransparency = 1, ScrollBarThickness = 3, ScrollBarImageColor3 = ACCENT,
		AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(),
	})
	make("UIListLayout", pages[name], { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })
	tabs[name].Activated:Connect(function() selectTab(name) end)
end

---------------- THÀNH PHẦN ----------------
local order = 0
local function row(page, height)
	order += 1
	return round(make("Frame", page, {
		Size = UDim2.new(1, -6, 0, height), BackgroundColor3 = SURFACE, LayoutOrder = order,
	}))
end

local setters = {}
local function toggle(page, text, key, onChange)
	local r = row(page, 34)
	label(r, text, { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -70, 1, 0) })
	local track_ = round(make("Frame", r, {
		Position = UDim2.new(1, -52, 0.5, -10), Size = UDim2.fromOffset(40, 20),
	}), 10)
	local knob = round(make("Frame", track_, { Size = UDim2.fromOffset(16, 16), BackgroundColor3 = TEXT }), 8)
	local function draw()
		tween(track_, 0.2, { BackgroundColor3 = state[key] and ACCENT or BG })
		TweenService:Create(knob, TweenInfo.new(0.15),
			{ Position = UDim2.fromOffset(state[key] and 22 or 2, 2) }):Play()
	end
	setters[key] = function(v)
		state[key] = v
		draw()
		if onChange then onChange(v) end
		refresh()
	end
	make("TextButton", r, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "" })
		.Activated:Connect(function() setters[key](not state[key]) end)
	draw()
end

local sliding
local function slider(page, text, min, max, start, onChange)
	local r = row(page, 48)
	local l = label(r, "", { Position = UDim2.fromOffset(12, 4), Size = UDim2.new(1, -24, 0, 20) })
	local bar = round(make("TextButton", r, {
		Text = "", AutoButtonColor = false, BackgroundColor3 = BG,
		Position = UDim2.fromOffset(12, 30), Size = UDim2.new(1, -24, 0, 10),
	}), 5)
	local fill = round(make("Frame", bar, { BackgroundColor3 = ACCENT }), 5)
	local function show(v)
		l.Text = text .. ": " .. v
		fill.Size = UDim2.fromScale(math.clamp((v - min) / (max - min), 0, 1), 1)
	end
	local function move(x)
		local a = math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
		local v = math.floor(min + (max - min) * a + 0.5)
		show(v)
		onChange(v)
	end
	bar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			sliding, page.ScrollingEnabled = move, false
			move(input.Position.X)
		end
	end)
	show(start)
	return show
end

local function palette(page, text, key)
	local r = row(page, 58)
	label(r, text, { Position = UDim2.fromOffset(12, 4), Size = UDim2.new(1, -24, 0, 20) })
	local marks = {}
	for i, c in ipairs(COLORS) do
		local b = button(r, "", {
			Position = UDim2.fromOffset(12 + (i - 1) * 49, 28), Size = UDim2.fromOffset(40, 22),
			BackgroundColor3 = c,
		})
		b:SetAttribute("Fixed", true) -- không đổi màu theo theme
		marks[i] = make("UIStroke", b, { Color = ACCENT, Thickness = 3, Enabled = state[key] == c })
		b.Activated:Connect(function()
			state[key] = c
			for j, m in ipairs(marks) do m.Enabled = j == i end
			refresh()
		end)
	end
	return r
end

---------------- TAB ĐỊNH VỊ ----------------
local esp = pages["Định vị"]
toggle(esp, "Hiện NPC", "npc")
toggle(esp, "Hiện người chơi", "player")
toggle(esp, "Hiện tên", "names")
toggle(esp, "Hiện máu", "health")
toggle(esp, "Hiện khoảng cách", "distance")
toggle(esp, "Nhìn xuyên tường", "walls")
local teamLock
toggle(esp, "Màu theo team", "teamColor", function(v)
	if teamLock then teamLock.Visible = v end
end)
palette(esp, "Màu NPC", "npcColor")
-- Lớp khóa phủ lên bảng màu người chơi khi đang dùng màu team
teamLock = round(make("TextButton", palette(esp, "Màu người chơi", "playerColor"), {
	Size = UDim2.fromScale(1, 1), ZIndex = 5, AutoButtonColor = false, Visible = false,
	BackgroundColor3 = SURFACE, BackgroundTransparency = 0.1,
	Text = "🔒 Đang dùng màu team", TextColor3 = MUTED, Font = Enum.Font.GothamBold, TextSize = 13,
}))

---------------- TAB NHÂN VẬT ----------------
local mine = pages["Nhân vật"]
local flyAtt, flyVel, flyGyro
local function stopFly()
	if flyAtt then
		flyVel:Destroy()
		flyGyro:Destroy()
		flyAtt:Destroy()
		flyAtt = nil
	end
	local _, hum = character()
	if hum then hum.AutoRotate = true end
end

local ghosted = {}
local savedLight
toggle(mine, "Bay (F)", "fly", function(v)
	if not v then stopFly() end
end)
local showFly = slider(mine, "Tốc độ bay", 10, 250, state.flySpeed, function(v) state.flySpeed = v end)
toggle(mine, "Đi xuyên vật thể", "noclip", function(v)
	if v then return end
	for part in pairs(ghosted) do part.CanCollide = true end
	table.clear(ghosted)
end)
toggle(mine, "Nhảy vô hạn", "infJump")
toggle(mine, "Ctrl + click để dịch chuyển", "clickTp")
toggle(mine, "Làm sáng bản đồ", "bright", function(v)
	if v and not savedLight then
		savedLight = {}
		for _, k in ipairs({ "Brightness", "ClockTime", "FogEnd", "GlobalShadows", "Ambient" }) do
			savedLight[k] = Lighting[k]
		end
		Lighting.Brightness, Lighting.ClockTime, Lighting.FogEnd = 2, 14, 100000
		Lighting.GlobalShadows, Lighting.Ambient = false, rgb(180, 180, 180)
	elseif not v and savedLight then
		for k, value in pairs(savedLight) do Lighting[k] = value end
		savedLight = nil
	end
end)

local function applyStats()
	local _, hum = character()
	if not hum then return end
	if state.walkSpeed then hum.WalkSpeed = state.walkSpeed end
	if state.jumpPower then
		hum.UseJumpPower = true
		hum.JumpPower = state.jumpPower
	end
end
local showWalk = slider(mine, "Tốc độ chạy", 0, 200, StarterPlayer.CharacterWalkSpeed, function(v)
	state.walkSpeed = v
	applyStats()
end)
local showJump = slider(mine, "Lực nhảy", 0, 300, StarterPlayer.CharacterJumpPower, function(v)
	state.jumpPower = v
	applyStats()
end)
local reset = button(row(mine, 34), "Khôi phục mặc định", { Size = UDim2.fromScale(1, 1) })
reset.Activated:Connect(function()
	for _, key in ipairs({ "fly", "noclip", "infJump", "clickTp", "bright" }) do setters[key](false) end
	state.walkSpeed, state.jumpPower, state.flySpeed = nil, nil, 60
	local _, hum = character()
	if hum then
		hum.WalkSpeed = StarterPlayer.CharacterWalkSpeed
		hum.JumpPower = StarterPlayer.CharacterJumpPower
		hum.JumpHeight = StarterPlayer.CharacterJumpHeight
		hum.UseJumpPower = StarterPlayer.CharacterUseJumpPower
	end
	showFly(60)
	showWalk(StarterPlayer.CharacterWalkSpeed)
	showJump(StarterPlayer.CharacterJumpPower)
	toast("Đã khôi phục mặc định")
end)

---------------- TAB NGƯỜI CHƠI ----------------
local list = pages["Người chơi"]
local search = round(make("TextBox", list, {
	Size = UDim2.new(1, -6, 0, 32), BackgroundColor3 = SURFACE, TextColor3 = TEXT,
	PlaceholderText = "Tìm theo tên...", PlaceholderColor3 = MUTED, Text = "",
	Font = Enum.Font.Gotham, TextSize = 14, ClearTextOnFocus = false,
}))
local rows, spectating = {}, nil

local popup = round(make("TextButton", frame, {
	Text = "", AutoButtonColor = false, Visible = false, ZIndex = 10,
	Position = UDim2.fromOffset(12, 88), Size = UDim2.new(1, -24, 1, -100), BackgroundColor3 = BG,
}))
local function copyField(name, y)
	label(popup, name, { Position = UDim2.fromOffset(10, y), Size = UDim2.new(1, -20, 0, 18), TextColor3 = MUTED })
	local box = round(make("TextBox", popup, {
		Position = UDim2.fromOffset(10, y + 22), Size = UDim2.new(1, -20, 0, 32), Text = "",
		BackgroundColor3 = SURFACE, TextColor3 = TEXT, Font = Enum.Font.Gotham, TextSize = 15,
		ClearTextOnFocus = false,
	}))
	local value = ""
	box.Focused:Connect(function()
		task.delay(0.1, function() -- bôi đen sẵn toàn bộ
			if box:IsFocused() then
				box.CursorPosition = #box.Text + 1
				box.SelectionStart = 1
			end
		end)
	end)
	box.FocusLost:Connect(function() box.Text = value end)
	return function(v) value, box.Text = v, v end, box
end
local setUser, userBox = copyField("Username", 8)
local setDisplay = copyField("Tên hiển thị", 68)
local setId = copyField("UserId", 128)
label(popup, "Bấm vào ô rồi nhấn Ctrl + C để chép", {
	Position = UDim2.fromOffset(10, 192), Size = UDim2.new(1, -20, 0, 20), TextColor3 = MUTED, TextSize = 12,
})
button(popup, "Đóng", { Position = UDim2.fromOffset(10, 220), Size = UDim2.new(1, -20, 0, 30) })
	.Activated:Connect(function() popup.Visible = false end)
list:GetPropertyChangedSignal("Visible"):Connect(function()
	if not list.Visible then popup.Visible = false end
end)
local function showCopy(p)
	setUser(p.Name)
	setDisplay(p.DisplayName)
	setId(tostring(p.UserId))
	popup.Visible = true
	if UIS.KeyboardEnabled then
		task.defer(function() userBox:CaptureFocus() end)
	end
end

local function rebuild(leaving)
	for _, r in ipairs(rows) do r:Destroy() end
	table.clear(rows)
	local q = search.Text:lower()
	local all = Players:GetPlayers()
	table.sort(all, function(a, b) return a.Name:lower() < b.Name:lower() end)
	for _, p in ipairs(all) do
		local full = (p.DisplayName .. " @" .. p.Name):lower()
		if p ~= me and p ~= leaving and full:find(q, 1, true) then
			local r = row(list, 36)
			table.insert(rows, r)
			label(r, p.DisplayName, {
				Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -192, 1, 0),
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			button(r, "Chép", {
				Position = UDim2.new(1, -178, 0, 5), Size = UDim2.fromOffset(48, 26), BackgroundColor3 = BG,
			}).Activated:Connect(function() showCopy(p) end)
			local tp = button(r, "Đến", {
				Position = UDim2.new(1, -124, 0, 5), Size = UDim2.fromOffset(54, 26), BackgroundColor3 = BG,
			})
			local watch = button(r, spectating == p and "Dừng" or "Xem", {
				Position = UDim2.new(1, -64, 0, 5), Size = UDim2.fromOffset(58, 26),
				BackgroundColor3 = spectating == p and DANGER or BG,
			})
			tp.Activated:Connect(function()
				local mychar = character()
				local target = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
				if mychar and target then
					local _, hum = character()
					if hum then hum.Sit = false end
					mychar:PivotTo(target.CFrame * CFrame.new(0, 0, 4))
					toast("Đã đến chỗ " .. p.DisplayName)
				else
					toast("Chưa tải được nhân vật này")
				end
			end)
			watch.Activated:Connect(function()
				spectating = spectating ~= p and p or nil
				if not spectating then
					local _, hum = character()
					if hum then workspace.CurrentCamera.CameraSubject = hum end
				end
				rebuild()
			end)
		end
	end
end
search:GetPropertyChangedSignal("Text"):Connect(rebuild)
Players.PlayerAdded:Connect(function() rebuild() end)
Players.PlayerRemoving:Connect(function(p)
	if spectating == p then
		spectating = nil
		local _, hum = character()
		if hum then workspace.CurrentCamera.CameraSubject = hum end
	end
	task.defer(rebuild, p)
end)
rebuild()
selectTab("Định vị")

---------------- TAB MODEL ----------------
local tree = pages["Model"]
local selected, expanded, modelHL, treeRows = {}, {}, {}, {}

local function isShown(o)
	if o:IsA("Model") then return not Players:GetPlayerFromCharacter(o) end
	return o:IsA("Folder") or (o:IsA("BasePart") and not o:IsA("Terrain"))
end

-- Tìm mọi object theo đường dẫn tên (các object trùng tên được gom chung)
local function find(path)
	local found = { workspace }
	for _, name in ipairs(path) do
		local nextList = {}
		for _, parent in ipairs(found) do
			for _, c in ipairs(parent:GetChildren()) do
				if c.Name == name and isShown(c) then table.insert(nextList, c) end
			end
		end
		found = nextList
	end
	return found
end

refreshModels = function()
	local wanted = {}
	local function want(o)
		if o:IsA("Folder") then -- Folder không highlight được, nên highlight các con
			for _, c in ipairs(o:GetChildren()) do
				if isShown(c) then want(c) end
			end
		else
			wanted[o] = true
		end
	end
	for _, path in pairs(selected) do
		for _, o in ipairs(find(path)) do want(o) end
	end
	local count = 0
	for o, hl in pairs(modelHL) do
		if not wanted[o] or hl.Parent ~= o or o:FindFirstChild("AdminHL_v2") then
			hl:Destroy()
			modelHL[o] = nil
		else
			count += 1
		end
	end
	for o in pairs(wanted) do
		local hl = modelHL[o]
		if not hl and count < 200 and not o:FindFirstChild("AdminHL_v2") then
			hl = make("Highlight", o, { Name = "AdminModelHL", FillTransparency = 0.6 })
			modelHL[o] = hl
			count += 1
		end
		if hl then
			local color = state.modelColor or ACCENT -- chưa chọn màu thì theo theme
			hl.FillColor, hl.OutlineColor = color, color
			hl.DepthMode = state.walls and Enum.HighlightDepthMode.AlwaysOnTop
				or Enum.HighlightDepthMode.Occluded
		end
	end
end

local buildTree
local function drawLevel(parents, path, depth)
	local byName, names = {}, {}
	for _, parent in ipairs(parents) do
		for _, c in ipairs(parent:GetChildren()) do
			if isShown(c) then
				if not byName[c.Name] then
					byName[c.Name] = {}
					table.insert(names, c.Name)
				end
				table.insert(byName[c.Name], c)
			end
		end
	end
	table.sort(names)

	for _, name in ipairs(names) do
		local list = byName[name]
		local p = table.clone(path)
		table.insert(p, name)
		local key = table.concat(p, "\0")
		local hasKids = false
		for _, o in ipairs(list) do
			for _, c in ipairs(o:GetChildren()) do
				if isShown(c) then hasKids = true break end
			end
			if hasKids then break end
		end

		local r = row(tree, 30)
		table.insert(treeRows, r)
		local arrow = hasKids and (expanded[key] and "▼ " or "▶ ") or "    "
		local nameButton = button(r, arrow .. name .. (#list > 1 and " (" .. #list .. ")" or ""), {
			Position = UDim2.fromOffset(8 + math.min(depth, 6) * 14, 0),
			Size = UDim2.new(1, -66 - math.min(depth, 6) * 14, 1, 0),
			BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		nameButton.Activated:Connect(function()
			if not hasKids then return end
			expanded[key] = not expanded[key]
			buildTree()
		end)
		local light = button(r, selected[key] and "Bật" or "Tắt", {
			Position = UDim2.new(1, -52, 0, 3), Size = UDim2.fromOffset(46, 24),
			BackgroundColor3 = selected[key] and ACCENT or BG,
			TextColor3 = selected[key] and BG or MUTED,
		})
		light.Activated:Connect(function()
			selected[key] = not selected[key] and p or nil
			refreshModels()
			buildTree()
		end)

		if hasKids and expanded[key] then drawLevel(list, p, depth + 1) end
	end
end

buildTree = function()
	for _, r in ipairs(treeRows) do r:Destroy() end
	table.clear(treeRows)
	drawLevel({ workspace }, {}, 0)
end

palette(tree, "Màu model", "modelColor")
local bar = row(tree, 32)
button(bar, "Làm mới danh sách", { Size = UDim2.new(0.5, -3, 1, 0) }).Activated:Connect(function()
	buildTree()
end)
button(bar, "Tắt tất cả", { Position = UDim2.new(0.5, 3, 0, 0), Size = UDim2.new(0.5, -3, 1, 0) })
	.Activated:Connect(function()
		table.clear(selected)
		refreshModels()
		buildTree()
	end)
bar.BackgroundTransparency = 1
tabs["Model"].Activated:Connect(function() buildTree() end)

---------------- CÀI ĐẶT ----------------
-- Thứ tự màu: nền, ô, màu nhấn, chữ, chữ phụ
local THEMES = {
	{ "Cam đêm", { BG, SURFACE, ACCENT, TEXT, MUTED } },
	{ "Xanh dương", { rgb(16, 24, 40), rgb(28, 40, 64), rgb(70, 170, 255), rgb(236, 242, 250), rgb(130, 150, 180) } },
	{ "Tím", { rgb(24, 18, 38), rgb(40, 31, 60), rgb(178, 120, 255), rgb(242, 236, 250), rgb(150, 138, 175) } },
	{ "Hồng", { rgb(34, 18, 30), rgb(56, 30, 48), rgb(255, 105, 180), rgb(250, 236, 244), rgb(175, 135, 160) } },
	{ "Xanh lá", { rgb(14, 28, 24), rgb(24, 46, 38), rgb(70, 215, 140), rgb(234, 248, 240), rgb(128, 165, 148) } },
	{ "Sáng", { rgb(244, 246, 250), rgb(222, 227, 236), rgb(40, 100, 220), rgb(28, 34, 48), rgb(95, 105, 125) } },
}

local function applyTheme(colors)
	local old = { BG, SURFACE, ACCENT, TEXT, MUTED }
	local function swap(o, prop)
		for i, c in ipairs(old) do
			if o[prop]:ToHex() == c:ToHex() then
				o[prop] = colors[i]
				return
			end
		end
	end
	for _, o in ipairs(gui:GetDescendants()) do
		if o:IsA("GuiObject") and not o:GetAttribute("Fixed") then swap(o, "BackgroundColor3") end
		if o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox") then swap(o, "TextColor3") end
		if o:IsA("TextBox") then swap(o, "PlaceholderColor3") end
		if o:IsA("ScrollingFrame") then swap(o, "ScrollBarImageColor3") end
		if o:IsA("UIStroke") then swap(o, "Color") end
	end
	BG, SURFACE, ACCENT, TEXT, MUTED = table.unpack(colors)
	refreshModels()
end

local config = make("ScrollingFrame", frame, {
	Position = UDim2.fromOffset(12, 88), Size = UDim2.new(1, -24, 1, -100),
	BackgroundTransparency = 1, ScrollBarThickness = 3, ScrollBarImageColor3 = ACCENT,
	AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Visible = false,
})
make("UIListLayout", config, { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })
pages["Cài đặt"] = config
button(frame, "⚙", { Position = UDim2.new(1, -72, 0, 10), Size = UDim2.fromOffset(28, 26) })
	.Activated:Connect(function() selectTab("Cài đặt") end)

label(row(config, 28), "Màu chủ đề", { Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -12, 1, 0) })
for _, theme in ipairs(THEMES) do
	local r = row(config, 32)
	local b = button(r, theme[1], { Size = UDim2.fromScale(1, 1) })
	local dot = round(make("Frame", b, {
		Position = UDim2.new(0, 12, 0.5, -8), Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = theme[2][3],
	}), 8)
	dot:SetAttribute("Fixed", true)
	b.Activated:Connect(function() applyTheme(theme[2]) end)
end

local baseScale = scale.Scale
local sizeRow = row(config, 32)
sizeRow.BackgroundTransparency = 1
for i, option in ipairs({ { "Nhỏ", 0.85 }, { "Vừa", 1 }, { "Lớn", 1.15 } }) do
	button(sizeRow, option[1], {
		Position = UDim2.fromScale((i - 1) / 3, 0), Size = UDim2.new(1 / 3, -4, 1, 0),
	}).Activated:Connect(function() targetScale = baseScale * option[2]
		tween(scale, 0.3, { Scale = targetScale }, Enum.EasingStyle.Back)
	end)
end
slider(config, "Độ trong suốt nền (%)", 0, 60, 0, function(v) frame.BackgroundTransparency = v / 100 end)

---------------- HIỆU ỨNG ----------------
slider(config, "Âm lượng (%)", 0, 100, 50, function(v) state.volume = v / 100 end)

-- Nền chuyển sắc và viền sáng chạy vòng
make("UIGradient", frame, { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), rgb(170, 170, 195)) })
local border = frame:FindFirstChildOfClass("UIStroke")
border.Transparency, border.Thickness = 0, 2.5
local shine = make("UIGradient", border, {
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.9), NumberSequenceKeypoint.new(1, 0),
	}),
})
TweenService:Create(shine, TweenInfo.new(3, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
	{ Rotation = 360 }):Play()

-- Ảnh đại diện trên tiêu đề
local avatar = round(make("ImageLabel", frame, {
	Position = UDim2.fromOffset(12, 7), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = SURFACE,
}), 16)
make("UIStroke", avatar, { Color = ACCENT, Thickness = 1.5 })
task.spawn(function()
	local ok, url = pcall(Players.GetUserThumbnailAsync, Players, me.UserId,
		Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
	if ok then avatar.Image = url end
end)

-- Nút: viền sáng khi rê chuột, gợn sóng và tiếng khi bấm
local function decorate(b)
	if not b:IsA("TextButton") or not b.Parent or not b.AutoButtonColor then return end
	local solid = b.BackgroundTransparency < 1 and not b:GetAttribute("Fixed")
	if solid then
		b.ClipsDescendants = true
		local stroke = make("UIStroke", b, {
			Color = ACCENT, Transparency = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		})
		b.MouseEnter:Connect(function() tween(stroke, 0.15, { Transparency = 0.2 }) end)
		b.MouseLeave:Connect(function() tween(stroke, 0.3, { Transparency = 1 }) end)
	end
	b.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch then return end
		play("click")
		if not solid then return end
		local dot = make("Frame", b, {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.6,
		})
		dot:SetAttribute("Fixed", true)
		round(dot, 100)
		tween(dot, 0.4, { Size = UDim2.fromOffset(160, 160), BackgroundTransparency = 1 })
		task.delay(0.4, function() dot:Destroy() end)
	end)
end
for _, o in ipairs(gui:GetDescendants()) do decorate(o) end
gui.DescendantAdded:Connect(function(o) task.defer(decorate, o) end)

---------------- ĐIỀU KHIỂN ----------------
local dragging, dragStart, dragPos
title.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging, dragStart, dragPos = true, input.Position, frame.Position
	end
end)
UIS.InputChanged:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseMovement
		and input.UserInputType ~= Enum.UserInputType.Touch then return end
	if sliding then sliding(input.Position.X) end
	if dragging then
		local d = input.Position - dragStart
		frame.Position = UDim2.new(dragPos.X.Scale, dragPos.X.Offset + d.X,
			dragPos.Y.Scale, dragPos.Y.Offset + d.Y)
	end
end)
UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging, sliding = false, nil
		for _, page in pairs(pages) do page.ScrollingEnabled = true end
	end
end)
UIS.InputBegan:Connect(function(input, typing)
	if typing then return end
	if input.KeyCode == Enum.KeyCode.RightShift then
		setOpen(not frame.Visible)
	elseif input.KeyCode == Enum.KeyCode.F then
		setters.fly(not state.fly)
		toast(state.fly and "Đang bay" or "Đã tắt bay")
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 and state.clickTp
		and UIS:IsKeyDown(Enum.KeyCode.LeftControl) then
		local char = character()
		local mouse = me:GetMouse()
		if char and mouse.Target then
			char:PivotTo(CFrame.new(mouse.Hit.Position + Vector3.new(0, 4, 0)))
		end
	end
end)
UIS.JumpRequest:Connect(function()
	local _, hum = character()
	if state.infJump and hum and hum.Health > 0 then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
end)

RunService.Stepped:Connect(function()
	local char = character()
	if not (state.noclip and char) then return end
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") and part.CanCollide then
			ghosted[part] = true
			part.CanCollide = false
		end
	end
end)

RunService.RenderStepped:Connect(function()
	local _, hum, root = character()
	if not (state.fly and hum and root) then return end
	if hum.Health <= 0 then stopFly() return end
	if not flyAtt or flyAtt.Parent ~= root then
		stopFly()
		flyAtt = make("Attachment", root, {})
		flyVel = make("LinearVelocity", root, { Attachment0 = flyAtt, MaxForce = math.huge })
		flyGyro = make("AlignOrientation", root, {
			Attachment0 = flyAtt, Mode = Enum.OrientationAlignmentMode.OneAttachment,
			MaxTorque = math.huge, Responsiveness = 40,
		})
	end
	hum.AutoRotate = false
	-- Đổi hướng di chuyển (WASD hoặc cần gạt) theo góc nhìn camera
	local cam = workspace.CurrentCamera.CFrame
	local forward = Vector3.yAxis:Cross(cam.RightVector).Unit
	local move = hum.MoveDirection
	local dir = cam.RightVector * move:Dot(cam.RightVector) + cam.LookVector * move:Dot(forward)
	if not UIS:GetFocusedTextBox() then
		if UIS:IsKeyDown(Enum.KeyCode.Space) then dir += Vector3.yAxis end
		if UIS:IsKeyDown(Enum.KeyCode.Q) then dir -= Vector3.yAxis end
	end
	flyVel.VectorVelocity = dir * state.flySpeed
	flyGyro.CFrame = cam.Rotation
end)

me.CharacterAdded:Connect(function(char)
	table.clear(ghosted)
	char:WaitForChild("Humanoid")
	task.wait(0.2)
	applyStats()
end)

while true do
	task.wait(0.25)
	refresh()
	local hum = spectating and spectating.Character and spectating.Character:FindFirstChildOfClass("Humanoid")
	if hum then workspace.CurrentCamera.CameraSubject = hum end
end
