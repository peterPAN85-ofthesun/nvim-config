-- Pliage (folding) basé sur treesitter.
--
-- On utilise le `foldexpr` natif de treesitter (Neovim 0.10+) : les plis suivent
-- la structure syntaxique du langage (fonctions, classes, blocs) sans plugin
-- supplémentaire. Tout est déplié à l'ouverture d'un fichier (foldlevel élevé),
-- on replie explicitement avec les raccourcis définis en bas de ce fichier.

local M = {}

local opt = vim.opt

opt.foldmethod = "expr"
opt.foldexpr = "v:lua.vim.treesitter.foldexpr()" -- renvoie 0 (aucun pli) si le langage n'a pas de parser
opt.foldtext = "v:lua.require'core.folding'.foldtext()"
opt.foldenable = true
opt.foldlevel = 99      -- aucun pli fermé automatiquement
opt.foldlevelstart = 99 -- idem à l'ouverture d'un nouveau buffer
opt.foldcolumn = "0"    -- pas de colonne de pliage : on gagne de la place à gauche
opt.fillchars:append({ fold = " ", foldsep = " " }) -- pas de « ····· » à droite du texte plié

-- Texte affiché sur la ligne d'un pli fermé : la ligne d'ouverture (signature de
-- la fonction) suivie du nombre de lignes masquées.
function M.foldtext()
	local start = vim.v.foldstart
	local line = (vim.fn.getline(start):gsub("\t", string.rep(" ", vim.bo.tabstop)))
	local count = vim.v.foldend - start + 1
	return {
		{ line,                                     "Folded" },
		{ string.format("  ⋯  %d lignes", count), "Comment" },
	}
end

-- Noeuds treesitter considérés comme « une fonction », tous langages confondus.
-- (C/C++ : function_definition — Lua : function_declaration — Rust :
-- function_item — Python/GDScript : function_definition — JS/TS :
-- function_declaration / method_definition — C# : method_declaration…)
local FUNCTION_NODES = {
	arrow_function = true,
	constructor_declaration = true,
	constructor_definition = true,
	func_literal = true,
	function_declaration = true,
	function_definition = true,
	function_expression = true,
	function_item = true,
	local_function_statement = true,
	method_declaration = true,
	method_definition = true,
}

-- Lignes (1-indexées) de début de chaque fonction du buffer, triées.
local function function_start_lines(bufnr)
	local parser = vim.treesitter.get_parser(bufnr, nil, { error = false })
	if not parser then
		return {}
	end

	parser:parse()

	local lines, seen = {}, {}
	parser:for_each_tree(function(tree)
		local stack = { tree:root() }
		while #stack > 0 do
			local node = table.remove(stack)
			local srow, _, erow, _ = node:range()
			-- une fonction d'une seule ligne n'a pas de pli à fermer
			if FUNCTION_NODES[node:type()] and erow > srow and not seen[srow] then
				seen[srow] = true
				table.insert(lines, srow + 1)
			end
			for child in node:iter_children() do
				table.insert(stack, child)
			end
		end
	end)

	table.sort(lines)
	return lines
end

-- Plie toutes les fonctions du buffer courant (le reste du fichier — includes,
-- déclarations, commentaires — reste visible).
function M.fold_functions()
	local lines = function_start_lines(0)
	if #lines == 0 then
		vim.notify("Aucune fonction détectée par treesitter dans ce buffer", vim.log.levels.WARN)
		return
	end

	local view = vim.fn.winsaveview()
	-- On ferme de la dernière vers la première : les fonctions imbriquées sont
	-- pliées avant celles qui les englobent. `foldclose` sur une ligne déjà
	-- masquée par un pli fermé refermerait le pli parent, d'où le test.
	for i = #lines, 1, -1 do
		local line = lines[i]
		if vim.fn.foldclosed(line) == -1 then
			pcall(vim.cmd, line .. "foldclose")
		end
	end
	vim.fn.winrestview(view)
end

-- Rouvre tous les plis du buffer courant.
function M.unfold_all()
	vim.cmd("normal! zR")
end

vim.api.nvim_create_user_command("FoldFunctions", M.fold_functions, { desc = "Plier toutes les fonctions du buffer" })
vim.api.nvim_create_user_command("UnfoldAll", M.unfold_all, { desc = "Déplier tous les plis du buffer" })

vim.keymap.set("n", "<leader>zc", M.fold_functions, { desc = "Plier toutes les fonctions du buffer" })
vim.keymap.set("n", "<leader>zo", M.unfold_all, { desc = "Déplier tous les plis du buffer" })

return M
