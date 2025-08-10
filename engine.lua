-- engine.lua
-- Pure Lua terminal ASCII art engine (no external libraries)
-- Provides a simple Canvas and drawing primitives with a basic render loop.
-- Tested with Lua 5.3+ but should work on 5.1+.

local Engine = {}
Engine.__index = Engine

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function new2DArray(w, h, fill)
  local buf = {}
  for y = 1, h do
    local row = {}
    for x = 1, w do
      -- each cell is a table {ch, fg, bg}
      -- use table copy of fill
      row[x] = { ch = fill.ch, fg = fill.fg, bg = fill.bg }
    end
    buf[y] = row
  end
  return buf
end

-- Create a new engine with an internal canvas of width x height
function Engine.new(width, height)
  assert(type(width) == 'number' and type(height) == 'number', 'width/height must be numbers')
  local self = setmetatable({}, Engine)
  self.width = math.floor(width)
  self.height = math.floor(height)
  self.clear_cell = { ch = ' ', fg = 'default', bg = 'default' }
  self.back = new2DArray(self.width, self.height, self.clear_cell)
  self.front = new2DArray(self.width, self.height, self.clear_cell)
  self.started = false
  -- basic 16-color palette names to SGR codes
  self.palette = {
    default = nil,
    black = 30, red = 31, green = 32, yellow = 33, blue = 34, magenta = 35, cyan = 36, white = 37,
    bright_black = 90, bright_red = 91, bright_green = 92, bright_yellow = 93, bright_blue = 94, bright_magenta = 95, bright_cyan = 96, bright_white = 97,
  }
  -- Layers (optional). When enabled, drawings target per-layer buffers and render composites them with space transparency.
  self.layers = nil         -- array of layer names, e.g., { 'bg', 'mid', 'fg' }
  self.layer_index = nil    -- map name -> index
  self.back_layers = nil    -- array of 2D buffers like back/front
  self.default_layer = 'mid'
  return self
end

-- Resize canvas (rebuild buffers; clears content)
function Engine:resize(width, height)
  self.width = math.floor(width)
  self.height = math.floor(height)
  self.back = new2DArray(self.width, self.height, self.clear_cell)
  self.front = new2DArray(self.width, self.height, self.clear_cell)
  if self.layers then
    self.back_layers = {}
    for i = 1, #self.layers do
      self.back_layers[i] = new2DArray(self.width, self.height, self.clear_cell)
    end
  end
end

