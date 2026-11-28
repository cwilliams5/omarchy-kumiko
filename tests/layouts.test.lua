-- hypr/kumiko.lua's layout math and wiring, in plain Lua with a stand-in
-- Hyprland API that records what's registered and bound.
--   lua tests/layouts.test.lua   (from the repo; exit code = failures)
local here = debug.getinfo(1, "S").source:match("^@(.*)/tests/[^/]+$") or "."
local failed, passed = 0, 0
local function check(name, cond)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL  " .. name) end
end
local function close(a, b) return math.abs(a - b) < 0.01 end

-- D5: the module keeps sizes in a file in its Hyprland instance's runtime
-- folder. Here that's a scratch folder: never the desktop's file.
local scratch = os.tmpname()
os.remove(scratch)
assert(os.execute("mkdir -p '" .. scratch .. "/hypr/test-instance'"))
local real_getenv = os.getenv
os.getenv = function(name)
  if name == "XDG_RUNTIME_DIR" then return scratch end
  if name == "HYPRLAND_INSTANCE_SIGNATURE" then return "test-instance" end
  return real_getenv(name)
end
local weights_file = scratch .. "/hypr/test-instance/kumiko-weights"
local function write(path, text) local f = assert(io.open(path, "w")); f:write(text); f:close() end
local function read(path) local f = io.open(path, "r"); if not f then return nil end; local t = f:read("a"); f:close(); return t end
-- A file from before a reload: one good line, and junk the module must skip.
write(weights_file, "9\tcolumns\tcols\t2,1\nnot a line\n9\tgrid\tdiagonal\t1,1\n")
-- R6: the widget's keep rules, re-added at load: two good lines, junk, a
-- class full of regex characters, and a class that tries to be Lua.
write(scratch .. "/hypr/test-instance/kumiko-names", "# comment\n2\tMedia\n11\t研发 🦉\n0\tZero\nx\tBad\n3\t\")} os.exit(1) --\n")
local keep_file = scratch .. "/hypr/test-instance/kumiko-keep"
write(keep_file, "# comment\nkumiko-keep-2-1\t2\t0\tSpotify\nkumiko-keep-3-2\t3\t1\ta.b(c)[d]+\nkumiko-claim-2-1\t2\t0\tx\n"
  .. "kumiko-keep-4-1\t0\t0\tx\nkumiko-keep-4-1\t4\t2\tx\nkumiko-keep-5-1\t5\t0\t\")}) os.execute('touch /tmp/kumiko-pwned') --\n")

