local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local HtmlParser = require("./HtmlParser")
local Builder = require("./GuiBuilder/Internal/Builder")
local StyleHandlers = require("./GuiBuilder/Internal/StyleHandlers")
local TagDefinitions = require("./HtmlTagDefinitions")
local ComponentRegistry = require("./GuiBuilder/ComponentRegistry")
local HardHtmlTestHtml = require("./HardHtmlTestHtml")

local HardHtmlTestRunner = {}

local function collectCssProperties(html)
	local properties = {}

	local styleBlock = html:match("<style>(.-)</style>")
	if styleBlock then
		for declarations in styleBlock:gmatch("[^{}]+{([^{}]*)}") do
			for key in declarations:gmatch("([%w%-]+)%s*:") do
				properties[key:lower()] = true
			end
		end
	end

	for inline in html:gmatch("style=\"(.-)\"") do
		for key in inline:gmatch("([%w%-]+)%s*:") do
			properties[key:lower()] = true
		end
	end

	local sorted = {}
	for key in pairs(properties) do
		table.insert(sorted, key)
	end
	table.sort(sorted)
	return sorted
end

local function getMissingHandlers(html)
	local missing = {}
	for _, property in ipairs(collectCssProperties(html)) do
		if not property:match("^%-%-") and StyleHandlers[property] == nil then
			table.insert(missing, property)
		end
	end
	return missing
end

local function printCoverageSummary(html)
	local missing = getMissingHandlers(html)
	if #missing == 0 then
		print("HardHtmlTestRunner: CSS coverage looks complete for HardHtmlTest.html")
	else
		print(("HardHtmlTestRunner: Missing %d CSS handlers: %s"):format(#missing, table.concat(missing, ", ")))
	end
	return missing
end

local function collectUnsupportedTags(node)
	local unsupportedSet = {}
	local excluded = {
		root = true,
		html = true,
	}

	local function walk(current)
		if type(current) ~= "table" then
			return
		end

		local tag = tostring(current.tag or ""):lower()
		if tag ~= "" then
			if TagDefinitions.shouldIgnore(tag) then
				return
			end
			if not excluded[tag] and ComponentRegistry.registry[tag] == nil then
				unsupportedSet[tag] = true
			end
		end

		for _, child in ipairs(current.children or {}) do
			walk(child)
		end
	end

	walk(node)

	local unsupported = {}
	for tag in pairs(unsupportedSet) do
		table.insert(unsupported, tag)
	end
	table.sort(unsupported)
	return unsupported
end

local function collectUnresolvedVarStyles(screenGui)
	local unresolved = {}
	local styleAttrs = { "BaseCssStyles", "HoverCssStyles", "ActiveCssStyles" }

	for _, gui in ipairs(screenGui:GetDescendants()) do
		if gui:IsA("GuiObject") then
			for _, attr in ipairs(styleAttrs) do
				local raw = gui:GetAttribute(attr)
				if type(raw) == "string" and raw ~= "" then
					local ok, decoded = pcall(function()
						return HttpService:JSONDecode(raw)
					end)
					if ok and type(decoded) == "table" then
						for key, value in pairs(decoded) do
							if type(value) == "string" and not tostring(key):match("^%-%-") and value:find("var(", 1, true) then
								table.insert(unresolved, {
									gui = gui:GetFullName(),
									attribute = attr,
									property = key,
									value = value,
								})
							end
						end
					end
				end
			end
		end
	end

	return unresolved
end

local function collectRenderedAnimations(screenGui)
	local animationCount = 0
	local namesSet = {}

	for _, gui in ipairs(screenGui:GetDescendants()) do
		if gui:IsA("GuiObject") then
			local animation = gui:GetAttribute("Animation")
			if type(animation) == "string" and animation ~= "" then
				animationCount += 1
				local firstName = animation:match("^%s*([^,%s]+)")
				if firstName and firstName ~= "" then
					namesSet[firstName:lower()] = true
				end
			end
		end
	end

	local names = {}
	for name in pairs(namesSet) do
		table.insert(names, name)
	end
	table.sort(names)

	return animationCount, names
end

local function collectInvisibleButtonText(screenGui)
	local issues = {}
	for _, gui in ipairs(screenGui:GetDescendants()) do
		if gui:IsA("TextButton") then
			local classes = tostring(gui:GetAttribute("CssClasses") or "")
			if classes:find("btn", 1, true)
				and tostring(gui.Text or "") ~= ""
				and gui.TextTransparency >= 0.95 then
				local overlay = gui:FindFirstChild("HtmlGradientTextOverlay")
				local overlayVisible = overlay
					and overlay:IsA("TextLabel")
					and tostring(overlay.Text or "") ~= ""
					and overlay.TextTransparency < 0.95
				if not overlayVisible then
					table.insert(issues, gui:GetFullName())
				end
			end
		end
	end
	return issues
end

function HardHtmlTestRunner.Run(player)
	player = player or Players.LocalPlayer
	if not player then
		player = Players.PlayerAdded:Wait()
	end

	local playerGui = player:WaitForChild("PlayerGui")
	for _, child in ipairs(playerGui:GetChildren()) do
		if child.Name == "HardHtmlRenderTest" then
			child:Destroy()
		end
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "HardHtmlRenderTest"
	screenGui.IgnoreGuiInset = true
	screenGui.ResetOnSpawn = false
	screenGui.DisplayOrder = 25
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local root = Instance.new("Frame")
	root.Name = "HTMLRoot"
	root.Size = UDim2.new(1, 0, 1, 0)
	root.BackgroundTransparency = 1
	root.Parent = screenGui

	local node, parseErr = HtmlParser.parseWithErrorHandling(HardHtmlTestHtml)
	if not node then
		warn("HardHtmlTestRunner: parse failed:", parseErr)
		screenGui:Destroy()
		return nil, parseErr
	end

	local ok, buildErr = pcall(Builder.build, root, node)
	if not ok then
		warn("HardHtmlTestRunner: build failed:", buildErr)
		screenGui:Destroy()
		return nil, buildErr
	end

	local missingHandlers = printCoverageSummary(HardHtmlTestHtml)
	local unsupportedTags = collectUnsupportedTags(node)
	if #unsupportedTags > 0 then
		print(("HardHtmlTestRunner: Unsupported tags in document: %s"):format(table.concat(unsupportedTags, ", ")))
	end

	local unresolvedVars = collectUnresolvedVarStyles(screenGui)
	if #unresolvedVars > 0 then
		print(("HardHtmlTestRunner: Found %d unresolved var() style values after render"):format(#unresolvedVars))
	else
		print("HardHtmlTestRunner: No unresolved var() style values after render")
	end

	local animatedGuiCount, animationNames = collectRenderedAnimations(screenGui)
	print(("HardHtmlTestRunner: animatedGuiCount=%d, animationNames=%s"):format(
		animatedGuiCount,
		#animationNames > 0 and table.concat(animationNames, ", ") or "none"
	))
	local invisibleButtonText = collectInvisibleButtonText(screenGui)
	if #invisibleButtonText > 0 then
		print("HardHtmlTestRunner: invisible button text issues -> " .. table.concat(invisibleButtonText, ", "))
	else
		print("HardHtmlTestRunner: invisible button text issues -> none")
	end

	print("HardHtmlTestRunner: render done")
	return screenGui, missingHandlers
end

return HardHtmlTestRunner
