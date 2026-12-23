-- LocalScript: đặt trong StarterPlayer > StarterPlayerScripts
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local PathfindingService = game:GetService("PathfindingService")

local OWNER_ID = 11207338440
local player = Players.LocalPlayer
print("[AI] Client đã chạy. UserId của bạn:", player.UserId)
if player.UserId ~= OWNER_ID and not game:GetService("RunService"):IsStudio() then
	warn("[AI] UserId không khớp OWNER_ID nên không hiện GUI")
	return
end

local EMOTIONS = { "Bình thường", "Vui vẻ", "Ngại ngùng", "Cà khịa nhẹ", "Buồn", "Hào hứng" }
local emotionIndex = 1
local LANGUAGES = { "Tự động", "Tiếng Việt", "English", "ไทย", "Español", "日本語", "한국어", "中文" }
local languageIndex = 1
local running = false
local busy = false
local lastReply = 0
local replyDistance = 20
local cooldown = 5
local mode = "wander" -- wander / follow / stop
local target = nil
local moveVersion = 0
local obbyOn = false
local heading = Vector3.new(0, 0, -1)
local visited = {}
local lastChar = nil
local needScan = false
local moveEnabled = true
local home = nil -- tâm vùng đi dạo, "Tầm đi" tính từ đây
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local save = function() end -- gán ở cuối script

---------------- GUI ----------------
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local BG = Color3.fromRGB(22, 23, 31)
local FIELD = Color3.fromRGB(38, 40, 54)
local TEXT = Color3.fromRGB(240, 241, 248)
local MUTED = Color3.fromRGB(150, 154, 175)
local ACCENT = Color3.fromRGB(111, 97, 255)
local GREEN = Color3.fromRGB(52, 211, 153)
local RED = Color3.fromRGB(239, 83, 100)

local gui = Instance.new("ScreenGui")
gui.Name = "AIGui"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do o[k] = v end
	o.Parent = parent
	return o
end

local function round(o, r)
	new("UICorner", { CornerRadius = UDim.new(0, r or 10) }, o)
end

