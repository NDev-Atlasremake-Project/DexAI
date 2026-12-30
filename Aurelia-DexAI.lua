--[[
	Aurelia Dex++ AI (v1.0.0)
	Lightweight Read-Only Roblox Explorer + Properties + Gemini AI Inspector
	Obsidian & Champagne Gold UI (Desktop & Android Mobile)

	SECURITY NOTE:
	- Never hardcode your Gemini API key into a public script or GitHub repo.
	- Enter your key inside the in-game "API" panel (get a free key at https://aistudio.google.com/apikey).
]]

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local localPlayer = Players.LocalPlayer
local SCRIPT_VERSION = "v1.2.0"
local LOCAL_CFG_FILE = "aurelia-dexai-local.json"

-- Clean up previous instance if re-executed
local function getGuiParent()
	if type(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and h then return h end
	end
	local ok, cg = pcall(function() return CoreGui end)
	if ok and cg then return cg end
	return localPlayer:WaitForChild("PlayerGui")
end

local guiParent = getGuiParent()
do
	local old = guiParent:FindFirstChild("AureliaDexAI")
	if old then pcall(function() old:Destroy() end) end
end

-- Executor HTTP request resolver
local function getHttpRequest()
	if type(request) == "function" then return request end
	if type(http_request) == "function" then return http_request end
	if type(syn) == "table" and type(syn.request) == "function" then return syn.request end
	if type(http) == "table" and type(http.request) == "function" then return http.request end
	if type(fluxus) == "table" and type(fluxus.request) == "function" then return fluxus.request end
	return nil
end

local function copyToClipboard(str)
	if type(setclipboard) == "function" then
		pcall(setclipboard, tostring(str))
		return true
	elseif type(toclipboard) == "function" then
		pcall(toclipboard, tostring(str))
		return true
	end
	return false
end

-- Local-only API config (never uploaded anywhere)
local apiCfg = {
	apiKey = "",
	model = "gemini-3.5-flash-lite",
	includeTree = true,
}

local function loadLocalApiCfg()
	if type(isfile) == "function" and type(readfile) == "function" then
		local ok, exists = pcall(isfile, LOCAL_CFG_FILE)
		if ok and exists then
			local ok2, raw = pcall(readfile, LOCAL_CFG_FILE)
			if ok2 and type(raw) == "string" and #raw > 2 then
				local ok3, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
				if ok3 and type(decoded) == "table" then
					if type(decoded.apiKey) == "string" then apiCfg.apiKey = decoded.apiKey end
					if type(decoded.model) == "string" and #decoded.model > 0 then
						if decoded.model == "gemini-2.5-flash" or decoded.model == "gemini-2.0-flash" then
							apiCfg.model = "gemini-3.5-flash-lite"
						else
							apiCfg.model = decoded.model
						end
					end
					if type(decoded.includeTree) == "boolean" then apiCfg.includeTree = decoded.includeTree end
				end
			end
		end
	end
end

local function saveLocalApiCfg()
	if type(writefile) == "function" then
		local ok, encoded = pcall(HttpService.JSONEncode, HttpService, apiCfg)
		if ok and encoded then
			pcall(writefile, LOCAL_CFG_FILE, encoded)
			return true
		end
	end
	return false
end

local function clearLocalApiCfg()
	apiCfg.apiKey = ""
	if type(delfile) == "function" and type(isfile) == "function" then
		local ok, exists = pcall(isfile, LOCAL_CFG_FILE)
		if ok and exists then pcall(delfile, LOCAL_CFG_FILE) end
	elseif type(writefile) == "function" then
		pcall(writefile, LOCAL_CFG_FILE, "{}")
	end
end

loadLocalApiCfg()

-- Instance path & serialization helpers
local function getLuaPath(inst)
	if not inst then return "nil" end
	if inst == game then return "game" end
	local parts = {}
	local cur = inst
	local rootService = nil
	while cur and cur ~= game do
		if cur.Parent == game then
			rootService = cur.ClassName
			break
		end
		table.insert(parts, 1, cur.Name)
		cur = cur.Parent
	end
	local out = rootService and ('game:GetService("' .. rootService .. '")') or "game"
	for _, name in ipairs(parts) do
		if string.match(name, "^[%a_][%w_]*$") then
			out = out .. "." .. name
		else
			out = out .. '["' .. string.gsub(name, '"', '\\"') .. '"]'
		end
	end
	return out
end

local function fmtVec3(v)
	return string.format("(%.1f, %.1f, %.1f)", v.X, v.Y, v.Z)
end

local function serializeInstance(inst, includeTree)
	if not inst then return "No object selected." end
	local lines = {}
	table.insert(lines, "Name: " .. tostring(inst.Name))
	table.insert(lines, "ClassName: " .. tostring(inst.ClassName))
	table.insert(lines, "Path: " .. getLuaPath(inst))

	local okChildren, children = pcall(function() return inst:GetChildren() end)
	local childCount = (okChildren and children) and #children or 0
	table.insert(lines, "Children: " .. tostring(childCount))

	if inst:IsA("BasePart") then
		pcall(function()
			table.insert(lines, "Position: " .. fmtVec3(inst.Position))
			table.insert(lines, "Size: " .. fmtVec3(inst.Size))
			table.insert(lines, "Transparency: " .. string.format("%.2f", inst.Transparency))
			table.insert(lines, "CanCollide: " .. tostring(inst.CanCollide))
			table.insert(lines, "Material: " .. tostring(inst.Material.Name))
		end)
	elseif inst:IsA("Model") then
		pcall(function()
			local cf, sz = inst:GetBoundingBox()
			table.insert(lines, "PivotPos: " .. fmtVec3(cf.Position))
			table.insert(lines, "BoundingSize: " .. fmtVec3(sz))
		end)
	elseif inst:IsA("ValueBase") then
		pcall(function()
			table.insert(lines, "Value: " .. tostring(inst.Value))
		end)
	elseif inst:IsA("Decal") or inst:IsA("Texture") then
		pcall(function()
			table.insert(lines, "Texture: " .. tostring(inst.Texture))
			table.insert(lines, "Transparency: " .. string.format("%.2f", inst.Transparency))
		end)
	elseif inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
		pcall(function()
			table.insert(lines, "Text: " .. string.sub(tostring(inst.Text), 1, 140))
		end)
	elseif inst:IsA("ImageLabel") or inst:IsA("ImageButton") then
		pcall(function()
			table.insert(lines, "Image: " .. tostring(inst.Image))
		end)
	elseif inst:IsA("Sound") then
		pcall(function()
			table.insert(lines, "SoundId: " .. tostring(inst.SoundId))
		end)
	end

	local okAttr, attrs = pcall(function() return inst:GetAttributes() end)
	if okAttr and type(attrs) == "table" and next(attrs) ~= nil then
		table.insert(lines, "\nAttributes:")
		local count = 0
		for k, v in pairs(attrs) do
			count = count + 1
			if count <= 30 then
				table.insert(lines, "  " .. tostring(k) .. " = " .. tostring(v))
			end
		end
	end

	if includeTree and okChildren and childCount > 0 then
		table.insert(lines, "\nChildren Tree (up to 2 levels):")
		local limit1 = math.min(childCount, 45)
		for i = 1, limit1 do
			local c = children[i]
			local okSub, sub = pcall(function() return c:GetChildren() end)
			local subN = (okSub and sub) and #sub or 0
			table.insert(lines, string.format("  - %s [%s]%s", c.Name, c.ClassName, subN > 0 and (" (" .. subN .. ")") or ""))
			if okSub and subN > 0 then
				local limit2 = math.min(subN, 12)
				for j = 1, limit2 do
					local sc = sub[j]
					table.insert(lines, string.format("      - %s [%s]", sc.Name, sc.ClassName))
				end
				if subN > limit2 then
					table.insert(lines, string.format("      ... (+%d more)", subN - limit2))
				end
			end
		end
		if childCount > limit1 then
			table.insert(lines, string.format("  ... (+%d more children)", childCount - limit1))
		end
	end

	return table.concat(lines, "\n")
end

-- Gemini API caller
local function callGeminiAI(userPrompt, contextText)
	local req = getHttpRequest()
	if not req then
		return false, "Executor của bạn không hỗ trợ hàm HTTP request (request / http_request)."
	end
	local key = string.gsub(tostring(apiCfg.apiKey or ""), "%s+", "")
	if #key < 10 then
		return false, "Chưa nhập Gemini API Key! Bấm nút 'API' ở góc trên để dán key (tạo miễn phí tại aistudio.google.com/apikey)."
	end
	local model = string.gsub(tostring(apiCfg.model or "gemini-3.5-flash-lite"), "%s+", "")
	if #model == 0 then model = "gemini-3.5-flash-lite" end

	local url = "https://generativelanguage.googleapis.com/v1beta/models/" .. model .. ":generateContent?key=" .. key
	local systemText = "Bạn là trợ lý phân tích cấu trúc game Roblox (đặc biệt là Bee Swarm Simulator). Trả lời ngắn gọn, rõ ràng bằng tiếng Việt dựa trên cây đối tượng / thuộc tính được cung cấp. Tập trung giải thích chức năng, đường dẫn, thuộc tính và cách đọc/theo dõi an toàn."
	local fullPrompt = "=== SELECTED ROBLOX INSTANCE ===\n" .. tostring(contextText or "None") .. "\n\n=== USER QUESTION ===\n" .. tostring(userPrompt or "Giải thích đối tượng này.")

	local payload = {
		system_instruction = {
			parts = { { text = systemText } },
		},
		contents = {
			{
				role = "user",
				parts = { { text = fullPrompt } },
			},
		},
		generationConfig = {
			temperature = 0.3,
			maxOutputTokens = 1024,
		},
	}

	local okEnc, body = pcall(HttpService.JSONEncode, HttpService, payload)
	if not okEnc then
		return false, "Lỗi mã hóa JSON: " .. tostring(body)
	end

	local okReq, res = pcall(req, {
		Url = url,
		Method = "POST",
		Headers = {
			["Content-Type"] = "application/json",
		},
		Body = body,
	})

	if not okReq or type(res) ~= "table" then
		return false, "Lỗi gửi request HTTP: " .. tostring(res)
	end

	local status = tonumber(res.StatusCode or res.Status) or 0
	local rawBody = tostring(res.Body or "")
	local okDec, data = pcall(HttpService.JSONDecode, HttpService, rawBody)

	if status ~= 200 then
		local errMsg = (okDec and type(data) == "table" and data.error and data.error.message) or string.sub(rawBody, 1, 220)
		return false, string.format("Gemini API lỗi (HTTP %d): %s", status, tostring(errMsg))
	end

	if okDec and type(data) == "table" and type(data.candidates) == "table" and data.candidates[1] then
		local parts = data.candidates[1].content and data.candidates[1].content.parts
		if type(parts) == "table" then
			local out = {}
			for _, p in ipairs(parts) do
				if type(p.text) == "string" then
					table.insert(out, p.text)
				end
			end
			if #out > 0 then
				return true, table.concat(out, "\n")
			end
		end
	end

	return false, "Không đọc được phản hồi từ Gemini API."
end

-- ============================================================================
-- UI BUILD (Obsidian & Champagne Gold)
-- ============================================================================
local COL_BG       = Color3.fromRGB(10, 10, 13)
local COL_PANEL    = Color3.fromRGB(16, 16, 21)
local COL_CARD     = Color3.fromRGB(22, 22, 28)
local COL_GOLD     = Color3.fromRGB(214, 178, 110)
local COL_GOLD_HI  = Color3.fromRGB(242, 222, 180)
local COL_TEXT     = Color3.fromRGB(236, 232, 224)
local COL_MUTED    = Color3.fromRGB(146, 142, 134)

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "AureliaDexAI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = guiParent

local isDesktop = ScreenGui.AbsoluteSize.X >= 850 and ScreenGui.AbsoluteSize.Y >= 500
local WIN_W = isDesktop and 760 or 464
local WIN_H = isDesktop and 440 or 292

local activeConns = {}
local function trackConn(c)
	table.insert(activeConns, c)
	return c
end

local function addCorner(parent, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
	return c
end

local function addStroke(parent, col, thick, trans)
	local s = Instance.new("UIStroke")
	s.Color = col or COL_GOLD
	s.Thickness = thick or 1
	s.Transparency = trans or 0.72
	s.Parent = parent
	return s
end

-- Main Window
local main = Instance.new("Frame")
main.Name = "MainWindow"
main.Size = UDim2.fromOffset(WIN_W, WIN_H)
main.Position = UDim2.new(0.5, -math.floor(WIN_W / 2), 0.5, -math.floor(WIN_H / 2))
main.BackgroundColor3 = COL_BG
main.BorderSizePixel = 0
main.ClipsDescendants = true
main.Parent = ScreenGui
addCorner(main, 14)
addStroke(main, COL_GOLD, 1.2, 0.55)

-- Minimized Floating Pill
local miniPill = Instance.new("TextButton")
miniPill.Name = "MiniPill"
miniPill.Size = UDim2.fromOffset(118, 30)
miniPill.Position = UDim2.new(0.5, -59, 0, 52)
miniPill.BackgroundColor3 = COL_BG
miniPill.TextColor3 = COL_GOLD_HI
miniPill.Font = Enum.Font.GothamSemibold
miniPill.TextSize = 11.5
miniPill.Text = "A  Dex++ AI"
miniPill.AutoButtonColor = false
miniPill.Visible = false
miniPill.Parent = ScreenGui
addCorner(miniPill, 15)
addStroke(miniPill, COL_GOLD, 1.1, 0.45)

-- Header
local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 42)
header.BackgroundColor3 = Color3.fromRGB(13, 13, 17)
header.BorderSizePixel = 0
header.Parent = main

local hdrLine = Instance.new("Frame", header)
hdrLine.Position = UDim2.new(0, 0, 1, -1)
hdrLine.Size = UDim2.new(1, 0, 0, 1)
hdrLine.BackgroundColor3 = COL_GOLD
hdrLine.BackgroundTransparency = 0.82
hdrLine.BorderSizePixel = 0

local logo = Instance.new("TextLabel", header)
logo.Size = UDim2.fromOffset(22, 22)
logo.Position = UDim2.new(0, 12, 0.5, -11)
logo.BackgroundColor3 = COL_GOLD
logo.Font = Enum.Font.GothamBold
logo.Text = "A"
logo.TextSize = 11.5
logo.TextColor3 = COL_BG
addCorner(logo, 11)

local titleLbl = Instance.new("TextLabel", header)
titleLbl.BackgroundTransparency = 1
titleLbl.Position = UDim2.new(0, 42, 0, 0)
titleLbl.Size = UDim2.new(0, 210, 1, 0)
titleLbl.Font = Enum.Font.GothamSemibold
titleLbl.Text = isDesktop and "A U R E L I A  •  DEX++ AI" or "AURELIA DEX++ AI"
titleLbl.TextSize = isDesktop and 12.5 or 11.5
titleLbl.TextColor3 = COL_GOLD_HI
titleLbl.TextXAlignment = Enum.TextXAlignment.Left

local function makeHdrBtn(txt, w, xOff, accent)
	local b = Instance.new("TextButton", header)
	b.Size = UDim2.fromOffset(w, 24)
	b.Position = UDim2.new(1, xOff, 0.5, -12)
	b.BackgroundColor3 = accent and Color3.fromRGB(50, 40, 24) or COL_CARD
	b.TextColor3 = accent and COL_GOLD_HI or COL_TEXT
	b.Font = Enum.Font.GothamSemibold
	b.TextSize = 11
	b.Text = txt
	b.AutoButtonColor = false
	b.BorderSizePixel = 0
	addCorner(b, 12)
	addStroke(b, COL_GOLD, 1, accent and 0.45 or 0.80)
	return b
end

local btnApi   = makeHdrBtn("API", 46, -150, true)
local btnMin   = makeHdrBtn("Min", 44, -98, false)
local btnClose = makeHdrBtn("X", 34, -46, false)

-- Dragging support for header & miniPill
local function enableDrag(handle, target)
	local dragging, dragStart, startPos
	trackConn(handle.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = inp.Position
			startPos = target.Position
		end
	end))
	trackConn(UserInputService.InputChanged:Connect(function(inp)
		if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
			local delta = inp.Position - dragStart
			target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end))
	trackConn(UserInputService.InputEnded:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end))
