if game.PlaceId ~= 99849799653047 then notify("Merge Diggers Auto", "Join Merge Diggers first", 5) return end
if _G.MergeDiggersAuto then _G.MergeDiggersAuto.Unload() end

local plrs = game:GetService("Players")
local rs = game:GetService("ReplicatedStorage")
local hs = game:GetService("HttpService")

local plr = plrs.LocalPlayer
local Gui = plr:FindFirstChild("PlayerGui")
local World = workspace:FindFirstChild("MergeDiggersWorld")
local Request = rs:FindFirstChild("MergeDiggers"):FindFirstChild("Request")

if not _G.VantaUI then loadstring(game:HttpGet("https://raw.githubusercontent.com/VantaHacker/VantaH-Matcha/refs/heads/main/VantaUI.lua"))() end
local VantaUI = _G.VantaUI

local folder = "MergeDiggers"
local configPath = "MergeDiggers/config.json"
local clickTolerance = 5
local pauseKey = 0x75
local claimSeconds = 300
local rewardCount = 7
local blankX, blankY = 400, 560
local suffixes = {"K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc", "Ud", "Dd", "Td", "Qad", "Qid", "Sxd", "Spd", "Ocd"}
local suffixPower = {[""] = 1}
for i=1,#suffixes do suffixPower[suffixes[i]] = 1000 ^ i end

local Settings = {Buy = true, Merge = true, Drop = true, Claim = true, ClickDelay = 0.35}
local State = {Running = true, Enabled = false, Status = "Off", Bought = 0, Merged = 0, Dropped = 0, Claimed = 0, BuyFails = 0, BuyPause = 0, PairTime = 0, LastClaim = 0, DropTime = 0, LastY = 0, KeyDown = false}
_G.MergeDiggersAuto = State
local Window

local function saveConfig()
	pcall(function()
		if not isfolder(folder) then makefolder(folder) end
		writefile(configPath, hs:JSONEncode(Settings))
	end)
end

local function loadConfig()
	pcall(function()
		if not isfile(configPath) then return end
		local Saved = hs:JSONDecode(readfile(configPath))
		for key, value in Settings do
			if type(Saved[key]) == type(value) then Settings[key] = Saved[key] end
		end
	end)
end

local function child(Parent, ...)
	local Current = Parent
	for _, name in {...} do
		if not Current then return end
		Current = Current:FindFirstChild(name)
	end

	return Current
end

local function textOf(Label)
	local text = Label and Label.Text
	if type(text) ~= "string" then return "" end

	return text
end

local function amount(text)
	local number, suffix = string.match(string.gsub(text, "[%$,%s]", ""), "^([%d%.]+)(%a*)$")
	local power = suffix and suffixPower[suffix]
	number = tonumber(number)
	if not (number and power) then return end

	return number * power
end

local function box(Object)
	local position = Object and Object.AbsolutePosition
	local size = Object and Object.AbsoluteSize
	if not (position and size) then return end

	return position.X, position.Y, size.X, size.Y
end

local function guiScale()
	local _, _, width = box(child(Gui, "MergeDiggersPopup", "TextButton"))
	if not width or width < 100 then return end

	return workspace.CurrentCamera.ViewportSize.X / width
end

local function findButtons()
	local Controls = child(Gui, "MergeDiggersUI", "Controls")
	if not Controls then return end

	local BuyButton, DropButton
	for _, Holder in Controls:GetChildren() do
		local Button = Holder:FindFirstChild("ConfirmButton")
		if Button then
			if Button:FindFirstChild("Trash") then BuyButton = Button
			elseif textOf(Button:FindFirstChild("CONFIRM")) == "DROP!" then DropButton = Button end
		end
	end

	return BuyButton, DropButton
end

local function readPrice(BuyButton)
	local bestX, price = -1, nil
	for _, Holder in BuyButton:GetChildren() do
		local Label = Holder.Name == "Frame" and Holder:FindFirstChild("CONFIRM")
		local x = Label and box(Label)
		if x and x > bestX then bestX = x price = amount(textOf(Label)) end
	end

	return price
end

local function readCoins()
	local Hud = child(Gui, "MergeDiggersHUD")
	if not Hud then return end
	for _, Holder in Hud:GetChildren() do
		if Holder.Name == "Frame" and Holder:FindFirstChild("Coin") then return amount(textOf(Holder:FindFirstChild("MoneyCount"))) end
	end
end

local function readBoard()
	local Slots, Tools = 0, {}
	local Board = World and World:FindFirstChild("Board")
	if not Board then return Slots, Tools end

	for _, Object in Board:GetChildren() do
		if Object.ClassName == "Model" then
			local Root = Object:FindFirstChild("Root")
			local position = Root and Root.Position
			if position then table.insert(Tools, {Name = Object.Name, Position = position}) end
		elseif Object.ClassName == "Part" then
			local size = Object.Size
			if size and math.abs(size.X - 3.7) < 0.15 and math.abs(size.Y - 3.7) < 0.15 then Slots = Slots + 1 end
		end
	end

	return Slots, Tools
end

