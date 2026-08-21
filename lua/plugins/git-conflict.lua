return {
	"akinsho/git-conflict.nvim",
	version = "*",
	event = { "BufReadPre", "BufNewFile" },
	opts = {
		-- On définit nos propres mappings pour ne pas écraser `ct`/`co` natifs
		default_mappings = false,
		-- Le plugin appelle vim.diagnostic.disable(bufnr) / enable(bufnr), API
		-- supprimée depuis nvim 0.11 → on gère les diagnostics nous-mêmes plus bas.
		disable_diagnostics = false,
	},
	config = function(_, opts)
		require("git-conflict").setup(opts)

		-- Coupe les diagnostics tant qu'un conflit est présent : les marqueurs
		-- <<<<<<< cassent la syntaxe et noient le buffer d'erreurs LSP.
		local group = vim.api.nvim_create_augroup("GitConflictDiagnostics", { clear = true })
		vim.api.nvim_create_autocmd("User", {
			group = group,
			pattern = "GitConflictDetected",
			callback = function(args)
				vim.diagnostic.enable(false, { bufnr = args.buf })
			end,
		})
		vim.api.nvim_create_autocmd("User", {
			group = group,
			pattern = "GitConflictResolved",
			callback = function(args)
				vim.diagnostic.enable(true, { bufnr = args.buf })
			end,
		})

		local keymap = vim.keymap
		-- Choix de résolution inline (sur un conflit)
		keymap.set("n", "<leader>go", "<cmd>GitConflictChooseOurs<cr>", { desc = "Conflict: choose ours" })
		keymap.set("n", "<leader>gt", "<cmd>GitConflictChooseTheirs<cr>", { desc = "Conflict: choose theirs" })
		keymap.set("n", "<leader>gb", "<cmd>GitConflictChooseBoth<cr>", { desc = "Conflict: choose both" })
		keymap.set("n", "<leader>g0", "<cmd>GitConflictChooseNone<cr>", { desc = "Conflict: choose none" })
		keymap.set("n", "<leader>gl", "<cmd>GitConflictListQf<cr>", { desc = "Conflict: list in quickfix" })
		-- Navigation entre conflits
		keymap.set("n", "]x", "<cmd>GitConflictNextConflict<cr>", { desc = "Next git conflict" })
		keymap.set("n", "[x", "<cmd>GitConflictPrevConflict<cr>", { desc = "Prev git conflict" })
	end,
}
