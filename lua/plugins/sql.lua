-- use ssh -N -L 3306:localhost:3306 acore 
-- and background with ctrl + z if using sshfs
return {
  'kristijanhusak/vim-dadbod-ui',
  dependencies = {
    { 'tpope/vim-dadbod', lazy = true },
    { 'kristijanhusak/vim-dadbod-completion', ft = { 'sql', 'mysql', 'plsql' }, lazy = true }, -- Optional
  },
  cmd = {
    'DBUI',
    'DBUIToggle',
    'DBUIAddConnection',
    'DBUIFindBuffer',
  },
  init = function()
    -- Your DBUI configuration
    vim.g.db_ui_use_nerd_fonts = 1
    vim.g.dbs = {
        { name = 'World',      url = 'mysql://acore:acore@127.0.0.1:3306/acore_world' },
        { name = 'Characters', url = 'mysql://acore:acore@127.0.0.1:3306/acore_characters' },
        { name = 'Auth',       url = 'mysql://acore:acore@127.0.0.1:3306/acore_auth' },
        { name = 'LyrixDB',    url = 'sqlite:~/.local/share/lyrix/lyrics.db' },
    }
  end,
}

