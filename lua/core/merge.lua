-- Résolution de conflits de merge : point d'entrée unique.
--
-- Toutes les actions passent par ce module, quel que soit le contexte :
--   * dans un buffer normal contenant des marqueurs <<<<<<< ======= >>>>>>>,
--     on édite directement le texte ;
--   * dans le merge-tool de Diffview, on délègue aux actions de Diffview (elles
--     marchent depuis les fenêtres OURS / THEIRS / BASE et resynchronisent la vue).
--
-- git-conflict.nvim reste chargé pour le surlignage, ]x / [x et la quickfix,
-- mais n'a plus de keymaps de résolution propres (plus de doublons).

local M = {}

local MARK = {
	start = "^<<<<<<<",
	base = "^|||||||",
	sep = "^=======$",
	finish = "^>>>>>>>",
}

--- Parse tous les conflits du buffer.
--- @return table[] { s, b?, m, e, ours, base?, theirs, head, tail } (lignes 1-indexées)
function M.parse(bufnr)
	bufnr = bufnr or 0
	local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
	local conflicts, cur = {}, nil

	for i, l in ipairs(lines) do
		if l:match(MARK.start) then
			cur = { s = i, head = l, ours = {}, theirs = {} }
		elseif cur and not cur.m and l:match(MARK.base) then
			cur.b, cur.base, cur.base_head = i, {}, l
		elseif cur and not cur.m and l:match(MARK.sep) then
			cur.m = i
		elseif cur and cur.m and l:match(MARK.finish) then
			cur.e, cur.tail = i, l
			table.insert(conflicts, cur)
			cur = nil
		elseif cur then
			local t = cur.m and cur.theirs or (cur.b and cur.base or cur.ours)
			table.insert(t, l)
		end
	end
	return conflicts
end

--- Conflit sous le curseur (ou nil).
function M.at_cursor()
	local row = vim.api.nvim_win_get_cursor(0)[1]
	for _, c in ipairs(M.parse(0)) do
		if row >= c.s and row <= c.e then
			return c
		end
	end
end

local function diffview_active()
	local ok, lib = pcall(require, "diffview.lib")
	return ok and lib.get_current_view() ~= nil
end

local function refresh()
	pcall(vim.cmd, "GitConflictRefresh")
end

-- Contenu retenu pour un côté donné.
local function pick(c, side)
	if side == "ours" then
		return c.ours
	elseif side == "theirs" then
		return c.theirs
	elseif side == "base" then
		return c.base or {}
	elseif side == "all" then
		local r = vim.list_extend({}, c.ours)
		return vim.list_extend(r, c.theirs)
	end
	return {} -- none
end

--- Résout le conflit sous le curseur (scope="cursor") ou tous ceux du fichier
--- (scope="file") en gardant `side` : ours | theirs | base | all | none.
function M.choose(side, scope)
	if diffview_active() then
		local actions = require("diffview.actions")
		local fn = scope == "file" and actions.conflict_choose_all(side) or actions.conflict_choose(side)
		return fn()
	end

	local targets
	if scope == "file" then
		targets = M.parse(0)
	else
		targets = { M.at_cursor() }
	end
	if #targets == 0 then
		return vim.notify("Aucun conflit " .. (scope == "file" and "dans le fichier" or "sous le curseur"), vim.log.levels.WARN)
	end
	if side == "base" and not targets[1].base then
		return vim.notify("Pas de section BASE (activer `git config merge.conflictStyle zdiff3`)", vim.log.levels.WARN)
	end

	-- De bas en haut pour ne pas décaler les numéros de lignes.
	for i = #targets, 1, -1 do
		local c = targets[i]
		vim.api.nvim_buf_set_lines(0, c.s - 1, c.e, false, pick(c, side))
	end
	refresh()
end

-- vim.text.diff (0.11+) ou vim.diff (ancien nom).
local text_diff = (vim.text and vim.text.diff) or vim.diff

--- Découpe le conflit sous le curseur en plusieurs petits conflits : les lignes
--- identiques entre OURS et THEIRS sortent du conflit, seules les zones qui
--- diffèrent restent entre marqueurs.
function M.split()
	local c = M.at_cursor()
	if not c then
		if diffview_active() then
			return vim.notify("Place le curseur dans la fenêtre RÉSULTAT, sur un conflit", vim.log.levels.WARN)
		end
		return vim.notify("Aucun conflit sous le curseur", vim.log.levels.WARN)
	end

	local a = table.concat(c.ours, "\n") .. "\n"
	local b = table.concat(c.theirs, "\n") .. "\n"
	local hunks = text_diff(a, b, { result_type = "indices", algorithm = "histogram" })

	local out, n = {}, 0
	local function emit(src, from, to)
		for k = from, to do
			table.insert(out, src[k])
		end
	end

	local pa, pb = 1, 1
	for _, h in ipairs(hunks) do
		local sa, ca, sb, cb = h[1], h[2], h[3], h[4]
		-- count = 0 → start désigne la ligne *après* laquelle s'insère le bloc
		local ha = ca == 0 and sa + 1 or sa
		local hb = cb == 0 and sb + 1 or sb
		emit(c.ours, pa, ha - 1) -- partie commune
		table.insert(out, c.head)
		emit(c.ours, ha, ha + ca - 1)
		table.insert(out, "=======")
		emit(c.theirs, hb, hb + cb - 1)
		table.insert(out, c.tail)
		n = n + 1
		pa, pb = ha + ca, hb + cb
	end
	emit(c.ours, pa, #c.ours)

	vim.api.nvim_buf_set_lines(0, c.s - 1, c.e, false, out)
	refresh()

	local msg = n == 0 and "OURS et THEIRS identiques : conflit résolu"
		or ("Conflit découpé en %d sous-conflit(s)"):format(n)
	if c.base and n > 0 then
		msg = msg .. " (section BASE retirée : elle ne correspond plus aux morceaux)"
	end
	vim.notify(msg, vim.log.levels.INFO)
end

--- Conflit suivant (dir=1) ou précédent (dir=-1). Dans Diffview, utilise sa
--- navigation (synchronise OURS / THEIRS / RÉSULTAT), sinon parse le buffer.
function M.jump(dir)
	if diffview_active() then
		local actions = require("diffview.actions")
		return (dir > 0 and actions.next_conflict or actions.prev_conflict)()
	end
	-- Parse direct du buffer : marche aussi sur des marqueurs déjà commités,
	-- que git-conflict ignore (il ne suit que les fichiers « unmerged » de git).
	local conflicts = M.parse(0)
	if #conflicts == 0 then
		return vim.notify("Aucun conflit dans le buffer", vim.log.levels.INFO)
	end
	local row = vim.api.nvim_win_get_cursor(0)[1]
	local target
	if dir > 0 then
		for _, c in ipairs(conflicts) do
			if c.s > row then target = c break end
		end
		target = target or conflicts[1] -- reboucle
	else
		for i = #conflicts, 1, -1 do
			if conflicts[i].s < row then target = conflicts[i] break end
		end
		target = target or conflicts[#conflicts]
	end
	vim.api.nvim_win_set_cursor(0, { target.s, 0 })
	vim.cmd("normal! zz")
end

return M
