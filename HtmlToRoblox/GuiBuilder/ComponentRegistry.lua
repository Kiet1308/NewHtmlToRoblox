-----------------------------------------------------------
-- Services
-----------------------------------------------------------
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")

-----------------------------------------------------------
-- Variables
-----------------------------------------------------------
local ComponentRegistry = {}

-----------------------------------------------------------
-- Component Registry
-----------------------------------------------------------
ComponentRegistry.registry = {
	h1 = {
		create = function(props) 
			local label = Instance.new("TextLabel") 
			label.AutomaticSize = Enum.AutomaticSize.Y
			label.Text = props.text or ""
			label.RichText = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextYAlignment = Enum.TextYAlignment.Top
			label.TextWrapped = true
			label.FontFace = Font.new(
				"rbxasset://fonts/families/SourceSansPro.json",
				Enum.FontWeight.Bold,
				Enum.FontStyle.Normal
			)

			return label 
		end,
		defaults = { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(0, 0, 0), TextSize = 32, Size = UDim2.new(1, 0, 0, 0) },
	},
	h2 = {
		create = function(props) 
			local label = Instance.new("TextLabel") 
			label.AutomaticSize = Enum.AutomaticSize.Y
			label.Text = props.text or ""
			label.RichText = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextYAlignment = Enum.TextYAlignment.Top
			label.TextWrapped = true
			label.FontFace = Font.new(
    "rbxasset://fonts/families/SourceSansPro.json",
    Enum.FontWeight.Bold,
    Enum.FontStyle.Normal
)
			return label 
		end,
		defaults = { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(0, 0, 0), TextSize = 28, Size = UDim2.new(1, 0, 0, 0) },
	},
	h3 = {
		create = function(props) 
			local label = Instance.new("TextLabel") 
			label.AutomaticSize = Enum.AutomaticSize.Y
			label.Text = props.text or ""
			label.RichText = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextYAlignment = Enum.TextYAlignment.Top
			label.TextWrapped = true
			return label 
		end,
		defaults = { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(0, 0, 0), TextSize = 24, Size = UDim2.new(1, 0, 0, 0) },
	},
	h4 = {
		create = function(props) 
			local label = Instance.new("TextLabel") 
			label.AutomaticSize = Enum.AutomaticSize.Y
			label.Text = props.text or ""
			label.RichText = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextYAlignment = Enum.TextYAlignment.Top
			label.TextWrapped = true
			return label 
		end,
		defaults = { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(0, 0, 0), TextSize = 20, Size = UDim2.new(1, 0, 0, 0) },
	},
	h5 = {
		create = function(props) 
			local label = Instance.new("TextLabel") 
			label.AutomaticSize = Enum.AutomaticSize.Y
			label.Text = props.text or ""
			label.RichText = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextYAlignment = Enum.TextYAlignment.Top
			label.TextWrapped = true
			return label 
		end,
		defaults = { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(0, 0, 0), TextSize = 18, Size = UDim2.new(1, 0, 0, 0) },
	},
	h6 = {
		create = function(props) 
			local label = Instance.new("TextLabel") 
			label.AutomaticSize = Enum.AutomaticSize.Y
			label.Text = props.text or ""
			label.RichText = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextYAlignment = Enum.TextYAlignment.Top
			label.TextWrapped = true
			return label 
		end,
		defaults = { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(0, 0, 0), TextSize = 16, Size = UDim2.new(1, 0, 0, 0) },
	},

	p = {
		create = function(props) 
			local label = Instance.new("TextLabel") 
			label.AutomaticSize = Enum.AutomaticSize.Y
			label.Text = props.text or ""
			label.RichText = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextYAlignment = Enum.TextYAlignment.Top
			label.TextWrapped = true
			label.FontFace = Font.new(
				"rbxasset://fonts/families/SourceSansPro.json",
				Enum.FontWeight.Regular,
				Enum.FontStyle.Normal
			)

			return label 
		end,
		defaults = { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(51, 51, 51), TextSize = 16, Size = UDim2.new(1, 0, 0, 0) },
	},

	center = {
		create = function(props)
			local frame = Instance.new("Frame")
			frame.AutomaticSize = Enum.AutomaticSize.Y
			frame.Size = UDim2.new(1, 0, 0, 0)
			local layout = Instance.new("UIListLayout")
			layout.Parent = frame
			layout.FillDirection = Enum.FillDirection.Vertical
			layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			return frame
		end,
		defaults = { BackgroundTransparency = 1 },
	},

	font = {
		isRichText = true,
		create = function(props)
			local label = Instance.new("TextLabel")
			label.AutomaticSize = Enum.AutomaticSize.XY
			label.Text = props.text or ""
			label.RichText = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextYAlignment = Enum.TextYAlignment.Top
			label.TextWrapped = false
			return label
		end,
		defaults = { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(0, 0, 0), TextSize = 16, Size = UDim2.new(0, 0, 0, 0) },
	},

	span = {
		isRichText = true,
		create = function(props)
			local label = Instance.new("TextLabel")
			label.AutomaticSize = Enum.AutomaticSize.XY
			label.Text = props.text or ""
			label.RichText = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextYAlignment = Enum.TextYAlignment.Top
			label.TextWrapped = false
			return label
		end,
		defaults = { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(0, 0, 0), TextSize = 16, Size = UDim2.new(0, 0, 0, 0) },
	},
	b = {
		isRichText = true,
		create = function(props)
			local label = Instance.new("TextLabel")
			label.AutomaticSize = Enum.AutomaticSize.XY
			label.Text = props.text or ""
			label.RichText = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextYAlignment = Enum.TextYAlignment.Top
			label.TextWrapped = false
			return label
		end,
		defaults = { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(0, 0, 0), TextSize = 16, Size = UDim2.new(0, 0, 0, 0), Font = Enum.Font.SourceSansBold },
	},
	nobr = {
		isRichText = true,
		create = function(props)
			local label = Instance.new("TextLabel")
			label.AutomaticSize = Enum.AutomaticSize.XY
			label.Text = props.text or ""
			label.RichText = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextYAlignment = Enum.TextYAlignment.Top
			label.TextWrapped = false -- No wrapping for nobr
			return label
		end,
		defaults = { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(0, 0, 0), TextSize = 16, Size = UDim2.new(0, 0, 0, 0) },
	},

	body = {
		create = function(props)
			local frame = Instance.new("Frame")
			frame.Name = "Body"
			frame.AutomaticSize = Enum.AutomaticSize.Y
			frame.Size = UDim2.new(1, 0, 0, 0)
			local layout = Instance.new("UIListLayout")
			layout.Parent = frame
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			return frame
		end,
		defaults = { BackgroundTransparency = 1 },
	},

	main = {
		create = function(props)
			local frame = Instance.new("Frame")
			frame.Name = "Main"
			frame.AutomaticSize = Enum.AutomaticSize.Y
			frame.Size = UDim2.new(1, 0, 0, 0)
			local layout = Instance.new("UIListLayout")
			layout.Parent = frame
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.FillDirection = Enum.FillDirection.Vertical
			layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
			layout.VerticalAlignment = Enum.VerticalAlignment.Top
			return frame
		end,
		defaults = { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0) },
	},

	button = {
		create = function(props)
			local btn = Instance.new("TextButton")
			btn.AutomaticSize = Enum.AutomaticSize.XY
			btn.Text = props.text or "Button"
			btn.RichText = true
			btn.TextWrapped = false

			local padding = Instance.new("UIPadding")
			padding.Parent = btn
			padding.PaddingLeft = UDim.new(0, 6)
			padding.PaddingRight = UDim.new(0, 6)
			padding.PaddingTop = UDim.new(0, 2)
			padding.PaddingBottom = UDim.new(0, 2)

			local corner = Instance.new("UICorner")
			corner.Parent = btn
			corner.CornerRadius = UDim.new(0, 2)

			local stroke = Instance.new("UIStroke")
			stroke.Parent = btn
			stroke.Thickness = 1
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Color = Color3.fromRGB(118, 118, 118)

			return btn
		end,
		defaults = {
			BackgroundColor3 = Color3.fromRGB(240, 240, 240),
			["UIStroke.Color"] = Color3.fromRGB(118, 118, 118),
			TextColor3 = Color3.fromRGB(0, 0, 0),
			TextSize = 14,
			AutoButtonColor = false, },
		hover = {
			BackgroundColor3 = Color3.fromRGB(229, 229, 229),
			["UIStroke.Color"] = Color3.fromRGB(79, 79, 79),
		},
		active = {
			BackgroundColor3 = Color3.fromRGB(245, 245, 245),
			["UIStroke.Color"] = Color3.fromRGB(141, 141, 141),
		},
	},

	input = {
		create = function(props)
			if props.attributes and (props.attributes.type == "text" or props.attributes.type == "search") then
				local textBox = Instance.new("TextBox")
				textBox.Size = UDim2.new(0, 169, 0, 15)
				textBox.AutomaticSize = Enum.AutomaticSize.Y
				textBox.PlaceholderText = props.attributes and props.attributes.placeholder or ""
				textBox.Text = props.attributes and props.attributes.value or ""
				textBox.TextXAlignment = Enum.TextXAlignment.Left
				textBox.ClipsDescendants = true
				textBox.ClearTextOnFocus = false

				local padding = Instance.new("UIPadding")
				padding.Parent = textBox
				padding.PaddingLeft = UDim.new(0, 6)
				padding.PaddingRight = UDim.new(0, 6)
				padding.PaddingTop = UDim.new(0, 2)
				padding.PaddingBottom = UDim.new(0, 2)

				local corner = Instance.new("UICorner")
				corner.Parent = textBox
				corner.CornerRadius = UDim.new(0, 2)

				local stroke = Instance.new("UIStroke")
				stroke.Parent = textBox
				stroke.Thickness = 1
				stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				stroke.Color = Color3.fromRGB(118, 118, 118)

				return textBox
			elseif props.attributes and props.attributes.type == "submit" then
				local buttonProps = {
					text = props.attributes.value or "Submit",
				}
				local buttonGui = ComponentRegistry.registry.button.create(buttonProps)
				return {
					gui = buttonGui,
					defaults = ComponentRegistry.registry.button.defaults,
					hover = ComponentRegistry.registry.button.hover,
					active = ComponentRegistry.registry.button.active,
					transitions = ComponentRegistry.registry.button.transitions,
				}
			elseif props.attributes and props.attributes.type == "radio" then
				local textButton = Instance.new("TextButton")
				textButton.Name = "RadioButton"
				textButton.AutomaticSize = Enum.AutomaticSize.XY
				textButton.BackgroundTransparency = 1
				textButton.Text = ""
				textButton.TextColor3 = Color3.fromRGB(0, 0, 0)
				textButton.TextSize = 0

				local frame = Instance.new("Frame")
				frame.Name = "RadioFrame"
				frame.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
				frame.Size = UDim2.fromOffset(10, 10)
				frame.Position = UDim2.new(0, 0, 0.5, 0)
				frame.AnchorPoint = Vector2.new(0, 0.5)

				local uICorner = Instance.new("UICorner")
				uICorner.Name = "UICorner"
				uICorner.CornerRadius = UDim.new(0.5, 0)
				uICorner.Parent = frame

				local innerFrame = Instance.new("Frame")
				innerFrame.Name = "InnerFrame"
				innerFrame.AnchorPoint = Vector2.new(0.5, 0.5)
				innerFrame.BackgroundColor3 = Color3.new(1, 1, 1)
				innerFrame.Position = UDim2.fromScale(0.5, 0.5)
				innerFrame.Size = UDim2.fromOffset(6, 6)

				local innerUICorner = Instance.new("UICorner")
				innerUICorner.Name = "UICorner"
				innerUICorner.CornerRadius = UDim.new(0.5, 0)
				innerUICorner.Parent = innerFrame

				innerFrame.Parent = frame
				frame.Parent = textButton

				local contentLabel = Instance.new("TextLabel")
				contentLabel.Name = "Content"
				contentLabel.BackgroundTransparency = 1
				contentLabel.Text = props.attributes.label or ""
				contentLabel.FontFace = Font.new("rbxasset://fonts/families/SourceSansPro.json")
				contentLabel.TextColor3 = Color3.fromRGB(0, 0, 0)
				contentLabel.TextSize = 17
				contentLabel.TextXAlignment = Enum.TextXAlignment.Left
				contentLabel.TextWrapped = true
				contentLabel.Size = UDim2.new(0, 0, 0, 0)
				contentLabel.AutomaticSize = Enum.AutomaticSize.XY
				contentLabel.Position = UDim2.new(0, 14, 0.5, 0)
				contentLabel.AnchorPoint = Vector2.new(0, 0.5)
				contentLabel.Parent = textButton

				local uIPadding = Instance.new("UIPadding")
				uIPadding.Name = "UIPadding"
				uIPadding.PaddingLeft = UDim.new(0, 14)
				uIPadding.Parent = textButton

				textButton:SetAttribute("IsSelected", props.attributes.checked or false)
				textButton:SetAttribute("Value", props.attributes.value or "")
				textButton:SetAttribute("Name", props.attributes.name or "")

				return {
					gui = textButton,
					defaults = {
						["RadioFrame.BackgroundColor3"] = Color3.fromRGB(0, 0, 0),
						["RadioFrame.Size"] = UDim2.fromOffset(10, 10),
						["InnerFrame.Size"] = UDim2.fromOffset(6, 6),
						["Content.TextColor3"] = Color3.fromRGB(0, 0, 0),
						["Content.TextSize"] = 17,
						["Content.Font"] = Enum.Font.SourceSans
					},
					hover = {},
					active = {},
					selected = {
						["RadioFrame.BackgroundColor3"] = Color3.fromRGB(0, 128, 255),
						["RadioFrame.Size"] = UDim2.fromOffset(12, 12),
						["InnerFrame.Size"] = UDim2.fromOffset(8, 8)
					},
					selectedHover = {
						["RadioFrame.BackgroundColor3"] = Color3.fromRGB(0, 100, 200),
						["RadioFrame.Size"] = UDim2.fromOffset(12, 12),
						["InnerFrame.Size"] = UDim2.fromOffset(8, 8)
					},
					selectedActive = {
						["RadioFrame.BackgroundColor3"] = Color3.fromRGB(0, 80, 180),
						["RadioFrame.Size"] = UDim2.fromOffset(12, 12),
						["InnerFrame.Size"] = UDim2.fromOffset(8, 8)
					},
					transitions = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
				}
			elseif props.attributes.type == "hidden" then
				return Instance.new("Frame")
			else
				warn("HTMLToRoblox: Unsupported input type '" .. tostring(props.attributes.type) .. "' for 'input'")
				return nil
			end
		end,
		defaults = {
			["UIStroke.Thickness"] = 1,
			["UIStroke.Color"] = Color3.fromRGB(118, 118, 118),
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			TextColor3 = Color3.fromRGB(0, 0, 0),
			TextSize = 14
		},
		active = {
			["UIStroke.Color"] = Color3.fromRGB(0, 0, 0),
			["UIStroke.Thickness"] = 2,
		},
		hover = {
			["UIStroke.Color"] = Color3.fromRGB(79, 79, 79)
		},
		transitions = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	},

	a = {
		create = function(props) 
			local label = Instance.new("TextButton") 
			label.AutomaticSize = Enum.AutomaticSize.XY
			local text = props.text or ""

			if text ~= "" and not text:match("<u>") then
				text = "<u>" .. text .. "</u>"
			end

			label.Text = text
			label.RichText = true
			label.TextWrapped = false
			label.FontFace = Font.new(
				"rbxasset://fonts/families/SourceSansPro.json",
				Enum.FontWeight.Regular,
				Enum.FontStyle.Normal
			)

			return label 
		end,

		defaults = { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(0, 0, 238), TextSize = 16, AutoButtonColor = false, },
		active = { TextColor3 = Color3.fromRGB(255, 0, 0) },
	},

	ul = {
		create = function(props) 
			local frame = Instance.new("Frame") 
			frame.AutomaticSize = Enum.AutomaticSize.Y
			frame.Size = UDim2.new(1, 0, 0, 0)
			frame.BackgroundTransparency = 1
			local l = Instance.new("UIListLayout")
			l.Parent = frame
			l.Padding = UDim.new(0, 2)
			local p = Instance.new("UIPadding")
			p.Parent = frame
			p.PaddingLeft = UDim.new(0, 20)
			p.PaddingTop = UDim.new(0, 8)
			p.PaddingBottom = UDim.new(0, 8)
			return frame 
		end,
		defaults = { BackgroundTransparency = 1 },
	},

	ol = {
		create = function(props) 
			local frame = Instance.new("Frame") 
			frame.AutomaticSize = Enum.AutomaticSize.Y
			frame.Size = UDim2.new(1, 0, 0, 0)
			frame.BackgroundTransparency = 1
			local l = Instance.new("UIListLayout")
			l.Parent = frame
			l.Padding = UDim.new(0, 2)
			local p = Instance.new("UIPadding")
			p.Parent = frame
			p.PaddingLeft = UDim.new(0, 20)
			p.PaddingTop = UDim.new(0, 8)
			p.PaddingBottom = UDim.new(0, 8)
			-- Store counter for ordered list
			frame:SetAttribute("ListCounter", 0)
			return frame 
		end,
		defaults = { BackgroundTransparency = 1 },
	},

	li = {
		create = function(props) 
			local frame = Instance.new("Frame")
			frame.AutomaticSize = Enum.AutomaticSize.Y
			frame.Size = UDim2.new(1, 0, 0, 0)
			frame.BackgroundTransparency = 1

			local layout = Instance.new("UIListLayout")
			layout.Parent = frame
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.FillDirection = Enum.FillDirection.Horizontal
			layout.VerticalAlignment = Enum.VerticalAlignment.Top
			layout.Padding = UDim.new(0, 5)

			local bullet = Instance.new("TextLabel")
			bullet.Parent = frame
			bullet.Text = "•"
			bullet.Size = UDim2.new(0, 20, 0, 20)
			bullet.BackgroundTransparency = 1
			bullet.Font = Enum.Font.SourceSans
			bullet.TextSize = 16
			bullet.TextYAlignment = Enum.TextYAlignment.Top
			bullet.TextXAlignment = Enum.TextXAlignment.Left

			return frame 
		end,
		defaults = { BackgroundTransparency = 1 },
	},

	div = {
		create = function(props)
			local frame = Instance.new("Frame")
			frame.BorderSizePixel = 0

			local layout = Instance.new("UIListLayout")
			layout.Parent = frame
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.FillDirection = Enum.FillDirection.Vertical
			layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
			layout.VerticalAlignment = Enum.VerticalAlignment.Top

			frame.AutomaticSize = Enum.AutomaticSize.Y

			return frame
		end,
		defaults = { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0) },
	},

	br = {
		create = function(props)
			-- Creates a small, invisible frame to act as a line break in UIListLayouts
			local frame = Instance.new("Frame")
			frame.Name = "br"
			frame.Size = UDim2.new(1, 0, 0, 16) -- Height of a standard line of text
			frame.BackgroundTransparency = 1
			return frame
		end,
		defaults = {},
	},

	select = {
		create = function(props)
			local container = Instance.new("Frame")
			container.Name = "SelectDropdown"
			container.Size = UDim2.new(0, 200, 0, 30)
			container.BackgroundColor3 = Color3.fromRGB(225, 225, 225)
			container.BorderSizePixel = 1
			container.ClipsDescendants = false -- Allow options to show outside

			local selectedLabel = Instance.new("TextButton")
			selectedLabel.Name = "SelectedLabel"
			selectedLabel.Parent = container
			selectedLabel.Size = UDim2.new(1, 0, 1, 0)
			selectedLabel.Text = "Select an option..."
			selectedLabel.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			selectedLabel.TextColor3 = Color3.fromRGB(0, 0, 0)
			selectedLabel.Font = Enum.Font.SourceSans

			local optionsFrame = Instance.new("ScrollingFrame")
			optionsFrame.Name = "OptionsFrame"
			optionsFrame.Parent = container
			optionsFrame.Size = UDim2.new(1, 0, 4, 0) -- Show height for 4 options
			optionsFrame.Position = UDim2.new(0, 0, 1, 2) -- Position below the main button
			optionsFrame.Visible = false
			optionsFrame.BackgroundColor3 = Color3.fromRGB(245, 245, 245)
			optionsFrame.BorderSizePixel = 1
			optionsFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
			optionsFrame.ZIndex = 2 -- Ensure it renders above other elements

			local listLayout = Instance.new("UIListLayout")
			listLayout.Parent = optionsFrame
			listLayout.SortOrder = Enum.SortOrder.LayoutOrder
			listLayout.Padding = UDim.new(0, 2)

			selectedLabel.MouseButton1Click:Connect(function()
				optionsFrame.Visible = not optionsFrame.Visible
			end)

			return container
		end,
		defaults = { BackgroundTransparency = 1 },
	},

	option = {
		create = function(props)
			local optionButton = Instance.new("TextButton")
			optionButton.Name = "OptionButton"
			optionButton.Size = UDim2.new(1, 0, 0, 25)
			optionButton.Text = props.text or ""
			optionButton.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			optionButton.TextColor3 = Color3.fromRGB(30, 30, 30)
			optionButton.Font = Enum.Font.SourceSans
			optionButton.TextXAlignment = Enum.TextXAlignment.Left

			local padding = Instance.new("UIPadding")
			padding.PaddingLeft = UDim.new(0, 5)
			padding.Parent = optionButton

			optionButton.MouseButton1Click:Connect(function()
				local selectContainer = optionButton.Parent.Parent
				if selectContainer and selectContainer.Name == "SelectDropdown" then
					local selectedLabel = selectContainer:FindFirstChild("SelectedLabel")
					local optionsFrame = selectContainer:FindFirstChild("OptionsFrame")
					if selectedLabel then
						selectedLabel.Text = optionButton.Text
					end
					if optionsFrame then
						optionsFrame.Visible = false
					end
				end
			end)

			return optionButton
		end,
		defaults = { BackgroundTransparency = 0 },
	},

	section = {
		create = function(props) 
			local frame = Instance.new("Frame")
			frame.AutomaticSize = Enum.AutomaticSize.Y
			frame.Size = UDim2.new(1, 0, 0, 0)
			frame.BackgroundTransparency = 1
			local l = Instance.new("UIListLayout")
			l.Parent = frame
			local p = Instance.new("UIPadding")
			p.Parent = frame
			p.PaddingTop = UDim.new(0, 8)
			p.PaddingBottom = UDim.new(0, 8)
			return frame 
		end,
		defaults = { BackgroundTransparency = 1 },
	},

	article = {
		create = function(props) 
			local frame = Instance.new("Frame")
			frame.AutomaticSize = Enum.AutomaticSize.Y
			frame.Size = UDim2.new(1, 0, 0, 0)
			frame.BackgroundTransparency = 1
			local l = Instance.new("UIListLayout")
			l.Parent = frame
			local p = Instance.new("UIPadding")
			p.Parent = frame
			p.PaddingTop = UDim.new(0, 12)
			p.PaddingBottom = UDim.new(0, 12)
			return frame 
		end,
		defaults = { BackgroundTransparency = 1 },
	},

	header = {
		create = function(props) 
			local frame = Instance.new("Frame")
			frame.AutomaticSize = Enum.AutomaticSize.Y
			frame.Size = UDim2.new(1, 0, 0, 0)
			frame.BackgroundTransparency = 1
			local l = Instance.new("UIListLayout")
			l.Parent = frame
			local p = Instance.new("UIPadding")
			p.Parent = frame
			p.PaddingBottom = UDim.new(0, 16)
			return frame 
		end,
		defaults = { BackgroundTransparency = 1 },
	},

	footer = {
		create = function(props) 
			local frame = Instance.new("Frame")
			frame.AutomaticSize = Enum.AutomaticSize.Y
			frame.Size = UDim2.new(1, 0, 0, 0)
			frame.BackgroundTransparency = 1
			local l = Instance.new("UIListLayout")
			l.Parent = frame
			local p = Instance.new("UIPadding")
			p.Parent = frame
			p.PaddingTop = UDim.new(0, 16)
			return frame 
		end,
		defaults = { BackgroundTransparency = 1 },
	},

	nav = {
		create = function(props) 
			local frame = Instance.new("Frame")
			frame.AutomaticSize = Enum.AutomaticSize.Y
			frame.Size = UDim2.new(1, 0, 0, 0)
			frame.BackgroundTransparency = 1
			local l = Instance.new("UIListLayout")
			l.Parent = frame
			l.FillDirection = Enum.FillDirection.Horizontal
			l.Padding = UDim.new(0, 8)
			return frame 
		end,
		defaults = { BackgroundTransparency = 1 },
	},

	blockquote = {
		create = function(props) 
			local frame = Instance.new("Frame")
			frame.AutomaticSize = Enum.AutomaticSize.Y
			frame.Size = UDim2.new(1, 0, 0, 0)
			frame.BackgroundColor3 = Color3.fromRGB(248, 248, 248)
			local l = Instance.new("UIListLayout")
			l.Parent = frame
			local p = Instance.new("UIPadding")
			p.Parent = frame
			p.PaddingLeft = UDim.new(0, 16)
			p.PaddingRight = UDim.new(0, 16)
			p.PaddingTop = UDim.new(0, 8)
			p.PaddingBottom = UDim.new(0, 8)
			local stroke = Instance.new("UIStroke")
			stroke.Parent = frame
			stroke.Thickness = 4
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Color = Color3.fromRGB(200, 200, 200)
			return frame 
		end,
		defaults = {},
	},

	hr = {
		create = function(props)
			local frame = Instance.new("Frame")
			frame.Size = UDim2.new(1, 0, 0, 1)
			frame.BackgroundColor3 = Color3.fromRGB(200, 200, 200)
			frame.BorderSizePixel = 0
			local p = Instance.new("UIPadding")
			p.Parent = frame
			p.PaddingTop = UDim.new(0, 8)
			p.PaddingBottom = UDim.new(0, 8)
			return frame
		end,
		defaults = {},
	},

	form = {
		create = function(props) 
			local frame = Instance.new("Frame")
			frame.AutomaticSize = Enum.AutomaticSize.Y
			frame.Size = UDim2.new(1, 0, 0, 0)
			frame.BackgroundTransparency = 1
			local l = Instance.new("UIListLayout")
			l.Parent = frame
			l.Padding = UDim.new(0, 8)
			l.SortOrder = Enum.SortOrder.LayoutOrder
			l.FillDirection = Enum.FillDirection.Horizontal
			return frame 
		end,
		defaults = { BackgroundTransparency = 1 },
	},

	label = {
		create = function(props) 
			local label = Instance.new("TextLabel") 
			label.AutomaticSize = Enum.AutomaticSize.XY
			label.Text = props.text or ""
			label.RichText = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextWrapped = false
			return label 
		end,
		defaults = { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(0, 0, 0), TextSize = 16, Size = UDim2.new(0, 0, 0, 0) },
	},

	table = {
		create = function(props)
			local frame = Instance.new("Frame")
			frame.AutomaticSize = Enum.AutomaticSize.XY
			frame.Size = UDim2.new(0, 0, 0, 0)
			frame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			local stroke = Instance.new("UIStroke")
			stroke.Parent = frame
			stroke.Thickness = 1
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Color = Color3.fromRGB(200, 200, 200)
			local l = Instance.new("UIListLayout")
			l.Parent = frame
			return frame
		end,
		defaults = {},
	},

	thead = {
		create = function(props)
			local frame = Instance.new("Frame")
			frame.AutomaticSize = Enum.AutomaticSize.Y
			frame.Size = UDim2.new(1, 0, 0, 0)
			frame.BackgroundColor3 = Color3.fromRGB(245, 245, 245)
			local l = Instance.new("UIListLayout")
			l.Parent = frame
			return frame
		end,
		defaults = {},
	},

	tbody = {
		create = function(props)
			local frame = Instance.new("Frame")
			frame.AutomaticSize = Enum.AutomaticSize.Y
			frame.Size = UDim2.new(1, 0, 0, 0)
			frame.BackgroundTransparency = 1
			local l = Instance.new("UIListLayout")
			l.Parent = frame
			return frame
		end,
		defaults = { BackgroundTransparency = 1 },
	},

	tr = {
		create = function(props)
			local frame = Instance.new("Frame")
			frame.AutomaticSize = Enum.AutomaticSize.XY
			frame.Size = UDim2.new(0, 0, 0, 0)
			frame.BackgroundTransparency = 1
			local stroke = Instance.new("UIStroke")
			stroke.Parent = frame
			stroke.Thickness = 1
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Color = Color3.fromRGB(200, 200, 200)
			local l = Instance.new("UIListLayout")
			l.Parent = frame
			l.FillDirection = Enum.FillDirection.Horizontal
			return frame
		end,
		defaults = {},
	},

	td = {
		create = function(props)
			local label = Instance.new("TextLabel")
			label.AutomaticSize = Enum.AutomaticSize.XY
			label.Size = UDim2.new(0, 100, 0, 0) -- Default width, can be overridden
			label.Text = props.text or ""
			label.RichText = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextWrapped = true

			return label
		end,
		defaults = { BackgroundTransparency = 1, TextColor3 = Color3.fromRGB(0, 0, 0), TextSize = 14 },
	},

	th = {
		create = function(props)
			local label = Instance.new("TextLabel")
			label.AutomaticSize = Enum.AutomaticSize.Y
			label.Size = UDim2.new(0, 100, 0, 0)
			label.Text = props.text or ""
			label.RichText = true
			label.TextXAlignment = Enum.TextXAlignment.Center
			label.TextWrapped = true
			local p = Instance.new("UIPadding")
			p.Parent = label
			p.PaddingLeft = UDim.new(0, 8)
			p.PaddingRight = UDim.new(0, 8)
			p.PaddingTop = UDim.new(0, 6)
			p.PaddingBottom = UDim.new(0, 6)
			local stroke = Instance.new("UIStroke")
			stroke.Parent = label
			stroke.Thickness = 1
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Color = Color3.fromRGB(200, 200, 200)
			return label
		end,
		defaults = { BackgroundColor3 = Color3.fromRGB(240, 240, 240), TextColor3 = Color3.fromRGB(0, 0, 0), TextSize = 14 },
	},

	img = {
		create = function(props)
			local frame = Instance.new("Frame")
			frame.Size = UDim2.new(0, 200, 0, 150)
			frame.BackgroundColor3 = Color3.fromRGB(240, 240, 240)
			local stroke = Instance.new("UIStroke")
			stroke.Parent = frame
			stroke.Thickness = 1
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Color = Color3.fromRGB(200, 200, 200)
			local label = Instance.new("TextLabel")
			label.Parent = frame
			label.Size = UDim2.new(1, 0, 1, 0)
			label.Text = "Image"
			label.TextColor3 = Color3.fromRGB(100, 100, 100)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.SourceSans
			label.TextSize = 14
			-- Note: In a real implementation, you'd load the image from props.attributes.src
			return frame
		end,
		defaults = {},
	},

	pre = {
		create = function(props)
			local label = Instance.new("TextLabel")
			label.AutomaticSize = Enum.AutomaticSize.Y
			label.Text = props.text or ""
			label.RichText = false -- Pre should preserve formatting
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextWrapped = true
			label.BackgroundColor3 = Color3.fromRGB(248, 248, 248)
			local p = Instance.new("UIPadding")
			p.Parent = label
			p.PaddingLeft = UDim.new(0, 12)
			p.PaddingRight = UDim.new(0, 12)
			p.PaddingTop = UDim.new(0, 8)
			p.PaddingBottom = UDim.new(0, 8)
			local corner = Instance.new("UICorner")
			corner.Parent = label
			corner.CornerRadius = UDim.new(0, 4)
			return label
		end,
		defaults = { Font = Enum.Font.RobotoMono, TextColor3 = Color3.fromRGB(0, 0, 0), TextSize = 14, Size = UDim2.new(1, 0, 0, 0) },
	},



	---------------------------------------------------------
	-- Forced To Ignore
	---------------------------------------------------------
	-- Anything set with nil contents will be be ignored from the unsupported checks (booleans won't work here due to different code handling).
	---------------------------------------------------------
	["#comment"] = {}
}

