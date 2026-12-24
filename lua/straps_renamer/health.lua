local M = {}

function M.check()
  vim.health.start("straps_renamer")
  local ok, registry = pcall(require, "straps.registry")
  if not ok then
    vim.health.error("Straps is missing from runtimepath")
    return
  end
  local entries = require("straps_renamer.entries")
  local missing = entries.missing(registry)
  if #missing == 0 then
    local names = vim.tbl_map(function(definition) return definition.name end, entries.DEFINITIONS)
    vim.health.ok("registry entries registered: " .. table.concat(names, ", "))
  else
    vim.health.warn("registry entries not registered: " .. table.concat(missing, ", ") .. "; run setup()")
  end
  local status = require("straps_renamer").status()
  vim.health.info("automatic renaming enabled: " .. tostring(status.config.auto.enabled))
  for _, route in ipairs({ "anthropic", "openai", "codex", "llamacpp" }) do
    vim.health.info(route .. "_model: " .. (status.config[route .. "_model"] or "unset; titles are unavailable on this route"))
  end
  vim.health.info("requests in progress: " .. #status.inflight)
  if vim.fn.executable("curl") == 1 then vim.health.ok("curl available")
  else vim.health.error("curl is required for title requests") end
end

return M
