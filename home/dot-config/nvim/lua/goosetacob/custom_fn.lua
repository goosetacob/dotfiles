local conf = require("telescope.config").values
local finders = require("telescope.finders")
local make_entry = require("telescope.make_entry")
local pickers = require("telescope.pickers")
local sorters = require("telescope.sorters")

local M = {}

M.multi_rg = function(opts)
	opts = opts or {}
	opts.cwd = opts.cwd and vim.fn.expand(opts.cwd) or vim.loop.cwd()
	opts.pattern = opts.pattern or "%s"

	local default_rg_args = {
		"rg",
		"--color=never",
		"--no-heading",
		"--with-filename",
		"--line-number",
		"--column",
		"--smart-case",
	}

	local live_grepper = finders.new_job(function(prompt)
		if not prompt or prompt == "" then
			return nil
		end

		local space_idx = prompt:find(" ")
		local query, path_filter
		if space_idx then
			query = prompt:sub(1, space_idx - 1)
			path_filter = vim.trim(prompt:sub(space_idx + 1))
		else
			query = prompt
		end

		local args = vim.list_extend({}, default_rg_args)
		table.insert(args, "-e")
		table.insert(args, query)

		if path_filter and path_filter ~= "" then
			table.insert(args, "-g")
			table.insert(args, path_filter)
		end

		return args
	end, opts.entry_maker or make_entry.gen_from_vimgrep(opts), nil, opts.cwd)

	pickers
		.new(opts, {
			prompt_title = "Live Rg",
			debounce = 100,
			finder = live_grepper,
			previewer = conf.grep_previewer(opts),
			sorter = sorters.highlighter_only(opts),
		})
		:find()
end

return M
