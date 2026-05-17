local Utils = {}

function Utils.normalizeWhitespace(text)
	if not text then
		return ""
	end
	return tostring(text):gsub("%s+", " ")
end

function Utils.trim(s)
	return s:match("^%s*(.-)%s*$")
end

function Utils.splitTopLevel(value, separator)
	local results = {}
	if not value then
		return results
	end

	local depth = 0
	local current = ""
	for i = 1, #value do
		local ch = value:sub(i, i)
		if ch == "(" then
			depth = depth + 1
		elseif ch == ")" then
			depth = math.max(0, depth - 1)
		end

		if ch == separator and depth == 0 then
			local trimmed = Utils.trim(current)
			if trimmed ~= "" then
				table.insert(results, trimmed)
			end
			current = ""
		else
			current ..= ch
		end
	end

	local trimmed = Utils.trim(current)
	if trimmed ~= "" then
		table.insert(results, trimmed)
	end

	return results
end

function Utils.splitTopLevelWhitespace(value)
	local results = {}
	if not value then
		return results
	end

	local depth = 0
	local current = ""
	for i = 1, #value do
		local ch = value:sub(i, i)
		if ch == "(" then
			depth = depth + 1
		elseif ch == ")" then
			depth = math.max(0, depth - 1)
		end

		if ch:match("%s") and depth == 0 then
			local trimmed = Utils.trim(current)
			if trimmed ~= "" then
				table.insert(results, trimmed)
			end
			current = ""
		else
			current ..= ch
		end
	end

	local trimmed = Utils.trim(current)
	if trimmed ~= "" then
		table.insert(results, trimmed)
	end

	return results
end

return Utils
