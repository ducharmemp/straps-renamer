local H = dofile(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h") .. "/helpers.lua")
local straps = require("straps").setup({})
straps.config.session_dir = vim.fn.tempname()
local state = require("straps.state")
local renamer = require("straps_renamer")
local request = require("straps_renamer.request")
local focus = vim.api.nvim_set_current_buf
local reply
request.provider_for = function() return "anthropic" end
request.send = function(_, _, _, cb) reply = cb end

local function session(title, parent)
  local buf = state.new_session()
  vim.b[buf].straps_parent = parent
  state.append(buf, "user", nil, "Fix the lexer")
  if title then state.set_session_title(vim.api.nvim_buf_get_name(buf), title) end
  focus(buf)
  return buf
end

describe("terminal title", function()
  before_each(function()
    focus(vim.api.nvim_create_buf(true, false))
    vim.o.title, vim.o.titlestring = false, "Editor %t"
    reply = nil
    vim.g.loaded_straps_renamer = nil
    dofile(H.root .. "/plugin/straps_renamer.lua")
  end)

  after_each(function()
    renamer.setup({ terminal_title = false })
    renamer.config.terminal_title = true
  end)

  it("publishes literal saved titles at plugin startup", function()
    session("Fix %{1+1}\027\007\194\155λ")
    renamer.setup({ terminal_title = false })
    renamer.config.terminal_title = true
    vim.g.loaded_straps_renamer = nil
    dofile(H.root .. "/plugin/straps_renamer.lua")
    assert.is_true(vim.o.title)
    assert.equals("Fix %{1+1}   λ", vim.api.nvim_eval_statusline(vim.o.titlestring, {}).str)
  end)

  it("keeps the root across child focus and updates while editing a file", function()
    renamer.setup({ auto = { enabled = false } })
    local root = session("Root")
    renamer.rename(0)
    session("Child", root)
    assert.equals("Root", vim.o.titlestring)
    focus(vim.api.nvim_create_buf(true, false))
    reply("Fix the lexer regression")
    assert.equals("Fix the lexer regression", vim.o.titlestring)
  end)

  it("ignores a late reply until its session regains focus", function()
    local first = session(nil)
    renamer.rename(0)
    session("Second")
    reply("Earlier session title")
    assert.equals("Second", vim.o.titlestring)
    focus(first)
    assert.equals("Earlier session title", vim.o.titlestring)
  end)

  it("restores both options on unload, untitled focus and disable", function()
    local buf = session("First")
    vim.api.nvim_buf_delete(buf, { force = true })
    assert.is_false(vim.o.title)
    assert.equals("Editor %t", vim.o.titlestring)
    session("Second")
    session(nil)
    assert.is_false(vim.o.title)
    assert.equals("Editor %t", vim.o.titlestring)
    session("Third")
    renamer.setup({ terminal_title = false })
    session("Disabled")
    assert.is_false(vim.o.title)
    assert.equals("Editor %t", vim.o.titlestring)
  end)
end)