end

enableDrag(header, main)
enableDrag(miniPill, miniPill)

-- Body split: Left Explorer + Right Inspector
local body = Instance.new("Frame", main)
body.BackgroundTransparency = 1
body.Position = UDim2.new(0, 8, 0, 48)
body.Size = UDim2.new(1, -16, 1, -56)

local leftW = isDesktop and 290 or 184
local leftPane = Instance.new("Frame", body)
leftPane.Size = UDim2.new(0, leftW, 1, 0)
leftPane.BackgroundColor3 = COL_PANEL
leftPane.BorderSizePixel = 0
addCorner(leftPane, 10)
addStroke(leftPane, COL_GOLD, 1, 0.84)

local rightPane = Instance.new("Frame", body)
rightPane.Position = UDim2.new(0, leftW + 8, 0, 0)
rightPane.Size = UDim2.new(1, -(leftW + 8), 1, 0)
rightPane.BackgroundColor3 = COL_PANEL
rightPane.BorderSizePixel = 0
addCorner(rightPane, 10)
addStroke(rightPane, COL_GOLD, 1, 0.84)

-- Left pane: Search bar + Refresh
local searchBar = Instance.new("Frame", leftPane)
searchBar.Position = UDim2.new(0, 6, 0, 6)
searchBar.Size = UDim2.new(1, -12, 0, 26)
searchBar.BackgroundColor3 = COL_CARD
searchBar.BorderSizePixel = 0
addCorner(searchBar, 7)
addStroke(searchBar, COL_GOLD, 1, 0.82)

