local HttpService = game:GetService("HttpService")

local Constants = require("./Constants")
local Utils = require("./Utils")
local Css = require("./Css")
local RichText = require("./RichText")
local Layout = require("./Layout")
local StyleHandlers = require("./StyleHandlers")
local AttributeHandlers = require("./AttributeHandlers")
local State = require("./State")
local ComponentRegistry = require("../ComponentRegistry")
local RunService = game:GetService("RunService")

local INHERITABLE_PROPERTIES = Constants.INHERITABLE_PROPERTIES
local DEFAULT_TAG_STYLES = Constants.DEFAULT_TAG_STYLES
local DEFAULT_DISPLAY_BY_TAG = Constants.DEFAULT_DISPLAY_BY_TAG
local INLINE_DISPLAY_TYPES = Constants.INLINE_DISPLAY_TYPES

local normalizeWhitespace = Utils.normalizeWhitespace
local splitTopLevelWhitespace = Utils.splitTopLevelWhitespace
local parseDimension = Css.parseDimension
local parseCssValue = Css.parseCssValue
local parseStyleString = Css.parseStyleString
local resolveCssVariable = Css.resolveCssVariable
local matchesSelector = Css.matchesSelector
local calculateSpecificity = Css.calculateSpecificity
local extractCssFromHtml = Css.extractCssFromHtml
local warnUnsupportedCssProperty = Css.warnUnsupportedCssProperty

local escapeText = RichText.escapeText
local reconstructHtml = RichText.reconstructHtml
local containsClickableElements = RichText.containsClickableElements
local containsStyledInlineElements = RichText.containsStyledInlineElements
local getTextFromNode = RichText.getTextFromNode
local registerConnection = State.registerConnection

local applyCellPadding = Layout.applyCellPadding
local equalizeTableColumnWidths = Layout.equalizeTableColumnWidths
local queueFlexLayout = Layout.queueFlexLayout
local queueGridLayout = Layout.queueGridLayout

local STYLE_HANDLERS = StyleHandlers
local ATTRIBUTE_HANDLERS = AttributeHandlers

local Builder = {}
Builder.reconstructHtml = reconstructHtml
Builder.getTextFromNode = getTextFromNode

local function scheduleLayoutReflow(rootGui)
	if not rootGui or not rootGui:IsA("GuiObject") then
		return
	end
	if rootGui:GetAttribute("_HtmlReflowScheduled") then
		return
	end
	rootGui:SetAttribute("_HtmlReflowScheduled", true)

	task.spawn(function()
		for _ = 1, 12 do
			if not rootGui.Parent then
				break
			end
			local display = tostring(rootGui:GetAttribute("ComputedDisplay") or ""):lower()
			if display == "flex" or display == "inline-flex" then
				queueFlexLayout(rootGui)
			elseif display == "grid" or display == "inline-grid" then
				queueGridLayout(rootGui)
			end

			for _, desc in ipairs(rootGui:GetDescendants()) do
				if desc:IsA("GuiObject") then
					local d = tostring(desc:GetAttribute("ComputedDisplay") or ""):lower()
					if d == "flex" or d == "inline-flex" then
						queueFlexLayout(desc)
					elseif d == "grid" or d == "inline-grid" then
						queueGridLayout(desc)
					end
				end
			end

			RunService.Heartbeat:Wait()
		end
		if rootGui.Parent then
			rootGui:SetAttribute("_HtmlReflowScheduled", nil)
		end
	end)
end

local function parseAnimationTime(token)
	local raw = tostring(token or ""):lower():match("^%s*(.-)%s*$")
	if raw == "" then
		return nil
	end
	local ms = raw:match("^([%-%d%.]+)ms$")
	if ms then
		return tonumber(ms) and (tonumber(ms) / 1000) or nil
	end
	local sec = raw:match("^([%-%d%.]+)s$")
	if sec then
		return tonumber(sec)
	end
	return nil
end

local function parseAnimationDescriptor(gui)
	local animationRaw = tostring(gui:GetAttribute("Animation") or "")
	if animationRaw == "" then
		return nil
	end

	local firstAnimation = animationRaw:match("^%s*([^,]+)")
	if not firstAnimation then
		return nil
	end

	local descriptor = {
		name = nil,
		duration = 0,
		delay = 0,
		direction = "normal",
		iterations = math.huge,
	}
	local durationCount = 0

	for _, part in ipairs(splitTopLevelWhitespace(firstAnimation)) do
		local token = tostring(part):lower()
		local parsedTime = parseAnimationTime(token)
		if parsedTime ~= nil then
			if durationCount == 0 then
				descriptor.duration = parsedTime
			elseif durationCount == 1 then
				descriptor.delay = parsedTime
			end
			durationCount += 1
		elseif token == "infinite" then
			descriptor.iterations = math.huge
		elseif tonumber(token) then
			descriptor.iterations = tonumber(token) or descriptor.iterations
		elseif token == "normal"
			or token == "reverse"
			or token == "alternate"
			or token == "alternate-reverse" then
			descriptor.direction = token
		elseif token == "ease"
			or token == "linear"
			or token == "ease-in"
			or token == "ease-out"
			or token == "ease-in-out"
			or token == "running"
			or token == "paused"
			or token == "forwards"
			or token == "backwards"
			or token == "both"
			or token == "none" then
			-- supported in parse but ignored by runtime subset
		elseif not descriptor.name then
			descriptor.name = token
		end
	end

	local durationOverride = parseAnimationTime(gui:GetAttribute("AnimationDuration"))
	if durationOverride ~= nil then
		descriptor.duration = durationOverride
	end

	local delayOverride = parseAnimationTime(gui:GetAttribute("AnimationDelay"))
	if delayOverride ~= nil then
		descriptor.delay = delayOverride
	end

	local directionOverride = tostring(gui:GetAttribute("AnimationDirection") or ""):lower():match("^%s*(.-)%s*$")
	if directionOverride ~= "" then
		descriptor.direction = directionOverride
	end

	if not descriptor.name or descriptor.name == "" or descriptor.name == "none" then
		return nil
	end
	if descriptor.duration <= 0 then
		return nil
	end

	return descriptor
end

local function resolveAnimationProgress(descriptor, elapsed)
	if elapsed < 0 then
		return nil, false
	end

	local duration = math.max(0.001, descriptor.duration)
	local cycleFloat = elapsed / duration
	local cycleIndex = math.floor(cycleFloat)
	local cycleProgress = cycleFloat - cycleIndex
	local finished = false

	if descriptor.iterations ~= math.huge and cycleFloat >= descriptor.iterations then
		finished = true
		cycleIndex = math.max(0, math.floor(descriptor.iterations - 1))
		cycleProgress = 1
	end

	local direction = descriptor.direction
	local reverse = false
	if direction == "reverse" then
		reverse = true
	elseif direction == "alternate" then
		reverse = (cycleIndex % 2) == 1
	elseif direction == "alternate-reverse" then
		reverse = (cycleIndex % 2) == 0
	end

	local progress = reverse and (1 - cycleProgress) or cycleProgress
	return math.clamp(progress, 0, 1), finished
end

local function ensureAnimationScale(gui)
	local uiScale = gui:FindFirstChild("HtmlAnimationScale")
	if not (uiScale and uiScale:IsA("UIScale")) then
		uiScale = Instance.new("UIScale")
		uiScale.Name = "HtmlAnimationScale"
		uiScale.Scale = 1
		uiScale.Parent = gui
	end
	return uiScale
end

local function makeAnimationState(gui, descriptor)
	local baseBgTransparency = gui.BackgroundTransparency
	local baseTextTransparency = nil
	local baseImageTransparency = nil

	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		baseTextTransparency = gui.TextTransparency
	end
	if gui:IsA("ImageLabel") or gui:IsA("ImageButton") then
		baseImageTransparency = gui.ImageTransparency
	end

	return {
		gui = gui,
		descriptor = descriptor,
		startTime = os.clock(),
		basePosition = gui.Position,
		baseSize = gui.Size,
		baseRotation = gui.Rotation,
		baseBackgroundAlpha = math.clamp(1 - (baseBgTransparency or 0), 0, 1),
		baseTextAlpha = baseTextTransparency and math.clamp(1 - baseTextTransparency, 0, 1) or nil,
		baseImageAlpha = baseImageTransparency and math.clamp(1 - baseImageTransparency, 0, 1) or nil,
		scaleObject = nil,
		applying = false,
	}
end

