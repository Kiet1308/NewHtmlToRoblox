local State = {}

State.IMPORTANT_PROPERTIES = setmetatable({}, { __mode = "k" })
State.TEXT_SHADOW_STATE = setmetatable({}, { __mode = "k" })
State.BOX_SHADOW_STATE = setmetatable({}, { __mode = "k" })
State.FLEX_CHILD_SIZE_CONNECTIONS = setmetatable({}, { __mode = "k" })
State.LETTER_SPACING_STATE = setmetatable({}, { __mode = "k" })
State.DASHED_BORDER_STATE = setmetatable({}, { __mode = "k" })

local CONNECTIONS_BY_INSTANCE = setmetatable({}, { __mode = "k" })
local CLEANUP_BOUND = setmetatable({}, { __mode = "k" })

function State.registerConnection(instance, connection)
	if not instance or not connection then
		return
	end

	local list = CONNECTIONS_BY_INSTANCE[instance]
	if not list then
		list = {}
		CONNECTIONS_BY_INSTANCE[instance] = list
	end
	table.insert(list, connection)

	if CLEANUP_BOUND[instance] then
		return
	end
	CLEANUP_BOUND[instance] = true

	local function cleanup()
		local connections = CONNECTIONS_BY_INSTANCE[instance]
		if connections then
			for _, conn in ipairs(connections) do
				conn:Disconnect()
			end
		end
		CONNECTIONS_BY_INSTANCE[instance] = nil
		CLEANUP_BOUND[instance] = nil
	end

	local ok, destroyingSignal = pcall(function()
		return instance.Destroying
	end)
	if ok and destroyingSignal then
		table.insert(list, destroyingSignal:Connect(cleanup))
	else
		table.insert(list, instance.AncestryChanged:Connect(function(_, parent)
			if parent == nil then
				cleanup()
			end
		end))
	end
end

function State.unregisterConnection(instance, connection)
	local list = CONNECTIONS_BY_INSTANCE[instance]
	if not list or not connection then
		return
	end
	for i = #list, 1, -1 do
		if list[i] == connection then
			table.remove(list, i)
			break
		end
	end
end

return State