local searchBox = Instance.new("TextBox", searchBar)
searchBox.BackgroundTransparency = 1
searchBox.Position = UDim2.new(0, 8, 0, 0)
searchBox.Size = UDim2.new(1, -56, 1, 0)
searchBox.Font = Enum.Font.GothamMedium
searchBox.PlaceholderText = "Search name..."
searchBox.PlaceholderColor3 = COL_MUTED
searchBox.Text = ""
searchBox.TextColor3 = COL_TEXT
searchBox.TextSize = 11
searchBox.TextXAlignment = Enum.TextXAlignment.Left
searchBox.ClearTextOnFocus = false

local btnSearchClear = Instance.new("TextButton", searchBar)
btnSearchClear.Position = UDim2.new(1, -46, 0.5, -9)
btnSearchClear.Size = UDim2.fromOffset(18, 18)
btnSearchClear.BackgroundColor3 = Color3.fromRGB(32, 32, 40)
btnSearchClear.TextColor3 = COL_MUTED
btnSearchClear.Font = Enum.Font.GothamBold
btnSearchClear.TextSize = 10
btnSearchClear.Text = "X"
btnSearchClear.AutoButtonColor = false
addCorner(btnSearchClear, 9)

local btnRefresh = Instance.new("TextButton", searchBar)
btnRefresh.Position = UDim2.new(1, -24, 0.5, -9)
btnRefresh.Size = UDim2.fromOffset(20, 18)
btnRefresh.BackgroundColor3 = Color3.fromRGB(44, 36, 22)
btnRefresh.TextColor3 = COL_GOLD_HI
btnRefresh.Font = Enum.Font.GothamBold
btnRefresh.TextSize = 10
btnRefresh.Text = "R"
btnRefresh.AutoButtonColor = false
addCorner(btnRefresh, 9)

-- Explorer Scroll List
local treeScroll = Instance.new("ScrollingFrame", leftPane)
treeScroll.Position = UDim2.new(0, 6, 0, 38)
treeScroll.Size = UDim2.new(1, -12, 1, -44)
treeScroll.BackgroundTransparency = 1
treeScroll.BorderSizePixel = 0
treeScroll.ScrollBarThickness = 4
treeScroll.ScrollBarImageColor3 = COL_GOLD
treeScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
treeScroll.CanvasSize = UDim2.new()

local treeList = Instance.new("UIListLayout", treeScroll)
treeList.SortOrder = Enum.SortOrder.LayoutOrder
treeList.Padding = UDim.new(0, 2)

-- Right Pane: Sub-tabs ("Properties" | "AI Inspector")
local tabRow = Instance.new("Frame", rightPane)
tabRow.Position = UDim2.new(0, 6, 0, 6)
tabRow.Size = UDim2.new(1, -12, 0, 26)
tabRow.BackgroundTransparency = 1

local function makeSubTab(txt, xScale, xOff)
	local b = Instance.new("TextButton", tabRow)
	b.Position = UDim2.new(xScale, xOff, 0, 0)
	b.Size = UDim2.new(0.5, -3, 1, 0)
	b.BackgroundColor3 = COL_CARD
	b.TextColor3 = COL_MUTED
	b.Font = Enum.Font.GothamSemibold
	b.TextSize = 11.5
	b.Text = txt
	b.AutoButtonColor = false
	b.BorderSizePixel = 0
	addCorner(b, 7)
	addStroke(b, COL_GOLD, 1, 0.82)
	return b
