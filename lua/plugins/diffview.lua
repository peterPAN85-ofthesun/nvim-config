return {
	"sindrets/diffview.nvim",
	dependencies = { "nvim-lua/plenary.nvim" },
	-- Lazy-load sur les commandes ; les keymaps (init) déclenchent le chargement
	cmd = {
		"DiffviewOpen",
		"DiffviewClose",
		"DiffviewToggleFiles",
		"DiffviewFocusFiles",
		"DiffviewFileHistory",
		"DiffviewRefresh",
	},
	init = function()
		local keymap = vim.keymap
		keymap.set("n", "<leader>gd", "<cmd>DiffviewOpen<cr>", { desc = "Open Diffview (diff / merge conflicts)" })
		keymap.set("n", "<leader>gx", "<cmd>DiffviewClose<cr>", { desc = "Close Diffview" })
		keymap.set("n", "<leader>gh", "<cmd>DiffviewFileHistory %<cr>", { desc = "Diffview file history (current)" })
		keymap.set("n", "<leader>gH", "<cmd>DiffviewFileHistory<cr>", { desc = "Diffview history (repo)" })
	end,
	opts = {
		enhanced_diff_hl = true,
		-- Désactive les keymaps de conflit par défaut (<leader>co/ct/cb/ca, dx…) :
		-- doublons de <leader>gm* (core/merge.lua), ]x / [x remplacés par <leader>gmx / gmX et <leader>ca écrasait Code Action.
		keymaps = (function()
			local off = {}
			for _, lhs in ipairs({ "<leader>co", "<leader>ct", "<leader>cb", "<leader>ca", "dx",
				"<leader>cO", "<leader>cT", "<leader>cB", "<leader>cA", "dX", "]x", "[x" }) do
				table.insert(off, { "n", lhs, false })
			end
			return { view = off, file_panel = off }
		end)(),
		view = {
			-- Résolution de conflits : OURS | THEIRS en haut, fichier fusionné en
			-- bas. (Passer à "diff4_mixed" pour avoir aussi la BASE en haut.)
			merge_tool = {
				layout = "diff3_mixed",
				disable_diagnostics = true,
			},
		},
		hooks = {
			-- Étiquette le rôle de chaque fenêtre (OURS / THEIRS / BASE / RÉSULTAT)
			-- pour affichage dans la winbar par lualine.
			diff_buf_win_enter = function(bufnr, winid, ctx)
				require("core.diffview_role").set(bufnr, winid, ctx)
			end,
		},
	},
	config = function(_, opts)
		require("diffview").setup(opts)
		require("core.diffview_role").setup_highlights()
	end,
}