local function findPair(Tools)
	local Seen = {}
	for _, Tool in Tools do
		if Seen[Tool.Name] then return Seen[Tool.Name], Tool end
		Seen[Tool.Name] = Tool
	end
end

local function autoMergeOn()
	return textOf(child(Gui, "MergeDiggersUI", "MergeSide", "AutoMerge", "Button", "Price")) == "ON"
end

local function autoDropOn()
	local Button = child(Gui, "MergeDiggersUI", "TimedSide", "TimedOffer", "Button")
	local offer = textOf(child(Button, "Timer"))
	local price = textOf(child(Button, "Price"))

	return offer == "Auto Drop" and string.match(price, "^[%d:]+$") ~= nil and string.find(price, ":", 1, true) ~= nil
end

local function allowed()
	return State.Running and State.Enabled and isrbxactive() and not Window.Visible
end

local function nearRobux(x, y, scale)
	local Root = child(Gui, "MergeDiggersUI")
	local Risky = {child(Root, "TimedSide", "TimedOffer", "Button", "Hit"), child(Root, "AutoBuySide", "AutoBuy", "Button", "Hit"), child(Root, "MergeSide", "AutoMerge", "Button", "Hit")}
	for _, Button in Risky do
		local left, top, width, height = box(Button)
		if left and x > (left - 6) * scale and x < (left + width + 6) * scale and y > (top - 6) * scale and y < (top + height + 6) * scale then return true end
	end

	return false
end

local function aim(targetX, targetY)
	local Mouse = plr:GetMouse()
	local moveX, moveY = targetX, targetY
	for i=1,6 do
		if not allowed() then return false end
		mousemoveabs(math.floor(moveX), math.floor(moveY))
		task.wait(0.05)

		local errorX = targetX - Mouse.X
		local errorY = targetY - Mouse.Y
		if math.abs(errorX) <= clickTolerance and math.abs(errorY) <= clickTolerance then return true end
		moveX = moveX + errorX
		moveY = moveY + errorY
	end

	return false
end

local function clickAt(x, y, scale)
	if nearRobux(x, y, scale) then State.Status = "Blocked a click near a Robux button" return false end
	if not aim(x, y) or not allowed() then return false end
	mouse1click()

	return true
end

local function clickButton(Button, scale)
	local x, y, width, height = box(Button)
	if not x or width < 10 or y < 0 then return false end

	return clickAt((x + width / 2) * scale, (y + height / 2) * scale, scale)
end

local function clearPopup(scale)
	State.Status = "Clearing a popup"
	clickAt(blankX * scale, blankY * scale, scale)
	task.wait(0.4)
end

local function project(position)
	local camera = workspace.CurrentCamera
	local origin = camera.Position
	local view = camera.ViewportSize
	local depth = origin.Z - position.Z
	if depth < 1 then return end
	local pixels = view.Y / 2 / (math.tan(math.rad(camera.FieldOfView / 2)) * depth)

	return view.X / 2 + (position.X - origin.X) * pixels, view.Y / 2 - (position.Y - origin.Y) * pixels
end

local function mergePair(First, Second, scale)
	local startX, startY = project(First.Position)
	local endX, endY = project(Second.Position)
	if not (startX and endX) then return end
	if nearRobux(startX, startY, scale) or nearRobux(endX, endY, scale) then return end
	if not aim(startX, startY) then return end

	mouse1press()
	task.wait(0.08)
	aim((startX + endX) / 2, (startY + endY) / 2)
	if not aim(endX, endY) then aim(startX, startY) end
	task.wait(0.06)
	mouse1release()
	State.Merged = State.Merged + 1
end

local function claimReward()
	if not Settings.Claim or tick() - State.LastClaim < claimSeconds then return end
	State.LastClaim = tick()
	local claimed = plr:GetAttribute("PlaytimeClaimed")
	if type(claimed) ~= "string" then return end

	for i=1,rewardCount do
		if string.sub(claimed, i, i) ~= "1" then
			State.ClaimBefore = claimed
			task.spawn(function() pcall(function() Request:InvokeServer("Playtime", i) end) end)
			return
		end
	end
end

local function countClaims()
	local claimed = plr:GetAttribute("PlaytimeClaimed")
	if State.ClaimBefore and type(claimed) == "string" and claimed ~= State.ClaimBefore then
		State.Claimed = State.Claimed + 1
		State.ClaimBefore = nil
		State.LastClaim = 0
	end
end

local function buyTool(BuyButton, scale, toolCount)
	State.Status = "Buying"
	if not clickButton(BuyButton, scale) then return end
	local coins = readCoins()
	task.wait(Settings.ClickDelay)
	local _, Tools = readBoard()
	if #Tools ~= toolCount or readCoins() ~= coins then
		State.Bought = State.Bought + 1
		State.BuyFails = 0
		return
	end

	State.BuyFails = State.BuyFails + 1
	if State.BuyFails % 2 == 0 then clearPopup(scale) end
	if State.BuyFails >= 6 then State.BuyFails = 0 State.BuyPause = tick() + 15 end
end

