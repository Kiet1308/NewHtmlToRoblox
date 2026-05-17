local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local Utils = require("./Utils")
local Css = require("./Css")
local Constants = require("./Constants")
local State = require("./State")

local Layout = {}

local trim = Utils.trim
local splitTopLevel = Utils.splitTopLevel
local splitTopLevelWhitespace = Utils.splitTopLevelWhitespace
local parseDimension = Css.parseDimension
local registerConnection = State.registerConnection
local unregisterConnection = State.unregisterConnection
local FLEX_CHILD_SIZE_CONNECTIONS = State.FLEX_CHILD_SIZE_CONNECTIONS
local FLEX_LAYOUT_APPLYING = setmetatable({}, { __mode = "k" })
local FLEX_LAYOUT_PENDING = setmetatable({}, { __mode = "k" })
local FLEX_LAYOUT_QUEUE = setmetatable({}, { __mode = "k" })
local FLEX_LAYOUT_PROCESSING = false
local FLEX_LAYOUT_HEARTBEAT = nil
local TEXT_HEIGHT_CACHE = setmetatable({}, { __mode = "k" })
local TEXT_MINWIDTH_CACHE = setmetatable({}, { __mode = "k" })
local FLEX_INTRINSIC_SIZES = setmetatable({}, { __mode = "k" })
local FLEX_SKIP_SIZE_UPDATES = setmetatable({}, { __mode = "k" })
local DEFAULT_TAG_STYLES = Constants.DEFAULT_TAG_STYLES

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

	return paddingX + (border * 2), paddingY + (border * 2)
end

local function measureTextItemSize(item)
	if not (item:IsA("TextLabel") or item:IsA("TextButton") or item:IsA("TextBox")) then
		return nil, nil
	end

	local bounds = item.TextBounds
	if not bounds or (bounds.X <= 0 and bounds.Y <= 0) then
		return nil, nil
	end

	local padX, padY = getBoxMetrics(item)
	return bounds.X + padX, bounds.Y + padY
end

local function setNumberAttributeIfChanged(gui, name, value)
	if not gui or value == nil then
		return
	end
	local current = gui:GetAttribute(name)
	if current ~= value then
		gui:SetAttribute(name, value)
	end
end

local function getPreferredSize(item)
	if not item or not item:IsA("GuiObject") then
		return 0, 0
	end
	local width = item:GetAttribute("_FlexComputedWidth")
	local height = item:GetAttribute("_FlexComputedHeight")

	local listLayout = item:FindFirstChildOfClass("UIListLayout")
	if listLayout and (width == nil or height == nil) then
		local padding = item:FindFirstChildOfClass("UIPadding")
		local padX = 0
		local padY = 0
		if padding then
			padX = padding.PaddingLeft.Offset + padding.PaddingRight.Offset
			padY = padding.PaddingTop.Offset + padding.PaddingBottom.Offset
		end
		local content = listLayout.AbsoluteContentSize
		if width == nil then
			width = content.X + padX
		end
		if height == nil then
			height = content.Y + padY
		end
	end

	if width == nil or height == nil then
		local abs = item.AbsoluteSize
		width = width == nil and abs.X or width
		height = height == nil and abs.Y or height
	end

	if (width == nil or width <= 0) or (height == nil or height <= 0) then
		local textW, textH = measureTextItemSize(item)
		if textW and (width == nil or width <= 0) then
			width = textW
		end
		if textH and (height == nil or height <= 0) then
			height = textH
		end
	end

	return width or 0, height or 0
end

local function updateIntrinsicSize(item, allowNonAuto)
	if not item or not item:IsA("GuiObject") then
		return
	end
	if not allowNonAuto and item.AutomaticSize == Enum.AutomaticSize.None then
		return
	end
	local size = item.AbsoluteSize
	if size.X <= 0 and size.Y <= 0 then
		local textW, textH = measureTextItemSize(item)
		if textW and textH then
			size = Vector2.new(textW, textH)
		else
			return
		end
	end
	local cached = FLEX_INTRINSIC_SIZES[item]
	if not cached or cached.x ~= size.X or cached.y ~= size.Y then
		FLEX_INTRINSIC_SIZES[item] = { x = size.X, y = size.Y }
	end
end

local function getIntrinsicSize(item)
	local cached = FLEX_INTRINSIC_SIZES[item]
	if cached then
		return cached.x, cached.y
	end
	local size = item.AbsoluteSize
	if size.X > 0 or size.Y > 0 then
		FLEX_INTRINSIC_SIZES[item] = { x = size.X, y = size.Y }
	end
	return size.X, size.Y
end

local function equalizeTableColumnWidths(tableFrame)
	if not tableFrame or tableFrame:GetAttribute("HtmlTag") ~= "table" then
		return
	end

	local rows = {}
	local columnWidths = {}
	local maxColumns = 0

	-- Collect all rows (both thead/tbody and direct tr children)
	local function collectRows(parent)
		for _, child in ipairs(parent:GetChildren()) do
			if child:GetAttribute("HtmlTag") == "tr" then
				table.insert(rows, child)
			elseif child:GetAttribute("HtmlTag") == "thead" or 
				child:GetAttribute("HtmlTag") == "tbody" or 
				child:GetAttribute("HtmlTag") == "tfoot" then
				collectRows(child)
			end
		end
	end

	collectRows(tableFrame)

	-- First pass: measure all cells and find maximum width for each column
	for _, row in ipairs(rows) do
		local cells = {}
		local columnIndex = 1

		-- Collect all td/th elements in this row
		for _, child in ipairs(row:GetChildren()) do
			if child:GetAttribute("HtmlTag") == "td" or child:GetAttribute("HtmlTag") == "th" then
				table.insert(cells, child)
			end
		end

		-- Measure each cell and track maximum width per column
		for _, cell in ipairs(cells) do
			-- Handle colspan - a cell with colspan=2 affects multiple columns
			local colspan = 1
			if cell:GetAttribute("Colspan") then
				colspan = tonumber(cell:GetAttribute("Colspan")) or 1
			end

			-- Calculate the effective width of this cell
			local cellWidth = cell.AbsoluteSize.X

			-- If this cell spans multiple columns, we need to distribute its width
			if colspan > 1 then
				cellWidth = cellWidth / colspan
			end

			-- Apply this width to all columns this cell spans
			for i = 0, colspan - 1 do
				local currentColumn = columnIndex + i
				if not columnWidths[currentColumn] then
					columnWidths[currentColumn] = 0
				end
				columnWidths[currentColumn] = math.max(columnWidths[currentColumn], cellWidth)
				maxColumns = math.max(maxColumns, currentColumn)
			end

			columnIndex = columnIndex + colspan
		end
	end

	-- Second pass: apply uniform widths to all cells
	for _, row in ipairs(rows) do
		local cells = {}
		local columnIndex = 1

		-- Collect all td/th elements in this row
		for _, child in ipairs(row:GetChildren()) do
			if child:GetAttribute("HtmlTag") == "td" or child:GetAttribute("HtmlTag") == "th" then
				table.insert(cells, child)
			end
		end

		-- Apply uniform widths
		for _, cell in ipairs(cells) do
			local colspan = 1
			if cell:GetAttribute("Colspan") then
				colspan = tonumber(cell:GetAttribute("Colspan")) or 1
			end

			-- Calculate total width for this cell (sum of all columns it spans)
			local totalWidth = 0
			for i = 0, colspan - 1 do
				local currentColumn = columnIndex + i
				if columnWidths[currentColumn] then
					totalWidth = totalWidth + columnWidths[currentColumn]
				end
			end

			-- Apply the calculated width
			cell.Size = UDim2.new(0, totalWidth, cell.Size.Y.Scale, cell.Size.Y.Offset)

			columnIndex = columnIndex + colspan
		end
	end

	-- Update table width to accommodate all columns
	local totalTableWidth = 0
	for i = 1, maxColumns do
		if columnWidths[i] then
			totalTableWidth = totalTableWidth + columnWidths[i]
		end
	end

	-- Apply the total width to the table frame
	tableFrame.Size = UDim2.new(0, totalTableWidth, tableFrame.Size.Y.Scale, tableFrame.Size.Y.Offset)
end

-- Grid layout helpers
---------------------------------------------------------
local function parseTrackLength(token, baseFontSize)
	token = trim(token or ""):lower()
	if token == "" then
		return nil
	end

	if token == "auto" then
		return { kind = "auto" }
	end

	local num = token:match("^([%-%d%.]+)fr$")
	if num then
		return { kind = "fr", value = tonumber(num) or 1 }
	end

	num = token:match("^([%-%d%.]+)%%$")
	if num then
		return { kind = "percent", value = (tonumber(num) or 0) / 100 }
	end

	num = token:match("^([%-%d%.]+)px$")
	if num then
		return { kind = "px", value = tonumber(num) or 0 }
	end

	num = token:match("^([%-%d%.]+)rem$")
	if num then
		return { kind = "px", value = (tonumber(num) or 0) * 16 }
	end

	num = token:match("^([%-%d%.]+)em$")
	if num then
		return { kind = "px", value = (tonumber(num) or 0) * (baseFontSize or 16) }
	end

	num = tonumber(token)
	if num then
		return { kind = "px", value = num }
	end

	return nil
end

local function parseTrackSize(token, baseFontSize)
	token = trim(token or ""):lower()
	if token == "" then
		return nil
	end

	local minmaxArgs = token:match("^minmax%((.+)%)$")
	if minmaxArgs then
		local parts = splitTopLevel(minmaxArgs, ",")
		local minValue = parseTrackSize(parts[1], baseFontSize) or { kind = "auto" }
		local maxValue = parseTrackSize(parts[2], baseFontSize) or { kind = "auto" }
		return { kind = "minmax", min = minValue, max = maxValue }
	end

	local fitArgs = token:match("^fit%-content%((.+)%)$")
	if fitArgs then
		local maxValue = parseTrackSize(fitArgs, baseFontSize) or { kind = "auto" }
		return { kind = "minmax", min = { kind = "auto" }, max = maxValue }
	end

	return parseTrackLength(token, baseFontSize)
end

