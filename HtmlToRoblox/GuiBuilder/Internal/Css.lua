local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Utils = require("./Utils")
local ComponentRegistry = require("../ComponentRegistry")

local Css = {}

local FetchPage
local WARNED_PROPERTIES = {}

local function parseCssValue(value)
	local str = tostring(value)
	local cleanValue, important = str:match("^(.-)%s*!%s*important%s*$")
	if cleanValue then
		return cleanValue:match("^%s*(.-)%s*$"), true
	else
		return str:match("^%s*(.-)%s*$"), false
	end
end

local function parsePx(value)
	local cleanValue, isImportant = parseCssValue(value)
	local num = cleanValue:match("^(%d+)px$")
	return num and tonumber(num), isImportant
end

local function parseDimension(value, gui, parent, direction, returnPercentAsScale, baseFontSize)
	local cleanValue, isImportant = parseCssValue(value)

	if cleanValue:lower() == "auto" then
		return "auto", nil, isImportant
	end

	if cleanValue:match("^calc%(") then
		local inner = cleanValue:match("^calc%((.+)%)$")
		if inner then
			inner = inner:gsub("%s+", "")
			local total = 0
			local term = ""
			local sign = 1
			local depth = 0

			local function flushTerm()
				if term == "" then
					return
				end
				local termValue = parseDimension(term, gui, parent, direction, false, baseFontSize)
				if type(termValue) == "number" then
					total += sign * termValue
				end
				term = ""
			end

			for i = 1, #inner do
				local ch = inner:sub(i, i)
				if ch == "(" then
					depth += 1
				elseif ch == ")" then
					depth = math.max(0, depth - 1)
				end

				if (ch == "+" or ch == "-") and depth == 0 then
					flushTerm()
					sign = (ch == "-") and -1 or 1
				else
					term ..= ch
				end
			end
			flushTerm()

			return total, nil, isImportant
		end
	end

	local num, unit = cleanValue:match("^([%-%d%.]+)([%w%%]*)$")
	if not num then return nil, "Invalid dimension format: " .. tostring(value), isImportant end
	num = tonumber(num)
	if not num then return nil, "Invalid number in dimension: " .. tostring(value), isImportant end

	local parentSize = 0
	if parent then
		parentSize = (direction == "y" or direction == "Y") and parent.AbsoluteSize.Y or parent.AbsoluteSize.X
		if typeof(parent) == "Instance" and parent:IsA("GuiObject") then
			local padding = parent:FindFirstChildOfClass("UIPadding")
			if padding then
				if direction == "y" or direction == "Y" then
					parentSize -= (padding.PaddingTop.Offset + padding.PaddingBottom.Offset)
				else
					parentSize -= (padding.PaddingLeft.Offset + padding.PaddingRight.Offset)
				end
				if parentSize < 0 then
					parentSize = 0
				end
			end
		end
	end

	if unit == "" or unit == "px" then
		return num, nil, isImportant
	elseif unit == "em" or unit == "rem" then
		local fontSize = baseFontSize or 16
		if not baseFontSize and gui and (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) then
			if gui.TextSize > 0 then
				fontSize = gui.TextSize
			end
		end
		return num * fontSize, nil, isImportant
	elseif unit == "%" then
		if returnPercentAsScale then
			return { scale = num / 100 }, nil, isImportant
		else
			return (num / 100) * parentSize, nil, isImportant
		end
	elseif unit == "vw" then
		return (num / 100) * 1920, nil, isImportant
	elseif unit == "vh" then
		return (num / 100) * workspace.CurrentCamera.ViewportSize.Y, nil, isImportant
	elseif unit == "vmin" then
		return (num / 100) * math.min(1920, 1080), nil, isImportant
	elseif unit == "vmax" then
		return (num / 100) * math.max(workspace.CurrentCamera.ViewportSize.X, workspace.CurrentCamera.ViewportSize.Y), nil, isImportant
	else
		return nil, "Unsupported unit: " .. unit, isImportant
	end
end

local function parseTransition(value)
	local parts = {}
	for part in value:gmatch("%S+") do
		table.insert(parts, part:lower())
	end

	local transition = {
		property = "all",
		duration = 0.1,
		easingStyle = Enum.EasingStyle.Quad,
		easingDirection = Enum.EasingDirection.Out,
		delay = 0,
	}

	for _, part in ipairs(parts) do
		local timeValue = part:match("^([%d%.]+)s$")
		if timeValue then
			local time = tonumber(timeValue)
			if not transition.durationSet then
				transition.duration = time
				transition.durationSet = true
			else
				transition.delay = time
			end
		elseif part:match("ease") then
			if part == "ease" then
				transition.easingStyle = Enum.EasingStyle.Quad
				transition.easingDirection = Enum.EasingDirection.Out
			elseif part == "ease-in" then
				transition.easingStyle = Enum.EasingStyle.Quad
				transition.easingDirection = Enum.EasingDirection.In
			elseif part == "ease-out" then
				transition.easingStyle = Enum.EasingStyle.Quad
				transition.easingDirection = Enum.EasingDirection.Out
			elseif part == "ease-in-out" then
				transition.easingStyle = Enum.EasingStyle.Quad
				transition.easingDirection = Enum.EasingDirection.InOut
			elseif part == "linear" then
				transition.easingStyle = Enum.EasingStyle.Linear
				transition.easingDirection = Enum.EasingDirection.InOut
			end
		elseif part ~= "all" and not part:match("^[%d%.]+s$") and not part:match("ease") then
			transition.property = part
		end
	end

	transition.durationSet = nil

	return transition
