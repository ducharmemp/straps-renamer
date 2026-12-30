-- plugin/straps_renamer.lua: define :StrapsRenameAuto, install the
-- automatic-rename autocmds and, with the default terminal_title = true,
-- install the terminal-title autocmds, which set 'title' and 'titlestring'.
-- The script does not change Straps' :StrapsRename.

if vim.g.loaded_straps_renamer then
  return
end
vim.g.loaded_straps_renamer = true

require("straps_renamer").define_command()
require("straps_renamer").enable_auto()
require("straps_renamer").enable_terminal_title()
