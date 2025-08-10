# ASCII Engine (Pure Lua)

A tiny, terminal-based ASCII art engine written in pure Lua (no external libraries). Supports a back-buffered canvas, drawing primitives, and a simple render loop using ANSI escapes.

Tested with Lua 5.3+, should work on Lua 5.1+.

## Features
- Back-buffered canvas with full-frame rendering
- Primitives: point, line (Bresenham), rectangle (outline/fill), circle (outline/fill), text blitting
- Minimal render loop with fixed FPS
- Pure Lua: no native calls, no libraries
- Per-cell colors (ANSI SGR) with named palette (fg/bg)
- Simple embedded mode: describe scenes with a table (no coding required)
 - Higher-level helpers: styles, z-order, labels with alignment, progress bars, presets, and UI mode

## Files
- `engine.lua`: The engine module
- `demo.lua`: A short 10-second demo showcasing features

## Quick Start
1. Ensure Lua is installed (5.1+):
   - Check: `lua -v`
2. Run demo (shows colors + simple mode):
   ```bash
   lua demo.lua
   ```
   - Quit any time with Ctrl+C; the demo also auto-stops after ~10s.

## Engine API
Create engine:
```lua
local Engine = require('engine')
local eng = Engine.new(width, height)
```

Lifecycle:
- `eng:begin()` — hide cursor, clear screen
- `eng:finish()` — show cursor, reset terminal state
- `eng:render()` — swap buffers and draw to terminal
- `eng:clear(ch, fg, bg)` — clear back buffer with `ch` and optional `fg`/`bg` colors (defaults to previous clear settings)
- `eng:sleep(seconds)` — simple busy-wait sleep

Drawing (operate on back buffer):
- `eng:pset(x, y, ch, fg?, bg?)`
- `eng:line(x0, y0, x1, y1, ch?, fg?, bg?)`
- `eng:rect(x, y, w, h, ch?, fg?, bg?)`
- `eng:rectfill(x, y, w, h, ch?, fg?, bg?)`
- `eng:circle(cx, cy, r, ch?, fg?, bg?)`
- `eng:circlefill(cx, cy, r, ch?, fg?, bg?)`
- `eng:text(x, y, str, fg?, bg?)`
Phase 1 additions:
- `eng:resize(w, h)` — rebuild buffers to new size (clears content)
- `eng:set_layers({ 'bg', 'mid', 'fg' })` — enable layered rendering; space `' '` is transparent
- `Engine.load_sprite(path)` / `Engine.load_sprite_from_string(str)` — load ASCII sprite
- `eng:blit(x, y, sprite, fg?, bg?, transparent?, layer?)` — draw sprite (defaults transparent=' ')
- `eng:ellipse(cx, cy, rx, ry, ch?, fg?, bg?, layer?)` / `eng:ellipsefill(...)`
- `eng:tri(x1,y1,x2,y2,x3,y3,ch?,fg?,bg?,layer?)` / `eng:trifill(...)`
High-level drawing helpers:
- `eng:text_aligned(x, y, width, str, align, fg?, bg?)`
- `eng:draw_shape(shape)` and `eng:draw_shapes(shapes, styles?, zsort?)`

Simple loop helper (optional):
```lua
eng:run(fps, function(dt, t, e)
  e:clear(' ')
  e:text(2, 2, string.format('t=%.2f', t))
  e:rect(1, 1, e.width, e.height, '#')
end)
```
Note: `run` loops forever until you stop the process (Ctrl+C).

## Colors
Use named colors for `fg` (foreground) and `bg` (background). Supported names:

`default, black, red, green, yellow, blue, magenta, cyan, white, bright_black, bright_red, bright_green, bright_yellow, bright_blue, bright_magenta, bright_cyan, bright_white`.

Examples:
```lua
eng:rect(2, 2, 10, 5, '#', 'yellow')
eng:rectfill(14, 2, 10, 5, ' ', nil, 'blue')  -- blue background
eng:text(3, 10, 'Hello', 'bright_cyan')
```

