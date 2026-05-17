local JSTranspiler = {}

-- Helper function to yield during long operations
local function yieldIfNeeded(JSEngine)
	if JSEngine and JSEngine.yieldIfNeeded then
		JSEngine.yieldIfNeeded()
	end
end

-- Registry of supported JavaScript features
local FeatureRegistry = {
	-- Console functions
	console = {
		["console%.log"] = "print",
		["console%.warn"] = "warn", 
		["console%.error"] = "error",
		["console%.info"] = "print",
		["console%.debug"] = "print",
		["console%.trace"] = "print",
		["console%.clear"] = "-- console.clear() not supported",
		["console%.time"] = "-- console.time() not supported",
		["console%.timeEnd"] = "-- console.timeEnd() not supported"
	},

	-- Variable declarations
	variables = {
		["let%s+"] = "local ",
		["const%s+"] = "local ",
		["var%s+"] = "local "
	},

	-- Operators and syntax
	operators = {
		["==="] = "==",
		["!=="] = "~=",
		["!="] = "~=",
		["%+%+"] = "+ 1", -- Will need special handling
		["%-%-"] = "- 1", -- Will need special handling
		["&&"] = "and",
		["%|%|"] = "or",
		["!"] = "not "
	},

	-- Control structures
	controlFlow = {
		["if%s*%((.-)%)"] = "if %1 then",
		["else%s*{"] = "else",
		["else%s+if"] = "elseif",
		["while%s*%((.-)%)"] = "while %1 do",
		["do%s*{"] = "repeat",
		["break;?"] = "break",
		["continue;?"] = "-- continue not supported, use goto",
		["return%s*;"] = "return"
	},

	-- Math object
	math = {
		["Math%.PI"] = "math.pi",
		["Math%.E"] = "math.exp(1)",
		["Math%.abs%("] = "math.abs(",
		["Math%.acos%("] = "math.acos(",
		["Math%.asin%("] = "math.asin(",
		["Math%.atan%("] = "math.atan(",
		["Math%.atan2%("] = "math.atan2(",
		["Math%.ceil%("] = "math.ceil(",
		["Math%.cos%("] = "math.cos(",
		["Math%.exp%("] = "math.exp(",
		["Math%.floor%("] = "math.floor(",
		["Math%.log%("] = "math.log(",
		["Math%.max%("] = "math.max(",
		["Math%.min%("] = "math.min(",
		["Math%.pow%("] = "math.pow(",
		["Math%.random%("] = "math.random(",
		["Math%.round%("] = "JSEngine.StdLib.Math.round(",
		["Math%.sin%("] = "math.sin(",
		["Math%.sqrt%("] = "math.sqrt(",
		["Math%.tan%("] = "math.tan("
	},

	-- String methods
	string = {
		["%.length"] = "#",
		["%.charAt%("] = "JSEngine.StdLib.String.charAt(",
		["%.charCodeAt%("] = "string.byte(",
		["%.indexOf%("] = "JSEngine.StdLib.String.indexOf(",
		["%.lastIndexOf%("] = "JSEngine.StdLib.String.lastIndexOf(",
		["%.slice%("] = "JSEngine.StdLib.String.slice(",
		["%.substring%("] = "JSEngine.StdLib.String.substring(",
		["%.substr%("] = "JSEngine.StdLib.String.substr(",
		["%.toLowerCase%("] = "string.lower(",
		["%.toUpperCase%("] = "string.upper(",
		["%.trim%("] = "JSEngine.StdLib.String.trim(",
		["%.replace%("] = "JSEngine.StdLib.String.replace(",
		["%.split%("] = "JSEngine.StdLib.String.split(",
		["%.match%("] = "JSEngine.StdLib.String.match(",
		["%.search%("] = "JSEngine.StdLib.String.search("
	},

	-- Array methods
	array = {
		["%.push%("] = "table.insert(",
		["%.pop%("] = "table.remove(",
		["%.shift%("] = "table.remove(%, 1)",
		["%.unshift%("] = "JSEngine.StdLib.Array.unshift(",
		["%.splice%("] = "JSEngine.StdLib.Array.splice(",
		["%.slice%("] = "JSEngine.StdLib.Array.slice(",
		["%.concat%("] = "JSEngine.StdLib.Array.concat(",
		["%.join%("] = "table.concat(",
		["%.reverse%("] = "JSEngine.StdLib.Array.reverse(",
		["%.sort%("] = "table.sort(",
		["%.indexOf%("] = "JSEngine.StdLib.Array.indexOf(",
		["%.lastIndexOf%("] = "JSEngine.StdLib.Array.lastIndexOf(",
		["%.forEach%("] = "JSEngine.StdLib.Array.forEach(",
		["%.map%("] = "JSEngine.StdLib.Array.map(",
		["%.filter%("] = "JSEngine.StdLib.Array.filter(",
		["%.reduce%("] = "JSEngine.StdLib.Array.reduce(",
		["%.find%("] = "JSEngine.StdLib.Array.find(",
		["%.findIndex%("] = "JSEngine.StdLib.Array.findIndex(",
		["%.some%("] = "JSEngine.StdLib.Array.some(",
		["%.every%("] = "JSEngine.StdLib.Array.every(",
		["%.includes%("] = "JSEngine.StdLib.Array.includes("
	},

	-- Object methods
	object = {
		["Object%.keys%("] = "JSEngine.StdLib.Object.keys(",
		["Object%.values%("] = "JSEngine.StdLib.Object.values(",
		["Object%.entries%("] = "JSEngine.StdLib.Object.entries(",
		["Object%.assign%("] = "JSEngine.StdLib.Object.assign(",
		["Object%.create%("] = "JSEngine.StdLib.Object.create(",
		["Object%.defineProperty%("] = "JSEngine.StdLib.Object.defineProperty(",
		["%.hasOwnProperty%("] = "JSEngine.StdLib.Object.hasOwnProperty(",
		["%.toString%("] = "tostring(",
		["%.valueOf%("] = "JSEngine.StdLib.Object.valueOf("
	},

	-- Date object
	date = {
		["new Date%("] = "JSEngine.StdLib.Date.new(",
		["Date%.now%("] = "JSEngine.StdLib.Date.now(",
		["Date%.parse%("] = "JSEngine.StdLib.Date.parse(",
		["%.getTime%("] = "JSEngine.StdLib.Date.getTime(",
		["%.getFullYear%("] = "JSEngine.StdLib.Date.getFullYear(",
		["%.getMonth%("] = "JSEngine.StdLib.Date.getMonth(",
		["%.getDate%("] = "JSEngine.StdLib.Date.getDate(",
		["%.getHours%("] = "JSEngine.StdLib.Date.getHours(",
		["%.getMinutes%("] = "JSEngine.StdLib.Date.getMinutes(",
		["%.getSeconds%("] = "JSEngine.StdLib.Date.getSeconds(",
		["%.setFullYear%("] = "JSEngine.StdLib.Date.setFullYear(",
		["%.setMonth%("] = "JSEngine.StdLib.Date.setMonth(",
		["%.setDate%("] = "JSEngine.StdLib.Date.setDate("
	},

	-- JSON object
	json = {
		["JSON%.stringify%("] = "JSEngine.StdLib.JSON.stringify(",
		["JSON%.parse%("] = "JSEngine.StdLib.JSON.parse("
	},

	-- Standard library functions
	stdLib = {
		["parseInt%("] = "JSEngine.StdLib.parseInt(",
		["parseFloat%("] = "JSEngine.StdLib.parseFloat(",
		["isNaN%("] = "JSEngine.StdLib.isNaN(",
		["isFinite%("] = "JSEngine.StdLib.isFinite(",
		["setTimeout%("] = "JSEngine.StdLib.setTimeout(",
		["clearTimeout%("] = "JSEngine.StdLib.clearTimeout(",
		["setInterval%("] = "JSEngine.StdLib.setInterval(",
		["clearInterval%("] = "JSEngine.StdLib.clearInterval(",
		["encodeURIComponent%("] = "JSEngine.StdLib.encodeURIComponent(",
		["decodeURIComponent%("] = "JSEngine.StdLib.decodeURIComponent(",
		["escape%("] = "JSEngine.StdLib.escape(",
		["unescape%("] = "JSEngine.StdLib.unescape("
	},

	-- DOM methods
	dom = {
		["document%.getElementById%("] = "JSEngine.getElementById(",
		["document%.getElementsByClassName%("] = "JSEngine.getElementsByClassName(",
		["document%.getElementsByTagName%("] = "JSEngine.getElementsByTagName(",
		["document%.querySelector%("] = "JSEngine.querySelector(",
		["document%.querySelectorAll%("] = "JSEngine.querySelectorAll(",
		["document%.createElement%("] = "JSEngine.createElement(",
		["document%.createTextNode%("] = "JSEngine.createTextNode(",
		["%.appendChild%("] = "JSEngine.appendChild(",
		["%.removeChild%("] = "JSEngine.removeChild(",
		["%.insertBefore%("] = "JSEngine.insertBefore(",
		["%.cloneNode%("] = "JSEngine.cloneNode(",
		["%.getAttribute%("] = "JSEngine.getAttribute(",
		["%.setAttribute%("] = "JSEngine.setAttribute(",
		["%.removeAttribute%("] = "JSEngine.removeAttribute(",
		["%.hasAttribute%("] = "JSEngine.hasAttribute(",
		["%.classList%.add%("] = "JSEngine.classList.add(",
		["%.classList%.remove%("] = "JSEngine.classList.remove(",
		["%.classList%.toggle%("] = "JSEngine.classList.toggle(",
		["%.classList%.contains%("] = "JSEngine.classList.contains(",
		["%.addEventListener%("] = "JSEngine.addEventListener(",
		["%.removeEventListener%("] = "JSEngine.removeEventListener(",
		["%.focus%("] = "JSEngine.focus(",
		["%.blur%("] = "JSEngine.blur(",
		["%.click%("] = "JSEngine.click(",
		["%.submit%("] = "JSEngine.submit("
	},

	-- DOM properties
	domProperties = {
		["%.innerHTML"] = "JSEngine.innerHTML",
		["%.innerText"] = "JSEngine.innerText",
		["%.textContent"] = "JSEngine.textContent",
		["%.value"] = "JSEngine.value",
		["%.checked"] = "JSEngine.checked",
		["%.disabled"] = "JSEngine.disabled",
		["%.hidden"] = "JSEngine.hidden",
		["%.className"] = "JSEngine.className",
		["%.id"] = "JSEngine.id",
		["%.style"] = "JSEngine.style",
		["%.offsetWidth"] = "JSEngine.offsetWidth",
		["%.offsetHeight"] = "JSEngine.offsetHeight",
		["%.clientWidth"] = "JSEngine.clientWidth",
		["%.clientHeight"] = "JSEngine.clientHeight",
		["%.scrollTop"] = "JSEngine.scrollTop",
		["%.scrollLeft"] = "JSEngine.scrollLeft"
	},

	-- Window object
	window = {
		["window%.alert%("] = "JSEngine.alert(",
		["window%.confirm%("] = "JSEngine.confirm(",
		["window%.prompt%("] = "JSEngine.prompt(",
		["window%.open%("] = "JSEngine.windowOpen(",
		["window%.close%("] = "JSEngine.windowClose(",
		["window%.location%.href"] = "JSEngine.location.href",
		["window%.location%.reload%("] = "JSEngine.location.reload(",
		["location%.href"] = "JSEngine.location.href",
		["location%.reload%("] = "JSEngine.location.reload(",
		["history%.back%("] = "JSEngine.history.back(",
		["history%.forward%("] = "JSEngine.history.forward(",
		["history%.go%("] = "JSEngine.history.go("
	},

	-- Event handling
	events = {
		["%.onclick"] = "JSEngine.onclick",
		["%.onload"] = "JSEngine.onload",
		["%.onchange"] = "JSEngine.onchange",
		["%.onsubmit"] = "JSEngine.onsubmit",
		["%.onkeydown"] = "JSEngine.onkeydown",
		["%.onkeyup"] = "JSEngine.onkeyup",
		["%.onmousedown"] = "JSEngine.onmousedown",
		["%.onmouseup"] = "JSEngine.onmouseup",
		["%.onmouseover"] = "JSEngine.onmouseover",
		["%.onmouseout"] = "JSEngine.onmouseout"
	},

	-- jQuery (basic support)
	jquery = {
		["%$%("] = "JSEngine.jQuery(",
		["%.hide%("] = "JSEngine.jQuery.hide(",
		["%.show%("] = "JSEngine.jQuery.show(",
		["%.fadeIn%("] = "JSEngine.jQuery.fadeIn(",
		["%.fadeOut%("] = "JSEngine.jQuery.fadeOut(",
		["%.slideUp%("] = "JSEngine.jQuery.slideUp(",
		["%.slideDown%("] = "JSEngine.jQuery.slideDown(",
		["%.css%("] = "JSEngine.jQuery.css(",
		["%.html%("] = "JSEngine.jQuery.html(",
		["%.text%("] = "JSEngine.jQuery.text(",
		["%.val%("] = "JSEngine.jQuery.val(",
		["%.attr%("] = "JSEngine.jQuery.attr(",
		["%.addClass%("] = "JSEngine.jQuery.addClass(",
		["%.removeClass%("] = "JSEngine.jQuery.removeClass(",
		["%.toggleClass%("] = "JSEngine.jQuery.toggleClass(",
		["%.each%("] = "JSEngine.jQuery.each(",
		["%.on%("] = "JSEngine.jQuery.on(",
		["%.off%("] = "JSEngine.jQuery.off("
	}
}

