-- demo.lua
-- Demo for the pure Lua ASCII art engine

local Engine = require('engine')

local WIDTH = 80
local HEIGHT = 24
local FPS = 30

local function main()
  local eng = Engine.new(WIDTH, HEIGHT)

  -- Build scene using presets and labels + Phase 1 features (layers/sprites/tri/ellipse)
  local panel_w, panel_h = 50, 12
  local px, py = eng:center(panel_w, panel_h)
  local shapes = {}
  -- panel preset with centered title
  local panel = Engine.preset_panel(px, py, panel_w, panel_h, 'ASCII Engine Demo', { fg = 'bright_blue' })
  for i = 1, #panel do shapes[#shapes+1] = panel[i] end
  -- banner at the top
  local banner = Engine.preset_banner('Colors + Simple Mode + Presets', { fg = 'bright_white' })
  for i = 1, #banner do shapes[#shapes+1] = banner[i] end
  -- bouncing circle inside the panel (mid layer)
  local circleIndex
  shapes[#shapes+1] = { type = 'circlefill', cx = px + math.floor(panel_w/2), cy = py + math.floor(panel_h/2), r = 4, ch = '@', fg = 'bright_yellow', z = 5, style = 'accent', layer = 'mid' }
  circleIndex = #shapes
  -- footer label (fg layer)
  local footerIndex
  shapes[#shapes+1] = { type = 'label', x = px + 1, y = py + panel_h - 1, width = panel_w - 2, text = 'Running...', align = 'center', fg = 'bright_black', z = 6, style = 'muted', layer = 'fg' }
  footerIndex = #shapes

  -- background gradient using sparse dots (bg layer) to demonstrate transparency
  for y = py + 2, py + panel_h - 2, 2 do
    shapes[#shapes+1] = { type = 'text', x = px + 2, y = y, text = string.rep('. ', math.floor((panel_w - 4)/2)), fg = 'bright_black', layer = 'bg' }
  end

  -- add ellipse outline and filled triangle (mid layer)
  shapes[#shapes+1] = { type = 'ellipse', cx = px + math.floor(panel_w*0.25), cy = py + math.floor(panel_h*0.6), rx = 6, ry = 3, ch = '*', fg = 'cyan', layer = 'mid' }
  shapes[#shapes+1] = { type = 'trifill', x1 = px + panel_w - 14, y1 = py + 4, x2 = px + panel_w - 6, y2 = py + 6, x3 = px + panel_w - 18, y3 = py + 9, ch = '+', fg = 'magenta', layer = 'mid' }

  -- simple ASCII sprite (fg layer). Spaces are transparent.
  local sprite = Engine.load_sprite_from_string([[
 /\
< OO>
 \__/ 
]])
  shapes[#shapes+1] = { type = 'sprite', x = px + math.floor(panel_w/2) - 2, y = py + 3, sprite = sprite, fg = 'bright_green', layer = 'fg' }

  -- Global styles (applied by name or default)
  local styles = {
    _ = { ch = ' ' },
    panel = { fg = 'bright_blue' },
    panel_title = { fg = 'bright_blue' },
    banner = { fg = 'bright_white' },
    accent = { fg = 'bright_yellow' },
    muted = { fg = 'bright_black' },
  }

  -- Simple animate closure to move/bounce the circle and update the footer
  local vx, vy = 17, 9
  eng:run_simple({
    fps = FPS,
    duration = 10,
    background = { ch = ' ', fg = 'default', bg = 'default' },
    layers = { 'bg', 'mid', 'fg' },
    shapes = shapes,
    styles = styles,
    animate = function(dt, t, s)
      local c = s[circleIndex]
      c.cx = c.cx + vx * dt
      c.cy = c.cy + vy * dt
      if c.cx - c.r < 1 then c.cx = 1 + c.r; vx = -vx end
      if c.cx + c.r > WIDTH then c.cx = WIDTH - c.r; vx = -vx end
      if c.cy - c.r < 1 then c.cy = 1 + c.r; vy = -vy end
      if c.cy + c.r > HEIGHT then c.cy = HEIGHT - c.r; vy = -vy end
      -- fun color cycling for the circle
      local palette = { 'red', 'yellow', 'green', 'cyan', 'blue', 'magenta', 'bright_white' }
      c.fg = palette[ (math.floor(t * 4) % #palette) + 1 ]
      -- update footer text
      local footer = s[footerIndex]
      footer.text = string.format('t=%.2fs  Build UIs with presets, styles, and labels.', t)
    end,
  })
end

local ok, err = pcall(main)
if not ok then
  -- Ensure terminal state restored
  local Engine = require('engine')
  local dummy = Engine.new(1, 1)
  dummy:begin()
  dummy:finish()
  io.stderr:write("\nError: ", tostring(err), "\n")
end