## Presets & Layout
- `Engine.preset_panel(x, y, w, h, title?, style?)` returns shapes for a bordered panel with optional centered title label.
- `Engine.preset_banner(text, style?)` returns a centered label across the top.
- `eng:anchor(xalign, yalign, w, h, margin?)` places a box inside the screen; `eng:center(w, h)` centers it.

Example:
```lua
local px, py = eng:center(40, 10)
local panel = Engine.preset_panel(px, py, 40, 10, 'Panel Title', { fg = 'bright_blue' })
eng:run_simple({ duration = 2, shapes = panel })
```

## UI Mode (zero-coding screens)
Build a complete screen by specifying a title, a centered panel with items, and a footer. Items can include aligned labels and progress bars.

```lua
local Engine = require('engine')
local eng = Engine.new(80, 24)
eng:run_ui({
  fps = 30,
  duration = 5,
  title = 'Build UIs fast',
  footer = 'Pure Lua · No deps',
  styles = {
    banner = { fg = 'bright_white' },
    panel = { fg = 'bright_blue' },
    text = { fg = 'bright_white' },
    progress = { fg = 'bright_green', fill_fg = 'bright_green' },
    footer = { fg = 'bright_black' },
  },
  panel = {
    w = 48, h = 12, title = 'Demo',
    items = {
      { type = 'label', text = 'Aligned center', align = 'center' },
      { type = 'progress', pct = 0.3 },
    }
  },
  animate = function(dt, t, data)
    local p
    for _, it in ipairs(data.panel.items) do if it.type=='progress' then p = it end end
    if p then p.pct = (math.sin(t) * 0.5 + 0.5) end
    data.footer = string.format('t=%.2fs', t)
  end,
})
```

## Simple Embedded Mode (describe, don’t code)
You can render a scene by describing shapes in a table. No loops or drawing calls needed.

```lua
local Engine = require('engine')
local eng = Engine.new(80, 24)
eng:run_simple({
  fps = 30,
  duration = 5,
  background = { ch = ' ', fg = 'default', bg = 'default' },
  shapes = {
    { type = 'rect', x = 2, y = 2, w = 20, h = 6, ch = '#', fg = 'bright_blue' },
    { type = 'circlefill', cx = 15, cy = 12, r = 4, ch = '@', fg = 'red' },
    { type = 'text', x = 3, y = 1, text = 'Hello Colors!', fg = 'bright_white' },
  },
  animate = function(dt, t, shapes)
    -- optional: animate shapes in-place
    local c = shapes[2]
    c.cx = c.cx + math.sin(t * 2) * dt * 20
  end,
})
```

You can also pass `styles` and use `z` for ordering:
```lua
eng:run_simple({
  fps = 30,
  duration = 3,
  layers = { 'bg', 'mid', 'fg' }, -- optional: enable layered rendering
  styles = {
    _ = { ch = ' ' },
    panel = { fg = 'bright_blue' },
    accent = { fg = 'yellow' },
  },
  shapes = {
    { type = 'rect', x = 2, y = 2, w = 30, h = 8, style = 'panel', z = 0 },
    { type = 'label', x = 3, y = 2, width = 28, text = 'Title', align = 'center', style = 'panel', z = 1, layer = 'fg' },
    { type = 'progress', x = 3, y = 6, w = 28, h = 3, pct = 0.5, style = 'accent', z = 2, layer = 'mid' },
  }
})
```

### Sprites
```lua
local sprite = Engine.load_sprite_from_string([[\n /\\\n< OO>\n \\__/ \n]])
eng:blit(10, 6, sprite, 'bright_green', nil, ' ', 'fg')
```

### Layers & Transparency
- Enable with `eng:set_layers({ 'bg', 'mid', 'fg' })` or via `run_simple({ layers = {...} })`.
- Transparent rule: cells with `' '` let lower layers show through.

## Notes
- Uses ANSI escape codes; your terminal must support them.
- Rendering strategy is full-frame redraw for simplicity and portability.
- Busy-wait `sleep` avoids OS-specific calls to keep the engine pure Lua.
 - If your terminal theme reduces contrast, try `bright_*` foregrounds.

## License
MIT
