return {
	"neovim/nvim-lspconfig",
	event = { "BufReadPre", "BufNewFile" },
	dependencies = {
		"hrsh7th/cmp-nvim-lsp",
		-- { "mason-org/mason.nvim", version = "~1.0.0" },
		"mason-org/mason.nvim",
		-- { "mason-org/mason-lspconfig.nvim", version = "~1.0.0" },
		"mason-org/mason-lspconfig.nvim",
		"WhoIsSethDaniel/mason-tool-installer.nvim",
		{
			"folke/lazydev.nvim",
			ft = "lua", -- only load on lua files
			opts = {
				library = {
					-- Load luvit types when the `vim.uv` word is found
					{ path = "${3rd}/luv/library", words = { "vim%.uv" } },
				},
			},
		},
	},
	config = function()
		local cmp_nvim_lsp = require("cmp_nvim_lsp")

		vim.lsp.config("lua_ls", {
			settings = {
				Lua = {
					diagnostics = {
						globals = { "vim" },
					},
					workspace = {
						checkThirdParty = false,
					},
					telemetry = {
						enable = false,
					},
				},
			},
		})

		vim.lsp.config("ts_ls", {
			settings = {
				typescript = {
					diagnostics = {
						ignoredCodes = {
							80001, -- File is a CommonJS module; it may be converted to an ES module.
						},
					},
				},
				javascript = {
					diagnostics = {
						ignoredCodes = {
							80001, -- File is a CommonJS module; it may be converted to an ES module.
						},
					},
				},
			},
		})

		vim.lsp.config("pyright", {
			settings = {
				pyright = {
					disableOrganizeImports = true,
				},
				python = {
					analysis = {
						ignore = { "*" },
					},
				},
			},
		})

		vim.lsp.config("ruff", {
			on_init = function(client)
				client.server_capabilities.hoverProvider = false
			end,
		})

		-- Standalone .rs files (not in a Cargo project): root at the file's directory and pass its
		-- .rs files as `detachedFiles`, checking them with clippy-driver since cargo can't.
		-- Don't use `{saved_file}` in the check command: workspace-wide re-checks can't fill it
		-- and discard the results.
		local default_rust_analyzer_config = vim.lsp.config.rust_analyzer
		assert(default_rust_analyzer_config, "nvim-lspconfig has no rust_analyzer config")

		local rust_project_markers = { "Cargo.toml", "rust-project.json" }
		local function in_rust_project(path)
			return #vim.fs.find(rust_project_markers, { path = path, upward = true, limit = 1 }) > 0
		end

		vim.lsp.config("rust_analyzer", {
			root_dir = function(bufnr, on_dir)
				local fname = vim.api.nvim_buf_get_name(bufnr)
				if in_rust_project(vim.fs.dirname(fname)) then
					return default_rust_analyzer_config.root_dir(bufnr, on_dir)
				end
				on_dir(vim.fs.dirname(fname))
			end,
			before_init = function(init_params, config)
				if config.root_dir and not in_rust_project(config.root_dir) then
					local settings = config.settings["rust-analyzer"]
					settings.detachedFiles = vim.fn.glob(config.root_dir .. "/*.rs", false, true)
					settings.check = vim.tbl_extend("force", settings.check or {}, {
						invocationStrategy = "once",
						overrideCommand = vim.list_extend({
							"sh",
							"-c",
							'out_dir="$1"; shift; for f in "$@"; do clippy-driver --edition=2015 --error-format=json --emit=metadata --out-dir "$out_dir" "$f"; done',
							"sh",
							vim.fn.stdpath("cache") .. "/rust-analyzer-standalone",
						}, settings.detachedFiles),
					})
				end
				-- copies settings["rust-analyzer"] into initializationOptions
				default_rust_analyzer_config.before_init(init_params, config)
			end,
			settings = {
				["rust-analyzer"] = {
					cargo = {
						allFeatures = true,
						loadOutDirsFromCheck = true,
					},
					check = {
						command = "clippy",
						features = "all",
					},
					procMacro = {
						enable = true,
					},
					inlayHints = {
						-- lifetimeElisionHints = {
						-- 	enable = "always",
						-- 	useParameterNames = true,
						-- },
						-- maxLength = 25,
						-- parameterHintsPrefix = "<- ",
						-- otherHintsPrefix = "=> ",
						typeHints = { enable = false },
						parameterHints = { enable = false },
						chainingHints = { enable = false },
						lifetimeElisionHints = { enable = "never" },
						closureReturnTypeHints = { enable = "never" },
					},
					completion = {
						addCallParentheses = true,
						addCallArgumentSnippets = true,
					},
				},
			},
		})

		vim.lsp.config("clangd", {
			cmd = {
				"clangd",
				"--background-index",
				"--clang-tidy",
				"--header-insertion=iwyu",
				"--completion-style=detailed",
				"--pch-storage=memory",
			},
			init_options = {
				usePlaceholders = true,
				completeUnimported = true,
			},
		})

		vim.lsp.config("roc", {
			cmd = { "roc", "experimental-lsp" },
			filetypes = { "roc" },
			root_markers = { "main.roc", ".git" },
			on_init = function(client)
				client.server_capabilities.inlayHintProvider = nil
			end,
		})
		vim.lsp.enable("roc")

		require("mason").setup()

		-- used to enable autocompletion (assign to every lsp server config)
		local capabilities = cmp_nvim_lsp.default_capabilities()

		require("mason-lspconfig").setup({
			automatic_enable = true,
			automatic_installation = false,
			-- list of servers for mason to install
			ensure_installed = {
				"clangd",
				"bashls",
				"lua_ls",
				"pyright",
				"taplo", -- toml
				"terraformls",
				"ts_ls",
				"ruff", -- python
				"sqlls",
				"rust_analyzer",
			},
			handlers = {
				-- default handler
				function(server_name)
					vim.lsp.config(server_name, {
						capabilities = capabilities,
					})
				end,
			},
		})

		require("mason-tool-installer").setup({
			ensure_installed = {
				"eslint_d", -- js linter
				"prettierd", -- js formatter
				"clang-format", -- c/c++ formatter
				"stylua", -- lua formatter
				-- "sql-formatter",
				"sqlfluff",
			},
		})

		-- Set up LSP keybindings using LspAttach autocommand (modern pattern)
		vim.api.nvim_create_autocmd("LspAttach", {
			group = vim.api.nvim_create_augroup("UserLspConfig", { clear = true }),
			callback = function(event)
				local bufnr = event.buf
				local client = vim.lsp.get_client_by_id(event.data.client_id)

				-- if client then
				-- 	print(string.format("LSP attached: %s to buffer %d", client.name, bufnr))
				-- end

				-- Enable inlay hints for supported servers
				if client and vim.lsp.inlay_hint and client:supports_method("textDocument/inlayHint") then
					vim.lsp.inlay_hint.enable(true, { bufnr = bufnr })
				end

				local opts = { buffer = bufnr, remap = false }

				vim.keymap.set("n", "K", vim.lsp.buf.hover, opts)
				vim.keymap.set(
					"n",
					"<leader>gd",
					vim.lsp.buf.definition,
					{ buffer = bufnr, remap = false, desc = "[G]o to [D]efinition" }
				)
				vim.keymap.set(
					"n",
					"<leader>gi",
					vim.lsp.buf.implementation,
					{ buffer = bufnr, remap = false, desc = "[G]o to [I]mplementation" }
				)
				vim.keymap.set(
					"n",
					"<leader>grr",
					vim.lsp.buf.references,
					{ buffer = bufnr, remap = false, desc = "[G]o to [R]eferences" }
				)
				vim.keymap.set(
					"n",
					"<leader>grn",
					vim.lsp.buf.rename,
					{ buffer = bufnr, remap = false, desc = "[G]o [r]e[n]ame" }
				)
				vim.keymap.set("n", "<leader>ga", vim.lsp.buf.code_action, opts)
				vim.keymap.set("i", "<C-h>", vim.lsp.buf.signature_help, opts)
			end,
		})
	end,
}