end

local tabPropsBtn = makeSubTab("Properties", 0, 0)
local tabAiBtn    = makeSubTab("AI Inspector", 0.5, 3)

-- Properties View
local propsView = Instance.new("Frame", rightPane)
propsView.BackgroundTransparency = 1
propsView.Position = UDim2.new(0, 6, 0, 38)
propsView.Size = UDim2.new(1, -12, 1, -44)

local propsScroll = Instance.new("ScrollingFrame", propsView)
propsScroll.Size = UDim2.new(1, 0, 1, -34)
propsScroll.BackgroundColor3 = COL_BG
propsScroll.BorderSizePixel = 0
propsScroll.ScrollBarThickness = 4
propsScroll.ScrollBarImageColor3 = COL_GOLD
propsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
propsScroll.CanvasSize = UDim2.new()
addCorner(propsScroll, 8)
addStroke(propsScroll, COL_GOLD, 1, 0.86)

local propsText = Instance.new("TextLabel", propsScroll)
propsText.BackgroundTransparency = 1
propsText.Position = UDim2.new(0, 8, 0, 6)
propsText.Size = UDim2.new(1, -16, 0, 0)
propsText.AutomaticSize = Enum.AutomaticSize.Y
propsText.Font = Enum.Font.Code
propsText.TextSize = 11.5
propsText.TextColor3 = COL_TEXT
propsText.TextXAlignment = Enum.TextXAlignment.Left
propsText.TextYAlignment = Enum.TextYAlignment.Top
propsText.TextWrapped = true
propsText.Text = "Select any object in Explorer to inspect its properties, attributes, and children."

local propsBtnRow = Instance.new("Frame", propsView)
propsBtnRow.BackgroundTransparency = 1
propsBtnRow.Position = UDim2.new(0, 0, 1, -28)
propsBtnRow.Size = UDim2.new(1, 0, 0, 28)

local function makeActionBtn(parent, txt, xScale, wScale, xOff, wOff, accent)
	local b = Instance.new("TextButton", parent)
	b.Position = UDim2.new(xScale, xOff, 0, 0)
	b.Size = UDim2.new(wScale, wOff, 1, 0)
	b.BackgroundColor3 = accent and Color3.fromRGB(54, 43, 24) or COL_CARD
	b.TextColor3 = accent and COL_GOLD_HI or COL_TEXT
	b.Font = Enum.Font.GothamSemibold
	b.TextSize = 11
	b.Text = txt
	b.AutoButtonColor = false
	b.BorderSizePixel = 0
	addCorner(b, 7)
	addStroke(b, COL_GOLD, 1, accent and 0.45 or 0.80)
	return b
end

local btnCopyPath = makeActionBtn(propsBtnRow, "Copy Path", 0, 0.33, 0, -3, false)
local btnCopyTree = makeActionBtn(propsBtnRow, "Copy Tree", 0.33, 0.33, 2, -4, false)
local btnJumpAi   = makeActionBtn(propsBtnRow, "Ask AI >", 0.66, 0.34, 2, -2, true)

-- AI Inspector View
local aiView = Instance.new("Frame", rightPane)
aiView.BackgroundTransparency = 1
aiView.Position = UDim2.new(0, 6, 0, 38)
aiView.Size = UDim2.new(1, -12, 1, -44)
aiView.Visible = false

local aiCtxLbl = Instance.new("TextLabel", aiView)
aiCtxLbl.Size = UDim2.new(1, -86, 0, 20)
aiCtxLbl.BackgroundColor3 = COL_CARD
aiCtxLbl.Font = Enum.Font.Code
aiCtxLbl.TextSize = 10.5
aiCtxLbl.TextColor3 = COL_GOLD_HI
aiCtxLbl.TextXAlignment = Enum.TextXAlignment.Left
aiCtxLbl.TextTruncate = Enum.TextTruncate.AtEnd
aiCtxLbl.Text = " Context: (None selected)"
addCorner(aiCtxLbl, 6)

local btnTreeToggle = Instance.new("TextButton", aiView)
btnTreeToggle.Position = UDim2.new(1, -82, 0, 0)
btnTreeToggle.Size = UDim2.fromOffset(82, 20)
btnTreeToggle.BackgroundColor3 = Color3.fromRGB(44, 36, 22)
btnTreeToggle.TextColor3 = COL_GOLD_HI
btnTreeToggle.Font = Enum.Font.GothamSemibold
btnTreeToggle.TextSize = 10
btnTreeToggle.Text = "Tree: ON"
btnTreeToggle.AutoButtonColor = false
addCorner(btnTreeToggle, 6)
addStroke(btnTreeToggle, COL_GOLD, 1, 0.55)

-- Quick prompt chips
local chipRow = Instance.new("Frame", aiView)
chipRow.BackgroundTransparency = 1
chipRow.Position = UDim2.new(0, 0, 0, 24)
chipRow.Size = UDim2.new(1, 0, 0, 22)

local chip1 = makeActionBtn(chipRow, "Giai thich", 0, 0.33, 0, -3, false)
local chip2 = makeActionBtn(chipRow, "Cach track", 0.33, 0.33, 2, -4, false)
local chip3 = makeActionBtn(chipRow, "Soi update", 0.66, 0.34, 2, -2, false)

-- AI Response Box
local aiRespScroll = Instance.new("ScrollingFrame", aiView)
aiRespScroll.Position = UDim2.new(0, 0, 0, 50)
aiRespScroll.Size = UDim2.new(1, 0, 1, -84)
aiRespScroll.BackgroundColor3 = COL_BG
aiRespScroll.BorderSizePixel = 0
aiRespScroll.ScrollBarThickness = 4
aiRespScroll.ScrollBarImageColor3 = COL_GOLD
aiRespScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
aiRespScroll.CanvasSize = UDim2.new()
addCorner(aiRespScroll, 8)
addStroke(aiRespScroll, COL_GOLD, 1, 0.86)

local aiRespText = Instance.new("TextLabel", aiRespScroll)
aiRespText.BackgroundTransparency = 1
aiRespText.Position = UDim2.new(0, 8, 0, 6)
aiRespText.Size = UDim2.new(1, -16, 0, 0)
aiRespText.AutomaticSize = Enum.AutomaticSize.Y
aiRespText.Font = Enum.Font.GothamMedium
aiRespText.TextSize = 11.5
aiRespText.TextColor3 = COL_TEXT
aiRespText.TextXAlignment = Enum.TextXAlignment.Left
aiRespText.TextYAlignment = Enum.TextYAlignment.Top
aiRespText.TextWrapped = true
aiRespText.Text = "Chon 1 muc ben Explorer, bam 'API' de dan Gemini API Key (free tai aistudio.google.com/apikey), roi nhap cau hoi hoac bam nut goi y o tren."

-- AI Prompt Input Row
local aiInputRow = Instance.new("Frame", aiView)
aiInputRow.BackgroundTransparency = 1
aiInputRow.Position = UDim2.new(0, 0, 1, -28)
aiInputRow.Size = UDim2.new(1, 0, 0, 28)

