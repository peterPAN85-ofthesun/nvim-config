-- aerial.nvim : panneau latéral listant les symboles du fichier (fonctions,
-- classes, méthodes…). Les symboles viennent du LSP quand il est attaché, de
-- treesitter sinon.
--
-- `autojump = true` : en se déplaçant dans la liste, le curseur suit dans le
-- fichier — on navigue donc dans le code *en même temps* qu'on parcourt la
-- liste des déclarations, sans valider quoi que ce soit.
return {
	"stevearc/aerial.nvim",
	dependencies = {
		"nvim-treesitter/nvim-treesitter",
		"nvim-tree/nvim-web-devicons",
	},
	cmd = { "AerialToggle", "AerialOpen", "AerialNext", "AerialPrev", "AerialNavToggle" },
	opts = {
		-- LSP en premier (symboles exacts), treesitter en secours
		backends = { "lsp", "treesitter", "markdown", "man" },

		layout = {
			default_direction = "right", -- à droite : nvim-tree occupe déjà la gauche
			placement = "edge",          -- collé au bord de l'écran, pas à la fenêtre courante
			min_width = 30,
			max_width = { 45, 0.25 },
			win_opts = { number = false, relativenumber = false, signcolumn = "no" },
		},

		attach_mode = "window",   -- le panneau suit la fenêtre active
		close_on_select = false,  -- on garde le panneau ouvert après un saut
		autojump = true,          -- le curseur suit dans le fichier pendant la navigation
		highlight_on_hover = true,
		highlight_closest = true,
		show_guides = true,       -- arborescence (├─) pour les symboles imbriqués
		manage_folds = false,     -- le pliage reste géré par core.folding

		-- Seuls les symboles « structurants » : on évite le bruit des variables
		filter_kind = {
			"Class",
			"Constructor",
			"Enum",
			"Function",
			"Interface",
			"Method",
			"Module",
			"Struct",
		},

		guides = {
			mid_item = "├─ ",
			last_item = "└─ ",
			nested_top = "│  ",
			whitespace = "   ",
		},
	},
	init = function()
		-- Raccourcis définis au démarrage (et non via `keys`) pour rester détectables
		-- par le script de mise à jour de binding_list.csv ; le plugin reste chargé
		-- paresseusement par les commandes Aerial* déclarées ci-dessus.
		vim.keymap.set("n", "<leader>o", "<cmd>AerialToggle<cr>", { desc = "Ouvrir/fermer la liste des fonctions (aerial)" })
		vim.keymap.set("n", "<leader>O", "<cmd>AerialNavToggle<cr>", { desc = "Liste des fonctions en fenêtre flottante (aerial)" })
		vim.keymap.set("n", "[f", "<cmd>AerialPrev<cr>", { desc = "Aller à la fonction précédente (aerial)" })
		vim.keymap.set("n", "]f", "<cmd>AerialNext<cr>", { desc = "Aller à la fonction suivante (aerial)" })
	end,
}
