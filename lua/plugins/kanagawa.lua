return {
	"rebelot/kanagawa.nvim",
	lazy = false,
	priority = 1000,
	config = function()
		require("kanagawa").setup({
			transparent = true,
			terminal_colors = true,
		})
		vim.cmd("colorscheme kanagawa")
	end,
}
