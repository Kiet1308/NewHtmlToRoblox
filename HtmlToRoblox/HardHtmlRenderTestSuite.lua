local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local HardHtmlTestRunner = require("./HardHtmlTestRunner")
local HtmlParser = require("./HtmlParser")
local HardHtmlTestHtml = require("./HardHtmlTestHtml")
local TagDefinitions = require("./HtmlTagDefinitions")
local StyleHandlers = require("./GuiBuilder/Internal/StyleHandlers")
local ComponentRegistry = require("./GuiBuilder/ComponentRegistry")

local HardHtmlRenderTestSuite = {}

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

	for inline in html:gmatch('style%s*=%s*"(.-)"') do
		for key in inline:gmatch("([%w%-]+)%s*:") do
			properties[key:lower()] = true
		end
	end
	for inline in html:gmatch("style%s*=%s*'(.-)'") do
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

local function collectMissingStyleHandlers(html)
	local missing = {}
	for _, property in ipairs(collectCssProperties(html)) do
		if not property:match("^%-%-") and StyleHandlers[property] == nil then
			table.insert(missing, property)
		end
	end
	return missing
end

local function collectUnsupportedTags(rootNode)
	local unsupportedSet = {}
	local excluded = {
		root = true,
		html = true,
	}

	local function walk(node)
		if type(node) ~= "table" then
			return
		end

		local tag = tostring(node.tag or ""):lower()
		if tag ~= "" then
			if TagDefinitions.shouldIgnore(tag) then
				return
			end
			if not excluded[tag] and ComponentRegistry.registry[tag] == nil then
				unsupportedSet[tag] = true
			end
		end

		for _, child in ipairs(node.children or {}) do
			walk(child)
		end
	end

	walk(rootNode)

	local unsupported = {}
	for tag in pairs(unsupportedSet) do
		table.insert(unsupported, tag)
	end
	table.sort(unsupported)
	return unsupported
end

local function collectUnresolvedVarStyles(screenGui)
	local issues = {}
	local styleAttrNames = { "BaseCssStyles", "HoverCssStyles", "ActiveCssStyles" }

	for _, gui in ipairs(screenGui:GetDescendants()) do
		if gui:IsA("GuiObject") then
			for _, attrName in ipairs(styleAttrNames) do
				local raw = gui:GetAttribute(attrName)
				if type(raw) == "string" and raw ~= "" then
					local ok, decoded = pcall(function()
						return HttpService:JSONDecode(raw)
					end)
					if ok and type(decoded) == "table" then
						for prop, value in pairs(decoded) do
							if type(value) == "string"
								and not tostring(prop):match("^%-%-")
								and value:find("var(", 1, true) then
								table.insert(issues, {
									gui = gui:GetFullName(),
									attribute = attrName,
									property = prop,
									value = value,
								})
							end
						end
					end
				end
			end
		end
	end

	return issues
end

local function countRenderRoots(playerGui)
	local count = 0
	for _, child in ipairs(playerGui:GetChildren()) do
		if child.Name == "HardHtmlRenderTest" then
			count += 1
		end
	end
	return count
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

function HardHtmlRenderTestSuite.Run(player)
	player = player or Players.LocalPlayer
	if not player then
		player = Players.PlayerAdded:Wait()
	end

	local playerGui = player:WaitForChild("PlayerGui")

	local firstGui, firstErr = HardHtmlTestRunner.Run(player)
	if not firstGui then
		return nil, "First render failed: " .. tostring(firstErr)
	end

	local secondGui, secondErr = HardHtmlTestRunner.Run(player)
	if not secondGui then
		return nil, "Second render failed: " .. tostring(secondErr)
	end

	local renderRootCount = countRenderRoots(playerGui)
	local cleanupPassed = (renderRootCount == 1) and (firstGui.Parent == nil)

	local parsedNode, parseErr = HtmlParser.parseWithErrorHandling(HardHtmlTestHtml)
	if not parsedNode then
		return nil, "Parser failed in test suite: " .. tostring(parseErr)
	end

	local unsupportedTags = collectUnsupportedTags(parsedNode)
	local missingHandlers = collectMissingStyleHandlers(HardHtmlTestHtml)
	local unresolvedVarIssues = collectUnresolvedVarStyles(secondGui)
	local animatedGuiCount, animationNames = collectRenderedAnimations(secondGui)
	local invisibleButtonText = collectInvisibleButtonText(secondGui)
	local animationCoveragePassed = animatedGuiCount > 0
		and table.find(animationNames, "float") ~= nil
		and table.find(animationNames, "spin") ~= nil
		and table.find(animationNames, "pulse") ~= nil

	local report = {
		cleanupPassed = cleanupPassed,
		renderRootCount = renderRootCount,
		unsupportedTags = unsupportedTags,
		missingStyleHandlers = missingHandlers,
		unresolvedVarIssues = unresolvedVarIssues,
		animationCoveragePassed = animationCoveragePassed,
		animatedGuiCount = animatedGuiCount,
		animationNames = animationNames,
		invisibleButtonText = invisibleButtonText,
	}

	print(("HardHtmlRenderTestSuite: cleanupPassed=%s, renderRootCount=%d"):format(tostring(cleanupPassed), renderRootCount))
	if #unsupportedTags > 0 then
		print("HardHtmlRenderTestSuite: unsupported tags -> " .. table.concat(unsupportedTags, ", "))
	else
		print("HardHtmlRenderTestSuite: unsupported tags -> none")
	end

	if #missingHandlers > 0 then
		print("HardHtmlRenderTestSuite: missing CSS handlers -> " .. table.concat(missingHandlers, ", "))
	else
		print("HardHtmlRenderTestSuite: missing CSS handlers -> none")
	end

	if #unresolvedVarIssues > 0 then
		local maxPreview = math.min(12, #unresolvedVarIssues)
		for i = 1, maxPreview do
			local issue = unresolvedVarIssues[i]
			print(("HardHtmlRenderTestSuite: unresolved var #%d -> %s [%s.%s] = %s"):format(
				i,
				issue.gui,
				issue.attribute,
				tostring(issue.property),
				tostring(issue.value)
			))
		end
		if #unresolvedVarIssues > maxPreview then
			print(("HardHtmlRenderTestSuite: unresolved var (and %d more)"):format(#unresolvedVarIssues - maxPreview))
		end
	else
		print("HardHtmlRenderTestSuite: unresolved var -> none")
	end

	print(("HardHtmlRenderTestSuite: animation coverage passed=%s, animatedGuiCount=%d, names=%s"):format(
		tostring(animationCoveragePassed),
		animatedGuiCount,
		#animationNames > 0 and table.concat(animationNames, ", ") or "none"
	))

	if #invisibleButtonText > 0 then
		print("HardHtmlRenderTestSuite: invisible button text issues -> " .. table.concat(invisibleButtonText, ", "))
	else
		print("HardHtmlRenderTestSuite: invisible button text issues -> none")
	end

	return report
end

return HardHtmlRenderTestSuite
