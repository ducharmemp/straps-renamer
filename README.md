# straps-renamer

A model titles your sessions, so the resume picker and agent dashboard show what each one is about. An extension for [Straps](https://github.com/ducharmemp/straps).

```
:StrapsRenameAuto
straps_renamer: asking anthropic for a title…
```

straps-renamer asks the session's provider for 4 to 12 words naming the concrete subject (file names, function names, commands, error strings). Choose a title model with `anthropic_model`, `openai_model`, `codex_model` or `llamacpp_model`. Codex and llama.cpp inherit the session model by default. See `:help straps-renamer-provider` for each provider's defaults.

The title goes where Straps' `:StrapsRename {title}` puts it, so the resume picker (`:StrapsResume!`), the agent dashboard (`:StrapsAgents`) and `:StrapsResume<Tab>` show it. Automatic renames leave a title you typed in place; `:StrapsRenameAuto` replaces it.

**straps-renamer sends an excerpt of the session transcript (user and assistant text, tool names and tool inputs) to the session's provider on each `:StrapsRenameAuto` and each automatic rename. Usage charges may apply; see your provider's pricing.** Standalone, automatic renames are on by default; straps-suite turns them off. Set `auto.enabled = false` to stop them. Each request passes your provider key to curl as a command-line argument, which other local users can read while it runs. See `:help straps-renamer-data`.

## Terminal title

**The terminal title follows the last top-level session you focused.** Open a saved session and run `:StrapsRenameAuto`. Compare the terminal title with the title in `:StrapsResume!`. Editing files or visiting a subagent keeps the same title.

Neovim publishes the title through `title` and `titlestring`. Leave Ghostty’s `title` unset to accept changes. Zellij controls how it displays pane titles. The plugin leaves Zellij tab names alone.

Set `terminal_title = false` in `setup()` to opt out. With `auto.enabled = false`, the plugin still displays saved titles without requesting new ones.

## Requirements

Neovim 0.11 or newer, Straps with a provider login or API key, and curl.

## Install

Included in [straps-suite](https://github.com/ducharmemp/straps-suite) as `extensions.renamer`.

Try it: `nix run github:ducharmemp/straps-renamer#trynix`. `trynix` is a flake package that starts Neovim with Straps and this extension configured. Inside it, run `:StrapsLogin` to enter an Anthropic API key, then `:Straps` to open a session.

## Quick start

Open a saved session that has at least one exchange and run `:StrapsRenameAuto`. Neovim reports `straps_renamer: asking <provider> for a title…`; when the reply arrives, `:StrapsResume!` lists the session under its new title.

Standalone, straps-renamer also titles each session when its first run starts and after every third run. A run is the agent's work on one message you send, up to its final reply.

## Standalone install

The plugin file defines the command and the automatic-rename autocmds when Neovim starts, so call `setup()` only to change options.

lazy.nvim:

```lua
{
  'ducharmemp/straps-renamer',
  lazy = false,
  dependencies = { 'ducharmemp/straps' },
  main = 'straps_renamer',
  opts = {},
}
```

Keep your Straps spec with its `setup()` call; lazy.nvim runs it before this extension's setup.

vim.pack (requires Neovim 0.12):

```lua
vim.pack.add({
  'https://github.com/ducharmemp/straps',
  'https://github.com/ducharmemp/straps-renamer',
})
require('straps').setup()
require('straps_renamer').setup()
```

Nixvim flake inputs:

```nix
{
  inputs.straps.url = "github:ducharmemp/straps";
  inputs.straps-renamer.url = "github:ducharmemp/straps-renamer";
}
```

Nixvim configuration:

```nix
{
  imports = [
    inputs.straps.nixvimModules.default
    inputs.straps-renamer.nixvimModules.default
  ];
  plugins.straps.enable = true;
  plugins.straps-renamer.enable = true;
  plugins.straps-renamer.settings = { max_title_chars = 60; };
}
```

## Configuration

Pass options to `setup()` or to the Nixvim `settings` attribute:

| Option | Default | Meaning |
| --- | --- | --- |
| `auto.enabled` | `true` | Automatic renames on or off. |
| `auto.every_runs` | `3` | Rename after every Nth run ends; `0` disables. |
| `max_title_chars` | `80` | Title length cap, in characters. |

See `:help straps-renamer` for every option, the models each provider uses and the registry entries that hold the prompt and title cleanup.

## Documentation

`:help straps-renamer` covers the commands, automatic renames, options and the model each provider uses. `:checkhealth straps_renamer` checks registration and curl without a provider request.

## Development

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT. See [LICENSE](LICENSE).
