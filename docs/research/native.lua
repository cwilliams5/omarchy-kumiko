hl.layout.register("grid", {
  recalculate = function(ctx)
    local n = #ctx.targets
    if n == 0 then return end
    local cols = math.ceil(math.sqrt(n))
    local rows = math.ceil(n / cols)
    for i, t in ipairs(ctx.targets) do
      t:place(ctx:grid_cell(i, cols, rows))
    end
  end,
})
hl.layout.register("columns", {
  recalculate = function(ctx)
    for i, t in ipairs(ctx.targets) do t:place(ctx:column(i, #ctx.targets)) end
  end,
})
hl.workspace_rule({ workspace = "4", layout = "lua:grid" })
hl.workspace_rule({ workspace = "3", default_name = "Media", persistent = true })
hl.workspace_rule({ workspace = "5", on_created_empty = "foot --app-id test-auto5 --title auto5 -e sh -c 'sleep 36000'" })
