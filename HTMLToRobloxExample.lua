local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")

local HtmlParser = require("./HtmlToRoblox/HtmlParser")
local GuiBuilder = require("./HtmlToRoblox/GuiBuilder/Internal/Builder")

local HtmlExample = {}
HtmlExample._initialized = false
HtmlExample._initializing = false

local ALLOWED_PLAYER_NAME = nil

local USE_LAYOUT_TEST = true
local DEBUG_LAYOUT = true
local DEBUG_CLASSES = {
	"row",
	"cards",
	"feature-grid",
	"card",
	"feature-card",
}

local HTML_REAL = [=[
<!doctype html>
<html>
<head>
<style>
body {
  --ink: #1f2a1f;
  --muted: #5a695c;
  --leaf: #3fbf7f;
  --sun: #ffb65e;
  --paper: #fff7e7;
  --cream: #f7f2e7;
  --mint: #e3f5e9;
  background: linear-gradient(135deg, #e4f7ea 0%, #fff1d4 55%, #ffe3c2 100%);
  font-family: "montserrat", "ubuntu", sans-serif;
  color: var(--ink);
  padding: 24px;
}

.shell {
  width: 92%;
  max-width: 980px;
  margin-top: 0px;
  margin-bottom: 0px;
  margin-left: auto;
  margin-right: auto;
  padding: 28px;
  background: var(--paper);
  border-radius: 28px;
  border: 1px solid #e8e0cf;
  box-shadow: 0px 18px 40px 0px #d4c7b3;
}

.nav {
  display: flex;
  align-items: center;
  gap: 12px;
  margin-bottom: 20px;
  width: 100%;
  flex-wrap: wrap;
}

.nav-left {
  width: 65%;
  display: flex;
  align-items: center;
  gap: 12px;
  flex-wrap: wrap;
}

.nav-right {
  width: 35%;
  display: flex;
  align-items: center;
  justify-content: flex-end;
  gap: 10px;
  flex-wrap: wrap;
}

.brand {
  font-size: 22px;
  font-weight: 700;
  letter-spacing: 1px;
  padding: 0px;
  margin: 0px;
}

.brand-mark {
  color: var(--leaf);
}

.badge {
  background: #1f9d6b;
  color: #ffffff;
  font-size: 12px;
  padding: 4px 10px;
  border-radius: 999px;
  border: 0px solid transparent;
}

.nav-pill {
  background: #f1f5e8;
  color: var(--muted);
  font-size: 12px;
  padding: 6px 12px;
  border-radius: 16px;
  border: 0px solid transparent;
}

.hero {
  display: flex;
  gap: 24px;
  align-items: flex-start;
  margin-bottom: 20px;
  width: 100%;
  flex-wrap: wrap;
}

.hero-left {
  width: 58%;
  display: flex;
  flex-direction: column;
  gap: 12px;
}

.hero-right {
  width: 42%;
  display: flex;
  flex-direction: column;
  gap: 12px;
}

h1 {
  font-size: 36px;
  font-weight: 700;
  padding: 0px;
  margin: 0px;
}

.hero-copy {
  font-size: 16px;
  color: var(--muted);
  padding: 0px;
  margin: 0px;
}

.cta-row {
  display: flex;
  gap: 12px;
  align-items: center;
  flex-wrap: wrap;
  width: 100%;
}

.cta {
  padding: 10px 16px;
  border-radius: 16px;
  border: 2px solid #1f2a1f;
  background: #1f2a1f;
  color: #ffffff;
  font-weight: 700;
  font-size: 14px;
  letter-spacing: 1px;
  transition: 0.2s ease;
}

.ghost {
  background: transparent;
  color: #1f2a1f;
  border: 2px solid #1f2a1f;
}

.small {
  padding: 8px 12px;
  font-size: 12px;
}

.cta:hover {
  background: #3fbf7f;
  border-color: #3fbf7f;
  color: #ffffff;
}

.ghost:hover {
  background: #1f2a1f;
  border-color: #1f2a1f;
  color: #ffffff;
}

.cta:active {
  background: #ffb65e;
  border-color: #ffb65e;
  color: #1f2a1f;
}

.stat-row {
  display: flex;
  gap: 18px;
  align-items: center;
  margin-top: 6px;
  flex-wrap: wrap;
  width: 100%;
}

.stat {
  display: flex;
  flex-direction: column;
  gap: 4px;
  padding: 10px 12px;
  background: #f6f2e6;
  border-radius: 16px;
  border: 1px solid #e8e0cf;
  width: 30%;
  min-width: 160px;
}

.stat-value {
  font-size: 22px;
  font-weight: 700;
  padding: 0px;
  margin: 0px;
}

.stat-label {
  font-size: 12px;
  color: var(--muted);
  padding: 0px;
  margin: 0px;
  letter-spacing: 1px;
}

.panel {
  background: linear-gradient(135deg, #f7f2dd 0%, #e7f7ea 100%);
  padding: 18px;
  border-radius: 22px;
  border: 1px solid #e3dccb;
  display: flex;
  flex-direction: column;
  gap: 12px;
}

.panel-kicker {
  font-size: 12px;
  letter-spacing: 2px;
  color: var(--muted);
  padding: 0px;
  margin: 0px;
}

.panel-card {
  background: #ffffff;
  border-radius: 16px;
  padding: 12px;
  border: 1px solid #efe6d4;
  display: flex;
  flex-direction: column;
  gap: 6px;
}

.panel-title {
  font-size: 16px;
  font-weight: 700;
  padding: 0px;
  margin: 0px;
}

.panel-copy {
  font-size: 13px;
  color: var(--muted);
  padding: 0px;
  margin: 0px;
}

.panel-tags {
  display: flex;
  gap: 8px;
  flex-wrap: wrap;
  width: 100%;
}

.chip {
  padding: 4px 8px;
  border-radius: 999px;
  background: #f1f5e8;
  color: #4f5c50;
  font-size: 11px;
  letter-spacing: 1px;
  border: 0px solid transparent;
}

.chip-accent {
  background: #1f9d6b;
  color: #ffffff;
}

.chip-soft {
  background: #ffe7c7;
  color: #8a6b3f;
}

.feature-grid {
  display: flex;
  gap: 16px;
  flex-wrap: wrap;
  margin-bottom: 20px;
  width: 100%;
}

.feature-card {
  width: 31%;
  min-width: 240px;
  background: #f9f5ea;
  border-radius: 18px;
  padding: 14px;
  border: 1px solid #eee4d2;
  display: flex;
  flex-direction: column;
  gap: 8px;
}

.feature-title {
  font-size: 16px;
  font-weight: 700;
  padding: 0px;
  margin: 0px;
}

.feature-copy {
  font-size: 13px;
  color: var(--muted);
  padding: 0px;
  margin: 0px;
}

.feature-footer {
  display: flex;
  gap: 6px;
  flex-wrap: wrap;
}

.footer-note {
  background: #1f2a1f;
  color: #fef7e6;
  border-radius: 20px;
  padding: 16px;
  display: flex;
  flex-direction: column;
  gap: 12px;
}

.footer-copy {
  color: #fef7e6;
  padding: 0px;
  margin: 0px;
}

.footer-actions {
  display: flex;
  gap: 10px;
  flex-wrap: wrap;
  width: 100%;
}

.footer-cta {
  border-color: #fef7e6;
  background: transparent;
  color: #fef7e6;
}

.footer-cta:hover {
  background: #fef7e6;
  border-color: #fef7e6;
  color: #1f2a1f;
}
</style>
</head>
<body>
  <div class="shell">
    <div class="nav">
      <div class="nav-left">
        <p class="brand"><span class="brand-mark">Sky</span> Garden</p>
        <button class="badge">Early Access</button>
      </div>
      <div class="nav-right">
        <button class="nav-pill">Seasons</button>
        <button class="nav-pill">Markets</button>
        <button class="nav-pill">Guilds</button>
      </div>
    </div>

    <div class="hero">
      <div class="hero-left">
        <h1>Grow floating gardens with rare seeds</h1>
        <p class="hero-copy">Curate lush terraces, automate harvest lines, and trade with friends across the sky. Every crop has a story and every bloom unlocks new quests.</p>
        <div class="cta-row">
          <button class="cta">Start Planting</button>
          <button class="cta ghost">Open Market</button>
        </div>
        <div class="stat-row">
          <div class="stat">
            <p class="stat-value">12.4k</p>
            <p class="stat-label">Daily gardeners</p>
          </div>
          <div class="stat">
            <p class="stat-value">420</p>
            <p class="stat-label">Rare seeds</p>
          </div>
          <div class="stat">
            <p class="stat-value">4.8</p>
            <p class="stat-label">Garden rating</p>
          </div>
        </div>
      </div>

      <div class="hero-right">
        <div class="panel">
          <p class="panel-kicker">TODAY IN THE SKY</p>
          <div class="panel-card">
            <p class="panel-title">Sunrise Festival</p>
            <p class="panel-copy">Gold yield is boosted while the clouds glow.</p>
            <div class="panel-tags">
              <button class="chip">08:00 - 20:00</button>
              <button class="chip chip-accent">x1.4 gold</button>
            </div>
          </div>
          <div class="panel-card">
            <p class="panel-title">Tea Blossom Delivery</p>
            <p class="panel-copy">Ship 12 blossoms to unlock a new path.</p>
            <div class="panel-tags">
              <button class="chip">Guild quest</button>
              <button class="chip chip-soft">New route</button>
            </div>
          </div>
        </div>
      </div>
    </div>

    <div class="feature-grid">
      <div class="feature-card">
        <p class="feature-title">Precision watering</p>
        <p class="feature-copy">Set drip schedules and let the soil do the work. Your plants stay hydrated even while you explore.</p>
        <div class="feature-footer">
          <button class="chip chip-soft">Auto</button>
          <button class="chip">Stable</button>
        </div>
      </div>
      <div class="feature-card">
        <p class="feature-title">Pet synergy</p>
        <p class="feature-copy">Match pets to crop types for steady buffs, faster growth, and bonus harvest bundles.</p>
        <div class="feature-footer">
          <button class="chip chip-accent">x1.2 xp</button>
          <button class="chip">Bonded</button>
        </div>
      </div>
      <div class="feature-card">
        <p class="feature-title">Weather alchemy</p>
        <p class="feature-copy">Craft micro-climates that change the look and yield of each floating plot.</p>
        <div class="feature-footer">
          <button class="chip">Cloudy</button>
          <button class="chip chip-soft">Rare</button>
        </div>
      </div>
    </div>

    <div class="footer-note">
      <p class="footer-copy">Plan your next season and unlock artisan tools for your greenhouse.</p>
      <div class="footer-actions">
        <button class="cta small footer-cta">Open journal</button>
        <button class="cta ghost small footer-cta">View quests</button>
      </div>
    </div>
  </div>
</body>
</html>
]=]

local HTML_LAYOUT_TEST = [=[
<!doctype html>
<html>
<head>
<style>
body {
  --ink: #1f2a1f;
  --muted: #5a695c;
  --leaf: #3fbf7f;
  --sun: #ffb65e;
  --paper: #fff7e7;
  --cream: #f7f2e7;
  --mint: #e3f5e9;
  background: linear-gradient(135deg, #e4f7ea 0%, #fff1d4 55%, #ffe3c2 100%);
  font-family: "montserrat", "ubuntu", sans-serif;
  color: var(--ink);
  padding: 24px;
}

.shell {
  width: 92%;
  max-width: 980px;
  margin: 0 auto;
  padding: 28px;
  background: var(--paper);
  border-radius: 28px;
  border: 1px solid #e8e0cf;
  box-shadow: 0px 18px 40px 0px #d4c7b3;
}

.section {
  background: #ffffff;
  border-radius: 18px;
  padding: 16px;
  border: 1px solid #efe6d4;
  margin-bottom: 20px;
}

.section-title {
  font-size: 12px;
  letter-spacing: 2px;
  color: var(--muted);
  margin: 0 0 10px 0;
}

.row {
  display: flex;
  gap: 24px;
  flex-wrap: wrap;
}

.col-58 {
  width: 58%;
  min-width: 320px;
  background: #f6f2e6;
  border-radius: 16px;
  padding: 12px;
  border: 1px dashed #d6cbb7;
}

.col-42 {
  width: 42%;
  min-width: 260px;
  background: #eaf5e9;
  border-radius: 16px;
  padding: 12px;
  border: 1px dashed #cfe0cf;
}

.chip-row {
  display: flex;
  gap: 8px;
  flex-wrap: wrap;
}

.chip {
  padding: 4px 10px;
  border-radius: 999px;
  background: #f1f5e8;
  color: #4f5c50;
  font-size: 11px;
  letter-spacing: 1px;
  border: 0px solid transparent;
}

.chip-accent {
  background: #1f9d6b;
  color: #ffffff;
}

.cards {
  display: flex;
  gap: 16px;
  flex-wrap: wrap;
  margin-bottom: 20px;
}

.card {
  width: 31%;
  min-width: 220px;
  background: #f9f5ea;
  border-radius: 18px;
  padding: 12px;
  border: 1px solid #eee4d2;
  display: flex;
  flex-direction: column;
  gap: 8px;
}

.card-title {
  font-size: 16px;
  font-weight: 700;
  margin: 0;
}

.card-copy {
  font-size: 13px;
  color: var(--muted);
  margin: 0;
}

.footer-test {
  background: #1f2a1f;
  color: #fef7e6;
  border-radius: 20px;
  padding: 16px;
}
</style>
</head>
<body>
  <div class="shell">
    <div class="section">
      <p class="section-title">FLEX WRAP TEST (58% + 42% + GAP)</p>
      <div class="row">
        <div class="col-58">
          <p class="card-title">Left 58%</p>
          <p class="card-copy">Khối này nên nằm trên cùng dòng nếu đủ chỗ, nhưng nếu gap + width vượt quá container thì phải xuống dòng.</p>
        </div>
        <div class="col-42">
          <p class="card-title">Right 42%</p>
          <p class="card-copy">Quan sát xem khối này có xuống dòng không.</p>
        </div>
      </div>
    </div>

    <div class="section">
      <p class="section-title">CHIP MIN-CONTENT TEST</p>
      <div class="chip-row">
        <button class="chip">Short</button>
        <button class="chip">Medium label</button>
        <button class="chip chip-accent">Very long label should not truncate</button>
        <button class="chip">Another</button>
      </div>
    </div>

    <div class="section">
      <p class="section-title">FLEX ROW HEIGHT + MARGIN-BOTTOM</p>
      <div class="cards">
        <div class="card">
          <p class="card-title">Card A</p>
          <p class="card-copy">Một đoạn text dài để kiểm tra auto height và wrap trong card.</p>
          <div class="chip-row">
            <button class="chip">Tag</button>
            <button class="chip">Label</button>
          </div>
        </div>
        <div class="card">
          <p class="card-title">Card B</p>
          <p class="card-copy">Text dài hơn một chút để kiểm tra line-height và spacing.</p>
          <div class="chip-row">
            <button class="chip chip-accent">x1.2 xp</button>
            <button class="chip">Bonded</button>
          </div>
        </div>
        <div class="card">
          <p class="card-title">Card C</p>
          <p class="card-copy">Đây là card thứ ba, kiểm tra chiều cao row và khoảng cách với footer.</p>
          <div class="chip-row">
            <button class="chip">Cloudy</button>
            <button class="chip">Rare</button>
          </div>
        </div>
      </div>
      <div class="footer-test">
        Footer này không được dính vào card phía trên.
      </div>
    </div>
  </div>
</body>
</html>
]=]

local HTML = USE_LAYOUT_TEST and HTML_LAYOUT_TEST or HTML_REAL

local function createCanvas(screenGui: ScreenGui)
	local canvas = Instance.new("Frame")
	canvas.Name = "HTMLRoot"
	canvas.AnchorPoint = Vector2.new(0, 0)
	canvas.Position = UDim2.new(0, 0, 0, 0)
	canvas.Size = UDim2.new(1, 0, 1, 0)
	canvas.BackgroundTransparency = 1
	canvas.ClipsDescendants = false
	canvas.Parent = screenGui
	return canvas
end

local function resolveHtmlModules()
	return HtmlParser, GuiBuilder, nil
end

local function hasClass(instance: Instance, className: string): boolean
	local classes = instance:GetAttribute("CssClasses")
	if not classes then
		return false
	end

	for token in string.gmatch(classes, "%S+") do
		if token == className then
			return true
		end
	end

	return false
end

local function collectByClass(root: Instance, className: string): { Instance }
	local matches = {}
	for _, inst in ipairs(root:GetDescendants()) do
		if inst:IsA("GuiObject") and hasClass(inst, className) then
			table.insert(matches, inst)
		end
	end
	return matches
end

local function tryDecodeJson(jsonText: string?)
	if not jsonText or jsonText == "" then
		return nil
	end
	local ok, decoded = pcall(HttpService.JSONDecode, HttpService, jsonText)
	if ok then
		return decoded
	end
	return nil
end

local function getPaddingOffsets(gui: GuiObject)
	local padding = gui:FindFirstChildOfClass("UIPadding")
	if not padding then
		return 0, 0, 0, 0
	end
	return padding.PaddingLeft.Offset, padding.PaddingRight.Offset, padding.PaddingTop.Offset, padding.PaddingBottom.Offset
end

local function parseGapValue(rawValue: any, axisSize: number?)
	if rawValue == nil then
		return nil
	end
	local token = tostring(rawValue)
	local num = token:match("^([%-%d%.]+)px$")
	if num then
		return tonumber(num)
	end
	local plain = tonumber(token)
	if plain then
		return plain
	end
	local percent = token:match("^([%-%d%.]+)%%$")
	if percent and axisSize then
		return (tonumber(percent) / 100) * axisSize
	end
	return nil
end

local function debugFlexContainer(container: GuiObject, label: string)
	local styles = tryDecodeJson(container:GetAttribute("BaseCssStyles"))
	local display = tostring((styles and styles.display) or container:GetAttribute("ComputedDisplay") or "")
	local direction = tostring((styles and styles["flex-direction"]) or container:GetAttribute("FlexDirection") or "row")
	local wrap = tostring((styles and styles["flex-wrap"]) or container:GetAttribute("FlexWrap") or "nowrap")
	local gapRaw = (styles and styles.gap) or container:GetAttribute("FlexGap")
	local rowGapRaw = (styles and (styles["row-gap"] or styles["grid-row-gap"])) or container:GetAttribute("FlexRowGap")
	local colGapRaw = (styles and (styles["column-gap"] or styles["grid-column-gap"])) or container:GetAttribute("FlexColumnGap")

	local padLeft, padRight, padTop, padBottom = getPaddingOffsets(container)
	local innerWidth = math.max(0, container.AbsoluteSize.X - padLeft - padRight)
	local innerHeight = math.max(0, container.AbsoluteSize.Y - padTop - padBottom)
	local gap = parseGapValue(gapRaw, innerWidth) or 0
	local rowGap = parseGapValue(rowGapRaw, innerHeight) or gap
	local colGap = parseGapValue(colGapRaw, innerWidth) or gap

	print(("[HTMLDebug] %s -> %s"):format(label, container:GetFullName()))
	print(("[HTMLDebug] display=%s flexDirection=%s flexWrap=%s gap=%s rowGap=%s colGap=%s"):format(
		display,
		direction,
		wrap,
		tostring(gapRaw),
		tostring(rowGapRaw),
		tostring(colGapRaw)
	))
	print(("[HTMLDebug] size=%.1f,%.1f inner=%.1f,%.1f padding LRTB=%d,%d,%d,%d"):format(
		container.AbsoluteSize.X,
		container.AbsoluteSize.Y,
		innerWidth,
		innerHeight,
		padLeft,
		padRight,
		padTop,
		padBottom
	))

	local children = {}
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then
			table.insert(children, child)
		end
	end
	table.sort(children, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)

	local containerPos = container.AbsolutePosition
	for _, child in ipairs(children) do
		local childPos = child.AbsolutePosition
		local relX = childPos.X - containerPos.X
		local relY = childPos.Y - containerPos.Y
		local childPadLeft, childPadRight, childPadTop, childPadBottom = getPaddingOffsets(child)
		print(("[HTMLDebug]  - %s class='%s' display=%s box=%s pos=%.1f,%.1f size=%.1f,%.1f pad=%d,%d,%d,%d widthScale=%s widthOffset=%s"):format(
			child.Name,
			tostring(child:GetAttribute("CssClasses") or ""),
			tostring(child:GetAttribute("ComputedDisplay") or ""),
			tostring(child:GetAttribute("BoxSizing") or "content-box"),
			relX,
			relY,
			child.AbsoluteSize.X,
			child.AbsoluteSize.Y,
			childPadLeft,
			childPadRight,
			childPadTop,
			childPadBottom,
			tostring(child:GetAttribute("CssWidthScale")),
			tostring(child:GetAttribute("CssWidthOffset"))
		))
	end

	local isRow = direction == "row" or direction == "row-reverse"
	local mainGap = isRow and colGap or rowGap
	local rows = {}
	local tolerance = 1
	for _, child in ipairs(children) do
		local relY = child.AbsolutePosition.Y - containerPos.Y
		local rowBucket = nil
		for _, row in ipairs(rows) do
			if math.abs(row.y - relY) <= tolerance then
				rowBucket = row
				break
			end
		end
		if not rowBucket then
			rowBucket = { y = relY, items = {} }
			table.insert(rows, rowBucket)
		end
		table.insert(rowBucket.items, child)
	end

	for index, row in ipairs(rows) do
		table.sort(row.items, function(a, b)
			return a.AbsolutePosition.X < b.AbsolutePosition.X
		end)
		local sumWidth = 0
		local maxRight = 0
		for _, item in ipairs(row.items) do
			sumWidth += item.AbsoluteSize.X
			local relX = item.AbsolutePosition.X - containerPos.X
			maxRight = math.max(maxRight, relX + item.AbsoluteSize.X)
		end
		local gaps = mainGap * math.max(0, #row.items - 1)
		local totalUsed = sumWidth + gaps
		local overflow = totalUsed - innerWidth
		print(("[HTMLDebug]  row %d: items=%d used=%.1f inner=%.1f overflow=%.1f maxRight=%.1f gap=%.1f"):format(
			index,
			#row.items,
			totalUsed,
			innerWidth,
			overflow,
			maxRight,
			mainGap
		))
	end
end

local function debugByClasses(root: Instance)
	for _, className in ipairs(DEBUG_CLASSES) do
		local targets = collectByClass(root, className)
		for index, gui in ipairs(targets) do
			debugFlexContainer(gui :: GuiObject, className .. "#" .. tostring(index))
		end
	end
end

function HtmlExample.Init(_main, localPlayer: Player?)
	if HtmlExample._initializing then
		return
	end
	HtmlExample._initializing = true
	HtmlExample._initialized = false

	local player = localPlayer or Players.LocalPlayer
	if not player then
		HtmlExample._initializing = false
		return
	end
	if ALLOWED_PLAYER_NAME and player.Name ~= ALLOWED_PLAYER_NAME then
		local playerGui = player:FindFirstChild("PlayerGui")
		local existing = playerGui and playerGui:FindFirstChild("HTMLToRobloxExample")
		if existing then
			existing:Destroy()
		end
		HtmlExample._initializing = false
		return
	end

	local parser, builder, resolveErr = resolveHtmlModules()
	if not parser or not builder then
		warn("HTMLToRobloxExample: Missing dependency", resolveErr)
		HtmlExample._initializing = false
		return
	end

	local node, err = parser.parseWithErrorHandling(HTML)
	if not node then
		warn("HTMLToRobloxExample: Failed to parse HTML", err)
		HtmlExample._initializing = false
		return
	end

	local playerGui = player:WaitForChild("PlayerGui", math.huge)
	local existing = playerGui:FindFirstChild("HTMLToRobloxExample")
	if existing then
		existing:Destroy()
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "HTMLToRobloxExample"
	screenGui.IgnoreGuiInset = true
	screenGui.ResetOnSpawn = false
	screenGui.DisplayOrder = 20
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local canvas = createCanvas(screenGui)

	task.wait()

	local ok, buildErr = pcall(builder.build, canvas, node)
	if not ok then
		warn("HTMLToRobloxExample: Build failed", buildErr)
		screenGui:Destroy()
		HtmlExample._initializing = false
		return
	end

	if DEBUG_LAYOUT then
		task.delay(0.2, function()
			if not screenGui.Parent then
				return
			end
			debugByClasses(canvas)
		end)
	end

	local cards = collectByClass(canvas, "feature-card")
	local delayTime = 0
	for _, card in ipairs(cards) do
		if card:IsA("Frame") then
			local cardScale = Instance.new("UIScale")
			cardScale.Scale = 0.96
			cardScale.Parent = card
			TweenService:Create(
				cardScale,
				TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delayTime),
				{ Scale = 1 }
			):Play()
			delayTime = delayTime + 0.07
		end
	end

	HtmlExample._initialized = true
	HtmlExample._initializing = false
end

return HtmlExample