local aiPromptWrap = Instance.new("Frame", aiInputRow)
aiPromptWrap.Size = UDim2.new(1, -110, 1, 0)
aiPromptWrap.BackgroundColor3 = COL_CARD
aiPromptWrap.BorderSizePixel = 0
addCorner(aiPromptWrap, 7)
addStroke(aiPromptWrap, COL_GOLD, 1, 0.80)

local aiPromptBox = Instance.new("TextBox", aiPromptWrap)
aiPromptBox.BackgroundTransparency = 1
aiPromptBox.Position = UDim2.new(0, 8, 0, 0)
aiPromptBox.Size = UDim2.new(1, -12, 1, 0)
aiPromptBox.Font = Enum.Font.GothamMedium
aiPromptBox.PlaceholderText = "Hoi AI ve muc dang chon..."
aiPromptBox.PlaceholderColor3 = COL_MUTED
aiPromptBox.Text = ""
aiPromptBox.TextColor3 = COL_TEXT
aiPromptBox.TextSize = 11
aiPromptBox.TextXAlignment = Enum.TextXAlignment.Left
aiPromptBox.ClearTextOnFocus = false

local btnSendAi = Instance.new("TextButton", aiInputRow)
btnSendAi.Position = UDim2.new(1, -104, 0, 0)
btnSendAi.Size = UDim2.fromOffset(54, 28)
btnSendAi.BackgroundColor3 = COL_GOLD
btnSendAi.TextColor3 = COL_BG
btnSendAi.Font = Enum.Font.GothamBold
btnSendAi.TextSize = 11
btnSendAi.Text = "Send"
btnSendAi.AutoButtonColor = false
addCorner(btnSendAi, 7)

local btnCopyAi = Instance.new("TextButton", aiInputRow)
btnCopyAi.Position = UDim2.new(1, -46, 0, 0)
btnCopyAi.Size = UDim2.fromOffset(46, 28)
btnCopyAi.BackgroundColor3 = COL_CARD
btnCopyAi.TextColor3 = COL_TEXT
btnCopyAi.Font = Enum.Font.GothamSemibold
btnCopyAi.TextSize = 10.5
btnCopyAi.Text = "Copy"
btnCopyAi.AutoButtonColor = false
addCorner(btnCopyAi, 7)
addStroke(btnCopyAi, COL_GOLD, 1, 0.80)

-- API Settings Modal Overlay
local apiModal = Instance.new("Frame", main)
apiModal.Name = "ApiModal"
apiModal.Size = UDim2.fromScale(1, 1)
apiModal.BackgroundColor3 = Color3.fromRGB(4, 4, 6)
apiModal.BackgroundTransparency = 0.25
apiModal.Visible = false
apiModal.ZIndex = 40

local apiCard = Instance.new("Frame", apiModal)
apiCard.AnchorPoint = Vector2.new(0.5, 0.5)
apiCard.Position = UDim2.fromScale(0.5, 0.5)
apiCard.Size = UDim2.fromOffset(isDesktop and 420 or 370, 266)
apiCard.BackgroundColor3 = Color3.fromRGB(14, 14, 19)
apiCard.BorderSizePixel = 0
apiCard.ZIndex = 41
addCorner(apiCard, 12)
addStroke(apiCard, COL_GOLD, 1.2, 0.45)

local apiTitle = Instance.new("TextLabel", apiCard)
apiTitle.BackgroundTransparency = 1
apiTitle.Position = UDim2.new(0, 14, 0, 10)
apiTitle.Size = UDim2.new(1, -50, 0, 22)
apiTitle.Font = Enum.Font.GothamBold
apiTitle.TextSize = 13
apiTitle.TextColor3 = COL_GOLD_HI
apiTitle.TextXAlignment = Enum.TextXAlignment.Left
apiTitle.Text = "Gemini API Settings (Local Only)"
apiTitle.ZIndex = 42

local btnCloseApi = Instance.new("TextButton", apiCard)
btnCloseApi.Position = UDim2.new(1, -34, 0, 10)
btnCloseApi.Size = UDim2.fromOffset(22, 22)
btnCloseApi.BackgroundColor3 = COL_CARD
btnCloseApi.TextColor3 = COL_TEXT
btnCloseApi.Font = Enum.Font.GothamBold
btnCloseApi.TextSize = 11
btnCloseApi.Text = "X"
btnCloseApi.ZIndex = 42
addCorner(btnCloseApi, 11)

local keyLbl = Instance.new("TextLabel", apiCard)
keyLbl.BackgroundTransparency = 1
keyLbl.Position = UDim2.new(0, 14, 0, 38)
keyLbl.Size = UDim2.new(1, -28, 0, 16)
keyLbl.Font = Enum.Font.GothamMedium
keyLbl.TextSize = 10.5
keyLbl.TextColor3 = COL_MUTED
keyLbl.TextXAlignment = Enum.TextXAlignment.Left
keyLbl.Text = "Gemini API Key (aistudio.google.com/apikey):"
keyLbl.ZIndex = 42

local keyBoxWrap = Instance.new("Frame", apiCard)
keyBoxWrap.Position = UDim2.new(0, 14, 0, 56)
keyBoxWrap.Size = UDim2.new(1, -28, 0, 28)
keyBoxWrap.BackgroundColor3 = COL_BG
keyBoxWrap.ZIndex = 42
addCorner(keyBoxWrap, 7)
addStroke(keyBoxWrap, COL_GOLD, 1, 0.72)

local keyBox = Instance.new("TextBox", keyBoxWrap)
keyBox.BackgroundTransparency = 1
keyBox.Position = UDim2.new(0, 8, 0, 0)
keyBox.Size = UDim2.new(1, -16, 1, 0)
keyBox.Font = Enum.Font.Code
keyBox.PlaceholderText = "AIzaSy..."
keyBox.PlaceholderColor3 = COL_MUTED
keyBox.Text = apiCfg.apiKey
keyBox.TextColor3 = COL_TEXT
keyBox.TextSize = 11
keyBox.TextXAlignment = Enum.TextXAlignment.Left
keyBox.ClearTextOnFocus = false
keyBox.ZIndex = 43

local modelLbl = Instance.new("TextLabel", apiCard)
modelLbl.BackgroundTransparency = 1
modelLbl.Position = UDim2.new(0, 14, 0, 92)
modelLbl.Size = UDim2.new(1, -28, 0, 16)
modelLbl.Font = Enum.Font.GothamMedium
modelLbl.TextSize = 10.5
modelLbl.TextColor3 = COL_MUTED
modelLbl.TextXAlignment = Enum.TextXAlignment.Left
modelLbl.Text = "Model (chon nhanh hoac tu nhap):"
modelLbl.ZIndex = 42

local modelBoxWrap = Instance.new("Frame", apiCard)
modelBoxWrap.Position = UDim2.new(0, 14, 0, 110)
modelBoxWrap.Size = UDim2.new(1, -118, 0, 26)
modelBoxWrap.BackgroundColor3 = COL_BG
modelBoxWrap.ZIndex = 42
addCorner(modelBoxWrap, 7)
addStroke(modelBoxWrap, COL_GOLD, 1, 0.72)

