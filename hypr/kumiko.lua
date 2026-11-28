-- Kumiko's extra tiling layouts for Hyprland: Grid, Columns and Rows.
--
-- Hyprland 0.56 runs custom layouts written in Lua (hl.layout.register). A
-- workspace uses one through Omarchy's own mode, as `lua:kumiko-grid`,
-- `lua:kumiko-columns` or `lua:kumiko-rows` (Kumiko's layout menu writes it).
-- Focus and swap (Super+arrows, Super+Shift+arrows) work natively; resizing
-- comes from binds added beside Omarchy's on the same keys (Super+minus /
-- equals, with Shift, Alt, Ctrl), which act only on these layouts and send
-- them a layout message. No key is taken from Omarchy.
--
-- Loaded from hyprland.lua by Omarchy's require_optional (the line Kumiko's
-- README gives, or its install.sh adds). Rules, learned by Latch and Sash:
-- - Nothing here may raise while hyprland.lua loads: an error would skip every
--   line after it. The whole body runs under pcall, and so does every
--   callback Hyprland makes into it.
-- - Load once per Lua state, tear nothing down (removing a stale bind object
--   crashes Hyprland 0.56.2). `hyprctl reload` starts a fresh state.

if kumiko then return kumiko end

local K = { version = "0.1.0", errors = {}, weights = {}, resizes = 0, messages = 0 }

