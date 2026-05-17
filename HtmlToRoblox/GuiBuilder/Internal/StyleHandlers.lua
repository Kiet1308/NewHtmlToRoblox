local HttpService = game:GetService("HttpService")

local Constants = require("./Constants")
local Utils = require("./Utils")
local Css = require("./Css")
local Layout = require("./Layout")
local State = require("./State")
local ComponentRegistry = require("../ComponentRegistry")
local TextService = game:GetService("TextService")

local fontMapping = Constants.fontMapping
local fontFaceMapping = Constants.fontFaceMapping
local parseCssValue = Css.parseCssValue
local parsePx = Css.parsePx
local parseDimension = Css.parseDimension
local parseTransition = Css.parseTransition
local warnUnsupportedCssProperty = Css.warnUnsupportedCssProperty
local parseColorAndAlpha = Css.parseColorAndAlpha
local registerConnection = State.registerConnection
local unregisterConnection = State.unregisterConnection
local TEXT_SHADOW_STATE = State.TEXT_SHADOW_STATE
local BOX_SHADOW_STATE = State.BOX_SHADOW_STATE
local LETTER_SPACING_STATE = State.LETTER_SPACING_STATE
local DASHED_BORDER_STATE = State.DASHED_BORDER_STATE
local GRADIENT_TEXT_OVERLAY_STATE = setmetatable({}, { __mode = "k" })

local trim = Utils.trim
local splitTopLevel = Utils.splitTopLevel
local splitTopLevelWhitespace = Utils.splitTopLevelWhitespace

local setupGridLayout = Layout.setupGridLayout
local setupFlexLayout = Layout.setupFlexLayout
local queueFlexLayout = Layout.queueFlexLayout

local function stripAutomaticSizeAxis(gui, axis)
	local auto = gui.AutomaticSize
	if axis == "x" then
		if auto == Enum.AutomaticSize.X then
			gui.AutomaticSize = Enum.AutomaticSize.None
		elseif auto == Enum.AutomaticSize.XY then
			gui.AutomaticSize = Enum.AutomaticSize.Y
		end
	else
		if auto == Enum.AutomaticSize.Y then
			gui.AutomaticSize = Enum.AutomaticSize.None
		elseif auto == Enum.AutomaticSize.XY then
			gui.AutomaticSize = Enum.AutomaticSize.X
		end
	end
end

local function canApplyStyle(gui, property, isImportant)
	local importantProps = State.IMPORTANT_PROPERTIES[gui]
	if not importantProps then
		return true
	end

	if importantProps[property] then
		return isImportant
	end

	return not isImportant or true
end

local function setImportantProperty(gui, property, isImportant)
	if isImportant then
		if not State.IMPORTANT_PROPERTIES[gui] then
			State.IMPORTANT_PROPERTIES[gui] = {}
		end
		State.IMPORTANT_PROPERTIES[gui][property] = true
	end
end

local function getBoxMetrics(gui)
	local padding = gui:FindFirstChildOfClass("UIPadding")
	local paddingX = 0
	local paddingY = 0
	if padding then
		paddingX = padding.PaddingLeft.Offset + padding.PaddingRight.Offset
		paddingY = padding.PaddingTop.Offset + padding.PaddingBottom.Offset
	end

	local stroke = gui:FindFirstChildOfClass("UIStroke")
	local border = stroke and stroke.Thickness or 0

	local borderX = border * 2
	local borderY = border * 2

	return paddingX, paddingY, borderX, borderY
end

local function getParentContentExclusion(gui)
	local parent = gui and gui.Parent
	if not (parent and parent:IsA("GuiObject")) then
		return 0, 0
	end

	local paddingX, paddingY, borderX, borderY = getBoxMetrics(parent)
	return paddingX + borderX, paddingY + borderY
end

local function applyCssSizing(gui)
	local widthScale = gui:GetAttribute("CssWidthScale")
	local widthOffset = gui:GetAttribute("CssWidthOffset")
	local autoWidth = gui:GetAttribute("CssAutoWidth")
	local heightScale = gui:GetAttribute("CssHeightScale")
	local heightOffset = gui:GetAttribute("CssHeightOffset")
	local minW = gui:GetAttribute("CssMinWidth")
	local maxW = gui:GetAttribute("CssMaxWidth")
	local minH = gui:GetAttribute("CssMinHeight")
	local maxH = gui:GetAttribute("CssMaxHeight")
	local hasMinMax = minW ~= nil or maxW ~= nil or minH ~= nil or maxH ~= nil

	if widthScale == nil and widthOffset == nil and heightScale == nil and heightOffset == nil and not hasMinMax then
		return
	end

	local boxSizing = tostring(gui:GetAttribute("BoxSizing") or "content-box")
	local extraX = 0
	local extraY = 0
	if boxSizing ~= "border-box" then
		local paddingX, paddingY, borderX, borderY = getBoxMetrics(gui)
		extraX = paddingX + borderX
		extraY = paddingY + borderY
	end
	local parentExclusionX, parentExclusionY = 0, 0
	if (widthScale and widthScale ~= 0) or (heightScale and heightScale ~= 0) then
		parentExclusionX, parentExclusionY = getParentContentExclusion(gui)
	end

	local size = gui.Size
	if widthScale ~= nil or widthOffset ~= nil then
		local scale = widthScale or 0
		local offset = widthOffset or 0
		if scale ~= 0 and parentExclusionX ~= 0 then
			offset -= (scale * parentExclusionX)
		end
		local widthExtra = autoWidth and 0 or extraX
		size = UDim2.new(scale, offset + widthExtra, size.Y.Scale, size.Y.Offset)
	end
	if heightScale ~= nil or heightOffset ~= nil then
		local scale = heightScale or 0
		local offset = heightOffset or 0
		if scale ~= 0 and parentExclusionY ~= 0 then
			offset -= (scale * parentExclusionY)
		end
		size = UDim2.new(size.X.Scale, size.X.Offset, scale, offset + extraY)
	end

	gui.Size = size

	local sizeConstraint = gui:FindFirstChildOfClass("UISizeConstraint")
	if sizeConstraint then
		local boxExtraX = boxSizing ~= "border-box" and extraX or 0
		local boxExtraY = boxSizing ~= "border-box" and extraY or 0
		if minW ~= nil then
			sizeConstraint.MinSize = Vector2.new(minW + boxExtraX, sizeConstraint.MinSize.Y)
		end
		if maxW ~= nil then
			sizeConstraint.MaxSize = Vector2.new(maxW + boxExtraX, sizeConstraint.MaxSize.Y)
		end
		if minH ~= nil then
			sizeConstraint.MinSize = Vector2.new(sizeConstraint.MinSize.X, minH + boxExtraY)
		end
		if maxH ~= nil then
			sizeConstraint.MaxSize = Vector2.new(sizeConstraint.MaxSize.X, maxH + boxExtraY)
		end
	end
end

local function queueFlexLayoutSelfAndParent(gui)
	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if (display == "flex" or display == "inline-flex") and queueFlexLayout then
		queueFlexLayout(gui)
	end

	local parent = gui.Parent
	if parent and parent:IsA("GuiObject") then
		local parentDisplay = tostring(parent:GetAttribute("ComputedDisplay") or ""):lower()
		if (parentDisplay == "flex" or parentDisplay == "inline-flex") and queueFlexLayout then
			queueFlexLayout(parent)
		end
	end
end

local function shouldDeferMarginToWrapper(parent)
	if not parent or not parent:IsA("GuiObject") then
		return false
	end
	local display = tostring(parent:GetAttribute("ComputedDisplay") or ""):lower()
	if display == "flex" or display == "inline-flex" or display == "grid" or display == "inline-grid" then
		return false
	end
	return parent:FindFirstChildOfClass("UIListLayout") ~= nil
end

local function setMarginAttributes(gui, top, right, bottom, left)
	if top ~= nil then
		gui:SetAttribute("CssMarginTop", top)
	end
	if right ~= nil then
		gui:SetAttribute("CssMarginRight", right)
	end
	if bottom ~= nil then
		gui:SetAttribute("CssMarginBottom", bottom)
	end
	if left ~= nil then
		gui:SetAttribute("CssMarginLeft", left)
	end
end

local function isBodyGui(gui)
	return gui
		and (gui:GetAttribute("HtmlTag") == "body" or gui.Name == "BodyFrame")
end

local function findScreenGui(gui)
	local current = gui
	while current and not current:IsA("ScreenGui") do
		current = current.Parent
	end
	return current
end

local function clearDashedBorder(gui)
	local state = DASHED_BORDER_STATE[gui]
	if not state then
		return
	end
	if state.connections then
		for _, connection in ipairs(state.connections) do
			connection:Disconnect()
			unregisterConnection(gui, connection)
		end
	end
	if state.layer and state.layer.Parent then
		state.layer:Destroy()
	end
	local overlayHost = state.overlayHost
	if overlayHost and overlayHost.Parent and #overlayHost:GetChildren() == 0 then
		overlayHost:Destroy()
	end
	DASHED_BORDER_STATE[gui] = nil
end

local function trackDashedConnection(gui, state, connection)
	registerConnection(gui, connection)
	state.connections = state.connections or {}
	table.insert(state.connections, connection)
end

local function getDashMetrics(thickness, style)
	local base = math.max(1, thickness)
	if style == "dotted" then
		return base, base
	end
	return base * 3, base * 2
end

local function getRawPaddingOffsets(gui)
	local padding = gui:FindFirstChildOfClass("UIPadding")
	if not padding then
		return 0, 0, 0, 0
	end
	return padding.PaddingLeft.Offset, padding.PaddingRight.Offset, padding.PaddingTop.Offset, padding.PaddingBottom.Offset
end

local function ensureDashLayer(gui, state)
	local layer = state.layer
	if layer and layer.Parent then
		return layer
	end

	local overlayHost = state.overlayHost
	if not (overlayHost and overlayHost.Parent == gui) then
		overlayHost = gui:FindFirstChild("HtmlOverlayLayer")
		if not overlayHost then
			overlayHost = Instance.new("Folder")
			overlayHost.Name = "HtmlOverlayLayer"
			overlayHost.Parent = gui
		end
		state.overlayHost = overlayHost
	end

	layer = Instance.new("Frame")
	layer.Name = "HtmlDashedBorderLayer"
	layer.BackgroundTransparency = 1
	layer.BorderSizePixel = 0
	layer.Size = UDim2.new(1, 0, 1, 0)
	layer.Position = UDim2.new(0, 0, 0, 0)
	layer.Active = false
	layer.Selectable = false
	layer.ClipsDescendants = true
	layer.ZIndex = gui.ZIndex
	layer.Parent = overlayHost

	state.layer = layer
	return layer
end

local function syncDashCorner(gui, layer)
	if not layer then
		return
	end
	local corner = gui:FindFirstChildOfClass("UICorner")
	local layerCorner = layer:FindFirstChildOfClass("UICorner")
	if corner then
		if not layerCorner then
			layerCorner = Instance.new("UICorner")
			layerCorner.Parent = layer
		end
		layerCorner.CornerRadius = corner.CornerRadius
	elseif layerCorner then
		layerCorner:Destroy()
	end
end

local function buildDashSide(layer, name, size, position, isHorizontal, gap)
	local side = layer:FindFirstChild(name)
	if not side then
		side = Instance.new("Frame")
		side.Name = name
		side.BackgroundTransparency = 1
		side.BorderSizePixel = 0
		side.ClipsDescendants = true
		side.Parent = layer
	end
	side.Size = size
	side.Position = position
	side.AnchorPoint = Vector2.new(0, 0)
	side.ZIndex = layer.ZIndex

	local layout = side:FindFirstChildOfClass("UIListLayout")
	if not layout then
		layout = Instance.new("UIListLayout")
		layout.Parent = side
	end
	layout.FillDirection = isHorizontal and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Top

	return side
end

local function syncDashSegments(side, isHorizontal, thickness, color, transparency, dashLength, dashGap, isDotted)
	if not side then
		return
	end

	local children = side:GetChildren()
	local segments = {}
	for _, child in ipairs(children) do
		if child:IsA("Frame") and child.Name == "DashSegment" then
			table.insert(segments, child)
		end
	end

	local length = isHorizontal and side.AbsoluteSize.X or side.AbsoluteSize.Y
	if length <= 0 then
		length = isHorizontal and side.Size.X.Offset or side.Size.Y.Offset
	end
	local step = dashLength + dashGap
	local count = math.max(1, math.floor((length + dashGap) / step))

	for i = 1, count do
		local segment = segments[i]
		if not segment then
			segment = Instance.new("Frame")
			segment.Name = "DashSegment"
			segment.BorderSizePixel = 0
			segment.Parent = side
		end
		segment.LayoutOrder = i
		segment.BackgroundColor3 = color
		segment.BackgroundTransparency = transparency
		segment.ZIndex = side.ZIndex
		if isHorizontal then
			segment.Size = UDim2.new(0, dashLength, 1, 0)
		else
			segment.Size = UDim2.new(1, 0, 0, dashLength)
		end

		local corner = segment:FindFirstChildOfClass("UICorner")
		if isDotted then
			if not corner then
				corner = Instance.new("UICorner")
				corner.Parent = segment
			end
			corner.CornerRadius = UDim.new(1, 0)
		elseif corner then
			corner:Destroy()
		end
	end

	for i = #segments, count + 1, -1 do
		segments[i]:Destroy()
	end
end

local function shouldUseSolidCircleFallback(gui)
	local corner = gui:FindFirstChildOfClass("UICorner")
	if not corner then
		return false
	end

	local radius = corner.CornerRadius
	if radius.Scale >= 0.45 then
		return true
	end

	local minSize = math.min(gui.AbsoluteSize.X, gui.AbsoluteSize.Y)
	if minSize > 0 and radius.Offset >= (minSize * 0.45) then
		return true
	end

	return false
end

local function applyDashedBorder(gui, style)
	if style ~= "dashed" and style ~= "dotted" then
		clearDashedBorder(gui)
		return
	end

	local stroke = gui:FindFirstChildOfClass("UIStroke")
	if not stroke or stroke.Thickness <= 0 then
		clearDashedBorder(gui)
		return
	end

	if shouldUseSolidCircleFallback(gui) then
		clearDashedBorder(gui)
		stroke.Enabled = true
		return
	end

	local state = DASHED_BORDER_STATE[gui]
	if not state then
		state = { connections = {} }
		DASHED_BORDER_STATE[gui] = state
	end

	state.style = style
	state.thickness = stroke.Thickness
	state.color = stroke.Color
	state.transparency = stroke.Transparency

	ensureDashLayer(gui, state)

	local function rebuild()
		local current = DASHED_BORDER_STATE[gui]
		if not current or not current.layer or not current.layer.Parent then
			return
		end
		local layer = current.layer

		local thickness = current.thickness or 0
		if thickness <= 0 then
			return
		end

		local dashLength, dashGap = getDashMetrics(thickness, current.style)
		layer.ZIndex = gui.ZIndex
		layer.Visible = gui.Visible

		local padLeft, padRight, padTop, padBottom = getRawPaddingOffsets(gui)
		if padLeft ~= 0 or padRight ~= 0 or padTop ~= 0 or padBottom ~= 0 then
			layer.Position = UDim2.new(0, -padLeft, 0, -padTop)
			layer.Size = UDim2.new(1, padLeft + padRight, 1, padTop + padBottom)
		else
			layer.Position = UDim2.new(0, 0, 0, 0)
			layer.Size = UDim2.new(1, 0, 1, 0)
		end

		syncDashCorner(gui, layer)

		local top = buildDashSide(layer, "DashTop", UDim2.new(1, 0, 0, thickness), UDim2.new(0, 0, 0, 0), true, dashGap)
		local bottom = buildDashSide(layer, "DashBottom", UDim2.new(1, 0, 0, thickness), UDim2.new(0, 0, 1, -thickness), true, dashGap)
		local left = buildDashSide(layer, "DashLeft", UDim2.new(0, thickness, 1, 0), UDim2.new(0, 0, 0, 0), false, dashGap)
		local right = buildDashSide(layer, "DashRight", UDim2.new(0, thickness, 1, 0), UDim2.new(1, -thickness, 0, 0), false, dashGap)

		local isDotted = current.style == "dotted"
		syncDashSegments(top, true, thickness, current.color, current.transparency, dashLength, dashGap, isDotted)
		syncDashSegments(bottom, true, thickness, current.color, current.transparency, dashLength, dashGap, isDotted)
		syncDashSegments(left, false, thickness, current.color, current.transparency, dashLength, dashGap, isDotted)
		syncDashSegments(right, false, thickness, current.color, current.transparency, dashLength, dashGap, isDotted)
	end

	if not state.bound then
		state.bound = true
		trackDashedConnection(gui, state, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rebuild))
		trackDashedConnection(gui, state, gui:GetPropertyChangedSignal("ZIndex"):Connect(rebuild))
		trackDashedConnection(gui, state, gui:GetPropertyChangedSignal("Visible"):Connect(rebuild))
		trackDashedConnection(gui, state, gui.ChildAdded:Connect(function(child)
			if child:IsA("UICorner") then
				rebuild()
			end
		end))
		trackDashedConnection(gui, state, gui.ChildRemoved:Connect(function(child)
			if child:IsA("UICorner") then
				rebuild()
			end
		end))
	end

	state.rebuild = rebuild
	rebuild()