-----------------------------------------------------------
-- Unwrap GUI
-----------------------------------------------------------
local function unwrapGui(obj)
	if typeof(obj) == "Instance" then
		return obj
	elseif typeof(obj) == "table" and typeof(obj.gui) == "Instance" then
		return obj.gui
	end
	return nil
end

-----------------------------------------------------------
-- Parse Color
-----------------------------------------------------------
function ComponentRegistry.parseColor(colorString)
	if not colorString then
		return Color3.new(1, 1, 1)
	end

	if typeof(colorString) == "Color3" then
		return colorString
	end

	if typeof(colorString) ~= "string" then
		return Color3.new(1, 1, 1)
	end

	local lowered = colorString:lower()
	if lowered:find("gradient(", 1, true) then
		return Color3.new(1, 1, 1)
	end

	local varInner = lowered:match("^%s*var%s*%((.*)%)%s*$")
	if varInner then
		local depth = 0
		for i = 1, #varInner do
			local ch = varInner:sub(i, i)
			if ch == "(" then
				depth += 1
			elseif ch == ")" then
				depth = math.max(0, depth - 1)
			elseif ch == "," and depth == 0 then
				local fallback = varInner:sub(i + 1):match("^%s*(.-)%s*$")
				if fallback and fallback ~= "" then
					return ComponentRegistry.parseColor(fallback)
				end
				return Color3.new(1, 1, 1)
			end
		end
		return Color3.new(1, 1, 1)
	end

	if lowered == "rgba" or lowered == "rgb" or lowered == "hsla" or lowered == "hsl"
		or lowered == "rgba(" or lowered == "rgb(" or lowered == "hsla(" or lowered == "hsl(" then
		return Color3.new(1, 1, 1)
	end

	if lowered == "none" then
		return Color3.new(0, 0, 0)
	end

	colorString = lowered:gsub("%s+", "")
	if colorString == "rgba" or colorString == "rgb" or colorString == "hsla" or colorString == "hsl"
		or colorString == "rgba(" or colorString == "rgb(" or colorString == "hsla(" or colorString == "hsl(" then
		return Color3.new(1, 1, 1)
	end

	local NAMED_COLORS = {
		red = Color3.fromRGB(255, 0, 0),
		orange = Color3.fromRGB(255, 165, 0),
		blue = Color3.fromRGB(0, 0, 255),
		green = Color3.fromRGB(0, 128, 0),
		black = Color3.fromRGB(0, 0, 0),
		white = Color3.fromRGB(255, 255, 255),
		grey = Color3.fromRGB(128, 128, 128),
		gray = Color3.fromRGB(128, 128, 128),
		lime = Color3.fromRGB(0, 255, 0),
		transparent = Color3.new(0, 0, 0),
	}

	if NAMED_COLORS[colorString] then
		return NAMED_COLORS[colorString]
	end

	local r, g, b, a = colorString:match("^rgba%((%d+),(%d+),(%d+),([%d%.]+)%)")
	if r and g and b then
		return Color3.fromRGB(tonumber(r), tonumber(g), tonumber(b))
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

	local h, s, l = colorString:match("^hsl%(([%-%d%.]+),([%-%d%.]+)%%,([%-%d%.]+)%%%)$")
	if h and s and l then
		return hslToRgb(tonumber(h), tonumber(s), tonumber(l))
	end

	local h2, s2, l2 = colorString:match("^hsla%(([%-%d%.]+),([%-%d%.]+)%%,([%-%d%.]+)%%,([%-%d%.]+)%)$")
	if h2 and s2 and l2 then
		return hslToRgb(tonumber(h2), tonumber(s2), tonumber(l2))
	end

	local hex = colorString:gsub("#", "")

	-- 6-digit HEX
	if #hex == 6 then
		local r = tonumber(hex:sub(1, 2), 16)
		local g = tonumber(hex:sub(3, 4), 16)
		local b = tonumber(hex:sub(5, 6), 16)
		if r and g and b then
			return Color3.fromRGB(r, g, b)
		end
	end

	if #hex == 3 then
		local r = tonumber(hex:sub(1, 1) .. hex:sub(1, 1), 16)
		local g = tonumber(hex:sub(2, 2) .. hex:sub(2, 2), 16)
		local b = tonumber(hex:sub(3, 3) .. hex:sub(3, 3), 16)
		if r and g and b then
			return Color3.fromRGB(r, g, b)
		end
	end

	local r, g, b = colorString:match("^rgb%((%d+),(%d+),(%d+)%)$")
	if r and g and b then
		return Color3.fromRGB(tonumber(r), tonumber(g), tonumber(b))
	end

	warn("ComponentRegistry.parseColor: Unsupported color format '" .. colorString .. "'")
	return Color3.new(1, 1, 1)
