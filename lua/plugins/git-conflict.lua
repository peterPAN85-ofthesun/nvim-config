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

		-- Toute la résolution de conflits vit sous <leader>gm (cf. lua/core/merge.lua).
		-- Les mêmes touches marchent dans un buffer normal ET dans le merge-tool Diffview.
		local merge = require("core.merge")
		local keymap = vim.keymap
		-- Conflit sous le curseur
		keymap.set("n", "<leader>gmo", function() merge.choose("ours") end, { desc = "Merge: choose ours" })
		keymap.set("n", "<leader>gmt", function() merge.choose("theirs") end, { desc = "Merge: choose theirs" })
		keymap.set("n", "<leader>gmb", function() merge.choose("base") end, { desc = "Merge: choose base" })
		keymap.set("n", "<leader>gma", function() merge.choose("all") end, { desc = "Merge: choose both (ours + theirs)" })
		keymap.set("n", "<leader>gmn", function() merge.choose("none") end, { desc = "Merge: choose none (delete conflict)" })
		-- Tous les conflits du fichier
		keymap.set("n", "<leader>gmO", function() merge.choose("ours", "file") end, { desc = "Merge: choose ours (whole file)" })
		keymap.set("n", "<leader>gmT", function() merge.choose("theirs", "file") end, { desc = "Merge: choose theirs (whole file)" })
		keymap.set("n", "<leader>gmB", function() merge.choose("base", "file") end, { desc = "Merge: choose base (whole file)" })
		keymap.set("n", "<leader>gmA", function() merge.choose("all", "file") end, { desc = "Merge: choose both (whole file)" })
		keymap.set("n", "<leader>gmN", function() merge.choose("none", "file") end, { desc = "Merge: choose none (whole file)" })
		-- Outils
		keymap.set("n", "<leader>gms", function() merge.split() end, { desc = "Merge: split conflict into smaller ones" })
		keymap.set("n", "<leader>gml", "<cmd>GitConflictListQf<cr>", { desc = "Merge: list conflicts in quickfix" })
		-- Navigation (buffer normal et Diffview)
		keymap.set("n", "<leader>gmx", function() merge.jump(1) end, { desc = "Merge: next conflict" })
		keymap.set("n", "<leader>gmX", function() merge.jump(-1) end, { desc = "Merge: previous conflict" })
	end,
}
