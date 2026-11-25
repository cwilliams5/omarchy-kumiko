-- hypr/kumiko.lua's layout math and wiring, in plain Lua with a stand-in
-- Hyprland API that records what's registered and bound.
--   lua tests/layouts.test.lua   (from the repo; exit code = failures)
local here = debug.getinfo(1, "S").source:match("^@(.*)/tests/[^/]+$") or "."
local failed, passed = 0, 0
local function check(name, cond)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL  " .. name) end
end
local function close(a, b) return math.abs(a - b) < 0.01 end

-- The stand-in.
local registered, binds, dispatched = {}, {}, {}
local active = nil
hl = {
  layout = { register = function(name, provider) registered[name] = provider end },
  bind = function(keys, fn, opts) binds[#binds + 1] = { keys = keys, fn = fn, opts = opts } end,
  get_active_window = function() return active end,
  dispatch = function(d) dispatched[#dispatched + 1] = d end,
  dsp = { layout = function(msg) return "layout:" .. msg end },
}
kumiko = nil
local K = dofile(here .. "/hypr/kumiko.lua")

-- registration and binds
check("three layouts registered", registered["kumiko-grid"] and registered["kumiko-columns"] and registered["kumiko-rows"])
check("twelve resize binds, Omarchy's keys", #binds == 12 and binds[1].keys == "SUPER + code:20")
check("loading twice changes nothing", dofile(here .. "/hypr/kumiko.lua") == K and #binds == 12)

-- every box inside the area, no overlaps by area sum, grid fills its last row
local area = { x = 0, y = 0, w = 1200, h = 800 }
for _, kind in ipairs({ "grid", "columns", "rows" }) do
  for n = 1, 9 do
    local boxes = K.boxes(kind, area, n, {})
    local sum, inside = 0, #boxes == n
    for _, b in ipairs(boxes) do
      sum = sum + b.w * b.h
      if b.x < -0.01 or b.y < -0.01 or b.x + b.w > 1200.01 or b.y + b.h > 800.01 then inside = false end
    end
    check(kind .. " " .. n .. ": " .. n .. " boxes inside the area", inside)
    check(kind .. " " .. n .. ": the boxes cover the area exactly", close(sum, 1200 * 800))
  end
end
local c, r, last = K.grid_shape(5)
check("grid of 5: 3 columns, 2 rows, 2 in the last", c == 3 and r == 2 and last == 2)
local g5 = K.boxes("grid", area, 5, {})
check("grid of 5: the last row's two share its width", close(g5[4].w, 600) and close(g5[5].w, 600))
check("grid of 4: 2x2", close(K.boxes("grid", area, 4, {})[4].x, 600))

-- moving a boundary, as dwindle does: negative moves it left
local w = K.move_boundary({ 1, 1 }, 1, -120, 1200)
check("left window, -120 px: it shrinks", close(w[1], 0.8) and close(w[2], 1.2))
w = K.move_boundary({ 1, 1 }, 2, -120, 1200)
check("right window, -120 px: it grows (the boundary moves left)", close(w[1], 0.8) and close(w[2], 1.2))
w = K.move_boundary({ 1, 1 }, 1, -5000, 1200)
check("a boundary stops at a tenth", close(w[1], 0.2) and close(w[2], 1.8))
check("a single item can't resize", #K.move_boundary({ 1 }, 1, 100, 1200) == 1)

-- resize state per layout
local s = K.resized("columns", {}, 2, 3, 120, 999, area)
check("columns: dx resizes columns, dy is ignored", s.cols and close(s.cols[2], 1.3) and close(s.cols[3], 0.7) and s.rows == nil)
s = K.resized("rows", {}, 1, 2, 999, 80, area)
check("rows: dy resizes rows", s.rows and close(s.rows[1], 1.2) and s.cols == nil)
s = K.resized("grid", {}, 5, 5, 100, 0, area)
check("grid: dx on a short last row changes its own widths, not the grid's columns", s.cols == nil and s.last and close(s.last[1], 7 / 6) and close(s.last[2], 5 / 6))
local g5r = K.boxes("grid", area, 5, s)
check("grid: and the last row's windows follow them", not close(g5r[4].w, 600) and close(g5r[1].w, 400))
s = K.resized("grid", {}, 1, 2, -120, 0, area)
check("grid of 2 (one full row): dx moves the boundary (the bug Cody found)", s.cols and close(s.cols[1], 0.8) and close(s.cols[2], 1.2))
local g2 = K.boxes("grid", area, 2, s)
check("grid of 2: the first window is narrower", close(g2[1].w, 480) and close(g2[2].x, 480))
s = K.resized("grid", {}, 1, 4, 300, -100, area)
check("grid: dx and dy on a full row", s.cols and s.rows and close(s.cols[1], 1.5) and close(s.rows[1], 0.75))

-- the providers, with a fake context
local placed = {}
local function target(i, address)
  return { index = i, window = { address = address, workspace = { id = 3 } },
           place = function(self, box) placed[i] = box end }
end
local ctx = { area = { x = 0, y = 0, w = 900, h = 600 }, targets = { target(1, "0xa"), target(2, "0xb"), target(3, "0xc") } }
registered["kumiko-columns"].recalculate(ctx)
check("columns: three placed, 300 wide", placed[3] and close(placed[1].w, 300) and close(placed[3].x, 600))
active = { address = "0xa", floating = false, workspace = { id = 3, tiled_layout = "lua:kumiko-columns" } }
check("a resize message for the focused window is handled", registered["kumiko-columns"].layout_msg(ctx, "resize 90 0") == true)
registered["kumiko-columns"].recalculate(ctx)
check("and the next layout uses it", close(placed[1].w, 390))
check("an unknown message isn't handled", registered["kumiko-columns"].layout_msg(ctx, "os.execute") == false)
check("a broken context is caught, not raised", pcall(registered["kumiko-grid"].recalculate, { area = area, targets = { {} } }))

-- the binds act only on Kumiko's layouts
dispatched = {}
binds[1].fn()
check("Super+minus on a Kumiko layout sends a layout message", dispatched[1] == "layout:resize -100 0")
active.workspace.tiled_layout = "dwindle"; dispatched = {}
binds[1].fn()
check("on dwindle it does nothing (Omarchy's bind resizes)", #dispatched == 0)
active.workspace.tiled_layout = "lua:kumiko-grid"; active.floating = true; dispatched = {}
binds[1].fn()
check("nor for a floating window", #dispatched == 0)
active = nil
binds[1].fn()
check("no window: nothing, no error", #dispatched == 0 and #K.errors == 1)

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
