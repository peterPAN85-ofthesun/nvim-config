return {
  "ThePrimeagen/harpoon",
  branch = "harpoon2",
  dependencies = { "nvim-lua/plenary.nvim" },
  config = function()
    local harpoon = require("harpoon")

    harpoon:setup()

    local keymap = vim.keymap.set

    -- Ajouter le fichier courant à la liste harpoon
    keymap("n", "<leader>ha", function() harpoon:list():add() end, { desc = "Harpoon: ajouter le fichier courant" })

    -- Ouvrir/fermer le menu rapide harpoon
    keymap("n", "<leader>he", function() harpoon.ui:toggle_quick_menu(harpoon:list()) end, { desc = "Harpoon: afficher le menu rapide" })

    -- Navigation directe vers les fichiers 1 à 4
    keymap("n", "<leader>h1", function() harpoon:list():select(1) end, { desc = "Harpoon: aller au fichier 1" })
    keymap("n", "<leader>h2", function() harpoon:list():select(2) end, { desc = "Harpoon: aller au fichier 2" })
    keymap("n", "<leader>h3", function() harpoon:list():select(3) end, { desc = "Harpoon: aller au fichier 3" })
    keymap("n", "<leader>h4", function() harpoon:list():select(4) end, { desc = "Harpoon: aller au fichier 4" })

    -- Naviguer entre les marques (hP en majuscule pour éviter le conflit avec <leader>hp de gitsigns)
    keymap("n", "<leader>hP", function() harpoon:list():prev() end, { desc = "Harpoon: marque précédente" })
    keymap("n", "<leader>hn", function() harpoon:list():next() end, { desc = "Harpoon: marque suivante" })
  end,
}
