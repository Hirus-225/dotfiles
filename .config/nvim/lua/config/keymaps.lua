-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- Auto-indentation avec Ctrl+I (mode normal et visuel)
-- Mode normal — indente la ligne courante
vim.keymap.set("n", "<C-i>", "==", { desc = "Indenter la ligne" })

-- Mode visuel — indente la sélection
vim.keymap.set("v", "<C-i>", "=", { desc = "Indenter la sélection" })

-- Indenter tout le fichier sans toucher au jumplist
vim.keymap.set("n", "<C-S-i>", function()
  local cursor = vim.api.nvim_win_get_cursor(0) -- sauvegarde position curseur
  vim.cmd("normal! gg=G") -- indente tout
  vim.api.nvim_win_set_cursor(0, cursor) -- restaure la position
end, { desc = "Indenter tout le fichier" })
