-- Registry entries: the three judgement steps of a rename are late-bound fns
-- so a user can redefine any of them (:StrapsEdit fn.renamer_prompt) without
-- touching this plugin's code. define_default never clobbers a redefinition.

local M = {}

M.DEFINITIONS = {
  {
    name = "fn.renamer_excerpt",
    kind = "fn",
    doc = "Transcript excerpt the naming model reads. (bufnr, { max_bytes, tool_input_bytes }) -> string.",
    source = [[return function(bufnr, opts)
  return require("straps_renamer.excerpt").build(bufnr, opts)
end]],
  },
  {
    name = "fn.renamer_prompt",
    kind = "fn",
    doc = "Prompt for the naming model. (excerpt) -> { system = string, user = string }.",
    source = [[return function(excerpt)
  return require("straps_renamer.title").prompt(excerpt)
end]],
  },
  {
    name = "fn.renamer_clean",
    kind = "fn",
    doc = "Turn the model's raw reply into a one-line title, or nil. (raw, max_chars) -> string|nil.",
    source = [[return function(raw, max_chars)
  return require("straps_renamer.title").clean(raw, max_chars)
end]],
  },
}

function M.register()
  local registry = require("straps.registry")
  local define = registry.define_default or registry.define
  for _, definition in ipairs(M.DEFINITIONS) do
    define(vim.deepcopy(definition))
  end
end

function M.missing(registry)
  local names = {}
  for _, definition in ipairs(M.DEFINITIONS) do
    if not registry.get(definition.name) then
      names[#names + 1] = definition.name
    end
  end
  return names
end

return M
