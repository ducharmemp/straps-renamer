local M = {}

M.config = {
  max_excerpt_bytes = 12000,
  tool_input_bytes = 160,
  max_title_chars = 80,
  timeout_ms = 30000,
  terminal_title = true,
  auto = {
    enabled = true,
    on_start = true,
    every_runs = 3,
    subagents = false,
    keep_manual = true,
    notify = true,
  },
}

local registered = false
local inflight = {}

local GENERATED_BY = "straps_renamer"

local function ensure_entries()
  if registered then
    return
  end
  require("straps_renamer.entries").register()
  registered = true
end

function M.setup(opts)
  assert(opts == nil or type(opts) == "table", "straps_renamer: setup options must be a table")
  local function validate(options, defaults, prefix)
    for key, value in pairs(options) do
      local name = prefix .. tostring(key)
      local optional_model = name == "anthropic_model" or name == "openai_model" or name == "codex_model" or name == "llamacpp_model"
      local optional_limit = name == "anthropic_max_tokens" or name == "openai_max_output_tokens"
      local expected = optional_model and "string" or optional_limit and "number" or type(defaults[key])
      assert(defaults[key] ~= nil or optional_model or optional_limit, "straps_renamer: unknown option " .. name)
      assert(type(value) == expected, "straps_renamer: invalid type for " .. name)
      if type(value) == "table" then
        validate(value, defaults[key], name .. ".")
      elseif type(value) == "number" then
        local minimum = name == "auto.every_runs" and 0 or 1
        assert(value == value and value < math.huge and value >= minimum,
          "straps_renamer: " .. name .. " must be finite and >= " .. minimum)
      elseif type(value) == "string" then
        assert(value:find("%S"), "straps_renamer: " .. name .. " must be nonempty")
      end
    end
  end
  validate(opts or {}, M.config, "")
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
  ensure_entries()
  M.define_command()
  M.enable_auto()
  M.enable_terminal_title()
  return M
end

local function session_path(bufnr)
  if not (bufnr and vim.api.nvim_buf_is_valid(bufnr)) then
    return nil
  end
  local path = vim.api.nvim_buf_get_name(bufnr)
  if vim.bo[bufnr].buftype ~= "" or not path:match("%.straps$") or vim.fn.filereadable(path) == 0 then
    return nil
  end
  return path
end

local function refresh_views()
  pcall(function()
    require("straps.agents").refresh()
  end)
end

--- The session's durable title and whether this plugin wrote it. Reads the
--- companion .meta file straps keeps. The plugin stores generated_by and
--- generated_title beside the title; straps' writers merge fields and keep
--- both, so the title counts as generated only while it equals
--- generated_title.
function M.title_of(path)
  local meta = path .. ".meta"
  if vim.fn.filereadable(meta) == 0 then
    return nil, false
  end
  local ok, decoded = pcall(vim.json.decode, table.concat(vim.fn.readfile(meta), "\n"))
  if not ok or type(decoded) ~= "table" or type(decoded.title) ~= "string" or decoded.title == "" then
    return nil, false
  end
  return decoded.title, decoded.generated_by == GENERATED_BY and decoded.generated_title == decoded.title
end

local primary, previous

local function display_title(title)
  if not title then
    if previous then
      vim.o.titlestring = previous.titlestring
      vim.o.title = previous.title
      previous = nil
    end
    return
  end
  previous = previous or { title = vim.o.title, titlestring = vim.o.titlestring }
  vim.o.titlestring = title:gsub("%c", " "):gsub("\194[\128-\159]", " "):gsub("%%", "%%%%")
  vim.o.title = true
end

local function focus_session()
  local buf = vim.api.nvim_get_current_buf()
  local path = session_path(buf)
  if path and not vim.b[buf].straps_parent then
    primary = buf
    local ok, title = pcall(M.title_of, path)
    display_title(ok and title or nil)
  end
end

function M.enable_terminal_title()
  local group = vim.api.nvim_create_augroup("straps_renamer_terminal_title", { clear = true })
  if not M.config.terminal_title then
    primary = nil
    display_title(nil)
    return
  end
  vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter", "BufFilePost" }, { group = group, callback = focus_session })
  vim.api.nvim_create_autocmd("BufUnload", { group = group, callback = function(ev)
    if primary == ev.buf then
      primary = nil
      display_title(nil)
    end
  end })
  focus_session()