end

local function warnUnsupportedCssProperty(property, value)
	if tostring(property):match("^%-%-") then
		return
	end
	local warningKey = "property:" .. property
	if not WARNED_PROPERTIES[warningKey] then
		WARNED_PROPERTIES[warningKey] = true
		warn(("HTMLToRoblox: Unsupported CSS property '%s' with value '%s'"):format(property, tostring(value)))
	end
end

local function parseColorAndAlpha(value)
	if not value then
		return Color3.new(0, 0, 0), 0
	end

	local raw = tostring(value):lower():gsub("%s+", "")
	if raw == "transparent" then
		return Color3.new(0, 0, 0), 1
	end

	local r, g, b, a = raw:match("^rgba%((%d+),(%d+),(%d+),([%d%.]+)%)")
	if r and g and b and a then
		local alpha = tonumber(a) or 1
		return Color3.fromRGB(tonumber(r), tonumber(g), tonumber(b)), math.clamp(1 - alpha, 0, 1)
	end

	local function hslToRgb(h, s, l)
		h = h % 360
		s = math.clamp(s / 100, 0, 1)
		l = math.clamp(l / 100, 0, 1)

		local c = (1 - math.abs(2 * l - 1)) * s
		local x = c * (1 - math.abs((h / 60) % 2 - 1))
		local m = l - c / 2
		local r1, g1, b1 = 0, 0, 0

		if h < 60 then
			r1, g1, b1 = c, x, 0
		elseif h < 120 then
			r1, g1, b1 = x, c, 0
		elseif h < 180 then
			r1, g1, b1 = 0, c, x
		elseif h < 240 then
			r1, g1, b1 = 0, x, c
		elseif h < 300 then
			r1, g1, b1 = x, 0, c
		else
			r1, g1, b1 = c, 0, x
		end

		return Color3.new(r1 + m, g1 + m, b1 + m)
	end

	local h, s, l, alpha = raw:match("^hsla%(([%-%d%.]+),([%-%d%.]+)%%,([%-%d%.]+)%%,([%d%.]+)%)$")
	if h and s and l and alpha then
		local color = hslToRgb(tonumber(h), tonumber(s), tonumber(l))
		return color, math.clamp(1 - (tonumber(alpha) or 1), 0, 1)
	end

	local hex = raw:gsub("#", "")
	if #hex == 8 then
		local rHex = tonumber(hex:sub(1, 2), 16)
		local gHex = tonumber(hex:sub(3, 4), 16)
		local bHex = tonumber(hex:sub(5, 6), 16)
		local aHex = tonumber(hex:sub(7, 8), 16)
		if rHex and gHex and bHex and aHex then
			return Color3.fromRGB(rHex, gHex, bHex), math.clamp(1 - (aHex / 255), 0, 1)
		end
	elseif #hex == 4 then
		local rHex = tonumber(hex:sub(1, 1) .. hex:sub(1, 1), 16)
		local gHex = tonumber(hex:sub(2, 2) .. hex:sub(2, 2), 16)
		local bHex = tonumber(hex:sub(3, 3) .. hex:sub(3, 3), 16)
		local aHex = tonumber(hex:sub(4, 4) .. hex:sub(4, 4), 16)
		if rHex and gHex and bHex and aHex then
			return Color3.fromRGB(rHex, gHex, bHex), math.clamp(1 - (aHex / 255), 0, 1)
		end
	end

	return ComponentRegistry.parseColor(raw), 0
end

local function buildClassSet(classString)
	local set = {}
	if not classString then
		return set
	end
	for className in tostring(classString):gmatch("%S+") do
		set[className] = true
	end
	return set
end

local function readIdentifier(text, startIndex)
	local len = #text
	local i = startIndex
	while i <= len and text:sub(i, i):match("[%w%-%_]") do
		i += 1
	end
	if i == startIndex then
		return nil, startIndex
	end
	return text:sub(startIndex, i - 1), i
end

local function findMatchingDelimiter(text, openIndex, openChar, closeChar)
	local depth = 0
	local quote = nil
	local escape = false

	for i = openIndex, #text do
		local ch = text:sub(i, i)
		if quote then
			if escape then
				escape = false
			elseif ch == "\\" then
				escape = true
			elseif ch == quote then
				quote = nil
			end
		else
			if ch == "'" or ch == "\"" then
				quote = ch
			elseif ch == openChar then
				depth += 1
			elseif ch == closeChar then
				depth -= 1
				if depth == 0 then
					return i
				end
			end
		end
	end

	return nil