local modelBox = Instance.new("TextBox", modelBoxWrap)
modelBox.BackgroundTransparency = 1
modelBox.Position = UDim2.new(0, 8, 0, 0)
modelBox.Size = UDim2.new(1, -16, 1, 0)
modelBox.Font = Enum.Font.Code
modelBox.Text = apiCfg.model
modelBox.TextColor3 = COL_GOLD_HI
modelBox.TextSize = 11
modelBox.TextXAlignment = Enum.TextXAlignment.Left
modelBox.ClearTextOnFocus = false
modelBox.ZIndex = 43

local btnFetchModels = Instance.new("TextButton", apiCard)
btnFetchModels.Position = UDim2.new(1, -100, 0, 110)
btnFetchModels.Size = UDim2.fromOffset(86, 26)
btnFetchModels.BackgroundColor3 = Color3.fromRGB(48, 39, 25)
btnFetchModels.TextColor3 = COL_GOLD_HI
btnFetchModels.Font = Enum.Font.GothamSemibold
btnFetchModels.TextSize = 10
btnFetchModels.Text = "Fetch Models"
btnFetchModels.AutoButtonColor = false
btnFetchModels.ZIndex = 42
addCorner(btnFetchModels, 7)
addStroke(btnFetchModels, COL_GOLD, 1, 0.55)

local modelListScroll = Instance.new("ScrollingFrame", apiCard)
modelListScroll.Position = UDim2.new(0, 14, 0, 142)
modelListScroll.Size = UDim2.new(1, -28, 0, 54)
modelListScroll.BackgroundColor3 = COL_BG
modelListScroll.BorderSizePixel = 0
modelListScroll.ScrollBarThickness = 3
modelListScroll.ScrollBarImageColor3 = COL_GOLD
modelListScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
modelListScroll.CanvasSize = UDim2.new()
modelListScroll.ZIndex = 42
addCorner(modelListScroll, 7)
addStroke(modelListScroll, COL_GOLD, 1, 0.84)

local modelListLayout = Instance.new("UIListLayout", modelListScroll)
modelListLayout.SortOrder = Enum.SortOrder.LayoutOrder
modelListLayout.Padding = UDim.new(0, 2)

local function populateModelList(list)
	for _, c in ipairs(modelListScroll:GetChildren()) do
		if not c:IsA("UIListLayout") then c:Destroy() end
	end
	for idx, mName in ipairs(list) do
		local pb = Instance.new("TextButton", modelListScroll)
		pb.Size = UDim2.new(1, -4, 0, 20)
		pb.BackgroundColor3 = (mName == modelBox.Text) and Color3.fromRGB(54, 43, 24) or COL_CARD
		pb.TextColor3 = (mName == modelBox.Text) and COL_GOLD_HI or COL_TEXT
		pb.Font = Enum.Font.Code
		pb.TextSize = 10
		pb.TextXAlignment = Enum.TextXAlignment.Left
		pb.Text = "  " .. mName
		pb.AutoButtonColor = false
		pb.LayoutOrder = idx
		pb.ZIndex = 43
		addCorner(pb, 5)
		pb.MouseButton1Click:Connect(function()
			modelBox.Text = mName
			populateModelList(list)
		end)
	end
end

populateModelList({ "gemini-3.5-flash-lite", "gemini-3.5-flash", "gemini-3-pro", "gemini-2.5-pro" })

local apiStatus = Instance.new("TextLabel", apiCard)
apiStatus.BackgroundTransparency = 1
apiStatus.Position = UDim2.new(0, 14, 0, 202)
apiStatus.Size = UDim2.new(1, -28, 0, 16)
apiStatus.Font = Enum.Font.GothamMedium
apiStatus.TextSize = 10
apiStatus.TextColor3 = COL_GOLD
apiStatus.TextXAlignment = Enum.TextXAlignment.Left
apiStatus.Text = #apiCfg.apiKey > 10 and "Da nap API Key tu file local." or "Chua co API Key."
apiStatus.ZIndex = 42

local btnSaveApi = Instance.new("TextButton", apiCard)
btnSaveApi.Position = UDim2.new(0, 14, 1, -38)
btnSaveApi.Size = UDim2.new(0.62, -16, 0, 26)
btnSaveApi.BackgroundColor3 = COL_GOLD
btnSaveApi.TextColor3 = COL_BG
btnSaveApi.Font = Enum.Font.GothamBold
btnSaveApi.TextSize = 11
btnSaveApi.Text = "Save Key Locally"
btnSaveApi.AutoButtonColor = false
btnSaveApi.ZIndex = 42
addCorner(btnSaveApi, 7)

local btnClearApi = Instance.new("TextButton", apiCard)
btnClearApi.Position = UDim2.new(0.62, 4, 1, -38)
btnClearApi.Size = UDim2.new(0.38, -18, 0, 26)
btnClearApi.BackgroundColor3 = Color3.fromRGB(48, 22, 24)
btnClearApi.TextColor3 = Color3.fromRGB(252, 180, 180)
btnClearApi.Font = Enum.Font.GothamSemibold
btnClearApi.TextSize = 10.5
btnClearApi.Text = "Clear Key"
btnClearApi.AutoButtonColor = false
btnClearApi.ZIndex = 42
addCorner(btnClearApi, 7)

-- ============================================================================
-- EXPLORER & INSPECTOR LOGIC
-- ============================================================================
local selectedInst = nil
local expandedNodes = {}
local aiBusy = false
local rootServices = {
	workspace,
	game:GetService("ReplicatedStorage"),
	Players,
	game:GetService("Lighting"),
	game:GetService("StarterGui"),
	game:GetService("StarterPack"),
	game:GetService("ReplicatedFirst"),
	game:GetService("SoundService"),
}

local function setActiveTab(which)
	local isProps = (which == "props")
	propsView.Visible = isProps
	aiView.Visible = not isProps
	tabPropsBtn.BackgroundColor3 = isProps and Color3.fromRGB(50, 40, 24) or COL_CARD
	tabPropsBtn.TextColor3 = isProps and COL_GOLD_HI or COL_MUTED
	tabAiBtn.BackgroundColor3 = (not isProps) and Color3.fromRGB(50, 40, 24) or COL_CARD
	tabAiBtn.TextColor3 = (not isProps) and COL_GOLD_HI or COL_MUTED
end

local function updateSelectionView()
	if not selectedInst then
		propsText.Text = "Select any object in Explorer to inspect its properties, attributes, and children."
		aiCtxLbl.Text = " Context: (None selected)"
		return
	end
	propsText.Text = serializeInstance(selectedInst, true)
	local okC, ch = pcall(function() return selectedInst:GetChildren() end)
	local n = (okC and ch) and #ch or 0
	aiCtxLbl.Text = string.format(" %s [%s, %d]", selectedInst.Name, selectedInst.ClassName, n)
end

