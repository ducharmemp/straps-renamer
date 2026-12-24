package.path = './lua/?.lua;./lua/?/init.lua;' .. package.path
local plugin = require('straps_renamer')

it('validates setup before registration or config changes', function()
  local before = vim.deepcopy(plugin.config)
  for _, opts in ipairs({ false, { typo = true }, { timeout_ms = 0 }, { auto = { enabled = 1 } }, { codex_model = '' } }) do
    assert.is_false(pcall(plugin.setup, opts))
    assert.same(before, plugin.config)
  end
end)

local function health_reports(registered)
  local saved, health = package.loaded['straps.registry'], vim.health
  local reports = {}
  vim.health = setmetatable({}, { __index = function(_, key) return function(msg) reports[#reports + 1] = key .. ':' .. msg end end })
  package.loaded['straps.registry'] = { get = function(name) return registered[name] and {} or nil end }
  local ok, err = pcall(require('straps_renamer.health').check)
  package.loaded['straps.registry'], vim.health = saved, health
  assert(ok, err)
  return reports
end

it('reports all three registry entries without requesting a title', function()
  local reports = health_reports({
    ['fn.renamer_excerpt'] = true, ['fn.renamer_prompt'] = true, ['fn.renamer_clean'] = true,
  })
  local expected = 'ok:registry entries registered: fn.renamer_excerpt, fn.renamer_prompt, fn.renamer_clean'
  assert.is_true(vim.tbl_contains(reports, expected), vim.inspect(reports))
  assert.same({}, plugin.status().inflight)
end)

it('lists the title model of each route', function()
  plugin.config.openai_model = 'titles'
  local reports = health_reports({})
  plugin.config.openai_model = nil
  assert.is_true(vim.tbl_contains(reports, 'info:openai_model: titles'), vim.inspect(reports))
  assert.is_true(vim.tbl_contains(reports, 'info:codex_model: unset; titles are unavailable on this route'), vim.inspect(reports))
end)

it('names each registry entry that is missing', function()
  local reports = health_reports({ ['fn.renamer_excerpt'] = true })
  local expected = 'warn:registry entries not registered: fn.renamer_prompt, fn.renamer_clean; run setup()'
  assert.is_true(vim.tbl_contains(reports, expected), vim.inspect(reports))
end)