local function label(parent, text, props)
	local o = new("TextLabel", {
		BackgroundTransparency = 1, Text = text, TextColor3 = TEXT,
		Font = Enum.Font.GothamMedium, TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
	for k, v in props do o[k] = v end
	return o
end

local FULL = UDim2.fromOffset(250, 454)
local SMALL = UDim2.fromOffset(250, 46)

local frame = new("Frame", {
	Size = FULL, Position = UDim2.new(0, 12, 0, 60),
	BackgroundColor3 = BG, BorderSizePixel = 0, ClipsDescendants = true,
}, gui)
round(frame, 16)
new("UIStroke", { Color = ACCENT, Transparency = 0.5, Thickness = 1.5 }, frame)

-- tự thu nhỏ trên màn hình thấp (điện thoại)
local scale = new("UIScale", {}, frame)
local camera = workspace.CurrentCamera
local function rescale()
	local height = camera.ViewportSize.Y
	if height > 100 then -- lúc mới vào game kích thước có thể chưa có
		scale.Scale = math.clamp((height - 80) / 454, 0.6, 1)
	end
end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
rescale()

-- thanh tiêu đề
local header = new("Frame", { Size = UDim2.new(1, 0, 0, 46), BackgroundTransparency = 1, Active = true }, frame)
local dot = new("Frame", { Size = UDim2.fromOffset(10, 10), Position = UDim2.fromOffset(16, 18), BackgroundColor3 = RED, BorderSizePixel = 0 }, header)
round(dot, 5)
label(header, "AI Người Chơi", { Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -80, 1, 0), Font = Enum.Font.GothamBold, TextSize = 15 })
local mini = new("TextButton", {
	Size = UDim2.fromOffset(28, 28), Position = UDim2.new(1, -38, 0, 9),
	BackgroundColor3 = FIELD, Text = "–", TextColor3 = TEXT,
	Font = Enum.Font.GothamBold, TextSize = 18,
}, header)
round(mini, 8)

local opened = true
mini.Activated:Connect(function()
	opened = not opened
	mini.Text = opened and "–" or "+"
	TweenService:Create(frame, TweenInfo.new(0.2), { Size = opened and FULL or SMALL }):Play()
end)

local function row(y, title, class, value)
	label(frame, title, { Position = UDim2.fromOffset(16, y), Size = UDim2.fromOffset(100, 36), TextColor3 = MUTED })
	local o = new(class, {
		Position = UDim2.fromOffset(118, y), Size = UDim2.fromOffset(118, 36),
		BackgroundColor3 = FIELD, BorderSizePixel = 0, Text = value,
		TextColor3 = TEXT, Font = Enum.Font.GothamMedium, TextSize = 13,
	}, frame)
	if class == "TextBox" then o.ClearTextOnFocus = false end
	round(o)
	return o
end

local distBox = row(52, "Tầm trả lời", "TextBox", "20")
local cdBox = row(94, "Cooldown (s)", "TextBox", "5")
local walkBox = row(136, "Tầm đi 0-inf", "TextBox", "25")
local menus = {}
local function closeMenus(except)
	for _, menu in menus do
		if menu ~= except then
			menu.list.Visible = false
			menu.refresh()
		end
	end
end

local function dropdown(y, title, options, getIndex, setIndex)
	local button = row(y, title, "TextButton", "")
	local list = new("ScrollingFrame", {
		Position = UDim2.fromOffset(118, y + 38), Size = UDim2.fromOffset(118, 120),
		CanvasSize = UDim2.fromOffset(0, #options * 30), ScrollBarThickness = 4,
		BackgroundColor3 = FIELD, BorderSizePixel = 0, Visible = false, ZIndex = 5,
	}, frame)
	round(list)
	new("UIStroke", { Color = ACCENT }, list)

	local menu = { list = list }
	function menu.refresh()
		button.Text = options[getIndex()] .. (list.Visible and " ↓" or " >")
	end
	table.insert(menus, menu)

	for i, name in options do
		local item = new("TextButton", {
			Position = UDim2.fromOffset(0, (i - 1) * 30), Size = UDim2.new(1, 0, 0, 30),
			BackgroundTransparency = 1, Text = name, TextColor3 = TEXT,
			Font = Enum.Font.GothamMedium, TextSize = 13, ZIndex = 6,
		}, list)
		item.Activated:Connect(function()
			setIndex(i)
			list.Visible = false
			menu.refresh()
			save()
		end)
	end

	button.Activated:Connect(function()
		closeMenus(menu)
		list.Visible = not list.Visible
		menu.refresh()
	end)
	menu.refresh()
	return menu
end

dropdown(178, "Cảm xúc", EMOTIONS, function() return emotionIndex end, function(i) emotionIndex = i end)
dropdown(220, "Ngôn ngữ", LANGUAGES, function() return languageIndex end, function(i) languageIndex = i end)

local obbyButton = row(262, "Nhảy obby", "TextButton", "Tắt")
obbyButton.Activated:Connect(function()
	obbyOn = not obbyOn
	obbyButton.Text = obbyOn and "Bật" or "Tắt"
	lastChar = nil
	moveVersion += 1
	save()
end)

local moveButton = row(304, "Di chuyển", "TextButton", "true")
moveButton.Activated:Connect(function()
	moveEnabled = not moveEnabled
	moveButton.Text = tostring(moveEnabled)
	moveVersion += 1
	home = nil
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if running and hum and not moveEnabled then hum:MoveTo(char.HumanoidRootPart.Position) end
	save()
end)

local status = label(frame, "Đang tắt", {
	Position = UDim2.fromOffset(14, 418), Size = UDim2.new(1, -28, 0, 26),
	TextColor3 = MUTED, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center,
})

local toggle = new("TextButton", {
	Position = UDim2.fromOffset(14, 360), Size = UDim2.new(1, -28, 0, 50),
	BackgroundColor3 = ACCENT, BorderSizePixel = 0, Text = "BẬT",
	TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 17,
}, frame)
round(toggle, 12)

toggle:GetPropertyChangedSignal("Text"):Connect(function()
	local on = toggle.Text == "TẮT"
	TweenService:Create(toggle, TweenInfo.new(0.2), { BackgroundColor3 = on and RED or ACCENT }):Play()
	dot.BackgroundColor3 = on and GREEN or RED
end)

-- kéo thả bằng chuột hoặc ngón tay
local dragInput, dragStart, startPos
header.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragInput, dragStart, startPos = input, input.Position, frame.Position
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if dragInput and (input == dragInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
		local d = input.Position - dragStart
		frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 then
		dragInput = nil
	end
end)

---------------- DI CHUYỂN ----------------
local function getBody()
	local char = player.Character
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if hum and root and hum.Health > 0 then
		return char, hum, root
	end
end

local function rayParams()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	for _, p in Players:GetPlayers() do
		if p.Character then table.insert(ignore, p.Character) end
	end
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return params
end

local function findFloor(pos)
	return workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0), rayParams())
