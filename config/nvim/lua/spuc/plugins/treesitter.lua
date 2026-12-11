return {
	{
		"nvim-treesitter/nvim-treesitter",
		lazy = false,
		build = ":TSUpdate",
		config = function()
			require("nvim-treesitter.configs").setup({
				ensure_installed = {
					"go",
					"lua",
					"rust",
					"tsx",
					"javascript",
					"typescript",
					"vimdoc",
					"vim",
					"bash",
					"kotlin",
					"html",
					"markdown",
					"css",
					"toml",
					"yaml",
					"csv",
					"json",
					"python",
					"sql",
				},
				highlight = {
					enable = true,
				},
			})
		end,
	},
}