-- Track unsupported features
local unsupportedFeatures = {}

local function warnUnsupported(feature, context)
	local key = feature .. ":" .. (context or "unknown")
	if not unsupportedFeatures[key] then
		warn("JSTranspiler: Unsupported JavaScript feature: " .. feature .. (context and (" in context: " .. context) or ""))
		unsupportedFeatures[key] = true
	end
end

-- Check for unsupported patterns
local function checkUnsupportedPatterns(js)
	-- Check for async/await
	if js:match("async%s+function") or js:match("await%s+") then
		warnUnsupported("async/await", "asynchronous programming")
	end

	-- Check for Promises
	if js:match("new%s+Promise") or js:match("%.then%(") or js:match("%.catch%(") then
		warnUnsupported("Promises", "asynchronous programming")
	end

	-- Check for destructuring
	if js:match("{%s*[%w,_%s]+%s*}%s*=") or js:match("%[%s*[%w,_%s]+%s*%]%s*=") then
		warnUnsupported("destructuring assignment", "ES6 features")
	end

	-- Check for spread operator
	if js:match("%.%.%.") then
		warnUnsupported("spread operator", "ES6 features")
	end

	-- Check for template literals
	if js:match("`[^`]*`") then
		warnUnsupported("template literals", "ES6 features")
	end

	-- Check for classes
	if js:match("class%s+%w+") then
		warnUnsupported("ES6 classes", "object-oriented programming")
	end

	-- Check for modules
	if js:match("import%s+") or js:match("export%s+") then
		warnUnsupported("ES6 modules", "import/export")
	end

	-- Check for switch statements
	if js:match("switch%s*%(") then
		warnUnsupported("switch statements", "control flow")
	end

	-- Check for try/catch
	if js:match("try%s*{") or js:match("catch%s*%(") then
		warnUnsupported("try/catch/finally", "error handling")
	end

	-- Check for regular expressions
	if js:match("/%[^%/]*%/[gim]*") or js:match("new%s+RegExp") then
		warnUnsupported("regular expressions", "pattern matching")
	end

	-- Check for fetch API
	if js:match("fetch%(") then
		warnUnsupported("fetch API", "HTTP requests")
	end

	-- Check for local/session storage
	if js:match("localStorage") or js:match("sessionStorage") then
		warnUnsupported("browser storage", "localStorage/sessionStorage")
	end

	-- Check for advanced for loops
	if js:match("for%s*%(%s*%w+%s+in%s+") then
		warnUnsupported("for...in loops", "object iteration")
	end
	if js:match("for%s*%(%s*%w+%s+of%s+") then
		warnUnsupported("for...of loops", "iterable iteration")
	end

	-- Check for generators
	if js:match("function%s*%*") or js:match("yield%s+") then
		warnUnsupported("generators", "ES6 features")
	end

	-- Check for symbols
	if js:match("Symbol%(") then
		warnUnsupported("Symbol primitive", "ES6 features")
	end

	-- Check for Proxy
	if js:match("new%s+Proxy") then
		warnUnsupported("Proxy object", "meta-programming")
	end

	-- Check for WeakMap/WeakSet
	if js:match("new%s+WeakMap") or js:match("new%s+WeakSet") then
		warnUnsupported("WeakMap/WeakSet", "advanced collections")
	end