local rebuildTree
local function makeTreeRow(inst, depth, orderIdx, isSearchHit)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -4, 0, 22)
	row.BackgroundColor3 = (inst == selectedInst) and Color3.fromRGB(54, 43, 24) or Color3.fromRGB(20, 20, 26)
	row.BorderSizePixel = 0
	row.LayoutOrder = orderIdx
	row.Parent = treeScroll
	addCorner(row, 5)

	local padLeft = math.min(depth * 12, 84)
	local okC, children = pcall(function() return inst:GetChildren() end)
	local hasChildren = (okC and children and #children > 0) and (not isSearchHit)

	if hasChildren then
		local expBtn = Instance.new("TextButton", row)
		expBtn.Position = UDim2.new(0, 3 + padLeft, 0.5, -8)
		expBtn.Size = UDim2.fromOffset(16, 16)
		expBtn.BackgroundTransparency = 1
		expBtn.Font = Enum.Font.Code
		expBtn.TextSize = 12
		expBtn.TextColor3 = COL_GOLD
		expBtn.Text = expandedNodes[inst] and "-" or "+"
		expBtn.MouseButton1Click:Connect(function()
			expandedNodes[inst] = not expandedNodes[inst]
			rebuildTree()
		end)
	end

	local selBtn = Instance.new("TextButton", row)
	selBtn.BackgroundTransparency = 1
	selBtn.Position = UDim2.new(0, 20 + padLeft, 0, 0)
	selBtn.Size = UDim2.new(1, -(24 + padLeft), 1, 0)
	selBtn.Font = Enum.Font.GothamMedium
	selBtn.TextSize = 11
	selBtn.TextColor3 = (inst == selectedInst) and COL_GOLD_HI or COL_TEXT
	selBtn.TextXAlignment = Enum.TextXAlignment.Left
	selBtn.TextTruncate = Enum.TextTruncate.AtEnd
	selBtn.Text = inst.Name .. "  [" .. inst.ClassName .. "]"
	selBtn.MouseButton1Click:Connect(function()
		selectedInst = inst
		updateSelectionView()
		rebuildTree()
	end)
end

local function makeInfoRow(txt, depth, orderIdx)
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -4, 0, 18)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.Code
	lbl.TextSize = 10
	lbl.TextColor3 = COL_MUTED
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = string.rep("  ", depth + 1) .. txt
	lbl.LayoutOrder = orderIdx
	lbl.Parent = treeScroll
end