local function dropTools(DropButton, scale)
	State.Status = "Dropping"
	if not clickButton(DropButton, scale) then return end
	for i=1,25 do
		task.wait(0.1)
		local _, y = box(DropButton)
		if not y or y < 0 or math.abs(y - State.LastY) > 40 then State.Dropped = State.Dropped + 1 return end
	end

	clearPopup(scale)
end

local function step()
	if not State.Enabled then State.Status = "Off" return end
	countClaims()
	claimReward()
	if Window.Visible then State.Status = "Paused: close this menu" return end
	if not isrbxactive() then State.Status = "Paused: click the Roblox window" return end

	local scale = guiScale()
	local BuyButton, DropButton = findButtons()
	if not (scale and BuyButton and DropButton) then State.Status = "Waiting for the game" return end

	local _, y = box(DropButton)
	local settled = y and math.abs(y - State.LastY) < 8
	State.LastY = y or 0
	if not y or y < 0 or y * scale > workspace.CurrentCamera.ViewportSize.Y or not settled then State.Status = "Digging" return end

	local slots, Tools = readBoard()
	local First, Second = findPair(Tools)
	if not First then State.PairTime = 0
	elseif State.PairTime == 0 then State.PairTime = tick() end
	local pairAge = First and tick() - State.PairTime or 0

	if First and autoMergeOn() and pairAge < 3 then State.Status = "Waiting for Auto Merge" return end
	if First and Settings.Merge and pairAge < 12 then
		State.Status = "Merging"
		mergePair(First, Second, scale)
		task.wait(Settings.ClickDelay)
		return
	end

	local coins = readCoins()
	local price = readPrice(BuyButton)
	local affordable = coins and price and coins >= price
	if Settings.Buy and affordable and #Tools < slots and tick() > State.BuyPause then buyTool(BuyButton, scale, #Tools) return end

	if autoDropOn() then State.Status = "Auto Drop boost is running" return end
	if Settings.Drop and #Tools > 0 then dropTools(DropButton, scale) return end

	State.Status = "Nothing to do"
end

loadConfig()

Window = VantaUI:CreateWindow({Title = "VantaH", SubTitle = "Merge Diggers", Size = Vector2.new(520,360), MenuKey = 0xA1, Resizable = true, MinSize = Vector2.new(480,320)})
local Tab = Window:AddTab("Auto")
local Main = Tab:AddSection("Auto player", "Left")
local Stats = Tab:AddSection("Status", "Right")

local EnabledToggle = Main:AddToggle({Id = "MergeDiggersEnabled", Title = "Enabled (F6)", Default = false})
EnabledToggle:OnChanged(function(value) State.Enabled = value end)
for _, Option in {{"Buy", "Buy tools"}, {"Merge", "Merge by dragging"}, {"Drop", "Drop"}, {"Claim", "Claim playtime rewards"}} do
	local key = Option[1]
	Main:AddToggle({Id = "MergeDiggers" .. key, Title = Option[2], Default = Settings[key]}):OnChanged(function(value) Settings[key] = value saveConfig() end)
end
Main:AddSlider({Id = "MergeDiggersDelay", Title = "Click delay", Min = 0.2, Max = 1.5, Default = Settings.ClickDelay, Decimals = 2, Suffix = "s"}):OnChanged(function(value) Settings.ClickDelay = value saveConfig() end)
Main:AddButton({Title = "Unload", Callback = function() State.Unload() end})

local StatusLabel = Stats:AddLabel("Off")
local BoughtLabel = Stats:AddLabel("Bought: 0")
local MergedLabel = Stats:AddLabel("Drag merges tried: 0")
local DroppedLabel = Stats:AddLabel("Drops: 0")
local ClaimedLabel = Stats:AddLabel("Rewards claimed: 0")
Stats:AddParagraph({Content = "Right Shift closes this menu.\nIt only plays while the menu is closed\nand Roblox is focused. F6 stops it."})

function State.Unload()
	State.Running = false
	State.Enabled = false
	Window:Destroy()
	_G.MergeDiggersAuto = nil
end

task.spawn(function()
	while State.Running do
		local ok, message = pcall(step)
		if not ok then
			pcall(mouse1release)
			State.Status = "Error, see the log"
			print("MergeDiggersAuto", tostring(message))
			task.wait(1)
		end
		if State.Running then
			StatusLabel:SetText(State.Status)
			BoughtLabel:SetText("Bought: " .. State.Bought)
			MergedLabel:SetText("Drag merges tried: " .. State.Merged)
			DroppedLabel:SetText("Drops: " .. State.Dropped)
			ClaimedLabel:SetText("Rewards claimed: " .. State.Claimed)
		end
		task.wait(0.15)
	end
end)

task.spawn(function()
	while State.Running do
		local down = isrbxactive() and iskeypressed(pauseKey)
		if down and not State.KeyDown then
			EnabledToggle:Set(not State.Enabled)
			notify("Merge Diggers Auto", State.Enabled and "On" or "Off", 2)
		end
		State.KeyDown = down
		task.wait(0.03)
	end
end)