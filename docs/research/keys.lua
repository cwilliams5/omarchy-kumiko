-- grid with per-workspace column weight, adjustable through layout_msg
KUMIKO_W = KUMIKO_W or {}
hl.layout.register("grid", {
  recalculate = function(ctx)
    local n = #ctx.targets
    if n == 0 then return end
    local cols = math.ceil(math.sqrt(n)); local rows = math.ceil(n / cols)
    local wl = KUMIKO_W.left or 0.5
    for i, t in ipairs(ctx.targets) do
      local c = (i - 1) % cols; local r = math.floor((i - 1) / cols)
      local a = ctx.area
      local x, w
      if cols == 2 then
        if c == 0 then x, w = a.x, a.w * wl else x, w = a.x + a.w * wl, a.w * (1 - wl) end
      else x, w = a.x + a.w * c / cols, a.w / cols end
      t:place({ x = x, y = a.y + a.h * r / rows, w = w, h = a.h / rows })
    end
  end,
  layout_msg = function(ctx, msg)
    local d = tonumber(msg:match("^grow (%-?[%d.]+)$"))
    if d then KUMIKO_W.left = math.max(0.2, math.min(0.8, (KUMIKO_W.left or 0.5) + d)); return true end
    return false
  end,
})
hl.workspace_rule({ workspace = "4", layout = "lua:grid" })