end
local function write_generated_title(path, title)
  local mp = path .. ".meta"
  local meta = {}
  if vim.fn.filereadable(mp) == 1 then
    local ok, decoded = pcall(vim.json.decode, table.concat(vim.fn.readfile(mp), "\n"))
    if ok and type(decoded) == "table" then
      meta = decoded
    end
  end
  meta.title, meta.generated_by, meta.generated_title = title, GENERATED_BY, title
  local tmp = mp .. ".tmp"
  local ok_write, code = pcall(vim.fn.writefile, { vim.json.encode(meta) }, tmp)
  if not ok_write or code ~= 0 then
    os.remove(tmp)
    return false
  end
  if not vim.uv.fs_rename(tmp, mp) then
    os.remove(tmp)
    return false
  end
  return require("straps.state").session_title(path) == title
end

local EMPTY_TRANSCRIPT = "the transcript has no user or assistant text yet"

local function quoted(title)
  if title == nil then
    return "(no title)"
  end
  return '"' .. tostring(title) .. '"'
end

local function notify(msg, level)
  pcall(vim.notify, "straps_renamer: " .. msg, level)
end

local function error_text(err)
  local ok, text = pcall(tostring, err)
  if ok and type(text) == "string" then
    return text
  end
  return "error object without a message"
end

local function once_with_deferred_errors(fn)
  local done = false
  local function call(...)
    if done then
      return
    end
    done = true
    local args = vim.F.pack_len(...)
    local ok, trace = xpcall(function() return fn(vim.F.unpack_len(args)) end, debug.traceback)
    if not ok then
      vim.schedule(function() vim.api.nvim_echo({ { error_text(trace) } }, true, { err = true }) end)
    end
  end
  return call, function() return done end
end

--- Generate and store a title for the session in bufnr. cb(title, err) is
--- optional; the result is also reported through vim.notify. cb runs at most
--- once; an error cb raises is reported once from vim.schedule as an error
--- message (sets v:errmsg) with cb's traceback, so it never propagates into
--- rename or the request callback.
--- Returns false and the reason when the rename was refused or the request
--- failed before rename returned (unknown provider, disabled layer, invalid
--- base_url). Otherwise returns true; a failure that arrives after rename
--- returns (HTTP error, failed token refresh, missing curl) goes only to cb and
--- the notice. opts.quiet (automatic renames) lowers the notices: success to
--- INFO or nothing when opts.quiet == "silent", failures to WARN, an empty
--- transcript to nothing.
function M.rename(bufnr, cb, opts)
  ensure_entries()
  if not bufnr or bufnr == 0 then bufnr = vim.api.nvim_get_current_buf() end
  local cb_called
  cb, cb_called = once_with_deferred_errors(cb or function() end)
  opts = opts or {}
  local failure
  local function fail(msg, level)
    if level ~= "silent" then
      notify(msg, level or vim.log.levels.ERROR)
    end
    failure = msg
    cb(nil, msg)
    return false, msg
  end
  local failure_level = opts.quiet and vim.log.levels.WARN or vim.log.levels.ERROR
  local path = session_path(bufnr)
  if not path then
    return fail("buffer " .. tostring(bufnr) .. " is not a saved session; nothing to rename", vim.log.levels.WARN)
  end
  if inflight[bufnr] then
    return fail("a rename is already in progress for this session", failure_level)
  end
  local registry = require("straps.registry")
  local cfg = M.config
  local excerpt = registry.call("fn.renamer_excerpt", bufnr,
    { max_bytes = cfg.max_excerpt_bytes, tool_input_bytes = cfg.tool_input_bytes })
  if not excerpt or not excerpt:match("%S") then
    return fail(EMPTY_TRANSCRIPT, opts.quiet and "silent" or vim.log.levels.ERROR)
  end
  local prompt = registry.call("fn.renamer_prompt", excerpt)
  local request = require("straps_renamer.request")
  local ok_provider, provider, provider_err = pcall(request.provider_for, bufnr)
  if not ok_provider then return fail(error_text(provider), failure_level) end
  if provider_err then return fail(provider_err, failure_level) end
  local title_at_send = M.title_of(path)
  inflight[bufnr] = true
  if not opts.quiet then
    notify("asking " .. provider .. " for a title…", vim.log.levels.INFO)
  end
  local function complete(raw, err)
    if not raw then
      return fail(provider .. ": " .. error_text(err), failure_level)
    end
    local title = registry.call("fn.renamer_clean", raw, cfg.max_title_chars)
    if type(title) ~= "string" or title == "" then
      return fail(provider .. " returned no usable title: " .. quoted(raw), failure_level)
    end
    if M.title_of(path) ~= title_at_send then
      return fail("the title changed while the model was replying; keeping " .. quoted(M.title_of(path)),
        failure_level)
    end
    if not write_generated_title(path, title) then
      return fail("could not write the session title for " .. path, failure_level)
    end
    if primary == bufnr and session_path(bufnr) == path then
      pcall(display_title, title)
    end
    refresh_views()
    if opts.quiet ~= "silent" then
      notify("session titled " .. title, vim.log.levels.INFO)
    end
    cb(title)
  end
  local ok_send, send_err = pcall(request.send, provider, cfg, prompt, function(raw, err)
    inflight[bufnr] = nil
    local ok, raised = pcall(complete, raw, err)
    if not ok then
      fail("could not finish the rename: " .. error_text(raised), failure_level)
    end
  end, bufnr)
  if cb_called() and failure then
    inflight[bufnr] = nil
    return false, failure
  end
  if not ok_send then
    inflight[bufnr] = nil
    return fail("could not start the request: " .. error_text(send_err), failure_level)
  end
  return true