local searchToken = 0
rebuildTree = function()
	searchToken = searchToken + 1
	local myToken = searchToken
	for _, c in ipairs(treeScroll:GetChildren()) do
		if not c:IsA("UIListLayout") then c:Destroy() end
	end

	local query = string.lower(string.gsub(searchBox.Text or "", "^%s*(.-)%s*$", "%1"))
	local order = 0

	if #query >= 2 then
		task.spawn(function()
			local hits = 0
			local scanned = 0
			local roots = { workspace, game:GetService("ReplicatedStorage"), Players }
			for _, r in ipairs(roots) do
				local okD, desc = pcall(function() return r:GetDescendants() end)
				if okD and desc then
					for i = 1, #desc do
						if myToken ~= searchToken then return end
						local d = desc[i]
						if d and d.Parent and string.find(string.lower(d.Name), query, 1, true) then
							order = order + 1
							hits = hits + 1
							makeTreeRow(d, 0, order, true)
							if hits >= 80 then
								order = order + 1
								makeInfoRow("... (showing first 80 matches)", 0, order)
								return
							end
						end
						scanned = scanned + 1
						if scanned % 600 == 0 then
							RunService.Heartbeat:Wait()
						end
					end
				end
			end
			if hits == 0 and myToken == searchToken then
				makeInfoRow("No matches for '" .. query .. "'", 0, 1)
			end
		end)
		return
	end

	local function renderNode(inst, depth)
		order = order + 1
		makeTreeRow(inst, depth, order, false)
		if expandedNodes[inst] then
			local okC, children = pcall(function() return inst:GetChildren() end)
			if okC and children then
				table.sort(children, function(a, b) return string.lower(a.Name) < string.lower(b.Name) end)
				local maxShow = math.min(#children, 120)
				for i = 1, maxShow do
					renderNode(children[i], depth + 1)
				end
				if #children > maxShow then
					order = order + 1
					makeInfoRow(string.format("... (+%d more items)", #children - maxShow), depth + 1, order)
				end
			end
		end
	end

	for _, svc in ipairs(rootServices) do
		renderNode(svc, 0)
	end
end

-- Smart game snapshot + keyword scan when no specific object is selected
local function buildAutoScanContext(userPrompt)
	local lines = {}
	local kwList = {}
	local stopWords = {
		["tim"] = true, ["muc"] = true, ["cai"] = true, ["nay"] = true, ["nao"] = true,
		["cho"] = true, ["toi"] = true, ["xem"] = true, ["dau"] = true, ["the"] = true,
		["and"] = true, ["for"] = true, ["find"] = true, ["where"] = true, ["what"] = true,
	}
	for w in string.gmatch(string.lower(tostring(userPrompt or "")), "[%a%d_]+") do
		if #w >= 3 and not stopWords[w] then
			table.insert(kwList, w)
		end
	end

	if #kwList > 0 then
		table.insert(lines, "Auto-scan matches for keywords (" .. table.concat(kwList, ", ") .. "):")
		local hits = 0
		local roots = { workspace, game:GetService("ReplicatedStorage") }
		for _, r in ipairs(roots) do
			local okD, desc = pcall(function() return r:GetDescendants() end)
			if okD and desc then
				for i = 1, #desc do
					local d = desc[i]
					if d and d.Parent then
						local lname = string.lower(d.Name)
						local matched = false
						for _, kw in ipairs(kwList) do
							if string.find(lname, kw, 1, true) then
								matched = true
								break
							end
						end
						if matched then
							hits = hits + 1
							table.insert(lines, string.format("  - %s [%s]", getLuaPath(d), d.ClassName))
							if hits >= 45 then break end
						end
					end
				end
			end
			if hits >= 45 then break end
		end
		if hits == 0 then
			table.insert(lines, "  (No direct name matches in Workspace / ReplicatedStorage)")
		end
	end

	table.insert(lines, "\nWorkspace top-level folders:")
	local okW, wCh = pcall(function() return workspace:GetChildren() end)
	if okW and wCh then
		local names = {}
		for i = 1, math.min(#wCh, 45) do
			table.insert(names, wCh[i].Name .. "[" .. wCh[i].ClassName .. "]")
		end
		table.insert(lines, "  " .. table.concat(names, ", "))
	end

	table.insert(lines, "\nReplicatedStorage top-level items:")
	local okR, rCh = pcall(function() return game:GetService("ReplicatedStorage"):GetChildren() end)
	if okR and rCh then
		local names = {}
		for i = 1, math.min(#rCh, 45) do
			table.insert(names, rCh[i].Name .. "[" .. rCh[i].ClassName .. "]")
		end
		table.insert(lines, "  " .. table.concat(names, ", "))
	end

	return table.concat(lines, "\n")
end

-- Button Actions
local function askAiNow(promptStr)
	if aiBusy then return end
	local q = string.gsub(tostring(promptStr or aiPromptBox.Text or ""), "^%s*(.-)%s*$", "%1")
	if #q == 0 then
		q = "Giải thích ngắn gọn đối tượng này dùng để làm gì trong game và các thông tin quan trọng của nó."
	end
	aiBusy = true
	btnSendAi.Text = "..."
	aiRespText.Text = "Dang quet & hoi Gemini (" .. tostring(apiCfg.model) .. ")..."
	task.spawn(function()
		local ctx = selectedInst and serializeInstance(selectedInst, apiCfg.includeTree) or buildAutoScanContext(q)
		local ok, reply = callGeminiAI(q, ctx)
		aiRespText.Text = ok and reply or ("[Loi] " .. tostring(reply))
		btnSendAi.Text = "Send"
		aiBusy = false
	end)
end

tabPropsBtn.MouseButton1Click:Connect(function() setActiveTab("props") end)
tabAiBtn.MouseButton1Click:Connect(function() setActiveTab("ai") end)
btnJumpAi.MouseButton1Click:Connect(function() setActiveTab("ai") end)

btnCopyPath.MouseButton1Click:Connect(function()
	if not selectedInst then return end
	local p = getLuaPath(selectedInst)
	btnCopyPath.Text = copyToClipboard(p) and "Copied!" or "NoClip"
	task.delay(1.2, function() btnCopyPath.Text = "Copy Path" end)
end)

btnCopyTree.MouseButton1Click:Connect(function()
	if not selectedInst then return end
	local dump = serializeInstance(selectedInst, true)
	btnCopyTree.Text = copyToClipboard(dump) and "Copied!" or "NoClip"
	task.delay(1.2, function() btnCopyTree.Text = "Copy Tree" end)
end)

btnTreeToggle.MouseButton1Click:Connect(function()
	apiCfg.includeTree = not apiCfg.includeTree
	btnTreeToggle.Text = apiCfg.includeTree and "Tree: ON" or "Tree: OFF"
	btnTreeToggle.BackgroundColor3 = apiCfg.includeTree and Color3.fromRGB(44, 36, 22) or COL_CARD
	btnTreeToggle.TextColor3 = apiCfg.includeTree and COL_GOLD_HI or COL_MUTED
end)

chip1.MouseButton1Click:Connect(function()
	aiPromptBox.Text = "Giải thích ngắn gọn đối tượng này dùng để làm gì trong Bee Swarm Simulator."
	askAiNow(aiPromptBox.Text)
end)
chip2.MouseButton1Click:Connect(function()
	aiPromptBox.Text = "Chỉ cách đọc/track đối tượng này an toàn (read-only) trong Luau."
	askAiNow(aiPromptBox.Text)
end)
chip3.MouseButton1Click:Connect(function()
	aiPromptBox.Text = "Phân tích cây đối tượng này xem có dấu hiệu của Blob, Rune, Toy hoặc sự kiện update mới nào không."
	askAiNow(aiPromptBox.Text)
end)

btnSendAi.MouseButton1Click:Connect(function() askAiNow(aiPromptBox.Text) end)
aiPromptBox.FocusLost:Connect(function(enterPressed)
	if enterPressed then askAiNow(aiPromptBox.Text) end
end)
btnCopyAi.MouseButton1Click:Connect(function()
	btnCopyAi.Text = copyToClipboard(aiRespText.Text) and "OK!" or "Err"
	task.delay(1.2, function() btnCopyAi.Text = "Copy" end)
end)

btnApi.MouseButton1Click:Connect(function()
	keyBox.Text = apiCfg.apiKey
	modelBox.Text = apiCfg.model
	apiModal.Visible = true
end)
btnCloseApi.MouseButton1Click:Connect(function() apiModal.Visible = false end)
btnSaveApi.MouseButton1Click:Connect(function()
	apiCfg.apiKey = string.gsub(keyBox.Text or "", "%s+", "")
	apiCfg.model = string.gsub(modelBox.Text or "gemini-3.5-flash-lite", "%s+", "")
	if #apiCfg.model == 0 then apiCfg.model = "gemini-3.5-flash-lite" end
	local saved = saveLocalApiCfg()
	apiStatus.Text = saved and ("Da luu local (" .. apiCfg.model .. ")") or "Da ap dung (executor khong ho tro writefile)"
end)
btnClearApi.MouseButton1Click:Connect(function()
	clearLocalApiCfg()
	keyBox.Text = ""
	apiStatus.Text = "Da xoa API Key local."
end)

btnFetchModels.MouseButton1Click:Connect(function()
	local req = getHttpRequest()
	if not req then
		apiStatus.Text = "Executor khong ho tro HTTP request."
		return
	end
	local k = string.gsub(keyBox.Text or apiCfg.apiKey or "", "%s+", "")
	if #k < 10 then
		apiStatus.Text = "Hay dan Gemini API Key truoc khi Fetch."
		return
	end
	btnFetchModels.Text = "..."
	apiStatus.Text = "Dang tai danh sach model moi nhat tu Google..."
	task.spawn(function()
		local okReq, res = pcall(req, {
			Url = "https://generativelanguage.googleapis.com/v1beta/models?key=" .. k,
			Method = "GET",
		})
		btnFetchModels.Text = "Fetch Models"
		if not okReq or type(res) ~= "table" or tonumber(res.StatusCode or res.Status) ~= 200 then
			apiStatus.Text = "Fetch that bai (kiem tra lai API Key)."
			return
		end
		local okDec, data = pcall(HttpService.JSONDecode, HttpService, tostring(res.Body or ""))
		if not okDec or type(data) ~= "table" or type(data.models) ~= "table" then
			apiStatus.Text = "Khong doc duoc danh sach model."
			return
		end
		local found = {}
		for _, m in ipairs(data.models) do
			if type(m.name) == "string" and type(m.supportedGenerationMethods) == "table" then
				local canGen = false
				for _, meth in ipairs(m.supportedGenerationMethods) do
					if meth == "generateContent" then canGen = true break end
				end
				if canGen then
					local shortId = string.gsub(m.name, "^models/", "")
					if string.find(shortId, "gemini", 1, true) then
						table.insert(found, shortId)
					end
				end
			end
		end
		table.sort(found, function(a, b) return a > b end)
		if #found > 0 then
			populateModelList(found)
			apiStatus.Text = "Da tai " .. tostring(#found) .. " model (chon 1 dong roi Save)."
		else
			apiStatus.Text = "Khong tim thay model generateContent nao."
		end
	end)
end)

btnSearchClear.MouseButton1Click:Connect(function()
	searchBox.Text = ""
	rebuildTree()
end)
btnRefresh.MouseButton1Click:Connect(function()
	updateSelectionView()
	rebuildTree()
end)
searchBox.FocusLost:Connect(function()
	rebuildTree()
end)

btnMin.MouseButton1Click:Connect(function()
	main.Visible = false
	miniPill.Visible = true
end)
miniPill.MouseButton1Click:Connect(function()
	miniPill.Visible = false
	main.Visible = true
end)
btnClose.MouseButton1Click:Connect(function()
	for _, c in ipairs(activeConns) do
		pcall(function() c:Disconnect() end)
	end
	ScreenGui:Destroy()
end)

-- Initial render
setActiveTab("props")
expandedNodes[workspace] = false
rebuildTree()