-- Enable layers; layers is an array of names. Example: { 'bg', 'mid', 'fg' }
function Engine:set_layers(layers)
  assert(type(layers) == 'table' and #layers > 0, 'layers must be a non-empty array')
  self.layers = layers
  self.layer_index = {}
  for i, name in ipairs(layers) do self.layer_index[name] = i end
  if not self.layer_index[self.default_layer] then self.default_layer = layers[1] end
  self.back_layers = {}
  for i = 1, #layers do
    self.back_layers[i] = new2DArray(self.width, self.height, self.clear_cell)
  end
end

-- Clear the back buffer
function Engine:clear(ch, fg, bg)
  ch = ch or self.clear_cell.ch
  if fg == nil then fg = self.clear_cell.fg end
  if bg == nil then bg = self.clear_cell.bg end
  self.clear_cell = { ch = ch, fg = fg, bg = bg }
  local function clear_buf(buf)
    for y = 1, self.height do
      local row = buf[y]
      for x = 1, self.width do
        local c = row[x]
        c.ch, c.fg, c.bg = ch, fg, bg
      end
    end
  end
  clear_buf(self.back)
  if self.back_layers then
    for i = 1, #self.back_layers do
      clear_buf(self.back_layers[i])
    end
  end
end

-- Set a character at x,y on the back buffer
-- internal: pick the active buffer for drawing (layer-aware)
local function get_target_row(self, y, layer)
  if self.back_layers and layer then
    local idx = self.layer_index and self.layer_index[layer] or nil
    if idx then return self.back_layers[idx][y] end
  end
  if self.back_layers and not layer then
    -- default to default_layer in layered mode
    local idx = self.layer_index[self.default_layer]
    return self.back_layers[idx][y]
  end
  return self.back[y]
end

function Engine:pset(x, y, ch, fg, bg, layer)
  ch = ch or '#'
  x = math.floor(x)
  y = math.floor(y)
  if x < 1 or x > self.width or y < 1 or y > self.height then return end
  local row = get_target_row(self, y, layer)
  local cell = row[x]
  cell.ch = ch
  if fg ~= nil then cell.fg = fg end
  if bg ~= nil then cell.bg = bg end
end

-- Draw a horizontal or vertical or diagonal line using Bresenham
function Engine:line(x0, y0, x1, y1, ch, fg, bg, layer)
  ch = ch or '#'
  x0 = math.floor(x0); y0 = math.floor(y0)
  x1 = math.floor(x1); y1 = math.floor(y1)
  local dx = math.abs(x1 - x0)
  local sx = x0 < x1 and 1 or -1
  local dy = -math.abs(y1 - y0)
  local sy = y0 < y1 and 1 or -1
  local err = dx + dy
  while true do
    self:pset(x0, y0, ch, fg, bg, layer)
    if x0 == x1 and y0 == y1 then break end
    local e2 = 2 * err
    if e2 >= dy then
      err = err + dy
      x0 = x0 + sx
    end
    if e2 <= dx then
      err = err + dx
      y0 = y0 + sy
    end
  end
end

-- Draw axis-aligned rectangle outline
function Engine:rect(x, y, w, h, ch, fg, bg, layer)
  ch = ch or '#'
  local x2 = x + w - 1
  local y2 = y + h - 1
  self:line(x, y, x2, y, ch, fg, bg, layer)
  self:line(x, y2, x2, y2, ch, fg, bg, layer)
  self:line(x, y, x, y2, ch, fg, bg, layer)
  self:line(x2, y, x2, y2, ch, fg, bg, layer)
end

-- Fill rectangle
function Engine:rectfill(x, y, w, h, ch, fg, bg, layer)
  ch = ch or '#'
  local x0 = clamp(math.floor(x), 1, self.width)
  local y0 = clamp(math.floor(y), 1, self.height)
  local x1 = clamp(math.floor(x + w - 1), 1, self.width)
  local y1 = clamp(math.floor(y + h - 1), 1, self.height)
  for yy = y0, y1 do
    local row = get_target_row(self, yy, layer)
    for xx = x0, x1 do
      local c = row[xx]
      c.ch = ch
      if fg ~= nil then c.fg = fg end
      if bg ~= nil then c.bg = bg end
    end
  end
end

-- Midpoint circle algorithm (outline)
function Engine:circle(cx, cy, r, ch, fg, bg, layer)
  ch = ch or 'o'
  cx = math.floor(cx); cy = math.floor(cy); r = math.max(0, math.floor(r))
  local x = r
  local y = 0
  local err = 1 - x
  while x >= y do
    self:pset(cx + x, cy + y, ch, fg, bg, layer)
    self:pset(cx + y, cy + x, ch, fg, bg, layer)
    self:pset(cx - y, cy + x, ch, fg, bg, layer)
    self:pset(cx - x, cy + y, ch, fg, bg, layer)
    self:pset(cx - x, cy - y, ch, fg, bg, layer)
    self:pset(cx - y, cy - x, ch, fg, bg, layer)
    self:pset(cx + y, cy - x, ch, fg, bg, layer)
    self:pset(cx + x, cy - y, ch, fg, bg, layer)
    y = y + 1
    if err < 0 then
      err = err + 2 * y + 1
    else
      x = x - 1
      err = err + 2 * (y - x + 1)
    end
  end
end

-- Filled circle using scanlines
function Engine:circlefill(cx, cy, r, ch, fg, bg, layer)
  ch = ch or 'o'
  cx = math.floor(cx); cy = math.floor(cy); r = math.max(0, math.floor(r))
  local r2 = r * r
  local y0 = clamp(cy - r, 1, self.height)
  local y1 = clamp(cy + r, 1, self.height)
  for y = y0, y1 do
    local dy = y - cy
    local dx = math.floor(math.sqrt(r2 - dy * dy) + 0.5)
    local x0 = clamp(cx - dx, 1, self.width)
    local x1 = clamp(cx + dx, 1, self.width)
    for x = x0, x1 do
      local row = get_target_row(self, y, layer)
      local c = row[x]
      c.ch = ch
      if fg ~= nil then c.fg = fg end
      if bg ~= nil then c.bg = bg end
    end
  end
end

-- Ellipse outline (midpoint algorithm)
function Engine:ellipse(cx, cy, rx, ry, ch, fg, bg, layer)
  ch = ch or 'o'
  cx = math.floor(cx); cy = math.floor(cy); rx = math.max(0, math.floor(rx)); ry = math.max(0, math.floor(ry))
  local x, y = 0, ry
  local rx2, ry2 = rx*rx, ry*ry
  local dx, dy = 2*ry2*x, 2*rx2*y
  local p1 = ry2 - rx2*ry + 0.25*rx2
  while dx < dy do
    self:pset(cx + x, cy + y, ch, fg, bg, layer); self:pset(cx - x, cy + y, ch, fg, bg, layer)
    self:pset(cx - x, cy - y, ch, fg, bg, layer); self:pset(cx + x, cy - y, ch, fg, bg, layer)
    x = x + 1; dx = dx + 2*ry2
    if p1 < 0 then
      p1 = p1 + dx + ry2
    else
      y = y - 1; dy = dy - 2*rx2
      p1 = p1 + dx - dy + ry2
    end
  end
  local p2 = (ry2)*(x+0.5)*(x+0.5) + (rx2)*(y-1)*(y-1) - rx2*ry2
  while y >= 0 do
    self:pset(cx + x, cy + y, ch, fg, bg, layer); self:pset(cx - x, cy + y, ch, fg, bg, layer)
    self:pset(cx - x, cy - y, ch, fg, bg, layer); self:pset(cx + x, cy - y, ch, fg, bg, layer)
    y = y - 1; dy = dy - 2*rx2
    if p2 > 0 then
      p2 = p2 - dy + rx2
    else
      x = x + 1; dx = dx + 2*ry2
      p2 = p2 + dx - dy + rx2
    end
  end
end

-- Ellipse fill via horizontal scanlines
function Engine:ellipsefill(cx, cy, rx, ry, ch, fg, bg, layer)
  ch = ch or 'o'
  cx = math.floor(cx); cy = math.floor(cy); rx = math.max(0, math.floor(rx)); ry = math.max(0, math.floor(ry))
  local rx2, ry2 = rx*rx, ry*ry
  for y = -ry, ry do
    local yy = cy + y
    if yy >= 1 and yy <= self.height then
      local dx = math.floor(math.sqrt(math.max(0, (1 - (y*y)/ry2) * rx2)) + 0.5)
      local x0 = clamp(cx - dx, 1, self.width)
      local x1 = clamp(cx + dx, 1, self.width)
      local row = get_target_row(self, yy, layer)
      for x = x0, x1 do
        local c = row[x]
        c.ch = ch; if fg ~= nil then c.fg = fg end; if bg ~= nil then c.bg = bg end
      end
    end
  end
end

-- Triangle outline and fill
function Engine:tri(x1,y1,x2,y2,x3,y3,ch,fg,bg,layer)
  ch = ch or '#'
  self:line(x1,y1,x2,y2,ch,fg,bg,layer)
  self:line(x2,y2,x3,y3,ch,fg,bg,layer)
  self:line(x3,y3,x1,y1,ch,fg,bg,layer)
end

function Engine:trifill(x1,y1,x2,y2,x3,y3,ch,fg,bg,layer)
  ch = ch or '#'
  -- sort by y
  if y2 < y1 then x1,y1,x2,y2 = x2,y2,x1,y1 end
  if y3 < y1 then x1,y1,x3,y3 = x3,y3,x1,y1 end
  if y3 < y2 then x2,y2,x3,y3 = x3,y3,x2,y2 end
  local function interp(xa,ya,xb,yb,y)
    if yb == ya then return xa end
    return xa + (xb - xa) * ((y - ya) / (yb - ya))
  end
  local y0 = math.floor(y1)
  local y1i = math.floor(y2)
  local y2i = math.floor(y3)
  for y = y0, y2i do
    local xl, xr
    if y < y1i then
      xl = interp(x1,y1,x2,y2,y)
      xr = interp(x1,y1,x3,y3,y)
    else
      xl = interp(x2,y2,x3,y3,y)
      xr = interp(x1,y1,x3,y3,y)
    end
    if xl > xr then xl, xr = xr, xl end
    self:rectfill(xl, y, xr - xl + 1, 1, ch, fg, bg, layer)
  end
end

-- Sprites: loader and blit
function Engine.load_sprite_from_string(str)
  local sprite = { w = 0, h = 0, pixels = {} }
  for line in tostring(str):gmatch("([^\n]*)\n?") do
    if line == '' and sprite.h == 0 then
      -- skip leading empty line
    else
      sprite.h = sprite.h + 1
      local row = {}
      for i = 1, #line do row[i] = line:sub(i,i) end
      sprite.w = math.max(sprite.w, #line)
      sprite.pixels[sprite.h] = row
    end
  end
  return sprite
end

function Engine.load_sprite(path)
  local f = io.open(path, 'r')
  if not f then return nil, 'cannot open sprite file: '..tostring(path) end
  local content = f:read('*a')
  f:close()
  return Engine.load_sprite_from_string(content)
end

function Engine:blit(x, y, sprite, fg, bg, transparent, layer)
  if not sprite or not sprite.pixels then return end
  transparent = transparent or ' '
  for yy = 1, sprite.h do
    local row = sprite.pixels[yy]
    if row then
      for xx = 1, sprite.w do
        local ch = row[xx] or ' '
        if ch ~= transparent then
          self:pset(x + xx - 1, y + yy - 1, ch, fg, bg, layer)
        end
      end
    end
  end
end
-- Draw text (simple blit string) starting at x,y
function Engine:text(x, y, s, fg, bg, layer)
  x = math.floor(x); y = math.floor(y)
  if y < 1 or y > self.height then return end
  for i = 1, #s do
    local xx = x + i - 1
    if xx >= 1 and xx <= self.width then
      local row = get_target_row(self, y, layer)
      local cell = row[xx]
      cell.ch = s:sub(i, i)
      if fg ~= nil then cell.fg = fg end
      if bg ~= nil then cell.bg = bg end
    end
  end
end

-- Draw text aligned within a width region starting at x
-- align: 'left' | 'center' | 'right'
function Engine:text_aligned(x, y, width, s, align, fg, bg)
  align = align or 'left'
  local len = #s
  local startx = x
  if align == 'center' then
    startx = x + math.max(0, math.floor((width - len) / 2))
  elseif align == 'right' then
    startx = x + math.max(0, width - len)
  end
  self:text(startx, y, s, fg, bg)
end

-- Swap back buffer to front
local function swap(self)
  self.front, self.back = self.back, self.front
end

-- Render the front buffer to terminal using ANSI escapes.
-- Uses full-frame redraw for portability.
function Engine:render()
  if not self.started then return end
  -- Move cursor to home and draw
  io.write("\27[H")
  local current_fg = 'default'
  local current_bg = 'default'
  local function sgr_for(fg, bg)
    local parts = {}
    if fg ~= current_fg then
      if fg == 'default' or fg == nil then parts[#parts+1] = '39' else parts[#parts+1] = tostring(self.palette[fg] or 39) end
      current_fg = fg or 'default'
    end
    if bg ~= current_bg then
      if bg == 'default' or bg == nil then parts[#parts+1] = '49' else
        local fgcode = self.palette[bg]
        local bgcode = fgcode and (fgcode + 10) or 49
        parts[#parts+1] = tostring(bgcode)
      end
      current_bg = bg or 'default'
    end
    if #parts > 0 then io.write("\27[" .. table.concat(parts, ';') .. 'm') end
  end
  local use_layers = self.back_layers ~= nil
  for y = 1, self.height do
    for x = 1, self.width do
      local c
      if use_layers then
        -- composite from bottom to top; space is transparent
        for i = 1, #self.back_layers do
          local cell = self.back_layers[i][y][x]
          if cell.ch ~= ' ' then c = cell; break end
        end
        if not c then c = self.back[y][x] end
      else
        c = self.back[y][x]
      end
      sgr_for(c.fg, c.bg)
      io.write(c.ch)
    end
    io.write("\n")
  end
  io.flush()
end

-- Begin drawing session: clear screen and hide cursor
function Engine:begin()
  if self.started then return end
  self.started = true
  io.write("\27[?25l")  -- hide cursor
  io.write("\27[2J")    -- clear screen
  io.write("\27[H")     -- move cursor home
  io.flush()
end

-- End drawing session: show cursor and reset
function Engine:finish()
  if not self.started then return end
  self.started = false
  io.write("\27[0m\27[?25h\n")
  io.flush()
end

-- Busy-wait sleep (seconds) to keep pure Lua with no OS calls
function Engine:sleep(seconds)
  local t0 = os.clock()
  while os.clock() - t0 < seconds do end
end

-- Simple example main loop helper
-- fn(dt, t, eng) is called each frame to draw onto back buffer
function Engine:run(fps, fn)
  fps = fps or 30
  local dt = 1 / fps
  local t = 0
  self:begin()
  while true do
    self:clear(' ')
    fn(dt, t, self)
    self:render()
    self:sleep(dt)
    t = t + dt
  end
end

-- Internal: draw a single shape descriptor
function Engine:draw_shape(s)
  local tp = s.type
  if tp == 'rect' then
    self:rect(s.x, s.y, s.w, s.h, s.ch, s.fg, s.bg, s.layer)
  elseif tp == 'rectfill' then
    self:rectfill(s.x, s.y, s.w, s.h, s.ch, s.fg, s.bg, s.layer)
  elseif tp == 'line' then
    self:line(s.x0, s.y0, s.x1, s.y1, s.ch, s.fg, s.bg, s.layer)
  elseif tp == 'circle' then
    self:circle(s.cx, s.cy, s.r, s.ch, s.fg, s.bg, s.layer)
  elseif tp == 'circlefill' then
    self:circlefill(s.cx, s.cy, s.r, s.ch, s.fg, s.bg, s.layer)
  elseif tp == 'text' then
    self:text(s.x, s.y, s.text or '', s.fg, s.bg, s.layer)
  elseif tp == 'pset' then
    self:pset(s.x, s.y, s.ch, s.fg, s.bg, s.layer)
  elseif tp == 'label' then
    self:text_aligned(s.x, s.y, s.width or (#(s.text or '')), s.text or '', s.align or 'left', s.fg, s.bg)
  elseif tp == 'ellipse' then
    self:ellipse(s.cx, s.cy, s.rx, s.ry, s.ch, s.fg, s.bg, s.layer)
  elseif tp == 'ellipsefill' then
    self:ellipsefill(s.cx, s.cy, s.rx, s.ry, s.ch, s.fg, s.bg, s.layer)
  elseif tp == 'tri' then
    self:tri(s.x1, s.y1, s.x2, s.y2, s.x3, s.y3, s.ch, s.fg, s.bg, s.layer)
  elseif tp == 'trifill' then
    self:trifill(s.x1, s.y1, s.x2, s.y2, s.x3, s.y3, s.ch, s.fg, s.bg, s.layer)
  elseif tp == 'sprite' then
    self:blit(s.x, s.y, s.sprite, s.fg, s.bg, s.transparent or ' ', s.layer)
  elseif tp == 'progress' then
    -- horizontal progress bar within rect area
    local x, y, w, h = s.x, s.y, s.w, s.h
    local pct = math.max(0, math.min(1, s.pct or 0))
    local border_ch = s.ch or '#'
    local fill_ch = s.fill_ch or ' '
    self:rect(x, y, w, h, border_ch, s.fg, s.bg, s.layer) -- border
    -- inner area (clip)
    local inner_w = math.max(0, w - 2)
    local inner_h = math.max(0, h - 2)
    if inner_w > 0 and inner_h > 0 then
      local fx = x + 1
      local fy = y + 1
      local filled = math.floor(inner_w * pct + 0.5)
      if filled > 0 then
        self:rectfill(fx, fy, filled, inner_h, fill_ch, s.fill_fg or s.fg, s.fill_bg or s.bg, s.layer)
      end
    end
  end
end

-- Draw multiple shapes with optional styles and z-order sorting
-- styles: { _ = {fg=..., bg=..., ch=...}, name = {...} }
function Engine:draw_shapes(shapes, styles, zsort)
  local arr = shapes
  if zsort ~= false then
    arr = {}
    for i = 1, #shapes do arr[i] = shapes[i] end
    table.sort(arr, function(a,b)
      local za = a.z or 0; local zb = b.z or 0
      if za == zb then return (a.type or '') < (b.type or '') end
      return za < zb
    end)
  end
  local default = styles and styles._ or nil
  for _, s in ipairs(arr) do
    if styles and s.style and styles[s.style] then
      local st = styles[s.style]
      if s.fg == nil and st.fg ~= nil then s.fg = st.fg end
      if s.bg == nil and st.bg ~= nil then s.bg = st.bg end
      if s.ch == nil and st.ch ~= nil then s.ch = st.ch end
    end
    if default then
      if s.fg == nil and default.fg ~= nil then s.fg = default.fg end
      if s.bg == nil and default.bg ~= nil then s.bg = default.bg end
      if s.ch == nil and default.ch ~= nil then s.ch = default.ch end
    end
    self:draw_shape(s)
  end
end

-- Simple embedded mode: draw from a scene table with shapes.
-- opts = {
--   width, height, fps, duration,
--   background = {ch=' ', fg='default', bg='default'},
--   shapes = { {type='rect', x=2, y=2, w=10, h=5, ch='#', fg='red', bg=nil, z=0, style='panel'}, ... },
--   animate = function(dt, t, shapes) ... end -- optional
--   styles = { _ = {fg='white'}, panel = {fg='bright_blue'}, ... } -- optional
--   zsort = true/false -- default true
-- }
function Engine:run_simple(opts)
  assert(type(opts) == 'table', 'opts table required')
  local fps = opts.fps or 30
  local dt = 1 / fps
  local duration = opts.duration or 5
  if opts.background then
    self.clear_cell = {
      ch = opts.background.ch or ' ',
      fg = opts.background.fg ~= nil and opts.background.fg or 'default',
      bg = opts.background.bg ~= nil and opts.background.bg or 'default',
    }
  end
  local shapes = opts.shapes or {}
  self:begin()
  local t = 0
  local frames = math.max(1, math.floor(duration / dt + 0.5))
  for i = 1, frames do
    self:clear(self.clear_cell.ch, self.clear_cell.fg, self.clear_cell.bg)
    if opts.animate then opts.animate(dt, t, shapes) end
    -- enable layers if provided
    if opts.layers and not self.layers then self:set_layers(opts.layers) end
    self:draw_shapes(shapes, opts.styles, opts.zsort)
    self:render()
    self:sleep(dt)
    t = t + dt
  end
  self:finish()
end

-- Layout helpers
function Engine:anchor(xalign, yalign, w, h, margin)
  margin = margin or 0
  local x = 1 + margin
  local y = 1 + margin
  if xalign == 'center' then x = math.floor((self.width - w) / 2) + 1 end
  if xalign == 'right' then x = self.width - w + 1 - margin end
  if yalign == 'middle' then y = math.floor((self.height - h) / 2) + 1 end
  if yalign == 'bottom' then y = self.height - h + 1 - margin end
  return x, y
end

function Engine:center(w, h)
  return self:anchor('center', 'middle', w, h, 0)
end

-- Presets to reduce boilerplate
function Engine.preset_panel(x, y, w, h, title, style)
  local fg = style and style.fg or 'bright_blue'
  local title_fg = style and (style.title_fg or fg) or fg
  local shapes = {
    { type = 'rect', x = x, y = y, w = w, h = h, ch = '#', fg = fg, z = 0, style = 'panel' },
  }
  if title and #title > 0 then
    shapes[#shapes+1] = { type = 'label', x = x + 1, y = y, width = w - 2, text = title, align = 'center', fg = title_fg, z = 1, style = 'panel_title' }
  end
  return shapes
end

function Engine.preset_banner(text, style)
  local fg = style and style.fg or 'bright_white'
  return {
    { type = 'label', x = 1, y = 1, width = 9999, text = text or '', align = 'center', fg = fg, z = 10, style = 'banner' }
  }
end

-- High-level UI mode (very simple). Zero-coding scenes.
-- opts = {
--   fps, duration,
--   title = 'string', footer = 'string',
--   panel = {
--     w, h, title = 'string',
--     items = { {type='label', text='...', align='center'}, {type='progress', pct=0.42, w?, h?} }
--   },
--   styles = table (same as run_simple)
--   animate = function(dt, t, data) -- mutate data.panel/items for animation
-- }
function Engine:run_ui(opts)
  assert(type(opts) == 'table', 'opts table required')
  local fps = opts.fps or 30
  local dt = 1 / fps
  local duration = opts.duration or 5
  local data = {
    title = opts.title,
    footer = opts.footer,
    panel = opts.panel or { w = math.floor(self.width*0.7), h = math.floor(self.height*0.6), title = '' , items = {} },
  }
  self:begin()
  local t = 0
  local frames = math.max(1, math.floor(duration / dt + 0.5))
  for i = 1, frames do
    self:clear(' ', 'default', 'default')
    if opts.animate then opts.animate(dt, t, data) end
    local shapes = {}
    local styles = opts.styles
    -- banner
    if data.title and #data.title > 0 then
      local banner = Engine.preset_banner(data.title, { fg = styles and styles.banner and styles.banner.fg or 'bright_white' })
      for j=1,#banner do shapes[#shapes+1]=banner[j] end
    end
    -- panel (centered)
    local pw = data.panel.w or math.floor(self.width*0.7)
    local ph = data.panel.h or math.floor(self.height*0.6)
    local px, py = self:center(pw, ph)
    local panel_shapes = Engine.preset_panel(px, py, pw, ph, data.panel.title or '', { fg = styles and styles.panel and styles.panel.fg or 'bright_blue' })
    for j=1,#panel_shapes do shapes[#shapes+1]=panel_shapes[j] end
    -- panel items (stacked inside)
    local cursor_y = py + 2
    local inner_w = pw - 2
    for _, it in ipairs(data.panel.items or {}) do
      if it.type == 'label' then
        shapes[#shapes+1] = { type='label', x = px + 1, y = cursor_y, width = inner_w, text = it.text or '', align = it.align or 'left', fg = (styles and styles.text and styles.text.fg) or 'bright_white', z=3 }
        cursor_y = cursor_y + 1
      elseif it.type == 'progress' then
        local w = it.w or inner_w
        local h = it.h or 3
        shapes[#shapes+1] = { type='progress', x = px + 1, y = cursor_y, w = w, h = h, pct = it.pct or 0, ch = it.ch or '#', fg = (styles and styles.progress and styles.progress.fg) or 'bright_green', fill_fg = (styles and styles.progress and styles.progress.fill_fg) or 'bright_green', fill_bg = (styles and styles.progress and styles.progress.fill_bg) or 'default', z=3 }
        cursor_y = cursor_y + h + 1
      end
    end
    -- footer
    if data.footer and #data.footer > 0 then
      shapes[#shapes+1] = { type='label', x = 1, y = self.height, width = self.width, text = data.footer, align = 'center', fg = (styles and styles.footer and styles.footer.fg) or 'bright_black', z=2, style='footer' }
    end
    self:draw_shapes(shapes, styles, true)
    self:render()
    self:sleep(dt)
    t = t + dt
  end
  self:finish()
end

return Engine