end

local function applyBodyMargin(gui, top, right, bottom, left)
	local padding = gui:FindFirstChildOfClass("UIPadding")
	if not padding then
		padding = Instance.new("UIPadding")
		padding.Parent = gui
	end

	local function applyEdge(edgeName, attrName, newMargin)
		if newMargin == nil then
			return
		end
		local prevMargin = gui:GetAttribute(attrName) or 0
		local current = padding[edgeName]
		local baseOffset = current.Offset - prevMargin
		local nextOffset = baseOffset + newMargin
		padding[edgeName] = UDim.new(current.Scale, nextOffset)
		gui:SetAttribute(attrName, newMargin)
	end

	applyEdge("PaddingTop", "BodyMarginTop", top)
	applyEdge("PaddingRight", "BodyMarginRight", right)
	applyEdge("PaddingBottom", "BodyMarginBottom", bottom)
	applyEdge("PaddingLeft", "BodyMarginLeft", left)
end

local function ensureEdgeBorderHost(gui)
	local host = gui:FindFirstChild("HtmlEdgeBorders")
	if not host then
		host = Instance.new("Folder")
		host.Name = "HtmlEdgeBorders"
		host.Parent = gui
	end
	return host
end

local function parseBorderShorthandValue(value)
	local clean = tostring(value or ""):lower()
	if clean == "" then
		return nil
	end

	if clean == "none" or clean == "0" or clean == "0px" then
		return {
			width = 0,
			style = "none",
			color = nil,
		}
	end

	local parts = splitTopLevelWhitespace(clean)
	local width = nil
	local style = nil
	local colorTokens = {}

	for _, part in ipairs(parts) do
		local px = tonumber(part:match("^([%-%d%.]+)px$"))
		if px == nil then
			px = tonumber(part:match("^([%-%d%.]+)$"))
		end
		if px == nil then
			local em = tonumber(part:match("^([%-%d%.]+)em$"))
			if em then
				px = em * 16
			end
		end
		if px == nil then
			local rem = tonumber(part:match("^([%-%d%.]+)rem$"))
			if rem then
				px = rem * 16
			end
		end

		if px ~= nil then
			width = px
		elseif part == "solid" or part == "dashed" or part == "dotted"
			or part == "double" or part == "none" or part == "hidden" then
			style = part
		else
			table.insert(colorTokens, part)
		end
	end

	return {
		width = width ~= nil and width or 1,
		style = style or "solid",
		color = #colorTokens > 0 and table.concat(colorTokens, " ") or nil,
	}
end

local function applyEdgeBorder(gui, edgeName, thickness, color, transparency)
	local host = ensureEdgeBorderHost(gui)
	local frameName = edgeName == "top" and "BorderTop" or "BorderBottom"
	local edgeFrame = host:FindFirstChild(frameName)

	if not thickness or thickness <= 0 then
		if edgeFrame then
			edgeFrame:Destroy()
		end
		if #host:GetChildren() == 0 then
			host:Destroy()
		end
		return
	end

	if not edgeFrame then
		edgeFrame = Instance.new("Frame")
		edgeFrame.Name = frameName
		edgeFrame.BackgroundTransparency = 0
		edgeFrame.BorderSizePixel = 0
		edgeFrame.Active = false
		edgeFrame.Selectable = false
		edgeFrame.Parent = host
	end

	edgeFrame.BackgroundColor3 = color or Color3.new(0, 0, 0)
	edgeFrame.BackgroundTransparency = transparency or 0
	edgeFrame.Visible = gui.Visible
	edgeFrame.ZIndex = math.max(1, gui.ZIndex + 1)
	edgeFrame.Size = UDim2.new(1, 0, 0, thickness)

	if edgeName == "top" then
		edgeFrame.Position = UDim2.new(0, 0, 0, 0)
	else
		edgeFrame.Position = UDim2.new(0, 0, 1, -thickness)
	end
end

local GRADIENT_BG_NAME = "HtmlGradientBackground"
local GRADIENT_TEXT_OVERLAY_NAME = "HtmlGradientTextOverlay"

local function isTextGui(gui)
	return gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")
end

local function syncGradientBackgroundCorner(gui, backgroundFrame)
	if not (gui and backgroundFrame and backgroundFrame.Parent) then
		return
	end

	local sourceCorner = gui:FindFirstChildOfClass("UICorner")
	local targetCorner = backgroundFrame:FindFirstChildOfClass("UICorner")
	if sourceCorner then
		if not targetCorner then
			targetCorner = Instance.new("UICorner")
			targetCorner.Parent = backgroundFrame
		end
		targetCorner.CornerRadius = sourceCorner.CornerRadius
	elseif targetCorner then
		targetCorner:Destroy()
	end
end

local function ensureTextGradientBackground(gui)
	local backgroundFrame = gui:FindFirstChild(GRADIENT_BG_NAME)
	if not (backgroundFrame and backgroundFrame:IsA("Frame")) then
		backgroundFrame = Instance.new("Frame")
		backgroundFrame.Name = GRADIENT_BG_NAME
		backgroundFrame.BackgroundColor3 = Color3.new(1, 1, 1)
		backgroundFrame.BackgroundTransparency = 0
		backgroundFrame.BorderSizePixel = 0
		backgroundFrame.Size = UDim2.new(1, 0, 1, 0)
		backgroundFrame.Position = UDim2.new(0, 0, 0, 0)
		backgroundFrame.AnchorPoint = Vector2.new(0, 0)
		backgroundFrame.ZIndex = math.max(0, gui.ZIndex - 1)
		backgroundFrame.Active = false
		backgroundFrame.Selectable = false
		backgroundFrame.Parent = gui
	end

	backgroundFrame.ZIndex = math.max(0, gui.ZIndex - 1)
	syncGradientBackgroundCorner(gui, backgroundFrame)
	return backgroundFrame
end

local function syncGradientTextOverlay(gui, overlay, desiredTransparency)
	if not (gui and overlay and overlay.Parent) then
		return
	end

	overlay.Size = UDim2.new(1, 0, 1, 0)
	overlay.Position = UDim2.new(0, 0, 0, 0)
	overlay.AnchorPoint = Vector2.new(0, 0)
	overlay.BackgroundTransparency = 1
	overlay.BorderSizePixel = 0
	overlay.Active = false
	overlay.Selectable = false
	overlay.ZIndex = gui.ZIndex + 1

	overlay.Text = gui.Text
	overlay.RichText = gui.RichText
	overlay.TextWrapped = gui.TextWrapped
	overlay.TextScaled = gui.TextScaled
	overlay.TextXAlignment = gui.TextXAlignment
	overlay.TextYAlignment = gui.TextYAlignment
	overlay.TextColor3 = gui.TextColor3
	overlay.TextSize = gui.TextSize
	overlay.Font = gui.Font
	overlay.LineHeight = gui.LineHeight
	overlay.TextTruncate = gui.TextTruncate

	local fontFace = gui.FontFace
	if fontFace and fontFace.Family ~= "" then
		pcall(function()
			overlay.FontFace = fontFace
		end)
	end

	overlay.TextTransparency = math.clamp(
		desiredTransparency ~= nil and desiredTransparency or (gui.TextTransparency or 0),
		0,
		1
	)
end

local function hideGradientBaseText(gui)
	if not gui:IsA("TextButton") then
		return
	end

	local state = GRADIENT_TEXT_OVERLAY_STATE[gui]
	if not state then
		return
	end
	state.suppressTransparencySync = true
	gui.TextTransparency = 1
	state.suppressTransparencySync = false
end

local function clearGradientTextOverlay(gui)
	local state = GRADIENT_TEXT_OVERLAY_STATE[gui]
	if state then
		if state.connections then
			for _, connection in ipairs(state.connections) do
				connection:Disconnect()
				unregisterConnection(gui, connection)
			end
		end
		GRADIENT_TEXT_OVERLAY_STATE[gui] = nil
	end

	local overlay = gui:FindFirstChild(GRADIENT_TEXT_OVERLAY_NAME)
	if overlay then
		overlay:Destroy()
	end

	if gui:IsA("TextButton") then
		local restoreTransparency = gui:GetAttribute("GradientTextOverlayTransparency")
		if type(restoreTransparency) == "number" then
			gui.TextTransparency = math.clamp(restoreTransparency, 0, 1)
		end
	end

	gui:SetAttribute("GradientTextOverlayManaged", nil)
	gui:SetAttribute("GradientTextOverlayTransparency", nil)
end

local function ensureGradientTextOverlay(gui)
	if not gui:IsA("TextButton") then
		return nil
	end

	local state = GRADIENT_TEXT_OVERLAY_STATE[gui]
	if not state then
		state = {
			connections = {},
			suppressTransparencySync = false,
		}
		GRADIENT_TEXT_OVERLAY_STATE[gui] = state
	end

	local desiredTransparency = gui:GetAttribute("GradientTextOverlayTransparency")
	if type(desiredTransparency) ~= "number" then
		desiredTransparency = gui.TextTransparency or 0
		gui:SetAttribute("GradientTextOverlayTransparency", desiredTransparency)
	end
	state.desiredTransparency = math.clamp(desiredTransparency, 0, 1)

	local overlay = gui:FindFirstChild(GRADIENT_TEXT_OVERLAY_NAME)
	if not (overlay and overlay:IsA("TextLabel")) then
		overlay = Instance.new("TextLabel")
		overlay.Name = GRADIENT_TEXT_OVERLAY_NAME
		overlay.Parent = gui
	end

	local function syncOverlay()
		local currentOverlay = gui:FindFirstChild(GRADIENT_TEXT_OVERLAY_NAME)
		if currentOverlay and currentOverlay:IsA("TextLabel") then
			syncGradientTextOverlay(gui, currentOverlay, state.desiredTransparency)
		end
	end

	if not state.bound then
		state.bound = true
		local function bind(propertyName, callback)
			local connection = gui:GetPropertyChangedSignal(propertyName):Connect(callback)
			registerConnection(gui, connection)
			table.insert(state.connections, connection)
		end

		bind("Text", function()
			syncOverlay()
		end)
		bind("RichText", function()
			syncOverlay()
		end)
		bind("TextWrapped", function()
			syncOverlay()
		end)
		bind("TextScaled", function()
			syncOverlay()
		end)
		bind("TextXAlignment", function()
			syncOverlay()
		end)
		bind("TextYAlignment", function()
			syncOverlay()
		end)
		bind("TextColor3", function()
			syncOverlay()
		end)
		bind("TextSize", function()
			syncOverlay()
		end)
		bind("Font", function()
			syncOverlay()
		end)
		bind("FontFace", function()
			syncOverlay()
		end)
		bind("LineHeight", function()
			syncOverlay()
		end)
		bind("TextTruncate", function()
			syncOverlay()
		end)
		bind("ZIndex", function()
			syncOverlay()
		end)
		bind("TextTransparency", function()
			if not state.suppressTransparencySync then
				state.desiredTransparency = math.clamp(gui.TextTransparency or 0, 0, 1)
				gui:SetAttribute("GradientTextOverlayTransparency", state.desiredTransparency)
			end
			syncOverlay()
			hideGradientBaseText(gui)
		end)
	end

	syncOverlay()
	hideGradientBaseText(gui)
	gui:SetAttribute("GradientTextOverlayManaged", true)

	return overlay
end

local function clearTextGradientBackground(gui)
	clearGradientTextOverlay(gui)
	local backgroundFrame = gui:FindFirstChild(GRADIENT_BG_NAME)
	if backgroundFrame then
		backgroundFrame:Destroy()
	end
end

local STYLE_HANDLERS = {}

STYLE_HANDLERS["font"] = function(gui, value)
	if value == "inherit" then return end
	-- Parse shorthand, e.g. "bold 12px arial"
	local parts = {}
	for part in value:gmatch("%S+") do
		table.insert(parts, part)
	end
	-- simplistic parse
	local weight, size, family
	for _, part in ipairs(parts) do
		if part == "bold" then weight = "bold"
		elseif part:match("%d+px") then size = part
		else family = part
	end
	if weight then STYLE_HANDLERS["font-weight"](gui, weight) end
	if size then STYLE_HANDLERS["font-size"](gui, size) end
	if family then STYLE_HANDLERS["font-family"](gui, family) end
end
end

STYLE_HANDLERS["color"] = function(gui, value)
	if not (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) then
		return
	end
	
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "color", isImportant) then
		return -- Skip if property is already set with higher priority
	end
	
	local color, transparency = parseColorAndAlpha(cleanValue)
	if color then
		gui.TextColor3 = color
		local lower = tostring(cleanValue):lower():gsub("%s+", "")
		local hex = lower:sub(1, 1) == "#" and lower:sub(2) or ""
		local hasAlpha = lower == "transparent"
			or lower:match("^rgba%(")
			or lower:match("^hsla%(")
			or (#hex == 4 or #hex == 8)
		if hasAlpha then
			gui.TextTransparency = transparency
		else
			gui.TextTransparency = 0
		end
		setImportantProperty(gui, "color", isImportant)
	else
		warnUnsupportedCssProperty("color", value)
	end
end

STYLE_HANDLERS["background-color"] = function(gui, value)
	if not gui.BackgroundColor3 then
		return
	end
	
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "background-color", isImportant) then
		return -- Skip if property is already set with higher priority
	end
	
	local color, transparency = parseColorAndAlpha(cleanValue)
	if color then
		if isTextGui(gui) then
			clearTextGradientBackground(gui)
		end
		gui.BackgroundColor3 = color
		gui.BackgroundTransparency = transparency
		setImportantProperty(gui, "background-color", isImportant)
	else
		warnUnsupportedCssProperty("background-color", value)
	end
end

