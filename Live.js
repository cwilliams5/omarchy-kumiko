.pragma library
// Kumiko's widgets alive in this shell. A library script is loaded once per
// QML engine, so every bar's widget shares this one copy, and the last one to
// go knows it is the last: only it takes back what Kumiko keeps in Hyprland
// (a bar going while another stays takes back nothing shared).
//
// The token marks this run of Kumiko in kumiko-alive; the last widget's
// leaving notice carries it, and the Lua module turns things off only if the
// file still holds it (no Kumiko started since). A widget starting after the
// last one left makes a new token.

var widgets = 0
var token = ""
var runs = 0

function arrive() {
  widgets += 1
  if (!token) { runs += 1; token = String(Date.now()) + String(Math.floor(Math.random() * 1000)) + String(runs) }
  return token
}

// This run's token if the widget leaving was the last one, else "".
function leave() {
  widgets = Math.max(0, widgets - 1)
  if (widgets > 0) return ""
  var mine = token
  token = ""
  return mine
}

function count() { return widgets }
