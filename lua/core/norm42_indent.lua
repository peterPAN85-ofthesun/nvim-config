-- Indentation "à la frappe" conforme à c_formatter_42 (mode 42 uniquement).
-- Reprend la règle de c_formatter_42/formatters/line_breaker.py pour les
-- lignes de continuation, afin que <CR> place directement le curseur là où
-- le formateur l'aurait mis à l'enregistrement :
--   parenthèses ouvertes : tabs(ligne de départ) + profondeur (+1 si affectation)
--   sinon                : tabs(ligne de départ) + 1
-- Hors mode 42, l'indentexpr d'origine (treesitter, cindent…) est utilisée.

local M = {}

-- Code d'une ligne sans chaînes, caractères ni commentaires (pour compter
-- parenthèses/accolades et lire le dernier caractère significatif).
local function code_of(line)
	line = line:gsub("\\.", "__")
	line = line:gsub('"[^"]*"', '""'):gsub("'[^']*'", "''")
	line = line:gsub("/%*.-%*/", ""):gsub("//.*$", ""):gsub("/%*.*$", "")
	return vim.trim(line)
end

-- Ligne entièrement en commentaire ? On demande à treesitter, car une ligne
-- " * x" peut aussi être une continuation commençant par l'opérateur "*".
local function is_comment_line(lnum, line)
	local s = vim.trim(line)
	if s:match("^/[/*]") then
		return true
	end
	if not s:match("^%*") then
		return false
	end
	local col = #line - #line:gsub("^%s+", "")
	local has_parser, parser = pcall(vim.treesitter.get_parser)
	if has_parser and parser then
		parser:parse() -- incrémental : met à jour l'arbre pendant la frappe
	end
	local ok, node = pcall(vim.treesitter.get_node, { pos = { lnum - 1, col } })
	if ok and node then
		return node:type() == "comment"
	end
	return true
end

local function is_skipped(lnum)
	local line = vim.fn.getline(lnum)
	local s = vim.trim(line)
	return s == "" or s:match("^#") ~= nil or is_comment_line(lnum, line)
end

-- Une ligne "termine" une instruction : la suivante n'est pas une continuation
local function is_finished(code)
	return code == "" or code:match("[;{}:]$") ~= nil
end

local function paren_depth(code)
	local _, open = code:gsub("%(", "")
	local _, close = code:gsub("%)", "")
	return open - close
end

local function has_assignment(code)
	-- "=" hors parenthèses et hors opérateurs de comparaison
	local depth = 0
	for i = 1, #code do
		local c = code:sub(i, i)
		if c == "(" then
			depth = depth + 1
		elseif c == ")" then
			depth = depth - 1
		elseif c == "=" and depth == 0 then
			local before, after = code:sub(i - 1, i - 1), code:sub(i + 1, i + 1)
			if after ~= "=" and not before:match("[=!<>]") then
				return true
			end
		end
	end
	return false
end

local function prev_code_lnum(lnum)
	lnum = lnum - 1
	while lnum >= 1 and is_skipped(lnum) do
		lnum = lnum - 1
	end
	return lnum
end

-- Remonte jusqu'à la première ligne de l'instruction contenant `lnum`
local function statement_start(lnum)
	local start = lnum
	local above = prev_code_lnum(start)
	while above >= 1 and not is_finished(code_of(vim.fn.getline(above))) do
		start = above
		above = prev_code_lnum(start)
	end
	return start
end

-- Ligne de l'accolade ouvrante qui correspond à un "}" placé en `lnum`
local function matching_open_brace(lnum)
	local balance = 0
	for l = lnum - 1, 1, -1 do
		local code = code_of(vim.fn.getline(l))
		for i = #code, 1, -1 do
			local c = code:sub(i, i)
			if c == "}" then
				balance = balance + 1
			elseif c == "{" then
				if balance == 0 then
					return l
				end
				balance = balance - 1
			end
		end
	end
	return nil
end

local function tabs(line)
	local _, n = line:gsub("\t", "")
	return n
end

local function norm42_indent(lnum)
	local sw = vim.fn.shiftwidth()
	local cur = vim.trim(vim.fn.getline(lnum))

	if cur:match("^}") then
		local open = matching_open_brace(lnum)
		return open and vim.fn.indent(open) or 0
	end

	local prev = prev_code_lnum(lnum)
	if prev < 1 then
		return 0
	end
	local prev_code = code_of(vim.fn.getline(prev))
	local start = statement_start(prev)
	local start_line = vim.fn.getline(start)

	if not is_finished(prev_code) then
		local text = {}
		for l = start, prev do
			text[#text + 1] = code_of(vim.fn.getline(l))
		end
		local joined = table.concat(text, " ")
		local depth = paren_depth(joined)
		if depth > 0 then
			-- Continuation à l'intérieur de parenthèses
			local extra = depth + (has_assignment(code_of(start_line)) and 1 or 0)
			return (tabs(start_line) + extra) * sw
		end
		if prev_code:match("%)$") or prev_code:match("^else$") or prev_code:match("^do$") then
			-- En-tête de fonction ou de structure de contrôle : "{" ou corps
			if cur:match("^{") or vim.fn.indent(start) == 0 then
				return vim.fn.indent(start)
			end
			return vim.fn.indent(start) + sw
		end
		-- Continuation hors parenthèses (opérateur, virgule…)
		return (tabs(start_line) + 1) * sw
	end

	if prev_code:match("{$") then
		return vim.fn.indent(prev) + sw
	end
	if prev_code:match("}$") then
		return vim.fn.indent(prev)
	end
	-- Instruction terminée : on revient au niveau de sa première ligne
	-- (y compris l'en-tête d'un if/while sans accolades)
	return vim.fn.indent(start)
end

function M.indentexpr()
	local lnum = vim.v.lnum
	if vim.g.norm42_active then
		return norm42_indent(lnum)
	end
	local fallback = vim.b.norm42_fallback_indentexpr
	if fallback and fallback ~= "" then
		return vim.fn.eval(fallback)
	end
	return vim.fn.cindent(lnum)
end

function M.attach(buf)
	local current = vim.bo[buf].indentexpr
	if current:match("norm42_indent") then
		return
	end
	vim.b[buf].norm42_fallback_indentexpr = current
	vim.bo[buf].indentexpr = "v:lua.require'core.norm42_indent'.indentexpr()"
	vim.bo[buf].indentkeys = "0{,0},0),0],:,0#,!^F,o,O,e"
end

return M