STYLE_HANDLERS["background"] = function(gui, value)
	local val = tostring(value):lower()
	local isText = isTextGui(gui)
	local clipMode = tostring(gui:GetAttribute("BackgroundClip") or ""):lower()
	local clipText = clipMode:find("text", 1, true) ~= nil

	if val == "none" or val == "transparent" then
		if isText then
			clearTextGradientBackground(gui)
		end
		gui.BackgroundColor3 = Color3.new(1, 1, 1)
		gui.BackgroundTransparency = 1
		local gradient = gui:FindFirstChildOfClass("UIGradient")
		if gradient then
			gradient.Enabled = false
		end
		return
	end

	local gradientBody = val:match("^linear%-gradient%((.+)%)$")
	if gradientBody then
		local angle, colors = gradientBody:match("^%s*([%-%d%.]+)deg%s*,%s*(.+)$")
		if not angle then
			angle = "180"
			colors = gradientBody
		end

		local colorStops = {}
		local alphaStops = {}
		local offsets = {}
		local explicitOffsets = false

		for _, stop in ipairs(splitTopLevel(colors, ",")) do
			local token = trim(stop)
			if token ~= "" then
				local colorToken, percent = token:match("^(.-)%s*([%-%d%.]+)%%$")
				if colorToken then
					colorToken = trim(colorToken)
				else
					colorToken = token
				end

				local parsedColor, transparency = parseColorAndAlpha(colorToken)
				if parsedColor then
					table.insert(colorStops, parsedColor)
					table.insert(alphaStops, transparency or 0)
					if percent then
						explicitOffsets = true
						table.insert(offsets, tonumber(percent) / 100)
					else
						table.insert(offsets, nil)
					end
				end
			end
		end

		if #colorStops >= 2 then
			if not explicitOffsets then
				offsets = {}
				local step = 1 / (#colorStops - 1)
				for i = 1, #colorStops do
					offsets[i] = step * (i - 1)
				end
			else
				local needsFill = false
				for _, off in ipairs(offsets) do
					if off == nil then
						needsFill = true
						break
					end
				end
				if needsFill then
					offsets = {}
					local step = 1 / (#colorStops - 1)
					for i = 1, #colorStops do
						offsets[i] = step * (i - 1)
					end
				end
			end

			local keypoints = table.create(#colorStops)
			local alphaKeypoints = table.create(#colorStops)
			for i, color in ipairs(colorStops) do
				local offset = offsets[i] or ((i - 1) / (#colorStops - 1))
				local clamped = math.clamp(offset, 0, 1)
				keypoints[i] = ColorSequenceKeypoint.new(clamped, color)
				alphaKeypoints[i] = NumberSequenceKeypoint.new(clamped, math.clamp(alphaStops[i] or 0, 0, 1))
			end
			table.sort(keypoints, function(a, b)
				return a.Time < b.Time
			end)
			table.sort(alphaKeypoints, function(a, b)
				return a.Time < b.Time
			end)

			local gradientHost = gui
			if isText and not clipText then
				gradientHost = ensureTextGradientBackground(gui)
				ensureGradientTextOverlay(gui)
				local textGradient = gui:FindFirstChildOfClass("UIGradient")
				if textGradient then
					textGradient.Enabled = false
				end
			elseif isText then
				clearTextGradientBackground(gui)
			end

			local gradient = gradientHost:FindFirstChildOfClass("UIGradient") or Instance.new("UIGradient", gradientHost)
			gradient.Enabled = true
			gradient.Color = ColorSequence.new(keypoints)
			gradient.Transparency = NumberSequence.new(alphaKeypoints)
			gradient.Rotation = (tonumber(angle) or 0) - 90
			if isText and not clipText then
				gui.BackgroundColor3 = Color3.new(1, 1, 1)
				gui.BackgroundTransparency = 1
			elseif isText and clipText then
				gui.BackgroundTransparency = 1
			else
				gui.BackgroundColor3 = Color3.new(1, 1, 1)
				gui.BackgroundTransparency = 0
			end
		else
			warnUnsupportedCssProperty("background", "linear-gradient requires at least two valid colors")
			gui.BackgroundTransparency = 1
		end
		return
	end

	-- Handle solid colors
	local color, transparency = parseColorAndAlpha(val)
	if color then
		if isText then
			clearTextGradientBackground(gui)
		end
		gui.BackgroundColor3 = color
		gui.BackgroundTransparency = transparency
		local gradient = gui:FindFirstChildOfClass("UIGradient")
		if gradient then
			gradient.Enabled = false
		end
	else
		warnUnsupportedCssProperty("background", value)
	end
end

STYLE_HANDLERS["font-weight"] = function(gui, value)
	if not (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) then
		return
	end

	local weight = tostring(value):lower()
	local fontWeight

	if weight == "100" then
		fontWeight = Enum.FontWeight.Thin
	elseif weight == "200" then
		fontWeight = Enum.FontWeight.ExtraLight
	elseif weight == "300" then
		fontWeight = Enum.FontWeight.Light
	elseif weight == "normal" or weight == "400" then
		fontWeight = Enum.FontWeight.Regular
	elseif weight == "500" then
		fontWeight = Enum.FontWeight.Medium
	elseif weight == "600" then
		fontWeight = Enum.FontWeight.SemiBold
	elseif weight == "bold" or weight == "700" then
		fontWeight = Enum.FontWeight.Bold
	elseif weight == "bolder" then
		fontWeight = Enum.FontWeight.Bold
	elseif weight == "lighter" then
		fontWeight = Enum.FontWeight.Light
	elseif weight == "800" then
		fontWeight = Enum.FontWeight.ExtraBold
	elseif weight == "900" then
		fontWeight = Enum.FontWeight.Heavy
	else
		warnUnsupportedCssProperty("font-weight", value)
		return
	end
	local currentFontFace = gui.FontFace
	gui.FontFace = Font.new(currentFontFace.Family, fontWeight, currentFontFace.Style)
end

STYLE_HANDLERS["font-size"] = function(gui, value)
	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		-- For font-size with em units, use base font size of 16px
		local sizeNum, err = parseDimension(value, gui, gui.Parent, "y", false, 16)
		if sizeNum then gui.TextSize = sizeNum end
	end
end

STYLE_HANDLERS["font-family"] = function(gui, value)
	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		for fontName in value:gmatch("([^,]+)") do
			fontName = fontName:gsub('"', ''):gsub("'", ''):match("^%s*(.-)%s*$") -- Remove quotes and trim
			local normalized = fontName:lower()
			if normalized:find("rbxasset") then
				local currentFontFace = gui.FontFace
				gui.FontFace = Font.new(fontName, currentFontFace.Weight, currentFontFace.Style)
				return
			end

			local fontFamily = fontFaceMapping[normalized]
			if fontFamily then
				local currentFontFace = gui.FontFace
				gui.FontFace = Font.new(fontFamily, currentFontFace.Weight, currentFontFace.Style)
				return
			end

			local robloxFont = fontMapping[normalized]
			if robloxFont then
				gui.Font = robloxFont
				return
			end
		end

		gui.Font = Enum.Font.SourceSans
	end
end

STYLE_HANDLERS["text-align"] = function(gui, value)
	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		local val = tostring(value):lower()
		if val == "center" then gui.TextXAlignment = Enum.TextXAlignment.Center
		elseif val == "right" then gui.TextXAlignment = Enum.TextXAlignment.Right
		else gui.TextXAlignment = Enum.TextXAlignment.Left end
	end
end

STYLE_HANDLERS["text-decoration"] = function(gui, value)
	if not (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) then
		return
	end

	local clean = gui.Text
	clean = clean:gsub("</?u>", "")
	clean = clean:gsub("</?s>", "")

	local val = tostring(value):lower()
	local wrapped = clean
	if val:find("underline") then
		wrapped = "<u>" .. wrapped .. "</u>"
	end
	if val:find("line%-through") or val:find("strike") then
		wrapped = "<s>" .. wrapped .. "</s>"
	end

	gui.Text = wrapped
end

STYLE_HANDLERS["width"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	
	-- Handle "auto" - let content determine width
	if cleanValue:lower() == "auto" then
		local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
		local parent = gui.Parent
		local parentDisplay = parent and tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() or ""
		local isInline = display == "inline" or display == "inline-block" or display == "inline-flex" or display == "inline-grid"
		local isFlexItem = parentDisplay == "flex" or parentDisplay == "inline-flex"

		if isInline or isFlexItem then
			if gui.AutomaticSize == Enum.AutomaticSize.Y then
				gui.AutomaticSize = Enum.AutomaticSize.XY
			else
				gui.AutomaticSize = Enum.AutomaticSize.X
			end
			gui:SetAttribute("CssAutoWidth", nil)
		else
			stripAutomaticSizeAxis(gui, "x")
			gui:SetAttribute("CssWidthScale", 1)
			gui:SetAttribute("CssWidthOffset", 0)
			gui:SetAttribute("CssAutoWidth", true)
			applyCssSizing(gui)
		end
		return
	end
	
	-- For width with em units, use the gui's current TextSize (if available) or 16px
	local baseFontSize = nil
	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		baseFontSize = gui.TextSize > 0 and gui.TextSize or 16
	end
	local num, err = parseDimension(cleanValue, gui, gui.Parent, "x", true, baseFontSize)
	if num then
		stripAutomaticSizeAxis(gui, "x")
		if type(num) == "number" then
			gui:SetAttribute("CssWidthScale", 0)
			gui:SetAttribute("CssWidthOffset", num)
		elseif type(num) == "table" and num.scale then
			gui:SetAttribute("CssWidthScale", num.scale)
			gui:SetAttribute("CssWidthOffset", 0)
		end
		gui:SetAttribute("CssAutoWidth", nil)
		applyCssSizing(gui)
	end
end

STYLE_HANDLERS["height"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	
	-- Handle "auto" - let content determine height
	if cleanValue:lower() == "auto" then
		-- Set AutomaticSize to Y (or XY if X is already automatic)
		if gui.AutomaticSize == Enum.AutomaticSize.X then
			gui.AutomaticSize = Enum.AutomaticSize.XY
		else
			gui.AutomaticSize = Enum.AutomaticSize.Y
		end
		gui:SetAttribute("CssHeightScale", nil)
		gui:SetAttribute("CssHeightOffset", nil)
		return
	end
	
	-- For height with em units, use the gui's current TextSize (if available) or 16px
	local baseFontSize = nil
	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		baseFontSize = gui.TextSize > 0 and gui.TextSize or 16
	end
	local num, err = parseDimension(cleanValue, gui, gui.Parent, "y", true, baseFontSize)
	if num then
		stripAutomaticSizeAxis(gui, "y")
		if type(num) == "number" then
			gui:SetAttribute("CssHeightScale", 0)
			gui:SetAttribute("CssHeightOffset", num)
		elseif type(num) == "table" and num.scale then
			gui:SetAttribute("CssHeightScale", num.scale)
			gui:SetAttribute("CssHeightOffset", 0)
		end
		applyCssSizing(gui)
	end
end

STYLE_HANDLERS["padding"] = function(gui, value, parent)
	local parts = {}
	for tok in tostring(value):gmatch("%S+") do
		table.insert(parts, tok)
	end

	if #parts == 0 and tostring(value):match("^0$") then
		parts = { "0" }
	end

	if #parts == 0 then
		warn("HTMLToRoblox: Invalid padding value: '" .. tostring(value) .. "'. Expected format like '4px', '4px 8px', etc.")
		return
	end

	-- Get base font size for em unit calculations
	local baseFontSize = nil
	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		baseFontSize = gui.TextSize > 0 and gui.TextSize or 16
	end

	local nums = {}
	for _, part in ipairs(parts) do
		local num, err = parseDimension(part, gui, parent, nil, false, baseFontSize)
		if num ~= nil and type(num) == "number" then
			table.insert(nums, math.floor(num + 0.5)) -- Round to nearest pixel
		else
			warn("HTMLToRoblox: Invalid padding component '" .. part .. "': " .. (err or "Unknown error"))
			return
		end
	end

	local top, right, bottom, left
	if #nums == 1 then
		top, right, bottom, left = nums[1], nums[1], nums[1], nums[1]
	elseif #nums == 2 then
		top, right, bottom, left = nums[1], nums[2], nums[1], nums[2]
	elseif #nums == 3 then
		top, right, bottom, left = nums[1], nums[2], nums[3], nums[2]
	else
		top, right, bottom, left = nums[1], nums[2], nums[3], nums[4]
	end

	local padding = gui:FindFirstChildOfClass("UIPadding")
	if not padding then
		padding = Instance.new("UIPadding")
		padding.Parent = gui
	end

	if isBodyGui(gui) then
		local marginTop = gui:GetAttribute("BodyMarginTop") or 0
		local marginRight = gui:GetAttribute("BodyMarginRight") or 0
		local marginBottom = gui:GetAttribute("BodyMarginBottom") or 0
		local marginLeft = gui:GetAttribute("BodyMarginLeft") or 0
		top += marginTop
		right += marginRight
		bottom += marginBottom
		left += marginLeft
	end

	padding.PaddingTop = UDim.new(0, top)
	padding.PaddingRight = UDim.new(0, right)
	padding.PaddingBottom = UDim.new(0, bottom)
	padding.PaddingLeft = UDim.new(0, left)

	applyCssSizing(gui)
	queueFlexLayoutSelfAndParent(gui)
end

-- Padding per‑edge
STYLE_HANDLERS["padding-top"] = function(gui, value, parent)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "padding-top", isImportant) then
		return
	end
	
	-- Get base font size for em unit calculations
	local baseFontSize = nil
	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		baseFontSize = gui.TextSize > 0 and gui.TextSize or 16
	end
	
	local px, err = parseDimension(cleanValue, gui, parent, nil, false, baseFontSize)
	if px ~= nil and type(px) == "number" then
		local padding = gui:FindFirstChildOfClass("UIPadding")
			or Instance.new("UIPadding", gui)
		local marginTop = isBodyGui(gui) and (gui:GetAttribute("BodyMarginTop") or 0) or 0
		padding.PaddingTop = UDim.new(0, px + marginTop)
		setImportantProperty(gui, "padding-top", isImportant)
		applyCssSizing(gui)
		queueFlexLayoutSelfAndParent(gui)
	else
		warn("HTMLToRoblox: Unsupported padding-top value. Attempted to pass '" .. value .. "'. Error: " .. (err or "Unknown"))
	end
end

STYLE_HANDLERS["padding-right"] = function(gui, value, parent)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "padding-right", isImportant) then
		return
	end
	
	-- Get base font size for em unit calculations
	local baseFontSize = nil
	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		baseFontSize = gui.TextSize > 0 and gui.TextSize or 16
	end
	
	local px, err = parseDimension(cleanValue, gui, parent, nil, false, baseFontSize)
	if px ~= nil and type(px) == "number" then
		local padding = gui:FindFirstChildOfClass("UIPadding")
			or Instance.new("UIPadding", gui)
		local marginRight = isBodyGui(gui) and (gui:GetAttribute("BodyMarginRight") or 0) or 0
		padding.PaddingRight = UDim.new(0, px + marginRight)
		setImportantProperty(gui, "padding-right", isImportant)
		applyCssSizing(gui)
		queueFlexLayoutSelfAndParent(gui)
	else
		warn("HTMLToRoblox: Unsupported padding-right value. Attempted to pass '" .. value .. "'. Error: " .. (err or "Unknown"))
	end
end

STYLE_HANDLERS["padding-bottom"] = function(gui, value, parent)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "padding-bottom", isImportant) then
		return
	end
	
	-- Get base font size for em unit calculations
	local baseFontSize = nil
	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		baseFontSize = gui.TextSize > 0 and gui.TextSize or 16
	end
	
	local px, err = parseDimension(cleanValue, gui, parent, nil, false, baseFontSize)
	if px ~= nil and type(px) == "number" then
		local padding = gui:FindFirstChildOfClass("UIPadding")
			or Instance.new("UIPadding", gui)
		local marginBottom = isBodyGui(gui) and (gui:GetAttribute("BodyMarginBottom") or 0) or 0
		padding.PaddingBottom = UDim.new(0, px + marginBottom)
		setImportantProperty(gui, "padding-bottom", isImportant)
		applyCssSizing(gui)
		queueFlexLayoutSelfAndParent(gui)
	else
		warn("HTMLToRoblox: Unsupported padding-bottom value. Attempted to pass '" .. value .. "'. Error: " .. (err or "Unknown"))
	end
end

STYLE_HANDLERS["padding-left"] = function(gui, value, parent)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "padding-left", isImportant) then
		return
	end
	
	-- Get base font size for em unit calculations
	local baseFontSize = nil
	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		baseFontSize = gui.TextSize > 0 and gui.TextSize or 16
	end
	
	local px, err = parseDimension(cleanValue, gui, parent, nil, false, baseFontSize)
	if px ~= nil and type(px) == "number" then
		local padding = gui:FindFirstChildOfClass("UIPadding") or Instance.new("UIPadding", gui)
		local marginLeft = isBodyGui(gui) and (gui:GetAttribute("BodyMarginLeft") or 0) or 0
		padding.PaddingLeft = UDim.new(0, px + marginLeft)
		setImportantProperty(gui, "padding-left", isImportant)
		applyCssSizing(gui)
		queueFlexLayoutSelfAndParent(gui)
	else
		warn("HTMLToRoblox: Unsupported padding-left value. Attempted to pass '" .. value .. "'. Error: " .. (err or "Unknown"))
	end
end


STYLE_HANDLERS["margin"] = function(gui, value, parent)
	local baseFontSize = 16
	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		baseFontSize = gui.TextSize > 0 and gui.TextSize or 16
	end

	local function parseTok(tok)
		if tok == "auto" then
			return "auto"
		end
		local num = parseDimension(tok, gui, parent, nil, false, baseFontSize)
		if type(num) == "number" then
			return num
		end
		return nil
	end

	local parts = {}
	for tok in tostring(value):gmatch("%S+") do
		parts[#parts+1] = tok
	end

	local top, right, bottom, left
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

	if isBodyGui(gui) then
		local function numOrZero(valueToNormalize)
			return type(valueToNormalize) == "number" and valueToNormalize or 0
		end
		applyBodyMargin(gui, numOrZero(top), numOrZero(right), numOrZero(bottom), numOrZero(left))
		return
	end

	if shouldDeferMarginToWrapper(parent) then
		setMarginAttributes(gui, top, right, bottom, left)
		return
	end

	-- Safely apply vertical offset if it's a number
	if top and type(top) == "number" then
		local old = gui.Position or UDim2.new(0,0,0,0)
		gui.Position = UDim2.new(old.X.Scale, old.X.Offset,
			old.Y.Scale, old.Y.Offset + top)
	end

	-- Horizontal auto centering hack
	if left == "auto" and right == "auto" and parent then
		local parentLayout = parent and parent:FindFirstChildOfClass("UIListLayout")
		if parentLayout then
			parentLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		end
	elseif left and type(left) == "number" then
		local old = gui.Position or UDim2.new(0,0,0,0)
		gui.Position = UDim2.new(old.X.Scale, old.X.Offset + left,
			old.Y.Scale, old.Y.Offset)
	end
end

-- Margin per‑edge
STYLE_HANDLERS["margin-top"] = function(gui, value, parent)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "margin-top", isImportant) then
		return
	end
	
	local baseFontSize = 16
	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		baseFontSize = gui.TextSize > 0 and gui.TextSize or 16
	end
	local px = parseDimension(cleanValue, gui, parent, "y", false, baseFontSize)
	if type(px) ~= "number" then
		return warn("HTMLToRoblox: Unsupported margin-top value. Attempted to pass '" .. value .. "'.")
	end
	if isBodyGui(gui) then
		applyBodyMargin(gui, px, nil, nil, nil)
		setImportantProperty(gui, "margin-top", isImportant)
		return
	end
	if shouldDeferMarginToWrapper(parent) then
		setMarginAttributes(gui, px, nil, nil, nil)
		setImportantProperty(gui, "margin-top", isImportant)
		return
	end
	
	-- BUG FIX: Always store margin-top in attribute for flex/grid layout consumption
	-- The flex layout algorithm reads margins from BaseCssStyles, but we also need
	-- to store it as an attribute for consistency and potential direct access.
	gui:SetAttribute("CssMarginTop", px)
	
	-- Trigger flex layout recalculation if parent is a flex container
	local parentDisplay = parent and tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() or ""
	if (parentDisplay == "flex" or parentDisplay == "inline-flex") and queueFlexLayout then
		queueFlexLayout(parent)
		setImportantProperty(gui, "margin-top", isImportant)
		return -- Let flex layout handle positioning
	end
	
	-- For non-flex contexts, apply position offset
	local parentLayout = parent and parent:FindFirstChildOfClass("UIListLayout")
	if parentLayout then
		parentLayout.Padding = UDim.new(0, math.max(parentLayout.Padding.Offset, px))
	end

	gui.Position = UDim2.new(
		gui.Position.X.Scale, gui.Position.X.Offset,
		gui.Position.Y.Scale, gui.Position.Y.Offset + px
	)
	setImportantProperty(gui, "margin-top", isImportant)
end

STYLE_HANDLERS["margin-right"] = function(gui, value, parent)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "margin-right", isImportant) then
		return
	end
	
	if cleanValue:lower() == "auto" then
		if isBodyGui(gui) then
			applyBodyMargin(gui, nil, 0, nil, nil)
			setImportantProperty(gui, "margin-right", isImportant)
			return
		end
		gui:SetAttribute("MarginRight", "auto")
		gui:SetAttribute("CssMarginRight", "auto")
		local parentLayout = parent and parent:FindFirstChildOfClass("UIListLayout")
		if parentLayout then
			parentLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		end
		-- Check if both margins are auto - center the element
		if gui:GetAttribute("MarginLeft") == "auto" then
			gui.AnchorPoint = Vector2.new(0.5, gui.AnchorPoint.Y)
			gui.Position = UDim2.new(0.5, gui.Position.X.Offset, gui.Position.Y.Scale, gui.Position.Y.Offset)
		end
		setImportantProperty(gui, "margin-right", isImportant)
		return
	end
	
	local pixels, err = parseDimension(cleanValue, gui, parent)
	if pixels and type(pixels) == "number" then
		if isBodyGui(gui) then
			applyBodyMargin(gui, nil, pixels, nil, nil)
			setImportantProperty(gui, "margin-right", isImportant)
			return
		end
		if shouldDeferMarginToWrapper(parent) then
			setMarginAttributes(gui, nil, pixels, nil, nil)
			setImportantProperty(gui, "margin-right", isImportant)
			return
		end
		
		-- BUG FIX: Always store margin-right in attribute for flex/grid layout consumption
		gui:SetAttribute("CssMarginRight", pixels)
		
		-- Trigger flex layout recalculation if parent is a flex container
		local parentDisplay = parent and tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() or ""
		if (parentDisplay == "flex" or parentDisplay == "inline-flex") and queueFlexLayout then
			queueFlexLayout(parent)
			setImportantProperty(gui, "margin-right", isImportant)
			return -- Let flex layout handle sizing
		end
		
		-- For non-flex contexts, shrink width
		gui.Size = UDim2.new(
			gui.Size.X.Scale, gui.Size.X.Offset - pixels,
			gui.Size.Y.Scale, gui.Size.Y.Offset
		)
		setImportantProperty(gui, "margin-right", isImportant)
	else
		warn("HTMLToRoblox: Unsupported margin-right value. Attempted to pass '" .. value .. "'. Error: " .. (err or "Unknown"))
	end
end

STYLE_HANDLERS["margin-bottom"] = function(gui, value, parent)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "margin-bottom", isImportant) then
		return
	end
	
	local baseFontSize = 16
	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		baseFontSize = gui.TextSize > 0 and gui.TextSize or 16
	end
	local px = parseDimension(cleanValue, gui, parent, "y", false, baseFontSize)
	if type(px) ~= "number" then
		return warn("HTMLToRoblox: Unsupported margin-bottom value. Attempted to pass '" .. value .. "'.")
	end
	if isBodyGui(gui) then
		applyBodyMargin(gui, nil, nil, px, nil)
		setImportantProperty(gui, "margin-bottom", isImportant)
		return
	end
	if shouldDeferMarginToWrapper(parent) then
		setMarginAttributes(gui, nil, nil, px, nil)
		setImportantProperty(gui, "margin-bottom", isImportant)
		return
	end
	
	-- BUG FIX: Always store margin-bottom in attribute for flex/grid layout consumption
	-- Previously, margin-bottom was ignored when parent was a flex container,
	-- causing items to have no spacing below them.
	-- The flex layout algorithm reads margins from BaseCssStyles, but we also need
	-- to store it as an attribute for consistency and potential direct access.
	gui:SetAttribute("CssMarginBottom", px)
	
	-- Trigger flex layout recalculation if parent is a flex container
	-- This ensures the margin is applied in the next layout pass
	local parentDisplay = parent and tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() or ""
	if (parentDisplay == "flex" or parentDisplay == "inline-flex") and queueFlexLayout then
		queueFlexLayout(parent)
		setImportantProperty(gui, "margin-bottom", isImportant)
		return -- BUG FIX: Added missing return to prevent further execution
	end
	
	-- For non-flex contexts, margin-bottom typically doesn't affect position directly
	-- but we still mark the important property
	setImportantProperty(gui, "margin-bottom", isImportant)
end

STYLE_HANDLERS["margin-left"] = function(gui, value, parent)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "margin-left", isImportant) then
		return
	end
	
	if cleanValue:lower() == "auto" then
		if isBodyGui(gui) then
			applyBodyMargin(gui, nil, nil, nil, 0)
			setImportantProperty(gui, "margin-left", isImportant)
			return
		end
		gui:SetAttribute("MarginLeft", "auto")
		gui:SetAttribute("CssMarginLeft", "auto")
		local parentLayout = parent and parent:FindFirstChildOfClass("UIListLayout")
		if parentLayout then
			parentLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		end
		-- Check if both margins are auto - center the element
		if gui:GetAttribute("MarginRight") == "auto" then
			gui.AnchorPoint = Vector2.new(0.5, gui.AnchorPoint.Y)
			gui.Position = UDim2.new(0.5, gui.Position.X.Offset, gui.Position.Y.Scale, gui.Position.Y.Offset)
		end
		setImportantProperty(gui, "margin-left", isImportant)
		return
	end
	
	local px, err = parseDimension(cleanValue, gui, parent)
	if px and type(px) == "number" then
		if isBodyGui(gui) then
			applyBodyMargin(gui, nil, nil, nil, px)
			setImportantProperty(gui, "margin-left", isImportant)
			return
		end
		if shouldDeferMarginToWrapper(parent) then
			setMarginAttributes(gui, nil, nil, nil, px)
			setImportantProperty(gui, "margin-left", isImportant)
			return
		end
		
		-- BUG FIX: Always store margin-left in attribute for flex/grid layout consumption
		gui:SetAttribute("CssMarginLeft", px)
		
		-- Trigger flex layout recalculation if parent is a flex container
		local parentDisplay = parent and tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() or ""
		if (parentDisplay == "flex" or parentDisplay == "inline-flex") and queueFlexLayout then
			queueFlexLayout(parent)
			setImportantProperty(gui, "margin-left", isImportant)
			return -- Let flex layout handle positioning
		end
		
		-- For non-flex contexts, apply position offset
		gui.Position = UDim2.new(
			gui.Position.X.Scale, gui.Position.X.Offset + px,
			gui.Position.Y.Scale, gui.Position.Y.Offset
		)
		setImportantProperty(gui, "margin-left", isImportant)
	else
		warn("HTMLToRoblox: Unsupported margin-left value. Attempted to pass '" .. value .. "'. Error: " .. (err or "Unknown"))
	end
end

STYLE_HANDLERS["border-radius"] = function(gui, value)
	local percent = tonumber(tostring(value):match("^([%d%.]+)%%$"))
	if percent then
		local corner = gui:FindFirstChildOfClass("UICorner")
		if not corner then
			corner = Instance.new("UICorner")
			corner.Parent = gui
		end
		corner.CornerRadius = UDim.new(percent / 100, 0)
		local gradientBackground = gui:FindFirstChild(GRADIENT_BG_NAME)
		if gradientBackground and gradientBackground:IsA("Frame") then
			syncGradientBackgroundCorner(gui, gradientBackground)
		end
		local borderStyle = gui:GetAttribute("BorderStyle")
		if borderStyle == "dashed" or borderStyle == "dotted" then
			applyDashedBorder(gui, borderStyle)
		end
		return
	end

	local num = tonumber(tostring(value):match("^(%d+)px$"))
	if not num then
		-- Handle values like "0.5em"
		local emValue = tonumber(tostring(value):match("^([%d%.]+)em$"))
		if emValue then
			num = emValue * 16 -- Convert em to approximate pixels
		end
	end

	local corner = gui:FindFirstChildOfClass("UICorner")
	if not corner then
		corner = Instance.new("UICorner")
		corner.Parent = gui
	end
	if num and corner then
		corner.CornerRadius = UDim.new(0, num)
	end
	local gradientBackground = gui:FindFirstChild(GRADIENT_BG_NAME)
	if gradientBackground and gradientBackground:IsA("Frame") then
		syncGradientBackgroundCorner(gui, gradientBackground)
	end
	local borderStyle = gui:GetAttribute("BorderStyle")
	if borderStyle == "dashed" or borderStyle == "dotted" then
		applyDashedBorder(gui, borderStyle)
	end
end

STYLE_HANDLERS["aspect-ratio"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "aspect-ratio", isImportant) then
		return
	end

	local val = tostring(cleanValue):lower()
	if val == "auto" or val == "none" then
		local constraint = gui:FindFirstChildOfClass("UIAspectRatioConstraint")
		if constraint then
			constraint:Destroy()
		end
		return
	end

	local num = tonumber(val)
	local ratio = nil
	if num then
		ratio = num
	else
		local left, right = val:match("^([%d%.]+)%s*/%s*([%d%.]+)$")
		if left and right then
			left = tonumber(left)
			right = tonumber(right)
			if left and right and right ~= 0 then
				ratio = left / right
			end
		end
	end

	if ratio then
		local constraint = gui:FindFirstChildOfClass("UIAspectRatioConstraint")
		if not constraint then
			constraint = Instance.new("UIAspectRatioConstraint")
			constraint.Parent = gui
		end
		constraint.AspectRatio = ratio
		setImportantProperty(gui, "aspect-ratio", isImportant)
	end
end

STYLE_HANDLERS["opacity"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "opacity", isImportant) then
		return
	end

	local alpha = tonumber(cleanValue)
	if not alpha then
		warnUnsupportedCssProperty("opacity", value)
		return
	end

	local transparency = math.clamp(1 - alpha, 0, 1)
	if gui.BackgroundTransparency ~= nil then
		gui.BackgroundTransparency = transparency
	end
	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		gui.TextTransparency = transparency
	end
	if gui:IsA("ImageLabel") or gui:IsA("ImageButton") then
		gui.ImageTransparency = transparency
	end
	gui:SetAttribute("Opacity", alpha)
	setImportantProperty(gui, "opacity", isImportant)
end

STYLE_HANDLERS["box-shadow"] = function(gui, value)
	local rawValue = tostring(value or ""):lower()
	if rawValue == "none" or rawValue == "" then
		local state = BOX_SHADOW_STATE[gui]
		if state then
			for _, connection in ipairs(state.connections) do
				connection:Disconnect()
				unregisterConnection(gui, connection)
			end
			for _, shadow in ipairs(state.shadows) do
				if shadow and shadow.Parent then
					shadow:Destroy()
				end
			end
			BOX_SHADOW_STATE[gui] = nil
		end
		return
	end

	local state = BOX_SHADOW_STATE[gui]
	if state then
		for _, connection in ipairs(state.connections) do
			connection:Disconnect()
			unregisterConnection(gui, connection)
		end
		for _, shadow in ipairs(state.shadows) do
			if shadow and shadow.Parent then
				shadow:Destroy()
			end
		end
	end

	state = { shadows = {}, connections = {}, layer = nil, host = nil }
	BOX_SHADOW_STATE[gui] = state

	local screenGui = findScreenGui(gui)
	local shadowHost = gui.Parent
	while shadowHost and not shadowHost:IsA("GuiBase2d") and not shadowHost:IsA("LayerCollector") do
		shadowHost = shadowHost.Parent
	end
	if not shadowHost then
		shadowHost = screenGui
	end
	if not shadowHost then
		return
	end
	state.host = shadowHost

	if screenGui then
		screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Global
	end

	local shadowLayer = shadowHost:FindFirstChild("HtmlBoxShadowLayer")
	if not shadowLayer then
		shadowLayer = Instance.new("Folder")
		shadowLayer.Name = "HtmlBoxShadowLayer"
		shadowLayer.Parent = shadowHost
	end
	state.layer = shadowLayer

	local function clearShadowState()
		local current = BOX_SHADOW_STATE[gui]
		if not current then
			return
		end
		for _, connection in ipairs(current.connections) do
			connection:Disconnect()
			unregisterConnection(gui, connection)
		end
		for _, shadow in ipairs(current.shadows) do
			if shadow and shadow.Parent then
				shadow:Destroy()
			end
		end
		BOX_SHADOW_STATE[gui] = nil
	end

	local function trackConnection(connection)
		registerConnection(gui, connection)
		table.insert(state.connections, connection)
	end

	trackConnection(gui.AncestryChanged:Connect(function()
		if not gui:IsDescendantOf(game) then
			clearShadowState()
		end
	end))

	local baseFontSize = (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) and gui.TextSize or 16
	local shadows = splitTopLevel(rawValue, ",")

	local function parseLength(token)
		local num, unit = tostring(token):match("^([%-%d%.]+)([%w%%]*)$")
		num = tonumber(num)
		if not num then
			return nil
		end
		if unit == "" or unit == "px" then
			return num
		elseif unit == "em" then
			return num * baseFontSize
		elseif unit == "rem" then
			return num * 16
		end
		return num
	end

	for index, shadowValue in ipairs(shadows) do
		local tokens = splitTopLevelWhitespace(shadowValue)
		local lengths = {}
		local colorTokens = {}
		local isInset = false

		for _, token in ipairs(tokens) do
			if token == "inset" then
				isInset = true
				continue
			end
			if token:match("^[%-%d%.]+[%w%%]*$") and parseLength(token) then
				table.insert(lengths, token)
			else
				table.insert(colorTokens, token)
			end
		end

		if isInset then
			continue
		end

		local xOffset = parseLength(lengths[1] or "0") or 0
		local yOffset = parseLength(lengths[2] or "0") or 0
		local blur = parseLength(lengths[3] or "0") or 0
		local spread = parseLength(lengths[4] or "0") or 0
		local colorToken = #colorTokens > 0 and table.concat(colorTokens, " ") or "black"
		local color, transparency = parseColorAndAlpha(colorToken)

		local blurAmount = math.max(0, blur)
		local effectiveSpread = spread + blurAmount
		local softness = math.clamp(blurAmount / 120, 0, 0.6)

		local shadow = Instance.new("Frame")
		shadow.Name = "BoxShadow" .. tostring(index)
		shadow.BackgroundColor3 = color
		shadow.BackgroundTransparency = math.clamp(transparency + softness, 0, 1)
		shadow.BorderSizePixel = 0
		shadow.Active = false
		shadow.Selectable = false
		shadow.Size = UDim2.fromOffset(0, 0)
		shadow.Position = UDim2.fromOffset(0, 0)
		shadow.AnchorPoint = Vector2.new(0, 0)
		shadow.ZIndex = math.max(0, gui.ZIndex - 1)
		shadow.Visible = gui.Visible
		shadow.Parent = shadowLayer
		table.insert(state.shadows, shadow)

		local corner = gui:FindFirstChildOfClass("UICorner")
		if corner then
			local shadowCorner = Instance.new("UICorner")
			if corner.CornerRadius.Scale > 0 then
				shadowCorner.CornerRadius = corner.CornerRadius
			else
				shadowCorner.CornerRadius = UDim.new(0, corner.CornerRadius.Offset + effectiveSpread)
			end
			shadowCorner.Parent = shadow
		end

		local function syncShadow()
			if not shadow.Parent then
				return
			end

			local host = state.host
			if host and host.Parent and host:IsA("GuiBase2d") then
				local absPos = gui.AbsolutePosition
				local absSize = gui.AbsoluteSize
				local hostPos = host.AbsolutePosition
				local relX = absPos.X - hostPos.X
				local relY = absPos.Y - hostPos.Y

				shadow.Position = UDim2.fromOffset(relX + xOffset - effectiveSpread, relY + yOffset - effectiveSpread)
				shadow.Size = UDim2.fromOffset(absSize.X + effectiveSpread * 2, absSize.Y + effectiveSpread * 2)
			elseif host and host:IsA("ScreenGui") then
				local absPos = gui.AbsolutePosition
				local absSize = gui.AbsoluteSize
				shadow.Position = UDim2.fromOffset(absPos.X + xOffset - effectiveSpread, absPos.Y + yOffset - effectiveSpread)
				shadow.Size = UDim2.fromOffset(absSize.X + effectiveSpread * 2, absSize.Y + effectiveSpread * 2)
			end

			shadow.Visible = gui.Visible
			shadow.ZIndex = math.max(0, gui.ZIndex - 1)
		end

		trackConnection(gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(syncShadow))
		trackConnection(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncShadow))
		trackConnection(gui:GetPropertyChangedSignal("Visible"):Connect(syncShadow))
		trackConnection(gui:GetPropertyChangedSignal("ZIndex"):Connect(syncShadow))
		syncShadow()
	end
