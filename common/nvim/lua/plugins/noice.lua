return {
	"folke/noice.nvim",
	event = "VeryLazy",
	opts = {
		routes = {
			{
				filter = {
					event = "notify",
					find = "gopls: 0: getting file for InlayHint: context canceled",
				},
				opts = {
					skip = true,
				},
			},
			{
				filter = {
					event = "notify",
					find = "No information available",
				},
				opts = {
					skip = true,
				},
			},
			{
				filter = {
					event = "notify",
					find = "no matching language servers",
				},
				opts = {
					skip = true,
				},
			},
			{
				filter = {
					event = "notify",
					find = "Client marksman quit with exit code 1 and signal 0. Check log for errors: /Users/henry/.local/state/nvim/lsp.log",
				},
				opts = {
					skip = true,
				},
			},
		},
	},
	dependencies = {
		"MunifTanjim/nui.nvim",
		{
			"rcarriga/nvim-notify",
			opts = {
				timeout = 500,
			},
		},
	},
}
