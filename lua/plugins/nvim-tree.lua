return {
  "nvim-tree/nvim-tree.lua",
  version = "*",
  lazy = false,
  dependencies = {
    "nvim-tree/nvim-web-devicons",
    "s1n7ax/nvim-window-picker",
  },
  config = function()
    local api = require("nvim-tree.api")

    -- cd : change le dossier courant de Neovim (root) vers le dossier sous le curseur
    -- (sync_root_with_cwd = true fait ensuite suivre le root de l'arbre automatiquement)
    local function on_attach(bufnr)
      api.config.mappings.default_on_attach(bufnr)
      vim.keymap.set("n", "cd", function() local n = api.tree.get_node_under_cursor(); if n then vim.cmd.cd(n.type == "directory" and n.absolute_path or vim.fn.fnamemodify(n.absolute_path, ":h")) end end, { desc = "Changer le dossier courant Neovim vers le dossier sous le curseur (nvim-tree)", buffer = bufnr, nowait = true })
    end

    require("nvim-tree").setup({
      hijack_directories = {
        enable = false, -- Désactive l'ouverture automatique pour les dossiers
      },
      sync_root_with_cwd = true,
      on_attach = on_attach,
      view = {
        float = {
          -- enable = false par defaut (panel lateral) ; <leader>E bascule ce flag
          -- directement (sans rappeler setup(), qui purge/ferme tout a chaque appel)
          -- juste le temps d'ouvrir la fenetre flottante.
          enable = false,
          open_win_config = function()
            return {
              relative = "editor",
              border = "rounded",
              width = math.floor(vim.o.columns * 0.6),
              height = math.floor(vim.o.lines * 0.7),
              row = math.floor(vim.o.lines * 0.12),
              col = math.floor(vim.o.columns * 0.2),
            }
          end,
        },
      },
      actions = {
        open_file = {
          window_picker = {
            enable = true,
            picker = function()
              local ok, picker = pcall(require, "window-picker")
              if not ok then
                return -1
              end

              -- Fenetres reellement selectionnables : non flottantes, hors
              -- explorateurs et buffers speciaux (memes regles que les
              -- filter_rules de window-picker).
              local excluded_ft = { NvimTree = true, ["neo-tree"] = true, notify = true }
              local excluded_bt = { terminal = true, quickfix = true }
              local candidates = vim.tbl_filter(function(win)
                if vim.api.nvim_win_get_config(win).relative ~= "" then
                  return false
                end
                local buf = vim.api.nvim_win_get_buf(win)
                return not excluded_ft[vim.bo[buf].filetype] and not excluded_bt[vim.bo[buf].buftype]
              end, vim.api.nvim_tabpage_list_wins(0))

              -- Aucune candidate (nvim-tree seul dans l onglet) : -1 laisse
              -- nvim-tree creer lui-meme une fenetre, au lieu du warning
              -- "No windows left to pick after filtering" (qui renvoie nil,
              -- interprete comme une annulation par nvim-tree).
              if #candidates == 0 then
                return -1
              end

              return picker.pick_window()
            end,
          },
        },
      },
    })

    -- On utilise <leader>e pour ouvrir/fermer l'explorateur en panel lateral
    vim.keymap.set("n", "<leader>e", "<cmd>NvimTreeFindFileToggle<CR>", { desc = "Ouverture/fermeture de l explorateur de fichiers (panel lateral)" })

    -- <leader>E : ouvre l'explorateur dans une fenetre flottante centree
    -- (mutation directe de la config live, PAS de rappel a setup() qui fermerait la fenetre)
    vim.keymap.set("n", "<leader>E", function() local tree_config = require("nvim-tree.config"); tree_config.g.view.float.enable = true; api.tree.open(); tree_config.g.view.float.enable = false end, { desc = "Ouvrir l explorateur de fichiers dans une fenetre flottante" })
  end,
}