end

local BODY_RADIUS = 1.8 -- quét bằng khối cầu to cỡ thân người

local function blocked(from, offset)
	return workspace:Spherecast(from, BODY_RADIUS, offset, rayParams())
end

local function walkRange() -- 0 = đứng yên, inf = không giới hạn
	local text = walkBox.Text:lower():gsub("%s", "")
	if text == "inf" or text == "∞" or text == "vôhạn" or text == "vohan" then
		return math.huge
	end
	local n = tonumber(text)
	if not n or n ~= n then return 25 end
	return math.max(n, 0)
end

local function canMove()
	return moveEnabled and walkBox.Text:lower() ~= "false"
end

local function inRange(pos) -- còn trong vùng "Tầm đi" không
	local range = walkRange()
	if not home or range == math.huge or mode ~= "wander" then return true end
	local d = pos - home
	return Vector3.new(d.X, 0, d.Z).Magnitude <= range + 0.1
end

local function legHeight(hum, root)
	return hum.RigType == Enum.HumanoidRigType.R6 and 3 or hum.HipHeight + root.Size.Y / 2
end

local function jump(hum) -- ChangeState không bị bộ điều khiển mặc định ghi đè
	if hum.FloorMaterial ~= Enum.Material.Air then
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
	end
end

local function solid(hit) -- là tường, không phải dốc hay thang leo
	return hit ~= nil and hit.Normal.Y < 0.5 and not hit.Instance:IsA("TrussPart")
end

-- Dò ở đầu gối và ngực, giữa + hai vai. skipLow = đang leo lên bậc
local function wallDistance(root, dir, length, skipLow)
	local hum = root.Parent:FindFirstChildOfClass("Humanoid")
	local low = 2.2 - legHeight(hum, root)
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local nearest
	for _, height in (skipLow and { 0.5 } or { low, 0.5 }) do
		for _, offset in { 0, 1, -1 } do
			local origin = root.Position + side * offset + Vector3.new(0, height, 0)
			local hit = workspace:Raycast(origin, dir * length, rayParams())
			if solid(hit) and (not nearest or hit.Distance < nearest) then
				nearest = hit.Distance
			end
		end
	end
	return nearest
end

local function wallAhead(root, dir, length, skipLow)
	return wallDistance(root, dir, length, skipLow) ~= nil
end

---- Tự tìm đường vòng: chia sàn thành ô 2 stud rồi chạy A*
local CELL = 2

local function stepTo(x, z, fromY) -- độ cao sàn tại ô, nil nếu không đứng được
	local hit = workspace:Raycast(Vector3.new(x, fromY + 2.5, z), Vector3.new(0, -8.5, 0), rayParams())
	if not hit or hit.Normal.Y < 0.5 then return nil end
	local y = hit.Position.Y
	if y - fromY > 2.2 or fromY - y > 6 then return nil end
	return y