end

STYLE_HANDLERS["box-sizing"] = function(gui, value)
	local val = tostring(value):lower()
	if val == "border-box" then
		gui:SetAttribute("BoxSizing", "border-box")
		applyCssSizing(gui)
		queueFlexLayoutSelfAndParent(gui)
	elseif val == "content-box" then
		gui:SetAttribute("BoxSizing", "content-box")
		applyCssSizing(gui)
		queueFlexLayoutSelfAndParent(gui)
	else
		warnUnsupportedCssProperty("box-sizing", value)
	end
end

STYLE_HANDLERS["border"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "border", isImportant) then
		return
	end

	local stroke = gui:FindFirstChildOfClass("UIStroke")
	if not stroke then
		stroke = Instance.new("UIStroke")
		stroke.Parent = gui
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end

	local val = cleanValue:lower()
	
	-- Handle "none" and "0"
	if val == "none" or val == "0" or val == "0px" then
		stroke.Thickness = 0
		stroke.Enabled = false
		gui:SetAttribute("BorderStyle", "none")
		clearDashedBorder(gui)
		setImportantProperty(gui, "border", isImportant)
		applyCssSizing(gui)
		queueFlexLayoutSelfAndParent(gui)
		return
	end

	-- Parse border shorthand: [width] [style] [color]
	-- The order can vary, and any component can be omitted
	local parts = {}
	for part in val:gmatch("%S+") do
		table.insert(parts, part)
	end

	local width, style, color = nil, nil, nil
	
	-- Identify each part by type
	for _, part in ipairs(parts) do
		-- Check if it's a width (ends with px, em, rem, or is just a number)
		if part:match("^%d+%.?%d*p?x?$") or part:match("^%d+%.?%d*e?m?$") or part:match("^%d+$") then
			width = part
		-- Check if it's a style keyword
		elseif part == "solid" or part == "dashed" or part == "dotted" or part == "double" or 
		       part == "groove" or part == "ridge" or part == "inset" or part == "outset" or
		       part == "none" or part == "hidden" then
			style = part
		-- Otherwise it's probably a color
		else
			-- Reassemble color if it contains parentheses (rgb, rgba, etc.)
			if part:match("%(") or (color and not color:match("%)$")) then
				color = color and (color .. " " .. part) or part
			else
				color = part
			end
		end
	end

	-- Apply width
	if width then
		local px = parsePx(width)
		if px ~= nil then
			stroke.Thickness = math.max(0, px)
		else
			-- Try without requiring "px" suffix
			local num = tonumber(width)
			if num then
				stroke.Thickness = math.max(0, num)
			end
		end
	else
		stroke.Thickness = 1 -- Default
	end

	local borderStyle = style or "solid"
	gui:SetAttribute("BorderStyle", borderStyle)

	-- Apply style
	if borderStyle == "none" or borderStyle == "hidden" then
		stroke.Thickness = 0
		stroke.Enabled = false
		clearDashedBorder(gui)
	elseif borderStyle == "dashed" or borderStyle == "dotted" then
		stroke.Enabled = false
	else
		stroke.Enabled = true
		clearDashedBorder(gui)
	end

	-- Apply color
	if color then
		local parsedColor, transparency = parseColorAndAlpha(color)
		if parsedColor then
			stroke.Color = parsedColor
			stroke.Transparency = transparency
		end
	else
		stroke.Color = Color3.new(0, 0, 0) -- Default black
		stroke.Transparency = 0
	end

	if borderStyle == "dashed" or borderStyle == "dotted" then
		applyDashedBorder(gui, borderStyle)
	end

	setImportantProperty(gui, "border", isImportant)
	applyCssSizing(gui)
	queueFlexLayoutSelfAndParent(gui)