end

function JSTranspiler.transpile(js, JSEngine)
	-- Check for unsupported patterns first
	checkUnsupportedPatterns(js)

	if JSEngine then yieldIfNeeded(JSEngine) end

	-- Handle comments
	js = js:gsub("//[^\n]*", "") -- Remove single line comments
	js = js:gsub("/%*.--%*/", "") -- Remove multi-line comments

	if JSEngine then yieldIfNeeded(JSEngine) end

	-- Apply transformations from registry
	for category, patterns in pairs(FeatureRegistry) do
		for pattern, replacement in pairs(patterns) do
			if JSEngine then yieldIfNeeded(JSEngine) end
			js = js:gsub(pattern, replacement)
		end
	end

	if JSEngine then yieldIfNeeded(JSEngine) end

	-- Handle special cases that need more complex logic

	-- Handle arrow functions
	js = js:gsub("%(([^)]-)%)%s*=>%s*{", "function(%1)")
	js = js:gsub("([%w_]+)%s*=>%s*{", "function(%1)")
	js = js:gsub("%(([^)]-)%)%s*=>%s*([^;{]+)", "function(%1) return %2 end")

	if JSEngine then yieldIfNeeded(JSEngine) end

	-- Handle for loops
	js = js:gsub("for%s*%((.-)%s*;%s*(.-)%s*;%s*(.-)%)", 
		function(init, cond, incr)
			local luaInit = init:gsub("var%s+", "local "):gsub("let%s+", "local ")
			return luaInit .. " while " .. cond .. " do task.spawn(function() " .. incr
		end
	)

	if JSEngine then yieldIfNeeded(JSEngine) end

	-- Handle increment/decrement operators (basic cases)
	js = js:gsub("([%w_]+)%+%+", "%1 = %1 + 1")
	js = js:gsub("([%w_]+)%-%-", "%1 = %1 - 1")
	js = js:gsub("%+%+([%w_]+)", "%1 = %1 + 1; %1")
	js = js:gsub("%-%-([%w_]+)", "%1 = %1 - 1; %1")

	if JSEngine then yieldIfNeeded(JSEngine) end

	-- Handle compound assignments
	js = js:gsub("([%w_]+)%s*%+=%s*([^;]+)", "%1 = %1 + (%2)")
	js = js:gsub("([%w_]+)%s*%-=%s*([^;]+)", "%1 = %1 - (%2)")
	js = js:gsub("([%w_]+)%s*%*=%s*([^;]+)", "%1 = %1 * (%2)")
	js = js:gsub("([%w_]+)%s*//=%s*([^;]+)", "%1 = %1 / (%2)")
	js = js:gsub("([%w_]+)%s*%%=%s*([^;]+)", "%1 = %1 % (%2)")

	if JSEngine then yieldIfNeeded(JSEngine) end

	-- Handle function declarations
	js = js:gsub("function%s+([%w_]+)%s*%(([^)]-)%)", "function %1(%2)")

	if JSEngine then yieldIfNeeded(JSEngine) end

	-- Handle object literal syntax (basic)
	js = js:gsub("{%s*([%w_]+):%s*([^,}]+)", "{[\"%1\"] = %2")

	if JSEngine then yieldIfNeeded(JSEngine) end

	-- Handle array access with bracket notation
	js = js:gsub("%[([%d]+)%]", "[%1 + 1]") -- Convert 0-based to 1-based indexing

	if JSEngine then yieldIfNeeded(JSEngine) end

	-- Clean up syntax
	js = js:gsub("};", "end")
	js = js:gsub("}", "end")
	js = js:gsub(";", "")

	if JSEngine then yieldIfNeeded(JSEngine) end

	return js
