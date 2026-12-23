-- ModuleScript tên "AIModule": đặt trong ReplicatedStorage
local AI = {}

function AI.Server()
	-- Dùng TextGenerator của Roblox: không cần API key, không cần HTTP
	local HttpService = game:GetService("HttpService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")

	local OWNER_ID = 11207338440

	local remote = Instance.new("RemoteFunction")
	remote.Name = "AIChat"
	remote.Parent = ReplicatedStorage
	print("[AI] Server đã chạy")

	local generator = Instance.new("TextGenerator")
	generator.Temperature = 0.8
	generator.Parent = workspace

	local contextToken = nil -- giúp AI nhớ cuộc trò chuyện
	local last = 0

	local function cut(s, n)
		local stop = utf8.offset(s, n + 1)
		return stop and s:sub(1, stop - 1) or s
	end

	local SYSTEM = [[
	Bạn điều khiển nhân vật trong một game Roblox và chat như một người chơi bình thường.
	Cách nói: rất ngắn (thường 2-10 từ), thân thiện, viết thường, đôi khi dùng từ đệm hoặc tiếng lóng nhẹ của ngôn ngữ đang nói.
	Không nói kiểu trợ lý, không giải thích dài, không liệt kê.
	Nội dung phải phù hợp với trẻ em. Không hỏi hay tiết lộ thông tin cá nhân, không rủ sang nền tảng khác.
	Nếu ai thật lòng hỏi bạn có phải bot/AI không, hãy nói thật là AI (vẫn giọng tự nhiên).
	Chỉ trả về JSON: {"say":"...","action":"wander|follow|stop|jump|none"}
	"follow" khi họ rủ đi theo, "stop" khi bảo đứng lại, "wander" khi bảo đi chơi tiếp.
	]]

	local SCHEMA = HttpService:JSONEncode({
		type = "object",
		properties = {
			say = { type = "string" },
			action = { type = "string", enum = { "wander", "follow", "stop", "jump", "none" } },
		},
		required = { "say", "action" },
	})

	-- Đọc JSON; nếu AI trả chữ thường thì vẫn dùng làm câu chat
	local function parse(raw)
		local json = raw:match("%b{}")
		if json then
			local ok, data = pcall(HttpService.JSONDecode, HttpService, json)
			if ok and type(data.say) == "string" then
				return data.say, data.action
			end
			return nil -- JSON hỏng: im lặng, không chat ra ký tự lạ
		end
		if raw:find("{", 1, true) then return nil end
		return raw, "none"
	end

	remote.OnServerInvoke = function(player, name, text, emotion, language)
		if player.UserId ~= OWNER_ID and not game:GetService("RunService"):IsStudio() then return nil end
		if type(name) ~= "string" or type(text) ~= "string" or type(emotion) ~= "string" or type(language) ~= "string" then return nil end
		if os.clock() - last < 2 then return nil end
		last = os.clock()

		local languageRule = "Trả lời bằng ngôn ngữ: " .. cut(language, 30)
		if language == "Tự động" then
			languageRule = "Trả lời bằng đúng ngôn ngữ người kia vừa dùng."
		end
		generator.SystemPrompt = SYSTEM .. "\nCảm xúc hiện tại: " .. cut(emotion, 30) .. "\n" .. languageRule

		local ok, response = pcall(function()
			return generator:GenerateTextAsync({
				UserPrompt = cut(name, 40) .. ": " .. cut(text, 200),
				ContextToken = contextToken,
				MaxTokens = 200,
				JsonSchema = SCHEMA,
			})
		end)

		if not ok then
			warn("Lỗi TextGenerator:", response)
			contextToken = nil -- phòng khi token cũ bị lỗi
			return nil
		end

		contextToken = response.ContextToken
		local say, action = parse(response.GeneratedText or "")
		if not say then return nil end

		return { say = cut(say, 150), action = action }
	end
end