end

STYLE_HANDLERS["min-width"] = function(gui, value)
	local num = tostring(value):match("^(%d+)px$")
	if not num then
		warn("HTMLToRoblox: Only 'px' units supported for min-width.")
		return
	end

	local px = tonumber(num)
	gui:SetAttribute("CssMinWidth", px)

	local sizeConstraint = gui:FindFirstChildOfClass("UISizeConstraint")
	if not sizeConstraint then
		sizeConstraint = Instance.new("UISizeConstraint")
		sizeConstraint.Parent = gui
	end

	sizeConstraint.MinSize = Vector2.new(px, 0)
	applyCssSizing(gui)
end

STYLE_HANDLERS["max-width"] = function(gui, value)
	local num = tostring(value):match("^(%d+)px$")
	if not num then
		warn("HTMLToRoblox: Only 'px' units supported for max-width.")
		return
	end

	local px = tonumber(num)
	gui:SetAttribute("CssMaxWidth", px)

	local sizeConstraint = gui:FindFirstChildOfClass("UISizeConstraint")
	if not sizeConstraint then
		sizeConstraint = Instance.new("UISizeConstraint")
		sizeConstraint.Parent = gui
	end

	sizeConstraint.MaxSize = Vector2.new(px, math.huge)
	applyCssSizing(gui)
end

STYLE_HANDLERS["min-height"] = function(gui, value)
	local num, unit = tostring(value):match("^([%d%.]+)([%w%%]*)$")
	if not num then
		warn("HTMLToRoblox: Invalid min-height value: " .. tostring(value))
		return
	end

	local px = tonumber(num)
	if not px then return end

	if unit == "" or unit == "px" then
		-- Use px value as-is
	elseif unit == "em" then
		px = px * 16 -- Convert em to approximate pixels
	elseif unit == "rem" then
		px = px * 16 -- Convert rem to approximate pixels
	elseif unit == "vh" then
		-- Convert viewport height to pixels (assuming 1080p as base)
		local viewportHeight = workspace.CurrentCamera.ViewportSize.Y
		px = (px / 100) * viewportHeight
	elseif unit == "vw" then
		-- Convert viewport width to pixels
		local viewportWidth = workspace.CurrentCamera.ViewportSize.X
		px = (px / 100) * viewportWidth
	elseif unit == "vmin" then
		-- Convert viewport minimum dimension to pixels
		local viewport = workspace.CurrentCamera.ViewportSize
		local minDimension = math.min(viewport.X, viewport.Y)
		px = (px / 100) * minDimension
	elseif unit == "vmax" then
		-- Convert viewport maximum dimension to pixels
		local viewport = workspace.CurrentCamera.ViewportSize
		local maxDimension = math.max(viewport.X, viewport.Y)
		px = (px / 100) * maxDimension
	elseif unit == "%" then
		-- Percentage values need parent context, store for now
		gui:SetAttribute("MinHeightPercent", px)
		return
	else
		warn("HTMLToRoblox: Unsupported unit for min-height: " .. unit)
		return
	end

	local sizeConstraint = gui:FindFirstChildOfClass("UISizeConstraint")
	if not sizeConstraint then
		sizeConstraint = Instance.new("UISizeConstraint")
		sizeConstraint.Parent = gui
	end

	gui:SetAttribute("CssMinHeight", px)
	sizeConstraint.MinSize = Vector2.new(sizeConstraint.MinSize.X, px)
	applyCssSizing(gui)
end

STYLE_HANDLERS["max-height"] = function(gui, value)
	local num = tostring(value):match("^(%d+)px$")
	if not num then
		warn("HTMLToRoblox: Only 'px' units supported for max-height.")
		return
	end

	local px = tonumber(num)
	gui:SetAttribute("CssMaxHeight", px)

	local sizeConstraint = gui:FindFirstChildOfClass("UISizeConstraint")
	if not sizeConstraint then
		sizeConstraint = Instance.new("UISizeConstraint")
		sizeConstraint.Parent = gui
	end

	sizeConstraint.MaxSize = Vector2.new(math.huge, px)
	applyCssSizing(gui)
end

STYLE_HANDLERS["display"] = function(gui, value)
	local v = tostring(value):lower()
	gui:SetAttribute("ComputedDisplay", v)

	if v == "none" then
		gui.Visible = false
		return
	end

	gui.Visible = true

	local function applyAutoBlockWidth()
		local widthStyle = nil
		local baseStyles = gui:GetAttribute("BaseCssStyles")
		if baseStyles then
			local decoded = HttpService:JSONDecode(baseStyles)
			widthStyle = decoded and decoded["width"] or nil
		end
		local isAutoWidth = widthStyle == nil or tostring(widthStyle):lower() == "auto"
		if not isAutoWidth then
			gui:SetAttribute("CssAutoWidth", nil)
			return
		end
		if gui:GetAttribute("CssWidthScale") ~= nil or gui:GetAttribute("CssWidthOffset") ~= nil then
			gui:SetAttribute("CssAutoWidth", true)
			return
		end
		if gui.Size.X.Scale == 1 and gui.Size.X.Offset == 0 then
			gui:SetAttribute("CssWidthScale", 1)
			gui:SetAttribute("CssWidthOffset", 0)
			gui:SetAttribute("CssAutoWidth", true)
			applyCssSizing(gui)
		end
	end

	if v == "flex" or v == "inline-flex" then
		local listLayout = gui:FindFirstChildOfClass("UIListLayout")
		if listLayout then
			listLayout:Destroy()
		end
		local gridLayout = gui:FindFirstChildOfClass("UIGridLayout")
		if gridLayout then
			gridLayout:Destroy()
		end
		gui.AutomaticSize = v == "inline-flex" and Enum.AutomaticSize.XY or Enum.AutomaticSize.Y
		setupFlexLayout(gui)
		if v == "flex" then
			applyAutoBlockWidth()
		end
	elseif v == "grid" or v == "inline-grid" then
		local listLayout = gui:FindFirstChildOfClass("UIListLayout")
		if listLayout then
			listLayout:Destroy()
		end
		gui.AutomaticSize = v == "inline-grid" and Enum.AutomaticSize.XY or Enum.AutomaticSize.Y
		setupGridLayout(gui)
		if v == "grid" then
			applyAutoBlockWidth()
		end
	elseif v == "block" then
		if not gui:IsA("TextBox") then
			if gui.AutomaticSize == Enum.AutomaticSize.None then
				gui.AutomaticSize = Enum.AutomaticSize.Y
			elseif gui.AutomaticSize == Enum.AutomaticSize.X then
				gui.AutomaticSize = Enum.AutomaticSize.XY
			end
		end
		applyAutoBlockWidth()
	elseif v == "inline" or v == "inline-block" then
		if gui:IsA("GuiObject") then
			if gui.AutomaticSize == Enum.AutomaticSize.None or gui.AutomaticSize == Enum.AutomaticSize.Y then
				gui.AutomaticSize = Enum.AutomaticSize.XY
			end
			if v == "inline" and gui.Size.X.Scale == 0 and gui.Size.X.Offset == 0 then
				gui.Size = UDim2.new(0, 0, gui.Size.Y.Scale, gui.Size.Y.Offset)
			end
		end
	elseif v == "table" or v == "inline-table" then
		local layout = gui:FindFirstChildOfClass("UIGridLayout")
			or Instance.new("UIGridLayout")
		layout.Name = "TableLayout"
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = gui
		gui.AutomaticSize = v == "inline-table" and Enum.AutomaticSize.XY or Enum.AutomaticSize.Y
		gui:SetAttribute("NeedsColumnEqualization", true)
		if v == "table" then
			applyAutoBlockWidth()
		end
	end
end

STYLE_HANDLERS["flex-direction"] = function(gui, value)
	local val = tostring(value):lower()
	gui:SetAttribute("FlexDirection", val)

	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display == "flex" or display == "inline-flex" then
		setupFlexLayout(gui)
		return
	end

	local layout = gui:FindFirstChild("FlexLayout") or gui:FindFirstChildOfClass("UIListLayout")
	if not layout then
		warn("flex-direction: no flex layout found on", gui:GetFullName())
		return
	end
	if val == "column" then
		layout.FillDirection = Enum.FillDirection.Vertical
	elseif val == "row" then
		layout.FillDirection = Enum.FillDirection.Horizontal
	end
end

STYLE_HANDLERS["flex"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "flex", isImportant) then
		return
	end

	local val = tostring(cleanValue):lower()
	if val == "none" then
		gui:SetAttribute("FlexGrow", 0)
		gui:SetAttribute("FlexShrink", 0)
		gui:SetAttribute("FlexBasis", "auto")
	elseif val == "auto" then
		gui:SetAttribute("FlexGrow", 1)
		gui:SetAttribute("FlexShrink", 1)
		gui:SetAttribute("FlexBasis", "auto")
	elseif val == "initial" then
		gui:SetAttribute("FlexGrow", 0)
		gui:SetAttribute("FlexShrink", 1)
		gui:SetAttribute("FlexBasis", "auto")
	else
		local parts = splitTopLevelWhitespace(val)
		local grow = nil
		local shrink = nil
		local basis = nil

		if #parts == 1 then
			if tonumber(parts[1]) then
				grow = tonumber(parts[1])
				shrink = 1
				basis = "0%"
			else
				basis = parts[1]
			end
		elseif #parts == 2 then
			if tonumber(parts[1]) and tonumber(parts[2]) then
				grow = tonumber(parts[1])
				shrink = tonumber(parts[2])
				basis = "0%"
			elseif tonumber(parts[1]) then
				grow = tonumber(parts[1])
				shrink = 1
				basis = parts[2]
			else
				basis = parts[2]
			end
		elseif #parts >= 3 then
			grow = tonumber(parts[1])
			shrink = tonumber(parts[2])
			basis = parts[3]
		end

		gui:SetAttribute("FlexGrow", grow or 0)
		gui:SetAttribute("FlexShrink", shrink or 1)
		if basis then
			gui:SetAttribute("FlexBasis", basis)
		end
	end

	local parent = gui.Parent
	if parent and parent:IsA("GuiObject") then
		local display = tostring(parent:GetAttribute("ComputedDisplay") or ""):lower()
		if display == "flex" or display == "inline-flex" then
			setupFlexLayout(parent)
		end
	end

	setImportantProperty(gui, "flex", isImportant)
end

STYLE_HANDLERS["flex-grow"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "flex-grow", isImportant) then
		return
	end
	local num = tonumber(cleanValue)
	if num then
		gui:SetAttribute("FlexGrow", num)
		local parent = gui.Parent
		if parent and parent:IsA("GuiObject") then
			local display = tostring(parent:GetAttribute("ComputedDisplay") or ""):lower()
			if display == "flex" or display == "inline-flex" then
				setupFlexLayout(parent)
			end
		end
		setImportantProperty(gui, "flex-grow", isImportant)
	else
		warnUnsupportedCssProperty("flex-grow", value)
	end
end

STYLE_HANDLERS["flex-shrink"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "flex-shrink", isImportant) then
		return
	end
	local num = tonumber(cleanValue)
	if num then
		gui:SetAttribute("FlexShrink", num)
		local parent = gui.Parent
		if parent and parent:IsA("GuiObject") then
			local display = tostring(parent:GetAttribute("ComputedDisplay") or ""):lower()
			if display == "flex" or display == "inline-flex" then
				setupFlexLayout(parent)
			end
		end
		setImportantProperty(gui, "flex-shrink", isImportant)
	else
		warnUnsupportedCssProperty("flex-shrink", value)
	end
end

STYLE_HANDLERS["flex-basis"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "flex-basis", isImportant) then
		return
	end
	gui:SetAttribute("FlexBasis", cleanValue)
	local parent = gui.Parent
	if parent and parent:IsA("GuiObject") then
		local display = tostring(parent:GetAttribute("ComputedDisplay") or ""):lower()
		if display == "flex" or display == "inline-flex" then
			setupFlexLayout(parent)
		end
	end
	setImportantProperty(gui, "flex-basis", isImportant)
end

STYLE_HANDLERS["align-self"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "align-self", isImportant) then
		return
	end
	gui:SetAttribute("FlexAlignSelf", tostring(cleanValue):lower())
	local parent = gui.Parent
	if parent and parent:IsA("GuiObject") then
		local display = tostring(parent:GetAttribute("ComputedDisplay") or ""):lower()
		if display == "flex" or display == "inline-flex" then
			setupFlexLayout(parent)
		end
	end
	setImportantProperty(gui, "align-self", isImportant)
end

STYLE_HANDLERS["order"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "order", isImportant) then
		return
	end
	local num = tonumber(cleanValue)
	if num then
		gui.LayoutOrder = num
		local parent = gui.Parent
		if parent and parent:IsA("GuiObject") then
			local display = tostring(parent:GetAttribute("ComputedDisplay") or ""):lower()
			if display == "flex" or display == "inline-flex" then
				setupFlexLayout(parent)
			end
		end
		setImportantProperty(gui, "order", isImportant)
	else
		warnUnsupportedCssProperty("order", value)
	end
end

