return {
	"numToStr/Comment.nvim",
	dependencies = {
		"JoosepAlviste/nvim-ts-context-commentstring",
	},
	config = function()
		local pre_hook = require("ts_context_commentstring.integrations.comment_nvim").create_pre_hook()

		local function safe_pre_hook(ctx)
			local ok, commentstring = pcall(pre_hook, ctx)
			if ok and commentstring then
				return commentstring
			end
			-- Comment.ft.calculate crashes (optionally wrapped as `[Comment.nvim] nil`)
			-- when no treesitter parser is installed, so never fall through to it.
			return vim.bo.commentstring
		end

		require("Comment").setup({
			pre_hook = safe_pre_hook,
		})
	end,
}