function AI.Client()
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

	local FULL = UDim2.fromOffset(250, 300)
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
			scale.Scale = math.clamp((height - 80) / 300, 0.6, 1)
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

	local distBox = row(52, "Khoảng cách", "TextBox", "20")
	local cdBox = row(94, "Cooldown (s)", "TextBox", "5")
	local emoButton = row(136, "Cảm xúc", "TextButton", EMOTIONS[1])
	local langButton = row(178, "Ngôn ngữ", "TextButton", LANGUAGES[1])

	local toggle = new("TextButton", {
		Position = UDim2.fromOffset(14, 234), Size = UDim2.new(1, -28, 0, 50),
		BackgroundColor3 = ACCENT, BorderSizePixel = 0, Text = "BẬT",
		TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.GothamBold, TextSize = 17,
	}, frame)
	round(toggle, 12)

	toggle:GetPropertyChangedSignal("Text"):Connect(function()
		local on = toggle.Text == "TẮT"
		TweenService:Create(toggle, TweenInfo.new(0.2), { BackgroundColor3 = on and RED or ACCENT }):Play()
		dot.BackgroundColor3 = on and GREEN or RED
	end)

	emoButton.Activated:Connect(function()
		emotionIndex = emotionIndex % #EMOTIONS + 1
		emoButton.Text = EMOTIONS[emotionIndex]
	end)

	langButton.Activated:Connect(function()
		languageIndex = languageIndex % #LANGUAGES + 1
		langButton.Text = LANGUAGES[languageIndex]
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
		params.FilterDescendantsInstances = { player.Character }
		params.RespectCanCollide = true
		return params
	end

	local function findFloor(pos)
		return workspace:Raycast(pos + Vector3.new(0, 6, 0), Vector3.new(0, -20, 0), rayParams())
	end

	-- Quét 12 hướng: tránh tường, chỉ chọn chỗ có sàn
	local function pickPoint(root)
		local choices = {}
		for i = 0, 11 do
			local angle = math.rad(i * 30)
			local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local wall = workspace:Raycast(root.Position, dir * 25, rayParams())
			local free = wall and (wall.Distance - 3) or 25
			if free > 6 then
				local floor = findFloor(root.Position + dir * math.random(6, math.floor(free)))
				if floor then table.insert(choices, floor.Position) end
			end
		end
		if #choices > 0 then
			return choices[math.random(#choices)]
		end
	end

	local function goTo(goal)
		local _, hum, root = getBody()
		if not root then return end
		local version = moveVersion
		local path = PathfindingService:CreatePath({
			AgentRadius = 2,
			AgentHeight = 5,
			AgentCanJump = true,
			AgentCanClimb = true,
		})
		local ok = pcall(path.ComputeAsync, path, root.Position, goal)
		if not ok or path.Status ~= Enum.PathStatus.Success then return end

		local points = path:GetWaypoints()
		for i = 2, #points do
			if not running or version ~= moveVersion or hum.Health <= 0 then break end
			local point = points[i]
			if point.Action == Enum.PathWaypointAction.Jump then
				hum.Jump = true
			end
			hum:MoveTo(point.Position)

			local start = os.clock()
			while running and version == moveVersion do
				local diff = point.Position - root.Position
				if Vector3.new(diff.X, 0, diff.Z).Magnitude < 3 then break end
				if os.clock() - start > 2 then -- kẹt
					hum.Jump = true
					return
				end
				task.wait(0.05)
			end
		end
	end

	local function moveLoop(myRun)
		while running and myRun == toggle:GetAttribute("Run") do
			local _, hum, root = getBody()
			if root then
				if mode == "follow" and target and target.Character then
					local other = target.Character:FindFirstChild("HumanoidRootPart")
					if other and (other.Position - root.Position).Magnitude > 7 then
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

	toggle.Activated:Connect(function()
		running = not running
		moveVersion += 1
		toggle.Text = running and "TẮT" or "BẬT"
		if running then
			replyDistance = math.clamp(tonumber(distBox.Text) or 20, 5, 100)
			cooldown = math.clamp(tonumber(cdBox.Text) or 5, 2, 60)
			mode = "wander"
			local run = (toggle:GetAttribute("Run") or 0) + 1
			toggle:SetAttribute("Run", run)
			task.spawn(moveLoop, run)
		else
			local _, hum, root = getBody()
			if root then hum:MoveTo(root.Position) end
		end
	end)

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
				mode, target = "follow", speaker
				moveVersion += 1
			elseif action == "stop" or action == "wander" then
				mode = action
				moveVersion += 1
			elseif action == "jump" then
				local _, h = getBody()
				if h then h.Jump = true end
			end
		elseif not ok then
			warn("AI lỗi:", result)
		end
		lastReply = os.clock()
		busy = false
	end)
end

return AI