-- The stand-in.
local registered, binds, dispatched, rules, wsrules, timers = {}, {}, {}, {}, {}, {}
local active = nil
hl = {
  layout = { register = function(name, provider) registered[name] = provider end },
  bind = function(keys, fn, opts) binds[#binds + 1] = { keys = keys, fn = fn, opts = opts } end,
  get_active_window = function() return active end,
  dispatch = function(d) dispatched[#dispatched + 1] = d end,
  window_rule = function(spec) rules[#rules + 1] = spec end,
  workspace_rule = function(spec) wsrules[#wsrules + 1] = spec end,
  timer = function(fn, opts) timers[#timers + 1] = { fn = fn, opts = opts } end,
  dsp = { layout = function(msg) return "layout:" .. msg end,
          window = { swap = function(spec) return "swap " .. spec.window .. " " .. spec.target end } },
}
kumiko = nil
local K = dofile(here .. "/hypr/kumiko.lua")

-- registration and binds
check("three layouts registered", registered["kumiko-grid"] and registered["kumiko-columns"] and registered["kumiko-rows"])
check("twelve resize binds, Omarchy's keys", #binds == 12 and binds[1].keys == "SUPER + code:20")
check("loading twice changes nothing", dofile(here .. "/hypr/kumiko.lua") == K and #binds == 12)

-- R6: keep rules from the widget's file, added while the config loads
check("keep rules: the three good lines, nothing else", #rules == 3 and K.kept == 3)
check("a rule as the widget writes it", rules[1].name == "kumiko-keep-2-1" and rules[1].match.class == "^(Spotify)$"
  and rules[1].workspace == "2" and rules[1].enabled == true)
check("quietly is silent; regex characters escaped", rules[2].workspace == "3 silent" and rules[2].match.class == "^(a\\.b\\(c\\)\\[d\\]\\+)$")
check("a class that looks like Lua is only a class", rules[3].name == "kumiko-keep-5-1"
  and rules[3].match.class == "^(\"\\)\\}\\) os\\.execute\\('touch /tmp/kumiko-pwned'\\) --)$" and read("/tmp/kumiko-pwned") == nil)
check("no keep file: nothing, no error", K.load_keep(scratch .. "/nowhere") == false)
-- R25: names as default_name workspace rules, from the widget's file
check("names: the good lines, as data", #wsrules == 3 and K.named == 3 and wsrules[1].workspace == "2" and wsrules[1].default_name == "Media"
  and wsrules[2].default_name == "研发 🦉" and wsrules[3].default_name == "\")} os.exit(1) --")
check("no names file: nothing, no error", K.load_names(scratch .. "/nowhere") == false)
check("a keep rule's class: up to 256 bytes, no more", #K.parse_keep("kumiko-keep-6-1\t6\t0\t" .. string.rep("a", 256) .. "\n") == 1
  and #K.parse_keep("kumiko-keep-6-1\t6\t0\t" .. string.rep("a", 257) .. "\n") == 0)
check("a name with a control character is refused", #K.parse_names("4\tbad\1name\n5\tgood\n") == 1 and K.parse_names("4\tbad\1name\n5\tgood\n")[1].workspace == "5")
-- The last widget leaving. A restart (another run of Kumiko marked
-- kumiko-alive meanwhile) leaves everything; none: keep rules off, names
-- stopped, both files emptied. The notice outlives a config reload.
local alive_file = scratch .. "/hypr/test-instance/kumiko-alive"
local names_file = scratch .. "/hypr/test-instance/kumiko-names"
local leaving_file = scratch .. "/hypr/test-instance/kumiko-leaving"
local keep_text, names_text = read(keep_file), read(names_file)
local real_now0 = K.now
local clock = 5000
K.now = function() return clock end
rules, wsrules, timers = {}, {}, {}
write(alive_file, "17000001\n")
check("leaving sets a one-shot timer for the time given", K.leaving(6, "17000001") and #timers == 1 and timers[1].opts.timeout == 6000 and timers[1].opts.type == "oneshot")
check("and keeps the notice", read(leaving_file) == "17000001\t5006\n")
write(alive_file, "17000002\n")
clock = 5006; timers[1].fn()
check("another run started meanwhile: nothing turned off", #rules == 0 and #wsrules == 0 and read(keep_file) == keep_text)
check("and the notice is gone", read(leaving_file) == nil)
timers = {}; clock = 5000
K.leaving(6, "17000002")
clock = 5006; timers[1].fn()
check("the same second, the same run: off (no new run started)", #rules == 3 and rules[1].enabled == false and rules[1].name == "kumiko-keep-2-1")
check("its names are given back their numbers", #wsrules == 3 and wsrules[1].workspace == "2" and wsrules[1].default_name == "2")
check("and both files are emptied", read(keep_file) == "" and read(names_file) == "" and read(leaving_file) == nil)
write(keep_file, keep_text); write(names_file, names_text)
rules, wsrules, timers = {}, {}, {}; clock = 5000
K.leaving(6, "17000002")
clock = 5003; timers[1].fn()
check("a timer firing before the notice's time (an earlier notice's): nothing yet", #rules == 0 and read(leaving_file) ~= nil)
-- A config reload during the wait ends every timer; the module, loading
-- again, takes the notice up.
timers = {}
check("at load: a notice still waiting is taken up again for what's left", K.resume_leaving() and #timers == 1 and timers[1].opts.timeout == 3000)
clock = 5007
check("at load after its time: decided at once", K.resume_leaving() and #rules == 3 and rules[1].enabled == false and read(keep_file) == "" and read(leaving_file) == nil)
check("no notice: nothing at load", K.resume_leaving() == false)
check("a token that isn't digits: refused", K.leaving(6, "4) os.exit(1) --") == false and read(leaving_file) == nil)
check("a leaving time out of range: the default", (function() timers = {}; K.leaving(999, "1"); return timers[1].opts.timeout == 20000 end)())
os.remove(leaving_file)
K.now = real_now0
write(keep_file, keep_text); write(names_file, names_text)
check("its path sits beside the sizes file", K.keep_path() == keep_file)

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

-- --- D5: sizes survive a config reload, for the session
check("at load, the sizes file's good line was read", K.weights["9"] and K.weights["9"].columns
  and close(K.weights["9"].columns.cols[1], 2) and close(K.weights["9"].columns.cols[2], 1))
check("and its junk skipped", K.weights["9"] ~= nil and K.weights["9"].grid == nil)
check("the file is this instance's runtime folder", K.weights_path() == weights_file)
local sample = { ["3"] = { columns = { cols = { 1.3, 0.7 } }, grid = { rows = { 1, 2 }, last = { 0.5, 1.5 } } }, ["-1300"] = { rows = { rows = { 1, 3 } } } }
local text = K.serialize(sample)
check("serialized as plain lines", text == "-1300\trows\trows\t1,3\n3\tgrid\trows\t1,2\n3\tgrid\tlast\t0.5,1.5\n3\tcolumns\tcols\t1.3,0.7\n")
local back = K.parse(text)
check("and read back the same", close(back["3"].columns.cols[1], 1.3) and close(back["3"].grid.last[2], 1.5) and close(back["-1300"].rows.rows[2], 3))
check("nothing to save: an empty file", K.serialize({}) == "")
local junk = table.concat({
  "1\tgrid\tcols\t1,0", "1\tgrid\tcols\t-1,1", "1\tgrid\tcols\tnan,1", "1\tgrid\tcols\tinf", "1\tgrid\tcols\t1e999,1",
  "1\tgrid\tcols\t0x10", "1\tgrid\tcols\t", "1\tspiral\tcols\t1,1", "1\tgrid\tsize\t1,1", "x\tgrid\tcols\t1,1",
  "1\tgrid\tcols\t1,1\textra", "1 grid cols 1,1", 'os.execute("touch /tmp/kumiko-pwned")', "1\tgrid\tcols\t" .. string.rep("1,", 70) .. "1",
}, "\n")
local parsed = K.parse(junk)
check("malformed lines, bad weights and code are all skipped", next(parsed) == nil)
check("a good line among them still reads", K.parse(junk .. "\n2\trows\trows\t1,2\n")["2"].rows.rows[2] == 2)
check("nothing was run", read("/tmp/kumiko-pwned") == nil)

-- a resize writes the file; a fresh Lua state (a reload) reads it back
write(weights_file, "")
K.weights = {}
placed = {}
active = { address = "0xa", floating = false, workspace = { id = 3, tiled_layout = "lua:kumiko-columns" } }
registered["kumiko-columns"].layout_msg(ctx, "resize 90 0")
registered["kumiko-columns"].recalculate(ctx)
local before = placed[1].w
check("a resize writes the sizes file", (read(weights_file) or ""):match("^3\tcolumns\tcols\t") ~= nil)
check("no temporary file left behind", read(weights_file .. ".tmp") == nil)
kumiko = nil
registered, binds = {}, {}
local K2 = dofile(here .. "/hypr/kumiko.lua")
placed = {}
registered["kumiko-columns"].recalculate(ctx)
check("after a reload, the same sizes", K2 ~= K and placed[1] and close(placed[1].w, before) and not close(before, 300))
-- patterns: sizes read for a capture and set when one opens
check("a workspace's sizes, as lines", K2.workspace_weights(3):match("^3\tcolumns\tcols\t") ~= nil)
check("none: a word, not an empty answer", K2.workspace_weights(42) == "none")
check("set_weights takes numbers", K2.set_weights(5, "rows", { rows = { 1, 3 } }) == true and close(K2.weights["5"].rows.rows[2], 3))
check("and saves them", (read(weights_file) or ""):match("\n?5\trows\trows\t1,3\n") ~= nil)
for _, bad in ipairs({ { 5, "spiral", { rows = { 1 } } }, { 0, "rows", { rows = { 1 } } }, { 1.5, "rows", { rows = { 1 } } },
    { 5, "rows", { diag = { 1 } } }, { 5, "rows", { rows = { 0 } } }, { 5, "rows", { rows = { "1" } } }, { 5, "rows", { rows = {} } },
    { 5, "rows", "rows" }, { 5, "rows", { rows = { 0 / 0 } } } }) do
  check("set_weights refuses " .. tostring(bad[2]) .. " " .. tostring(bad[1]), K2.set_weights(bad[1], bad[2], bad[3]) == false)
end
check("set_weights refuses infinity", K2.set_weights(5, "rows", { rows = { 1, math.huge } }) == false)
check("a refused set changes nothing", close(K2.weights["5"].rows.rows[2], 3))
-- P4: reserved places while a pattern opens
check("reserve takes a workspace and classes", K2.reserve(7, { "Spotify", "foot", "chrome" }) == true)
local seventeen = {}
for i = 1, 17 do seventeen[i] = "a" end
for _, bad in ipairs({ { 0, { "a" } }, { 7, {} }, { 7, { "" } }, { 7, { 3 } }, { 7, "foot" }, { 1.5, { "a" } }, { 7, seventeen } }) do
  check("reserve refuses " .. tostring(bad[1]) .. " " .. tostring(bad[2]), K2.reserve(bad[1], bad[2]) == false)
end
K2.reserve(7, { "Spotify", "foot", "chrome" })
local boxesAt = {}
local function rtarget(addr, cls) return { window = { address = addr, class = cls, workspace = { id = 7 } }, place = function(self, box) boxesAt[addr] = box end } end
local rctx = { area = { x = 0, y = 0, w = 1200, h = 600 }, targets = { rtarget("0xf", "foot"), rtarget("0xo", "other") } }
registered["kumiko-columns"].recalculate(rctx)
check("held: foot in its place (the second of three), the others empty, a stranger after them",
  boxesAt["0xf"] and close(boxesAt["0xf"].x, 300) and close(boxesAt["0xf"].w, 300) and close(boxesAt["0xo"].x, 900))
local footBefore = boxesAt["0xf"].x
rctx.targets[3] = rtarget("0xs", "Spotify")
registered["kumiko-columns"].recalculate(rctx)
check("Spotify arrives: straight into the first place", close(boxesAt["0xs"].x, 0))
check("and nothing else moved", close(boxesAt["0xf"].x, footBefore) and close(boxesAt["0xo"].x, 900))
dispatched = {}
check("release", K2.release(7) == true)
check("lines Hyprland's order up with the places, by swaps", #dispatched == 2 and dispatched[1] == "swap address:0xs address:0xf" and dispatched[2] == "swap address:0xf address:0xo")
check("and lets go", K2.reserved["7"] == nil)
-- R2: a hold the widget never releases lapses (after 45 s)
local clock = 1000
local real_now = K2.now
K2.now = function() return clock end
K2.reserve(8, { "Spotify", "foot" })
local lapse = { area = { x = 0, y = 0, w = 1200, h = 600 }, targets = { { window = { address = "0xl", class = "foot", workspace = { id = 8 } }, place = function(self, box) boxesAt["0xl"] = box end } } }
registered["kumiko-columns"].recalculate(lapse)
check("held: one window, two places", close(boxesAt["0xl"].w, 600))
clock = clock + 46
registered["kumiko-columns"].recalculate(lapse)
check("45 s on, never released: the hold lapses, the window takes the space", close(boxesAt["0xl"].w, 1200) and K2.reserved["8"] == nil)
-- the hold lasts as long as the widget says (one clock with the opening)
clock = 2000
K2.reserve(9, { "foot" }, 10)
clock = clock + 9
check("a hold given 10 s is there at 9 s", K2.reservation("9") ~= nil)
clock = clock + 2
check("and gone at 11 s", K2.reservation("9") == nil)
K2.now = real_now
rctx.targets = { rctx.targets[3], rctx.targets[1], rctx.targets[2] }
boxesAt = {}
registered["kumiko-columns"].recalculate(rctx)
check("after it, a plain layout in that order (the empty place closes up)", close(boxesAt["0xs"].x, 0) and close(boxesAt["0xf"].x, 400) and close(boxesAt["0xo"].x, 800))
check("release with nothing held: nothing", K2.release(7) == false)
local res = { classes = { "a", "a" }, slot = {} }
local o = K2.slotted(res, { rtarget("0x1", "a"), rtarget("0x2", "a"), rtarget("0x3", "a") })
check("two places of one app: filled in turn; a third window goes after", o[1].window.address == "0x1" and o[2].window.address == "0x2" and o[3].window.address == "0x3")
o = K2.slotted(res, { rtarget("0x2", "a"), rtarget("0x1", "a") })
check("a window keeps its place whatever Hyprland's order", o[1].window.address == "0x1" and o[2].window.address == "0x2")
o = K2.slotted(res, { rtarget("0x2", "a") })
check("a window gone leaves its place empty", o[1] == false and o[2].window.address == "0x2" and res.slot["0x1"] == nil)

-- A config reload during the leaving wait (it ends every timer): the module,
-- loading again, decides a notice whose time has passed before it re-adds
-- anything, so Kumiko turned off stays off.
write(keep_file, "kumiko-keep-2-1\t2\t0\tSpotify\n")
write(scratch .. "/hypr/test-instance/kumiko-names", "2\tMedia\n")
write(scratch .. "/hypr/test-instance/kumiko-alive", "555\n")
write(scratch .. "/hypr/test-instance/kumiko-leaving", "555\t1\n")
rules, wsrules = {}, {}
kumiko = nil
local K3 = dofile(here .. "/hypr/kumiko.lua")
check("reloaded after a leaving's time: decided first, nothing re-added",
  (K3.kept or 0) == 0 and (K3.named or 0) == 0 and read(keep_file) == "" and read(scratch .. "/hypr/test-instance/kumiko-leaving") == nil
  and #wsrules == 1 and wsrules[1].default_name == "2")

local real = os.getenv
os.getenv = function(name) if name == "HYPRLAND_INSTANCE_SIGNATURE" then return nil end return real(name) end
check("outside Hyprland (no instance): no file, nothing saved", K2.weights_path() == nil and K2.save() == false and K2.load() == false)
os.getenv = function(name) if name == "HYPRLAND_INSTANCE_SIGNATURE" then return "../../etc" end return real(name) end
check("an instance name with a path in it: no file", K2.weights_path() == nil)
os.getenv = real
os.execute("rm -rf '" .. scratch .. "'")

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
