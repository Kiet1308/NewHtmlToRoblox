local ComponentRegistry = require("../ComponentRegistry")
local JSEngine = require("../JSEngine")
local Css = require("./Css")
local StyleHandlers = require("./StyleHandlers")

local warnUnsupportedCssProperty = Css.warnUnsupportedCssProperty
local STYLE_HANDLERS = StyleHandlers

local ATTRIBUTE_HANDLERS = {
	id = function(gui, value)
		gui.Name = tostring(value)
	end,

	type = function(gui, value)
		local v = tostring(value):lower()
		if v == "hidden" then
			gui.Visible = false
		elseif v == "submit" or v == "text" or v == "password" or v == "radio" then
			-- Valid input types, handled by ComponentRegistry
		else
			warn(("HTMLToRoblox: Unsupported property '%s' for 'type' attribute."):format(value))
		end
	end,

	value = function(gui, value)
		if gui:IsA("TextBox") or gui:IsA("TextButton") then
			gui.Text = tostring(value)
		end
		gui:SetAttribute("Value", value) -- Store value for radio buttons
	end,

	placeholder = function(gui, value)
		if gui:IsA("TextBox") then
			gui.PlaceholderText = tostring(value)
		end
	end,

	["for"] = function(gui, value)
		if gui:GetAttribute("HtmlTag") == "label" then
			gui:SetAttribute("For", value) -- Store the 'for' attribute to link to input id
		end
	end,

	name = function(gui, value)
		if gui.Name == "" or gui.Name == gui.ClassName then
			gui.Name = tostring(value)
		end
	end,

	onclick = function(gui, value)
		if gui:IsA("GuiButton") or gui:IsA("TextBox") then
			gui.MouseButton1Click:Connect(function()
				warn("Executing onclick: " .. value)
				JSEngine.execute(value)
			end)
		end
	end,
	href = function(gui, value)
		if gui:IsA("GuiButton") or gui:IsA("TextBox") then
			gui.MouseButton1Click:Connect(function()
				warn("Page navigation to", value, "isn't yet supported due to HtmlToRoblox not having support for it quite yet.")
			end)
		end
	end,

	-- Table cell spanning
	colspan = function(gui, value)
		local num = tonumber(value) or 1
		gui:SetAttribute("Colspan", num)
	end,
	rowspan = function(gui, value)
		local num = tonumber(value) or 1
		gui:SetAttribute("Rowspan", num)
	end,

	cellspacing = function(gui, value)
		local spacing = tonumber(value) or 0
		gui:SetAttribute("CellSpacing", spacing)

		-- Apply spacing to table layout if it exists
		local layout = gui:FindFirstChildOfClass("UIListLayout")
		if layout then
			layout.Padding = UDim.new(0, spacing)
		end

		-- Also apply spacing to any existing rows
		for _, child in ipairs(gui:GetChildren()) do
			if child:GetAttribute("HtmlTag") == "tr" or 
				child:GetAttribute("HtmlTag") == "thead" or 
				child:GetAttribute("HtmlTag") == "tbody" or 
				child:GetAttribute("HtmlTag") == "tfoot" then
				local rowLayout = child:FindFirstChildOfClass("UIListLayout")
				if rowLayout then
					rowLayout.Padding = UDim.new(0, spacing)
				end
			end
		end
	end,

	cellpadding = function(gui, value)
		local padding = tonumber(value) or 0
		gui:SetAttribute("CellPadding", padding)
	end,

	border = function(gui, value)
		local thickness = tonumber(value) or 1
		local stroke = gui:FindFirstChildOfClass("UIStroke")
		if not stroke then
			stroke = Instance.new("UIStroke")
			stroke.Parent = gui
		end
		stroke.Thickness = thickness
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.LineJoinMode = Enum.LineJoinMode.Miter
		stroke.Color = ComponentRegistry.parseColor("gray") or Color3.fromRGB(0, 0, 0)
	end,

	-- Dimensions via attribute
	width = function(gui, value)
		local num, unit = tostring(value):match("^(%d+)(px|%%)$")
		if num then
			num = tonumber(num)
			if unit == "px" then
				gui.Size = UDim2.new(0, num, gui.Size.Y.Scale, gui.Size.Y.Offset)
			else
				gui.Size = UDim2.new(num / 100, 0, gui.Size.Y.Scale, gui.Size.Y.Offset)
			end
		end
	end,
	height = function(gui, value)
		local num, unit = tostring(value):match("^(%d+)(px|%%)$")
		if num then
			num = tonumber(num)
			if unit == "px" then
				gui.Size = UDim2.new(gui.Size.X.Scale, gui.Size.X.Offset, 0, num)
			else
				gui.Size = UDim2.new(gui.Size.X.Scale, gui.Size.X.Offset, num / 100, 0)
			end
		end
	end,

	size = function(gui, value)
		if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
			local computedSize = math.floor(2.6667 * value + 7.333 + 0.5)

			if computedSize < 10 then
				computedSize = 10
			elseif computedSize > 18 then
				computedSize = 18
			end

			gui.TextSize = computedSize
		end
	end,

	bgcolor = function(gui, value)
		local color = ComponentRegistry.parseColor(value)
		if color and gui.BackgroundColor3 then
			gui.BackgroundColor3 = color
			gui.BackgroundTransparency = 0
		end
	end,

	class = function(gui, value)
		gui:SetAttribute("CssClasses", tostring(value))

		if gui.Name == "" or gui.Name == gui.ClassName then
			local firstName = tostring(value):match("^%s*(%S+)")
			if firstName then
				gui.Name = firstName
			end
		end
	end,

	style = function(gui, value, parent)
		-- Parse inline CSS style attribute
		-- Format: "property: value; property: value;"
		local styleString = tostring(value)
		
		-- Split by semicolon to get individual property declarations
		for declaration in styleString:gmatch("[^;]+") do
			-- Trim whitespace
			declaration = declaration:match("^%s*(.-)%s*$")
			if declaration and declaration ~= "" then
				-- Split by colon to get property and value
				local colonPos = declaration:find(":")
				if colonPos then
					local property = declaration:sub(1, colonPos - 1):match("^%s*(.-)%s*$")
					local cssValue = declaration:sub(colonPos + 1):match("^%s*(.-)%s*$")
					
					if property and cssValue and property ~= "" and cssValue ~= "" then
						-- Convert property to lowercase for handler lookup
						local propertyLower = property:lower()
						
						-- Apply the style using existing STYLE_HANDLERS
						local handler = STYLE_HANDLERS[propertyLower]
						if handler and type(handler) == "function" then
							local success, error = pcall(handler, gui, cssValue, parent)
							if not success then
								warn("HTMLToRoblox: Error applying style property '" .. property .. "': " .. tostring(error))
							end
						else
							-- Only warn for properties that don't have handlers and aren't data attributes
							if not propertyLower:match("^data%-") then
								warnUnsupportedCssProperty(property, cssValue)
							end
						end
					end
				else
					warn("HTMLToRoblox: Invalid CSS declaration in style attribute: '" .. declaration .. "' (missing colon)")
				end
			end
		end
	end,

		-- Common HTML attributes that need handling
		target = function(gui, value)
			-- Store target attribute for links (e.g., _blank, _self)
			gui:SetAttribute("Target", tostring(value))
		end,
	
		alt = function(gui, value)
			-- Alt text for images and other elements
			gui:SetAttribute("Alt", tostring(value))
			-- Could be used for accessibility or tooltip text
		end,
	
		action = function(gui, value)
			-- Form action URL
			gui:SetAttribute("Action", tostring(value))
		end,
	
		clear = function(gui, value)
			-- CSS clear property equivalent for <br clear="...">
			gui:SetAttribute("Clear", tostring(value))
		end,
	
		valign = function(gui, value)
			-- Vertical alignment for table elements
			local val = tostring(value):lower()
			gui:SetAttribute("VAlign", val)
			
			-- Try to apply to layout if it's a table row/cell
			if val == "top" then
				local layout = gui:FindFirstChildOfClass("UIListLayout")
				if layout then
					layout.VerticalAlignment = Enum.VerticalAlignment.Top
				end
			elseif val == "middle" or val == "center" then
				local layout = gui:FindFirstChildOfClass("UIListLayout")
				if layout then
					layout.VerticalAlignment = Enum.VerticalAlignment.Center
				end
			elseif val == "bottom" then
				local layout = gui:FindFirstChildOfClass("UIListLayout")
				if layout then
					layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
				end
			end
		end,
	
		align = function(gui, value)
			-- Horizontal alignment for table elements and other content
			local val = tostring(value):lower()
			gui:SetAttribute("Align", val)
			
			-- Apply to text elements
			if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
				if val == "left" then
					gui.TextXAlignment = Enum.TextXAlignment.Left
				elseif val == "center" then
					gui.TextXAlignment = Enum.TextXAlignment.Center
				elseif val == "right" then
					gui.TextXAlignment = Enum.TextXAlignment.Right
				end
			end
			
			-- Apply to layout elements
			local layout = gui:FindFirstChildOfClass("UIListLayout")
			if layout then
				if val == "left" then
					layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
				elseif val == "center" then
					layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
				elseif val == "right" then
					layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
				end
			end
		end,
	
		nowrap = function(gui, value)
		-- Prevent text wrapping (equivalent to CSS white-space: nowrap)
		gui:SetAttribute("NoWrap", tostring(value))
		
		-- Apply to text elements
		if gui:IsA("TextLabel") or gui:IsA("TextButton") or gui:IsA("TextBox") then
			gui.TextWrapped = false
		end
	end,

	-- Additional missing attribute handlers for DuckDuckGo
	title = function(gui, value)
		gui:SetAttribute("Title", tostring(value))
	end,

	method = function(gui, value)
		gui:SetAttribute("Method", tostring(value))
	end,

	autocomplete = function(gui, value)
		gui:SetAttribute("Autocomplete", tostring(value))
	end,

	autofocus = function(gui, value)
		gui:SetAttribute("Autofocus", tostring(value))
	end,
}
return ATTRIBUTE_HANDLERS
