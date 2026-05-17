local HardHtmlTestRunner = require("./HardHtmlTestRunner")

local ok, resultOrErr = pcall(function()
	return HardHtmlTestRunner.Run()
end)

if not ok then
	warn("HardHtmlTestInit: failed to run hard test:", resultOrErr)
end

return HardHtmlTestRunner