local function parseTrackList(value, baseFontSize)
	local tracks = {}
	if not value or trim(value) == "" then
		return tracks
	end

	for _, token in ipairs(splitTopLevelWhitespace(value)) do
		local repeatArgs = token:lower():match("^repeat%((.+)%)$")
		if repeatArgs then
			local parts = splitTopLevel(repeatArgs, ",")
			local countToken = trim(parts[1] or "")
			local sizeToken = trim(parts[2] or "")
			local track = parseTrackSize(sizeToken, baseFontSize) or { kind = "auto" }
			if countToken == "auto-fit" or countToken == "auto-fill" then
				table.insert(tracks, { kind = "repeat", count = countToken, track = track })
			else
				local count = tonumber(countToken)
				if count then
					table.insert(tracks, { kind = "repeat", count = count, track = track })
				end
			end
		else
			local track = parseTrackSize(token, baseFontSize)
			if track then
				table.insert(tracks, track)
			end
		end
	end

	return tracks
end

local function resolveTrackFixedSize(track, axisSize)
	if not track then
		return 0
	end
	if track.kind == "px" then
		return track.value
	elseif track.kind == "percent" then
		return axisSize * track.value
	elseif track.kind == "minmax" then
		return resolveTrackFixedSize(track.min, axisSize)
	end
	return 0
end

local function expandTrackList(trackDefs, axisSize, gap, defaultTrack)
	local expanded = {}
	for _, def in ipairs(trackDefs) do
		if def.kind == "repeat" then
			if type(def.count) == "number" then
				for _ = 1, def.count do
					table.insert(expanded, def.track)
				end
			elseif def.count == "auto-fit" or def.count == "auto-fill" then
				local minSize = resolveTrackFixedSize(def.track, axisSize)
				if minSize <= 0 then
					minSize = 1
				end
				local count = math.max(1, math.floor((axisSize + gap) / (minSize + gap)))
				for _ = 1, count do
					table.insert(expanded, def.track)
				end
			end
		else
			table.insert(expanded, def)
		end
	end

	if #expanded == 0 and defaultTrack then
		table.insert(expanded, defaultTrack)
	end

	return expanded
end