end

local function parseTransition(transitionString)
	if not transitionString or transitionString == "none" then
		return nil
	end
	local duration = 0
	local easingStyle = Enum.EasingStyle.Quad
	local easingDirection = Enum.EasingDirection.Out

	local parts = transitionString and transitionString:lower():gsub("%s+", " "):split(" ")
	if parts then
		for _, part in ipairs(parts) do
			if part:match("^%d+%.?%d*s$") then
				duration = tonumber(part:match("^(%d+%.?%d*)"))
			elseif part == "ease" then
				easingStyle = Enum.EasingStyle.Quad
			elseif part == "linear" then
				easingStyle = Enum.EasingStyle.Linear
			elseif part == "ease-in" then
				easingStyle = Enum.EasingStyle.Sine
				easingDirection = Enum.EasingDirection.In
			elseif part == "ease-out" then
				easingStyle = Enum.EasingStyle.Sine
				easingDirection = Enum.EasingDirection.Out
			elseif part == "ease-in-out" then
				easingStyle = Enum.EasingStyle.Sine
				easingDirection = Enum.EasingDirection.InOut
			end
		end
	end

	if duration > 0 then
		return TweenInfo.new(duration, easingStyle, easingDirection)
	end
	return nil
end

function ComponentRegistry.parseSize(sizeString)
	if not sizeString then return nil end
	sizeString = sizeString:lower():gsub(" ", "")
	local pxMatch = sizeString:match("^(%d+)px$")

	if pxMatch then
		return tonumber(pxMatch)
	end
	return nil