end

--- Whether an automatic rename should run for bufnr right now. Returns
--- true, or false and the reason it was skipped.
function M.auto_wanted(bufnr)
  local auto = M.config.auto or {}
  if not auto.enabled then
    return false, "disabled"
  end
  if not session_path(bufnr) then
    return false, "not a saved session"
  end
  if not auto.subagents and vim.b[bufnr].straps_parent ~= nil then
    return false, "subagent"
  end
  if auto.keep_manual then
    local current, generated = M.title_of(session_path(bufnr))
    if current ~= nil and not generated then
      return false, "title was set by hand"
    end
  end
  return true
end

local function auto_rename(bufnr, why)
  local ok, reason = M.auto_wanted(bufnr)
  if not ok then
    return false, reason, false
  end
  local sent, err = M.rename(bufnr, nil, { quiet = M.config.auto.notify and true or "silent" })
  if not sent then
    return false, "rename refused: " .. tostring(err), err ~= EMPTY_TRANSCRIPT
  end
  return true, why, true
end

local function on_run_start(bufnr)
  if vim.b[bufnr].straps_renamer_started or not M.config.auto.on_start then
    return false, "not the first run"
  end
  local ok, why, attempted = auto_rename(bufnr, "first run started")
  if attempted then
    vim.b[bufnr].straps_renamer_started = true
  end
  return ok, why
end

local function on_run_end(bufnr, reason)
  local runs = (tonumber(vim.b[bufnr].straps_renamer_runs) or 0) + 1
  vim.b[bufnr].straps_renamer_runs = runs
  if reason == "blank" or reason == "error" then
    return false, "run ended with " .. reason
  end
  local every = math.floor(tonumber(M.config.auto.every_runs) or 0)
  if every ~= every or every <= 0 or runs % every ~= 0 then
    return false, ("run %d is not a multiple of every_runs=%s"):format(runs, tostring(every))
  end
  return auto_rename(bufnr, ("run %d ended"):format(runs))
end

local function guarded(handler)
  return function(args)
    local bufnr = type(args.data) == "table" and args.data.bufnr
    if not bufnr then
      return
    end
    local ok, err = pcall(handler, bufnr, args.data.reason)
    if not ok then
      notify("automatic rename failed: " .. error_text(err), vim.log.levels.WARN)
    end
  end
end

--- Install the StrapsRunStart / StrapsRunEnd autocmds that drive automatic
--- renames. Idempotent; config.auto is read at event time, so a later
--- setup() changes behaviour without reinstalling.
function M.enable_auto()
  local group = vim.api.nvim_create_augroup("straps_renamer_auto", { clear = true })
  vim.api.nvim_create_autocmd("User", { group = group, pattern = "StrapsRunStart", callback = guarded(on_run_start) })
  vim.api.nvim_create_autocmd("User", { group = group, pattern = "StrapsRunEnd", callback = guarded(on_run_end) })
end

M._on_run_start = on_run_start
M._on_run_end = on_run_end

function M.define_command()
  vim.api.nvim_create_user_command("StrapsRenameAuto", function()
    local target = require("straps.ui").resolve_session(vim.api.nvim_get_current_buf())
    if not target then
      notify("run :StrapsRenameAuto on a session buffer", vim.log.levels.ERROR)
      return
    end
    M.rename(target)
  end, {
    nargs = 0,
    desc = "straps_renamer: ask the configured model to title this session",
  })
end

function M.status()
  return { entries = registered, inflight = vim.tbl_keys(inflight), config = M.config }
end

return M
