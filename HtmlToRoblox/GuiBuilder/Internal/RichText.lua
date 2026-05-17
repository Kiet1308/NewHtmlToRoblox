local Constants = require("./Constants")
local ComponentRegistry = require("../ComponentRegistry")

local RichText = {}

local function escapeText(text, isRichTextContent)
	if not text then return "" end
	text = tostring(text)

	text = text:gsub("&ldquo;", "\"")
	text = text:gsub("&rdquo;", "\"")

	text = text:gsub("&", "&amp;")

	if not isRichTextContent then
		text = text:gsub("<", "&lt;")
		text = text:gsub(">", "&gt;")
	end

	text = text:gsub("\"", "'")
	text = text:gsub("'", "'")
	return text
end

local function Color3ToRichTextFormat(color)
	local r = math.floor(color.R * 255)
	local g = math.floor(color.G * 255)
	local b = math.floor(color.B * 255)
	return string.format("rgb(%d,%d,%d)", r, g, b)
end

local function extractVarFallback(value)
	local text = tostring(value or "")
	local inner = text:match("^%s*var%s*%((.*)%)%s*$")
	if not inner then
		return nil
	end

	local depth = 0
	for i = 1, #inner do
		local ch = inner:sub(i, i)
		if ch == "(" then
			depth += 1
		elseif ch == ")" then
			depth = math.max(0, depth - 1)
		elseif ch == "," and depth == 0 then
			local fallback = inner:sub(i + 1):match("^%s*(.-)%s*$")
			if fallback and fallback ~= "" then
				return fallback
			end
			return nil
		end
	end

	return nil
end

local function applyRichTextStyles(content, styleString)
	if not styleString or styleString == "" or typeof(styleString) == "boolean" then
		return content
	end

	local styledContent = content

	for rule in styleString:gmatch("[^;]+") do
		local property, value = rule:match("^%s*([^:]+):%s*(.-)%s*$")
		if property and value then
			property = property:lower():gsub("[-_]", "")
			value = value:lower()

			if property == "fontweight" and (value == "bold" or (tonumber(value) and tonumber(value) >= 600)) then
				styledContent = string.format("<b>%s</b>", styledContent)
			end

			if property == "fontstyle" and value == "italic" then
				styledContent = string.format("<i>%s</i>", styledContent)
			end

			if property == "textdecoration" then
				if value:find("underline") then
					styledContent = string.format("<u>%s</u>", styledContent)
				end
				if value:find("line-through") then
					styledContent = string.format("<s>%s</s>", styledContent)
				end
			end

			if property == "color" then
				local colorInput = value
				if colorInput:find("var(", 1, true) then
					colorInput = extractVarFallback(colorInput)
				end

				local colorValue = colorInput and ComponentRegistry.parseColor(colorInput) or nil
				if colorValue then
					local rgbColor = Color3ToRichTextFormat(colorValue)
					styledContent = string.format('<font color="%s">%s</font>', rgbColor, styledContent)
				else
					if colorInput and (colorInput:match("^rgb%s*%(") or colorInput:match("^#")) then
						styledContent = string.format('<font color="%s">%s</font>', colorInput, styledContent)
					end
				end
			end

			if property == "fontsize" then
				local sizeValue = ComponentRegistry.parseSize(value)
				if sizeValue then
					styledContent = string.format('<font size="%d">%s</font>', sizeValue, styledContent)
				end
			end
		end
	end

	return styledContent
end

local function reconstructHtml(node)
	if not node then return "" end

	if type(node) == "string" then
		return escapeText(node, true)
	end

	if not node.tag then
		local parts = {}
		for _, child in ipairs(node.children or {}) do
			table.insert(parts, reconstructHtml(child))
		end
		return table.concat(parts)
	end

	local tag = node.tag:lower()
	local innerContent = ""
	local parts = {}
	for _, child in ipairs(node.children or {}) do
		table.insert(parts, reconstructHtml(child))
	end
	innerContent = table.concat(parts)

	if node.attributes and node.attributes.style then
		innerContent = applyRichTextStyles(innerContent, node.attributes.style)
	end

	if tag == "b" or tag == "strong" then
		return string.format("<b>%s</b>", innerContent)
	elseif tag == "i" or tag == "em" then
		return string.format("<i>%s</i>", innerContent)
	elseif tag == "u" then
		return string.format("<u>%s</u>", innerContent)
	elseif tag == "s" or tag == "strike" then
		return string.format("<s>%s</s>", innerContent)
	elseif tag == "br" then
		return "\n"
	elseif tag == "font" then
		local attrs = node.attributes
		local fontTag = "<font"
		if attrs.color then
			local colorInput = attrs.color
			if tostring(colorInput):find("var(", 1, true) then
				colorInput = extractVarFallback(colorInput)
			end
			local color3 = colorInput and ComponentRegistry.parseColor(colorInput) or nil
			if color3 then
				local rgbString = Color3ToRichTextFormat(color3)
				fontTag = fontTag .. string.format(' color="%s"', rgbString)
			elseif colorInput and (colorInput:match("^#") or colorInput:match("rgb")) then
				fontTag = fontTag .. string.format(' color="%s"', colorInput)
			end
		end
		if attrs.size then
			local pixelSize = Constants.FONT_SIZE_MAP[tostring(attrs.size)]
			if pixelSize then
				fontTag = fontTag .. string.format(' size="%d"', pixelSize)
			end
		end
		if attrs.face then fontTag = fontTag .. string.format(' face="%s"', attrs.face) end
		fontTag = fontTag .. ">"
		return string.format('%s%s</font>', fontTag, innerContent)
	elseif tag == "sup" then
		return string.format('<font size="12">%s</font>', innerContent)
	elseif tag == "code" then
		return string.format('<font face="RobotoMono" color="rgb(200,50,50)">%s</font>', innerContent)
	elseif tag == "span" then
		return innerContent
	elseif tag == "img" or tag == "table" or tag == "tr" or tag == "tbody" or tag == "thead" or tag == "tfoot" then
		return ""
	else
		return innerContent
	end
end

local function containsClickableElements(node)
	if not node or not node.children then return false end

	for _, child in ipairs(node.children) do
		if type(child) == "table" then
			if child.tag == "a" or child.tag == "button" then
				return true
			end
			if containsClickableElements(child) then
				return true
			end
		end
	end

	return false
end

local function containsStyledInlineElements(node)
	if not node or not node.children then
		return false
	end

	for _, child in ipairs(node.children) do
		if type(child) == "table" then
			local attrs = child.attributes
			if attrs and (attrs.class or attrs.style) then
				return true
			end
			if containsStyledInlineElements(child) then
				return true
			end
		end
	end

	return false
end

local function getTextFromNode(node)
	if not node then return "" end

	if type(node) == "string" then
		return node
	end

	if not node.children then return "" end

	local parts = {}
	for _, child in ipairs(node.children) do
		table.insert(parts, getTextFromNode(child))
	end
	return table.concat(parts, " ")
end

RichText.escapeText = escapeText
RichText.applyRichTextStyles = applyRichTextStyles
RichText.reconstructHtml = reconstructHtml
RichText.containsClickableElements = containsClickableElements
RichText.containsStyledInlineElements = containsStyledInlineElements
RichText.getTextFromNode = getTextFromNode

return RichText