end

local function splitTopLevelByComma(value)
	local results = {}
	if not value then
		return results
	end

	local quote = nil
	local escape = false
	local depthParen = 0
	local depthBracket = 0
	local current = {}

	for i = 1, #value do
		local ch = value:sub(i, i)
		if quote then
			table.insert(current, ch)
			if escape then
				escape = false
			elseif ch == "\\" then
				escape = true
			elseif ch == quote then
				quote = nil
			end
		else
			if ch == "'" or ch == "\"" then
				quote = ch
				table.insert(current, ch)
			elseif ch == "(" then
				depthParen += 1
				table.insert(current, ch)
			elseif ch == ")" then
				depthParen = math.max(0, depthParen - 1)
				table.insert(current, ch)
			elseif ch == "[" then
				depthBracket += 1
				table.insert(current, ch)
			elseif ch == "]" then
				depthBracket = math.max(0, depthBracket - 1)
				table.insert(current, ch)
			elseif ch == "," and depthParen == 0 and depthBracket == 0 then
				local token = Utils.trim(table.concat(current))
				if token ~= "" then
					table.insert(results, token)
				end
				current = {}
			else
				table.insert(current, ch)
			end
		end
	end

	local token = Utils.trim(table.concat(current))
	if token ~= "" then
		table.insert(results, token)
	end

	return results
end

local function extractPseudo(selector)
	selector = Utils.trim(selector or "")
	if selector == "" then
		return "", {}
	end

	local baseEnd = #selector
	local quote = nil
	local escape = false
	local depthParen = 0
	local depthBracket = 0

	for i = 1, #selector do
		local ch = selector:sub(i, i)
		if quote then
			if escape then
				escape = false
			elseif ch == "\\" then
				escape = true
			elseif ch == quote then
				quote = nil
			end
		else
			if ch == "'" or ch == "\"" then
				quote = ch
			elseif ch == "(" then
				depthParen += 1
			elseif ch == ")" then
				depthParen = math.max(0, depthParen - 1)
			elseif ch == "[" then
				depthBracket += 1
			elseif ch == "]" then
				depthBracket = math.max(0, depthBracket - 1)
			elseif ch == ":" and depthParen == 0 and depthBracket == 0 then
				baseEnd = i - 1
				break
			end
		end
	end

	local base = Utils.trim(selector:sub(1, baseEnd))
	local pseudoList = {}
	local i = baseEnd + 1
	local len = #selector

	while i <= len do
		if selector:sub(i, i) ~= ":" then
			break
		end

		local isElement = false
		if selector:sub(i, i + 1) == "::" then
			isElement = true
			i += 2
		else
			i += 1
		end

		local name, nextIndex = readIdentifier(selector, i)
		if not name then
			return nil, nil
		end
		i = nextIndex

		local arg = nil
		if selector:sub(i, i) == "(" then
			local closeParen = findMatchingDelimiter(selector, i, "(", ")")
			if not closeParen then
				return nil, nil
			end
			arg = selector:sub(i + 1, closeParen - 1)
			i = closeParen + 1
		end

		table.insert(pseudoList, {
			name = name:lower(),
			arg = arg and Utils.trim(arg) or nil,
			isElement = isElement,
		})
	end

	return base, pseudoList
end

local function parseAttributeSelector(content)
	local token = Utils.trim(content or "")
	if token == "" then
		return nil
	end

	local nameOnly = token:match("^([%w%-:_]+)$")
	if nameOnly then
		return {
			name = nameOnly:lower(),
			operator = nil,
			value = nil,
		}
	end

	local name, operator, value = token:match("^([%w%-:_]+)%s*([%~|%^%$%*]?=)%s*(.-)$")
	if not name or not operator then
		return nil
	end

	value = Utils.trim(value or "")
	if (value:sub(1, 1) == "'" and value:sub(-1) == "'")
		or (value:sub(1, 1) == "\"" and value:sub(-1) == "\"") then
		value = value:sub(2, -2)
	end

	return {
		name = name:lower(),
		operator = operator,
		value = value,
	}
end

local function parseCompoundSelector(selector)
	selector = Utils.trim(selector or "")
	if selector == "" or selector == "*" then
		return {
			tag = nil,
			id = nil,
			classes = {},
			attrs = {},
			wildcard = selector == "*",
		}
	end

	local result = {
		tag = nil,
		id = nil,
		classes = {},
		attrs = {},
		wildcard = false,
	}

	local len = #selector
	local i = 1

	local first = selector:sub(i, i)
	if first:match("[%a_]") then
		local tag, nextIndex = readIdentifier(selector, i)
		if tag then
			result.tag = tag:lower()
			i = nextIndex
		end
	elseif first == "*" then
		result.wildcard = true
		i += 1
	end

	while i <= len do
		local ch = selector:sub(i, i)
		if ch == "#" then
			i += 1
			local id, nextIndex = readIdentifier(selector, i)
			if not id then
				return nil
			end
			result.id = id
			i = nextIndex
		elseif ch == "." then
			i += 1
			local className, nextIndex = readIdentifier(selector, i)
			if not className then
				return nil
			end
			table.insert(result.classes, className)
			i = nextIndex
		elseif ch == "[" then
			local closeBracket = findMatchingDelimiter(selector, i, "[", "]")
			if not closeBracket then
				return nil
			end
			local attr = parseAttributeSelector(selector:sub(i + 1, closeBracket - 1))
			if not attr then
				return nil
			end
			table.insert(result.attrs, attr)
			i = closeBracket + 1
		elseif ch:match("%s") then
			i += 1
		else
			return nil
		end
	end

	return result