local function applyAnimationState(state, progress)
	local gui = state.gui
	local name = tostring(state.descriptor.name or ""):lower()
	state.applying = true

	if name == "spin" then
		gui.Rotation = state.baseRotation + (progress * 360)
		state.applying = false
		return
	end

	if name == "float" then
		local wave = math.sin(progress * math.pi)
		gui.Position = UDim2.new(
			state.basePosition.X.Scale,
			state.basePosition.X.Offset,
			state.basePosition.Y.Scale,
			state.basePosition.Y.Offset - math.floor((20 * wave) + 0.5)
		)
		gui.Rotation = state.baseRotation + (5 * wave)
		state.applying = false
		return
	end

	if name == "pulse" then
		local opacity = 0.5 + (0.3 * progress)
		local scale = 1 + (0.1 * progress)
		state.scaleObject = state.scaleObject or ensureAnimationScale(gui)
		state.scaleObject.Scale = scale

		if gui.BackgroundTransparency ~= nil then
			gui.BackgroundTransparency = math.clamp(1 - (state.baseBackgroundAlpha * opacity), 0, 1)
		end
		if state.baseTextAlpha ~= nil then
			gui.TextTransparency = math.clamp(1 - (state.baseTextAlpha * opacity), 0, 1)
		end
		if state.baseImageAlpha ~= nil then
			gui.ImageTransparency = math.clamp(1 - (state.baseImageAlpha * opacity), 0, 1)
		end
	end
	state.applying = false
end

local function bindCssAnimations(rootGui)
	if not rootGui or not rootGui:IsA("GuiObject") then
		return
	end
	if rootGui:GetAttribute("_HtmlAnimationBound") then
		return
	end
	rootGui:SetAttribute("_HtmlAnimationBound", true)

	local animated = {}

	local function track(gui)
		if not gui or not gui:IsA("GuiObject") then
			return
		end
		local descriptor = parseAnimationDescriptor(gui)
		if descriptor then
			local state = makeAnimationState(gui, descriptor)
			animated[gui] = state

			local function rebaseIfExternalChange()
				local current = animated[gui]
				if not current or current.applying then
					return
				end
				current.basePosition = gui.Position
				current.baseSize = gui.Size
				current.baseRotation = gui.Rotation
				current.baseBackgroundAlpha = math.clamp(1 - (gui.BackgroundTransparency or 0), 0, 1)
				if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
					current.baseTextAlpha = math.clamp(1 - (gui.TextTransparency or 0), 0, 1)
				end
				if gui:IsA("ImageLabel") or gui:IsA("ImageButton") then
					current.baseImageAlpha = math.clamp(1 - (gui.ImageTransparency or 0), 0, 1)
				end
			end

			registerConnection(rootGui, gui:GetPropertyChangedSignal("Position"):Connect(rebaseIfExternalChange))
			registerConnection(rootGui, gui:GetPropertyChangedSignal("Size"):Connect(rebaseIfExternalChange))
			registerConnection(rootGui, gui:GetPropertyChangedSignal("Rotation"):Connect(rebaseIfExternalChange))
		else
			animated[gui] = nil
		end
	end

	track(rootGui)
	for _, desc in ipairs(rootGui:GetDescendants()) do
		if desc:IsA("GuiObject") then
			track(desc)
		end
	end

	registerConnection(rootGui, rootGui.DescendantAdded:Connect(function(desc)
		if desc:IsA("GuiObject") then
			task.defer(track, desc)
		end
	end))

	registerConnection(rootGui, rootGui.DescendantRemoving:Connect(function(desc)
		if desc:IsA("GuiObject") then
			animated[desc] = nil
		end
	end))

	registerConnection(rootGui, RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for gui, state in pairs(animated) do
			if not gui.Parent then
				animated[gui] = nil
				continue
			end

			local elapsed = now - state.startTime - (state.descriptor.delay or 0)
			local progress = resolveAnimationProgress(state.descriptor, elapsed)
			if progress ~= nil then
				applyAnimationState(state, progress)
			end
		end
	end))
end

local function getDefaultDisplay(tag)
	if not tag then
		return "inline"
	end
	return DEFAULT_DISPLAY_BY_TAG[tag:lower()] or "inline"
end

local function resolveDisplay(node, baseStyles)
	if baseStyles and baseStyles.display then
		return tostring(baseStyles.display):lower()
	end
	if node and node.tag then
		return getDefaultDisplay(node.tag)
	end
	return "inline"
end

local function isInlineDisplay(display)
	return INLINE_DISPLAY_TYPES[tostring(display):lower()] == true
end

local function findFixedRoot(instance)
	local current = instance
	while current and not current:IsA("ScreenGui") do
		current = current.Parent
	end
	return current or instance
end

local function isFlexRow(parent)
	if not parent then
		return false
	end
	local display = tostring(parent:GetAttribute("ComputedDisplay") or ""):lower()
	if display ~= "flex" and display ~= "inline-flex" then
		return false
	end
	local direction = tostring(parent:GetAttribute("FlexDirection") or "row"):lower()
	return direction == "row" or direction == "row-reverse"
end

local function adjustFlexRowTextItem(parent, gui, baseStyles)
	if not parent or not gui then
		return
	end
	if not isFlexRow(parent) then
		return
	end
	if not (gui:IsA("TextLabel") or gui:IsA("TextButton")) then
		return
	end

	local widthStyle = baseStyles and baseStyles["width"]
	if widthStyle and tostring(widthStyle):lower() ~= "auto" then
		return
	end

	local whiteSpace = baseStyles and tostring(baseStyles["white-space"] or ""):lower()
	if whiteSpace == "" or whiteSpace == "normal" or whiteSpace == "nowrap" then
		gui.TextWrapped = false
	end

	local auto = gui.AutomaticSize
	if auto == Enum.AutomaticSize.Y then
		gui.AutomaticSize = Enum.AutomaticSize.XY
	elseif auto == Enum.AutomaticSize.None then
		gui.AutomaticSize = Enum.AutomaticSize.X
	end

	if gui.Size.X.Scale ~= 0 or gui.Size.X.Offset ~= 0 then
		gui.Size = UDim2.new(0, 0, gui.Size.Y.Scale, gui.Size.Y.Offset)
	end
end

local function applyCssToGui(gui, styles, parent)
	-- Apply BaseCssStyles if present (decode and merge)
	local baseStylesJson = gui:GetAttribute("BaseCssStyles")
	if baseStylesJson then
		local baseStyles = HttpService:JSONDecode(baseStylesJson)
		for prop, val in pairs(baseStyles) do
			if not styles[prop] then
				styles[prop] = val  -- Merge, allowing overrides
			end
		end
	end

	-- Apply properties in phases to handle dependencies
	-- Phase 1: Display and layout (affects how other properties work)
	-- Phase 2: Font properties (needed for em unit calculations)
	-- Phase 3: Dimensions (width, height, min-*, max-*)
	-- Phase 4: Spacing - shorthands first, then specific edges
	-- Phase 5: Positioning (position, top, left, right, bottom, z-index)
	-- Phase 6: Everything else
	
	local propertyPhases = {
		{name = "display", patterns = {"^display$"}},
		{name = "dimensions", patterns = {"^width$", "^height$", "^min%-", "^max%-", "^aspect%-ratio$"}},
		{name = "spacing", patterns = {"^padding$", "^margin$", "^padding%-", "^margin%-"}},
		{name = "positioning", patterns = {"^position$", "^top$", "^left$", "^right$", "^bottom$", "^z%-index$"}},
	}
	
	local appliedProperties = {}

	local fontOrder = {
		"font",
		"font-family",
		"font-weight",
		"font-style",
		"font-size",
		"line-height",
	}

	for _, property in ipairs(fontOrder) do
		local value = styles[property]
		if value ~= nil and not appliedProperties[property] then
			appliedProperties[property] = true
			local handler = STYLE_HANDLERS[property]
			if handler and type(handler) == "function" then
				pcall(handler, gui, value, parent)
			else
				warnUnsupportedCssProperty(property, value)
			end
		end
	end
	
	-- Helper function to check if property matches any pattern in a phase
	local function matchesPhase(property, phase)
		for _, pattern in ipairs(phase.patterns) do
			if property:match(pattern) then
				return true
			end
		end
		return false
	end
	
	-- Apply properties in phases
	for _, phase in ipairs(propertyPhases) do
		local phaseKeys = {}
		for property in pairs(styles) do
			if property:match("^%-%-") then
				appliedProperties[property] = true
			elseif not appliedProperties[property] and matchesPhase(property, phase) then
				table.insert(phaseKeys, property)
			end
		end

		table.sort(phaseKeys)
		for _, property in ipairs(phaseKeys) do
			local value = styles[property]
			appliedProperties[property] = true
			local handler = STYLE_HANDLERS[property]
			if handler and type(handler) == "function" then
				pcall(handler, gui, value, parent)
			else
				warnUnsupportedCssProperty(property, value)
			end
		end
	end

	-- Second pass: apply remaining properties
	local remainingKeys = {}
	for property in pairs(styles) do
		if not appliedProperties[property] and not property:match("^%-%-") then
			table.insert(remainingKeys, property)
		end
	end
	table.sort(remainingKeys)
	for _, property in ipairs(remainingKeys) do
		local value = styles[property]
		if value == nil then
			warnUnsupportedCssProperty(property, "unresolved variable")
		else
			local handler = STYLE_HANDLERS[property]
			if handler and type(handler) == "function" then
				pcall(handler, gui, value, parent)
			else
				warnUnsupportedCssProperty(property, value)
			end
		end
	end
end