STYLE_HANDLERS["flex-flow"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "flex-flow", isImportant) then
		return
	end
	cleanValue = tostring(cleanValue)
	local dir = nil
	local wrap = nil
	for _, part in ipairs(splitTopLevelWhitespace(cleanValue)) do
		local lower = tostring(part):lower()
		if lower == "row" or lower == "row-reverse" or lower == "column" or lower == "column-reverse" then
			dir = lower
		elseif lower == "wrap" or lower == "nowrap" or lower == "wrap-reverse" then
			wrap = lower
		end
	end
	if dir then
		gui:SetAttribute("FlexDirection", dir)
	end
	if wrap then
		gui:SetAttribute("FlexWrap", wrap)
	end
	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display == "flex" or display == "inline-flex" then
		setupFlexLayout(gui)
	end
	setImportantProperty(gui, "flex-flow", isImportant)
end

STYLE_HANDLERS["justify-content"] = function(gui, value)
	local val = tostring(value):lower()
	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display == "grid" or display == "inline-grid" then
		gui:SetAttribute("GridJustifyContent", val)
		setupGridLayout(gui)
		return
	end
	if display == "flex" or display == "inline-flex" then
		gui:SetAttribute("FlexJustifyContent", val)
		setupFlexLayout(gui)
		return
	end

	local layout = gui:FindFirstChild("FlexLayout")
		or gui:FindFirstChildOfClass("UIListLayout")
	if not layout then
		warn("justify-content: no flex layout found on", gui:GetFullName())
		return
	end

	if val == "center" then
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	elseif val == "flex-end" then
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	elseif val == "flex-start" then
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	end
end

STYLE_HANDLERS["align-items"] = function(gui, value)
	local val = tostring(value):lower()
	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display == "grid" or display == "inline-grid" then
		gui:SetAttribute("GridAlignItems", val)
		setupGridLayout(gui)
		return
	end
	if display == "flex" or display == "inline-flex" then
		gui:SetAttribute("FlexAlignItems", val)
		setupFlexLayout(gui)
		return
	end

	local layout = gui:FindFirstChildWhichIsA("UIFlexContainer")
		or gui:FindFirstChildWhichIsA("UIListLayout")
		or gui:FindFirstChildWhichIsA("UIGridLayout")

	if not layout then
		layout = Instance.new("UIListLayout")
		layout.FillDirection = Enum.FillDirection.Vertical
		layout.Parent = gui
	end

	local alignmentMap = {
		["center"] = Enum.VerticalAlignment.Center,
		["flex-end"] = Enum.VerticalAlignment.Bottom,
		["flex-start"] = Enum.VerticalAlignment.Top,
		["stretch"] = Enum.VerticalAlignment.Center
	}

	local newAlignment = alignmentMap[val]
	if newAlignment then
		layout.VerticalAlignment = newAlignment
	else
		warn(("align-items: Unsupported value '%s'"):format(val))
	end
end

STYLE_HANDLERS["align-content"] = function(gui, value)
	local val = tostring(value):lower()
	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display == "grid" or display == "inline-grid" then
		gui:SetAttribute("GridAlignContent", val)
		setupGridLayout(gui)
		return
	end
	if display == "flex" or display == "inline-flex" then
		gui:SetAttribute("FlexAlignContent", val)
		setupFlexLayout(gui)
		return
	end
end

-- Transition support
STYLE_HANDLERS["transition"] = function(gui, value)
	local transition = parseTransition(value)

	-- Store transition info on the GUI for ComponentRegistry to use
	gui:SetAttribute("TransitionDuration", transition.duration)
	gui:SetAttribute("TransitionEasingStyle", transition.easingStyle.Name)
	gui:SetAttribute("TransitionEasingDirection", transition.easingDirection.Name)
	gui:SetAttribute("TransitionDelay", transition.delay)
	gui:SetAttribute("TransitionProperty", transition.property)
end

-- You may also want to add support for individual transition properties
STYLE_HANDLERS["transition-duration"] = function(gui, value)
	local timeValue = value:match("^([%d%.]+)s$")
	if timeValue then
		gui:SetAttribute("TransitionDuration", tonumber(timeValue))
	end
end

STYLE_HANDLERS["transition-timing-function"] = function(gui, value)
	local val = value:lower()
	local easingStyle = Enum.EasingStyle.Quad
	local easingDirection = Enum.EasingDirection.Out

	if val == "ease" then
		easingStyle = Enum.EasingStyle.Quad
		easingDirection = Enum.EasingDirection.Out
	elseif val == "ease-in" then
		easingStyle = Enum.EasingStyle.Quad
		easingDirection = Enum.EasingDirection.In
	elseif val == "ease-out" then
		easingStyle = Enum.EasingStyle.Quad
		easingDirection = Enum.EasingDirection.Out
	elseif val == "ease-in-out" then
		easingStyle = Enum.EasingStyle.Quad
		easingDirection = Enum.EasingDirection.InOut
	elseif val == "linear" then
		easingStyle = Enum.EasingStyle.Linear
		easingDirection = Enum.EasingDirection.InOut
	end

	gui:SetAttribute("TransitionEasingStyle", easingStyle.Name)
	gui:SetAttribute("TransitionEasingDirection", easingDirection.Name)
end

STYLE_HANDLERS["transition-delay"] = function(gui, value)
	local timeValue = value:match("^([%d%.]+)s$")
	if timeValue then
		gui:SetAttribute("TransitionDelay", tonumber(timeValue))
	end
end

STYLE_HANDLERS["transition-property"] = function(gui, value)
	gui:SetAttribute("TransitionProperty", value:lower())
end

STYLE_HANDLERS["animation"] = function(gui, value)
	gui:SetAttribute("Animation", tostring(value))
end

STYLE_HANDLERS["animation-delay"] = function(gui, value)
	gui:SetAttribute("AnimationDelay", tostring(value))
end

STYLE_HANDLERS["animation-duration"] = function(gui, value)
	gui:SetAttribute("AnimationDuration", tostring(value))
end

STYLE_HANDLERS["animation-direction"] = function(gui, value)
	gui:SetAttribute("AnimationDirection", tostring(value))
end

STYLE_HANDLERS["position"] = function(gui, value)
	local val = tostring(value):lower()
	if val == "relative" then
		-- Relative positioning - no direct Roblox equivalent, but we can note it
		gui:SetAttribute("Position", "relative")
	elseif val == "absolute" then
		-- Absolute positioning
		gui:SetAttribute("Position", "absolute")
	elseif val == "fixed" then
		gui:SetAttribute("Position", "fixed")
	elseif val == "sticky" then
		gui:SetAttribute("Position", "sticky")
	elseif val == "static" then
		gui:SetAttribute("Position", "static")
	else
		warnUnsupportedCssProperty("position", value)
	end
end

STYLE_HANDLERS["overflow"] = function(gui, value)
	local val = tostring(value):lower()
	gui:SetAttribute("OverflowX", val)
	gui:SetAttribute("OverflowY", val)
	if val == "hidden" then
		gui.ClipsDescendants = true
	elseif val == "visible" then
		gui.ClipsDescendants = false
	elseif val == "scroll" or val == "auto" then
		-- Convert to ScrollingFrame if it's a Frame
		if gui:IsA("Frame") then
			gui.ClipsDescendants = true
			-- You might want to create a ScrollingFrame wrapper here
			gui:SetAttribute("ScrollEnabled", true)
		end
	else
		warnUnsupportedCssProperty("overflow", value)
	end
end

STYLE_HANDLERS["overflow-x"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "overflow-x", isImportant) then
		return
	end

	local val = cleanValue:lower()
	gui:SetAttribute("OverflowX", val)
	if val == "hidden" then
		gui.ClipsDescendants = true
	elseif val == "visible" then
		if tostring(gui:GetAttribute("OverflowY") or ""):lower() ~= "hidden" then
			gui.ClipsDescendants = false
		end
	elseif val == "scroll" or val == "auto" then
		gui.ClipsDescendants = true
	else
		warnUnsupportedCssProperty("overflow-x", value)
	end

	setImportantProperty(gui, "overflow-x", isImportant)
end

STYLE_HANDLERS["text-shadow"] = function(gui, value)
	if not (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) then
		return
	end

	local function clearShadowState()
		local state = TEXT_SHADOW_STATE[gui]
		if state then
			for _, connection in ipairs(state.connections) do
				connection:Disconnect()
				unregisterConnection(gui, connection)
			end
			for _, shadow in ipairs(state.shadows) do
				if shadow and shadow.Parent then
					shadow:Destroy()
				end
			end
			TEXT_SHADOW_STATE[gui] = nil
		else
			for _, child in ipairs(gui:GetChildren()) do
				if child.Name:match("^TextShadow") then
					child:Destroy()
				end
			end
		end
	end

	local rawValue = tostring(value or ""):lower()
	if rawValue == "none" or rawValue == "" then
		clearShadowState()
		return
	end

	local shadows = splitTopLevel(rawValue, ",")
	clearShadowState()

	local state = { shadows = {}, connections = {} }
	TEXT_SHADOW_STATE[gui] = state

	local baseFontSize = gui.TextSize > 0 and gui.TextSize or 16
	local shadowIndex = 1

	local function parseLength(token)
		local num, unit = tostring(token):match("^([%-%d%.]+)([%w%%]*)$")
		num = tonumber(num)
		if not num then
			return nil
		end
		if unit == "" or unit == "px" then
			return num
		elseif unit == "em" then
			return num * baseFontSize
		elseif unit == "rem" then
			return num * 16
		end
		return num
	end

	for _, shadowValue in ipairs(shadows) do
		local tokens = splitTopLevelWhitespace(shadowValue)
		local lengths = {}
		local colorTokens = {}

		for _, token in ipairs(tokens) do
			if token:match("^[%-%d%.]+[%w%%]*$") and parseLength(token) then
				table.insert(lengths, token)
			else
				table.insert(colorTokens, token)
			end
		end

		local xOffset = parseLength(lengths[1] or "0") or 0
		local yOffset = parseLength(lengths[2] or "0") or 0
		local blur = parseLength(lengths[3] or "0") or 0
		local colorToken = #colorTokens > 0 and table.concat(colorTokens, " ") or "black"
		local color, transparency = parseColorAndAlpha(colorToken)

		local shadow = Instance.new("TextLabel")
		shadow.Name = "TextShadow" .. tostring(shadowIndex)
		shadow.BackgroundTransparency = 1
		shadow.Text = gui.Text
		shadow.TextSize = gui.TextSize
		shadow.Font = gui.Font
		shadow.FontFace = gui.FontFace
		shadow.RichText = gui.RichText
		shadow.TextWrapped = gui.TextWrapped
		shadow.TextXAlignment = gui.TextXAlignment
		shadow.TextYAlignment = gui.TextYAlignment
		shadow.TextColor3 = color
		local baseTransparency = gui.TextTransparency or 0
		shadow.TextTransparency = math.clamp(baseTransparency + transparency + (blur / 24), 0, 1)
		shadow.Visible = gui.Visible
		shadow.AnchorPoint = Vector2.new(0, 0)
		shadow.Position = UDim2.new(0, xOffset, 0, yOffset)
		shadow.Size = UDim2.new(1, 0, 1, 0)
		shadow.ZIndex = math.max(0, gui.ZIndex - 1)
		shadow.Parent = gui
		table.insert(state.shadows, shadow)
		shadowIndex += 1

		local function syncShadow()
			if not shadow.Parent then
				return
			end
			shadow.Text = gui.Text
			shadow.TextSize = gui.TextSize
			shadow.Font = gui.Font
			shadow.FontFace = gui.FontFace
			shadow.RichText = gui.RichText
			shadow.TextWrapped = gui.TextWrapped
			shadow.TextXAlignment = gui.TextXAlignment
			shadow.TextYAlignment = gui.TextYAlignment
			shadow.ZIndex = math.max(0, gui.ZIndex - 1)
			shadow.Visible = gui.Visible
			shadow.TextTransparency = math.clamp((gui.TextTransparency or 0) + transparency + (blur / 24), 0, 1)
		end

		local function trackConnection(connection)
			registerConnection(gui, connection)
			table.insert(state.connections, connection)
		end

		trackConnection(gui:GetPropertyChangedSignal("Text"):Connect(syncShadow))
		trackConnection(gui:GetPropertyChangedSignal("TextSize"):Connect(syncShadow))
		trackConnection(gui:GetPropertyChangedSignal("Font"):Connect(syncShadow))
		trackConnection(gui:GetPropertyChangedSignal("FontFace"):Connect(syncShadow))
		trackConnection(gui:GetPropertyChangedSignal("RichText"):Connect(syncShadow))
		trackConnection(gui:GetPropertyChangedSignal("TextWrapped"):Connect(syncShadow))
		trackConnection(gui:GetPropertyChangedSignal("TextXAlignment"):Connect(syncShadow))
		trackConnection(gui:GetPropertyChangedSignal("TextYAlignment"):Connect(syncShadow))
		trackConnection(gui:GetPropertyChangedSignal("ZIndex"):Connect(syncShadow))
		trackConnection(gui:GetPropertyChangedSignal("Visible"):Connect(syncShadow))
		trackConnection(gui:GetPropertyChangedSignal("TextTransparency"):Connect(syncShadow))
		syncShadow()
	end
end