end

function JSTranspiler.executeDirectly(jsCode, JSEngine)
	local luaCode = JSTranspiler.transpile(jsCode, JSEngine)
	local result = nil

	-- Extract and execute print statements
	for statement in luaCode:gmatch("print%s*%(([^)]+)%)") do
		if JSEngine then yieldIfNeeded(JSEngine) end
		local content = statement:gsub("[\"']", "")
		print(content)
	end

	-- Extract and execute warn statements
	for statement in luaCode:gmatch("warn%s*%(([^)]+)%)") do
		if JSEngine then yieldIfNeeded(JSEngine) end
		local content = statement:gsub("[\"']", "")
		warn(content)
	end

	-- Extract and execute error statements
	for statement in luaCode:gmatch("error%s*%(([^)]+)%)") do
		if JSEngine then yieldIfNeeded(JSEngine) end
		local content = statement:gsub("[\"']", "")
		error(content)
	end

	-- Extract variable assignments
	for varName, value in luaCode:gmatch("local%s+([%w_]+)%s*=%s*([^%s]+)") do
		if JSEngine then yieldIfNeeded(JSEngine) end
		if JSEngine.variables then
			JSEngine.variables[varName] = tonumber(value) or value:gsub("[\"']", "")
		end
	end

	-- Try to execute the full code if it's simple enough
	pcall(function()
		local fn, err = loadstring(luaCode)
		if fn then
			result = fn()
		end
	end)

	-- Check for return false pattern
	if luaCode:match("return%s+false") then
		result = false
	end

	return result
end

-- Utility function to get list of supported features
function JSTranspiler.getSupportedFeatures()
	local features = {}
	for category, patterns in pairs(FeatureRegistry) do
		features[category] = {}
		for pattern, replacement in pairs(patterns) do
			table.insert(features[category], pattern)
		end
	end
	return features
end

-- Utility function to get list of unsupported features encountered
function JSTranspiler.getUnsupportedFeatures()
	return unsupportedFeatures
end

-- Clear unsupported features tracking
function JSTranspiler.clearUnsupportedFeatures()
	unsupportedFeatures = {}
end

return JSTranspiler