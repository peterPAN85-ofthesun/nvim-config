local signature_index = {}
local signatures = {}

-- Fonction pour générer la proposition suivante (compatible tous LSP)
local function show_signature_next()
	local clients = vim.lsp.get_clients({ bufnr = 0 })
	local active_client = nil

	-- Trouver un client LSP actif avec signatureHelpProvider
	for _, client in pairs(clients) do
		if client.server_capabilities.signatureHelpProvider then
			active_client = client
			break
		end
	end

	if not active_client then
		-- Fallback sur hover si pas de signature help
		vim.lsp.buf.hover()
		return
	end

	local bufnr = vim.api.nvim_get_current_buf()
	local client_name = active_client.name

	-- Initialiser l'index pour ce client si nécessaire
	if not signature_index[client_name] then
		signature_index[client_name] = 0
	end

	local params = vim.lsp.util.make_position_params()

	active_client.request("textDocument/signatureHelp", params, function(err, result)
		if err or not result or not result.signatures or #result.signatures == 0 then
			-- Fallback sur hover si pas de signatures
			vim.lsp.buf.hover()
			return
		end

		signatures[client_name] = result.signatures
		signature_index[client_name] = (signature_index[client_name] % #result.signatures) + 1

		local sig = signatures[client_name][signature_index[client_name]]
		local lines = {}

		-- Ajout du compteur (index / total)
		table.insert(lines, string.format("(%d/%d)", signature_index[client_name], #signatures[client_name]))

		-- Label de la fonction
		table.insert(lines, sig.label)

		-- Documentation de la fonction
		if sig.documentation then
			if type(sig.documentation) == "string" then
				table.insert(lines, sig.documentation)
			elseif sig.documentation.value then
				table.insert(lines, sig.documentation.value)
			end
		end

		-- Documentation des paramètres
		if sig.parameters then
			for i, param in ipairs(sig.parameters) do
				if param.documentation then
					local doc = type(param.documentation) == "string" and param.documentation or param.documentation.value
					table.insert(lines, string.format("Param %s: %s", param.label or i, doc))
				end
			end
		end

		vim.lsp.util.open_floating_preview(lines, "markdown", { border = "rounded" })
	end, bufnr)
end

-- Resout, via clangd (textDocument/documentLink), le dossier (recursif) de chaque
-- header/librairie inclus dans le buffer donne. Retourne { cwd, dossier_include_1, ... }.
-- Ex: #include <kernel.h> resolu vers /usr/local/ps2dev/ee/include/kernel.h -> tout
-- /usr/local/ps2dev/ee/include est ajoute (pas seulement kernel.h).
local function get_include_search_dirs(bufnr)
	local search_dirs = { vim.fn.getcwd() }
	local clients = vim.lsp.get_clients({ bufnr = bufnr, name = "clangd" })

	if not clients[1] then
		return search_dirs, false
	end

	local params = { textDocument = vim.lsp.util.make_text_document_params(bufnr) }
	local results = vim.lsp.buf_request_sync(bufnr, "textDocument/documentLink", params, 2000)
	local seen = {}
	for _, res in pairs(results or {}) do
		for _, link in ipairs((res.result) or {}) do
			if link.target then
				local path = vim.uri_to_fname(link.target)
				local dir = vim.fn.fnamemodify(path, ":h")
				if not seen[dir] and vim.fn.isdirectory(dir) == 1 then
					seen[dir] = true
					table.insert(search_dirs, dir)
				end
			end
		end
	end

	return search_dirs, true
end


return {
	"neovim/nvim-lspconfig",
	event = { "BufReadPre", "BufNewFile" },
	dependencies = {
		-- Va permettre de remplir le plugin de complétion automatique nvim-cmp
		-- avec les résultats des LSP
		"hrsh7th/cmp-nvim-lsp",
		-- Ajoute les « code actions » de type renommage de fichiers intelligent, etc
		{ "antosha417/nvim-lsp-file-operations", config = true },
		-- Utile pour éditer les fichiers lua spécifiques à la config neovim
		-- Notamment pour éviter le "Undefined global `vim`"
		{ "folke/lazydev.nvim",                  opts = {} },
	},
	keys = {
		{ "<leader>ca", vim.lsp.buf.code_action,                   desc = "Code Action",                mode = { "n", "v" } },
		{ "gR",         "<cmd>Telescope lsp_references<CR>",       desc = "Show LSP references",        mode = "n" },
		{ "gD",         vim.lsp.buf.declaration,                   desc = "Go to declaration",          mode = "n" },
		{ "gd",         "<cmd>Telescope lsp_definitions<CR>",      desc = "Show LSP definitions",       mode = "n" },
		{ "gi",         "<cmd>Telescope lsp_implementations<CR>",  desc = "Show LSP implementations",   mode = "n" },
		{ "gt",         "<cmd>Telescope lsp_type_definitions<CR>", desc = "Show LSP type definitions",  mode = "n" },
		{ "gO",         "<cmd>Telescope lsp_document_symbols<CR>", desc = "Show LSP documents symbols", mode = "n" },
		{ "gs",         vim.lsp.buf.signature_help,                desc = "Show LSP signature help",    mode = "n" },
		{ "<leader>rn", vim.lsp.buf.rename,                        desc = "Smart rename",               mode = "n" },
		{ "<leader>D",  "<cmd>Telescope diagnostics bufnr=0<CR>",  desc = "Show buffer diagnostics",    mode = "n" },
		{ "<leader>d",  vim.diagnostic.open_float,                 desc = "Show line diagnostics",      mode = "n" },
		{
			"[d",
			function()
				vim.diagnostic.jump({ count = -1, float = true })
			end,
			desc = "Go to previous diagnostic",
			mode = "n",
		},
		{
			"]d",
			function()
				vim.diagnostic.jump({ count = 1, float = true })
			end,
			desc = "Go to next diagnostic",
			mode = "n",
		},
		{ "K",          show_signature_next,                               desc = "Show documentation for what is under cursor",     mode = "n" },
		{ "<leader>K",  vim.lsp.buf.hover,                                 desc = "Show documentation for what is under the cursor", mode = "n" },
		{ "<leader>F",  "<cmd>lua vim.lsp.buf.format({async = true})<cr>", desc = "Format buffer",                                   mode = { "n", "x" } },
		{ "<leader>rs", "<cmd>lsp restart<CR>",                            desc = "Restart LSP",                                     mode = "n" },
		{
			"<leader>fh",
			function()
				local bufnr = vim.api.nvim_get_current_buf()
				local search_dirs, has_clangd = get_include_search_dirs(bufnr)
				if not has_clangd then
					vim.notify("clangd non attache sur ce buffer : recherche limitee au dossier courant", vim.log.levels.WARN)
				end

				require("telescope.builtin").live_grep({
					additional_args = { "--word-regexp" },
					search_dirs = search_dirs,
					prompt_title = "Références : dossier courant + librairies incluses (recursif)",
				})
			end,
			desc = "Rechercher references (mot exact) : dossier courant + librairies incluses, recursif (C/C++)",
			mode = "n",
		},
		{
			"<leader>fc",
			function()
				local origin_bufnr = vim.api.nvim_get_current_buf()
				local default_word = vim.fn.expand("<cword>")
				local word = vim.fn.input("Rechercher et classer : ", default_word)
				if word == "" then
					return
				end

				local search_dirs = get_include_search_dirs(origin_bufnr)

				-- Position de definition du symbole sous le curseur de depart, pour
				-- reperer plus tard laquelle des occurrences trouvees est LA declaration.
				local def_uri, def_line
				do
					local params = vim.lsp.util.make_position_params(0, "utf-16")
					local def_results = vim.lsp.buf_request_sync(origin_bufnr, "textDocument/definition", params, 2000)
					for _, res in pairs(def_results or {}) do
						local r = res.result
						local loc = r and (r[1] or r)
						if loc and loc.uri then
							def_uri = loc.uri
							def_line = loc.range and loc.range.start.line
						end
					end
				end

				-- Recherche ripgrep synchrone (mot exact) sur dossier courant + librairies incluses
				local rg_cmd = { "rg", "--vimgrep", "--word-regexp", "--", word }
				vim.list_extend(rg_cmd, search_dirs)
				local raw = vim.fn.systemlist(rg_cmd)
				if #raw == 0 then
					vim.notify("Aucune occurrence trouvee pour '" .. word .. "'", vim.log.levels.INFO)
					return
				end

				local MAX_MATCHES = 150
				if #raw > MAX_MATCHES then
					vim.notify(
						string.format("%d occurrences trouvees, classification limitee aux %d premieres", #raw, MAX_MATCHES),
						vim.log.levels.WARN
					)
				end

				-- Grouper les matches par fichier (un seul buffer/attache clangd par fichier)
				local by_file, order = {}, {}
				for i, line in ipairs(raw) do
					if i > MAX_MATCHES then
						break
					end
					local file, lnum, col, text = line:match("^(.-):(%d+):(%d+):(.*)$")
					if file then
						if not by_file[file] then
							by_file[file] = {}
							table.insert(order, file)
						end
						table.insert(by_file[file], { line = tonumber(lnum), col = tonumber(col), text = text })
					end
				end

				local labels = {
					declaration = "[Déclaration]",
					assignment = "[Assignation]",
					same_type = "[Objet même type]",
				}
				-- Couleurs distinctes par categorie, pour rester visibles meme apres
				-- reordonnancement par le tri fuzzy de Telescope (des qu'on tape dans le prompt).
				local hl_groups = {
					declaration = "TelescopeCategoryDeclaration",
					assignment = "TelescopeCategoryAssignment",
					same_type = "TelescopeCategorySameType",
				}
				vim.api.nvim_set_hl(0, "TelescopeCategoryDeclaration", { link = "Function", default = true })
				vim.api.nvim_set_hl(0, "TelescopeCategoryAssignment", { link = "WarningMsg", default = true })
				vim.api.nvim_set_hl(0, "TelescopeCategorySameType", { link = "Comment", default = true })

				local categories = { declaration = {}, assignment = {}, same_type = {} }

				for _, file in ipairs(order) do
					local abs = vim.fn.fnamemodify(file, ":p")
					local bufnr = vim.fn.bufadd(abs)
					vim.fn.bufload(bufnr)

					-- Attendre l'attache de clangd sur ce buffer (jusqu'a 3s)
					local client = nil
					local waited = 0
					while waited < 3000 do
						local cs = vim.lsp.get_clients({ bufnr = bufnr, name = "clangd" })
						if cs[1] then
							client = cs[1]
							break
						end
						vim.wait(100)
						waited = waited + 100
					end

					local file_uri = vim.uri_from_bufnr(bufnr)

					for _, m in ipairs(by_file[file]) do
						local category = "same_type"

						if def_uri and file_uri == def_uri and def_line == (m.line - 1) then
							category = "declaration"
						elseif client then
							local hl_params = {
								textDocument = { uri = file_uri },
								position = { line = m.line - 1, character = m.col - 1 },
							}
							local hl_results = vim.lsp.buf_request_sync(bufnr, "textDocument/documentHighlight", hl_params, 1500)
							for _, res in pairs(hl_results or {}) do
								for _, hl in ipairs(res.result or {}) do
									if hl.range and hl.range.start.line == (m.line - 1) and hl.kind == 3 then
										category = "assignment"
									end
								end
							end
						end

						table.insert(categories[category], { filename = abs, lnum = m.line, col = m.col, text = m.text })
					end
				end

				-- Entetes de section (non selectionnables) + entrees, dans l'ordre visuel voulu.
				-- sorting_strategy = "ascending" (plus bas) fait que l'ordre d'insertion ici
				-- correspond exactement a l'ordre affiche a l'ecran (haut -> bas).
				local entries = {}
				for _, key in ipairs({ "declaration", "assignment", "same_type" }) do
					if #categories[key] > 0 then
						table.insert(entries, {
							is_header = true,
							header_text = string.format("── %s (%d) ──", labels[key], #categories[key]),
							hl_group = hl_groups[key],
						})
						for _, e in ipairs(categories[key]) do
							table.insert(entries, {
								filename = e.filename,
								lnum = e.lnum,
								col = e.col,
								raw_text = e.text,
								hl_group = hl_groups[key],
							})
						end
					end
				end

				if #entries == 0 then
					vim.notify("Aucune occurrence classee", vim.log.levels.INFO)
					return
				end

				local pickers = require("telescope.pickers")
				local finders = require("telescope.finders")
				local conf = require("telescope.config").values
				local actions = require("telescope.actions")
				local action_state = require("telescope.actions.state")

				pickers
					.new({}, {
						prompt_title = "Références classées : " .. word,
						sorting_strategy = "ascending",
						finder = finders.new_table({
							results = entries,
							entry_maker = function(entry)
								if entry.is_header then
									return {
										value = entry,
										display = function()
											return entry.header_text, { { { 0, #entry.header_text }, entry.hl_group } }
										end,
										ordinal = "",
										is_header = true,
									}
								end

								local location = string.format("%s:%d: ", vim.fn.fnamemodify(entry.filename, ":."), entry.lnum)
								local full = location .. entry.raw_text
								return {
									value = entry,
									display = full,
									ordinal = entry.raw_text,
									filename = entry.filename,
									lnum = entry.lnum,
									col = entry.col,
									is_header = false,
								}
							end,
						}),
						sorter = conf.generic_sorter({}),
						previewer = conf.grep_previewer({}),
						attach_mappings = function(prompt_bufnr, map)
							local function current_is_header()
								local e = action_state.get_selected_entry()
								return e ~= nil and e.is_header
							end

							-- Saute les entetes lors de la navigation (max 50 crans pour eviter toute boucle infinie)
							local function skip_headers(move_fn)
								return function()
									for _ = 1, 50 do
										move_fn(prompt_bufnr)
										if not current_is_header() then
											break
										end
									end
								end
							end

							local next_skip = skip_headers(actions.move_selection_next)
							local prev_skip = skip_headers(actions.move_selection_previous)

							map("i", "<Down>", next_skip)
							map("i", "<C-n>", next_skip)
							map("n", "j", next_skip)
							map("i", "<Up>", prev_skip)
							map("i", "<C-p>", prev_skip)
							map("n", "k", prev_skip)

							actions.select_default:replace(function()
								if current_is_header() then
									return
								end
								actions.select_default(prompt_bufnr)
							end)

							-- Si la selection initiale tombe sur une entete, avancer d'un cran.
							-- vim.defer_fn (pas vim.schedule) : Telescope refait un premier tri/filtre
							-- juste apres l'ouverture qui replace la selection sur la ligne 1 (l'entete) ;
							-- il faut passer apres ce cycle-la.
							vim.defer_fn(function()
								if current_is_header() then
									actions.move_selection_next(prompt_bufnr)
								end
							end, 30)

							return true
						end,
					})
					:find()
			end,
			desc = "Rechercher et classer (declaration / assignation / objet meme type) (C/C++)",
			mode = "n",
		},
	},








	opts = {
		servers = {
			-- Ensure mason installs the server
			clangd = {
				keys = {
					-- NOTE : cette table "keys" (convention LazyVim) n'est jamais lue par ce config
					-- (LazyVim n'est pas installe, et config() ci-dessous ne la consulte pas) : elle
					-- est inerte. <leader>fh a ete deplace dans le "keys" racine du plugin (fonctionnel).
					{ "<leader>ch", "<cmd>ClangdSwitchSourceHeader<cr>", desc = "Switch Source/Header (C/C++)" },
				},
				root_markers = {
					"compile_commands.json",
					"compile_flags.txt",
					"configure.ac", -- AutoTools
					"Makefile",
					"configure.ac",
					"configure.in",
					"config.h.in",
					"meson.build",
					"meson_options.txt",
					"build.ninja",
					".git",
				},
				capabilities = {
					offsetEncoding = { "utf-16" },
				},
				cmd = {
					"clangd",
					"--background-index",
					"--clang-tidy",
					"--header-insertion=iwyu",
					"--completion-style=detailed",
					"--function-arg-placeholders",
					"--all-scopes-completion",
					"--fallback-style=llvm",
					-- Autorise clangd à interroger directement les compilateurs
					-- cross (ex: ps2dev) listés dans compile_commands.json pour
					-- en déduire target/includes système, au lieu de les coder
					-- en dur dans un .clangd par projet.
					"--query-driver=/usr/local/ps2dev/**",
				},
				init_options = {
					usePlaceholders = true,
					completeUnimported = true,
					clangdFileStatus = true,
				},
			},
		},
		setup = {
			clangd = function(_, opts)
				local clangd_ext_opts = LazyVim.opts("clangd_extensions.nvim")
				require("clangd_extensions").setup(vim.tbl_deep_extend("force", clangd_ext_opts or {}, { server = opts }))
				return false
			end,
		},
	},






	config = function()
		-- Customize error signs
		vim.diagnostic.config({
			signs = {
				text = {
					[vim.diagnostic.severity.ERROR] = "",
					[vim.diagnostic.severity.WARN] = "",
					[vim.diagnostic.severity.INFO] = "",
					[vim.diagnostic.severity.HINT] = "󰌵",
				},
			},
			float = { border = "rounded" },
		})
		-- Python LSP (pylsp)
		vim.lsp.config("pylsp", {
			cmd = { "pylsp" },
			root_markers = { "pyproject.toml", "setup.py", "setup.cfg", "requirements.txt", "Pipfile", ".git" },
			settings = {
				pylsp = {
					plugins = {
						-- formatter options
						black = { enabled = true },
						autopep8 = { enabled = false },
						yapf = { enabled = false },
						-- linter options
						pyflakes = { enabled = false },
						pycodestyle = {
							enabled = true,
							ignore = { "E501" },
						},
						-- type checker
						pylsp_mypy = { enabled = true },
						-- auto-completion options
						jedi_completion = { fuzzy = true },
						-- import sorting
						pylsp_isort = { enabled = true },
						rope_completion = { enabled = true },
						rope_autoimport = {
							enabled = true,
						},
					},
				},
			},
		})

		-- Ruff LSP (Python linter/formatter)
		vim.lsp.config("ruff", {
			cmd = { "ruff", "server" },
			root_markers = { "pyproject.toml", "setup.py", "setup.cfg", "requirements.txt", "Pipfile", ".git" },
			init_options = {
				settings = {
					-- Arguments par défaut de la ligne de commande ruff
					-- (on ajoute les warnings pour le tri des imports)
					args = { "--extend-select", "I" },
				},
			},
		})

		-- Rust Analyzer
		vim.lsp.config("rust_analyzer", {
			cmd = { "rust-analyzer" },
			root_markers = { "Cargo.toml", "rust-project.json" },
			settings = {
				["rust-analyzer"] = {
					check = {
						command = "clippy",
					},
					inlayHints = {
						renderColons = true,
						typeHints = {
							enable = true,
							hideClosureInitialization = false,
							hideNamedConstructor = false,
						},
					},
					diagnostics = {
						enable = true,
						styleLints = {
							enable = true,
						},
					},
				},
			},
		})

		-- Obtenir les capabilities de nvim-cmp pour l'autocomplétion intelligente
		local capabilities = vim.lsp.protocol.make_client_capabilities()
		local has_cmp, cmp_nvim_lsp = pcall(require, "cmp_nvim_lsp")
		if has_cmp then
			capabilities = cmp_nvim_lsp.default_capabilities(capabilities)
		end

		-- Roslyn LSP (C#, inclus projets Godot) — démarrage géré par roslyn.nvim
		-- Remplace omnisharp, incompatible avec Neovim (erreur INVALID_SERVER_MESSAGE : vim.NIL)
		vim.lsp.config("roslyn", {
			capabilities = capabilities,
			settings = {
				["csharp|inlay_hints"] = {
					csharp_enable_inlay_hints_for_implicit_object_creation = true,
					csharp_enable_inlay_hints_for_implicit_variable_types = true,
				},
				["csharp|code_lens"] = {
					dotnet_enable_references_code_lens = true,
				},
			},
		})

		-- CMake LSP : neocmakelsp (binaire Rust, aucune dépendance Python).
		-- On n'utilise pas cmake-language-server : il exige Python <3.14 (système en 3.14)
		-- et sa version 0.1.11 est de toute façon cassée avec pygls >= 2.
		-- snippetSupport est requis pour que neocmakelsp renvoie des complétions.
		vim.lsp.config("neocmake", {
			capabilities = capabilities,
		})

		-- GDScript LSP (connecté à Godot Editor)
		local util = require("lspconfig.util")

		-- Activer automatiquement les LSP pour les bons filetypes
		vim.api.nvim_create_autocmd("FileType", {
			pattern = "python",
			callback = function()
				vim.lsp.enable("pylsp")
				vim.lsp.enable("ruff")
			end,
		})

		vim.api.nvim_create_autocmd("FileType", {
			pattern = "rust",
			callback = function()
				vim.lsp.enable("rust_analyzer")
			end,
		})

		vim.api.nvim_create_autocmd("FileType", {
			pattern = "cmake",
			callback = function()
				vim.lsp.enable("neocmake")
			end,
		})

		-- C# : indentation pour les projets Godot.
		-- Le serveur LSP roslyn est démarré automatiquement par roslyn.nvim (cf. plugins/lsp/roslyn.lua).
		vim.api.nvim_create_autocmd("FileType", {
			pattern = "cs",
			callback = function(ev)
				if util.root_pattern("project.godot")(ev.file) then
					vim.bo[ev.buf].tabstop = 4
					vim.bo[ev.buf].shiftwidth = 4
					vim.bo[ev.buf].expandtab = false
				end
			end,
		})

		vim.api.nvim_create_autocmd("FileType", {
			pattern = "gdscript",
			callback = function(ev)
				-- Vérifier que project.godot existe dans les répertoires parents
				local root = util.root_pattern("project.godot")(ev.file)
				if not root then
					return
				end

				-- Démarrer le LSP Godot
				vim.lsp.start({
					name = "gdscript",
					cmd = vim.lsp.rpc.connect("127.0.0.1", 6005),
					root_dir = root,
					capabilities = capabilities,
					on_attach = function(client, bufnr)
						-- Configuration spécifique pour GDScript
						vim.bo[bufnr].tabstop = 4
						vim.bo[bufnr].shiftwidth = 4
						vim.bo[bufnr].expandtab = false
					end,
				})
			end,
		})
	end,
}