end

local function canPass(ax, az, bx, bz, y) -- đi từ a sang b có vướng tường không
	local dx, dz = bx - ax, bz - az
	local length = math.sqrt(dx * dx + dz * dz)
	local dir = Vector3.new(dx / length, 0, dz / length)
	local side = Vector3.new(-dir.Z, 0, dir.X)
	for _, height in { 2.3, 4 } do
		for _, offset in { 0, 1.1, -1.1 } do
			local origin = Vector3.new(ax, y + height, az) + side * offset
			if solid(workspace:Raycast(origin, dir * (length + 1.2), rayParams())) then
				return false
			end
		end
	end
	return true
end

local function gridPath(hum, root, goal, version)
	local startX, startZ = root.Position.X, root.Position.Z
	local function distToGoal(x, z)
		local dx, dz = math.abs(goal.X - x), math.abs(goal.Z - z)
		return math.max(dx, dz) + 0.41 * math.min(dx, dz)
	end

	local first = { i = 0, j = 0, x = startX, z = startZ, y = root.Position.Y - legHeight(hum, root), cost = 0 }
	first.score = distToGoal(startX, startZ)
	local open, best = { first }, { ["0,0"] = 0 }
	local expanded = 0

	while #open > 0 and expanded < 2500 do
		local pick = 1
		for k = 2, #open do
			if open[k].score < open[pick].score then pick = k end
		end
		local node = open[pick]
		open[pick] = open[#open]
		open[#open] = nil
		expanded += 1
		if expanded % 100 == 0 then
			task.wait() -- không làm đơ game
			if version ~= moveVersion then return nil end
		end

		if distToGoal(node.x, node.z) <= CELL * 1.2 and math.abs(node.y - goal.Y) < 5 then
			local cells = {}
			while node do
				table.insert(cells, 1, node)
				node = node.parent
			end
			-- gộp các ô thẳng hàng thành một đoạn
			local points = { false }
			for k = 2, #cells do
				local a, b, c = cells[k - 1], cells[k], cells[k + 1]
				if not c or b.i - a.i ~= c.i - b.i or b.j - a.j ~= c.j - b.j or math.abs(b.y - a.y) > 0.2 then
					table.insert(points, { Position = Vector3.new(b.x, b.y, b.z) })
				end
			end
			-- bước nốt tới đúng đích nếu không vướng gì
			local last = cells[#cells]
			local dx, dz = goal.X - last.x, goal.Z - last.z
			if dx * dx + dz * dz > 0.25 and stepTo(goal.X, goal.Z, last.y)
				and canPass(last.x, last.z, goal.X, goal.Z, last.y) then
				table.insert(points, { Position = Vector3.new(goal.X, last.y, goal.Z) })
			end
			return points
		end

		for di = -1, 1 do
			for dj = -1, 1 do
				if di == 0 and dj == 0 then continue end
				local i, j = node.i + di, node.j + dj
				local key = i .. "," .. j
				local cost = node.cost + ((di ~= 0 and dj ~= 0) and 1.41 or 1) * CELL
				if (best[key] and best[key] <= cost) then continue end
				local x, z = startX + i * CELL, startZ + j * CELL
				local y = stepTo(x, z, node.y)
				if not y or not inRange(Vector3.new(x, y, z)) then continue end
				if not canPass(node.x, node.z, x, z, math.max(node.y, y)) then continue end
				best[key] = cost
				table.insert(open, { i = i, j = j, x = x, z = z, y = y, cost = cost, score = cost + distToGoal(x, z), parent = node })
			end
		end
	end
	return nil
end

-- Chọn điểm bất kỳ có sàn, kể cả sau tường (tìm đường sẽ lo đi vòng)
local function pickPoint(root)
	local range = walkRange()
	if range <= 0 then return end
	home = home or root.Position
	local hum = root.Parent:FindFirstChildOfClass("Humanoid")
	local feetY = root.Position.Y - legHeight(hum, root)
	local reach = math.min(range, 40) -- mỗi chặng tối đa 40, hết chặng đi tiếp
	local shortest = math.min(6, reach * 0.5)
	local choices = {}
	for i = 0, 15 do
		local angle = math.rad(i * 22.5 + math.random(0, 20))
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local floor = findFloor(root.Position + dir * (shortest + math.random() * (reach - shortest)))
		if floor and math.abs(floor.Position.Y - feetY) <= 5 and inRange(floor.Position) then
			table.insert(choices, floor.Position)
		end
	end
	if #choices > 0 then
		return choices[math.random(#choices)]
	end
	if not inRange(root.Position) then -- lỡ ra ngoài thì quay về
		local floor = findFloor(home)
		return floor and floor.Position
	end
end

local function computePath(from, goal)
	for _, radius in { 3, 2 } do
		local path = PathfindingService:CreatePath({
			AgentRadius = radius,
			AgentHeight = 5,
			AgentCanJump = true,
			AgentCanClimb = true,
			WaypointSpacing = 4,
		})
		local ok = pcall(path.ComputeAsync, path, from, goal)
		if ok and path.Status == Enum.PathStatus.Success then
			return path:GetWaypoints()
		end
	end
end

-- Đi theo đường đã tính. Nếu bị chặn thì dừng và trả về hướng đang đi
local function followPath(points, hum, root, version)
	for i = 2, #points do
		local point = points[i]
		local jumping = point.Action == Enum.PathWaypointAction.Jump
		if jumping then jump(hum) end

		local start = os.clock()
		local checkTime, checkPos, jumped = start, root.Position, false
		local limit = 3 + (point.Position - root.Position).Magnitude / math.max(hum.WalkSpeed, 1)
		local moving = false
		while running and version == moveVersion and hum.Health > 0 do
			local diff = point.Position - root.Position
			local flat = Vector3.new(diff.X, 0, diff.Z)
			if flat.Magnitude < 0.6 then break end
			local dir = flat.Unit

			local climbing = point.Position.Y > root.Position.Y - legHeight(hum, root) + 1
			if not jumping and wallAhead(root, dir, math.min(2, flat.Magnitude + 0.5), climbing) then
				hum:MoveTo(root.Position) -- dừng ngay
				return dir
			end
			if not moving then -- kiểm tra xong mới bước
				hum:MoveTo(point.Position)
				moving = true
			end

			if os.clock() - checkTime > 0.4 then
				if (root.Position - checkPos).Magnitude < math.min(1, flat.Magnitude) then
					if jumped then
						hum:MoveTo(root.Position)
						return dir
					end
					jump(hum) -- lần đầu kẹt: thử nhảy qua vật thấp
					jumped = true
				end
				checkTime, checkPos = os.clock(), root.Position
			end

			if os.clock() - start > limit then
				hum:MoveTo(root.Position)
				return dir
			end
			task.wait()
		end
		if not running or version ~= moveVersion or hum.Health <= 0 then return end
	end
end

local function goTo(goal)
	local _, hum, root = getBody()
	if not root then return end
	local version = moveVersion

	for _ = 1, 3 do
		local diff = goal - root.Position
		local distance = Vector3.new(diff.X, 0, diff.Z).Magnitude
		local points
		if distance <= 2 then
			points = { false, { Position = goal } }
		elseif distance <= 60 then
			points = gridPath(hum, root, goal, version) or computePath(root.Position, goal)
		else
			points = computePath(root.Position, goal) or gridPath(hum, root, goal, version)
		end
		if not points or version ~= moveVersion then return end

		local blockedDir = followPath(points, hum, root, version)
		if not blockedDir or not running or version ~= moveVersion then return end
		local back = root.Position - blockedDir * 1.5 -- lùi nhẹ cho rộng chỗ
		if findFloor(back) and inRange(back) and not wallAhead(root, blockedDir * -1, 2.5) then
			hum:MoveTo(back)
			task.wait(0.15)
			hum:MoveTo(root.Position)
		end
	end
end

---------------- NHẢY OBBY ----------------
local spots = {} -- những chỗ đã đứng

local function wasThere(pos)
	for _, spot in spots do
		local d = spot - pos
		if math.abs(d.Y) < 6 and Vector3.new(d.X, 0, d.Z).Magnitude < 2.5 then return true end
	end
	return false
end

local function turn(dir, angle)
	return CFrame.Angles(0, math.rad(angle), 0):VectorToWorldSpace(dir)
end

local function groundBelow(pos, fromY, depth)
	return workspace:Raycast(Vector3.new(pos.X, fromY, pos.Z), Vector3.new(0, -depth, 0), rayParams())
end

local function isDanger(part) -- tránh part tên có chữ kill / lava
	local name = part.Name:lower()
	return name:find("kill") ~= nil or name:find("lava") ~= nil
end

local function levelAt(pos, feetY) -- còn sàn ngang tầm chân không
	local hit = groundBelow(pos, feetY + 2, 3.5)
	return hit ~= nil and not isDanger(hit.Instance)
end

local function edgeDistance(from, dir, feetY)
	local d = 0
	while d < 24 and levelAt(from + dir * (d + 0.5), feetY) do d += 0.5 end
	return d
end

local function findPlatform(hum, root, feetY, current, arc)
	local g = workspace.Gravity
	local v = hum.UseJumpPower and hum.JumpPower or math.sqrt(2 * g * hum.JumpHeight)
	local maxRise = v * v / (2 * g)
	local best

	for angle = -arc, arc, 10 do
		local dir = turn(heading, angle)
		local edge = edgeDistance(root.Position, dir, feetY)
		if edge >= 24 then continue end

		for d = edge + 0.5, edge + 16, 0.5 do
			local hit = groundBelow(root.Position + dir * d, feetY + maxRise + 1, maxRise + 16)
			if not hit then continue end
			local part = hit.Instance
			local rise = hit.Position.Y - feetY
			if isDanger(part) or hit.Normal.Y < 0.7 or rise > maxRise - 1
				or (part ~= current and part ~= workspace.Terrain and visited[part])
				or wasThere(hit.Position) then
				continue
			end
			local reach = hum.WalkSpeed * (v + math.sqrt(v * v - 2 * g * rise)) / g * 0.9
			local gap = d - edge
			if gap > reach then break end

			-- có tường chắn đường bay thì bỏ
			local from = root.Position + Vector3.new(0, 0.5, 0)
			local over = hit.Position + Vector3.new(0, 3.5, 0)
			if solid(workspace:Raycast(from, over - from, rayParams())) then break end

			local score = gap + math.abs(angle) / 20 + math.max(0, -rise) * 0.5
			if not best or score < best.score then
				-- nhắm lùi vào trong một chút, đừng đáp ngay mép
				local inner = groundBelow(root.Position + dir * (d + 1), feetY + maxRise + 1, maxRise + 16)
				local spot = (inner and inner.Instance == part) and inner.Position or hit.Position
				best = { score = score, spot = spot, dir = dir }
			end
			break
		end
	end
	return best
end

local function obbyStep()
	local char, hum, root = getBody()
	if not root then return end

	if char ~= lastChar then -- mới bật hoặc vừa hồi sinh
		lastChar = char
		visited, spots = {}, {}
		local look = root.CFrame.LookVector
		heading = Vector3.new(look.X, 0, look.Z).Unit
	end
	if hum.FloorMaterial == Enum.Material.Air then return end

	local legs = legHeight(hum, root)
	local feetY = root.Position.Y - legs
	local below = workspace:Raycast(root.Position, Vector3.new(0, -legs - 2, 0), rayParams())
	local current = below and below.Instance
	if current then visited[current] = true end
	table.insert(spots, root.Position)
	if #spots > 40 then table.remove(spots, 1) end

	-- tìm phía trước, không có thì tìm cả xung quanh
	local target = findPlatform(hum, root, feetY, current, 100)
		or findPlatform(hum, root, feetY, current, 180)

	if not target then -- chưa thấy bục mới: đi tiếp trên sàn, gặp tường thì rẽ
		for _, angle in { 0, 45, -45, 90, -90, 135, -135 } do
			local dir = turn(heading, angle)
			local open = edgeDistance(root.Position, dir, feetY)
			local wall = wallDistance(root, dir, open + 1)
			if wall then open = math.min(open, wall - 1.2) end
			if open > 2.5 then
				heading = dir
				hum:MoveTo(root.Position + dir * (open - 1))
				task.wait(math.min((open - 1) / hum.WalkSpeed, 1.5))
				hum:MoveTo(root.Position)
				return
			end
		end
		visited, spots = {}, {}
		task.wait(1)
		return
	end

	local version = moveVersion
	heading = target.dir
	hum:MoveTo(target.spot)

	-- chạy tới mép rồi mới nhảy
	local start = os.clock()
	while running and obbyOn and version == moveVersion and levelAt(root.Position + heading * 1.2, feetY) do
		local diff = target.spot - root.Position
		if Vector3.new(diff.X, 0, diff.Z).Magnitude < 1.5 then break end
		if os.clock() - start > 3 then return end
		task.wait()
	end
	if not (running and obbyOn and version == moveVersion) then return end

	jump(hum)
	hum:MoveTo(target.spot)
	task.wait(0.2)
	while hum.FloorMaterial == Enum.Material.Air and hum.Health > 0 and os.clock() - start < 6 do
		task.wait()
	end
	hum:MoveTo(root.Position)
	task.wait(math.random(2, 5) / 10)
end

local function scanMap()
	local version = moveVersion
	status.Text = "Đang xem map..."
	if not game:IsLoaded() then game.Loaded:Wait() end

	-- chờ đứng yên trên sàn 1 giây (map mới kịp tải)
	local start, stable = os.clock(), 0
	while running and version == moveVersion and stable < 1 and os.clock() - start < 10 do
		local _, hum = getBody()
		local dt = task.wait(0.1)
		stable = (hum and hum.FloorMaterial ~= Enum.Material.Air) and stable + dt or 0
	end

	local _, _, root = getBody()
	if not root or not running or version ~= moveVersion then return end
	local open = 0
	for i = 0, 15 do
		local dir = turn(Vector3.new(0, 0, -1), i * 22.5)
		if not wallAhead(root, dir, 8) and findFloor(root.Position + dir * 6) then
			open += 1
		end
	end
	status.Text = string.format("Đã xem map: %d/16 hướng trống", open)
	needScan = false
	home = nil
end

-- phát hiện teleport hoặc hồi sinh
local lastPos, lastBody
RunService.Heartbeat:Connect(function()
	local char, hum, root = getBody()
	if not root then return end
	local pos = root.Position
	if running and (char ~= lastBody or (lastPos and (pos - lastPos).Magnitude > 25)) then
		moveVersion += 1
		needScan = true
		mode, target, lastChar = "wander", nil, nil
		hum:MoveTo(pos) -- bỏ điểm đến ở map cũ
	end
	lastBody, lastPos = char, pos
end)

local function moveLoop(myRun)
	while running and myRun == toggle:GetAttribute("Run") do
		local _, hum, root = getBody()
		if root then
			if needScan then
				scanMap()
			elseif not canMove() then
				task.wait(0.2)
			elseif obbyOn and mode == "wander" then
				obbyStep()
			elseif mode == "follow" and target and target.Character then
				local other = target.Character:FindFirstChild("HumanoidRootPart")
				local diff = other and (other.Position - root.Position)
				local flat = diff and Vector3.new(diff.X, 0, diff.Z)
				if flat and (flat.Magnitude > 7 or (flat.Magnitude > 2 and wallAhead(root, flat.Unit, flat.Magnitude))) then
					goTo(other.Position)
				end
			elseif mode == "wander" then
				local point = pickPoint(root)
				if point then goTo(point) end
				task.wait(math.random(10, 40) / 10) -- đứng ngó nghiêng như người
			else
				hum:MoveTo(root.Position)
			end
		end
		task.wait(0.3)
	end
end

local function setRunning(value)
	running = value
	moveVersion += 1
	toggle.Text = running and "TẮT" or "BẬT"
	if running then
		replyDistance = math.clamp(tonumber(distBox.Text) or 20, 5, 100)
		cooldown = math.clamp(tonumber(cdBox.Text) or 5, 2, 60)
		mode = "wander"
		needScan, lastChar = true, nil
		local run = (toggle:GetAttribute("Run") or 0) + 1
		toggle:SetAttribute("Run", run)
		task.spawn(moveLoop, run)
	else
		status.Text = "Đang tắt"
		local _, hum, root = getBody()
		if root then hum:MoveTo(root.Position) end
	end
	save()
end

toggle.Activated:Connect(function()
	closeMenus()
	setRunning(not running)
end)

save = function()
	pcall(TeleportService.SetTeleportSetting, TeleportService, "AIState", {
		on = running, obby = obbyOn, dist = distBox.Text, cd = cdBox.Text,
		walk = walkBox.Text, move = moveEnabled, emo = emotionIndex, lang = languageIndex,
	})
end
for _, box in { distBox, cdBox, walkBox } do
	box.FocusLost:Connect(function()
		if box == walkBox then -- áp dụng tầm đi mới ngay
			home = nil
			moveVersion += 1
			local _, hum, root = getBody()
			if running and root then hum:MoveTo(root.Position) end
		end
		save()
	end)
end

local ok, saved = pcall(TeleportService.GetTeleportSetting, TeleportService, "AIState")
if ok and type(saved) == "table" then
	distBox.Text, cdBox.Text, walkBox.Text = saved.dist, saved.cd, saved.walk
	emotionIndex, languageIndex, obbyOn = saved.emo, saved.lang, saved.obby
	obbyButton.Text = obbyOn and "Bật" or "Tắt"
	moveEnabled = saved.move ~= false
	moveButton.Text = tostring(moveEnabled)
	closeMenus()
	if saved.on then setRunning(true) end
end

---------------- TRÒ CHUYỆN ----------------
TextChatService.MessageReceived:Connect(function(message)
	if not running or busy or os.clock() - lastReply < cooldown then return end
	local source = message.TextSource
	if not source or source.UserId == player.UserId then return end

	local speaker = Players:GetPlayerByUserId(source.UserId)
	local _, hum, root = getBody()
	local other = speaker and speaker.Character and speaker.Character:FindFirstChild("HumanoidRootPart")
	if not root or not other then return end
	if (other.Position - root.Position).Magnitude > replyDistance then return end

	local remote = ReplicatedStorage:FindFirstChild("AIChat")
	if not remote then
		warn("[AI] Chưa thấy server. Kiểm tra Script trong ServerScriptService")
		return
	end

	busy = true
	local ok, result = pcall(function()
		return remote:InvokeServer(speaker.DisplayName, message.Text, EMOTIONS[emotionIndex], LANGUAGES[languageIndex])
	end)

	if ok and result and running then
		task.wait(math.clamp(#(result.say or "") * 0.05, 0.8, 3)) -- giả thời gian gõ
		local channel = message.TextChannel
		if channel and result.say and result.say ~= "" then
			pcall(channel.SendAsync, channel, result.say)
		end

		local action = result.action
		if action == "follow" then
			home = nil
			mode, target = "follow", speaker
			moveVersion += 1
		elseif action == "stop" or action == "wander" then
			home = nil
			mode = action
			moveVersion += 1
		elseif action == "jump" and canMove() then
			local _, h = getBody()
			if h then jump(h) end
		end
	elseif not ok then
		warn("AI lỗi:", result)
	end
	lastReply = os.clock()
	busy = false
end)
