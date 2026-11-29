return {
	"stevearc/conform.nvim",
	event = { "BufReadPre", "BufNewFile" },
	config = function()
		require("conform").formatters.bun_fmt = function(_)
			return {
				command = require("conform.util").find_executable({
					"bun",
				}, "fmt"),
			}
		end

		local js_formatters = {}

		if require("utils.linter").has_linter("prettier") and not require("utils.linter").has_linter("biome") then
			table.insert(js_formatters, "prettierd")
		elseif require("utils.linter").has_linter("biome") then
			table.insert(js_formatters, "biome")
		else
			table.insert(js_formatters, "bun_fmt")
		end

		local options = {
			formatters_by_ft = {
				swift = { "swiftformat" },
				python = { "ruff_format" },
				lua = { "stylua" },
				javascript = js_formatters,
				typescript = js_formatters,
				typescriptreact = js_formatters,
				javascriptreact = js_formatters,
				css = js_formatters,
				html = js_formatters,
				json = js_formatters,
				yaml = js_formatters,
				-- ruby = { "rubocop" },
				-- eruby = { "rubocop" },
				markdown = { "bun_fmt" },
				vue = { "bun_fmt" },
				sql = { "sqruff" },
			},
			format_on_save = {
				lsp_fallback = true,
				async = false,
				timeout_ms = 15000 * 4,
			},
		}

		require("conform").setup(options)
	end,
}