-- getComputedStyles
---------------------------------------------------------
local function getComputedStyles(node, cssTables, pseudoSelector, inheritedStyles)
	local computedStyles = {}
	local computedVariables = {} -- Store resolved CSS variables
	pseudoSelector = pseudoSelector or ""
	inheritedStyles = inheritedStyles or {}

	local allCssVariables = {}
	local matchedSelectors = {}
	local appliedSpecificity = {}
	local appliedOrder = {}
	local appliedImportance = {}

	local function applyValue(target, property, value, specificity, order, isImportant)
		local currentSpec = appliedSpecificity[property]
		local currentOrder = appliedOrder[property] or -math.huge
		local currentImportant = appliedImportance[property] or false
		local nextImportant = isImportant and true or false

		if nextImportant and not currentImportant then
			-- !important luôn thắng non-important
		elseif not nextImportant and currentImportant then
			return
		elseif not (currentSpec == nil or specificity > currentSpec or (specificity == currentSpec and order >= currentOrder)) then
			return
		end

		target[property] = value
		appliedSpecificity[property] = specificity
		appliedOrder[property] = order
		appliedImportance[property] = nextImportant
	end

	-- First, apply inherited styles and variables
	for property, value in inheritedStyles do
		if INHERITABLE_PROPERTIES[property] or property:match("^%-%-") then
			applyValue(computedStyles, property, value, 0, 0, false)
			if property:match("^%-%-") then
				applyValue(computedVariables, property, value, 0, 0, false)
			end
		end
	end

	-- Apply default tag styles (user-agent-like)
	if node.tag then
		local defaults = DEFAULT_TAG_STYLES[node.tag:lower()]
		if defaults then
			for property, value in defaults do
				applyValue(computedStyles, property, value, 0, 1, false)
			end
		end
	end

	local function stripPseudoForMatch(selector)
		if pseudoSelector == "" then
			if selector:find(":hover", 1, true) or selector:find(":active", 1, true) or selector:find("::", 1, true) then
				return nil
			end
			return selector
		end

		if selector:find(pseudoSelector, 1, true) then
			local stripped = selector:gsub(pseudoSelector, "")
			-- Pseudo-elements currently do not support dynamic pseudo classes.
			-- Avoid applying rules like :hover::before in the always-on ::before pass.
			if (pseudoSelector == "::before" or pseudoSelector == "::after")
				and (stripped:find(":hover", 1, true) or stripped:find(":active", 1, true)) then
				return nil
			end
			return stripped
		end

		return nil
	end

	-- Apply CSS rules (including complex selectors)
	local globalOrderBase = 0
	for _, cssTable in ipairs(cssTables or {}) do
		local rules, cssVariables = cssTable[1], cssTable[2] or {}

		if rules and rules.__orderedRules then
			for _, rule in ipairs(rules.__orderedRules) do
				local selector = rule.selector
				local selectorToMatch = stripPseudoForMatch(selector)
				if selectorToMatch and matchesSelector(node, selectorToMatch) then
					matchedSelectors[#matchedSelectors + 1] = selector
					local specificity = rule.specificity or calculateSpecificity(selector)
					local order = globalOrderBase + (rule.order or 0)
					local vars = rule.vars
					if vars then
						allCssVariables[selector] = allCssVariables[selector] or {}
						for varName, varValue in vars do
							local _, varImportant = parseCssValue(varValue)
							applyValue(computedVariables, varName, varValue, specificity, order, varImportant)
							allCssVariables[selector][varName] = varValue
						end
					end
					local props = rule.props
					if props then
						for property, value in props do
							local cleanValue, isImportant = parseCssValue(value)
							if cleanValue ~= "inherit" then
								applyValue(computedStyles, property, value, specificity, order, isImportant)
							end
						end
					end
				end
			end
			globalOrderBase += #rules.__orderedRules
		else
			local fallbackOrder = 0
			for selector, vars in cssVariables do
				if not selector:match("^__") then
					local selectorToMatch = stripPseudoForMatch(selector)
					if selectorToMatch and matchesSelector(node, selectorToMatch) then
						fallbackOrder += 1
						local specificity = calculateSpecificity(selector)
						matchedSelectors[#matchedSelectors + 1] = selector
						allCssVariables[selector] = allCssVariables[selector] or {}
						for varName, varValue in vars do
							local _, varImportant = parseCssValue(varValue)
							applyValue(computedVariables, varName, varValue, specificity, globalOrderBase + fallbackOrder, varImportant)
							allCssVariables[selector][varName] = varValue
						end
					end
				end
			end

			for selector, props in rules do
				if not selector:match("^__") then
					local selectorToMatch = stripPseudoForMatch(selector)
					if selectorToMatch and matchesSelector(node, selectorToMatch) then
						fallbackOrder += 1
						local specificity = calculateSpecificity(selector)
						matchedSelectors[#matchedSelectors + 1] = selector
						for property, value in props do
							local cleanValue, isImportant = parseCssValue(value)
							if cleanValue ~= "inherit" then
								applyValue(computedStyles, property, value, specificity, globalOrderBase + fallbackOrder, isImportant)
							end
						end
					end
				end
			end
			globalOrderBase += fallbackOrder
		end
	end

	-- Apply inline styles and variables (highest priority)
	if node.attributes and node.attributes.style then
		local inlineStyles, inlineVariables = parseStyleString(node.attributes.style)
		local inlineSpecificity = 1000000
		local inlineOrder = 1000000
		for property, value in inlineStyles do
			local cleanValue, isImportant = parseCssValue(value)
			if cleanValue ~= "inherit" then
				applyValue(computedStyles, property, value, inlineSpecificity, inlineOrder, isImportant)
			end
		end
		for varName, varValue in inlineVariables do
			local _, varImportant = parseCssValue(varValue)
			applyValue(computedVariables, varName, varValue, inlineSpecificity, inlineOrder, varImportant)
			allCssVariables[":inline"] = allCssVariables[":inline"] or {}
			allCssVariables[":inline"][varName] = varValue
		end
		matchedSelectors[#matchedSelectors + 1] = ":inline"
	end

	-- Resolve var() functions in computed styles
	for property, value in computedStyles do
		if type(value) == "string" and value:find("var(", 1, true) then
			computedStyles[property] = resolveCssVariable(value, allCssVariables, matchedSelectors, computedVariables)
		end
	end

	for varName, varValue in computedVariables do
		if type(varValue) == "string" and varValue:find("var(", 1, true) then
			varValue = resolveCssVariable(varValue, allCssVariables, matchedSelectors, computedVariables)
			computedVariables[varName] = varValue
		end
		computedStyles[varName] = varValue
	end

	return computedStyles, computedVariables
end

local function createInlineFlowContainer(parent, order)
	local container = Instance.new("Frame")
	container.Name = "InlineFlow"
	container.BackgroundTransparency = 1
	container.AutomaticSize = Enum.AutomaticSize.Y
	container.Size = UDim2.new(1, 0, 0, 0)
	container.LayoutOrder = order
	container.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.Name = "InlineLayout"
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Wraps = true
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.Parent = container

	return container
end

local function resolveMarginForWrapper(styles, gui, parent)
	if not styles then
		return 0, 0, 0, 0
	end
	local function parseTok(tok)
		if tok == nil then
			return nil
		end
		if tok == "auto" then
			return "auto"
		end
		local baseFontSize = 16
		if gui and (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) then
			baseFontSize = gui.TextSize > 0 and gui.TextSize or 16
		end
		local num = parseDimension(tok, gui, parent, nil, false, baseFontSize)
		if type(num) == "number" then
			return num
		end
		return nil
	end

	local top, right, bottom, left
	local shorthand = styles["margin"]
	if shorthand then
		local parts = splitTopLevelWhitespace(tostring(shorthand))
		if #parts == 1 then
			top = parseTok(parts[1]); right = top; bottom = top; left = top
		elseif #parts == 2 then
			top = parseTok(parts[1]); right = parseTok(parts[2])
			bottom = top; left = right
		elseif #parts == 3 then
			top = parseTok(parts[1]); right = parseTok(parts[2])
			bottom = parseTok(parts[3]); left = right
		elseif #parts >= 4 then
			top = parseTok(parts[1]); right = parseTok(parts[2])
			bottom = parseTok(parts[3]); left = parseTok(parts[4])
		end
	end

	top = parseTok(styles["margin-top"]) or top or 0
	right = parseTok(styles["margin-right"]) or right or 0
	bottom = parseTok(styles["margin-bottom"]) or bottom or 0
	left = parseTok(styles["margin-left"]) or left or 0

	if top == "auto" then top = 0 end
	if right == "auto" then right = 0 end
	if bottom == "auto" then bottom = 0 end
	if left == "auto" then left = 0 end

	return top, right, bottom, left
end

local function buildChildrenFlow(parent, children, cssTables, isParentRichText, inheritedStyles)
	if not children then
		return
	end
	if isParentRichText then
		return
	end

	local parentDisplay = tostring(parent:GetAttribute("ComputedDisplay") or ""):lower()
	local forceDirectChildren = parentDisplay == "flex"
		or parentDisplay == "inline-flex"
		or parentDisplay == "grid"
		or parentDisplay == "inline-grid"

	if forceDirectChildren then
		local order = 0
		for _, child in ipairs(children) do
			if type(child) == "string" then
				local whiteSpaceMode = inheritedStyles and inheritedStyles["white-space"]
				local normalized = child
				if whiteSpaceMode == "pre-line" then
					normalized = normalized:gsub("[ \t\f\v]+", " ")
					normalized = normalized:gsub(" *\n *", "\n")
				elseif whiteSpaceMode ~= "pre" and whiteSpaceMode ~= "pre-wrap" then
					normalized = normalizeWhitespace(child)
					if normalized == "" then
						continue
					end
					if normalized:match("^%s+$") then
						continue
					end
				end

				local textLabel = Instance.new("TextLabel")
				textLabel.Name = "Text"
				textLabel.AutomaticSize = Enum.AutomaticSize.XY
				textLabel.Size = UDim2.new(0, 0, 0, 0)
				textLabel.BackgroundTransparency = 1
				textLabel.Font = Enum.Font.SourceSans
				textLabel.TextColor3 = Color3.fromRGB(0, 0, 0)
				textLabel.TextSize = 16
				textLabel.TextXAlignment = Enum.TextXAlignment.Left
				local wrapText = true
				if whiteSpaceMode == "nowrap" or whiteSpaceMode == "pre" then
					wrapText = false
				elseif whiteSpaceMode == "pre-wrap" then
					wrapText = true
				elseif whiteSpaceMode == "pre-line" then
					wrapText = true
				end
				textLabel.TextWrapped = wrapText
				textLabel.RichText = true
				textLabel.Text = escapeText(normalized, false)
				textLabel.LayoutOrder = order
				textLabel.Parent = parent

				applyCssToGui(textLabel, inheritedStyles)

				order += 1
			elseif type(child) == "table" then
				local baseStyles = getComputedStyles(child, cssTables, "", inheritedStyles)
				if not baseStyles.display then
					baseStyles.display = getDefaultDisplay(child.tag)
				end

				local display = resolveDisplay(child, baseStyles)
				if display == "none" then
					continue
				end

				Builder.buildChild(parent, child, order, cssTables, isParentRichText, inheritedStyles, baseStyles)
				order += 1
			end
		end

		return
	end

	local blockOrder = 0
	local inlineContainer = nil
	local inlineOrder = 0

	for _, child in ipairs(children) do
		if type(child) == "string" then
			local whiteSpaceMode = inheritedStyles and inheritedStyles["white-space"]
			local normalized = child
			if whiteSpaceMode ~= "pre" and whiteSpaceMode ~= "pre-wrap" then
				normalized = normalizeWhitespace(child)
				if normalized == "" then
					continue
				end
				if normalized:match("^%s+$") and not inlineContainer then
					continue
				end
			end

			if not inlineContainer then
				inlineContainer = createInlineFlowContainer(parent, blockOrder)
				blockOrder = blockOrder + 1
				inlineOrder = 0
			end

			Builder.buildChild(inlineContainer, normalized, inlineOrder, cssTables, isParentRichText, inheritedStyles)
			inlineOrder = inlineOrder + 1
		elseif type(child) == "table" then
			local baseStyles = getComputedStyles(child, cssTables, "", inheritedStyles)
			if not baseStyles.display then
				baseStyles.display = getDefaultDisplay(child.tag)
			end

			local display = resolveDisplay(child, baseStyles)
			if display == "none" then
				inlineContainer = nil
				inlineOrder = 0
				continue
			end

			if isInlineDisplay(display) then
				if not inlineContainer then
					inlineContainer = createInlineFlowContainer(parent, blockOrder)
					blockOrder = blockOrder + 1
					inlineOrder = 0
				end

				Builder.buildChild(inlineContainer, child, inlineOrder, cssTables, isParentRichText, inheritedStyles, baseStyles)
				inlineOrder = inlineOrder + 1
			else
				inlineContainer = nil
				inlineOrder = 0
				Builder.buildChild(parent, child, blockOrder, cssTables, isParentRichText, inheritedStyles, baseStyles)
				blockOrder = blockOrder + 1
			end
		end
	end
end

-- enhancedComponentCreate
---------------------------------------------------------
local function enhancedComponentCreate(tag, props, baseStyles, hoverStyles, activeStyles)
	local gui = ComponentRegistry.create(tag, props, baseStyles, hoverStyles, activeStyles)

	if gui then
		-- Get CSS-owned properties
		local cssOwnedPropsJson = gui:GetAttribute("CssOwnedProperties")
		local cssOwnedProperties = {}
		if cssOwnedPropsJson then
			pcall(function()
				cssOwnedProperties = game:GetService("HttpService"):JSONDecode(cssOwnedPropsJson)
			end)
		end

		-- Only apply hover/active animations for properties NOT controlled by CSS
		if gui:IsA("GuiButton") then
			-- Remove default hover/active behaviors for CSS-controlled properties
			local connections = {}

			gui.MouseEnter:Connect(function()
				-- Only apply hover styles for properties not controlled by CSS
				for property, value in pairs(hoverStyles or {}) do
					if not cssOwnedProperties[property] then
						local handler = STYLE_HANDLERS[property]
						if handler and type(handler) == "function" then
							pcall(handler, gui, value, gui.Parent)
						end
					end
				end
			end)

			gui.MouseLeave:Connect(function()
				-- Only revert to base styles for properties not controlled by CSS
				for property, value in pairs(baseStyles or {}) do
					if not cssOwnedProperties[property] and hoverStyles and hoverStyles[property] then
						local handler = STYLE_HANDLERS[property]
						if handler and type(handler) == "function" then
							pcall(handler, gui, value, gui.Parent)
						end
					end
				end
			end)

			gui.MouseButton1Down:Connect(function()
				-- Only apply active styles for properties not controlled by CSS
				for property, value in pairs(activeStyles or {}) do
					if not cssOwnedProperties[property] then
						local handler = STYLE_HANDLERS[property]
						if handler and type(handler) == "function" then
							pcall(handler, gui, value, gui.Parent)
						end
					end
				end
			end)

			gui.MouseButton1Up:Connect(function()
				-- Only revert for properties not controlled by CSS
				for property, value in pairs(baseStyles or {}) do
					if not cssOwnedProperties[property] and activeStyles and activeStyles[property] then
						local handler = STYLE_HANDLERS[property]
						if handler and type(handler) == "function" then
							pcall(handler, gui, value, gui.Parent)
						end
					end
				end
			end)
		end
	end

	return gui
end

-- build
---------------------------------------------------------
function Builder.build(parent, node, cssTables, inheritedStyles)
	if not node or not node.children then
		warn("ERROR: 'node' and/or 'node.children' doesn't exist")
		return
	end

	-- Extract CSS from the HTML document itself
	local extractedCss, extractedVariables = extractCssFromHtml(node)

	-- Combine: registry defaults (handled in STYLE_HANDLERS), then cssTables, then inline <style>
	local allCssTables = {}
	-- 1) your passed‑in CSS (e.g. from <link> or API)
	for _, tbl in ipairs(cssTables or {}) do
		table.insert(allCssTables, tbl)
	end
	-- 2) inline/extracted CSS (from <style> tags in the document)
	table.insert(allCssTables, {extractedCss, extractedVariables})

	-- Handle document structure
	if node.tag == "root" then
		for _, child in ipairs(node.children) do
			if type(child) == "table" then
				if child.tag == "html" then
					Builder.build(parent, child, allCssTables, inheritedStyles)
					return
				elseif child.tag == "body" then
					Builder.build(parent, child, allCssTables, inheritedStyles)
					return
				end
			end
		end

		buildChildrenFlow(parent, node.children, allCssTables, false, inheritedStyles)
		return
	end

	if node.tag == "html" then
		local computedHtmlStyles = getComputedStyles(node, allCssTables, "", inheritedStyles)
		for _, child in ipairs(node.children) do
			if type(child) == "table" and child.tag == "body" then
				Builder.build(parent, child, allCssTables, computedHtmlStyles)
				return
			end
		end
		buildChildrenFlow(parent, node.children, allCssTables, false, computedHtmlStyles)
		return
	end

	if node.tag == "body" then
		local bodyFrame = Instance.new("ScrollingFrame")
		bodyFrame.Name = "BodyFrame"
		bodyFrame:SetAttribute("HtmlTag", "body")
		bodyFrame.Size = UDim2.new(1, 0, 1, 0)
		bodyFrame.BackgroundTransparency = 0
		bodyFrame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		bodyFrame.BorderSizePixel = 0
		bodyFrame.ScrollBarThickness = 8
		bodyFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
		bodyFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
		bodyFrame.Parent = parent

		local layout = Instance.new("UIListLayout")
		layout.Parent = bodyFrame
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 0)
		layout.FillDirection = Enum.FillDirection.Vertical
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Left

		local padding = Instance.new("UIPadding")
		padding.Parent = bodyFrame
		padding.PaddingTop = UDim.new(0, 16)
		padding.PaddingBottom = UDim.new(0, 16)
		padding.PaddingLeft = UDim.new(0, 16)
		padding.PaddingRight = UDim.new(0, 32)

		local computedBodyStyles = getComputedStyles(node, allCssTables, "", inheritedStyles)
		applyCssToGui(bodyFrame, computedBodyStyles)

		buildChildrenFlow(bodyFrame, node.children, allCssTables, false, computedBodyStyles)

		scheduleLayoutReflow(bodyFrame)
		task.delay(0.35, function()
			if bodyFrame and bodyFrame.Parent then
				bindCssAnimations(bodyFrame)
			end
		end)
	end
end

-- buildChild
---------------------------------------------------------
function Builder.buildChild(parent, child, order, cssTables, isParentRichText, inheritedStyles, precomputedBaseStyles)
	local gui
	if isParentRichText then return end
	inheritedStyles = inheritedStyles or {}

	if type(child) == "string" then
		local textContent = child
		local whiteSpaceMode = inheritedStyles and inheritedStyles["white-space"]
		if whiteSpaceMode == "pre-line" then
			textContent = textContent:gsub("[ \t\f\v]+", " ")
			textContent = textContent:gsub(" *\n *", "\n")
		elseif whiteSpaceMode ~= "pre" and whiteSpaceMode ~= "pre-wrap" then
			textContent = normalizeWhitespace(textContent)
		end
		if textContent:match("^%s*$") then return end

		local textLabel = Instance.new("TextLabel")
		textLabel.Name = "Text"
		
		local parentLayout = parent:FindFirstChildOfClass("UIListLayout")
		local isHorizontalLayout = parentLayout and parentLayout.FillDirection == Enum.FillDirection.Horizontal
		
		if isHorizontalLayout then
			textLabel.AutomaticSize = Enum.AutomaticSize.XY
			textLabel.Size = UDim2.new(0, 0, 0, 0)
		else
			textLabel.AutomaticSize = Enum.AutomaticSize.Y
			textLabel.Size = UDim2.new(1, 0, 0, 0)
		end
		
		textLabel.BackgroundTransparency = 1
		textLabel.Font = Enum.Font.SourceSans
		textLabel.TextColor3 = Color3.fromRGB(0, 0, 0)
		textLabel.TextSize = 16
		textLabel.TextXAlignment = Enum.TextXAlignment.Left
		local wrapText = not isHorizontalLayout
		if whiteSpaceMode == "nowrap" or whiteSpaceMode == "pre" then
			wrapText = false
		elseif whiteSpaceMode == "pre-wrap" then
			wrapText = true
		elseif whiteSpaceMode == "pre-line" then
			wrapText = true
		end
		textLabel.TextWrapped = wrapText
		textLabel.RichText = true
		textLabel.Text = escapeText(textContent, false)
		textLabel.LayoutOrder = order
		textLabel.Parent = parent

		applyCssToGui(textLabel, inheritedStyles)

		return
	end

	if type(child) ~= "table" then return end

	if child.tag and (child.tag:lower() == "script" or child.tag:lower() == "style") then
		return
	end

	if child.tag and child.tag:lower() == "noscript" then
		local noscriptContent = Builder.getTextFromNode(child)
		if noscriptContent and noscriptContent:match("%S") then
			local textLabel = Instance.new("TextLabel")
			textLabel.Name = "NoScriptContent"
			textLabel.AutomaticSize = Enum.AutomaticSize.Y
			textLabel.Size = UDim2.new(1, 0, 0, 0)
			textLabel.BackgroundTransparency = 1
			textLabel.Font = Enum.Font.SourceSans
			textLabel.TextColor3 = Color3.fromRGB(0, 0, 0)
			textLabel.TextSize = 16
			textLabel.TextXAlignment = Enum.TextXAlignment.Left
			textLabel.TextWrapped = true
			textLabel.RichText = true
			textLabel.Text = escapeText(noscriptContent, true)
			textLabel.LayoutOrder = order
			textLabel.Parent = parent

			applyCssToGui(textLabel, inheritedStyles)
		end
		return
	end

	local props = { attributes = child.attributes }

	local isRichTextElement = ComponentRegistry.registry[child.tag] and
		(ComponentRegistry.registry[child.tag].isRichText == true or
			(child.tag == 'p' or child.tag == 'h1' or child.tag == 'h2' or child.tag == 'h3' or
				child.tag == 'h4' or child.tag == 'h5' or child.tag == 'h6' or child.tag == 'a' or child.tag == 'button' or
				child.tag == 'label' or child.tag == 'textarea' or (child.tag == 'input' and (child.attributes.type ~= 'submit' and child.attributes.type ~= 'button')) or
				child.tag == 'td' or child.tag == 'th' or child.tag == 'pre' or child.tag == 'blockquote'))

	if not ComponentRegistry.registry[child.tag] then
		warn("HTMLToRoblox: Unsupported tag found: <" .. tostring(child.tag) .. ">")
	end

	local hasClickableChildren = containsClickableElements(child)
	local hasStyledInlineChildren = containsStyledInlineElements(child)

	-- Get computed styles and variables
	local baseStyles = precomputedBaseStyles or getComputedStyles(child, cssTables, "", inheritedStyles)
	if not baseStyles.display then
		baseStyles.display = getDefaultDisplay(child.tag)
	end

	if isRichTextElement and not hasClickableChildren and not hasStyledInlineChildren then
		props.text = Builder.reconstructHtml(child)
	elseif isRichTextElement and (hasClickableChildren or hasStyledInlineChildren) then
		local containerFrame = Instance.new("Frame")
		containerFrame.Name = "InlineContainer"
		containerFrame.BackgroundTransparency = 1
		containerFrame.AutomaticSize = Enum.AutomaticSize.Y
		containerFrame.Size = UDim2.new(1, 0, 0, 0)
		containerFrame.LayoutOrder = order
		containerFrame.Parent = parent

		applyCssToGui(containerFrame, baseStyles, parent)
		
		local layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Horizontal
		layout.Padding = UDim.new(0, 0)
		layout.Wraps = true
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.VerticalAlignment = Enum.VerticalAlignment.Top
		layout.Parent = containerFrame
		
		local childOrder = 0
		for _, grandchild in ipairs(child.children) do
			Builder.buildChild(containerFrame, grandchild, childOrder, cssTables, false, baseStyles)
			childOrder = childOrder + 1
		end
		
		return
	end

	local hoverStyles = getComputedStyles(child, cssTables, ":hover", inheritedStyles)
	local activeStyles = getComputedStyles(child, cssTables, ":active", inheritedStyles)

	local function createPseudoElement(pseudoStyles, name, layoutOrder)
		if not pseudoStyles or pseudoStyles.content == nil then
			return nil
		end

		local content = tostring(pseudoStyles.content)
		local text = content:match("^['\"](.-)['\"]$") or ""
		local isText = text ~= ""

		local element
		if isText then
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Text = text
			label.RichText = true
			label.TextWrapped = false
			label.AutomaticSize = Enum.AutomaticSize.XY
			label.TextColor3 = ComponentRegistry.parseColor(pseudoStyles.color) or Color3.fromRGB(0, 0, 0)
			local fontSizeStr = pseudoStyles["font-size"]
			label.TextSize = fontSizeStr and tonumber(fontSizeStr:match("^(%d+)px$")) or 16
			element = label
		else
			local frame = Instance.new("Frame")
			frame.BackgroundTransparency = 1
			frame.Size = UDim2.new(0, 0, 0, 0)
			element = frame
		end

		element.Name = name
		element.LayoutOrder = layoutOrder
		local pseudoParent = gui
		local pseudoPosition = tostring(pseudoStyles.position or ""):lower()
		local isAbsolutePseudo = pseudoPosition == "absolute" or pseudoPosition == "fixed"
		if isAbsolutePseudo and gui:FindFirstChildOfClass("UIListLayout") then
			local pseudoFolder = gui:FindFirstChild("PseudoPositioned")
			if not pseudoFolder then
				pseudoFolder = Instance.new("Folder")
				pseudoFolder.Name = "PseudoPositioned"
				pseudoFolder.Parent = gui
			end
			pseudoParent = pseudoFolder
		end
		element.Parent = pseudoParent
		element:SetAttribute("IsPseudoElement", true)
		applyCssToGui(element, pseudoStyles, gui)
		return element
	end

	local beforeStyles = getComputedStyles(child, cssTables, "::before", inheritedStyles)
	local afterStyles = getComputedStyles(child, cssTables, "::after", inheritedStyles)

	-- Warn about unsupported properties
	for property, value in pairs(baseStyles) do
		if not STYLE_HANDLERS[property] and not property:match("^%-%-") then
			warnUnsupportedCssProperty(property, value)
		end
	end

	for property, value in pairs(hoverStyles) do
		if not STYLE_HANDLERS[property] and not property:match("^%-%-") then
			warnUnsupportedCssProperty(property, value)
		end
	end

	for property, value in pairs(activeStyles) do
		if not STYLE_HANDLERS[property] and not property:match("^%-%-") then
			warnUnsupportedCssProperty(property, value)
		end
	end

	local registryTag = child.tag
	if not ComponentRegistry.registry[registryTag] then
		registryTag = isInlineDisplay(resolveDisplay(child, baseStyles)) and "span" or "div"
	end

	gui = ComponentRegistry.create(registryTag, props, baseStyles, hoverStyles, activeStyles)

	if gui then
		if (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) and not baseStyles["font-family"] then
			if gui.FontFace.Family == "" then
				gui.Font = Enum.Font.SourceSans
			end
		end
		
		local parentLayout = parent:FindFirstChildOfClass("UIListLayout")
		local isHorizontalLayout = parentLayout and parentLayout.FillDirection == Enum.FillDirection.Horizontal
		
		if isHorizontalLayout and (child.tag == "span" or child.tag == "b" or child.tag == "i" or child.tag == "strong" or child.tag == "em" or child.tag == "u" or child.tag == "s" or child.tag == "a" or child.tag == "label" or child.tag == "small" or child.tag == "code" or child.tag == "sup" or child.tag == "sub" or child.tag == "nobr" or child.tag == "font") then
			if gui:IsA("TextLabel") or gui:IsA("TextButton") then
				gui.AutomaticSize = Enum.AutomaticSize.XY
				gui.Size = UDim2.new(0, 0, 0, 0)
				gui.TextWrapped = false
			end
		end
		
		local appliedDisplay = resolveDisplay(child, baseStyles)
		gui:SetAttribute("ComputedDisplay", appliedDisplay)

		local cssOwnedProperties = {}
		for property, value in pairs(baseStyles) do
			if not property:match("^%-%-") then
				cssOwnedProperties[property] = true
			end
		end

		gui:SetAttribute("CssOwnedProperties", game:GetService("HttpService"):JSONEncode(cssOwnedProperties))



		---------------------------------------------------------
		-- EVENT HANDLING
		---------------------------------------------------------
		if gui:IsA("GuiButton") and not gui:GetAttribute("_ComponentRegistryStateManaged") then
			local registryEntry = ComponentRegistry.registry[child.tag]
			local baseTextColor = (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) and gui.TextColor3 or nil
			
			local cssHoverProperties = {}
			for property, value in pairs(hoverStyles) do
				cssHoverProperties[property] = true
			end
			
			local cssActiveProperties = {}
			for property, value in pairs(activeStyles) do
				cssActiveProperties[property] = true
			end
			
			local hasComponentStates = registryEntry and (registryEntry.hover or registryEntry.active)
			local hasCssHoverOrActive = (next(hoverStyles) ~= nil) or (next(activeStyles) ~= nil)
			
			if hasCssHoverOrActive or hasComponentStates then
				local function applyStylesWithCssRespect(targetStyles, cssStateProperties, registryStateProps, restoreBase)
					if targetStyles then
						for property, value in pairs(targetStyles) do
							local handler = STYLE_HANDLERS[property]
							if handler and type(handler) == "function" then
								pcall(handler, gui, value, gui.Parent)
							else
								warnUnsupportedCssProperty(property, value)
							end
						end
					end
					
					if registryStateProps and not cssStateProperties["color"] then
						if registryStateProps.TextColor3 and (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) then
							gui.TextColor3 = registryStateProps.TextColor3
						end
					elseif restoreBase and baseTextColor and not cssStateProperties["color"] then
						gui.TextColor3 = baseTextColor
					end
				end

				gui.MouseEnter:Connect(function()
					applyStylesWithCssRespect(hoverStyles, cssHoverProperties, registryEntry and registryEntry.hover, false)
				end)

				gui.MouseLeave:Connect(function()
					applyStylesWithCssRespect(baseStyles, {}, nil, true)
				end)

				gui.MouseButton1Down:Connect(function()
					applyStylesWithCssRespect(activeStyles, cssActiveProperties, registryEntry and registryEntry.active, false)
				end)

				gui.MouseButton1Up:Connect(function()
					if gui.Parent then
						local mouse = game:GetService("Players").LocalPlayer:GetMouse()
						local guiPosition = gui.AbsolutePosition
						local guiSize = gui.AbsoluteSize
						local mouseX, mouseY = mouse.X, mouse.Y

						if mouseX >= guiPosition.X and mouseX <= guiPosition.X + guiSize.X and
							mouseY >= guiPosition.Y and mouseY <= guiPosition.Y + guiSize.Y then
							-- Only apply hover if there's an explicit registry hover OR CSS hover color
							if (registryEntry and registryEntry.hover) or cssHoverProperties["color"] then
								applyStylesWithCssRespect(hoverStyles, cssHoverProperties, registryEntry and registryEntry.hover, false)
							else
								applyStylesWithCssRespect(baseStyles, {}, nil, true)
							end
						else
							applyStylesWithCssRespect(baseStyles, {}, nil, true)
						end
					else
						applyStylesWithCssRespect(baseStyles, {}, nil, true)
					end
				end)
			end
		end

		applyCssToGui(gui, baseStyles, parent)
		adjustFlexRowTextItem(parent, gui, baseStyles)

		-- Pseudo-elements must be created after the host GUI exists.
		createPseudoElement(beforeStyles, "BeforePseudo", -1000)
		createPseudoElement(afterStyles, "AfterPseudo", 1000)
		
		-- Margin wrapper for block flow (UIListLayout) to emulate CSS margins per item
		local usedMarginWrapper = false
		local parentHasListLayout = parent and parent:FindFirstChildOfClass("UIListLayout") ~= nil
		local parentDisplay = parent and tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() or ""
		local isBlockFlowParent = parentHasListLayout
			and parentDisplay ~= "flex"
			and parentDisplay ~= "inline-flex"
			and parentDisplay ~= "grid"
			and parentDisplay ~= "inline-grid"
		local positionMode = baseStyles["position"] and baseStyles["position"]:lower() or ""
		local isAbsolutePosition = positionMode == "absolute"
		local isFixedPosition = positionMode == "fixed"
		if isBlockFlowParent and not isAbsolutePosition and not isFixedPosition then
			local function getParentContentExclusionX(parentGui)
				if not parentGui or not parentGui:IsA("GuiObject") then
					return 0
				end
				local padding = parentGui:FindFirstChildOfClass("UIPadding")
				local paddingX = 0
				if padding then
					paddingX = padding.PaddingLeft.Offset + padding.PaddingRight.Offset
				end
				local stroke = parentGui:FindFirstChildOfClass("UIStroke")
				local border = stroke and stroke.Thickness or 0
				return paddingX + (border * 2)
			end

			local marginTopAttr = gui:GetAttribute("CssMarginTop")
			local marginRightAttr = gui:GetAttribute("CssMarginRight")
			local marginBottomAttr = gui:GetAttribute("CssMarginBottom")
			local marginLeftAttr = gui:GetAttribute("CssMarginLeft")
			local marginTop, marginRight, marginBottom, marginLeft
			local function normalizeMarginAttr(value)
				return type(value) == "number" and value or 0
			end
			if marginTopAttr or marginRightAttr or marginBottomAttr or marginLeftAttr then
				marginTop = normalizeMarginAttr(marginTopAttr)
				marginRight = normalizeMarginAttr(marginRightAttr)
				marginBottom = normalizeMarginAttr(marginBottomAttr)
				marginLeft = normalizeMarginAttr(marginLeftAttr)
			else
				marginTop, marginRight, marginBottom, marginLeft = resolveMarginForWrapper(baseStyles, gui, parent)
			end
			if (marginTop and marginTop ~= 0)
				or (marginRight and marginRight ~= 0)
				or (marginBottom and marginBottom ~= 0)
				or (marginLeft and marginLeft ~= 0) then
				local parentExclusionX = getParentContentExclusionX(parent)
				if parentExclusionX > 0 and gui.Size.X.Scale == 1 and gui.Size.X.Offset == 0 then
					local isAutoWidth = gui:GetAttribute("CssAutoWidth") == true
					local hasCssWidth = gui:GetAttribute("CssWidthScale") ~= nil or gui:GetAttribute("CssWidthOffset") ~= nil
					if not isAutoWidth and not hasCssWidth then
						gui.Size = UDim2.new(1, -parentExclusionX, gui.Size.Y.Scale, gui.Size.Y.Offset)
					end
				end

				local wrapper = Instance.new("Frame")
				wrapper.Name = "MarginWrapper"
				wrapper.Size = gui.Size
				local wrapperAuto = gui.AutomaticSize
				if wrapperAuto == Enum.AutomaticSize.X or wrapperAuto == Enum.AutomaticSize.XY then
					wrapperAuto = Enum.AutomaticSize.Y
				elseif wrapperAuto == Enum.AutomaticSize.None then
					if (marginTop and marginTop ~= 0) or (marginBottom and marginBottom ~= 0) then
						wrapperAuto = Enum.AutomaticSize.Y
					end
				end
				wrapper.AutomaticSize = wrapperAuto
				wrapper.BackgroundTransparency = 1
				wrapper.LayoutOrder = order
				wrapper.Parent = parent
				usedMarginWrapper = true

				local layout = Instance.new("UIListLayout")
				layout.Name = "MarginLayout"
				layout.SortOrder = Enum.SortOrder.LayoutOrder
				layout.FillDirection = Enum.FillDirection.Vertical
				layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
				layout.Parent = wrapper

				local orderIndex = 0
				if marginTop and marginTop ~= 0 then
					local topSpacer = Instance.new("Frame")
					topSpacer.Name = "MarginTop"
					topSpacer.BackgroundTransparency = 1
					topSpacer.Size = UDim2.new(1, 0, 0, marginTop)
					topSpacer.LayoutOrder = orderIndex
					topSpacer.Parent = wrapper
					orderIndex += 1
				end

				local contentHolder = Instance.new("Frame")
				contentHolder.Name = "MarginContent"
				contentHolder.BackgroundTransparency = 1
				contentHolder.AutomaticSize = Enum.AutomaticSize.Y
				contentHolder.Size = UDim2.new(1, 0, 0, 0)
				contentHolder.LayoutOrder = orderIndex
				contentHolder.Parent = wrapper
				orderIndex += 1

				local contentLayout = Instance.new("UIListLayout")
				contentLayout.Name = "MarginContentLayout"
				contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
				contentLayout.FillDirection = Enum.FillDirection.Vertical
				contentLayout.Parent = contentHolder

				if (marginLeft and marginLeft ~= 0) or (marginRight and marginRight ~= 0) then
					local padding = Instance.new("UIPadding")
					padding.PaddingLeft = UDim.new(0, marginLeft or 0)
					padding.PaddingRight = UDim.new(0, marginRight or 0)
					padding.Parent = contentHolder
				end

				gui.Parent = contentHolder
				gui.LayoutOrder = 0
				gui.Position = UDim2.new(0, 0, 0, 0)

				if marginBottom and marginBottom ~= 0 then
					local bottomSpacer = Instance.new("Frame")
					bottomSpacer.Name = "MarginBottom"
					bottomSpacer.BackgroundTransparency = 1
					bottomSpacer.Size = UDim2.new(1, 0, 0, marginBottom)
					bottomSpacer.LayoutOrder = orderIndex
					bottomSpacer.Parent = wrapper
					orderIndex += 1
				end

				local manualWrap = gui.Size.Y.Scale == 0
				if manualWrap then
					wrapper.AutomaticSize = Enum.AutomaticSize.None
				end

				-- Keep wrapper height in sync with child size to avoid collapsed margins
				local function syncWrapperSize()
					if not wrapper.Parent then
						return
					end
					if not manualWrap then
						return
					end
					local absY = gui.AbsoluteSize.Y
					if absY <= 0 then
						return
					end
					local targetY = absY + (marginTop or 0) + (marginBottom or 0)
					local current = wrapper.Size
					local targetXScale = gui.Size.X.Scale
					local targetXOffset = gui.Size.X.Offset
					if targetXScale == 0 and targetXOffset == 0 then
						local absX = gui.AbsoluteSize.X
						if absX > 0 then
							targetXOffset = absX
						end
					end
					if current.Y.Scale ~= 0 or math.abs(current.Y.Offset - targetY) > 0.5
						or current.X.Scale ~= targetXScale or current.X.Offset ~= targetXOffset then
						wrapper.Size = UDim2.new(targetXScale, targetXOffset, 0, targetY)
					end
				end

				syncWrapperSize()
				registerConnection(wrapper, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncWrapperSize))
				parent = wrapper
				parentHasListLayout = parent:FindFirstChildOfClass("UIListLayout") ~= nil
			end
		end
		
		-- Check if we need a wrapper frame to handle positioning with UIListLayout
		-- UIListLayout overrides Position, so we need a wrapper when top/left/right/bottom are set
		-- EXCEPT for position: absolute, which should be removed from layout flow entirely
		local needsWrapper = false
		local hasPositioning = baseStyles["top"] or baseStyles["left"] or baseStyles["right"] or baseStyles["bottom"]
		parentHasListLayout = parent and parent:FindFirstChildOfClass("UIListLayout") ~= nil
		positionMode = baseStyles["position"] and baseStyles["position"]:lower() or ""
		isAbsolutePosition = positionMode == "absolute"
		isFixedPosition = positionMode == "fixed"
		
		if hasPositioning and parentHasListLayout and not isAbsolutePosition and not isFixedPosition then
			needsWrapper = true
		end
		
		if needsWrapper then
			-- Create wrapper frame
			local wrapper = Instance.new("Frame")
			wrapper.Name = "PositionWrapper"
			wrapper.Size = gui.Size
			wrapper.AutomaticSize = gui.AutomaticSize
			wrapper.BackgroundTransparency = 1
			wrapper.LayoutOrder = order
			wrapper.Parent = parent
			
			-- Move gui inside wrapper and reset its position
			gui.Parent = wrapper
			gui.LayoutOrder = 0
			-- Position will be applied by CSS handlers
			
			gui:SetAttribute("HtmlTag", child.tag)
		elseif isFixedPosition then
			local fixedRoot = findFixedRoot(parent)
			local folder = fixedRoot:FindFirstChild("FixedPositioned")
			if not folder then
				folder = Instance.new("Folder")
				folder.Name = "FixedPositioned"
				folder.Parent = fixedRoot
			end
			gui.Parent = folder

			-- Re-apply positioning relative to the fixed root
			if baseStyles["left"] then STYLE_HANDLERS["left"](gui, baseStyles["left"], fixedRoot) end
			if baseStyles["right"] then STYLE_HANDLERS["right"](gui, baseStyles["right"], fixedRoot) end
			if baseStyles["top"] then STYLE_HANDLERS["top"](gui, baseStyles["top"], fixedRoot) end
			if baseStyles["bottom"] then STYLE_HANDLERS["bottom"](gui, baseStyles["bottom"], fixedRoot) end

			local marginAuto = baseStyles["margin"] and baseStyles["margin"]:lower() == "auto"
			local marginLeftAuto = baseStyles["margin-left"] and baseStyles["margin-left"]:lower() == "auto"
			local marginRightAuto = baseStyles["margin-right"] and baseStyles["margin-right"]:lower() == "auto"
			local hasMarginAuto = marginAuto or (marginLeftAuto and marginRightAuto)
			local leftSet = baseStyles["left"] and baseStyles["left"]:lower() ~= "auto"
			local rightSet = baseStyles["right"] and baseStyles["right"]:lower() ~= "auto"
			if hasMarginAuto and leftSet and rightSet then
				gui.AnchorPoint = Vector2.new(0.5, gui.AnchorPoint.Y)
				gui.Position = UDim2.new(0.5, gui.Position.X.Offset, gui.Position.Y.Scale, gui.Position.Y.Offset)
			end

			gui:SetAttribute("HtmlTag", child.tag)
		elseif isAbsolutePosition and parentHasListLayout then
			-- For absolute positioned elements in a parent with UIListLayout,
			-- parent them to a Folder so UIListLayout ignores them
			local folder = parent:FindFirstChild("AbsolutePositioned")
			if not folder then
				folder = Instance.new("Folder")
				folder.Name = "AbsolutePositioned"
				folder.Parent = parent
			end
			gui.Parent = folder

			local hasNoInset = not baseStyles["left"]
				and not baseStyles["right"]
				and not baseStyles["top"]
				and not baseStyles["bottom"]
			if hasNoInset then
				local parentDisplay = tostring(parent:GetAttribute("ComputedDisplay") or ""):lower()
				if parentDisplay == "flex" or parentDisplay == "inline-flex" then
					local justify = tostring(parent:GetAttribute("FlexJustifyContent") or ""):lower()
					local align = tostring(parent:GetAttribute("FlexAlignItems") or ""):lower()

					local centerX = justify == "center"
					local centerY = align == "center" or align == "stretch"

					if centerX or centerY then
						local anchorX = centerX and 0.5 or gui.AnchorPoint.X
						local anchorY = centerY and 0.5 or gui.AnchorPoint.Y
						local posXScale = centerX and 0.5 or gui.Position.X.Scale
						local posXOffset = centerX and 0 or gui.Position.X.Offset
						local posYScale = centerY and 0.5 or gui.Position.Y.Scale
						local posYOffset = centerY and 0 or gui.Position.Y.Offset

						gui.AnchorPoint = Vector2.new(anchorX, anchorY)
						gui.Position = UDim2.new(posXScale, posXOffset, posYScale, posYOffset)
					end
				end
			end
			
			-- Apply centering ONLY if margin is auto AND both horizontal edges are set (left and right)
			-- When both edges are set with margin auto, CSS centers the element
			local marginAuto = baseStyles["margin"] and baseStyles["margin"]:lower() == "auto"
			local marginLeftAuto = baseStyles["margin-left"] and baseStyles["margin-left"]:lower() == "auto"
			local marginRightAuto = baseStyles["margin-right"] and baseStyles["margin-right"]:lower() == "auto"
			local hasMarginAuto = marginAuto or (marginLeftAuto and marginRightAuto)
			
			-- Check if both left and right are explicitly set (not "auto")
			local leftSet = baseStyles["left"] and baseStyles["left"]:lower() ~= "auto"
			local rightSet = baseStyles["right"] and baseStyles["right"]:lower() ~= "auto"
			
			if hasMarginAuto and leftSet and rightSet then
				gui.AnchorPoint = Vector2.new(0.5, gui.AnchorPoint.Y)
				gui.Position = UDim2.new(0.5, gui.Position.X.Offset, gui.Position.Y.Scale, gui.Position.Y.Offset)
			end
			
			gui:SetAttribute("HtmlTag", child.tag)
		else
			-- Normal flow
			if not usedMarginWrapper then
				gui.LayoutOrder = order
				gui.Parent = parent
			end
			gui:SetAttribute("HtmlTag", child.tag)
		end





		---------------------------------------------------------
		-- ATTRIBUTE HANDLING
		---------------------------------------------------------
		if child.attributes then
			for attr, value in pairs(child.attributes) do
				local attrLower = attr:lower()
				local handler = ATTRIBUTE_HANDLERS[attrLower]
				if type(handler) == "function" then
					pcall(handler, gui, value, parent)
				elseif not handler and not STYLE_HANDLERS[attrLower] then
					if not attrLower:match("^data-") then
						warn("HTMLToRoblox: Unsupported attribute '" .. attr .. "' for tag <" .. child.tag .. ">")
					end
				end
			end
		end



		---------------------------------------------------------
		-- TAG IMPLIMENTATIONS
		---------------------------------------------------------
		if child.tag == "img" and child.attributes.src and gui:IsA("Frame") then
			local imageLabel = gui:FindFirstChildOfClass("ImageLabel") or Instance.new("ImageLabel")
			imageLabel.Parent = gui
			imageLabel.Size = UDim2.new(1,0,1,0)
			imageLabel.BackgroundTransparency = 1
			imageLabel.Image = child.attributes.src
			imageLabel.ScaleType = Enum.ScaleType.Fit
			gui.AutomaticSize = Enum.AutomaticSize.None
		elseif child.tag == "input" and child.attributes.type ~= "hidden" and gui:IsA("TextBox") then
			if child.attributes.type == "password" then
				gui.Text = string.rep("•", #gui.Text)
				local realPassword = ""
				local ignore = false
				local textbox = gui

				textbox:GetPropertyChangedSignal("Text"):Connect(function()
					if ignore then return end
					local visualText = textbox.Text
					local numBullets = #visualText
					local numReal = #realPassword
					if numBullets < numReal then
						realPassword = string.sub(realPassword, 1, numBullets)
					elseif numBullets > numReal then
						local addedCount = numBullets - numReal
						realPassword = realPassword .. string.sub(visualText, numReal + 1)
					end
					ignore = true
					textbox.Text = string.rep("•", #realPassword)
					ignore = false
					textbox.CursorPosition = #textbox.Text + 1
				end)
			end
			if child.attributes.maxlength then
				local maxLen = tonumber(child.attributes.maxlength)
				if maxLen then
					gui:GetPropertyChangedSignal("Text"):Connect(function()
						if gui.Text:len() > maxLen then
							gui.Text = gui.Text:sub(1, maxLen)
						end
					end)
				end
			end
		elseif child.tag == "li" and gui then
			local parentLayout = parent and parent:FindFirstChildOfClass("UIListLayout")
			local contentLabel = gui:FindFirstChild("Content")
			local bulletLabel = gui:FindFirstChild("Bullet")

			if parentLayout and parentLayout.Parent and parentLayout.Parent:GetAttribute("HtmlTag") == "ol" then
				local listCounter = parentLayout.Parent:GetAttribute("ListCounter") or 0
				listCounter = listCounter + 1
				parentLayout.Parent:SetAttribute("ListCounter", listCounter)
				if bulletLabel then
					bulletLabel.Text = tostring(listCounter) .. "."
				end
			end
			if contentLabel then
				for _, c in ipairs(child.children) do
					if type(c) == "string" then
						contentLabel.Text = (contentLabel.Text or "") .. escapeText(c, true)
					end
				end
			end
		end
	end

	-- Prepare inherited styles for children
	local inheritedStylesForChildren = {}
	for property, value in pairs(baseStyles) do
		if INHERITABLE_PROPERTIES[property] or property:match("^%-%-") then
			inheritedStylesForChildren[property] = value
		end
	end
	for property, value in pairs(inheritedStyles) do
		if (INHERITABLE_PROPERTIES[property] or property:match("^%-%-"))
			and not inheritedStylesForChildren[property] then
			inheritedStylesForChildren[property] = value
		end
	end

	-- Process children
	if child.children and #child.children > 0 then
		local nextParent = gui or parent
		buildChildrenFlow(nextParent, child.children, cssTables, isRichTextElement, inheritedStylesForChildren)
	end

	-- Post-build adjustments (unchanged from original)
	if child.tag == "center" and gui then
		for _, descendant in ipairs(gui:GetDescendants()) do
			if descendant:IsA("TextLabel") then
				if descendant.Parent:GetAttribute("HtmlTag") ~= "tr" then
					descendant.TextXAlignment = Enum.TextXAlignment.Center
				end
			end
			if descendant:IsA("UIListLayout") then
				descendant.HorizontalAlignment = Enum.HorizontalAlignment.Center
			end
		end
	end

	if child.tag == "input" and child.attributes and child.attributes.type == "radio" then
		props.attributes = props.attributes or {}
		props.attributes.id = child.attributes.id
		props.attributes.name = child.attributes.name
		props.attributes.value = child.attributes.value
		props.attributes.checked = child.attributes.checked == "checked" or child.attributes.checked == "" -- Handle checked attribute
		-- Look for a label with a matching 'for' attribute
		local labelText = nil
		if child.attributes.id then
			-- Search all siblings for a label with a matching 'for' attribute
			local parentNode = parent and parent:GetAttribute("HtmlTag")
			if parentNode then
				for _, sibling in ipairs(parentNode:GetChildren()) do
					if sibling:GetAttribute("HtmlTag") == "label" and sibling:GetAttribute("For") == child.attributes.id then
						labelText = sibling.Text
						break
					end
				end
			end
		end
		-- Fallback to next sibling if no 'for' match found
		if not labelText then
			local nextSiblingIndex = order + 1
			if nextSiblingIndex <= #parent:GetChildren() then
				local nextSibling = parent:GetChildren()[nextSiblingIndex]
				if nextSibling and nextSibling:GetAttribute("HtmlTag") == "label" and nextSibling.Text then
					labelText = nextSibling.Text
				end
			end
		end
		if labelText then
			props.attributes.label = labelText
		end
	end

	if gui and child.tag == "table" then
		local spacing = child.attributes.cellspacing and tonumber(child.attributes.cellspacing)
		local padding = child.attributes.cellpadding and tonumber(child.attributes.cellpadding)

		if spacing and spacing > 0 then
			for _, row in ipairs(gui:GetChildren()) do
				if row:IsA("GuiObject") and (row:GetAttribute("HtmlTag") == "tr" or row:GetAttribute("HtmlTag") == "thead" or row:GetAttribute("HtmlTag") == "tbody" or row:GetAttribute("HtmlTag") == "tfoot") then
					local rowLayout = row:FindFirstChildOfClass("UIListLayout")
					if rowLayout then
						rowLayout.Padding = UDim.new(0, spacing)
					end
				end
			end
		end

		if padding and padding > 0 then
			for _, row in ipairs(gui:GetChildren()) do
				if row:IsA("GuiObject") then
					for _, cell in ipairs(row:GetChildren()) do
						if cell:IsA("GuiObject") and (cell:GetAttribute("HtmlTag") == "td" or cell:GetAttribute("HtmlTag") == "th") then
							local uiPadding = cell:FindFirstChildOfClass("UIPadding")
							if not uiPadding then
								uiPadding = Instance.new("UIPadding")
								uiPadding.Parent = cell
							end
							uiPadding.PaddingLeft = UDim.new(0, padding)
							uiPadding.PaddingRight = UDim.new(0, padding)
							uiPadding.PaddingTop = UDim.new(0, padding)
							uiPadding.PaddingBottom = UDim.new(0, padding)
						end
					end
				end
			end
		end

		gui:SetAttribute("NeedsColumnEqualization", true)
	end

	local function finalizeTableWidths(parentGui)
		if not parentGui then return end
		for _, descendant in ipairs(parentGui:GetDescendants()) do
			if descendant:GetAttribute("HtmlTag") == "table" and descendant:GetAttribute("NeedsColumnEqualization") then
				coroutine.wrap(function()
					task.wait(0.1)
					equalizeTableColumnWidths(descendant)
					descendant:SetAttribute("NeedsColumnEqualization", nil)
				end)()
			end
		end
	end

	if parent and parent.Name == "BodyFrame" then
		finalizeTableWidths(parent)
	end
end
return Builder