end

local function supportsTextProperties(gui)
	local unwrappedGui = typeof(gui) == "table" and gui.gui or gui
	return typeof(unwrappedGui) == "Instance" and (
		unwrappedGui:IsA("TextLabel") or 
			unwrappedGui:IsA("TextButton") or 
			unwrappedGui:IsA("TextBox")
	)
end

local function supportsMouseEvents(gui)
	local unwrappedGui = typeof(gui) == "table" and gui.gui or gui
	return typeof(unwrappedGui) == "Instance" and (
		unwrappedGui:IsA("TextButton") or 
			unwrappedGui:IsA("TextBox") or 
			unwrappedGui:IsA("ImageButton")
	)
end

local function supportsProperty(gui, propertyName)
	gui = unwrapGui(gui)
	if not gui then return false end
	local success = pcall(function()
		local _ = gui[propertyName]
	end)
	return success
end

local function parsePadding(paddingString)
	if not paddingString then return nil end
	local parts = {}
	for part in paddingString:gmatch("%S+") do
		table.insert(parts, ComponentRegistry.parseSize(part) or 0)
	end
	if #parts == 1 then
		return parts[1], parts[1], parts[1], parts[1]
	elseif #parts == 2 then
		return parts[1], parts[2], parts[1], parts[2]
	elseif #parts == 3 then
		return parts[1], parts[2], parts[3], parts[2]
	elseif #parts == 4 then
		return parts[1], parts[2], parts[3], parts[4]
	end
	return 0, 0, 0, 0