local function note(err)
  K.errors[#K.errors + 1] = tostring(err)
  if #K.errors > 20 then table.remove(K.errors, 1) end
end

-- --------------------------------------------------------------- pure layout math

-- `n` weights from `saved` (missing or non-positive ones count as 1).
function K.weights_of(saved, n)
  local out, total = {}, 0
  for i = 1, n do
    local w = saved and tonumber(saved[i]) or 1
    if not w or w <= 0 then w = 1 end
    out[i] = w
    total = total + w
  end
  return out, total
end

-- Splits [start, start + size) by weights: { {pos, len}, ... }.
function K.split(start, size, weights)
  local total = 0
  for _, w in ipairs(weights) do total = total + w end
  local out, pos = {}, start
  for i, w in ipairs(weights) do
    local len = (i == #weights) and (start + size - pos) or size * w / total
    out[i] = { pos = pos, len = len }
    pos = pos + len
  end
  return out
end

-- Grid shape for n windows: columns, rows, and how many sit in the last row.
-- 3 → 2+1, 5 → 3+2, 7 → 3+3+1. The last row's windows share its full width,
-- so no cell is ever left empty.
function K.grid_shape(n)
  local cols = math.ceil(math.sqrt(n))
  local rows = math.ceil(n / cols)
  return cols, rows, n - cols * (rows - 1)
end

-- The boxes for n windows in `area` ({ x, y, w, h }), with `state` holding
-- the workspace's weights ({ cols = {...}, rows = {...} }).
function K.boxes(kind, area, n, state)
  local boxes = {}
  if n <= 0 then return boxes end
  state = state or {}
  if kind == "columns" then
    local cols = K.split(area.x, area.w, (K.weights_of(state.cols, n)))
    for i = 1, n do boxes[i] = { x = cols[i].pos, y = area.y, w = cols[i].len, h = area.h } end
  elseif kind == "rows" then
    local rows = K.split(area.y, area.h, (K.weights_of(state.rows, n)))
    for i = 1, n do boxes[i] = { x = area.x, y = rows[i].pos, w = area.w, h = rows[i].len } end
  else
    local cols, rows, last = K.grid_shape(n)
    local rowsplit = K.split(area.y, area.h, (K.weights_of(state.rows, rows)))
    local full = K.split(area.x, area.w, (K.weights_of(state.cols, cols)))
    -- A short last row has widths of its own (it has fewer windows); a full
    -- one is like any other row.
    local lastsplit = last < cols and K.split(area.x, area.w, (K.weights_of(state.last, last))) or full
    for i = 1, n do
      local r = math.floor((i - 1) / cols) + 1
      local c = (i - 1) % cols + 1
      local span = (r == rows) and lastsplit or full
      boxes[i] = { x = span[c].pos, y = rowsplit[r].pos, w = span[c].len, h = rowsplit[r].len }
    end
  end
  return boxes
end

-- Moves the boundary next to item `i` by `delta_px`, as Hyprland's dwindle
-- does for Super+minus/equals: the edge between the item and the next one
-- (the previous one for the last), so a negative delta moves it left or up.
-- Each item keeps at least a tenth of the space.
function K.move_boundary(weights, i, delta_px, size_px)
  local n = #weights
  if n < 2 or size_px <= 0 then return weights end
  local total = 0
  for _, w in ipairs(weights) do total = total + w end
  local delta = delta_px / size_px * total
  local a, b = i, i + 1
  if i >= n then a, b = n - 1, n end
  local floor = total * 0.1
  local wa, wb = weights[a] + delta, weights[b] - delta
  if wa < floor then wb = wb - (floor - wa); wa = floor end
  if wb < floor then wa = wa - (floor - wb); wb = floor end
  local out = {}
  for k, w in ipairs(weights) do out[k] = w end
  out[a], out[b] = wa, wb
  return out
end

-- The weights after a resize of item `index` of n by (dx, dy).
function K.resized(kind, state, index, n, dx, dy, area)
  state = { cols = state and state.cols, rows = state and state.rows, last = state and state.last }
  if kind == "columns" then
    if dx ~= 0 then state.cols = K.move_boundary((K.weights_of(state.cols, n)), index, dx, area.w) end
  elseif kind == "rows" then
    if dy ~= 0 then state.rows = K.move_boundary((K.weights_of(state.rows, n)), index, dy, area.h) end
  else
    local cols, rows, last = K.grid_shape(n)
    local r = math.floor((index - 1) / cols) + 1
    local c = (index - 1) % cols + 1
    -- A short last row (fewer windows than columns) has widths of its own;
    -- a full one (a grid of one row, say) shares the grid's columns.
    if dx ~= 0 then
      if r == rows and last < cols then state.last = K.move_boundary((K.weights_of(state.last, last)), c, dx, area.w)
      else state.cols = K.move_boundary((K.weights_of(state.cols, cols)), c, dx, area.w) end
    end
    if dy ~= 0 then state.rows = K.move_boundary((K.weights_of(state.rows, rows)), r, dy, area.h) end
  end
  return state
end

-- ------------------------------------------- sizes across a config reload
--
-- A reload starts Hyprland's Lua fresh, and Omarchy reloads often (a monitor
-- plugged in or out, a theme change, the bar or window toggles, a workspace's
-- first float). So the sizes are kept in a file, in this Hyprland instance's
-- own runtime folder: they last the session and no longer (a new login is a
-- new instance, with a folder of its own), and a nested test Hyprland never
-- shares a desktop's file. Plain lines, read with patterns, never run as code:
--   <workspace id>\t<grid|columns|rows>\t<cols|rows|last>\t<w1,w2,...>

local KINDS = { "grid", "columns", "rows" }
local KIND_SET = { grid = true, columns = true, rows = true }
local AXES = { "cols", "rows", "last" }
local AXIS_SET = { cols = true, rows = true, last = true }
local MAX_WEIGHTS = 64

function K.serialize(weights)
  local keys = {}
  for key in pairs(weights or {}) do
    if type(key) == "string" and key:match("^%-?%d+$") then keys[#keys + 1] = key end
  end
  table.sort(keys, function(a, b) return tonumber(a) < tonumber(b) end)
  local lines = {}
  for _, key in ipairs(keys) do
    for _, kind in ipairs(KINDS) do
      local state = weights[key][kind]
      for _, axis in ipairs(AXES) do
        local list = type(state) == "table" and state[axis]
        if type(list) == "table" and #list > 0 and #list <= MAX_WEIGHTS then
          local parts = {}
          for i, w in ipairs(list) do parts[i] = string.format("%.6g", w) end
          lines[#lines + 1] = key .. "\t" .. kind .. "\t" .. axis .. "\t" .. table.concat(parts, ",")
        end
      end
    end
  end
  return #lines > 0 and table.concat(lines, "\n") .. "\n" or ""
end

-- The weights table from a file's text. A line that isn't exactly the format,
-- or holds a weight that isn't a positive finite number, is skipped.
function K.parse(text)
  local out, count = {}, 0
  for line in tostring(text or ""):gmatch("[^\n]+") do
    count = count + 1
    if count > 4096 then break end
    local key, kind, axis, list = line:match("^(%-?%d+)\t(%a+)\t(%a+)\t([%d%.,eE%+%-]+)$")
    if key and KIND_SET[kind] and AXIS_SET[axis] and tonumber(key) then
      local weights, good = {}, true
      for part in list:gmatch("[^,]+") do
        local w = tonumber(part)
        if not w or w ~= w or w <= 0 or w == math.huge or #weights >= MAX_WEIGHTS then good = false; break end
        weights[#weights + 1] = w
      end
      if good and #weights > 0 then
        key = tostring(math.floor(tonumber(key)))
        out[key] = out[key] or {}
        out[key][kind] = out[key][kind] or {}
        out[key][kind][axis] = weights
      end
    end
  end
  return out
end

-- This Hyprland instance's file, or nil outside one.
function K.weights_path()
  local dir, signature = os.getenv("XDG_RUNTIME_DIR"), os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
  if not dir or dir == "" or not signature or not signature:match("^[%w_%.%-]+$") then return nil end
  return dir .. "/hypr/" .. signature .. "/kumiko-weights"
end

-- Written whole, to a temporary file renamed over the old one.
function K.save(path)
  path = path or K.weights_path()
  if not path then return false end
  local file = io.open(path .. ".tmp", "w")
  if not file then return false end
  file:write(K.serialize(K.weights))
  file:close()
  return os.rename(path .. ".tmp", path) and true or false
end

function K.load(path)
  path = path or K.weights_path()
  if not path then return false end
  local file = io.open(path, "r")
  if not file then return false end
  local text = file:read(262144)
  file:close()
  K.weights = K.parse(text)
  return true
end

-- Keep here: the widget writes the keep rules it wants to
-- $XDG_RUNTIME_DIR/hypr/<signature>/kumiko-keep; they're re-added here at
-- each load, so they come back with the config itself after a reload, and the
-- widget needn't send an eval then (which would empty `hyprctl configerrors`).
-- Lines: name, workspace, 0|1 (quietly), class, tab-separated. Classes are
-- data: escaped for the regex here, never parsed as Lua.
function K.keep_path()
  local path = K.weights_path()
  return path and (path:gsub("kumiko%-weights$", "kumiko-keep")) or nil
end
function K.escape_regex(text)
  return (text:gsub("[%\\%.%^%$%|%?%*%+%(%)%[%]%{%}]", "\\%0"))
end
function K.parse_keep(text)
  local out = {}
  for line in tostring(text or ""):gmatch("[^\n]+") do
    local name, ws, quiet, cls = line:match("^(kumiko%-keep%-[1-9]%d?%d?%-%d%d?%d?)\t([1-9]%d?%d?)\t([01])\t([^%c]+)$")
    if name and #cls <= 256 and #out < 512 then
      out[#out + 1] = { name = name, workspace = ws, quiet = quiet == "1", class = cls }
    end
  end
  return out
end
function K.keep_rule(r)
  return { name = r.name, match = { class = "^(" .. K.escape_regex(r.class) .. ")$" },
    workspace = r.workspace .. (r.quiet and " silent" or ""), enabled = true }
end
K.kept = 0
function K.load_keep(path)
  path = path or K.keep_path()
  if not path then return false end
  local file = io.open(path, "r")
  if not file then return false end
  local text = file:read(262144)
  file:close()
  for _, r in ipairs(K.parse_keep(text)) do
    local fine, problem = pcall(hl.window_rule, K.keep_rule(r))
    if fine then K.kept = K.kept + 1 else note(problem) end
  end
  return true
end

-- Names: the widget writes the workspace names it wants to kumiko-names
-- (number, tab, name); they're added here at each load as `default_name`
-- workspace rules, so a workspace is born with its name: no rename (an eval)
-- on every visit to an empty one, and no number shown first. Names are data.
function K.names_path()
  local path = K.weights_path()
  return path and (path:gsub("kumiko%-weights$", "kumiko-names")) or nil
end
function K.parse_names(text)
  local out = {}
  for line in tostring(text or ""):gmatch("[^\n]+") do
    local ws, name = line:match("^([1-9]%d?%d?)\t([^%c]+)$")
    if ws and #name <= 200 and #out < 200 then out[#out + 1] = { workspace = ws, name = name } end
  end
  return out
end
K.named = 0
function K.load_names(path)
  path = path or K.names_path()
  if not path then return false end
  local file = io.open(path, "r")
  if not file then return false end
  local text = file:read(65536)
  file:close()
  for _, n in ipairs(K.parse_names(text)) do
    local fine, problem = pcall(hl.workspace_rule, { workspace = n.workspace, default_name = n.name })
    if fine then K.named = K.named + 1 else note(problem) end
  end
  return true
end

-- The last Kumiko widget leaving (Kumiko turned off, or only the shell
-- restarting or a plugin reloading). Each run of Kumiko marks kumiko-alive
-- with its own token when it starts; the leaving notice carries the token of
-- the run that left. After `seconds`, if kumiko-alive still holds it, no
-- Kumiko started since: its keep rules go off, its names stop being given,
-- and both files are emptied so a later reload brings nothing back. A restart
-- leaves everything as it is. The notice is kept in kumiko-leaving, so a
-- config reload during the wait (which ends every timer) takes it up again
-- when the module loads.
function K.alive_path()
  local path = K.weights_path()
  return path and (path:gsub("kumiko%-weights$", "kumiko-alive")) or nil
end
function K.leaving_path()
  local path = K.weights_path()
  return path and (path:gsub("kumiko%-weights$", "kumiko-leaving")) or nil
end
function K.read_file(path)
  local file = path and io.open(path, "r")
  if not file then return "" end
  local text = file:read(262144) or ""
  file:close()
  return text
end
function K.off()
  for _, r in ipairs(K.parse_keep(K.read_file(K.keep_path()))) do
    local rule = K.keep_rule(r)
    rule.enabled = false
    local fine, problem = pcall(hl.window_rule, rule)
    if not fine then note(problem) end
  end
  for _, n in ipairs(K.parse_names(K.read_file(K.names_path()))) do
    local fine, problem = pcall(hl.workspace_rule, { workspace = n.workspace, default_name = n.workspace })
    if not fine then note(problem) end
  end
  for _, path in ipairs({ K.keep_path(), K.names_path() }) do
    local file = path and io.open(path, "w")
    if file then file:close() end
  end
  K.turned_off = (K.turned_off or 0) + 1
end
function K.leaving(seconds, token)
  local s = tonumber(seconds)
  if not s or s < 1 or s > 30 then s = 20 end
  token = tostring(token or "")
  if not token:match("^%d+$") then return false end
  local path = K.leaving_path()
  local file = path and io.open(path, "w")
  if not file then return false end
  file:write(token .. "\t" .. tostring(K.now() + s) .. "\n")
  file:close()
  return K.wait_leaving(s)
end
function K.wait_leaving(seconds)
  local ok, err = pcall(hl.timer, function()
    local fine, problem = pcall(K.decide_leaving)
    if not fine then note(problem) end
  end, { timeout = math.floor(seconds * 1000), type = "oneshot" })
  if not ok then note(err) end
  return ok
end
-- The waiting notice: the token, and when to decide.
function K.read_leaving()
  local token, at = K.read_file(K.leaving_path()):match("^(%d+)\t(%d+)")
  return token, tonumber(at)
end
function K.decide_leaving()
  local token, at = K.read_leaving()
  -- None, or a later notice whose own time hasn't come (its timer will).
  if not token or K.now() < at then return end
  if (K.read_file(K.alive_path()):match("^(%d+)")) == token then K.off() end
  os.remove(K.leaving_path())
end
-- At load: a notice still waiting is taken up again, or decided now if its
-- time has passed (before the keep rules and names are re-added, so a
-- decision to turn off adds nothing back).
function K.resume_leaving()
  local token, at = K.read_leaving()
  if not token then return false end
  if K.now() >= at then K.decide_leaving() else K.wait_leaving(at - K.now()) end
  return true
end

-- Patterns: a workspace's sizes, read for a capture ("none" when it
-- has none: hyprctl repl prints an empty answer as an error) and set when a
-- pattern opens. Numbers only; anything else is refused.
function K.workspace_weights(id)
  local key = tostring(math.floor(tonumber(id) or 0))
  local text = K.weights[key] and K.serialize({ [key] = K.weights[key] }) or ""
  return text ~= "" and text or "none"
end

function K.set_weights(id, kind, weights)
  id = tonumber(id)
  if not id or id < 1 or id ~= math.floor(id) or not KIND_SET[kind] or type(weights) ~= "table" then return false end
  local state = {}
  for axis, list in pairs(weights) do
    if not AXIS_SET[axis] or type(list) ~= "table" or #list == 0 or #list > MAX_WEIGHTS then return false end
    local copy = {}
    for i, w in ipairs(list) do
      if type(w) ~= "number" or w ~= w or w <= 0 or w == math.huge then return false end
      copy[i] = w
    end
    state[axis] = copy
  end
  local key = tostring(id)
  K.weights[key] = K.weights[key] or {}
  K.weights[key][kind] = state
  local saved, problem = pcall(K.save)
  if not saved then note(problem) end
  return true
end

-- Reserved places: while a pattern opens on a workspace
-- in one of these layouts, the layout lays out the whole pattern, a slot per
-- place, empty ones too, and each window goes straight into the first free
-- slot of its class; windows that aren't the pattern's come after. Nothing
-- moves as the apps arrive. `release` then makes Hyprland's own window order
-- match the slots (swaps that change nothing on screen) and lets go, so the
-- layout is a plain one again and the user's own swaps work.
K.reserved = {}
K.order = {}

-- The targets in slot order: a list where each slot holds a target or false
-- (still empty), then the targets that aren't the pattern's. Assignments are
-- kept in `res.slot` (address -> slot) for as long as the window is there.
function K.slotted(res, targets)
  local n = #res.classes
  local order, taken, present = {}, {}, {}
  for i = 1, n do order[i] = false end
  for _, t in ipairs(targets) do
    local a = t.window and t.window.address
    if a then present[a] = t end
  end
  for a, s in pairs(res.slot) do
    if present[a] and s <= n and not order[s] then order[s] = present[a]; taken[a] = true
    else res.slot[a] = nil end
  end
  for _, t in ipairs(targets) do
    local a = t.window and t.window.address
    if a and not taken[a] then
      local cls = t.window.class
      for s = 1, n do
        if not order[s] and res.classes[s] == cls then order[s] = t; res.slot[a] = s; taken[a] = true; break end
      end
    end
  end
  for _, t in ipairs(targets) do
    local a = t.window and t.window.address
    if not (a and taken[a]) then order[#order + 1] = t end
  end
  return order
end

function K.reserve(id, classes, seconds)
  id = tonumber(id)
  if not id or id < 1 or id ~= math.floor(id) or type(classes) ~= "table" or #classes == 0 or #classes > 16 then return false end
  local list = {}
  for i, c in ipairs(classes) do
    if type(c) ~= "string" or c == "" or #c > 256 then return false end
    list[i] = c
  end
  local life = tonumber(seconds)
  if not life or life < 5 or life > 120 then life = K.RESERVE_SECONDS end
  K.reserved[tostring(id)] = { classes = list, slot = {}, at = K.now(), life = life }
  return true
end

-- A hold is for one opening: one the widget never released (the shell
-- restarted or Kumiko was turned off mid-open) lapses after the time the
-- widget gave it (its opening's, and a little; 45 s if it gave none), rather
-- than leaving an empty tile until a config reload.
K.RESERVE_SECONDS = 45
function K.now() return os.time() end
function K.reservation(key)
  local res = key and K.reserved[key]
  if res and K.now() - (res.at or 0) > (res.life or K.RESERVE_SECONDS) then
    K.reserved[key] = nil
    return nil
  end
  return res
end

function K.release(id)
  local key = tostring(math.floor(tonumber(id) or 0))
  local res = K.reserved[key]
  if not res then return false end
  -- The order Hyprland has, and the one the slots show: swap until they agree.
  local current, desired, seen = {}, {}, {}
  for i, a in ipairs(K.order[key] or {}) do current[i] = a end
  local bySlot = {}
  for a, s in pairs(res.slot) do bySlot[#bySlot + 1] = { a = a, s = s } end
  table.sort(bySlot, function(x, y) return x.s < y.s end)
  for _, e in ipairs(bySlot) do
    for _, a in ipairs(current) do if a == e.a then desired[#desired + 1] = a; seen[a] = true; break end end
  end
  for _, a in ipairs(current) do if not seen[a] then desired[#desired + 1] = a end end
  for i = 1, #desired do
    if current[i] ~= desired[i] then
      local j
      for k = i + 1, #current do if current[k] == desired[i] then j = k; break end end
      if j then
        local ok, err = pcall(hl.dispatch, hl.dsp.window.swap({ window = "address:" .. desired[i], target = "address:" .. current[i] }))
        if not ok then note(err) end
        current[i], current[j] = current[j], current[i]
      end
    end
  end
  K.reserved[key] = nil
  return true
end

-- ------------------------------------------------------------ inside Hyprland

local function workspace_key(ctx)
  local t = ctx.targets and ctx.targets[1]
  local ws = t and t.window and t.window.workspace
  return ws and tostring(ws.id) or nil
end

-- A workspace's weights, per layout: what one layout set doesn't bend another.
local function state_for(key, kind)
  if not key then return {} end
  K.weights[key] = K.weights[key] or {}
  K.weights[key][kind] = K.weights[key][kind] or {}
  return K.weights[key][kind]
end

local function recalculate(kind, ctx)
  local key = workspace_key(ctx)
  if key then
    local order = {}
    for i, t in ipairs(ctx.targets) do order[i] = t.window and t.window.address or false end
    K.order[key] = order
  end
  local res = K.reservation(key)
  if res then
    local slots = K.slotted(res, ctx.targets)
    local boxes = K.boxes(kind, ctx.area, #slots, state_for(key, kind))
    for i, t in ipairs(slots) do if t then t:place(boxes[i]) end end
    return
  end
  local n = #ctx.targets
  local boxes = K.boxes(kind, ctx.area, n, state_for(key, kind))
  for i, t in ipairs(ctx.targets) do t:place(boxes[i]) end
end

local function message(kind, ctx, msg)
  local dx, dy = string.match(tostring(msg), "^resize (%-?%d+) (%-?%d+)$")
  if not dx then return false end
  K.messages = K.messages + 1
  local active = hl.get_active_window()
  if not active then return false end
  local index
  for i, t in ipairs(ctx.targets) do
    if t.window and t.window.address == active.address then index = i end
  end
  if not index then return false end
  local key = workspace_key(ctx)
  if not key then return false end
  local next_state = K.resized(kind, state_for(key, kind), index, #ctx.targets, tonumber(dx), tonumber(dy), ctx.area)
  K.weights[key][kind] = next_state
  local saved, problem = pcall(K.save)
  if not saved then note(problem) end
  return true
end

-- What a resize key does on a workspace using one of these layouts.
function K.resize(dx, dy)
  K.resizes = K.resizes + 1
  local ok, err = pcall(function()
    local active = hl.get_active_window()
    local ws = active and active.workspace
    local layout = ws and tostring(ws.tiled_layout or "") or ""
    if active and not active.floating and layout:match("^lua:kumiko%-") then
      hl.dispatch(hl.dsp.layout("resize " .. math.floor(dx) .. " " .. math.floor(dy)))
    end
  end)
  if not ok then note(err) end
end

-- Omarchy's resize keys (default/hypr/bindings/tiling.lua) and their steps.
K.RESIZE_KEYS = {
  { "SUPER + code:20", -100, 0 }, { "SUPER + code:21", 100, 0 },
  { "SUPER + SHIFT + code:20", 0, -100 }, { "SUPER + SHIFT + code:21", 0, 100 },
  { "SUPER + ALT + code:20", -25, 0 }, { "SUPER + ALT + code:21", 25, 0 },
  { "SUPER + SHIFT + ALT + code:20", 0, -25 }, { "SUPER + SHIFT + ALT + code:21", 0, 25 },
  { "SUPER + CTRL + code:20", -300, 0 }, { "SUPER + CTRL + code:21", 300, 0 },
  { "SUPER + CTRL + SHIFT + code:20", 0, -300 }, { "SUPER + CTRL + SHIFT + code:21", 0, 300 },
}

function K.status()
  local parts = { "kumiko " .. K.version, "layouts " .. table.concat(K.registered or {}, ","),
    "resize keys " .. K.resizes, "resize messages " .. K.messages, "keep rules " .. K.kept, "names " .. K.named }
  if #K.errors > 0 then parts[#parts + 1] = "errors " .. #K.errors .. ": " .. K.errors[#K.errors] end
  return table.concat(parts, "; ")
end

local ok, err = pcall(function()
  -- Sizes from before a reload, first: a layout placed at registration
  -- already has them.
  local loaded, problem = pcall(K.load)
  if not loaded then note(problem) end
  local resumed, issue = pcall(K.resume_leaving)
  if not resumed then note(issue) end
  local kept, trouble = pcall(K.load_keep)
  if not kept then note(trouble) end
  local named, fault = pcall(K.load_names)
  if not named then note(fault) end
  K.registered = {}
  for _, kind in ipairs(KINDS) do
    hl.layout.register("kumiko-" .. kind, {
      recalculate = function(ctx)
        local fine, problem = pcall(recalculate, kind, ctx)
        if not fine then note(problem) end
      end,
      layout_msg = function(ctx, msg)
        local fine, handled = pcall(message, kind, ctx, msg)
        if not fine then note(handled) return false end
        return handled
      end,
    })
    K.registered[#K.registered + 1] = "lua:kumiko-" .. kind
  end
  for _, key in ipairs(K.RESIZE_KEYS) do
    local dx, dy = key[2], key[3]
    hl.bind(key[1], function() K.resize(dx, dy) end, { description = "Kumiko: resize in Grid, Columns or Rows" })
  end
end)
if not ok then note(err) end

kumiko = K
return K