local function resolveTrackSizes(trackDefs, axisSize, gap)
	if #trackDefs == 0 then
		return {}
	end

	local available = axisSize - gap * (#trackDefs - 1)
	if available < 0 then
		available = 0
	end

	local sizes = table.create(#trackDefs)
	local minSizes = {}
	local fixedTotal = 0
	local frTotal = 0

	for i, track in ipairs(trackDefs) do
		if track.kind == "px" then
			sizes[i] = track.value
			fixedTotal += sizes[i]
		elseif track.kind == "percent" then
			sizes[i] = available * track.value
			fixedTotal += sizes[i]
		elseif track.kind == "fr" then
			minSizes[i] = track.min or 0
			frTotal += track.value or 1
		elseif track.kind == "auto" then
			minSizes[i] = 0
			frTotal += 1
		elseif track.kind == "minmax" then
			local minValue = resolveTrackFixedSize(track.min, available)
			if track.max and (track.max.kind == "fr" or track.max.kind == "auto") then
				minSizes[i] = minValue
				frTotal += track.max.value or 1
			else
				local maxValue = resolveTrackFixedSize(track.max, available)
				local finalValue = math.max(minValue, maxValue)
				sizes[i] = finalValue
				fixedTotal += finalValue
			end
		end
	end

	local minTotal = 0
	for _, value in pairs(minSizes) do
		minTotal += value
	end

	local remaining = available - fixedTotal - minTotal
	if remaining < 0 then
		remaining = 0
	end

	for i, track in ipairs(trackDefs) do
		if sizes[i] == nil then
			local minValue = minSizes[i] or 0
			local frValue = 1
			if track.kind == "fr" then
				frValue = track.value or 1
			elseif track.kind == "minmax" and track.max and (track.max.kind == "fr" or track.max.kind == "auto") then
				frValue = track.max.value or 1
			end
			local add = frTotal > 0 and (remaining * (frValue / frTotal)) or 0
			sizes[i] = minValue + add
		end
	end

	return sizes
end

local function parseGridLine(value)
	if not value then
		return nil
	end

	local cleaned = trim(tostring(value))
	if cleaned == "" or cleaned == "auto" then
		return nil
	end

	local span = cleaned:match("^span%s+(%d+)$")
	if span then
		return { span = tonumber(span) or 1 }
	end

	local num = tonumber(cleaned)
	if num then
		return { line = num }
	end

	return nil
end

local function parseGridPlacement(value)
	if not value then
		return nil, nil
	end

	local parts = splitTopLevel(tostring(value), "/")
	if #parts == 0 then
		return nil, nil
	end
	if #parts == 1 then
		return parseGridLine(parts[1]), nil
	end
	return parseGridLine(parts[1]), parseGridLine(parts[2])
end

local function normalizeGridLine(line, trackCount)
	if not line then
		return nil
	end
	if line < 0 then
		return trackCount + 2 + line
	end
	return line
end

local function resolveGridPlacement(startDef, endDef, trackCount)
	local startLine = startDef and startDef.line or nil
	local endLine = endDef and endDef.line or nil
	local span = 1

	if startDef and startDef.span then
		span = math.max(1, startDef.span)
	elseif endDef and endDef.span then
		span = math.max(1, endDef.span)
	end

	if startLine then
		startLine = normalizeGridLine(startLine, trackCount)
	end
	if endLine then
		endLine = normalizeGridLine(endLine, trackCount)
	end

	if startLine and endLine then
		span = math.max(1, endLine - startLine)
	elseif startLine and endDef and endDef.span then
		span = math.max(1, endDef.span)
	elseif endLine and startDef and startDef.span then
		span = math.max(1, startDef.span)
		startLine = endLine - span
	elseif endLine and not startLine then
		startLine = endLine - span
	end

	if startLine and startLine < 1 then
		startLine = 1
	end

	return startLine, span
end

local function getPaddingOffsets(gui)
	local padding = gui:FindFirstChildOfClass("UIPadding")
	local left = padding and padding.PaddingLeft.Offset or 0
	local right = padding and padding.PaddingRight.Offset or 0
	local top = padding and padding.PaddingTop.Offset or 0
	local bottom = padding and padding.PaddingBottom.Offset or 0
	local stroke = gui:FindFirstChildOfClass("UIStroke")
	local border = stroke and stroke.Thickness or 0

	if border > 0 then
		left += border
		right += border
		top += border
		bottom += border
	end
	return left, right, top, bottom
end

local function getPositionOffsets(gui)
	-- UIPadding already offsets children in Roblox; only add border thickness here.
	local stroke = gui:FindFirstChildOfClass("UIStroke")
	local border = stroke and stroke.Thickness or 0
	return border, border, border, border
end

local function getBoxExtras(gui)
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

	return paddingX + borderX, paddingY + borderY
end

local function parseGapValues(styles, innerWidth, innerHeight, baseFontSize)
	local rowGap = nil
	local columnGap = nil
	local gapValue = styles["gap"]
	if gapValue then
		local parts = splitTopLevelWhitespace(gapValue)
		if #parts == 1 then
			rowGap = parts[1]
			columnGap = parts[1]
		elseif #parts >= 2 then
			rowGap = parts[1]
			columnGap = parts[2]
		end
	end

	rowGap = styles["row-gap"] or styles["grid-row-gap"] or rowGap
	columnGap = styles["column-gap"] or styles["grid-column-gap"] or columnGap

	local function parseGapSize(value, axisSize)
		if not value then
			return 0
		end
		local token = trim(tostring(value))
		local num, unit = token:match("^([%-%d%.]+)([%w%%]*)$")
		num = tonumber(num)
		if not num then
			return 0
		end
		if unit == "" or unit == "px" then
			return num
		elseif unit == "em" then
			return num * (baseFontSize or 16)
		elseif unit == "rem" then
			return num * 16
		elseif unit == "%" then
			return axisSize * (num / 100)
		end
		return 0
	end

	return parseGapSize(columnGap, innerWidth), parseGapSize(rowGap, innerHeight)
end

local function normalizeAlignValue(value, fallback)
	local val = tostring(value or ""):lower()
	if val == "flex-start" then
		return "start"
	elseif val == "flex-end" then
		return "end"
	elseif val == "start" or val == "end" or val == "center" or val == "stretch" then
		return val
	elseif val == "baseline" then
		return "start"
	elseif val == "space-between" or val == "space-around" or val == "space-evenly" then
		return val
	end
	return fallback or "stretch"
end

local function applyGridLayout(gui)
	if not gui or not gui.Parent then
		return
	end

	local styles = HttpService:JSONDecode(gui:GetAttribute("BaseCssStyles") or "{}")
	local display = (styles.display or gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display ~= "grid" and display ~= "inline-grid" then
		return
	end

	local function gridStyle(key, attrKey)
		local value = styles[key]
		if value == nil and attrKey then
			value = gui:GetAttribute(attrKey)
		end
		return value
	end

	local baseFontSize = 16
	local columnDefs = parseTrackList(gridStyle("grid-template-columns", "GridTemplateColumns") or "", baseFontSize)
	local rowDefs = parseTrackList(gridStyle("grid-template-rows", "GridTemplateRows") or "", baseFontSize)
	local autoColumnDef = parseTrackSize(gridStyle("grid-auto-columns", "GridAutoColumns") or "auto", baseFontSize) or { kind = "auto" }
	local autoRowDef = parseTrackSize(gridStyle("grid-auto-rows", "GridAutoRows") or "auto", baseFontSize) or { kind = "auto" }

	local paddingLeft, paddingRight, paddingTop, paddingBottom = getPaddingOffsets(gui)
	local posLeft, posRight, posTop, posBottom = getPositionOffsets(gui)
	local posLeft, posRight, posTop, posBottom = getPositionOffsets(gui)
	local posLeft, posRight, posTop, posBottom = getPositionOffsets(gui)
	local innerWidth = math.max(0, gui.AbsoluteSize.X - paddingLeft - paddingRight)
	local innerHeight = math.max(0, gui.AbsoluteSize.Y - paddingTop - paddingBottom)
	local gapStyles = {
		["gap"] = gridStyle("gap", "GridGap"),
		["row-gap"] = gridStyle("row-gap", "GridRowGap"),
		["grid-row-gap"] = gridStyle("grid-row-gap", "GridRowGap"),
		["column-gap"] = gridStyle("column-gap", "GridColumnGap"),
		["grid-column-gap"] = gridStyle("grid-column-gap", "GridColumnGap"),
	}
	local columnGap, rowGap = parseGapValues(gapStyles, innerWidth, innerHeight, baseFontSize)

	local columnTracks = expandTrackList(columnDefs, innerWidth, columnGap, autoColumnDef)
	local rowTracks = expandTrackList(rowDefs, innerHeight, rowGap, autoRowDef)
	if #columnTracks == 0 then
		table.insert(columnTracks, autoColumnDef)
	end
	if #rowTracks == 0 then
		table.insert(rowTracks, autoRowDef)
	end

	local items = {}
	for _, child in ipairs(gui:GetChildren()) do
		if child:IsA("GuiObject") then
			local childDisplay = tostring(child:GetAttribute("ComputedDisplay") or ""):lower()
			if childDisplay ~= "none" then
				local positionType = tostring(child:GetAttribute("Position") or ""):lower()
				if positionType ~= "absolute" and positionType ~= "fixed" then
					table.insert(items, child)
				end
			end
		end
	end

	table.sort(items, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)

	local gridAutoFlow = tostring(gridStyle("grid-auto-flow", "GridAutoFlow") or "row"):lower()
	if gridAutoFlow:find("column") then
		gridAutoFlow = "column"
	else
		gridAutoFlow = "row"
	end

	local occupied = {}
	local placements = {}

	local function ensureColumns(count)
		while #columnTracks < count do
			table.insert(columnTracks, autoColumnDef)
		end
	end

	local function ensureRows(count)
		while #rowTracks < count do
			table.insert(rowTracks, autoRowDef)
		end
	end

	local function canPlace(row, col, rowSpan, colSpan)
		for r = row, row + rowSpan - 1 do
			for c = col, col + colSpan - 1 do
				if occupied[r] and occupied[r][c] then
					return false
				end
			end
		end
		return true
	end

	local function occupy(row, col, rowSpan, colSpan)
		for r = row, row + rowSpan - 1 do
			occupied[r] = occupied[r] or {}
			for c = col, col + colSpan - 1 do
				occupied[r][c] = true
			end
		end
	end

	local function findNextFree(rowSpan, colSpan, preferredRow, preferredCol)
		local rowStart = preferredRow or 1
		local colStart = preferredCol or 1
		local maxIterations = 10000
		local iterations = 0

		if gridAutoFlow == "column" then
			local col = colStart
			while iterations < maxIterations do
				ensureColumns(col + colSpan - 1)
				for row = rowStart, #rowTracks do
					ensureRows(row + rowSpan - 1)
					if canPlace(row, col, rowSpan, colSpan) then
						return row, col
					end
					iterations += 1
				end
				col += 1
				iterations += 1
			end
		else
			local row = rowStart
			while iterations < maxIterations do
				ensureRows(row + rowSpan - 1)
				for col = colStart, #columnTracks do
					ensureColumns(col + colSpan - 1)
					if canPlace(row, col, rowSpan, colSpan) then
						return row, col
					end
					iterations += 1
				end
				row += 1
				iterations += 1
			end
		end

		return 1, 1
	end

	for _, item in ipairs(items) do
		local itemStyles = HttpService:JSONDecode(item:GetAttribute("BaseCssStyles") or "{}")
		local colStartDef = parseGridLine(itemStyles["grid-column-start"] or item:GetAttribute("GridColumnStart"))
		local colEndDef = parseGridLine(itemStyles["grid-column-end"] or item:GetAttribute("GridColumnEnd"))
		local rowStartDef = parseGridLine(itemStyles["grid-row-start"] or item:GetAttribute("GridRowStart"))
		local rowEndDef = parseGridLine(itemStyles["grid-row-end"] or item:GetAttribute("GridRowEnd"))

		local shorthandColStart, shorthandColEnd = parseGridPlacement(itemStyles["grid-column"] or item:GetAttribute("GridColumn"))
		local shorthandRowStart, shorthandRowEnd = parseGridPlacement(itemStyles["grid-row"] or item:GetAttribute("GridRow"))
		colStartDef = colStartDef or shorthandColStart
		colEndDef = colEndDef or shorthandColEnd
		rowStartDef = rowStartDef or shorthandRowStart
		rowEndDef = rowEndDef or shorthandRowEnd

		local colStart, colSpan = resolveGridPlacement(colStartDef, colEndDef, #columnTracks)
		local rowStart, rowSpan = resolveGridPlacement(rowStartDef, rowEndDef, #rowTracks)

		colSpan = math.max(1, colSpan or 1)
		rowSpan = math.max(1, rowSpan or 1)

		if colStart then
			ensureColumns(colStart + colSpan - 1)
		end
		if rowStart then
			ensureRows(rowStart + rowSpan - 1)
		end

		if colStart and rowStart then
			placements[item] = { row = rowStart, col = colStart, rowSpan = rowSpan, colSpan = colSpan }
			occupy(rowStart, colStart, rowSpan, colSpan)
		else
			placements[item] = { row = rowStart, col = colStart, rowSpan = rowSpan, colSpan = colSpan }
		end
	end

	for _, item in ipairs(items) do
		local placement = placements[item]
		if not placement.row or not placement.col then
			local row, col = findNextFree(placement.rowSpan, placement.colSpan, placement.row, placement.col)
			placement.row = row
			placement.col = col
			occupy(row, col, placement.rowSpan, placement.colSpan)
		end
	end

	local columnSizes = resolveTrackSizes(columnTracks, innerWidth, columnGap)
	local rowSizes = resolveTrackSizes(rowTracks, innerHeight, rowGap)

	local function applyContentAlignment(axisSizes, axisGap, axisSize, alignValue)
		local total = 0
		for _, size in ipairs(axisSizes) do
			total += size
		end
		total += axisGap * math.max(0, #axisSizes - 1)
		local extra = axisSize - total
		if extra < 0 then
			extra = 0
		end

		local gap = axisGap
		local offset = 0
		if alignValue == "center" then
			offset = extra / 2
		elseif alignValue == "end" then
			offset = extra
		elseif alignValue == "space-between" and #axisSizes > 1 then
			gap = axisGap + (extra / (#axisSizes - 1))
		elseif alignValue == "space-around" then
			gap = axisGap + (extra / #axisSizes)
			offset = extra / (2 * #axisSizes)
		elseif alignValue == "space-evenly" then
			gap = axisGap + (extra / (#axisSizes + 1))
			offset = extra / (#axisSizes + 1)
		elseif alignValue == "stretch" and #axisSizes > 0 then
			local add = extra / #axisSizes
			for i = 1, #axisSizes do
				axisSizes[i] += add
			end
		end
		return offset, gap
	end

	local justifyContent = normalizeAlignValue(gridStyle("justify-content", "GridJustifyContent"), "start")
	local alignContent = normalizeAlignValue(gridStyle("align-content", "GridAlignContent"), "start")
	local offsetX, adjustedColGap = applyContentAlignment(columnSizes, columnGap, innerWidth, justifyContent)
	local offsetY, adjustedRowGap = applyContentAlignment(rowSizes, rowGap, innerHeight, alignContent)

	local colPositions = {}
	local x = offsetX
	for i, width in ipairs(columnSizes) do
		colPositions[i] = x
		x += width + adjustedColGap
	end

	local rowPositions = {}
	local y = offsetY
	for i, height in ipairs(rowSizes) do
		rowPositions[i] = y
		y += height + adjustedRowGap
	end

	local justifyItems = normalizeAlignValue(gridStyle("justify-items", "GridJustifyItems"), "stretch")
	local alignItems = normalizeAlignValue(gridStyle("align-items", "GridAlignItems"), "stretch")

	for _, item in ipairs(items) do
		local placement = placements[item]
		if placement then
			local colStart = placement.col
			local rowStart = placement.row
			local colSpan = placement.colSpan or 1
			local rowSpan = placement.rowSpan or 1

			local cellWidth = 0
			for i = colStart, colStart + colSpan - 1 do
				cellWidth += columnSizes[i] or 0
				if i < colStart + colSpan - 1 then
					cellWidth += adjustedColGap
				end
			end

			local cellHeight = 0
			for i = rowStart, rowStart + rowSpan - 1 do
				cellHeight += rowSizes[i] or 0
				if i < rowStart + rowSpan - 1 then
					cellHeight += adjustedRowGap
				end
			end

			local itemStyles = HttpService:JSONDecode(item:GetAttribute("BaseCssStyles") or "{}")
			local itemJustify = normalizeAlignValue(itemStyles["justify-self"] or item:GetAttribute("GridJustifySelf"), justifyItems)
			local itemAlign = normalizeAlignValue(itemStyles["align-self"] or item:GetAttribute("GridAlignSelf"), alignItems)
			local hasExplicitWidth = itemStyles["width"] and tostring(itemStyles["width"]):lower() ~= "auto"
			local hasExplicitHeight = itemStyles["height"] and tostring(itemStyles["height"]):lower() ~= "auto"

			local width = item.AbsoluteSize.X
			local height = item.AbsoluteSize.Y
			local setWidth = itemJustify == "stretch" and not hasExplicitWidth
			local setHeight = itemAlign == "stretch" and not hasExplicitHeight

			if setWidth then
				width = cellWidth
				if item.AutomaticSize == Enum.AutomaticSize.X or item.AutomaticSize == Enum.AutomaticSize.XY then
					item.AutomaticSize = item.AutomaticSize == Enum.AutomaticSize.XY and Enum.AutomaticSize.Y or Enum.AutomaticSize.None
				end
			end

			if setHeight then
				height = cellHeight
				if item.AutomaticSize == Enum.AutomaticSize.Y or item.AutomaticSize == Enum.AutomaticSize.XY then
					item.AutomaticSize = item.AutomaticSize == Enum.AutomaticSize.XY and Enum.AutomaticSize.X or Enum.AutomaticSize.None
				end
			end

			if setWidth or setHeight then
				item.Size = UDim2.new(0, width, 0, height)
			end
			item.AnchorPoint = Vector2.new(0, 0)

			local xOffset = 0
			local yOffset = 0
			if itemJustify == "center" then
				xOffset = (cellWidth - width) / 2
			elseif itemJustify == "end" then
				xOffset = cellWidth - width
			end
			if itemAlign == "center" then
				yOffset = (cellHeight - height) / 2
			elseif itemAlign == "end" then
				yOffset = cellHeight - height
			end

			item.Position = UDim2.new(
				0, posLeft + (colPositions[colStart] or 0) + xOffset,
				0, posTop + (rowPositions[rowStart] or 0) + yOffset
			)
		end
	end
end

local function queueGridLayout(gui)
	if gui:GetAttribute("_GridLayoutQueued") then
		return
	end
	gui:SetAttribute("_GridLayoutQueued", true)
	task.defer(function()
		if gui and gui.Parent then
			gui:SetAttribute("_GridLayoutQueued", nil)
			applyGridLayout(gui)
		end
	end)
end

local function setupGridLayout(gui)
	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display ~= "grid" and display ~= "inline-grid" then
		return
	end
	if gui:GetAttribute("GridLayoutEnabled") then
		queueGridLayout(gui)
		return
	end
	gui:SetAttribute("GridLayoutEnabled", true)

	queueGridLayout(gui)

	registerConnection(gui, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		queueGridLayout(gui)
	end))
	registerConnection(gui, gui.ChildAdded:Connect(function()
		queueGridLayout(gui)
	end))
	registerConnection(gui, gui.ChildRemoved:Connect(function()
		queueGridLayout(gui)
	end))
end

---------------------------------------------------------
-- Flex layout helpers
---------------------------------------------------------
local function resolveFlexNumber(value, defaultValue)
	local num = tonumber(value)
	if num == nil then
		return defaultValue
	end
	return num
end

local function resolveFlexBasis(value, axisSize, baseFontSize, gui)
	if value == nil then
		return nil
	end

	local clean = tostring(value):lower()
	if clean == "" or clean == "auto" or clean == "content" then
		return nil
	end

	local fakeParent = { AbsoluteSize = Vector2.new(axisSize, axisSize) }
	local num = parseDimension(clean, gui, fakeParent, "x", false, baseFontSize)
	if type(num) == "number" then
		return num
	end
	return nil
end

local function resolveAxisSizeFromStyles(styles, key, axisSize, baseFontSize, gui)
	if not styles then
		return nil
	end
	local raw = styles[key]
	if not raw or tostring(raw):lower() == "auto" then
		return nil
	end
	local fakeParent = { AbsoluteSize = Vector2.new(axisSize, axisSize) }
	local num = parseDimension(raw, gui, fakeParent, "x", false, baseFontSize)
	if type(num) == "number" then
		return num
	end
	return nil
end

local function resolveSizeConstraints(gui)
	local constraint = gui:FindFirstChildOfClass("UISizeConstraint")
	if not constraint then
		return 0, math.huge, 0, math.huge
	end
	local minX = constraint.MinSize.X
	local minY = constraint.MinSize.Y
	local maxX = constraint.MaxSize.X
	local maxY = constraint.MaxSize.Y
	if maxX <= 0 then
		maxX = math.huge
	end
	if maxY <= 0 then
		maxY = math.huge
	end
	return minX, maxX, minY, maxY
end

local function resolveMarginToken(value, parentWidth, baseFontSize, gui)
	if value == nil then
		return nil
	end

	local clean = tostring(value):lower()
	if clean == "auto" then
		return "auto"
	end

	local fakeParent = { AbsoluteSize = Vector2.new(parentWidth, parentWidth) }
	local num = parseDimension(clean, gui, fakeParent, "x", false, baseFontSize)
	if type(num) == "number" then
		return num
	end
	return nil
end

local function resolveMargins(itemStyles, parentWidth, baseFontSize, gui)
	local top, right, bottom, left
	local shorthand = itemStyles and itemStyles["margin"]
	if shorthand then
		local parts = splitTopLevelWhitespace(tostring(shorthand))
		if #parts == 1 then
			top = resolveMarginToken(parts[1], parentWidth, baseFontSize, gui)
			right = top
			bottom = top
			left = top
		elseif #parts == 2 then
			top = resolveMarginToken(parts[1], parentWidth, baseFontSize, gui)
			right = resolveMarginToken(parts[2], parentWidth, baseFontSize, gui)
			bottom = top
			left = right
		elseif #parts == 3 then
			top = resolveMarginToken(parts[1], parentWidth, baseFontSize, gui)
			right = resolveMarginToken(parts[2], parentWidth, baseFontSize, gui)
			bottom = resolveMarginToken(parts[3], parentWidth, baseFontSize, gui)
			left = right
		elseif #parts >= 4 then
			top = resolveMarginToken(parts[1], parentWidth, baseFontSize, gui)
			right = resolveMarginToken(parts[2], parentWidth, baseFontSize, gui)
			bottom = resolveMarginToken(parts[3], parentWidth, baseFontSize, gui)
			left = resolveMarginToken(parts[4], parentWidth, baseFontSize, gui)
		end
	end

	local overrideTop = resolveMarginToken(itemStyles and itemStyles["margin-top"], parentWidth, baseFontSize, gui)
	local overrideRight = resolveMarginToken(itemStyles and itemStyles["margin-right"], parentWidth, baseFontSize, gui)
	local overrideBottom = resolveMarginToken(itemStyles and itemStyles["margin-bottom"], parentWidth, baseFontSize, gui)
	local overrideLeft = resolveMarginToken(itemStyles and itemStyles["margin-left"], parentWidth, baseFontSize, gui)

	-- BUG FIX: Fallback to reading from CssMargin* attributes if itemStyles don't have margin values
	-- StyleHandlers save margins to these attributes, so we need to read them here for flex layout
	if overrideTop == nil and gui then
		local attrTop = gui:GetAttribute("CssMarginTop")
		if type(attrTop) == "number" then
			overrideTop = attrTop
		end
	end
	if overrideRight == nil and gui then
		local attrRight = gui:GetAttribute("CssMarginRight")
		if type(attrRight) == "number" then
			overrideRight = attrRight
		end
	end
	if overrideBottom == nil and gui then
		local attrBottom = gui:GetAttribute("CssMarginBottom")
		if type(attrBottom) == "number" then
			overrideBottom = attrBottom
		end
	end
	if overrideLeft == nil and gui then
		local attrLeft = gui:GetAttribute("CssMarginLeft")
		if type(attrLeft) == "number" then
			overrideLeft = attrLeft
		end
	end

	top = overrideTop ~= nil and overrideTop or top or 0
	right = overrideRight ~= nil and overrideRight or right or 0
	bottom = overrideBottom ~= nil and overrideBottom or bottom or 0
	left = overrideLeft ~= nil and overrideLeft or left or 0

	return top, right, bottom, left
end

local function shouldIgnoreDefaultMargin(itemStyles, item)
	if not item or not item:IsA("GuiObject") or not itemStyles then
		return false
	end

	local tag = item:GetAttribute("HtmlTag")
	if not tag then
		return false
	end

	local defaults = DEFAULT_TAG_STYLES and DEFAULT_TAG_STYLES[tostring(tag):lower()]
	if not defaults or defaults["margin"] == nil then
		return false
	end

	if itemStyles["margin"] ~= defaults["margin"] then
		return false
	end

	if itemStyles["margin-top"] or itemStyles["margin-right"] or itemStyles["margin-bottom"] or itemStyles["margin-left"] then
		return false
	end

	local classes = item:GetAttribute("CssClasses")
	if not classes or classes == "" then
		return false
	end

	local parent = item.Parent
	local parentDisplay = parent and tostring(parent:GetAttribute("ComputedDisplay") or ""):lower() or ""
	if parentDisplay ~= "flex" and parentDisplay ~= "inline-flex" then
		return false
	end

	return true
end

local function stripAxisFromAutomaticSize(gui, axis)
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

local function setUDim2IfChanged(gui, property, value)
	local current = gui[property]
	if current.X.Scale ~= value.X.Scale
		or current.X.Offset ~= value.X.Offset
		or current.Y.Scale ~= value.Y.Scale
		or current.Y.Offset ~= value.Y.Offset then
		gui[property] = value
		return true
	end
	return false
end

local function computeMainAlignment(justifyContent, available, totalUsed, baseGap, itemCount)
	local extra = available - totalUsed
	if extra < 0 then
		extra = 0
	end
	local gap = baseGap
	local offset = 0

	if justifyContent == "center" then
		offset = extra / 2
	elseif justifyContent == "end" then
		offset = extra
	elseif justifyContent == "space-between" and itemCount > 1 then
		gap = baseGap + (extra / (itemCount - 1))
	elseif justifyContent == "space-around" and itemCount > 0 then
		gap = baseGap + (extra / itemCount)
		offset = extra / (2 * itemCount)
	elseif justifyContent == "space-evenly" and itemCount > 0 then
		gap = baseGap + (extra / (itemCount + 1))
		offset = extra / (itemCount + 1)
	end

	return offset, gap
end

local function applyFlexContentAlignment(lineSizes, gap, axisSize, alignValue)
	local total = 0
	for _, size in ipairs(lineSizes) do
		total += size
	end
	total += gap * math.max(0, #lineSizes - 1)

	local extra = axisSize - total
	if extra < 0 then
		extra = 0
	end

	local adjustedGap = gap
	local offset = 0
	if alignValue == "center" then
		offset = extra / 2
	elseif alignValue == "end" then
		offset = extra
	elseif alignValue == "space-between" and #lineSizes > 1 then
		adjustedGap = gap + (extra / (#lineSizes - 1))
	elseif alignValue == "space-around" and #lineSizes > 0 then
		adjustedGap = gap + (extra / #lineSizes)
		offset = extra / (2 * #lineSizes)
	elseif alignValue == "space-evenly" and #lineSizes > 0 then
		adjustedGap = gap + (extra / (#lineSizes + 1))
		offset = extra / (#lineSizes + 1)
	elseif alignValue == "stretch" and #lineSizes > 0 then
		local add = extra / #lineSizes
		for i = 1, #lineSizes do
			lineSizes[i] += add
		end
	end

	return offset, adjustedGap
end

local function stripRichTextTags(text)
	if not text or text == "" then
		return ""
	end
	return text:gsub("<[^>]+>", "")
end

local function getFontMeasureKey(item)
	if not item then
		return ""
	end
	if item.Font == Enum.Font.Unknown then
		local face = item.FontFace
		if face then
			return string.format("face:%s|%s|%s", tostring(face.Family), tostring(face.Weight), tostring(face.Style))
		end
	end
	return "font:" .. tostring(item.Font)
end

local function measureTextHeight(item, width)
	if not item or width <= 0 then
		return nil
	end

	local text = item.Text or ""
	if text == "" then
		return 0
	end
	if item.RichText then
		text = stripRichTextTags(text)
	end

	local textSize = item.TextSize > 0 and item.TextSize or 16
	local lineHeight = item.LineHeight
	local padding = item:FindFirstChildOfClass("UIPadding")
	local padX = 0
	local padY = 0
	if padding then
		padX = padding.PaddingLeft.Offset + padding.PaddingRight.Offset
		padY = padding.PaddingTop.Offset + padding.PaddingBottom.Offset
	end

	local wrapWidth = width
	if not item.TextWrapped then
		wrapWidth = 100000
	end
	wrapWidth = math.max(1, wrapWidth - padX)

	local fontKey = getFontMeasureKey(item)
	local cache = TEXT_HEIGHT_CACHE[item]
	if cache
		and cache.width == wrapWidth
		and cache.text == text
		and cache.size == textSize
		and cache.fontKey == fontKey
		and cache.lineHeight == lineHeight
		and cache.richText == item.RichText
		and cache.wrapped == item.TextWrapped then
		return cache.height
	end

	local bounds = nil
	if item.Font == Enum.Font.Unknown then
		local params = Instance.new("TextBoundsParams")
		params.Text = text
		params.Font = item.FontFace
		params.TextSize = textSize
		params.Size = Vector2.new(wrapWidth, math.huge)
		local ok, result = pcall(TextService.GetTextBoundsAsync, TextService, params)
		if ok then
			bounds = result
		end
		params:Destroy()
	else
		local ok, result = pcall(TextService.GetTextSize, TextService, text, textSize, item.Font, Vector2.new(wrapWidth, math.huge))
		if ok then
			bounds = result
		end
	end
	if not bounds then
		return nil
	end

	local height = bounds.Y
	if lineHeight and lineHeight > 0 then
		height *= lineHeight
	end
	height += padY

	TEXT_HEIGHT_CACHE[item] = {
		width = wrapWidth,
		text = text,
		size = textSize,
		fontKey = fontKey,
		lineHeight = lineHeight,
		richText = item.RichText,
		wrapped = item.TextWrapped,
		height = height,
	}

	return height
end

local function measureTextMinWidth(item)
	if not item then
		return nil
	end
	if not (item:IsA("TextLabel") or item:IsA("TextButton") or item:IsA("TextBox")) then
		return nil
	end

	local text = item.Text or ""
	if text == "" then
		return 0
	end
	if item.RichText then
		text = stripRichTextTags(text)
	end

	local textSize = item.TextSize > 0 and item.TextSize or 16
	local fontKey = getFontMeasureKey(item)
	local wrapped = item.TextWrapped
	local cache = TEXT_MINWIDTH_CACHE[item]
	if cache
		and cache.text == text
		and cache.size == textSize
		and cache.fontKey == fontKey
		and cache.richText == item.RichText
		and cache.wrapped == wrapped then
		local padX = getBoxMetrics(item)
		return cache.width + padX
	end

	local function measureWidth(str)
		local function measureWithFontEnum(fontEnum)
			local ok, result = pcall(TextService.GetTextSize, TextService, str, textSize, fontEnum, Vector2.new(100000, math.huge))
			if ok and result then
				return result.X
			end
			return nil
		end

		local function measureWithFontFace()
			local ok, params = pcall(Instance.new, "TextBoundsParams")
			if not ok or not params then
				return nil
			end
			params.Text = str
			params.Font = item.FontFace
			params.TextSize = textSize
			params.Size = Vector2.new(100000, math.huge)
			local okBounds, result = pcall(TextService.GetTextBoundsAsync, TextService, params)
			params:Destroy()
			if okBounds and result then
				return result.X
			end
			return nil
		end

		if item.Font == Enum.Font.Unknown then
			local width = measureWithFontFace()
			if width then
				return width
			end
			return measureWithFontEnum(Enum.Font.SourceSans)
		end

		local width = measureWithFontEnum(item.Font)
		if width then
			return width
		end

		return measureWithFontEnum(Enum.Font.SourceSans)
	end

	local width = 0
	if wrapped then
		for token in text:gmatch("%S+") do
			local w = measureWidth(token)
			if w and w > width then
				width = w
			end
		end
		if width <= 0 then
			width = measureWidth(text) or 0
		end
	else
		width = measureWidth(text) or 0
	end

	TEXT_MINWIDTH_CACHE[item] = {
		text = text,
		size = textSize,
		fontKey = fontKey,
		richText = item.RichText,
		wrapped = wrapped,
		width = width,
	}

	local padX = getBoxMetrics(item)
	return width + padX
end

local queueFlexLayout
local applyFlexLayout
local function processFlexQueue()
	if FLEX_LAYOUT_PROCESSING then
		return
	end
	FLEX_LAYOUT_PROCESSING = true

	local pending = {}
	for gui in pairs(FLEX_LAYOUT_QUEUE) do
		pending[#pending + 1] = gui
		FLEX_LAYOUT_QUEUE[gui] = nil
	end

	local function getDepth(instance)
		local depth = 0
		local current = instance
		while current and current.Parent do
			depth += 1
			current = current.Parent
		end
		return depth
	end

	table.sort(pending, function(a, b)
		return getDepth(a) > getDepth(b)
	end)

	for _, gui in ipairs(pending) do
		if gui and gui.Parent then
			applyFlexLayout(gui)
		end
	end

	FLEX_LAYOUT_PROCESSING = false
	if next(FLEX_LAYOUT_QUEUE) == nil and FLEX_LAYOUT_HEARTBEAT then
		FLEX_LAYOUT_HEARTBEAT:Disconnect()
		FLEX_LAYOUT_HEARTBEAT = nil
	end
end

applyFlexLayout = function(gui)
	if not gui or not gui.Parent then
		return
	end

	local styles = HttpService:JSONDecode(gui:GetAttribute("BaseCssStyles") or "{}")
	local display = (styles.display or gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display ~= "flex" and display ~= "inline-flex" then
		return
	end

	if FLEX_LAYOUT_APPLYING[gui] then
		FLEX_LAYOUT_PENDING[gui] = true
		return
	end
	FLEX_LAYOUT_APPLYING[gui] = true

	local direction = tostring(styles["flex-direction"] or gui:GetAttribute("FlexDirection") or "row"):lower()
	local wrap = tostring(styles["flex-wrap"] or gui:GetAttribute("FlexWrap") or "nowrap"):lower()
	local justifyContent = normalizeAlignValue(styles["justify-content"] or gui:GetAttribute("FlexJustifyContent"), "start")
	local alignItems = normalizeAlignValue(styles["align-items"] or gui:GetAttribute("FlexAlignItems"), "stretch")
	local alignContent = normalizeAlignValue(styles["align-content"] or gui:GetAttribute("FlexAlignContent"), "stretch")

	local paddingLeft, paddingRight, paddingTop, paddingBottom = getPaddingOffsets(gui)
	local posLeft, posRight, posTop, posBottom = getPositionOffsets(gui)
	local innerWidth = math.max(0, gui.AbsoluteSize.X - paddingLeft - paddingRight)
	local innerHeight = math.max(0, gui.AbsoluteSize.Y - paddingTop - paddingBottom)

	local gapStyles = {
		["gap"] = styles["gap"] or gui:GetAttribute("FlexGap"),
		["row-gap"] = styles["row-gap"] or styles["grid-row-gap"] or gui:GetAttribute("FlexRowGap"),
		["column-gap"] = styles["column-gap"] or styles["grid-column-gap"] or gui:GetAttribute("FlexColumnGap"),
	}
	local columnGap, rowGap = parseGapValues(gapStyles, innerWidth, innerHeight, 16)

	local isRow = direction == "row" or direction == "row-reverse"
	local isReverse = direction == "row-reverse" or direction == "column-reverse"
	local wrapReverse = wrap == "wrap-reverse"
	local mainGap = isRow and columnGap or rowGap
	local crossGap = isRow and rowGap or columnGap
	local mainSize = isRow and innerWidth or innerHeight
	local crossSize = isRow and innerHeight or innerWidth
	if isRow and mainSize <= 0 then
		FLEX_LAYOUT_APPLYING[gui] = nil
		if queueFlexLayout then
			queueFlexLayout(gui)
		end
		return
	elseif (not isRow) and crossSize <= 0 then
		FLEX_LAYOUT_APPLYING[gui] = nil
		if queueFlexLayout then
			queueFlexLayout(gui)
		end
		return
	end
	local function isAutoAxis(axisStyle)
		if axisStyle == nil then
			return true
		end
		return tostring(axisStyle):lower() == "auto"
	end

	local autoMainSize = false
	do
		local axisKey = isRow and "width" or "height"
		local axisStyle = styles and styles[axisKey]
		local axisAuto = isAutoAxis(axisStyle)
		if isRow then
			autoMainSize = (display == "inline-flex") and axisAuto
		else
			autoMainSize = axisAuto
		end
	end
	local autoCrossSize = false
	do
		local axisKey = isRow and "height" or "width"
		local axisStyle = styles and styles[axisKey]
		local axisAuto = isAutoAxis(axisStyle)
		if isRow then
			autoCrossSize = axisAuto
		else
			autoCrossSize = (display == "inline-flex") and axisAuto
		end
	end
	local layoutMainSize = autoMainSize and math.huge or mainSize

	local items = {}
	for _, child in ipairs(gui:GetChildren()) do
		if child:IsA("GuiObject") then
			local childDisplay = tostring(child:GetAttribute("ComputedDisplay") or ""):lower()
			if childDisplay ~= "none" then
				local positionType = tostring(child:GetAttribute("Position") or ""):lower()
				if positionType ~= "absolute" and positionType ~= "fixed" then
					table.insert(items, child)
				end
			end
		end
	end

	table.sort(items, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)

	local itemDataList = {}
	for _, item in ipairs(items) do
		local itemStyles = HttpService:JSONDecode(item:GetAttribute("BaseCssStyles") or "{}")
		local baseFontSize = 16
		if item:IsA("TextLabel") or item:IsA("TextButton") or item:IsA("TextBox") then
			baseFontSize = item.TextSize > 0 and item.TextSize or 16
		end

		local flexGrow = resolveFlexNumber(itemStyles["flex-grow"] or item:GetAttribute("FlexGrow"), 0)
		local flexShrink = resolveFlexNumber(itemStyles["flex-shrink"] or item:GetAttribute("FlexShrink"), 1)
		local flexBasisValue = itemStyles["flex-basis"] or item:GetAttribute("FlexBasis")
		local basis = resolveFlexBasis(flexBasisValue, mainSize, baseFontSize, item)
		local axisKey = isRow and "width" or "height"
		if not basis then
			basis = resolveAxisSizeFromStyles(itemStyles, axisKey, mainSize, baseFontSize, item)
		end
		local hasExplicitMain = basis ~= nil

		if not FLEX_INTRINSIC_SIZES[item] then
			updateIntrinsicSize(item, true)
		end
		local preferredX, preferredY = getPreferredSize(item)
		local intrinsicX, intrinsicY = getIntrinsicSize(item)
		if preferredX > 0 then
			intrinsicX = preferredX
		end
		if preferredY > 0 then
			intrinsicY = preferredY
		end
		local baseMain = basis or (isRow and intrinsicX or intrinsicY)
		if baseMain < 0 then
			baseMain = 0
		end

		local minX, maxX, minY, maxY = resolveSizeConstraints(item)
		local minMain = isRow and minX or minY
		local maxMain = isRow and maxX or maxY
		local minCross = isRow and minY or minX
		local maxCross = isRow and maxY or maxX
		local minStyleKey = isRow and "min-width" or "min-height"
		local minStyleValue = itemStyles and itemStyles[minStyleKey]
		local minStyleLower = minStyleValue and tostring(minStyleValue):lower() or nil
		if minStyleLower == nil or minStyleLower == "" or minStyleLower == "auto" then
			local autoMin = isRow and measureTextMinWidth(item) or nil
			if autoMin and autoMin > minMain then
				minMain = autoMin
			end
		end

		if flexShrink <= 0 then
			minMain = math.max(minMain, baseMain)
		end

		if baseMain < minMain then
			baseMain = minMain
		end
		if baseMain > maxMain then
			baseMain = maxMain
		end

		local crossKey = isRow and "height" or "width"
		local explicitCross = resolveAxisSizeFromStyles(itemStyles, crossKey, crossSize, baseFontSize, item)
		local hasExplicitCross = explicitCross ~= nil
		local baseCross = explicitCross
		if baseCross == nil then
			if isRow then
				baseCross = (intrinsicY > 0 and intrinsicY) or item.AbsoluteSize.Y
			else
				baseCross = (intrinsicX > 0 and intrinsicX) or item.AbsoluteSize.X
			end
		end
		if baseCross < 0 then
			baseCross = 0
		end
		if baseCross < minCross then
			baseCross = minCross
		end
		if baseCross > maxCross then
			baseCross = maxCross
		end

		local boxSizing = tostring(item:GetAttribute("BoxSizing") or "content-box")
		if boxSizing ~= "border-box" then
			local extraX, extraY = getBoxExtras(item)
			local extraMain = isRow and extraX or extraY
			local extraCross = isRow and extraY or extraX

			if hasExplicitMain then
				baseMain += extraMain
			end
			if hasExplicitCross then
				baseCross += extraCross
			end

			if minMain > 0 then
				minMain += extraMain
			end
			if minCross > 0 then
				minCross += extraCross
			end
			if maxMain < math.huge then
				maxMain += extraMain
			end
			if maxCross < math.huge then
				maxCross += extraCross
			end

			if baseMain < minMain then
				baseMain = minMain
			end
			if baseMain > maxMain then
				baseMain = maxMain
			end
			if baseCross < minCross then
				baseCross = minCross
			end
			if baseCross > maxCross then
				baseCross = maxCross
			end
		end

		local alignSelf = itemStyles["align-self"] or item:GetAttribute("FlexAlignSelf")
		if alignSelf then
			alignSelf = tostring(alignSelf):lower()
			if alignSelf == "auto" then
				alignSelf = nil
			else
				alignSelf = normalizeAlignValue(alignSelf, nil)
			end
		end

		local marginTop, marginRight, marginBottom, marginLeft =
			resolveMargins(itemStyles, innerWidth, baseFontSize, item)

		if shouldIgnoreDefaultMargin(itemStyles, item) then
			marginTop = 0
			marginRight = 0
			marginBottom = 0
			marginLeft = 0
		end
		if marginTop == "auto" then
			marginTop = 0
		end
		if marginRight == "auto" then
			marginRight = 0
		end
		if marginBottom == "auto" then
			marginBottom = 0
		end
		if marginLeft == "auto" then
			marginLeft = 0
		end

		local marginMainStart = isRow and marginLeft or marginTop
		local marginMainEnd = isRow and marginRight or marginBottom
		local marginCrossStart = isRow and marginTop or marginLeft
		local marginCrossEnd = isRow and marginBottom or marginRight
		local isTextItem = item:IsA("TextLabel") or item:IsA("TextButton") or item:IsA("TextBox")
		if not isRow and isTextItem and item.TextWrapped then
			local effectiveAlign = alignSelf or alignItems
			local candidateWidth = nil
			if hasExplicitCross then
				candidateWidth = explicitCross
			elseif effectiveAlign == "stretch" and not autoCrossSize then
				candidateWidth = crossSize
			elseif baseCross > 0 then
				candidateWidth = baseCross
			else
				candidateWidth = crossSize
			end

			candidateWidth = math.max(0, candidateWidth or 0)
			if candidateWidth > 0 then
				local measured = measureTextHeight(item, candidateWidth)
				if measured then
					baseMain = measured
					if baseMain < minMain then
						baseMain = minMain
					end
					if baseMain > maxMain then
						baseMain = maxMain
					end
				end
			end
		end

		local outerBaseMain = baseMain + marginMainStart + marginMainEnd

		local autoSize = item.AutomaticSize
		local autoMain = false
		if isRow then
			autoMain = autoSize == Enum.AutomaticSize.X or autoSize == Enum.AutomaticSize.XY
		else
			autoMain = autoSize == Enum.AutomaticSize.Y or autoSize == Enum.AutomaticSize.XY
		end

		table.insert(itemDataList, {
			item = item,
			baseMain = baseMain,
			minMain = minMain,
			maxMain = maxMain,
			flexGrow = flexGrow,
			flexShrink = flexShrink,
			baseCross = baseCross,
			minCross = minCross,
			maxCross = maxCross,
			hasExplicitCross = hasExplicitCross,
			hasExplicitMain = hasExplicitMain,
			autoMain = autoMain,
			alignSelf = alignSelf,
			marginMainStart = marginMainStart,
			marginMainEnd = marginMainEnd,
			marginCrossStart = marginCrossStart,
			marginCrossEnd = marginCrossEnd,
			outerBaseMain = outerBaseMain,
			itemStyles = itemStyles,
		})
	end

	local lines = {}
	local currentLine = { items = {}, baseMain = 0 }

	for _, data in ipairs(itemDataList) do
		if #currentLine.items == 0 then
			table.insert(currentLine.items, data)
			currentLine.baseMain = data.outerBaseMain
		else
			local newBase = currentLine.baseMain + data.outerBaseMain
			local gapAllowance = mainGap * math.max(0, #currentLine.items)
			local requiredMain = newBase + gapAllowance

			local function minSizeForItem(item)
				local base = item.minMain
				if (item.flexShrink or 0) <= 0 then
					base = math.max(base, item.baseMain)
				end
				return base + item.marginMainStart + item.marginMainEnd
			end

			local function computeMinPossible()
				local total = gapAllowance
				for _, item in ipairs(currentLine.items) do
					total += minSizeForItem(item)
				end
				total += minSizeForItem(data)
				return total
			end

			local function canAnyShrink()
				if data.flexShrink and data.flexShrink > 0 then
					return true
				end
				for _, item in ipairs(currentLine.items) do
					if item.flexShrink and item.flexShrink > 0 then
						return true
					end
				end
				return false
			end

			if wrap == "nowrap" then
				table.insert(currentLine.items, data)
				currentLine.baseMain = currentLine.baseMain + data.outerBaseMain
			elseif requiredMain <= layoutMainSize then
				table.insert(currentLine.items, data)
				currentLine.baseMain = currentLine.baseMain + data.outerBaseMain
			else
				table.insert(lines, currentLine)
				currentLine = { items = { data }, baseMain = data.outerBaseMain }
			end
		end
	end
	if #currentLine.items > 0 then
		table.insert(lines, currentLine)
	end

	local lineCrossSizes = table.create(#lines)
	local lineItemSizes = table.create(#lines)

	for lineIndex, line in ipairs(lines) do
		local sizes = table.create(#line.items)
		local totalBase = 0
		local totalMarginsMain = 0
		for i, data in ipairs(line.items) do
			sizes[i] = data.baseMain
			totalBase += sizes[i]
			totalMarginsMain += data.marginMainStart + data.marginMainEnd
		end

		local totalGap = mainGap * math.max(0, #line.items - 1)
		local available = math.max(0, mainSize - totalGap - totalMarginsMain)
		if autoMainSize then
			available = totalBase
		end

		if not autoMainSize then
			if totalBase < available then
				local remaining = available - totalBase
				local active = {}
				for i, data in ipairs(line.items) do
					if data.flexGrow > 0 and sizes[i] < data.maxMain then
						table.insert(active, i)
					end
				end

				local guard = 0
				while remaining > 0 and #active > 0 and guard < 10 do
					guard += 1
					local totalGrow = 0
					for _, idx in ipairs(active) do
						totalGrow += line.items[idx].flexGrow
					end

					if totalGrow <= 0 then
						break
					end

					local used = 0
					local newActive = {}
					for _, idx in ipairs(active) do
						local data = line.items[idx]
						local add = remaining * (data.flexGrow / totalGrow)
						local target = sizes[idx] + add
						if target > data.maxMain then
							used += (data.maxMain - sizes[idx])
							sizes[idx] = data.maxMain
						else
							used += add
							sizes[idx] = target
							table.insert(newActive, idx)
						end
					end

					if used <= 0 then
						break
					end
					remaining = remaining - used
					if #newActive == #active then
						break
					end
					active = newActive
				end
			elseif totalBase > available then
				local overflow = totalBase - available
				local active = {}
				for i, data in ipairs(line.items) do
					if data.flexShrink > 0 and sizes[i] > data.minMain then
						table.insert(active, i)
					end
				end

				local guard = 0
				while overflow > 0 and #active > 0 and guard < 10 do
					guard += 1
					local totalShrinkFactor = 0
					for _, idx in ipairs(active) do
						local data = line.items[idx]
						totalShrinkFactor += data.flexShrink * sizes[idx]
					end

					if totalShrinkFactor <= 0 then
						break
					end

					local used = 0
					local newActive = {}
					for _, idx in ipairs(active) do
						local data = line.items[idx]
						local factor = data.flexShrink * sizes[idx]
						local reduce = overflow * (factor / totalShrinkFactor)
						local target = sizes[idx] - reduce
						if target < data.minMain then
							used += (sizes[idx] - data.minMain)
							sizes[idx] = data.minMain
						else
							used += reduce
							sizes[idx] = target
							table.insert(newActive, idx)
						end
					end

					if used <= 0 then
						break
					end
					overflow = overflow - used
					if #newActive == #active then
						break
					end
					active = newActive
				end
			end
		end

		local lineCross = 0
		for i, data in ipairs(line.items) do
			local cross = data.baseCross
			if isRow then
				local item = data.item
				if item:IsA("TextLabel") or item:IsA("TextButton") or item:IsA("TextBox") then
					if (not data.hasExplicitCross) and item.TextWrapped then
						local measured = measureTextHeight(item, sizes[i])
						if measured then
							cross = measured
						end
					end
				end
			end
			if cross < data.minCross then
				cross = data.minCross
			elseif cross > data.maxCross then
				cross = data.maxCross
			end
			line.items[i].computedCross = cross
			local outerCross = cross + data.marginCrossStart + data.marginCrossEnd
			if outerCross > lineCross then
				lineCross = outerCross
			end
		end

		lineCrossSizes[lineIndex] = lineCross
		lineItemSizes[lineIndex] = sizes
	end

	local rawLineCrossSizes = table.clone(lineCrossSizes)
	local contentMain = 0
	for lineIndex, line in ipairs(lines) do
		local sizes = lineItemSizes[lineIndex]
		local totalMain = 0
		local totalMargins = 0
		for i, data in ipairs(line.items) do
			totalMain += sizes[i] or 0
			totalMargins += data.marginMainStart + data.marginMainEnd
		end
		local gaps = mainGap * math.max(0, #line.items - 1)
		local lineMain = totalMain + totalMargins + gaps
		if lineMain > contentMain then
			contentMain = lineMain
		end
	end

	local contentCross = 0
	for _, size in ipairs(rawLineCrossSizes) do
		contentCross += size
	end
	if #rawLineCrossSizes > 1 then
		contentCross += crossGap * (#rawLineCrossSizes - 1)
	end

	local computedWidth
	local computedHeight
	if isRow then
		computedWidth = autoMainSize and (contentMain + paddingLeft + paddingRight) or (mainSize + paddingLeft + paddingRight)
		computedHeight = autoCrossSize and (contentCross + paddingTop + paddingBottom) or (crossSize + paddingTop + paddingBottom)
	else
		computedWidth = autoCrossSize and (contentCross + paddingLeft + paddingRight) or (crossSize + paddingLeft + paddingRight)
		computedHeight = autoMainSize and (contentMain + paddingTop + paddingBottom) or (mainSize + paddingTop + paddingBottom)
	end
	if computedWidth and computedWidth > 0 then
		setNumberAttributeIfChanged(gui, "_FlexComputedWidth", computedWidth)
	end
	if computedHeight and computedHeight > 0 then
		setNumberAttributeIfChanged(gui, "_FlexComputedHeight", computedHeight)
	end

	local targetWidth, targetHeight
	if autoMainSize then
		if isRow then
			targetWidth = contentMain + paddingLeft + paddingRight
			mainSize = contentMain
		else
			targetHeight = contentMain + paddingTop + paddingBottom
			mainSize = contentMain
		end
	end
	if autoCrossSize then
		if isRow then
			targetHeight = contentCross + paddingTop + paddingBottom
			crossSize = contentCross
		else
			targetWidth = contentCross + paddingLeft + paddingRight
			crossSize = contentCross
		end
	end

	-- BUG FIX: Stretch logic for flex items
	-- Previously, stretch only worked for single-line or nowrap containers.
	-- This was incorrect - stretch should work for ALL lines in multi-line wrap.
	-- 
	-- For single-line or nowrap: stretch items to full crossSize of container
	-- For multi-line wrap: each line's items stretch to that line's max height (lineCrossSizes[i])
	-- The actual stretch is applied per-item in the positioning loop below (forceStretchCross)
	--
	-- We only override lineCrossSizes to full crossSize when it's single-line or nowrap,
	-- because in those cases all items should fill the entire cross axis.
	-- For multi-line wrap, lineCrossSizes already contains the correct max height per line.
	if alignItems == "stretch" and not autoCrossSize then
		if #lineCrossSizes == 1 or wrap == "nowrap" then
			-- Single line or nowrap: all items stretch to full container cross size
			for i = 1, #lineCrossSizes do
				lineCrossSizes[i] = crossSize
			end
		end
		-- For multi-line wrap: lineCrossSizes[i] already contains the max height of items in that line
		-- Items will stretch to their line's height via forceStretchCross logic below
	end

	local alignContentValue = alignContent
	local alignAxisSize = crossSize
	if autoCrossSize then
		alignAxisSize = contentCross
		if alignContentValue == "stretch" then
			alignContentValue = "start"
		end
	end
	local crossOffset, adjustedCrossGap = applyFlexContentAlignment(lineCrossSizes, crossGap, alignAxisSize, alignContentValue)

	local linePositions = table.create(#lines)
	if not wrapReverse then
		local pos = crossOffset
		for i, size in ipairs(lineCrossSizes) do
			linePositions[i] = pos
			pos += size + adjustedCrossGap
		end
	else
		local pos = crossSize - crossOffset
		for i, size in ipairs(lineCrossSizes) do
			pos -= size
			linePositions[i] = pos
			pos -= adjustedCrossGap
		end
	end

	for lineIndex, line in ipairs(lines) do
		local sizes = lineItemSizes[lineIndex]
		local totalMain = 0
		for _, size in ipairs(sizes) do
			totalMain += size
		end
		local gapTotal = mainGap * math.max(0, #sizes - 1)
		local totalUsed = totalMain + gapTotal

		local lineMainSize = autoMainSize and totalUsed or mainSize
		local mainOffset, adjustedGap = computeMainAlignment(justifyContent, lineMainSize, totalUsed, mainGap, #sizes)
		local lineCrossSize = lineCrossSizes[lineIndex]
		local lineCrossStart = linePositions[lineIndex]

		if not isReverse then
			local cursor = mainOffset
			for i, data in ipairs(line.items) do
				local item = data.item
				local main = sizes[i]
				local cross = data.computedCross or lineCrossSize
				local alignSelf = data.alignSelf or alignItems
				local autoMainAxis = (not data.hasExplicitMain) and data.autoMain
				local autoCross = isRow
					and (not data.hasExplicitCross)
					and (item.AutomaticSize == Enum.AutomaticSize.Y or item.AutomaticSize == Enum.AutomaticSize.XY)
				if (not isRow) and (not data.hasExplicitMain) then
					if item.AutomaticSize == Enum.AutomaticSize.None then
						item.AutomaticSize = Enum.AutomaticSize.Y
					elseif item.AutomaticSize == Enum.AutomaticSize.X then
						item.AutomaticSize = Enum.AutomaticSize.XY
					end
					autoMainAxis = true
				end
				local forceStretchCross = alignSelf == "stretch" and not data.hasExplicitCross
				if forceStretchCross then
					cross = lineCrossSize - data.marginCrossStart - data.marginCrossEnd
				end
				if cross < data.minCross then
					cross = data.minCross
				elseif cross > data.maxCross then
					cross = data.maxCross
				end

				local outerCross = cross + data.marginCrossStart + data.marginCrossEnd
				local crossOffsetItem = 0
				if alignSelf == "center" then
					crossOffsetItem = (lineCrossSize - outerCross) / 2
				elseif alignSelf == "end" then
					crossOffsetItem = lineCrossSize - outerCross
				end

				local mainDiff = math.abs(main - data.baseMain) > 0.5
				local shouldControlMain = (not data.autoMain) or data.hasExplicitMain or mainDiff
				if not isRow and autoMainAxis then
					shouldControlMain = false
				end
				if shouldControlMain then
					stripAxisFromAutomaticSize(item, isRow and "x" or "y")
				end
				local useAutoCross = autoCross and not forceStretchCross
				if (forceStretchCross or data.hasExplicitCross) and not useAutoCross then
					stripAxisFromAutomaticSize(item, isRow and "y" or "x")
				end

				cursor += data.marginMainStart
				if isRow then
					local nextSize
					if useAutoCross then
						nextSize = UDim2.new(0, main, item.Size.Y.Scale, item.Size.Y.Offset)
					else
						nextSize = UDim2.new(0, main, 0, cross)
					end
					local nextPos = UDim2.new(
						0, posLeft + cursor,
						0, posTop + lineCrossStart + crossOffsetItem + data.marginCrossStart
					)
					local shouldSkipSignal = not autoCross
					if setUDim2IfChanged(item, "Size", nextSize) and shouldSkipSignal then
						FLEX_SKIP_SIZE_UPDATES[item] = 1
					end
					setUDim2IfChanged(item, "Position", nextPos)
				else
					local nextSize
					if autoMainAxis then
						nextSize = UDim2.new(0, cross, item.Size.Y.Scale, item.Size.Y.Offset)
					else
						nextSize = UDim2.new(0, cross, 0, main)
					end
					local nextPos = UDim2.new(
						0, posLeft + lineCrossStart + crossOffsetItem + data.marginCrossStart,
						0, posTop + cursor
					)
					local shouldSkipSignal = not autoMainAxis
					if setUDim2IfChanged(item, "Size", nextSize) and shouldSkipSignal then
						FLEX_SKIP_SIZE_UPDATES[item] = 1
					end
					setUDim2IfChanged(item, "Position", nextPos)
				end

				cursor += main + data.marginMainEnd + adjustedGap
			end
		else
			local cursor = lineMainSize - mainOffset
			for i, data in ipairs(line.items) do
				local item = data.item
				local main = sizes[i]
				local cross = data.computedCross or lineCrossSize
				local alignSelf = data.alignSelf or alignItems
				local autoMainAxis = (not data.hasExplicitMain) and data.autoMain
				local autoCross = isRow
					and (not data.hasExplicitCross)
					and (item.AutomaticSize == Enum.AutomaticSize.Y or item.AutomaticSize == Enum.AutomaticSize.XY)
				if (not isRow) and (not data.hasExplicitMain) then
					if item.AutomaticSize == Enum.AutomaticSize.None then
						item.AutomaticSize = Enum.AutomaticSize.Y
					elseif item.AutomaticSize == Enum.AutomaticSize.X then
						item.AutomaticSize = Enum.AutomaticSize.XY
					end
					autoMainAxis = true
				end
				local forceStretchCross = alignSelf == "stretch" and not data.hasExplicitCross
				if forceStretchCross then
					cross = lineCrossSize - data.marginCrossStart - data.marginCrossEnd
				end
				if cross < data.minCross then
					cross = data.minCross
				elseif cross > data.maxCross then
					cross = data.maxCross
				end

				local outerCross = cross + data.marginCrossStart + data.marginCrossEnd
				local crossOffsetItem = 0
				if alignSelf == "center" then
					crossOffsetItem = (lineCrossSize - outerCross) / 2
				elseif alignSelf == "end" then
					crossOffsetItem = lineCrossSize - outerCross
				end

				cursor -= main + data.marginMainEnd

				local mainDiff = math.abs(main - data.baseMain) > 0.5
				local shouldControlMain = (not data.autoMain) or data.hasExplicitMain or mainDiff
				if not isRow and autoMainAxis then
					shouldControlMain = false
				end
				if shouldControlMain then
					stripAxisFromAutomaticSize(item, isRow and "x" or "y")
				end
				local useAutoCross = autoCross and not forceStretchCross
				if (forceStretchCross or data.hasExplicitCross) and not useAutoCross then
					stripAxisFromAutomaticSize(item, isRow and "y" or "x")
				end

				if isRow then
					local nextSize
					if useAutoCross then
						nextSize = UDim2.new(0, main, item.Size.Y.Scale, item.Size.Y.Offset)
					else
						nextSize = UDim2.new(0, main, 0, cross)
					end
					local nextPos = UDim2.new(
						0, posLeft + cursor,
						0, posTop + lineCrossStart + crossOffsetItem + data.marginCrossStart
					)
					local shouldSkipSignal = not autoCross
					if setUDim2IfChanged(item, "Size", nextSize) and shouldSkipSignal then
						FLEX_SKIP_SIZE_UPDATES[item] = 1
					end
					setUDim2IfChanged(item, "Position", nextPos)
				else
					local nextSize
					if autoMainAxis then
						nextSize = UDim2.new(0, cross, item.Size.Y.Scale, item.Size.Y.Offset)
					else
						nextSize = UDim2.new(0, cross, 0, main)
					end
					local nextPos = UDim2.new(
						0, posLeft + lineCrossStart + crossOffsetItem + data.marginCrossStart,
						0, posTop + cursor
					)
					local shouldSkipSignal = not autoMainAxis
					if setUDim2IfChanged(item, "Size", nextSize) and shouldSkipSignal then
						FLEX_SKIP_SIZE_UPDATES[item] = 1
					end
					setUDim2IfChanged(item, "Position", nextPos)
				end

				cursor -= data.marginMainStart + adjustedGap
			end
		end
	end

	if targetWidth or targetHeight then
		local nextSize = gui.Size
		if targetWidth then
			stripAxisFromAutomaticSize(gui, "x")
			nextSize = UDim2.new(0, math.max(0, targetWidth), nextSize.Y.Scale, nextSize.Y.Offset)
		end
		if targetHeight then
			stripAxisFromAutomaticSize(gui, "y")
			nextSize = UDim2.new(nextSize.X.Scale, nextSize.X.Offset, 0, math.max(0, targetHeight))
		end
		setUDim2IfChanged(gui, "Size", nextSize)
	end

	FLEX_LAYOUT_APPLYING[gui] = nil
	if FLEX_LAYOUT_PENDING[gui] then
		FLEX_LAYOUT_PENDING[gui] = nil
		if queueFlexLayout then
			queueFlexLayout(gui)
		end
	end
end

queueFlexLayout = function(gui)
	if not gui or not gui.Parent then
		return
	end
	FLEX_LAYOUT_QUEUE[gui] = true
	if not FLEX_LAYOUT_HEARTBEAT then
		FLEX_LAYOUT_HEARTBEAT = RunService.Heartbeat:Connect(processFlexQueue)
	end
end

local function setupFlexLayout(gui)
	local display = tostring(gui:GetAttribute("ComputedDisplay") or ""):lower()
	if display ~= "flex" and display ~= "inline-flex" then
		return
	end

	if gui:GetAttribute("FlexLayoutEnabled") then
		queueFlexLayout(gui)
		return
	end

	gui:SetAttribute("FlexLayoutEnabled", true)
	queueFlexLayout(gui)

	registerConnection(gui, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		queueFlexLayout(gui)
	end))

	registerConnection(gui, gui.ChildAdded:Connect(function(child)
		queueFlexLayout(gui)
		if child:IsA("GuiObject") then
			local conn = child:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
				local skip = FLEX_SKIP_SIZE_UPDATES[child]
				if skip then
					if skip <= 1 then
						FLEX_SKIP_SIZE_UPDATES[child] = nil
					else
						FLEX_SKIP_SIZE_UPDATES[child] = skip - 1
					end
					queueFlexLayout(gui)
					return
				end
				updateIntrinsicSize(child, false)
				queueFlexLayout(gui)
			end)
			FLEX_CHILD_SIZE_CONNECTIONS[child] = conn
			registerConnection(child, conn)
			updateIntrinsicSize(child, false)
		end
	end))

	registerConnection(gui, gui.ChildRemoved:Connect(function(child)
		queueFlexLayout(gui)
		local conn = FLEX_CHILD_SIZE_CONNECTIONS[child]
		if conn then
			conn:Disconnect()
			unregisterConnection(child, conn)
			FLEX_CHILD_SIZE_CONNECTIONS[child] = nil
		end
	end))

	for _, child in ipairs(gui:GetChildren()) do
		if child:IsA("GuiObject") and not FLEX_CHILD_SIZE_CONNECTIONS[child] then
			local conn = child:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
				local skip = FLEX_SKIP_SIZE_UPDATES[child]
				if skip then
					if skip <= 1 then
						FLEX_SKIP_SIZE_UPDATES[child] = nil
					else
						FLEX_SKIP_SIZE_UPDATES[child] = skip - 1
					end
					queueFlexLayout(gui)
					return
				end
				updateIntrinsicSize(child, false)
				queueFlexLayout(gui)
			end)
			FLEX_CHILD_SIZE_CONNECTIONS[child] = conn
			registerConnection(child, conn)
			updateIntrinsicSize(child, false)
		end
	end
end

-- reconstructHtml
---------------------------------------------------------
-- Enhanced HTML reconstruction with better inline element handling

local function applyCellPadding(tableGui)
	local padding = tableGui:GetAttribute("CellPadding")
	if not padding then return end

	local function applyToCell(cell)
		if cell:GetAttribute("HtmlTag") == "td" or cell:GetAttribute("HtmlTag") == "th" or cell:GetAttribute("HtmlTag") == "tr" then
			local uiPadding = cell:FindFirstChildOfClass("UIPadding")
			if not uiPadding then
				uiPadding = Instance.new("UIPadding")
				uiPadding.Parent = cell
			end
			uiPadding.PaddingTop = UDim.new(0, padding)
			uiPadding.PaddingBottom = UDim.new(0, padding)
			uiPadding.PaddingLeft = UDim.new(0, padding)
			uiPadding.PaddingRight = UDim.new(0, padding)
		end
	end

	-- Recursively apply to all cells in the table
	for _, child in ipairs(tableGui:GetDescendants()) do
		applyToCell(child)
	end
end

Layout.equalizeTableColumnWidths = equalizeTableColumnWidths
Layout.applyGridLayout = applyGridLayout
Layout.queueGridLayout = queueGridLayout
Layout.setupGridLayout = setupGridLayout
Layout.applyFlexLayout = applyFlexLayout
Layout.queueFlexLayout = queueFlexLayout
Layout.setupFlexLayout = setupFlexLayout
Layout.applyCellPadding = applyCellPadding

return Layout