end

-- Helper to apply direct Roblox properties (from entry.defaults, entry.hover, entry.active)
local function applyRobloxProperties(gui, props)
	gui = unwrapGui(gui)
	if not gui or not props then return end
	for key, value in pairs(props) do
		pcall(function()
			gui[key] = value
		end)
	end
end

local tweenable = {"BackgroundColor3", "BackgroundTransparency", "TextColor3", "TextSize", "Size"}

local function applyProperties(gui, props)
	if not gui or not props then return end

	-- Map of class names to their corresponding Instance types
	local UI_INSTANCE_MAP = {
		UICorner = "UICorner",
		UIPadding = "UIPadding",
		UIStroke = "UIStroke",
		UIListLayout = "UIListLayout",
		UIGridLayout = "UIGridLayout",
		UIPageLayout = "UIPageLayout",
		UITableLayout = "UITableLayout",
		UISizeConstraint = "UISizeConstraint",
		UIAspectRatioConstraint = "UIAspectRatioConstraint",
		UITextSizeConstraint = "UITextSizeConstraint",
		UIGradient = "UIGradient",
		UIScale = "UIScale",
		Content = "TextLabel",
		InnerFrame = "Frame",
		RadioFrame = "Frame"
	}

	for key, value in pairs(props) do
		if type(key) == "string" then
			if key:find("%.") then
				local parts = string.split(key, ".")
				local current = gui

				-- Navigate through the property path, creating missing instances
				for i = 1, #parts - 1 do
					local childName = parts[i]
					local existingChild = current:FindFirstChild(childName)

					if not existingChild then
						-- Determine what type of instance to create
						local instanceType = UI_INSTANCE_MAP[childName]
						if instanceType then
							-- Create the missing UI instance
							local newInstance = Instance.new(instanceType)
							newInstance.Name = childName
							newInstance.Parent = current
							current = newInstance
							print("applyProperties: Created missing " .. instanceType .. " named '" .. childName .. "' in " .. tostring(current.Parent))
						else
							warn("applyProperties: Unknown UI instance type '" .. childName .. "' for property '" .. key .. "'")
							break
						end
					else
						current = existingChild
					end
				end

				-- Apply the property to the final object
				if current then
					local finalProp = parts[#parts]
					if supportsProperty(current, finalProp) then
						local success, err = pcall(function()
							current[finalProp] = value
						end)
						if not success then
							warn("applyProperties: Failed to set nested property '" .. key .. "' to " .. tostring(value) .. " (" .. type(value) .. "). Error: " .. tostring(err))
						end
					else
						warn("applyProperties: Property '" .. finalProp .. "' is not supported by " .. current.ClassName)
					end
				end
			else
				-- Handle special cases for properties that don't exist on certain GUI types
				if key == "TextXAlignment" and not supportsTextProperties(gui) then
					-- Apply TextXAlignment to all text-based descendants
					local function applyTextAlignmentToDescendants(parent)
						for _, child in ipairs(parent:GetDescendants()) do
							if supportsTextProperties(child) then
								child.TextXAlignment = value
							end
						end
					end
					applyTextAlignmentToDescendants(gui)
					print("applyProperties: Applied TextXAlignment to all text descendants of " .. tostring(gui))
				elseif supportsProperty(gui, key) and not table.find(tweenable, key) then
					-- Direct property application, skip tweenable and only apply if property exists
					local success, err = pcall(function()
						gui[key] = value
					end)
					if not success then
						warn("applyProperties: Failed to set property '" .. key .. "' to " .. tostring(value) .. " (" .. type(value) .. ") on " .. tostring(gui) .. ". Error: " .. tostring(err))
					end
				elseif not supportsProperty(gui, key) and key ~= "TextXAlignment" then
					-- Only warn for properties we actually expect to be valid
					local textOnlyProps = {"TextColor3", "TextSize", "Font", "TextXAlignment", "TextYAlignment", "TextWrapped", "RichText"}
					if not table.find(textOnlyProps, key) or supportsTextProperties(gui) then
						warn("applyProperties: Property '" .. key .. "' is not supported by " .. gui.ClassName)
					end
				end
			end
		end
	end
end

local function cascadeCssProperty(propName, state, baseCss, hoverCss, activeCss)
	local sources
	if state == "active" then
		sources = {activeCss, hoverCss, baseCss}
	elseif state == "hover" then
		sources = {hoverCss, baseCss}
	else
		sources = {baseCss}
	end

	for _, css in ipairs(sources) do
		if css then
			if propName == "BackgroundColor3" and css["background-color"] then
				return ComponentRegistry.parseColor(css["background-color"]), true
			elseif propName == "TextColor3" and css["color"] then
				return ComponentRegistry.parseColor(css["color"]), true
			elseif propName == "TextSize" and css["font-size"] then
				local size = ComponentRegistry.parseSize(css["font-size"])
				if size then return size, true end
			elseif propName == "Size" then
				local w = css["width"]
				local h = css["height"]
				if w or h then
					local curW, curH = 0, 0
					local curWScale, curHScale = 0, 0
					if w then
						local num, unit = w:match("^(%d+)(px|%%)$")
						if num then
							num = tonumber(num)
							if unit == "%%" then
								curWScale = num / 100
							else
								curW = num
							end
						end
					end
					if h then
						local num, unit = h:match("^(%d+)(px|%%)$")
						if num then
							num = tonumber(num)
							if unit == "%%" then
								curHScale = num / 100
							else
								curH = num
							end
						end
					end
					return UDim2.new(curWScale, curW, curHScale, curH), true
				end
			end
		end
	end
	return nil, false
end

local function getTweenTargetProperties(registryStateProps, cssStateStyles, gui, stateName)
	local targetProps = {}
	-- Handle case where gui is a table with a gui field
	local guiInstance = typeof(gui) == "table" and gui.gui or gui
	if not (typeof(guiInstance) == "Instance" and guiInstance:IsA("GuiObject")) then
		warn("getTweenTargetProperties: Expected GuiObject, got " .. typeof(guiInstance))
		return targetProps
	end

	local baseStyles = HttpService:JSONDecode(guiInstance:GetAttribute("BaseCssStyles") or "{}")
	local hoverStyles = HttpService:JSONDecode(guiInstance:GetAttribute("HoverCssStyles") or "{}")
	local activeStyles = HttpService:JSONDecode(guiInstance:GetAttribute("ActiveCssStyles") or "{}")

	-- Background Color and Transparency
	local bgColorInState = cssStateStyles and (cssStateStyles["background-color"] or cssStateStyles["background"])
	local bgColorInBase = baseStyles["background-color"] or baseStyles["background"]

	if bgColorInState then
		-- Current state has background-color or background defined
		local lowerValue = bgColorInState:lower()
		if lowerValue:match("gradient%(") then
			-- Let StyleHandlers handle gradients; don't coerce to solid color
		elseif lowerValue == "transparent" or lowerValue == "none" then
			if supportsProperty(guiInstance, "BackgroundTransparency") then
				targetProps.BackgroundTransparency = 1
			end
		else
			if supportsProperty(guiInstance, "BackgroundColor3") then
				targetProps.BackgroundColor3 = ComponentRegistry.parseColor(lowerValue)
			end
			if supportsProperty(guiInstance, "BackgroundTransparency") then
				targetProps.BackgroundTransparency = 0
			end
		end
	elseif bgColorInBase then
		-- Base state has background-color or background, but current state doesn't - inherit from base
		local lowerValue = bgColorInBase:lower()
		if lowerValue:match("gradient%(") then
			-- Let StyleHandlers handle gradients; don't coerce to solid color
		elseif lowerValue == "transparent" or lowerValue == "none" then
			if supportsProperty(guiInstance, "BackgroundTransparency") then
				targetProps.BackgroundTransparency = 1
			end
		else
			if supportsProperty(guiInstance, "BackgroundColor3") then
				targetProps.BackgroundColor3 = ComponentRegistry.parseColor(lowerValue)
			end
			if supportsProperty(guiInstance, "BackgroundTransparency") then
				targetProps.BackgroundTransparency = 0
			end
		end
	elseif registryStateProps then
		-- Only use registry if no CSS background in current state OR base state
		if registryStateProps.BackgroundColor3 and supportsProperty(guiInstance, "BackgroundColor3") then
			targetProps.BackgroundColor3 = registryStateProps.BackgroundColor3
		end
		if registryStateProps.BackgroundTransparency and supportsProperty(guiInstance, "BackgroundTransparency") then
			targetProps.BackgroundTransparency = registryStateProps.BackgroundTransparency
		end
	end

	-- Text Color (only for text-supporting elements)
	if supportsTextProperties(guiInstance) then
		local textColorInState = cssStateStyles and cssStateStyles["color"]
		local textColorInBase = baseStyles["color"]

		if textColorInState then
			-- Current state has color defined
			targetProps.TextColor3 = ComponentRegistry.parseColor(textColorInState)
		elseif textColorInBase then
			-- Base state has color, but current state doesn't - inherit from base
			targetProps.TextColor3 = ComponentRegistry.parseColor(textColorInBase)
		elseif registryStateProps then
			-- Only use registry if no CSS color in current state OR base state
			if registryStateProps.TextColor3 then
				targetProps.TextColor3 = registryStateProps.TextColor3
			end
		end
	end

	-- Text Size (only for text-supporting elements)
	if supportsTextProperties(guiInstance) then
		local fontSizeInState = cssStateStyles and cssStateStyles["font-size"]
		local fontSizeInBase = baseStyles["font-size"]

		if fontSizeInState then
			-- Current state has font-size defined
			local size = ComponentRegistry.parseSize(fontSizeInState)
			if size then
				targetProps.TextSize = size
			end
		elseif fontSizeInBase then
			-- Base state has font-size, but current state doesn't - inherit from base
			local size = ComponentRegistry.parseSize(fontSizeInBase)
			if size then
				targetProps.TextSize = size
			end
		elseif registryStateProps then
			-- Only use registry if no CSS font-size in current state OR base state
			if registryStateProps.TextSize then
				targetProps.TextSize = registryStateProps.TextSize
			end
		end
	end

	-- Size (all GUI objects support Size)
	local widthInState = cssStateStyles and cssStateStyles["width"]
	local heightInState = cssStateStyles and cssStateStyles["height"]
	local sizeInState = widthInState or heightInState
	local widthInBase = baseStyles["width"]
	local heightInBase = baseStyles["height"]
	local sizeInBase = widthInBase or heightInBase

	if sizeInState then
		-- Current state has size properties defined
		local xScale = guiInstance.Size.X.Scale
		local xOffset = guiInstance.Size.X.Offset
		local yScale = guiInstance.Size.Y.Scale
		local yOffset = guiInstance.Size.Y.Offset

		if widthInState then
			local num, unit = widthInState:match("^(%d+)(px|%%)$")
			if num then
				num = tonumber(num)
				xScale = (unit == "%%" and num / 100) or 0
				xOffset = (unit == "px" and num) or 0
			end
		end
		if heightInState then
			local num, unit = heightInState:match("^(%d+)(px|%%)$")
			if num then
				num = tonumber(num)
				yScale = (unit == "%%" and num / 100) or 0
				yOffset = (unit == "px" and num) or 0
			end
		end
		targetProps.Size = UDim2.new(xScale, xOffset, yScale, yOffset)
	elseif sizeInBase then
		-- Base state has size properties, but current state doesn't - inherit from base
		local xScale = guiInstance.Size.X.Scale
		local xOffset = guiInstance.Size.X.Offset
		local yScale = guiInstance.Size.Y.Scale
		local yOffset = guiInstance.Size.Y.Offset

		if widthInBase then
			local num, unit = widthInBase:match("^(%d+)(px|%%)$")
			if num then
				num = tonumber(num)
				xScale = (unit == "%%" and num / 100) or 0
				xOffset = (unit == "px" and num) or 0
			end
		end
		if heightInBase then
			local num, unit = heightInBase:match("^(%d+)(px|%%)$")
			if num then
				num = tonumber(num)
				yScale = (unit == "%%" and num / 100) or 0
				yOffset = (unit == "px" and num) or 0
			end
		end
		targetProps.Size = UDim2.new(xScale, xOffset, yScale, yOffset)
	elseif registryStateProps then
		-- Only use registry if no CSS size in current state OR base state
		if registryStateProps.Size then
			targetProps.Size = registryStateProps.Size
		end
	end

	return targetProps
end

function ComponentRegistry.create(tag, props, baseCssStyles, hoverCssStyles, activeCssStyles)
	local entry = ComponentRegistry.registry[tag]
	if not entry or not entry.create then return nil end

	local result = entry.create(props or {})
	local gui, specificEntry
	if type(result) == "table" and result.gui then
		gui = result.gui
		specificEntry = result
	else
		gui = result
		specificEntry = entry
	end

	gui = unwrapGui(gui)
	if not gui then return nil end

	-- Store CSS styles on the GUI for later use
	gui:SetAttribute("BaseCssStyles", HttpService:JSONEncode(baseCssStyles or {}))
	gui:SetAttribute("HoverCssStyles", HttpService:JSONEncode(hoverCssStyles or {}))
	gui:SetAttribute("ActiveCssStyles", HttpService:JSONEncode(activeCssStyles or {}))

	-- Helper function to apply CSS styles from stored attributes
	local cssTweenable = {"background-color", "color", "font-size", "width", "height"}
	local function applyCssFromAttributes(gui, styleType)
		local styleJson = gui:GetAttribute(styleType .. "CssStyles")
		if styleJson then
			local styles = HttpService:JSONDecode(styleJson)
			for key, value in pairs(styles) do
				if table.find(cssTweenable, key) then continue end
				if key == "border-radius" then
					local num = ComponentRegistry.parseSize(value)
					if num then
						local corner = gui:FindFirstChild("UICorner") or Instance.new("UICorner", gui)
						corner.CornerRadius = UDim.new(0, num)
					end
				elseif key == "border" then
					if value == "none" then
						local stroke = gui:FindFirstChild("UIStroke")
						if stroke then
							stroke.Thickness = 0
						end
					else
						-- Parse border shorthand like "2px solid #dee2e6"
						local thickness, style, color = value:match("(%d+)px%s+(%w+)%s+(.+)")
						if thickness and color then
							local stroke = gui:FindFirstChild("UIStroke")
							if stroke then
								stroke.Thickness = tonumber(thickness)
								local borderColor = ComponentRegistry.parseColor(color)
								if borderColor then
									stroke.Color = borderColor
								end
							end
						end
					end
				elseif key == "border-color" then
					local stroke = gui:FindFirstChild("UIStroke")
					if stroke then
						local borderColor = ComponentRegistry.parseColor(value)
						if borderColor then
							stroke.Color = borderColor
						end
					end
					local stroke = gui:FindFirstChild("UIStroke")
					if stroke then
						local borderColor = ComponentRegistry.parseColor(value)
						if borderColor then
							stroke.Color = borderColor
						end
					end
				elseif key == "padding" then
					local top, right, bottom, left = parsePadding(value)
					local padding = gui:FindFirstChild("UIPadding") or Instance.new("UIPadding", gui)
					padding.PaddingTop = UDim.new(0, top)
					padding.PaddingRight = UDim.new(0, right)
					padding.PaddingBottom = UDim.new(0, bottom)
					padding.PaddingLeft = UDim.new(0, left)
				elseif key == "max-width" then
					local num = ComponentRegistry.parseSize(value)
					if num then
						local sizeConstraint = gui:FindFirstChild("UISizeConstraint") or Instance.new("UISizeConstraint", gui)
						sizeConstraint.MaxSize = Vector2.new(num, math.huge)
					end
				end
			end
		end
	end

	-- Apply defaults, including nested properties (skipping tweenable)
	applyProperties(gui, specificEntry.defaults)

	-- Apply tweenable properties for base - ONLY get properties that the GUI actually supports
	local baseTargetProps = getTweenTargetProperties(specificEntry.defaults, baseCssStyles, gui, "base")
	for k, v in pairs(baseTargetProps) do
		if supportsProperty(gui, k) then
			gui[k] = v
		else
			warn("ComponentRegistry.create: Attempting to set unsupported property '" .. k .. "' on " .. gui.ClassName)
		end
	end

	-- Apply initial CSS styles (base state, non-tweenable)
	applyCssFromAttributes(gui, "Base")

	-- Handle interactive elements (buttons, textboxes, radio buttons)
	if gui:IsA("GuiObject") and (specificEntry.hover or specificEntry.active or specificEntry.selected) then
		gui:SetAttribute("_ComponentRegistryStateManaged", true)
		local transitionInfo = specificEntry.transitions or parseTransition(baseCssStyles and baseCssStyles["transition"]) or parseTransition(hoverCssStyles and hoverCssStyles["transition"]) or parseTransition(activeCssStyles and activeCssStyles["transition"]) or nil
		local isHovering = false
		local isFocused = false

		-- Check if CSS actually defines hover/active states
		local hasHoverCss = hoverCssStyles and next(hoverCssStyles) ~= nil
		local hasActiveCss = activeCssStyles and next(activeCssStyles) ~= nil

		local function setFontForState(gui, targetCssStyles, fallbackCssStyles, registryDefaults)
			local unwrappedGui = typeof(gui) == "table" and gui.gui or gui
			if typeof(unwrappedGui) ~= "Instance" then
				warn("setFontForState: Expected Instance, got " .. typeof(unwrappedGui))
				return
			end

			local baseStyles = HttpService:JSONDecode(unwrappedGui:GetAttribute("BaseCssStyles") or "{}")
			if (targetCssStyles and targetCssStyles["font-family"])
				or (fallbackCssStyles and fallbackCssStyles["font-family"])
				or (baseStyles and baseStyles["font-family"]) then
				return
			end

			local targetFont
			if targetCssStyles and targetCssStyles["font-weight"] then
				targetFont = (targetCssStyles["font-weight"] == "bold") and Enum.Font.SourceSansBold or Enum.Font.SourceSans
			elseif fallbackCssStyles and fallbackCssStyles["font-weight"] then
				targetFont = (fallbackCssStyles["font-weight"] == "bold") and Enum.Font.SourceSansBold or Enum.Font.SourceSans
			elseif registryDefaults and registryDefaults.Font then
				targetFont = registryDefaults.Font
			else
				targetFont = Enum.Font.SourceSans
			end

			if supportsTextProperties(unwrappedGui) then
				unwrappedGui.Font = targetFont
			elseif unwrappedGui:IsA("Frame") then
				for _, descendant in ipairs(unwrappedGui:GetDescendants()) do
					if supportsTextProperties(descendant) then
						descendant.Font = targetFont
					end
				end
			end
		end

		-- Set initial font
		setFontForState(gui, baseCssStyles, nil, specificEntry.defaults or {})

		local function applyStateProperties(gui, stateProps, cssStyles, stateName)
			if not gui then
				warn("applyStateProperties: guiObj was nil")
				return
			end
			local unwrappedGui = typeof(gui) == "table" and gui.gui or gui
			if typeof(unwrappedGui) ~= "Instance" then
				warn("applyStateProperties: Expected Instance, got " .. typeof(unwrappedGui))
				return
			end
			stateProps = stateProps or {}

			local baseStyles = HttpService:JSONDecode(unwrappedGui:GetAttribute("BaseCssStyles") or "{}")
			local hasCssBackground = (cssStyles and (cssStyles["background"] or cssStyles["background-color"]))
				or (baseStyles and (baseStyles["background"] or baseStyles["background-color"]))
			local hasCssTextColor = (cssStyles and cssStyles["color"])
				or (baseStyles and baseStyles["color"])
			local hasCssFontSize = (cssStyles and cssStyles["font-size"])
				or (baseStyles and baseStyles["font-size"])

			local effectiveStateProps = stateProps
			if next(stateProps) ~= nil then
				effectiveStateProps = {}
				for key, value in pairs(stateProps) do
					local skip = false
					if (key == "BackgroundColor3" or key == "BackgroundTransparency") and hasCssBackground then
						skip = true
					elseif key == "TextColor3" and hasCssTextColor then
						skip = true
					elseif key == "TextSize" and hasCssFontSize then
						skip = true
					end

					if not skip then
						effectiveStateProps[key] = value
					end
				end
			end

			local textProps = {}
			if cssStyles then
				if cssStyles["color"] then
					textProps.TextColor3 = ComponentRegistry.parseColor(cssStyles["color"])
				end
				if cssStyles["font-size"] then
					local size = ComponentRegistry.parseSize(cssStyles["font-size"])
					if size then
						textProps.TextSize = size
					end
				end
			elseif stateProps then
				if stateProps.TextColor3 then
					textProps.TextColor3 = stateProps.TextColor3
				end
				if stateProps.TextSize then
					textProps.TextSize = stateProps.TextSize
				end
			end

			if unwrappedGui:IsA("Frame") then
				for _, descendant in ipairs(unwrappedGui:GetDescendants()) do
					if supportsTextProperties(descendant) then
						for prop, value in pairs(textProps) do
							if supportsProperty(descendant, prop) then
								local success, err = pcall(function()
									descendant[prop] = value
								end)
								if not success then
									warn("applyStateProperties: Failed to set property '" .. prop .. "' on " .. descendant.ClassName .. ". Error: " .. tostring(err))
								end
							end
						end
					end
				end
			end

			if transitionInfo then
				local tweenProps = getTweenTargetProperties(stateProps, cssStyles, gui, stateName:lower())
				if supportsTextProperties(unwrappedGui) or not unwrappedGui:IsA("Frame") then
					TweenService:Create(unwrappedGui, transitionInfo, tweenProps):Play()
				end

				local stroke = unwrappedGui:FindFirstChild("UIStroke")
				if stroke then
					local borderColor = nil
					if stateName == "Base" then
						if baseStyles["border-color"] then
							borderColor = ComponentRegistry.parseColor(baseStyles["border-color"])
						end
					else
						if cssStyles and cssStyles["border-color"] then
							borderColor = ComponentRegistry.parseColor(cssStyles["border-color"])
						elseif baseStyles["border-color"] then
							borderColor = ComponentRegistry.parseColor(baseStyles["border-color"])
						end
					end
					if borderColor then
						TweenService:Create(stroke, transitionInfo, { Color = borderColor }):Play()
					end
				end
			else
				local tweenProps = getTweenTargetProperties(stateProps, cssStyles, gui, stateName:lower())
				if supportsTextProperties(unwrappedGui) or not unwrappedGui:IsA("Frame") then
					for k, v in pairs(tweenProps) do
						if supportsProperty(unwrappedGui, k) then
							unwrappedGui[k] = v
						end
					end
				end

				local stroke = unwrappedGui:FindFirstChild("UIStroke")
				if stroke then
					local borderColor = nil
					if stateName == "Base" then
						if baseStyles["border-color"] then
							borderColor = ComponentRegistry.parseColor(baseStyles["border-color"])
						end
					else
						if cssStyles and cssStyles["border-color"] then
							borderColor = ComponentRegistry.parseColor(cssStyles["border-color"])
						elseif baseStyles["border-color"] then
							borderColor = ComponentRegistry.parseColor(baseStyles["border-color"])
						end
					end
					if borderColor then
						stroke.Color = borderColor
					end
				end

				if effectiveStateProps["RadioFrame.BackgroundColor3"] or effectiveStateProps["RadioFrame.Size"] then
					local radioFrame = unwrappedGui:FindFirstChild("RadioFrame")
					if radioFrame then
						if effectiveStateProps["RadioFrame.BackgroundColor3"] then
							radioFrame.BackgroundColor3 = effectiveStateProps["RadioFrame.BackgroundColor3"]
						end
						if effectiveStateProps["RadioFrame.Size"] then
							radioFrame.Size = effectiveStateProps["RadioFrame.Size"]
						end
						local innerFrame = radioFrame:FindFirstChild("InnerFrame")
						if innerFrame and effectiveStateProps["InnerFrame.Size"] then
							innerFrame.Size = effectiveStateProps["InnerFrame.Size"]
						end
					end
				end
			end
			setFontForState(gui, cssStyles, baseStyles, effectiveStateProps)
			applyProperties(unwrappedGui, effectiveStateProps)
			applyCssFromAttributes(unwrappedGui, stateName)
		end

		if tag == "input" and props.attributes and props.attributes.type == "radio" then
			local function updateRadioState()
				local isSelected = gui:GetAttribute("IsSelected") or false
				if isSelected then
					applyStateProperties(gui, nil, baseCssStyles, "Base")
				else
					applyStateProperties(gui, nil, baseCssStyles, "Base")
				end
			end

			-- Initial state
			updateRadioState()

			gui.MouseEnter:Connect(function()
				isHovering = true
				if gui:GetAttribute("IsSelected") then
					if hasHoverCss then
						applyStateProperties(gui, nil, hoverCssStyles, "Hover")
					elseif not hasHoverCss and specificEntry.selectedHover then
						applyStateProperties(gui, specificEntry.selectedHover, hoverCssStyles, "Hover")
					end
				else
					if hasHoverCss then
						applyStateProperties(gui, nil, hoverCssStyles, "Hover")
					elseif not hasHoverCss and specificEntry.hover then
						applyStateProperties(gui, specificEntry.hover, hoverCssStyles, "Hover")
					end
				end
			end)

			gui.MouseLeave:Connect(function()
				if not isFocused then
					isHovering = false
					applyStateProperties(gui, nil, baseCssStyles, "Base")
				end
			end)

			gui.MouseButton1Down:Connect(function()
				isFocused = true
				if gui:GetAttribute("IsSelected") then
					if hasActiveCss then
						applyStateProperties(gui, nil, activeCssStyles, "Active")
					elseif not hasActiveCss and specificEntry.selectedActive then
						applyStateProperties(gui, specificEntry.selectedActive, activeCssStyles, "Active")
					end
				else
					if hasActiveCss then
						applyStateProperties(gui, nil, activeCssStyles, "Active")
					elseif not hasActiveCss and specificEntry.active then
						applyStateProperties(gui, specificEntry.active, activeCssStyles, "Active")
					end
				end
			end)

			gui.MouseButton1Up:Connect(function()
				if isHovering then
					if hasHoverCss then
						applyStateProperties(gui, nil, hoverCssStyles, "Hover")
					elseif not hasHoverCss and specificEntry.hover then
						applyStateProperties(gui, specificEntry.hover, hoverCssStyles, "Hover")
					end
				else
					applyStateProperties(gui, nil, baseCssStyles, "Base")
				end
			end)
		else
			-- Handle mouse hover events for other GuiObjects
			if supportsMouseEvents(gui) then
				gui.MouseEnter:Connect(function()
					if not isFocused then
						isHovering = true
						if hasHoverCss then
							applyStateProperties(gui, nil, hoverCssStyles, "Hover")
						elseif not hasHoverCss and specificEntry.hover then
							applyStateProperties(gui, specificEntry.hover, hoverCssStyles, "Hover")
						end
					end
				end)

				gui.MouseLeave:Connect(function()
					if not isFocused then
						isHovering = false
						applyStateProperties(gui, specificEntry.defaults, baseCssStyles, "Base")
					end
				end)

				-- Handle focus events for TextBox, click events for others
				if gui:IsA("TextBox") then
					gui.Focused:Connect(function()
						isFocused = true
						if hasActiveCss then
							applyStateProperties(gui, nil, activeCssStyles, "Active")
						elseif not hasActiveCss and specificEntry.active then
							applyStateProperties(gui, specificEntry.active, activeCssStyles, "Active")
						end
					end)

					gui.FocusLost:Connect(function()
						isFocused = false
						applyStateProperties(gui, nil, baseCssStyles, "Base")
					end)
				else
					gui.MouseButton1Down:Connect(function()
						if hasActiveCss then
							applyStateProperties(gui, nil, activeCssStyles, "Active")
						elseif not hasActiveCss and specificEntry.active then
							applyStateProperties(gui, specificEntry.active, activeCssStyles, "Active")
						end
					end)

					gui.MouseButton1Up:Connect(function()
						if isHovering then
							if hasHoverCss then
								applyStateProperties(gui, nil, hoverCssStyles, "Hover")
							elseif not hasHoverCss and specificEntry.hover then
								applyStateProperties(gui, specificEntry.hover, hoverCssStyles, "Hover")
							end
						else
							applyStateProperties(gui, specificEntry.defaults, baseCssStyles, "Base")
						end
					end)
				end
			end
		end
	end

	return gui
end



return ComponentRegistry
