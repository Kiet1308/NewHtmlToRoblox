print("--------")
local Players = game:GetService("Players")

local HardHtmlTestRunner = require("./HtmlToRoblox/HardHtmlTestRunner")

local function runHardHtmlTest()
	local player = Players.LocalPlayer
	if not player then
		player = Players.PlayerAdded:Wait()
	end

	return HardHtmlTestRunner.Run(player)
end

local ok, resultOrErr = pcall(runHardHtmlTest)
if not ok then
	warn("Hard HTML test init failed:", resultOrErr)
end

return HardHtmlTestRunner
