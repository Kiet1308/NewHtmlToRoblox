local HardHtmlRenderTestSuite = require("./HardHtmlRenderTestSuite")

local ok, reportOrErr = pcall(function()
	return HardHtmlRenderTestSuite.Run()
end)

if not ok then
	warn("HardHtmlRenderTestSuiteInit: failed to run:", reportOrErr)
elseif type(reportOrErr) == "table" then
	if not reportOrErr.cleanupPassed then
		warn("HardHtmlRenderTestSuiteInit: cleanup test failed")
	end
	if #reportOrErr.unsupportedTags > 0 then
		warn("HardHtmlRenderTestSuiteInit: unsupported tags:", table.concat(reportOrErr.unsupportedTags, ", "))
	end
	if #reportOrErr.missingStyleHandlers > 0 then
		warn("HardHtmlRenderTestSuiteInit: missing CSS handlers:", table.concat(reportOrErr.missingStyleHandlers, ", "))
	end
	if #reportOrErr.unresolvedVarIssues > 0 then
		warn("HardHtmlRenderTestSuiteInit: unresolved var issues:", #reportOrErr.unresolvedVarIssues)
	end
	if not reportOrErr.animationCoveragePassed then
		warn("HardHtmlRenderTestSuiteInit: animation coverage failed")
	end
	if #reportOrErr.invisibleButtonText > 0 then
		warn("HardHtmlRenderTestSuiteInit: invisible button text issues:", table.concat(reportOrErr.invisibleButtonText, ", "))
	end
end

return HardHtmlRenderTestSuite