STYLE_HANDLERS["letter-spacing"] = function(gui, value)
	if not (gui:IsA("TextLabel") or gui:IsA("TextButton")) then
		return
	end
	local cleanValue = tostring(value or "")
	local baseFontSize = gui.TextSize > 0 and gui.TextSize or 16
	local px = parseDimension(cleanValue, gui, gui.Parent, "x", false, baseFontSize)
	if type(px) ~= "number" then
		warnUnsupportedCssProperty("letter-spacing", value)
		return
	end

	gui:SetAttribute("LetterSpacing", cleanValue)

	local function clearSpacing(restoreText)
		local state = LETTER_SPACING_STATE[gui]
		if not state then
			return
		end
		if restoreText and state.rawText ~= nil then
			state.updating = true
			gui.Text = state.rawText
			state.updating = false
		end
		if state.connections then
			for _, connection in ipairs(state.connections) do
				connection:Disconnect()
				unregisterConnection(gui, connection)
			end
		end
		if state.container and state.container.Parent then
			state.container:Destroy()
		end
		LETTER_SPACING_STATE[gui] = nil
	end

	if px <= 0.001 then
		clearSpacing(true)
		return
	end

	local state = LETTER_SPACING_STATE[gui]
	if not state then
		state = { updating = false }
		LETTER_SPACING_STATE[gui] = state
	end

	local function trackConnection(connection)
		registerConnection(gui, connection)
		state.connections = state.connections or {}
		table.insert(state.connections, connection)
	end

	local function insertSpacingPlain(text, token)
		if text == "" or token == "" then
			return text
		end
		local out = {}
		local first = true
		for _, codepoint in utf8.codes(text) do
			local ch = utf8.char(codepoint)
			if first then
				out[#out + 1] = ch
				first = false
			else
				out[#out + 1] = token
				out[#out + 1] = ch
			end
		end
		return table.concat(out)
	end

	local function insertSpacingRichText(text, token)
		local out = {}
		local index = 1
		while index <= #text do
			local startTag, endTag = text:find("<[^>]+>", index)
			if startTag then
				if startTag > index then
					out[#out + 1] = insertSpacingPlain(text:sub(index, startTag - 1), token)
				end
				out[#out + 1] = text:sub(startTag, endTag)
				index = endTag + 1
			else
				out[#out + 1] = insertSpacingPlain(text:sub(index), token)
				break
			end
		end
		return table.concat(out)
	end

	local function buildSpacingToken()
		local textSize = gui.TextSize > 0 and gui.TextSize or 16
		local hairSpace = utf8.char(0x200A)
		local measureWidth
		local function safeMeasure(str)
			local ok, bounds = pcall(TextService.GetTextSize, TextService, str, textSize, gui.Font, Vector2.new(1000, 1000))
			if ok and bounds then
				return bounds.X
			end
			return nil
		end

		measureWidth = safeMeasure(hairSpace)
		if not measureWidth or measureWidth <= 0 then
			local spaceWidth = safeMeasure(" ")
			if spaceWidth and spaceWidth > 0 then
				measureWidth = spaceWidth / 4
			else
				measureWidth = textSize * 0.08
			end
		end

		local count = math.max(1, math.floor((px / measureWidth) + 0.5))
		if count > 12 then
			count = 12
		end
		return string.rep(hairSpace, count)
	end

	local function applySpacing(text, token)
		if gui.RichText then
			return insertSpacingRichText(text, token)
		end
		return insertSpacingPlain(text, token)
	end

	local function rebuild()
		if state.updating then
			return
		end
		state.updating = true

		local currentText = gui.Text or ""
		local rawText = currentText
		if state.appliedText and currentText == state.appliedText and state.rawText ~= nil then
			rawText = state.rawText
		else
			state.rawText = currentText
		end

		if rawText == "" then
			state.updating = false
			return
		end

		if state.spacingToken == nil
			or state.spacingPx ~= px
			or state.spacingFont ~= gui.Font
			or state.spacingSize ~= gui.TextSize then
			state.spacingPx = px
			state.spacingFont = gui.Font
			state.spacingSize = gui.TextSize
			state.spacingToken = buildSpacingToken()
		end

		local spacedText = applySpacing(rawText, state.spacingToken or "")
		state.appliedText = spacedText
		gui.Text = spacedText
		state.updating = false
	end

	if not state.connectionsBound then
		state.connectionsBound = true

		trackConnection(gui:GetPropertyChangedSignal("Text"):Connect(function()
			if state.updating then
				return
			end
			if state.appliedText and gui.Text == state.appliedText then
				return
			end
			state.rawText = gui.Text
			rebuild()
		end))
		trackConnection(gui:GetPropertyChangedSignal("TextSize"):Connect(rebuild))
		trackConnection(gui:GetPropertyChangedSignal("Font"):Connect(rebuild))
		trackConnection(gui:GetPropertyChangedSignal("FontFace"):Connect(rebuild))
		trackConnection(gui:GetPropertyChangedSignal("RichText"):Connect(rebuild))
	end

	rebuild()
end

STYLE_HANDLERS["word-break"] = function(gui, value)
	if not (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) then
		return
	end

	local val = tostring(value):lower()
	if val == "break-all" or val == "break-word" then
		gui.TextWrapped = true
		gui:SetAttribute("WordBreak", val)
	elseif val == "normal" then
		gui:SetAttribute("WordBreak", "normal")
	end
end

STYLE_HANDLERS["white-space"] = function(gui, value)
	if not (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) then
		return
	end

	local val = tostring(value):lower()
	if val == "nowrap" then
		gui.TextWrapped = false
	elseif val == "pre" then
		gui.TextWrapped = false
	elseif val == "pre-line" then
		gui.TextWrapped = true
	elseif val == "pre-wrap" then
		gui.TextWrapped = true
	else
		gui.TextWrapped = true
	end
end

STYLE_HANDLERS["gap"] = function(gui, value)
	-- CSS gap property for flexbox/grid layouts
	local cleanValue, isImportant = parseCssValue(value)
	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display == "grid" or display == "inline-grid" then
		if not canApplyStyle(gui, "gap", isImportant) then
			return
		end
		gui:SetAttribute("GridGap", tostring(cleanValue))
		setupGridLayout(gui)
		setImportantProperty(gui, "gap", isImportant)
		return
	end
	if display == "flex" or display == "inline-flex" then
		if not canApplyStyle(gui, "gap", isImportant) then
			return
		end
		gui:SetAttribute("FlexGap", tostring(cleanValue))
		setupFlexLayout(gui)
		setImportantProperty(gui, "gap", isImportant)
		return
	end

	local px = tonumber(tostring(cleanValue):match("^(%d+%.?%d*)px$"))
	if px == nil and tostring(cleanValue) == "0" then
		px = 0
	end
	if not canApplyStyle(gui, "gap", isImportant) then
		return -- Skip if property is already set with higher priority
	end
	
	if not px then
		warn("HTMLToRoblox: Only 'px' units supported for gap.")
		return
	end

	-- Apply as padding to UIListLayout
	local layout = gui:FindFirstChildOfClass("UIListLayout")
	if layout then
		layout.Padding = UDim.new(0, px)
	else
		-- Store for when layout is created
		gui:SetAttribute("Gap", px)
	end
	
	setImportantProperty(gui, "gap", isImportant)
end

STYLE_HANDLERS["row-gap"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display == "grid" or display == "inline-grid" then
		if not canApplyStyle(gui, "row-gap", isImportant) then
			return
		end
		gui:SetAttribute("GridRowGap", tostring(cleanValue))
		setupGridLayout(gui)
		setImportantProperty(gui, "row-gap", isImportant)
		return
	end
	if display == "flex" or display == "inline-flex" then
		if not canApplyStyle(gui, "row-gap", isImportant) then
			return
		end
		gui:SetAttribute("FlexRowGap", tostring(cleanValue))
		setupFlexLayout(gui)
		setImportantProperty(gui, "row-gap", isImportant)
		return
	end
end

STYLE_HANDLERS["column-gap"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display == "grid" or display == "inline-grid" then
		if not canApplyStyle(gui, "column-gap", isImportant) then
			return
		end
		gui:SetAttribute("GridColumnGap", tostring(cleanValue))
		setupGridLayout(gui)
		setImportantProperty(gui, "column-gap", isImportant)
		return
	end
	if display == "flex" or display == "inline-flex" then
		if not canApplyStyle(gui, "column-gap", isImportant) then
			return
		end
		gui:SetAttribute("FlexColumnGap", tostring(cleanValue))
		setupFlexLayout(gui)
		setImportantProperty(gui, "column-gap", isImportant)
		return
	end
end

STYLE_HANDLERS["grid-row-gap"] = STYLE_HANDLERS["row-gap"]
STYLE_HANDLERS["grid-column-gap"] = STYLE_HANDLERS["column-gap"]

STYLE_HANDLERS["grid-template-columns"] = function(gui, value)
	gui:SetAttribute("GridTemplateColumns", tostring(value))
	setupGridLayout(gui)
end

STYLE_HANDLERS["grid-template-rows"] = function(gui, value)
	gui:SetAttribute("GridTemplateRows", tostring(value))
	setupGridLayout(gui)
end

STYLE_HANDLERS["grid-auto-columns"] = function(gui, value)
	gui:SetAttribute("GridAutoColumns", tostring(value))
	setupGridLayout(gui)
end

STYLE_HANDLERS["grid-auto-rows"] = function(gui, value)
	gui:SetAttribute("GridAutoRows", tostring(value))
	setupGridLayout(gui)
end

STYLE_HANDLERS["grid-auto-flow"] = function(gui, value)
	gui:SetAttribute("GridAutoFlow", tostring(value))
	setupGridLayout(gui)
end

STYLE_HANDLERS["grid-column"] = function(gui, value)
	gui:SetAttribute("GridColumn", tostring(value))
	local parent = gui.Parent
	if parent and (tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "grid" or tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "inline-grid") then
		setupGridLayout(parent)
	end
end

STYLE_HANDLERS["grid-row"] = function(gui, value)
	gui:SetAttribute("GridRow", tostring(value))
	local parent = gui.Parent
	if parent and (tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "grid" or tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "inline-grid") then
		setupGridLayout(parent)
	end
end

STYLE_HANDLERS["grid-column-start"] = function(gui, value)
	gui:SetAttribute("GridColumnStart", tostring(value))
	local parent = gui.Parent
	if parent and (tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "grid" or tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "inline-grid") then
		setupGridLayout(parent)
	end
end

STYLE_HANDLERS["grid-column-end"] = function(gui, value)
	gui:SetAttribute("GridColumnEnd", tostring(value))
	local parent = gui.Parent
	if parent and (tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "grid" or tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "inline-grid") then
		setupGridLayout(parent)
	end
end

STYLE_HANDLERS["grid-row-start"] = function(gui, value)
	gui:SetAttribute("GridRowStart", tostring(value))
	local parent = gui.Parent
	if parent and (tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "grid" or tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "inline-grid") then
		setupGridLayout(parent)
	end
end

STYLE_HANDLERS["grid-row-end"] = function(gui, value)
	gui:SetAttribute("GridRowEnd", tostring(value))
	local parent = gui.Parent
	if parent and (tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "grid" or tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "inline-grid") then
		setupGridLayout(parent)
	end
end

STYLE_HANDLERS["justify-items"] = function(gui, value)
	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display ~= "grid" and display ~= "inline-grid" then
		return
	end
	gui:SetAttribute("GridJustifyItems", tostring(value))
	setupGridLayout(gui)
end

STYLE_HANDLERS["align-content"] = function(gui, value)
	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display ~= "grid" and display ~= "inline-grid" then
		return
	end
	gui:SetAttribute("GridAlignContent", tostring(value))
	setupGridLayout(gui)
end

STYLE_HANDLERS["justify-self"] = function(gui, value)
	gui:SetAttribute("GridJustifySelf", tostring(value))
	local parent = gui.Parent
	if parent and (tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "grid" or tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "inline-grid") then
		setupGridLayout(parent)
	end
end

STYLE_HANDLERS["align-self"] = function(gui, value)
	gui:SetAttribute("GridAlignSelf", tostring(value))
	local parent = gui.Parent
	if parent and (tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "grid" or tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "inline-grid") then
		setupGridLayout(parent)
	end
end

STYLE_HANDLERS["place-items"] = function(gui, value)
	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display ~= "grid" and display ~= "inline-grid" then
		return
	end
	local parts = splitTopLevelWhitespace(tostring(value))
	local align = parts[1]
	local justify = parts[2] or parts[1]
	if align then
		gui:SetAttribute("GridAlignItems", align)
	end
	if justify then
		gui:SetAttribute("GridJustifyItems", justify)
	end
	setupGridLayout(gui)
end

STYLE_HANDLERS["place-content"] = function(gui, value)
	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display ~= "grid" and display ~= "inline-grid" then
		return
	end
	local parts = splitTopLevelWhitespace(tostring(value))
	local align = parts[1]
	local justify = parts[2] or parts[1]
	if align then
		gui:SetAttribute("GridAlignContent", align)
	end
	if justify then
		gui:SetAttribute("GridJustifyContent", justify)
	end
	setupGridLayout(gui)
end

STYLE_HANDLERS["place-self"] = function(gui, value)
	local parts = splitTopLevelWhitespace(tostring(value))
	local align = parts[1]
	local justify = parts[2] or parts[1]
	if align then
		gui:SetAttribute("GridAlignSelf", align)
	end
	if justify then
		gui:SetAttribute("GridJustifySelf", justify)
	end
	local parent = gui.Parent
	if parent and (tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "grid" or tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() == "inline-grid") then
		setupGridLayout(parent)
	end
end

STYLE_HANDLERS["list-style"] = function(gui, value)
	local val = tostring(value):lower()
	if val == "none" then
		-- Remove bullets/numbers from list items
		gui:SetAttribute("ListStyle", "none")
		-- Find and hide bullet/number elements
		for _, child in ipairs(gui:GetDescendants()) do
			if child.Name == "Bullet" and child:IsA("TextLabel") then
				child.Visible = false
			end
		end
	elseif val:find("disc") or val:find("circle") or val:find("square") then
		gui:SetAttribute("ListStyle", val)
	elseif val:find("decimal") or val:find("lower-alpha") or val:find("upper-alpha") then
		gui:SetAttribute("ListStyle", val)
	end
end

STYLE_HANDLERS["flex-wrap"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "flex-wrap", isImportant) then
		return
	end
	local val = tostring(cleanValue):lower()
	gui:SetAttribute("FlexWrap", val)

	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display == "flex" or display == "inline-flex" then
		setupFlexLayout(gui)
		return
	end

	local layout = gui:FindFirstChildOfClass("UIListLayout")
	if not layout then
		warn("flex-wrap: no flex layout found on", gui:GetFullName())
		return
	end

	if val == "wrap" then
		layout.Wraps = true
	elseif val == "nowrap" then
		layout.Wraps = false
	end
	setImportantProperty(gui, "flex-wrap", isImportant)
end

STYLE_HANDLERS["cursor"] = function(gui, value)
	-- Roblox doesn't have cursor control, but we can store the intent
	gui:SetAttribute("Cursor", value)
	-- Note: This is primarily for web compatibility
end

STYLE_HANDLERS["transform"] = function(gui, value)
	-- Parse a practical subset: translate(), translateX/Y(), rotate(), scale(), scaleX(), scaleY().
	local val = tostring(value):lower()

	local basePos = gui.Position
	local baseSize = gui.Size
	local offsetX = 0
	local offsetY = 0
	local rotateDeg = nil
	local scaleX = 1
	local scaleY = 1

	local translateXValue = val:match("translatex%(%s*([%-%d%.]+)px%s*%)")
	if translateXValue then
		offsetX += tonumber(translateXValue) or 0
	end

	local translateYValue = val:match("translatey%(%s*([%-%d%.]+)px%s*%)")
	if translateYValue then
		offsetY += tonumber(translateYValue) or 0
	end

	local translateXYX, translateXYY = val:match("translate%(%s*([%-%d%.]+)px%s*[, ]+%s*([%-%d%.]+)px%s*%)")
	if translateXYX and translateXYY then
		offsetX += tonumber(translateXYX) or 0
		offsetY += tonumber(translateXYY) or 0
	end

	local scaleBoth = val:match("scale%(%s*([%-%d%.]+)%s*%)")
	if scaleBoth then
		local parsed = tonumber(scaleBoth)
		if parsed then
			scaleX = parsed
			scaleY = parsed
		end
	end

	local scaleXOnly = val:match("scalex%(%s*([%-%d%.]+)%s*%)")
	if scaleXOnly then
		scaleX = tonumber(scaleXOnly) or scaleX
	end

	local scaleYOnly = val:match("scaley%(%s*([%-%d%.]+)%s*%)")
	if scaleYOnly then
		scaleY = tonumber(scaleYOnly) or scaleY
	end

	local rotation = val:match("rotate%(%s*([%-%d%.]+)deg%s*%)")
	if rotation then
		rotateDeg = tonumber(rotation)
	end

	gui.Position = UDim2.new(
		basePos.X.Scale,
		basePos.X.Offset + offsetX,
		basePos.Y.Scale,
		basePos.Y.Offset + offsetY
	)

	gui.Size = UDim2.new(
		baseSize.X.Scale * scaleX,
		math.floor(baseSize.X.Offset * scaleX + 0.5),
		baseSize.Y.Scale * scaleY,
		math.floor(baseSize.Y.Offset * scaleY + 0.5)
	)

	if rotateDeg then
		gui.Rotation = rotateDeg
	end

	gui:SetAttribute("Transform", value)
end

STYLE_HANDLERS["transform-origin"] = function(gui, value)
	gui:SetAttribute("TransformOrigin", tostring(value))
end

STYLE_HANDLERS["backdrop-filter"] = function(gui, value)
	gui:SetAttribute("BackdropFilter", tostring(value))
end

STYLE_HANDLERS["-webkit-backdrop-filter"] = STYLE_HANDLERS["backdrop-filter"]

STYLE_HANDLERS["filter"] = function(gui, value)
	gui:SetAttribute("Filter", tostring(value))
end

STYLE_HANDLERS["background-clip"] = function(gui, value)
	gui:SetAttribute("BackgroundClip", tostring(value))
	if isTextGui(gui) and tostring(value):lower():find("text", 1, true) then
		clearTextGradientBackground(gui)
		gui.BackgroundTransparency = 1
	end
end

STYLE_HANDLERS["-webkit-background-clip"] = STYLE_HANDLERS["background-clip"]

STYLE_HANDLERS["-webkit-text-fill-color"] = function(gui, value)
	if not (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) then
		return
	end

	local clipMode = tostring(gui:GetAttribute("BackgroundClip") or ""):lower()
	local clipText = clipMode:find("text", 1, true) ~= nil
	local raw = tostring(value):lower():gsub("%s+", "")
	if clipText and raw == "transparent" then
		-- For gradient text, keep glyphs visible so UIGradient can tint text.
		gui.TextColor3 = Color3.new(1, 1, 1)
		gui.TextTransparency = 0
		return
	end

	local color, transparency = parseColorAndAlpha(value)
	if color then
		gui.TextColor3 = color
		gui.TextTransparency = transparency
	end
end

STYLE_HANDLERS["border-color"] = function(gui, value)
	local stroke = gui:FindFirstChildOfClass("UIStroke")
	if not stroke then
		stroke = Instance.new("UIStroke")
		stroke.Parent = gui
		stroke.Thickness = 1 -- Default thickness
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end

	local color, transparency = parseColorAndAlpha(value)
	if color then
		stroke.Color = color
		stroke.Transparency = transparency
	end

	local borderStyle = gui:GetAttribute("BorderStyle")
	if borderStyle == "dashed" or borderStyle == "dotted" then
		applyDashedBorder(gui, borderStyle)
	end
end

STYLE_HANDLERS["visibility"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "visibility", isImportant) then
		return -- Skip if property is already set with higher priority
	end
	
	local val = cleanValue:lower()
	if val == "hidden" then
		gui.Visible = false
	elseif val == "visible" then
		gui.Visible = true
	else
		warnUnsupportedCssProperty("visibility", value)
	end
	
	setImportantProperty(gui, "visibility", isImportant)
end

STYLE_HANDLERS["vertical-align"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "vertical-align", isImportant) then
		return -- Skip if property is already set with higher priority
	end
	
	local val = cleanValue:lower()
	gui:SetAttribute("VerticalAlign", val)
	
	-- Try to apply to text elements
	if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
		if val == "top" then
			gui.TextYAlignment = Enum.TextYAlignment.Top
		elseif val == "middle" or val == "center" then
			gui.TextYAlignment = Enum.TextYAlignment.Center
		elseif val == "bottom" then
			gui.TextYAlignment = Enum.TextYAlignment.Bottom
		elseif val == "baseline" then
			gui.TextYAlignment = Enum.TextYAlignment.Top  -- Approximate baseline
		end
	end
	
	setImportantProperty(gui, "vertical-align", isImportant)
end

STYLE_HANDLERS["line-height"] = function(gui, value)
	if not (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) then
		return
	end
	
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "line-height", isImportant) then
		return -- Skip if property is already set with higher priority
	end

	local normalized = tostring(cleanValue):lower()
	if normalized == "normal" then
		gui.LineHeight = 1.2
		setImportantProperty(gui, "line-height", isImportant)
		return
	end
	
	gui:SetAttribute("LineHeight", cleanValue)
	
	local currentSize = gui.TextSize > 0 and gui.TextSize or 14
	local num, unit = tostring(cleanValue):match("^([%d%.]+)([%a%%]*)$")
	if num then
		num = tonumber(num)
	end

	local ratio = nil
	if num then
		if unit == "" then
			ratio = num
		elseif unit == "%" then
			ratio = num / 100
		else
			local px = parseDimension(cleanValue, gui, gui.Parent, "y", false, currentSize)
			if type(px) == "number" and currentSize > 0 then
				ratio = px / currentSize
			end
		end
	end

	if ratio then
		local ok = pcall(function()
			gui.LineHeight = ratio
		end)
		if not ok then
			gui.TextSize = math.floor(currentSize * ratio)
		end
	end
	
	setImportantProperty(gui, "line-height", isImportant)
end

STYLE_HANDLERS["outline"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "outline", isImportant) then
		return -- Skip if property is already set with higher priority
	end
	
	local val = cleanValue:lower()
	if val == "none" or val == "0" then
		local stroke = gui:FindFirstChild("OutlineStroke")
		if stroke then
			stroke:Destroy()
		end
	end
	
	setImportantProperty(gui, "outline", isImportant)
end

STYLE_HANDLERS["z-index"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "z-index", isImportant) then
		return -- Skip if property is already set with higher priority
	end
	
	local num = tonumber(cleanValue)
	if num then
		gui.ZIndex = math.max(0, num)
		local gradientBackground = gui:FindFirstChild(GRADIENT_BG_NAME)
		if gradientBackground and gradientBackground:IsA("Frame") then
			gradientBackground.ZIndex = math.max(0, gui.ZIndex - 1)
		end
		setImportantProperty(gui, "z-index", isImportant)
	else
		warnUnsupportedCssProperty("z-index", value)
	end
end

STYLE_HANDLERS["border-width"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "border-width", isImportant) then
		return -- Skip if property is already set with higher priority
	end

	local val = cleanValue:lower()
	if val == "none" or val == "0" or val == "0px" then
		local stroke = gui:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Thickness = 0
		end
		clearDashedBorder(gui)
	else
		local px, _ = parsePx(cleanValue) -- We already parsed !important in cleanValue
		if px ~= nil then
			local stroke = gui:FindFirstChildOfClass("UIStroke")
			if not stroke then
				stroke = Instance.new("UIStroke")
				stroke.Parent = gui
				stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			end
			stroke.Thickness = px
		else
			warnUnsupportedCssProperty("border-width", value)
		end
	end

	local borderStyle = gui:GetAttribute("BorderStyle")
	if borderStyle == "dashed" or borderStyle == "dotted" then
		applyDashedBorder(gui, borderStyle)
	end
	
	setImportantProperty(gui, "border-width", isImportant)
	applyCssSizing(gui)
	queueFlexLayoutSelfAndParent(gui)
end

STYLE_HANDLERS["border-style"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "border-style", isImportant) then
		return
	end

	local style = tostring(cleanValue):lower()
	gui:SetAttribute("BorderStyle", style)

	local stroke = gui:FindFirstChildOfClass("UIStroke")
	if not stroke then
		stroke = Instance.new("UIStroke")
		stroke.Parent = gui
		stroke.Thickness = 1
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end

	if style == "none" or style == "hidden" then
		stroke.Thickness = 0
		stroke.Enabled = false
		clearDashedBorder(gui)
	elseif style == "dashed" or style == "dotted" then
		stroke.Enabled = false
		applyDashedBorder(gui, style)
	else
		stroke.Enabled = true
		clearDashedBorder(gui)
	end

	setImportantProperty(gui, "border-style", isImportant)
end

STYLE_HANDLERS["border-top"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "border-top", isImportant) then
		return
	end

	local parsed = parseBorderShorthandValue(cleanValue)
	if not parsed then
		warnUnsupportedCssProperty("border-top", value)
		return
	end

	if parsed.style ~= "solid" and parsed.style ~= "none" and parsed.style ~= "hidden" then
		-- Fallback to full border rendering for complex styles.
		STYLE_HANDLERS["border"](gui, cleanValue)
		setImportantProperty(gui, "border-top", isImportant)
		return
	end

	if parsed.style == "none" or parsed.style == "hidden" or parsed.width <= 0 then
		applyEdgeBorder(gui, "top", 0, nil, nil)
	else
		local color, transparency = parseColorAndAlpha(parsed.color or "black")
		applyEdgeBorder(gui, "top", parsed.width, color, transparency)
	end

	setImportantProperty(gui, "border-top", isImportant)
end

STYLE_HANDLERS["border-bottom"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "border-bottom", isImportant) then
		return
	end

	local parsed = parseBorderShorthandValue(cleanValue)
	if not parsed then
		warnUnsupportedCssProperty("border-bottom", value)
		return
	end

	if parsed.style ~= "solid" and parsed.style ~= "none" and parsed.style ~= "hidden" then
		-- Fallback to full border rendering for complex styles.
		STYLE_HANDLERS["border"](gui, cleanValue)
		setImportantProperty(gui, "border-bottom", isImportant)
		return
	end

	if parsed.style == "none" or parsed.style == "hidden" or parsed.width <= 0 then
		applyEdgeBorder(gui, "bottom", 0, nil, nil)
	else
		local color, transparency = parseColorAndAlpha(parsed.color or "black")
		applyEdgeBorder(gui, "bottom", parsed.width, color, transparency)
	end

	setImportantProperty(gui, "border-bottom", isImportant)
end

STYLE_HANDLERS["overflow-y"] = function(gui, value)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "overflow-y", isImportant) then
		return
	end
	
	local val = cleanValue:lower()
	gui:SetAttribute("OverflowY", val)
	if val == "scroll" or val == "auto" then
		-- Enable scrolling for supported GUI objects
		if gui:IsA("ScrollingFrame") then
			gui.ScrollingEnabled = true
			gui.ScrollBarImageTransparency = 0.5
		elseif gui:IsA("Frame") then
			-- Convert Frame to ScrollingFrame if it needs scrolling
			local scrollFrame = Instance.new("ScrollingFrame")
			scrollFrame.Size = gui.Size
			scrollFrame.Position = gui.Position
			scrollFrame.BackgroundColor3 = gui.BackgroundColor3
			scrollFrame.BackgroundTransparency = gui.BackgroundTransparency
			scrollFrame.BorderSizePixel = gui.BorderSizePixel
			scrollFrame.ScrollingEnabled = true
			scrollFrame.ScrollBarImageTransparency = 0.5
			scrollFrame.Parent = gui.Parent
			
			-- Move children to the scroll frame
			for _, child in pairs(gui:GetChildren()) do
				child.Parent = scrollFrame
			end
			
			gui:Destroy()
		end
	elseif val == "hidden" then
		gui.ClipsDescendants = true
	elseif val == "visible" then
		if tostring(gui:GetAttribute("OverflowX") or ""):lower() ~= "hidden" then
			gui.ClipsDescendants = false
		end
	end
	
	setImportantProperty(gui, "overflow-y", isImportant)
end

STYLE_HANDLERS["left"] = function(gui, value, parent)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "left", isImportant) then
		return
	end
	
	local pixels, err = parseDimension(cleanValue, gui, parent, "x", true)
	if pixels == "auto" then
		-- Auto positioning - let layout handle it
		setImportantProperty(gui, "left", isImportant)
		return
	elseif pixels ~= nil then
		if type(pixels) == "number" then
			-- Pixel value - use offset
			-- Check if element is absolutely positioned and needs padding compensation
			local paddingOffset = 0
			if gui:GetAttribute("Position") == "absolute" and parent then
				-- If parent is a Folder (for absolute positioning), get padding from grandparent
				local paddingContainer = parent:IsA("Folder") and parent.Parent or parent
				local uiPadding = paddingContainer and paddingContainer:FindFirstChildOfClass("UIPadding")
				if uiPadding and uiPadding.PaddingLeft then
					-- Compensate for parent's left padding (subtract to move further left)
					paddingOffset = -uiPadding.PaddingLeft.Offset
				end
			end
			gui.Position = UDim2.new(0, pixels + paddingOffset, gui.Position.Y.Scale, gui.Position.Y.Offset)
		elseif type(pixels) == "table" and pixels.scale then
			-- Scale value (percentage) - use scale
			gui.Position = UDim2.new(pixels.scale, 0, gui.Position.Y.Scale, gui.Position.Y.Offset)
		end
		setImportantProperty(gui, "left", isImportant)
	else
		warnUnsupportedCssProperty("left", value)
	end
end

STYLE_HANDLERS["top"] = function(gui, value, parent)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "top", isImportant) then
		return
	end
	
	local pixels, err, important = parseDimension(cleanValue, gui, parent, "y", true)
	if pixels == "auto" then
		-- Auto positioning - let layout handle it
		setImportantProperty(gui, "top", isImportant)
		return
	elseif pixels ~= nil and type(pixels) == "number" then
		-- Pixel value - use offset
		-- Check if element is absolutely positioned and needs padding compensation
		local paddingOffset = 0
		if gui:GetAttribute("Position") == "absolute" and parent then
			-- If parent is a Folder (for absolute positioning), get padding from grandparent
			local paddingContainer = parent:IsA("Folder") and parent.Parent or parent
			local uiPadding = paddingContainer and paddingContainer:FindFirstChildOfClass("UIPadding")
			if uiPadding and uiPadding.PaddingTop then
				-- Compensate for parent's top padding (subtract to move further up)
				paddingOffset = -uiPadding.PaddingTop.Offset
			end
		end
		gui.Position = UDim2.new(gui.Position.X.Scale, gui.Position.X.Offset, 0, pixels + paddingOffset)
		setImportantProperty(gui, "top", isImportant)
	elseif pixels ~= nil and type(pixels) == "table" and pixels.scale then
		-- Scale value (percentage) - use scale
		gui.Position = UDim2.new(gui.Position.X.Scale, gui.Position.X.Offset, pixels.scale, 0)
		setImportantProperty(gui, "top", isImportant)
	else
		warnUnsupportedCssProperty("top", value)
	end
end

STYLE_HANDLERS["right"] = function(gui, value, parent)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "right", isImportant) then
		return
	end
	
	-- Check if left is also set (and not "auto") - if so, skip right positioning (left takes precedence)
	local styles = HttpService:JSONDecode(gui:GetAttribute("BaseCssStyles") or "{}")
	if styles.left and styles.left:lower() ~= "auto" then
		-- Both left and right are set - don't apply right positioning
		setImportantProperty(gui, "right", isImportant)
		return
	end
	
	local pixels, err = parseDimension(cleanValue, gui, parent, "x", true)
	if pixels == "auto" then
		-- Auto positioning - let layout handle it
		setImportantProperty(gui, "right", isImportant)
		return
	elseif pixels ~= nil then
		if type(pixels) == "number" then
			-- Right positioning with pixel value: position from right edge
			-- For absolute positioning: AnchorPoint should be (1, 0) for right alignment
			-- Position is set to (1, -pixels) which means "at 100% X position, offset left by pixels"
			local currentPos = gui.Position or UDim2.new(0, 0, 0, 0)
			gui.AnchorPoint = Vector2.new(1, gui.AnchorPoint.Y)
			
			-- Check if element is absolutely positioned and needs padding compensation
			local paddingOffset = 0
			if gui:GetAttribute("Position") == "absolute" and parent then
				-- If parent is a Folder (for absolute positioning), get padding from grandparent
				local paddingContainer = parent:IsA("Folder") and parent.Parent or parent
				local uiPadding = paddingContainer and paddingContainer:FindFirstChildOfClass("UIPadding")
				if uiPadding and uiPadding.PaddingRight then
					-- Compensate for parent's right padding
					paddingOffset = uiPadding.PaddingRight.Offset
				end
			end
			
			gui.Position = UDim2.new(1, -pixels + paddingOffset, currentPos.Y.Scale, currentPos.Y.Offset)
		elseif type(pixels) == "table" and pixels.scale then
			-- Right positioning with scale value (percentage)
			gui.AnchorPoint = Vector2.new(1, gui.AnchorPoint.Y)
			gui.Position = UDim2.new(1 - pixels.scale, 0, gui.Position.Y.Scale, gui.Position.Y.Offset)
		end
		setImportantProperty(gui, "right", isImportant)
	else
		warnUnsupportedCssProperty("right", value)
	end
end

STYLE_HANDLERS["bottom"] = function(gui, value, parent)
	local cleanValue, isImportant = parseCssValue(value)
	if not canApplyStyle(gui, "bottom", isImportant) then
		return
	end
	
	-- Check if top is also set (and not "auto") - if so, skip bottom positioning (top takes precedence)
	local styles = HttpService:JSONDecode(gui:GetAttribute("BaseCssStyles") or "{}")
	if styles.top and styles.top:lower() ~= "auto" then
		-- Both top and bottom are set - don't apply bottom positioning
		setImportantProperty(gui, "bottom", isImportant)
		return
	end
	
	local pixels, err = parseDimension(cleanValue, gui, parent, "y", true)
	if pixels == "auto" then
		-- Auto positioning - let layout handle it
		setImportantProperty(gui, "bottom", isImportant)
		return
	elseif pixels ~= nil then
		if type(pixels) == "number" then
			-- Bottom positioning with pixel value: position from bottom edge
			-- For absolute positioning: AnchorPoint should be (x, 1) for bottom alignment
			-- Position is set to (y: 1, -pixels) which means "at 100% Y position, offset up by pixels"
			local currentPos = gui.Position or UDim2.new(0, 0, 0, 0)
			gui.AnchorPoint = Vector2.new(gui.AnchorPoint.X, 1)
			
			-- Check if element is absolutely positioned and needs padding compensation
			local paddingOffset = 0
			if gui:GetAttribute("Position") == "absolute" and parent then
				-- If parent is a Folder (for absolute positioning), get padding from grandparent
				local paddingContainer = parent:IsA("Folder") and parent.Parent or parent
				local uiPadding = paddingContainer and paddingContainer:FindFirstChildOfClass("UIPadding")
				if uiPadding and uiPadding.PaddingBottom then
					-- Compensate for parent's bottom padding
					paddingOffset = uiPadding.PaddingBottom.Offset
				end
			end
			
			gui.Position = UDim2.new(currentPos.X.Scale, currentPos.X.Offset, 1, -pixels + paddingOffset)
		elseif type(pixels) == "table" and pixels.scale then
			-- Bottom positioning with scale value (percentage)
			gui.AnchorPoint = Vector2.new(gui.AnchorPoint.X, 1)
			gui.Position = UDim2.new(gui.Position.X.Scale, gui.Position.X.Offset, 1 - pixels.scale, 0)
		end
		setImportantProperty(gui, "bottom", isImportant)
	else
		warnUnsupportedCssProperty("bottom", value)
	end
end

STYLE_HANDLERS["float"] = function(gui, value)
	-- Float property doesn't have a direct Roblox equivalent
	-- Could be handled with layout ordering, but for now we'll just store it
	gui:SetAttribute("CSSFloat", tostring(value))
end

STYLE_HANDLERS["-webkit-box-sizing"] = STYLE_HANDLERS["box-sizing"]
STYLE_HANDLERS["-moz-box-sizing"] = STYLE_HANDLERS["box-sizing"]
STYLE_HANDLERS["-webkit-appearance"] = function() end
STYLE_HANDLERS["appearance"] = function() end
STYLE_HANDLERS["-o-appearance"] = function() end
STYLE_HANDLERS["-ms-appearance"] = function() end
STYLE_HANDLERS["-webkit-tap-highlight-color"] = function() end
STYLE_HANDLERS["-moz-appearance"] = function() end
STYLE_HANDLERS["font-variant"] = function() end
STYLE_HANDLERS["font-style"] = function(gui, value)
	if not (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) then
		return
	end

	local val = tostring(value):lower()
	local currentFontFace = gui.FontFace
	local targetStyle = Enum.FontStyle.Normal
	if val == "italic" or val == "oblique" then
		targetStyle = Enum.FontStyle.Italic
	end

	gui.FontFace = Font.new(currentFontFace.Family, currentFontFace.Weight, targetStyle)
end

STYLE_HANDLERS["text-transform"] = function(gui, value)
	if not (gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox")) then
		return
	end

	local val = tostring(value):lower()
	local text = gui.Text
	if text:find("<") then
		return
	end
	if val == "uppercase" then
		gui.Text = text:upper()
	elseif val == "lowercase" then
		gui.Text = text:lower()
	elseif val == "capitalize" then
		gui.Text = text:gsub("(%S+)", function(word)
			return word:sub(1, 1):upper() .. word:sub(2):lower()
		end)
	end
end
STYLE_HANDLERS["text-decoration-thickness"] = function() end
STYLE_HANDLERS["content"] = function() end
STYLE_HANDLERS["speak"] = function() end
STYLE_HANDLERS["-webkit-font-smoothing"] = function() end
STYLE_HANDLERS["-moz-osx-font-smoothing"] = function() end
return STYLE_HANDLERS
