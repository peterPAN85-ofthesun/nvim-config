-- Rôle de chaque fenêtre Diffview, affiché dans la winbar.
--
-- Diffview pose lui-même une winbar (`view.*.winbar_info`), mais lualine
-- réécrit `&winbar` de chaque fenêtre à chaque refresh et l'écrase. On récupère
-- donc l'info via le hook `diff_buf_win_enter`, on la stocke dans une variable
-- de fenêtre, et lualine l'affiche (cf. lua/plugins/lualine.lua).
--
-- Correspondance symbole → révision pour le merge-tool
-- (diffview/vcs/adapters/git/init.lua : revs a/b/c/d) :
--   a = :2 (ours)  b = fichier local  c = :3 (theirs)  d = :1 (base)

local M = {}

-- Fenêtres du merge-tool (layouts diff3_* et diff4_*)
local merge_roles = {
	a = { key = "Ours", icon = "", text = "OURS · HEAD (vos modifications)" },
	b = { key = "Result", icon = "", text = "RÉSULTAT · fichier de travail (celui qui sera sauvegardé)" },
	c = { key = "Theirs", icon = "", text = "THEIRS · modifications entrantes" },
	d = { key = "Base", icon = "", text = "BASE · ancêtre commun" },
}

-- Diff classique (diff2_*) et historique de fichier
local diff_roles = {
	a = { key = "Base", icon = "", text = "AVANT · révision comparée" },
	b = { key = "Result", icon = "", text = "APRÈS · version courante" },
}

--- Couleurs des rôles, dérivées du thème actif (donc suivent matugen/cyberdream).
--- @param sources string[] groupes de highlight à essayer, dans l'ordre
--- @param fallback string couleur hex si aucun groupe n'a de premier-plan
local function fg_of(sources, fallback)
	for _, name in ipairs(sources) do
		local ok, hl = pcall(vim.api.nvim_get_hl, 0, { name = name, link = false })
		if ok and hl and hl.fg then
			return string.format("#%06x", hl.fg)
		end
	end
	return fallback
end

function M.setup_highlights()
	local defs = {
		DiffviewRoleOurs = fg_of({ "Added", "diffAdded", "GitSignsAdd", "String" }, "#9ece6a"),
		DiffviewRoleTheirs = fg_of({ "Changed", "diffChanged", "GitSignsChange", "Function" }, "#7aa2f7"),
		DiffviewRoleBase = fg_of({ "Comment" }, "#767c9d"),
		DiffviewRoleResult = fg_of({ "WarningMsg", "Special" }, "#e0af68"),
	}

	for group, fg in pairs(defs) do
		vim.api.nvim_set_hl(0, group, { fg = fg, bold = true })
	end

	-- Un changement de thème réinitialise les groupes : on les recalcule.
	vim.api.nvim_create_autocmd("ColorScheme", {
		group = vim.api.nvim_create_augroup("DiffviewRoleHighlights", { clear = true }),
		callback = M.setup_highlights,
	})
end

--- Appelé depuis le hook `diff_buf_win_enter` de Diffview.
--- @param bufnr integer
--- @param winid integer
--- @param ctx table { symbol: string, layout_name: string }
function M.set(bufnr, winid, ctx)
	if not (ctx and ctx.symbol) or not vim.api.nvim_win_is_valid(winid) then
		return
	end

	local layout = ctx.layout_name or ""
	local is_merge = layout:match("^diff3") or layout:match("^diff4")
	local role = (is_merge and merge_roles or diff_roles)[ctx.symbol]
	if not role then
		return
	end

	-- `bufnr` sert de garde : la fenêtre peut ensuite afficher un autre buffer
	-- (fenêtre « résultat » notamment, qui contient un vrai buffer fichier).
	vim.w[winid].diffview_role = vim.tbl_extend("force", role, { bufnr = bufnr })
end

--- Rôle de la fenêtre courante, ou nil. À appeler dans le contexte de la
--- fenêtre à afficher (lualine évalue ses composants via `nvim_win_call`).
--- @return table?
function M.get()
	local role = vim.w.diffview_role
	if type(role) ~= "table" or role.bufnr ~= vim.api.nvim_get_current_buf() then
		return nil
	end
	return role
end

return M