end

local function matchAttributeSelector(node, attr)
	if not attr or not attr.name then
		return false
	end

	local attrs = node.attributes or {}
	local attrValue = attrs[attr.name]
	if attrValue == nil then
		return false
	end

	if not attr.operator then
		return true
	end

	local value = tostring(attr.value or "")
	local nodeValue = tostring(attrValue)

	if attr.operator == "=" then
		return nodeValue == value
	elseif attr.operator == "~=" then
		for token in nodeValue:gmatch("%S+") do
			if token == value then
				return true
			end
		end
		return false
	elseif attr.operator == "^=" then
		return nodeValue:sub(1, #value) == value
	elseif attr.operator == "$=" then
		return value == "" or nodeValue:sub(-#value) == value
	elseif attr.operator == "*=" then
		return value == "" or nodeValue:find(value, 1, true) ~= nil
	elseif attr.operator == "|=" then
		return nodeValue == value or nodeValue:sub(1, #value + 1) == (value .. "-")
	end

	return false
end

local function calculateSpecificity(selector)
	selector = Utils.trim(selector or "")
	if selector == "" then
		return 0
	end

	selector = selector:gsub("%s*([>+~])%s*", " %1 ")

	local ids = 0
	local classes = 0
	local elements = 0

	for part in selector:gmatch("%S+") do
		if part ~= ">" and part ~= "+" and part ~= "~" then
			local baseSelector, pseudoList = extractPseudo(part)
			if baseSelector == nil then
				continue
			end

			local compound = parseCompoundSelector(baseSelector)
			if compound then
				if compound.id then
					ids += 1
				end
				classes += #compound.classes
				classes += #compound.attrs
				if compound.tag and compound.tag ~= "" then
					elements += 1
				end
			end

			for _, pseudo in ipairs(pseudoList) do
				if pseudo.isElement then
					elements += 1
				else
					classes += 1
				end
			end
		end
	end

	return (ids * 10000) + (classes * 100) + elements
end

local function getElementIndex(node)
	if not node or not node.parent or not node.parent.children then
		return nil, nil
	end
	local index = 0
	local total = 0
	for _, child in ipairs(node.parent.children) do
		if type(child) == "table" then
			total += 1
			if child == node then
				index = total
			end
		end
	end
	return index, total
end

local function getElementIndexOfType(node)
	if not node or not node.parent or not node.parent.children or not node.tag then
		return nil, nil
	end
	local index = 0
	local total = 0
	for _, child in ipairs(node.parent.children) do
		if type(child) == "table" and child.tag == node.tag then
			total += 1
			if child == node then
				index = total
			end
		end
	end
	return index, total
end

local function getPreviousSibling(node)
	if not node or not node.parent or not node.parent.children then
		return nil
	end
	local prev = nil
	for _, child in ipairs(node.parent.children) do
		if child == node then
			return prev
		end
		if type(child) == "table" then
			prev = child
		end
	end
	return nil
end

local function matchesSimpleSelector(node, selector)
	if not node or type(node) ~= "table" then
		return false
	end

	selector = Utils.trim(selector or "")
	if selector == "" or selector == "*" then
		return true
	end

	local baseSelector, pseudoList = extractPseudo(selector)
	if baseSelector == nil then
		return false
	end

	local compound = parseCompoundSelector(baseSelector)
	if not compound then
		return false
	end

	if compound.tag and compound.tag ~= "" then
		if not node.tag or node.tag:lower() ~= compound.tag then
			return false
		end
	end

	if compound.id then
		if not node.attributes or tostring(node.attributes.id) ~= compound.id then
			return false
		end
	end

	if #compound.classes > 0 then
		local classSet = buildClassSet(node.attributes and node.attributes.class)
		for _, className in ipairs(compound.classes) do
			if not classSet[className] then
				return false
			end
		end
	end

	for _, attr in ipairs(compound.attrs) do
		if not matchAttributeSelector(node, attr) then
			return false
		end
	end

	for _, pseudo in ipairs(pseudoList) do
		if pseudo.isElement then
			return false
		end

		local pseudoName = pseudo.name
		local pseudoArg = pseudo.arg
		if pseudoName == "hover"
			or pseudoName == "active"
			or pseudoName == "focus"
			or pseudoName == "focus-visible"
			or pseudoName == "visited"
			or pseudoName == "link" then
			continue
		elseif pseudoName == "root" then
			if not node.tag or node.tag:lower() ~= "html" then
				return false
			end
		elseif pseudoName == "first-child" then
			local index = getElementIndex(node)
			if index ~= 1 then
				return false
			end
		elseif pseudoName == "last-child" then
			local index, total = getElementIndex(node)
			if index ~= total then
				return false
			end
		elseif pseudoName == "nth-child" then
			local index = getElementIndex(node)
			if pseudoArg == "odd" then
				if not index or index % 2 == 0 then
					return false
				end
			elseif pseudoArg == "even" then
				if not index or index % 2 ~= 0 then
					return false
				end
			else
				local nth = tonumber(pseudoArg)
				if not index or index ~= nth then
					return false
				end
			end
		elseif pseudoName == "first-of-type" then
			local index = getElementIndexOfType(node)
			if index ~= 1 then
				return false
			end
		elseif pseudoName == "last-of-type" then
			local index, total = getElementIndexOfType(node)
			if index ~= total then
				return false
			end
		elseif pseudoName == "nth-of-type" then
			local index = getElementIndexOfType(node)
			local nth = tonumber(pseudoArg)
			if not index or index ~= nth then
				return false
			end
		else
			return false
		end
	end

	return true
end

local function matchesSelector(node, selector)
	if not node then
		return false
	end

	selector = Utils.trim(selector or "")
	if selector == "" then
		return false
	end

	selector = selector:gsub("%s*([>+~])%s*", " %1 ")
	local parts = {}
	for part in selector:gmatch("%S+") do
		table.insert(parts, part)
	end

	local function matchFrom(nodeToCheck, index)
		if index < 1 then
			return true
		end

		local part = parts[index]
		if part == ">" then
			local parent = nodeToCheck.parent
			if not parent then
				return false
			end
			if not matchesSimpleSelector(parent, parts[index - 1]) then
				return false
			end
			return matchFrom(parent, index - 2)
		elseif part == "+" then
			local prev = getPreviousSibling(nodeToCheck)
			if not prev or not matchesSimpleSelector(prev, parts[index - 1]) then
				return false
			end
			return matchFrom(prev, index - 2)
		elseif part == "~" then
			local prev = getPreviousSibling(nodeToCheck)
			while prev do
				if matchesSimpleSelector(prev, parts[index - 1]) then
					return matchFrom(prev, index - 2)
				end
				prev = getPreviousSibling(prev)
			end
			return false
		else
			if not matchesSimpleSelector(nodeToCheck, part) then
				return false
			end
			if index == 1 then
				return true
			end
			local ancestor = nodeToCheck.parent
			while ancestor do
				if matchFrom(ancestor, index - 1) then
					return true
				end
				ancestor = ancestor.parent
			end
			return false
		end
	end

	return matchFrom(node, #parts)
end

local function getFetchPage()
	if not FetchPage then
		FetchPage = ReplicatedStorage:FindFirstChild("FetchPage")
		if not FetchPage then
			warn("HTMLToRoblox: FetchPage is invalid. Any external functions requiring HttpService will fail.")
			return nil
		end
	end
	return FetchPage
end

local MAX_VAR_RESOLUTION_DEPTH = 16

local function findViewportSize()
	local fallbackWidth = 1920
	local fallbackHeight = 1080
	local camera = workspace and workspace.CurrentCamera
	if camera and camera.ViewportSize then
		return camera.ViewportSize.X, camera.ViewportSize.Y
	end
	return fallbackWidth, fallbackHeight
end

local function parseMediaLength(value, axisSize)
	local num, unit = tostring(value):lower():match("^([%-%d%.]+)([%a%%]*)$")
	num = tonumber(num)
	if not num then
		return nil
	end

	if unit == "" or unit == "px" then
		return num
	elseif unit == "rem" then
		return num * 16
	elseif unit == "em" then
		return num * 16
	elseif unit == "%" then
		return (axisSize or 0) * (num / 100)
	end

	return nil
end

local function evaluateMediaFeature(feature, viewportWidth, viewportHeight)
	local key, value = feature:match("^%s*([%w%-]+)%s*:%s*(.-)%s*$")
	if not key then
		local keyword = Utils.trim(feature):lower()
		return keyword == "screen" or keyword == "all"
	end

	key = key:lower()
	local axisSize
	if key:find("width", 1, true) then
		axisSize = viewportWidth
	elseif key:find("height", 1, true) then
		axisSize = viewportHeight
	else
		return false
	end

	local expected = parseMediaLength(value, axisSize)
	if not expected then
		return false
	end

	if key:match("^max%-") then
		return axisSize <= expected + 0.001
	elseif key:match("^min%-") then
		return axisSize >= expected - 0.001
	elseif key == "width" or key == "height" then
		return math.abs(axisSize - expected) <= 0.001
	end

	return false
end

local function evaluateSingleMediaClause(clause, viewportWidth, viewportHeight)
	local q = Utils.trim((clause or ""):lower())
	if q == "" then
		return false
	end

	local invert = false
	if q:match("^not%s+") then
		invert = true
		q = Utils.trim(q:gsub("^not%s+", "", 1))
	end
	q = Utils.trim(q:gsub("^only%s+", "", 1))

	local beforeParen = q:match("^(.-)%(")
	if beforeParen then
		local typeToken = Utils.trim(beforeParen:gsub("%band%s*", ""))
		if typeToken ~= "" and typeToken ~= "screen" and typeToken ~= "all" then
			return invert and true or false
		end
	else
		if q == "screen" or q == "all" then
			return invert and false or true
		end
	end

	local ok = true
	local foundFeature = false
	for feature in q:gmatch("%b()") do
		foundFeature = true
		local inner = feature:sub(2, -2)
		if not evaluateMediaFeature(inner, viewportWidth, viewportHeight) then
			ok = false
			break
		end
	end

	if not foundFeature then
		ok = false
	end

	if invert then
		ok = not ok
	end

	return ok
end

local function evaluateMediaQuery(query)
	local viewportWidth, viewportHeight = findViewportSize()
	local clauses = splitTopLevelByComma(query)
	if #clauses == 0 then
		return false
	end

	for _, clause in ipairs(clauses) do
		if evaluateSingleMediaClause(clause, viewportWidth, viewportHeight) then
			return true
		end
	end

	return false
end

local function parseDeclarationBlock(blockText)
	local properties = {}
	local variables = {}
	if not blockText or blockText == "" then
		return properties, variables
	end

	local i = 1
	local len = #blockText
	while i <= len do
		while i <= len and blockText:sub(i, i):match("[%s;]") do
			i += 1
		end
		if i > len then
			break
		end

		local propStart = i
		local quote = nil
		local escape = false
		local depthParen = 0
		local colonIndex = nil
		while i <= len do
			local ch = blockText:sub(i, i)
			if quote then
				if escape then
					escape = false
				elseif ch == "\\" then
					escape = true
				elseif ch == quote then
					quote = nil
				end
			else
				if ch == "'" or ch == "\"" then
					quote = ch
				elseif ch == "(" then
					depthParen += 1
				elseif ch == ")" then
					depthParen = math.max(0, depthParen - 1)
				elseif ch == ":" and depthParen == 0 then
					colonIndex = i
					break
				elseif ch == "}" and depthParen == 0 then
					break
				end
			end
			i += 1
		end

		if not colonIndex then
			break
		end

		local property = Utils.trim(blockText:sub(propStart, colonIndex - 1)):lower()
		i = colonIndex + 1

		local valueStart = i
		quote = nil
		escape = false
		depthParen = 0
		local endIndex = len + 1
		while i <= len do
			local ch = blockText:sub(i, i)
			if quote then
				if escape then
					escape = false
				elseif ch == "\\" then
					escape = true
				elseif ch == quote then
					quote = nil
				end
			else
				if ch == "'" or ch == "\"" then
					quote = ch
				elseif ch == "(" then
					depthParen += 1
				elseif ch == ")" then
					depthParen = math.max(0, depthParen - 1)
				elseif (ch == ";" or ch == "}") and depthParen == 0 then
					endIndex = i
					break
				end
			end
			i += 1
		end

		local value = Utils.trim(blockText:sub(valueStart, endIndex - 1))
		if property ~= "" and value ~= "" then
			if property:match("^%-%-") then
				variables[property] = value
			else
				properties[property] = value
			end
		end

		if endIndex <= len and blockText:sub(endIndex, endIndex) == ";" then
			i = endIndex + 1
		else
			i = endIndex
		end
	end

	return properties, variables
end

local function copyStringTable(source)
	local copy = {}
	for key, value in pairs(source or {}) do
		copy[key] = value
	end
	return copy
end

local function stripCssComments(cssText)
	return tostring(cssText or ""):gsub("/%*.-%*/", "")
end

local function resolveCssVariable(value, cssVariables, selectors, inheritedStyles, depth)
	if not value then
		return value
	end

	local text = tostring(value)
	if not text:find("var(", 1, true) then
		return text
	end

	depth = depth or 0
	if depth > MAX_VAR_RESOLUTION_DEPTH then
		return text
	end

	local function lookupVariable(name)
		if inheritedStyles and inheritedStyles[name] ~= nil then
			return inheritedStyles[name]
		end

		for i = #(selectors or {}), 1, -1 do
			local selector = selectors[i]
			if cssVariables and cssVariables[selector] and cssVariables[selector][name] ~= nil then
				return cssVariables[selector][name]
			end
		end
		return nil
	end

	local function splitVarArguments(expr)
		local quote = nil
		local escape = false
		local depthParen = 0
		for i = 1, #expr do
			local ch = expr:sub(i, i)
			if quote then
				if escape then
					escape = false
				elseif ch == "\\" then
					escape = true
				elseif ch == quote then
					quote = nil
				end
			else
				if ch == "'" or ch == "\"" then
					quote = ch
				elseif ch == "(" then
					depthParen += 1
				elseif ch == ")" then
					depthParen = math.max(0, depthParen - 1)
				elseif ch == "," and depthParen == 0 then
					return Utils.trim(expr:sub(1, i - 1)), Utils.trim(expr:sub(i + 1))
				end
			end
		end
		return Utils.trim(expr), nil
	end

	local out = {}
	local cursor = 1
	local replacedAny = false

	while cursor <= #text do
		local startIndex = text:find("var(", cursor, true)
		if not startIndex then
			table.insert(out, text:sub(cursor))
			break
		end

		if startIndex > cursor then
			table.insert(out, text:sub(cursor, startIndex - 1))
		end

		local openParen = startIndex + 3
		local closeParen = findMatchingDelimiter(text, openParen, "(", ")")
		if not closeParen then
			table.insert(out, text:sub(startIndex))
			break
		end

		local expression = text:sub(openParen + 1, closeParen - 1)
		local name, fallback = splitVarArguments(expression)
		local replacement
		if name and name:match("^%-%-[%w%-]+$") then
			replacement = lookupVariable(name)
			if replacement == nil and fallback and fallback ~= "" then
				replacement = resolveCssVariable(fallback, cssVariables, selectors, inheritedStyles, depth + 1)
			end
			if replacement ~= nil and type(replacement) == "string" and replacement:find("var(", 1, true) then
				replacement = resolveCssVariable(replacement, cssVariables, selectors, inheritedStyles, depth + 1)
			end
		end

		if replacement == nil then
			table.insert(out, text:sub(startIndex, closeParen))
		else
			replacedAny = true
			table.insert(out, tostring(replacement))
		end

		cursor = closeParen + 1
	end

	local merged = table.concat(out)
	if replacedAny and merged:find("var(", 1, true) then
		return resolveCssVariable(merged, cssVariables, selectors, inheritedStyles, depth + 1)
	end

	return merged
end

local function parseCssRules(cssText)
	local cssTable = {}
	local cssVariables = {}
	local orderedRules = {}
	if not cssText or cssText == "" then
		return cssTable, cssVariables
	end

	cssText = stripCssComments(cssText)
	local len = #cssText
	local index = 1

	local function appendRule(selector, props, vars)
		if not selector or selector == "" then
			return
		end

		local propertiesCopy = copyStringTable(props)
		local varsCopy = copyStringTable(vars)
		cssTable[selector] = propertiesCopy
		cssVariables[selector] = varsCopy
		table.insert(orderedRules, {
			selector = selector,
			props = propertiesCopy,
			vars = varsCopy,
			specificity = calculateSpecificity(selector),
			order = #orderedRules + 1,
		})
	end

	local function mergeParsedRules(parsedCss, parsedVars)
		for selector, props in pairs(parsedCss or {}) do
			if selector == "__orderedRules" or selector == "__keyframes" then
				continue
			end
			if type(props) == "table" then
				cssTable[selector] = cssTable[selector] or {}
				for key, value in pairs(props) do
					cssTable[selector][key] = value
				end
			end
		end

		for selector, vars in pairs(parsedVars or {}) do
			if type(vars) == "table" then
				cssVariables[selector] = cssVariables[selector] or {}
				for key, value in pairs(vars) do
					cssVariables[selector][key] = value
				end
			end
		end

		for _, rule in ipairs((parsedCss and parsedCss.__orderedRules) or {}) do
			appendRule(rule.selector, rule.props, rule.vars)
		end

		if parsedCss and parsedCss.__keyframes then
			cssTable.__keyframes = cssTable.__keyframes or {}
			for name, frames in pairs(parsedCss.__keyframes) do
				cssTable.__keyframes[name] = frames
			end
		end
	end

	local function findNextTopLevel(text, startPos, targetChar)
		local quote = nil
		local escape = false
		local depthParen = 0
		local depthBracket = 0
		for i = startPos, #text do
			local ch = text:sub(i, i)
			if quote then
				if escape then
					escape = false
				elseif ch == "\\" then
					escape = true
				elseif ch == quote then
					quote = nil
				end
			else
				if ch == "'" or ch == "\"" then
					quote = ch
				elseif ch == "(" then
					depthParen += 1
				elseif ch == ")" then
					depthParen = math.max(0, depthParen - 1)
				elseif ch == "[" then
					depthBracket += 1
				elseif ch == "]" then
					depthBracket = math.max(0, depthBracket - 1)
				elseif ch == targetChar and depthParen == 0 and depthBracket == 0 then
					return i
				end
			end
		end
		return nil
	end

	while index <= len do
		local wsStart, wsEnd = cssText:find("^%s+", index)
		if wsStart then
			index = wsEnd + 1
		end
		if index > len then
			break
		end

		local current = cssText:sub(index, index)
		if current == "@" then
			local nameStart = index + 1
			local atName, atIndex = readIdentifier(cssText, nameStart)
			atName = (atName or ""):lower()
			index = atIndex

			while index <= len and cssText:sub(index, index):match("%s") do
				index += 1
			end

			local openBrace = findNextTopLevel(cssText, index, "{")
			local semicolon = findNextTopLevel(cssText, index, ";")
			if not openBrace and not semicolon then
				break
			end

			if semicolon and (not openBrace or semicolon < openBrace) then
				index = semicolon + 1
				continue
			end

			local closeBrace = findMatchingDelimiter(cssText, openBrace, "{", "}")
			if not closeBrace then
				break
			end

			local prelude = Utils.trim(cssText:sub(index, openBrace - 1))
			local blockContent = cssText:sub(openBrace + 1, closeBrace - 1)

			if atName == "media" then
				if evaluateMediaQuery(prelude) then
					local mediaCss, mediaVars = parseCssRules(blockContent)
					mergeParsedRules(mediaCss, mediaVars)
				end
			elseif atName == "keyframes" or atName == "-webkit-keyframes" then
				cssTable.__keyframes = cssTable.__keyframes or {}
				cssTable.__keyframes[prelude] = blockContent
			end

			index = closeBrace + 1
		else
			local openBrace = findNextTopLevel(cssText, index, "{")
			if not openBrace then
				break
			end

			local closeBrace = findMatchingDelimiter(cssText, openBrace, "{", "}")
			if not closeBrace then
				break
			end

			local selectorText = Utils.trim(cssText:sub(index, openBrace - 1))
			local declarations = cssText:sub(openBrace + 1, closeBrace - 1)
			local props, vars = parseDeclarationBlock(declarations)
			for _, individualSelector in ipairs(splitTopLevelByComma(selectorText)) do
				appendRule(individualSelector, props, vars)
			end

			index = closeBrace + 1
		end
	end

	cssTable.__orderedRules = orderedRules
	return cssTable, cssVariables
end

local function extractCssFromHtml(htmlNode)
	local extractedCss = {}
	local extractedVariables = {}

	local function fetchAndMergeCss(cssText)
		if not cssText or cssText == "" then return end
		cssText = cssText:gsub("/%*.-%*/", "")
		local parsed, parsedVars = parseCssRules(cssText)

		for selector, props in pairs(parsed) do
			if selector:match("^__") or type(props) ~= "table" then
				continue
			end
			extractedCss[selector] = extractedCss[selector] or {}
			for k, v in pairs(props) do
				extractedCss[selector][k] = v
			end
		end

		for selector, vars in pairs(parsedVars) do
			if selector:match("^__") or type(vars) ~= "table" then
				continue
			end
			extractedVariables[selector] = extractedVariables[selector] or {}
			for k, v in pairs(vars) do
				extractedVariables[selector][k] = v
			end
		end

		if parsed.__orderedRules then
			extractedCss.__orderedRules = extractedCss.__orderedRules or {}
			for _, rule in ipairs(parsed.__orderedRules) do
				table.insert(extractedCss.__orderedRules, rule)
			end
		end
	end

	local function walk(node)
		if type(node) ~= "table" or not node.children then return end

		local tag = node.tag and node.tag:lower()
		if tag == "style" then
			local cssText = ""
			for _, child in ipairs(node.children) do
				if type(child) == "string" then
					cssText = cssText .. child
				end
			end

			fetchAndMergeCss(cssText)

		elseif tag == "link" and node.attributes and node.attributes.rel and
			node.attributes.rel:lower() == "stylesheet" and node.attributes.href then
			local href = node.attributes.href

			if href:sub(1, 2) == "//" then
				href = "https:" .. href
			end

			local fetchPage = getFetchPage()
			if fetchPage then
				local ok, body = pcall(function()
					return fetchPage:InvokeServer(href)
				end)
				if ok and body then
					print("HTMLToRoblox: Fetched external CSS from " .. href)
					fetchAndMergeCss(body)
				else
					warn(("HTMLToRoblox: Failed to fetch external CSS %q: %s"):format(href, tostring(body)))
				end
			else
				warn(("HTMLToRoblox: Cannot fetch external CSS %q - FetchPage RemoteFunction not available"):format(href))
			end
		end

		for _, child in ipairs(node.children) do
			walk(child)
		end
	end

	walk(htmlNode)
	return extractedCss, extractedVariables
end

local function parseStyleString(styleString)
	local styles = {}
	local variables = {}
	if not styleString then return styles, variables end
	for key, value in styleString:gmatch("([%w%-]+)%s*:%s*([^;]+);?") do
		key = key:lower()
		value = Utils.trim(value)
		if key:match("^%-%-") then
			variables[key] = value
		else
			styles[key] = value
		end
	end
	return styles, variables
end

Css.parseCssValue = parseCssValue
Css.parsePx = parsePx
Css.parseDimension = parseDimension
Css.parseTransition = parseTransition
Css.warnUnsupportedCssProperty = warnUnsupportedCssProperty
Css.parseColorAndAlpha = parseColorAndAlpha
Css.matchesSelector = matchesSelector
Css.calculateSpecificity = calculateSpecificity
Css.resolveCssVariable = resolveCssVariable
Css.parseCssRules = parseCssRules
Css.extractCssFromHtml = extractCssFromHtml
Css.parseStyleString = parseStyleString

return Css
