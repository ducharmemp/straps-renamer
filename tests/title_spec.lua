-- Title prompt and reply cleanup.
-- Run: busted tests/title_spec.lua

dofile(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h") .. "/helpers.lua")

local title = require("straps_renamer.title")

describe("title.prompt", function()
  it("embeds the excerpt in the user turn and keeps the system text", function()
    local p = title.prompt("user: fix lexer.lua")
    assert.equals(title.SYSTEM, p.system)
    assert.is_not_nil(p.user:find("user: fix lexer.lua", 1, true))
    assert.is_not_nil(p.system:find("grep", 1, true))
  end)
end)

describe("title.clean", function()
  it("returns the first non-blank line, trimmed", function()
    assert.equals("fix lexer.lua tokenizer", title.clean("\n  fix lexer.lua tokenizer  \nsecond line"))
  end)

  it("strips a Title: prefix, surrounding quotes and a trailing period", function()
    assert.equals("rename parse_expr in parser.lua",
      title.clean('Title: "rename parse_expr in parser.lua."'))
    assert.equals("rename parse_expr", title.clean("`rename parse_expr`"))
    assert.equals("rename parse_expr", title.clean('"rename parse_expr".'))
    assert.equals("ends with v1.2", title.clean("ends with v1.2.."))
  end)

  it("collapses internal whitespace", function()
    assert.equals("a b c", title.clean("a   b\t c"))
  end)

  it("caps the length in characters, not bytes", function()
    local long = ("é"):rep(100)
    local out = title.clean(long, 10)
    assert.equals(10, vim.fn.strchars(out))
    assert.equals(("é"):rep(10), out)
  end)

  it("returns nil for empty, blank or non-string input, or a zero limit", function()
    assert.is_nil(title.clean(""))
    assert.is_nil(title.clean("   \n  "))
    assert.is_nil(title.clean('""'))
    assert.is_nil(title.clean(nil))
    assert.is_nil(title.clean(42))
    assert.is_nil(title.clean("fine title", 0))
  end)

  local function cases(list)
    for _, case in ipairs(list) do
      assert.are.same({ input = case[1], output = case[2] }, { input = case[1], output = title.clean(case[1]) })
    end
  end

  it("strips markdown heading, bullet and numbered-list markers", function()
    cases({
      { "# fix lexer.lua scan", "fix lexer.lua scan" },
      { "- fix it", "fix it" },
      { "1. fix it", "fix it" },
      { "2) fix it", "fix it" },
    })
  end)

  it("strips a Title: prefix in any letter case, bare, inside emphasis or inside quotes", function()
    cases({
      { "TITLE: x", "x" },
      { "**Title:** fix lexer.lua scan", "fix lexer.lua scan" },
      { "**Title**: fix it", "fix it" },
      { "*Title:* fix it", "fix it" },
      { "__Title:__ fix it", "fix it" },
      { "_Title:_ fix it", "fix it" },
      { "**Title: fix lexer.lua scan**", "fix lexer.lua scan" },
      { "*Title: fix lexer.lua scan*", "fix lexer.lua scan" },
      { '"Title: fix it"', "fix it" },
    })
  end)

  it("strips emphasis that wraps the whole line, before and after a trailing period", function()
    cases({
      { "Title: **fix lexer.lua scan**", "fix lexer.lua scan" },
      { "*fix the parser*", "fix the parser" },
      { "**fix it**.", "fix it" },
      { "**fix it.**", "fix it" },
      { "Title: **fix the parser**.", "fix the parser" },
      { "**fix * it**", "fix * it" },
      { "**fix it**..", "fix it" },
      { "***fix it***", "fix it" },
      { "***a** b***", "***a** b***" },
      { "fix it...", "fix it" },
      { "**fix parser (lexer.lua)**", "fix parser (lexer.lua)" },
      { "**fix café**", "fix café" },
      { "**why does scan fail?**", "why does scan fail?" },
    })
  end)

  it("keeps emphasis markers that belong to separate words or to globs", function()
    cases({
      { "**a** and **b**", "**a** and **b**" },
      { "*a* and *b*", "*a* and *b*" },
      { "*.lua files skipped by scan of lua/*", "*.lua files skipped by scan of lua/*" },
      { "**/*.lua glob excludes tests/**", "**/*.lua glob excludes tests/**" },
    })
  end)

  it("strips quotes nested with emphasis in either order", function()
    cases({
      { '**"fix the parser"**', "fix the parser" },
      { '"**fix it**"', "fix it" },
    })
  end)

  it("strips quotes and backticks only as a pair around the whole line", function()
    cases({
      { "`lexer.lua` scan fix", "`lexer.lua` scan fix" },
      { "`a` and `b`", "`a` and `b`" },
      { "fix `x`", "fix `x`" },
      { '"quoted" word', '"quoted" word' },
      { "'a' and 'b'", "'a' and 'b'" },
      { "\"'fix it'\"", "'fix it'" },
      { "''fix it''", "''fix it''" },
    })
  end)

  it("strips curly quotes as a pair around the whole line", function()
    cases({
      { "\u{201C}fix lexer.lua scan\u{201D}", "fix lexer.lua scan" },
      { "\u{2018}fix the parser\u{2019}", "fix the parser" },
      { "\u{2018}don\u{2019}t stop\u{2019}", "don\u{2019}t stop" },
      { "Title: \u{201C}fix it.\u{201D}", "fix it" },
      { "**\u{201C}fix the parser\u{201D}**", "fix the parser" },
      { "\u{201C}quoted\u{201D} word", "\u{201C}quoted\u{201D} word" },
      { "\u{201C}fix\u{201D} the scan\u{201D}", "\u{201C}fix\u{201D} the scan\u{201D}" },
      { "\u{201C}a\u{201D} and \u{201C}b\u{201D}", "\u{201C}a\u{201D} and \u{201C}b\u{201D}" },
    })
    assert.is_nil(title.clean("\u{201D}"))
    assert.is_nil(title.clean("\u{201C}\u{201D}"))
  end)

  it("uses the next line when a line cleans to nothing", function()
    cases({
      { "**Title:**\nfix lexer.lua scan", "fix lexer.lua scan" },
      { "Title:\n\nfix lexer.lua scan", "fix lexer.lua scan" },
      { '""\nfix it', "fix it" },
      { "```\nfix lexer.lua scan\n```", "fix lexer.lua scan" },
      { "```text\nfix it\n```", "fix it" },
      { "~~~\nfix it\n~~~", "fix it" },
      { "  ```lua\nfix it\n  ```", "fix it" },
      { "```fix lexer.lua scan```", "fix lexer.lua scan" },
      { "```lexer.lua``` scan fix", "```lexer.lua``` scan fix" },
      { "fix it\nsecond title", "fix it" },
    })
    assert.is_nil(title.clean("**Title:**\n\n```\n```"))
  end)

  it("strips a code span of any backtick run length around the whole line", function()
    cases({
      { "``x``", "x" },
      { "```` fix it ````", "fix it" },
      { "``fix `x` scan``", "fix `x` scan" },
      { "`fix ``x`` scan`", "fix ``x`` scan" },
      { "``a`` and ``b``", "``a`` and ``b``" },
      { "``fix it`", "``fix it`" },
      { "`fix it``", "`fix it``" },
    })
    assert.is_nil(title.clean("` `"))
  end)

  it("cleans a long run of backticks or periods within 250 ms", function()
    for _, line in ipairs({ string.rep("`", 2000) .. "x", string.rep(".", 20000) .. "x" }) do
      local start = vim.uv.hrtime()
      assert.equals(line, title.clean(line, #line))
      assert.is_true(vim.uv.hrtime() - start < 250e6)
    end
  end)

  it("leaves years, apostrophes inside words, bare underscores and dunder names alone", function()
    cases({
      { "2024. review", "2024. review" },
      { "123. fix", "123. fix" },
      { "'don't stop'", "don't stop" },
      { "'rock'n'roll title'", "rock'n'roll title" },
      { "_G and vim_", "_G and vim_" },
      { '"fix it."', "fix it" },
      { "'single quoted'", "single quoted" },
      { "__init__", "__init__" },
    })
    assert.is_nil(title.clean('"'))
    assert.is_nil(title.clean("`"))
  end)
end)
