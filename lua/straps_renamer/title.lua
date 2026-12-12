-- Prompt text sent to the naming model and the cleanup applied to its reply.

local M = {}

M.SYSTEM = table.concat({
  "You name transcripts of a coding agent so that a person can find them later with grep.",
  "Reply with one line only: a title of 4 to 12 words.",
  "Name the concrete subject: file names, function names, commands, error strings, the part of the repository touched.",
  "Keep identifiers exactly as written. Use lowercase for ordinary words.",
  "No quotes, no trailing period, no preamble, no explanation.",
}, " ")

function M.prompt(excerpt)
  return {
    system = M.SYSTEM,
    user = "Transcript excerpt:\n\n" .. excerpt .. "\n\nTitle:",
  }
end

local EMPHASIS = { "***", "**", "__", "*" }
local PREFIX_DELIMITERS = { "**", "__", "*", "_", "" }
local TITLE_WORD = "[Tt][Ii][Tt][Ll][Ee]"

local function strip_line_markers(line)
  line = line:gsub("^#+%s+", "", 1)
  line = line:gsub("^[-*]%s+", "", 1)
  line = line:gsub("^%d%d?[.)]%s+", "", 1)
  return line
end

local function strip_title_prefix(line)
  for _, d in ipairs(PREFIX_DELIMITERS) do
    local e = vim.pesc(d)
    for _, pattern in ipairs({ "^" .. e .. TITLE_WORD .. ":" .. e .. "%s*", "^" .. e .. TITLE_WORD .. e .. ":%s*" }) do
      local rest, n = line:gsub(pattern, "", 1)
      if n > 0 then
        return rest
      end
    end
  end
  return line
end

local function strip_period(line)
  local dots = line:reverse():match("^%.*")
  return vim.trim(line:sub(1, #line - #dots))
end

local function unwrap(line, open, close)
  close = close or open
  if #line <= #open + #close or line:sub(1, #open) ~= open or line:sub(-#close) ~= close then
    return nil
  end
  return line:sub(#open + 1, -#close - 1)
end

local function starts_and_ends_with_words(inner)
  return inner:match("^[%w\128-\255\"'`([]") ~= nil and inner:match("[%w\128-\255\"'`.)%]?!]$") ~= nil
end

local function strip_emphasis(line)
  for _, d in ipairs(EMPHASIS) do
    local inner = unwrap(line, d)
    local blocked = inner and (inner:find(d == "***" and "**" or d, 1, true) or not inner:match("%s"))
    if inner and not blocked and starts_and_ends_with_words(inner) then
      return vim.trim(inner)
    end
  end
  return line
end

local QUOTE_PAIRS = {
  { '"', '"' },
  { "'", "'" },
  { "\u{201C}", "\u{201D}" },
  { "\u{2018}", "\u{2019}" },
}

local APOSTROPHES = { ["'"] = true, ["\u{2019}"] = true }

local function only_quotes(line)
  line = line:gsub("`", "")
  for _, pair in ipairs(QUOTE_PAIRS) do
    line = line:gsub(vim.pesc(pair[1]), ""):gsub(vim.pesc(pair[2]), "")
  end
  return line == ""
end

local function strip_code_span(line)
  local open, close = line:match("^`+"), line:reverse():match("^`+")
  if not open or not close or #open ~= #close then
    return nil
  end
  local inner = line:sub(#open + 1, -#close - 1)
  for run in inner:gmatch("`+") do
    if #run == #open then
      return nil
    end
  end
  return vim.trim(inner)
end

local function strip_quotes(line)
  if only_quotes(line) then
    return ""
  end
  local span = strip_code_span(line)
  if span then
    return span
  end
  for _, pair in ipairs(QUOTE_PAIRS) do
    local open, close = pair[1], pair[2]
    local inner = unwrap(line, open, close)
    if inner then
      local probe = APOSTROPHES[close] and inner:gsub("%a" .. vim.pesc(close) .. "%f[%a]", "") or inner
      if not probe:find(open, 1, true) and not probe:find(close, 1, true) then
        return vim.trim(inner)
      end
    end
  end
  return line
end

local function is_fence(line, marker)
  local m = vim.pesc(marker)
  return line:match("^%s*" .. m) ~= nil and line:match("^%s*" .. m .. ".-" .. m) == nil
end

local function clean_line(line)
  if is_fence(line, "```") or is_fence(line, "~~~") then
    return ""
  end
  line = vim.trim(line)
  line = vim.trim(strip_line_markers(line))
  line = vim.trim(strip_title_prefix(line))
  line = strip_period(line)
  line = strip_emphasis(line)
  line = vim.trim(strip_title_prefix(strip_quotes(line)))
  line = strip_emphasis(line)
  line = strip_period(line)
  line = line:gsub("%s+", " ")
  return vim.trim(line)
end

function M.clean(raw, max_chars)
  if type(raw) ~= "string" then
    return nil
  end
  local limit = max_chars or 80
  if limit <= 0 then
    return nil
  end
  for _, candidate in ipairs(vim.split(raw, "\n", { plain = true })) do
    local line = clean_line(candidate)
    if line ~= "" then
      if vim.fn.strchars(line) > limit then
        line = vim.trim(vim.fn.strcharpart(line, 0, limit))
      end
      return line
    end
  end
  return nil
end

return M
